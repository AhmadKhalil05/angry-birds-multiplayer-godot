extends Node
## Global AI Companion manager (Autoload: "AIManager").
## Runs completely offline on-device via NobodyWho (GGUF + llama.cpp Vulkan/Metal)
## with streaming token updates, native tool calling, per-player budgets,
## board-state caching, and context isolation across matches/levels/players.

const CoachPrompts = preload("res://scripts/ai/CoachPrompts.gd")
const LocalModelLoader = preload("res://scripts/ai/LocalModelLoader.gd")
const GameTools = preload("res://scripts/ai/GameTools.gd")

const MIN_COOLDOWN_SEC := 2.0
const MIN_EVENT_COOLDOWN_SEC := 4.0
const MAX_REQUESTS_PER_ROUND := 16
const MAX_CACHE_ENTRIES := 64
const MAX_HISTORY := 4
const CONTEXT_SIZE := 2048
const MAX_STREAM_TOKENS := 160
const REPLY_TIMEOUT_MS := 90000
var _reply_deadline := 0
const TEMPERATURE := 0.4

var last_source := "ready"
var model_name := LocalModelLoader.DEFAULT_MODEL_FILENAME
var resolved_model_path := ""
var last_load_ms := 0
var last_ttft_ms := 0
var last_total_ms := 0

var _tools: GameTools
var _use_gpu := DisplayServer.get_name() != "headless" and OS.get_environment("AB_AI_CPU") != "1"
var _nw_model: Variant = null
var _nw_chat: Variant = null
var _nw_tools: Array = []
# Small models can echo a tool request instead of executing it. By default
# provide the same read-only state and tactical analysis directly in the prompt.
var _native_tools := OS.get_environment("AB_AI_NATIVE_TOOLS") == "1"
var _model_loading := false
var _copy_thread: Thread = null
var _copy_pct := -1
var _copy_done := false
var _copy_err: Error = OK
var _copy_dest := ""

var _pending := false
var _request_generation := 0
var _pending_generation := 0
var _pending_player_id := 1
var _pending_question := ""
var _pending_mode := "chat"
var _pending_persona := "red"
var _pending_snapshot: Dictionary = {}
var _pending_cache_key := ""
var _pending_event_details: Dictionary = {}
var _active_context := ""
var _active_chat_key := ""
var _last_request_msec_by_player: Dictionary = {}
var _last_event_msec_by_player: Dictionary = {}
var _round_requests_by_player: Dictionary = {}
var _cache: Dictionary = {}
var _cache_order: Array[String] = []
var _history: Array = []
var _transport_override: Callable = Callable()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	model_name = LocalModelLoader.get_configured_filename()
	_tools = GameTools.new()
	Preferences.assistant_settings_changed.connect(_on_preferences_changed)


func _process(_delta: float) -> void:
	if _pending and Time.get_ticks_msec() >= _reply_deadline:
		var mode := _pending_mode
		var player := _pending_player_id
		cancel_pending()
		_emit_error(player, mode, "The Coach took too long. Try another question or continue playing.")


func _exit_tree() -> void:
	cancel_pending()
	if _copy_thread != null and _copy_thread.is_started():
		_copy_thread.wait_to_finish()


func set_transport_override(handler: Callable) -> void:
	## Deterministic hook used by headless unit tests to simulate streaming/errors without a 2.5 GB GGUF.
	_transport_override = handler


func clear_history() -> void:
	_history.clear()
	clear_cache()
	_active_chat_key = ""


func reset_round_budget() -> void:
	_round_requests_by_player.clear()
	_last_request_msec_by_player.clear()
	_last_event_msec_by_player.clear()


func get_remaining_budget(player_id: int = 1) -> int:
	return maxi(0, MAX_REQUESTS_PER_ROUND - int(_round_requests_by_player.get(player_id, 0)))


func clear_cache() -> void:
	_cache.clear()
	_cache_order.clear()


