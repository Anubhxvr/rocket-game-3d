class_name Profile
extends RefCounted

static func _b(v) -> bool:
	return true if v else false

## Pilot profile: mission stamps, best landing results and XP.
## Static persistence in user://pilot_profile.cfg (survives web reloads via IndexedDB).
## get_data() always reads from disk, so a reload is just a fresh get_data().

const SAVE_PATH := "user://pilot_profile.cfg"
const TMP_PATH := "user://pilot_profile.cfg.tmp"
const PROFILE_SECTION := "profile"
const VERSION := 1
const DEFAULT_MISSION_ID := "earth_coastal_01"
const DEFAULT_ROCKET_NAME := "Coastal Standard"

const RANK_THRESHOLDS := [
	{"xp": 6000, "rank": "Admiral"},
	{"xp": 3000, "rank": "Captain"},
	{"xp": 1500, "rank": "Commander"},
	{"xp": 500, "rank": "Pilot"},
	{"xp": 0, "rank": "Cadet"},
]


static func default_data() -> Dictionary:
	return {
		"version": VERSION,
		"xp": 0,
		"missions": {},
		"selected_mission_id": DEFAULT_MISSION_ID,
		"selected_rocket_name": DEFAULT_ROCKET_NAME,
	}


static func _default_record(planet_id: String = "") -> Dictionary:
	return {
		"planet_id": planet_id,
		"completed": false,
		"attempts": 0,
		"best_booster_error": -1.0,
		"best_ship_error": -1.0,
		"best_elapsed": -1.0,
	}


static func _to_float(value, fallback: float = -1.0) -> float:
	if value is int or value is float:
		var f := float(value)
		if is_finite(f):
			return f
	return fallback


static func _sanitize_record(raw, fallback_planet: String = "") -> Dictionary:
	var rec := _default_record(fallback_planet)
	if raw is Dictionary:
		var pid = raw.get("planet_id", fallback_planet)
		rec["planet_id"] = str(pid) if pid != null else fallback_planet
		rec["completed"] = _b(raw.get("completed", false))
		rec["attempts"] = max(0, int(raw.get("attempts", 0)))
		rec["best_booster_error"] = _to_float(raw.get("best_booster_error", -1.0))
		rec["best_ship_error"] = _to_float(raw.get("best_ship_error", -1.0))
		rec["best_elapsed"] = _to_float(raw.get("best_elapsed", -1.0))
	return rec


static func _sanitize_data(raw) -> Dictionary:
	var data := default_data()
	if not (raw is Dictionary):
		return data
	data["version"] = VERSION
	data["xp"] = max(0, int(raw.get("xp", 0)))
	var raw_missions = raw.get("missions", {})
	if raw_missions is Dictionary:
		var clean_missions := {}
		for key in raw_missions.keys():
			var mission_id := str(key)
			if mission_id == "":
				continue
			clean_missions[mission_id] = _sanitize_record(raw_missions[key])
		data["missions"] = clean_missions
	var sel_mission := str(raw.get("selected_mission_id", DEFAULT_MISSION_ID)).strip_edges()
	if sel_mission == "":
		sel_mission = DEFAULT_MISSION_ID
	data["selected_mission_id"] = sel_mission
	var sel_rocket := str(raw.get("selected_rocket_name", DEFAULT_ROCKET_NAME)).strip_edges()
	if sel_rocket == "":
		sel_rocket = DEFAULT_ROCKET_NAME
	data["selected_rocket_name"] = sel_rocket
	return data


static func get_data() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return default_data()
	# Cheap sanity check before ConfigFile.load: ConfigFile logs an engine error
	# on garbage files, so reject obvious non-profile content silently first.
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return default_data()
	var text := file.get_as_text()
	file.close()
	if not text.begins_with("[" + PROFILE_SECTION + "]"):
		return default_data()
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	if err != OK:
		return default_data()
	var raw := {
		"xp": cfg.get_value(PROFILE_SECTION, "xp", 0),
		"missions": cfg.get_value(PROFILE_SECTION, "missions", {}),
		"selected_mission_id": cfg.get_value(PROFILE_SECTION, "selected_mission_id", DEFAULT_MISSION_ID),
		"selected_rocket_name": cfg.get_value(PROFILE_SECTION, "selected_rocket_name", DEFAULT_ROCKET_NAME),
	}
	return _sanitize_data(raw)


