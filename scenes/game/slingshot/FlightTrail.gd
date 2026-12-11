extends Node2D
## Cosmetic samples of an authoritative bird path; never participates in collisions.

var bird: Node2D
var tint := Color("fff7d8")
var _samples: Array[Vector2] = []
var _ages: Array[float] = []
var _interval := 0.0


func _process(delta: float) -> void:
	for index in range(_ages.size()):
		_ages[index] += delta
	while not _ages.is_empty() and _ages[0] > 0.8:
		_ages.pop_front()
		_samples.pop_front()
	_interval += delta
	var moving: bool = is_instance_valid(bird) and (bird.launched or bird.network_moving)
	if moving and _interval >= 0.035:
		_interval = 0.0
		if _samples.is_empty() or _samples[-1].distance_to(bird.global_position) > 5.0:
			_samples.append(bird.global_position)
			_ages.append(0.0)
	queue_redraw()
	if not moving and _samples.is_empty():
		queue_free()


func _draw() -> void:
	for index in range(_samples.size()):
		var opacity := 1.0 - _ages[index] / 0.8
		draw_circle(_samples[index], 2.0 + 3.0 * opacity, Color(tint, opacity * 0.7))
