extends CanvasLayer

signal closed
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const UIStyle = preload("res://scenes/ui/GameUI.gd")


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UIStyle.get_theme()
	var shade := ColorRect.new()
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.1, 0.16, 0.13, 0.7)
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(740, 500)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)
	var title := Label.new()
	title.text = "HOW TO PLAY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	content.add_child(title)
	for rule in [
		"PULL BACK\nDrag the bird backwards. Release to fire.",
		"BRING IT DOWN\nClear every pig. Hit supports to collapse a fort.",
		"MAKE EACH BIRD COUNT\nUnused birds earn 500 points each after a clear.",
		"DUEL CARDS\nClick a card or press 1-7. Powers activate automatically. Wall materials are hidden. Watch for cracks.",
		"FORTRESS CUP\n%d rounds, 60 seconds per turn. Win the most rounds to take the cup. Total points break ties." % Series.ROUNDS,
	]:
		var label := Label.new()
		label.text = rule
		label.custom_minimum_size.x = 680
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 17)
		content.add_child(label)
	var controls := Label.new()
	controls.text = "A/D: ANGLE   W/S: POWER   SPACE: FIRE   ESC: MENU"
	controls.add_theme_font_size_override("font_size", 16)
	content.add_child(controls)
	var close := Button.new()
	close.name = "CloseHelp"
	close.text = "Got it"
	close.theme_type_variation = &"Primary"
	close.pressed.connect(close_help)
	content.add_child(close)
	UIStyle.bind_buttons(self)
	close.grab_focus.call_deferred()
	UIStyle.appear(panel)


func close_help() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		close_help()
