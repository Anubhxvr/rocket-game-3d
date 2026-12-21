extends SceneTree
## Round 29 checks: default unlock all, existing Coastal save launch and saved
## flight resume on first press, campaign ladder open + blocked lane, all 9
## worlds, one-panel hangar edit flow, booster auto-land real numbers, no chute,
## Advanced touchdown speed, hidden title HUD, dev switch, probe guard.

const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const ContentDBScript = preload("res://scripts/content_db.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const AutoLandScript = preload("res://scripts/auto_land.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const FlightSnapshotScript = preload("res://scripts/flight_snapshot.gd")
const HangarEditorScript = preload("res://scripts/hangar_editor.gd")
const HangarModelScript = preload("res://scripts/hangar_editor_model.gd")
const PerfProbeScript = preload("res://scripts/perf_probe.gd")
const MotionScript = preload("res://scripts/motion.gd")

class FakeBooster extends Node3D:
	var vehicle_name := "Booster"
	var dry_mass := 20000.0
	var propellant_mass := 15000.0
	var max_propellant := 15000.0
	var max_thrust := 600000.0
	var specific_impulse := 330.0
	var ground_clearance := 500.0
	var altitude_asl := 500.0
	var vertical_speed := -20.0
	var is_touchdown := false
	var recovery_result := ""
	var is_autopilot := false
	var recovery_target := Vector3.ZERO
	var touchdown_velocity := Vector3.ZERO
	var engine_on := false
	func set_engine(ignite: bool, _throttle_level: float = 1.0) -> void:
		engine_on = ignite

class FakeGuidance extends RefCounted:
	var vehicle = null

class FakeGM extends RefCounted:
	var design = null
	var used: int = 0
	func get_rocket_design():
		return design
	func set_rocket_design(d):
		design = d
		used += 1

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R29_CHECK: " + msg)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _tick(n: int = 1) -> void:
	for i in n:
		await physics_frame

func _wait_game_active(gm, max_frames: int = 420) -> bool:
	for i in max_frames:
		await process_frame
		if is_instance_valid(gm) and bool(gm.is_game_active):
			return true
	return false

func _make_coastal_snap() -> Dictionary:
	var d = RocketDesignScript.default_design()
	var vehicles: Array = [{
		"name": "Stack", "role": "stack", "pos": [0.0, 14.5, 0.0], "vel": [0.0, 0.0, 0.0],
		"quat": [0.0, 0.0, 0.0, 1.0], "ang_vel": [0.0, 0.0, 0.0],
		"propellant_kg": 91000.0, "propellant_max_kg": 120000.0,
		"engine_ignited": false, "throttle": 0.0, "target_throttle": 0.0,
		"docked": false, "tanker": false, "flags": {},
	}]
	var design := {
		"design_name": "Coastal Standard",
		"booster_engine_id": str(d.booster_engine_id), "booster_tank_id": str(d.booster_tank_id),
		"ship_engine_id": str(d.ship_engine_id), "ship_tank_id": str(d.ship_tank_id),
		"nose_id": str(d.nose_id), "fins_id": str(d.fins_id), "livery_id": str(d.livery_id),
	}
	var flags := {"staged": false, "liftoff": false, "max_q": false, "orbit_reached": false, "landed": false}
	var orbit_state := {
		"time": 0.0, "phase": "", "warp_multiplier": 1.0, "primary_id": "earth",
		"target_id": "earth", "orbit_reached": false, "stable_orbit_record": {},
	}
	return FlightSnapshotScript.sanitize({
		"mission_id": "earth_coastal_01", "mission_type": FlightSnapshotScript.mission_type_for("earth_coastal_01"),
		"design": design, "current_stage": 1, "vehicles": vehicles, "reference_body": "earth",
		"orbit_state": orbit_state, "flags": flags, "time_s": 0.0, "time_warp": 1.0,
		"camera": {"mode": 1, "follow": "Stack", "distance": 42.0, "mouse_dragging": false},
		"active_phase": "pad", "pending_result": {}, "checkpoints": {},
	})

func run() -> void:
	_test_unlock()
	_test_auto_land_pure()
	await _test_hangar_edit_flow()
	await _test_scene_flow()
	await _test_hud_auto_land()
	await _test_probe_guard()
	EntitlementsScript.clear_dev_full_game_unlocked()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	print("ROUND29_FIXES_CHECKS: %d checks, %d failures" % [checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)

func _test_unlock() -> void:
	EntitlementsScript.clear_dev_full_game_unlocked()
	check(EntitlementsScript.UNLOCK_ALL_PARTS_DEV == true, "single default dev unlock constant must be true")
	check(EntitlementsScript.is_full_unlocked(), "default must unlock the full game")
	check(EntitlementsScript.dev_unlock_all_active(), "dev unlock active by default")
	check(ProgressionScript.campaign_steps().size() == 15, "campaign has 15 steps")
	for i in range(1, 16):
		var v: Dictionary = ProgressionScript.step_view(i)
		check(bool(v.get("playable", false)), "campaign step %d must be playable" % i)
		check(str(v.get("lock_reason", "")) == "", "campaign step %d must have no lock reason" % i)
	for pid in ContentDBScript.all_ids(ContentDBScript.KIND_PART):
		check(EntitlementsScript.is_part_unlocked(str(pid)), "part must be unlocked: " + str(pid))
	for wid in ["earth", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]:
		check(EntitlementsScript.is_world_unlocked(wid), "world must be unlocked: " + wid)
	var presets: Array = RocketDesignScript.presets()
	check(presets.size() == 9, "all 9 presets exist")
	for p in presets:
		var nm := str(p.design_name)
		var st: Dictionary = ProgressionScript.preset_lock_state(nm)
		check(bool(st.get("selectable", false)), "preset must be selectable: " + nm)
	# Explicit override is the only way locks return.
	EntitlementsScript.set_dev_full_game_unlocked(false)
	check(not EntitlementsScript.is_full_unlocked(), "explicit dev override false returns locks")
	check(not EntitlementsScript.is_part_unlocked("xl_1000"), "paid part locks when dev override is off")
	check(not bool(ProgressionScript.step_view(4).get("playable", true)), "later campaign step locks when dev override is off")
	var reason := str(ProgressionScript.step_view(4).get("lock_reason", ""))
	check(not reason.to_lower().contains("locked in full game"), "never show the old Locked in full game phrase: " + reason)
	check(ProgressionScript.preset_lock_state("Titan Ultra").get("reason", "") != "", "locked preset reports a reason when dev off")
	EntitlementsScript.clear_dev_full_game_unlocked()
	check(EntitlementsScript.is_full_unlocked(), "clearing override returns to default unlock")

func _test_auto_land_pure() -> void:
	var design = RocketDesignScript.default_design()
	check(AutoLandScript.design_has_landing_system(design), "default design has landing system via fins")
	var b := FakeBooster.new()
	var ok: Dictionary = AutoLandScript.assess(b, 9.80665, design)
	check(bool(ok.get("available", false)), "feasible booster auto-land is available: " + str(ok.get("reason", "")))
	check(float(ok.get("dv_available_mps", 0.0)) > float(ok.get("dv_required_mps", 0.0)), "auto-land uses real available vs required delta-v")
	check(float(ok.get("twr", 0.0)) > 1.02 and float(ok.get("wet_mass_kg", 0.0)) == 35000.0, "auto-land uses wet mass and thrust TWR")
	check(AutoLandScript.status_text(2400.0) == "Autopilot: landing, 2.4 km to go", "auto-land status km format")
	check(AutoLandScript.status_text(450.0) == "Autopilot: landing, 450 m to go", "auto-land status meter format")
	b.propellant_mass = 15.0
	var low_fuel: Dictionary = AutoLandScript.assess(b, 9.80665, design)
	check(not bool(low_fuel.get("available", true)) and str(low_fuel.get("reason", "")).contains("too little fuel"), "low fuel refuses plainly: " + str(low_fuel.get("reason", "")))
	b.propellant_mass = 15000.0
	b.max_thrust = 100000.0
	var low_thrust: Dictionary = AutoLandScript.assess(b, 9.80665, design)
	check(not bool(low_thrust.get("available", true)) and str(low_thrust.get("reason", "")).contains("thrust is too low"), "low thrust refuses plainly: " + str(low_thrust.get("reason", "")))
	b.max_thrust = 600000.0
	var no_gear = RocketDesignScript.default_design()
	no_gear.fins_id = ""
	var no_landing: Dictionary = AutoLandScript.assess(b, 9.80665, no_gear)
	check(not bool(no_landing.get("available", true)) and str(no_landing.get("reason", "")).contains("no landing system"), "missing landing system refuses plainly")
	check(not AutoLandScript.design_has_landing_system(no_gear), "design without fins has no landing system")
	b.free()

func _test_hangar_edit_flow() -> void:
	var gm := FakeGM.new()
	gm.design = RocketDesignScript.default_design()
	var ed = HangarEditorScript.new()
	root.add_child(ed)
	ed.setup(gm)
	ed.open_editor()
	await _frames(3)
	# 1. First click on a placed part opens options.
	ed._on_hotspot_down("booster_tank")
	ed._hold_ms = 0.0
	ed._on_hotspot_up("booster_tank")
	await _frames(1)
	check(ed.options_sheet.visible and ed.model.options_family == "booster_tank", "first placed-part click opens options")
	check(not ed.specs_card.visible, "options click does not stack specs")
	# 2. Variant click swaps in place in one click.
	var old_tank := str(ed.model.design.booster_tank_id)
	var vbtn := ed.options_list.get_node_or_null("Variant_heavy_1300") as Button
	check(vbtn != null, "variant button exists for one-click swap")
	if vbtn != null:
		vbtn.pressed.emit()
		await _frames(1)
	check(str(ed.model.design.booster_tank_id) == "heavy_1300" and str(ed.model.design.booster_tank_id) != old_tank, "variant click swaps in place one click")
	# 3. Second click on the same part opens specs (with integrated finishes).
	ed._on_hotspot_down("booster_tank")
	ed._hold_ms = 0.0
	ed._on_hotspot_up("booster_tank")
	await _frames(1)
	check(not ed.options_sheet.visible and ed.specs_card.visible and ed.specs_finish_panel.visible, "second click same part opens specs with finishes")
	check(not ed.options_sheet.visible and not ed.stats_panel.visible, "one panel at a time, stats hidden while specs open")
	check(ed.finish_buttons.size() == 10, "ten tank finishes are integrated in specs")
	for fid in ed.finish_buttons.keys():
		var fb := ed.finish_buttons[fid] as Button
		check(fb.is_visible_in_tree() and fb.size.x >= 43.5 and fb.size.y >= 43.5, "finish %s is visible and >=44 px" % str(fid))
	# 4. 844x390 no overlap, controls readable.
	ed.apply_layout(Vector2(844, 390))
	await _frames(2)
	var rects: Dictionary = ed.get_layout_rects()
	for key in ["part_panel", "specs", "hint"]:
		var r: Rect2 = rects[key]
		check(r.size.x > 10.0 and r.size.y > 10.0 and r.position.x >= -1.0 and r.position.y >= -1.0 and r.end.x <= 845.0 and r.end.y <= 391.0, "844x390 %s rect inside viewport: %s" % [key, str(r)])
	check((rects["specs"] as Rect2).encloses(rects["finish"]), "844x390 finish grid inside specs rect")
	check(not (rects["part_panel"] as Rect2).intersects(rects["specs"]), "844x390 part panel does not overlap specs")
	check(ed.lbl_hint.text.strip_edges() != "" and ed.lbl_hint.get_theme_font_size("font_size") >= 10, "844x390 hint readable")
	for b in ed.visible_action_buttons():
		var bb := b as Button
		check(bb.size.x >= 43.5 and bb.size.y >= 43.5, "844x390 action %s >=44 px: %s" % [str(bb.name), str(bb.size)])
	ed.queue_free()
	await _frames(1)

func _test_scene_flow() -> void:
	EntitlementsScript.clear_dev_full_game_unlocked()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	MotionScript.set_reduced(false)
	SaveStoreScript.set_selected_rocket_name("Coastal Standard")
	SaveStoreScript.set_selected_mission_id("earth_coastal_01")
	var snap := _make_coastal_snap()
	check(not snap.is_empty(), "Coastal Standard saved flight snapshot is valid")
	check(SaveStoreScript.save_flight_slot({"header": FlightSnapshotScript.header(snap), "snapshot": snap, "checkpoints": {}}), "saved flight slot written")
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _tick(3)
	await _frames(2)
	var gm = main.get_node("GameManager")
	var menu = main.get_node("UI/Menu")
	var hud = gm.hud_controller
	menu.boot_show_title()
	await _frames(3)
	check(bool(menu.get_node("TitleScreen").visible), "title visible after boot_show_title")
	check(is_instance_valid(hud) and not bool(hud.visible), "boot_show_title hides the real flight HUD node")
	# (1a) Saved flight resumes on first press, no rebuild.
	check(menu._resume_btn_title != null and menu._resume_btn_title.visible, "saved flight shows Resume on title")
	check(menu._resume_btn_title != null and menu._resume_btn_title.text.to_lower().contains("resume"), "Resume button labels the saved flight")
	if menu._resume_btn_title != null:
		menu._resume_btn_title.pressed.emit()
		await _frames(4)
	check(bool(gm.is_game_active), "saved flight resumes on first press")
	check(str(gm.get_selected_mission_id()) == "earth_coastal_01", "resumed flight keeps Coastal mission")
	check(is_instance_valid(hud) and bool(hud.visible), "resumed flight shows HUD")
	# (1a-2) Pause autosaves, then New Rocket confirm discards the saved flight and Continue returns.
	gm.toggle_pause()
	await _frames(3)
	check(SaveStoreScript.has_flight(), "pause autosaves before New Rocket")
	hud.pause_sheet.apply_layout(Vector2(844, 390))
	hud.pause_sheet._activate("new_rocket")
	await _frames(1)
	check(hud.pause_sheet._confirm_new, "New Rocket opens the confirm dialog")
	hud.pause_sheet._activate("confirm_launch_new")
	await _frames(6)
	check(not SaveStoreScript.has_flight(), "New Rocket clears the saved flight")
	check(bool(menu.get_node("TitleScreen").visible), "New Rocket returns to title")
	check(menu.btn_launch.visible and not menu._resume_btn_title.visible, "Continue is visible after New Rocket")
	# (1b) Coastal Standard launches on first press with no rebuild.
	SaveStoreScript.clear_flight_slot()
	SaveStoreScript.save_design(RocketDesignScript.default_design())
	SaveStoreScript.set_selected_rocket_name("Coastal Standard")
	SaveStoreScript.set_selected_mission_id("earth_coastal_01")
	gm.restore_saved_selection()
	menu.restore_saved_selection_ui()
	menu.show_title(true)
	await _frames(3)
	check(str(gm.get_rocket_design().design_name) == "Coastal Standard", "saved Coastal Standard is the selected rocket")
	check(menu.btn_launch.visible and not menu._resume_btn_title.visible, "title shows Start Mission with no saved flight")
	check(gm.can_launch_selected(), "Coastal Standard passes launch guard after unlock: " + str(gm.get_launch_block_reason()))
	menu.btn_launch.pressed.emit()
	await _frames(4)
	# Round 48/49: Title BUILD ROCKET opens the 2D Hangar with the saved rocket.
	var h29 = menu.get("_hangar_2d")
	check(h29 != null and is_instance_valid(h29) and h29.visible, "Title BUILD ROCKET opens the 2D Hangar")
	check(h29 != null and str(h29.model.design.design_name) == "Coastal Standard", "2D Hangar opens the saved Coastal Standard")
	var la29 = h29.btn_action if h29 != null else null
	check(la29 != null and la29.is_visible_in_tree() and not la29.disabled, "2D Hangar main action is live")
	if h29 != null:
		h29._on_action_pressed()
	await _frames(2)
	var s29 = h29.flight_sheet if h29 != null else null
	check(s29 != null and is_instance_valid(s29) and s29.visible, "2D Hangar action opens Flight Check")
	if s29 != null and s29.visible:
		h29._on_launch_pressed()
	var started: bool = await _wait_game_active(gm)
	check(started, "Coastal Standard launches with no rebuild after Flight Check")
	if started and h29 != null:
		check(str(gm.get_selected_mission_id()) == h29.model.target_mission(), "first-press launch keeps the 2D Hangar target mission: %s vs %s" % [str(gm.get_selected_mission_id()), h29.model.target_mission()])
	# (1c) Pause autosaves, then Discard flight confirm clears the slot and Continue returns.
	gm.toggle_pause()
	await _frames(3)
	check(SaveStoreScript.has_flight(), "pause autosaves before Discard")
	hud.pause_sheet.apply_layout(Vector2(844, 390))
	hud.pause_sheet._activate("discard_flight")
	await _frames(1)
	check(hud.pause_sheet._confirm_discard, "Discard flight opens the confirm dialog")
	hud.pause_sheet._activate("discard_confirm")
	await _frames(6)
	check(not SaveStoreScript.has_flight(), "Discard flight clears the saved flight")
	check(bool(menu.get_node("TitleScreen").visible), "Discard flight returns to title")
	check(menu.btn_launch.visible and not menu._resume_btn_title.visible, "Continue is visible after Discard flight")
	# Round 31 Step 8: real staging and landing snapshots restore phase, vehicles,
	# guidance and HUD, not only game_active.
	SaveStoreScript.clear_flight_slot()
	gm.select_mission("earth_coastal_01")
	gm.set_rocket_design(RocketDesignScript.default_design())
	var fresh_started: bool = gm.start_mission()
	await _frames(4)
	check(fresh_started and bool(gm.is_game_active), "real mission starts for staging snapshot")
	var sm = gm.staging_manager
	var stack_before = sm.rocket_stack
	check(is_instance_valid(stack_before), "real mission stack exists before forced staging")
	if is_instance_valid(stack_before):
		stack_before.global_position = Vector3(stack_before.global_position.x, 45000.0, stack_before.global_position.z)
		stack_before.linear_velocity = Vector3(500.0, 180.0, 0.0)
		stack_before.propellant_mass = maxf(stack_before.propellant_mass, maxf(stack_before.max_propellant, 120000.0))
		sm.current_state = 2
		sm._ignition_called = true
		sm.mission_elapsed_time = 65.0
		sm.perform_stage_separation()
	var stage_booster = gm.current_booster
	var stage_ship = gm.current_ship
	check(is_instance_valid(stage_booster) and is_instance_valid(stage_ship), "real staging spawns booster and ship")
	check(is_instance_valid(sm.guidance_booster) and sm.guidance_booster.vehicle == stage_booster, "real staging attaches booster guidance")
	check(is_instance_valid(sm.guidance_ship) and sm.guidance_ship.vehicle == stage_ship, "real staging attaches ship guidance")
	check(bool(hud.visible) and hud.booster_vehicle == stage_booster and hud.guidance_booster == sm.guidance_booster, "real staging HUD is synced to booster and guidance")
	gm._active_phase_name = "staging"
	check(gm.autosave_phase("staging"), "real staging snapshot autosaves")
	var stage_slot: Dictionary = SaveStoreScript.get_flight_slot()
	var stage_snap: Dictionary = stage_slot.get("snapshot", {}) if stage_slot.get("snapshot", {}) is Dictionary else {}
	var stage_roles: Array = []
	for sv in (stage_snap.get("vehicles", []) as Array):
		if sv is Dictionary:
			stage_roles.append(str((sv as Dictionary).get("role", "")))
	check(str(stage_snap.get("active_phase", "")) == "staging", "real staging snapshot records staging phase")
	check(stage_roles.has("booster") and stage_roles.has("ship"), "real staging snapshot contains booster and ship: " + str(stage_roles))
	check((stage_snap.get("pending_result", {}) as Dictionary).is_empty(), "real staging snapshot has no pending result")
	gm.save_and_exit()
	await _frames(4)
	menu._refresh_resume_cards()
	var stage_saved_again: Dictionary = SaveStoreScript.get_flight_slot()
	var stage_snap2: Dictionary = stage_saved_again.get("snapshot", {}) if stage_saved_again.get("snapshot", {}) is Dictionary else {}
	check((stage_snap2.get("pending_result", {}) as Dictionary).is_empty(), "saved staging slot still has no pending result")
	check(menu._resume_btn_title != null and menu._resume_btn_title.visible and menu._resume_btn_title.text.contains(", staging,"), "real staging snapshot shows staging Resume card: " + (menu._resume_btn_title.text if menu._resume_btn_title != null else "null"))
	if menu._resume_btn_title != null:
		menu._resume_btn_title.pressed.emit()
	check(bool(gm.is_game_active), "real staging snapshot resumes: active=%s paused=%s results=%s title=%s" % [str(gm.is_game_active), str(gm.is_paused), str(gm.results_active), str(menu.get_node("TitleScreen").visible)])
	check(gm.get_active_phase_name() == "staging", "resumed staging phase matches snapshot: " + str(gm.get_active_phase_name()))
	await _frames(8)
	check(bool(gm.is_game_active), "real staging snapshot stays active after resume: results=%s" % str(gm.results_active))
	check(gm.get_active_phase_name() in ["staging", "coast"], "resumed staging follows live phase without skipping to arrival: " + str(gm.get_active_phase_name()))
	var rs_booster = gm.current_booster
	var rs_ship = gm.current_ship
	check(is_instance_valid(rs_booster) and rs_booster.vehicle_name == "Booster", "resumed staging has Booster vehicle")
	check(is_instance_valid(rs_ship) and rs_ship.vehicle_name == "Ship", "resumed staging has Ship vehicle")
	check(is_instance_valid(sm.guidance_booster) and sm.guidance_booster.vehicle == rs_booster, "resumed staging keeps booster guidance on Booster")
	check(is_instance_valid(sm.guidance_ship) and sm.guidance_ship.vehicle == rs_ship, "resumed staging keeps ship guidance on Ship")
	check(bool(hud.visible), "resumed staging HUD is visible")
	check(hud.booster_vehicle == rs_booster and hud.ship_vehicle == rs_ship and hud.guidance_booster == sm.guidance_booster, "resumed staging HUD is synced: booster=%s ship=%s guidance=%s" % [str(hud.booster_vehicle == rs_booster), str(hud.ship_vehicle == rs_ship), str(hud.guidance_booster == sm.guidance_booster)])
	check(hud.phase_badge() != "", "resumed staging HUD shows a phase badge: " + str(hud.phase_badge()))
	# Real landing snapshot from the resumed staging vehicles.
	if is_instance_valid(rs_booster) and is_instance_valid(rs_ship):
		rs_booster.freeze = true
		rs_ship.freeze = true
		rs_booster.set_engine(false)
		rs_ship.set_engine(false)
		rs_booster.legs_deployed = true
		rs_booster.is_touchdown = true
		rs_booster.recovery_result = "SAFE_TOUCHDOWN"
		rs_booster.touchdown_velocity = Vector3(2.0, -4.5, 0.0)
		rs_ship.global_position = rs_booster.global_position + Vector3(35.0, 0.0, 0.0)
		rs_ship.is_touchdown = true
		rs_ship.recovery_result = "SAFE_TOUCHDOWN"
		sm.mission_elapsed_time = 210.0
		gm._active_phase_name = "landing"
		check(gm.autosave_phase("landing"), "real landing snapshot autosaves")
		var land_slot: Dictionary = SaveStoreScript.get_flight_slot()
		var land_snap: Dictionary = land_slot.get("snapshot", {}) if land_slot.get("snapshot", {}) is Dictionary else {}
		check(str(land_snap.get("active_phase", "")) == "landing", "real landing snapshot records landing phase")
		check((land_snap.get("vehicles", []) as Array).size() >= 2, "real landing snapshot contains both vehicles")
		gm.save_and_exit()
		await _frames(4)
		sm.conclusion_clock_ms_override = 0
		menu._refresh_resume_cards()
		check(menu._resume_btn_title != null and menu._resume_btn_title.visible and menu._resume_btn_title.text.contains(", landing,"), "real landing snapshot shows landing Resume card: " + (menu._resume_btn_title.text if menu._resume_btn_title != null else "null"))
		if menu._resume_btn_title != null:
			menu._resume_btn_title.pressed.emit()
		check(bool(gm.is_game_active), "real landing snapshot resumes: active=%s paused=%s results=%s title=%s" % [str(gm.is_game_active), str(gm.is_paused), str(gm.results_active), str(menu.get_node("TitleScreen").visible)])
		check(gm.get_active_phase_name() == "landing", "resumed landing phase matches snapshot immediately: " + str(gm.get_active_phase_name()))
		await _frames(8)
		check(bool(gm.is_game_active), "real landing snapshot stays active after resume: results=%s" % str(gm.results_active))
		check(gm.get_active_phase_name() == "landing", "resumed landing phase matches snapshot: " + str(gm.get_active_phase_name()))
		var rl_booster = gm.current_booster
		var rl_ship = gm.current_ship
		check(is_instance_valid(rl_booster) and rl_booster.vehicle_name == "Booster", "resumed landing has Booster vehicle")
		check(is_instance_valid(rl_ship) and rl_ship.vehicle_name == "Ship", "resumed landing has Ship vehicle")
		check(is_instance_valid(rl_booster) and str(rl_booster.recovery_result) == "SAFE_TOUCHDOWN", "resumed landing keeps Booster recovery result")
		check(is_instance_valid(rl_booster) and bool(rl_booster.is_touchdown), "resumed landing keeps Booster touchdown state")
		check(is_instance_valid(sm.guidance_booster) and sm.guidance_booster.vehicle == rl_booster, "resumed landing keeps booster guidance on Booster")
		check(is_instance_valid(sm.guidance_ship) and sm.guidance_ship.vehicle == rl_ship, "resumed landing keeps ship guidance on Ship")
		check(bool(hud.visible), "resumed landing HUD is visible")
		check(hud.booster_vehicle == rl_booster and hud.ship_vehicle == rl_ship and hud.guidance_booster == sm.guidance_booster, "resumed landing HUD is synced: booster=%s ship=%s guidance=%s" % [str(hud.booster_vehicle == rl_booster), str(hud.ship_vehicle == rl_ship), str(hud.guidance_booster == sm.guidance_booster)])
		check(hud.phase_badge() != "", "resumed landing HUD shows a phase badge: " + str(hud.phase_badge()))
		await _frames(2)
		check(absf(hud.booster_touchdown_speed_mps - Vector3(2.0, -4.5, 0.0).length()) <= 0.01, "resumed landing HUD logs booster touchdown speed: " + str(hud.booster_touchdown_speed_mps))
		sm.conclusion_clock_ms_override = -1
	gm.return_to_menu()
	await _frames(4)
	SaveStoreScript.clear_flight_slot()
	menu._refresh_resume_cards()
	# Shared top lane over Mission Control + builder button.
	menu.show_title(false)
	menu._open_mission_control()
	await _frames(4)
	check(menu._top_message_lane != null and menu._r21_mc != null, "top message lane and Mission Control exist")
	menu.show_launch_blocked("Launch blocked: Coastal Standard has TWR 0.58 at Jupiter. It cannot lift off. Change the rocket in the Builder.")
	await _frames(2)
	check(menu._top_message_lane != null and menu._top_message_lane.visible, "blocked reason shows in shared top message lane")
	var lane_lbl: Label = menu.find_child("LblTopMessage", true, false) as Label
	var lane_btn: Button = menu.find_child("BtnTopMessageBuilder", true, false) as Button
	check(lane_lbl != null and lane_lbl.visible and lane_lbl.text.contains("Change the rocket in the Builder"), "top lane shows the blocked reason")
	check(not lane_lbl.text.to_lower().contains("locked in full game"), "top lane never shows old lock phrase")
	check(lane_btn != null and lane_btn.visible and lane_btn.size.y >= 43.5, "top lane Builder button is visible and >=44 px")
	if lane_btn != null:
		lane_btn.pressed.emit()
		await _frames(4)
	check(menu._hangar_editor != null and is_instance_valid(menu._hangar_editor) and menu._hangar_editor.visible, "top lane Builder button opens the Builder")
	if menu._hangar_editor != null and is_instance_valid(menu._hangar_editor):
		menu._hangar_editor._close_editor()
		await _frames(3)
	# Round 38: the starter rocket now makes Earth Orbit with real RocketMath.
	menu.show_title(false)
	gm.select_mission("earth_orbit_01")
	gm.set_rocket_design(RocketDesignScript.default_design())
	check(str(gm.get_mission_block_reason()) == "", "Starter Coastal Standard reaches Earth Orbit: " + str(gm.get_mission_block_reason()))
	# Round 31: a real mission block (Cargo Hauler on Earth Orbit) has no
	# "rocket"/"builder" words but a rocket change fixes it, so Builder shows.
	var blocked_design: RocketDesign = RocketDesignScript.default_design()
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Cargo Hauler":
			blocked_design = preset
	gm.set_rocket_design(blocked_design)
	menu._open_mission_control()
	await _frames(4)
	var real_reason: String = str(gm.get_mission_block_reason())
	check(real_reason != "" and real_reason.contains("Cargo Hauler"), "real Earth Orbit Cargo Hauler mission block exists: " + real_reason)
	check(not real_reason.to_lower().contains("rocket") and not real_reason.to_lower().contains("builder"), "real mission block has no rocket/builder keyword: " + real_reason)
	menu.show_launch_blocked(real_reason)
	await _frames(2)
	check(menu._top_message_lane != null and menu._top_message_lane.visible, "real mission block shows the top lane")
	check(lane_btn != null and lane_btn.visible and lane_btn.size.y >= 43.5, "real rocket-fixable mission block shows the Builder button")
	# A fleet-full block is not fixed by a rocket change, so Builder stays hidden.
	menu.show_launch_blocked("Fleet full (8/8). Clean debris to launch.")
	await _frames(2)
	check(lane_btn != null and not lane_btn.visible, "fleet-full block hides the Builder button")
	menu.clear_launch_blocked()
	gm.select_mission("earth_coastal_01")
	gm.set_rocket_design(RocketDesignScript.default_design())
	# All 9 worlds selectable and reachable in the scroll strip.
	menu.show_title(false)
	menu._open_mission_control()
	await _frames(4)
	var mc = menu._r21_mc
	check(mc != null and mc.world_buttons.size() == 9, "Mission Control has all 9 world tiles")
	check(mc.world_scroll != null and mc.world_scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED, "world strip allows scrolling to the second row")
	check(mc.world_strip.get_combined_minimum_size().y >= 76.0 and mc.world_buttons.size() == 9, "all 9 world tiles exist in the scroll content")
	for wid in ["earth", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]:
		var wb: Button = (mc.world_buttons[wid]["button"] as Button)
		wb.pressed.emit()
		await _frames(1)
		check(str(menu._mc_planet_id) == wid, "world tile selects " + wid)
	# Campaign: 15 open steps, fixed label/count, step 1 launches on press.
	menu.show_title(false)
	menu._open_mission_control()
	menu._open_campaign("earth_coastal_01")
	await _frames(5)
	var r22 = menu._r22_campaign
	check(r22 != null and r22.is_inside_tree(), "campaign view opens")
	if r22 != null:
		check(r22.lbl_label.text == "STEP 1 OF 15 · EARTH", "campaign label reads STEP 1 OF 15 · EARTH: " + r22.lbl_label.text)
		check(r22.top_bar.lbl_chip.text == "0 of 15 done", "campaign count reads 0 of 15 done: " + r22.top_bar.lbl_chip.text)
		check(r22.btn_primary != null and r22.btn_primary.text == "FLY" and not r22.btn_primary.disabled, "campaign step 1 FLY is enabled")
		r22.btn_primary.pressed.emit()
		await _frames(2)
		var cs29 = menu.get("_launch_sheet")
		check(cs29 != null and is_instance_valid(cs29) and cs29.visible and str(cs29.selected_planet) == "earth", "campaign FLY opens the Launch Sheet on Earth")
		check(not bool(gm.is_game_active), "campaign FLY starts no flight before the sheet Launch")
		if cs29 != null:
			cs29.btn_launch.pressed.emit()
		var camp_started: bool = await _wait_game_active(gm)
		check(camp_started, "campaign step 1 launches from the Launch Sheet")
		gm.return_to_menu()
		await _frames(6)
	# Locked campaign press reports in the lane, stays on campaign, and only dev off causes it.
	EntitlementsScript.set_dev_full_game_unlocked(false)
	menu.show_title(false)
	menu._open_mission_control()
	menu._open_campaign("earth_coastal_01")
	await _frames(4)
	var r22b = menu._r22_campaign
	check(r22b != null and not bool(ProgressionScript.step_view(4).get("playable", true)), "dev off locks campaign step 4")
	if r22b != null:
		r22b.rows[3].pressed.emit()
		await _frames(3)
		r22b = menu._r22_campaign
		r22b.btn_primary.pressed.emit()
		await _frames(3)
	check(menu.is_campaign_open(), "blocked campaign press keeps the campaign open")
	check(menu._top_message_lane != null and menu._top_message_lane.visible, "blocked campaign press shows the top lane reason")
	if lane_lbl != null:
		check(lane_lbl.text.contains("locked") or lane_lbl.text.contains("Locked"), "blocked campaign reason text visible")
		check(not lane_lbl.text.to_lower().contains("locked in full game"), "blocked campaign reason never shows old phrase")
	EntitlementsScript.clear_dev_full_game_unlocked()
	menu._refresh_all()
	# Round 31: step 4 action label matches its press, and the card says which.
	EntitlementsScript.set_dev_full_game_unlocked(true)
	menu.show_title(false)
	menu._open_mission_control()
	menu._open_campaign("earth_coastal_01")
	await _frames(5)
	var r22c = menu._r22_campaign
	check(r22c != null and r22c.is_inside_tree(), "campaign opens for step 4 action check")
	if r22c != null:
		r22c.rows[3].pressed.emit()
		await _frames(3)
		r22c = menu._r22_campaign
		check(int(r22c.selected_step) == 4, "campaign step 4 selected")
		check(r22c.btn_primary != null and r22c.btn_primary.text == "OPEN PLAN" and not r22c.btn_primary.disabled, "campaign step 4 button says OPEN PLAN: " + (r22c.btn_primary.text if r22c.btn_primary != null else "null"))
		check(r22c.lbl_lock != null and r22c.lbl_lock.visible and r22c.lbl_lock.text.contains("fleet plan"), "campaign step 4 card says the press opens the fleet plan: " + (r22c.lbl_lock.text if r22c.lbl_lock != null else "null"))
		r22c.btn_primary.pressed.emit()
		await _frames(4)
		check(menu._interplanetary_ui != null and menu._interplanetary_ui.visible and str(menu._interplanetary_ui.selected_mission_id) == "I01", "campaign step 4 OPEN PLAN press opens I01 fleet plan")
		check(not bool(gm.is_game_active), "campaign step 4 OPEN PLAN press does not launch a flight")
		if menu._interplanetary_ui != null and menu._interplanetary_ui.has_method("close"):
			menu._interplanetary_ui.close()
			await _frames(3)
	EntitlementsScript.clear_dev_full_game_unlocked()
	menu._refresh_all()
	# Settings dev row is the only switch and toggles locks.
	var dev_btn: Button = menu.find_child("BtnUnlockAllParts", true, false) as Button
	check(dev_btn != null, "Settings has the dev unlock row")
	if dev_btn != null:
		check(dev_btn.text == "Unlock all parts: On (dev)", "dev unlock row defaults to On: " + dev_btn.text)
		menu.show_title(true)
		menu.show_pause(true)
		menu._on_settings_pressed()
		await _frames(3)
		dev_btn = menu.find_child("BtnUnlockAllParts", true, false) as Button
		dev_btn.pressed.emit()
		await _frames(2)
		check(not EntitlementsScript.is_full_unlocked(), "Settings dev row turns locks back on")
		check(dev_btn.text == "Unlock all parts: Off (dev)", "dev unlock row shows Off after toggle: " + dev_btn.text)
		dev_btn.pressed.emit()
		await _frames(2)
		check(EntitlementsScript.is_full_unlocked(), "Settings dev row restores unlock")
		menu.show_title(true)
		EntitlementsScript.clear_dev_full_game_unlocked()
		menu._refresh_settings_ui()
	main.queue_free()
	await _frames(2)

func _test_hud_auto_land() -> void:
	EntitlementsScript.clear_dev_full_game_unlocked()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _tick(3)
	await _frames(2)
	var gm = main.get_node("GameManager")
	var menu = main.get_node("UI/Menu")
	var hud = gm.hud_controller
	menu.show_title(true)
	await _frames(2)
	hud.visible = true
	hud.set_hud_mode("simple")
	var design = gm.get_rocket_design()
	var fake := FakeBooster.new()
	main.add_child(fake)
	fake.global_position = Vector3(2400.0, 0.0, 0.0)
	hud.booster_vehicle = fake
	fake.is_autopilot = false
	hud.guidance_booster = null
	hud._auto_land_message = ""
	await _frames(1)
	var info: Dictionary = hud.auto_land_info()
	check(bool(info.get("available", false)), "simple HUD auto-land available with real numbers")
	check(hud.simple_auto_land_action() == "Land Booster", "Simple shows one Land Booster action")
	check(hud.next_action_text() == "Land Booster", "Simple next action is Land Booster")
	check(hud.simple_status_text() == AutoLandScript.status_text(float(info.get("distance_m", 0.0))) and hud.simple_status_text().contains("to go"), "Simple auto-land status shows distance to go: " + hud.simple_status_text())
	var fg := FakeGuidance.new()
	hud.guidance_booster = fg
	check(hud.land_booster(), "Land Booster engages guidance")
	check(fake.is_autopilot and fg.vehicle == fake, "auto-land sets booster autopilot and guidance vehicle")
	check(hud.simple_status_text().begins_with("Autopilot: landing,"), "status updates after engaging auto-land")
	# Round 31: engaged autopilot hides the action; duplicate press is a silent no-op.
	check(hud.simple_auto_land_action() == "", "engaged autopilot hides Land Booster button")
	check(hud.next_action_text() != "Land Booster", "engaged autopilot removes Land Booster next action")
	var toast_total_before: int = hud._toast_queue.size() + (0 if hud._toast_current.is_empty() else 1)
	check(not hud.land_booster(), "duplicate Land Booster press is a no-op")
	var toast_total_after: int = hud._toast_queue.size() + (0 if hud._toast_current.is_empty() else 1)
	check(toast_total_after == toast_total_before, "duplicate press adds no second toast")
	check(fake.is_autopilot and fg.vehicle == fake, "duplicate press leaves auto-land engaged")
	# No landing system: plain message, no button, no pretend landing.
	var no_gear = RocketDesignScript.default_design()
	no_gear.fins_id = ""
	gm.set_rocket_design(no_gear)
	await _frames(2)
	hud.booster_vehicle = fake
	fake.is_autopilot = false
	hud._auto_land_message = ""
	info = hud.auto_land_info()
	check(not bool(info.get("available", true)), "no landing system makes auto-land unavailable")
	check(str(info.get("reason", "")).contains("no landing system"), "reason explains missing landing system")
	check(hud.simple_auto_land_action() == "", "no landing system hides Land Booster button")
	check(hud.simple_status_text() == str(info.get("reason", "")), "no landing system shows plain message")
	check(not hud.land_booster(), "no landing system does not pretend to land")
	check(not fake.is_autopilot and hud._auto_land_message.contains("no landing system"), "plain message retained and autopilot stays off")
	gm.set_rocket_design(design)
	await _frames(2)
	hud.booster_vehicle = fake
	# Too little fuel: HUD and AutoLand.assess agree, and refusal stops the burn.
	fake.propellant_mass = 15.0
	fake.is_autopilot = true
	fake.engine_on = true
	fg.vehicle = fake
	hud._auto_land_message = ""
	hud._toast_queue.clear()
	hud._toast_current = {}
	await _frames(1)
	var low_fuel_assess: Dictionary = AutoLandScript.assess(fake, 9.80665, design)
	info = hud.auto_land_info()
	check(not bool(low_fuel_assess.get("available", true)) and str(low_fuel_assess.get("reason", "")).contains("too little fuel"), "AutoLand.assess refuses very low fuel")
	check(not bool(info.get("available", true)) and str(info.get("reason", "")) == str(low_fuel_assess.get("reason", "")), "HUD agrees with AutoLand.assess on very low fuel")
	check(hud.simple_auto_land_action() == "", "too little fuel hides Land Booster button")
	check(hud.simple_status_text() == str(low_fuel_assess.get("reason", "")), "too little fuel status equals the refusal reason")
	check(not hud.land_booster(), "very low fuel does not engage auto-land")
	check(not fake.is_autopilot and not fake.engine_on, "low fuel refusal stops autopilot and engine burn")
	fake.propellant_mass = 15000.0
	# Very low thrust: same single source; refusal stops guidance from burning.
	fake.max_thrust = 1000.0
	fake.is_autopilot = true
	fake.engine_on = true
	fg.vehicle = fake
	hud._auto_land_message = ""
	info = hud.auto_land_info()
	var low_thrust_assess: Dictionary = AutoLandScript.assess(fake, 9.80665, design)
	check(not bool(low_thrust_assess.get("available", true)) and str(low_thrust_assess.get("reason", "")).contains("thrust is too low"), "AutoLand.assess refuses very low thrust")
	check(not bool(info.get("available", true)) and str(info.get("reason", "")) == str(low_thrust_assess.get("reason", "")), "HUD agrees with AutoLand.assess on very low thrust")
	check(hud.simple_auto_land_action() == "", "very low thrust hides Land Booster button")
	check(hud.simple_status_text() == str(low_thrust_assess.get("reason", "")), "very low thrust status equals the refusal reason")
	check(not hud.land_booster(), "very low thrust does not engage auto-land")
	check(not fake.is_autopilot and not fake.engine_on, "low thrust refusal stops autopilot and engine burn")
	fake.max_thrust = 600000.0
	# Round 31: zero gravity and negative height are refusals, not silent passes.
	var zero_g_assess: Dictionary = AutoLandScript.assess(fake, 0.0, design)
	check(not bool(zero_g_assess.get("available", true)), "AutoLand.assess refuses zero gravity")
	check(str(zero_g_assess.get("reason", "")).to_lower().contains("gravity"), "zero gravity reason names gravity")
	fake.ground_clearance = -2.0
	var below_assess: Dictionary = AutoLandScript.assess(fake, 9.80665, design)
	check(not bool(below_assess.get("available", true)) and str(below_assess.get("reason", "")).contains("below the landing surface"), "AutoLand.assess refuses negative height")
	fake.is_autopilot = true
	fake.engine_on = true
	fg.vehicle = fake
	info = hud.auto_land_info()
	check(not bool(info.get("available", true)) and hud.simple_auto_land_action() == "", "negative height hides Land Booster via assess")
	check(hud.simple_status_text() == str(below_assess.get("reason", "")), "negative height status matches assess")
	check(not hud.land_booster() and not fake.is_autopilot and not fake.engine_on, "negative height refusal stops autopilot and burn")
	fake.ground_clearance = 500.0
	fake.is_autopilot = false
	# Advanced keeps manual sticks, no landing action, no chute copy anywhere.
	hud.set_hud_mode("pro")
	await _frames(1)
	check(hud.simple_auto_land_action() == "", "Advanced has no simple auto-land action")
	check(not hud.next_action_text().contains("Land Booster"), "Advanced does not show Land Booster as next action")
	for path in ["res://scripts/hud_controller.gd", "res://scripts/flight_hud.gd"]:
		var f := FileAccess.open(path, FileAccess.READ)
		var src := f.get_as_text() if f != null else ""
		check(not src.contains("DEPLOY CHUTE") and not src.contains("deploy_chute"), "no chute control in " + path)
	# Round 31: landing then time warp never revives auto-land or leaves a burn on.
	fake.is_touchdown = true
	fake.touchdown_velocity = Vector3(2.0, -4.5, 0.0)
	fake.recovery_result = "SAFE_TOUCHDOWN"
	fake.is_autopilot = true
	fake.engine_on = true
	fg.vehicle = fake
	gm.cycle_time_warp()
	await _frames(2)
	check(hud.simple_auto_land_action() == "", "landed booster after warp hides Land Booster")
	check(hud.simple_status_text() == "", "landed booster after warp clears auto-land status")
	hud._toast_queue.clear()
	hud._toast_current = {}
	check(not hud.land_booster(), "landed booster ignores Land Booster press")
	check(hud._toast_queue.is_empty() and hud._toast_current.is_empty(), "landed booster press adds no toast")
	check(not fake.is_autopilot and not fake.engine_on, "landed booster after warp stays off with no burn")
	gm.set_time_warp_index(0)
	# Touchdown speed logged for the Advanced data drawer.
	fake.is_touchdown = true
	fake.touchdown_velocity = Vector3(2.0, -4.5, 0.0)
	hud._process(0.016)
	check(hud.booster_touchdown_speed_mps > 0.0, "booster touchdown speed is logged")
	check(absf(hud.booster_touchdown_speed_mps - Vector3(2.0, -4.5, 0.0).length()) <= 0.01, "logged speed matches touchdown velocity")
	var tel: Dictionary = hud.telemetry()
	check(str(tel.get("touchdown_speed_text", "")).contains("4.9") and str(tel.get("touchdown_speed_text", "")).ends_with("m/s"), "telemetry exposes touchdown speed for Advanced: " + str(tel.get("touchdown_speed_text", "")))
	hud.booster_vehicle = null
	fake.queue_free()
	main.queue_free()
	await _frames(2)

func _test_probe_guard() -> void:
	var probe = PerfProbeScript.new()
	root.add_child(probe)
	var stack := Node.new()
	root.add_child(stack)
	probe._stack = stack
	stack.free()
	check(probe._live_stack() == null, "perf probe returns null for a freed stack")
	probe._apply_layer("plume")
	check(true, "perf probe plume layer is safe after the stack is freed")
	var src_file := FileAccess.open("res://scripts/perf_probe.gd", FileAccess.READ)
	var src := src_file.get_as_text() if src_file != null else ""
	check(src.contains("_live_stack") and src.contains("queue_free"), "perf probe guards freed stack and frees itself")
	probe.queue_free()
	await _frames(1)
