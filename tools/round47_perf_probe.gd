extends SceneTree
## Round 47 paired timing probe: menu, hangar, pad idle and powered ascent.
## Same probe as round 46: one trial, one JSON line, 300 measured frames after
## 20 warm-up frames. The idle drift delay is 8 s, longer than this 5 s sample,
## so idle drift does not start during the sample. Headless measures scene and
## UI work only, not GPU or mixer output.

const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const Motion = preload("res://scripts/motion.gd")
const QTS = preload("res://scripts/quality_tier.gd")
const Design = preload("res://scripts/rocket_design.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")

const SCENE_IDS := ["menu_idle", "hangar", "pad_idle", "powered_ascent"]
const SAMPLE_FRAMES := 300
const WARMUP_FRAMES := 20
var _hold_node = null
var _hold_gm = null
var _hold_alt: float = 0.0
var _hold_thr: float = 0.0
var _audio = null
var _pulse_editor = null
var _pulse_frame: int = 0
var _pulse_alt: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _median(vals: Array) -> float:
	var a := vals.duplicate()
	a.sort()
	var n := a.size()
	if n == 0:
		return 0.0
	if n % 2 == 1:
		return float(a[n / 2])
	return 0.5 * (float(a[n / 2 - 1]) + float(a[n / 2]))

func _set_hold(stack, gm, alt: float, throttle: float) -> void:
	_hold_node = stack
	_hold_gm = gm
	_hold_alt = alt
	_hold_thr = throttle
	_hold(stack, gm, alt, throttle)

func _maintain_hold() -> void:
	if _hold_node != null and is_instance_valid(_hold_node) and _hold_gm != null and is_instance_valid(_hold_gm):
		_hold(_hold_node, _hold_gm, _hold_alt, _hold_thr)

func _hold(stack, gm, alt: float, throttle: float) -> void:
	stack.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	stack.freeze = true
	stack.linear_velocity = Vector3.ZERO
	stack.angular_velocity = Vector3.ZERO
	stack.global_position = Vector3(0.0, alt, 0.0)
	if stack.get("altitude_asl") != null:
		stack.set("altitude_asl", alt)
	if stack.get("current_throttle") != null:
		stack.set("current_throttle", throttle)
	if stack.get("propellant_mass") != null and float(stack.get("propellant_mass")) < 1000.0:
		stack.set("propellant_mass", 10000.0)
	var cam = gm.get("camera_controller")
	if cam != null and cam.has_method("set_target_vehicle"):
		cam.set_target_vehicle(stack, "Stack")

func _pulse(scene_id: String) -> void:
	_pulse_frame += 1
	if _audio == null:
		return
	if scene_id == "menu_idle":
		if _pulse_frame % 18 == 0:
			_audio.play_event("ui.tap")
	elif scene_id == "hangar":
		if _pulse_frame % 18 == 0:
			_audio.play_event("ui.tap")
		if _pulse_editor != null and is_instance_valid(_pulse_editor) and _pulse_frame % 24 == 0:
			_pulse_alt = not _pulse_alt
			_pulse_editor._on_search_tile("booster_engine", "merlin_heavy" if _pulse_alt else "raptor_cluster")
	elif scene_id == "pad_idle":
		if _pulse_frame % 30 == 0:
			_audio.play_event("ui.tap")
	elif scene_id == "powered_ascent":
		if _pulse_frame % 6 == 0:
			_audio.play_event("rcs.puff")
		if _pulse_frame % 20 == 0:
			_audio.play_event("ui.tap")

func _title(menu, gm) -> void:
	if menu.get("_agency") != null and is_instance_valid(menu.get("_agency")) and menu._agency.has_method("exit_agency"):
		menu._agency.exit_agency()
		await _frames(2)
	if gm != null and is_instance_valid(gm) and bool(gm.get("is_game_active")):
		gm.return_to_menu()
		await _frames(4)
	menu.show_title(true)
	await _frames(2)

func _start_flight(menu, gm, mission: String, rocket: String, alt: float, throttle: float) -> bool:
	menu.show_title(false)
	await _frames(2)
	gm.select_mission(mission)
	for preset in Design.presets():
		if str(preset.design_name) == rocket:
			gm.set_rocket_design(preset)
			break
	await _frames(2)
	gm.start_mission_pre_audio()
	gm.start_mission_prepare_world()
	gm.start_mission_spawn_stack()
	gm.start_mission_activate()
	await _frames(8)
	var stack = gm.get("current_stack")
	if stack == null or not is_instance_valid(stack):
		return false
	_set_hold(stack, gm, alt, throttle)
	var warm_hold = _hold_node
	for i in 12:
		if warm_hold != null and is_instance_valid(warm_hold):
			_hold(warm_hold, gm, alt, throttle)
		await process_frame
	return true

func _measure(scene_id: String) -> float:
	for i in WARMUP_FRAMES:
		_maintain_hold()
		await process_frame
	var best := 1e12
	for i in SAMPLE_FRAMES:
		_maintain_hold()
		var t0 := Time.get_ticks_usec()
		_pulse(scene_id)
		await process_frame
		best = minf(best, float(Time.get_ticks_usec() - t0) / 1000.0)
	return best

func _run() -> void:
	Entitlements.set_dev_full_game_unlocked(true)
	SaveStore.delete_file()
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	Motion.set_reduced(false)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(4)
	var menu = main.get_node_or_null("UI/Menu")
	var gm = main.get_node_or_null("GameManager")
	_audio = AudioManagerScript.instance
	if menu == null or gm == null:
		print("R47_PERF_PROBE=" + JSON.stringify({"error": "no menu or gm"}))
		quit(1)
		return
	QTS.probe_mode = true
	var out: Dictionary = {}
	for scene_id in SCENE_IDS:
		await _title(menu, gm)
		QTS.apply(2, main, menu)
		QTS.probe_mode = true
		_hold_node = null
		_hold_gm = null
		_pulse_editor = null
		_pulse_frame = 0
		_pulse_alt = false
		await _frames(2)
		var ok := true
		match scene_id:
			"menu_idle":
				menu.show_title(true)
				if menu.has_method("_refresh_resume_cards"):
					menu._refresh_resume_cards()
				if menu.has_method("_layout_responsive"):
					menu._layout_responsive()
				await _frames(8)
			"hangar":
				menu.show_title(false)
				menu._open_editor("mission_control")
				await _frames(5)
				if menu.get("_agency") != null and is_instance_valid(menu.get("_agency")):
					if menu._agency.has_method("skip_transition"):
						menu._agency.skip_transition()
					await _frames(3)
					var editor = menu._agency.editor if menu._agency.editor != null else null
					_pulse_editor = editor
					var scene = editor.scene if editor != null else null
					if scene != null and scene.has_method("base_camera_pose"):
						var base: Dictionary = scene.base_camera_pose()
						scene.set_camera_pose(base.get("position", Vector3.ZERO), base.get("target", Vector3.ZERO))
				await _frames(10)
			"pad_idle":
				ok = await _start_flight(menu, gm, "earth_coastal_01", "Coastal Standard", 5.0, 0.0)
			"powered_ascent":
				ok = await _start_flight(menu, gm, "earth_coastal_01", "Coastal Standard", 5000.0, 0.85)
		if not ok:
			out[scene_id + "_ms"] = -1.0
		else:
			out[scene_id + "_ms"] = snappedf(await _measure(scene_id), 0.0001)
	print("R47_PERF_PROBE=" + JSON.stringify(out))
	main.queue_free()
	await _frames(2)
	quit(0)
