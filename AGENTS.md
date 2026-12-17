# AGENTS.md — Angry Birds Multiplayer (Godot 4.7 / 4.6+ NobodyWho)

> **Engine:** Godot **4.7** (`4.6+` minimum for `addons/nobodywho`, `GL Compatibility`, `1280x720`, `canvas_items` stretch, `gravity=900.0`) · **Language:** GDScript · **Transport:** ENet (`ENetMultiplayerPeer`) · **AI:** On-device NobodyWho (`llama.cpp` Vulkan/Metal, zero runtime API/proxy needed)

## Critical Constraints

1. **Pin to Godot 4.6+ / 4.7**: NobodyWho GDExtension (`addons/nobodywho/nobodywho.gdextension`) sets `compatibility_minimum = 4.6`. CI ([`.github/workflows/godot-4.3.yml`](.github/workflows/godot-4.3.yml), [`.github/actions/godot-43/action.yml`](.github/actions/godot-43/action.yml)) and [`tools/godot_runtime.py`](tools/godot_runtime.py) use Godot `4.7.2` and fetch NobodyWho v13.0.0 binaries (excluded from Git via `.gitignore` because desktop `.dll`/`.dylib`/`.so` files exceed 100 MB).
2. **NobodyWho 13.0.0 ABI & `Q4_K_M` GGUF rules**:
   - `NobodyWhoModel` and `NobodyWhoChat` inherit `RefCounted` (NOT `Node`) and use async static factories (`await ClassDB.class_call_static(&"NobodyWhoModel", &"create", path, {})` / `NobodyWhoChat.create(model, cfg)`). Use `n_ctx` (not `context_size`) and `use_gpu: true`; pass `"template_variables": {"enable_thinking": false}` and stream via `stream.next_token()`.
   - Never pack multi-GB `.gguf` files into `.pck` (2 GB `.pck` limit); load via `LocalModelLoader.gd` (`AB_AI_MODEL_PATH` -> `user://models/` -> atomic `.part` copy from platform sidecar `models/` or macOS `../Resources/models/`). Always verify `tokenizer.chat_template` via [`tools/verify_gguf.py`](tools/verify_gguf.py) and `LocalModelLoader.is_valid_gguf()`.
   - Non-AI test runners (`test_stage_one.py`, `test_levels.py`, `test_campaign_progress.py`, `test_lobby.py`, `test_online_match.py`) set `AB_AI_DISABLED=1` so quick headless runs never abort mid-Vulkan tensor upload on exit.
3. **Compatibility & hygiene**: Keep `window/dpi/allow_hidpi=true` in [`project.godot`](project.godot), use `signal.get_connections().is_empty()` and `DisplayServer.tts_get_voices()`, never commit `models/*.gguf`, `addons/nobodywho/*.dll|dylib|so|pdb`, or `ai_proxy/.env`, and start asset checks with [`assets/README.md`](assets/README.md).
4. **Shared contracts & ownership**:
   - [`autoloads/EventBus.gd`](autoloads/EventBus.gd) is the cross-system signal contract — keep signal signatures stable (`ai_response_updated` added for live token streaming).
   - Ownership: `scenes/ui/` (UI/UX), `scenes/game/` + `scripts/` + `EventBus`/`GameState`/`Preferences`/`AudioManager` (Gameplay/Integration), `autoloads/NetworkManager.gd` + `autoloads/MatchSession.gd` + `scenes/game/network/` (Multiplayer), `autoloads/AIManager.gd` + `scripts/ai/` (Offline NobodyWho AI).

## Architecture Overview

