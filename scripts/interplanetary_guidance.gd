class_name InterplanetaryGuidance
extends RefCounted
## Patched-conic navigation commands. All velocity changes use metered session engines.
const RESERVE := 100000.0
const ALIGN_TIME := 120.0

static func velocity_for_asymptote(state: OrbitalState, excess: Vector3, mu: float) -> Vector3:
	var radial := Vector3(state.x,state.y,state.z).normalized()
	var normal := radial.cross(excess).normalized()
	# Select prograde motion; the escape direction itself can leave the initial orbital plane.
	var h := Vector3(state.y*state.vz-state.z*state.vy,state.z*state.vx-state.x*state.vz,state.x*state.vy-state.y*state.vx)
	if normal.dot(h) < 0: normal = -normal
	var tangent := normal.cross(radial).normalized()
	var delta := fposmod(atan2(excess.dot(tangent),excess.dot(radial)),TAU)
	var speed := sqrt(excess.length_squared()+2*mu/state.radius())
	var low := -PI/2+0.000001
	var high := PI/2-0.000001
	for i in 55:
		var gamma := (low+high)*0.5
		var vr := speed*sin(gamma)
		var vt := speed*cos(gamma)
		var er := state.radius()*vt*vt/mu-1
		var et := -state.radius()*vr*vt/mu
		var eccentricity := sqrt(er*er+et*et)
		var angle := acos(clampf(-1/eccentricity,-1,1))-atan2(-et,er)
		if angle > delta: low = gamma
		else: high = gamma
	var gamma := (low+high)*0.5
	return speed*(radial*sin(gamma)+tangent*cos(gamma))

static func _departure_geometry(session: OrbitalSession, ship: OrbitalCraft, plan: Dictionary, samples: int = 360) -> Dictionary:
	var orbit := OrbitalMechanics.elements(ship.state,session.craft_mu(ship))
	var best := INF
	var burn_epoch := 0.0
	var excess := Vector3.ZERO
	var arrival: float = plan.departure_epoch+plan.duration
	# Search one parking orbit after the window opens; evaluate the actual burn geometry.
	for i in samples:
		var event: float = maxf(session.epoch+ALIGN_TIME+60,plan.departure_epoch)+orbit.period*i/float(samples)
		var future := ship.state.copy()
		if not OrbitalMechanics.coast(future,event-session.epoch,session.craft_mu(ship)): continue
		var candidate: Dictionary = session.navigator.transfer_between(ship.center,plan.get("target","Mars"),event,arrival-event,future.radius())
		if candidate.is_empty(): continue
		var earth: OrbitalState = candidate.origin
		var vinf := Vector3(candidate.solution.departure[0]-earth.vx,candidate.solution.departure[1]-earth.vy,candidate.solution.departure[2]-earth.vz)
		var desired := velocity_for_asymptote(future,vinf,session.craft_mu(ship))
		var dv := (desired-Vector3(future.vx,future.vy,future.vz)).length()
		if dv < best:
			best = dv; burn_epoch = event; excess = vinf
	if not is_finite(best): return {}
	return {"dv":best,"epoch":burn_epoch,"excess":excess,"arrival":arrival}

static func _geometry_fuel(ship: OrbitalCraft, reserve: float, injection: float, capture: float) -> float:
	return (ship.dry_mass+reserve)*exp((injection+capture+200)/(ship.isp*9.80665))-ship.dry_mass+15000

static func plan_transfer(session: OrbitalSession, ship: OrbitalCraft, destination: String) -> Dictionary:
	if ship.center not in ["Earth","Mars"] or destination not in ["Earth","Mars"] or destination == ship.center or ship.state == null: return {}
	# A loaded supplier may need a later synodic opportunity. Keep the common
	# search short, extending only when every surveyed plan exceeds actual fuel.
	var best := {}
	for horizon in [800,1600,3200]:
		var candidate := _plan_transfer_horizon(session,ship,destination,horizon)
		if candidate.is_empty(): continue
		if best.is_empty() or candidate.guided_fuel < best.guided_fuel: best = candidate
		if best.guided_fuel <= ship.fuel: return best
	return best

