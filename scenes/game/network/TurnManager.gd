class_name TurnManager
extends Node
## Independent turn rules. No autoloads, networking, input, physics or scene changes.
## The game must authorize its caller and report when a shot has fully settled.

signal state_changed(snapshot: Dictionary)
signal turn_started(player_id: int, token: int)
signal shot_started(player_id: int, token: int)
signal turn_ended(player_id: int, token: int)
signal match_finished(reason: String)

enum Phase { IDLE, AIMING, RESOLVING, FINISHED }

var phase: Phase:
	get: return _phase
var current_player_id: int:
	get: return _players[_current_index] if _current_index >= 0 else -1
var turn_number: int:
	get: return _turn_number
## Tokens never repeat during this node's lifetime, even after reset/restart.
var turn_id: int:
	get: return _turn_id

var _phase: Phase = Phase.IDLE
var _players: Array[int] = []
var _birds: Dictionary = {}
var _current_index := -1
var _turn_number := 0
var _turn_id := 0
var _serial := 0
var _match_number := 0
var _revision := 0
var _finish_reason := ""
var _notifying := false


func start_match(player_ids: Array, birds_per_player: int = 3, starting_player_id: int = -1) -> Error:
	if _notifying:
		return ERR_BUSY
	if _phase == Phase.AIMING or _phase == Phase.RESOLVING:
		return ERR_ALREADY_IN_USE
	if player_ids.is_empty() or birds_per_player <= 0:
		return ERR_INVALID_PARAMETER
	var seen: Dictionary = {}
	for player_id in player_ids:
		if typeof(player_id) != TYPE_INT or player_id <= 0 or seen.has(player_id):
			return ERR_INVALID_PARAMETER
		seen[player_id] = true
	if starting_player_id != -1 and not player_ids.has(starting_player_id):
		return ERR_INVALID_PARAMETER
	_players.assign(player_ids)
	_birds.clear()
	for player_id in _players:
		_birds[player_id] = birds_per_player
	_turn_number = 0
	_match_number += 1
	_finish_reason = ""
	var first := 0 if starting_player_id == -1 else _players.find(starting_player_id)
	_begin_turn(first)
	_notify(-1, 0, true)
	return OK


func can_launch(player_id: int) -> bool:
	return _phase == Phase.AIMING and player_id == current_player_id and get_birds_left(player_id) > 0


func get_birds_left(player_id: int) -> int:
	return int(_birds.get(player_id, 0))


func try_launch(player_id: int, expected_turn_id: int) -> Error:
	if _notifying:
		return ERR_BUSY
	if _phase == Phase.IDLE or _phase == Phase.FINISHED:
		return ERR_UNAVAILABLE
	if expected_turn_id != _turn_id:
		return ERR_INVALID_PARAMETER
	if player_id != current_player_id:
		return ERR_UNAUTHORIZED
	if _phase != Phase.AIMING:
		return ERR_BUSY
	_birds[player_id] = get_birds_left(player_id) - 1
	_phase = Phase.RESOLVING
	_notify(-1, 0, false, true)
	return OK


## Call once the bird AND affected bodies settle, not immediately after launch.
func resolve_shot(player_id: int, expected_turn_id: int, retire_remaining_birds: bool = false) -> Error:
	if _notifying:
		return ERR_BUSY
	if _phase != Phase.RESOLVING:
		return ERR_UNAVAILABLE
	if expected_turn_id != _turn_id:
		return ERR_INVALID_PARAMETER
	if player_id != current_player_id:
		return ERR_UNAUTHORIZED
	var previous_id := current_player_id
	var previous_token := _turn_id
	if retire_remaining_birds:
		_birds[player_id] = 0
	_advance((_current_index + 1) % _players.size())
	_notify(previous_id, previous_token, _phase == Phase.AIMING)
	return OK


## The game decides whether to remove a disconnected/eliminated player.
func remove_player(player_id: int) -> Error:
	if _notifying:
		return ERR_BUSY
	if _phase != Phase.AIMING and _phase != Phase.RESOLVING:
		return ERR_UNAVAILABLE
	var index := _players.find(player_id)
	if index == -1:
		return ERR_DOES_NOT_EXIST
	var was_current := player_id == current_player_id
	var previous_token := _turn_id
	_players.remove_at(index)
	_birds.erase(player_id)
	if _players.is_empty():
		_set_finished("no_players")
	elif was_current:
		_advance(index % _players.size())
	elif index < _current_index:
		_current_index -= 1
	_notify(player_id if was_current else -1, previous_token, was_current and _phase == Phase.AIMING)
	return OK


## End early when the game detects a win/loss; this component does not score.
func finish_match(reason: String = "level_cleared") -> Error:
	if _notifying:
		return ERR_BUSY
	if _phase != Phase.AIMING and _phase != Phase.RESOLVING:
		return ERR_UNAVAILABLE
	if reason.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER
	var previous_id := current_player_id
	var previous_token := _turn_id
	_set_finished(reason.strip_edges())
	_notify(previous_id, previous_token)
	return OK


func reset_match() -> Error:
	if _notifying:
		return ERR_BUSY
	_phase = Phase.IDLE
	_players.clear()
	_birds.clear()
	_current_index = -1
	_turn_number = 0
	_turn_id = 0
	_finish_reason = ""
	_notify()
	return OK


## Returned collections are copies, safe for HUDs and debug tools to read.
func get_snapshot() -> Dictionary:
	return {
		"phase": _phase, "phase_name": Phase.keys()[_phase],
		"current_player_id": current_player_id, "turn_number": _turn_number,
		"turn_id": _turn_id, "match_number": _match_number, "revision": _revision,
		"players": _players.duplicate(), "birds_left": _birds.duplicate(),
		"finish_reason": _finish_reason,
	}


func _begin_turn(index: int) -> void:
	_current_index = index
	_phase = Phase.AIMING
	_turn_number += 1
	_serial += 1
	_turn_id = _serial


func _advance(start_index: int) -> void:
	for offset in range(_players.size()):
		var index := (start_index + offset) % _players.size()
		if get_birds_left(_players[index]) > 0:
			_begin_turn(index)
			return
	_set_finished("birds_exhausted")


func _set_finished(reason: String) -> void:
	_phase = Phase.FINISHED
	_current_index = -1
	_finish_reason = reason


func _notify(ended_id: int = -1, ended_token: int = 0, started: bool = false, shot: bool = false) -> void:
	_revision += 1
	# Keep each notification batch stable; listeners can defer follow-up commands.
	_notifying = true
	state_changed.emit(get_snapshot())
	if ended_id != -1:
		turn_ended.emit(ended_id, ended_token)
	if shot:
		shot_started.emit(current_player_id, _turn_id)
	if started:
		turn_started.emit(current_player_id, _turn_id)
	if _phase == Phase.FINISHED:
		match_finished.emit(_finish_reason)
	_notifying = false
