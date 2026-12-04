# Angry Birds Multiplayer

Godot **4.3** · GDScript · 1280 × 720

The stage-one integration connects single-player gameplay, the five UI screens, and TurnManager v1. The two-player ENet lobby remains separate. The AI owner's Pig, Block, three level scenes, and chatbot are still pending; the playable practice range is a temporary integration fixture.

## Run

1. Import `project.godot` in **Godot 4.3**.
2. Press **F5**, then **Play**.
3. Drag the bird backward and release. Clear the three practice targets before the birds run out.

A/D adjust the keyboard launch angle, W/S adjust power, and Space launches. Escape pauses or resumes. Settings opened from Pause leave the round paused. Restart and Play again create a fresh round.

T, Y and G are not cheats in the real game. The separate `debug/UIDemo.tscn` supports T to update score/birds, G for victory, and L for defeat when checking the UI alone.

## Stage-one scope

| Area | Integrated behavior |
|---|---|
| Gameplay | Limited drag, trajectory preview, rigid-body collisions, three birds, shot settlement, score, win/loss and replay |
| UI | Main Menu, HUD, Pause, results and Settings use the same styling and real game events |
| Audio | Persistent music, hover/click/launch/impact/result sounds, independent master/music/effects volume |
| Settings | Saved audio and fullscreen choices, including while paused |
| Lobby | Existing two-instance host/join/readiness/countdown/disconnect behavior |
| TurnManager | Independent rules, now also used by the single-player Game scene |
| AI delivery | Deferred: Pig, Block, three final levels, AIManager and chatbot |

## Verify

The helpers require a real 4.3 runtime. Set `GODOT_BIN` or pass `--godot /path/to/Godot4.3`.

```bash
python3 tools/test_stage_one.py
python3 tools/test_lobby.py
python3 tools/test_turn_manager.py
```

`test_stage_one.py` exercises mouse input, physics contacts, score/ammo updates, pause, settings persistence, last-bird victory, defeat, keyboard launch and restart at 1280×720 and 960×540. The lobby suite includes real UDP peers. TurnManager is additionally tested in an empty project.

GitHub Actions downloads the official Godot 4.3 Linux runtime, imports a fresh checkout, runs all three suites, renders all UI/game screens through software OpenGL and uploads the seven screenshots as `stage-one-screens`.

For a local visual capture, run `debug/VisualReview.tscn` with a rendering device. Images are written to `.godot/previews/`.

## Code map

| Path | Responsibility |
|---|---|
| `scenes/game/Game.gd` | Single-player lifecycle, level loading, authoritative score, pause and restart |
| `scenes/game/slingshot/` | Pointer/keyboard aiming and bird physics |
| `scenes/game/practice/` | Temporary target range, kept apart from the AI owner's level folder |
| `scenes/game/network/TurnManager.gd` | Standalone turn and bird-allocation rules |
| `scenes/ui/` | UI scenes/controllers and shared `GameUI.gd` styling |
| `autoloads/EventBus.gd`, `GameState.gd` | Shared event contract and match state |
| `autoloads/Preferences.gd`, `AudioManager.gd` | Saved preferences, audio buses, persistent sound/music |
| `autoloads/NetworkManager.gd` | Two-player ENet lobby |
| `scripts/Grid.gd` | Grid coordinates and placement |

See [stage-one integration](docs/STAGE_ONE_INTEGRATION.md), [Lobby](docs/LOBBY_STAGE_1.md), [TurnManager](docs/TURN_MANAGER_V1.md), and [asset inventory](assets/README.md).

## Team workflow

Work on a feature or integration branch and open a pull request against `main`. Keep the shared signal names compatible, run the 4.3 checks, and get one review before merging. The integration branch intentionally spans the UI and gameplay areas. AI-owned files are not replaced by the practice fixture.
