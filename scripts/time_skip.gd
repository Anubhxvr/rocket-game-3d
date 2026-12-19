class_name TimeSkip
extends RefCounted
## Round 25 Time Skip: one-shot event jump, separate from Time Warp.
## Pure planning + fleet apply. Never runs engines, never resolves landing or
## contact. All craft move on the same Kepler rails used by Round 24.

const RailsScript = preload("res://scripts/craft_rails.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

const MAX_SKIP_DAYS := 800.0
const MAX_SKIP_S := 800.0 * 86400.0
const SAFE_MARGIN_M := 10000.0
const PAIR_RANGE_M := 250.0
const SOI_LEAD_S := 30.0
const ATM_LEAD_S := 30.0
const PAIR_LEAD_S := 30.0
const PASS_LEAD_S := 30.0
const BURN_LEAD_S := 5.0
const BURN_UNKNOWN_LEAD_S := 60.0
const WINDOW_TOL_DEG := 0.5
const DESCENT_EPS_MPS := 0.01

const TARGET_WINDOW := "window"
const TARGET_MANEUVER := "maneuver"
const TARGET_APOAPSIS := "apoapsis"
const TARGET_PERIAPSIS := "periapsis"
const TARGET_CLOSEST_PASS := "closest_pass"
const TARGET_CUSTOM := "custom"
const TARGET_ALARM := "alarm"

const PHASE_REASONS := {
	"launch": "Can't skip during launch.",
	"separation": "Can't skip during separation.",
	"touchdown": "Can't skip during touchdown.",
	"reentry": "Can't skip during reentry.",
	"crash_recovery": "Can't skip during crash recovery.",
	"docking": "Can't skip during docking.",
	"undocking": "Can't skip during undocking.",
	"transfer": "Can't skip during fuel transfer.",
	"fuel_transfer": "Can't skip during fuel transfer.",
}

const STOP_PRIORITY := {
	"burn": 1, "soi": 2, "atmosphere": 3, "closest_pass": 4,
	"pair": 5, "window": 6, "alarm": 7,
	"apoapsis": 8, "periapsis": 8, "rule": 9, "end": 10,
}

# Default launch-window hook data (Earth to Mars, circular coplanar transfer).
const AU_M := 149597870700.0
const MU_SUN_DEFAULT := 1.32712440018e20
const EARTH_PERIOD_S := 31557600.0
const MARS_RADIUS_M := 1.523679 * 149597870700.0
const MARS_PERIOD_S := 59354294.4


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


static func human_time(seconds: float) -> String:
	if not is_finite(seconds) or seconds < 0.0:
		return "--"
	var s := int(round(seconds))
	if s < 60:
		return "%ds" % s
	if s < 3600:
		return "%dm %ds" % [s / 60, s % 60]
	if s < 86400:
		return "%dh %dm" % [s / 3600, (s % 3600) / 60]
	return "%d d" % int(round(float(s) / 86400.0))


static func safe_altitude(body_id: String) -> float:
	return RailsScript.body_atmosphere_top(body_id) + SAFE_MARGIN_M


static func craft_label(craft: Dictionary) -> String:
	var nm := str(craft.get("name", "")).strip_edges()
	if nm != "":
		return nm
	return str(craft.get("id", "craft"))


static func _craft_ctx(ctx: Dictionary, id: String, active_id: String = "") -> Dictionary:
	# Global dynamic fields describe the active craft only. Per-craft entries in
	# ctx.craft override or add flags for any record.
	var out: Dictionary = ctx.duplicate(false) if (id != "" and id == active_id) else {}
	var per = ctx.get("craft", {})
	if per is Dictionary and (per as Dictionary).get(id, null) is Dictionary:
		var cc: Dictionary = (per as Dictionary)[id]
		for k in cc.keys():
			out[k] = cc[k]
	return out


static func _state_for(craft: Dictionary, ut: float, ctx: Dictionary = {}) -> Dictionary:
	var id := str(craft.get("id", ""))
	var override = (ctx.get("craft_state", {}) as Dictionary).get(id, null) if ctx.get("craft_state", {}) is Dictionary else null
	if override is Dictionary:
		return override as Dictionary
	return RailsScript.state_for_craft(craft, ut)


static func _radial_speed(state: Dictionary) -> float:
	var x := float(state.get("x", 0.0))
	var y := float(state.get("y", 0.0))
	var z := float(state.get("z", 0.0))
	var r := sqrt(x * x + y * y + z * z)
	if r < 1.0:
		return 0.0
	return (x * float(state.get("vx", 0.0)) + y * float(state.get("vy", 0.0)) + z * float(state.get("vz", 0.0))) / r


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _pair_distance(a: Dictionary, b: Dictionary) -> float:
	var dx := float(a.get("x", 0.0)) - float(b.get("x", 0.0))
	var dy := float(a.get("y", 0.0)) - float(b.get("y", 0.0))
	var dz := float(a.get("z", 0.0)) - float(b.get("z", 0.0))
	return sqrt(dx * dx + dy * dy + dz * dz)


## Rules 1-5 at the current time. Returns {ok, reason}.
static func check_rules(fleet, ut: float, ctx: Dictionary = {}) -> Dictionary:
	if fleet == null:
		return _fail("Can't skip: no fleet.")
	var list: Array = fleet.craft_list()
	var active_id := str(fleet.active_id())
	# Rule 4: special flight phases and rule 3 operation flags.
	for flag in ["launch", "separation", "touchdown", "reentry", "crash_recovery", "docking", "undocking", "transfer", "fuel_transfer"]:
		if bool(ctx.get(flag, false)):
			return _fail(str(PHASE_REASONS[flag]))
	# Rule 2: throttle, engines, RCS, autopilot burns on every craft.
	for raw in list:
		var c: Dictionary = raw
		var id := str(c.get("id", ""))
		var cc := _craft_ctx(ctx, id, active_id)
		var throttle := float(cc.get("throttle", 0.0))
		if throttle > 0.0001 or bool(cc.get("engines_on", false)):
			return _fail("Can't skip while engines are on.")
		if bool(cc.get("rcs", false)) or bool(cc.get("rcs_thrust", false)):
			return _fail("Can't skip while RCS thrusters are firing.")
		if bool(cc.get("autopilot_burn", false)):
			return _fail("Can't skip during an autopilot burn.")
	# Rules 1 and 4: craft state.
	for raw in list:
		var c: Dictionary = raw
		var id := str(c.get("id", ""))
		var cc := _craft_ctx(ctx, id, active_id)
		var label := craft_label(c)
		var mode := str(c.get("mode", ""))
		if mode == "destroyed" or mode == "pad":
			continue
		if mode == "orbit":
			var body := str(c.get("body", "earth"))
			var st := _state_for(c, ut, ctx)
			if not OrbitMathScript.state_finite(st):
				return _fail("Can't skip: %s has no valid orbit." % label)
			var r := OrbitMathScript.radius(st)
			var alt := r - RailsScript.body_radius(body)
			var safe := safe_altitude(body)
			if bool(cc.get("in_atmosphere", false)) and RailsScript.body_atmosphere_top(body) > 0.0:
				return _fail("Can't skip: %s is in the atmosphere." % label)
			if alt < safe:
				return _fail("Can't skip: %s is below the safe height." % label)
			var descending := _radial_speed(st) < -DESCENT_EPS_MPS
			if cc.has("descending"):
				descending = bool(cc["descending"])
			if descending:
				return _fail("Can't skip: %s is falling." % label)
		elif mode == "landed":
			var at_rest: bool = RailsScript.landed_at_rest(c, cc)
			if not at_rest:
				if bool(cc.get("contact_transition", false)):
					return _fail("Can't skip while %s is still touching down." % label)
				var speed := float(cc.get("speed", 0.0))
				if speed >= 0.1 or bool(cc.get("ground_moving", false)):
					return _fail("Can't skip: %s is moving on the ground." % label)
				return _fail("Can't skip: %s is not at rest yet." % label)
	# Rule 3: no undocked pair within 250 m right now.
	var states: Dictionary = {}
	for raw in list:
		var c: Dictionary = raw
		if str(c.get("mode", "")) == "orbit":
			states[str(c.get("id", ""))] = _state_for(c, ut, ctx)
	for i in list.size():
		var a: Dictionary = list[i]
		if str(a.get("mode", "")) != "orbit":
			continue
		for j in range(i + 1, list.size()):
			var b: Dictionary = list[j]
			if str(b.get("mode", "")) != "orbit":
				continue
			if str(a.get("body", "")) != str(b.get("body", "")):
				continue
			if bool(a.get("docked", false)) and bool(b.get("docked", false)):
				continue
			var sa: Dictionary = states[str(a.get("id", ""))]
			var sb: Dictionary = states[str(b.get("id", ""))]
			if _pair_distance(sa, sb) < PAIR_RANGE_M:
				return _fail("Can't skip: %s and %s are within 250 m." % [craft_label(a), craft_label(b)])
	return {"ok": true, "reason": ""}


static func _craft_by_id(fleet, id: String) -> Dictionary:
	if fleet == null or id == "":
		return {}
	if fleet.has_method("get_craft"):
		return fleet.get_craft(id)
	for raw in fleet.craft_list():
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


static func _active_craft(fleet) -> Dictionary:
	if fleet == null:
		return {}
	return _craft_by_id(fleet, str(fleet.active_id()))


static func _target_craft(fleet, request: Dictionary, ctx: Dictionary) -> Dictionary:
	var id := str(request.get("craft_id", ""))
	if id == "" and ctx.get("target_craft_id", null) != null:
		id = str(ctx.get("target_craft_id", ""))
	if id == "" and fleet != null and fleet.has_method("target"):
		var tgt: Dictionary = fleet.target()
		if str(tgt.get("kind", "")) == "craft" or str(tgt.get("id", "")) != "":
			id = str(tgt.get("id", ""))
	return _craft_by_id(fleet, id)


# ------------------------------------------------------------ target hooks

## Default Earth -> target window spec. Uses game planet data when present.
static func default_window_spec(target_body: String = "mars") -> Dictionary:
	var body := target_body if target_body != "" else "mars"
	var p: Dictionary = PlanetCatalogScript.get_planet(body)
	var r2 := float(p.get("orbit_radius_m", 0.0))
	var t2 := float(p.get("orbit_period_s", 0.0))
	if r2 <= 0.0:
		r2 = MARS_RADIUS_M
	if t2 <= 0.0:
		t2 = MARS_PERIOD_S
	return {
		"r1": AU_M, "r2": r2, "period1_s": EARTH_PERIOD_S, "period2_s": t2,
		"mu_sun": MU_SUN_DEFAULT, "phase0_rad": 0.0, "target_id": body,
		"target_name": str(p.get("name", body.capitalize())),
	}


static func _spec_fill(spec: Dictionary) -> Dictionary:
	var out := spec.duplicate(true)
	if not out.has("target_id"):
		out["target_id"] = "mars"
	if not out.has("target_name"):
		out["target_name"] = str(out["target_id"]).capitalize()
	for pair in [["r1", AU_M], ["r2", MARS_RADIUS_M], ["period1_s", EARTH_PERIOD_S], ["period2_s", MARS_PERIOD_S], ["mu_sun", MU_SUN_DEFAULT], ["phase0_rad", 0.0]]:
		if not out.has(pair[0]) or float(out.get(pair[0], 0.0)) <= 0.0:
			if pair[0] != "phase0_rad":
				out[pair[0]] = float(pair[1])
	if not out.has("phase0_rad"):
		out["phase0_rad"] = 0.0
	return out


## Required lead angle (rad) of the target planet ahead of the primary at departure.
static func window_required_phase(spec: Dictionary) -> float:
	var r1 := float(spec.r1)
	var r2 := float(spec.r2)
	var mu := float(spec.mu_sun)
	var t2 := float(spec.period2_s)
	var a_t := 0.5 * (r1 + r2)
	var t_h := PI * sqrt(a_t * a_t * a_t / mu)
	var n2 := TAU / maxf(t2, 1.0)
	return _wrap_pi(PI - n2 * t_h)


## Current target-minus-primary phase (deg wrapped to 0..360).
static func window_phase_deg(spec: Dictionary, ut: float) -> float:
	var s := _spec_fill(spec)
	var n1 := TAU / float(s.period1_s)
	var n2 := TAU / float(s.period2_s)
	return rad_to_deg(_wrap2pi(float(s.phase0_rad) + (n2 - n1) * ut))


## Phase error to the window (deg, 0..180).
static func window_error_deg(spec: Dictionary, ut: float) -> float:
	var s := _spec_fill(spec)
	var n1 := TAU / float(s.period1_s)
	var n2 := TAU / float(s.period2_s)
	var ph := float(s.phase0_rad) + (n2 - n1) * ut
	return absf(rad_to_deg(_wrap_pi(window_required_phase(s) - ph)))


## Next launch window time, or -1 when the planets have no relative motion.
static func window_time(spec: Dictionary, ut: float) -> float:
	var s := _spec_fill(spec)
	var n1 := TAU / float(s.period1_s)
	var n2 := TAU / float(s.period2_s)
	var rate := n2 - n1
	if absf(rate) < 1e-15:
		return -1.0
	var req := window_required_phase(s)
	var ph := float(s.phase0_rad) + rate * ut
	var wait := 0.0
	if rate > 0.0:
		wait = _wrap2pi(req - ph) / rate
	else:
		wait = _wrap2pi(ph - req) / (-rate)
	var synodic := TAU / absf(rate)
	# Already at the window: aim at the next one, not a zero-length skip.
	if wait <= 1.0:
		wait += synodic
	return ut + wait


## Next apoapsis or periapsis time after ut, or -1 when there is none.
static func next_apsis_time(craft: Dictionary, ut: float, want_apoapsis: bool) -> float:
	if str(craft.get("mode", "")) != "orbit":
		return -1.0
	var orbit: Dictionary = craft.get("orbit", {}) if craft.get("orbit", {}) is Dictionary else {}
	var a := float(orbit.get("a", 0.0))
	var e := float(orbit.get("e", 0.0))
	if a <= 0.0 or e >= 1.0:
		return -1.0
	var body := str(craft.get("body", "earth"))
	var mu := RailsScript.body_mu(body)
	var n := sqrt(mu / (a * a * a))
	var m0 := float(orbit.get("M0", 0.0))
	var epoch := float(craft.get("epoch", 0.0))
	var m_now := m0 + n * (ut - epoch)
	var m_target := PI if want_apoapsis else 0.0
	var dm := _wrap2pi(m_target - m_now)
	if dm < 1e-7:
		dm += TAU
	return ut + dm / n


# ---------------------------------------------------------- Kepler helpers

static func _solve_kepler_E(M: float, e: float) -> float:
	return OrbitMathScript._solve_kepler_elliptic(M, e)


static func _solve_kepler_H(M: float, e: float) -> float:
	return OrbitMathScript._solve_kepler_hyperbolic(M, e)


static func _state_from_orbit(orbit: Dictionary, epoch: float, t: float, mu: float) -> Dictionary:
	return RailsScript.state_at(orbit, epoch, t, mu)


## First time in [t0, t1] when the conic radius drops below threshold, or -1.
static func first_radius_below(orbit: Dictionary, epoch: float, mu: float, t0: float, t1: float, threshold: float) -> float:
	if t1 <= t0 or threshold <= 0.0:
		return -1.0
	var a := float(orbit.get("a", 0.0))
	var e := float(orbit.get("e", 0.0))
	var st0 := _state_from_orbit(orbit, epoch, t0, mu)
	if not OrbitMathScript.state_finite(st0):
		return -1.0
	if OrbitMathScript.radius(st0) <= threshold:
		return t0
	if e < 1.0 and a > 0.0:
		var rp := a * (1.0 - e)
		if rp >= threshold or e < 1e-9:
			return -1.0
		var n := sqrt(mu / (a * a * a))
		var m_now := float(orbit.get("M0", 0.0)) + n * (t0 - epoch)
		var p := a * (1.0 - e * e)
		var cosnu := clampf((p / threshold - 1.0) / e, -1.0, 1.0)
		var nu_d := TAU - acos(cosnu)
		var E_d := 2.0 * atan2(sqrt(maxf(0.0, 1.0 - e)) * sin(nu_d * 0.5), sqrt(maxf(0.0, 1.0 + e)) * cos(nu_d * 0.5))
		var M_d := E_d - e * sin(E_d)
		var dm := _wrap2pi(M_d - m_now)
		if dm < 1e-9:
			dm += TAU
		var tc := t0 + dm / n
		if tc <= t1 + 1e-6:
			return minf(tc, t1)
		return -1.0
	# Hyperbolic / parabolic: sample forward; only one periapsis pass is possible.
	var steps := 4096
	var step := maxf(1.0, (t1 - t0) / float(steps))
	var prev_t := t0
	var prev_below := OrbitMathScript.radius(st0) <= threshold
	for i in range(1, steps + 1):
		var t := minf(t1, t0 + float(i) * step)
		var st := _state_from_orbit(orbit, epoch, t, mu)
		if not OrbitMathScript.state_finite(st):
			return -1.0
		var below := OrbitMathScript.radius(st) <= threshold
		if below and not prev_below:
			var lo := prev_t
			var hi := t
			for _k in 44:
				var mid := 0.5 * (lo + hi)
				var sm := _state_from_orbit(orbit, epoch, mid, mu)
				if OrbitMathScript.radius(sm) <= threshold:
					hi = mid
				else:
					lo = mid
			return 0.5 * (lo + hi)
		prev_t = t
		prev_below = below
	return -1.0


# ------------------------------------------------------------ SOI handling

static func _child_bodies(body_id: String) -> Array:
	var out: Array = []
	for cid in PlanetCatalogScript.get_ids():
		var p: Dictionary = PlanetCatalogScript.get_planet(str(cid))
		if str(p.get("parent_id", "")) == body_id:
			var r := float(p.get("orbit_radius_m", 0.0))
			var t := float(p.get("orbit_period_s", 0.0))
			if r > 0.0 and t > 0.0:
				out.append({"id": str(cid), "name": str(p.get("name", str(cid).capitalize())), "orbit_radius_m": r, "orbit_period_s": t, "mu": PlanetCatalogScript.get_mu(str(cid))})
	return out


static func _orbit_reaches_radius(orbit: Dictionary, center_r: float, soi: float) -> bool:
	var a := float(orbit.get("a", 0.0))
	var e := float(orbit.get("e", 0.0))
	if e < 1.0 and a > 0.0:
		var rp := a * (1.0 - e)
		var ra := a * (1.0 + e)
		return ra >= center_r - soi and rp <= center_r + soi
	return true


static func _bodies_of_child(body_id: String) -> Dictionary:
	var p: Dictionary = PlanetCatalogScript.get_planet(body_id)
	var parent := str(p.get("parent_id", ""))
	if parent == "":
		return {}
	var r := float(p.get("orbit_radius_m", 0.0))
	var t := float(p.get("orbit_period_s", 0.0))
	if r <= 0.0 or t <= 0.0:
		return {}
	return {"id": parent, "orbit_radius_m": r, "orbit_period_s": t}


static func _find_soi_crossing(body_id: String, orbit: Dictionary, epoch: float, mu: float, t0: float, t1: float) -> Dictionary:
	if t1 <= t0:
		return {}
	var child := _child_bodies(body_id)
	var parent := _bodies_of_child(body_id)
	# Child entry (for example Earth -> Moon).
	for ch in child:
		var cd: Dictionary = ch
		var soi := OrbitMathScript.soi_radius(float(cd.get("mu", 0.0)), mu, float(cd.get("orbit_radius_m", 0.0)))
		if soi <= 0.0 or not _orbit_reaches_radius(orbit, float(cd.get("orbit_radius_m", 0.0)), soi):
			continue
		var period := 0.0
		if float(orbit.get("e", 0.0)) < 1.0 and float(orbit.get("a", 0.0)) > 0.0:
			var a := float(orbit.get("a", 0.0))
			period = TAU * sqrt(a * a * a / mu)
		var step := 600.0 if period <= 0.0 else clampf(period / 96.0, 5.0, 600.0)
		var n := maxi(1, int(ceil((t1 - t0) / step)))
		var prev_t := t0
		var prev_in := false
		for i in range(0, n + 1):
			var t := minf(t1, t0 + float(i) * (t1 - t0) / float(n))
			var st := _state_from_orbit(orbit, epoch, t, mu)
			var bs := OrbitMathScript.circular_body_state(mu, float(cd.get("orbit_radius_m", 0.0)), float(cd.get("orbit_period_s", 1.0)), t)
			var rel := OrbitMathScript._subtract_state(st, bs)
			var inside := OrbitMathScript.radius(rel) <= soi
			if i > 0 and inside != prev_in:
				var lo := prev_t
				var hi := t
				for _k in 44:
					var mid := 0.5 * (lo + hi)
					var sm := _state_from_orbit(orbit, epoch, mid, mu)
					var bm := OrbitMathScript.circular_body_state(mu, float(cd.get("orbit_radius_m", 0.0)), float(cd.get("orbit_period_s", 1.0)), mid)
					var rm := OrbitMathScript._subtract_state(sm, bm)
					if (OrbitMathScript.radius(rm) <= soi) == prev_in:
						lo = mid
					else:
						hi = mid
				var tc := 0.5 * (lo + hi)
				return {"time": tc, "type": "soi_entry" if inside else "soi_exit", "from_body": body_id, "to_body": str(cd.get("id", "")), "child": cd, "parent": {}}
			prev_t = t
			prev_in = inside
	# Parent exit (for example Moon -> Earth).
	if not parent.is_empty():
		var pd: Dictionary = parent
		var mu_p := RailsScript.body_mu(str(pd.get("id", "")))
		var soi2 := OrbitMathScript.soi_radius(mu, mu_p, float(pd.get("orbit_radius_m", 0.0)))
		if soi2 > 0.0:
			var a2 := float(orbit.get("a", 0.0))
			var e2 := float(orbit.get("e", 0.0))
			if not (e2 < 1.0 and a2 > 0.0 and a2 * (1.0 + e2) < soi2):
				var period2 := 0.0
				if e2 < 1.0 and a2 > 0.0:
					period2 = TAU * sqrt(a2 * a2 * a2 / mu)
				var step2 := 600.0 if period2 <= 0.0 else clampf(period2 / 96.0, 5.0, 600.0)
				var n2 := maxi(1, int(ceil((t1 - t0) / step2)))
				var prev_t2 := t0
				for i in range(0, n2 + 1):
					var t2 := minf(t1, t0 + float(i) * (t1 - t0) / float(n2))
					var st2 := _state_from_orbit(orbit, epoch, t2, mu)
					var bs2 := OrbitMathScript.circular_body_state(mu_p, float(pd.get("orbit_radius_m", 0.0)), float(pd.get("orbit_period_s", 1.0)), t2)
					var abs_st := OrbitMathScript._add_state(st2, bs2)
					var rel2 := OrbitMathScript._subtract_state(abs_st, bs2)
					var outside := OrbitMathScript.radius(rel2) > soi2
					if i > 0 and outside:
						var lo2 := prev_t2
						var hi2 := t2
						for _k in 44:
							var mid2 := 0.5 * (lo2 + hi2)
							var sm2 := _state_from_orbit(orbit, epoch, mid2, mu)
							var bm2 := OrbitMathScript.circular_body_state(mu_p, float(pd.get("orbit_radius_m", 0.0)), float(pd.get("orbit_period_s", 1.0)), mid2)
							var rm2 := OrbitMathScript._add_state(sm2, bm2)
							if OrbitMathScript.radius(OrbitMathScript._subtract_state(rm2, bm2)) > soi2:
								hi2 = mid2
							else:
								lo2 = mid2
						var tc2 := 0.5 * (lo2 + hi2)
						return {"time": tc2, "type": "soi_exit", "from_body": body_id, "to_body": str(pd.get("id", "")), "child": {}, "parent": pd}
					prev_t2 = t2
	return {}


## Advance one record analytically from ut to end_ut. Processes routine SOI
## crossings for the record while collecting crossing and interface events.
static func advance_craft(craft: Dictionary, ut: float, end_ut: float) -> Dictionary:
	var out := {
		"ok": true, "id": str(craft.get("id", "")), "mode": str(craft.get("mode", "")),
		"soi_events": [], "obstacles": [], "final_state": {}, "final_body": str(craft.get("body", "earth")),
		"final_orbit": (craft.get("orbit", {}) as Dictionary).duplicate(true) if craft.get("orbit", {}) is Dictionary else {},
		"segments": 0,
	}
	if str(craft.get("mode", "")) != "orbit":
		return out
	var body := str(craft.get("body", "earth"))
	var orbit: Dictionary = (craft.get("orbit", {}) as Dictionary).duplicate(true) if craft.get("orbit", {}) is Dictionary else {}
	var epoch := float(craft.get("epoch", 0.0))
	var t_cur := ut
	var segment := 0
	while segment < 4:
		segment += 1
		out["segments"] = segment
		var mu := RailsScript.body_mu(body)
		if not RailsScript.is_elliptic(orbit) and float(orbit.get("e", 0.0)) > 1.0:
			# Hyperbolic records are valid; state_at handles them.
			pass
		var st_cur := _state_from_orbit(orbit, epoch, t_cur, mu)
		if not OrbitMathScript.state_finite(st_cur):
			out["ok"] = false
			return out
		# Obstacle (atmosphere top + 10 km) in this body's frame.
		var thr := RailsScript.body_radius(body) + safe_altitude(body)
		var t_obs := first_radius_below(orbit, epoch, mu, t_cur, end_ut, thr)
		var t_limit := end_ut if t_obs < 0.0 else minf(end_ut, t_obs - 1e-6)
		var cross: Dictionary = _find_soi_crossing(body, orbit, epoch, mu, t_cur, t_limit)
		if not cross.is_empty():
			var tc := float(cross.get("time", 0.0))
			var st_cross := _state_from_orbit(orbit, epoch, tc, mu)
			var from_body := body
			var to_body := str(cross.get("to_body", ""))
			var new_state: Dictionary = {}
			var new_mu := 1.0
			if str(cross.get("type", "")) == "soi_entry":
				var cd: Dictionary = cross.get("child", {})
				var parent_mu := mu
				var bs := OrbitMathScript.circular_body_state(parent_mu, float(cd.get("orbit_radius_m", 0.0)), float(cd.get("orbit_period_s", 1.0)), tc)
				new_state = OrbitMathScript._subtract_state(st_cross, bs)
				new_mu = float(cd.get("mu", 1.0))
			else:
				var pd: Dictionary = cross.get("parent", {})
				var parent_mu2 := RailsScript.body_mu(str(pd.get("id", "")))
				var bs2 := OrbitMathScript.circular_body_state(parent_mu2, float(pd.get("orbit_radius_m", 0.0)), float(pd.get("orbit_period_s", 1.0)), tc)
				new_state = OrbitMathScript._add_state(st_cross, bs2)
				new_mu = parent_mu2
			var el: Dictionary = RailsScript.elements_from_state(new_state, new_mu)
			if not bool(el.get("valid", false)):
				out["ok"] = false
				return out
			(out["soi_events"] as Array).append({
				"craft_id": str(craft.get("id", "")), "craft_name": craft_label(craft),
				"time": tc, "type": str(cross.get("type", "")), "from_body": from_body, "to_body": to_body,
				"from_name": str(PlanetCatalogScript.get_planet(from_body).get("name", from_body.capitalize())),
				"to_name": str(PlanetCatalogScript.get_planet(to_body).get("name", to_body.capitalize())),
			})
			body = to_body
			orbit = el.get("orbit", RailsScript.default_orbit())
			epoch = tc
			t_cur = tc
			# If the crossing is at or past the end, stop with that result.
			if t_cur >= end_ut - 1e-6:
				var mu_end0 := RailsScript.body_mu(body)
				var st_end0 := _state_from_orbit(orbit, epoch, end_ut, mu_end0)
				out["final_state"] = st_end0
				out["final_body"] = body
				var el0: Dictionary = RailsScript.elements_from_state(st_end0, mu_end0)
				if not bool(el0.get("valid", false)):
					out["ok"] = false
					return out
				out["final_orbit"] = el0.get("orbit", orbit)
				return out
			continue
		if t_obs >= 0.0:
			(out["obstacles"] as Array).append({
				"craft_id": str(craft.get("id", "")), "craft_name": craft_label(craft),
				"time": t_obs, "body": body,
				"has_atmosphere": RailsScript.body_atmosphere_top(body) > 0.0,
				"body_name": str(PlanetCatalogScript.get_planet(body).get("name", body.capitalize())),
			})
		var st_end := _state_from_orbit(orbit, epoch, end_ut, mu)
		out["final_state"] = st_end
		out["final_body"] = body
		var el_end: Dictionary = RailsScript.elements_from_state(st_end, mu)
		if not bool(el_end.get("valid", false)):
			out["ok"] = false
			return out
		out["final_orbit"] = el_end.get("orbit", orbit)
		return out
	out["ok"] = false
	return out


## Pure final-state validation used after the jump is computed.
static func _entry_state(f: Dictionary) -> Dictionary:
	var st = f.get("state_after", f.get("state", {}))
	return st if st is Dictionary else {}


static func validate_final(fleet, finals: Array, _ut: float) -> Dictionary:
	# finals: [{id, body/body_after, state/state_after, mode, docked}]
	for raw in finals:
		var f: Dictionary = raw
		if str(f.get("mode", "")) != "orbit":
			continue
		var st: Dictionary = _entry_state(f)
		if not OrbitMathScript.state_finite(st):
			return _fail("Can't skip: orbit data is not valid.")
		var body := str(f.get("body_after", f.get("body", "earth")))
		var r := OrbitMathScript.radius(st)
		if r <= RailsScript.body_radius(body):
			var pname := str(PlanetCatalogScript.get_planet(body).get("name", body.capitalize()))
			return _fail("Can't skip: %s would end inside %s." % [str(f.get("name", f.get("id", "craft"))), pname])
	for i in finals.size():
		var a: Dictionary = finals[i]
		if str(a.get("mode", "")) != "orbit":
			continue
		for j in range(i + 1, finals.size()):
			var b: Dictionary = finals[j]
			if str(b.get("mode", "")) != "orbit":
				continue
			if str(a.get("body_after", a.get("body", ""))) != str(b.get("body_after", b.get("body", ""))):
				continue
			if bool(a.get("docked", false)) and bool(b.get("docked", false)):
				continue
			if _pair_distance(_entry_state(a), _entry_state(b)) < PAIR_RANGE_M:
				return _fail("Can't skip: %s and %s would end within 250 m." % [str(a.get("name", a.get("id", "craft"))), str(b.get("name", b.get("id", "craft")))])
	return {"ok": true, "reason": ""}


# ------------------------------------------------------- pair close passes

static func _radius_range(orbit: Dictionary) -> Array:
	var a := float(orbit.get("a", 0.0))
	var e := float(orbit.get("e", 0.0))
	if e < 1.0 and a > 0.0:
		return [a * (1.0 - e), a * (1.0 + e)]
	if e >= 1.0:
		var rp := a * (1.0 - e)
		if rp < 0.0:
			rp = 0.0
		return [rp, INF]
	return [0.0, INF]


static func _orbits_can_meet(ca: Dictionary, cb: Dictionary, limit: float) -> bool:
	var ra := _radius_range(ca.get("orbit", {}) if ca.get("orbit", {}) is Dictionary else {})
	var rb := _radius_range(cb.get("orbit", {}) if cb.get("orbit", {}) is Dictionary else {})
	return float(ra[0]) <= float(rb[1]) + limit and float(rb[0]) <= float(ra[1]) + limit


static func _period_of(craft: Dictionary) -> float:
	var orbit: Dictionary = craft.get("orbit", {}) if craft.get("orbit", {}) is Dictionary else {}
	var a := float(orbit.get("a", 0.0))
	var e := float(orbit.get("e", 0.0))
	if e >= 1.0 or a <= 0.0:
		return 0.0
	var mu := RailsScript.body_mu(str(craft.get("body", "earth")))
	return TAU * sqrt(a * a * a / mu)


static func _pair_dist_at(ca: Dictionary, cb: Dictionary, t: float) -> float:
	var sa := RailsScript.state_for_craft(ca, t)
	var sb := RailsScript.state_for_craft(cb, t)
	return _pair_distance(sa, sb)


static func _scan_pair(ca: Dictionary, cb: Dictionary, t0: float, t1: float, only_below: float) -> Dictionary:
	# Returns {found, time, distance, first_below_time, min_time, min_distance}.
	var out := {"found": false, "time": -1.0, "distance": INF, "first_below_time": -1.0, "min_time": -1.0, "min_distance": INF}
	if t1 <= t0:
		return out
	var ta := _period_of(ca)
	var tb := _period_of(cb)
	var base := ta if (tb <= 0.0 or (ta > 0.0 and ta < tb)) else tb
	var h := 60.0
	if base > 0.0:
		h = clampf(base / 16.0, 1.0, 1800.0)
	else:
		h = 300.0
	var n := maxi(2, int(ceil((t1 - t0) / h)))
	var hh := (t1 - t0) / float(n)
	var d_prev := _pair_dist_at(ca, cb, t0)
	var t_prev := t0
	var best_center := t0
	if d_prev < float(out.min_distance):
		out["min_distance"] = d_prev
		out["min_time"] = t0
		best_center = t0
	if only_below > 0.0 and d_prev <= only_below and float(out.first_below_time) < 0.0:
		out["first_below_time"] = t0
	var prev2_t := t0
	var prev2_d := INF
	var prev3_t := t0
	for i in range(1, n + 1):
		var t := minf(t1, t0 + float(i) * hh)
		var d := _pair_dist_at(ca, cb, t)
		if d < float(out.min_distance):
			out["min_distance"] = d
			out["min_time"] = t
			best_center = t
		if only_below > 0.0 and i >= 2:
			var is_min := prev2_d <= d_prev and d_prev <= d and (prev2_d < d_prev or d_prev < d)
			if is_min:
				var mt := _refine_pair_min(ca, cb, prev2_t, t)
				var md := _pair_dist_at(ca, cb, mt)
				if md < float(out.min_distance):
					out["min_distance"] = md
					out["min_time"] = mt
				if md <= only_below and float(out.first_below_time) < 0.0:
					out["first_below_time"] = mt
					out["found"] = true
					out["time"] = mt
					out["distance"] = md
					return out
		if d < float(out.min_distance):
			pass
		prev3_t = prev2_t
		prev2_t = t_prev
		prev2_d = d_prev
		t_prev = t
		d_prev = d
		if d < float(out.min_distance):
			pass
	if only_below <= 0.0:
		# One refinement around the best sample bracket (closest pass).
		var lo := maxf(t0, best_center - hh)
		var hi := minf(t1, best_center + hh)
		if hi > lo:
			var bt := _refine_pair_min(ca, cb, lo, hi)
			var bd := _pair_dist_at(ca, cb, bt)
			if bd < float(out.min_distance):
				out["min_distance"] = bd
				out["min_time"] = bt
	out["found"] = float(out.first_below_time) >= 0.0
	out["time"] = float(out.first_below_time)
	if float(out.min_time) >= 0.0:
		out["distance"] = float(out.min_distance)
	return out


static func _refine_pair_min(ca: Dictionary, cb: Dictionary, lo: float, hi: float) -> float:
	# Golden-section search for the local distance minimum.
	var gr := 0.6180339887498949
	var a := lo
	var b := hi
	var c := b - gr * (b - a)
	var d := a + gr * (b - a)
	var fc := _pair_dist_at(ca, cb, c)
	var fd := _pair_dist_at(ca, cb, d)
	for _k in 46:
		if fc <= fd:
			b = d
			d = c
			fd = fc
			c = b - gr * (b - a)
			fc = _pair_dist_at(ca, cb, c)
		else:
			a = c
			c = d
			fc = fd
			d = a + gr * (b - a)
			fd = _pair_dist_at(ca, cb, d)
	return 0.5 * (a + b)


static func _pair_stop_event(fleet, ut: float, horizon: float, ctx: Dictionary = {}) -> Dictionary:
	# Earliest future pass under 250 m for any undocked orbiting pair.
	var list: Array = fleet.craft_list()
	var best_t := INF
	var best_a := ""
	var best_b := ""
	for i in list.size():
		var a: Dictionary = list[i]
		if str(a.get("mode", "")) != "orbit":
			continue
		for j in range(i + 1, list.size()):
			var b: Dictionary = list[j]
			if str(b.get("mode", "")) != "orbit":
				continue
			if str(a.get("body", "")) != str(b.get("body", "")):
				continue
			if bool(a.get("docked", false)) and bool(b.get("docked", false)):
				continue
			if not _orbits_can_meet(a, b, PAIR_RANGE_M + 1000.0):
				continue
			var res := _scan_pair(a, b, ut, horizon, PAIR_RANGE_M)
			if bool(res.found) and float(res.first_below_time) < best_t:
				best_t = float(res.first_below_time)
				best_a = craft_label(a)
				best_b = craft_label(b)
	if best_t == INF:
		return {}
	return {"time": best_t, "a": best_a, "b": best_b}


## Horizon for the next closest pass: one synodic cycle plus a period, or four
## periods when the periods match. Capped at the 800-day skip limit.
static func closest_pass_horizon(ca: Dictionary, cb: Dictionary, ut: float) -> float:
	var ta := _period_of(ca)
	var tb := _period_of(cb)
	var span := 30.0 * 86400.0
	if ta > 0.0 and tb > 0.0:
		var diff := absf(1.0 / ta - 1.0 / tb)
		if diff < 1e-12:
			span = 4.0 * maxf(ta, tb)
		else:
			var syn := 1.0 / diff
			if syn <= MAX_SKIP_S:
				span = minf(MAX_SKIP_S, syn + maxf(ta, tb))
			else:
				span = 4.0 * maxf(ta, tb)
	return ut + minf(span, MAX_SKIP_S)


## Closest approach of two records in [t0, t1]. Returns {time, distance} or {}.
static func closest_pass(ca: Dictionary, cb: Dictionary, t0: float, t1: float) -> Dictionary:
	if str(ca.get("mode", "")) != "orbit" or str(cb.get("mode", "")) != "orbit":
		return {}
	if str(ca.get("body", "")) != str(cb.get("body", "")):
		return {}
	var res := _scan_pair(ca, cb, t0, t1, -1.0)
	if float(res.min_time) < 0.0:
		return {}
	return {"time": float(res.min_time), "distance": float(res.min_distance)}


# ---------------------------------------------------------- target resolve

static func _resolve_target(fleet, request: Dictionary, ctx: Dictionary) -> Dictionary:
	var ut := float(request.get("ut", 0.0))
	var target := str(request.get("target", TARGET_CUSTOM))
	var out := {"ok": true, "reason": "", "target_ut": 0.0, "target": target, "window": {}, "pass": {}, "target_craft_id": ""}
	match target:
		TARGET_CUSTOM:
			var days := float(request.get("days", 0.0))
			if not is_finite(days) or days <= 0.0:
				return _fail("Choose a time in the future.")
			if days > MAX_SKIP_DAYS:
				return _fail("Can't skip more than 800 days.")
			out["target_ut"] = ut + days * 86400.0
		"end_ut":
			var end_ut := float(request.get("end_ut", 0.0))
			if not is_finite(end_ut) or end_ut <= ut:
				return _fail("Choose a time in the future.")
			if end_ut - ut > MAX_SKIP_S:
				return _fail("Can't skip more than 800 days.")
			out["target_ut"] = end_ut
		TARGET_WINDOW:
			var spec: Dictionary = request.get("window", ctx.get("window", default_window_spec(str(request.get("body_id", "mars")))))
			var wt := window_time(spec, ut)
			if wt < 0.0:
				return _fail("No launch window found.")
			if wt - ut > MAX_SKIP_S:
				return _fail("Can't skip more than 800 days.")
			out["window"] = spec
			out["target_ut"] = wt
		TARGET_MANEUVER:
			var man = request.get("maneuver", ctx.get("maneuver", {}))
			var m: Dictionary = man if man is Dictionary else {}
			if m.is_empty() or not bool(m.get("active", true)):
				return _fail("No maneuver is planned.")
			var nt := float(m.get("node_time", m.get("time", -1.0)))
			if nt <= ut:
				return _fail("The planned burn is starting now.")
			var lead := BURN_LEAD_S
			if not m.has("burn_time_s") or m.get("burn_time_s") == null:
				lead = BURN_UNKNOWN_LEAD_S
			else:
				lead = maxf(0.0, float(m.get("burn_time_s", 0.0))) * 0.5 + BURN_LEAD_S
			if nt - lead <= ut:
				return _fail("The planned burn starts too soon to skip.")
			if nt - ut > MAX_SKIP_S:
				return _fail("Can't skip more than 800 days.")
			out["target_ut"] = nt
		TARGET_APOAPSIS, TARGET_PERIAPSIS:
			var cid := str(request.get("craft_id", ""))
			var c: Dictionary = _craft_by_id(fleet, cid) if cid != "" else _active_craft(fleet)
			if c.is_empty():
				return _fail("No craft to aim for.")
			var want_apo := target == TARGET_APOAPSIS
			var at := next_apsis_time(c, ut, want_apo)
			if at < 0.0:
				return _fail("No high point ahead." if want_apo else "No low point ahead.")
			if at - ut > MAX_SKIP_S:
				return _fail("Can't skip more than 800 days.")
			out["target_ut"] = at
		TARGET_CLOSEST_PASS:
			var a := _active_craft(fleet)
			var b := _target_craft(fleet, request, ctx)
			if b.is_empty():
				return _fail("Pick a target craft first.")
			if a.is_empty() or str(a.get("id", "")) == str(b.get("id", "")):
				return _fail("Pick a target craft first.")
			if str(a.get("mode", "")) != "orbit" or str(b.get("mode", "")) != "orbit" or str(a.get("body", "")) != str(b.get("body", "")):
				return _fail("That craft is not in the same orbit.")
			var pass_info := closest_pass(a, b, ut, closest_pass_horizon(a, b, ut))
			if pass_info.is_empty():
				return _fail("No closest pass found within 800 days.")
			out["pass"] = pass_info
			out["target_craft_id"] = str(b.get("id", ""))
			out["target_ut"] = float(pass_info.time)
		TARGET_ALARM:
			var at2 := float(request.get("alarm_ut", 0.0))
			if not is_finite(at2) or at2 <= ut:
				return _fail("Choose an alarm time in the future.")
			if at2 - ut > MAX_SKIP_S:
				return _fail("Can't skip more than 800 days.")
			out["target_ut"] = at2
		_:
			return _fail("No time to skip to.")
	if float(out["target_ut"]) <= ut + 1e-6:
		return _fail("Choose a time in the future.")
	return out


# -------------------------------------------------------------- plan/apply

static func _add_stop(stops: Array, ut: float, horizon: float, t: float, kind: String, reason: String) -> void:
	if not is_finite(t):
		return
	if t > horizon + 1e-3:
		return
	var tt := maxf(ut, t)
	stops.append({"time": tt, "kind": kind, "reason": reason})


static func _pick_stop(stops: Array) -> Dictionary:
	var best: Dictionary = {}
	for raw in stops:
		var s: Dictionary = raw
		if best.is_empty():
			best = s
			continue
		var dt := float(s.time) - float(best.time)
		if dt < -1e-3:
			best = s
		elif absf(dt) <= 1e-3:
			var ps := int(STOP_PRIORITY.get(str(s.kind), 99))
			var pb := int(STOP_PRIORITY.get(str(best.kind), 99))
			if ps < pb:
				best = s
	return best


static func _craft_final_entry(craft: Dictionary, adv: Dictionary) -> Dictionary:
	var mode := str(craft.get("mode", ""))
	var e := {
		"id": str(craft.get("id", "")), "name": craft_label(craft), "mode": mode,
		"body_before": str(craft.get("body", "earth")), "body_after": str(adv.get("final_body", craft.get("body", "earth"))),
		"epoch_before": float(craft.get("epoch", 0.0)), "epoch_after": float(craft.get("epoch", 0.0)),
		"orbit_before": (craft.get("orbit", {}) as Dictionary).duplicate(true) if craft.get("orbit", {}) is Dictionary else {},
		"orbit_after": (craft.get("orbit", {}) as Dictionary).duplicate(true) if craft.get("orbit", {}) is Dictionary else {},
		"state_after": {}, "soi_events": (adv.get("soi_events", []) as Array).duplicate(true),
		"docked": bool(craft.get("docked", false)), "changed": false,
	}
	if mode == "orbit":
		e["orbit_after"] = (adv.get("final_orbit", {}) as Dictionary).duplicate(true)
		e["state_after"] = (adv.get("final_state", {}) as Dictionary).duplicate(true)
		e["changed"] = true
	return e


static func summary_text(duration_s: float, finals: Array) -> String:
	var orbit_count := 0
	for raw in finals:
		if str((raw as Dictionary).get("mode", "")) == "orbit":
			orbit_count += 1
	var time_txt := ""
	if duration_s >= 86400.0:
		var days := int(round(duration_s / 86400.0))
		time_txt = "%d %s passed." % [days, "day" if days == 1 else "days"]
	else:
		time_txt = "%s passed." % human_time(duration_s)
	if orbit_count == 0:
		return time_txt + " No craft in orbit."
	return "%s %d craft in orbit." % [time_txt, orbit_count]


static func stop_message(result: Dictionary) -> String:
	if not bool(result.get("ok", false)):
		return str(result.get("reason", ""))
	if bool(result.get("stopped_early", false)):
		return "Stopped early: " + str(result.get("stop_reason", ""))
	return ""


## Plan a skip without changing the fleet. Returns result with per-craft finals.
static func plan(fleet, request: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	if fleet == null:
		return _fail("Can't skip: no fleet.")
	var req := request.duplicate(true)
	if not req.has("ut"):
		req["ut"] = float(fleet.data.get("ut", 0.0)) if "data" in fleet and fleet.data is Dictionary else 0.0
	var ut := float(req.get("ut", 0.0))
	# Rule check at the current time.
	var rules := check_rules(fleet, ut, ctx)
	if not bool(rules.ok):
		return rules
	# Resolve the requested target.
	var rt := _resolve_target(fleet, req, ctx)
	if not bool(rt.ok):
		return rt
	var horizon := float(rt.target_ut)
	if horizon - ut > MAX_SKIP_S + 1e-6:
		return _fail("Can't skip more than 800 days.")
	# Advance every record to the horizon once to collect SOI and interface events.
	var list: Array = fleet.craft_list()
	var active_id := str(fleet.active_id())
	var target_id := str(rt.get("target_craft_id", ""))
	if target_id == "" and fleet.has_method("target"):
		var tgt: Dictionary = fleet.target()
		if str(tgt.get("kind", "")) == "craft" and str(tgt.get("id", "")) != "":
			target_id = str(tgt.get("id", ""))
	var advs: Dictionary = {}
	for raw in list:
		var c: Dictionary = raw
		advs[str(c.get("id", ""))] = advance_craft(c, ut, horizon)
		if not bool((advs[str(c.get("id", ""))] as Dictionary).get("ok", false)):
			return _fail("Can't skip: orbit data is not valid.")
	# Auto-stops.
	var stops: Array = []
	var target_kind := str(rt.target)
	# Planned burn: node - half burn - 5 s, or 60 s before when burn time is unknown.
	var man = req.get("maneuver", ctx.get("maneuver", {}))
	if man is Dictionary and not (man as Dictionary).is_empty() and bool((man as Dictionary).get("active", true)):
		var m: Dictionary = man
		var nt := float(m.get("node_time", m.get("time", -1.0)))
		if nt > ut:
			var lead := BURN_UNKNOWN_LEAD_S
			var known := m.has("burn_time_s") and m.get("burn_time_s") != null
			var burn_reason := "Planned burn starts in 60 s."
			if known:
				lead = maxf(0.0, float(m.get("burn_time_s", 0.0))) * 0.5 + BURN_LEAD_S
				burn_reason = "Planned burn starts in 5 s."
			_add_stop(stops, ut, horizon, nt - lead, "burn", burn_reason)
	# SOI entry/exit 30 s before for the active or targeted craft.
	for raw in list:
		var c: Dictionary = raw
		var cid := str(c.get("id", ""))
		if cid != active_id and cid != target_id:
			continue
		var av: Dictionary = advs[cid]
		for raw_ev in (av.get("soi_events", []) as Array):
			var ev: Dictionary = raw_ev
			var et := float(ev.time)
			var lead_t := SOI_LEAD_S
			var reason := ""
			if str(ev.type) == "soi_entry":
				reason = "%s enters the %s's sphere of influence in 30 s." % [str(ev.craft_name), str(ev.to_name)]
			else:
				reason = "%s leaves the %s's sphere of influence in 30 s." % [str(ev.craft_name), str(ev.from_name)]
			_add_stop(stops, ut, horizon, et - lead_t, "soi", reason)
	# Atmosphere interface (top + 10 km) 30 s before, every craft.
	for raw in list:
		var c: Dictionary = raw
		var av: Dictionary = advs[str(c.get("id", ""))]
		for raw_ob in (av.get("obstacles", []) as Array):
			var ob: Dictionary = raw_ob
			var reason2 := ""
			if bool(ob.get("has_atmosphere", false)):
				reason2 = "%s reaches the atmosphere in 30 s." % str(ob.craft_name)
			else:
				reason2 = "%s drops below the safe height in 30 s." % str(ob.craft_name)
			_add_stop(stops, ut, horizon, float(ob.time) - ATM_LEAD_S, "atmosphere", reason2)
	# Pair passes within 250 m: stop 30 s before.
	var pair_ev := _pair_stop_event(fleet, ut, horizon, ctx)
	if not pair_ev.is_empty():
		_add_stop(stops, ut, horizon, float(pair_ev.time) - PAIR_LEAD_S, "pair", "%s and %s pass within 250 m in 30 s." % [str(pair_ev.a), str(pair_ev.b)])
	# Selected closest pass: stop 30 s before it.
	if target_kind == TARGET_CLOSEST_PASS:
		var bcraft := _craft_by_id(fleet, target_id)
		_add_stop(stops, ut, horizon, horizon - PASS_LEAD_S, "closest_pass", "Closest pass to %s in 30 s." % craft_label(bcraft))
	# Window auto-stop (armed window, or the window target itself).
	var win_spec = req.get("window", {})
	if target_kind == TARGET_WINDOW:
		win_spec = rt.get("window", {})
	if win_spec is Dictionary and not (win_spec as Dictionary).is_empty():
		var wtime := window_time(win_spec, ut)
		if wtime > ut and window_error_deg(win_spec, wtime) <= WINDOW_TOL_DEG:
			_add_stop(stops, ut, horizon, wtime, "window", "Launch window reached.")
	# Selected apoapsis / periapsis target itself is an auto-stop at the apsis.
	if target_kind == TARGET_APOAPSIS or target_kind == TARGET_PERIAPSIS:
		_add_stop(stops, ut, horizon, horizon, target_kind, "Reached apoapsis." if target_kind == TARGET_APOAPSIS else "Reached periapsis.")
	# Alarm auto-stop.
	if req.has("alarm_ut") and float(req.get("alarm_ut", 0.0)) > ut:
		_add_stop(stops, ut, horizon, float(req.get("alarm_ut", 0.0)), "alarm", "Alarm reached.")
	# Live watch hook: a skip rule that turns false during the window (for
	# example an autopilot burn or a docking/transfer action starting).
	if ctx.has("rule_fails_at") and float(ctx.get("rule_fails_at", 0.0)) > ut:
		_add_stop(stops, ut, horizon, float(ctx.get("rule_fails_at", 0.0)), "rule", str(ctx.get("rule_fails_reason", "A skip rule changed.")))
	# Selected apoapsis / periapsis as an armed stop.
	for arm in ["apoapsis", "periapsis"]:
		if bool((req.get("stops", {}) as Dictionary).get(arm, false)) if req.get("stops", {}) is Dictionary else false:
			var ac := _active_craft(fleet)
			var at := next_apsis_time(ac, ut, arm == "apoapsis")
			if at > ut:
				_add_stop(stops, ut, horizon, at, arm, "Reached apoapsis." if arm == "apoapsis" else "Reached periapsis.")
	# Requested end time (with a plain reason for each target).
	# Rule 5 (no atmosphere or terrain entry) and rule 3 (pair within 250 m) are
	# the predicted rule stops above; throttle, phases and docking are checked
	# at the start because the jump is analytic and runs no engines.
	var end_reason := "Reached the time you chose."
	match target_kind:
		TARGET_WINDOW:
			end_reason = "Launch window reached."
		TARGET_MANEUVER:
			end_reason = "Reached the maneuver."
		TARGET_APOAPSIS:
			end_reason = "Reached apoapsis."
		TARGET_PERIAPSIS:
			end_reason = "Reached periapsis."
		TARGET_ALARM:
			end_reason = "Alarm reached."
		TARGET_CLOSEST_PASS:
			end_reason = "Reached closest pass."
	stops.append({"time": horizon, "kind": "end", "reason": end_reason})
	var chosen := _pick_stop(stops)
	var stop_ut := float(chosen.time)
	# Recompute every craft at the chosen stop using the same analytic path.
	var finals: Array = []
	var active_entry: Dictionary = {}
	var all_soi: Array = []
	for raw in list:
		var c: Dictionary = raw
		var cid := str(c.get("id", ""))
		var adv := advance_craft(c, ut, stop_ut)
		if not bool(adv.get("ok", false)):
			return _fail("Can't skip: orbit data is not valid.")
		var entry := _craft_final_entry(c, adv)
		finals.append(entry)
		for raw_ev in (adv.get("soi_events", []) as Array):
			(all_soi as Array).append((raw_ev as Dictionary).duplicate(true))
		if cid == active_id:
			active_entry = entry
	var val := validate_final(fleet, finals, stop_ut)
	if not bool(val.ok):
		return val
	# A craft must not end below its safe height either.
	for raw in finals:
		var f: Dictionary = raw
		if str(f.get("mode", "")) != "orbit":
			continue
		var body := str(f.get("body_after", "earth"))
		var st: Dictionary = f.get("state_after", {})
		var safe_r := RailsScript.body_radius(body) + safe_altitude(body)
		if OrbitMathScript.radius(st) < safe_r:
			return _fail("Can't skip: %s would end below the safe height." % str(f.get("name", f.get("id", "craft"))))
	var duration := stop_ut - ut
	var early := stop_ut < horizon - 0.5
	var result := {
		"ok": true, "reason": "", "ut": ut, "requested_ut": horizon, "target_ut": horizon,
		"stop_ut": stop_ut, "duration_s": duration, "stopped_early": early,
		"target": target_kind, "stop_kind": str(chosen.kind), "stop_reason": str(chosen.reason),
		"target_stop_reason": end_reason, "craft": finals, "soi_events": all_soi,
		"active": active_entry, "active_state": (active_entry.get("state_after", {}) as Dictionary).duplicate(true) if not active_entry.is_empty() else {},
		"active_body": str(active_entry.get("body_after", "")) if not active_entry.is_empty() else "",
		"summary": summary_text(duration, finals),
		"stops": stops,
	}
	result["stop_message"] = stop_message(result)
	return result


## Apply an ok plan to the fleet records. No engines, no landing, no contact.
## Autosaves with reason "time_skip" and returns the same plan.
static func apply(fleet, planned: Dictionary) -> Dictionary:
	if fleet == null or not bool(planned.get("ok", false)):
		return planned
	var stop_ut := float(planned.get("stop_ut", planned.get("ut", 0.0)))
	if "data" in fleet and fleet.data is Dictionary:
		fleet.data["ut"] = stop_ut
	for raw in (planned.get("craft", []) as Array):
		var entry: Dictionary = raw
		if not bool(entry.get("changed", false)):
			continue
		var rec: Dictionary = fleet.get_craft(str(entry.get("id", "")))
		if rec.is_empty():
			continue
		rec["body"] = str(entry.get("body_after", rec.get("body", "earth")))
		rec["orbit"] = (entry.get("orbit_after", {}) as Dictionary).duplicate(true)
		rec["epoch"] = stop_ut
		rec["mode"] = "orbit"
	# Log every processed SOI crossing on the fleet runtime log.
	if fleet.get("skip_log") is Array:
		for raw in (planned.get("soi_events", []) as Array):
			var ev: Dictionary = (raw as Dictionary).duplicate(true)
			ev["skip_ut"] = stop_ut
			(fleet.skip_log as Array).append(ev)
	if fleet.has_method("set_last_skip"):
		fleet.set_last_skip(planned)
	if fleet.has_method("autosave"):
		fleet.autosave("time_skip")
	return planned
