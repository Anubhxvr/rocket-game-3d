extends SceneTree
## Round 52: boot timing breakdown, title-first loading, honest progress,
## late-texture fade and gate boot_timing.json checks.

const BootTimingScript = preload("res://scripts/boot_timing.gd")
const LateFade = preload("res://scripts/late_texture_fade.gd")

var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R52_CHECK: " + msg)

func run() -> void:
	await _run_all()
	var ok := failures.is_empty()
	print("ROUND52_BOOT_TIMING_CHECKS %s checks=%d failures=%d" % ["PASS" if ok else "FAIL", checks, failures.size()])
	quit(0 if ok else 1)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _phase_at(snap: Dictionary, id: String) -> float:
	for row in snap.get("phases", []):
		if str((row as Dictionary).get("id", "")) == id:
			return float((row as Dictionary).get("at_ms", -1.0))
	return -1.0

func _run_all() -> void:
	_test_static_contracts()
	await _test_fade()
	await _test_boot()

func _test_static_contracts() -> void:
	check(BootTimingScript.PHASE_ORDER.has("engine_start"), "phase list has engine_start")
	check(BootTimingScript.PHASE_ORDER.has("title_screen_shown"), "phase list has title_screen_shown")
	check(BootTimingScript.PHASE_ORDER.has("game_ready"), "phase list has game_ready")
	var boot_src := FileAccess.get_file_as_string("res://scripts/boot_controller.gd")
	for token in ["R52_BOOT", "BootTiming", "TITLE_RESOURCES", "game_scene_path", "set_title_boot_progress", "schedule_deferred_hidden_prebuild", "boot_after_title"]:
		check(boot_src.contains(token), "boot controller contains " + token)
	check(BootTimingScript.read_saved("res://__missing_boot_timing.json").is_empty(), "missing timing JSON reads empty")
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	var core_src := FileAccess.get_file_as_string("res://tools/mac_gate_core.gd")
	check(gate_src.contains("\"boot_timing\""), "gate child/result carries boot_timing")
	check((gate_src.contains("BootTiming.read_saved()") or gate_src.contains("BootTiming.snapshot()")) or (gate_src.contains("BootTimingScript.read_saved()") or gate_src.contains("BootTimingScript.snapshot()")), "gate reads boot timing JSON")
	check(gate_src.contains("title_shown") and gate_src.contains("process_start_to_title_ms"), "gate times title at title_shown")
	check(core_src.contains("\"boot_timing\""), "gate core requires startup.boot_timing")
	check(gate_src.count("_null_row(") > 0 and gate_src.contains("Core.TIERS") and gate_src.contains("Core.MOMENTS"), "gate perf rows still come from Core tiers x moments")
	var pv := FileAccess.get_file_as_string("res://scripts/planet_visual.gd")
	check(not pv.contains("_load_texture(detail_path) != null") and not pv.contains("_load_texture(night_path) != null"), "planet optional maps are loaded once, not twice")
	check(pv.count("_load_texture(detail_path)") == 1 and pv.count("_load_texture(night_path)") == 1, "detail and night maps have one load each")
	check(pv.contains("BootTiming.note_asset"), "planet loads are counted for boot timing")
	var r18 := FileAccess.get_file_as_string("res://scripts/round18_title.gd")
	check(r18.contains("PlanetVisual") or r18.contains("title_scene"), "title still uses the existing title scene")
	check(not r18.contains("hide") or r18.contains("btn_launch"), "title view keeps its buttons")
	var title := FileAccess.get_file_as_string("res://scripts/boot_controller.gd")
	for asset in ["earth_clouds_a.webp", "earth_clouds_b.webp", "earth_albedo.webp", "earth_detail.webp", "earth_night.webp", "SpaceGrotesk.ttf", "Inter.ttf", "JetBrainsMono.ttf"]:
		check(title.contains(asset), "title keeps drawing asset " + asset)
	var hangar_src := FileAccess.get_file_as_string("res://scripts/ui_kit/aether_hangar_2d.gd")
	check(not hangar_src.contains("diag_hangar"), "no temporary hangar timing diagnostics remain")
	check(hangar_src.contains("BootTiming.record(\"hangar_built\""), "hangar build marker stays")

