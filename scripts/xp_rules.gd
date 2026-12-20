extends RefCounted
## Round 11B: single source for campaign XP and tech-tree node costs.
## 15 ladder steps give first-time XP only; 5 tiers hold exactly 40 design
## part nodes once each. Tiers 1-2 are the 15 trial-free parts and start
## unlocked. Tiers 3-5 are the 25 paid parts bought with XP.

const PartCatalogScript = preload("res://scripts/part_catalog.gd")

const TIER_COUNT := 5
const NODE_COUNT := 40
const STEP_COUNT := 15
const FREE_NODE_COUNT := 15
const PAID_NODE_COUNT := 25

## Tier definitions: five named tiers. Costs live beside each node so both XP
## tables (step XP and node cost) are in this file.
const TIER_DEFS := [
	{
		"tier": 1,
		"id": "first_flight",
		"name": "First Flight",
		"subtitle": "Starter parts for coastal hops, staging and first orbit.",
		"paid": false,
		"nodes": [
			{"id": "raptor_cluster", "cost": 0},
			{"id": "kestrel_light", "cost": 0},
			{"id": "scout_400", "cost": 0},
			{"id": "standard_850", "cost": 0},
			{"id": "vector_3", "cost": 0},
			{"id": "short_150", "cost": 0},
			{"id": "starship_nose", "cost": 0},
			{"id": "arctic_white", "cost": 0},
		],
	},
	{
		"tier": 2,
		"id": "orbital_class",
		"name": "Orbital Class",
		"subtitle": "The rest of the trial set: orbit-capable tanks, engines and fins.",
		"paid": false,
		"nodes": [
			{"id": "titan_cluster", "cost": 0},
			{"id": "orbital_1800", "cost": 0},
			{"id": "vacuum_9", "cost": 0},
			{"id": "standard_300", "cost": 0},
			{"id": "long_600", "cost": 0},
			{"id": "needle_nose", "cost": 0},
			{"id": "delta_fins", "cost": 0},
		],
	},
	{
		"tier": 3,
		"id": "heavy_lift",
		"name": "Heavy Lift",
		"subtitle": "More thrust and bigger tanks for heavy stacks.",
		"paid": true,
		"nodes": [
			{"id": "merlin_heavy", "cost": 300},
			{"id": "jupiter_array", "cost": 300},
			{"id": "heavy_1300", "cost": 300},
			{"id": "mega_1800", "cost": 300},
			{"id": "xl_1000", "cost": 300},
			{"id": "helios_throttle_30", "cost": 300},
			{"id": "sparrow_5", "cost": 300},
			{"id": "hoplite_14", "cost": 300},
			{"id": "onyx_cluster_40", "cost": 300},
			{"id": "wide_lander_850", "cost": 300},
		],
	},
	{
		"tier": 4,
		"id": "deep_space",
		"name": "Deep Space",
		"subtitle": "Vacuum engines, larger landers and mass-saving hardware.",
		"paid": true,
		"nodes": [
			{"id": "mini_vac", "cost": 400},
			{"id": "titan_ship", "cost": 400},
			{"id": "cargo_blunt", "cost": 400},
			{"id": "orbital_cap", "cost": 400},
			{"id": "stub_fins", "cost": 400},
			{"id": "aether_vacuum_7", "cost": 400},
			{"id": "halcyon_tug_3", "cost": 400},
			{"id": "micro_ship_tank", "cost": 400},
			{"id": "aeroshell_nose", "cost": 400},
		],
	},
	{
		"tier": 5,
		"id": "flagship_finish",
		"name": "Flagship Finish",
		"subtitle": "Control surfaces and finishes for the grand tour.",
		"paid": true,
		"nodes": [
			{"id": "grid_fins", "cost": 500},
			{"id": "heavy_fins", "cost": 500},
			{"id": "midnight", "cost": 500},
			{"id": "solar_flare", "cost": 500},
			{"id": "gilded", "cost": 500},
			{"id": "aero_fin_set", "cost": 500},
		],
	},
]

## Step XP table keyed by the 15 ladder mission ids (earth_* / moon_* / I01-I12).
## Sum = 12000. Paid node cost sum = 9600. 12000 / 9600 = 125%.
const STEP_XP := {
	"earth_coastal_01": 600,
	"earth_orbit_01": 650,
	"moon_touchdown": 750,
	"I01": 750,
	"I02": 750,
	"I03": 800,
	"I04": 800,
	"I05": 800,
	"I06": 800,
	"I07": 800,
	"I08": 800,
	"I09": 800,
	"I10": 900,
	"I11": 1000,
	"I12": 1000,
}

