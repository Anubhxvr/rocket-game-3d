class_name OrbitMath
extends RefCounted
## Double-precision two-body orbital mechanics for round 5.
## State vectors use separate 64-bit floats (x, y, z, vx, vy, vz) in a
## Dictionary. Vector3 is single precision, so it is never used for state.
## Units: metres, seconds, radians.

const TWO_PI := 6.2831853071795864769
const G0 := 9.80665

static func make_state(x: float, y: float, z: float, vx: float, vy: float, vz: float) -> Dictionary:
	return {"x": x, "y": y, "z": z, "vx": vx, "vy": vy, "vz": vz}

static func state_copy(s: Dictionary) -> Dictionary:
	return {
		"x": float(s.get("x", 0.0)), "y": float(s.get("y", 0.0)), "z": float(s.get("z", 0.0)),
		"vx": float(s.get("vx", 0.0)), "vy": float(s.get("vy", 0.0)), "vz": float(s.get("vz", 0.0)),
	}

static func state_finite(s: Dictionary) -> bool:
	for k in ["x", "y", "z", "vx", "vy", "vz"]:
		if not is_finite(float(s.get(k, NAN))):
			return false
	return true

static func radius(s: Dictionary) -> float:
	var x := float(s.get("x", 0.0))
	var y := float(s.get("y", 0.0))
	var z := float(s.get("z", 0.0))
	return sqrt(x * x + y * y + z * z)

static func speed(s: Dictionary) -> float:
	var vx := float(s.get("vx", 0.0))
	var vy := float(s.get("vy", 0.0))
	var vz := float(s.get("vz", 0.0))
	return sqrt(vx * vx + vy * vy + vz * vz)

static func specific_energy(s: Dictionary, mu: float) -> float:
	var v := speed(s)
	var r := radius(s)
	return 0.5 * v * v - mu / maxf(r, 1.0)

static func angular_momentum(s: Dictionary) -> Array:
	var rx := float(s.get("x", 0.0)); var ry := float(s.get("y", 0.0)); var rz := float(s.get("z", 0.0))
	var vx := float(s.get("vx", 0.0)); var vy := float(s.get("vy", 0.0)); var vz := float(s.get("vz", 0.0))
	return [ry * vz - rz * vy, rz * vx - rx * vz, rx * vy - ry * vx]

static func _wrap_2pi(a: float) -> float:
	var out := fmod(a, TWO_PI)
	if out < 0.0:
		out += TWO_PI
	return out

static func _solve_kepler_elliptic(M: float, e: float) -> float:
	var Mw := _wrap_2pi(M)
	var E := Mw if e < 0.8 else PI
	for _i in 60:
		var f := E - e * sin(E) - Mw
		var fp := 1.0 - e * cos(E)
		var d := f / maxf(absf(fp), 1e-15)
		E -= d
		if absf(d) < 1e-14:
			break
	return E

static func _solve_kepler_hyperbolic(M: float, e: float) -> float:
	var H := asinh(M / maxf(e, 1.0000001))
	if absf(M) > 1e9:
		H = signf(M) * log(2.0 * absf(M) / e)
	for _i in 80:
		var f := e * sinh(H) - H - M
		var fp := e * cosh(H) - 1.0
		var d := f / maxf(absf(fp), 1e-15)
		H -= d
		if absf(d) < 1e-14:
			break
	return H

