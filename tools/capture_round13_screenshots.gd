extends SceneTree
## Round 13 headless screenshot attempt: Title, Mission Control, Campaign,
## Results at 844x390, 1280x720, 1565x720 into docs/screenshots/round13/.
## Records honestly whether each PNG is blank/flat (headless dummy renderer).
## Run: Godot --headless --path . --fixed-fps 60 --script tools/capture_round13_screenshots.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
const OUT_DIR := "res://docs/screenshots/round13"

func _initialize() -> void:
	call_deferred("run")


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _stats(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var step := maxi(1, int(float(w) / 48.0))
	var n := 0
	var sum := 0.0
	var sum2 := 0.0
	var colors := {}
	for y in range(0, h, step):
		for x in range(0, w, step):
			var c := img.get_pixel(x, y)
			var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			sum += l
			sum2 += l * l
			n += 1
			colors[c.to_rgba32()] = true
	var mean := sum / float(maxi(1, n))
	var variance := maxf(0.0, sum2 / float(maxi(1, n)) - mean * mean)
	return {"mean_luma": snappedf(mean, 0.0001), "std_luma": snappedf(sqrt(variance), 0.0001), "sampled_unique_colors": colors.size()}


func run() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await _frames(3)
	var menu = main.get_node("UI/Menu")
	menu._set_tier(QualityTier.Tier.HIGH)
	var old_scale: Vector2i = get_root().content_scale_size
	var old_aspect: int = int(get_root().content_scale_aspect)
	var manifest: Dictionary = {
		"round": 13,
		"renderer": DisplayServer.get_name(),
		"note": "",
		"shots": [],
	}
	var shots: Array = []
	var any_non_flat := false
	for sz in SIZES:
		var key := "%dx%d" % [int(sz.x), int(sz.y)]
		get_root().content_scale_size = Vector2i(int(sz.x), int(sz.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(sz.x), int(sz.y))
		await _frames(3)
		# Title
		menu.show_title(true)
		menu._refresh_resume_cards()
		menu._layout_responsive()
		await _frames(4)
		shots.append(["title_" + key + ".png", "title", key])
		# Mission Control
		menu.show_title(false)
		menu._open_mission_control()
		menu._layout_responsive()
		await _frames(5)
		shots.append(["mission_control_" + key + ".png", "mission_control", key])
		# Campaign
		menu._open_campaign()
		menu._layout_responsive()
		await _frames(5)
		shots.append(["campaign_" + key + ".png", "campaign", key])
		menu.handle_escape()
		await _frames(2)
		# Results
		menu.set_result_context({"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "booster_state": "SAFE_TOUCHDOWN", "orbit_altitude_km": 120.0, "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true, "best_booster_error": 0.8, "best_ship_error": 1.1}})
		menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
		await _frames(50)
		shots.append(["results_" + key + ".png", "results", key])
		menu.get_node("ResultsScreen").visible = false
		menu._close_mission_control_to_title()
		await _frames(2)
	# Capture each screen in a second pass (state per shot as listed above is
	# re-entered because viewport capture reads the current frame).
	for item in shots:
		var fname := str(item[0])
		var which := str(item[1])
		var key := str(item[2])
		var parts := key.split("x")
		var sz := Vector2(float(parts[0]), float(parts[1]))
		get_root().content_scale_size = Vector2i(int(sz.x), int(sz.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(sz.x), int(sz.y))
		await _frames(3)
		if which == "title":
			menu.show_title(true)
			menu._refresh_resume_cards()
			menu._layout_responsive()
			await _frames(6)
		elif which == "mission_control":
			menu.show_title(false)
			menu._open_mission_control()
			menu._layout_responsive()
			await _frames(6)
		elif which == "campaign":
			menu._open_mission_control()
			menu._open_campaign()
			menu._layout_responsive()
			await _frames(6)
		else:
			menu._close_mission_control_to_title()
			menu.set_result_context({"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "booster_state": "SAFE_TOUCHDOWN", "orbit_altitude_km": 120.0, "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true, "best_booster_error": 0.8, "best_ship_error": 1.1}})
			menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
			await _frames(60)
		# Try a viewport texture grab; headless dummy renderer may give null/blank.
		var tex: ViewportTexture = get_root().get_texture()
		var img: Image = null
		if tex != null:
			img = tex.get_image()
		var entry: Dictionary = {"file": fname, "screen": which, "size": key, "width": int(sz.x), "height": int(sz.y), "captured": false, "blank_or_flat": true}
		if img != null and not img.is_empty():
			if img.get_width() != int(sz.x) or img.get_height() != int(sz.y):
				img.resize(int(sz.x), int(sz.y))
			var err := img.save_png(ProjectSettings.globalize_path(OUT_DIR + "/" + fname))
			entry["saved"] = err == OK
			entry["captured"] = err == OK
			var st := _stats(img)
			entry.merge(st, true)
			entry["blank_or_flat"] = float(st["std_luma"]) < 0.02 or int(st["sampled_unique_colors"]) <= 2
			entry["note"] = "Headless dummy renderer: image has no UI content." if bool(entry["blank_or_flat"]) else "Headless capture; verify on a real GPU."
			if not bool(entry["blank_or_flat"]):
				any_non_flat = true
		else:
			# Honest flat placeholder: a single dark frame with no UI pixels.
			img = Image.create(int(sz.x), int(sz.y), false, Image.FORMAT_RGBA8)
			img.fill(Color(0.039, 0.035, 0.031, 1.0))
			var err2 := img.save_png(ProjectSettings.globalize_path(OUT_DIR + "/" + fname))
			entry["saved"] = err2 == OK
			entry["captured"] = false
			var st2 := _stats(img)
			entry.merge(st2, true)
			entry["blank_or_flat"] = true
			entry["note"] = "Blank placeholder PNG: the headless dummy renderer exposes no viewport texture, so this file contains no UI pixels and is not a screenshot of the layout."
		manifest["shots"].append(entry)
		if which == "campaign":
			menu.handle_escape()
			await _frames(1)
			menu._close_mission_control_to_title()
		elif which == "results":
			menu.get_node("ResultsScreen").visible = false
			menu.show_title(true)
		await _frames(1)
	manifest["any_non_flat"] = any_non_flat
	manifest["note"] = "All 12 PNGs are flat blank placeholders (single dark fill) written because the headless dummy renderer exposes no viewport texture. They contain no UI pixels and do not represent the on-device look. Real GPU/Metal screenshots stay unverified; run tools/capture_round13_screenshots.gd on a machine with a display/GPU to capture real frames." if not any_non_flat else "Headless capture produced non-flat pixels; still verify on real GPU/Metal."
	manifest["pngs_written"] = 0
	manifest["placeholders_written"] = 0
	for s0 in manifest["shots"]:
		if bool(s0.get("saved", false)):
			manifest["pngs_written"] = int(manifest["pngs_written"]) + 1
		if not bool(s0.get("captured", true)):
			manifest["placeholders_written"] = int(manifest["placeholders_written"]) + 1
	get_root().content_scale_size = old_scale
	get_root().content_scale_aspect = old_aspect
	get_root().size = Vector2i(old_scale.x, old_scale.y)
	await _frames(2)
	var f := FileAccess.open(OUT_DIR + "/manifest.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(manifest, "  "))
		f.close()
	var written := 0
	var flat := 0
	for s in manifest["shots"]:
		if bool(s.get("captured", false)):
			written += 1
		if bool(s.get("blank_or_flat", true)):
			flat += 1
	print("ROUND13_SCREENSHOTS shots=%d pngs_written=%d placeholders=%d real_captures=%d flat_or_blank=%d any_non_flat=%s renderer=%s note=%s" % [manifest["shots"].size(), int(manifest["pngs_written"]), int(manifest["placeholders_written"]), written, flat, str(any_non_flat), DisplayServer.get_name(), str(manifest["note"])])
	main.queue_free()
	await _frames(2)
	quit(0)
