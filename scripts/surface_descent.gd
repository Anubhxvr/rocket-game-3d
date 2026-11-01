class_name SurfaceDescent
extends RefCounted
## Finite deorbit, rotating-atmosphere belly braking and propulsive terminal approach.
const PHASES := ["DEORBIT_WAIT_COAST","DEORBIT_BURN","ENTRY_COAST","ATMOSPHERIC_ENTRY","LANDING_APPROACH","SURFACE_HANDOFF"]
static func active(ship: OrbitalCraft) -> bool:
	return ship.navigation.get("phase") in PHASES
static func start(ship: OrbitalCraft, session: OrbitalSession) -> String:
	if ship.center not in ["Earth","Mars"] or ship.status != "FLYING" or ship.docked_to: return "Surface descent requires a free-flying planetary orbit."
	var orbit := OrbitalMechanics.elements(ship.state,session.craft_mu(ship))
	if orbit.energy >= 0 or orbit.periapsis < session.craft_radius(ship)+80000: return "Establish a safe planetary orbit before descent."
	var minimum := 50000 if ship.center == "Earth" else 70000
	if ship.fuel < minimum: return "At least %.0f t propellant is required for the planned descent." % (minimum/1000)
	var wait := EarthLandingPlanner.find_wait(ship) if ship.center == "Earth" else 0.0
	if wait < 0: return "No safe land overflight found in the next four orbits."
	if ship.navigation.is_empty():
		ship.navigation = {"deadline":ship.state.epoch,"arrival":ship.state.epoch,"phase_start":ship.state.epoch,"excess":[0,0,0],"reserve":(50000.0 if ship.center == "Earth" else 100000.0),"destination":ship.center,"corrections":0}
	ship.navigation.phase = "DEORBIT_WAIT_COAST" if wait > 0 else "DEORBIT_BURN"
	ship.navigation.deadline = ship.state.epoch+wait
	ship.navigation.phase_start = ship.state.epoch
	ship.autopilot = true
	ship.maneuver.clear()
	ship.throttle_target = 0
	ship.rotation_input = Vector3.ZERO
	ship.translation_input = Vector3.ZERO
	return ""
static func air_velocity(ship: OrbitalCraft) -> Vector3:
	var spin := CelestialBodies.rotation(ship.center)
	return Vector3(ship.state.vx+spin*ship.state.y,ship.state.vy-spin*ship.state.x,ship.state.vz)
static func drag(ship: OrbitalCraft) -> Vector3:
	var speed := air_velocity(ship)
	var density := CelestialBodies.density(ship.center,ship.state.radius()-CelestialBodies.radius(ship.center))
	var side := sqrt(maxf(0,1-pow(Basis(ship.orientation).y.dot(speed.normalized()),2)))
	var drag_force := 0.5*density*speed.length_squared()*lerpf(63.6,450,side)*lerpf(0.35,1.3,side)
	var radial := Vector3(ship.state.x,ship.state.y,ship.state.z).normalized()
	var up_lift := (radial-speed.normalized()*radial.dot(speed.normalized())).normalized()
	# Illustrative hypersonic belly L/D of 0.35; bounded aerodynamic lift, never a velocity edit.
	return -speed.normalized()*drag_force+up_lift*drag_force*0.35*side
static func _entry_time(ship: OrbitalCraft, mu: float, radius: float) -> float:
	var low := 0.0
	var high: float = OrbitalMechanics.elements(ship.state,mu).period
	# First descending 100 km crossing, not the outgoing crossing of the same altitude.
	for i in 360:
		var trial := ship.state.copy()
		var t: float = high*(i+1)/360.0
		OrbitalMechanics.coast(trial,t,mu)
		if trial.radius() < radius+100000 and trial.radial_speed() < 0:
			high = t; break
		low = t
	for i in 45:
		var middle := (low+high)*0.5
		var trial := ship.state.copy()
		OrbitalMechanics.coast(trial,middle,mu)
		if trial.radius() > radius+100000: low = middle
		else: high = middle
	return (low+high)*0.5
static func command(ship: OrbitalCraft, session: OrbitalSession) -> Dictionary:
	var n := ship.navigation
	var phase: String = n.phase
	var mu := session.craft_mu(ship)
	var radius := session.craft_radius(ship)
	var altitude := ship.state.radius()-radius
	var velocity := air_velocity(ship)
	var radial := Vector3(ship.state.x,ship.state.y,ship.state.z).normalized()
	var belly := radial.cross(velocity).normalized()
	if ship.fuel < 3000: return {"error":"Descent fuel exhausted before a safe landing."}
	if phase == "DEORBIT_WAIT_COAST":
		if ship.state.epoch < float(n.deadline): return {"throttle":0.0,"direction":-velocity.normalized() if float(n.deadline)-ship.state.epoch < 120 else Vector3.ZERO}
		n.phase = "DEORBIT_BURN"; phase = n.phase
	if phase == "DEORBIT_BURN":
		var orbit := OrbitalMechanics.elements(ship.state,mu)
		if orbit.periapsis < radius+12000:
			n.phase = "ENTRY_COAST"
			n.deadline = ship.state.epoch+_entry_time(ship,mu,radius)
			return {"throttle":0.0,"direction":belly}
		var r := ship.state.radius()
		var speed := sqrt(mu*(2/r-2/(r+radius+10000)))
		var inertial := Vector3(ship.state.vx,ship.state.vy,ship.state.vz)
		return {"throttle":minf(0.15,maxf(0.05,(inertial.length()-speed)*0.3/maxf(0.01,ship.thrust()/ship.mass()))),"direction":-inertial.normalized()}
	if phase == "ENTRY_COAST":
		if ship.state.epoch >= float(n.deadline): n.phase = "ATMOSPHERIC_ENTRY"
		return {"throttle":0.0,"direction":belly if float(n.deadline)-ship.state.epoch < 120 else Vector3.ZERO}
	if phase == "ATMOSPHERIC_ENTRY":
		var earth := ship.center == "Earth"
		var braking := velocity.length_squared()/(2*maxf(1,ship.thrust()/ship.mass()-mu/pow(ship.state.radius(),2)))+velocity.length()*(15 if earth else 18)+(1500 if earth else 3000)
		if altitude < (3000 if earth else 23000) or (altitude < braking and velocity.length() < 900): n.phase = "LANDING_APPROACH"
		else: return {"throttle":0.0,"direction":belly}
	if n.phase == "LANDING_APPROACH":
		var descent := minf(180,sqrt(maxf(0,altitude)*3)+1)
		var acceleration := radial*(mu/pow(ship.state.radius(),2))-(velocity+radial*descent)*0.35
		acceleration = acceleration.limit_length(maxf(1,ship.thrust()/ship.mass()*0.9))
		if altitude < 2500 and velocity.length() < 150 and Basis(ship.orientation).y.dot(radial) > 0.97 and ship.angular_velocity.length() < 0.1:
			n.phase = "SURFACE_HANDOFF"
			return {"throttle":0.0,"direction":radial}
		return {"throttle":minf(1,acceleration.length()*ship.mass()/maxf(1,ship.thrust())),"direction":acceleration.normalized()}
	return {"throttle":0.0,"direction":radial}
