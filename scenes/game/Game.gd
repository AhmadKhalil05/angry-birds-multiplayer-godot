## Game.gd
## ============================================================
## Root game-scene controller
##
## Responsibilities:
##   • Listen to EventBus.scene_change_requested and change scenes.
##   • Forward ui_pause input to EventBus.
##   • Coordinate level loading (actual level scenes go in scenes/game/levels/).
##
## Owner: GDScript Developer & Integration Lead
## ============================================================
extends Node2D

func _ready() -> void:
	# Scene-change requests from any screen are handled here.
	EventBus.scene_change_requested.connect(_on_scene_change_requested)
	GameState.current_phase = GameState.Phase.PLAYING

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_pause"):
		EventBus.pause_toggled.emit(not get_tree().paused)

# ------------------------------------------------------------------
# Scene transitions
# ------------------------------------------------------------------
func _on_scene_change_requested(scene_path: String) -> void:
	# Reset pause state before leaving.
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)
