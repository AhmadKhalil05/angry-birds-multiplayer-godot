extends Node2D

@onready var anchor: Marker2D = $Anchor

var current_bird: RigidBody2D = null
var is_dragging := false
var max_drag_distance := 120.0
var launch_power := 8.0

func set_bird(bird: RigidBody2D) -> void:
	current_bird = bird
	current_bird.global_position = anchor.global_position

func _input(event: InputEvent) -> void:
	if current_bird == null or current_bird.launched:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			# البدء بالسحب إذا ضغط اللاعب قريباً من الطائر
			if get_global_mouse_position().distance_to(anchor.global_position) < 80.0:
				is_dragging = true
		elif is_dragging:
			# إطلاق الطائر عند إفلات زر الماوس
			is_dragging = false
			var pull_vector = anchor.global_position - current_bird.global_position
			current_bird.launch(pull_vector * launch_power)
			current_bird = null

	elif event is InputEventMouseMotion and is_dragging:
		var drag_vector = get_global_mouse_position() - anchor.global_position
		if drag_vector.length() > max_drag_distance:
			drag_vector = drag_vector.normalized() * max_drag_distance
		current_bird.global_position = anchor.global_position + drag_vector