static func _plan_transfer_horizon(session: OrbitalSession, ship: OrbitalCraft, destination: String, horizon: int) -> Dictionary:
	var reserve := 50000.0 if destination == "Earth" else RESERVE
	var mu := session.craft_mu(ship)
	var radius := ship.state.radius()
	var normal := Vector3(ship.state.x,ship.state.y,ship.state.z).cross(Vector3(ship.state.vx,ship.state.vy,ship.state.vz)).normalized()
	var candidates: Array[Dictionary] = []
	for wait_days in range(0,horizon+1,20):
		for flight_days in range(180,301,20):
			var candidate := session.navigator.transfer_between(ship.center,destination,session.epoch+wait_days*86400,flight_days*86400,radius)
			if candidate.is_empty(): continue
			var origin: OrbitalState = candidate.origin
			var excess := Vector3(candidate.solution.departure[0]-origin.vx,candidate.solution.departure[1]-origin.vy,candidate.solution.departure[2]-origin.vz)
			var escape := sqrt(excess.length_squared()+2*mu/radius)
			var circular := sqrt(mu/radius)
			# An inclined outgoing asymptote requires a combined escape/plane-change burn.
			# Rank cheaply first, then survey actual parking-orbit geometry for a bounded shortlist.
			var tilt := asin(clampf(absf(normal.dot(excess.normalized())),0,1))
			candidate.geometry_score = sqrt(maxf(0,escape*escape+circular*circular-2*escape*circular*cos(tilt)))+candidate.capture_dv
			candidate.required_fuel = (ship.dry_mass+reserve)*exp(candidate.total_dv/(ship.isp*9.80665))-ship.dry_mass
			candidate.wait_days = wait_days
			candidates.append(candidate)
	candidates.sort_custom(func(a,b): return a.geometry_score < b.geometry_score)
	var best := {}
	for candidate in candidates.slice(0,8):
		var geometry := _departure_geometry(session,ship,candidate,72)
		if geometry.is_empty(): continue
		candidate.guided_fuel = maxf(candidate.required_fuel*1.12,_geometry_fuel(ship,reserve,geometry.dv,candidate.capture_dv))
		if best.is_empty() or candidate.guided_fuel < best.guided_fuel: best = candidate
	if not best.is_empty():
		var geometry := _departure_geometry(session,ship,best)
		best.guided_fuel = maxf(best.required_fuel*1.12,_geometry_fuel(ship,reserve,geometry.dv,best.capture_dv))
	return best

static func start(session: OrbitalSession, ship: OrbitalCraft, plan: Dictionary) -> String:
	if ship.center not in ["Earth","Mars"] or ship.status != "FLYING" or ship.docked_to or ship.id in session.external_ids: return "Depart from a free-flying planetary orbit."
	var orbit := OrbitalMechanics.elements(ship.state,session.craft_mu(ship))
	if orbit.periapsis < session.craft_radius(ship)+140000 or orbit.eccentricity > 0.02: return "Departure requires a near-circular planetary orbit above 140 km."
	var reserve := 50000.0 if plan.get("target","Mars") == "Earth" else RESERVE
	if plan.is_empty() or ship.fuel < plan.required_fuel*1.12: return "Refuel before departure: allow 12% maneuver margin above the transfer estimate."
	var geometry := _departure_geometry(session,ship,plan)
	if geometry.is_empty(): return "No safe departure geometry found."
	var required := _geometry_fuel(ship,reserve,geometry.dv,plan.capture_dv)
	if ship.fuel < required: return "Departure geometry needs %.1f t propellant including capture, steering and reserve." % (required/1000)
	if ship.thrust() < 1: return "Enable engines before arming departure."
	ship.navigation = {"phase":"DEPARTURE_COAST","deadline":float(geometry.epoch)-60,"arrival":geometry.arrival,"phase_start":session.epoch,"excess":[geometry.excess.x,geometry.excess.y,geometry.excess.z],"reserve":reserve,"source":ship.center,"destination":plan.get("target","Mars"),"corrections":0}
	ship.maneuver.clear()
	ship.autopilot = true
	ship.throttle_target = 0
	ship.rotation_input = Vector3.ZERO
	ship.translation_input = Vector3.ZERO
	return ""

static func can_warp(ship: OrbitalCraft, epoch: float) -> bool:
	return not ship.navigation.is_empty() and str(ship.navigation.phase).ends_with("COAST") and float(ship.navigation.deadline)-epoch > ALIGN_TIME

