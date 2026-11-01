extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message); push_error(message)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/surface-isru-world.json"))
	data.name = "__Mars_Departure_Validation__"
	var path: String = gm.fleet.world_path(data.name)
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(data,"",true,true))
	check(gm.load_world(data.name),"Produced-fuel world could not load")
	if not failures.is_empty(): quit(1); return
	gm.persistence_enabled = false; Engine.max_fps = 0
	var surface = gm.campaign.surface_regions.values()[0]
	var rover_start: Vector3 = surface.cargo.rover.global_position
	var produced: float = surface.plant.produced
	surface.begin_ascent()
	var saved := false
	for frame in 90000:
		await physics_frame
		var ship: OrbitalCraft = gm.campaign.session.craft[surface.ship_id]
		if not surface.ground_ship_present and ship.state.radius()-CelestialBodies.radius("Mars") > 1000 and not saved:
			gm.persistence_enabled = true
			check(gm.save_world() == OK and gm.load_world(data.name),"Powered Mars ascent save/resume failed")
			gm.persistence_enabled = false; Engine.max_fps = 0
			surface = gm.campaign.surface_regions.values()[0]; saved = true
		if ship.navigation.phase == "MARS_ORBIT" and not surface.ground_ship_present: break
		if frame % 12000 == 0: print("DEPARTURE / ",ship.navigation.phase," h=",ship.state.radius()-CelestialBodies.radius("Mars")," fuel=",ship.fuel)
	var ship: OrbitalCraft = gm.campaign.session.craft[surface.ship_id]
	check(ship.navigation.phase == "MARS_ORBIT","Actual refueled Mars lander did not reach orbit")
	check(ship.id not in gm.campaign.session.external_ids,"Orbital ship retained a surface integrator")
	check(surface.cargo.rover.global_position.distance_to(rover_start) < 0.05,"Mars rover moved with departing ship")
	check(surface.plant.produced >= produced,"Surface plant disappeared on ascent")
	check(surface.body.get_world_3d() == gm.world_node.get_world_3d(),"Orbital proxy remained in Mars ground world")
	gm.persistence_enabled = true
	check(gm.save_world() == OK and gm.load_world(data.name),"Orbital ship plus Mars base save/resume failed")
	gm.persistence_enabled = false
	FileAccess.open("res://docs/validation/mars-departure-world.json",FileAccess.WRITE).store_string(FileAccess.get_file_as_string(path))
	print("MARS DEPARTURE / fuel=",ship.fuel," orbit=",OrbitalMechanics.elements(ship.state,CelestialBodies.mu("Mars")))
	gm.return_to_menu(); DirAccess.remove_absolute(path); main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("SURFACE DEPARTURE ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
