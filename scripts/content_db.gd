class_name ContentDB
extends RefCounted
## Round 8: one pure-static registry of stable content ids.
## It reads PartCatalog, PlanetCatalog, MissionCatalog, MissionDefs and
## RocketDesign; it does not duplicate their numbers. Saves store ids only.
## Round 11B: also derives interplanetary mission ids I01-I12 from
## InterplanetaryRules, ladder step ids from CampaignLadder and tech-tree node
## ids from XpRules, so future ids appear without a second edit list.

const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const InterplanetaryRulesScript = preload("res://scripts/interplanetary_rules.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")

const CONTENT_VERSION := "r11b-content-1"
const KIND_PART := "part"
const KIND_WORLD := "world"
const KIND_MISSION := "mission"
const KIND_PRESET := "preset"
const KIND_LADDER_STEP := "ladder_step"
const KIND_TECH_NODE := "tech_node"
const DEFAULT_LIVERY_ALIAS := "stainless"
const DEEP_CLASSES := ["flyby", "orbit", "surface"]


static func normalize_kind(kind: String) -> String:
	match str(kind).strip_edges().to_lower():
		"part", "parts":
			return KIND_PART
		"world", "worlds", "planet", "planets":
			return KIND_WORLD
		"mission", "missions":
			return KIND_MISSION
		"preset", "presets", "rocket", "rockets":
			return KIND_PRESET
		"ladder_step", "ladder step", "ladder", "steps", "step":
			return KIND_LADDER_STEP
		"tech_node", "tech node", "tech_tree", "node", "nodes":
			return KIND_TECH_NODE
	return ""


static func content_version() -> String:
	return CONTENT_VERSION


static func content_hash() -> String:
	var payload := CONTENT_VERSION + "|"
	for kind in [KIND_PART, KIND_WORLD, KIND_MISSION, KIND_PRESET, KIND_LADDER_STEP, KIND_TECH_NODE]:
		payload += kind + ":" + ",".join(PackedStringArray(all_ids(kind))) + "|"
	return payload.sha256_text()


static func _mission_ids() -> Array:
	var ids: Array = []
	for id in MissionCatalogScript.get_ids():
		ids.append(str(id))
	for mdef in MissionDefsScript.get_defs():
		var mid := str(mdef.get("id", ""))
		if mid == "" or mid == "leo_earth":
			continue
		if str(mdef.get("profile", "")) != "deep_space":
			continue
		if not ids.has(mid):
			ids.append(mid)
	for m in InterplanetaryRulesScript.get_missions():
		var iid := str((m as Dictionary).get("id", ""))
		if iid != "" and not ids.has(iid):
			ids.append(iid)
	return ids


static func all_ids(kind: String) -> Array:
	match normalize_kind(kind):
		KIND_PART:
			return PartCatalogScript.get_design_part_ids().duplicate()
		KIND_WORLD:
			return PlanetCatalogScript.get_ids().duplicate()
		KIND_MISSION:
			return _mission_ids()
		KIND_PRESET:
			var names: Array = []
			for preset in RocketDesignScript.presets():
				if preset != null:
					names.append(str(preset.design_name))
			return names
		KIND_LADDER_STEP:
			return CampaignLadderScript.mission_ids()
		KIND_TECH_NODE:
			return XpRulesScript.all_node_ids()
	return []


static func has_id(kind: String, id: String) -> bool:
	var key := str(id).strip_edges()
	if key == "":
		return false
	if normalize_kind(kind) == KIND_PART and key == DEFAULT_LIVERY_ALIAS:
		return not PartCatalogScript.get_part("livery", key).is_empty()
	return all_ids(kind).has(key)


static func _part_entry(id: String) -> Dictionary:
	for category in PartCatalogScript.get_categories():
		var part := PartCatalogScript.get_part(str(category), id)
		if not part.is_empty():
			var display := str(part.get("name", id))
			return {
				"id": id,
				"kind": KIND_PART,
				"display_name": display,
				"name": display,
				"category": str(category),
				"description": str(part.get("description", "")),
				"is_default_alias": id == DEFAULT_LIVERY_ALIAS,
				"is_design_id": id != DEFAULT_LIVERY_ALIAS,
			}
	return {}


static func _world_entry(id: String) -> Dictionary:
	if not PlanetCatalogScript.has_planet(id):
		return {}
	var planet := PlanetCatalogScript.get_planet(id)
	var display := str(planet.get("name", id))
	return {
		"id": id,
		"kind": KIND_WORLD,
		"display_name": display,
		"name": display,
		"world_id": id,
		"planet_id": id,
		"difficulty": str(planet.get("difficulty", "")),
	}


static func _interplanetary_mission_entry(id: String) -> Dictionary:
	var m := InterplanetaryRulesScript.get_mission(id)
	if m.is_empty() or str(m.get("id", "")) != id:
		return {}
	var world_id := str(m.get("destination", "earth"))
	if not PlanetCatalogScript.has_planet(world_id):
		world_id = "earth"
	var display := str(m.get("display_name", id))
	var mclass := str(m.get("mission_class", "flyby"))
	var mkind := "deep_space"
	if mclass == "tutorial_hop":
		mkind = "hop"
	elif mclass == "tutorial_orbit" or mclass == "orbit":
		mkind = "orbit"
	return {
		"id": id,
		"kind": KIND_MISSION,
		"display_name": display,
		"name": display,
		"label": str(m.get("label", "")),
		"title": str(m.get("name", "")),
		"world_id": world_id,
		"planet_id": world_id,
		"mission_kind": mkind,
		"mission_class": mclass,
		"flight_profile": "interplanetary",
		"interplanetary": true,
		"base_mission_id": str(m.get("base_mission_id", "")),
		"destination": str(m.get("destination", "")),
		"arrival_mode": str(m.get("arrival_mode", "")),
		"realism_tag": str(m.get("realism_tag", "Mission profile")),
		"extrapolation": bool(m.get("extrapolation", false)),
		"dv_budget": float(m.get("dv_budget", 0.0)),
	}


