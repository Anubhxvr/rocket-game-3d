class_name CraftStore
extends RefCounted
## Round 24 save v4 craft fleet store. JSON session files live beside save.cfg.
## save.cfg v3, settings.cfg and rockets.cfg are untouched.

const VERSION := 4
const MANUAL_PATH := "user://craft_manual.json"
const AUTO_PATHS := ["user://craft_auto0.json", "user://craft_auto1.json", "user://craft_auto2.json"]
const V3_BACKUP_PATH := "user://save.v3.bak"
const MAX_CRAFT := 8
const MAX_PARTS_PER_CRAFT := 96
const MAX_PARTS_TOTAL := 640
const MAX_BYTES := 512 * 1024
const TARGET_KINDS := ["", "craft", "body"]

static var last_error: String = ""
static var _auto_cursor: int = 0
static var _loaded_auto_slot: int = -1


static func default_target() -> Dictionary:
	return {"kind": "", "id": ""}


static func default_data() -> Dictionary:
	return {"version": VERSION, "ut": 0, "next_id": 1, "active": "", "target": default_target(), "craft": []}


static func _f(v, fallback: float = 0.0) -> float:
	if v is int or v is float:
		var f := float(v)
		if is_finite(f):
			return f
	return fallback


static func _i(v, fallback: int = 0) -> int:
	if v is int:
		return int(v)
	if v is float and is_finite(float(v)):
		return int(v)
	if v is String and str(v).strip_edges().is_valid_int():
		return str(v).strip_edges().to_int()
	return fallback


static func _s(v, fallback: String = "") -> String:
	if v == null:
		return fallback
	return str(v).strip_edges()


static func _vec_list(raw, count: int, fallback: Array) -> Array:
	if raw is Array and (raw as Array).size() >= count:
		var out: Array = []
		for i in count:
			out.append(_f((raw as Array)[i], float(fallback[i]) if i < fallback.size() else 0.0))
		return out
	return fallback.duplicate()


static func sanitize_part(raw, index: int = 0) -> Dictionary:
	var src: Dictionary = raw if raw is Dictionary else {}
	var part := {
		"type": _s(src.get("type", "part")),
		"variant": _s(src.get("variant", "")),
		"section": maxi(0, _i(src.get("section", 0), 0)),
		"parent": _i(src.get("parent", -1), -1),
		"pos": _vec_list(src.get("pos", [0.0, 0.0, 0.0]), 3, [0.0, 0.0, 0.0]),
		"rot": _vec_list(src.get("rot", [0.0, 0.0, 0.0, 1.0]), 4, [0.0, 0.0, 0.0, 1.0]),
		"palette": [],
		"fuel": [],
		"heat": clampf(_f(src.get("heat", 0.0), 0.0), 0.0, 1.0),
	}
	# Round 27: optional tank resource name for matching-resource transfers.
	var res_name := _s(src.get("resource", "")).to_lower().left(24)
	if res_name != "":
		part["resource"] = res_name
	# Round 28: optional tank finish id; engines never keep one.
	var fin := _s(src.get("finish", "")).to_lower().left(24)
	if fin != "" and CraftPartsScript.is_tank(part) and not CraftPartsScript.is_engine(part):
		part["finish"] = fin
	var pal = src.get("palette", [])
	if CraftPartsScript.is_tank(part) and pal is Array and not CraftPartsScript.is_engine(part):
		for item in (pal as Array):
			if item is Array:
				part["palette"].append(_vec_list(item, min(4, (item as Array).size()), [0.0, 0.0, 0.0, 1.0]))
			else:
				part["palette"].append(item)
	var fuel = src.get("fuel", [])
	if fuel is Array:
		for item in (fuel as Array):
			if item is Array and (item as Array).size() >= 2:
				var mx: float = maxf(0.0, _f((item as Array)[1], 0.0))
				var cur: float = clampf(_f((item as Array)[0], mx), 0.0, mx)
				part["fuel"].append([cur, mx])
	CraftPartsScript.normalize_palette(part)
	return part


