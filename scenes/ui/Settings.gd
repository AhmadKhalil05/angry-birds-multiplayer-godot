
extends Control

signal back_requested

var opened_from_pause: bool = false

const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
const SAVE_PATH := "user://settings.cfg"

# Font
const UIFont = preload("res://assets/fonts/Kenney Future.ttf")

# Original UI Assets
const PanelTexture = preload("res://assets/ui/Panels And Elements/panel-9sliced.png")

const SettingsIcon = preload("res://assets/ui/Icons/IconSettings.png")
const SoundOnIcon = preload("res://assets/ui/Icons/IconSoundON02.png")
const SoundOffIcon = preload("res://assets/ui/Icons/IconSoundOFF.png")

const FullscreenIcon = preload("res://assets/ui/Panels And Elements/FullscreenIcon01.png")
const BackTexture = preload("res://assets/ui/Buttons/button_back.png")

# Original Slider Assets
const SliderTrack = preload("res://assets/ui/Panels And Elements/loadingbar_BASE.png")
const SliderFill = preload("res://assets/ui/Panels And Elements/loadingbar_FILL.png")
const SliderGrabber = preload("res://assets/ui/Panels And Elements/loadingbar_TOP.png")

const SettingsButtonBG = preload("res://assets/ui/Elements/SettingsButtonBG.png")

# Audio Assets
const ClickSound = preload("res://assets/audio/ui/click_001.ogg")
const HoverSound = preload("res://assets/audio/ui/tick_001.ogg")

var _config := ConfigFile.new()

var background_panel: Panel
var sound_icon: TextureRect

var click_player: AudioStreamPlayer
var hover_player: AudioStreamPlayer

var button_tween: Tween
var is_transitioning: bool = false


func _ready() -> void:

	process_mode = Node.PROCESS_MODE_ALWAYS

	_setup_audio()
	_setup_ui()

	$VBox/BackBtn.pressed.connect(_on_back_pressed)

	$VBox/VolumeSlider.value_changed.connect(
		_on_volume_changed
	)

	$VBox/FullscreenCheck.toggled.connect(
		_on_fullscreen_toggled
	)

	_load_settings()

	_animate_menu.call_deferred()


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
# SETTINGS DESIGN
# ============================================================

func _setup_ui() -> void:

	set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	$Background.color = Color("#252E35")

	$Background.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	$Background.mouse_filter = Control.MOUSE_FILTER_STOP

	_create_background_panel()

	var menu: VBoxContainer = $VBox

	menu.anchor_left = 0.5
	menu.anchor_right = 0.5
	menu.anchor_top = 0.5
	menu.anchor_bottom = 0.5

	menu.offset_left = -210
	menu.offset_right = 210
	menu.offset_top = -250
	menu.offset_bottom = 250

	menu.alignment = BoxContainer.ALIGNMENT_CENTER

	menu.add_theme_constant_override(
		"separation", 15
	)

	# Settings icon
	var settings_icon = _create_icon(
		SettingsIcon, 75
	)

	settings_icon.modulate = Color("#466B85")

	menu.add_child(settings_icon)
	menu.move_child(settings_icon, 0)

	# Title
	var title: Label = $VBox/Title

	title.text = "SETTINGS"

	_style_label(
		title,
		38,
		Color("#D62828")
	)

	title.add_theme_color_override(
		"font_outline_color", Color.BLACK
	)

	title.add_theme_constant_override(
		"outline_size", 5
	)

	# Volume label
	_style_label(
		$VBox/VolumeLabel,
		22,
		Color("#28465C")
	)

	# Sound icon
	sound_icon = _create_icon(
		SoundOnIcon, 50
	)

	sound_icon.modulate = Color("#466B85")

	menu.add_child(sound_icon)

	menu.move_child(
		sound_icon,
		$VBox/VolumeLabel.get_index()
	)

	_style_slider()
	_style_fullscreen()
	_style_back_button()


# ============================================================
# ORIGINAL PANEL ASSET - NINE SLICE
# ============================================================

func _create_background_panel() -> void:

	background_panel = Panel.new()

	background_panel.name = "SettingsPanel"

	background_panel.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	add_child(background_panel)

	background_panel.anchor_left = 0.5
	background_panel.anchor_right = 0.5

	background_panel.anchor_top = 0.5
	background_panel.anchor_bottom = 0.5

	background_panel.offset_left = -285
	background_panel.offset_right = 285

	background_panel.offset_top = -295
	background_panel.offset_bottom = 295

	var style = StyleBoxTexture.new()

	style.texture = PanelTexture

	# Preserve original image corners
	var margin: float = minf(
		24.0,
		minf(
			PanelTexture.get_width(),
			PanelTexture.get_height()
		) / 3.0
	)

	style.set_texture_margin(SIDE_LEFT, margin)
	style.set_texture_margin(SIDE_RIGHT, margin)
	style.set_texture_margin(SIDE_TOP, margin)
	style.set_texture_margin(SIDE_BOTTOM, margin)

	background_panel.add_theme_stylebox_override(
		"panel", style
	)

	move_child(
		background_panel,
		$VBox.get_index()
	)


