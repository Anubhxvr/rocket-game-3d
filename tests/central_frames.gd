extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void:
	var model := OrbitalSession.new()
	model.seed_earth_orbit()
	var ship: OrbitalCraft = model.active()
	ship.state.epoch = 2000
	var before := model.heliocentric(ship).packed()
	check(model.change_center(ship,"Sun"),"Earth escape conversion failed")
	check(model.change_center(ship,"Mars"),"Mars capture conversion failed")
	var after := model.heliocentric(ship).packed()
	for i in 6: check(absf(before[i]-after[i]) < (0.001 if i < 3 else 0.0000001),"Central-body transition changed position/velocity")
	var frame := SurfaceFrame.new()
	frame.body_radius = CelestialBodies.radius("Mars")
	frame.rotation_rate = CelestialBodies.rotation("Mars")
	frame.longitude = 1.3
	for latitude in [-1.1,0.0,0.7,1.4]:
		frame.latitude = latitude
		var p := Vector3(30,2500,-10)
		var v := Vector3(2,-40,3)
		var state := frame.to_inertial(p,v,30000)
		check(state.epoch == 30000,"Surface adapter lost its epoch")
		check(frame.position_at(state,30000).distance_to(p) < 0.001,"Mars surface position round trip")
		check(frame.velocity_at(state,30000).distance_to(v) < 0.0001,"Mars surface velocity round trip")
	check(CelestialBodies.gravity("Mars",0) > 3.6 and CelestialBodies.gravity("Mars",0) < 3.8,"Mars gravity wrong")
	check(CelestialBodies.density("Mars",0) < 0.02 and CelestialBodies.pressure("Mars",0) == 610,"Mars atmosphere wrong")
	print("CENTRAL FRAMES ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
