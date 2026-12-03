extends RefCounted
## Preserve the shared signal contract; support UI scenes run directly with F6.

static func go_to(tree: SceneTree, scene_path: String) -> void:
	if EventBus.scene_change_requested.has_connections():
		EventBus.scene_change_requested.emit(scene_path)
	else:
		tree.change_scene_to_file.call_deferred(scene_path)
