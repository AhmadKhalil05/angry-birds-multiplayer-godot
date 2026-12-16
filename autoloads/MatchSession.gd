extends Node
## Persistent transport endpoint; its RPC path survives lobby/game scene changes.

signal state_changed
signal series_changed
signal selection_changed
signal rematch_changed(readiness: Dictionary)
signal shot_rejected(error: int)
signal session_closed(reason: String)

const Protocol = preload("res://scenes/game/network/MatchProtocol.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const Clock = preload("res://scenes/game/network/TurnClock.gd")
const GAME := "res://scenes/game/Game.tscn"
const LOBBY := "res://scenes/ui/Lobby.tscn"
const SNAPSHOT_INTERVAL := 0.05
const LOAD_TIMEOUT := 15.0

enum State { IDLE, LOADING, PLAYING, FINISHED, CLOSED }
var state: State = State.IDLE
var cup_mode := true
var series: Dictionary = {}
var _round_started_us := 0
var selected_level: String = Series.LEVELS[0]
var config: Dictionary = {}
var latest_snapshot: Dictionary = {}
var rematch_readiness: Dictionary = {}
var pending_shot := false
var accepted_shots := 0
var rejected_shots := 0
var last_error := ""
var _game: Node
var _loaded: Dictionary = {}
var _seen_matches: Array[String] = []
var _elapsed := 0.0
var _loading_time := 0.0
var _last_lifecycle: Array = []
var _closing := false
var _pending_turn := -1
var _match_serial := 0
var turn_clock := Clock.new()
var _clock_tick_us := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_clock_tick_us = Time.get_ticks_usec()
	NetworkManager.server_lost.connect(func(): _abort("host_disconnected"))
	NetworkManager.match_ended.connect(_on_room_match_ended)
	NetworkManager.lobby_changed.connect(_on_lobby_changed)
	EventBus.peer_left.connect(_on_peer_left)
	EventBus.online_session_exited.connect(_on_game_exit)


func is_active() -> bool:
	return state in [State.LOADING, State.PLAYING, State.FINISHED]


func set_cup_mode(enabled: bool) -> Error:
	if not NetworkManager.is_host() or NetworkManager.match_running: return ERR_UNAUTHORIZED
	_sync_format.rpc(enabled)
	return OK


@rpc("authority", "call_local", "reliable")
func _sync_format(enabled: bool) -> void:
	cup_mode = enabled
	selection_changed.emit()


func record_round(scores: Dictionary) -> void:
	if not NetworkManager.is_host() or series.is_empty(): return
	series = Series.record(series, config.match_id, scores, int((Time.get_ticks_usec() - _round_started_us) / 1000000))
	series_changed.emit()


func set_level(path: String) -> Error:
	if not NetworkManager.is_host() or NetworkManager.match_running:
		return ERR_UNAUTHORIZED
	if not Series.LEVELS.has(path):
		return ERR_INVALID_PARAMETER
	_sync_level.rpc(path)
	return OK


@rpc("authority", "call_local", "reliable")
func _sync_level(path: String) -> void:
	if Series.LEVELS.has(path):
		selected_level = path
		selection_changed.emit()


func begin_from_lobby() -> Error:
	if not NetworkManager.is_host() or not NetworkManager.match_running or NetworkManager.players.size() != 2:
		return ERR_UNAVAILABLE
	if is_active():
		return ERR_ALREADY_IN_USE
	var ids: Array = NetworkManager.players.keys()
	ids.sort()
	series = Series.create("cup-%d" % Time.get_ticks_usec(), ids) if cup_mode else {}
	_start_new_match(1)
	return OK


func _start_new_match(starter: int) -> void:
	var ids: Array = NetworkManager.players.keys()
	ids.sort()
	var round_level: String = Series.LEVELS[int(series.round_index) - 1] if not series.is_empty() else selected_level
	var layout := (load(round_level) as PackedScene).instantiate()
	_match_serial += 1
	var round_seed := NetworkManager.match_seed + _match_serial
	var budget := Draft.budget(int(layout.birds), round_seed)
	layout.free()
	var names := {}
	for id in ids:
		names[id] = str(NetworkManager.players[id].name)
	var next_config := {
		"match_id": "%d-%d-%d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec(), _match_serial],
		"level_path": round_level, "player_ids": ids,
		"starting_player_id": starter, "birds_per_player": budget,
		"seed": round_seed, "player_names": names,
	}
	if not series.is_empty(): next_config["series"] = series.duplicate(true)
	_receive_config.rpc(next_config)


@rpc("authority", "call_local", "reliable")
func _receive_config(incoming: Dictionary) -> void:
	if not NetworkManager.has_session() or not NetworkManager.match_running:
		return
	if not Protocol.valid_config(incoming, NetworkManager.players.keys()) or _seen_matches.has(str(incoming.get("match_id", ""))):
		return
	_seen_matches.append(incoming.match_id)
	if _seen_matches.size() > 16:
		_seen_matches.pop_front()
	config = incoming.duplicate(true)
	series = incoming.get("series", {}).duplicate(true)
	series_changed.emit()
	latest_snapshot.clear()
	_loaded.clear()
	rematch_readiness.clear()
	_last_lifecycle.clear()
	pending_shot = false
	_pending_turn = -1
	_loading_time = 0.0
	_elapsed = 0.0
	turn_clock.reset()
	last_error = ""
	state = State.LOADING
	GameState.is_online = true
	GameState.is_host = NetworkManager.is_host()
	GameState.local_peer_id = multiplayer.get_unique_id()
	state_changed.emit()
	if is_instance_valid(_game) and _game == get_tree().current_scene:
		attach_game.call_deferred(_game)
	else:
		_game = null
		get_tree().paused = false
		get_tree().change_scene_to_file.call_deferred(GAME)


func attach_game(game: Node) -> void:
	if state != State.LOADING:
		return
	_game = game
	if _game.begin_online_match(config) != OK:
		_abort("level_load_failed")
		return
	_game.refresh_online_controls()
	if NetworkManager.is_host():
		_mark_loaded(1, config.match_id)
	else:
		_world_ready.rpc_id(1, config.match_id)


@rpc("any_peer", "call_remote", "reliable")
func _world_ready(match_id: String) -> void:
	if NetworkManager.is_host():
		_mark_loaded(multiplayer.get_remote_sender_id(), match_id)


func _mark_loaded(sender: int, match_id: String) -> void:
	if state != State.LOADING or config.match_id != match_id or not config.player_ids.has(sender):
		return
	_loaded[sender] = true
	if _loaded.size() == 2:
		state = State.PLAYING
		_round_started_us = Time.get_ticks_usec()
		_game.refresh_online_controls()
		state_changed.emit()
		_publish_snapshot(true)


func preview_card(token: int, slot: int) -> void:
	if state == State.PLAYING and not pending_shot and NetworkManager.has_session() and not NetworkManager.is_host():
		_preview_card.rpc_id(1, GameState.match_id, token, slot)


@rpc("any_peer", "call_remote", "reliable")
func _preview_card(match_id: String, token: int, slot: int) -> void:
	if state != State.PLAYING or not NetworkManager.is_host() or not is_instance_valid(_game): return
	var sender := multiplayer.get_remote_sender_id()
	if NetworkManager.players.has(sender):
		_game.preview_online_card(sender, match_id, token, slot)


func submit_shot(request: Dictionary) -> Error:
	if state != State.PLAYING or not is_instance_valid(_game):
		return ERR_UNAVAILABLE
	if not Protocol.valid_shot(request) or request.match_id != config.match_id:
		return ERR_INVALID_PARAMETER
	if NetworkManager.is_host():
		return _accept_shot(1, request)
	if pending_shot:
		return ERR_BUSY
	if latest_snapshot.get("phase") != "AIMING" or latest_snapshot.get("current_player_id") != multiplayer.get_unique_id():
		return ERR_UNAUTHORIZED
	pending_shot = true
	_pending_turn = request.turn_id
	_request_shot.rpc_id(1, request)
	return OK


@rpc("any_peer", "call_remote", "reliable")
func _request_shot(request: Dictionary) -> void:
	if not NetworkManager.is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not NetworkManager.players.has(sender):
		return
	var error := _accept_shot(sender, request)
	_shot_reply.rpc_id(sender, str(request.get("match_id", "")), int(request.get("turn_id", -1)) if request.get("turn_id", -1) is int else -1, error)


func _accept_shot(sender: int, request: Dictionary) -> Error:
	var error: Error = ERR_UNAVAILABLE
	if state == State.PLAYING and is_instance_valid(_game) and NetworkManager.players.has(sender):
		if Protocol.valid_shot(request):
			error = _game.accept_online_shot(sender, request)
		else:
			error = ERR_INVALID_PARAMETER
	if error == OK:
		accepted_shots += 1
		_publish_snapshot.call_deferred(true)
	else:
		rejected_shots += 1
	return error


@rpc("authority", "call_remote", "reliable")
func _shot_reply(match_id: String, turn_id: int, error: int) -> void:
	if config.get("match_id") != match_id or turn_id != _pending_turn:
		return
	if error != OK:
		pending_shot = false
		_pending_turn = -1
		shot_rejected.emit(error)
		if is_instance_valid(_game):
			_game.refresh_online_controls()


func _physics_process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var clock_delta := maxf(0.0, (now - _clock_tick_us) / 1000000.0)
	_clock_tick_us = now
	if state == State.LOADING:
		_loading_time += delta
		if _loading_time > LOAD_TIMEOUT:
			_abort("level_load_timeout")
		return
	if state != State.PLAYING or not NetworkManager.is_host() or not is_instance_valid(_game):
		return
	if turn_clock.advance(clock_delta, _game.turns.turn_id, _game.turns.phase == TurnManager.Phase.AIMING):
		_game.expire_online_turn(_game.turns.turn_id)
	_elapsed += delta
	if _elapsed >= SNAPSHOT_INTERVAL:
		_elapsed = 0.0
		_publish_snapshot()


func _publish_snapshot(force_reliable: bool = false) -> void:
	if not is_instance_valid(_game) or state not in [State.PLAYING, State.FINISHED]:
		return
	var snapshot: Dictionary = _game.capture_online_snapshot()
	if not series.is_empty(): snapshot["series"] = series.duplicate(true)
	latest_snapshot = snapshot.duplicate(true)
	var lifecycle: Array = [snapshot.phase, snapshot.turn_id, snapshot.current_player_id, snapshot.players, snapshot.get("effect", {}).get("turn", -1)]
	for body in snapshot.bodies:
		lifecycle.append([body.id, body.alive, body.health])
	var reliable := force_reliable or lifecycle != _last_lifecycle
	_last_lifecycle = lifecycle.duplicate(true)
	if snapshot.phase == "FINISHED":
		state = State.FINISHED
		state_changed.emit()
	if reliable:
		_reliable_snapshot.rpc(snapshot)
	else:
		_motion_snapshot.rpc(snapshot)


@rpc("authority", "call_remote", "reliable")
func _reliable_snapshot(snapshot: Dictionary) -> void:
	_receive_snapshot(snapshot)


@rpc("authority", "call_remote", "unreliable_ordered")
func _motion_snapshot(snapshot: Dictionary) -> void:
	_receive_snapshot(snapshot)


func _receive_snapshot(snapshot: Dictionary) -> void:
	if NetworkManager.is_host() or not is_active() or not is_instance_valid(_game):
		return
	if not Protocol.valid_snapshot(snapshot, config):
		return
	if _game.apply_online_snapshot(snapshot) != OK:
		return
	latest_snapshot = snapshot.duplicate(true)
	var next_series: Dictionary = snapshot.get("series", {})
	if next_series != series:
		series = next_series.duplicate(true)
		series_changed.emit()
	if pending_shot and (snapshot.turn_id != _pending_turn or snapshot.phase != "AIMING"):
		pending_shot = false
		_pending_turn = -1
	var previous_state := state
	state = State.FINISHED if snapshot.phase == "FINISHED" else State.PLAYING
	_game.refresh_online_controls()
	if state != previous_state:
		state_changed.emit()


func request_rematch() -> Error:
	if state != State.FINISHED:
		return ERR_UNAVAILABLE
	if NetworkManager.is_host():
		_set_rematch_ready(1, config.match_id)
	else:
		_request_rematch.rpc_id(1, config.match_id)
	return OK


@rpc("any_peer", "call_remote", "reliable")
func _request_rematch(match_id: String) -> void:
	if NetworkManager.is_host():
		_set_rematch_ready(multiplayer.get_remote_sender_id(), match_id)


func _set_rematch_ready(sender: int, match_id: String) -> void:
	if state != State.FINISHED or config.match_id != match_id or not config.player_ids.has(sender):
		return
	rematch_readiness[sender] = true
	_sync_rematch.rpc(match_id, rematch_readiness)
	if rematch_readiness.size() == 2:
		var ids: Array = config.player_ids
		if not series.is_empty():
			if series.history.size() == Series.ROUNDS:
				series = Series.create("cup-%d" % Time.get_ticks_usec(), ids)
			else:
				series.round_index += 1
		_start_new_match(int(ids[1]) if config.starting_player_id == ids[0] else int(ids[0]))


@rpc("authority", "call_local", "reliable")
func _sync_rematch(match_id: String, readiness: Dictionary) -> void:
	if config.get("match_id") == match_id:
		rematch_readiness = readiness.duplicate(true)
		rematch_changed.emit(rematch_readiness.duplicate(true))


func return_to_lobby() -> void:
	if not NetworkManager.has_session():
		_go_to_lobby()
	elif NetworkManager.is_host():
		_return_to_lobby.rpc()
	else:
		_request_lobby.rpc_id(1, str(config.get("match_id", "")))


@rpc("any_peer", "call_remote", "reliable")
func _request_lobby(match_id: String) -> void:
	if NetworkManager.is_host() and NetworkManager.players.has(multiplayer.get_remote_sender_id()) and config.get("match_id") == match_id:
		_return_to_lobby.rpc()


@rpc("authority", "call_local", "reliable")
func _return_to_lobby() -> void:
	_closing = true
	state = State.IDLE
	_game = null
	pending_shot = false
	series.clear()
	series_changed.emit()
	config.clear()
	latest_snapshot.clear()
	rematch_readiness.clear()
	if NetworkManager.is_host():
		NetworkManager.end_match()
	_go_to_lobby()
	_closing = false


func _go_to_lobby() -> void:
	AIManager.cancel_pending()
	AIManager.clear_history()
	state = State.IDLE
	_game = null
	pending_shot = false
	series.clear()
	series_changed.emit()
	config.clear()
	latest_snapshot.clear()
	rematch_readiness.clear()
	get_tree().paused = false
	GameState.reset()
	get_tree().change_scene_to_file.call_deferred(LOBBY)


func _abort(reason: String) -> void:
	if not is_active() or _closing:
		return
	state = State.CLOSED
	last_error = reason
	pending_shot = false
	if is_instance_valid(_game):
		_game.stop_online_match()
	state_changed.emit()
	session_closed.emit(reason)
	EventBus.online_session_exited.emit(reason)


func _on_room_match_ended() -> void:
	if not _closing:
		_abort("opponent_disconnected")


func _on_peer_left(_peer_id: int) -> void:
	if NetworkManager.is_host():
		_abort("opponent_disconnected")


func _on_game_exit(reason: String) -> void:
	if reason == "user_exit":
		state = State.IDLE
		_game = null
		pending_shot = false
		NetworkManager.leave(false)


func _on_lobby_changed() -> void:
	if NetworkManager.is_host() and not NetworkManager.match_running and not _closing:
		_sync_level.rpc(selected_level)
		_sync_format.rpc(cup_mode)
