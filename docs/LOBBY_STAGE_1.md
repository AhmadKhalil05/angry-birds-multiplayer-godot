# Multiplayer milestone 1: two-player lobby

> Historical milestone. For the desktop release use [the current setup](../README.md) with Godot 4.7.2. See [the 25 forts](LEVELS.md) and [LAN instructions](ONLINE_MULTIPLAYER.md).

These are historical first-milestone notes. The final lobby now launches synchronized matches through `MatchSession`; the earlier `game_scene_path` handoff is superseded. Use [the LAN multiplayer guide](ONLINE_MULTIPLAYER.md) for current run instructions.

This delivery covers the **first networking task**: a lobby that can run in two game instances. `TurnManager v1` is the next task and is not included in this milestone. The baseline project was copied with the existing local edits from branch `feature/network/lobby-base`.

## Run it

From the project directory:

```bash
python3 tools/run_lobby.py
```

This opens two game windows titled **Angry Birds / Host** and **Angry Birds / Guest**, and automatically connects them through `127.0.0.1:7777`. Click **I'm ready** in both windows, then **Start match** on the host. After the three-second countdown, both peers enter the match-ready state and receive `EventBus.match_started` with the same `NetworkManager.match_seed`.

To use another port:

```bash
python3 tools/run_lobby.py --port 7788
```

The launcher requires the team's **Godot 4.3** runtime. It searches common executable names and macOS 4.3 app locations. Supply `--godot /path/to/Godot4.3` or set `GODOT_BIN` when the runtime is elsewhere. Newer engines are rejected by the helper rather than silently upgrading the project.

For manual testing, run `scenes/ui/Lobby.tscn` with F6 in Godot. One instance creates a room; the other joins it. The main menu's **Multiplayer Lobby** button also opens this scene. Same-machine testing uses `127.0.0.1`; two computers on the same LAN use the host's local IP address and the same port. The host can copy its IP from the room screen. Internet matchmaking and NAT traversal are outside this local/LAN milestone.

## Implemented behavior

- Two slots, host plus one guest. ENet's client limit excludes the host.
- Player names are trimmed, limited to 16 characters, and default to `Player` when blank.
- The server owns the roster and ready state. RPC senders can only change their own readiness.
- Repeated roster snapshots and registration requests do not duplicate join notifications or slots.
- The guest cannot start a match. The host needs exactly two ready players.
- Unreadying or leaving cancels an active countdown.
- Both peers receive the same match seed and `match_started` event.
- The host can reset the match-ready state back to a room.
- A guest leaving resets the host's readiness and reopens the second slot.
- Host loss, failed connection, timeout and cancellation clear local session state.
- A failed connection or unavailable port produces a message and allows retrying.
- `GameState.players` is kept consistent with joins, departures and cleanup.

## Integration boundary

`Lobby.gd` has an exported `game_scene_path`, empty for milestone 1. This intentionally leaves the room visible in its match-ready state. When the gameplay team has the playable scene, set this property in the Inspector to `res://scenes/game/Game.tscn`. The lobby then forwards the existing scene-change contract on both peers after `match_started`.

`NetworkManager` never changes scenes. No EventBus signal names were changed, and no autoload was added. UI navigation now falls back to a direct transition when there is no active scene-change listener, so the placeholder main menu and settings screen can work independently. `Game.tscn`'s three invalid external scene references were also corrected so it loads successfully.

## Public API

| Method / data | Purpose |
|---|---|
| `host_game(name, port = 7777) -> Error` | Open a two-player room |
| `join_game(address, name, port = 7777) -> Error` | Join and wait for registration |
| `leave()` / `disconnect_all()` | Close the peer and clear session state |
| `has_session()` / `is_host()` | Check an active session and host role |
| `players` | `{peer_id: {name, ready}}` |
| `set_ready(value)` | Set local readiness through the server |
| `can_start_match()` | Host-only start gate |
| `start_match() -> Error` | Begin the synchronized countdown |
| `end_match()` | Host resets the room |
| `match_seed`, `match_running` | Gameplay integration state |

Local signals: `lobby_changed`, `status_changed`, `join_failed`, `server_lost`, `countdown_cancelled`, `match_ended`. Existing `EventBus.peer_joined`, `peer_left`, `match_countdown_started`, and `match_started` remain available to teammates.

## Validation

```bash
python3 tools/test_lobby.py --offline
python3 tools/test_lobby.py
```

The original offline run passed **26 checks** in Godot **4.7.2**: eight scene loads (including the debug launcher), two layout bounds checks, 15 roster, ready-state, countdown, match-reset and cleanup checks, and a check that all **475 added media resources** load successfully. The manifest records **480 files**, including license and credit notices. The compatibility fix adds **12 navigation checks**, bringing the offline suite to **38**. The current target is Godot **4.3**; see [compatibility validation status](GODOT_4_3_COMPATIBILITY.md) for which results were observed and which require CI.

The complete test runs real Godot processes and verifies host/guest connection, matching seeds, countdown cancellation, reconnection, host loss, invalid input, a join timeout, connection cancellation, a port collision and rejection of a third player.

**Validation results:** the 26 offline checks were observed directly. The project owner ran the complete networking test in their normal local terminal and reported that it passed, then opened the project in Godot and confirmed the UI worked. Real-process transport and manual UI results are owner-reported.

## Files to review

- `autoloads/NetworkManager.gd`: network/session lifecycle and authoritative RPCs.
- `scenes/ui/Lobby.tscn`, `Lobby.gd`, `LobbyTheme.tres`: editable lobby layout and UI state.
- `scenes/game/network/SceneNavigation.gd`: navigation fallback retaining the EventBus contract.
- `debug/LobbyDemo.*`, `debug/LobbySmoke.*`: optional demo and reproducible tests.
- `tools/run_lobby.py`, `tools/test_lobby.py`: local launch and verification.
- `assets/README.md`, `assets/catalog.json`, `assets/manifest.json`: asset inventory and sources.

The other edited files are the small scene-navigation fixes in `MainMenu.gd` and `Settings.gd`, plus the resource declarations in `Game.tscn`. The compatibility fix restores `project.godot` to the team's Godot **4.3** target.
