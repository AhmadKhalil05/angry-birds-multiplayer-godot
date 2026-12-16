extends CanvasLayer

const UIStyle = preload("res://scenes/ui/GameUI.gd")
var _hint: Label
var _toast: Label
var _fade: Tween
var _aiming := false
var _online := false
var _pull := Vector2.ZERO
var _cleared: Dictionary = {}
var _card_hint := ""


func _ready() -> void:
	layer = 2
	var root := Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.get_theme()
	_hint = _label(18)
	root.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -126
	_hint.offset_bottom = -98
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast = _label(27)
	root.add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_top = 144
	_toast.offset_bottom = 190
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	EventBus.level_loaded.connect(func(_number: int, _total: int, title: String): announce(title))
	EventBus.online_stats_updated.connect(_on_online_stats)


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("fff8e6"))
	label.add_theme_color_override("font_outline_color", Color("263b42"))
	label.add_theme_constant_override("outline_size", 6)
	return label


func configure(online: bool) -> void:
	_online = online
	_hint.offset_top = -126 if online else -46
	_hint.offset_bottom = -98 if online else -12
	_toast.offset_top = 144 if online else 112
	_toast.offset_bottom = _toast.offset_top + 46


func reset_round() -> void:
	_cleared.clear()
	_pull = Vector2.ZERO
	set_aiming(false)


func _on_online_stats(players: Dictionary) -> void:
	var ids: Array = players.keys()
	ids.sort()
	for index in range(ids.size()):
		var id: int = ids[index]
		if bool(players[id].get("cleared", false)) and not _cleared.has(id):
			_cleared[id] = true
			announce("%s CLEARED  +%d" % ["RED" if index == 0 else "BLUE", int(players[id].get("bird_bonus", 0))])


func set_aiming(value: bool) -> void:
	_aiming = value
	_refresh()


func set_pull(pull: Vector2) -> void:
	_pull = pull
	_refresh()


func set_card(title: String, hint: String) -> void:
	var label := (title + "   /   " + hint).to_upper()
	if _card_hint == label: return
	_card_hint = label
	_refresh()


func _refresh() -> void:
	_hint.visible = _aiming and (_online or _pull.length() >= 8.0)
	if _pull.length() >= 8.0:
		var power := roundi(_pull.length() / 105.0 * 100.0)
		var angle := roundi(rad_to_deg(atan2(_pull.y, -_pull.x)))
		_hint.text = "POWER %d%%   /   ANGLE %d°" % [power, angle]
	else:
		_hint.text = _card_hint if _online and not _card_hint.is_empty() else "PULL BACK. RELEASE TO FIRE."


func announce(message: String) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_toast.text = message.to_upper()
	_toast.modulate.a = 1.0
	_fade = create_tween()
	_fade.tween_interval(1.1)
	_fade.tween_property(_toast, "modulate:a", 0.0, 0.35)
