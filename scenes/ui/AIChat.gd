extends CanvasLayer
## In-game AI Bird Companion chat drawer, compact toast banner, and mute/voice controls.

const UIStyle = preload("res://scenes/ui/GameUI.gd")
const GameSnapshot = preload("res://scripts/ai/GameSnapshot.gd")
const VoiceBridgeScript = preload("res://scripts/ai/VoiceBridge.gd")

var is_open := false
var _voice: Node
var _last_match_id := ""
var _toast_timer: Timer
var _streaming_msg_label: Label = null
var _streaming_mode := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	$Root.theme = UIStyle.get_theme()
	_apply_compact_styles()
	_update_card_bounds()

	_voice = VoiceBridgeScript.new()
	_voice.name = "VoiceBridge"
	add_child(_voice)

	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.wait_time = 8.0
	_toast_timer.timeout.connect(func(): %ToastCard.visible = false)
	add_child(_toast_timer)

	%CloseBtn.pressed.connect(close_chat)
	%SendBtn.pressed.connect(_on_send_pressed)
	%InputEdit.text_submitted.connect(func(_text: String): _on_send_pressed())
	%QuickBestBtn.pressed.connect(func(): _submit_question("What is the best shot right now?"))
	%QuickWeakBtn.pressed.connect(func(): _submit_question("Where is the weakest spot in the tower?"))
	%QuickStatusBtn.pressed.connect(func(): _submit_question("How are we doing on birds and pigs?"))
	%MuteBtn.toggled.connect(_on_mute_toggled)
	%VoiceBtn.toggled.connect(_on_voice_toggled)

	EventBus.ai_chat_toggled.connect(_on_chat_toggled)
	EventBus.ai_response_updated.connect(_on_ai_response_updated)
	EventBus.ai_response_received.connect(_on_ai_response)
	EventBus.ai_reply_cancelled.connect(_cancel_stream)
	EventBus.ai_status_changed.connect(_on_ai_status_changed)
	EventBus.level_loaded.connect(_on_level_loaded)
	EventBus.online_match_finished.connect(_on_match_closed)
	EventBus.online_session_exited.connect(_on_session_exited)
	Preferences.assistant_settings_changed.connect(_sync_assistant_ui)

	_last_match_id = GameState.match_id
	%MicBtn.visible = false
	%VoiceBtn.visible = _voice.has_tts_voice() or DisplayServer.get_name() == "headless"
	%Card.visible = false
	%ToastCard.visible = false
	UIStyle.bind_buttons(self)

	_sync_assistant_ui()
	_reset_conversation()


func open_chat() -> void:
	if not is_open:
		EventBus.ai_chat_toggled.emit(true)


func close_chat() -> void:
	if is_open:
		EventBus.ai_chat_toggled.emit(false)


func _on_chat_toggled(opened: bool) -> void:
	is_open = opened
	if opened:
		%ToastCard.visible = false
		if is_instance_valid(_toast_timer):
			_toast_timer.stop()
		_update_card_bounds()
		if GameState.match_id != _last_match_id:
			_last_match_id = GameState.match_id
			_reset_conversation()
		%Card.visible = true
		UIStyle.appear(%Card)
		%InputEdit.grab_focus()
	else:
		%Card.visible = false
		if AIManager.is_busy():
			AIManager.cancel_pending()
		_voice.stop_speaking()


func _cancel_stream() -> void:
	if is_instance_valid(_streaming_msg_label):
		_streaming_msg_label.get_parent().get_parent().queue_free()
	_streaming_msg_label = null
	_streaming_mode = ""
	_voice.stop_speaking()
	_toast_timer.stop()
	%ToastCard.visible = false


func _update_card_bounds() -> void:
	%Card.offset_top = 134.0 if GameState.is_online else 98.0
	%Card.offset_bottom = -98.0 if GameState.is_online else -20.0
	%ToastCard.offset_top = 138.0 if GameState.is_online else 102.0
	%ToastCard.offset_bottom = 228.0 if GameState.is_online else 192.0


func _on_level_loaded(_number: int, _total: int, _title: String) -> void:
	_last_match_id = GameState.match_id
	_reset_conversation()


