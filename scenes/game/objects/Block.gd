extends "res://scenes/game/objects/DestructibleBody.gd"

enum MaterialType { WOOD, GLASS, STONE }
@export var material_type: MaterialType = MaterialType.WOOD
@export var dimensions := Vector2(28, 110)
var _texture: Texture2D
var concealed := false


func _ready() -> void:
	var vertical := dimensions.y > dimensions.x
	var path := "res://assets/tiles/wood/elementWood019.png" if vertical else "res://assets/tiles/wood/elementWood012.png"
	match material_type:
		MaterialType.WOOD:
			health = 100.0
			mass = maxf(0.6, dimensions.x * dimensions.y / 4200.0)
		MaterialType.GLASS:
			health = 45.0
			mass = maxf(0.5, dimensions.x * dimensions.y / 5500.0)
			impact_threshold = 55.0
			damage_scale = 0.85
			hit_sound = "glass"
			fragment_color = Color("b9e8ec")
			path = "res://assets/tiles/glass/elementGlass021.png" if vertical else "res://assets/tiles/glass/elementGlass014.png"
		MaterialType.STONE:
			health = 210.0
			mass = maxf(1.8, dimensions.x * dimensions.y / 1700.0)
			impact_threshold = 100.0
			damage_scale = 0.32
			hit_sound = "stone"
			fragment_color = Color("9faeb0")
			path = "res://assets/tiles/stone/elementStone020.png" if vertical else "res://assets/tiles/stone/elementStone013.png"
	# Keep health, mass and impact rules identical to the authored level.
	concealed = GameState.is_online
	if concealed:
		hit_sound = "hit"
		fragment_color = Color("75a4ad")
	else:
		_texture = load(path)
	var shape := RectangleShape2D.new()
	shape.size = dimensions
	$CollisionShape2D.shape = shape
	super._ready()


func _draw() -> void:
	if concealed:
		_draw_casing()
	elif _texture != null:
		draw_texture_rect(_texture, Rect2(-dimensions * 0.5, dimensions), false)
	if is_cracked():
		var length := minf(dimensions.x, dimensions.y) * 0.3
		draw_polyline(PackedVector2Array([Vector2(-length, -length), Vector2(1, -2), Vector2(-2, length)]), Color(0.2, 0.22, 0.16, 0.6), 2.0, true)


func is_cracked() -> bool:
	return health < maximum_health * 0.65


func _draw_casing() -> void:
	# A common enamel face for all three materials. Dimensions are still real.
	var vertical := dimensions.y > dimensions.x
	var length := maxf(dimensions.x, dimensions.y)
	var width := minf(dimensions.x, dimensions.y)
	var edge := Vector2(length, width) * 0.5
	var ink := Color("192d42")
	draw_set_transform(Vector2.ZERO, PI * 0.5 if vertical else 0.0, Vector2.ONE)
	var face := Rect2(-edge, edge * 2.0)
	draw_rect(face, ink)
	draw_rect(face.grow(-1.6), Color("35576b"))
	draw_rect(Rect2(-edge + Vector2(2,2), Vector2(length-4,width-6)), Color("6896a5"))
	draw_line(Vector2(3-edge.x,3-edge.y),Vector2(edge.x-3,3-edge.y),Color("bce5e3"),2,true)
	var inset := minf(8.0, length * 0.2)
	for side in [-1,1]:
		var center := Vector2(side * (edge.x - inset),0)
		draw_circle(center, minf(4,width*0.19),ink,true,-1,true)
		draw_circle(center-Vector2(0.25,0.5),minf(2.5,width*0.12),Color("ffcb73"),true,-1,true)
	if length >= 60:
		var r := minf(width * 0.24, 6)
		draw_colored_polygon([Vector2(0,-r),Vector2(r,0),Vector2(0,r),Vector2(-r,0)],Color("35576b"))
		draw_line(Vector2(-r,0),Vector2(0,-r),Color("d4efde"),1.2,true)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