- **Entry scene**: [`scenes/ui/MainMenu.tscn`](scenes/ui/MainMenu.tscn) (`PlayBtn` → [`LevelSelect.tscn`](scenes/ui/LevelSelect.tscn) → `Game.tscn`, `LobbyBtn` → `Lobby.tscn`, `SettingsBtn` → `Settings.tscn`, plus `HowToPlay`).
- **Autoload singletons** (`project.godot`):
  - [`autoloads/EventBus.gd`](autoloads/EventBus.gd) — UI, online match/session, gameplay/physics, network, and AI signals.
  - [`autoloads/GameState.gd`](autoloads/GameState.gd) — `Phase` enum, `is_online`, `players`, `round_result`, `stars`, `begin_single_player()`, and score helpers.
  - [`autoloads/CampaignProgress.gd`](autoloads/CampaignProgress.gd) — Atomic `user://campaign.cfg` persistence of per-level best stars (`1`–`3`) and best score, plus sequential unlock progression (kept separate from online play).
  - [`autoloads/NetworkManager.gd`](autoloads/NetworkManager.gd) — Two-player (`MAX_PLAYERS := 2`, `PORT := 7777`), host-authoritative ENet lobby + countdown + match seed. Never changes scenes.
  - [`autoloads/Preferences.gd`](autoloads/Preferences.gd) — `Master`/`Music`/`SFX` buses, `user://settings.cfg` persistence (incl. `[assistant]`: `bird`, `voice`, `apply_bird_to_slingshot`, `muted`, `tts`), `assistant_settings_changed`, and fullscreen display.
  - [`autoloads/AudioManager.gd`](autoloads/AudioManager.gd) — Persistent music player (`menu`/`game`), pooled SFX players, and 6 AI companion cue chimes (`ai_chime_*`) with `PROCESS_MODE_ALWAYS` and headless guards.
  - [`autoloads/AIManager.gd`](autoloads/AIManager.gd) — Pure offline on-device NobodyWho client (`NobodyWhoModel` + `NobodyWhoChat` + `GameTools`), progressive token streaming (`ai_response_updated` -> `ai_response_received`), `warm_up()`, `request_greeting()`, `trigger_event()`, `ask()`, board-state cache invalidation, cooldown/round budgets, context isolation, mute support, and `set_transport_override()` hook for mocked CI tests. No backend proxy or API keys required.
  - [`autoloads/MatchSession.gd`](autoloads/MatchSession.gd) — Persistent `/root/MatchSession` RPC endpoint managing online match loading, 20 Hz motion + reliable lifecycle snapshots, Fortress Cup / Single round state, rematch voting, and disconnect recovery.
- **Navigation helper**: [`scenes/game/network/SceneNavigation.gd`](scenes/game/network/SceneNavigation.gd) (`Navigation.go_to(tree, path)`) emits `EventBus.scene_change_requested` when connected (inside `Game.tscn`), or falls back to `tree.change_scene_to_file.call_deferred` when scenes run standalone (F6).
- **Gameplay, Campaign & Online Duels** (`scenes/game/`):
  - [`Game.tscn`](scenes/game/Game.tscn) / [`Game.gd`](scenes/game/Game.gd) — Supports both single-player campaign (`GameState.begin_single_player`) and host-authoritative two-player LAN matches (`MatchSession.attach_game`).
  - [`network/DuelStage.gd`](scenes/game/network/DuelStage.gd), [`MatchProtocol.gd`](scenes/game/network/MatchProtocol.gd), [`RoundSeries.gd`](scenes/game/network/RoundSeries.gd), [`TurnClock.gd`](scenes/game/network/TurnClock.gd), [`TurnManager.gd`](scenes/game/network/TurnManager.gd) — Mirrored Red/Blue forts with isolated `World2D` SubViewports, 60s turn deadlines, packet/shot validation, and 5-round Fortress Cup standings.
  - [`slingshot/slingshot.gd`](scenes/game/slingshot/slingshot.gd), [`Bird.gd`](scenes/game/slingshot/Bird.gd), [`FlockArt.gd`](scenes/game/slingshot/FlockArt.gd), [`FlightTrail.gd`](scenes/game/slingshot/FlightTrail.gd) — Mouse, touch, and keyboard aiming (`A`/`D`, `W`/`S`, `Space`; plus Guest `Left`/`Right`/`Up`/`Down`/`Enter`), power-bird visuals (`DuelDraft`), and settle detection.
  - [`network/DuelDraft.gd`](scenes/game/network/DuelDraft.gd) & [`network/DuelPower.gd`](scenes/game/network/DuelPower.gd) — Seeded matching hands of 3–7 power birds (`Nova`, `Trio`, `Comet`, `Titan`, `Arc`, `Gale`), automatic/contact abilities, and power SFX (`arc.wav`, `comet.wav`, `gale.wav`, `nova.wav`, `titan.wav`, `trio.wav`).
  - [`objects/DestructibleBody.gd`](scenes/game/objects/DestructibleBody.gd), `Block.gd`, `Pig.gd` — Impulse/speed-based damage, deferred destruction, damage ownership attribution, `level_body`/`level_target` groups (duel forts use shared wall finishes while solo levels keep material textures).
  - [`levels/Campaign.gd`](scenes/game/levels/Campaign.gd), [`Level.gd`](scenes/game/levels/Level.gd), [`DuelSky.gd`](scenes/game/levels/DuelSky.gd), [`RockShelf.gd`](scenes/game/levels/RockShelf.gd) — 5 solo campaign levels (`Level01`–`Level05`) plus 3 multiplayer-only duel forts (`Level06` Sun steps, `Level07` Frost ravine, `Level08` Sky keep) in the **8-round Fortress Cup**; floor at `y=624`.