static func _mission_entry(id: String) -> Dictionary:
	if MissionCatalogScript.get_ids().has(id):
		var mission := MissionCatalogScript.get_mission(id)
		if mission.is_empty() or str(mission.get("id", "")) != id:
			return {}
		var world_id := str(mission.get("planet_id", "earth"))
		var kind := "orbit" if MissionCatalogScript.is_orbit_mission(mission) else "hop"
		var display := str(mission.get("name", id))
		return {
			"id": id,
			"kind": KIND_MISSION,
			"display_name": display,
			"name": display,
			"world_id": world_id,
			"planet_id": world_id,
			"mission_kind": kind,
			"flight_profile": str(mission.get("flight_profile", "twin_landing")),
			"difficulty": str(mission.get("difficulty", "")),
		}
	var interplanetary := _interplanetary_mission_entry(id)
	if not interplanetary.is_empty():
		return interplanetary
	var mdef := MissionDefsScript.get_def(id)
	if mdef.is_empty() or id == "leo_earth":
		return {}
	var dest := str(mdef.get("destination", "earth"))
	var cls := str(mdef.get("mission_class", "flyby"))
	var display2 := "%s %s" % [dest.capitalize(), cls.capitalize()]
	if cls == "surface":
		display2 = "%s Surface" % dest.capitalize()
	return {
		"id": id,
		"kind": KIND_MISSION,
		"display_name": display2,
		"name": display2,
		"world_id": str(mdef.get("planet_id", "earth")),
		"planet_id": str(mdef.get("planet_id", "earth")),
		"mission_kind": "deep_space",
		"flight_profile": "deep_space",
		"destination": dest,
		"mission_class": cls,
		"deep_space": true,
	}


static func _preset_entry(id: String) -> Dictionary:
	for preset in RocketDesignScript.presets():
		if preset == null or str(preset.design_name) != id:
			continue
		var parts := [
			str(preset.booster_engine_id),
			str(preset.booster_tank_id),
			str(preset.ship_engine_id),
			str(preset.ship_tank_id),
			str(preset.nose_id),
			str(preset.fins_id),
			str(preset.livery_id),
		]
		return {
			"id": id,
			"kind": KIND_PRESET,
			"display_name": id,
			"name": id,
			"parts": parts,
			"part_ids": parts,
			"parts_by_category": {
				"booster_engine": str(preset.booster_engine_id),
				"booster_tank": str(preset.booster_tank_id),
				"ship_engine": str(preset.ship_engine_id),
				"ship_tank": str(preset.ship_tank_id),
				"nose": str(preset.nose_id),
				"fins": str(preset.fins_id),
				"livery": str(preset.livery_id),
			},
		}
	return {}


static func _ladder_step_entry(id: String) -> Dictionary:
	var step := CampaignLadderScript.get_step_by_mission(id)
	if step.is_empty():
		return {}
	var display := "Step %d — %s" % [int(step.get("step", 0)), str(step.get("title", ""))]
	return {
		"id": str(step.get("mission_id", id)),
		"kind": KIND_LADDER_STEP,
		"display_name": display,
		"name": str(step.get("title", "")),
		"step": int(step.get("step", 0)),
		"mission_id": str(step.get("mission_id", id)),
		"world_id": str(step.get("world_id", "")),
		"world": str(step.get("world", "")),
		"title": str(step.get("title", "")),
		"label": str(step.get("label", "")),
		"trial": bool(step.get("trial", false)),
		"interplanetary": bool(step.get("interplanetary", false)),
		"xp": int(step.get("xp", 0)),
		"learn": str(step.get("learn", "")),
		"brief": str(step.get("brief", "")),
	}


static func _tech_node_entry(id: String) -> Dictionary:
	var node := XpRulesScript.node(id)
	if node.is_empty():
		return {}
	var out: Dictionary = node.duplicate(true)
	out["kind"] = KIND_TECH_NODE
	out["display_name"] = str(out.get("name", id))
	out["part_id"] = id
	return out


static func resolve(kind: String, id: String) -> Dictionary:
	var key := str(id).strip_edges()
	if key == "":
		return {}
	match normalize_kind(kind):
		KIND_PART:
			if not has_id(KIND_PART, key):
				return {}
			return _part_entry(key)
		KIND_WORLD:
			if not has_id(KIND_WORLD, key):
				return {}
			return _world_entry(key)
		KIND_MISSION:
			if not has_id(KIND_MISSION, key):
				return {}
			return _mission_entry(key)
		KIND_PRESET:
			if not has_id(KIND_PRESET, key):
				return {}
			return _preset_entry(key)
		KIND_LADDER_STEP:
			if not has_id(KIND_LADDER_STEP, key):
				return {}
			return _ladder_step_entry(key)
		KIND_TECH_NODE:
			if not has_id(KIND_TECH_NODE, key):
				return {}
			return _tech_node_entry(key)
	return {}


static func display_name(kind: String, id: String) -> String:
	var entry := resolve(kind, id)
	return str(entry.get("display_name", id))
