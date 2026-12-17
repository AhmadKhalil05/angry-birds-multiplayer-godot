extends Node2D

const BirdScene = preload("res://scenes/game/slingshot/Bird.tscn")
const PracticeScene = preload("res://scenes/game/practice/PracticeRange.tscn")
const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const GameSnapshot = preload("res://scripts/ai/GameSnapshot.gd")
const Protocol = preload("res://scenes/game/network/MatchProtocol.gd")
const DuelStage = preload("res://scenes/game/network/DuelStage.gd")
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const Power = preload("res://scenes/game/network/DuelPower.gd")
var _solo_power: Node2D
var _solo_flock: Array = []
var _hand: Array = []
var _slot := -1
const Feedback = preload("res://scenes/ui/RoundFeedback.gd")
var _feedback: CanvasLayer

@onready var turns: TurnManager = $TurnManager
@onready var sling = $World/Slingshot
@onready var world: Node2D = $World
@onready var scenery: Node2D = $Scenery
var _duel_stage: CanvasLayer
var _arenas: Dictionary = {}
var _arena_max_health: Dictionary = {}
var level: Node2D
var active_bird: RigidBody2D
var _shot_token := 0
var _settling := false
const IDLE_HINT_SECONDS := 12.0

var _settle_time := 0.0
var _quiet_time := 0.0
var _total_targets := 0
var _transitioning := false
var _ai_chat_open := false
var _idle_hint_sent := false
var _greeting_sent := false
var _round_finished := false
var _prev_targets_for_shot := 0
var _idle_timer_node: Timer

# Online match state
var _online_config: Dictionary = {}
var _snapshot_revision := 0
var _body_registry: Dictionary = {} # stable_id (String) -> Node
var _next_starting_player_id := -1
var _remote_phase := "LOADING"
var _remote_turn_id := 0
var _remote_player_id := -1
var _online_menu_open := false
var _bird_target := Vector2.ZERO
var _bird_rotation := 0.0
var _expired_turn := -1


func _ready() -> void:
	_feedback = Feedback.new()
	add_child(_feedback)
	_feedback.configure(GameState.is_online)
	EventBus.scene_change_requested.connect(_on_scene_change_requested)
	EventBus.pause_toggled.connect(_on_pause_requested)
	EventBus.restart_requested.connect(_restart)
	EventBus.next_level_requested.connect(_next_level)
	EventBus.structure_destroyed.connect(_on_structure_destroyed)
	EventBus.level_cleared.connect(_on_level_cleared)
	EventBus.online_rematch_requested.connect(request_online_rematch)
	EventBus.ai_chat_toggled.connect(_on_ai_chat_toggled)
	EventBus.ai_hint_requested.connect(_on_ai_hint_requested)
	AIManager.reset_round_budget()
	AIManager.clear_history()
	turns.state_changed.connect(_on_turn_state)
	turns.turn_started.connect(_on_turn_started)
	turns.match_finished.connect(_on_match_finished)
	sling.launch_requested.connect(_launch_bird)
	sling.aim_changed.connect(_feedback.set_pull)
	sling.aim_changed.connect(_on_aim_changed)
	Preferences.assistant_settings_changed.connect(_on_assistant_settings_changed)
	EventBus.ai_chat_toggled.connect(_on_companion_chat_toggled)
	_idle_timer_node = Timer.new()
	_idle_timer_node.one_shot = true
	_idle_timer_node.wait_time = IDLE_HINT_SECONDS
	_idle_timer_node.timeout.connect(_on_idle_timeout)
	add_child(_idle_timer_node)
	$MultiplayerHUD.slot_chosen.connect(choose_bird)
	$MultiplayerHUD.view_requested.connect(func(overview: bool):
		if is_instance_valid(_duel_stage):
			sling.cancel_drag()
			_duel_stage.set_overview(overview)
			refresh_online_controls()
	)
	$MultiplayerHUD.menu_requested.connect(func(): EventBus.pause_toggled.emit(true))
	$MultiplayerResults.rematch_requested.connect(request_online_rematch)
	$MultiplayerResults.return_to_lobby_requested.connect(func(): MatchSession.return_to_lobby())
	$MultiplayerHUD.visible = GameState.is_online
	$MultiplayerResults.visible = GameState.is_online
	$ConnectionStatus.visible = GameState.is_online
	$HUD.visible = not GameState.is_online

	if GameState.is_online:
		MatchSession.attach_game.call_deferred(self)
		return

	# Explicit single-player initialization path
	NetworkManager.leave()
	var level_path := GameState.current_level_path
	if level_path.is_empty():
		level_path = Campaign.LEVELS[0]
	GameState.begin_single_player(level_path)
	_load_level(level_path)
	var level_number: int = Campaign.LEVELS.find(GameState.current_level_path)
	if level_number >= 0:
		scenery.set_biome(Campaign.BIOMES[level_number])
		_solo_flock = Campaign.flock(level_number, level.birds)
		if not _solo_flock.is_empty():
			_solo_power = Power.new()
			world.add_child(_solo_power)
			$HUD.flock = _solo_flock
	EventBus.level_loaded.emit(level_number + 1, Campaign.LEVELS.size(), str(level.get("title")) if level_number >= 0 else "Practice")
	_total_targets = remaining_targets()
	EventBus.targets_updated.emit(_total_targets, _total_targets)
	AudioManager.play_music("game")
	_round_finished = false
	AIManager.warm_up()
	turns.start_match([1], int(level.get("birds")) if level_number >= 0 else 3)
	_reset_idle_timer()
	if not GameState.is_online:
		_greeting_sent = false
		_request_round_greeting.call_deferred()


# ==============================================================================
# ONLINE MATCH CONTRACT API (Transport-agnostic gameplay controller)
# ==============================================================================

