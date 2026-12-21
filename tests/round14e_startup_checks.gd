extends SceneTree
## Round 14e checks: title Enter uses staged loader, launch loader reports real
## step labels/progress, null-main boot failure reaches the error screen, title
## backdrop pause hook, cloud/title assets in BOOT_RESOURCES, CloudOverlay dry
## redraw skip, and protected files unchanged.
## Run: godot --headless --path . --fixed-fps 60 --script tests/round14e_startup_checks.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const BootScript = preload("res://scripts/boot_controller.gd")
const LoadingScreenScript = preload("res://scripts/loading_screen.gd")
const LoadingRunnerScript = preload("res://scripts/loading_runner.gd")
const CloudOverlayScript = preload("res://scripts/cloud_overlay.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")

const PROTECTED_HASHES := {
	"scripts/rocket_math.gd": "892e0ce6bf7cc1239efddc24f76a65f488eb212c2af5f02a331276ddb14383f4",
	"scripts/combo_table.gd": "491d747c854f9009564a3744eac3957a9036461d4ffb91cc848dd19ad97016d4",
	"scripts/rocket_design.gd": "0e36d1a83c76ac507bf2b8c0e4c717942ba09f337eec8d84b53baec8a3969e2e",
	"scripts/mission_defs.gd": "7a6398a5b75ef663fb959a9446eb891e5dad3836bcbe47d5e1e16912c98654c9",
	"scripts/campaign_ladder.gd": "491323f38ffefbce02d071cfa2e510a64b6082c2dbfb34808d35ac4b07ad37e1",
	"scripts/save_store.gd": "01b888896057ad991896e3574822753cf9d908df17dd80dc330064dc9b110586",
}
const REQUIRED_BOOT_RESOURCES := [
	"res://assets/cloud_deck.gdshader",
	"res://assets/cloud_deck_low.gdshader",
	"res://assets/clouds/puff_atlas.webp",
	"res://assets/clouds/puff_atlas_half.webp",
	"res://assets/title_atmosphere.gdshader",
	"res://assets/title_sun_halo.gdshader",
	"res://shaders/planet_surface.gdshader",
	"res://shaders/planet_ring.gdshader",
	"res://assets/planets/earth_albedo.webp",
	"res://assets/planets/earth_detail.webp",
	"res://assets/planets/earth_night.webp",
	"res://assets/ui/planet_portraits.webp",
]

var failures: Array[String] = []
var checks_run: int = 0
var _boot: Node = null
var _main: Node = null


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error("R14E_CHECK: " + message)
	return ok


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _sha256_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()


func _reset_state() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(false)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)


func _section_protected() -> void:
	for path in PROTECTED_HASHES.keys():
		var got := _sha256_file("res://" + str(path))
		check(got == str(PROTECTED_HASHES[path]), "Protected file hash changed: %s got %s" % [str(path), got])
	check(MissionDefsScript.get_defs().size() == 37, "MissionDefs must stay 37")
	check(RocketDesignScript.presets().size() == 9, "RocketDesign presets must stay 9")
	check(CampaignLadderScript.STEPS.size() == 15, "Campaign ladder must stay 15 steps")
	check(SaveStoreScript.VERSION == 3, "SaveStore VERSION must stay 3, got %d" % SaveStoreScript.VERSION)
	check(SettingsStoreScript.VERSION == 1, "Settings version must stay 1")


func _section_assets() -> void:
	var res: Array = BootScript.BOOT_RESOURCES
	for p in REQUIRED_BOOT_RESOURCES:
		check(res.has(p), "BOOT_RESOURCES missing " + str(p))
		check(ResourceLoader.exists(str(p)), "Asset file missing: " + str(p))
	var title_src := FileAccess.get_file_as_string("res://scripts/title_scene.gd")
	check(not title_src.contains("Shader.new()"), "title_scene.gd still has inline Shader.new()")
	check(not title_src.contains("res://assets/title_earth.gdshader"), "title_scene.gd must use planet_visual, not title_earth.gdshader")
	check(title_src.contains("res://scripts/planet_visual.gd"), "title_scene.gd does not use planet_visual.gd")
	check(title_src.contains("res://assets/title_atmosphere.gdshader"), "title_scene.gd does not load title_atmosphere.gdshader")
	check(title_src.contains("res://assets/title_sun_halo.gdshader"), "title_scene.gd does not load title_sun_halo.gdshader")


