## GameState.gd
## ============================================================
## Global game-state singleton (Autoload: "GameState")
## Owner: GDScript Developer & Integration Lead
## ============================================================
extends Node

enum Phase {
	MENU,
	LOADING,
	PLAYING,
	PAUSED,
	GAME_OVER,
}

var current_phase: Phase = Phase.MENU

## Indexed by peer id (int). Value is a Dictionary:
##   { "name": String, "score": int, "birds_left": int }
var players: Dictionary = {}

var local_player_count: int = 1
var is_host: bool = false
var is_online: bool = false
var match_id: String = ""
var local_peer_id: int = 1
var current_level_path: String = ""

var round_result := ""
var stars := 0


func begin_single_player(level_path: String = "") -> void:
	reset()
	current_level_path = level_path
	local_player_count = 1
	is_host = false
	is_online = false
	local_peer_id = 1
	register_player(1, "Player")
	current_phase = Phase.PLAYING


func begin_online_session(p_match_id: String, level_path: String, player_ids: Array, birds_per_player: int, host_flag: bool, my_peer_id: int = 1) -> void:
	reset()
	match_id = p_match_id
	current_level_path = level_path
	local_player_count = 1
	is_online = true
	is_host = host_flag
	local_peer_id = my_peer_id
	for pid in player_ids:
		var id := int(pid)
		register_player(id, "Player %d" % id, birds_per_player)
	current_phase = Phase.PLAYING


func register_player(peer_id: int, player_name: String, birds_left: int = 3) -> void:
	if not players.has(peer_id):
		players[peer_id] = {"name": player_name, "score": 0, "birds_left": birds_left}
	else:
		players[peer_id]["name"] = player_name
		players[peer_id]["birds_left"] = birds_left


func add_score(peer_id: int, points: int) -> void:
	if players.has(peer_id):
		players[peer_id]["score"] += points
		EventBus.score_updated.emit(peer_id, players[peer_id]["score"])


## Returns the peer_id of the player with the highest score, or -1 if draw / no players.
func get_winner() -> int:
	var best_id: int = -1
	var best_score: int = -1
	var tie: bool = false
	for pid in players:
		var s := int(players[pid]["score"])
		if s > best_score:
			best_score = s
			best_id = pid
			tie = false
		elif s == best_score and best_id != -1:
			tie = true
	return -1 if tie else best_id


func reset() -> void:
	players.clear()
	current_phase = Phase.MENU
	current_level_path = ""
	local_player_count = 1
	is_host = false
	is_online = false
	match_id = ""
	local_peer_id = 1
	round_result = ""
	stars = 0
