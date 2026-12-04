# Angry Birds Multiplayer

Godot **4.3** · GDScript · 1280 × 720

Stage one includes five playable physics levels, destructible wood/glass/stone structures, pigs, campaign selection with saved records, and TurnManager v1. The two-player ENet lobby remains separate. Only the chatbot/AI hints remain outside this delivery.

## Run

1. Import `project.godot` in **Godot 4.3**.
2. Press **F5**, then **Play**, and select an unlocked level.
3. Drag the bird backward and release. Defeat every pig, either directly or by collapsing the structure. Use **Next level** after a win to progress through all five levels.

Clearing a level unlocks the next. Stars and best scores are saved locally across restarts; a lower replay result never overwrites a better record. Results return to level selection, where completed levels can be replayed.

A/D adjust the keyboard launch angle, W/S adjust power, and Space launches. Escape pauses or resumes. Settings opened from Pause leave the round paused. Restart and Play again create a fresh round.

T, Y and G are not cheats in the real game. The separate `debug/UIDemo.tscn` supports T to update score/birds, G for victory, and L for defeat when checking the UI alone.

## Stage-one scope

| Area | Integrated behavior |
|---|---|
| Gameplay | Limited drag, trajectory preview, rigid-body collisions, shot settlement, score, win/loss and replay |
| Levels | Outpost (3 birds), Twin towers (4), Citadel (5), The bridge (5) and Stronghold (5), with real gravity/contact damage |
| Campaign | Five level previews, sequential unlocks, saved stars and independent best scores |
| UI | Main Menu, level selection, HUD, Pause, results and Settings share styling and real game events |
| Audio | Persistent music, hover/click/launch/impact/result sounds, independent master/music/effects volume |
| Settings | Saved audio and fullscreen choices, including while paused |
| Lobby | Existing two-instance host/join/readiness/countdown/disconnect behavior |
| TurnManager | Independent rules, now also used by the single-player Game scene |
| AI delivery | Deferred: AIManager and chatbot/hints only |

## Verify

The helpers require a real 4.3 runtime. Set `GODOT_BIN` or pass `--godot /path/to/Godot4.3`.

```bash
python3 tools/test_stage_one.py
python3 tools/test_levels.py
python3 tools/test_campaign_progress.py
python3 tools/test_lobby.py
python3 tools/test_turn_manager.py
```

`test_stage_one.py` exercises mouse input, physics contacts, score/ammo updates, pause, settings persistence, last-bird victory, defeat, keyboard launch and restart at 1280×720 and 960×540. `test_levels.py` additionally plays all five levels with real shots, checks initial stability and material strength, drops a real stone onto a pig, and tests progression/replay. `test_campaign_progress.py` uses separate write/read processes to verify saved progress, record retention, locked-card guards, malformed data handling and UI bounds at both sizes. All test saves are isolated from player records. The lobby suite includes real UDP peers. TurnManager is additionally tested in an empty project.

GitHub Actions downloads the official Godot 4.3 Linux runtime, imports a fresh checkout, runs all five suites, renders all UI/game screens through software OpenGL and uploads fifteen screenshots as `stage-one-screens`.

For a local visual capture, run `debug/VisualReview.tscn` with a rendering device. Images are written to `.godot/previews/`.

## Code map

| Path | Responsibility |
|---|---|
| `scenes/game/Game.gd` | Single-player lifecycle, level loading, authoritative score, pause and restart |
| `scenes/game/slingshot/` | Pointer/keyboard aiming and bird physics |
| `scenes/game/objects/` | Reusable Block/Pig scenes and contact-based health/damage |
| `scenes/game/levels/` | Five authored levels, level effects and campaign order |
| `scenes/game/practice/` | Debug-only target fixture; Play opens the real campaign |
| `scenes/game/network/TurnManager.gd` | Standalone turn and bird-allocation rules |
| `scenes/ui/` | UI scenes/controllers and shared `GameUI.gd` styling |
| `autoloads/EventBus.gd`, `GameState.gd` | Shared event contract and match state |
| `autoloads/Preferences.gd`, `AudioManager.gd` | Saved preferences, audio buses, persistent sound/music |
| `autoloads/CampaignProgress.gd` | Sequential unlocks, saved stars and best scores |
| `autoloads/NetworkManager.gd` | Two-player ENet lobby |
| `scripts/Grid.gd` | Grid coordinates and placement |

See [stage-one integration](docs/STAGE_ONE_INTEGRATION.md), [Lobby](docs/LOBBY_STAGE_1.md), [TurnManager](docs/TURN_MANAGER_V1.md), [level design and physics](docs/LEVELS.md), and [asset inventory](assets/README.md).

## Team workflow

Work on a feature or integration branch and open a pull request against `main`. Keep the shared signal names compatible, run the 4.3 checks, and get one review before merging. The integration branch intentionally spans the UI and gameplay areas. The Block/Pig/level work has moved into the gameplay integration; the AI teammate owns the chatbot/hints.
