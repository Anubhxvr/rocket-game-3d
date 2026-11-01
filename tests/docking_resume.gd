extends SceneTree
func _initialize() -> void: run.call_deferred()
func run() -> void:
	# A save-contract fixture; the launch/docking integration is validated separately.
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/earth-orbit-fleet.json"))
	var model := OrbitalSession.new(); model.seed_earth_orbit()
	model.craft[1].autopilot = true
	for frame in 100000:
		model.tick(1.0/60)
		if not model.link.is_empty(): break
	if model.link.is_empty(): print("DOCKING RESUME FAIL / setup"); quit(1); return
	var ids := [3,6]
	for i in 2:
		var ship: OrbitalCraft = model.craft[i+1]
		for record in world.campaign.session.craft:
			if record.id != ids[i]: continue
			record.state = Array(ship.state.packed()); record.orientation = [ship.orientation.x,ship.orientation.y,ship.orientation.z,ship.orientation.w]
			record.angular_velocity = [0,0,0]; record.fuel = ship.fuel; record.capacity = ship.max_fuel
			record.autopilot = false; record.throttle = 0; record.target_throttle = 0
			record.hatch = ship.hatch; record.hatch_target = true; record.docked_to = ids[1-i]; record.target_id = ids[1-i]
	world.name = "__Docking_Resume_Validation__"; world.active.view = 3
	world.campaign.epoch = model.epoch; world.campaign.session.epoch = model.epoch
	world.campaign.session.selected_id = 3; world.campaign.session.target_id = 6
	world.campaign.session.link = {"a":3,"b":6,"center":Array(model.link.center.packed()),"offset":[model.link.offset.x,model.link.offset.y,model.link.offset.z]}
	var main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var path: String = gm.fleet.world_path(world.name)
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(world,"",true,true))
	var ok: bool = gm.load_world(world.name)
	if not ok: print("DOCKING RESUME FAIL / load"); quit(1); return
	ok = gm.campaign.session.undock() and gm.save_world() == OK and gm.load_world(world.name)
	gm.persistence_enabled = false; Engine.max_fps = 0
	for frame in 360: await physics_frame
	ok = ok and gm.campaign.session.link.is_empty() and gm.campaign.session.craft[3].docked_to == 0 and gm.campaign.session.craft[6].docked_to == 0
	gm.return_to_menu(); DirAccess.remove_absolute(path); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	print("DOCKING RESUME ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