func _on_match_closed(_winner_id: int, _is_draw: bool, _scores: Dictionary) -> void:
	close_chat()


func _on_session_exited(_reason: String) -> void:
	close_chat()


func _reset_conversation() -> void:
	_voice.stop_speaking()
	_streaming_msg_label = null
	_streaming_mode = ""
	%InputEdit.clear()
	for child in %Messages.get_children():
		child.queue_free()
	%ToastCard.visible = false
	if is_instance_valid(_toast_timer):
		_toast_timer.stop()
	%StatusLabel.text = "Muted" if Preferences.assistant_muted else "Ready"
	%SendBtn.disabled = false


func _on_send_pressed() -> void:
	var text := str(%InputEdit.text).strip_edges()
	if text.is_empty():
		return
	if _submit_question(text):
		%InputEdit.clear()


func _submit_question(question: String) -> bool:
	var clean := question.strip_edges().left(300)
	var snapshot := _capture_snapshot()
	var local_id: int = GameState.local_peer_id if GameState.is_online else 1
	if clean.is_empty() or not AIManager.can_submit_chat(clean, snapshot, local_id):
		return false
	var parent := get_parent()
	if is_instance_valid(parent) and parent.has_method("_reset_idle_timer"):
		parent.call("_reset_idle_timer", false)
	_voice.stop_speaking()
	_append_player_message(clean)
	AIManager.ask(clean, snapshot, local_id)
	return true


func _capture_snapshot() -> Dictionary:
	var parent := get_parent()
	if is_instance_valid(parent) and parent.has_method("get_ai_snapshot"):
		return parent.call("get_ai_snapshot")
	return GameSnapshot.capture(parent)


func _on_ai_status_changed(is_loading: bool, status_text: String) -> void:
	%StatusLabel.text = status_text
	var waiting := is_loading and AIManager.chat_is_busy()
	for button in [%SendBtn, %QuickBestBtn, %QuickWeakBtn, %QuickStatusBtn]:
		button.disabled = waiting


func _on_ai_response_updated(player_id: int, partial_text: String, mode: String, persona: String) -> void:
	var expected_id: int = GameState.local_peer_id if GameState.is_online else 1
	if player_id != expected_id or Preferences.assistant_muted:
		return
	if partial_text.is_empty():
		return
	if _streaming_msg_label == null or not is_instance_valid(_streaming_msg_label) or _streaming_mode != mode:
		_streaming_mode = mode
		_streaming_msg_label = _append_coach_message(partial_text, {"persona": persona})
	else:
		_streaming_msg_label.text = partial_text
		_scroll_to_bottom.call_deferred()
	if is_open or mode != "chat":
		_voice.narrate(partial_text, persona, false)
	if not is_open and (mode == "greeting" or mode == "event"):
		_show_toast(_speaker_name(persona), partial_text, false)


func _on_ai_response(player_id: int, data: Dictionary) -> void:
	var expected_id: int = GameState.local_peer_id if GameState.is_online else 1
	if player_id != expected_id:
		return
	var source := str(data.get("source", ""))
	if Preferences.assistant_muted and source != "muted":
		return
	var reply := str(data.get("reply", "")).strip_edges()
	if reply.is_empty():
		_streaming_msg_label = null
		return
	var mode := str(data.get("mode", "chat"))
	var persona := str(data.get("persona", Preferences.assistant_bird))
	if _streaming_msg_label != null and is_instance_valid(_streaming_msg_label) and _streaming_mode == mode:
		_streaming_msg_label.text = reply
		_scroll_to_bottom.call_deferred()
	else:
		_append_coach_message(reply, data)
	_streaming_msg_label = null
	_streaming_mode = ""
	if source == "error":
		_voice.stop_speaking()
		return
	if not is_open and (mode == "greeting" or mode == "event") and not Preferences.assistant_muted and source != "muted":
		_show_toast(_speaker_name(persona), reply, true)
	if not Preferences.assistant_muted and source != "muted" and (is_open or mode != "chat"):
		_voice.narrate(reply, persona, true)


