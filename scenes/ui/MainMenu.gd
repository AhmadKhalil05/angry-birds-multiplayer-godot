extends Control

const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
const UIStyle = preload("res://scenes/ui/GameUI.gd")
var is_navigating := false
var help_panel: CanvasLayer


func _ready() -> void:
	theme = UIStyle.get_theme()
	GameState.current_phase = GameState.Phase.MENU
	AudioManager.play_music("menu")
	$VBox/PlayBtn.pressed.connect(_on_play_pressed)
	$VBox/LobbyBtn.pressed.connect(func(): _navigate("res://scenes/ui/Lobby.tscn"))
	$VBox/SettingsBtn.pressed.connect(func(): _navigate("res://scenes/ui/Settings.tscn"))
	$VBox/QuitBtn.pressed.connect(func(): get_tree().quit())
	var help := Button.new()
	help.name = "HelpBtn"
	help.text = "How to play"
	help.custom_minimum_size.y = 48
	help.pressed.connect(_open_help)
	$VBox.add_child(help)
	$VBox.move_child(help, 3)
	UIStyle.bind_buttons(self)
	$VBox/PlayBtn.grab_focus()
	UIStyle.appear($VBox)
	var bird: TextureRect = $HeroBird
	bird.pivot_offset = bird.size * 0.5
	var float_tween := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	float_tween.tween_property(bird, "position:y", bird.position.y - 12, 1.6)
	float_tween.tween_property(bird, "position:y", bird.position.y, 1.6)


func _open_help() -> void:
	if is_instance_valid(help_panel): return
	help_panel = CanvasLayer.new()
	help_panel.set_script(preload("res://scenes/ui/HowToPlay.gd"))
	help_panel.closed.connect(func(): $VBox/HelpBtn.grab_focus.call_deferred())
	add_child(help_panel)


func _on_play_pressed() -> void:
	NetworkManager.leave()
	GameState.reset()
	_navigate("res://scenes/ui/LevelSelect.tscn")


func _navigate(path: String) -> void:
	if is_navigating:
		return
	is_navigating = true
	Navigation.go_to(get_tree(), path)
