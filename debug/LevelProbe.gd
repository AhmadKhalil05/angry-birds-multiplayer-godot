extends Node
## Developer calibration: real shots, no teleports or scripted target destruction.

const Campaign = preload("res://scenes/game/levels/Campaign.gd")
var tree: SceneTree
var game: Node
var recipes := [
	[Vector2(-90, 34), Vector2(-92, 28), Vector2(-82, 20)],
	[Vector2(-84, 24), Vector2(-96, 42), Vector2(-96, 42), Vector2(-84, 24)],
	[Vector2(-90, 40), Vector2(-96, 42), Vector2(-90, 34), Vector2(-94, 26), Vector2(-96, 42)],
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	tree.current_scene = null
	for index in range(3):
		tree.paused = false
		GameState.current_level_path = Campaign.LEVELS[index]
		tree.change_scene_to_file("res://scenes/game/Game.tscn")
		await _frames(240)
		game = tree.current_scene
		print("PROBE_INITIAL:", JSON.stringify(_snapshot(index + 1)))
		for pull in recipes[index]:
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