## Orbital elements from a state vector.
## Returns a, e, i, raan, argp, nu (radians except a, e), radii, period,
## energy, h_mag, p, plus flags circular / equatorial / hyperbolic / valid.
static func elements_from_state(s: Dictionary, mu: float) -> Dictionary:
	var out := {
		"a": 0.0, "e": 0.0, "i": 0.0, "raan": 0.0, "argp": 0.0, "nu": 0.0,
		"p": 0.0, "period": 0.0, "apoapsis": 0.0, "periapsis": 0.0,
		"energy": 0.0, "h_mag": 0.0, "valid": false, "circular": false,
		"equatorial": false, "hyperbolic": false,
	}
	if mu <= 0.0 or not state_finite(s):
		return out
	var rx := float(s.x); var ry := float(s.y); var rz := float(s.z)
	var vx := float(s.vx); var vy := float(s.vy); var vz := float(s.vz)
	var r := sqrt(rx * rx + ry * ry + rz * rz)
	if r < 1.0:
		return out
	var v2 := vx * vx + vy * vy + vz * vz
	var hx := ry * vz - rz * vy
	var hy := rz * vx - rx * vz
	var hz := rx * vy - ry * vx
	var h_mag := sqrt(hx * hx + hy * hy + hz * hz)
	if h_mag < 1e-6:
		return out
	var energy := 0.5 * v2 - mu / r
	var rv := rx * vx + ry * vy + rz * vz
	var c1 := v2 - mu / r
	var ex := (c1 * rx - rv * vx) / mu
	var ey := (c1 * ry - rv * vy) / mu
	var ez := (c1 * rz - rv * vz) / mu
	var e := sqrt(ex * ex + ey * ey + ez * ez)
	var p := h_mag * h_mag / mu
	var a := 0.0
	if absf(energy) > 1e-12:
		a = -mu / (2.0 * energy)
	# Inclination
	var i := acos(clampf(hz / h_mag, -1.0, 1.0))
	# Node vector n = z_hat x h
	var nx := -hy
	var ny := hx
	var n_mag := sqrt(nx * nx + ny * ny)
	var raan := 0.0
	var equatorial := n_mag < 1e-9 * h_mag
	if not equatorial:
		raan = _wrap_2pi(atan2(ny, nx))
	else:
		i = 0.0
		raan = 0.0
	# Argument of periapsis and true anomaly
	var argp := 0.0
	var nu := 0.0
	var circular := e < 1e-10
	if circular:
		# Circular: true anomaly is the argument of latitude from the node, or
		# the true longitude from +X when equatorial; argp = 0.
		if equatorial:
			nu = _wrap_2pi(atan2(ry, rx))
		else:
			raan = _wrap_2pi(atan2(ny, nx))
			var u := acos(clampf((nx * rx + ny * ry) / maxf(n_mag * r, 1e-12), -1.0, 1.0))
			if rz < 0.0:
				u = TWO_PI - u
			nu = _wrap_2pi(u)
	else:
		if equatorial:
			# Longitude of periapsis measured in the XY plane.
			argp = _wrap_2pi(atan2(ey, ex))
			raan = 0.0
		else:
			argp = acos(clampf((nx * ex + ny * ey) / maxf(n_mag * e, 1e-15), -1.0, 1.0))
			if ez < 0.0:
				argp = TWO_PI - argp
		var cos_nu := clampf((ex * rx + ey * ry + ez * rz) / maxf(e * r, 1e-15), -1.0, 1.0)
		nu = acos(cos_nu)
		if rv < 0.0:
			nu = TWO_PI - nu
	var hyperbolic := e > 1.0 or energy > 0.0
	var period := 0.0
	if not hyperbolic and a > 0.0:
		period = TWO_PI * sqrt(a * a * a / mu)
	var rp := p / (1.0 + e)
	var ra := p / (1.0 - e) if e < 1.0 else INF
	out.a = a
	out.e = e
	out.i = i
	out.raan = raan
	out.argp = argp
	out.nu = nu
	out.p = p
	out.period = period
	out.apoapsis = ra
	out.periapsis = rp
	out.energy = energy
	out.h_mag = h_mag
	out.circular = circular
	out.equatorial = equatorial
	out.hyperbolic = hyperbolic
	out.valid = true
	return out

static func _rot_perifocal_to_inertial(v: Array, raan: float, inc: float, argp: float) -> Array:
	var cO := cos(raan); var sO := sin(raan)
	var ci := cos(inc); var si := sin(inc)
	var cw := cos(argp); var sw := sin(argp)
	# P (perifocal x in inertial), Q (perifocal y in inertial)
	var px := cO * cw - sO * sw * ci
	var py := sO * cw + cO * sw * ci
	var pz := sw * si
	var qx := -cO * sw - sO * cw * ci
	var qy := -sO * sw + cO * cw * ci
	var qz := cw * si
	return [px * v[0] + qx * v[1], py * v[0] + qy * v[1], pz * v[0] + qz * v[1]]

