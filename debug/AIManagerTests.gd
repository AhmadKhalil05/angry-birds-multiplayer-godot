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
var _response_count := 0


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

	# 2. HUD Coach button opens AIChat, disables slingshot, keeps simulation unpaused, and stays inside viewport
	_check(game.sling.enabled, "Slingshot starts enabled before opening AI chat")
	game.get_node("HUD").get_node("%CoachBtn").pressed.emit()
	await _frames(4)
	_check(chat.is_open and chat.get_node("%Card").visible, "CoachBtn opens AIChat panel")
	_check(not game.sling.enabled, "Opening AIChat locks slingshot aiming/launch")
	_check(not tree.paused, "Opening AIChat keeps game simulation running")
	_bounds(chat.get_node("%Card"), "AIChat card")
	_bounds(game.get_node("HUD").get_node("Root/Top"), "HUD top row with CoachBtn")

	# 3. Mocked HTTP structured JSON response + board-state cache hit & invalidation
	_transport_calls = 0
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		_transport_calls += 1
		return {
			"result": HTTPRequest.RESULT_SUCCESS,
			"code": 200,
			"body": JSON.stringify({
				"reply": "Hit the front wooden pillar to drop the roof onto the pig!",
				"suggested_angle_deg": 28,
				"suggested_power_pct": 88,
				"target_hint": "front wooden pillar",
				"mood": "confident",
			}),
		}
	)

	_last_response = {}
	_last_hint = ""
	_response_count = 0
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
	_check("front wooden pillar" in _last_hint, "EventBus.ai_hint_ready emits reply text")
	_check(chat.get_node("%Messages").get_child_count() == before_msgs + 2, "Chat UI appends user + Red bubbles")

	# Repeat identical prompt -> cache hit
	AIManager.reset_round_budget()
	chat.get_node("%QuickBestBtn").pressed.emit()
	await _frames(4)
	var calls_after_quick := _transport_calls
	chat.get_node("%QuickBestBtn").pressed.emit()
	await _frames(4)
	_check(_transport_calls == calls_after_quick and _last_response.get("source") == "cache", "Repeated prompt hits AIManager cache")

	# Moved or damaged block -> cache MISS (no stale tactical advice)
	var moved_snap := snap.duplicate(true)
	moved_snap["blocks"][0]["x"] = int(moved_snap["blocks"][0]["x"]) + 64
	moved_snap["blocks"][0]["hp_pct"] = 40
	AIManager.reset_round_budget()
	AIManager.ask("What is the best shot right now?", moved_snap, 1)
	await _frames(4)
	_check(_transport_calls == calls_after_quick + 1 and _last_response.get("source") == "llm", "Moved or damaged block invalidates cache")

	# 4. Context isolation across match/level/player & equal per-player budget
	var captured_histories: Array = []
	AIManager.set_transport_override(func(_url: String, body: String) -> Dictionary:
		var req = JSON.parse_string(body)
		captured_histories.append((req.get("history", []) as Array).size())
		return {
			"result": HTTPRequest.RESULT_SUCCESS,
			"code": 200,
			"body": JSON.stringify({"reply": "Aim at the weak wooden beam.", "mood": "confident"}),
		}
	)
	var p1_budget_before := AIManager.get_remaining_budget(1)
	var p2_snap := snap.duplicate(true)
	p2_snap["match_id"] = "match_other"
	p2_snap["player_id"] = 2
	AIManager.ask("Fresh player advice?", p2_snap, 2)
	await _frames(4)
	_check(captured_histories.size() == 1 and int(captured_histories[0]) == 0, "Context switch clears old conversation history")
	_check(AIManager.get_remaining_budget(1) == p1_budget_before and AIManager.get_remaining_budget(2) == AIManager.MAX_REQUESTS_PER_ROUND - 1, "Players have independent equal assistance budgets")

	# 5. Malformed JSON, HTTP 500, timeout, unavailable proxy, and cancellation
	AIManager.clear_cache()
	AIManager.reset_round_budget()
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": HTTPRequest.RESULT_SUCCESS, "code": 200, "body": "{not valid json"}
	)
	AIManager.ask("Malformed test", snap, 1)
	await _frames(4)
	_check(_last_response.get("source") == "fallback" and _is_natural_reply(_last_hint), "Malformed JSON triggers natural offline fallback")

	AIManager.clear_cache()
	AIManager.reset_round_budget()
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": HTTPRequest.RESULT_SUCCESS, "code": 500, "body": "bad gateway"}
	)
	AIManager.ask("HTTP 500 test", snap, 1)
	await _frames(4)
	_check(_last_response.get("source") == "fallback" and _is_natural_reply(_last_hint), "HTTP 500 triggers natural offline fallback")

	AIManager.clear_cache()
	AIManager.reset_round_budget()
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": HTTPRequest.RESULT_TIMEOUT, "code": 0, "body": ""}
	)
	AIManager.ask("Timeout test", snap, 1)
	await _frames(4)
	_check(_last_response.get("source") == "fallback" and _is_natural_reply(_last_hint), "Timeout triggers natural offline fallback")

	AIManager.clear_cache()
	AIManager.reset_round_budget()
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": HTTPRequest.RESULT_CANT_CONNECT, "code": 0, "body": ""}
	)
	AIManager.ask("Unavailable proxy test", snap, 1)
	await _frames(4)
	_check(_last_response.get("source") == "fallback" and _is_natural_reply(_last_hint), "Unavailable proxy triggers natural offline fallback")

	# Mid-flight cancellation must drop deferred response
	AIManager.clear_cache()
	AIManager.reset_round_budget()
	var count_before_cancel := _response_count
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": HTTPRequest.RESULT_SUCCESS, "code": 200, "body": JSON.stringify({"reply": "Stale"})}
	)
	AIManager.ask("Will cancel", snap, 1)
	AIManager.cancel_pending()
	await _frames(4)
	_check(_response_count == count_before_cancel and not AIManager.is_busy(), "Cancellation drops pending reply cleanly")

	# 6. Proxy config file loading for LAN setup
	var cfg := ConfigFile.new()
	var temp_cfg := OS.get_environment("TEMP").path_join("ai_cfg_%d.cfg" % Time.get_ticks_usec())
	if OS.get_environment("TEMP").is_empty():
		temp_cfg = "/tmp/ai_cfg_%d.cfg" % Time.get_ticks_usec()
	cfg.set_value("ai", "proxy_url", "http://192.168.1.50:8787/")
	cfg.set_value("ai", "auth_token", "lan-secret")
	cfg.save(temp_cfg)
	AIManager.load_proxy_config(temp_cfg)
	_check(AIManager.proxy_url == "http://192.168.1.50:8787" and AIManager.auth_token == "lan-secret", "Proxy URL and token load from config file")
	AIManager.set_proxy_config(AIManager.DEFAULT_PROXY_URL, "")
	DirAccess.remove_absolute(temp_cfg)

	# 7. VoiceBonus checks (graceful headless/missing mic & WAV header)
	var vb := VoiceBridge.new()
	add_child(vb)
	_check(not vb.speak("Hello Red"), "VoiceBridge.speak handles headless/missing voices gracefully")
	_check(not vb.start_recording(), "VoiceBridge.start_recording returns false cleanly when unavailable")
	vb.cancel_recording()
	_check(not vb.is_recording, "VoiceBridge.cancel_recording leaves clean state")
	var frames := PackedVector2Array([Vector2(0.5, -0.5), Vector2(0.0, 0.0), Vector2(-1.0, 1.0)])
	var wav := VoiceBridge.encode_pcm16_wav(frames, 16000)
	_check(wav.size() == 44 + frames.size() * 2, "WAV encoder outputs exact 44-byte header + PCM samples")
	_check(wav.slice(0, 4).get_string_from_ascii() == "RIFF", "WAV starts with RIFF header")
	_check(wav.slice(8, 12).get_string_from_ascii() == "WAVE", "WAV has WAVE marker")
	vb.queue_free()

	# 8. Closing AIChat restores slingshot
	chat.get_node("%CloseBtn").pressed.emit()
	await _frames(3)
	_check(not chat.is_open and not chat.get_node("%Card").visible, "CloseBtn closes AIChat")
	_check(game.sling.enabled, "Closing AIChat re-enables slingshot")

	EventBus.ai_response_received.disconnect(_on_test_response)
	EventBus.ai_hint_ready.disconnect(_on_test_hint)
	AIManager.set_transport_override(Callable())
	Preferences.master_volume = _saved_volumes[0]
	Preferences.music_volume = _saved_volumes[1]
	Preferences.effects_volume = _saved_volumes[2]
	Preferences.apply_audio()

	print("AI_TEST_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)


func _is_natural_reply(text: String) -> bool:
	return not text.is_empty() and not ("x=" in text) and not ("y=" in text) and not ("{" in text)


func _on_test_response(_pid: int, data: Dictionary) -> void:
	_last_response = data
	_response_count += 1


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
