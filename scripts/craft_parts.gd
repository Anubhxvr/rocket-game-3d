class_name CraftParts
extends RefCounted
## Round 24 craft part metadata and conversion helpers.
## Capabilities are derived from part type/variant and never stored as derived
## values in the save. Tank palettes are kept; engine palettes are dropped.

const TANK_TYPES := ["booster_tank", "ship_tank", "tank"]
const ENGINE_TYPES := ["booster_engine", "ship_engine", "engine"]
const COMMAND_TYPES := ["command", "pod", "probe", "command_pod", "probe_core"]
const DOCKING_TYPES := ["docking_port", "docking_tank", "station_core"]
const LANDING_TYPES := ["landing_system", "landing_legs", "fins", "grid_fins"]
const CONTROLLER_TYPES := ["controller", "flight_computer", "booster_controller", "ship_controller"]


static func _p(part) -> Dictionary:
	return part if part is Dictionary else {}


static func _s(part: Dictionary, keys: Array) -> String:
	for k in keys:
		var v := str(part.get(str(k), "")).strip_edges().to_lower()
		if v != "":
			return v
	return ""


static func is_tank(part) -> bool:
	var p := _p(part)
	var t := _s(p, ["type", "category"])
	if TANK_TYPES.has(t) or t.contains("tank"):
		return true
	return _s(p, ["variant", "id"]).contains("tank")


static func is_engine(part) -> bool:
	var p := _p(part)
	var t := _s(p, ["type", "category"])
	if ENGINE_TYPES.has(t) or t.contains("engine"):
		return true
	var v := _s(p, ["variant", "id"])
	return v.ends_with("_engine") or v in ["raptor_cluster", "kestrel_light", "merlin_heavy", "titan_cluster", "jupiter_array", "vacuum_9", "mini_vac", "vector_3", "titan_ship"]


static func is_command(part) -> bool:
	var p := _p(part)
	var t := _s(p, ["type", "category"])
	var v := _s(p, ["variant", "id"])
	if COMMAND_TYPES.has(t) or COMMAND_TYPES.has(v):
		return true
	return t.contains("command") or t.contains("probe") or v.contains("command") or v.contains("probe") or v.contains("command_pod")


static func has_open_port(part) -> bool:
	var p := _p(part)
	var t := _s(p, ["type", "category"])
	var v := _s(p, ["variant", "id"])
	if bool(p.get("port_open", false)):
		return true
	if DOCKING_TYPES.has(t) or DOCKING_TYPES.has(v):
		return true
	return t.contains("docking") or v.contains("docking")


static func has_landing_system(part) -> bool:
	var p := _p(part)
	var t := _s(p, ["type", "category"])
	var v := _s(p, ["variant", "id"])
	if LANDING_TYPES.has(t) or LANDING_TYPES.has(v):
		return true
	return t.contains("landing") or v.contains("landing") or v == "fins" or v.contains("grid_fin")


static func has_controller(part) -> bool:
	var p := _p(part)
	var t := _s(p, ["type", "category"])
	var v := _s(p, ["variant", "id"])
	if CONTROLLER_TYPES.has(t) or CONTROLLER_TYPES.has(v):
		return true
	return t.contains("controller") or v.contains("controller") or v.contains("computer")


static func _any_part(craft: Dictionary, fn: Callable) -> bool:
	var parts = craft.get("parts", [])
	if not (parts is Array):
		return false
	for part in (parts as Array):
		if fn.call(part):
			return true
	return false


static func craft_has_command(craft: Dictionary) -> bool:
	var parts = craft.get("parts", [])
	if not (parts is Array):
		return false
	for part in (parts as Array):
		if is_command(part):
			return true
	return false


static func craft_has_open_port(craft: Dictionary) -> bool:
	var parts = craft.get("parts", [])
	if not (parts is Array):
		return false
	for part in (parts as Array):
		if has_open_port(part):
			return true
	return false


static func craft_has_landing_system(craft: Dictionary) -> bool:
	var parts = craft.get("parts", [])
	if not (parts is Array):
		return false
	for part in (parts as Array):
		if has_landing_system(part):
			return true
	return false


