class_name OrbitalSession
extends RefCounted
## Round 5 orbital flight session (Earth-Moon). Owns the ship's double-precision
## orbital state once it hands off from the Jolt launch ascent. Handles orbital
## insertion, circularization, time warp (physics <=4x, analytic >4x), nodes,
## Hohmann transfers, deorbit, entry-interface capture and warp stops.

const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const TimeWarpScript = preload("res://scripts/time_warp.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const PlanetThemeScript = preload("res://scripts/planet_theme.gd")

const TICK := 1.0 / 60.0
const STABLE_TOL := 10000.0
const ENTRY_HANDOFF_ALT := 30000.0
const MOON_SOI_FALLBACK := 66150766.0

var primary_id: String = "earth"
var target_id: String = "moon"
var frame: String = "earth"
var primary: Dictionary = {}
var target: Dictionary = {}
var state: Dictionary = {}
var time: float = 0.0
var ship_dry: float = 176200.0
var ship_prop: float = 1200000.0
var ship_prop_max: float = 1200000.0
var ship_thrust: float = 24000000.0
var ship_isp: float = 380.0
var ship_radius_base: float = 6371000.0
var warp_multiplier: float = 1.0
var phase: String = "IDLE"
var ship_final: String = ""
var failure_reason: String = ""
var target_altitude: float = 100000.0
var target_body_altitude: float = 100000.0
var node: Dictionary = {}
var transfer: Dictionary = {}
var events: Array = []
var log: Array = []
var burn: Dictionary = {}
var circularize_attempts: int = 0
var deorbit_peri_alt: float = 25000.0
var orbit_reached: bool = false
var entry_handoff: Dictionary = {}
var stable_orbit_record: Dictionary = {}
var max_warp_rejected: float = 0.0
var last_stop_reason: String = ""
var autopilot_enabled: bool = true

func _init(p_primary: String = "earth", p_target: String = "moon") -> void:
	primary_id = p_primary
	target_id = p_target
	_configure_bodies()

func _configure_bodies() -> void:
	primary = _body_from_catalog(primary_id)
	if primary_id == "earth":
		ship_radius_base = float(primary.get("radius_m", 6371000.0))
	if target_id != "":
		target = _body_from_catalog(target_id)
		var mu_p := float(primary.get("mu", 3.980484e14))
		var mu_t := float(target.get("mu", 4.890065e12))
		var r_orb := float(target.get("orbit_radius_m", 0.0))
		if r_orb > 0.0 and mu_t > 0.0 and mu_p > 0.0:
			target["soi_radius"] = OrbitMathScript.soi_radius(mu_t, mu_p, r_orb)
		else:
			target["soi_radius"] = 0.0

func _body_from_catalog(id: String) -> Dictionary:
	var p: Dictionary = PlanetCatalogScript.get_planet(id)
	var out := {
		"id": str(p.get("id", id)),
		"name": str(p.get("name", id.capitalize())),
		"mu": float(p.get("mu", 0.0)),
		"radius": float(p.get("radius_m", 6371000.0)),
		"atmosphere_top": float(p.get("atmosphere_top", 0.0)),
		"scale_height": float(p.get("scale_height", 7500.0)),
		"surface_density": float(p.get("surface_density", 0.0)),
		"airless": bool(p.get("airless", bool(float(p.get("surface_density", 0.0)) <= 0.0))),
		"orbit_radius_m": float(p.get("orbit_radius_m", 0.0)),
		"orbit_period_s": float(p.get("orbit_period_s", 0.0)),
		"parent_id": str(p.get("parent_id", "")),
	}
	if float(out.mu) <= 0.0:
		out.mu = float(p.get("surface_gravity", 9.80665)) * float(out.radius) * float(out.radius)
	return out

func configure_ship(dry_mass: float, propellant: float, max_propellant: float, thrust: float, isp: float, ship_height: float = 86.0) -> void:
	ship_dry = maxf(1.0, dry_mass)
	ship_prop = maxf(0.0, propellant)
	ship_prop_max = maxf(ship_prop, max_propellant)
	ship_thrust = maxf(0.0, thrust)
	ship_isp = maxf(1.0, isp)
	ship_height_m = maxf(1.0, ship_height)
	ship_radius_base = float(primary.get("radius", 6371000.0))

func mass() -> float:
	return ship_dry + ship_prop

func mu() -> float:
	return float(primary.get("mu", 3.980484e14))

func body_radius() -> float:
	return float(primary.get("radius", 6371000.0))

func atmosphere_top() -> float:
	if bool(primary.get("airless", false)):
		return 0.0
	return float(primary.get("atmosphere_top", 0.0))

func altitude() -> float:
	return OrbitMathScript.radius(state) - body_radius()

func elements() -> Dictionary:
	return OrbitMathScript.elements_from_state(state, mu())

func apoapsis_alt() -> float:
	var el := elements()
	if not bool(el.valid):
		return -1.0
	if bool(el.hyperbolic):
		return INF
	return float(el.apoapsis) - body_radius()

func periapsis_alt() -> float:
	var el := elements()
	if not bool(el.valid):
		return -1.0
	return float(el.periapsis) - body_radius()

## Local pad frame (world x,y,z with +Y up, Earth centre at y=-R) to orbital
## state (x_orb = -world.x, y_orb = R + world.y). World +X downrange is orbital -X,
## so a prograde gravity turn has positive angular momentum (counterclockwise).
func local_to_state(local_pos: Vector3, local_vel: Vector3, radius_m: float) -> Dictionary:
	return OrbitMathScript.make_state(-float(local_pos.x), radius_m + float(local_pos.y), float(local_pos.z), -float(local_vel.x), float(local_vel.y), float(local_vel.z))

func state_to_local(s: Dictionary, radius_m: float) -> Dictionary:
	return {
		"pos": Vector3(-float(s.x), float(s.y) - radius_m, float(s.z)),
		"vel": Vector3(-float(s.vx), float(s.vy), float(s.vz)),
	}

func reset_at_pad(local_pos: Vector3 = Vector3(0, 5, 0)) -> void:
	state = local_to_state(local_pos, Vector3.ZERO, float(primary.get("radius", 6371000.0)))
	time = 0.0
	phase = "IDLE"
	ship_final = ""
	failure_reason = ""
	node = {}
	transfer = {}
	events = []
	log = []
	burn = {}
	orbit_reached = false
	stable_orbit_record = {}
	entry_handoff = {}
	circularize_attempts = 0
	warp_multiplier = 1.0

## Handoff from the Jolt launch ascent at staging: the ship's real position and
## velocity become the starting orbital state for orbital insertion.
func begin_after_staging(local_pos: Vector3, local_vel: Vector3) -> void:
	state = local_to_state(local_pos, local_vel, float(primary.get("radius", 6371000.0)))
	ship_final = ""
	failure_reason = ""
	phase = "RAISE_APOAPSIS"
	burn = {}
	node = {}
	entry_handoff = {}
	orbit_reached = false
	_refresh_events()
	if _is_stable():
		_mark_stable_orbit()

func is_active() -> bool:
	return phase != "IDLE" and phase != "LANDED" and phase != "FAILED" and phase != "ENTRY_HANDOFF" and ship_final == ""

func _is_stable() -> bool:
	var el := elements()
	if not bool(el.valid) or bool(el.hyperbolic):
		return false
	if not bool(el.circular) and float(el.e) > 0.02:
		# Still allow low eccentricity near the target (Apo/Peri both within +-10 km).
		pass
	var apo := float(el.apoapsis) - body_radius()
	var peri := float(el.periapsis) - body_radius()
	return absf(apo - target_altitude) <= STABLE_TOL and absf(peri - target_altitude) <= STABLE_TOL

func _mark_stable_orbit() -> void:
	ship_final = "STABLE_ORBIT"
	phase = "STABLE_ORBIT"
	var el := elements()
	stable_orbit_record = {
		"body": str(primary.get("id", "earth")),
		"apoapsis_m": float(el.apoapsis) - body_radius(),
		"periapsis_m": float(el.periapsis) - body_radius(),
		"e": float(el.e),
		"a_m": float(el.a),
		"time_s": time,
	}
	orbit_reached = true
	_log("stable_orbit", stable_orbit_record)
	_refresh_events()

func _log(event_type: String, data: Dictionary = {}) -> void:
	var entry := {"type": event_type, "time": time, "frame": frame}
	for k in data:
		entry[k] = data[k]
	log.append(entry)

func _prograde_dir(s: Dictionary) -> Array:
	var r := [float(s.x), float(s.y), float(s.z)]
	var v := [float(s.vx), float(s.vy), float(s.vz)]
	var h := [r[1] * v[2] - r[2] * v[1], r[2] * v[0] - r[0] * v[2], r[0] * v[1] - r[1] * v[0]]
	var p := [h[1] * r[2] - h[2] * r[1], h[2] * r[0] - h[0] * r[2], h[0] * r[1] - h[1] * r[0]]
	var pl := sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2])
	if pl < 1e-6:
		var vl := OrbitMathScript.speed(s)
		if vl < 1e-6:
			return [1.0, 0.0, 0.0]
		return [v[0] / vl, v[1] / vl, v[2] / vl]
	return [p[0] / pl, p[1] / pl, p[2] / pl]

