extends CanvasLayer

const UIStyle = preload("res://scenes/ui/GameUI.gd")
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
const SettingsScene = preload("res://scenes/ui/Settings.tscn")
var settings_panel: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	$Card.theme = UIStyle.get_theme()
	%ResumeBtn.pressed.connect(func(): EventBus.pause_toggled.emit(false))
	%RestartBtn.pressed.connect(func(): EventBus.restart_requested.emit())
	%SettingsBtn.pressed.connect(_open_settings)
	%QuitBtn.pressed.connect(func(): Navigation.go_to(get_tree(), "res://scenes/ui/MainMenu.tscn"))
	EventBus.pause_toggled.connect(_on_pause_toggled)
	UIStyle.bind_buttons(self)
	if GameState.is_online:
		%RestartBtn.hide()
		%QuitBtn.text = "Leave match"
	hide()


func _on_pause_toggled(paused: bool) -> void:
	if GameState.current_phase == GameState.Phase.GAME_OVER:
		return
	visible = paused
	if paused:
		$Card.show()
		UIStyle.appear($Card)
		%ResumeBtn.grab_focus()
	elif is_instance_valid(settings_panel):
		settings_panel.queue_free()
		settings_panel = null


func _open_settings() -> void:
	if is_instance_valid(settings_panel):
		return
	settings_panel = SettingsScene.instantiate()
	settings_panel.opened_from_pause = true
	settings_panel.back_requested.connect(_close_settings)
	$Card.hide()
	add_child(settings_panel)


func _close_settings() -> void:
	settings_panel.queue_free()
	settings_panel = null
	$Card.show()
	%SettingsBtn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and not is_instance_valid(settings_panel) and event.is_action_pressed("ui_pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		EventBus.pause_toggled.emit(false)
