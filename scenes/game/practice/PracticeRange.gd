extends Node2D

const Target = preload("res://scenes/game/practice/PracticeTarget.gd")
const LevelGrid = preload("res://scripts/Grid.gd")
var total_targets := 3


func _ready() -> void:
	var columns := [13, 15, 17]
	var heights := [588, 545, 588]
	for index in range(columns.size()):
		var target := StaticBody2D.new()
		target.set_script(Target)
		target.position = Vector2(LevelGrid.cell_center(Vector2i(columns[index], 0)).x, heights[index])
		target.hit.connect(_show_points)
		add_child(target)


func get_remaining_targets() -> int:
	var count := 0
	for child in get_children():
		if child is StaticBody2D and child.alive:
			count += 1
	return count


func is_settled() -> bool:
	return true


func _show_points(at: Vector2, points: int) -> void:
	var label := Label.new()
	label.position = at - Vector2(35, 55)
	label.text = "+%d" % points
	label.add_theme_font_override("font", preload("res://assets/fonts/Kenney Future.ttf"))
	label.add_theme_font_size_override("font_size", 27)
	label.add_theme_color_override("font_color", Color("fff8de"))
	label.add_theme_color_override("font_outline_color", Color("4d4d24"))
	label.add_theme_constant_override("outline_size", 5)
	add_child(label)
	var tween := create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 52, 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.7)
	tween.chain().tween_callback(label.queue_free)
