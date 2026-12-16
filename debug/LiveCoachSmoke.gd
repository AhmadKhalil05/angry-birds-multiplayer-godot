extends Node
## Live proxy test using the normal chat UI and HTTP transport.

var responses: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	Preferences.assistant_muted = false
	Preferences.assistant_tts = false
	GameState.current_level_path = "res://scenes/game/levels/Level01.tscn"
	EventBus.ai_response_received.connect(func(id: int, data: Dictionary):
		if id == 1:
			responses.append(data)
	)
	tree.current_scene = null
	tree.change_scene_to_file("res://scenes/game/Game.tscn")
	while tree.current_scene == null:
		await tree.process_frame
	await tree.process_frame
	var game := tree.current_scene
	var chat := game.get_node("AIChat")
	chat.open_chat()
	if not await _wait_for_model("greeting"):
		return
	var count: int = chat.get_node("%Messages").get_child_count()
	chat.get_node("%InputEdit").text = "Which part of this tower should I aim at first?"
	chat.get_node("%SendBtn").pressed.emit()
	if not await _wait_for_model("chat"):
		return
	if chat.get_node("%Messages").get_child_count() != count + 2 or tree.paused or game.sling.enabled:
		_fail("Chat interaction or gameplay lock failed")
		return
	chat.close_chat()
	if not game.sling.enabled:
		_fail("Controls did not resume after closing Coach")
		return
	print("LIVE_COACH_OK")
	tree.quit(0)


func _wait_for_model(mode: String) -> bool:
	var deadline := Time.get_ticks_msec() + 50000
	while responses.is_empty() and Time.get_ticks_msec() < deadline:
		if not AIManager.is_busy() and AIManager.last_source == "error":
			_fail("%s failed (HTTP %d, transport %d)" % [mode, AIManager.last_http_status, AIManager.last_transport_result])
			return false
		await get_tree().process_frame
	if responses.is_empty():
		_fail("No " + mode + " reply. Status: " + AIManager.last_source)
		return false
	var response: Dictionary = responses.pop_front()
	if response.get("mode") != mode or response.get("source") != "llm" or str(response.get("reply", "")).strip_edges().is_empty():
		_fail("Expected a live " + mode + " reply, got " + str(response.get("source")))
		return false
	print("Model ", mode, " received (", str(response.reply).length(), " characters)")
	return true


func _fail(message: String) -> void:
	print("::error title=Live Coach::", message)
	get_tree().quit(1)
