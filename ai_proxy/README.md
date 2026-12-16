# Coach service

The game can run on its own. To get live replies, run this service on the same computer before opening the game. Use Python 3.10 or newer. The proxy uses the Python standard library.

## Windows build or Godot source

1. From the extracted game folder, copy `ai_proxy/.env.example` to `ai_proxy/.env`. In PowerShell use `Copy-Item ai_proxy\.env.example ai_proxy\.env`. In a macOS or Linux terminal use `cp ai_proxy/.env.example ai_proxy/.env`.
2. Select one provider from the table. Set its `AI_PROVIDER`, fill in the matching key if needed, and set `AI_MODEL` to a model available to your account. Leave the model blank to use the provider default.
3. In the same folder run `py -3 ai_proxy/server.py` on Windows or `python3 ai_proxy/server.py` on macOS and Linux. Leave this terminal open.
4. Open the game and start a level. Click **Coach**, ask about a support or target and press Enter. The first answer confirms that the model is reachable. The local health endpoint at `http://127.0.0.1:8787/health` reports configuration only.

| AI_PROVIDER | Setup |
|---|---|
| gemini | Set `GEMINI_API_KEY`. Also supports optional microphone transcription. |
| groq | Set `GROQ_API_KEY`. |
| openai | Set `OPENAI_API_KEY`. |
| ollama | Start Ollama and run `ollama pull qwen2.5:1.5b` once. Set `AI_MODEL=qwen2.5:1.5b`. No cloud key is needed. |

## Data and limits

The proxy sends the question, recent conversation, selected persona, event details and a compact board snapshot to the configured model. Automatic greetings and shot reactions also use the model. The Gemini microphone feature sends recorded audio for transcription. Mute disables new coach requests. The local Ollama option keeps model inference on your machine after download.

Keep provider keys in the proxy environment or its private `.env` file. Do not include that file in a submission. The game receives only model replies and an optional proxy token. Defaults allow 15 requests per minute per client IP and cache responses for five minutes. An unavailable model leaves physics, scoring and networking running.

## Two computers

The simplest setup uses one local proxy on each machine. To share a proxy on a trusted LAN, set `AI_PROXY_HOST=0.0.0.0` and a fresh random `AI_PROXY_TOKEN` on the server. Allow TCP port 8787. Both clients need the same token in `AB_AI_PROXY_TOKEN`. Set `AB_AI_PROXY_URL` on the guest to the host address, for example `http://192.168.1.20:8787`. Alternatively set `proxy_url` and `auth_token` in the `[ai]` section of `user://ai_config.cfg`. Keep the service private. Use HTTPS for any untrusted network.
