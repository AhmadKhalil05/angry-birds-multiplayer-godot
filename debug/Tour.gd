extends "res://debug/Showcase.gd"
## Capture only. All shots use the real sling and all rounds use the regular lobby.
const Shots = preload("res://debug/CampaignShots.gd")
var round_num := 0
var reply_num := 0


func _mark(label: String, values := {}) -> void:
	values["tag"] = label
	values["f"] = Engine.get_process_frames()
	values["round"] = round_num
	values["role"] = role
	print("FILM ", JSON.stringify(values))


func _process(_delta: float) -> void:
	if deadline > 0 and Time.get_ticks_msec() > deadline + 1100000:
		_fail("Tour timeout on " + role)


func _intro() -> void:
	tree.change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	await _frames(90)
	for index in range(1,8):
		_mark("weather",{"id":index})
		tree.current_scene.get_node("Weather/Next").pressed.emit()
		await _frames(49)
	_mark("guide")
	tree.current_scene.get_node("VBox/HelpBtn").pressed.emit()
	await _frames(126)
	tree.current_scene.help_panel.close_help()
	await _frames(27)
	_mark("solo")
	tree.current_scene.get_node("VBox/PlayBtn").pressed.emit()
	await _frames(84)
	for page in range(4):
		_mark("page",{"id":page+2})
		tree.current_scene.get_node("%Next").pressed.emit()
		await _frames(55)
	for index in [5, 9, 15, 20, 24]:
		tree.paused = false
		GameState.begin_single_player(Campaign.LEVELS[index])
		tree.change_scene_to_file("res://scenes/game/Game.tscn")
		_mark("level",{"id":index+1})
		await _frames(54)
		game = tree.current_scene
		await _aim(Shots.PULLS[index][0],45)
		_mark("fly",{"id":index+1})
		await _frames(138)
	_mark("end")


func _coach() -> void:
	EventBus.ai_response_received.connect(func(_id: int, data: Dictionary):
		if data.get("source") == "llm":
			_mark("model",{"mode":str(data.get("mode")), "reply":str(data.reply)})
			if data.get("mode") == "chat":
				answer = str(data.reply)
	)
	var late := OS.get_environment("LATE_GAME") == "1"
	GameState.begin_single_player(Campaign.LEVELS[24 if late else 0])
	tree.change_scene_to_file("res://scenes/game/Game.tscn")
	await _frames(30)
	game = tree.current_scene
	var chat := game.get_node("AIChat")
	chat.open_chat()
	while AIManager.is_busy(): await tree.process_frame
	await _frames(40)
	var questions := ["How many birds do I have and how do I win? Keep it short.", "Where should I aim first? Give one short tip."]
	if late:
		questions = ["How many pigs and birds are here? Keep it short.", "What is my score and how many pigs are left?"]
	for question in questions:
		if late and reply_num == 1:
			chat.close_chat()
			_mark("first")
			await _frames(45)
			await _aim(Vector2(-90,24),45)
			_mark("strike")
			await _frames(220)
			while AIManager.is_busy(): await tree.process_frame
			chat.open_chat()
			await _frames(32)
			_mark("updated", {"info":game.get_ai_snapshot()})
		reply_num += 1
		answer = ""
		_mark("question",{"n":reply_num})
		for i in range(question.length()):
			chat.get_node("%InputEdit").text = question.left(i+1)
			chat.get_node("%InputEdit").caret_column = i+1
			await _frames(2)
		await _frames(15)
		_mark("ask",{"n":reply_num})
		chat.get_node("%SendBtn").pressed.emit()
		while answer.is_empty(): await tree.process_frame
		_mark("answer",{"n":reply_num,"text":answer})
		var reply_file := FileAccess.open(OS.get_environment("SHOWCASE_REPLY") + str(reply_num) + ".txt", FileAccess.WRITE)
		reply_file.store_string(answer)
		reply_file.close()
		await _frames(425)
	_mark("close")
	chat.close_chat()
	await _frames(46)
	await _aim(Vector2(-94,44) if late else Vector2(-90,34),54)
	_mark("launch")
	await _frames(175)


