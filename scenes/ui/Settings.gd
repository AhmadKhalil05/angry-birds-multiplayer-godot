extends Control

signal back_requested
const UIStyle = preload("res://scenes/ui/GameUI.gd")
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
const VoiceBridgeScript = preload("res://scripts/ai/VoiceBridge.gd")
var opened_from_pause := false
var _leaving := false
var _voice_option_ids: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UIStyle.get_theme()
	$BackgroundImage.visible = not opened_from_pause
	$Shade.color = Color(0.14, 0.2, 0.12, 0.6) if opened_from_pause else Color(0, 0, 0, 0)
	for entry in [["master", %VolumeSlider, %MasterValue, Preferences.master_volume], ["music", %MusicSlider, %MusicValue, Preferences.music_volume], ["effects", %EffectsSlider, %EffectsValue, Preferences.effects_volume]]:
		var channel: String = entry[0]
		var slider: HSlider = entry[1]
		var value_label: Label = entry[2]
		slider.set_value_no_signal(entry[3])
		value_label.text = "%d%%" % roundi(slider.value * 100)
		slider.value_changed.connect(_change_volume.bind(channel, value_label))

	_populate_birds()
	_populate_voices()
	%TestVoiceBtn.pressed.connect(func(): VoiceBridgeScript.preview_sound_set())
	%SlingshotBirdCheck.set_pressed_no_signal(Preferences.apply_bird_to_slingshot)
	%SlingshotBirdCheck.toggled.connect(Preferences.set_apply_bird_to_slingshot)
	%FullscreenCheck.set_pressed_no_signal(Preferences.fullscreen)
	%FullscreenCheck.toggled.connect(Preferences.set_fullscreen)
	$VBox/BackBtn.pressed.connect(_back)
	_apply_compact_styles()
	UIStyle.bind_buttons(self)
	_fit_panel_to_vbox()
	$VBox/BackBtn.grab_focus()
	UIStyle.appear($Panel)
	UIStyle.appear($VBox)


func _apply_compact_styles() -> void:
	for check in [%SlingshotBirdCheck, %FullscreenCheck]:
		check.add_theme_font_size_override("font_size", 16)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var fill := Color("f5ead0") if state != "hover" else Color("f5ead0").lightened(0.08)
			var box := UIStyle.panel(fill, 10, 10)
			box.content_margin_top = 4
			box.content_margin_bottom = 4
			box.shadow_size = 0 if state == "pressed" else 1
			check.add_theme_stylebox_override(state, box)
	for ob in [%BirdSelect, %VoiceSelect]:
		ob.add_theme_font_size_override("font_size", 17)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var fill := Color("f5ead0") if state != "hover" else Color("f5ead0").lightened(0.08)
			var box := UIStyle.panel(fill, 10, 12)
			box.content_margin_top = 4
			box.content_margin_bottom = 4
			box.shadow_size = 0 if state == "pressed" else 1
			ob.add_theme_stylebox_override(state, box)
	var test_box := UIStyle.panel(Color("f5ead0"), 10, 12)
	test_box.content_margin_top = 4
	test_box.content_margin_bottom = 4
	test_box.shadow_size = 1
	%TestVoiceBtn.add_theme_stylebox_override("normal", test_box)
	%TestVoiceBtn.add_theme_stylebox_override("hover", test_box.duplicate())
	%TestVoiceBtn.add_theme_stylebox_override("pressed", test_box.duplicate())


func _fit_panel_to_vbox() -> void:
	var need: Vector2 = $VBox.get_combined_minimum_size()
	var vw := clampf(maxf(500.0, need.x), 500.0, 820.0)
	var vh := need.y
	$VBox.offset_left = -vw * 0.5
	$VBox.offset_right = vw * 0.5
	$VBox.offset_top = -vh * 0.5
	$VBox.offset_bottom = vh * 0.5
	$Panel.offset_left = -vw * 0.5 - 30.0
	$Panel.offset_right = vw * 0.5 + 30.0
	$Panel.offset_top = -vh * 0.5 - 18.0
	$Panel.offset_bottom = vh * 0.5 + 18.0
	$VBox.size = Vector2(vw, vh)
	$Panel.size = Vector2(vw + 60.0, vh + 36.0)


func _populate_voices() -> void:
	%VoiceSelect.clear()
	_voice_option_ids.clear()
	var options: Array = VoiceBridgeScript.get_available_voice_options()
	for i in range(options.size()):
		var opt: Dictionary = options[i]
		var vid := str(opt.get("id", "match_bird"))
		_voice_option_ids.append(vid)
		%VoiceSelect.add_item(str(opt.get("label", vid)), i)
	var idx := _voice_option_ids.find(Preferences.assistant_voice)
	%VoiceSelect.select(maxi(0, idx))
	%VoiceSelect.item_selected.connect(_on_voice_selected)


func _on_voice_selected(index: int) -> void:
	if index < 0 or index >= _voice_option_ids.size():
		return
	Preferences.set_assistant_voice(_voice_option_ids[index])
	VoiceBridgeScript.preview_sound_set()


func _populate_birds() -> void:
	%BirdSelect.clear()
	for i in range(Preferences.VALID_BIRDS.size()):
		var bird_id: String = Preferences.VALID_BIRDS[i]
		%BirdSelect.add_item(str(Preferences.BIRD_LABELS.get(bird_id, bird_id.capitalize())), i)
	var current_idx := Preferences.VALID_BIRDS.find(Preferences.assistant_bird)
	%BirdSelect.select(maxi(0, current_idx))
	%BirdSelect.item_selected.connect(_on_bird_selected)
	_refresh_bird_preview()


func _on_bird_selected(index: int) -> void:
	if index < 0 or index >= Preferences.VALID_BIRDS.size():
		return
	Preferences.set_assistant_bird(Preferences.VALID_BIRDS[index])
	_refresh_bird_preview()


func _refresh_bird_preview() -> void:
	var tex := load(Preferences.get_bird_texture_path()) as Texture2D
	if tex != null:
		%BirdPreview.texture = tex


func _change_volume(value: float, channel: String, value_label: Label) -> void:
	value_label.text = "%d%%" % roundi(value * 100)
	Preferences.set_volume(channel, value)


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	if opened_from_pause:
		back_requested.emit()
	else:
		Navigation.go_to(get_tree(), "res://scenes/ui/MainMenu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_back()