func _radial_dir(s: Dictionary) -> Array:
	var rl := maxf(OrbitMathScript.radius(s), 1.0)
	return [float(s.x) / rl, float(s.y) / rl, float(s.z) / rl]

func _normal_dir(s: Dictionary) -> Array:
	var h := OrbitMathScript.angular_momentum(s)
	var hl := sqrt(h[0] * h[0] + h[1] * h[1] + h[2] * h[2])
	if hl < 1e-9:
		return [0.0, 0.0, 1.0]
	return [h[0] / hl, h[1] / hl, h[2] / hl]

func _integrate(s: Dictionary, gm: float, ax: float, ay: float, az: float, dt: float) -> Dictionary:
	var x := float(s.x); var y := float(s.y); var z := float(s.z)
	var vx := float(s.vx); var vy := float(s.vy); var vz := float(s.vz)
	var r2 := x * x + y * y + z * z
	var r := sqrt(r2)
	var gk := -gm / (r2 * r)
	var a0x := ax + gk * x; var a0y := ay + gk * y; var a0z := az + gk * z
	var dt2 := dt * dt
	var x1 := x + vx * dt + 0.5 * a0x * dt2
	var y1 := y + vy * dt + 0.5 * a0y * dt2
	var z1 := z + vz * dt + 0.5 * a0z * dt2
	var r1sq := x1 * x1 + y1 * y1 + z1 * z1
	var r1 := sqrt(r1sq)
	var gk1 := -gm / (r1sq * r1)
	var a1x := ax + gk1 * x1; var a1y := ay + gk1 * y1; var a1z := az + gk1 * z1
	var vx1 := vx + 0.5 * (a0x + a1x) * dt
	var vy1 := vy + 0.5 * (a0y + a1y) * dt
	var vz1 := vz + 0.5 * (a0z + a1z) * dt
	return OrbitMathScript.make_state(x1, y1, z1, vx1, vy1, vz1)

func _ve() -> float:
	return ship_isp * OrbitMathScript.G0

func _thrusting() -> bool:
	return phase in ["RAISE_APOAPSIS", "CIRCULARIZE", "NODE_BURN", "DEORBIT_BURN"]

func _in_atmosphere() -> bool:
	var top := atmosphere_top()
	return top > 0.0 and altitude() <= top

func _coasting() -> bool:
	return not _thrusting() and phase in ["COAST_TO_APOAPSIS", "STABLE_ORBIT", "NODE_WAIT", "DEORBIT_COAST", "ENTRY_COAST", "COAST_FREE"]

func _coasting_ok() -> bool:
	# >4x warp only when coasting in vacuum with no active burn.
	return _coasting() and not _in_atmosphere() and not _thrusting()

## Set warp; rejected (>4x while thrusting or in atmosphere) keeps the current value.
func set_warp(mult: float) -> float:
	var ctx := {"thrusting": _thrusting(), "in_atmosphere": _in_atmosphere()}
	if TimeWarpScript.can_use(mult, ctx):
		warp_multiplier = mult
	else:
		max_warp_rejected = maxf(max_warp_rejected, mult)
	return warp_multiplier

func next_warp(direction: int) -> float:
	var ctx := {"thrusting": _thrusting(), "in_atmosphere": _in_atmosphere()}
	return set_warp(TimeWarpScript.step_from(warp_multiplier, direction, ctx))

