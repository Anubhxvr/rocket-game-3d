extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: run.call_deferred()
func capture(label: String) -> void:
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/validation/expedition-%s.png" % label)
func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	Engine.max_fps = 0 # Accelerated capture fixture; fixed physics cadence still 60 Hz.
	AudioManager.instance.announcer_enabled = false
	var front = gm.menu_controller.frontend
	front.world_name.text = "__Expedition_Native_Validation__"
	front.mission_mode.select(1)
	DirAccess.remove_absolute(gm.fleet.world_path(front.world_name.text))
	front.show_world_setup()
	await capture("setup")
	if front.world_panel.get_global_rect().end.y > 720: failures.append("Expedition setup overflows viewport")
	front._enter_world()
	gm.persistence_enabled = false
	await capture("pad")
	gm.start_mission()
	var captures := {}
	for i in 66000:
		await physics_frame
		var mission = gm.campaign
		if gm.staging_manager.mission_elapsed_time > 8 and not captures.has("launch"):
			captures.launch = true
			await capture("launch")
		if mission.booster and not captures.has("separation"):
			captures.separation = true
			await capture("separation")
		if mission.ascent.phase == "SHIP ASCENT" and mission.ascent.elapsed > 220 and not captures.has("ship"):
			captures.ship = true
			mission.open_orbit_view(mission.ascent_ship_id,false)
			await capture("ship-ascent")
			gm.orbital_operations.close()
		if mission.booster and mission.booster.handed_to_local and not captures.has("handoff"):
			captures.handoff = true
			await capture("landing-handoff")
		if mission.orbital_ready and is_instance_valid(gm.current_booster) and gm.current_booster.is_touchdown:
			mission.open_orbit_view(mission.ascent_ship_id,false)
			await capture("orbit")
			gm.orbital_operations.planet_view = true
			await capture("planet")
			gm.orbital_operations._plan_mars_transfer()
			await capture("mars-plan")
			break
	if not gm.campaign.orbital_ready: failures.append("Native expedition did not reach orbit")
	if not is_instance_valid(gm.current_booster) or not gm.current_booster.is_touchdown: failures.append("Native expedition did not recover booster")
	gm.return_to_menu()
	await capture("returned")
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("EARTH CAMPAIGN NATIVE ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
