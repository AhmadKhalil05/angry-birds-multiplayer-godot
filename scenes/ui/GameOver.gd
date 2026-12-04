extends CanvasLayer

const UIStyle = preload("res://scenes/ui/GameUI.gd")
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
var result_visible := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	$Card.theme = UIStyle.get_theme()
	EventBus.game_over_triggered.connect(_on_game_over)
	%PlayAgainBtn.pressed.connect(func(): EventBus.restart_requested.emit())
	%MenuBtn.pressed.connect(func(): Navigation.go_to(get_tree(), "res://scenes/ui/MainMenu.tscn"))
	UIStyle.bind_buttons(self)
	hide()


func _on_game_over(winner_id: int, scores: Dictionary) -> void:
	if result_visible:
		return
	result_visible = true
	var won := winner_id == 1
	%WinnerLabel.text = "LEVEL CLEARED!" if won else "OUT OF BIRDS"
	%ScoreLabel.text = str(scores.get(1, 0))
	var birds := int(GameState.players.get(1, {}).get("birds_left", 0))
	%BonusLabel.text = "Bird bonus +%d" % (birds * 500) if won else "Give it another shot."
	for index in range(3):
		var star := %Stars.get_child(index) as TextureRect
		star.modulate = Color.WHITE if index < GameState.stars else Color(0.35, 0.32, 0.22, 0.2)
	show()
	AudioManager.play_sound("victory" if won else "defeat")
	UIStyle.appear($Card)
	%PlayAgainBtn.grab_focus()
