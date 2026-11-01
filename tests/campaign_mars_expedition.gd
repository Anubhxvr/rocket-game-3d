extends SceneTree
## Continuous acceptance from the earned Earth tanker fleet, with resumable real-world snapshots.
## No state replacement, free fuel or inventory assignment after loading the source world.
const CHECKPOINT := "res://docs/validation/mars-expedition-checkpoint.json"
var checkpoint_path := CHECKPOINT
var surface_branch := false
var main: Node
var gm: Node
var ship_id := 0
var stage := "DEPART"
var failures: Array[String] = []
func _initialize() -> void: run.call_deferred()
func quiet(node: Node) -> void:
	node.set_process(false)
	for child in node.get_children(): quiet(child)
func ship() -> OrbitalCraft: return gm.campaign.session.craft[ship_id]
func surface() -> PlanetSurface:
	for candidate: PlanetSurface in gm.campaign.surface_regions.values():
		if candidate.ship_id == ship_id and candidate.world_body == "Mars": return candidate
	return null
func check(ok: bool, message: String) -> bool:
	if not ok: failures.append(message); push_error(message)
	return ok
func checkpoint(next_stage: String) -> bool:
	stage = next_stage
	gm.campaign.session.selected_id = ship_id
	gm.persistence_enabled = true
	var error: Error = gm.save_world()
	gm.persistence_enabled = false
	if not check(error == OK,"Journey checkpoint save failed"): return false
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(gm.fleet.world_path(gm.world_name)))
	var temporary := checkpoint_path+".tmp"
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if not check(file != null,"Journey checkpoint could not open"): return false
	file.store_string(JSON.stringify({"stage":stage,"ship_id":ship_id,"world":world},"",true,true))
	file.flush()
	var written := file.get_error()
	file.close()
	if not check(written == OK,"Journey checkpoint write failed"): return false
	return check(DirAccess.rename_absolute(temporary,checkpoint_path) == OK,"Journey checkpoint replacement failed")
func wait_for(condition: Callable, frames: int, warp_coast := false) -> bool:
	for frame in frames:
		await physics_frame
		if condition.call(): return true
		if frame % 1200 == 0: quiet(main)
		if warp_coast and InterplanetaryGuidance.can_warp(ship(),gm.campaign.epoch): gm.campaign.session.set_warp(1000000)
		if frame % 12000 == 0:
			print("JOURNEY / ",stage," phase=",ship().navigation.get("phase")," fuel=",ship().fuel," epoch=",gm.campaign.epoch)
			if not checkpoint(stage): return false
		if ship().status in ["COLLISION","OUTSIDE ENVELOPE"]: return false
	return false