static func command(ship: OrbitalCraft, session: OrbitalSession) -> Dictionary:
	if PlanetAscent.active(ship): return PlanetAscent.command(ship,session)
	if SurfaceDescent.active(ship): return SurfaceDescent.command(ship,session)
	var n := ship.navigation
	var phase: String = n.phase
	var now := ship.state.epoch
	var velocity := Vector3(ship.state.vx,ship.state.vy,ship.state.vz)
	if phase.ends_with("BURN") and ship.thrust() < 1: return {"error":"Navigation requires an available engine."}
	if phase == "CAPTURE_COAST" and OrbitalMechanics.elements(ship.state,session.craft_mu(ship)).periapsis < session.craft_radius(ship)+120000:
		n.phase = "APPROACH_BURN"; n.phase_start = now; phase = n.phase
	if phase == "APPROACH_BURN":
		var mu := session.craft_mu(ship)
		var radius := session.craft_radius(ship)
		var orbit := OrbitalMechanics.elements(ship.state,mu)
		var rp := radius+220000
		if absf(orbit.periapsis-rp) < 500:
			_plan_capture(ship,session)
			return {"throttle":0.0,"direction":Vector3.ZERO}
		if now-float(n.phase_start) > 600: return {"error":"Arrival periapsis correction failed. Check engine availability."}
		var radial := Vector3(ship.state.x,ship.state.y,ship.state.z).normalized()
		var tangent := (velocity-radial*ship.state.radial_speed()).normalized()
		var h := sqrt(maxf(0,2*mu*rp+2*float(orbit.energy)*rp*rp))
		var vt := h/ship.state.radius()
		var vr := -sqrt(maxf(0,velocity.length_squared()-vt*vt))
		return _burn(ship,radial*vr+tangent*vt-velocity)
	if phase in ["MARS_ORBIT","EARTH_ORBIT"]: return {"throttle":0.0,"direction":Vector3.ZERO}
	if ship.fuel < float(n.reserve): return {"error":"Navigation stopped at the %.0f t landing reserve." % (float(n.reserve)/1000)}
	if phase.ends_with("COAST"):
		var remaining: float = float(n.deadline)-now
		if remaining > 0.00001:
			var pointing := Vector3.ZERO
			if phase == "DEPARTURE_COAST" and remaining <= ALIGN_TIME:
				var future := ship.state.copy()
				OrbitalMechanics.coast(future,remaining,session.craft_mu(ship))
				pointing = (velocity_for_asymptote(future,Vector3(n.excess[0],n.excess[1],n.excess[2]),session.craft_mu(ship))-Vector3(future.vx,future.vy,future.vz)).normalized()
			elif phase == "CAPTURE_COAST" and remaining <= ALIGN_TIME:
				var future := ship.state.copy()
				var mu := session.craft_mu(ship)
				OrbitalMechanics.coast(future,remaining,mu)
				var radial := Vector3(future.x,future.y,future.z).normalized()
				var v := Vector3(future.vx,future.vy,future.vz)
				var circular := (v-radial*future.radial_speed()).normalized()*sqrt(mu/future.radius())
				pointing = (circular-v).normalized()
			return {"throttle":0.0,"direction":pointing}
		if phase == "DEPARTURE_COAST": n.phase = "DEPARTURE_BURN"
		elif phase == "SOLAR_COAST": return _correction(ship,session)
		elif phase == "CAPTURE_COAST": n.phase = "CAPTURE_BURN"
		elif phase == "ESCAPE_COAST": return {"throttle":0.0,"direction":Vector3.ZERO}
		n.phase_start = now
		phase = n.phase
	if phase == "DEPARTURE_BURN":
		var desired := velocity_for_asymptote(ship.state,Vector3(n.excess[0],n.excess[1],n.excess[2]),session.craft_mu(ship))
		var error := desired-velocity
		if error.length() < 0.2:
			n.phase = "ESCAPE_COAST"; n.deadline = float(n.arrival)
			return {"throttle":0.0,"direction":Vector3.ZERO}
		if now-float(n.phase_start) > 1800: return {"error":"Departure burn failed to converge. Check engines and steering."}
		return _burn(ship,error)
	if phase == "CORRECTION_BURN":
		var desired := Vector3(n.velocity[0],n.velocity[1],n.velocity[2])
		# Recompute Lambert each second of the finite burn as the start point moves.
		if now-float(n.get("last_solution",-1000)) > 1:
			var result := _solar_velocity(ship,session)
			if result.is_empty(): return {"error":"Unable to solve the remaining Mars intercept."}
			n.velocity = Array(result); n.last_solution = now
			desired = Vector3(result[0],result[1],result[2])
		var error := desired-velocity
		if error.length() < 0.08:
			n.corrections = int(n.corrections)+1
			n.phase = "SOLAR_COAST"
			n.deadline = minf(float(n.arrival)-3*86400,now+30*86400)
			# Once near encounter, coast into the event gate rather than repeated same-time burns.
			if float(n.deadline) <= now+ALIGN_TIME: n.deadline = float(n.arrival)+86400
			return {"throttle":0.0,"direction":Vector3.ZERO}
		if now-float(n.phase_start) > 3600: return {"error":"Midcourse burn failed to converge."}
		return _burn(ship,error)
	if phase == "CAPTURE_BURN":
		var mu := session.craft_mu(ship)
		var elements := OrbitalMechanics.elements(ship.state,mu)
		if elements.energy < 0 and elements.eccentricity < 0.0006 and elements.apoapsis < session.craft_radius(ship)+500000 and elements.periapsis > session.craft_radius(ship)+100000:
			n.phase = "MARS_ORBIT" if ship.center == "Mars" else "EARTH_ORBIT"
			session.message = "%s orbit achieved. Surface descent is available." % ship.center
			return {"throttle":0.0,"direction":Vector3.ZERO}
		var radial := Vector3(ship.state.x,ship.state.y,ship.state.z).normalized()
		var tangent := (velocity-radial*ship.state.radial_speed()).normalized()
		var desired := tangent*sqrt(mu/ship.state.radius())
		return _burn(ship,desired-velocity)
	return {"throttle":0.0,"direction":Vector3.ZERO}

