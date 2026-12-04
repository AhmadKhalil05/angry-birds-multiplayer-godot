extends Node2D
## F6-only UI fixture; none of these keys are installed in Game.tscn.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.begin_single_player()
	AudioManager.play_music("game")
	EventBus.pause_toggled.connect(func(paused: bool):
		if GameState.current_phase != GameState.Phase.GAME_OVER:
			GameState.current_phase = GameState.Phase.PAUSED if paused else GameState.Phase.PLAYING
			get_tree().paused = paused
	)
	EventBus.restart_requested.connect(func():
		get_tree().paused = false
		get_tree().reload_current_scene.call_deferred()
	)
	EventBus.scene_change_requested.connect(func(path: String):
		get_tree().paused = false
		GameState.reset()
		get_tree().change_scene_to_file.call_deferred(path)
	)
	EventBus.birds_left_updated.emit(1, 3)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("ui_pause") and GameState.current_phase == GameState.Phase.PLAYING:
		EventBus.pause_toggled.emit(true)
	elif GameState.current_phase == GameState.Phase.PLAYING:
		if event.physical_keycode == KEY_T:
			GameState.add_score(1, 100)
			GameState.players[1]["birds_left"] = maxi(0, GameState.players[1]["birds_left"] - 1)
			EventBus.birds_left_updated.emit(1, GameState.players[1]["birds_left"])
		elif event.physical_keycode == KEY_G or event.physical_keycode == KEY_L:
			var won: bool = event.physical_keycode == KEY_G
			GameState.current_phase = GameState.Phase.GAME_OVER
			GameState.stars = 3 if won else 0
			EventBus.game_over_triggered.emit(1 if won else -1, {1: GameState.players[1]["score"]})
			get_tree().paused = true
