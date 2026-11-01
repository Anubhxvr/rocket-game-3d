extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void:
	# Explicit full-tank numerical fixture; game fuel must be supplied by real launches.
	var model := OrbitalSession.new()
	model.seed_earth_orbit()
	model.craft.erase(2)
	model.target_id = 0
	var ship := model.active()
	ship.fuel = 1200000; ship.max_fuel = 1200000; ship.max_thrust = 15000000
	var returning := "--return" in OS.get_cmdline_user_args()
	if returning:
		var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/mars-departure-world.json"))
		for record in world.campaign.session.craft:
			if record.center != "Mars": continue
			ship.state = preload("res://scripts/campaign_save.gd").state_from(record.state)
			ship.orientation = preload("res://scripts/campaign_save.gd").quaternion_from(record.orientation)
			ship.center = "Mars"; ship.dry_mass = record.dry_mass
			model.epoch = ship.state.epoch
	var starting_epoch := model.epoch
	var destination := "Earth" if returning else "Mars"
	var plan := model.navigator.find_window(ship.center,destination,model.epoch,ship.state.radius(),ship.dry_mass,50000 if returning else 100000,ship.isp)
	var start_error := InterplanetaryGuidance.start(model,ship,plan)
	print("PLAN / ",start_error," wait=",plan.get("wait_days")," injection=",plan.get("injection_dv")," capture=",plan.get("capture_dv")," fuel=",plan.get("required_fuel"))
	check(start_error == "","Departure refused full fixture: "+start_error)
	if start_error != "": print("INTERPLANETARY FLIGHT FAIL ",failures); quit(1); return
	if "--resume" in OS.get_cmdline_user_args():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/interplanetary-flight.json"))
		ship.state = preload("res://scripts/campaign_save.gd").state_from(data.state)
		ship.navigation = data.navigation
		ship.fuel = data.fuel
		ship.center = "Sun"
		ship.autopilot = true
		model.epoch = data.epoch
	var phases: Array[String] = []
	var steps := 0
	var last_phase := ""
	while steps < 2000000 and model.epoch-starting_epoch < 1200*86400 and ship.autopilot and ship.status == "FLYING":
		var phase: String = ship.navigation.phase
		if phase != last_phase:
			print("PHASE ",phase," center=",ship.center," t=",model.epoch," fuel=",ship.fuel," r=",ship.state.radius()," peri=",OrbitalMechanics.elements(ship.state,model.craft_mu(ship)).periapsis)
			phases.append(phase); last_phase = phase
			FileAccess.open(("res://docs/validation/earth-return-progress.json" if returning else "res://docs/validation/interplanetary-progress.json"),FileAccess.WRITE).store_string(JSON.stringify({"center":ship.center,"epoch":model.epoch,"state":Array(ship.state.packed()),"fuel":ship.fuel,"navigation":ship.navigation,"orientation":[ship.orientation.x,ship.orientation.y,ship.orientation.z,ship.orientation.w]},"  ",true,true))
		if phase in ["MARS_ORBIT","EARTH_ORBIT"]: break
		if InterplanetaryGuidance.can_warp(ship,model.epoch) and ship.throttle < 0.001 and ship.angular_velocity.length() < 0.001:
			model.set_warp(1000000)
		model.tick(1.0/60)
		steps += 1
	print("END ",model.message," steps=",steps," phase=",ship.navigation," center=",ship.center," t=",model.epoch," fuel=",ship.fuel," orbit=",OrbitalMechanics.elements(ship.state,model.craft_mu(ship)))
	check(ship.center == destination and ship.navigation.phase == ("EARTH_ORBIT" if returning else "MARS_ORBIT"),"Did not achieve destination orbit")
	check(ship.fuel >= (50000 if returning else 100000) and ship.fuel < 1200000,"Fuel reserve/accounting")
	FileAccess.open(("res://docs/validation/earth-return-flight.json" if returning else "res://docs/validation/interplanetary-flight.json"),FileAccess.WRITE).store_string(JSON.stringify({"phases":phases,"epoch":model.epoch,"fuel":ship.fuel,"state":Array(ship.state.packed()),"navigation":ship.navigation,"failures":failures},"  ",true,true))
	print("INTERPLANETARY FLIGHT ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