func on_manual_input() -> void:
	warp_multiplier = TimeWarpScript.after_manual_input(warp_multiplier)

func _refresh_events() -> void:
	if not OrbitMathScript.state_finite(state):
		events = []
		return
	var remaining_horizon := 10.0 * 86400.0
	if float(primary.get("mu", 0.0)) > 0.0:
		events = OrbitMathScript.predict_events(state, mu(), body_radius(), atmosphere_top(), remaining_horizon, true)
		for ev in events:
			ev["time"] = time + float(ev.get("time", 0.0))
	# Moon SOI entry event (Earth frame only).
	if frame == "earth" and target_id != "" and target_id != primary_id:
		var orb_r := float(target.get("orbit_radius_m", 0.0))
		var orb_t := float(target.get("orbit_period_s", 0.0))
		var soi := float(target.get("soi_radius", 0.0))
		if orb_r > 0.0 and orb_t > 0.0 and soi > 0.0 and not _in_atmosphere():
			var cur := OrbitMathScript.radius(state) - orb_r
			var t_soi := OrbitMathScript._find_soi_entry(state, mu(), orb_r, orb_t, time, soi, remaining_horizon, remaining_horizon)
			if t_soi >= 0.0:
				events.append({"type": "soi_entry", "time": time + t_soi, "body": str(target.get("name", "Moon"))})
	# While coasting to a planned node/deorbit burn, also predict the events on
	# the post-burn conic so the map can show the coming atmosphere entry/impact
	# before the burn has finished.
	if bool(burn.get("active", false)) and phase in ["DEORBIT_COAST", "NODE_WAIT", "COAST_TO_APOAPSIS"]:
		var bn: Dictionary = burn.get("node", {})
		var post_pred = bn.get("predicted_state", {})
		if post_pred is Dictionary and not (post_pred as Dictionary).is_empty() and float(primary.get("mu", 0.0)) > 0.0:
			var node_t := float(bn.get("time", time))
			var horizon2 := node_t + remaining_horizon - time
			if horizon2 > 0.0:
				var post_events: Array = OrbitMathScript.predict_events(post_pred, mu(), body_radius(), atmosphere_top(), horizon2, true)
				for pe in post_events:
					var pet := str(pe.get("type", ""))
					if pet != "atmosphere_entry" and pet != "impact":
						continue
					var abs_t2 := node_t + float(pe.get("time", 0.0))
					if abs_t2 <= time:
						continue
					var dup := false
					for ex in events:
						if str(ex.get("type", "")) == pet and absf(float(ex.get("time", -1e9)) - abs_t2) < 1.0:
							dup = true
							break
					if not dup:
						var ev2: Dictionary = pe.duplicate(true)
						ev2["time"] = abs_t2
						ev2["predicted_post_burn"] = true
						events.append(ev2)
	events.sort_custom(func(a, b): return float(a.time) < float(b.time))

func _next_event_of(types: Array, after_time: float) -> float:
	var best := -1.0
	for ev in events:
		if types.has(str(ev.type)):
			var t := float(ev.time)
			if t > after_time + 1e-6 and (best < 0.0 or t < best):
				best = t
	return best

## Stop time for the next event or node burn start, or -1 if none.
func next_stop_time() -> float:
	var stop := -1.0
	var ev_t := _next_event_of(["soi_entry", "atmosphere_entry", "impact"], time)
	if ev_t >= 0.0:
		var s: float = TimeWarpScript.event_stop_time(ev_t)
		stop = s if s >= time else time
	if node.get("active", false):
		var ns := float(node.get("start_time", 0.0))
		if ns > time and (stop < 0.0 or ns < stop):
			stop = ns
	if burn.get("active", false) and phase in ["NODE_WAIT", "COAST_TO_APOAPSIS", "DEORBIT_COAST"]:
		var bs := float(burn.get("start_time", 0.0))
		if bs > time and (stop < 0.0 or bs < stop):
			stop = bs
	if transfer.get("active", false) and not transfer.get("departed", false):
		var dep := float(transfer.get("departure_time", 0.0))
		var nstart := dep - _node_duration_for(float(transfer.get("dv1", 0.0))) * 0.5
		if nstart > time and (stop < 0.0 or nstart < stop):
			stop = nstart
	if phase == "COAST_TO_APOAPSIS" and burn.get("active", false):
		var bs := float(burn.get("start_time", 0.0))
		if bs > time and (stop < 0.0 or bs < stop):
			stop = bs
	if phase == "DEORBIT_COAST" and burn.get("active", false):
		var ds := float(burn.get("start_time", 0.0))
		if ds > time and (stop < 0.0 or ds < stop):
			stop = ds
	return stop

func _node_duration_for(dv: float) -> float:
	if dv <= 0.0:
		return 0.0
	return OrbitMathScript.burn_time_for_dv(dv, mass(), ship_thrust, ship_isp)

## Advance the session by real frame delta dt (seconds).
func advance(dt: float) -> void:
	if phase == "IDLE" or phase == "LANDED" or phase == "FAILED" or phase == "ENTRY_HANDOFF":
		return
	if dt <= 0.0:
		return
	var mult := warp_multiplier
	if mult > 4.0:
		if not _coasting_ok():
			warp_multiplier = 1.0
			mult = 1.0
		else:
			_advance_coast_analytic(dt * mult)
			return
	var count := int(round(clampf(mult, 1.0, 4.0)))
	for _i in range(count):
		_step_physics(dt)

func _advance_coast_analytic(sim_t: float) -> void:
	var stop := next_stop_time()
	var step_t := sim_t
	var stopped := false
	if stop >= 0.0:
		if stop <= time + 1e-9:
			stopped = true
			step_t = 0.0
		elif time + step_t >= stop:
			step_t = stop - time
			stopped = true
	if step_t > 0.0:
		state = OrbitMathScript.propagate(state, mu(), step_t)
		time += step_t
		# Safety: if the jump ended inside the target SOI, switch frames now.
		if frame == "earth" and target_id != "" and target_id != primary_id and _coasting():
			_try_soi_entry()
	if stopped:
		warp_multiplier = 1.0
		last_stop_reason = "event_or_node"
		_after_coast_time()
		if step_t <= 1e-9:
			_step_physics(TICK)

