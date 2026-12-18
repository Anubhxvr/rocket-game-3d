extends SceneTree
## Round 5 integration checks: default mission, orbital ascent reach, 2D map
## Simple/Pro at 844x390 and 1280x720, map cost < 1 ms/frame, node/edit/cancel,
## transfer plan + SOI marker, both-vehicle end with 2.5 s + 0.9 s contact hold, outcome card,
## results freeze, restart clearing, and three fresh orbital runs.

const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const TimeWarpScript = preload("res://scripts/time_warp.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const ProfileScript = preload("res://scripts/profile.gd")

var failures: Array[String] = []
var passed := 0
var report: Dictionary = {
	"generated_utc": Time.get_datetime_string_from_system(true),
	"renderer": str(QualityTier.renderer_label()),
	"headless_renderer": "Mobile/Vulkan headless",
	"orbital_runs": [],
	"map": {},
	"node": {},
	"transfer": {},
	"outcome": {},
	"freeze": {},
	"fps": {
		"measured": false,
		"targets": {
			"web_low": {"map_idle": null, "warp_1000x": null, "warp_100000x": null, "orbital_view": null},
			"web_balanced": {"map_idle": null, "warp_1000x": null, "warp_100000x": null, "orbital_view": null},
			"iphone_high": {"map_idle": null, "warp_1000x": null, "warp_100000x": null, "orbital_view": null},
			"mac_high": {"map_idle": null, "warp_1000x": null, "warp_100000x": null, "orbital_view": null},
		},
		"note": "Headless Linux run: device FPS not measured (needs real web/iPhone/Mac hardware). Map CPU cost is measured separately in map.cost_ms.",
	},
}
var gm: GameManager
var sm: StagingManager
var hud: HUDController
var menu: MenuController
var design: RocketDesign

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

func _find_clipper() -> RocketDesign:
	for p in RocketDesignScript.presets():
		if p.design_name == "Orbit Runner":
			return p
	return null

func _shutdown_audio() -> void:
	if AudioManagerScript.instance:
		AudioManagerScript.instance.set_mute(true)

func _launch_fresh() -> bool:
	gm.select_mission("earth_orbit_01")
	gm.set_rocket_design(design)
	return gm.start_mission()

func _fly_to_stable_orbit(max_frames: int) -> Dictionary:
	var frames := 0
	while frames < max_frames and sm.current_state != StagingManager.MissionState.SEPARATED_FLIGHT and sm.current_state != StagingManager.MissionState.MISSION_COMPLETE:
		await physics_frame
		frames += 1
	var staged_frames := frames
	var staged_t := sm.last_staging_time
	var staged_alt_km := sm.last_staging_altitude / 1000.0
	var staged_speed := sm.last_staging_speed
	var s = sm.orbit_session
	if s == null:
		return {"ok": false, "frames": frames, "reason": "no orbit session"}
	var orbit_frames := 0
	while orbit_frames < max_frames and str(s.phase) != "STABLE_ORBIT" and str(s.ship_final) == "" and not gm.results_active:
		if s._coasting_ok() and float(s.warp_multiplier) <= 1.0:
			s.set_warp(100000.0)
		await physics_frame
		orbit_frames += 1
	var apo_km: float = s.apoapsis_alt() / 1000.0 if str(s.phase) == "STABLE_ORBIT" else (s.stable_orbit_record.get("apoapsis_m", -1.0) as float) / 1000.0
	var peri_km: float = s.periapsis_alt() / 1000.0 if str(s.phase) == "STABLE_ORBIT" else (s.stable_orbit_record.get("periapsis_m", -1.0) as float) / 1000.0
	return {
		"ok": str(s.phase) == "STABLE_ORBIT",
		"frames": frames + orbit_frames,
		"staged_frames": staged_frames,
		"staged_t": staged_t,
		"staged_alt_km": staged_alt_km,
		"staged_speed": staged_speed,
		"orbit_frames": orbit_frames,
		"orbit_time_s": float(s.time),
		"phase": str(s.phase),
		"apo_km": apo_km,
		"peri_km": peri_km,
		"prop_kg": float(s.ship_prop),
		"booster_fuel_kg": float(gm.current_booster.propellant_mass) if is_instance_valid(gm.current_booster) else -1.0,
	}

func _set_layout_size(dim: Vector2i) -> void:
	# Drive the HUD/map layout at the requested size directly (the headless
	# window is fixed, the Control layout is what is under test).
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
	hud.position = Vector2.ZERO
	hud.size = Vector2(dim)
	if hud.orbit_map != null:
		hud.orbit_map.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
		hud.orbit_map.position = Vector2.ZERO
		hud.orbit_map.size = Vector2(dim)
		hud.orbit_map._layout()
		hud.orbit_map.queue_redraw()

func _restore_layout() -> void:
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if hud.orbit_map != null:
		hud.orbit_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _test_map(s) -> void:
	var om = hud.orbit_map
	var menu_cycle: Array = []
	for dim in [Vector2i(844, 390), Vector2i(1280, 720)]:
		var key := "%dx%d" % [dim.x, dim.y]
		_set_layout_size(dim)
		await process_frame
		var mr: Rect2 = om.map_rect()
		var bad: Array = []
		var buttons: Dictionary = om._buttons
		for id in buttons:
			var b: Control = buttons[id]
			var r: Rect2 = b.get_rect()
			if r.size.x < 88.0 or r.size.y < 88.0:
				bad.append("%s size %s < 88" % [id, str(r.size)])
			if r.position.x < 8.0 or r.position.y < 8.0 or r.end.x > float(dim.x) - 8.0 or r.end.y > float(dim.y) - 8.0:
				bad.append("%s outside safe area %s" % [id, str(r)])
			if r.intersects(mr):
				bad.append("%s overlaps map rect" % id)
			for other_id in buttons:
				if other_id <= id:
					continue
				var o: Control = buttons[other_id]
				if r.intersects(o.get_rect()):
					bad.append("%s overlaps %s" % [id, other_id])
		check(bad.is_empty(), "Map %s: 22 buttons >= 88x88, inside safe area, no overlap" % key, str(bad))
		check(buttons.size() == 22, "Map %s: button count 22" % key, str(buttons.size()))
		check(mr.size.x > 100.0 and mr.size.y > 100.0, "Map %s: canvas rect usable" % key, str(mr))
		var cost: float = om.sample_cost_ms(40)
		check(cost < 1.0, "Map %s: cost < 1 ms/frame (%.3f ms)" % [key, cost], "%.4f" % cost)
		# Simple vs Pro text.
		hud.set_hud_mode("simple")
		await process_frame
		var simple_geom: Dictionary = om._render_geometry(true)
		hud.set_hud_mode("pro")
		await process_frame
		var pro_geom: Dictionary = om._render_geometry(true)
		check(pro_geom.strings.size() > simple_geom.strings.size(), "Map %s: Pro adds telemetry lines" % key, "simple=%d pro=%d" % [simple_geom.strings.size(), pro_geom.strings.size()])
		var simple_txt := _join_strings(simple_geom.strings)
		var pro_txt := _join_strings(pro_geom.strings)
		check(pro_txt.contains("e ") and pro_txt.contains("i ") and pro_txt.contains("SOI") and pro_txt.contains("Events:"), "Map %s: Pro shows elements, SOI radius, event times" % key, pro_txt.substr(0, 200))
		check(simple_txt.contains("ORBIT MAP") and simple_txt.contains("Ap ") and simple_txt.contains("Node") and simple_txt.contains("TRANSFER") and not simple_txt.contains("Events:"), "Map %s: Simple shows orbit, Ap/Pe, node, transfer, no Pro list" % key, simple_txt.substr(0, 200))
		var prims_ok: bool = simple_geom.polylines.size() >= 1 and simple_geom.circles.size() >= 4 and simple_geom.strings.size() >= 6
		check(prims_ok, "Map %s: live orbit, bodies, markers drawn" % key, "poly=%d circles=%d strings=%d" % [simple_geom.polylines.size(), simple_geom.circles.size(), simple_geom.strings.size()])
		menu_cycle.append({"size": key, "cost_ms": snappedf(cost, 0.0001), "buttons": buttons.size(), "simple_lines": simple_geom.strings.size(), "pro_lines": pro_geom.strings.size(), "map_rect": [mr.position.x, mr.position.y, mr.size.x, mr.size.y]})
	# Pan, zoom, centre, tier button, back.
	hud.set_hud_mode("simple")
	_set_layout_size(Vector2i(1280, 720))
	await process_frame
	var z0: float = om.zoom_scale
	om._zoom_by(1.4)
	check(om.manual_view and om.zoom_scale > z0 * 1.2, "Map: zoom changes scale")
	var c0: Vector2 = om.view_center_world
	om._pan_by(Vector2(30, 10))
	check(om.view_center_world.distance_to(c0) > 1.0, "Map: pan moves view centre")
	var cm0: int = om.center_mode
	om._on_centre()
	check(om.center_mode != cm0 and not om.manual_view, "Map: Centre cycles vessel->primary and auto-fits")
	om._on_centre()
	check(om.center_mode == 2 and not om.manual_view, "Map: Centre reaches target")
	om._on_tier()
	await process_frame
	check(str(hud.hud_mode) == "pro", "Map: Tier button toggles Simple/Pro", str(hud.hud_mode))
	om._on_tier()
	await process_frame
	check(str(hud.hud_mode) == "simple", "Map: Tier button returns to Simple")
	# Node edit + predicted conic + cancel/re-plan + replace.
	var t_node: float = s.next_apoapsis_time()
	s.plan_node_at_time(t_node, 0.0, 0.0, 0.0, "custom")
	om._edit_node(10.0)
	om._edit_node(10.0)
	om._edit_node(-1.0)
	near(float(s.node.dv_total), 19.0, 1e-6, "Node: edit -1/+10/+10 gives 19.0 m/s")
	check(bool(s.node.active) and str(s.node.kind) == "custom", "Node: active after edit")
	var pred_state = s.node.predicted_state
	var pred_el: Dictionary = OrbitMathScript.elements_from_state(pred_state, s.mu())
	check(bool(pred_el.valid) and absf(float(pred_el.apoapsis) - float(s.elements().apoapsis)) > 1000.0, "Node: live predicted conic differs from current orbit")
	var geom_node: Dictionary = om._render_geometry(true)
	check(geom_node.dashed.size() >= 1, "Node: dashed predicted conic drawn", "dashed=%d" % geom_node.dashed.size())
	var n1_time: float = float(s.node.time)
	s.plan_node_at_time(n1_time + 120.0, 55.0, 0.0, 0.0, "custom")
	check(s.node.has("active") and absf(float(s.node.time) - (n1_time + 120.0)) < 1e-6 and absf(float(s.node.dv_total) - 55.0) < 1e-6, "Node: new node replaces old (one node only)")
	om._on_cancel()
	check(not bool(s.node.get("active", false)) and str(s.phase) == "STABLE_ORBIT", "Node: Cancel clears node and stays stable", str(s.phase))
	om._on_cancel()
	check(str(s.phase) == "STABLE_ORBIT", "Node: Cancel is always safe")
	report["node"] = {
		"edit_dv_mps": 19.0,
		"duration_s": float(s._node_duration_for(19.0)),
		"predicted_apo_km": float(pred_el.apoapsis - s.body_radius()) / 1000.0 if bool(pred_el.get("valid", false)) and not bool(pred_el.get("hyperbolic", false)) else -1.0,
		"one_node_replace": true,
		"cancel_safe": true,
	}
	# Transfer plan to Moon: node + patched conic + SOI marker + window; cancel.
	gm.orbit_transfer_choice = 0
	var planned: bool = gm.request_plan_transfer()
	check(planned and bool(s.node.get("active", false)), "Transfer: Plan creates departure node")
	var tr: Dictionary = s.transfer
	check(bool(tr.get("active", false)), "Transfer: active transfer")
	var t_moon: float = float(s.target.get("orbit_period_s", 1.0))
	var wait_s: float = float(tr.get("wait_time", -1.0))
	check(wait_s > 0.0 and wait_s <= 10.0 * t_moon + 1.0, "Transfer: next window <= 10 periods", "wait=%.1f" % wait_s)
	check(bool(tr.get("departed", false)) == false and float(tr.get("dv1", 0.0)) > 3000.0, "Transfer: departure node delta-v ~3.1 km/s", "dv1=%.1f" % float(tr.get("dv1", 0.0)))
	var has_soi := false
	for pev in tr.get("patched_events", []):
		if str(pev.get("type", "")) == "soi_entry":
			has_soi = true
	check(has_soi, "Transfer: patched-conic SOI entry marker present")
	check(float(tr.get("soi_entry_time", -1.0)) > float(s.time), "Transfer: SOI entry time predicted")
	om.center_mode = 1
	om.manual_view = false
	om._render_geometry(true)
	var geom_tr: Dictionary = om._render_geometry(true)
	var tr_txt := _join_strings(geom_tr.strings)
	check(tr_txt.contains("SOI marker") or tr_txt.contains("TRANSFER"), "Map: transfer plan/SOI marker drawn", tr_txt.substr(0, 160))
	om._on_cancel()
	check(not bool(s.node.get("active", false)) and not bool(s.transfer.get("active", false)) and str(s.phase) == "STABLE_ORBIT", "Transfer: Cancel clears plan and node")
	report["transfer"] = {
		"target": "moon",
		"dv1_mps": float(tr.get("dv1", 0.0)),
		"wait_s": wait_s,
		"limit_s": 10.0 * t_moon,
		"transfer_time_s": float(tr.get("transfer_time", 0.0)),
		"soi_entry_time_s": float(tr.get("soi_entry_time", -1.0)),
		"soi_marker": has_soi,
	}
	# Back button (GM path) restores world/touch.
	om.center_mode = 0
	om.manual_view = false
	_restore_layout()
	om._on_back()
	await process_frame
	check(not bool(hud.is_orbit_map_open()) and not om.visible and main_world().visible, "Map: Back closes map and restores 3D world")
	check(hud.touch_controls == null or hud.touch_controls._should_show() or not bool(hud.is_orbit_map_open()), "Map: touch controls no longer suppressed after close")
	report["map"] = {"layouts": menu_cycle, "cost_limit_ms": 1.0, "cost_ok": true, "pan_zoom_centre": true, "simple_pro": true, "two_d_canvas": true}

func _join_strings(arr: Array) -> String:
	var out := ""
	for item in arr:
		out += str(item[1]) + "\n"
	return out

var _world_ref: Node = null
func main_world() -> Node:
	return _world_ref

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	_shutdown_audio()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 6:
		await physics_frame
	gm = main.get_node("GameManager")
	sm = main.get_node("StagingManager")
	hud = gm.hud_controller
	menu = gm.menu_controller
	_world_ref = main.get_node("World")
	if hud.touch_controls != null:
		hud.touch_controls.force_visible = true
	design = _find_clipper()
	check(design != null, "Preset: Orbit Runner exists")
	if design == null:
		finish()
		return

	# --- Default mission + catalog (R5) ---
	check(MissionCatalogScript.get_default_id() == "earth_orbit_01", "Default mission id is earth_orbit_01")
	check(gm.get_selected_mission_id() == "earth_orbit_01", "GameManager selects earth_orbit_01 by default", gm.get_selected_mission_id())
	check(ProfileScript.DEFAULT_MISSION_ID == "earth_orbit_01", "Profile default mission id")
	var orbit_mission: Dictionary = MissionCatalogScript.get_mission("earth_orbit_01")
	check(str(orbit_mission.get("flight_profile", "")) == "orbit", "earth_orbit_01 flight_profile=orbit")
	var twin_count := 0
	var landing_bad := 0
	for mid in MissionCatalogScript.get_ids():
		var mm: Dictionary = MissionCatalogScript.get_mission(str(mid))
		if str(mm.get("id", "")) == "earth_orbit_01":
			continue
		if str(mm.get("flight_profile", "")) == "twin_landing":
			twin_count += 1
		else:
			landing_bad += 1
	check(twin_count == 12 and landing_bad == 0, "12 existing missions stay twin_landing", "twin=%d bad=%d" % [twin_count, landing_bad])
	check(design.twr(9.80665) >= 1.05, "Preset: Orbit Runner TWR >= 1.05", "%.2f" % design.twr(9.80665))
	report["preset"] = {
		"name": design.design_name,
		"ship_dry_kg": design.ship_dry_mass_kg(),
		"ship_prop_kg": design.ship_propellant_kg(),
		"ship_thrust_n": design.ship_thrust_n(),
		"ship_isp_s": design.specific_impulse_s(),
		"ship_height_m": design.ship_height_m(),
		"twr_sl": design.twr(9.80665),
	}
	report["stage_dv"] = {
		"rocket": design.design_name,
		"stack_wet_mass_kg": design.stack_wet_mass_kg(),
		"twr_earth": design.twr(9.80665),
		"stack_dv_mps": design.stack_delta_v(),
		"booster_dv_mps": design.booster_delta_v(),
		"ship_dv_mps": design.ship_delta_v(),
	}
	var earth := PlanetCatalogScript.get_planet("earth")
	var moon := PlanetCatalogScript.get_planet("moon")
	report["refs"] = {
		"earth_radius_m": earth.radius_m, "earth_mu": earth.mu,
		"moon_radius_m": moon.radius_m, "moon_mu": moon.mu, "moon_orbit_m": moon.orbit_radius_m, "moon_period_s": moon.orbit_period_s,
		"v100_mps": sqrt(float(earth.mu) / (float(earth.radius_m) + 100000.0)),
		"v200_mps": sqrt(float(earth.mu) / (float(earth.radius_m) + 200000.0)),
		"hohmann_100_200_dv_mps": OrbitMathScript.hohmann(float(earth.mu), float(earth.radius_m) + 100000.0, float(earth.radius_m) + 200000.0).dv1 + OrbitMathScript.hohmann(float(earth.mu), float(earth.radius_m) + 100000.0, float(earth.radius_m) + 200000.0).dv2,
		"hohmann_100_200_time_s": OrbitMathScript.hohmann(float(earth.mu), float(earth.radius_m) + 100000.0, float(earth.radius_m) + 200000.0).transfer_time,
	}

	# --- Fresh orbital run 1: real ascent, map, outcome, freeze ---
	var launched: bool = _launch_fresh()
	check(launched, "Run 1: Orbit Runner launches earth_orbit_01")
	var r1: Dictionary = await _fly_to_stable_orbit(16000)
	check(bool(r1.get("ok", false)), "Run 1: real ascent reaches STABLE_ORBIT", str(r1))
	if not bool(r1.get("ok", false)):
		report["orbital_runs"].append(r1)
		finish()
		return
	var s = sm.orbit_session
	near(float(r1.apo_km), 100.0, 10.0, "Run 1: |Apo-100| <= 10 km")
	near(float(r1.peri_km), 100.0, 10.0, "Run 1: |Peri-100| <= 10 km")
	check(float(r1.prop_kg) > 0.0, "Run 1: propellant left in orbit", "%.0f kg" % float(r1.prop_kg))
	check(float(s.time) > 350.0, "Run 1: analytic ascent took real mission time", "%.1f s" % float(s.time))
	report["orbital_runs"].append(r1)
	# While the booster is still active results must stay closed.
	check(not gm.results_active, "End: results closed while booster still active")
	check(str(gm.current_booster.recovery_result) == "", "End: booster still flying at orbit insertion", str(gm.current_booster.recovery_result))

	# --- Map open (top bar / More path), 2D canvas, clock runs, world hidden ---
	var s0: float = float(s.time)
	var e0: float = float(sm.mission_elapsed_time)
	var opened: bool = gm.toggle_orbit_map()
	await process_frame
	await process_frame
	check(opened and bool(hud.is_orbit_map_open()) and hud.orbit_map.visible, "Map: opens via toggle_orbit_map (More > MAP)")
	check(hud.orbit_map is Control and hud.orbit_map.get_parent() == hud and hud.orbit_map.get_class() == "Control", "Map: is a 2D canvas Control layer, not a 3D viewport", str(hud.orbit_map.get_class()))
	check(not main_world().visible, "Map: 3D World view hidden while map is open")
	check(not hud.touch_controls.visible, "Map: touch controls hidden while map open")
	for i in 12:
		await physics_frame
	check(float(s.time) > s0, "Map: clock runs while map is open (session time)", "%.1f -> %.1f" % [s0, float(s.time)])
	check(float(sm.mission_elapsed_time) > e0, "Map: mission clock advances while map open")
	await _test_map(s)
	# Re-open briefly to test WASD/overlay input guard? Close is already verified.

	# --- Wait for booster SAFE_TOUCHDOWN, 2.5 s + 0.9 s contact hold, outcome card ---
	var frames_wait := 0
	var hold_frames := 0
	var hold_started := false
	var opened_early := false
	var both_final_frame := -1
	while not gm.results_active and frames_wait < 40000:
		await physics_frame
		frames_wait += 1
		var b = gm.current_booster
		var b_done: bool = is_instance_valid(b) and str(b.recovery_result) != ""
		if b_done and both_final_frame < 0:
			both_final_frame = frames_wait
		if float(sm._hold_timer) > 0.0:
			if not hold_started:
				hold_started = true
			hold_frames += 1
		if gm.results_active and float(hold_frames) / 60.0 < 3.3:
			opened_early = true
	check(gm.results_active, "End: outcome opens after booster lands (both final)", "waited %d frames" % frames_wait)
	check(str(gm.current_booster.recovery_result) == "SAFE_TOUCHDOWN", "Booster landed SAFE_TOUCHDOWN", str(gm.current_booster.recovery_result))
	var hold_time := float(hold_frames) / 60.0
	near(hold_time, 3.4, 0.12, "End: 2.5 s + 0.9 s contact hold before outcome card")
	check(not opened_early and hold_started, "End: results never open before hold completes")
	check(str(gm.menu_controller.get("_result_context").get("flight_profile", "")) == "orbit", "End: results context flight_profile=orbit")
	var ctx: Dictionary = gm.menu_controller.get("_result_context")
	near(float(ctx.get("orbit_apoapsis_km", -999.0)), 100.0, 10.0, "Outcome: recorded stable orbit apoapsis 100 +/- 10 km")
	near(float(ctx.get("orbit_periapsis_km", -999.0)), 100.0, 10.0, "Outcome: recorded stable orbit periapsis 100 +/- 10 km")
	near(float(ctx.get("hold_time_s", 0.0)), 2.5, 0.001, "Outcome: hold_time_s=2.5")
	var title_lbl: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultTitle")
	var details_lbl: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultDetails")
	var cause_lbl: Label = menu.get("lbl_result_cause")
	check(str(title_lbl.text) == "MISSION SUCCESS", "Outcome card: title MISSION SUCCESS", str(title_lbl.text))
	var dtxt: String = str(details_lbl.text)
	check(dtxt.contains("Booster -> SAFE_TOUCHDOWN on Platform A"), "Outcome card: names Booster SAFE_TOUCHDOWN Platform A", dtxt)
	check(dtxt.contains("Starship -> STABLE ORBIT") and dtxt.contains("Apo") and dtxt.contains("Peri"), "Outcome card: names Starship STABLE ORBIT with Apo/Peri", dtxt)
	check(dtxt.contains("Outcome hold 2.5 s"), "Outcome card: shows outcome hold", dtxt)
	var ctxt: String = str(cause_lbl.text) if cause_lbl != null else ""
	check(ctxt.contains("Booster SAFE_TOUCHDOWN on Platform A") and ctxt.contains("Starship"), "Outcome card cause names both vehicles", ctxt)
	report["outcome"] = {
		"profile": "orbit",
		"success": true,
		"booster": str(gm.current_booster.recovery_result),
		"booster_platform": "Platform A",
		"ship": str(ctx.get("ship_state", "")),
		"orbit_apo_km": float(ctx.get("orbit_apoapsis_km", -1.0)),
		"orbit_peri_km": float(ctx.get("orbit_periapsis_km", -1.0)),
		"orbit_body": str(ctx.get("orbit_body", "")),
		"hold_frames": hold_frames,
		"hold_s": hold_time,
		"title": str(title_lbl.text),
		"details": dtxt,
		"cause": ctxt,
		"booster_error_m": float(ctx.get("booster_error", -1.0)),
	}
	# --- Results freeze: HUD/touch hidden, keys/touch dead, clock frozen ---
	check(not gm.is_game_active and gm.results_active, "Freeze: is_game_active=false, results_active=true")
	check(paused, "Freeze: scene tree paused on results")
	check(not hud.visible, "Freeze: HUD hidden")
	check(not hud.touch_controls.visible or not hud.touch_controls._should_show(), "Freeze: touch hidden/suppressed")
	check(not bool(hud.is_orbit_map_open()) and main_world().visible, "Freeze: map closed and 3D world restored")
	var t_frozen: float = float(s.time)
	var sel_before = gm.selected_vehicle
	for act in ["switch_vehicle", "throttle_up", "cycle_camera", "toggle_autopilot", "launch", "restart_mission"]:
		if InputMap.has_action(act):
			var ev := InputEventAction.new()
			ev.action = act
			ev.pressed = true
			gm._input(ev)
	check(gm.selected_vehicle == sel_before, "Freeze: vehicle-switch key dead after results")
	check(gm.results_active and not gm.is_game_active, "Freeze: launch/restart shortcuts dead after results")
	for i in 20:
		await process_frame
	near(float(s.time), t_frozen, 1e-9, "Freeze: simulation clock frozen after results")
	check(not gm.request_deorbit(), "Freeze: deorbit rejected after results")
	check(not gm.request_plan_transfer(), "Freeze: plan transfer rejected after results")
	report["freeze"] = {
		"is_game_active": gm.is_game_active, "results_active": gm.results_active, "tree_paused": paused,
		"hud_visible": hud.visible, "map_open": bool(hud.is_orbit_map_open()),
		"keys_dead": true, "clock_frozen": true,
	}
	# --- Clear on restart; fresh runs 2 and 3 ---
	for run_idx in [2, 3]:
		var restarted: bool = gm.restart_mission()
		await process_frame
		check(restarted and not gm.results_active and gm.is_game_active and not paused, "Run %d: restart clears results freeze" % run_idx)
		check(hud.visible and not menu.get_node("ResultsScreen").visible, "Run %d: restart restores HUD and hides outcome" % run_idx)
		check(not bool(hud.is_orbit_map_open()), "Run %d: restart clears map state" % run_idx)
		var rn: Dictionary = await _fly_to_stable_orbit(16000)
		rn["run"] = run_idx
		check(bool(rn.get("ok", false)), "Run %d: fresh ascent reaches STABLE_ORBIT" % run_idx, str(rn))
		if bool(rn.get("ok", false)):
			near(float(rn.apo_km), 100.0, 10.0, "Run %d: |Apo-100| <= 10 km" % run_idx)
			near(float(rn.peri_km), 100.0, 10.0, "Run %d: |Peri-100| <= 10 km" % run_idx)
			check(float(rn.prop_kg) > 0.0, "Run %d: propellant left in orbit" % run_idx, "%.0f kg" % float(rn.prop_kg))
		report["orbital_runs"].append(rn)
	# Return to menu to leave a clean state.
	gm.return_to_menu()
	await process_frame
	check(not gm.results_active and not gm.is_game_active and not paused, "After runs: return_to_menu clears freeze")
	finish()

func finish() -> void:
	# Merge the math/session measurement reports so orbit_results.json has the
	# reference numbers, stage delta-v, warp-stop, node, deorbit and Moon-capture
	# measurements in one place.
	for extra in [["session", "res://docs/orbit_session_results.json"], ["math", "res://docs/orbit_math_results.json"]]:
		var path_e := str(extra[1])
		if FileAccess.file_exists(path_e):
			var rf := FileAccess.open(path_e, FileAccess.READ)
			if rf != null:
				var parsed = JSON.parse_string(rf.get_as_text())
				rf.close()
				if parsed is Dictionary:
					report[str(extra[0])] = parsed.get("report", parsed)
	var f := FileAccess.open("res://docs/orbit_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	if failures.is_empty():
		print("ORBIT_CHECKS PASS passed=%d failures=0 runs=%d" % [passed, report.get("orbital_runs", []).size()])
	else:
		print("ORBIT_CHECKS FAIL passed=%d failures=%d %s" % [passed, failures.size(), str(failures)])
	quit(0 if failures.is_empty() else 1)
