extends Node
## Handles optional voice bonus features: OS text-to-speech and mic WAV capture.

signal recording_timed_out

const RECORD_BUS := "Record"
const MAX_RECORD_SECONDS := 8.0

var tts_enabled := true
var _spoken := ""
var _chimed := false
var is_recording := false
var _capture: AudioEffectCapture
var _mic_player: AudioStreamPlayer
var _record_timer: Timer
var _captured_frames := PackedVector2Array()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_record_timer = Timer.new()
	_record_timer.one_shot = true
	_record_timer.wait_time = MAX_RECORD_SECONDS
	_record_timer.timeout.connect(_on_record_timeout)
	add_child(_record_timer)


static func _system_speech() -> bool:
	return DisplayServer.get_name() != "headless" and OS.get_environment("AB_NO_SYSTEM_VOICE") != "1" and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)


func has_tts_voice() -> bool:
	if not _system_speech():
		return false
	return not DisplayServer.tts_get_voices().is_empty()


static func get_available_voice_options() -> Array:
	var options: Array = []
	for preset_id in Preferences.VALID_VOICE_PRESETS:
		options.append({
			"id": preset_id,
			"label": str(Preferences.VOICE_LABELS.get(preset_id, preset_id)),
		})
	if _system_speech():
		var voices := DisplayServer.tts_get_voices()
		var seen: Dictionary = {}
		for entry in voices:
			var vid := ""
			var vname := ""
			var lang := ""
			if entry is Dictionary:
				lang = str(entry.get("language", "")).to_lower()
				if not lang.is_empty() and not lang.begins_with("en"):
					continue
				vid = str(entry.get("id", "")).strip_edges()
				vname = str(entry.get("name", vid)).strip_edges()
			else:
				vid = str(entry).strip_edges()
				vname = vid
			if vid.is_empty() or seen.has(vid):
				continue
			seen[vid] = true
			options.append({
				"id": "os:" + vid,
				"label": vname.replace("Microsoft ", "").replace(" Desktop", "").left(28),
			})
	return options


func get_voice_profile(bird_id: String = "", voice_preset: String = "") -> Dictionary:
	var key := bird_id if not bird_id.is_empty() else Preferences.assistant_bird
	var bird_pitch := 1.0
	var bird_rate := 1.05
	match key:
		"blue":
			bird_pitch = 1.32
			bird_rate = 1.22
		"yellow":
			bird_pitch = 1.15
			bird_rate = 1.35
		"black":
			bird_pitch = 0.72
			bird_rate = 0.88
		"white":
			bird_pitch = 1.18
			bird_rate = 0.98

	var preset := voice_preset if not voice_preset.is_empty() else Preferences.assistant_voice
	if preset.begins_with("os:"):
		return {
			"pitch": 1.0,
			"rate": 1.05,
			"chime": "ai_chime_match_bird",
			"voice_id": preset.trim_prefix("os:"),
			"prefer": [],
			"tts": true,
		}
	match preset:
		"crisp_alto":
			return {
				"pitch": 1.24,
				"rate": 1.08,
				"chime": "ai_chime_crisp_alto",
				"prefer": ["zira", "hazel", "eva", "susan", "aria", "jenny", "female"],
				"tts": true,
			}
		"deep_bass":
			return {
				"pitch": 0.78,
				"rate": 0.92,
				"chime": "ai_chime_deep_bass",
				"prefer": ["david", "mark", "george", "richard", "guy", "daniel", "male"],
				"tts": true,
			}
		"fast_arcade":
			return {
				"pitch": 1.12,
				"rate": 1.28,
				"chime": "ai_chime_fast_arcade",
				"prefer": [],
				"tts": true,
			}
		"calm_guide":
			return {
				"pitch": 0.94,
				"rate": 0.90,
				"chime": "ai_chime_calm_guide",
				"prefer": [],
				"tts": true,
			}
		"sfx_only":
			return {
				"pitch": 1.0,
				"rate": 1.0,
				"chime": "ai_chime_sfx_only",
				"prefer": [],
				"tts": false,
			}
		_:
			return {
				"pitch": bird_pitch,
				"rate": bird_rate,
				"chime": "ai_chime_match_bird",
				"prefer": [],
				"tts": true,
			}


