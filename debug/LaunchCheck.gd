extends SceneTree
## Fail the launcher before opening windows if scenes, fonts or portraits cannot load.


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var failed := false
	for path in [
		"res://scenes/ui/MainMenu.tscn", "res://scenes/ui/Lobby.tscn",
		"res://scenes/game/Game.tscn", "res://assets/fonts/Kenney Future.ttf",
		"res://assets/backgrounds/colored_grass.png", "res://assets/ui/icon.svg",
		"res://scenes/game/slingshot/FlockArt.gd",
		"res://scenes/ui/FlockPortrait.gd", "res://scenes/ui/FlockBanner.gd",
		"res://assets/characters/birds/red.tres", "res://assets/characters/birds/blue.tres",
	]:
		if load(path) == null:
			push_error("Launch resource missing: " + path)
			failed = true
	if not failed: print("READY_FOR_LAUNCH")
	quit(1 if failed else 0)
