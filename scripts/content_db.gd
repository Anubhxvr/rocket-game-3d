class_name ContentDB
extends RefCounted
## Round 8: one pure-static registry of stable content ids.
## It reads PartCatalog, PlanetCatalog, MissionCatalog, MissionDefs and
## RocketDesign; it does not duplicate their numbers. Saves store ids only.

const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")

const CONTENT_VERSION := "r8-content-1"
const KIND_PART := "part"
const KIND_WORLD := "world"
const KIND_MISSION := "mission"
const KIND_PRESET := "preset"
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
	return ""


static func content_version() -> String:
	return CONTENT_VERSION


static func content_hash() -> String:
	var payload := CONTENT_VERSION + "|"
	for kind in [KIND_PART, KIND_WORLD, KIND_MISSION, KIND_PRESET]:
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
	var mdef := MissionDefsScript.get_def(id)
	if mdef.is_empty() or id == "leo_earth":
		return {}
	var dest := str(mdef.get("destination", "earth"))
	var cls := str(mdef.get("mission_class", "flyby"))
	var display := "%s %s" % [dest.capitalize(), cls.capitalize()]
	if cls == "surface":
		display = "%s Surface" % dest.capitalize()
	return {
		"id": id,
		"kind": KIND_MISSION,
		"display_name": display,
		"name": display,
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
	return {}


static func display_name(kind: String, id: String) -> String:
	var entry := resolve(kind, id)
	return str(entry.get("display_name", id))
