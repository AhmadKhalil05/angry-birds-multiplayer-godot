extends Node2D

const BACKGROUND = preload("res://assets/backgrounds/colored_grass.png")
const BIRD = preload("res://assets/characters/birds/red.tres")
var queued_birds := 2


func _ready() -> void:
	EventBus.birds_left_updated.connect(func(_player_id: int, count: int):
		queued_birds = maxi(0, count - 1)
		queue_redraw()
	)


func _draw() -> void:
	draw_texture_rect(BACKGROUND, Rect2(0, 0, 1280, 720), false)
	draw_rect(Rect2(0, 624, 1280, 96), Color("8b6239"))
	draw_rect(Rect2(0, 624, 1280, 12), Color("649a32"))
	draw_rect(Rect2(0, 624, 1280, 4), Color("a3cc59"))
	for index in range(43):
		var x := index * 31.0 + 8.0
		draw_line(Vector2(x, 638), Vector2(x + 6, 642), Color("b3844c"), 2.0, true)
	for index in range(queued_birds):
		draw_texture_rect(BIRD, Rect2(102 + index * 47, 590, 36, 35), false)
