"""Export, archive, then run the extracted game on its target operating system."""
import argparse
from prepare_ai import sha, MODEL, MODEL_SHA, DLL, DYLIB
import os
from pathlib import Path
import plistlib
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile

from godot_runtime import ENGINE_VERSION, VERSION, resolve_godot
from run_lobby import ROOT, prepare

TARGETS = {
    "darwin": ("macOS", "FortressCup.app", "FortressCup-macOS-Universal.zip"),
    "win32": ("Windows Desktop", "FortressCup.exe", "FortressCup-Windows-x64.zip"),
}
FAILURES = ("SCRIPT ERROR", "Parse Error", "Failed to load", "ERROR:")


def run(command, cwd, log, timeout):
    result = subprocess.run(command, cwd=cwd, capture_output=True, timeout=timeout)
    output = (result.stdout + result.stderr).decode("utf-8", errors="replace")
    if log.exists():
        output += "\n" + log.read_text(encoding="utf-8", errors="replace")
    output = re.sub(r"\x1b\[[0-9;]*m", "", output)
    if result.returncode or any(marker in output for marker in FAILURES):
        details = [line for line in output.splitlines() if any(m in line for m in FAILURES)]
        reason = details[0] if details else f"{Path(command[0]).name} exited with {result.returncode}"
        if "configuration errors:" in reason:
            # Godot prints the actual preset errors on the following lines.
            issues = output.split(reason, 1)[1].split("   at:", 1)[0].splitlines()
            reason += " " + " ".join(line.strip() for line in issues if line.strip())[:900]
        print(output[-4000:], flush=True)
        raise RuntimeError(reason)


def copy_extras(folder):
    is_mac = sys.platform == "darwin"
    destination = (folder / "FortressCup.app/Contents/Resources" if is_mac else folder) / "models"
    destination.mkdir(exist_ok=True)
    shutil.copyfile(MODEL, destination / MODEL.name)
    if is_mac:
        subprocess.run(["codesign", "--force", "--deep", "--sign", "-", "--timestamp=none",
                        folder / "FortressCup.app"], check=True)
    notices = folder / "Credits"
    notices.mkdir()
    if not is_mac:
        for dependency in (ROOT / ".godot/windows-support").iterdir():
            shutil.copyfile(dependency, (folder if dependency.suffix == ".dll" else notices) / dependency.name)
    for source in (ROOT / "assets/licenses").iterdir():
        if source.suffix in (".md", ".txt"):
            shutil.copyfile(source, notices / source.name)
    credits = (ROOT / "assets/README.md").read_text(encoding="utf-8")
    credits = credits.split("## Sources and attribution", 1)[1].split("Include the two", 1)[0]
    (notices / "Assets.md").write_text("# Game credits\n" + credits, encoding="utf-8")
    (folder / "START HERE.txt").write_text(
        (ROOT / "docs/PLAY.txt").read_text(encoding="utf-8"), encoding="utf-8"
    )


def check_pack(pack):
    with pack.open("rb") as f:
        magic, _, major, minor, patch = struct.unpack("<4sIIII", f.read(20))
    if magic != b"GDPC" or (major, minor, patch) != ENGINE_VERSION:
        raise RuntimeError(f"Invalid Godot {VERSION} pack at {pack.name}")


def executable(folder, app, mac):
    if mac:
        with (app / "Contents/Info.plist").open("rb") as f:
            info = plistlib.load(f)
        name = info["CFBundleExecutable"]
        binary = app / "Contents/MacOS" / name
        if not os.access(binary, os.X_OK):
            raise RuntimeError("Check Mac executable permissions")
        check_pack(app / "Contents/Resources" / (name + ".pck"))
        subprocess.run(["lipo", str(binary), "-verify_arch", "arm64", "x86_64"], check=True)
        subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
        return binary
    check_pack(folder / "FortressCup.pck")
    with app.open("rb") as binary:
        binary.seek(0x3C)
        binary.seek(struct.unpack("<I", binary.read(4))[0])
        if binary.read(6) != b"PE\x00\x00\x64\x86":
            raise RuntimeError("Expected a Windows x64 executable")
    return app