func cancel_pending() -> void:
	_request_generation += 1
	if _pending:
		_pending = false
		_active_chat_key = ""
		EventBus.ai_reply_cancelled.emit()
		if is_instance_valid(_nw_chat) and _nw_chat.has_method("stop_generation"):
			_nw_chat.stop_generation()
		EventBus.ai_status_changed.emit(false, "Muted" if Preferences.assistant_muted else "Ready")


func cancel_transcription() -> void:
	pass


func is_busy() -> bool:
	return _pending


func chat_is_busy() -> bool:
	return _pending and _pending_mode == "chat"


func _on_preferences_changed() -> void:
	if Preferences.assistant_muted:
		cancel_pending()


func warm_up() -> void:
	## Starts asynchronous first-run model copy & worker initialization in the background.
	if OS.get_environment("AB_AI_DISABLED") == "1":
		return
	if Preferences.assistant_muted or _transport_override.is_valid():
		return
	if is_instance_valid(_nw_model) or _model_loading:
		return
	_ensure_model_ready()


func request_greeting(snapshot: Dictionary, player_id: int = 1) -> void:
	if Preferences.assistant_muted or (OS.get_environment("AB_AI_DISABLED") == "1" and not _transport_override.is_valid()):
		return
	var prompt := "Greet the player, briefly explain how to aim and shoot, and report the level status."
	_dispatch_llm(prompt, snapshot, player_id, "greeting", {})


func trigger_event(event_name: String, details: Dictionary, snapshot: Dictionary, player_id: int = 1) -> void:
	if Preferences.assistant_muted or (OS.get_environment("AB_AI_DISABLED") == "1" and not _transport_override.is_valid()):
		return
	var is_end_event := event_name in ["round_won", "round_lost", "round_draw"]
	if is_end_event and _pending:
		cancel_pending()
	if _pending:
		return
	var now_msec := Time.get_ticks_msec()
	var last_ev := int(_last_event_msec_by_player.get(player_id, -10000))
	if not is_end_event and (now_msec - last_ev) < int(MIN_EVENT_COOLDOWN_SEC * 1000.0):
		return
	_last_event_msec_by_player[player_id] = now_msec
	var prompt := "React briefly to game event: %s." % event_name
	_dispatch_llm(prompt, snapshot, player_id, "event", details)


func can_submit_chat(question: String, snapshot: Dictionary, player_id: int) -> bool:
	if chat_is_busy():
		EventBus.ai_status_changed.emit(true, "Thinking...")
		return false
	var last := int(_last_request_msec_by_player.get(player_id, -10000))
	if Time.get_ticks_msec() - last < int(MIN_COOLDOWN_SEC * 1000.0):
		var key := _make_cache_key(snapshot, question, player_id, Preferences.assistant_bird, "chat")
		if not _cache.has(key):
			EventBus.ai_status_changed.emit(false, "Try again in a moment")
			return false
	return true


func ask(question: String, snapshot: Dictionary, player_id: int = 1) -> void:
	if Preferences.assistant_muted:
		EventBus.ai_status_changed.emit(false, "Muted")
		EventBus.ai_response_received.emit(player_id, {
			"reply": "I'm muted right now. Unmute me if you want advice!",
			"mood": "cautious",
			"source": "muted",
			"mode": "chat",
			"persona": Preferences.assistant_bird,
		})
		return
	# Direct player questions supersede automatic background event reactions.
	if _pending and _pending_mode != "chat":
		cancel_pending()
	_dispatch_llm(question, snapshot, player_id, "chat", {})


