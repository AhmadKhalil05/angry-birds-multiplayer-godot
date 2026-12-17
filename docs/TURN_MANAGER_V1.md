# TurnManager v1 — independent stage-one component

> Historical milestone. For the desktop release use [the current setup](../README.md) with Godot 4.7.2. See [the 25 forts](LEVELS.md) and [LAN instructions](ONLINE_MULTIPLAYER.md).

`scenes/game/network/TurnManager.tscn` is an instantiable Node that owns turn order, remaining birds and the transition from aiming to resolving a shot. It works with one player or an ordered list of player IDs. The default is three birds per player.

This is the second networking-role deliverable for the first, single-player milestone. It is provided separately from `Game.gd`: the gameplay owner can instantiate the scene and call its API when their bird/physics scene is ready. No changes to `project.godot`, the Lobby, NetworkManager, EventBus, GameState or Game.gd are required for this component.

## Try it in the current project

```bash
python3 tools/run_turn_demo.py
```

Or open `debug/TurnManagerDemo.tscn` in Godot and run the current scene with F6 (Cmd+R on macOS).

1. **Two players** starts Player 1 with three birds; only that player's Launch button is enabled.
2. **Launch** consumes one bird and locks both launch buttons while a short animation runs.
3. At flight completion, the next player can aim. Six settled shots finish a two-player match.
4. **Single player** keeps handing control back to that player until their three birds are used.
5. **Restart** cancels an animation and starts a fresh match in the selected mode.
6. **Finish level** simulates the gameplay owner reporting an early win and locks further launches.

The animated flight is a demonstration of the completion callback, not Angry Birds physics. Real bird motion, collision damage, score, win/loss detection and level loading stay with the gameplay systems. The debug scene reuses the already imported UI theme and preview sprites; the production TurnManager scene itself has no asset dependencies.

## Game integration

Instance `TurnManager.tscn` as a child named `TurnManager` in the eventual gameplay scene. The following example shows the call boundary; it is not installed into the current Game scene.

```gdscript
@onready var turns = $TurnManager

func setup_turns() -> void:
    turns.turn_started.connect(_on_turn_started)
    turns.match_finished.connect(_on_match_finished)
    turns.start_match([1], 3) # Single-player milestone.
    # For a local two-player test: turns.start_match([1, 2], 3)

func request_launch(player_id: int) -> void:
    var token: int = turns.turn_id
    if turns.try_launch(player_id, token) != OK:
        return
    # Spawn/apply the actual bird impulse here.
    # Keep player_id and token with that bird's completion callback.

func on_shot_settled(player_id: int, token: int) -> void:
    turns.resolve_shot(player_id, token)

func _on_turn_started(player_id: int, token: int) -> void:
    # Enable aiming and prepare the next bird; do not launch automatically.
    pass

func _on_match_finished(reason: String) -> void:
    # Let Game decide the score/results screen.
    pass
```

Call `resolve_shot` after the launched bird **and affected structures have settled**. A launch alone must not advance the turn. If all pigs have already been destroyed, Game can call `finish_match("level_cleared")` immediately, including during the resolving phase.

`turn_id` is a per-instance, monotonically increasing token. Keep the token captured at launch rather than reading the current token in a delayed callback. This prevents an old callback from finishing a later turn or a new match after restart. `turn_number` is the human-facing count and restarts at one for each match.

This v1 has no RPC or transport code. For future online play, run authoritative turn commands on the host; obtain the actor from the network sender, validate the request, and publish snapshots to client HUDs. Clients should not each advance an independent manager. Network state replication is a later integration step, outside this standalone single-player milestone.

## Public API

| Member | Meaning |
|---|---|
| `start_match(ids, birds_per_player = 3, starting_player_id = -1) -> Error` | Start from the first ID or an explicitly selected player; accepts ordinary or typed arrays of unique positive integers |
| `can_launch(player_id) -> bool` | True only while that player's turn is aiming |
| `try_launch(player_id, token) -> Error` | Atomically consume one bird and lock input during resolving |
| `resolve_shot(player_id, token) -> Error` | End the moving shot and select the next eligible player |
| `remove_player(player_id) -> Error` | Remove a disconnected/eliminated player; if current, advance safely |
| `finish_match(reason = "level_cleared") -> Error` | Finish early without starting another turn |
| `reset_match() -> Error` | Clear the match while preserving token uniqueness |
| `get_birds_left(player_id) -> int` | Remaining birds, or zero for an unknown ID |
| `get_snapshot() -> Dictionary` | Copy of phase, current player, roster, ammo, token, turn count, match number, revision and finish reason |
| `phase`, `current_player_id`, `turn_number`, `turn_id` | Current state for inspection |

Phases: `IDLE`, `AIMING`, `RESOLVING`, `FINISHED`. Automatic finish reasons are `birds_exhausted` and `no_players`; Game can supply its own nonempty early-finish reason.

Signals: `state_changed(snapshot)`, `turn_started(player_id, token)`, `shot_started(player_id, token)`, `turn_ended(player_id, token)`, `match_finished(reason)`. State is committed before signals fire. Signal listeners should read/observe the current notification; mutating commands return `ERR_BUSY` during a notification batch. Defer a reset or follow-up command with `call_deferred` when invoking it from one of these signals.

Rejected commands leave state, birds, revision and notifications unchanged. Errors distinguish invalid IDs/tokens (`ERR_INVALID_PARAMETER`), another player's request (`ERR_UNAUTHORIZED`), a second launch during flight (`ERR_BUSY`), inactive/finished operations (`ERR_UNAVAILABLE`), an unknown removal (`ERR_DOES_NOT_EXIST`) and replacing a live match without resetting (`ERR_ALREADY_IN_USE`).

## Validation

```bash
python3 tools/test_turn_manager.py
```

Observed with Godot **4.7.2**:

- **103 core checks**: input validation, full one-/two-player rounds, arbitrary peer IDs and selected starter, wrong-player and duplicate requests, stale callbacks across turns and restarts, copied snapshot isolation, player removal, exhausted-player skipping, early completion, signal order/reentrancy and independent instances.
- **21 demo checks**: actual scene loads, layout bounds, launch buttons, counters, waiting for animated flight, all six shots, mode changes, reset during flight and early finish.
- Total: **124 passing checks**, with no network ports or live gameplay scene needed.

The runner copies only the two TurnManager resource files and the core test script into an empty temporary Godot project for the 103 core checks. This proves that the production component does not depend on this project's autoloads, assets or UI. The 21 interactive-scene checks then run against the existing game project.

The existing lobby/assets regression suite is separately available with `python3 tools/test_lobby.py --offline`.

These original 4.7.2 results are historical, not proof of 4.3 compatibility. The team runtime is now pinned to **Godot 4.3** by the launch/test helpers, and the GitHub workflow runs this same suite with 4.3. See [compatibility validation status](GODOT_4_3_COMPATIBILITY.md).

## Review and merge

Branch: `feature/network/turn-manager-v1`, based on the published lobby commit `7c2cb48`. This change contains only the independent component, its debug scene/tests, launch tools, documentation and a README link. It does not wire the component into production gameplay yet.

The project owner confirmed that the Lobby PR has been merged into `main`. Compare this branch against `main` so the TurnManager PR shows only its own changes. No manual copying of files into another checkout is needed.
