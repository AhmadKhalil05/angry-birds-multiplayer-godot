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
	[Vector2(-87, 57), Vector2(-73, 58), Vector2(-96, 42), Vector2(-94, 26), Vector2(-80, 65)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-87, 57), Vector2(-94, 32), Vector2(-94, 44)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-87, 57), Vector2(-96, 42), Vector2(-94, 26)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-96, 42), Vector2(-94, 26), Vector2(-80, 65)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-96, 42), Vector2(-94, 26), Vector2(-80, 65), Vector2(-90, 34)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-94, 44), Vector2(-75, 71)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-84, 25), Vector2(-75, 71), Vector2(-96, 42), Vector2(-94, 26)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-80, 35), Vector2(-90, 30), Vector2(-79, 58), Vector2(-96, 42)],
	[Vector2(-90, 30), Vector2(-90, 44), Vector2(-93, 24), Vector2(-78, 68), Vector2(-79, 58), Vector2(-96, 42), Vector2(-94, 26)],
]
