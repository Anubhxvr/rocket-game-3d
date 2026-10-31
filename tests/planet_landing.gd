extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message); push_error(message)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/earth-orbit-fleet.json"))
	var flight: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/mars-descent.json"))
	data.name = "__Mars_Landing_Validation__"
	data.campaign.epoch = flight.state[6]
	data.campaign.session.epoch = flight.state[6]
	for record in data.campaign.session.craft:
		var state: OrbitalState = preload("res://scripts/campaign_save.gd").state_from(record.state)
		OrbitalMechanics.coast(state,flight.state[6]-state.epoch,OrbitalMechanics.EARTH_MU)
		record.state = Array(state.packed())
		if record.id == data.campaign.session.selected_id:
			record.state = flight.state; record.navigation = flight.navigation; record.center = "Mars"
			record.orientation = flight.orientation; record.fuel = flight.fuel; record.autopilot = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	Engine.max_fps = 0
	var path: String = gm.fleet.world_path(data.name)
	DirAccess.make_dir_recursive_absolute("user://worlds")
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(data,"",true,true))
	check(gm.load_world(data.name),"Mars descent world restore failed")
	if not failures.is_empty(): main.queue_free(); quit(1); return
	gm.persistence_enabled = false
	Engine.max_fps = 0
	var saved := false
	var landed := false
	for i in 20000:
		await physics_frame
		if gm.campaign.surface_regions.is_empty(): continue
		var surface = gm.campaign.surface_regions.values()[0]
		if i % 600 == 0: print("LOCAL ",i," h=",surface.body.ground_clearance," v=",surface.body.linear_velocity," fuel=",surface.body.propellant_mass," phase=",surface.guide.current_phase)
		if i == 120 and "--native" in OS.get_cmdline_user_args():
			await process_frame; RenderingServer.force_draw()
			root.get_texture().get_image().save_png("res://docs/validation/mars-local-landing.png")
		if i > 600 and not saved:
			gm.persistence_enabled = true
			check(gm.save_world() == OK,"In-flight surface save failed")
			check(gm.load_world(data.name),"In-flight surface restore failed")
			gm.persistence_enabled = false
			Engine.max_fps = 0
			saved = true
			continue
		if surface.body.recovery_result != "":
			print("CONTACT ",surface.body.recovery_details," position=",surface.body.global_position," target=",surface.site)
			landed = surface.body.is_touchdown
			if "--native" in OS.get_cmdline_user_args():
				await process_frame; RenderingServer.force_draw()
				root.get_texture().get_image().save_png("res://docs/validation/mars-touchdown.png")
			break
	check(landed,"Mars physical landing failed")
	if landed:
		gm.persistence_enabled = true
		check(gm.save_world() == OK and gm.load_world(data.name),"Landed surface save/resume failed")
		gm.persistence_enabled = false
		await physics_frame
		var surface = gm.campaign.surface_regions.values()[0]
		check(surface.body.is_touchdown and surface.body.freeze,"Landed surface body did not remain secured")
		check(surface.body.get_world_3d() != gm.world_node.get_world_3d(),"Mars reused Earth's physics world")
	gm.return_to_menu()
	DirAccess.remove_absolute(path)
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("PLANET LANDING ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
