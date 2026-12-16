extends CanvasLayer

signal closed
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const Portrait = preload("res://scenes/ui/FlockPortrait.gd")
const UIStyle = preload("res://scenes/ui/GameUI.gd")


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := ColorRect.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UIStyle.get_theme()
	root.color = Color(0.1, 0.16, 0.13, 0.7)
	var center := Control.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "Rules"
	panel.custom_minimum_size.x = 900
	center.add_child(panel)
	var content := VBoxContainer.new()
	panel.add_child(content)
	var title := Label.new()
	title.text = "HOW TO PLAY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	content.add_child(title)
	content.add_theme_constant_override("separation", 10)
	var columns := HBoxContainer.new()
	content.add_child(columns)
	_add_rules(columns, Draft.NOVA, "Aim & score", Color("ffe7ce"), [
		"Pull back on the bird.\nRelease to launch.",
		"Knock out the supports.\nClear every pig to win.",
		"Each bird you save earns\n500 points after a clear.",
	])
	_add_rules(columns, Draft.TRIO, "Duel", Color("d9f2ee"), [
		"Click a card or press 1-7.\nPowers trigger automatically.",
		"Wall materials are hidden.\nWatch for cracks.",
		"%d cup rounds. 60 seconds per turn.\nMost wins first, then total points." % Series.ROUNDS,
	])
	var controls := Label.new()
	controls.text = "A/D   Angle       W/S   Power       Space   Launch       Esc   Menu"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_theme_font_size_override("font_size", 16)
	content.add_child(controls)
	var close := Button.new()
	close.name = "CloseHelp"
	close.text = "Got it"
	close.custom_minimum_size.x = 240
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.theme_type_variation = &"Primary"
	close.pressed.connect(close_help)
	content.add_child(close)
	UIStyle.bind_buttons(self)
	close.grab_focus.call_deferred()
	var fit := _fit_rules.bind(center, panel)
	center.resized.connect(fit)
	panel.minimum_size_changed.connect(fit)
	fit.call()
	UIStyle.appear(center)


func _fit_rules(frame: Control, panel: Control) -> void:
	# Font metrics vary between platforms. Fit the complete panel with equal margins.
	var available := frame.size - Vector2(64, 64)
	if available.x <= 0 or available.y <= 0: return
	panel.reset_size()
	if panel.size.y <= 0: return
	var ratio := available / panel.size
	panel.scale = Vector2.ONE * minf(1.0, minf(ratio.x, ratio.y))
	panel.position = ((frame.size - panel.size * panel.scale) * 0.5).round()


func _add_rules(columns: HBoxContainer, kind: int, heading: String, tint: Color, rules: Array) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UIStyle.panel(tint, 14, 18))
	columns.add_child(card)
	var stack := VBoxContainer.new()
	card.add_child(stack)
	stack.add_theme_constant_override("separation", 10)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(header)
	var bird := Portrait.new()
	bird.kind = kind
	bird.mirrored = kind == Draft.TRIO
	bird.custom_minimum_size = Vector2(60, 58)
	header.add_child(bird)
	var title := Label.new()
	title.text = heading
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title)
	for rule in rules:
		var label := Label.new()
		label.text = rule
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", ThemeDB.fallback_font)
		label.add_theme_font_size_override("font_size", 19)
		stack.add_child(label)


func close_help() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		close_help()
