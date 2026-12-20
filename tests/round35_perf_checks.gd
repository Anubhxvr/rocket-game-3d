extends SceneTree
## Round 35 performance regressions: structural draw inventory ceilings at pad,
## ascent and vacuum for Low/Balanced/High; HUD cache rule; same-frame warning
## detection; hidden deck skip; zero-allocation plume update.
## Structural counts are mesh inventory, not RenderingServer GPU counters.

const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const QTS = preload("res://scripts/quality_tier.gd")
const Perf = preload("res://scripts/perf_flight_counters.gd")
const VehicleVisualsScript = preload("res://scripts/vehicle_visuals.gd")

const CEILINGS := {
	"Low": {"pad": [141, 41776], "ascent": [143, 50176], "vacuum": [145, 54372]},
	"Balanced": {"pad": [193, 47272], "ascent": [226, 90484], "vacuum": [229, 98880]},
	"High": {"pad": [193, 75864], "ascent": [262, 135536], "vacuum": [264, 143904]},
}

var failures: Array[String] = []
var checks: int = 0
var _main: Node = null
var _gm: Node = null
var _hud: Node = null
var _stack: Node = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R35_CHECK: " + msg)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _inventory(root_node: Node) -> Dictionary:
	var nodes := 0
	var mi_vis := 0
	var mm_vis := 0
	var units := 0
	var prims := 0
	var cache := {}
	var todo: Array = [root_node]
	while not todo.is_empty():
		var node: Node = todo.pop_back()
		if node == null or not is_instance_valid(node):
			continue
		nodes += 1
		for c in node.get_children():
			todo.append(c)
		if node is Node3D and not (node as Node3D).is_visible_in_tree():
			continue
		if node is MultiMeshInstance3D:
			var mmi := node as MultiMeshInstance3D
			var mmm: Mesh = mmi.multimesh.mesh if mmi.multimesh != null else null
			if mmi.multimesh != null and mmm != null:
				mm_vis += 1
				units += 1
				var k := "mm:%d" % mmm.get_instance_id()
				if not cache.has(k):
					cache[k] = mmm.get_faces().size() / 3
				prims += int(cache[k]) * mmi.multimesh.instance_count
		elif node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			mi_vis += 1
			units += mi.mesh.get_surface_count()
			var mk := "m:%d" % mi.mesh.get_instance_id()
			if not cache.has(mk):
				cache[mk] = mi.mesh.get_faces().size() / 3
			prims += int(cache[mk])
	return {"nodes": nodes, "mi": mi_vis, "mm": mm_vis, "units": units, "prims": prims}

func _hold(alt: float, throttle: float) -> void:
	_stack.freeze = true
	_stack.linear_velocity = Vector3.ZERO
	_stack.angular_velocity = Vector3.ZERO
	_stack.global_position = Vector3(0.0, alt, 0.0)
	_stack.set("altitude_asl", alt)
	_stack.set("current_throttle", throttle)
	if float(_stack.get("propellant_mass")) < 1000.0:
		_stack.set("propellant_mass", 10000.0)
	var cam = _gm.get("camera_controller")
	if cam != null and cam.has_method("set_target_vehicle"):
		cam.set_target_vehicle(_stack, "Stack")
	await _frames(3)

