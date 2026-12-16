# Angry Birds Multiplayer

A Godot 4.3 physics game with five solo forts and eight two-player LAN arenas. In Fortress Cup you take turns on mirrored arenas. Win the most rounds to take the cup. Total points break a tie.

## Play

- **macOS build** — Extract the Universal ZIP and open the FortressCup app. It supports Intel and Apple Silicon. This is an ad-hoc signed classroom build without Apple notarization.
- **Windows build** — Extract the entire Windows archive. Keep `FortressCup.exe` beside `FortressCup.pck` and launch the executable. The included [proxy guide](ai_proxy/README.md) covers live chat.
- **Source** — Import `project.godot` into standard **Godot 4.3**, let the assets finish importing and press **F5**. Keep the project pinned to 4.3.
- **Solo** — Select **Play** and choose Outpost. Clear each fort to unlock the next. Best scores and stars persist across launches.
- **LAN** — Open **Multiplayer Lobby** on both machines. Create a room on Host and enter its LAN address and matching port on Guest. The default is UDP 7777. For two windows on one machine, use the launcher below.

## Demo from the source folder

Use Python 3.10 or newer. The tools use the standard library. Set `GODOT_BIN` or append `--godot /path/to/Godot4.3` if the executable is outside the search paths. On Windows, use `py -3` in place of `python3`.

| Demo | Command |
|---|---|
| Two connected windows without a managed proxy | `python3 tools/run_lobby.py` |
| Two connected windows with Gemini | `python3 tools/run_demo.py --lobby --gemini` |
| Two connected windows with local Ollama | `python3 tools/run_demo.py --lobby --ollama` |
| Use the provider configured in `ai_proxy/.env` | `python3 tools/run_demo.py --lobby` |
| Run a headless live model check | `python3 tools/run_demo.py --ollama --smoke-test` |

For Gemini, enter a valid key at the hidden terminal prompt. The launcher keeps it in memory for this session. For local inference, start Ollama and run `ollama pull qwen2.5:1.5b` once before the demo. Keep the terminal open. Omit `--lobby` from the game launcher to start at the main menu.

1. On Host, choose **Fortress Cup** or **Single round**. Click **I'm ready** in both windows, then **Start match** on Host.
2. Open **Coach** and ask “Which support should I hit first?” Close the drawer to aim. The 60-second online clock keeps running.
3. Take turns. Each clear awards 500 points per unused bird. After both players finish, both vote to continue. The next round swaps the starting player.
4. Open **Settings** to change audio, fullscreen, companion, voice or the solo bird. The microphone needs a Gemini proxy and OS permission. Speech output uses installed system voices.

## Controls

| Action | Control |
|---|---|
| Pick a duel bird | Click a card or press 1–7 on your turn. Powers trigger automatically. |
| Aim and launch | Drag away from the tower, then release |
| Change angle, power and launch | A/D, W/S, Space |
| Alternative Guest controls | Left/Right, Up/Down, Enter |
| Chat | C or Coach to open, Enter to send, Esc to close |
| Menu | Esc pauses solo play and opens a local menu online |
| Mute | Suppresses automatic coaching and speech |

Chat uses the selected model and the local player's live board. A missing service leaves the game playable and shows an offline status when you ask. Provider keys belong on the proxy. See the [proxy guide](ai_proxy/README.md) for provider selection, data flow and LAN access.

## Fortress Cup

The player portraits follow the selected cards through each shot. Between turns they show the next available bird. Both forts use the same wall finish. Watch for cracks to find weakened supports. Solo levels keep their material textures.

Each player gets the same shuffled hand of 3–7 birds. Pick a card to see its ability, then aim. The host checks the slot and runs the physics for both arenas. Every hand includes Nova and Trio. Larger hands add distinct powers before a seventh wildcard.