func _on_mute_toggled(muted: bool) -> void:
	Preferences.set_assistant_muted(muted)
	if muted:
		_streaming_msg_label = null
		_streaming_mode = ""
		_voice.stop_speaking()
		%ToastCard.visible = false
		if is_instance_valid(_toast_timer):
			_toast_timer.stop()
		%StatusLabel.text = "Muted"
	else:
		%StatusLabel.text = "Ready"


func _on_voice_toggled(enabled: bool) -> void:
	Preferences.set_assistant_tts(enabled)
	_voice.tts_enabled = enabled
	%VoiceBtn.text = "Voice" if enabled else "No TTS"
	if not enabled:
		_voice.stop_speaking()


func _sync_assistant_ui() -> void:
	var bird_name := Preferences.get_assistant_bird_name()
	if is_instance_valid(%Title):
		%Title.text = "%s COACH" % bird_name.to_upper()
	if is_instance_valid(%Avatar):
		var tex := load(Preferences.get_bird_texture_path()) as Texture2D
		if tex != null:
			%Avatar.texture = tex
	if is_instance_valid(%InputEdit):
		%InputEdit.placeholder_text = "Ask %s for advice..." % bird_name
	if is_instance_valid(%MuteBtn):
		%MuteBtn.set_pressed_no_signal(Preferences.assistant_muted)
		%MuteBtn.text = "Muted" if Preferences.assistant_muted else "Mute"
	if is_instance_valid(%VoiceBtn):
		_voice.tts_enabled = Preferences.assistant_tts
		%VoiceBtn.set_pressed_no_signal(Preferences.assistant_tts)
		%VoiceBtn.text = "Voice" if Preferences.assistant_tts else "No TTS"
	if Preferences.assistant_muted and is_instance_valid(%StatusLabel):
		%StatusLabel.text = "Muted"


func _show_toast(speaker: String, text: String, start_auto_hide: bool = true) -> void:
	if not is_instance_valid(%ToastCard):
		return
	%ToastSpeaker.text = speaker.to_upper()
	%ToastLabel.text = text
	%ToastCard.visible = true
	if is_instance_valid(_toast_timer):
		if start_auto_hide:
			_toast_timer.start(8.0)
		else:
			_toast_timer.stop()


func _append_player_message(text: String) -> void:
	var bubble := _make_bubble("You", text, Color("e7ead2"), HORIZONTAL_ALIGNMENT_RIGHT)
	%Messages.add_child(bubble)
	_scroll_to_bottom.call_deferred()


func _speaker_name(persona_id: String = "") -> String:
	var key := persona_id if not persona_id.is_empty() else Preferences.assistant_bird
	return str(Preferences.BIRD_LABELS.get(key, Preferences.get_assistant_bird_name()))


# Display natural advice without technical metadata; return msg label so tokens can stream live.
func _append_coach_message(text: String, meta: Dictionary) -> Label:
	var speaker := _speaker_name(str(meta.get("persona", Preferences.assistant_bird)))
	var bubble := _make_bubble(speaker, text, Color("f5ead0"), HORIZONTAL_ALIGNMENT_LEFT)
	%Messages.add_child(bubble)
	_scroll_to_bottom.call_deferred()
	return bubble.get_meta("msg_label") as Label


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
		Color("5c6244") if speaker == "You" else Color("8a4a2b")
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
	box.set_meta("msg_label", msg)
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
	var toast_panel := UIStyle.panel(Color("fff8e8"), 14, 12)
	toast_panel.shadow_size = 3
	%ToastCard.add_theme_stylebox_override("panel", toast_panel)
	%ToastSpeaker.add_theme_color_override("font_color", Color("8a4a2b"))
	%ToastLabel.add_theme_color_override("font_color", UIStyle.INK)
	for btn in [%MuteBtn, %VoiceBtn, %CloseBtn, %QuickBestBtn, %QuickWeakBtn, %QuickStatusBtn, %MicBtn, %SendBtn]:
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
	%CloseBtn.add_theme_font_size_override("font_size", 14)
	%CloseBtn.custom_minimum_size = Vector2(60, 36)

	var focus_box := input_box.duplicate() as StyleBoxFlat
	focus_box.border_color = Color("e5a539")
	focus_box.set_border_width_all(3)
	focus_box.shadow_size = 0
	%InputEdit.add_theme_stylebox_override("focus", focus_box)
