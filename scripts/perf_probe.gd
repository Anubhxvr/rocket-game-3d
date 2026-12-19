extends Node
## Round 23 diagnostic perf probe. OFF in normal gameplay.
## Start: godot --path . -- --probe=1
## Optional values: --probe-layers=sky,ground  --probe-alts=240,5000,34000
##                  --probe-seconds=10  --probe-out=user://round23_perf_probe.json
## It forces High at 240 m, 5 km and 34 km and measures mean FPS for baseline
## and each layer toggle. It prints a JSON summary and quits. Adaptive scale is
## disabled while the probe runs. No gameplay code calls it unless the flag is set.

const DEFAULT_ALTS := [240.0, 5000.0, 34000.0]
const DEFAULT_LAYERS := ["sky", "ground", "shells", "decks", "plume", "ui", "globe", "msaa_off", "scale_0.8", "scale_0.7", "freeze"]
const MIN_SECONDS := 1.0

var gm: Node = null
var main_node: Node = null
var boot_node: Node = null
var _stack: Node = null
var _active := false
var _hold_alt := 240.0
var _alts: Array[float] = []
var _layers: Array[String] = []
var _seconds: float = 10.0
var _out_path := "user://round23_perf_probe.json"
var _results: Array = []
var _snap: Dictionary = {}

static func is_requested() -> bool:
	return QualityTier.is_probe_requested()

func begin(p_boot: Node, p_gm: Node) -> void:
	boot_node = p_boot
	gm = p_gm
	main_node = p_boot.main_node if p_boot != null else (p_gm.get_parent() if p_gm != null else null)
	call_deferred("_run_all")

func _process(_delta: float) -> void:
	if not _active or _stack == null or not is_instance_valid(_stack):
		return
	# Hold the pad stack steady at the probe altitude with engines lit so the
	# plume cost is included in every sample.
	_stack.freeze = true
	_stack.linear_velocity = Vector3.ZERO
	_stack.angular_velocity = Vector3.ZERO
	_stack.global_position = Vector3(0.0, _hold_alt, 0.0)
	if _stack.get("altitude_asl") != null:
		_stack.set("altitude_asl", _hold_alt)
	if _stack.get("current_throttle") != null and float(_stack.get("propellant_mass")) > 0.0:
		_stack.set("current_throttle", 0.85)

func _arg_value(key: String) -> String:
	var all: Array = []
	all.append_array(OS.get_cmdline_args())
	all.append_array(OS.get_cmdline_user_args())
	for a in all:
		var s := str(a)
		if s.begins_with(key + "="):
			return s.substr(key.length() + 1)
	return ""

func _float_list(text: String, fallback: Array) -> Array[float]:
	var out: Array[float] = []
	for part in text.split(",", false):
		if str(part).strip_edges().is_valid_float():
			out.append(float(str(part)))
	if out.is_empty():
		for v in fallback:
			out.append(float(v))
	return out

