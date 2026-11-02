extends RefCounted
## Resumable acceptance orchestration of real launches, deliveries and conserved transfers.
## Uses the campaign's player-facing systems; never assigns fuel, velocity, inventory or vehicle state.
const EARTH_RESERVE := 75000.0
const MARS_RESERVE := 100000.0
var driver: SceneTree
var gm: Node
var job: Dictionary
func model() -> OrbitalSession: return gm.campaign.session
func craft(id: int) -> OrbitalCraft: return model().craft.get(id)
func ground(id: int) -> PlanetSurface:
	for surface: PlanetSurface in gm.campaign.surface_regions.values():
		if surface.ship_id == id and surface.world_body == "Mars" and surface.ground_ship_present: return surface
	return null
func check(ok: bool, message: String) -> bool: return driver.check(ok,message)
func save(phase: String) -> bool:
	job.phase = phase
	driver.evidence["supply"] = job
	var selected := model().selected_id
	var target := model().target_id
	job.active_id = selected; job.target_id = target
	var ok: bool = driver.checkpoint("MARS_TANKERS_REQUIRED")
	# The expedition checkpoint pins its original explorer; restore the currently piloted supplier.
	if model().craft.has(selected): gm.select_fleet_vehicle(selected,true)
	model().target_id = target
	return ok
func restore_selection() -> bool:
	var active := int(job.get("active_id",driver.ship_id))
	var target := int(job.get("target_id",0))
	# Outer expedition snapshots pin the explorer; capture must resume with its actual donor selected.
	if job.phase in ["EARTH_RENDEZVOUS","EARTH_TRANSFER","EARTH_SEPARATE"]:
		active = int(job.donor); target = int(job.carrier)
	elif job.phase in ["MARS_RENDEZVOUS","MARS_TRANSFER","MARS_SEPARATE"]:
		active = int(job.carrier); target = int(driver.ship_id)
	if not check(model().craft.has(active) and (target == 0 or model().craft.has(target)),"Saved supplier selection references a missing spacecraft"): return false
	if not check(gm.select_fleet_vehicle(active,true),"Saved supplier could not be selected"): return false
	model().target_id = target
	return true
func until(condition: Callable, frames: int, id: int, warp: String = "") -> bool:
	for frame in frames:
		await driver.physics_frame
		if condition.call(): return true
		var ship := craft(id)
		if job.phase in ["EARTH_TRANSFER","MARS_TRANSFER"] and not check(not model().link.is_empty(),"Supply fuel transfer was interrupted by undocking"): return false
		if ship and not check(ship.status not in ["COLLISION","OUTSIDE ENVELOPE"],"Supply ship failed: "+model().message): return false
		if warp == "returns":
			for other: OrbitalCraft in model().craft.values():
				if not check(other.status not in ["COLLISION","OUTSIDE ENVELOPE"],"Independent tanker return failed: "+str(other.id)+" / "+model().message): return false
		if warp == "rendezvous" and ship and not check(ship.autopilot,"Supply rendezvous interrupted: "+model().message): return false
		if warp == "transfer" and ship and not check(ship.autopilot,"Supply navigation interrupted: "+model().message): return false
		if ship and warp == "rendezvous" and RendezvousGuidance.can_warp(ship,model().epoch): model().set_warp(1000)
		elif ship and warp == "transfer" and InterplanetaryGuidance.can_warp(ship,model().epoch): model().set_warp(1000000)
		elif warp == "returns": model().set_warp(1000000)
		if frame % 1200 == 0: driver.quiet(driver.main)
		if frame % 12000 == 0:
			print("MARS SUPPLY / ",job.phase," carrier=",job.get("carrier",0)," donor=",job.get("donor",0)," epoch=",model().epoch)
			if not save(job.phase): return false
	return check(false,"Supply phase timed out: "+str(job.phase)+" / "+model().message)
func launch() -> bool:
	if not check(gm.fleet.vehicles.size() <= 96,"Retained fleet is at the validated save capacity; review logistics before another launch"): return false
	var old_booster: int = gm.fleet.id_of(gm.current_booster)
	gm.restart_mission(true)
	if not check(is_instance_valid(gm.current_stack),"Supply launch was inhibited"): return false
	if not check(gm.delete_fleet_vehicle(old_booster),"Previous booster could not clear recovery deck"): return false
	gm.persistence_enabled = false; Engine.max_fps = 0; driver.quiet(driver.main)
	return true
func launch_finished() -> bool:
	return gm.campaign.orbital_ready and is_instance_valid(gm.current_booster) and gm.current_booster.is_touchdown
