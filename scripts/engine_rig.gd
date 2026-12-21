extends Node
## Round 4 engine rig: ONE scene and script shared by the stack, booster and ship.
## Only the viewed vehicle is audible. Three seamless PCM loops (low rumble,
## mid roar, high air) follow throttle and ambient pressure. Low always follows
## throttle; mid and high follow throttle x pressure, so in vacuum (or on an
## airless world such as the Moon) only the low rumble plays. Layer gains are
## smoothed (~80 ms), pitch moves at most +-6% with throttle, ignition fades in
## in 0.20 s, cutoff / landing / reset / results fade out in <= 300 ms and stop,
## pause fades the rig out and pauses the loops, and a viewed-vehicle switch
## crossfades in 100 ms. Audio never changes physics.

signal ignite
signal shutdown

const LAYER_STREAMS := [
	"res://assets/audio/engine_low.wav",
	"res://assets/audio/engine_mid.wav",
	"res://assets/audio/engine_high.wav",
]
# Per-layer trims relative to the Engine bus trim. Tuned so the Engine bus meter
# peaks between -10 and -3 dB at full throttle at sea level with default settings.
const LAYER_TRIM_DB: Array[float] = [-1.5, -4.5, -7.5]
const LAYER_BASE_PITCH: Array[float] = [1.0, 1.0, 1.0]
const SMOOTH_TAU_S := 0.08
const FADE_IN_S := 0.20
const FADE_OUT_S := 0.25
const PAUSE_FADE_S := 0.18
const SWITCH_XFADE_S := 0.10
const PITCH_RANGE := 0.06
const SILENCE_DB := -80.0
const MIN_GAIN := 0.0005

var layers: Array[AudioStreamPlayer] = []
var _target_id: int = 0
var _throttle: float = 0.0
var _air: float = 1.0
var _active: bool = false
var _audible: bool = false
var _paused: bool = false
var _web_suspended: bool = false
var playback_enabled: bool = true
var _gains: Array[float] = [0.0, 0.0, 0.0]
var _env: float = 0.0
var _fading_out: bool = false
var _fade_from: Array[float] = [0.0, 0.0, 0.0]
var _fade_t: float = 0.0
var _fade_dur: float = FADE_OUT_S
var _pause_pending: bool = false
var _suspended_layers: Array[bool] = []
var _xfade_from: Array[float] = [0.0, 0.0, 0.0]
var _xfade_t: float = 0.0
var _pitch: float = 1.0
var _shutdown_emitted: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	playback_enabled = DisplayServer.get_name() != "headless" and not OS.has_feature("headless")
	layers.clear()
	for node_name in ["Low", "Mid", "High"]:
		var player := get_node_or_null(node_name) as AudioStreamPlayer
		if player == null:
			player = AudioStreamPlayer.new()
			player.name = node_name
			add_child(player)
		player.bus = "Engine"
		player.volume_db = SILENCE_DB
		player.pitch_scale = 1.0
		layers.append(player)
	for i in layers.size():
		layers[i].stream = _load_layer_stream(i)
		if layers[i].stream == null:
			push_warning("AETHER_AUDIO engine loop missing: " + str(LAYER_STREAMS[i]))

func set_playback_allowed(allowed: bool) -> void:
	playback_enabled = allowed

func _load_layer_stream(index: int) -> AudioStream:
	var path: String = str(LAYER_STREAMS[index])
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is AudioStream:
		return res as AudioStream
	return null

# ------------------------------------------------------------------ public API

## Called every frame by the audio layer with the viewed vehicle's state.
func set_state(vehicle_id: int, throttle: float, air_ratio: float) -> void:
	if _paused:
		return
	throttle = clampf(throttle, 0.0, 1.0)
	air_ratio = clampf(air_ratio, 0.0, 1.0)
	var want_active := throttle > 0.005
	if vehicle_id != _target_id and vehicle_id != 0:
		var had_target := _target_id != 0
		_target_id = vehicle_id
		if had_target and _audible and not _fading_out:
			_xfade_from = _gains.duplicate()
			_xfade_t = SWITCH_XFADE_S
	_throttle = throttle
	_air = air_ratio
	if want_active and not _active:
		_activate()
	elif not want_active and _active:
		_deactivate()
	_active = want_active