static func sanitize_craft(raw) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var src: Dictionary = raw
	var id := _s(src.get("id", ""))
	if id == "":
		return {}
	var sections: Array = []
	var raw_sections = src.get("sections", [])
	if raw_sections is Array:
		for sec in (raw_sections as Array):
			if sec is Dictionary:
				sections.append({
					"name": _s((sec as Dictionary).get("name", "Section")),
					"fuel_owner": true if (sec as Dictionary).get("fuel_owner", true) else false,
					"source_id": _s((sec as Dictionary).get("source_id", "")),
				})
	if sections.is_empty():
		sections.append({"name": "Section", "fuel_owner": true})
	var parts: Array = []
	var raw_parts = src.get("parts", [])
	if raw_parts is Array:
		for p in (raw_parts as Array):
			if parts.size() >= MAX_PARTS_PER_CRAFT:
				break
			if p is Dictionary:
				parts.append(sanitize_part(p, parts.size()))
	var orbit_src: Dictionary = src.get("orbit", {}) if src.get("orbit", {}) is Dictionary else {}
	var orbit := {
		"a": _f(orbit_src.get("a", 0.0)),
		"e": _f(orbit_src.get("e", 0.0)),
		"i": _f(orbit_src.get("i", 0.0)),
		"raan": _f(orbit_src.get("raan", 0.0)),
		"argp": _f(orbit_src.get("argp", 0.0)),
		"M0": _f(orbit_src.get("M0", 0.0)),
	}
	var landed_src: Dictionary = src.get("landed", {}) if src.get("landed", {}) is Dictionary else {}
	var landed := {
		"lat": _f(landed_src.get("lat", 0.0)),
		"lon": _f(landed_src.get("lon", 0.0)),
		"alt": _f(landed_src.get("alt", 0.0)),
		"facing": _f(landed_src.get("facing", 0.0)),
		"sit": clampf(_f(landed_src.get("sit", 0.0)), 0.0, 1.0),
	}
	var mode := _s(src.get("mode", "pad")).to_lower()
	if not mode in ["orbit", "landed", "pad", "destroyed"]:
		mode = "pad"
	var out := {
		"id": id,
		"name": _s(src.get("name", id)),
		"kind": "debris",
		"body": _s(src.get("body", "earth")).to_lower(),
		"mode": mode,
		"epoch": _f(src.get("epoch", 0.0)),
		"orbit": orbit,
		"landed": landed,
		"sections": sections,
		"parts": parts,
		"docked": true if src.get("docked", false) else false,
	}
	if src.get("design", null) is Dictionary and not (src.get("design", {}) as Dictionary).is_empty():
		var dsrc: Dictionary = src.get("design", {})
		var dclean := {}
		for key in ["design_name", "booster_engine_id", "booster_tank_id", "ship_engine_id", "ship_tank_id", "nose_id", "fins_id", "livery_id", "booster_finish", "ship_finish"]:
			if dsrc.has(key):
				dclean[key] = _s(dsrc.get(key, "")).left(64)
		if not dclean.is_empty():
			out["design"] = dclean
	# Kind is derived from parts/sections: ships, probes, pods and docking tanks
	# are never debris.
	out["kind"] = "debris" if CraftPartsScript.is_debris_craft(out) else "ship"
	if mode != "orbit":
		for p in parts:
			(p as Dictionary)["heat"] = 0.0
	return out


static func _max_id_number(craft_list: Array) -> int:
	var mx := 0
	for c in craft_list:
		var id := _s((c as Dictionary).get("id", ""))
		if id.begins_with("c_"):
			var tail := id.substr(2)
			if tail.is_valid_int():
				mx = maxi(mx, tail.to_int())
	return mx


