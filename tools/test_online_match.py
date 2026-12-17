#!/usr/bin/env python3
"""Play real two-process ENet matches, validate replication, and kill peers in flight."""
import argparse
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time

from godot_runtime import report_ci_error, resolve_godot

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", help="Godot 4.7.2 executable (or set GODOT_BIN)")
    parser.add_argument("--case", choices=["all", "match", "draw_rematch", "host_loss", "guest_loss", "menu", "reconnect", "timeout", "cup"], default="all")
    parser.add_argument("--level", type=int, choices=range(1, 9), default=1)
    parser.add_argument("--output-dir", type=Path, help="Retain peer logs in this directory")
    parser.add_argument("--capture", action="store_true", help="Render real peer windows and save screenshots (requires a display)")
    args = parser.parse_args()
    try:
        engine = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))
    cases = [(args.case, args.level)] if args.case != "all" else (
        [("draw_rematch", 1)] + [("match", level) for level in range(1, 9)]
        + [("menu", 1), ("host_loss", 1), ("guest_loss", 1), ("reconnect", 1), ("timeout", 1), ("cup", 1)]
    )
    checks = 0
    failed_cases = []
    with tempfile.TemporaryDirectory(prefix="godot-online-") as temporary:
        directory = args.output_dir or Path(temporary)
        directory.mkdir(parents=True, exist_ok=True)
        for resolution in ([] if args.capture else ["1280x720", "960x540", "1920x1080", "2560x1440"]):
            result = subprocess.run([
                engine, "--headless", "--path", str(ROOT), "--resolution", resolution,
                "--fixed-fps", "120", "--log-file", str(directory / f"protocol-{resolution}.log"),
                "res://debug/MatchProtocolTests.tscn",
            ], env={**os.environ, "AB_AI_DISABLED": "1"}, capture_output=True, text=True, timeout=45)
            output = result.stdout + result.stderr
            summaries = [line.split(":", 1)[1] for line in output.splitlines() if line.startswith("MATCH_PROTOCOL_RESULT:")]
            if result.returncode or not summaries or "SCRIPT ERROR" in output or "FAIL [" in output:
                report_ci_error(output)
                raise RuntimeError(output)
            summary = json.loads(summaries[-1])
            if summary["failures"]:
                raise RuntimeError(output)
            checks += summary["checks"]
            print(f"Match protocol: {summary['checks']} checks passed at {resolution}.", flush=True)
        if not args.capture:
            result = subprocess.run([
                engine, "--headless", "--path", str(ROOT), "--fixed-fps", "60",
                "--log-file", str(directory / "duel-cup.log"), "res://debug/DuelCupTests.tscn",
            ], env={**os.environ, "AB_AI_DISABLED": "1"}, capture_output=True, text=True, timeout=90)
            output = result.stdout + result.stderr
            summaries = [line.split(":", 1)[1] for line in output.splitlines() if line.startswith("DUEL_CUP_RESULT:")]
            if result.returncode or not summaries or "SCRIPT ERROR" in output or "FAIL [" in output:
                report_ci_error(output)
                raise RuntimeError(output)
            summary = json.loads(summaries[-1])
            checks += summary["checks"]
            print(f"Hands, powers and fort stability: {summary['checks']} checks passed.", flush=True)
        for case, level in cases:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
                sock.bind(("127.0.0.1", 0))
                port = sock.getsockname()[1]
            children = {}
            outputs = {}
            streams = []

            def launch(role):
                path = directory / f"{case}-{level}-{role}.txt"
                stream = path.open("w")
                streams.append(stream)
                outputs[role] = path
                display_options = (["--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3", "--audio-driver", "Dummy"]
                                   if args.capture else ["--headless"])
                command = [engine, *display_options, "--path", str(ROOT), "--resolution", "1280x720",
                           "--max-fps", "120", "--log-file", str(path.with_suffix(".engine.log")),
                           "res://debug/OnlineMatchSmoke.tscn", "--", f"--role={role}",
                           f"--case={case}", f"--level={level}", f"--port={port}"]
                children[role] = subprocess.Popen(command, env={**os.environ, "AB_AI_DISABLED": "1"}, stdout=stream, stderr=subprocess.STDOUT)

            def wait_for(role, marker, timeout=15):
                deadline = time.monotonic() + timeout
                while time.monotonic() < deadline:
                    text = outputs[role].read_text()
                    if marker in text:
                        return
                    if children[role].poll() is not None:
                        raise RuntimeError(f"{role} exited before {marker}:\n{text}")
                    time.sleep(0.04)
                raise RuntimeError(f"{role} never reported {marker}:\n{outputs[role].read_text()}")

            def finish(role):
                nonlocal checks
                code = children[role].wait(timeout=480 if case == "cup" else 140)
                output = outputs[role].read_text()
                summaries = [line.split(":", 1)[1] for line in output.splitlines() if line.startswith("ONLINE_TEST_RESULT:")]
                if code or not summaries or "SCRIPT ERROR" in output or "FAIL [" in output:
                    report_ci_error(output)
                    raise RuntimeError(output)
                result = json.loads(summaries[-1])
                if result["failures"]:
                    raise RuntimeError(output)
                checks += result["checks"]
                print(f"Online {case}, level {level}, {role}: {result['checks']} checks passed.", flush=True)

            try:
                launch("host")
                wait_for("host", "ROOM_OPEN")
                launch("client")
                if case in ["host_loss", "guest_loss"]:
                    survivor = "client" if case == "host_loss" else "host"
                    departed = "host" if survivor == "client" else "client"
                    wait_for(survivor, "IN_FLIGHT", timeout=20)
                    children[departed].kill()
                    children[departed].wait(timeout=4)
                    finish(survivor)
                else:
                    finish("client")
                    finish("host")
            except Exception as error:
                for role, path in outputs.items():
                    print(f"Peer output ({role}):\n{path.read_text()}", flush=True)
                failed_cases.append(f"{case}/level-{level}: {error}")
            finally:
                for process in children.values():
                    if process.poll() is None:
                        process.terminate()
                        process.wait(timeout=4)
                for stream in streams:
                    stream.close()
    if failed_cases:
        raise SystemExit("Online scenarios failed:\n" + "\n".join(failed_cases))
    print(f"Real online-match acceptance: {checks} checks passed across {len(cases)} two-process scenarios.")


if __name__ == "__main__":
    main()
