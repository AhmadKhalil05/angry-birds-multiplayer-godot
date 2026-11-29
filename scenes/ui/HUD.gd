## HUD.gd
## ============================================================
## In-game heads-up display
##
## Owner: UI/UX Designer (layout & animations)
##        GDScript Developer (signal wiring)
## ============================================================
extends CanvasLayer

func _ready() -> void:
	$PauseBtn.pressed.connect(_on_pause_pressed)

	EventBus.score_updated.connect(_on_score_updated)
	# TODO: connect bird_launched to decrement birds-left counter.

func _on_pause_pressed() -> void:
	EventBus.pause_toggled.emit(true)

func _on_score_updated(player_id: int, new_score: int) -> void:
	match player_id:
		1: $ScoreP1.text = "P1: %d" % new_score
		2: $ScoreP2.text = "P2: %d" % new_score
		_: pass # extend for P3/P4

## Called by Game.gd to update remaining birds.
func set_birds_left(count: int) -> void:
	$BirdsLeft.text = "Birds: %d" % count