static func craft_has_controller(craft: Dictionary) -> bool:
	var parts = craft.get("parts", [])
	if not (parts is Array):
		return false
	for part in (parts as Array):
		if has_controller(part):
			return true
	return false


static func craft_is_docked(craft: Dictionary) -> bool:
	if bool(craft.get("docked", false)):
		return true
	var sections = craft.get("sections", [])
	return sections is Array and (sections as Array).size() > 1 and bool(craft.get("docked", false))


static func is_debris_craft(craft: Dictionary) -> bool:
	# Debris = no command part, no open docking port, not docked.
	if bool(craft.get("docked", false)):
		return false
	if craft_has_command(craft) or craft_has_open_port(craft):
		return false
	return true


static func normalize_palette(part: Dictionary) -> Dictionary:
	if is_tank(part):
		return part
	if part.has("palette") and not (part.get("palette", []) as Array).is_empty():
		if is_engine(part):
			part["palette"] = []
	return part


static func _field(design, key: String) -> String:
	if design == null:
		return ""
	if design is Dictionary:
		return str((design as Dictionary).get(key, "")).strip_edges()
	if design.has_method("get"):
		var v = design.get(key)
		if v != null:
			return str(v).strip_edges()
	if key in design:
		return str(design.get(key)).strip_edges()
	return ""


static func _design_dict(design) -> Dictionary:
	if design == null:
		return {}
	if design is Dictionary:
		return (design as Dictionary).duplicate(true)
	if design.has_method("to_dict"):
		return design.to_dict()
	return {}


static func _tank_max(type_name: String, part_id: String) -> float:
	var row: Dictionary = PartCatalogScript.get_part(type_name, part_id)
	if not row.is_empty():
		return float(row.get("propellant_kg", 0.0))
	for cat in ["booster_tank", "ship_tank"]:
		var r: Dictionary = PartCatalogScript.get_part(str(cat), part_id)
		if not r.is_empty():
			return float(r.get("propellant_kg", 0.0))
	return 0.0


static func parts_from_design(design) -> Dictionary:
	# Two sections: 0 booster, 1 ship. Parts are stored once; the ship gets a
	# command part so its craft is never debris. Engine parts never get palette.
	var d := _design_dict(design)
	var sections: Array = [{"name": "Booster", "fuel_owner": true}, {"name": "Ship", "fuel_owner": true}]
	var parts: Array = []
	_add_part(parts, "booster_engine", str(d.get("booster_engine_id", "raptor_cluster")), 0, -1)
	_add_tank(parts, "booster_tank", str(d.get("booster_tank_id", "standard_850")), 0, 0)
	if str(d.get("fins_id", "")) != "":
		_add_part(parts, "fins", str(d.get("fins_id", "")), 0, 0)
		_add_part(parts, "landing_system", "grid_fins", 0, -1)
	_add_part(parts, "controller", "booster_controller", 0, -1)
	_add_part(parts, "ship_engine", str(d.get("ship_engine_id", "mini_vac")), 1, -1)
	_add_tank(parts, "ship_tank", str(d.get("ship_tank_id", "ship_standard_300")), 1, 0)
	_add_part(parts, "nose", str(d.get("nose_id", "standard_nose")), 1, 0)
	_add_part(parts, "command", "command_pod", 1, 0)
	_add_part(parts, "controller", "ship_controller", 1, -1)
	return {"sections": sections, "parts": parts}


static func _add_part(parts: Array, type_name: String, variant: String, section: int, parent: int) -> void:
	if variant == "":
		return
	parts.append({
		"type": type_name, "variant": variant, "section": section, "parent": parent,
		"pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0, 1.0],
		"palette": [], "fuel": [], "heat": 0.0,
	})


static func _add_tank(parts: Array, type_name: String, variant: String, section: int, parent: int) -> void:
	if variant == "":
		return
	var mx: float = maxf(0.0, _tank_max(type_name, variant))
	parts.append({
		"type": type_name, "variant": variant, "section": section, "parent": parent,
		"pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0, 1.0],
		"palette": [], "fuel": [[mx, mx]], "heat": 0.0,
	})


const PartCatalogScript = preload("res://scripts/part_catalog.gd")
