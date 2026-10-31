extends SceneTree
const Orbit = preload("res://scripts/orbital_mechanics.gd")
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func validate_case(r1: PackedFloat64Array,r2: PackedFloat64Array,dt: float,mu: float,prograde: bool = true) -> Dictionary:
	var solution := Orbit.lambert(r1,r2,dt,mu,prograde)
	check(not solution.is_empty(),"Lambert solver failed")
	if solution.is_empty(): return {}
	var state := preload("res://scripts/orbital_state.gd").new(Array(r1),Array(solution.departure))
	check(Orbit.coast(state,dt,mu),"Lambert verification coast failed")
	var position := state.packed()
	var error := 0.0
	for i in 3: error += pow(position[i]-r2[i],2)
	check(sqrt(error) < 10,"Lambert endpoint error: %.6f m" % sqrt(error))
	for i in 3: check(absf(position[i+3]-solution.arrival[i]) < 0.001,"Lambert arrival velocity mismatch")
	var hz: float = r1[0]*solution.departure[1]-r1[1]*solution.departure[0]
	check(hz >= 0 if prograde else hz < 0,"Wrong transfer direction")
	return solution
func _initialize() -> void:
	# Curtis example 5.2, also retained in the inspected MIT poliastro reference.
	var solution := validate_case(PackedFloat64Array([5000000,10000000,2100000]),PackedFloat64Array([-14600000,2500000,7000000]),3600,Orbit.EARTH_MU)
	if not solution.is_empty():
		var expected := [-5992.49503,1925.36671,3245.63805]
		for i in 3: check(absf(solution.departure[i]-expected[i]) < 0.001,"Published Lambert example mismatch")
	for direction in [true,false]:
		validate_case(PackedFloat64Array([7000000,0,0]),PackedFloat64Array([0,-8000000,1000000]),5000,Orbit.EARTH_MU,direction)
	var angle := deg_to_rad(170)
	validate_case(PackedFloat64Array([149597870700.0,0,0]),PackedFloat64Array([227939200000.0*cos(angle),227939200000.0*sin(angle),0]),250*86400,1.32712440018e20)
	check(Orbit.lambert(PackedFloat64Array([7000000,0,0]),PackedFloat64Array([-8000000,0,0]),3000,Orbit.EARTH_MU).is_empty(),"Ambiguous collinear transfer accepted")
	print("LAMBERT ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