def verify_archive(archive, unpack, app_name):
    mac = app_name.endswith(".app")
    with zipfile.ZipFile(archive) as z:
        if any(Path(name).name == ".env" or name.endswith((".pem", ".key")) for name in z.namelist()):
            raise RuntimeError("Private configuration in archive")
        if z.testzip() is not None:
            raise RuntimeError("ZIP integrity check failed")
        if not mac:
            z.extractall(unpack)
    if mac:
        # Preserve the app's executable permissions and signature.
        subprocess.run(["ditto", "-x", "-k", str(archive), str(unpack)], check=True)
    folder = unpack / "FortressCup"
    app = folder / app_name
    binary = executable(folder, app, mac)
    sidecar = (app / "Contents/Resources" if mac else folder) / "models" / MODEL.name
    if sha(sidecar) != MODEL_SHA:
        raise RuntimeError("Model missing or damaged after extraction")
    library = app / "Contents/Frameworks" / DYLIB if mac else folder / DLL
    if not library.is_file():
        raise RuntimeError("Missing shipped extension " + str(library))
    if mac:
        subprocess.run(["lipo", library, "-verify_arch", "arm64", "x86_64"], check=True)
    log = unpack / "boot.log"
    run([str(binary), "--headless", "--audio-driver", "Dummy", "--log-file", str(log),
         "--quit-after", "60"], folder, log, 90)
    print(f"Booted {binary.name} from the extracted archive.", flush=True)


def build(engine, output):
    preset, app_name, filename = TARGETS[sys.platform]
    if sys.platform == "win32":
        os.environ["PATH"] = str(ROOT / ".godot/windows-support") + os.pathsep + os.environ["PATH"]
        import ctypes
        for dependency in ["vulkan-1.dll", "DirectML.dll", "VCOMP140.dll", "MSVCP140_1.dll", "VCRUNTIME140_1.dll"]:
            try:
                ctypes.WinDLL(dependency, winmode=0)
            except OSError as exc:
                raise RuntimeError("Cannot load " + dependency + ": " + str(exc)) from exc
    prepare(engine)
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="fortress-cup-") as temp:
        root = Path(temp)
        folder = root / "FortressCup"
        folder.mkdir()
        log = root / "export.log"
        run([engine, "--headless", "--path", str(ROOT), "--log-file", str(log),
             "--export-release", preset, str(folder / app_name)], ROOT, log, 300)
        copy_extras(folder)
        archive = root / filename
        # The quantized weights are already compact. Write them last without recompression.
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as out:
            for path in sorted(folder.rglob("*")):
                if path.is_file() and path.name != MODEL.name:
                    out.write(path, path.relative_to(root))
            model, = folder.rglob(MODEL.name)
            out.write(model, model.relative_to(root), compress_type=zipfile.ZIP_STORED)
        verify_archive(archive, root / "extracted", app_name)
        dest = output / filename
        shutil.copyfile(archive, dest)
        digest = sha(dest)
        summary = f"{filename} ({dest.stat().st_size:,} bytes) SHA-256 {digest}"
        print(summary, flush=True)
        if "GITHUB_STEP_SUMMARY" in os.environ:
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
                print(summary, file=f)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Godot 4.7.2 editor executable")
    parser.add_argument("--output", type=Path, default=ROOT / "builds")
    args = parser.parse_args()
    if sys.platform not in TARGETS:
        parser.error("Run natively on macOS or Windows, or launch the Submission workflow.")
    try:
        build(resolve_godot(args.godot), args.output.resolve())
    except (OSError, RuntimeError, subprocess.SubprocessError, zipfile.BadZipFile) as exc:
        if os.environ.get("GITHUB_ACTIONS") == "true":
            print("::error title=Desktop build::" + str(exc).splitlines()[0].replace("%", "%25"))
        raise
