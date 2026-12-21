extends SceneTree
## Round 4b QA regression checks: all 20 findings (C1, M1-M8, m1-m11) and the
## 12 audit checks. Runs headless against scenes/main.tscn.

const TouchControlsScript = preload("res://scripts/touch_controls.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")

class StubGuide:
	extends RefCounted
	var target_error_dist: float = 0.0
	var current_phase: int = 0
	var landing_result_text: String = ""
	func get_phase_name() -> String:
		return "COAST"

var failures: Array[String] = []
var current_section: String = ""
var section_ok: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func section(id: String) -> void:
	current_section = id
	if not section_ok.has(id):
		section_ok[id] = true
	print("QA_SECTION ", id)

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append("[%s] %s" % [current_section, message])
		push_error("[%s] %s" % [current_section, message])
		section_ok[current_section] = false

func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame

func _key_event(keycode: int, unicode: int = 0, pressed: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode as Key
	ev.physical_keycode = keycode as Key
	ev.unicode = unicode
	ev.pressed = pressed
	return ev

func _send_key(keycode: int, unicode: int = 0) -> void:
	Input.parse_input_event(_key_event(keycode, unicode, true))
	await process_frame
	await process_frame
	Input.parse_input_event(_key_event(keycode, 0, false))
	await process_frame
	await process_frame

func _touch_at(tc, pos: Vector2, index: int) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = true
	tc._input(ev)
	var up := InputEventScreenTouch.new()
	up.index = index
	up.position = pos
	up.pressed = false
	tc._input(up)

func _color_close(a, b: Color, eps: float = 0.02) -> bool:
	if not (a is Color):
		return false
	var c := a as Color
	return absf(c.r - b.r) <= eps and absf(c.g - b.g) <= eps and absf(c.b - b.b) <= eps

func _hull_primary(mat: ShaderMaterial) -> Color:
	if mat == null:
		return Color(-1, -1, -1)
	var v = mat.get_shader_parameter("primary_color")
	if v is Color:
		return v as Color
	var m = mat.get_meta("primary_color", null)
	if m is Color:
		return m as Color
	return Color(-1, -1, -1)

func _find_mesh(root_node: Node, node_name: String) -> MeshInstance3D:
	return root_node.find_child(node_name, true, false) as MeshInstance3D

func _build_vehicle(scene_path: String, bh: float, sh: float, livery: String, nose: String, fins: String, pos: Vector3) -> FlightController:
	var scene: PackedScene = load(scene_path)
	var body := scene.instantiate() as FlightController
	body.freeze = true
	if body.vehicle_name == "Stack":
		body.configure_mass_model(bh, sh, 100000.0, 300000.0, 850000.0)
	elif body.vehicle_name == "Booster":
		body.configure_mass_model(bh)
	else:
		body.configure_mass_model(70.0, sh)
	body.configure_visual_design(livery, nose, fins)
	body.position = pos
	return body

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.reload()
	ProfileScript.reset_profile()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await tick(3)
	await process_frame
	var gm: GameManager = main.get_node("GameManager")
	var hud: HUDController = main.get_node("UI/HUD")
	var menu: MenuController = main.get_node("UI/Menu")
	var tc = hud.get_node_or_null("TouchControls")
	var sm: StagingManager = gm.staging_manager
	var launch_site: LaunchSite = gm.launch_site
	var audio = AudioManagerScript.instance
	check(tc != null, "TouchControls missing")
	check(sm != null and launch_site != null, "StagingManager or LaunchSite missing")
	check(audio != null, "AudioManager missing")
	if tc == null or sm == null or launch_site == null or audio == null:
		_finish(main)
		return

	# ================================================================ 1. M1: R/Enter builder probe
	section("1_M1_builder_probe")
	menu._open_builder("title")
	await process_frame
	var builder = menu._builder
	check(builder != null and builder.visible, "Builder did not open from title")
	var line_edit := builder.find_child("LineEditDesignName", true, false) as LineEdit
	check(line_edit != null, "Builder name LineEdit missing")
	if line_edit != null:
		line_edit.grab_focus()
		await process_frame
		check(gm._text_input_focused(), "LineEdit focus not detected by GameManager")
		var before_text := line_edit.text
		await _send_key(KEY_R, "r".unicode_at(0))
		check(line_edit.text.length() == before_text.length() + 1, "Typing R in the name field did not insert text: '%s'" % line_edit.text)
		check(not gm.is_game_active, "Typing R in the builder launched/restarted the mission")
		check(builder.visible, "Builder closed after typing R")
		await _send_key(KEY_ENTER)
		check(not gm.is_game_active, "Enter in the builder name field launched the mission")
		check(builder.visible, "Builder closed after Enter in the name field")
	builder.close_builder()
	await process_frame
	check(not builder.visible and menu.get_node("TitleScreen").visible, "Builder did not close back to title")
	# R on the title must not restart/launch.
	await _send_key(KEY_R)
	check(not gm.is_game_active and menu.get_node("TitleScreen").visible, "R on the title screen started a mission")
	# R while Mission Control is open must not restart/launch.
	menu._open_mission_control()
	await process_frame
	await _send_key(KEY_R)
	check(not gm.is_game_active and menu._mission_control.visible, "R in Mission Control started a mission")
	await _send_key(KEY_ESCAPE)
	await process_frame
	check(not menu._mission_control.visible and menu.get_node("TitleScreen").visible, "Esc did not close Mission Control")

	# ================================================================ 2. M2: shared TWR threshold
	section("2_M2_twr_threshold")
	check(is_equal_approx(StagingManagerScript.LAUNCH_TWR_MIN, 1.05), "LAUNCH_TWR_MIN must be 1.05")
	for twr in [1.000, 1.005, 1.049]:
		var reason: String = gm.launch_block_reason_for(twr, "Probe", "Earth", 9.80665)
		check(reason != "", "TWR %.3f must be blocked" % twr)
		check(reason.contains("1.05"), "Blocked message for TWR %.3f must state 1.05: %s" % [twr, reason])
		check(reason.contains("cannot lift off"), "Blocked message for TWR %.3f missing cause: %s" % [twr, reason])
	var ok_reason: String = gm.launch_block_reason_for(1.051, "Probe", "Earth", 9.80665)
	check(ok_reason == "", "TWR 1.051 must be allowed: " + ok_reason)
	# Countdown uses the same threshold: 1.049 stays in COUNTDOWN, 1.051 lifts off.
	var probe_stack: FlightController = gm.current_stack
	var g0 := 9.80665
	sm.current_state = StagingManagerScript.MissionState.COUNTDOWN
	sm.countdown_timer = 0.0
	sm._ignition_called = true
	probe_stack.freeze = true
	probe_stack.current_throttle = 1.0
	probe_stack.engine_ignited = true
	probe_stack.target_throttle = 1.0
	probe_stack.max_thrust = probe_stack.mass * g0 * 1.049
	sm._process_countdown(0.001)
	check(sm.current_state == StagingManagerScript.MissionState.COUNTDOWN, "Countdown lifted off at TWR 1.049")
	probe_stack.max_thrust = probe_stack.mass * g0 * 1.051
	sm._process_countdown(0.001)
	check(sm.current_state == StagingManagerScript.MissionState.ASCENT, "Countdown did not lift off at TWR 1.051")
	gm.return_to_menu()
	await tick(3)

	# ================================================================ 3. M3 + m11: stack failure cause/fuel/next step + emitters
	section("3_M3_stack_failure")
	gm.start_mission()
	await tick(5)
	var stack3: FlightController = gm.current_stack
	sm.countdown_timer = 1.9
	await tick(2)
	var pad_emitters: Array = launch_site.get_active_emitters()
	check(not pad_emitters.is_empty(), "No pad emitters found")
	var any_emitting := false
	for em in pad_emitters:
		if em is CPUParticles3D and (em as CPUParticles3D).emitting:
			any_emitting = true
		if em is GPUParticles3D and (em as GPUParticles3D).emitting:
			any_emitting = true
	check(any_emitting, "Pad deluge did not start at T-2 s")
	stack3.max_thrust = 1000.0
	sm.countdown_timer = -15.5
	await process_frame
	await process_frame
	await process_frame
	check(sm.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE, "Ignition failure did not conclude the mission")
	check(gm.results_active and not gm.is_game_active, "Results did not freeze the mission after ignition failure")
	var results_node: Control = menu.get_node("ResultsScreen")
	check(results_node.visible, "Results screen not visible after ignition failure")
	var ctx: Dictionary = menu.get("_result_context")
	check(str(ctx.get("failure_cause", "")) == "IGNITION_FAILED", "Ignition failure cause wrong: " + str(ctx.get("failure_cause", "")))
	check(str(ctx.get("failure_stage", "")) == "Stack", "Ignition failure stage wrong: " + str(ctx.get("failure_stage", "")))
	check(float(ctx.get("failure_fuel", 0.0)) > 100000.0, "Ignition failure fuel must be remaining stack fuel, got %s" % str(ctx.get("failure_fuel", 0.0)))
	check(float(ctx.get("elapsed", 0.0)) > 15.0, "Ignition failure elapsed time wrong: %s" % str(ctx.get("elapsed", 0.0)))
	var reason3 := str(ctx.get("failure_reason", ""))
	check(reason3.contains("Stack") and reason3.contains("IGNITION_FAILED") and reason3.contains("fuel") and reason3.contains("remaining"), "Failure reason incomplete: " + reason3)
	var cause_lbl: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultCause")
	var next_lbl: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultNext")
	var details_lbl: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultDetails")
	var next_btn: Button = menu.get_node("ResultsScreen/Panel/VBox/BtnNextStep")
	# Round 12 debrief: cause line is title — plain sentence; cause/stage/fuel stay in details.
	var debrief_lbl: Label = menu.get_node_or_null("ResultsScreen/Panel/VBox/LblDebriefNumbers") as Label
	check(cause_lbl.text.contains("Launch failed") and cause_lbl.text.contains("ascent"), "Cause line missing Round 12 debrief title/sentence: " + cause_lbl.text)
	check(debrief_lbl != null and debrief_lbl.visible and debrief_lbl.text.contains("Stack") and debrief_lbl.text.contains("Propellant left"), "Debrief numbers missing stage/fuel: " + (debrief_lbl.text if debrief_lbl != null else "null"))
	check(next_lbl.text.contains("Retry from ascent") and next_btn.text == "Retry from ascent" and str(next_btn.get_meta("next_action", "")) == "retry_phase" and str(next_btn.get_meta("retry_phase", "")) == "ascent", "Next button for ignition failure must retry from ascent: " + next_btn.text + " / " + next_lbl.text)
	check(str(menu.btn_restart_results.text) == "Retry from launch", "Retry from launch button text wrong: " + str(menu.btn_restart_results.text))
	check(details_lbl.text.contains("Stack -> IGNITION_FAILED") and details_lbl.text.contains("Remaining Propellant"), "Results details missing stack failure line: " + details_lbl.text)
	var still_emitting := false
	for em in launch_site.get_active_emitters():
		if em is CPUParticles3D and (em as CPUParticles3D).emitting:
			still_emitting = true
		if em is GPUParticles3D and (em as GPUParticles3D).emitting:
			still_emitting = true
	check(not still_emitting, "Pad deluge particles still running after ignition failure")
	check(is_equal_approx(launch_site.deluge_timer, 0.0), "Deluge timer not reset after ignition failure")
	gm.return_to_menu()
	await tick(3)
	# LAUNCH_FAILED path (ascent timeout) reports cause/stage/fuel and stronger rocket.
	gm.start_mission()
	await tick(3)
	sm.current_state = StagingManagerScript.MissionState.ASCENT
	sm.mission_elapsed_time = 301.0
	await process_frame
	await process_frame
	await process_frame
	check(sm.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE, "Ascent failure did not conclude")
	var ctx2: Dictionary = menu.get("_result_context")
	check(str(ctx2.get("failure_cause", "")) == "LAUNCH_FAILED", "Launch failure cause wrong: " + str(ctx2.get("failure_cause", "")))
	check(str(ctx2.get("failure_stage", "")) == "Stack", "Launch failure stage wrong: " + str(ctx2.get("failure_stage", "")))
	check(float(ctx2.get("failure_fuel", 0.0)) > 0.0, "Launch failure fuel must be remaining stack fuel")
	check(next_lbl.text.contains("Retry from ascent") and next_btn.text == "Retry from ascent" and str(next_btn.get_meta("retry_phase", "")) == "ascent", "Launch failure next step must retry from ascent: " + next_lbl.text + " / " + next_btn.text)
	check(not still_emitting, "Pad emitters running after launch failure")
	gm.return_to_menu()
	await tick(3)

	# ================================================================ 4. M4: leg Y and seam Y for height combos
	section("4_M4_heights")
	var combos := [
		{"bh": 70.0, "sh": 50.0},
		{"bh": 114.6, "sh": 42.4},
		{"bh": 33.6, "sh": 44.0},
		{"bh": 88.6, "sh": 74.6},
	]
	var combo_index := 0
	for combo in combos:
		var bh: float = float(combo["bh"])
		var sh: float = float(combo["sh"])
		var pos := Vector3(4000.0 + combo_index * 300.0, 400.0, 4000.0)
		# Stack: sections scaled/positioned independently, seam == booster height.
		var stack: FlightController = _build_vehicle("res://scenes/rocket_stack.tscn", bh, sh, "stainless", "starship_nose", "grid_fins", pos)
		gm.world_node.add_child(stack)
		await process_frame
		var visuals := stack.get_node_or_null("Visuals") as Node3D
		var bsec := visuals.get_node_or_null("BoosterSection") as Node3D if visuals else null
		var ssec := visuals.get_node_or_null("ShipSection") as Node3D if visuals else null
		check(bsec != null and ssec != null, "Stack sections missing for %.1f/%.1f" % [bh, sh])
		if bsec != null and ssec != null:
			check(absf(bsec.position.y - bh * 0.5) < 0.01, "Stack booster section Y wrong for %.1f/%.1f: %.3f" % [bh, sh, bsec.position.y])
			check(absf(bsec.scale.y - bh / 70.0) < 0.001, "Stack booster section scale wrong for %.1f/%.1f: %.4f" % [bh, sh, bsec.scale.y])
			check(absf(ssec.position.y - (bh + sh * 0.5)) < 0.01, "Stack ship section Y wrong for %.1f/%.1f: %.3f" % [bh, sh, ssec.position.y])
			check(absf(ssec.scale.y - sh / 50.0) < 0.001, "Stack ship section scale wrong for %.1f/%.1f: %.4f" % [bh, sh, ssec.scale.y])
			var seam_booster := bsec.position.y + 35.0 * bsec.scale.y
			var seam_ship := ssec.position.y - 25.0 * ssec.scale.y
			check(absf(seam_booster - bh) < 0.01, "Stack booster seam Y %.3f != booster height %.3f" % [seam_booster, bh])
			check(absf(seam_ship - bh) < 0.01, "Stack ship seam Y %.3f != booster height %.3f" % [seam_ship, bh])
		var shape := stack.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if shape != null and shape.shape is CylinderShape3D:
			check(absf((shape.shape as CylinderShape3D).height - (bh + sh)) < 0.01, "Stack collision height wrong for %.1f/%.1f" % [bh, sh])
			check(absf(shape.position.y - (bh + sh) * 0.5) < 0.01, "Stack collision Y wrong for %.1f/%.1f" % [bh, sh])
		stack.queue_free()
		await process_frame
		# Booster: Visuals scaled around its own centre, legs in body space at y=0.
		var booster: FlightController = _build_vehicle("res://scenes/booster.tscn", bh, sh, "stainless", "starship_nose", "grid_fins", pos)
		gm.world_node.add_child(booster)
		await process_frame
		var bvis := booster.get_node_or_null("Visuals") as Node3D
		check(bvis != null, "Booster Visuals missing")
		if bvis != null:
			check(absf(bvis.position.y - bh * 0.5) < 0.01, "Booster Visuals Y wrong for %.1f: %.3f" % [bh, bvis.position.y])
			check(absf(bvis.scale.y - bh / 70.0) < 0.001, "Booster Visuals scale wrong for %.1f: %.4f" % [bh, bvis.scale.y])
			var btop := bvis.position.y + 35.0 * bvis.scale.y
			check(absf(btop - bh) < 0.01, "Booster visual top %.3f != height %.3f" % [btop, bh])
		var blegs := booster.get_node_or_null("LandingLegs") as Node3D
		check(blegs != null, "Booster LandingLegs not in body space for %.1f" % bh)
		if blegs != null:
			check(blegs.get_parent() == booster, "Booster LandingLegs parent is not the body")
			check(blegs.position.length() < 0.001, "Booster LandingLegs offset not zero: %s" % str(blegs.position))
			check(absf(blegs.global_position.y - booster.global_position.y) < 0.01, "Booster legs world Y %.3f != body origin %.3f for height %.1f" % [blegs.global_position.y, booster.global_position.y, bh])
			if blegs.get_child_count() > 0:
				var pivot := blegs.get_child(0) as Node3D
				var foot := pivot.get_child(pivot.get_child_count() - 1) as MeshInstance3D if pivot != null else null
				if foot != null:
					var foot_rel := foot.global_position.y - booster.global_position.y
					check(absf(foot_rel - 0.15) < 0.05, "Booster foot Y relative to base wrong for %.1f: %.3f" % [bh, foot_rel])
		booster.queue_free()
		await process_frame
		# Ship: Visuals scaled around its own centre, legs in body space at y=0.
		var ship: FlightController = _build_vehicle("res://scenes/ship.tscn", bh, sh, "stainless", "starship_nose", "grid_fins", pos)
		gm.world_node.add_child(ship)
		await process_frame
		var svis := ship.get_node_or_null("Visuals") as Node3D
		check(svis != null, "Ship Visuals missing")
		if svis != null:
			check(absf(svis.position.y - sh * 0.5) < 0.01, "Ship Visuals Y wrong for %.1f: %.3f" % [sh, svis.position.y])
			check(absf(svis.scale.y - sh / 50.0) < 0.001, "Ship Visuals scale wrong for %.1f: %.4f" % [sh, svis.scale.y])
			var sbase := svis.position.y - 25.0 * svis.scale.y
			check(absf(sbase) < 0.01, "Ship visual base %.3f != 0 for height %.1f" % [sbase, sh])
		var slegs := ship.get_node_or_null("LandingLegs") as Node3D
		check(slegs != null, "Ship LandingLegs not in body space for %.1f" % sh)
		if slegs != null:
			check(slegs.get_parent() == ship, "Ship LandingLegs parent is not the body")
			check(slegs.position.length() < 0.001, "Ship LandingLegs offset not zero: %s" % str(slegs.position))
			check(absf(slegs.global_position.y - ship.global_position.y) < 0.01, "Ship legs world Y %.3f != body origin %.3f for height %.1f" % [slegs.global_position.y, ship.global_position.y, sh])
		ship.queue_free()
		await process_frame
		combo_index += 1

	# ================================================================ 5. M5: livery/nose/fins change 3D stack, booster, ship
	section("5_M5_design_visuals")
	var design_a := RocketDesignScript.default_design()
	design_a.livery_id = "solar_flare"
	design_a.nose_id = "needle_nose"
	design_a.fins_id = "heavy_fins"
	var design_b := RocketDesignScript.default_design()
	design_b.livery_id = "midnight"
	design_b.nose_id = "cargo_blunt"
	design_b.fins_id = "stub_fins"
	var livery_a: Dictionary = PartCatalogScript.get_part("livery", "solar_flare")
	var livery_b: Dictionary = PartCatalogScript.get_part("livery", "midnight")
	var fins_a: Dictionary = PartCatalogScript.get_part("fins", "heavy_fins")
	var fins_b: Dictionary = PartCatalogScript.get_part("fins", "stub_fins")
	var primary_a: Color = livery_a.get("primary_color", Color.WHITE)
	var primary_b: Color = livery_b.get("primary_color", Color.WHITE)
	var fins_col_a: Color = fins_a.get("color", Color.WHITE)
	var fins_col_b: Color = fins_b.get("color", Color.WHITE)
	# Stack A vs B.
	var stack_a: FlightController = _build_vehicle("res://scenes/rocket_stack.tscn", 70.0, 50.0, "solar_flare", "needle_nose", "heavy_fins", Vector3(5000, 400, 5000))
	gm.world_node.add_child(stack_a)
	await process_frame
	var stack_b: FlightController = _build_vehicle("res://scenes/rocket_stack.tscn", 70.0, 50.0, "midnight", "cargo_blunt", "stub_fins", Vector3(5200, 400, 5000))
	gm.world_node.add_child(stack_b)
	await process_frame
	var sa_tank := _find_mesh(stack_a, "TankBody")
	var sb_tank := _find_mesh(stack_b, "TankBody")
	var sa_mat := sa_tank.material_override as ShaderMaterial if sa_tank != null else null
	var sb_mat := sb_tank.material_override as ShaderMaterial if sb_tank != null else null
	check(sa_mat != null and sb_mat != null, "Stack hull shader material missing")
	if sa_mat != null and sb_mat != null:
		check(_color_close(_hull_primary(sa_mat), primary_a), "Stack livery A primary colour not applied: %s" % str(_hull_primary(sa_mat)))
		check(_color_close(_hull_primary(sb_mat), primary_b), "Stack livery B primary colour not applied: %s" % str(_hull_primary(sb_mat)))
	var sa_nose := _find_mesh(stack_a, "NoseCone")
	var sb_nose := _find_mesh(stack_b, "NoseCone")
	check(sa_nose != null and sb_nose != null, "Stack NoseCone missing")
	if sa_nose != null and sb_nose != null and sa_nose.mesh is CylinderMesh and sb_nose.mesh is CylinderMesh:
		check(absf((sa_nose.mesh as CylinderMesh).height - 24.0) < 0.01, "Stack needle nose height wrong: %.2f" % (sa_nose.mesh as CylinderMesh).height)
		check(absf((sb_nose.mesh as CylinderMesh).height - 10.0) < 0.01, "Stack cargo blunt nose height wrong: %.2f" % (sb_nose.mesh as CylinderMesh).height)
		check(absf((sa_nose.mesh as CylinderMesh).top_radius - 0.12) < 0.01, "Stack needle nose top radius wrong")
		check(absf((sb_nose.mesh as CylinderMesh).top_radius - 2.6) < 0.01, "Stack cargo blunt top radius wrong")
		check(absf(sa_nose.position.y - 20.0) < 0.01, "Stack needle nose position wrong: %.2f" % sa_nose.position.y)
		check(absf(sb_nose.position.y - 13.0) < 0.01, "Stack cargo blunt position wrong: %.2f" % sb_nose.position.y)
	var sa_fin := _find_mesh(stack_a, "FinNorth")
	var sb_fin := _find_mesh(stack_b, "FinNorth")
	check(sa_fin != null and sb_fin != null, "Stack grid fins missing")
	if sa_fin != null and sb_fin != null and sa_fin.mesh is BoxMesh and sb_fin.mesh is BoxMesh:
		check(absf((sa_fin.mesh as BoxMesh).size.z - 4.375) < 0.01, "Stack heavy fin length wrong: %.3f" % (sa_fin.mesh as BoxMesh).size.z)
		check(absf((sb_fin.mesh as BoxMesh).size.z - 1.75) < 0.01, "Stack stub fin length wrong: %.3f" % (sb_fin.mesh as BoxMesh).size.z)
		var fa_mat := sa_fin.material_override as StandardMaterial3D
		var fb_mat := sb_fin.material_override as StandardMaterial3D
		check(fa_mat != null and _color_close(fa_mat.albedo_color, fins_col_a), "Stack heavy fin colour wrong")
		check(fb_mat != null and _color_close(fb_mat.albedo_color, fins_col_b), "Stack stub fin colour wrong")
	var sa_flap := _find_mesh(stack_a, "FlapLeft")
	var sb_flap := _find_mesh(stack_b, "FlapLeft")
	if sa_flap != null and sb_flap != null and sa_flap.mesh is BoxMesh and sb_flap.mesh is BoxMesh:
		check(absf((sa_flap.mesh as BoxMesh).size.z - 4.75) < 0.01, "Stack heavy flap length wrong: %.3f" % (sa_flap.mesh as BoxMesh).size.z)
		check(absf((sb_flap.mesh as BoxMesh).size.z - 1.9) < 0.01, "Stack stub flap length wrong: %.3f" % (sb_flap.mesh as BoxMesh).size.z)
	stack_a.queue_free()
	stack_b.queue_free()
	await process_frame
	# Booster A vs B.
	var booster_a: FlightController = _build_vehicle("res://scenes/booster.tscn", 70.0, 50.0, "solar_flare", "needle_nose", "heavy_fins", Vector3(5400, 400, 5000))
	gm.world_node.add_child(booster_a)
	await process_frame
	var booster_b: FlightController = _build_vehicle("res://scenes/booster.tscn", 70.0, 50.0, "midnight", "cargo_blunt", "stub_fins", Vector3(5600, 400, 5000))
	gm.world_node.add_child(booster_b)
	await process_frame
	var ba_tank := _find_mesh(booster_a, "TankBody")
	var bb_tank := _find_mesh(booster_b, "TankBody")
	var ba_mat := ba_tank.material_override as ShaderMaterial if ba_tank != null else null
	var bb_mat := bb_tank.material_override as ShaderMaterial if bb_tank != null else null
	check(ba_mat != null and _color_close(_hull_primary(ba_mat), primary_a), "Booster livery A primary colour not applied")
	check(bb_mat != null and _color_close(_hull_primary(bb_mat), primary_b), "Booster livery B primary colour not applied")
	var ba_fin := _find_mesh(booster_a, "FinNorth")
	var bb_fin := _find_mesh(booster_b, "FinNorth")
	check(ba_fin != null and bb_fin != null, "Booster fins missing")
	if ba_fin != null and bb_fin != null and ba_fin.mesh is BoxMesh and bb_fin.mesh is BoxMesh:
		check(absf((ba_fin.mesh as BoxMesh).size.z - 4.375) < 0.01, "Booster heavy fin length wrong")
		check(absf((bb_fin.mesh as BoxMesh).size.z - 1.75) < 0.01, "Booster stub fin length wrong")
		var bfa := ba_fin.material_override as StandardMaterial3D
		var bfb := bb_fin.material_override as StandardMaterial3D
		check(bfa != null and _color_close(bfa.albedo_color, fins_col_a), "Booster heavy fin colour wrong")
		check(bfb != null and _color_close(bfb.albedo_color, fins_col_b), "Booster stub fin colour wrong")
	booster_a.queue_free()
	booster_b.queue_free()
	await process_frame
	# Ship A vs B.
	var ship_a: FlightController = _build_vehicle("res://scenes/ship.tscn", 70.0, 50.0, "solar_flare", "needle_nose", "heavy_fins", Vector3(5800, 400, 5000))
	gm.world_node.add_child(ship_a)
	await process_frame
	var ship_b: FlightController = _build_vehicle("res://scenes/ship.tscn", 70.0, 50.0, "midnight", "cargo_blunt", "stub_fins", Vector3(6000, 400, 5000))
	gm.world_node.add_child(ship_b)
	await process_frame
	var sha_barrel := _find_mesh(ship_a, "MainBarrel")
	var shb_barrel := _find_mesh(ship_b, "MainBarrel")
	var sha_mat := sha_barrel.material_override as ShaderMaterial if sha_barrel != null else null
	var shb_mat := shb_barrel.material_override as ShaderMaterial if shb_barrel != null else null
	check(sha_mat != null and _color_close(_hull_primary(sha_mat), primary_a), "Ship livery A primary colour not applied")
	check(shb_mat != null and _color_close(_hull_primary(shb_mat), primary_b), "Ship livery B primary colour not applied")
	var sha_nose := _find_mesh(ship_a, "NoseCone")
	var shb_nose := _find_mesh(ship_b, "NoseCone")
	check(sha_nose != null and shb_nose != null, "Ship NoseCone missing")
	if sha_nose != null and shb_nose != null and sha_nose.mesh is CylinderMesh and shb_nose.mesh is CylinderMesh:
		check(absf((sha_nose.mesh as CylinderMesh).height - 24.0) < 0.01, "Ship needle nose height wrong")
		check(absf((shb_nose.mesh as CylinderMesh).height - 10.0) < 0.01, "Ship cargo blunt nose height wrong")
		check(absf((sha_nose.mesh as CylinderMesh).top_radius - 0.12) < 0.01, "Ship needle nose top radius wrong")
		check(absf((shb_nose.mesh as CylinderMesh).top_radius - 2.6) < 0.01, "Ship cargo blunt top radius wrong")
	var sha_flap := _find_mesh(ship_a, "FlapLeft")
	var shb_flap := _find_mesh(ship_b, "FlapLeft")
	check(sha_flap != null and shb_flap != null, "Ship flaps missing")
	if sha_flap != null and shb_flap != null and sha_flap.mesh is BoxMesh and shb_flap.mesh is BoxMesh:
		check(absf((sha_flap.mesh as BoxMesh).size.z - 4.75) < 0.01, "Ship heavy flap length wrong")
		check(absf((shb_flap.mesh as BoxMesh).size.z - 1.9) < 0.01, "Ship stub flap length wrong")
		var sfa := sha_flap.material_override as StandardMaterial3D
		var sfb := shb_flap.material_override as StandardMaterial3D
		check(sfa != null and _color_close(sfa.albedo_color, fins_col_a), "Ship heavy flap colour wrong")
		check(sfb != null and _color_close(sfb.albedo_color, fins_col_b), "Ship stub flap colour wrong")
	ship_a.queue_free()
	ship_b.queue_free()
	await process_frame
	# GameManager passes the design into the pad stack and the staging spawn.
	gm.set_rocket_design(design_a)
	await process_frame
	var pad_stack: FlightController = gm.current_stack
	check(pad_stack != null and pad_stack.design_livery_id == "solar_flare" and pad_stack.design_nose_id == "needle_nose" and pad_stack.design_fins_id == "heavy_fins", "GameManager did not pass design fields to the pad stack")
	var pad_nose := _find_mesh(pad_stack, "NoseCone")
	check(pad_nose != null and pad_nose.mesh is CylinderMesh and absf((pad_nose.mesh as CylinderMesh).height - 24.0) < 0.01, "Pad stack nose did not change with design")
	sm.configure_mission(gm.get_selected_mission(), design_a)
	sm.current_state = StagingManagerScript.MissionState.ASCENT
	sm.perform_stage_separation()
	await process_frame
	await process_frame
	check(is_instance_valid(gm.current_booster) and gm.current_booster.design_livery_id == "solar_flare", "Staging booster did not receive design livery")
	check(is_instance_valid(gm.current_ship) and gm.current_ship.design_nose_id == "needle_nose" and gm.current_ship.design_fins_id == "heavy_fins", "Staging ship did not receive design nose/fins")
	if is_instance_valid(gm.current_booster):
		var st_b_tank := _find_mesh(gm.current_booster, "TankBody")
		var st_b_mat := st_b_tank.material_override as ShaderMaterial if st_b_tank != null else null
		check(st_b_mat != null and _color_close(_hull_primary(st_b_mat), primary_a), "Staging booster livery colour not applied")
	if is_instance_valid(gm.current_ship):
		var st_s_nose := _find_mesh(gm.current_ship, "NoseCone")
		check(st_s_nose != null and st_s_nose.mesh is CylinderMesh and absf((st_s_nose.mesh as CylinderMesh).height - 24.0) < 0.01, "Staging ship nose did not change with design")
	gm.set_rocket_design(RocketDesignScript.default_design())
	gm.return_to_menu()
	await tick(3)

	# ================================================================ 6. M7: Pro HUD rects at 1280x720 and 1565x720
	section("6_M7_pro_hud")
	gm.start_mission()
	await tick(3)
	tc.set_force_visible(true)
	hud.visible = true
	hud.set_hud_mode("pro")
	hud._update_header()
	hud._update_telemetry()
	hud._update_recovery_status()
	await process_frame
	for vp in [Vector2i(1280, 720), Vector2i(1565, 720)]:
		root.size = vp
		await process_frame
		await process_frame
		await process_frame
		check(absf(hud.size.x - float(vp.x)) < 2.0 and absf(hud.size.y - float(vp.y)) < 2.0, "HUD size %.0fx%.0f != viewport %s" % [hud.size.x, hud.size.y, str(vp)])
		check(hud.is_advanced(), "Advanced mode not active at %s" % str(vp))
		var fhud = hud.flight_hud
		check(fhud != null and fhud.visible and fhud.is_visible_in_tree(), "Round 20 flight HUD missing at %s" % str(vp))
		if fhud != null:
			for raw_c in fhud.controls:
				var rc: Rect2 = raw_c["rect"]
				check(rc.position.x >= -1.0 and rc.position.y >= -1.0 and rc.end.x <= float(vp.x) + 1.0 and rc.end.y <= float(vp.y) + 1.0, "HUD control %s outside viewport at %s: %s" % [str(raw_c.get("id", "?")), str(vp), str(rc)])
			if not hud.countdown_active():
				check(fhud.control_rect("data").size.x >= 43.5, "Advanced DATA drawer key missing at %s" % str(vp))
		check(not (hud.get("simple_cluster") != null and hud.simple_cluster.visible), "Legacy Simple cluster visible in Advanced mode at %s" % str(vp))
	root.size = Vector2i(1280, 720)
	await process_frame
	hud.set_hud_mode("simple")
	tc.set_force_visible(false)
	gm.return_to_menu()
	await tick(3)

	# ================================================================ 7. M8: no red OFF COURSE in ascent/boostback
	section("7_M8_off_course")
	var stack7: FlightController = gm.current_stack
	stack7.is_touchdown = false
	stack7.recovery_result = ""
	stack7.altitude_asl = 100.0
	stack7.ground_clearance = 1000.0
	stack7.vertical_speed = 0.0
	stack7.propellant_mass = 425000.0
	stack7.max_propellant = 850000.0
	stack7.max_thrust = 22500000.0
	stack7.mass = 1450000.0
	stack7.engine_ignited = false
	var guide7 := StubGuide.new()
	guide7.target_error_dist = 50000.0
	hud.active_vehicle = stack7
	hud.booster_vehicle = stack7
	hud.ship_vehicle = null
	hud.guidance_booster = guide7
	hud.guidance_ship = null
	for ph in [GuidanceBoosterScript.Phase.STAGE_2_ASCENT, GuidanceBoosterScript.Phase.BOOSTBACK_BURN, GuidanceBoosterScript.Phase.COAST_TO_APOGEE, GuidanceBoosterScript.Phase.ENTRY_COAST, GuidanceBoosterScript.Phase.AERO_DESCENT]:
		guide7.current_phase = ph
		var w7: Dictionary = hud.get_active_warning()
		check(str(w7.get("id", "")) != "off_course", "OFF COURSE shown in phase %d: %s" % [int(ph), str(w7)])
	for ph in [GuidanceBoosterScript.Phase.FLIP_MANEUVER, GuidanceBoosterScript.Phase.LANDING_BURN, GuidanceBoosterScript.Phase.TERMINAL_TOUCHDOWN]:
		guide7.current_phase = ph
		var w7b: Dictionary = hud.get_active_warning()
		check(str(w7b.get("id", "")) == "off_course" and str(w7b.get("severity", "")) == "red", "OFF COURSE red missing in terminal phase %d: %s" % [int(ph), str(w7b)])
	hud.guidance_booster = null
	hud.booster_vehicle = null
	hud.active_vehicle = stack7

	# ================================================================ 8. m1 + m2: MORE drawer + STAGE dimming/message
	section("8_m1_m2_touch")
	gm.start_mission()
	await tick(3)
	tc.set_force_visible(true)
	await process_frame
	var vehicle8: FlightController = gm.selected_vehicle
	check(vehicle8 != null and vehicle8.is_autopilot, "Autopilot should start on")
	tc._update_manual_dimming()
	var thr_btn := tc.get_control("BtnThrottleUp") as TouchControlsScript.TouchButton
	var stage_btn := tc.get_control("BtnStage") as TouchControlsScript.TouchButton
	check(thr_btn != null and thr_btn.dimmed, "Throttle should be dimmed under autopilot")
	check(stage_btn != null and not stage_btn.dimmed, "STAGE must not be dimmed under autopilot")
	var more_rect: Rect2 = (tc.get_control("BtnMore") as Control).get_global_rect()
	var pause_rect: Rect2 = (tc.get_control("BtnPause") as Control).get_global_rect()
	_touch_at(tc, more_rect.get_center(), 11)
	await process_frame
	check(tc.drawer_open and tc.drawer.visible, "MORE did not open the drawer via real touch")
	var drawer_rect: Rect2 = tc.drawer.get_global_rect()
	check(not drawer_rect.intersects(more_rect), "Drawer covers MORE: %s vs %s" % [str(drawer_rect), str(more_rect)])
	check(not drawer_rect.intersects(pause_rect), "Drawer covers Pause: %s vs %s" % [str(drawer_rect), str(pause_rect)])
	check(drawer_rect.position.x >= 0.0 and drawer_rect.end.x <= 1280.5 and drawer_rect.position.y >= 0.0 and drawer_rect.end.y <= 720.5, "Drawer outside viewport: %s" % str(drawer_rect))
	var sas_before: bool = vehicle8.is_manual_attitude_assist
	_touch_at(tc, more_rect.get_center(), 12)
	await process_frame
	check(not tc.drawer_open, "Tapping MORE again did not close the drawer")
	check(vehicle8.is_manual_attitude_assist == sas_before, "Tapping MORE again fired RCS/SAS")
	_touch_at(tc, more_rect.get_center(), 13)
	await process_frame
	check(tc.drawer_open, "Drawer did not reopen")
	var paused_before: bool = gm.is_paused
	_touch_at(tc, pause_rect.get_center(), 14)
	await process_frame
	check(not tc.drawer_open, "Outside tap did not close the drawer")
	check(gm.is_paused == paused_before, "Outside tap fired Pause under the drawer")
	_touch_at(tc, more_rect.get_center(), 15)
	await process_frame
	check(tc.drawer_open, "Drawer did not reopen for SAS item")
	var sas_center: Vector2 = (tc.get_control("BtnSAS") as Control).get_global_rect().get_center()
	_touch_at(tc, sas_center, 16)
	await process_frame
	check(vehicle8.is_manual_attitude_assist != sas_before, "Drawer SAS item did not toggle")
	check(not tc.drawer_open, "Drawer did not close after SAS item")
	# STAGE under autopilot: request_stage message must stay on the HUD (not overwritten).
	sm.current_state = StagingManagerScript.MissionState.ASCENT
	vehicle8.altitude_asl = 100.0
	vehicle8.linear_velocity = Vector3.ZERO
	hud.lbl_banner.text = ""
	tc.simulate_press("BtnStage", 0)
	tc._process(0.4)
	tc.simulate_release("BtnStage", 0)
	await process_frame
	check(hud.lbl_banner.text.contains("Stage locked"), "STAGE lock message missing/overwritten: " + hud.lbl_banner.text)
	tc.set_force_visible(false)
	gm.return_to_menu()
	await tick(3)

	# ================================================================ 9. m6 + m7: Esc closes topmost overlay
	section("9_m6_m7_escape")
	gm.start_mission()
	await tick(2)
	gm.toggle_pause()
	await process_frame
	check(gm.is_paused and menu.get_node("PauseMenu").visible, "Pause did not open")
	menu._on_settings_pressed()
	await process_frame
	check(menu.settings_panel.visible, "Settings did not open from Pause")
	await _send_key(KEY_ESCAPE)
	check(not menu.settings_panel.visible, "Esc did not close Settings")
	check(menu.get_node("PauseMenu").visible and gm.is_paused, "Esc in Settings resumed the mission instead of closing Settings")
	await _send_key(KEY_ESCAPE)
	check(not menu.get_node("PauseMenu").visible and not gm.is_paused and not paused, "Second Esc did not resume from Pause")
	gm.return_to_menu()
	await tick(3)
	# Builder from Title.
	menu._open_builder("title")
	await process_frame
	check(menu._builder.visible, "Builder did not open from title")
	await _send_key(KEY_ESCAPE)
	check(not menu._builder.visible, "Esc did not close builder from title")
	check(menu.get_node("TitleScreen").visible and not gm.is_game_active, "Esc from title builder did not return to title")
	# Builder from Mission Control.
	menu._open_mission_control()
	await process_frame
	check(menu._mission_control.visible, "Mission Control did not open")
	menu._open_builder("mission_control")
	await process_frame
	check(menu._builder.visible, "Builder did not open from Mission Control")
	await _send_key(KEY_ESCAPE)
	check(not menu._builder.visible, "Esc did not close builder from Mission Control")
	check(menu._mission_control.visible and not menu.get_node("TitleScreen").visible, "Esc from Mission Control builder did not return to Mission Control")
	await _send_key(KEY_ESCAPE)
	check(not menu._mission_control.visible and menu.get_node("TitleScreen").visible, "Esc did not close Mission Control back to title")

	# ================================================================ 10. m4 + m3 + m5: lights, Help pause, music
	section("10_m4_m3_m5_lights_help_music")
	gm.start_mission()
	await tick(3)
	var stack10: FlightController = gm.current_stack
	stack10.propellant_mass = 500000.0
	stack10.current_throttle = 1.0
	stack10.engine_ignited = true
	stack10.target_throttle = 1.0
	await process_frame
	await process_frame
	check(stack10.engine_light != null and stack10.engine_light.visible, "Engine light not visible with engine on")
	gm.toggle_lights()
	await process_frame
	await process_frame
	await process_frame
	check(not stack10.engine_light.visible, "Engine light ignored Lights OFF while engine is on")
	var any_light_on := false
	for node in root.find_children("*", "Light3D", true, false):
		if node == gm.directional_sun:
			continue
		if node is Light3D and (node as Light3D).visible:
			any_light_on = true
	check(not any_light_on, "A non-sun Light3D stayed visible after Lights OFF")
	gm.toggle_lights()
	await process_frame
	await process_frame
	check(stack10.engine_light.visible, "Engine light did not return after Lights ON")
	gm.toggle_lights()
	gm.restart_mission()
	await tick(2)
	check(gm._lights_enabled and gm.current_stack.lights_enabled, "Restart did not reset lights to ON")
	gm.toggle_lights()
	gm.return_to_menu()
	await tick(2)
	check(gm._lights_enabled, "Title/return_to_menu did not reset lights to ON")
	# Help pauses an active flight and closing resumes it.
	gm.start_mission()
	await tick(2)
	menu.show_controls(true)
	await process_frame
	check(menu.get_node("ControlsPanel").visible and gm.is_paused, "Help did not pause the active flight")
	menu.show_controls(false)
	await process_frame
	check(not menu.get_node("ControlsPanel").visible and not gm.is_paused, "Closing Help did not resume the flight")
	menu.show_controls(true)
	await process_frame
	await _send_key(KEY_ESCAPE)
	check(not menu.get_node("ControlsPanel").visible and not gm.is_paused, "Esc did not close Help and resume")
	gm.return_to_menu()
	await tick(2)
	# Music slider audible, mute works, setting persists.
	await create_timer(0.9).timeout
	check(audio.is_music_playing("title"), "Title music is not playing")
	var title_player: AudioStreamPlayer = audio.get_music_player("title")
	check(title_player != null and title_player.volume_db > -60.0, "Title music player silent: %s" % (str(title_player.volume_db) if title_player != null else "null"))
	var music_bus := AudioServer.get_bus_index("Music")
	check(music_bus >= 0 and not AudioServer.is_bus_mute(music_bus), "Music bus missing or muted")
	var db_before := audio.bus_volume_db_for("Music")
	check(db_before > -30.0, "Music bus too quiet: %.2f dB" % db_before)
	menu.slider_music.value = 30.0
	await process_frame
	check(absf(audio.music_volume - 0.3) < 0.01, "Music slider did not change music volume: %.3f" % audio.music_volume)
	check(absf(float(SettingsStore.get_value("music", 0.0)) - 30.0) < 0.01, "Music slider did not persist to settings")
	check(audio.bus_volume_db_for("Music") < db_before - 1.0, "Music slider did not lower the Music bus")
	menu.check_mute.button_pressed = true
	await process_frame
	check(audio.is_muted and AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "Mute did not mute Master")
	menu.check_mute.button_pressed = false
	await process_frame
	check(not audio.is_muted and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "Unmute did not restore Master")
	SettingsStore.save_settings()
	SettingsStore.reload()
	check(absf(float(SettingsStore.get_value("music", 0.0)) - 30.0) < 0.01, "Music setting did not persist across reload")
	menu.slider_music.value = 70.0
	SettingsStore.save_settings()

	# ================================================================ 11. M6: results freeze mission, hidden controls inert
	section("11_M6_results_freeze")
	gm.start_mission()
	await tick(3)
	var stack11: FlightController = gm.current_stack
	stack11.cmd_pitch = 0.5
	stack11.cmd_yaw = -0.5
	Input.action_press("pitch_up")
	sm.current_state = StagingManagerScript.MissionState.MISSION_COMPLETE
	gm._on_mission_concluded(false, {
		"elapsed_time": 20.0,
		"booster_fuel": 500000.0,
		"ship_fuel": 0.0,
		"fuel": 500000.0,
		"cause": "IGNITION_FAILED",
		"stage": "Stack",
		"stack_failure": true,
		"booster_success": false,
		"ship_success": false,
	})
	await process_frame
	await process_frame
	check(gm.results_active and not gm.is_game_active and paused, "Results did not freeze/pause the mission")
	check(menu.get_node("ResultsScreen").visible, "Results screen not visible")
	check(is_zero_approx(stack11.cmd_pitch) and is_zero_approx(stack11.cmd_yaw), "Steering commands not released on results")
	check(not Input.is_action_pressed("pitch_up"), "Held input not released on results")
	check(not hud.visible, "HUD still visible behind results")
	check(not tc.visible, "Touch layer still visible behind results")
	var pos_before := stack11.global_position
	var elapsed_before := sm.mission_elapsed_time
	var cam_before: int = int(gm.camera_controller.current_mode)
	var auto_before: bool = stack11.is_autopilot
	var engine_before: bool = stack11.engine_ignited
	for i in 10:
		await process_frame
	check(stack11.global_position == pos_before, "Simulation moved while results were visible")
	check(is_equal_approx(sm.mission_elapsed_time, elapsed_before), "Mission clock advanced while results were visible")
	for key in [KEY_G, KEY_V, KEY_C, KEY_SPACE, KEY_R, KEY_ENTER]:
		await _send_key(key)
	check(gm.selected_vehicle == stack11, "V switched vehicle behind results")
	check(int(gm.camera_controller.current_mode) == cam_before, "C changed camera behind results")
	check(stack11.is_autopilot == auto_before, "G toggled autopilot behind results")
	check(stack11.engine_ignited == engine_before, "Space changed engine behind results")
	check(not gm.is_game_active and menu.get_node("ResultsScreen").visible, "R/Enter restarted or hid results")
	check(sm.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE, "Mission state changed behind results")
	_touch_at(tc, (tc.get_control("BtnMore") as Control).get_global_rect().get_center(), 21)
	await process_frame
	check(not tc.drawer_open, "Hidden touch controls responded behind results")
	menu.btn_restart_results.pressed.emit()
	await process_frame
	await process_frame
	check(not menu.get_node("ResultsScreen").visible and not gm.results_active and not paused, "Restart from results did not clear results state")
	check(gm.is_game_active and hud.visible, "Restart from results did not restore the mission/HUD")
	gm.return_to_menu()
	await tick(3)

	# ================================================================ 12. C1 + m10: manual descent reaches SAFE_TOUCHDOWN
	section("12_C1_manual_touchdown")
	var deck: Vector3 = gm.platform_a.get_deck_target_position()
	audio._reset_stats()
	var manual_booster: FlightController = load("res://scenes/booster.tscn").instantiate() as FlightController
	manual_booster.freeze = false
	manual_booster.configure_mass_model(70.0)
	manual_booster.configure_visual_design("stainless", "starship_nose", "grid_fins")
	manual_booster.position = deck + Vector3(0.0, 0.6, 0.0)
	manual_booster.is_autopilot = false
	manual_booster.has_flown = true
	manual_booster.recovery_target = deck
	gm.world_node.add_child(manual_booster)
	manual_booster.linear_velocity = Vector3(0.0, -1.0, 0.0)
	var guide12 := GuidanceBoosterScript.new()
	guide12.name = "GuidanceBooster"
	manual_booster.add_child(guide12)
	guide12.setup(manual_booster, deck)
	guide12.apply_mission_params({})
	var frames12 := 0
	while manual_booster.recovery_result == "" and frames12 < 400:
		await physics_frame
		frames12 += 1
	check(manual_booster.recovery_result == "SAFE_TOUCHDOWN", "Manual descent did not reach SAFE_TOUCHDOWN: '%s' after %d frames" % [manual_booster.recovery_result, frames12])
	check(manual_booster.legs_deployed, "Manual descent did not auto-deploy legs")
	check(guide12.current_phase == GuidanceBoosterScript.Phase.LANDED_SUCCESS, "Guidance did not reach LANDED_SUCCESS in manual flight: %d" % int(guide12.current_phase))
	check(audio.get_play_count("legs.deploy") == 1, "Legs deploy event must fire once, got %d" % audio.get_play_count("legs.deploy"))
	manual_booster.queue_free()
	await process_frame
	# m10: losing the last fuel during the 0.75 s touchdown settle must not fail.
	audio._reset_stats()
	var settle_booster: FlightController = load("res://scenes/booster.tscn").instantiate() as FlightController
	settle_booster.freeze = false
	settle_booster.configure_mass_model(70.0)
	settle_booster.configure_visual_design("stainless", "starship_nose", "grid_fins")
	settle_booster.position = deck + Vector3(0.0, 0.6, 0.0)
	settle_booster.is_autopilot = false
	settle_booster.has_flown = true
	settle_booster.recovery_target = deck
	gm.world_node.add_child(settle_booster)
	settle_booster.linear_velocity = Vector3(0.0, -1.0, 0.0)
	var guide13 := GuidanceBoosterScript.new()
	guide13.name = "GuidanceBooster"
	settle_booster.add_child(guide13)
	guide13.setup(settle_booster, deck)
	guide13.apply_mission_params({})
	var zeroed := false
	var frames13 := 0
	while settle_booster.recovery_result == "" and frames13 < 400:
		await physics_frame
		frames13 += 1
		if not zeroed and settle_booster.contact_time > 0.0:
			zeroed = true
			settle_booster.propellant_mass = 0.0
	check(zeroed, "Settle test never reached contact")
	check(settle_booster.recovery_result == "SAFE_TOUCHDOWN", "Zero fuel during settle failed the landed vehicle: '%s'" % settle_booster.recovery_result)
	check(guide13.current_phase == GuidanceBoosterScript.Phase.LANDED_SUCCESS, "Guidance failed during zero-fuel settle: %d" % int(guide13.current_phase))
	settle_booster.queue_free()
	await process_frame

	# ================================================================ m8: engine rig stops on pause/conclusion/title
	section("m8_engine_rig_stop")
	var rig = audio.get_engine_rig()
	check(rig != null, "Engine rig missing")
	if rig != null:
		gm.start_mission()
		await tick(3)
		var stack8: FlightController = gm.current_stack
		stack8.propellant_mass = 500000.0
		stack8.current_throttle = 1.0
		stack8.engine_ignited = true
		stack8.target_throttle = 1.0
		for i in 4:
			audio.update_engine(stack8, true, false)
			await process_frame
		# Round 46: headless stays silent, so the rig is audible (logical state)
		# but starts no player. A real audio driver still expects playing layers.
		if DisplayServer.get_name() == "headless":
			check(rig.is_audible() and rig.playing_count() == 0, "Headless engine rig must stay silent but active (audible=%s playing=%d)" % [str(rig.is_audible()), rig.playing_count()])
		else:
			check(rig.playing_count() > 0, "Engine rig did not start")
		gm.toggle_pause()
		await create_timer(0.4).timeout
		check(rig.is_paused() and rig.playing_count() == 0, "Pause did not stop the engine rig (paused=%s playing=%d)" % [str(rig.is_paused()), rig.playing_count()])
		gm.toggle_pause()
		for i in 4:
			audio.update_engine(stack8, true, false)
			await process_frame
		if DisplayServer.get_name() == "headless":
			check(rig.is_audible() and rig.playing_count() == 0, "Headless engine rig must resume silently (audible=%s playing=%d)" % [str(rig.is_audible()), rig.playing_count()])
		else:
			check(rig.playing_count() > 0, "Engine rig did not resume after pause")
		gm._on_mission_concluded(false, {"elapsed_time": 20.0, "booster_fuel": 500000.0, "ship_fuel": 0.0, "fuel": 500000.0, "cause": "IGNITION_FAILED", "stage": "Stack", "stack_failure": true, "booster_success": false, "ship_success": false})
		await create_timer(0.4).timeout
		check(rig.playing_count() == 0, "Mission conclusion did not stop the engine rig (playing=%d)" % rig.playing_count())
		gm.return_to_menu()
		await tick(3)
		check(rig.playing_count() == 0, "return_to_menu left the engine rig playing")
		# return_to_menu directly from a running engine.
		gm.start_mission()
		await tick(3)
		var stack8b: FlightController = gm.current_stack
		stack8b.propellant_mass = 500000.0
		stack8b.current_throttle = 1.0
		stack8b.engine_ignited = true
		stack8b.target_throttle = 1.0
		for i in 4:
			audio.update_engine(stack8b, true, false)
			await process_frame
		if DisplayServer.get_name() == "headless":
			check(rig.is_audible() and rig.playing_count() == 0, "Headless engine rig must start silently before return_to_menu")
		else:
			check(rig.playing_count() > 0, "Engine rig did not start before return_to_menu")
		gm.return_to_menu()
		await create_timer(0.4).timeout
		check(rig.playing_count() == 0, "return_to_menu did not stop the engine rig (playing=%d)" % rig.playing_count())
		check(audio.get_music_requested_scene() == "title", "return_to_menu did not request title music")

	# ================================================================ m9: replay hints text resets
	section("m9_replay_hints")
	gm.start_mission()
	await tick(2)
	gm.toggle_pause()
	await process_frame
	menu._refresh_settings_ui()
	check(menu.btn_replay_hints.text == "REPLAY FIRST-FLIGHT HINTS", "Replay hints initial text wrong: " + menu.btn_replay_hints.text)
	check(not bool(menu.btn_replay_hints.get_meta("hints_reset", true)), "Replay hints meta should start false")
	menu._on_replay_hints_pressed()
	check(menu.btn_replay_hints.text == "HINTS WILL REPLAY THIS FLIGHT", "Replay hints pressed text wrong: " + menu.btn_replay_hints.text)
	check(bool(menu.btn_replay_hints.get_meta("hints_reset", false)), "Replay hints pressed meta wrong")
	gm.toggle_pause()
	await process_frame
	gm.toggle_pause()
	await process_frame
	check(menu.btn_replay_hints.text == "REPLAY FIRST-FLIGHT HINTS", "Replay hints text stayed stale after reopening Pause: " + menu.btn_replay_hints.text)
	check(not bool(menu.btn_replay_hints.get_meta("hints_reset", true)), "Replay hints meta stayed stale after reopening Pause")
	gm.toggle_pause()
	await process_frame
	gm.return_to_menu()
	await tick(3)

	_finish(main)

func _finish(main: Node) -> void:
	ProfileScript.reset_profile()
	SettingsStore.delete_file()
	SettingsStore.reload()
	AtmosphereScript.reset_to_earth()
	if paused:
		paused = false
	if is_instance_valid(main):
		main.queue_free()
	await process_frame
	await tick(2)
	var failed_sections: Array = []
	for id in section_ok.keys():
		if not bool(section_ok[id]):
			failed_sections.append(id)
	print("QA_ROUND4B_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures.size(), " sections=", section_ok.size(), " failed_sections=", failed_sections)
	if not failures.is_empty():
		print("QA_ROUND4B_FAILURES ", failures)
	quit(0 if failures.is_empty() else 1)
