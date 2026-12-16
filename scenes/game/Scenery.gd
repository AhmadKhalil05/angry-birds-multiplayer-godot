extends Node2D

const BACKGROUND = preload("res://assets/backgrounds/colored_grass.png")
const BIRD = preload("res://assets/characters/birds/red.tres")
const GroundGrid = preload("res://scripts/Grid.gd")
const GROUND_TILES = preload("res://assets/tiles/EnvironmentTileSet.tres")
const DuelSky = preload("res://scenes/game/levels/DuelSky.gd")
var _sky: Node2D
var queued_birds := 2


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
	if is_instance_valid(_sky): return
	draw_rect(Rect2(0, -1600, 1280, 1600), Color("cef3f7"))
	draw_texture_rect(BACKGROUND, Rect2(0, 0, 1280, 720), false)
	var bird_tex: Texture2D = BIRD
	if not GameState.is_online and Preferences.apply_bird_to_slingshot:
		var custom_tex := load(Preferences.get_bird_texture_path()) as Texture2D
		if custom_tex != null:
			bird_tex = custom_tex
	for index in range(queued_birds):
		draw_texture_rect(bird_tex, Rect2(201 - queued_birds * 42 + index * 42, 590, 36, 35), false)
