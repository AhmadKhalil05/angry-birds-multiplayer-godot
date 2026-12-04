
extends CanvasLayer

const SettingsScene = preload("res://scenes/ui/Settings.tscn")
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")

const UIFont = preload("res://assets/fonts/Kenney Future.ttf")

const ClickSound = preload("res://assets/audio/ui/click_001.ogg")
const HoverSound = preload("res://assets/audio/ui/tick_001.ogg")

var settings_panel: Control = null
var background_panel: Panel

var click_player: AudioStreamPlayer
var hover_player: AudioStreamPlayer

var button_tweens: Dictionary = {}
var menu_tween: Tween
var is_transitioning: bool = false


func _ready() -> void:

	process_mode = Node.PROCESS_MODE_ALWAYS

	$VBox/ResumeBtn.pressed.connect(_on_resume_pressed)
	$VBox/SettingsBtn.pressed.connect(_on_settings_pressed)
	$VBox/QuitBtn.pressed.connect(_on_quit_pressed)

	EventBus.pause_toggled.connect(_on_pause_toggled)

	_setup_audio()
	_setup_ui()

	hide()


# ============================================================
# AUDIO
# ============================================================

func _setup_audio() -> void:

	click_player = AudioStreamPlayer.new()
	click_player.stream = ClickSound
	click_player.volume_db = -5.0
	add_child(click_player)

	hover_player = AudioStreamPlayer.new()
	hover_player.stream = HoverSound
	hover_player.volume_db = -12.0
	add_child(hover_player)


# ============================================================
# PAUSE DESIGN
# ============================================================

func _setup_ui() -> void:

	# Dark transparent overlay
	$Overlay.color = Color(0, 0, 0, 0.65)

	$Overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	$Overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	# Create background panel
	_create_background_panel()

	# Setup menu layout
	var menu: VBoxContainer = $VBox

	menu.anchor_left = 0.5
	menu.anchor_right = 0.5
	menu.anchor_top = 0.5
	menu.anchor_bottom = 0.5

	menu.offset_left = -180
	menu.offset_right = 180
	menu.offset_top = -165
	menu.offset_bottom = 165

	menu.alignment = BoxContainer.ALIGNMENT_CENTER

	menu.add_theme_constant_override(
		"separation", 18
	)

	# Style title
	var title: Label = $VBox/Title

	title.text = "PAUSED"

	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	title.add_theme_font_override("font", UIFont)
	title.add_theme_font_size_override("font_size", 42)

	title.add_theme_color_override(
		"font_color", Color("#D62828")
	)

	title.add_theme_color_override(
		"font_outline_color", Color.BLACK
	)

	title.add_theme_constant_override(
		"outline_size", 5
	)

	# Style buttons
	_style_button(
		$VBox/ResumeBtn,
		Color("#79B72C")
	)

	_style_button(
		$VBox/SettingsBtn,
		Color("#419FDA")
	)

	_style_button(
		$VBox/QuitBtn,
		Color("#DB4242")
	)


# ============================================================
# BACKGROUND PANEL
# ============================================================

func _create_background_panel() -> void:

	background_panel = Panel.new()
	background_panel.name = "PausePanel"

	background_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	add_child(background_panel)

	background_panel.anchor_left = 0.5
	background_panel.anchor_right = 0.5

	background_panel.anchor_top = 0.5
	background_panel.anchor_bottom = 0.5

	background_panel.offset_left = -220
	background_panel.offset_right = 220

	background_panel.offset_top = -195
	background_panel.offset_bottom = 195

	var style = StyleBoxFlat.new()

	style.bg_color = Color("#FFF2CB")

	style.set_corner_radius_all(28)

	style.set_border_width_all(5)
	style.border_color = Color("#936229")

	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 12
	style.shadow_offset = Vector2(0, 8)

	background_panel.add_theme_stylebox_override(
		"panel", style
	)

	# Place panel behind buttons
	move_child(
		background_panel,
		$VBox.get_index()
	)


# ============================================================
# BUTTON DESIGN
# ============================================================

