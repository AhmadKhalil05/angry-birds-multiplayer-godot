extends RefCounted
## One seeded hand for both arenas. Slot identity survives duplicate birds.
enum { NOVA, TRIO, COMET, TITAN, ARC, GALE }
const MAX_HAND := 7
const TRIGGER_TIME := 0.35
const BOOST := 1.38
const SPREAD := 0.19
const NAMES := ["Nova", "Trio", "Comet", "Titan", "Arc", "Gale"]
const COLORS := [Color("fc6949"), Color("47cbeb"), Color("ffbf32"), Color("788db0"), Color("bc88ff"), Color("40d6a0")]
const HINTS := [
	"Blasts nearby supports on contact.",
	"Splits into three birds in flight.",
	"Accelerates in flight. Aim lower.",
	"Heavy impact crushes stone.",
	"Lightning jumps between targets.",
	"Lifts a cluster of blocks on impact.",
]


static func budget(base: int, match_seed: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed ^ 0x5ca71
	return clampi(base + rng.randi_range(0, 1), 3, MAX_HAND)


static func deal(count: int, match_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	var pool := [COMET, TITAN, ARC, GALE]
	var hand := [NOVA, TRIO].slice(0, mini(2, count))
	while hand.size() < count and not pool.is_empty():
		hand.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	for i in range(hand.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp: int = hand[i]
		hand[i] = hand[j]
		hand[j] = temp
	if count > NAMES.size(): hand.append(rng.randi_range(0, NAMES.size() - 1))
	return hand


static func available(count: int, spent: int, slot: int) -> bool:
	return slot >= 0 and slot < count and (spent & (1 << slot)) == 0


static func first(count: int, spent: int) -> int:
	for slot in range(count):
		if available(count, spent, slot): return slot
	return -1


static func valid_mask(count: int, spent: int, left: int) -> bool:
	if spent < 0 or spent >= 1 << count: return false
	for slot in range(count):
		if available(count, spent, slot): left -= 1
	return left == 0