# ============================================================
# ICONS FROM ASSETS
# ============================================================

func _create_icon(
	texture: Texture2D,
	icon_size: float
) -> TextureRect:

	var icon = TextureRect.new()

	icon.texture = texture

	icon.expand_mode = (
		TextureRect.EXPAND_IGNORE_SIZE
	)

	icon.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)

	icon.custom_minimum_size = Vector2(
		icon_size, icon_size
	)

	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

	return icon


func _style_label(
	label: Label,
	font_size: int,
	color: Color
) -> void:

	label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	label.add_theme_font_override(
		"font", UIFont
	)

	label.add_theme_font_size_override(
		"font_size", font_size
	)

	label.add_theme_color_override(
		"font_color", color
	)


# ============================================================
# TEXTURE STYLE
# ============================================================

func _create_texture_style(
	texture: Texture2D,
	height: float
) -> StyleBoxTexture:

	var style = StyleBoxTexture.new()

	style.texture = texture

	style.content_margin_left = 6
	style.content_margin_right = 6

	style.content_margin_top = height / 2.0
	style.content_margin_bottom = height / 2.0

	return style


# ============================================================
# VOLUME SLIDER - ORIGINAL ASSETS
# ============================================================

func _style_slider() -> void:

	var slider: HSlider = $VBox/VolumeSlider

	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01

	slider.custom_minimum_size = Vector2(0, 42)

	slider.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND
	)

	# Original loading bar background
	var track = _create_texture_style(
		SliderTrack, 24
	)

	slider.add_theme_stylebox_override(
		"slider", track
	)

	# Original green loading bar
	var fill = _create_texture_style(
		SliderFill, 24
	)

	slider.add_theme_stylebox_override(
		"grabber_area", fill
	)

	slider.add_theme_stylebox_override(
		"grabber_area_highlight", fill
	)

	# Original asset used as the slider handle
	var grabber_image := SliderGrabber.get_image()

	grabber_image.resize(
		36,
		36,
		Image.INTERPOLATE_LANCZOS
	)

	var grabber_texture := (
		ImageTexture.create_from_image(grabber_image)
	)

	slider.add_theme_icon_override(
		"grabber", grabber_texture
	)

	slider.add_theme_icon_override(
		"grabber_highlight", grabber_texture
	)

	slider.add_theme_icon_override(
		"grabber_disabled", grabber_texture
	)


# ============================================================
# FULLSCREEN
# ============================================================

func _style_fullscreen() -> void:

	var check: Button = $VBox/FullscreenCheck

	check.text = "FULLSCREEN"

	check.icon = FullscreenIcon

	check.custom_minimum_size = Vector2(0, 55)

	check.add_theme_font_override(
		"font", UIFont
	)

	check.add_theme_font_size_override(
		"font_size", 22
	)

	check.add_theme_constant_override(
		"icon_max_width", 35
	)

	check.add_theme_color_override(
		"font_color", Color.WHITE
	)

	check.add_theme_color_override(
		"font_hover_color", Color.WHITE
	)

	check.add_theme_color_override(
		"font_pressed_color", Color.WHITE
	)

	check.add_theme_color_override(
		"font_focus_color", Color.WHITE
	)

	check.add_theme_color_override(
		"font_outline_color", Color.BLACK
	)

	check.add_theme_constant_override(
		"outline_size", 4
	)

	var normal_style = _create_texture_style(
		SettingsButtonBG, 12
	)

	var hover_style = _create_texture_style(
		SettingsButtonBG, 12
	)

	hover_style.modulate_color = Color(
		1.15, 1.15, 1.15
	)

	var pressed_style = _create_texture_style(
		SettingsButtonBG, 12
	)

	pressed_style.modulate_color = Color(
		0.8, 0.8, 0.8
	)

	check.add_theme_stylebox_override(
		"normal", normal_style
	)

	check.add_theme_stylebox_override(
		"hover", hover_style
	)

	check.add_theme_stylebox_override(
		"pressed", pressed_style
	)

	check.add_theme_stylebox_override(
		"hover_pressed", pressed_style
	)

	check.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND
	)


# ============================================================
# BACK BUTTON FROM ASSETS
# ============================================================

func _style_back_button() -> void:

	var button: Button = $VBox/BackBtn

	button.text = ""
	button.icon = BackTexture

	button.expand_icon = true

	button.custom_minimum_size = Vector2(85, 75)

	button.size_flags_horizontal = (
		Control.SIZE_SHRINK_CENTER
	)

	button.icon_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
	)

	button.add_theme_constant_override(
		"icon_max_width", 75
	)

	button.tooltip_text = "Back"

	var empty_style = StyleBoxEmpty.new()

	button.add_theme_stylebox_override(
		"normal", empty_style
	)

	button.add_theme_stylebox_override(
		"hover", empty_style
	)

	button.add_theme_stylebox_override(
		"pressed", empty_style
	)

	button.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND
	)

	button.mouse_entered.connect(_on_back_hover)

	button.mouse_exited.connect(_on_back_exit)


