extends Node

const Campaign = preload("res://scenes/game/levels/Campaign.gd")
var checks := 0
var failures: Array[String] = []
var tree: SceneTree
var mode := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--save-path="):
			CampaignProgress.save_path = argument.trim_prefix("--save-path=")
		elif argument.begins_with("--mode="):
			mode = argument.trim_prefix("--mode=")
	if CampaignProgress.save_path == CampaignProgress.DEFAULT_PATH or mode not in ["write", "read"]:
		push_error("ProgressTests requires an isolated save path and write/read mode")
		tree.quit(1)
		return
	_run.call_deferred()


func _run() -> void:
	tree.current_scene = null
	if mode == "write":
		await _write_checks()
	else:
		await _read_checks()
	tree.paused = false
	print("PROGRESS_TEST_RESULT:" + JSON.stringify({"checks": checks, "failures": failures}))
	tree.quit(0 if failures.is_empty() else 1)


func _write_checks() -> void:
	CampaignProgress.load_progress()
	_check(CampaignProgress.unlocked_count() == 1 and CampaignProgress.total_stars() == 0, "a fresh player starts with only Outpost unlocked")
	_check(not CampaignProgress.is_unlocked(-1) and not CampaignProgress.is_unlocked(5), "invalid card indices are rejected")
	_check(CampaignProgress.record_victory(Campaign.LEVELS[1], 4000, 3) == ERR_INVALID_PARAMETER, "a locked level cannot record a clear")
	_check(CampaignProgress.record_victory("res://debug/unknown.tscn", 4000, 3) == ERR_INVALID_PARAMETER, "practice and unknown paths cannot alter campaign progress")
	_check(CampaignProgress.record_victory(Campaign.LEVELS[0], -1, 3) == ERR_INVALID_PARAMETER, "negative scores cannot be persisted")
	_check(CampaignProgress.record_victory(Campaign.LEVELS[0], 0, 0) == ERR_INVALID_PARAMETER, "a defeat cannot unlock another stage")

	tree.change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	await _frames()
	tree.current_scene.get_node("VBox/PlayBtn").pressed.emit()
	await _frames()
	_check(tree.current_scene.scene_file_path == "res://scenes/ui/LevelSelect.tscn", "Play opens campaign selection")
	var cards: Node = tree.current_scene.get_node("%Cards")
	_check(cards.get_child_count() == 25, "all authored levels have a card")
	for index in range(5):
		var card := cards.get_child(index) as Button
		_check(card.disabled == (index > 0), "card %d reflects the fresh unlock state" % (index + 1))
		_check(_fits(card), "card %d fits the viewport" % (index + 1))
		var contents_fit := card.get_global_rect().encloses(card.get_node("%BestScore").get_global_rect())
		if not contents_fit:
			print("CARD_BOUNDS:", JSON.stringify({"card": str(card.get_global_rect()), "score": str(card.get_node("%BestScore").get_global_rect()), "content_minimum": str(card.get_node("Margin").get_combined_minimum_size())}))
		_check(contents_fit, "card contents stay inside the button")
	_check(_fits(tree.current_scene.get_node("%BackBtn")) and _fits(tree.current_scene.get_node("%TotalStars")), "selection header fits the viewport")
	for chapter in range(1, 5):
		tree.current_scene.get_node("%Next").pressed.emit()
		await _frames()
		for index in range(25):
			var card := cards.get_child(index) as Button
			_check(card.visible == (floori(index / 5.0) == chapter), "chapter only shows its five forts")
			if card.visible: _check(card.disabled and _fits(card), "locked card fits its chapter")
	tree.current_scene.show_page(0)
	cards.get_child(4).pressed.emit()
	await _frames()
	_check(tree.current_scene.scene_file_path == "res://scenes/ui/LevelSelect.tscn", "even a manually emitted locked-card signal cannot launch it")

	_check(CampaignProgress.record_victory(Campaign.LEVELS[0], 1800, 2) == OK, "first clear writes the save successfully")
	_check(CampaignProgress.unlocked_count() == 2, "first clear unlocks exactly the second level")
	_check(CampaignProgress.record_victory(Campaign.LEVELS[0], 1200, 1) == OK, "a lower replay result can be recorded safely")
	_check(CampaignProgress.get_best_score(Campaign.LEVELS[0]) == 1800 and CampaignProgress.get_stars(Campaign.LEVELS[0]) == 2, "a worse replay never lowers score or stars")
	CampaignProgress.record_victory(Campaign.LEVELS[0], 2600, 1)
	CampaignProgress.record_victory(Campaign.LEVELS[0], 1500, 3)
	_check(CampaignProgress.get_best_score(Campaign.LEVELS[0]) == 2600 and CampaignProgress.get_stars(Campaign.LEVELS[0]) == 3, "score and star records improve independently")
	_check(CampaignProgress.record_victory(Campaign.LEVELS[1], 3200, 1) == OK, "the newly unlocked level can save a clear")
	_check(CampaignProgress.unlocked_count() == 3 and CampaignProgress.total_stars() == 4, "earned stars and unlocks accumulate")
	_check(not FileAccess.file_exists(CampaignProgress.save_path + ".tmp"), "a successful atomic save leaves no temporary file")
	tree.reload_current_scene()
	await _frames()
	cards = tree.current_scene.get_node("%Cards")
	_check(not cards.get_child(2).disabled and cards.get_child(3).disabled, "reopened selection shows the updated unlock boundary")
	_check(cards.get_child(0).get_node("%BestScore").text == "Best 2600", "the card displays the saved score")
	_check(tree.current_scene.get_node("%TotalStars").text == "4 / 75", "the header displays earned stars")
	cards.get_child(1).pressed.emit()
	await _frames()
	var game := tree.current_scene
	_check(GameState.current_level_path == Campaign.LEVELS[1] and game.turns.get_birds_left(1) == 4, "selecting an unlocked card loads its own level and bird budget")
	var saved := FileAccess.get_file_as_string(CampaignProgress.save_path)
	game._finish_round(false)
	await _frames()
	_check(FileAccess.get_file_as_string(CampaignProgress.save_path) == saved, "losing leaves the persisted records unchanged")
	_check(not game.get_node("GameOverScreen").get_node("%NextBtn").visible, "defeat never exposes Next level")
	game.get_node("GameOverScreen").get_node("%MenuBtn").pressed.emit()
	await _frames()
	_check(tree.current_scene.scene_file_path == "res://scenes/ui/LevelSelect.tscn" and not tree.paused, "results return to selection without leaving physics paused")
	_check(GameState.players.is_empty() and CampaignProgress.total_stars() == 4, "leaving a round resets runtime state and preserves progress")
	tree.current_scene.get_node("%BackBtn").pressed.emit()
	await _frames()
	_check(tree.current_scene.scene_file_path == "res://scenes/ui/MainMenu.tscn", "Back returns to the main menu")