func begin_online_match(config: Dictionary) -> Error:
	if not Protocol.valid_config(config):
		return ERR_INVALID_PARAMETER
	var player_ids: Array = config["player_ids"]
	if player_ids.size() != 2:
		return ERR_INVALID_PARAMETER
	var starting_id := int(config["starting_player_id"])
	if not player_ids.has(starting_id):
		return ERR_INVALID_PARAMETER
	var birds_budget := int(config["birds_per_player"])
	if birds_budget <= 0:
		return ERR_INVALID_PARAMETER

	_online_config = config.duplicate(true)
	_snapshot_revision = 0
	_feedback.reset_round()
	_expired_turn = -1
	_remote_phase = "LOADING"
	_remote_player_id = -1
	_remote_turn_id = 0
	_online_menu_open = false
	_ai_chat_open = false
	AIManager.cancel_pending()
	AIManager.clear_history()
	AIManager.reset_round_budget()
	_settling = false
	_settle_time = 0.0
	_quiet_time = 0.0
	get_tree().paused = false

	# Determine next rematch starter (alternate between the two players)
	var other_id := int(player_ids[0]) if int(player_ids[1]) == starting_id else int(player_ids[1])
	_next_starting_player_id = other_id

	var match_seed := int(config.get("seed", 2043))
	_hand = Draft.deal(birds_budget, match_seed)
	_slot = -1
	$MultiplayerHUD.set_hand(_hand, -1)

	var local_id := _resolve_local_peer_id(player_ids)
	var host_flag := _resolve_is_host(player_ids, local_id)
	var level_path := str(config["level_path"])
	GameState.begin_online_session(str(config["match_id"]), level_path, player_ids, birds_budget, host_flag, local_id)
	for id in player_ids:
		GameState.players[id]["name"] = str(config.get("player_names", {}).get(id, NetworkManager.players.get(id, {}).get("name", "Player"))).left(16)
		GameState.players[id].cleared = false
		GameState.players[id].bird_bonus = 0
		GameState.players[id].spent = 0
	$HUD.hide()
	$GameOverScreen.hide()
	$MultiplayerHUD.show()
	$MultiplayerResults.show()
	$MultiplayerResults.hide_results()
	$MultiplayerHUD._local_id = local_id

	_clear_level()
	_load_online_arenas(level_path, player_ids, match_seed)
	_register_level_bodies()
	AIManager.warm_up()

	var level_number: int = Series.LEVELS.find(level_path)
	EventBus.level_loaded.emit(level_number + 1, Series.ROUNDS, str(level.get("title")) if level_number >= 0 else "Online Match")
	_total_targets = remaining_targets()
	EventBus.targets_updated.emit(_total_targets, _total_targets)
	AudioManager.play_music("game")

	turns.reset_match()
	if host_flag:
		var err := turns.start_match(player_ids, birds_budget, starting_id)
		if err != OK:
			return err
	else:
		EventBus.online_turn_changed.emit(-1, 0, "LOADING")

	EventBus.online_stats_updated.emit(GameState.players.duplicate(true))
	_round_finished = false
	_reset_idle_timer(false)
	_greeting_sent = false
	_request_round_greeting.call_deferred()
	return OK


func accept_online_shot(sender_id: int, request: Dictionary) -> Error:
	if not GameState.is_online:
		return ERR_UNAVAILABLE
	if not GameState.is_host:
		return ERR_UNAUTHORIZED
	if GameState.current_phase != GameState.Phase.PLAYING:
		return ERR_UNAVAILABLE
	if not Protocol.valid_shot(request) or request.match_id != GameState.match_id:
		return ERR_INVALID_PARAMETER
	var req_turn_id := int(request.get("turn_id", -1))
	if req_turn_id != turns.turn_id:
		return ERR_INVALID_PARAMETER
	if sender_id != turns.current_player_id:
		return ERR_UNAUTHORIZED
	if turns.phase != TurnManager.Phase.AIMING or not is_instance_valid(active_bird):
		return ERR_BUSY
	if _slot < 0: return ERR_BUSY
	if not request.has("pull") or not (request["pull"] is Vector2):
		return ERR_INVALID_PARAMETER

	var pull_vec: Vector2 = request["pull"]
	if pull_vec.length() < 8.0:
		return ERR_INVALID_PARAMETER

	var spent := int(GameState.players[sender_id].spent)
	var slot := int(request.get("slot", Draft.first(_hand.size(), spent)))
	if not Draft.available(_hand.size(), spent, slot): return ERR_INVALID_PARAMETER
	_equip(slot)
	sling.set_enabled(true)
	sling.aim_at(pull_vec)
	var velocity: Vector2 = sling.get_launch_velocity()
	return _execute_launch(sender_id, velocity)


