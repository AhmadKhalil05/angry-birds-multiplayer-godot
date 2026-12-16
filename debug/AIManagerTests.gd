extends Node
## Headless regression for AIManager, GameSnapshot, VoiceBridge, and AIChat UI.

const GameSnapshot = preload("res://scripts/ai/GameSnapshot.gd")
const VoiceBridge = preload("res://scripts/ai/VoiceBridge.gd")
const CoachPrompts = preload("res://scripts/ai/CoachPrompts.gd")
const LocalModelLoader = preload("res://scripts/ai/LocalModelLoader.gd")
const GameTools = preload("res://scripts/ai/GameTools.gd")

var checks := 0
var failures: Array[String] = []
var tree: SceneTree
var _saved_volumes: Array = []
var _transport_calls := 0
var _last_response: Dictionary = {}
var _last_hint := ""
var _response_count := 0
var _stream_updates: Array[String] = []
var _captured_requests: Array = []
var _saved_cfg_path := ""
var _temp_cfg_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	_saved_volumes = [Preferences.master_volume, Preferences.music_volume, Preferences.effects_volume]
	Preferences.master_volume = 0.0
	Preferences.apply_audio()

	_saved_cfg_path = Preferences.save_path
	var tmp_dir := OS.get_environment("TEMP")
	if tmp_dir.is_empty():
		tmp_dir = "/tmp"
	_temp_cfg_path = tmp_dir.path_join("ab_ai_prefs_%d.cfg" % Time.get_ticks_usec())
	Preferences.save_path = _temp_cfg_path
	Preferences.assistant_bird = "red"
	Preferences.assistant_voice = "match_bird"
	Preferences.apply_bird_to_slingshot = false
	Preferences.assistant_muted = false
	Preferences.assistant_tts = true

	AIManager.clear_cache()
	AIManager.clear_history()
	AIManager.reset_round_budget()
	GameState.current_level_path = "res://scenes/game/levels/Level01.tscn"

	_transport_calls = 0
	_captured_requests.clear()
	AIManager.set_transport_override(func(_url: String, body: String) -> Dictionary:
		_transport_calls += 1
		var req = JSON.parse_string(body)
		if req is Dictionary:
			_captured_requests.append(req)
		return {
			"result": HTTPRequest.RESULT_SUCCESS,
			"code": 200,
			"body": JSON.stringify({
				"reply": "Welcome to Outpost! Drag the slingshot to aim and topple the wooden tower.",
				"suggested_angle_deg": 28,
				"suggested_power_pct": 88,
				"target_hint": "front wooden pillar",
				"mood": "confident",
			}),
		}
	)
	EventBus.ai_response_updated.connect(_on_test_stream_update)
	EventBus.ai_response_received.connect(_on_test_response)
	EventBus.ai_hint_ready.connect(_on_test_hint)

	tree.current_scene = null
	tree.change_scene_to_file("res://scenes/game/Game.tscn")
	await _frames(15)

	var game := tree.current_scene
	_check(is_instance_valid(game) and game.scene_file_path == "res://scenes/game/Game.tscn", "Game scene opens")
	var chat := game.get_node_or_null("AIChat")
	_check(is_instance_valid(chat), "AIChat node is instanced in Game.tscn")

	# 0. Round-start LLM greeting flow (runs non-blocking with toast while slingshot stays free)
	_check(
		_captured_requests.size() >= 1 and str(_captured_requests[0].get("mode", "")) == "greeting",
		"Round start triggers LLM greeting flow"
	)
	_check(
		str(_last_response.get("mode", "")) == "greeting" and str(_last_response.get("source", "")) == "llm",
		"Greeting receives live mocked LLM response"
	)
	_check(
		chat.get_node("%ToastCard").visible and not chat.is_open,
		"Greeting shows non-blocking toast while AIChat drawer stays closed"
	)
	_check(
		chat.get_node("%Messages").get_child_count() >= 1,
		"Greeting appends companion bubble to chat history"
	)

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
	_check(not chat.get_node("%ToastCard").visible, "Opening AIChat hides preview toast")
	_check(not game.sling.enabled, "Opening AIChat locks slingshot aiming/launch")
	_check(not tree.paused, "Opening AIChat keeps game simulation running")
	_bounds(chat.get_node("%Card"), "AIChat card")
	_bounds(game.get_node("HUD").get_node("Root/Top"), "HUD top row with CoachBtn")

	# 3. Mocked local NobodyWho streaming response + board-state cache hit & invalidation
	AIManager.clear_cache()
	AIManager.reset_round_budget()
	_transport_calls = 0
	_captured_requests.clear()
	AIManager.set_transport_override(func(_url: String, body: String) -> Dictionary:
		_transport_calls += 1
		var req = JSON.parse_string(body)
		if req is Dictionary:
			_captured_requests.append(req)
		return {
			"result": 0,
			"code": 200,
			"chunks": [
				"<think>checking tower</think>",
				"Hit the front wooden pillar ",
				"to drop the roof onto the pig!",
			],
		}
	)

	_last_response = {}
	_last_hint = ""
	_response_count = 0
	_stream_updates.clear()

	var before_msgs := chat.get_node("%Messages").get_child_count()
	chat.get_node("%InputEdit").text = "Where should I aim?"
	chat.get_node("%SendBtn").pressed.emit()
	await _frames(8)

	_check(_transport_calls == 1, "First question triggers mocked NobodyWho backend")
	_check(_stream_updates.size() >= 2, "Streaming emits progressive token updates via ai_response_updated")
	_check(_last_response.get("source") == "llm", "Local LLM response completes cleanly")
	_check(not ("<think>" in _last_hint) and "front wooden pillar" in _last_hint, "Think tags stripped and natural tactical reply emitted")
	_check(chat.get_node("%Messages").get_child_count() == before_msgs + 2, "Chat UI streams into one Red bubble (no duplicates)")

	chat.get_node("%InputEdit").text = "Can I try a higher angle?"
	var count_after_reply: int = chat.get_node("%Messages").get_child_count()
	chat.get_node("%SendBtn").pressed.emit()
	_check(chat.get_node("%InputEdit").text == "Can I try a higher angle?" and chat.get_node("%Messages").get_child_count() == count_after_reply, "Cooldown preserves an unsent draft")
	AIManager.reset_round_budget()
	AIManager.request_greeting(snap, 1)
	chat.get_node("%SendBtn").pressed.emit()
	await _frames(4)
	_check(_last_response.get("mode") == "chat" and chat.get_node("%InputEdit").text == "", "A typed question preempts an automatic greeting")
	var score_snap := snap.duplicate(true)
	score_snap["score"] = int(score_snap.get("score", 0)) + 100
	_check(AIManager._make_cache_key(snap, "Score?", 1, "red", "chat") != AIManager._make_cache_key(score_snap, "Score?", 1, "red", "chat"), "Score changes invalidate cached replies")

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

	# 5. Pure local error handling: invalid output, missing model, and cancellation
	AIManager.clear_cache()
	AIManager.reset_round_budget()
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": 0, "code": 200, "body": "{not valid json"}
	)
	AIManager.ask("Malformed test", snap, 1)
	await _frames(4)
	_check(_last_response.get("source") == "error" and _is_natural_reply(str(_last_response.get("reply", ""))), "Malformed payload emits non-blocking error notice")

	AIManager.clear_cache()
	AIManager.reset_round_budget()
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": 1, "code": 503, "error": "Local AI model is missing or unreadable."}
	)
	var before_offline := _response_count
	AIManager.request_greeting(snap, 1)
	await _frames(4)
	_check(_response_count == before_offline and not chat.get_node("%ToastCard").visible, "Missing local model never interrupts gameplay")
	AIManager.ask("Unavailable model test", snap, 1)
	await _frames(4)
	_check(_last_response.get("source") == "error" and _is_natural_reply(str(_last_response.get("reply", ""))), "Unavailable local model emits non-blocking error notice")

	# Mid-flight cancellation must drop deferred/streaming response
	AIManager.clear_cache()
	AIManager.reset_round_budget()
	var count_before_cancel := _response_count
	AIManager.set_transport_override(func(_url: String, _body: String) -> Dictionary:
		return {"result": 0, "code": 200, "body": JSON.stringify({"reply": "Stale"})}
	)
	AIManager.ask("Will cancel", snap, 1)
	AIManager.cancel_pending()
	await _frames(4)
	_check(_response_count == count_before_cancel and not AIManager.is_busy(), "Cancellation drops pending reply cleanly")

	AIManager.reset_round_budget()
	AIManager.ask("Taking too long", snap, 1)
	AIManager._reply_deadline = Time.get_ticks_msec() - 1
	AIManager._process(0.0)
	await _frames(3)
	_check(not AIManager.is_busy() and _last_response.source == "error", "timeout releases input and rejects the late stream")
	_check(_response_count == count_before_cancel + 1, "one timeout yields one notice")

	# 6. CoachPrompts, GameTools & LocalModelLoader sidecar-to-user:// + chat_template validation
	var sys_prompt := CoachPrompts.build_system_prompt("black", "chat", true)
	_check("STRICT SCOPE RULE" in sys_prompt and "Bomb" in sys_prompt and "HIDDEN" in sys_prompt, "Context-locked system prompt includes persona, guardrail, and HIDDEN rule")
	var tools := GameTools.new()
	tools.set_snapshot_provider(func() -> Dictionary: return snap)
	var live_json := tools.get_live_game_state()
	var shot_json := tools.analyze_best_shot()
	_check("Outpost" in live_json and "angle_band" in shot_json and not ("x=" in shot_json), "GameTools returns live state and tactical shot bands")
	var outpost := snap.duplicate(true)
	outpost["blocks"] = [
		{"mat":"WOOD", "x":828, "y":568, "w":24, "h":112},
		{"mat":"WOOD", "x":932, "y":568, "w":24, "h":112}]
	tools.set_snapshot_provider(func() -> Dictionary: return outpost)
	_check(tools.analyze_best_shot().contains("front wood pillar"), "Outpost points to the nearer of two pillars")
	for syntax in ['<too', '<tool> {"name":"get_live_game_state","arguments":{}}</tool>', '{"name":"get_available_cards"}', '{"reply":']:
		_check(CoachPrompts.clean_reply(syntax).is_empty(), "tool syntax is never displayed or spoken")
	_check(CoachPrompts.clean_reply('{"reply":"Aim low!"}') == "Aim low!", "a well-formed reply is readable")
	var hidden_snap := snap.duplicate(true)
	hidden_snap["blocks"] = [{"mat": "HIDDEN", "x": 828, "y": 568, "w": 22, "h": 80, "hp_pct": 50}]
	tools.set_snapshot_provider(func() -> Dictionary: return hidden_snap)
	var hidden_shot := tools.analyze_best_shot()
	_check("cracked hidden" in hidden_shot and not ("wood" in hidden_shot.to_lower()), "GameTools honors online HIDDEN block masking")

	var tmp_root := OS.get_environment("TEMP")
	if tmp_root.is_empty():
		tmp_root = "/tmp"
	var fake_bad := tmp_root.path_join("bad_%d.gguf" % Time.get_ticks_usec())
	var fb := FileAccess.open(fake_bad, FileAccess.WRITE)
	fb.store_string("NOTGGUF")
	fb.close()
	_check(not LocalModelLoader.is_valid_gguf(fake_bad, 4, false), "LocalModelLoader rejects invalid GGUF magic header")
	DirAccess.remove_absolute(fake_bad)

	var fake_src := tmp_root.path_join("src_%d.gguf" % Time.get_ticks_usec())
	var fake_dst := tmp_root.path_join("dst_%d.gguf" % Time.get_ticks_usec())
	var fw := FileAccess.open(fake_src, FileAccess.WRITE)
	fw.store_buffer("GGUF".to_ascii_buffer())
	fw.store_32(3)  # GGUF v3
	fw.store_64(0)  # tensor_count
	fw.store_64(1)  # kv_count
	var k_bytes := "tokenizer.chat_template".to_ascii_buffer()
	fw.store_64(k_bytes.size())
	fw.store_buffer(k_bytes)
	fw.store_32(8)  # STRING type
	var v_bytes := "{% if tools %}{{ messages }}{% endif %}".to_ascii_buffer()
	fw.store_64(v_bytes.size())
	fw.store_buffer(v_bytes)
	fw.store_buffer(PackedByteArray(range(128)))
	fw.close()
	_check(not LocalModelLoader.is_valid_gguf(fake_src, 512, true), "LocalModelLoader enforces minimum GGUF size threshold")
	var copy_err := LocalModelLoader.copy_to_user_atomic(fake_src, fake_dst, Callable(), 64, true)
	_check(copy_err == OK and LocalModelLoader.is_valid_gguf(fake_dst, 64, true), "LocalModelLoader copies GGUF sidecar atomically and verifies tokenizer.chat_template")
	DirAccess.remove_absolute(fake_src)
	DirAccess.remove_absolute(fake_dst)

	# 7. VoiceBonus checks (graceful headless/missing mic & WAV header)
	var vb := VoiceBridge.new()
	add_child(vb)
	_check(vb.next_chunk("Pull 2.", false) == "", "a decimal may still arrive")
	_check(vb.next_chunk("Pull 2.5 units. Now", false) == "Pull 2.5 units.", "voice starts before the last word")
	_check(vb.next_chunk("Pull 2.5 units. Now aim!", false) == "", "incomplete sentence waits")
	_check(vb.next_chunk("Pull 2.5 units. Now aim!", true) == "Now aim!", "final audio excludes replayed text")
	_check(vb.next_chunk("Pull 2.5 units. Now aim!", true).is_empty(), "repeated completion is silent")
	vb.stop_speaking()
	_check(vb.next_chunk("Next tip.", true) == "Next tip.", "cancellation clears the previous voice queue")
	vb.stop_speaking()
	_check(not vb.speak("Hello Red"), "VoiceBridge.speak handles headless/missing voices gracefully")
	_check(not vb.start_recording(), "VoiceBridge.start_recording returns false cleanly when unavailable")
	vb.cancel_recording()
	_check(not vb.is_recording, "VoiceBridge.cancel_recording leaves clean state")
	var frames := PackedVector2Array([Vector2(0.5, -0.5), Vector2(0.0, 0.0), Vector2(-1.0, 1.0)])
	var wav := VoiceBridge.encode_pcm16_wav(frames, 16000)
	_check(wav.size() == 44 + frames.size() * 2, "WAV encoder outputs exact 44-byte header + PCM samples")
	_check(wav.slice(0, 4).get_string_from_ascii() == "RIFF", "WAV starts with RIFF header")
	_check(wav.slice(8, 12).get_string_from_ascii() == "WAVE", "WAV has WAVE marker")
	var red_prof: Dictionary = vb.get_voice_profile("red", "match_bird")
	var black_prof: Dictionary = vb.get_voice_profile("black", "match_bird")
	var blue_prof: Dictionary = vb.get_voice_profile("blue", "match_bird")
	_check(float(black_prof.get("pitch", 1.0)) < float(red_prof.get("pitch", 1.0)) and float(blue_prof.get("pitch", 1.0)) > float(red_prof.get("pitch", 1.0)), "VoiceBridge exposes distinct per-bird pitch profiles")
	vb.queue_free()

	# 8. Closing AIChat restores slingshot + Mute toggle stops AI without pausing
	chat.get_node("%CloseBtn").pressed.emit()
	await _frames(3)
	_check(not chat.is_open and not chat.get_node("%Card").visible, "CloseBtn closes AIChat")
	_check(game.sling.enabled, "Closing AIChat re-enables slingshot")

	# 9. Discrete events (shot_settled, player_idle, round_won, round_lost) + Mute button
	_transport_calls = 0
	_captured_requests.clear()
	AIManager.clear_cache()
	AIManager.reset_round_budget()
	AIManager.set_transport_override(func(_url: String, body: String) -> Dictionary:
		_transport_calls += 1
		var req = JSON.parse_string(body)
		if req is Dictionary:
			_captured_requests.append(req)
		return {
			"result": HTTPRequest.RESULT_SUCCESS,
			"code": 200,
			"body": JSON.stringify({"reply": "Nice aim—aim just beneath the beam!", "mood": "confident"}),
		}
	)
	AIManager._last_event_msec_by_player.clear()
	game._trigger_shot_settled(1)
	await _frames(4)
	_check(_transport_calls == 1 and str(_captured_requests[0].get("mode", "")) == "event", "shot_settled triggers discrete event LLM call")

	AIManager._last_event_msec_by_player.clear()
	game._idle_hint_sent = false
	game._on_idle_timeout()
	await _frames(4)
	_check(_transport_calls == 2 and int(_captured_requests[1].get("event_details", {}).get("idle_seconds", 0)) == int(game.IDLE_HINT_SECONDS), "12s idle timeout triggers player_idle LLM event")

	AIManager._last_event_msec_by_player.clear()
	game._trigger_companion_event("round_won", {"won": true, "score": 1500}, 1)
	await _frames(4)
	_check(_transport_calls == 3 and "round_won" in str(_captured_requests[2].get("question", "")), "round_won event reaches LLM backend")

	# Mute toggle via %MuteBtn stops triggers without pausing the match
	chat.get_node("%MuteBtn").button_pressed = true
	await _frames(2)
	_check(Preferences.assistant_muted and not tree.paused, "Mute toggle mutes companion without pausing match")
	var calls_while_muted := _transport_calls
	AIManager.request_greeting(snap, 1)
	AIManager.trigger_event("round_lost", {"won": false}, snap, 1)
	await _frames(3)
	_check(_transport_calls == calls_while_muted, "Muted companion blocks automatic greeting and event requests")
	chat.get_node("%MuteBtn").button_pressed = false
	await _frames(2)
	_check(not Preferences.assistant_muted, "Unmuting %MuteBtn restores assistant state")

	# 10. Bird selection in Preferences & Settings UI + optional slingshot bird visual swap
	Preferences.set_assistant_bird("yellow")
	Preferences.set_apply_bird_to_slingshot(true)
	await _frames(3)
	_check("CHUCK COACH" in chat.get_node("%Title").text, "AIChat header updates dynamically for selected bird (Chuck)")
	var bird_tex: Texture2D = game.active_bird.get_node("Sprite2D").texture
	_check(bird_tex != null and "yellow" in bird_tex.resource_path, "Single-player slingshot bird swaps when apply_bird_to_slingshot is enabled")

	EventBus.ai_response_updated.disconnect(_on_test_stream_update)
	EventBus.ai_response_received.disconnect(_on_test_response)
	EventBus.ai_hint_ready.disconnect(_on_test_hint)

	tree.change_scene_to_file("res://scenes/ui/Settings.tscn")
	await _frames(30)
	var settings := tree.current_scene
	_check(is_instance_valid(settings) and settings.get_node("%BirdSelect").item_count == 5, "Settings offers all 5 bird characters (red..white)")
	_check(settings.get_node("%VoiceSelect").item_count >= 6, "Settings offers multiple AI voice sound sets")
	settings.get_node("%BirdSelect").select(3)
	settings.get_node("%BirdSelect").item_selected.emit(3)
	settings.get_node("%VoiceSelect").select(2)
	settings.get_node("%VoiceSelect").item_selected.emit(2)
	settings.get_node("%SlingshotBirdCheck").toggled.emit(false)
	await _frames(2)
	_check(Preferences.assistant_bird == "black" and Preferences.assistant_voice == "deep_bass" and not Preferences.apply_bird_to_slingshot, "Settings companion, voice set, and slingshot toggle update Preferences")
	var vb_voice := VoiceBridge.new()
	var bass_prof: Dictionary = vb_voice.get_voice_profile("red", "deep_bass")
	var crisp_prof: Dictionary = vb_voice.get_voice_profile("red", "crisp_alto")
	_check(float(bass_prof.get("pitch", 1.0)) < float(crisp_prof.get("pitch", 1.0)) and str(bass_prof.get("chime", "")) != str(crisp_prof.get("chime", "")), "Voice presets customize both pitch/rate and chime sound set")
	vb_voice.free()
	var settings_panel: Control = settings.get_node("Panel")
	var settings_vbox: Control = settings.get_node("VBox")
	_bounds(settings_panel, "Settings panel")
	_bounds(settings_vbox, "Settings VBox")
	var panel_rect := settings_panel.get_global_rect()
	var vbox_rect := settings_vbox.get_global_rect()
	var left_pad := vbox_rect.position.x - panel_rect.position.x
	var right_pad := (panel_rect.position.x + panel_rect.size.x) - (vbox_rect.position.x + vbox_rect.size.x)
	_check(absf(left_pad - right_pad) < 2.0 and left_pad >= 24.0 and right_pad >= 24.0, "Settings panel has symmetric left/right padding around VBox (L=%.1f, R=%.1f)" % [left_pad, right_pad])
	_check(panel_rect.size.x <= 960.0 and panel_rect.size.y <= 540.0, "Settings panel fits inside 960x540 minimum viewport (%s)" % [panel_rect.size])

	AIManager.set_transport_override(Callable())
	Preferences.save_path = _saved_cfg_path
	Preferences.load_settings()
	if FileAccess.file_exists(_temp_cfg_path):
		DirAccess.remove_absolute(_temp_cfg_path)
	Preferences.master_volume = _saved_volumes[0]
	Preferences.music_volume = _saved_volumes[1]
	Preferences.effects_volume = _saved_volumes[2]
	Preferences.apply_audio()

	print("AI_TEST_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)


func _is_natural_reply(text: String) -> bool:
	return not text.is_empty() and not ("x=" in text) and not ("y=" in text) and not ("{" in text)


func _on_test_stream_update(_pid: int, partial: String, _mode: String, _persona: String) -> void:
	_stream_updates.append(partial)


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