func run() -> void:
	var world: Dictionary
	surface_branch = "--surface-branch" in OS.get_cmdline_user_args()
	if surface_branch: checkpoint_path = "res://docs/validation/mars-surface-branch-checkpoint.json"
	if "--resume" in OS.get_cmdline_user_args() and FileAccess.file_exists(checkpoint_path):
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(checkpoint_path))
		stage = saved.stage; ship_id = saved.ship_id; world = saved.world
	elif surface_branch:
		# Explicit numerical-arrival/Jolt fixture, separate from the earned-fuel acceptance checkpoint.
		world = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/mars-landed-world.json"))
		stage = "CARGO"; ship_id = world.campaign.session.selected_id
	else:
		if not FileAccess.file_exists("res://docs/validation/refueled-earth-fleet.json"):
			print("JOURNEY PREREQUISITE / complete actual tanker logistics first"); quit(2); return
		world = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/refueled-earth-fleet.json"))
		if world.is_empty(): print("JOURNEY PREREQUISITE / complete actual tanker logistics first"); quit(2); return
		ship_id = world.campaign.session.selected_id
		var ready := false
		for record in world.campaign.session.craft:
			if record.id == ship_id: ready = record.center == "Earth" and record.fuel >= record.capacity-20
			elif record.status != "LANDED": ready = false; break
		if not ready:
			print("JOURNEY PREREQUISITE / explorer must be fully refueled and every tanker landed; source unchanged")
			quit(2); return
	world.name = "__Continuous_Mars_Expedition__"
	if surface_branch: world.name = "__Mars_Surface_Branch__"
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var path: String = gm.fleet.world_path(world.name)
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(world,"",true,true))
	file.close() # Release buffered bytes before the immediate loader reads this world.
	if not check(gm.load_world(world.name),"Earned fleet could not restore"): quit(1); return
	gm.persistence_enabled = false; Engine.max_fps = 0; quiet(main)
	gm.select_fleet_vehicle(ship_id,true)
	if stage == "DEPART":
		var model: OrbitalSession = gm.campaign.session
		var plan := model.navigator.find_window("Earth","Mars",model.epoch,ship().state.radius(),ship().dry_mass,100000,ship().isp)
		if check(InterplanetaryGuidance.start(model,ship(),plan) == "","Earned-fuel Mars departure refused"): checkpoint("TRANSFER")
	if stage == "TRANSFER" and failures.is_empty():
		if check(await wait_for(func(): return ship().navigation.get("phase") == "MARS_ORBIT",2000000,true),"Continuous Mars transfer failed"):
			checkpoint("DEORBIT")
	if stage == "DEORBIT" and failures.is_empty():
		if check(SurfaceDescent.start(ship(),gm.campaign.session) == "","Mars deorbit refused"): checkpoint("LAND")
	if stage == "LAND" and failures.is_empty():
		if check(await wait_for(func(): return surface() != null and surface().body.is_touchdown,600000,true),"Continuous Mars physical landing failed"):
			checkpoint("CARGO")
	if stage == "CARGO" and failures.is_empty():
		var ground := surface()
		if ground.cargo.stage == ground.cargo.Stage.STOWED: check(ground.cargo.begin(),"Earned rover deployment refused")
		if check(await wait_for(func(): return surface().cargo.ground_rover(),12000),"Continuous rover rollout failed"):
			ground.cargo.rover.panels_deployed = true
			ground._deploy_plant()
			if check(ground.plant.deployed,"Earned surface plant deployment refused"): checkpoint("PRODUCE")
	if stage == "PRODUCE" and failures.is_empty():
		var ground := surface()
		if not check(await wait_for(func(): return ground.cargo.rover.parked,3600),"Rover did not secure before production warp"):
			await finish(); return
		# The campaign evaluates surface locks before the rover latches later in that physics frame.
		await physics_frame; await physics_frame
		if not check(gm.campaign.session.set_warp(1000000),"Secure surface production warp refused: "+gm.campaign.session.message):
			await finish(); return
		if check(await wait_for(func(): return ground.plant.propellant >= ground.body.max_propellant-ground.body.propellant_mass,20000),"Solar production failed to cover ship refuel"):
			gm.campaign.session.set_warp(1)
			ground.plant.refuel(ground.body)
			await physics_frame
			checkpoint("ASCEND")
	if stage == "ASCEND" and failures.is_empty():
		if surface().ground_ship_present and not surface().launch_pending: surface().begin_ascent()
		if check(await wait_for(func(): return ship().navigation.get("phase") == "MARS_ORBIT" and not surface().ground_ship_present,90000),"Earned-propellant Mars ascent failed"):
			checkpoint("MARS_TANKERS_REQUIRED")
	# This milestone deliberately stops before an unfueled Earth return.
	# Further actual Mars tanker deliveries must fill this same craft, then start the return leg.
	await finish()
func finish() -> void:
	print("MARS SURFACE BRANCH " if surface_branch else "CONTINUOUS EARTH–MARS ","PASS / awaiting delivered Mars orbital tankers" if stage == "MARS_TANKERS_REQUIRED" and failures.is_empty() else "FAIL", " ",failures)
	gm.campaign.session.set_warp(1); gm.persistence_enabled = false; gm.return_to_menu(); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if stage == "MARS_TANKERS_REQUIRED" and failures.is_empty() else 1)
