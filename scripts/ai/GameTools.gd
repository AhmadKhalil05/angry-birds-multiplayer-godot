extends RefCounted
## Live read-only tool definitions exposed to Qwen3 via NobodyWhoTool.
## Gives the companion authoritative board state, tactical shot hints, and duel cards
## while preserving HIDDEN block masking in online matches.

const SUMMARY_MATS := ["GLASS", "WOOD", "STONE"]

var _snapshot_provider: Callable = Callable()


func set_snapshot_provider(provider: Callable) -> void:
	_snapshot_provider = provider


func get_current_snapshot() -> Dictionary:
	if _snapshot_provider.is_valid():
		var snap = _snapshot_provider.call()
		if snap is Dictionary:
			return snap
	return {}


func get_live_game_state() -> String:
	var snap := get_current_snapshot()
	if snap.is_empty():
		return JSON.stringify({"active": false, "summary": "No active match right now."})
	var pigs: Array = snap.get("pigs", []) as Array
	var blocks: Array = snap.get("blocks", []) as Array
	var pig_notes: Array = []
	for pig in pigs:
		if pig is Dictionary:
			var desc := "armored pig" if bool(pig.get("armored", false)) else "pig"
			pig_notes.append("%s on %s (%s)" % [
				desc,
				_describe_x(float(pig.get("x", 850.0))),
				_describe_height(float(pig.get("y", 580.0))),
			])
	return JSON.stringify({
		"level": str(snap.get("level_title", "Unknown")),
		"birds_left": int(snap.get("birds_left", 0)),
		"targets_left": pigs.size(),
		"score": int(snap.get("score", 0)),
		"side": str(snap.get("side", "left")),
		"pigs": pig_notes,
		"blocks_count": blocks.size(),
	})


func analyze_best_shot() -> String:
	var snap := get_current_snapshot()
	if snap.is_empty():
		return JSON.stringify({"advice": "Start a level first, then ask me for a shot plan."})
	var pigs: Array = snap.get("pigs", []) as Array
	var blocks: Array = snap.get("blocks", []) as Array
	if pigs.is_empty():
		return JSON.stringify({"advice": "No pigs remain on this fort."})

	# Find the most vulnerable support block near a pig (respecting HIDDEN online masking).
	var best_block: Dictionary = {}
	var best_score := -1.0
	for blk in blocks:
		if not (blk is Dictionary):
			continue
		var mat := str(blk.get("mat", "WOOD"))
		var hp_pct := int(blk.get("hp_pct", 100))
		var bx := float(blk.get("x", 800.0))
		var by := float(blk.get("y", 580.0))
		var score := 0.0
		if mat == "GLASS":
			score += 3.0
		elif mat == "WOOD":
			score += 2.0
		elif mat == "STONE":
			score += 0.5
		else:
			# Online HIDDEN block: rely purely on visible crack state and position.
			score += 1.5
		if hp_pct < 90:
			score += 2.5
		# Favor lower supports closer to the slingshot side for chain collapses.
		score += clampf((by - 420.0) / 220.0, 0.0, 1.5)
		score += clampf((1100.0 - bx) / 500.0, 0.0, 1.0)
		if score > best_score:
			best_score = score
			best_block = blk

	var first_pig: Dictionary = pigs[0] if (pigs[0] is Dictionary) else {}
	var sling: Dictionary = snap.get("sling", {}) as Dictionary
	var sx := float(sling.get("x", 255.0))
	var sy := float(sling.get("y", 528.0))
	var tx := float(best_block.get("x", first_pig.get("x", 880.0)))
	var ty := float(best_block.get("y", first_pig.get("y", 580.0)))
	var dist := maxf(100.0, Vector2(tx - sx, sy - ty).length())
	var angle_band := "low flat arc (around 20-30 degrees)" if ty >= 540.0 else "medium arc (around 35-48 degrees)"
	var power_band := "full power (85-100%)" if dist > 580.0 else "strong power (70-85%)"

	# Describe depth relative to the remaining fort. Both cameras mirror
	# the same physics coordinates, so the nearest end is always "front".
	var near_x := tx
	var far_x := tx
	for block in blocks:
		if block is Dictionary:
			near_x = minf(near_x, float(block.get("x", tx)))
			far_x = maxf(far_x, float(block.get("x", tx)))
	var depth := inverse_lerp(near_x, far_x, tx) if far_x - near_x > 1.0 else 0.0
	var target_desc := "the %s %s" % [
		"front" if depth < 0.33 else ("back" if depth > 0.67 else "middle"),
		"pig" if best_block.is_empty() else _describe_block(best_block),
	]
	return JSON.stringify({
		"target": target_desc,
		"angle_band": angle_band,
		"power_band": power_band,
		"note": "Collapse the support beneath the pigs rather than hitting thick stone directly.",
	})


func get_available_cards() -> String:
	var snap := get_current_snapshot()
	var cards: Array = snap.get("cards", []) as Array
	if cards.is_empty():
		return JSON.stringify({"mode": "single_player", "cards": [], "note": "Standard slingshot birds only in solo campaign."})
	return JSON.stringify({"mode": "duel", "cards": cards})


func build_nobodywho_tools() -> Array:
	if not ClassDB.class_exists(&"NobodyWhoTool"):
		return []
	var empty_schema := {"type": "object", "properties": {}, "required": []}
	var tools: Array = []
	for spec in [
		[
			"get_live_game_state",
			"Get the current Angry Birds match status including level name, birds left, alive pigs, score, and visible supports.",
			"get_live_game_state",
		],
		[
			"analyze_best_shot",
			"Analyze the current fort and suggest the best target support, angle band, and power band using natural gameplay descriptions.",
			"analyze_best_shot",
		],
		[
			"get_available_cards",
			"List available Fortress Cup power-bird cards in an online duel.",
			"get_available_cards",
		],
	]:
		var tool_obj = ClassDB.class_call_static(
			&"NobodyWhoTool",
			&"create_with_schema",
			str(spec[0]),
			str(spec[1]),
			empty_schema,
			Callable(self, str(spec[2]))
		)
		if tool_obj != null:
			tools.append(tool_obj)
	return tools


static func _describe_x(x: float) -> String:
	if x < 760.0:
		return "front"
	if x < 930.0:
		return "middle"
	return "back"


static func _describe_height(y: float) -> String:
	if y < 460.0:
		return "upper level"
	if y < 560.0:
		return "mid level"
	return "ground floor"


static func _describe_block(blk: Dictionary) -> String:
	var mat := str(blk.get("mat", "WOOD"))
	var hp_pct := int(blk.get("hp_pct", 100))
	var w := float(blk.get("w", 28.0))
	var h := float(blk.get("h", 28.0))
	var shape := "pillar" if h > w * 1.3 else ("beam" if w > h * 1.3 else "block")
	var cracked := "cracked " if hp_pct < 90 else ""
	if mat == "HIDDEN":
		return "%shidden %s" % [cracked, shape]
	return "%s%s %s" % [cracked, mat.to_lower(), shape]
