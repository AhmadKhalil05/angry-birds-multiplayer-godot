
extends CanvasLayer

const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")

const UIFont = preload("res://assets/fonts/Kenney Future.ttf")

# Original Angry Birds assets
const Star1 = preload("res://assets/ui/Stars/StarGold_01.png")
const Star2 = preload("res://assets/ui/Stars/StarGold_02.png")
const Star3 = preload("res://assets/ui/Stars/StarGold_03.png")

# Audio
const WinSound = preload("res://assets/audio/gameplay/victory.wav")
const ClickSound = preload("res://assets/audio/ui/click_001.ogg")
const HoverSound = preload("res://assets/audio/ui/tick_001.ogg")

var background_panel: Panel

var click_player: AudioStreamPlayer
var hover_player: AudioStreamPlayer
var win_player: AudioStreamPlayer

var stars: Array[TextureRect] = []

var button_tweens: Dictionary = {}
var menu_tween: Tween

var is_transitioning: bool = false
var result_visible: bool = false


func _ready() -> void:

	process_mode = Node.PROCESS_MODE_ALWAYS

	$VBox/PlayAgainBtn.pressed.connect(_on_play_again_pressed)
	$VBox/MenuBtn.pressed.connect(_on_menu_pressed)

	EventBus.game_over_triggered.connect(_on_game_over)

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

	win_player = AudioStreamPlayer.new()
	win_player.stream = WinSound
	win_player.volume_db = -6.0
	add_child(win_player)


# ============================================================
# GAME OVER DESIGN
# ============================================================

func _setup_ui() -> void:

	$Overlay.color = Color(0, 0, 0, 0.75)

	$Overlay.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	$Overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	_create_background_panel()

	var menu: VBoxContainer = $VBox

	menu.anchor_left = 0.5
	menu.anchor_right = 0.5
	menu.anchor_top = 0.5
	menu.anchor_bottom = 0.5

	menu.offset_left = -220
	menu.offset_right = 220
	menu.offset_top = -245
	menu.offset_bottom = 245

	menu.alignment = BoxContainer.ALIGNMENT_CENTER

	menu.add_theme_constant_override(
		"separation", 16
	)

	_create_stars()

	# Winner title
	var winner_label: Label = $VBox/WinnerLabel

	winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	winner_label.add_theme_font_override("font", UIFont)
	winner_label.add_theme_font_size_override("font_size", 30)

	winner_label.add_theme_color_override(
		"font_color", Color("#D62828")
	)

	winner_label.add_theme_color_override(
		"font_outline_color", Color.BLACK
	)

	winner_label.add_theme_constant_override(
		"outline_size", 5
	)

	# Final score heading
	var score_title = Label.new()

	score_title.text = "FINAL SCORE"

	score_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	score_title.add_theme_font_override("font", UIFont)
	score_title.add_theme_font_size_override("font_size", 20)

	score_title.add_theme_color_override(
		"font_color", Color("#936229")
	)

	menu.add_child(score_title)

	menu.move_child(
		score_title,
		$VBox/ScoreLabel.get_index()
	)

	# Score label
	var score_label: Label = $VBox/ScoreLabel

	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	score_label.custom_minimum_size = Vector2(0, 70)

	score_label.add_theme_font_override("font", UIFont)
	score_label.add_theme_font_size_override("font_size", 26)

	score_label.add_theme_color_override(
		"font_color", Color("#49351D")
	)

	var score_style = StyleBoxFlat.new()

	score_style.bg_color = Color("#E8D4A1")
	score_style.set_corner_radius_all(14)
	score_style.set_border_width_all(2)
	score_style.border_color = Color("#C5A46C")

	score_style.content_margin_top = 10
	score_style.content_margin_bottom = 10

	score_label.add_theme_stylebox_override(
		"normal", score_style
	)

	# Buttons
	_style_button(
		$VBox/PlayAgainBtn,
		Color("#79B72C")
	)

	_style_button(
		$VBox/MenuBtn,
		Color("#419FDA")
	)


# ============================================================
# BACKGROUND PANEL
# ============================================================

