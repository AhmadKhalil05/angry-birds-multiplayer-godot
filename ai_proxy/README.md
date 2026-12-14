# Local & LAN AI Proxy (`ai_proxy/`)

This lightweight Python server keeps LLM API keys exclusively out of Godot client builds, validates structured JSON replies, caches responses by board state, and enforces per-client rate limits. It uses only the Python standard library (no `pip install` needed).

## Quick Start (Free Google Gemini Tier)

1. Create a free API key in Google AI Studio.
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

## Second LAN Computer & Public HTTPS Setup

- **LAN Host**: On the machine running the proxy, set `AI_PROXY_HOST=0.0.0.0` and optionally `AI_PROXY_TOKEN=<shared-secret>` in `ai_proxy/.env`, and allow TCP port `8787` through the local firewall.
- **Second LAN Client**: Either set environment variables before launching Godot:
  ```bash
  AB_AI_PROXY_URL=http://<HOST_LAN_IP>:8787 AB_AI_PROXY_TOKEN=<shared-secret> /path/to/Godot4.3 --path .
  ```
  Or create `user://ai_config.cfg` on the client:
  ```ini
  [ai]
  proxy_url="http://<HOST_LAN_IP>:8787"
  auth_token="<shared-secret>"
  ```
- **Public / Internet Deployment**: Place `ai_proxy/server.py` behind an HTTPS reverse proxy (Caddy/Nginx/Cloudflare Tunnel), keep `AI_PROXY_HOST=127.0.0.1`, require `AI_PROXY_TOKEN`, and point clients to `https://your-domain.example`.

If the proxy is not running or unreachable, `AIManager` automatically switches to deterministic offline tactical tips without freezing or crashing.
