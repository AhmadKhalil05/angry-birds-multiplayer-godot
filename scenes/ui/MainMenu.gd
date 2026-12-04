
extends Control

const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")

# Fonts
const ButtonFont = preload("res://assets/fonts/Kenney Future.ttf")

# Characters
const RedBird = preload("res://assets/characters/birds/red.tres")
const SmallPig = preload("res://assets/characters/pigs/small.tres")

# Audio
const MenuMusic = preload("res://assets/audio/music/monkeys-spinning-monkeys.ogg")
const HoverSound = preload("res://assets/audio/ui/tick_001.ogg")
const ClickSound = preload("res://assets/audio/ui/click_001.ogg")

var music_player: AudioStreamPlayer
var hover_player: AudioStreamPlayer
var click_player: AudioStreamPlayer

var button_tweens: Dictionary = {}
var is_navigating: bool = false


func _ready() -> void:

	# Connect buttons
	$VBox/PlayBtn.pressed.connect(_on_play_pressed)
	$VBox/LobbyBtn.pressed.connect(_on_lobby_pressed)
	$VBox/SettingsBtn.pressed.connect(_on_settings_pressed)
	$VBox/QuitBtn.pressed.connect(_on_quit_pressed)

	# Setup main menu
	_setup_audio()
	_setup_ui()
	_setup_characters()


# ============================================================
# AUDIO
# ============================================================

func _setup_audio() -> void:

	# Load saved master volume
	var config := ConfigFile.new()

	if config.load("user://settings.cfg") == OK:
		var volume: float = config.get_value(
			"audio", "master_volume", 1.0
		)

		AudioServer.set_bus_volume_db(
			0, linear_to_db(maxf(volume, 0.0001))
		)

	# Background music
	music_player = AudioStreamPlayer.new()
	music_player.name = "MenuMusic"

	var music_stream = MenuMusic.duplicate() as AudioStreamOggVorbis
	music_stream.loop = true

	music_player.stream = music_stream
	music_player.volume_db = -14.0

	add_child(music_player)
	music_player.play()

	# Hover sound
	hover_player = AudioStreamPlayer.new()
	hover_player.name = "HoverSound"
	hover_player.stream = HoverSound
	hover_player.volume_db = -12.0

	add_child(hover_player)

	# Click sound
	click_player = AudioStreamPlayer.new()
	click_player.name = "ClickSound"
	click_player.stream = ClickSound
	click_player.volume_db = -5.0

	add_child(click_player)


func _play_hover_sound() -> void:

	if not is_navigating:
		hover_player.play()


func _play_click_sound() -> void:

	click_player.play()


# ============================================================
# UI DESIGN
# ============================================================

func _setup_ui() -> void:

	_style_button($VBox/PlayBtn, Color("#79B72C"))
	_style_button($VBox/LobbyBtn, Color("#F1B535"))
	_style_button($VBox/SettingsBtn, Color("#419FDA"))
	_style_button($VBox/QuitBtn, Color("#DB4242"))


func _style_button(button: Button, color: Color) -> void:

	# Size
	button.custom_minimum_size = Vector2(0, 55)

	# Font
	button.add_theme_font_override("font", ButtonFont)
	button.add_theme_font_size_override("font_size", 24)

	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_focus_color", Color.WHITE)

	# Text outline
	button.add_theme_color_override("font_outline_color", Color.BLACK)
	button.add_theme_constant_override("outline_size", 4)

	# Normal
	button.add_theme_stylebox_override(
		"normal", _create_style(color)
	)

	# Hover
	button.add_theme_stylebox_override(
		"hover", _create_style(color.lightened(0.2))
	)

	# Pressed
	button.add_theme_stylebox_override(
		"pressed", _create_style(color.darkened(0.2))
	)

	# Focus
	var focus_style = _create_style(Color.TRANSPARENT)
	focus_style.border_color = Color.WHITE

	button.add_theme_stylebox_override("focus", focus_style)

	# Mouse cursor
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	# Animation and sound signals
	button.mouse_entered.connect(_on_button_hover.bind(button))
	button.mouse_exited.connect(_on_button_exit.bind(button))