func _after_coast_time() -> void:
	if phase == "COAST_TO_APOAPSIS" and burn.get("active", false) and time >= float(burn.get("start_time", INF)) - 1e-6:
		_begin_burn_phase("CIRCULARIZE")
	elif phase == "NODE_WAIT" and burn.get("active", false) and time >= float(burn.get("start_time", INF)) - 1e-6:
		_begin_burn_phase("NODE_BURN")
	elif phase == "DEORBIT_COAST" and burn.get("active", false) and time >= float(burn.get("start_time", INF)) - 1e-6:
		_begin_burn_phase("DEORBIT_BURN")
	if frame == "earth" and target_id != "" and target_id != primary_id and _coasting():
		_try_soi_entry()

func _begin_burn_phase(new_phase: String) -> void:
	phase = new_phase
	warp_multiplier = 1.0
	burn["started"] = true
	burn["m0"] = mass()
	burn["achieved"] = 0.0
	# Fixed inertial burn direction from the planned node/prograde frame.
	if not burn.has("dir_x"):
		var pd := _prograde_dir(state)
		burn["dir_x"] = pd[0]
		burn["dir_y"] = pd[1]
		burn["dir_z"] = pd[2]
	_log("burn_start", {"phase": new_phase, "dv": float(burn.get("dv", 0.0)), "time": time})

func _burn_step(dt: float, allow_cut: bool = true) -> bool:
	# Returns true when the burn has finished (target dv reached or fuel gone).
	if ship_prop <= 0.0 or ship_thrust <= 0.0:
		return true
	var target_dv := float(burn.get("dv", 0.0))
	var m0 := float(burn.get("m0", mass()))
	var mdot := ship_thrust / _ve()
	var prop_available := ship_prop
	var dt_use := dt
	var max_prop := mdot * dt_use
	if max_prop > prop_available:
		dt_use = prop_available / mdot
	var mass_after := mass() - mdot * dt_use
	var dv_step := _ve() * log(mass() / maxf(mass_after, ship_dry))
	if allow_cut and (float(burn.get("achieved", 0.0)) + dv_step) >= target_dv:
		# Cut inside this step so the achieved dv lands on the planned dv.
		var remaining := target_dv - float(burn.get("achieved", 0.0))
		if remaining <= 1e-9:
			burn["achieved"] = maxf(float(burn.get("achieved", 0.0)), target_dv)
			return true
		var frac := clampf(remaining / maxf(dv_step, 1e-12), 0.0, 1.0)
		dt_use *= frac
		var m_cut := mass() - mdot * dt_use
		dv_step = _ve() * log(mass() / maxf(m_cut, ship_dry))
		ship_prop = maxf(0.0, m_cut - ship_dry)
		var accel := ship_thrust / maxf(mass(), 1.0)
		state = _integrate(state, mu(), float(burn.dir_x) * accel, float(burn.dir_y) * accel, float(burn.dir_z) * accel, dt_use)
		burn["achieved"] = float(burn.get("achieved", 0.0)) + dv_step
		return true
	ship_prop = maxf(0.0, prop_available - mdot * dt_use)
	var accel2 := ship_thrust / maxf(mass(), 1.0)
	state = _integrate(state, mu(), float(burn.dir_x) * accel2, float(burn.dir_y) * accel2, float(burn.dir_z) * accel2, dt_use)
	burn["achieved"] = float(burn.get("achieved", 0.0)) + dv_step
	return ship_prop <= 1e-6

func _step_physics(dt: float) -> void:
	if phase == "IDLE" or phase == "LANDED" or phase == "FAILED" or phase == "ENTRY_HANDOFF":
		return
	time += dt
	match phase:
		"RAISE_APOAPSIS":
			warp_multiplier = 1.0 if warp_multiplier > 4.0 else warp_multiplier
			var pd := _prograde_dir(state)
			var rd := _radial_dir(state)
			# Orbital ascent guidance: hold a positive climb rate while thrusting
			# tangentially. The thrust vector splits between tangential acceleration
			# (raising apoapsis) and radial acceleration (balancing gravity and the
			# target climb rate) so the ship does not fall back before orbital speed.
			var r_now := maxf(OrbitMathScript.radius(state), 1.0)
			var vr_now := (float(state.x) * float(state.vx) + float(state.y) * float(state.vy)) / r_now
			var alt_now := altitude()
			var target_vr := 450.0
			if alt_now >= 95000.0:
				target_vr = 0.0
			elif alt_now >= 75000.0:
				target_vr = 100.0
			elif alt_now >= 50000.0:
				target_vr = 250.0
			var accel := ship_thrust / maxf(mass(), 1.0)
			var grav := mu() / (r_now * r_now)
			var a_v := grav + 2.0 * (target_vr - vr_now)
			a_v = clampf(a_v, 0.0, accel * 0.92)
			var a_h := sqrt(maxf(accel * accel - a_v * a_v, 0.0))
			var dx: float = pd[0] * a_h + rd[0] * a_v
			var dy: float = pd[1] * a_h + rd[1] * a_v
			var dz: float = pd[2] * a_h + rd[2] * a_v
			var dl := sqrt(dx * dx + dy * dy + dz * dz)
			if dl < 1e-9:
				dx = pd[0] * accel; dy = pd[1] * accel; dz = pd[2] * accel; dl = accel
			var mdot := ship_thrust / _ve()
			ship_prop = maxf(0.0, ship_prop - mdot * dt)
			var scale := accel / dl
			state = _integrate(state, mu(), dx * scale, dy * scale, dz * scale, dt)
			if ship_prop <= 0.0 and not _is_stable():
				_fail_orbit("OUT_OF_FUEL")
				return
			var apo_now := apoapsis_alt()
			if apo_now >= target_altitude - 150.0 or ship_prop <= 0.0:
				# Cut and coast to apoapsis, then circularize with a finite burn.
				_plan_circularize_burn()
		"COAST_TO_APOAPSIS":
			state = OrbitMathScript.propagate(state, mu(), dt)
			if burn.get("active", false) and time >= float(burn.get("start_time", INF)) - 1e-9:
				_begin_burn_phase("CIRCULARIZE")
		"CIRCULARIZE":
			var done := _burn_step(dt)
			if done:
				_finish_circularize()
		"STABLE_ORBIT":
			state = OrbitMathScript.propagate(state, mu(), dt)
		"NODE_WAIT":
			state = OrbitMathScript.propagate(state, mu(), dt)
			if burn.get("active", false) and time >= float(burn.get("start_time", INF)) - 1e-9:
				_begin_burn_phase("NODE_BURN")
		"NODE_BURN":
			var done_node := _burn_step(dt)
			if done_node:
				_finish_node_burn()
		"COAST_FREE":
			state = OrbitMathScript.propagate(state, mu(), dt)
			if frame == "earth" and target_id != "" and target_id != primary_id:
				_try_soi_entry()
		"DEORBIT_COAST":
			state = OrbitMathScript.propagate(state, mu(), dt)
			if burn.get("active", false) and time >= float(burn.get("start_time", INF)) - 1e-6:
				_begin_burn_phase("DEORBIT_BURN")
		"DEORBIT_BURN":
			var done_de := _burn_step(dt)
			if done_de:
				_finish_deorbit_burn()
		"ENTRY_COAST":
			state = OrbitMathScript.propagate(state, mu(), dt)
			if _in_atmosphere() or altitude() <= atmosphere_top():
				phase = "ENTRY"
				warp_multiplier = 1.0
				entry_tracking = {"active": true, "t0": time, "alt0": altitude(), "speed0": OrbitMathScript.speed(state), "downrange_m": 0.0, "min_alt_m": altitude(), "peak_speed_mps": OrbitMathScript.speed(state)}
				_log("entry_interface", {"altitude_m": altitude(), "speed_mps": OrbitMathScript.speed(state)})
				_refresh_events()
		"ENTRY":
			_entry_step(dt)
		_:
			pass

