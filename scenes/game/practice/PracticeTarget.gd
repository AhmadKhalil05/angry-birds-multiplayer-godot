extends StaticBody2D
## Temporary range target. Replace the range with the level owner's scenes later.

signal hit(position: Vector2, points: int)

var alive := true
const POINTS := 1000


func _ready() -> void:
	add_to_group("level_target")
	collision_layer = 4
	collision_mask = 2
	var shape := CircleShape2D.new()
	shape.radius = 27.0
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)


func receive_hit(speed: float, player_id: int) -> void:
	if not alive or speed < 95.0:
		return
	alive = false
	# Finish the hit animation even if the final hit opens the results overlay.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	AudioManager.play_sound("hit")
	hit.emit(global_position, POINTS)
	EventBus.structure_destroyed.emit("target", POINTS, player_id)
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector2(1.25, 1.25), 0.18)
	tween.tween_property(self, "modulate:a", 0.0, 0.18)
	tween.chain().tween_callback(queue_free)


func _draw() -> void:
	draw_line(Vector2(0, 14), Vector2(0, 624 - position.y), Color("704c2c"), 10.0)
	draw_circle(Vector2(2, 3), 29.0, Color(0.24, 0.23, 0.12, 0.2))
	draw_circle(Vector2.ZERO, 28.0, Color("725032"))
	draw_circle(Vector2.ZERO, 25.0, Color("f1d5a0"))
	draw_circle(Vector2.ZERO, 18.0, Color("d34a36"))
	draw_circle(Vector2.ZERO, 10.0, Color("fff6db"))
	draw_circle(Vector2.ZERO, 4.0, Color("bd3b2a"))