func run() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	SettingsStoreScript.load_settings(true)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	root.content_scale_size = Vector2i(844, 390)
	root.size = Vector2i(844, 390)
	await _frames(4)
	_gm = _main.get_node("GameManager")
	_hud = _main.get_node("UI/HUD")
	QTS.apply(QTS.Tier.HIGH, _main, _main.get_node_or_null("UI/Menu"))
	_gm.select_mission("earth_coastal_01")
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Coastal Standard":
			_gm.set_rocket_design(preset)
			break
	await _frames(2)
	_gm.start_mission_pre_audio()
	_gm.start_mission_prepare_world()
	_gm.start_mission_spawn_stack()
	_gm.start_mission_activate()
	await _frames(8)
	_stack = _gm.get("current_stack")
	check(_stack != null and is_instance_valid(_stack), "stack missing")
	if _stack == null:
		_finish()
		return
	_stack.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_stack.freeze = true

	# 1. Structural ceilings at the three flight moments, all tiers.
	for tier in [QTS.Tier.LOW, QTS.Tier.BALANCED, QTS.Tier.HIGH]:
		QTS.apply(tier, _main, _main.get_node_or_null("UI/Menu"))
		var label: String = QTS.tier_label(tier)
		var ceil_row: Dictionary = CEILINGS[label]
		for moment in [["pad", 5.0, 0.0], ["ascent", 5000.0, 0.85], ["vacuum", 34000.0, 0.85]]:
			await _hold(float(moment[1]), float(moment[2]))
			var inv := _inventory(_main)
			var c: Array = ceil_row[str(moment[0])]
			check(int(inv.units) <= int(c[0]), "%s/%s structural draw units %d > %d" % [label, str(moment[0]), int(inv.units), int(c[0])])
			check(int(inv.prims) <= int(c[1]), "%s/%s structural primitives %d > %d" % [label, str(moment[0]), int(inv.prims), int(c[1])])
			check(int(inv.nodes) <= 1400 and int(inv.mi) <= 300, "%s/%s node/mesh ceiling exceeded: %s" % [label, str(moment[0]), str(inv)])
	QTS.apply(QTS.Tier.HIGH, _main, _main.get_node_or_null("UI/Menu"))
	await _hold(5000.0, 0.85)

	# 2. HUD cached telemetry: repeated reads allocate nothing; fresh build invalidates.
	_hud.visible = true
	_hud.set_process(false)
	_hud.active_vehicle = _stack
	_hud.mission_elapsed = 12.0
	var first: Dictionary = _hud.cached_telemetry()
	Perf.reset()
	Perf.enabled = true
	var again: Dictionary = _hud.cached_telemetry()
	var third: Dictionary = _hud.cached_telemetry()
	Perf.enabled = false
	check(again == first and third == first, "cached telemetry must return the same dictionary")
	check(int(Perf.allocs.get("hud_update", 0)) == 0, "cached telemetry must not allocate")
	Perf.reset()
	Perf.enabled = true
	_hud._telemetry_cache = _hud._telemetry_fresh()
	Perf.enabled = false
	check(int(Perf.allocs.get("hud_update", 0)) > 0, "fresh telemetry must be counted as an allocation")

	# 3. Warning detection must still fire in the same call (no redraw wait).
	Perf.enabled = false
	var old_mass: float = float(_stack.propellant_mass)
	var old_throttle: float = float(_stack.current_throttle)
	var old_alt: float = float(_stack.altitude_asl)
	var old_vs: float = float(_stack.vertical_speed)
	var old_gc: float = float(_stack.ground_clearance)
	_stack.propellant_mass = 0.0
	_stack.current_throttle = 0.0
	_stack.engine_ignited = true
	_stack.altitude_asl = 500.0
	_stack.vertical_speed = 0.0
	_stack.ground_clearance = 500.0
	_hud._update_warnings(0.0)
	check(str(_hud.active_warning.get("id", "")) == "out_of_fuel", "out-of-fuel warning did not fire in the same call: " + str(_hud.active_warning))
	_stack.propellant_mass = old_mass
	_stack.vertical_speed = -20.0
	_stack.ground_clearance = 100.0
	_hud._update_warnings(0.0)
	check(str(_hud.active_warning.get("id", "")) == "crash_imminent", "crash warning did not fire in the same call: " + str(_hud.active_warning))
	_stack.current_throttle = old_throttle
	_stack.altitude_asl = old_alt
	_stack.vertical_speed = old_vs
	_stack.ground_clearance = old_gc
	_stack.propellant_mass = old_mass

	# 4. Hidden cloud deck groups skip all instance writes at vacuum.
	var cs = _main.get_node("CloudSystem")
	var decks = cs.get("decks")
	decks.skipped_group_updates = 0
	decks.update_camera(Vector3(0.0, 34000.0, 0.0), 1.0)
	check(int(decks.skipped_group_updates) >= 3 and int(decks.visible_deck_group_count()) == 0, "vacuum must skip every cloud deck group")

	# 5. Plume update must allocate nothing per frame after warm-up.
	await _hold(5000.0, 0.85)
	VehicleVisualsScript.update_visuals(_stack, 1.0 / 60.0)
	Perf.reset()
	Perf.enabled = true
	for i in 4:
		VehicleVisualsScript.update_visuals(_stack, 1.0 / 60.0)
	Perf.enabled = false
	check(int(Perf.allocs.get("exhaust", 0)) == 0, "plume update allocated per frame: " + str(Perf.allocs))

	_finish()

func _finish() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
	print("ROUND35_PERF_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
