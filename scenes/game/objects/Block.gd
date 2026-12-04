extends "res://scenes/game/objects/DestructibleBody.gd"

enum MaterialType { WOOD, GLASS, STONE }
@export var material_type: MaterialType = MaterialType.WOOD
@export var dimensions := Vector2(28, 110)
var _texture: Texture2D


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
	_texture = load(path)
	var shape := RectangleShape2D.new()
	shape.size = dimensions
	$CollisionShape2D.shape = shape
	super._ready()


func _draw() -> void:
	if _texture == null:
		return
	draw_texture_rect(_texture, Rect2(-dimensions * 0.5, dimensions), false)
	if health < maximum_health * 0.65:
		var length := minf(dimensions.x, dimensions.y) * 0.3
		draw_polyline(PackedVector2Array([Vector2(-length, -length), Vector2(1, -2), Vector2(-2, length)]), Color(0.2, 0.22, 0.16, 0.6), 2.0, true)
