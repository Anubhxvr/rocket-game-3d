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
	check(menu.btn_launch != null and menu.btn_launch.text == "CONTINUE", "Continue button missing")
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
	var title_panel := menu.get_node_or_null("TitleScreen/Panel") as Control
	check(title_panel != null and title_panel.modulate.a < 1.0, "Title did not start faded in")
	await create_timer(1.0).timeout
	check(title_panel != null and approx(title_panel.modulate.a, 1.0, 0.02), "Title fade did not finish: %.2f" % (title_panel.modulate.a if title_panel != null else -1.0))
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

	# --- 8. HUD layouts: 844x390 phone, 1280x720 and 1565x720 desktop ----------
	if gm.is_game_active:
		gm.return_to_menu()
		await tick(2)
	hud.visible = true
	hud.set_process(false)
	menu.show_title(false)
	hud.visible = true
	hud.set_hud_mode("simple")
	# Phone 844x390: reference 874x402 scaled.
	var phone_vp := Vector2(844, 390)
	var s := minf(phone_vp.x / 874.0, phone_vp.y / 402.0)
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud.position = Vector2.ZERO
	hud.size = phone_vp
	if tc != null:
		tc.set_force_visible(true)
		tc.set_anchors_preset(Control.PRESET_TOP_LEFT)
		tc.position = Vector2.ZERO
		tc.size = phone_vp
		tc._layout()
	await process_frame
	hud._layout_hud()
	check(hud._is_compact_phone(), "844x390 must use the phone HUD layout")
	check(hud.simple_cluster.visible and not hud.pro_panel.visible, "Phone Simple HUD visibility wrong")
	check(hud.navball_container.visible, "Phone Simple HUD must show navball")
	check(hud._stage_chip.visible and hud._map_chip.visible and hud._warp_chip.visible, "Phone HUD chips must be visible")
	var top_rect := (hud.get_node("TopBar") as Control).get_global_rect()
	check(approx(top_rect.position.x, 62.0 * s) and approx(top_rect.position.y, 8.0 * s) and approx(top_rect.size.x, 750.0 * s) and approx(top_rect.size.y, 40.0 * s), "Phone top bar rect wrong: " + str(top_rect))
	var sc_rect := hud.simple_cluster.get_global_rect()
	check(approx(sc_rect.position.x, 62.0 * s) and approx(sc_rect.position.y, 60.0 * s), "Phone altitude block wrong: " + str(sc_rect))
	var warn_rect := hud.warning_panel.get_global_rect()
	check(approx(warn_rect.position.x, 502.0 * s) and approx(warn_rect.position.y, 56.0 * s) and approx(warn_rect.size.x, 310.0 * s) and approx(warn_rect.size.y, 44.0 * s), "Phone alert slot wrong: " + str(warn_rect))
	var nb_rect := hud.navball_container.get_global_rect()
	check(approx(nb_rect.position.x + nb_rect.size.x * 0.5, 437.0 * s) and approx(nb_rect.position.y + nb_rect.size.y * 0.5, 318.0 * s) and approx(nb_rect.size.x, 120.0 * s) and approx(nb_rect.size.y, 120.0 * s), "Phone navball rect wrong: " + str(nb_rect))
	for chip_info in [[hud._stage_chip, Rect2(740, 112, 72, 72)], [hud._map_chip, Rect2(756, 220, 56, 56)], [hud._warp_chip, Rect2(756, 284, 56, 56)]]:
		var chip = chip_info[0]
		var ref: Rect2 = chip_info[1]
		var vr: Rect2 = chip.get_visual_rect()
		check(approx(vr.position.x, ref.position.x * s) and approx(vr.position.y, ref.position.y * s) and approx(vr.size.x, ref.size.x * s) and approx(vr.size.y, ref.size.y * s), "Phone chip visual rect wrong: " + str(vr) + " expected " + str(ref))
		var hit: Rect2 = chip.get_global_rect()
		check(hit.size.x >= 88.0 - 0.01 and hit.size.y >= 88.0 - 0.01, "Phone chip hit target below 88: " + str(hit))
		check(rect_inside(hit, Rect2(0, 0, phone_vp.x, phone_vp.y)), "Phone chip hit target outside viewport: " + str(hit))
	check(approx(float(hud.lbl_alt_big.get_theme_font_size("font_size")), round(44.0 * s), 1.0), "Phone altitude font should scale from num_xl 44")
	for key in ["TopBar", "SimpleCluster", "WarningBanner", "NavballContainer", "StageChip", "MapChip", "WarpChip"]:
		var node := hud.get_node_or_null(key) as Control
		check(node != null and rect_inside(node.get_global_rect(), Rect2(0, 0, phone_vp.x, phone_vp.y), 2.0), "Phone %s outside viewport: %s" % [key, str(node.get_global_rect() if node != null else Rect2())])
	# Phone touch controls: safe areas 62/21/8, targets >=88, no overlap, drawer not covering More.
	if tc != null:
		var safe_ref := Rect2(62.0 * s, 8.0 * s, phone_vp.x - 124.0 * s, phone_vp.y - 29.0 * s)
		check(rect_inside(tc.last_safe_rect, Rect2(0, 0, phone_vp.x, phone_vp.y)), "Phone touch safe rect outside viewport")
		check(approx(tc.last_safe_rect.position.x, safe_ref.position.x, 2.0) and approx(tc.last_safe_rect.position.y, safe_ref.position.y, 2.0) and approx(tc.last_safe_rect.end.x, safe_ref.end.x, 2.0) and approx(tc.last_safe_rect.end.y, safe_ref.end.y, 2.0), "Phone touch safe rect wrong: %s vs %s" % [str(tc.last_safe_rect), str(safe_ref)])
		for node_name in ["BtnThrottleUp", "BtnThrottleDown", "BtnStage", "SteerPad", "BtnAutopilot", "BtnCamera", "BtnPause", "BtnMore", "BtnMap", "BtnWarp", "BtnSAS", "BtnLights", "BtnHelp", "BtnMenu"]:
			var c: Control = tc.get_control(node_name)
			check(c != null, "Phone touch control missing: " + node_name)
			if c == null:
				continue
			var r := c.get_global_rect()
			check(rect_inside(r, tc.last_safe_rect, 1.5), "Phone touch %s outside safe rect: %s vs %s" % [node_name, str(r), str(tc.last_safe_rect)])
			check(r.size.x >= 88.0 - 0.01 and r.size.y >= 88.0 - 0.01, "Phone touch %s below 88: %s" % [node_name, str(r)])
		check(tc.drawer.get_child_count() == 6, "Phone drawer must keep 6 items")
		tc.drawer_open = true
		tc.drawer.visible = true
		tc._layout()
		var more_r: Rect2 = (tc.get_control("BtnMore") as Control).get_global_rect()
		var drawer_r: Rect2 = tc.drawer.get_global_rect()
		check(not rects_overlap(drawer_r, more_r), "MORE drawer covers MORE button on phone: %s vs %s" % [str(drawer_r), str(more_r)])
		check(tc._handle_drawer_outside_tap(Vector2(phone_vp.x - 20.0, phone_vp.y - 20.0)), "Outside tap did not close phone drawer")
		check(not tc.drawer_open, "Drawer still open after outside tap")
		# Phone hint panel stays inside the viewport and clear of main controls.
		SettingsStore.clear_hints()
		hud.set_hints_in_pro(true)
		hud.trigger_hint("steer")
		await process_frame
		var hint_r: Rect2 = hud.hint_panel.get_global_rect()
		check(rect_inside(hint_r, Rect2(0, 0, phone_vp.x, phone_vp.y)), "Phone hint outside viewport: " + str(hint_r))
		for tr in tc.get_main_button_rects():
			check(not rects_overlap(hint_r, tr), "Phone hint overlaps touch control: %s vs %s" % [str(hint_r), str(tr)])
			check(not rects_overlap(nb_rect, tr), "Phone navball overlaps touch control: %s vs %s" % [str(nb_rect), str(tr)])
			check(not rects_overlap(sc_rect, tr), "Phone altitude block overlaps touch control: %s vs %s" % [str(sc_rect), str(tr)])
		hud.active_hint = ""
		hud.hint_panel.visible = false
		hud.set_hints_in_pro(false)
		hud._btn_skip_hints.visible = false
	# Phone Pro: compact clip at top-left, Simple hidden, Recovery hidden.
	hud.set_hud_mode("pro")
	await process_frame
	hud._layout_hud()
	check(hud.pro_panel.visible and not hud.simple_cluster.visible, "Phone Pro mode visibility wrong")
	check(not hud.recovery_panel.visible, "Phone Pro should keep Recovery hidden")
	check(hud.pro_panel.clip_contents, "Phone Pro panel should clip inside its compact card")
	check(rect_inside(hud.pro_panel.get_global_rect(), Rect2(0, 0, phone_vp.x, phone_vp.y), 1.5), "Phone Pro panel outside viewport: " + str(hud.pro_panel.get_global_rect()))
	check(rects_overlap(hud.pro_panel.get_global_rect(), nb_rect) == false, "Phone Pro panel overlaps navball")

	# Desktop 1280x720 and 1565x720.
	for vp in [Vector2i(1280, 720), Vector2i(1565, 720)]:
		if tc != null:
			tc.set_force_visible(false)
		hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
		hud.position = Vector2.ZERO
		hud.size = Vector2(vp)
		hud.set_hud_mode("pro")
		await process_frame
		hud._layout_hud()
		var vw := float(vp.x)
		var vh := float(vp.y)
		var vp_rect := Rect2(0, 0, vw, vh)
		var tb: Rect2 = (hud.get_node("TopBar") as Control).get_global_rect()
		check(approx(tb.position.x, 16) and approx(tb.position.y, 8) and approx(tb.size.x, vw - 32) and approx(tb.size.y, 40), "Desktop top bar wrong at %s: %s" % [str(vp), str(tb)])
		var wr: Rect2 = hud.warning_panel.get_global_rect()
		check(approx(wr.position.x, 16) and approx(wr.position.y, 88) and approx(wr.size.x, 360) and approx(wr.size.y, 48), "Desktop alert rect wrong at %s: %s" % [str(vp), str(wr)])
		var pr: Rect2 = hud.pro_panel.get_global_rect()
		check(approx(pr.position.x, vw - 296) and approx(pr.position.y, 300) and approx(pr.size.x, 280), "Desktop Pro side card wrong at %s: %s" % [str(vp), str(pr)])
		check(pr.size.y >= hud.pro_panel.get_combined_minimum_size().y - 1.0, "Desktop Pro card shorter than content at %s: %s vs %s" % [str(vp), str(pr), str(hud.pro_panel.get_combined_minimum_size())])
		check(rect_inside(pr, vp_rect, 1.5), "Desktop Pro card outside viewport at %s: %s" % [str(vp), str(pr)])
		check(not rects_overlap(pr, tb), "Desktop Pro card overlaps TopBar at %s" % str(vp))
		check(not hud.simple_cluster.visible, "Simple panel visible in Pro mode at %s" % str(vp))
		check(hud.recovery_panel.visible, "Desktop Pro stage stack hidden at %s" % str(vp))
		var rr: Rect2 = hud.recovery_panel.get_global_rect()
		check(approx(rr.position.x, vw - 296) and approx(rr.position.y, 88) and approx(rr.size.x, 280), "Desktop stage stack rect wrong at %s: %s" % [str(vp), str(rr)])
		check(not rects_overlap(rr, pr), "Desktop stage stack overlaps Pro card at %s" % str(vp))
		var nbr: Rect2 = hud.navball_container.get_global_rect()
		check(approx(nbr.size.x, 180) and approx(nbr.size.y, 180) and approx(nbr.position.x, (vw - 180.0) * 0.5) and approx(nbr.position.y, vh - 124.0 - 180.0 - 12.0), "Desktop navball rect wrong at %s: %s" % [str(vp), str(nbr)])
		check(hud._controls_bar.visible and approx(hud._controls_bar.position.y, vh - 124.0), "Desktop bottom row not at height-124 at %s" % str(vp))
		var mr: Rect2 = hud.map_container.get_global_rect()
		check(approx(mr.position.x, 16) and approx(mr.position.y, vh - 290.0) and approx(mr.size.x, 280) and approx(mr.size.y, 150), "Desktop map rect wrong at %s: %s" % [str(vp), str(mr)])
		check(int(round(hud.lbl_alt_big.get_theme_font_size("font_size"))) == 52, "Desktop altitude must be num_xl 52: %d" % hud.lbl_alt_big.get_theme_font_size("font_size"))
		check(int(hud.pro_alt.get_theme_font_size("font_size")) == 15 and int(hud.pro_header_flight.get_theme_font_size("font_size")) == 11, "Desktop Pro type scale wrong")
		check(int(hud.lbl_warning_text.get_theme_font_size("font_size")) == 15, "Desktop alert type scale wrong")
		# Simple desktop stack y=96, shifts for alert (144) and notification (196).
		hud.set_hud_mode("simple")
		hud.warning_panel.visible = false
		hud.banner_timer = 0.0
		hud._banner_alpha = 0.0
		hud._layout_hud()
		check(approx(hud.simple_cluster.position.y, 96.0), "Desktop Simple altitude must sit at y=96: %.1f" % hud.simple_cluster.position.y)
		check(approx(hud.simple_cluster.position.x, 16.0) and approx(hud.simple_cluster.size.x, 360.0), "Desktop Simple panel x/width wrong")
		hud.warning_panel.visible = true
		hud._layout_hud()
		check(approx(hud.simple_cluster.position.y, 144.0), "Desktop Simple altitude must clear the alert slot at y=144: %.1f" % hud.simple_cluster.position.y)
		hud.warning_panel.visible = false
		hud.banner_timer = 0.5
		hud._banner_alpha = 1.0
		hud._layout_hud()
		check(approx(hud.simple_cluster.position.y, 196.0), "Desktop Simple altitude must clear the notification at y=196: %.1f" % hud.simple_cluster.position.y)
		hud.banner_timer = 0.0
		hud._banner_alpha = 0.0
		hud._layout_hud()
		# M7: Pro HUD with touch overlay forced at desktop size: no overlap with
		# TopBar or touch main controls, width < 590, height >= content.
		if tc != null:
			tc.set_force_visible(true)
			tc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			await process_frame
			hud.set_hud_mode("pro")
			await process_frame
			hud._layout_hud()
			var pm7: Rect2 = hud.pro_panel.get_global_rect()
			var pmin: Vector2 = hud.pro_panel.get_combined_minimum_size()
			check(rect_inside(pm7, vp_rect, 1.5), "M7 Pro panel outside viewport at %s: %s" % [str(vp), str(pm7)])
			check(pm7.size.x < 590.0, "M7 Pro panel too wide at %s: %s" % [str(vp), str(pm7)])
			check(pm7.size.y >= pmin.y - 1.0, "M7 Pro panel shorter than content at %s: %s vs %s" % [str(vp), str(pm7), str(pmin)])
			check(not rects_overlap(pm7, (hud.get_node("TopBar") as Control).get_global_rect()), "M7 Pro panel overlaps TopBar at %s" % str(vp))
			for tr in tc.get_main_button_rects():
				check(not rects_overlap(pm7, tr), "M7 Pro panel overlaps touch control at %s: %s vs %s" % [str(vp), str(pm7), str(tr)])
			check(not hud.simple_cluster.visible, "M7 Simple cluster visible at %s" % str(vp))
			tc.set_force_visible(false)
			await process_frame

	# --- 9. QA m1/m3/m4/m9 on HUD/touch --------------------------------------
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if tc != null:
		tc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if gm.is_game_active:
		gm.return_to_menu()
		await tick(2)
	gm.start_mission()
	await tick(4)
	await process_frame
	hud.visible = true
	hud.set_process(true)
	hud.set_hud_mode("simple")
	if tc != null:
		tc.set_force_visible(true)
		await process_frame
		check(tc.visible, "Touch overlay not visible in active mission")
		# m1: MORE drawer opens, does not cover MORE, outside tap closes.
		var more_c: Control = tc.get_control("BtnMore")
		tc.simulate_tap("BtnMore", 0)
		await process_frame
		check(tc.drawer_open and tc.drawer.visible, "m1: MORE did not open drawer")
		check(not rects_overlap(tc.drawer.get_global_rect(), more_c.get_global_rect()), "m1: drawer covers MORE button")
		check(tc._handle_drawer_outside_tap(Vector2(4.0, 4.0)), "m1: outside tap not handled")
		check(not tc.drawer_open, "m1: outside tap did not close drawer")
		# m4: Touch Lights toggles lights.
		if gm.is_paused:
			gm.toggle_pause()
			await process_frame
		tc.simulate_tap("BtnMore", 0)
		await process_frame
		var lights_before: bool = bool(gm.get("_lights_enabled"))
		tc.simulate_tap("BtnLights", 0)
		await process_frame
		var lights_after: bool = bool(gm.get("_lights_enabled"))
		check(lights_after != lights_before, "m4: Touch Lights did not toggle lights")
		check(hud.lbl_banner.text.to_lower().contains("lights"), "m4: Lights notification missing: " + hud.lbl_banner.text)
		# m3: Help pauses the flight.
		if gm.is_paused:
			gm.toggle_pause()
			await process_frame
		tc.simulate_tap("BtnMore", 0)
		await process_frame
		tc.simulate_tap("BtnHelp", 0)
		await process_frame
		check(gm.is_paused, "m3: Help did not pause flight")
		check(menu.get_node("ControlsPanel").visible, "m3: Help panel not visible")
		menu.show_controls(false)
		await process_frame
		check(not gm.is_paused, "m3: closing Help did not resume flight")
		# m9: replay hints refreshes stale text (clear seen, hint text rebuilds).
		SettingsStore.clear_hints()
		hud.replay_hints()
		hud.active_vehicle = gm.current_stack
		hud.mission_elapsed = 2.0
		hud._update_hints(0.0)
		check(hud.active_hint == "steer" and hud.lbl_hint.text.length() > 0, "m9: replay hints did not show fresh steer hint")
		hud.skip_hints()
		check(hud.active_hint == "" and not hud.hint_panel.visible, "m9: skip hints did not hide the hint")
		check(SettingsStore.has_seen_hint("landing"), "m9: skip hints must mark all 8 hints seen")
		check(hud.HINT_IDS.size() == 8, "Expected 8 onboarding hints: %d" % hud.HINT_IDS.size())
		# Pro hides hints unless show_hints_in_pro; Simple shows them.
		SettingsStore.clear_hints()
		hud.set_hud_mode("pro")
		hud.set_hints_in_pro(false)
		hud.mission_elapsed = 2.0
		hud._update_hints(0.0)
		check(hud.active_hint == "", "Pro HUD must hide hints by default")
		hud.set_hud_mode("simple")
		hud._update_hints(0.0)
		check(hud.active_hint == "steer", "Simple HUD must show hints")
		hud.skip_hints()
		tc.set_force_visible(false)

	# --- 10. Map skin: First Light palette, R5 controls/labels intact ----------
	check(OrbitMapScript.COL_BG == InterfaceStyle.VOID, "Map background not First Light void")
	check(OrbitMapScript.COL_BORDER == InterfaceStyle.HAIRLINE, "Map border not First Light hairline")
	check(OrbitMapScript.COL_ORBIT == InterfaceStyle.SKY, "Map orbit not First Light sky")
	check(OrbitMapScript.COL_VESSEL == InterfaceStyle.PHOSPHOR, "Map vessel not First Light phosphor")
	check(OrbitMapScript.COL_PREDICT == InterfaceStyle.SOLAR, "Map predict not First Light solar")
	check(OrbitMapScript.BTN == 88.0, "Map buttons must stay 88 px")
	check(hud.orbit_map != null, "Orbit map missing")
	if hud.orbit_map != null:
		var om = hud.orbit_map
		check(om._buttons.size() == 22, "Map button count changed: %d" % om._buttons.size())
		for id in ["Back", "Centre", "Tier", "ZoomIn", "ZoomOut", "Apsis", "Target", "Minus100", "Minus10", "Minus1", "Plus1", "Plus10", "Plus100", "Cancel", "WarpDown", "WarpUp", "Stop", "WarpNode", "Plan", "Circ", "Deorbit", "Execute"]:
			check(om._buttons.has(id), "Map control label missing: " + id)
		var b0: Button = om._buttons["WarpUp"] as Button
		check(b0.text == "WARP+" or b0.text == "WARP−" or b0.text.length() > 0, "Map warp label changed")
		check(str(om._buttons["Plan"].text).contains("PLAN"), "Map plan label changed")
		check(str(om._buttons["Execute"].text).contains("EXECUTE"), "Map execute label changed")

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
