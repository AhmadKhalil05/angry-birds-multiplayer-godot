extends Control

const Campaign = preload("res://scenes/game/levels/Campaign.gd")
const CardScene = preload("res://scenes/ui/LevelCard.tscn")
const UIStyle = preload("res://scenes/ui/GameUI.gd")
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
var _navigating := false
var page := 0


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
	%Next.pressed.connect(func(): show_page(page + 1))
	%Previous.pressed.connect(func(): show_page(page - 1))
	show_page(floori((CampaignProgress.unlocked_count() - 1) / float(Campaign.PAGE_SIZE)))


func show_page(number: int) -> void:
	page = clampi(number, 0, Campaign.CHAPTERS.size() - 1)
	var start := page * Campaign.PAGE_SIZE
	var end := start + Campaign.PAGE_SIZE
	for card in %Cards.get_children():
		card.visible = card.get_index() >= start and card.get_index() < end
	%Previous.disabled = page == 0
	%Next.disabled = page == Campaign.CHAPTERS.size() - 1
	%Chapter.text = "%02d   /   %s   /   %02d" % [start + 1, Campaign.CHAPTERS[page], end]
	if start < CampaignProgress.unlocked_count():
		%Cards.get_child(mini(end, CampaignProgress.unlocked_count()) - 1).grab_focus()
	else:
		%Previous.grab_focus()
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
	if event.is_action_pressed("ui_page_down") or event.is_action_pressed("ui_page_up"):
		show_page(page + (1 if event.is_action_pressed("ui_page_down") else -1))
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_back()
