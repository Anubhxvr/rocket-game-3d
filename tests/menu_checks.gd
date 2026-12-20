extends SceneTree

static func _b(v) -> bool:
	return true if v else false

## Headless checks for the round-3 UI refresh: one-star title / Mission Control /
## results, active planet/mission marks, collapsed planet facts, blocked-launch
## blink beat, pause settings (graphics rows, audio, HUD mode, replay hints,
## save on pause close), results cause + next step, and the legacy navigation
## flow. Resets user://pilot_profile.cfg and user://settings.cfg at start and end.

const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")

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

func _find_button(root: Node, node_name: String) -> Button:
	if root == null:
		return null
	return root.find_child(node_name, true, false) as Button

func _find_label(root: Node, node_name: String) -> Label:
	if root == null:
		return null
	return root.find_child(node_name, true, false) as Label

func _find_node(root: Node, node_name: String) -> Node:
	if root == null:
		return null
	return root.find_child(node_name, true, false)

func _bg_luminance(btn: Button) -> float:
	if btn == null:
		return -1.0
	var sb = btn.get_theme_stylebox("normal")
	if sb is StyleBoxFlat:
		var c: Color = (sb as StyleBoxFlat).bg_color
		return c.r + c.g + c.b
	return 0.0

func _is_primary(btn: Button) -> bool:
	return btn != null and _b(btn.get_meta("primary", false))

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	ProfileScript.reset_profile()
	AtmosphereScript.reset_to_earth()

	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await tick(3)
	await process_frame

	var gm: GameManager = main.get_node("GameManager")
	var menu: MenuController = main.get_node("UI/Menu")
	var title_screen: Control = menu.get_node("TitleScreen")
	var pause_menu: Control = menu.get_node("PauseMenu")
	var results: Control = menu.get_node("ResultsScreen")
	var settings_panel: Control = menu.get_node("PauseMenu/SettingsPanel")

	# --- 0. Title: one star, active mission + planet unmistakable ---
	check(str(ProjectSettings.get_setting("application/config/name")) == "Aether Space Program", "Project name must be Aether Space Program")
	check(title_screen.visible, "Title screen should be visible at start")
	var title_lbl := menu.get_node_or_null("TitleScreen/Panel/VBox/Title") as Label
	check(title_lbl != null and title_lbl.text == "AETHER SPACE PROGRAM", "Title header must be AETHER SPACE PROGRAM")
	var lbl_active_mission := menu.get_node_or_null("TitleScreen/Panel/VBox/LblActiveMission") as Label
	var lbl_active_planet := menu.get_node_or_null("TitleScreen/Panel/VBox/LblActivePlanet") as Label
	check(lbl_active_mission != null and lbl_active_mission.text.contains("EARTH ORBIT"), "Title active mission not clear: " + (lbl_active_mission.text if lbl_active_mission != null else "null"))
	check(lbl_active_planet != null and lbl_active_planet.text == "EARTH", "Title active planet not clear: " + (lbl_active_planet.text if lbl_active_planet != null else "null"))
	var lbl_mission: Label = menu.get_node("TitleScreen/Panel/VBox/LblMissionInfo")
	var lbl_rocket: Label = menu.get_node("TitleScreen/Panel/VBox/LblRocketInfo")
	var lbl_progress: Label = menu.get_node("TitleScreen/Panel/VBox/LblProgress")
	check(lbl_mission.text.contains("Earth Orbit / 01") and lbl_mission.text.contains("Earth"), "Title mission summary wrong: " + lbl_mission.text)
	check(lbl_rocket.text.contains("Coastal Standard"), "Title rocket summary wrong: " + lbl_rocket.text)
	check(lbl_progress.text.contains("XP") and lbl_progress.text.contains("Cadet") and lbl_progress.text.contains("0/"), "Title progress line wrong: " + lbl_progress.text)
	var btn_launch_title := _find_button(menu, "BtnLaunch")
	var btn_mc_title := _find_button(menu, "BtnMissionControl")
	var btn_builder_title := _find_button(menu, "BtnRocketBuilder")
	var btn_controls_title := _find_button(menu, "BtnControls")
	check(btn_launch_title != null and _is_primary(btn_launch_title), "Title START MISSION must be the bright primary button")
	check(btn_mc_title != null and not _is_primary(btn_mc_title), "Title Mission Control should be muted")
	check(btn_builder_title != null and not _is_primary(btn_builder_title), "Title Rocket Builder should be muted")
	check(btn_controls_title != null and not _is_primary(btn_controls_title), "Title Controls should be muted")
	check(_bg_luminance(btn_launch_title) > _bg_luminance(btn_mc_title) + 0.15, "Title launch button is not visibly brighter than secondary buttons")
	check(MenuController.quality_tiers_for_platform(true) == [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED], "Web quality rows must be Low/Balanced")
	check(MenuController.default_quality_index(true) == QualityTier.option_index_for_tier(QualityTier.resolve_default_tier(true)), "Phone default quality index mismatch")
	check(MenuController.default_quality_index(false) == QualityTier.option_index_for_tier(QualityTier.resolve_default_tier(false)), "Laptop/native default quality index mismatch")
	check(not TouchControls.is_phone_device(), "Headless desktop should not be detected as a phone")

	# --- 1. Pause: primary Resume, Settings panel, graphics rows, audio, HUD mode ---
	gm.start_mission()
	await tick(3)
	await process_frame
	check(gm.is_game_active, "Mission did not activate")
	var stack_before: FlightController = gm.current_stack
	gm.toggle_pause()
	await process_frame
	check(pause_menu.visible and gm.is_paused, "Pause did not open")
	var btn_resume := _find_button(menu, "BtnResume")
	check(btn_resume != null and _is_primary(btn_resume), "RESUME MISSION should be the primary pause button")
	check(not settings_panel.visible, "Settings panel should start hidden")
	var btn_settings := _find_button(menu, "BtnSettings")
	check(btn_settings != null, "Pause Settings button missing")
	if btn_settings != null:
		btn_settings.pressed.emit()
		await process_frame
	check(settings_panel.visible, "Settings panel did not open from pause")
	check(_find_node(menu, "LblFPS") != null and _find_node(menu, "LblRenderStats") != null, "Pause FPS/render-stats labels missing")
	var lbl_fps := _find_node(menu, "LblFPS") as Label
	if lbl_fps != null:
		menu._update_fps_label(58)
		check(lbl_fps.text == "FPS: 58", "FPS label text wrong: " + lbl_fps.text)
		var fps_updates_before: int = menu.fps_label_updates
		menu._update_fps_label(58)
		check(menu.fps_label_updates == fps_updates_before, "FPS label updated for an unchanged value")
		menu._update_fps_label(61)
		check(lbl_fps.text == "FPS: 61" and menu.fps_label_updates == fps_updates_before + 1, "FPS label did not update on change")
	var lbl_stats := _find_node(menu, "LblRenderStats") as Label
	if lbl_stats != null:
		menu._last_render_stats = ""
		menu._update_render_stats()
		check(lbl_stats.text.contains("Graphics:") and lbl_stats.text.contains("Draws:"), "Render stats label format wrong: " + lbl_stats.text)

	# Graphics rows: only the platform tiers are shown, active row marked.
	var allowed_tiers: Array = MenuController.quality_tiers_for_platform(QualityTier.is_web())
	var tier_nodes := {
		QualityTier.Tier.LOW: _find_button(menu, "BtnQualityLow"),
		QualityTier.Tier.BALANCED: _find_button(menu, "BtnQualityBalanced"),
		QualityTier.Tier.HIGH: _find_button(menu, "BtnQualityHigh"),
	}
	for tier in [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH]:
		var row: Button = tier_nodes.get(tier)
		check(row != null, "Quality row missing for tier " + str(tier))
		if row != null:
			check(row.visible == allowed_tiers.has(int(tier)), "Quality row visibility wrong for tier " + str(tier))
			if row.visible:
				var is_active: bool = int(QualityTier.current_tier) == int(tier)
				check(_b(row.get_meta("active", false)) == is_active, "Quality active mark wrong for tier " + str(tier))
				check(row.text.begins_with("●" if is_active else "○"), "Quality row mark text wrong: " + row.text)
	# Switch to a different allowed tier live: flight must stay active and on the same stack.
	var other_tier := -1
	for tier in allowed_tiers:
		if int(tier) != int(QualityTier.current_tier):
			other_tier = int(tier)
			break
	check(other_tier >= 0, "Need at least two quality rows to test live switching")
	if other_tier >= 0:
		var row2: Button = tier_nodes.get(other_tier)
		row2.pressed.emit()
		await process_frame
		check(int(QualityTier.current_tier) == other_tier, "Quality row did not apply tier live")
		check(SettingsStore.quality() == QualityTier.tier_label(other_tier).to_lower(), "Quality change not saved to settings: " + SettingsStore.quality())
		check(gm.is_game_active and gm.current_stack == stack_before and is_instance_valid(gm.current_stack), "Graphics change restarted or ended the current flight")
		check(_b(row2.get_meta("active", false)) and row2.text.begins_with("●"), "Quality active mark not refreshed after change")
		# Restore the saved default before closing.
		var default_row: Button = tier_nodes.get(QualityTier.resolve_default_tier(false))
		if default_row != null and default_row.visible:
			default_row.pressed.emit()
			await process_frame

	# HUD view Simple/Pro toggle + active mark + saved.
	var btn_simple := _find_button(menu, "BtnHudSimple")
	var btn_pro := _find_button(menu, "BtnHudPro")
	check(btn_simple != null and btn_pro != null, "HUD mode buttons missing")
	check(SettingsStore.hud_mode() == "simple", "Default HUD mode must be simple")
	if btn_pro != null:
		btn_pro.pressed.emit()
		await process_frame
		check(SettingsStore.hud_mode() == "pro", "HUD mode change to Pro not saved")
		check(_b(btn_pro.get_meta("active", false)) and btn_pro.text.begins_with("●"), "HUD Pro active mark missing")
	if btn_simple != null:
		btn_simple.pressed.emit()
		await process_frame
		check(SettingsStore.hud_mode() == "simple", "HUD mode change back to Simple not saved")
		check(_b(btn_simple.get_meta("active", false)) and btn_simple.text.begins_with("●"), "HUD Simple active mark missing")

	# Audio sliders + mute write settings and apply to AudioManager.
	var slider_master := _find_node(menu, "SliderMaster") as HSlider
	var slider_music := _find_node(menu, "SliderMusic") as HSlider
	var slider_sfx := _find_node(menu, "SliderSfx") as HSlider
	var check_mute := _find_node(menu, "CheckMute") as CheckBox
	check(slider_master != null and slider_music != null and slider_sfx != null and check_mute != null, "Pause audio controls missing")
	if slider_master != null:
		slider_master.value = 55.0
	if slider_music != null:
		slider_music.value = 40.0
	if slider_sfx != null:
		slider_sfx.value = 65.0
	if check_mute != null:
		check_mute.button_pressed = true
	await process_frame
	check(is_equal_approx(float(SettingsStore.get_value("master", 0.0)), 55.0), "Master volume not saved")
	check(is_equal_approx(float(SettingsStore.get_value("music", 0.0)), 40.0), "Music volume not saved")
	check(is_equal_approx(float(SettingsStore.get_value("sfx", 0.0)), 65.0), "SFX volume not saved")
	check(_b(SettingsStore.get_value("mute", false)), "Mute not saved")
	if AudioManager.instance != null:
		check(absf(AudioManager.instance.master_volume - 0.55) < 0.01, "Master volume not applied to AudioManager")
		check(absf(AudioManager.instance.sfx_volume - 0.65) < 0.01, "SFX volume not applied to AudioManager")
		check(AudioManager.instance.is_muted, "Mute not applied to AudioManager")
		if "music_volume" in AudioManager.instance:
			check(absf(AudioManager.instance.music_volume - 0.40) < 0.01, "Music volume not applied to AudioManager")

	# Replay hints clears hints_seen.
	SettingsStore.mark_hint_seen("steer")
	SettingsStore.mark_hint_seen("stage")
	check(SettingsStore.hints_seen().size() == 2, "Hints seen not recorded")
	var btn_replay := _find_button(menu, "BtnReplayHints")
	check(btn_replay != null, "Replay hints button missing")
	if btn_replay != null:
		btn_replay.pressed.emit()
		await process_frame
		check(SettingsStore.hints_seen().is_empty(), "Replay hints did not clear hints_seen")

	# Close settings, then close pause: saves the file.
	var btn_close_settings := _find_button(menu, "BtnCloseSettings")
	check(btn_close_settings != null, "Close settings button missing")
	if btn_close_settings != null:
		btn_close_settings.pressed.emit()
		await process_frame
	check(not settings_panel.visible, "Settings panel did not close")
	SettingsStore.set_value("master", 61.0)
	if FileAccess.file_exists(SettingsStore.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.PATH))
	gm.toggle_pause()
	await process_frame
	check(not gm.is_paused and not paused and not pause_menu.visible, "Pause did not resume")
	check(FileAccess.file_exists(SettingsStore.PATH), "Settings file was not saved when Pause closed")
	if FileAccess.file_exists(SettingsStore.PATH):
		var cfg := ConfigFile.new()
		check(cfg.load(SettingsStore.PATH) == OK, "Saved settings file does not load")
		check(is_equal_approx(float(cfg.get_value("settings", "master", 0.0)), 61.0), "Pause close did not persist current master volume")

	# --- 2. Return to title, open Mission Control ---
	gm.return_to_menu()
	await process_frame
	check(not gm.is_game_active and title_screen.visible, "return_to_menu failed")
	btn_mc_title = _find_button(menu, "BtnMissionControl")
	check(btn_mc_title != null, "Title Mission Control button missing")
	if btn_mc_title != null:
		btn_mc_title.pressed.emit()
		await process_frame
	var mc: Control = menu.get_node_or_null("MissionControl")
	check(mc != null and mc.visible, "MissionControl did not open from the title button")
	if mc == null or not mc.visible:
		_finish(main)
		return

	# Active planet + active mission are unmistakable.
	var lbl_active_summary := _find_label(mc, "LblActiveSummary")
	check(lbl_active_summary != null and lbl_active_summary.text.contains("ACTIVE:") and lbl_active_summary.text.contains("Earth Orbit / 01") and lbl_active_summary.text.contains("Earth"), "Mission Control active summary missing: " + (lbl_active_summary.text if lbl_active_summary != null else "null"))
	var earth_btn := _find_button(mc, "PlanetButton_earth")
	check(earth_btn != null and _b(earth_btn.get_meta("active", false)) and earth_btn.text.contains("ACTIVE") and earth_btn.text.begins_with("●"), "Active planet button not unmistakable: " + (earth_btn.text if earth_btn != null else "null"))
	var coastal_btn := _find_button(mc, "MissionButton_earth_orbit_01")
	check(coastal_btn != null and _b(coastal_btn.get_meta("active", false)) and coastal_btn.text.contains("ACTIVE") and coastal_btn.text.begins_with("●"), "Active mission card not unmistakable: " + (coastal_btn.text if coastal_btn != null else "null"))

	# One short planet line always visible; facts collapsed behind toggle.
	var lbl_planet_line := _find_label(mc, "LblPlanetLine")
	var lbl_planet_facts := _find_label(mc, "LblPlanetFacts")
	var lbl_planet_stats := _find_label(mc, "LblPlanetStats")
	var btn_facts := _find_button(mc, "BtnPlanetFacts")
	# R21 hub: legacy planet detail lives hidden/inert while the 4 world tiles drive selection.
	check(lbl_planet_line != null and not lbl_planet_line.is_visible_in_tree() and lbl_planet_line.text.contains("Earth") and lbl_planet_line.text.contains("gravity") and lbl_planet_line.text.contains("Air"), "Legacy planet short line must stay populated and hidden: " + (lbl_planet_line.text if lbl_planet_line != null else "null"))
	check(btn_facts != null and not btn_facts.is_visible_in_tree(), "Legacy planet facts toggle must stay hidden under R21 hub")
	check(lbl_planet_facts != null and not lbl_planet_facts.is_visible_in_tree(), "Planet facts should be collapsed by default")
	var r21_mc = menu._r21_mc
	check(r21_mc != null and r21_mc.visible and r21_mc.world_buttons.size() == 9, "R21 hub must show all 9 world tiles")
	if r21_mc != null:
		for wid in ["earth", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]:
			var we: Dictionary = r21_mc.world_buttons.get(wid, {})
			check(not we.is_empty() and (we["button"] as Button).is_visible_in_tree() and str((we["button"] as Button).name) == "R21WorldButton_" + str(wid), "R21 world tile missing: " + str(wid))

	# Only the launch button is bright in Mission Control.
	var launch_btn := _find_button(mc, "BtnLaunchSelected")
	var build_btn := _find_button(mc, "BtnBuildRocket")
	check(launch_btn != null and _is_primary(launch_btn), "Mission Control launch button must be the bright primary button")
	check(build_btn != null and not _is_primary(build_btn), "Mission Control Build Rocket should be muted")
	check(_bg_luminance(launch_btn) > _bg_luminance(build_btn) + 0.15, "Mission Control launch button is not visibly brighter than Build Rocket")

	# Browse every world: short line, collapsed facts, planets/missions update.
	var planet_ids: Array = PlanetCatalogScript.get_ids()
	check(planet_ids.size() == 9, "Expected 9 worlds")
	for pid in planet_ids:
		var pid_s := str(pid)
		var pb := _find_button(mc, "PlanetButton_" + pid_s)
		check(pb != null, "Missing planet button for " + pid_s)
		if pb == null:
			continue
		check(pb.custom_minimum_size.x >= 44.0 and pb.custom_minimum_size.y >= 44.0, "Planet button too small: " + pid_s)
		pb.pressed.emit()
		await process_frame
		var planet := PlanetCatalogScript.get_planet(pid_s)
		var lbl_name := _find_label(mc, "LblPlanetName")
		check(lbl_name != null and lbl_name.text == str(planet.get("name", "")), "Planet detail name mismatch for " + pid_s)
		check(_b(pb.get_meta("active", false)) and pb.text.begins_with("●") and pb.text.contains("ACTIVE"), "Active planet mark missing for " + pid_s)
		lbl_planet_line = _find_label(mc, "LblPlanetLine")
		check(lbl_planet_line != null and lbl_planet_line.text.contains("gravity") and lbl_planet_line.text.contains("rec TWR"), "Planet short line missing for " + pid_s)
		lbl_planet_facts = _find_label(mc, "LblPlanetFacts")
		check(lbl_planet_facts != null and lbl_planet_facts.text.contains("•"), "Planet facts content missing for " + pid_s)
		check(lbl_planet_facts != null and not lbl_planet_facts.is_visible_in_tree(), "Planet facts should stay collapsed while browsing: " + pid_s)
		lbl_active_summary = _find_label(mc, "LblActiveSummary")
		check(lbl_active_summary != null and lbl_active_summary.text.contains("ACTIVE:") and lbl_active_summary.text.contains("Earth Orbit / 01") and lbl_active_summary.text.contains("Earth"), "Active mission summary should stay fixed while browsing planets: " + pid_s + " -> " + (lbl_active_summary.text if lbl_active_summary != null else "null"))
		var missions: Array = MissionCatalogScript.get_missions_for_planet(pid_s)
		check(missions.size() >= 1, "No missions listed for planet " + pid_s)
		for mission in missions:
			if not (mission is Dictionary):
				continue
			var mid := str((mission as Dictionary).get("id", ""))
			var mbtn := _find_button(mc, "MissionButton_" + mid)
			check(mbtn != null, "Missing mission card %s for planet %s" % [mid, pid_s])
			if mbtn != null:
				check(mbtn.text.contains(str((mission as Dictionary).get("name", ""))), "Mission card text missing name for " + mid)
				check(mbtn.text.contains("XP"), "Mission card missing XP reward for " + mid)

	# Select Mars mission; active planet/mission update.
	var mars_btn := _find_button(mc, "PlanetButton_mars")
	if mars_btn != null:
		mars_btn.pressed.emit()
		await process_frame
	var mars_mission_btn := _find_button(mc, "MissionButton_mars_landing")
	check(mars_mission_btn != null, "Mars Landing mission card missing")
	if mars_mission_btn != null:
		mars_mission_btn.pressed.emit()
		await process_frame
	check(gm.get_selected_mission_id() == "mars_landing", "Mission selection failed: " + gm.get_selected_mission_id())
	check(str(gm.get_selected_planet().get("id", "")) == "mars", "GameManager selected planet is not mars")
	mars_mission_btn = _find_button(mc, "MissionButton_mars_landing")
	check(mars_mission_btn != null and _b(mars_mission_btn.get_meta("active", false)) and mars_mission_btn.text.contains("ACTIVE"), "Selected Mars mission card not marked ACTIVE")
	lbl_active_summary = _find_label(mc, "LblActiveSummary")
	check(lbl_active_summary != null and lbl_active_summary.text.contains("Mars Landing") and lbl_active_summary.text.contains("Mars"), "Active summary not updated for Mars: " + (lbl_active_summary.text if lbl_active_summary != null else "null"))

	# --- 3. Rocket compatibility + blocked launch blink beat ---
	gm.set_rocket_design(RocketDesignScript.default_design())
	await process_frame
	var jupiter_btn := _find_button(mc, "PlanetButton_jupiter")
	if jupiter_btn != null:
		jupiter_btn.pressed.emit()
		await process_frame
	var jup_mission_btn := _find_button(mc, "MissionButton_jupiter_clouds")
	check(jup_mission_btn != null, "Jupiter Cloud Deck mission card missing")
	if jup_mission_btn != null:
		jup_mission_btn.pressed.emit()
		await process_frame
	var compat := _find_label(mc, "LblRocketCompat")
	check(compat != null, "Rocket compatibility label missing")
	var jupiter := PlanetCatalogScript.get_planet("jupiter")
	var standard_twr := RocketDesignScript.default_design().twr(float(jupiter.get("surface_gravity", 24.79)))
	if compat != null:
		check(standard_twr < 1.0, "Expected Coastal Standard TWR below 1.0 on Jupiter")
		check(compat.text.contains("cannot lift off") and compat.text.contains("Build a stronger rocket"), "Low-TWR warning missing on Jupiter: " + compat.text)
	mars_mission_btn = null
	var lbl_block_mc := _find_label(menu, "LblTopMessage")
	check(lbl_block_mc != null, "Mission Control top message lane missing")
	launch_btn = _find_button(mc, "BtnLaunchSelected")
	var state_before_block = gm.staging_manager.current_state
	if launch_btn != null:
		launch_btn.pressed.emit()
	await process_frame
	var lsheet = menu.get("_launch_sheet")
	check(lsheet != null and is_instance_valid(lsheet) and lsheet.visible, "Mission Control Launch opens the Launch Sheet")
	if lsheet != null:
		lsheet.btn_launch.pressed.emit()
	await process_frame
	check(not gm.is_game_active and mc.visible, "Blocked Mission Control launch started the game or hid Mission Control")
	check(gm.staging_manager.current_state == state_before_block, "Blocked launch changed staging state")
	check(menu.is_blocked_beat_active(), "Blocked launch beat did not start")
	if lbl_block_mc != null:
		check(lbl_block_mc.visible and lbl_block_mc.text.contains("Jupiter") and lbl_block_mc.text.contains("too weak"), "Mission Control blocked message incomplete: " + lbl_block_mc.text)
		check(lbl_block_mc.modulate.a < 1.0, "Blocked message should blink at the start of the beat: alpha=%.2f" % lbl_block_mc.modulate.a)
	menu._process(0.4)
	check(not menu.is_blocked_beat_active(), "Blocked launch blink beat did not end after 0.35 s")
	if lbl_block_mc != null:
		check(lbl_block_mc.visible and is_equal_approx(lbl_block_mc.modulate.a, 1.0), "Blocked message should stay steady after the blink: alpha=%.2f" % lbl_block_mc.modulate.a)
		check(_b(launch_btn.get_meta("primary", false)), "Launch button should stay the primary style after the beat")
	if lsheet != null:
		menu._close_launch_sheet()
	await process_frame

	# Title blocked launch: message, blink, then steady; clears on a valid rocket.
	var back_btn := _find_button(mc, "BtnMissionControlBack")
	check(back_btn != null, "Mission Control back button missing")
	if back_btn != null:
		back_btn.pressed.emit()
	await process_frame
	check(title_screen.visible and not mc.visible, "Title screen not shown after leaving Mission Control")
	var btn_launch_title2 := _find_button(menu, "BtnLaunch")
	var lbl_block_title := _find_label(menu, "LblLaunchBlocked")
	check(lbl_block_title != null, "Title launch-blocked label missing")
	if btn_launch_title2 != null:
		btn_launch_title2.pressed.emit()
	await process_frame
	check(not gm.is_game_active, "Title BUILD ROCKET never starts the game")
	var agency_t = menu.get("_agency")
	check(agency_t != null and is_instance_valid(agency_t) and agency_t.visible, "Title BUILD ROCKET opens the Hangar")
	if agency_t != null and agency_t.has_method("skip_transition"):
		agency_t.skip_transition()
	await process_frame
	var hangar_launch = agency_t.launch_button() if agency_t != null and agency_t.has_method("launch_button") else null
	check(hangar_launch != null and not hangar_launch.disabled, "Hangar LAUNCH button stays live for a blocked rocket")
	if hangar_launch != null:
		hangar_launch.pressed.emit()
	await process_frame
	var tsheet = menu.get("_launch_sheet")
	check(tsheet != null and is_instance_valid(tsheet) and tsheet.visible, "Hangar LAUNCH opens the Launch Sheet")
	if tsheet != null:
		(tsheet.world_buttons["jupiter"] as Button).pressed.emit()
	await process_frame
	var tm: Dictionary = tsheet.measure_rects() if tsheet != null else {}
	check(tsheet != null and str(tm.get("selected_planet", "")) == "jupiter" and str(tm.get("status_text", "")) == "CANNOT REACH THIS WORLD" and str(tm.get("reason_text", "")).contains("Jupiter"), "Title path sheet shows the plain reason for Jupiter: " + str(tm.get("reason_text", "")) + " / " + str(tm.get("status_text", "")))
	if tsheet != null:
		tsheet.btn_launch.pressed.emit()
	await process_frame
	check(not gm.is_game_active, "Blocked Launch from the sheet starts no game")
	check(menu.is_blocked_beat_active(), "Title blocked launch beat did not start")
	if lbl_block_title != null:
		check(lbl_block_title.visible and lbl_block_title.text.contains("Jupiter") and lbl_block_title.text.contains("too weak"), "Title blocked message incomplete: " + lbl_block_title.text)
		check(lbl_block_title.modulate.a < 1.0, "Title blocked message should blink at the start")
	menu._process(0.4)
	check(not menu.is_blocked_beat_active(), "Title blocked beat did not end")
	if lbl_block_title != null:
		check(lbl_block_title.visible and is_equal_approx(lbl_block_title.modulate.a, 1.0), "Title blocked message not steady after blink")
	menu.show_title(true)
	await process_frame
	var titan: RocketDesign = null
	for preset in RocketDesignScript.presets():
		if preset is RocketDesign and str(preset.design_name) == "Titan Ultra":
			titan = preset
			break
	check(titan != null, "Titan Ultra preset missing")
	if titan != null:
		gm.set_rocket_design(titan)
		await process_frame
		check(gm.can_launch_selected(), "Titan Ultra on Jupiter should be launchable")
		if lbl_block_title != null:
			check(not lbl_block_title.visible and lbl_block_title.text == "", "Title blocked message not cleared after rocket change")
		if lbl_block_mc != null:
			check(not lbl_block_mc.visible and lbl_block_mc.text == "", "Mission Control blocked message not cleared after rocket change")
		# Title active mission/planet updated for Jupiter.
		check(lbl_active_mission != null and lbl_active_mission.text.contains("JUPITER"), "Title active mission not updated for Jupiter")
		check(lbl_active_planet != null and lbl_active_planet.text == "JUPITER", "Title active planet not updated for Jupiter")

	# --- 4. Builder open/close from title and Mission Control ---
	btn_builder_title = _find_button(menu, "BtnRocketBuilder")
	check(btn_builder_title != null, "Title Rocket Builder button missing")
	if btn_builder_title != null:
		btn_builder_title.pressed.emit()
	await process_frame
	var editor: Control = menu.find_child("HangarEditorRoot", true, false) as Control
	check(editor != null and editor.visible, "Hangar editor did not open from title")
	if editor != null:
		var close_btn := _find_button(editor, "BtnHangarBack")
		check(close_btn != null, "Hangar editor back button missing")
		if close_btn != null:
			close_btn.pressed.emit()
			await process_frame
		check(not editor.visible, "Hangar editor still visible after close")
	check(title_screen.visible, "Title screen not visible after closing builder")
	# Round 28: the old 2D Builder/Hangar path still opens from the menu API.
	menu.open_legacy_builder("title")
	await process_frame
	var builder: Control = menu.find_child("RocketBuilder", true, false) as Control
	check(builder != null and builder.visible, "Legacy RocketBuilder did not open")
	if builder != null:
		var close_legacy := _find_button(builder, "BtnClose")
		if close_legacy != null:
			close_legacy.pressed.emit()
			await process_frame
		check(not builder.visible, "Legacy RocketBuilder still visible after close")
	btn_mc_title = _find_button(menu, "BtnMissionControl")
	if btn_mc_title != null:
		btn_mc_title.pressed.emit()
	await process_frame
	build_btn = _find_button(mc, "BtnBuildRocket")
	check(build_btn != null, "Mission Control Build Rocket button missing")
	if build_btn != null:
		build_btn.pressed.emit()
		await process_frame
		if editor != null:
			check(editor.visible, "Hangar editor not visible from Mission Control")
			var close_h := _find_button(editor, "BtnHangarBack")
			check(close_h != null, "Hangar editor back button missing from Mission Control")
			if close_h != null:
				close_h.pressed.emit()
				await process_frame
			check(not editor.visible, "Hangar editor still visible after closing from Mission Control")
	check(mc.visible, "MissionControl should remain open after closing the builder")

	# --- 5. Select Earth baseline and launch from Mission Control ---
	gm.set_rocket_design(RocketDesignScript.default_design())
	earth_btn = _find_button(mc, "PlanetButton_earth")
	if earth_btn != null:
		earth_btn.pressed.emit()
		await process_frame
	coastal_btn = _find_button(mc, "MissionButton_earth_coastal_01")
	if coastal_btn != null:
		coastal_btn.pressed.emit()
		await process_frame
	check(gm.get_selected_mission_id() == "earth_coastal_01", "Could not reselect baseline mission")
	launch_btn = _find_button(mc, "BtnLaunchSelected")
	if launch_btn != null:
		launch_btn.pressed.emit()
	await process_frame
	var gsheet = menu.get("_launch_sheet")
	check(gsheet != null and is_instance_valid(gsheet) and gsheet.visible, "Mission Control FLY opens the Launch Sheet for the valid launch")
	if gsheet != null:
		gsheet.btn_launch.pressed.emit()
	# Round 14e: the staged launch loader yields a painted frame per step.
	var _launch_wait := 0
	while not gm.is_game_active and _launch_wait < 300:
		await process_frame
		_launch_wait += 1
	await process_frame
	check(gm.is_game_active and not mc.visible, "Mission did not start from Mission Control launch")
	gm.return_to_menu()
	await process_frame
	check(not gm.is_game_active and title_screen.visible and not mc.visible, "return_to_menu after launch failed")

	# --- 6. Results: success, cause, next step (next mission, stronger rocket, retry) ---
	menu.set_result_context({
		"mission_id": "mars_landing",
		"mission_name": "Mars Landing",
		"planet_id": "mars",
		"planet_name": "Mars",
		"xp_before": 100,
		"xp_after": 400,
		"xp_gained": 300,
		"rank": "Pilot",
		"record": {"completed": true, "best_booster_error": 0.51, "best_ship_error": 0.42},
		"booster_error": 0.51,
		"ship_error": 0.42,
		"booster_success": true,
		"ship_success": true,
	})
	menu.show_results(true, 123.4, 400000.0, 180000.0, true, true)
	await process_frame
	check(results.visible, "Results screen not visible after show_results")
	var res_title: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultTitle")
	var res_mission: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultMission")
	var res_xp: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultXP")
	var res_details: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultDetails")
	var res_cause := _find_label(menu, "LblResultCause")
	var res_next := _find_label(menu, "LblResultNext")
	var btn_next := _find_button(menu, "BtnNextStep")
	check(res_title.text == "MISSION SUCCESS", "Success title wrong: " + res_title.text)
	check(_b(res_title.get_meta("success", false)), "Success meta wrong")
	check(res_mission.text.contains("Mars Landing") and res_mission.text.contains("Mars"), "Results mission line wrong: " + res_mission.text)
	check(res_xp.text.contains("300") and res_xp.text.contains("Pilot") and res_xp.text.contains("STAMP"), "Results XP line wrong: " + res_xp.text)
	check(res_details.text.contains("Mission Duration") and res_details.text.contains("Booster") and res_details.text.contains("Starship") and res_details.text.contains("Best landing error"), "Legacy results details incomplete: " + res_details.text)
	check(res_cause != null and res_cause.text.contains("landed safely") and res_cause.text.contains("0.51") and res_cause.text.contains("0.42"), "Success cause line missing numbers: " + (res_cause.text if res_cause != null else "null"))
	check(res_next != null and res_next.text.contains("Next step") and res_next.text.contains("another mission"), "Success next-step line missing: " + (res_next.text if res_next != null else "null"))
	check(btn_next != null and _is_primary(btn_next) and btn_next.text == "NEXT MISSION" and str(btn_next.get_meta("next_action", "")) == "next_mission", "Success next-step button wrong")
	var res_restart := _find_button(results, "BtnRestart")
	var res_mc_btn := _find_button(results, "BtnMissionControl")
	var res_title_btn := _find_button(results, "BtnTitle")
	check(res_restart != null and not _is_primary(res_restart) and res_mc_btn != null and not _is_primary(res_mc_btn) and res_title_btn != null and not _is_primary(res_title_btn), "Results secondary buttons should be muted")
	if btn_next != null:
		btn_next.pressed.emit()
		await process_frame
		check(not results.visible and mc.visible and not gm.is_game_active, "NEXT MISSION did not open Mission Control cleanly")
	back_btn = _find_button(mc, "BtnMissionControlBack")
	if back_btn != null:
		back_btn.pressed.emit()
		await process_frame

	# Fail: low TWR -> pick a stronger rocket.
	menu.set_result_context({"mission_name": "Jupiter Cloud Deck", "planet_name": "Jupiter", "failure_reason": "Rocket cannot lift off: TWR 0.63 at Jupiter", "booster_error": 0.0, "ship_error": 0.0, "xp_gained": 0, "rank": "Pilot"})
	menu.show_results(false, 5.0, 0.0, 0.0, false, false)
	await process_frame
	check(results.visible and res_title.text == "MISSION FAILED", "Fail title wrong: " + res_title.text)
	check(not _b(res_title.get_meta("success", true)), "Fail meta wrong")
	check(res_cause != null and res_cause.text.contains("What happened") and res_cause.text.contains("TWR 0.63"), "Fail cause line missing numbers: " + (res_cause.text if res_cause != null else "null"))
	check(res_next != null and res_next.text.contains("stronger rocket"), "Fail TWR next step should pick a stronger rocket: " + (res_next.text if res_next != null else "null"))
	check(btn_next != null and btn_next.text == "BUILD ROCKET" and str(btn_next.get_meta("next_action", "")) == "stronger_rocket", "Fail TWR next button wrong")
	if btn_next != null:
		btn_next.pressed.emit()
		await process_frame
		check(not results.visible and editor != null and editor.visible, "BUILD ROCKET next step did not open the Hangar editor")
		var close_b := _find_button(editor, "BtnHangarBack")
		if close_b != null:
			close_b.pressed.emit()
			await process_frame
	if title_screen.visible == false:
		if is_instance_valid(gm):
			gm.return_to_menu()
			await process_frame

	# Fail: crash -> retry.
	menu.set_result_context({"mission_name": "Coastal Flight / 01", "planet_name": "Earth", "failure_reason": "", "booster_error": 12.5, "ship_error": 0.8, "booster_vert_speed": -18.0, "ship_vert_speed": -1.2, "xp_gained": 0, "rank": "Cadet", "record": {"completed": false}})
	menu.show_results(false, 80.0, 0.0, 100000.0, false, true)
	await process_frame
	check(res_cause != null and res_cause.text.contains("Booster failed") and res_cause.text.contains("12.5"), "Crash cause line missing numbers: " + (res_cause.text if res_cause != null else "null"))
	check(res_next != null and res_next.text.contains("retry"), "Crash next step should retry: " + (res_next.text if res_next != null else "null"))
	check(btn_next != null and btn_next.text == "FLY AGAIN" and str(btn_next.get_meta("next_action", "")) == "retry", "Crash next button wrong")
	if btn_next != null:
		btn_next.pressed.emit()
		await process_frame
		check(not results.visible and title_screen.visible, "Retry next step with no active mission should return to the title")

	# Secondary results navigation still works.
	menu.set_result_context({"mission_name": "Mars Landing", "planet_name": "Mars", "xp_gained": 0, "rank": "Cadet", "record": {"completed": false}})
	menu.show_results(false, 80.0, 0.0, 0.0, false, true)
	await process_frame
	res_mc_btn = _find_button(results, "BtnMissionControl")
	if res_mc_btn != null:
		res_mc_btn.pressed.emit()
		await process_frame
	check(not results.visible and mc.visible and not gm.is_game_active, "Results Mission Control button path failed")
	back_btn = _find_button(mc, "BtnMissionControlBack")
	if back_btn != null:
		back_btn.pressed.emit()
		await process_frame
	menu.show_results(false, 80.0, 0.0, 0.0, false, true)
	await process_frame
	res_title_btn = _find_button(results, "BtnTitle")
	if res_title_btn != null:
		res_title_btn.pressed.emit()
		await process_frame
	check(not results.visible and title_screen.visible, "Results Title button path failed")

	# --- 7. Pause quit-to-title ---
	gm.start_mission()
	await tick(2)
	await process_frame
	gm.toggle_pause()
	await process_frame
	check(pause_menu.visible, "Pause menu not visible after toggle_pause")
	var pause_title_btn := _find_button(menu, "BtnMissionControlPause")
	if pause_title_btn != null:
		pause_title_btn.pressed.emit()
		await process_frame
	check(not gm.is_game_active and not pause_menu.visible and not paused and title_screen.visible, "Pause quit-to-title failed")

	_finish(main)

func _finish(main: Node) -> void:
	ProfileScript.reset_profile()
	SettingsStore.delete_file()
	AtmosphereScript.reset_to_earth()
	if paused:
		paused = false
	if is_instance_valid(main):
		main.queue_free()
	await process_frame
	await tick(2)
	print("MENU_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
