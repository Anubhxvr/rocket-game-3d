extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message); push_error(message)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var gm = main.get_node("GameManager")
	gm.enter_space_center("__Earth_Campaign_Validation__",false,true)
	gm.persistence_enabled = false
	Engine.max_fps = 0
	disable_visuals(main)
	check(gm.current_stack.propellant_mass == 4600000,"Orbit-capable stack not configured")
	check(not gm.current_stack.is_physics_processing(),"Stack has two fuel/gravity integrators")
	var initial_position: Vector3 = gm.current_stack.global_position
	for i in 10: await physics_frame
	check(gm.current_stack.global_position.distance_to(initial_position) < 0.01,"Pad proxy moved before countdown")
	gm.start_mission()
	var frames := 0
	var samples: Array = []
	var saved_checkpoints := {}
	while frames < 66000:
		await physics_frame
		frames += 1
		var second := int(gm.campaign.epoch)
		for checkpoint in [80,180,450]:
			if second >= checkpoint and not saved_checkpoints.has(checkpoint):
				saved_checkpoints[checkpoint] = true
				var state_before: PackedFloat64Array = gm.campaign.ascent.state.packed()
				gm.persistence_enabled = true
				check(gm.save_world() == OK,"Campaign save failed")
				check(gm.load_world(gm.world_name),"Campaign restore failed")
				gm.persistence_enabled = false
				Engine.max_fps = 0
				disable_visuals(main)
				var after: PackedFloat64Array = gm.campaign.ascent.state.packed()
				var error := 0.0
				for axis in 7: error = maxf(error,absf(after[axis]-state_before[axis]))
				check(error < 0.000001,"Resume changed inertial state by %.9f" % error)
		if frames % 1200 == 0:
			disable_visuals(main)
			samples.append({"t":gm.campaign.epoch,"phase":gm.campaign.ascent.phase,"h":gm.campaign.ascent.state.radius()-6371000,"fuel":gm.campaign.ascent.ship_fuel,"booster_local":gm.campaign.booster.handed_to_local if gm.campaign.booster else false,"booster_result":gm.current_booster.recovery_result if is_instance_valid(gm.current_booster) else ""})
			FileAccess.open("res://docs/validation/earth-campaign-progress.json",FileAccess.WRITE).store_string(JSON.stringify(samples[-1]))
		if gm.campaign.orbital_ready and is_instance_valid(gm.current_booster) and gm.current_booster.recovery_result != "": break
		if gm.campaign.ascent.phase in ["IMPACT","FUEL EXHAUSTED"]: break
	var model = gm.campaign
	check(model.orbital_ready,"Playable launch did not reach LEO: "+model.ascent.phase)
	check(is_instance_valid(gm.current_booster) and gm.current_booster.is_touchdown,"Global booster entry/local landing failed")
	if model.orbital_ready:
		var ship: OrbitalCraft = model.session.craft[model.ascent_ship_id]
		var elements := OrbitalMechanics.elements(ship.state,OrbitalMechanics.EARTH_MU)
		check(elements.periapsis > 6371000+190000,"Orbit does not clear the atmosphere")
		check(ship.fuel >= 100000,"Ascent consumed protected landing reserve")
		check(gm.orbital_operations and gm.orbital_operations.active and not paused,"Campaign view paused offscreen simulation")
		check(gm.orbital_operations.model == model.session,"Campaign view seeded a different spacecraft")
	if (OS.get_cmdline_user_args().has("--repeat") or OS.get_cmdline_user_args().has("--dock")) and model.orbital_ready:
		var old_ship_id: int = model.ascent_ship_id
		var old_fuel: float = model.session.craft[old_ship_id].fuel
		var old_booster_id: int = gm.fleet.id_of(gm.current_booster)
		gm.restart_mission(true)
		check(gm.delete_fleet_vehicle(old_booster_id),"Old booster could not clear the landing deck")
		gm.persistence_enabled = true
		check(gm.save_world() == OK and gm.load_world(gm.world_name),"Retained launch save/restore failed")
		gm.persistence_enabled = false
		Engine.max_fps = 0
		disable_visuals(main)
		check(not gm.fleet.vehicles[old_ship_id].is_physics_processing(),"Retained orbital craft gained a second integrator")
		for i in 66000:
			await physics_frame
			if i % 1200 == 0: disable_visuals(main)
			if gm.campaign.orbital_ready and is_instance_valid(gm.current_booster) and gm.current_booster.recovery_result != "": break
		check(gm.campaign.orbital_ready and gm.campaign.session.craft.size() == 2,"Retained launch did not produce a second real orbital craft")
		check(gm.current_booster.is_touchdown,"Second expedition booster did not recover")
		check(absf(gm.campaign.session.craft[old_ship_id].fuel-old_fuel) < 0.001,"Offscreen orbital craft consumed phantom propellant")
		gm.persistence_enabled = true
		check(gm.save_world() == OK,"Orbital fleet fixture save failed")
		var fixture := FileAccess.get_file_as_string(gm.fleet.world_path(gm.world_name))
		FileAccess.open("res://docs/validation/earth-orbit-fleet.json",FileAccess.WRITE).store_string(fixture)
		gm.persistence_enabled = false
		Engine.max_fps = 0
		disable_visuals(main)
	if OS.get_cmdline_user_args().has("--dock") and gm.campaign.session.craft.size() == 2:
		var session: OrbitalSession = gm.campaign.session
		session.selected_id = gm.campaign.ascent_ship_id
		for id in session.craft:
			if id != session.selected_id: session.target_id = id
		gm.campaign.open_orbit_view(session.selected_id,false)
		gm.orbital_operations._toggle_autopilot()
		var active: OrbitalCraft = session.active()
		var phases: Array = []
		for i in 600000:
			if RendezvousGuidance.can_warp(active,session.epoch): session.set_warp(1000)
			await physics_frame
			var phase: String = active.maneuver.get("phase","PROXIMITY")
			if phases.is_empty() or phases[-1].phase != phase: phases.append({"phase":phase,"epoch":session.epoch,"fuel":active.fuel})
			if not session.link.is_empty() or not active.autopilot: break
		check(not session.link.is_empty(),"Real retained spacecraft did not dock: "+session.message)
		FileAccess.open("res://docs/validation/earth-campaign-docking.json",FileAccess.WRITE).store_string(JSON.stringify({"phases":phases,"message":session.message,"relative":session.relative_metrics()},"  "))
		if not session.link.is_empty():
			session.set_warp(1)
			var total: float = session.active().fuel+session.target().fuel
			var target_before: float = session.target().fuel
			gm.orbital_operations._set_transfer(-1)
			for i in 300: await physics_frame
			check(absf(session.target().fuel-target_before-5000) < 20,"Docked fuel transfer was not applied")
			check(absf(session.active().fuel+session.target().fuel-total) < 0.001,"Docked fuel transfer changed total mass")
			gm.persistence_enabled = true
			check(gm.save_world() == OK and gm.load_world(gm.world_name),"Docked campaign save/load failed")
			gm.persistence_enabled = false
			Engine.max_fps = 0
			disable_visuals(main)
			check(not gm.campaign.session.link.is_empty() and gm.campaign.session.transfer_rate == -1000,"Docked save lost joint or transfer state")
	FileAccess.open("res://docs/validation/earth-campaign.json",FileAccess.WRITE).store_string(JSON.stringify({"failures":failures,"samples":samples},"  "))
	DirAccess.remove_absolute(gm.fleet.world_path(gm.world_name))
	gm.return_to_menu()
	await process_frame
	check(gm.campaign == null and gm.world_node.transform.is_equal_approx(Transform3D.IDENTITY),"Campaign reset left a shifted world")
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("EARTH CAMPAIGN ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)

func disable_visuals(node: Node) -> void:
	# This headless integration test retains every physics callback; native tests cover presentation.
	node.set_process(false)
	for child in node.get_children(): disable_visuals(child)
