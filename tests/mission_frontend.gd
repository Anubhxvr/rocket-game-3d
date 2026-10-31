extends SceneTree
var failures: Array[String] = []
func check(value: bool, message: String) -> void:
	if not value: failures.append(message)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var gm = main.get_node("GameManager")
	var front = gm.menu_controller.frontend
	Engine.max_fps = 0
	check(front != null and front.settings_panel != null, "Frontend not initialized")
	front.show_world_setup()
	front.world_name.text = "   "
	front._enter_world()
	check(front.world_panel.visible and not gm.is_game_active, "Empty world name accepted")
	front.world_name.text = "__Mission_Frontend_Validation__"
	DirAccess.remove_absolute(gm.fleet.world_path(front.world_name.text))
	front.flight_mode.select(1)
	front._enter_world()
	gm.persistence_enabled = false
	await process_frame
	check(gm.world_name == "__Mission_Frontend_Validation__" and gm.is_game_active, "World setup not applied")
	check(gm.staging_manager.current_state == 0 and gm.current_stack.freeze, "World entry started countdown")
	check(not gm.current_stack.is_autopilot, "Manual choice lost")
	var stack = gm.current_stack
	var cluster = stack.engine_cluster
	check(cluster.enabled.size() == 33 and stack.engine_bells.size() == 33, "33-engine layout missing")
	check(cluster.thrust_center().length() < 0.00001, "All-engine layout is not balanced")
	check(not cluster.set_enabled(-1, false) and not cluster.set_enabled(33, false), "Invalid engine accepted")
	cluster.set_enabled(0, false)
	check(absf(stack.available_thrust() - stack.max_thrust * 32.0 / 33.0) < 0.01, "Engine shutdown did not reduce thrust")
	check(cluster.thrust_center().length() > 0.01, "Asymmetric shutdown did not move thrust centroid")
	var before: float = stack.propellant_mass
	stack.current_throttle = 1
	stack.set_engine(true, 1)
	stack._update_fuel_and_mass(0.1)
	var expected: float = stack.max_thrust * 32.0 / 33.0 / (stack.specific_impulse * 9.80665) * 0.1
	check(absf(before - stack.propellant_mass - expected) < 0.001, "Engine fuel does not match actual thrust")
	for i in 33: cluster.set_enabled(i, false)
	before = stack.propellant_mass
	stack._update_fuel_and_mass(0.1)
	check(stack.available_thrust() == 0 and stack.propellant_mass == before, "All-off cluster burned propellant")
	for i in 33: cluster.set_enabled(i, true)
	cluster.set_enabled(0, false)
	gm.staging_manager.current_state = gm.staging_manager.MissionState.ASCENT
	check(not gm.request_manual_separation(), "Separation accepted under thrust")
	stack.set_engine(false)
	stack.current_throttle = 0
	stack.position.y = 2000
	stack.linear_velocity = Vector3(5,220,0)
	var old_momentum: Vector3 = stack.linear_velocity * stack.mass
	check(gm.request_manual_separation(), "Manual separation rejected after cutoff")
	await physics_frame
	check(gm.current_booster.is_autopilot and not gm.current_ship.is_autopilot, "Control ownership lost at separation")
	check(gm.selected_vehicle == gm.current_ship, "Manual player lost ship at separation")
	check(not gm.current_booster.engine_cluster.enabled[0], "Engine mask lost during staging")
	check(gm.current_ship.engine_cluster.enabled.size() == 6, "Ship engine layout missing")
	var momentum: Vector3 = gm.current_booster.linear_velocity * gm.current_booster.mass + gm.current_ship.linear_velocity * gm.current_ship.mass
	check(momentum.distance_to(old_momentum) / old_momentum.length() < 0.002, "Separation did not conserve momentum")
	gm.selected_vehicle = gm.current_booster
	gm.current_booster.is_touchdown = true
	gm._physics_process(0)
	check(gm.selected_vehicle == gm.current_ship, "Touchdown did not switch camera back to ship")
	gm.return_to_menu()
	await process_frame
	check(not paused and not gm.is_game_active and gm.menu_controller.get_node("TitleScreen").visible, "Menu return left simulation active or paused")
	check(gm.current_booster == null and gm.current_ship == null and gm.current_stack.freeze, "Menu return retained stale stages")
	var prefs = preload("res://scripts/player_settings.gd").new()
	prefs.values.fps = 120
	prefs.values.engines = 0.25
	check(prefs.save_to("user://test-preferences.cfg") == OK, "Settings save failed")
	var restored = preload("res://scripts/player_settings.gd").new()
	restored.load_from("user://test-preferences.cfg")
	check(restored.values.fps == 120 and restored.values.engines == 0.25, "Settings round trip failed")
	DirAccess.remove_absolute("user://test-preferences.cfg")
	front.settings.values.language = 1
	front._translate()
	check(front.localized[1].node.text.contains("nästa"), "Menu language did not update")
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("MISSION FRONTEND ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
