extends Node
## Global AI Coach manager (Autoload: "AIManager").
## Routes LLM requests asynchronously through a key-safe proxy, with
## board-state caching, per-player budgets, timeouts, cancellation, and fallbacks.

const DEFAULT_PROXY_URL := "http://127.0.0.1:8787"
const DEFAULT_CONFIG_PATH := "user://ai_config.cfg"
const REQUEST_TIMEOUT := 10.0
const MIN_COOLDOWN_SEC := 2.5
const MAX_REQUESTS_PER_ROUND := 10
const MAX_CACHE_ENTRIES := 50
const MAX_HISTORY := 4

var proxy_url := DEFAULT_PROXY_URL
var auth_token := ""
var last_source := "ready"

var _http: HTTPRequest
var _stt_http: HTTPRequest
var _pending := false
var _request_generation := 0
var _pending_generation := 0
var _pending_player_id := 1
var _pending_question := ""
var _pending_snapshot: Dictionary = {}
var _pending_cache_key := ""
var _active_context := ""
var _last_request_msec_by_player: Dictionary = {}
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


func reset_round_budget() -> void:
	_round_requests_by_player.clear()
	_last_request_msec_by_player.clear()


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
		EventBus.ai_status_changed.emit(false, "Ready")
	if is_instance_valid(_stt_http):
		_stt_http.cancel_request()
	_stt_callback = Callable()


func is_busy() -> bool:
	return _pending


