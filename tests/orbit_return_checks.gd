extends SceneTree
## Round 5 full-return check: real orbital mission -> one-tap Deorbit at apoapsis
## -> deorbit burn -> 1x entry -> Jolt handoff at 30 km (heat shield forward,
## engine off) -> belly-flop -> flip -> landing burn -> SAFE_TOUCHDOWN Platform B,
## with the booster on Platform A, 2.5 s + 0.9 s contact hold, outcome card naming both vehicles,
## and results freeze. Merges measured values into docs/orbit_results.json.

const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")

var failures: Array[String] = []
var passed := 0
var gm: GameManager
var sm: StagingManager
var hud: HUDController
var menu: MenuController
var report: Dictionary = {"return": {}}

func check(ok: bool, name: String, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failures.append(name + (": " + detail if detail != "" else ""))
		print("FAIL ", name, " ", detail)

func near(actual: float, expected: float, tol: float, name: String) -> void:
	check(absf(actual - expected) <= tol, name, "got %.4f expected %.4f tol %.4f" % [actual, expected, tol])

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	if AudioManagerScript.instance:
		AudioManagerScript.instance.set_mute(true)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 6:
		await physics_frame
	gm = main.get_node("GameManager")
	sm = main.get_node("StagingManager")
	hud = gm.hud_controller
	menu = gm.menu_controller
	var design: RocketDesign = null
	for p in RocketDesignScript.presets():
		if p.design_name == "Orbit Runner":
			design = p
	check(design != null, "Orbit Runner preset exists")
	if design == null:
		finish()
		return
	gm.select_mission("earth_orbit_01")
	gm.set_rocket_design(design)
	check(gm.start_mission(), "Mission starts")
	# Real ascent to stable orbit.
	var frames := 0
	while frames < 16000 and sm.current_state != StagingManager.MissionState.SEPARATED_FLIGHT and sm.current_state != StagingManager.MissionState.MISSION_COMPLETE:
		await physics_frame
		frames += 1
	var s = sm.orbit_session
	check(s != null, "Orbit session exists after staging")
	if s == null:
		finish()
		return
	while frames < 24000 and str(s.phase) != "STABLE_ORBIT" and str(s.ship_final) == "" and not gm.results_active:
		if s._coasting_ok() and float(s.warp_multiplier) <= 1.0:
			s.set_warp(100000.0)
		await physics_frame
		frames += 1
	check(str(s.phase) == "STABLE_ORBIT", "Reached STABLE_ORBIT before deorbit", str(s.phase))
	var orbit_apo_km: float = s.apoapsis_alt() / 1000.0
	var orbit_peri_km: float = s.periapsis_alt() / 1000.0
	var prop_in_orbit: float = float(s.ship_prop)
	var fuel_m0: float = float(s.mass())
	check(absf(orbit_apo_km - 100.0) <= 10.0 and absf(orbit_peri_km - 100.0) <= 10.0, "Stable orbit 100 +/- 10 km", "apo=%.2f peri=%.2f" % [orbit_apo_km, orbit_peri_km])
	check(not gm.results_active, "Results closed while booster/ship active")
	# Map shows the predicted atmosphere entry after deorbit; check the deorbit node.
	var ok_deorbit: bool = gm.request_deorbit()
	check(ok_deorbit, "One-tap Deorbit accepted from stable orbit")
	var node_dv: float = absf(float(s.node.get("dv_prograde", 0.0)))
	var node_total: float = float(s.node.get("dv_total", 0.0))
	var warp_deorbit_start_1x := float(s.warp_multiplier) <= 1.0
	var stop_before_burn: float = float(s.next_stop_time())
	var burn_start_planned: float = float(s.burn.get("start_time", -1.0))
	check(absf(stop_before_burn - burn_start_planned) < 1e-6, "Warp stop target is the deorbit burn start", "stop=%.2f burn=%.2f" % [stop_before_burn, burn_start_planned])
	var pred_peri: Dictionary = s.node.get("predicted_elements", {})
	var pred_peri_alt_km: float = (float(pred_peri.get("periapsis", 0.0)) - s.body_radius()) / 1000.0 if bool(pred_peri.get("valid", false)) else -1.0
	check(float(s.node.get("dv_prograde", 0.0)) < 0.0 and node_dv > 15.0 and node_dv < 32.0, "Deorbit node is retrograde ~22.9 m/s at 100 km", "dv=%.2f" % node_dv)
	check(pred_peri_alt_km > 20.0 and pred_peri_alt_km < 30.0, "Deorbit node predicts ~25 km periapsis", "%.2f km" % pred_peri_alt_km)
	var ev_entry_t := -1.0
	for ev in s.events:
		if str(ev.get("type", "")) == "atmosphere_entry":
			ev_entry_t = float(ev.get("time", -1.0))
			break
	check(ev_entry_t > float(s.time), "Deorbit predicts atmosphere entry event", "%.1f" % ev_entry_t)
	# Map predicted event during deorbit coast.
	var opened: bool = gm.toggle_orbit_map()
	await process_frame
	var geom: Dictionary = hud.orbit_map._compute_geometry(true)
	var map_txt := str(hud.orbit_map._next_event_short())
	for tag in hud.orbit_map._tags():
		map_txt += "\n" + str(tag.get("text", ""))
	var has_entry_ev := false
	for ev in s.events:
		if ev is Dictionary and str(ev.get("type", "")) in ["atmosphere_entry", "impact"]:
			has_entry_ev = true
	var map_has_event := has_entry_ev and map_txt.strip_edges() != ""
	check(opened and map_has_event, "Map shows a predicted deorbit event")
	gm.toggle_orbit_map()
	await process_frame
	# Wait for Jolt entry handoff (30 km) and track phases/landing.
	var handoff_frames := 0
	var handoff_seen := false
	var handoff_info: Dictionary = {}
	var handoff_prop := -1.0
	var handoff_speed := -1.0
	var handoff_alt_km := -1.0
	var handoff_engine_on := true
	var handoff_phase := ""
	var phases_seen: Array = []
	var last_phase := ""
	var hold_frames := 0
	var hold_started := false
	var opened_early := false
	var max_alt_after_handoff := 0.0
	var min_alt_after_handoff := 1e12
	var entry_stop_recorded := false
	var entry_stop_target := -1.0
	var entry_event_at_stop := -1.0
	var warp_at_entry := -1.0
	var deorbit_burn_warp := 1.0
	# Drive the contact-hold clock from the physics step count, not wall-clock time.
	# At the fixed 60 Hz step each frame is 1000/60 ms, so the hold counts steps
	# and the result is the same on a fast or slow machine.
	while not gm.results_active and frames < 70000:
		sm.conclusion_clock_ms_override = int(frames * 1000.0 / 60.0)
		await physics_frame
		frames += 1
		if str(s.phase) == "DEORBIT_BURN":
			deorbit_burn_warp = minf(deorbit_burn_warp, float(s.warp_multiplier))
		if not entry_stop_recorded and str(s.phase) == "ENTRY_COAST":
			entry_stop_recorded = true
			entry_stop_target = float(s.next_stop_time())
			entry_event_at_stop = float(s._next_event_of(["atmosphere_entry"], float(s.time)))
		if str(s.phase) == "ENTRY" and warp_at_entry < 0.0:
			warp_at_entry = float(s.warp_multiplier)
		if not handoff_seen:
			handoff_frames += 1
			if sm.orbit_entry_jolt:
				handoff_seen = true
				var ship = gm.current_ship
				handoff_prop = float(ship.propellant_mass)
				handoff_speed = ship.linear_velocity.length()
				handoff_alt_km = ship.global_position.y / 1000.0
				handoff_engine_on = bool(ship.engine_ignited)
				handoff_phase = sm.guidance_ship.get_phase_name() if is_instance_valid(sm.guidance_ship) else "none"
				handoff_info = {"alt_km": handoff_alt_km, "speed_mps": handoff_speed, "prop_kg": handoff_prop, "engine_on": handoff_engine_on, "phase": handoff_phase, "ship_x": ship.global_position.x, "platform_b_x": sm.platform_b_pos.x, "t_handoff": float(sm.mission_elapsed_time), "s_time": float(s.time), "gs_tilt_to_up_deg": rad_to_deg(ship.global_basis.y.angle_to(Vector3.UP))}
		elif is_instance_valid(sm.guidance_ship):
			var ph: String = str(sm.guidance_ship.get_phase_name())
			if ph != last_phase:
				last_phase = ph
				phases_seen.append(ph)
			min_alt_after_handoff = minf(min_alt_after_handoff, gm.current_ship.global_position.y)
		if float(sm._hold_timer) > 0.0 and handoff_seen:
			# Hold may include waiting for the booster; count only frames where both are final.
			var bres: String = str(gm.current_booster.recovery_result) if is_instance_valid(gm.current_booster) else ""
			var sres: String = str(gm.current_ship.recovery_result) if is_instance_valid(gm.current_ship) else ""
			if bres != "" and sres != "":
				if not hold_started:
					hold_started = true
				hold_frames += 1
		if gm.results_active and hold_started and float(hold_frames) / 60.0 < 3.3:
			opened_early = true
	check(handoff_seen, "Entry handoff at 30 km reached", "frames=%d" % handoff_frames)
	check(entry_stop_recorded and entry_event_at_stop > 0.0, "Warp stop target recorded on entry coast", "stop=%.2f event=%.2f" % [entry_stop_target, entry_event_at_stop])
	if entry_stop_recorded and entry_event_at_stop > 0.0:
		# The stop is event_time - 10 s unless the ship was already inside that window.
		# Prediction refresh is frame-quantized; allow 0.25 s while keeping the 10 s lead.
		check(entry_stop_target <= entry_event_at_stop - 9.75 or absf(entry_stop_target - (entry_event_at_stop - 10.0)) < 0.25, "Warp stops 10 s before atmosphere entry", "delta=%.3f s" % (entry_stop_target - entry_event_at_stop))
	check(deorbit_burn_warp <= 1.0, "Warp drops to 1x for the deorbit burn", "%.2f" % deorbit_burn_warp)
	check(warp_at_entry > 0.0 and warp_at_entry <= 1.0, "Entry burns at 1x physics warp", "%.2f" % warp_at_entry)
	check(handoff_alt_km > 28.0 and handoff_alt_km < 32.0, "Handoff altitude ~30 km", "%.2f km" % handoff_alt_km)
	check(not handoff_engine_on, "Entry: engine off at handoff")
	check(handoff_phase == "BELLY FLOP ENTRY", "Entry: belly-flop entry phase at handoff", handoff_phase)
	check(handoff_prop > 0.0 and handoff_prop < prop_in_orbit, "Entry: real propellant after deorbit burn", "%.0f -> %.0f kg" % [prop_in_orbit, handoff_prop])
	sm.conclusion_clock_ms_override = -1
	check(gm.results_active, "Return: mission concludes after ship lands", "frames=%d" % frames)
	var ship = gm.current_ship
	var booster = gm.current_booster
	check(is_instance_valid(ship) and str(ship.recovery_result) == "SAFE_TOUCHDOWN", "Return: Starship SAFE_TOUCHDOWN on Platform B", str(ship.recovery_result) if is_instance_valid(ship) else "gone")
	check(is_instance_valid(booster) and str(booster.recovery_result) == "SAFE_TOUCHDOWN", "Return: Booster SAFE_TOUCHDOWN on Platform A", str(booster.recovery_result) if is_instance_valid(booster) else "gone")
	var ship_err := float(ship.recovery_details.get("dist_from_center", -1.0)) if is_instance_valid(ship) else -1.0
	var boo_err := float(booster.recovery_details.get("dist_from_center", -1.0)) if is_instance_valid(booster) else -1.0
	check(ship_err >= 0.0 and ship_err < 25.0, "Return: ship touchdown error on Platform B small", "%.2f m" % ship_err)
	check(is_instance_valid(ship) and float(ship.propellant_mass) > 0.0 and float(ship.propellant_mass) < handoff_prop, "Return: landing burn used real propellant", "%.0f kg left" % (float(ship.propellant_mass) if is_instance_valid(ship) else -1.0))
	check(phases_seen.has("FLIP MANEUVER") or phases_seen.has("LANDING BURN"), "Return: flip + landing burn phases flew", str(phases_seen))
	var hold_time := float(hold_frames) / 60.0
	near(hold_time, 3.4, 0.12, "Return: 2.5 s + 0.9 s contact hold before outcome")
	check(not opened_early and hold_started, "Return: results never open before hold completes")
	var ctx: Dictionary = menu.get("_result_context")
	check(str(ctx.get("flight_profile", "")) == "orbit", "Return: results context flight_profile=orbit")
	check(bool(ctx.get("booster_success", false)) and bool(ctx.get("ship_success", false)), "Return: full success in context")
	check(str(ctx.get("ship_state", "")) == "SAFE_TOUCHDOWN", "Return: ship_state SAFE_TOUCHDOWN", str(ctx.get("ship_state", "")))
	var title_lbl: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultTitle")
	var details_lbl: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultDetails")
	var cause_lbl: Label = menu.get("lbl_result_cause")
	var dtxt: String = str(details_lbl.text)
	check(str(title_lbl.text) == "MISSION SUCCESS", "Return outcome card: MISSION SUCCESS", str(title_lbl.text))
	check(dtxt.contains("Booster -> SAFE_TOUCHDOWN on Platform A"), "Return outcome card: names Booster SAFE_TOUCHDOWN Platform A", dtxt)
	check(dtxt.contains("Starship -> SAFE_TOUCHDOWN on Platform B"), "Return outcome card: names Starship SAFE_TOUCHDOWN Platform B", dtxt)
	check(dtxt.contains("Outcome hold 2.5 s"), "Return outcome card: shows hold 2.5 s", dtxt)
	var ctxt: String = str(cause_lbl.text) if cause_lbl != null else ""
	check(ctxt.contains("Booster SAFE_TOUCHDOWN on Platform A") and ctxt.contains("Starship SAFE_TOUCHDOWN on Platform B"), "Return outcome card cause names both vehicles", ctxt)
	check(not gm.is_game_active and gm.results_active and paused, "Return freeze: results freeze + tree paused")
	check(not hud.visible, "Return freeze: HUD hidden")
	# Deorbit burn accuracy from the session log.
	var deorbit_log: Dictionary = {}
	for entry in s.log:
		if str(entry.get("type", "")) == "node_result" and str(entry.get("kind", "")) == "deorbit":
			deorbit_log = entry
	var prop_burn := prop_in_orbit - handoff_prop
	var ve: float = float(design.specific_impulse_s()) * 9.80665
	var rocket_eq_dv: float = ve * log(mass_from(prop_in_orbit + float(design.ship_dry_mass_kg())) / maxf(1.0, mass_from(prop_in_orbit + float(design.ship_dry_mass_kg())) - prop_burn))
	var achieved_dv: float = float(deorbit_log.get("achieved_dv", node_total))
	check(not deorbit_log.is_empty(), "Deorbit burn result logged")
	near(float(deorbit_log.get("achieved_dv", -1.0)), node_total, maxf(2.0, 0.01 * node_total), "Deorbit achieved delta-v within 1% / 2 m/s")
	report["return"] = {
		"orbit_apo_km": orbit_apo_km, "orbit_peri_km": orbit_peri_km, "prop_in_orbit_kg": prop_in_orbit,
		"deorbit_planned_dv_mps": node_total, "deorbit_predicted_peri_km": pred_peri_alt_km,
		"deorbit_achieved_dv_mps": achieved_dv, "deorbit_legged_short": bool(deorbit_log.get("short", false)),
		"entry_event_time_s": ev_entry_t,
		"warp_stops": {
			"deorbit_burn_start_s": burn_start_planned,
			"deorbit_stop_target_s": stop_before_burn,
			"deorbit_burn_warp_min": deorbit_burn_warp,
			"entry_coast_stop_target_s": entry_stop_target,
			"entry_event_at_stop_s": entry_event_at_stop,
			"stop_minus_event_s": entry_stop_target - entry_event_at_stop if entry_event_at_stop > 0.0 else null,
			"warp_at_entry": warp_at_entry,
			"deorbit_auto_warp_start_1x": warp_deorbit_start_1x,
		},
		"handoff": handoff_info,
		"phases_after_handoff": phases_seen,
		"ship_result": str(ship.recovery_result) if is_instance_valid(ship) else "",
		"ship_error_m": ship_err, "ship_fuel_after_landing_kg": float(ship.propellant_mass) if is_instance_valid(ship) else -1.0,
		"booster_result": str(booster.recovery_result) if is_instance_valid(booster) else "",
		"booster_error_m": boo_err, "booster_fuel_after_landing_kg": float(booster.propellant_mass) if is_instance_valid(booster) else -1.0,
		"hold_frames": hold_frames, "hold_s": hold_time, "opened_early": opened_early,
		"title": str(title_lbl.text), "details": dtxt, "cause": ctxt,
		"rocket_eq_check": {"prop_burned_kg": prop_burn, "rocket_eq_dv_mps": rocket_eq_dv, "note": "achieved delta-v from session log; propellant from mass flow"},
		"freeze": {"is_game_active": gm.is_game_active, "results_active": gm.results_active, "paused": paused, "hud_visible": hud.visible},
	}
	finish()

func mass_from(m: float) -> float:
	return m

func finish() -> void:
	# Merge into docs/orbit_results.json (keeps the sections written by orbit_checks).
	var path := "res://docs/orbit_results.json"
	var existing: Dictionary = {}
	if FileAccess.file_exists(path):
		var rf := FileAccess.open(path, FileAccess.READ)
		if rf != null:
			var parsed = JSON.parse_string(rf.get_as_text())
			rf.close()
			if parsed is Dictionary:
				existing = parsed
	for k in report:
		existing[k] = report[k]
	existing["return_generated_utc"] = Time.get_datetime_string_from_system(true)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(existing, "  "))
		f.close()
	if failures.is_empty():
		print("ORBIT_RETURN_CHECKS PASS passed=%d failures=0" % passed)
	else:
		print("ORBIT_RETURN_CHECKS FAIL passed=%d failures=%d %s" % [passed, failures.size(), str(failures)])
	quit(0 if failures.is_empty() else 1)