| Bird | Ability | Good for |
|---|---|---|
| Nova | Blasts on first contact | A cluster of supports |
| Trio | Splits into three moving birds | Exposed targets at different heights |
| Comet | Accelerates horizontally in flight | A far tower or a narrow gap |
| Titan | Hits with extra mass and breaks nearby stone | A stone gate |
| Arc | Chains lightning across up to four targets | Connected glass and wood supports |
| Gale | Lifts nearby blocks | A top-heavy stack |

To jump straight to a new fort, select **Single round** and choose **Sun steps**, **Frost ravine** or **Sky keep**. Each arena has its own sky and weather. The same launch physics apply in all eight rounds.

## Features

| Area | Integrated behavior |
|---|---|
| Gameplay | Limited drag, trajectory preview, rigid-body collisions, shot settlement, score, win/loss and replay |
| Levels | Outpost (3 birds), Twin towers (4), Citadel (5), The bridge (5) and Stronghold (5), with real gravity/contact damage |
| Campaign | Five level previews, sequential unlocks, saved stars and independent best scores |
| UI | Main Menu, level selection, HUD, Pause, results and Settings with symmetric responsive borders and shared `GameUI.gd` theme |
| Audio | Persistent music, hover/click/launch/impact/result sounds, companion chimes, independent master/music/effects volume |
| Settings | Saved audio, fullscreen, 5-bird companion selector, optional slingshot sprite swap, 6+ AI voice/sound sets with live preview |
| Multiplayer | Host/join, eight-round Fortress Cup, single-round mode, mirrored Red/Blue arenas, synchronized turns and physics, 60-second shot clock, rematch voting and disconnect recovery |
| TurnManager | Independent rules, shared by both single-player and online matches |
| AI Companion | LLM proxy client (`AIManager` + `AIChat` + `ai_proxy/`), game-only guardrails, round greeting, discrete events, 12s idle hint, mute without pause, board-state caching, equal per-player budgets, and OS TTS + STT voice bonus |

T, Y and G are not cheats in the real game. The separate `debug/UIDemo.tscn` supports T to update score/birds, G for victory, and L for defeat when checking the UI alone.

---

## Verify (Automated Tests)

Tests use Godot 4.3. Set `GODOT_BIN` as needed. Run the commands from the repository root.

```bash
python3 tools/run_lobby.py --prepare-only
python3 -m unittest ai_proxy/test_server.py
python3 tools/test_ai.py
python3 tools/test_stage_one.py
python3 tools/test_levels.py
python3 tools/test_campaign_progress.py
python3 tools/test_lobby.py
python3 tools/test_turn_manager.py
python3 tools/test_online_match.py
```

The **Godot 4.3** workflow runs the regression suite and captures gameplay screens. **Submission** makes two standalone game archives and checks the current Coach separately. The game itself needs no Python, Godot editor or AI key.

### Desktop submission builds

Run **Actions → Submission → Run workflow** on the revision you want to submit. If a Mac runner stays queued, choose another Mac in the manual run. Every choice builds the same Universal format. Pushes to the desktop release branch and main also start it. Each native runner verifies Godot 4.3 and its template, builds a ZIP, extracts it and runs the exported game headlessly. Download **FortressCup-macOS-Universal.zip** and **FortressCup-Windows-x64.zip** from the same successful run. Upload the ZIPs themselves to the course portal. The GitHub artifacts are temporary.

To build on your own Mac or Windows PC, install Godot 4.3 and its official 4.3 export templates. Run `python3 tools/build_desktop.py` on macOS or `py -3 tools/build_desktop.py` on Windows. Use `--godot` to specify the editor executable (the console editor on Windows). The native ZIP goes into `builds/`. Mac builds require the command line tools for signing and architecture checks.

The included Coach runs separately. After any change to the model or its packaging, rebuild both archives from the integrated revision and test the Coach on a clean machine.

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
| `scripts/Grid.gd`, `scenes/game/Scenery.gd` | TileMapLayer terrain, surface metadata and grid placement |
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