## State vector from orbital elements (a, e, i, raan, argp, nu).
static func state_from_elements(el: Dictionary, mu: float) -> Dictionary:
	var a := float(el.get("a", 0.0))
	var e := float(el.get("e", 0.0))
	var inc := float(el.get("i", 0.0))
	var raan := float(el.get("raan", 0.0))
	var argp := float(el.get("argp", 0.0))
	var nu := float(el.get("nu", 0.0))
	var p := float(el.get("p", 0.0))
	if p <= 0.0 and absf(1.0 - e) > 1e-12:
		p = a * (1.0 - e * e)
	if p <= 0.0:
		return make_state(0, 0, 0, 0, 0, 0)
	var rmag := p / (1.0 + e * cos(nu))
	var rp := [rmag * cos(nu), rmag * sin(nu), 0.0]
	var vf := sqrt(mu / p)
	var vp := [-vf * sin(nu), vf * (e + cos(nu)), 0.0]
	var r := _rot_perifocal_to_inertial(rp, raan, inc, argp)
	var v := _rot_perifocal_to_inertial(vp, raan, inc, argp)
	return make_state(r[0], r[1], r[2], v[0], v[1], v[2])

## Propagate a state along its Kepler conic by dt seconds (elliptic and hyperbolic).
static func propagate(s: Dictionary, mu: float, dt: float) -> Dictionary:
	if absf(dt) <= 0.0:
		return state_copy(s)
	var el := elements_from_state(s, mu)
	if not bool(el.valid):
		return state_copy(s)
	if bool(el.circular):
		# Pure circular: rotate by mean motion; keeps the conic exact.
		var a := float(el.a)
		var n := sqrt(mu / (a * a * a))
		var nu0 := float(el.nu)
		var nu := _wrap_2pi(nu0 + n * dt)
		el.nu = nu
		return state_from_elements(el, mu)
	var e := float(el.e)
	var nu0 := float(el.nu)
	if e < 1.0:
		var a := float(el.a)
		if a <= 0.0:
			return state_copy(s)
		var n := sqrt(mu / (a * a * a))
		var E0 := 2.0 * atan2(sqrt(1.0 - e) * sin(nu0 * 0.5), sqrt(1.0 + e) * cos(nu0 * 0.5))
		var M0 := E0 - e * sin(E0)
		var M := M0 + n * dt
		var E := _solve_kepler_elliptic(M, e)
		var nu := 2.0 * atan2(sqrt(1.0 + e) * sin(E * 0.5), sqrt(1.0 - e) * cos(E * 0.5))
		el.nu = _wrap_2pi(nu)
		return state_from_elements(el, mu)
	elif e > 1.0:
		var a_h := -float(el.a)
		if a_h <= 0.0:
			return state_copy(s)
		var n := sqrt(mu / (a_h * a_h * a_h))
		var t0 := tan(nu0 * 0.5)
		var arg0 := clampf(sqrt((e - 1.0) / (e + 1.0)) * t0, -0.999999999999, 0.999999999999)
		var H0 := 2.0 * atanh(arg0)
		var M0 := e * sinh(H0) - H0
		var M := M0 + n * dt
		var H := _solve_kepler_hyperbolic(M, e)
		var nu := 2.0 * atan2(sqrt(e + 1.0) * sinh(H * 0.5), sqrt(e - 1.0) * cosh(H * 0.5))
		el.nu = _wrap_2pi(nu)
		return state_from_elements(el, mu)
	return state_copy(s)

static func circular_speed(mu: float, r: float) -> float:
	return sqrt(mu / maxf(r, 1.0))

static func escape_speed(mu: float, r: float) -> float:
	return sqrt(2.0 * mu / maxf(r, 1.0))

static func period_for_a(mu: float, a: float) -> float:
	return TWO_PI * sqrt(a * a * a / maxf(mu, 1e-9))

static func apsis_radius(mu: float, r: float, speed_at_r: float, radial_speed: float, want_apoapsis: bool) -> float:
	var h := r * maxf(0.0, sqrt(maxf(0.0, speed_at_r * speed_at_r - radial_speed * radial_speed)))
	var energy := 0.5 * speed_at_r * speed_at_r - mu / r
	if energy >= 0.0:
		return INF if want_apoapsis else (h * h / mu) / (1.0 + sqrt(maxf(0.0, 1.0 + 2.0 * energy * h * h / (mu * mu))))
	var a := -mu / (2.0 * energy)
	var e := sqrt(maxf(0.0, 1.0 + 2.0 * energy * h * h / (mu * mu)))
	return a * (1.0 + e) if want_apoapsis else a * (1.0 - e)

