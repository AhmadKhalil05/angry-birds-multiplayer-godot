extends RefCounted

const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const MAX_BODIES := 128


static func valid_config(config: Dictionary, roster: Array = []) -> bool:
	if not config.has_all(["match_id", "level_path", "player_ids", "starting_player_id", "birds_per_player"]):
		return false
	if not config.match_id is String or config.match_id.is_empty() or config.match_id.length() > 80:
		return false
	if not config.level_path is String or not Series.LEVELS.has(config.level_path):
		return false
	if not config.player_ids is Array or config.player_ids.size() != 2:
		return false
	var ids: Array = config.player_ids
	if not ids[0] is int or not ids[1] is int or ids[0] <= 0 or ids[1] <= 0 or ids[0] == ids[1] or not ids.has(1):
		return false
	if not config.starting_player_id is int or not ids.has(config.starting_player_id):
		return false
	if not config.birds_per_player is int or config.birds_per_player < 1 or config.birds_per_player > Draft.MAX_HAND:
		return false
	if not config.get("seed", 2043) is int:
		return false
	if not roster.is_empty() and (roster.size() != 2 or not roster.has(ids[0]) or not roster.has(ids[1])):
		return false
	if config.has("series") and not Series.valid(config.series, ids, config.level_path, false): return false
	return true


static func valid_shot(request: Dictionary) -> bool:
	if not request.has_all(["match_id", "turn_id", "pull"]):
		return false
	if not request.match_id is String or not request.turn_id is int or request.turn_id <= 0 or not request.pull is Vector2:
		return false
	if request.has("slot") and (not request.slot is int or request.slot < 0 or request.slot >= Draft.MAX_HAND):
		return false
	var pull: Vector2 = request.pull
	return pull.is_finite() and pull.length() >= 8.0 and pull.length() <= 105.01


static func valid_snapshot(snapshot: Dictionary, config: Dictionary) -> bool:
	if not snapshot.has_all(["match_id", "revision", "level_path", "phase", "current_player_id", "turn_id", "players", "bodies"]):
		return false
	if snapshot.match_id != config.get("match_id") or snapshot.level_path != config.get("level_path"):
		return false
	if not snapshot.revision is int or snapshot.revision <= 0 or not snapshot.turn_id is int or snapshot.turn_id <= 0:
		return false
	if not snapshot.phase is String or snapshot.phase not in ["AIMING", "RESOLVING", "FINISHED"]:
		return false
	if snapshot.has("time_left_ms") and (not snapshot.time_left_ms is int or snapshot.time_left_ms < 0 or snapshot.time_left_ms > 60000):
		return false
	if snapshot.has("turn_expired") and not snapshot.turn_expired is bool:
		return false
	if not snapshot.current_player_id is int:
		return false
	var ids: Array = config.get("player_ids", [])
	if not ids.has(snapshot.current_player_id) and not (snapshot.phase == "FINISHED" and snapshot.current_player_id == -1):
		return false
	if not snapshot.players is Dictionary or snapshot.players.size() != 2:
		return false
	for id in ids:
		var player = snapshot.players.get(id)
		if not player is Dictionary or not player.has_all(["name", "score", "birds_left"]):
			return false
		if not player.name is String or player.name.length() > 32 or not player.score is int or player.score < 0:
			return false
		if not player.birds_left is int or player.birds_left < 0 or player.birds_left > int(config.birds_per_player):
			return false
		if player.has("spent") and (not player.spent is int or not Draft.valid_mask(config.birds_per_player, player.spent, player.birds_left)):
			return false
		for stat in ["fortress", "pigs_left"]:
			if player.has(stat) and (not player[stat] is int or player[stat] < 0 or player[stat] > 100):
				return false
		if player.has("cleared") and not player.cleared is bool:
			return false
		if player.has("bird_bonus") and (not player.bird_bonus is int or player.bird_bonus < 0 or player.bird_bonus > 500 * int(config.birds_per_player)):
			return false
	if config.has("series"):
		if not Series.valid(snapshot.get("series"), ids, config.level_path, snapshot.phase == "FINISHED"): return false
		if snapshot.series.id != config.series.id or snapshot.series.round_index != config.series.round_index: return false
		if snapshot.phase == "FINISHED":
			var entry: Dictionary = snapshot.series.history[-1]
			if entry.match_id != snapshot.match_id: return false
			for id in ids:
				if entry.scores[id] != snapshot.players[id].score: return false
		if snapshot.series.history.slice(0, config.series.history.size()) != config.series.history: return false
	elif snapshot.has("series"): return false
	var effect = snapshot.get("effect", {})
	if not effect is Dictionary: return false
	if not effect.is_empty():
		if not effect.has_all(["turn", "owner", "kind", "at", "targets", "shards"]): return false
		if effect.turn != snapshot.turn_id or not ids.has(effect.owner): return false
		if not effect.kind is int or effect.kind < 0 or effect.kind >= Draft.NAMES.size(): return false
		if not effect.at is Vector2 or not effect.at.is_finite(): return false
		if not effect.targets is Array or effect.targets.size() > 4 or not effect.shards is Array or effect.shards.size() > 2: return false
		for point in effect.targets + effect.shards:
			if not point is Vector2 or not point.is_finite(): return false
	if not snapshot.bodies is Array or snapshot.bodies.size() > MAX_BODIES:
		return false
	var seen := {}
	for entry in snapshot.bodies:
		if not entry is Dictionary or not entry.has_all(["id", "alive", "health"]):
			return false
		if not entry.id is String or entry.id.length() > 80 or seen.has(entry.id) or not entry.alive is bool:
			return false
		seen[entry.id] = true
		if not _finite_number(entry.health) or float(entry.health) < 0.0 or float(entry.health) > 10000.0:
			return false
		if not entry.alive:
			continue
		if not entry.has_all(["kind", "position", "rotation", "motion", "ownership"]):
			return false
		if entry.kind not in ["block", "pig", "bird"] or not entry.position is Vector2 or not entry.position.is_finite():
			return false
		if entry.kind == "bird" and entry.has("slot") and (not entry.slot is int or entry.slot < 0 or entry.slot >= config.birds_per_player):
			return false
		if not _finite_number(entry.rotation) or not entry.ownership is int or not ids.has(entry.ownership):
			return false
		if not entry.motion is Dictionary or not entry.motion.has_all(["linear_velocity", "angular_velocity"]):
			return false
		if not entry.motion.linear_velocity is Vector2 or not entry.motion.linear_velocity.is_finite() or not _finite_number(entry.motion.angular_velocity):
			return false
	return true


static func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
