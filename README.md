# Fortress Cup

Godot **4.7.2 stable** · GDScript · Offline On-Device LLM (`NobodyWho` + `llama.cpp` Vulkan/Metal) · 1280 × 720

A slingshot physics game featuring a 25-level single-player campaign, destructible wood/glass/stone structures, saved records, a **100% offline on-device AI Bird Companion** powered by **NobodyWho** (`Qwen3-1.7B-Q4_K_M` default after Intel Iris Xe hardware benchmarking; `Qwen3-4B-Q4_K_M` and `Qwen3-0.6B-Q4_K_M` also supported), and two-player turn-based LAN duels with an eight-round **Fortress Cup**.

**No internet connection, external backend proxy, or API key is required at runtime.**

---

## Play

### Windows Export (`FortressCup-Windows-x64`)
1. Extract the entire archive (never launch from inside a `.zip`).
2. Keep the whole folder together, including `FortressCup.pck`, all three DLLs and `models/`. The native plugin also uses the Microsoft Visual C++ x64 runtime.
3. Launch `FortressCup.exe`. On first run, the game copies the verified GGUF sidecar atomically from `models/` into `%APPDATA%\Godot\app_userdata\AngryBirdsMultiplayer\models\` and warms up Vulkan inference asynchronously (falling back to CPU automatically if needed).

### macOS Export (`FortressCup.app`)
1. Keep the sidecar `.gguf` inside `FortressCup.app/Contents/Resources/models/` and the `.dylib` plugins inside `FortressCup.app/Contents/Frameworks/`.
2. On first run on macOS, the game caches the model from `Contents/Resources/models/` into `~/Library/Application Support/Godot/app_userdata/AngryBirdsMultiplayer/models/` and runs inference with **Metal** acceleration.
3. The class build uses an ad-hoc signature. macOS may ask for confirmation under Privacy & Security.

### Source

Use Godot 4.7.2, Python 3.11 or newer and curl. macOS also needs the command line developer tools.

```sh
python3 tools/prepare_ai.py --with-model
python3 tools/run_demo.py
```

From the extracted source directory, the preparation step verifies the checksums of the native extension and offline model. Open `project.godot` in the editor and press F5 for development.

---

## On-Device AI Model & Hardware Benchmark

The companion uses **Qwen3** (`Q4_K_M`, Apache 2.0) loaded via `NobodyWhoModel` + `NobodyWhoChat` + `NobodyWhoTool` (`user://models/`, verified GGUF v2/v3 with embedded `tokenizer.chat_template`).

### Hardware Benchmark (`i7-1165G7 @ 2.80 GHz`, `Intel Iris Xe` Vulkan, `15.7 GB` usable RAM)
Measured with `tools/benchmark_local_llm.py` (`n_ctx = 2048`, `enable_thinking = false`):

| Model (`Q4_K_M`) | Size | Load Time | Prompt `"What is the best shot right now?"` | Gen Speed | Notes & Quality Trade-off |
|---|---:|---:|---:|---:|---|
| **`Qwen_Qwen3-4B-Q4_K_M.gguf`** | 2.50 GB | 5,379 ms | 15,709 ms (`TTFT` 8,026 ms) | 5.2 tok/s | Strongest reasoning, invoked native `analyze_best_shot` tool cleanly and refused off-topic prompts, but too slow for real-time in-game chat on Iris Xe. |
| **`Qwen_Qwen3-1.7B-Q4_K_M.gguf`** *(default)* | 1.28 GB | 851–3,053 ms | 3,916–7,400 ms (`TTFT` 1.4–2.4 s) | 9.9–16.3 tok/s | Best real-time balance on laptop iGPUs: streams grounded shot hints & refuses off-topic questions cleanly when live tactical readouts are injected alongside tools. |
| **`Qwen_Qwen3-0.6B-Q4_K_M.gguf`** | 0.48 GB | 484–1,067 ms | 982–1,033 ms (`TTFT` 0.63–0.68 s) | 40.0–46.0 tok/s | Fastest response, lowest RAM, ideal ultra-light fallback, but weaker instruction/guardrail fidelity on complex multi-turn questions. |

You can override the active model file at launch via `AB_AI_MODEL_PATH=/path/to/model.gguf` or `AB_AI_MODEL_FILE=<filename>`.

