extends RefCounted

const PAGE_SIZE := 5
const CHAPTERS := ["First flight", "High passes", "Shifting sands", "Twilight", "The summit"]
const BIOMES := [0,1,2,3,4, 5,6,7,0,1, 2,3,4,5,6, 7,0,1,2,3, 4,5,6,7,7]
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const FLIGHTS := [
	[Draft.NOVA, Draft.TRIO, Draft.ARC, Draft.TITAN, Draft.NOVA, Draft.GALE, Draft.COMET, Draft.NOVA],
	[Draft.ARC, Draft.NOVA, Draft.GALE, Draft.TRIO, Draft.NOVA, Draft.TITAN, Draft.NOVA, Draft.ARC],
	[Draft.TITAN, Draft.GALE, Draft.NOVA, Draft.ARC, Draft.TRIO, Draft.NOVA, Draft.COMET, Draft.NOVA],
	[Draft.TRIO, Draft.NOVA, Draft.COMET, Draft.NOVA, Draft.ARC, Draft.NOVA, Draft.TITAN, Draft.NOVA],
]
const LEVELS := [
	"res://scenes/game/levels/Level01.tscn",
	"res://scenes/game/levels/Level02.tscn",
	"res://scenes/game/levels/Level03.tscn",
	"res://scenes/game/levels/Level04.tscn",
	"res://scenes/game/levels/Level05.tscn",
	"res://scenes/game/levels/Level06.tscn",
	"res://scenes/game/levels/Level07.tscn",
	"res://scenes/game/levels/Level08.tscn",
	"res://scenes/game/levels/Level09.tscn",
	"res://scenes/game/levels/Level10.tscn",
	"res://scenes/game/levels/Level11.tscn",
	"res://scenes/game/levels/Level12.tscn",
	"res://scenes/game/levels/Level13.tscn",
	"res://scenes/game/levels/Level14.tscn",
	"res://scenes/game/levels/Level15.tscn",
	"res://scenes/game/levels/Level16.tscn",
	"res://scenes/game/levels/Level17.tscn",
	"res://scenes/game/levels/Level18.tscn",
	"res://scenes/game/levels/Level19.tscn",
	"res://scenes/game/levels/Level20.tscn",
	"res://scenes/game/levels/Level21.tscn",
	"res://scenes/game/levels/Level22.tscn",
	"res://scenes/game/levels/Level23.tscn",
	"res://scenes/game/levels/Level24.tscn",
	"res://scenes/game/levels/Level25.tscn",
]


static func next_level(path: String) -> String:
	var index := LEVELS.find(path)
	return LEVELS[index + 1] if index >= 0 and index + 1 < LEVELS.size() else ""


static func flock(index: int, count: int) -> Array:
	if index < PAGE_SIZE: return []
	var order: Array = FLIGHTS[(index - PAGE_SIZE) % FLIGHTS.size()].slice(0, count)
	if index == 7:
		# A reserve blast can reach the guards sheltered beneath the sky bridge.
		return [Draft.NOVA, Draft.ARC, Draft.TRIO, Draft.NOVA, Draft.GALE, Draft.NOVA]
	if index >= 15:
		# Later forts keep the blast bird in reserve.
		var slot := order.find(Draft.NOVA)
		order[slot] = Draft.COMET if index % 2 == 0 else Draft.GALE
	return order