func _dispatch_llm(question: String, snapshot: Dictionary, player_id: int, mode: String, event_details: Dictionary) -> void:
	var clean_q := question.strip_edges().left(300)
	if clean_q.is_empty():
		clean_q = "Give me a quick tactical tip for this level."

	var persona := Preferences.assistant_bird
	# Isolate conversation history across different matches, levels, players, and bird personas.
	var ctx := "%s|%s|%d|%s" % [
		str(snapshot.get("match_id", "")),
		str(snapshot.get("level_path", snapshot.get("level_title", ""))),
		player_id,
		persona,
	]
	if ctx != _active_context:
		_active_context = ctx
		cancel_pending()
		clear_history()

	var cache_key := _make_cache_key(snapshot, clean_q, player_id, persona, mode)
	if mode == "chat" and _cache.has(cache_key):
		var cached: Dictionary = _cache[cache_key].duplicate(true)
		cached["source"] = "cache"
		cached["mode"] = mode
		cached["persona"] = persona
		_emit_success(player_id, clean_q, cached, "Cached")
		return

	if _pending:
		if mode == "chat":
			EventBus.ai_status_changed.emit(true, "Thinking...")
		return

	var now_msec := Time.get_ticks_msec()
	var last_msec := int(_last_request_msec_by_player.get(player_id, -10000))
	if mode == "chat" and (now_msec - last_msec) < int(MIN_COOLDOWN_SEC * 1000.0):
		EventBus.ai_status_changed.emit(false, "Hold on a second...")
		return

	var used := int(_round_requests_by_player.get(player_id, 0))
	if used >= MAX_REQUESTS_PER_ROUND:
		if mode == "chat":
			_emit_error(player_id, mode, "That's my limit for this round—you've got this!")
		return

	_reply_deadline = now_msec + REPLY_TIMEOUT_MS
	_pending = true
	_request_generation += 1
	_pending_generation = _request_generation
	_pending_player_id = player_id
	_pending_question = clean_q
	_pending_mode = mode
	_pending_persona = persona
	_pending_snapshot = snapshot.duplicate(true)
	_pending_cache_key = cache_key
	_pending_event_details = event_details.duplicate(true)
	if mode == "chat":
		_last_request_msec_by_player[player_id] = now_msec
	_round_requests_by_player[player_id] = used + 1
	EventBus.ai_status_changed.emit(true, "Thinking...")

	if _transport_override.is_valid():
		_tools.set_snapshot_provider(func() -> Dictionary: return _pending_snapshot)
		var req_payload := {
			"snapshot": _pending_snapshot,
			"question": clean_q,
			"history": _history,
			"persona": persona,
			"mode": mode,
		}
		if not event_details.is_empty():
			req_payload["event_details"] = event_details
		var response = _transport_override.call("local://nobodywho", JSON.stringify(req_payload))
		_handle_mock_response.call_deferred(_pending_generation, response)
		return

	_run_local_generation(_pending_generation)


