#!/usr/bin/env python3
"""Unit tests for ai_proxy/server.py (no external network calls)."""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import server  # noqa: E402


class TestProxyServer(unittest.TestCase):
    def test_clamp_chat_payload_parses_fenced_json_and_clamps_ranges(self) -> None:
        raw = '```json\n{"reply": "Hit the glass!", "suggested_angle_deg": 999, "suggested_power_pct": 10, "mood": "WILD"}\n```'
        cleaned = server.clamp_chat_payload(raw)
        self.assertEqual(cleaned["reply"], "Hit the glass!")
        self.assertEqual(cleaned["suggested_angle_deg"], 75)
        self.assertEqual(cleaned["suggested_power_pct"], 25)
        self.assertEqual(cleaned["mood"], "confident")

    def test_ttl_cache_expires_and_evicts(self) -> None:
        cache = server.TTLCache(max_entries=2, ttl_seconds=10)
        cache.put("a", {"reply": "A"}, now=0.0)
        cache.put("b", {"reply": "B"}, now=1.0)
        self.assertEqual(cache.get("a", now=5.0)["reply"], "A")
        cache.put("c", {"reply": "C"}, now=6.0)
        self.assertIsNone(cache.get("b", now=6.5))
        self.assertIsNone(cache.get("a", now=11.0))

    def test_rate_limiter_sliding_window(self) -> None:
        limiter = server.RateLimiter(max_rpm=2, window_seconds=60.0)
        self.assertTrue(limiter.allow(now=0.0))
        self.assertTrue(limiter.allow(now=10.0))
        self.assertFalse(limiter.allow(now=20.0))
        self.assertTrue(limiter.allow(now=61.0))

    def test_load_env_reads_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            env_file = Path(tmp) / ".env"
            env_file.write_text('AI_PROVIDER=ollama\nAI_MODEL="qwen2.5:3b"\n', encoding="utf-8")
            loaded = server.load_env(env_file)
            self.assertEqual(loaded["AI_PROVIDER"], "ollama")
            self.assertEqual(loaded["AI_MODEL"], "qwen2.5:3b")

    def test_handle_chat_caches_upstream_response(self) -> None:
        app = server.ProxyApp({"AI_PROVIDER": "gemini", "GEMINI_API_KEY": "test-key"})
        fake_response = {
            "reply": "Break the glass column first.",
            "suggested_angle_deg": 28,
            "suggested_power_pct": 85,
            "target_hint": "glass support",
            "mood": "confident",
        }
        with patch.object(server, "call_gemini_chat", return_value=fake_response) as mock_call:
            code1, resp1 = app.handle_chat({"snapshot": {"level_title": "Outpost", "birds_left": 3}, "question": "Best shot?"})
            code2, resp2 = app.handle_chat({"snapshot": {"level_title": "Outpost", "birds_left": 3}, "question": "  best   shot? "})
            self.assertEqual(code1, 200)
            self.assertEqual(resp1["source"], "llm")
            self.assertEqual(code2, 200)
            self.assertEqual(resp2["source"], "cache")
            self.assertEqual(mock_call.call_count, 1)


if __name__ == "__main__":
    unittest.main()
