extends Node
## Run real launches through the host contract without opening a network socket.
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const Protocol = preload("res://scenes/game/network/MatchProtocol.gd")
const Snapshot = preload("res://scripts/ai/GameSnapshot.gd")
const Shots = preload("res://debug/CampaignShots.gd")
var checks := 0
var failures: Array[String] = []
var game: Node
var tree: SceneTree
var config := {"match_id": "power-test", "level_path": "", "player_ids": [1, 77],
	"starting_player_id": 1, "birds_per_player": 7, "seed": 805}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	_check(Series.LEVELS.size() == Series.ROUNDS and Series.TITLES.size() == Series.ROUNDS, "cup route has a name per level")
	_deals()
	tree.current_scene = null
	GameState.is_online = true
	GameState.local_peer_id = 1
	tree.change_scene_to_file(MatchSession.GAME)
	await _frames(5)
	game = tree.current_scene
	for kind in range(Draft.NAMES.size()): await _launch(kind, 0)
	for index in range(1, Series.ROUNDS): await _launch(Draft.NOVA, index)
	await _reuse()
	print("DUEL_CUP_RESULT:" + JSON.stringify({"checks":checks,"failures":failures}))
	tree.quit(0 if failures.is_empty() else 1)


func _deals() -> void:
	var distribution := {}
	var variants := {}
	for number in range(256):
		var count := Draft.budget(3 + number%4, number)
		var deal := Draft.deal(count, number)
		distribution[count] = true
		variants[str(deal)] = true
		_check(deal == Draft.deal(count, number) and deal.size() == count, "seed fixes both deals")
		_check(deal.has(Draft.NOVA) and deal.has(Draft.TRIO), "signature powers guaranteed")
		var unique := {}
		for slot in range(mini(6, count)): unique[deal[slot]] = true
		_check(unique.size() == mini(6, count), "no duplicates until all six are dealt")
	_check(distribution.size() == 5 and variants.size() > 50, "hands vary in size and order")


func _load(index: int) -> void:
	config.level_path = Series.LEVELS[index]
	_check(game.begin_online_match(config) == OK, "host loads " + Series.TITLES[index])
	await _frames(4)
	var arena: Dictionary = game._arenas[1]
	var board := Snapshot.capture(game)
	var masked: bool = not board.blocks.is_empty()
	for wall in board.blocks:
		masked = masked and wall.mat == "HIDDEN" and wall.hp_pct in [50, 100]
	_check(masked, "Coach sees cracks without material names or exact wall health")
	var start := {}
	for body in arena.level.get_children():
		if body is RigidBody2D: start[body] = body.position
		if body.has_method("is_cracked"):
			_check(body.concealed and body._texture == null and body.hit_sound == "hit" and body.fragment_color == Color("75a4ad"), "duel walls share a casing, debris and impact sound")
			_check(body.maximum_health == [100.0, 45.0, 210.0][body.material_type], "hidden materials keep their original durability")
	await _frames(360 if index >= 5 else 125)
	var stable := true
	var fits := true
	for body in start:
		if not is_instance_valid(body) or body.position.distance_to(start[body]) > 9:
			stable = false
			print("PROBE ", index+1, " ", body.name, " before ", start[body], " now ", body.position)
		elif body.linear_velocity.length() > 22 or absf(body.angular_velocity)>0.25:
			print("PROBE ", index+1, " ", body.name, " motion ", body.linear_velocity, " spin ", body.angular_velocity)
		var point: Vector2 = arena.viewport.canvas_transform * start[body]
		if not Rect2(Vector2.ZERO,arena.viewport.size).has_point(point): fits = false
	_check(stable and arena.level.is_settled(), Series.TITLES[index] + " is stable before the first shot")
	_check(fits, "camera includes every tower in " + Series.TITLES[index])
	_check(arena.scenery._sky.biome == index and game._arenas[77].scenery._sky.biome == index, "matched scenery")
	_check(arena.level.get_remaining_targets() == game._arenas[77].level.get_remaining_targets(), "equal targets")
	_check(Protocol.valid_snapshot(game.capture_online_snapshot(), config), "complete initial snapshot fits body limit")
	_check(game.available_cards(1) == game.available_cards(77), "identical seven-card hands")


