# Angry Birds Multiplayer — Godot 4 Base Project

> **Stack:** Godot 4.3 · GDScript · ENet multiplayer  
> **Team size:** 4 (see role table below)

**Team runtime: Godot 4.3.** Open and save this project with 4.3 so teammates can use the same checkout. The launch/test tools check the engine version; pass `--godot /path/to/Godot4.3` or set `GODOT_BIN` when necessary. See [4.3 compatibility](docs/GODOT_4_3_COMPATIBILITY.md) for the regression fix and validation status.

**Current local milestone:** the two-player networking lobby and asset catalog are implemented. See [Lobby stage 1](docs/LOBBY_STAGE_1.md) for launch commands and integration details, and [Assets](assets/README.md) for the organized resource inventory.

**TurnManager v1:** the independent turn-rules component and interactive test room are ready. See [TurnManager v1](docs/TURN_MANAGER_V1.md) for the demo, 124-check test suite and the API the gameplay scene can call.

---

## Folder Layout

```
angry-birds-multiplayer-godot/
├── project.godot           # Engine config (viewport, input map, autoloads)
├── .gitignore              # Godot 4-aware ignore rules
│
├── autoloads/              # Global singletons (always in memory)
│   ├── EventBus.gd         # 🔔 Signal bus — all cross-system events live here
│   ├── GameState.gd        # 📦 Shared state (scores, phase, player registry)
│   └── NetworkManager.gd   # 🌐 ENet host/join wrapper stub
│
├── scenes/
│   ├── ui/                 # 🎨 UI/UX Designer owns this folder
│   │   ├── MainMenu.tscn / .gd
│   │   ├── Lobby.tscn   / .gd
│   │   ├── HUD.tscn     / .gd
│   │   ├── Pause.tscn   / .gd
│   │   ├── GameOver.tscn/ .gd
│   │   └── Settings.tscn/ .gd
│   └── game/               # 🎮 GDScript Dev & Integration Lead owns this
│       └── Game.tscn / .gd
│
├── scripts/
│   └── Grid.gd             # Utility class (class_name Grid) — no autoload
│
└── assets/
    ├── ui/                 # Icons, fonts, UI sprites
    │   └── icon.svg        # Placeholder app icon
    ├── tiles/              # Level tile sprites (.gitkeep placeholder)
    └── audio/              # SFX & music (.gitkeep placeholder)
```

---

## Autoload Singletons

| Singleton | Path | Purpose |
|---|---|---|
| `EventBus` | `autoloads/EventBus.gd` | All game-wide signals. **Never** call another system directly — always go through EventBus. |
| `GameState` | `autoloads/GameState.gd` | Read-only shared state. Use helpers (`add_score`, `register_player`). |
| `NetworkManager` | `autoloads/NetworkManager.gd` | ENet host/join. Owned by Multiplayer Engineer. |

---

## Core Integration Signals (EventBus)

### UI signals
| Signal | Args | Description |
|---|---|---|
| `scene_change_requested` | `scene_path: String` | Any screen emits this; `Game.gd` changes the scene. |
| `pause_toggled` | `is_paused: bool` | HUD pause button ↔ Pause menu. |
| `score_updated` | `player_id, new_score` | GameState → HUD refresh. |
| `game_over_triggered` | `winner_id, scores` | End of round → GameOver screen. |

### Game / physics signals
| Signal | Args | Description |
|---|---|---|
| `bird_launched` | `player_id, velocity` | Bird fired from slingshot. |
| `structure_destroyed` | `type, points, player_id` | Pig/block destroyed (awards points). |
| `level_cleared` | `player_id` | All pigs defeated. |

### Network signals
| Signal | Args | Description |
|---|---|---|
| `peer_joined` | `peer_id, player_name` | New player in lobby. |
| `peer_left` | `peer_id` | Player disconnected. |
| `match_countdown_started` | `seconds` | Pre-match countdown. |
| `match_started` | — | Host signals everyone to load Game scene. |

### AI signals
| Signal | Args | Description |
|---|---|---|
| `ai_hint_requested` | `player_id, game_state_snapshot` | Triggers AI backend call. |
| `ai_hint_ready` | `player_id, hint_text` | AI response ready to display. |

---

## Branch Workflow

```
main
├── feature/ui/<name>         → UI/UX Designer
├── feature/gameplay/<name>   → GDScript Developer & Integration Lead
├── feature/network/<name>    → Multiplayer Engineer
└── feature/ai/<name>         → AI Integration Engineer
```

**Rules:**
1. **Never commit directly to `main`** — open a PR and get one review.
2. Each role owns the folders listed above. Cross-folder edits need team sign-off.
3. `autoloads/EventBus.gd` is the **shared contract** — signal name changes must be announced in the team channel before merging.
4. `project.godot` changes (new autoloads, input actions) are Integration Lead territory.
5. Run `git pull --rebase origin main` before starting a new feature branch.

---

## Input Map

| Action | Player 1 | Player 2 |
|---|---|---|
| Aim left | `A` | `←` |
| Aim right | `D` | `→` |
| Aim up | `W` | `↑` |
| Aim down | `S` | `↓` |
| Launch | `Space` | `Enter` |
| Pause | `Escape` | `Escape` |

Gamepad bindings can be added per-player in `project.godot → Input Map`.

---

## Getting Started

```bash
# 1. Clone
git clone <repo-url>
cd angry-birds-multiplayer-godot

# 2. Open in Godot 4.3+
#    File → Open Project → select this folder

# 3. First import: Godot will rebuild the .godot/ cache (gitignored).

# 4. Create your feature branch
git checkout -b feature/<role>/<short-description>
```

---

## Role Responsibilities Summary

| Role | Primary ownership | Key files |
|---|---|---|
| **UI/UX Designer** | `scenes/ui/` | All `.tscn` + `.gd` files in `scenes/ui/`, `assets/ui/` |
| **GDScript Dev & Integration Lead** | `scenes/game/`, `scripts/`, `autoloads/EventBus.gd`, `autoloads/GameState.gd` | `Game.gd`, `Grid.gd`, `EventBus.gd`, `GameState.gd` |
| **Multiplayer Engineer** | `autoloads/NetworkManager.gd` | `NetworkManager.gd`, future `scenes/game/levels/` networking |
| **AI Integration Engineer** | New `autoloads/AIManager.gd` (to be created) | AI signal handlers, Gemini/OpenAI API calls |

---

*Current delivery: networking lobby stage 1, asset preparation and standalone TurnManager v1. Playable levels, gameplay wiring and AI integration remain separate tasks.*
