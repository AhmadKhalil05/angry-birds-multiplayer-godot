"""Resolve the stable engine pinned by the project."""
from pathlib import Path
import os
import re
import shutil
import subprocess

VERSION = (Path(__file__).resolve().parents[1] / ".godot-version").read_text().strip()
ENGINE_VERSION = tuple(map(int, VERSION.split(".")))


def report_ci_error(output):
    """Expose the first engine/test failure in public GitHub job annotations."""
    if os.environ.get("GITHUB_ACTIONS") != "true":
        return
    markers = ("SCRIPT ERROR", "FAIL [", "TURN FAIL", "TURN DEMO FAIL")
    issue = next(
        (line for line in output.splitlines() if any(marker in line for marker in markers)),
        "Godot test failed; inspect the job log.",
    )
    escaped = issue.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
    print("::error title=Godot test failure::" + escaped, flush=True)


def matches_version(text):
    # Godot reports e.g. 4.7.2.stable.official.ed1daf0bf or a bare release number.
    return bool(re.fullmatch(re.escape(VERSION) + r"(?:\.stable(?:\.[\w-]+)*)?", text.strip()))


def resolve_godot(explicit=None):
    requested = explicit or os.environ.get("GODOT_BIN")
    candidates = [requested] if requested else [
        shutil.which(f"godot{VERSION}"), shutil.which("godot4.7"), shutil.which("godot47"),
        f"/Applications/Godot-{VERSION}.app/Contents/MacOS/Godot",
        str(Path(__file__).resolve().parents[2] / "godot-runtimes/Godot-4.7.app/Contents/MacOS/Godot"),
        "/Applications/Godot-4.7.app/Contents/MacOS/Godot",
        "/Applications/Godot.app/Contents/MacOS/Godot",
        shutil.which("godot4"), shutil.which("godot"),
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
        if result.returncode == 0 and matches_version(version):
            return str(path.resolve())
        found.append(f"{path}: {version or 'could not start runtime'}")
    detail = "; ".join(found)
    raise RuntimeError(
        f"This project uses Godot {VERSION} stable. "
        f"Supply --godot /path/to/Godot{VERSION} or set GODOT_BIN. "
        + ("Detected: " + detail if detail else "No matching runtime was found.")
    )
