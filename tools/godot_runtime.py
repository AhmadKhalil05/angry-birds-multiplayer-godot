"""Find the team's Godot 4.3 runtime; prevent accidental project upgrades."""
from pathlib import Path
import os
import re
import shutil
import subprocess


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


def resolve_godot(explicit=None):
    requested = explicit or os.environ.get("GODOT_BIN")
    candidates = [requested] if requested else [
        shutil.which("godot4.3"), shutil.which("godot43"),
        str(Path(__file__).resolve().parents[2] / "godot-runtimes/Godot-4.3.app/Contents/MacOS/Godot"),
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
