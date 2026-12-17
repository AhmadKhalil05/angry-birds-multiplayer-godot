extends CanvasLayer

const UIStyle = preload("res://scenes/ui/GameUI.gd")
var _score_tween: Tween
var _bird_icons: Array[TextureRect] = []
var flock: Array = []
var _campaign := false
var _chat_open := false


func _ready() -> void:
	$Root.theme = UIStyle.get_theme()
	EventBus.score_updated.connect(_on_score_updated)
	EventBus.birds_left_updated.connect(_on_birds_updated)
	EventBus.targets_updated.connect(_on_targets_updated)
	EventBus.level_loaded.connect(_on_level_loaded)
	for child in %BirdIcons.get_children():
		if child is TextureRect:
			_bird_icons.append(child)
	Preferences.assistant_settings_changed.connect(_refresh_solo_portraits)
	_refresh_solo_portraits()
	%CoachBtn.pressed.connect(func():
		if GameState.current_phase == GameState.Phase.PLAYING:
			EventBus.ai_chat_toggled.emit(not _chat_open)
	)
	%PauseBtn.pressed.connect(func():
		if GameState.current_phase == GameState.Phase.PLAYING:
			EventBus.pause_toggled.emit(true)
	)
	EventBus.ai_chat_toggled.connect(func(opened: bool): _chat_open = opened)
	UIStyle.bind_buttons(self)


func _refresh_solo_portraits() -> void:
	var custom: Texture2D
	if flock.is_empty() and not GameState.is_online and Preferences.apply_bird_to_slingshot:
		custom = load(Preferences.get_bird_texture_path()) as Texture2D
	for icon in _bird_icons:
		icon.texture = custom
		icon.queue_redraw()


func _on_score_updated(player_id: int, value: int) -> void:
	if player_id != 1:
		return
	%ScoreP1.text = "%s" % value
	if _score_tween != null and _score_tween.is_valid():
		_score_tween.kill()
	%ScoreP1.pivot_offset = %ScoreP1.size * 0.5
	%ScoreP1.scale = Vector2(1.12, 1.12)
	_score_tween = create_tween()
	_score_tween.tween_property(%ScoreP1, "scale", Vector2.ONE, 0.2)


func _on_birds_updated(player_id: int, count: int) -> void:
	if player_id == 1:
		set_birds_left(count)


func set_birds_left(count: int) -> void:
	%BirdsLeft.text = "%d" % count
	while _bird_icons.size() < count:
		var icon := _bird_icons[0].duplicate() as TextureRect
		%BirdIcons.add_child(icon)
		%BirdIcons.move_child(icon, %BirdsLeft.get_index())
		_bird_icons.append(icon)
	for index in range(_bird_icons.size()):
		var icon := _bird_icons[index]
		if index < flock.size():
			icon.texture = null
			icon.display(flock[index], index == flock.size() - count)
			icon.modulate = Color.WHITE if index >= flock.size() - count else Color(0.3, 0.35, 0.2, 0.25)
			continue
		icon.modulate = Color.WHITE if index < count else Color(0.3, 0.35, 0.2, 0.25)


func _on_targets_updated(remaining: int, _total: int) -> void:
	var noun := "pig" if remaining == 1 else "pigs"
	if not _campaign:
		noun = "target" if remaining == 1 else "targets"
	%TargetsLeft.text = "%d %s" % [remaining, noun]


func _on_level_loaded(number: int, total: int, title: String) -> void:
	_campaign = number > 0
	%LevelName.text = "%d/%d · %s" % [number, total, title] if _campaign else title


func show_launch_hint(show_hint: bool) -> void:
	%LaunchHint.visible = show_hint
