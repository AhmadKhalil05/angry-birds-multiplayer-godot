extends CanvasLayer

const Series = preload("res://scenes/game/network/RoundSeries.gd")
const UIStyle = preload("res://scenes/ui/GameUI.gd")

signal rematch_requested
signal return_to_lobby_requested

enum Result {
	VICTORY,
	DEFEAT,
	DRAW
}

@export var preview_mode: bool = false
@export var preview_result: Result = Result.VICTORY
@export var preview_resolution: Vector2i = Vector2i(1280, 720)
@export var preview_opponent_ready: bool = false

var _root: Control
var _panel: PanelContainer

var _symbol: Label
var _title: Label
var _message: Label

var _name_one: Label
var _name_two: Label

var _score_one: Label
var _score_two: Label
var _totals: Array[Label] = []
var _history: HBoxContainer
var _series_time: Label
var _content: VBoxContainer
var _scores_title: Label
var _bonuses: Array[Label] = []

var _ready_one: Label
var _ready_two: Label

var _rematch_button: Button
var _lobby_button: Button

var _local_id: int = 0
var _opponent_id: int = -1

var _rematch_pending: bool = false
var _result_visible: bool = false


func _ready() -> void:
	layer = 4

	_build_ui()
	_root.hide()

	if preview_mode:
		get_window().size = preview_resolution
		_show_preview()

	else:
		_connect_signals()
		MatchSession.series_changed.connect(_refresh_series)
		MatchSession.rematch_changed.connect(_on_rematch_readiness)
		MatchSession.session_closed.connect(func(_reason: String): hide_results())


func _build_ui() -> void:
	_root = Control.new()
	add_child(_root)

	_root.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	_root.theme = UIStyle.get_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.40)

	_root.add_child(shade)

	shade.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var center := CenterContainer.new()
	_root.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(600, 440)

	_panel.add_theme_stylebox_override(
		"panel",
		UIStyle.panel(Color("fff8e6"), 22, 28)
	)

	center.add_child(_panel)

	var content := VBoxContainer.new()
	_content = content
	content.alignment = BoxContainer.ALIGNMENT_CENTER

	content.add_theme_constant_override(
		"separation", 16
	)

	_panel.add_child(content)

	_symbol = Label.new()
	_symbol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_symbol.add_theme_font_size_override("font_size", 38)
	content.add_child(_symbol)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 38)
	content.add_child(_title)

	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_font_size_override("font_size", 18)
	content.add_child(_message)

	var scores_title := Label.new()
	_scores_title = scores_title
	scores_title.text = "FINAL SCORES"
	scores_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scores_title.add_theme_font_size_override("font_size", 19)
	content.add_child(scores_title)

	var players_row := HBoxContainer.new()

	players_row.add_theme_constant_override(
		"separation", 16
	)

	content.add_child(players_row)

	players_row.add_child(_create_player_card(true))
	players_row.add_child(_create_player_card(false))

	_history = HBoxContainer.new()
	_history.alignment = BoxContainer.ALIGNMENT_CENTER
	_history.add_theme_constant_override("separation", 8)
	content.add_child(_history)
	_series_time = Label.new()
	_series_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_series_time.add_theme_font_size_override("font_size", 15)
	content.add_child(_series_time)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER

	buttons.add_theme_constant_override(
		"separation", 14
	)

	content.add_child(buttons)

	_rematch_button = Button.new()
	_rematch_button.text = "Rematch"
	_rematch_button.custom_minimum_size = Vector2(210, 50)
	_rematch_button.theme_type_variation = &"Primary"
	_rematch_button.focus_mode = Control.FOCUS_ALL

	_rematch_button.pressed.connect(
		_on_rematch_pressed
	)

	buttons.add_child(_rematch_button)

	_lobby_button = Button.new()
	_lobby_button.text = "Return to Lobby"
	_lobby_button.custom_minimum_size = Vector2(230, 50)
	_lobby_button.theme_type_variation = &"Quiet"
	_lobby_button.focus_mode = Control.FOCUS_ALL

	_lobby_button.pressed.connect(
		_on_lobby_pressed
	)

	buttons.add_child(_lobby_button)

	_setup_keyboard_focus()

	UIStyle.bind_buttons(self)


