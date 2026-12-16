class_name AudioManager
extends Node

const AtmosphereScript = preload("res://scripts/atmosphere.gd")

static var instance: AudioManager = null

# Volume settings
var master_volume: float = 0.8
var music_volume: float = 0.7
var sfx_volume: float = 0.8
var is_muted: bool = false

# Audio streams
var stream_countdown_short: AudioStreamWAV
var stream_countdown_long: AudioStreamWAV
var stream_staging: AudioStreamWAV
var stream_touchdown: AudioStreamWAV
var stream_rcs: AudioStreamWAV
var stream_alarm: AudioStreamWAV
var stream_engine_rumble: AudioStreamWAV

# Audio players
var player_sfx: AudioStreamPlayer
var player_engine: AudioStreamPlayer
var player_alarm: AudioStreamPlayer
var last_rcs_ms := 0

func _init() -> void:
	instance = self

func _ready() -> void:
	_generate_audio_streams()
	_setup_players()

func _setup_players() -> void:
	player_sfx = AudioStreamPlayer.new()
	player_sfx.name = "SFXPlayer"
	add_child(player_sfx)

	player_alarm = AudioStreamPlayer.new()
	player_alarm.name = "AlarmPlayer"
	add_child(player_alarm)

	player_engine = AudioStreamPlayer.new()
	player_engine.name = "EnginePlayer"
	player_engine.stream = stream_engine_rumble
	add_child(player_engine)
	player_engine.volume_db = -80.0 # Silent until the engine is active

func set_engine_state(throttle: float, altitude_m: float, active: bool) -> void:
	if is_muted or not active or throttle <= 0.01:
		player_engine.volume_db = -80.0
		# Stop decoding the loop while the engine is off instead of playing it silently.
		if player_engine.playing:
			player_engine.stop()
		return

	if not player_engine.playing:
		player_engine.play()

	# Throttle affects loudness and pitch
	# Higher altitude slightly thins sound transmission
	var air_trans := clampf(AtmosphereScript.get_density(altitude_m) / 1.225, 0.15, 1.0)
	var vol_linear := throttle * master_volume * sfx_volume * air_trans
	if vol_linear <= 0.001:
		player_engine.volume_db = -80.0
	else:
		player_engine.volume_db = linear_to_db(vol_linear)
	player_engine.pitch_scale = lerpf(0.7, 1.35, throttle)

func play_countdown_beep(is_liftoff: bool = false) -> void:
	if is_muted:
		return
	player_sfx.stream = stream_countdown_long if is_liftoff else stream_countdown_short
	player_sfx.volume_db = linear_to_db(master_volume * sfx_volume)
	player_sfx.pitch_scale = 1.0
	player_sfx.play()

func play_staging() -> void:
	if is_muted:
		return
	player_sfx.stream = stream_staging
	player_sfx.volume_db = linear_to_db(master_volume * sfx_volume)
	player_sfx.pitch_scale = 1.0
	player_sfx.play()

func play_touchdown() -> void:
	if is_muted:
		return
	player_sfx.stream = stream_touchdown
	player_sfx.volume_db = linear_to_db(master_volume * sfx_volume)
	player_sfx.pitch_scale = 1.0
	player_sfx.play()

func play_rcs() -> void:
	if Time.get_ticks_msec() - last_rcs_ms < 150: return
	last_rcs_ms = Time.get_ticks_msec()
	if is_muted:
		return
	var rcs_player := AudioStreamPlayer.new()
	add_child(rcs_player)
	rcs_player.stream = stream_rcs
	rcs_player.volume_db = linear_to_db(master_volume * sfx_volume * 0.4)
	rcs_player.pitch_scale = randf_range(0.9, 1.2)
	rcs_player.play()
	rcs_player.finished.connect(rcs_player.queue_free)

func set_mute(muted: bool) -> void:
	is_muted = muted
	if is_muted:
		player_engine.volume_db = -80.0
		if player_engine.playing:
			player_engine.stop()

# ----------------- Procedural Sound Synthesis -----------------

func _generate_audio_streams() -> void:
	stream_countdown_short = _synth_tone(880.0, 0.1, 0.5)
	stream_countdown_long = _synth_tone(1320.0, 0.35, 0.7)
	stream_touchdown = _synth_chord([523.25, 659.25, 783.99, 1046.5], 0.6)
	stream_staging = _synth_noise_burst(0.2, 0.8, 60.0)
	stream_rcs = _synth_noise_burst(0.08, 0.3, 400.0)
	stream_alarm = _synth_tone(750.0, 0.15, 0.6)
	stream_engine_rumble = _synth_engine_loop(0.8)

func _synth_tone(freq: float, duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := int(sample_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	var two_pi := TAU
	for i in range(sample_count):
		var t := float(i) / float(sample_rate)
		# Gentle envelope attack & release
		var env := sin(float(i) / float(sample_count) * PI)
		var val := sin(two_pi * freq * t) * env * volume
		var val_16 := int(clampf(val, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, val_16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = bytes
	return wav

func _synth_chord(freqs: Array, duration: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := int(sample_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	var num_notes := float(freqs.size())
	for i in range(sample_count):
		var t := float(i) / float(sample_rate)
		var env := pow(1.0 - (float(i) / float(sample_count)), 0.8)
		var val := 0.0
		for f in freqs:
			val += sin(TAU * float(f) * t)
		val = (val / num_notes) * env * 0.7
		var val_16 := int(clampf(val, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, val_16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = bytes
	return wav

func _synth_noise_burst(duration: float, volume: float, _filter_proxy: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := int(sample_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	var last := 0.0
	for i in range(sample_count):
		var env := pow(1.0 - (float(i) / float(sample_count)), 1.5)
		var white := randf_range(-1.0, 1.0)
		# Lowpass smoothing
		last = lerpf(last, white, 0.25)
		var val := last * env * volume
		var val_16 := int(clampf(val, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, val_16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = bytes
	return wav

func _synth_engine_loop(duration: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := int(sample_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	var lp := 0.0
	for i in range(sample_count):
		var t := float(i) / float(sample_rate)
		var sub := sin(TAU * 48.0 * t) * 0.4 + sin(TAU * 96.0 * t) * 0.2
		var noise := randf_range(-1.0, 1.0) * 0.5
		lp = lerpf(lp, noise, 0.18)
		var val := (sub + lp) * 0.8
		var val_16 := int(clampf(val, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, val_16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = sample_count
	wav.data = bytes
	return wav

func _exit_tree() -> void:
	# Stop every player, including temporary RCS players, and release streams.
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
	# The audio server releases playback objects on its mixer thread. Without one mixer
	# period to drain them, a quit in the same frame leaves the stream and its playback
	# in ObjectDB (the exit leak warning).
	OS.delay_msec(100)
	if instance == self: instance = null
