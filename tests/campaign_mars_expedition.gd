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
var evidence: Dictionary = {}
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
	file.store_string(JSON.stringify({"stage":stage,"ship_id":ship_id,"world":world,"evidence":evidence},"",true,true))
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
		if ship().status in ["COLLISION","OUTSIDE ENVELOPE"]:
			check(false,"Expedition stopped: "+gm.campaign.session.message)
			return false
		if stage in ["TRANSFER","RETURN_TRANSFER"] and not ship().autopilot:
			check(false,"Navigation interrupted: "+gm.campaign.session.message)
			return false
	return false
func run() -> void:
	var world: Dictionary
	surface_branch = "--surface-branch" in OS.get_cmdline_user_args()
	if surface_branch: checkpoint_path = "res://docs/validation/mars-surface-branch-checkpoint.json"
	if "--resume" in OS.get_cmdline_user_args() and FileAccess.file_exists(checkpoint_path):
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(checkpoint_path))
		stage = saved.stage; ship_id = saved.ship_id; world = saved.world
		evidence = saved.get("evidence",{})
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
		var plan := InterplanetaryGuidance.plan_transfer(model,ship(),"Mars")
		var error := InterplanetaryGuidance.start(model,ship(),plan)
		if check(error == "","Earned-fuel Mars departure refused: "+error): checkpoint("TRANSFER")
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
			if check(ground.plant.deployed,"Earned surface plant deployment refused"): checkpoint("EXPLORE")
	if stage == "EXPLORE" and failures.is_empty():
		if await explore(): checkpoint("PRODUCE")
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
			var total_before: float = ground.plant.propellant+ground.body.propellant_mass
			var water_before: float = ground.plant.water_remaining
			var moved: float = ground.plant.refuel(ground.body)
			check(moved > 0,"Production did not transfer real stored propellant")
			check(absf(total_before-ground.plant.propellant-ground.body.propellant_mass) < 0.01,"Surface transfer did not conserve propellant")
			check(ground.plant.produced > 0 and ground.plant.water_used > 0 and water_before < 3000000,"Surface production did not consume finite ice")
			evidence["surface_produced"] = ground.plant.produced
			evidence["surface_transferred"] = ground.plant.transferred
			evidence["water_used"] = ground.plant.water_used
			await physics_frame
			checkpoint("ASCEND")
	if stage == "ASCEND" and failures.is_empty():
		if surface().ground_ship_present and not surface().launch_pending: surface().begin_ascent()
		if not evidence.get("powered_ascent_reload",false):
			if not check(await wait_for(func(): return not surface().ground_ship_present and ship().state.radius()-CelestialBodies.radius("Mars") > 1000,90000),"Earned-propellant Mars liftoff failed"):
				await finish(); return
			var fuel_before := ship().fuel
			var water_before := surface().plant.water_remaining
			gm.persistence_enabled = true
			check(gm.save_world() == OK and gm.load_world(gm.world_name),"Continuous powered Mars ascent save/resume failed")
			gm.persistence_enabled = false; Engine.max_fps = 0; quiet(main)
			gm.select_fleet_vehicle(ship_id,true)
			check(absf(ship().fuel-fuel_before) < 0.01 and absf(surface().plant.water_remaining-water_before) < 0.01,"Powered ascent reload changed resources")
			evidence["powered_ascent_reload"] = failures.is_empty()
			if failures.is_empty(): checkpoint("ASCEND")
		if failures.is_empty() and check(await wait_for(func(): return ship().navigation.get("phase") == "MARS_ORBIT" and not surface().ground_ship_present,90000),"Earned-propellant Mars ascent failed"):
			checkpoint("MARS_TANKERS_REQUIRED")
	if stage == "MARS_TANKERS_REQUIRED" and failures.is_empty():
		await verify_reload()
	var supply_return := "--supply-return" in OS.get_cmdline_user_args()
	if stage == "MARS_TANKERS_REQUIRED" and supply_return and failures.is_empty():
		if surface_branch:
			check(false,"Actual supplier acceptance requires the earned expedition; fixture branch cannot count as campaign proof")
		else:
			var supply := preload("res://tests/mars_supply_chain.gd").new()
			await supply.run(self)
	if stage == "MARS_TANKERS_REQUIRED" and ("--return" in OS.get_cmdline_user_args() or supply_return) and failures.is_empty():
		var model: OrbitalSession = gm.campaign.session
		var plan := InterplanetaryGuidance.plan_transfer(model,ship(),"Earth")
		var error := InterplanetaryGuidance.start(model,ship(),plan)
		if check(error == "","Earth return refused: "+error+" Delivered Mars orbital propellant is required; no inventory was changed."):
			checkpoint("RETURN_TRANSFER")
	if stage == "RETURN_TRANSFER" and failures.is_empty():
		if check(await wait_for(func(): return ship().navigation.get("phase") == "EARTH_ORBIT",2000000,true),"Continuous Earth return failed"):
			checkpoint("RETURN_DEORBIT")
	if stage == "RETURN_DEORBIT" and failures.is_empty():
		if check(SurfaceDescent.start(ship(),gm.campaign.session) == "","Final Earth deorbit refused"):
			checkpoint("RETURN_LAND")
	if stage == "RETURN_LAND" and failures.is_empty():
		if check(await wait_for(func(): return earth_surface() != null and earth_surface().body.is_touchdown,600000,true),"Final Earth physical landing failed"):
			checkpoint("RETURN_RELOAD")
	if stage == "RETURN_RELOAD" and failures.is_empty():
		await verify_return_reload()
	await finish()

