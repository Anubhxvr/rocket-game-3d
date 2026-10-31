extends SceneTree
const Orbit = preload("res://scripts/orbital_mechanics.gd")
const State = preload("res://scripts/orbital_state.gd")
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void:
	var r := Orbit.EARTH_RADIUS+200000
	var v := sqrt(Orbit.EARTH_MU/r)
	var circular = State.new([r,0,0],[0,v,0])
	var initial: Dictionary = Orbit.elements(circular,Orbit.EARTH_MU)
	check(absf(initial.periapsis-r) < 0.001 and absf(initial.apoapsis-r) < 0.001, "Circular elements")
	check(Orbit.coast(circular,initial.period/4,Orbit.EARTH_MU), "Quarter orbit failed")
	check(absf(circular.x) < 0.001 and absf(circular.y-r) < 0.001, "Quarter orbit position")
	check(Orbit.coast(circular,-initial.period/4,Orbit.EARTH_MU) and absf(circular.x-r) < 0.001, "Backward coast reversibility")
	for speed_ratio in [0.8,1.0,1.2,1.4142135623730951,1.7]:
		var state = State.new([r,0,0],[0,v*speed_ratio,500])
		var before: Dictionary = Orbit.elements(state,Orbit.EARTH_MU)
		for i in 200: check(Orbit.coast(state,30,Orbit.EARTH_MU), "Universal propagation failed")
		var after: Dictionary = Orbit.elements(state,Orbit.EARTH_MU)
		check(absf(after.energy-before.energy)/maxf(1,absf(before.energy)) < 1e-8, "Specific energy drift")
		check(absf(after.angular_momentum-before.angular_momentum)/before.angular_momentum < 1e-8, "Angular momentum drift")
	var long_warp = State.new([r,0,0],[0,v,0])
	check(Orbit.coast(long_warp,10000*initial.period+initial.period/4,Orbit.EARTH_MU), "Long warp failed")
	check(absf(long_warp.y-r) < 0.01 and absf(long_warp.x) < 0.1, "Long warp phase error")
	# Subtract heliocentric double coordinates before float render conversion.
	var origin = State.new([1.5e11,0,0])
	var nearby = State.new([1.5e11+0.05,0,0])
	check(absf(nearby.relative_position(origin).x-0.05) < 0.00002, "Floating-origin precision lost")
	var mars_r := Orbit.MARS_RADIUS+200000
	var mars = State.new([mars_r,0,0],[0,sqrt(Orbit.MARS_MU/mars_r),0])
	var mars_elements: Dictionary = Orbit.elements(mars,Orbit.MARS_MU)
	check(Orbit.coast(mars,mars_elements.period,Orbit.MARS_MU) and absf(mars.x-mars_r) < 0.001, "Mars gravity/orbit")
	var transfer: Dictionary = Orbit.hohmann(1.32712440018e20,149597870700.0,227939200000.0)
	check(transfer.duration/86400 > 250 and transfer.duration/86400 < 270 and transfer.departure_dv > 2900 and transfer.departure_dv < 3000, "Earth-Mars transfer baseline")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/poliastro-orbit-reference.json"))
	for record in reference.cases:
		var state = State.new(record.position,record.velocity)
		check(Orbit.coast(state,record.dt,record.mu), "Reference coast failed")
		var actual := state.packed()
		for i in 3:
			check(absf(actual[i]-record.expected_position[i]) < 0.01, "poliastro position mismatch")
			check(absf(actual[i+3]-record.expected_velocity[i]) < 0.00001, "poliastro velocity mismatch")
	print("ORBITAL MECHANICS ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