func _launch(kind: int, index: int) -> void:
	await _load(index)
	var slot: int = game._hand.find(kind)
	var deck: Control = game.get_node("MultiplayerHUD")._hands[0]
	var click := InputEventMouseButton.new()
	click.position = Vector2(deck._edge() + (slot + 0.5) * deck._step(), 30)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	deck._gui_input(click)
	_check(game._slot == slot and game.active_bird.power_id == kind, "pick " + Draft.NAMES[kind])
	var portraits: Array = game.get_node("MultiplayerHUD")._portraits
	_check(portraits[0].kind == kind and portraits[1].kind == game._hand[0], "selecting a bird changes only its owner's portrait")
	var request := {"match_id": config.match_id, "turn_id": game.turns.turn_id, "pull": Shots.PULLS[index][0], "slot":slot}
	_check(game.accept_online_shot(1, request) == OK, "launch " + Draft.NAMES[kind])
	_check(GameState.players[1].spent == (1 << slot) and GameState.players[77].spent == 0, "only the chosen slot is spent")
	var power: Node = game._arenas[1].power
	var event := {}
	for frame in range(115):
		await tree.physics_frame
		event = power.snapshot()
		if not event.is_empty(): break
	_check(event.get("kind") == kind and event.get("owner") == 1, "ability activated " + Draft.NAMES[kind] + " on " + Series.TITLES[index])
	if kind == Draft.TRIO:
		_check(event.get("shards", []).size() == 2 and power.is_busy(), "Trio adds two physical bodies")
		_check(power._children[0].linear_velocity.y != power._children[1].linear_velocity.y, "split has distinct trajectories")
	if kind == Draft.COMET: _check(game.active_bird.linear_velocity.x > 1100, "Comet boosts speed")
	if kind == Draft.TITAN: _check(game.active_bird.mass > 3, "Titan is a heavy bird")
	if kind == Draft.ARC: _check(event.get("targets", []).size() >= 2, "Arc reaches multiple targets")
	var flight: Dictionary = game.capture_online_snapshot()
	_check(portraits[0].kind == kind, "header keeps the bird in flight until the shot ends")
	_check(Protocol.valid_snapshot(flight,config), "ability snapshot passes validation")
	var invalid := flight.duplicate(true)
	invalid.players[1].spent = 0
	_check(not Protocol.valid_snapshot(invalid,config), "host cannot publish a contradictory inventory")
	invalid = flight.duplicate(true)
	invalid.effect.shards = [Vector2(INF, 0)]
	_check(not Protocol.valid_snapshot(invalid,config), "invalid flight positions are rejected")
	for frame in range(900):
		await tree.physics_frame
		if game.turns.current_player_id == 77: break
	_check(game.turns.current_player_id == 77 and not power.is_busy(), "turn waits for all projectiles")
	var result: Dictionary = game.capture_online_snapshot()
	_check(result.players[77].fortress == 100 and result.players[77].score == 0, "other arena is unharmed")
	if index >= 5: _check(result.players[1].pigs_left > 0, "one low shot leaves a second objective in " + Series.TITLES[index])
	if kind == Draft.NOVA:
		_check(result.players[1].score > 0 and result.players[1].fortress < 100, Series.TITLES[index] + " reachable with a legal pull")
	print("SHOTS ", Series.TITLES[index], " ", Draft.NAMES[kind], " hp ", result.players[1].fortress, " points ", result.players[1].score)


func _reuse() -> void:
	await _load(1)
	var slot := 3
	var token: int = game.turns.turn_id
	_check(not game.preview_online_card(77,config.match_id,token,slot), "wrong peer cannot change the sling")
	_check(not game.preview_online_card(1,"stale",token,slot), "old match cannot change the sling")
	_check(not game.preview_online_card(1,config.match_id,token-1,slot), "late card preview is ignored")
	for id in [1,77]:
		_check(game.preview_online_card(id,config.match_id,game.turns.turn_id,slot), "active player can preview")
		var preview: Dictionary = game.capture_online_snapshot()
		var portraits: Array = game.get_node("MultiplayerHUD")._portraits
		_check(portraits[0 if id == 1 else 1].kind == game._hand[slot], "header shows the selection replicated by the host")
		_check(preview.bodies[-1].slot == slot and preview.players[id].spent == 0, "preview replicates without spending")
		var shot := {"match_id":config.match_id, "turn_id":game.turns.turn_id, "pull":Vector2(90,0), "slot":slot}
		_check(game.accept_online_shot(id, shot) == OK, "both players can use the same slot once")
		await _frames(200)
	_check(not game.preview_online_card(1,config.match_id,game.turns.turn_id,slot), "spent slot cannot be previewed")
	for bad_slot in [slot,-1,7,999,"3"]:
		var request := {"match_id":config.match_id,"turn_id":game.turns.turn_id,"pull":Vector2(-90,34),"slot":bad_slot}
		_check(game.accept_online_shot(1,request) == ERR_INVALID_PARAMETER, "invalid or already spent card is rejected")
	_check(game.turns.get_birds_left(1)==6, "rejected shots preserve all remaining cards")


func _frames(count: int) -> void:
	for frame in range(count): await tree.physics_frame


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error("FAIL [cup] " + label)
