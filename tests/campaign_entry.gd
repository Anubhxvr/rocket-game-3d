extends SceneTree
## Numerical Earth arrival fixture, then actual shared campaign deorbit/thermal/Jolt landing.
var failures: Array[String] = []
func _initialize() -> void: run.call_deferred()
func quiet(node: Node) -> void:
	node.set_process(false)
	for child in node.get_children(): quiet(child)
func run() -> void:
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/mars-departure-world.json"))
	var flight: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/earth-return-flight.json"))
	world.name = "__Campaign_Entry_Validation__"; world.campaign.epoch = flight.epoch; world.campaign.session.epoch = flight.epoch
	for record in world.campaign.session.craft:
		var state: OrbitalState = preload("res://scripts/campaign_save.gd").state_from(record.state)
		OrbitalMechanics.coast(state,flight.epoch-state.epoch,CelestialBodies.mu(record.get("center","Earth")))
		record.state = Array(state.packed())
		if record.id == world.campaign.session.selected_id:
			record.state = flight.state; record.center = "Earth"; record.navigation = flight.navigation; record.fuel = flight.fuel; record.autopilot = true
	var main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var path: String = gm.fleet.world_path(world.name)
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(world,"",true,true))
	if not gm.load_world(world.name): print("CAMPAIGN ENTRY FAIL / load"); quit(1); return
	gm.persistence_enabled = false; Engine.max_fps = 0; quiet(main)
	var ship: OrbitalCraft = gm.campaign.session.active()
	var error := SurfaceDescent.start(ship,gm.campaign.session)
	if error != "": print("CAMPAIGN ENTRY FAIL / ",error); quit(1); return
	var landed := false
	for frame in 240000:
		await physics_frame
		if frame % 1200 == 0: quiet(main)
		if InterplanetaryGuidance.can_warp(ship,gm.campaign.epoch): gm.campaign.session.set_warp(1000000)
		var body: FlightController = gm.fleet.vehicles[ship.id]
		if frame % 12000 == 0: print("ENTRY / ",ship.navigation.phase," h=",body.altitude_asl," T=",body.surface_temperature," char=",body.char_fraction)
		if body.recovery_result != "":
			landed = body.is_touchdown
			break
	var body: FlightController = gm.fleet.vehicles[ship.id]
	if not landed: failures.append("Integrated Earth entry did not land")
	if body.peak_skin_temperature < 1000 or body.char_fraction < 0.1: failures.append("Entry did not produce persistent thermal/scorch state")
	gm.persistence_enabled = true
	if gm.save_world() != OK: failures.append("Hot landing save failed")
	FileAccess.open("res://docs/validation/earth-reentry-world.json",FileAccess.WRITE).store_string(FileAccess.get_file_as_string(path))
	print("ENTRY / peak=",body.peak_skin_temperature," char=",body.char_fraction," fuel=",body.propellant_mass," result=",body.recovery_result)
	gm.persistence_enabled = false; gm.return_to_menu(); DirAccess.remove_absolute(path); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	print("CAMPAIGN ENTRY ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
