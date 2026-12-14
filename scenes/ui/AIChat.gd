extends CanvasLayer
## In-game Red Bird Tactical Coach chatbot drawer + voice controls.

const UIStyle = preload("res://scenes/ui/GameUI.gd")
const GameSnapshot = preload("res://scripts/ai/GameSnapshot.gd")
const VoiceBridgeScript = preload("res://scripts/ai/VoiceBridge.gd")

var is_open := false
var _voice: Node
var _recording_active := false
var _last_match_id := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	$Root.theme = UIStyle.get_theme()
	_apply_compact_styles()
	_update_card_bounds()

	_voice = VoiceBridgeScript.new()
	_voice.name = "VoiceBridge"
	_voice.recording_timed_out.connect(_on_record_timeout)
	add_child(_voice)

	%CloseBtn.pressed.connect(close_chat)
	%SendBtn.pressed.connect(_on_send_pressed)
	%InputEdit.text_submitted.connect(func(_text: String): _on_send_pressed())
	%QuickBestBtn.pressed.connect(func(): _submit_question("What is the best shot right now?"))
	%QuickWeakBtn.pressed.connect(func(): _submit_question("Where is the weakest spot in the tower?"))
	%QuickStatusBtn.pressed.connect(func(): _submit_question("How are we doing on birds and pigs?"))
	%VoiceBtn.toggled.connect(_on_voice_toggled)
	%MicBtn.pressed.connect(_on_mic_pressed)

	EventBus.ai_chat_toggled.connect(_on_chat_toggled)
	EventBus.ai_response_received.connect(_on_ai_response)
	EventBus.ai_status_changed.connect(_on_ai_status_changed)
	EventBus.level_loaded.connect(_on_level_loaded)
	EventBus.online_match_finished.connect(_on_match_closed)
	EventBus.online_session_exited.connect(_on_session_exited)

	_last_match_id = GameState.match_id
	%MicBtn.visible = _voice.can_record()
	%VoiceBtn.visible = _voice.has_tts_voice() or DisplayServer.get_name() == "headless"
	%Card.visible = false
	UIStyle.bind_buttons(self)

	_reset_conversation("Got a target problem? Ask me for a shot plan—or hit a quick tip below.")


func open_chat() -> void:
	if not is_open:
		EventBus.ai_chat_toggled.emit(true)


func close_chat() -> void:
	if is_open:
		EventBus.ai_chat_toggled.emit(false)


func _on_chat_toggled(opened: bool) -> void:
	is_open = opened
	if opened:
		_update_card_bounds()
		if GameState.match_id != _last_match_id:
			_last_match_id = GameState.match_id
			_reset_conversation("Fresh round! Ask me for a shot plan whenever you're ready.")
		%Card.visible = true
		UIStyle.appear(%Card)
		%InputEdit.grab_focus()
	else:
		%Card.visible = false
		_stop_mic_if_active(false)
		_voice.stop_speaking()


func _update_card_bounds() -> void:
	%Card.offset_top = 134.0 if GameState.is_online else 98.0
	%Card.offset_bottom = -98.0 if GameState.is_online else -20.0


func _on_level_loaded(_number: int, _total: int, title: String) -> void:
	_last_match_id = GameState.match_id
	_reset_conversation("Alright, \"%s\". Point me at a tower and ask away." % title)


func _on_match_closed(_winner_id: int, _is_draw: bool, _scores: Dictionary) -> void:
	close_chat()


func _on_session_exited(_reason: String) -> void:
	close_chat()


func _reset_conversation(greeting: String) -> void:
	for child in %Messages.get_children():
		child.queue_free()
	%StatusLabel.text = "Ready"
	%SendBtn.disabled = false
	_append_coach_message(greeting, {})


func _on_send_pressed() -> void:
	var text := str(%InputEdit.text).strip_edges()
	if text.is_empty():
		return
	%InputEdit.text = ""
	_submit_question(text)


func _submit_question(question: String) -> void:
	var clean := question.strip_edges()
	if clean.is_empty():
		return
	_append_player_message(clean)
	var snapshot := _capture_snapshot()
	var local_id: int = GameState.local_peer_id if GameState.is_online else 1
	AIManager.ask(clean, snapshot, local_id)


func _capture_snapshot() -> Dictionary:
	var parent := get_parent()
	if is_instance_valid(parent) and parent.has_method("get_ai_snapshot"):
		return parent.call("get_ai_snapshot")
	return GameSnapshot.capture(parent)


func _on_ai_status_changed(is_loading: bool, status_text: String) -> void:
	%StatusLabel.text = status_text
	%SendBtn.disabled = is_loading


func _on_ai_response(player_id: int, data: Dictionary) -> void:
	var expected_id: int = GameState.local_peer_id if GameState.is_online else 1
	if player_id != expected_id:
		return
	var reply := str(data.get("reply", "")).strip_edges()
	if reply.is_empty():
		return
	_append_coach_message(reply, data)
	_voice.speak(reply)


func _on_voice_toggled(enabled: bool) -> void:
	_voice.tts_enabled = enabled
	%VoiceBtn.text = "Voice" if enabled else "Muted"
	if not enabled:
		_voice.stop_speaking()