### Packaging & GGUF Verification
1. Download a verified `Q4_K_M` Qwen3 GGUF into `models/` and verify its chat template and SHA-256:
   ```bash
   python3 tools/verify_gguf.py models/Qwen_Qwen3-1.7B-Q4_K_M.gguf --require-chat-template --require-arch qwen3
   ```
2. Install the Godot 4.7.2 export templates and run `python3 tools/build_desktop.py` on Windows or macOS. The Submission workflow runs both native builds, verifies each ZIP and starts its extracted executable.

---

## Controls

| Action | Control |
|---|---|
| Pick a duel bird | Click a card or press `1`–`7` on your turn. Powers trigger automatically. |
| Aim and launch | Drag away from the tower, then release |
| Keyboard aiming | `A`/`D` angle, `W`/`S` power, `Space` launch (or Arrow keys + `Enter`) |
| AI Companion drawer | `C` or **Coach** button (`Enter` to send, `Esc` to close; tokens stream live) |
| Mute companion | **Mute** toggle inside the Coach header (stops AI & speech **without** pausing the match) |
| Pause / Menu | `Esc` pauses solo play and opens a local menu online |

## Features & Companion Behavior
- **Context-locked prompt**: Restricts replies to Angry Birds rules, controls, and live board state; refuses off-topic questions. Online duels keep `HIDDEN` wall materials masked.
- **Greeting & Discrete Events**: Greets automatically at round start via a non-blocking toast (`%ToastCard`), reacts after shots settle (`shot_settled`), on win/loss/draw, and after **12 seconds** of aiming inactivity (`player_idle`)—never per physics frame.
- **Settings Customization**: Pick any companion bird (`Red`, `The Blues`, `Chuck`, `Bomb`, `Matilda`), toggle solo slingshot bird swap, and choose from 6 built-in voice/sound sets + OS TTS voices with a live **Test** button.
- **Solo** has five chapters and 25 forts, including the previous duel-only arenas. Each fort stores its best score and up to three stars. Power birds join from fort six. A last-shot Nova has a wider blast in solo play.
- **Fortress Cup** covers the first eight forts in turn-based duels. Both players receive identical hands drawn from Nova, Trio, Comet, Titan, Arc and Gale.
- **Main menu** cycles through eight skies. Pick a landscape with the arrows or Page Up and Page Down. Each fort retains its own weather.
- **Coach audio** queues complete sentences while text streams. An English system voice is recommended. Closing Coach or muting clears playback. See the [offline setup and audio notes](docs/AI_CHATBOT.md).

---

## Verify (Automated Tests)

The launchers, tests and export templates use the exact release in [`.godot-version`](.godot-version). Godot stores the major and minor feature tag `4.7` in `project.godot`. Set `GODOT_BIN` or pass `--godot /path/to/Godot4.7.2` to select that editor.

```bash
python3 tools/test_runtime_pin.py
python3 tools/test_ai.py
python3 tools/run_demo.py --smoke-test
python3 tools/benchmark_local_llm.py
python3 tools/test_stage_one.py
python3 tools/test_levels.py
python3 tools/test_campaign_progress.py
python3 tools/test_lobby.py
python3 tools/test_turn_manager.py
python3 tools/test_online_match.py
```

---

## Licenses & Attribution
- **Qwen3 Models (`4B` / `1.7B` / `0.6B` GGUF)** — Apache License 2.0 ([assets/licenses/qwen3_apache2.txt](assets/licenses/qwen3_apache2.txt))
- **NobodyWho GDExtension** (`addons/nobodywho/`, `https://github.com/nobodywho-ooo/nobodywho`) — EUPL v1.2 ([assets/licenses/nobodywho_eupl_1.2.txt](assets/licenses/nobodywho_eupl_1.2.txt))
- Game assets, fonts, and audio credits: [assets/licenses/angry_aliens_credits.md](assets/licenses/angry_aliens_credits.md)

See [AI Companion docs](docs/AI_CHATBOT.md), [LAN setup](docs/ONLINE_MULTIPLAYER.md), [stage-one integration](docs/STAGE_ONE_INTEGRATION.md), [TurnManager](docs/TURN_MANAGER_V1.md), and [level design](docs/LEVELS.md).
