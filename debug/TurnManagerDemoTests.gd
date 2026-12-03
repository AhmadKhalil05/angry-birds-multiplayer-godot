extends SceneTree
## Exercise the actual demo scene and its button-signal wiring, without a display.
const DemoScene = preload("res://debug/TurnManagerDemo.tscn")
const Rules = preload("res://scenes/game/network/TurnManager.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var demo = DemoScene.instantiate()
	root.add_child(demo)
	demo.flight_duration = 0.1
	await process_frame
	await process_frame
	var turns = demo.get_node("TurnManager")
	_check(turns.current_player_id == 1 and turns.get_birds_left(1) == 3, "demo starts two players with three birds")
	_check(not demo.get_node("%LaunchP1").disabled and demo.get_node("%LaunchP2").disabled, "only active player's launch button enabled")
	var footer := demo.get_node("%Footer") as Control
	_check(footer.get_global_rect().end.y <= root.get_visible_rect().size.y, "demo footer fits viewport")
	var second_launch := demo.get_node("%LaunchP2") as Control
	_check(second_launch.get_global_rect().end.x <= root.get_visible_rect().size.x, "both player controls fit viewport")
	demo.get_node("%LaunchP1").pressed.emit()
	_check(turns.phase == Rules.Phase.RESOLVING and turns.get_birds_left(1) == 2, "player-one button launches exactly one bird")
	_check(demo.get_node("%LaunchP1").disabled and demo.get_node("%LaunchP2").disabled, "both buttons lock during flight")
	if not await _until(func(): return turns.can_launch(2), "flight completion hands turn to player two"):
		return
	_check(demo.get_node("%CurrentTurn").text == "Player 2's turn", "HUD follows current player")
	demo.get_node("%LaunchP2").pressed.emit()
	if not await _until(func(): return turns.can_launch(1), "second player's flight returns turn to player one"):
		return
	_check(turns.get_birds_left(1) == 2 and turns.get_birds_left(2) == 2, "both counters reflect launched birds")
	for _index in range(4):
		var previous_token: int = turns.turn_id
		demo.launch_for(turns.current_player_id)
		if not await _until(func(): return turns.phase != Rules.Phase.RESOLVING or turns.turn_id != previous_token, "next demo flight settles"):
			return
	_check(turns.phase == Rules.Phase.FINISHED and demo.get_node("%CurrentTurn").text == "All birds used", "six flights finish the demo")
	_check(demo.get_node("%LaunchP1").disabled and demo.get_node("%LaunchP2").disabled, "no launches after final bird")
	demo.get_node("%SingleBtn").pressed.emit()
	_check(turns.get_snapshot()["players"] == [1] and not demo.get_node("%P2Card").visible, "single-player button changes mode")
	demo.launch_for(1)
	var old_token: int = turns.turn_id
	demo.get_node("%ResetBtn").pressed.emit()
	await create_timer(0.2).timeout
	_check(turns.can_launch(1) and turns.get_birds_left(1) == 3 and turns.turn_id > old_token, "restart during animation leaves fresh match intact")
	demo.launch_for(1)
	demo.get_node("%FinishBtn").pressed.emit()
	var finished: Dictionary = turns.get_snapshot()
	await create_timer(0.2).timeout
	_check(turns.get_snapshot() == finished and finished["finish_reason"] == "level_cleared", "finish-level button cancels animation and ends once")
	_check(demo.get_node("%CurrentTurn").text == "Level cleared!", "early-finish HUD is explicit")
	demo.get_node("%TwoBtn").pressed.emit()
	_check(turns.can_launch(1) and demo.get_node("%P2Card").visible, "two-player mode can restart after early finish")
	demo.free()
	print("TURN_TEST_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _until(predicate: Callable, message: String) -> bool:
	var deadline := Time.get_ticks_msec() + 2000
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			_check(false, "TIMEOUT: " + message)
			print("TURN_TEST_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
			quit(1)
			return false
		await process_frame
	_check(true, message)
	return true


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error("TURN DEMO FAIL: " + message)