static func hohmann(mu: float, r1: float, r2: float) -> Dictionary:
	var a_t := 0.5 * (r1 + r2)
	var v1 := sqrt(mu / maxf(r1, 1.0))
	var v2 := sqrt(mu / maxf(r2, 1.0))
	var v_p := sqrt(mu * (2.0 / maxf(r1, 1.0) - 1.0 / maxf(a_t, 1.0)))
	var v_a := sqrt(mu * (2.0 / maxf(r2, 1.0) - 1.0 / maxf(a_t, 1.0)))
	var dv1 := v_p - v1
	var dv2 := v2 - v_a
	var t_t := PI * sqrt(a_t * a_t * a_t / mu)
	var n2 := sqrt(mu / (r2 * r2 * r2))
	var phase_rad := _wrap_2pi(PI - n2 * t_t)
	if phase_rad > PI:
		phase_rad -= TWO_PI
	var outbound := r2 >= r1
	return {
		"r1": r1, "r2": r2, "dv1": absf(dv1), "dv2": absf(dv2),
		"dv_total": absf(dv1) + absf(dv2), "transfer_time": t_t,
		"phase_angle_deg": rad_to_deg(phase_rad), "phase_angle_rad": phase_rad,
		"direction": "prograde" if outbound else "retrograde",
		"e": absf(r2 - r1) / maxf(r1 + r2, 1.0), "approximate": false,
	}
	# unreachable

## Retrograde delta-v to lower apoapsis of a circular orbit to r_peri.
static func deorbit_dv(mu: float, r_circ: float, r_peri: float) -> float:
	var v_c := sqrt(mu / maxf(r_circ, 1.0))
	var a_t := 0.5 * (r_circ + r_peri)
	var v_a := sqrt(mu * (2.0 / maxf(r_circ, 1.0) - 1.0 / maxf(a_t, 1.0)))
	return maxf(0.0, v_c - v_a)

## Time for a finite burn of dv with initial mass m0, thrust F, Isp.
static func burn_time_for_dv(dv: float, m0: float, thrust: float, isp: float) -> float:
	if thrust <= 0.0 or isp <= 0.0 or m0 <= 0.0 or dv <= 0.0:
		return 0.0
	var mdot := thrust / (isp * G0)
	var ve := isp * G0
	var m1 := m0 * exp(-dv / ve)
	var prop := m0 - m1
	if prop <= 0.0 or mdot <= 0.0:
		return 0.0
	return prop / mdot

## Propellant consumed by dv (Tsiolkovsky).
static func propellant_for_dv(dv: float, m0: float, isp: float) -> float:
	if isp <= 0.0 or m0 <= 0.0 or dv <= 0.0:
		return 0.0
	return m0 * (1.0 - exp(-dv / (isp * G0)))

## SOI radius from the standard patched-conic approximation.
static func soi_radius(mu_body: float, mu_parent: float, orbit_radius: float) -> float:
	if mu_parent <= 0.0 or mu_body <= 0.0 or orbit_radius <= 0.0:
		return 0.0
	return orbit_radius * pow(mu_body / mu_parent, 0.4)

static func _body_phase_angle(t: float, period: float) -> float:
	if period <= 0.0:
		return 0.0
	return _wrap_2pi(TWO_PI * t / period)

## Circular body state around a primary in the XY plane (prograde).
static func circular_body_state(mu_parent: float, orbit_radius: float, period: float, t: float) -> Dictionary:
	var ang := _body_phase_angle(t, period)
	var x := orbit_radius * cos(ang)
	var y := orbit_radius * sin(ang)
	var n := TWO_PI / maxf(period, 1.0)
	return make_state(x, y, 0.0, -orbit_radius * n * sin(ang), orbit_radius * n * cos(ang), 0.0)

## Radius at time t (propagates the state).
static func radius_at(s: Dictionary, mu: float, t: float) -> float:
	return radius(propagate(s, mu, t))

## Current phase angle (radians, 0..2π) of the vessel relative to the primary's
## +X reference, for target phasing.
static func phase_angle_xy(s: Dictionary) -> float:
	return _wrap_2pi(atan2(float(s.y), float(s.x)))

