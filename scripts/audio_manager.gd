class_name AudioManager
extends Node

const AtmosphereScript = preload("res://scripts/atmosphere.gd")

static var instance: AudioManager = null

# Volume settings
var master_volume: float = 0.8
var sfx_volume: float = 0.8
var engine_volume := 0.8
var voice_volume := 0.8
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
var player_aero: AudioStreamPlayer
var engine_gain := 0.0
var aero_gain := 0.0
var target_engine_gain := 0.0
var target_aero_gain := 0.0
var last_rcs_ms := 0
var voice_id := ""
var announcer_enabled := true

func announce(text: String, interrupt: bool = false) -> void:
	if announcer_enabled and not is_muted and voice_id != "":
		DisplayServer.tts_speak(text, voice_id, int(master_volume * voice_volume * 100), 1.0, 1.1, 0, interrupt)


func _init() -> void:
	instance = self

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		var voices := DisplayServer.tts_get_voices_for_language("en")
		if not voices.is_empty(): voice_id = voices[0]
	_generate_audio_streams()
	_setup_players()

func _exit_tree() -> void:
	if voice_id != "": DisplayServer.tts_stop()
	# Release looping playback before the audio server shuts down, including RCS one-shots.
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
	if instance == self:
		instance = null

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
	player_engine.volume_db = -80.0 # Start silent
	player_aero = AudioStreamPlayer.new()
	player_aero.name = "AerodynamicBuffet"
	player_aero.stream = load("res://assets/audio/aero_buffet.wav")
	player_aero.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	player_aero.stream.loop_end = player_aero.stream.data.size() / 2
	player_aero.volume_db = -80.0
	add_child(player_aero)

func _process(delta: float) -> void:
	var blend := 1.0 - exp(-delta * 5.0)
	engine_gain = lerpf(engine_gain, 0.0 if is_muted else target_engine_gain, blend)
	aero_gain = lerpf(aero_gain, 0.0 if is_muted else target_aero_gain, blend)
	for pair in [[player_engine, engine_gain], [player_aero, aero_gain]]:
		var player: AudioStreamPlayer = pair[0]
		var gain: float = pair[1]
		player.volume_db = linear_to_db(maxf(gain, 0.0001))
		if gain > 0.001 and not player.playing: player.play()
		elif gain <= 0.001 and player.playing: player.stop()

func set_aerodynamic_state(pressure_pa: float, mach: float) -> void:
	var load_factor := smoothstep(5000.0, 40000.0, pressure_pa)
	var transonic := exp(-pow((mach - 1.0) / 0.28, 2.0))
	target_aero_gain = load_factor * (0.12 + 0.3 * transonic) * master_volume * sfx_volume
	player_aero.pitch_scale = 0.9 + minf(mach, 3.0) * 0.08

func set_engine_state(throttle: float, altitude_m: float, active: bool) -> void:
	if is_muted or not active or throttle <= 0.01:
		target_engine_gain = 0.0
		return

	# Throttle affects loudness and pitch
	# Higher altitude slightly thins sound transmission
	var air_trans := clampf(AtmosphereScript.get_density(altitude_m) / 1.225, 0.15, 1.0)
	target_engine_gain = sqrt(throttle) * master_volume * engine_volume * air_trans * 0.75
	# Recorded exhaust stays a broadband roar rather than shifting into a turbine whine.
	player_engine.pitch_scale = lerpf(0.94, 1.04, throttle)

func play_countdown_beep(is_liftoff: bool = false) -> void:
	if is_muted:
		return
	player_sfx.stream = stream_countdown_long if is_liftoff else stream_countdown_short
	player_sfx.volume_db = linear_to_db(master_volume * sfx_volume)
	player_sfx.pitch_scale = 1.0
	player_sfx.play()

func play_staging() -> void:
	announce("Stage separation. Booster returning. Second stage ignition.", true)
	if is_muted:
		return
	player_sfx.stream = stream_staging
	player_sfx.volume_db = linear_to_db(master_volume * sfx_volume)
	player_sfx.pitch_scale = 1.0
	player_sfx.play()

func play_touchdown() -> void:
	announce("Touchdown confirmed.")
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
	if muted and voice_id != "": DisplayServer.tts_stop()
	if is_muted:
		player_engine.stop()
		player_engine.volume_db = -80.0
		player_aero.stop()
		player_aero.volume_db = -80.0
		engine_gain = 0.0
		aero_gain = 0.0

# ----------------- Procedural Sound Synthesis -----------------

func _generate_audio_streams() -> void:
	stream_countdown_short = _synth_tone(880.0, 0.1, 0.5)
	stream_countdown_long = _synth_tone(1320.0, 0.35, 0.7)
	stream_touchdown = _synth_chord([523.25, 659.25, 783.99, 1046.5], 0.6)
	stream_staging = _synth_noise_burst(0.2, 0.8, 60.0)
	stream_rcs = _synth_noise_burst(0.08, 0.3, 400.0)
	stream_alarm = _synth_tone(750.0, 0.15, 0.6)
	stream_engine_rumble = load("res://assets/audio/launch_roar.wav")
	stream_engine_rumble.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream_engine_rumble.loop_end = stream_engine_rumble.data.size() / 2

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