## Cut the rig on landing, reset, results or leaving the flight (fade <= 300 ms, stop).
func cut() -> void:
	if _paused:
		# Resume the normal processing path so the cut fade can finish.
		_paused = false
		_pause_pending = false
		for layer in layers:
			if layer != null and layer.stream != null and layer.stream_paused:
				layer.stream_paused = false
	var was_sounding := _active or _audible or _any_playing()
	_active = false
	_throttle = 0.0
	if not was_sounding:
		return
	if not _shutdown_emitted:
		_shutdown_emitted = true
		shutdown.emit()
	_begin_fade_out(FADE_OUT_S, false)

## Pause pauses the rig: fade to silence (<= 0.3 s), then hold the loops paused.
func set_paused(paused: bool) -> void:
	if paused == _paused:
		return
	if paused:
		_paused = true
		if _audible and not _fading_out:
			_begin_fade_out(PAUSE_FADE_S, true)
		elif _fading_out:
			_pause_pending = true
	else:
		_paused = false
		_pause_pending = false
		_fading_out = false
		# stream_paused makes playing == false, so resume every layer that was held.
		for layer in layers:
			if layer != null and layer.stream != null and layer.stream_paused:
				layer.stream_paused = false
		if _audible:
			_xfade_from = _gains.duplicate()
			_xfade_t = 0.0
			_env = 0.0

## Web tab hide/show or mobile background/foreground: hold the loops paused, never restart them.
func set_suspended(suspended: bool) -> void:
	if suspended == _web_suspended:
		return
	_web_suspended = suspended
	if suspended:
		_suspended_layers.clear()
		for layer in layers:
			# Only hold layers that are currently sounding (not already paused by Pause).
			var sounding := layer != null and layer.stream != null and layer.playing and not layer.stream_paused
			_suspended_layers.append(sounding)
			if sounding:
				layer.stream_paused = true
	else:
		for i in layers.size():
			if i < _suspended_layers.size() and _suspended_layers[i]:
				var layer := layers[i]
				if layer != null and layer.stream != null and layer.stream_paused:
					layer.stream_paused = false
		_suspended_layers.clear()

## Full reset on mission (re)start: stop every loop, clear smoothing state.
func reset() -> void:
	_fading_out = false
	_pause_pending = false
	_shutdown_emitted = false
	_audible = false
	_active = false
	_paused = false
	_target_id = 0
	_throttle = 0.0
	_air = 1.0
	_env = 0.0
	_xfade_t = 0.0
	for i in 3:
		_gains[i] = 0.0
		_fade_from[i] = 0.0
		_xfade_from[i] = 0.0
	for layer in layers:
		if layer != null:
			layer.stop()
			layer.stream_paused = false
			layer.volume_db = SILENCE_DB
			layer.pitch_scale = 1.0
	_pitch = 0.94

# ------------------------------------------------------------------ internals

func _activate() -> void:
	_active = true
	_fading_out = false
	_pause_pending = false
	_shutdown_emitted = false
	_env = 0.0
	_xfade_t = 0.0
	_xfade_from = _gains.duplicate()
	_audible = true
	for layer in layers:
		if layer.stream != null:
			layer.stream_paused = false
			if not layer.playing and playback_enabled:
				layer.play()
	ignite.emit()

func _deactivate() -> void:
	if not _shutdown_emitted:
		_shutdown_emitted = true
		shutdown.emit()
	if not _fading_out:
		_begin_fade_out(FADE_OUT_S, false)

func _begin_fade_out(duration: float, to_pause: bool) -> void:
	_fading_out = true
	_fade_t = 0.0
	_fade_dur = maxf(duration, 0.01)
	_fade_from = _gains.duplicate()
	_pause_pending = to_pause
	_env = 0.0
	_xfade_t = 0.0

