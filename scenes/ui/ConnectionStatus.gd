extends CanvasLayer

const UIStyle = preload("res://scenes/ui/GameUI.gd")
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")

signal return_to_lobby_requested
signal dismiss_requested
signal cancel_connection_requested

enum Status {
	WAITING,
	CONNECTING,
	CONNECTION_FAILED,
	OPPONENT_DISCONNECTED,
	HOST_DISCONNECTED
}

@export var preview_mode: bool = false
@export var preview_state: Status = Status.WAITING

var _root: Control
var _panel: PanelContainer
var _title_label: Label
var _message_label: Label
var _indicator: Label
var _lobby_button: Button
var _dismiss_button: Button
var _progress: ProgressBar

var _current_status: int = -1
var _waiting_dismissed: bool = false
var _had_opponent: bool = false


func _ready() -> void:
	layer = 5

	_build_ui()
	_root.hide()

	if preview_mode:
		show_status(preview_state)
	else:
		_connect_network_signals()
		_sync_network_state()
		MatchSession.session_closed.connect(_on_session_closed)


func _on_session_closed(reason: String) -> void:
	show_status(Status.HOST_DISCONNECTED if reason == "host_disconnected" else Status.OPPONENT_DISCONNECTED)
	if reason in ["level_load_failed", "level_load_timeout"]:
		_title_label.text = "Unable to start match"
		_message_label.text = "Return to the lobby and try again."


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
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_root.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(480, 260)

	_panel.add_theme_stylebox_override(
		"panel",
		UIStyle.panel(Color("fff8e6"), 22, 28)
	)

	center.add_child(_panel)

	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER

	content.add_theme_constant_override(
		"separation", 18
	)

	_panel.add_child(content)

	_indicator = Label.new()
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_indicator.add_theme_font_size_override(
		"font_size", 38
	)

	content.add_child(_indicator)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_title_label.add_theme_font_size_override(
		"font_size", 26
	)

	content.add_child(_title_label)

	_message_label = Label.new()
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_message_label.add_theme_font_size_override(
		"font_size", 18
	)

	content.add_child(_message_label)

	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(0, 16)
	_progress.indeterminate = true
	_progress.show_percentage = false
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE

	content.add_child(_progress)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER

	buttons.add_theme_constant_override(
		"separation", 12
	)

	content.add_child(buttons)

	_dismiss_button = Button.new()
	_dismiss_button.text = "Dismiss"
	_dismiss_button.custom_minimum_size = Vector2(140, 48)
	_dismiss_button.theme_type_variation = &"Quiet"
	_dismiss_button.focus_mode = Control.FOCUS_ALL

	_dismiss_button.pressed.connect(
		_on_dismiss_pressed
	)

	buttons.add_child(_dismiss_button)

	_lobby_button = Button.new()
	_lobby_button.text = "Return to Lobby"
	_lobby_button.custom_minimum_size = Vector2(220, 48)
	_lobby_button.theme_type_variation = &"Primary"
	_lobby_button.focus_mode = Control.FOCUS_ALL

	_lobby_button.pressed.connect(
		_on_lobby_pressed
	)

	buttons.add_child(_lobby_button)

	UIStyle.bind_buttons(self)


func show_status(state: Status) -> void:
	_current_status = state

	_root.show()

	_progress.hide()
	_dismiss_button.hide()
	_lobby_button.show()

	_dismiss_button.text = "Dismiss"

	var accent := Color("d74532")

	match state:

		Status.WAITING:
			_indicator.text = "..."
			_title_label.text = "Waiting for your opponent"
			_message_label.text = "Your friend hasn't joined yet."

			accent = Color("b18330")
			_progress.show()
			_dismiss_button.show()
			_lobby_button.hide()

		Status.CONNECTING:
			_indicator.text = "..."
			_title_label.text = "Connecting..."
			_message_label.text = "Joining your friend's room."

			accent = Color("4386b8")
			_progress.show()
			_lobby_button.hide()

			_dismiss_button.text = "Cancel"
			_dismiss_button.show()

		Status.CONNECTION_FAILED:
			_indicator.text = "!"
			_title_label.text = "Unable to connect"
			_message_label.text = "Please return to the lobby and try again."

		Status.OPPONENT_DISCONNECTED:
			_indicator.text = "!"
			_title_label.text = "Opponent disconnected"
			_message_label.text = "Your opponent has left the room."

		Status.HOST_DISCONNECTED:
			_indicator.text = "!"
			_title_label.text = "Host disconnected"
			_message_label.text = "The room is no longer available."

	_indicator.add_theme_color_override(
		"font_color", accent
	)

	var style := UIStyle.panel(
		Color("fff8e6"), 22, 28
	)

	style.border_color = accent
	style.set_border_width_all(3)

	_panel.add_theme_stylebox_override(
		"panel", style
	)

	UIStyle.appear(_panel)

	if _lobby_button.visible:
		_lobby_button.grab_focus.call_deferred()

	elif _dismiss_button.visible:
		_dismiss_button.grab_focus.call_deferred()


func hide_status() -> void:
	_root.hide()
	_current_status = -1


func _connect_network_signals() -> void:
	NetworkManager.lobby_changed.connect(
		_sync_network_state
	)

	NetworkManager.join_failed.connect(
		_on_join_failed
	)

	NetworkManager.server_lost.connect(
		_on_server_lost
	)

	EventBus.peer_left.connect(
		_on_peer_left
	)


func _sync_network_state() -> void:
	if GameState.is_online and MatchSession.state == MatchSession.State.CLOSED:
		return
	var state = NetworkManager.state

	if state == NetworkManager.ConnectionState.CONNECTING:
		_waiting_dismissed = false

		if _current_status != Status.CONNECTING:
			show_status(Status.CONNECTING)

		return

	if NetworkManager.has_session():
		if NetworkManager.players.size() >= 2:
			_had_opponent = true
			_waiting_dismissed = false
			hide_status()
			return

	if state == NetworkManager.ConnectionState.HOSTING:

		if _current_status == Status.OPPONENT_DISCONNECTED:
			return

		if not _waiting_dismissed:
			if _current_status != Status.WAITING:
				show_status(Status.WAITING)

		return

	_waiting_dismissed = false
	_had_opponent = false

	if _current_status in [
		Status.CONNECTION_FAILED,
		Status.HOST_DISCONNECTED
	]:
		return

	hide_status()


func _on_join_failed() -> void:
	show_status(Status.CONNECTION_FAILED)


func _on_server_lost() -> void:
	_had_opponent = false
	show_status(Status.HOST_DISCONNECTED)


func _on_peer_left(_peer_id: int) -> void:
	if NetworkManager.is_host() and _had_opponent:
		_had_opponent = false
		show_status(Status.OPPONENT_DISCONNECTED)


func _on_dismiss_pressed() -> void:
	if _current_status == Status.CONNECTING:

		if not preview_mode:
			if NetworkManager.state == NetworkManager.ConnectionState.CONNECTING:
				NetworkManager.leave()

		hide_status()
		cancel_connection_requested.emit()
		return

	if _current_status == Status.WAITING:
		_waiting_dismissed = true

	hide_status()
	dismiss_requested.emit()


func _on_lobby_pressed() -> void:
	if NetworkManager.is_host():
		_waiting_dismissed = true

	hide_status()
	return_to_lobby_requested.emit()

	if preview_mode:
		return

	var current_scene := get_tree().current_scene

	if current_scene == null:
		return

	if current_scene.scene_file_path == "res://scenes/ui/Lobby.tscn":
		return

	Navigation.go_to(
		get_tree(),
		"res://scenes/ui/Lobby.tscn"
	)
