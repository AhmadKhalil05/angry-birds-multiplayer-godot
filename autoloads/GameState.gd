## GameState.gd
## ============================================================
## Global game-state singleton (Autoload: "GameState")
##
## Holds shared, authoritative state that multiple systems read.
## Do NOT put heavy logic here — only plain data + simple helpers.
##
## Owner: GDScript Developer & Integration Lead
## ============================================================
extends Node

# ------------------------------------------------------------------
# Enums
# ------------------------------------------------------------------
enum Phase {
	MENU,       ## Showing main menu / lobby
	LOADING,    ## Loading game scene
	PLAYING,    ## Active round in progress
	PAUSED,     ## Round paused
	GAME_OVER,  ## Round ended, results shown
}

# ------------------------------------------------------------------
# State
# ------------------------------------------------------------------
var current_phase: Phase = Phase.MENU

## Indexed by peer id (int). Value is a Dictionary:
##   { "name": String, "score": int, "birds_left": int }
var players: Dictionary = {}

## Number of local players (1 for online, 2 for local co-op).
var local_player_count: int = 1

## True when this machine is acting as host/server.
var is_host: bool = false

## Current level resource path (set before scene transition).
var current_level_path: String = ""

var round_result := ""
var stars := 0


func begin_single_player(level_path: String = "") -> void:
	reset()
	current_level_path = level_path
	local_player_count = 1
	is_host = false
	register_player(1, "Player")
	current_phase = Phase.PLAYING

# ------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------

## Register or update a player entry.
func register_player(peer_id: int, player_name: String) -> void:
	if not players.has(peer_id):
		players[peer_id] = {"name": player_name, "score": 0, "birds_left": 3}
	else:
		players[peer_id]["name"] = player_name

## Add points to a player's score.
func add_score(peer_id: int, points: int) -> void:
	if players.has(peer_id):
		players[peer_id]["score"] += points
		EventBus.score_updated.emit(peer_id, players[peer_id]["score"])

## Returns the peer_id of the player with the highest score, or -1 if no players.
func get_winner() -> int:
	var best_id: int = -1
	var best_score: int = -1
	for pid in players:
		if players[pid]["score"] > best_score:
			best_score = players[pid]["score"]
			best_id = pid
	return best_id

## Reset all runtime state (call before starting a new match).
func reset() -> void:
	players.clear()
	current_phase = Phase.MENU
	current_level_path = ""
	local_player_count = 1
	is_host = false
	round_result = ""
	stars = 0