func _create_background_panel() -> void:

	background_panel = Panel.new()
	background_panel.name = "GameOverPanel"

	background_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	add_child(background_panel)

	background_panel.anchor_left = 0.5
	background_panel.anchor_right = 0.5
	background_panel.anchor_top = 0.5
	background_panel.anchor_bottom = 0.5

	background_panel.offset_left = -260
	background_panel.offset_right = 260

	background_panel.offset_top = -285
	background_panel.offset_bottom = 285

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

	move_child(
		background_panel,
		$VBox.get_index()
	)


# ============================================================
# ORIGINAL STAR ASSETS
# ============================================================

func _create_stars() -> void:

	var stars_container = HBoxContainer.new()

	stars_container.name = "StarsContainer"

	stars_container.alignment = BoxContainer.ALIGNMENT_CENTER

	stars_container.add_theme_constant_override(
		"separation", 12
	)

	stars_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	$VBox.add_child(stars_container)
	$VBox.move_child(stars_container, 0)

	_add_star(stars_container, Star1, 85)
	_add_star(stars_container, Star2, 110)
	_add_star(stars_container, Star3, 85)


func _add_star(
	container: HBoxContainer,
	texture: Texture2D,
	star_size: float
) -> void:

	var star = TextureRect.new()

	star.texture = texture

	star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE

	star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	star.custom_minimum_size = Vector2(
		star_size, star_size
	)

	star.mouse_filter = Control.MOUSE_FILTER_IGNORE

	container.add_child(star)

	stars.append(star)


# ============================================================
# STAR ANIMATION
# ============================================================

func _animate_stars() -> void:

	for i in range(stars.size()):

		var star = stars[i]

		star.pivot_offset = star.size / 2.0
		star.scale = Vector2.ZERO
		star.modulate.a = 0.0

		var tween = create_tween()

		tween.set_pause_mode(
			Tween.TWEEN_PAUSE_PROCESS
		)

		tween.set_trans(Tween.TRANS_BACK)
		tween.set_ease(Tween.EASE_OUT)

		tween.tween_interval(
			0.2 + i * 0.18
		)

		tween.tween_property(
			star,
			"scale",
			Vector2.ONE,
			0.45
		)

		tween.parallel().tween_property(
			star,
			"modulate:a",
			1.0,
			0.25
		)


# ============================================================
# BUTTON DESIGN
# ============================================================

func _style_button(button: Button, color: Color) -> void:

	button.custom_minimum_size = Vector2(0, 58)

	button.add_theme_font_override("font", UIFont)
	button.add_theme_font_size_override("font_size", 24)

	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_focus_color", Color.WHITE)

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

	button_tweens[button] = tween

	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)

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

	$VBox.scale = Vector2(0.7, 0.7)
	background_panel.scale = Vector2(0.7, 0.7)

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
		0.5
	)

	menu_tween.parallel().tween_property(
		background_panel,
		"scale",
		Vector2.ONE,
		0.5
	)


# ============================================================
# GAME OVER FUNCTIONALITY
# ============================================================

func _on_game_over(
	winner_id: int,
	scores: Dictionary
) -> void:

	if result_visible:
		return

	result_visible = true

	$VBox/WinnerLabel.text = (
		"PLAYER %d WINS!" % winner_id
	)

	var score_lines := ""

	var player_ids = scores.keys()
	player_ids.sort()

	for pid in player_ids:

		score_lines += "P%d: %d\n" % [
			pid, scores[pid]
		]

	$VBox/ScoreLabel.text = score_lines.strip_edges()

	show()

	get_tree().paused = true

	win_player.play()

	_animate_menu()
	_animate_stars()


# ============================================================
# PLAY AGAIN
# ============================================================

func _on_play_again_pressed() -> void:

	if is_transitioning:
		return

	is_transitioning = true

	click_player.play()

	await get_tree().create_timer(0.18, true).timeout

	get_tree().paused = false

	get_tree().reload_current_scene.call_deferred()


# ============================================================
# MAIN MENU
# ============================================================

func _on_menu_pressed() -> void:

	if is_transitioning:
		return

	is_transitioning = true

	click_player.play()

	await get_tree().create_timer(0.18, true).timeout

	get_tree().paused = false

	hide()

	GameState.reset()

	Navigation.go_to(
		get_tree(),
		"res://scenes/ui/MainMenu.tscn"
	)