func _finish_deorbit_burn() -> void:
	burn = {}
	warp_multiplier = 1.0
	phase = "ENTRY_COAST"
	_refresh_events()

func _fail_orbit(reason: String) -> void:
	failure_reason = reason
	ship_final = "ORBIT_FAILED" if reason == "OUT_OF_FUEL" else "FAILED"
	phase = "FAILED"
	warp_multiplier = 1.0
	_log("orbit_failed", {"reason": reason, "altitude_m": altitude(), "speed_mps": OrbitMathScript.speed(state)})

func _plan_circularize_burn() -> void:
	warp_multiplier = 1.0
	var el := elements()
	if not bool(el.valid) or bool(el.hyperbolic):
		_fail_orbit("NO_ORBIT")
		return
	var a := float(el.a)
	var e := float(el.e)
	var n := sqrt(mu() / (a * a * a))
	var E0 := 2.0 * atan2(sqrt(1.0 - e) * sin(float(el.nu) * 0.5), sqrt(1.0 + e) * cos(float(el.nu) * 0.5))
	var M0 := OrbitMathScript._wrap_2pi(E0 - e * sin(E0))
	var t_apo := OrbitMathScript._wrap_2pi(PI - M0) / n
	# State at apoapsis (Kepler propagation).
	var st_apo := OrbitMathScript.propagate(state, mu(), t_apo)
	var el_apo := OrbitMathScript.elements_from_state(st_apo, mu())
	var r_apo := float(el_apo.apoapsis)
	var v_apo := sqrt(mu() * maxf(0.0, 2.0 / r_apo - 1.0 / a))
	var v_circ := sqrt(mu() / r_apo)
	var dv := v_circ - v_apo
	var duration := _node_duration_for(absf(dv))
	var pd := _prograde_dir(st_apo)
	var sign_dir := 1.0 if dv >= 0.0 else -1.0
	burn = {
		"active": true, "type": "circularize", "dv": absf(dv), "achieved": 0.0,
		"start_time": time + t_apo - duration * 0.5,
		"t_apo": time + t_apo, "duration": duration,
		"dir_x": pd[0] * sign_dir, "dir_y": pd[1] * sign_dir, "dir_z": pd[2] * sign_dir,
		"r_apo": r_apo,
	}
	phase = "COAST_TO_APOAPSIS"
	_refresh_events()
	_log("plan_circularize", {"dv": absf(dv), "duration": duration, "t_apo": time + t_apo, "r_apo": r_apo})

func _finish_circularize() -> void:
	var achieved := float(burn.get("achieved", 0.0))
	var planned := float(burn.get("dv", 0.0))
	var short := achieved < planned - maxf(2.0, 0.01 * planned) or ship_prop <= 0.0 and achieved < planned - 2.0
	_log("circularize_done", {"planned_dv": planned, "achieved_dv": achieved, "fuel": ship_prop, "short": short})
	burn = {}
	warp_multiplier = 1.0
	if _is_stable():
		_mark_stable_orbit()
		return
	circularize_attempts += 1
	if short and ship_prop <= 0.0:
		_fail_orbit("OUT_OF_FUEL")
		return
	if circularize_attempts < 4 and ship_prop > 0.0:
		# Trim the remaining error with another apoapsis/periapsis burn.
		_plan_circularize_burn()
		return
	_fail_orbit("ORBIT_NOT_STABLE")

## Plan one node. time_abs is absolute session time. Delta-v components are m/s in
## the local prograde/normal/radial frame at the node state (prograde positive).
func plan_node_at_time(time_abs: float, dv_prog: float, dv_norm: float = 0.0, dv_radial: float = 0.0, kind: String = "custom") -> Dictionary:
	var dt := maxf(0.0, time_abs - time)
	var st := OrbitMathScript.propagate(state, mu(), dt)
	var pd := _prograde_dir(st)
	var nd := _normal_dir(st)
	var rd := _radial_dir(st)
	var dx: float = pd[0] * dv_prog + nd[0] * dv_norm + rd[0] * dv_radial
	var dy: float = pd[1] * dv_prog + nd[1] * dv_norm + rd[1] * dv_radial
	var dz: float = pd[2] * dv_prog + nd[2] * dv_norm + rd[2] * dv_radial
	var total := sqrt(dx * dx + dy * dy + dz * dz)
	var duration := _node_duration_for(total)
	var post := OrbitMathScript.make_state(float(st.x), float(st.y), float(st.z), float(st.vx) + dx, float(st.vy) + dy, float(st.vz) + dz)
	var post_el := OrbitMathScript.elements_from_state(post, mu())
	node = {
		"active": true, "kind": kind, "time": time_abs, "start_time": time_abs - duration * 0.5,
		"dv_prograde": dv_prog, "dv_normal": dv_norm, "dv_radial": dv_radial,
		"dv_total": total, "duration": duration, "dx": dx, "dy": dy, "dz": dz,
		"dir_x": dx / total if total > 1e-9 else 1.0,
		"dir_y": dy / total if total > 1e-9 else 0.0,
		"dir_z": dz / total if total > 1e-9 else 0.0,
		"predicted_state": post, "predicted_elements": post_el,
		"frame": frame,
	}
	_refresh_events()
	return node