- **UI**: Shared styling in [`scenes/ui/GameUI.gd`](scenes/ui/GameUI.gd) (`OptionButton`/`PopupMenu` theme styles), single-player (`HUD`, `LevelSelect`, `LevelCard`, `LevelPreview`, `GameOver`), multiplayer (`Lobby`, `MultiplayerHUD`, `MultiplayerResults`, `ConnectionStatus`, [`DuelHand.gd`](scenes/ui/DuelHand.gd), [`FlockBanner.gd`](scenes/ui/FlockBanner.gd), [`FlockPortrait.gd`](scenes/ui/FlockPortrait.gd)), shared overlays (`Pause`, `Settings`, `HowToPlay`, `RoundFeedback`), and [`AIChat.gd`](scenes/ui/AIChat.gd) + [`VoiceBridge.gd`](scripts/ai/VoiceBridge.gd) + [`GameSnapshot.gd`](scripts/ai/GameSnapshot.gd).

## Coding Conventions

- Typed GDScript (`-> void`, `-> Error`, typed parameters and locals); use explicit `: Type =` instead of `:=` when calling methods on untyped `Node` references, and guard `child.get("prop") != true` (never `bool(null)`) when inspecting mixed level children.
- Headless guards: check `DisplayServer.get_name() != "headless"` before hardware audio playback, TTS, mic capture, or window mode changes.
- Deferred physics cleanup: emit destruction via `call_deferred` and mark dead targets immediately so fading debris cannot double-score or keep a level alive.

## Current Status & Remaining Release Work

