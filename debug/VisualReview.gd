extends Node
## Development capture scene. Run with a rendering device, not --headless.

var tree: SceneTree
var output_dir := "res://.godot/previews"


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
	for target in game.level.get_children():
		if target.has_method("receive_hit"):
			target.receive_hit(200.0, 1)
	await _capture("07-results")
	tree.paused = false
	print("PREVIEW_FILES: " + ProjectSettings.globalize_path(output_dir))
	tree.quit()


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
