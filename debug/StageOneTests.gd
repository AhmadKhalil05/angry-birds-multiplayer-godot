extends Node
## UI and slingshot regression using a controlled practice fixture.

var checks := 0
var failures: Array[String] = []
var tree: SceneTree
var game: Node
var _saved_volumes: Array


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	load("res://debug/VisualReview.tscn")
	_saved_volumes = [Preferences.master_volume, Preferences.music_volume, Preferences.effects_volume, Preferences.fullscreen]
	var temp_dir := OS.get_environment("TMPDIR")
	if temp_dir.is_empty():
		temp_dir = OS.get_environment("TEMP") if OS.has_feature("windows") else "/tmp"
	Preferences.save_path = temp_dir.path_join("angry-birds-stage-one-%d.cfg" % Time.get_ticks_usec())
	Preferences.master_volume = 0.0
	Preferences.apply_audio()
	tree.current_scene = null
	tree.change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	await _frames(30)
	_check(tree.current_scene.scene_file_path == "res://scenes/ui/MainMenu.tscn", "main menu opens")
	_bounds(tree.current_scene.get_node("VBox"), "main menu controls")
	tree.current_scene.get_node("VBox/PlayBtn").pressed.emit()
	await _frames(10)
	tree.current_scene.get_node("%Cards").get_child(0).pressed.emit()
	await _frames(10)
	game = tree.current_scene
	GameState.current_level_path = "res://scenes/game/practice/PracticeRange.tscn"
	tree.reload_current_scene()
	await _frames(10)
	game = tree.current_scene
	_check(game.scene_file_path == "res://scenes/game/Game.tscn", "Play opens the integrated game")
	_check(GameState.players.size() == 1 and GameState.players.has(1), "single-player roster is fresh")
	var tiles := game.get_node("Scenery/TileMapLayer") as TileMapLayer
	_check(tiles.get_used_cells().size() == 44 and tiles.tile_set.get_terrain_sets_count() == 1, "The terrain grid spans the playfield")
	_check(tiles.get_cell_tile_data(Vector2i.ZERO).get_custom_data("surface") == "grass" and tiles.get_cell_tile_data(Vector2i(19, 1)).get_custom_data("surface") == "soil", "The tile layer keeps grass and soil metadata")
	_check(game.remaining_targets() == 3, "practice fixture is available for focused UI regression")
	_check(game.turns.get_birds_left(1) == 3, "round starts with three birds")
	_check(game.get_node("HUD").get_node("%ScoreP1").text == "0", "HUD starts at zero")
	for key in [KEY_T, KEY_Y, KEY_G]:
		await _key(key)
	_check(GameState.players[1]["score"] == 0 and GameState.current_phase == GameState.Phase.PLAYING, "dummy keys cannot affect the real game")
	_check(game.turns.get_birds_left(1) == 3, "dummy keys do not consume birds")
	var origin: Vector2 = game.sling.anchor.global_position
	await _mouse(origin, true)
	await _mouse(origin, false)
	_check(game.turns.get_birds_left(1) == 3, "clicking without pulling does not consume a bird")
	await _mouse(origin, true)
	var motion := InputEventMouseMotion.new()
	motion.position = tree.root.get_final_transform() * (origin + Vector2(-300, 100))
	Input.parse_input_event(motion)
	await _frames(2)
	_check(game.sling.is_dragging and game.active_bird.global_position.distance_to(origin) > 8.0, "mouse drag actually moves the bird")
	_check(game.active_bird.global_position.distance_to(origin) <= 105.1, "drag distance is limited")
	game.get_node("HUD").get_node("%PauseBtn").pressed.emit()
	await _frames(2)
	_check(tree.paused and GameState.current_phase == GameState.Phase.PAUSED, "HUD pauses physics and state together")
	_check(game.active_bird.global_position.is_equal_approx(origin), "pausing cancels a held drag")
	var pause: CanvasLayer = game.get_node("PauseMenu")
	_check(pause.visible, "pause menu is visible")
	_bounds(pause.get_node("Card"), "pause menu")
	pause.get_node("%SettingsBtn").pressed.emit()
	await _frames(3)
	var settings: Control = pause.settings_panel
	_check(is_instance_valid(settings) and tree.paused, "settings opens without unpausing")
	_bounds(settings.get_node("VBox"), "settings controls")
	settings.get_node("%MusicSlider").value = 0.0
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "music slider mutes only its bus")
	_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "effects stay enabled when music is muted")
	var config := ConfigFile.new()
	_check(config.load(Preferences.save_path) == OK and float(config.get_value("audio", "music_volume", -1)) == 0.0, "audio choices are persisted")
	settings.get_node("VBox/BackBtn").pressed.emit()
	await _frames(3)
	_check(tree.paused and not is_instance_valid(pause.settings_panel), "Back returns to the paused game")
	await _key(KEY_ESCAPE)
	_check(not tree.paused and GameState.current_phase == GameState.Phase.PLAYING, "Escape resumes once")
	_check(not game.sling.release(), "cancelled drag cannot launch on a later release")
	# Each shot travels through Godot's real rigid-body/contact pipeline.
	for shot in range(3):
		var before_score: int = GameState.players[1]["score"]
		var before_targets: int = game.remaining_targets()
		var old_token: int = game.turns.turn_id
		if shot == 0:
			await _mouse(origin, true)
			motion.position = tree.root.get_final_transform() * (origin + Vector2(-91, 29))
			Input.parse_input_event(motion)
			await _frames(2)
			await _mouse(origin + Vector2(-91, 29), false)
			_check(game.turns.phase == TurnManager.Phase.RESOLVING, "mouse release launches the first shot")
		else:
			game.sling.aim_at(Vector2(-96, 42))
			_check(game.sling.release(), "shot %d is accepted" % (shot + 1))
		_check(game.turns.get_birds_left(1) == 2 - shot, "shot %d consumes exactly one bird" % (shot + 1))
		_check(not game.sling.release(), "a second release cannot duplicate the shot")
		if shot == 0:
			await _frames(16)
			EventBus.pause_toggled.emit(true)
			var frozen_at: Vector2 = game.active_bird.global_position
			await _frames(30)
			_check(game.active_bird.global_position.is_equal_approx(frozen_at), "a flying bird stays still while paused")
			EventBus.pause_toggled.emit(false)
		if not await _until(func(): return game.turns.turn_id != old_token or GameState.current_phase == GameState.Phase.GAME_OVER, "shot settles or clears the range"):
			_finish()
			return
		await _frames(3)
		_check(game.remaining_targets() < before_targets, "shot %d physically hits a target" % (shot + 1))
		_check(GameState.players[1]["score"] > before_score, "real target damage updates the score")
		_check(game.get_node("HUD").get_node("%ScoreP1").text == str(GameState.players[1]["score"]), "HUD matches the authoritative score")
	_check(GameState.round_result == "victory" and tree.paused, "clearing the final target wins, including on the last bird")
	var results: CanvasLayer = game.get_node("GameOverScreen")
	_check(results.visible and results.get_node("%WinnerLabel").text == "LEVEL CLEARED!", "victory presentation is correct")
	_check(GameState.stars == 1, "three used birds award one star")
	_bounds(results.get_node("Card"), "results card")
	results.get_node("%PlayAgainBtn").pressed.emit()
	await _frames(12)
	game = tree.current_scene
	_check(not tree.paused and GameState.players[1]["score"] == 0, "replay clears score and pause state")
	_check(game.turns.get_birds_left(1) == 3 and game.remaining_targets() == 3, "replay rebuilds birds and targets")
	for _shot in range(3):
		game.sling.aim_at(Vector2(90, 0))
		var token: int = game.turns.turn_id
		game.sling.release()
		if not await _until(func(): return game.turns.turn_id != token or GameState.current_phase == GameState.Phase.GAME_OVER, "missed shot resolves"):
			_finish()
			return
		await _frames(3)
	_check(GameState.round_result == "defeat" and tree.paused, "three misses cause a loss")
	results = game.get_node("GameOverScreen")
	_check(results.visible and results.get_node("%WinnerLabel").text == "OUT OF BIRDS", "loss does not announce a winner")
	_check(GameState.stars == 0 and GameState.players[1]["score"] == 0, "loss awards no stars or bird bonus")
	await _key(KEY_ESCAPE)
	_check(tree.paused and GameState.current_phase == GameState.Phase.GAME_OVER, "Escape cannot resume a finished round")
	results.get_node("%MenuBtn").pressed.emit()
	await _frames(10)
	_check(tree.current_scene.scene_file_path == "res://scenes/ui/LevelSelect.tscn" and not tree.paused, "Level select exits a finished round cleanly")
	_check(GameState.players.is_empty(), "menu transition clears the old roster")
	_check(EventBus.scene_change_requested.get_connections().is_empty(), "game scene router disconnects on exit")
	tree.current_scene.get_node("%Cards").get_child(0).pressed.emit()
	await _frames(10)
	game = tree.current_scene
	await _key(KEY_SPACE)
	_check(game.turns.phase == TurnManager.Phase.RESOLVING and game.turns.get_birds_left(1) == 2, "Space launches a real bird")
	EventBus.pause_toggled.emit(true)
	game.get_node("PauseMenu").get_node("%RestartBtn").pressed.emit()
	await _frames(12)
	game = tree.current_scene
	_check(not tree.paused and game.turns.get_birds_left(1) == 3, "Restart from pause creates a fresh round")
	await _frames(90)
	_check(game.remaining_targets() == 1 and GameState.players[1]["score"] == 0, "callbacks from the old flight cannot affect a restarted round")
	_finish()