func capture_online_snapshot() -> Dictionary:
	if not GameState.is_online or not GameState.is_host:
		return {}
	_snapshot_revision += 1
	var phase_str := "AIMING"
	if GameState.current_phase == GameState.Phase.GAME_OVER or turns.phase == TurnManager.Phase.FINISHED:
		phase_str = "FINISHED"
	elif turns.phase == TurnManager.Phase.RESOLVING or _settling:
		phase_str = "RESOLVING"

	var players_map: Dictionary = {}
	for pid in GameState.players:
		var health := 0.0
		for body in _arenas[pid].level.get_children():
			if body.is_in_group("level_target") and body.alive:
				health += maxf(0.0, float(body.health))
		GameState.players[pid].fortress = clampi(roundi(100.0 * health / maxf(1.0, _arena_max_health[pid])), 0, 100)
		GameState.players[pid].pigs_left = _arenas[pid].level.get_remaining_targets()
		players_map[pid] = {
			"name": str(GameState.players[pid].get("name", "Player %d" % pid)),
			"score": int(GameState.players[pid].get("score", 0)),
			"birds_left": int(GameState.players[pid].get("birds_left", 0)),
			"spent": GameState.players[pid].spent,
			"fortress": GameState.players[pid].fortress,
			"pigs_left": GameState.players[pid].pigs_left,
			"cleared": bool(GameState.players[pid].get("cleared", false)),
			"bird_bonus": int(GameState.players[pid].get("bird_bonus", 0)),
		}
	EventBus.online_stats_updated.emit(GameState.players.duplicate(true))
	var time_left := MatchSession.turn_clock.milliseconds(turns.turn_id) if phase_str == "AIMING" else 0
	EventBus.online_clock_updated.emit(time_left, _expired_turn == turns.turn_id)

	var bodies_list: Array = []
	for stable_id in _body_registry:
		var body = _body_registry[stable_id]
		if is_instance_valid(body) and not body.is_queued_for_deletion():
			var is_alive := bool(body.get("alive")) if "alive" in body else true
			var hp := maxf(0.0, float(body.get("health"))) if "health" in body else 0.0
			var owner_id := int(body.get_damage_owner()) if body.has_method("get_damage_owner") else turns.current_player_id
			var lin_vel: Vector2 = body.linear_velocity if body is RigidBody2D else Vector2.ZERO
			var ang_vel: float = body.angular_velocity if body is RigidBody2D else 0.0
			bodies_list.append({
				"id": stable_id,
				"kind": str(body.get("kind")) if "kind" in body else "body",
				"position": body.global_position,
				"rotation": body.rotation,
				"motion": {
					"linear_velocity": lin_vel,
					"angular_velocity": ang_vel,
				},
				"health": hp,
				"alive": is_alive,
				"ownership": owner_id,
			})
		else:
			bodies_list.append({
				"id": stable_id,
				"alive": false,
				"health": 0.0,
			})

	if _slot >= 0 and is_instance_valid(active_bird) and not active_bird.is_queued_for_deletion():
		bodies_list.append({
			"id": "active_bird",
			"slot": _slot,
			"kind": "bird",
			"position": active_bird.global_position,
			"rotation": active_bird.rotation,
			"motion": {
				"linear_velocity": active_bird.linear_velocity,
				"angular_velocity": active_bird.angular_velocity,
			},
			"health": 100.0,
			"alive": true,
			"ownership": int(active_bird.player_id),
		})

	return {
		"match_id": GameState.match_id,
		"revision": _snapshot_revision,
		"level_path": GameState.current_level_path,
		"phase": phase_str,
		"current_player_id": turns.current_player_id,
		"turn_id": turns.turn_id,
		"players": players_map,
		"bodies": bodies_list,
		"effect": _arenas[turns.current_player_id].power.snapshot() if phase_str == "RESOLVING" and _arenas.has(turns.current_player_id) else {},
		"time_left_ms": time_left,
		"turn_expired": _expired_turn == turns.turn_id,
	}


func apply_online_snapshot(snapshot: Dictionary) -> Error:
	if not GameState.is_online or GameState.is_host:
		return ERR_UNAUTHORIZED
	if not Protocol.valid_snapshot(snapshot, _online_config):
		return ERR_INVALID_PARAMETER
	var incoming_rev := int(snapshot["revision"])
	if incoming_rev <= _snapshot_revision:
		return ERR_SKIP
	_snapshot_revision = incoming_rev
	var previous_turn := _remote_turn_id
	var was_my_shot := _remote_phase == "RESOLVING" and _remote_player_id == GameState.local_peer_id
	var before_targets := _get_local_remaining_targets()
	_remote_turn_id = int(snapshot.turn_id)
	_remote_phase = str(snapshot.phase)
	_remote_player_id = int(snapshot.current_player_id)

	var level_path := str(snapshot["level_path"])
	if not is_instance_valid(level) or GameState.current_level_path != level_path:
		GameState.current_level_path = level_path
		_clear_level()
		_load_online_arenas(level_path, _online_config.player_ids, int(_online_config.get("seed", 2043)))
		_register_level_bodies()
		_total_targets = remaining_targets()

	GameState.is_online = true
	GameState.match_id = str(snapshot["match_id"])

	# Sync players stats
	var snap_players: Dictionary = snapshot["players"]
	for pid in snap_players:
		var p_data: Dictionary = snap_players[pid]
		var id := int(pid)
		GameState.register_player(id, str(p_data.get("name", "Player %d" % id)), int(p_data.get("birds_left", 0)))
		var new_score := int(p_data.get("score", 0))
		if int(GameState.players[id]["score"]) != new_score:
			GameState.players[id]["score"] = new_score
			EventBus.score_updated.emit(id, new_score)
		EventBus.birds_left_updated.emit(id, int(p_data.get("birds_left", 0)))
		GameState.players[id].spent = int(p_data.get("spent", 0))
		GameState.players[id].fortress = int(p_data.get("fortress", 100))
		GameState.players[id].pigs_left = int(p_data.get("pigs_left", 0))
		GameState.players[id].cleared = bool(p_data.get("cleared", false))
		GameState.players[id].bird_bonus = int(p_data.get("bird_bonus", 0))

	EventBus.online_stats_updated.emit(GameState.players.duplicate(true))

	# Sync bodies presentation (client does not simulate damage/scoring)
	var active_bird_state: Dictionary = {}
	for entry in snapshot["bodies"]:
		if not (entry is Dictionary) or not entry.has("id"):
			continue
		var sid := str(entry["id"])
		if sid == "active_bird":
			active_bird_state = entry
			continue
		if _body_registry.has(sid):
			var body = _body_registry[sid]
			if is_instance_valid(body) and not body.is_queued_for_deletion():
				if body.has_method("apply_network_state"):
					body.apply_network_state(entry, _remote_phase == "RESOLVING")

	var effect: Dictionary = snapshot.get("effect", {})
	for id in _arenas:
		_arenas[id].power.present(effect if id == effect.get("owner", -1) else {}, _remote_turn_id)

	# Sync active bird visual presentation on client
	if not active_bird_state.is_empty() and bool(active_bird_state.get("alive", false)):
		_select_online_arena(int(active_bird_state.ownership))
		if not is_instance_valid(active_bird):
			active_bird = BirdScene.instantiate()
			world.add_child(active_bird)
			active_bird.collision_layer = 0
			active_bird.collision_mask = 0
			active_bird.set_physics_process(false)
		active_bird.freeze = true
		active_bird.network_moving = _remote_phase == "RESOLVING"
		active_bird.player_id = int(active_bird_state.ownership)
		if active_bird.get_parent() != world:
			active_bird.detach_trail()
			active_bird.reparent(world, false)
		var local_choice := _remote_phase == "AIMING" and _remote_player_id == GameState.local_peer_id and previous_turn == _remote_turn_id and Draft.available(_hand.size(), GameState.players[_remote_player_id].spent, _slot)
		_equip(_slot if local_choice else int(active_bird_state.get("slot", 0)))
		if active_bird.network_moving: active_bird.start_trail()
		_bird_target = active_bird_state.position
		_bird_rotation = float(active_bird_state.rotation)
		var held_locally: bool = _remote_phase == "AIMING" and _remote_player_id == GameState.local_peer_id and sling.current_bird == active_bird
		if not held_locally and (_remote_phase != "RESOLVING" or previous_turn != _remote_turn_id):
			active_bird.global_position = _bird_target
			active_bird.rotation = _bird_rotation
	elif is_instance_valid(active_bird) and not GameState.is_host:
		active_bird.queue_free()
		active_bird = null

	var phase_str := str(snapshot["phase"])
	var current_pid := int(snapshot["current_player_id"])
	var snap_turn_id := int(snapshot["turn_id"])

	EventBus.targets_updated.emit(remaining_targets(), _total_targets)
	EventBus.online_turn_changed.emit(current_pid, snap_turn_id, phase_str)
	EventBus.online_clock_updated.emit(int(snapshot.get("time_left_ms", 60000)), bool(snapshot.get("turn_expired", false)))
	if phase_str != "AIMING" or current_pid != GameState.local_peer_id:
		sling.current_bird = null

	refresh_online_controls()
	scenery.set_queue(0)
	if _remote_phase == "RESOLVING" and _remote_player_id == GameState.local_peer_id and not was_my_shot:
		_prev_targets_for_shot = before_targets
	if was_my_shot and phase_str == "AIMING" and _get_local_remaining_targets() > 0:
		_trigger_shot_settled(GameState.local_peer_id)

	if phase_str == "FINISHED" and GameState.current_phase != GameState.Phase.GAME_OVER:
		_finalize_online_results()

	return OK


