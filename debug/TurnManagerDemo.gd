extends Control
## Interactive rules demonstration. Flight is a tween, not gameplay physics.
const Rules = preload("res://scenes/game/network/TurnManager.gd")
const RED_BIRD = preload("res://assets/characters/birds/red.tres")
const YELLOW_BIRD = preload("res://assets/characters/birds/yellow.tres")

@export_range(0.1, 4.0) var flight_duration: float = 1.2
@onready var turns = $TurnManager
var _participants: Array = [1, 2]
var _flight: Tween
var _messages: Array[String] = []


func _ready() -> void:
	%SingleBtn.pressed.connect(func(): start_demo([1]))
	%TwoBtn.pressed.connect(func(): start_demo([1, 2]))
	%ResetBtn.pressed.connect(func(): start_demo(_participants.duplicate()))
	%FinishBtn.pressed.connect(_on_finish_level)
	%LaunchP1.pressed.connect(func(): launch_for(1))
	%LaunchP2.pressed.connect(func(): launch_for(2))
	turns.state_changed.connect(_render)
	turns.turn_started.connect(func(player: int, _token: int): _log("Player %d can aim." % player))
	turns.shot_started.connect(func(player: int, _token: int): _log("Player %d launched. Waiting for flight to finish..." % player))
	turns.match_finished.connect(func(reason: String): _log("Match ended: " + reason))
	start_demo([1, 2])


func start_demo(participants: Array) -> void:
	_stop_flight()
	_participants = participants.duplicate()
	_messages.clear()
	turns.reset_match()
	turns.start_match(participants)


func launch_for(player: int) -> Error:
	var token: int = turns.turn_id
	var error: Error = turns.try_launch(player, token)
	if error != OK:
		_log("Launch rejected: " + error_string(error))
		return error
	%FlyingBird.texture = RED_BIRD if player == 1 else YELLOW_BIRD
	%FlyingBird.show()
	_flight = create_tween()
	_flight.tween_method(_move_bird, 0.0, 1.0, flight_duration)
	_flight.finished.connect(_on_flight_finished.bind(player, token))
	return OK


func _move_bird(progress: float) -> void:
	var area: Control = %FlightArea
	%FlyingBird.position = Vector2(lerpf(22.0, area.size.x - 100.0, progress), 50.0 - sin(progress * PI) * 44.0)


func _on_flight_finished(player: int, token: int) -> void:
	%FlyingBird.hide()
	# Real Game.gd will call this after rigid bodies settle instead of a tween.
	turns.resolve_shot(player, token)


func _on_finish_level() -> void:
	_stop_flight()
	turns.finish_match("level_cleared")


func _stop_flight() -> void:
	if is_instance_valid(_flight):
		_flight.kill()
	%FlyingBird.hide()


func _render(snapshot: Dictionary) -> void:
	%Mode.text = "SINGLE PLAYER" if _participants.size() == 1 else "TWO PLAYERS / LOCAL TEST"
	%Phase.text = str(snapshot["phase_name"])
	var phase: int = snapshot["phase"]
	var active: int = snapshot["current_player_id"]
	%CurrentTurn.text = "Player %d's turn" % active if phase == Rules.Phase.AIMING else "Bird in flight..."
	if phase == Rules.Phase.FINISHED:
		%CurrentTurn.text = "Level cleared!" if snapshot["finish_reason"] == "level_cleared" else "All birds used"
	elif phase == Rules.Phase.IDLE:
		%CurrentTurn.text = "Choose a test mode"
	%Counter.text = "TURN %d  /  TOKEN %d" % [snapshot["turn_number"], snapshot["turn_id"]]
	%BirdsP1.text = "Birds left: %d" % turns.get_birds_left(1)
	%BirdsP2.text = "Birds left: %d" % turns.get_birds_left(2)
	%LaunchP1.disabled = not turns.can_launch(1)
	%LaunchP2.disabled = not turns.can_launch(2)
	%P2Card.visible = _participants.has(2)
	%FinishBtn.disabled = phase != Rules.Phase.AIMING and phase != Rules.Phase.RESOLVING
	%Help.text = "Only Player %d can launch. The next turn starts after flight ends." % active if phase == Rules.Phase.AIMING else "Both launch buttons stay locked while the bird is moving."
	if phase == Rules.Phase.FINISHED:
		%Help.text = "Press Restart to try again, or switch between one and two players."
	elif phase == Rules.Phase.IDLE:
		%Help.text = "Ready for a new test."


func _log(message: String) -> void:
	_messages.append(message)
	if _messages.size() > 3:
		_messages.pop_front()
	%EventLog.text = "\n".join(_messages)
