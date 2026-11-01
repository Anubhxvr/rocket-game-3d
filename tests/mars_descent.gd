extends SceneTree
func _initialize() -> void:
	var earth := "--earth" in OS.get_cmdline_user_args()
	var tanker := earth and "--tanker" in OS.get_cmdline_user_args()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/earth-return-flight.json" if earth else "res://docs/validation/interplanetary-flight.json"))
	if tanker:
		# Explicit landing-reserve fixture; never modifies campaign inventories.
		var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/earth-orbit-fleet.json"))
		for record in world.campaign.session.craft:
			if record.id == world.campaign.session.selected_id:
				data = {"state":record.state,"fuel":75000,"navigation":{}}
	var model := OrbitalSession.new()
	var ship := OrbitalCraft.new()
	ship.id = 1; ship.center = "Earth" if earth else "Mars"
	ship.dry_mass = 100000 if tanker else (81000 if earth else 100000)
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
			print("PHASE ",phase," t=",model.epoch," h=",ship.state.radius()-CelestialBodies.radius(ship.center)," v=",SurfaceDescent.air_velocity(ship).length()," fuel=",ship.fuel)
			last = phase
		if phase == "SURFACE_HANDOFF" or not ship.autopilot or ship.state.radius() < CelestialBodies.radius(ship.center): break
		if InterplanetaryGuidance.can_warp(ship,model.epoch): model.set_warp(1000000)
		model.tick(1.0/60)
	var success: bool = ship.navigation.phase == "SURFACE_HANDOFF" and ship.fuel > 10000
	print("END ",model.message," phase=",ship.navigation.phase," h=",ship.state.radius()-CelestialBodies.radius(ship.center)," v=",SurfaceDescent.air_velocity(ship)," fuel=",ship.fuel," t=",model.epoch)
	var output := "tanker-earth-descent" if tanker else ("earth-descent" if earth else "mars-descent")
	FileAccess.open("res://docs/validation/"+output+".json",FileAccess.WRITE).store_string(JSON.stringify({"state":Array(ship.state.packed()),"orientation":[ship.orientation.x,ship.orientation.y,ship.orientation.z,ship.orientation.w],"fuel":ship.fuel,"navigation":ship.navigation,"success":success},"  ",true,true))
	print("EARTH DESCENT " if earth else "MARS DESCENT ","PASS" if success else "FAIL")
	quit(0 if success else 1)