func ask(question: String, snapshot: Dictionary, player_id: int = 1) -> void:
	var clean_q := question.strip_edges().left(300)
	if clean_q.is_empty():
		clean_q = "Give me a quick tactical tip for this level."

	# Isolate conversation history across different matches, levels, and players.
	var ctx := "%s|%s|%d" % [
		str(snapshot.get("match_id", "")),
		str(snapshot.get("level_path", snapshot.get("level_title", ""))),
		player_id,
	]
	if ctx != _active_context:
		_active_context = ctx
		cancel_pending()
		clear_history()

	var cache_key := _make_cache_key(snapshot, clean_q, player_id)
	if _cache.has(cache_key):
		var cached: Dictionary = _cache[cache_key].duplicate(true)
		cached["source"] = "cache"
		_emit_success(player_id, clean_q, cached, "Cached tip")
		return

	if _pending:
		EventBus.ai_status_changed.emit(true, "Thinking...")
		return

	var now_msec := Time.get_ticks_msec()
	var last_msec := int(_last_request_msec_by_player.get(player_id, -10000))
	if (now_msec - last_msec) < int(MIN_COOLDOWN_SEC * 1000.0):
		var cooled := build_fallback_response(snapshot, clean_q)
		cooled["reply"] = "Easy, feathers! Give me a moment. " + str(cooled["reply"])
		_emit_success(player_id, clean_q, cooled, "Coach tips")
		return

	var used := int(_round_requests_by_player.get(player_id, 0))
	if used >= MAX_REQUESTS_PER_ROUND:
		var capped := build_fallback_response(snapshot, clean_q)
		capped["reply"] = "That's all my live tips for this round, so trust your eye: " + str(capped["reply"])
		_emit_success(player_id, clean_q, capped, "Coach tips")
		return

	_pending = true
	_request_generation += 1
	_pending_generation = _request_generation
	_pending_player_id = player_id
	_pending_question = clean_q
	_pending_snapshot = snapshot.duplicate(true)
	_pending_cache_key = cache_key
	_last_request_msec_by_player[player_id] = now_msec
	_round_requests_by_player[player_id] = used + 1
	EventBus.ai_status_changed.emit(true, "Thinking...")

	var payload_snapshot := snapshot.duplicate(true)
	payload_snapshot["player_id"] = player_id
	var body := JSON.stringify({
		"snapshot": payload_snapshot,
		"question": clean_q,
		"history": _history,
	})

	if _transport_override.is_valid():
		var response = _transport_override.call(proxy_url + "/v1/chat", body)
		if response is Dictionary:
			_handle_mock_transport(response, _pending_generation)
			return

	var headers := _build_headers("application/json")
	var err := _http.request(proxy_url.trim_suffix("/") + "/v1/chat", headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		_pending = false
		var fallback := build_fallback_response(_pending_snapshot, _pending_question)
		_emit_success(_pending_player_id, _pending_question, fallback, "Coach tips")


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

	var parsed: Dictionary = {}
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var raw_text := body.get_string_from_utf8()
		var json_parser := JSON.new()
		if json_parser.parse(raw_text) == OK and json_parser.data is Dictionary and not str(json_parser.data.get("reply", "")).strip_edges().is_empty():
			parsed = _normalize_payload(json_parser.data)

	if parsed.is_empty():
		var fallback := build_fallback_response(_pending_snapshot, _pending_question)
		_emit_success(_pending_player_id, _pending_question, fallback, "Coach tips")
		return

	_store_cache(_pending_cache_key, parsed)
	var status := "Cached tip" if parsed.get("source") == "cache" else "Coach online"
	_emit_success(_pending_player_id, _pending_question, parsed, status)


func _on_stt_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _stt_callback.is_valid():
		return
	var cb := _stt_callback
	_stt_callback = Callable()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		cb.call(false, "Voice input is unavailable right now—type your question instead.")
		return
	var json_parser := JSON.new()
	if json_parser.parse(body.get_string_from_utf8()) == OK and json_parser.data is Dictionary and not str(json_parser.data.get("text", "")).strip_edges().is_empty():
		cb.call(true, str(json_parser.data["text"]).strip_edges())
	else:
		cb.call(false, "I couldn't make out that question—try speaking closer or typing.")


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


func _make_cache_key(snapshot: Dictionary, question: String, player_id: int) -> String:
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

	var raw := "%d|%s|%d|%s|%s|%s" % [
		player_id,
		str(snapshot.get("level_path", snapshot.get("level_title", ""))),
		int(snapshot.get("birds_left", 0)),
		",".join(pig_sig),
		",".join(block_sig),
		norm_q,
	]
	return raw.sha256_text()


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


static func _describe_zone(pos_x: float, pos_y: float) -> String:
	var depth := "front" if pos_x < 780.0 else ("middle" if pos_x < 980.0 else "back")
	var height := "upper" if pos_y < 490.0 else "lower"
	return "%s %s" % [height, depth]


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
			"reply": "Those pigs are already finished! Wait for the dust to settle.",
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
	var tx := float(target.get("x", 880))
	var ty := float(target.get("y", 560))
	var dx := maxf(80.0, tx - sx)
	var dy := sy - ty
	var angle := clampi(roundi(24.0 + clampf(dy / dx * 40.0, -6.0, 22.0)), 14, 52)
	var power := clampi(roundi(62.0 + (dx - 450.0) * 0.055), 65, 98)
	var arc_feel := "low, hard shot" if angle < 28 else ("medium arc" if angle < 40 else "high lob")

	var reply := ""
	var hint := ""
	if "status" in q_lower or "bird" in q_lower or "how many" in q_lower:
		reply = "We have %d bird(s) left and %d pig(s) still standing—make every shot count!" % [birds, pigs.size()]
		hint = "%d pigs remaining" % pigs.size()
	elif not weak_block.is_empty():
		var mat := str(weak_block.get("mat", "WOOD")).to_lower()
		var zone := _describe_zone(tx, ty)
		hint = "%s %s support" % [zone, mat]
		reply = "Use a %s into the %s %s support to topple the structure onto the pigs!" % [arc_feel, zone, mat]
	else:
		var armored := bool(pigs[0].get("armored", false))
		var zone := _describe_zone(tx, ty)
		hint = "%s %s" % [zone, "helmet pig" if armored else "pig"]
		reply = "Send a %s at the %s %s—%s" % [
			arc_feel,
			zone,
			"helmet pig" if armored else "pig",
			"hit hard or drop blocks onto it!" if armored else "a clean hit will pop it.",
		]

	return {
		"reply": reply,
		"suggested_angle_deg": angle,
		"suggested_power_pct": power,
		"target_hint": hint,
		"mood": "cautious" if birds <= 1 else "confident",
		"source": "fallback",
	}
