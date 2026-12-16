extends Node
## Global AI Companion manager (Autoload: "AIManager").
## Routes greetings, discrete game events, and player chat asynchronously
## through the backend proxy (ai_proxy/) so API keys never reach the client.

const DEFAULT_PROXY_URL := "http://127.0.0.1:8787"
const DEFAULT_CONFIG_PATH := "user://ai_config.cfg"
const REQUEST_TIMEOUT := 45.0
const MIN_COOLDOWN_SEC := 2.0
const MIN_EVENT_COOLDOWN_SEC := 4.0
const MAX_REQUESTS_PER_ROUND := 16
const MAX_CACHE_ENTRIES := 64
const MAX_HISTORY := 4

var proxy_url := DEFAULT_PROXY_URL
var auth_token := ""
var last_source := "ready"
var last_http_status := 0
var last_transport_result := -1

var _http: HTTPRequest
var _stt_http: HTTPRequest
var _pending := false
var _request_generation := 0
var _pending_generation := 0
var _pending_player_id := 1
var _pending_question := ""
var _pending_mode := "chat"
var _pending_persona := "red"
var _pending_snapshot: Dictionary = {}
var _pending_cache_key := ""
var _active_context := ""
var _last_request_msec_by_player: Dictionary = {}
var _last_event_msec_by_player: Dictionary = {}
var _round_requests_by_player: Dictionary = {}
var _cache: Dictionary = {}
var _cache_order: Array[String] = []
var _history: Array = []
var _transport_override: Callable = Callable()
var _stt_callback: Callable = Callable()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_proxy_config()
	_http = HTTPRequest.new()
	_http.timeout = REQUEST_TIMEOUT
	_http.request_completed.connect(_on_http_completed)
	add_child(_http)

	_stt_http = HTTPRequest.new()
	_stt_http.timeout = 15.0
	_stt_http.request_completed.connect(_on_stt_completed)
	add_child(_stt_http)

	Preferences.assistant_settings_changed.connect(_on_preferences_changed)


func load_proxy_config(config_path: String = DEFAULT_CONFIG_PATH) -> void:
	proxy_url = DEFAULT_PROXY_URL
	auth_token = ""
	var config := ConfigFile.new()
	if not config_path.is_empty() and config.load(config_path) == OK:
		var cfg_url := str(config.get_value("ai", "proxy_url", "")).strip_edges().trim_suffix("/")
		var cfg_tok := str(config.get_value("ai", "auth_token", "")).strip_edges()
		if not cfg_url.is_empty():
			proxy_url = cfg_url
		if not cfg_tok.is_empty():
			auth_token = cfg_tok
	var env_url := OS.get_environment("AB_AI_PROXY_URL").strip_edges().trim_suffix("/")
	if not env_url.is_empty():
		proxy_url = env_url
	var env_tok := OS.get_environment("AB_AI_PROXY_TOKEN").strip_edges()
	if not env_tok.is_empty():
		auth_token = env_tok


func set_proxy_config(url: String, token: String = "") -> void:
	var clean := url.strip_edges().trim_suffix("/")
	proxy_url = clean if not clean.is_empty() else DEFAULT_PROXY_URL
	auth_token = token.strip_edges()


func set_transport_override(handler: Callable) -> void:
	_transport_override = handler


func clear_history() -> void:
	_history.clear()
	clear_cache()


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
		_http.cancel_request()
		_pending = false
		EventBus.ai_status_changed.emit(false, "Muted" if Preferences.assistant_muted else "Ready")
	cancel_transcription()


func cancel_transcription() -> void:
	if is_instance_valid(_stt_http):
		_stt_http.cancel_request()
	_stt_callback = Callable()


func is_busy() -> bool:
	return _pending


func _on_preferences_changed() -> void:
	if Preferences.assistant_muted:
		cancel_pending()


func request_greeting(snapshot: Dictionary, player_id: int = 1) -> void:
	if Preferences.assistant_muted:
		return
	var prompt := "Greet the player, briefly explain how to aim and shoot, and report the level status."
	_dispatch_llm(prompt, snapshot, player_id, "greeting", {})


func trigger_event(event_name: String, details: Dictionary, snapshot: Dictionary, player_id: int = 1) -> void:
	if Preferences.assistant_muted:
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


