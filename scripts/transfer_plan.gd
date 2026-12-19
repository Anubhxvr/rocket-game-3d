class_name TransferPlan
extends RefCounted
## Round 27 planet target card: circular, coplanar transfer estimate from the
## active craft's orbit around Earth to a target planet, using the game's own
## planet data and mu values plus the Round 25 window hook (TimeSkip).

const TimeSkipScript = preload("res://scripts/time_skip.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const RailsScript = preload("res://scripts/craft_rails.gd")

const TARGET_IDS := ["mars"]
const CAPTURE_ALT_M := 200000.0
const DEFAULT_DEPART_ALT_M := 200000.0
const MAX_ECC := 0.05
const RESERVE_FRAC := 0.2
const KM := 1000.0


static func _f(v, fallback: float = 0.0) -> float:
	if v is int or v is float:
		var f := float(v)
		if is_finite(f):
			return f
	return fallback


static func fmt_int(v: float) -> String:
	var n: int = int(round(maxf(0.0, v)))
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


static func target_ids() -> Array:
	return TARGET_IDS.duplicate()


static func window_spec(target_body: String = "mars") -> Dictionary:
	# TimeSkip.default_window_spec uses game planet data when present and its
	# existing Earth-Mars fallback when the catalog has no heliocentric row.
	return TimeSkipScript.default_window_spec(target_body)


static func window_request(ut: float, target_body: String = "mars") -> Dictionary:
	return {
		"target": TimeSkipScript.TARGET_WINDOW,
		"window": window_spec(target_body),
		"body_id": target_body,
		"ut": ut,
	}


static func _comma_fmt(m: float) -> String:
	var v: int = int(round(m))
	var s := str(v)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


static func _alt_text(m: float) -> String:
	if not is_finite(m):
		return "--"
	if absf(m) >= 1000.0:
		return "%s km" % fmt_int(m / 1000.0)
	return "%d m" % int(round(m))


## Compute the planet target card from game data.
## craft: active fleet record; ut: fleet time (s); dv_available_mps: full
## remaining speed change from the active craft's tanks (docking_context value).
## ctx may carry "elements" from the live orbital session (else craft.orbit).
static func compute(craft: Dictionary, target_body: String, ut: float, dv_available_mps: float, ctx: Dictionary = {}) -> Dictionary:
	var target_id := target_body if target_body != "" else "mars"
	if not PlanetCatalogScript.has_planet(target_id):
		return {"ok": false, "reason": "That world is not in the game data.", "texts": []}
	var spec: Dictionary = window_spec(target_id)
	var earth: Dictionary = PlanetCatalogScript.get_planet("earth")
	var tgt: Dictionary = PlanetCatalogScript.get_planet(target_id)
	var r1 := float(spec.get("r1", 0.0))
	var r2 := float(spec.get("r2", 0.0))
	var mu_sun := float(spec.get("mu_sun", 0.0))
	var t_earth := float(spec.get("period1_s", 0.0))
	var t_target := float(spec.get("period2_s", 0.0))
	if r1 <= 0.0 or r2 <= 0.0 or mu_sun <= 0.0 or t_earth <= 0.0 or t_target <= 0.0:
		return {"ok": false, "reason": "Planet orbit data is missing.", "texts": []}
	var mu_earth := PlanetCatalogScript.get_mu("earth")
	var mu_target := PlanetCatalogScript.get_mu(target_id)
	var earth_r := float(earth.get("radius_m", 6371000.0))
	var target_r := float(tgt.get("radius_m", 0.0))
	if mu_earth <= 0.0 or mu_target <= 0.0 or earth_r <= 0.0 or target_r <= 0.0:
		return {"ok": false, "reason": "Planet data is missing.", "texts": []}
	# Active craft orbit around Earth.
	var orbit: Dictionary = {}
	if ctx.get("elements", null) is Dictionary and not (ctx.get("elements", {}) as Dictionary).is_empty():
		orbit = ctx.get("elements", {}) as Dictionary
	elif craft.get("orbit", null) is Dictionary and not (craft.get("orbit", {}) as Dictionary).is_empty():
		orbit = craft.get("orbit", {}) as Dictionary
		if ctx.has("ut"):
			pass
	var e := float(orbit.get("e", 0.0))
	var a := float(orbit.get("a", 0.0))
	var has_orbit: bool = str(craft.get("mode", "orbit")) == "orbit" and a > 0.0 and e >= 0.0 and e < 1.0
	var r_park := earth_r + DEFAULT_DEPART_ALT_M
	if has_orbit:
		r_park = a
		if absf(e) < 1e-6 and is_finite(float(orbit.get("apoapsis", 0.0))) and float(orbit.get("apoapsis", 0.0)) > 0.0:
			r_park = float(orbit.get("apoapsis", 0.0))
	var park_alt := maxf(0.0, r_park - earth_r)
	# Hohmann transfer around the Sun.
	var a_t := 0.5 * (r1 + r2)
	var t_h := PI * sqrt(a_t * a_t * a_t / mu_sun)
	var n_t := TAU / t_target
	var n1 := TAU / t_earth
	var n2 := TAU / t_target
	var phi_star := PI - n_t * t_h
	while phi_star > PI:
		phi_star -= TAU
	while phi_star < -PI:
		phi_star += TAU
	var lead_deg := rad_to_deg(phi_star)
	var syn_s := TAU / maxf(1e-15, absf(n2 - n1))
	var window_ut := TimeSkipScript.window_time(spec, ut)
	var wait_s := 0.0
	if window_ut > ut:
		wait_s = window_ut - ut
	# dv_leave = sqrt(v_inf^2 + 2 mu_p / r_p) - sqrt(mu_p / r_p)
	var v_transfer_peri := sqrt(mu_sun * (2.0 / r1 - 1.0 / a_t))
	var v_earth := sqrt(mu_sun / r1)
	var v_inf_leave := absf(v_transfer_peri - v_earth)
	var v_circ_p := sqrt(mu_earth / r_park)
	var dv_leave := sqrt(v_inf_leave * v_inf_leave + 2.0 * mu_earth / r_park) - v_circ_p
	# dv_arrive similar at the target.
	var r_cap := target_r + CAPTURE_ALT_M
	var v_transfer_apo := sqrt(mu_sun * (2.0 / r2 - 1.0 / a_t))
	var v_target := sqrt(mu_sun / r2)
	var v_inf_arrive := absf(v_target - v_transfer_apo)
	var v_circ_t := sqrt(mu_target / r_cap)
	var dv_arrive := sqrt(v_inf_arrive * v_inf_arrive + 2.0 * mu_target / r_cap) - v_circ_t
	# Non-round orbit or dips into atmosphere.
	var peri_r := a * (1.0 - e) if has_orbit else 0.0
	var atm_top := 0.0
	if float(earth.get("surface_density", 0.0)) > 0.0:
		atm_top = maxf(0.0, float(earth.get("atmosphere_top", 0.0)))
	var dips_atm: bool = has_orbit and peri_r <= earth_r + atm_top
	var round_ok: bool = has_orbit and e <= MAX_ECC and not dips_atm
	var orbit_message := "" if round_ok else "Make your orbit round first."
	# Fuel check. Keep the 20% reserve: usable = available * (1 - 20%).
	var need := dv_leave + dv_arrive
	var available := maxf(0.0, dv_available_mps)
	var have := available * (1.0 - RESERVE_FRAC)
	var short_by := maxf(0.0, need - have)
	var can_reach := short_by <= 0.5
	var tname := str(tgt.get("name", target_id.capitalize()))
	var when_text := "When: Next window in %s; %s leads by %d deg" % [TimeSkipScript.human_time(wait_s), tname, int(round(lead_deg))]
	var leave_text := "Leave orbit: Burn %s m/s from %s" % [_comma_fmt(dv_leave), _alt_text(park_alt)]
	var arrive_text := "Arrive: %s m/s into %s orbit" % [_comma_fmt(dv_arrive), _alt_text(CAPTURE_ALT_M)]
	var trip_text := "Trip %s" % TimeSkipScript.human_time(t_h)
	var fuel_text := ""
	if can_reach:
		fuel_text = "Need %s m/s, you have %s" % [_comma_fmt(need), _comma_fmt(have)]
	else:
		fuel_text = "Short by %s m/s" % _comma_fmt(short_by)
	var texts: Array = [when_text, leave_text, arrive_text, trip_text, fuel_text, "Estimate: circular, coplanar transfer."]
	if orbit_message != "":
		texts.append(orbit_message)
	# Show Path: transfer ellipse from departure (r1 at +X) to arrival (r2 at -X).
	var e_t := absf(r2 - r1) / maxf(r1 + r2, 1e-9)
	var p_t := a_t * (1.0 - e_t * e_t)
	# Points are normalized by r2 so Vector2 keeps enough precision; the map
	# multiplies them by r2 for drawing.
	var path_pts: Array = []
	for k in 97:
		if k == 0:
			path_pts.append(Vector2(r1 / r2, 0.0))
		elif k == 96:
			path_pts.append(Vector2(-1.0, 0.0))
		else:
			var nu := PI * float(k) / 96.0
			var rr := p_t / maxf(1e-9, 1.0 + e_t * cos(nu))
			path_pts.append((Vector2(rr / r2, 0.0)).rotated(nu))
	var closest := {
		"known": true, "point": Vector2(-1.0, -0.0), "distance_m": 0.0,
		"label": "Closest approach",
	}
	var path := {
		"target": target_id, "r1": r1, "r2": r2, "a_t": a_t, "e_t": e_t,
		"normalized_by": r2,
		"departure": Vector2(r1 / r2, 0.0), "arrival": Vector2(-1.0, 0.0),
		"points": path_pts,
		"closest": closest,
		"phase_rad": deg_to_rad(TimeSkipScript.window_phase_deg(spec, ut)),
		"window_ut": window_ut,
		"trip_s": t_h,
	}
	return {
		"ok": true, "reason": "", "target": target_id, "target_name": tname,
		"body_id": target_id, "ut": ut,
		"spec": spec,
		"r1": r1, "r2": r2, "mu_sun": mu_sun,
		"mu_earth": mu_earth, "mu_target": mu_target,
		"earth_radius": earth_r, "target_radius": target_r,
		"a_t": a_t, "e_t": e_t, "t_h": t_h, "synodic_s": syn_s,
		"phase_lead_deg": lead_deg, "required_phase_rad": phi_star,
		"window_ut": window_ut, "wait_s": wait_s,
		"depart_alt_m": park_alt, "capture_alt_m": CAPTURE_ALT_M,
		"v_inf_leave": v_inf_leave, "v_inf_arrive": v_inf_arrive,
		"dv_leave": dv_leave, "dv_arrive": dv_arrive,
		"need": need, "available": available, "have": have,
		"short_by": short_by, "can_reach": can_reach,
		"e": e, "has_orbit": has_orbit, "dips_atmosphere": dips_atm,
		"round_ok": round_ok, "orbit_message": orbit_message,
		"when_text": when_text, "leave_text": leave_text,
		"arrive_text": arrive_text, "trip_text": trip_text,
		"fuel_text": fuel_text,
		"estimate_label": "Estimate: circular, coplanar transfer.",
		"texts": texts, "path": path, "show_path": path,
	}
