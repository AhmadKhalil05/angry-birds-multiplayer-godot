#!/usr/bin/env python3
"""Local AI proxy for Angry Birds Multiplayer.

Keeps LLM API keys out of Godot client builds, enforces rate limits and
response caps, validates structured JSON outputs, caches repeated questions,
and optionally transcribes push-to-talk WAV audio.
"""
from __future__ import annotations

import base64
from collections import OrderedDict, deque
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import time
from typing import Any
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parent
SYSTEM_PROMPT = (
    "You are Red from Angry Birds acting as a grumpy, sharp-eyed tactical coach. "
    "Analyze the 2D physics snapshot (slingshot at x=255, y=528; ground at y=624; "
    "x increases right, y increases downward). GLASS breaks easiest, WOOD is medium, "
    "STONE is heavy/resistant, and armored pigs need stronger or indirect hits. "
    "Give concise 1-2 sentence advice grounded ONLY in the snapshot. "
    "Respond strictly as JSON with keys: reply (string, <=240 chars), "
    "suggested_angle_deg (int 5..75 or null), suggested_power_pct (int 25..100 or null), "
    "target_hint (string <=48 chars or null), mood ('confident'|'cautious'|'amused')."
)


def load_env(env_path: Path | None = None) -> dict[str, str]:
    """Load key=value pairs from .env without overriding real environment variables."""
    values = dict(os.environ)
    path = env_path or (ROOT / ".env")
    if not path.is_file():
        return values
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip().strip('"').strip("'")
        if key and key not in values:
            values[key] = val
    return values


def clamp_chat_payload(raw: Any) -> dict[str, Any]:
    """Normalize and clamp LLM JSON output so Godot always gets a safe schema."""
    if isinstance(raw, str):
        cleaned = raw.strip()
        fenced = re.search(r"\{.*\}", cleaned, re.DOTALL)
        if fenced:
            cleaned = fenced.group(0)
        try:
            raw = json.loads(cleaned)
        except json.JSONDecodeError:
            raw = {"reply": cleaned}
    if not isinstance(raw, dict):
        raw = {}

    reply = str(raw.get("reply", "")).strip()
    if not reply:
        reply = "Aim low at the weakest support block near the pigs."
    reply = reply[:280]

    angle = raw.get("suggested_angle_deg")
    if isinstance(angle, (int, float)) and not isinstance(angle, bool):
        angle = max(5, min(75, int(round(angle))))
    else:
        angle = None

    power = raw.get("suggested_power_pct")
    if isinstance(power, (int, float)) and not isinstance(power, bool):
        power = max(25, min(100, int(round(power))))
    else:
        power = None

    target_hint = raw.get("target_hint")
    target_hint = str(target_hint).strip()[:60] if target_hint is not None else ""
    if not target_hint:
        target_hint = None

    mood = str(raw.get("mood", "confident")).strip().lower()
    if mood not in ("confident", "cautious", "amused"):
        mood = "confident"

    return {
        "reply": reply,
        "suggested_angle_deg": angle,
        "suggested_power_pct": power,
        "target_hint": target_hint,
        "mood": mood,
    }


def make_cache_key(provider: str, model: str, snapshot: dict[str, Any], question: str) -> str:
    """Build a deterministic cache key from level state and normalized prompt."""
    sig = {
        "provider": provider,
        "model": model,
        "level": snapshot.get("level_path", snapshot.get("level_title", "")),
        "birds": snapshot.get("birds_left", 0),
        "pigs": len(snapshot.get("pigs", [])),
        "blocks": len(snapshot.get("blocks", [])),
        "q": " ".join(question.lower().split())[:200],
    }
    encoded = json.dumps(sig, sort_keys=True).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()


class TTLCache:
    """Bounded in-memory cache with expiration."""

    def __init__(self, max_entries: int = 128, ttl_seconds: int = 300) -> None:
        self.max_entries = max_entries
        self.ttl_seconds = ttl_seconds
        self._items: OrderedDict[str, tuple[float, dict[str, Any]]] = OrderedDict()

    def get(self, key: str, now: float | None = None) -> dict[str, Any] | None:
        ts = time.monotonic() if now is None else now
        entry = self._items.get(key)
        if entry is None:
            return None
        expires_at, payload = entry
        if ts >= expires_at:
            self._items.pop(key, None)
            return None
        self._items.move_to_end(key)
        return dict(payload)

    def put(self, key: str, value: dict[str, Any], now: float | None = None) -> None:
        ts = time.monotonic() if now is None else now
        self._items[key] = (ts + self.ttl_seconds, dict(value))
        self._items.move_to_end(key)
        while len(self._items) > self.max_entries:
            self._items.popitem(last=False)