func _resolve_tts_voice_id(profile: Dictionary) -> String:
	var explicit := str(profile.get("voice_id", "")).strip_edges()
	var voices := DisplayServer.tts_get_voices_for_language("en")
	var use_all := voices.is_empty()
	for entry in DisplayServer.tts_get_voices():
		var id := str(entry.get("id", ""))
		if id.is_empty():
			continue
		if id == explicit:
			return id
		if use_all:
			voices.append(id)
	if voices.is_empty():
		return ""
	var prefer: Array = profile.get("prefer", [])
	if not prefer.is_empty():
		for entry in DisplayServer.tts_get_voices():
			if not (entry is Dictionary):
				continue
			var vid := str(entry.get("id", ""))
			if not voices.has(vid):
				continue
			var vname := str(entry.get("name", "")).to_lower()
			for hint in prefer:
				if str(hint) in vname:
					return vid
	return str(voices[0])


# The UI receives cumulative text. Wait for a complete sentence and avoid
# splitting decimals or repeating a prefix when the terminal reply arrives.
func next_chunk(text: String, final: bool) -> String:
	var clean := " ".join(text.replace("\n", " ").split(" ", false)).strip_edges()
	if not clean.begins_with(_spoken) or clean.begins_with("{") or clean.contains("<think"):
		return ""
	var end := clean.length() if final else _spoken.length()
	if not final:
		for i in range(_spoken.length(), clean.length() - 1):
			if clean[i] in [".", "!", "?", "؟"] and clean[i + 1] == " ":
				end = i + 1
	var chunk := clean.substr(_spoken.length(), end - _spoken.length()).strip_edges()
	_spoken = clean.left(end)
	return chunk


func narrate(text: String, bird_id: String, final: bool) -> void:
	var chunk := next_chunk(text, final)
	if not chunk.is_empty():
		speak(chunk, bird_id)
	if final:
		_spoken = ""
		_chimed = false


func speak(text: String, bird_id: String = "") -> bool:
	if Preferences.assistant_muted or not _system_speech():
		return false
	var cleaned := text.strip_edges()
	if cleaned.is_empty():
		return false
	var profile := get_voice_profile(bird_id)
	var chime := str(profile.get("chime", "ai_chime_match_bird"))
	var chime_only := not bool(profile.get("tts", true))
	if not tts_enabled and not chime_only:
		return false
	if not _chimed:
		DisplayServer.tts_stop()
		AudioManager.play_sound(chime)
		_chimed = true
	if chime_only:
		return true
	var voice_id := _resolve_tts_voice_id(profile)
	if voice_id.is_empty():
		return false
	DisplayServer.tts_speak(cleaned, voice_id, 60, float(profile.get("pitch", 1.0)), float(profile.get("rate", 1.05)))
	return true


static func preview_sound_set(bird_id: String = "", voice_preset: String = "") -> void:
	var bridge := new()
	var profile := bridge.get_voice_profile(bird_id, voice_preset)
	AudioManager.play_sound(str(profile.get("chime", "ai_chime_match_bird")))
	if _system_speech() and bool(profile.get("tts", true)):
		var voice_id := bridge._resolve_tts_voice_id(profile)
		if not voice_id.is_empty():
			DisplayServer.tts_stop()
			DisplayServer.tts_speak(
				"Ready to launch with %s!" % Preferences.get_assistant_bird_name(),
				voice_id,
				60,
				float(profile.get("pitch", 1.0)),
				float(profile.get("rate", 1.05))
			)
	bridge.free()


func _exit_tree() -> void:
	stop_speaking()


func stop_speaking() -> void:
	_spoken = ""
	_chimed = false
	if _system_speech():
		DisplayServer.tts_stop()


func can_record() -> bool:
	return DisplayServer.get_name() != "headless" and bool(ProjectSettings.get_setting("audio/driver/enable_input", false))


