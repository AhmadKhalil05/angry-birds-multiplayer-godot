#!/usr/bin/env python3
"""Open two visible game instances and connect them on localhost."""
from pathlib import Path
import argparse
import os
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN") or shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot")
    parser.add_argument("--port", type=int, default=7777)
    args = parser.parse_args()
    if not Path(args.godot).is_file():
        parser.error("Godot was not found. Pass --godot /path/to/godot.")
    log_dir = ROOT / ".godot/lobby-demo"
    log_dir.mkdir(parents=True, exist_ok=True)
    for role, x in [("host", 20), ("client", 180)]:
        command = [args.godot, "--path", str(ROOT), "--resolution", "900x600",
                   "--position", f"{x},80", "--log-file", str(log_dir / f"{role}.log"),
                   "res://debug/LobbyDemo.tscn", "--", f"--lobby-role={role}",
                   f"--lobby-port={args.port}"]
        with (log_dir / f"{role}-console.log").open("w") as stream:
            subprocess.Popen(command, stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
    print("Opened Host and Guest. Click I'm ready in both windows, then Start match on Host.")
    print("Logs:", log_dir)


if __name__ == "__main__":
    main()
