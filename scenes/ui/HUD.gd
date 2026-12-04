extends CanvasLayer

const UIStyle = preload("res://scenes/ui/GameUI.gd")
var _score_tween: Tween


func _ready() -> void:
	$Root.theme = UIStyle.get_theme()
	EventBus.score_updated.connect(_on_score_updated)
	EventBus.birds_left_updated.connect(_on_birds_updated)
	EventBus.targets_updated.connect(_on_targets_updated)
	%PauseBtn.pressed.connect(func():
		if GameState.current_phase == GameState.Phase.PLAYING:
			EventBus.pause_toggled.emit(true)
	)
	UIStyle.bind_buttons(self)


func _on_score_updated(player_id: int, value: int) -> void:
	if player_id != 1:
		return
	%ScoreP1.text = "%s" % value
	if _score_tween != null and _score_tween.is_valid():
		_score_tween.kill()
	%ScoreP1.pivot_offset = %ScoreP1.size * 0.5
	%ScoreP1.scale = Vector2(1.12, 1.12)
	_score_tween = create_tween()
	_score_tween.tween_property(%ScoreP1, "scale", Vector2.ONE, 0.2)


func _on_birds_updated(player_id: int, count: int) -> void:
	if player_id == 1:
		set_birds_left(count)


func set_birds_left(count: int) -> void:
	%BirdsLeft.text = "%d" % count
	for index in range(3):
		var icon := %BirdIcons.get_child(index) as TextureRect
		icon.modulate = Color.WHITE if index < count else Color(0.3, 0.35, 0.2, 0.25)


func _on_targets_updated(remaining: int, _total: int) -> void:
	%TargetsLeft.text = "%d targets" % remaining


func show_launch_hint(show_hint: bool) -> void:
	%LaunchHint.visible = show_hint
