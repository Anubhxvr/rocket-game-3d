class_name PartCatalog
extends RefCounted
## Rocket parts available in the hangar: engines, tanks, nose cones, fins and liveries.
## Locked combo-spec catalog (Round 33): 36 physical parts + 4 non-default liveries.
## The default finish (stainless, livery_index 0) is kept as a 41st alias row and
## is not counted as one of the 40 design IDs. Masses in kg, thrust in N, Isp in s.

const CATEGORIES: Array[String] = [
	"booster_engine",
	"booster_tank",
	"ship_engine",
	"ship_tank",
	"nose",
	"fins",
	"livery",
]

const DEFAULT_LIVERY_ALIAS := "stainless"
const DEFAULT_LIVERY_INDEX := 0

const PARTS := {
	"booster_engine": [
		{
			"id": "raptor_cluster",
			"name": "Raptor Cluster 18",
			"category": "booster_engine",
			"description": "Standard sea-level booster cluster. Reliable thrust and balanced fuel burn.",
			"mass_kg": 12000.0,
			"color": Color(0.2, 0.2, 0.22),
			"thrust_n": 18000000.0,
			"isp_s": 330.0,
			"length_m": 2.0,
		},
		{
			"id": "kestrel_light",
			"name": "Kestrel Light 9",
			"category": "booster_engine",
			"description": "Small, light engine for hop missions and low-gravity worlds.",
			"mass_kg": 6500.0,
			"color": Color(0.28, 0.3, 0.33),
			"thrust_n": 9000000.0,
			"isp_s": 325.0,
			"length_m": 1.6,
		},
		{
			"id": "merlin_heavy",
			"name": "Merlin Heavy 24",
			"category": "booster_engine",
			"description": "Mid-size workhorse with more thrust than the standard cluster.",
			"mass_kg": 16000.0,
			"color": Color(0.24, 0.2, 0.16),
			"thrust_n": 24000000.0,
			"isp_s": 328.0,
			"length_m": 2.2,
		},
		{
			"id": "titan_cluster",
			"name": "Titan Cluster 46",
			"category": "booster_engine",
			"description": "Heavy-lift cluster for big tanks and interplanetary stacks.",
			"mass_kg": 31000.0,
			"color": Color(0.16, 0.17, 0.2),
			"thrust_n": 46000000.0,
			"isp_s": 335.0,
			"length_m": 2.6,
		},
		{
			"id": "jupiter_array",
			"name": "Jupiter Array 58",
			"category": "booster_engine",
			"description": "Extreme-thrust engine array built for crushing gravity wells.",
			"mass_kg": 40000.0,
			"color": Color(0.3, 0.24, 0.12),
			"thrust_n": 58000000.0,
			"isp_s": 340.0,
			"length_m": 3.0,
		},
		{
			"id": "helios_throttle_30",
			"name": "Helios Throttle 30",
			"category": "booster_engine",
			"description": "Deep-throttling heavy booster. Can throttle down to 1.5% for soft booster recovery.",
			"mass_kg": 25000.0,
			"color": Color(0.3, 0.26, 0.2),
			"thrust_n": 34000000.0,
			"isp_sl_s": 336.0,
			"isp_vac_s": 348.0,
			"isp_s": 348.0,
			"throttle_min": 0.015,
			"throttle_max": 1.0,
			"length_m": 2.8,
		},
		{
			"id": "sparrow_5",
			"name": "Sparrow 5",
			"category": "booster_engine",
			"description": "Tiny, light booster engine for small stacks and low-gravity worlds.",
			"mass_kg": 3200.0,
			"color": Color(0.3, 0.32, 0.35),
			"thrust_n": 5500000.0,
			"isp_sl_s": 318.0,
			"isp_vac_s": 325.0,
			"isp_s": 325.0,
			"throttle_min": 0.03,
			"throttle_max": 1.0,
			"length_m": 1.3,
		},
		{
			"id": "hoplite_14",
			"name": "Hoplite 14",
			"category": "booster_engine",
			"description": "Mid-weight shield of thrust. Good balance between Merlin and Titan.",
			"mass_kg": 9000.0,
			"color": Color(0.25, 0.22, 0.19),
			"thrust_n": 14000000.0,
			"isp_sl_s": 333.0,
			"isp_vac_s": 341.0,
			"isp_s": 341.0,
			"throttle_min": 0.03,
			"throttle_max": 1.0,
			"length_m": 1.9,
		},
	],
	"booster_tank": [
		{
			"id": "scout_400",
			"name": "Scout Booster Tank",
			"category": "booster_tank",
			"description": "Light 400 t tank for short hops and low-gravity missions.",
			"mass_kg": 28000.0,
			"color": Color(0.88, 0.9, 0.92),
			"propellant_kg": 400000.0,
			"length_m": 32.0,
			"radius_m": 4.5,
		},
		{
			"id": "standard_850",
			"name": "Standard Booster Tank",
			"category": "booster_tank",
			"description": "850 t stainless tank. The baseline first-stage propellant load.",
			"mass_kg": 60000.0,
			"color": Color(0.86, 0.88, 0.9),
			"propellant_kg": 850000.0,
			"length_m": 68.0,
			"radius_m": 4.5,
		},
		{
			"id": "heavy_1300",
			"name": "Heavy Booster Tank",
			"category": "booster_tank",
			"description": "1300 t stretched tank for long burns and heavier upper stages.",
			"mass_kg": 91000.0,
			"color": Color(0.8, 0.83, 0.87),
			"propellant_kg": 1300000.0,
			"length_m": 86.0,
			"radius_m": 4.5,
		},
		{
			"id": "orbital_1800",
			"name": "Orbital Booster Tank",
			"category": "booster_tank",
			"description": "2100 t stretched tank for high-speed orbital-class ascents. Long burn time for late staging.",
			"mass_kg": 147000.0,
			"color": Color(0.78, 0.82, 0.86),
			"propellant_kg": 2100000.0,
			"length_m": 112.0,
			"radius_m": 4.5,
		},
		{
			"id": "mega_1800",
			"name": "Mega Booster Tank",
			"category": "booster_tank",
			"description": "1800 t monster tank. Needs a very strong engine to lift.",
			"mass_kg": 126000.0,
			"color": Color(0.74, 0.78, 0.82),
			"propellant_kg": 1800000.0,
			"length_m": 104.0,
			"radius_m": 4.5,
		},
	],
	"ship_engine": [
		{
			"id": "vector_3",
			"name": "Vector Three",
			"category": "ship_engine",
			"description": "Standard upper-stage engine. Good balance of thrust and efficiency.",
			"mass_kg": 8000.0,
			"color": Color(0.14, 0.15, 0.16),
			"thrust_n": 13000000.0,
			"isp_s": 345.0,
			"length_m": 2.0,
		},
		{
			"id": "mini_vac",
			"name": "Mini Vacuum",
			"category": "ship_engine",
			"description": "Small and very efficient. Best for light upper stages.",
			"mass_kg": 4000.0,
			"color": Color(0.2, 0.22, 0.26),
			"thrust_n": 6500000.0,
			"isp_s": 365.0,
			"length_m": 1.8,
		},
		{
			"id": "vacuum_9",
			"name": "Vacuum Nine",
			"category": "ship_engine",
			"description": "High-efficiency vacuum cluster. Lower thrust on the pad, strong in space.",
			"mass_kg": 13000.0,
			"color": Color(0.18, 0.2, 0.24),
			"thrust_n": 20000000.0,
			"isp_s": 380.0,
			"length_m": 2.4,
		},
		{
			"id": "titan_ship",
			"name": "Titan Ship Engine",
			"category": "ship_engine",
			"description": "Large upper-stage engine for heavy landers on high-gravity worlds.",
			"mass_kg": 19000.0,
			"color": Color(0.22, 0.17, 0.14),
			"thrust_n": 30000000.0,
			"isp_s": 355.0,
			"length_m": 2.6,
		},
		{
			"id": "aether_vacuum_7",
			"name": "Aether Vacuum 7",
			"category": "ship_engine",
			"description": "High-efficiency vacuum engine. Poor sea-level Isp, strong in space.",
			"mass_kg": 9800.0,
			"color": Color(0.18, 0.22, 0.28),
			"thrust_n": 7000000.0,
			"isp_sl_s": 200.0,
			"isp_vac_s": 386.0,
			"isp_s": 386.0,
			"throttle_min": 0.03,
			"throttle_max": 1.0,
			"length_m": 2.3,
		},
		{
			"id": "onyx_cluster_40",
			"name": "Onyx Cluster 40",
			"category": "ship_engine",
			"description": "Powerful upper-stage cluster for heavy landers and big payloads.",
			"mass_kg": 26000.0,
			"color": Color(0.12, 0.13, 0.15),
			"thrust_n": 40000000.0,
			"isp_sl_s": 328.0,
			"isp_vac_s": 350.0,
			"isp_s": 350.0,
			"throttle_min": 0.02,
			"throttle_max": 1.0,
			"length_m": 3.0,
		},
		{
			"id": "halcyon_tug_3",
			"name": "Halcyon Tug 3",
			"category": "ship_engine",
			"description": "Efficient tug engine with very low minimum throttle for gentle docking burns.",
			"mass_kg": 7200.0,
			"color": Color(0.2, 0.24, 0.3),
			"thrust_n": 3400000.0,
			"isp_sl_s": 250.0,
			"isp_vac_s": 395.0,
			"isp_s": 395.0,
			"throttle_min": 0.01,
			"throttle_max": 1.0,
			"length_m": 3.6,
		},
	],
	"ship_tank": [
		{
			"id": "short_150",
			"name": "Short Ship Tank",
			"category": "ship_tank",
			"description": "Compact 150 t tank for light scouts and lunar hops.",
			"mass_kg": 6000.0,
			"color": Color(0.9, 0.92, 0.94),
			"propellant_kg": 150000.0,
			"length_m": 18.0,
			"radius_m": 4.5,
		},
		{
			"id": "standard_300",
			"name": "Standard Ship Tank",
			"category": "ship_tank",
			"description": "300 t upper-stage tank. The baseline Starship propellant load.",
			"mass_kg": 12000.0,
			"color": Color(0.88, 0.9, 0.92),
			"propellant_kg": 300000.0,
			"length_m": 30.0,
			"radius_m": 4.5,
		},
		{
			"id": "long_600",
			"name": "Long Ship Tank",
			"category": "ship_tank",
			"description": "600 t extended tank for long interplanetary descents.",
			"mass_kg": 24000.0,
			"color": Color(0.82, 0.86, 0.9),
			"propellant_kg": 600000.0,
			"length_m": 46.0,
			"radius_m": 4.5,
		},
		{
			"id": "xl_1000",
			"name": "XL Ship Tank",
			"category": "ship_tank",
			"description": "1000 t tank for the biggest stacks and heaviest payloads.",
			"mass_kg": 40000.0,
			"color": Color(0.76, 0.8, 0.85),
			"propellant_kg": 1000000.0,
			"length_m": 62.0,
			"radius_m": 4.5,
		},
		{
			"id": "micro_ship_tank",
			"name": "Micro Ship Tank",
			"category": "ship_tank",
			"description": "Very light 90 t upper-stage tank for tiny tugs and landers.",
			"mass_kg": 3200.0,
			"color": Color(0.86, 0.88, 0.92),
			"propellant_kg": 90000.0,
			"length_m": 12.0,
			"radius_m": 3.2,
		},
		{
			"id": "wide_lander_850",
			"name": "Wide Lander 850",
			"category": "ship_tank",
			"description": "Wide 850 t lander tank with extra heat-shield area for slower atmospheric entry.",
			"mass_kg": 34000.0,
			"color": Color(0.8, 0.84, 0.9),
			"propellant_kg": 850000.0,
			"length_m": 28.0,
			"radius_m": 6.0,
			"descent_area_factor": 1.20,
		},
	],
	"nose": [
		{
			"id": "starship_nose",
			"name": "Starship Nose Cone",
			"category": "nose",
			"description": "Tapered stainless nose. Light and aerodynamic.",
			"mass_kg": 5000.0,
			"color": Color(0.86, 0.88, 0.9),
			"length_m": 18.0,
		},
		{
			"id": "needle_nose",
			"name": "Needle Nose",
			"category": "nose",
			"description": "Longer, lighter needle tip. Saves mass at the top of the stack.",
			"mass_kg": 3000.0,
			"color": Color(0.9, 0.92, 0.95),
			"length_m": 24.0,
		},
		{
			"id": "cargo_blunt",
			"name": "Cargo Blunt Cap",
			"category": "nose",
			"description": "Short, heavy fairing for cargo missions. More mass, less height.",
			"mass_kg": 9000.0,
			"color": Color(0.72, 0.75, 0.78),
			"length_m": 10.0,
		},
		{
			"id": "orbital_cap",
			"name": "Orbital Cap",
			"category": "nose",
			"description": "Mid-size nose with extra shielding for re-entry.",
			"mass_kg": 6000.0,
			"color": Color(0.8, 0.84, 0.88),
			"length_m": 14.0,
		},
		{
			"id": "aeroshell_nose",
			"name": "Aeroshell Nose",
			"category": "nose",
			"description": "Blunt re-entry aeroshell that adds drag area for atmospheric landings.",
			"mass_kg": 7000.0,
			"color": Color(0.76, 0.78, 0.82),
			"length_m": 12.0,
			"descent_area_factor": 1.15,
		},
	],
	"fins": [
		{
			"id": "grid_fins",
			"name": "Grid Fins",
			"category": "fins",
			"description": "Standard grid fins and flaps. Proven control during recovery.",
			"mass_kg": 3000.0,
			"color": Color(0.18, 0.2, 0.22),
			"length_m": 4.0,
		},
		{
			"id": "delta_fins",
			"name": "Delta Fins",
			"category": "fins",
			"description": "Light aerodynamic fins. Lower mass, slightly less surface area.",
			"mass_kg": 1800.0,
			"color": Color(0.24, 0.26, 0.3),
			"length_m": 3.0,
		},
		{
			"id": "heavy_fins",
			"name": "Heavy Control Surfaces",
			"category": "fins",
			"description": "Big reinforced fins for heavy stacks and high dynamic pressure.",
			"mass_kg": 5200.0,
			"color": Color(0.14, 0.15, 0.18),
			"length_m": 5.0,
		},
		{
			"id": "stub_fins",
			"name": "Stub Fins",
			"category": "fins",
			"description": "Tiny fins for mass-critical light rockets.",
			"mass_kg": 1200.0,
			"color": Color(0.28, 0.3, 0.34),
			"length_m": 2.0,
		},
		{
			"id": "aero_fin_set",
			"name": "Aero Fin Set",
			"category": "fins",
			"description": "Large aerodynamic fins with extra area for atmospheric descent.",
			"mass_kg": 3600.0,
			"color": Color(0.2, 0.22, 0.26),
			"length_m": 4.2,
			"descent_area_factor": 1.10,
		},
	],
	"livery": [
		{
			"id": "stainless",
			"name": "Classic Stainless",
			"category": "livery",
			"description": "Default finish: bright stainless steel with a dark heat shield.",
			"mass_kg": 0.0,
			"color": Color(0.86, 0.88, 0.9),
			"primary_color": Color(0.86, 0.88, 0.9),
			"secondary_color": Color(0.1, 0.1, 0.12),
			"livery_index": 0,
			"default_finish": true,
		},
		{
			"id": "arctic_white",
			"name": "Arctic White",
			"category": "livery",
			"description": "Cold white hull with ice-blue trim.",
			"mass_kg": 0.0,
			"color": Color(0.92, 0.94, 0.96),
			"primary_color": Color(0.92, 0.94, 0.96),
			"secondary_color": Color(0.55, 0.64, 0.75),
			"livery_index": 1,
			"default_finish": false,
		},
		{
			"id": "midnight",
			"name": "Midnight",
			"category": "livery",
			"description": "Dark stealth paint for night flights.",
			"mass_kg": 0.0,
			"color": Color(0.12, 0.13, 0.17),
			"primary_color": Color(0.12, 0.13, 0.17),
			"secondary_color": Color(0.25, 0.3, 0.42),
			"livery_index": 2,
			"default_finish": false,
		},
		{
			"id": "solar_flare",
			"name": "Solar Flare",
			"category": "livery",
			"description": "Orange launch-vehicle paint with a charcoal heat shield.",
			"mass_kg": 0.0,
			"color": Color(0.95, 0.45, 0.12),
			"primary_color": Color(0.95, 0.45, 0.12),
			"secondary_color": Color(0.15, 0.12, 0.1),
			"livery_index": 3,
			"default_finish": false,
		},
		{
			"id": "gilded",
			"name": "Gilded Explorer",
			"category": "livery",
			"description": "Gold-tinted flagship finish for the grand tour.",
			"mass_kg": 0.0,
			"color": Color(0.85, 0.68, 0.28),
			"primary_color": Color(0.85, 0.68, 0.28),
			"secondary_color": Color(0.2, 0.15, 0.08),
			"livery_index": 4,
			"default_finish": false,
		},
	],
}

