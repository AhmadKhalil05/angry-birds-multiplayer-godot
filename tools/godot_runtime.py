"""Find the team's Godot 4.3 runtime; prevent accidental project upgrades."""
from pathlib import Path
import os
import re
import shutil
import subprocess


def resolve_godot(explicit=None):
    requested = explicit or os.environ.get("GODOT_BIN")
    candidates = [requested] if requested else [
        shutil.which("godot4.3"), shutil.which("godot43"),
        "/Applications/Godot-4.3.app/Contents/MacOS/Godot",
        "/Applications/Godot4.3.app/Contents/MacOS/Godot",
        shutil.which("godot"), shutil.which("godot4"),
        "/Applications/Godot.app/Contents/MacOS/Godot",
    ]
    found = []
    for candidate in dict.fromkeys(value for value in candidates if value):
        path = Path(candidate).expanduser()
        if path.suffix == ".app":
            path = path / "Contents/MacOS/Godot"
        if not path.is_file():
            resolved = shutil.which(str(path))
            if not resolved:
                continue
            path = Path(resolved)
        try:
            result = subprocess.run([str(path), "--version"], capture_output=True, text=True, timeout=10)
        except (OSError, subprocess.TimeoutExpired):
            found.append(f"{path}: could not read version")
            continue
        version = result.stdout.strip()
        if result.returncode == 0 and re.match(r"^4\.3(?:\.|$)", version):
            return str(path.resolve())
        found.append(f"{path}: {version or 'could not start runtime'}")
    detail = "; ".join(found)
    raise RuntimeError(
        "This project requires Godot 4.3. Supply --godot /path/to/Godot4.3 or set GODOT_BIN. "
        + ("Detected: " + detail if detail else "No matching runtime was found.")
    )
