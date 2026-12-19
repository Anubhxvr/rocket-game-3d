extends SceneTree
## Round 23 perf LOD checks: Intel-only GPU gate, viewport config, adaptive
## down-only steps, ground altitude LOD tokens, plume LOD thresholds, shell
## rules, hidden deck skip, globe coverage handoff, HUD rates and probe flag.
## Run: godot --headless --path . --fixed-fps 60 --script tests/round23_perf_lod_checks.gd

const QualityTierScript = preload("res://scripts/quality_tier.gd")
const CloudDBScript = preload("res://scripts/cloud_db.gd")
const CloudSystemScript = preload("res://scripts/cloud_system.gd")
const VehicleVisualsScript = preload("res://scripts/vehicle_visuals.gd")
const GameManagerScript = preload("res://scripts/game_manager.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")

var failures: Array[String] = []
var checks_run: int = 0
var _main: Node = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error("R23_CHECK: " + message)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func run() -> void:
	_section_gpu_gate()
	_section_adaptive()
	_section_shader_tokens()
	_section_plume_rules()
	_section_shell_rules()
	_section_globe_rules()
	_section_probe_flag()
	await _section_live()
	EntitlementsScript.clear_dev_full_game_unlocked()
	print("ROUND23_PERF_LOD_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks_run, str(failures)])
	quit(0 if failures.is_empty() else 1)

func _section_gpu_gate() -> void:
	check(QualityTierScript.gpu_path_for("macOS", "0x8086", "Intel(R) UHD Graphics 617", false) == "intel", "Intel UHD 617 on macOS must pick the Intel path")
	check(QualityTierScript.gpu_path_for("macOS", "Intel Inc.", "Intel Iris Plus", false) == "intel", "Intel vendor string on macOS must pick the Intel path")
	check(QualityTierScript.gpu_path_for("macOS", "Apple", "Apple M3", false) == "full", "Apple silicon must keep the full path")
	check(QualityTierScript.gpu_path_for("iOS", "Apple", "Apple GPU", false) == "full", "iPhone must keep the full path")
	check(QualityTierScript.gpu_path_for("Windows", "0x8086", "Intel UHD Graphics", false) == "full", "Non-macOS Intel must keep the full path")
	check(QualityTierScript.gpu_path_for("macOS", "0x8086", "Intel UHD Graphics 617", true) == "full", "Web must keep the full path")
	var intel := QualityTierScript.viewport_perf_for(QualityTierScript.Tier.HIGH, true)
	check(int(intel.msaa) == Viewport.MSAA_DISABLED, "Intel High must disable MSAA")
	check(int(intel.screen_space_aa) == Viewport.SCREEN_SPACE_AA_FXAA, "Intel High must enable FXAA")
	check(absf(float(intel.render_scale) - 0.85) < 0.0001, "Intel High 3D scale must be 0.85")
	check(int(intel.radiance) == Sky.RADIANCE_SIZE_128, "Intel High radiance must be 128")
	var full := QualityTierScript.viewport_perf_for(QualityTierScript.Tier.HIGH, false)
	check(int(full.msaa) == Viewport.MSAA_2X, "Capable High must keep MSAA 2x")
	check(int(full.screen_space_aa) == Viewport.SCREEN_SPACE_AA_DISABLED, "Capable High must keep FXAA off")
	check(absf(float(full.render_scale) - 1.0) < 0.0001, "Capable High 3D scale must be 1.0")
	check(int(full.radiance) == Sky.RADIANCE_SIZE_256, "Capable High radiance must stay 256")
	var balanced := QualityTierScript.viewport_perf_for(QualityTierScript.Tier.BALANCED, true)
	check(int(balanced.msaa) == Viewport.MSAA_DISABLED and absf(float(balanced.render_scale) - 0.75) < 0.0001, "Balanced viewport must stay 0.75/no MSAA")
	var low := QualityTierScript.viewport_perf_for(QualityTierScript.Tier.LOW, true)
	check(absf(float(low.render_scale) - 0.70) < 0.0001 and int(low.radiance) == Sky.RADIANCE_SIZE_64, "Low viewport must stay 0.70/radiance 64")
	var prof := QualityTierScript.slow_intel_profile()
	check(absf(float(prof.render_scale) - 0.85) < 0.0001 and not bool(prof.msaa) and bool(prof.fxaa), "Intel profile must be 0.85 + FXAA, no MSAA")
	check(str(prof.effects) == "full" and int(prof.tier) == QualityTierScript.Tier.HIGH, "Intel profile must keep High and all effects")

func _section_adaptive() -> void:
	check(QualityTierScript.ADAPTIVE_SCALES == [0.85, 0.78, 0.72], "Adaptive scales must be 0.85, 0.78, 0.72")
	check(QualityTierScript.next_adaptive_index(0, 3) == 0, "Adaptive must not step on 3 low samples")
	check(QualityTierScript.next_adaptive_index(0, 4) == 1, "Adaptive must step 0.85 -> 0.78 after 4 low samples")
	check(QualityTierScript.next_adaptive_index(1, 4) == 2, "Adaptive must step 0.78 -> 0.72 after 4 low samples")
	check(QualityTierScript.next_adaptive_index(2, 99) == 2, "Adaptive must never step below 0.72 or back up")
	QualityTierScript.adaptive_scale_index = 2
	QualityTierScript.adaptive_low_samples = 4
	QualityTierScript.adaptive_sample_accum = 0.7
	QualityTierScript.begin_flight(null)
	check(QualityTierScript.adaptive_scale_index == 0 and QualityTierScript.adaptive_low_samples == 0 and QualityTierScript.adaptive_sample_accum == 0.0, "begin_flight must reset adaptive scale to step 0")
	var src := FileAccess.get_file_as_string("res://scripts/quality_tier.gd")
	check(src.contains("if not slow_intel_mode or probe_mode") and src.contains("Engine.get_frames_per_second() < ADAPTIVE_LOW_FPS"), "Adaptive sample gate missing")
	check(not src.contains("adaptive_scale_index -= 1") and not src.contains("adaptive_scale_index = maxi(0, adaptive_scale_index - 1)"), "Adaptive must not step back up")

func _section_shader_tokens() -> void:
	var gsh := load("res://assets/ground.gdshader") as Shader
	check(gsh != null, "ground shader must parse")
	var gsrc := FileAccess.get_file_as_string("res://assets/ground.gdshader")
	for tok in ["uniform float perf_lod = 0.0;", "uniform float perf_altitude_m = 0.0;", "perf_altitude_m > 20000.0", "octaves = 2.0;", "perf_altitude_m > 40000.0", "high_alt_lod"]:
		check(gsrc.contains(tok), "ground shader missing LOD token: " + tok)
	var qsrc := FileAccess.get_file_as_string("res://scripts/quality_tier.gd")
	check(qsrc.contains("Environment.TONE_MAPPER_ACES"), "ACES must stay on every tier")
	check(qsrc.contains("gmat.set_shader_parameter(\"perf_lod\", 1.0 if weak_high else 0.0)"), "perf_lod must be gated to weak High only")

func _section_plume_rules() -> void:
	var H := QualityTierScript.Tier.HIGH
	check(not VehicleVisualsScript.plume_lod_for(3000.0, false, true, H), "Weak High must not enter plume LOD at 3.0 km")
	check(VehicleVisualsScript.plume_lod_for(3201.0, false, true, H), "Weak High must enter plume LOD above 3.2 km")
	check(VehicleVisualsScript.plume_lod_for(3001.0, true, true, H), "Plume LOD must hold with hysteresis at 3.1 km")
	check(not VehicleVisualsScript.plume_lod_for(2999.0, true, true, H), "Plume LOD must exit below 3.0 km")
	check(not VehicleVisualsScript.plume_lod_for(34000.0, false, false, H), "Capable High must never use plume LOD")
	check(not VehicleVisualsScript.plume_lod_for(34000.0, false, true, QualityTierScript.Tier.BALANCED), "Balanced must not use High plume LOD")
	var vsrc := FileAccess.get_file_as_string("res://scripts/vehicle_visuals.gd")
	check(vsrc.contains("and visual_on and not plume_lod"), "Plume LOD must hide per-engine cones")
	check(vsrc.contains("_plume_set(plume_cache"), "Plume uniforms must use change cache")
	check(vsrc.contains("if inner != null:") and vsrc.contains("shock.visible = visual_on and bool(body.plume_high_detail)"), "Cluster, inner and shock path must stay")

func _section_shell_rules() -> void:
	var H := QualityTierScript.Tier.HIGH
	var r34 := CloudDBScript.shell_rules(H, "earth", 34000.0, true)
	check(int(r34.shells) == 1 and not bool(r34.detail), "Weak High Earth at 34 km must use 1 shell, no detail")
	check(int(CloudDBScript.shell_rules(H, "earth", 64999.0, true).shells) == 1, "Weak High Earth below 65 km must use 1 shell")
	var r70 := CloudDBScript.shell_rules(H, "earth", 65000.0, true)
	check(int(r70.shells) == 2 and bool(r70.detail), "Weak High Earth at 65 km must restore 2 shells and detail")
	var stock := CloudDBScript.shell_rules(H, "earth", 34000.0, false)
	check(int(stock.shells) == 2 and bool(stock.detail), "Capable High Earth must keep 2 shells and detail at 34 km")
	check(int(CloudDBScript.shell_rules(H, "jupiter", 70000.0, true).shells) == 1, "Weak High non-Earth must stay at 1 shell")
	check(not bool(CloudDBScript.shell_rules(H, "mars", 70000.0, true).detail), "Weak High non-Earth must keep detail off")
	check(int(CloudDBScript.shell_rules(QualityTierScript.Tier.BALANCED, "earth", 34000.0, false).shells) == 2, "Balanced Earth must keep 2 shells")
	check(int(CloudDBScript.WEAK_SECOND_SHELL_ALT_M) == 65000, "Shell return altitude must be 65 km")

func _section_globe_rules() -> void:
	var R := 6371000.0
	check(GameManagerScript.globe_covered_by_ground(R, 240.0, 1.25 * sqrt(2.0 * R * 240.0 + 240.0 * 240.0)), "Globe must hide at 240 m when ground covers the horizon")
	check(GameManagerScript.globe_covered_by_ground(R, 34000.0, 1.25 * sqrt(2.0 * R * 34000.0 + 34000.0 * 34000.0)), "Globe must hide at 34 km when ground covers the horizon")
	var h34 := sqrt(2.0 * R * 34000.0 + 34000.0 * 34000.0)
	check(GameManagerScript.globe_covered_by_ground(R, 34000.0, 1.05 * h34), "Globe must hide with a 5% ground margin")
	check(not GameManagerScript.globe_covered_by_ground(R, 34000.0, 1.03 * h34), "Globe must show inside the 4% handoff margin")
	check(not GameManagerScript.globe_covered_by_ground(R, 34000.0, h34), "Globe must show when ground stops at the horizon")
	check(not GameManagerScript.globe_covered_by_ground(R, 0.0, 0.0), "No ground must leave the globe visible")
	check(not GameManagerScript.globe_covered_by_ground(0.0, 0.0, 100000.0), "Zero planet radius must leave the globe visible")
	var pv := FileAccess.get_file_as_string("res://scripts/planet_visual.gd")
	check(pv.contains("func set_globe_visible"), "PlanetVisual must expose globe-only visibility")
	var gm := FileAccess.get_file_as_string("res://scripts/game_manager.gd")
	check(gm.contains("GLOBE_COVER_MARGIN := 1.04") and gm.contains("_update_planet_globe_coverage()"), "GameManager must apply globe coverage with handoff margin")

func _section_probe_flag() -> void:
	check(not QualityTierScript.probe_requested(PackedStringArray([])), "Probe must be off with no args")
	check(not QualityTierScript.probe_requested(PackedStringArray(["--headless", "--fixed-fps", "60"])), "Probe must be off for normal args")
	check(QualityTierScript.probe_requested(PackedStringArray(["--probe=1"])), "Probe must turn on for --probe=1")
	check(QualityTierScript.probe_requested(PackedStringArray(["--probe=1,alt=240"])), "Probe must accept value form")
	check(not QualityTierScript.probe_requested(PackedStringArray(["--probe=11"])), "Probe must not match --probe=11")
	var bsrc := FileAccess.get_file_as_string("res://scripts/boot_controller.gd")
	check(bsrc.contains("if QualityTier.is_probe_requested():") and bsrc.contains("load(\"res://scripts/perf_probe.gd\")"), "Boot must load probe only behind the flag")
	var psrc := FileAccess.get_file_as_string("res://scripts/perf_probe.gd")
	for tok in ["\"sky\"", "\"ground\"", "\"shells\"", "\"decks\"", "\"plume\"", "\"ui\"", "\"globe\"", "\"msaa_off\"", "\"scale_0.8\"", "\"scale_0.7\"", "\"freeze\"", "QualityTier.probe_mode = true"]:
		check(psrc.contains(tok), "Probe missing option: " + tok)

func _section_live() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	SettingsStoreScript.load_settings(true)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _frames(4)
	var gm: Node = _main.get_node("GameManager")
	var vp: Viewport = _main.get_viewport()
	var env_node := _main.get_node("WorldEnvironment") as WorldEnvironment
	var sky := env_node.environment.sky
	check(_main.find_child("PerfProbe", true, false) == null, "Normal main scene must not contain a probe node")
	# Capable GPU path (this Linux VM) stays full High; ACES everywhere.
	QualityTierScript.apply(QualityTierScript.Tier.HIGH, _main, _main.get_node("UI/Menu"))
	check(vp.msaa_3d == Viewport.MSAA_2X and vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED, "Non-Intel High must keep MSAA 2x and no FXAA")
	check(absf(vp.scaling_3d_scale - 1.0) < 0.0001 and sky.radiance_size == Sky.RADIANCE_SIZE_256, "Non-Intel High must keep 1.0 scale and 256 radiance")
	check(env_node.environment.tonemap_mode == Environment.TONE_MAPPER_ACES, "High must keep ACES")
	QualityTierScript.apply(QualityTierScript.Tier.LOW, _main, _main.get_node("UI/Menu"))
	check(env_node.environment.tonemap_mode == Environment.TONE_MAPPER_ACES, "Low must keep ACES")
	QualityTierScript.apply(QualityTierScript.Tier.HIGH, _main, _main.get_node("UI/Menu"))
	# Ground uniform is 0 on full path and updates with altitude.
	var ground = _main.get_node("World/LaunchSite/Terrain/Ocean")
	var gmat: ShaderMaterial = ground.get_ground_material()
	check(is_zero_approx(float(gmat.get_shader_parameter("perf_lod"))), "Full GPU ground perf_lod must stay 0")
	ground.set_altitude(50000.0)
	check(absf(float(gmat.get_shader_parameter("perf_altitude_m")) - 50000.0) < 0.1, "Ground altitude LOD input must follow altitude")
	gmat.set_shader_parameter("perf_lod", 1.0)
	check(absf(float(gmat.get_shader_parameter("perf_lod")) - 1.0) < 0.001, "Ground perf_lod uniform must accept Intel High flag")
	gmat.set_shader_parameter("perf_lod", 0.0)
	# CloudSystem weak rules live.
	var cs = _main.get_node("CloudSystem")
	var earth_radius := 6371000.0
	cs.attach_planet("earth", Vector3(0.0, -earth_radius, 0.0), earth_radius)
	cs.set_tier(QualityTierScript.Tier.HIGH)
	cs.set_weak_gpu(true)
	cs.update_altitude(34000.0)
	check(int(cs.draw_call_proxy()) == 1 and is_zero_approx(float(cs.get_shell_material(0).get_shader_parameter("use_detail"))), "Weak High Earth at 34 km must draw 1 shell with detail off")
	cs.update_altitude(65000.0)
	check(int(cs.draw_call_proxy()) == 2 and is_equal_approx(float(cs.get_shell_material(0).get_shader_parameter("use_detail")), 1.0), "Weak High Earth at 65 km must draw 2 shells with detail on")
	cs.set_weak_gpu(false)
	cs.update_altitude(34000.0)
	check(int(cs.draw_call_proxy()) == 2 and is_equal_approx(float(cs.get_shell_material(0).get_shader_parameter("use_detail")), 1.0), "Full GPU Earth must keep 2 shells and detail at 34 km")
	# Cloud decks: hidden groups skip all instance writes at 34 km, update at deck altitude.
	var decks = cs.get("decks")
	decks.set_world("earth", QualityTierScript.Tier.HIGH)
	decks.skipped_group_updates = 0
	decks.update_camera(Vector3(0.0, 34000.0, 0.0), 1.0)
	check(decks.skipped_group_updates >= 3 and decks.visible_deck_group_count() == 0, "All cloud deck groups must skip updates at 34 km")
	decks.update_camera(Vector3(0.0, 1800.0, 0.0), 1.0)
	check(decks.visible_deck_group_count() >= 2 and decks.skipped_group_updates >= 4, "Deck groups must resume updates on re-entry")
	# Sky altitude throttle: small climb waits for 0.25 s; big jump is immediate.
	QualityTierScript.apply(QualityTierScript.Tier.HIGH, _main, _main.get_node("UI/Menu"))
	var sky_mat := sky.sky_material as ShaderMaterial
	gm._last_sky_altitude = -1.0e9
	gm._sky_alt_dirty = false
	gm._sky_alt_wait_s = 0.0
	gm._set_sky_altitude(1000.0)
	check(absf(float(sky_mat.get_shader_parameter("altitude")) - 1000.0) < 0.1, "First sky altitude must apply immediately")
	gm._set_sky_altitude(1100.0)
	check(absf(float(sky_mat.get_shader_parameter("altitude")) - 1000.0) < 0.1, "Small sky altitude change must wait for 4 Hz slot")
	gm._flush_sky_altitude(0.25)
	check(absf(float(sky_mat.get_shader_parameter("altitude")) - 1100.0) < 0.1, "Pending sky altitude must apply after 0.25 s")
	gm._set_sky_altitude(40000.0)
	check(absf(float(sky_mat.get_shader_parameter("altitude")) - 40000.0) < 0.1, "Big sky altitude jump must apply immediately")
	# Globe hides only when covered and returns when ground is hidden.
	gm.select_mission("earth_coastal_01")
	await _frames(2)
	gm._apply_preview_environment()
	await _frames(3)
	var globe = gm.get("planet_visual")
	check(globe != null and is_instance_valid(globe), "Flight globe must exist on High")
	if globe != null and is_instance_valid(globe):
		gm._update_planet_globe_coverage()
		check(not globe.get_sphere_node().visible, "Globe sphere must hide while ground covers the horizon")
		ground.visible = false
		gm._update_planet_globe_coverage()
		check(globe.get_sphere_node().visible, "Globe sphere must return when ground is hidden")
		ground.visible = true
		gm._update_planet_globe_coverage()
		check(not globe.get_sphere_node().visible, "Globe sphere must hide again after ground returns")
	# HUD cadence constants and source gate.
	var hsrc := FileAccess.get_file_as_string("res://scripts/hud_controller.gd")
	check(is_equal_approx(float(gm.get("hud_controller").TELEMETRY_HZ), 12.5), "HUD telemetry must be 12.5 Hz")
	check(is_equal_approx(float(gm.get("hud_controller").RADAR_HZ), 10.0), "HUD radar cadence must be 10 Hz")
	check(is_equal_approx(float(gm.get("hud_controller").ATTITUDE_HZ), 30.0), "HUD attitude cadence must be 30 Hz")
	check(hsrc.contains("if _redraw_accum >= HUD_REDRAW_INTERVAL_S:"), "HUD redraw must use the telemetry rate gate")
	_main.queue_free()
	await _frames(1)
