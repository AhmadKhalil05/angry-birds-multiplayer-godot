extends Node2D

const BirdScene = preload("res://scenes/game/slingshot/Bird.tscn")
const PracticeScene = preload("res://scenes/game/practice/PracticeRange.tscn")
const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const GameSnapshot = preload("res://scripts/ai/GameSnapshot.gd")

@onready var turns: TurnManager = $TurnManager
@onready var sling = $World/Slingshot
var level: Node2D
var active_bird: RigidBody2D
var _shot_token := 0
var _settling := false
var _settle_time := 0.0
var _quiet_time := 0.0
var _total_targets := 0
var _transitioning := false
var _ai_chat_open := false


func _ready() -> void:
	NetworkManager.leave()
	var level_path := GameState.current_level_path
	if level_path.is_empty():
		level_path = Campaign.LEVELS[0]
	GameState.begin_single_player(level_path)
	EventBus.scene_change_requested.connect(_on_scene_change_requested)
	EventBus.pause_toggled.connect(_on_pause_requested)
	EventBus.restart_requested.connect(_restart)
	EventBus.next_level_requested.connect(_next_level)
	EventBus.structure_destroyed.connect(_on_structure_destroyed)
	EventBus.level_cleared.connect(_on_level_cleared)
	EventBus.ai_chat_toggled.connect(_on_ai_chat_toggled)
	EventBus.ai_hint_requested.connect(_on_ai_hint_requested)
	AIManager.reset_round_budget()
	AIManager.clear_history()
	turns.state_changed.connect(_on_turn_state)
	turns.turn_started.connect(_on_turn_started)
	turns.match_finished.connect(_on_match_finished)
	sling.launch_requested.connect(_launch_bird)
	_load_level(level_path)
	var level_number: int = Campaign.LEVELS.find(GameState.current_level_path)
	EventBus.level_loaded.emit(level_number + 1, Campaign.LEVELS.size(), str(level.get("title")) if level_number >= 0 else "Practice")
	_total_targets = remaining_targets()
	EventBus.targets_updated.emit(_total_targets, _total_targets)
	AudioManager.play_music("game")
	turns.start_match([1], int(level.get("birds")) if level_number >= 0 else 3)


func _load_level(path: String) -> void:
	var scene := load(Campaign.LEVELS[0]) as PackedScene
	if not path.is_empty() and ResourceLoader.exists(path):
		var candidate = load(path)
		if candidate is PackedScene:
			scene = candidate
	var instance := scene.instantiate()
	if instance is Node2D:
		level = instance
	else:
		instance.free()
		level = PracticeScene.instantiate()
	$World/Level.add_child(level)


func remaining_targets() -> int:
	if level.has_method("get_remaining_targets"):
		return int(level.get_remaining_targets())
	var count := 0
	for target in get_tree().get_nodes_in_group("level_target"):
		if level.is_ancestor_of(target) and not target.is_queued_for_deletion():
			count += 1
	return count


func _on_turn_started(_player_id: int, token: int) -> void:
	_spawn_bird.call_deferred(token)


func _spawn_bird(token: int) -> void:
	if _transitioning or token != turns.turn_id or turns.phase != TurnManager.Phase.AIMING:
		return
	if is_instance_valid(active_bird):
		active_bird.queue_free()
	active_bird = BirdScene.instantiate()
	$World.add_child(active_bird)
	active_bird.stopped.connect(_on_bird_stopped.bind(token))
	sling.set_bird(active_bird)
	sling.set_enabled(not _ai_chat_open)
	$HUD.show_launch_hint(turns.turn_number == 1)


func _launch_bird(velocity: Vector2) -> void:
	if GameState.current_phase != GameState.Phase.PLAYING or not is_instance_valid(active_bird):
		return
	var token := turns.turn_id
	if turns.try_launch(1, token) != OK:
		return
	_shot_token = token
	_settling = false
	sling.current_bird = null
	sling.set_enabled(false)
	active_bird.launch(velocity)
	$HUD.show_launch_hint(false)
	AudioManager.play_sound("launch")
	EventBus.bird_launched.emit(1, velocity)


func _on_bird_stopped(token: int) -> void:
	if token != turns.turn_id or turns.phase != TurnManager.Phase.RESOLVING:
		return
	_settling = true
	_settle_time = 0.0
	_quiet_time = 0.0


func _physics_process(delta: float) -> void:
	if not _settling or GameState.current_phase != GameState.Phase.PLAYING:
		return
	_settle_time += delta
	_quiet_time = _quiet_time + delta if _level_is_settled() else 0.0
	if _quiet_time >= 0.6 or _settle_time > 6.0:
		_settling = false
		if remaining_targets() == 0:
			_finish_round.call_deferred(true)
		else:
			turns.resolve_shot(1, _shot_token)