static func _burn(ship: OrbitalCraft, error: Vector3) -> Dictionary:
	return {"throttle":minf(1.0,error.length()*0.5/maxf(0.01,ship.thrust()/ship.mass())),"direction":error.normalized()}

static func _solar_velocity(ship: OrbitalCraft, session: OrbitalSession) -> PackedFloat64Array:
	var n := ship.navigation
	var mars: OrbitalState = session.navigator.state_at(n.destination,n.arrival)
	if not mars: return PackedFloat64Array()
	var goal := PackedFloat64Array([mars.x,mars.y,mars.z])
	var duration: float = float(n.arrival)-ship.state.epoch
	var guess := PackedFloat64Array([ship.state.vx,ship.state.vy,ship.state.vz])
	var result := OrbitalTargeting.intercept(ship.state,goal,duration,CelestialBodies.SUN_MU,guess)
	if result.is_empty(): return PackedFloat64Array()
	var vinf := Vector3(result.arrival[0]-mars.vx,result.arrival[1]-mars.vy,result.arrival[2]-mars.vz)
	var direction := vinf.normalized()
	var lateral := direction.cross(Vector3(0,0,1)).normalized()
	var rp := CelestialBodies.radius(n.destination)+220000
	var impact := rp*sqrt(1+2*CelestialBodies.mu(n.destination)/(rp*vinf.length_squared()))
	# B-plane aim point produces a non-impacting hyperbolic periapsis after Mars SOI entry.
	var aim := PackedFloat64Array([mars.x+lateral.x*impact,mars.y+lateral.y*impact,mars.z+lateral.z*impact])
	result = OrbitalTargeting.intercept(ship.state,aim,duration,CelestialBodies.SUN_MU,result.departure)
	return result.departure if not result.is_empty() else PackedFloat64Array()

static func _correction(ship: OrbitalCraft, session: OrbitalSession) -> Dictionary:
	var velocity := _solar_velocity(ship,session)
	if velocity.is_empty(): return {"error":"No solar intercept solution at the current date."}
	ship.navigation.phase = "CORRECTION_BURN"
	ship.navigation.phase_start = ship.state.epoch
	ship.navigation.velocity = Array(velocity)
	ship.navigation.last_solution = ship.state.epoch
	return {"throttle":0.0,"direction":Vector3.ZERO}

static func entered_center(ship: OrbitalCraft, session: OrbitalSession) -> void:
	if ship.navigation.is_empty(): return
	var n := ship.navigation
	if ship.center == "Sun":
		n.phase = "SOLAR_COAST"; n.deadline = ship.state.epoch+ALIGN_TIME+1
	elif ship.center == n.destination:
		n.phase = "APPROACH_BURN"
		n.phase_start = ship.state.epoch

static func _plan_capture(ship: OrbitalCraft, session: OrbitalSession) -> void:
	var n := ship.navigation
	# Numerically find periapsis in the destination conic; align and burn ahead of it.
	var low := 0.0
	var high := 10*86400.0
	for i in 50:
		var middle := (low+high)*0.5
		var trial := ship.state.copy()
		OrbitalMechanics.coast(trial,middle,session.craft_mu(ship))
		if trial.radial_speed() < 0: low = middle
		else: high = middle
	n.phase = "CAPTURE_COAST"
	n.deadline = ship.state.epoch+maxf(0,(low+high)*0.5-100)