func _test_fade() -> void:
	check(is_equal_approx(LateFade.fade_seconds(), 0.18), "late texture fade is 180 ms")
	var ph: Texture2D = LateFade.make_placeholder()
	check(ph != null and absf(ph.get_image().get_pixel(0, 0).r - LateFade.PLACEHOLDER_COLOR.r) < 0.02, "placeholder has neutral colour")
	var holder := Control.new()
	root.add_child(holder)
	var rect := TextureRect.new()
	rect.size = Vector2(64, 64)
	holder.add_child(rect)
	var real := GradientTexture2D.new()
	real.width = 8
	real.height = 8
	await _frames(1)
	var tw: Tween = LateFade.apply_texture(rect, real)
	check(tw != null and tw.is_valid(), "late texture fade starts a tween")
	check(rect.texture != real and rect.texture != null, "placeholder stays visible during the fade")
	var layer := rect.get_node_or_null("LateFadeLayer") as TextureRect
	check(layer != null and layer.texture == real, "real texture fades in on the overlay layer")
	check(layer != null and is_zero_approx(layer.modulate.a), "overlay starts at zero alpha (no pop)")
	check(layer != null and layer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fade layer ignores input")
	var size_before := rect.size
	await create_timer(0.30).timeout
	check(rect.texture == real, "real texture replaces placeholder after the fade")
	check(rect.get_node_or_null("LateFadeLayer") == null, "fade layer is removed after finishing")
	check(rect.size == size_before, "late texture does not move or resize the control")
	check(is_equal_approx(rect.modulate.a, 1.0), "control ends fully visible")
	holder.queue_free()
	await _frames(1)

func _test_boot() -> void:
	BootTimingScript.reset()
	var boot = load("res://scenes/boot.tscn").instantiate()
	boot.trace_path = "user://round52_boot_timing_checks_trace.json"
	root.add_child(boot)
	var limit := 120.0
	var t0 := Time.get_ticks_msec()
	while not bool(boot.title_shown) and not bool(boot.boot_ok) and not (boot.screen != null and bool(boot.screen.error_active)):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > limit:
			break
		await process_frame
	check(bool(boot.title_shown), "title_shown is set before boot_ok")
	check(not bool(boot.boot_ok), "boot_ok stays false until deferred game scene is attached")
	var snap_title: Dictionary = BootTimingScript.snapshot()
	var menu = boot.main_node.get_node("UI/Menu")
	var gm = boot.main_node.get_node_or_null("GameManager")
	check(gm == null, "title shell has no GameManager before deferred attach")
	check(menu.get_node("TitleScreen").visible, "title screen visible at title_shown")
	check(menu._r18_title != null, "title view built before title_shown")
	check(menu._backdrop != null and menu._backdrop.visible, "title backdrop built before title_shown")
	check(menu._title_boot_overlay != null and menu._title_boot_overlay.visible, "honest progress line visible under the title")
	check(menu.btn_launch != null and menu.btn_launch.disabled, "hangar button disabled until hangar is interactive")
	check(menu.btn_campaign_title != null and menu.btn_campaign_title.disabled, "campaign button disabled until game ready")
	var title_assets: Array = []
	for row in snap_title.get("decoded_assets_before_title", []):
		title_assets.append(str((row as Dictionary).get("path", "")))
	check(title_assets.has("res://assets/planets/earth_albedo.webp"), "title decodes its Earth")
	check(title_assets.has("res://assets/clouds/earth_clouds_a.webp") and title_assets.has("res://assets/clouds/earth_clouds_b.webp"), "title decodes both cloud layers")
	check(title_assets.has("res://assets/fonts/SpaceGrotesk.ttf") and title_assets.has("res://assets/fonts/Inter.ttf"), "title decodes its fonts")
	for a in title_assets:
		check(not a.contains("rocket_builder") and not a.contains("space_agency") and not a.contains("planet_portraits") and not a.contains("planet_ring") and not a.contains("moon_") and not a.contains("mars_"), "non-title art deferred before title: " + a)
	check(int(snap_title.get("decoded_assets_before_title_count", 999)) < 30, "decoded assets before title stay under 30, got " + str(snap_title.get("decoded_assets_before_title_count", 999)))
	var before := {}
	if FileAccess.file_exists("res://docs/round52_before.json"):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://docs/round52_before.json"))
		if parsed is Dictionary:
			before = parsed
	if not before.is_empty():
		check(int(before.get("decoded_assets_before_title_count", 0)) > int(snap_title.get("decoded_assets_before_title_count", 0)), "decoded assets before title drop versus baseline")
	var frac_prev := float(menu._title_boot_fill.size.x) / 336.0
	var label_seen := str(menu._title_boot_label.text)
	check(label_seen.contains("%"), "progress label shows a real percent")
	var saw_loading := false
	var wait0 := Time.get_ticks_msec()
	while not bool(boot.boot_ok) and not (boot.screen != null and bool(boot.screen.error_active)):
		if float(Time.get_ticks_msec() - wait0) / 1000.0 > limit:
			break
		if menu._title_boot_overlay != null and menu._title_boot_overlay.visible:
			var frac_now := float(menu._title_boot_fill.size.x) / 336.0
			check(frac_now + 0.0001 >= frac_prev, "progress never goes backwards")
			frac_prev = maxf(frac_prev, frac_now)
			label_seen = str(menu._title_boot_label.text)
			saw_loading = true
		if menu._title_boot_hangar_ready and gm == null:
			check(menu.btn_launch != null and not menu.btn_launch.disabled, "BUILD ROCKET enables once hangar is interactive")
			check(menu.btn_campaign_title != null and menu.btn_campaign_title.disabled, "campaign stays disabled until game ready")
		await process_frame
	check(saw_loading, "progress overlay was visible while deferred work ran")
	check(bool(boot.boot_ok), "boot reaches full game ready")
	if not bool(boot.boot_ok):
		return
	gm = boot.main_node.get_node_or_null("GameManager")
	check(gm != null, "game scene attached after deferred loads")
	check(gm.menu_controller == menu, "GameManager points at the live title Menu")
	check(menu.game_manager == gm, "title Menu points at the live GameManager")
	check(menu._title_boot_overlay != null and not menu._title_boot_overlay.visible, "progress overlay hides when game is ready")
	check(not menu.btn_launch.disabled and not menu.btn_campaign_title.disabled, "all title buttons enabled when game ready")
	var snap: Dictionary = BootTimingScript.snapshot()
	for id in ["engine_start", "autoloads_ready", "project_settings_and_asset_import_checks", "fonts_and_themes", "main_scene_instantiation", "first_frame_drawn", "title_screen_shown", "hangar_built", "hangar_interactive", "deferred_assets_loaded", "game_scene_instantiated", "game_ready"]:
		check(_phase_at(snap, id) >= 0.0, "timing phase present: " + id)
	check(_phase_at(snap, "main_scene_instantiation") < _phase_at(snap, "fonts_and_themes"), "shaders/fonts load after title shell")
	var phase_rows: Array = snap.get("phases", [])
	var sorted_ok := true
	for i in range(1, phase_rows.size()):
		if float((phase_rows[i] as Dictionary).get("at_ms", 0.0)) < float((phase_rows[i - 1] as Dictionary).get("at_ms", 0.0)):
			sorted_ok = false
	check(sorted_ok, "phases are stamped in true time order")
	var main_idx: int = BootTimingScript.PHASE_ORDER.find("main_scene_instantiation")
	var fonts_idx: int = BootTimingScript.PHASE_ORDER.find("fonts_and_themes")
	check(main_idx >= 0 and fonts_idx >= 0 and main_idx < fonts_idx, "phase list puts main scene before fonts and themes")
	check(_phase_at(snap, "fonts_and_themes") < _phase_at(snap, "first_frame_drawn"), "fonts/themes end before first drawn frame")
	check(_phase_at(snap, "first_frame_drawn") <= _phase_at(snap, "title_screen_shown"), "first frame is drawn at or before title shown")
	check(_phase_at(snap, "title_screen_shown") < _phase_at(snap, "hangar_built"), "hangar prebuild runs after title")
	check(_phase_at(snap, "hangar_built") <= _phase_at(snap, "hangar_interactive"), "hangar interactive after build")
	check(_phase_at(snap, "hangar_interactive") < _phase_at(snap, "deferred_assets_loaded"), "deferred asset load completes after hangar interactive")
	check(_phase_at(snap, "deferred_assets_loaded") < _phase_at(snap, "game_scene_instantiated"), "game scene instantiates after deferred assets")
	check(_phase_at(snap, "game_scene_instantiated") < _phase_at(snap, "game_ready"), "game ready after scene instantiate")
	check(float(snap.get("total_to_title_ms", -1.0)) > 0.0, "total time to title is recorded")
	var saved: Dictionary = BootTimingScript.read_saved()
	check(not saved.is_empty(), "user://boot_timing.json is written")
	check(saved.get("phases") is Array and (saved.phases as Array).size() >= 12, "boot_timing.json has all phases")
	var saved_phases: Array = saved.get("phases", [])
	var saved_order_ok := true
	for i in range(1, saved_phases.size()):
		if float((saved_phases[i] as Dictionary).get("at_ms", 0.0)) < float((saved_phases[i - 1] as Dictionary).get("at_ms", 0.0)):
			saved_order_ok = false
	check(saved_order_ok, "boot_timing.json phase order is true time order")
	check(int(saved.get("decoded_assets_before_title_count", 0)) == int(snap.get("decoded_assets_before_title_count", -1)), "saved JSON asset count matches snapshot")
	var unique := {}
	for row in snap.get("decoded_assets_before_title", []):
		unique[str((row as Dictionary).get("path", ""))] = true
	check(unique.size() == int(snap.get("decoded_assets_before_title_count", -1)), "decoded assets before title are unique paths")
	var boot_log := FileAccess.get_file_as_string("res://scripts/boot_timing.gd")
	check(boot_log.contains("R52_BOOT phase=%s"), "one R52_BOOT log line per recorded phase")
	# Round 53: per-autoload timing lines and JSON rows.
	var autoload_rows: Array = snap.get("autoloads", [])
	var autoload_names: Array = []
	for r in autoload_rows:
		autoload_names.append(str((r as Dictionary).get("name", "")))
		check((r as Dictionary).has("duration_ms") and float((r as Dictionary).get("duration_ms", -1.0)) >= 0.0, "autoload timing has duration: " + str((r as Dictionary).get("name", "")))
	check(autoload_names.has("Audio") and autoload_names.has("UISafeArea"), "autoload rows cover Audio and UISafeArea: " + str(autoload_names))
	check(saved.get("autoloads") is Array and (saved.autoloads as Array).size() == autoload_rows.size(), "boot_timing.json stores the autoload rows")
	check(boot_log.contains("R52_BOOT autoload=%s"), "one R52_BOOT autoload line per autoload")
	check(FileAccess.get_file_as_string("res://scripts/boot_controller.gd").contains("autoload_timings"), "autoloads_ready detail carries per-autoload timings")
	check(FileAccess.get_file_as_string("res://scripts/audio_manager.gd").contains("BootTiming.note_autoload(\"Audio\""), "Audio autoload records its time")
	check(FileAccess.get_file_as_string("res://scripts/ui_safe_area.gd").contains("BootTiming.note_autoload(\"UISafeArea\""), "UISafeArea autoload records its time")
	check(boot_log.contains("user://boot_timing.json"), "boot timing writes boot_timing.json")
	boot.queue_free()
	await _frames(2)
