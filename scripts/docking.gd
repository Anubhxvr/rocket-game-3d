class_name Docking
extends RefCounted
## Round 26 docking target selection, planner, autopilot, terminal RCS and
## dock/undock assembly state. Pure helpers are headless-testable; GameManager
## drives the live active craft and the passive target proxy.

const RailsScript = preload("res://scripts/craft_rails.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const TimeSkipScript = preload("res://scripts/time_skip.gd")
const PartsScript = preload("res://scripts/craft_parts.gd")
const StoreScript = preload("res://scripts/craft_store.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

const MAX_ECC := 0.1
const MAX_PLANE_DEG := 5.0
const MAX_PHASE_ORBITS := 6
const MAX_WAIT_S := 86400.0
const MAX_TARGET_SPIN_DPS := 2.0
const PAIR_MIN_M := 250.0
const RESERVE_FRAC := 0.2
const WEAK_BURN_FRAC := 0.10
const BURN_LEAD_S := 1.0
const STANDOFF_M := 100.0
const CONTACT_M := 0.2
const CLOSE_100_S = 1.0
const CLOSE_10_S = 0.3
const CLOSE_CONTACT_S = 0.2
const CAPTURE_SPEED = 0.2
const CAPTURE_LATERAL = 0.15
const CAPTURE_AXIS_DEG = 5.0
const ABORT_AXIS_DEG = 15.0
const ABORT_CLOSE_FACTOR = 1.2
const MISS_TOL_M := 50.0
const SEPARATION_MPS := 0.5


static func _fail(reason: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "reason": reason, "craft_intact": true, "aborted": false}
	for k in extra.keys():
		out[k] = extra[k]
	return out


static func _states(fleet, active_id: String, target_id: String, ut: float) -> Dictionary:
	var a: Dictionary = fleet.get_craft(active_id)
	var b: Dictionary = fleet.get_craft(target_id)
	return {
		"active": a, "target": b,
		"sa": RailsScript.state_for_craft(a, ut) if not a.is_empty() else {},
		"sb": RailsScript.state_for_craft(b, ut) if not b.is_empty() else {},
	}


static func _wrap2pi(a: float) -> float:
	var out := fmod(a, TAU)
	if out < 0.0:
		out += TAU
	return out


static func _wrap_pi(a: float) -> float:
	var out := _wrap2pi(a)
	if out > PI:
		out -= TAU
	return out


static func _angle_deg(s: Dictionary) -> float:
	return rad_to_deg(atan2(float(s.get("y", 0.0)), float(s.get("x", 0.0))))


static func _sub_state(a: Dictionary, b: Dictionary) -> Dictionary:
	return OrbitMathScript.make_state(
		float(a.get("x", 0.0)) - float(b.get("x", 0.0)),
		float(a.get("y", 0.0)) - float(b.get("y", 0.0)),
		float(a.get("z", 0.0)) - float(b.get("z", 0.0)),
		float(a.get("vx", 0.0)) - float(b.get("vx", 0.0)),
		float(a.get("vy", 0.0)) - float(b.get("vy", 0.0)),
		float(a.get("vz", 0.0)) - float(b.get("vz", 0.0)))


static func _distance(a: Dictionary, b: Dictionary) -> float:
	return OrbitMathScript.radius(_sub_state(a, b))


static func _rel_speed(a: Dictionary, b: Dictionary) -> float:
	var d := _sub_state(a, b)
	return sqrt(float(d.get("vx", 0.0)) * float(d.get("vx", 0.0)) + float(d.get("vy", 0.0)) * float(d.get("vy", 0.0)) + float(d.get("vz", 0.0)) * float(d.get("vz", 0.0)))


## Apply the plane match plus tangential delta-v at the burn node, in the
## target orbit plane. The total adds the plane-match dv separately.
static func _burn_state(state: Dictionary, node_time: float, target: Dictionary, target_epoch: float, mu: float, dv: float) -> Dictionary:
	var out := (state as Dictionary).duplicate(true)
	var sb: Dictionary = RailsScript.state_at(target.get("orbit", {}) as Dictionary, float(target.get("epoch", target_epoch)), node_time, mu)
	var rx := float(state.get("x", 0.0)); var ry := float(state.get("y", 0.0)); var rz := float(state.get("z", 0.0))
	var bx := float(sb.get("x", 0.0)); var by := float(sb.get("y", 0.0)); var bz := float(sb.get("z", 0.0))
	var bvx := float(sb.get("vx", 0.0)); var bvy := float(sb.get("vy", 0.0)); var bvz := float(sb.get("vz", 0.0))
	var hx := by * bvz - bz * bvy; var hy := bz * bvx - bx * bvz; var hz := bx * bvy - by * bvx
	var hm := sqrt(hx * hx + hy * hy + hz * hz)
	if hm <= 1e-12:
		return apply_tangential_dv(state, dv)
	hx /= hm; hy /= hm; hz /= hm
	var tx := hy * rz - hz * ry; var ty := hz * rx - hx * rz; var tz := hx * ry - hy * rx
	var tm := sqrt(tx * tx + ty * ty + tz * tz)
	if tm <= 1e-12:
		return apply_tangential_dv(state, dv)
	tx /= tm; ty /= tm; tz /= tm
	var vx := float(state.get("vx", 0.0)); var vy := float(state.get("vy", 0.0)); var vz := float(state.get("vz", 0.0))
	var speed := sqrt(vx * vx + vy * vy + vz * vz)
	if tx * vx + ty * vy + tz * vz < 0.0:
		tx = -tx; ty = -ty; tz = -tz
	var new_speed: float = maxf(0.0, speed + dv)
	out["vx"] = tx * new_speed; out["vy"] = ty * new_speed; out["vz"] = tz * new_speed
	return out


## Apply a prograde/retrograde tangential delta-v at the current state.
static func apply_tangential_dv(state: Dictionary, dv: float) -> Dictionary:
	var out := (state as Dictionary).duplicate(true)
	var rx := float(state.get("x", 0.0)); var ry := float(state.get("y", 0.0)); var rz := float(state.get("z", 0.0))
	var vx := float(state.get("vx", 0.0)); var vy := float(state.get("vy", 0.0)); var vz := float(state.get("vz", 0.0))
	var hx := ry * vz - rz * vy
	var hy := rz * vx - rx * vz
	var hz := rx * vy - ry * vx
	var tx := hy * rz - hz * ry
	var ty := hz * rx - hx * rz
	var tz := hx * ry - hy * rx
	var tm := sqrt(tx * tx + ty * ty + tz * tz)
	if tm <= 1e-12:
		return out
	tx /= tm; ty /= tm; tz /= tm
	out["vx"] = vx + tx * dv
	out["vy"] = vy + ty * dv
	out["vz"] = vz + tz * dv
	return out


## Compatibility/refusal checks. Returns ok plus selected nearest open ports.
static func check_compatibility(fleet, active_id: String, target_id: String, ctx: Dictionary = {}) -> Dictionary:
	if fleet == null:
		return _fail("Can't dock: no fleet.")
	var a: Dictionary = fleet.get_craft(active_id)
	var b: Dictionary = fleet.get_craft(target_id)
	if a.is_empty():
		return _fail("Can't dock: no active craft.")
	if b.is_empty():
		return _fail("Can't dock: choose a target craft first.")
	if active_id == target_id:
		return _fail("Can't dock: choose another craft as target.")
	var ut := float(ctx.get("ut", fleet.data.get("ut", 0.0)))
	var body_a := str(a.get("body", "earth"))
	var body_b := str(b.get("body", "earth"))
	if body_a != body_b:
		return _fail("Can't dock: the craft are around different worlds.")
	if str(b.get("mode", "")) == "landed":
		return _fail("Can't dock: the target is landed.")
	if str(b.get("mode", "")) != "orbit":
		return _fail("Can't dock: the target is not in orbit.")
	if str(a.get("mode", "")) != "orbit":
		return _fail("Can't dock: your craft is not in orbit.")
	var mu: float = RailsScript.body_mu(body_a)
	var rails_a: Dictionary = RailsScript.elements_from_state(RailsScript.state_for_craft(a, ut), mu)
	var rails_b: Dictionary = RailsScript.elements_from_state(RailsScript.state_for_craft(b, ut), mu)
	var el_a: Dictionary = rails_a.get("elements", {}) if rails_a.get("elements", {}) is Dictionary else {}
	var el_b: Dictionary = rails_b.get("elements", {}) if rails_b.get("elements", {}) is Dictionary else {}
	if not bool(rails_a.get("valid", false)) or not bool(rails_b.get("valid", false)) or el_a.is_empty() or el_b.is_empty():
		return _fail("Can't dock: orbit data is not valid.")
	if not RailsScript.safe_orbit(a):
		return _fail("Can't dock: your craft is not in a stable orbit.")
	var r_body: float = RailsScript.body_radius(body_a)
	var atm_top: float = RailsScript.body_atmosphere_top(body_a)
	var rp_b: float = float(el_b.get("periapsis", 0.0))
	if rp_b <= r_body or bool(el_b.get("hyperbolic", false)):
		return _fail("Can't dock: the target is suborbital.")
	if rp_b <= r_body + maxf(0.0, atm_top) and atm_top > 0.0:
		return _fail("Can't dock: the target is in the atmosphere.")
	if not RailsScript.safe_orbit(b):
		return _fail("Can't dock: the target is suborbital.")
	if float(el_a.get("e", 0.0)) > MAX_ECC or float(el_b.get("e", 0.0)) > MAX_ECC:
		return _fail("Can't dock: eccentricity is over 0.10.")
	var di_deg: float = absf(rad_to_deg(float(el_a.get("i", 0.0)) - float(el_b.get("i", 0.0))))
	if di_deg > MAX_PLANE_DEG:
		return _fail("Can't dock: plane difference is over 5 deg. Match planes first.")
	var has_rcs_a: bool = bool(ctx.get("has_rcs", PartsScript.craft_has_rcs(a)))
	var has_rcs_b: bool = bool(ctx.get("target_has_rcs", PartsScript.craft_has_rcs(b)))
	if not has_rcs_a:
		return _fail("Can't dock: your craft has no RCS.")
	if not has_rcs_b:
		return _fail("Can't dock: the target has no RCS.")
	var fuel_a = ctx.get("rcs_fuel", PartsScript.craft_has_rcs_fuel(a))
	var fuel_b = ctx.get("target_rcs_fuel", PartsScript.craft_has_rcs_fuel(b))
	if not _fuel_ok(fuel_a):
		return _fail("Can't dock: your craft has no RCS fuel.")
	if not _fuel_ok(fuel_b):
		return _fail("Can't dock: the target has no RCS fuel.")
	var a_ports: Array = PartsScript.open_ports(a)
	var b_ports: Array = PartsScript.open_ports(b)
	if a_ports.is_empty() or b_ports.is_empty():
		return _fail("Can't dock: no compatible open port on both craft.")
	if float(ctx.get("target_spin_dps", 0.0)) > MAX_TARGET_SPIN_DPS:
		return _fail("Can't dock: target spin is over 2 deg/s.")
	var sa: Dictionary = RailsScript.state_for_craft(a, ut)
	var sb: Dictionary = RailsScript.state_for_craft(b, ut)
	for raw in fleet.craft_list():
		var c: Dictionary = raw
		var cid := str(c.get("id", ""))
		if cid == active_id or cid == target_id or str(c.get("mode", "")) != "orbit":
			continue
		if body_a != str(c.get("body", "")):
			continue
		var sc: Dictionary = RailsScript.state_for_craft(c, ut)
		if _distance(sa, sc) < PAIR_MIN_M or _distance(sb, sc) < PAIR_MIN_M:
			return _fail("Can't dock: another craft is within 250 m.")
	var dir_a := Vector3(float(sb.get("x", 0.0)) - float(sa.get("x", 0.0)), float(sb.get("y", 0.0)) - float(sa.get("y", 0.0)), 0.0)
	if dir_a.length() < 1e-9:
		dir_a = Vector3.RIGHT
	dir_a = dir_a.normalized()
	var port_a: Dictionary = PartsScript.nearest_open_port(a, dir_a)
	var port_b: Dictionary = PartsScript.nearest_open_port(b, -dir_a)
	var cand_data := _candidate_data(el_a, el_b, sa, sb, ut, mu, body_a)
	if not bool(cand_data.get("ok", false)):
		return _fail(str(cand_data.get("reason", "Can't dock: no transfer solution.")))
	return {
		"ok": true, "reason": "", "ut": ut, "body": body_a, "mu": mu,
		"active": a, "target": b, "active_state": sa, "target_state": sb,
		"el_a": el_a, "el_b": el_b, "di_deg": di_deg,
		"ports_a": a_ports, "ports_b": b_ports,
		"port_a": port_a, "port_b": port_b,
		"candidates": cand_data.get("candidates", []),
		"craft_intact": true,
	}


static func _fuel_ok(v) -> bool:
	if v is bool:
		return bool(v)
	if v is int or v is float:
		return float(v) > 0.0
	return false


static func _candidate_data(el_a: Dictionary, el_b: Dictionary, sa: Dictionary, sb: Dictionary, ut: float, mu: float, body: String) -> Dictionary:
	var a_a: float = float(el_a.get("a", 0.0))
	var e_a: float = float(el_a.get("e", 0.0))
	var r1: float = OrbitMathScript.radius(sa)
	var r2: float = OrbitMathScript.radius(sb)
	if a_a <= 0.0 or r1 <= 0.0 or r2 <= 0.0:
		return {"ok": false, "reason": "Can't dock: orbit data is not valid."}
	var period: float = TAU * sqrt(a_a * a_a * a_a / mu)
	var a_b: float = float(el_b.get("a", a_a))
	var target_period: float = TAU * sqrt(maxf(1.0, a_b) * maxf(1.0, a_b) * maxf(1.0, a_b) / mu)
	var cands: Array = []
	var same_orbit: bool = absf(r2 - r1) <= maxf(1000.0, 0.001 * maxf(r1, r2))
	if same_orbit:
		var theta := _wrap_pi(atan2(float(sb.get("y", 0.0)), float(sb.get("x", 0.0))) - atan2(float(sa.get("y", 0.0)), float(sa.get("x", 0.0))))
		var r_safe: float = RailsScript.body_radius(body) + maxf(1000.0, RailsScript.body_atmosphere_top(body))
		var found := false
		for k in range(1, MAX_PHASE_ORBITS + 1):
			var ratio: float = 1.0 - theta / (TAU * float(k))
			if ratio <= 0.05:
				continue
			var t_ph: float = target_period * ratio
			var a_ph: float = pow(maxf(1.0, mu * (t_ph / TAU) * (t_ph / TAU)), 1.0 / 3.0)
			var rp_ph: float = a_ph * (1.0 - e_a)
			if rp_ph <= r_safe:
				continue
			if float(k) * t_ph > MAX_WAIT_S:
				continue
			# Round 43: use the real current speed, not the circular approximation.
			var v_now: float = OrbitMathScript.speed(sa)
			var v_ph: float = sqrt(maxf(0.0, mu * (2.0 / r1 - 1.0 / a_ph)))
			var dv1: float = absf(v_ph - v_now)
			var ahead_deg: float = rad_to_deg(_wrap2pi(theta))
			cands.append({
				"kind": "phasing", "k": k, "wait_s": 0.0, "trip_s": float(k) * t_ph,
				"dv1": dv1, "dv2": dv1, "dv_transfer": 2.0 * dv1,
				"a_ph": a_ph, "T_ph": t_ph, "theta_signed": theta,
				"target_ahead_deg": ahead_deg, "rp_ph": rp_ph,
				"burn_sign": -1.0 if theta >= 0.0 else 1.0,
				"period": period, "total_time_s": float(k) * t_ph,
			})
			found = true
			break
		if not found:
			return {"ok": false, "reason": "Can't dock: phasing needs more than 6 orbits or a wait over 24 h."}
	else:
		var a_t: float = 0.5 * (r1 + r2)
		var t_h: float = PI * sqrt(a_t * a_t * a_t / mu)
		var n1: float = sqrt(mu / (r1 * r1 * r1))
		var n2: float = sqrt(mu / (r2 * r2 * r2))
		var ang_a: float = atan2(float(sa.get("y", 0.0)), float(sa.get("x", 0.0)))
		var ang_b: float = atan2(float(sb.get("y", 0.0)), float(sb.get("x", 0.0)))
		var theta0: float = _wrap2pi(ang_b - ang_a)
		var theta_star: float = PI - n2 * t_h
		var denom: float = n2 - n1
		var wait_s := 0.0
		if absf(denom) > 1e-14:
			var t0: float = (theta_star - theta0) / denom
			var syn: float = TAU / absf(denom)
			wait_s = fposmod(t0, syn)
		var v1: float = sqrt(mu / r1)
		var v2: float = sqrt(mu / r2)
		var vt1: float = sqrt(maxf(0.0, mu * (2.0 / r1 - 1.0 / a_t)))
		var vt2: float = sqrt(maxf(0.0, mu * (2.0 / r2 - 1.0 / a_t)))
		var dv1: float = absf(vt1 - v1)
		var dv2: float = absf(v2 - vt2)
		var ahead_deg: float = rad_to_deg(theta0)
		cands.append({
			"kind": "hohmann", "k": 0, "wait_s": wait_s, "trip_s": t_h,
			"dv1": dv1, "dv2": dv2, "dv_transfer": dv1 + dv2,
			"target_ahead_deg": ahead_deg, "theta_star_deg": rad_to_deg(_wrap2pi(theta_star)),
			"theta0": theta0, "theta_star": theta_star, "syn_s": TAU / maxf(absf(denom), 1e-14),
			"burn_sign": 1.0 if r2 >= r1 else -1.0, "period": period,
			"total_time_s": wait_s + t_h,
		})
		if wait_s > MAX_WAIT_S:
			return {"ok": false, "reason": "Can't dock: phasing needs more than 6 orbits or a wait over 24 h."}
	if cands.is_empty():
		return {"ok": false, "reason": "Can't dock: phasing needs more than 6 orbits or a wait over 24 h."}
	return {"ok": true, "candidates": cands}


## Pick lowest total change; ties go to the shorter time.
static func choose_candidate(candidates: Array) -> Dictionary:
	var best: Dictionary = {}
	for raw in candidates:
		var c: Dictionary = raw
		if not bool(c.get("valid", true)):
			continue
		if best.is_empty():
			best = c
			continue
		var dt: float = float(c.get("dv_total", 0.0))
		var bt: float = float(best.get("dv_total", 0.0))
		var tt: float = float(c.get("total_time_s", 0.0))
		var btt: float = float(best.get("total_time_s", 0.0))
		if dt < bt - 1e-9 or (absf(dt - bt) <= 1e-9 and tt < btt - 1e-9):
			best = c
	return best


## Plane match burn: dv = 2 v sin(di/2), used only for di <= 5 deg.
static func plane_match_dv(speed_mps: float, di_deg: float) -> float:
	if di_deg <= 0.0:
		return 0.0
	return 2.0 * speed_mps * sin(deg_to_rad(di_deg) * 0.5)


static func closing_limit(distance_m: float) -> float:
	if distance_m <= CONTACT_M:
		return CLOSE_CONTACT_S
	if distance_m < 10.0:
		return CLOSE_10_S
	return CLOSE_100_S


static func can_capture(rel_speed: float, lateral_offset: float, axis_error_deg: float) -> bool:
	return rel_speed <= CAPTURE_SPEED + 1e-9 and lateral_offset <= CAPTURE_LATERAL + 1e-9 and axis_error_deg <= CAPTURE_AXIS_DEG + 1e-9


## Round 41: a physical touch is a capture only when both faces are open
## ports and the existing terminal rule passes. Hull, fin and tank-side touch
## is a collision, even when the speed and angle numbers would pass.
static func contact_outcome(face_a: String, face_b: String, rel_speed: float, lateral_offset: float, axis_error_deg: float) -> Dictionary:
	if face_a != "port" or face_b != "port":
		return {"capture": false, "collision": true, "reason": "Hull contact, not a port capture."}
	if can_capture(rel_speed, lateral_offset, axis_error_deg):
		return {"capture": true, "collision": false, "reason": "Port faces meet within the capture rule."}
	return {"capture": false, "collision": true, "reason": "Port contact is outside the capture rule."}


static func _terminal_defaults(st: Dictionary = {}) -> Dictionary:
	var d := {
		"distance": 100.0, "closing_speed": 0.0, "lateral_offset": 0.0,
		"axis_error_deg": 0.0, "rcs_fuel": 10.0, "manual_input": false,
		"stop": false, "collision_predicted": false,
	}
	for k in st.keys():
		d[k] = st[k]
	return d


## Plain abort reason or empty string. Manual mode uses manual input as control,
## not as an auto-mode takeover abort.
static func check_abort(st: Dictionary, mode: String = "auto") -> String:
	var s := _terminal_defaults(st)
	if bool(s.get("stop", false)):
		return "pilot pressed Stop"
	if float(s.get("axis_error_deg", 0.0)) > ABORT_AXIS_DEG:
		return "alignment is over 15 deg"
	var dist := float(s.get("distance", 100.0))
	var limit := closing_limit(dist)
	if float(s.get("closing_speed", 0.0)) > limit * ABORT_CLOSE_FACTOR + 1e-9:
		return "closing speed is over the limit by more than 20%"
	if bool(s.get("collision_predicted", false)):
		return "a collision is predicted"
	if float(s.get("rcs_fuel", 0.0)) <= 0.0:
		return "RCS fuel is dry"
	if mode == "auto" and bool(s.get("manual_input", false)):
		return "manual input during Auto Dock"
	if dist <= 0.05 and not can_capture(float(s.get("closing_speed", 0.0)), float(s.get("lateral_offset", 0.0)), float(s.get("axis_error_deg", 0.0))):
		return "a collision is predicted"
	return ""


static func abort_result(reason: String, st: Dictionary = {}) -> Dictionary:
	return {
		"ok": false, "aborted": true, "craft_intact": true,
		"reason": "Docking aborted: " + reason, "stop_reason": reason,
		"state": _terminal_defaults(st),
	}


static func terminal_snapshot(st: Dictionary, plan: Dictionary = {}) -> Dictionary:
	var s := _terminal_defaults(st)
	var dist := float(s.get("distance", 0.0))
	var out := {
		"distance": dist, "closing_speed": float(s.get("closing_speed", 0.0)),
		"lateral_offset": float(s.get("lateral_offset", 0.0)),
		"axis_error_deg": float(s.get("axis_error_deg", 0.0)),
		"distance_text": "Distance %d m" % int(round(dist)),
		"closing_text": "Closing %.1f m/s" % float(s.get("closing_speed", 0.0)),
		"offset_text": "Offset %.1f m" % float(s.get("lateral_offset", 0.0)),
		"align_text": "Align %d deg" % int(round(float(s.get("axis_error_deg", 0.0)))),
	}
	if not plan.is_empty():
		out["closest_pass_text"] = str(plan.get("closest_pass_text", ""))
		out["speed_vs_target_text"] = str(plan.get("speed_vs_target_text", ""))
	return out


## Advance one terminal RCS step. Autopilot sets closing to the profile limit,
## reduces offset/alignment and burns RCS fuel. Manual mode uses input.
static func terminal_step(st: Dictionary, dt: float = 0.1, mode: String = "auto", input: Dictionary = {}) -> Dictionary:
	var s := _terminal_defaults(st)
	var before_abort := check_abort(s, mode)
	if before_abort != "":
		return abort_result(before_abort, s)
	var step_dt := clampf(dt, 0.001, 1.0)
	var dist := float(s.get("distance", 0.0))
	if mode == "manual":
		if input.has("manual_input"):
			s["manual_input"] = bool(input.get("manual_input", true))
		if input.has("closing_speed"):
			s["closing_speed"] = float(input.get("closing_speed", 0.0))
		if input.has("lateral_rate"):
			s["lateral_offset"] = maxf(0.0, float(s.get("lateral_offset", 0.0)) + float(input.get("lateral_rate", 0.0)) * step_dt)
		if input.has("align_rate_deg"):
			s["axis_error_deg"] = maxf(0.0, float(s.get("axis_error_deg", 0.0)) + float(input.get("align_rate_deg", 0.0)) * step_dt)
		if bool(input.get("stop", false)):
			s["stop"] = true
		if bool(input.get("collision_predicted", false)):
			s["collision_predicted"] = true
		if input.has("rcs_fuel"):
			s["rcs_fuel"] = float(input.get("rcs_fuel", 0.0))
	else:
		var limit := closing_limit(dist)
		var closing := float(s.get("closing_speed", limit))
		if closing < limit - 1e-9:
			closing = limit
		closing = minf(closing, limit)
		# Decelerate before crossing the 10 m and contact boundaries.
		if dist > 10.0 and dist <= 10.0 + closing * step_dt:
			closing = minf(closing, CLOSE_10_S)
		if dist > CONTACT_M and dist <= CONTACT_M + closing * step_dt:
			closing = minf(closing, CLOSE_CONTACT_S)
		if dist > STANDOFF_M:
			closing = minf(closing, CLOSE_100_S)
		s["closing_speed"] = maxf(0.0, closing)
		s["lateral_offset"] = maxf(0.0, float(s.get("lateral_offset", 0.0)) - 0.5 * step_dt)
		s["axis_error_deg"] = maxf(0.0, float(s.get("axis_error_deg", 0.0)) - 2.0 * step_dt)
	var closing_now := float(s.get("closing_speed", 0.0))
	s["distance"] = maxf(0.0, dist - closing_now * step_dt)
	if float(s.get("distance", 0.0)) <= CONTACT_M and mode == "auto":
		s["closing_speed"] = minf(float(s.get("closing_speed", 0.0)), CLOSE_CONTACT_S)
	s["rcs_fuel"] = maxf(0.0, float(s.get("rcs_fuel", 0.0)) - 0.02 * step_dt)
	var after_abort := check_abort(s, mode)
	if after_abort != "":
		return abort_result(after_abort, s)
	if float(s.get("distance", 0.0)) <= 0.05 and can_capture(float(s.get("closing_speed", 0.0)), float(s.get("lateral_offset", 0.0)), float(s.get("axis_error_deg", 0.0))):
		return {"ok": true, "captured": true, "aborted": false, "craft_intact": true, "reason": "", "state": s, "snapshot": terminal_snapshot(s)}
	return {"ok": true, "captured": false, "aborted": false, "craft_intact": true, "reason": "", "state": s, "snapshot": terminal_snapshot(s)}


## Run autopilot terminal until capture/abort/step cap.
static func simulate_terminal(st: Dictionary = {}, dt: float = 0.1, max_steps: int = 4000) -> Dictionary:
	var cur := _terminal_defaults(st)
	for _i in max_steps:
		var out := terminal_step(cur, dt, "auto", {})
		if bool(out.get("aborted", false)) or bool(out.get("captured", false)):
			return out
		cur = out.get("state", cur)
	return {"ok": false, "aborted": true, "captured": false, "craft_intact": true, "reason": "Docking aborted: terminal did not capture in time.", "state": cur}


## Round 43: live Manual final approach driven by the real RCS translation
## output (body frame delta-v in m/s), not a mock closing-speed profile.
static func manual_live_step(session: Dictionary, dv_body: Vector3, dt: float, rcs_fuel_kg: float) -> Dictionary:
	if bool(session.get("aborted", false)) or bool(session.get("captured", false)):
		return session
	var step_dt := clampf(dt, 0.001, 1.0)
	var s: Dictionary = _terminal_defaults(session.get("terminal", {}))
	var lx := float(s.get("lateral_x", 0.0))
	var lz := float(s.get("lateral_z", 0.0))
	var lvx := float(s.get("lateral_vx", 0.0)) + dv_body.x
	var lvz := float(s.get("lateral_vz", 0.0)) + dv_body.z
	lx += lvx * step_dt
	lz += lvz * step_dt
	var closing := float(s.get("closing_speed", 0.0)) + dv_body.y
	var dist := maxf(0.0, float(s.get("distance", 0.0)) - closing * step_dt)
	s["distance"] = dist
	s["closing_speed"] = closing
	s["lateral_x"] = lx
	s["lateral_z"] = lz
	s["lateral_vx"] = lvx
	s["lateral_vz"] = lvz
	s["lateral_offset"] = sqrt(lx * lx + lz * lz)
	s["manual_input"] = not dv_body.is_zero_approx()
	s["rcs_fuel"] = maxf(0.0, rcs_fuel_kg)
	s["stop"] = false
	s["collision_predicted"] = dist <= 0.05 and not can_capture(closing, float(s.get("lateral_offset", 0.0)), float(s.get("axis_error_deg", 0.0)))
	var abort_reason := check_abort(s, "manual")
	session["terminal"] = s
	if abort_reason != "":
		session["aborted"] = true
		session["captured"] = false
		session["craft_intact"] = true
		session["phase"] = "aborted"
		session["abort_reason"] = "Docking aborted: " + abort_reason
		session["ok"] = false
	else:
		session["phase"] = "terminal"
		if dist <= 0.05 and can_capture(closing, float(s.get("lateral_offset", 0.0)), float(s.get("axis_error_deg", 0.0))):
			session["captured"] = true
			session["phase"] = "captured"
	session["readouts"] = session_readouts(session)
	return session


static func start_session(plan: Dictionary, mode: String = "auto") -> Dictionary:
	var m := "manual" if mode == "manual" else "auto"
	if not bool(plan.get("ok", false)):
		return {"ok": false, "reason": str(plan.get("reason", "Can't dock.")), "phase": "refused", "plan": plan}
	return {
		"ok": true, "mode": m, "phase": "coast", "plan": plan.duplicate(true),
		"aborted": false, "captured": false, "craft_intact": true,
		"terminal": {"distance": STANDOFF_M, "closing_speed": 0.0, "lateral_offset": 0.0, "axis_error_deg": 2.0, "rcs_fuel": 10.0},
		"readouts": plan.get("readouts", {}).duplicate(true),
	}


static func session_readouts(session: Dictionary) -> Dictionary:
	var plan: Dictionary = session.get("plan", {}) if session.get("plan", {}) is Dictionary else {}
	var out: Dictionary = plan.get("readouts", {}).duplicate(true)
	var term: Dictionary = terminal_snapshot(session.get("terminal", {}), plan)
	for k in term.keys():
		out[k] = term[k]
	out["mode_label"] = "Manual" if str(session.get("mode", "auto")) == "manual" else "Auto Dock"
	return out


static func session_step(session: Dictionary, dt: float, input: Dictionary = {}) -> Dictionary:
	if bool(session.get("aborted", false)) or bool(session.get("captured", false)):
		return session
	var mode := str(session.get("mode", "auto"))
	var phase := str(session.get("phase", "coast"))
	if phase == "coast":
		var out := terminal_step(session.get("terminal", {}), dt, mode, input)
		if bool(out.get("aborted", false)):
			session["aborted"] = true
			session["craft_intact"] = true
			session["phase"] = "aborted"
			session["abort_reason"] = str(out.get("reason", ""))
			session["ok"] = false
			return session
		session["terminal"] = out.get("state", session.get("terminal", {}))
		session["phase"] = "terminal"
		if bool(out.get("captured", false)):
			session["captured"] = true
			session["phase"] = "captured"
		return session
	var res := terminal_step(session.get("terminal", {}), dt, mode, input)
	session["terminal"] = res.get("state", session.get("terminal", {}))
	if bool(res.get("aborted", false)):
		session["aborted"] = true
		session["craft_intact"] = true
		session["phase"] = "aborted"
		session["abort_reason"] = str(res.get("reason", ""))
		session["ok"] = false
	elif bool(res.get("captured", false)):
		session["captured"] = true
		session["phase"] = "captured"
	session["readouts"] = session_readouts(session)
	return session


static func abort_session(session: Dictionary, reason: String = "pilot pressed Stop") -> Dictionary:
	session["aborted"] = true
	session["captured"] = false
	session["craft_intact"] = true
	session["phase"] = "aborted"
	session["ok"] = false
	session["abort_reason"] = "Docking aborted: " + reason
	return session


## Build the docking plan. Includes plane match, transfer choice, burn timing,
## weak-engine check, TimeSkip coast verification, velocity match and read-outs.
static func plan(fleet, request: Dictionary = {}, ctx: Dictionary = {}) -> Dictionary:
	var req: Dictionary = (request as Dictionary).duplicate(true)
	var active_id := str(req.get("active_id", fleet.active_id() if fleet != null else ""))
	var target_id := str(req.get("target_id", ""))
	if target_id == "" and fleet != null:
		target_id = str(fleet.target().get("id", ""))
	var check_ctx: Dictionary = (ctx as Dictionary).duplicate(true)
	if not req.has("ut"):
		req["ut"] = float(check_ctx.get("ut", fleet.data.get("ut", 0.0) if fleet != null else 0.0))
	check_ctx["ut"] = float(req.get("ut", 0.0))
	var comp := check_compatibility(fleet, active_id, target_id, check_ctx)
	if not bool(comp.get("ok", false)):
		return comp
	var ut := float(comp.get("ut", 0.0))
	var mu := float(comp.get("mu", 0.0))
	var body := str(comp.get("body", "earth"))
	var a: Dictionary = comp.get("active", {})
	var b: Dictionary = comp.get("target", {})
	var sa: Dictionary = comp.get("active_state", {})
	var sb: Dictionary = comp.get("target_state", {})
	var el_a: Dictionary = comp.get("el_a", {})
	var di_deg := float(comp.get("di_deg", 0.0))
	var v_a: float = OrbitMathScript.speed(sa)
	var dv_plane: float = plane_match_dv(v_a, di_deg)
	var period: float = float((comp.get("candidates", []) as Array)[0].get("period", 0.0))
	var accel := float(check_ctx.get("engine_accel_mps2", check_ctx.get("accel_mps2", 10.0)))
	if accel <= 0.0:
		return _fail("Engine too weak for an automatic burn")
	var raw_cands: Array = comp.get("candidates", [])
	var chosen: Dictionary = {}
	var best_total := INF
	for raw in raw_cands:
		var c: Dictionary = (raw as Dictionary).duplicate(true)
		c["dv_plane"] = dv_plane
		c["dv_total"] = dv_plane + float(c.get("dv1", 0.0)) + float(c.get("dv2", 0.0))
		var burn_dv_for_weak: float = maxf(float(c.get("dv1", 0.0)), maxf(float(c.get("dv2", 0.0)), dv_plane))
		var burn_t: float = burn_dv_for_weak / accel
		c["burn_time_s"] = burn_t
		if burn_t > period * WEAK_BURN_FRAC + 1e-9:
			c["valid"] = false
			c["invalid_reason"] = "Engine too weak for an automatic burn"
		else:
			c["valid"] = true
		if bool(c.get("valid", true)):
			var total := float(c.get("dv_total", 0.0))
			if total < best_total - 1e-9 or (absf(total - best_total) <= 1e-9 and not chosen.is_empty() and float(c.get("total_time_s", 0.0)) < float(chosen.get("total_time_s", 0.0))):
				best_total = total
				chosen = c
	if chosen.is_empty():
		return _fail("Engine too weak for an automatic burn")
	var burn_dv := float(chosen.get("dv1", 0.0))
	var burn_t = float(chosen.get("burn_time_s", 0.0))
	var node_time := ut + float(chosen.get("wait_s", 0.0))
	if node_time - burn_t * 0.5 - BURN_LEAD_S < ut:
		node_time = ut + burn_t * 0.5 + BURN_LEAD_S
	var burn_start: float = float(node_time) - float(burn_t) * 0.5 - BURN_LEAD_S
	var intercept_ut: float = float(node_time) + float(chosen.get("trip_s", 0.0))
	# Coast verification on the Round 25 engine: post-burn craft and target.
	var state_node := RailsScript.state_at(a.get("orbit", {}) as Dictionary, float(a.get("epoch", 0.0)), node_time, mu)
	var dv_sign := float(chosen.get("burn_sign", 1.0))
	var post_state := _burn_state(state_node, node_time, b, ut, mu, dv_sign * burn_dv)
	var post_el: Dictionary = RailsScript.elements_from_state(post_state, mu)
	if not bool(post_el.get("valid", false)):
		return _fail("Can't dock: burn result is not a valid orbit.")
	var coast_active: Dictionary = a.duplicate(true)
	coast_active["epoch"] = node_time
	coast_active["orbit"] = post_el.get("orbit", {})
	var coast_target: Dictionary = b.duplicate(true)
	var skip_ctx: Dictionary = (ctx as Dictionary).duplicate(true)
	skip_ctx["ut"] = ut
	skip_ctx["throttle"] = float(ctx.get("throttle", 0.0))
	skip_ctx["engines_on"] = bool(ctx.get("engines_on", false))
	skip_ctx["rcs"] = bool(ctx.get("rcs", false))
	skip_ctx["autopilot_burn"] = false
	var coast_rule: Dictionary = TimeSkipScript.check_rules(fleet, ut, skip_ctx)
	if not bool(coast_rule.get("ok", true)):
		return _fail("Can't dock: coast is blocked. " + str(coast_rule.get("reason", "")))
	var adv_a: Dictionary = TimeSkipScript.advance_craft(coast_active, node_time, intercept_ut)
	var adv_b: Dictionary = TimeSkipScript.advance_craft(coast_target, ut, intercept_ut)
	if not bool(adv_a.get("ok", false)) or not bool(adv_b.get("ok", false)):
		return _fail("Can't dock: coast prediction failed.")
	var fsa: Dictionary = adv_a.get("final_state", {})
	var fsb: Dictionary = adv_b.get("final_state", {})
	var intercept_distance := _distance(fsa, fsb)
	var match_dv := _rel_speed(fsa, fsb)
	if intercept_distance > MISS_TOL_M:
		# One small phase correction replan: shift the wait so the pass is on target.
		var cand2: Dictionary = chosen.duplicate(true)
		var n_rel: float = TAU / maxf(1.0, float(chosen.get("syn_s", period)) if float(chosen.get("wait_s", 0.0)) > 0.0 else period)
		var missed := true
		for _attempt in 2:
			var corr: float = intercept_distance / maxf(1.0, _rel_speed(sa, sb))
			cand2["wait_s"] = float(cand2.get("wait_s", 0.0)) + maxf(1.0, corr)
			node_time = ut + float(cand2.get("wait_s", 0.0))
			burn_start = node_time - burn_t * 0.5 - BURN_LEAD_S
			intercept_ut = node_time + float(cand2.get("trip_s", 0.0))
			state_node = RailsScript.state_at(a.get("orbit", {}) as Dictionary, float(a.get("epoch", 0.0)), node_time, mu)
			post_state = _burn_state(state_node, node_time, b, ut, mu, dv_sign * burn_dv)
			post_el = RailsScript.elements_from_state(post_state, mu)
			if not bool(post_el.get("valid", false)):
				continue
			coast_active["epoch"] = node_time
			coast_active["orbit"] = post_el.get("orbit", {})
			adv_a = TimeSkipScript.advance_craft(coast_active, node_time, intercept_ut)
			adv_b = TimeSkipScript.advance_craft(coast_target, ut, intercept_ut)
			if bool(adv_a.get("ok", false)) and bool(adv_b.get("ok", false)):
				fsa = adv_a.get("final_state", {})
				fsb = adv_b.get("final_state", {})
				intercept_distance = _distance(fsa, fsb)
				match_dv = _rel_speed(fsa, fsb)
				chosen["wait_s"] = float(cand2.get("wait_s", 0.0))
				if intercept_distance <= MISS_TOL_M:
					missed = false
					break
		if missed and intercept_distance > MISS_TOL_M:
			return _fail("Can't dock: intercept pass missed and replanning did not fix it.")
	else:
		chosen["wait_s"] = float(chosen.get("wait_s", 0.0))
	var total_dv: float = dv_plane + burn_dv + match_dv
	var available := float(check_ctx.get("dv_available_mps", check_ctx.get("dv_available", 100000.0)))
	if total_dv > available * (1.0 - RESERVE_FRAC) + 1e-6:
		return _fail("Can't dock: not enough speed change with 20% reserve.")
	# Coast stop when separation falls to 250 m (auto-warp never enters 250 m).
	var coast_stop_ut := intercept_ut
	var coast_lo := node_time
	var coast_hi := intercept_ut
	if _coast_distance(post_el.get("orbit", {}) as Dictionary, node_time, coast_lo, b, ut, mu) > PAIR_MIN_M:
		for _i in 28:
			var mid: float = 0.5 * (coast_lo + coast_hi)
			if _coast_distance(post_el.get("orbit", {}) as Dictionary, node_time, mid, b, ut, mu) > PAIR_MIN_M:
				coast_lo = mid
			else:
				coast_hi = mid
		coast_stop_ut = 0.5 * (coast_lo + coast_hi)
	var coast_stop_state: Dictionary = RailsScript.state_at(post_el.get("orbit", {}) as Dictionary, node_time, coast_stop_ut, mu)
	var target_stop_state: Dictionary = RailsScript.state_at(b.get("orbit", {}) as Dictionary, float(b.get("epoch", 0.0)), coast_stop_ut, mu)
	var coast_rel_speed: float = _rel_speed(coast_stop_state, target_stop_state)
	var ahead_deg := float(chosen.get("target_ahead_deg", 0.0))
	var out := {
		"ok": true, "reason": "", "craft_intact": true, "aborted": false,
		"mode": str(chosen.get("kind", "")), "kind": str(chosen.get("kind", "")),
		"active_id": active_id, "target_id": target_id,
		"active_name": str(a.get("name", active_id)), "target_name": str(b.get("name", target_id)),
		"body": body, "mu": mu, "ut": ut,
		"di_deg": di_deg, "dv_plane": dv_plane,
		"burn_dv": burn_dv, "match_dv": match_dv, "total_dv": total_dv,
		"dv_available": available, "reserve_frac": RESERVE_FRAC,
		"wait_s": float(chosen.get("wait_s", 0.0)),
		"trip_s": float(chosen.get("trip_s", 0.0)),
		"burn_s": burn_t, "burn_start": burn_start, "node_time": node_time,
		"burn_end": node_time + burn_t * 0.5,
		"intercept_ut": intercept_ut, "coast_stop_ut": coast_stop_ut,
		"terminal_standoff_ut": coast_stop_ut + 60.0,
		"catch_up_orbits": int(chosen.get("k", 0)),
		"target_ahead_deg": ahead_deg,
		"intercept_distance_m": intercept_distance,
		"coast_relation_speed_mps": coast_rel_speed,
		"closest_pass_km": intercept_distance / 1000.0,
		"closest_pass_in_s": maxf(0.0, coast_stop_ut - ut),
		"ports": {"active": comp.get("port_a", {}), "target": comp.get("port_b", {})},
		"a_ph": float(chosen.get("a_ph", 0.0)), "T_ph": float(chosen.get("T_ph", 0.0)),
		"post_orbit": post_el.get("orbit", {}), "post_epoch": node_time,
		"coast_active_state": fsa, "coast_target_state": fsb,
		"coast_stop_state": coast_stop_state,
		"terminal_default": {"distance": STANDOFF_M, "closing_speed": 0.0, "lateral_offset": 0.0, "axis_error_deg": 2.0, "rcs_fuel": 10.0},
		"phase": "planned",
	}
	out["readouts"] = make_readouts(out)
	for k in out["readouts"].keys():
		out[k] = out["readouts"][k]
	return out


static func _coast_distance(post_orbit: Dictionary, epoch: float, t: float, target: Dictionary, target_epoch: float, mu: float) -> float:
	var sa: Dictionary = RailsScript.state_at(post_orbit, epoch, t, mu)
	var sb: Dictionary = RailsScript.state_at(target.get("orbit", {}) as Dictionary, float(target.get("epoch", target_epoch)), t, mu)
	return _distance(sa, sb)


static func make_readouts(p: Dictionary, terminal: Dictionary = {}) -> Dictionary:
	var wait_s := float(p.get("wait_s", 0.0))
	var trip_s := float(p.get("trip_s", 0.0))
	var catch_orbits := int(p.get("catch_up_orbits", 0))
	var av := int(round(float(p.get("dv_available", 0.0))))
	var ahead := int(round(float(p.get("target_ahead_deg", 0.0))))
	var out := {
		"dv_left_text": "Your change left %d m/s (reserve 20%%)" % av,
		"total_text": "Total %d m/s" % int(round(float(p.get("total_dv", 0.0)))),
		"trip_text": "Trip %s" % TimeSkipScript.human_time(trip_s),
		"wait_text": "Wait %s" % TimeSkipScript.human_time(wait_s),
		"catch_up_text": "Catch up %d orbits" % catch_orbits if catch_orbits > 0 else "Catch up 0 orbits",
		"burn_text": "Burn %d m/s" % int(round(float(p.get("burn_dv", 0.0)))),
		"target_ahead_text": "Target ahead %d deg" % ahead,
		"plane_text": "Plane match %d m/s" % int(round(float(p.get("dv_plane", 0.0)))),
		"closest_pass_text": "Closest pass %.1f km in %s" % [float(p.get("closest_pass_km", 0.0)), TimeSkipScript.human_time(float(p.get("closest_pass_in_s", 0.0)))],
		"speed_vs_target_text": "Speed vs target %d m/s" % int(round(float(p.get("coast_relation_speed_mps", 0.0)))),
	}
	var t := terminal_snapshot(terminal)
	for k in t.keys():
		out[k] = t[k]
	return out


## Dock two records into one assembly. Keeps each original section name and
## fuel ownership. No fleet change on refusal.
static func dock(fleet, active_id: String, target_id: String, plan_result: Dictionary = {}, ctx: Dictionary = {}) -> Dictionary:
	if fleet == null:
		return _fail("Can't dock: no fleet.")
	var a: Dictionary = fleet.get_craft(active_id)
	var b: Dictionary = fleet.get_craft(target_id)
	if a.is_empty() or b.is_empty() or active_id == target_id:
		return _fail("Can't dock: target craft not found.")
	if str(a.get("body", "earth")) != str(b.get("body", "earth")):
		return _fail("Can't dock: the craft are around different worlds.")
	if fleet.is_debris(a) or fleet.is_debris(b):
		return _fail("Can't dock: debris cannot dock.")
	var sections: Array = []
	var parts: Array = []
	var base_sec := 0
	for raw_craft in [a, b]:
		var c: Dictionary = raw_craft
		var raw_sections = c.get("sections", [])
		var c_sections: Array = raw_sections if raw_sections is Array and not (raw_sections as Array).is_empty() else [{"name": str(c.get("name", "Section")), "fuel_owner": true}]
		if c_sections.size() == 1:
			var sec0: Dictionary = (c_sections[0] as Dictionary).duplicate(true)
			if str(sec0.get("name", "")) == "" or str(sec0.get("name", "")) == "Section":
				sec0["name"] = str(c.get("name", "Section"))
			sec0["fuel_owner"] = bool(sec0.get("fuel_owner", true))
			sec0["source_id"] = str(c.get("id", ""))
			sections.append(sec0)
		else:
			for raw_sec in c_sections:
				var sec: Dictionary = (raw_sec as Dictionary).duplicate(true)
				if str(sec.get("name", "")) == "":
					sec["name"] = str(c.get("name", "Section"))
				sec["fuel_owner"] = bool(sec.get("fuel_owner", true))
				sec["source_id"] = str(c.get("id", ""))
				sections.append(sec)
		for raw_p in (c.get("parts", []) as Array):
			var p: Dictionary = (raw_p as Dictionary).duplicate(true)
			p["section"] = int(p.get("section", 0)) + base_sec
			parts.append(p)
		base_sec = sections.size()
	if parts.size() > StoreScript.MAX_PARTS_PER_CRAFT:
		return _fail("Can't dock: the joined craft has too many parts.")
	var ut := float(plan_result.get("ut", ctx.get("ut", fleet.data.get("ut", 0.0))))
	var stop_ut := float(plan_result.get("intercept_ut", ut))
	var act_new: Dictionary = a.duplicate(true)
	act_new["name"] = (str(a.get("name", "A")) + " + " + str(b.get("name", "B"))).left(48)
	act_new["sections"] = sections
	act_new["parts"] = parts
	act_new["docked"] = true
	act_new["mode"] = "orbit"
	act_new["epoch"] = stop_ut
	# Capture means terminal RCS matched the target velocity. The joined craft
	# continues on the target orbit, not on the pre-docking transfer orbit.
	var mu: float = RailsScript.body_mu(str(a.get("body", "earth")))
	var sb_dock: Dictionary = RailsScript.state_for_craft(b, stop_ut)
	var el_dock: Dictionary = RailsScript.elements_from_state(sb_dock, mu)
	if bool(el_dock.get("valid", false)):
		act_new["orbit"] = el_dock.get("orbit", act_new.get("orbit", {}))
	for i in (fleet.craft_list() as Array).size():
		var rec: Dictionary = fleet.craft_list()[i]
		if str(rec.get("id", "")) == active_id:
			for k in act_new.keys():
				rec[k] = act_new[k]
			break
	fleet.data["craft"] = _remove_craft(fleet, target_id)
	if str(fleet.data.get("active", "")) == target_id:
		fleet.data["active"] = active_id
	var tgt: Dictionary = fleet.target()
	if str(tgt.get("id", "")) == target_id or str(tgt.get("id", "")) == active_id:
		fleet.data["target"] = StoreScript.default_target()
	fleet.data["ut"] = stop_ut
	if "docking_log" in fleet and fleet.docking_log is Array:
		(fleet.docking_log as Array).append({"type": "dock", "active_id": active_id, "target_id": target_id, "sections": sections.size(), "ut": stop_ut})
	if fleet.has_method("autosave"):
		fleet.autosave("docking")
	if fleet.has_method("mark_changed"):
		fleet.mark_changed()
	return {"ok": true, "reason": "", "assembly_id": active_id, "sections": sections, "ut": stop_ut, "craft_intact": true}


static func _remove_craft(fleet, craft_id: String) -> Array:
	var out: Array = []
	for raw in fleet.craft_list():
		if str((raw as Dictionary).get("id", "")) != craft_id:
			out.append(raw)
	return out


## Split a docked assembly by section into separate craft with new ids and a
## small separation velocity. Refuses without mutation when fleet is full.
static func undock(fleet, assembly_id: String = "", separation_mps: float = SEPARATION_MPS, ctx: Dictionary = {}) -> Dictionary:
	if fleet == null:
		return _fail("Can't undock: no fleet.")
	var aid: String = assembly_id if assembly_id != "" else str(fleet.active_id())
	var asm: Dictionary = fleet.get_craft(aid)
	if asm.is_empty():
		return _fail("Can't undock: assembly not found.")
	var sections: Array = asm.get("sections", []) if asm.get("sections", []) is Array else []
	if not bool(asm.get("docked", false)) or sections.size() < 2:
		return _fail("Can't undock: this craft is not a docked assembly.")
	var need: int = sections.size() - 1
	if fleet.count() + need > StoreScript.MAX_CRAFT:
		return _fail("Can't undock: fleet is full.")
	var ut := float(ctx.get("ut", fleet.data.get("ut", 0.0)))
	var mu: float = RailsScript.body_mu(str(asm.get("body", "earth")))
	var st_base: Dictionary = RailsScript.state_for_craft(asm, ut)
	var out_ids: Array = []
	var made: Array = []
	for si in sections.size():
		var sec: Dictionary = sections[si]
		var cid: String = StoreScript.new_id(fleet.data)
		var name := str(sec.get("name", asm.get("name", "Section")))
		if name.strip_edges() == "" or name == "Section":
			name = str(asm.get("name", "Section")) + " %d" % (si + 1)
		var cparts: Array = []
		for raw_p in (asm.get("parts", []) as Array):
			var p: Dictionary = (raw_p as Dictionary).duplicate(true)
			if int(p.get("section", 0)) == si:
				p["section"] = 0
				cparts.append(p)
		var st: Dictionary = (st_base as Dictionary).duplicate(true)
		var sign := 1.0 if si % 2 == 0 else -1.0
		st["vy"] = float(st.get("vy", 0.0)) + sign * absf(separation_mps)
		var el: Dictionary = RailsScript.elements_from_state(st, mu)
		if not bool(el.get("valid", false)):
			return _fail("Can't undock: separation orbit is not valid.")
		var rec := {
			"id": cid, "name": name, "kind": "ship", "body": str(asm.get("body", "earth")),
			"mode": "orbit", "epoch": ut, "orbit": el.get("orbit", {}),
			"landed": {"lat": 0.0, "lon": 0.0, "alt": 0.0, "facing": 0.0, "sit": 0.0},
			"sections": [{"name": name, "fuel_owner": bool(sec.get("fuel_owner", true)), "source_id": str(sec.get("source_id", ""))}],
			"parts": cparts, "docked": false,
		}
		if asm.get("design", null) is Dictionary:
			rec["design"] = (asm.get("design", {}) as Dictionary).duplicate(true)
		rec["kind"] = "debris" if PartsScript.is_debris_craft(rec) else "ship"
		made.append(rec)
		out_ids.append(cid)
	# Replace assembly in the list and append the new sections.
	var new_list: Array = []
	for raw in fleet.craft_list():
		var c: Dictionary = raw
		if str(c.get("id", "")) != aid:
			new_list.append(c)
	for rec in made:
		new_list.append(rec)
	if new_list.size() > StoreScript.MAX_CRAFT:
		return _fail("Can't undock: fleet is full.")
	fleet.data["craft"] = new_list
	fleet.data["active"] = str(out_ids[0])
	if str(fleet.data.get("target", {}).get("id", "")) == aid:
		fleet.data["target"] = StoreScript.default_target()
	fleet.data["ut"] = ut
	if "docking_log" in fleet and fleet.docking_log is Array:
		(fleet.docking_log as Array).append({"type": "undock", "assembly_id": aid, "new_ids": out_ids.duplicate(), "ut": ut})
	if fleet.has_method("autosave"):
		fleet.autosave("undocking")
	if fleet.has_method("mark_changed"):
		fleet.mark_changed()
	return {"ok": true, "reason": "", "craft_ids": out_ids, "active_id": str(out_ids[0]), "ut": ut, "craft_intact": true}
