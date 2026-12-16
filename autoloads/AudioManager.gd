extends Node

const SOUNDS := {
	"click": "res://assets/audio/ui/click_001.ogg",
	"hover": "res://assets/audio/ui/tick_001.ogg",
	"launch": "res://assets/audio/gameplay/launch.wav",
	"stretch": "res://assets/audio/gameplay/stretch.wav",
	"nova": "res://assets/audio/gameplay/nova.wav",
	"trio": "res://assets/audio/gameplay/trio.wav",
	"comet": "res://assets/audio/gameplay/comet.wav",
	"titan": "res://assets/audio/gameplay/titan.wav",
	"arc": "res://assets/audio/gameplay/arc.wav",
	"gale": "res://assets/audio/gameplay/gale.wav",
	"hit": "res://assets/audio/gameplay/wood_hit.wav",
	"wood": "res://assets/audio/gameplay/wood_hit.wav",
	"glass": "res://assets/audio/gameplay/glass_break.wav",
	"stone": "res://assets/audio/gameplay/stone_hit.wav",
	"pig": "res://assets/audio/gameplay/pig_pop.wav",
	"victory": "res://assets/audio/gameplay/victory.wav",
	"defeat": "res://assets/audio/gameplay/defeat.wav",
	"ai_chime_match_bird": "res://assets/audio/ui/question_001.ogg",
	"ai_chime_crisp_alto": "res://assets/audio/ui/confirmation_002.ogg",
	"ai_chime_deep_bass": "res://assets/audio/ui/bong_001.ogg",
	"ai_chime_fast_arcade": "res://assets/audio/ui/maximize_004.ogg",
	"ai_chime_calm_guide": "res://assets/audio/ui/open_002.ogg",
	"ai_chime_sfx_only": "res://assets/audio/ui/pluck_002.ogg",
}
const TRACKS := {
	"menu": "res://assets/audio/music/monkeys-spinning-monkeys.ogg",
	"game": "res://assets/audio/music/wholesome.ogg",
}
var music: AudioStreamPlayer
var _effects: Array[AudioStreamPlayer] = []
var _track := ""
var _next_effect := 0
var _last_impact: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	music.volume_db = -9.0
	add_child(music)
	for _index in range(8):
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		player.volume_db = -8.0
		add_child(player)
		_effects.append(player)


func play_music(track: String) -> void:
	if track == _track and music.playing:
		return
	if not TRACKS.has(track):
		return
	_track = track
	music.stop()
	var stream := load(TRACKS[track]) as AudioStreamOggVorbis
	stream.loop = true
	music.stream = stream
	if DisplayServer.get_name() != "headless":
		music.play()


func play_sound(sound: String) -> void:
	if not SOUNDS.has(sound):
		return
	if sound in ["wood", "glass", "stone", "hit", "pig"]:
		var now := Time.get_ticks_msec()
		if now - int(_last_impact.get(sound, -1000)) < 45: return
		_last_impact[sound] = now
	var player := _effects[_next_effect]
	_next_effect = (_next_effect + 1) % _effects.size()
	player.stream = load(SOUNDS[sound]) as AudioStream
	if DisplayServer.get_name() != "headless":
		player.play()


func _exit_tree() -> void:
	music.stop()
	music.stream = null
	for player in _effects:
		player.stop()
		player.stream = null
