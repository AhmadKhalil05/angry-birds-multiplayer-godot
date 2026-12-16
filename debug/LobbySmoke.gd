extends Node
## Real ENet integration test. Run with tools/test_lobby.py, never from release UI.

var role := "host"
var scenario := "session"
var port := 17877
var joined_count := 0
var cancelled := false
var lost := false
var failed_to_join := false
var confirmed_seed := false
var confirmed_rejoin := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--case="):
			scenario = arg.get_slice("=", 1)
		elif arg.begins_with("--port="):
			port = int(arg.get_slice("=", 1))
	EventBus.peer_joined.connect(func(_id: int, _name: String): joined_count += 1)
	NetworkManager.countdown_cancelled.connect(func(): cancelled = true)
	NetworkManager.server_lost.connect(func(): lost = true)
	NetworkManager.join_failed.connect(func(): failed_to_join = true)
	_run.call_deferred()


func _run() -> void:
	if scenario == "compile":
		for path in ["scenes/ui/MainMenu", "scenes/ui/Lobby", "scenes/ui/Settings", "scenes/ui/HUD", "scenes/ui/Pause", "scenes/ui/GameOver", "scenes/game/Game", "debug/LobbyDemo"]:
			var scene := load("res://%s.tscn" % path) as PackedScene
			if not _check(scene != null, "load " + path):
				return
			var instance := scene.instantiate()
			add_child(instance)
			await get_tree().process_frame
			if path == "scenes/ui/Lobby":
				await get_tree().process_frame
				var footer := instance.get_node("Margin/Page/Footer") as Control
				var bottom: float = footer.get_global_rect().end.y
				var height: float = get_viewport().get_visible_rect().size.y
				if not _check(bottom <= height, "lobby footer fits viewport (bottom %.0f, height %.0f)" % [bottom, height]):
					instance.free()
					return
				var join_button := instance.get_node("%JoinBtn") as Control
				if not _check(join_button.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x, "connection actions fit viewport"):
					instance.free()
					return
			instance.free()
		_pass()
	elif scenario == "assets":
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/manifest.json"))
		var media := {}
		for record in manifest["imported_assets"]:
			var path: String = record["path"]
			if path.get_extension() in ["png", "ogg", "ttf", "wav", "tres"]:
				if load(path) == null:
					_check(false, "load asset " + path)
					return
				media[path] = true
		var powers: Array = preload("res://scenes/game/network/DuelDraft.gd").NAMES
		for bird in powers:
			var cue: String = bird.to_lower()
			_check(media.has(AudioManager.SOUNDS.get(cue, "")), "power sound is registered and loads for " + bird)
		_check(media.size() == 475 + powers.size(), "all %d unique media resources load in Godot" % media.size())
		_pass()
	elif scenario == "state":
		await _state_checks()
	elif scenario == "validation":
		await _validation()
	elif scenario == "capacity":
		await _capacity()
	elif role == "host":
		await _host_session()
	else:
		await _client_session()


func _host_session() -> void:
	if not _check(NetworkManager.host_game("  Host  ", port) == OK, "host opens room"):
		return
	_check(NetworkManager.local_name == "Host", "host name trimmed")
	_check(NetworkManager.start_match() == ERR_UNAVAILABLE, "cannot start alone")
	print("ROOM_OPEN")
	if not await _until(func(): return NetworkManager.players.size() == 2, "client joins"):
		return
	_check(joined_count == 2, "one join event per peer")
	_check(GameState.players.size() == 2, "GameState receives roster")
	NetworkManager.set_ready(true)
	if not await _until(NetworkManager.all_players_ready, "both players ready"):
		return
	_check(NetworkManager.start_match() == OK, "host starts countdown")
	if not await _until(func(): return cancelled, "unready cancels countdown"):
		return
	_check(not NetworkManager.match_running, "cancel prevents match start")
	if not await _until(NetworkManager.all_players_ready, "client readies again"):
		return
	_check(NetworkManager.start_match() == OK, "second countdown starts")
	if not await _until(func(): return NetworkManager.match_running and confirmed_seed, "same seed on both peers", 7.0):
		return
	if not await _until(func(): return NetworkManager.players.size() == 1, "guest leaves"):
		return
	_check(not NetworkManager.players[1]["ready"], "remaining player readiness resets")
	_check(not NetworkManager.match_running, "disconnect ends session")
	if not await _until(func(): return confirmed_rejoin and NetworkManager.players.size() == 2, "guest reconnects"):
		return
	_check(joined_count == 3, "duplicate RPCs do not duplicate joins")
	NetworkManager.leave()
	_check(NetworkManager.players.is_empty() and GameState.players.is_empty(), "host cleanup")
	_check(not NetworkManager.is_host(), "offline peer is not a host")
	await get_tree().create_timer(0.5).timeout
	_pass()


