class_name OrbitalMechanics
extends RefCounted
## Two-body propagation. No render vectors, transforms, time scale or local Jolt forces.
const EARTH_MU := 3.986004418e14
const EARTH_RADIUS := 6371000.0
const MARS_MU := 4.282837e13
const MARS_RADIUS := 3389500.0

static func elements(state: OrbitalState, mu: float) -> Dictionary:
	var r := state.radius()
	if r < 1 or mu <= 0: return {}
	var h_x := state.y*state.vz - state.z*state.vy
	var h_y := state.z*state.vx - state.x*state.vz
	var h_z := state.x*state.vy - state.y*state.vx
	var h2 := h_x*h_x + h_y*h_y + h_z*h_z
	var v2 := state.vx*state.vx + state.vy*state.vy + state.vz*state.vz
	var rv := state.x*state.vx + state.y*state.vy + state.z*state.vz
	var ex := ((v2 - mu/r)*state.x - rv*state.vx) / mu
	var ey := ((v2 - mu/r)*state.y - rv*state.vy) / mu
	var ez := ((v2 - mu/r)*state.z - rv*state.vz) / mu
	var eccentricity := sqrt(ex*ex + ey*ey + ez*ez)
	var energy := 0.5*v2 - mu/r
	var a := -mu/(2*energy) if absf(energy) > 1e-12 else INF
	var p := h2 / mu
	return {"energy": energy, "angular_momentum": sqrt(h2), "eccentricity": eccentricity, "semimajor": a,
		"periapsis": p/(1+eccentricity), "apoapsis": a*(1+eccentricity) if energy < 0 else INF,
		"period": TAU*sqrt(a*a*a/mu) if energy < 0 else INF}

static func _stumpff(z: float) -> Array[float]:
	if absf(z) < 1e-5:
		return [0.5-z/24+z*z/720-z*z*z/40320, 1.0/6-z/120+z*z/5040-z*z*z/362880]
	if z > 0:
		var root := sqrt(z)
		return [(1-cos(root))/z, (root-sin(root))/(root*root*root)]
	var root := sqrt(-z)
	if root > 300: return [INF,INF]
	return [(cosh(root)-1)/(-z), (sinh(root)-root)/(root*root*root)]

static func _universal_equation(chi: float, alpha: float, r0: float, radial_term: float, sqrt_mu: float, dt: float) -> Array[float]:
	var cs := _stumpff(alpha*chi*chi)
	if not is_finite(cs[0]): return [INF if chi >= 0 else -INF, INF]
	var f := radial_term*chi*chi*cs[0] + (1-alpha*r0)*chi*chi*chi*cs[1] + r0*chi - sqrt_mu*dt
	var derivative := radial_term*chi*(1-alpha*chi*chi*cs[1]) + (1-alpha*r0)*chi*chi*cs[0] + r0
	return [f,derivative]

static func coast(state: OrbitalState, duration: float, mu: float) -> bool:
	if mu <= 0 or not is_finite(duration) or state.radius() < 1: return false
	if duration == 0: return true
	var r0 := state.radius()
	var v2 := state.vx*state.vx + state.vy*state.vy + state.vz*state.vz
	var sqrt_mu := sqrt(mu)
	var alpha := 2/r0 - v2/mu
	var dt := duration
	# Reduce whole periods for bounded orbits; a multi-month warp stays well conditioned.
	if alpha > 0:
		var period := TAU / sqrt(mu*alpha*alpha*alpha)
		dt = fmod(dt, period)
	var radial_term := (state.x*state.vx + state.y*state.vy + state.z*state.vz) / sqrt_mu
	var bound := maxf(1.0, sqrt_mu*absf(dt)/r0)
	var low := 0.0
	var high := bound
	if dt < 0: low = -bound; high = 0
	for i in 80:
		var edge := high if dt >= 0 else low
		var value := _universal_equation(edge,alpha,r0,radial_term,sqrt_mu,dt)[0]
		if (dt >= 0 and value >= 0) or (dt < 0 and value <= 0): break
		if dt >= 0: high *= 2
		else: low *= 2
	var chi := (low+high)*0.5
	var converged := false
	for i in 100:
		var fd := _universal_equation(chi,alpha,r0,radial_term,sqrt_mu,dt)
		if not is_finite(fd[0]):
			if dt >= 0: high = chi
			else: low = chi
			chi = (low+high)*0.5
			continue
		if absf(fd[0])/maxf(1.0,sqrt_mu) < 1e-8:
			converged = true
			break
		if fd[0] > 0: high = chi
		else: low = chi
		var candidate := chi - fd[0]/maxf(1.0,fd[1])
		chi = candidate if candidate > low and candidate < high else (low+high)*0.5
		if high-low < 1e-10:
			converged = true
			break
	if not converged: return false
	var cs := _stumpff(alpha*chi*chi)
	var f := 1-chi*chi/r0*cs[0]
	var g := dt-chi*chi*chi/sqrt_mu*cs[1]
	var nx := f*state.x + g*state.vx
	var ny := f*state.y + g*state.vy
	var nz := f*state.z + g*state.vz
	var r := sqrt(nx*nx+ny*ny+nz*nz)
	if r < 1 or not is_finite(r): return false
	var fdot := sqrt_mu/(r*r0)*(alpha*chi*chi*chi*cs[1]-chi)
	var gdot := 1-chi*chi/r*cs[0]
	state.vx = fdot*state.x + gdot*state.vx
	state.vy = fdot*state.y + gdot*state.vy
	state.vz = fdot*state.z + gdot*state.vz
	state.x = nx; state.y = ny; state.z = nz
	state.epoch += duration
	return true