func _finish_fade_out() -> void:
	_fading_out = false
	_env = 0.0
	for i in 3:
		_gains[i] = 0.0
	if _pause_pending:
		_pause_pending = false
		for layer in layers:
			if layer.playing:
				layer.stream_paused = true
		_apply_players()
		return
	_stop_layers()

func _stop_layers() -> void:
	_audible = false
	_xfade_t = 0.0
	for layer in layers:
		if layer != null:
			layer.stop()
			layer.stream_paused = false
			layer.volume_db = SILENCE_DB

func _any_playing() -> bool:
	for layer in layers:
		if layer != null and layer.playing:
			return true
	return false

func _process(delta: float) -> void:
	if _web_suspended:
		return
	if _fading_out:
		_fade_t += delta
		var k := clampf(_fade_t / _fade_dur, 0.0, 1.0)
		for i in _gains.size():
			_gains[i] = _fade_from[i] * (1.0 - k)
		if k >= 1.0:
			_finish_fade_out()
		else:
			_apply_players()
		return
	if _paused or not _audible:
		return
	# Ignition / resume ramp: 0 -> 1 over FADE_IN_S (0.20 s).
	_env = minf(1.0, _env + delta / FADE_IN_S)
	var th := _throttle
	var air := _air
	# Low follows throttle at all altitudes; mid = throttle x pressure;
	# high = throttle x pressure and strongest near the ground.
	var target_low := th
	var target_mid := th * air
	var target_high := th * air * (0.35 + 0.65 * air)
	var desired: Array[float] = [target_low * _env, target_mid * _env, target_high * _env]
	var smooth_k := 1.0 - exp(-delta / SMOOTH_TAU_S)
	for i in 3:
		_gains[i] = lerpf(_gains[i], desired[i], smooth_k)
	# 100 ms crossfade when the viewed vehicle changes.
	if _xfade_t > 0.0:
		_xfade_t = maxf(0.0, _xfade_t - delta)
		var xk := _xfade_t / SWITCH_XFADE_S
		for i in 3:
			_gains[i] = lerpf(desired[i], _xfade_from[i], xk)
	# Pitch moves at most +-6% around each loop's base with throttle.
	_pitch = clampf(1.0 + PITCH_RANGE * (2.0 * th - 1.0), 1.0 - PITCH_RANGE, 1.0 + PITCH_RANGE)
	for i in 3:
		if layers[i] != null:
			layers[i].pitch_scale = clampf(LAYER_BASE_PITCH[i] * _pitch, 1.0 - PITCH_RANGE, 1.0 + PITCH_RANGE)
	_apply_players()

func _apply_players() -> void:
	for i in layers.size():
		var layer := layers[i]
		if layer == null:
			continue
		var g: float = _gains[i]
		if g <= MIN_GAIN:
			layer.volume_db = SILENCE_DB
		else:
			layer.volume_db = float(LAYER_TRIM_DB[i]) + linear_to_db(g)

# ------------------------------------------------------------------ read-only state for checks

func get_layer_gain(index: int) -> float:
	if index < 0 or index >= _gains.size():
		return 0.0
	return _gains[index]

func get_layer_db(index: int) -> float:
	if index < 0 or index >= _gains.size() or _gains[index] <= MIN_GAIN:
		return SILENCE_DB
	return float(LAYER_TRIM_DB[index]) + linear_to_db(_gains[index])

func get_pitch(index: int) -> float:
	if index < 0 or index >= layers.size() or layers[index] == null:
		return 1.0
	return layers[index].pitch_scale

func is_audible() -> bool:
	return _audible

func is_fading_out() -> bool:
	return _fading_out

func is_paused() -> bool:
	return _paused

func playing_count() -> int:
	# Layers held by Pause/Suspend (stream_paused) do not count as playing.
	var n := 0
	for layer in layers:
		if layer != null and layer.playing and not layer.stream_paused:
			n += 1
	return n

func get_target_vehicle_id() -> int:
	return _target_id
