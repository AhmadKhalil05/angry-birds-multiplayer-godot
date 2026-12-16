extends Node
## Developer calibration: real shots, no teleports or scripted target destruction.

const Campaign = preload("res://scenes/game/levels/Campaign.gd")
var tree: SceneTree
var game: Node
const Shots = preload("res://debug/CampaignShots.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	tree.current_scene = null
	var temp_dir := OS.get_environment("TMPDIR")
	if temp_dir.is_empty():
		temp_dir = OS.get_environment("TEMP") if OS.has_feature("windows") else "/tmp"
	CampaignProgress.save_path = temp_dir.path_join("angry-birds-probe-%d.cfg" % Time.get_ticks_usec())
	CampaignProgress.load_progress()
	var first := 0
	var last := Campaign.LEVELS.size()
	var calibration := OS.get_environment("CALIBRATION")
	var recipes: Dictionary = JSON.parse_string(calibration) if calibration != "" else {}
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--last="): last = mini(int(argument.trim_prefix("--last=")), last)
		if argument.begins_with("--level="):
			first = clampi(int(argument.trim_prefix("--level=")) - 1, 0, Campaign.LEVELS.size() - 1)
	for index in range(first, last):
		tree.paused = false
		GameState.current_level_path = Campaign.LEVELS[index]
		tree.change_scene_to_file("res://scenes/game/Game.tscn")
		await _frames(252)
		game = tree.current_scene
		print("PROBE_INITIAL:", JSON.stringify(_snapshot(index + 1)))
		game.level.arm()
		await _frames(240)
		var pulls: Array = []
		if recipes.has(str(index + 1)):
			for xy in recipes[str(index + 1)]: pulls.append(Vector2(xy[0], xy[1]))
		else:
			pulls = Shots.PULLS[index]
		for pull in pulls:
			if GameState.current_phase == GameState.Phase.GAME_OVER:
				break
			var token: int = game.turns.turn_id
			game.sling.aim_at(pull)
			game.sling.release()
			for _frame in range(2000):
				await tree.process_frame
				if GameState.current_phase == GameState.Phase.GAME_OVER or token != game.turns.turn_id:
					break
			await _frames(4)
			var state := _snapshot(index + 1)
			state["pull"] = str(pull)
			print("PROBE_SHOT:", JSON.stringify(state))
	tree.paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CampaignProgress.save_path))
	tree.quit()


func _snapshot(number: int) -> Dictionary:
	var bodies: Array = []
	for body in game.level.get_children():
		if body is RigidBody2D:
			bodies.append({"name": body.name, "health": snappedf(body.health, 0.1), "x": snappedf(body.position.x, 0.1), "y": snappedf(body.position.y, 0.1)})
	return {"level": number, "pigs": game.remaining_targets(), "score": GameState.players[1]["score"], "birds": game.turns.get_birds_left(1), "result": GameState.round_result, "bodies": bodies}


func _frames(count: int) -> void:
	for _frame in range(count):
		await tree.process_frame
