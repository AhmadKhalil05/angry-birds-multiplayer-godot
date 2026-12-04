extends Node
## Development capture scene. Run with a rendering device, not --headless.

var tree: SceneTree
var output_dir := "res://.godot/previews"
const Campaign = preload("res://scenes/game/levels/Campaign.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	tree.current_scene = null
	tree.change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	await _capture("01-menu")
	tree.current_scene.get_node("VBox/SettingsBtn").pressed.emit()
	await _capture("02-settings")
	tree.current_scene.get_node("VBox/BackBtn").pressed.emit()
	await _frames(4)
	tree.current_scene.get_node("VBox/PlayBtn").pressed.emit()
	await _capture("03-game")
	var game := tree.current_scene
	game.sling.aim_at(Vector2(-96, 42))
	game.sling.is_dragging = true
	game.sling.queue_redraw()
	await _capture("04-aim")
	EventBus.pause_toggled.emit(true)
	await _capture("05-pause")
	game.get_node("PauseMenu").get_node("%SettingsBtn").pressed.emit()
	await _capture("06-pause-settings")
	game.get_node("PauseMenu").settings_panel.get_node("VBox/BackBtn").pressed.emit()
	EventBus.pause_toggled.emit(false)
	await _shoot(game, [Vector2(-90, 34)])
	await _capture("07-results")
	game.get_node("GameOverScreen").get_node("%NextBtn").pressed.emit()
	await _capture("08-level-two")
	game = tree.current_scene
	await _shoot(game, [Vector2(-84, 24), Vector2(-96, 42)])
	game.get_node("GameOverScreen").get_node("%NextBtn").pressed.emit()
	await _capture("09-citadel")
	game = tree.current_scene
	await _shoot(game, [Vector2(-90, 40), Vector2(-96, 42), Vector2(-90, 34), Vector2(-94, 26), Vector2(-96, 42)])
	await _capture("10-campaign-cleared")
	tree.paused = false
	GameState.current_level_path = Campaign.LEVELS[0]
	tree.reload_current_scene()
	await _frames(30)
	game = tree.current_scene
	await _shoot(game, [Vector2(90, 0), Vector2(90, 0), Vector2(90, 0)])
	await _capture("11-defeat")
	tree.paused = false
	print("PREVIEW_FILES: " + ProjectSettings.globalize_path(output_dir))
	tree.quit()


func _shoot(game: Node, pulls: Array) -> void:
	for pull in pulls:
		if GameState.current_phase == GameState.Phase.GAME_OVER:
			break
		var token: int = game.turns.turn_id
		game.sling.aim_at(pull)
		game.sling.release()
		for _frame in range(2100):
			await tree.process_frame
			if token != game.turns.turn_id or GameState.current_phase == GameState.Phase.GAME_OVER:
				break
		await _frames(4)


func _capture(file_name: String) -> void:
	await _frames(35)
	await RenderingServer.frame_post_draw
	var image := tree.root.get_texture().get_image()
	var error := image.save_png(output_dir.path_join(file_name + ".png"))
	if error != OK:
		push_error("Could not save " + file_name)


func _frames(count: int) -> void:
	for _frame in range(count):
		await tree.process_frame
