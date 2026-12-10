extends Node
## Two-player, host-authoritative ENet lobby. Never changes scenes.
## Existing host_game(name), join_game(address, name), leave() API is preserved.

signal lobby_changed
signal status_changed(message: String, is_error: bool)
signal join_failed
signal server_lost
signal countdown_cancelled
signal match_ended

enum ConnectionState { DISCONNECTED, CONNECTING, HOSTING, CONNECTED }
const PORT := 7777
const DEFAULT_PORT := PORT
const MAX_PLAYERS := 2
const CONNECT_TIMEOUT := 8.0
const COUNTDOWN_SECONDS := 3

var players: Dictionary = {} # peer_id -> {"name": String, "ready": bool}
var local_name := "Player"
var match_seed := 0
var match_running := false
var countdown_remaining := 0
var state: ConnectionState = ConnectionState.DISCONNECTED
var status_text := "Create a room or join a friend."
var status_is_error := false
var server_address := ""
var server_port := PORT
var _peer: ENetMultiplayerPeer
var _connection_timer: Timer
var _countdown_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_ok)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_connection_timer = Timer.new()
	_connection_timer.one_shot = true
	_connection_timer.wait_time = CONNECT_TIMEOUT
	_connection_timer.timeout.connect(_on_connection_failed)
	add_child(_connection_timer)
	_countdown_timer = Timer.new()
	_countdown_timer.wait_time = 1.0
	_countdown_timer.timeout.connect(_on_countdown_tick)
	add_child(_countdown_timer)


func host_game(player_name: String = "Player", port: int = PORT) -> Error:
	if port < 1024 or port > 65535:
		_set_status("Choose a port between 1024 and 65535.", true)
		return ERR_INVALID_PARAMETER
	leave(false)
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, MAX_PLAYERS - 1)
	if error != OK:
		_set_status("Could not open port %d. Another room may already be using it." % port, true)
		return error
	_peer = peer
	multiplayer.multiplayer_peer = peer
	state = ConnectionState.HOSTING
	local_name = _clean_name(player_name)
	server_port = port
	server_address = get_local_address()
	GameState.is_host = true
	_apply_roster({1: {"name": local_name, "ready": false}})
	_set_status("Room open. Waiting for your friend to join.")
	return OK


func join_game(address: String, player_name: String = "Player", port: int = PORT) -> Error:
	var target := address.strip_edges()
	if target.is_empty() or target.contains("://") or target.contains(" ") or port < 1024 or port > 65535:
		_set_status("Enter a host IP or hostname and a port between 1024 and 65535.", true)
		return ERR_INVALID_PARAMETER
	leave(false)
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(target, port)
	if error != OK:
		_set_status("Could not connect. Check the address and try again.", true)
		return error
	_peer = peer
	local_name = _clean_name(player_name)
	server_address = target
	server_port = port
	state = ConnectionState.CONNECTING
	multiplayer.multiplayer_peer = peer
	_connection_timer.start()
	_set_status("Connecting to %s:%d..." % [target, port])
	return OK


func leave(announce: bool = true) -> void:
	_connection_timer.stop()
	_countdown_timer.stop()
	if is_instance_valid(_peer):
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	state = ConnectionState.DISCONNECTED
	match_running = false
	match_seed = 0
	countdown_remaining = 0
	_apply_roster({})
	GameState.is_host = false
	GameState.current_phase = GameState.Phase.MENU
	if announce:
		_set_status("You left the room. Create or join another one.")


func disconnect_all() -> void:
	leave()


func is_host() -> bool:
	return state == ConnectionState.HOSTING


func has_session() -> bool:
	return state == ConnectionState.HOSTING or state == ConnectionState.CONNECTED


func get_local_address() -> String:
	for address in IP.get_local_addresses():
		if address.is_valid_ip_address() and address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			return address
	return "127.0.0.1"


func set_ready(value: bool) -> void:
	if not has_session() or match_running:
		return
	if is_host():
		_update_ready(1, value)
	else:
		_request_ready.rpc_id(1, value)


func all_players_ready() -> bool:
	if players.size() != MAX_PLAYERS:
		return false
	for player in players.values():
		if not player.get("ready", false):
			return false
	return true


func can_start_match() -> bool:
	return is_host() and all_players_ready() and not match_running and countdown_remaining == 0


func start_match() -> Error:
	if not is_host():
		return ERR_UNAUTHORIZED
	if not can_start_match():
		return ERR_UNAVAILABLE
	_set_countdown.rpc(COUNTDOWN_SECONDS)
	_countdown_timer.start()
	return OK


func end_match() -> void:
	if is_host() and match_running:
		_finish_match.rpc()


func _on_connected_ok() -> void:
	_configure_timeout(1)
	_register_player.rpc_id(1, local_name)


