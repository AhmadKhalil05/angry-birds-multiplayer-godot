extends Node
## Development capture scene. Run with a rendering device, not --headless.

const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const Shots = preload("res://debug/CampaignShots.gd")
var tree: SceneTree
var output_dir := "res://.godot/previews"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	var temp_dir := OS.get_environment("TMPDIR")
	if temp_dir.is_empty():
		temp_dir = OS.get_environment("TEMP") if OS.has_feature("windows") else "/tmp"
	CampaignProgress.save_path = temp_dir.path_join("angry-birds-visual-%d.cfg" % Time.get_ticks_usec())
	CampaignProgress.load_progress()
	tree.current_scene = null
	tree.change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	await _capture("01-menu")
	tree.current_scene.get_node("VBox/HelpBtn").pressed.emit()
	await _capture("01a-how-to-play")
	tree.current_scene.help_panel.close_help()
	await _frames(4)
	tree.current_scene.get_node("VBox/SettingsBtn").pressed.emit()
	await _capture("02-settings")
	tree.current_scene.get_node("VBox/BackBtn").pressed.emit()
	await _frames(4)
	tree.current_scene.get_node("VBox/PlayBtn").pressed.emit()
	await _capture("03-level-select")
	tree.current_scene.get_node("%Cards").get_child(0).pressed.emit()
	await _capture("04-game")
	var game := tree.current_scene
	game.sling.aim_at(Vector2(-96, 42))
	game.sling.is_dragging = true
	game.sling.queue_redraw()
	await _capture("05-aim")
	EventBus.pause_toggled.emit(true)
	await _capture("06-pause")
	game.get_node("PauseMenu").get_node("%SettingsBtn").pressed.emit()
	await _capture("07-pause-settings")
	game.get_node("PauseMenu").settings_panel.get_node("VBox/BackBtn").pressed.emit()
	EventBus.pause_toggled.emit(false)
	if not await _shoot(game, Shots.PULLS[0]):
		return
	await _capture("08-results")
	var names := ["", "09-level-two", "10-citadel", "11-bridge", "12-stronghold"]
	for index in range(1, Campaign.LEVELS.size()):
		game.get_node("GameOverScreen").get_node("%NextBtn").pressed.emit()
		await _capture(names[index] if index < names.size() else "fort-%02d" % (index + 1))
		game = tree.current_scene
		if not _require(GameState.current_level_path == Campaign.LEVELS[index], "capture loaded the expected level"):
			return
		for attempt in range(1 if index < 5 else Shots.ATTEMPTS):
			if attempt > 0:
				game.get_node("GameOverScreen").get_node("%PlayAgainBtn").pressed.emit()
				await _frames(24)
				game = tree.current_scene
			if not await _shoot(game, Shots.attempt(index, attempt),true,index >= 5):
				return
			if GameState.round_result == "victory": break
		if not _require(GameState.round_result == "victory", "clear level %d" % (index+1)): return
	await _capture("13-campaign-cleared")
	game.get_node("GameOverScreen").get_node("%MenuBtn").pressed.emit()
	await _capture("14-level-select-cleared")
	if not _require(CampaignProgress.unlocked_count() == 25, "all levels are unlocked after campaign completion"):
		return
	tree.current_scene.show_page(0)
	tree.current_scene.get_node("%Cards").get_child(0).pressed.emit()
	await _frames(35)
	game = tree.current_scene
	if not await _shoot(game, [Vector2(90, 0), Vector2(90, 0), Vector2(90, 0)], false):
		return
	await _capture("15-defeat")
	tree.paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CampaignProgress.save_path))
	print("PREVIEW_FILES: " + ProjectSettings.globalize_path(output_dir))
	tree.quit()


func _shoot(game: Node, pulls: Array, victory: bool = true, can_replay := false) -> bool:
	RenderingServer.render_loop_enabled = false
	await _frames(240)
	for pull in pulls:
		if GameState.current_phase == GameState.Phase.GAME_OVER:
			break
		var token: int = game.turns.turn_id
		game.sling.aim_at(pull)
		if not _require(game.sling.release(), "capture launches a legal shot"):
			return false
		var resolved := false
		for _frame in range(2100):
			await tree.process_frame
			if token != game.turns.turn_id or GameState.current_phase == GameState.Phase.GAME_OVER:
				resolved = true
				break
		if not _require(resolved, "capture shot settles before its timeout"):
			return false
		await _frames(4)
		var survivors: Array = []
		for body in game.level.get_children():
			if body.is_in_group("level_target"):
				survivors.append({"x": snappedf(body.position.x, 1), "y": snappedf(body.position.y, 1), "health": snappedf(body.health, 1)})
		print("VISUAL_SHOT:", JSON.stringify({"level": GameState.current_level_path, "pull": str(pull), "result": GameState.round_result, "survivors": survivors}))
	RenderingServer.render_loop_enabled = true
	if can_replay and GameState.round_result == "defeat": return true
	return _require(GameState.round_result == ("victory" if victory else "defeat"), "intended result for " + GameState.current_level_path)


func _require(condition: bool, label: String) -> bool:
	if not condition:
		push_error("FAIL [visual] " + label)
		tree.quit(1)
	return condition


func _capture(file_name: String) -> void:
	await _frames(35)
	await RenderingServer.frame_post_draw
	var image := tree.root.get_texture().get_image()
	var error := image.save_png(output_dir.path_join(file_name + ".png"))
	_require(error == OK, "save " + file_name)
	print("CAPTURED: " + file_name)


func _frames(count: int) -> void:
	for _frame in range(count):
		await tree.process_frame
