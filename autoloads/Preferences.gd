extends Node

const DEFAULT_PATH := "user://settings.cfg"
var save_path := DEFAULT_PATH
var master_volume := 0.8
var music_volume := 0.45
var effects_volume := 0.8
var fullscreen := false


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


func save_settings() -> Error:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("audio", "effects_volume", effects_volume)
	config.set_value("display", "fullscreen", fullscreen)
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
