# In-Game AI Coach (`AIManager` + `AIChat` + `ai_proxy/`)

## Overview
**Red's Tactical Coach** is an in-game text chatbot (with optional OS TTS + Push-to-Talk STT voice bonus) integrated into [`Game.tscn`](../scenes/game/Game.tscn) for both single-player and two-player LAN matches:
- **Key safety**: API keys live exclusively in `ai_proxy/.env` or server environment variables (never shipped inside Godot exports, commits, or logs).
- **Godot client**: [`AIManager.gd`](../autoloads/AIManager.gd) sends async `HTTPRequest` calls with a 10s timeout, board-state cache invalidation (re-evaluates whenever pigs/blocks move or take damage), per-player round budgets/cooldowns, context isolation across levels/matches/players, request cancellation, and deterministic offline tactical fallbacks.
- **Live level context**: [`GameSnapshot.gd`](../scripts/ai/GameSnapshot.gd) captures alive pigs, material types (`WOOD`, `GLASS`, `STONE`), health percentages, birds left, score, and slingshot anchor state from the local player's active arena (`get_player_arena(local_peer_id)` in online duels).
- **UI**: [`AIChat.tscn`](../scenes/ui/AIChat.tscn) / [`AIChat.gd`](../scenes/ui/AIChat.gd) matches [`GameUI.gd`](../scenes/ui/GameUI.gd), opens from the HUD **Coach** button or `C`, locks local aiming while open without pausing online simulation, and adjusts margins automatically for `MultiplayerHUD`.
- **Voice bonus**: [`VoiceBridge.gd`](../scripts/ai/VoiceBridge.gd) speaks replies with OS TTS (`DisplayServer.tts_speak`) and captures Push-to-Talk microphone WAV audio to `/v1/stt`, handling missing voices, denied mic permissions, and cancellations gracefully.

## Running Locally
1. Configure `ai_proxy/.env` from [`ai_proxy/.env.example`](../ai_proxy/.env.example) (free Google AI Studio `GEMINI_API_KEY` or local Ollama).
2. Start the proxy:
   ```bash
   python ai_proxy/server.py
   ```
3. Run the game in Godot 4.3, enter any single-player or online match, and click **Coach** (or press `C`).

## Environment Variables (No Secrets Committed)

| Variable | Side | Default | Purpose |
|---|---|---|---|
| `AI_PROVIDER` | Proxy | `gemini` | `gemini` (Google AI Studio) or `ollama` (local) |
| `GEMINI_API_KEY` | Proxy | *(unset)* | Gemini API key (server-side only) |
| `AI_MODEL` | Proxy | `gemini-2.5-flash` / `qwen2.5:3b` | Model name |
| `OLLAMA_URL` | Proxy | `http://127.0.0.1:11434` | Local Ollama endpoint |
| `AI_PROXY_HOST` | Proxy | `127.0.0.1` | Use `0.0.0.0` when sharing on LAN |
| `AI_PROXY_PORT` | Proxy | `8787` | Proxy listen port |
| `AI_PROXY_TOKEN` | Proxy | *(unset)* | Optional shared bearer token (`Authorization: Bearer ...`) |
| `AI_MAX_RPM` | Proxy | `15` | Per-client requests per minute |
| `AI_CACHE_TTL` | Proxy | `300` | Cache entry lifetime in seconds |
| `AB_AI_PROXY_URL` | Client | `http://127.0.0.1:8787` | Override proxy URL on LAN/remote clients |
| `AB_AI_PROXY_TOKEN` | Client | *(unset)* | Matching bearer token when `AI_PROXY_TOKEN` is set |

LAN clients can also place `proxy_url` and `auth_token` under `[ai]` in `user://ai_config.cfg`. For any public deployment, terminate TLS with HTTPS (Caddy/Nginx/Cloudflare Tunnel) and keep `AI_PROXY_TOKEN` enabled.

## Verification
- Proxy unit tests (no network): `python -m unittest ai_proxy/test_server.py`
- Godot 4.3 headless tests: `python tools/test_ai.py --godot /path/to/Godot4.3`