func _duel() -> void:
	var host := role == "host"
	var room := OS.get_environment("SHOWCASE_ROOM")
	tree.change_scene_to_file("res://scenes/ui/Lobby.tscn")
	await _frames(20)
	var lobby := tree.current_scene
	var player := "Sky" if host else "Rio"
	for i in range(player.length()):
		lobby.get_node("%PlayerName").text = player.left(i+1)
		await _frames(6)
	lobby.get_node("%Port").value = 18776
	await _frames(20)
	if host:
		lobby.get_node("%HostBtn").pressed.emit()
		MatchSession.set_cup_mode(true)
		if not NetworkManager.is_host(): return _fail("Room could not open")
		_mark("created")
		var flag := FileAccess.open(room,FileAccess.WRITE)
		flag.store_string("open")
		flag.close()
	else:
		lobby.get_node("%HostAddress").text = "127.0.0.1"
		_mark("join")
		lobby.get_node("%JoinBtn").pressed.emit()
	while NetworkManager.players.size() != 2 or not NetworkManager.has_session():
		await tree.process_frame
	_mark("joined")
	await _frames(42 if host else 64)
	lobby.get_node("%ReadyBtn").set_pressed(true)
	_mark("ready")
	if host:
		while not NetworkManager.all_players_ready(): await tree.process_frame
		await _frames(38)
		lobby.get_node("%StartBtn").pressed.emit()
		_mark("countdown")
	var previous := ""
	for n in range(1,9):
		round_num = n
		while (MatchSession.state != MatchSession.State.PLAYING or not is_instance_valid(tree.current_scene)
			or tree.current_scene.scene_file_path != MatchSession.GAME or GameState.match_id == previous):
			await tree.process_frame
		game = tree.current_scene
		previous = GameState.match_id
		_mark("begin",{"title":Series.TITLES[n-1]})
		var last_turn := -1
		var shots := 0
		var seen := -1
		while GameState.current_phase != GameState.Phase.GAME_OVER:
			await tree.process_frame
			var snap: Dictionary = MatchSession.latest_snapshot
			if snap.is_empty(): continue
			if snap.phase == "RESOLVING" and seen != int(snap.turn_id):
				seen = int(snap.turn_id)
				_mark("flight",{"turn":seen,"host":int(snap.current_player_id)==1})
			if snap.phase != "AIMING" or snap.current_player_id != GameState.local_peer_id or last_turn == int(snap.turn_id): continue
			if not game.sling.enabled or not is_instance_valid(game.active_bird) or game.sling.current_bird != game.active_bird or game.active_bird.player_id != GameState.local_peer_id: continue
			last_turn = int(snap.turn_id)
			await _frames(16 if n<3 else 7)
			var blast_first := host == (n in [1,4,6,8])
			var choice: int = Draft.NOVA if (shots==0) == blast_first else Draft.TRIO
			if shots<2:
				var slot: int = game._hand.find(choice)
				if slot>=0: game.choose_bird(slot)
			await _frames(16 if n<3 or n==8 else 8)
			var recipe: Array = Shots.DUEL[n-1]
			var pull: Vector2 = recipe[mini(shots,recipe.size()-1)]
			if shots == 0 and not blast_first:
				pull = [Vector2(-82,26), Vector2(-86,38),Vector2(-87,28),Vector2(-88,38),Vector2(-90,28),Vector2(-92,33),Vector2(-92,41),Vector2(-87,42)][n-1]
			if shots >= recipe.size():
				pull = [Vector2(-96,42),Vector2(-93,35),Vector2(-82,59)][shots%3]
			var card := str(Draft.NAMES[game.active_bird.power_id])
			_mark("aim",{"turn":last_turn,"card":card})
			await _aim(pull,39 if n<3 or n==8 else 22)
			_mark("release",{"turn":last_turn,"card":card})
			shots += 1
		await _frames(15)
		var ids: Array = MatchSession.config.player_ids
		var final: Array = [GameState.players[1].score,GameState.players[ids[1]].score]
		_mark("result",{"scores":final,"rounds":MatchSession.series.history.size()})
		await _frames(95 if n in [1,2,8] else 52)
		if n < 8:
			if not host: await _frames(15)
			game.get_node("MultiplayerResults")._rematch_button.pressed.emit()
			_mark("vote")
		else:
			await _frames(80)
			var done := FileAccess.open(room+role,FileAccess.WRITE)
			done.store_string("ready")
			done.close()
			while not FileAccess.file_exists(room + ("guest" if host else "host")):
				await tree.process_frame
			_mark("end")
