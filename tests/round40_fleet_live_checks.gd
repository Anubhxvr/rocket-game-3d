extends SceneTree
## Round 40 fleet live checks. Headless only.
## (a) design -> live vehicle for 3 presets, mass/thrust/dv against RocketMath
## (b) Fleet Fly through the real OrbitMap handler swaps the world vehicle
## (c) two-process boot restore of v4 fleet (pad, ascent, orbit, docked)
## (d) refused in-flight swap with a plain reason, world unchanged
## (e) source check: one shared stack builder, no second path

const Store = preload("res://scripts/craft_store.gd")
const Fleet = preload("res://scripts/craft_fleet.gd")
const Parts = preload("res://scripts/craft_parts.gd")
const Rails = preload("res://scripts/craft_rails.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const Design = preload("res://scripts/rocket_design.gd")
const RocketMath = preload("res://scripts/rocket_math.gd")
const CraftParts = preload("res://scripts/craft_parts.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const Progression = preload("res://scripts/progression.gd")
const Snapshot = preload("res://scripts/flight_snapshot.gd")

var checks: int = 0
var failures: Array[String] = []
var report: Dictionary = {}
var _main: Node = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R40_CHECK: " + msg)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _design_by_name(name: String):
	for d in Design.presets():
		if str(d.design_name) == name:
			return d
	return null

func _design_with_finish(name: String, booster_finish: String, ship_finish: String):
	var base = _design_by_name(name)
	var d: Dictionary = base.to_dict()
	d["booster_finish"] = booster_finish
	d["ship_finish"] = ship_finish
	return Design.from_dict(d)

func _rgb(hex: String) -> Vector3:
	var c := Color(hex)
	return Vector3(c.r, c.g, c.b)

func _orbit_elements(radius: float) -> Dictionary:
	var mu: float = Rails.body_mu("earth")
	var v: float = sqrt(mu / radius)
	var st: Dictionary = OrbitMath.make_state(radius, 0.0, 0.0, 0.0, v, 0.0)
	return Rails.elements_from_state(st, mu).orbit

func _record(id: String, name: String, design, mode: String, orbit: Dictionary = {}, partial_fuel: bool = true) -> Dictionary:
	var c: Dictionary = Fleet.new(false).make_craft_record(id, name, design, "earth", mode)
	c["epoch"] = 0.0
	if not orbit.is_empty():
		c["orbit"] = orbit.duplicate(true)
	# Split saved fuel per stage so boot read-back proves the fuel is real.
	if partial_fuel:
		for raw in (c.get("parts", []) as Array):
			var p: Dictionary = raw
			if not CraftParts.is_tank(p) or CraftParts.is_engine(p):
				continue
			var mx := 0.0
			if bool((p.get("fuel", []) as Array).size() > 0):
				mx = float(((p.get("fuel", []) as Array)[0] as Array)[1])
			if int(p.get("section", 0)) == 0:
				p["fuel"] = [[300000.0, mx]]
			else:
				p["fuel"] = [[120000.0, mx]]
	return c

func _fleet_data(active: Dictionary, others: Array = []) -> Dictionary:
	var d: Dictionary = Store.default_data()
	d["craft"] = [active]
	for o in others:
		(d["craft"] as Array).append(o)
	d["active"] = str(active.get("id", ""))
	d["next_id"] = (d["craft"] as Array).size() + 1
	return Store.sanitize_data(d)

func _parts_text() -> String:
	var out: Array = []
	for line in FileAccess.get_file_as_string("res://scripts/game_manager.gd").split("\n"):
		out.append(str(line))
	return "\n".join(PackedStringArray(out))

func _func_body(src: String, func_name: String) -> String:
	var start := src.find("func " + func_name + "(")
	if start < 0:
		return ""
	var next := src.find("\nfunc ", start + 5)
	if next < 0:
		next = src.length()
	return src.substr(start, next - start)

# ---------------------------------------------------------------- source guard
func _section_source_guard() -> void:
	var src := _parts_text()
	var stack_builds := src.count("stack_scene.instantiate()")
	check(stack_builds == 1, "game_manager has exactly one stack_scene.instantiate(), got %d" % stack_builds)
	var build_body := _func_body(src, "_apply_live_vehicle_design")
	check(build_body != "" and build_body.count("stack_scene.instantiate()") == 1, "the only stack build is inside _apply_live_vehicle_design")
	var wrap_body := _func_body(src, "_spawn_initial_stack")
	check(wrap_body.contains("_apply_live_vehicle_design(") and not wrap_body.contains("instantiate()"), "_spawn_initial_stack only delegates to the shared builder")
	check(src.count(".configure_mission(") == 1 and build_body.count(".configure_mission(") == 1, "only the shared builder calls staging_manager.configure_mission()")
	check(src.count(".setup_manager(") == 1 and build_body.count(".setup_manager(") == 1, "only the shared builder calls staging_manager.setup_manager()")
	check(not _func_body(src, "_apply_selected_mission_for_flight").contains("_configure_stack_design"), "mission prep no longer configures a stack directly")
	check(not _func_body(src, "set_rocket_design").contains("configure_visual_design"), "set_rocket_design does not configure the vehicle directly")
	var snap_src := FileAccess.get_file_as_string("res://scripts/flight_snapshot.gd")
	check(not snap_src.contains("game.set_rocket_design("), "snapshot restore no longer calls set_rocket_design (would spawn a preview)")
	var orbit_src := FileAccess.get_file_as_string("res://scripts/orbit_map.gd")
	check(orbit_src.contains("game_manager.switch_active_craft(cid)"), "Fleet Fly goes through switch_active_craft")
	var callers: Array = []
	for fn in ["_spawn_initial_stack", "switch_active_craft", "restore_fleet_boot_state"]:
		if src.count(fn + "(") > 0:
			callers.append(fn)
	report["shared_builder"] = "_apply_live_vehicle_design"
	report["builder_callers"] = ["_spawn_initial_stack (launch, title, preview, restart)", "switch_active_craft (Fleet Fly handler)", "restore_fleet_boot_state (boot restore)"]
	report["removed_direct_paths"] = ["_apply_selected_mission_for_flight -> _configure_stack_design", "FlightSnapshot.restore_into_game -> set_rocket_design preview spawn", "Fleet Fly -> fleet.switch_to record only"]

# ---------------------------------------------------------------- child process
func _wait_boot(boot, max_sec: float = 120.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not boot.boot_ok and not (boot.screen != null and boot.screen.error_active):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > max_sec:
			return false
		await process_frame
	return true

func _child_boot_readback() -> void:
	root.content_scale_size = Vector2i(844, 390)
	Entitlements.set_dev_full_game_unlocked(true)
	var boot = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	var ok := await _wait_boot(boot)
	var out := {"boot_ok": ok}
	if ok:
		# Hold physics while reading so the read-back is the restore moment.
		paused = true
		var gm = boot.main_node.get_node("GameManager")
		for i in 240:
			if bool(gm.fleet_restore_done) and not (gm.last_fleet_restore is Dictionary and (gm.last_fleet_restore as Dictionary).is_empty()):
				break
			await process_frame
		# Read at once: on the next physics step a live ascent keeps flying.
		var fleet = gm._ensure_craft_fleet()
		var stack = gm.current_stack
		var info: Dictionary = gm.live_vehicle_info()
		var active: Dictionary = fleet.active_craft()
		out["restore"] = info
		out["exact_restore"] = (gm.last_fleet_restore as Dictionary).duplicate(true)
		out["last_restore_ok"] = bool((gm.last_fleet_restore as Dictionary).get("ok", false))
		out["used_snapshot"] = bool((gm.last_fleet_restore as Dictionary).get("used_snapshot", false))
		out["active_id"] = str(fleet.active_id())
		out["sections"] = (active.get("sections", []) as Array).duplicate(true)
		out["parts_fuel"] = (active.get("parts", []) as Array).duplicate(true)
		out["stack_valid"] = stack != null and is_instance_valid(stack)
		out["stack_mass"] = float(stack.mass) if stack != null and is_instance_valid(stack) else 0.0
		out["stack_dry"] = float(stack.dry_mass) if stack != null and is_instance_valid(stack) else 0.0
		out["stack_prop"] = float(stack.propellant_mass) if stack != null and is_instance_valid(stack) else 0.0
		out["stack_thrust"] = float(stack.max_thrust) if stack != null and is_instance_valid(stack) else 0.0
		out["stack_engine"] = str(stack.get_meta("engine_id", "")) if stack != null and is_instance_valid(stack) else ""
		out["staging_design"] = str(gm.staging_manager.rocket_design.design_name) if gm.staging_manager != null and gm.staging_manager.rocket_design != null else ""
		out["staging_state"] = int(gm.staging_manager.current_state) if gm.staging_manager != null else -1
		out["orbit_phase"] = str(gm.staging_manager.orbit_session.phase) if gm.staging_manager != null and gm.staging_manager.orbit_session != null else ""
		out["save_version"] = int(fleet.data.get("version", 0))
	print("R40_BOOT_JSON=" + JSON.stringify(out))
	quit(0)

func _run_child_boot(scenario: String, data: Dictionary, snapshot: Dictionary = {}) -> Dictionary:
	Store.delete_all()
	SaveStore.reset()
	SaveStore.clear_flight_slot()
	var ok_save: bool = Store.save_data(data, "manual")
	check(ok_save, scenario + ": save v4 written")
	if not snapshot.is_empty():
		SaveStore.save_flight_slot({"header": {"mission_id": "earth_coastal_01", "step": 1, "phase": str(snapshot.get("active_phase", "ascent")), "t_plus_s": float(snapshot.get("time_s", 0.0)), "mission_label": "E1", "mission_name": "Coastal Hop"}, "snapshot": snapshot, "checkpoints": {}, "saved_at": 1})
	var exe := OS.get_executable_path()
	var proj := ProjectSettings.globalize_path("res://")
	var args: Array = ["--headless", "--path", proj, "--fixed-fps", "60", "-s", "res://tests/round40_fleet_live_checks.gd", "--", "--round40-boot-restore"]
	var output: Array = []
	var code := OS.execute(exe, PackedStringArray(args), output, true, false)
	var text := "\n".join(PackedStringArray(output))
	var parsed: Dictionary = {}
	for ln in text.split("\n"):
		if str(ln).begins_with("R40_BOOT_JSON="):
			var raw = JSON.parse_string(str(ln).substr("R40_BOOT_JSON=".length()))
			if raw is Dictionary:
				parsed = raw
		if str(ln).begins_with("FLEET_BOOT_RESTORE "):
			var exact = JSON.parse_string(str(ln).substr("FLEET_BOOT_RESTORE ".length()))
			if exact is Dictionary:
				parsed["exact_restore"] = exact
	check(code == 0 and bool(parsed.get("boot_ok", false)), scenario + ": second process booted ok (exit=%d)" % code)
	check(bool(parsed.get("last_restore_ok", false)), scenario + ": fleet restore ran in the second process")
	var saved_read: Dictionary = Store.read_path(Store.MANUAL_PATH)
	parsed["saved_ut"] = float((saved_read.get("data", {}) as Dictionary).get("ut", 0.0))
	return parsed

func _vec_approx(a, b, eps: float = 0.01) -> bool:
	if not (a is Array) or not (b is Array) or (a as Array).size() < 3 or (b as Array).size() < 3:
		return false
	for i in 3:
		if absf(float(a[i]) - float(b[i])) > eps:
			return false
	return true

func _check_stage_readback(tag: String, out: Dictionary, design, want_fuel: Array) -> void:
	var r: Dictionary = out.get("restore", {})
	check(str(out.get("active_id", "")) == str(r.get("active_craft_id", "")), tag + ": active craft id matches")
	check(int(r.get("stage_count", 0)) == 2, tag + ": stage count 2")
	var order: Array = r.get("stage_order", [])
	check(order.size() == 2, tag + ": stage order has 2 stages")
	if order.size() == 2:
		check(str((order[0] as Dictionary).get("engine_id", "")) == str(design.booster_engine_id) and str((order[0] as Dictionary).get("tank_id", "")) == str(design.booster_tank_id), tag + ": stage 1 order is design booster engine+tank")
		check(str((order[1] as Dictionary).get("engine_id", "")) == str(design.ship_engine_id) and str((order[1] as Dictionary).get("tank_id", "")) == str(design.ship_tank_id), tag + ": stage 2 order is design ship engine+tank")
	var fuel: Array = r.get("stage_fuel", [])
	check(fuel.size() == 2 and absf(float(fuel[0]) - float(want_fuel[0])) < 0.01 and absf(float(fuel[1]) - float(want_fuel[1])) < 0.01, tag + ": fuel per stage matches saved record: %s vs %s" % [str(fuel), str(want_fuel)])
	check(str(r.get("design_name", "")) == str(design.design_name), tag + ": design name " + str(r.get("design_name", "")))

# ---------------------------------------------------------------- section C
func _section_boot_restore() -> void:
	var coast = _design_by_name("Coastal Standard")
	var lunar = _design_with_finish("Lunar Scout", "gold_foil", "carbon_black")
	var moon_orbit := _orbit_elements(7000000.0)
	var mu: float = Rails.body_mu("earth")
	var radius: float = 6371000.0
	var boot_report: Dictionary = {}

	# Pad: fleet v4 only, no flight slot.
	var pad_rec := _record("c_0007", "Pad Scout", lunar, "pad")
	var pad: Dictionary = _run_child_boot("pad", _fleet_data(pad_rec))
	_check_stage_readback("pad", pad, lunar, [300000.0, 120000.0])
	var pr: Dictionary = pad.get("exact_restore", pad.get("restore", {}))
	check(str(pr.get("flight_state", "")) == "pad", "pad: state pad")
	check(_vec_approx(pr.get("position", []), [0.0, 5.0, 0.0]), "pad: position at pad mount")
	var pad_want_mass: float = float(lunar.stack_dry_mass_kg()) + 300000.0 + 120000.0
	check(absf(float(pr.get("mass_kg", 0.0)) - pad_want_mass) < 0.01, "pad: live mass %.2f equals design dry mass + saved fuel %.2f" % [float(pr.get("mass_kg", 0.0)), pad_want_mass])
	check(absf(float(pad.get("stack_mass", 0.0)) - float(pr.get("mass_kg", 0.0))) < 0.01, "pad: physics body mass matches live mass")
	check(str((pr.get("design", {}) as Dictionary).get("booster_finish", "")) == "gold_foil" and str((pr.get("design", {}) as Dictionary).get("ship_finish", "")) == "carbon_black", "pad: tank finish returned from v4 record")
	boot_report["pad"] = pad

	# Orbit: fleet v4 only; position/speed from the saved Kepler elements.
	var orbit_rec := _record("c_0008", "Orbit Scout", lunar, "orbit", moon_orbit)
	var orb: Dictionary = _run_child_boot("orbit", _fleet_data(orbit_rec))
	_check_stage_readback("orbit", orb, lunar, [300000.0, 120000.0])
	var orb_st: Dictionary = Rails.state_for_craft(orbit_rec, float(orb.get("saved_ut", 0.0)))
	var want_pos: Array = [-float(orb_st.x), float(orb_st.y) - radius, float(orb_st.z)]
	var want_vel: Array = [-float(orb_st.vx), float(orb_st.vy), float(orb_st.vz)]
	var orr: Dictionary = orb.get("exact_restore", orb.get("restore", {}))
	check(str(orr.get("flight_state", "")) == "orbit", "orbit: state orbit")
	check(_vec_approx(orr.get("position", []), want_pos, 0.5), "orbit: saved position restored: %s vs %s" % [str(orr.get("position", [])), str(want_pos)])
	check(_vec_approx(orr.get("velocity", []), want_vel, 0.02), "orbit: saved speed restored: %.3f vs %.3f" % [float(orr.get("speed_mps", 0.0)), sqrt(float(want_vel[0]) * float(want_vel[0]) + float(want_vel[1]) * float(want_vel[1]) + float(want_vel[2]) * float(want_vel[2]))])
	check(str(orb.get("orbit_phase", "")) == "STABLE_ORBIT", "orbit: orbital session phase restored: " + str(orb.get("orbit_phase", "")))
	boot_report["orbit"] = orb

	# Ascent: fleet active craft + existing flight slot snapshot with position/speed.
	var asc_design = _design_by_name("Interplanetary Heavy")
	var asc_rec := _record("c_0009", "Ascent Heavy", asc_design, "pad")
	var asc_pose: Array = [123.5, 4567.25, 88.75]
	var asc_vel: Array = [12.5, 345.25, 6.75]
	var asc_snap: Dictionary = Snapshot.sanitize({
		"mission_id": "earth_coastal_01", "active_phase": "ascent", "time_s": 12.5,
		"design": asc_design.to_dict(),
		"current_stage": 1,
		"vehicles": [{"name": "Stack", "role": "stack", "pos": asc_pose, "vel": asc_vel, "quat": [0.0, 0.0, 0.0, 1.0], "propellant_kg": 987654.0, "propellant_max_kg": 2400000.0, "flags": {"frozen": false, "liftoff": true}, "throttle": 0.8, "target_throttle": 0.8}],
		"flags": {"liftoff": true, "staged": false},
		"time_warp": 1.0,
	})
	var asc: Dictionary = _run_child_boot("ascent", _fleet_data(asc_rec), asc_snap)
	_check_stage_readback("ascent", asc, asc_design, [300000.0, 120000.0])
	var ar: Dictionary = asc.get("exact_restore", asc.get("restore", {}))
	check(bool(asc.get("used_snapshot", false)), "ascent: restore used the saved flight snapshot")
	check(str(ar.get("flight_state", "")) == "ascent", "ascent: state ascent")
	check(int(asc.get("staging_state", -1)) == 2, "ascent: staging manager in ASCENT")
	check(_vec_approx(ar.get("position", []), asc_pose, 0.01), "ascent: saved position restored: %s vs %s" % [str(ar.get("position", [])), str(asc_pose)])
	check(_vec_approx(ar.get("velocity", []), asc_vel, 0.01), "ascent: saved velocity restored: %s vs %s" % [str(ar.get("velocity", [])), str(asc_vel)])
	check(absf(float(ar.get("mass_kg", 0.0)) - (float(ar.get("dry_mass_kg", 0.0)) + 987654.0)) < 0.01 and absf(float(ar.get("propellant_kg", 0.0)) - 987654.0) < 0.01, "ascent: saved propellant restored: %.1f" % float(ar.get("propellant_kg", 0.0)))
	boot_report["ascent"] = asc

	# Docked: fleet v4 record with 2 sections and fuel ownership, no flight slot.
	var dock_rec := _record("c_0010", "Docked Scout", lunar, "orbit", moon_orbit)
	dock_rec["docked"] = true
	dock_rec["sections"] = [
		{"name": "Core", "fuel_owner": true, "source_id": "c_0010"},
		{"name": "Tanker", "fuel_owner": false, "source_id": "c_0011"},
	]
	var dock: Dictionary = _run_child_boot("docked", _fleet_data(dock_rec))
	_check_stage_readback("docked", dock, lunar, [300000.0, 120000.0])
	var dock_st: Dictionary = Rails.state_for_craft(dock_rec, float(dock.get("saved_ut", 0.0)))
	var dock_want_pos: Array = [-float(dock_st.x), float(dock_st.y) - radius, float(dock_st.z)]
	var dr: Dictionary = dock.get("exact_restore", dock.get("restore", {}))
	var dr_live: Dictionary = dock.get("restore", {})
	check(str(dr.get("flight_state", "")) == "docked", "docked: state docked")
	check(bool(dr_live.get("docked", false)) and dr.get("docked_sections", []) == dock_rec["sections"], "docked: live docked sections equal saved sections")
	check(dock.get("sections", []) == dock_rec["sections"], "docked: reloaded fleet sections and fuel ownership unchanged")
	check(_vec_approx(dr.get("position", []), dock_want_pos, 0.5), "docked: saved position restored")
	boot_report["docked"] = dock
	report["boot_restore_two_process"] = boot_report
	Store.delete_all()
	SaveStore.reset()
	SaveStore.clear_flight_slot()

# ---------------------------------------------------------------- section A/B/D
func _boot_main() -> bool:
	root.content_scale_size = Vector2i(844, 390)
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.size = Vector2i(844, 390)
	Entitlements.set_dev_full_game_unlocked(true)
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	Progression.sync_profile()
	var boot = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	var ok := await _wait_boot(boot)
	check(ok and boot.boot_ok, "boot finished ok for round 40 checks")
	if not ok:
		return false
	_main = boot.main_node
	var menu = _main.get_node("UI/Menu")
	for i in 240:
		if bool(menu._hidden_prebuild_done):
			break
		await process_frame
	# Let the deferred fleet restore finish (empty fleet -> no-ops).
	for i in 60:
		var gm0 = _main.get_node("GameManager")
		if bool(gm0.fleet_restore_done):
			break
		await process_frame
	await _frames(4)
	return true

func _section_presets(gm) -> void:
	var presets: Array = [
		_design_by_name("Coastal Standard"),
		_design_with_finish("Lunar Scout", "gold_foil", "carbon_black"),
		_design_by_name("Interplanetary Heavy"),
	]
	var rows: Array = []
	for design in presets:
		var old_id: int = int(gm.current_stack.get_instance_id()) if gm.current_stack != null and is_instance_valid(gm.current_stack) else 0
		var stack = gm._apply_live_vehicle_design(design, {"position": Vector3(0.0, 5.0, 0.0), "freeze": true, "mode": "pad"})
		check(stack != null and is_instance_valid(stack), str(design.design_name) + ": shared builder returned a vehicle")
		if stack == null:
			continue
		check(int(stack.get_instance_id()) != old_id, str(design.design_name) + ": swap made a new vehicle object")
		await _frames(1)
		var info: Dictionary = gm.live_vehicle_info()
		var combo: Dictionary = RocketMath.combo_from_design(design)
		var math_mass: float = float(combo.m_db) + float(combo.m_pb) + float(combo.m_ds) + float(combo.m_ps)
		var math_dv: float = RocketMath.dv1_ideal(combo) + RocketMath.dv2_ideal(combo, RocketMath.PAYLOAD_DEFAULT)
		var math_thrust: float = float(combo.Tb)
		check(absf(float(info.mass_kg) - math_mass) < 0.01, str(design.design_name) + ": mass %.2f == RocketMath %.2f" % [float(info.mass_kg), math_mass])
		check(absf(float(info.physics_mass_kg) - math_mass) < 0.01, str(design.design_name) + ": physics body mass %.2f == RocketMath %.2f" % [float(info.physics_mass_kg), math_mass])
		check(absf(float(info.thrust_n) - math_thrust) < 0.01, str(design.design_name) + ": thrust %.2f == RocketMath %.2f" % [float(info.thrust_n), math_thrust])
		check(absf(float(info.delta_v_total_mps) - math_dv) < 0.01, str(design.design_name) + ": total delta-v %.2f == RocketMath %.2f" % [float(info.delta_v_total_mps), math_dv])
		var dref = stack.get("design_ref")
		check(dref != null and str(dref.booster_engine_id) == str(design.booster_engine_id) and str(dref.ship_engine_id) == str(design.ship_engine_id), str(design.design_name) + ": visual design_ref has design engines")
		check(str(stack.get_meta("engine_id", "")) == str(design.booster_engine_id), str(design.design_name) + ": 3D engine rig built for design booster engine")
		check(gm.staging_manager.rocket_design == design, str(design.design_name) + ": staging manager holds the design")
		var order: Array = info.stage_order
		check(order.size() == 2 and str((order[0] as Dictionary).engine_id) == str(design.booster_engine_id) and str((order[1] as Dictionary).engine_id) == str(design.ship_engine_id), str(design.design_name) + ": separation order matches design")
		var mats: Array = stack.get_meta("hull_materials", [])
		if str(design.booster_finish) != "" and mats.size() >= 1:
			var fb: Vector3 = (mats[0] as ShaderMaterial).get_shader_parameter("finish_base")
			check(fb.distance_to(_rgb("C9972E")) < 0.002, str(design.design_name) + ": booster tank finish colour applied to live shader")
			var fs: Vector3 = (mats[1] as ShaderMaterial).get_shader_parameter("finish_base")
			check(fs.distance_to(_rgb("23262B")) < 0.002, str(design.design_name) + ": ship tank finish colour applied to live shader")
		rows.append({"design": str(design.design_name), "mass_kg": float(info.mass_kg), "rocket_math_mass_kg": math_mass, "thrust_n": float(info.thrust_n), "rocket_math_thrust_n": math_thrust, "delta_v_total_mps": float(info.delta_v_total_mps), "rocket_math_delta_v_total_mps": math_dv})
	report["preset_design_to_live"] = rows

func _section_fleet_fly_and_refusal(gm) -> void:
	var coast = _design_by_name("Coastal Standard")
	var lunar = _design_with_finish("Lunar Scout", "gold_foil", "carbon_black")
	var rec_a := _record("c_0001", "Coastal One", coast, "pad", {}, false)
	var rec_b := _record("c_0002", "Lunar Two", lunar, "pad", {}, false)
	gm.craft_fleet.data = _fleet_data(rec_a, [rec_b])
	gm.set_rocket_design(coast)
	await _frames(2)
	var before_info: Dictionary = gm.live_vehicle_info()
	var before_stack = gm.current_stack
	var before_combo: Dictionary = RocketMath.combo_from_design(coast)
	var before_math_mass: float = float(before_combo.m_db) + float(before_combo.m_pb) + float(before_combo.m_ds) + float(before_combo.m_ps)
	var before_math_dv: float = RocketMath.dv1_ideal(before_combo) + RocketMath.dv2_ideal(before_combo, RocketMath.PAYLOAD_DEFAULT)
	var before_math_thrust: float = float(before_combo.Tb)
	check(absf(float(before_info.mass_kg) - before_math_mass) < 0.01 and absf(float(before_info.delta_v_total_mps) - before_math_dv) < 0.01 and absf(float(before_info.thrust_n) - before_math_thrust) < 0.01, "before swap: Coastal Standard live numbers match RocketMath")
	# Real UI handler: OrbitMap fleet_action('fly', id) used by the Fleet sheet.
	var map = gm.hud_controller.orbit_map
	map.set_craft_fleet(gm.craft_fleet)
	var spawn_before := int(gm.stack_spawn_count)
	var swap_before := int(gm.live_swap_count)
	var fly_ok: bool = bool(map.fleet_action("fly", "c_0002"))
	await _frames(2)
	check(fly_ok, "Fleet Fly handler returned true at the pad")
	check(str(gm.craft_fleet.active_id()) == "c_0002", "Fleet Fly changed the active craft id")
	check(gm.current_stack != before_stack and gm.current_stack != null and is_instance_valid(gm.current_stack), "Fleet Fly replaced the world vehicle")
	check(int(gm.stack_spawn_count) - spawn_before == 1, "Fleet Fly built exactly one vehicle")
	check(int(gm.live_swap_count) - swap_before == 1, "Fleet Fly recorded one swap")
	var after_info: Dictionary = gm.live_vehicle_info()
	var after_combo: Dictionary = RocketMath.combo_from_design(lunar)
	var after_math_mass: float = float(after_combo.m_db) + float(after_combo.m_pb) + float(after_combo.m_ds) + float(after_combo.m_ps)
	var after_math_dv: float = RocketMath.dv1_ideal(after_combo) + RocketMath.dv2_ideal(after_combo, RocketMath.PAYLOAD_DEFAULT)
	var after_math_thrust: float = float(after_combo.Tb)
	check(str(after_info.design_name) == "Lunar Scout", "Fleet Fly live design is Lunar Scout: " + str(after_info.design_name))
	check(absf(float(after_info.mass_kg) - after_math_mass) < 0.01, "after swap: mass %.2f == RocketMath %.2f" % [float(after_info.mass_kg), after_math_mass])
	check(absf(float(after_info.thrust_n) - after_math_thrust) < 0.01, "after swap: thrust %.2f == RocketMath %.2f" % [float(after_info.thrust_n), after_math_thrust])
	check(absf(float(after_info.delta_v_total_mps) - after_math_dv) < 0.01, "after swap: delta-v %.2f == RocketMath %.2f" % [float(after_info.delta_v_total_mps), after_math_dv])
	check(str(gm.current_stack.get_meta("engine_id", "")) == str(lunar.booster_engine_id), "Fleet Fly engine rig is Lunar Scout booster engine")
	var mats: Array = gm.current_stack.get_meta("hull_materials", [])
	if mats.size() >= 2:
		var fb: Vector3 = (mats[0] as ShaderMaterial).get_shader_parameter("finish_base")
		check(fb.distance_to(_rgb("C9972E")) < 0.002, "Fleet Fly applied Lunar Scout booster finish")
	report["mass_delta_v_proof_coastal_to_lunar_scout"] = {
		"before": {"design": "Coastal Standard", "mass_kg": float(before_info.mass_kg), "rocket_math_mass_kg": before_math_mass, "thrust_n": float(before_info.thrust_n), "rocket_math_thrust_n": before_math_thrust, "delta_v_total_mps": float(before_info.delta_v_total_mps), "rocket_math_delta_v_total_mps": before_math_dv},
		"after": {"design": "Lunar Scout", "mass_kg": float(after_info.mass_kg), "rocket_math_mass_kg": after_math_mass, "thrust_n": float(after_info.thrust_n), "rocket_math_thrust_n": after_math_thrust, "delta_v_total_mps": float(after_info.delta_v_total_mps), "rocket_math_delta_v_total_mps": after_math_dv},
	}
	print("R40_MASS_DV_PROOF " + JSON.stringify(report["mass_delta_v_proof_coastal_to_lunar_scout"]))

	# Refusal 1: engines on (real handler, feedback + world unchanged).
	var stack_keep = gm.current_stack
	var id_keep: int = int(stack_keep.get_instance_id())
	stack_keep.set_engine(true, 0.5)
	check(str(gm.craft_fleet.active_id()) == "c_0002", "refusal setup: c_0002 active")
	check(map.fleet_action("fly", "c_0001") == false, "Fly during burn was refused")
	check(map.fleet_feedback() == "Can't switch: engines are on.", "Fly during burn reason: " + map.fleet_feedback())
	check(gm.current_stack == stack_keep and int(gm.current_stack.get_instance_id()) == id_keep, "refused burn swap left the world vehicle unchanged")
	check(str(gm.live_vehicle_info().design_name) == "Lunar Scout", "refused burn swap left Lunar Scout in the world")
	check(str(gm.craft_fleet.active_id()) == "c_0002", "refused burn swap left the active craft unchanged")
	stack_keep.set_engine(false, 0.0)

	# Refusal 2: in live ascent, no burn throttle but not on rails.
	check(gm.craft_fleet.data["active"] == "c_0002", "refusal 2 setup")
	gm.is_game_active = true
	gm.staging_manager.current_state = 2 # ASCENT
	var r_dyn: String = str(gm.craft_fleet.fly_block_reason("c_0001", {"throttle": 0.0, "engines_on": false, "in_atmosphere": false, "safe_orbit": true, "dynamic_flight": true}))
	check(r_dyn == "Can't switch: craft is flying, not on rails.", "live ascent refusal reason: " + r_dyn)
	check(gm.switch_active_craft("c_0001") == false, "live ascent switch was refused")
	check(gm.current_stack == stack_keep and str(gm.craft_fleet.active_id()) == "c_0002", "refused live ascent swap left world and active craft unchanged")
	check(str(gm.live_vehicle_info().design_name) == "Lunar Scout", "refused live ascent swap left Lunar Scout in the world")
	gm.staging_manager.current_state = 0
	gm.is_game_active = false

	# Refusal 3: atmosphere, docking, contact use plain reasons and never swap.
	var cases: Array = [
		[{"throttle": 0.0, "in_atmosphere": true, "safe_orbit": true}, "Can't switch: craft is in atmosphere."],
		[{"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "docking_transition": true}, "Can't switch: docking in progress."],
		[{"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "contact_transition": true}, "Can't switch: contact in progress."],
	]
	for c in cases:
		var got: String = str(gm.craft_fleet.fly_block_reason("c_0001", c[0]))
		check(got == str(c[1]), "refusal plain reason expected '%s' got '%s'" % [str(c[1]), got])
	report["refused_cases"] = ["engines are on", "craft is flying, not on rails", "craft is in atmosphere", "docking in progress", "contact in progress"]

func run() -> void:
	var args: Array = OS.get_cmdline_user_args()
	if args.has("--round40-boot-restore"):
		await _child_boot_readback()
		return
	_section_source_guard()
	await _section_boot_restore()
	if await _boot_main():
		var gm = _main.get_node("GameManager")
		await _section_presets(gm)
		await _section_fleet_fly_and_refusal(gm)
	print("REPORT_JSON=" + JSON.stringify(report))
	print("ROUND40_FLEET_LIVE_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)
