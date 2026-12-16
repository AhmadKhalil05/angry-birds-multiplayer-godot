extends StaticBody2D
## Local origin is the centre of the playable ledge, at its top edge.
@export var span := 160.0
@export_enum("Sandstone", "Glacier", "Basalt") var surface := 0
const STONE := [Color("bb613e"), Color("46769b"), Color("4a3d6b")]
const CAP := [Color("ffce73"), Color("dbf9ff"), Color("8aded5")]


func _ready() -> void:
	collision_layer = 1
	collision_mask = 6
	var shape := RectangleShape2D.new()
	shape.size = Vector2(span, 624.0 - position.y)
	var collision := CollisionShape2D.new()
	collision.position.y = shape.size.y * 0.5
	collision.shape = shape
	add_child(collision)


func _draw() -> void:
	var height := 624.0 - position.y
	var x := span * 0.5
	var base: Color = STONE[surface]
	var rim: Color = CAP[surface]
	draw_rect(Rect2(-x,0,span,height),base)
	for i in range(ceili(span / 46)):
		var a := -x + 46.0*i
		var b := minf(a+46, x)
		var ledge := (a+b)*0.5
		draw_colored_polygon([Vector2(a,0),Vector2(b,0),Vector2(ledge,height*0.82),Vector2(a,height)],base.lightened(0.09 if i%2 else 0.16))
		draw_colored_polygon([Vector2(b,13),Vector2(ledge,height*0.82),Vector2(b,height)],base.darkened(0.16))
		if surface == 1:
			draw_colored_polygon([Vector2(a,9),Vector2(ledge,28+16*(i%3)),Vector2(b,9)],rim)
	if surface == 0:
		for h in range(33,int(height),37):
			draw_polyline([Vector2(-x,h-7),Vector2(0,h),Vector2(x,h-5)],base.darkened(0.18),6,true)
	draw_rect(Rect2(-x,0,span,height),base.darkened(0.32),false,3)
	draw_rect(Rect2(-x-2,1,span+4,13),rim.darkened(0.29))
	draw_rect(Rect2(-x-2,0,span+4,8),rim)
	draw_line(Vector2(-x,1), Vector2(x,1),rim.lightened(0.48),3)