func _run_local_generation(gen: int) -> void:
	if not is_instance_valid(_nw_model):
		var ready := await _ensure_model_ready()
		if gen != _request_generation or not _pending:
			return
		if not ready:
			_pending = false
			_emit_error(
				_pending_player_id,
				_pending_mode,
				"Local AI model (%s) is missing or corrupted. Place it in user://models/ or models/." % model_name
			)
			return

	var persona := _pending_persona
	var mode := _pending_mode
	var sys_prompt := CoachPrompts.build_system_prompt(persona, mode, _native_tools)
	var chat_key := "%s|%s|%s" % [_active_context, persona, mode]

	if not is_instance_valid(_nw_chat):
		var ok := await _create_nobodywho_chat(sys_prompt, gen)
		if not ok and _use_gpu and gen == _request_generation:
			_use_gpu = false
			_nw_model = null
			if await _ensure_model_ready() and gen == _request_generation:
				ok = await _create_nobodywho_chat(sys_prompt, gen)
		if gen != _request_generation or not _pending:
			return
		if not ok:
			_pending = false
			_emit_error(_pending_player_id, _pending_mode, "Failed to initialize local AI companion.")
			return
		_active_chat_key = chat_key
	elif _active_chat_key != chat_key:
		await _nw_chat.reset_chat(sys_prompt, _nw_tools)
		if gen != _request_generation or not _pending: return
		_active_chat_key = chat_key

	_tools.set_snapshot_provider(func() -> Dictionary: return _pending_snapshot)
	var user_prompt := CoachPrompts.build_user_prompt(_pending_question, _pending_snapshot, _pending_event_details)

	var t_start := Time.get_ticks_msec()
	last_ttft_ms = 0
	var stream = _nw_chat.ask(user_prompt)
	if not (stream is Object) or not stream.has_method("next_token"):
		_pending = false
		_emit_error(_pending_player_id, _pending_mode, "Local AI companion did not return a valid token stream.")
		return

	var raw_acc := ""
	var token_count := 0
	var last_emitted := ""
	while true:
		if gen != _request_generation or Preferences.assistant_muted:
			return
		var tok = await stream.next_token()
		if gen != _request_generation or Preferences.assistant_muted:
			return
		if tok == null or (tok is String and tok.is_empty()):
			break
		if last_ttft_ms == 0:
			last_ttft_ms = Time.get_ticks_msec() - t_start
		raw_acc += str(tok)
		token_count += 1
		var visible_partial := CoachPrompts.clean_reply(raw_acc)
		if not visible_partial.is_empty() and visible_partial != last_emitted:
			last_emitted = visible_partial
			EventBus.ai_response_updated.emit(_pending_player_id, visible_partial, _pending_mode, _pending_persona)
		if token_count >= MAX_STREAM_TOKENS:
			if _nw_chat.has_method("stop_generation"):
				_nw_chat.stop_generation()
			break

	last_total_ms = Time.get_ticks_msec() - t_start
	if not _pending or gen != _request_generation:
		return
	_pending = false

	var cleaned := CoachPrompts.clean_reply(raw_acc)
	if cleaned.is_empty():
		_emit_error(_pending_player_id, _pending_mode, "The companion had nothing to say. Try asking again.")
		return

	var data := {
		"reply": cleaned,
		"mood": "confident",
		"source": "llm",
		"mode": _pending_mode,
		"persona": _pending_persona,
		"ttft_ms": last_ttft_ms,
		"total_ms": last_total_ms,
	}
	if _pending_mode == "chat":
		_store_cache(_pending_cache_key, data)
	_emit_success(_pending_player_id, _pending_question, data, "Ready (Local)")


func _ensure_model_ready() -> bool:
	if is_instance_valid(_nw_model):
		return true
	if _model_loading:
		while _model_loading:
			await get_tree().process_frame
		return is_instance_valid(_nw_model)

	if OS.get_environment("AB_AI_DISABLED") == "1":
		return false

	_model_loading = true
	if not ClassDB.class_exists(&"NobodyWhoModel"):
		_model_loading = false
		return false

	var lookup := LocalModelLoader.resolve_ready_model_path(model_name)
	var status := str(lookup.get("status", "missing"))
	var target_path := str(lookup.get("path", ""))

	if status == "needs_copy":
		var src := str(lookup.get("source_path", ""))
		var dst := str(lookup.get("dest_path", ""))
		EventBus.ai_status_changed.emit(true, "Copying AI model (0%)...")
		_copy_pct = 0
		_copy_done = false
		_copy_err = OK
		_copy_dest = dst
		_copy_thread = Thread.new()
		var started := _copy_thread.start(func():
			_copy_err = LocalModelLoader.copy_to_user_atomic(src, dst, func(pct: int, _copied: int, _total: int):
				_copy_pct = pct
			)
			_copy_done = true
		)
		if started != OK:
			_copy_thread = null
			_model_loading = false
			return false
		var shown_pct := -1
		while not _copy_done:
			if _copy_pct != shown_pct:
				shown_pct = _copy_pct
				EventBus.ai_status_changed.emit(true, "Copying AI model (%d%%)..." % shown_pct)
			await get_tree().process_frame
		_copy_thread.wait_to_finish()
		_copy_thread = null
		if _copy_err != OK:
			_model_loading = false
			return false
		target_path = dst
	elif status != "ready":
		_model_loading = false
		return false

	resolved_model_path = target_path
	EventBus.ai_status_changed.emit(true, "Loading local AI...")
	var t0 := Time.get_ticks_msec()
	var task = ClassDB.class_call_static(&"NobodyWhoModel", &"create", target_path, {"use_gpu": _use_gpu})
	var created = await task
	if not is_instance_valid(created) and _use_gpu:
		_use_gpu = false
		var cpu_task = ClassDB.class_call_static(&"NobodyWhoModel", &"create", target_path, {"use_gpu": false})
		created = await cpu_task
	last_load_ms = Time.get_ticks_msec() - t0
	_nw_model = created
	_model_loading = false
	if is_instance_valid(_nw_model):
		EventBus.ai_status_changed.emit(_pending, "Thinking..." if _pending else ("Muted" if Preferences.assistant_muted else "Ready (Local)"))
		return true
	return false


