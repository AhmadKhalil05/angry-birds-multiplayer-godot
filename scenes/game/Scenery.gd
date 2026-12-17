extends Node2D

const BACKGROUND = preload("res://assets/backgrounds/colored_grass.png")
const Art = preload("res://scenes/game/slingshot/FlockArt.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const GroundGrid = preload("res://scripts/Grid.gd")
const GROUND_TILES = preload("res://assets/tiles/EnvironmentTileSet.tres")
const DuelSky = preload("res://scenes/game/levels/DuelSky.gd")
var _sky: Node2D
var queued_birds := 2
var queue_kinds: Array = []


func _ready() -> void:
	# Online arenas create their own scenery inside separate SubViewports.
	var tiles := get_node_or_null("TileMapLayer") as TileMapLayer
	if tiles == null:
		tiles = TileMapLayer.new()
		tiles.name = "TileMapLayer"
		tiles.tile_set = GROUND_TILES
		add_child(tiles)
	tiles.position = Vector2(0, 624)
	tiles.scale = GroundGrid.CELL_SIZE / Vector2(tiles.tile_set.tile_size)
	tiles.collision_enabled = false
	var cells := GroundGrid.ground_cells(1280.0)
	for cell in cells:
		tiles.set_cell(cell, cells[cell], Vector2i.ZERO)


func set_biome(index: int) -> void:
	_sky = DuelSky.new()
	_sky.biome = index
	_sky.show_behind_parent = true
	add_child(_sky)
	move_child(_sky, 0)
	var tiles := $TileMapLayer as TileMapLayer
	tiles.modulate = DuelSky.FLOOR[index]
	for column in range(-10, 32):
		tiles.set_cell(Vector2i(column, 0), DuelSky.TILE[index], Vector2i.ZERO)
		tiles.set_cell(Vector2i(column, 1), 2, Vector2i.ZERO)
	queue_redraw()


func set_queue(count: int) -> void:
	queued_birds = maxi(0, count)
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_sky):
		draw_rect(Rect2(0, -1600, 1280, 1600), Color("cef3f7"))
		draw_texture_rect(BACKGROUND, Rect2(0, 0, 1280, 720), false)
	var custom: Texture2D
	if queue_kinds.is_empty() and Preferences.apply_bird_to_slingshot:
		custom = load(Preferences.get_bird_texture_path()) as Texture2D
	var spacing := minf(42.0, 198.0 / maxi(queued_birds, 1))
	for index in range(queued_birds):
		var center := Vector2(219 - (queued_birds - index) * spacing, 608)
		if custom != null:
			draw_texture_rect(custom, Rect2(center - Vector2(18,18), Vector2(36,35)), false)
		else:
			Art.paint(self, center, 15.0, queue_kinds[queued_birds - 1 - index] if queue_kinds.size() == queued_birds else Draft.NOVA)
