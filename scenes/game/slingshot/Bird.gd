extends RigidBody2D

const Art = preload("res://scenes/game/slingshot/FlockArt.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
var power_id := -1
var portrait_radius := 21.0
var _face_time := 0.0
var aiming := false
signal stopped
signal structure_hit(player_id: int)

@export var player_id := 1
var launched := false
var network_moving := false
var _trail: Node2D
var _finished := false
var _rest_time := 0.0
var _flight_time := 0.0
var _impact_speed := 0.0
var _reported_structure_hit := false


func _ready() -> void:
	freeze = true
	add_to_group("slingshot_birds")
	body_entered.connect(_on_body_entered)
	apply_bird_appearance()


func apply_bird_appearance() -> void:
	if not is_instance_valid($Sprite2D):
		return
	var tex_path := "res://assets/characters/birds/red.tres"
	if not GameState.is_online and Preferences.apply_bird_to_slingshot:
		tex_path = Preferences.get_bird_texture_path()
	var custom_tex := load(tex_path) as Texture2D
	if custom_tex != null:
		$Sprite2D.texture = custom_tex


func equip(kind: int, radius := 21.0) -> void:
	if power_id == kind and portrait_radius == radius: return
	power_id = kind
	portrait_radius = radius
	$Sprite2D.visible = kind < 0
	queue_redraw()


func _process(delta: float) -> void:
	if power_id < 0: return
	_face_time += delta
	queue_redraw()


func _draw() -> void:
	if power_id < 0: return
	var flying := launched or network_moving
	var blink := not flying and fmod(_face_time, 3.2) > 3.07
	Art.paint(self, Vector2.ZERO, portrait_radius, power_id, flying or aiming, blink, sin(_face_time * (22 if flying else 4)) * 3.0)


func launch(velocity: Vector2) -> void:
	if launched or _finished:
		return
	_flight_time = 0.0
	_rest_time = 0.0
	freeze = false
	sleeping = false
	launched = true
	linear_velocity = velocity
	start_trail()


func start_trail() -> void:
	if is_instance_valid(_trail):
		return
	_trail = Node2D.new()
	_trail.set_script(preload("res://scenes/game/slingshot/FlightTrail.gd"))
	_trail.bird = self
	if power_id >= 0: _trail.tint = Draft.COLORS[power_id].lightened(0.2)
	_trail.z_index = -1
	get_parent().add_child(_trail)


func detach_trail() -> void:
	if is_instance_valid(_trail):
		_trail.bird = null
	_trail = null


func _physics_process(delta: float) -> void:
	if not launched:
		return
	_impact_speed = maxf(_impact_speed * 0.85, linear_velocity.length())
	_flight_time += delta
	_rest_time = _rest_time + delta if linear_velocity.length() < 28.0 else 0.0
	if _rest_time > 0.4 or _flight_time > 8.0 or global_position.y > 950.0 or global_position.x > 1550.0 or global_position.x < -250.0:
		_finish()


func _on_body_entered(body: Node) -> void:
	if launched and body.is_in_group("level_body") and not _reported_structure_hit:
		_reported_structure_hit = true
		structure_hit.emit(player_id)
	if launched and not body.is_in_group("level_body") and body.has_method("receive_hit"):
		body.receive_hit(_impact_speed, player_id)


func get_impact_speed() -> float:
	return _impact_speed


func get_damage_owner() -> int:
	return player_id


func _finish() -> void:
	if _finished:
		return
	_finished = true
	launched = false
	stopped.emit()
