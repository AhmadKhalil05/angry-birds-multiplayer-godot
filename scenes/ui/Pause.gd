extends CanvasLayer

const SettingsScene = preload("res://scenes/ui/Settings.tscn")

var settings_panel: Control = null

func _ready() -> void:
	$VBox/ResumeBtn.pressed.connect(_on_resume_pressed)
	$VBox/SettingsBtn.pressed.connect(_on_settings_pressed)
	$VBox/QuitBtn.pressed.connect(_on_quit_pressed)

	EventBus.pause_toggled.connect(_on_pause_toggled)
	hide()


func _on_pause_toggled(is_paused: bool) -> void:
	visible = is_paused
	get_tree().paused = is_paused


func _on_resume_pressed() -> void:
	EventBus.pause_toggled.emit(false)


func _on_settings_pressed() -> void:
	if is_instance_valid(settings_panel):
		return

	settings_panel = SettingsScene.instantiate()
	settings_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	settings_panel.opened_from_pause = true
	settings_panel.back_requested.connect(_on_settings_back)

	$VBox.hide()
	$Overlay.hide()

	add_child(settings_panel)


func _on_settings_back() -> void:
	settings_panel.queue_free()
	settings_panel = null

	$Overlay.show()
	$VBox.show()


func _on_quit_pressed() -> void:
	get_tree().paused = false
	EventBus.scene_change_requested.emit("res://scenes/ui/MainMenu.tscn")
