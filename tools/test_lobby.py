#!/usr/bin/env python3
"""Exercise real Godot peers, including cancellation, reconnection and capacity."""
from pathlib import Path
import argparse
import os
import socket
import subprocess
import tempfile
import time
from godot_runtime import report_ci_error, resolve_godot

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", help="Godot 4.7.2 executable (or set GODOT_BIN)")
    parser.add_argument("--offline", action="store_true", help="Only run scene and state checks, without opening sockets")
    args = parser.parse_args()
    try:
        args.godot = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))
    children = []
    checks = 0
    with tempfile.TemporaryDirectory(prefix="godot-lobby-") as temp:
        temp = Path(temp)

        def free_port():
            try:
                with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
                    sock.bind(("127.0.0.1", 0))
                    return sock.getsockname()[1]
            except PermissionError:
                parser.exit(2, "Network tests blocked: this environment does not allow local UDP ports. Run this command in your normal terminal.\n")

        def launch(case, role, port):
            output = temp / f"{case}-{role}.txt"
            stream = output.open("w")
            command = [args.godot, "--headless", "--resolution", "1280x720", "--path", str(ROOT), "--max-fps", "120",
                       "--log-file", str(temp / f"{case}-{role}.log")]
            if case == "navigation":
                command += ["res://debug/NavigationTests.tscn"]
            else:
                command += ["res://debug/LobbySmoke.tscn", "--", f"--case={case}", f"--role={role}", f"--port={port}"]
            process = subprocess.Popen(command, env={**os.environ, "AB_AI_DISABLED": "1"}, stdout=stream, stderr=subprocess.STDOUT)
            children.append((process, stream, output))
            return process, output

        def wait_for(output, token, timeout=8):
            deadline = time.monotonic() + timeout
            while time.monotonic() < deadline:
                if token in output.read_text():
                    return
                time.sleep(0.03)
            raise RuntimeError(f"Missing {token}:\n{output.read_text()}")

        def finish(process, output, timeout=18):
            nonlocal checks
            code = process.wait(timeout=timeout)
            text = output.read_text()
            if code or "SCRIPT ERROR" in text or "FAIL [" in text or "PASS " not in text:
                report_ci_error(text)
                raise RuntimeError(text)
            checks += text.count("CHECK [")
            print(next(line for line in text.splitlines() if line.startswith("PASS ")))

        try:
            for case in ["compile", "state", "assets", "navigation"]:
                process, output = launch(case, "host", 17877)
                finish(process, output)
            if args.offline:
                print(f"Offline checks passed ({checks} checks). Real peer transport was not tested.")
                return
            port = free_port()
            host, host_log = launch("session", "host", port)
            wait_for(host_log, "ROOM_OPEN")
            guest, guest_log = launch("session", "client", port)
            finish(guest, guest_log)
            finish(host, host_log)
            validation, validation_log = launch("validation", "client", free_port())
            finish(validation, validation_log)
            port = free_port()
            host, host_log = launch("capacity", "host", port)
            wait_for(host_log, "ROOM_OPEN")
            collision, collision_log = launch("capacity", "collision", port)
            finish(collision, collision_log)
            guest, guest_log = launch("capacity", "client", port)
            wait_for(host_log, "ROOM_FULL")
            third, third_log = launch("capacity", "third", port)
            finish(third, third_log)
            finish(guest, guest_log)
            finish(host, host_log)
            print(f"All lobby integration tests passed ({checks} checks, 11 process runs).")
        finally:
            for process, stream, _output in children:
                if process.poll() is None:
                    process.terminate()
                    process.wait(timeout=3)
                stream.close()


if __name__ == "__main__":
    main()
