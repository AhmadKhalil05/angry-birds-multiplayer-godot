extends Node
## Handles optional voice bonus features: OS text-to-speech and mic WAV capture.

signal recording_timed_out

const RECORD_BUS := "Record"
const MAX_RECORD_SECONDS := 8.0

var tts_enabled := true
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


func has_tts_voice() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var voices := DisplayServer.tts_get_voices_for_language("en")
	if voices.is_empty():
		voices = DisplayServer.tts_get_voices()
	return not voices.is_empty()


func speak(text: String) -> bool:
	if not tts_enabled or DisplayServer.get_name() == "headless":
		return false
	var cleaned := text.strip_edges()
	if cleaned.is_empty():
		return false
	var voices := DisplayServer.tts_get_voices_for_language("en")
	if voices.is_empty():
		voices = DisplayServer.tts_get_voices()
	if voices.is_empty():
		return false
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(cleaned, voices[0], 60, 1.05, 1.05)
	return true


func stop_speaking() -> void:
	if DisplayServer.get_name() != "headless":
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
