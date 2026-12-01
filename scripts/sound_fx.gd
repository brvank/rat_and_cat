class_name SoundFX
extends Node

const SAMPLE_RATE := 22050
const SFX_BASE_DB := -6.0
const MUSIC_BASE_DB := -14.0
const MUSIC_DUCK_DB := -23.0
const SETTINGS_PATH := "user://audio_settings.cfg"

var music_enabled: bool = true
var sfx_enabled: bool = true

var _streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0

var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _active_music_idx: int = 0
var _current_music_state: String = ""
var _music_ducked: bool = false
var _crossfade_alpha: float = 1.0
var _crossfade_speed: float = 1.25


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	for i in 12:
		var player := AudioStreamPlayer.new()
		player.volume_db = SFX_BASE_DB
		add_child(player)
		_players.append(player)

	_music_a = AudioStreamPlayer.new()
	_music_a.name = "MusicPlayerA"
	_music_a.volume_db = -60.0
	add_child(_music_a)

	_music_b = AudioStreamPlayer.new()
	_music_b.name = "MusicPlayerB"
	_music_b.volume_db = -60.0
	add_child(_music_b)

	_build_sfx_bank()
	_build_music_bank()
	load_settings()


func _process(delta: float) -> void:
	var target_db := MUSIC_DUCK_DB if _music_ducked else MUSIC_BASE_DB
	_crossfade_alpha = minf(_crossfade_alpha + delta * _crossfade_speed, 1.0)

	var incoming := _music_a if _active_music_idx == 0 else _music_b
	var outgoing := _music_b if _active_music_idx == 0 else _music_a

	if incoming != null and incoming.playing:
		incoming.volume_db = lerpf(-45.0, target_db, _crossfade_alpha)
	if outgoing != null and outgoing.playing:
		outgoing.volume_db = lerpf(target_db, -55.0, _crossfade_alpha)
		if _crossfade_alpha >= 0.99:
			outgoing.stop()


func set_music_state(state_name: String, force_restart: bool = false) -> void:
	if not _music_streams.has(state_name):
		return
	if state_name == _current_music_state and not force_restart:
		if music_enabled and _music_a != null and _music_b != null and not _music_a.playing and not _music_b.playing:
			pass
		else:
			return

	_current_music_state = state_name
	if not music_enabled:
		return

	_active_music_idx = 1 - _active_music_idx
	_crossfade_alpha = 0.0

	var next_player := _music_a if _active_music_idx == 0 else _music_b
	next_player.stream = _music_streams[state_name]
	next_player.volume_db = -45.0
	next_player.play()


func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	if not music_enabled:
		if _music_a:
			_music_a.stop()
		if _music_b:
			_music_b.stop()
	elif not _current_music_state.is_empty():
		set_music_state(_current_music_state, true)
	save_settings()


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	if not sfx_enabled:
		for p in _players:
			if p:
				p.stop()
	save_settings()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_enabled", music_enabled)
	cfg.set_value("audio", "sfx_enabled", sfx_enabled)
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		music_enabled = bool(cfg.get_value("audio", "music_enabled", true))
		sfx_enabled = bool(cfg.get_value("audio", "sfx_enabled", true))


func set_music_ducked(ducked: bool) -> void:
	_music_ducked = ducked


func stop_music() -> void:
	_current_music_state = ""
	if _music_a:
		_music_a.stop()
	if _music_b:
		_music_b.stop()


func play(sfx_name: String, volume_offset_db: float = 0.0, pitch: float = 1.0) -> void:
	if not sfx_enabled or not _streams.has(sfx_name) or _players.is_empty():
		return
	var player := _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = _streams[sfx_name]
	player.volume_db = SFX_BASE_DB + volume_offset_db
	player.pitch_scale = pitch
	player.play()


