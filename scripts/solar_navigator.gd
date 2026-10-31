class_name SolarNavigator
extends RefCounted
## JPL approximate heliocentric states in SI ecliptic XYZ, evaluated entirely as doubles.
const AU := 149597870700.0
const CENTURY := 36525.0*86400.0
const SUN_MU := 1.32712440018e20
var epoch_jd := 2461345.0
var records: Dictionary = {}

func _init() -> void:
	var data: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/planets/orbital_elements.json"))
	for record in data: records[record.name] = record

func state_at(name: String, seconds: float) -> OrbitalState:
	if not records.has(name): return null
	var jd := epoch_jd+seconds/86400
	if jd < 2378497.5 or jd > 2469807.5: return null
	var record: Dictionary = records[name]
	var t := (epoch_jd-2451545.0)/36525.0+seconds/CENTURY
	var elements: Array[float] = []
	var rates: Array[float] = []
	for i in 6:
		elements.append(record.elements[i]+record.rates[i]*t)
		rates.append(record.rates[i]/CENTURY)
	var a := elements[0]*AU
	var e := elements[1]
	var inc := deg_to_rad(elements[2])
	var node := deg_to_rad(elements[5])
	var peri := deg_to_rad(elements[4]-elements[5])
	var mean := deg_to_rad(elements[3]-elements[4])
	var eccentric := preload("res://scripts/planet_ephemeris.gd").solve_kepler(mean,e)
	var edot := (deg_to_rad(rates[3]-rates[4])+rates[1]*sin(eccentric))/(1-e*cos(eccentric))
	var root := sqrt(1-e*e)
	var x := a*(cos(eccentric)-e)
	var y := a*root*sin(eccentric)
	var dx := rates[0]*AU*(cos(eccentric)-e)+a*(-sin(eccentric)*edot-rates[1])
	var dy := rates[0]*AU*root*sin(eccentric)+a*(root*cos(eccentric)*edot-e*rates[1]/root*sin(eccentric))
	var px := cos(node)*cos(peri)-sin(node)*sin(peri)*cos(inc)
	var qx := -cos(node)*sin(peri)-sin(node)*cos(peri)*cos(inc)
	var py := sin(node)*cos(peri)+cos(node)*sin(peri)*cos(inc)
	var qy := -sin(node)*sin(peri)+cos(node)*cos(peri)*cos(inc)
	var pz := sin(peri)*sin(inc)
	var qz := cos(peri)*sin(inc)
	var result := preload("res://scripts/orbital_state.gd").new([px*x+qx*y,py*x+qy*y,pz*x+qz*y],[px*dx+qx*dy,py*dx+qy*dy,pz*dx+qz*dy])
	# Differentiate the three slowly changing frame rotations as well as Kepler motion.
	var ndot := deg_to_rad(rates[5])
	var idot := deg_to_rad(rates[2])
	var wdot := deg_to_rad(rates[4]-rates[5])
	var nx := sin(node)*sin(inc)
	var ny := -cos(node)*sin(inc)
	var nz := cos(inc)
	result.vx += -ndot*result.y+idot*sin(node)*result.z+wdot*(ny*result.z-nz*result.y)
	result.vy += ndot*result.x-idot*cos(node)*result.z+wdot*(nz*result.x-nx*result.z)
	result.vz += idot*(cos(node)*result.y-sin(node)*result.x)+wdot*(nx*result.y-ny*result.x)
	result.epoch = seconds
	return result

func transfer_to_mars(departure: float, duration: float, parking_radius: float) -> Dictionary:
	var earth := state_at("Earth",departure)
	var mars := state_at("Mars",departure+duration)
	if not earth or not mars: return {}
	var solution := OrbitalMechanics.lambert(PackedFloat64Array([earth.x,earth.y,earth.z]),PackedFloat64Array([mars.x,mars.y,mars.z]),duration,SUN_MU)
	if solution.is_empty(): return {}
	var departure_inf := 0.0
	var arrival_inf := 0.0
	var ev := [earth.vx,earth.vy,earth.vz]
	var mv := [mars.vx,mars.vy,mars.vz]
	for i in 3:
		departure_inf += pow(solution.departure[i]-ev[i],2)
		arrival_inf += pow(solution.arrival[i]-mv[i],2)
	var inject := sqrt(departure_inf+2*OrbitalMechanics.EARTH_MU/parking_radius)-sqrt(OrbitalMechanics.EARTH_MU/parking_radius)
	var mars_radius := OrbitalMechanics.MARS_RADIUS+200000
	var capture := sqrt(arrival_inf+2*OrbitalMechanics.MARS_MU/mars_radius)-sqrt(OrbitalMechanics.MARS_MU/mars_radius)
	return {"departure_epoch":departure,"duration":duration,"injection_dv":inject,"capture_dv":capture,"total_dv":inject+capture,"solution":solution,"earth":earth,"mars":mars}

func find_mars_window(now: float, parking_radius: float, dry_mass: float, reserve: float, isp: float) -> Dictionary:
	var best := {}
	for wait_days in range(0,801,20):
		for flight_days in range(180,301,20):
			var candidate := transfer_to_mars(now+wait_days*86400,flight_days*86400,parking_radius)
			if candidate.is_empty(): continue
			if best.is_empty() or candidate.total_dv < best.total_dv: best = candidate
	if not best.is_empty():
		best.wait_days = (best.departure_epoch-now)/86400
		best.required_fuel = (dry_mass+reserve)*exp(best.total_dv/(isp*9.80665))-dry_mass
	return best
