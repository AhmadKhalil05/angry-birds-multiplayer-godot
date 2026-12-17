extends Node2D
## One controller per physics world. Only the host calls begin().
const BirdScene = preload("res://scenes/game/slingshot/Bird.tscn")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const Art = preload("res://scenes/game/slingshot/FlockArt.gd")
const DURATION := 0.62
var _bird: RigidBody2D
var _layout: Node
var _turn := -1
var _kind := -1
var nova_radius := 172.0
var _owner := -1
var _elapsed := 0.0
var _triggered := false
var _event := {}
var _age := DURATION
var _children: Array[RigidBody2D] = []
var _remote: Array = []


func reset() -> void:
	if is_instance_valid(_bird) and _bird.body_entered.is_connected(_contact):
		_bird.body_entered.disconnect(_contact)
	_bird = null
	_layout = null
	_turn = -1
	_triggered = false
	_elapsed = 0.0
	_event = {}
	_age = DURATION
	for child in _children:
		if is_instance_valid(child): child.queue_free()
	_children.clear()
	_remote = []
	queue_redraw()


func begin(bird: RigidBody2D, layout: Node, token: int) -> void:
	reset()
	_turn = token
	_bird = bird
	_layout = layout
	_kind = bird.power_id
	_owner = bird.player_id
	if _kind == Draft.TITAN: bird.mass = 3.8
	bird.body_entered.connect(_contact)


func _contact(_collider: Node) -> void:
	if _triggered or not is_instance_valid(_bird) or not _bird.launched: return
	_triggered = true
	if _kind not in [Draft.TRIO, Draft.COMET]:
		_impact.call_deferred(_bird.position, _turn)


func _physics_process(delta: float) -> void:
	if _turn < 0: return
	_elapsed += delta
	if not _triggered and is_instance_valid(_bird) and _bird.launched and _elapsed >= Draft.TRIGGER_TIME:
		if _kind in [Draft.TRIO, Draft.COMET]:
			_triggered = true
			if _kind == Draft.TRIO: _split()
			else: _bird.linear_velocity.x *= Draft.BOOST
			_flash(_bird.position, [])
	for child in _children.duplicate():
		if not is_instance_valid(child) or not child.launched or _elapsed > 4.0:
			_children.erase(child)
			if is_instance_valid(child): child.queue_free()


func _split() -> void:
	var normal := _bird.linear_velocity.normalized().orthogonal()
	for side in [-1, 1]:
		var child := BirdScene.instantiate() as RigidBody2D
		child.player_id = _owner
		child.mass = 0.68
		child.position = _bird.position - normal * 24.0 * side
		var shape := CircleShape2D.new()
		shape.radius = 13
		child.get_node("CollisionShape2D").shape = shape
		get_parent().add_child(child)
		child.equip(Draft.TRIO, 13.0)
		child.launch(_bird.linear_velocity.rotated(side * Draft.SPREAD))
		_children.append(child)


func _impact(point: Vector2, token: int) -> void:
	if token != _turn or not is_instance_valid(_layout): return
	var bodies := []
	for item in _layout.get_children():
		if item.is_in_group("level_body") and item.alive: bodies.append(item)
	var hits := []
	if _kind == Draft.ARC:
		var source := point
		for hop in range(4):
			var target: RigidBody2D
			var reach := 146.0
			for body in bodies:
				var distance := source.distance_to(body.position)
				if distance < reach:
					target = body
					reach = distance
			if target == null: break
			bodies.erase(target)
			source = target.position
			hits.append(source)
			target.receive_hit(245.0 - 35.0 * hop, _owner)
	else:
		for body in bodies:
			var offset: Vector2 = body.position - point
			var range_px := nova_radius if _kind == Draft.NOVA else 155.0
			if _kind == Draft.TITAN: range_px = 86.0
			var weight := 1.0 - offset.length() / range_px
			if weight <= 0: continue
			match _kind:
				Draft.NOVA:
					body.receive_hit(485.0 * weight, _owner)
					body.apply_central_impulse((offset.normalized() + Vector2.UP * 0.4) * 415.0 * weight)
				Draft.GALE:
					body.apply_central_impulse(Vector2(140,-690) * (0.35 + weight) * minf(body.mass, 1.9))
				Draft.TITAN:
					if body.get("material_type") == 2:
						body.receive_hit(790, _owner)
	_flash(point, hits)


func _flash(point: Vector2, hits: Array) -> void:
	_event = {"turn": _turn, "owner": _owner, "kind": _kind, "at": point, "targets": hits, "shards": []}
	_age = 0.0
	AudioManager.play_sound(Draft.NAMES[_kind].to_lower())
	queue_redraw()


func is_busy() -> bool:
	return not _children.is_empty()


func snapshot() -> Dictionary:
	if _event.is_empty(): return {}
	var state := _event.duplicate(true)
	for child in _children:
		if is_instance_valid(child) and child.launched: state.shards.append(child.position)
	return state


func present(state: Dictionary, token: int) -> void:
	if _event.get("turn", -1) != token and not _event.is_empty(): reset()
	if state.is_empty(): return
	if _event.is_empty():
		_event = state.duplicate(true)
		AudioManager.play_sound(Draft.NAMES[state.kind].to_lower())
		_age = 0.0
	_remote = state.shards.duplicate()
	queue_redraw()


func _process(delta: float) -> void:
	if _age < DURATION:
		_age += delta
		queue_redraw()


func _draw() -> void:
	for point in _remote:
		Art.paint(self, point, 13, Draft.TRIO, true)
	if _age >= DURATION or _event.is_empty(): return
	var t := _age / DURATION
	var p: Vector2 = _event.at
	var color := Color(Draft.COLORS[_event.kind], 1.0 - t)
	var light := Color("fffae4", 1.0 - t)
	var radius := 12.0 + (1.0 - pow(1.0 - t, 3)) * (nova_radius - 7.0 if _event.kind == Draft.NOVA else 78.0)
	match _event.kind:
		Draft.ARC:
			var start := p
			for target in _event.targets:
				var path := PackedVector2Array([start])
				for i in range(1,6):
					path.append(start.lerp(target,i/6.0)+Vector2(9 if i%2 else -9, sin(t*32+i)*9))
				path.append(target)
				draw_polyline(path,color,11,true)
				draw_polyline(path,light,4,true)
				start = target
		Draft.GALE:
			for i in range(4):
				var center := p + Vector2(30, 36 - 50 * i - 95 * t)
				for j in range(17):
					var a := (j * 0.21) + t * TAU + i
					draw_circle(center + Vector2(cos(a)*(45+i*15), sin(a)*19), 1.5+0.26*j, light if i%2 else color)
		Draft.COMET, Draft.TRIO:
			for i in range(-2,3):
				var ray := Vector2.RIGHT.rotated(0.27 * i)
				draw_line(p+ray*radius*0.28,p+ray*radius*1.38,color,6,true)
				draw_line(p+ray*radius*0.65,p+ray*radius*1.3,light,2,true)
		_:
			draw_circle(p,radius,Color(color, (1.0-t)*0.18))
			draw_arc(p,radius,0,TAU,60,color,8,true)
			draw_arc(p,radius*0.83,0,TAU,60,light,3,true)
			for i in range(15):
				var ray := Vector2.RIGHT.rotated(i * TAU / 15.0)
				var tip := p + ray * radius * (1.0 + 0.3 * sin(i*3.4))
				draw_line(tip, tip+ray*20,light if i%2 else color,4,true)
