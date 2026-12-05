# In-Game AI Coach (`AIManager` + `AIChat` + `ai_proxy/`)

## Overview
**Red's Tactical Coach** is an in-game text chatbot (with optional voice TTS + Push-to-Talk STT) integrated into [`Game.tscn`](../scenes/game/Game.tscn):
- **Key safety**: API keys live strictly in `ai_proxy/.env` (gitignored) and never ship inside Godot.
- **Godot client**: [`AIManager.gd`](../autoloads/AIManager.gd) sends async `HTTPRequest` calls with a 10s timeout, response caching, cooldown/round caps, and deterministic offline tactical fallbacks when the proxy is stopped.
- **Live level context**: [`GameSnapshot.gd`](../scripts/ai/GameSnapshot.gd) captures alive pigs, material types (`WOOD`, `GLASS`, `STONE`), health percentages, birds left, and slingshot anchor coordinates.
- **UI**: [`AIChat.tscn`](../scenes/ui/AIChat.tscn) / [`AIChat.gd`](../scenes/ui/AIChat.gd) matches [`GameUI.gd`](../scenes/ui/GameUI.gd), opens from the HUD **Coach** button or `C`, and locks slingshot aiming/launching while open.
- **Voice bonus**: [`VoiceBridge.gd`](../scripts/ai/VoiceBridge.gd) speaks replies with OS TTS (`DisplayServer.tts_speak`) and captures Push-to-Talk microphone WAV audio to `/v1/stt`.

## Running Locally
1. Configure `ai_proxy/.env` from [`ai_proxy/.env.example`](../ai_proxy/.env.example) (free Google AI Studio Gemini key or local Ollama).
2. Start the proxy:
   ```bash
   python ai_proxy/server.py
   ```
3. Run the game in Godot 4.3, enter any level, and click **Coach** (or press `C`).

## Verification
- Proxy unit tests (no network): `python -m unittest ai_proxy/test_server.py`
- Godot 4.3 headless tests: `python tools/test_ai.py --godot /path/to/Godot4.3`
