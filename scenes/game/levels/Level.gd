extends Node2D

@export var title := "Outpost"
@export var birds := 3
var duel_player_id := 0
var _random := RandomNumberGenerator.new()
var _effects: Node2D


func _ready() -> void:
	_random.seed = 2043
	_effects = Node2D.new()
	_effects.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_effects)
	for body in get_children():
		if body.has_signal("destroyed"):
			body.destroyed.connect(_on_destroyed)
			# Keep tall formations at rest until their own first launch.
			if body is RigidBody2D and body.sleeping:
				body.gravity_scale = 0.0
	EventBus.bird_launched.connect(func(player_id: int, _velocity: Vector2):
		if duel_player_id == 0 or duel_player_id == player_id:
			arm()
			for body in get_children():
				if body is RigidBody2D and body.gravity_scale == 0.0:
					body.gravity_scale = 1.0
					body.sleeping = true
	)


func arm() -> void:
	for body in get_children():
		if body.is_in_group("level_body"):
			body.damage_enabled = true


func get_remaining_targets() -> int:
	var count := 0
	for body in get_children():
		if body.is_in_group("level_target") and body.alive:
			count += 1
	return count


func is_settled() -> bool:
	for body in get_children():
		if body is RigidBody2D and body.alive:
			if body.linear_velocity.length() > 22 or absf(body.angular_velocity) > 0.25:
				return false
	return true


func _on_destroyed(_kind: String, points: int, _player_id: int, at: Vector2, color: Color) -> void:
	for index in range(7):
		var piece := Polygon2D.new()
		piece.polygon = PackedVector2Array([Vector2(-4, -5), Vector2(7, -3), Vector2(2, 6)])
		piece.color = color.lightened(_random.randf_range(-0.15, 0.15))
		piece.position = at
		_effects.add_child(piece)
		var duration := _random.randf_range(0.3, 0.55)
		var tween := piece.create_tween().set_parallel()
		tween.tween_property(piece, "position", at + Vector2(_random.randf_range(-45, 45), _random.randf_range(-38, 30)), duration)
		tween.tween_property(piece, "rotation", _random.randf_range(-3, 3), duration)
		tween.tween_property(piece, "modulate:a", 0.0, duration)
		tween.chain().tween_callback(piece.queue_free)
	var label := Label.new()
	label.position = at - Vector2(32, 45)
	label.text = "+%d" % points
	label.add_theme_font_override("font", preload("res://assets/fonts/Kenney Future.ttf"))
	label.add_theme_font_size_override("font_size", 25)
	label.add_theme_color_override("font_color", Color("fff6d9"))
	label.add_theme_color_override("font_outline_color", Color("4f532b"))
	label.add_theme_constant_override("outline_size", 4)
	_effects.add_child(label)
	var fade := label.create_tween().set_parallel()
	fade.tween_property(label, "position:y", label.position.y - 40, 0.7)
	fade.tween_property(label, "modulate:a", 0.0, 0.7)
	fade.chain().tween_callback(label.queue_free)
