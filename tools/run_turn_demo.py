#!/usr/bin/env python3
"""Open the independent, interactive turn-manager demonstration."""
from pathlib import Path
import argparse
import subprocess
from godot_runtime import resolve_godot

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", help="Godot 4.7.2 executable (or set GODOT_BIN)")
    args = parser.parse_args()
    try:
        args.godot = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))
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
