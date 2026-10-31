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
	var plan := model.navigator.find_mars_window(0,ship.state.radius(),ship.dry_mass,100000,ship.isp)
	check(InterplanetaryGuidance.start(model,ship,plan) == "","Departure refused full fixture")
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
	while steps < 2000000 and model.epoch < 340*86400 and ship.autopilot and ship.status == "FLYING":
		var phase: String = ship.navigation.phase
		if phase != last_phase:
			print("PHASE ",phase," center=",ship.center," t=",model.epoch," fuel=",ship.fuel," r=",ship.state.radius()," peri=",OrbitalMechanics.elements(ship.state,model.craft_mu(ship)).periapsis)
			phases.append(phase); last_phase = phase
		if phase == "MARS_ORBIT": break
		if InterplanetaryGuidance.can_warp(ship,model.epoch) and ship.throttle < 0.001 and ship.angular_velocity.length() < 0.001:
			model.set_warp(1000000)
		model.tick(1.0/60)
		steps += 1
	print("END ",model.message," steps=",steps," phase=",ship.navigation," center=",ship.center," t=",model.epoch," fuel=",ship.fuel," orbit=",OrbitalMechanics.elements(ship.state,model.craft_mu(ship)))
	check(ship.center == "Mars" and ship.navigation.phase == "MARS_ORBIT","Did not achieve Mars orbit")
	check(ship.fuel >= 100000 and ship.fuel < 1200000,"Fuel reserve/accounting")
	FileAccess.open("res://docs/validation/interplanetary-flight.json",FileAccess.WRITE).store_string(JSON.stringify({"phases":phases,"epoch":model.epoch,"fuel":ship.fuel,"state":Array(ship.state.packed()),"navigation":ship.navigation,"failures":failures},"  ",true,true))
	print("INTERPLANETARY FLIGHT ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