func earth_surface() -> PlanetSurface:
	for candidate: PlanetSurface in gm.campaign.surface_regions.values():
		if candidate.ship_id == ship_id and candidate.world_body == "Earth": return candidate
	return null

func verify_return_reload() -> void:
	var fuel := ship().fuel
	var wear: float = earth_surface().body.char_fraction
	var ice: float = surface().plant.water_remaining
	var outpost_position: Vector3 = surface().cargo.rover.global_position
	gm.persistence_enabled = true
	check(gm.save_world() == OK and gm.load_world(gm.world_name),"Completed round trip did not save/reload")
	gm.persistence_enabled = false; Engine.max_fps = 0; quiet(main)
	if not failures.is_empty(): return
	check(ship().center == "Earth" and ship().status == "LANDED" and earth_surface() != null and earth_surface().body.is_touchdown,"Reload did not preserve physical Earth touchdown")
	check(absf(ship().fuel-fuel) < 0.01,"Completed-world reload changed propellant")
	check(absf(earth_surface().body.char_fraction-wear) < 0.00001,"Completed-world reload lost thermal wear")
	check(not surface().ground_ship_present and surface().cargo.ground_rover(),"Earth return lost independent Mars outpost")
	check(absf(surface().plant.water_remaining-ice) < 0.01 and surface().cargo.rover.global_position.distance_to(outpost_position) < 0.05,"Earth return reload changed Mars resources or rover location")
	if failures.is_empty(): checkpoint("ROUND_TRIP_COMPLETE")
func explore() -> bool:
	var ground := surface()
	var rover: RoverVehicle = ground.cargo.rover
	gm.campaign.session.set_warp(1)
	# Feed the same wheel commands as manual input while suspending keyboard sampling.
	ground.set_physics_process(false)
	for frame in 300: await physics_frame
	var start := rover.global_position
	var charge := rover.battery
	var panels := rover.panels_deployed
	rover.panels_deployed = false # Measure traction energy without simultaneous solar charging.
	for frame in 600:
		await physics_frame
		rover.throttle_input = 0.6
	rover.throttle_input = 0
	rover.panels_deployed = panels
	ground.set_physics_process(true)
	var distance := rover.global_position.distance_to(start)
	check(distance > 5,"Expedition rover did not travel five metres on its wheels")
	check(rover.battery > 0 and rover.battery < charge,"Expedition wheel drive did not consume stored energy")
	check(rover.global_basis.y.dot(Vector3.UP) > 0.7,"Expedition rover overturned")
	evidence["rover_distance_m"] = distance
	print("JOURNEY ROVER / distance=",distance," battery=",rover.battery)
	return failures.is_empty()

func verify_reload() -> void:
	var before := ship()
	var fuel := before.fuel
	var dry := before.dry_mass
	var ground := surface()
	var rover_position := ground.cargo.rover.global_position
	var water := ground.plant.water_remaining
	var stored := ground.plant.propellant
	var produced := ground.plant.produced
	gm.campaign.session.set_warp(1)
	gm.persistence_enabled = true
	check(gm.save_world() == OK,"Expedition milestone save failed")
	check(gm.load_world(gm.world_name),"Expedition milestone reload failed")
	gm.persistence_enabled = false; Engine.max_fps = 0; quiet(main)
	if not failures.is_empty(): return
	gm.select_fleet_vehicle(ship_id,true)
	var restored := ship()
	var outpost := surface()
	check(restored.id == ship_id and restored.center == "Mars" and restored.navigation.get("phase") == "MARS_ORBIT","Milestone reload lost the original explorer or its orbit")
	check(absf(restored.fuel-fuel) < 0.01 and absf(restored.dry_mass-dry) < 0.01,"Milestone reload changed spacecraft inventory")
	if not check(outpost != null,"Milestone reload lost the Mars surface region"): return
	check(not outpost.ground_ship_present and outpost.cargo.ground_rover(),"Milestone reload lost the independent Mars outpost")
	check(outpost.cargo.rover.global_position.distance_to(rover_position) < 0.05,"Milestone reload moved the deployed rover")
	check(absf(outpost.plant.water_remaining-water) < 0.01 and absf(outpost.plant.propellant-stored) < 0.01 and absf(outpost.plant.produced-produced) < 0.01,"Milestone reload changed finite surface resources")
	evidence["mars_orbit_reload"] = failures.is_empty()
	if failures.is_empty(): checkpoint(stage)

func finish() -> void:
	var success := stage in ["MARS_TANKERS_REQUIRED","ROUND_TRIP_COMPLETE"] and failures.is_empty()
	var result := "FAIL"
	if success:
		result = "PASS / awaiting delivered Mars orbital tankers" if stage == "MARS_TANKERS_REQUIRED" else "PASS / physical Earth return and completed-world reload"
	print("MARS SURFACE BRANCH " if surface_branch else "CONTINUOUS EARTH–MARS ",result," ",failures)
	gm.campaign.session.set_warp(1); gm.persistence_enabled = false; gm.return_to_menu(); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if success else 1)
