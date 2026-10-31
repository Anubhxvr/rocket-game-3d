extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var gm = scene.get_node("GameManager")
	gm.enter_space_center("__Resume_Flight_Validation__",false)
	gm.persistence_enabled = false
	gm.start_mission()
	while gm.staging_manager.mission_elapsed_time < 100: await physics_frame
	gm.persistence_enabled = true
	check(gm.save_world() == OK,"In-flight save failed")
	check(gm.load_world(gm.world_name),"In-flight restore failed")
	gm.persistence_enabled = false
	var frames := 0
	while gm.staging_manager.current_state != gm.staging_manager.MissionState.MISSION_COMPLETE and frames < 66000:
		await physics_frame
		frames += 1
	check(gm.current_booster.recovery_result == "SAFE_TOUCHDOWN","Restored booster failed: %s" % gm.current_booster.recovery_result)
	check(gm.current_ship.recovery_result == "SAFE_TOUCHDOWN","Restored ship failed: %s" % gm.current_ship.recovery_result)
	gm.current_booster.recovery_result = "CRASH"
	gm.current_booster.is_touchdown = false
	gm.staging_manager.current_state = gm.staging_manager.MissionState.SEPARATED_FLIGHT
	check(gm.delete_fleet_vehicle(gm.fleet.id_of(gm.current_booster)),"Terminal crash deletion failed")
	gm.staging_manager._check_mission_conclusion()
	check(gm.staging_manager.current_state == gm.staging_manager.MissionState.MISSION_COMPLETE,"Deleted failed stage blocked mission conclusion")
	DirAccess.remove_absolute(gm.fleet.world_path(gm.world_name))
	gm.return_to_menu()
	scene.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("FLEET RESUME FLIGHT ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