static func sanitize_data(raw) -> Dictionary:
	if not (raw is Dictionary):
		return default_data()
	var src: Dictionary = raw
	var out := default_data()
	out["version"] = VERSION
	out["ut"] = _f(src.get("ut", 0.0), 0.0)
	var craft_out: Array = []
	var raw_craft = src.get("craft", [])
	if raw_craft is Array:
		for c in (raw_craft as Array):
			if craft_out.size() >= MAX_CRAFT:
				break
			var clean := sanitize_craft(c)
			if clean.is_empty():
				continue
			var duplicate := false
			for existing in craft_out:
				if str((existing as Dictionary).get("id", "")) == str(clean.get("id", "")):
					duplicate = true
					break
			if not duplicate:
				craft_out.append(clean)
	out["craft"] = craft_out
	out["next_id"] = maxi(1, maxi(_i(src.get("next_id", 1), 1), _max_id_number(craft_out) + 1))
	var active := _s(src.get("active", ""))
	var ids: Array = []
	for c in craft_out:
		ids.append(str((c as Dictionary).get("id", "")))
	if not ids.has(active):
		active = ""
	out["active"] = active
	var tgt: Dictionary = src.get("target", {}) if src.get("target", {}) is Dictionary else {}
	var kind := _s(tgt.get("kind", ""))
	if not TARGET_KINDS.has(kind):
		kind = ""
	var tid := _s(tgt.get("id", ""))
	if kind != "" and tid == "":
		kind = ""
	out["target"] = {"kind": kind, "id": tid}
	return out


static func validate_limits(data: Dictionary) -> Dictionary:
	var craft_list: Array = data.get("craft", []) if data.get("craft", []) is Array else []
	if craft_list.size() > MAX_CRAFT:
		return {"ok": false, "reason": "Too many craft: maximum is 8."}
	var total_parts := 0
	for c in craft_list:
		var parts: Array = (c as Dictionary).get("parts", []) if (c as Dictionary).get("parts", []) is Array else []
		if parts.size() > MAX_PARTS_PER_CRAFT:
			return {"ok": false, "reason": "Craft has more than 96 parts."}
		total_parts += parts.size()
	if total_parts > MAX_PARTS_TOTAL:
		return {"ok": false, "reason": "Save has more than 640 part instances."}
	var text := JSON.stringify(data)
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return {"ok": false, "reason": "Save file is larger than 512 KB."}
	return {"ok": true, "reason": "", "bytes": text.to_utf8_buffer().size(), "parts": total_parts}


static func _parse_text(text: String) -> Dictionary:
	if text.strip_edges() == "":
		return {"ok": false, "reason": "empty file", "newer": false, "data": {}}
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {"ok": false, "reason": "invalid JSON", "newer": false, "data": {}}
	var src: Dictionary = parsed
	var ver := _i(src.get("version", 0), 0)
	if ver > VERSION:
		return {"ok": false, "reason": "newer version %d" % ver, "newer": true, "data": {}}
	if ver != VERSION:
		return {"ok": false, "reason": "not version 4", "newer": false, "data": {}}
	var data := sanitize_data(src)
	var lim := validate_limits(data)
	if not bool(lim.get("ok", false)):
		return {"ok": false, "reason": str(lim.get("reason", "limit")), "newer": false, "data": {}}
	return {"ok": true, "reason": "", "newer": false, "data": data}


static func read_path(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "reason": "missing", "data": {}}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "reason": "unreadable", "data": {}}
	var text := f.get_as_text()
	f.close()
	return _parse_text(text)


static func _write_path(path: String, data: Dictionary) -> bool:
	var clean := sanitize_data(data)
	var lim := validate_limits(clean)
	if not bool(lim.get("ok", false)):
		last_error = str(lim.get("reason", "limit"))
		return false
	clean["version"] = VERSION
	var text := JSON.stringify(clean, "\t")
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_error = "cannot write temp file"
		return false
	f.store_string(text)
	f.close()
	# Verify temp parses and has version 4 before replacing the live file.
	var verify := read_path(tmp)
	if not bool(verify.get("ok", false)):
		last_error = "temp verify failed: " + str(verify.get("reason", ""))
		var d0 := DirAccess.open("user://")
		if d0 != null:
			d0.remove(tmp.get_file())
		return false
	var dir := DirAccess.open("user://")
	if dir != null:
		if dir.rename(tmp.get_file(), path.get_file()) != OK:
			# Replace by copy if rename fails.
			var src := FileAccess.open(tmp, FileAccess.READ)
			if src != null:
				var bytes := src.get_buffer(src.get_length())
				src.close()
				var dst := FileAccess.open(path, FileAccess.WRITE)
				if dst != null:
					dst.store_buffer(bytes)
					dst.close()
			dir.remove(tmp.get_file())
	else:
		var f2 := FileAccess.open(path, FileAccess.WRITE)
		if f2 != null:
			f2.store_string(text)
			f2.close()
	var check := read_path(path)
	if not bool(check.get("ok", false)):
		last_error = "replace verify failed: " + str(check.get("reason", ""))
		return false
	last_error = ""
	return true


