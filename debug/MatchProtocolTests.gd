extends Node

const Protocol = preload("res://scenes/game/network/MatchProtocol.gd")
const Campaign = preload("res://scenes/game/levels/Campaign.gd")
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
	var token: int = game.turns.turn_id
	for pull in [Vector2.ZERO, Vector2(1, 1), Vector2(106, 0), Vector2(NAN, 1), Vector2(INF, 1)]:
		_check(game.accept_online_shot(1, {"match_id": config.match_id, "turn_id": token, "pull": pull}) == ERR_INVALID_PARAMETER, "invalid or nonfinite pull is rejected before simulation")
	_check(game.accept_online_shot(77, {"match_id": config.match_id, "turn_id": token, "pull": Vector2(-90, 34)}) == ERR_UNAUTHORIZED, "a different player cannot take the host's turn")
	_check(game.accept_online_shot(1, {"match_id": "old", "turn_id": token, "pull": Vector2(-90, 34)}) == ERR_INVALID_PARAMETER, "old-match requests are rejected")
	_check(game.accept_online_shot(1, {"match_id": config.match_id, "turn_id": token - 1, "pull": Vector2(-90, 34)}) == ERR_INVALID_PARAMETER, "old-turn requests are rejected")
	_check(game.turns.get_birds_left(1) == 3 and game.turns.turn_id == token, "rejections leave ammunition and the turn unchanged")
	var snapshot: Dictionary = game.capture_online_snapshot()
	_check(Protocol.valid_snapshot(snapshot, config), "host capture satisfies the wire schema")
	_check(game.apply_online_snapshot(snapshot) == ERR_UNAUTHORIZED, "the host does not accept presentation snapshots")
	_check(snapshot.players[77].name == "Guest", "lobby names are carried in authoritative snapshots")
	GameState.local_peer_id = 77
	_check(game.begin_online_match(config) == OK and not GameState.is_host, "offline contract fixture can initialize a genuine client role")
	await _frames(3)
	_check(game.turns.phase == TurnManager.Phase.IDLE, "client authority does not run a TurnManager")
	_check(game.capture_online_snapshot().is_empty(), "client cannot capture authoritative state")
	_check(game.accept_online_shot(77, {"match_id": config.match_id, "turn_id": token, "pull": Vector2(-90, 34)}) == ERR_UNAUTHORIZED, "client cannot execute authoritative damage")
	for change in [
		{"match_id": "old"}, {"level_path": Campaign.LEVELS[1]}, {"revision": "invalid"},
		{"phase": "unknown"}, {"current_player_id": 999}, {"players": []}, {"bodies": "invalid"},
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
	_check(game.apply_online_snapshot(next) == OK and game.sling.enabled, "guest aiming is enabled only by the host's turn snapshot")
	_check(game.active_bird.freeze and game.active_bird.collision_layer == 0, "client bird has no independent physics contacts")
	game.sling.aim_at(Vector2(-90, 34))
	var held: Vector2 = game.active_bird.global_position
	next.revision += 1
	game.apply_online_snapshot(next)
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
	print("MATCH_PROTOCOL_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)


func _frames(count: int) -> void:
	for _frame in range(count): await tree.process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	print("CHECK [protocol] " + label)
	if not condition:
		failures.append(label)
		push_error("FAIL [protocol] " + label)
