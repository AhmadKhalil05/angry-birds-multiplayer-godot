extends Control
## Room controls. MatchSession owns synchronized game loading and match RPCs.

@export_file("*.tscn") var game_scene_path: String = ""
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const CLICK = preload("res://assets/audio/ui/click_001.ogg")
const CONFIRM = preload("res://assets/audio/ui/confirmation_001.ogg")
const ERROR_SOUND = preload("res://assets/audio/ui/error_001.ogg")
const UIStyle = preload("res://scenes/ui/GameUI.gd")
const INK := Color("193447")
const MUTED := Color("65808f")
const GREEN := Color("18835d")
const RED := Color("b73842")

@onready var player_name: LineEdit = %PlayerName
@onready var host_address: LineEdit = %HostAddress
@onready var port: SpinBox = %Port
@onready var ready_button: Button = %ReadyBtn
@onready var start_button: Button = %StartBtn


func _ready() -> void:
	_style_lobby()
	%FormatSelect.add_item("Fortress Cup / %d rounds" % Series.ROUNDS)
	%FormatSelect.add_item("Single round")
	%FormatSelect.item_selected.connect(func(index: int):
		if NetworkManager.is_host(): MatchSession.set_cup_mode(index == 0)
		elif NetworkManager.state == NetworkManager.ConnectionState.DISCONNECTED:
			MatchSession.cup_mode = index == 0
			_refresh()
	)
	for index in range(Series.LEVELS.size()):
		var layout := (load(Series.LEVELS[index]) as PackedScene).instantiate()
		%LevelSelect.add_item("%d · %s" % [index + 1, layout.title])
		layout.free()
	%LevelSelect.item_selected.connect(func(index: int):
		if NetworkManager.is_host(): MatchSession.set_level(Series.LEVELS[index])
		elif NetworkManager.state == NetworkManager.ConnectionState.DISCONNECTED: MatchSession.selected_level = Series.LEVELS[index]
	)
	MatchSession.selection_changed.connect(_refresh)
	%HostBtn.pressed.connect(_on_host_pressed)
	%JoinBtn.pressed.connect(_on_join_pressed)
	%LeaveBtn.pressed.connect(_on_leave_pressed)
	%BackBtn.pressed.connect(_on_back_pressed)
	%CopyBtn.pressed.connect(_on_copy_pressed)
	ready_button.toggled.connect(_on_ready_toggled)
	start_button.pressed.connect(_on_start_pressed)
	host_address.text_submitted.connect(func(_value: String): _on_join_pressed())
	NetworkManager.lobby_changed.connect(_refresh)
	EventBus.match_started.connect(_on_match_started)
	_refresh()


func _style_lobby() -> void:
	theme = UIStyle.get_theme()
	theme.default_font_size = 17
	for state in ["normal", "hover", "pressed", "disabled"]:
		theme.set_stylebox(state, "OptionButton", theme.get_stylebox(state, "Button"))
	theme.set_color("font_color", "OptionButton", UIStyle.INK)
	theme.set_color("font_disabled_color", "OptionButton", Color("807761"))
	for field in [player_name, host_address, port.get_line_edit()]:
		field.add_theme_font_size_override("font_size", 20)
		for state in ["normal", "read_only", "focus"]:
			field.add_theme_stylebox_override(state, UIStyle.panel(Color("fffdf3"), 10, 12))
		field.add_theme_color_override("font_color", UIStyle.INK)
		field.add_theme_color_override("font_uneditable_color", Color("807761"))
		field.add_theme_color_override("font_placeholder_color", Color("807761"))
	for button in find_children("*", "Button", true, false):
		button.add_theme_font_size_override("font_size", 17)
		button.custom_minimum_size.y = 42
	%HostBtn.theme_type_variation = &"Primary"
	%StartBtn.theme_type_variation = &"Primary"
	%LevelSelect.get_popup().theme = theme
	%FormatSelect.get_popup().theme = theme
	theme.set_stylebox("panel", "PopupMenu", UIStyle.panel())
	theme.set_stylebox("hover", "PopupMenu", UIStyle.panel(Color("ffe4a0"), 4, 4))
	theme.set_color("font_color", "PopupMenu", UIStyle.INK)
	theme.set_color("font_hover_color", "PopupMenu", UIStyle.INK)
	theme.set_font_size("font_size", "PopupMenu", 19)
	UIStyle.bind_buttons(self)


func _on_host_pressed() -> void:
	var error := NetworkManager.host_game(player_name.text, int(port.value))
	_play_sound(CONFIRM if error == OK else ERROR_SOUND)


func _on_join_pressed() -> void:
	if NetworkManager.state != NetworkManager.ConnectionState.DISCONNECTED:
		return
	var error := NetworkManager.join_game(host_address.text, player_name.text, int(port.value))
	_play_sound(CLICK if error == OK else ERROR_SOUND)


func _on_ready_toggled(pressed: bool) -> void:
	NetworkManager.set_ready(pressed)
	_play_sound(CONFIRM if pressed else CLICK)


func _on_start_pressed() -> void:
	if NetworkManager.match_running:
		NetworkManager.end_match()
	else:
		NetworkManager.start_match()
	_play_sound(CONFIRM)


