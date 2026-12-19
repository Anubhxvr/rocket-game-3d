extends SceneTree
## Round 26 docking checks: port compatibility and all refusal reasons, plane
## match, Hohmann/phasing choice, burn timing and weak-engine refusal, TimeSkip
## coast accuracy, velocity match, terminal RCS profile and capture thresholds,
## every abort condition, Manual using the same plan/read-outs, dock sections
## and fuel ownership, undock split, save v4 round trip and Map target card UI.

const Store = preload("res://scripts/craft_store.gd")
const Fleet = preload("res://scripts/craft_fleet.gd")
const Rails = preload("res://scripts/craft_rails.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const Docking = preload("res://scripts/docking.gd")
const CraftParts = preload("res://scripts/craft_parts.gd")
const MapScript = preload("res://scripts/orbit_map.gd")

class FakeHud extends Control:
	var advanced: bool = false
	func is_advanced() -> bool:
		return advanced

class FakeDockGM extends RefCounted:
	var fleet = null
	var ctx: Dictionary = {}
	var session: Dictionary = {}
	func docking_context() -> Dictionary:
		return ctx
	func get_craft_fleet():
		return fleet
	func plan_docking(req: Dictionary = {}) -> Dictionary:
		return fleet.plan_docking(req, ctx)
	func start_docking(plan: Dictionary, mode: String = "auto") -> Dictionary:
		session = Docking.start_session(plan, mode)
		return session
	func abort_docking(reason: String = "pilot pressed Stop") -> Dictionary:
		if not session.is_empty():
			session = Docking.abort_session(session, reason)
		return session
	func undock_active_assembly(sep: float = 0.5) -> Dictionary:
		return fleet.undock_assembly(fleet.active_id(), sep, {"ut": float(fleet.data.get("ut", 0.0))})

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R26_DOCK_CHECK: " + msg)
	return ok

func _part(type_name: String, variant: String = "pod", pos: Array = [0, 0, 0]) -> Dictionary:
	return {"type": type_name, "variant": variant, "section": 0, "parent": -1, "pos": pos, "rot": [0, 0, 0, 1], "palette": [], "fuel": [], "heat": 0.0}

func _parts(with_port: bool = true, with_fuel: bool = true) -> Array:
	var arr: Array = [_part("command", "command_pod"), _part("ship_tank", "standard_300")]
	if with_port:
		arr.append(_part("docking_port", "open_port", [0, 3, 0]))
	arr[1]["fuel"] = [[500, 500]] if with_fuel else [[0, 500]]
	return arr

func _circ_orbit(radius: float, phase: float = 0.0, body: String = "earth", inc_deg: float = 0.0) -> Dictionary:
	var mu: float = Rails.body_mu(body)
	var v: float = sqrt(mu / radius)
	var inc := deg_to_rad(inc_deg)
	var st: Dictionary = OrbitMath.make_state(radius * cos(phase), radius * sin(phase) * cos(inc), radius * sin(phase) * sin(inc), -v * sin(phase), v * cos(phase) * cos(inc), v * cos(phase) * sin(inc))
	return Rails.elements_from_state(st, mu).orbit

func _ellipse_orbit(a: float, e: float, nu: float = 0.0, body: String = "earth") -> Dictionary:
	var mu: float = Rails.body_mu(body)
	var el := {"a": a, "e": e, "i": 0.0, "raan": 0.0, "argp": 0.0, "nu": nu}
	var st: Dictionary = OrbitMath.state_from_elements(el, mu)
	return Rails.elements_from_state(st, mu).orbit

func _add(fleet, id: String, name: String, mode: String, body: String = "earth", orbit: Dictionary = {}, parts: Array = [], design: Dictionary = {}) -> String:
	var raw := {
		"id": id, "name": name, "kind": "ship", "body": body, "mode": mode, "epoch": 0.0, "orbit": orbit,
		"landed": {"lat": 0.0, "lon": 0.0, "alt": 0.0, "facing": 0.0, "sit": 1.0 if mode == "landed" else 0.0},
		"sections": [{"name": name, "fuel_owner": true}],
		"parts": parts if not parts.is_empty() else _parts(), "docked": false,
	}
	if not design.is_empty():
		raw["design"] = design
	return Store.add_craft(fleet.data, raw)

func _fixture(phase_deg: float = 30.0, r1: float = 8000000.0, r2: float = 0.0, inc_deg: float = 0.0, with_port: bool = true) -> Fleet:
	var f = Fleet.new(false)
	f.data = Store.default_data()
	if r2 <= 0.0:
		r2 = r1
	_add(f, "c_0001", "Aether", "orbit", "earth", _circ_orbit(r1, 0.0), _parts(with_port), {"design_name": "Coastal Standard", "nose_id": "starship_nose"})
	_add(f, "c_0002", "Tanker", "orbit", "earth", _circ_orbit(r2, deg_to_rad(phase_deg), "earth", inc_deg), _parts(with_port))
	f.data["active"] = "c_0001"
	f.data["target"] = {"kind": "craft", "id": "c_0002"}
	return f

func _ctx(f = null, dv: float = 3000.0, accel: float = 10.0) -> Dictionary:
	var ut := 0.0
	if f != null:
		ut = float(f.data.get("ut", 0.0))
	return {
		"ut": ut, "throttle": 0.0, "engines_on": false, "rcs": false, "autopilot_burn": false,
		"has_rcs": true, "rcs_fuel": true, "target_has_rcs": true, "target_rcs_fuel": true,
		"target_spin_dps": 0.0, "dv_available_mps": dv, "engine_accel_mps2": accel,
		"active_id": "c_0001", "target_id": "c_0002",
	}

func _reason_has(res: Dictionary, needle: String, label: String) -> void:
	check(not bool(res.get("ok", true)), label + " must refuse")
	var r := str(res.get("reason", ""))
	check(r.contains(needle), label + " reason wrong: " + r)
	check(bool(res.get("craft_intact", true)), label + " refusal must leave craft intact")

func _control(controls: Array, id: String) -> Dictionary:
	for raw in controls:
		var c: Dictionary = raw
		if str(c.get("id", "")) == id:
			return c
	return {}

func _test_ports_and_refusals() -> void:
	# Port metadata: all open ports, nearest picked toward the target side.
	var c := {"parts": [_part("docking_port", "open_port", [0, 5, 0]), _part("docking_port", "open_port", [0, -2, 0])]}
	var ports: Array = CraftParts.open_ports(c)
	check(ports.size() == 2, "open_ports must list both open ports")
	var near: Dictionary = CraftParts.nearest_open_port(c, Vector3(0, -3, 0))
	check(is_equal_approx((near.get("local_pos", Vector3.ZERO) as Vector3).y, -2.0), "nearest_open_port must pick the closer port")
	check(CraftParts.craft_has_rcs(f_leak()) and CraftParts.craft_has_rcs_fuel(f_leak()), "command craft must report RCS and tank fuel")
	check(not CraftParts.craft_has_open_port({"parts": [_part("command", "command_pod")]}), "craft with no docking port must not report an open port")
	# Valid pair picks nearest compatible open port on each side.
	var f0 := _fixture()
	var comp0: Dictionary = Docking.check_compatibility(f0, "c_0001", "c_0002", _ctx(f0))
	check(bool(comp0.get("ok", false)), "valid pair should be compatible: " + str(comp0.get("reason", "")))
	check(not (comp0.get("port_a", {}) as Dictionary).is_empty() and not (comp0.get("port_b", {}) as Dictionary).is_empty(), "compatible pair must select a port on both craft")

	# Different SOI.
	var f := _fixture()
	var moon_orbit: Dictionary = _circ_orbit(2000000.0, 0.0, "moon")
	var tgt: Dictionary = f.get_craft("c_0002").duplicate(true)
	tgt["id"] = "c_0003"; tgt["body"] = "moon"; tgt["orbit"] = moon_orbit
	Store.add_craft(f.data, tgt)
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0003", _ctx(f)), "different worlds", "different SOI")
	# Landed target.
	f = _fixture(); f.data["craft"][1]["mode"] = "landed"
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", _ctx(f)), "target is landed", "landed target")
	# Suborbital target (periapsis below surface).
	f = _fixture(); f.data["craft"][1]["orbit"] = _ellipse_orbit(6500000.0, 0.03)
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", _ctx(f)), "suborbital", "suborbital target")
	# Target in atmosphere (periapsis above surface, below atmosphere top).
	f = _fixture(); f.data["craft"][1]["orbit"] = _circ_orbit(6400000.0, 0.0)
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", _ctx(f)), "atmosphere", "atmosphere target")
	# Eccentricity over 0.1.
	f = _fixture(); f.data["craft"][1]["orbit"] = _ellipse_orbit(8000000.0, 0.12)
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", _ctx(f)), "eccentricity is over 0.10", "eccentricity")
	# Inclination difference over 5 deg.
	f = _fixture(30.0, 8000000.0, 0.0, 8.0)
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", _ctx(f)), "plane difference is over 5 deg", "inclination")
	# Hohmann wait over 24 h (close radii, wrong phase).
	var refused_wait := false
	var wait_reason := ""
	for deg in [0.0, 20.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]:
		var fw := _fixture(deg, 8000000.0, 8009000.0)
		var rw: Dictionary = Docking.check_compatibility(fw, "c_0001", "c_0002", _ctx(fw))
		if not bool(rw.get("ok", true)) and str(rw.get("reason", "")).contains("more than 6 orbits or a wait over 24 h"):
			refused_wait = true
			wait_reason = str(rw.get("reason", ""))
			break
	check(refused_wait, "long phasing wait must refuse plainly: " + wait_reason)
	# No RCS or RCS fuel.
	f = _fixture()
	check(bool(Docking.check_compatibility(f, "c_0001", "c_0002", _ctx(f)).get("ok", false)), "control pair should be compatible")
	var no_rcs := _ctx(f); no_rcs["has_rcs"] = false
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", no_rcs), "your craft has no RCS", "no RCS")
	var no_trcs := _ctx(f); no_trcs["target_has_rcs"] = false
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", no_trcs), "target has no RCS", "target no RCS")
	var no_fuel := _ctx(f); no_fuel["rcs_fuel"] = false
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", no_fuel), "your craft has no RCS fuel", "no RCS fuel")
	var no_tfuel := _ctx(f); no_tfuel["target_rcs_fuel"] = false
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", no_tfuel), "target has no RCS fuel", "target no RCS fuel")
	# No compatible open port.
	f = _fixture(30.0, 8000000.0, 0.0, 0.0, true); f.data["craft"][1]["parts"] = _parts(false)
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", _ctx(f)), "no compatible open port", "no open port")
	# Target spin over 2 deg/s.
	f = _fixture()
	var spin := _ctx(f); spin["target_spin_dps"] = 2.5
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", spin), "spin is over 2 deg/s", "target spin")
	# Not enough speed change with 20% reserve.
	var plan_low: Dictionary = f.plan_docking({"ut": 0.0}, _ctx(f, 100.0))
	_reason_has(plan_low, "not enough speed change with 20% reserve", "reserve check")
	# Another undocked craft within 250 m.
	var close_orbit: Dictionary = _circ_orbit(8000000.0, 10.0 / 8000000.0)
	_add(f, "c_0003", "Neighbour", "orbit", "earth", close_orbit)
	_reason_has(Docking.check_compatibility(f, "c_0001", "c_0002", _ctx(f)), "another craft is within 250 m", "nearby craft")

func f_leak() -> Dictionary:
	return {"parts": _parts()}

func _test_planner_and_choices() -> void:
	# Plane match burn: dv = 2 v sin(di/2), automatic only up to 5 deg.
	var mu: float = Rails.body_mu("earth")
	var v_a: float = sqrt(mu / 8000000.0)
	var want_plane: float = 2.0 * v_a * sin(deg_to_rad(2.0) * 0.5)
	check(absf(Docking.plane_match_dv(v_a, 2.0) - want_plane) < 1e-9, "plane match dv formula wrong: %s vs %s" % [str(Docking.plane_match_dv(v_a, 2.0)), str(want_plane)])
	var plane_ro: Dictionary = Docking.make_readouts({"dv_plane": want_plane, "dv_available": 1000.0})
	check(str(plane_ro.get("plane_text", "")) == "Plane match %d m/s" % int(round(want_plane)), "plane readout wrong: " + str(plane_ro.get("plane_text", "")))
	check(bool(Docking.check_compatibility(_fixture(30.0, 8000000.0, 0.0, 5.0), "c_0001", "c_0002", _ctx()).get("ok", false)), "plane difference of 5 deg must be allowed for Auto")
	# Phasing choice: same orbit, target ahead 30 deg, lowest dv, read-outs present.
	var f := _fixture(30.0)
	var plan: Dictionary = f.plan_docking({"ut": 0.0}, _ctx(f))
	check(bool(plan.get("ok", false)), "phasing plan must succeed: " + str(plan.get("reason", "")))
	check(str(plan.get("kind", "")) == "phasing", "same orbit must choose phasing: " + str(plan.get("kind", "")))
	check(int(plan.get("catch_up_orbits", 0)) >= 1 and int(plan.get("catch_up_orbits", 0)) <= 6, "phasing k must be 1..6")
	check(str(plan.get("target_ahead_text", "")).begins_with("Target ahead "), "target ahead readout missing: " + str(plan.get("target_ahead_text", "")))
	check(str(plan.get("catch_up_text", "")).begins_with("Catch up "), "catch up readout missing: " + str(plan.get("catch_up_text", "")))
	check(str(plan.get("total_text", "")).begins_with("Total "), "total readout missing: " + str(plan.get("total_text", "")))
	check(str(plan.get("trip_text", "")).begins_with("Trip "), "trip readout missing: " + str(plan.get("trip_text", "")))
	check(str(plan.get("wait_text", "")).begins_with("Wait "), "wait readout missing: " + str(plan.get("wait_text", "")))
	check(str(plan.get("burn_text", "")).begins_with("Burn "), "burn readout missing: " + str(plan.get("burn_text", "")))
	check(str(plan.get("dv_left_text", "")).contains("(reserve 20%)"), "dv left readout missing reserve: " + str(plan.get("dv_left_text", "")))
	check(str(plan.get("closest_pass_text", "")).begins_with("Closest pass "), "closest pass readout missing: " + str(plan.get("closest_pass_text", "")))
	check(str(plan.get("speed_vs_target_text", "")).begins_with("Speed vs target "), "speed vs target readout missing: " + str(plan.get("speed_vs_target_text", "")))
	# Burn start = node - half burn - 1 s, burn time = dv / acceleration.
	var burn_t: float = float(plan.get("burn_s", 0.0))
	check(absf(burn_t - float(plan.get("burn_dv", 0.0)) / 10.0) < 1e-6, "burn time must be dv / acceleration")
	check(absf(float(plan.get("burn_start", 0.0)) - (float(plan.get("node_time", 0.0)) - burn_t * 0.5 - 1.0)) < 1e-6, "burn start timing wrong")
	# Weak engine: burn longer than 10% of period refuses with exact plain words.
	var weak: Dictionary = f.plan_docking({"ut": 0.0}, _ctx(f, 3000.0, 0.001))
	_reason_has(weak, "Engine too weak for an automatic burn", "weak engine")
	# Candidate choice: lowest total dv, tie goes to shorter time.
	var c_short := {"dv_total": 100.0, "total_time_s": 500.0, "kind": "tie_short"}
	var c_long := {"dv_total": 100.0, "total_time_s": 900.0, "kind": "tie_long"}
	var c_costly := {"dv_total": 120.0, "total_time_s": 100.0, "kind": "costly"}
	var picked: Dictionary = Docking.choose_candidate([c_long, c_costly, c_short])
	check(str(picked.get("kind", "")) == "tie_short", "tie must pick shorter time")
	var picked2: Dictionary = Docking.choose_candidate([c_costly, c_short])
	check(str(picked2.get("kind", "")) == "tie_short", "lowest dv must win")
	# Hohmann between different radii: lower total, accurate coast intercept via TimeSkip.
	var fh := _fixture(40.0, 8000000.0, 10000000.0)
	var ph: Dictionary = fh.plan_docking({"ut": 0.0}, _ctx(fh))
	check(bool(ph.get("ok", false)), "Hohmann plan must succeed: " + str(ph.get("reason", "")))
	check(str(ph.get("kind", "")) == "hohmann", "different radii must choose Hohmann: " + str(ph.get("kind", "")))
	check(float(ph.get("intercept_distance_m", 1e9)) <= Docking.MISS_TOL_M, "Hohmann coast intercept too far: " + str(ph.get("intercept_distance_m", -1.0)))
	# Velocity match read-out equals relative speed at the verified intercept.
	var fsa: Dictionary = ph.get("coast_active_state", {}) if ph.get("coast_active_state", {}) is Dictionary else {}
	var fsb: Dictionary = ph.get("coast_target_state", {}) if ph.get("coast_target_state", {}) is Dictionary else {}
	var rel: float = Docking._rel_speed(fsa, fsb)
	check(absf(float(ph.get("match_dv", 0.0)) - rel) < 1e-3, "match dv must equal final relative speed")
	# Plane match + transfer + match totals.
	check(absf(float(ph.get("total_dv", 0.0)) - (float(ph.get("dv_plane", 0.0)) + float(ph.get("burn_dv", 0.0)) + float(ph.get("match_dv", 0.0)))) < 1e-6, "total dv must add plane, burn and match")
	check(absf(float(ph.get("total_dv", 0.0)) - (float(ph.get("burn_dv", 0.0)) + float(ph.get("match_dv", 0.0)))) < 1e-6, "no plane burn for coplanar pair")
	# Coast stops outside 250 m (auto-warp never enters the pair minimum).
	var coast_stop: float = float(ph.get("coast_stop_ut", 0.0))
	var mu2: float = Rails.body_mu("earth")
	var sa_stop: Dictionary = Rails.state_at(ph.get("post_orbit", {}) as Dictionary, float(ph.get("post_epoch", 0.0)), coast_stop, mu2)
	var b_rec: Dictionary = fh.get_craft("c_0002")
	var sb_stop: Dictionary = Rails.state_at(b_rec.get("orbit", {}) as Dictionary, float(b_rec.get("epoch", 0.0)), coast_stop, mu2)
	var stop_dist: float = Docking._distance(sa_stop, sb_stop)
	check(stop_dist >= 245.0 and stop_dist < 1500.0, "coast stop must be near the 250 m edge: " + str(stop_dist))
	# Coast TimeSkip rules still block engines on.
	var bad_ctx := _ctx(fh); bad_ctx["throttle"] = 0.5
	var blocked: Dictionary = fh.plan_docking({"ut": 0.0}, bad_ctx)
	_reason_has(blocked, "coast is blocked", "coast time skip rule")

func _test_terminal_and_abort() -> void:
	# Closing profile: 1.0 at 100 m, 0.3 below 10 m, 0.2 at contact.
	check(is_equal_approx(Docking.closing_limit(100.0), 1.0), "closing limit at 100 m must be 1.0")
	check(is_equal_approx(Docking.closing_limit(50.0), 1.0), "closing limit at 50 m must be 1.0")
	check(is_equal_approx(Docking.closing_limit(9.9), 0.3), "closing limit below 10 m must be 0.3")
	check(is_equal_approx(Docking.closing_limit(0.2), 0.2), "closing limit at contact must be 0.2")
	# Capture thresholds.
	check(Docking.can_capture(0.2, 0.15, 5.0), "capture must accept speed 0.2, lateral 0.15, axis 5 deg")
	check(not Docking.can_capture(0.21, 0.0, 0.0), "capture must reject speed over 0.2")
	check(not Docking.can_capture(0.1, 0.16, 0.0), "capture must reject lateral over 0.15")
	check(not Docking.can_capture(0.1, 0.0, 5.1), "capture must reject axis over 5 deg")
	# Full Auto terminal profile reaches capture with safe margins.
	var sim: Dictionary = Docking.simulate_terminal({}, 0.1, 4000)
	check(bool(sim.get("captured", false)), "Auto terminal must capture: " + str(sim.get("reason", "")))
	var st: Dictionary = sim.get("state", {})
	check(float(st.get("closing_speed", 9.0)) <= 0.2 + 1e-9, "capture closing speed over 0.2")
	check(float(st.get("lateral_offset", 9.0)) <= 0.15 + 1e-9, "capture lateral over 0.15")
	check(float(st.get("axis_error_deg", 99.0)) <= 5.0 + 1e-9, "capture axis over 5 deg")
	# Snapshot read-outs match the requested wording shape.
	var snap: Dictionary = Docking.terminal_snapshot({"distance": 84.0, "closing_speed": 0.6, "lateral_offset": 0.3, "axis_error_deg": 2.0})
	check(str(snap.get("distance_text", "")) == "Distance 84 m", "distance readout wrong: " + str(snap.get("distance_text", "")))
	check(str(snap.get("closing_text", "")) == "Closing 0.6 m/s", "closing readout wrong: " + str(snap.get("closing_text", "")))
	check(str(snap.get("offset_text", "")) == "Offset 0.3 m", "offset readout wrong: " + str(snap.get("offset_text", "")))
	check(str(snap.get("align_text", "")) == "Align 2 deg", "align readout wrong: " + str(snap.get("align_text", "")))
	# Every abort condition.
	check(Docking.check_abort({"stop": true}, "auto") == "pilot pressed Stop", "Stop must abort")
	check(Docking.check_abort({"axis_error_deg": 16.0}, "auto").contains("15 deg"), "alignment over 15 deg must abort")
	check(Docking.check_abort({"distance": 50.0, "closing_speed": 1.3}, "auto").contains("20%"), "closing over limit by more than 20% must abort")
	check(not Docking.check_abort({"distance": 50.0, "closing_speed": 1.19}, "auto").contains("20%"), "closing within 20% must not abort")
	check(Docking.check_abort({"collision_predicted": true}, "auto").contains("collision"), "predicted collision must abort")
	check(Docking.check_abort({"rcs_fuel": 0.0}, "auto").contains("dry"), "dry RCS must abort")
	check(Docking.check_abort({"manual_input": true}, "auto").contains("manual input"), "manual input in Auto must abort")
	check(Docking.check_abort({"manual_input": true, "distance": 30.0, "closing_speed": 0.5}, "manual") == "", "manual input in Manual must be control, not abort")
	var auto_step: Dictionary = Docking.terminal_step({"distance": 30.0, "closing_speed": 0.5, "manual_input": true}, 0.1, "auto", {})
	check(bool(auto_step.get("aborted", false)), "Auto step must abort on manual input")
	var man_step: Dictionary = Docking.terminal_step({"distance": 30.0, "closing_speed": 0.5, "lateral_offset": 1.0, "axis_error_deg": 6.0}, 0.1, "manual", {"closing_speed": 0.6, "lateral_rate": -0.5, "align_rate_deg": -2.0, "manual_input": true})
	check(not bool(man_step.get("aborted", false)), "Manual step must keep flying on manual input: " + str(man_step.get("reason", "")))
	check(float((man_step.get("state", {}) as Dictionary).get("distance", 30.0)) < 30.0, "Manual step should close in")
	# Abort and Auto/Manual share one plan and read-outs; abort leaves both intact.
	var f := _fixture(30.0)
	var plan: Dictionary = f.plan_docking({"ut": 0.0}, _ctx(f))
	var count_before: int = f.count()
	var auto_s: Dictionary = Docking.start_session(plan, "auto")
	var man_s: Dictionary = Docking.start_session(plan, "manual")
	check(bool(auto_s.get("ok", false)) and bool(man_s.get("ok", false)), "Auto and Manual sessions must start from the same plan")
	check(str((auto_s.get("plan", {}) as Dictionary).get("total_text", "")) == str((man_s.get("plan", {}) as Dictionary).get("total_text", "")), "Manual must use the same plan as Auto")
	var ar: Dictionary = Docking.session_readouts(auto_s)
	var mr: Dictionary = Docking.session_readouts(man_s)
	check(str(ar.get("total_text", "")) == str(mr.get("total_text", "")) and str(ar.get("trip_text", "")) == str(mr.get("trip_text", "")), "Manual read-outs must match Auto")
	check(str(ar.get("mode_label", "")) == "Auto Dock" and str(mr.get("mode_label", "")) == "Manual", "mode labels wrong")
	var stopped: Dictionary = Docking.abort_session(man_s, "pilot pressed Stop")
	check(bool(stopped.get("aborted", false)) and bool(stopped.get("craft_intact", false)) and not bool(stopped.get("ok", true)), "abort must keep both craft intact and mark session aborted")
	check(f.count() == count_before and not f.get_craft("c_0002").is_empty(), "abort must not change the fleet")

func _test_dock_undock_v4() -> void:
	var f := _fixture(30.0)
	var plan: Dictionary = f.plan_docking({"ut": 0.0}, _ctx(f))
	check(bool(plan.get("ok", false)), "dock plan must succeed: " + str(plan.get("reason", "")))
	var docked: Dictionary = f.dock_to_target(plan, _ctx(f))
	check(bool(docked.get("ok", false)), "dock must succeed: " + str(docked.get("reason", "")))
	check(f.count() == 1, "dock must remove the target craft and keep one assembly")
	var asm: Dictionary = f.active_craft()
	check(str(asm.get("id", "")) == "c_0001" and bool(asm.get("docked", false)), "assembly must keep active id and docked flag")
	check(str(asm.get("name", "")) == "Aether + Tanker", "assembly name wrong: " + str(asm.get("name", "")))
	check(f.get_craft("c_0002").is_empty() and str(f.target().get("id", "")) == "", "dock must clear target")
	var secs: Array = asm.get("sections", [])
	check(secs.size() == 2, "assembly must have two sections")
	check(str((secs[0] as Dictionary).get("name", "")) == "Aether" and str((secs[1] as Dictionary).get("name", "")) == "Tanker", "section names must be kept")
	check(bool((secs[0] as Dictionary).get("fuel_owner", false)) and bool((secs[1] as Dictionary).get("fuel_owner", false)), "both sections must keep fuel ownership")
	check(str((secs[0] as Dictionary).get("source_id", "")) == "c_0001" and str((secs[1] as Dictionary).get("source_id", "")) == "c_0002", "sections must keep source craft ids")
	# Target parts are remapped onto section 1.
	var sec1_parts := 0
	for raw_p in (asm.get("parts", []) as Array):
		if int((raw_p as Dictionary).get("section", 0)) == 1:
			sec1_parts += 1
	check(sec1_parts >= 3, "target parts must move to the second section")
	check(not f.save_events.is_empty() and str(f.save_events[-1].reason) == "docking", "dock must autosave with docking reason")
	# Save v4 JSON round trip keeps sections, source ids and compact design.
	check(Store.VERSION == 4, "save version must stay 4")
	var parsed: Dictionary = Store._parse_text(JSON.stringify(f.data))
	check(bool(parsed.get("ok", false)), "v4 round trip must parse: " + str(parsed.get("reason", "")))
	var rt: Dictionary = parsed.get("data", {})
	check(int(rt.get("version", 0)) == 4, "v4 round trip version wrong")
	var rt_craft: Array = rt.get("craft", [])
	check(rt_craft.size() == 1, "v4 round trip must keep one craft")
	var rt_asm: Dictionary = rt_craft[0]
	var rt_secs: Array = rt_asm.get("sections", [])
	check(rt_secs.size() == 2 and str((rt_secs[1] as Dictionary).get("source_id", "")) == "c_0002", "v4 round trip must preserve section source ids")
	check(rt_asm.get("design", null) is Dictionary and str((rt_asm.get("design", {}) as Dictionary).get("design_name", "")) == "Coastal Standard", "v4 round trip must preserve saved design for the proxy")
	# Undock splits by section into new ids with a small separation velocity.
	var und: Dictionary = f.undock_assembly(f.active_id(), 0.5, {"ut": float(f.data.ut)})
	check(bool(und.get("ok", false)), "undock must succeed: " + str(und.get("reason", "")))
	check(f.count() == 2, "undock must restore two craft")
	var ids: Array = und.get("craft_ids", [])
	check(ids.size() == 2 and str(ids[0]) != "c_0001" and str(ids[1]) != "c_0002" and str(ids[0]) != str(ids[1]), "undock must create new ids: " + str(ids))
	check(str(f.active_id()) == str(ids[0]), "undock must make the first section active")
	var u0: Dictionary = f.get_craft(str(ids[0]))
	var u1: Dictionary = f.get_craft(str(ids[1]))
	check(not bool(u0.get("docked", true)) and not bool(u1.get("docked", true)), "undocked craft must not be docked")
	check(str((u0.get("sections", []) as Array)[0].get("name", "")) == "Aether" and str((u1.get("sections", []) as Array)[0].get("name", "")) == "Tanker", "undock section names wrong")
	check(bool((u0.get("sections", []) as Array)[0].get("fuel_owner", false)) and bool((u1.get("sections", []) as Array)[0].get("fuel_owner", false)), "undock fuel ownership wrong")
	check(str(u0.get("name", "")) == "Aether" and str(u1.get("name", "")) == "Tanker", "undock names wrong")
	var s0: Dictionary = Rails.state_for_craft(u0, float(und.get("ut", 0.0)))
	var s1: Dictionary = Rails.state_for_craft(u1, float(und.get("ut", 0.0)))
	var sep_speed: float = Docking._rel_speed(s0, s1)
	check(absf(sep_speed - 1.0) < 0.05, "undock separation speed must be about 1 m/s: " + str(sep_speed))
	check(not f.save_events.is_empty() and str(f.save_events[-1].reason) == "undocking", "undock must autosave with undocking reason")
	# Undock refuses cleanly on a single craft.
	var single: Dictionary = f.undock_assembly(str(ids[0]), 0.5, {"ut": float(f.data.ut)})
	_reason_has(single, "not a docked assembly", "undock single craft")

func _test_ui() -> void:
	var f := _fixture(30.0)
	var gm := FakeDockGM.new()
	gm.fleet = f
	gm.ctx = _ctx(f)
	var hud := FakeHud.new()
	var map = MapScript.new()
	root.add_child(map)
	root.add_child(hud)
	map.setup(gm, hud)
	map.set_craft_fleet(f)
	map.apply_layout(Vector2(844, 390))
	map.open_map()
	map._build_controls()
	# Target card appears because a target craft is selected; Plan Dock is 44 px.
	var controls: Array = map.docking_controls_for_test()
	var plan_btn := _control(controls, "dock_plan")
	check(not plan_btn.is_empty(), "Plan Dock button missing on target card")
	check((plan_btn.get("rect", Rect2()) as Rect2).size.x >= 44.0 and (plan_btn.get("rect", Rect2()) as Rect2).size.y >= 44.0, "Plan Dock must be at least 44 px")
	check(not map._dock_card_visible() == false, "target card must be visible when a target craft is selected")
	# Flow: Plan Dock -> read-outs/refusal -> Auto Dock + Manual -> Stop.
	map._activate("dock_plan")
	check(bool(map.docking_plan_for_test().get("ok", false)), "Map Plan Dock must plan: " + str(map.docking_plan_for_test().get("reason", "")))
	check(map.docking_feedback_text() == "Dock plan ready", "plan feedback wrong: " + map.docking_feedback_text())
	controls = map.docking_controls_for_test()
	check(not _control(controls, "dock_auto").is_empty() and not _control(controls, "dock_manual").is_empty(), "Auto Dock and Manual buttons missing after plan")
	var amber := 0
	for raw in controls:
		if bool((raw as Dictionary).get("amber", false)):
			amber += 1
	check(amber == 1, "target card must show exactly one amber action, got " + str(amber))
	# Layouts: card and every control fit all three sizes, >=44 px, no overlap.
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		map.apply_layout(sz)
		map._build_controls()
		var cr: Rect2 = map.docking_card_rect_for_test()
		check(cr.position.x >= 0.0 and cr.position.y >= 0.0 and cr.end.x <= sz.x and cr.end.y <= sz.y, "target card outside %s: %s" % [str(sz), str(cr)])
		var cc: Array = map.docking_controls_for_test()
		for raw in cc:
			var c: Dictionary = raw
			var r: Rect2 = c.get("rect", Rect2())
			check(r.size.x >= 44.0 and r.size.y >= 44.0, "card control %s under 44 px at %s" % [str(c.get("id", "")), str(sz)])
			check(r.position.x >= cr.position.x and r.position.y >= cr.position.y and r.end.x <= cr.end.x and r.end.y <= cr.end.y, "card control %s outside card at %s" % [str(c.get("id", "")), str(sz)])
		for i in cc.size():
			for j in range(i + 1, cc.size()):
				if ((cc[i] as Dictionary).rect as Rect2).intersects((cc[j] as Dictionary).rect as Rect2):
					check(false, "card controls overlap at %s" % str(sz))
	map.apply_layout(Vector2(844, 390))
	map._build_controls()
	# Manual mode uses the same plan and read-outs.
	map._activate("dock_manual")
	var man_s: Dictionary = map.docking_session_for_test()
	check(str(man_s.get("mode", "")) == "manual" and bool(man_s.get("ok", false)), "Manual button must start Manual mode")
	check(str((man_s.get("plan", {}) as Dictionary).get("total_text", "")) == str(map.docking_plan_for_test().get("total_text", "")), "Manual must use the same plan")
	controls = map.docking_controls_for_test()
	check(not _control(controls, "dock_stop").is_empty(), "Stop button missing while docking")
	amber = 0
	for raw in controls:
		if bool((raw as Dictionary).get("amber", false)):
			amber += 1
	check(amber == 1, "active docking card must show exactly one amber action")
	# Stop aborts cleanly and leaves both craft intact.
	map._activate("dock_stop")
	check(not bool(map.docking_session_for_test().get("ok", true)) and bool(map.docking_session_for_test().get("craft_intact", false)), "Stop must abort and keep craft intact")
	check(f.count() == 2 and not f.get_craft("c_0002").is_empty(), "Stop must not remove or damage the target")
	check(map.docking_feedback_text().contains("pilot pressed Stop"), "Stop feedback wrong: " + map.docking_feedback_text())
	# Auto Dock then docked controls: Fuel Transfer entry and manual Undock.
	map._activate("dock_plan")
	map._activate("dock_auto")
	check(str(map.docking_session_for_test().get("mode", "")) == "auto", "Auto Dock button must start Auto mode")
	var docked: Dictionary = f.dock_to_target(f.plan_docking({"ut": 0.0}, gm.ctx), gm.ctx)
	check(bool(docked.get("ok", false)), "UI fixture dock must succeed")
	map._build_controls()
	controls = map.docking_controls_for_test()
	check(not _control(controls, "dock_fuel_entry").is_empty() and not _control(controls, "dock_undock").is_empty(), "docked card must show Fuel Transfer and Undock")
	amber = 0
	for raw in controls:
		if bool((raw as Dictionary).get("amber", false)):
			amber += 1
	check(amber == 1, "docked card must show exactly one amber action")
	map._activate("dock_fuel_entry")
	check(map.transfer_sheet_open(), "Fuel Transfer entry must open the transfer sheet")
	check(f.active_craft().get("sections", []).size() == 2, "Fuel Transfer entry must not change sections")
	map._activate("transfer_later")
	check(not map.transfer_sheet_open(), "Later must close the transfer sheet")
	map._activate("dock_undock")
	check(f.count() == 2 and not f.active_craft().is_empty() and not bool(f.active_craft().get("docked", true)), "Map Undock must split the assembly")
	check(not f.save_events.is_empty() and str(f.save_events[-1].reason) == "undocking", "Map Undock must autosave")
	map.queue_free()
	hud.queue_free()

func run() -> void:
	_test_ports_and_refusals()
	_test_planner_and_choices()
	_test_terminal_and_abort()
	_test_dock_undock_v4()
	_test_ui()
	print("ROUND26_DOCKING_CHECKS: %d checks, %d failures" % [checks, failures.size()])
	for msg in failures:
		print("FAIL: " + msg)
	quit(0 if failures.is_empty() else 1)
