@tool
extends Control
## Six independent poses using the same drawing as the playable flock.
const Art = preload("res://scenes/game/slingshot/FlockArt.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const POSITIONS := [
	Vector2(295,285), Vector2(488,210), Vector2(141,160),
	Vector2(105,355), Vector2(332,89), Vector2(470,394),
]
const RADII := [109.0, 77.0, 62.0, 66.0, 49.0, 60.0]
const ANGLES := [-0.09,0.16,-0.21,0.07,-0.1,0.21]
const ORDER := [Draft.ARC, Draft.COMET, Draft.TITAN, Draft.TRIO, Draft.GALE, Draft.NOVA]
var _time := 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not is_visible_in_tree(): return
	_time += delta
	queue_redraw()


func _draw() -> void:
	var unit := minf(size.x / 624.0, size.y / 520.0)
	if unit <= 0: return
	var center := size * 0.5
	draw_set_transform(center + Vector2(0,215) * unit,0,Vector2(1,0.095)*unit)
	draw_circle(Vector2.ZERO, 204, Color("284934",0.17),true,-1,true)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	draw_circle(center, 218*unit, Color("fff5ba",0.52),true,-1,true)
	draw_arc(center, 224*unit, -0.92, 3.98, 100, Color("fffdf1",0.87),6*unit,true)
	for i in range(23):
		var angle := i * TAU / 23.0 + sin(_time*0.44)*0.05
		var direction := Vector2.from_angle(angle)
		draw_line(center + direction*168*unit, center + direction*210*unit, Color(1,1,1,0.32), 6*unit,true)
	for mark in [Vector2(205,47),Vector2(558,320),Vector2(71,239),Vector2(231,423)]:
		var arm: float = (9.0 + 3.0 * sin(_time*2 + mark.x)) * unit
		var points := PackedVector2Array()
		for i in range(8):
			points.append(mark * unit + Vector2.from_angle(i * PI / 4.0) * arm * (0.32 if i%2 else 1.45))
		draw_colored_polygon(points,Color("fffdf0"))
	for kind in ORDER:
		var phase: float = _time * (1.5 + kind * 0.12) + 1.67 * kind
		var at: Vector2 = (POSITIONS[kind] + Vector2(0, 7.5 * sin(phase))) * unit
		var radius: float = RADII[kind] * unit
		var tilt: float = ANGLES[kind] + sin(phase * 0.8) * 0.04
		var blink := fmod(_time + 0.71 * kind, 4.2) > 4.07
		draw_circle(at + Vector2(2,7) * unit, radius*1.09, Color("1b3042",0.19),true,-1,true)
		draw_circle(at, radius*1.08, Art.WHITE,true,-1,true)
		Art.paint(self,at,radius,kind,kind == Draft.NOVA,blink,sin(phase*2)*3.4, false,tilt)