func earth_returns_finished() -> bool:
	for ship: OrbitalCraft in model().craft.values():
		if ship.center == "Earth" and ship.id != int(job.carrier) and ship.status != "LANDED": return false
	return true
func rendezvous(id: int, target: int) -> void:
	model().set_warp(1)
	gm.select_fleet_vehicle(id,true); model().target_id = target
	craft(id).target_id = target; craft(id).autopilot = true
func transfer_goal(receiver: OrbitalCraft, donor: OrbitalCraft, reserve: float) -> float:
	return receiver.fuel+minf(receiver.max_fuel-receiver.fuel,maxf(0,donor.fuel-reserve))
func separate(id: int, target: int) -> bool:
	model().set_warp(1)
	if not model().link.is_empty(): model().undock()
	gm.select_fleet_vehicle(id,true); model().target_id = target
	var ship := craft(id)
	ship.autopilot = false
	var input_enabled: bool = gm.orbital_operations.is_physics_processing()
	gm.orbital_operations.set_physics_process(false)
	var clear := false
	for frame in 18000:
		await driver.physics_frame
		var delta := ship.state.relative_position(craft(target).state)
		if delta.length() > 350: clear = true; break
		var tangent := Vector3(ship.state.vx,ship.state.vy,ship.state.vz).normalized()
		ship.translation_input = Basis(ship.orientation).inverse()*(delta.normalized()*0.7+tangent*0.3).normalized()*0.5
	ship.translation_input = Vector3.ZERO
	gm.orbital_operations.set_physics_process(input_enabled)
	return check(clear,"Supply undock did not create safe separation")
