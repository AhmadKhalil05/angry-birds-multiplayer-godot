"""Install only the native extension for this platform and optionally its offline weights."""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "addons/nobodywho"
MODEL = ROOT / "models/Qwen_Qwen3-1.7B-Q4_K_M.gguf"
MODEL_URL = "https://huggingface.co/NobodyWho/Qwen_Qwen3-1.7B-GGUF/resolve/main/" + MODEL.name
MODEL_SHA = "3ebcddd7418577d7c6e64d35aece35fd4a7b7ac16aa75b84aa4179f257e656f0"
EXT_URL = ("https://github.com/nobodywho-ooo/nobodywho/releases/download/nobodywho-godot-v13.0.0/"
           "nobodywho-godot-nobodywho-godot-v13.0.0.zip")
EXT_SHA = "67b7d83772eb097902b9a465f522074e7858a0257b4ca42d1a81e6dc5e9188b6"
DLL = "libnobodywho-godot-x86_64-pc-windows-msvc-release.dll"
DYLIB = "libnobodywho-universal.dylib"


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def fetch(url, path, expected):
    if path.exists() and sha(path) == expected:
        return
    path.parent.mkdir(exist_ok=True, parents=True)
    part = path.with_suffix(".part")
    subprocess.run(["curl", "-fsSL", "--retry", "4", "--retry-all-errors", "--connect-timeout", "30",
                    "--max-time", "480", "-o", str(part), url], check=True)
    if sha(part) != expected:
        part.unlink()
        raise RuntimeError("SHA-256 mismatch for " + path.name)
    part.replace(path)


def install(directory):
    source = directory / "nobody.zip"
    fetch(EXT_URL, source, EXT_SHA)
    with zipfile.ZipFile(source) as archive:
        def extract(name, dest):
            member, = [item for item in archive.namelist() if Path(item).name == name]
            with archive.open(member) as src, dest.open("wb") as out:
                shutil.copyfileobj(src, out)
            return dest
        if sys.platform == "darwin":
            slices = [extract(f"libnobodywho-godot-{arch}-apple-darwin-release.dylib", directory / arch)
                      for arch in ("aarch64", "x86_64")]
            mac = ADDON / DYLIB
            subprocess.run(["lipo", "-create", *slices, "-o", mac], check=True)
            subprocess.run(["codesign", "-fs", "-", "--timestamp=none", mac], check=True)
        elif sys.platform == "win32":
            extract(DLL, ADDON / DLL)
        elif sys.platform == "linux":
            name = "libnobodywho-godot-x86_64-unknown-linux-gnu-release.so"
            extract(name, ADDON / name)
        else:
            raise SystemExit("Supported targets are macOS Universal, Windows x64 and Linux x64")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--with-model", action="store_true")
    cli.add_argument("--model-only", action="store_true")
    args = cli.parse_args()
    if not args.model_only:
        with tempfile.TemporaryDirectory() as directory:
            install(Path(directory))
    if args.with_model or args.model_only:
        fetch(MODEL_URL, MODEL, MODEL_SHA)
        print("Verified", MODEL.name, MODEL_SHA)