const DEFAULT_IDS := {
	"booster_engine": "raptor_cluster",
	"booster_tank": "standard_850",
	"ship_engine": "vector_3",
	"ship_tank": "standard_300",
	"nose": "starship_nose",
	"fins": "grid_fins",
	"livery": "stainless",
}


static func get_categories() -> Array:
	return CATEGORIES.duplicate()


static func get_parts(category: String) -> Array:
	if not PARTS.has(category):
		return []
	return (PARTS[category] as Array).duplicate(true)


static func get_part(category: String, id: String) -> Dictionary:
	if not PARTS.has(category):
		return {}
	for part in PARTS[category]:
		if str(part.get("id", "")) == id:
			return (part as Dictionary).duplicate(true)
	return {}


static func get_part_ids(category: String) -> Array:
	var ids: Array = []
	if not PARTS.has(category):
		return ids
	for part in PARTS[category]:
		ids.append(str(part.get("id", "")))
	return ids


static func get_default_id(category: String) -> String:
	return str(DEFAULT_IDS.get(category, ""))


static func get_total_row_count() -> int:
	var total := 0
	for category in CATEGORIES:
		total += (PARTS[category] as Array).size()
	return total


## 40 design IDs: 36 physical parts + 4 non-default liveries. The default
## stainless finish is an alias row (livery_index 0), not a design ID.
static func get_design_part_ids() -> Array:
	var ids: Array = []
	for category in CATEGORIES:
		for part in PARTS[category]:
			if category == "livery" and bool(part.get("default_finish", false)):
				continue
			ids.append(str(part.get("id", "")))
	return ids


static func get_livery_index(id: String) -> int:
	var part := get_part("livery", id)
	if part.is_empty():
		return DEFAULT_LIVERY_INDEX
	return int(part.get("livery_index", DEFAULT_LIVERY_INDEX))


static func get_livery_id_for_index(index: int) -> String:
	for part in PARTS["livery"]:
		if int(part.get("livery_index", -1)) == index:
			return str(part.get("id", DEFAULT_LIVERY_ALIAS))
	return DEFAULT_LIVERY_ALIAS
