extends Node
## Play a streamed reply through the desktop TTS service and time its callbacks.
const Bridge = preload("res://scripts/ai/VoiceBridge.gd")
var events: Array[String] = []


func _record(_id: int, event: String) -> void:
	events.append(event)
	print("Speech ", event, " at ", Time.get_ticks_msec(), " ms")


func _wait_for(count: int) -> void:
	var deadline := Time.get_ticks_msec() + 8000
	while events.size() < count and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.05).timeout


func _ready() -> void:
	var voice := Bridge.new()
	add_child(voice)
	await get_tree().create_timer(0.6).timeout
	if not voice.has_tts_voice():
		print("SPEECH SKIP no desktop voice on ", DisplayServer.get_name())
		get_tree().quit()
		return
	Preferences.assistant_muted = false
	Preferences.assistant_voice = "match_bird"
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_STARTED, _record.bind("start"))
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _record.bind("end"))
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_CANCELED, _record.bind("cancel"))
	# Exercise the native player without any Coach, queue, or cancellation logic.
	var voice_id := voice._resolve_tts_voice_id(voice.get_voice_profile("red"))
	DisplayServer.tts_speak("Ready.", voice_id, 60, 1.0, 1.0, 12)
	await _wait_for(2)
	if events != ["start", "end"]:
		print("SPEECH NO_OUTPUT native control ", events)
		get_tree().quit(2)
		return
	events.clear()
	voice.narrate("Three birds left. Aim", "red", false)
	await _wait_for(1)
	voice.narrate("Three birds left. Aim low!", "red", true)
	await _wait_for(4)
	if events != ["start", "end", "start", "end"]:
		push_error("Unexpected streamed speech order %s" % [events])
		get_tree().quit(1)
		return
	voice.narrate("This longer line should stop when the player closes the coach.", "red", true)
	await _wait_for(5)
	voice.stop_speaking()
	await get_tree().create_timer(0.7).timeout
	if events.size() < 5 or events[4] != "start" or DisplayServer.tts_is_speaking():
		push_error("Speech did not start and stop as requested %s" % [events])
		get_tree().quit(1)
		return
	print("SPEECH PASS two ordered sentences and interruption on ", DisplayServer.get_name())
	get_tree().quit()
