"""Install pinned Godot 4.7.2 editor and release template on a disposable CI runner."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile

from godot_runtime import VERSION

RELEASE = f"https://github.com/godotengine/godot-builds/releases/download/{VERSION}-stable"
# Published checksums from the 4.7.2-stable SHA512-SUMS.txt.
SHA512 = {
    "macos.universal.zip": "38aa16e5bba2083941fc5b3e54be0089bd4cc35e32415f5b9fd9a8a6a7b9818255d44532ea8ef94b5aef56c4b407c2d634fa4f657e4ebe681ebbf59b7bac69ca",
    "win64.exe.zip": "83decd58fdf67b9d657958a1ae6bf1929c20785315a81effe245874cdc57acb709bf868e00778a96984338c1b29dafdb453c6847747694621c6ecf5da2259993",
    "export_templates.tpz": "ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079",
}


def download(directory, suffix):
    name = f"Godot_v{VERSION}-stable_{suffix}"
    dest = directory / name
    subprocess.run(["curl", "-fsSL", "--retry", "3", "--connect-timeout", "30",
                    f"{RELEASE}/{name}", "-o", str(dest)], check=True)
    with dest.open("rb") as stream:
        if hashlib.file_digest(stream, "sha512").hexdigest() != SHA512[suffix]:
            raise RuntimeError(f"Godot checksum mismatch for {name}")
    return dest


def main():
    if os.environ.get("GITHUB_ACTIONS") != "true":
        raise SystemExit("For local builds use tools/build_desktop.py with installed Godot 4.7.2 templates.")
    root = Path(os.environ["RUNNER_TEMP"]) / "godot-4.7.2"
    root.mkdir(exist_ok=True)
    if sys.platform == "darwin":
        archive = download(root, "macos.universal.zip")
        subprocess.run(["ditto", "-x", "-k", str(archive), str(root)], check=True)
        engine = root / "Godot.app/Contents/MacOS/Godot"
        data = Path.home() / "Library/Application Support"
        template = "macos.zip"
    elif sys.platform == "win32":
        with zipfile.ZipFile(download(root, "win64.exe.zip")) as editor:
            editor.extractall(root)
        engine = root / f"Godot_v{VERSION}-stable_win64_console.exe"
        data = Path(os.environ["APPDATA"])
        template = "windows_release_x86_64.exe"
    else:
        raise SystemExit(f"Unsupported runner {sys.platform}")
    if not engine.is_file():
        raise FileNotFoundError(engine)
    installed = data / f"Godot/export_templates/{VERSION}.stable"
    installed.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(download(root, "export_templates.tpz")) as templates:
        with templates.open(f"templates/{template}") as source, (installed / template).open("wb") as output:
            shutil.copyfileobj(source, output)
    with open(os.environ["GITHUB_ENV"], "a", encoding="utf-8") as environment:
        print(f"GODOT_BIN={engine}", file=environment)


if __name__ == "__main__":
    main()