func _create_player_card(is_local: bool) -> PanelContainer:
	var card := PanelContainer.new()

	card.custom_minimum_size = Vector2(240, 140)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	card.add_theme_stylebox_override(
		"panel",
		UIStyle.panel(Color("f5ead0"), 14, 16)
	)

	var content := VBoxContainer.new()

	content.add_theme_constant_override(
		"separation", 8
	)

	card.add_child(content)

	var player_name := Label.new()

	player_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	player_name.add_theme_font_size_override("font_size", 18)

	content.add_child(player_name)

	var player_score := Label.new()

	player_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_score.add_theme_font_size_override("font_size", 30)

	content.add_child(player_score)
	var bonus := Label.new()
	bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bonus.add_theme_font_size_override("font_size", 15)
	content.add_child(bonus)
	_bonuses.append(bonus)

	var total := Label.new()
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	total.add_theme_font_size_override("font_size", 15)
	content.add_child(total)
	_totals.append(total)
	var ready_status := Label.new()

	ready_status.text = "Not ready"
	ready_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ready_status.add_theme_font_size_override("font_size", 15)

	content.add_child(ready_status)

	if is_local:
		_name_one = player_name
		_score_one = player_score
		_ready_one = ready_status

	else:
		_name_two = player_name
		_score_two = player_score
		_ready_two = ready_status

	return card


func _setup_keyboard_focus() -> void:
	_rematch_button.focus_next = _rematch_button.get_path_to(
		_lobby_button
	)

	_rematch_button.focus_previous = _rematch_button.get_path_to(
		_lobby_button
	)

	_lobby_button.focus_next = _lobby_button.get_path_to(
		_rematch_button
	)

	_lobby_button.focus_previous = _lobby_button.get_path_to(
		_rematch_button
	)

	_rematch_button.focus_neighbor_right = _rematch_button.get_path_to(
		_lobby_button
	)

	_lobby_button.focus_neighbor_left = _lobby_button.get_path_to(
		_rematch_button
	)


func _connect_signals() -> void:
	if EventBus.has_signal("online_match_finished"):
		EventBus.connect(
			"online_match_finished",
			Callable(self, "_on_match_finished")
		)

	if EventBus.has_signal("online_turn_changed"):
		EventBus.connect(
			"online_turn_changed",
			Callable(self, "_on_turn_changed")
		)

	NetworkManager.lobby_changed.connect(
		_refresh_readiness
	)


func _on_match_finished(
	winner_id: int,
	is_draw: bool,
	scores: Dictionary
) -> void:

	_local_id = multiplayer.get_unique_id()

	if "local_peer_id" in GameState:
		_local_id = int(GameState.get("local_peer_id"))

	_opponent_id = -1

	for id in scores.keys():
		if int(id) != _local_id:
			_opponent_id = int(id)
			break

	var result: Result = Result.DEFEAT

	if is_draw:
		result = Result.DRAW

	elif winner_id == _local_id:
		result = Result.VICTORY

	show_results(
		result,
		_get_player_name(_local_id),
		_get_player_name(_opponent_id),
		int(scores.get(_local_id, 0)),
		int(scores.get(_opponent_id, 0))
	)


func _get_player_name(id: int) -> String:
	var roster: Dictionary = NetworkManager.players.get(id, {})
	var player: Dictionary = GameState.players.get(id, {})

	return str(
		roster.get(
			"name",
			player.get("name", "Player")
		)
	)


