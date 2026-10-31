extends SceneTree
func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/interplanetary-flight.json"))
	var model := OrbitalSession.new()
	var ship := OrbitalCraft.new()
	ship.id = 1; ship.center = "Mars"
	ship.state = preload("res://scripts/campaign_save.gd").state_from(data.state)
	ship.fuel = data.fuel; ship.max_fuel = 1200000; ship.max_thrust = 15000000
	ship.navigation = data.navigation
	model.craft[1] = ship
	model.epoch = ship.state.epoch
	var error := SurfaceDescent.start(ship,model)
	if error != "": print("MARS DESCENT FAIL ",error); quit(1); return
	var last := ""
	for step in 600000:
		var phase: String = ship.navigation.phase
		if phase != last:
			print("PHASE ",phase," t=",model.epoch," h=",ship.state.radius()-CelestialBodies.radius("Mars")," v=",SurfaceDescent.air_velocity(ship).length()," fuel=",ship.fuel)
			last = phase
		if phase == "SURFACE_HANDOFF" or not ship.autopilot or ship.state.radius() < CelestialBodies.radius("Mars"): break
		if InterplanetaryGuidance.can_warp(ship,model.epoch): model.set_warp(1000000)
		model.tick(1.0/60)
	var success: bool = ship.navigation.phase == "SURFACE_HANDOFF" and ship.fuel > 10000
	print("END ",model.message," phase=",ship.navigation.phase," h=",ship.state.radius()-CelestialBodies.radius("Mars")," v=",SurfaceDescent.air_velocity(ship)," fuel=",ship.fuel," t=",model.epoch)
	FileAccess.open("res://docs/validation/mars-descent.json",FileAccess.WRITE).store_string(JSON.stringify({"state":Array(ship.state.packed()),"orientation":[ship.orientation.x,ship.orientation.y,ship.orientation.z,ship.orientation.w],"fuel":ship.fuel,"navigation":ship.navigation,"success":success},"  ",true,true))
	print("MARS DESCENT ","PASS" if success else "FAIL")
	quit(0 if success else 1)
