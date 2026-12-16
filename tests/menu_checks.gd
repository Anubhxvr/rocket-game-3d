extends SceneTree
## Headless checks for the menu flow: title summary, Mission Control planet map,
## mission selection, rocket compatibility warnings, rocket builder overlay,
## launch, pause quit-to-title and the results screen with progress context.
## Resets user://pilot_profile.cfg at start and end so no junk stays behind.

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

func run() -> void:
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

	# --- 0. Quality presets, phone/laptop defaults and pause FPS counter ---
	var opt_quality := menu.get_node_or_null("PauseMenu/Panel/VBox/OptQuality") as OptionButton
	check(opt_quality != null, "OptQuality missing")
	if opt_quality != null:
		check(opt_quality.item_count == 2, "OptQuality should have 2 options")
		check(opt_quality.get_item_text(0).contains("Low"), "Low option label missing: " + opt_quality.get_item_text(0))
		check(opt_quality.get_item_text(1) == QualityTier.option_labels()[1], "Second option label wrong: " + opt_quality.get_item_text(1))
		check(opt_quality.selected == 1, "Higher quality default should be selected, got %d" % opt_quality.selected)
	check(MenuController.default_quality_index(true) == 0, "Phone default should be Low")
	check(MenuController.default_quality_index(false) == 1, "Laptop default should be the higher option")
	check(not TouchControls.is_phone_device(), "Headless desktop should not be detected as a phone")
	check(str(ProjectSettings.get_setting("application/config/name")) == "Aether Space Project", "Window/project title must be Aether Space Project")
	var title_lbl := menu.get_node("TitleScreen/Panel/VBox/Title") as Label
	check(title_lbl != null and title_lbl.text == "AETHER SPACE PROJECT", "Title screen header must be AETHER SPACE PROJECT")
	var lbl_fps := menu.get_node_or_null("PauseMenu/Panel/VBox/LblFPS") as Label
	check(lbl_fps != null, "Pause menu FPS label missing")
	if lbl_fps != null:
		menu._update_fps_label(58)
		check(lbl_fps.text == "FPS: 58", "FPS label text wrong: " + lbl_fps.text)
		var fps_updates_before: int = menu.fps_label_updates
		menu._update_fps_label(58)
		check(menu.fps_label_updates == fps_updates_before, "FPS label updated for an unchanged value")
		menu._update_fps_label(61)
		check(lbl_fps.text == "FPS: 61" and menu.fps_label_updates == fps_updates_before + 1, "FPS label did not update on change")

	# --- 1. Title summary ---
	var lbl_mission: Label = menu.get_node("TitleScreen/Panel/VBox/LblMissionInfo")
	var lbl_rocket: Label = menu.get_node("TitleScreen/Panel/VBox/LblRocketInfo")
	var lbl_progress: Label = menu.get_node("TitleScreen/Panel/VBox/LblProgress")
	check(title_screen.visible, "Title screen should be visible at start")
	check(lbl_mission.text.contains("Coastal Flight / 01") and lbl_mission.text.contains("Earth"), "Title mission summary wrong: " + lbl_mission.text)
	check(lbl_rocket.text.contains("Coastal Standard"), "Title rocket summary wrong: " + lbl_rocket.text)
	check(lbl_progress.text.contains("XP") and lbl_progress.text.contains("Cadet") and lbl_progress.text.contains("0/"), "Title progress line wrong: " + lbl_progress.text)

	# --- 2. Open Mission Control ---
	var btn_mc_title: Button = menu.get_node("TitleScreen/Panel/VBox/BtnMissionControl")
	check(btn_mc_title != null, "Title Mission Control button missing")
	btn_mc_title.pressed.emit()
	await process_frame
	var mc: Control = menu.get_node_or_null("MissionControl")
	check(mc != null, "MissionControl node missing")
	check(mc != null and mc.visible, "MissionControl did not open from the title button")
	if mc == null:
		_finish(main)
		return

	# --- 3. Planet map has all worlds as big buttons ---
	var planet_ids: Array = PlanetCatalogScript.get_ids()
	check(planet_ids.size() == 9, "Expected 9 worlds, got %d" % planet_ids.size())
	for pid in planet_ids:
		var pid_s := str(pid)
		var pb := _find_button(mc, "PlanetButton_" + pid_s)
		check(pb != null, "Missing planet button for " + pid_s)
		if pb != null:
			check(pb.custom_minimum_size.x >= 44.0 and pb.custom_minimum_size.y >= 44.0, "Planet button too small: " + pid_s)

	# --- 4. Browse every planet: detail text and mission cards update ---
	for pid in planet_ids:
		var pid_s := str(pid)
		var pb := _find_button(mc, "PlanetButton_" + pid_s)
		if pb == null:
			continue
		pb.pressed.emit()
		await process_frame
		var planet := PlanetCatalogScript.get_planet(pid_s)
		var lbl_name := _find_label(mc, "LblPlanetName")
		check(lbl_name != null and lbl_name.text == str(planet.get("name", "")), "Planet detail name mismatch for %s: %s" % [pid_s, lbl_name.text if lbl_name != null else "null"])
		var lbl_stats := _find_label(mc, "LblPlanetStats")
		check(lbl_stats != null and lbl_stats.text.contains("Surface gravity"), "Planet stats missing for " + pid_s)
		var lbl_facts := _find_label(mc, "LblPlanetFacts")
		check(lbl_facts != null and lbl_facts.text.contains("•"), "Planet facts missing for " + pid_s)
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

	# --- 5. Select a mission on Mars ---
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
	check(str(AtmosphereScript.get_active_planet().get("id", "")) == "mars", "Atmosphere active planet is not mars after selection: " + str(AtmosphereScript.get_active_planet().get("id", "")))
	var mars_card := _find_button(mc, "MissionButton_mars_landing")
	check(mars_card != null and mars_card.text.contains("ACTIVE"), "Selected mission card not marked ACTIVE")

	# --- 6. Rocket compatibility warning on Jupiter, then fix with Titan Ultra ---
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
		check(standard_twr < 1.0, "Expected Coastal Standard TWR below 1.0 on Jupiter, got %.2f" % standard_twr)
		check(compat.text.contains("cannot lift off") and compat.text.contains("Build a stronger rocket"), "Low-TWR warning missing on Jupiter with Coastal Standard: " + compat.text)
	var titan: RocketDesign = null
	for preset in RocketDesignScript.presets():
		if preset is RocketDesign and str(preset.design_name) == "Titan Ultra":
			titan = preset
			break
	check(titan != null, "Titan Ultra preset missing from RocketDesign.presets()")
	if titan != null:
		gm.set_rocket_design(titan)
		await process_frame
		compat = _find_label(mc, "LblRocketCompat")
		if compat != null:
			check(not compat.text.contains("cannot lift off"), "Titan Ultra still shows cannot lift off on Jupiter: " + compat.text)
			check(compat.text.contains("Titan Ultra"), "Compatibility line does not name Titan Ultra: " + compat.text)

	# --- 7. Back to title, open builder from title and close it ---
	var back_btn := _find_button(mc, "BtnMissionControlBack")
	check(back_btn != null, "Mission Control back button missing")
	if back_btn != null:
		back_btn.pressed.emit()
		await process_frame
	check(not mc.visible, "MissionControl still visible after back button")
	check(title_screen.visible, "Title screen not visible after MissionControl back")
	check(gm.get_selected_mission_id() == "jupiter_clouds", "Mission selection changed unexpectedly when closing MissionControl")

	var btn_builder_title: Button = menu.get_node("TitleScreen/Panel/VBox/BtnRocketBuilder")
	check(btn_builder_title != null, "Title Rocket Builder button missing")
	if btn_builder_title != null:
		btn_builder_title.pressed.emit()
	await process_frame
	var builder: Control = menu.find_child("RocketBuilder", true, false) as Control
	check(builder != null, "RocketBuilder overlay not instantiated")
	if builder != null:
		check(builder.visible, "RocketBuilder not visible after pressing BtnRocketBuilder")
		var close_btn := _find_button(builder, "BtnClose")
		check(close_btn != null, "Builder close button missing")
		if close_btn != null:
			close_btn.pressed.emit()
			await process_frame
		check(not builder.visible, "RocketBuilder still visible after close")
	check(title_screen.visible, "Title screen not visible after closing builder")

	# --- 8. Open builder from Mission Control and return ---
	btn_mc_title.pressed.emit()
	await process_frame
	var btn_build_mc := _find_button(mc, "BtnBuildRocket")
	check(btn_build_mc != null, "Mission Control Build Rocket button missing")
	if btn_build_mc != null:
		btn_build_mc.pressed.emit()
		await process_frame
	if builder != null:
		check(builder.visible, "RocketBuilder not visible from Mission Control")
		var close_top := _find_button(builder, "BtnCloseTop")
		check(close_top != null, "Builder top close button missing")
		if close_top != null:
			close_top.pressed.emit()
			await process_frame
		check(not builder.visible, "RocketBuilder still visible after closing from Mission Control")
	check(mc.visible, "MissionControl should remain open after closing the builder")

	# --- 9. Select Earth baseline mission and launch from Mission Control ---
	gm.set_rocket_design(RocketDesignScript.default_design())
	await process_frame
	var earth_btn := _find_button(mc, "PlanetButton_earth")
	if earth_btn != null:
		earth_btn.pressed.emit()
		await process_frame
	var coastal_btn := _find_button(mc, "MissionButton_earth_coastal_01")
	check(coastal_btn != null, "Earth Coastal Flight mission card missing")
	if coastal_btn != null:
		coastal_btn.pressed.emit()
		await process_frame
	check(gm.get_selected_mission_id() == "earth_coastal_01", "Could not reselect baseline mission: " + gm.get_selected_mission_id())
	var launch_btn := _find_button(mc, "BtnLaunchSelected")
	check(launch_btn != null, "Mission Control launch button missing")
	if launch_btn != null:
		launch_btn.pressed.emit()
	await tick(3)
	await process_frame
	check(gm.is_game_active, "Mission did not start from Mission Control launch")
	check(not mc.visible, "MissionControl still visible after launch")

	# --- 10. Return to title ---
	gm.return_to_menu()
	await process_frame
	check(not gm.is_game_active, "return_to_menu did not stop the game")
	check(title_screen.visible, "Title screen not visible after return_to_menu")
	check(not mc.visible, "MissionControl hidden state wrong after return_to_menu")

	# --- 11. Pause menu quit-to-title ---
	gm.start_mission()
	await tick(2)
	await process_frame
	gm.toggle_pause()
	await process_frame
	check(pause_menu.visible, "Pause menu not visible after toggle_pause")
	var pause_title_btn := _find_button(menu, "BtnMissionControlPause")
	check(pause_title_btn != null, "Pause quit-to-title button missing")
	if pause_title_btn != null:
		pause_title_btn.pressed.emit()
		await process_frame
	check(not gm.is_game_active, "Pause quit button did not end the mission")
	check(not pause_menu.visible, "Pause menu still visible after quitting to title")
	check(not paused, "SceneTree still paused after quitting to title")
	check(title_screen.visible, "Title screen not visible after pause quit")

	# --- 11b. Launch block for rockets with TWR below 1.0 ---
	check(gm.can_launch_selected(), "Earth baseline should be launchable before block test")
	check(gm.get_launch_block_reason() == "", "Earth baseline launch block reason should be empty")
	check(gm.select_mission("jupiter_clouds"), "Could not select Jupiter Cloud Deck for launch block test")
	gm.set_rocket_design(RocketDesignScript.default_design())
	await process_frame
	check(not gm.can_launch_selected(), "Jupiter + Coastal Standard should be blocked (TWR < 1.0)")
	var block_reason: String = gm.get_launch_block_reason()
	check(block_reason.contains("Coastal Standard") and block_reason.contains("TWR") and block_reason.contains("Jupiter") and block_reason.contains("cannot lift off"), "Launch block reason not clear: " + block_reason)

	# Mission Control: LAUNCH SELECTED MISSION must not start, and must show the message.
	var mc_open_btn: Button = menu.get_node("TitleScreen/Panel/VBox/BtnMissionControl")
	mc_open_btn.pressed.emit()
	await process_frame
	check(mc.visible, "MissionControl did not open for launch block test")
	var lbl_block_mc := _find_label(mc, "LblLaunchBlockedMC")
	check(lbl_block_mc != null, "Mission Control launch-blocked label missing")
	var state_before_block = gm.staging_manager.current_state
	var timer_before_block: float = gm.staging_manager.countdown_timer
	if launch_btn != null:
		launch_btn.pressed.emit()
	await tick(2)
	await process_frame
	check(not gm.is_game_active, "Blocked Mission Control launch started the game")
	check(mc.visible, "MissionControl hidden after blocked Mission Control launch")
	check(gm.staging_manager.current_state == state_before_block and is_equal_approx(gm.staging_manager.countdown_timer, timer_before_block), "Blocked Mission Control launch changed staging state or countdown")
	if lbl_block_mc != null:
		check(lbl_block_mc.visible, "Mission Control launch-blocked message not visible")
		check(lbl_block_mc.text.contains("Coastal Standard") and lbl_block_mc.text.contains("TWR") and lbl_block_mc.text.contains("Jupiter") and lbl_block_mc.text.contains("cannot lift off"), "Mission Control launch-blocked message incomplete: " + lbl_block_mc.text)
		check(lbl_block_mc.text.contains("TWR 1.00") or lbl_block_mc.text.contains("stronger rocket"), "Mission Control launch-blocked message missing next step: " + lbl_block_mc.text)

	# Title screen: Start Mission button must not start, and must show the message.
	if back_btn != null:
		back_btn.pressed.emit()
	await process_frame
	check(title_screen.visible and not mc.visible, "Title screen not shown after leaving MissionControl")
	var btn_launch_title: Button = menu.get_node("TitleScreen/Panel/VBox/BtnLaunch")
	var lbl_block_title := _find_label(menu, "LblLaunchBlocked")
	check(btn_launch_title != null, "Title Start Mission button missing")
	check(lbl_block_title != null, "Title launch-blocked label missing")
	if btn_launch_title != null:
		btn_launch_title.pressed.emit()
	await process_frame
	check(not gm.is_game_active, "Blocked title Start button started the game")
	check(title_screen.visible, "Title hidden after blocked Start button")
	if lbl_block_title != null:
		check(lbl_block_title.visible, "Title launch-blocked message not visible")
		check(lbl_block_title.text.contains("Coastal Standard") and lbl_block_title.text.contains("TWR") and lbl_block_title.text.contains("Jupiter") and lbl_block_title.text.contains("cannot lift off"), "Title launch-blocked message incomplete: " + lbl_block_title.text)

	# Direct start_mission() and the Enter/launch action must also refuse to start.
	var direct_start: bool = gm.start_mission()
	await tick(2)
	check(not direct_start, "start_mission() returned true for a blocked rocket")
	check(not gm.is_game_active, "Direct start_mission() started a blocked mission")
	var enter_event := InputEventAction.new()
	enter_event.action = "launch"
	enter_event.pressed = true
	gm._input(enter_event)
	await tick(2)
	check(not gm.is_game_active, "Enter/launch action started a blocked mission")
	check(title_screen.visible, "Title hidden after blocked Enter/launch action")

	# A valid rocket (Titan Ultra, found dynamically) clears the message and launches.
	var titan_for_block: RocketDesign = null
	for preset in RocketDesignScript.presets():
		if preset is RocketDesign and str(preset.design_name) == "Titan Ultra":
			titan_for_block = preset
			break
	check(titan_for_block != null, "Titan Ultra preset missing for launch block test")
	if titan_for_block != null:
		gm.set_rocket_design(titan_for_block)
		await process_frame
		check(gm.can_launch_selected(), "Titan Ultra on Jupiter should be launchable: " + gm.get_launch_block_reason())
		if lbl_block_title != null:
			check(not lbl_block_title.visible and lbl_block_title.text == "", "Title launch-blocked message not cleared after rocket change: " + lbl_block_title.text)
		if lbl_block_mc != null:
			check(not lbl_block_mc.visible and lbl_block_mc.text == "", "Mission Control launch-blocked message not cleared after rocket change: " + lbl_block_mc.text)
		if btn_launch_title != null:
			btn_launch_title.pressed.emit()
		await tick(3)
		await process_frame
		check(gm.is_game_active, "Valid Titan Ultra on Jupiter did not start from title")
		check(not title_screen.visible, "Title still visible after valid launch from title")
		gm.return_to_menu()
		await process_frame
		check(not gm.is_game_active and title_screen.visible, "return_to_menu after launch block test failed")
	# Restore the Earth baseline selection for the remaining checks.
	check(gm.select_mission("earth_coastal_01"), "Could not restore Earth mission after launch block test")
	gm.set_rocket_design(RocketDesignScript.default_design())
	await process_frame
	check(gm.can_launch_selected(), "Earth baseline should be launchable again after launch block test")

	# --- 12. Results screen with mission/planet/XP context ---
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
	})
	menu.show_results(true, 123.4, 400000.0, 180000.0, true, true)
	await process_frame
	check(results.visible, "Results screen not visible after show_results")
	var res_title: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultTitle")
	var res_mission: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultMission")
	var res_xp: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultXP")
	var res_details: Label = menu.get_node("ResultsScreen/Panel/VBox/LblResultDetails")
	check(res_title.text == "FULL MISSION SUCCESS!", "Results title wrong: " + res_title.text)
	check(res_mission.text.contains("Mars Landing") and res_mission.text.contains("Mars"), "Results mission line wrong: " + res_mission.text)
	check(res_xp.text.contains("300") and res_xp.text.contains("Pilot") and res_xp.text.contains("STAMP"), "Results XP line wrong: " + res_xp.text)
	check(res_details.text.contains("Mission Duration") and res_details.text.contains("Booster") and res_details.text.contains("Starship"), "Results details missing stage lines: " + res_details.text)
	check(res_details.text.contains("Best landing error"), "Results best-error line missing: " + res_details.text)

	var res_mc_btn: Button = menu.get_node("ResultsScreen/Panel/VBox/ResultNav/BtnMissionControl")
	check(res_mc_btn != null, "Results Mission Control button missing")
	if res_mc_btn != null:
		res_mc_btn.pressed.emit()
		await process_frame
		check(not results.visible, "Results screen still visible after Mission Control button")
		check(mc.visible, "MissionControl not visible after results Mission Control button")
		check(not gm.is_game_active, "Game active after returning from results")
	# --- 13. Results title button path: show results again and press TITLE ---
	if back_btn != null:
		back_btn.pressed.emit()
		await process_frame
	menu.show_results(false, 80.0, 0.0, 0.0, false, true)
	await process_frame
	check(results.visible, "Results screen did not reopen")
	var res_title_btn: Button = menu.get_node("ResultsScreen/Panel/VBox/ResultNav/BtnTitle")
	check(res_title_btn != null, "Results Title button missing")
	if res_title_btn != null:
		res_title_btn.pressed.emit()
		await process_frame
		check(not results.visible, "Results screen still visible after Title button")
		check(title_screen.visible, "Title screen not visible after results Title button")

	_finish(main)

func _finish(main: Node) -> void:
	ProfileScript.reset_profile()
	AtmosphereScript.reset_to_earth()
	if paused:
		paused = false
	if is_instance_valid(main):
		main.queue_free()
	await process_frame
	await tick(2)
	print("MENU_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
