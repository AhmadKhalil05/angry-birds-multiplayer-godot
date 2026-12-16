extends Node2D

const BACKGROUND = preload("res://assets/backgrounds/colored_grass.png")
const BIRD = preload("res://assets/characters/birds/red.tres")
var queued_birds := 2


func set_queue(count: int) -> void:
	queued_birds = maxi(0, count)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, -1600, 1280, 1600), Color("cef3f7"))
	draw_texture_rect(BACKGROUND, Rect2(0, 0, 1280, 720), false)
	draw_rect(Rect2(0, 624, 1280, 96), Color("8b6239"))
	draw_rect(Rect2(0, 624, 1280, 12), Color("649a32"))
	draw_rect(Rect2(0, 624, 1280, 4), Color("a3cc59"))
	for index in range(43):
		var x := index * 31.0 + 8.0
		draw_line(Vector2(x, 638), Vector2(x + 6, 642), Color("b3844c"), 2.0, true)
	var bird_tex: Texture2D = BIRD
	if not GameState.is_online and Preferences.apply_bird_to_slingshot:
		var custom_tex := load(Preferences.get_bird_texture_path()) as Texture2D
		if custom_tex != null:
			bird_tex = custom_tex
	for index in range(queued_birds):
		draw_texture_rect(bird_tex, Rect2(201 - queued_birds * 42 + index * 42, 590, 36, 35), false)
