extends Node

const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const DEFAULT_PATH := "user://campaign.cfg"
var save_path := DEFAULT_PATH
var last_save_error: Error = OK
var _results: Dictionary = {}


func _ready() -> void:
	load_progress()


func load_progress() -> Error:
	_results.clear()
	last_save_error = OK
	var config := ConfigFile.new()
	var error := config.load(save_path)
	if error != OK:
		return error
	for path in Campaign.LEVELS:
		var entry = config.get_value("levels", path, {})
		if not entry is Dictionary:
			continue
		var stars = entry.get("stars", 0)
		var score = entry.get("score", 0)
		if not stars is int or not score is int or stars < 1 or stars > 3 or score < 0:
			continue
		_results[path] = {"stars": stars, "score": score}
	return OK


func unlocked_count() -> int:
	var count := 1
	for path in Campaign.LEVELS:
		if get_stars(path) == 0:
			break
		count += 1
	return mini(count, Campaign.LEVELS.size())


func is_unlocked(index: int) -> bool:
	return index >= 0 and index < unlocked_count()


func get_stars(path: String) -> int:
	return int(_results.get(path, {}).get("stars", 0))


func get_best_score(path: String) -> int:
	return int(_results.get(path, {}).get("score", 0))


func total_stars() -> int:
	var total := 0
	for path in Campaign.LEVELS:
		total += get_stars(path)
	return total


func record_victory(path: String, score: int, stars: int) -> Error:
	if not is_unlocked(Campaign.LEVELS.find(path)) or score < 0 or stars < 1 or stars > 3:
		return ERR_INVALID_PARAMETER
	_results[path] = {"stars": maxi(stars, get_stars(path)), "score": maxi(score, get_best_score(path))}
	var config := ConfigFile.new()
	for level_path in _results:
		config.set_value("levels", level_path, _results[level_path])
	# Replace the previous save only after the complete new file is written.
	var temporary_path := save_path + ".tmp"
	last_save_error = config.save(temporary_path)
	if last_save_error == OK:
		last_save_error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary_path), ProjectSettings.globalize_path(save_path))
	return last_save_error
