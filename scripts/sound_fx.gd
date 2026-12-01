class_name SoundFX
extends Node

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0


func _ready() -> void:
	for i in 8:
		var player := AudioStreamPlayer.new()
		player.volume_db = -6.0
		add_child(player)
		_players.append(player)

	_streams["ping"] = _make_tone(540.0, 220.0, 0.28, 0.35)
	_streams["pounce"] = _make_tone(240.0, 620.0, 0.22, 0.40)
	_streams["miss"] = _make_tone(190.0, 95.0, 0.30, 0.35)
	_streams["chew"] = _make_noise_burst(0.10, 0.25)
	_streams["unlock"] = _make_chord([523.25, 659.25, 783.99], 0.45, 0.35)
	_streams["clutter"] = _make_tone(780.0, 310.0, 0.14, 0.30)
	_streams["bounce"] = _make_tone(260.0, 820.0, 0.24, 0.36)
	_streams["win"] = _make_chord([523.25, 659.25, 783.99, 1046.5], 0.65, 0.40)
	_streams["lose"] = _make_tone(260.0, 110.0, 0.55, 0.40)
	_streams["step"] = _make_noise_burst(0.05, 0.12)


func play(sfx_name: String, volume_offset_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(sfx_name) or _players.is_empty():
		return
	var player := _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = _streams[sfx_name]
	player.volume_db = -6.0 + volume_offset_db
	player.pitch_scale = pitch
	player.play()


func _make_tone(freq_start: float, freq_end: float, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(max(count - 1, 1))
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := (1.0 - t) * minf(t * 25.0, 1.0)
		var sample := int(clampf(sin(phase) * env * amp, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, sample)
	return _wrap_wav(bytes)


func _make_noise_burst(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var t := float(i) / float(max(count - 1, 1))
		var env := (1.0 - t) * minf(t * 30.0, 1.0)
		var sample := int(clampf(randf_range(-1.0, 1.0) * env * amp, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, sample)
	return _wrap_wav(bytes)


func _make_chord(freqs: Array, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var inv_n := 1.0 / float(max(freqs.size(), 1))
	for i in count:
		var t := float(i) / float(max(count - 1, 1))
		var env := (1.0 - t) * minf(t * 20.0, 1.0)
		var sum := 0.0
		for f in freqs:
			sum += sin(TAU * f * (float(i) / float(SAMPLE_RATE)))
		var sample := int(clampf(sum * inv_n * env * amp, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, sample)
	return _wrap_wav(bytes)


func _wrap_wav(bytes: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
