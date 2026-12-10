extends CanvasLayer

const UIStyle = preload("res://scenes/ui/GameUI.gd")
const BirdTexture = preload("res://assets/characters/birds/red.tres")

signal menu_requested

@export var preview_mode: bool = false
@export var preview_resolution: Vector2i = Vector2i(960, 540)

var _players: Dictionary = {}
var _local_id: int = 0
var _active_id: int = -1

var _cards: Array[PanelContainer] = []
var _names: Array[Label] = []
var _scores: Array[Label] = []
var _birds: Array[Label] = []
var _statuses: Array[Label] = []

var _turn_label: Label
var _root: Control
var _coach_button: Button
var _menu_button: Button
var _chat_open := false
var _phase := "LOADING"


func _ready() -> void:
	layer = 2
	_build_ui()
	_connect_signals()
	MatchSession.state_changed.connect(_refresh_session_state)

	if preview_mode:
		get_window().size = preview_resolution
		_local_id = 1

		update_players({
			1: {
				"name": "WWWWWWWWWWWWWWWW",
				"score": 1500,
				"birds_left": 3
			},
			2: {
				"name": "Mohammad Ahmad",
				"score": 900,
				"birds_left": 2
			}
		})

		update_turn(2, 2, "")

		print("Preview window size: ", get_window().size)

	else:
		_local_id = multiplayer.get_unique_id()
		update_players(GameState.players)


func _build_ui() -> void:
	_root = Control.new()
	add_child(_root)

	_root.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UIStyle.get_theme()

	var margin := MarginContainer.new()
	_root.add_child(margin)

	margin.anchor_right = 1.0
	margin.offset_left = 20
	margin.offset_right = -20
	margin.offset_top = 18
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	margin.add_child(row)

	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	row.add_child(_create_player_card())

	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(center)

	var turn_panel := PanelContainer.new()
	turn_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	turn_panel.add_theme_stylebox_override(
		"panel",
		UIStyle.panel(Color("f4ce55"), 12, 12)
	)

	center.add_child(turn_panel)

	_turn_label = Label.new()
	_turn_label.text = "Waiting for match"
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_label.add_theme_font_size_override("font_size", 20)
	turn_panel.add_child(_turn_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(buttons)

	_coach_button = Button.new()
	_coach_button.name = "CoachBtn"
	_coach_button.text = "Coach"
	_coach_button.custom_minimum_size = Vector2(96, 44)
	_coach_button.theme_type_variation = &"Quiet"
	_coach_button.focus_mode = Control.FOCUS_ALL
	_coach_button.tooltip_text = "Open Coach"
	_coach_button.pressed.connect(_on_coach_pressed)
	buttons.add_child(_coach_button)

	_menu_button = Button.new()
	_menu_button.name = "MenuBtn"
	_menu_button.text = "Menu"
	_menu_button.custom_minimum_size = Vector2(96, 44)
	_menu_button.theme_type_variation = &"Quiet"
	_menu_button.focus_mode = Control.FOCUS_ALL
	_menu_button.tooltip_text = "Open match menu"

	_menu_button.pressed.connect(func():
		menu_requested.emit()
	)

	buttons.add_child(_menu_button)

	row.add_child(_create_player_card())

	_setup_keyboard_focus()

	UIStyle.bind_buttons(self)


func _setup_keyboard_focus() -> void:
	_coach_button.focus_next = _coach_button.get_path_to(_menu_button)
	_coach_button.focus_previous = _coach_button.get_path_to(_menu_button)

	_menu_button.focus_next = _menu_button.get_path_to(_coach_button)
	_menu_button.focus_previous = _menu_button.get_path_to(_coach_button)

	_coach_button.focus_neighbor_right = _coach_button.get_path_to(_menu_button)
	_menu_button.focus_neighbor_left = _menu_button.get_path_to(_coach_button)

	if preview_mode:
		_coach_button.grab_focus.call_deferred()


func _create_player_card() -> PanelContainer:
	var card := PanelContainer.new()

	card.custom_minimum_size = Vector2(240, 110)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	card.add_theme_stylebox_override(
		"panel",
		UIStyle.panel(Color("fff8e6"), 15, 14)
	)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(content)

	var player_name := Label.new()
	player_name.text = "Waiting for player"
	player_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	player_name.add_theme_font_size_override("font_size", 19)
	player_name.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(player_name)

	var status := Label.new()
	status.text = "WAITING"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 15)
	content.add_child(status)

	var score := Label.new()
	score.text = "Score: 0"
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score.add_theme_font_size_override("font_size", 26)
	content.add_child(score)

	var bird_row := HBoxContainer.new()
	bird_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bird_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(bird_row)

	var bird := TextureRect.new()
	bird.texture = BirdTexture
	bird.custom_minimum_size = Vector2(32, 32)
	bird.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bird.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bird.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bird_row.add_child(bird)

	var birds := Label.new()
	birds.text = "Birds: 0"
	birds.add_theme_font_size_override("font_size", 19)
	bird_row.add_child(birds)

	_cards.append(card)
	_names.append(player_name)
	_scores.append(score)
	_birds.append(birds)
	_statuses.append(status)

	return card


