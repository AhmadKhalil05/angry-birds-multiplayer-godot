extends Control

const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
const UIStyle = preload("res://scenes/ui/GameUI.gd")
const MenuSky = preload("res://scenes/game/levels/DuelSky.gd")
const PLACES := ["Meadow", "Glow grove", "Dunes", "Rainfall", "Ember hills", "Mesa", "Frost", "Aurora"]
const INK := Color("181f40")
static var season := 0
var _sky: Node2D
var _place: Label
var _dots: HBoxContainer
var _switch_time := 0.0
var _manual := false
var is_navigating := false
var help_panel: CanvasLayer


func _ready() -> void:
	theme = UIStyle.get_theme()
	GameState.current_phase = GameState.Phase.MENU
	AudioManager.play_music("menu")
	$VBox/PlayBtn.pressed.connect(_on_play_pressed)
	$VBox/LobbyBtn.pressed.connect(func(): _navigate("res://scenes/ui/Lobby.tscn"))
	$VBox/SettingsBtn.pressed.connect(func(): _navigate("res://scenes/ui/Settings.tscn"))
	$VBox/QuitBtn.pressed.connect(func(): get_tree().quit())
	var help := Button.new()
	help.name = "HelpBtn"
	help.text = "How to play"
	help.custom_minimum_size.y = 48
	help.pressed.connect(_open_help)
	$VBox.add_child(help)
	$VBox.move_child(help, 3)
	_build_scenery()
	_style_menu()
	UIStyle.bind_buttons(self)
	$VBox/PlayBtn.grab_focus()
	UIStyle.appear($VBox)


func _open_help() -> void:
	if is_instance_valid(help_panel): return
	help_panel = CanvasLayer.new()
	help_panel.set_script(preload("res://scenes/ui/HowToPlay.gd"))
	help_panel.closed.connect(func(): $VBox/HelpBtn.grab_focus.call_deferred())
	add_child(help_panel)


func _on_play_pressed() -> void:
	NetworkManager.leave()
	GameState.reset()
	_navigate("res://scenes/ui/LevelSelect.tscn")


func _navigate(path: String) -> void:
	if is_navigating:
		return
	is_navigating = true
	Navigation.go_to(get_tree(), path)


func _style_menu() -> void:
	for label in [$VBox/Title,$VBox/Title/Cup]:
		label.add_theme_color_override("font_shadow_color", Color("101a37",0.8))
		label.add_theme_constant_override("shadow_offset_y",7)
		label.add_theme_constant_override("shadow_outline_size",13)
	$VBox/Title.pivot_offset = Vector2(201,81)
	$VBox/Title.rotation = -0.055
	_button($VBox/PlayBtn, Color("ffbf34"), INK)
	$VBox/PlayBtn.add_theme_font_size_override("font_size",28)
	_button($VBox/LobbyBtn, Color("2d62bb"),Color.WHITE)
	for secondary in [$VBox/HelpBtn, $VBox/SettingsBtn, $VBox/QuitBtn]:
		_button(secondary, Color("fff5d8"), INK)
		secondary.add_theme_font_size_override("font_size",19)


func _button(button: Button, fill: Color, text: Color) -> void:
	for key in ["normal","hover","pressed"]:
		var box := UIStyle.panel(fill,17,8)
		box.set_border_width_all(3)
		box.border_width_bottom = 3 if key == "pressed" else 6
		box.border_color = INK
		box.shadow_color = Color(INK,0.20)
		box.shadow_size = 3
		box.shadow_offset = Vector2(0,3)
		if key == "hover": box.bg_color = fill.lightened(0.17)
		if key == "pressed": box.bg_color = fill.darkened(0.1)
		button.add_theme_stylebox_override(key,box)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(key,text)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.set_corner_radius_all(17)
	focus.set_border_width_all(3)
	focus.border_color = Color("fffef3")
	button.add_theme_stylebox_override("focus",focus)


func _build_scenery() -> void:
	var switcher := HBoxContainer.new()
	switcher.name = "Weather"
	switcher.position = Vector2(152,578)
	switcher.size = Vector2(412,62)
	switcher.add_theme_constant_override("separation",10)
	add_child(switcher)
	for step in [-1,1]:
		var arrow := Button.new()
		arrow.name = "Prev" if step < 0 else "Next"
		arrow.text = "‹" if step < 0 else "›"
		arrow.tooltip_text = "Previous landscape" if step < 0 else "Next landscape"
		arrow.add_theme_font_override("font",ThemeDB.fallback_font)
		arrow.add_theme_font_size_override("font_size",32)
		arrow.custom_minimum_size = Vector2(62,60)
		arrow.pressed.connect(switch_world.bind(step))
		_button(arrow,Color("fff4d6"),INK)
		switcher.add_child(arrow)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",UIStyle.panel(INK,18,6))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation",7)
	_place = Label.new()
	_place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place.add_theme_color_override("font_color", Color("fffbde"))
	_place.add_theme_font_size_override("font_size",20)
	stack.add_child(_place)
	_dots = HBoxContainer.new()
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.add_theme_constant_override("separation",6)
	for i in PLACES.size():
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(12,4)
		_dots.add_child(pip)
	stack.add_child(_dots)
	card.add_child(stack)
	switcher.add_child(card)
	switcher.move_child(card,1)
	switch_world(0,false)


func switch_world(step: int, manual := true) -> void:
	if is_instance_valid(help_panel) or is_navigating: return
	_manual = manual
	_switch_time = 0
	season = posmod(season+step,PLACES.size())
	var previous := _sky
	_sky = MenuSky.new()
	_sky.biome = season
	_sky.menu_landscape = true
	add_child(_sky)
	move_child(_sky,0)
	_place.text = PLACES[season]
	for pip in _dots.get_children():
		pip.color = Color("ffca44") if pip.get_index() == season else Color("5f6b8f")
	$Flock.accent = MenuSky.HORIZON[season]
	if is_instance_valid(previous):
		$Flock.energy = 1.0
		var transition := create_tween()
		transition.tween_property(previous,"modulate:a",0.0,0.48).set_trans(Tween.TRANS_SINE)
		transition.tween_callback(previous.queue_free)


func _process(delta: float) -> void:
	if _manual or is_instance_valid(help_panel) or is_navigating: return
	_switch_time += delta
	if _switch_time >= 7.5: switch_world(1,false)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_page_up") or event.is_action_pressed("ui_page_down"):
		switch_world(1 if event.is_action_pressed("ui_page_down") else -1)
		get_viewport().set_input_as_handled()