# ============================================================
# BUTTON ANIMATION
# ============================================================

func _on_back_hover() -> void:

	if is_transitioning:
		return

	hover_player.play()

	$VBox/BackBtn.pivot_offset = (
		$VBox/BackBtn.size / 2.0
	)

	_animate_button(
		Vector2(1.12, 1.12)
	)


func _on_back_exit() -> void:

	_animate_button(Vector2.ONE)


func _animate_button(
	target_scale: Vector2
) -> void:

	if button_tween != null and button_tween.is_valid():
		button_tween.kill()

	button_tween = create_tween()

	button_tween.set_pause_mode(
		Tween.TWEEN_PAUSE_PROCESS
	)

	button_tween.set_trans(
		Tween.TRANS_SINE
	)

	button_tween.set_ease(
		Tween.EASE_OUT
	)

	button_tween.tween_property(
		$VBox/BackBtn,
		"scale",
		target_scale,
		0.15
	)


# ============================================================
# MENU ANIMATION
# ============================================================

func _animate_menu() -> void:

	$VBox.pivot_offset = (
		$VBox.size / 2.0
	)

	background_panel.pivot_offset = (
		background_panel.size / 2.0
	)

	$VBox.scale = Vector2(0.85, 0.85)

	background_panel.scale = Vector2(0.85, 0.85)

	var tween = create_tween()

	tween.set_pause_mode(
		Tween.TWEEN_PAUSE_PROCESS
	)

	tween.set_trans(
		Tween.TRANS_BACK
	)

	tween.set_ease(
		Tween.EASE_OUT
	)

	tween.tween_property(
		$VBox,
		"scale",
		Vector2.ONE,
		0.3
	)

	tween.parallel().tween_property(
		background_panel,
		"scale",
		Vector2.ONE,
		0.3
	)


# ============================================================
# LOAD SETTINGS
# ============================================================

func _load_settings() -> void:

	var vol: float = 1.0
	var fs: bool = false

	if _config.load(SAVE_PATH) == OK:

		vol = _config.get_value(
			"audio", "master_volume", 1.0
		)

		fs = _config.get_value(
			"display", "fullscreen", false
		)

	vol = clampf(vol, 0.0, 1.0)

	$VBox/VolumeSlider.set_value_no_signal(vol)

	$VBox/FullscreenCheck.set_pressed_no_signal(fs)

	_apply_volume(vol)

	_update_volume_label(vol)

	_apply_fullscreen(fs)

	_update_fullscreen_label(fs)


# ============================================================
# SAVE SETTINGS
# ============================================================

func _save_settings() -> void:

	_config.set_value(
		"audio",
		"master_volume",
		$VBox/VolumeSlider.value
	)

	_config.set_value(
		"display",
		"fullscreen",
		$VBox/FullscreenCheck.button_pressed
	)

	var error = _config.save(SAVE_PATH)

	if error != OK:
		push_warning("Could not save settings.")


# ============================================================
# VOLUME FUNCTIONALITY
# ============================================================

func _update_volume_label(value: float) -> void:

	$VBox/VolumeLabel.text = (
		"MASTER VOLUME: %d%%" % roundi(value * 100)
	)

	if value <= 0.0:

		sound_icon.texture = SoundOffIcon

	else:

		sound_icon.texture = SoundOnIcon


func _apply_volume(value: float) -> void:

	AudioServer.set_bus_volume_db(
		0,
		linear_to_db(maxf(value, 0.0001))
	)

	AudioServer.set_bus_mute(
		0, value <= 0.0
	)


func _on_volume_changed(value: float) -> void:

	_apply_volume(value)

	_update_volume_label(value)

	_save_settings()


# ============================================================
# FULLSCREEN FUNCTIONALITY
# ============================================================

func _on_fullscreen_toggled(pressed: bool) -> void:

	click_player.play()

	_apply_fullscreen(pressed)

	_update_fullscreen_label(pressed)

	_save_settings()


func _update_fullscreen_label(enabled: bool) -> void:

	if enabled:

		$VBox/FullscreenCheck.text = "FULLSCREEN: ON"

	else:

		$VBox/FullscreenCheck.text = "FULLSCREEN: OFF"


func _apply_fullscreen(enabled: bool) -> void:

	if enabled:

		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN
		)

	else:

		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_WINDOWED
		)


# ============================================================
# BACK FUNCTIONALITY
# ============================================================

func _on_back_pressed() -> void:

	if is_transitioning:
		return

	is_transitioning = true

	click_player.play()

	await get_tree().create_timer(0.18, true).timeout

	if opened_from_pause:

		back_requested.emit()

	else:

		Navigation.go_to(
			get_tree(),
			"res://scenes/ui/MainMenu.tscn"
		)
