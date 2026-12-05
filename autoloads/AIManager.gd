extends Node
## Global AI Coach manager (Autoload: "AIManager").
## Routes LLM requests asynchronously through a local key-safe proxy, with
## caching, rate limiting, timeouts, structured JSON validation, and fallbacks.

const DEFAULT_PROXY_URL := "http://127.0.0.1:8787"
const REQUEST_TIMEOUT := 10.0
const MIN_COOLDOWN_SEC := 2.5
const MAX_REQUESTS_PER_ROUND := 10
const MAX_CACHE_ENTRIES := 50
const MAX_HISTORY := 4

var proxy_url := DEFAULT_PROXY_URL
var last_source := "ready"

var _http: HTTPRequest
var _stt_http: HTTPRequest
var _pending := false
var _pending_player_id := 1
var _pending_question := ""
var _pending_snapshot: Dictionary = {}
var _pending_cache_key := ""
var _last_request_msec := -10000
var _round_requests := 0
var _cache: Dictionary = {}
var _cache_order: Array[String] = []
var _history: Array = []
var _transport_override: Callable = Callable()
var _stt_callback: Callable = Callable()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var env_url := OS.get_environment("AB_AI_PROXY_URL").strip_edges()
	if not env_url.is_empty():
		proxy_url = env_url.trim_suffix("/")
	_http = HTTPRequest.new()
	_http.timeout = REQUEST_TIMEOUT
	_http.request_completed.connect(_on_http_completed)
	add_child(_http)

	_stt_http = HTTPRequest.new()
	_stt_http.timeout = 15.0
	_stt_http.request_completed.connect(_on_stt_completed)
	add_child(_stt_http)


func set_transport_override(handler: Callable) -> void:
	_transport_override = handler


func clear_history() -> void:
	_history.clear()


func reset_round_budget() -> void:
	_round_requests = 0
	_last_request_msec = -10000


func clear_cache() -> void:
	_cache.clear()
	_cache_order.clear()


func cancel_pending() -> void:
	if _pending:
		_http.cancel_request()
		_pending = false
		EventBus.ai_status_changed.emit(false, "Ready")


func is_busy() -> bool:
	return _pending