## Ladder order used for cumulative XP helpers.
const STEP_ORDER := [
	"earth_coastal_01", "earth_orbit_01", "moon_touchdown",
	"I01", "I02", "I03", "I04", "I05", "I06", "I07", "I08", "I09", "I10", "I11", "I12",
]

const FREE_NODE_IDS := [
	"raptor_cluster", "kestrel_light", "scout_400", "standard_850", "vector_3",
	"short_150", "starship_nose", "arctic_white",
	"titan_cluster", "orbital_1800", "vacuum_9", "standard_300", "long_600",
	"needle_nose", "delta_fins",
]

const PAID_NODE_IDS := [
	"merlin_heavy", "jupiter_array", "heavy_1300", "mega_1800", "xl_1000",
	"mini_vac", "titan_ship", "cargo_blunt", "orbital_cap", "stub_fins",
	"grid_fins", "heavy_fins", "midnight", "solar_flare", "gilded",
	"helios_throttle_30", "sparrow_5", "hoplite_14", "onyx_cluster_40", "wide_lander_850",
	"aether_vacuum_7", "halcyon_tug_3", "micro_ship_tank", "aeroshell_nose",
	"aero_fin_set",
]

static var _node_cache: Dictionary = {}
static var _tier_cache: Array = []


static func _ensure_cache() -> void:
	if not _node_cache.is_empty():
		return
	for tier_def in TIER_DEFS:
		var t: Dictionary = tier_def
		var tier_num := int(t.get("tier", 0))
		var tier_meta := {
			"tier": tier_num,
			"id": str(t.get("id", "")),
			"name": str(t.get("name", "")),
			"subtitle": str(t.get("subtitle", "")),
			"paid": bool(t.get("paid", tier_num >= 3)),
			"node_ids": [],
		}
		for raw_node in (t.get("nodes", []) as Array):
			var node_entry: Dictionary = raw_node
			var nid := str(node_entry.get("id", "")).strip_edges()
			if nid == "":
				continue
			(tier_meta["node_ids"] as Array).append(nid)
			var cat := ""
			var display := nid
			var desc := ""
			for category in PartCatalogScript.get_categories():
				var part := PartCatalogScript.get_part(str(category), nid)
				if not part.is_empty():
					cat = str(category)
					display = str(part.get("name", nid))
					desc = str(part.get("description", ""))
					break
			_node_cache[nid] = {
				"id": nid,
				"tier": tier_num,
				"tier_id": str(t.get("id", "")),
				"tier_name": str(t.get("name", "")),
				"paid": bool(t.get("paid", tier_num >= 3)),
				"cost": int(node_entry.get("cost", 0)),
				"name": display,
				"role": cat,
				"category": cat,
				"description": desc,
			}
		_tier_cache.append(tier_meta)


static func validate() -> Array:
	_ensure_cache()
	var issues: Array = []
	if TIER_DEFS.size() != TIER_COUNT:
		issues.append("expected %d tiers, got %d" % [TIER_COUNT, TIER_DEFS.size()])
	var seen: Dictionary = {}
	var design_ids: Array = PartCatalogScript.get_design_part_ids()
	for tier_def in TIER_DEFS:
		for raw_node in (tier_def.get("nodes", []) as Array):
			var nid := str((raw_node as Dictionary).get("id", ""))
			if nid == "":
				issues.append("empty node id")
				continue
			if seen.has(nid):
				issues.append("duplicate node: " + nid)
				continue
			seen[nid] = true
			if not design_ids.has(nid):
				issues.append("node is not a design part id: " + nid)
	if seen.size() != NODE_COUNT:
		issues.append("expected %d nodes, got %d" % [NODE_COUNT, seen.size()])
	if design_ids.size() != NODE_COUNT:
		issues.append("part catalog design id count is %d, expected %d" % [design_ids.size(), NODE_COUNT])
	for nid in design_ids:
		if not seen.has(str(nid)):
			issues.append("design part missing from tree: " + str(nid))
	for nid in seen.keys():
		if not design_ids.has(nid):
			issues.append("tree node not in part catalog: " + str(nid))
	if seen.has("stainless"):
		issues.append("stainless alias must not be a node")
	if FREE_NODE_IDS.size() != FREE_NODE_COUNT:
		issues.append("free node list count is not 15")
	if PAID_NODE_IDS.size() != PAID_NODE_COUNT:
		issues.append("paid node list count is not 25")
	for nid in FREE_NODE_IDS:
		if not seen.has(str(nid)):
			issues.append("free node missing from tiers: " + str(nid))
		elif is_paid_node(str(nid)):
			issues.append("free node placed in paid tier: " + str(nid))
	for nid in PAID_NODE_IDS:
		if not seen.has(str(nid)):
			issues.append("paid node missing from tiers: " + str(nid))
		elif not is_paid_node(str(nid)):
			issues.append("paid node placed in free tier: " + str(nid))
	if STEP_XP.size() != STEP_COUNT:
		issues.append("step XP table count is %d" % STEP_XP.size())
	for mid in STEP_ORDER:
		if not STEP_XP.has(str(mid)):
			issues.append("step XP missing: " + str(mid))
		elif int(STEP_XP[str(mid)]) <= 0:
			issues.append("step XP must be positive: " + str(mid))
	var paid_cost := paid_cost_total()
	var total_step := total_step_xp()
	if total_step * 100 < paid_cost * 125:
		issues.append("step XP total %d is below 125%% of paid node cost %d" % [total_step, paid_cost])
	return issues


