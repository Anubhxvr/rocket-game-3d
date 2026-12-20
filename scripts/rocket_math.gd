class_name RocketMath
extends RefCounted
## Pure static flight-number formulas for Aether Space Program (combo-spec v2.0).
## One module owns every mass, TWR, delta-v, loss, orbit, landing, tanker and
## mission-feasibility number used by the builder, menu, missions and flight.

const PartCatalogScript = preload("res://scripts/part_catalog.gd")

const G0 := 9.80665
const RESERVE_FRAC := 0.05
const MARGIN := 1.05
const BOILOFF := 0.02
const MAX_TANKERS := 20
const K_GRAV_HOP := 0.70
const K_GRAV_ORBIT_BOOSTER := 0.35
const K_GRAV_ORBIT_SHIP := 0.25
const FRONTAL_CDA := 22.26
const SIDE_CDA := 585.0
const ORBIT_FACTOR := 1.18
const PAYLOAD_DEFAULT := 100000.0
const LAUNCH_PAYLOAD_DEFAULT := 0.0
const M_REF := 1000000.0
const T_BURN_REF := 153.0

const WORLD_IDS: Array[String] = [
	"mercury", "venus", "earth", "moon", "mars",
	"jupiter", "saturn", "uranus", "neptune",
]
const WORLD_G: Array[float] = [3.70, 8.87, 9.80665, 1.62, 3.71, 24.79, 10.44, 8.87, 11.15]
const WORLD_RADIUS: Array[float] = [
	2439700.0, 6051800.0, 6371000.0, 1737400.0, 3389500.0,
	69911000.0, 58232000.0, 25362000.0, 24622000.0,
]
const WORLD_DENSITY: Array[float] = [0.0, 6.5, 1.225, 0.0, 0.020, 0.16, 0.19, 0.42, 0.45]
const WORLD_REC_TWR: Array[float] = [1.25, 1.40, 1.20, 1.20, 1.25, 1.30, 1.25, 1.25, 1.25]
const WORLD_DRAG: Array[float] = [0.0, 911.7, 47.0, 0.0, 1.5, 140.5, 189.3, 123.3, 89.4]

const DEST_BUDGETS := {
	"moon": [3200.0, 4100.0, 5400.0],
	"venus": [3500.0, 6200.0, 4500.0],
	"mars": [3600.0, 5700.0, 6500.0],
	"mercury": [5500.0, 10500.0, 9500.0],
	"jupiter": [6300.0, 7900.0, 8300.0],
	"saturn": [7300.0, 9000.0, 9800.0],
	"uranus": [8000.0, 9900.0, 10500.0],
	"neptune": [8250.0, 10200.0, 10750.0],
}

const CODE_OK := 0
const CODE_UNKNOWN_PART := 1
const CODE_TWR_LAUNCH := 2
const CODE_LOW_TWR := 3
const CODE_SHIP_TWR := 4
const CODE_BOOSTER_DV := 5
const CODE_SHIP_DV := 6
const CODE_BOOSTER_LANDING := 7
const CODE_SHIP_LANDING := 8
const CODE_NO_LEO := 9
const CODE_NO_LEAVE := 10
const CODE_IMPRACTICAL := 11


static func world_index(world_id: String) -> int:
	return WORLD_IDS.find(world_id)


static func world_id(index: int) -> String:
	if index < 0 or index >= WORLD_IDS.size():
		return "earth"
	return WORLD_IDS[index]


static func world_g(index: int) -> float:
	return WORLD_G[clampi(index, 0, WORLD_G.size() - 1)]


static func world_radius(index: int) -> float:
	return WORLD_RADIUS[clampi(index, 0, WORLD_RADIUS.size() - 1)]


static func world_density(index: int) -> float:
	return WORLD_DENSITY[clampi(index, 0, WORLD_DENSITY.size() - 1)]


static func world_rec_twr(index: int) -> float:
	return WORLD_REC_TWR[clampi(index, 0, WORLD_REC_TWR.size() - 1)]


static func world_drag(index: int) -> float:
	return WORLD_DRAG[clampi(index, 0, WORLD_DRAG.size() - 1)]


static func has_atmo(index: int) -> bool:
	return world_density(index) > 0.01


