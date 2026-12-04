extends RigidBody2D
## الطائر: يبقى مجمّد على النبيطة لحد ما ينطلق، وبعدها بيعلن إنه وقف.

signal stopped

var launched := false
var _rest_time := 0.0
var _flight_time := 0.0


func _ready() -> void:
	freeze = true  # مجمّد، ما بتأثر عليه الجاذبية قبل الإطلاق


func launch(impulse: Vector2) -> void:
	freeze = false
	launched = true
	apply_central_impulse(impulse)


func _physics_process(delta: float) -> void:
	if not launched:
		return
	_flight_time += delta
	if linear_velocity.length() < 15.0:
		_rest_time += delta
	else:
		_rest_time = 0.0
	# وقف، أو طلع برا الشاشة، أو طوّل كتير
	if _rest_time > 1.5 or _flight_time > 8.0 \
			or global_position.y > 2000.0 or global_position.x > 4000.0:
		_finish()


func _finish() -> void:
	launched = false
	stopped.emit()
