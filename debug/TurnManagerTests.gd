extends SceneTree
## Run directly: --headless --path <project> --script res://debug/TurnManagerTests.gd
const ManagerScene = preload("res://scenes/game/network/TurnManager.tscn")
const Rules = preload("res://scenes/game/network/TurnManager.gd")

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_initial_and_validation()
	_test_single_player()
	_test_rotation()
	_test_rejected_commands()
	_test_tokens_after_restart()
	_test_snapshot_isolation()
	_test_removal()
	_test_exhausted_players()
	_test_finish_early()
	_test_signal_reentrancy()
	_test_independent_instances()
	_test_retired_birds()
	print("TURN_TEST_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _test_retired_birds() -> void:
	var t = _make()
	t.start_match([1, 77], 3)
	var first: int = t.turn_id
	t.try_launch(1, first)
	_check(t.resolve_shot(77, first, true) == ERR_UNAUTHORIZED, "another player cannot retire the shooter's remaining birds")
	_check(t.resolve_shot(1, first, true) == OK, "settled completion retires unused birds")
	_check(t.get_birds_left(1) == 0 and t.get_birds_left(77) == 3, "completion preserves the opponent's full budget")
	_check(t.current_player_id == 77 and t.get_snapshot().players == [1, 77], "completion preserves the roster and advances to the opponent")
	_check(t.resolve_shot(1, first, true) != OK and t.get_birds_left(77) == 3, "duplicate completion cannot skip another player's turn")
	_shot(t)
	_check(t.current_player_id == 77 and t.phase == Rules.Phase.AIMING, "remaining attempts continue without phantom turns for the cleared player")
	t.try_launch(77, t.turn_id)
	t.resolve_shot(77, t.turn_id, true)
	_check(t.phase == Rules.Phase.FINISHED, "retiring both players finishes the round exactly once")
	t.free()


func _make():
	var turns = ManagerScene.instantiate()
	root.add_child(turns)
	return turns


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error("TURN FAIL: " + message)


func _shot(turns) -> void:
	var player: int = turns.current_player_id
	var token: int = turns.turn_id
	_check(turns.try_launch(player, token) == OK, "legal shot accepted")
	_check(turns.resolve_shot(player, token) == OK, "settled shot accepted")


func _test_initial_and_validation() -> void:
	var t = _make()
	_check(t.phase == Rules.Phase.IDLE and t.current_player_id == -1, "initial state is idle")
	_check(not t.can_launch(1) and t.get_birds_left(999) == 0, "unknown/idle player cannot launch")
	_check(t.try_launch(1, 0) == ERR_UNAVAILABLE, "idle launch rejected")
	var original: Dictionary = t.get_snapshot()
	_check(t.start_match([]) == ERR_INVALID_PARAMETER, "empty roster rejected")
	_check(t.start_match([1, 1]) == ERR_INVALID_PARAMETER, "duplicate players rejected")
	_check(t.start_match([0, 1]) == ERR_INVALID_PARAMETER, "zero player ID rejected")
	_check(t.start_match([-3]) == ERR_INVALID_PARAMETER, "negative player ID rejected")
	_check(t.start_match(["1"]) == ERR_INVALID_PARAMETER, "string player ID rejected")
	_check(t.start_match([1.5]) == ERR_INVALID_PARAMETER, "float player ID rejected")
	_check(t.start_match([true]) == ERR_INVALID_PARAMETER, "boolean player ID rejected")
	_check(t.start_match([null]) == ERR_INVALID_PARAMETER, "null player ID rejected")
	_check(t.start_match([1], 0) == ERR_INVALID_PARAMETER, "zero birds rejected")
	_check(t.start_match([1], -1) == ERR_INVALID_PARAMETER, "negative birds rejected")
	_check(t.start_match([1, 2], 3, 9) == ERR_INVALID_PARAMETER, "unknown starting player rejected")
	_check(t.get_snapshot() == original, "invalid start does not mutate state")
	t.start_match([1, 2])
	var active: Dictionary = t.get_snapshot()
	_check(t.start_match([3]) == ERR_ALREADY_IN_USE and t.get_snapshot() == active, "cannot replace a live match")
	t.try_launch(1, t.turn_id)
	_check(t.start_match([3]) == ERR_ALREADY_IN_USE, "cannot restart a moving shot without reset")
	t.free()


func _test_single_player() -> void:
	var t = _make()
	var events: Array[String] = []
	t.turn_started.connect(func(_id: int, _token: int): events.append("turn"))
	t.turn_ended.connect(func(_id: int, _token: int): events.append("end"))
	t.shot_started.connect(func(_id: int, _token: int): events.append("shot"))
	t.match_finished.connect(func(_reason: String): events.append("finished"))
	_check(t.start_match([17]) == OK, "single-player match starts")
	for index in range(3):
		_check(t.current_player_id == 17 and t.turn_number == index + 1, "single player keeps the next turn")
		var token: int = t.turn_id
		t.try_launch(17, token)
		_check(t.get_birds_left(17) == 2 - index, "one bird consumed per shot")
		_check(t.phase == Rules.Phase.RESOLVING and not t.can_launch(17), "flight blocks input")
		t.resolve_shot(17, token)
	_check(t.phase == Rules.Phase.FINISHED and t.current_player_id == -1, "last settled bird ends match")
	_check(t.get_snapshot()["finish_reason"] == "birds_exhausted", "ammo exhaustion is explicit")
	_check(events == ["turn", "shot", "end", "turn", "shot", "end", "turn", "shot", "end", "finished"], "signals occur once and in game-observable order")
	_check(t.resolve_shot(17, t.turn_id) == ERR_UNAVAILABLE, "late resolution cannot finish twice")
	t.free()


func _test_rotation() -> void:
	var t = _make()
	t.start_match([1, 67123], 3, 67123)
	var observed: Array[int] = []
	for index in range(6):
		observed.append(t.current_player_id)
		_check(t.turn_number == index + 1, "turn number increments after settled shots")
		_shot(t)
	_check(observed == [67123, 1, 67123, 1, 67123, 1], "alternates arbitrary peer IDs from selected starter")
	_check(t.get_birds_left(1) == 0 and t.get_birds_left(67123) == 0, "each player gets exactly three birds")
	_check(t.phase == Rules.Phase.FINISHED, "two-player match ends after six settled birds")
	t.free()


func _test_rejected_commands() -> void:
	var t = _make()
	t.start_match([1, 20])
	var token: int = t.turn_id
	var before: Dictionary = t.get_snapshot()
	_check(t.try_launch(20, token) == ERR_UNAUTHORIZED, "inactive player cannot shoot")
	_check(t.try_launch(1, token + 1) == ERR_INVALID_PARAMETER, "wrong token cannot shoot")
	_check(t.resolve_shot(1, token) == ERR_UNAVAILABLE, "cannot end a turn before launching")
	_check(t.get_snapshot() == before, "rejected input does not alter ammo or turns")
	t.try_launch(1, token)
	before = t.get_snapshot()
	_check(t.try_launch(1, token) == ERR_BUSY, "double launch rejected")
	_check(t.try_launch(20, token) == ERR_UNAUTHORIZED, "other player cannot launch during flight")
	_check(t.resolve_shot(20, token) == ERR_UNAUTHORIZED, "wrong player's physics callback rejected")
	_check(t.resolve_shot(1, token + 1) == ERR_INVALID_PARAMETER, "wrong physics token rejected")
	_check(t.get_snapshot() == before, "duplicate/rejected commands preserve moving shot")
	t.resolve_shot(1, token)
	before = t.get_snapshot()
	_check(t.resolve_shot(1, token) == ERR_UNAVAILABLE and t.get_snapshot() == before, "duplicate callback cannot skip next turn")
	t.free()


func _test_tokens_after_restart() -> void:
	var t = _make()
	t.start_match([1])
	var old_token: int = t.turn_id
	t.try_launch(1, old_token)
	_check(t.reset_match() == OK and t.phase == Rules.Phase.IDLE, "reset cancels active shot")
	t.start_match([1])
	_check(t.turn_number == 1 and t.turn_id > old_token, "restart resets display count but never reuses token")
	_check(t.try_launch(1, old_token) == ERR_INVALID_PARAMETER, "previous match launch token rejected")
	t.try_launch(1, t.turn_id)
	var before: Dictionary = t.get_snapshot()
	_check(t.resolve_shot(1, old_token) == ERR_INVALID_PARAMETER and t.get_snapshot() == before, "previous match callback cannot finish new flight")
	_check(t.get_snapshot()["match_number"] == 2, "match generation increases on restart")
	t.free()


func _test_snapshot_isolation() -> void:
	var t = _make()
	var ids: Array[int] = [1, 9]
	t.start_match(ids)
	ids.clear()
	var copy: Dictionary = t.get_snapshot()
	copy["players"].clear()
	copy["birds_left"][1] = 999
	_check(t.get_snapshot()["players"] == [1, 9] and t.get_birds_left(1) == 3, "input and snapshot collections cannot mutate manager")
	t.state_changed.connect(func(snapshot: Dictionary): snapshot["birds_left"][1] = 888)
	t.try_launch(1, t.turn_id)
	_check(t.get_birds_left(1) == 2, "signal snapshot mutations do not affect authoritative ammo")
	t.free()


func _test_removal() -> void:
	var t = _make()
	t.start_match([10, 20, 30], 3, 20)
	var token: int = t.turn_id
	_check(t.remove_player(99) == ERR_DOES_NOT_EXIST, "removing unknown player rejected")
	_check(t.remove_player(10) == OK and t.current_player_id == 20 and t.turn_id == token, "removing earlier inactive slot preserves active turn")
	t.try_launch(20, token)
	_check(t.remove_player(20) == OK and t.current_player_id == 30, "disconnecting current moving player advances turn")
	_check(t.get_birds_left(30) == 3 and t.can_launch(30), "disconnect does not consume survivor's bird")
	_check(t.resolve_shot(20, token) != OK and t.current_player_id == 30, "departed player's delayed callback is harmless")
	_check(t.remove_player(30) == OK and t.phase == Rules.Phase.FINISHED, "removing last player finishes cleanly")
	_check(t.get_snapshot()["finish_reason"] == "no_players", "empty-roster finish has explicit reason")
	t.free()


func _test_exhausted_players() -> void:
	var t = _make()
	t.start_match([10, 20], 2)
	_shot(t) # 10 has one bird.
	_shot(t) # 20 has one bird.
	_shot(t) # 10 has no birds; 20 is now aiming.
	t.remove_player(10)
	var before: int = t.turn_id
	_shot(t)
	_check(t.phase == Rules.Phase.FINISHED and t.turn_id == before, "exhausted/removed players cannot create phantom turns")
	t.reset_match()
	t.start_match([10, 20, 30], 1)
	_shot(t) # 10 exhausted, 20 aiming.
	t.remove_player(20)
	_check(t.current_player_id == 30, "removing current slot selects its next surviving neighbor")
	_shot(t)
	_check(t.phase == Rules.Phase.FINISHED, "rotation skips exhausted players")
	t.free()


func _test_finish_early() -> void:
	var t = _make()
	var reasons: Array[String] = []
	t.match_finished.connect(func(reason: String): reasons.append(reason))
	t.start_match([1, 2])
	_check(t.finish_match(" ") == ERR_INVALID_PARAMETER and t.can_launch(1), "empty finish reason is rejected")
	t.try_launch(1, t.turn_id)
	var token: int = t.turn_id
	_check(t.finish_match(" level_cleared ") == OK, "game can finish during flight")
	_check(not t.can_launch(2) and t.current_player_id == -1, "early win locks further input")
	_check(t.resolve_shot(1, token) == ERR_UNAVAILABLE, "late physics callback after win cannot start next turn")
	_check(t.finish_match() == ERR_UNAVAILABLE and reasons == ["level_cleared"], "finish event emitted only once")
	_check(t.start_match([7], 1) == OK and t.can_launch(7), "finished manager can start a new match")
	t.finish_match("cancelled")
	_check(reasons == ["level_cleared", "cancelled"], "each completed match has one finish event")
	t.free()


func _test_signal_reentrancy() -> void:
	var t = _make()
	var attempts: Array[int] = []
	t.turn_started.connect(func(player: int, token: int): attempts.append(t.try_launch(player, token)))
	t.state_changed.connect(func(_snapshot: Dictionary): attempts.append(t.reset_match()))
	t.start_match([1])
	_check(attempts == [ERR_BUSY, ERR_BUSY] and t.can_launch(1), "notification batch cannot be overwritten reentrantly")
	_check(t.try_launch(1, t.turn_id) == OK, "commands work after signal notification completes")
	t.free()


func _test_independent_instances() -> void:
	var a = _make()
	var b = _make()
	a.start_match([1])
	b.start_match([8, 9], 1)
	var original: Dictionary = b.get_snapshot()
	_shot(a)
	a.reset_match()
	_check(b.get_snapshot() == original, "independent instances do not share turn state")
	a.free()
	b.free()