static func dv_orbit(index: int) -> float:
	return ORBIT_FACTOR * sqrt(world_g(index) * world_radius(index))


static func part_isp_sl(part: Dictionary) -> float:
	return float(part.get("isp_sl_s", part.get("isp_s", 0.0)))


static func part_isp_vac(part: Dictionary) -> float:
	return float(part.get("isp_vac_s", part.get("isp_s", 0.0)))


static func part_throttle_min(part: Dictionary) -> float:
	return float(part.get("throttle_min", 0.03))


static func part_throttle_max(part: Dictionary) -> float:
	return float(part.get("throttle_max", 1.0))


static func combo_from_ids(ids: Array) -> Dictionary:
	if ids.size() < 6:
		return {"valid": false, "ids": ids}
	var be: Dictionary = PartCatalogScript.get_part("booster_engine", str(ids[0]))
	var bt: Dictionary = PartCatalogScript.get_part("booster_tank", str(ids[1]))
	var se: Dictionary = PartCatalogScript.get_part("ship_engine", str(ids[2]))
	var st: Dictionary = PartCatalogScript.get_part("ship_tank", str(ids[3]))
	var nose: Dictionary = PartCatalogScript.get_part("nose", str(ids[4]))
	var fins: Dictionary = PartCatalogScript.get_part("fins", str(ids[5]))
	if be.is_empty() or bt.is_empty() or se.is_empty() or st.is_empty() or nose.is_empty() or fins.is_empty():
		return {"valid": false, "ids": ids}
	var desc_factor: float = float(st.get("descent_area_factor", 1.0)) * float(nose.get("descent_area_factor", 1.0)) * float(fins.get("descent_area_factor", 1.0))
	return {
		"valid": true,
		"ids": [str(ids[0]), str(ids[1]), str(ids[2]), str(ids[3]), str(ids[4]), str(ids[5])],
		"m_db": float(bt.get("mass_kg", 0.0)) + float(be.get("mass_kg", 0.0)),
		"m_pb": float(bt.get("propellant_kg", 0.0)),
		"m_ds": float(st.get("mass_kg", 0.0)) + float(se.get("mass_kg", 0.0)) + float(nose.get("mass_kg", 0.0)) + float(fins.get("mass_kg", 0.0)),
		"m_ps": float(st.get("propellant_kg", 0.0)),
		"Tb": float(be.get("thrust_n", 0.0)),
		"Ib": part_isp_sl(be),
		"Ib_sl": part_isp_sl(be),
		"Ib_vac": part_isp_vac(be),
		"Ts": float(se.get("thrust_n", 0.0)),
		"Is": part_isp_vac(se),
		"Is_sl": part_isp_sl(se),
		"Is_vac": part_isp_vac(se),
		"booster_throttle_min": part_throttle_min(be),
		"booster_throttle_max": part_throttle_max(be),
		"ship_throttle_min": part_throttle_min(se),
		"ship_throttle_max": part_throttle_max(se),
		"descent_area_factor": desc_factor,
	}


static func combo_from_design(design) -> Dictionary:
	if design == null:
		return {"valid": false, "ids": []}
	return combo_from_ids([
		str(design.booster_engine_id), str(design.booster_tank_id),
		str(design.ship_engine_id), str(design.ship_tank_id),
		str(design.nose_id), str(design.fins_id),
	])


static func combo_ids_from_design(design) -> Array:
	if design == null:
		return []
	return [
		str(design.booster_engine_id), str(design.booster_tank_id),
		str(design.ship_engine_id), str(design.ship_tank_id),
		str(design.nose_id), str(design.fins_id),
	]


