extends Control

const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const CardScene = preload("res://scenes/ui/LevelCard.tscn")
const UIStyle = preload("res://scenes/ui/GameUI.gd")
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
var _navigating := false


func _ready() -> void:
	get_tree().paused = false
	NetworkManager.leave()
	GameState.reset()
	theme = UIStyle.get_theme()
	AudioManager.play_music("menu")
	for index in range(Campaign.LEVELS.size()):
		var card := CardScene.instantiate()
		%Cards.add_child(card)
		card.configure(index)
		card.pressed.connect(_open_level.bind(index))
	%TotalStars.text = "%d / %d" % [CampaignProgress.total_stars(), Campaign.LEVELS.size() * 3]
	%BackBtn.pressed.connect(_back)
	UIStyle.bind_buttons(self)
	%Cards.get_child(CampaignProgress.unlocked_count() - 1).grab_focus()
	UIStyle.appear(%Cards)


func _open_level(index: int) -> void:
	if _navigating or not CampaignProgress.is_unlocked(index):
		return
	_navigating = true
	GameState.begin_single_player(Campaign.LEVELS[index])
	Navigation.go_to(get_tree(), "res://scenes/game/Game.tscn")


func _back() -> void:
	if _navigating:
		return
	_navigating = true
	Navigation.go_to(get_tree(), "res://scenes/ui/MainMenu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_back()