func _section_overlay_redraw() -> void:
	var ov := CloudOverlayScript.new()
	get_root().add_child(ov)
	await _frames(1)
	ov.set_visual_state(0.0, 0.0, 0.0, 0.0, 0, QualityTierScript.Tier.HIGH, false, 0.0)
	check(not ov._has_live_visuals(), "Dry overlay must report no live visuals")
	ov.set_visual_state(0.0, 0.0, 0.0, 0.0, 0, QualityTierScript.Tier.HIGH, false, 0.0)
	ov.set_visual_state(0.3, 0.0, 0.0, 0.0, 0, QualityTierScript.Tier.HIGH, false, 0.0)
	check(ov._has_live_visuals(), "Whiteout overlay must report live visuals")
	ov.queue_free()
	await _frames(1)


func _wait_boot(boot, max_sec: float = 120.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not boot.boot_ok and not (boot.screen != null and boot.screen.error_active):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > max_sec:
			return false
		await process_frame
	return true


func _section_launch_and_title() -> void:
	_reset_state()
	_main = _boot.main_node
	var menu = _main.get_node("UI/Menu")
	var gm = _main.get_node("GameManager")
	var title = menu.get_node("TitleScene")
	check(title.has_method("set_active_backdrop_paused"), "TitleScene missing set_active_backdrop_paused")
	if title.has_method("set_active_backdrop_paused"):
		title.set_active(true)
		await _frames(1)
		check(title._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Title viewport must update when active")
		title.set_active_backdrop_paused(true)
		check(title.is_active_backdrop_paused(), "Title pause hook did not set paused")
		check(title._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Paused title viewport must stop updating")
		check(title.visible, "Pausing title backdrop must not hide the title")
		title.set_active_backdrop_paused(false)
		check(not title.is_active_backdrop_paused(), "Title pause hook did not clear paused")
		check(title._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Resumed title viewport must update again")
	# Shader resources actually assigned to title materials.
	var earth := title.find_child("EarthLimb", true, false) as MeshInstance3D
	var atmo := title.find_child("EarthAtmosphere", true, false) as MeshInstance3D
	var halo := title.find_child("SunHalo", true, false) as MeshInstance3D
	check(earth != null and (earth.material_override as ShaderMaterial).shader == load("res://shaders/planet_surface.gdshader"), "Title Earth must use planet_surface.gdshader via planet_visual")
	check(atmo != null and (atmo.material_override as ShaderMaterial).shader == load("res://assets/title_atmosphere.gdshader"), "Title atmosphere must use title_atmosphere.gdshader")
	check(halo != null and (halo.material_override as ShaderMaterial).shader == load("res://assets/title_sun_halo.gdshader"), "Title sun halo must use title_sun_halo.gdshader")
	# Title visible trace must come after title_view completed.
	var trace = load("res://scripts/loading_trace.gd")
	var events: Array = []
	for e in trace.events:
		events.append(str((e as Dictionary).get("event", "")))
	check(events.has("title_visible"), "trace missing title_visible")
	check(events.find("title_view") < events.find("title_visible") or events.has("step_done"), "title visible before title view build")
	check(_boot.screen != null and not _boot.screen.visible, "Loading screen still visible after boot")
	# Round 31: startup substep marks and lazy hidden screens at staged boot.
	var snap: Dictionary = trace.snapshot()
	var marks := {}
	for e in snap.get("events", []):
		var ed: Dictionary = e
		marks[str(ed.get("event", ""))] = ed.get("data", {})
	for key in ["main_scene_instantiate", "boot_prepare", "boot_prepare_pad", "boot_settings", "boot_shell", "boot_screens", "title_build", "title_show", "title_frame_wait", "boot_title_only_screens", "main_scene_load"]:
		check(marks.has(key), "startup trace missing substep mark: " + key)
		if marks.has(key) and key != "main_scene_load":
			var md: Dictionary = marks[key]
			check(md.has("ms") and float(md.get("ms", -1.0)) >= 0.0, "startup substep mark has no measured ms: " + key)
	check(menu._mission_control == null and menu._campaign_view == null, "staged boot defers hidden Mission Control and Campaign")
	check(menu._r21_mc == null and menu._r22_campaign == null, "staged boot defers hidden R21 Mission Control and R22 Campaign")
	check(menu._r13 != null and menu._r13.res.is_empty(), "staged boot defers Results screen build")

	# Valid Earth default mission so the staged launch passes all gates.
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	ProgressionScript.sync_profile()
	gm.select_mission("earth_coastal_01")
	gm.set_rocket_design(RocketDesignScript.default_design())
	menu.clear_launch_blocked()
	await _frames(3)
	check(gm.can_launch_selected(), "valid Earth default is blocked: " + str(gm.get_launch_block_reason()))
	menu.show_title(true)
	await _frames(2)
	# Enter on the title must take the staged loader path, not sync start_mission.
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	check(ev.is_action_pressed("launch"), "Enter event is not the launch action")
	var launch_click_before := 0
	for e in trace.events:
		if str((e as Dictionary).get("event", "")) == "launch_click":
			launch_click_before += 1
	gm._input(ev)
	await _frames(2)
	# Round 48/49: Enter opens the 2D Hangar and Flight Check replaces the Launch Sheet.
	var ent_h2d = menu.get("_hangar_2d")
	check(ent_h2d != null and is_instance_valid(ent_h2d) and ent_h2d.visible, "Enter on title opens the 2D Hangar (BUILD ROCKET)")
	if ent_h2d != null:
		var ent_design = null
		for preset in RocketDesignScript.presets():
			if str(preset.design_name) == "Orbit Runner":
				ent_design = RocketDesignScript.from_dict(preset.to_dict())
				break
		if ent_design == null:
			ent_design = RocketDesignScript.default_design()
		ent_h2d.load_design(ent_design, "earth")
		await _frames(2)
		ent_h2d._on_action_pressed()
		await _frames(2)
	check(ent_h2d != null and ent_h2d.flight_sheet != null and ent_h2d.flight_sheet.visible, "Enter flow: Flight Check opens from the 2D Hangar")
	check(menu._launch_screen == null and not gm.is_game_active, "Flight Check opens no loader or flight before its Launch button")
	if ent_h2d != null and ent_h2d.flight_sheet.visible:
		ent_h2d._on_launch_pressed()
	for i in 30:
		if menu._launch_screen != null:
			break
		await process_frame
	check(menu._launch_screen != null, "Enter launch did not open the staged launch loader")
	check(not gm.is_game_active, "Enter launch started gameplay synchronously")
	var seen_labels: Array = []
	var seen_percents: Array = []
	var t0 := Time.get_ticks_msec()
	while not gm.is_game_active or menu._launch_screen != null:
		if is_instance_valid(menu._launch_screen):
			var lbl := str(menu._launch_screen.status_text)
			var pct: int = int(menu._launch_screen.get_percent())
			if not seen_labels.has(lbl):
				seen_labels.append(lbl)
			if not seen_percents.has(pct):
				seen_percents.append(pct)
		if Time.get_ticks_msec() - t0 > 10000:
			break
		await process_frame
	check(seen_labels.size() >= 2, "Launch loader reported fewer than 2 step labels: " + str(seen_labels))
	check(seen_percents.size() >= 2, "Launch loader reported fewer than 2 progress states: " + str(seen_percents))
	check(seen_labels.has("Preparing launch"), "Launch loader missing step label 'Preparing launch': " + str(seen_labels))
	check(seen_labels.has("Assembling rocket"), "Launch loader missing step label 'Assembling rocket': " + str(seen_labels))
	check(gm.is_game_active, "Enter launch did not reach active flight")
	check(menu._launch_screen == null, "Enter launch loader did not close")
	await _frames(3)
	var launch_events: Array = []
	for e in trace.events:
		launch_events.append(str((e as Dictionary).get("event", "")))
	var launch_click_after := launch_events.count("launch_click")
	check(launch_click_after == launch_click_before + 1, "Enter launch did not record one staged launch_click")
	check(launch_events.has("mission_ready") and launch_events.has("flight_first_frame"), "Enter launch missing staged trace marks")
	check(launch_events.find("launch_click") < launch_events.find("mission_ready"), "mission_ready before launch_click")
	# Sync API stays for direct callers and tests.
	gm.return_to_menu()
	await _frames(3)
	var sync_ok: bool = gm.start_mission()
	check(sync_ok and gm.is_game_active, "synchronous start_mission() changed behavior")
	gm.return_to_menu()
	await _frames(2)
	# Round 31: first open builds the hidden screens on demand.
	menu.show_title(true)
	await _frames(2)
	menu._open_campaign("earth_coastal_01")
	await _frames(4)
	check(menu._mission_control != null and menu._campaign_view != null, "first open builds Mission Control and Campaign")
	check(menu._r21_mc != null and menu._r22_campaign != null, "first open builds R21 Mission Control and R22 Campaign")
	check(menu.is_campaign_open(), "Campaign opens after lazy build")
	menu.show_title(true)
	await _frames(2)


func _section_null_main() -> void:
	var boot2 = BootScript.new()
	boot2.auto_start = false
	boot2.name = "NullMainBootProbe"
	get_root().add_child(boot2)
	await _frames(1)
	boot2.main_scene_path = "res://scenes/round14e_missing_main.tscn"
	boot2._start_launch_site()
	var res: Dictionary = boot2._poll_launch_site()
	check(bool(res.get("done", false)), "null-main poll did not finish")
	check(not bool(res.get("ok", true)), "null-main must return ok=false")
	var detail := str(res.get("detail", ""))
	check(detail.contains("main.tscn did not load"), "null-main detail missing real reason: " + detail)
	check(boot2.main_node == null, "null-main left a main node")
	# Existing error screen gets the real reason through the runner.
	var scr = LoadingScreenScript.new()
	get_root().add_child(scr)
	scr.size = Vector2(844, 390)
	scr.present()
	var jobs: Array = boot2._build_jobs()
	var site_job: Dictionary = jobs[4]
	var runner = LoadingRunnerScript.new()
	get_root().add_child(runner)
	runner.setup(scr, [site_job], 5.0, false, false)
	var result: Array = [-1]
	runner.finished.connect(func(ok: bool) -> void: result[0] = 1 if ok else 0)
	runner.start()
	await _frames(4)
	check(result[0] == 0, "null-main boot job did not fail the runner")
	check(scr.error_active, "null-main did not show the error screen")
	check(scr.error_step == "Building launch site", "null-main error step wrong: " + str(scr.error_step))
	check(scr.error_detail.contains("main.tscn did not load"), "null-main error screen missing reason: " + str(scr.error_detail))
	runner.queue_free()
	scr.queue_free()
	boot2.queue_free()
	await _frames(1)


func run() -> void:
	_section_protected()
	_section_assets()
	await _section_overlay_redraw()
	_reset_state()
	var boot_scene = load("res://scenes/boot.tscn")
	check(boot_scene != null, "boot.tscn did not load")
	if boot_scene != null:
		_boot = boot_scene.instantiate()
		_boot.auto_start = false
		_boot.trace_path = "user://round14e_startup_checks_trace.json"
		get_root().add_child(_boot)
		await _frames(1)
		_boot._start_boot()
		var finished := await _wait_boot(_boot)
		check(finished, "boot did not finish within time")
		check(_boot.boot_ok, "boot reported failure: " + str(_boot.screen.error_step) + " " + str(_boot.screen.error_detail))
		if _boot.boot_ok:
			await _section_launch_and_title()
		await _section_null_main()
	if _boot != null and is_instance_valid(_boot):
		if _boot.main_node != null and is_instance_valid(_boot.main_node):
			_boot.main_node.queue_free()
		_boot.queue_free()
	await _frames(2)
	print("ROUND14E_STARTUP_CHECKS checks=%d failures=%d" % [checks_run, failures.size()])
	if failures.is_empty():
		print("ROUND14E_STARTUP_CHECKS PASS")
	else:
		print("ROUND14E_STARTUP_CHECKS FAIL")
		for f in failures.slice(0, 60):
			print("  FAIL: " + str(f))
	quit(0 if failures.is_empty() else 1)