static func powered_step(state: OrbitalState, dt: float, mu: float, acceleration: PackedFloat64Array) -> void:
	# Kick-drift-kick: exact gravity coast between thrust kicks, fixed real burn cadence.
	state.vx += acceleration[0]*dt*0.5
	state.vy += acceleration[1]*dt*0.5
	state.vz += acceleration[2]*dt*0.5
	coast(state, dt, mu)
	state.vx += acceleration[0]*dt*0.5
	state.vy += acceleration[1]*dt*0.5
	state.vz += acceleration[2]*dt*0.5

static func hohmann(mu: float, r1: float, r2: float) -> Dictionary:
	if mu <= 0 or r1 <= 0 or r2 <= 0: return {}
	var a := (r1+r2)*0.5
	return {"departure_dv": sqrt(mu/r1)*(sqrt(2*r2/(r1+r2))-1),
		"arrival_dv": sqrt(mu/r2)*(1-sqrt(2*r1/(r1+r2))), "duration": PI*sqrt(a*a*a/mu)}

static func _lambert_time(z: float, a: float, radius_sum: float, mu: float) -> Dictionary:
	var cs := _stumpff(z)
	if cs[0] <= 0 or not is_finite(cs[0]): return {}
	var y := radius_sum+a*(z*cs[1]-1)/sqrt(cs[0])
	if y <= 0: return {}
	var duration := (pow(y/cs[0],1.5)*cs[1]+a*sqrt(y))/sqrt(mu)
	return {"time":duration,"y":y} if is_finite(duration) and duration >= 0 else {}

static func lambert(r1: PackedFloat64Array, r2: PackedFloat64Array, duration: float, mu: float, prograde: bool = true) -> Dictionary:
	## Zero-revolution universal-variable intercept; all vector arithmetic remains double.
	## Collinear endpoints are explicitly rejected because their orbital plane is ambiguous.
	if r1.size() != 3 or r2.size() != 3 or duration <= 0 or mu <= 0: return {}
	var n1 := sqrt(r1[0]*r1[0]+r1[1]*r1[1]+r1[2]*r1[2])
	var n2 := sqrt(r2[0]*r2[0]+r2[1]*r2[1]+r2[2]*r2[2])
	if n1 < 1 or n2 < 1: return {}
	var cosine := clampf((r1[0]*r2[0]+r1[1]*r2[1]+r1[2]*r2[2])/(n1*n2),-1,1)
	if absf(cosine) > 1-1e-12: return {}
	var cross_z := r1[0]*r2[1]-r1[1]*r2[0]
	var a := sqrt(n1*n2*(1+cosine))
	if (prograde and cross_z < 0) or (not prograde and cross_z >= 0): a = -a
	var low := -4*PI*PI
	var high := 4*PI*PI-1e-7
	# Expand the hyperbolic bracket when an unusually short intercept requires it.
	for i in 20:
		var edge := _lambert_time(low,a,n1+n2,mu)
		if edge.is_empty() or edge.time < duration: break
		low *= 2
	var result := {}
	var z := 0.0
	for i in 160:
		z = (low+high)*0.5
		result = _lambert_time(z,a,n1+n2,mu)
		if result.is_empty():
			low = z
			continue
		if absf(result.time-duration) <= maxf(1e-8,duration*1e-13): break
		if result.time < duration: low = z
		else: high = z
	if result.is_empty() or absf(result.time-duration) > maxf(1e-5,duration*1e-10): return {}
	var f: float = 1-result.y/n1
	var g: float = a*sqrt(result.y/mu)
	var gdot: float = 1-result.y/n2
	if absf(g) < 1e-12: return {}
	var departure := PackedFloat64Array()
	var arrival := PackedFloat64Array()
	for i in 3:
		departure.append((r2[i]-f*r1[i])/g)
		arrival.append((gdot*r2[i]-r1[i])/g)
	return {"departure":departure,"arrival":arrival,"time_error":result.time-duration}