func _connect_signals() -> void:
	if EventBus.has_signal("online_stats_updated"):
		EventBus.connect(
			"online_stats_updated",
			Callable(self, "update_players")
		)

	if EventBus.has_signal("online_turn_changed"):
		EventBus.connect(
			"online_turn_changed",
			Callable(self, "update_turn")
		)

	EventBus.ai_chat_toggled.connect(
		func(opened: bool):
			_chat_open = opened
	)


func update_players(players: Dictionary) -> void:
	_players = players.duplicate(true)
	_refresh_cards()


func update_turn(
	current_player_id: int,
	_turn_id: int,
	phase: String
) -> void:
	_active_id = current_player_id
	_phase = phase

	if phase == "FINISHED":
		_turn_label.text = "MATCH FINISHED"
	elif phase == "RESOLVING":
		_turn_label.text = "SHOT IN PLAY"
	elif _active_id <= 0:
		_turn_label.text = "Waiting for match"
	elif _active_id == _local_id:
		_turn_label.text = "YOUR TURN"
	else:
		_turn_label.text = "OPPONENT'S TURN"

	_refresh_cards()
	if MatchSession.state == MatchSession.State.LOADING:
		_turn_label.text = "LOADING MATCH..."


func _refresh_session_state() -> void:
	update_turn(_active_id, 0, _phase)


func _refresh_cards() -> void:
	var ids: Array = _players.keys()
	ids.sort()

	if ids.has(_local_id):
		ids.erase(_local_id)
		ids.push_front(_local_id)

	for index in range(2):
		if index >= ids.size():
			_names[index].text = "Waiting for player"
			_names[index].tooltip_text = ""
			_scores[index].text = "Score: 0"
			_birds[index].text = "Birds: 0"
			_statuses[index].text = "WAITING"
			_style_card(index, false)
			continue

		var id := int(ids[index])
		var player: Dictionary = _players[id]

		var fallback_name := "Player %d" % (index + 1)
		var roster: Dictionary = NetworkManager.players.get(id, {})

		var display_name := str(
			roster.get("name", player.get("name", fallback_name))
		)

		if id == _local_id:
			display_name = "You: " + display_name

		_names[index].text = display_name
		_names[index].tooltip_text = display_name

		_scores[index].text = "Score: %d" % int(
			player.get("score", 0)
		)

		_birds[index].text = "Birds: %d" % int(
			player.get("birds_left", 0)
		)

		var active := id == _active_id

		_statuses[index].text = "PLAYING" if active else "WAITING"

		_style_card(index, active)


func _style_card(index: int, active: bool) -> void:
	var fill := Color("fff8e6")

	if active:
		fill = Color("fff0b5")

	var style := UIStyle.panel(fill, 15, 14)

	if active:
		style.border_color = Color("e5a539")
		style.set_border_width_all(4)

	_cards[index].add_theme_stylebox_override(
		"panel",
		style
	)

	_statuses[index].add_theme_color_override(
		"font_color",
		Color("18835d") if active else Color("65808f")
	)


func _on_coach_pressed() -> void:
	EventBus.ai_chat_toggled.emit(not _chat_open)