func request_online_rematch() -> Error:
	if MatchSession.is_active():
		return MatchSession.request_rematch()
	if not GameState.is_online or _online_config.is_empty():
		return ERR_UNAVAILABLE
	var next_config := _online_config.duplicate(true)
	if _next_starting_player_id != -1:
		next_config["starting_player_id"] = _next_starting_player_id
	next_config["seed"] = int(next_config.get("seed", 2043)) + 1
	return begin_online_match(next_config)


# ==============================================================================
# LEVEL & BODY REGISTRY HELPERS
# ==============================================================================

func _clear_level() -> void:
	_body_registry.clear()
	if is_instance_valid(active_bird):
		active_bird.freeze = true
		active_bird.get_parent().remove_child(active_bird)
		active_bird.queue_free()
		active_bird = null
	if is_instance_valid(_duel_stage):
		_duel_stage.get_parent().remove_child(_duel_stage)
		_duel_stage.queue_free()
		_duel_stage = null
		_arenas.clear()
		_arena_max_health.clear()
		level = null
		world = $World
		scenery = $Scenery
		sling = $World/Slingshot
	if is_instance_valid(level):
		level.get_parent().remove_child(level)
		level.queue_free()
		level = null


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


func _load_online_arenas(path: String, ids: Array, match_seed: int) -> void:
	$World.hide()
	$Scenery.hide()
	_duel_stage = DuelStage.new()
	add_child(_duel_stage)
	_duel_stage.layout_changed.connect($MultiplayerHUD.set_arena_ratio)
	_duel_stage.view_ready.connect(refresh_online_controls)
	for index in range(ids.size()):
		var id: int = ids[index]
		var arena: Dictionary = _duel_stage.create_arena($World/Ground, index == 1)
		var layout := (load(path) as PackedScene).instantiate()
		layout.duel_player_id = id
		arena.world.add_child(layout)
		layout._random.seed = match_seed
		arena.level = layout
		arena.scenery.set_biome(Series.LEVELS.find(path))
		arena.power = Power.new()
		arena.world.add_child(arena.power)
		arena.sling.launch_requested.connect(_launch_bird)
		arena.sling.aim_changed.connect(_feedback.set_pull)
		arena.sling.aim_changed.connect(_on_aim_changed)
		_arenas[id] = arena
		var maximum := 0.0
		for body in layout.get_children():
			if body.is_in_group("level_target"):
				maximum += float(body.maximum_health)
		_arena_max_health[id] = maximum
		_duel_stage.frame_level(index, layout)
	_select_online_arena(int(_online_config.starting_player_id))
	_duel_stage.set_overview($MultiplayerHUD._overview)


func _select_online_arena(player_id: int) -> void:
	if not _arenas.has(player_id):
		return
	var previous = sling
	var arena: Dictionary = _arenas[player_id]
	level = arena.level
	world = arena.world
	scenery = arena.scenery
	sling = arena.sling
	if previous != sling:
		previous.set_enabled(false)
		previous.current_bird = null
	_duel_stage.focus_player(_online_config.player_ids.find(player_id))


func _equip(slot: int) -> void:
	if slot < 0 or slot >= _hand.size() or not is_instance_valid(active_bird): return
	_slot = slot
	active_bird.equip(_hand[slot])
	$MultiplayerHUD.set_hand(_hand, slot, active_bird.player_id)
	_feedback.set_card(Draft.NAMES[_hand[slot]], Draft.HINTS[_hand[slot]])


func choose_bird(slot: int) -> void:
	if not GameState.is_online or not _can_local_aim() or sling.is_dragging or not is_instance_valid(active_bird): return
	if not Draft.available(_hand.size(), GameState.players[GameState.local_peer_id].spent, slot): return
	if slot == _slot: return
	AudioManager.play_sound("click")
	_equip(slot)
	sling.queue_redraw()
	if not GameState.is_host: MatchSession.preview_card(_remote_turn_id, slot)