func _create_style(color: Color) -> StyleBoxFlat:

	var style = StyleBoxFlat.new()

	style.bg_color = color

	# Rounded corners
	style.set_corner_radius_all(14)

	# Border
	style.set_border_width_all(3)
	style.border_color = color.darkened(0.45)

	# Shadow
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 4)

	return style


# ============================================================
# BUTTON ANIMATION
# ============================================================

func _on_button_hover(button: Button) -> void:

	_play_hover_sound()

	button.pivot_offset = button.size / 2.0

	_animate_button(button, Vector2(1.04, 1.04))


func _on_button_exit(button: Button) -> void:

	_animate_button(button, Vector2.ONE)


func _animate_button(button: Button, target_scale: Vector2) -> void:

	if button_tweens.has(button):
		var old_tween: Tween = button_tweens[button]

		if old_tween.is_valid():
			old_tween.kill()

	var tween = create_tween()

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
# CHARACTERS
# ============================================================

func _setup_characters() -> void:

	_add_character(
		"RedBird",
		RedBird,
		Vector2(0.16, 0.72),
		Vector2(210, 210)
	)

	_add_character(
		"SmallPig",
		SmallPig,
		Vector2(0.84, 0.72),
		Vector2(210, 210)
	)


func _add_character(
	character_name: String,
	character_texture: Texture2D,
	anchor_position: Vector2,
	character_size: Vector2
) -> void:

	var character = TextureRect.new()

	character.name = character_name
	character.texture = character_texture

	character.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	character.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	character.mouse_filter = Control.MOUSE_FILTER_IGNORE

	add_child(character)

	# Responsive position
	character.anchor_left = anchor_position.x
	character.anchor_right = anchor_position.x

	character.anchor_top = anchor_position.y
	character.anchor_bottom = anchor_position.y

	# Center character
	character.offset_left = -character_size.x / 2
	character.offset_right = character_size.x / 2

	character.offset_top = -character_size.y / 2
	character.offset_bottom = character_size.y / 2

	# Keep characters behind menu
	move_child(character, $VBox.get_index())

	# Start animation
	_animate_character(character)


# ============================================================
# CHARACTER ANIMATION
# ============================================================

func _animate_character(character: TextureRect) -> void:

	var original_top: float = character.offset_top
	var original_bottom: float = character.offset_bottom

	var tween = create_tween()

	tween.set_loops()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)

	# Move up
	tween.tween_property(
		character,
		"offset_top",
		original_top - 15.0,
		0.9
	)

	tween.parallel().tween_property(
		character,
		"offset_bottom",
		original_bottom - 15.0,
		0.9
	)

	# Move down
	tween.tween_property(
		character,
		"offset_top",
		original_top,
		0.9
	)

	tween.parallel().tween_property(
		character,
		"offset_bottom",
		original_bottom,
		0.9
	)


# ============================================================
# SCENE NAVIGATION WITH SOUND
# ============================================================

func _navigate_to(scene_path: String) -> void:

	if is_navigating:
		return

	is_navigating = true

	_play_click_sound()

	# Allow the click sound to play before changing scenes
	await get_tree().create_timer(0.18).timeout

	Navigation.go_to(get_tree(), scene_path)


# ============================================================
# BUTTON CALLBACKS
# ============================================================

func _on_play_pressed() -> void:

	_navigate_to("res://scenes/game/Game.tscn")


func _on_lobby_pressed() -> void:

	_navigate_to("res://scenes/ui/Lobby.tscn")


func _on_settings_pressed() -> void:

	_navigate_to("res://scenes/ui/Settings.tscn")


func _on_quit_pressed() -> void:

	if is_navigating:
		return

	is_navigating = true

	_play_click_sound()

	await get_tree().create_timer(0.18).timeout

	get_tree().quit()