func _on_leave_pressed() -> void:
	NetworkManager.leave()
	_play_sound(CLICK)


func _on_back_pressed() -> void:
	NetworkManager.leave(false)
	Navigation.go_to(get_tree(), "res://scenes/ui/MainMenu.tscn")


func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(NetworkManager.server_address)
	%RoomAddress.text = "Address copied: %s  |  Port %d" % [NetworkManager.server_address, NetworkManager.server_port]
	_play_sound(CLICK)


func _on_match_started() -> void:
	_play_sound(CONFIRM)
	if NetworkManager.is_host():
		MatchSession.begin_from_lobby()


func _refresh() -> void:
	%FormatSelect.disabled = NetworkManager.state in [NetworkManager.ConnectionState.CONNECTING, NetworkManager.ConnectionState.CONNECTED] or NetworkManager.match_running
	%FormatSelect.select(0 if MatchSession.cup_mode else 1)
	%LevelSelect.disabled = MatchSession.cup_mode or NetworkManager.state == NetworkManager.ConnectionState.CONNECTING or NetworkManager.state == NetworkManager.ConnectionState.CONNECTED or NetworkManager.match_running
	%LevelSelect.select(0 if MatchSession.cup_mode else Series.LEVELS.find(MatchSession.selected_level))
	%LevelSelect.tooltip_text = "Cup route: Outpost > Twin towers > Citadel > The bridge > Stronghold" if MatchSession.cup_mode else "Choose a fort for a single round"
	var connected := NetworkManager.has_session()
	var connecting := NetworkManager.state == NetworkManager.ConnectionState.CONNECTING
	var idle := not connected and not connecting
	if connected or connecting:
		player_name.text = NetworkManager.local_name
		host_address.text = NetworkManager.server_address
		port.value = NetworkManager.server_port
	player_name.editable = idle
	host_address.editable = idle
	port.editable = idle
	%HostBtn.disabled = not idle
	%JoinBtn.disabled = not idle
	%LeaveBtn.disabled = idle
	%LeaveBtn.text = "Cancel connection" if connecting else "Leave room"
	%CopyBtn.visible = NetworkManager.is_host()
	%RoomAddress.text = "Host: %s   |   Port: %d" % [NetworkManager.server_address, NetworkManager.server_port] if connected else "Two players. One room."
	%PlayerCount.text = "%d / 2 PLAYERS" % NetworkManager.players.size()
	%Status.text = NetworkManager.status_text
	%Status.add_theme_color_override("font_color", RED if NetworkManager.status_is_error else INK)

	var badge := "OFFLINE"
	if connecting:
		badge = "CONNECTING..."
	elif NetworkManager.match_running:
		badge = "MATCH READY"
	elif NetworkManager.countdown_remaining > 0:
		badge = "STARTING IN %d" % NetworkManager.countdown_remaining
	elif connected:
		badge = "ROOM OPEN" if NetworkManager.is_host() else "CONNECTED"
	%SessionBadge.text = badge
	%SessionBadge.add_theme_color_override("font_color", GREEN if connected else MUTED)

	var ids: Array = NetworkManager.players.keys()
	ids.sort()
	_render_slot(0, ids, %HostName, %HostStatus, %HostAvatar)
	_render_slot(1, ids, %GuestName, %GuestStatus, %GuestAvatar)
	var local_id := multiplayer.get_unique_id()
	var local_ready := bool(NetworkManager.players.get(local_id, {}).get("ready", false))
	ready_button.set_pressed_no_signal(local_ready)
	ready_button.text = "Ready!" if local_ready else "I'm ready"
	ready_button.disabled = not connected or NetworkManager.match_running
	start_button.text = "Reset lobby" if NetworkManager.match_running else "Start match"
	if not NetworkManager.is_host() and connected:
		start_button.text = "Host starts match"
	start_button.disabled = not NetworkManager.can_start_match()
	if NetworkManager.match_running:
		start_button.disabled = not NetworkManager.is_host()
	start_button.tooltip_text = "Both players must be ready. Only the host can start."


func _render_slot(index: int, ids: Array, name_label: Label, status_label: Label, avatar: TextureRect) -> void:
	if index >= ids.size():
		name_label.text = "Waiting for a friend" if index == 1 else "Your spot"
		status_label.text = "EMPTY SLOT"
		status_label.add_theme_color_override("font_color", MUTED)
		avatar.modulate = Color(1, 1, 1, 0.3)
		return
	var peer_id: int = ids[index]
	var player: Dictionary = NetworkManager.players[peer_id]
	var role := "HOST" if peer_id == 1 else "GUEST"
	var you := " / YOU" if peer_id == multiplayer.get_unique_id() else ""
	name_label.text = str(player["name"])
	var readiness := "READY" if player["ready"] else "NOT READY"
	status_label.text = "%s%s  ·  %s" % [role, you, readiness]
	status_label.add_theme_color_override("font_color", GREEN if player["ready"] else MUTED)
	avatar.modulate = Color.WHITE


func _play_sound(stream: AudioStream) -> void:
	if DisplayServer.get_name() != "headless":
		$Feedback.stream = stream
		$Feedback.play()
