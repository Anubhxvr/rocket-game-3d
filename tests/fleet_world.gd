extends SceneTree
var failures: Array[String] = []
func check(value: bool, message: String) -> void:
	if not value: failures.append(message)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var gm = scene.get_node("GameManager")
	gm.enter_space_center("__Fleet_Validation__", false)
	gm.persistence_enabled = false
	gm.start_mission()
	while gm.staging_manager.current_state < gm.staging_manager.MissionState.SEPARATED_FLIGHT: await physics_frame
	for i in 120: await physics_frame
	gm.current_ship.engine_cluster.set_enabled(0, false)
	var old_fuel: float = gm.current_ship.propellant_mass
	var old_velocity: Vector3 = gm.current_ship.linear_velocity
	var old_phase: int = gm.staging_manager.guidance_ship.current_phase
	gm.select_fleet_vehicle(gm.fleet.id_of(gm.current_ship),false)
	gm.persistence_enabled = true
	check(gm.save_world() == OK, "World save failed")
	var path: String = gm.fleet.world_path(gm.world_name)
	var data: Dictionary = gm.fleet.read_world(gm.world_name)
	check(data.get("vehicles", []).size() == 2, "World did not serialize both stages")
	gm.return_to_menu()
	check(gm.load_world("__Fleet_Validation__"), "Saved world could not be restored")
	gm.persistence_enabled = false
	check(gm.view_only,"Resume unexpectedly granted flight control")
	check(absf(gm.current_ship.propellant_mass - old_fuel) < 0.001, "Resume changed propellant")
	check(gm.current_ship.linear_velocity.distance_to(old_velocity) < 0.001, "Resume changed velocity")
	check(gm.staging_manager.guidance_ship.current_phase == old_phase, "Resume lost guidance phase")
	check(not gm.current_ship.engine_cluster.enabled[0], "Resume lost engine isolation")
	gm.current_ship.engine_cluster.set_enabled(0, true)
	await process_frame
	var old_ship = gm.current_ship
	var old_booster = gm.current_booster
	var booster_id: int = gm.fleet.id_of(old_booster)
	gm.restart_mission(true)
	await process_frame
	check(gm.fleet.vehicles.size() == 3 and is_instance_valid(old_ship), "Retained launch deleted existing craft")
	check(gm.select_fleet_vehicle(gm.fleet.id_of(old_ship), false) and gm.view_only, "View did not remain separate from control")
	check(gm.select_fleet_vehicle(gm.fleet.id_of(old_ship), true) and not gm.view_only, "Control could not be acquired")
	check(not gm.delete_fleet_vehicle(booster_id), "Allowed deletion of flying craft")
	old_booster.finish_recovery("SAFE_TOUCHDOWN")
	check(gm.delete_fleet_vehicle(booster_id), "Could not delete recovered booster")
	await process_frame
	check(not gm.fleet.vehicles.has(booster_id) and not is_instance_valid(old_booster), "Fleet deletion left collider")
	# Corrupt saves must fail before replacing a running world.
	var previous_stack = gm.current_stack
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"schema":1,"name":"__Fleet_Validation__","vehicles":[{}],"active":{},"state":0,"elapsed":0,"countdown":4,"next_id":2}')
	file.close()
	check(not gm.load_world("__Fleet_Validation__") and gm.current_stack == previous_stack, "Corrupt save replaced live mission")
	DirAccess.remove_absolute(path)
	gm.return_to_menu()
	scene.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("FLEET WORLD ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
