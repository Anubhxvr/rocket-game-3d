extends SceneTree
func _initialize() -> void:
	# Explicit numerical surface fixture; the integrated ISRU test separately supplies real production fuel.
	var model := OrbitalSession.new()
	var ship := OrbitalCraft.new(); ship.id = 1; ship.center = "Mars"; ship.status = "LANDED"
	var frame := SurfaceFrame.new(); frame.body_radius = CelestialBodies.radius("Mars"); frame.rotation_rate = CelestialBodies.rotation("Mars"); frame.latitude = 0.12
	ship.state = frame.to_inertial(Vector3(0,20,0),Vector3.ZERO,0)
	ship.orientation = frame.basis_at(0).get_rotation_quaternion()
	ship.fuel = 1200000; ship.max_fuel = 1200000; ship.dry_mass = 81000; ship.max_thrust = 15000000
	ship.navigation = {"phase":"SURFACE_ACTIVE","deadline":0.0,"arrival":0.0,"phase_start":0.0,"excess":[0,0,0],"reserve":100000.0,"destination":"Mars","corrections":0}
	model.craft[1] = ship
	var error := PlanetAscent.start(ship)
	if error != "": print("MARS ASCENT FAIL ",error); quit(1); return
	if "--manual" in OS.get_cmdline_user_args():
		ship.autopilot = false
		for step in 600: model.tick(1.0/60)
		if absf(ship.state.radius()-CelestialBodies.radius("Mars")-20) > 0.01 or not ship.navigation.held_on_ground:
			print("MANUAL ASCENT FAIL / unsupported ground before ignition"); quit(1); return
		ship.throttle_target = 1
		for step in 300: model.tick(1.0/60)
		if ship.navigation.held_on_ground or ship.state.radius() < CelestialBodies.radius("Mars")+30:
			print("MANUAL ASCENT FAIL / no finite-thrust liftoff"); quit(1); return
		ship.autopilot = true
	for step in 120000:
		model.tick(1.0/60)
		if step % 12000 == 0: print("ASCENT / t=",model.epoch," h=",ship.state.radius()-CelestialBodies.radius("Mars")," fuel=",ship.fuel)
		if ship.navigation.phase == "MARS_ORBIT" or not ship.autopilot or ship.status != "FLYING": break
	var elements := OrbitalMechanics.elements(ship.state,model.craft_mu(ship))
	var success: bool = ship.navigation.phase == "MARS_ORBIT" and elements.periapsis > CelestialBodies.radius("Mars")+170000 and ship.fuel > 100000
	print("END / ",model.message," orbit=",elements," fuel=",ship.fuel," t=",model.epoch)
	FileAccess.open("res://docs/validation/mars-ascent.json",FileAccess.WRITE).store_string(JSON.stringify({"success":success,"state":Array(ship.state.packed()),"fuel":ship.fuel,"orbit":elements},"  ",true,true))
	print("MARS ASCENT ","PASS" if success else "FAIL")
	quit(0 if success else 1)