func _state_checks() -> void:
	# No sockets: exercise the signal/roster/countdown contract using Godot's offline peer.
	_check(not NetworkManager.is_host(), "offline engine peer is not an active host")
	NetworkManager.state = NetworkManager.ConnectionState.HOSTING
	var roster := {1: {"name": "Host", "ready": false}, 2: {"name": "Guest", "ready": false}}
	NetworkManager._sync_players(roster)
	NetworkManager._sync_players(roster)
	_check(joined_count == 2 and GameState.players.size() == 2, "repeated snapshots do not duplicate roster events")
	_check(NetworkManager.start_match() == ERR_UNAVAILABLE, "unready players block start")
	NetworkManager.set_ready(true)
	_check(not NetworkManager.can_start_match(), "one ready player is insufficient")
	NetworkManager._update_ready(2, true)
	_check(NetworkManager.can_start_match(), "two ready players unlock host start")
	_check(NetworkManager.start_match() == OK, "countdown begins")
	_check(NetworkManager.countdown_remaining == 3, "initial countdown is three seconds")
	NetworkManager._update_ready(2, false)
	_check(cancelled and NetworkManager.countdown_remaining == 0, "unready cancels countdown")
	_check(NetworkManager._countdown_timer.is_stopped(), "cancel stops countdown timer")
	NetworkManager._update_ready(2, true)
	NetworkManager.start_match()
	if not await _until(func(): return NetworkManager.match_running, "countdown produces match event", 4.0):
		return
	_check(NetworkManager.match_seed > 0, "match has a seed")
	NetworkManager.end_match()
	_check(not NetworkManager.match_running and not NetworkManager.all_players_ready(), "reset clears match and readiness")
	NetworkManager._sync_players({1: {"name": "Host", "ready": false}})
	_check(not GameState.players.has(2), "departed peer removed from shared state")
	NetworkManager.leave()
	_check(GameState.players.is_empty() and NetworkManager.players.is_empty(), "leave clears both registries")
	_check(not NetworkManager.is_host(), "leave clears host role")
	_pass()


func _client_session() -> void:
	_check(NetworkManager.join_game("127.0.0.1", "Guest", port) == OK, "client starts connection")
	if not await _until(func(): return NetworkManager.state == NetworkManager.ConnectionState.CONNECTED, "client registered"):
		return
	_check(NetworkManager.players.size() == 2 and GameState.players.size() == 2, "client has complete roster")
	_check(NetworkManager.start_match() == ERR_UNAUTHORIZED, "guest cannot start match")
	NetworkManager._register_player.rpc_id(1, "Guest")
	NetworkManager._register_player.rpc_id(1, "Guest")
	NetworkManager.set_ready(true)
	if not await _until(func(): return NetworkManager.countdown_remaining > 0, "countdown reaches client"):
		return
	NetworkManager.set_ready(false)
	if not await _until(func(): return cancelled and NetworkManager.countdown_remaining == 0, "cancel reaches client"):
		return
	await get_tree().create_timer(0.15).timeout
	NetworkManager.set_ready(true)
	if not await _until(func(): return NetworkManager.match_running, "match event reaches client", 7.0):
		return
	_confirm_seed.rpc_id(1, NetworkManager.match_seed)
	_check(joined_count == 2, "roster updates are idempotent")
	await get_tree().create_timer(0.25).timeout
	NetworkManager.leave()
	_check(GameState.players.is_empty(), "client leaving clears GameState")
	await get_tree().create_timer(0.25).timeout
	NetworkManager.join_game("127.0.0.1", "Guest", port)
	if not await _until(func(): return NetworkManager.state == NetworkManager.ConnectionState.CONNECTED, "client rejoins"):
		return
	_confirm_rejoin.rpc_id(1)
	if not await _until(func(): return lost, "host shutdown reaches client"):
		return
	_check(NetworkManager.players.is_empty() and GameState.players.is_empty(), "host loss clears client state")
	_check(NetworkManager.state == NetworkManager.ConnectionState.DISCONNECTED, "client returns offline")
	_pass()


