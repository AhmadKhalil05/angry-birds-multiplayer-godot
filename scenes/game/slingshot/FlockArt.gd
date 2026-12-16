@tool
extends RefCounted
## Vector portraits shared between hand, sling and split flights.
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const INK := Color("1b2337")
const WHITE := Color("fffbec")
const CRESTS := [
	[Vector2(-7,-13), Vector2(-11,-26), Vector2(-2,-21), Vector2(4,-31), Vector2(10,-14)],
	[Vector2(-10,-12), Vector2(-18,-23), Vector2(-5,-19), Vector2(-3,-26), Vector2(7,-14)],
	[Vector2(-14,-6), Vector2(-28,-21), Vector2(-6,-16), Vector2(0,-23), Vector2(11,-12)],
	[Vector2(-17,-5), Vector2(-19,-19), Vector2(-7,-16), Vector2(9,-16), Vector2(18,-21), Vector2(17,-6)],
	[Vector2(-8,-14), Vector2(1,-24), Vector2(-5,-24), Vector2(8,-32), Vector2(5,-23), Vector2(12,-23), Vector2(3,-13)],
	[Vector2(-13,-12), Vector2(-13,-20), Vector2(-5,-25), Vector2(7,-26), Vector2(3,-20), Vector2(10,-21), Vector2(5,-13)]
]


static func _shape(c: CanvasItem, points: PackedVector2Array, color: Color, stroke: float = 2.0) -> void:
	c.draw_colored_polygon(points, color)
	points.append(points[0])
	c.draw_polyline(points, INK, stroke, true)


static func paint(c: CanvasItem, center: Vector2, radius: float, kind: int, focus := false, blink := false, flap := 0.0, mirrored := false, tilt := 0.0) -> void:
	var shade: Color = Draft.COLORS[kind]
	var accent := shade.darkened(0.34)
	var scale := Vector2.ONE * (radius / 21.0)
	if mirrored: scale.x *= -1.0
	c.draw_set_transform(center, tilt, scale)
	_shape(c, PackedVector2Array(CRESTS[kind]), Color("ffcc53") if kind in [Draft.NOVA, Draft.ARC] else accent)
	c.draw_circle(Vector2.ZERO, 21.5, INK, true, -1, true)
	c.draw_circle(Vector2.ZERO, 19.2, accent, true, -1, true)
	c.draw_circle(Vector2(1,-2), 17.8, shade, true, -1, true)
	c.draw_circle(Vector2(4,9), 9.3, WHITE.lerp(shade, 0.26), true, -1, true)
	if radius >= 22.0:
		c.draw_arc(Vector2(0, -1), 16.2, 3.35, 4.14, 20, Color(1,1,1,0.35), 1.4, true)
		c.draw_circle(Vector2(-10,-10), 1.7, Color(1,1,1,0.46), true, -1, true)
	if kind == Draft.TITAN:
		_shape(c, [Vector2(-19,-6),Vector2(-14,-16),Vector2(-3,-20),Vector2(11,-17),Vector2(18,-9),Vector2(7,-5)], Color("374664"))
		c.draw_line(Vector2(1,-18),Vector2(3,-7), Color("b5e9f2"),4)
	if kind == Draft.TRIO:
		for i in range(3): c.draw_circle(Vector2(-13+i*4,-10), 1.6, WHITE)
	if kind == Draft.ARC:
		c.draw_arc(Vector2(-1,0),15.5,2.6,4.4,14,Color("fff9ad"),2.6,true)
	_shape(c, [Vector2(-9,1), Vector2(-26, -4+flap), Vector2(-22,4+flap), Vector2(-25,6+flap), Vector2(-13,12), Vector2(-8,8)], accent)
	c.draw_line(Vector2(-19,4+flap), Vector2(-14,6), shade.lightened(0.36), 2, true)
	for x in [0, 12]:
		var eye := Vector2(x, -3)
		if blink:
			c.draw_line(eye-Vector2(5,0),eye+Vector2(5,0), INK, 2.6,true)
		else:
			c.draw_circle(eye, 7.7, INK, true, -1, true)
			c.draw_circle(eye, 6, WHITE, true, -1, true)
			c.draw_circle(eye+Vector2(2,0), 3.1 if focus else 3.6, INK, true, -1, true)
			c.draw_circle(eye+Vector2(2,-1.6), 1.1, Color.WHITE)
		var side := 1 if x > 0 else -1
		c.draw_line(eye+Vector2(6*side,-10 if focus else -7),eye+Vector2(-5*side,-3 if focus else -7),INK,3.4,true)
	_shape(c, [Vector2(1,5), Vector2(9,2), Vector2(20,6), Vector2(8,11)],Color("ffab31"))
	c.draw_line(Vector2(5,6),Vector2(16,6), Color("a34e29"),1.6)
	c.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
