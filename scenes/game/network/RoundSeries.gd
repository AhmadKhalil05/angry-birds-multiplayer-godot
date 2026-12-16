extends RefCounted
## Round wins decide the cup. Total points break ties.

const TITLES := ["Outpost", "Twin towers", "Citadel", "The bridge", "Stronghold", "Sun steps", "Frost ravine", "Sky keep"]
# Godot 4.3 requires a literal for a cross-script constant array.
const LEVELS := [
	"res://scenes/game/levels/Level01.tscn",
	"res://scenes/game/levels/Level02.tscn",
	"res://scenes/game/levels/Level03.tscn",
	"res://scenes/game/levels/Level04.tscn",
	"res://scenes/game/levels/Level05.tscn",
	"res://scenes/game/levels/Level06.tscn",
	"res://scenes/game/levels/Level07.tscn",
	"res://scenes/game/levels/Level08.tscn",
]
const ROUNDS := 8


static func create(id: String, players: Array) -> Dictionary:
	return {"id": id, "player_ids": players.duplicate(), "round_index": 1, "history": []}


static func valid(value: Variant, ids: Array, path: String, completed: bool) -> bool:
	if not value is Dictionary or not value.has_all(["id", "player_ids", "round_index", "history"]): return false
	if not value.id is String or value.id.is_empty() or value.id.length() > 80: return false
	if value.player_ids != ids or not value.round_index is int or value.round_index < 1 or value.round_index > ROUNDS: return false
	if LEVELS[value.round_index - 1] != path or not value.history is Array: return false
	if value.history.size() != value.round_index - (0 if completed else 1): return false
	var seen := {}
	for index in range(value.history.size()):
		var entry = value.history[index]
		if not entry is Dictionary or not entry.has_all(["match_id", "scores", "seconds"]): return false
		if not entry.match_id is String or entry.match_id.is_empty() or entry.match_id.length() > 80 or seen.has(entry.match_id): return false
		seen[entry.match_id] = true
		if not entry.scores is Dictionary or entry.scores.size() != 2: return false
		for id in ids:
			if not entry.scores.get(id) is int or entry.scores[id] < 0 or entry.scores[id] > 1000000: return false
		if not entry.seconds is int or entry.seconds < 0 or entry.seconds > 86400: return false
	return true


static func record(state: Dictionary, match_id: String, scores: Dictionary, seconds: int) -> Dictionary:
	var result := state.duplicate(true)
	if state.is_empty() or state.history.size() != state.round_index - 1: return result
	for entry in state.history:
		if entry.match_id == match_id: return result
	result.history.append({"match_id": match_id, "scores": scores.duplicate(), "seconds": clampi(seconds, 0, 86400)})
	return result


static func standings(state: Dictionary) -> Dictionary:
	var wins := {}
	var totals := {}
	var seconds := 0
	for id in state.get("player_ids", []):
		wins[id] = 0
		totals[id] = 0
	for entry in state.get("history", []):
		seconds += entry.seconds
		var ids: Array = state.player_ids
		for id in ids: totals[id] += entry.scores[id]
		if entry.scores[ids[0]] > entry.scores[ids[1]]: wins[ids[0]] += 1
		elif entry.scores[ids[1]] > entry.scores[ids[0]]: wins[ids[1]] += 1
	var winner := -1
	if state.get("history", []).size() == ROUNDS:
		var ids: Array = state.player_ids
		if wins[ids[0]] != wins[ids[1]]:
			winner = ids[0] if wins[ids[0]] > wins[ids[1]] else ids[1]
		elif totals[ids[0]] != totals[ids[1]]:
			winner = ids[0] if totals[ids[0]] > totals[ids[1]] else ids[1]
	return {"wins": wins, "totals": totals, "seconds": seconds, "winner": winner}


static func clock(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]