func play_spatial(
	sfx_name: String,
	world_pos: Vector3,
	listeners: Array[Vector3],
	max_dist: float = 18.0,
	volume_offset_db: float = 0.0,
	pitch: float = 1.0
) -> void:
	if listeners.is_empty():
		play(sfx_name, volume_offset_db, pitch)
		return
	var min_d := INF
	for lp in listeners:
		min_d = minf(min_d, lp.distance_to(world_pos))
	if min_d > max_dist:
		return
	var atten_db := -24.0 * clampf(min_d / maxf(max_dist, 1.0), 0.0, 1.0)
	play(sfx_name, volume_offset_db + atten_db, pitch)


func _build_sfx_bank() -> void:
	var fallback := {
		"ping": _make_tone(540.0, 220.0, 0.28, 0.35),
		"pounce": _make_tone(240.0, 620.0, 0.22, 0.42),
		"miss": _make_tone(190.0, 95.0, 0.30, 0.35),
		"chew": _make_noise_burst(0.10, 0.26),
		"unlock": _make_chord([523.25, 659.25, 783.99], 0.45, 0.36),
		"clutter": _make_tone(780.0, 310.0, 0.14, 0.30),
		"bounce": _make_tone(260.0, 820.0, 0.24, 0.36),
		"creak": _make_tone(175.0, 245.0, 0.22, 0.28),
		"win": _make_chord([523.25, 659.25, 783.99, 1046.5], 0.65, 0.40),
		"lose": _make_tone(260.0, 110.0, 0.55, 0.40),
		"step": _make_noise_burst(0.05, 0.12),
		"step_rat": _make_noise_burst(0.038, 0.12),
		"step_cat": _make_tone(135.0, 72.0, 0.065, 0.20),
		"rat_jump": _make_tone(420.0, 860.0, 0.13, 0.25),
		"cat_jump": _make_tone(190.0, 420.0, 0.18, 0.30),
		"land_soft": _make_tone(190.0, 110.0, 0.07, 0.18),
		"land_heavy": _make_tone(130.0, 58.0, 0.13, 0.32),
		"squeeze": _make_noise_burst(0.11, 0.16),
		"climb": _make_noise_burst(0.06, 0.15),
		"catch": _make_chord([220.0, 277.18, 164.81], 0.32, 0.42),
		"escape": _make_chord([659.25, 783.99, 1046.5, 1318.5], 0.50, 0.38),
		"rescue": _make_chord([440.0, 554.37, 659.25], 0.35, 0.34),
		"warning": _make_tone(440.0, 310.0, 0.28, 0.32),
		"countdown": _make_tone(880.0, 820.0, 0.075, 0.22),
		"ui_click": _make_tone(640.0, 420.0, 0.045, 0.22),
		"ui_confirm": _make_chord([523.25, 783.99], 0.16, 0.26),
		"pause": _make_tone(440.0, 290.0, 0.12, 0.24),
	}

	for key in fallback.keys():
		var ext_stream := AssetLibrary.try_load_audio(key)
		_streams[key] = ext_stream if ext_stream != null else fallback[key]


