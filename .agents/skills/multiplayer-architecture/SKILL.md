---
name: multiplayer-architecture
description: >-
  Use when editing or integrating EventBus, GameState, NetworkManager, Lobby,
  MatchSession, MatchProtocol, DuelStage, RoundSeries, TurnClock, SceneNavigation,
  or TurnManager v1.
---

# Multiplayer, Navigation & Turn Architecture

## 1. Signal Bus (`autoloads/EventBus.gd`)

Use signals instead of direct cross-system calls:
- **UI**: `scene_change_requested(scene_path: String)`, `pause_toggled(is_paused: bool)`, `score_updated(player_id: int, new_score: int)`, `birds_left_updated(player_id: int, birds_left: int)`, `targets_updated(remaining: int, total: int)`, `restart_requested()`, `next_level_requested()`, `level_loaded(number: int, total: int, title: String)`, `game_over_triggered(winner_id: int, scores: Dictionary)`
- **Online Match UI & Session**: `online_turn_changed(current_player_id: int, turn_id: int, phase: String)`, `online_clock_updated(remaining_ms: int, expired: bool)`, `online_stats_updated(players: Dictionary)`, `online_match_finished(winner_id: int, is_draw: bool, scores: Dictionary)`, `online_session_exited(reason: String)`, `online_rematch_requested()`
- **Gameplay/Physics**: `bird_launched(player_id: int, velocity: Vector2)`, `structure_destroyed(type: String, points: int, player_id: int)`, `level_cleared(player_id: int)`
- **Network**: `peer_joined(peer_id: int, player_name: String)`, `peer_left(peer_id: int)`, `match_countdown_started(seconds: int)`, `match_started()`
- **AI**: `ai_hint_requested(player_id: int, game_state_snapshot: Dictionary)`, `ai_hint_ready(player_id: int, hint_text: String)`, `ai_response_received(player_id: int, data: Dictionary)`, `ai_status_changed(is_loading: bool, status_text: String)`, `ai_chat_toggled(is_open: bool)`

## 2. Lobby & ENet Flow (`autoloads/NetworkManager.gd` + `scenes/ui/Lobby.gd`)

- **Topology**: 2 players (`MAX_PLAYERS := 2`), host peer ID `1`, default port `7777`, `CONNECT_TIMEOUT := 8.0`, `COUNTDOWN_SECONDS := 3`.
- **Host / Client**: `host_game(name, port)` opens ENet server (`MAX_PLAYERS - 1`); `join_game(address, name, port)` connects and sends `_register_player.rpc_id(1, local_name)`.
- **Authoritative roster**: Host validates senders, enforces `MAX_PLAYERS`, broadcasts `_sync_players.rpc(roster)`, and syncs `GameState.players`. After countdown `1 -> 0`, `_begin_match.rpc(seed)` sets `match_running = true` and emits `EventBus.match_started`.
- **Match format**: `MatchSession.cup_mode` defaults to `true` (**Fortress Cup / 8 rounds** across `Level01`–`Level05` plus duel forts `Level06` Sun steps, `Level07` Frost ravine, `Level08` Sky keep); host can toggle **Single round** and `MatchSession.set_level(path)`.

## 3. Authoritative Online Matches (`autoloads/MatchSession.gd` + `scenes/game/network/`)

- **Persistent endpoint**: `/root/MatchSession` survives scene transitions between `Lobby.tscn` and `Game.tscn`.
- **Loading barrier**: Both peers load `Game.tscn` (`GameState.is_online == true`) and run `MatchSession.attach_game(self)` -> `Game.begin_online_match(config)`. Guest freezes level bodies and signals ready; host opens input only after both worlds load (15s `LOAD_TIMEOUT`).
- **Mirrored Duel Arenas (`DuelStage.gd`)**: Each peer creates Red (left) and Blue (right) arenas in isolated `World2D` `SubViewport`s using canonical coordinates. Right-side input maps through the mirrored viewport transform so shot `pull: Vector2` remains canonical.
- **Validation & Replication (`MatchProtocol.gd`)**:
  - Shots send `{match_id, turn_id, pull}` via RPC; actor is derived strictly from `multiplayer.get_remote_sender_id()`. Pull length must be `8..105` px.
  - Host runs `TurnManager` + `TurnClock` (60s monotonic deadline during `AIMING`) + physics, broadcasting 20 Hz unreliable motion snapshots and reliable lifecycle/score/tombstone packets.
  - Clearing a fort awards 500 pts per unused bird once physics settle (unless timed out).
- **Power Birds (`DuelDraft.gd` & `DuelPower.gd`)**: Both peers receive the same seeded shuffled hand of 3–7 cards (`Nova`, `Trio`, `Comet`, `Titan`, `Arc`, `Gale` — always including `Nova` and `Trio`); `DuelHand.gd` lets players pick via card click or keys `1`–`7`, host validates the slot and runs power physics, and `FlockPortrait.gd`/`FlockBanner.gd` track active/upcoming bird portraits.
- **Fortress Cup (`RoundSeries.gd`) & Recovery**:
  - `RoundSeries.ROUNDS == 8`; cup config carries `series: {id, player_ids, round_index, history}`. Both players vote **Next round** (or **New cup** after round 8, or rematch in single-round mode); starter alternates.
  - Local `Pause` and `AIChat` block local aiming (`refresh_online_controls()`) without pausing the shared simulation. Disconnects freeze gameplay and show `ConnectionStatus` recovery UI.
  - Godots 4.3 note: `RoundSeries.LEVELS` uses a literal array (`const LEVELS := [...]` instead of cross-script constant expressions).

## 4. TurnManager v1 (`scenes/game/network/TurnManager.gd`)

Standalone `Node` (`IDLE`, `AIMING`, `RESOLVING`, `FINISHED`) with monotonic `turn_id` tokens (`start_match`, `try_launch`, `resolve_shot`, `remove_player`, `finish_match`, `reset_match`, `get_snapshot`). Mutating calls inside signal handlers return `ERR_BUSY` (use `call_deferred`).

## 5. Scene Navigation (`scenes/game/network/SceneNavigation.gd`)

`Navigation.go_to(tree, scene_path)` emits `EventBus.scene_change_requested` if connected (`Game.gd` connects to it), or calls `tree.change_scene_to_file.call_deferred(scene_path)` when standalone. Always use `signal.get_connections().is_empty()` for Godot 4.3 compatibility.
