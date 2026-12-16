extends Node

const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const BlockScene = preload("res://scenes/game/objects/Block.tscn")
const PigScene = preload("res://scenes/game/objects/Pig.tscn")
const Shots = preload("res://debug/CampaignShots.gd")
var checks := 0
var failures: Array[String] = []
var tree: SceneTree
var game: Node
var _destroyed_count := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	tree.current_scene = null
	var temp_dir := OS.get_environment("TMPDIR")
	if temp_dir.is_empty():
		temp_dir = OS.get_environment("TEMP") if OS.has_feature("windows") else "/tmp"
	CampaignProgress.save_path = temp_dir.path_join("angry-birds-campaign-%d.cfg" % Time.get_ticks_usec())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CampaignProgress.save_path))
	CampaignProgress.load_progress()
	await _material_checks()
	await _falling_debris()
	GameState.reset()
	tree.change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	await _frames(12)
	tree.current_scene.get_node("VBox/PlayBtn").pressed.emit()
	await _frames(12)
	_check(tree.current_scene.scene_file_path == "res://scenes/ui/LevelSelect.tscn", "Play opens level selection")
	tree.current_scene.get_node("%Cards").get_child(0).pressed.emit()
	await _frames(12)
	for index in range(Campaign.LEVELS.size()):
		game = tree.current_scene
		_check(GameState.current_level_path == Campaign.LEVELS[index], "campaign opens level %d" % (index + 1))
		_check(game.turns.get_birds_left(1) == [3, 4, 5, 5, 5, 5, 6, 6, 4, 4, 6, 5, 5, 5, 6, 5, 5, 6, 6, 5, 6, 5, 6, 6, 7][index], "level bird budget matches HUD")
		var starting_pigs: int = [1, 3, 3, 4, 5, 7, 8, 9, 8, 7, 8, 7, 8, 9, 9, 8, 10, 9, 9, 9, 11, 9, 11, 10, 13][index]
		var positions: Dictionary = {}
		for body in game.level.get_children():
			if body is RigidBody2D:
				positions[body] = body.position
		await _frames(240)
		_check(game.remaining_targets() == starting_pigs and GameState.players[1]["score"] == 0, "level %d is stable before the first shot" % (index + 1))
		for body in positions:
			_check(body.position.distance_to(positions[body]) < (4.0 if index < 5 else 9.0), "authored body rests without a spawn overlap: " + str(body.name))
		game.level.arm()
		await _frames(240)
		var resting_health := true
		for body in positions:
			resting_health = resting_health and is_instance_valid(body) and is_equal_approx(body.health, body.maximum_health)
		_check(resting_health, "resting weight does not damage an armed tower")
		_check(game.get_node("HUD").get_node("%LevelName").text.contains(str(index + 1) + "/25"), "HUD identifies the current level")
		for attempt in range(1 if index < 5 else Shots.ATTEMPTS):
			if attempt > 0:
				if GameState.round_result != "defeat": break
				game.get_node("GameOverScreen").get_node("%PlayAgainBtn").pressed.emit()
				await _frames(12)
				game = tree.current_scene
				_check(game.remaining_targets() == starting_pigs, "retry rebuilds all targets")
				await _frames(480)
			for pull in Shots.attempt(index,attempt):
				if GameState.current_phase == GameState.Phase.GAME_OVER:
					break
				var token: int = game.turns.turn_id
				var birds: int = game.turns.get_birds_left(1)
				game.sling.aim_at(pull)
				_check(game.sling.release(), "a legal pull launches into the real structure")
				_check(game.turns.get_birds_left(1) == birds - 1, "exactly one bird is spent")
				if not await _until(func(): return token != game.turns.turn_id or GameState.current_phase == GameState.Phase.GAME_OVER, "falling structure settles before the next turn"):
					_finish()
					return
				await _frames(4)
				var survivors: Array = []
				for body in game.level.get_children():
					if body.is_in_group("level_target"):
						survivors.append({"x": snappedf(body.position.x, 1), "y": snappedf(body.position.y, 1), "health": snappedf(body.health, 1)})
				print("LEVEL_SHOT:", JSON.stringify({"level": index + 1, "pigs": game.remaining_targets(), "score": GameState.players[1]["score"], "pull": str(pull), "survivors": survivors}))
			if GameState.round_result == "victory": break
		_check(GameState.round_result == "victory" and game.remaining_targets() == 0, "level %d can be won with real shots inside its bird budget" % (index + 1))
		_check(GameState.players[1]["score"] >= starting_pigs * 1000, "pigs and destroyed structures award points")
		_check(tree.paused, "a cleared level stops gameplay")
		_check(CampaignProgress.get_stars(Campaign.LEVELS[index]) == GameState.stars, "victory saves its stars")
		_check(CampaignProgress.get_best_score(Campaign.LEVELS[index]) == GameState.players[1]["score"], "victory saves the final score including bird bonus")
		var results: Node = game.get_node("GameOverScreen")
		var card := results.get_node("Card") as Control
		_check(Rect2(Vector2.ZERO, tree.root.get_visible_rect().size).encloses(card.get_global_rect()), "results controls fit the viewport")
		if GameState.round_result != "victory":
			_finish()
			return
		if index + 1 < Campaign.LEVELS.size():
			_check(results.get_node("%NextBtn").visible, "Next level is available after victory")
			_check(CampaignProgress.is_unlocked(index + 1), "victory unlocks the next card")
			results.get_node("%NextBtn").pressed.emit()
			await _frames(12)
			_check(not tree.paused and GameState.players[1]["score"] == 0, "next level starts with fresh round state")
		else:
			_check(not results.get_node("%NextBtn").visible, "final level has no invalid next destination")
			_check(results.get_node("%WinnerLabel").text == "CAMPAIGN CLEARED!", "final victory identifies campaign completion")
			results.get_node("%PlayAgainBtn").pressed.emit()
			await _frames(12)
			game = tree.current_scene
			_check(GameState.current_level_path == Campaign.LEVELS[-1] and game.remaining_targets() == 13, "Replay rebuilds the same final level")
			_check(GameState.players[1]["score"] == 0 and game.turns.get_birds_left(1) == 7, "Replay resets score, health and bird budget")
			_check(CampaignProgress.get_stars(Campaign.LEVELS[-1]) > 0, "Replay preserves earned progress")
	_finish()


