#!/usr/bin/env python3
"""Open two visible game instances and connect them on localhost."""
from pathlib import Path
import argparse
import subprocess
from godot_runtime import resolve_godot

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", help="Godot 4.3 executable (or set GODOT_BIN)")
    parser.add_argument("--port", type=int, default=7777)
    parser.add_argument("--prepare-only", action="store_true", help="Import assets and validate scripts without opening game windows")
    args = parser.parse_args()
    try:
        args.godot = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))
    log_dir = prepare(args.godot)
    if args.prepare_only:
        print("Project assets are ready.")
        return
    open_lobby(args.godot, args.port, log_dir)


def prepare(engine, env=None):
    log_dir = ROOT / ".godot/lobby-demo"
    log_dir.mkdir(parents=True, exist_ok=True)
    print("Importing project assets with Godot 4.3...", flush=True)
    imported = subprocess.run([
        engine, "--headless", "--editor", "--path", str(ROOT), "--import", "--quit",
    ], env=env, capture_output=True, text=True, timeout=180)
    output = imported.stdout + imported.stderr
    (log_dir / "import.log").write_text(output)
    if imported.returncode or any(marker in output for marker in ["SCRIPT ERROR", "Parse Error", "Failed to load", "Error importing"]):
        raise SystemExit("Project import failed. See " + str(log_dir / "import.log") + "\n" + output[-4000:])
    probe = subprocess.run([
        engine, "--headless", "--path", str(ROOT), "--script", "res://debug/LaunchCheck.gd",
    ], env=env, capture_output=True, text=True, timeout=30)
    output = probe.stdout + probe.stderr
    (log_dir / "startup-check.log").write_text(output)
    if probe.returncode or "READY_FOR_LAUNCH" not in output or any(marker in output for marker in ["SCRIPT ERROR", "Parse Error", "Failed to load"]):
        raise SystemExit("Startup validation failed. See " + str(log_dir / "startup-check.log") + "\n" + output[-4000:])
    return log_dir


def open_lobby(engine, port, log_dir, env=None):
    children = []
    for role, x in [("host", 20), ("client", 180)]:
        command = [engine, "--path", str(ROOT), "--resolution", "960x540",
                   "--position", f"{x},80", "--log-file", str(log_dir / f"{role}.log"),
                   "res://debug/LobbyDemo.tscn", "--", f"--lobby-role={role}",
                   f"--lobby-port={port}"]
        with (log_dir / f"{role}-console.log").open("w") as stream:
            children.append(subprocess.Popen(command, env=env, stdout=stream, stderr=subprocess.STDOUT, start_new_session=True))
    print("Opened Host and Guest. Click I'm ready in both windows, then Start match on Host.")
    print("Logs:", log_dir, flush=True)
    return children


if __name__ == "__main__":
    main()