# A preview never spends a card. The launch still validates its own slot independently.
func preview_online_card(sender: int, match_id: String, token: int, slot: int) -> bool:
	if not GameState.is_online or not GameState.is_host or GameState.match_id != match_id: return false
	if GameState.current_phase != GameState.Phase.PLAYING or turns.turn_id != token or not turns.can_launch(sender): return false
	if _slot < 0 or not is_instance_valid(active_bird) or active_bird.player_id != sender: return false
	if not Draft.available(_hand.size(), GameState.players[sender].spent, slot): return false
	if slot != _slot: _equip(slot)
	return true


func available_cards(id: int) -> Array:
	var cards := []
	var spent := int(GameState.players.get(id, {}).get("spent", 0))
	for slot in range(_hand.size()):
		if Draft.available(_hand.size(), spent, slot):
			cards.append("%d %s" % [slot + 1, Draft.NAMES[_hand[slot]]])
	return cards


func get_player_arena(player_id: int) -> Node:
	return _arenas[player_id].level if _arenas.has(player_id) else level


func _register_level_bodies() -> void:
	_body_registry.clear()
	if not _arenas.is_empty():
		for arena_index in range(_online_config.player_ids.size()):
			var id: int = _online_config.player_ids[arena_index]
			_register_bodies(_arenas[id].level, "arena%d/" % arena_index, id)
		return
	if not is_instance_valid(level):
		return
	_register_bodies(level, "", 1)


func _register_bodies(layout: Node, prefix: String, owner_id: int) -> void:
	var idx := 0
	for child in layout.get_children():
		if child.is_in_group("level_body") or child.is_in_group("level_target"):
			var stable_id := prefix + "%s_%d" % [child.name, idx]
			_body_registry[stable_id] = child
			child.set_damage_owner(owner_id)
			if GameState.is_online and not GameState.is_host and child.has_method("set_network_puppet"):
				child.set_network_puppet(true)
			idx += 1


func _assign_damage_owner_to_level(owner_id: int) -> void:
	for stable_id in _body_registry:
		var body = _body_registry[stable_id]
		if is_instance_valid(body) and body.has_method("set_damage_owner") and (not _arenas.has(owner_id) or _arenas[owner_id].level.is_ancestor_of(body)):
			body.set_damage_owner(owner_id)


func _resolve_local_peer_id(player_ids: Array) -> int:
	if NetworkManager.has_session():
		var uid := multiplayer.get_unique_id()
		if player_ids.has(uid):
			return uid
	if GameState.local_peer_id != 0 and player_ids.has(GameState.local_peer_id):
		return GameState.local_peer_id
	return int(player_ids[0])


func _resolve_is_host(player_ids: Array, local_id: int) -> bool:
	if NetworkManager.has_session():
		return multiplayer.is_server()
	return local_id == int(player_ids[0])


func remaining_targets() -> int:
	if not _arenas.is_empty():
		var total := 0
		for arena in _arenas.values():
			total += arena.level.get_remaining_targets()
		return total
	if is_instance_valid(level) and level.has_method("get_remaining_targets"):
		return int(level.get_remaining_targets())
	var count := 0
	for target in get_tree().get_nodes_in_group("level_target"):
		if is_instance_valid(level) and level.is_ancestor_of(target) and not target.is_queued_for_deletion():
			count += 1
	return count


# ==============================================================================
# TURN & SHOT EXECUTION
# ==============================================================================

func _on_turn_started(player_id: int, token: int) -> void:
	if GameState.is_online and not GameState.is_host:
		return
	if GameState.is_online:
		_slot = -1
		EventBus.online_turn_changed.emit(player_id, token, "AIMING")
	_spawn_bird.call_deferred(token, player_id)


func _spawn_bird(token: int, player_id: int = 1) -> void:
	if _transitioning or token != turns.turn_id or turns.phase != TurnManager.Phase.AIMING:
		return
	if GameState.is_online:
		_select_online_arena(player_id)
	if is_instance_valid(active_bird):
		active_bird.queue_free()
	active_bird = BirdScene.instantiate()
	active_bird.player_id = player_id
	world.add_child(active_bird)
	active_bird.stopped.connect(_on_bird_stopped.bind(token))
	if _solo_power != null:
		_solo_power.reset()
		active_bird.equip(_solo_flock[_solo_flock.size() - turns.get_birds_left(1)])
	if GameState.is_online:
		for arena in _arenas.values(): arena.power.reset()
		_equip(Draft.first(_hand.size(), GameState.players[player_id].spent))
		active_bird.structure_hit.connect(_assign_damage_owner_to_level)
	sling.set_bird(active_bird)
	
	var can_control := not _ai_chat_open
	if GameState.is_online:
		can_control = _can_local_aim()
	sling.set_enabled(can_control)
	_feedback.set_aiming(can_control)
	$HUD.show_launch_hint(turns.turn_number == 1 and can_control)
	_reset_idle_timer(can_control)

func _launch_bird(velocity: Vector2) -> void:
	if GameState.current_phase != GameState.Phase.PLAYING or not is_instance_valid(active_bird):
		return
	var shooter_id := turns.current_player_id if GameState.is_online else 1
	if GameState.is_online:
		var request := {"match_id": GameState.match_id, "turn_id": turns.turn_id if GameState.is_host else _remote_turn_id, "slot": _slot, "pull": -velocity / sling.launch_power}
		var error := MatchSession.submit_shot(request)
		if error == OK and not GameState.is_host:
			sling.current_bird = null
			sling.set_enabled(false)
		return
	_execute_launch(shooter_id, velocity)


func _execute_launch(shooter_id: int, velocity: Vector2) -> Error:
	_prev_targets_for_shot = _arenas[shooter_id].level.get_remaining_targets() if (GameState.is_online and _arenas.has(shooter_id) and is_instance_valid(_arenas[shooter_id].level)) else remaining_targets()
	_stop_idle_timer()
	var token := turns.turn_id
	var err := turns.try_launch(shooter_id, token)
	if err != OK:
		return err
	_shot_token = token
	_settling = false
	if GameState.is_online:
		GameState.players[shooter_id].spent |= 1 << _slot
		if _expired_turn != token:
			_arenas[shooter_id].power.begin(active_bird, level, token)
		EventBus.online_turn_changed.emit(shooter_id, token, "RESOLVING")
	if _solo_power != null:
		# A last-chance Nova has a wider blast in the campaign only.
		_solo_power.nova_radius = 248.0 if turns.get_birds_left(1) == 0 else 172.0
		_solo_power.begin(active_bird, level, token)
	active_bird.player_id = shooter_id
	sling.current_bird = null
	sling.set_enabled(false)
	active_bird.launch(velocity)
	_feedback.set_aiming(false)
	$HUD.show_launch_hint(false)
	AudioManager.play_sound("launch")
	EventBus.bird_launched.emit(shooter_id, velocity)
	return OK


