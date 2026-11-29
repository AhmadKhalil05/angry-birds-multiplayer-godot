## Pause.gd
## ============================================================
## Pause-menu overlay
##
## Instanced into Game.tscn or added to the scene tree at runtime.
## Owner: UI/UX Designer
## ============================================================
extends CanvasLayer

func _ready() -> void:
	$VBox/ResumeBtn.pressed.connect(_on_resume_pressed)
	$VBox/SettingsBtn.pressed.connect(_on_settings_pressed)
	$VBox/QuitBtn.pressed.connect(_on_quit_pressed)

	EventBus.pause_toggled.connect(_on_pause_toggled)
	# Start hidden; shown when pause_toggled(true) fires.
	hide()

func _on_pause_toggled(is_paused: bool) -> void:
	visible = is_paused
	get_tree().paused = is_paused

func _on_resume_pressed() -> void:
	EventBus.pause_toggled.emit(false)

func _on_settings_pressed() -> void:
	# TODO: push Settings scene or show an in-game settings panel.
	pass

func _on_quit_pressed() -> void:
	get_tree().paused = false
	EventBus.scene_change_requested.emit("res://scenes/ui/MainMenu.tscn")