static func save_data(data: Dictionary, slot: String = "manual") -> bool:
	var clean := sanitize_data(data)
	clean["ut"] = float(Time.get_unix_time_from_system())
	var path := MANUAL_PATH
	if slot.begins_with("auto"):
		var idx := clampi(_i(slot.substr(4), 0), 0, AUTO_PATHS.size() - 1)
		path = str(AUTO_PATHS[idx])
	return _write_path(path, clean)


static func autosave(data: Dictionary, _reason: String = "") -> String:
	var path := str(AUTO_PATHS[_auto_cursor % AUTO_PATHS.size()])
	var idx := _auto_cursor % AUTO_PATHS.size()
	_auto_cursor = (_auto_cursor + 1) % AUTO_PATHS.size()
	if _write_path(path, data):
		return path
	return ""


static func load_manual_or_latest() -> Dictionary:
	var manual := read_path(MANUAL_PATH)
	if bool(manual.get("ok", false)):
		_loaded_auto_slot = -1
		return manual.get("data", {}) as Dictionary
	var best: Dictionary = {}
	var best_ut := -1.0
	var best_idx := -1
	for i in AUTO_PATHS.size():
		var r := read_path(str(AUTO_PATHS[i]))
		if not bool(r.get("ok", false)):
			continue
		var d: Dictionary = r.get("data", {}) as Dictionary
		var ut := _f(d.get("ut", 0.0), 0.0)
		if ut >= best_ut:
			best_ut = ut
			best = d
			best_idx = i
	_loaded_auto_slot = best_idx
	return best


static func loaded_slot() -> String:
	if _loaded_auto_slot < 0:
		return "manual"
	return "auto%d" % _loaded_auto_slot


static func delete_all() -> void:
	for p in [MANUAL_PATH, MANUAL_PATH + ".tmp", V3_BACKUP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	for p in AUTO_PATHS:
		for q in [p, p + ".tmp"]:
			if FileAccess.file_exists(q):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(q))
	_auto_cursor = 0
	_loaded_auto_slot = -1
	last_error = ""


static func new_id(data: Dictionary) -> String:
	var n := maxi(1, _i(data.get("next_id", 1), 1))
	data["next_id"] = n + 1
	return "c_%04d" % n


static func add_craft(data: Dictionary, craft: Dictionary) -> String:
	var clean := sanitize_data(data)
	var craft_list: Array = clean.get("craft", []) as Array
	if craft_list.size() >= MAX_CRAFT:
		last_error = "Fleet full (8/8). Clean debris to launch."
		return ""
	var c: Dictionary = craft.duplicate(true)
	if _s(c.get("id", "")) == "":
		c["id"] = new_id(clean)
	c = sanitize_craft(c)
	if c.is_empty():
		return ""
	craft_list.append(c)
	clean["craft"] = craft_list
	clean["next_id"] = maxi(maxi(1, _i(clean.get("next_id", 1), 1)), _max_id_number(craft_list) + 1)
	if _s(clean.get("active", "")) == "":
		clean["active"] = str(c.get("id", ""))
	data.clear()
	for k in clean.keys():
		data[k] = clean[k]
	return str(c.get("id", ""))


static func delete_craft(data: Dictionary, craft_id: String) -> bool:
	var clean := sanitize_data(data)
	var out: Array = []
	var removed := false
	for c in (clean.get("craft", []) as Array):
		if str((c as Dictionary).get("id", "")) == craft_id:
			removed = true
			continue
		out.append(c)
	if not removed:
		return false
	clean["craft"] = out
	if str(clean.get("active", "")) == craft_id:
		clean["active"] = str((out[0] as Dictionary).get("id", "")) if not out.is_empty() else ""
	var tgt: Dictionary = clean.get("target", {})
	if str(tgt.get("id", "")) == craft_id:
		clean["target"] = default_target()
	data.clear()
	for k in clean.keys():
		data[k] = clean[k]
	return true


