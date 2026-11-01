extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message); push_error(message)
func _initialize() -> void: run.call_deferred()
func quiet(node: Node) -> void:
	node.set_process(false)
	for child in node.get_children(): quiet(child)
func capture(surface: PlanetSurface, output: String) -> void:
	await process_frame
	await process_frame
	surface._process(0)
	RenderingServer.force_draw(); RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/validation/"+output+".png")
func flush_render() -> void:
	await process_frame
	await process_frame
	RenderingServer.force_draw(); RenderingServer.force_draw()
func run() -> void:
	var earth := "--earth" in OS.get_cmdline_user_args()
	var tanker := earth and "--tanker" in OS.get_cmdline_user_args()
	var desired_body := "Earth" if earth else "Mars"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/mars-departure-world.json" if earth and not tanker else "res://docs/validation/earth-orbit-fleet.json"))
	var descent := "tanker-earth-descent" if tanker else ("earth-descent" if earth else "mars-descent")
	var flight: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/"+descent+".json"))
	data.name = "__Earth_Landing_Validation__" if earth else "__Mars_Landing_Validation__"
	if tanker: data.name = "__Tanker_Landing_Validation__"
	data.campaign.epoch = flight.state[6]
	data.campaign.session.epoch = flight.state[6]
	for record in data.campaign.session.craft:
		var state: OrbitalState = preload("res://scripts/campaign_save.gd").state_from(record.state)
		OrbitalMechanics.coast(state,flight.state[6]-state.epoch,CelestialBodies.mu(record.get("center","Earth")))
		record.state = Array(state.packed())
		if record.id == data.campaign.session.selected_id:
			record.state = flight.state; record.navigation = flight.navigation; record.center = desired_body
			record.orientation = flight.orientation; record.fuel = flight.fuel; record.autopilot = true
	print("FIXTURE / ready")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	print("SCENE / ready")
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	Engine.max_fps = 0
	var path: String = gm.fleet.world_path(data.name)
	DirAccess.make_dir_recursive_absolute("user://worlds")
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(data,"",true,true))
	print("LOAD / begin")
	check(gm.load_world(data.name),"Mars descent world restore failed")
	print("LOAD / end")
	if not failures.is_empty(): main.queue_free(); quit(1); return
	gm.persistence_enabled = false
	Engine.max_fps = 0
	var saved := false
	var landed := false
	for i in 20000:
		await physics_frame
		if i % 600 == 0 and "--native" not in OS.get_cmdline_user_args(): quiet(main)
		if i % 600 == 0: print("CLOCK / ",i," epoch=",gm.campaign.epoch," active=",gm.is_game_active," paused=",gm.is_paused," phase=",gm.campaign.session.active().navigation.get("phase"))
		var surface = target_surface(gm,desired_body)
		if surface == null: continue
		if i % 600 == 0: print("LOCAL ",i," h=",surface.body.ground_clearance," v=",surface.body.linear_velocity," fuel=",surface.body.propellant_mass," phase=",surface.guide.current_phase)
		if i == 120 and "--native" in OS.get_cmdline_user_args():
			await capture(surface,"earth-local-landing" if earth else "mars-local-landing")
		if i > 600 and not saved:
			gm.persistence_enabled = true
			check(gm.save_world() == OK,"In-flight surface save failed")
			check(gm.load_world(data.name),"In-flight surface restore failed")
			if "--native" in OS.get_cmdline_user_args(): await flush_render()
			gm.persistence_enabled = false
			Engine.max_fps = 0
			saved = true
			continue
		if surface.body.recovery_result != "":
			print("CONTACT ",surface.body.recovery_details," position=",surface.body.global_position," target=",surface.site)
			landed = surface.body.is_touchdown
			if "--native" in OS.get_cmdline_user_args():
				await capture(surface,"earth-touchdown" if earth else "mars-touchdown")
			break
	check(landed,"Mars physical landing failed")
	if landed:
		gm.persistence_enabled = true
		check(gm.save_world() == OK and gm.load_world(data.name),"Landed surface save/resume failed")
		if "--native" in OS.get_cmdline_user_args(): await flush_render()
		gm.persistence_enabled = false
		Engine.max_fps = 0
		await physics_frame
		var surface = target_surface(gm,desired_body)
		check(surface.body.is_touchdown and surface.body.freeze,"Landed surface body did not remain secured")
		check(surface.body.get_world_3d() != gm.world_node.get_world_3d(),"Mars reused Earth's physics world")
		if not earth and failures.is_empty():
			FileAccess.open("res://docs/validation/mars-landed-world.json",FileAccess.WRITE).store_string(FileAccess.get_file_as_string(path))
	if landed and ("--rover" in OS.get_cmdline_user_args() or "--isru" in OS.get_cmdline_user_args()):
		var surface = target_surface(gm,desired_body)
		var initial_mass: float = surface.body.dry_mass
		check(surface.cargo.begin(),"Landed rover deployment rejected")
		for frame in 3600:
			await physics_frame
			if frame == 1500:
				gm.persistence_enabled = true
				check(gm.save_world() == OK and gm.load_world(data.name),"Mid-deployment save/restore failed")
				gm.persistence_enabled = false; Engine.max_fps = 0
				surface = target_surface(gm,desired_body)
			if surface.cargo.stage == surface.cargo.Stage.DEPLOYED: break
		check(surface.cargo.stage == surface.cargo.Stage.DEPLOYED,"Rover did not finish deployment")
		check(absf(surface.body.dry_mass+RoverVehicle.PAYLOAD_MASS-initial_mass) < 0.01,"Payload mass was not conserved")
		# Let suspension settle, then apply the same metered wheel command used by input.
		surface.hide_surface()
		surface.set_physics_process(false) # Isolate direct wheel commands from live keyboard sampling.
		for frame in 300: await physics_frame
		var rover: RoverVehicle = surface.cargo.rover
		var start: Vector3 = rover.global_position
		print("ROVER START / ",start," rampEnd=",surface.cargo.end," basis=",rover.global_basis)
		for ray in rover.contacts:
			print("RAY / ",ray.get_collider().name if ray.is_colliding() else "NONE"," offset=",ray.get_collision_point()-rover.global_position," normal=",ray.get_collision_normal())
		for frame in 600:
			await physics_frame
			rover.throttle_input = 0.6
			if frame % 120 == 0: print("WHEELS / ",frame," throttle=",rover.throttle_input," frozen=",rover.freeze," sleep=",rover.sleeping," v=",rover.linear_velocity," force=",rover.drive_force," support=",rover.support_force," attitude=",rover.global_basis.y)
		rover.throttle_input = 0
		surface.set_physics_process(true)
		await physics_frame
		check(rover.global_position.distance_to(start) > 5,"Rover wheel drive did not move on terrain")
		check(rover.battery < 80000000 and rover.battery > 0,"Rover drive did not consume battery")
		check(rover.global_basis.y.dot(Vector3.UP) > 0.7,"Rover overturned on departure")
		print("ROVER / distance=",rover.global_position.distance_to(start)," battery=",rover.battery," contacts=",rover.contact_count)
		if "--native" in OS.get_cmdline_user_args():
			surface.show_surface(); surface.driving_rover = true
			await process_frame; RenderingServer.force_draw()
			root.get_texture().get_image().save_png("res://docs/validation/mars-rover-native.png")
		gm.persistence_enabled = true
		check(gm.save_world() == OK and gm.load_world(data.name),"Deployed rover save/resume failed")
		gm.persistence_enabled = false
	if landed and "--isru" in OS.get_cmdline_user_args():
		Engine.max_fps = 0
		var surface = target_surface(gm,desired_body)
		for frame in 900: await physics_frame
		surface._deploy_plant()
		if "--native" in OS.get_cmdline_user_args():
			surface.show_surface(); surface.driving_rover = false; surface.camera_distance = 320; surface.yaw = -2.1
			await process_frame; RenderingServer.force_draw()
			root.get_texture().get_image().save_png("res://docs/validation/mars-base-native.png")
			surface.hide_surface()
		check(surface.plant.deployed and absf(surface.body.dry_mass-81000) < 0.01,"ISRU kit deployment/mass accounting failed")
		print("ISRU START / rover v=",surface.cargo.rover.linear_velocity," lock=",gm.campaign.session.external_time_lock)
		check(gm.campaign.session.set_warp(1000000),"Secured Mars surface could not time warp")
		for frame in 5000:
			await physics_frame
			if surface.plant.propellant >= 1190000: break
		gm.campaign.session.warp = 1
		check(surface.plant.propellant >= 1190000,"Warped solar production did not fill surface tank")
		var moved: float = surface.plant.refuel(surface.body)
		await physics_frame
		check(surface.body.propellant_mass >= 1190000 and moved > 1000000,"Produced propellant did not fill landed spacecraft")
		print("ISRU / produced=",surface.plant.produced," water=",surface.plant.water_remaining," transferred=",moved," epoch=",gm.campaign.epoch)
		gm.persistence_enabled = true
		check(gm.save_world() == OK and gm.load_world(data.name),"ISRU world save/resume failed")
		gm.persistence_enabled = false
	if "--isru" in OS.get_cmdline_user_args() and failures.is_empty():
		FileAccess.open("res://docs/validation/surface-isru-world.json",FileAccess.WRITE).store_string(FileAccess.get_file_as_string(path))
	if earth and failures.is_empty():
		var output := "tanker-earth-landing-world" if tanker else "earth-landing-world"
		FileAccess.open("res://docs/validation/"+output+".json",FileAccess.WRITE).store_string(FileAccess.get_file_as_string(path))
	gm.return_to_menu()
	DirAccess.remove_absolute(path)
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	if "--native" in OS.get_cmdline_user_args():
		await flush_render()
	print("PLANET LANDING ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)

func target_surface(gm: Node, planet: String) -> PlanetSurface:
	for surface in gm.campaign.surface_regions.values():
		if surface.world_body == planet and surface.ground_ship_present: return surface
	return null
