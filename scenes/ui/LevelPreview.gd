extends Control

const Block = preload("res://scenes/game/objects/Block.gd")
const Pig = preload("res://scenes/game/objects/Pig.gd")
const PIG = preload("res://assets/characters/pigs/small.tres")
const HELMET = preload("res://assets/characters/pigs/helmet.tres")
const MATERIAL_TEXTURES := [
	[preload("res://assets/tiles/wood/elementWood012.png"), preload("res://assets/tiles/wood/elementWood019.png")],
	[preload("res://assets/tiles/glass/elementGlass014.png"), preload("res://assets/tiles/glass/elementGlass021.png")],
	[preload("res://assets/tiles/stone/elementStone013.png"), preload("res://assets/tiles/stone/elementStone020.png")],
]
var _blocks: Array[Dictionary] = []
var _ledges: Array[Rect2] = []
var _pigs: Array[Dictionary] = []
var _bounds := Rect2()


func set_level(path: String) -> Dictionary:
	_blocks.clear()
	_ledges.clear()
	_pigs.clear()
	var level := (load(path) as PackedScene).instantiate()
	var details := {"title": level.title, "birds": level.birds}
	var first := true
	for body in level.get_children():
		var rect := Rect2()
		if body is Block:
			rect = Rect2(body.position - body.dimensions * 0.5, body.dimensions)
			_blocks.append({"rect": rect, "material": body.material_type})
		elif body is StaticBody2D and "span" in body:
			rect = Rect2(body.position.x - body.span / 2.0, body.position.y, body.span, 624.0 - body.position.y)
			_ledges.append(rect)
		elif body is Pig:
			rect = Rect2(body.position - Vector2(27, 27), Vector2(54, 54))
			_pigs.append({"rect": rect, "armored": body.armored})
		else:
			continue
		_bounds = rect if first else _bounds.merge(rect)
		first = false
	_bounds = _bounds.expand(Vector2(_bounds.end.x, 624))
	level.free()
	queue_redraw()
	return details


func _draw() -> void:
	if _bounds.size.x <= 0 or _bounds.size.y <= 0:
		return
	var ratio := minf((size.x - 12) / _bounds.size.x, (size.y - 16) / _bounds.size.y)
	var origin := Vector2((size.x - _bounds.size.x * ratio) * 0.5 - _bounds.position.x * ratio, size.y - 10 - 624 * ratio)
	draw_line(Vector2(0, size.y - 8), Vector2(size.x, size.y - 8), Color("85aa43"), 4.0, true)
	for ledge in _ledges:
		draw_rect(Rect2(origin + ledge.position * ratio, ledge.size * ratio), Color("63858e"))
	for block in _blocks:
		var rect: Rect2 = block.rect
		var vertical := 1 if rect.size.y > rect.size.x else 0
		draw_texture_rect(MATERIAL_TEXTURES[block.material][vertical], Rect2(origin + rect.position * ratio, rect.size * ratio), false)
	for pig in _pigs:
		var rect: Rect2 = pig.rect
		draw_texture_rect(HELMET if pig.armored else PIG, Rect2(origin + rect.position * ratio, rect.size * ratio), false)
