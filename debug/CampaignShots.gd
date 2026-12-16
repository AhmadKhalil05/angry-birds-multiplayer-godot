extends RefCounted
## Calibration pulls used only by the acceptance and screenshot runners.

const DUEL := [
	[Vector2(-90, 34)],
	[Vector2(-84, 24), Vector2(-96, 42)],
	[Vector2(-90, 40), Vector2(-96, 42), Vector2(-90, 34), Vector2(-94, 26), Vector2(-96, 42)],
	[Vector2(-84, 24), Vector2(-90, 34), Vector2(-94, 34), Vector2(-96, 36), Vector2(-96, 42)],
	[Vector2(-96, 42), Vector2(-90, 34), Vector2(-94, 26), Vector2(-96, 42), Vector2(-90, 40)],
	[Vector2(-90, 24), Vector2(-92, 45), Vector2(-87, 57), Vector2(-78, 69)],
	[Vector2(-90, 39), Vector2(-94, 36), Vector2(-80, 65), Vector2(-86, 60)],
	[Vector2(-92, 30), Vector2(-94, 40), Vector2(-81, 62), Vector2(-88, 56)],
]

const PULLS := [
	DUEL[0], DUEL[1], DUEL[2], DUEL[3], DUEL[4],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-87, 57), Vector2(-96, 42)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-87, 57), Vector2(-96, 42), Vector2(-94, 26)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-87, 57), Vector2(-73, 58), Vector2(-87, 57)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-96, 42), Vector2(-94, 26)],
	[Vector2(-96, 41), Vector2(-96, 42), Vector2(-94, 26), Vector2(-80, 65)],
	[Vector2(-89, 19), Vector2(-91, 37), Vector2(-81, 65), Vector2(-96, 42), Vector2(-94, 26), Vector2(-80, 65)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-78, 68), Vector2(-96, 42), Vector2(-94, 26)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-81, 65), Vector2(-96, 42), Vector2(-94, 26)],
	[Vector2(-88, 45), Vector2(-78, 68), Vector2(-88, 45), Vector2(-89, 19), Vector2(-96, 42)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-87, 57), Vector2(-72, 75), Vector2(-96, 42)],
	[Vector2(-90, 30), Vector2(-96, 42), Vector2(-94, 26), Vector2(-80, 65), Vector2(-90, 34)],
	[Vector2(-87, 57), Vector2(-73, 58), Vector2(-96, 42), Vector2(-94, 26), Vector2(-81, 27)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-87, 57), Vector2(-94, 32), Vector2(-94, 44)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-87, 57), Vector2(-96, 42), Vector2(-94, 26)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-96, 42), Vector2(-94, 26), Vector2(-80, 65)],
	[Vector2(-90, 30), Vector2(-93, 38), Vector2(-92, 45), Vector2(-76, 68), Vector2(-89, 54), Vector2(-84, 25)],
	[Vector2(-73, 58), Vector2(-80, 65), Vector2(-90, 44), Vector2(-94, 44), Vector2(-76, 68)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-75, 71), Vector2(-96, 42), Vector2(-94, 26)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-80, 35), Vector2(-90, 30), Vector2(-79, 58), Vector2(-96, 42)],
	[Vector2(-90, 24), Vector2(-94, 44), Vector2(-73, 58), Vector2(-80, 65), Vector2(-90, 34), Vector2(-84, 25), Vector2(-90, 44)],
]


# Small contact differences between ARM and x64 can leave a survivor behind
# a beam. A retry is a fresh game via Replay, with the same budget and health.
const ATTEMPTS := 10
const ANGLES := [
	Vector2(-90,30), Vector2(-90,44), Vector2(-84,25), Vector2(-87,57),
	Vector2(-94,32), Vector2(-94,44), Vector2(-96,42), Vector2(-81,27),
	Vector2(-80,65), Vector2(-88,45), Vector2(-73,58), Vector2(-94,26),
	Vector2(-92,45), Vector2(-78,68), Vector2(-85,33), Vector2(-96,41),
]


static func attempt(index: int, number: int) -> Array:
	if number == 0: return PULLS[index]
	var recipe: Array = PULLS[index].duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = index * 639 + number
	for i in range(recipe.size()):
		if number == 1:
			recipe[i] = ANGLES[i]
		elif i >= (2 if number % 2 == 0 else 0):
			recipe[i] = ANGLES[rng.randi_range(0,ANGLES.size()-1)]
	return recipe