Delivered on **`origin/main`** (through **PR #19**, commit `7e43b32`):
- **Single-player campaign & physics**: 5-level campaign (`Level01`–`Level05`) with saved stars/scores, destructible physics, and `TileMapLayer` terrain (`Scenery.gd`/`Grid.gd`).
- **8-round Fortress Cup & Duel Powers** (**PR #18**, `feature/network/sky-cup`): Added 3 duel arenas (`Level06` Sun steps, `Level07` Frost ravine, `Level08` Sky keep) with dynamic skies/weather (`DuelSky.gd`, `RockShelf.gd`), seeded 3–7 card power-bird hands (`Nova`, `Trio`, `Comet`, `Titan`, `Arc`, `Gale` via `DuelDraft.gd` + `DuelPower.gd` + `DuelHand.gd`), live bird portraits (`FlockPortrait.gd`, `FlockBanner.gd`), and custom power WAV SFX (`arc`, `comet`, `gale`, `nova`, `titan`, `trio`).
- **On-Device NobodyWho AI Companion** (`feature/ai/nobodywho-local-llm`, commit `eabb0a9`, migrating off cloud/proxy `ai_proxy/`):
  - Installed NobodyWho v13.0.0 (`addons/nobodywho/`, EUPL v1.2) + Qwen3 `Q4_K_M` GGUF (Apache 2.0, `enable_thinking: false`).
  - [`scripts/ai/LocalModelLoader.gd`](scripts/ai/LocalModelLoader.gd) (binary GGUF v2/v3 KV parser checking `tokenizer.chat_template`, atomic `.part` copy from platform sidecars `<GameDir>/models/` or macOS `../Resources/models/` into `user://models/`), [`scripts/ai/CoachPrompts.gd`](scripts/ai/CoachPrompts.gd) (personas, rules, guardrails, `HIDDEN` rule, live tactical shot readout, `<think>` stripping), [`scripts/ai/GameTools.gd`](scripts/ai/GameTools.gd) (`get_live_game_state`, `analyze_best_shot`, `get_available_cards`).
  - **Benchmarked on user laptop (`i7-1165G7`, `Intel Iris Xe`, `15.7 GB` RAM)**: `Qwen3-4B` (2.50 GB) = `5.2 tok/s` (~15.7 s shot reply, too slow for real-time), **`Qwen3-1.7B` (1.28 GB, set default)** = `9.9–16.3 tok/s` (~3.9–7.4 s), `Qwen3-0.6B` (0.48 GB) = `40–46 tok/s` (~1.0 s). Verified streaming UI (`AIChat.gd` + `%ToastCard`), Windows/macOS sidecar packaging (`tools/package_release.py`, `export_presets.cfg`), and full regression pass on Godot `4.7.2` (`test_ai` `64/64`, `LiveCoachSmoke` `LIVE_COACH_OK`, `TurnManager` `133`, `StageOne` `67x2`, `Levels` `171x2`, `CampaignProgress` `50x2`, `Lobby` `101`, `OnlineMatch menu` `1868`).
- **CI & Submission Workflows**: Updated [`.github/actions/godot-43/action.yml`](.github/actions/godot-43/action.yml), [`.github/workflows/godot-4.3.yml`](.github/workflows/godot-4.3.yml), and [`.github/workflows/submission.yml`](.github/workflows/submission.yml) to Godot `4.7.2` + NobodyWho v13.0.0 + `Qwen3-1.7B-Q4_K_M` Windows bundle + `run_demo.py --smoke-test`.
- **Online test hardening** (**PR #19**, `fix/online-opening-shot`): Host waits for aim readiness before opening test shots and checks navigation after help panel frees.

Remaining release notes (see [`docs/GAMEPLAY_REVIEW.md`](docs/GAMEPLAY_REVIEW.md)):
- Physical two-computer LAN/firewall testing (automated tests use localhost UDP).
- Internet matchmaking / NAT traversal / dedicated public servers remain outside the local/LAN scope.

## Deeper Documentation & Skills

- Docs: [`docs/ONLINE_MULTIPLAYER.md`](docs/ONLINE_MULTIPLAYER.md), [`docs/ONLINE_MATCH_CONTRACT.md`](docs/ONLINE_MATCH_CONTRACT.md), [`docs/AI_CHATBOT.md`](docs/AI_CHATBOT.md), [`docs/STAGE_ONE_INTEGRATION.md`](docs/STAGE_ONE_INTEGRATION.md), [`docs/LEVELS.md`](docs/LEVELS.md), [`docs/GODOT_4_3_COMPATIBILITY.md`](docs/GODOT_4_3_COMPATIBILITY.md), [`docs/GAMEPLAY_REVIEW.md`](docs/GAMEPLAY_REVIEW.md), [`assets/README.md`](assets/README.md).
- On-demand skills in `.agents/skills/`:
  - `godot-workflow`: Run tests (`test_lobby.py`, `test_turn_manager.py`, `test_stage_one.py`, `test_campaign_progress.py`, `test_levels.py`, `test_ai.py`, `test_online_match.py`), demos, visual captures, and Godot 4.3 CI checks.
  - `multiplayer-architecture`: `EventBus` contracts, `NetworkManager`, `MatchSession`, `MatchProtocol`, `DuelStage`, `RoundSeries` Fortress Cup, `TurnClock`, and `TurnManager` v1.
