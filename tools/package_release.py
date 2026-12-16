#!/usr/bin/env python3
"""Export Angry Birds Multiplayer and bundle the verified GGUF sidecar outside .pck.

Windows layout:
  <out>/FortressCup-Windows-x64/
    FortressCup.exe
    FortressCup.pck
    libnobodywho-godot-x86_64-pc-windows-msvc-release.dll
    models/<model>.gguf
    licenses/qwen3_apache2.txt
    licenses/nobodywho_eupl_1.2.txt
    README.md

macOS layout:
  <out>/FortressCup.app/
    Contents/
      MacOS/FortressCup
      Frameworks/libnobodywho-godot-*-apple-darwin-release.dylib
      Resources/
        FortressCup.pck
        models/<model>.gguf
        licenses/qwen3_apache2.txt
        licenses/nobodywho_eupl_1.2.txt
"""
from __future__ import annotations

import argparse
from pathlib import Path
import shutil
import subprocess
import sys

from godot_runtime import resolve_godot
from verify_gguf import inspect_gguf

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_MODEL = "Qwen_Qwen3-1.7B-Q4_K_M.gguf"


def _copy_licenses(dest_dir: Path) -> None:
    lic_dir = dest_dir / "licenses"
    lic_dir.mkdir(parents=True, exist_ok=True)
    for src in (ROOT / "assets/licenses").glob("*"):
        if src.is_file():
            shutil.copy2(src, lic_dir / src.name)


def _verify_model(model_path: Path) -> None:
    if not model_path.is_file():
        raise SystemExit(f"Model file not found: {model_path}")
    info = inspect_gguf(model_path, compute_sha256=False)
    if not (info["has_chat_template"] and info["chat_template_has_roles"]):
        raise SystemExit(f"Model is missing a valid role-aware tokenizer.chat_template: {model_path}")
    print(f"Verified GGUF: {model_path.name} ({info['size_gb']} GB, arch={info['architecture']}, tools={info['chat_template_supports_tools']})")


def _strip_debug_symbols(directory: Path) -> None:
    for pdb in directory.rglob("*.pdb"):
        pdb.unlink()
        print(f"Removed debug symbol file: {pdb.name}")


def package_windows(godot: str, model_path: Path, out_dir: Path) -> Path:
    dest = out_dir / "FortressCup-Windows-x64"
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True, exist_ok=True)
    exe_path = dest / "FortressCup.exe"
    subprocess.run(
        [godot, "--headless", "--path", str(ROOT), "--export-release", "Windows Desktop", str(exe_path)],
        check=True,
    )
    _strip_debug_symbols(dest)
    models_dir = dest / "models"
    models_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(model_path, models_dir / model_path.name)
    _copy_licenses(dest)
    shutil.copy2(ROOT / "README.md", dest / "README.md")
    print(f"Windows package ready: {dest}")
    return dest


def package_macos(godot: str, model_path: Path, out_dir: Path) -> Path:
    out_dir.mkdir(parents=True, exist_ok=True)
    app_zip_or_dir = out_dir / "FortressCup.app"
    if app_zip_or_dir.exists():
        shutil.rmtree(app_zip_or_dir)
    subprocess.run(
        [godot, "--headless", "--path", str(ROOT), "--export-release", "macOS", str(app_zip_or_dir)],
        check=True,
    )
    if not app_zip_or_dir.is_dir():
        raise SystemExit(
            f"Expected macOS .app bundle directory at {app_zip_or_dir}. "
            "Export as .app on macOS before placing the sidecar model into Contents/Resources/models/ and signing."
        )
    res_dir = app_zip_or_dir / "Contents/Resources"
    models_dir = res_dir / "models"
    models_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(model_path, models_dir / model_path.name)
    _copy_licenses(res_dir)
    print(f"macOS bundle ready (codesign AFTER adding sidecar model): {app_zip_or_dir}")
    return app_zip_or_dir


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform", choices=["windows", "macos"], required=True)
    parser.add_argument("--godot", help="Path to Godot 4.6+/4.7 executable")
    parser.add_argument("--model", type=Path, default=ROOT / "models" / DEFAULT_MODEL)
    parser.add_argument("--out", type=Path, default=ROOT / "builds")
    args = parser.parse_args()

    _verify_model(args.model)
    godot = resolve_godot(args.godot)
    if args.platform == "windows":
        package_windows(godot, args.model, args.out)
    else:
        package_macos(godot, args.model, args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
