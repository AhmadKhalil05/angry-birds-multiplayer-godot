
extends CanvasLayer

const UIFont = preload("res://assets/fonts/Kenney Future.ttf")
const RedBird = preload("res://assets/characters/birds/red.tres")

const ClickSound = preload("res://assets/audio/ui/click_001.ogg")
const ScoreSound = preload("res://assets/audio/ui/confirmation_001.ogg")
const HoverSound = preload("res://assets/audio/ui/tick_001.ogg")

@export var dummy_test_enabled: bool = true

var test_score: int = 0
var test_birds: int = 3
var test_finished: bool = false

var score_tweens: Dictionary = {}

var click_player: AudioStreamPlayer
var score_player: AudioStreamPlayer
var hover_player: AudioStreamPlayer


func _ready() -> void:

	$PauseBtn.pressed.connect(_on_pause_pressed)
	EventBus.score_updated.connect(_on_score_updated)

	_setup_audio()
	_setup_ui()
	_setup_bird_icon()


# ============================================================
# AUDIO
# ============================================================

func _setup_audio() -> void:

	click_player = AudioStreamPlayer.new()
	click_player.stream = ClickSound
	click_player.volume_db = -5.0
	click_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(click_player)

	score_player = AudioStreamPlayer.new()
	score_player.stream = ScoreSound
	score_player.volume_db = -8.0
	add_child(score_player)

	hover_player = AudioStreamPlayer.new()
	hover_player.stream = HoverSound
	hover_player.volume_db = -12.0
	add_child(hover_player)


# ============================================================
# HUD DESIGN
# ============================================================

func _setup_ui() -> void:

	_style_label($ScoreP1, Color("#DB4242"))
	_style_label($ScoreP2, Color("#419FDA"))
	_style_label($BirdsLeft, Color("#F1B535"))

	_style_pause_button()
	_setup_layout()


func _style_label(label: Label, color: Color) -> void:

	label.add_theme_font_override("font", UIFont)
	label.add_theme_font_size_override("font_size", 24)

	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)

	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	label.add_theme_stylebox_override(
		"normal", _create_style(color)
	)

	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _style_pause_button() -> void:

	var button: Button = $PauseBtn

	button.text = "II"
	button.tooltip_text = "Pause Game"

	button.add_theme_font_override("font", UIFont)
	button.add_theme_font_size_override("font_size", 26)

	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)

	button.add_theme_color_override("font_outline_color", Color.BLACK)
	button.add_theme_constant_override("outline_size", 3)

	var color = Color("#79B72C")

	button.add_theme_stylebox_override(
		"normal", _create_style(color)
	)

	button.add_theme_stylebox_override(
		"hover", _create_style(color.lightened(0.2))
	)

	button.add_theme_stylebox_override(
		"pressed", _create_style(color.darkened(0.2))
	)

	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	button.mouse_entered.connect(_on_pause_hover)


func _on_pause_hover() -> void:

	hover_player.play()


func _create_style(color: Color) -> StyleBoxFlat:

	var style = StyleBoxFlat.new()

	style.bg_color = color
	style.set_corner_radius_all(12)

	style.set_border_width_all(3)
	style.border_color = color.darkened(0.4)

	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 4)

	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 5
	style.content_margin_bottom = 5

	return style


# ============================================================
# BIRD ICON
# ============================================================

func _setup_bird_icon() -> void:

	var bird_icon = TextureRect.new()

	bird_icon.name = "BirdIcon"
	bird_icon.texture = RedBird

	bird_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bird_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	bird_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

	$BirdsLeft.add_child(bird_icon)

	bird_icon.position = Vector2(16, 5)
	bird_icon.size = Vector2(45, 45)

	$BirdsLeft.text = "× 3"

	var bird_style = _create_style(Color("#F1B535"))
	bird_style.content_margin_left = 65

	$BirdsLeft.add_theme_stylebox_override(
		"normal", bird_style
	)


# ============================================================
# RESPONSIVE LAYOUT
# ============================================================

func _setup_layout() -> void:

	_place_control($ScoreP1, 0.0, 20, 200)

	_place_control($BirdsLeft, 0.5, -100, 100)

	_place_control($ScoreP2, 1.0, -270, -90)

	_place_control($PauseBtn, 1.0, -75, -20)


func _place_control(
	control: Control,
	anchor_x: float,
	left_offset: float,
	right_offset: float
) -> void:

	control.anchor_left = anchor_x
	control.anchor_right = anchor_x

	control.anchor_top = 0.0
	control.anchor_bottom = 0.0

	control.offset_left = left_offset
	control.offset_right = right_offset

	control.offset_top = 20
	control.offset_bottom = 75


# ============================================================
# SCORE ANIMATION
# ============================================================

func _animate_label(label: Label) -> void:

	if score_tweens.has(label):

		var old_tween: Tween = score_tweens[label]

		if old_tween.is_valid():
			old_tween.kill()

	label.pivot_offset = label.size / 2.0
	label.scale = Vector2.ONE

	var tween = create_tween()

	score_tweens[label] = tween

	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)

	tween.tween_property(
		label,
		"scale",
		Vector2(1.15, 1.15),
		0.12
	)

	tween.tween_property(
		label,
		"scale",
		Vector2.ONE,
		0.18
	)


# ============================================================
# HUD FUNCTIONALITY
# ============================================================

func _on_pause_pressed() -> void:

	click_player.play()

	EventBus.pause_toggled.emit(true)


func _on_score_updated(player_id: int, new_score: int) -> void:

	match player_id:

		1:
			$ScoreP1.text = "P1: %d" % new_score
			_animate_label($ScoreP1)
			score_player.play()

		2:
			$ScoreP2.text = "P2: %d" % new_score
			_animate_label($ScoreP2)
			score_player.play()

		_:
			pass


func set_birds_left(count: int) -> void:

	$BirdsLeft.text = "× %d" % count

	_animate_label($BirdsLeft)


# ============================================================
# DUMMY SIGNALS - UI TESTING
# ============================================================

func _input(event: InputEvent) -> void:

	if not dummy_test_enabled or not OS.is_debug_build():
		return

	if test_finished:
		return

	if event is InputEventKey:

		if event.pressed and not event.echo:

			if event.physical_keycode == KEY_T:

				if test_birds > 0:

					test_score += 100
					test_birds -= 1

					EventBus.score_updated.emit(
						1, test_score
					)

					set_birds_left(test_birds)

			elif event.physical_keycode == KEY_Y:

				EventBus.score_updated.emit(2, 200)

			elif event.physical_keycode == KEY_G:

				test_finished = true

				EventBus.game_over_triggered.emit(
					1, {1: test_score}
				)
