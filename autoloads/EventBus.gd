## EventBus.gd
## ============================================================
## Global signal bus (Autoload singleton: "EventBus")
## Owner: GDScript Developer & Integration Lead
## ============================================================
extends Node

# ------------------------------------------------------------------
# UI signals
# ------------------------------------------------------------------
signal scene_change_requested(scene_path: String)
signal pause_toggled(is_paused: bool)
signal score_updated(player_id: int, new_score: int)
signal birds_left_updated(player_id: int, birds_left: int)
signal targets_updated(remaining: int, total: int)
signal restart_requested
signal next_level_requested
signal level_loaded(number: int, total: int, title: String)
signal game_over_triggered(winner_id: int, scores: Dictionary)

# ------------------------------------------------------------------
# Online Match UI & Session signals
# ------------------------------------------------------------------
signal online_turn_changed(current_player_id: int, turn_id: int, phase: String)
signal online_clock_updated(remaining_ms: int, expired: bool)
signal online_stats_updated(players: Dictionary)
signal online_match_finished(winner_id: int, is_draw: bool, scores: Dictionary)
signal online_session_exited(reason: String)
signal online_rematch_requested()

# ------------------------------------------------------------------
# Game / physics signals
# ------------------------------------------------------------------
signal bird_launched(player_id: int, velocity: Vector2)
signal structure_destroyed(type: String, points: int, player_id: int)
signal level_cleared(player_id: int)

# ------------------------------------------------------------------
# Multiplayer / network signals
# ------------------------------------------------------------------
signal peer_joined(peer_id: int, player_name: String)
signal peer_left(peer_id: int)
signal match_countdown_started(seconds: int)
signal match_started()

# ------------------------------------------------------------------
# AI / hint signals
# ------------------------------------------------------------------
signal ai_hint_requested(player_id: int, game_state_snapshot: Dictionary)
signal ai_hint_ready(player_id: int, hint_text: String)

## Emitted progressively as local LLM tokens stream in.
signal ai_reply_cancelled
signal ai_response_updated(player_id: int, partial_text: String, mode: String, persona: String)

## Emitted with structured AI coach JSON response.
signal ai_response_received(player_id: int, data: Dictionary)

## Emitted when AI request status changes (loading / online / offline).
signal ai_status_changed(is_loading: bool, status_text: String)

## Emitted when the in-game AI coach drawer opens or closes.
signal ai_chat_toggled(is_open: bool)
