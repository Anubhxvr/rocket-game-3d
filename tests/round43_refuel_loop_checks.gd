extends SceneTree
## Round 43: full refuel loop from pad to the next burn through real player
## entry points. No state fields are set to skip a step.

const Design = preload("res://scripts/rocket_design.gd")
const Docking = preload("res://scripts/docking.gd")
const CraftParts = preload("res://scripts/craft_parts.gd")
const CraftStore = preload("res://scripts/craft_store.gd")
const CraftRails = preload("res://scripts/craft_rails.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const OrbitMapScript = preload("res://scripts/orbit_map.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Profile = preload("res://scripts/profile.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const Motion = preload("res://scripts/motion.gd")

var checks: int = 0
var failures: Array[String] = []
var rows: Array = []
var report: Dictionary = {}
var main = null
var gm = null
var hud = null
var tc = null
var map = null


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		print("FAIL: " + msg)
	return ok


func _design(name: String):
	for d in Design.presets():
		if str(d.design_name) == name:
			return d
	return null


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _process_frames(n: int) -> void:
	for i in n:
		await process_frame


func _fleet():
	return gm._ensure_craft_fleet()


func _target_id() -> String:
	var f = _fleet()
	if f == null:
		return ""
	return str(f.target().get("id", ""))


func _target_state() -> Dictionary:
	var f = _fleet()
	if f == null:
		return {}
	var tid := str(f.target().get("id", ""))
	if tid == "":
		return {}
	var rec: Dictionary = f.get_craft(tid)
	if rec.is_empty():
		return {}
	return CraftRails.state_for_craft(rec, gm.current_fleet_time())


func _orbit_speed(st: Dictionary) -> float:
	if st.is_empty():
		return 0.0
	return OrbitMath.speed(st)


func _dv(v) -> float:
	if v == null or not is_instance_valid(v):
		return 0.0
	var dry: float = maxf(1.0, float(v.dry_mass))
	var m0: float = dry + maxf(0.0, float(v.propellant_mass))
	var isp: float = maxf(1.0, float(v.specific_impulse))
	return isp * 9.80665 * log(maxf(1.000001, m0 / dry))


func _state_label() -> String:
	var os = gm.get_orbit_session()
	if not gm.docking_session.is_empty() and bool(gm.docking_session.get("ok", false)):
		var phase := str(gm.docking_session.get("phase", ""))
		if phase == "docked":
			return "DOCKED"
		if phase == "aborted":
			return "DOCK_ABORTED"
		if phase == "captured":
			return "CAPTURED"
		if phase == "terminal" or phase == "coast":
			return "MANUAL_TERMINAL" if str(gm.docking_session.get("mode", "")) == "manual" else "AUTO_TERMINAL"
	if os != null:
		return str(os.phase)
	if gm.staging_manager != null:
		return str(gm.staging_manager.MissionState.keys()[int(gm.staging_manager.current_state)])
	return "UNKNOWN"


func _distance_m() -> float:
	if not gm.docking_session.is_empty() and str(gm.docking_session.get("phase", "")) in ["terminal", "coast"]:
		var term: Dictionary = gm.docking_session.get("terminal", {})
		return float(term.get("distance", 0.0))
	var os = gm.get_orbit_session()
	var ts := _target_state()
	if os != null and not ts.is_empty():
		return Docking._distance(os.state, ts)
	if os != null and os.state is Dictionary and not (os.state as Dictionary).is_empty():
		return maxf(0.0, OrbitMath.radius(os.state) - CraftRails.body_radius(str(os.frame)))
	var v = gm.selected_vehicle
	if v != null and is_instance_valid(v):
		return maxf(0.0, float(v.altitude_asl))
	return 0.0


func _speed_mps() -> float:
	var os = gm.get_orbit_session()
	if os != null:
		return _orbit_speed(os.state)
	var v = gm.selected_vehicle
	if v != null and is_instance_valid(v):
		return float(v.total_speed)
	return 0.0


func _sim_time() -> float:
	var os = gm.get_orbit_session()
	if os != null:
		return float(os.time)
	if gm.staging_manager != null:
		return float(gm.staging_manager.mission_elapsed_time)
	return 0.0


func _row(step: String, entry_point: String, extra: Dictionary = {}) -> Dictionary:
	var v = gm.selected_vehicle
	var row := {
		"step": step,
		"entry_point": entry_point,
		"state": _state_label(),
		"distance_m": snappedf(_distance_m(), 0.001),
		"speed_mps": snappedf(_speed_mps(), 0.001),
		"mass_kg": snappedf(float(v.mass) if v != null and is_instance_valid(v) else 0.0, 0.001),
		"propellant_kg": snappedf(float(v.propellant_mass) if v != null and is_instance_valid(v) else 0.0, 0.001),
		"delta_v_mps": snappedf(_dv(v), 0.001),
		"sim_time_s": snappedf(_sim_time(), 0.001),
	}
	for k in extra.keys():
		row[k] = extra[k]
	rows.append(row)
	print("R43_STEP %s | state=%s | dist=%.3f m | speed=%.3f m/s | mass=%.1f kg | prop=%.1f kg | dv=%.1f m/s | t=%.1f s | entry=%s" % [
		step, str(row.state), float(row.distance_m), float(row.speed_mps), float(row.mass_kg), float(row.propellant_kg), float(row.delta_v_mps), float(row.sim_time_s), entry_point])
	return row


func _make_target_in_same_orbit() -> String:
	var f = _fleet()
	var active: Dictionary = f.active_craft()
	var tanker = _design("Tanker XL")
	var body := str(active.get("body", "earth"))
	var built: Dictionary = CraftParts.parts_from_design(tanker)
	var ship_parts: Array = []
	for raw in (built.get("parts", []) as Array):
		if int((raw as Dictionary).get("section", 0)) == 1:
			var p: Dictionary = (raw as Dictionary).duplicate(true)
			p["section"] = 0
			ship_parts.append(p)
	var tid: String = CraftStore.new_id(f.data)
	var rec: Dictionary = f.make_craft_record(tid, "Tanker XL", tanker, body, "orbit")
	rec["sections"] = [{"name": "Tanker XL", "fuel_owner": true}]
	rec["parts"] = ship_parts
	var sa: Dictionary = gm._active_orbit_state()
	var r_now: float = OrbitMath.radius(sa)
	var angle_now: float = atan2(float(sa.get("y", 0.0)), float(sa.get("x", 0.0)))
	rec["orbit"] = {"a": r_now, "e": 0.0, "i": 0.0, "raan": 0.0, "argp": 0.0, "M0": wrapf(angle_now - 0.52, 0.0, TAU)}
	rec["epoch"] = gm.current_fleet_time()
	rec["kind"] = "ship"
	var added: String = CraftStore.add_craft(f.data, rec)
	f.autosave("target_fixture")
	return added


func _open_map() -> void:
	tc.set_force_visible(true)
	await _frames(3)
	# Round 48/49: the production map layer is removed. The unwired map source
	# stays on disk, so this refuel-loop test drives a standalone map Control
	# through the same public _activate buttons; gameplay stays the real path.
	if map == null or not is_instance_valid(map):
		map = OrbitMapScript.new()
		map.setup(gm, hud)
		hud.add_child(map)
		map.apply_layout(Vector2(844, 390))
		hud.orbit_map = map
		await _frames(2)
	if not map.is_open():
		map.set_session(gm.get_orbit_session())
		map.set_craft_fleet(gm.get_craft_fleet())
		map.open_map()
	map.visible = true
	await _frames(2)


func _select_target(target_id: String) -> void:
	map._activate("fleet_toggle")
	await _frames(1)
	map._activate("fleet_row_" + target_id)
	await _frames(1)
	map._activate("fleet_action_target")
	await _frames(1)
	map._activate("fleet_close")
	await _frames(1)


func _hold_fore(state: int) -> void:
	# state: 1 fore, -1 aft, 0 release. Real touch buttons press/release inputs.
	var want_fore := state == 1
	var want_aft := state == -1
	if want_fore and not bool(gm.selected_vehicle.get_meta("r43_fore_held", false)):
		tc.simulate_press("BtnFore", 0)
		gm.selected_vehicle.set_meta("r43_fore_held", true)
	if not want_fore and bool(gm.selected_vehicle.get_meta("r43_fore_held", false)):
		if tc.get_control("BtnFore") != null:
			tc.simulate_release("BtnFore", 0)
		gm.selected_vehicle.set_meta("r43_fore_held", false)
	if want_aft and not bool(gm.selected_vehicle.get_meta("r43_aft_held", false)):
		tc.simulate_press("BtnAft", 0)
		gm.selected_vehicle.set_meta("r43_aft_held", true)
	if not want_aft and bool(gm.selected_vehicle.get_meta("r43_aft_held", false)):
		if tc.get_control("BtnAft") != null:
			tc.simulate_release("BtnAft", 0)
		gm.selected_vehicle.set_meta("r43_aft_held", false)


func run() -> void:
	var wall0 := Time.get_ticks_msec()
	Entitlements.set_dev_full_game_unlocked(true)
	CraftStore.delete_all()
	SaveStore.delete_file()
	SaveStore.reset()
	Profile.reset_profile()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	Motion.set_reduced(false)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(6)
	gm = main.get_node("GameManager")
	hud = main.get_node("UI/HUD")
	tc = hud.touch_controls

	# 1. Real Launch entry point: select mission and Coastal Standard.
	gm.select_mission("earth_orbit_01")
	gm.set_rocket_design(_design("Coastal Standard"))
	gm.start_mission()
	await _frames(2)
	_row("pad_launch", "GameManager.start_mission() (Launch button)")

	var sm = gm.staging_manager
	var saw_ascent := false
	var saw_stage := false
	var stable_deadline := 90000
	var steps := 0
	while steps < stable_deadline:
		await physics_frame
		steps += 1
		if not saw_ascent and sm != null and int(sm.current_state) == sm.MissionState.ASCENT:
			saw_ascent = true
			_row("liftoff_ascent", "automatic launch guidance (no player input)")
		if not saw_stage and sm != null and int(sm.current_state) == sm.MissionState.SEPARATED_FLIGHT:
			saw_stage = true
			await _frames(2)
			_row("staging_separation", "automatic staging event (StagingManager separation)")
		var os = gm.get_orbit_session()
		if os != null and str(os.phase) == "STABLE_ORBIT":
			break
		if gm.results_active:
			break
	var os_now = gm.get_orbit_session()
	check(saw_ascent, "ascent step reached")
	check(saw_stage, "staging separation reached")
	check(os_now != null and str(os_now.phase) == "STABLE_ORBIT", "Coastal Standard reached STABLE_ORBIT: " + (_state_label() if os_now == null else str(os_now.phase)))
	if os_now == null or str(os_now.phase) != "STABLE_ORBIT":
		_finish(wall0)
		return
	_row("orbit_stable", "autopilot circularize (OrbitalSession STABLE_ORBIT)")

	# 2. Clean the suborbital booster debris through the Fleet sheet so the
	# planned coast skip is not blocked by a debris record falling to Earth.
	await _open_map()
	map._activate("fleet_toggle")
	await _frames(1)
	map._activate("fleet_clean_debris")
	await _frames(1)
	map._activate("fleet_clean_confirm")
	await _frames(1)
	map._activate("fleet_close")
	await _frames(1)
	check(_fleet().count() == 1, "Fleet Clean Debris removed the separated booster record: count=%d" % _fleet().count())
	_row("fleet_debris_cleaned", "Orbit Map Fleet sheet Clean Debris + Remove Debris buttons")
	# 3. Target fixture: Tanker XL upper stage in the same orbit, behind in phase.
	gm._sync_fleet_orbit()
	var tid := _make_target_in_same_orbit()
	check(tid != "", "Tanker XL target record added")
	check(CraftParts.craft_has_open_port(_fleet().active_craft()), "active ship reports the nose contact port")
	check(CraftParts.craft_has_open_port(_fleet().get_craft(tid)), "Tanker XL reports the nose contact port")
	await _open_map()
	await _select_target(tid)
	check(_target_id() == tid, "target selected through Fleet UI: " + _target_id())
	_row("target_selected", "Orbit Map Fleet sheet Target button (fleet_action_target)")
	await _process_frames(2)

	# 3. Plan Dock through the Orbit Map button.
	map._activate("dock_plan")
	await _frames(2)
	var plan: Dictionary = map.dock_plan_for_test() if map.has_method("dock_plan_for_test") else map._dock_plan
	check(bool(plan.get("ok", false)), "dock plan ok: " + str(plan.get("reason", "")))
	if not bool(plan.get("ok", false)):
		_finish(wall0)
		return
	_row("dock_planned", "Orbit Map Plan Dock button (dock_plan -> GameManager.plan_docking)")

	# 4. Manual button: real coast skip to the planned 250 m stop, then manual.
	map._activate("dock_manual")
	await _frames(3)
	check(str(gm.docking_session.get("mode", "")) == "manual" and bool(gm.docking_session.get("ok", false)), "Manual docking session started: " + str(gm.docking_session.get("reason", "")))
	var term0: Dictionary = gm.docking_session.get("terminal", {})
	var d0 := float(term0.get("distance", -1.0))
	check(d0 > 200.0 and d0 < 300.0, "manual start at the 250 m coast stop, got %.1f m" % d0)
	check(str(gm.docking_proxy_kind_for_test()) == "real_body", "docking target proxy is the real target body")
	_row("close_to_250m", "Orbit Map Manual button (dock_manual -> GameManager.start_docking(manual))", {"terminal_distance_m": snappedf(d0, 0.001)})

	# Close the map with its Back button if any sheet left it open, then take
	# manual control by touch. Manual Dock already closes the map.
	if map.is_open() or hud.is_orbit_map_open():
		map._activate("back")
		await _frames(3)
	tc.simulate_tap("BtnAutopilot", 0)
	await _frames(3)
	var v = gm.selected_vehicle
	check(not bool(v.is_autopilot), "autopilot off through BtnAutopilot touch")
	tc.simulate_tap("BtnMove", 0)
	await _frames(3)
	check(bool(v.rcs_translation_mode), "MOVE on through BtnMove touch")
	_row("manual_control_taken", "Touch BtnAutopilot + BtnMove buttons")

	# 5. Fly the last metres with real FORE/AFT RCS touch buttons.
	var approach_frames := 0
	var approach_limit := 40000
	var last_state := 0
	while approach_frames < approach_limit:
		await physics_frame
		approach_frames += 1
		var s: Dictionary = gm.docking_session
		var term: Dictionary = s.get("terminal", {}) if s.get("terminal", {}) is Dictionary else {}
		var dist := float(term.get("distance", 999.0))
		var closing := float(term.get("closing_speed", 0.0))
		var phase := str(s.get("phase", ""))
		if phase == "docked" or phase == "aborted" or phase == "dock_refused" or bool(s.get("captured", false)):
			break
		# Real pilot law using the public closing profile. Slow down early
		# enough for the real 0.5 m/s^2 RCS translation budget to brake before
		# the 10 m and contact speed limits drop.
		var limit := Docking.closing_limit(dist)
		var desired := limit * 0.75
		if dist < 12.0:
			desired = minf(desired, Docking.closing_limit(8.0) * 0.75)
		if dist < 1.5:
			desired = minf(desired, 0.15)
		var cmd := 0
		if dist > 0.05:
			if closing < desired - 0.01:
				cmd = 1
			elif closing > desired + 0.01:
				cmd = -1
		if cmd != last_state:
			_hold_fore(cmd)
			last_state = cmd
	_hold_fore(0)
	tc.simulate_release_all()
	var ds: Dictionary = gm.docking_session
	check(str(ds.get("phase", "")) == "docked", "manual RCS approach captured and docked: phase=%s reason=%s dist=%s" % [str(ds.get("phase", "")), str(ds.get("abort_reason", ds.get("dock_refused_reason", ""))), str((ds.get("terminal", {}) as Dictionary).get("distance", -1.0))])
	check(gm.contact_targets.is_empty(), "docking proxy detached after dock")
	var capture: Dictionary = ds.get("port_capture", {}) if ds.get("port_capture", {}) is Dictionary else {}
	check(bool((capture.get("outcome", {}) as Dictionary).get("capture", false)), "capture accepted by real port contact_outcome: " + str(capture))
	if capture.is_empty():
		# Auto path does not run the manual port measurement; manual must have it.
		check(false, "manual capture must include real port measurement")
	_row("capture_docked", "Touch BtnFore/BtnAft RCS buttons (real RCS -> Docking.manual_live_step -> real port contact_outcome)", {"port_capture": capture})
	if str(ds.get("phase", "")) != "docked":
		_finish(wall0)
		return

	# 6. Pump with the real Fuel sheet: Fuel -> Transfer (2 s pump).
	await _frames(3)
	if map == null or not map.is_open():
		await _open_map()
	map._activate("dock_fuel_entry")
	await _frames(2)
	check(map.transfer_sheet_open(), "Fuel Transfer sheet opened")
	var asm_before: Dictionary = _fleet().active_craft()
	var prop_before := float(v.propellant_mass)
	var mass_before := float(v.mass)
	var dv_before_pump := _dv(v)
	var recv_before := 0.0
	var recv_tanks: Dictionary = _section_tank_sum(asm_before, 0)
	recv_before = float(recv_tanks.get("cur", 0.0))
	map._activate("transfer_go")
	await _frames(2)
	check(map.fuel_transfer_active(), "2 s pump started")
	var pump_frames := 0
	while pump_frames < 400 and map.fuel_transfer_active():
		await process_frame
		pump_frames += 1
	var probe = gm.selected_vehicle
	var prop_after := float(probe.propellant_mass)
	var mass_after := float(probe.mass)
	var dv_after_pump := _dv(probe)
	check(not map.transfer_sheet_open(), "pump completed and sheet closed")
	check(prop_after > prop_before + 1000.0, "propellant moved into the live ship: before=%.1f after=%.1f" % [prop_before, prop_after])
	var pump_row := _row("pump_complete", "Orbit Map Fuel button + Transfer button (dock_fuel_entry, transfer_go; 2 s pump)", {
		"propellant_before_kg": snappedf(prop_before, 0.001), "propellant_after_kg": snappedf(prop_after, 0.001),
		"mass_change_kg": snappedf(mass_after - mass_before, 0.001),
		"delta_v_before_mps": snappedf(dv_before_pump, 0.001), "delta_v_after_mps": snappedf(dv_after_pump, 0.001),
		"delta_v_returned_mps": snappedf(dv_after_pump - dv_before_pump, 0.001),
	})
	print("R43_PUMP prop_before=%.1f prop_after=%.1f mass_change=%.1f dv_before=%.1f dv_after=%.1f dv_returned=%.1f" % [prop_before, prop_after, mass_after - mass_before, dv_before_pump, dv_after_pump, dv_after_pump - dv_before_pump])
	report["pump_row"] = pump_row

	# 7. Undock through the Orbit Map Undock button.
	map._activate("dock_undock")
	await _frames(4)
	var active_after_undock: Dictionary = _fleet().active_craft()
	check(not bool(active_after_undock.get("docked", true)), "Undock split the assembly")
	check(_fleet().count() >= 2, "Undock created a separate tanker record")
	_row("undocked", "Orbit Map Undock button (dock_undock -> GameManager.undock_active_assembly)")

	# 8. Burn again: Orbit Map primary button raises apoapsis (100 m/s prograde
	# at next apoapsis) then primary executes the node.
	await _frames(3)
	if map == null or not map.is_open():
		await _open_map()
	var osb = gm.get_orbit_session()
	var events_before: int = (osb.events as Array).size() if osb != null and osb.events is Array else 0
	map._activate("primary")
	await _frames(3)
	var node: Dictionary = osb.node if osb != null and osb.node is Dictionary else {}
	check(bool(node.get("active", false)), "next burn node planned through map primary button: " + str(node))
	var target_dv := float(node.get("dv_total", 0.0))
	var target_kind := str(node.get("kind", ""))
	var before_burn_dv := _dv(gm.selected_vehicle)
	var before_burn_prop := float(gm.selected_vehicle.propellant_mass)
	var before_burn_speed := _speed_mps()
	_row("burn_target_set", "Orbit Map primary button (primary -> request_circularize / request_plan_transfer)", {
		"burn_target_dv_mps": snappedf(target_dv, 0.001), "burn_target_kind": target_kind,
		"burn_target_time_s": snappedf(float(node.get("time", 0.0)), 0.001),
	})
	map._activate("primary")
	await _frames(3)
	check(str(osb.phase) in ["NODE_WAIT", "NODE_BURN"] or bool(osb.burn.get("active", false)), "node execution started from primary button: phase=" + str(osb.phase))
	var burn_frames := 0
	var result_entry := {}
	while burn_frames < 30000:
		await physics_frame
		burn_frames += 1
		if osb.events is Array and (osb.events as Array).size() > events_before:
			for idx in range(events_before, (osb.events as Array).size()):
				var ev: Dictionary = (osb.events as Array)[idx]
				if str(ev.get("type", ev.get("event", ""))) == "node_result" or str(ev.get("kind", "")) != "":
					result_entry = ev
		if str(osb.phase) not in ["NODE_WAIT", "NODE_BURN"] and not bool(osb.burn.get("active", false)):
			break
	var after_burn_dv := _dv(probe)
	var after_burn_prop := float(probe.propellant_mass)
	var after_burn_speed := _speed_mps()
	check(burn_frames < 30000, "burn node finished")
	check(after_burn_prop < before_burn_prop, "burn consumed ship propellant: %.1f -> %.1f" % [before_burn_prop, after_burn_prop])
	check(after_burn_dv < before_burn_dv, "burn reduced available delta-v: %.1f -> %.1f" % [before_burn_dv, after_burn_dv])
	var burn_row := _row("burn_complete", "Orbit Map primary button (primary -> OrbitalSession.execute_node)", {
		"delta_v_before_burn_mps": snappedf(before_burn_dv, 0.001), "delta_v_after_burn_mps": snappedf(after_burn_dv, 0.001),
		"propellant_before_burn_kg": snappedf(before_burn_prop, 0.001), "propellant_after_burn_kg": snappedf(after_burn_prop, 0.001),
		"speed_before_burn_mps": snappedf(before_burn_speed, 0.001), "speed_after_burn_mps": snappedf(after_burn_speed, 0.001),
		"burn_target_dv_mps": snappedf(target_dv, 0.001), "burn_target_kind": target_kind,
		"node_result": result_entry,
	})
	print("R43_BURN dv_before=%.1f dv_after=%.1f prop=%.1f->%.1f speed=%.1f->%.1f target=%.1f (%s)" % [before_burn_dv, after_burn_dv, before_burn_prop, after_burn_prop, before_burn_speed, after_burn_speed, target_dv, target_kind])
	report["burn_row"] = burn_row
	_finish(wall0)


func _section_tank_sum(asm: Dictionary, section: int) -> Dictionary:
	var cur := 0.0
	var mx := 0.0
	for raw in (asm.get("parts", []) as Array):
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw
		if int(p.get("section", 0)) != section:
			continue
		for item in (p.get("fuel", []) as Array):
			if item is Array and (item as Array).size() >= 2:
				cur += float((item as Array)[0])
				mx += float((item as Array)[1])
	return {"cur": cur, "max": mx}


func _finish(wall0: int) -> void:
	var wall_ms := Time.get_ticks_msec() - wall0
	report["checks"] = checks
	report["failures"] = failures
	report["rows"] = rows
	report["wall_ms"] = wall_ms
	report["wall_s"] = snappedf(float(wall_ms) / 1000.0, 0.001)
	report["godot"] = Engine.get_version_info().get("string", "")
	var f := FileAccess.open("res://docs/round43_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("R43_WALL wall_s=%.3f wall_ms=%d" % [float(wall_ms) / 1000.0, wall_ms])
	print("ROUND43_REFUEL_LOOP_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	if main != null:
		main.queue_free()
	await _frames(2)
	quit(0 if failures.is_empty() else 1)
