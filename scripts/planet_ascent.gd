class_name PlanetAscent
extends RefCounted
## Single-stage ascent commands; session integrates the same metered six-engine spacecraft.
static func active(ship: OrbitalCraft) -> bool: return ship.navigation.get("phase") == "SURFACE_ASCENT"
static func start(ship: OrbitalCraft) -> String:
	if ship.center != "Mars" or ship.status != "LANDED": return "Take off from a secured Mars landing."
	if ship.fuel < 500000: return "Refuel to at least 500 t before Mars ascent."
	if ship.thrust() < ship.mass()*CelestialBodies.gravity(ship.center,0)*1.1: return "Enable enough engines for at least 1.1 launch thrust-to-weight."
	ship.navigation.phase = "SURFACE_ASCENT"
	ship.navigation.phase_start = ship.state.epoch
	ship.navigation.launch_radius = ship.state.radius()
	ship.navigation.held_on_ground = true
	ship.navigation.pad_latitude = asin(ship.state.z/ship.state.radius())
	ship.navigation.pad_longitude = atan2(ship.state.y,ship.state.x)-CelestialBodies.rotation(ship.center)*ship.state.epoch
	ship.navigation.target_altitude = 180000.0
	ship.status = "FLYING"
	ship.autopilot = true
	ship.throttle_target = 0
	ship.rotation_input = Vector3.ZERO; ship.translation_input = Vector3.ZERO
	return ""
static func command(ship: OrbitalCraft, session: OrbitalSession) -> Dictionary:
	var n := ship.navigation
	var mu := session.craft_mu(ship)
	var radius := session.craft_radius(ship)
	var r := ship.state.radius()
	var altitude := r-radius
	var elapsed: float = ship.state.epoch-float(n.phase_start)
	var orbit := OrbitalMechanics.elements(ship.state,mu)
	if orbit.periapsis > radius+float(n.target_altitude)-1500 and orbit.apoapsis < radius+float(n.target_altitude)+3000:
		n.phase = "MARS_ORBIT"
		session.message = "Mars ascent complete / real low orbit. Orbital tanker refueling and Earth transfer are available."
		return {"throttle":0.0,"direction":Vector3.ZERO}
	if ship.fuel <= 100000: return {"error":"Mars ascent stopped at the protected 100 t reserve."}
	if r < float(n.launch_radius)-2 or elapsed > 1800: return {"error":"Ascent failed to establish a safe orbit."}
	var radial := Vector3(ship.state.x,ship.state.y,ship.state.z).normalized()
	var v := Vector3(ship.state.vx,ship.state.vy,ship.state.vz)
	# Follow the actual inclined orbital plane, not a line of constant latitude.
	var tangent := (v-radial*v.dot(radial)).normalized()
	var vr := v.dot(radial); var vt := v.dot(tangent)
	if ship.thrust() < 1: return {"error":"Ascent requires an available engine."}
	var maximum := ship.thrust()/ship.mass()
	var goal := clampf((float(n.target_altitude)-altitude)*0.015,-150,500)
	var radial_accel := mu/(r*r)-vt*vt/r+(goal-vr)*0.04
	var tangent_accel := clampf((sqrt(mu/r)-vt)*0.08,-maximum,maximum)
	var acceleration := radial*radial_accel+tangent*tangent_accel
	if elapsed < 10: acceleration = radial*maximum
	return {"throttle":clampf(acceleration.length()/maximum,0,1),"direction":acceleration.normalized()}
static func drag(ship: OrbitalCraft) -> Vector3:
	var velocity := SurfaceDescent.air_velocity(ship)
	var density := CelestialBodies.density(ship.center,ship.state.radius()-CelestialBodies.radius(ship.center))
	return -velocity.normalized()*0.5*density*velocity.length_squared()*63.6*0.35

static func hold_ground(ship: OrbitalCraft, dt: float) -> bool:
	if not active(ship) or not ship.navigation.get("held_on_ground",false): return false
	var radial := Vector3(ship.state.x,ship.state.y,ship.state.z).normalized()
	var weight := ship.mass()*CelestialBodies.gravity(ship.center,ship.state.radius()-CelestialBodies.radius(ship.center))
	if ship.thrust()*ship.throttle*Basis(ship.orientation).y.dot(radial) > weight*1.05:
		ship.navigation.held_on_ground = false
		ship.navigation.phase_start = ship.state.epoch
		return false
	# A rotating ground constraint supports the craft while its metered engines spool up.
	var frame := SurfaceFrame.new()
	frame.body_radius = ship.navigation.launch_radius
	frame.rotation_rate = CelestialBodies.rotation(ship.center)
	frame.latitude = ship.navigation.pad_latitude
	frame.longitude = ship.navigation.pad_longitude
	ship.state = frame.to_inertial(Vector3.ZERO,Vector3.ZERO,ship.state.epoch+dt)
	return true
