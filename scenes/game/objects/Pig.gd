extends "res://scenes/game/objects/DestructibleBody.gd"

@export var armored := false
var _texture: Texture2D
var radius := 22.0


func _ready() -> void:
	kind = "pig"
	points = 1000
	health = 105.0 if armored else 65.0
	mass = 0.75
	impact_threshold = 55.0
	damage_scale = 1.3
	fragment_color = Color("a5cb43")
	hit_sound = "pig"
	_texture = load("res://assets/characters/pigs/helmet.tres" if armored else "res://assets/characters/pigs/small.tres")
	var shape := CircleShape2D.new()
	shape.radius = radius
	$CollisionShape2D.shape = shape
	add_to_group("level_target")
	super._ready()


func _draw() -> void:
	if _texture != null:
		draw_texture_rect(_texture, Rect2(Vector2(-27, -27), Vector2(54, 54)), false, Color.WHITE if health > maximum_health * 0.5 else Color("e0bca0"))
