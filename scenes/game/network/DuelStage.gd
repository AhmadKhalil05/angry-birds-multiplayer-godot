extends CanvasLayer
## Two isolated physics worlds. The right camera mirrors presentation, never physics.

const Scenery = preload("res://scenes/game/Scenery.gd")
const Sling = preload("res://scenes/game/slingshot/Slingshot.tscn")
signal layout_changed(left_ratio: float)
signal view_ready
var arenas: Array[Dictionary] = []
const HEADER := 128.0
const HAND := 92.0
const GUTTER := 6.0
var _root: Control
var _row: HBoxContainer
var _active_index := -1
var _overview := false
var input_ready := true
var _layout_frames := 0


func _ready() -> void:
	layer = 1
	var root := Control.new()
	_root = root
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop := ColorRect.new()
	root.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("263b42")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	root.add_child(_row)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.position.y = HEADER
	root.resized.connect(_size_arenas)
	get_viewport().size_changed.connect(_size_arenas)
	_size_arenas()


func _size_arenas() -> void:
	# The HUD uses the design canvas. Render each SubViewport at window pixel
	# density, then map the row back into HUD units, including pointer input.
	var logical := _root.size
	if logical.x <= 0 or logical.y <= HEADER + HAND: return
	var pixels := Vector2(get_window().size)
	var density := maxf(1.0, minf(pixels.x / logical.x, pixels.y / logical.y))
	var area := Vector2(logical.x, logical.y - HEADER - HAND)
	var target := (area * density).round()
	_row.scale = area / target
	_row.size = target
	_row.add_theme_constant_override("separation", roundi(GUTTER * density))
	if not arenas.is_empty():
		input_ready = false
		_layout_frames = 2


func create_arena(floor_template: Node, mirrored: bool) -> Dictionary:
	var container := SubViewportContainer.new()
	container.stretch = true
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.mouse_filter = Control.MOUSE_FILTER_PASS
	_row.add_child(container)
	var viewport := SubViewport.new()
	viewport.disable_3d = true
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	var scenery := Node2D.new()
	scenery.set_script(Scenery)
	scenery.set_queue(0)
	viewport.add_child(scenery)
	var world := Node2D.new()
	viewport.add_child(world)
	world.add_child(floor_template.duplicate())
	var sling := Sling.instantiate()
	world.add_child(sling)
	sling.set_enabled(false)
	var arena := {"viewport": viewport, "container": container, "world": world,
		"scenery": scenery, "sling": sling, "mirrored": mirrored, "right_edge": 1180.0}
	arenas.append(arena)
	viewport.size_changed.connect(func(): _frame_arena(arena))
	return arena


func focus_player(index: int) -> void:
	if index == _active_index:
		return
	_active_index = index
	_update_layout()


func set_overview(value: bool) -> void:
	if value == _overview: return
	_overview = value
	_update_layout()


func _update_layout() -> void:
	if arenas.size() != 2:
		return
	var ratio := 0.5 if _overview or _active_index < 0 else (0.66 if _active_index == 0 else 0.34)
	arenas[0].container.size_flags_stretch_ratio = ratio
	arenas[1].container.size_flags_stretch_ratio = 1.0 - ratio
	input_ready = false
	_layout_frames = 2
	layout_changed.emit(ratio)


func _process(_delta: float) -> void:
	if _layout_frames > 0:
		_layout_frames -= 1
		if _layout_frames == 0:
			input_ready = true
			view_ready.emit()


func frame_level(index: int, layout: Node2D) -> void:
	var right := 1120.0
	var top := 306.0
	for body in layout.get_children():
		if body is RigidBody2D:
			right = maxf(right, body.position.x + 100.0)
			top = minf(top, body.position.y - 88.0)
	arenas[index].top = top
	arenas[index].right_edge = right
	_frame_arena(arenas[index])


func _frame_arena(arena: Dictionary) -> void:
	if arena.sling.is_dragging:
		arena.sling.cancel_drag()
	var viewport: SubViewport = arena.viewport
	var width := float(arena.right_edge) - 120.0
	var zoom := maxf(0.01, minf(viewport.size.x / width, viewport.size.y / (720.0 - float(arena.get("top", 0.0)))))
	var origin := Vector2((viewport.size.x - width * zoom) * 0.5 - 120.0 * zoom, viewport.size.y - 720.0 * zoom)
	var x_scale := zoom
	if arena.mirrored:
		x_scale = -zoom
		origin.x = viewport.size.x - origin.x
	viewport.canvas_transform = Transform2D(Vector2(x_scale, 0), Vector2(0, zoom), origin)