func show_results(
	result: Result,
	local_name: String,
	opponent_name: String,
	local_score: int,
	opponent_score: int
) -> void:

	_result_visible = true
	_symbol.add_theme_font_size_override("font_size", 38)
	_title.add_theme_font_size_override("font_size", 38)
	_content.add_theme_constant_override("separation", 16)
	_scores_title.show()
	_rematch_pending = false

	_rematch_button.disabled = false
	_rematch_button.text = "Rematch"

	_name_one.text = "You: " + local_name
	_name_one.tooltip_text = local_name

	_name_two.text = opponent_name
	_name_two.tooltip_text = opponent_name

	_score_one.text = str(local_score)
	_score_two.text = str(opponent_score)
	var ids := [_local_id, _opponent_id]
	for index in range(2):
		var bonus := int(GameState.players.get(ids[index], {}).get("bird_bonus", 0))
		_bonuses[index].text = "BIRD BONUS +%d" % bonus
		_bonuses[index].visible = bonus > 0

	update_rematch_readiness(false, false)

	var accent := Color("b18330")

	match result:

		Result.VICTORY:
			_symbol.text = "***"
			_title.text = "VICTORY!"
			_message.text = "Your score takes the round."

			accent = Color("b18330")

		Result.DEFEAT:
			_symbol.text = "!"
			_title.text = "DEFEAT"
			_message.text = "Round complete. Ready for a rematch?"

			accent = Color("b73842")

		Result.DRAW:
			_symbol.text = "="
			_title.text = "DRAW"
			_message.text = "Both players finished with the same score."

			accent = Color("4386b8")

	_symbol.add_theme_color_override(
		"font_color", accent
	)

	_title.add_theme_color_override(
		"font_color", accent
	)

	var style := UIStyle.panel(
		Color("fff8e6"), 22, 28 if MatchSession.series.is_empty() else 20
	)

	style.border_color = accent
	style.set_border_width_all(3)

	_panel.add_theme_stylebox_override(
		"panel", style
	)

	_refresh_series()
	_root.show()
	if not preview_mode:
		_play_result_sound.call_deferred(result)

	UIStyle.appear(_panel)

	_rematch_button.grab_focus.call_deferred()


func _play_result_sound(result: int) -> void:
	if not MatchSession.series.is_empty() and MatchSession.series.history.size() == Series.ROUNDS:
		var winner: int = Series.standings(MatchSession.series).winner
		result = Result.DRAW if winner == -1 else (Result.VICTORY if winner == _local_id else Result.DEFEAT)
	AudioManager.play_sound("victory" if result == Result.VICTORY else ("defeat" if result == Result.DEFEAT else "click"))


func _advance_label() -> String:
	if MatchSession.series.is_empty(): return "Rematch"
	return "New cup" if MatchSession.series.history.size() == Series.ROUNDS else "Next round"


func _refresh_series() -> void:
	var cup: Dictionary = MatchSession.series
	_history.visible = not cup.is_empty()
	_series_time.visible = not cup.is_empty()
	for total in _totals: total.visible = not cup.is_empty()
	if not _result_visible or cup.is_empty(): return
	_content.add_theme_constant_override("separation", 10)
	_scores_title.hide()
	_title.add_theme_font_size_override("font_size", 32)
	var table := Series.standings(cup)
	var ids := [_local_id, _opponent_id]
	for index in range(2):
		_totals[index].text = "%d WINS / TOTAL %d" % [table.wins.get(ids[index], 0), table.totals.get(ids[index], 0)]
	for child in _history.get_children():
		_history.remove_child(child)
		child.queue_free()
	for index in range(Series.ROUNDS):
		var chip := Label.new()
		chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.custom_minimum_size.x = 60
		chip.add_theme_font_size_override("font_size", 13)
		chip.text = "%d · –" % (index + 1)
		var color := Color("807761")
		if index < cup.history.size():
			var entry: Dictionary = cup.history[index]
			var red: int = entry.scores[cup.player_ids[0]]
			var blue: int = entry.scores[cup.player_ids[1]]
			chip.text = "%d · %s" % [index + 1, "DRAW" if red == blue else ("RED" if red > blue else "BLUE")]
			color = Color("b18330") if red == blue else (Color("d74532") if red > blue else Color("318fb9"))
			chip.tooltip_text = "%s: %d - %d / %s" % [Series.TITLES[index], red, blue, Series.clock(entry.seconds)]
		chip.add_theme_color_override("font_color", color)
		_history.add_child(chip)
	_symbol.text = "ROUND %d / %d" % [cup.round_index, Series.ROUNDS]
	_symbol.add_theme_font_size_override("font_size", 18)
	_series_time.text = "CUP PLAY TIME " + Series.clock(table.seconds)
	if cup.history.size() == Series.ROUNDS:
		var accent := Color("4386b8") if table.winner == -1 else (Color("b18330") if table.winner == _local_id else Color("b73842"))
		_symbol.add_theme_color_override("font_color", accent)
		_title.add_theme_color_override("font_color", accent)
		var style := UIStyle.panel(Color("fff8e6"), 22, 20)
		style.border_color = accent
		style.set_border_width_all(3)
		_panel.add_theme_stylebox_override("panel", style)
		_title.text = "CUP DRAW" if table.winner == -1 else ("CUP CHAMPION" if table.winner == _local_id else "CUP DEFEAT")
		_message.text = "%d rounds complete. Total points break ties." % Series.ROUNDS
	else:
		_message.text = "NEXT: " + Series.TITLES[mini(int(cup.round_index), Series.ROUNDS - 1)].to_upper()
	_rematch_button.text = "Waiting..." if _rematch_pending else _advance_label()


