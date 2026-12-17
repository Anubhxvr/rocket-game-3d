class_name InterplanetaryRules
extends RefCounted
## Round 10: pure static rules for interplanetary refuelling missions I01-I12
## (display labels M01-M12). Every flight number comes from RocketMath,
## ComboTable rows or MissionDefs on the real ship/tanker designs. No state is
## kept here; FleetCampaign owns the running campaign and saves checkpoints.

const RocketMathScript = preload("res://scripts/rocket_math.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
# Entitlements is loaded lazily inside is_mission_unlocked() to avoid a preload
# cycle: ContentDB -> InterplanetaryRules -> Entitlements -> SaveStore -> ContentDB.
static var _entitlements_script = null

# Propellant mixture: 78.26 % LOX / 21.74 % CH4 by mass.
const LOX_FRAC := 0.7826
const CH4_FRAC := 0.2174

# Handoff boil-off rates per day. RocketMath's own 2 % BOILOFF stays untouched;
# these rates are only for the interplanetary cruise.
const BOILOFF_ACTIVE_PER_DAY := 0.0005
const BOILOFF_PASSIVE_PER_DAY := 0.005
const BOILOFF_OUTER_PER_DAY := 0.0
const DEFAULT_PROFILE := "active"

const TANKER_SPACING_DAYS := 6.0
const TANKER_LAUNCH_FAIL_RATE := 0.02
const TANKER_LAUNCH_FAIL_RATE_FAST := 0.05
const TRANSFER_FAIL_RATE := 0.02
const TRANSFER_FAIL_RATE_MANUAL := 0.10
const MANUAL_2T_HOLD_S := 30.0
const TUTORIAL_TANKERS := 1

const PUMP_RATES_TPS := [0.5, 1.0, 2.0]
const TRANSFER_WARPS := [1.0, 5.0, 10.0, 25.0]
const AUTO_TRANSFER_WARP := 5.0

# Round 10 warp ladder (R5 TimeWarp stays untouched).
const WARP_LADDER := [1.0, 10.0, 100.0, 1000.0, 10000.0, 100000.0, 1000000.0, 10000000.0]
const BURN_MAX_WARP := 10.0
const NO_WARP_ALT_M := 10000.0
const EVENT_STOP_LEAD_S := 10.0

# Docking gates.
const DOCK_RANGE_M := 10000.0
const AUTO_APPROACH_HOLD_M := 50.0
const ABORT_HOLD_M := 50.0
const AUTO_CLOSING_MAX_MPS := 0.10
const AUTO_LATERAL_MAX_M := 0.08
const AUTO_ANGLE_MAX_DEG := 1.0
const AUTO_DOCK_S := 30.0
const MANUAL_CLOSING_MIN_MPS := 0.05
const MANUAL_CLOSING_MAX_MPS := 0.15
const MANUAL_LATERAL_MAX_M := 0.20
const MANUAL_ANGLE_MAX_DEG := 3.0
const MANUAL_HOLD_S := 1.5
const MANUAL_DOCK_WINDOW_MIN_S := 60.0
const MANUAL_DOCK_WINDOW_MAX_S := 120.0
const HARD_DOCK_S := 2.0
const BOUNCE_CLOSING_MPS := 0.35
const BOUNCE_ANGLE_DEG := 6.0
const DAMAGE_CLOSING_MPS := 0.50
const DAMAGE_ANGLE_DEG := 10.0
const BOUNCE_RETRY_HOURS_MIN := 1.0
const BOUNCE_RETRY_HOURS_MAX := 2.0
const BOUNCE_RETRY_HOURS := 1.5
const DAMAGED_TANKER_DELAY_DAYS := 6.0

const PORT_READY := "Ready"
const PORT_SOFT_CAPTURE := "Soft capture"
const PORT_HARD_DOCK := "Hard dock"
const PORT_DAMAGED := "Damaged"

const LEO_ALTITUDE_M := 200000.0
const TUTORIAL_M01_ALTITUDE_M := 100000.0
const MISSION_COUNT := 12
## Round 12: retuned requirement numbers only for the two unreachable ladder
## steps. Physics, RocketMath, ComboTable, part stats and all other mission
## numbers stay unchanged. Old: I11 9900 m/s, I12 8250 m/s.
const DV_BUDGET_OVERRIDES := {"I11": 7700.0, "I12": 7600.0}

const SIMULATION_EXTRAPOLATION := "Simulation extrapolation"

const IDS := ["I01", "I02", "I03", "I04", "I05", "I06", "I07", "I08", "I09", "I10", "I11", "I12"]
const LABELS := ["M01", "M02", "M03", "M04", "M05", "M06", "M07", "M08", "M09", "M10", "M11", "M12"]
## Handoff campaign order suggestion.
const CAMPAIGN_ORDER := ["I01", "I02", "I03", "I05", "I06", "I07", "I04", "I09", "I08", "I10", "I11", "I12"]


static func _ids_from(design_or_ids) -> Array:
	if design_or_ids == null:
		return []
	if design_or_ids is Array:
		return (design_or_ids as Array).duplicate()
	if design_or_ids.has_method("to_dict"):
		return RocketMathScript.combo_ids_from_design(design_or_ids)
	return []


static func _mission_row(id: String, label: String, title: String, dest: String, cls: String, base_id: String, def_id: String, mode: String, transit_days: float, window_days: float, profile: String, extras: Dictionary = {}) -> Dictionary:
	var mdef: Dictionary = MissionDefsScript.get_def(def_id)
	var budget: float = float(mdef.get("dv_budget", 0.0))
	if base_id == "earth_orbit_01":
		budget = RocketMathScript.dv_orbit(2)
	if def_id == "leo_earth":
		budget = RocketMathScript.dv_orbit(2)
	if DV_BUDGET_OVERRIDES.has(id):
		budget = float(DV_BUDGET_OVERRIDES[id])
	var row := {
		"id": id,
		"label": label,
		"name": title,
		"title": title,
		"display_name": "%s %s" % [label, title],
		"destination": dest,
		"class": cls,
		"mission_class": cls,
		"base_mission_id": base_id,
		"mission_id": base_id,
		"content_id": base_id,
		"def_id": def_id,
		"arrival_mode": mode,
		"transit_days": transit_days,
		"window_days": window_days,
		"dv_budget": budget,
		"dv_mps": budget,
		"boiloff_profile": profile,
		"realism_tag": "Mission profile",
		"extrapolation": false,
		"trial_maps_exactly": base_id == "earth_orbit_01",
		"tutorial": false,
		"returns": false,
		"full_transfer": false,
		"titan_lander": false,
		"probe": false,
		"no_landing": false,
		"mercury_flyby_only": false,
		"leo_altitude_m": TUTORIAL_M01_ALTITUDE_M if base_id == "earth_orbit_01" else LEO_ALTITUDE_M,
		"arrival_resolution": "on_rails",
		"arrival_flown": false,
	}
	for k in extras.keys():
		row[k] = extras[k]
	return row


static func _build_missions() -> Array:
	var rows: Array = []
	# M01 uses existing earth_orbit_01 and its leo_earth dv budget.
	rows.append(_mission_row("I01", "M01", "Earth Orbit", "earth", "tutorial_orbit", "earth_orbit_01", "leo_earth",
		"Orbit insertion + return", 1.0, 30.0, "active",
		{"tutorial": true, "returns": true, "full_transfer": true, "leo_altitude_m": TUTORIAL_M01_ALTITUDE_M}))
	# M02 Earth Hop: same orbit dv budget as earth_orbit_01, 2-day coast, return; not an R8 trial mission id.
	rows.append(_mission_row("I02", "M02", "Earth Hop", "earth", "tutorial_hop", "earth_hop_interplanetary", "leo_earth",
		"2-day coast + return", 2.0, 30.0, "active",
		{"tutorial": true, "returns": true, "full_transfer": true, "trial_maps_exactly": false}))
	rows.append(_mission_row("I03", "M03", "Moon Orbit", "moon", "orbit", "moon_orbit", "moon_orbit",
		"Propulsive orbit insertion", 3.0, 30.0, "active"))
	rows.append(_mission_row("I04", "M04", "Moon Landing", "moon", "landing", "moon_surface", "moon_surface",
		"Propulsive LOI + descent", 3.0, 30.0, "active",
		{"no_landing": false, "mercury_flyby_only": false}))
	rows.append(_mission_row("I05", "M05", "Mars Orbit", "mars", "orbit", "mars_orbit", "mars_orbit",
		"Aerocapture", 210.0, 780.0, "active"))
	rows.append(_mission_row("I06", "M06", "Mars Landing", "mars", "landing", "mars_surface", "mars_surface",
		"Direct EDL", 210.0, 780.0, "active"))
	rows.append(_mission_row("I07", "M07", "Mercury Flyby", "mercury", "flyby", "mercury_flyby", "mercury_flyby",
		"Flyby only", 180.0, 116.0, "active",
		{"mercury_flyby_only": true, "no_landing": true}))
	rows.append(_mission_row("I08", "M08", "Venus Orbit", "venus", "orbit", "venus_orbit", "venus_orbit",
		"Propulsive only", 150.0, 584.0, "active",
		{"no_landing": true}))
	rows.append(_mission_row("I09", "M09", "Jupiter Flyby", "jupiter", "flyby", "jupiter_flyby", "jupiter_flyby",
		"Flyby", 1000.0, 399.0, "outer",
		{"no_landing": true}))
	rows.append(_mission_row("I10", "M10", "Saturn Flyby", "saturn", "flyby", "saturn_flyby", "saturn_flyby",
		"Flyby + uncrewed Titan lander", 2200.0, 378.0, "outer",
		{"no_landing": true, "titan_lander": true}))
	rows.append(_mission_row("I11", "M11", "Uranus Orbiter", "uranus", "orbit", "uranus_orbit", "uranus_orbit",
		"High ellipse + probe", 3300.0, 370.0, "outer",
		{"no_landing": true, "probe": true, "extrapolation": true, "realism_tag": SIMULATION_EXTRAPOLATION}))
	rows.append(_mission_row("I12", "M12", "Neptune Flyby", "neptune", "flyby", "neptune_flyby", "neptune_flyby",
		"Flyby", 4500.0, 367.0, "outer",
		{"no_landing": true, "extrapolation": true, "realism_tag": SIMULATION_EXTRAPOLATION}))
	return rows


static func get_missions() -> Array:
	return _build_missions()


static func get_campaign_order() -> Array:
	var out: Array = []
	for id in CAMPAIGN_ORDER:
		var m := get_mission(str(id))
		if not m.is_empty():
			out.append(m)
	return out


static func get_mission(id_or_label: String) -> Dictionary:
	var key := str(id_or_label).strip_edges().to_upper()
	if key == "":
		return {}
	if key.begins_with("M") and key.length() == 3:
		key = "I" + key.substr(1)
	for m in _build_missions():
		if str(m.id) == key or str(m.label) == "M" + key.substr(1):
			return m
	return {}


static func has_mission(id_or_label: String) -> bool:
	return not get_mission(id_or_label).is_empty()


static func mission_label(id_or_label: String) -> String:
	var m := get_mission(id_or_label)
	return str(m.get("label", "")) if not m.is_empty() else ""


static func mission_id_for_def(def_id: String) -> String:
	for m in _build_missions():
		if str(m.get("def_id", "")) == def_id or str(m.get("base_mission_id", "")) == def_id:
			return str(m.get("id", ""))
	return ""


static func _entitlements():
	if _entitlements_script == null:
		_entitlements_script = load("res://scripts/entitlements.gd")
	return _entitlements_script


static func is_mission_unlocked(mission_or_id) -> bool:
	var m: Dictionary = mission_or_id if mission_or_id is Dictionary else get_mission(str(mission_or_id))
	if m.is_empty():
		return false
	var ent = _entitlements()
	if ent.is_full_unlocked():
		return true
	# R8 trial missions stay exactly as R8 defined them. Only I01 maps exactly
	# to the free earth_orbit_01 mission.
	if bool(m.get("trial_maps_exactly", false)):
		return ent.is_mission_unlocked("earth_orbit_01")
	return false


static func mission_lock_reason(mission_or_id) -> String:
	var m: Dictionary = mission_or_id if mission_or_id is Dictionary else get_mission(str(mission_or_id))
	if m.is_empty():
		return "Mission locked."
	if is_mission_unlocked(m):
		return ""
	return "Locked in full game"


static func mission_view(mission_or_id) -> Dictionary:
	var m: Dictionary = mission_or_id.duplicate(true) if mission_or_id is Dictionary else get_mission(str(mission_or_id))
	if m.is_empty():
		return {}
	m["unlocked"] = is_mission_unlocked(m)
	m["locked"] = not bool(m["unlocked"])
	m["lock_reason"] = mission_lock_reason(m)
	return m


static func missions_view() -> Array:
	var out: Array = []
	for m in get_missions():
		out.append(mission_view(m))
	return out


static func next_mission_id(current_id: String) -> String:
	var order: Array = CAMPAIGN_ORDER
	var idx := order.find(str(current_id).to_upper())
	if idx < 0 or idx + 1 >= order.size():
		return ""
	return str(order[idx + 1])


static func total_leo_altitude_m(mission) -> float:
	var m: Dictionary = mission if mission is Dictionary else get_mission(str(mission))
	return float(m.get("leo_altitude_m", LEO_ALTITUDE_M))


# ---------------------------------------------------------------- propellant mix

static func propellant_mix(total_kg: float) -> Dictionary:
	var t: float = maxf(0.0, total_kg)
	return {
		"total_kg": t,
		"lox_kg": t * LOX_FRAC,
		"ch4_kg": t * CH4_FRAC,
		"lox_frac": LOX_FRAC,
		"ch4_frac": CH4_FRAC,
	}


static func lox_kg(total_kg: float) -> float:
	return maxf(0.0, total_kg) * LOX_FRAC


static func ch4_kg(total_kg: float) -> float:
	return maxf(0.0, total_kg) * CH4_FRAC


# ---------------------------------------------------------------- boil-off

static func boiloff_rate_per_day(profile: String) -> float:
	match str(profile).strip_edges().to_lower():
		"passive":
			return BOILOFF_PASSIVE_PER_DAY
		"outer", "outer_cruise", "long_duration":
			return BOILOFF_OUTER_PER_DAY
		_:
			return BOILOFF_ACTIVE_PER_DAY


static func boiloff_factor(days: float, profile_or_rate) -> float:
	var rate: float = float(profile_or_rate) if (profile_or_rate is float or profile_or_rate is int) else boiloff_rate_per_day(str(profile_or_rate))
	var d: float = maxf(0.0, days)
	return exp(-rate * d)


static func boiloff_remaining_kg(prop_kg: float, days: float, profile: String) -> float:
	return maxf(0.0, prop_kg) * boiloff_factor(days, profile)


static func boiloff_loss_kg(prop_kg: float, days: float, profile: String) -> float:
	return maxf(0.0, prop_kg) - boiloff_remaining_kg(prop_kg, days, profile)


static func boiloff_overrun_advice() -> String:
	return "Boil-off overrun: add one tanker or active cooling"


# ---------------------------------------------------------------- tanker/plan math

static func compute_n_tankers(deficit_kg: float, delivery_kg: float) -> int:
	if delivery_kg <= 1.0:
		return 255
	var deficit: float = maxf(0.0, deficit_kg)
	var raw: int = int(ceil(RocketMathScript.MARGIN * deficit / delivery_kg))
	return maxi(MIN_TANKERS(), raw)


static func MIN_TANKERS() -> int:
	return 1


static func required_propellant_kg(combo: Dictionary, dv_budget_mps: float, payload_kg: float, boiloff_rate_per_day_value: float = 0.0, transit_days: float = 0.0) -> float:
	if not bool(combo.get("valid", false)):
		return 0.0
	var isp: float = float(combo.get("Is", 0.0))
	if isp <= 0.0 or dv_budget_mps <= 0.0:
		return 0.0
	var dry_payload: float = float(combo.get("m_ds", 0.0)) + maxf(0.0, payload_kg)
	var tank: float = float(combo.get("m_ps", 0.0))
	var reserve: float = RocketMathScript.RESERVE_FRAC * tank
	var dv_req: float = RocketMathScript.MARGIN * dv_budget_mps
	var p_burn: float = (dry_payload + reserve) * exp(dv_req / (isp * RocketMathScript.G0)) - dry_payload
	if not is_finite(p_burn) or p_burn < 0.0:
		return INF
	var keep: float = exp(-maxf(0.0, boiloff_rate_per_day_value) * maxf(0.0, transit_days))
	if keep <= 1e-12:
		return INF
	return p_burn / keep


static func burn_propellant_kg(combo: Dictionary, dv_budget_mps: float, payload_kg: float) -> float:
	if not bool(combo.get("valid", false)):
		return 0.0
	var isp: float = float(combo.get("Is", 0.0))
	if isp <= 0.0:
		return 0.0
	var dry_payload: float = float(combo.get("m_ds", 0.0)) + maxf(0.0, payload_kg)
	var tank: float = float(combo.get("m_ps", 0.0))
	var reserve: float = RocketMathScript.RESERVE_FRAC * tank
	var dv_req: float = RocketMathScript.MARGIN * dv_budget_mps
	var p_burn: float = (dry_payload + reserve) * exp(dv_req / (isp * RocketMathScript.G0)) - dry_payload
	return maxf(0.0, p_burn - reserve)


static func burn_duration_seconds(combo: Dictionary, dv_budget_mps: float, payload_kg: float) -> float:
	if not bool(combo.get("valid", false)):
		return 0.0
	var thrust: float = float(combo.get("Ts", 0.0))
	var isp: float = float(combo.get("Is", 0.0))
	if thrust <= 0.0 or isp <= 0.0:
		return 0.0
	var used: float = burn_propellant_kg(combo, dv_budget_mps, payload_kg)
	return used * isp * RocketMathScript.G0 / thrust


static func plan(mission_or_id_or_dict, ship_design_or_ids, tanker_design_or_ids = null, payload_kg: float = -1.0, boiloff_profile: String = "", ship_name: String = "", tanker_name: String = "") -> Dictionary:
	var mission: Dictionary = mission_or_id_or_dict.duplicate(true) if mission_or_id_or_dict is Dictionary else get_mission(str(mission_or_id_or_dict))
	if mission.is_empty():
		return {"valid": false, "feasible": false, "status": "unknown_mission", "message": "Unknown mission.", "infeasible_text": "Unknown mission."}
	var ship_ids: Array = _ids_from(ship_design_or_ids)
	var tanker_ids: Array = _ids_from(tanker_design_or_ids) if tanker_design_or_ids != null else ship_ids.duplicate()
	var ship: Dictionary = RocketMathScript.combo_from_ids(ship_ids)
	var tanker: Dictionary = RocketMathScript.combo_from_ids(tanker_ids)
	var payload: float = RocketMathScript.PAYLOAD_DEFAULT if payload_kg < 0.0 else maxf(0.0, payload_kg)
	var profile: String = boiloff_profile if boiloff_profile != "" else str(mission.get("boiloff_profile", DEFAULT_PROFILE))
	var rate: float = boiloff_rate_per_day(profile)
	var days: float = float(mission.get("transit_days", 0.0))
	var tutorial: bool = bool(mission.get("tutorial", false))
	var out := {
		"valid": false,
		"mission_id": str(mission.get("id", "")),
		"label": str(mission.get("label", "")),
		"mission_name": str(mission.get("name", "")),
		"display_name": str(mission.get("display_name", "")),
		"destination": str(mission.get("destination", "")),
		"mission_class": str(mission.get("mission_class", "")),
		"arrival_mode": str(mission.get("arrival_mode", "")),
		"dv_budget": float(mission.get("dv_budget", 0.0)),
		"dv_required": float(mission.get("dv_budget", 0.0)) * RocketMathScript.MARGIN,
		"transit_days": days,
		"window_days": float(mission.get("window_days", 0.0)),
		"payload_kg": payload,
		"payload_launch_kg": 0.0,
		"tutorial": tutorial,
		"full_transfer": bool(mission.get("full_transfer", false)),
		"returns": bool(mission.get("returns", false)),
		"boiloff_profile": profile,
		"boiloff_rate_per_day": rate,
		"boiloff_factor": boiloff_factor(days, profile),
		"ship_ids": ship_ids,
		"tanker_ids": tanker_ids,
		"ship_design_name": ship_name,
		"tanker_design_name": tanker_name,
		"ship_dry_kg": float(ship.get("m_ds", 0.0)),
		"ship_tank_kg": float(ship.get("m_ps", 0.0)),
		"ship_isp_s": float(ship.get("Is", 0.0)),
		"ship_thrust_n": float(ship.get("Ts", 0.0)),
		"leo_payload_kg": 0.0,
		"leo_ok": false,
		"prop_left_leo_kg": 0.0,
		"ship_reserve_kg": 0.0,
		"tanker_dry_kg": float(tanker.get("m_ds", 0.0)),
		"tanker_tank_kg": float(tanker.get("m_ps", 0.0)),
		"tanker_prop_left_leo_kg": 0.0,
		"delivery_kg": 0.0,
		"tanker_reserve_kg": 0.0,
		"required_prop_kg": 0.0,
		"p_req_kg": 0.0,
		"deficit_kg": 0.0,
		"tankers_needed": 255,
		"n_tankers": 255,
		"max_tankers": RocketMathScript.MAX_TANKERS,
		"departure_load_kg": 0.0,
		"departure_capacity_kg": 0.0,
		"burn_prop_kg": 0.0,
		"burn_duration_s": 0.0,
		"transit_boiloff_est_kg": 0.0,
		"tank_too_small": false,
		"needs_more_tankers": false,
		"cannot_reach_orbit": false,
		"feasible": false,
		"practical": false,
		"status": "invalid",
		"message": "",
		"infeasible_text": "",
		"trial_locked": not is_mission_unlocked(mission),
		"lock_reason": mission_lock_reason(mission),
		"can_start": false,
		"arrival_resolution": "on_rails",
		"arrival_flown": false,
	}
	if not bool(ship.get("valid", false)):
		out["status"] = "invalid_design"
		out["message"] = "Unknown part"
		out["infeasible_text"] = "Unknown part"
		return out
	if not bool(tanker.get("valid", false)):
		out["status"] = "invalid_tanker"
		out["message"] = "Unknown part"
		out["infeasible_text"] = "Unknown part"
		return out
	var leo_ok: bool = RocketMathScript.orbit_ok(ship, 2, 0.0, 0.0)
	var prop_left: float = RocketMathScript.prop_left_leo(ship)
	var tanker_prop_left: float = RocketMathScript.prop_left_leo(tanker)
	var delivery: float = RocketMathScript.tanker_delivered(tanker)
	var tanker_reserve: float = maxf(0.0, tanker_prop_left - delivery) if delivery > 0.0 else tanker_prop_left
	var ship_tank: float = float(ship.get("m_ps", 0.0))
	var ship_reserve: float = RocketMathScript.RESERVE_FRAC * ship_tank
	out["leo_ok"] = leo_ok
	out["prop_left_leo_kg"] = prop_left
	out["ship_reserve_kg"] = ship_reserve
	out["tanker_prop_left_leo_kg"] = tanker_prop_left
	out["delivery_kg"] = delivery
	out["tanker_reserve_kg"] = tanker_reserve
	out["valid"] = true
	var p_req: float = 0.0
	var deficit: float = 0.0
	var n: int = 255
	var dep_load: float = 0.0
	var dep_cap: float = 0.0
	var burn_prop: float = 0.0
	var burn_time: float = 0.0
	var boil_est: float = 0.0
	if delivery > 0.0 or tutorial:
		pass
	if not leo_ok:
		out["status"] = "cannot_reach_orbit"
		out["message"] = "Cannot reach orbit with this rocket"
		out["infeasible_text"] = out["message"]
		out["cannot_reach_orbit"] = true
		out["required_prop_kg"] = required_propellant_kg(ship, float(mission.get("dv_budget", 0.0)), payload, rate, days) if not tutorial else 0.0
		out["p_req_kg"] = out["required_prop_kg"]
		return out
	if tutorial:
		# Tutorials: one tanker, full transfer, return.
		p_req = minf(ship_tank, prop_left + maxf(0.0, delivery))
		deficit = maxf(0.0, p_req - prop_left)
		n = TUTORIAL_TANKERS if delivery > 1.0 else 255
		dep_load = p_req
		dep_cap = minf(ship_tank, prop_left + maxf(0.0, delivery))
		if delivery <= 1.0 or n > RocketMathScript.MAX_TANKERS:
			out["status"] = "needs_more_tankers"
			out["message"] = "Needs more than 20 tankers"
			out["infeasible_text"] = out["message"]
			out["needs_more_tankers"] = true
			out["required_prop_kg"] = p_req
			out["p_req_kg"] = p_req
			out["deficit_kg"] = deficit
			out["tankers_needed"] = 255
			out["n_tankers"] = 255
			return out
		out["feasible"] = true
		out["practical"] = true
		out["status"] = "feasible"
		out["required_prop_kg"] = p_req
		out["p_req_kg"] = p_req
		out["deficit_kg"] = deficit
		out["tankers_needed"] = n
		out["n_tankers"] = n
		out["departure_load_kg"] = dep_load
		out["departure_capacity_kg"] = dep_cap
		out["leo_payload_kg"] = payload
		out["burn_prop_kg"] = 0.0
		out["burn_duration_s"] = 0.0
		out["transit_boiloff_est_kg"] = maxf(0.0, dep_load * (1.0 - boiloff_factor(days, profile)))
		out["can_start"] = not bool(out["trial_locked"])
		return out
	# Deep-space / non-tutorial mission.
	var dv_budget: float = float(mission.get("dv_budget", 0.0))
	p_req = required_propellant_kg(ship, dv_budget, payload, rate, days)
	burn_prop = burn_propellant_kg(ship, dv_budget, payload)
	burn_time = burn_duration_seconds(ship, dv_budget, payload)
	boil_est = maxf(0.0, p_req - (p_req * boiloff_factor(days, profile))) if is_finite(p_req) else 0.0
	deficit = maxf(0.0, p_req - prop_left) if is_finite(p_req) else INF
	n = compute_n_tankers(deficit, delivery)
	dep_cap = minf(ship_tank, prop_left + maxf(0.0, delivery) * float(mini(n, 255))) if is_finite(deficit) and n <= 255 else ship_tank
	out["required_prop_kg"] = p_req if is_finite(p_req) else 0.0
	out["p_req_kg"] = p_req if is_finite(p_req) else 0.0
	out["deficit_kg"] = deficit if is_finite(deficit) else 0.0
	out["burn_prop_kg"] = burn_prop
	out["burn_duration_s"] = burn_time
	out["transit_boiloff_est_kg"] = boil_est
	if not is_finite(p_req) or p_req > ship_tank + 0.5:
		var need_t: float = (p_req / 1000.0) if is_finite(p_req) else INF
		var hold_t: float = ship_tank / 1000.0
		out["tank_too_small"] = true
		out["status"] = "needs_bigger_tank"
		out["message"] = "Tank too small: need %.1f t, ship holds %.1f t" % [need_t, hold_t]
		out["infeasible_text"] = out["message"]
		out["tankers_needed"] = 255
		out["n_tankers"] = 255
		out["departure_load_kg"] = 0.0
		out["departure_capacity_kg"] = ship_tank
		out["leo_payload_kg"] = payload
		return out
	if delivery <= 1.0 or n > RocketMathScript.MAX_TANKERS:
		out["needs_more_tankers"] = true
		out["status"] = "needs_more_tankers"
		out["message"] = "Needs more than 20 tankers"
		out["infeasible_text"] = out["message"]
		out["tankers_needed"] = 255
		out["n_tankers"] = 255
		out["departure_load_kg"] = 0.0
		out["departure_capacity_kg"] = ship_tank
		out["leo_payload_kg"] = payload
		return out
	dep_load = minf(ship_tank, get_departure_load(p_req, p_req))
	out["feasible"] = true
	out["practical"] = true
	out["status"] = "feasible"
	out["tankers_needed"] = n
	out["n_tankers"] = n
	out["departure_load_kg"] = dep_load
	out["departure_capacity_kg"] = dep_cap
	out["leo_payload_kg"] = payload
	out["can_start"] = not bool(out["trial_locked"])
	return out


static func get_departure_load(required_prop_kg: float, cap_kg: float) -> float:
	return minf(maxf(0.0, cap_kg), maxf(0.0, required_prop_kg))


static func infeasible_text(plan_dict_or_mission, ship_design_or_ids, tanker_design_or_ids = null, payload_kg: float = 100000.0) -> String:
	if plan_dict_or_mission is Dictionary and plan_dict_or_mission.has("feasible"):
		var p: Dictionary = plan_dict_or_mission
		if bool(p.get("feasible", false)):
			var onboard: float = float(p.get("prop_left_leo_kg", 0.0)) + float(p.get("departure_load_kg", 0.0)) - float(p.get("prop_left_leo_kg", 0.0))
			var need: float = float(p.get("required_prop_kg", 0.0))
			if onboard + 0.5 < need:
				return "Need %.1f t more: add 1 tanker" % ((need - onboard) / 1000.0)
			return ""
		return str(p.get("infeasible_text", p.get("message", "")))
	var p2: Dictionary = plan(plan_dict_or_mission, ship_design_or_ids, tanker_design_or_ids, payload_kg)
	return str(p2.get("infeasible_text", ""))


# ---------------------------------------------------------------- docking gates

static func docking_limits(mode: String) -> Dictionary:
	var m := str(mode).strip_edges().to_lower()
	if m == "auto":
		return {
			"mode": "auto",
			"closing_min_mps": 0.0,
			"closing_max_mps": AUTO_CLOSING_MAX_MPS,
			"lateral_max_m": AUTO_LATERAL_MAX_M,
			"angle_max_deg": AUTO_ANGLE_MAX_DEG,
			"hold_s": AUTO_DOCK_S,
			"hard_dock_s": HARD_DOCK_S,
			"window_min_s": AUTO_DOCK_S,
			"window_max_s": AUTO_DOCK_S + HARD_DOCK_S,
		}
	return {
		"mode": "manual",
		"closing_min_mps": MANUAL_CLOSING_MIN_MPS,
		"closing_max_mps": MANUAL_CLOSING_MAX_MPS,
		"lateral_max_m": MANUAL_LATERAL_MAX_M,
		"angle_max_deg": MANUAL_ANGLE_MAX_DEG,
		"hold_s": MANUAL_HOLD_S,
		"hard_dock_s": HARD_DOCK_S,
		"window_min_s": MANUAL_DOCK_WINDOW_MIN_S,
		"window_max_s": MANUAL_DOCK_WINDOW_MAX_S,
	}


static func docking_gate(mode: String, range_m: float, closing_mps: float, lateral_mps: float, angle_deg: float, role: String = "tanker") -> Dictionary:
	var m := str(mode).strip_edges().to_lower()
	if m != "auto" and m != "manual":
		m = "manual"
	var lim: Dictionary = docking_limits(m)
	var in_range: bool = range_m >= 0.0 and range_m <= DOCK_RANGE_M
	var closing_ok: bool = closing_mps >= float(lim.closing_min_mps) - 1e-9 and closing_mps <= float(lim.closing_max_mps) + 1e-9
	var lateral_ok: bool = lateral_mps >= -1e-9 and lateral_mps <= float(lim.lateral_max_m) + 1e-9
	var angle_ok: bool = angle_deg >= -1e-9 and angle_deg <= float(lim.angle_max_deg) + 1e-9
	var bounce: bool = closing_mps > BOUNCE_CLOSING_MPS + 1e-9 or angle_deg > BOUNCE_ANGLE_DEG + 1e-9
	var damage: bool = closing_mps > DAMAGE_CLOSING_MPS + 1e-9 or angle_deg > DAMAGE_ANGLE_DEG + 1e-9
	var port: String = PORT_READY
	var reason := ""
	var gate_ok := false
	if damage:
		port = PORT_DAMAGED
		reason = "Port damage: closing > %.2f m/s or angle > %.0f deg" % [DAMAGE_CLOSING_MPS, DAMAGE_ANGLE_DEG]
	elif bounce:
		port = PORT_READY
		reason = "Bounce: closing > %.2f m/s or angle > %.0f deg" % [BOUNCE_CLOSING_MPS, BOUNCE_ANGLE_DEG]
	elif not in_range:
		reason = "Outside 10 km docking gate"
	elif not closing_ok:
		reason = "Closing speed outside %s gate" % m
	elif not lateral_ok:
		reason = "Lateral offset outside %s gate" % m
	elif not angle_ok:
		reason = "Angle outside %s gate" % m
	else:
		gate_ok = true
		port = PORT_SOFT_CAPTURE
		reason = "Soft capture"
	return {
		"mode": m,
		"role": str(role),
		"gate_ok": gate_ok,
		"in_range": in_range,
		"range_ok": in_range,
		"closing_ok": closing_ok and in_range and not bounce and not damage,
		"lateral_ok": lateral_ok and in_range and not bounce and not damage,
		"angle_ok": angle_ok and in_range and not bounce and not damage,
		"bounce": bounce and not damage,
		"damage": damage,
		"port_state": port,
		"reason": reason,
		"hold_s": float(lim.hold_s) if gate_ok else 0.0,
		"hard_dock_s": float(lim.hard_dock_s) if gate_ok else 0.0,
		"window_min_s": float(lim.window_min_s),
		"window_max_s": float(lim.window_max_s),
		"retry_hours": BOUNCE_RETRY_HOURS if (bounce and not damage) else 0.0,
		"retry_delay_days": DAMAGED_TANKER_DELAY_DAYS if damage else 0.0,
		"can_transfer": false,
		"limits": lim,
	}


static func abort_to_hold(current: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"range_m": ABORT_HOLD_M,
		"closing_mps": 0.0,
		"lateral_mps": 0.0,
		"angle_deg": 0.0,
		"mode": "hold",
		"port_state": PORT_READY,
		"aborted": true,
		"reason": "Abort to 50 m hold",
		"hold_elapsed_s": 0.0,
		"hard_elapsed_s": 0.0,
		"hold_s": 0.0,
	}
	for k in current.keys():
		if not out.has(k):
			out[k] = current[k]
	return out


static func port_damage_result(role: String) -> Dictionary:
	var r := str(role).strip_edges().to_lower()
	if r == "tanker" or r == "tanker_port":
		return {
			"role": r,
			"can_transfer": false,
			"fails_mission": false,
			"action": "replace_tanker",
			"add_tankers": 1,
			"delay_days": DAMAGED_TANKER_DELAY_DAYS,
			"calm_text": "Tanker port damaged: replace tanker (+1 tanker, +6 d)",
		}
	return {
		"role": r,
		"can_transfer": false,
		"fails_mission": true,
		"action": "mission_failed",
		"add_tankers": 0,
		"delay_days": 0.0,
		"calm_text": "Crewed port damaged: mission failed",
	}


static func step_docking(state: Dictionary, dt_s: float, role: String = "tanker") -> Dictionary:
	var cur: Dictionary = state.duplicate(true)
	var mode := str(cur.get("mode", "auto"))
	var range_m: float = float(cur.get("range_m", 0.0))
	var closing: float = float(cur.get("closing_mps", 0.0))
	var lateral: float = float(cur.get("lateral_mps", 0.0))
	var angle: float = float(cur.get("angle_deg", 0.0))
	var gate: Dictionary = docking_gate(mode, range_m, closing, lateral, angle, role)
	cur["gate"] = gate
	if bool(gate.damage):
		cur["port_state"] = PORT_DAMAGED
		cur["damaged"] = true
		cur["damage_result"] = port_damage_result(role)
		return cur
	if bool(gate.bounce):
		cur["port_state"] = PORT_READY
		cur["bounced"] = true
		cur["retry_hours"] = float(gate.retry_hours)
		return cur
	if not bool(gate.gate_ok):
		cur["port_state"] = PORT_READY
		cur["reason"] = str(gate.reason)
		return cur
	var dt: float = maxf(0.0, dt_s)
	var hold_s: float = float(gate.hold_s)
	var hard_s: float = float(gate.hard_dock_s)
	var hold_elapsed: float = float(cur.get("hold_elapsed_s", 0.0))
	var hard_elapsed: float = float(cur.get("hard_elapsed_s", 0.0))
	if bool(cur.get("hard_done", false)):
		cur["port_state"] = PORT_HARD_DOCK
		cur["can_transfer"] = true
		return cur
	cur["port_state"] = PORT_SOFT_CAPTURE
	if hold_elapsed >= hold_s:
		hard_elapsed += dt
	else:
		var to_hold: float = hold_s - hold_elapsed
		if dt >= to_hold:
			hold_elapsed = hold_s
			hard_elapsed += dt - to_hold
		else:
			hold_elapsed += dt
	cur["hold_elapsed_s"] = hold_elapsed
	cur["hard_elapsed_s"] = hard_elapsed
	if hold_elapsed >= hold_s - 1e-6 and hard_elapsed >= hard_s - 1e-6:
		cur["port_state"] = PORT_HARD_DOCK
		cur["hard_done"] = true
		cur["can_transfer"] = true
	elif hold_elapsed >= hold_s:
		cur["port_state"] = PORT_SOFT_CAPTURE
	else:
		cur["port_state"] = PORT_SOFT_CAPTURE
	return cur


# ---------------------------------------------------------------- transfer simulation

static func transfer_eta_seconds(amount_kg: float, rate_tps: float, warp: float = 1.0) -> float:
	var speed_tps: float = rate_tps * maxf(0.1, warp)
	if amount_kg <= 0.0 or speed_tps <= 0.0:
		return 0.0
	return (amount_kg / 1000.0) / speed_tps


static func transfer_state(receiver_prop_kg: float, receiver_capacity_kg: float, donor_prop_kg: float, donor_reserve_kg: float, target_kg: float, rate_tps: float = 1.0, warp: float = 1.0, auto: bool = false, manual: bool = false, receiver_required_kg: float = 0.0) -> Dictionary:
	var recv: float = clampf(receiver_prop_kg, 0.0, maxf(0.0, receiver_capacity_kg))
	var cap: float = maxf(0.0, receiver_capacity_kg)
	var donor: float = maxf(0.0, donor_prop_kg)
	var reserve: float = clampf(donor_reserve_kg, 0.0, donor)
	var deliverable: float = maxf(0.0, donor - reserve)
	var target: float = clampf(maxf(0.0, target_kg), 0.0, deliverable)
	var headroom: float = maxf(0.0, cap - recv)
	var initial_vent: float = maxf(0.0, target - headroom)
	var effective_target: float = minf(target, headroom)
	var mix: Dictionary = propellant_mix(recv)
	return {
		"receiver_total_kg": recv,
		"receiver_lox_kg": float(mix.lox_kg),
		"receiver_ch4_kg": float(mix.ch4_kg),
		"receiver_capacity_kg": cap,
		"receiver_required_kg": maxf(0.0, receiver_required_kg),
		"donor_total_kg": donor,
		"donor_reserve_kg": reserve,
		"donor_deliverable_kg": deliverable,
		"target_kg": effective_target,
		"remaining_kg": effective_target,
		"transferred_kg": 0.0,
		"lox_transferred_kg": 0.0,
		"ch4_transferred_kg": 0.0,
		"vented_kg": initial_vent,
		"rate_tps": rate_tps,
		"rate_scale": 1.0,
		"warp": warp,
		"auto": auto,
		"manual": manual,
		"pump_held_s": 0.0,
		"leak_active": false,
		"leak_loss_kg": 0.0,
		"eta_s": transfer_eta_seconds(effective_target, rate_tps, warp),
		"running": false,
		"done": effective_target <= 1e-6,
		"stopped_reason": "target" if effective_target <= 1e-6 else "",
	}


static func transfer_log_line(tanker_index: int, amount_kg: float, lox: float, ch4: float, reserve_kg: float) -> String:
	return "T-%02d transferred %.1f t (%.1f LOX + %.1f CH4); reserve %.1f t" % [
		tanker_index, amount_kg / 1000.0, lox / 1000.0, ch4 / 1000.0, reserve_kg / 1000.0,
	]


static func transfer_step(state: Dictionary, dt_s: float, pump_rate_override: float = -1.0) -> Dictionary:
	var cur: Dictionary = state.duplicate(true)
	if bool(cur.get("done", false)):
		return cur
	var cap: float = float(cur.get("receiver_capacity_kg", 0.0))
	var recv: float = float(cur.get("receiver_total_kg", 0.0))
	var donor: float = float(cur.get("donor_total_kg", 0.0))
	var reserve: float = float(cur.get("donor_reserve_kg", 0.0))
	var target: float = float(cur.get("target_kg", 0.0))
	var transferred: float = float(cur.get("transferred_kg", 0.0))
	var remaining: float = maxf(0.0, target - transferred)
	var rate: float = float(cur.get("rate_tps", 1.0))
	if pump_rate_override > 0.0:
		rate = pump_rate_override
		cur["rate_tps"] = rate
	var scale: float = float(cur.get("rate_scale", 1.0))
	var warp: float = maxf(0.1, float(cur.get("warp", 1.0)))
	var speed_kg_s: float = rate * scale * warp * 1000.0
	var want: float = speed_kg_s * maxf(0.0, dt_s)
	if bool(cur.get("manual", false)) and absf(rate - 2.0) < 1e-9 and dt_s > 0.0:
		cur["pump_held_s"] = float(cur.get("pump_held_s", 0.0)) + dt_s
	var deliverable_left: float = maxf(0.0, donor - reserve)
	var headroom: float = maxf(0.0, cap - recv)
	var amt: float = minf(want, minf(remaining, minf(deliverable_left, headroom)))
	if amt > 0.0:
		recv += amt
		donor -= amt
		transferred += amt
		var dl: float = amt * LOX_FRAC
		var dc: float = amt * CH4_FRAC
		cur["receiver_total_kg"] = recv
		cur["receiver_lox_kg"] = float(cur.get("receiver_lox_kg", 0.0)) + dl
		cur["receiver_ch4_kg"] = float(cur.get("receiver_ch4_kg", 0.0)) + dc
		cur["donor_total_kg"] = donor
		cur["donor_deliverable_kg"] = maxf(0.0, donor - reserve)
		cur["transferred_kg"] = transferred
		cur["lox_transferred_kg"] = float(cur.get("lox_transferred_kg", 0.0)) + dl
		cur["ch4_transferred_kg"] = float(cur.get("ch4_transferred_kg", 0.0)) + dc
	remaining = maxf(0.0, target - transferred)
	cur["remaining_kg"] = remaining
	cur["eta_s"] = transfer_eta_seconds(remaining, rate, warp)
	deliverable_left = maxf(0.0, donor - reserve)
	headroom = maxf(0.0, cap - recv)
	if remaining <= 1e-6:
		cur["done"] = true
		cur["running"] = false
		cur["stopped_reason"] = "target"
	elif donor <= reserve + 1e-6 or deliverable_left <= 1e-6:
		# Never take the donor below its RocketMath reserve.
		cur["done"] = true
		cur["running"] = false
		cur["stopped_reason"] = "donor_reserve"
	elif headroom <= 1e-6:
		# Never overfill: vent the excess that cannot fit.
		cur["vented_kg"] = float(cur.get("vented_kg", 0.0)) + remaining
		cur["remaining_kg"] = 0.0
		cur["done"] = true
		cur["running"] = false
		cur["stopped_reason"] = "vented_excess"
	return cur


static func run_transfer(receiver_prop_kg: float, receiver_capacity_kg: float, donor_prop_kg: float, donor_reserve_kg: float, target_kg: float, rate_tps: float = 1.0, warp: float = 1.0, auto: bool = false, manual: bool = false, receiver_required_kg: float = 0.0, max_steps: int = 100000) -> Dictionary:
	var st: Dictionary = transfer_state(receiver_prop_kg, receiver_capacity_kg, donor_prop_kg, donor_reserve_kg, target_kg, rate_tps, warp, auto, manual, receiver_required_kg)
	if bool(st.get("done", false)):
		return st
	# Single exact step up to the target time (the pump stops at every gate).
	var speed_kg_s: float = maxf(0.1, float(st.rate_tps) * float(st.rate_scale) * float(st.warp) * 1000.0)
	for _i in max_steps:
		if bool(st.done):
			break
		var remaining: float = float(st.remaining_kg)
		var deliverable: float = maxf(0.0, float(st.donor_total_kg) - float(st.donor_reserve_kg))
		var headroom: float = maxf(0.0, float(st.receiver_capacity_kg) - float(st.receiver_total_kg))
		var need_kg: float = minf(remaining, minf(deliverable, headroom))
		if need_kg <= 1e-9:
			st = transfer_step(st, 0.0)
			break
		var dt: float = need_kg / speed_kg_s
		if dt <= 0.0:
			break
		st = transfer_step(st, dt)
	return st


static func apply_transfer_leak(state: Dictionary, loss_kg: float) -> Dictionary:
	var cur: Dictionary = state.duplicate(true)
	var loss: float = clampf(loss_kg, 0.0, maxf(0.0, float(cur.get("donor_deliverable_kg", 0.0))))
	if loss > 0.0:
		cur["donor_total_kg"] = maxf(float(cur.get("donor_reserve_kg", 0.0)), float(cur.get("donor_total_kg", 0.0)) - loss)
		cur["donor_deliverable_kg"] = maxf(0.0, float(cur.donor_total_kg) - float(cur.get("donor_reserve_kg", 0.0)))
		cur["target_kg"] = minf(float(cur.get("target_kg", 0.0)), float(cur.get("transferred_kg", 0.0)) + float(cur.donor_deliverable_kg))
		cur["remaining_kg"] = maxf(0.0, float(cur.target_kg) - float(cur.get("transferred_kg", 0.0)))
		cur["leak_active"] = true
		cur["leak_loss_kg"] = float(cur.get("leak_loss_kg", 0.0)) + loss
		cur["rate_scale"] = float(cur.get("rate_scale", 1.0)) * 0.5
		cur["eta_s"] = transfer_eta_seconds(float(cur.remaining_kg), float(cur.get("rate_tps", 1.0)) * float(cur.rate_scale), float(cur.get("warp", 1.0)))
	return cur


# ---------------------------------------------------------------- seeded rolls

static func seeded_unit(seed_value: int, index: int) -> float:
	var x: int = (int(seed_value) * 1664525 + int(index) * 1013904223 + 12345) & 0x7fffffff
	x = (x ^ (x >> 15)) & 0x7fffffff
	x = (x * 2246822519 + 3266489917) & 0x7fffffff
	x = (x ^ (x >> 13)) & 0x7fffffff
	x = (x * 3266489917 + 668265263) & 0x7fffffff
	x = (x ^ (x >> 16)) & 0x7fffffff
	return float(x) / 2147483648.0


static func launch_failure_rate(spacing_days: float = TANKER_SPACING_DAYS) -> float:
	return TANKER_LAUNCH_FAIL_RATE_FAST if spacing_days < TANKER_SPACING_DAYS - 1e-6 else TANKER_LAUNCH_FAIL_RATE


static func transfer_failure_rate(manual: bool = false, pump_rate_tps: float = 1.0, held_s: float = 0.0) -> float:
	if manual and pump_rate_tps >= 2.0 - 1e-9 and held_s > MANUAL_2T_HOLD_S:
		return TRANSFER_FAIL_RATE_MANUAL
	return TRANSFER_FAIL_RATE


static func roll_launch_failure(seed_value: int, flight_index: int, spacing_days: float = TANKER_SPACING_DAYS) -> bool:
	return seeded_unit(seed_value, int(flight_index) * 17 + 3) < launch_failure_rate(spacing_days)


static func launch_failure_rolls(seed_value: int, count: int, spacing_days: float = TANKER_SPACING_DAYS) -> Array:
	var out: Array = []
	for i in count:
		out.append(roll_launch_failure(seed_value, i, spacing_days))
	return out


static func launch_failure_count(seed_value: int, count: int, spacing_days: float = TANKER_SPACING_DAYS) -> int:
	var n := 0
	for b in launch_failure_rolls(seed_value, count, spacing_days):
		if bool(b):
			n += 1
	return n


static func roll_transfer_failure(seed_value: int, transfer_index: int, manual: bool = false, pump_rate_tps: float = 1.0, held_s: float = 0.0) -> bool:
	return seeded_unit(seed_value, int(transfer_index) * 29 + 11) < transfer_failure_rate(manual, pump_rate_tps, held_s)


static func transfer_failure_rolls(seed_value: int, count: int, manual: bool = false, pump_rate_tps: float = 1.0, held_s: float = 0.0) -> Array:
	var out: Array = []
	for i in count:
		out.append(roll_transfer_failure(seed_value, i, manual, pump_rate_tps, held_s))
	return out


static func transfer_failure_count(seed_value: int, count: int, manual: bool = false, pump_rate_tps: float = 1.0, held_s: float = 0.0) -> int:
	var n := 0
	for b in transfer_failure_rolls(seed_value, count, manual, pump_rate_tps, held_s):
		if bool(b):
			n += 1
	return n


static func transfer_leak_loss_kg(seed_value: int, transfer_index: int) -> float:
	var u: float = seeded_unit(int(seed_value) ^ 0x5A17, int(transfer_index) * 31 + 7)
	return clampf(5000.0 + floorf(u * 15001.0), 5000.0, 20000.0)


static func roll_transfer_failure_detail(seed_value: int, transfer_index: int, manual: bool = false, pump_rate_tps: float = 1.0, held_s: float = 0.0) -> Dictionary:
	var failed: bool = roll_transfer_failure(seed_value, transfer_index, manual, pump_rate_tps, held_s)
	var kind_u: float = seeded_unit(int(seed_value) ^ 0xA5F1, int(transfer_index) * 37 + 5)
	var kind := "Leak" if kind_u < 0.5 else "Freeze"
	return {
		"failed": failed,
		"kind": kind if failed else "",
		"loss_kg": transfer_leak_loss_kg(seed_value, transfer_index) if failed else 0.0,
		"rate_multiplier": 0.5 if failed else 1.0,
		"rate": transfer_failure_rate(manual, pump_rate_tps, held_s),
	}


# ---------------------------------------------------------------- warp rules

static func warp_ladder() -> Array:
	return WARP_LADDER.duplicate()


static func warp_is_valid_step(multiplier: float) -> bool:
	for v in WARP_LADDER:
		if absf(float(v) - multiplier) <= 1e-6 * maxf(1.0, absf(multiplier)):
			return true
	return false


static func warp_allowed(multiplier: float, ctx: Dictionary = {}) -> bool:
	if not warp_is_valid_step(multiplier):
		return false
	if multiplier <= 1.0 + 1e-9:
		return true
	var phase := str(ctx.get("phase", "")).strip_edges().to_lower()
	if bool(ctx.get("docking", false)) or bool(ctx.get("entry", false)):
		return false
	if phase == "docking" or phase == "entry":
		return false
	var landing: bool = bool(ctx.get("landing", false)) or phase == "landing"
	if landing:
		var alt: float = float(ctx.get("altitude_m", 0.0))
		if alt < NO_WARP_ALT_M:
			return false
	if phase == "burn" or bool(ctx.get("thrusting", false)):
		return multiplier <= BURN_MAX_WARP + 1e-9
	return true


static func warp_step(current: float, direction: int, ctx: Dictionary = {}) -> float:
	var steps: Array = WARP_LADDER
	var idx := 0
	var best := INF
	for i in steps.size():
		var d: float = absf(float(steps[i]) - current)
		if d < best:
			best = d
			idx = i
	var dir: int = 1 if direction >= 0 else -1
	var i2: int = idx
	for _k in steps.size():
		if warp_allowed(float(steps[i2]), ctx):
			return float(steps[i2])
		i2 = clampi(i2 + dir, 0, steps.size() - 1)
		if i2 == 0 or i2 == steps.size() - 1:
			if warp_allowed(float(steps[i2]), ctx):
				return float(steps[i2])
			break
	return 1.0


static func warp_auto_stop_time(next_event_time_s: float, now_s: float = 0.0) -> float:
	return maxf(now_s, next_event_time_s - EVENT_STOP_LEAD_S)


static func skip_to_next_event_hours(now_s: float, next_event_time_s: float) -> float:
	return maxf(0.0, next_event_time_s - now_s) / 3600.0


# ---------------------------------------------------------------- arrival cards / copy

static func arrival_card_text(mission_or_id) -> String:
	var m: Dictionary = mission_or_id if mission_or_id is Dictionary else get_mission(str(mission_or_id))
	if m.is_empty():
		return "Unknown arrival"
	var text: String = "%s %s — %s. Arrival resolved on rails." % [str(m.get("label", "")), str(m.get("name", "")), str(m.get("arrival_mode", ""))]
	if bool(m.get("titan_lander", false)):
		text += " Uncrewed Titan lander beat included."
	if bool(m.get("extrapolation", false)):
		text = "%s · %s" % [SIMULATION_EXTRAPOLATION, text]
	return text


static func arrival_flown(mission_or_id) -> bool:
	return false


static func arrival_on_rails(mission_or_id) -> bool:
	return true


static func mission_list_line(mission_view_dict: Dictionary) -> String:
	var m: Dictionary = mission_view_dict
	var line := "%s %s · %s · dv %.0f m/s · transit %.0f d · window %.0f d · %s" % [
		str(m.get("label", "")), str(m.get("name", "")), str(m.get("mission_class", "")),
		float(m.get("dv_budget", 0.0)), float(m.get("transit_days", 0.0)), float(m.get("window_days", 0.0)),
		str(m.get("realism_tag", "Mission profile")),
	]
	if not bool(m.get("unlocked", true)):
		line += " · " + str(m.get("lock_reason", "Locked in full game"))
	return line


static func realism_tag_for(mission_or_id) -> String:
	var m: Dictionary = mission_or_id if mission_or_id is Dictionary else get_mission(str(mission_or_id))
	return str(m.get("realism_tag", "Mission profile"))
