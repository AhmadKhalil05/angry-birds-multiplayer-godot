# Local AI Proxy (`ai_proxy/`)

This lightweight Python server keeps LLM API keys out of the Godot client, validates structured JSON replies, caches repeated questions, and enforces rate limits. It uses only the Python standard library (no `pip install` needed).

## Quick Start (Free Google Gemini Tier)

1. Get a free API key from Google AI Studio.
2. Copy the example environment file:
   ```bash
   cp ai_proxy/.env.example ai_proxy/.env
   ```
3. Edit `ai_proxy/.env` and set `GEMINI_API_KEY=...`.
4. Start the proxy before launching the game:
   ```bash
   python ai_proxy/server.py
   ```

## Option 2: 100% Local Free (Ollama, No Key Needed)

1. Install Ollama and pull a small model (`ollama pull qwen2.5:3b`).
2. In `ai_proxy/.env`, set:
   ```ini
   AI_PROVIDER=ollama
   OLLAMA_URL=http://127.0.0.1:11434
   AI_MODEL=qwen2.5:3b
   ```
3. Run `python ai_proxy/server.py`.

If the proxy is not running, the Godot `AIManager` automatically switches to deterministic offline tactical tips without freezing or crashing.
