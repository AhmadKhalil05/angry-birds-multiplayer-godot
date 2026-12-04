extends RefCounted

const LEVELS := [
	"res://scenes/game/levels/Level01.tscn",
	"res://scenes/game/levels/Level02.tscn",
	"res://scenes/game/levels/Level03.tscn",
	"res://scenes/game/levels/Level04.tscn",
	"res://scenes/game/levels/Level05.tscn",
]


static func next_level(path: String) -> String:
	var index := LEVELS.find(path)
	return LEVELS[index + 1] if index >= 0 and index + 1 < LEVELS.size() else ""