func next_apoapsis_time() -> float:
	var el := elements()
	if not bool(el.valid) or bool(el.hyperbolic):
		return -1.0
	var a := float(el.a)
	var e := float(el.e)
	var n := sqrt(mu() / (a * a * a))
	var E0 := 2.0 * atan2(sqrt(1.0 - e) * sin(float(el.nu) * 0.5), sqrt(1.0 + e) * cos(float(el.nu) * 0.5))
	var M0 := OrbitMathScript._wrap_2pi(E0 - e * sin(E0))
	return time + OrbitMathScript._wrap_2pi(PI - M0) / n

func next_periapsis_time() -> float:
	var el := elements()
	if not bool(el.valid) or bool(el.hyperbolic):
		return -1.0
	var a := float(el.a)
	var e := float(el.e)
	var n := sqrt(mu() / (a * a * a))
	var E0 := 2.0 * atan2(sqrt(1.0 - e) * sin(float(el.nu) * 0.5), sqrt(1.0 + e) * cos(float(el.nu) * 0.5))
	var M0 := OrbitMathScript._wrap_2pi(E0 - e * sin(E0))
	return time + OrbitMathScript._wrap_2pi(OrbitMathScript.TWO_PI - M0) / n

## One-tap Circularize: node at the next apoapsis (or periapsis when apoapsis is
## lower than periapsis), prograde or retrograde to match the target altitude.
func plan_circularize_node(target_alt: float = -1.0, capture: bool = false) -> Dictionary:
	var tgt := target_alt if target_alt >= 0.0 else target_altitude
	if frame == "moon" and target_alt < 0.0:
		tgt = target_body_altitude
	var el := elements()
	if not bool(el.valid):
		return {}
	var r_target := body_radius() + tgt
	if capture or bool(el.hyperbolic) or float(el.apoapsis) == INF:
		# Arrival capture: burn at periapsis to reach circular speed at the target
		# body altitude (retrograde when the arrival speed is above circular).
		var t_peri := next_periapsis_time()
		var st_peri := OrbitMathScript.propagate(state, mu(), maxf(0.0, t_peri - time))
		var v_peri := OrbitMathScript.speed(st_peri)
		var v_circ_t := sqrt(mu() / maxf(r_target, 1.0))
		node = {}
		return plan_node_at_time(t_peri, v_circ_t - v_peri, 0.0, 0.0, "circularize")
	var r_apo := float(el.apoapsis)
	var t_apo := next_apoapsis_time()
	var st_apo := OrbitMathScript.propagate(state, mu(), maxf(0.0, t_apo - time))
	var v_now := OrbitMathScript.speed(st_apo)
	var v_circ := sqrt(mu() / maxf(r_apo, 1.0))
	# Circularize at apoapsis: burn to circular speed there.
	var dv_prog := v_circ - v_now
	if absf(r_apo - r_target) > 1000.0 and r_apo > r_target:
		# Apoapsis too high: lower the orbit from apoapsis (retrograde to target altitude).
		var a_t := 0.5 * (r_apo + r_target)
		var v_transfer := sqrt(mu() * (2.0 / r_apo - 1.0 / a_t))
		dv_prog = v_transfer - v_now
	node = {}
	return plan_node_at_time(t_apo, dv_prog, 0.0, 0.0, "circularize")

## One-tap Deorbit: retrograde node at the next apoapsis to a ~25 km periapsis.
func plan_deorbit_node(peri_alt: float = 25000.0) -> Dictionary:
	deorbit_peri_alt = peri_alt
	var el := elements()
	if not bool(el.valid) or bool(el.hyperbolic):
		return {}
	var r_apo := float(el.apoapsis)
	var r_peri := body_radius() + peri_alt
	var t_apo := next_apoapsis_time()
	var st_apo := OrbitMathScript.propagate(state, mu(), maxf(0.0, t_apo - time))
	var v_now := OrbitMathScript.speed(st_apo)
	var a_t := 0.5 * (r_apo + r_peri)
	var v_transfer := sqrt(mu() * (2.0 / r_apo - 1.0 / a_t))
	var dv_prog := v_transfer - v_now
	node = {}
	return plan_node_at_time(t_apo, dv_prog, 0.0, 0.0, "deorbit")

func cancel_node() -> void:
	node = {}
	_refresh_events()

## Cancel a transfer plan that has not departed yet (clears its departure node).
func cancel_transfer() -> void:
	if bool(transfer.get("active", false)) and not bool(transfer.get("departed", false)):
		if node.get("active", false) and bool(node.get("transfer", false)):
			node = {}
		transfer = {}
		_refresh_events()

## Cancel always: clears a planned node or aborts a node/deorbit that is still
## waiting or burning. An already-started burn keeps the delta-v achieved so far.
func cancel_execution() -> void:
	if phase in ["NODE_WAIT", "DEORBIT_COAST"]:
		burn = {}
		node = {}
		transfer["departed"] = false
		warp_multiplier = 1.0
		if _is_stable():
			_mark_stable_orbit()
		else:
			phase = "COAST_FREE"
		_refresh_events()
	elif phase == "NODE_BURN":
		burn = {}
		node = {}
		warp_multiplier = 1.0
		phase = "COAST_FREE"
		_refresh_events()

## Execute the active node: coast to (node_time - duration/2), burn along the
## planned inertial direction at full throttle, cut at the planned delta-v.
func execute_node() -> bool:
	if not node.get("active", false):
		return false
	var n := node.duplicate(true)
	n["active"] = false
	burn = {
		"active": true, "type": "node", "dv": float(n.get("dv_total", 0.0)), "achieved": 0.0,
		"start_time": float(n.get("start_time", time)), "node_time": float(n.get("time", time)),
		"duration": float(n.get("duration", 0.0)), "m0": mass(),
		"dir_x": float(n.get("dir_x", 1.0)), "dir_y": float(n.get("dir_y", 0.0)), "dir_z": float(n.get("dir_z", 0.0)),
		"node": n,
	}
	phase = "NODE_WAIT"
	warp_multiplier = 1.0
	_log("node_execute", {"dv": float(burn.get("dv", 0.0)), "time": float(n.get("time", time)), "duration": float(burn.get("duration", 0.0)), "kind": str(n.get("kind", "custom"))})
	_refresh_events()
	return true

