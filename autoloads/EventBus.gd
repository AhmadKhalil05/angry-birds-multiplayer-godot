## EventBus.gd
## ============================================================
## Global signal bus (Autoload singleton: "EventBus")
##
## Usage:
##   Emit  → EventBus.game_started.emit(data)
##   Listen → EventBus.game_started.connect(_on_game_started)
##
## Naming convention:
##   past-tense for events that already happened  (player_died)
##   imperative  for requests to other systems    (request_pause)
##
## Owner: GDScript Developer & Integration Lead
## ============================================================
extends Node

# ------------------------------------------------------------------
# UI signals
# ------------------------------------------------------------------
## Emitted when the main menu requests a scene transition.
signal scene_change_requested(scene_path: String)

## Emitted when the pause menu should toggle.
signal pause_toggled(is_paused: bool)

## Emitted when HUD needs a score refresh.
signal score_updated(player_id: int, new_score: int)

signal birds_left_updated(player_id: int, birds_left: int)
signal targets_updated(remaining: int, total: int)
signal restart_requested
signal next_level_requested
signal level_loaded(number: int, total: int, title: String)

## Emitted when the game-over screen should appear.
signal game_over_triggered(winner_id: int, scores: Dictionary)

# ------------------------------------------------------------------
# Game / physics signals
# ------------------------------------------------------------------
## Emitted when a bird is launched.
signal bird_launched(player_id: int, velocity: Vector2)

## Emitted when a structure is destroyed (pig or block).
signal structure_destroyed(type: String, points: int, player_id: int)

## Emitted when all pigs on a level are cleared.
signal level_cleared(player_id: int)

# ------------------------------------------------------------------
# Multiplayer / network signals
# ------------------------------------------------------------------
## Emitted when a peer joins the lobby.
signal peer_joined(peer_id: int, player_name: String)

## Emitted when a peer leaves.
signal peer_left(peer_id: int)

## Emitted when lobby countdown starts.
signal match_countdown_started(seconds: int)

## Emitted when the host signals all clients to load the game scene.
signal match_started()

# ------------------------------------------------------------------
# AI / hint signals
# ------------------------------------------------------------------
## Emitted to request an AI hint for a player.
signal ai_hint_requested(player_id: int, game_state_snapshot: Dictionary)

## Emitted when an AI hint is ready to display.
signal ai_hint_ready(player_id: int, hint_text: String)

## Emitted with structured AI coach JSON response.
signal ai_response_received(player_id: int, data: Dictionary)

## Emitted when AI request status changes (loading / online / offline).
signal ai_status_changed(is_loading: bool, status_text: String)

## Emitted when the in-game AI coach drawer opens or closes.
signal ai_chat_toggled(is_open: bool)
