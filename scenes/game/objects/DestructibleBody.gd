extends RigidBody2D

signal destroyed(kind: String, points: int, player_id: int, at: Vector2, color: Color)

var alive := true
var health := 100.0
var maximum_health := 100.0
var damage_enabled := false
var impact_threshold := 70.0
var damage_scale := 0.6
var points := 100
var kind := "block"
var hit_sound := "wood"
var fragment_color := Color("b5844c")
var _previous_velocity := Vector2.ZERO
var _recent_speed := 0.0
var _age := 0.0
var _cooldown := 0.0
var _damage_owner := 1
var _network_puppet := false
var _network_target := Vector2.ZERO
var _network_rotation := 0.0
var _interpolate := false


func _ready() -> void:
	add_to_group("level_body")
	collision_layer = 4
	collision_mask = 7
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	linear_damp = 0.12
	angular_damp = 0.55
	var material := PhysicsMaterial.new()
	material.friction = 0.8
	material.bounce = 0.02
	physics_material_override = material
	maximum_health = health


func get_impact_speed() -> float:
	return _recent_speed


func get_damage_owner() -> int:
	return _damage_owner


func set_damage_owner(owner_id: int) -> void:
	_damage_owner = owner_id


func set_network_puppet(enabled: bool) -> void:
	_network_puppet = enabled
	if _network_puppet:
		freeze = true
		damage_enabled = false


func apply_network_state(state: Dictionary, interpolate: bool = false) -> void:
	set_network_puppet(true)
	_interpolate = interpolate
	if state.has("position"):
		_network_target = state.position
		if not _interpolate or global_position.distance_to(_network_target) > 180.0:
			global_position = _network_target
	if state.has("rotation"):
		_network_rotation = float(state.rotation)
		if not _interpolate:
			rotation = _network_rotation
	if state.has("motion") and state["motion"] is Dictionary:
		linear_velocity = state["motion"].get("linear_velocity", Vector2.ZERO)
		angular_velocity = float(state["motion"].get("angular_velocity", 0.0))
	if state.has("health"):
		health = float(state["health"])
	if state.has("ownership"):
		_damage_owner = int(state["ownership"])
	queue_redraw()
	if state.has("alive") and not bool(state["alive"]) and alive:
		alive = false
		_finish_destruction.call_deferred()


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if _network_puppet:
		return
	if alive and damage_enabled and _age > 0.65 and _cooldown <= 0.0:
		var strongest := 0.0
		var peer_id := 0
		var moving_speed := 0.0
		for contact in range(state.get_contact_count()):
			var other := state.get_contact_collider_object(contact)
			var other_speed := 0.0
			if is_instance_valid(other) and other.has_method("get_impact_speed"):
				other_speed = other.get_impact_speed()
			var speed := maxf(_recent_speed, other_speed)
			var impulse := state.get_contact_impulse(contact).length()
			if speed >= impact_threshold and impulse > strongest:
				strongest = impulse
				moving_speed = speed
				peer_id = other.get_instance_id() if is_instance_valid(other) else 0
		if strongest / maxf(0.5, mass) > impact_threshold * 0.5:
			_dispatch_impact.call_deferred(peer_id, strongest, moving_speed)
	_previous_velocity = state.linear_velocity
	_recent_speed = maxf(_recent_speed, _previous_velocity.length())


func _dispatch_impact(peer_id: int, impulse: float, speed: float) -> void:
	var other := instance_from_id(peer_id) if peer_id != 0 else null
	var owner_id := _damage_owner
	if is_instance_valid(other) and other.has_method("get_damage_owner"):
		owner_id = other.get_damage_owner()
	receive_physics_impact(impulse, speed, owner_id)
	if is_instance_valid(other) and other.has_method("receive_physics_impact"):
		other.receive_physics_impact(impulse, speed, owner_id)


func receive_physics_impact(impulse: float, speed: float, player_id: int) -> void:
	if _network_puppet or not alive or not damage_enabled or _age <= 0.65 or _cooldown > 0.0 or speed < impact_threshold:
		return
	var strength := impulse / maxf(0.5, mass)
	if strength <= impact_threshold * 0.5:
		return
	_cooldown = 0.16
	receive_hit(strength, player_id)


func receive_hit(strength: float, player_id: int) -> void:
	if _network_puppet or not alive or not damage_enabled or strength <= impact_threshold * 0.5:
		return
	_damage_owner = player_id
	health -= (strength - impact_threshold * 0.5) * damage_scale
	queue_redraw()
	if health <= 0.0:
		_die()
	else:
		AudioManager.play_sound(hit_sound)


func _physics_process(delta: float) -> void:
	if _network_puppet:
		return
	_age += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	_recent_speed = maxf(_recent_speed * 0.8, _previous_velocity.length())
	if alive and damage_enabled and (global_position.y > 850 or global_position.x < -100 or global_position.x > 1500):
		_die()


func _die() -> void:
	if not alive:
		return
	alive = false
	_finish_destruction.call_deferred()


func _finish_destruction() -> void:
	AudioManager.play_sound("pig" if kind == "pig" else hit_sound)
	destroyed.emit(kind, points, _damage_owner, global_position, fragment_color)
	if not _network_puppet:
		EventBus.structure_destroyed.emit(kind, points, _damage_owner)
	queue_free()


func _process(delta: float) -> void:
	if _network_puppet and _interpolate:
		var weight := 1.0 - exp(-25.0 * delta)
		global_position = global_position.lerp(_network_target, weight)
		rotation = lerp_angle(rotation, _network_rotation, weight)
