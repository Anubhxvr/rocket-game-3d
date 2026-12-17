extends SceneTree
## Round 11 UI feel checks: baked Earth backdrop + tier rules, motion helper
## recipes + reduced motion, data-driven Help screen + no scattered tutorial
## paragraphs, builder thumbnails + part card + ghost placement + consecutive
## placement, export preset fonts/assets, and offline review screenshots.

const MotionScript = preload("res://scripts/motion.gd")
const UIBackdropScript = preload("res://scripts/ui_backdrop.gd")
const HelpContentScript = preload("res://scripts/help_content.gd")
const GhostServiceScript = preload("res://scripts/ghost_service.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")

const BG_LIMIT_BYTES := 250 * 1024

var failures: Array[String] = []
var checks: int = 0
var sections_run: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame

func frames(count: int = 1) -> void:
	for i in count:
		await process_frame

func section(name_value: String) -> void:
	sections_run += 1
	print("R11_SECTION ", name_value)

func approx(a: float, b: float, tol: float = 0.002) -> bool:
	return absf(a - b) <= tol

func sentence_count(s: String) -> int:
	var count := 0
	for ch in s:
		if ch == "." or ch == "!" or ch == "?":
			count += 1
	return count

func _all_design_part_ids() -> Array:
	return PartCatalogScript.get_design_part_ids()

func _find_button(root: Node, node_name: String) -> Button:
	if root == null:
		return null
	return root.find_child(node_name, true, false) as Button

