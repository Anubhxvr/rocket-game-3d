extends SceneTree
## Round 5 orbital math checks: reference numbers, state<->elements, Kepler
## propagation, conservation, circular/equatorial edge cases and SOI patching.

const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const MU_EARTH := 3.980484e14
const R_EARTH := 6371000.0
const MU_MOON := 4.890065e12
const R_MOON := 1737400.0

var failures: Array[String] = []
var passed := 0
var report: Array = []

func check(ok: bool, name: String, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failures.append(name + (": " + detail if detail != "" else ""))
		print("FAIL ", name, " ", detail)

func near(actual: float, expected: float, tol: float, name: String) -> void:
	check(absf(actual - expected) <= tol, name, "got %.9f expected %.9f tol %.9f" % [actual, expected, tol])

func _initialize() -> void:
	call_deferred("run")

static func _circular_state(altitude_m: float, mu: float, radius: float) -> Dictionary:
	var r := radius + altitude_m
	return OrbitMathScript.make_state(r, 0.0, 0.0, 0.0, sqrt(mu / r), 0.0)

func run() -> void:
	# --- Reference circular speeds and periods ---
	var r100 := R_EARTH + 100000.0
	var r200 := R_EARTH + 200000.0
	var v100 := OrbitMathScript.circular_speed(MU_EARTH, r100)
	var v200 := OrbitMathScript.circular_speed(MU_EARTH, r200)
	var p100 := OrbitMathScript.period_for_a(MU_EARTH, r100)
	var p200 := OrbitMathScript.period_for_a(MU_EARTH, r200)
	near(v100, 7843.0, 0.5, "100 km circular speed 7843.0 m/s")
	near(p100, 5184.0, 1.0, "100 km period 5184.0 s")
	near(v200, 7783.1, 0.5, "200 km circular speed 7783.1 m/s")
	near(p200, 5304.7, 1.0, "200 km period 5304.7 s")
	near(OrbitMathScript.escape_speed(MU_EARTH, r100), 11091.7, 0.6, "escape 100 km 11091.7 m/s")
	report.append({"name": "ref_100km", "v": v100, "period": p100})
	report.append({"name": "ref_200km", "v": v200, "period": p200})
	report.append({"name": "ref_escape_100km", "v": OrbitMathScript.escape_speed(MU_EARTH, r100)})

	# --- Hohmann 100 -> 200 km ---
	var h := OrbitMathScript.hohmann(MU_EARTH, r100, r200)
	near(float(h.dv_total), 59.9, 0.35, "Hohmann 100->200 total dv 59.9 m/s")
	near(float(h.dv1), 29.9, 0.3, "Hohmann dv1 ~29.9 m/s")
	near(float(h.dv2), 29.9, 0.3, "Hohmann dv2 ~29.9 m/s")
	near(float(h.transfer_time), 2622.1, 1.5, "Hohmann transfer time 2622.1 s")
	check(absf(float(h.dv_total) - (float(h.dv1) + float(h.dv2))) < 1e-9, "Hohmann dv_total sum")
	report.append({"name": "hohmann_100_200", "dv1": h.dv1, "dv2": h.dv2, "transfer_time": h.transfer_time, "phase_deg": h.phase_angle_deg})
	# Phase angle: target ahead by required phase; wait window stays within 10 periods.
	var wait := OrbitMathScript.next_window(0.0, float(h.phase_angle_rad), p200)
	check(wait > 0.0 and wait <= 10.0 * p200, "Hohmann next window within 10 periods", str(wait))
	check(OrbitMathScript.next_window(0.0, float(h.phase_angle_rad), p200, 0.01) < 0.0 or wait <= 0.01 * p200, "Hohmann window limit returns -1 when unreachable")

	# --- Deorbit 100 -> 25 km ---
	var d := OrbitMathScript.deorbit_dv(MU_EARTH, r100, R_EARTH + 25000.0)
	near(d, 22.9, 0.2, "deorbit 100->25 km 22.9 m/s retrograde")
	report.append({"name": "deorbit_100_25", "dv": d})

	# --- SOI radius (Moon around Earth) ---
	var soi := OrbitMathScript.soi_radius(MU_MOON, MU_EARTH, 384400000.0)
	near(soi / 1.0e6, 66.1, 0.6, "Moon SOI ~66.1 Mm")
	report.append({"name": "moon_soi_m", "value": soi})

	# --- State <-> elements round trip (inclined eccentric) ---
	var el_in := {"a": 9000000.0, "e": 0.12, "i": deg_to_rad(28.5), "raan": deg_to_rad(53.0), "argp": deg_to_rad(71.0), "nu": deg_to_rad(140.0)}
	var st := OrbitMathScript.state_from_elements(el_in, MU_EARTH)
	var el := OrbitMathScript.elements_from_state(st, MU_EARTH)
	check(bool(el.valid), "elements valid")
	near(float(el.a) / 9000000.0, 1.0, 1e-9, "a round trip relative 1e-9")
	near(float(el.e), 0.12, 1e-9, "e round trip")
	near(float(el.i), float(el_in.i), 1e-9, "i round trip")
	near(rad_to_deg(float(el.raan)), 53.0, 1e-6, "raan round trip")
	near(rad_to_deg(float(el.argp)), 71.0, 1e-6, "argp round trip")
	near(rad_to_deg(float(el.nu)), 140.0, 1e-6, "nu round trip")
	var st2 := OrbitMathScript.state_from_elements(el, MU_EARTH)
	check(OrbitMathScript.radius(st) > 0.0 and OrbitMathScript.specific_energy(st, MU_EARTH) < 0.0, "bound orbit energy negative")
	var pos_err := Vector3(float(st.x) - float(st2.x), float(st.y) - float(st2.y), float(st.z) - float(st2.z)).length()
	check(pos_err <= 1e-6 * 9000000.0, "state round trip <= 1e-6 relative", str(pos_err))

	# --- Circular equatorial and circular inclined safe (no NaN) ---
	var cst := _circular_state(100000.0, MU_EARTH, R_EARTH)
	var cel := OrbitMathScript.elements_from_state(cst, MU_EARTH)
	check(bool(cel.valid) and bool(cel.circular) and bool(cel.equatorial), "circular equatorial flags")
	near(float(cel.a), r100, 1e-3, "circular a")
	near(float(cel.e), 0.0, 1e-12, "circular e ~ 0")
	var cst2 := OrbitMathScript.state_from_elements(cel, MU_EARTH)
	near(OrbitMathScript.radius(cst2), r100, 1e-3, "circular state rebuild radius")
	check(OrbitMathScript.state_finite(cst2), "circular rebuild finite")
	check(OrbitMathScript.state_finite(OrbitMathScript.propagate(cst, MU_EARTH, 1234.5)), "circular propagate finite")
	var inc_in := {"a": r100, "e": 0.0, "i": deg_to_rad(51.6), "raan": deg_to_rad(20.0), "argp": 0.0, "nu": deg_to_rad(35.0), "p": r100}
	var ist := OrbitMathScript.state_from_elements(inc_in, MU_EARTH)
	var iel := OrbitMathScript.elements_from_state(ist, MU_EARTH)
	check(bool(iel.valid) and not bool(iel.hyperbolic), "inclined circular valid")
	near(rad_to_deg(float(iel.i)), 51.6, 1e-6, "inclined circular i preserved")
	near(float(iel.a) / r100, 1.0, 1e-9, "inclined circular a preserved")
	var ist2 := OrbitMathScript.state_from_elements(iel, MU_EARTH)
	var ierr := Vector3(float(ist.x) - float(ist2.x), float(ist.y) - float(ist2.y), float(ist.z) - float(ist2.z)).length()
	check(ierr <= 1e-3, "inclined circular state round trip", str(ierr))

	# --- Kepler propagation: 10 orbits returns to start within 1 m ---
	var e0 := OrbitMathScript.specific_energy(st, MU_EARTH)
	var h0 := OrbitMathScript.angular_momentum(st)
	for orbits in [1.0, 10.0]:
		var st_back := OrbitMathScript.propagate(st, MU_EARTH, float(orbits) * float(el.period))
		var err := Vector3(float(st.x) - float(st_back.x), float(st.y) - float(st_back.y), float(st.z) - float(st_back.z)).length()
		check(err <= 1.0, "Kepler %d orbit return <= 1 m" % int(orbits), "%.6f m" % err)
		var e1 := OrbitMathScript.specific_energy(st_back, MU_EARTH)
		var h1 := OrbitMathScript.angular_momentum(st_back)
		check(absf(e1 - e0) / maxf(absf(e0), 1e-9) <= 1e-9, "energy conserved %d orbits" % int(orbits), str(absf(e1 - e0) / maxf(absf(e0), 1e-9)))
		var dh := Vector3(h1[0] - h0[0], h1[1] - h0[1], h1[2] - h0[2]).length() / Vector3(h0[0], h0[1], h0[2]).length()
		check(dh <= 1e-9, "angular momentum conserved %d orbits" % int(orbits), str(dh))
	# Mid-orbit propagation returns to the conic: radius matches elements formula.
	var st_mid := OrbitMathScript.propagate(st, MU_EARTH, 0.37 * float(el.period))
	var el_mid := OrbitMathScript.elements_from_state(st_mid, MU_EARTH)
	near(float(el_mid.a) / float(el.a), 1.0, 1e-9, "a constant during propagation")
	near(float(el_mid.e), float(el.e), 1e-9, "e constant during propagation")

	# --- Hyperbolic escape ---
	var esc := OrbitMathScript.make_state(r100, 0.0, 0.0, 0.0, 11500.0, 0.0)
	var esc_el := OrbitMathScript.elements_from_state(esc, MU_EARTH)
	check(bool(esc_el.valid) and bool(esc_el.hyperbolic), "hyperbolic escape detected")
	check(float(esc_el.e) > 1.0, "hyperbolic e > 1", str(esc_el.e))
	var esc_later := OrbitMathScript.propagate(esc, MU_EARTH, 3600.0)
	check(OrbitMathScript.radius(esc_later) > r100, "hyperbolic moves outward")
	check(OrbitMathScript.state_finite(esc_later), "hyperbolic propagate finite")
	var esc_back := OrbitMathScript.propagate(esc_later, MU_EARTH, -3600.0)
	var esc_err := Vector3(float(esc.x) - float(esc_back.x), float(esc.y) - float(esc_back.y), float(esc.z) - float(esc_back.z)).length()
	check(esc_err <= 1.0, "hyperbolic propagate back <= 1 m", str(esc_err))

	# --- Apsis / event prediction ---
	var ell_state := OrbitMathScript.state_from_elements({"a": 10000000.0, "e": 0.2, "i": 0.0, "raan": 0.0, "argp": 0.0, "nu": deg_to_rad(30.0)}, MU_EARTH)
	var ell_period := OrbitMathScript.period_for_a(MU_EARTH, 10000000.0)
	var evs := OrbitMathScript.predict_events(ell_state, MU_EARTH, R_EARTH, 50000.0, ell_period * 1.1)
	var t_apo := -1.0
	var t_peri := -1.0
	for ev in evs:
		if str(ev.type) == "apoapsis": t_apo = float(ev.time)
		if str(ev.type) == "periapsis": t_peri = float(ev.time)
	check(t_apo > 0.0, "apoapsis event predicted")
	check(t_peri > 0.0, "periapsis event predicted")
	if t_apo > 0.0:
		near(OrbitMathScript.radius_at(ell_state, MU_EARTH, t_apo), 12000000.0, 1.0, "apoapsis radius 12,000 km")
	# Entry/impact prediction for a low perigee orbit.
	var low := OrbitMathScript.state_from_elements({"a": r100, "e": 0.03, "i": 0.0, "raan": 0.0, "argp": 0.0, "nu": 0.0}, MU_EARTH)
	var low_evs := OrbitMathScript.predict_events(low, MU_EARTH, R_EARTH, 50000.0, 20000.0)
	var t_atm := OrbitMathScript.first_event_time(low_evs, ["atmosphere_entry"])
	var t_imp := OrbitMathScript.first_event_time(low_evs, ["impact"])
	check(t_atm > 0.0, "atmosphere entry predicted")
	check(t_imp > t_atm and t_atm > 0.0, "impact predicted after entry")
	if t_atm > 0.0:
		near(OrbitMathScript.radius_at(low, MU_EARTH, t_atm), R_EARTH + 50000.0, 1.0, "entry radius = R + 50 km")

	# --- Synthetic SOI patched-conic test ---
	# Small fast synthetic system: primary mu=1e12, radius=1e6, child orbit radius 20e6
	# (period ~ 2*pi*sqrt(20e6^3/1e12) = 562,000 s), child mu=1e9, so SOI ~ 20e6*(1e-3)^0.4
	# ~ 1.26e6 m. A vessel on an ellipse from the primary loops into the SOI.
	var syn_mu_p := 1.0e12
	var syn_r_p := 1.0e6
	var syn_mu_t := 2.0e10
	var syn_r_orbit := 20.0e6
	var syn_period := 2.0 * PI * sqrt(syn_r_orbit * syn_r_orbit * syn_r_orbit / (syn_mu_p + syn_mu_t))
	var syn_soi := OrbitMathScript.soi_radius(syn_mu_t, syn_mu_p, syn_r_orbit)
	check(syn_soi > 100000.0 and syn_soi < syn_r_orbit, "synthetic SOI radius sane", str(syn_soi))
	var primary := {"name": "SynPrimary", "mu": syn_mu_p, "radius": syn_r_p, "atmosphere_top": 0.0}
	var target := {"name": "SynMoon", "mu": syn_mu_t, "radius": 200000.0, "atmosphere_top": 0.0, "orbit_radius_m": syn_r_orbit, "orbit_period_s": syn_period, "soi_radius": syn_soi}
	# Vessel at r=8e6 aimed to reach apogee at child orbit radius just as the child
	# body passes that point (Hohmann-like rendezvous).
	var syn_r1 := 8.0e6
	var syn_a := 0.5 * (syn_r1 + syn_r_orbit)
	var syn_v := sqrt(syn_mu_p * (2.0 / syn_r1 - 1.0 / syn_a))
	var syn_t_apo := PI * sqrt(syn_a * syn_a * syn_a / syn_mu_p)
	var body_at_apo := OrbitMathScript.circular_body_state(syn_mu_p, syn_r_orbit, syn_period, syn_t_apo)
	var apo_ang := atan2(float(body_at_apo.y), float(body_at_apo.x))
	var start_ang := apo_ang - PI
	var syn_state := OrbitMathScript.make_state(syn_r1 * cos(start_ang), syn_r1 * sin(start_ang), 0.0, -syn_v * sin(start_ang), syn_v * cos(start_ang), 0.0)
	var trace := OrbitMathScript.patched_conic_trace(syn_state, primary, target, syn_period * 0.45, 3)
	var entry := -1.0
	for ev in trace.events:
		if str(ev.type) == "soi_entry": entry = float(ev.time)
	check(entry > 0.0, "synthetic patched conic finds SOI entry", str(trace.events))
	if entry > 0.0:
		# Continuity: primary-frame state at entry equals target-frame state + body velocity.
		var st_primary_at := OrbitMathScript.propagate(syn_state, syn_mu_p, entry)
		var ev0: Dictionary = {}
		for ev in trace.events:
			if str(ev.type) == "soi_entry":
				ev0 = ev
				break
		var body_at := OrbitMathScript.circular_body_state(syn_mu_p, syn_r_orbit, syn_period, entry)
		var rel: Dictionary = ev0.state
		var rec := OrbitMathScript.make_state(float(rel.x) + float(body_at.x), float(rel.y) + float(body_at.y), float(rel.z) + float(body_at.z), float(rel.vx) + float(body_at.vx), float(rel.vy) + float(body_at.vy), float(rel.vz) + float(body_at.vz))
		var pos_diff := Vector3(float(st_primary_at.x) - float(rec.x), float(st_primary_at.y) - float(rec.y), float(st_primary_at.z) - float(rec.z)).length()
		var vel_diff := Vector3(float(st_primary_at.vx) - float(rec.vx), float(st_primary_at.vy) - float(rec.vy), float(st_primary_at.vz) - float(rec.vz)).length()
		check(pos_diff < 1.0, "SOI entry state continuous (position)", str(pos_diff))
		check(vel_diff < 1e-3, "SOI entry state continuous (velocity)", str(vel_diff))
		var dist_body := sqrt(float(rel.x) * float(rel.x) + float(rel.y) * float(rel.y) + float(rel.z) * float(rel.z))
		near(dist_body, syn_soi, 2.0, "SOI entry at r_SOI")
		# Velocity offset: the target-frame state subtracts the body velocity.
		var v_rel_speed := sqrt(float(rel.vx) * float(rel.vx) + float(rel.vy) * float(rel.vy))
		var v_prim_speed := OrbitMathScript.speed(st_primary_at)
		var expected_rel := Vector3(float(st_primary_at.vx) - float(body_at.vx), float(st_primary_at.vy) - float(body_at.vy), 0.0).length()
		near(v_rel_speed, expected_rel, 1e-3, "SOI entry velocity offset applied")
		check(absf(v_rel_speed - v_prim_speed) > 1.0, "SOI entry relative speed differs from primary-frame speed")
		# Entry time accurate to +-0.1 s against direct distance check.
		var d_before := OrbitMathScript.radius(OrbitMathScript._subtract_state(OrbitMathScript.propagate(syn_state, syn_mu_p, entry - 0.1), OrbitMathScript.circular_body_state(syn_mu_p, syn_r_orbit, syn_period, entry - 0.1)))
		var d_after := OrbitMathScript.radius(OrbitMathScript._subtract_state(OrbitMathScript.propagate(syn_state, syn_mu_p, entry + 0.1), OrbitMathScript.circular_body_state(syn_mu_p, syn_r_orbit, syn_period, entry + 0.1)))
		check(d_before > syn_soi and d_after < syn_soi, "SOI entry time +-0.1 s", "%.1f / %.1f" % [d_before, d_after])
	# 3-patch stop: a vessel that enters and exits repeatedly, or with max_patches=1 the trace stops.
	var trace1 := OrbitMathScript.patched_conic_trace(syn_state, primary, target, syn_period * 0.45, 1)
	check(bool(trace1.prediction_stops), "max_patches=1 stops prediction after 1 patch")
	check(trace1.patches.size() == 2 and str(trace1.patches[1].frame) == "target", "max_patches=1 has primary and target patches")
	# Craft a bound orbit crossing the target SOI, exiting and re-entering: use a highly
	# eccentric orbit around the primary passing near the target orbit twice per period.
	var cross_state := OrbitMathScript.state_from_elements({"a": syn_r_orbit, "e": 0.25, "i": 0.0, "raan": 0.0, "argp": 0.0, "nu": 0.0}, syn_mu_p)
	var trace_full := OrbitMathScript.patched_conic_trace(cross_state, primary, target, syn_period * 4.0, 3)
	var n_entry := 0
	var n_exit := 0
	for ev in trace_full.events:
		if str(ev.type) == "soi_entry": n_entry += 1
		if str(ev.type) == "soi_exit": n_exit += 1
	check(trace_full.patches.size() <= 3, "patched conic max 3 patches", str(trace_full.patches.size()))
	# A resonant orbit that re-enters the target SOI repeatedly must stop after
	# three SOI patches with prediction_stops set (primary + 3 patches = 4 entries).
	var stop_state := OrbitMathScript.state_from_elements({"a": syn_r_orbit * 0.5, "e": 0.65, "i": 0.0, "raan": 0.0, "argp": 0.0, "nu": deg_to_rad(180.0)}, syn_mu_p)
	var trace_stop := OrbitMathScript.patched_conic_trace(stop_state, primary, target, syn_period * 12.0, 3)
	check(bool(trace_stop.prediction_stops), "3-patch stop: prediction_stops set after 3 SOI patches")
	check(trace_stop.patches.size() == 4, "3-patch stop: primary + 3 SOI patches then stop", str(trace_stop.patches.size()))
	var trace_stop2 := OrbitMathScript.patched_conic_trace(stop_state, primary, target, syn_period * 12.0, 2)
	check(bool(trace_stop2.prediction_stops) and trace_stop2.patches.size() == 3, "2-patch stop: stops earlier when limited to 2", "%s/%d" % [str(trace_stop2.prediction_stops), trace_stop2.patches.size()])
	var stop_evs: Array = []
	for se in trace_stop.events:
		stop_evs.append({"type": str(se.get("type", "")), "time": float(se.get("time", 0.0)), "body": str(se.get("body", ""))})
	report.append({"name": "synthetic_soi", "soi": syn_soi, "events": trace.events.duplicate(true), "patches": trace_full.patches.size(), "prediction_stops": trace_full.prediction_stops, "three_patch_stop": {"patches": trace_stop.patches.size(), "prediction_stops": trace_stop.prediction_stops, "events": stop_evs}})

	# --- Finite burn helpers ---
	var bt := OrbitMathScript.burn_time_for_dv(100.0, 500000.0, 20000000.0, 370.0)
	check(bt > 0.0 and bt < 1000.0, "burn time positive", str(bt))
	near(OrbitMathScript.propellant_for_dv(100.0, 500000.0, 370.0), 500000.0 * (1.0 - exp(-100.0 / (370.0 * 9.80665))), 1e-6, "propellant for dv matches rocket equation")

	print("ORBIT_MATH_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " passed=", passed, " failures=", failures.size(), " ", failures)
	var file := FileAccess.open("res://docs/orbit_math_results.json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"passed": passed, "failures": failures, "report": report}, "\t"))
		file.close()
	quit(0 if failures.is_empty() else 1)
