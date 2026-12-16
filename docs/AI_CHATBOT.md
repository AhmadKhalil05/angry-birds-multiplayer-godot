# In-Game AI Companion (`AIManager` + `AIChat` + `ai_proxy/`)

## Overview
The **AI Bird Companion** is an LLM-driven conversational tactical assistant (with optional OS TTS per-bird voice profiles and Push-to-Talk STT bonus) integrated into [`Game.tscn`](../scenes/game/Game.tscn) and [`Settings.tscn`](../scenes/ui/Settings.tscn) for both single-player and two-player LAN matches:
- **Key safety**: Provider API keys live exclusively in `ai_proxy/.env` or server environment variables (never shipped inside Godot exports, commits, or logs).
- **Pure LLM via Backend Proxy**: All dialogue goes through [`AIManager.gd`](../autoloads/AIManager.gd) -> [`ai_proxy/server.py`](../ai_proxy/server.py). If the backend proxy is unreachable or errors, the client displays a concise non-blocking connection notice (`source = "error"`) instead of fake hardcoded gameplay rules.
- **Game-Context Guardrail**: The proxy system prompt injects the game's controls, objectives, bird persona, and live board snapshot, and rejects out-of-context queries back to the match.
- **Round Greeting & Discrete Event Triggers**:
  - **Greeting (`mode = "greeting"`)**: Automatically introduces the active bird, explains slingshot controls, and reports live round status at round start via a non-blocking preview toast (`%ToastCard`).
  - **Discrete Events (`mode = "event"`)**: Triggers after shots settle (`shot_settled`), win/loss (`round_won` / `round_lost`), or **12 seconds** of aiming inactivity (`player_idle`), rather than per physics frame.
  - **Free-Text Chat (`mode = "chat"`)**: Live Q&A using [`GameSnapshot.gd`](../scripts/ai/GameSnapshot.gd) state, with board-state cache invalidation, per-player budgets/cooldowns, and context isolation.
- **Companion Customization & Mute**: In **Settings**, players pick any of the 5 birds (`red.tres`, `blue.tres`, `yellow.tres`, `black.tres`, `white.tres`), choose from 6 built-in voice/sound sets (`Match Bird`, `Crisp & Bright`, `Deep Commander`, `Fast Tactician`, `Calm Mentor`, `Bird Chimes Only`) or any installed OS English TTS voice with a **Test** preview button, and optionally swap the single-player slingshot bird sprite. Inside **AIChat**, `%MuteBtn` mutes AI calls and TTS immediately without pausing the match.
- **Voice Bonus**: [`VoiceBridge.gd`](../scripts/ai/VoiceBridge.gd) pairs subtle UI cue chimes with OS TTS (`DisplayServer.tts_speak`, using Godot 4.3 `DisplayServer.tts_get_voices()` discovery) and captures Push-to-Talk microphone WAV audio to `/v1/stt`.

## Running Locally
1. Configure `ai_proxy/.env` from [`ai_proxy/.env.example`](../ai_proxy/.env.example) (`GROQ_API_KEY` with `qwen/qwen3.8-27b` recommended for lowest latency, `GEMINI_API_KEY`, `OPENAI_API_KEY`, or local Ollama).
2. Start the backend service:
   ```bash
   python ai_proxy/server.py
   ```
3. Run the game in Godot 4.3, pick your companion bird in **Settings**, enter any single-player or online match, and click **Coach** (or press `C`).

## Environment Variables (No Secrets Committed)

| Variable | Side | Default | Purpose |
|---|---|---|---|
| `AI_PROVIDER` | Proxy | `gemini` | `gemini` (Google AI Studio), `groq`, `openai`, or `ollama` |
| `GEMINI_API_KEY` | Proxy | *(unset)* | Gemini API key (server-side only) |
| `GROQ_API_KEY` | Proxy | *(unset)* | Groq API key when `AI_PROVIDER=groq` |
| `OPENAI_API_KEY` | Proxy | *(unset)* | OpenAI API key when `AI_PROVIDER=openai` |
| `AI_MODEL` | Proxy | `gemini-2.5-flash` | Model override per provider |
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