func _finish_node_burn() -> void:
	var achieved := float(burn.get("achieved", 0.0))
	var planned := float(burn.get("dv", 0.0))
	var tol := maxf(2.0, 0.01 * planned)
	var short := achieved < planned - tol
	var n: Dictionary = burn.get("node", {})
	var kind := str(n.get("kind", "custom"))
	var predicted: Dictionary = n.get("predicted_elements", {})
	var actual := elements()
	# Propagate the impulsive prediction to the actual time for comparison.
	var pred_state_now := OrbitMathScript.propagate(n.get("predicted_state", state), mu(), maxf(0.0, time - float(n.get("time", time))))
	var pred_el_now := OrbitMathScript.elements_from_state(pred_state_now, mu())
	var record := {
		"kind": kind, "planned_dv": planned, "achieved_dv": achieved, "short": short,
		"fuel": ship_prop, "predicted_apoapsis_m": float(pred_el_now.get("apoapsis", 0.0)),
		"predicted_periapsis_m": float(pred_el_now.get("periapsis", 0.0)),
		"actual_apoapsis_m": float(actual.get("apoapsis", 0.0)),
		"actual_periapsis_m": float(actual.get("periapsis", 0.0)),
		"predicted_state": pred_state_now, "predicted_elements": pred_el_now,
	}
	_log("node_result", record)
	burn = {}
	node = {}
	warp_multiplier = 1.0
	_refresh_events()
	if short and ship_prop <= 0.0:
		# Honest shortfall: the burn could not be completed.
		_fail_orbit("OUT_OF_FUEL")
		return
	if kind == "deorbit":
		phase = "ENTRY_COAST"
		_refresh_events()
		return
	if _is_stable() and kind != "custom":
		_mark_stable_orbit()
		return
	phase = "COAST_FREE"
	if frame == "earth" and target_id != "" and target_id != primary_id:
		_try_soi_entry()

## Plan a Hohmann transfer to a circular altitude around the current primary.
func plan_transfer_to_altitude(alt_m: float) -> Dictionary:
	var el := elements()
	var r1 := float(el.a) if bool(el.valid) and not bool(el.circular) else OrbitMathScript.radius(state)
	var r2 := body_radius() + alt_m
	var h := OrbitMathScript.hohmann(mu(), r1, r2)
	var p2 := OrbitMathScript.period_for_a(mu(), r2)
	var phase_now := OrbitMathScript.phase_angle_xy(state)
	var wait := OrbitMathScript.next_window(phase_now, float(h.phase_angle_rad), p2, 10.0)
	transfer = {
		"active": true, "target_type": "altitude", "target_id": str(primary.get("id", "earth")),
		"r1": r1, "r2": r2, "dv1": float(h.dv1), "dv2": float(h.dv2),
		"transfer_time": float(h.transfer_time), "phase_angle_deg": float(h.phase_angle_deg),
		"wait_time": wait, "approximate": false, "departed": false,
		"altitude_km": alt_m / 1000.0, "next_window_s": wait,
	}
	return transfer.duplicate(true)

## Plan an Earth->Moon transfer: departure node at the next matching window and a
## patched-conic Earth->Moon path with SOI markers.
func plan_transfer_to_moon(alt_moon: float = 100000.0) -> Dictionary:
	target_body_altitude = alt_moon
	var el := elements()
	var r1 := float(el.a) if bool(el.valid) and not bool(el.circular) else OrbitMathScript.radius(state)
	var r2 := float(target.get("orbit_radius_m", 384400000.0))
	var h := OrbitMathScript.hohmann(mu(), r1, r2)
	var t_moon := float(target.get("orbit_period_s", 2359041.4566))
	var n1 := sqrt(mu() / (r1 * r1 * r1))
	var n_moon := OrbitMathScript.TWO_PI / maxf(t_moon, 1.0)
	var phase_now := OrbitMathScript.phase_angle_xy(state)
	# Vessel must arrive opposite its departure point when the Moon is there:
	# phase0 + n1*w = n_moon*(w + T) - pi  (mod 2pi).
	var rhs := n_moon * float(h.transfer_time) - PI - phase_now
	var denom := n1 - n_moon
	var wait := 0.0
	var synodic := 0.0
	if absf(denom) > 1e-15:
		synodic = OrbitMathScript.TWO_PI / denom
		wait = fposmod(rhs / denom, synodic)
		if wait <= 1e-6:
			wait += synodic
	if wait > 10.0 * maxf(t_moon, 1.0):
		wait = -1.0
	transfer = {
		"active": true, "target_type": "body", "target_id": "moon",
		"r1": r1, "r2": r2, "dv1": float(h.dv1), "dv2": 0.0,
		"transfer_time": float(h.transfer_time), "phase_angle_deg": float(h.phase_angle_deg),
		"wait_time": wait, "approximate": false, "departed": false,
		"altitude_km": alt_moon / 1000.0, "next_window_s": wait,
		"capture_altitude_m": alt_moon,
	}
	return transfer.duplicate(true)

## Plan the active transfer: creates the departure node at the next window and
## stores the predicted patched-conic path / SOI markers.
func plan_transfer() -> Dictionary:
	if not transfer.get("active", false):
		return {}
	var wait := float(transfer.get("wait_time", -1.0))
	if wait < 0.0:
		return {}
	var dep_time := time + wait
	var dv1 := float(transfer.get("dv1", 0.0))
	var n := plan_node_at_time(dep_time, dv1, 0.0, 0.0, "transfer_departure")
	n["transfer"] = true
	node = n
	transfer["departure_time"] = dep_time
	transfer["departure_node"] = true
	# Predicted path after the impulsive departure burn.
	var st_dep := OrbitMathScript.propagate(state, mu(), wait)
	var pd := _prograde_dir(st_dep)
	var post := OrbitMathScript.make_state(float(st_dep.x), float(st_dep.y), float(st_dep.z), float(st_dep.vx) + pd[0] * dv1, float(st_dep.vy) + pd[1] * dv1, float(st_dep.vz) + pd[2] * dv1)
	transfer["predicted_post_burn"] = post
	if str(transfer.get("target_type", "")) == "body" and target_id == "moon":
		var tr := OrbitMathScript.patched_conic_trace(post, primary, target, 10.0 * 86400.0, 3, dep_time)
		transfer["patched_events"] = tr.events
		var soi_t := -1.0
		for ev in tr.events:
			if str(ev.type) == "soi_entry":
				soi_t = float(ev.time)
				break
		transfer["soi_entry_time"] = soi_t
	_refresh_events()
	return transfer.duplicate(true)