static func _craft_from_snapshot(slot: Dictionary, design) -> Dictionary:
	var snap: Dictionary = slot.get("snapshot", {}) if slot.get("snapshot", {}) is Dictionary else {}
	var header: Dictionary = slot.get("header", {}) if slot.get("header", {}) is Dictionary else {}
	var built: Dictionary = CraftPartsScript.parts_from_design(design if design != null else snap.get("design", {}))
	var body := str(snap.get("reference_body", snap.get("planet_id", "earth"))).to_lower()
	if body == "":
		body = "earth"
	var craft := {
		"id": "c_0001",
		"name": str(header.get("mission_name", "Ship")) if str(header.get("mission_name", "")) != "" else "Ship",
		"kind": "ship",
		"body": body,
		"mode": "pad",
		"epoch": _f(snap.get("time_s", 0.0), 0.0),
		"orbit": {"a": 0.0, "e": 0.0, "i": 0.0, "raan": 0.0, "argp": 0.0, "M0": 0.0},
		"landed": {"lat": 0.0, "lon": 0.0, "alt": 0.0, "facing": 0.0, "sit": 1.0},
		"sections": built.get("sections", []),
		"parts": built.get("parts", []),
	}
	var os: Dictionary = snap.get("orbit_state", {}) if snap.get("orbit_state", {}) is Dictionary else {}
	if not os.is_empty() and os.get("state", null) is Dictionary:
		var st: Dictionary = os.get("state", {})
		var planet = PlanetCatalogScript.get_planet(body)
		var mu: float = PlanetCatalogScript.get_mu(body)
		if mu <= 0.0:
			mu = maxf(0.01, float(planet.get("surface_gravity", 9.80665))) * maxf(1.0, float(planet.get("radius_m", 1.0))) * maxf(1.0, float(planet.get("radius_m", 1.0)))
		var orbit: Dictionary = CraftRailsScript.elements_from_state(st, mu)
		craft["mode"] = "orbit"
		craft["epoch"] = _f(os.get("time", snap.get("time_s", 0.0)), 0.0)
		craft["orbit"] = orbit.get("orbit", {})
	return craft


static func migrate_v3_slot(slot: Dictionary, design = null) -> Dictionary:
	var data := default_data()
	if slot.is_empty():
		return data
	var craft := _craft_from_snapshot(slot, design)
	craft["id"] = "c_0001"
	data["craft"] = [craft]
	data["active"] = "c_0001"
	data["next_id"] = 2
	data["target"] = default_target()
	return sanitize_data(data)


static func backup_v3_file(src_path: String = "user://save.cfg") -> bool:
	if not FileAccess.file_exists(src_path):
		return false
	var src := FileAccess.open(src_path, FileAccess.READ)
	if src == null:
		return false
	var text := src.get_as_text()
	src.close()
	var dst := FileAccess.open(V3_BACKUP_PATH, FileAccess.WRITE)
	if dst == null:
		return false
	dst.store_string(text)
	dst.close()
	return FileAccess.file_exists(V3_BACKUP_PATH)


static func migrate_from_save_store() -> Dictionary:
	# Copy save.cfg v3 to save.v3.bak and wrap its single active flight as c_0001.
	backup_v3_file()
	var data := default_data()
	var save = load("res://scripts/save_store.gd")
	if save != null:
		var slot: Dictionary = save.get_flight_slot()
		if not slot.is_empty():
			var design = null
			var snap: Dictionary = slot.get("snapshot", {}) if slot.get("snapshot", {}) is Dictionary else {}
			if snap.get("design", null) != null:
				design = snap.get("design")
			data = migrate_v3_slot(slot, design)
	if not _write_path(MANUAL_PATH, data):
		last_error = "migration save failed"
	return data


const CraftPartsScript = preload("res://scripts/craft_parts.gd")
const CraftRailsScript = preload("res://scripts/craft_rails.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
