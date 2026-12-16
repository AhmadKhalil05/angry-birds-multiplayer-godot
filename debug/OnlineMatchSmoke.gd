extends Node
## Real two-process acceptance. The Python runner starts peers and kills one
## deliberately in the disconnect cases; no production AI or transport is mocked.

const Series = preload("res://scenes/game/network/RoundSeries.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const Shots = preload("res://debug/CampaignShots.gd")
var role := "host"
var scenario := "match"
var port := 17888
var level_index := 0
var checks := 0
var failures: Array[String] = []
var tree: SceneTree
var game: Node
var _client_ready := false
var _invalid_done := false
var _remote_digest: Dictionary = {}
var _compared_match_id := ""
var _last_acted_turn := -1
var _shots_taken := 0
var _round := 1
var _rejoined := false
var _resume_ready := false
var _rematch_reviewed := false
var _next_cup_vote := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		elif arg.begins_with("--case="): scenario = arg.trim_prefix("--case=")
		elif arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--level="): level_index = int(arg.trim_prefix("--level=")) - 1
	_run.call_deferred()


func _run() -> void:
	tree.current_scene = null
	tree.change_scene_to_file("res://scenes/ui/Lobby.tscn")
	if not await _until(func(): return _scene_is("res://scenes/ui/Lobby.tscn"), "lobby opens"):
		return
	var lobby := tree.current_scene
	lobby.get_node("%PlayerName").text = "Host player" if role == "host" else "Guest player"
	lobby.get_node("%Port").value = port
	if role == "host":
		lobby.get_node("%HostBtn").pressed.emit()
		_check(MatchSession.set_cup_mode(scenario == "cup") == OK, "host chooses the round format")
		_check(NetworkManager.is_host(), "host opens the real room")
		_check(MatchSession.set_level(Series.LEVELS[level_index]) == OK, "host selects an authored level")
		print("ROOM_OPEN")
	else:
		lobby.get_node("%HostAddress").text = "127.0.0.1"
		lobby.get_node("%JoinBtn").pressed.emit()
	if not await _until(func(): return NetworkManager.players.size() == 2 and NetworkManager.has_session(), "both peers register"):
		return
	_check(NetworkManager.players.has(multiplayer.get_unique_id()), "roster contains the actual local peer ID")
	await _capture("lobby")
	lobby.get_node("%ReadyBtn").set_pressed(true)
	if role == "host":
		if not await _until(NetworkManager.all_players_ready, "both players ready"):
			return
		lobby.get_node("%StartBtn").pressed.emit()
	if not await _until(func(): return MatchSession.state == MatchSession.State.PLAYING and _scene_is(MatchSession.GAME), "both worlds load and the start barrier opens"):
		return
	game = tree.current_scene
	_check(GameState.is_online and GameState.is_host == (role == "host"), "online authority matches the real peer role")
	_check(GameState.local_peer_id == multiplayer.get_unique_id(), "local player uses its assigned peer ID")
	_check(GameState.current_level_path == Series.LEVELS[level_index], "both peers load the host's selected level")
	_check(GameState.players[GameState.local_peer_id].name == ("Host player" if role == "host" else "Guest player"), "lobby names survive match initialization")
	_check(not game.get_node("HUD").visible and game.get_node("MultiplayerHUD").visible, "the online HUD replaces the single-player HUD")
	_check(not tree.paused, "the online scene tree is running")
	if role == "client":
		for body in game.level.get_children():
			if body is RigidBody2D:
				_check(body.freeze and body._network_puppet, "client body is a presentation puppet")
		_check(game.turns.phase == TurnManager.Phase.IDLE, "client does not advance an independent TurnManager")
		_client_playing.rpc_id(1)
	else:
		if not await _until(func(): return _client_ready, "guest confirms its loaded world"):
			return
		# Both peers can finish loading before the first arena layout enables input.
		if not await _until(_can_aim, "host can aim the opening bird", 450):
			return
	_check(game.get_node("MultiplayerHUD")._turn_label.text.ends_with("YOUR TURN" if role == "host" else "OPPONENT'S TURN"), "the loading barrier opens onto the correct visible turn")
	await _capture("game")

	if scenario == "cup":
		await _cup_case()
	elif scenario == "draw_rematch":
		await _invalid_requests()
		if not failures.is_empty():
			_finish()
			return
		await _play_round(true)
		if not await _until(func(): return GameState.current_phase == GameState.Phase.GAME_OVER, "draw round finishes"):
			return
		await _verify_result(true)
		var old_id := GameState.match_id
		var old_snapshot := MatchSession.latest_snapshot.duplicate(true)
		if role == "host":
			game.get_node("MultiplayerResults")._rematch_button.pressed.emit()
			await tree.create_timer(0.4).timeout
			_check(GameState.match_id == old_id and MatchSession.state == MatchSession.State.FINISHED, "one rematch vote cannot restart the match")
			var results := game.get_node("MultiplayerResults")
			_check(results._root.visible and results._rematch_button.disabled and results._ready_one.text == "READY", "the host sees its pending rematch vote")
			await _capture("waiting-rematch")
			_allow_rematch.rpc()
		else:
			if not await _until(func(): return MatchSession.rematch_readiness.get(1, false), "host's rematch readiness reaches the guest"):
				return
			if not await _until(func(): return _rematch_reviewed, "host finishes reviewing its waiting state before the guest votes"):
				return
			game.get_node("MultiplayerResults")._rematch_button.pressed.emit()
		if not await _until(func(): return GameState.match_id != old_id and MatchSession.state == MatchSession.State.PLAYING, "both votes start a fresh synchronized match"):
			return
		_check(MatchSession.config.starting_player_id != 1, "rematch alternates the starting player")
		_check(GameState.players[1].score == 0 and GameState.players[multiplayer.get_unique_id()].score == 0, "rematch clears both scores")
		_check(game.remaining_targets() == 2, "rematch rebuilds both independent forts")
		if role == "host":
			MatchSession._reliable_snapshot.rpc(old_snapshot)
		await tree.create_timer(0.15).timeout
		_check(GameState.match_id != old_id and GameState.players[1].score == 0, "delayed packets from the old match cannot overwrite the rematch")
		_round = 2
		_shots_taken = 0
		_last_acted_turn = -1
		_remote_digest.clear()
		await _play_round(false)
		await _verify_result(false)
		await _return_to_room()
	elif scenario in ["host_loss", "guest_loss"]:
		await _disconnect_case()
	elif scenario == "menu":
		await _menu_case()
	elif scenario == "reconnect":
		await _reconnect_case()
	elif scenario == "timeout":
		await _timeout_case()
	else:
		await _play_round(false)
		await _verify_result(false)
	_finish()


func _cup_case() -> void:
	var cup_id: String = MatchSession.series.id
	for round_number in range(1, Series.ROUNDS + 1):
		_round = round_number
		level_index = round_number - 1
		_shots_taken = 0
		_last_acted_turn = -1
		_remote_digest.clear()
		_check(GameState.current_level_path == Series.LEVELS[level_index], "cup advances through the eight authored forts")
		_check(MatchSession.config.starting_player_id == (1 if round_number % 2 == 1 else MatchSession.config.player_ids[1]), "cup alternates the opening player")
		await _play_round(false)
		await _verify_result(false)
		if not failures.is_empty(): return
		_check(MatchSession.series.id == cup_id and MatchSession.series.history.size() == round_number, "both peers retain one immutable result per completed round")
		var standings := MatchSession.Series.standings(MatchSession.series)
		var guest_id: int = MatchSession.config.player_ids[1]
		_check(standings.wins[guest_id] == round_number and standings.wins[1] == 0, "actual fort destruction accumulates round wins")
		_check(standings.totals[guest_id] >= GameState.players[guest_id].score and standings.seconds > 0, "cup tracks cumulative points and actual play time")
		_check(game.get_node("MultiplayerResults")._rematch_button.text == ("New cup" if round_number == Series.ROUNDS else "Next round"), "results present the correct next step")
		await _capture("cup-standings")
		var old_id: String = GameState.match_id
		if role == "host":
			var previous: Dictionary = MatchSession.series.duplicate(true)
			MatchSession.record_round({1: 0, guest_id: GameState.players[guest_id].score})
			_check(MatchSession.series == previous, "duplicate completion cannot award a second win")
			game.get_node("MultiplayerResults")._rematch_button.pressed.emit()
			await tree.create_timer(0.25).timeout
			_check(GameState.match_id == old_id, "one vote cannot advance or reset the cup")
			_allow_cup_vote.rpc(round_number)
		else:
			if not await _until(func(): return _next_cup_vote == round_number, "host confirms its pending cup vote"): return
			game.get_node("MultiplayerResults")._rematch_button.pressed.emit()
		if not await _until(func(): return GameState.match_id != old_id and MatchSession.state == MatchSession.State.PLAYING, "two votes load the next synchronized fort"): return
		_check(GameState.players[1].score == 0 and GameState.players[guest_id].score == 0, "new round resets destruction points without carrying bodies")
	_check(MatchSession.series.id != cup_id and MatchSession.series.round_index == 1 and MatchSession.series.history.is_empty(), "new cup starts a fresh history after eight rounds")
	await _return_to_room()


@rpc("authority", "call_remote", "reliable")
func _allow_cup_vote(round_number: int) -> void:
	_next_cup_vote = round_number


func _timeout_case() -> void:
	var token: int = MatchSession.latest_snapshot.turn_id
	if role == "host":
		# Normal host ticks must expire this short positive deadline over real ENet.
		MatchSession.turn_clock.remaining = 0.12
	if not await _until(func(): return MatchSession.latest_snapshot.get("turn_expired", false), "host deadline reaches both peers"):
		return
	_check(MatchSession.latest_snapshot.phase == "RESOLVING" and int(MatchSession.latest_snapshot.time_left_ms) == 0, "an expired turn consumes one stationary shot")
	_check(not game.sling.enabled, "the expired player cannot continue a held aim")
	if not await _until(func(): return MatchSession.latest_snapshot.turn_id != token and MatchSession.latest_snapshot.phase == "AIMING", "expired shot settles into the other player's turn"):
		return
	var snapshot := MatchSession.latest_snapshot
	var guest_id: int = MatchSession.config.player_ids[1]
	_check(snapshot.current_player_id == guest_id and snapshot.players[1].birds_left == MatchSession.config.birds_per_player - 1 and snapshot.players[guest_id].birds_left == MatchSession.config.birds_per_player, "timeout spends only the idle player's bird")
	_check(int(snapshot.time_left_ms) > 58000 and GameState.players[1].score == 0, "the opponent gets a fresh deadline and timeout awards no points")
	if role == "client":
		if not await _until(func(): return game.sling.enabled, "guest can aim after timeout"):
			return
		var board: Dictionary = game.get_ai_snapshot()
		_check(board.player_id == guest_id and board.side == "right" and board.birds_left == MatchSession.config.birds_per_player, "Coach uses the guest arena and replicated inventory")
		_check(game._coach_birds_left(guest_id) == MatchSession.config.birds_per_player, "Idle hints use the guest inventory")
		game._idle_timer_node.start(0.8)
		await tree.create_timer(0.2).timeout
		_check(game._idle_timer_node.time_left < 0.75 and game._idle_timer_node.time_left > 0.0, "Guest updates do not postpone the idle hint")
		MatchSession.return_to_lobby()
	if not await _until(func(): return _scene_is(MatchSession.LOBBY), "a timed round can still return to its preserved room"):
		return
	await tree.create_timer(0.3).timeout


func _can_aim() -> bool:
	return (game.sling.enabled and is_instance_valid(game.active_bird)
		and game.sling.current_bird == game.active_bird
		and game.active_bird.player_id == GameState.local_peer_id)


func _host_has_preview() -> bool:
	var state := MatchSession.latest_snapshot
	if state.get("turn_id") != _last_acted_turn: return false
	for body in state.get("bodies", []):
		if body.id == "active_bird": return body.get("slot", -1) == game._slot
	return false


func _play_round(misses: bool) -> void:
	for _frame in range(18000):
		await tree.process_frame
		if GameState.current_phase == GameState.Phase.GAME_OVER:
			return
		var snapshot := MatchSession.latest_snapshot
		if snapshot.is_empty() or snapshot.phase != "AIMING" or snapshot.current_player_id != GameState.local_peer_id:
			continue
		if int(snapshot.turn_id) == _last_acted_turn or not _can_aim():
			continue
		_last_acted_turn = int(snapshot.turn_id)
		var pull := Vector2(90, 0)
		if not misses and role == "client":
			if _shots_taken == 0:
				game.choose_bird(game._hand.find(Draft.NOVA))
				_check(game.active_bird.power_id == Draft.NOVA, "guest selects Nova before sending its shot")
				if not await _until(_host_has_preview, "host confirms the selected card before launch", 450): return
				_check(game.get_node("MultiplayerHUD")._portraits[1].kind == Draft.NOVA, "guest portrait matches the confirmed preview")
			var recipe: Array = Shots.PULLS[level_index]
			pull = recipe[mini(_shots_taken, recipe.size() - 1)]
		_shots_taken += 1
		game.sling.aim_at(pull)
		if not misses and role == "client" and _shots_taken == 1:
			game.sling.is_dragging = true
			game.sling.queue_redraw()
			await _capture("aim")
		_check(game.sling.release(), "local slingshot submits one legal shot over the match transport")
		print("REAL_SHOT:", role, ":", _round, ":", _last_acted_turn)
	_check(false, "match finishes before its frame deadline")


func _invalid_requests() -> void:
	var snapshot := MatchSession.latest_snapshot
	if role == "client":
		var requests := [
			{"match_id": GameState.match_id, "turn_id": snapshot.turn_id, "pull": Vector2(-90, 34), "player_id": 1},
			{"match_id": "stale", "turn_id": snapshot.turn_id, "pull": Vector2(-90, 34)},
			{"match_id": GameState.match_id, "turn_id": -1, "pull": Vector2(-90, 34)},
			{"match_id": GameState.match_id, "turn_id": snapshot.turn_id, "pull": Vector2(-200, 30)},
			{"match_id": GameState.match_id, "turn_id": snapshot.turn_id, "pull": Vector2(NAN, 1)},
			{"match_id": GameState.match_id, "turn_id": snapshot.turn_id, "pull": Vector2(INF, 1)},
			{"match_id": GameState.match_id, "turn_id": "bad", "pull": "invalid"},
		]
		for request in requests:
			MatchSession._request_shot.rpc_id(1, request)
		_invalid_complete.rpc_id(1)
	else:
		if not await _until(func(): return _invalid_done and MatchSession.rejected_shots >= 7, "host rejects forged, stale, oversized and nonfinite network requests"):
			return
		_check(game.turns.turn_id == snapshot.turn_id and game.turns.get_birds_left(1) == MatchSession.config.birds_per_player, "rejected requests cannot change turn or ammunition")
		_check(GameState.players[1].score == 0, "rejected requests cannot award score")
	await tree.create_timer(0.15).timeout


func _verify_result(draw: bool) -> void:
	if not await _until(func(): return MatchSession.state == MatchSession.State.FINISHED, "authoritative results reach this peer"):
		return
	await tree.create_timer(0.15).timeout
	_check(not tree.paused, "online results do not pause the network tree")
	_check(not game.get_node("GameOverScreen").visible, "single-player results stay hidden online")
	var results: Node = game.get_node("MultiplayerResults")
	_check(results._result_visible, "multiplayer results are visible")
	if draw:
		_check(GameState.round_result == "draw" and results._title.text == "DRAW", "equal zero scores produce a draw on both peers")
	else:
		var guest_id := int(MatchSession.config.player_ids[1])
		_check(GameState.players[guest_id].score > 0 and GameState.players[1].score == 0, "real guest impacts award only the guest's destruction points")
		var final_cup := scenario == "cup" and _round == Series.ROUNDS
		_check(results._title.text == (("CUP CHAMPION" if role == "client" else "CUP DEFEAT") if final_cup else ("VICTORY!" if role == "client" else "DEFEAT")), "both peers agree on the winner")
		_check(game.get_player_arena(1).get_remaining_targets() > 0, "guest's shots never destroy the host's separate fort")
		_check(int(GameState.players[1].fortress) == 100 and int(GameState.players[guest_id].fortress) < 100, "both peers present independent authoritative fortress bars")
	await _capture("draw" if draw else ("victory" if role == "client" else "defeat"))
	# Screenshot encoding can finish at different times. Never let the guest
	# clear both worlds through Return to lobby while the host is comparing them.
	var match_id := GameState.match_id
	var local := _digest()
	if role == "client":
		_report_digest.rpc_id(1, match_id, local)
		if not await _until(func(): return _compared_match_id == match_id, "host compared this round before either peer leaves"):
			return
	else:
		if not await _until(func(): return not _remote_digest.is_empty(), "guest reports its actual presented world"):
			return
		_check(local.players == _remote_digest.players, "authoritative player stats agree in %s round %d" % [scenario, _round])
		_check(local.pigs == _remote_digest.pigs, "world target counts agree in %s round %d" % [scenario, _round])
		_check(local.bodies.keys() == _remote_digest.bodies.keys(), "both worlds contain the same surviving objects")
		for id in local.bodies:
			if _remote_digest.bodies.has(id):
				_check(local.bodies[id].position.distance_to(_remote_digest.bodies[id].position) < 0.5, "settled body poses agree: " + str(id))
				_check(is_equal_approx(float(local.bodies[id].health), float(_remote_digest.bodies[id].health)), "surviving body health agrees: " + str(id))
		_digest_compared.rpc(match_id)
	await tree.create_timer(0.2).timeout


func _return_to_room() -> void:
	if role == "client":
		game.get_node("MultiplayerResults")._lobby_button.pressed.emit()
	if not await _until(func(): return _scene_is(MatchSession.LOBBY), "one return request brings both peers back to the lobby"):
		return
	_check(NetworkManager.has_session() and NetworkManager.players.size() == 2, "returning to lobby preserves both connections")
	_check(not NetworkManager.match_running and not NetworkManager.all_players_ready(), "returning resets match and readiness")
	_check(not GameState.is_online and not tree.paused, "returning clears online gameplay state")
	var lobby := tree.current_scene
	_check(lobby.get_node("%PlayerName").text == NetworkManager.local_name, "returned room displays the actual connected player name")
	_check(int(lobby.get_node("%Port").value) == NetworkManager.server_port and lobby.get_node("%HostAddress").text == NetworkManager.server_address, "returned room displays the actual connection address and port")
	await _capture("returned-lobby")
	await tree.create_timer(0.3).timeout


func _disconnect_case() -> void:
	if role == "host":
		game.sling.aim_at(Vector2(-96, 42))
		_check(game.sling.release(), "host launches before disconnect")
	if not await _until(func(): return MatchSession.latest_snapshot.get("phase") == "RESOLVING", "a real shot is in flight"):
		return
	print("IN_FLIGHT")
	var survives := role == ("client" if scenario == "host_loss" else "host")
	if not survives:
		await tree.create_timer(30).timeout
		return
	if not await _until(func(): return MatchSession.state == MatchSession.State.CLOSED, "survivor handles the abruptly terminated peer", 12000):
		return
	_check(GameState.current_phase == GameState.Phase.GAME_OVER and not game.sling.enabled, "disconnect freezes the match and blocks further shots")
	_check(MatchSession.last_error == ("host_disconnected" if scenario == "host_loss" else "opponent_disconnected"), "disconnect reason identifies the departed peer")
	_check(game.get_node("ConnectionStatus")._root.visible, "disconnect feedback is visible")
	_check(not game.get_node("MultiplayerResults")._root.visible, "disconnect recovery replaces any finished-match popup")
	await _capture("disconnected")
	game.get_node("ConnectionStatus")._lobby_button.pressed.emit()
	if not await _until(func(): return _scene_is(MatchSession.LOBBY), "survivor can return to the lobby"):
		return
	_check(not GameState.is_online and not tree.paused, "disconnect recovery clears gameplay state")


func _menu_case() -> void:
	if role == "host":
		game.sling.aim_at(Vector2(-96, 42))
		_check(game.sling.release(), "host starts a shot while guest tests overlays")
	if not await _until(func(): return MatchSession.latest_snapshot.get("phase") == "RESOLVING", "shot reaches the guest"):
		return
	if role == "client":
		game.get_node("MultiplayerHUD").menu_requested.emit()
		_check(game.get_node("PauseMenu").visible and not tree.paused, "online menu is local and leaves simulation running")
		await _capture("menu")
		EventBus.pause_toggled.emit(false)
		EventBus.ai_chat_toggled.emit(true)
		_check(not tree.paused and not game.sling.enabled, "Coach blocks local aiming without stopping the match")
		await _capture("coach")
		await tree.create_timer(0.2).timeout
		EventBus.ai_chat_toggled.emit(false)
		var current := MatchSession.latest_snapshot
		var may_aim: bool = current.phase == "AIMING" and current.current_player_id == GameState.local_peer_id
		_check(game.sling.enabled == may_aim, "closing Coach respects the latest authoritative turn")
		MatchSession.return_to_lobby()
	if not await _until(func(): return _scene_is(MatchSession.LOBBY), "return to room during flight reaches both peers"):
		return
	_check(NetworkManager.has_session() and not NetworkManager.match_running, "leaving an active round preserves a usable room")
	await tree.create_timer(0.2).timeout


func _digest() -> Dictionary:
	var bodies := {}
	for id in game._body_registry:
		var body = game._body_registry[id]
		if is_instance_valid(body) and body.alive:
			bodies[id] = {"position": body.global_position, "health": body.health}
	return {"players": GameState.players.duplicate(true), "pigs": game.remaining_targets(), "bodies": bodies}


func _reconnect_case() -> void:
	var old_match := GameState.match_id
	if role == "host":
		game.sling.aim_at(Vector2(-96, 42))
		_check(game.sling.release(), "host starts the interrupted round")
	if not await _until(func(): return MatchSession.latest_snapshot.get("phase") == "RESOLVING", "old match is in flight"):
		return
	if role == "client":
		game._on_scene_change_requested("res://scenes/ui/MainMenu.tscn")
		if not await _until(func(): return _scene_is("res://scenes/ui/MainMenu.tscn"), "guest leaves through the real scene router"):
			return
		tree.change_scene_to_file(MatchSession.LOBBY)
		if not await _until(func(): return _scene_is(MatchSession.LOBBY), "guest opens a fresh lobby"):
			return
		var lobby := tree.current_scene
		lobby.get_node("%PlayerName").text = "Guest player"
		lobby.get_node("%Port").value = port
		lobby.get_node("%HostAddress").text = "127.0.0.1"
		lobby.get_node("%JoinBtn").pressed.emit()
		if not await _until(func(): return NetworkManager.state == NetworkManager.ConnectionState.CONNECTED, "guest reconnects to the surviving room"):
			return
		_guest_rejoined.rpc_id(1)
		if not await _until(func(): return _resume_ready and _scene_is(MatchSession.LOBBY), "host returns from disconnect feedback"):
			return
	else:
		if not await _until(func(): return MatchSession.state == MatchSession.State.CLOSED and _rejoined, "host observes disconnect and the newly registered guest"):
			return
		_check(game.get_node("ConnectionStatus")._root.visible, "a new join cannot hide recovery UI in a closed match")
		game.get_node("ConnectionStatus")._lobby_button.pressed.emit()
		if not await _until(func(): return _scene_is(MatchSession.LOBBY), "host returns to its preserved room"):
			return
		_resume_reconnected.rpc()
	tree.current_scene.get_node("%ReadyBtn").set_pressed(true)
	if role == "host":
		if not await _until(NetworkManager.all_players_ready, "reconnected players get ready"):
			return
		tree.current_scene.get_node("%StartBtn").pressed.emit()
	if not await _until(func(): return MatchSession.state == MatchSession.State.PLAYING and GameState.match_id != old_match, "reconnected peers enter a fresh match"):
		return
	game = tree.current_scene
	_check(GameState.local_peer_id == multiplayer.get_unique_id(), "fresh match uses the new connection's peer identity")
	_last_acted_turn = -1
	_shots_taken = 0
	_remote_digest.clear()
	await _play_round(true)
	await _verify_result(true)
	await _return_to_room()


@rpc("any_peer", "call_remote", "reliable")
func _guest_rejoined() -> void:
	_rejoined = true


@rpc("authority", "call_local", "reliable")
func _resume_reconnected() -> void:
	_resume_ready = true


@rpc("authority", "call_local", "reliable")
func _allow_rematch() -> void:
	_rematch_reviewed = true


func _capture(point: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _frame in range(35): await tree.process_frame
	await RenderingServer.frame_post_draw
	var directory := "res://.godot/previews-online"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var name := "%s-%d-%s-round%d-%s.png" % [scenario, level_index + 1, role, _round, point]
	_check(tree.root.get_texture().get_image().save_png(directory.path_join(name)) == OK, "rendered " + point)


@rpc("any_peer", "call_remote", "reliable")
func _client_playing() -> void:
	_client_ready = true


@rpc("any_peer", "call_remote", "reliable")
func _invalid_complete() -> void:
	_invalid_done = true


@rpc("any_peer", "call_remote", "reliable")
func _report_digest(match_id: String, digest: Dictionary) -> void:
	if role == "host" and match_id == GameState.match_id and multiplayer.get_remote_sender_id() == MatchSession.config.player_ids[1]:
		_remote_digest = digest.duplicate(true)


@rpc("authority", "call_remote", "reliable")
func _digest_compared(match_id: String) -> void:
	_compared_match_id = match_id


func _scene_is(path: String) -> bool:
	return is_instance_valid(tree.current_scene) and tree.current_scene.scene_file_path == path


func _until(predicate: Callable, label: String, frames: int = 10000) -> bool:
	for _frame in range(frames):
		await tree.process_frame
		if predicate.call():
			_check(true, label)
			return true
	_check(false, "timeout: " + label)
	_finish()
	return false


func _check(condition: bool, label: String) -> void:
	checks += 1
	print("CHECK [online/%s] %s" % [role, label])
	if not condition:
		failures.append(label)
		push_error("FAIL [online/%s] %s" % [role, label])


func _finish() -> void:
	print("ONLINE_TEST_RESULT:" + JSON.stringify({"case": scenario, "level": level_index + 1, "role": role, "checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)
