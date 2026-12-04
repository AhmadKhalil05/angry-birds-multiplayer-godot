extends CanvasLayer

const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")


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
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	hide()
	GameState.reset()

	Navigation.go_to(
		get_tree(),
		"res://scenes/ui/MainMenu.tscn"
	)