func _find_label(root: Node, node_name: String) -> Label:
	if root == null:
		return null
	return root.find_child(node_name, true, false) as Label

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	MotionScript.set_reduced(false)

	# ------------------------------------------------------------ 1. Files
	section("background_files")
	var bg_paths := {
		"res://assets/ui/earth_backdrop.webp": Vector2i(1920, 1080),
		"res://assets/ui/earth_backdrop_phone.webp": Vector2i(1748, 804),
		"res://assets/ui/earth_backdrop_high.webp": Vector2i(2560, 1440),
	}
	for path in bg_paths.keys():
		var f := FileAccess.open(str(path), FileAccess.READ)
		check(f != null, "Backdrop file missing: " + str(path))
		if f != null:
			var sz := int(f.get_length())
			f.close()
			check(sz > 4096, "Backdrop file too small: %s (%d B)" % [str(path), sz])
			check(sz <= BG_LIMIT_BYTES, "Backdrop over 250 KB: %s (%d B)" % [str(path), sz])
		var img := Image.new()
		var err := img.load(ProjectSettings.globalize_path(str(path)))
		check(err == OK, "Backdrop cannot decode: " + str(path))
		if err == OK:
			check(img.get_width() == bg_paths[path].x and img.get_height() == bg_paths[path].y, "Backdrop dimensions wrong for %s: %dx%d" % [str(path), img.get_width(), img.get_height()])
	var phone_f := FileAccess.open("res://assets/ui/earth_backdrop_phone.webp", FileAccess.READ)
	if phone_f != null:
		phone_f.close()
		var phone_img := Image.new()
		if phone_img.load(ProjectSettings.globalize_path("res://assets/ui/earth_backdrop_phone.webp")) == OK:
			var phone_aspect := float(phone_img.get_width()) / float(phone_img.get_height())
			var ref_aspect := 874.0 / 402.0
			check(absf(phone_aspect - ref_aspect) < 0.01, "Phone crop aspect must be 874:402, got %.4f" % phone_aspect)
	var tool_src := FileAccess.get_file_as_string("res://tools/render_ui_backdrop.py")
	check(tool_src != "", "Backdrop generator tool script missing")
	check(tool_src.contains("box_blur") or tool_src.contains("blur"), "Backdrop tool must blur offline")
	var backdrop_src := FileAccess.get_file_as_string("res://scripts/ui_backdrop.gd")
	check(backdrop_src != "", "ui_backdrop.gd missing")
	check(not backdrop_src.contains("hint_screen_texture") and not backdrop_src.contains("BackBufferCopy") and not backdrop_src.contains("screen_texture"), "Backdrop must not use a runtime screen-blur shader")
	check(FileAccess.file_exists("res://tools/encode_ui_images.gd"), "Offline WebP encoder tool missing")

	section("thumbnails")
	var all_ids := _all_design_part_ids()
	check(all_ids.size() == 30, "Part catalog must have 30 design parts, got %d" % all_ids.size())
	for pid in all_ids:
		var tpath := "res://assets/ui/parts/%s.png" % str(pid)
		check(FileAccess.file_exists(tpath), "Missing part thumbnail: " + tpath)
		var tf := FileAccess.open(tpath, FileAccess.READ)
		if tf != null:
			check(int(tf.get_length()) > 300, "Thumbnail looks empty: " + tpath)
			tf.close()
		var timg := Image.new()
		var terr := timg.load(ProjectSettings.globalize_path(tpath))
		check(terr == OK, "Thumbnail cannot decode: " + tpath)
		if terr == OK:
			check(timg.get_width() == 256 and timg.get_height() == 256, "Thumbnail must be 256x256: " + tpath)
			check(timg.detect_alpha() != Image.ALPHA_NONE, "Thumbnail must have alpha channel: " + tpath)
	var presets_text := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(presets_text.contains("assets/fonts/*.ttf"), "Export presets lost the raw font include fix")
	check(presets_text.contains("assets/ui/*.webp"), "Export presets must include backdrop WebP assets")
	check(presets_text.contains("assets/ui/parts/*.png"), "Export presets must include part thumbnail PNG assets")
	var font_inc := 0
	var ui_inc := 0
	for line in presets_text.split("\n"):
		if line.begins_with("include_filter="):
			if line.contains("assets/fonts/*.ttf"):
				font_inc += 1
			if line.contains("assets/ui/*.webp") and line.contains("assets/ui/parts/*.png"):
				ui_inc += 1
	check(font_inc >= 2, "Both export presets must include raw fonts")
	check(ui_inc >= 2, "Both export presets must include UI backdrop + thumbnails")

	section("screenshots")
	for shot in ["title_1280x720.png", "main_menu_1280x720.png", "builder_card_ghost_1280x720.png", "help_1280x720.png"]:
		var spath: String = "res://docs/screenshots/round11/" + str(shot)
		check(FileAccess.file_exists(spath), "Round 11 review screenshot missing: " + spath)
		var sf := FileAccess.open(spath, FileAccess.READ)
		if sf != null:
			check(int(sf.get_length()) > 8000, "Screenshot file too small: " + spath)
			sf.close()

	# ------------------------------------------------------------ 2. Backdrop
	section("backdrop_tiers")
	var host := Control.new()
	host.name = "BackdropTestHost"
	host.size = Vector2(1280, 720)
	root.add_child(host)
	await frames(1)
	var bd = UIBackdropScript.new()
	bd.size = Vector2(1280, 720)
	host.add_child(bd)
	await frames(2)
	check(bd.get_satellite_count() == 4, "Balanced should keep all 4 satellites")
	check(bd.parallax_enabled, "Balanced should keep parallax")
	check(not bd.cloud_band_enabled, "Balanced should not add cloud band")
	check(bd.plate_path == UIBackdropScript.PLATE_BASE, "Balanced should use base plate")
	check(bd.estimated_draw_calls() <= UIBackdropScript.DRAW_CALL_BUDGET, "Balanced draw calls over budget: %d" % bd.estimated_draw_calls())
	bd.apply_quality(QualityTierScript.Tier.LOW)
	await frames(1)
	check(not bd.parallax_enabled, "Low must stop parallax")
	check(bd.get_satellite_count() == 2, "Low must keep 2 satellites")
	check(bd.get_active_satellite_nodes().size() == 2, "Low active satellite nodes must be 2")
	check(bd.update_fps == 30, "Low must update at 30 fps")
	check(not bd.cloud_band_enabled, "Low must not enable cloud band")
	check(bd.estimated_draw_calls() <= UIBackdropScript.DRAW_CALL_BUDGET, "Low draw calls over budget: %d" % bd.estimated_draw_calls())
	bd.apply_quality(QualityTierScript.Tier.HIGH)
	await frames(1)
	check(bd.get_satellite_count() == 4, "High should keep all 4 satellites")
	check(bd.parallax_enabled, "High should keep parallax")
	check(bd.cloud_band_enabled and bd.get_cloud_band_node().visible, "High must add the additive cloud band")
	check(bd.plate_high_res and bd.plate_path == UIBackdropScript.PLATE_HIGH, "High must use the higher-res plate (got %s)" % bd.plate_path)
	check(bd.get_plate_node().texture != null, "High plate texture failed to load")
	check(bd.estimated_draw_calls() <= UIBackdropScript.DRAW_CALL_BUDGET, "High draw calls over budget: %d" % bd.estimated_draw_calls())
	# Phone crop only on compact landscape windows.
	bd.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bd.size = Vector2(844, 390)
	bd.apply_quality(QualityTierScript.Tier.HIGH)
	await frames(1)
	check(bd.plate_path == UIBackdropScript.PLATE_PHONE, "Phone landscape should use the 874:402 crop plate")
	bd.size = Vector2(1280, 720)
	bd.apply_quality(QualityTierScript.Tier.BALANCED)
	await frames(1)

	section("backdrop_motion")
	var sats: Array = bd.get_active_satellite_nodes()
	check(sats.size() == 4, "Backdrop should expose 4 active satellite nodes on Balanced")
	for i in sats.size():
		var sat: Control = sats[i] as Control
		var period := float(sat.get_meta("period_s", 0.0))
		var ang := absf(float(sat.get_meta("angle_deg", 0.0)))
		check(period >= 40.0 and period <= 90.0, "Satellite %d period must be 40-90 s, got %.1f" % [i, period])
		check(ang >= 5.0 and ang <= 15.0, "Satellite %d angle must be 5-15 deg, got %.1f" % [i, ang])
		check(approx(float(sat.get_meta("beacon_hz", 0.0)), 1.0), "Satellite %d beacon must be 1 Hz" % i)
	var sat0: Control = sats[0] as Control
	var period0 := float(sat0.get_meta("period_s", 52.0))
	bd.set_process(false)
	bd.anim_time = 0.0
	bd._update_visuals(0.0)
	var prog_a := float(sat0.get_meta("progress", 0.0))
	var beacon_a: float = bd.get_beacon_alpha(0)
	bd.anim_time = 0.25
	bd._update_visuals(0.25)
	var beacon_b: float = bd.get_beacon_alpha(0)
	check(not approx(beacon_a, beacon_b, 0.01), "Satellite beacon alpha must blink over time")
	bd.anim_time = period0
	bd._update_visuals(period0)
	check(approx(float(sat0.get_meta("progress", 0.0)), prog_a, 0.001), "Satellite path must wrap seamlessly each period")
	bd.anim_time = 15.0
	bd._update_visuals(15.0)
	var drift_px: float = bd.get_earth_drift_px()
	check(drift_px >= 6.0 and drift_px <= 10.0, "Earth drift must be 6-10 px over 60 s, got %.2f" % drift_px)
	var rocket: Control = bd.get_rocket_node()
	check(rocket != null, "Backdrop rocket sprite missing")
	check(rocket != null and float(rocket.get_meta("period_s", 0.0)) >= 25.0 and float(rocket.get_meta("period_s", 0.0)) <= 40.0, "Rocket period must be 25-40 s")
	bd.anim_time = 1.0
	bd._update_visuals(1.0)
	check(rocket != null and bool(rocket.get("active")), "Rocket should be active during its rise window")
	bd.anim_time = 20.0
	bd._update_visuals(20.0)
	check(rocket != null and not bool(rocket.get("active")), "Rocket should be hidden between passes")
	# Parallax smoothing matches 1 - exp(-6 * delta) and the far/near budgets.
	bd.set_touch_mode(false)
	bd.clear_manual_pointer()
	bd.parallax_current = Vector2.ZERO
	bd.parallax_target = Vector2.ZERO
	bd.set_pointer_position(Vector2(1280, 0))
	check(approx(bd.parallax_target.length(), 1.0, 0.001) and bd.parallax_target.x > 0.6 and bd.parallax_target.y < -0.6, "Pointer target mapping wrong")
	var delta := 1.0 / 60.0
	bd.parallax_current = Vector2.ZERO
	bd._update_parallax(delta)
	var expect_k := 1.0 - exp(-6.0 * delta)
	check(approx(bd.parallax_current.x, bd.parallax_target.x * expect_k, 0.0001), "Parallax smoothing must use 1 - exp(-6 * delta)")
	for i in 120:
		bd._update_parallax(delta)
	var far_off := Vector2.ZERO
	var near_off := Vector2.ZERO
	for i in bd.get_active_satellite_nodes().size():
		var s: Control = bd.get_active_satellite_nodes()[i] as Control
		var off: Vector2 = s.get_meta("layer_offset", Vector2.ZERO) as Vector2
		if i % 2 == 1:
			near_off = off
		else:
			far_off = off
	check(far_off.length() <= 3.05, "Far parallax must stay within +-2-3 px, got %.2f" % far_off.length())
	check(near_off.length() <= 8.05, "Near parallax must stay within +-6-10 px, got %.2f" % near_off.length())
	check(near_off.length() > far_off.length(), "Near parallax should move more than far")
	# Touch drag gives +-4 px max on empty space.
	bd.set_touch_mode(true)
	bd.clear_manual_pointer()
	bd.simulate_touch_drag(Vector2(80, -80))
	check(bd.touch_target.length() <= 4.001, "Touch parallax must clamp to +-4 px, got %.2f" % bd.touch_target.length())
	bd.touch_offset = Vector2.ZERO
	for i in 90:
		bd._update_parallax(delta)
	check(bd.touch_offset.length() > 2.0 and bd.touch_offset.length() <= 4.001, "Touch parallax should ease toward +-4 px")
	bd.simulate_touch_end()
	bd.set_touch_mode(false)
	# Low tier: 2 satellites, 30 fps updates, no parallax.
	bd.apply_quality(QualityTierScript.Tier.LOW)
	bd.clear_manual_pointer()
	bd.set_pointer_position(Vector2(0, 0))
	for i in 10:
		bd._process(delta)
	check(bd.parallax_current.length() < 0.0001, "Low tier must keep parallax at zero")
	bd.low_update_accum = 0.0
	bd.frame_updates = 0
	bd._process(delta)
	bd._process(delta)
	check(bd.frame_updates == 1, "Low tier 30 fps updates should step once per 2 frames at 60 Hz, got %d" % bd.frame_updates)
	bd.apply_quality(QualityTierScript.Tier.BALANCED)
	bd.frame_updates = 0
	bd._process(delta)
	check(bd.frame_updates == 1, "Balanced tier should update every frame")
	# Pause rules.
	var t_before: float = float(bd.anim_time)
	bd.set_ui_paused(true)
	bd._process(delta)
	check(approx(bd.anim_time, t_before, 0.0001), "Backdrop drift must pause while a sheet/Help is open")
	bd.set_ui_paused(false)
	bd.set_paused(true)
	bd._process(delta)
	check(approx(bd.anim_time, t_before, 0.0001), "Backdrop drift must pause while pause menu is open")
	bd.set_paused(false)
	bd.focus_lost = true
	bd._process(delta)
	check(approx(bd.anim_time, t_before, 0.0001), "Backdrop drift must pause on focus loss")
	bd.focus_lost = false
	# Reduced motion stops drift and parallax.
	MotionScript.set_reduced(true)
	bd.anim_time = 15.0
	bd._update_visuals(15.0)
	bd._update_parallax(delta)
	check(bd.get_earth_drift_px() < 0.0001, "Reduced motion must stop Earth drift")
	check(bd.parallax_current.length() < 0.0001, "Reduced motion must stop parallax")
	MotionScript.set_reduced(false)
	bd.queue_free()
	await frames(1)

	# ------------------------------------------------------------ 3. Motion
	section("motion_recipes")
	check(MotionScript.MICRO_MS == 100 and MotionScript.SHORT_MS == 180 and MotionScript.MEDIUM_MS == 280 and MotionScript.LONG_MS == 450 and MotionScript.SCENE_MS == 900, "Motion token timings must be 100/180/280/450/900 ms")
	check(approx(MotionScript.HOVER_SCALE, 1.04, 0.0001) and approx(MotionScript.HOVER_BRIGHTEN, 0.06, 0.0001) and MotionScript.HOVER_MS == 140 and MotionScript.HOVER_TRANS == Tween.TRANS_QUAD and MotionScript.HOVER_EASE == Tween.EASE_OUT, "Hover recipe mismatch")
	check(approx(MotionScript.PRESS_SCALE, 0.95, 0.0001) and approx(MotionScript.PRESS_DARKEN, 0.08, 0.0001) and MotionScript.PRESS_MS >= 60 and MotionScript.PRESS_MS <= 80 and MotionScript.PRESS_TRANS == Tween.TRANS_QUAD and MotionScript.PRESS_EASE == Tween.EASE_OUT, "Press recipe mismatch")
	check(approx(MotionScript.RELEASE_PEAK_SCALE, 1.03, 0.0001) and MotionScript.RELEASE_MS == 180 and MotionScript.RELEASE_TRANS == Tween.TRANS_BACK, "Release bounce recipe mismatch")
	check(approx(MotionScript.CARD_HOVER_LIFT_PX, -4.0, 0.001) and approx(MotionScript.CARD_BORDER_SOLAR, 0.40, 0.001) and MotionScript.CARD_HOVER_IN_MS == 160 and MotionScript.CARD_HOVER_OUT_MS == 120, "Card hover recipe mismatch")
	check(approx(MotionScript.CARD_ENTRY_RISE_PX, 14.0, 0.001) and MotionScript.CARD_ENTRY_MS == 240 and MotionScript.CARD_STAGGER_MS == 40 and MotionScript.CARD_STAGGER_MAX == 7 and MotionScript.CARD_ENTRY_TRANS == Tween.TRANS_CUBIC and MotionScript.CARD_ENTRY_EASE == Tween.EASE_OUT, "Card entry recipe mismatch")
	check(MotionScript.PANEL_SLIDE_PX == 28.0 and MotionScript.PANEL_IN_MS == 240 and MotionScript.BACKDROP_FADE_MS == 160 and MotionScript.PANEL_OUT_MS == 180, "Panel recipe mismatch")
	check(MotionScript.TAB_SLIDE_MS == 200 and MotionScript.TAB_FADE_MS == 140, "Tab recipe mismatch")
	check(approx(MotionScript.HUD_PULSE_SCALE, 1.08, 0.0001) and MotionScript.HUD_PULSE_MS == 180 and MotionScript.BAR_MS == 220, "HUD recipe mismatch")
	check(MotionScript.ALERT_SLIDE_PX == 16.0 and MotionScript.ALERT_IN_MS == 200, "Alert recipe mismatch")
	check(approx(MotionScript.CHECK_PEAK_SCALE, 1.15, 0.0001) and MotionScript.CHECK_MS == 180 and MotionScript.CHECK_TRANS == Tween.TRANS_BACK, "Selection check recipe mismatch")
	check(approx(MotionScript.RIPPLE_SCALE, 1.2, 0.0001) and MotionScript.RIPPLE_MS == 250, "Ripple recipe mismatch")
	check(MotionScript.REDUCED_MIN_MS == 90 and MotionScript.REDUCED_FADE_MS == 110 and MotionScript.REDUCED_MAX_MS == 120, "Reduced motion fade must be 90-120 ms (110 used)")
	check(approx(MotionScript.stagger_delay(0), 0.0) and approx(MotionScript.stagger_delay(1), 0.04) and approx(MotionScript.stagger_delay(20), 0.24), "Card stagger must be 40 ms capped at 7 items")

	section("motion_runtime")
	var probe := Button.new()
	probe.name = "MotionProbe"
	probe.text = "PROBE"
	probe.position = Vector2(200, 200)
	probe.size = Vector2(140, 44)
	root.add_child(probe)
	await frames(1)
	var mm = MotionScript.attach_button(probe)
	check(mm != null and probe.has_meta("motion"), "attach_button must attach a Motion helper")
	check(probe.find_child("MotionRipple", true, false) != null, "Button must get a clipped ripple child")
	mm.hover_in()
	await frames(24)
	var sc_after_hover: Vector2 = probe.scale
	check(approx(sc_after_hover.x, 1.04, 0.01) and approx(sc_after_hover.y, 1.04, 0.01), "Hover scale should reach 1.04, got %s" % str(sc_after_hover))
	check(probe.modulate.r > 1.02, "Hover should brighten by about 6%%: %s" % str(probe.modulate))
	mm.hover_out()
	await frames(24)
	check(approx(probe.scale.x, 1.0, 0.01), "Hover out should return scale to 1.0")
	mm.press_down()
	await frames(10)
	check(approx(probe.scale.x, 0.95, 0.015), "Press scale should reach 0.95, got %.3f" % probe.scale.x)
	check(mm.last_press_ms >= 60 and mm.last_press_ms <= 80, "Press duration should be 60-80 ms")
	check(probe.modulate.r < 0.96, "Press should darken by about 8%%: %s" % str(probe.modulate))
	mm.release()
	await frames(24)
	check(approx(probe.scale.x, 1.0, 0.01), "Release should settle back to 1.0, got %.3f" % probe.scale.x)
	# Touch press path also plays a ripple (one per press) and counts.
	probe.set_meta("ripple_count", 0)
	mm._on_button_down()
	check(mm.ripple_count == 1 and int(probe.get_meta("ripple_count")) == 1, "Touch press must trigger one ripple")
	mm._on_button_up()
	await frames(24)
	check(approx(float(mm.ripple.progress), 1.0, 0.01), "Ripple should finish its 250 ms fade")
	# One tween per node: a new transition kills the previous tween.
	var t_old = mm.to_scale(Vector2(1.5, 1.5), 1000)
	await frames(1)
	mm.to_scale(Vector2.ONE, 100)
	check(t_old == null or not t_old.is_valid(), "Starting a new motion tween must kill the previous one")
	await frames(12)
	# Reduced motion: scales snap, slides/rises become short fades, press keeps tint.
	MotionScript.set_reduced(true)
	check(MotionScript.reduced_duration_ms(240) >= 90 and MotionScript.reduced_duration_ms(240) <= 120, "Reduced duration must clamp to 90-120 ms")
	mm.to_scale(Vector2(1.3, 1.3), 300)
	check(probe.scale.is_equal_approx(Vector2(1.3, 1.3)), "Reduced motion scales must snap")
	probe.scale = Vector2.ONE
	mm.press_down()
	check(probe.scale.is_equal_approx(Vector2.ONE), "Reduced press must not scale")
	check(probe.modulate.r < 1.0 and probe.modulate.r > 0.85, "Reduced press must keep a slight tint")
	mm.release()
	await frames(10)
	check(probe.scale.is_equal_approx(Vector2.ONE), "Reduced release must snap back")
	var panel_probe := Control.new()
	panel_probe.position = Vector2(320, 320)
	panel_probe.size = Vector2(200, 120)
	root.add_child(panel_probe)
	await frames(1)
	var pm = MotionScript.ensure(panel_probe)
	pm.slide_in(Vector2(28, 0), 240)
	await frames(2)
	check(panel_probe.position.x == 320.0, "Reduced slide must not move the panel")
	check(panel_probe.modulate.a < 1.0, "Reduced slide must fade from 0")
	await frames(12)
	check(panel_probe.modulate.a > 0.95, "Reduced slide fade should finish in about 110 ms")
	MotionScript.set_reduced(false)
	panel_probe.position = Vector2(320, 320)
	panel_probe.modulate.a = 1.0
	pm.slide_in(Vector2(28, 0), 240)
	check(panel_probe.position.x > 340.0 and panel_probe.modulate.a < 1.0, "Normal slide must start offset and faded")
	await frames(24)
	check(approx(panel_probe.position.x, 320.0, 0.5) and approx(panel_probe.modulate.a, 1.0, 0.02), "Normal slide should settle to base position and full alpha")
	var entry_probe := Control.new()
	entry_probe.position = Vector2(100, 400)
	entry_probe.size = Vector2(120, 80)
	root.add_child(entry_probe)
	await frames(1)
	var em = MotionScript.ensure(entry_probe)
	em.enter(14.0, 0.0, 240)
	check(entry_probe.position.y > 400.0 and entry_probe.modulate.a < 0.2, "Card entry must start 14 px low and faded")
	await frames(24)
	check(approx(entry_probe.position.y, 400.0, 0.5) and approx(entry_probe.modulate.a, 1.0, 0.02), "Card entry must settle at rest")
	var card_btn := Button.new()
	card_btn.name = "CardProbe"
	card_btn.text = "CARD"
	card_btn.position = Vector2(500, 200)
	card_btn.size = Vector2(160, 100)
	InterfaceStyle.apply_secondary(card_btn)
	root.add_child(card_btn)
	await frames(1)
	var cm = MotionScript.attach_card(card_btn)
	var base_style := card_btn.get_theme_stylebox("normal")
	cm.card_hover_in()
	await frames(24)
	check(approx(card_btn.position.y, 196.0, 0.6), "Card hover must lift -4 px, got y %.2f" % card_btn.position.y)
	var hovered_style := card_btn.get_theme_stylebox("normal")
	check(hovered_style is StyleBoxFlat and base_style is StyleBoxFlat and (hovered_style as StyleBoxFlat).border_color != (base_style as StyleBoxFlat).border_color, "Card hover must change the border toward solar")
	cm.card_hover_out()
	await frames(24)
	check(approx(card_btn.position.y, 200.0, 0.6), "Card hover out must return to rest")
	probe.queue_free()
	panel_probe.queue_free()
	entry_probe.queue_free()
	card_btn.queue_free()
	await frames(1)

	# ------------------------------------------------------------ 4. Help data
	section("help_content")
	var cats: Array = HelpContentScript.get_categories()
	check(cats == ["Quick Start", "Controls", "Flight", "Building", "Reference"], "Help categories must be exactly the five brief categories: " + str(cats))
	var articles: Array = HelpContentScript.get_articles()
	check(articles.size() >= 18, "Help should have substantial content, got %d articles" % articles.size())
	var by_id: Dictionary = {}
	for a in articles:
		var art := a as Dictionary
		for key in ["id", "category", "title", "steps", "diagram", "keywords"]:
			check(art.has(key), "Help article missing key %s: %s" % [key, str(art.get("id", "?"))])
		var aid := str(art.get("id", ""))
		by_id[aid] = art
		check(not aid.is_empty() and not str(art.get("title", "")).is_empty(), "Help article needs id and title")
		check(cats.has(str(art.get("category", ""))), "Help article category invalid: " + str(art.get("category", "")))
		check(not str(art.get("diagram", "")).is_empty(), "Help article needs a diagram: " + aid)
		var steps: Array = art.get("steps", [])
		check(not steps.is_empty(), "Help article needs steps: " + aid)
		var table_article := false
		for st0 in steps:
			if str(st0).contains("|"):
				table_article = true
		check(table_article or steps.size() <= 2, "Non-table Help article must stay at max 2 sentence cards: " + aid)
		check(not table_article or steps.size() <= 12, "Help table has too many rows: " + aid)
		for st in steps:
			var raw := str(st)
			var text := raw
			if raw.contains("|"):
				var cells := raw.split("|")
				text = str(cells[cells.size() - 1])
			check(sentence_count(text) <= 2, "Help card must have max 2 sentences (%s): %s" % [aid, raw])
			check(text.length() <= 110, "Help card line too long for 3 lines (%s): %s" % [aid, raw])
		check(not (art.get("keywords", []) as Array).is_empty(), "Help article needs keywords: " + aid)
	# Quick Start is exactly four one-sentence steps with diagrams.
	var quick: Array = HelpContentScript.articles_in_category("Quick Start")
	check(quick.size() == 4, "Quick Start must contain exactly 4 step articles, got %d" % quick.size())
	var quick_titles: Array = []
	for q in quick:
		var qa := q as Dictionary
		quick_titles.append(str(qa.get("title", "")))
		check((qa.get("steps", []) as Array).size() == 1, "Quick Start step must be one sentence: " + str(qa.get("title", "")))
		check(sentence_count(str((qa.get("steps", [""]) as Array)[0])) == 1, "Quick Start step must be exactly one sentence: " + str(qa.get("title", "")))
	check(quick_titles == ["Pick a rocket", "Check the pad", "Ignite and stage", "Reach orbit"], "Quick Start titles mismatch: " + str(quick_titles))
	# Controls touch + keyboard tables.
	for cid in ["controls_flight", "controls_menus"]:
		var cart: Dictionary = HelpContentScript.get_article(cid)
		check(not cart.is_empty(), "Controls article missing: " + cid)
		var has_table := true
		for st in cart.get("steps", []):
			if not str(st).contains("|"):
				has_table = false
		check(has_table, "Controls article must use icon/verb touch+keyboard table rows: " + cid)
	# Flight / Building / Reference coverage.
	var flight_titles: Array = []
	for a in HelpContentScript.articles_in_category("Flight"):
		flight_titles.append(str((a as Dictionary).get("title", "")))
	for want in ["Throttle", "Staging", "Map view", "Time warp", "Landing"]:
		check(flight_titles.has(want), "Flight Help missing topic: " + want)
	var build_titles: Array = []
	for a in HelpContentScript.articles_in_category("Building"):
		build_titles.append(str((a as Dictionary).get("title", "")))
	for want in ["Presets", "Part preview", "Ghost placement", "Stages"]:
		check(build_titles.has(want), "Building Help missing topic: " + want)
	var ref_titles: Array = []
	for a in HelpContentScript.articles_in_category("Reference"):
		ref_titles.append(str((a as Dictionary).get("title", "")))
	for want in ["Alert colors", "Symbols", "Units"]:
		check(ref_titles.has(want), "Reference Help missing topic: " + want)
	# Search covers titles, keywords and body; no match is empty.
	check(not HelpContentScript.search("throttle").is_empty() and HelpContentScript.search("throttle").any(func(x): return str((x as Dictionary).get("id", "")) == "flight_throttle"), "Search by title/keyword failed for throttle")
	check(HelpContentScript.search("apoapsis").any(func(x): return str((x as Dictionary).get("id", "")) == "flight_map"), "Search by body failed for apoapsis")
	check(HelpContentScript.search("100 km").any(func(x): return str((x as Dictionary).get("id", "")) == "quick_reach_orbit"), "Search by keyword failed for 100 km")
	check(HelpContentScript.search("zzzz-no-such-topic").is_empty(), "No-match search must return empty")
	# Every screen "?" and hint id resolves to an article.
	var screen_keys: Dictionary = HelpContentScript.SCREEN_ARTICLES
	for key in screen_keys.keys():
		check(HelpContentScript.has_article(str(screen_keys[key])), "Screen id %s points at missing Help article %s" % [str(key), str(screen_keys[key])])
	var hint_keys: Dictionary = HelpContentScript.HINT_ARTICLES
	for hid in ["steer", "throttle", "stage", "map", "warp", "lights", "target", "landing"]:
		check(hint_keys.has(hid) and HelpContentScript.has_article(str(hint_keys[hid])), "HUD hint %s has no Help article" % hid)
	check(HelpContentScript.category_list_text().contains("Quick Start") and HelpContentScript.category_list_text().contains("Reference"), "No-match category list must list all categories")

	# ------------------------------------------------------------ 5. Main UI
	section("no_instructional_copy")
	var menu_tscn := FileAccess.get_file_as_string("res://scenes/menu.tscn")
	check(menu_tscn.contains("New pilot? Open Help."), "Title screen should keep the one short Help hint line")
	check(not menu_tscn.contains("Tap a slot") and not menu_tscn.contains("W A S D") and not menu_tscn.contains("Hold THR") and not menu_tscn.contains("Mouse"), "menu.tscn still contains tutorial copy")
	var builder_src := FileAccess.get_file_as_string("res://scripts/rocket_builder.gd")
	check(not builder_src.contains("Tap a slot to add a part") and not builder_src.contains("ESC CLOSES") and not builder_src.contains("Choose an unlocked part"), "Builder still contains tutorial copy")
	var help_ctrl_src := FileAccess.get_file_as_string("res://scripts/menu_controller.gd")
	check(help_ctrl_src.contains("show_help_article") and help_ctrl_src.contains("screen_article"), "Menu must route Help links through article ids")

	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await tick(3)
	await frames(3)
	var gm: GameManager = main.get_node("GameManager")
	var menu: MenuController = main.get_node("UI/Menu")
	var hud = gm.hud_controller
	check(hud != null, "HUD controller missing")
	var help = menu.get_help_screen()
	check(help != null, "HelpScreen missing from ControlsPanel")
	# Backdrop exists behind the title panel and is tier-budgeted.
	var bd_menu = menu.get_ui_backdrop()
	check(bd_menu != null and bd_menu.estimated_draw_calls() <= 12, "Menu backdrop missing or over draw-call budget")
	var title_screen_node := menu.get_node_or_null("TitleScreen") as Control
	check(title_screen_node != null and bd_menu != null and bd_menu.get_index() < title_screen_node.get_index(), "Backdrop must sit behind the title screen")
	# Help/Controls sheet content is driven by HelpContent, old paragraph removed.
	var old_text := menu.get_node_or_null("ControlsPanel/Panel/VBox/Text") as Label
	check(old_text != null and old_text.visible == false and old_text.text == "", "Old Controls paragraph must be hidden and cleared")
	var help_title := menu.get_node_or_null("ControlsPanel/Panel/VBox/Title") as Label
	check(help_title != null and help_title.text == "HELP", "Controls sheet title must be HELP")

	section("help_screen_ui")
	check(menu.btn_controls_title != null and menu.btn_controls_title.text == "?", "Title Help button must be a '?'")
	check(menu.btn_open_controls_from_settings != null and str(menu.btn_open_controls_from_settings.text).contains("HELP"), "Settings Help button must open Help")
	var mc_help := _find_button(menu, "BtnMissionControlHelp")
	check(mc_help != null and mc_help.text == "?", "Mission Control header needs a '?' Help button")
	var hud_help_btn := _find_button(hud, "BtnControls")
	check(hud_help_btn != null and hud_help_btn.text == "?", "HUD Help button must be a '?'")
	check(hud._btn_hint_help != null and hud._btn_hint_help.text == "?", "HUD hint line needs its own '?' Help button")
	for hid in hud.HINT_IDS:
		var htxt: String = hud._hint_text(str(hid))
		check(htxt.length() > 0 and htxt.length() <= 90, "HUD hint %s too long: %s" % [str(hid), htxt])
		check(not htxt.contains("Tap a slot") and not htxt.contains("Press "), "HUD hint should be a short label, not an instruction: " + htxt)
	check(hud._hint_text("target").contains("100 km"), "HUD target hint must keep the 100 km target")
	# Open Help from the title "?" button at its deep link.
	menu.btn_controls_title.pressed.emit()
	await frames(2)
	check(menu.get_node("ControlsPanel").visible, "Title '?' must open Help")
	check(help.get_current_article_id() == HelpContentScript.screen_article("title"), "Title '?' opened wrong article: " + help.get_current_article_id())
	check(help.get_current_category() == "Quick Start", "Title Help should land in Quick Start")
	check(help.get_topic_chips() != null and help.get_topic_chips().get_child_count() >= 4, "Quick Start needs topic shortcut chips")
	check(help.get_current_article_id() == "quick_pick_rocket", "Quick Start default article mismatch")
	var diagram := _find_label(help, "HelpReaderTitle")
	check(diagram != null and diagram.text == "Pick a rocket", "Help reader title wrong")
	# Search filters titles, keywords and body; no match shows "No match" + categories.
	help.set_search("zzzz-no-such-topic")
	await frames(2)
	var no_match: Label = help.get_no_match_label()
	var cats_lbl: Label = help.get_categories_label()
	check(no_match != null and no_match.visible and no_match.text == "No match", "Search with no results must show 'No match'")
	check(cats_lbl != null and cats_lbl.visible, "No-match state must show the category list")
	for cat_name in cats:
		check(cats_lbl != null and cats_lbl.text.contains(str(cat_name)), "No-match category list missing: " + str(cat_name))
	check(help.get_article_buttons().is_empty(), "No-match search must hide article buttons")
	help.set_search("landing")
	await frames(2)
	check(not no_match.visible and help.get_visible_article_ids().has("flight_landing"), "Search 'landing' should return the landing article")
	check(help.get_article_buttons().size() >= 1, "Search results should show article buttons")
	help.set_search("")
	await frames(2)
	help.open_article("building_ghost", false)
	await frames(2)
	check(help.get_current_article_id() == "building_ghost" and help.get_current_category() == "Building", "Deep link to building_ghost failed")
	check(help.get_diagram_kind() == "ghost", "Ghost article diagram kind wrong: " + help.get_diagram_kind())
	check(help.get_last_entered_steps() >= 2, "Ghost article should render two step cards")
	help.open_article("controls_flight", false)
	await frames(2)
	var step_cards: Array = help._reader_steps.get_children()
	check(step_cards.size() >= 6, "Controls table should render rows")
	var table_ok := true
	for card in step_cards:
		var row := (card as Control).get_node_or_null("Row")
		if row == null or row.get_child_count() != 3:
			table_ok = false
	check(table_ok, "Controls article must render keyboard + touch table columns")
	# Tab pill slides when switching category on the compact bar.
	help._on_category_pressed("Reference")
	await frames(2)
	check(help.get_current_category() == "Reference" and help.get_current_article_id() == "ref_alerts", "Category switch to Reference failed")
	check(help.get_diagram_kind() == "colors", "Reference diagram did not update")
	check(menu.get_ui_backdrop().ui_paused, "Backdrop must pause while Help is open")
	# Close Help with Escape path.
	menu.show_controls(false)
	await frames(2)
	check(not menu.get_node("ControlsPanel").visible, "Help did not close cleanly")
	check(not menu.get_ui_backdrop().ui_paused, "Backdrop must resume after Help closes")
	# Title button also works from Pause's Help entry.
	menu.btn_controls_pause.pressed.emit()
	await frames(2)
	check(menu.get_node("ControlsPanel").visible and help.get_current_article_id() == "controls_flight", "Pause Help must open the flight controls article")
	menu.show_controls(false)
	await frames(2)

	# ------------------------------------------------------------ 6. Builder
	section("builder_card_thumbnails")
	menu._open_builder("title")
	await frames(3)
	var b = menu._builder
	check(b != null and b.visible, "Builder did not open")
	check(b.find_child("Backdrop", true, false) != null, "Builder must use the shared baked backdrop")
	check(b.get_part_info_card().find_children("*", "SubViewport", true, false).is_empty(), "Part info card must not use a SubViewport")
	var palette_node := b.find_child("PalettePanel", true, false)
	check(palette_node != null and palette_node.find_children("*", "SubViewport", true, false).is_empty(), "Palette/thumbnails must not use live SubViewports")
	var b_help_btn := _find_button(b, "BtnBuilderHelp")
	check(b_help_btn != null and b_help_btn.text == "?", "Builder header needs a '?' Help button")
	for pid in all_ids:
		var tex: Texture2D = b.get_part_thumbnail(str(pid))
		check(tex != null, "Runtime thumbnail missing for " + str(pid))
	check(b.get_thumbnail_fallback_count() == 0, "All 30 thumbnails should load from disk without fallback, got %d" % b.get_thumbnail_fallback_count())
	# Missing file fallback is cached once, never per-call.
	var fb1: Texture2D = b.get_part_thumbnail("__missing_part_id__")
	var fb2: Texture2D = b.get_part_thumbnail("__missing_part_id__")
	check(fb1 != null and fb2 != null and fb1 == fb2, "Missing thumbnail fallback must be cached once")
	check(b.get_thumbnail_fallback_count() == 1, "Fallback should be captured once per part id, got %d" % b.get_thumbnail_fallback_count())
	# Open palette on a fresh empty stack: preview starts at the first build slot.
	b.clear_stack()
	await frames(2)
	b.open_slot_palette("booster_engine")
	await frames(3)
	var card: PanelContainer = b.get_part_info_card()
	check(card != null and card.visible, "Part info card must appear when a palette slot preview opens")
	check(b.is_compact_layout() == false, "Builder should be desktop at the main window size")
	check(approx(card.size.x, 260.0, 1.0) and approx(card.size.y, 208.0, 2.0), "Desktop info card must be 260 px wide, got %s" % str(card.size))
	var card_thumb: TextureRect = b._card_thumb as TextureRect
	check(card_thumb != null and card_thumb.texture != null, "Info card needs a thumbnail")
	check(b._card_thumb_pad.size.x >= 96.0 and b._card_thumb_pad.size.x <= 128.0, "Card thumbnail pad must be 96-128 px, got %.1f" % b._card_thumb_pad.size.x)
	check(b._card_name != null and b._card_name.get_theme_font_size("font_size") == 17, "Card name must be ivory 17 pt")
	check(b._card_name != null and not b._card_name.text.is_empty() and b._card_name.text == str(PartCatalogScript.get_part("booster_engine", b._preview_part_id).get("name", "")), "Card name must match the previewed part")
	check(b._card_role != null and not b._card_role.text.is_empty() and not b._card_role.text.contains("\n") and b._card_role.text.length() <= 40, "Card role line must be one short line: " + (b._card_role.text if b._card_role != null else "<null>"))
	check(b.get_part_card_stat_count() >= 2 and b.get_part_card_stat_count() <= 4, "Card needs 2-4 stats, got %d" % b.get_part_card_stat_count())
	check(b._card_stats.get_child_count() == b.get_part_card_stat_count(), "Card stat rows mismatch")
	for row in b._card_stats.get_children():
		var r := row as HBoxContainer
		check(r.get_node_or_null("Lbl") != null and r.get_node_or_null("Bar") is ProgressBar and r.get_node_or_null("Value") is Label, "Each stat row needs label, bar and mono value")
		check(not str((r.get_node("Value") as Label).text).is_empty(), "Stat row value must not be empty")
		var bar := r.get_node("Bar") as ProgressBar
		check(bar.value >= 0.0 and bar.value <= 1.0, "Stat bar value must be 0-1")
	check(b._btn_card_place != null and str(b._btn_card_place.text).to_upper() == "PLACE", "Info card needs the primary Place button")
	check(b._btn_card_help != null and b._btn_card_help.text == "?", "Info card needs a '?' Help button")
	# Every category yields a 2-4 stat card and a valid ghost in its own slot.
	var first_engine := str(PartCatalogScript.get_part_ids("booster_engine")[0])
	for cat in PartCatalogScript.get_categories():
		var cat_s := str(cat)
		var pid_s := b._first_free_part(cat_s)
		var okp: bool = b.preview_part(cat_s, pid_s, GhostServiceScript.slot_for_category(cat_s), true)
		check(okp, "preview_part failed for category " + cat_s)
		check(b.get_part_card_stat_count() >= 2 and b.get_part_card_stat_count() <= 4, "Category %s card stat count out of range: %d" % [cat_s, b.get_part_card_stat_count()])
		check(b._ghost_valid, "Own-slot preview should be valid for category " + cat_s)
		check(not b._btn_card_place.disabled, "Place should be enabled for valid preview in " + cat_s)
	check(b._card_thumb.texture != null, "Livery card thumbnail missing")

	section("builder_ghost")
	b.clear_stack()
	await frames(2)
	b.open_slot_palette("booster_engine")
	await frames(3)
	check(b._preview_part_id == first_engine, "Empty booster engine slot should preview the first unlocked part, got " + b._preview_part_id)
	check(b._ghost_slot == "booster_engine" and b._ghost_valid, "First preview should snap to booster_engine and be valid")
	var ghost = b.get_ghost_node()
	check(ghost != null and ghost.name == "Ghost", "Ghost node missing")
	check(ghost.get_parent() == b._preview, "Ghost node must live under the stack preview")
	check(ghost.visible, "Ghost must be visible while a part is previewed")
	check(ghost is Control, "GhostOverlay is a visual Control on the preview")
	check(not ghost.is_processing(), "Ghost must not process scripts")
	check(not bool(ghost.get("has_collisions")) and not bool(ghost.get("has_physics")) and not bool(ghost.get("script_processing")), "Ghost must have no collisions/physics/scripts")
	check(approx(float(ghost.get("albedo").a), 0.45, 0.001) and approx(float(ghost.get("emission_energy")), 0.6, 0.001) and approx(float(ghost.get("rim_energy")), 0.6, 0.001) and bool(ghost.get("shadows_off")), "Ghost material values must be alpha 0.45, emission/rim 0.6, shadows off")
	check(bool(ghost.get("has_connector_target")), "Ghost must draw the parent connector highlight")
	check(int(ghost.get("stage")) == 1, "Ghost stage badge should be stage 1 for booster engine")
	var valid_rim: Color = ghost.get_rim_color()
	check(valid_rim.is_equal_approx(GhostServiceScript.SOLAR) or valid_rim.is_equal_approx(GhostServiceScript.PHOSPHOR), "Valid ghost rim must be solar or phosphor")
	# Invalid target: nose part into booster tank slot -> alert rim + Place disabled.
	var nose_id := str(PartCatalogScript.get_part_ids("nose")[0])
	var before_nose := b.get_current_design().get_slot_id("nose")
	b.preview_part("nose", nose_id, "booster_tank", true)
	await frames(1)
	check(not b._ghost_valid, "Wrong-slot preview must be invalid")
	check(b._btn_card_place.disabled, "Place must be disabled when the ghost is invalid")
	check(ghost.get_rim_color().is_equal_approx(GhostServiceScript.ALERT), "Invalid ghost rim must be alert")
	check(not b.place_previewed_part(), "place_previewed_part must refuse an invalid preview")
	check(b.get_current_design().get_slot_id("nose") == before_nose, "Invalid preview must not change the design")
	# Pure GhostService rules.
	var fresh = RocketDesignScript.new()
	var gs_valid: Dictionary = GhostServiceScript.ghost_state(fresh, "booster_engine", first_engine)
	check(bool(gs_valid.get("valid", false)) and str(gs_valid.get("slot", "")) == "booster_engine" and int(gs_valid.get("stage", 0)) == 1, "GhostService valid state wrong")
	check(not GhostServiceScript.can_place(fresh, "nose", nose_id, "booster_tank"), "GhostService can_place must reject wrong slot")
	check(GhostServiceScript.can_place(fresh, "nose", nose_id, "nose"), "GhostService can_place must accept own slot")
	check(not GhostServiceScript.can_place(fresh, "nose", "__missing__", "nose"), "GhostService can_place must reject unknown part")
	check(not GhostServiceScript.can_place(fresh, "livery", str(PartCatalogScript.get_part_ids("livery")[0]), "nose"), "GhostService snap must reject mismatched slot")
	var gs_bad: Dictionary = GhostServiceScript.ghost_state(fresh, "nose", nose_id, "booster_tank")
	check(not bool(gs_bad.get("valid", true)) and str(gs_bad.get("reason", "")) != "" and (gs_bad.get("color") as Color).is_equal_approx(GhostServiceScript.ALERT), "GhostService invalid state needs alert color and reason")

	section("builder_consecutive_place")
	# Fresh empty stack: consecutive Place taps walk the build order and land on the right nodes.
	b.clear_stack()
	await frames(2)
	b.open_slot_palette("booster_engine")
	await frames(3)
	var expected_slots := ["booster_engine", "booster_tank", "ship_engine", "ship_tank"]
	var placed_categories: Array = []
	for i in 3:
		var cat: String = str(b._preview_category)
		var pid_placed: String = str(b._preview_part_id)
		var slot_now: String = str(b._ghost_slot)
		check(slot_now == expected_slots[i], "Consecutive preview slot %d should be %s, got %s" % [i, expected_slots[i], slot_now])
		var placed_ok: bool = b.place_previewed_part()
		check(placed_ok, "Consecutive Place %d failed" % i)
		placed_categories.append(cat)
		check(b.get_current_design().get_slot_id(slot_now) == pid_placed or b.get_current_design().get_slot_id(cat) == pid_placed, "Placed part %d did not land in %s" % [i, slot_now])
		await frames(1)
	check(b.get_current_design().get_slot_id("booster_engine") != "", "booster_engine should be filled after consecutive placements")
	check(b.get_current_design().get_slot_id("booster_tank") != "", "booster_tank should be filled after consecutive placements")
	check(b.get_current_design().get_slot_id("ship_engine") != "", "ship_engine should be filled after consecutive placements")
	check(b._ghost_slot == "ship_tank", "Ghost should advance to ship_tank after 3 placements, got " + b._ghost_slot)
	check(b._preview_category == "ship_tank" and b._ghost_valid, "Ghost after consecutive placements should preview ship_tank")
	# Pure planner maps each request to its right slot.
	var pd = RocketDesignScript.new()
	var nose_before: String = pd.get_slot_id("nose")
	var plan: Array = GhostServiceScript.plan_consecutive(pd, [
		{"category": "booster_engine", "part_id": first_engine},
		{"category": "booster_tank", "part_id": b._first_free_part("booster_tank")},
		{"category": "ship_engine", "part_id": b._first_free_part("ship_engine")},
		{"category": "nose", "part_id": nose_id, "slot": "booster_tank"},
	])
	check(plan == ["booster_engine", "booster_tank", "ship_engine", ""], "plan_consecutive slots wrong: " + str(plan))
	check(pd.get_slot_id("booster_tank") == b._first_free_part("booster_tank"), "plan_consecutive wrote booster_tank wrong")
	check(pd.get_slot_id("nose") == nose_before, "plan_consecutive accepted an invalid slot")
	# Full stack: next_slot_in_order still moves the ghost to the next slot.
	var full_d = RocketDesignScript.new()
	for cat2 in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]:
		full_d.set_slot_id(str(cat2), str(PartCatalogScript.get_part_ids(str(cat2))[0]))
	check(GhostServiceScript.next_free_slot(full_d) == "", "Full design should have no free slot")
	check(GhostServiceScript.next_slot_in_order("booster_engine") == "booster_tank" and GhostServiceScript.next_slot_in_order("livery") == "booster_engine", "next_slot_in_order wrap wrong")

	section("builder_compact_card")
	b.set_anchors_preset(Control.PRESET_TOP_LEFT)
	b.position = Vector2.ZERO
	b.size = Vector2(844, 390)
	await frames(3)
	b._apply_layout()
	await frames(3)
	b.open_slot_palette("booster_engine")
	await frames(3)
	b._apply_layout()
	await frames(2)
	check(b.is_compact_layout(), "Builder should be compact at 844x390")
	check(card.visible, "Compact part card should be visible")
	check(card.size.y >= 136.0 and card.size.y <= 144.0, "Phone card should be about 140 px tall, got %.1f" % card.size.y)
	var card_rect := card.get_global_rect()
	var b_rect := Rect2(Vector2.ZERO, Vector2(844, 390))
	check(card_rect.position.y + card_rect.size.y <= 390.0 + 1.0 and card_rect.position.x >= -1.0 and card_rect.position.x + card_rect.size.x <= 845.0, "Phone card must sit inside the builder bottom: %s" % str(card_rect))
	var palette_panel := b.find_child("PalettePanel", true, false) as Control
	check(palette_panel != null and card_rect.intersects(palette_panel.get_global_rect()), "Phone card must sit over the palette")
	check(b._btn_card_place.size.x >= 88.0 and b._btn_card_place.size.y >= 88.0 and b._btn_card_help.size.x >= 88.0 and b._btn_card_help.size.y >= 88.0, "Phone card buttons must stay >= 88 px")
	check(b._card_thumb_pad.size.x >= 96.0 and b._card_thumb_pad.size.x <= 128.0, "Phone card thumbnail should stay 96-128 px")
	check(b.get_part_card_stat_count() >= 2 and b.get_part_card_stat_count() <= 4, "Phone card stats missing")
	# Restore desktop size and open Help from the builder "?".
	b.size = Vector2(1280, 720)
	await frames(3)
	b._apply_layout()
	await frames(2)
	b_help_btn.pressed.emit()
	await frames(3)
	check(menu.get_node("ControlsPanel").visible, "Builder '?' must open Help")
	check(help.get_current_article_id() == HelpContentScript.screen_article("builder"), "Builder '?' opened wrong article: " + help.get_current_article_id())
	check(b._backdrop != null and b._backdrop.ui_paused, "Builder backdrop must pause while Help is open over it")
	check(menu.get_node("ControlsPanel").get_index() > b.get_index(), "Help sheet must sit above the builder")
	b._btn_card_help.pressed.emit()
	await frames(2)
	check(help.get_current_article_id() == HelpContentScript.screen_article("builder_part_card"), "Card '?' opened wrong article: " + help.get_current_article_id())
	menu.show_controls(false)
	await frames(2)
	check(not b._backdrop.ui_paused, "Builder backdrop should resume after Help closes")
	check(b._lbl_stack_hint == null or b._lbl_stack_hint.text == "" or not b._lbl_stack_hint.text.contains("Tap a slot"), "Builder stack hint must not be a tutorial paragraph")
	b.close_builder()
	await frames(2)

	# ------------------------------------------------------------ 7. HUD pause
	section("hud_help_pauses_sim")
	gm.start_mission()
	await frames(4)
	check(hud.open_help("flight_landing"), "HUD open_help returned false")
	await frames(2)
	check(menu.get_node("ControlsPanel").visible, "HUD Help must open the Help sheet")
	check(help.get_current_article_id() == "flight_landing", "HUD Help opened wrong article: " + help.get_current_article_id())
	check(gm.is_paused, "Help opened from the HUD must pause the simulation")
	menu.handle_escape()
	await frames(2)
	check(not menu.get_node("ControlsPanel").visible, "Escape must close Help first")
	check(not gm.is_paused, "Closing Help must resume the simulation")
	# Restore/reset user data touched by the checks.
	main.queue_free()
	await frames(2)
	preload("res://scripts/save_store.gd").delete_file()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	MotionScript.set_reduced(false)

	print("ROUND11_UI_FEEL_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " sections=%d/%d checks=%d failures=%s" % [sections_run, sections_run, checks, str(failures)])
	quit(0 if failures.is_empty() else 1)
