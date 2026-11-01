class_name RendezvousPlan
extends RefCounted
## Four-burn phasing plan for near-circular, coplanar planetary orbits.
## Planning impulses are estimates; flight must execute finite burns and remeasure each event.
static func build(active: OrbitalState, target: OrbitalState, mu: float, radius: float, mass: float, isp: float) -> Dictionary:
	var a := OrbitalMechanics.elements(active,mu)
	var b := OrbitalMechanics.elements(target,mu)
	if a.is_empty() or b.is_empty() or a.eccentricity > 0.01 or b.eccentricity > 0.01: return {}
	if normal(active).dot(normal(target)) < cos(0.001): return {}
	var r1 := active.radius()
	var r2 := target.radius()
	var phase := phase_angle(active,target)
	var rp := minf(r1,r2)-60000 if phase >= 0 else maxf(r1,r2)+60000
	rp = maxf(radius+140000,rp)
	if minf(r1,r2) < radius+140000: return {}
	var a1 := (r1+rp)*0.5
	var a2 := (r2+rp)*0.5
	var first_time := PI*sqrt(a1*a1*a1/mu)
	var second_time := PI*sqrt(a2*a2*a2/mu)
	var n_target := sqrt(mu/(r2*r2*r2))
	var n_phase := sqrt(mu/(rp*rp*rp))
	var rate := n_phase-n_target
	if absf(rate) < 1e-10: return {}
	var after_first := phase+n_target*first_time-PI
	var required_phase := PI-n_target*second_time
	var phase_distance := fposmod(after_first-required_phase,TAU) if rate > 0 else -fposmod(required_phase-after_first,TAU)
	var wait := phase_distance/rate
	var burns := PackedFloat64Array([
		sqrt(mu*(2/r1-1/a1))-sqrt(mu/r1),
		sqrt(mu/rp)-sqrt(mu*(2/rp-1/a1)),
		sqrt(mu*(2/rp-1/a2))-sqrt(mu/rp),
		sqrt(mu/r2)-sqrt(mu*(2/r2-1/a2))])
	var total := 0.0
	for burn in burns: total += absf(burn)
	return {"phasing_radius":rp,"first_coast":first_time,"phasing_coast":wait,"second_coast":second_time,"duration":first_time+wait+second_time,"burns":burns,"delta_v":total,"fuel":mass*(1-exp(-total/(isp*9.80665)))}

static func normal(state: OrbitalState) -> Vector3:
	return Vector3(state.y*state.vz-state.z*state.vy,state.z*state.vx-state.x*state.vz,state.x*state.vy-state.y*state.vx).normalized()

static func phase_angle(active: OrbitalState, target: OrbitalState) -> float:
	var a := Vector3(active.x,active.y,active.z).normalized()
	var b := Vector3(target.x,target.y,target.z).normalized()
	return atan2(normal(active).dot(a.cross(b)),a.dot(b))