func _on_connection_failed() -> void:
	if state != ConnectionState.CONNECTING:
		return
	leave(false)
	_set_status("Could not join. Check the address, port and Wi-Fi. The room may be full.", true)
	join_failed.emit()


func _on_server_disconnected() -> void:
	if state == ConnectionState.DISCONNECTED:
		return
	leave(false)
	_set_status("The host closed the room. You can reconnect or create a new one.", true)
	server_lost.emit()


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_host() or not players.has(peer_id):
		return
	_cancel_countdown()
	if match_running:
		_finish_match.rpc()
	var roster := players.duplicate(true)
	roster.erase(peer_id)
	for player in roster.values():
		player["ready"] = false
	_sync_players.rpc(roster)
	_set_status("Your friend left. The room is open for another player.")


@rpc("any_peer", "call_remote", "reliable")
func _register_player(player_name: String) -> void:
	if not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not multiplayer.get_peers().has(sender):
		return
	_configure_timeout(sender)
	if match_running or (not players.has(sender) and players.size() >= MAX_PLAYERS):
		_peer.disconnect_peer(sender)
		return
	var roster := players.duplicate(true)
	# Duplicate registration cannot add a second slot or reset readiness.
	if not roster.has(sender):
		roster[sender] = {"name": _clean_name(player_name), "ready": false}
	_sync_players.rpc(roster)
	_set_status("Your friend joined. Both players can now get ready.")


@rpc("authority", "call_local", "reliable")
func _sync_players(server_players: Dictionary) -> void:
	_apply_roster(server_players)
	if state == ConnectionState.CONNECTING and players.has(multiplayer.get_unique_id()):
		state = ConnectionState.CONNECTED
		_connection_timer.stop()
		_set_status("Connected. Get ready when you are ready to play.")


func _apply_roster(roster: Dictionary) -> void:
	var previous := players
	players = roster.duplicate(true)
	for peer_id in previous:
		if not players.has(peer_id):
			GameState.players.erase(peer_id)
			EventBus.peer_left.emit(peer_id)
	for peer_id in players:
		GameState.register_player(peer_id, str(players[peer_id]["name"]))
		if not previous.has(peer_id):
			EventBus.peer_joined.emit(peer_id, str(players[peer_id]["name"]))
	lobby_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_ready(value: bool) -> void:
	if is_host():
		_update_ready(multiplayer.get_remote_sender_id(), value)


func _update_ready(peer_id: int, value: bool) -> void:
	if not players.has(peer_id) or match_running:
		return
	var roster := players.duplicate(true)
	roster[peer_id]["ready"] = value
	_sync_players.rpc(roster)
	if not all_players_ready():
		_cancel_countdown()


@rpc("authority", "call_local", "reliable")
func _set_countdown(seconds: int) -> void:
	var was_counting := countdown_remaining > 0
	countdown_remaining = seconds
	if seconds > 0:
		_set_status("Match starts in %d..." % seconds)
		if not was_counting:
			EventBus.match_countdown_started.emit(seconds)
	else:
		_set_status("Countdown cancelled. Both players need to be ready.")
		if was_counting:
			countdown_cancelled.emit()
	lobby_changed.emit()


func _cancel_countdown() -> void:
	if countdown_remaining > 0:
		_countdown_timer.stop()
		_set_countdown.rpc(0)


func _on_countdown_tick() -> void:
	if not is_host() or not all_players_ready() or match_running:
		_cancel_countdown()
		return
	if countdown_remaining <= 1:
		_countdown_timer.stop()
		_begin_match.rpc(randi_range(1, 2147483647))
	else:
		_set_countdown.rpc(countdown_remaining - 1)


@rpc("authority", "call_local", "reliable")
func _begin_match(seed_value: int) -> void:
	countdown_remaining = 0
	match_seed = seed_value
	match_running = true
	GameState.current_phase = GameState.Phase.LOADING
	_set_status("Match ready. Both players are connected.")
	lobby_changed.emit()
	EventBus.match_started.emit()


@rpc("authority", "call_local", "reliable")
func _finish_match() -> void:
	match_running = false
	match_seed = 0
	GameState.current_phase = GameState.Phase.MENU
	for player in players.values():
		player["ready"] = false
	_set_status("Back in the room. Get ready for another match.")
	match_ended.emit()
	lobby_changed.emit()


func _set_status(message: String, is_error: bool = false) -> void:
	status_text = message
	status_is_error = is_error
	status_changed.emit(message, is_error)
	lobby_changed.emit()


func _clean_name(value: String) -> String:
	var result := ""
	for character in value.strip_edges():
		if character.unicode_at(0) >= 32 and character.unicode_at(0) != 127:
			result += character
	result = result.left(16)
	return result if not result.is_empty() else "Player"


func _configure_timeout(peer_id: int) -> void:
	if is_instance_valid(_peer):
		var remote := _peer.get_peer(peer_id)
		if remote != null:
			remote.set_timeout(8, 1500, 5000)
