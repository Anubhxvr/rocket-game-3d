class_name MissionDefs
extends RefCounted
## Generic MissionDef registry (combo-spec v2.0 section 3.4).
## 12 hop missions + 24 deep-space missions (8 destinations x flyby/orbit/surface)
## + leo_earth = 37 definitions. R5 orbit mission earth_orbit_01 stays in
## MissionCatalog and maps to the leo_earth definition.

const RocketMathScript = preload("res://scripts/rocket_math.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

const HOP_DEFS := [
	["earth_coastal_01", "earth", 65000.0, 30000.0, 900.0],
	["earth_express", "earth", 110000.0, 68000.0, 1650.0],
	["earth_heavy_haul", "earth", 70000.0, 34000.0, 1050.0],
	["moon_touchdown", "moon", 25000.0, 3000.0, 270.0],
	["moon_high_hop", "moon", 36000.0, 4000.0, 320.0],
	["mercury_dash", "mercury", 22000.0, 5000.0, 350.0],
	["venus_descent", "venus", 18000.0, 8000.0, 350.0],
	["mars_landing", "mars", 20000.0, 5000.0, 350.0],
	["saturn_rings", "saturn", 22000.0, 10000.0, 500.0],
	["uranus_ice", "uranus", 22000.0, 10000.0, 460.0],
	["neptune_deep", "neptune", 24000.0, 10000.0, 560.0],
	["jupiter_clouds", "jupiter", 8000.0, 6000.0, 350.0],
]

const DEEP_DESTS := ["moon", "venus", "mars", "mercury", "jupiter", "saturn", "uranus", "neptune"]
const DEEP_CLASSES := ["flyby", "orbit", "surface"]


static func get_defs() -> Array:
	var out: Array = []
	for row in HOP_DEFS:
		var mid: String = str(row[0])
		var world: String = str(row[1])
		var apogee: float = float(row[2])
		var sep_alt: float = float(row[3])
		var sep_speed: float = float(row[4])
		var wi: int = RocketMathScript.world_index(world)
		var g: float = RocketMathScript.world_g(wi)
		var v_sep_sq: float = sep_speed * sep_speed + 2.0 * g * sep_alt
		var booster_min: float = sqrt(v_sep_sq)
		var ship_min: float = maxf(0.0, sqrt(2.0 * g * apogee) - booster_min)
		out.append({
			"id": mid,
			"planet_id": world,
			"profile": "hop",
			"twr_min": RocketMathScript.world_rec_twr(wi),
			"payload_kg": 0.0,
			"launch_payload_kg": 0.0,
			"dv_budget": 0.0,
			"booster_dv_min": booster_min,
			"ship_dv_min": ship_min,
			"landing_dv_booster": RocketMathScript.return_dv_booster(wi, sep_alt),
			"landing_apogee_m": apogee,
			"landing_dv_ship_ref": RocketMathScript.land_dv_ship(wi, apogee, 28000.0),
		})
	for dest in DEEP_DESTS:
		var budgets: Array = RocketMathScript.DEST_BUDGETS[dest]
		for i in DEEP_CLASSES.size():
			var cls: String = DEEP_CLASSES[i]
			out.append({
				"id": "%s_%s" % [dest, cls],
				"planet_id": "earth",
				"profile": "deep_space",
				"twr_min": RocketMathScript.world_rec_twr(2),
				"payload_kg": RocketMathScript.PAYLOAD_DEFAULT,
				"launch_payload_kg": 0.0,
				"dv_budget": float(budgets[i]),
				"destination": dest,
				"mission_class": cls,
			})
	out.append({
		"id": "leo_earth",
		"planet_id": "earth",
		"profile": "orbit",
		"twr_min": RocketMathScript.world_rec_twr(2),
		"payload_kg": 0.0,
		"launch_payload_kg": 0.0,
		"dv_budget": RocketMathScript.dv_orbit(2),
	})
	return out


static func get_ids() -> Array:
	var ids: Array = []
	for d in get_defs():
		ids.append(str(d.id))
	return ids


static func get_def(id: String) -> Dictionary:
	for d in get_defs():
		if str(d.id) == id:
			return d.duplicate(true)
	return {}


static func evaluate(ids: Array, mission_def: Dictionary) -> int:
	return RocketMathScript.evaluate_mission(ids, mission_def)


static func evaluate_design(design, mission_def: Dictionary) -> int:
	return RocketMathScript.evaluate_mission(RocketMathScript.combo_ids_from_design(design), mission_def)


static func world_cap_text(code: int, world_idx: int, c: Dictionary, mission_name: String = "") -> String:
	var wname: String = str(PlanetCatalogScript.get_planet(RocketMathScript.world_id(world_idx)).get("name", "this world"))
	match code:
		0:
			return "Cannot take off on %s: TWR %.2f (needs ≥ 1.00)" % [wname, RocketMathScript.twr_launch(c, world_idx, 0.0)]
		1:
			return "Low TWR on %s: %.2f (recommended %.2f)" % [wname, RocketMathScript.twr_launch(c, world_idx, 0.0), RocketMathScript.world_rec_twr(world_idx)]
		2:
			return "Ship engine too weak for %s: landing TWR %.2f" % [wname, RocketMathScript.twr_ship_land(c, world_idx, RocketMathScript.PAYLOAD_DEFAULT)]
		3:
			return "Suborbital only on %s: cannot reach orbit" % wname
		4:
			return "Reaches orbit on %s, cannot leave" % wname
		5:
			var n: int = RocketMathScript.tankers_needed(c)
			if n == 0:
				return "Deep-space ready: no tankers needed"
			var label: String = mission_name if mission_name != "" else "deep space"
			return "Needs %d tankers for %s" % [n, label]
	return "Unknown capability"


static func reason_text(code: int, mission_def: Dictionary, design, c: Dictionary = {}) -> String:
	if c.is_empty():
		c = RocketMathScript.combo_from_design(design)
	var mid: String = str(mission_def.get("id", "mission"))
	var world: String = str(mission_def.get("planet_id", "earth"))
	var wi: int = RocketMathScript.world_index(world)
	var wname: String = str(PlanetCatalogScript.get_planet(world).get("name", world))
	match code:
		0:
			return "OK"
		1:
			return "Unknown part"
		2:
			return "Cannot take off on %s: TWR %.2f (needs ≥ 1.00)" % [wname, RocketMathScript.twr_launch(c, wi, float(mission_def.get("launch_payload_kg", 0.0)))]
		3:
			return "Low TWR on %s: %.2f (recommended %.2f)" % [wname, RocketMathScript.twr_launch(c, wi, float(mission_def.get("launch_payload_kg", 0.0))), float(mission_def.get("twr_min", RocketMathScript.world_rec_twr(wi)))]
		4:
			return "Ship engine too weak for %s: landing TWR %.2f" % [wname, RocketMathScript.twr_ship_land(c, wi, float(mission_def.get("payload_kg", RocketMathScript.PAYLOAD_DEFAULT)))]
		5:
			return "Booster delta-v too low for %s" % mid
		6:
			return "Ship delta-v too low for %s" % mid
		7:
			return "Booster landing reserve too low for %s" % mid
		8:
			return "Ship landing reserve too low for %s" % mid
		9:
			return "Cannot reach orbit for %s" % mid
		10:
			var dv: float = RocketMathScript.dv2_ideal(c, float(mission_def.get("payload_kg", RocketMathScript.PAYLOAD_DEFAULT)))
			return "Cannot reach %s: full tanks give %.0f m/s, need %.0f m/s" % [mid, dv, float(mission_def.get("dv_budget", 0.0))]
		11:
			var raw: int = RocketMathScript.tankers_needed_raw(c)
			if raw == 255:
				return "Cannot reach %s: needs more than 20 tankers" % mid
			return "Cannot reach %s: needs %d tankers (max 20)" % [mid, raw]
	return "Unknown mission result"