func ask(question: String, snapshot: Dictionary, player_id: int = 1) -> void:
	var clean_q := question.strip_edges().left(300)
	if clean_q.is_empty():
		clean_q = "Give me a quick tactical tip for this level."

	var cache_key := _make_cache_key(snapshot, clean_q)
	if _cache.has(cache_key):
		var cached: Dictionary = _cache[cache_key].duplicate(true)
		cached["source"] = "cache"
		_emit_success(player_id, clean_q, cached, "Cached")
		return

	if _pending:
		EventBus.ai_status_changed.emit(true, "Already thinking...")
		return

	var now_msec := Time.get_ticks_msec()
	if (now_msec - _last_request_msec) < int(MIN_COOLDOWN_SEC * 1000.0):
		var cooled := build_fallback_response(snapshot, clean_q)
		cooled["reply"] = "Easy, feathers! Give me a second. " + str(cooled["reply"])
		_emit_success(player_id, clean_q, cooled, "Cooldown tip")
		return

	if _round_requests >= MAX_REQUESTS_PER_ROUND:
		var capped := build_fallback_response(snapshot, clean_q)
		capped["reply"] = "Round AI limit reached, using field instincts: " + str(capped["reply"])
		_emit_success(player_id, clean_q, capped, "Offline limit")
		return

	_pending = true
	_pending_player_id = player_id
	_pending_question = clean_q
	_pending_snapshot = snapshot.duplicate(true)
	_pending_cache_key = cache_key
	_last_request_msec = now_msec
	_round_requests += 1
	EventBus.ai_status_changed.emit(true, "Thinking...")

	var body := JSON.stringify({
		"snapshot": snapshot,
		"question": clean_q,
		"history": _history,
	})

	if _transport_override.is_valid():
		var response = _transport_override.call(proxy_url + "/v1/chat", body)
		if response is Dictionary:
			_handle_mock_transport(response)
			return

	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := _http.request(proxy_url.trim_suffix("/") + "/v1/chat", headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		_pending = false
		var fallback := build_fallback_response(_pending_snapshot, _pending_question)
		_emit_success(_pending_player_id, _pending_question, fallback, "Offline Tips")


func transcribe_audio(wav_bytes: PackedByteArray, callback: Callable) -> void:
	if wav_bytes.is_empty():
		if callback.is_valid():
			callback.call(false, "No audio recorded.")
		return
	_stt_callback = callback
	_stt_http.cancel_request()
	var headers := PackedStringArray(["Content-Type: audio/wav"])
	var err := _stt_http.request_raw(proxy_url.trim_suffix("/") + "/v1/stt", headers, HTTPClient.METHOD_POST, wav_bytes)
	if err != OK and _stt_callback.is_valid():
		var cb := _stt_callback
		_stt_callback = Callable()
		cb.call(false, "Voice proxy offline.")


func _handle_mock_transport(response: Dictionary) -> void:
	var result_code := int(response.get("result", HTTPRequest.RESULT_SUCCESS))
	var http_code := int(response.get("code", 200))
	var raw_body: String = str(response.get("body", "{}"))
	_on_http_completed.call_deferred(result_code, http_code, PackedStringArray(), raw_body.to_utf8_buffer())


func _on_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _pending:
		return
	_pending = false

	var parsed: Dictionary = {}
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var raw_text := body.get_string_from_utf8()
		var candidate = JSON.parse_string(raw_text)
		if candidate is Dictionary and not str(candidate.get("reply", "")).strip_edges().is_empty():
			parsed = _normalize_payload(candidate)

	if parsed.is_empty():
		var fallback := build_fallback_response(_pending_snapshot, _pending_question)
		_emit_success(_pending_player_id, _pending_question, fallback, "Offline Tips")
		return

	_store_cache(_pending_cache_key, parsed)
	var status := "Cached" if parsed.get("source") == "cache" else "Online"
	_emit_success(_pending_player_id, _pending_question, parsed, status)


func _on_stt_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _stt_callback.is_valid():
		return
	var cb := _stt_callback
	_stt_callback = Callable()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		var msg := "Voice transcription unavailable (proxy offline or STT unconfigured)."
		var err_json = JSON.parse_string(body.get_string_from_utf8())
		if err_json is Dictionary and err_json.has("error"):
			msg = str(err_json["error"])
		cb.call(false, msg)
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if data is Dictionary and not str(data.get("text", "")).strip_edges().is_empty():
		cb.call(true, str(data["text"]).strip_edges())
	else:
		cb.call(false, "Could not hear a clear question.")


func _emit_success(player_id: int, question: String, data: Dictionary, status_text: String) -> void:
	last_source = str(data.get("source", "fallback"))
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


func _make_cache_key(snapshot: Dictionary, question: String) -> String:
	var norm_q := " ".join(question.to_lower().split(" ", false))
	return "%s|%d|%d|%d|%s" % [
		str(snapshot.get("level_path", snapshot.get("level_title", ""))),
		int(snapshot.get("birds_left", 0)),
		int(snapshot.get("targets_left", 0)),
		(snapshot.get("blocks", []) as Array).size(),
		norm_q,
	]


static func _normalize_payload(raw: Dictionary) -> Dictionary:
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
	if src not in ["llm", "cache", "fallback"]:
		src = "llm"

	return {
		"reply": reply,
		"suggested_angle_deg": angle,
		"suggested_power_pct": power,
		"target_hint": target_hint,
		"mood": mood,
		"source": src,
	}


static func build_fallback_response(snapshot: Dictionary, question: String) -> Dictionary:
	var pigs: Array = snapshot.get("pigs", [])
	var blocks: Array = snapshot.get("blocks", [])
	var birds := int(snapshot.get("birds_left", 0))
	var sling: Dictionary = snapshot.get("slingshot", {"x": 255, "y": 528})
	var sx := float(sling.get("x", 255))
	var sy := float(sling.get("y", 528))
	var q_lower := question.to_lower()

	if pigs.is_empty():
		return {
			"reply": "Those pigs are already toast! Wait for the tower to finish settling.",
			"suggested_angle_deg": null,
			"suggested_power_pct": null,
			"target_hint": "level clear",
			"mood": "amused",
			"source": "fallback",
		}

	var weak_block: Dictionary = {}
	for block in blocks:
		if str(block.get("mat", "")) == "GLASS":
			weak_block = block
			break
	if weak_block.is_empty():
		for block in blocks:
			if str(block.get("mat", "")) == "WOOD":
				weak_block = block
				break

	var target: Dictionary = weak_block if not weak_block.is_empty() else pigs[0]
	var dx := maxf(80.0, float(target.get("x", 880)) - sx)
	var dy := sy - float(target.get("y", 560))
	var angle := clampi(roundi(24.0 + clampf(dy / dx * 40.0, -6.0, 22.0)), 14, 52)
	var power := clampi(roundi(62.0 + (dx - 450.0) * 0.055), 65, 98)

	var reply := ""
	var hint := ""
	if "status" in q_lower or "bird" in q_lower or "how many" in q_lower:
		reply = "We have %d bird(s) and %d pig(s) left. Make every shot count!" % [birds, pigs.size()]
		hint = "%d pigs remaining" % pigs.size()
	elif not weak_block.is_empty():
		var mat := str(weak_block.get("mat", "WOOD")).to_lower()
		hint = "%s support near x=%d" % [mat, int(weak_block.get("x", 880))]
		reply = "Smash that %s support around x=%d to bring the structure down on the pigs!" % [mat, int(weak_block.get("x", 880))]
	else:
		var armored := bool(pigs[0].get("armored", false))
		hint = "armored pig" if armored else "direct pig hit"
		reply = "Go straight for the %s around x=%d—%s" % [
			"helmet pig" if armored else "lead pig",
			int(pigs[0].get("x", 880)),
			"hit hard or drop blocks on it!" if armored else "a clean arc should pop it.",
		]

	return {
		"reply": reply,
		"suggested_angle_deg": angle,
		"suggested_power_pct": power,
		"target_hint": hint,
		"mood": "cautious" if birds <= 1 else "confident",
		"source": "fallback",
	}