func expire_online_turn(token: int) -> Error:
	if not GameState.is_online or not GameState.is_host:
		return ERR_UNAUTHORIZED
	if GameState.current_phase != GameState.Phase.PLAYING or token != turns.turn_id or turns.phase != TurnManager.Phase.AIMING or not is_instance_valid(active_bird):
		return ERR_UNAVAILABLE
	_expired_turn = token
	_equip(Draft.first(_hand.size(), GameState.players[turns.current_player_id].spent))
	sling.cancel_drag()
	return _execute_launch(turns.current_player_id, Vector2.ZERO)


func _on_bird_stopped(token: int) -> void:
	if token != turns.turn_id or turns.phase != TurnManager.Phase.RESOLVING:
		return
	_settling = true
	_settle_time = 0.0
	_quiet_time = 0.0


func _physics_process(delta: float) -> void:
	if not _settling or GameState.current_phase != GameState.Phase.PLAYING:
		return
	if GameState.is_online and not GameState.is_host:
		return
	_settle_time += delta
	_quiet_time = _quiet_time + delta if _level_is_settled() else 0.0
	if _quiet_time >= 0.6 or _settle_time > 6.0:
		_settling = false
		var active_pid := turns.current_player_id if GameState.is_online else 1
		if GameState.is_online:
			var cleared: bool = _arenas[active_pid].level.get_remaining_targets() == 0
			if cleared and not GameState.players[active_pid].cleared:
				GameState.players[active_pid].cleared = true
				GameState.players[active_pid].spent = (1 << _hand.size()) - 1
				var bonus := turns.get_birds_left(active_pid) * 500
				GameState.players[active_pid].bird_bonus = bonus
				GameState.add_score(active_pid, bonus)
			turns.resolve_shot(active_pid, _shot_token, cleared)
			if not _round_finished and not cleared and active_pid == _get_ai_player_id():
				_trigger_shot_settled(active_pid)
		elif remaining_targets() == 0:
			_finish_round.call_deferred(true)
		else:
			turns.resolve_shot(active_pid, _shot_token)
			if not _round_finished and turns.get_birds_left(active_pid) > 0:
				_trigger_shot_settled(active_pid)


func _level_is_settled() -> bool:
	if _solo_power != null and _solo_power.is_busy(): return false
	if not _arenas.is_empty():
		for arena in _arenas.values():
			if arena.power.is_busy() or not arena.level.is_settled(): return false
		return true
	if is_instance_valid(level) and level.has_method("is_settled"):
		return bool(level.is_settled())
	for body in get_tree().get_nodes_in_group("level_body"):
		if is_instance_valid(level) and level.is_ancestor_of(body) and body is RigidBody2D:
			if body.linear_velocity.length() > 20.0 or absf(body.angular_velocity) > 0.2:
				return false
	return true


func _on_turn_state(snapshot: Dictionary) -> void:
	var birds_map: Dictionary = snapshot["birds_left"]
	for pid in birds_map:
		var id := int(pid)
		var b_count := int(birds_map[pid])
		if GameState.players.has(id):
			GameState.players[id]["birds_left"] = b_count
		EventBus.birds_left_updated.emit(id, b_count)

	if GameState.is_online:
		EventBus.online_stats_updated.emit(GameState.players.duplicate(true))
		scenery.set_queue(0)
	else:
		var birds := int(birds_map.get(1, 0))
		var waiting := maxi(0, birds - (1 if snapshot["phase"] == TurnManager.Phase.AIMING else 0))
		$Scenery.queue_kinds = _solo_flock.slice(_solo_flock.size() - waiting) if not _solo_flock.is_empty() else []
		$Scenery.set_queue(waiting)


func _on_structure_destroyed(_kind: String, points: int, player_id: int) -> void:
	if GameState.current_phase != GameState.Phase.PLAYING:
		return
	if GameState.is_online:
		if not GameState.is_host:
			return
		var credited_id := player_id
		if GameState.players.has(credited_id):
			GameState.add_score(credited_id, maxi(0, points))
			EventBus.online_stats_updated.emit(GameState.players.duplicate(true))
		_check_targets.call_deferred()
	else:
		if player_id != 1:
			return
		GameState.add_score(1, maxi(0, points))
		_check_targets.call_deferred()


func _check_targets() -> void:
	if GameState.current_phase != GameState.Phase.PLAYING:
		return
	var count := remaining_targets()
	EventBus.targets_updated.emit(count, _total_targets)
	if count == 0 and not GameState.is_online:
		_finish_round(true)


func _on_level_cleared(player_id: int) -> void:
	if GameState.is_online:
		return # Completion and unused-bird rewards are committed after the shot settles.
	elif player_id == 1:
		_finish_round(true)


func _on_match_finished(reason: String) -> void:
	if reason == "birds_exhausted" or reason == "no_players":
		_finish_round(remaining_targets() == 0)


