extends Node
## Drives production controls for the film. No playback of simulated network states.
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
var tree: SceneTree
var role := ""
var answer := ""
var game: Node
var deadline := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tree = get_tree()
	role = OS.get_environment("SHOWCASE_ROLE")
	Preferences.assistant_muted = role != "coach"
	Preferences.assistant_tts = false
	Preferences.music_volume = 0.36
	Preferences.effects_volume = 0.83
	Preferences.apply_audio()
	CampaignProgress.save_path = "user://showcase-%s-%s.cfg" % [role,OS.get_process_id()]
	CampaignProgress.load_progress()
	_run.call_deferred()


func _run() -> void:
	tree.current_scene = null
	deadline = Time.get_ticks_msec() + 240000
	match role:
		"intro": await _intro()
		"coach": await _coach()
		"host","guest": await _duel()
		_: return _fail("Choose a recording role")
	print("RECORDED ",role)
	AIManager.cancel_pending()
	if NetworkManager.has_session(): NetworkManager.leave()
	tree.paused = false
	if is_instance_valid(tree.current_scene):
		tree.current_scene.queue_free()
	await _frames(2)
	tree.quit()


func _intro() -> void:
	tree.change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	await _frames(64)
	for index in [1,2,3,4,5,6,7]:
		tree.current_scene.get_node("Weather/Next").pressed.emit()
		await _frames(24 if index != 7 else 44)
	tree.current_scene.get_node("VBox/PlayBtn").pressed.emit()
	await _frames(43)
	for page in range(4):
		tree.current_scene.get_node("%Next").pressed.emit()
		await _frames(19)
	await _frames(22)
	# Inspect the final fort directly. No changes to campaign saves or stars.
	GameState.begin_single_player(Campaign.LEVELS[-1])
	tree.change_scene_to_file("res://scenes/game/Game.tscn")
	await _frames(34)
	game = tree.current_scene
	await _aim(Vector2(-90,24),38)
	await _frames(106)


func _coach() -> void:
	EventBus.ai_response_received.connect(func(_id: int, data: Dictionary):
		if data.get("mode") == "chat" and data.get("source") == "llm":
			answer = str(data.reply)
			print("VOICE_FRAME ",Engine.get_process_frames())
	)
	GameState.begin_single_player(Campaign.LEVELS[0])
	tree.change_scene_to_file("res://scenes/game/Game.tscn")
	await _frames(24)
	game = tree.current_scene
	var chat := game.get_node("AIChat")
	chat.open_chat()
	while AIManager.is_busy(): await tree.process_frame
	await _frames(15)
	var question := "How many birds do I have and how do I win? Keep it short."
	for i in range(question.length()):
		chat.get_node("%InputEdit").text = question.left(i+1)
		await tree.process_frame
	await _frames(12)
	chat.get_node("%SendBtn").pressed.emit()
	while answer.is_empty(): await tree.process_frame
	var f := FileAccess.open(OS.get_environment("SHOWCASE_REPLY"),FileAccess.WRITE)
	f.store_string(answer)
	f.close()
	await _frames(396)
	chat.close_chat()
	await _frames(15)
	print("PLAY_FRAME ",Engine.get_process_frames())
	await _aim(Vector2(-90,34),28)
	await _frames(112)


func _duel() -> void:
	var host := role == "host"
	tree.change_scene_to_file("res://scenes/ui/Lobby.tscn")
	await _frames(6)
	var lobby := tree.current_scene
	lobby.get_node("%PlayerName").text = "Sky" if host else "Rio"
	lobby.get_node("%Port").value = 18776
	if host:
		lobby.get_node("%HostBtn").pressed.emit()
		MatchSession.set_cup_mode(false)
		MatchSession.set_level(Series.LEVELS[4])
		if not NetworkManager.is_host(): return _fail("Could not create room")
		var file := FileAccess.open(OS.get_environment("SHOWCASE_ROOM"),FileAccess.WRITE)
		file.store_string("ready")
		file.close()
	else:
		lobby.get_node("%HostAddress").text = "127.0.0.1"
		lobby.get_node("%JoinBtn").pressed.emit()
	while NetworkManager.players.size() != 2 or not NetworkManager.has_session():
		await tree.process_frame
	print("LOBBY_FRAME ",Engine.get_process_frames())
	await _frames(28 if host else 32)
	lobby.get_node("%ReadyBtn").set_pressed(true)
	if host:
		while not NetworkManager.all_players_ready(): await tree.process_frame
		await _frames(25)
		lobby.get_node("%StartBtn").pressed.emit()
	while MatchSession.state != MatchSession.State.PLAYING or not is_instance_valid(tree.current_scene) or tree.current_scene.scene_file_path != MatchSession.GAME:
		await tree.process_frame
	game = tree.current_scene
	print("MATCH_FRAME ",Engine.get_process_frames())
	var token := -1
	var count := 0
	var seen := {}
	while true:
		await tree.process_frame
		var snap: Dictionary = MatchSession.latest_snapshot
		if snap.is_empty(): continue
		if snap.phase == "RESOLVING":
			seen[snap.turn_id] = snap.current_player_id
		if host and (seen.size() >= 3 or GameState.current_phase == GameState.Phase.GAME_OVER):
			print("DUEL_TURNS ",seen)
			await _frames(98)
			return
		if snap.phase != "AIMING" or snap.current_player_id != GameState.local_peer_id or snap.turn_id == token: continue
		if not game.sling.enabled or not is_instance_valid(game.active_bird) or game.sling.current_bird != game.active_bird: continue
		token = int(snap.turn_id)
		await _frames(12)
		var kind := Draft.NOVA if (count == 0) == host else Draft.TRIO
		var slot: int = game._hand.find(kind)
		if slot >= 0: game.choose_bird(slot)
		await _frames(12)
		var pull := Vector2(-96,42) if count == 0 else Vector2(-90,34)
		await _aim(pull,32)
		print("DUEL_SHOT ",role," ",token," ",Engine.get_process_frames())
		count += 1


func _aim(pull: Vector2, frames: int) -> void:
	for i in range(frames):
		var t := minf(1.0,float(i) / (frames*0.75))
		game.sling.is_dragging = true
		game.sling.aim_at(pull * (1.0-pow(1.0-t,3)) + Vector2.DOWN*sin(t*PI)*14.0)
		await tree.process_frame
	if not game.sling.release(): _fail("A scripted pull did not launch")


func _process(_delta: float) -> void:
	if deadline > 0 and (Time.get_ticks_msec() > deadline or Engine.get_process_frames() > 4400 and role != "guest"):
		_fail("Recording timeout during " + role)


func _frames(count: int) -> void:
	for i in range(count): await tree.process_frame


func _fail(reason: String) -> void:
	push_error(reason)
	tree.quit(1)
