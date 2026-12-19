class_name CraftRails
extends RefCounted
## Round 24 on-rails helpers. Pure functions: two-body Kepler propagation from
## stored elements + M0, safety tests, and predicted SOI boundary crossings.

const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")


static func _wrap(v: float) -> float:
	return fposmod(v, TAU)


static func body_mu(body_id: String) -> float:
	var mu: float = float(PlanetCatalogScript.get_mu(body_id))
	if mu > 0.0:
		return mu
	var p: Dictionary = PlanetCatalogScript.get_planet(body_id)
	var r: float = maxf(1.0, float(p.get("radius_m", 1.0)))
	return maxf(0.01, float(p.get("surface_gravity", 9.80665))) * r * r


static func body_radius(body_id: String) -> float:
	var p: Dictionary = PlanetCatalogScript.get_planet(body_id)
	return maxf(1.0, float(p.get("radius_m", 6371000.0)))


static func body_atmosphere_top(body_id: String) -> float:
	var p: Dictionary = PlanetCatalogScript.get_planet(body_id)
	if float(p.get("surface_density", 0.0)) <= 0.0:
		return 0.0
	return maxf(0.0, float(p.get("atmosphere_top", 0.0)))


static func default_orbit() -> Dictionary:
	return {"a": 0.0, "e": 0.0, "i": 0.0, "raan": 0.0, "argp": 0.0, "M0": 0.0}


static func elements_from_state(state: Dictionary, mu: float) -> Dictionary:
	if mu <= 0.0 or not OrbitMathScript.state_finite(state):
		return {"orbit": default_orbit(), "valid": false}
	var el: Dictionary = OrbitMathScript.elements_from_state(state, mu)
	if not bool(el.get("valid", false)):
		return {"orbit": default_orbit(), "valid": false}
	var e: float = float(el.e)
	var M0 := 0.0
	if e < 1.0:
		var E0 := 2.0 * atan2(sqrt(maxf(0.0, 1.0 - e)) * sin(float(el.nu) * 0.5), sqrt(maxf(0.0, 1.0 + e)) * cos(float(el.nu) * 0.5))
		M0 = _wrap(E0 - e * sin(E0))
	elif e > 1.0:
		var t0 := tan(float(el.nu) * 0.5)
		var arg := clampf(sqrt((e - 1.0) / (e + 1.0)) * t0, -0.999999999999, 0.999999999999)
		var H0 := 2.0 * atanh(arg)
		M0 = e * sinh(H0) - H0
	var orbit := {
		"a": float(el.a), "e": e, "i": float(el.i),
		"raan": float(el.raan), "argp": float(el.argp), "M0": M0,
	}
	return {"orbit": orbit, "valid": true, "elements": el}


static func state_at_epoch(orbit: Dictionary, mu: float) -> Dictionary:
	if mu <= 0.0:
		return OrbitMathScript.make_state(0, 0, 0, 0, 0, 0)
	var a: float = float(orbit.get("a", 0.0))
	var e: float = float(orbit.get("e", 0.0))
	var M0: float = float(orbit.get("M0", 0.0))
	if a == 0.0 or e < 0.0:
		return OrbitMathScript.make_state(0, 0, 0, 0, 0, 0)
	var nu := 0.0
	if e < 1.0:
		if a <= 0.0:
			return OrbitMathScript.make_state(0, 0, 0, 0, 0, 0)
		var E := OrbitMathScript._solve_kepler_elliptic(M0, e)
		nu = 2.0 * atan2(sqrt(1.0 + e) * sin(E * 0.5), sqrt(1.0 - e) * cos(E * 0.5))
	elif e > 1.0:
		var a_h := -a
		if a_h <= 0.0:
			return OrbitMathScript.make_state(0, 0, 0, 0, 0, 0)
		var H := OrbitMathScript._solve_kepler_hyperbolic(M0, e)
		nu = 2.0 * atan2(sqrt(e + 1.0) * sinh(H * 0.5), sqrt(e - 1.0) * cosh(H * 0.5))
	else:
		nu = _wrap(M0)
	var el := {
		"a": a, "e": e, "i": float(orbit.get("i", 0.0)),
		"raan": float(orbit.get("raan", 0.0)), "argp": float(orbit.get("argp", 0.0)),
		"nu": nu,
	}
	return OrbitMathScript.state_from_elements(el, mu)