class RateLimiter:
    """Sliding-window requests-per-minute limiter."""

    def __init__(self, max_rpm: int = 15, window_seconds: float = 60.0) -> None:
        self.max_rpm = max(1, max_rpm)
        self.window_seconds = window_seconds
        self._hits: deque[float] = deque()

    def allow(self, now: float | None = None) -> bool:
        ts = time.monotonic() if now is None else now
        cutoff = ts - self.window_seconds
        while self._hits and self._hits[0] <= cutoff:
            self._hits.popleft()
        if len(self._hits) >= self.max_rpm:
            return False
        self._hits.append(ts)
        return True


def build_user_prompt(snapshot: dict[str, Any], question: str) -> str:
    compact = json.dumps(snapshot, separators=(",", ":"), ensure_ascii=True)[:2200]
    return f"Level snapshot: {compact}\nPlayer asks: {question[:300]}"


def call_gemini_chat(
    api_key: str, model: str, snapshot: dict[str, Any], question: str, history: list[dict[str, Any]]
) -> dict[str, Any]:
    contents: list[dict[str, Any]] = []
    for turn in history[-4:]:
        role = "model" if turn.get("role") == "assistant" else "user"
        text = str(turn.get("text", "")).strip()[:300]
        if text:
            contents.append({"role": role, "parts": [{"text": text}]})
    contents.append({"role": "user", "parts": [{"text": build_user_prompt(snapshot, question)}]})

    body = {
        "system_instruction": {"parts": [{"text": SYSTEM_PROMPT}]},
        "contents": contents,
        "generationConfig": {
            "temperature": 0.4,
            "maxOutputTokens": 220,
            "responseMimeType": "application/json",
        },
    }
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    req = urllib.request.Request(
        url,
        data=json.dumps(body).encode("utf-8"),
        headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=12) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    candidates = data.get("candidates") or []
    parts = (candidates[0].get("content") or {}).get("parts") or [] if candidates else []
    text = "".join(str(p.get("text", "")) for p in parts)
    return clamp_chat_payload(text)


