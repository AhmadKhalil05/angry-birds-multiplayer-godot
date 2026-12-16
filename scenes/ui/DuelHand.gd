extends Control

signal picked(slot: int)
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const Art = preload("res://scenes/game/slingshot/FlockArt.gd")
const ACTIONS := ["Blast", "Split", "Boost", "Crush", "Chain", "Lift"]
const PAPER := Color("fff5db")
const INK := Color("162a36")
var hand: Array = []
var spent := 0
var selected := -1
var playable := false
var _hover := -1
var _remaining := 0
var _bonus := 0
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	mouse_exited.connect(func():
		_hover = -1
		queue_redraw()
	)
	resized.connect(queue_redraw)


func display(cards: Array, mask: int, slot: int, enabled: bool, left: int, bonus: int) -> void:
	if hand == cards and spent == mask and selected == slot and playable == enabled and _remaining == left and _bonus == bonus:
		return
	hand = cards
	spent = mask
	selected = slot
	playable = enabled
	_remaining = left
	_bonus = bonus
	queue_redraw()


func _step() -> float:
	return minf(73.0, (size.x - _summary_width()) / maxf(hand.size(), 1))


func _summary_width() -> float:
	return 115.0 if size.x > 570 else 63.0


func _edge() -> float:
	return (size.x - _step() * hand.size() + _summary_width()) * 0.5


func _slot_at(point: Vector2) -> int:
	var slot := floori((point.x - _edge()) / maxf(1.0, _step()))
	return slot if slot >= 0 and slot < hand.size() else -1


func _get_tooltip(at_position: Vector2) -> String:
	var slot := _slot_at(at_position)
	if slot < 0: return ""
	var kind: int = hand[slot]
	return "%d · %s   %s" % [slot + 1, Draft.NAMES[kind], Draft.HINTS[kind]]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _slot_at(event.position)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if playable and Draft.available(hand.size(), spent, _hover) else CURSOR_ARROW
		queue_redraw()
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT or event is InputEventScreenTouch) and event.pressed:
		var slot := _slot_at(event.position)
		if playable and Draft.available(hand.size(), spent, slot):
			picked.emit(slot)
		accept_event()


func _text(value: String, center: Vector2, px: int, ink: Color) -> void:
	var w := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(_font, center - Vector2(w * 0.5, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)


func _draw() -> void:
	if hand.is_empty(): return
	var step := _step()
	var y := size.y * 0.5
	var label_x := _edge() - _summary_width() * 0.5 - 3
	var cue := "BONUS" if _bonus > 0 else ("SHOT" if _remaining == 1 else "SHOTS")
	var title := "+%d" % _bonus if _bonus > 0 else str(_remaining)
	if playable and selected >= 0 and size.x > 570:
		title = "%d %s" % [_remaining, cue]
		cue = ACTIONS[hand[selected]].to_upper()
	_text(title, Vector2(label_x, y - 2), 16 if _bonus > 0 or title.length() > 2 else 23, PAPER)
	_text(cue, Vector2(label_x, y + 17), 13, Color("9be6d6") if playable else Color("a3bfc7"))
	for slot in range(hand.size()):
		var kind: int = hand[slot]
		var tint: Color = Draft.COLORS[kind]
		var unused := Draft.available(hand.size(), spent, slot)
		var focus := unused and selected == slot
		var lift := 4.0 if focus or (_hover == slot and unused and playable) else 0.0
		var mid := Vector2(_edge() + step * (slot + 0.5), y + 2 - lift)
		var width := step - (6 if step > 48 else 3)
		var box := Rect2(mid - Vector2(width / 2, 34), Vector2(width,68))
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(8)
		style.bg_color = PAPER if focus else INK.lerp(tint, 0.24 if unused else 0.04)
		style.border_color = Color("ffd667") if focus else (tint if unused else Color("455661"))
		style.set_border_width_all(3 if focus else 1)
		style.shadow_size = 3
		style.shadow_offset = Vector2(0,2)
		draw_style_box(style,box)
		if unused:
			Art.paint(self, mid + Vector2(0,-2), minf(16.5, width * 0.36), kind, focus)
			if width > 47:
				_text(str(slot + 1), box.position + Vector2(9,14), 12, INK if focus else PAPER)
			_text(Draft.NAMES[kind], mid + Vector2(0,27), 13 if width > 45 else 10, INK if focus else PAPER)
		else:
			draw_polyline([mid+Vector2(-8,0),mid+Vector2(-2,6),mid+Vector2(9,-7)],Color("66838c"),3,true)