static func state_at(orbit: Dictionary, epoch_s: float, time_s: float, mu: float) -> Dictionary:
	var st0 := state_at_epoch(orbit, mu)
	if not OrbitMathScript.state_finite(st0):
		return st0
	return OrbitMathScript.propagate(st0, mu, time_s - epoch_s)


static func state_for_craft(craft: Dictionary, time_s: float) -> Dictionary:
	var body := str(craft.get("body", "earth"))
	return state_at(craft.get("orbit", {}) as Dictionary, float(craft.get("epoch", 0.0)), time_s, body_mu(body))


static func orbit_dict_from_state(state: Dictionary, mu: float) -> Dictionary:
	return elements_from_state(state, mu).get("orbit", default_orbit()) as Dictionary


static func is_elliptic(orbit: Dictionary) -> bool:
	return float(orbit.get("e", 1.0)) < 1.0 and float(orbit.get("a", 0.0)) > 0.0


static func periapsis_radius(orbit: Dictionary) -> float:
	var a: float = float(orbit.get("a", 0.0))
	var e: float = float(orbit.get("e", 0.0))
	if a <= 0.0 or e >= 1.0:
		return 0.0
	return a * (1.0 - e)


static func safe_orbit(craft: Dictionary) -> bool:
	if str(craft.get("mode", "")) != "orbit":
		return false
	var orbit: Dictionary = craft.get("orbit", {}) if craft.get("orbit", {}) is Dictionary else {}
	if not is_elliptic(orbit):
		return false
	var body := str(craft.get("body", "earth"))
	var rp := periapsis_radius(orbit)
	var min_r: float = body_radius(body) + maxf(1000.0, body_atmosphere_top(body))
	return rp > min_r


static func landed_at_rest(craft: Dictionary, ctx: Dictionary = {}) -> bool:
	if str(craft.get("mode", "")) != "landed":
		return false
	if bool(ctx.get("contact_transition", false)) or bool(ctx.get("ground_moving", false)):
		return false
	var speed: float = float(ctx.get("speed", ctx.get("landed_speed", 0.0)))
	var throttle: float = float(ctx.get("throttle", 0.0))
	var rest_s: float = float(ctx.get("rest_time_s", 1.0))
	var sit: float = float((craft.get("landed", {}) as Dictionary).get("sit", 1.0))
	if sit < 0.99 and not ctx.has("rest_time_s"):
		rest_s = 0.0
	return speed < 0.1 and throttle <= 0.0001 and rest_s >= 1.0


static func on_rails(craft: Dictionary, ctx: Dictionary = {}) -> bool:
	if str(craft.get("mode", "")) == "destroyed":
		return false
	if safe_orbit(craft):
		return true
	return landed_at_rest(craft, ctx)


## Predict SOI boundary crossings for one craft around a body centre over a
## signed time window. Returns sorted events [{time_s, type, radius}].
static func predict_soi_crossings(craft: Dictionary, center: Vector3, soi_radius: float, t0: float, t1: float, steps: int = 96) -> Array:
	var events: Array = []
	if soi_radius <= 0.0 or steps < 2 or t1 == t0:
		return events
	var body := str(craft.get("body", "earth"))
	var mu := body_mu(body)
	var prev_rel := Vector3.ZERO
	var prev_in := false
	var prev_t := t0
	for i in steps + 1:
		var t: float = t0 + (t1 - t0) * float(i) / float(steps)
		var st := state_for_craft(craft, t)
		var rel := Vector3(float(st.get("x", 0.0)), float(st.get("y", 0.0)), float(st.get("z", 0.0))) - center
		var inside := rel.length() <= soi_radius
		if i > 0 and inside != prev_in:
			# Linear refinement between the two samples.
			var lo := prev_t
			var hi := t
			for _k in 24:
				var mid := (lo + hi) * 0.5
				var sm := state_for_craft(craft, mid)
				var rm := Vector3(float(sm.get("x", 0.0)), float(sm.get("y", 0.0)), float(sm.get("z", 0.0))) - center
				if (rm.length() <= soi_radius) == prev_in:
					lo = mid
				else:
					hi = mid
			var ev_t := (lo + hi) * 0.5
			events.append({"time_s": ev_t, "type": "soi_entry" if inside else "soi_exit", "radius": soi_radius})
		prev_rel = rel
		prev_in = inside
		prev_t = t
	return events
