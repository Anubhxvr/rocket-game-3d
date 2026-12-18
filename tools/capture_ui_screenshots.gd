extends SceneTree
## Round 14 screenshot tool: 12 screens x 3 sizes (844x390, 1280x720, 1565x720)
## into docs/screenshots/round14/. On a machine with a real display/GPU renderer
## it captures PNGs; when the renderer is the headless dummy it writes NO PNGs
## and records "not captured: headless has no renderer" in the manifest.
## Run: Godot --path . --fixed-fps 60 --script tools/capture_ui_screenshots.gd
## (headless is fine: it only records the honest manifest)

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
const OUT_DIR := "res://docs/screenshots/round14"
const SCREENS := [
	"title", "mission_control", "campaign", "results",
	"tech_tree", "builder", "preflight", "hangar",
	"flight_hud", "map", "pause", "help",
]

var _main: Node = null
var _menu = null
var _gm = null


func _initialize() -> void:
	call_deferred("run")


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _reset() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	SaveStoreScript.dev_unlock_all_nodes()
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})


func _start_orbit_mission() -> void:
	if _gm == null:
		return
	if _gm.is_game_active:
		return
	var design = null
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Orbit Runner":
			design = RocketDesignScript.from_dict(preset.to_dict())
			break
	if design == null:
		for preset in RocketDesignScript.presets():
			if preset.is_complete():
				design = RocketDesignScript.from_dict(preset.to_dict())
				break
	if design == null:
		design = RocketDesignScript.default_design()
	_gm.select_mission("earth_orbit_01")
	_gm.set_rocket_design(design)
	_gm.start_mission()
	await _frames(8)
	if _menu != null:
		_menu._hide_overlays_for_flight()
	if _gm.hud_controller != null:
		_gm.hud_controller.visible = true

func _setup_screen(which: String, key: String) -> void:
	var parts := key.split("x")
	var sz := Vector2(float(parts[0]), float(parts[1]))
	get_root().content_scale_size = Vector2i(int(sz.x), int(sz.y))
	get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_root().size = Vector2i(int(sz.x), int(sz.y))
	await _frames(4)
	_menu._set_tier(QualityTier.Tier.HIGH)
	if which != "flight_hud" and which != "map" and which != "pause" and _gm != null and _gm.is_game_active:
		_gm.return_to_menu()
		await _frames(6)
	match which:
		"title":
			_menu.show_title(true)
			_menu._refresh_resume_cards()
			_menu._layout_responsive()
			await _frames(6)
		"mission_control":
			_menu.show_title(false)
			_menu._open_mission_control()
			_menu._layout_responsive()
			await _frames(6)
		"campaign":
			_menu._open_mission_control()
			_menu._open_campaign("")
			await _frames(6)
		"results":
			_menu.set_result_context({"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true}})
			_menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
			# Wait for the staged Results reveal to finish (bounded) before capture.
			var wait_frames := 0
			while _menu.is_results_sequence_active() and wait_frames < 360:
				await _frames(1)
				wait_frames += 1
			await _frames(12)
		"tech_tree":
			_menu.show_title(false)
			_menu._open_tech_tree()
			await _frames(8)
		"builder":
			_menu.show_title(false)
			_menu._open_builder("title")
			await _frames(10)
		"preflight":
			_menu._open_builder("title")
			await _frames(6)
			_menu._builder.open_preflight()
			await _frames(8)
		"hangar":
			_menu._open_builder("title")
			await _frames(6)
			_menu._builder.open_hangar()
			await _frames(10)
		"flight_hud":
			await _start_orbit_mission()
			await _frames(20)
		"map":
			await _start_orbit_mission()
			await _frames(12)
			if _gm != null and _gm.hud_controller != null:
				var hud = _gm.hud_controller
				if hud.is_orbit_map_open():
					hud.toggle_orbit_map()
					await _frames(3)
				# Open Map through the HUD toggle (hides the R14 HUD layer).
				hud.toggle_orbit_map()
			await _frames(10)
		"pause":
			await _start_orbit_mission()
			await _frames(10)
			_menu.show_pause(true)
			await _frames(8)
		"help":
			_menu.show_title(true)
			_menu.show_controls(true, "flight_landing")
			await _frames(8)


func _teardown_screen(which: String) -> void:
	match which:
		"results":
			_menu.get_node("ResultsScreen").visible = false
		"tech_tree":
			_menu._on_tech_tree_closed()
		"preflight":
			if _menu._builder != null:
				_menu._builder.close_preflight()
		"hangar":
			if _menu._builder != null:
				_menu._builder.close_hangar()
		"builder", "preflight", "hangar":
			if _menu._builder != null and _menu._builder.visible:
				_menu._builder.close_builder()
		"map":
			if _gm != null and _gm.hud_controller != null:
				if _gm.hud_controller.is_orbit_map_open():
					_gm.hud_controller.toggle_orbit_map()
				elif _gm.hud_controller.orbit_map != null:
					_gm.hud_controller.orbit_map.visible = false
		"pause":
			_menu.show_pause(false)
		"help":
			_menu.show_controls(false)
	if _gm != null and _gm.is_game_active:
		_gm.return_to_menu()
		await _frames(6)
	if _menu != null:
		_menu.show_title(true)
		_menu._layout_responsive()
	await _frames(2)


func run() -> void:
	_reset()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var renderer := DisplayServer.get_name()
	var headless: bool = renderer == "headless"
	var manifest: Dictionary = {
		"round": 14,
		"renderer": renderer,
		"status": "not captured: headless has no renderer" if headless else "captured",
		"note": "No PNGs are written on the headless dummy renderer. Run this tool on a Mac/iPhone build with real Metal rendering to capture all 12 screens at three sizes.",
		"screens": SCREENS,
		"sizes": ["844x390", "1280x720", "1565x720"],
		"shots": [],
	}
	if not headless:
		_main = load("res://scenes/main.tscn").instantiate()
		get_root().add_child(_main)
		await _frames(4)
		_menu = _main.get_node("UI/Menu")
		_gm = _main.get_node("GameManager")
		for sz in SIZES:
			var key := "%dx%d" % [int(sz.x), int(sz.y)]
			for which in SCREENS:
				await _setup_screen(str(which), key)
				await _frames(2)
				var img: Image = get_root().get_texture().get_image()
				var fname := "%s_%s.png" % [str(which), key]
				var shot_note := ""
				if str(which) == "flight_hud":
					shot_note = "mission earth_orbit_01 with Orbit Runner; HUD visible"
				elif str(which) == "map":
					shot_note = "map opened through HUD toggle_orbit_map; R14 HUD hidden"
				if img != null and not img.is_empty():
					img.save_png("res://docs/screenshots/round14/" + fname)
					manifest["shots"].append({"file": fname, "screen": str(which), "size": key, "status": "captured", "note": shot_note})
				else:
					manifest["shots"].append({"file": fname, "screen": str(which), "size": key, "status": "not captured: frame read failed", "note": shot_note})
				await _teardown_screen(str(which))
		if _main != null:
			_main.queue_free()
	else:
		for sz in SIZES:
			var key := "%dx%d" % [int(sz.x), int(sz.y)]
			for which in SCREENS:
				manifest["shots"].append({"file": "%s_%s.png" % [str(which), key], "screen": str(which), "size": key, "status": "not captured: headless has no renderer"})
	var f := FileAccess.open(OUT_DIR + "/manifest.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(manifest, "\t", true))
		f.close()
	print("ROUND14_CAPTURE ", manifest["status"], " shots=", (manifest["shots"] as Array).size())
	quit(0)