func _try_soi_entry() -> void:
	if frame != "earth" or target_id == "" or target_id == primary_id:
		return
	var orb_r := float(target.get("orbit_radius_m", 0.0))
	var orb_t := float(target.get("orbit_period_s", 0.0))
	var soi := float(target.get("soi_radius", 0.0))
	if orb_r <= 0.0 or orb_t <= 0.0 or soi <= 0.0:
		return
	var body_st := OrbitMathScript.circular_body_state(mu(), orb_r, orb_t, time)
	var rel := OrbitMathScript._subtract_state(state, body_st)
	var d := OrbitMathScript.radius(rel)
	if d <= soi:
		# Enter the target body's frame: add/subtract the primary velocity.
		var prev_frame := frame
		var new_body := target_id
		frame = new_body
		primary_id = new_body
		target_id = ""
		_configure_bodies()
		state = rel
		_log("soi_entry", {"body": new_body, "distance_m": d, "v_rel": OrbitMathScript.speed(rel), "prev_frame": prev_frame})
		warp_multiplier = 1.0
		_refresh_events()
		if phase == "COAST_FREE" or phase == "STABLE_ORBIT":
			ship_final = ""
			phase = "COAST_FREE"
			_refresh_events()

## Run the return-to-landing capture: called when the ship reaches the entry
## handoff altitude. The Jolt layer takes over the final belly-flop and landing.
func _entry_step(dt: float) -> void:
	warp_multiplier = 1.0
	var r := OrbitMathScript.radius(state)
	var alt := r - body_radius()
	var vmag := OrbitMathScript.speed(state)
	if alt <= 0.0:
		failure_reason = "IMPACT"
		ship_final = "CRASH"
		phase = "FAILED"
		_log("entry_impact", {"time": time, "speed_mps": vmag})
		return
	# Drag on the belly (heat shield forward, engine off).
	var rho := 0.0
	if not bool(primary.get("airless", false)):
		var H := maxf(1.0, float(primary.get("scale_height", 7500.0)))
		rho = float(primary.get("surface_density", 1.225)) * exp(-maxf(0.0, alt) / H)
	var area := 450.0 * maxf(0.5, ship_height_factor())
	var cd := 1.3
	var accel := 0.0
	if rho > 1e-9 and vmag > 0.5:
		accel = 0.5 * rho * vmag * vmag * cd * area / maxf(mass(), 1.0)
	var vx := float(state.vx); var vy := float(state.vy); var vz := float(state.vz)
	var ax := 0.0; var ay := 0.0; var az := 0.0
	if accel > 0.0:
		ax = -vx / vmag * accel
		ay = -vy / vmag * accel
		az = -vz / vmag * accel
	state = _integrate(state, mu(), ax, ay, az, dt)
	# Track downrange traveled since entry interface.
	if entry_tracking.get("active", false):
		var cur := OrbitMathScript.propagate(state, mu(), 0.0)
		entry_tracking["downrange_m"] = entry_tracking.get("downrange_m", 0.0) + vmag * dt
		entry_tracking["min_alt_m"] = minf(float(entry_tracking.get("min_alt_m", alt)), alt)
		entry_tracking["peak_speed_mps"] = maxf(float(entry_tracking.get("peak_speed_mps", 0.0)), vmag)
	if alt <= ENTRY_HANDOFF_ALT:
		entry_handoff = {
			"altitude_m": alt,
			"speed_mps": OrbitMathScript.speed(state),
			"state": OrbitMathScript.state_copy(state),
			"time": time,
			"frame": frame,
			"downrange_m": float(entry_tracking.get("downrange_m", 0.0)),
		}
		phase = "ENTRY_HANDOFF"
		ship_final = ""
		warp_multiplier = 1.0
		_log("entry_handoff", {"altitude_m": alt, "speed_mps": OrbitMathScript.speed(state), "time": time})

var entry_tracking: Dictionary = {}
var ship_height_m: float = 86.0
func ship_height_factor() -> float:
	return ship_height_m / 50.0

## Execute deorbit from stable orbit (one tap): plan + run the retrograde node.
func deorbit(peri_alt: float = 25000.0) -> bool:
	if not node.get("active", false):
		plan_deorbit_node(peri_alt)
	if not node.get("active", false):
		return false
	return execute_node()

## Convenience for tests and the game: advance until the given phase or final
## state, using analytic warp when coasting unless fixed_warp is set.
func run_until(phase_is: String, max_sim_s: float = 20000.0, dt: float = TICK, warp: float = 1.0) -> bool:
	var guard := 0
	var max_guard := int(max_sim_s / maxf(dt, 1e-6)) + 100
	if warp > 1.0:
		max_guard = int(max_sim_s / maxf(dt, 1e-6)) + 100
	if warp > 4.0:
		set_warp(warp)
	while phase != phase_is and ship_final == "" and guard < max_guard:
		if time > max_sim_s:
			break
		advance(dt)
		guard += 1
		if warp > 4.0 and warp_multiplier <= 1.0:
			# Warp stopped at an event/node: re-engage when it is safe.
			set_warp(warp)
	return phase == phase_is

func run_until_final(max_sim_s: float = 20000.0, dt: float = TICK, warp: float = 100000.0) -> bool:
	var guard := 0
	var max_guard := 20000000
	if warp > 4.0:
		set_warp(warp)
	while ship_final == "" and phase not in ["LANDED", "FAILED", "ENTRY_HANDOFF"] and guard < max_guard:
		if time > max_sim_s:
			break
		advance(dt)
		guard += 1
		if warp > 4.0 and warp_multiplier <= 1.0 and _coasting_ok():
			set_warp(warp)
	return ship_final != "" or phase in ["LANDED", "FAILED", "ENTRY_HANDOFF"]
