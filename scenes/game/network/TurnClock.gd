extends RefCounted
## Only the host advances this clock. Tokens isolate deadlines across turns/rematches.

const SECONDS := 60.0
var turn_id := -1
var remaining := SECONDS
var _expired := false


func reset() -> void:
	turn_id = -1
	remaining = SECONDS
	_expired = false


func advance(delta: float, token: int, aiming: bool) -> bool:
	if token != turn_id:
		turn_id = token
		remaining = SECONDS
		_expired = false
	if not aiming or _expired:
		return false
	remaining = maxf(0.0, remaining - maxf(0.0, delta))
	if remaining <= 0.0:
		_expired = true
		return true
	return false


func milliseconds(token: int) -> int:
	return ceili(remaining * 1000.0) if token == turn_id else int(SECONDS * 1000.0)
