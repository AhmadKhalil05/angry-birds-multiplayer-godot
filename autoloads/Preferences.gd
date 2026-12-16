extends Node

signal assistant_settings_changed

const DEFAULT_PATH := "user://settings.cfg"
const VALID_BIRDS := ["red", "blue", "yellow", "black", "white"]
const BIRD_LABELS := {
	"red": "Red",
	"blue": "The Blues",
	"yellow": "Chuck",
	"black": "Bomb",
	"white": "Matilda",
}
const VALID_VOICE_PRESETS := ["match_bird", "crisp_alto", "deep_bass", "fast_arcade", "calm_guide", "sfx_only"]
const VOICE_LABELS := {
	"match_bird": "Match Bird",
	"crisp_alto": "Crisp & Bright",
	"deep_bass": "Deep Commander",
	"fast_arcade": "Fast Tactician",
	"calm_guide": "Calm Mentor",
	"sfx_only": "Bird Chimes Only",
}

var save_path := DEFAULT_PATH
var master_volume := 0.8
var music_volume := 0.45
var effects_volume := 0.8
var fullscreen := false
var assistant_bird := "red"
var assistant_voice := "match_bird"
var apply_bird_to_slingshot := false
var assistant_muted := false
var assistant_tts := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	load_settings()
	apply_audio()
	apply_display()


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return
	master_volume = clampf(float(config.get_value("audio", "master_volume", 0.8)), 0.0, 1.0)
	music_volume = clampf(float(config.get_value("audio", "music_volume", 0.45)), 0.0, 1.0)
	effects_volume = clampf(float(config.get_value("audio", "effects_volume", 0.8)), 0.0, 1.0)
	fullscreen = bool(config.get_value("display", "fullscreen", false))
	var saved_bird := str(config.get_value("assistant", "bird", "red")).strip_edges().to_lower()
	assistant_bird = saved_bird if VALID_BIRDS.has(saved_bird) else "red"
	var saved_voice := str(config.get_value("assistant", "voice", "match_bird")).strip_edges()
	assistant_voice = saved_voice if (VALID_VOICE_PRESETS.has(saved_voice) or saved_voice.begins_with("os:")) else "match_bird"
	apply_bird_to_slingshot = bool(config.get_value("assistant", "apply_bird_to_slingshot", false))
	assistant_muted = bool(config.get_value("assistant", "muted", false))
	assistant_tts = bool(config.get_value("assistant", "tts", true))


func save_settings() -> Error:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("audio", "effects_volume", effects_volume)
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("assistant", "bird", assistant_bird)
	config.set_value("assistant", "voice", assistant_voice)
	config.set_value("assistant", "apply_bird_to_slingshot", apply_bird_to_slingshot)
	config.set_value("assistant", "muted", assistant_muted)
	config.set_value("assistant", "tts", assistant_tts)
	return config.save(save_path)


func set_volume(channel: String, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	match channel:
		"master": master_volume = value
		"music": music_volume = value
		"effects": effects_volume = value
		_: return
	apply_audio()
	save_settings()


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	apply_display()
	save_settings()


func set_assistant_bird(bird_id: String) -> void:
	var clean := bird_id.strip_edges().to_lower()
	if not VALID_BIRDS.has(clean):
		return
	assistant_bird = clean
	save_settings()
	assistant_settings_changed.emit()


func set_assistant_voice(voice_id: String) -> void:
	var clean := voice_id.strip_edges()
	if not VALID_VOICE_PRESETS.has(clean) and not clean.begins_with("os:"):
		return
	assistant_voice = clean
	save_settings()
	assistant_settings_changed.emit()


func get_assistant_voice_name() -> String:
	if VOICE_LABELS.has(assistant_voice):
		return str(VOICE_LABELS[assistant_voice])
	if assistant_voice.begins_with("os:"):
		return assistant_voice.trim_prefix("os:")
	return "Match Bird"


func set_apply_bird_to_slingshot(enabled: bool) -> void:
	apply_bird_to_slingshot = enabled
	save_settings()
	assistant_settings_changed.emit()


func set_assistant_muted(muted: bool) -> void:
	assistant_muted = muted
	save_settings()
	assistant_settings_changed.emit()


func set_assistant_tts(enabled: bool) -> void:
	assistant_tts = enabled
	save_settings()
	assistant_settings_changed.emit()


func get_assistant_bird_name() -> String:
	return str(BIRD_LABELS.get(assistant_bird, "Red"))


func get_bird_texture_path(bird_id: String = "") -> String:
	var target := bird_id.strip_edges().to_lower()
	if not VALID_BIRDS.has(target):
		target = assistant_bird
	return "res://assets/characters/birds/%s.tres" % target


func apply_audio() -> void:
	for entry in [["Master", master_volume], ["Music", music_volume], ["SFX", effects_volume]]:
		var index := AudioServer.get_bus_index(entry[0])
		var volume: float = entry[1]
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(index, volume <= 0.0)


func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
