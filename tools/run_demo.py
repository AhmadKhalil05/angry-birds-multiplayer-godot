#!/usr/bin/env python3
"""Launch Angry Birds Multiplayer (offline on-device NobodyWho AI companion).

No backend proxy, internet connection, or API key is required. Optionally pass
--model <path.gguf> to override which verified GGUF model is loaded via AB_AI_MODEL_PATH.
"""
from __future__ import annotations

import argparse
import os
from pathlib import Path
import subprocess

from godot_runtime import resolve_godot
from run_lobby import ROOT, open_lobby, prepare
from verify_gguf import inspect_gguf


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Godot 4.6+/4.7 executable or .app")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--lobby", action="store_true", help="Open connected Host and Guest windows")
    mode.add_argument("--smoke-test", action="store_true", help="Verify local NobodyWho replies headlessly")
    parser.add_argument("--port", type=int, default=7777)
    parser.add_argument("--model", type=Path, help="Optional path to a .gguf model override (sets AB_AI_MODEL_PATH)")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error("Port must be between 1 and 65535")

    try:
        engine = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))

    env = dict(os.environ)
    if args.model is not None:
        if not args.model.is_file():
            parser.error(f"Model file not found: {args.model}")
        info = inspect_gguf(args.model, compute_sha256=False)
        if not (info["has_chat_template"] and info["chat_template_has_roles"]):
            parser.error(f"Model is missing a valid role-aware tokenizer.chat_template: {args.model}")
        env["AB_AI_MODEL_PATH"] = str(args.model.resolve())

    logs = prepare(engine, env)
    games: list[subprocess.Popen] = []
    try:
        if args.smoke_test:
            command = [engine, "--headless", "--path", str(ROOT), "--max-fps", "60", "res://debug/LiveCoachSmoke.tscn"]
            result = subprocess.run(command, env=env, timeout=180, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            print(result.stdout)
            if result.returncode or "LIVE_COACH_OK" not in result.stdout or "SCRIPT ERROR" in result.stdout:
                raise SystemExit("Live local Coach check failed")
            return
        if args.lobby:
            games = open_lobby(engine, args.port, logs, env)
        else:
            games = [subprocess.Popen([engine, "--path", str(ROOT)], env=env)]
        codes = [game.wait() for game in games]
        if any(codes):
            raise SystemExit(f"Godot exited with {codes}. Check {logs}.")
    finally:
        for game in games:
            if game.poll() is None:
                game.terminate()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("Demo closed.")