func _level_is_settled() -> bool:
	if level.has_method("is_settled"):
		return bool(level.is_settled())
	for body in get_tree().get_nodes_in_group("level_body"):
		if level.is_ancestor_of(body) and body is RigidBody2D:
			if body.linear_velocity.length() > 20.0 or absf(body.angular_velocity) > 0.2:
				return false
	return true


func _on_turn_state(snapshot: Dictionary) -> void:
	var birds := int(snapshot["birds_left"].get(1, 0))
	GameState.players[1]["birds_left"] = birds
	EventBus.birds_left_updated.emit(1, birds)
	$Scenery.set_queue(birds - (1 if snapshot["phase"] == TurnManager.Phase.AIMING else 0))


func _on_structure_destroyed(_kind: String, points: int, player_id: int) -> void:
	if GameState.current_phase != GameState.Phase.PLAYING or player_id != 1:
		return
	GameState.add_score(1, maxi(0, points))
	_check_targets.call_deferred()


func _check_targets() -> void:
	if GameState.current_phase != GameState.Phase.PLAYING:
		return
	var count := remaining_targets()
	EventBus.targets_updated.emit(count, _total_targets)
	if count == 0:
		_finish_round(true)


func _on_level_cleared(player_id: int) -> void:
	if player_id == 1:
		_finish_round(true)


func _on_match_finished(reason: String) -> void:
	if reason == "birds_exhausted":
		_finish_round(remaining_targets() == 0)


func _finish_round(won: bool) -> void:
	if GameState.current_phase != GameState.Phase.PLAYING:
		return
	GameState.current_phase = GameState.Phase.GAME_OVER
	GameState.round_result = "victory" if won else "defeat"
	var birds := turns.get_birds_left(1)
	GameState.stars = mini(3, 1 + birds) if won else 0
	if won:
		GameState.add_score(1, birds * 500)
		if Campaign.LEVELS.has(GameState.current_level_path):
			CampaignProgress.record_victory(GameState.current_level_path, int(GameState.players[1]["score"]), GameState.stars)
	sling.set_enabled(false)
	_settling = false
	if _ai_chat_open:
		EventBus.ai_chat_toggled.emit(false)
	$HUD.show_launch_hint(false)
	turns.finish_match("level_cleared" if won else "birds_exhausted")
	EventBus.game_over_triggered.emit(1 if won else -1, {1: GameState.players[1]["score"]})
	get_tree().paused = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_pause") and not event.is_echo() and GameState.current_phase == GameState.Phase.PLAYING:
		get_viewport().set_input_as_handled()
		EventBus.pause_toggled.emit(true)
	elif event.is_action_pressed("ai_chat_toggle") and not event.is_echo() and GameState.current_phase == GameState.Phase.PLAYING:
		get_viewport().set_input_as_handled()
		EventBus.ai_chat_toggled.emit(not _ai_chat_open)


func _on_pause_requested(paused: bool) -> void:
	if paused and GameState.current_phase == GameState.Phase.PLAYING:
		if _ai_chat_open:
			EventBus.ai_chat_toggled.emit(false)
		GameState.current_phase = GameState.Phase.PAUSED
		sling.set_enabled(false)
		get_tree().paused = true
	elif not paused and GameState.current_phase == GameState.Phase.PAUSED:
		get_tree().paused = false
		GameState.current_phase = GameState.Phase.PLAYING
		sling.set_enabled(not _ai_chat_open and turns.phase == TurnManager.Phase.AIMING)


func get_ai_snapshot() -> Dictionary:
	return GameSnapshot.capture(self)


func _on_ai_chat_toggled(opened: bool) -> void:
	_ai_chat_open = opened
	if opened:
		sling.set_enabled(false)
	elif GameState.current_phase == GameState.Phase.PLAYING:
		sling.set_enabled(turns.phase == TurnManager.Phase.AIMING)


func _on_ai_hint_requested(player_id: int, snapshot: Dictionary) -> void:
	var payload := snapshot if not snapshot.is_empty() else get_ai_snapshot()
	AIManager.ask("Give me a quick tactical tip for this level.", payload, player_id)


func _restart() -> void:
	if _transitioning:
		return
	_transitioning = true
	AIManager.cancel_pending()
	AIManager.clear_history()
	sling.set_enabled(false)
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()


func _next_level() -> void:
	if GameState.round_result != "victory":
		return
	var path := Campaign.next_level(GameState.current_level_path)
	if not path.is_empty():
		GameState.current_level_path = path
		_restart()


func _on_scene_change_requested(path: String) -> void:
	if _transitioning:
		return
	_transitioning = true
	AIManager.cancel_pending()
	AIManager.clear_history()
	get_tree().paused = false
	GameState.reset()
	get_tree().change_scene_to_file.call_deferred(path)
