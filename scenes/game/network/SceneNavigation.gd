extends RefCounted
## Preserve the shared signal contract; support UI scenes run directly with F6.

static func go_to(tree: SceneTree, scene_path: String) -> void:
	if not EventBus.scene_change_requested.get_connections().is_empty():
		EventBus.scene_change_requested.emit(scene_path)
	else:
		tree.change_scene_to_file.call_deferred(scene_path)
