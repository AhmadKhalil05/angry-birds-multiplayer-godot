# Angry Birds Multiplayer

Godot **4.3** · GDScript · Python 3 AI Proxy · 1280 × 720

A slingshot physics game featuring a five-level single-player campaign, destructible wood/glass/stone structures, saved records, a **live LLM-driven AI Bird Companion** (with selectable bird personas, voice/sound sets, greeting, discrete game-event reactions, and mute toggle), and two-player turn-based LAN duels with a five-round Fortress Cup.

---

## Full Setup & Run Guide (Game + Live AI Companion)

### Prerequisites
- **Godot 4.3** (standard build; do not save `project.godot` upgrades from newer versions)
- **Python 3.10+** (used to run the local key-safe AI proxy; standard library only—no `pip install` needed)
- An API key for **Groq**, **Google Gemini**, or **OpenAI** — **OR** local [Ollama](https://ollama.com/) (100% free, offline, no key)

---

### Step 1: Clone the repository and open in Godot 4.3
```bash
git clone https://github.com/AhmadKhalil05/angry-birds-multiplayer-godot.git
cd angry-birds-multiplayer-godot
```
Open `project.godot` inside **Godot 4.3** (wait for assets to finish importing).

---

### Step 2: Configure the AI Proxy (`.env`)
API keys are **never** placed inside Godot files or committed to Git. Create your local config file inside `angry-birds-multiplayer-godot/ai_proxy/`:

**PowerShell (Windows):**
```powershell
Copy-Item ai_proxy\.env.example ai_proxy\.env
```

**macOS / Linux:**
```bash
cp ai_proxy/.env.example ai_proxy/.env
```

Open `ai_proxy/.env` and configure **one** provider:

#### Option A — Groq *(Fastest Tested, Free Tier)*
```ini
AI_PROVIDER=groq
GROQ_API_KEY=your_groq_api_key_here
AI_MODEL=qwen/qwen3.8-27b
```
*(Alternatively, `openai/gpt-oss-20b` is also supported; the proxy automatically enables low reasoning effort for `gpt-oss` models.)*

#### Option B — Google Gemini *(Free Tier via Google AI Studio)*
Create an unbilled free-tier API key at [aistudio.google.com/apikey](https://aistudio.google.com/apikey) (`AIza...`):
```ini
AI_PROVIDER=gemini
GEMINI_API_KEY=your_gemini_api_key_here
AI_MODEL=gemini-2.5-flash-lite
```

#### Option C — OpenAI
```ini
AI_PROVIDER=openai
OPENAI_API_KEY=your_openai_api_key_here
AI_MODEL=gpt-4o-mini
```

#### Option D — Local Ollama *(No API Key, 100% Offline)*
1. Install Ollama and pull a small local model:
   ```bash
   ollama pull qwen2.5:3b
   ```
2. Set in `ai_proxy/.env`:
   ```ini
   AI_PROVIDER=ollama
   OLLAMA_URL=http://127.0.0.1:11434
   AI_MODEL=qwen2.5:3b
   ```

> **Security note:** `ai_proxy/.env` is already listed in `.gitignore`. Never commit or share `.env` files or API keys.

---

### Step 3: Start the AI Proxy Server
Keep this terminal open while playing:

```bash
python ai_proxy/server.py
```

You should see:
```text
AI proxy listening on http://127.0.0.1:8787 (provider=..., model=..., configured=True, auth=False)
```

*(Optional health check: open `http://127.0.0.1:8787/health` in your browser—verify `"ok": true` and `"configured": true`.)*

---

### Step 4: Run the Game & Customize Your AI Companion
1. In **Godot 4.3**, press **F5** to launch `MainMenu.tscn`.
2. Open **Settings** to customize:
   - **Master / Music / Sound effects** volume sliders
   - **AI companion**: choose from `Red`, `The Blues`, `Chuck`, `Bomb`, or `Matilda`
   - **AI voice**: choose from 6 built-in sound sets (`Match Bird`, `Crisp & Bright`, `Deep Commander`, `Fast Tactician`, `Calm Mentor`, `Bird Chimes Only`) or any installed OS English TTS voice, and click **Test** to preview it
   - **Bird in slingshot**: toggle whether your chosen companion bird also replaces the single-player slingshot bird sprite
   - **Fullscreen** toggle
3. Click **Play**, choose a level, and launch!

---

### Step 5: Playing & AI Companion Controls

| Input / Control | Action |
|---|---|
| Drag bird backward & release | Aim and fire the slingshot |
| `A` / `D` | Adjust keyboard launch angle |
| `W` / `S` | Adjust launch power |
| `Space` | Launch bird (keyboard aiming) |
| `C` or **Coach** button | Open / close the in-game AI Companion chat drawer |
| **Mute** button (in Coach header) | Mute companion responses, event triggers, and TTS **without pausing the match** |
| **Voice** button (in Coach header) | Toggle TTS voice readout on/off |
| **Mic** button (when audio input is enabled) | Push-to-talk STT *(requires Gemini provider)* |
| `Esc` | Close chat drawer or pause / resume |

How the AI Companion behaves during a round:
- **Round greeting**: When a level starts, your bird greets you via a non-blocking preview toast (without locking the slingshot), explains how to shoot, and reports the current level status.
- **Discrete event reactions**: Reacts once a shot settles, on **round win/loss**, and after **12 seconds** of aiming inactivity (never spams every physics frame).
- **Live free-text Q&A**: Open **Coach** (`C`) and ask anything about your shot or the current tower. The system prompt restricts replies strictly to the game's rules, controls, and live board snapshot (off-topic questions are politely redirected back to the match).
- **Pure LLM mode**: If the proxy is stopped or unreachable, the UI shows a concise non-blocking connection notice (`Proxy offline`) instead of hardcoded fake advice.

---

### Step 6: Playing Two-Player LAN Multiplayer
1. Start the game on both PCs (**Multiplayer lobby**).
2. Default **Fortress Cup** plays all five forts in order; choose **Single round** to pick one level. Both players ready up; **Host** starts.
3. **Optional — sharing one AI proxy on LAN**:
   - On the host PC, set `AI_PROXY_HOST=0.0.0.0` (and recommended `AI_PROXY_TOKEN=<random-secret>`) in `ai_proxy/.env`, then start `python ai_proxy/server.py`.
   - On the second PC, set environment variables `AB_AI_PROXY_URL=http://<HOST_LAN_IP>:8787` and `AB_AI_PROXY_TOKEN=<same-secret>` (or place them under `[ai]` in `user://ai_config.cfg`).
4. For two visible local windows on one PC:
   ```bash
   python3 tools/run_lobby.py
   ```
See [LAN setup and online acceptance](docs/ONLINE_MULTIPLAYER.md) for details.

---

### Troubleshooting
- **Chat says `"Can't reach the AI coach proxy right now"`**: Make sure `python ai_proxy/server.py` is running in a terminal and listening on `http://127.0.0.1:8787`.
- **Gemini returns HTTP `402` (`RESOURCE_EXHAUSTED`)**: That key belongs to a Google Cloud project with depleted prepayment credits. Create a free-tier `AIza...` key in a new project at Google AI Studio, or switch to Groq (`AI_PROVIDER=groq`) or Ollama (`AI_PROVIDER=ollama`).
- **Voice dropdown only shows presets (no Windows voices)**: Windows TTS voices are queried automatically at runtime (not in headless mode). Use the 6 built-in sound sets (`Match Bird`, `Crisp & Bright`, `Deep Commander`, `Fast Tactician`, `Calm Mentor`, `Bird Chimes Only`) or install extra English speech packs in Windows Settings -> Time & Language -> Speech.
- **No microphone input button**: Push-to-talk **Mic** only appears when `audio/driver/enable_input` is enabled and STT requires `AI_PROVIDER=gemini`.

---

## Features

| Area | Integrated behavior |
|---|---|
| Gameplay | Limited drag, trajectory preview, rigid-body collisions, shot settlement, score, win/loss and replay |
| Levels | Outpost (3 birds), Twin towers (4), Citadel (5), The bridge (5) and Stronghold (5), with real gravity/contact damage |
| Campaign | Five level previews, sequential unlocks, saved stars and independent best scores |
| UI | Main Menu, level selection, HUD, Pause, results and Settings with symmetric responsive borders and shared `GameUI.gd` theme |
| Audio | Persistent music, hover/click/launch/impact/result sounds, companion chimes, independent master/music/effects volume |
| Settings | Saved audio, fullscreen, 5-bird companion selector, optional slingshot sprite swap, 6+ AI voice/sound sets with live preview |
| Multiplayer | Host/join, five-round Fortress Cup, single-round mode, mirrored Red/Blue arenas, synchronized turns and physics, 60-second shot clock, rematch voting and disconnect recovery |
| TurnManager | Independent rules, shared by both single-player and online matches |
| AI Companion | Pure-LLM proxy client (`AIManager` + `AIChat` + `ai_proxy/`), game-only guardrails, round greeting, discrete events, 12s idle hint, mute without pause, board-state caching, equal per-player budgets, and OS TTS + STT voice bonus |

Clearing a level unlocks the next. Stars and best scores are saved locally across restarts; a lower replay result never overwrites a better record.

T, Y and G are not cheats in the real game. The separate `debug/UIDemo.tscn` supports T to update score/birds, G for victory, and L for defeat when checking the UI alone.

---

## Verify (Automated Tests)

Tests require **Godot 4.3**. Set `GODOT_BIN` or pass `--godot /path/to/Godot4.3`:

```bash
python3 -m unittest ai_proxy/test_server.py
python3 tools/test_ai.py
python3 tools/test_stage_one.py
python3 tools/test_levels.py
python3 tools/test_campaign_progress.py
python3 tools/test_lobby.py
python3 tools/test_turn_manager.py
python3 tools/test_online_match.py
```

For a local visual capture, run `debug/VisualReview.tscn` with a rendering device. Images are written to `.godot/previews/`.

---

## Code Map

| Path | Responsibility |
|---|---|
| `ai_proxy/` | Key-safe Python proxy (`server.py`, `.env.example`, `test_server.py`, `README.md`) supporting Groq, Gemini, OpenAI, and Ollama |
| `autoloads/AIManager.gd` | Async `HTTPRequest` LLM client, board-state cache, budgets, context isolation, mute & greeting/event API |
| `scripts/ai/GameSnapshot.gd` | Live board snapshot builder (pigs, blocks, materials, health, birds left, score) |
| `scripts/ai/VoiceBridge.gd` | 6 built-in voice/sound presets, OS TTS voice discovery, bird chimes, and WAV mic capture |
| `scenes/ui/AIChat.tscn`, `AIChat.gd` | In-game companion drawer, non-blocking greeting/event toast, mute/voice/mic controls |
| `scenes/ui/Settings.tscn`, `Settings.gd` | Audio, display, 5-bird companion selector, slingshot toggle, AI voice/sound-set selector + live preview |
| `scenes/game/Game.gd` | Match lifecycle, round greeting, discrete event & 12s idle hooks, pause and restart |
| `scenes/game/slingshot/` | Pointer/keyboard aiming and bird physics (`Bird.gd` supports optional SP sprite swap) |
| `scenes/game/objects/` | Reusable Block/Pig scenes and contact-based health/damage |
| `scenes/game/levels/` | Five authored levels, level effects and campaign order |
| `scenes/game/network/TurnManager.gd` | Standalone turn and bird-allocation rules |
| `scenes/ui/` | UI scenes/controllers and shared `GameUI.gd` styling |
| `autoloads/EventBus.gd`, `GameState.gd` | Shared event contract and match state |
| `autoloads/Preferences.gd`, `AudioManager.gd` | Saved preferences (incl. `[assistant]` bird/voice/mute/TTS), audio buses, sound/music/chimes |
| `autoloads/CampaignProgress.gd` | Sequential unlocks, saved stars and best scores |
| `autoloads/NetworkManager.gd`, `MatchSession.gd` | Two-player ENet lobby, replicated matches, rematches and disconnect recovery |

See [AI Companion docs](docs/AI_CHATBOT.md), [LAN setup](docs/ONLINE_MULTIPLAYER.md), [stage-one integration](docs/STAGE_ONE_INTEGRATION.md), [Lobby](docs/LOBBY_STAGE_1.md), [TurnManager](docs/TURN_MANAGER_V1.md), [level design](docs/LEVELS.md), and [asset inventory](assets/README.md).

## Team Workflow

Work on a feature or integration branch and open a pull request against `main`. Keep shared signal names compatible, keep `project.godot` pinned to Godot **4.3**, run the 4.3 checks, and get one review before merging. Never commit `.env` files, API keys, or local editor upgrades.
