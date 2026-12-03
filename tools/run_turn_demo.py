#!/usr/bin/env python3
"""Open the independent, interactive turn-manager demonstration."""
from pathlib import Path
import argparse
import os
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN") or shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot")
    args = parser.parse_args()
    if not Path(args.godot).is_file():
        parser.error("Godot was not found. Supply --godot /path/to/godot.")
    logs = ROOT / ".godot/turn-manager-demo"
    logs.mkdir(parents=True, exist_ok=True)
    with (logs / "console.log").open("w") as output:
        subprocess.Popen([
            args.godot, "--path", str(ROOT), "--resolution", "1100x700",
            "--log-file", str(logs / "engine.log"), "res://debug/TurnManagerDemo.tscn",
        ], stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
    print("Opened TurnManager test room. Try Launch, Single player, Two players, Restart and Finish level.")


if __name__ == "__main__":
    main()