func _validation() -> void:
	_check(NetworkManager.join_game("", "Guest", port) == ERR_INVALID_PARAMETER, "reject blank address")
	_check(NetworkManager.join_game("https://example.com", "Guest", port) == ERR_INVALID_PARAMETER, "reject URL address")
	_check(NetworkManager.host_game("Host", 80) == ERR_INVALID_PARAMETER, "reject invalid port")
	_check(NetworkManager._clean_name("\n\t") == "Player", "blank name fallback")
	_check(NetworkManager._clean_name("abcdefghijklmnopqrst").length() == 16, "limit name length")
	NetworkManager._connection_timer.wait_time = 0.6
	NetworkManager.join_game("127.0.0.1", "Guest", port)
	if not await _until(func(): return failed_to_join, "timeout reports failure", 2.0):
		return
	_check(NetworkManager.players.is_empty() and not NetworkManager.has_session(), "timeout releases state")
	failed_to_join = false
	NetworkManager.join_game("127.0.0.1", "Guest", port)
	NetworkManager.leave()
	await get_tree().create_timer(0.8).timeout
	_check(not failed_to_join, "cancel stops timeout")
	_pass()


func _capacity() -> void:
	if role == "host":
		_check(NetworkManager.host_game("Host", port) == OK, "capacity host opens room")
		print("ROOM_OPEN")
		if not await _until(func(): return NetworkManager.players.size() == 2, "capacity room full"):
			return
		print("ROOM_FULL")
		await get_tree().create_timer(2.8).timeout
		_check(NetworkManager.players.size() == 2, "third client cannot change roster")
		NetworkManager.leave()
	elif role == "client":
		NetworkManager.join_game("127.0.0.1", "Guest", port)
		if not await _until(func(): return lost, "capacity host closes", 7.0):
			return
	elif role == "collision":
		_check(NetworkManager.host_game("Other host", port) != OK, "port collision is reported")
		_check(not NetworkManager.has_session(), "failed host leaves no session")
	else:
		NetworkManager._connection_timer.wait_time = 0.7
		NetworkManager.join_game("127.0.0.1", "Third player", port)
		if not await _until(func(): return failed_to_join, "third client rejected", 2.0):
			return
		_check(NetworkManager.players.is_empty(), "rejected client has no stale roster")
	_pass()


@rpc("any_peer", "call_remote", "reliable")
func _confirm_seed(value: int) -> void:
	if role == "host":
		confirmed_seed = _check(value == NetworkManager.match_seed and value > 0, "authoritative seed agrees")


@rpc("any_peer", "call_remote", "reliable")
func _confirm_rejoin() -> void:
	confirmed_rejoin = true


func _until(predicate: Callable, label: String, timeout: float = 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000)
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			_check(false, "TIMEOUT: " + label)
			return false
		await get_tree().process_frame
	return _check(true, label)


func _check(condition: bool, label: String) -> bool:
	if not condition:
		push_error("FAIL [%s/%s] %s" % [scenario, role, label])
		get_tree().quit(1)
	else:
		print("CHECK [%s] %s" % [role, label])
	return condition


func _pass() -> void:
	print("PASS %s/%s" % [scenario, role])
	get_tree().quit()