func _finish_round(won: bool) -> void:
	if GameState.current_phase != GameState.Phase.PLAYING:
		return
	_feedback.set_aiming(false)

	if GameState.is_online:
		sling.set_enabled(false)
		_feedback.set_aiming(false)
		_settling = false
		$HUD.show_launch_hint(false)
		if turns.phase == TurnManager.Phase.AIMING or turns.phase == TurnManager.Phase.RESOLVING:
			turns.finish_match("level_cleared" if won else "birds_exhausted")
		_finalize_online_results()
		return

	# Single-player round completion (preserves unused-bird bonus and CampaignProgress)
	GameState.current_phase = GameState.Phase.GAME_OVER
	GameState.round_result = "victory" if won else "defeat"
	var birds := turns.get_birds_left(1)
	GameState.stars = mini(3, 1 + birds) if won else 0
	if won:
		GameState.add_score(1, birds * 500)
		if Campaign.LEVELS.has(GameState.current_level_path):
			CampaignProgress.record_victory(GameState.current_level_path, int(GameState.players[1]["score"]), GameState.stars)
	_round_finished = true
	_stop_idle_timer()
	sling.set_enabled(false)
	_settling = false
	if _ai_chat_open:
		EventBus.ai_chat_toggled.emit(false)
	$HUD.show_launch_hint(false)
	turns.finish_match("level_cleared" if won else "birds_exhausted")
	EventBus.game_over_triggered.emit(1 if won else -1, {1: GameState.players[1]["score"]})
	_trigger_companion_event("round_won" if won else "round_lost", {
		"won": won,
		"score": GameState.players[1]["score"],
		"targets_remaining": remaining_targets(),
	}, 1)
	get_tree().paused = true


func _finalize_online_results() -> void:
	if GameState.current_phase == GameState.Phase.GAME_OVER:
		return
	if _ai_chat_open:
		EventBus.ai_chat_toggled.emit(false)
	EventBus.pause_toggled.emit(false)
	GameState.current_phase = GameState.Phase.GAME_OVER
	stop_online_match()
	var winner_id := GameState.get_winner()
	var is_draw := (winner_id == -1)
	var scores_map: Dictionary = {}
	for pid in GameState.players:
		scores_map[pid] = int(GameState.players[pid]["score"])
	if GameState.is_host:
		MatchSession.record_round(scores_map)
	if is_draw:
		GameState.round_result = "draw"
	else:
		GameState.round_result = "victory" if winner_id == GameState.local_peer_id else "defeat"
	_round_finished = true
	_stop_idle_timer()
	EventBus.online_turn_changed.emit(-1, turns.turn_id if GameState.is_host else _remote_turn_id, "FINISHED")
	EventBus.online_match_finished.emit(winner_id, is_draw, scores_map)
	EventBus.game_over_triggered.emit(winner_id, scores_map)
	var local_pid := _get_ai_player_id()
	var local_won := (not is_draw) and winner_id == local_pid
	var outcome := "round_won" if local_won else "round_lost"
	_trigger_companion_event("round_draw" if is_draw else outcome, {
		"won": local_won,
		"draw": is_draw,
		"winner_id": winner_id,
		"score": int(scores_map.get(local_pid, 0)),
	}, local_pid)


# ==============================================================================
# PAUSE & SCENE NAVIGATION
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_online and event is InputEventKey and event.pressed and not event.echo and _can_local_aim():
		if event.keycode >= KEY_1 and event.keycode <= KEY_7:
			choose_bird(event.keycode - KEY_1)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_pause") and not event.is_echo() and GameState.current_phase == GameState.Phase.PLAYING:
		get_viewport().set_input_as_handled()
		EventBus.pause_toggled.emit(true)
	elif event.is_action_pressed("ai_chat_toggle") and not event.is_echo() and GameState.current_phase == GameState.Phase.PLAYING:
		get_viewport().set_input_as_handled()
		EventBus.ai_chat_toggled.emit(not _ai_chat_open)


func _on_pause_requested(paused: bool) -> void:
	if GameState.is_online:
		_online_menu_open = paused
		refresh_online_controls()
		return
	if paused and GameState.current_phase == GameState.Phase.PLAYING:
		if _ai_chat_open:
			EventBus.ai_chat_toggled.emit(false)
		GameState.current_phase = GameState.Phase.PAUSED
		sling.set_enabled(false)
		_feedback.set_aiming(false)
		get_tree().paused = true
	elif not paused and GameState.current_phase == GameState.Phase.PAUSED:
		get_tree().paused = false
		GameState.current_phase = GameState.Phase.PLAYING
		sling.set_enabled(not _ai_chat_open and turns.phase == TurnManager.Phase.AIMING)
		_feedback.set_aiming(not _ai_chat_open and turns.phase == TurnManager.Phase.AIMING)


func _get_ai_player_id() -> int:
	return GameState.local_peer_id if GameState.is_online else 1


func _get_local_sling() -> Node:
	if GameState.is_online:
		var pid := GameState.local_peer_id
		if _arenas.has(pid):
			return _arenas[pid].sling
	return sling


func _get_local_remaining_targets() -> int:
	if GameState.is_online:
		var pid := GameState.local_peer_id
		if _arenas.has(pid) and is_instance_valid(_arenas[pid].level):
			return _arenas[pid].level.get_remaining_targets()
	return remaining_targets()


func _stop_idle_timer() -> void:
	if is_instance_valid(_idle_timer_node):
		_idle_timer_node.stop()


func _reset_idle_timer(can_aim: bool = true) -> void:
	_idle_hint_sent = false
	if not is_instance_valid(_idle_timer_node):
		return
	if can_aim and not _round_finished and not _transitioning and not _settling and not _ai_chat_open and not Preferences.assistant_muted:
		_idle_timer_node.start(IDLE_HINT_SECONDS)
	else:
		_idle_timer_node.stop()


func _on_aim_changed(pull: Vector2) -> void:
	if is_instance_valid(active_bird): active_bird.aiming = pull.length_squared() > 4.0
	if pull.length_squared() > 4.0:
		_idle_hint_sent = false
		_stop_idle_timer()
	else:
		var local_sling := _get_local_sling()
		_reset_idle_timer(is_instance_valid(local_sling) and bool(local_sling.get("enabled")))


func _on_companion_chat_toggled(opened: bool) -> void:
	if opened:
		_stop_idle_timer()
	else:
		var local_sling := _get_local_sling()
		_reset_idle_timer(is_instance_valid(local_sling) and bool(local_sling.get("enabled")))


