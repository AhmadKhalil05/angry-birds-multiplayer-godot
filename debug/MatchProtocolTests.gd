extends Node

const Protocol = preload("res://scenes/game/network/MatchProtocol.gd")
const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const Clock = preload("res://scenes/game/network/TurnClock.gd")
var checks := 0
var failures: Array[String] = []
var tree: SceneTree
var game: Node
var _client_destructions := 0
var config := {"match_id": "protocol-round", "level_path": Campaign.LEVELS[0], "player_ids": [1, 77], "starting_player_id": 1, "birds_per_player": 3, "seed": 2043, "player_names": {1: "Host", 77: "Guest"}}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	_test_clock()
	_test_series()
	tree.current_scene = null
	_check(Protocol.valid_config(config, [77, 1]), "valid config accepts the actual roster independently of key order")
	for change in [
		{"match_id": ""}, {"level_path": "res://scenes/ui/Settings.tscn"},
		{"player_ids": [1, 1]}, {"player_ids": [1, "77"]}, {"player_ids": [1]},
		{"starting_player_id": 42}, {"birds_per_player": 0}, {"birds_per_player": "three"},
	]:
		var invalid := config.duplicate(true)
		invalid.merge(change, true)
		_check(not Protocol.valid_config(invalid), "invalid config is rejected: " + str(change))
	_check(not Protocol.valid_config(config, [1, 88]), "a config cannot substitute an unregistered peer")
	GameState.is_online = true
	GameState.local_peer_id = 1
	tree.change_scene_to_file(MatchSession.GAME)
	await _frames(4)
	game = tree.current_scene
	_check(game.begin_online_match(config) == OK, "host initializes the gameplay contract")
	await _frames(4)
	_check(game._arenas.size() == 2 and game.remaining_targets() == 2, "a duel creates two complete forts")
	_check(game._arenas[1].world.get_world_2d() != game._arenas[77].world.get_world_2d(), "the two forts use isolated physics spaces")
	_check(game._arenas[77].viewport.canvas_transform.x.x < 0, "blue's camera mirrors the actual second arena")
	_check_render_resolution()
	var token: int = game.turns.turn_id
	var hud: Node = game.get_node("MultiplayerHUD")
	MatchSession.state = MatchSession.State.LOADING
	hud.update_turn(1, token, "AIMING")
	_check(hud._turn_label.text == "LOADING MATCH", "the HUD reflects the real loading barrier")
	MatchSession.state = MatchSession.State.PLAYING
	MatchSession.state_changed.emit()
	_check(hud._turn_label.text == "YOUR TURN", "opening the loading barrier immediately restores the host's aiming label")
	MatchSession.state = MatchSession.State.IDLE
	for pull in [Vector2.ZERO, Vector2(1, 1), Vector2(106, 0), Vector2(NAN, 1), Vector2(INF, 1)]:
		_check(game.accept_online_shot(1, {"match_id": config.match_id, "turn_id": token, "pull": pull}) == ERR_INVALID_PARAMETER, "invalid or nonfinite pull is rejected before simulation")
	_check(game.accept_online_shot(77, {"match_id": config.match_id, "turn_id": token, "pull": Vector2(-90, 34)}) == ERR_UNAUTHORIZED, "a different player cannot take the host's turn")
	_check(game.accept_online_shot(1, {"match_id": "old", "turn_id": token, "pull": Vector2(-90, 34)}) == ERR_INVALID_PARAMETER, "old-match requests are rejected")
	_check(game.accept_online_shot(1, {"match_id": config.match_id, "turn_id": token - 1, "pull": Vector2(-90, 34)}) == ERR_INVALID_PARAMETER, "old-turn requests are rejected")
	_check(game.turns.get_birds_left(1) == 3 and game.turns.turn_id == token, "rejections leave ammunition and the turn unchanged")
	var snapshot: Dictionary = game.capture_online_snapshot()
	_check(Protocol.valid_snapshot(snapshot, config), "host capture satisfies the wire schema")
	var cup_config := config.duplicate(true)
	cup_config.series = Series.create("wire-cup", [1, 77])
	var cup_snapshot := snapshot.duplicate(true)
	cup_snapshot.series = cup_config.series.duplicate(true)
	_check(Protocol.valid_snapshot(cup_snapshot, cup_config), "a live cup snapshot carries its immutable history")
	cup_snapshot.series.round_index = 2
	_check(not Protocol.valid_snapshot(cup_snapshot, cup_config), "a snapshot cannot advance a cup without a new config")
	cup_snapshot.series = Series.record(cup_config.series, config.match_id, {1: 999, 77: 0}, 12)
	cup_snapshot.phase = "FINISHED"
	_check(not Protocol.valid_snapshot(cup_snapshot, cup_config), "cup history cannot disagree with authoritative round points")

	_check(game.apply_online_snapshot(snapshot) == ERR_UNAUTHORIZED, "the host does not accept presentation snapshots")
	_check(snapshot.players[77].name == "Guest", "lobby names are carried in authoritative snapshots")
	GameState.local_peer_id = 77
	_check(game.begin_online_match(config) == OK and not GameState.is_host, "offline contract fixture can initialize a genuine client role")
	await _frames(3)
	_check(game.turns.phase == TurnManager.Phase.IDLE, "client authority does not run a TurnManager")
	_check(game.capture_online_snapshot().is_empty(), "client cannot capture authoritative state")
	_check(game.accept_online_shot(77, {"match_id": config.match_id, "turn_id": token, "pull": Vector2(-90, 34)}) == ERR_UNAUTHORIZED, "client cannot execute authoritative damage")
	_check(game.expire_online_turn(token) == ERR_UNAUTHORIZED, "a client cannot expire another player's turn")
	for change in [
		{"match_id": "old"}, {"level_path": Campaign.LEVELS[1]}, {"revision": "invalid"},
		{"phase": "unknown"}, {"current_player_id": 999}, {"players": []}, {"bodies": "invalid"},
		{"time_left_ms": -1}, {"time_left_ms": 60001}, {"time_left_ms": NAN}, {"turn_expired": "yes"},
	]:
		var invalid := snapshot.duplicate(true)
		invalid.merge(change, true)
		_check(game.apply_online_snapshot(invalid) == ERR_INVALID_PARAMETER, "malformed snapshot is rejected: " + str(change.keys()))
	_check(game._snapshot_revision == 0 and GameState.players[77].score == 0, "malformed snapshots cannot partially mutate the client")
	var invalid_body := snapshot.duplicate(true)
	invalid_body.bodies[0].position = Vector2(NAN, 0)
	_check(game.apply_online_snapshot(invalid_body) == ERR_INVALID_PARAMETER, "nonfinite body poses are rejected")
	invalid_body = snapshot.duplicate(true)
	invalid_body.bodies[0].health = -1.0
	_check(game.apply_online_snapshot(invalid_body) == ERR_INVALID_PARAMETER, "negative body health is rejected")
	invalid_body = snapshot.duplicate(true)
	invalid_body.bodies.append(invalid_body.bodies[0].duplicate(true))
	_check(game.apply_online_snapshot(invalid_body) == ERR_INVALID_PARAMETER, "duplicate stable body IDs are rejected")
	invalid_body = snapshot.duplicate(true)
	invalid_body.players[77].birds_left = 999
	_check(game.apply_online_snapshot(invalid_body) == ERR_INVALID_PARAMETER, "snapshot ammunition cannot exceed the agreed budget")
	_check(game.apply_online_snapshot(snapshot) == OK, "client applies the initial authoritative world")
	_check(game.apply_online_snapshot(snapshot) == ERR_SKIP, "duplicate revisions are ignored")
	_check(not game.sling.enabled, "client cannot aim during the host turn")
	var next := snapshot.duplicate(true)
	next.revision += 1
	next.turn_id += 1
	next.current_player_id = 77
	for body in next.bodies:
		if body.id == "active_bird": body.ownership = 77
	_check(game.apply_online_snapshot(next) == OK and not game.sling.enabled, "a turn snapshot waits for the focus layout before opening input")
	await _frames(3)
	_check(game.sling.enabled, "guest aiming opens after the new focus layout settles")
	_check(game.active_bird.get_world_2d() == game._arenas[77].world.get_world_2d(), "guest's bird belongs to the second physics world")
	_check(game.active_bird.power_id == game._hand[0], "guest equips the same opening card as the host")
	_check(game.get_node("MultiplayerHUD")._names[0].text.begins_with("P1 Host"), "both clients keep red left and blue right")
	await _frames(2)
	_check(game._arenas[77].container.size.x > game._arenas[1].container.size.x, "the active arena is larger for readable aiming")
	game.get_node("MultiplayerHUD")._view_button.pressed.emit()
	await _frames(2)
	_check(absf(game._arenas[77].container.size.x - game._arenas[1].container.size.x) < 2.0, "duel view restores equal arenas without changing the world")
	game.get_node("MultiplayerHUD")._view_button.pressed.emit()
	await _drag_in_blue_view()
	_check(game.active_bird.freeze and game.active_bird.collision_layer == 0, "client bird has no independent physics contacts")
	var host_portrait: int = hud._portraits[0].kind
	game.choose_bird(2)
	_check(game._slot == 2 and game.active_bird.power_id == game._hand[2], "guest can pick an available special")
	game.sling.aim_at(Vector2(-90, 34))
	var held: Vector2 = game.active_bird.global_position
	next.revision += 1
	game.apply_online_snapshot(next)
	_check(game._slot == 2, "guest selection survives the next aiming snapshot")
	_check(hud._portraits[1].kind == game._hand[2] and hud._portraits[0].kind == host_portrait, "guest header keeps the selected bird independently of the host")
	_check(game.active_bird.global_position.is_equal_approx(held), "repeated snapshots do not reset a locally held aim")
	EventBus.ai_chat_toggled.emit(true)
	_check(not tree.paused and not game.sling.enabled, "online Coach blocks only local aiming")
	next.revision += 1
	next.current_player_id = 1
	game.apply_online_snapshot(next)
	EventBus.ai_chat_toggled.emit(false)
	_check(not game.sling.enabled, "closing Coach cannot steal the opponent's turn")
	EventBus.structure_destroyed.connect(func(_kind, _points, _owner): _client_destructions += 1)
	next.revision += 1
	next.players[77].score = 1000
	for body in next.bodies:
		if body.kind == "pig":
			body.alive = false
			body.health = 0.0
	game.apply_online_snapshot(next)
	await _frames(4)
	_check(game.remaining_targets() == 0, "authoritative destruction removes the presented pig")
	_check(_client_destructions == 0 and GameState.players[77].score == 1000, "client destruction visuals never emit a second scoring event")
	next.revision += 1
	next.phase = "FINISHED"
	next.current_player_id = -1
	_check(game.apply_online_snapshot(next) == OK, "client applies the authoritative final state")
	_check(GameState.round_result == "victory" and not tree.paused, "client winner is derived from authoritative scores without pausing transport")
	_check(game.get_node("MultiplayerResults")._result_visible and not game.get_node("GameOverScreen").visible, "online results use the multiplayer presentation")
	_check(game.apply_online_snapshot(snapshot) == ERR_SKIP, "late packets cannot undo a completed match")
	GameState.local_peer_id = 1
	_check(game.begin_online_match(config) == OK, "duel can rebuild both physics worlds for another round")
	await _frames(100)
	var request := {"match_id": config.match_id, "turn_id": game.turns.turn_id, "pull": Vector2(-90, 34), "slot": game._hand.find(game.Draft.NOVA)}
	_check(game.accept_online_shot(1, request) == OK, "host fires a physical shot in the red arena")
	await _frames(1000)
	_check(game.get_player_arena(1).get_remaining_targets() == 0, "the red bird collapses its real fort")
	_check(game.get_player_arena(77).get_remaining_targets() == 1 and GameState.players[77].score == 0, "red impacts leave the blue fort and score untouched")
	_check(GameState.current_phase == GameState.Phase.PLAYING and game.turns.current_player_id == 77, "clearing one fort leaves the other player's equal attempt available")
	_check(GameState.players[1].cleared and GameState.players[1].bird_bonus == 1000 and game.turns.get_birds_left(1) == 0, "two unused birds are banked once and no empty fort needs another shot")
	var damaged: Dictionary = game.capture_online_snapshot()
	_check(damaged.players[1].fortress < 100 and damaged.players[77].fortress == 100, "fortress bars derive from real independent damage")
	var score_before: int = GameState.players[1].score
	game._on_bird_stopped(request.turn_id)
	await _frames(4)
	_check(GameState.players[1].score == score_before, "a late completion callback cannot bank the bonus again")
	request.turn_id = game.turns.turn_id
	_check(game.accept_online_shot(77, request) == OK, "the other player retains a real opportunity to clear their fort")
	await _frames(1000)
	_check(GameState.players[77].cleared and GameState.players[77].bird_bonus == 1000, "both players receive the same unused-bird rule")
	_check(GameState.current_phase == GameState.Phase.GAME_OVER and game.turns.phase == TurnManager.Phase.FINISHED, "two cleared forts finish without spending empty turns")
	var cup := Series.create("ui-cup", [1, 77])
	cup = Series.record(cup, "ui-one", {1: 10, 77: 20}, 35)
	MatchSession.series = cup
	var results: Node = game.get_node("MultiplayerResults")
	results._on_match_finished(77, false, {1: 10, 77: 20})
	await _frames(40)
	_check(results._rematch_button.text == "Next round" and results._history.get_child_count() == Series.ROUNDS, "cup results show the full route and next-round vote")
	for index in range(2, Series.ROUNDS + 1):
		cup.round_index = index
		cup = Series.record(cup, "ui-%d" % index, {1: 10, 77: 20}, 35)
	MatchSession.series = cup
	MatchSession.series_changed.emit()
	await _frames(4)
	_check(results._title.text == "CUP DEFEAT" and results._rematch_button.text == "New cup", "the final cup winner and reset action replace the round result")
	var rect: Rect2 = results._panel.get_global_rect()
	_check(rect.position.y >= 0 and rect.end.y <= tree.root.get_visible_rect().size.y, "expanded cup standings fit the viewport")
	MatchSession.series.clear()

	print("MATCH_PROTOCOL_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)


func _test_series() -> void:
	var cup := Series.create("cup-test", [1, 77])
	_check(Series.valid(cup, [1, 77], Campaign.LEVELS[0], false), "cup begins with the easiest fort and an empty history")
	_check(not Series.valid(cup, [1, 77], Series.LEVELS[-1], false), "a cup cannot skip to the hardest fort")
	for change in [{"round_index": 0}, {"round_index": Series.ROUNDS + 1}, {"round_index": "2"}, {"player_ids": [1, 88]}, {"id": ""}, {"history": [{}]}]:
		var bad := cup.duplicate(true)
		bad.merge(change, true)
		_check(not Series.valid(bad, [1, 77], Campaign.LEVELS[0], false), "malformed cup state is rejected: " + str(change))
	cup = Series.record(cup, "round-one", {1: 100, 77: 50}, 32)
	_check(Series.valid(cup, [1, 77], Campaign.LEVELS[0], true), "one completed round has an authenticated-shaped history")
	_check(Series.record(cup, "duplicate", {1: 900, 77: 0}, 2) == cup, "repeated completion cannot count another win")
	var standings := Series.standings(cup)
	_check(standings.wins[1] == 1 and standings.totals[77] == 50 and standings.seconds == 32, "standings derive wins, total points and time from the ledger")
	var bad := cup.duplicate(true)
	bad.history[0].seconds = -1
	_check(not Series.valid(bad, [1, 77], Campaign.LEVELS[0], true), "negative play time is rejected")
	bad = cup.duplicate(true)
	bad.history[0].scores[77] = "50"
	_check(not Series.valid(bad, [1, 77], Campaign.LEVELS[0], true), "string points cannot corrupt cup totals")
	for pair in [[200, 100], [0, 1000], [0, 1000], [50, 50], [25, 25], [100, 100], [40, 40]]:
		cup.round_index += 1
		cup = Series.record(cup, "round-%d" % cup.round_index, {1: pair[0], 77: pair[1]}, 10)
	_check(Series.valid(cup, [1, 77], Series.LEVELS[-1], true), "the final fort completes the ledger")
	standings = Series.standings(cup)
	_check(standings.wins[1] == 2 and standings.wins[77] == 2 and standings.winner == 77, "total points break an equal number of round wins")
	for index in range(Series.ROUNDS): cup.history[index].scores = {1: 1 if index < 5 else 0, 77: 0 if index < 5 else 9000}
	_check(Series.standings(cup).winner == 1, "more round wins outrank a larger destruction total")
	for entry in cup.history: entry.scores = {1: 0, 77: 0}
	_check(Series.standings(cup).winner == -1, "equal wins and totals end in a fair cup draw")
	_check(Series.clock(125) == "2:05", "play time is formatted consistently")


func _test_clock() -> void:
	var clock := Clock.new()
	_check(clock.milliseconds(1) == 60000, "a new turn has a full minute")
	_check(not clock.advance(10.0, 1, true) and clock.milliseconds(1) == 50000, "the host clock counts aiming time")
	_check(not clock.advance(30.0, 1, false) and clock.milliseconds(1) == 50000, "flight and loading do not consume aiming time")
	_check(clock.advance(50.0, 1, true) and clock.milliseconds(1) == 0, "the deadline expires at zero")
	_check(not clock.advance(5.0, 1, true), "a turn expires only once")
	_check(clock.milliseconds(2) == 60000, "a new token cannot inherit the old expired deadline")
	_check(not clock.advance(0.5, 2, true) and clock.milliseconds(2) == 59500, "the new turn starts its own countdown")
	clock.reset()
	_check(clock.milliseconds(2) == 60000, "rematching clears the clock")


func _check_render_resolution() -> void:
	var stage: Node = game._duel_stage
	var window_size := Vector2(tree.root.size)
	var scale_factor := maxf(1.0, minf(window_size.x / 1280.0, window_size.y / 720.0))
	var render_width := 0
	for arena in game._arenas.values():
		var pixels := Vector2(arena.viewport.size)
		render_width += int(pixels.x)
		_check(absf(pixels.y - 500.0 * scale_factor) <= 1.0, "arena height tracks the window pixel density")
		var rect: Rect2 = arena.container.get_global_rect()
		_check(absf(rect.position.y - 128.0) < 1.0 and absf(rect.end.y - 628.0) < 1.0, "arena stays between the header and the hand")
	_check(absf(render_width - (1280.0 - stage.GUTTER) * scale_factor) < 2.0, "both arenas use the available horizontal resolution")


func _drag_in_blue_view() -> void:
	await _frames(2) # Focus layout must settle before reading screen coordinates.
	var arena: Dictionary = game._arenas[77]
	var canvas: Transform2D = arena.container.get_global_transform_with_canvas() * game.sling.get_global_transform_with_canvas()
	var origin := canvas * Vector2.ZERO
	var pull := Vector2(-80, 30)
	var point := canvas * pull
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.position = tree.root.get_final_transform() * origin
	button.global_position = button.position
	button.pressed = true
	Input.parse_input_event(button)
	await _frames(3)
	var motion := InputEventMouseMotion.new()
	motion.position = tree.root.get_final_transform() * point
	Input.parse_input_event(motion)
	await _frames(3)
	_check(game.sling.is_dragging and (game.active_bird.global_position - game.sling.anchor.global_position).distance_to(pull) < 2.0, "mouse dragging in the mirrored view maps to canonical launch coordinates")
	game.sling.cancel_drag()
	button.pressed = false
	Input.parse_input_event(button)
	await _frames(2)


func _frames(count: int) -> void:
	for _frame in range(count): await tree.process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	print("CHECK [protocol] " + label)
	if not condition:
		failures.append(label)
		push_error("FAIL [protocol] " + label)
