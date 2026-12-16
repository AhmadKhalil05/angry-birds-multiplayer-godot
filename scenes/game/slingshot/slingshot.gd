extends Node2D

const Draft = preload("res://scenes/game/network/DuelDraft.gd")

signal launch_requested(velocity: Vector2)
signal aim_changed(pull: Vector2)

@export var max_drag_distance := 105.0
@export var launch_power := 10.0
@onready var anchor: Marker2D = $Anchor
var current_bird: RigidBody2D
var is_dragging := false
var enabled := true
var _pull := Vector2.ZERO
var _keyboard_aiming := false
var _touch_index := -1
var _angle := 27.0
var _power := 0.85


func _ready() -> void:
	get_window().focus_exited.connect(cancel_drag)


func set_bird(bird: RigidBody2D) -> void:
	current_bird = bird
	_pull = Vector2.ZERO
	_keyboard_aiming = false
	bird.global_position = anchor.global_position
	queue_redraw()
	aim_changed.emit(Vector2.ZERO)


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		cancel_drag()


func cancel_drag() -> void:
	is_dragging = false
	_keyboard_aiming = false
	_touch_index = -1
	_pull = Vector2.ZERO
	if is_instance_valid(current_bird):
		current_bird.global_position = anchor.global_position
	queue_redraw()
	aim_changed.emit(Vector2.ZERO)


func aim_at(pull: Vector2) -> void:
	if not enabled or not is_instance_valid(current_bird):
		return
	_pull = pull.limit_length(max_drag_distance)
	current_bird.global_position = anchor.global_position + _pull
	current_bird.rotation = 0.0
	aim_changed.emit(_pull)
	queue_redraw()


func get_launch_velocity() -> Vector2:
	return -_pull * launch_power


func release() -> bool:
	is_dragging = false
	_touch_index = -1
	if not enabled or not is_instance_valid(current_bird) or _pull.length() < 8.0:
		cancel_drag()
		return false
	launch_requested.emit(get_launch_velocity())
	_pull = Vector2.ZERO
	_keyboard_aiming = false
	queue_redraw()
	aim_changed.emit(Vector2.ZERO)
	return current_bird == null


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or not is_instance_valid(current_bird):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var local_point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if event.pressed and local_point.distance_to(to_local(current_bird.global_position)) < 52.0:
			is_dragging = true
			AudioManager.play_sound("stretch")
			get_viewport().set_input_as_handled()
		elif not event.pressed and is_dragging:
			release()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and is_dragging:
		var local_point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		aim_at(local_point - anchor.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var local_point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if event.pressed and _touch_index == -1 and local_point.distance_to(to_local(current_bird.global_position)) < 52.0:
			_touch_index = event.index
			is_dragging = true
			AudioManager.play_sound("stretch")
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == _touch_index:
			release()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		aim_at(get_global_transform_with_canvas().affine_inverse() * event.position - anchor.position)
		get_viewport().set_input_as_handled()
	elif not event.is_echo() and (event.is_action_pressed("p1_launch") or (_guest_controls() and event.is_action_pressed("p2_launch"))):
		if _pull.is_zero_approx():
			_aim_keyboard()
		release()
		get_viewport().set_input_as_handled()


func _guest_controls() -> bool:
	return GameState.is_online and not GameState.is_host


func _physics_process(delta: float) -> void:
	if not enabled or not is_instance_valid(current_bird) or is_dragging:
		return
	var horizontal := Input.get_axis("p1_aim_left", "p1_aim_right")
	var vertical := Input.get_axis("p1_aim_down", "p1_aim_up")
	if _guest_controls():
		if horizontal == 0.0:
			horizontal = Input.get_axis("p2_aim_left", "p2_aim_right")
		if vertical == 0.0:
			vertical = Input.get_axis("p2_aim_down", "p2_aim_up")
	if horizontal != 0.0 or vertical != 0.0:
		_angle = clampf(_angle - horizontal * delta * 35.0, 5.0, 75.0)
		_power = clampf(_power + vertical * delta * 0.45, 0.25, 1.0)
		_aim_keyboard()


func _aim_keyboard() -> void:
	_keyboard_aiming = true
	aim_at(-Vector2.from_angle(-deg_to_rad(_angle)) * max_drag_distance * _power)


func _draw() -> void:
	# The fork and elastic share the same coordinates as the physics anchor.
	var base := Vector2(5, 96)
	for tip in [Vector2(-22, -10), Vector2(24, -17)]:
		draw_line(base, tip, Color("4a3024"), 20.0, true)
		draw_line(base, tip, Color("a76736"), 13.0, true)
		draw_line(base + Vector2(-2, 0), tip + Vector2(-2, 1), Color("cf8d49"), 4.0, true)
	draw_line(Vector2(-22, -10), _pull, Color("3f2924"), 8.0, true)
	draw_line(Vector2(24, -17), _pull, Color("6b4130"), 6.0, true)
	if not enabled or not is_instance_valid(current_bird):
		return
	if is_dragging or _keyboard_aiming:
		var gravity := float(ProjectSettings.get_setting("physics/2d/default_gravity", 900.0))
		for index in range(1, 27):
			var time := index * 0.065
			var point := _pull + get_launch_velocity() * time + Vector2(0, 0.5 * gravity * time * time)
			var after := time - Draft.TRIGGER_TIME
			if after > 0 and current_bird.get("power_id") == Draft.COMET:
				point.x += after * get_launch_velocity().x * (Draft.BOOST - 1.0)
			if after > 0 and current_bird.get("power_id") == Draft.TRIO:
				var velocity := get_launch_velocity() + Vector2.DOWN * gravity * Draft.TRIGGER_TIME
				for side in [-1,1]:
					var branch: Vector2 = point - velocity.normalized().orthogonal() * side * 24.0
					branch += (velocity.rotated(side * Draft.SPREAD) - velocity) * after
					if global_position.y + branch.y < 610:
						draw_circle(branch, 2.8, Color("4caac9", 1.0 - index / 30.0))
			if global_position.y + point.y > 610.0:
				break
			draw_circle(point + Vector2(0, 2), 3.5, Color(0.2, 0.24, 0.1, 0.25))
			draw_circle(point, maxf(1.5, 4.3 - index * 0.1), Color(1, 0.99, 0.87, 1.0 - index / 32.0))