func _run_all() -> void:
	if gm == null or not is_instance_valid(gm):
		_finish("no GameManager")
		return
	QualityTier.probe_mode = true
	QualityTier.apply(QualityTier.Tier.HIGH, main_node)
	QualityTier.probe_mode = true
	_seconds = maxf(MIN_SECONDS, float(_arg_value("--probe-seconds"))) if _arg_value("--probe-seconds").is_valid_float() else 10.0
	_alts = _float_list(_arg_value("--probe-alts"), DEFAULT_ALTS)
	var layer_text := _arg_value("--probe-layers")
	if layer_text != "":
		_layers.clear()
		for p in layer_text.split(",", false):
			_layers.append(str(p).strip_edges())
	else:
		_layers.assign(DEFAULT_LAYERS)
	var out_arg := _arg_value("--probe-out")
	if out_arg != "":
		_out_path = out_arg

	# Select the standard coastal flight and start it for a real vehicle stack.
	# Use the same four mission steps as the loader, without the player launch
	# gate and without changing unlocks or other saved progress.
	gm.select_mission("earth_coastal_01")
	for preset in load("res://scripts/rocket_design.gd").presets():
		if str(preset.design_name) == "Coastal Standard":
			gm.set_rocket_design(preset)
			break
	await get_tree().process_frame
	await get_tree().process_frame
	gm.start_mission_pre_audio()
	gm.start_mission_prepare_world()
	gm.start_mission_spawn_stack()
	gm.start_mission_activate()
	for i in 5:
		await get_tree().process_frame
	_stack = gm.get("current_stack")
	if _stack == null or not is_instance_valid(_stack):
		_finish("no current stack")
		return
	_active = true
	await get_tree().create_timer(0.5).timeout
	_capture_snapshot()

	for alt in _alts:
		_hold_alt = float(alt)
		# Baseline: High as configured for this GPU, engines lit, held at altitude.
		await _measure("baseline", float(alt), "")
		for layer in _layers:
			_apply_layer(layer)
			await _measure(layer, float(alt), layer)
			_restore_snapshot()

	_active = false
	var summary := {
		"round": 23,
		"probe": true,
		"seconds_per_sample": _seconds,
		"alts_m": _alts,
		"layers": _layers,
		"gpu": {
			"path": QualityTier.detect_gpu_path(),
			"vendor": RenderingServer.get_video_adapter_vendor(),
			"adapter": RenderingServer.get_video_adapter_name(),
			"renderer": QualityTier.renderer_label(),
			"tier": QualityTier.tier_label(QualityTier.current_tier),
			"msaa_3d": int(get_viewport().msaa_3d),
			"screen_space_aa": int(get_viewport().screen_space_aa),
			"scale": get_viewport().scaling_3d_scale,
		},
		"results": _results,
		"note": "Mean FPS over the measured window after 1 s warm-up. Real look is not captured.",
	}
	var text := JSON.stringify(summary, "\t", true)
	print(text)
	var f := FileAccess.open(_out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
		print("PERF_PROBE_SAVED " + ProjectSettings.globalize_path(_out_path))
	_finish("")


func _measure(label: String, alt: float, layer: String) -> void:
	# One second warm-up, then a fixed measurement window.
	await get_tree().create_timer(1.0).timeout
	var t0 := Time.get_ticks_usec()
	var f0 := Engine.get_process_frames()
	await get_tree().create_timer(_seconds).timeout
	var elapsed := maxf(0.001, float(Time.get_ticks_usec() - t0) / 1000000.0)
	var frames := Engine.get_process_frames() - f0
	var fps := float(frames) / elapsed
	var row := {
		"alt_m": alt, "layer": label, "toggle": layer, "frames": frames,
		"seconds": elapsed, "mean_fps": snappedf(fps, 0.01),
	}
	_results.append(row)
	print("PERF_PROBE alt=%.0f layer=%s fps=%.2f frames=%d s=%.2f" % [alt, label, fps, frames, elapsed])


func _live_stack():
	if _stack == null or not is_instance_valid(_stack):
		return null
	return _stack

func _capture_snapshot() -> void:
	var env: Environment = null
	var env_node := main_node.get_node_or_null("WorldEnvironment") as WorldEnvironment if main_node != null else null
	if env_node != null:
		env = env_node.environment
	_snap = {
		"vp_msaa": int(get_viewport().msaa_3d),
		"vp_fxaa": int(get_viewport().screen_space_aa),
		"vp_scale": float(get_viewport().scaling_3d_scale),
		"bg_mode": int(env.background_mode) if env != null else 0,
		"bg_color": env.background_color if env != null else Color.BLACK,
	}
	var ground = _ground_node()
	_snap["ground_visible"] = ground.visible if ground != null else true
	var shells: Array = []
	var cs = gm.get("cloud_system")
	if cs != null and is_instance_valid(cs) and cs.has_method("get_shell_count"):
		for i in int(cs.call("get_shell_count")):
			var sh = cs.call("get_shell_node", i)
			if sh != null:
				shells.append([sh, sh.visible])
	_snap["shells"] = shells
	var deck_node = cs.get("decks") if cs != null and is_instance_valid(cs) else null
	_snap["decks_visible"] = deck_node.visible if deck_node != null and is_instance_valid(deck_node) else true
	var rigs: Array = []
	var live_stack = _live_stack()
	if live_stack != null:
		for n in live_stack.find_children("EngineRig", "Node3D", true, false):
			if is_instance_valid(n):
				rigs.append([n, n.visible])
	_snap["rigs"] = rigs
	var hud = gm.get("hud_controller")
	_snap["hud_visible"] = hud.visible if hud != null and is_instance_valid(hud) else true
	var globe = gm.get("planet_visual")
	_snap["globe_visible"] = globe.visible if globe != null and is_instance_valid(globe) else true
	_snap["stack_physics"] = bool(live_stack.is_physics_processing()) if live_stack != null else false


func _ground_node():
	if main_node == null:
		return null
	return main_node.get_node_or_null("World/LaunchSite/Terrain/Ocean")


func _apply_layer(layer: String) -> void:
	match layer:
		"sky":
			var env_node := main_node.get_node_or_null("WorldEnvironment") as WorldEnvironment
			if env_node != null and env_node.environment != null:
				env_node.environment.background_mode = Environment.BG_COLOR
				env_node.environment.background_color = Color(0.0, 0.0, 0.0)
		"ground":
			var g = _ground_node()
			if g != null:
				g.visible = false
		"shells":
			var cs = gm.get("cloud_system")
			if cs != null and is_instance_valid(cs) and cs.has_method("get_shell_count"):
				for i in int(cs.call("get_shell_count")):
					var sh = cs.call("get_shell_node", i)
					if sh != null:
						sh.visible = false
		"decks":
			var cs2 = gm.get("cloud_system")
			if cs2 != null and is_instance_valid(cs2) and cs2.get("decks") != null:
				cs2.decks.visible = false
		"plume":
			var live_stack = _live_stack()
			if live_stack != null:
				for n in live_stack.find_children("EngineRig", "Node3D", true, false):
					if is_instance_valid(n):
						n.visible = false
		"ui":
			var hud = gm.get("hud_controller")
			if hud != null and is_instance_valid(hud):
				hud.visible = false
		"globe":
			var globe = gm.get("planet_visual")
			if globe != null and is_instance_valid(globe):
				globe.visible = false
		"msaa_off":
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		"scale_0.8":
			get_viewport().scaling_3d_scale = 0.80
		"scale_0.7":
			get_viewport().scaling_3d_scale = 0.70
		"freeze":
			if _stack != null and is_instance_valid(_stack):
				_stack.set_physics_process(false)


func _restore_snapshot() -> void:
	if _snap.is_empty():
		return
	var vp := get_viewport()
	vp.msaa_3d = int(_snap.vp_msaa)
	vp.screen_space_aa = int(_snap.vp_fxaa)
	vp.scaling_3d_scale = float(_snap.vp_scale)
	var env_node := main_node.get_node_or_null("WorldEnvironment") as WorldEnvironment if main_node != null else null
	if env_node != null and env_node.environment != null:
		env_node.environment.background_mode = int(_snap.bg_mode)
		env_node.environment.background_color = _snap.bg_color
	var g = _ground_node()
	if g != null:
		g.visible = bool(_snap.ground_visible)
	for pair in _snap.shells:
		if pair[0] != null and is_instance_valid(pair[0]):
			pair[0].visible = bool(pair[1])
	var cs = gm.get("cloud_system")
	if cs != null and is_instance_valid(cs) and cs.get("decks") != null:
		cs.decks.visible = bool(_snap.decks_visible)
	for pair2 in _snap.rigs:
		if pair2[0] != null and is_instance_valid(pair2[0]):
			pair2[0].visible = bool(pair2[1])
	var hud = gm.get("hud_controller")
	if hud != null and is_instance_valid(hud):
		hud.visible = bool(_snap.hud_visible)
	var globe = gm.get("planet_visual")
	if globe != null and is_instance_valid(globe):
		globe.visible = bool(_snap.globe_visible)
	if _stack != null and is_instance_valid(_stack):
		_stack.set_physics_process(bool(_snap.stack_physics))


func _finish(error: String) -> void:
	_active = false
	QualityTier.probe_mode = false
	# Release probe-owned references and the probe node before exit.
	_snap.clear()
	_results.clear()
	_stack = null
	if error != "":
		push_error("PERF_PROBE_FAILED " + error)
	print("PERF_PROBE_DONE")
	if is_inside_tree():
		queue_free()
	if get_tree() != null:
		get_tree().quit(0 if error == "" else 1)