static func dv1_ideal(c: Dictionary, launch_payload: float = LAUNCH_PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var m0: float = float(c.m_db) + float(c.m_pb) + float(c.m_ds) + float(c.m_ps) + launch_payload
	var m1: float = m0 - (1.0 - RESERVE_FRAC) * float(c.m_pb)
	if m0 <= 0.0 or m1 <= 0.0 or m0 <= m1:
		return 0.0
	return float(c.Ib) * G0 * log(m0 / m1)


static func dv2_ideal(c: Dictionary, payload: float = PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var m0: float = float(c.m_ds) + float(c.m_ps) + payload
	var m1: float = float(c.m_ds) + RESERVE_FRAC * float(c.m_ps) + payload
	if m0 <= 0.0 or m1 <= 0.0 or m0 <= m1:
		return 0.0
	return float(c.Is) * G0 * log(m0 / m1)


static func burn_time(prop: float, isp: float, thrust: float) -> float:
	if thrust <= 0.0:
		return 0.0
	return (1.0 - RESERVE_FRAC) * prop * isp * G0 / thrust


static func drag_loss(c: Dictionary, world_idx: int, stage: int, payload: float = PAYLOAD_DEFAULT, launch_payload: float = LAUNCH_PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var drag_ref: float = world_drag(world_idx)
	if drag_ref <= 0.0:
		return 0.0
	if stage == 1:
		var m_wet: float = float(c.m_db) + float(c.m_pb) + float(c.m_ds) + float(c.m_ps) + launch_payload
		if m_wet <= 0.0:
			return 0.0
		var tb: float = burn_time(float(c.m_pb), float(c.Ib), float(c.Tb))
		return drag_ref * (M_REF / m_wet) * (tb / T_BURN_REF)
	var m_ship: float = float(c.m_ds) + float(c.m_ps) + payload
	if m_ship <= 0.0:
		return 0.0
	var tb2: float = burn_time(float(c.m_ps), float(c.Is), float(c.Ts))
	return 0.5 * drag_ref * (M_REF / m_ship) * (tb2 / T_BURN_REF)


static func twr_launch(c: Dictionary, world_idx: int, launch_payload: float = LAUNCH_PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var m_wet: float = float(c.m_db) + float(c.m_pb) + float(c.m_ds) + float(c.m_ps) + launch_payload
	if m_wet <= 0.0:
		return 0.0
	return float(c.Tb) / (m_wet * world_g(world_idx))


static func twr_ship_sep(c: Dictionary, world_idx: int, payload: float = PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var m: float = float(c.m_ds) + float(c.m_ps) + payload
	if m <= 0.0:
		return 0.0
	return float(c.Ts) / (m * world_g(world_idx))


static func twr_ship_land(c: Dictionary, world_idx: int, payload: float = PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var m: float = float(c.m_ds) + payload
	if m <= 0.0:
		return 0.0
	return float(c.Ts) / (m * world_g(world_idx))


static func hop_avail(c: Dictionary, world_idx: int, stage: int, payload: float = PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var g: float = world_g(world_idx)
	if stage == 1:
		var tb: float = burn_time(float(c.m_pb), float(c.Ib), float(c.Tb))
		return dv1_ideal(c) - g * tb * K_GRAV_HOP - drag_loss(c, world_idx, 1, payload)
	var tb2: float = burn_time(float(c.m_ps), float(c.Is), float(c.Ts))
	return dv2_ideal(c, payload) - g * tb2 * K_GRAV_HOP - drag_loss(c, world_idx, 2, payload)


static func orbit_avail(c: Dictionary, world_idx: int, stage: int, payload: float = PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var g: float = world_g(world_idx)
	if stage == 1:
		var tb: float = burn_time(float(c.m_pb), float(c.Ib), float(c.Tb))
		return dv1_ideal(c) - g * tb * K_GRAV_ORBIT_BOOSTER - drag_loss(c, world_idx, 1, payload)
	var tb2: float = burn_time(float(c.m_ps), float(c.Is), float(c.Ts))
	return dv2_ideal(c, payload) - g * tb2 * K_GRAV_ORBIT_SHIP - drag_loss(c, world_idx, 2, payload)


static func orbit_ok(c: Dictionary, world_idx: int, payload: float = 0.0, launch_payload: float = 0.0) -> bool:
	if not bool(c.get("valid", false)):
		return false
	if twr_launch(c, world_idx, launch_payload) < world_rec_twr(world_idx):
		return false
	if twr_ship_sep(c, world_idx, payload) < 1.05:
		return false
	var a1: float = orbit_avail(c, world_idx, 1, payload)
	var a2: float = orbit_avail(c, world_idx, 2, payload)
	if a1 <= 0.0 or a2 <= 0.0:
		return false
	return (a1 + a2) >= MARGIN * dv_orbit(world_idx)


static func orbit_ok_payload(c: Dictionary, world_idx: int, payload: float) -> bool:
	if not bool(c.get("valid", false)):
		return false
	var m_wet: float = float(c.m_db) + float(c.m_pb) + float(c.m_ds) + float(c.m_ps) + payload
	if m_wet <= 0.0:
		return false
	if float(c.Tb) / (m_wet * world_g(world_idx)) < world_rec_twr(world_idx):
		return false
	if twr_ship_sep(c, world_idx, payload) < 1.05:
		return false
	var dv1: float = float(c.Ib) * G0 * log(m_wet / (m_wet - (1.0 - RESERVE_FRAC) * float(c.m_pb)))
	var tb1: float = burn_time(float(c.m_pb), float(c.Ib), float(c.Tb))
	var drag1: float = world_drag(world_idx) * (M_REF / m_wet) * (tb1 / T_BURN_REF)
	var a1: float = dv1 - world_g(world_idx) * tb1 * K_GRAV_ORBIT_BOOSTER - drag1
	var a2: float = orbit_avail(c, world_idx, 2, payload)
	if a1 <= 0.0 or a2 <= 0.0:
		return false
	return (a1 + a2) >= MARGIN * dv_orbit(world_idx)


static func v_terminal(world_idx: int, mass: float, descent_area_factor: float = 1.0) -> float:
	var rho: float = world_density(world_idx)
	if rho <= 0.0:
		return 0.0
	return sqrt(2.0 * mass * world_g(world_idx) / (rho * SIDE_CDA * maxf(0.01, descent_area_factor)))


static func land_dv_ship(world_idx: int, apogee_m: float, mass: float, descent_area_factor: float = 1.0) -> float:
	if has_atmo(world_idx):
		return 1.2 * minf(sqrt(2.0 * world_g(world_idx) * apogee_m), v_terminal(world_idx, mass, descent_area_factor))
	return 1.2 * sqrt(2.0 * world_g(world_idx) * apogee_m)


static func return_dv_booster(world_idx: int, sep_alt_m: float) -> float:
	return 1.2 * sqrt(2.0 * world_g(world_idx) * sep_alt_m) * (0.35 if has_atmo(world_idx) else 1.0)


static func reserve_dv_booster(c: Dictionary) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var m0: float = float(c.m_db) + RESERVE_FRAC * float(c.m_pb)
	if float(c.m_db) <= 0.0 or m0 <= float(c.m_db):
		return 0.0
	return float(c.Ib) * G0 * log(m0 / float(c.m_db))


static func reserve_dv_ship(c: Dictionary, payload: float = PAYLOAD_DEFAULT) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var m0: float = float(c.m_ds) + RESERVE_FRAC * float(c.m_ps) + payload
	var m1: float = float(c.m_ds) + payload
	if m1 <= 0.0 or m0 <= m1:
		return 0.0
	return float(c.Is) * G0 * log(m0 / m1)


static func prop_left_leo(c: Dictionary) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var a1: float = orbit_avail(c, 2, 1, 0.0)
	var need: float = MARGIN * dv_orbit(2) - a1
	var m1: float = (float(c.m_ds) + float(c.m_ps)) * exp(-need / (float(c.Is) * G0))
	return maxf(0.0, m1 - float(c.m_ds))


static func tanker_delivered(c: Dictionary) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	var prop_left: float = prop_left_leo(c)
	var land: float = land_dv_ship(2, 100000.0, float(c.m_ds), float(c.get("descent_area_factor", 1.0)))
	var prop_ret: float = float(c.m_ds) * (exp(land / (float(c.Is) * G0)) - 1.0)
	return maxf(0.0, (prop_left - RESERVE_FRAC * float(c.m_ps) - prop_ret) * (1.0 - BOILOFF))


static func tankers_needed_raw(c: Dictionary) -> int:
	if not bool(c.get("valid", false)):
		return 255
	var deficit: float = maxf(0.0, float(c.m_ps) - prop_left_leo(c))
	if deficit <= 1.0:
		return 0
	var delivered: float = tanker_delivered(c)
	if delivered <= 1.0:
		return 255
	return int(ceil(deficit / delivered))


static func tankers_needed(c: Dictionary) -> int:
	if not bool(c.get("valid", false)):
		return 255
	if not orbit_ok(c, 2, 0.0, 0.0):
		return 255
	var n: int = tankers_needed_raw(c)
	if n > MAX_TANKERS:
		return 255
	return n


## Plug-in point for a separate tanker design (spec 5.3). Default tanker is the
## same ship combo; this signature accepts any tanker combo ids and payload 0.
static func tankers_needed_plugin(m_ps: float, prop_left_leo_crewed: float, tanker_combo_ids: Array, dv_budget: float) -> int:
	var tanker: Dictionary = combo_from_ids(tanker_combo_ids)
	if not bool(tanker.get("valid", false)):
		return 255
	if not orbit_ok(tanker, 2, 0.0, 0.0):
		return 255
	if dv2_ideal(tanker, 0.0) < MARGIN * dv_budget:
		return 255
	var deficit: float = maxf(0.0, m_ps - prop_left_leo_crewed)
	if deficit <= 1.0:
		return 0
	var delivered: float = tanker_delivered(tanker)
	if delivered <= 1.0:
		return 255
	var n: int = int(ceil(deficit / delivered))
	return 255 if n > MAX_TANKERS else n


static func max_payload_leo(c: Dictionary) -> float:
	if not bool(c.get("valid", false)):
		return 0.0
	if not orbit_ok_payload(c, 2, 0.0):
		return 0.0
	var lo: float = 0.0
	var hi: float = 200000.0
	for _i in 60:
		var mid: float = (lo + hi) * 0.5
		if orbit_ok_payload(c, 2, mid):
			lo = mid
		else:
			hi = mid
	return lo


static func deep_space_reachable(c: Dictionary, payload: float = PAYLOAD_DEFAULT) -> bool:
	if not bool(c.get("valid", false)):
		return false
	if not orbit_ok(c, 2, 0.0, 0.0):
		return false
	var n: int = tankers_needed(c)
	if n == 255:
		return false
	var dv_full: float = dv2_ideal(c, payload)
	for dest in DEST_BUDGETS.keys():
		var budgets: Array = DEST_BUDGETS[dest]
		for budget in budgets:
			if dv_full >= MARGIN * float(budget) and n <= MAX_TANKERS:
				return true
	return false


static func world_cap(c: Dictionary, world_idx: int) -> int:
	if not bool(c.get("valid", false)):
		return 0
	var twr: float = twr_launch(c, world_idx, 0.0)
	if twr < 1.0:
		return 0
	if twr < world_rec_twr(world_idx):
		return 1
	if twr_ship_land(c, world_idx, PAYLOAD_DEFAULT) < 1.0:
		return 2
	if not orbit_ok(c, world_idx, 0.0, 0.0):
		return 3
	if deep_space_reachable(c, PAYLOAD_DEFAULT):
		return 5
	return 4


static func evaluate_mission(ids: Array, mission_def: Dictionary) -> int:
	var c: Dictionary = combo_from_ids(ids)
	return evaluate_mission_combo(c, mission_def)


static func evaluate_mission_combo(c: Dictionary, mission_def: Dictionary) -> int:
	if not bool(c.get("valid", false)):
		return CODE_UNKNOWN_PART
	var world_id: String = str(mission_def.get("planet_id", "earth"))
	var wi: int = world_index(world_id)
	if wi < 0:
		return CODE_UNKNOWN_PART
	var payload: float = float(mission_def.get("payload_kg", PAYLOAD_DEFAULT))
	var launch_payload: float = float(mission_def.get("launch_payload_kg", LAUNCH_PAYLOAD_DEFAULT))
	var twr_min: float = float(mission_def.get("twr_min", world_rec_twr(wi)))
	if twr_launch(c, wi, launch_payload) < 1.0:
		return CODE_TWR_LAUNCH
	if twr_launch(c, wi, launch_payload) < twr_min:
		return CODE_LOW_TWR
	if twr_ship_land(c, wi, payload) < 1.0:
		return CODE_SHIP_TWR
	var profile: String = str(mission_def.get("profile", "hop"))
	if profile == "hop":
		if mission_def.has("booster_dv_min") and hop_avail(c, wi, 1, payload) < MARGIN * float(mission_def["booster_dv_min"]):
			return CODE_BOOSTER_DV
		if mission_def.has("ship_dv_min") and hop_avail(c, wi, 2, payload) < MARGIN * float(mission_def["ship_dv_min"]):
			return CODE_SHIP_DV
		if mission_def.has("landing_dv_booster") and reserve_dv_booster(c) < MARGIN * float(mission_def["landing_dv_booster"]):
			return CODE_BOOSTER_LANDING
		var land_ship: float = 0.0
		if mission_def.has("landing_dv_ship"):
			land_ship = float(mission_def["landing_dv_ship"])
		elif mission_def.has("landing_apogee_m"):
			land_ship = land_dv_ship(wi, float(mission_def["landing_apogee_m"]), float(c.m_ds) + payload, float(c.get("descent_area_factor", 1.0)))
		if land_ship > 0.0 and reserve_dv_ship(c, payload) < MARGIN * land_ship:
			return CODE_SHIP_LANDING
		return CODE_OK
	if profile == "orbit":
		var avail: float = orbit_avail(c, wi, 1, payload) + orbit_avail(c, wi, 2, payload)
		if avail < MARGIN * float(mission_def.get("dv_budget", dv_orbit(wi))):
			return CODE_NO_LEAVE
		return CODE_OK
	# deep_space
	if not orbit_ok(c, wi, 0.0, launch_payload):
		return CODE_NO_LEO
	var dv_full: float = dv2_ideal(c, payload)
	if dv_full < MARGIN * float(mission_def.get("dv_budget", 0.0)):
		return CODE_NO_LEAVE
	if wi == 2:
		if not orbit_ok(c, 2, 0.0, 0.0):
			return CODE_IMPRACTICAL
		var n: int = tankers_needed(c)
		if n == 255 or tanker_delivered(c) <= 1.0:
			return CODE_IMPRACTICAL
	return CODE_OK


## Round 9 live builder evaluation (one call, one source of numbers).
## Accepts a RocketDesign or a 6-id Array. Returns every number the builder
## shows; values come only from the existing RocketMath formulas so ComboTable
## and the flight path stay identical. Does not mutate state.
static func evaluate(design_or_ids, world_idx: int = 2, payload: float = PAYLOAD_DEFAULT) -> Dictionary:
	var ids: Array = []
	if design_or_ids is Array:
		ids = (design_or_ids as Array).duplicate()
	elif design_or_ids != null:
		ids = combo_ids_from_design(design_or_ids)
	var c: Dictionary = combo_from_ids(ids)
	var wi: int = clampi(world_idx, 0, WORLD_IDS.size() - 1)
	var valid: bool = bool(c.get("valid", false))
	var out := {
		"valid": valid,
		"ids": ids,
		"world_index": wi,
		"world_id": world_id(wi),
		"payload_kg": payload,
		"combo": c,
		"m_db": 0.0, "m_pb": 0.0, "m_ds": 0.0, "m_ps": 0.0,
		"dry_mass_kg": 0.0, "propellant_kg": 0.0, "wet_mass_kg": 0.0,
		"dry_booster_kg": 0.0, "dry_ship_kg": 0.0,
		"prop_booster_kg": 0.0, "prop_ship_kg": 0.0,
		"launch_thrust_n": 0.0, "ship_thrust_n": 0.0,
		"dv1_ideal": 0.0, "dv2_ideal": 0.0, "dv2_100t": 0.0, "dv2_0kg": 0.0,
		"total_ideal_payload": 0.0, "total_ideal_100t": 0.0, "total_ideal_0kg": 0.0,
		"twr_launch": 0.0, "twr_stage2": 0.0, "twr_ship_land": 0.0,
		"burn1_s": 0.0, "burn2_s": 0.0,
		"orbit_available": 0.0, "orbit_required": MARGIN * dv_orbit(wi),
		"orbit_ok": false, "world_cap": 0, "deep_space": false,
		"tankers_needed": 255, "tankers_needed_raw": 255,
		"tanker_delivered_kg": 0.0, "dv_after_full_refuel": 0.0,
	}
	if not valid:
		return out
	var m_db: float = float(c.m_db)
	var m_pb: float = float(c.m_pb)
	var m_ds: float = float(c.m_ds)
	var m_ps: float = float(c.m_ps)
	var dv1: float = dv1_ideal(c)
	var dv2_pay: float = dv2_ideal(c, payload)
	var dv2_100: float = dv2_ideal(c, PAYLOAD_DEFAULT)
	var dv2_0: float = dv2_ideal(c, 0.0)
	var burn1: float = burn_time(m_pb, float(c.Ib), float(c.Tb))
	var burn2: float = burn_time(m_ps, float(c.Is), float(c.Ts))
	var orbit_available: float = orbit_avail(c, wi, 1, payload) + orbit_avail(c, wi, 2, payload)
	var orbit_required: float = MARGIN * dv_orbit(wi)
	out["m_db"] = m_db
	out["m_pb"] = m_pb
	out["m_ds"] = m_ds
	out["m_ps"] = m_ps
	out["dry_booster_kg"] = m_db
	out["dry_ship_kg"] = m_ds
	out["prop_booster_kg"] = m_pb
	out["prop_ship_kg"] = m_ps
	out["dry_mass_kg"] = m_db + m_ds
	out["propellant_kg"] = m_pb + m_ps
	out["wet_mass_kg"] = m_db + m_pb + m_ds + m_ps
	out["launch_thrust_n"] = float(c.Tb)
	out["ship_thrust_n"] = float(c.Ts)
	out["dv1_ideal"] = dv1
	out["dv2_ideal"] = dv2_pay
	out["dv2_100t"] = dv2_100
	out["dv2_0kg"] = dv2_0
	out["total_ideal_payload"] = dv1 + dv2_pay
	out["total_ideal_100t"] = dv1 + dv2_100
	out["total_ideal_0kg"] = dv1 + dv2_0
	out["twr_launch"] = twr_launch(c, wi, 0.0)
	out["twr_stage2"] = twr_ship_sep(c, wi, payload)
	out["twr_ship_land"] = twr_ship_land(c, wi, payload)
	out["burn1_s"] = burn1
	out["burn2_s"] = burn2
	out["orbit_available"] = orbit_available
	out["orbit_required"] = orbit_required
	out["orbit_ok"] = orbit_ok(c, wi, 0.0, 0.0)
	out["world_cap"] = world_cap(c, wi)
	out["deep_space"] = deep_space_reachable(c, payload)
	out["tankers_needed"] = tankers_needed(c)
	out["tankers_needed_raw"] = tankers_needed_raw(c)
	out["tanker_delivered_kg"] = tanker_delivered(c)
	out["dv_after_full_refuel"] = dv2_ideal(c, payload)
	return out





static func validate_design(design, gravity: float) -> Array[String]:
	var warnings: Array[String] = []
	if design == null:
		warnings.append("No rocket design")
		return warnings
	var chosen := {
		"booster_engine": str(design.booster_engine_id),
		"booster_tank": str(design.booster_tank_id),
		"ship_engine": str(design.ship_engine_id),
		"ship_tank": str(design.ship_tank_id),
		"nose": str(design.nose_id),
		"fins": str(design.fins_id),
		"livery": str(design.livery_id),
	}
	for category in chosen:
		if PartCatalogScript.get_part(category, str(chosen[category])).is_empty():
			warnings.append("Unknown %s part: %s" % [category, str(chosen[category])])
	if gravity <= 0.0:
		warnings.append("Invalid gravity: %.2f m/s^2" % gravity)
		return warnings
	var c: Dictionary = combo_from_design(design)
	if not bool(c.get("valid", false)):
		return warnings
	var m_wet: float = float(c.m_db) + float(c.m_pb) + float(c.m_ds) + float(c.m_ps)
	var ratio: float = float(c.Tb) / (m_wet * gravity) if m_wet > 0.0 else 0.0
	if ratio < 1.0:
		warnings.append("Thrust-to-weight %.2f: cannot lift off (needs 1.00)" % ratio)
	elif ratio < 1.2:
		warnings.append("Low thrust-to-weight %.2f (below 1.20)" % ratio)
	return warnings
