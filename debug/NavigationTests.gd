extends Node
## Regression for the Godot 4.3 Signal API used by SceneNavigation.
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
var checks := 0
var failed := false
var forwarded: Array[String] = []
var _tree: SceneTree
var current_scene: Node:
	get: return _tree.current_scene


func _ready() -> void:
	_tree = get_tree()
	_run.call_deferred()


func _run() -> void:
	# Keep this test service alive while replacing the active game/UI scene.
	_tree.current_scene = null
	_tree.change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	if not await _scene("res://scenes/ui/MainMenu.tscn"):
		return
	var flock: Control = current_scene.get_node("Flock")
	_check(flock.ORDER.size() == flock.Draft.NAMES.size() and flock.get_global_rect().end.x < current_scene.get_node("VBox").get_global_rect().position.x, "the complete flock fits beside the menu controls")
	var initial: int = current_scene.season
	for i in range(8):
		current_scene.get_node("Weather/Next").pressed.emit()
		_check(current_scene._sky.biome == (initial + 1 + i) % 8, "landscape follows the selected weather")
	_check(current_scene.season == initial, "the landscape selector wraps")
	current_scene.get_node("VBox/HelpBtn").pressed.emit()
	await _tree.process_frame
	_check(is_instance_valid(current_scene.help_panel), "main menu opens the in-game rules")
	await _tree.create_timer(0.25).timeout # check the final size after the entrance animation
	var rules: Control = current_scene.help_panel.find_child("Rules", true, false)
	var close: Button = current_scene.help_panel.find_child("CloseHelp", true, false)
	var viewport := _tree.root.get_visible_rect()
	for part in [rules, close]:
		var bounds: Rect2 = part.get_global_rect()
		_check(viewport.encloses(bounds), "%s fits viewport %s at %s" % [part.name, viewport, bounds])
	var menu := current_scene
	var panel: CanvasLayer = menu.help_panel
	close.pressed.emit()
	# queue_free() can run after the next process_frame when a timer just expired.
	for _frame in range(30):
		await _tree.process_frame
		if current_scene != menu or not is_instance_valid(panel):
			break
	var closed := is_instance_valid(menu) and current_scene == menu and not is_instance_valid(panel)
	_check(closed, "rules close without navigating away from the menu")
	if not closed:
		_tree.quit(1)
		return
	current_scene.get_node("VBox/LobbyBtn").pressed.emit()
	if not await _scene("res://scenes/ui/Lobby.tscn"):
		return
	_check(current_scene.get_node("%PlayerName").editable, "fresh lobby accepts a player name")
	var series = preload("res://scenes/game/network/RoundSeries.gd")
	_check(current_scene.get_node("%LevelSelect").tooltip_text.ends_with(series.TITLES[-1]), "lobby previews the complete cup route")
	current_scene.get_node("%BackBtn").pressed.emit()
	if not await _scene("res://scenes/ui/MainMenu.tscn"):
		return
	current_scene.get_node("VBox/SettingsBtn").pressed.emit()
	if not await _scene("res://scenes/ui/Settings.tscn"):
		return
	current_scene.get_node("VBox/BackBtn").pressed.emit()
	if not await _scene("res://scenes/ui/MainMenu.tscn"):
		return
	EventBus.scene_change_requested.connect(_forward_request)
	Navigation.go_to(_tree, "res://scenes/ui/Lobby.tscn")
	if not await _scene("res://scenes/ui/Lobby.tscn"):
		return
	_check(forwarded == ["res://scenes/ui/Lobby.tscn"], "existing router receives exactly one request")
	EventBus.scene_change_requested.disconnect(_forward_request)
	current_scene.get_node("%BackBtn").pressed.emit()
	if not await _scene("res://scenes/ui/MainMenu.tscn"):
		return
	current_scene.get_node("VBox/PlayBtn").pressed.emit()
	if not await _scene("res://scenes/ui/LevelSelect.tscn"):
		return
	current_scene.get_node("%Cards").get_child(0).pressed.emit()
	if not await _scene("res://scenes/game/Game.tscn"):
		return
	Navigation.go_to(_tree, "res://scenes/ui/MainMenu.tscn")
	if not await _scene("res://scenes/ui/MainMenu.tscn"):
		return
	_check(EventBus.scene_change_requested.get_connections().is_empty(), "freed game router leaves no stale listener")
	print("PASS navigation: %d checks" % checks)
	_tree.quit(1 if failed else 0)


func _forward_request(path: String) -> void:
	forwarded.append(path)
	_tree.change_scene_to_file.call_deferred(path)


func _scene(path: String) -> bool:
	for _frame in range(60):
		await _tree.process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await _tree.process_frame
			_check(true, "opened " + path)
			return true
	_check(false, "did not open " + path)
	_tree.quit(1)
	return false


func _check(condition: bool, message: String) -> void:
	checks += 1
	print("CHECK [navigation] " + message)
	if not condition:
		failed = true
		push_error("FAIL [navigation] " + message)
