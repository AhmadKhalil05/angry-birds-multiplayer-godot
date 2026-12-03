## MainMenu.gd
## ============================================================
## Main menu controller
##
## Owner: UI/UX Designer (layout & theme)
##        GDScript Developer (scene transitions)
## ============================================================
extends Control

const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")

func _ready() -> void:
	# Connect buttons — the actual nodes are wired in MainMenu.tscn.
	$VBox/PlayBtn.pressed.connect(_on_play_pressed)
	$VBox/LobbyBtn.pressed.connect(_on_lobby_pressed)
	$VBox/SettingsBtn.pressed.connect(_on_settings_pressed)
	$VBox/QuitBtn.pressed.connect(_on_quit_pressed)

# ------------------------------------------------------------------
# Button callbacks
# ------------------------------------------------------------------
func _on_play_pressed() -> void:
	# TODO: load a local single-session game directly.
	Navigation.go_to(get_tree(), "res://scenes/game/Game.tscn")

func _on_lobby_pressed() -> void:
	Navigation.go_to(get_tree(), "res://scenes/ui/Lobby.tscn")

func _on_settings_pressed() -> void:
	Navigation.go_to(get_tree(), "res://scenes/ui/Settings.tscn")

func _on_quit_pressed() -> void:
	get_tree().quit()