func chat_is_busy() -> bool:
	return _pending and _pending_mode == "chat"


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
			"suggested_angle_deg": null,
			"suggested_power_pct": null,
			"target_hint": null,
			"mood": "cautious",
			"source": "muted",
			"mode": "chat",
		})
		return
	# A direct question takes priority over a pending automatic reaction.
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

	_pending = true
	_request_generation += 1
	_pending_generation = _request_generation
	_pending_player_id = player_id
	_pending_question = clean_q
	_pending_mode = mode
	_pending_persona = persona
	_pending_snapshot = snapshot.duplicate(true)
	_pending_cache_key = cache_key
	if mode == "chat":
		_last_request_msec_by_player[player_id] = now_msec
	_round_requests_by_player[player_id] = used + 1
	EventBus.ai_status_changed.emit(true, "Thinking...")

	var payload_snapshot := snapshot.duplicate(true)
	payload_snapshot["player_id"] = player_id
	var payload := {
		"snapshot": payload_snapshot,
		"question": clean_q,
		"history": _history,
		"persona": persona,
		"mode": mode,
	}
	if not event_details.is_empty():
		payload["event_details"] = event_details
	var body := JSON.stringify(payload)

	if _transport_override.is_valid():
		var response = _transport_override.call(proxy_url + "/v1/chat", body)
		if response is Dictionary:
			_handle_mock_transport(response, _pending_generation)
			return

	var headers := _build_headers("application/json")
	var err := _http.request(proxy_url.trim_suffix("/") + "/v1/chat", headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		_pending = false
		_emit_error(_pending_player_id, _pending_mode, "Can't reach the AI coach proxy right now.")


func transcribe_audio(wav_bytes: PackedByteArray, callback: Callable) -> void:
	if wav_bytes.is_empty():
		if callback.is_valid():
			callback.call(false, "I didn't catch anything—try holding Mic a little longer.")
		return
	_stt_callback = callback
	_stt_http.cancel_request()
	var headers := _build_headers("audio/wav")
	var err := _stt_http.request_raw(proxy_url.trim_suffix("/") + "/v1/stt", headers, HTTPClient.METHOD_POST, wav_bytes)
	if err != OK and _stt_callback.is_valid():
		var cb := _stt_callback
		_stt_callback = Callable()
		cb.call(false, "Voice input is unavailable right now—type your question instead.")


func _build_headers(content_type: String) -> PackedStringArray:
	var headers := PackedStringArray(["Content-Type: " + content_type])
	if not auth_token.is_empty():
		headers.append("Authorization: Bearer " + auth_token)
	return headers


func _handle_mock_transport(response: Dictionary, gen: int) -> void:
	var result_code := int(response.get("result", HTTPRequest.RESULT_SUCCESS))
	var http_code := int(response.get("code", 200))
	var raw_body: String = str(response.get("body", "{}"))
	_complete_http.call_deferred(gen, result_code, http_code, PackedStringArray(), raw_body.to_utf8_buffer())


func _on_http_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	_complete_http(_pending_generation, result, response_code, headers, body)


func _complete_http(gen: int, result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _pending or gen != _request_generation:
		return
	_pending = false

	if Preferences.assistant_muted:
		EventBus.ai_status_changed.emit(false, "Muted")
		return

	last_http_status = response_code
	last_transport_result = result
	var parsed: Dictionary = {}
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var raw_text := body.get_string_from_utf8()
		var json_parser := JSON.new()
		if json_parser.parse(raw_text) == OK and json_parser.data is Dictionary and json_parser.data.get("reply") is String and not str(json_parser.data.reply).strip_edges().is_empty():
			parsed = _normalize_payload(json_parser.data, _pending_mode, _pending_persona)

	if parsed.is_empty():
		var msg := "Coach offline. %d birds left, %d targets remaining. Pull back and release to launch." % [
			int(_pending_snapshot.get("birds_left", 0)), int(_pending_snapshot.get("targets_left", 0))]
		if response_code == 503:
			msg = "Coach not configured. Set up a model on the proxy to get live advice."
		elif response_code == 401:
			msg = "The coach could not connect. Check the proxy token."
		elif response_code >= 500:
			msg = "The model is unavailable. Try again in a moment."
		elif result == HTTPRequest.RESULT_TIMEOUT:
			msg = "The AI coach took too long to answer. Try asking again in a moment."
		elif response_code == 429:
			msg = "Too many questions right now—give the AI coach a few seconds."
		_emit_error(_pending_player_id, _pending_mode, msg)
		return

	if _pending_mode == "chat":
		_store_cache(_pending_cache_key, parsed)
	var status := "Cached" if parsed.get("source") == "cache" else "Online"
	_emit_success(_pending_player_id, _pending_question, parsed, status)


func _on_stt_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _stt_callback.is_valid():
		return
	var cb := _stt_callback
	_stt_callback = Callable()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		cb.call(false, "Mic input needs a Gemini proxy. You can still type." if response_code == 501 else "Voice input is unavailable. Type your question instead.")
		return
	var json_parser := JSON.new()
	if json_parser.parse(body.get_string_from_utf8()) == OK and json_parser.data is Dictionary and not str(json_parser.data.get("text", "")).strip_edges().is_empty():
		cb.call(true, str(json_parser.data["text"]).strip_edges())
	else:
		cb.call(false, "I couldn't make out that question—try speaking closer or typing.")


func _emit_error(player_id: int, mode: String, message: String) -> void:
	last_source = "error"
	if mode != "chat":
		# Keep background event failures quiet so gameplay never gets spammed when offline.
		EventBus.ai_status_changed.emit(false, "Offline")
		return
	EventBus.ai_status_changed.emit(false, "Coach unavailable")
	EventBus.ai_response_received.emit(player_id, {
		"reply": message,
		"suggested_angle_deg": null,
		"suggested_power_pct": null,
		"target_hint": null,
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

	var raw := "%s|%s|%d|%s|%d|%s|%s|%s" % [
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


static func _normalize_payload(raw: Dictionary, mode: String, persona: String) -> Dictionary:
	var reply := str(raw.get("reply", "")).strip_edges().left(280)
	var angle = raw.get("suggested_angle_deg", null)
	if angle is int or angle is float:
		angle = clampi(roundi(float(angle)), 5, 75)
	else:
		angle = null

	var power = raw.get("suggested_power_pct", null)
	if power is int or power is float:
		power = clampi(roundi(float(power)), 25, 100)
	else:
		power = null

	var target_hint = raw.get("target_hint", null)
	if target_hint != null:
		target_hint = str(target_hint).strip_edges().left(60)
		if str(target_hint).is_empty():
			target_hint = null

	var mood := str(raw.get("mood", "confident")).strip_edges().to_lower()
	if mood not in ["confident", "cautious", "amused"]:
		mood = "confident"

	var src := str(raw.get("source", "llm"))
	if src not in ["llm", "cache", "error"]:
		src = "llm"

	return {
		"reply": reply,
		"suggested_angle_deg": angle,
		"suggested_power_pct": power,
		"target_hint": target_hint,
		"mood": mood,
		"source": src,
		"mode": mode,
		"persona": persona,
	}