static func tiers() -> Array:
	_ensure_cache()
	var out: Array = []
	for t in _tier_cache:
		var copy: Dictionary = (t as Dictionary).duplicate(true)
		var nodes: Array = []
		for nid in copy.get("node_ids", []):
			nodes.append(node(str(nid)))
		copy["nodes"] = nodes
		out.append(copy)
	return out


static func tier_defs_raw() -> Array:
	return TIER_DEFS.duplicate(true)


static func all_node_ids() -> Array:
	_ensure_cache()
	return _node_cache.keys()


static func free_node_ids() -> Array:
	return FREE_NODE_IDS.duplicate()


static func paid_node_ids() -> Array:
	return PAID_NODE_IDS.duplicate()


static func is_node(node_id: String) -> bool:
	_ensure_cache()
	return _node_cache.has(str(node_id).strip_edges())


static func is_paid_node(node_id: String) -> bool:
	_ensure_cache()
	var entry: Dictionary = _node_cache.get(str(node_id).strip_edges(), {})
	return not entry.is_empty() and bool(entry.get("paid", false))


static func is_free_node(node_id: String) -> bool:
	return is_node(node_id) and not is_paid_node(node_id)


static func node(node_id: String) -> Dictionary:
	_ensure_cache()
	return (_node_cache.get(str(node_id).strip_edges(), {}) as Dictionary).duplicate(true)


static func node_cost(node_id: String) -> int:
	var entry := node(node_id)
	return int(entry.get("cost", 0))


static func node_name(node_id: String) -> String:
	var entry := node(node_id)
	return str(entry.get("name", node_id))


static func node_tier(node_id: String) -> int:
	var entry := node(node_id)
	return int(entry.get("tier", 0))


static func tier_nodes(tier_number: int) -> Array:
	_ensure_cache()
	for t in _tier_cache:
		if int((t as Dictionary).get("tier", 0)) == tier_number:
			var nodes: Array = []
			for nid in (t as Dictionary).get("node_ids", []):
				nodes.append(node(str(nid)))
			return nodes
	return []


static func paid_cost_total() -> int:
	var total := 0
	for raw_tier in TIER_DEFS:
		for raw_node in ((raw_tier as Dictionary).get("nodes", []) as Array):
			var n: Dictionary = raw_node
			if bool((raw_tier as Dictionary).get("paid", false)):
				total += int(n.get("cost", 0))
	return total


static func spend_cost(node_ids: Array) -> int:
	var total := 0
	for raw in node_ids:
		var nid := str(raw).strip_edges()
		if is_paid_node(nid):
			total += node_cost(nid)
	return total


static func step_xp(mission_id: String) -> int:
	return int(STEP_XP.get(str(mission_id).strip_edges(), 0))


static func total_step_xp() -> int:
	var total := 0
	for mid in STEP_ORDER:
		total += int(STEP_XP.get(str(mid), 0))
	return total


static func cumulative_xp_before_step(step_number: int) -> int:
	var total := 0
	var n := 1
	for mid in STEP_ORDER:
		if n >= step_number:
			break
		total += int(STEP_XP.get(str(mid), 0))
		n += 1
	return total


static func total_xp_for_completed(completed_ids: Array) -> int:
	var total := 0
	for raw in completed_ids:
		var mid := str(raw).strip_edges()
		if STEP_XP.has(mid):
			total += int(STEP_XP[mid])
	return total