func _create_nobodywho_chat(system_prompt: String, gen: int) -> bool:
	if not is_instance_valid(_nw_model) or not ClassDB.class_exists(&"NobodyWhoChat"):
		return false
	_nw_tools = _tools.build_nobodywho_tools() if _native_tools else []
	var sampler = ClassDB.class_call_static(&"NobodyWhoSamplerPresets", &"temperature", TEMPERATURE)
	var cfg := {
		"system_prompt": system_prompt,
		"n_ctx": CONTEXT_SIZE,
		"use_gpu": _use_gpu,
		"sampler": sampler,
		"template_variables": {"enable_thinking": false},
		"tools": _nw_tools,
	}
	var task = ClassDB.class_call_static(&"NobodyWhoChat", &"create", _nw_model, cfg)
	var created = await task
	if gen != _request_generation: return false
	_nw_chat = created
	return is_instance_valid(_nw_chat)


func _handle_mock_response(gen: int, response: Variant) -> void:
	if not _pending or gen != _request_generation:
		return
	if Preferences.assistant_muted:
		_pending = false
		EventBus.ai_status_changed.emit(false, "Muted")
		return

	if response is Dictionary:
		var code := int(response.get("code", 200))
		var result_code := int(response.get("result", 0))
		if response.has("chunks") and response["chunks"] is Array:
			var acc := ""
			for chunk in (response["chunks"] as Array):
				acc += str(chunk)
				var vis := CoachPrompts.clean_reply(acc)
				if not vis.is_empty():
					EventBus.ai_response_updated.emit(_pending_player_id, vis, _pending_mode, _pending_persona)
				await get_tree().process_frame
				if gen != _request_generation or Preferences.assistant_muted:
					return
			_pending = false
			var clean := CoachPrompts.clean_reply(acc)
			if clean.is_empty():
				_emit_error(_pending_player_id, _pending_mode, "No reply received from mocked local backend.")
				return
			var data := {
				"reply": clean,
				"mood": "confident",
				"source": "llm",
				"mode": _pending_mode,
				"persona": _pending_persona,
			}
			if _pending_mode == "chat":
				_store_cache(_pending_cache_key, data)
			_emit_success(_pending_player_id, _pending_question, data, "Ready (Local)")
			return

		_pending = false
		if result_code != 0 or code != 200:
			_emit_error(_pending_player_id, _pending_mode, str(response.get("error", "Local AI model unavailable.")))
			return
		var json_parser := JSON.new()
		var raw_reply := ""
		if json_parser.parse(str(response.get("body", "{}"))) == OK and json_parser.data is Dictionary and json_parser.data.get("reply") is String:
			raw_reply = str(json_parser.data.get("reply", "")).strip_edges()
		if raw_reply.is_empty():
			_emit_error(_pending_player_id, _pending_mode, "Invalid output from local AI companion.")
			return
		var parsed: Dictionary = json_parser.data
		var cleaned := CoachPrompts.clean_reply(raw_reply)
		var data := {
			"reply": cleaned,
			"mood": str(parsed.get("mood", "confident")) if parsed is Dictionary else "confident",
			"source": "llm",
			"mode": _pending_mode,
			"persona": _pending_persona,
		}
		if _pending_mode == "chat":
			_store_cache(_pending_cache_key, data)
		_emit_success(_pending_player_id, _pending_question, data, "Ready (Local)")
		return

	_pending = false
	_emit_error(_pending_player_id, _pending_mode, "Local AI backend returned unsupported data.")