func _material_checks() -> void:
	var arena := Node2D.new()
	add_child(arena)
	var bodies: Array = []
	for material in range(3):
		var block = BlockScene.instantiate()
		block.material_type = material
		block.freeze = true
		arena.add_child(block)
		_check(not block.concealed and block._texture != null, "solo players can see each material")
		block.damage_enabled = true
		block.destroyed.connect(func(_kind, _points, _player, _at, _color): _destroyed_count += 1)
		bodies.append(block)
		block.receive_hit(160.0, 1)
	_check(not bodies[1].alive, "glass breaks under a moderate impact")
	_check(bodies[0].alive and bodies[0].health < bodies[0].maximum_health, "wood cracks before it breaks")
	_check(bodies[2].alive and bodies[2].health > bodies[0].health, "stone provides stronger protection")
	bodies[1].receive_hit(10000.0, 1)
	await _frames(5)
	_check(_destroyed_count == 1, "a destroyed body awards its destruction exactly once")
	arena.queue_free()
	await _frames(3)


func _falling_debris() -> void:
	var arena := Node2D.new()
	add_child(arena)
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(640, 664)
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(1800, 80)
	collision.shape = shape
	floor_body.add_child(collision)
	arena.add_child(floor_body)
	var pig = PigScene.instantiate()
	pig.position = Vector2(650, 601)
	arena.add_child(pig)
	pig.damage_enabled = true
	await _frames(240)
	_check(pig.alive and is_equal_approx(pig.health, pig.maximum_health), "a pig can rest on the floor without losing health")
	var block = BlockScene.instantiate()
	block.material_type = 2
	block.dimensions = Vector2(70, 35)
	block.position = Vector2(650, 320)
	arena.add_child(block)
	block.damage_enabled = true
	var pig_id: int = pig.get_instance_id()
	await _until(func():
		var target := instance_from_id(pig_id)
		return not is_instance_valid(target) or not target.alive
	, "falling debris defeats a pig through a real physics contact")
	arena.queue_free()
	await _frames(4)


func _until(predicate: Callable, label: String) -> bool:
	for _frame in range(2100):
		await tree.process_frame
		if predicate.call():
			_check(true, label)
			return true
	_check(false, "timeout: " + label)
	return false


func _frames(count: int) -> void:
	for _frame in range(count):
		await tree.process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	print("CHECK [levels] " + label)
	if not condition:
		failures.append(label)
		push_error("FAIL [levels] " + label)


func _finish() -> void:
	tree.paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CampaignProgress.save_path))
	CampaignProgress.save_path = CampaignProgress.DEFAULT_PATH
	print("LEVEL_TEST_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)
