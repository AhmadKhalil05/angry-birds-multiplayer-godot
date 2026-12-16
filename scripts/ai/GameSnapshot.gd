extends RefCounted
## Builds a compact, token-efficient snapshot of the active level for the AI coach.

const MAX_BLOCKS := 18
const MATERIAL_NAMES := ["WOOD", "GLASS", "STONE"]


static func capture(game: Node) -> Dictionary:
	if not is_instance_valid(game):
		return {}
	var level_node: Node = game.get("level")
	var local_id: int = GameState.local_peer_id if GameState.is_online else 1
	if GameState.is_online and game.has_method("get_player_arena"):
		level_node = game.get_player_arena(local_id)
	var turns_node: Node = game.get("turns")
	var sling_node: Node = game.call("_get_local_sling") if game.has_method("_get_local_sling") else game.get("sling")

	var pigs: Array = []
	var blocks: Array = []
	if is_instance_valid(level_node):
		for child in level_node.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if not (child.is_in_group("level_target") or child.is_in_group("level_body")):
				continue
			if child.get("alive") != true:
				continue
			# Child position within the level node is canonical in both single-player and mirrored duel SubViewports.
			var pos: Vector2 = child.position
			var raw_hp = child.get("health")
			var raw_max_hp = child.get("maximum_health")
			var hp: float = float(raw_hp) if (raw_hp is int or raw_hp is float) else 100.0
			var max_hp: float = maxf(1.0, float(raw_max_hp) if (raw_max_hp is int or raw_max_hp is float) else 100.0)
			var hp_pct := clampi(roundi(hp / max_hp * 100.0), 1, 100)
			if child.is_in_group("level_target"):
				pigs.append({
					"x": roundi(pos.x),
					"y": roundi(pos.y),
					"armored": child.get("armored") == true,
					"hp_pct": hp_pct,
				})
			elif child.is_in_group("level_body"):
				var raw_mat = child.get("material_type")
				var mat_idx: int = int(raw_mat) if (raw_mat is int or raw_mat is float) else 0
				var mat_name: String = MATERIAL_NAMES[mat_idx] if mat_idx >= 0 and mat_idx < MATERIAL_NAMES.size() else "WOOD"
				if GameState.is_online:
					mat_name = "HIDDEN"
					# Only the binary crack state is visible during a duel.
					hp_pct = 50 if child.has_method("is_cracked") and child.is_cracked() else 100
				var raw_dims = child.get("dimensions")
				var dims: Vector2 = raw_dims if raw_dims is Vector2 else Vector2(28, 28)
				blocks.append({
					"mat": mat_name,
					"x": roundi(pos.x),
					"y": roundi(pos.y),
					"w": roundi(dims.x),
					"h": roundi(dims.y),
					"hp_pct": hp_pct,
				})

	blocks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["x"]) < int(b["x"])
	)
	if blocks.size() > MAX_BLOCKS:
		blocks.resize(MAX_BLOCKS)

	var sling_pos := Vector2(255.0, 528.0)
	var max_drag := 105.0
	var launch_power := 10.0
	if is_instance_valid(sling_node):
		sling_pos = sling_node.position
		var anchor_node: Node = sling_node.get("anchor")
		if is_instance_valid(anchor_node):
			sling_pos += anchor_node.position
		max_drag = float(sling_node.get("max_drag_distance"))
		launch_power = float(sling_node.get("launch_power"))

	var birds_left := 0
	if GameState.is_online:
		birds_left = int(GameState.players.get(local_id, {}).get("birds_left", 0))
	elif is_instance_valid(turns_node) and turns_node.has_method("get_birds_left"):
		birds_left = int(turns_node.call("get_birds_left", 1))
	elif GameState.players.has(1):
		birds_left = int(GameState.players[1].get("birds_left", 0))

	var title := "Unknown"
	if is_instance_valid(level_node) and level_node.get("title") != null:
		title = str(level_node.get("title"))

	return {
		"player_id": local_id,
		"side": "right" if GameState.is_online and not GameState.is_host else "left",
		"cup_round": int(MatchSession.series.get("round_index", 0)) if GameState.is_online else 0,
		"match_id": GameState.match_id,
		"level_title": title,
		"level_path": GameState.current_level_path,
		"birds_left": birds_left,
		"cards": game.available_cards(local_id) if GameState.is_online and game.has_method("available_cards") else [],
		"targets_left": pigs.size(),
		"score": int(GameState.players.get(local_id, {}).get("score", 0)),
		"slingshot": {
			"x": roundi(sling_pos.x),
			"y": roundi(sling_pos.y),
			"max_speed": roundi(max_drag * launch_power),
		},
		"pigs": pigs,
		"blocks": blocks,
	}
