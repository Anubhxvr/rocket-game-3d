extends SceneTree
## Round 7 UI/UX redesign checks: First Light palette/type/motion, title scene
## budget and fade, title/mission control content, Simple/Pro HUD layouts at
## 844x390 / 1280x720 / 1565x720, touch safe areas and >=88 px targets, QA
## m1/m3/m4/m6/m7/m9, 8 hints (<=90 chars, active mission target), results
## sequence and copy, builder Hangar 3D preview via VehicleVisuals, settings
## tabs + Haptics/Test, audio buses unchanged, and R5 map skin.

const InterfaceStyle = preload("res://scripts/interface_style.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const OrbitMapScript = preload("res://scripts/orbit_map.gd")

const PALETTE := {
	"VOID": "0a0908", "BASE": "121110", "PANEL": "1c1a18", "RAISED": "2a2623",
	"HAIRLINE": "3d3832", "IVORY": "f4eee4", "SAND": "c4b9a8", "MUTED": "988e80",
	"SOLAR": "ffb454", "EMBER": "ff7a45", "PHOSPHOR": "74e0a8", "CAUTION": "ffc857",
	"ALERT": "ff5c5c", "SKY": "8fc7e8",
}

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame

func approx(a: float, b: float, tol: float = 1.5) -> bool:
	return absf(a - b) <= tol

func rect_inside(inner: Rect2, outer: Rect2, margin: float = 1.0) -> bool:
	return inner.position.x >= outer.position.x - margin and inner.position.y >= outer.position.y - margin \
		and inner.end.x <= outer.end.x + margin and inner.end.y <= outer.end.y + margin

func rects_overlap(a: Rect2, b: Rect2, margin: float = 1.0) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin \
		and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin

func no_bang(s: String) -> bool:
	return not s.contains("!")

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.reload()
	# --- 1. Palette, fonts, type scale, motion --------------------------------
	var style_script: Script = InterfaceStyle
	var style_consts: Dictionary = style_script.get_script_constant_map()
	for key in PALETTE.keys():
		var c: Color = style_consts[key] as Color
		check(c.to_html(false).to_lower() == str(PALETTE[key]), "Palette %s mismatch: %s" % [key, c.to_html(false)])
	check(approx(InterfaceStyle.GLASS.a, 0.80, 0.01), "Glass alpha must be 0.80: %.2f" % InterfaceStyle.GLASS.a)
	check(FileAccess.file_exists(InterfaceStyle.FONT_DISPLAY), "Space Grotesk font missing")
	check(FileAccess.file_exists(InterfaceStyle.FONT_BODY), "Inter font missing")
	check(FileAccess.file_exists(InterfaceStyle.FONT_MONO), "JetBrains Mono font missing")
	check(InterfaceStyle.display_font(600) != null and InterfaceStyle.body_font(400) != null and InterfaceStyle.mono_font(500) != null, "Fonts did not load")
	# Exported builds pack imported .fontdata only: fonts must load via ResourceLoader
	# (remapped .ttf path), and raw .ttf files are kept as a non-resource fallback.
	var style_source := FileAccess.get_file_as_string("res://scripts/interface_style.gd")
	check(style_source.contains("ResourceLoader.load(path)"), "Font loader must prefer ResourceLoader for exported builds")
	var presets_text := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(presets_text.contains("include_filter=\"assets/fonts/*.ttf"), "Export presets must include raw .ttf fonts as non-resource fallback")
	for font_path in [InterfaceStyle.FONT_DISPLAY, InterfaceStyle.FONT_BODY, InterfaceStyle.FONT_MONO]:
		var loaded_font: FontFile = InterfaceStyle._load_font(font_path)
		check(loaded_font != null, "Font resource failed to load: " + font_path)
		if loaded_font != null:
			check(not loaded_font.get_font_name().is_empty(), "Font resource has no family name: " + font_path)
			check(loaded_font.get_font_name().length() > 0 and loaded_font.has_char("A".unicode_at(0)), "Font resource cannot render text: " + font_path)
		check(InterfaceStyle._load_font(font_path) == loaded_font, "Font resource must be cached: " + font_path)
	var scale_expected := {
		"DISPLAY_XL": 44, "DISPLAY_XL_LH": 64, "DISPLAY_L": 32, "DISPLAY_L_LH": 40,
		"DISPLAY_M": 24, "DISPLAY_M_LH": 28, "TITLE": 20, "TITLE_LH": 22,
		"BODY": 17, "BODY_LH": 17, "LABEL": 13, "LABEL_SM": 11,
		"NUM_XL": 44, "NUM_XL_LH": 52, "NUM_LG": 28, "NUM_LG_LH": 32,
		"NUM_MD": 20, "NUM_MD_LH": 22, "NUM_SM": 15, "NUM_SM_LH": 16,
	}
	for k in scale_expected.keys():
		check(int(style_consts[k]) == int(scale_expected[k]), "Type token %s wrong: %s" % [k, str(style_consts[k])])
	check(InterfaceStyle.MOTION == [0, 100, 180, 280, 450, 900, 1300, 2000], "Motion tokens wrong: " + str(InterfaceStyle.MOTION))
	check(InterfaceStyle.MOTION_TITLE_FADE == 900, "Title fade token must be 900 ms")

	# --- 2. Instantiate main scene --------------------------------------------
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await tick(3)
	await process_frame
	var gm: GameManager = main.get_node("GameManager")
	var hud: HUDController = main.get_node("UI/HUD")
	var menu: MenuController = main.get_node("UI/Menu")
	var tc = hud.get_node_or_null("TouchControls")
	check(tc != null, "TouchControls missing")

	# --- 3. First Light title scene budget, motion, fade -----------------------
	var ts = menu.title_scene
	check(ts != null, "TitleScene missing")
	if ts != null:
		var b: Dictionary = ts.get_budget()
		check(int(b.get("triangles", 999999)) <= 25000, "Title triangles over budget: %s" % str(b.get("triangles")))
		check(int(b.get("triangles", 0)) > 0, "Title scene has no procedural geometry")
		check(int(b.get("particles", 999)) <= 60, "Title particles over 60: %s" % str(b.get("particles")))
		check(int(b.get("shadowed_lights", 0)) == 1, "Title must have exactly 1 shadowed light: %s" % str(b.get("shadowed_lights")))
		check(not bool(b.get("ssao_enabled", true)), "Title scene must not use SSAO")
		check(approx(float(b.get("camera_crane_ratio", 0.0)), 0.025, 0.0001), "Camera crane must be 2.5%")
		check(approx(float(b.get("camera_crane_period_s", 0.0)), 24.0, 0.001), "Camera crane period must be 24 s")
		check(approx(float(b.get("ignite_push_ratio", 0.0)), 0.28, 0.001), "Ignite push must be +28%")
		check(approx(float(b.get("ignite_push_duration_s", 0.0)), 1.2, 0.001), "Ignite push must be 1.2 s")
		check(bool(b.get("earth_limb", false)) and bool(b.get("sun", false)) and bool(b.get("stars", false)), "Title scene missing Earth/sun/stars")
		check(ts.get_node_or_null("TitleViewport/TitleCamera") != null, "Title camera missing")
		# Camera crane and ignite push actually move the camera.
		ts.reset_time(0.0)
		var p0: Vector3 = ts.get_camera_position()
		ts.reset_time(12.0)
		var p12: Vector3 = ts.get_camera_position()
		check(p12.distance_to(p0) > 0.01, "Camera crane did not move at 12 s")
		ts.reset_time(20.0 + 1.2)
		var p_ign: Vector3 = ts.get_camera_position()
		check(p_ign.distance_to(p12) > 0.1, "Ignite push did not move the camera")
		ts.reset_time(0.0)
	check(menu.get_title_fade_ms() == 900, "Title fade must be 900 ms")
	# Title copy, Continue/New and mission cards.
	var title_lbl := menu.get_node_or_null("TitleScreen/Panel/VBox/Title") as Label
	check(title_lbl != null and title_lbl.text == "AETHER SPACE PROGRAM", "Title label wrong")
	var eyebrow := menu.get_node_or_null("TitleScreen/Panel/VBox/Eyebrow") as Label
	check(eyebrow != null and eyebrow.text.to_upper().contains("FIRST LIGHT"), "First Light eyebrow missing")
	check(menu.btn_launch != null and menu.btn_launch.text.begins_with("Continue · "), "Continue button missing")
	check(menu.btn_new != null and menu.btn_new.text == "NEW", "New button missing")
	check(menu.mission_cards != null and menu.mission_cards.get_child_count() >= 3, "Mission cards missing on title")
	if menu.mission_cards != null:
		var cards := menu.mission_cards.get_children()
		var active_found := false
		for card in cards:
			if not (card is Button):
				continue
			check(card.has_meta("target") and card.has_meta("vehicle") and card.has_meta("best") and card.has_meta("locked"), "Mission card missing target/vehicle/best/locked metadata")
			check(str(card.text).contains("Target:") and str(card.text).contains("Vehicle:"), "Mission card copy incomplete: " + str(card.text))
			if bool(card.get_meta("active", false)):
				active_found = true
		check(active_found, "No active mission card marked")
	# Title fades in from alpha 0 over 900 ms.
	menu.show_title(true)
	await process_frame
	var title_root := menu._r18_title.root as Control
	check(title_root != null and title_root.modulate.a < 1.0, "Title did not start faded in")
	await create_timer(1.0).timeout
	check(title_root != null and approx(title_root.modulate.a, 1.0, 0.02), "Title fade did not finish: %.2f" % (title_root.modulate.a if title_root != null else -1.0))
	check(ts != null and ts.visible, "Title scene not active on title")
	# Copy/tone: no exclamation marks in title/menu labels and buttons.
	var bad_copy: Array = []
	for path in ["TitleScreen/Panel/VBox/Title", "TitleScreen/Panel/VBox/Eyebrow", "TitleScreen/Panel/VBox/Subtitle", "TitleScreen/Panel/VBox/BtnLaunch", "TitleScreen/Panel/VBox/SecondaryRow/BtnNew", "TitleScreen/Panel/VBox/LblMissionInfo", "TitleScreen/Panel/VBox/LblRocketInfo"]:
		var n := menu.get_node_or_null(path)
		if n is Label and not no_bang((n as Label).text):
			bad_copy.append(path)
		if n is Button and not no_bang((n as Button).text):
			bad_copy.append(path)
	check(bad_copy.is_empty(), "Exclamation mark in title copy: " + str(bad_copy))

	# --- 4. Mission Control: active mission card + single primary Fly --------
	menu._open_mission_control()
	await process_frame
	var mc: Control = menu._mission_control
	check(mc != null and mc.visible, "Mission Control did not open")
	if mc != null:
		var tgt := mc.find_child("LblActiveTarget", true, false) as Label
		var veh := mc.find_child("LblActiveVehicle", true, false) as Label
		var best := mc.find_child("LblActiveBest", true, false) as Label
		var locked := mc.find_child("LblActiveLocked", true, false) as Label
		check(tgt != null and tgt.text.contains("Target:"), "Mission Control target missing: " + (tgt.text if tgt != null else "<null>"))
		check(veh != null and veh.text.contains("Vehicle:"), "Mission Control vehicle missing")
		check(best != null and best.text.contains("Best:"), "Mission Control best missing")
		check(locked != null and locked.text != "", "Mission Control locked state missing")
		var fly := mc.find_child("BtnLaunchSelected", true, false) as Button
		var build := mc.find_child("BtnBuildRocket", true, false) as Button
		check(fly != null and fly.text == "FLY", "Mission Control primary Fly missing")
		check(build != null and build.text == "BUILDER", "Mission Control secondary Builder missing")
		check(fly != null and no_bang(fly.text) and no_bang(build.text if build != null else ""), "Mission Control copy has exclamation mark")
	check(menu.handle_escape(), "Esc did not close Mission Control")
	await process_frame
	check(mc != null and not mc.visible, "Mission Control still visible after Esc")

	# --- 5. Settings tabs, Audio/Haptics, buses/limiter unchanged -------------
	check(AudioManagerScript.BUS_NAMES == ["Master", "Music", "SFX", "Engine", "UI", "Voice"], "Audio buses changed")
	check(AudioServer.get_bus_index("Ambience") == -1, "Ambience bus must not exist")
	var master_idx := AudioServer.get_bus_index("Master")
	var last_fx: AudioEffect = AudioServer.get_bus_effect(master_idx, AudioServer.get_bus_effect_count(master_idx) - 1) if master_idx >= 0 and AudioServer.get_bus_effect_count(master_idx) > 0 else null
	check(last_fx is AudioEffectHardLimiter, "Master limiter missing")
	if last_fx is AudioEffectHardLimiter:
		check(approx((last_fx as AudioEffectHardLimiter).ceiling_db, -0.3, 0.01), "Limiter ceiling changed")
	menu.show_pause(true)
	menu._on_settings_pressed()
	await process_frame
	check(menu.settings_panel != null and menu.settings_panel.visible, "Settings panel did not open")
	check(menu.btn_tab_audio != null and menu.btn_tab_video != null and menu.btn_tab_controls != null and menu.btn_tab_accessibility != null, "Settings tabs missing")
	var vbox := menu.get_node_or_null("PauseMenu/SettingsPanel/Panel/VBox")
	if vbox != null:
		for tab in [["audio", ["RowMaster", "RowMusic", "RowSfx", "CheckMute", "HapticsRow"]], ["video", ["BtnQualityLow", "BtnQualityBalanced", "BtnQualityHigh", "HudRow"]], ["controls", ["LblControlsSummary", "BtnOpenControlsFromSettings"]], ["accessibility", ["CheckReduceMotion", "CheckShake", "BtnReplayHints"]]]:
			menu._on_tab_pressed(str(tab[0]))
			check(menu._settings_tab == str(tab[0]), "Settings tab did not switch: " + str(tab[0]))
			for child_name in tab[1]:
				var c := vbox.get_node_or_null(str(child_name)) as Control
				check(c != null, "Settings row missing: " + str(child_name))
				check(c != null and c.visible, "Settings row hidden on its tab: %s/%s" % [str(tab[0]), str(child_name)])
	menu._on_tab_pressed("audio")
	check(menu.check_haptics != null and menu.btn_haptics_test != null, "Haptics row missing")
	check(menu.check_haptics != null and menu.check_haptics.text.to_lower().contains("haptic"), "Haptics checkbox label missing")
	check(menu.btn_haptics_test != null and menu.btn_haptics_test.text.to_lower().contains("test"), "Haptics test button missing")
	var hb_before := SettingsStore.haptics_enabled()
	menu._on_haptics_toggled(not hb_before)
	check(SettingsStore.haptics_enabled() == (not hb_before), "Haptics toggle did not persist")
	menu._on_haptics_toggled(hb_before)
	menu._on_haptics_test_pressed()
	check(menu.btn_haptics_test.has_meta("haptics_test_ok"), "Haptics test did not report result")
	# Esc from Pause -> Settings returns to Pause (QA m6).
	check(menu.settings_panel.visible and menu.get_node("PauseMenu").visible, "Pause/Settings not visible")
	check(menu.handle_escape(), "Esc in Settings was not consumed")
	await process_frame
	check(not menu.settings_panel.visible and menu.get_node("PauseMenu").visible, "Esc Settings did not return to Pause")
	menu.show_pause(false)

	# --- 6. Results redesign sequence, copy, held outcome ---------------------
	menu.set_result_context({
		"flight_profile": "orbit", "ship_state": "STABLE_ORBIT",
		"orbit_apoapsis_km": 100.2, "orbit_periapsis_km": 99.8,
		"hold_time_s": 2.5, "xp_gained": 120, "xp_after": 120, "rank": "Cadet",
		"mission_name": "Earth Orbit", "planet_name": "Earth",
	})
	menu.show_results(true, 180.0, 50000.0, 40000.0, true, true)
	await process_frame
	var res_title := menu.get_node_or_null("ResultsScreen/Panel/VBox/LblResultTitle") as Label
	check(res_title != null and res_title.text == "MISSION SUCCESS", "Results title wrong: " + (res_title.text if res_title != null else "<null>"))
	check(menu.outcome_card != null and menu.outcome_card.visible, "Outcome card missing")
	check(menu.lbl_outcome_headline != null and menu.lbl_outcome_headline.text == "Booster recovered. Starship in orbit.", "Outcome headline wrong: " + (menu.lbl_outcome_headline.text if menu.lbl_outcome_headline != null else "<null>"))
	check(menu.lbl_outcome_headline != null and no_bang(menu.lbl_outcome_headline.text), "Outcome headline has exclamation mark")
	check(menu.lbl_result_cause != null and no_bang(menu.lbl_result_cause.text), "Result cause has exclamation mark")
	check(menu.lbl_result_next != null and no_bang(menu.lbl_result_next.text), "Result next step has exclamation mark")
	check(menu.stats_row != null and menu.lbl_stat_time != null and menu.lbl_stat_time.text.contains("TIME"), "Stats row missing")
	check(menu.btn_next_step != null and menu.btn_next_step.text != "" and menu.btn_restart_results != null, "Replay/next buttons missing")
	check(approx(menu.get_results_sequence_duration(), 3.2, 0.01), "Results sequence must be ~3.2 s")
	check(menu.is_results_sequence_active(), "Results sequence not active")
	check(menu.outcome_card.modulate.a < 0.5, "Outcome card should fade in, alpha=%.2f" % menu.outcome_card.modulate.a)
	menu._update_results_sequence(1.0)
	check(menu.is_results_sequence_active() and menu.outcome_card.modulate.a > 0.5, "Results sequence did not progress")
	menu._update_results_sequence(2.5)
	check(not menu.is_results_sequence_active(), "Results sequence did not finish")
	check(approx(menu.outcome_card.modulate.a, 1.0, 0.02) and approx(menu.lbl_result_next.modulate.a, 1.0, 0.02), "Results items not fully visible after sequence")
	check(menu.get_node("PauseMenu").visible == false, "Pause overlay visible during results")
	# Reduce motion skips the sequence.
	SettingsStore.set_reduce_motion(true)
	menu.show_results(true, 180.0, 50000.0, 40000.0, true, true)
	check(not menu.is_results_sequence_active() and approx(menu.outcome_card.modulate.a, 1.0, 0.02), "Reduce motion did not skip results sequence")
	SettingsStore.set_reduce_motion(false)
	menu.show_title(true)
	await process_frame

	# --- 7. Builder entry / Hangar 3D preview with VehicleVisuals -------------
	menu._open_builder("title")
	await process_frame
	var builder = menu._builder
	check(builder != null and builder.visible, "Builder did not open from title")
	if builder != null:
		var preview := builder.find_child("Preview", true, false) as Control
		check(preview != null and preview.has_meta("hangar_3d_preview"), "Hangar 3D preview missing")
		if preview != null:
			var vp := preview.get_node_or_null("HangarPreview/HangarViewport") as SubViewport
			check(vp != null, "Hangar SubViewport missing")
			if vp != null:
				var rocket := vp.get_node_or_null("HangarRocket") as RigidBody3D
				check(rocket != null, "Hangar rocket not spawned")
				if rocket != null:
					check(rocket.get_meta("engine_spec", null) != null, "Hangar preview did not run VehicleVisuals.build")
					check(rocket.has_node("Visuals/ShipSection") or rocket.has_node("Visuals/BoosterSection"), "Hangar rocket missing R6 visual nodes")
		var parts_count := 0
		for c in builder.find_children("PartButton_*", "Button", true, false):
			parts_count += 1
		check(parts_count == 31, "Hangar part buttons changed: %d" % parts_count)
		# QA m7: Esc in builder closes it and returns to the opener screen.
		check(menu.handle_escape(), "Esc in builder not consumed")
		await process_frame
		check(not builder.visible, "Esc did not close builder")
		check(menu.get_node("TitleScreen").visible, "Builder Esc did not return to title")

	# --- 8. Round 20 HUD layouts at 844x390, 1280x720 and 1565x720 -------------
	if gm.is_game_active:
		gm.return_to_menu()
		await tick(2)
	hud.visible = true
	hud.set_process(false)
	menu.show_title(false)
	hud.visible = true
	hud.set_hud_mode("simple")
	var fhud = hud.flight_hud
	check(fhud != null, "Round 20 flight HUD missing")
	for vp in [Vector2i(844, 390), Vector2i(1280, 720), Vector2i(1565, 720)]:
		get_root().content_scale_size = vp
		get_root().size = vp
		await process_frame
		await process_frame
		hud._apply_layout()
		await process_frame
		var vp_rect := Rect2(Vector2.ZERO, Vector2(vp))
		check(hud.is_simple(), "HUD default mode must be Simple at %s" % str(vp))
		for raw_c in fhud.controls:
			var rc: Rect2 = raw_c["rect"]
			check(rc.position.x >= -1.0 and rc.position.y >= -1.0 and rc.end.x <= vp_rect.end.x + 1.0 and rc.end.y <= vp_rect.end.y + 1.0, "HUD control %s outside %s: %s" % [str(raw_c.get("id", "?")), str(vp), str(rc)])
			check(rc.size.x >= 43.5 and rc.size.y >= 43.5, "HUD control %s below 44 px at %s: %s" % [str(raw_c.get("id", "?")), str(vp), str(rc)])
		hud.set_hud_mode("pro")
		await process_frame
		check(hud.is_advanced(), "HUD Advanced mode not active at %s" % str(vp))
		if not hud.countdown_active():
			check(fhud.control_rect("data").size.x >= 43.5, "Advanced HUD DATA key missing at %s" % str(vp))
		hud.set_hud_mode("simple")
		await process_frame
	# Pause sheet controls stay inside the viewport at 844x390.
	get_root().content_scale_size = Vector2i(844, 390)
	get_root().size = Vector2i(844, 390)
	await process_frame
	menu.show_pause(true)
	await process_frame
	var ps = menu._r14_pause
	check(ps != null, "Round 20 pause sheet missing")
	if ps != null:
		ps.apply_layout(Vector2(844, 390))
		check(ps.controls.size() >= 8, "Pause sheet controls missing")
		for raw_c in ps.controls:
			var pr: Rect2 = raw_c["rect"]
			check(pr.position.x >= -1.0 and pr.position.y >= -1.0 and pr.end.x <= 845.0 and pr.end.y <= 391.0, "Pause control %s outside 844x390" % str(raw_c.get("id", "?")))
			check(pr.size.x >= 43.5 and pr.size.y >= 43.5, "Pause control %s below 44 px" % str(raw_c.get("id", "?")))
	menu.show_pause(false)
	await process_frame
	if tc != null:
		tc.set_force_visible(false)

	# --- 10. Map: Round 20 tokens, 44 px controls, warp chips, no legacy map ---
	check(hud.orbit_map != null, "Orbit map missing")
	if hud.orbit_map != null:
		var om = hud.orbit_map
		om.apply_layout(Vector2(844, 390))
		var map_ids: Array = []
		for raw_c in om.controls_for_test():
			var mrect: Rect2 = raw_c["rect"]
			map_ids.append(str(raw_c["id"]))
			check(mrect.size.x >= 43.5 and mrect.size.y >= 43.5, "Map control %s below 44 px: %s" % [str(raw_c["id"]), str(mrect)])
			check(mrect.position.x >= -1.0 and mrect.position.y >= -1.0 and mrect.end.x <= 845.0 and mrect.end.y <= 391.0, "Map control %s outside 844x390: %s" % [str(raw_c["id"]), str(mrect)])
		for need in ["back", "help", "warp_0", "warp_1", "warp_2", "warp_3", "warp_4", "primary"]:
			check(map_ids.has(need), "Map control missing: " + need)
		check(not om.has_method("legacy_text_suppressed") and om.find_children("*", "SubViewport", true, false).is_empty(), "Round 20 map must be custom-drawn with no SubViewport")
		var map_src := FileAccess.get_file_as_string("res://scripts/orbit_map.gd")
		for tok in ["A_HUD_MAP_BG", "A_HUD_BORDER", "A_HUD_ORANGE", "A_HUD_TEXT"]:
			check(map_src.contains(tok), "Round 20 map must use token " + tok)

	# --- Finish ---------------------------------------------------------------
	if tc != null:
		tc.set_force_visible(false)
	SettingsStore.delete_file()
	SettingsStore.reload()
	main.queue_free()
	await process_frame
	await tick(2)
	print("ROUND7_UI_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