func _build_music_bank() -> void:
	# 8-step sneaky pizzicato menu groove (~104 BPM)
	var menu_loop := _make_music_loop(
		104.0,
		[146.83, 0.0, 146.83, 220.0, 174.61, 0.0, 196.0, 164.81,
		 146.83, 0.0, 146.83, 220.0, 261.63, 0.0, 220.0, 196.0],
		[293.66, 0.0, 349.23, 0.0, 440.0, 392.0, 349.23, 329.63,
		 293.66, 0.0, 329.63, 349.23, 523.25, 0.0, 440.0, 392.0],
		0.14, 0.05
	)

	# Stealth sneaking tension (~114 BPM, sparse ticking pulse)
	var stealth_loop := _make_music_loop(
		114.0,
		[110.0, 0.0, 0.0, 110.0, 130.81, 0.0, 146.83, 0.0,
		 110.0, 0.0, 0.0, 110.0, 164.81, 0.0, 146.83, 130.81],
		[0.0, 220.0, 0.0, 261.63, 0.0, 293.66, 0.0, 246.94,
		 0.0, 220.0, 261.63, 0.0, 329.63, 0.0, 293.66, 0.0],
		0.13, 0.07
	)

	# Final 60s hurry tension (~132 BPM)
	var hurry_loop := _make_music_loop(
		132.0,
		[130.81, 130.81, 196.0, 130.81, 155.56, 155.56, 196.0, 174.61,
		 130.81, 130.81, 196.0, 130.81, 207.65, 196.0, 174.61, 155.56],
		[523.25, 0.0, 622.25, 587.33, 523.25, 0.0, 392.0, 466.16,
		 523.25, 587.33, 622.25, 0.0, 698.46, 622.25, 587.33, 466.16],
		0.15, 0.09
	)

	# High-speed chase theme (~152 BPM, energetic ostinato)
	var chase_loop := _make_music_loop(
		152.0,
		[146.83, 146.83, 220.0, 146.83, 174.61, 174.61, 220.0, 196.0,
		 146.83, 146.83, 293.66, 220.0, 261.63, 220.0, 196.0, 174.61],
		[587.33, 659.25, 698.46, 587.33, 880.0, 783.99, 698.46, 659.25,
		 587.33, 698.46, 880.0, 783.99, 1046.5, 880.0, 783.99, 659.25],
		0.18, 0.12
	)

	var fallback_music := {
		"menu": menu_loop,
		"stealth": stealth_loop,
		"hurry": hurry_loop,
		"chase": chase_loop,
	}

	for state_key in fallback_music.keys():
		var ext_music := AssetLibrary.try_load_audio("music_" + state_key)
		_music_streams[state_key] = ext_music if ext_music != null else fallback_music[state_key]


func _make_music_loop(
	bpm: float,
	bass_notes: Array,
	lead_notes: Array,
	amp: float,
	perc_amp: float
) -> AudioStreamWAV:
	var step_sec := (60.0 / bpm) * 0.5 # 8th-note steps
	var step_count := maxi(bass_notes.size(), lead_notes.size())
	var samples_per_step := int(roundf(step_sec * float(SAMPLE_RATE)))
	var total_samples := step_count * samples_per_step
	var bytes := PackedByteArray()
	bytes.resize(total_samples * 2)

	var bass_phase := 0.0
	var lead_phase := 0.0
	for s in step_count:
		var bf := float(bass_notes[s % bass_notes.size()])
		var lf := float(lead_notes[s % lead_notes.size()])
		var has_perc := perc_amp > 0.001 and (s % 2 == 1)
		for i in samples_per_step:
			var t := float(i) / float(maxi(samples_per_step - 1, 1))
			var env := (1.0 - t) * (1.0 - t) * minf(t * 28.0, 1.0)
			var mix := 0.0

			if bf > 1.0:
				bass_phase += TAU * bf / float(SAMPLE_RATE)
				# Warm triangle-like blend for bass clarity on laptop & phone speakers
				var b_wave := sin(bass_phase) * 0.72 + sin(bass_phase * 2.0) * 0.28
				mix += b_wave * env * amp
			else:
				bass_phase = 0.0

			if lf > 1.0:
				lead_phase += TAU * lf / float(SAMPLE_RATE)
				var l_env := pow(1.0 - t, 1.5) * minf(t * 36.0, 1.0)
				mix += sin(lead_phase) * l_env * (amp * 0.65)
			else:
				lead_phase = 0.0

			if has_perc:
				var p_env := pow(1.0 - t, 4.5) * minf(t * 45.0, 1.0)
				mix += randf_range(-1.0, 1.0) * p_env * perc_amp

			var idx := (s * samples_per_step + i) * 2
			var sample := int(clampf(mix, -1.0, 1.0) * 32767.0)
			bytes.encode_s16(idx, sample)

	var wav := _wrap_wav(bytes)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total_samples
	return wav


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
