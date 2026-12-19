extends RefCounted
## Round 29 booster auto-land capability check. All numbers come from the live
## booster (dry mass, propellant, thrust, Isp) and the current world gravity.

const PartScript = preload("res://scripts/craft_parts.gd")
const G0 := 9.80665


static func design_has_landing_system(design) -> bool:
	if design == null:
		return false
	var fins := ""
	if design is Dictionary:
		fins = str((design as Dictionary).get("fins_id", "")).strip_edges()
	elif design.get("fins_id") != null:
		fins = str(design.get("fins_id")).strip_edges()
	if fins == "":
		return false
	return PartScript.has_landing_system({"type": "fins", "variant": fins})


static func assess(booster, gravity: float, design) -> Dictionary:
	var out := {
		"available": false,
		"reason": "",
		"dry_mass_kg": 0.0,
		"propellant_kg": 0.0,
		"wet_mass_kg": 0.0,
		"thrust_n": 0.0,
		"isp_s": 0.0,
		"twr": 0.0,
		"dv_available_mps": 0.0,
		"dv_required_mps": 0.0,
		"has_landing_system": design_has_landing_system(design),
	}
	if booster == null:
		out["reason"] = "Cannot auto-land: no booster is in flight."
		return out
	if not bool(out["has_landing_system"]):
		out["reason"] = "Cannot auto-land: this booster has no landing system."
		return out
	var dry: float = maxf(1.0, float(booster.dry_mass))
	var prop: float = maxf(0.0, float(booster.propellant_mass))
	var wet: float = dry + prop
	var thrust: float = maxf(0.0, float(booster.max_thrust))
	var isp: float = maxf(1.0, float(booster.specific_impulse))
	out["dry_mass_kg"] = dry
	out["propellant_kg"] = prop
	out["wet_mass_kg"] = wet
	out["thrust_n"] = thrust
	out["isp_s"] = isp
	# Round 31: zero or invalid gravity is not a landing case; do not clamp it
	# to a small positive number and pretend the booster can land.
	if not is_finite(gravity) or gravity <= 0.0:
		out["reason"] = "Cannot auto-land: there is no gravity to land against."
		return out
	var g: float = gravity
	var clearance: float = float(booster.ground_clearance)
	var alt_asl: float = float(booster.altitude_asl)
	if not is_finite(clearance) or not is_finite(alt_asl) or clearance < 0.0 or alt_asl < 0.0:
		out["reason"] = "Cannot auto-land: booster is below the landing surface."
		return out
	var twr: float = thrust / maxf(1.0, wet * g)
	out["twr"] = twr
	var dv_avail: float = 0.0
	if prop > 0.0:
		dv_avail = isp * G0 * log(wet / dry)
	var height: float = clearance
	if height <= 0.0:
		height = alt_asl
	var v_down: float = maxf(0.0, -float(booster.vertical_speed))
	# Ideal braking delta-v from the current height and downward speed, with a
	# 5% control margin. Drag is ignored, so this is conservative in air.
	var dv_req: float = sqrt(v_down * v_down + 2.0 * g * height) * 1.05
	out["dv_available_mps"] = dv_avail
	out["dv_required_mps"] = dv_req
	if thrust <= 0.0 or twr < 1.02:
		out["reason"] = "Cannot auto-land: engine thrust is too low for this booster's mass."
		return out
	if prop <= 0.0 or dv_avail < dv_req:
		out["reason"] = "Cannot auto-land: booster has too little fuel for the descent."
		return out
	out["available"] = true
	return out


static func status_text(distance_m: float) -> String:
	var d: float = maxf(0.0, distance_m)
	if d >= 1000.0:
		return "Autopilot: landing, %.1f km to go" % (d / 1000.0)
	return "Autopilot: landing, %d m to go" % int(round(d))
