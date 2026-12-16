#!/usr/bin/env python3
"""Unit tests for ai_proxy/server.py (no external network calls)."""
import json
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

    def test_system_prompt_contains_persona_guardrail_and_modes(self) -> None:
        prompt_blue = server.build_system_prompt("blue", "greeting")
        self.assertIn("The Blues", prompt_blue)
        self.assertIn("STRICT SCOPE GUARDRAIL", prompt_blue)
        self.assertIn("MODE=GREETING", prompt_blue)
        self.assertIn("NEVER mention pixel coordinates", prompt_blue)

        prompt_black = server.build_system_prompt("black", "event")
        self.assertIn("Bomb", prompt_black)
        self.assertIn("MODE=EVENT_REACTION", prompt_black)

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
            env_file.write_text('AI_PROVIDER=groq\nAI_MODEL="openai/gpt-oss-20b"\n', encoding="utf-8")
            with patch.dict(server.os.environ, {}, clear=True):
                loaded = server.load_env(env_file)
            self.assertEqual(loaded["AI_PROVIDER"], "groq")
            self.assertEqual(loaded["AI_MODEL"], "openai/gpt-oss-20b")

    def test_handle_chat_caches_and_separates_persona_mode_and_board(self) -> None:
        app = server.ProxyApp({"AI_PROVIDER": "gemini", "GEMINI_API_KEY": "test-key"})
        fake_response = {
            "reply": "Break the front glass column first.",
            "suggested_angle_deg": 28,
            "suggested_power_pct": 85,
            "target_hint": "front glass support",
            "mood": "confident",
        }
        snap1 = {
            "player_id": 1,
            "level_title": "Outpost",
            "birds_left": 3,
            "pigs": [{"x": 880, "y": 601, "armored": False, "hp_pct": 100}],
            "blocks": [{"mat": "GLASS", "x": 828, "y": 568, "hp_pct": 100}],
        }
        snap_moved = {
            "player_id": 1,
            "level_title": "Outpost",
            "birds_left": 3,
            "pigs": [{"x": 880, "y": 601, "armored": False, "hp_pct": 100}],
            "blocks": [{"mat": "GLASS", "x": 920, "y": 568, "hp_pct": 40}],
        }
        with patch.object(server, "call_gemini_chat", return_value=fake_response) as mock_call:
            code1, resp1 = app.handle_chat({"snapshot": snap1, "question": "Best shot?", "persona": "red", "mode": "chat"})
            code2, resp2 = app.handle_chat({"snapshot": snap1, "question": "  best   shot? ", "persona": "red", "mode": "chat"})
            code3, resp3 = app.handle_chat({"snapshot": snap1, "question": "Best shot?", "persona": "yellow", "mode": "chat"})
            code4, resp4 = app.handle_chat({"snapshot": snap_moved, "question": "Best shot?", "persona": "red", "mode": "chat"})
            self.assertEqual((code1, resp1["source"]), (200, "llm"))
            self.assertEqual((code2, resp2["source"]), (200, "cache"))
            self.assertEqual((code3, resp3["source"], resp3["persona"]), (200, "llm", "yellow"))
            self.assertEqual((code4, resp4["source"]), (200, "llm"))
            self.assertEqual(mock_call.call_count, 3)

    def test_groq_and_openai_adapters_route_correctly(self) -> None:
        fake = {"reply": "Go fast through wood!", "suggested_angle_deg": 22, "suggested_power_pct": 95, "target_hint": "wood wall", "mood": "confident"}
        app_groq = server.ProxyApp({"AI_PROVIDER": "groq", "GROQ_API_KEY": "groq-key"})
        with patch.object(server, "call_openai_compat_chat", return_value=fake) as mock_compat:
            code, resp = app_groq.handle_chat({"snapshot": {"player_id": 1}, "question": "Go?", "persona": "yellow"})
            self.assertEqual(code, 200)
            self.assertEqual(resp["source"], "llm")
            self.assertIn("api.groq.com", mock_compat.call_args.args[0])

    def test_local_adapter_uses_a_short_structured_reply(self):
        app = server.ProxyApp({"AI_PROVIDER": "ollama", "AI_MODEL": "qwen2.5:1.5b"})
        with patch.object(server.urllib.request, "urlopen") as send:
            send.return_value.__enter__.return_value.read.return_value = json.dumps({
                "message": {"content": json.dumps({"reply": "Hit the front post."})},
            }).encode()
            code, response = app.handle_chat({"question": "Where?", "snapshot": {"birds_left": 2}})
            body = json.loads(send.call_args.args[0].data)
            self.assertEqual(body["format"]["required"], ["reply"])
            self.assertEqual((code, response["reply"], response["source"]), (200, "Hit the front post.", "llm"))
            self.assertIsNone(response["suggested_angle_deg"])

    def test_empty_or_malformed_replies_do_not_count_as_ai(self):
        for value in ["", "{}", None, {"reply": None}, '{"reply":"truncated']:
            with self.subTest(value=value), self.assertRaises(ValueError):
                server.clamp_chat_payload(value)

    def test_placeholder_and_unknown_provider_are_not_configured(self):
        for env in ({"GEMINI_API_KEY": "your_gemini_api_key_here"},
                    {"AI_PROVIDER": "unknown", "GEMINI_API_KEY": "test"}):
            app = server.ProxyApp(env)
            self.assertFalse(app.is_configured())
            self.assertEqual(app.handle_chat({"question": "Hello?"})[0], 503)

    def test_cache_separates_players_rounds_scores_history_and_events(self):
        app = server.ProxyApp({"GEMINI_API_KEY": "test"})
        base = {"question": "How did I do?", "snapshot": {"match_id": "m1", "score": 20}}
        with patch.object(server, "call_gemini_chat", return_value={"reply": "Good try."}) as provider:
            for variant in [base, {**base, "snapshot": {"match_id": "m2", "score": 20}},
                            {**base, "snapshot": {"match_id": "m1", "score": 30}},
                            {**base, "history": [{"role": "user", "text": "First shot?"}]},
                            {**base, "event_details": {"targets_remaining": 1}}]:
                self.assertEqual(app.handle_chat(variant)[1]["source"], "llm")
            self.assertEqual(app.handle_chat(base, "another")[1]["source"], "llm")
            self.assertEqual(app.handle_chat(base)[1]["source"], "cache")
            self.assertEqual(provider.call_count, 6)

    def test_malformed_board_is_rejected_without_a_provider_call(self):
        app = server.ProxyApp({"GEMINI_API_KEY": "test"})
        self.assertEqual(app.handle_chat({"snapshot": {"pigs": [{"x": "?"}]}})[0], 400)

    def test_bearer_token_and_per_client_rate_limit(self) -> None:
        app = server.ProxyApp({
            "AI_PROVIDER": "gemini",
            "GEMINI_API_KEY": "test-key",
            "AI_PROXY_TOKEN": "lan-secret",
            "AI_MAX_RPM": "1",
        })
        self.assertFalse(app.authorize(""))
        self.assertFalse(app.authorize("Bearer wrong"))
        self.assertTrue(app.authorize("Bearer lan-secret"))

        with patch.object(server, "call_gemini_chat", return_value={"reply": "Aim low.", "suggested_angle_deg": 24, "suggested_power_pct": 85, "target_hint": "front wall", "mood": "confident"}):
            code_a1, _ = app.handle_chat({"snapshot": {"player_id": 1}, "question": "q1"}, client_key="10.0.0.1")
            code_a2, _ = app.handle_chat({"snapshot": {"player_id": 1}, "question": "q2"}, client_key="10.0.0.1")
            code_b1, _ = app.handle_chat({"snapshot": {"player_id": 2}, "question": "q1"}, client_key="10.0.0.2")
            self.assertEqual(code_a1, 200)
            self.assertEqual(code_a2, 429)
            self.assertEqual(code_b1, 200)


if __name__ == "__main__":
    unittest.main()