## Next matching departure: returns wait seconds until the phase angle equals
## the required phase, or -1 if no match within max_periods periods.
static func next_window(current_phase: float, required_phase: float, target_period: float, max_periods: float = 10.0) -> float:
	if target_period <= 0.0:
		return -1.0
	var n := TWO_PI / target_period
	var diff := _wrap_2pi(required_phase - current_phase)
	var wait := diff / n
	if wait <= 1e-6:
		wait += target_period
	if wait > max_periods * target_period + 1e-6:
		return -1.0
	return wait

## Predict apsis, atmosphere-entry and impact events for one two-body conic.
## Returns sorted [{type, time, radius}] with type in apoapsis/periapsis/
## atmosphere_entry/impact/escape.
static func predict_events(s: Dictionary, mu: float, body_radius: float, atmosphere_top: float, horizon: float, include_impact: bool = true) -> Array:
	var events: Array = []
	var el := elements_from_state(s, mu)
	if not bool(el.valid):
		return events
	var r_now := radius(s)
	var r_atm := body_radius + maxf(0.0, atmosphere_top)
	var e := float(el.e)
	var closed := e < 1.0 and float(el.a) > 0.0
	if closed:
		var a := float(el.a)
		var n := sqrt(mu / (a * a * a))
		var E0 := 2.0 * atan2(sqrt(1.0 - e) * sin(float(el.nu) * 0.5), sqrt(1.0 + e) * cos(float(el.nu) * 0.5))
		var M0 := _wrap_2pi(E0 - e * sin(E0))
		var t_peri := _wrap_2pi(TWO_PI - M0) / n
		var t_apo := _wrap_2pi(PI - M0) / n
		if t_peri > 1e-6 and t_peri <= horizon:
			events.append({"type": "periapsis", "time": t_peri, "radius": float(el.periapsis)})
		if t_apo > 1e-6 and t_apo <= horizon:
			events.append({"type": "apoapsis", "time": t_apo, "radius": float(el.apoapsis)})
		if float(el.periapsis) > r_atm:
			events.sort_custom(func(a1, b1): return float(a1.time) < float(b1.time))
			return events
	else:
		# Hyperbolic/parabolic: check for escape after a day of coasting if not bound.
		events.append({"type": "escape", "time": horizon, "radius": radius_at(s, mu, horizon)})
	# Find atmospheric entry / impact crossings by sampling radius.
	var step := maxf(1.0, minf(60.0, horizon / 600.0))
	if closed:
		step = maxf(1.0, minf(60.0, float(el.period) / 720.0))
	var t_prev := 0.0
	var r_prev := r_now
	var t_enter := -1.0
	var t_impact := -1.0
	var steps := int(ceil(horizon / step))
	for idx in range(1, steps + 1):
		var t := minf(horizon, float(idx) * step)
		var rr := radius_at(s, mu, t)
		if t_enter < 0.0 and r_prev >= r_atm and rr < r_atm:
			t_enter = _bisect_radius(s, mu, t_prev, t, r_atm, true)
		if include_impact and t_impact < 0.0 and r_prev >= body_radius and rr < body_radius:
			t_impact = _bisect_radius(s, mu, t_prev, t, body_radius, true)
		if t_enter >= 0.0 and (not include_impact or t_impact >= 0.0):
			break
		t_prev = t
		r_prev = rr
	if t_enter >= 0.0:
		events.append({"type": "atmosphere_entry", "time": t_enter, "radius": r_atm})
	if t_impact >= 0.0:
		events.append({"type": "impact", "time": t_impact, "radius": body_radius})
	events.sort_custom(func(a2, b2): return float(a2.time) < float(b2.time))
	return events

static func _bisect_radius(s: Dictionary, mu: float, t0: float, t1: float, target_r: float, falling: bool) -> float:
	var lo := t0
	var hi := t1
	for _i in 50:
		var mid := 0.5 * (lo + hi)
		var rr := radius_at(s, mu, mid)
		var below := rr < target_r
		if falling:
			if below:
				hi = mid
			else:
				lo = mid
		else:
			if below:
				lo = mid
			else:
				hi = mid
	return 0.5 * (lo + hi)

## Time to first event of a given type, or -1.
static func first_event_time(events: Array, types: Array) -> float:
	for ev in events:
		if types.has(str(ev.type)):
			return float(ev.time)
	return -1.0