func _on_mic_pressed() -> void:
	if not _recording_active:
		if _voice.start_recording():
			_recording_active = true
			%MicBtn.text = "Stop"
			%StatusLabel.text = "Listening..."
		else:
			%StatusLabel.text = "Mic unavailable"
	else:
		_stop_mic_if_active(true)


func _on_record_timeout() -> void:
	if _recording_active:
		_stop_mic_if_active(true)


func _stop_mic_if_active(transcribe: bool) -> void:
	if not _recording_active:
		return
	_recording_active = false
	%MicBtn.text = "Mic"
	if not transcribe:
		_voice.cancel_recording()
		%StatusLabel.text = "Ready"
		return

	var wav: PackedByteArray = _voice.stop_and_encode_wav()
	if wav.is_empty():
		%StatusLabel.text = "No audio heard"
		return

	%StatusLabel.text = "Listening..."
	%MicBtn.disabled = true
	AIManager.transcribe_audio(
		wav,
		func(ok: bool, result_text: String) -> void:
			%MicBtn.disabled = false
			if ok:
				%InputEdit.text = result_text
				%StatusLabel.text = "Ready"
				_on_send_pressed()
			else:
				%StatusLabel.text = "Voice unavailable"
				_append_coach_message(result_text, {})
	)


func _append_player_message(text: String) -> void:
	var bubble := _make_bubble("You", text, Color("e7ead2"), HORIZONTAL_ALIGNMENT_RIGHT)
	%Messages.add_child(bubble)
	_scroll_to_bottom.call_deferred()


# Display natural advice without technical metadata.
func _append_coach_message(text: String, _meta: Dictionary) -> void:
	var bubble := _make_bubble("Red", text, Color("f5ead0"), HORIZONTAL_ALIGNMENT_LEFT)
	%Messages.add_child(bubble)
	_scroll_to_bottom.call_deferred()


func _make_bubble(
	speaker: String,
	text: String,
	bg_color: Color,
	align: HorizontalAlignment
) -> PanelContainer:
	var box := PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := UIStyle.panel(bg_color, 12, 12)
	style.shadow_size = 3
	box.add_theme_stylebox_override("panel", style)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	box.add_child(col)

	var readable_font := ThemeDB.fallback_font
	var header := Label.new()
	header.text = speaker
	header.horizontal_alignment = align
	header.add_theme_font_override("font", readable_font)
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override(
		"font_color",
		Color("8a4a2b") if speaker == "Red" else Color("5c6244")
	)
	col.add_child(header)

	var msg := Label.new()
	msg.text = text
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	msg.add_theme_font_override("font", readable_font)
	msg.add_theme_font_size_override("font_size", 17)
	msg.add_theme_constant_override("line_spacing", 4)
	msg.add_theme_color_override("font_color", UIStyle.INK)
	col.add_child(msg)
	return box


func _scroll_to_bottom() -> void:
	if not is_instance_valid(%Scroll):
		return
	var vbar: VScrollBar = %Scroll.get_v_scroll_bar()
	if is_instance_valid(vbar):
		%Scroll.scroll_vertical = int(vbar.max_value)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if (event.is_action_pressed("ui_pause") or event.is_action_pressed("ai_chat_toggle")) and not event.is_echo():
		get_viewport().set_input_as_handled()
		close_chat()


func _apply_compact_styles() -> void:
	%Card.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.PAPER, 18, 16))
	for btn in [%VoiceBtn, %CloseBtn, %QuickBestBtn, %QuickWeakBtn, %QuickStatusBtn, %MicBtn, %SendBtn]:
		var is_primary: bool = (btn == %SendBtn)
		var fill := Color("d74532") if is_primary else Color("f5ead0")
		for state in ["normal", "hover", "pressed", "disabled"]:
			var c := fill
			if state == "hover":
				c = fill.lightened(0.12)
			elif state == "pressed":
				c = fill.darkened(0.1)
			elif state == "disabled":
				c = fill.darkened(0.05)
			var box := UIStyle.panel(c, 10, 8)
			box.content_margin_top = 6
			box.content_margin_bottom = 6
			box.shadow_size = 0 if state == "pressed" else 2
			btn.add_theme_stylebox_override(state, box)

	var input_box := UIStyle.panel(Color("fffdf6"), 10, 10)
	input_box.content_margin_top = 6
	input_box.content_margin_bottom = 6
	input_box.shadow_size = 0
	%InputEdit.add_theme_stylebox_override("normal", input_box)
	%InputEdit.add_theme_color_override("font_color", UIStyle.INK)
	%InputEdit.add_theme_color_override("font_placeholder_color", Color("8a7a60"))
	%InputEdit.add_theme_color_override("caret_color", UIStyle.INK)
	%InputEdit.add_theme_font_override("font", ThemeDB.fallback_font)
	%InputEdit.add_theme_font_size_override("font_size", 16)
	%InputEdit.custom_minimum_size.y = 42

	%CloseBtn.text = "Close"
	%CloseBtn.add_theme_font_override("font", ThemeDB.fallback_font)
	%CloseBtn.add_theme_font_size_override("font_size", 15)
	%CloseBtn.custom_minimum_size = Vector2(70, 38)

	var focus_box := input_box.duplicate() as StyleBoxFlat
	focus_box.border_color = Color("e5a539")
	focus_box.set_border_width_all(3)
	focus_box.shadow_size = 0
	%InputEdit.add_theme_stylebox_override("focus", focus_box)