static func save_data(data: Dictionary) -> bool:
	var clean := _sanitize_data(data)
	var cfg := ConfigFile.new()
	cfg.set_value(PROFILE_SECTION, "version", VERSION)
	cfg.set_value(PROFILE_SECTION, "xp", clean["xp"])
	cfg.set_value(PROFILE_SECTION, "missions", clean["missions"])
	cfg.set_value(PROFILE_SECTION, "selected_mission_id", clean["selected_mission_id"])
	cfg.set_value(PROFILE_SECTION, "selected_rocket_name", clean["selected_rocket_name"])
	# Write a temp file first, then rename over the old one so a failed write
	# never leaves a half-written profile behind.
	var err := cfg.save(TMP_PATH)
	if err != OK:
		return cfg.save(SAVE_PATH) == OK
	var dir := DirAccess.open("user://")
	if dir:
		var rename_err := dir.rename(TMP_PATH.get_file(), SAVE_PATH.get_file())
		if rename_err == OK:
			return true
	# Fallback: direct save, then remove the leftover temp file.
	var direct_ok := cfg.save(SAVE_PATH) == OK
	if dir:
		dir.remove(TMP_PATH.get_file())
	return direct_ok


static func _update_record(missions: Dictionary, mission_id: String, success: bool, elapsed: float, booster_error: float, ship_error: float) -> Dictionary:
	var rec: Dictionary
	if missions.has(mission_id) and missions[mission_id] is Dictionary:
		rec = _sanitize_record(missions[mission_id])
	else:
		rec = _default_record()
	rec["attempts"] = int(rec.get("attempts", 0)) + 1
	if success:
		rec["completed"] = true
		if is_finite(booster_error) and booster_error >= 0.0:
			var best_b := float(rec.get("best_booster_error", -1.0))
			if best_b < 0.0 or booster_error < best_b:
				rec["best_booster_error"] = booster_error
		if is_finite(ship_error) and ship_error >= 0.0:
			var best_s := float(rec.get("best_ship_error", -1.0))
			if best_s < 0.0 or ship_error < best_s:
				rec["best_ship_error"] = ship_error
		if is_finite(elapsed) and elapsed > 0.0:
			var best_t := float(rec.get("best_elapsed", -1.0))
			if best_t <= 0.0 or elapsed < best_t:
				rec["best_elapsed"] = elapsed
	missions[mission_id] = rec
	return rec


static func record_mission(mission_id: String, planet_id: String, success: bool, booster_success: bool, ship_success: bool, elapsed: float, booster_error: float, ship_error: float, xp_reward: int) -> Dictionary:
	var data := get_data()
	var missions: Dictionary = data["missions"]
	var was_completed := missions.has(mission_id) and _b(missions[mission_id].get("completed", false))
	var rec := _update_record(missions, mission_id, success, elapsed, booster_error, ship_error)
	if planet_id != "":
		rec["planet_id"] = planet_id
	# XP is granted once per mission, on the first successful completion only.
	# booster_success/ship_success describe the attempt; partial recoveries still
	# count as a failed mission here.
	if success and not was_completed:
		data["xp"] = int(data.get("xp", 0)) + max(0, int(xp_reward))
	data["missions"] = missions
	save_data(data)
	return rec.duplicate(true)


static func get_mission_record(mission_id: String) -> Dictionary:
	var data := get_data()
	var missions: Dictionary = data["missions"]
	if missions.has(mission_id) and missions[mission_id] is Dictionary:
		return _sanitize_record(missions[mission_id])
	return _default_record()


static func is_completed(mission_id: String) -> bool:
	return _b(get_mission_record(mission_id).get("completed", false))


static func get_completed_count() -> int:
	var data := get_data()
	var count := 0
	for mission_id in data["missions"].keys():
		if _b(data["missions"][mission_id].get("completed", false)):
			count += 1
	return count


static func get_total_xp() -> int:
	return int(get_data().get("xp", 0))


static func get_rank() -> String:
	var xp := get_total_xp()
	for entry in RANK_THRESHOLDS:
		if xp >= int(entry["xp"]):
			return str(entry["rank"])
	return "Cadet"


static func reset_profile() -> void:
	var dir := DirAccess.open("user://")
	if dir:
		if dir.file_exists(SAVE_PATH.get_file()):
			dir.remove(SAVE_PATH.get_file())
		if dir.file_exists(TMP_PATH.get_file()):
			dir.remove(TMP_PATH.get_file())
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)


static func get_selected_mission_id() -> String:
	return str(get_data().get("selected_mission_id", DEFAULT_MISSION_ID))


static func set_selected_mission_id(id: String) -> void:
	var data := get_data()
	var clean := id.strip_edges()
	data["selected_mission_id"] = clean if clean != "" else DEFAULT_MISSION_ID
	save_data(data)


static func get_selected_rocket_name() -> String:
	return str(get_data().get("selected_rocket_name", DEFAULT_ROCKET_NAME))


static func set_selected_rocket_name(name: String) -> void:
	var data := get_data()
	var clean := name.strip_edges()
	data["selected_rocket_name"] = clean if clean != "" else DEFAULT_ROCKET_NAME
	save_data(data)