func start_recording() -> bool:
	if is_recording or not can_record():
		return false
	if OS.has_feature("android") or OS.has_feature("ios"):
		if not OS.get_granted_permissions().has("android.permission.RECORD_AUDIO"):
			OS.request_permission("android.permission.RECORD_AUDIO")
			return false
	if not _ensure_mic_pipeline():
		return false
	_captured_frames.clear()
	_capture.clear_buffer()
	_mic_player.play()
	if not _mic_player.playing:
		return false
	is_recording = true
	_record_timer.start()
	return true


func stop_and_encode_wav() -> PackedByteArray:
	if not is_recording:
		return PackedByteArray()
	_record_timer.stop()
	_drain_capture()
	if is_instance_valid(_mic_player):
		_mic_player.stop()
	is_recording = false
	if _captured_frames.is_empty():
		return PackedByteArray()
	return encode_pcm16_wav(_captured_frames, int(round(AudioServer.get_mix_rate())))


func cancel_recording() -> void:
	_record_timer.stop()
	is_recording = false
	_captured_frames.clear()
	if is_instance_valid(_mic_player):
		_mic_player.stop()
	if is_instance_valid(_capture):
		_capture.clear_buffer()


func _process(_delta: float) -> void:
	if is_recording:
		_drain_capture()


func _drain_capture() -> void:
	if not is_instance_valid(_capture):
		return
	var available := _capture.get_frames_available()
	if available > 0:
		_captured_frames.append_array(_capture.get_buffer(available))


func _on_record_timeout() -> void:
	if is_recording:
		recording_timed_out.emit()


func _ensure_mic_pipeline() -> bool:
	var bus_idx := AudioServer.get_bus_index(RECORD_BUS)
	if bus_idx == -1:
		AudioServer.add_bus()
		bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_idx, RECORD_BUS)
		AudioServer.set_bus_mute(bus_idx, true)
		var fx := AudioEffectCapture.new()
		fx.buffer_length = 2.0
		AudioServer.add_bus_effect(bus_idx, fx)
		_capture = fx
	else:
		AudioServer.set_bus_mute(bus_idx, true)
		_capture = null
		for i in range(AudioServer.get_bus_effect_count(bus_idx)):
			var effect := AudioServer.get_bus_effect(bus_idx, i)
			if effect is AudioEffectCapture:
				_capture = effect
				break
		if _capture == null:
			_capture = AudioEffectCapture.new()
			AudioServer.add_bus_effect(bus_idx, _capture)

	if not is_instance_valid(_mic_player):
		_mic_player = AudioStreamPlayer.new()
		_mic_player.bus = RECORD_BUS
		_mic_player.stream = AudioStreamMicrophone.new()
		add_child(_mic_player)
	return is_instance_valid(_capture) and is_instance_valid(_mic_player)


static func encode_pcm16_wav(frames: PackedVector2Array, sample_rate: int = 44100) -> PackedByteArray:
	var rate := maxi(8000, sample_rate)
	var sample_count := frames.size()
	var data_size := sample_count * 2
	var wav := PackedByteArray()
	wav.resize(44 + data_size)

	# RIFF header
	wav[0] = 0x52; wav[1] = 0x49; wav[2] = 0x46; wav[3] = 0x46
	wav.encode_u32(4, 36 + data_size)
	wav[8] = 0x57; wav[9] = 0x41; wav[10] = 0x56; wav[11] = 0x45

	# fmt chunk (PCM = 1, mono = 1 channel, 16-bit)
	wav[12] = 0x66; wav[13] = 0x6D; wav[14] = 0x74; wav[15] = 0x20
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 1)
	wav.encode_u16(22, 1)
	wav.encode_u32(24, rate)
	wav.encode_u32(28, rate * 2)
	wav.encode_u16(32, 2)
	wav.encode_u16(34, 16)

	# data chunk
	wav[36] = 0x64; wav[37] = 0x61; wav[38] = 0x74; wav[39] = 0x61
	wav.encode_u32(40, data_size)

	for i in range(sample_count):
		var mono := clampf((frames[i].x + frames[i].y) * 0.5, -1.0, 1.0)
		wav.encode_s16(44 + i * 2, roundi(mono * 32767.0))

	return wav