def call_ollama_chat(
    ollama_url: str, model: str, snapshot: dict[str, Any], question: str, history: list[dict[str, Any]]
) -> dict[str, Any]:
    messages: list[dict[str, str]] = [{"role": "system", "content": SYSTEM_PROMPT}]
    for turn in history[-4:]:
        role = "assistant" if turn.get("role") == "assistant" else "user"
        text = str(turn.get("text", "")).strip()[:300]
        if text:
            messages.append({"role": role, "content": text})
    messages.append({"role": "user", "content": build_user_prompt(snapshot, question)})

    body = {"model": model, "messages": messages, "stream": False, "format": "json"}
    req = urllib.request.Request(
        f"{ollama_url.rstrip('/')}/api/chat",
        data=json.dumps(body).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    content = (data.get("message") or {}).get("content", "")
    return clamp_chat_payload(content)


def call_gemini_stt(api_key: str, model: str, wav_bytes: bytes) -> str:
    b64 = base64.b64encode(wav_bytes).decode("ascii")
    body = {
        "contents": [
            {
                "role": "user",
                "parts": [
                    {
                        "text": (
                            "Transcribe the player's spoken question about this Angry Birds level. "
                            "Return ONLY the clean transcript text, nothing else."
                        )
                    },
                    {"inlineData": {"mimeType": "audio/wav", "data": b64}},
                ],
            }
        ],
        "generationConfig": {"temperature": 0.0, "maxOutputTokens": 120},
    }
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    req = urllib.request.Request(
        url,
        data=json.dumps(body).encode("utf-8"),
        headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    candidates = data.get("candidates") or []
    parts = (candidates[0].get("content") or {}).get("parts") or [] if candidates else []
    return "".join(str(p.get("text", "")) for p in parts).strip()[:300]


class ProxyApp:
    """Stateful proxy runtime shared across request handler threads."""

    def __init__(self, env: dict[str, str] | None = None) -> None:
        cfg = env if env is not None else load_env()
        self.provider = cfg.get("AI_PROVIDER", "gemini").strip().lower()
        default_model = "gemini-2.5-flash" if self.provider == "gemini" else "qwen2.5:3b"
        self.model = cfg.get("AI_MODEL", default_model).strip() or default_model
        self.gemini_key = cfg.get("GEMINI_API_KEY", "").strip()
        self.ollama_url = cfg.get("OLLAMA_URL", "http://127.0.0.1:11434").strip()
        self.cache = TTLCache(ttl_seconds=int(cfg.get("AI_CACHE_TTL", "300")))
        self.limiter = RateLimiter(max_rpm=int(cfg.get("AI_MAX_RPM", "15")))

    def is_configured(self) -> bool:
        if self.provider == "ollama":
            return bool(self.ollama_url)
        return bool(self.gemini_key)

    def handle_chat(self, payload: dict[str, Any]) -> tuple[int, dict[str, Any]]:
        snapshot = payload.get("snapshot")
        if not isinstance(snapshot, dict):
            snapshot = {}
        question = str(payload.get("question", "")).strip()[:300]
        if not question:
            question = "Give me a quick tactical tip for this level."
        history = payload.get("history")
        if not isinstance(history, list):
            history = []

        cache_key = make_cache_key(self.provider, self.model, snapshot, question)
        cached = self.cache.get(cache_key)
        if cached is not None:
            cached["source"] = "cache"
            return 200, cached

        if not self.limiter.allow():
            return 429, {"error": "Rate limit reached. Wait a few seconds and try again."}

        if not self.is_configured():
            return 503, {"error": f"Proxy provider '{self.provider}' is not configured."}

        try:
            if self.provider == "ollama":
                result = call_ollama_chat(self.ollama_url, self.model, snapshot, question, history)
            else:
                result = call_gemini_chat(self.gemini_key, self.model, snapshot, question, history)
        except urllib.error.HTTPError as exc:
            return 502, {"error": f"Upstream LLM HTTP {exc.code}"}
        except Exception as exc:  # noqa: BLE001
            return 502, {"error": f"Upstream LLM error: {exc}"}

        result["source"] = "llm"
        self.cache.put(cache_key, result)
        return 200, result

    def handle_stt(self, wav_bytes: bytes) -> tuple[int, dict[str, Any]]:
        if not wav_bytes or len(wav_bytes) > 2_500_000:
            return 400, {"error": "Audio payload empty or exceeds 2.5 MB limit."}
        if not self.limiter.allow():
            return 429, {"error": "Rate limit reached. Wait a few seconds and try again."}
        if self.provider == "gemini" and self.gemini_key:
            try:
                text = call_gemini_stt(self.gemini_key, self.model, wav_bytes)
                return 200, {"text": text}
            except Exception as exc:  # noqa: BLE001
                return 502, {"error": f"Upstream STT error: {exc}"}
        return 501, {"error": "Voice STT requires AI_PROVIDER=gemini with GEMINI_API_KEY."}


def create_handler(app: ProxyApp):
    class Handler(BaseHTTPRequestHandler):
        def _send_json(self, code: int, data: dict[str, Any]) -> None:
            raw = json.dumps(data).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def do_GET(self) -> None:  # noqa: N802
            if self.path == "/health":
                self._send_json(
                    200,
                    {
                        "ok": True,
                        "provider": app.provider,
                        "model": app.model,
                        "configured": app.is_configured(),
                        "voice_stt": app.provider == "gemini" and app.is_configured(),
                    },
                )
                return
            self._send_json(404, {"error": "Not found"})

        def do_POST(self) -> None:  # noqa: N802
            length = int(self.headers.get("Content-Length", "0"))
            if length <= 0 or length > 3_000_000:
                self._send_json(400, {"error": "Invalid request body size"})
                return
            body = self.rfile.read(length)
            if self.path == "/v1/chat":
                try:
                    payload = json.loads(body.decode("utf-8"))
                except (UnicodeDecodeError, json.JSONDecodeError):
                    self._send_json(400, {"error": "Invalid JSON"})
                    return
                code, resp = app.handle_chat(payload if isinstance(payload, dict) else {})
                self._send_json(code, resp)
                return
            if self.path == "/v1/stt":
                code, resp = app.handle_stt(body)
                self._send_json(code, resp)
                return
            self._send_json(404, {"error": "Not found"})

        def log_message(self, fmt: str, *args: Any) -> None:
            print(f"[ai_proxy] {self.address_string()} - {fmt % args}")

    return Handler


def main() -> None:
    env = load_env()
    host = env.get("AI_PROXY_HOST", "127.0.0.1")
    port = int(env.get("AI_PROXY_PORT", "8787"))
    app = ProxyApp(env)
    server = ThreadingHTTPServer((host, port), create_handler(app))
    print(f"AI proxy listening on http://{host}:{port} (provider={app.provider}, model={app.model}, configured={app.is_configured()})")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping AI proxy.")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
