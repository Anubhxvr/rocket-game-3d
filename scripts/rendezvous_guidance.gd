class_name RendezvousGuidance
extends RefCounted
## Finite-burn phasing; no position/velocity assignments or capture shortcuts.
static func start(ship: OrbitalCraft, target: OrbitalCraft, epoch: float, mu: float, radius: float) -> String:
	var plan := RendezvousPlan.build(ship.state,target.state,mu,radius,ship.mass(),ship.isp)
	if plan.is_empty(): return "Rendezvous requires near-circular, coplanar orbits above 140 km."
	if ship.fuel-100000 < plan.fuel*1.5+8000: return "Insufficient maneuver propellant above the 100 t landing reserve."
	var destination := OrbitalMechanics.elements(target.state,mu)
	ship.maneuver = {"phase":"TRANSFER_FIRST_BURN","phase_start":epoch,"deadline":epoch,"r_start":ship.state.radius(),"r_phase":plan.phasing_radius,"r_target":destination.semimajor,"reserve":100000.0}
	return ""

static func _tangent(state: OrbitalState) -> Vector3:
	var radial := Vector3(state.x,state.y,state.z).normalized()
	var normal := Vector3(state.y*state.vz-state.z*state.vy,state.z*state.vx-state.x*state.vz,state.x*state.vy-state.y*state.vx).normalized()
	return normal.cross(radial).normalized()

static func _time_to_apsis(state: OrbitalState, mu: float, apoapsis: bool) -> float:
	var e := OrbitalMechanics.elements(state,mu)
	if e.eccentricity < 1e-7: return e.period*0.5
	var eccentric := acos(clampf((1-state.radius()/e.semimajor)/e.eccentricity,-1,1))
	if state.radial_speed() < 0: eccentric = TAU-eccentric
	var mean: float = eccentric-e.eccentricity*sin(eccentric)
	return fposmod((PI if apoapsis else TAU)-mean,TAU)/sqrt(mu/pow(e.semimajor,3))

static func _coast(ship: OrbitalCraft, phase: String, duration: float, epoch: float) -> void:
	ship.maneuver.phase = phase
	ship.maneuver.phase_start = epoch
	ship.maneuver.deadline = epoch+maxf(0,duration)

static func remaining(ship: OrbitalCraft, epoch: float) -> float:
	return maxf(0,float(ship.maneuver.get("deadline",epoch))-epoch)

static func can_warp(ship: OrbitalCraft, epoch: float) -> bool:
	return not ship.maneuver.is_empty() and str(ship.maneuver.phase).ends_with("COAST") and remaining(ship,epoch) > 90

static func command(ship: OrbitalCraft, target: OrbitalCraft, epoch: float, mu: float, radius: float) -> Dictionary:
	if ship.maneuver.is_empty():
		var error := start(ship,target,epoch,mu,radius)
		if error != "": return {"error":error}
	var m := ship.maneuver
	var orbit := OrbitalMechanics.elements(ship.state,mu)
	var destination := OrbitalMechanics.elements(target.state,mu)
	if absf(destination.semimajor-float(m.r_target)) > 10000: return {"error":"Target orbit changed. Recompute the rendezvous."}
	if ship.fuel < float(m.reserve): return {"error":"Rendezvous stopped at landing reserve."}
	if orbit.periapsis < radius+120000: return {"error":"Rendezvous stopped: trajectory intersects the atmosphere."}
	var phase: String = m.phase
	if phase.ends_with("COAST"):
		var eta := remaining(ship,epoch)
		if eta > 0.00001:
			var pointing := Vector3.ZERO
			if eta < 90.01:
				var future := ship.state.copy()
				OrbitalMechanics.coast(future,eta,mu)
				var sign := -1 if (phase == "FIRST_TRANSFER_COAST" and m.r_phase < m.r_start) or (phase != "FIRST_TRANSFER_COAST" and m.r_target < m.r_phase) else 1
				pointing = _tangent(future)*sign
			return {"throttle":0.0,"direction":pointing}
		m.phase_start = epoch
		if phase == "FIRST_TRANSFER_COAST": m.phase = "CIRCULARIZE_PHASE_BURN"
		elif phase == "PHASING_COAST": m.phase = "TRANSFER_TARGET_BURN"
		elif phase == "TARGET_TRANSFER_COAST": m.phase = "CIRCULARIZE_TARGET_BURN"
		phase = m.phase
	if epoch-float(m.phase_start) > 600: return {"error":"Rendezvous burn did not converge. Check engine availability."}
	if ship.thrust() < 1: return {"error":"Rendezvous requires available engines."}
	var r := ship.state.radius()
	var tangent := _tangent(ship.state)
	var velocity := Vector3(ship.state.vx,ship.state.vy,ship.state.vz)
	var vt := velocity.dot(tangent)
	var speed := sqrt(mu/r)
	if phase == "TRANSFER_FIRST_BURN":
		var a: float = (m.r_start+m.r_phase)*0.5
		speed = sqrt(maxf(0,mu*(2/r-1/a)))
		var apsis: float = orbit.periapsis if m.r_phase < m.r_start else orbit.apoapsis
		if absf(apsis-float(m.r_phase)) < 400:
			_coast(ship,"FIRST_TRANSFER_COAST",_time_to_apsis(ship.state,mu,m.r_phase > m.r_start),epoch)
			return {"throttle":0.0,"direction":Vector3.ZERO}
	elif phase == "CIRCULARIZE_PHASE_BURN":
		if absf(vt-speed) < 0.04 and orbit.eccentricity < 0.0005:
			m.r_phase = orbit.semimajor
			var first_phase := wrapf(atan2(target.state.y,target.state.x)-atan2(ship.state.y,ship.state.x),-PI,PI)
			var a: float = (m.r_phase+m.r_target)*0.5
			var transfer_time := PI*sqrt(a*a*a/mu)
			var nt := sqrt(mu/pow(float(m.r_target),3))
			var np := sqrt(mu/pow(float(m.r_phase),3))
			var needed := PI-nt*transfer_time
			var distance := fposmod(first_phase-needed,TAU) if np > nt else -fposmod(needed-first_phase,TAU)
			_coast(ship,"PHASING_COAST",distance/(np-nt),epoch)
			return {"throttle":0.0,"direction":Vector3.ZERO}
	elif phase == "TRANSFER_TARGET_BURN":
		var a: float = (m.r_phase+m.r_target)*0.5
		speed = sqrt(maxf(0,mu*(2/r-1/a)))
		var apsis: float = orbit.apoapsis if m.r_target > m.r_phase else orbit.periapsis
		if absf(apsis-float(m.r_target)) < 400:
			_coast(ship,"TARGET_TRANSFER_COAST",_time_to_apsis(ship.state,mu,m.r_target > m.r_phase),epoch)
			return {"throttle":0.0,"direction":Vector3.ZERO}
	elif phase == "CIRCULARIZE_TARGET_BURN":
		if absf(vt-speed) < 0.04 and orbit.eccentricity < 0.0005:
			var offset := target.state.relative_position(ship.state)
			if offset.length() > 15000: return {"error":"Phasing ended outside proximity range; replan from the current orbit."}
			ship.maneuver.clear()
			return {"proximity":true}
	var error := speed-vt
	return {"throttle":minf(0.08,absf(error)*0.8/(ship.thrust()/ship.mass())),"direction":tangent*(1 if error >= 0 else -1)}