func update_rematch_readiness(
	local_ready: bool,
	opponent_ready: bool
) -> void:

	_ready_one.text = "READY" if local_ready else "NOT READY"
	_ready_two.text = "READY" if opponent_ready else "NOT READY"

	_ready_one.add_theme_color_override(
		"font_color",
		Color("18835d") if local_ready else Color("65808f")
	)

	_ready_two.add_theme_color_override(
		"font_color",
		Color("18835d") if opponent_ready else Color("65808f")
	)

	if local_ready:
		_rematch_button.text = "Waiting..."
		_rematch_button.disabled = true

	else:
		_rematch_button.text = _advance_label()
		_rematch_button.disabled = _rematch_pending

	if local_ready and opponent_ready:
		_message.text = "Both players are ready!"
		_rematch_button.text = "Ready!"


func _refresh_readiness() -> void:
	if MatchSession.is_active():
		_on_rematch_readiness(MatchSession.rematch_readiness)
		return
	if not _result_visible:
		return

	if not NetworkManager.has_session():
		return

	if NetworkManager.match_running:
		return

	var local_player: Dictionary = NetworkManager.players.get(
		_local_id, {}
	)

	var opponent: Dictionary = NetworkManager.players.get(
		_opponent_id, {}
	)

	update_rematch_readiness(
		bool(local_player.get("ready", false)),
		bool(opponent.get("ready", false))
	)


func _on_rematch_readiness(readiness: Dictionary) -> void:
	if _result_visible:
		update_rematch_readiness(bool(readiness.get(_local_id, false)), bool(readiness.get(_opponent_id, false)))


func _on_rematch_pressed() -> void:
	if _rematch_pending:
		return

	_rematch_pending = true

	_rematch_button.text = "Requested"
	_rematch_button.disabled = true

	if preview_mode:
		update_rematch_readiness(
			true,
			preview_opponent_ready
		)

		if preview_opponent_ready:
			_message.text = "Both players are ready!"
			_rematch_button.text = "Ready!"

		else:
			_message.text = "Waiting for your opponent..."

	else:
		_message.text = "Waiting for your opponent."
		rematch_requested.emit()

	_lobby_button.grab_focus.call_deferred()


func _on_lobby_pressed() -> void:
	if preview_mode:
		hide_results()
		return

	return_to_lobby_requested.emit()


func _on_turn_changed(
	_player_id: int,
	_turn_id: int,
	phase: String
) -> void:

	if phase == "AIMING":
		hide_results()


func hide_results() -> void:
	_result_visible = false
	_rematch_pending = false
	_root.hide()


func _show_preview() -> void:
	match preview_result:

		Result.VICTORY:
			show_results(
				Result.VICTORY,
				"Wijdan",
				"Ahmad",
				4500,
				2800
			)

		Result.DEFEAT:
			show_results(
				Result.DEFEAT,
				"Wijdan",
				"Ahmad",
				2800,
				4500
			)

		Result.DRAW:
			show_results(
				Result.DRAW,
				"Wijdan",
				"Ahmad",
				3500,
				3500
			)