func _until(predicate: Callable, label: String) -> bool:
	for _frame in range(1800):
		await tree.process_frame
		if predicate.call():
			_check(true, label)
			return true
	_check(false, "timeout: " + label)
	return false


func _frames(count: int) -> void:
	for _frame in range(count):
		await tree.process_frame


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await _frames(2)


func _mouse(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = tree.root.get_final_transform() * at
	event.global_position = event.position
	event.pressed = pressed
	Input.parse_input_event(event)
	await _frames(3)


func _bounds(control: Control, label: String) -> void:
	var bounds := control.get_global_rect()
	var viewport := Rect2(Vector2.ZERO, tree.root.get_visible_rect().size)
	_check(viewport.encloses(bounds), label + " fits the viewport")


func _check(condition: bool, label: String) -> void:
	checks += 1
	print("CHECK [stage-one] " + label)
	if not condition:
		failures.append(label)
		push_error("FAIL [stage-one] " + label)


func _finish() -> void:
	tree.paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Preferences.save_path))
	Preferences.save_path = Preferences.DEFAULT_PATH
	Preferences.master_volume = _saved_volumes[0]
	Preferences.music_volume = _saved_volumes[1]
	Preferences.effects_volume = _saved_volumes[2]
	Preferences.fullscreen = _saved_volumes[3]
	Preferences.apply_audio()
	print("STAGE_ONE_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)
