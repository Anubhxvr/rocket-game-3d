extends SceneTree
var failures: Array[String] = []
func check(value: bool, message: String) -> void:
	if not value: failures.append(message)
func _initialize() -> void:
	var model = preload("res://scripts/orbital_session.gd").new()
	model.seed_earth_orbit()
	var a = model.active()
	var b = model.target()
	check(model.set_warp(1000), "Safe coast warp rejected")
	model.tick(1.0/60)
	check(absf(model.epoch-1000.0/60) < 1e-8, "Warp clock wrong")
	model.set_warp(1)
	a.throttle_target = 0.5
	check(not model.set_warp(10), "Warp accepted with commanded burn")
	a.throttle_target = 0
	a.autopilot = true
	for i in 36000:
		model.tick(1.0/60)
		if not model.link.is_empty(): break
	check(not model.link.is_empty(), "Proximity autopilot did not dock in 600 s: %s" % model.relative_metrics())
	if not model.link.is_empty():
		check(model.relative_metrics().velocity < 0.001, "Docking left relative velocity")
		var total_fuel: float = a.fuel+b.fuel
		var before: float = a.fuel
		model.transfer_rate = 1000
		model.tick(10)
		check(absf(a.fuel-before-10000) < 0.001 and absf(a.fuel+b.fuel-total_fuel) < 0.001, "Fuel transfer not conservative")
		model.tick(10000)
		check(a.fuel <= a.max_fuel and b.fuel >= 0 and absf(a.fuel+b.fuel-total_fuel) < 0.001, "Transfer exceeded tank capacity")
		var momentum := Vector3(a.state.vx*a.mass()+b.state.vx*b.mass(),a.state.vy*a.mass()+b.state.vy*b.mass(),a.state.vz*a.mass()+b.state.vz*b.mass())
		check(model.undock(), "Undock failed")
		var after := Vector3(a.state.vx*a.mass()+b.state.vx*b.mass(),a.state.vy*a.mass()+b.state.vy*b.mass(),a.state.vz*a.mass()+b.state.vz*b.mass())
		check(after.distance_to(momentum) < 1024, "Undock impulse not conservative")
		check(not model.try_dock(), "Undocking immediately recaptured")
	model.seed_earth_orbit()
	a = model.active(); b = model.target()
	b.state.z = 9
	a.hatch = 1; b.hatch = 1
	b.state.vz = 5
	check(not model.try_dock(), "Fast approach magnetically captured")
	b.state.vz = 0
	b.orientation = Quaternion.IDENTITY
	check(not model.try_dock(), "Misaligned ports captured")
	check(not model.set_warp(100), "Warp accepted at close range")
	model.seed_earth_orbit()
	a = model.active(); b = model.target()
	b.state.z = 8
	model.tick(1.0/60)
	check(a.status == "COLLISION" and b.status == "COLLISION", "Closed hull collision did not fail")
	model.seed_earth_orbit()
	a = model.active()
	a.fuel = 0
	a.angular_velocity = Vector3(0,0,0.1)
	a.rotation_input = Vector3(1,0,0)
	for i in 60: model.tick(1.0/60)
	check(a.orientation.get_angle() > 0.09 and a.angular_velocity.distance_to(Vector3(0,0,0.1)) < 0.00001, "Fuel-starved attitude did not coast")
	model.seed_earth_orbit()
	a = model.active(); b = model.target()
	b.state.vz = -20
	check(model.set_warp(1000), "Far encounter warp rejected prematurely")
	model.tick(1.0/60)
	check(model.warp == 1 and model.relative_metrics().distance > 300, "Warp skipped proximity encounter")
	print("ORBITAL OPERATIONS ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
