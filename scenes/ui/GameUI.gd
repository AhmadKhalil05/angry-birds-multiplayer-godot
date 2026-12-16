extends RefCounted

const FONT = preload("res://assets/fonts/Kenney Future.ttf")
const TITLE_FONT = preload("res://assets/fonts/Kenney Rocket Square.ttf")
const INK := Color("403727")
const PAPER := Color("fff8e6")


static func get_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 21
	theme.set_color("font_color", "Label", INK)
	theme.set_constant("separation", "VBoxContainer", 14)
	theme.set_constant("separation", "HBoxContainer", 14)
	theme.set_stylebox("panel", "PanelContainer", panel())
	for variant in ["Button", "Primary", "Quiet"]:
		if variant != "Button":
			theme.set_type_variation(variant, "Button")
		var fill := Color("e7ead2")
		if variant == "Primary":
			fill = Color("d74532")
		elif variant == "Quiet":
			fill = Color("f5ead0")
		for state in ["normal", "hover", "pressed", "disabled"]:
			var color := fill
			if state == "hover": color = fill.lightened(0.12)
			if state == "pressed": color = fill.darkened(0.1)
			if state == "disabled": color = fill.darkened(0.05)
			var box := panel(color, 12, 16)
			box.shadow_size = 0 if state == "pressed" else 2
			theme.set_stylebox(state, variant, box)
		var focus := StyleBoxFlat.new()
		focus.bg_color = Color.TRANSPARENT
		focus.set_corner_radius_all(12)
		focus.set_border_width_all(3)
		focus.border_color = Color("e5a539")
		theme.set_stylebox("focus", variant, focus)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			theme.set_color(state, variant, Color.WHITE if variant == "Primary" else INK)
		theme.set_color("font_disabled_color", variant, Color("9c9989"))
		theme.set_font_size("font_size", variant, 22)

	for state in ["normal", "hover", "pressed", "disabled"]:
		var fill := Color("f5ead0")
		if state == "hover": fill = fill.lightened(0.08)
		elif state == "pressed": fill = fill.darkened(0.08)
		var ob_box := panel(fill, 10, 12)
		ob_box.shadow_size = 0 if state == "pressed" else 2
		theme.set_stylebox(state, "OptionButton", ob_box)
	theme.set_stylebox("focus", "OptionButton", theme.get_stylebox("focus", "Quiet"))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		theme.set_color(state, "OptionButton", INK)
	theme.set_font_size("font_size", "OptionButton", 17)

	var menu_panel := panel(Color("fff8e6"), 12, 10)
	menu_panel.shadow_size = 4
	theme.set_stylebox("panel", "PopupMenu", menu_panel)
	var menu_hover := panel(Color("e7ead2"), 8, 8)
	menu_hover.shadow_size = 0
	theme.set_stylebox("hover", "PopupMenu", menu_hover)
	theme.set_color("font_color", "PopupMenu", INK)
	theme.set_color("font_hover_color", "PopupMenu", INK)
	theme.set_font_size("font_size", "PopupMenu", 17)
	return theme


static func panel(color: Color = PAPER, radius: int = 20, margin: int = 28) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_border_width_all(2)
	box.border_color = Color("9a8054")
	box.shadow_color = Color(0.21, 0.25, 0.12, 0.16)
	box.shadow_size = 8
	box.shadow_offset = Vector2(0, 6)
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = margin * 0.65
	box.content_margin_bottom = margin * 0.65
	return box


static func bind_buttons(root: Node) -> void:
	for node in root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.mouse_entered.connect(func():
			if not button.disabled:
				AudioManager.play_sound("hover")
		)
		button.pressed.connect(func(): AudioManager.play_sound("click"))


static func appear(control: Control) -> void:
	control.pivot_offset = control.size * 0.5
	control.scale = Vector2(0.96, 0.96)
	control.modulate.a = 0.0
	var tween := control.create_tween().set_parallel()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, 0.2)
	tween.tween_property(control, "modulate:a", 1.0, 0.15)
