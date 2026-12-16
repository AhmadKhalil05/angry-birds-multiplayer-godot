"""Install pinned Godot 4.3 editor and release template on a disposable CI runner."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile

RELEASE = "https://github.com/godotengine/godot-builds/releases/download/4.3-stable"
# Published checksums from the 4.3-stable SHA512-SUMS.txt.
SHA512 = {
    "macos.universal.zip": "8a556637aa6b83a60473decdb43a448b214f31fd13318b6f7ba2ebc4cca4e40d1f7a933330ce40afa8d72273ef6a6f3a0e3b0f0abf8e1be3fe4f03119cae62c2",
    "win64.exe.zip": "ad09b7e19949327700dfbe64e35880a2a08091c0751277f5cc21b915e5df9b4fe93fb43c50d6bdfb9d16b46168592491aa698e0d2dbe9f92132e163dd77b97e1",
    "export_templates.tpz": "476366caf0fd45a8f24136cf9cf1dc0bc2b96f7c82d53e5f82200b55aefd07b286d283fd6f1ce29e0de70648c5a51d3b12f96c6d4fafd4e8c4878ecda6406d6a",
}


def download(directory, suffix):
    name = f"Godot_v4.3-stable_{suffix}"
    dest = directory / name
    subprocess.run(["curl", "-fsSL", "--retry", "3", "--connect-timeout", "30",
                    f"{RELEASE}/{name}", "-o", str(dest)], check=True)
    with dest.open("rb") as stream:
        if hashlib.file_digest(stream, "sha512").hexdigest() != SHA512[suffix]:
            raise RuntimeError(f"Godot checksum mismatch for {name}")
    return dest


def main():
    if os.environ.get("GITHUB_ACTIONS") != "true":
        raise SystemExit("For local builds use tools/build_desktop.py with installed Godot 4.3 templates.")
    root = Path(os.environ["RUNNER_TEMP"]) / "godot-4.3"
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
        engine = root / "Godot_v4.3-stable_win64_console.exe"
        data = Path(os.environ["APPDATA"])
        template = "windows_release_x86_64.exe"
    else:
        raise SystemExit(f"Unsupported runner {sys.platform}")
    if not engine.is_file():
        raise FileNotFoundError(engine)
    installed = data / "Godot/export_templates/4.3.stable"
    installed.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(download(root, "export_templates.tpz")) as templates:
        with templates.open(f"templates/{template}") as source, (installed / template).open("wb") as output:
            shutil.copyfileobj(source, output)
    with open(os.environ["GITHUB_ENV"], "a", encoding="utf-8") as environment:
        print(f"GODOT_BIN={engine}", file=environment)


if __name__ == "__main__":
    main()
