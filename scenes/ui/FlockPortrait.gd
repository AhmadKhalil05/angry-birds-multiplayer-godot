@tool
extends TextureRect
## Optional solo companion textures take precedence over the vector portrait.
const Art = preload("res://scenes/game/slingshot/FlockArt.gd")
@export_enum("Nova", "Trio", "Comet", "Titan", "Arc", "Gale") var kind := 0:
	set(value):
		kind = value
		queue_redraw()
@export var mirrored := false:
	set(value):
		mirrored = value
		queue_redraw()
var focused := false
var _time := 0.0
var _bounce := 0.0
var _blink := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	set_process(not Engine.is_editor_hint())


func display(bird: int, active: bool) -> void:
	if kind == bird and focused == active: return
	if kind != bird: _bounce = 0.22
	kind = bird
	focused = active
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or texture != null: return
	_time += delta
	var blink := fmod(_time + kind * 0.62 + (0.9 if mirrored else 0.0), 3.7) < 0.11
	if _blink == blink and _bounce <= 0.0: return
	_blink = blink
	_bounce = maxf(0.0, _bounce - delta)
	queue_redraw()


func _draw() -> void:
	if texture != null: return
	var radius := minf(size.x / 2.65, size.y / 2.92)
	var lift := sin(PI * _bounce / 0.22)
	var center := size * 0.5 + Vector2(-0.10 if mirrored else 0.10, 0.23 - lift * 0.10) * radius
	Art.paint(self, center, radius, kind, focused, _blink, -lift * 3.0, mirrored, -lift * 0.12)
