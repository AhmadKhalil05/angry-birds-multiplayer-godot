## Lobby.gd
## ============================================================
## Multiplayer lobby screen controller
##
## Owner: Multiplayer Engineer (host/join logic)
##        UI/UX Designer     (layout & player-list styling)
## ============================================================
extends Control

func _ready() -> void:
	$VBox/HBox/HostBtn.pressed.connect(_on_host_pressed)
	$VBox/HBox/JoinBtn.pressed.connect(_on_join_pressed)
	$VBox/BackBtn.pressed.connect(_on_back_pressed)

	# Listen for peers joining so we can refresh the player list.
	EventBus.peer_joined.connect(_on_peer_joined)
	EventBus.peer_left.connect(_on_peer_left)
	EventBus.match_started.connect(_on_match_started)

# ------------------------------------------------------------------
# Button callbacks
# ------------------------------------------------------------------
func _on_host_pressed() -> void:
	# TODO (Multiplayer Engineer): open an IP/port dialog, then call:
	# NetworkManager.host_game(port)
	pass

func _on_join_pressed() -> void:
	# TODO (Multiplayer Engineer): open an IP/port dialog, then call:
	# NetworkManager.join_game(ip, port)
	pass

func _on_back_pressed() -> void:
	EventBus.scene_change_requested.emit("res://scenes/ui/MainMenu.tscn")

# ------------------------------------------------------------------
# EventBus callbacks
# ------------------------------------------------------------------
func _on_peer_joined(peer_id: int, player_name: String) -> void:
	$VBox/PlayerList.add_item("%s  [id:%d]" % [player_name, peer_id])

func _on_peer_left(peer_id: int) -> void:
	# Simple rebuild — replace with a proper lookup when names are stored.
	print("Lobby: peer left → ", peer_id)

func _on_match_started() -> void:
	EventBus.scene_change_requested.emit("res://scenes/game/Game.tscn")
