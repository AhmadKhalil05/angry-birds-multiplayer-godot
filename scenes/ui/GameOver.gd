## GameOver.gd
## ============================================================
## Game-over / results screen
##
## Owner: UI/UX Designer (layout)
##        GDScript Developer (score display logic)
## ============================================================
extends CanvasLayer

func _ready() -> void:
	$VBox/PlayAgainBtn.pressed.connect(_on_play_again_pressed)
	$VBox/MenuBtn.pressed.connect(_on_menu_pressed)

	EventBus.game_over_triggered.connect(_on_game_over)
	hide()

func _on_game_over(winner_id: int, scores: Dictionary) -> void:
	show()
	$VBox/WinnerLabel.text = "Player %d Wins!" % winner_id
	var score_lines := ""
	for pid in scores:
		score_lines += "P%d: %d\n" % [pid, scores[pid]]
	$VBox/ScoreLabel.text = score_lines.strip_edges()

func _on_play_again_pressed() -> void:
	hide()
	EventBus.scene_change_requested.emit(GameState.current_level_path)

func _on_menu_pressed() -> void:
	hide()
	GameState.reset()
	EventBus.scene_change_requested.emit("res://scenes/ui/MainMenu.tscn")
