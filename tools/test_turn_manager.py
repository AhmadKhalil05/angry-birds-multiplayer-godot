#!/usr/bin/env python3
"""Run the independent Godot turn-rules suite without opening network sockets."""
from pathlib import Path
import argparse
import json
import shutil
import subprocess
import tempfile
from godot_runtime import report_ci_error, resolve_godot

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", help="Godot 4.7.2 executable (or set GODOT_BIN)")
    args = parser.parse_args()
    try:
        args.godot = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))
    total = 0
    with tempfile.TemporaryDirectory(prefix="godot-turn-manager-") as directory:
        # The rules suite must run even without this game's autoloads or assets.
        isolated = Path(directory) / "isolated"
        isolated.mkdir()
        (isolated / "project.godot").write_text('config_version=5\n\n[application]\nconfig/name="Isolated TurnManager Tests"\n')
        for relative in ["scenes/game/network/TurnManager.gd", "scenes/game/network/TurnManager.tscn", "debug/TurnManagerTests.gd"]:
            destination = isolated / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / relative, destination)
        for suite in ["TurnManagerTests", "TurnManagerDemoTests"]:
            project = isolated if suite == "TurnManagerTests" else ROOT
            result = subprocess.run([
                args.godot, "--headless", "--resolution", "1280x720", "--max-fps", "120", "--path", str(project),
                "--log-file", str(Path(directory) / f"{suite}.log"),
                "--script", f"res://debug/{suite}.gd",
            ], capture_output=True, text=True, timeout=30)
            output = result.stdout + result.stderr
            marker = "TURN_TEST_RESULT:"
            summaries = [line[len(marker):] for line in output.splitlines() if line.startswith(marker)]
            if result.returncode or not summaries or "SCRIPT ERROR" in output:
                report_ci_error(output)
                print(output)
                raise SystemExit(result.returncode or 1)
            summary = json.loads(summaries[-1])
            if summary["failures"]:
                report_ci_error(output)
                print(output)
                raise SystemExit(1)
            total += summary["checks"]
            scope = "isolated project" if suite == "TurnManagerTests" else "game project demo"
            print(f"PASS {suite}: {summary['checks']} checks ({scope}).")
    print(f"PASS TurnManager v1: {total} checks. No sockets or gameplay scene required.")


if __name__ == "__main__":
    main()
