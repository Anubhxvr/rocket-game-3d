extends SceneTree
## Actual reusable-booster launches and finite phasing/docking; no orbital fuel/state seeding.
var failures: Array[String] = []
var trace: Array = []
const RETURN_RESERVE := 75000.0 # Validated 100 t dry Earth deorbit + physical touchdown.
func check(ok: bool, message: String) -> bool:
	if not ok: failures.append(message); push_error(message)
	return ok
func _initialize() -> void: run.call_deferred()
func quiet(node: Node) -> void:
	node.set_process(false)
	for child in node.get_children(): quiet(child)
func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	await process_frame
	var gm = main.get_node("GameManager")
	var explorer_id := 0
	var start_flight := 0
	var launch_limit := 22
	if "--resume" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://docs/validation/tanker-logistics-checkpoint.json"):
		var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/tanker-logistics-checkpoint.json"))
		FileAccess.open(gm.fleet.world_path(world.name),FileAccess.WRITE).store_string(JSON.stringify(world,"",true,true))
		if not check(gm.load_world(world.name),"Logistics checkpoint restore failed"): quit(1); return
		explorer_id = int(world.campaign.session.selected_id)
		if world.has("logistics_receipts"): trace = world.logistics_receipts
		else: trace = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/tanker-logistics-progress.json"))
		start_flight = trace.size()+1
		if gm.campaign.session.target_id == explorer_id: gm.campaign.session.target_id = 0
	else:
		gm.enter_space_center("__Tanker_Logistics_Validation__",false,true)
	gm.persistence_enabled = false; Engine.max_fps = 0; quiet(main)
	if explorer_id:
		gm.campaign.session.target_id = 0
		gm.select_fleet_vehicle(explorer_id,true)
		for ship: OrbitalCraft in gm.campaign.session.craft.values():
			if ship.id != explorer_id and ship.status == "FLYING" and ship.navigation.is_empty() and ship.fuel >= RETURN_RESERVE-1000:
				var error := await return_tanker(gm,ship,gm.campaign.session.craft[explorer_id])
				check(error == "","Resumed tanker return failed: "+error)
		checkpoint(gm,explorer_id)
		var explorer: OrbitalCraft = gm.campaign.session.craft[explorer_id]
		if explorer.fuel >= explorer.max_fuel-20: launch_limit = start_flight
	for flight in range(start_flight,launch_limit):
		if flight == 0: gm.start_mission()
		else:
			var old_booster: int = gm.fleet.id_of(gm.current_booster)
			gm.restart_mission(true)
			if not check(gm.delete_fleet_vehicle(old_booster),"Old booster could not clear the recovery deck"): break
		gm.persistence_enabled = false; Engine.max_fps = 0; quiet(main)
		for frame in 66000:
			await physics_frame
			if frame % 1200 == 0: quiet(main)
			if gm.campaign.orbital_ready and gm.current_booster.recovery_result != "": break
		if not check(gm.campaign.orbital_ready and gm.current_booster.is_touchdown,"Tanker launch/recovery failed"): break
		var model: OrbitalSession = gm.campaign.session
		var tanker_id: int = gm.campaign.ascent_ship_id
		if flight == 0:
			explorer_id = tanker_id
			checkpoint(gm,explorer_id)
			continue
		var tanker: OrbitalCraft = model.craft[tanker_id]
		var explorer: OrbitalCraft = model.craft[explorer_id]
		model.selected_id = tanker_id; model.target_id = explorer_id
		tanker.target_id = explorer_id; tanker.autopilot = true
		for frame in 600000:
			await physics_frame
			if frame % 1200 == 0: quiet(main)
			if frame % 12000 == 0: print("RENDEZVOUS / flight=",flight+1," phase=",tanker.maneuver.get("phase","proximity")," range=",tanker.state.relative_position(explorer.state).length())
			if RendezvousGuidance.can_warp(tanker,model.epoch): model.set_warp(1000)
			if not model.link.is_empty() or not tanker.autopilot: break
		if not check(not model.link.is_empty() and tanker.docked_to == explorer_id,"Actual tanker could not rendezvous: "+model.message): break
		model.set_warp(1)
		var transferable := minf(tanker.fuel-RETURN_RESERVE,explorer.max_fuel-explorer.fuel)
		if not check(transferable > 0,"Tanker consumed its transfer budget"): break
		var total := tanker.fuel+explorer.fuel
		model.transfer_rate = -1000
		var goal := explorer.fuel+transferable
		while explorer.fuel < goal-20:
			await physics_frame
		model.transfer_rate = 0
		if not check(absf(total-tanker.fuel-explorer.fuel) < 0.01,"Tanker transfer created mass"): break
		model.undock()
		var return_error := await return_tanker(gm,tanker,explorer)
		if not check(return_error == "","Tanker return could not arm: "+return_error): break
		trace.append({"flight":flight+1,"explorer_fuel":explorer.fuel,"tanker_fuel":tanker.fuel,"epoch":model.epoch})
		FileAccess.open("res://docs/validation/tanker-logistics-progress.json",FileAccess.WRITE).store_string(JSON.stringify(trace,"  ",true,true))
		checkpoint(gm,explorer_id)
		print("TANKER / flight=",flight+1," explorer=",explorer.fuel," reserve=",tanker.fuel)
		if explorer.fuel >= explorer.max_fuel-20: break
	if explorer_id and failures.is_empty():
		# Finish independent automatic tanker returns before declaring the fleet refueled and safe.
		for frame in 600000:
			await physics_frame
			if frame % 1200 == 0: quiet(main)
			var model: OrbitalSession = gm.campaign.session
			model.set_warp(1000000)
			var returning := false
			var states: Array = []
			for ship: OrbitalCraft in model.craft.values():
				if ship.id == explorer_id or ship.status == "LANDED": continue
				returning = true
				states.append({"id":ship.id,"status":ship.status,"phase":ship.navigation.get("phase"),"fuel":ship.fuel})
				check(ship.status not in ["COLLISION","OUTSIDE ENVELOPE"],"Tanker return failed: "+str(ship.id)+" / "+ship.status+" / "+model.message)
			if frame % 12000 == 0 or not failures.is_empty():
				print("TANKER RETURNS / ",states)
				checkpoint(gm,explorer_id)
			if not returning or not failures.is_empty(): break
	if explorer_id:
		var explorer: OrbitalCraft = gm.campaign.session.craft[explorer_id]
		check(explorer.fuel >= explorer.max_fuel-20,"Repeated real launches did not refuel the explorer")
		for ship: OrbitalCraft in gm.campaign.session.craft.values():
			if ship.id != explorer_id:
				check(ship.status == "LANDED","Returned tanker did not complete landing: "+str(ship.id)+" / "+ship.status)
		gm.campaign.session.selected_id = explorer_id
		if failures.is_empty():
			gm.persistence_enabled = true
			if check(gm.save_world() == OK,"Refueled fleet save failed"):
				write_checkpoint("res://docs/validation/refueled-earth-fleet.json",FileAccess.get_file_as_string(gm.fleet.world_path(gm.world_name)))
	gm.persistence_enabled = false
	var path: String = gm.fleet.world_path(gm.world_name)
	gm.return_to_menu(); DirAccess.remove_absolute(path); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	print("TANKER LOGISTICS ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)

func write_checkpoint(path: String, text: String) -> bool:
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not check(file != null,"Could not open logistics checkpoint: "+path): return false
	file.store_string(text); file.flush()
	var error := file.get_error()
	file.close()
	if not check(error == OK,"Could not write logistics checkpoint: "+path): return false
	return check(DirAccess.rename_absolute(path+".tmp",path) == OK,"Could not replace logistics checkpoint: "+path)

func checkpoint(gm: Node, explorer: int) -> void:
	gm.campaign.session.target_id = gm.campaign.ascent_ship_id if gm.campaign.ascent_ship_id != explorer else 0
	gm.select_fleet_vehicle(explorer,true)
	gm.persistence_enabled = true
	var saved: Error = gm.save_world()
	gm.persistence_enabled = false
	if not check(saved == OK,"Intermediate logistics checkpoint failed"): return
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(gm.fleet.world_path(gm.world_name)))
	# Pair inventory and receipts in one atomic snapshot; the sidecar remains a readable report.
	world["logistics_receipts"] = trace
	if write_checkpoint("res://docs/validation/tanker-logistics-checkpoint.json",JSON.stringify(world,"",true,true)):
		write_checkpoint("res://docs/validation/tanker-logistics-progress.json",JSON.stringify(trace,"  ",true,true))

func return_tanker(gm: Node, tanker: OrbitalCraft, explorer: OrbitalCraft) -> String:
	var model: OrbitalSession = gm.campaign.session
	if tanker.docked_to != 0: model.undock()
	gm.select_fleet_vehicle(tanker.id,true); model.target_id = explorer.id
	tanker.autopilot = false
	gm.orbital_operations.set_physics_process(false)
	for frame in 18000:
		await physics_frame
		var away := tanker.state.relative_position(explorer.state).normalized()
		var tangent := Vector3(tanker.state.vx,tanker.state.vy,tanker.state.vz).normalized()
		tanker.translation_input = Basis(tanker.orientation).inverse()*(away*0.7+tangent*0.3).normalized()*0.5
		if tanker.state.relative_position(explorer.state).length() > 350: break
	tanker.translation_input = Vector3.ZERO
	gm.orbital_operations.set_physics_process(true)
	return SurfaceDescent.start(tanker,model)