## Patched-conic SOI crossing detection for a vessel orbiting a primary with one
## child body on a circular coplanar orbit. Returns a trace:
## {patches: [...], events: [{type,time,body,state}], prediction_stops: bool}.
## Events: soi_entry / soi_exit / atmosphere_entry / impact.
## At most max_patches conic patches; then prediction stops.
static func patched_conic_trace(state: Dictionary, primary: Dictionary, target: Dictionary, horizon: float, max_patches: int = 3, start_time: float = 0.0) -> Dictionary:
	var trace := {"patches": [], "events": [], "prediction_stops": false}
	var mu_p := float(primary.mu)
	var radius_p := float(primary.radius)
	var atm_p := float(primary.get("atmosphere_top", 0.0))
	var t_orbit := float(target.get("orbit_period_s", 0.0))
	var r_orbit := float(target.get("orbit_radius_m", 0.0))
	var mu_t := float(target.get("mu", 0.0))
	var radius_t := float(target.get("radius", 0.0))
	var atm_t := float(target.get("atmosphere_top", 0.0))
	var soi_t := float(target.get("soi_radius", soi_radius(mu_t, mu_p, r_orbit)))
	# Patch 0: vessel around primary.
	var frame := "primary"
	var cur_state := state_copy(state)
	var cur_mu := mu_p
	var cur_t := 0.0
	var patch_index := 0
	trace.patches.append({"frame": "primary", "mu": cur_mu, "state": state_copy(cur_state), "start_time": start_time})
	var guard := 0
	while patch_index < max_patches and guard < 12:
		guard += 1
		var remaining := horizon - cur_t
		if remaining <= 0.0:
			break
		if frame == "primary":
			# Check primary atmosphere/impact first.
			var p_events := predict_events(cur_state, cur_mu, radius_p, atm_p, remaining, true)
			var first_p := -1.0
			var first_p_type := ""
			for ev in p_events:
				if str(ev.type) in ["atmosphere_entry", "impact"]:
					first_p = float(ev.time)
					first_p_type = str(ev.type)
					break
			# Find SOI entry of target if in range.
			var t_soi := _find_soi_entry(cur_state, cur_mu, r_orbit, t_orbit, start_time + cur_t, soi_t, remaining, minf(first_p, remaining) if first_p >= 0.0 else remaining)
			if t_soi >= 0.0 and (first_p < 0.0 or t_soi < first_p):
				# Advance to SOI entry and switch frame.
				var st_cross := propagate(cur_state, cur_mu, t_soi)
				var body_st := circular_body_state(mu_p, r_orbit, t_orbit, start_time + cur_t + t_soi)
				var rel := _subtract_state(st_cross, body_st)
				var t_abs := start_time + cur_t + t_soi
				trace.events.append({"type": "soi_entry", "time": t_abs, "body": str(target.get("name", "target")), "state": state_copy(rel)})
				cur_t += t_soi
				cur_state = rel
				cur_mu = mu_t
				frame = "target"
				patch_index += 1
				trace.patches.append({"frame": "target", "mu": cur_mu, "state": state_copy(cur_state), "start_time": t_abs})
				if patch_index >= max_patches:
					trace.prediction_stops = true
					break
				continue
			if first_p >= 0.0:
				var st_end := propagate(cur_state, cur_mu, first_p)
				trace.events.append({"type": first_p_type, "time": start_time + cur_t + first_p, "body": str(primary.get("name", "primary")), "state": st_end})
				break
			# Check target impact/atmosphere.
			if cur_t + remaining >= horizon:
				break
		else:
			# In target frame: find SOI exit or target impact/atmosphere entry.
			var t_events := predict_events(cur_state, cur_mu, radius_t, atm_t, remaining, true)
			var first_t := -1.0
			var first_t_type := ""
			for ev in t_events:
				if str(ev.type) in ["atmosphere_entry", "impact"]:
					first_t = float(ev.time)
					first_t_type = str(ev.type)
					break
			var t_exit := _find_soi_exit(cur_state, cur_mu, start_time + cur_t, r_orbit, t_orbit, mu_p, soi_t, remaining, first_t)
			if t_exit >= 0.0 and (first_t < 0.0 or t_exit < first_t):
				var st_rel := propagate(cur_state, cur_mu, t_exit)
				var t_abs2 := start_time + cur_t + t_exit
				var body_st2 := circular_body_state(mu_p, r_orbit, t_orbit, t_abs2)
				var st_primary := _add_state(st_rel, body_st2)
				trace.events.append({"type": "soi_exit", "time": t_abs2, "body": str(target.get("name", "target")), "state": state_copy(st_primary)})
				cur_t += t_exit
				cur_state = st_primary
				cur_mu = mu_p
				frame = "primary"
				patch_index += 1
				trace.patches.append({"frame": "primary", "mu": cur_mu, "state": state_copy(cur_state), "start_time": t_abs2})
				if patch_index >= max_patches:
					trace.prediction_stops = true
					break
				continue
			if first_t >= 0.0:
				var st_hit := propagate(cur_state, cur_mu, first_t)
				trace.events.append({"type": first_t_type, "time": start_time + cur_t + first_t, "body": str(target.get("name", "target")), "state": st_hit})
				break
			break
	return trace

