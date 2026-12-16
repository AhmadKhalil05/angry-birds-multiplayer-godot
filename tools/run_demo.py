#!/usr/bin/env python3
"""Launch Godot and a private, temporary Coach proxy for this demo."""
import argparse
import getpass
from http.server import ThreadingHTTPServer
import json
import os
import secrets
import subprocess
import sys
from threading import Thread
from urllib import request

from godot_runtime import resolve_godot
from run_lobby import ROOT, open_lobby, prepare

sys.path.insert(0, str(ROOT))
from ai_proxy.server import ProxyApp, create_handler, load_env  # noqa: E402


def game_environment():
    hidden = {"GEMINI_API_KEY", "OPENAI_API_KEY", "GROQ_API_KEY", "AI_PROXY_TOKEN",
              "AB_AI_PROXY_TOKEN", "AB_AI_PROXY_URL"}
    return {key: value for key, value in os.environ.items() if key not in hidden}


def warm_model(app):
    body = json.dumps({"model": app.model, "keep_alive": "15m"}).encode()
    req = request.Request(app.ollama_url.rstrip("/") + "/api/generate", data=body,
                          headers={"Content-Type": "application/json"})
    try:
        with request.urlopen(req, timeout=90) as response:
            if response.status != 200:
                raise ValueError("Could not load model")
    except (OSError, ValueError) as exc:
        raise SystemExit(f"Start Ollama and run 'ollama pull {app.model}' first.") from exc


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Godot 4.3 executable or .app")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--lobby", action="store_true", help="Open connected Host and Guest windows")
    mode.add_argument("--smoke-test", action="store_true", help="Verify real Coach replies headlessly")
    parser.add_argument("--port", type=int, default=7777)
    provider = parser.add_mutually_exclusive_group()
    provider.add_argument("--gemini", action="store_true", help="Use Gemini and prompt privately for a missing key")
    provider.add_argument("--ollama", nargs="?", const="qwen2.5:1.5b", metavar="MODEL",
                          help="Use an installed local Ollama model")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error("Port must be between 1 and 65535")
    try:
        engine = resolve_godot(args.godot)
    except RuntimeError as error:
        parser.error(str(error))

    cfg = load_env()
    if args.ollama:
        cfg.update(AI_PROVIDER="ollama", AI_MODEL=args.ollama)
    elif args.gemini:
        if cfg.get("AI_PROVIDER") != "gemini":
            cfg.pop("AI_MODEL", None)
        cfg["AI_PROVIDER"] = "gemini"
        if not ProxyApp(cfg).is_configured():
            if not sys.stdin.isatty():
                parser.error("Set GEMINI_API_KEY or start the demo in an interactive terminal")
            cfg["GEMINI_API_KEY"] = getpass.getpass("Gemini key for this session (hidden): ").strip()
    cfg["AI_PROXY_TOKEN"] = secrets.token_urlsafe(24)
    app = ProxyApp(cfg)
    if not app.is_configured():
        parser.error("Choose --gemini, --ollama or configure ai_proxy/.env. For play without AI, use tools/run_lobby.py.")
    env = game_environment()
    logs = prepare(engine, env)
    if app.provider == "ollama":
        print("Loading local model...", flush=True)
        warm_model(app)
    # An ephemeral loopback port avoids collisions with existing proxies.
    with ThreadingHTTPServer(("127.0.0.1", 0), create_handler(app)) as proxy:
        env["AB_AI_PROXY_URL"] = "http://127.0.0.1:" + str(proxy.server_port)
        env["AB_AI_PROXY_TOKEN"] = app.proxy_token
        Thread(target=proxy.serve_forever, daemon=True).start()
        print(f"Coach proxy started ({app.provider}, {app.model}). Keep this terminal open.", flush=True)
        games = []
        try:
            if args.smoke_test:
                command = [engine, "--headless", "--path", str(ROOT), "--max-fps", "60",
                           "res://debug/LiveCoachSmoke.tscn"]
                result = subprocess.run(command, env=env, timeout=115, text=True,
                                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                print(result.stdout)
                if result.returncode or "LIVE_COACH_OK" not in result.stdout or "SCRIPT ERROR" in result.stdout:
                    raise SystemExit("Live Coach check failed")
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
            proxy.shutdown()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("Demo closed.")