func _on_assistant_settings_changed() -> void:
	get_tree().call_group("slingshot_birds", "apply_bird_appearance")
	if not GameState.is_online: $Scenery.queue_redraw()
	if Preferences.assistant_muted:
		_stop_idle_timer()
	else:
		var local_sling := _get_local_sling()
		_reset_idle_timer(is_instance_valid(local_sling) and bool(local_sling.get("enabled")))


func _request_round_greeting() -> void:
	if _greeting_sent or _round_finished or Preferences.assistant_muted:
		return
	_greeting_sent = true
	AIManager.request_greeting(get_ai_snapshot(), _get_ai_player_id())


func _coach_birds_left(pid: int) -> int:
	if GameState.is_online:
		return int(GameState.players.get(pid, {}).get("birds_left", 0))
	return turns.get_birds_left(pid)


func _trigger_shot_settled(shooter_id: int) -> void:
	var remaining_now := _get_local_remaining_targets()
	var knocked := maxi(0, _prev_targets_for_shot - remaining_now)
	_trigger_companion_event("shot_settled", {
		"pigs_knocked_this_shot": knocked,
		"targets_remaining": remaining_now,
		"birds_left": _coach_birds_left(shooter_id),
	}, shooter_id)


func _trigger_companion_event(event_name: String, details: Dictionary, player_id: int = -1) -> void:
	if Preferences.assistant_muted:
		return
	var pid := player_id if player_id > 0 else _get_ai_player_id()
	AIManager.trigger_event(event_name, details, get_ai_snapshot(), pid)


func _on_idle_timeout() -> void:
	if _round_finished or _transitioning or _settling or _ai_chat_open or Preferences.assistant_muted or _idle_hint_sent:
		return
	var local_sling := _get_local_sling()
	if not is_instance_valid(local_sling) or not bool(local_sling.get("enabled")) or bool(local_sling.get("is_dragging")):
		return
	if not is_instance_valid(active_bird):
		return
	_idle_hint_sent = true
	var pid := _get_ai_player_id()
	_trigger_companion_event("player_idle", {
		"idle_seconds": int(IDLE_HINT_SECONDS),
		"birds_left": _coach_birds_left(pid),
		"targets_remaining": _get_local_remaining_targets(),
	}, pid)


func get_ai_snapshot() -> Dictionary:
	return GameSnapshot.capture(self)


func _on_ai_chat_toggled(opened: bool) -> void:
	_ai_chat_open = opened
	if opened:
		sling.set_enabled(false)
		_feedback.set_aiming(false)
	elif GameState.current_phase == GameState.Phase.PLAYING:
		if GameState.is_online:
			refresh_online_controls()
		else:
			sling.set_enabled(turns.phase == TurnManager.Phase.AIMING)
			_feedback.set_aiming(turns.phase == TurnManager.Phase.AIMING)


func _on_ai_hint_requested(player_id: int, snapshot: Dictionary) -> void:
	var payload := snapshot if not snapshot.is_empty() else get_ai_snapshot()
	AIManager.ask("Give me a quick tactical tip for this level.", payload, player_id)


func _restart() -> void:
	if _transitioning:
		return
	if GameState.is_online:
		request_online_rematch()
		return
	_transitioning = true
	AIManager.cancel_pending()
	AIManager.clear_history()
	sling.set_enabled(false)
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()


func _next_level() -> void:
	if GameState.is_online or GameState.round_result != "victory":
		return
	var path := Campaign.next_level(GameState.current_level_path)
	if not path.is_empty():
		GameState.current_level_path = path
		_restart()


func _on_scene_change_requested(path: String) -> void:
	if _transitioning:
		return
	_transitioning = true
	var was_online := GameState.is_online
	AIManager.cancel_pending()
	AIManager.clear_history()
	get_tree().paused = false
	if was_online and path == "res://scenes/ui/Lobby.tscn":
		MatchSession.return_to_lobby()
		return
	GameState.reset()
	if was_online:
		EventBus.online_session_exited.emit("user_exit")
	get_tree().change_scene_to_file.call_deferred(path)


func _can_local_aim() -> bool:
	if _transitioning or _ai_chat_open or _online_menu_open or GameState.current_phase != GameState.Phase.PLAYING:
		return false
	if is_instance_valid(_duel_stage) and not _duel_stage.input_ready:
		return false
	if MatchSession.config.get("match_id") == GameState.match_id:
		if MatchSession.state != MatchSession.State.PLAYING or MatchSession.pending_shot:
			return false
	if GameState.is_host:
		return turns.phase == TurnManager.Phase.AIMING and turns.current_player_id == GameState.local_peer_id
	return _remote_phase == "AIMING" and _remote_player_id == GameState.local_peer_id


func refresh_online_controls() -> void:
	var enabled := _can_local_aim() and is_instance_valid(active_bird)
	# Guest snapshots arrive continuously. Only a new turn or control change resets idle time.
	var bird_changed: bool = enabled and sling.current_bird != active_bird
	var controls_changed: bool = sling.enabled != enabled
	if bird_changed:
		sling.set_bird(active_bird)
	if controls_changed:
		sling.set_enabled(enabled)
	_feedback.set_aiming(enabled)
	if controls_changed or bird_changed:
		_reset_idle_timer(enabled)


func stop_online_match() -> void:
	for arena in _arenas.values(): arena.power.reset()
	AIManager.cancel_pending()
	EventBus.pause_toggled.emit(false)
	if _ai_chat_open:
		EventBus.ai_chat_toggled.emit(false)
	GameState.current_phase = GameState.Phase.GAME_OVER
	_settling = false
	sling.set_enabled(false)
	_feedback.set_aiming(false)
	for body in _body_registry.values():
		if is_instance_valid(body):
			body.freeze = true
			body.set_physics_process(false)
	if is_instance_valid(active_bird):
		active_bird.freeze = true
		active_bird.set_physics_process(false)


func _process(delta: float) -> void:
	if GameState.is_online and not GameState.is_host and _remote_phase == "RESOLVING" and is_instance_valid(active_bird):
		var weight := 1.0 - exp(-25.0 * delta)
		active_bird.global_position = active_bird.global_position.lerp(_bird_target, weight)
		active_bird.rotation = lerp_angle(active_bird.rotation, _bird_rotation, weight)