static func _subtract_state(a: Dictionary, b: Dictionary) -> Dictionary:
	return make_state(float(a.x) - float(b.x), float(a.y) - float(b.y), float(a.z) - float(b.z),
		float(a.vx) - float(b.vx), float(a.vy) - float(b.vy), float(a.vz) - float(b.vz))

static func _add_state(a: Dictionary, b: Dictionary) -> Dictionary:
	return make_state(float(a.x) + float(b.x), float(a.y) + float(b.y), float(a.z) + float(b.z),
		float(a.vx) + float(b.vx), float(a.vy) + float(b.vy), float(a.vz) + float(b.vz))

## Signed distance from the target body minus its SOI radius, for a vessel state
## given relative to the primary at absolute time t_base_abs + t_rel.
static func soi_entry_diff(s: Dictionary, vessel_mu: float, t_rel: float, t_base_abs: float, r_orbit: float, t_orbit: float, primary_mu: float, soi: float) -> float:
	var st := propagate(s, vessel_mu, t_rel)
	var body := circular_body_state(primary_mu, r_orbit, t_orbit, t_base_abs + t_rel)
	return radius(_subtract_state(st, body)) - soi

static func _find_soi_entry(s: Dictionary, mu: float, r_orbit: float, t_orbit: float, t_base_abs: float, soi: float, t_max: float, horizon_cap: float) -> float:
	if soi <= 0.0 or t_max <= 0.0:
		return -1.0
	var limit := minf(t_max, horizon_cap)
	var samples := 720
	var dt := limit / float(samples)
	var prev_t := 0.0
	var prev_d := soi_entry_diff(s, mu, 0.0, t_base_abs, r_orbit, t_orbit, mu, soi)
	if prev_d <= 0.0:
		return -1.0
	for i in range(1, samples + 1):
		var t := float(i) * dt
		var d := soi_entry_diff(s, mu, t, t_base_abs, r_orbit, t_orbit, mu, soi)
		if prev_d > 0.0 and d <= 0.0:
			var lo := prev_t
			var hi := t
			for _k in 50:
				var mid := 0.5 * (lo + hi)
				var dm := soi_entry_diff(s, mu, mid, t_base_abs, r_orbit, t_orbit, mu, soi)
				if dm <= 0.0:
					hi = mid
				else:
					lo = mid
			return 0.5 * (lo + hi)
		prev_t = t
		prev_d = d
	return -1.0

## In the target frame the target sits at the origin: SOI exit is r == soi.
static func _find_soi_exit(s: Dictionary, mu: float, _t_base_abs: float, _r_orbit: float, _t_orbit: float, _mu_primary: float, soi: float, t_max: float, horizon_cap: float) -> float:
	if soi <= 0.0 or t_max <= 0.0:
		return -1.0
	var limit := minf(t_max, horizon_cap)
	var samples := 720
	var dt := limit / float(samples)
	var prev_t := 0.0
	var prev_d := radius(s) - soi
	if prev_d >= 0.0:
		return 0.0
	for i in range(1, samples + 1):
		var t := float(i) * dt
		var d := radius_at(s, mu, t) - soi
		if prev_d < 0.0 and d >= 0.0:
			var lo := prev_t
			var hi := t
			for _k in 50:
				var mid := 0.5 * (lo + hi)
				var dm := radius_at(s, mu, mid) - soi
				if dm >= 0.0:
					hi = mid
				else:
					lo = mid
			return 0.5 * (lo + hi)
		prev_t = t
		prev_d = d
	return -1.0
