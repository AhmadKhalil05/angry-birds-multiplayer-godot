extends CanvasLayer
@export var dummy_test_enabled: bool = true


var test_score: int = 0
var test_birds: int = 3


func _ready() -> void:
	$PauseBtn.pressed.connect(_on_pause_pressed)
	EventBus.score_updated.connect(_on_score_updated)

	print("Dummy Test Enabled: ", dummy_test_enabled)


func _on_pause_pressed() -> void:
	EventBus.pause_toggled.emit(true)


func _on_score_updated(player_id: int, new_score: int) -> void:
	match player_id:
		1:
			$ScoreP1.text = "P1: %d" % new_score
		2:
			$ScoreP2.text = "P2: %d" % new_score
		_:
			pass


func set_birds_left(count: int) -> void:
	$BirdsLeft.text = "Birds: %d" % count


# Dummy Signals - UI Testing
func _input(event: InputEvent) -> void:
	if not dummy_test_enabled or not OS.is_debug_build():
		return

	if event is InputEventKey:
		if event.pressed and not event.echo:

			if event.physical_keycode == KEY_T:
				print("T pressed")

				if test_birds > 0:
					test_score += 100
					test_birds -= 1

					EventBus.score_updated.emit(1, test_score)
					set_birds_left(test_birds)

			elif event.physical_keycode == KEY_G:
				print("G pressed")

				EventBus.game_over_triggered.emit(
					1, {1: test_score}
				)