func run(expedition: SceneTree) -> bool:
	driver = expedition; gm = driver.gm
	job = driver.evidence.get("supply",{"phase":"CHECK_RETURN","completed":0,"carrier":0,"donor":0,"earth_transfers":0,"receipts":[]})
	if not restore_selection(): return false
	while driver.failures.is_empty():
		var carrier := int(job.carrier)
		var donor := int(job.donor)
		match str(job.phase):
			"CHECK_RETURN":
				var plan := InterplanetaryGuidance.plan_transfer(model(),craft(driver.ship_id),"Earth")
				if not check(not plan.is_empty(),"No supported Earth return window found"): return false
				if craft(driver.ship_id).fuel >= plan.guided_fuel: return save("DONE")
				if not check(plan.guided_fuel <= craft(driver.ship_id).max_fuel,"Return exceeds tank capacity even after supply; replan before further launches"): return false
				if not check(int(job.completed) < 5,"Five delivered suppliers did not cover return budget; further logistics require review"): return false
				print("MARS SUPPLY / return needs=",plan.guided_fuel," current=",craft(driver.ship_id).fuel)
				if not launch(): return false
				if not save("CARRIER_ASCENT"): return false
			"CARRIER_ASCENT", "DONOR_ASCENT":
				if not await until(launch_finished,66000,0): return false
				var id: int = gm.campaign.ascent_ship_id
				if job.phase == "CARRIER_ASCENT": job.carrier = id; job.earth_transfers = 0; save("REFUEL_CHECK")
				else: job.donor = id; rendezvous(id,carrier); save("EARTH_RENDEZVOUS")
			"REFUEL_CHECK":
				if craft(carrier).fuel >= craft(carrier).max_fuel-20: save("EARTH_RETURNS")
				else:
					if not check(int(job.earth_transfers) < 21,"Earth supply launch budget exceeded"): return false
					if not launch(): return false
					save("DONOR_ASCENT")
			"EARTH_RENDEZVOUS", "MARS_RENDEZVOUS":
				var earth: bool = job.phase == "EARTH_RENDEZVOUS"
				var active_id := donor if earth else carrier
				var receiver := carrier if earth else int(driver.ship_id)
				if not await until(func(): return craft(active_id).docked_to == receiver and not model().link.is_empty(),600000,active_id,"rendezvous"): return false
				model().set_warp(1)
				var reserve := EARTH_RESERVE if earth else MARS_RESERVE
				job.goal = transfer_goal(craft(receiver),craft(active_id),reserve)
				if not check(job.goal > craft(receiver).fuel,"Supply rendezvous consumed the transferable reserve"): return false
				job.total = craft(receiver).fuel+craft(active_id).fuel
				model().transfer_rate = -1000
				save("EARTH_TRANSFER" if earth else "MARS_TRANSFER")
			"EARTH_TRANSFER", "MARS_TRANSFER":
				var earth: bool = job.phase == "EARTH_TRANSFER"
				var receiver := carrier if earth else int(driver.ship_id)
				var active_id := donor if earth else carrier
				if not await until(func(): return craft(receiver).fuel >= float(job.goal)-20,90000,active_id): return false
				model().transfer_rate = 0
				if not check(absf(float(job.total)-craft(receiver).fuel-craft(active_id).fuel) < 0.01,"Supply transfer did not conserve mass"): return false
				job.receipts.append({"donor":active_id,"receiver":receiver,"receiver_fuel":craft(receiver).fuel,"epoch":model().epoch})
				if earth: job.earth_transfers = int(job.earth_transfers)+1
				save("EARTH_SEPARATE" if earth else "MARS_SEPARATE")
			"EARTH_SEPARATE", "MARS_SEPARATE":
				var earth: bool = job.phase == "EARTH_SEPARATE"
				var id := donor if earth else carrier
				if not await separate(id,carrier if earth else int(driver.ship_id)): return false
				var error := SurfaceDescent.start(craft(id),model())
				if not check(error == "","Supplier return refused: "+error): return false
				save("REFUEL_CHECK" if earth else "MARS_RECOVERY")
			"EARTH_RETURNS":
				if not await until(earth_returns_finished,600000,carrier,"returns"): return false
				var plan := InterplanetaryGuidance.plan_transfer(model(),craft(carrier),"Mars")
				var error := InterplanetaryGuidance.start(model(),craft(carrier),plan)
				if not check(error == "","Delivered Mars supplier departure refused: "+error): return false
				save("CARRIER_TRANSFER")
			"CARRIER_TRANSFER":
				if not await until(func(): return craft(carrier).navigation.get("phase") == "MARS_ORBIT",2000000,carrier,"transfer"): return false
				if not check(SurfaceDescent.start(craft(carrier),model()) == "","Supplier Mars landing refused"): return false
				save("CARRIER_LAND")
			"CARRIER_LAND":
				if not await until(func(): return ground(carrier) != null and ground(carrier).body.is_touchdown,600000,carrier,"transfer"): return false
				if not check(ground(carrier).cargo.begin(),"Delivered supplier rover rollout refused"): return false
				save("CARRIER_DEPLOY")
			"CARRIER_DEPLOY":
				if not await until(func(): return ground(carrier).cargo.ground_rover(),12000,carrier): return false
				ground(carrier).cargo.rover.panels_deployed = true
				ground(carrier)._deploy_plant()
				if not check(ground(carrier).plant.deployed,"Delivered supplier finite plant deployment refused"): return false
				if not check(not ground(carrier).body.rover_payload_available and not ground(carrier).body.plant_payload_available,"Supplier deployment did not consume its manifest"): return false
				save("CARRIER_PRODUCE")
			"CARRIER_PRODUCE":
				var surface := ground(carrier)
				if not await until(func(): return surface.cargo.rover.parked,3600,carrier): return false
				await driver.physics_frame; await driver.physics_frame
				if not check(model().set_warp(1000000),"Supplier production warp refused: "+model().message): return false
				if not await until(func(): return surface.plant.propellant >= surface.body.max_propellant-surface.body.propellant_mass,20000,carrier): return false
				model().set_warp(1)
				var total: float = surface.plant.propellant+surface.body.propellant_mass
				var moved: float = surface.plant.refuel(surface.body)
				if not check(moved > 0 and absf(total-surface.plant.propellant-surface.body.propellant_mass) < 0.01 and surface.plant.water_used > 0,"Supplier production/refueling did not conserve finite resources"): return false
				await driver.physics_frame
				surface.begin_ascent()
				save("CARRIER_MARS_ASCENT")
			"CARRIER_MARS_ASCENT":
				if not await until(func(): return craft(carrier).navigation.get("phase") == "MARS_ORBIT",90000,carrier): return false
				rendezvous(carrier,driver.ship_id)
				save("MARS_RENDEZVOUS")
			"MARS_RECOVERY":
				if not await until(func(): return craft(carrier).status == "LANDED",600000,carrier,"transfer"): return false
				if not check(not ground(carrier).body.rover_payload_available and not ground(carrier).body.plant_payload_available,"Supplier recovery regenerated deployed payloads"): return false
				job.completed = int(job.completed)+1
				save("CHECK_RETURN")
			"DONE": return true
			_: return check(false,"Unknown persisted supply phase: "+str(job.phase))
	return false