func _style_button(button: Button, color: Color) -> void:

	button.custom_minimum_size = Vector2(0, 60)

	button.add_theme_font_override("font", UIFont)
	button.add_theme_font_size_override("font_size", 24)

	button.add_theme_color_override(
		"font_color", Color.WHITE
	)

	button.add_theme_color_override(
		"font_hover_color", Color.WHITE
	)

	button.add_theme_color_override(
		"font_pressed_color", Color.WHITE
	)

	button.add_theme_color_override(
		"font_focus_color", Color.WHITE
	)

	button.add_theme_color_override(
		"font_outline_color", Color.BLACK
	)

	button.add_theme_constant_override(
		"outline_size", 4
	)

	button.add_theme_stylebox_override(
		"normal", _create_style(color)
	)

	button.add_theme_stylebox_override(
		"hover", _create_style(color.lightened(0.2))
	)

	button.add_theme_stylebox_override(
		"pressed", _create_style(color.darkened(0.2))
	)

	var focus_style = StyleBoxFlat.new()
	focus_style.bg_color = Color.TRANSPARENT
	focus_style.set_corner_radius_all(14)
	focus_style.set_border_width_all(3)
	focus_style.border_color = Color.WHITE

	button.add_theme_stylebox_override(
		"focus", focus_style
	)

	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	button.mouse_entered.connect(
		_on_button_hover.bind(button)
	)

	button.mouse_exited.connect(
		_on_button_exit.bind(button)
	)


func _create_style(color: Color) -> StyleBoxFlat:

	var style = StyleBoxFlat.new()

	style.bg_color = color

	style.set_corner_radius_all(14)

	style.set_border_width_all(3)
	style.border_color = color.darkened(0.45)

	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 4)

	return style


# ============================================================
# BUTTON ANIMATION
# ============================================================

func _on_button_hover(button: Button) -> void:

	if is_transitioning:
		return

	hover_player.play()

	button.pivot_offset = button.size / 2.0

	_animate_button(
		button, Vector2(1.04, 1.04)
	)


func _on_button_exit(button: Button) -> void:

	_animate_button(button, Vector2.ONE)


func _animate_button(
	button: Button,
	target_scale: Vector2
) -> void:

	if button_tweens.has(button):

		var old_tween: Tween = button_tweens[button]

		if old_tween.is_valid():
			old_tween.kill()

	var tween = create_tween()

	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)

	button_tweens[button] = tween

	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)

	tween.tween_property(
		button,
		"scale",
		target_scale,
		0.15
	)


# ============================================================
# MENU ANIMATION
# ============================================================

func _animate_menu() -> void:

	if menu_tween != null and menu_tween.is_valid():
		menu_tween.kill()

	$VBox.pivot_offset = $VBox.size / 2.0

	background_panel.pivot_offset = (
		background_panel.size / 2.0
	)

	$VBox.scale = Vector2(0.85, 0.85)
	background_panel.scale = Vector2(0.85, 0.85)

	menu_tween = create_tween()

	menu_tween.set_pause_mode(
		Tween.TWEEN_PAUSE_PROCESS
	)

	menu_tween.set_trans(Tween.TRANS_BACK)
	menu_tween.set_ease(Tween.EASE_OUT)

	menu_tween.tween_property(
		$VBox,
		"scale",
		Vector2.ONE,
		0.3
	)

	menu_tween.parallel().tween_property(
		background_panel,
		"scale",
		Vector2.ONE,
		0.3
	)


# ============================================================
# PAUSE FUNCTIONALITY
# ============================================================

func _on_pause_toggled(is_paused: bool) -> void:

	visible = is_paused
	get_tree().paused = is_paused

	if is_paused:
		_animate_menu()


func _on_resume_pressed() -> void:

	if is_transitioning:
		return

	is_transitioning = true

	click_player.play()

	await get_tree().create_timer(0.18, true).timeout

	is_transitioning = false

	EventBus.pause_toggled.emit(false)


# ============================================================
# SETTINGS
# ============================================================

func _on_settings_pressed() -> void:

	if is_instance_valid(settings_panel):
		return

	if is_transitioning:
		return

	is_transitioning = true

	click_player.play()

	await get_tree().create_timer(0.18, true).timeout

	settings_panel = SettingsScene.instantiate()

	settings_panel.process_mode = Node.PROCESS_MODE_ALWAYS

	settings_panel.opened_from_pause = true

	settings_panel.back_requested.connect(
		_on_settings_back
	)

	$VBox.hide()
	$Overlay.hide()
	background_panel.hide()

	add_child(settings_panel)

	is_transitioning = false


func _on_settings_back() -> void:

	settings_panel.queue_free()
	settings_panel = null

	$Overlay.show()
	background_panel.show()
	$VBox.show()

	_animate_menu()


# ============================================================
# QUIT TO MENU
# ============================================================

func _on_quit_pressed() -> void:

	if is_transitioning:
		return

	is_transitioning = true

	click_player.play()

	await get_tree().create_timer(0.18, true).timeout

	get_tree().paused = false

	Navigation.go_to(
		get_tree(),
		"res://scenes/ui/MainMenu.tscn"
	)
