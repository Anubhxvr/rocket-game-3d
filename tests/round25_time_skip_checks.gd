extends SceneTree
## Round 25 time skip checks: eligibility rules and every refusal reason, every
## auto-stop (burn known/unknown, SOI entry/exit, atmosphere interface, closest
## pass, 250 m pair, apoapsis, periapsis, window, alarm, rule watch, end time),
## SOI crossing logging for inactive craft, all-craft Kepler accuracy against
## live physics, active-record/live-state exact sync, 250 m pair stop, final
## validation, 800-day cap, summary wording, autosave and the Map skip UI.

const Store = preload("res://scripts/craft_store.gd")
const Fleet = preload("res://scripts/craft_fleet.gd")
const Rails = preload("res://scripts/craft_rails.gd")
const TimeSkip = preload("res://scripts/time_skip.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const MapScript = preload("res://scripts/orbit_map.gd")
const PlanetCatalog = preload("res://scripts/planet_catalog.gd")
const OrbitalSessionScript = preload("res://scripts/orbital_session.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")

class FakeSession extends RefCounted:
	var time: float = 0.0
	var state: Dictionary = {}
	var el: Dictionary = {}
	var warp_multiplier: float = 1.0
	var frame: String = "earth"
	var target_id: String = ""
	var phase: String = "STABLE_ORBIT"
	var events: Array = []
	var target_altitude: float = 200000.0
	var primary: Dictionary = {"name": "Earth"}
	var node: Dictionary = {}
	var transfer: Dictionary = {}
	var mu_v: float = 398600441800000.0
	var body_r: float = 6371000.0
	func elements() -> Dictionary: return el
	func mu() -> float: return mu_v
	func body_radius() -> float: return body_r
	func altitude() -> float: return maxf(0.0, OrbitMath.radius(state) - body_r)
	func apoapsis_alt() -> float: return maxf(0.0, float(el.get("apoapsis", body_r)) - body_r)
	func periapsis_alt() -> float: return maxf(0.0, float(el.get("periapsis", body_r)) - body_r)

class FakeGM extends RefCounted:
	var fleet = null
	var session = null
	var ctx: Dictionary = {}
	func _fleet_context() -> Dictionary:
		return ctx
	func time_skip_context() -> Dictionary:
		return ctx
	func plan_time_skip(req: Dictionary) -> Dictionary:
		return fleet.plan_time_skip(req, ctx)
	func run_time_skip(req: Dictionary) -> Dictionary:
		var res: Dictionary = fleet.run_time_skip(req, ctx)
		if bool(res.get("ok", false)) and session != null:
			session.time = float(res.stop_ut)
			session.state = (res.active_state as Dictionary).duplicate(true)
			session.warp_multiplier = 1.0
		return res

class FakeHud extends Control:
	var advanced: bool = false
	func is_advanced() -> bool:
		return advanced

class FakeOS extends RefCounted:
	var state: Dictionary = {}
	var time: float = 0.0
	var warp_multiplier: float = 4.0
	var last_stop_reason: String = ""
	var frame: String = "earth"
	var target_id: String = "moon"
	var refreshed: int = 0
	func _refresh_events() -> void:
		refreshed += 1

class FakeStaging extends RefCounted:
	var orbit_session = null

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R25_SKIP_CHECK: " + msg)
	return ok

func _part(type_name: String, variant: String = "pod") -> Dictionary:
	return {"type": type_name, "variant": variant, "section": 0, "parent": -1, "pos": [0,0,0], "rot": [0,0,0,1], "palette": [], "fuel": [], "heat": 0.0}

func _circ_orbit(radius: float, phase: float = 0.0, body: String = "earth") -> Dictionary:
	var mu: float = Rails.body_mu(body)
	var v: float = sqrt(mu / radius)
	var st: Dictionary = OrbitMath.make_state(radius * cos(phase), radius * sin(phase), 0.0, -v * sin(phase), v * cos(phase), 0.0)
	return Rails.elements_from_state(st, mu).orbit

func _ellipse_orbit(a: float, e: float, nu: float, body: String = "earth", argp: float = 0.0) -> Dictionary:
	var mu: float = Rails.body_mu(body)
	var el := {"a": a, "e": e, "i": 0.0, "raan": 0.0, "argp": argp, "nu": nu}
	var st: Dictionary = OrbitMath.state_from_elements(el, mu)
	return Rails.elements_from_state(st, mu).orbit

func _add(fleet, id: String, name: String, mode: String, body: String = "earth", orbit: Dictionary = {}, epoch: float = 0.0, docked: bool = false) -> String:
	var raw := {
		"id": id, "name": name, "body": body, "mode": mode, "epoch": epoch, "orbit": orbit,
		"landed": {"lat": 0.0, "lon": 0.0, "alt": 0.0, "facing": 0.0, "sit": 1.0 if mode == "landed" else 0.0},
		"sections": [{"name": "S", "fuel_owner": true}], "parts": [_part("command", "pod")], "docked": docked,
	}
	return Store.add_craft(fleet.data, raw)

func _fixture():
	var f = Fleet.new(false)
	f.data = Store.default_data()
	var c1 := _add(f, "c_0001", "Pathfinder", "orbit", "earth", _circ_orbit(7000000.0, 0.0))
	_add(f, "c_0002", "Surveyor", "orbit", "earth", _circ_orbit(8000000.0, 1.0))
	_add(f, "c_0003", "Relay", "orbit", "earth", _circ_orbit(9000000.0, 2.0))
	_add(f, "c_0004", "Base Camp", "landed")
	f.data["active"] = c1
	f.data["target"] = Store.default_target()
	return f

func _req(target: String, ut: float = 0.0, days: float = 1.0) -> Dictionary:
	return {"target": target, "ut": ut, "days": days}

func _expect_refusal(f, req: Dictionary, ctx: Dictionary, expected: String, label: String) -> void:
	var r: Dictionary = TimeSkip.plan(f, req, ctx)
	check(not bool(r.get("ok", true)), label + ": must refuse")
	check(str(r.get("reason", "")) == expected, label + ": reason wrong: " + str(r.get("reason", "")))
	var before: float = float(f.data.get("ut", 0.0))
	var x: Dictionary = f.run_time_skip(req, ctx)
	check(not bool(x.get("ok", true)) and is_equal_approx(float(f.data.get("ut", 0.0)), before), label + ": refusal must not change fleet")

func _state_err(a: Dictionary, b: Dictionary) -> Array:
	var dx := float(a.x) - float(b.x)
	var dy := float(a.y) - float(b.y)
	var dz := float(a.z) - float(b.z)
	var dvx := float(a.vx) - float(b.vx)
	var dvy := float(a.vy) - float(b.vy)
	var dvz := float(a.vz) - float(b.vz)
	return [sqrt(dx * dx + dy * dy + dz * dz), sqrt(dvx * dvx + dvy * dvy + dvz * dvz)]

func run() -> void:
	Store.delete_all()
	await _test_rules_and_refusals()
	await _test_jump_accuracy_summary_autosave()
	await _test_auto_stops()
	await _test_soi()
	await _test_atmosphere_and_validation()
	await _test_pair_and_closest_pass()
	await _test_cap_and_window()
	await _test_ui()
	Store.delete_all()
	print("ROUND25_TIME_SKIP_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks, str(failures)])
	quit(0 if failures.is_empty() else 1)

# ------------------------------------------------------------ rules/refusals

func _test_rules_and_refusals() -> void:
	var f = _fixture()
	var req := _req("custom", 0.0, 1.0)
	# Rule 2: engines, RCS, autopilot burn.
	_expect_refusal(f, req, {"throttle": 0.4}, "Can't skip while engines are on.", "engines on")
	_expect_refusal(f, req, {"engines_on": true}, "Can't skip while engines are on.", "engines flag")
	_expect_refusal(f, req, {"rcs": true}, "Can't skip while RCS thrusters are firing.", "rcs")
	_expect_refusal(f, req, {"autopilot_burn": true}, "Can't skip during an autopilot burn.", "autopilot burn")
	# Rule 4: phases.
	for pair in [["launch", "Can't skip during launch."], ["separation", "Can't skip during separation."], ["touchdown", "Can't skip during touchdown."], ["reentry", "Can't skip during reentry."], ["crash_recovery", "Can't skip during crash recovery."]]:
		_expect_refusal(f, req, {str(pair[0]): true}, str(pair[1]), "phase " + str(pair[0]))
	# Rule 3: docking, undocking, fuel transfer flags.
	for pair in [["docking", "Can't skip during docking."], ["undocking", "Can't skip during undocking."], ["transfer", "Can't skip during fuel transfer."], ["fuel_transfer", "Can't skip during fuel transfer."]]:
		_expect_refusal(f, req, {str(pair[0]): true}, str(pair[1]), "op " + str(pair[0]))
	# Rule 1: atmosphere and safe height.
	_expect_refusal(f, req, {"in_atmosphere": true}, "Can't skip: Pathfinder is in the atmosphere.", "active in atmosphere")
	var f_low = _fixture()
	f_low.get_craft("c_0002")["orbit"] = _circ_orbit(6420000.0, 1.0)
	_expect_refusal(f_low, req, {}, "Can't skip: Surveyor is below the safe height.", "below safe height")
	# Rule 1: descending (natural radial fall on an elliptical orbit).
	var f_desc = _fixture()
	f_desc.get_craft("c_0001")["orbit"] = _ellipse_orbit(8000000.0, 0.08, 3.6)
	_expect_refusal(f_desc, req, {}, "Can't skip: Pathfinder is falling.", "descending orbit")
	_expect_refusal(f, req, {"craft": {"c_0002": {"descending": true}}}, "Can't skip: Surveyor is falling.", "descending flag")
	# Landed rules: moving, not at rest, touching down are refused; at rest is allowed.
	_expect_refusal(f, req, {"craft": {"c_0004": {"speed": 0.5}}}, "Can't skip: Base Camp is moving on the ground.", "landed moving")
	_expect_refusal(f, req, {"craft": {"c_0004": {"ground_moving": true}}}, "Can't skip: Base Camp is moving on the ground.", "ground moving")
	_expect_refusal(f, req, {"craft": {"c_0004": {"rest_time_s": 0.5}}}, "Can't skip: Base Camp is not at rest yet.", "landed not at rest")
	_expect_refusal(f, req, {"craft": {"c_0004": {"contact_transition": true}}}, "Can't skip while Base Camp is still touching down.", "landed touchdown contact")
	# Rule 3: current undocked pair under 250 m.
	var f_pair = _fixture()
	_add(f_pair, "c_0005", "Twin", "orbit", "earth", _circ_orbit(7000000.0, 0.0))
	_expect_refusal(f_pair, req, {}, "Can't skip: Pathfinder and Twin are within 250 m.", "pair within 250 m")
	# A docked pair is exempt from the pair range rule.
	var f_dock = _fixture()
	_add(f_dock, "c_0005", "Twin", "orbit", "earth", _circ_orbit(7000000.0, 0.0), 0.0, true)
	f_dock.get_craft("c_0001")["docked"] = true
	var rd: Dictionary = TimeSkip.plan(f_dock, {"target": "custom", "ut": 0.0, "days": 0.0}, {})
	check(not bool(rd.ok) and str(rd.reason) == "Choose a time in the future.", "docked pair must pass the pair range rule")
	# Target refusals.
	_expect_refusal(f, _req("custom", 0.0, 0.0), {}, "Choose a time in the future.", "zero days")
	_expect_refusal(f, _req("custom", 0.0, -3.0), {}, "Choose a time in the future.", "negative days")
	_expect_refusal(f, _req("custom", 0.0, 800.01), {}, "Can't skip more than 800 days.", "over 800 days")
	_expect_refusal(f, _req("maneuver", 0.0, 1.0), {}, "No maneuver is planned.", "no maneuver")
	_expect_refusal(f, _req("closest_pass", 0.0, 1.0), {}, "Pick a target craft first.", "no closest pass target")
	_expect_refusal(f, _req("alarm", 0.0, 1.0), {"alarm_ut": 0.0}, "Choose an alarm time in the future.", "alarm in past")
	_expect_refusal(f, {"target": "maneuver", "ut": 100.0, "maneuver": {"active": true, "node_time": 103.0, "burn_time_s": 0.0}}, {}, "The planned burn starts too soon to skip.", "burn starts too soon")
	# Landed craft at rest is allowed (rule 1).
	var f_landed = Fleet.new(false)
	f_landed.data = Store.default_data()
	var lid := _add(f_landed, "c_0001", "Base Camp", "landed")
	f_landed.data["active"] = lid
	var rl: Dictionary = TimeSkip.plan(f_landed, _req("custom", 0.0, 1.0), {})
	check(bool(rl.get("ok", false)), "landed craft at rest must allow a skip: " + str(rl.get("reason", "")))
	check(str(rl.get("summary", "")) == "1 day passed. No craft in orbit.", "landed-only summary wrong: " + str(rl.get("summary", "")))
	# Rule watch hook: any rule becoming false at a known time stops there.
	var f_rule = _fixture()
	var rr: Dictionary = TimeSkip.plan(f_rule, _req("custom", 0.0, 1.0), {"rule_fails_at": 500.0, "rule_fails_reason": "Autopilot burn started."})
	check(bool(rr.get("ok", false)) and str(rr.get("stop_kind", "")) == "rule", "rule watch stop did not fire")
	check(is_equal_approx(float(rr.get("stop_ut", 0.0)), 500.0) and str(rr.get("stop_reason", "")) == "Autopilot burn started.", "rule watch stop time/reason wrong")
	check(bool(rr.get("stopped_early", false)) and str(rr.get("stop_message", "")) == "Stopped early: Autopilot burn started.", "rule watch plain wording wrong")

# ------------------------------------------------ jump accuracy + save + sync

func _test_jump_accuracy_summary_autosave() -> void:
	var f = _fixture()
	var ut := 100.0
	f.data["ut"] = ut
	var req := _req("custom", ut, 2.0)
	var before: Dictionary = {}
	for c in f.craft_list():
		if str((c as Dictionary).mode) == "orbit":
			before[str((c as Dictionary).id)] = Rails.state_for_craft(c as Dictionary, ut)
	var plan: Dictionary = TimeSkip.plan(f, req, {})
	check(bool(plan.get("ok", false)), "custom 2-day skip must be allowed: " + str(plan.get("reason", "")))
	check(str(plan.get("stop_kind", "")) == "end" and not bool(plan.get("stopped_early", true)), "plain 2-day skip must end at the chosen time")
	check(is_equal_approx(float(plan.get("duration_s", 0.0)), 172800.0), "2-day duration wrong")
	check(str(plan.get("summary", "")) == "2 days passed. 3 craft in orbit.", "2-day summary wrong: " + str(plan.get("summary", "")))
	check(is_equal_approx(float(plan.get("stop_ut", 0.0)), ut + 172800.0), "stop time wrong")
	# All-craft Kepler jump accuracy against live OrbitMath propagation.
	var mu: float = Rails.body_mu("earth")
	for raw in (plan.get("craft", []) as Array):
		var e: Dictionary = raw
		if str(e.mode) != "orbit":
			check(not bool(e.changed), "landed craft must not change")
			continue
		var cid := str(e.id)
		var live: Dictionary = OrbitMath.propagate(before[cid], mu, 172800.0)
		var errs: Array = _state_err(e.state_after, live)
		check(float(errs[0]) < 0.01, "%s jump position error vs live Kepler: %.6f m" % [cid, float(errs[0])])
		check(float(errs[1]) < 1e-5, "%s jump velocity error vs live Kepler: %.9f m/s" % [cid, float(errs[1])])
	# Active live-flight rebuild from the exact same analytic result.
	var active_entry: Dictionary = plan.get("active", {})
	check(not active_entry.is_empty() and str(active_entry.id) == "c_0001", "active entry missing from plan")
	var gm = load("res://scripts/game_manager.gd").new()
	var staging = StagingManagerScript.new()
	var fos = OrbitalSessionScript.new("earth", "moon")
	staging.orbit_session = fos
	gm.staging_manager = staging
	fos.state = before["c_0001"].duplicate(true)
	fos.time = ut
	fos.warp_multiplier = 4.0
	gm._apply_time_skip_to_flight(plan)
	var live_err: Array = _state_err(fos.state, active_entry.state_after)
	check(float(live_err[0]) == 0.0 and float(live_err[1]) == 0.0, "live active state must be rebuilt from the exact analytic state")
	check(is_equal_approx(fos.time, float(plan.stop_ut)) and is_equal_approx(fos.warp_multiplier, 1.0), "live active time/warp not set to stop time and 1x")
	check(fos.last_stop_reason == "time_skip", "live active stop reason missing")
	check(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must resume at 1x")
	var live_orbit: Dictionary = Rails.elements_from_state(fos.state, mu).orbit
	# Apply to the fleet and confirm records, summary and autosave.
	var applied: Dictionary = f.run_time_skip(req, {})
	check(bool(applied.get("ok", false)), "fleet run_time_skip failed: " + str(applied.get("reason", "")))
	check(is_equal_approx(float(f.data.ut), float(plan.stop_ut)), "fleet ut not set to skip end")
	check(str(f.save_events[-1].reason) == "time_skip", "time skip must autosave with reason time_skip")
	check(f.last_save_reason == "time_skip", "last save reason must be time_skip")
	check(f.skip_log.is_empty(), "a plain circular jump must log no SOI crossings")
	var rec: Dictionary = f.get_craft("c_0001")
	check(str(rec.mode) == "orbit" and is_equal_approx(float(rec.epoch), float(plan.stop_ut)), "active record epoch not set to jump end")
	check(str(rec.body) == "earth" and is_equal_approx(float(rec.orbit.a), float(live_orbit.a)), "active record orbit must match live state orbit")
	check(is_equal_approx(float(rec.orbit.M0), float(live_orbit.M0)), "active record M0 must match live state")
	# Exact same analytic result stored in the record and in the live session.
	var rec_state: Dictionary = Rails.state_for_craft(rec, float(plan.stop_ut))
	var sync_err: Array = _state_err(rec_state, fos.state)
	check(float(sync_err[0]) < 0.02 and float(sync_err[1]) < 1e-5, "active record and live state drift after skip: %s" % str(sync_err))
	var landed: Dictionary = f.get_craft("c_0004")
	check(str(landed.mode) == "landed", "landed craft must stay landed after skip")
	staging.free()
	gm.free()
	# Exact requested wording helper.
	var finals: Array = [{"mode": "orbit"}, {"mode": "orbit"}, {"mode": "orbit"}, {"mode": "orbit"}, {"mode": "landed"}]
	check(TimeSkip.summary_text(38.0 * 86400.0, finals) == "38 days passed. 4 craft in orbit.", "38-day summary wording wrong: " + TimeSkip.summary_text(38.0 * 86400.0, finals))
	check(TimeSkip.human_time(12.0) == "12s" and TimeSkip.human_time(252.0) == "4m 12s" and TimeSkip.human_time(6120.0) == "1h 42m" and TimeSkip.human_time(38.0 * 86400.0) == "38 d", "human time wording wrong")

# -------------------------------------------------------------- auto-stops

func _test_auto_stops() -> void:
	# Planned burn: known burn time (node - half burn - 5 s).
	var f = _fixture()
	var r1: Dictionary = TimeSkip.plan(f, {"target": "maneuver", "ut": 0.0, "maneuver": {"active": true, "node_time": 10000.0, "burn_time_s": 200.0}}, {})
	check(bool(r1.get("ok", false)) and str(r1.get("stop_kind", "")) == "burn", "known burn stop missing: " + str(r1.get("reason", "")))
	check(is_equal_approx(float(r1.get("stop_ut", 0.0)), 9895.0), "known burn stop must be node - half burn - 5 s: " + str(r1.get("stop_ut", 0.0)))
	check(str(r1.get("stop_reason", "")) == "Planned burn starts in 5 s.", "known burn reason wrong: " + str(r1.get("stop_reason", "")))
	check(str(r1.get("stop_message", "")) == "Stopped early: Planned burn starts in 5 s.", "early stop wording wrong: " + str(r1.get("stop_message", "")))
	check(bool(r1.get("stopped_early", false)) and is_equal_approx(float(r1.get("duration_s", 0.0)), 9895.0), "burn skip must be marked early")
	# Planned burn: unknown burn time (60 s before).
	var r2: Dictionary = TimeSkip.plan(f, {"target": "maneuver", "ut": 0.0, "maneuver": {"active": true, "node_time": 10000.0}}, {})
	check(bool(r2.get("ok", false)) and str(r2.get("stop_kind", "")) == "burn", "unknown burn stop missing")
	check(is_equal_approx(float(r2.get("stop_ut", 0.0)), 9940.0) and str(r2.get("stop_reason", "")) == "Planned burn starts in 60 s.", "unknown burn stop must be 60 s before: " + str(r2.get("stop_ut", 0.0)))
	# Context maneuver is also honoured.
	var r3: Dictionary = TimeSkip.plan(f, {"target": "custom", "ut": 0.0, "days": 1.0}, {"maneuver": {"active": true, "node_time": 5000.0, "burn_time_s": 100.0}})
	check(is_equal_approx(float(r3.get("stop_ut", 0.0)), 4945.0) and str(r3.get("stop_kind", "")) == "burn", "planned burn auto-stop must apply to a custom skip")
	# Selected apoapsis and periapsis (elliptical orbit, start after perigee).
	var fa = _fixture()
	fa.get_craft("c_0001")["orbit"] = _ellipse_orbit(8000000.0, 0.08, 0.5)
	var t_apo: float = TimeSkip.next_apsis_time(fa.get_craft("c_0001"), 0.0, true)
	var t_peri: float = TimeSkip.next_apsis_time(fa.get_craft("c_0001"), 0.0, false)
	check(t_apo > 0.0 and t_peri > t_apo, "apsis times wrong")
	var ra: Dictionary = TimeSkip.plan(fa, {"target": "apoapsis", "ut": 0.0}, {})
	check(bool(ra.get("ok", false)) and str(ra.get("stop_kind", "")) == "apoapsis", "apoapsis stop missing: " + str(ra.get("reason", "")))
	check(is_equal_approx(float(ra.get("stop_ut", 0.0)), t_apo) and str(ra.get("stop_reason", "")) == "Reached apoapsis.", "apoapsis stop time/reason wrong")
	check(not bool(ra.get("stopped_early", true)), "apoapsis at the target time is not an early stop")
	var rp: Dictionary = TimeSkip.plan(fa, {"target": "periapsis", "ut": 0.0}, {})
	check(bool(rp.get("ok", false)) and str(rp.get("stop_kind", "")) == "periapsis", "periapsis stop missing: " + str(rp.get("reason", "")))
	check(is_equal_approx(float(rp.get("stop_ut", 0.0)), t_peri) and str(rp.get("stop_reason", "")) == "Reached periapsis.", "periapsis stop time/reason wrong")
	# Armed apsis stop on a custom skip.
	var rp_arm: Dictionary = TimeSkip.plan(fa, {"target": "custom", "ut": 0.0, "days": 1.0, "stops": {"apoapsis": true}}, {})
	check(str(rp_arm.get("stop_kind", "")) == "apoapsis" and bool(rp_arm.get("stopped_early", false)), "armed apoapsis stop did not fire")
	# Alarm target and armed alarm.
	var f_al = _fixture()
	var ral: Dictionary = TimeSkip.plan(f_al, {"target": "alarm", "ut": 0.0, "alarm_ut": 1234.0}, {})
	check(bool(ral.get("ok", false)) and str(ral.get("stop_kind", "")) == "alarm" and is_equal_approx(float(ral.get("stop_ut", 0.0)), 1234.0), "alarm target stop wrong")
	check(str(ral.get("stop_reason", "")) == "Alarm reached.", "alarm reason wrong")
	var ral2: Dictionary = TimeSkip.plan(f_al, {"target": "custom", "ut": 0.0, "days": 1.0, "alarm_ut": 777.0}, {})
	check(str(ral2.get("stop_kind", "")) == "alarm" and is_equal_approx(float(ral2.get("stop_ut", 0.0)), 777.0), "armed alarm stop wrong")
	# Window target (default Earth -> Mars hook) and phase tolerance.
	var fw = _fixture()
	var spec: Dictionary = TimeSkip.default_window_spec("mars")
	var wt: float = TimeSkip.window_time(spec, 0.0)
	var rw: Dictionary = TimeSkip.plan(fw, {"target": "window", "ut": 0.0, "body_id": "mars"}, {})
	check(bool(rw.get("ok", false)) and wt > 0.0, "window target must be allowed: " + str(rw.get("reason", "")))
	check(str(rw.get("stop_kind", "")) == "window" and str(rw.get("stop_reason", "")) == "Launch window reached.", "window stop kind/reason wrong: " + str(rw.get("stop_reason", "")))
	check(TimeSkip.window_error_deg(spec, float(rw.get("stop_ut", 0.0))) <= 0.5, "window must stop within 0.5 deg of phase")
	check(is_equal_approx(float(rw.get("stop_ut", 0.0)), wt), "window stop time must equal the solved window")

# ------------------------------------------------------------------ SOI

func _test_soi() -> void:
	# Active craft crossing into the Moon SOI: stop 30 s before entry.
	var f = _fixture()
	var mu: float = Rails.body_mu("earth")
	var rp := 9000000.0
	var ra_earth := 384400000.0
	var a := 0.5 * (rp + ra_earth)
	var e := (ra_earth - rp) / (ra_earth + rp)
	var period: float = OrbitMath.period_for_a(mu, a)
	# Aim apogee at where the Moon will be after half the craft period.
	var moon_p: Dictionary = PlanetCatalog.get_planet("moon")
	var n_moon := TAU / float(moon_p.get("orbit_period_s", 2359041.4566))
	var argp := n_moon * (period * 0.5) - PI
	var high_orbit := _ellipse_orbit(a, e, 0.0, "earth", argp)
	var fake_craft := {"id": "c_0001", "name": "Pathfinder", "mode": "orbit", "body": "earth", "epoch": 0.0, "orbit": high_orbit}
	var adv: Dictionary = TimeSkip.advance_craft(fake_craft, 0.0, period * 0.6)
	check(bool(adv.ok) and (adv.soi_events as Array).size() >= 1, "high ellipse must cross the Moon SOI")
	var entry: Dictionary = (adv.soi_events as Array)[0]
	check(str(entry.type) == "soi_entry" and str(entry.to_body) == "moon", "first SOI crossing must be Moon entry: " + str(entry))
	f.get_craft("c_0001")["orbit"] = high_orbit
	var horizon := float(entry.time) + 600.0
	var r1: Dictionary = TimeSkip.plan(f, {"target": "custom", "ut": 0.0, "days": horizon / 86400.0}, {})
	check(bool(r1.get("ok", false)) and str(r1.get("stop_kind", "")) == "soi", "active SOI entry stop missing: " + str(r1.get("reason", "")))
	check(absf(float(r1.get("stop_ut", 0.0)) - (float(entry.time) - 30.0)) < 0.05, "SOI entry stop must be 30 s before: %.3f vs %.3f" % [float(r1.get("stop_ut", 0.0)), float(entry.time) - 30.0])
	check(str(r1.get("stop_reason", "")) == "Pathfinder enters the Moon's sphere of influence in 30 s.", "SOI entry reason wrong: " + str(r1.get("stop_reason", "")))
	check(bool(r1.get("stopped_early", false)), "SOI entry stop must be early")
	# Inactive craft: routine SOI crossing is processed and logged, no stop.
	var f2 = Fleet.new(false)
	f2.data = Store.default_data()
	var a1 := _add(f2, "c_0001", "Pathfinder", "orbit", "earth", _circ_orbit(7000000.0, 0.0))
	_add(f2, "c_0002", "Odyssey", "orbit", "earth", high_orbit)
	_add(f2, "c_0003", "Base Camp", "landed")
	f2.data["active"] = a1
	var r2: Dictionary = TimeSkip.plan(f2, {"target": "custom", "ut": 0.0, "days": horizon / 86400.0}, {})
	check(bool(r2.get("ok", false)), "inactive SOI crossing skip must be allowed: " + str(r2.get("reason", "")))
	check(str(r2.get("stop_kind", "")) == "end", "inactive SOI crossing must not stop the skip: " + str(r2.get("stop_kind", "")))
	var ev_count := (r2.get("soi_events", []) as Array).size()
	check(ev_count >= 1 and str((r2.soi_events[0] as Dictionary).craft_id) == "c_0002" and str((r2.soi_events[0] as Dictionary).to_body) == "moon", "inactive SOI event missing in plan")
	var o_entry: Dictionary = {}
	for raw in (r2.craft as Array):
		if str((raw as Dictionary).id) == "c_0002":
			o_entry = raw
	check(str(o_entry.body_after) == "moon" and str(o_entry.body_before) == "earth", "inactive craft must switch frame to the Moon")
	check(str((r2.active as Dictionary).body_after) == "earth", "active craft must stay in Earth frame")
	var applied: Dictionary = f2.run_time_skip({"target": "custom", "ut": 0.0, "days": horizon / 86400.0}, {})
	check(bool(applied.get("ok", false)), "inactive SOI skip apply failed")
	check(str(f2.get_craft("c_0002").body) == "moon", "inactive craft record body must become moon")
	var rec_state2: Dictionary = Rails.state_for_craft(f2.get_craft("c_0002"), float(r2.stop_ut))
	check(OrbitMath.state_finite(rec_state2) and OrbitMath.radius(rec_state2) > Rails.body_radius("moon"), "inactive craft state after SOI must be valid around moon")
	check(f2.skip_log.size() == ev_count and str((f2.skip_log[0] as Dictionary).type) == "soi_entry" and str((f2.skip_log[0] as Dictionary).craft_id) == "c_0002" and str((f2.skip_log[0] as Dictionary).to_body) == "moon", "routine SOI crossing must be logged on the fleet: " + str(f2.skip_log))
	check(str(f2.save_events[-1].reason) == "time_skip", "SOI skip must autosave")
	# Active craft leaving the Moon SOI: stop 30 s before exit.
	var mu_m: float = Rails.body_mu("moon")
	var r0 := Rails.body_radius("moon") + 100000.0
	var v0 := 2600.0
	var mst: Dictionary = OrbitMath.make_state(r0, 0.0, 0.0, 0.0, v0, 0.0)
	var morb: Dictionary = Rails.elements_from_state(mst, mu_m).orbit
	var fm = Fleet.new(false)
	fm.data = Store.default_data()
	var m1 := _add(fm, "c_0001", "Lunar Scout", "orbit", "moon", morb)
	fm.data["active"] = m1
	var advm: Dictionary = TimeSkip.advance_craft(fm.get_craft("c_0001"), 0.0, 10.0 * 86400.0)
	check(bool(advm.ok) and (advm.soi_events as Array).size() >= 1 and str((advm.soi_events[0] as Dictionary).type) == "soi_exit", "lunar escape orbit must cross out of the Moon SOI: " + str(advm.get("soi_events", [])))
	if (advm.soi_events as Array).size() >= 1:
		var ex: Dictionary = (advm.soi_events as Array)[0]
		var h2 := float(ex.time) + 500.0
		var r3: Dictionary = TimeSkip.plan(fm, {"target": "custom", "ut": 0.0, "days": h2 / 86400.0}, {})
		check(bool(r3.get("ok", false)) and str(r3.get("stop_kind", "")) == "soi", "Moon SOI exit stop missing: " + str(r3.get("reason", "")))
		check(absf(float(r3.get("stop_ut", 0.0)) - (float(ex.time) - 30.0)) < 0.05, "SOI exit stop must be 30 s before: %.3f vs %.3f" % [float(r3.get("stop_ut", 0.0)), float(ex.time) - 30.0])
		check(str(r3.get("stop_reason", "")) == "Lunar Scout leaves the Moon's sphere of influence in 30 s.", "SOI exit reason wrong: " + str(r3.get("stop_reason", "")))

# ------------------------------------------ atmosphere + final validation

func _test_atmosphere_and_validation() -> void:
	# Earth atmosphere interface: stop 30 s before radius reaches top + 10 km.
	var fa = _fixture()
	var mu: float = Rails.body_mu("earth")
	var orbit_e := _ellipse_orbit(7000000.0, 0.085, 0.5)
	fa.get_craft("c_0001")["orbit"] = orbit_e
	var st0: Dictionary = Rails.state_for_craft(fa.get_craft("c_0001"), 0.0)
	check(_radial_pos(st0) and OrbitMath.radius(st0) > Rails.body_radius("earth") + 60000.0, "atmosphere fixture must start above safe height and rising")
	var period: float = OrbitMath.period_for_a(mu, 7000000.0)
	var adv: Dictionary = TimeSkip.advance_craft(fa.get_craft("c_0001"), 0.0, period)
	check((adv.obstacles as Array).size() >= 1, "low periapsis orbit must report an interface event")
	if (adv.obstacles as Array).size() >= 1:
		var ob: Dictionary = (adv.obstacles as Array)[0]
		var horizon := float(ob.time) + 200.0
		var r: Dictionary = TimeSkip.plan(fa, {"target": "custom", "ut": 0.0, "days": horizon / 86400.0}, {})
		check(bool(r.get("ok", false)) and str(r.get("stop_kind", "")) == "atmosphere", "atmosphere stop missing: " + str(r.get("reason", "")))
		check(absf(float(r.get("stop_ut", 0.0)) - (float(ob.time) - 30.0)) < 0.05, "atmosphere stop must be 30 s before: %.3f vs %.3f" % [float(r.get("stop_ut", 0.0)), float(ob.time) - 30.0])
		check(str(r.get("stop_reason", "")) == "Pathfinder reaches the atmosphere in 30 s.", "atmosphere reason wrong: " + str(r.get("stop_reason", "")))
		check(bool(r.get("stopped_early", false)) and str(r.get("stop_message", "")).begins_with("Stopped early: "), "atmosphere stop wording wrong")
		check(float((r.active as Dictionary).state_after.x) != 0.0 or float((r.active as Dictionary).state_after.y) != 0.0, "atmosphere stop final state missing")
	# Airless body: safe height is the surface + 10 km.
	var fm = Fleet.new(false)
	fm.data = Store.default_data()
	var morbit := _ellipse_orbit(1780000.0, 0.02, 0.5, "moon")
	var m1 := _add(fm, "c_0001", "Lunar Scout", "orbit", "moon", morbit)
	fm.data["active"] = m1
	var mu_m: float = Rails.body_mu("moon")
	var per_m: float = OrbitMath.period_for_a(mu_m, 1780000.0)
	var advm: Dictionary = TimeSkip.advance_craft(fm.get_craft("c_0001"), 0.0, per_m)
	check((advm.obstacles as Array).size() >= 1, "lunar low periapsis must report safe-height event")
	if (advm.obstacles as Array).size() >= 1:
		var ob2: Dictionary = (advm.obstacles as Array)[0]
		var r2: Dictionary = TimeSkip.plan(fm, {"target": "custom", "ut": 0.0, "days": (float(ob2.time) + 100.0) / 86400.0}, {})
		check(bool(r2.get("ok", false)) and str(r2.get("stop_kind", "")) == "atmosphere", "airless safe-height stop missing: " + str(r2.get("reason", "")))
		check(str(r2.get("stop_reason", "")) == "Lunar Scout drops below the safe height in 30 s.", "airless safe-height reason wrong: " + str(r2.get("stop_reason", "")))
	# Final validation: inside a planet, non-finite and final pair under 250 m.
	var st_in: Dictionary = OrbitMath.make_state(6000000.0, 0.0, 0.0, 0.0, 100.0, 0.0)
	var v1: Dictionary = TimeSkip.validate_final(null, [{"id": "c_0001", "name": "Pathfinder", "mode": "orbit", "body": "earth", "state": st_in}], 0.0)
	check(not bool(v1.ok) and str(v1.reason) == "Can't skip: Pathfinder would end inside Earth.", "inside-planet validation reason wrong: " + str(v1.reason))
	var st_nan: Dictionary = OrbitMath.make_state(NAN, 0.0, 0.0, 0.0, 0.0, 0.0)
	var v2: Dictionary = TimeSkip.validate_final(null, [{"id": "c_0001", "name": "Pathfinder", "mode": "orbit", "body": "earth", "state": st_nan}], 0.0)
	check(not bool(v2.ok) and str(v2.reason) == "Can't skip: orbit data is not valid.", "finite validation reason wrong: " + str(v2.reason))
	var p1: Dictionary = OrbitMath.make_state(7000000.0, 0.0, 0.0, 0.0, 7500.0, 0.0)
	var p2: Dictionary = OrbitMath.make_state(7000100.0, 0.0, 0.0, 0.0, 7500.0, 0.0)
	var v3: Dictionary = TimeSkip.validate_final(null, [
		{"id": "c_0001", "name": "Pathfinder", "mode": "orbit", "body": "earth", "state": p1, "docked": false},
		{"id": "c_0002", "name": "Surveyor", "mode": "orbit", "body": "earth", "state": p2, "docked": false},
	], 0.0)
	check(not bool(v3.ok) and str(v3.reason) == "Can't skip: Pathfinder and Surveyor would end within 250 m.", "final pair validation reason wrong: " + str(v3.reason))
	var v4: Dictionary = TimeSkip.validate_final(null, [
		{"id": "c_0001", "name": "Pathfinder", "mode": "orbit", "body": "earth", "state": p1, "docked": true},
		{"id": "c_0002", "name": "Surveyor", "mode": "orbit", "body": "earth", "state": p2, "docked": true},
	], 0.0)
	check(bool(v4.ok), "docked pair must pass final range validation")

func _radial_pos(st: Dictionary) -> bool:
	var x := float(st.x); var y := float(st.y); var z := float(st.z)
	var vx := float(st.vx); var vy := float(st.vy); var vz := float(st.vz)
	return x * vx + y * vy + z * vz > 0.0

# ------------------------------------------------ pair passes + closest pass

func _pair_fixture():
	# A: prograde circular equatorial, at -Y moving +X. B: same radius and
	# period, plane turned 90 deg about X, at -Z moving +X. They meet at +X at T/4
	# (T = 5832 s) and again at -X at 3T/4. Start far apart.
	var f = Fleet.new(false)
	f.data = Store.default_data()
	var mu: float = Rails.body_mu("earth")
	var r := 7000000.0
	var v: float = sqrt(mu / r)
	var a_st: Dictionary = OrbitMath.make_state(0.0, -r, 0.0, v, 0.0, 0.0)
	var oa: Dictionary = Rails.elements_from_state(a_st, mu).orbit
	var n := v / r
	var period := TAU / n
	var b_st: Dictionary = OrbitMath.make_state(0.0, 0.0, -r, v, 0.0, 0.0)
	var ob: Dictionary = Rails.elements_from_state(b_st, mu).orbit
	var c1 := _add(f, "c_0001", "Pathfinder", "orbit", "earth", oa)
	_add(f, "c_0002", "Wingman", "orbit", "earth", ob)
	f.data["active"] = c1
	f.data["target"] = Store.default_target()
	return {"fleet": f, "pass_time": period * 0.25, "period": period}

func _test_pair_and_closest_pass() -> void:
	var pf = _pair_fixture()
	var f = pf.fleet
	var pass_time := float(pf.pass_time)
	var horizon_days := 2000.0 / 86400.0
	var r1: Dictionary = TimeSkip.plan(f, {"target": "custom", "ut": 0.0, "days": horizon_days}, {})
	check(bool(r1.get("ok", false)) and str(r1.get("stop_kind", "")) == "pair", "250 m pair stop missing: " + str(r1.get("reason", "")))
	check(absf(float(r1.get("stop_ut", 0.0)) - (pass_time - 30.0)) < 0.5, "pair stop must be 30 s before the pass: %.3f vs %.3f" % [float(r1.get("stop_ut", 0.0)), pass_time - 30.0])
	check(str(r1.get("stop_reason", "")) == "Pathfinder and Wingman pass within 250 m in 30 s.", "pair stop reason wrong: " + str(r1.get("stop_reason", "")))
	check(bool(r1.get("stopped_early", false)) and r1.stop_message == "Stopped early: Pathfinder and Wingman pass within 250 m in 30 s.", "pair early stop wording wrong")
	var applied: Dictionary = f.run_time_skip({"target": "custom", "ut": 0.0, "days": horizon_days}, {})
	check(bool(applied.get("ok", false)) and is_equal_approx(float(f.data.ut), float(r1.stop_ut)), "pair stop must apply at the 30 s lead point")
	# Selected closest pass: stop 30 s before, plain reason names the target.
	var pf2 = _pair_fixture()
	var f2 = pf2.fleet
	var per: float = pf2.period
	var wm: Dictionary = f2.get_craft("c_0002")
	var cp: Dictionary = TimeSkip.closest_pass(f2.get_craft("c_0001"), wm, 0.0, 2000.0)
	check(not cp.is_empty() and absf(float(cp.time) - float(pf2.pass_time)) < 0.5 and float(cp.distance) < 1.0, "closest_pass time/distance wrong: " + str(cp))
	f2.select_target("c_0002")
	var r2: Dictionary = TimeSkip.plan(f2, {"target": "closest_pass", "ut": 0.0}, {})
	check(bool(r2.get("ok", false)) and str(r2.get("stop_kind", "")) == "closest_pass", "closest pass stop missing: " + str(r2.get("reason", "")))
	var cp_plan: Dictionary = r2.get("pass", {}) if r2.get("pass", {}) is Dictionary else {}
	var cp_time := float(r2.get("stop_ut", 0.0)) + 30.0
	check(absf(fposmod(cp_time - pass_time, per * 0.5)) < 0.6 or absf(fposmod(cp_time - pass_time, per * 0.5) - per * 0.5) < 0.6, "closest pass time must be a node pass: " + str(cp_time))
	check(str(r2.get("stop_reason", "")) == "Closest pass to Wingman in 30 s.", "closest pass reason wrong: " + str(r2.get("stop_reason", "")))

# ---------------------------------------------------- cap + window details

func _test_cap_and_window() -> void:
	var f = _fixture()
	var r800: Dictionary = TimeSkip.plan(f, {"target": "custom", "ut": 0.0, "days": 800.0}, {})
	check(bool(r800.get("ok", false)), "800-day skip must be allowed: " + str(r800.get("reason", "")))
	check(is_equal_approx(float(r800.get("duration_s", 0.0)), 800.0 * 86400.0), "800-day duration wrong")
	check(str(r800.get("summary", "")) == "800 days passed. 3 craft in orbit.", "800-day summary wrong: " + str(r800.get("summary", "")))
	check(TimeSkip.MAX_SKIP_DAYS == 800.0 and TimeSkip.MAX_SKIP_S == 800.0 * 86400.0, "800-day cap constants wrong")
	var rbad: Dictionary = TimeSkip.plan(f, {"target": "custom", "ut": 0.0, "days": 800.0001}, {})
	check(not bool(rbad.get("ok", true)) and str(rbad.get("reason", "")) == "Can't skip more than 800 days.", "cap refusal wrong")
	var rpast: Dictionary = TimeSkip.plan(f, {"target": "custom", "ut": 100.0, "days": 1.0, "end_ut": 50.0}, {})
	check(bool(rpast.get("ok", false)), "end_ut is ignored when target is custom")
	var rpast2: Dictionary = TimeSkip.plan(f, {"target": "end_ut", "ut": 100.0, "end_ut": 50.0}, {})
	check(not bool(rpast2.get("ok", true)) and str(rpast2.get("reason", "")) == "Choose a time in the future.", "past end_ut refusal wrong")
	var rfar: Dictionary = TimeSkip.plan(f, {"target": "end_ut", "ut": 0.0, "end_ut": 800.0 * 86400.0 + 5.0}, {})
	check(not bool(rfar.get("ok", true)) and str(rfar.get("reason", "")) == "Can't skip more than 800 days.", "end_ut cap refusal wrong")
	# Window spec sanity: Earth-Mars required lead ~44 deg and synodic ~780 d.
	var spec: Dictionary = TimeSkip.default_window_spec("mars")
	var lead := rad_to_deg(TimeSkip.window_required_phase(spec))
	check(lead > 40.0 and lead < 48.0, "Earth-Mars lead angle hook wrong: %.2f deg" % lead)
	var cadence: float = 1.0 / absf(1.0 / float(spec.period2_s) - 1.0 / float(spec.period1_s))
	check(absf(cadence / 86400.0 - 779.94) < 2.0, "Earth-Mars synodic period hook wrong: %.2f d" % (cadence / 86400.0))
	check(TimeSkip.window_time(spec, 0.0) > 0.0 and TimeSkip.window_error_deg(spec, TimeSkip.window_time(spec, 0.0)) <= 0.5, "window solver must land inside 0.5 deg")

# ---------------------------------------------------------------- Map UI

func _control(controls: Array, id: String) -> Dictionary:
	for c in controls:
		if str((c as Dictionary).get("id", "")) == id:
			return c
	return {}

func _test_ui() -> void:
	var f = _fixture()
	var session := FakeSession.new()
	session.time = 0.0
	session.state = Rails.state_for_craft(f.get_craft("c_0001"), 0.0)
	session.el = Rails.elements_from_state(session.state, session.mu_v)
	var gm := FakeGM.new()
	gm.fleet = f
	gm.session = session
	gm.ctx = {}
	var hud := FakeHud.new()
	var map = MapScript.new()
	root.add_child(map)
	root.add_child(hud)
	map.setup(gm, hud)
	map.set_session(session)
	map.set_craft_fleet(f)
	map.apply_layout(Vector2(844, 390))
	map.open_map()
	# Entry in the Fleet sheet, 44 px, opening the skip picker.
	map.open_fleet_sheet()
	var fleet_controls: Array = map.fleet_sheet_controls_for_test()
	var entry := _control(fleet_controls, "fleet_skip")
	check(not entry.is_empty() and (entry.rect as Rect2).size.x >= 44.0 and (entry.rect as Rect2).size.y >= 44.0, "Time Skip entry missing or under 44 px")
	map._activate("fleet_skip")
	check(map.skip_sheet_open() and not map.fleet_sheet_open(), "Time Skip entry must open the skip picker and close Fleet")
	# Layouts: all target, day and action controls >= 44 px, inside sheet, no overlap.
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		map.apply_layout(sz)
		map.open_skip_sheet()
		var sr: Rect2 = map.skip_sheet_rect_for_test()
		check(sr.position.x >= 0.0 and sr.position.y >= 0.0 and sr.end.x <= sz.x and sr.end.y <= sz.y, "skip sheet outside %s: %s" % [str(sz), str(sr)])
		var sc: Array = map.skip_controls_for_test()
		for need in ["skip_close", "skip_target_window", "skip_target_maneuver", "skip_target_apoapsis", "skip_target_closest_pass", "skip_target_periapsis", "skip_target_custom", "skip_days_m10", "skip_days_m1", "skip_days_p1", "skip_days_p10", "skip_cancel", "skip_go"]:
			var cc := _control(sc, need)
			var cr: Rect2 = cc.get("rect", Rect2())
			check(not cc.is_empty() and cr.size.x >= 44.0 and cr.size.y >= 44.0, "skip control %s missing or under 44 px at %s" % [need, str(sz)])
			check(cr.position.x >= sr.position.x and cr.position.y >= sr.position.y and cr.end.x <= sr.end.x and cr.end.y <= sr.end.y, "skip control %s outside sheet at %s" % [need, str(sz)])
		for i in sc.size():
			for j in range(i + 1, sc.size()):
				if ((sc[i] as Dictionary).rect as Rect2).intersects((sc[j] as Dictionary).rect as Rect2):
					check(false, "skip controls overlap at %s: %s / %s" % [str(sz), str((sc[i] as Dictionary).get("id", "")), str((sc[j] as Dictionary).get("id", ""))])
	map.apply_layout(Vector2(844, 390))
	map.open_skip_sheet()
	# Simple vs Advanced labels (plain words by default, exact terms only in Advanced).
	check(str(map._skip_target_labels()[2]) == "High point" and str(map._skip_target_labels()[4]) == "Low point", "Simple skip target labels must use plain words")
	hud.advanced = true
	check(str(map._skip_target_labels()[2]) == "Apoapsis" and str(map._skip_target_labels()[4]) == "Periapsis", "Advanced skip target labels must use exact terms")
	hud.advanced = false
	# Custom days stepper and preview (human form, cap at 800 days).
	map._activate("skip_target_custom")
	map.skip_set_days_for_test(38.0)
	var pv: Dictionary = map.skip_plan_preview_for_test()
	check(bool(pv.get("ok", false)) and is_equal_approx(float(pv.get("duration_s", 0.0)), 38.0 * 86400.0), "38-day custom preview wrong: " + str(pv.get("reason", "")))
	check(TimeSkip.human_time(38.0 * 86400.0) == "38 d", "human time for skip display wrong")
	map._activate("skip_days_p10")
	check(is_equal_approx(float(map._skip_days), 48.0), "+10 days stepper wrong: " + str(map._skip_days))
	map._activate("skip_days_m10")
	map._activate("skip_days_m10")
	map._activate("skip_days_m10")
	map._activate("skip_days_m10")
	check(is_equal_approx(float(map._skip_days), 8.0), "-10 days stepper clamp wrong: " + str(map._skip_days))
	# Target picker hooks: window, closest pass (with target), maneuver, apsides.
	map._activate("skip_target_window")
	pv = map.skip_plan_preview_for_test()
	check(bool(pv.get("ok", false)) and str(pv.get("stop_kind", "")) == "window", "Window target preview wrong: " + str(pv.get("reason", "")))
	map._activate("skip_target_maneuver")
	pv = map.skip_plan_preview_for_test()
	check(not bool(pv.get("ok", true)) and str(pv.get("reason", "")) == "No maneuver is planned.", "Maneuver target refusal preview wrong: " + str(pv.get("reason", "")))
	map._activate("skip_target_closest_pass")
	pv = map.skip_plan_preview_for_test()
	check(not bool(pv.get("ok", true)) and str(pv.get("reason", "")) == "Pick a target craft first.", "Closest pass refusal preview wrong: " + str(pv.get("reason", "")))
	map._activate("skip_target_apoapsis")
	pv = map.skip_plan_preview_for_test()
	check(bool(pv.get("ok", false)) and str(pv.get("stop_kind", "")) == "apoapsis", "Apoapsis target preview wrong: " + str(pv.get("reason", "")))
	map._activate("skip_target_periapsis")
	pv = map.skip_plan_preview_for_test()
	check(bool(pv.get("ok", false)) and str(pv.get("stop_kind", "")) == "periapsis", "Periapsis target preview wrong: " + str(pv.get("reason", "")))
	# Refusal in the picker: engines on -> plain words, no jump, fleet unchanged.
	gm.ctx = {"throttle": 0.5}
	map._activate("skip_target_custom")
	map.skip_set_days_for_test(38.0)
	pv = map.skip_plan_preview_for_test()
	check(not bool(pv.get("ok", true)) and str(pv.get("reason", "")) == "Can't skip while engines are on.", "picker engines refusal wrong: " + str(pv.get("reason", "")))
	map._activate("skip_go")
	check(map.skip_sheet_open() and map.skip_feedback() == "Can't skip while engines are on.", "Skip button must show refusal and stay open: " + map.skip_feedback())
	check(map.skip_summary_for_test() == "" and is_equal_approx(float(f.data.ut), 0.0), "refused skip must not jump or show summary")
	# Allowed 38-day jump: sheet closes, summary shows, autosave, live session synced.
	gm.ctx = {}
	map.skip_set_days_for_test(38.0)
	map._activate("skip_go")
	check(not map.skip_sheet_open(), "successful skip must close the picker")
	check(map.skip_summary_for_test() == "38 days passed. 3 craft in orbit.", "skip summary wording wrong: " + map.skip_summary_for_test())
	check(map.skip_summary_detail_for_test() == "", "plain jump must not show an early-stop detail: " + map.skip_summary_detail_for_test())
	check(is_equal_approx(float(f.data.ut), 38.0 * 86400.0), "skip did not move fleet time")
	check(str(f.save_events[-1].reason) == "time_skip", "UI skip must autosave")
	check(is_equal_approx(session.time, 38.0 * 86400.0) and is_equal_approx(session.warp_multiplier, 1.0), "UI skip must rebuild live session time at 1x")
	check(not (f.active_craft().orbit as Dictionary).is_empty(), "active orbit record missing after UI skip")
	# Summary clears on the next tap.
	map._tap_plot(Vector2(plot_center_x(map), 200.0))
	check(map.skip_summary_for_test() == "" and map.skip_summary_detail_for_test() == "", "skip summary must clear on the next tap")
	# Early stop in the picker: show which stop fired in plain words.
	var ut2 := float(f.data.ut)
	gm.ctx = {"maneuver": {"active": true, "node_time": ut2 + 1000.0, "burn_time_s": 200.0}}
	map.open_skip_sheet()
	map._activate("skip_target_maneuver")
	pv = map.skip_plan_preview_for_test()
	check(bool(pv.get("ok", false)) and bool(pv.get("stopped_early", false)) and str(pv.get("stop_reason", "")) == "Planned burn starts in 5 s.", "early stop preview wrong: " + str(pv))
	map._activate("skip_go")
	check(not map.skip_sheet_open(), "early stop skip must close the picker")
	check(map.skip_summary_for_test() == "14m 55s passed. 3 craft in orbit.", "early stop summary wrong: " + map.skip_summary_for_test())
	check(map.skip_summary_detail_for_test() == "Stopped early: Planned burn starts in 5 s.", "early stop banner must name the stop: " + map.skip_summary_detail_for_test())
	check(is_equal_approx(float(f.data.ut), ut2 + 895.0), "early stop skip time wrong")
	map._tap_plot(Vector2(plot_center_x(map), 200.0))
	check(map.skip_summary_for_test() == "" and map.skip_summary_detail_for_test() == "", "early stop summary must clear on the next tap")
	map.queue_free()
	hud.queue_free()

func plot_center_x(map) -> float:
	return map.plot_rect.position.x + map.plot_rect.size.x * 0.5
