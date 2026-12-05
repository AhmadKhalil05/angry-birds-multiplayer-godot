extends Node
## Headless regression for AIManager, GameSnapshot, VoiceBridge, and AIChat UI.

const GameSnapshot = preload("res://scripts/ai/GameSnapshot.gd")
const VoiceBridge = preload("res://scripts/ai/VoiceBridge.gd")

var checks := 0
var failures: Array[String] = []
var tree: SceneTree
var _saved_volumes: Array = []
var _transport_calls := 0
var _last_response: Dictionary = {}
var _last_hint := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	_saved_volumes = [Preferences.master_volume, Preferences.music_volume, Preferences.effects_volume]
	Preferences.master_volume = 0.0
	Preferences.apply_audio()

	AIManager.clear_cache()
	AIManager.clear_history()
	AIManager.reset_round_budget()
	GameState.current_level_path = "res://scenes/game/levels/Level01.tscn"

	tree.current_scene = null
	tree.change_scene_to_file("res://scenes/game/Game.tscn")
	await _frames(15)

	var game := tree.current_scene
	_check(is_instance_valid(game) and game.scene_file_path == "res://scenes/game/Game.tscn", "Game scene opens")
	var chat := game.get_node_or_null("AIChat")
	_check(is_instance_valid(chat), "AIChat node is instanced in Game.tscn")

	# 1. Snapshot capture on Level01
	var snap := GameSnapshot.capture(game)
	_check(str(snap.get("level_title", "")) == "Outpost", "Snapshot captures Level01 title")
	_check(int(snap.get("birds_left", 0)) == 3, "Snapshot captures 3 birds")
	_check((snap.get("pigs", []) as Array).size() == 1, "Snapshot captures 1 alive pig")
	_check((snap.get("blocks", []) as Array).size() == 3, "Snapshot captures 3 alive wood blocks")

	# 2. HUD Coach button opens AIChat, disables slingshot, and stays inside viewport
	_check(game.sling.enabled, "Slingshot starts enabled before opening AI chat")
	game.get_node("HUD").get_node("%CoachBtn").pressed.emit()
	await _frames(4)
	_check(chat.is_open and chat.get_node("%Card").visible, "CoachBtn opens AIChat panel")
	_check(not game.sling.enabled, "Opening AIChat locks slingshot aiming/launch")
	_bounds(chat.get_node("%Card"), "AIChat card")
	_bounds(game.get_node("HUD").get_node("Root/Top"), "HUD top row with CoachBtn")

	# 3. Mocked HTTP structured JSON response + caching
	_transport_calls = 0
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		_transport_calls += 1
		return {
			"result": HTTPRequest.RESULT_SUCCESS,
			"code": 200,
			"body": JSON.stringify({
				"reply": "Clip the front wooden pillar around x=828 to collapse the roof!",
				"suggested_angle_deg": 28,
				"suggested_power_pct": 88,
				"target_hint": "left pillar",
				"mood": "confident",
			}),
		}
	)

	_last_response = {}
	_last_hint = ""
	EventBus.ai_response_received.connect(_on_test_response)
	EventBus.ai_hint_ready.connect(_on_test_hint)

	var before_msgs := chat.get_node("%Messages").get_child_count()
	chat.get_node("%InputEdit").text = "Where should I aim?"
	chat.get_node("%SendBtn").pressed.emit()
	await _frames(4)

	_check(_transport_calls == 1, "First question triggers mocked HTTP transport")
	_check(_last_response.get("source") == "llm", "Structured LLM response received")
	_check(int(_last_response.get("suggested_angle_deg", 0)) == 28, "Parsed suggested_angle_deg")
	_check(int(_last_response.get("suggested_power_pct", 0)) == 88, "Parsed suggested_power_pct")
	_check("x=828" in _last_hint, "EventBus.ai_hint_ready emits reply text")
	_check(chat.get_node("%Messages").get_child_count() == before_msgs + 2, "Chat UI appends user + Red bubbles")

	# Repeat identical prompt -> cache hit
	AIManager.reset_round_budget()
	chat.get_node("%QuickBestBtn").pressed.emit()
	await _frames(4)
	var calls_after_quick := _transport_calls
	chat.get_node("%QuickBestBtn").pressed.emit()
	await _frames(4)
	_check(_transport_calls == calls_after_quick and _last_response.get("source") == "cache", "Repeated prompt hits AIManager cache")

	# 4. Malformed / HTTP 500 -> deterministic offline fallback
	AIManager.clear_cache()
	AIManager.reset_round_budget()
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": HTTPRequest.RESULT_SUCCESS, "code": 500, "body": "bad gateway"}
	)
	AIManager.ask("Any advice?", snap, 1)
	await _frames(4)
	_check(_last_response.get("source") == "fallback" and not _last_hint.is_empty(), "HTTP 500 triggers offline tactical fallback")

	# 5. VoiceBridge WAV encoding check
	var frames := PackedVector2Array([Vector2(0.5, -0.5), Vector2(0.0, 0.0), Vector2(-1.0, 1.0)])
	var wav := VoiceBridge.encode_pcm16_wav(frames, 16000)
	_check(wav.size() == 44 + frames.size() * 2, "WAV encoder outputs exact 44-byte header + PCM samples")
	_check(wav.slice(0, 4).get_string_from_ascii() == "RIFF", "WAV starts with RIFF header")
	_check(wav.slice(8, 12).get_string_from_ascii() == "WAVE", "WAV has WAVE marker")

	# 6. Closing AIChat restores slingshot
	chat.get_node("%CloseBtn").pressed.emit()
	await _frames(3)
	_check(not chat.is_open and not chat.get_node("%Card").visible, "CloseBtn closes AIChat")
	_check(game.sling.enabled, "Closing AIChat re-enables slingshot")

	AIManager.set_transport_override(Callable())
	Preferences.master_volume = _saved_volumes[0]
	Preferences.music_volume = _saved_volumes[1]
	Preferences.effects_volume = _saved_volumes[2]
	Preferences.apply_audio()

	print("AI_TEST_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)


func _on_test_response(_pid: int, data: Dictionary) -> void:
	_last_response = data


func _on_test_hint(_pid: int, txt: String) -> void:
	_last_hint = txt


func _frames(count: int) -> void:
	for _i in range(count):
		await tree.process_frame


func _bounds(control: Control, label: String) -> void:
	var rect := control.get_global_rect()
	var viewport := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	_check(rect.size.x > 0.0 and rect.size.y > 0.0 and viewport.encloses(rect), "%s fits within viewport (%s inside %s)" % [label, rect, viewport])


func _check(condition: bool, message: String) -> void:
	checks += 1
	print("CHECK [ai] " + message)
	if not condition:
		failures.append(message)
		push_error("FAIL [ai] " + message)