func _read_checks() -> void:
	_check(CampaignProgress.load_progress() == OK, "a second Godot process reads the first process's save")
	_check(CampaignProgress.unlocked_count() == 3 and CampaignProgress.total_stars() == 4, "unlocks and stars survive a process restart")
	_check(CampaignProgress.get_stars(Campaign.LEVELS[0]) == 3 and CampaignProgress.get_best_score(Campaign.LEVELS[0]) == 2600, "independent records survive a process restart")
	_check(CampaignProgress.get_best_score(Campaign.LEVELS[1]) == 3200, "each level keeps its own score")
	GameState.begin_single_player(Campaign.LEVELS[0])
	GameState.reset()
	_check(CampaignProgress.total_stars() == 4, "a new round does not reset saved campaign state")
	var config := ConfigFile.new()
	config.set_value("levels", Campaign.LEVELS[0], {"score": -10, "stars": 3})
	config.set_value("levels", Campaign.LEVELS[1], {"score": 5000, "stars": "three"})
	config.set_value("levels", Campaign.LEVELS[2], {"score": 5000, "stars": 6})
	config.set_value("levels", Campaign.LEVELS[3], "invalid entry")
	config.set_value("levels", "unknown level", {"score": 10000, "stars": 3})
	config.save(CampaignProgress.save_path)
	_check(CampaignProgress.load_progress() == OK and CampaignProgress.total_stars() == 0, "malformed fields and unknown levels are ignored")
	_check(CampaignProgress.unlocked_count() == 1, "invalid saved records cannot unlock later levels")
	_check(CampaignProgress.record_victory(Campaign.LEVELS[0], 2000, 2) == OK, "play can create a valid save after malformed data")


func _fits(control: Control) -> bool:
	return Rect2(Vector2.ZERO, tree.root.get_visible_rect().size).encloses(control.get_global_rect())


func _frames() -> void:
	for _frame in range(16):
		await tree.process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	print("CHECK [progress] " + label)
	if not condition:
		failures.append(label)
		push_error("FAIL [progress] " + label)
