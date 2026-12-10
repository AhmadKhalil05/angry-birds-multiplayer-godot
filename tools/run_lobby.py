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
    args = parser.parse_args()
    try:
        args.godot = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))
    log_dir = ROOT / ".godot/lobby-demo"
    log_dir.mkdir(parents=True, exist_ok=True)
    for role, x in [("host", 20), ("client", 180)]:
        command = [args.godot, "--path", str(ROOT), "--resolution", "960x540",
                   "--position", f"{x},80", "--log-file", str(log_dir / f"{role}.log"),
                   "res://debug/LobbyDemo.tscn", "--", f"--lobby-role={role}",
                   f"--lobby-port={args.port}"]
        with (log_dir / f"{role}-console.log").open("w") as stream:
            subprocess.Popen(command, stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
    print("Opened Host and Guest. Click I'm ready in both windows, then Start match on Host.")
    print("Logs:", log_dir)


if __name__ == "__main__":
    main()