func _emit_error(player_id: int, mode: String, message: String) -> void:
	last_source = "error"
	if mode != "chat":
		EventBus.ai_reply_cancelled.emit()
		EventBus.ai_status_changed.emit(false, "Offline")
		return
	EventBus.ai_status_changed.emit(false, "Model unavailable")
	EventBus.ai_response_received.emit(player_id, {
		"reply": message,
		"mood": "cautious",
		"source": "error",
		"mode": mode,
		"persona": _pending_persona,
	})


func _emit_success(player_id: int, question: String, data: Dictionary, status_text: String) -> void:
	last_source = str(data.get("source", "llm"))
	_append_history("user", question)
	_append_history("assistant", str(data.get("reply", "")))
	EventBus.ai_status_changed.emit(false, status_text)
	EventBus.ai_response_received.emit(player_id, data)
	EventBus.ai_hint_ready.emit(player_id, str(data.get("reply", "")))


func _append_history(role: String, text: String) -> void:
	_history.append({"role": role, "text": text.left(280)})
	while _history.size() > MAX_HISTORY * 2:
		_history.pop_front()


func _store_cache(key: String, data: Dictionary) -> void:
	if _cache.has(key):
		return
	_cache[key] = data.duplicate(true)
	_cache_order.append(key)
	while _cache_order.size() > MAX_CACHE_ENTRIES:
		var oldest: String = _cache_order.pop_front()
		_cache.erase(oldest)


func _make_cache_key(snapshot: Dictionary, question: String, player_id: int, persona: String, mode: String) -> String:
	var norm_q := " ".join(question.to_lower().split(" ", false))
	var pig_sig: Array = []
	for pig in (snapshot.get("pigs", []) as Array):
		if pig is Dictionary:
			pig_sig.append("%d:%d:%d:%d" % [
				roundi(float(pig.get("x", 0)) / 16.0),
				roundi(float(pig.get("y", 0)) / 16.0),
				roundi(float(pig.get("hp_pct", 100)) / 20.0),
				1 if bool(pig.get("armored", false)) else 0,
			])
	pig_sig.sort()

	var block_sig: Array = []
	for block in (snapshot.get("blocks", []) as Array):
		if block is Dictionary:
			block_sig.append("%s:%d:%d:%d" % [
				str(block.get("mat", "WOOD")),
				roundi(float(block.get("x", 0)) / 16.0),
				roundi(float(block.get("y", 0)) / 16.0),
				roundi(float(block.get("hp_pct", 100)) / 20.0),
			])
	block_sig.sort()

	var raw := "%s|%s|%s|%d|%s|%d|%s|%s|%s" % [
		model_name,
		persona,
		mode,
		player_id,
		str(snapshot.get("level_path", snapshot.get("level_title", ""))),
		int(snapshot.get("birds_left", 0)),
		",".join(pig_sig),
		",".join(block_sig),
		norm_q,
	]
	return JSON.stringify([raw, snapshot.get("match_id", ""), snapshot.get("score", 0), snapshot.get("side", ""), snapshot.get("cup_round", 0), snapshot.get("cards", [])]).sha256_text()
