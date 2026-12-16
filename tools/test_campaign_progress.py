#!/usr/bin/env python3
"""Exercise selection and campaign persistence across separate Godot 4.7.2 processes."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

from godot_runtime import report_ci_error, resolve_godot

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", help="Godot 4.7.2 executable (or set GODOT_BIN)")
    args = parser.parse_args()
    try:
        engine = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))
    with tempfile.TemporaryDirectory(prefix="godot-progress-") as directory:
        for resolution in ["1280x720", "960x540"]:
            for mode in ["write", "read"]:
                result = subprocess.run([
                    engine, "--headless", "--path", str(ROOT), "--resolution", resolution,
                    "--fixed-fps", "120", "--log-file", str(Path(directory) / f"{resolution}-{mode}.log"),
                    "res://debug/ProgressTests.tscn", "--", f"--mode={mode}",
                    f"--save-path={Path(directory) / (resolution + '.cfg')}",
                ], env={**os.environ, "AB_AI_DISABLED": "1"}, capture_output=True, text=True, timeout=45)
                output = result.stdout + result.stderr
                summaries = [line.split(":", 1)[1] for line in output.splitlines() if line.startswith("PROGRESS_TEST_RESULT:")]
                if result.returncode or not summaries or "SCRIPT ERROR" in output:
                    report_ci_error(output)
                    raise SystemExit(output)
                summary = json.loads(summaries[-1])
                if summary["failures"]:
                    report_ci_error(output)
                    raise SystemExit(output)
                print(f"Campaign progress ({mode}): {summary['checks']} checks passed at {resolution}.")


if __name__ == "__main__":
    main()
