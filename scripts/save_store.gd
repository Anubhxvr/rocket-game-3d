class_name SaveStore
extends RefCounted
## Round 8 save skeleton (single owner for user://save.cfg).
## Stores ids and recorded bests only; derived numbers always come from
## RocketMath/ComboTable. Keeps user://settings.cfg v1 and user://rockets.cfg
## working; legacy pilot_profile.cfg / settings hints are imported once when
## save.cfg does not exist. Missing, truncated or garbage files are backed up
## as save_bad_<n> and replaced with a fresh save.

const ContentDB = preload("res://scripts/content_db.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const DESIGN_ID_FIELDS := [
	"booster_engine_id", "booster_tank_id", "ship_engine_id", "ship_tank_id",
	"nose_id", "fins_id", "livery_id",
]

const PATH := "user://save.cfg"
const TMP_PATH := "user://save.cfg.tmp"
const SECTION := "save"
const VERSION := 1
## Round 10 fleet campaign schema version lives beside the top-level v1 save
## so R8 v1 checks keep passing while fleet saves migrate independently.
const FLEET_VERSION := 1
const FLEET_MISSION_IDS := [
	"I01", "I02", "I03", "I04", "I05", "I06",
	"I07", "I08", "I09", "I10", "I11", "I12",
]
const DEFAULT_MISSION_ID := "earth_orbit_01"
const DEFAULT_ROCKET_NAME := "Coastal Standard"
const FULL_UNLOCK_PRODUCT_ID := "com.aetherspaceprogram.fullunlock"
const GAME_BUNDLE_ID := "com.aetherspaceprogram.game"
const KNOWN_PRODUCTS := [FULL_UNLOCK_PRODUCT_ID, GAME_BUNDLE_ID]
const HINT_IDS := ["steer", "throttle", "stage", "map", "warp", "lights", "target", "landing"]

static var _data: Dictionary = {}
static var _loaded: bool = false
static var _last_corrupt_backup: String = ""
static var _cached_disk_text: String = "<uninitialized>"


static func _disk_text() -> String:
	if not FileAccess.file_exists(PATH):
		return "<missing>"
	return FileAccess.get_file_as_string(PATH)


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


static func default_data() -> Dictionary:
	return {
		"version": VERSION,
		"content_version": ContentDB.content_version(),
		"content_hash": ContentDB.content_hash(),
		"xp": 0,
		"owned_products": [],
		"missions": {},
		"selected_mission_id": DEFAULT_MISSION_ID,
		"selected_rocket_name": DEFAULT_ROCKET_NAME,
		"designs": {},
		"hints_seen": [],
		"fleet_version": FLEET_VERSION,
		"fleet": {},
		"created_at": 0,
		"last_played_at": 0,
	}


static func _to_float(value, fallback: float = -1.0) -> float:
	if value is int or value is float:
		var f := float(value)
		if is_finite(f):
			return f
	return fallback


static func _to_int(value, fallback: int = 0) -> int:
	if value is int:
		return int(value)
	if value is float and is_finite(float(value)):
		return int(value)
	if value is String and str(value).strip_edges().is_valid_int():
		return str(value).strip_edges().to_int()
	return fallback


static func _default_record(planet_id: String = "") -> Dictionary:
	return {
		"planet_id": planet_id,
		"completed": false,
		"attempts": 0,
		"best_booster_error": -1.0,
		"best_ship_error": -1.0,
		"best_elapsed": -1.0,
	}


static func sanitize_record(raw, fallback_planet: String = "") -> Dictionary:
	var rec := _default_record(fallback_planet)
	if raw is Dictionary:
		var pid = raw.get("planet_id", fallback_planet)
		rec["planet_id"] = str(pid) if pid != null else fallback_planet
		rec["completed"] = true if raw.get("completed", false) else false
		rec["attempts"] = max(0, _to_int(raw.get("attempts", 0), 0))
		rec["best_booster_error"] = _to_float(raw.get("best_booster_error", -1.0), -1.0)
		rec["best_ship_error"] = _to_float(raw.get("best_ship_error", -1.0), -1.0)
		rec["best_elapsed"] = _to_float(raw.get("best_elapsed", -1.0), -1.0)
	return rec


static func _sanitize_list(value) -> Array:
	var out: Array = []
	var raw: Array = []
	if value is Array:
		raw = value
	elif value is PackedStringArray:
		for item in value:
			raw.append(str(item))
	elif value is String:
		raw = Array(str(value).split(",", false))
	for item in raw:
		var id := str(item).strip_edges()
		if id != "" and not out.has(id):
			out.append(id)
	return out


## Round 9: custom rocket designs stored by name in save.cfg. Rocket ids stay
## raw strings so the stack editor can skip unknown legacy ids calmly.
static func sanitize_design(raw, fallback_name: String = "") -> Dictionary:
	var src: Dictionary = raw if raw is Dictionary else {}
	var out := {}
	var dname := str(src.get("design_name", fallback_name)).strip_edges()
	if dname == "":
		dname = str(fallback_name).strip_edges()
	out["design_name"] = dname
	for field in DESIGN_ID_FIELDS:
		out[str(field)] = str(src.get(str(field), "")).strip_edges()
	return out


static func sanitize_fleet_ship(raw) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var src: Dictionary = raw
	var sid := str(src.get("id", "")).strip_edges()
	if sid == "":
		return {}
	var role := str(src.get("role", "tanker")).strip_edges().to_lower()
	if role == "ship" or role == "crew":
		role = "crewed"
	if role != "crewed" and role != "tanker":
		role = "tanker"
	var ids: Array = _sanitize_list(src.get("ids", []))
	return {
		"id": sid,
		"role": role,
		"design_id": str(src.get("design_id", "")).strip_edges(),
		"ids": ids,
		"location": str(src.get("location", "")).strip_edges(),
		"state": str(src.get("state", "")).strip_edges(),
		"propellant_kg": maxf(0.0, _to_float(src.get("propellant_kg", 0.0), 0.0)),
		"propellant_max_kg": maxf(0.0, _to_float(src.get("propellant_max_kg", 0.0), 0.0)),
		"propellant_lox_kg": maxf(0.0, _to_float(src.get("propellant_lox_kg", 0.0), 0.0)),
		"propellant_ch4_kg": maxf(0.0, _to_float(src.get("propellant_ch4_kg", 0.0), 0.0)),
		"deliverable_kg": maxf(0.0, _to_float(src.get("deliverable_kg", 0.0), 0.0)),
		"reserve_kg": maxf(0.0, _to_float(src.get("reserve_kg", 0.0), 0.0)),
		"dry_kg": maxf(0.0, _to_float(src.get("dry_kg", 0.0), 0.0)),
		"docked_with": str(src.get("docked_with", "")).strip_edges(),
		"index": maxi(0, _to_int(src.get("index", 0), 0)),
		"damaged": true if src.get("damaged", false) else false,
		"launch_day": _to_float(src.get("launch_day", 0.0), 0.0),
	}


## Legacy fleet saves (v0 or bare fleet dictionaries) migrate to fleet v1 here.
static func migrate_fleet(raw) -> Dictionary:
	if raw is Dictionary:
		var src: Dictionary = raw
		if src.has("campaign") and src["campaign"] is Dictionary and not src.has("mission_id"):
			return (src["campaign"] as Dictionary).duplicate(true)
		return src.duplicate(true)
	return {}


static func sanitize_fleet(raw) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var src: Dictionary = raw
	if src.is_empty():
		return {}
	var mid := str(src.get("mission_id", "")).strip_edges().to_upper()
	if not FLEET_MISSION_IDS.has(mid):
		# Unknown mission ids are skipped calmly instead of breaking the save.
		return {}
	var out: Dictionary = {}
	out["fleet_version"] = FLEET_VERSION
	out["mission_id"] = mid
	out["ship_design_id"] = str(src.get("ship_design_id", "")).strip_edges()
	out["tanker_design_id"] = str(src.get("tanker_design_id", "")).strip_edges()
	out["ship_ids"] = _sanitize_list(src.get("ship_ids", []))
	out["tanker_ids"] = _sanitize_list(src.get("tanker_ids", []))
	out["payload_kg"] = maxf(0.0, _to_float(src.get("payload_kg", 100000.0), 100000.0))
	out["boiloff_profile"] = str(src.get("boiloff_profile", "active")).strip_edges()
	out["seed_value"] = _to_int(src.get("seed_value", 1001), 1001)
	out["day"] = maxf(0.0, _to_float(src.get("day", 0.0), 0.0))
	out["met_s"] = maxf(0.0, _to_float(src.get("met_s", 0.0), 0.0))
	out["phase"] = str(src.get("phase", "idle")).strip_edges()
	var plan_src = src.get("plan", {})
	out["plan"] = (plan_src as Dictionary).duplicate(true) if plan_src is Dictionary else {}
	var ships: Array = []
	var ships_src = src.get("ships", [])
	if ships_src is Array:
		for entry in (ships_src as Array):
			var ship := sanitize_fleet_ship(entry)
			if not ship.is_empty():
				ships.append(ship)
	out["ships"] = ships
	out["tankers_planned"] = maxi(0, _to_int(src.get("tankers_planned", 0), 0))
	out["tankers_launched"] = maxi(0, _to_int(src.get("tankers_launched", 0), 0))
	out["tankers_lost"] = maxi(0, _to_int(src.get("tankers_lost", 0), 0))
	out["tankers_damaged"] = maxi(0, _to_int(src.get("tankers_damaged", 0), 0))
	out["delivered_kg"] = maxf(0.0, _to_float(src.get("delivered_kg", 0.0), 0.0))
	out["boiloff_kg"] = maxf(0.0, _to_float(src.get("boiloff_kg", 0.0), 0.0))
	out["next_tanker_day"] = _to_float(src.get("next_tanker_day", 0.0), 0.0)
	out["last_tanker_launch_day"] = _to_float(src.get("last_tanker_launch_day", 0.0), 0.0)
	out["active_tanker_index"] = _to_int(src.get("active_tanker_index", -1), -1)
	var events_src = src.get("events", [])
	out["events"] = (events_src as Array).duplicate(true) if events_src is Array else []
	out["transfer_log"] = _sanitize_list(src.get("transfer_log", []))
	var dock_src = src.get("dock_state", {})
	out["dock_state"] = (dock_src as Dictionary).duplicate(true) if dock_src is Dictionary else {}
	var transfer_src = src.get("transfer_state", {})
	out["transfer_state"] = (transfer_src as Dictionary).duplicate(true) if transfer_src is Dictionary else {}
	var results_src = src.get("results", {})
	out["results"] = (results_src as Dictionary).duplicate(true) if results_src is Dictionary else {}
	out["arrival_card"] = str(src.get("arrival_card", ""))
	out["max_docking_error_m"] = maxf(0.0, _to_float(src.get("max_docking_error_m", 0.0), 0.0))
	out["max_docking_error_deg"] = maxf(0.0, _to_float(src.get("max_docking_error_deg", 0.0), 0.0))
	out["max_transfer_rate_tps"] = maxf(0.0, _to_float(src.get("max_transfer_rate_tps", 0.0), 0.0))
	out["window_remaining_days"] = maxf(0.0, _to_float(src.get("window_remaining_days", 0.0), 0.0))
	out["autopilot_enabled"] = true if src.get("autopilot_enabled", true) else false
	out["unknown_skipped"] = maxi(0, _to_int(src.get("unknown_skipped", 0), 0))
	out["calm_note"] = str(src.get("calm_note", ""))
	out["departure_day"] = _to_float(src.get("departure_day", -1.0), -1.0)
	out["arrival_day"] = _to_float(src.get("arrival_day", -1.0), -1.0)
	out["payload_loaded"] = true if src.get("payload_loaded", false) else false
	out["burn_duration_s"] = maxf(0.0, _to_float(src.get("burn_duration_s", 0.0), 0.0))
	out["departure_load_kg"] = maxf(0.0, _to_float(src.get("departure_load_kg", 0.0), 0.0))
	out["transfer_index"] = maxi(0, _to_int(src.get("transfer_index", 0), 0))
	out["checkpoint_reason"] = str(src.get("checkpoint_reason", ""))
	var retry_src = src.get("retry_state", {})
	out["retry_state"] = (retry_src as Dictionary).duplicate(true) if retry_src is Dictionary else {}
	out["finished"] = true if src.get("finished", false) else false
	return out


static func sanitize_data(raw) -> Dictionary:
	var d := default_data()
	var now := _now()
	if not (raw is Dictionary):
		d["created_at"] = now
		d["last_played_at"] = now
		return d
	var src: Dictionary = raw
	d["version"] = VERSION
	d["content_version"] = ContentDB.content_version()
	d["content_hash"] = ContentDB.content_hash()
	d["xp"] = max(0, _to_int(src.get("xp", 0), 0))
	for item in _sanitize_list(src.get("owned_products", [])):
		if KNOWN_PRODUCTS.has(item) and not (d["owned_products"] as Array).has(item):
			(d["owned_products"] as Array).append(item)
	var raw_missions = src.get("missions", {})
	if raw_missions is Dictionary:
		var clean: Dictionary = {}
		for key in raw_missions.keys():
			var mid := str(key).strip_edges()
			if mid == "" or not ContentDB.has_id(ContentDB.KIND_MISSION, mid):
				continue
			var fallback_world := str(ContentDB.resolve(ContentDB.KIND_MISSION, mid).get("world_id", ""))
			clean[mid] = sanitize_record(raw_missions[key], fallback_world)
		d["missions"] = clean
	var sel_mission := str(src.get("selected_mission_id", DEFAULT_MISSION_ID)).strip_edges()
	if sel_mission == "" or not ContentDB.has_id(ContentDB.KIND_MISSION, sel_mission):
		sel_mission = DEFAULT_MISSION_ID
	d["selected_mission_id"] = sel_mission
	var sel_rocket := str(src.get("selected_rocket_name", DEFAULT_ROCKET_NAME)).strip_edges()
	if sel_rocket == "":
		sel_rocket = DEFAULT_ROCKET_NAME
	d["selected_rocket_name"] = sel_rocket
	var raw_designs = src.get("designs", {})
	if raw_designs is Dictionary:
		var clean_designs: Dictionary = {}
		for key in (raw_designs as Dictionary).keys():
			var dname := str(key).strip_edges()
			if dname == "" or not ((raw_designs as Dictionary)[key] is Dictionary):
				continue
			clean_designs[dname] = sanitize_design((raw_designs as Dictionary)[key], dname)
		d["designs"] = clean_designs
	for item in _sanitize_list(src.get("hints_seen", [])):
		if HINT_IDS.has(item) and not (d["hints_seen"] as Array).has(item):
			(d["hints_seen"] as Array).append(item)
	var created := _to_int(src.get("created_at", 0), 0)
	var played := _to_int(src.get("last_played_at", 0), 0)
	d["created_at"] = created if created > 0 else now
	d["last_played_at"] = played if played > 0 else now
	# Round 10 fleet campaign schema (independent of top-level save version 1).
	var fleet_ver := _to_int(src.get("fleet_version", 0), 0)
	var raw_fleet = src.get("fleet", src.get("fleet_campaign", {}))
	if fleet_ver < FLEET_VERSION:
		raw_fleet = migrate_fleet(raw_fleet)
	d["fleet_version"] = FLEET_VERSION
	d["fleet"] = sanitize_fleet(raw_fleet)
	return d


static func migrate(old_version: int, data) -> Dictionary:
	var raw: Dictionary = {}
	if data is Dictionary:
		raw = (data as Dictionary).duplicate(true)
	if old_version < VERSION:
		# v0 -> v1 stub: establish the version field and fill missing defaults,
		# preserving every legacy profile / settings / entitlement field.
		var old := raw
		if old_version <= 0 and old.has("profile") and old["profile"] is Dictionary:
			for k in (old["profile"] as Dictionary).keys():
				if not old.has(k):
					old[k] = old["profile"][k]
		raw = old
		raw["version"] = VERSION
		if not raw.has("content_version"):
			raw["content_version"] = ContentDB.content_version()
		if not raw.has("owned_products"):
			raw["owned_products"] = []
		if not raw.has("missions"):
			raw["missions"] = {}
		if not raw.has("hints_seen"):
			raw["hints_seen"] = []
	# Fleet v0/legacy -> v1 migration path, preserving the top-level v1 version.
	var fleet_ver := _to_int(raw.get("fleet_version", 0), 0)
	if fleet_ver < FLEET_VERSION:
		raw["fleet"] = sanitize_fleet(migrate_fleet(raw.get("fleet", raw.get("fleet_campaign", {}))))
		raw["fleet_version"] = FLEET_VERSION
	var out := sanitize_data(raw)
	out["version"] = VERSION
	return out


static func _read_legacy() -> Dictionary:
	var imported := false
	var raw: Dictionary = {}
	if FileAccess.file_exists("user://pilot_profile.cfg"):
		var cfg := ConfigFile.new()
		if cfg.load("user://pilot_profile.cfg") == OK and cfg.has_section("profile"):
			raw["xp"] = cfg.get_value("profile", "xp", 0)
			raw["missions"] = cfg.get_value("profile", "missions", {})
			raw["selected_mission_id"] = cfg.get_value("profile", "selected_mission_id", DEFAULT_MISSION_ID)
			raw["selected_rocket_name"] = cfg.get_value("profile", "selected_rocket_name", DEFAULT_ROCKET_NAME)
			raw["version"] = 0
			imported = true
	if FileAccess.file_exists("user://settings.cfg"):
		var scfg := ConfigFile.new()
		if scfg.load("user://settings.cfg") == OK and scfg.has_section("settings"):
			raw["hints_seen"] = scfg.get_value("settings", "hints_seen", [])
			imported = true
	return {"has_legacy": imported, "raw": raw}


static func _read_disk() -> Dictionary:
	# Returns {"state": "ok"|"missing"|"corrupt"|"legacy", "raw": Dictionary, "old_version": int}
	if not FileAccess.file_exists(PATH):
		return {"state": "missing", "raw": {}, "old_version": 0}
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return {"state": "corrupt", "raw": {}, "old_version": 0}
	var text := file.get_as_text()
	file.close()
	if text.strip_edges() == "" or not text.strip_edges().begins_with("[" + SECTION + "]") or not text.ends_with("\n"):
		return {"state": "corrupt", "raw": {}, "old_version": 0}
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return {"state": "corrupt", "raw": {}, "old_version": 0}
	if not cfg.has_section(SECTION):
		return {"state": "corrupt", "raw": {}, "old_version": 0}
	var keys := cfg.get_section_keys(SECTION)
	if keys.is_empty():
		return {"state": "corrupt", "raw": {}, "old_version": 0}
	var raw := {}
	for key in keys:
		raw[key] = cfg.get_value(SECTION, key)
	var old_version := _to_int(raw.get("version", 0), 0)
	if not raw.has("version"):
		old_version = 0
	return {"state": "ok", "raw": raw, "old_version": old_version}


static func _write_disk(data: Dictionary) -> bool:
	var cfg := ConfigFile.new()
	for key in data.keys():
		cfg.set_value(SECTION, key, data[key])
	var err := cfg.save(TMP_PATH)
	if err != OK:
		var direct_ok := cfg.save(PATH) == OK
		_cached_disk_text = _disk_text()
		return direct_ok
	var dir := DirAccess.open("user://")
	if dir != null:
		if dir.rename(TMP_PATH.get_file(), PATH.get_file()) == OK:
			_cached_disk_text = _disk_text()
			return true
		dir.remove(TMP_PATH.get_file())
	var direct_ok := cfg.save(PATH) == OK
	_cached_disk_text = _disk_text()
	return direct_ok


static func _backup_corrupt() -> String:
	var dir := DirAccess.open("user://")
	if dir == null:
		return ""
	var n := 1
	while dir.file_exists("save_bad_%d" % n):
		n += 1
	var bad_name := "save_bad_%d" % n
	if dir.rename(PATH.get_file(), bad_name) == OK:
		_last_corrupt_backup = "user://" + bad_name
		return _last_corrupt_backup
	# Fallback copy then remove original.
	var src := FileAccess.open(PATH, FileAccess.READ)
	if src != null:
		var contents := src.get_buffer(src.get_length())
		src.close()
		var dst := FileAccess.open("user://" + bad_name, FileAccess.WRITE)
		if dst != null:
			dst.store_buffer(contents)
			dst.close()
			dir.remove(PATH.get_file())
			_last_corrupt_backup = "user://" + bad_name
	return _last_corrupt_backup


static func last_corrupt_backup() -> String:
	return _last_corrupt_backup


static func load_data(force: bool = false) -> Dictionary:
	if _loaded and not force:
		# Detect external edits/deletions (corrupt recovery, inspect tools).
		if _disk_text() == _cached_disk_text:
			return _data.duplicate(true)
	_loaded = true
	var read := _read_disk()
	if str(read.state) == "corrupt":
		_backup_corrupt()
		_data = migrate(0, {})
		_write_disk(_data)
		return _data.duplicate(true)
	if str(read.state) == "missing":
		var legacy := _read_legacy()
		if bool(legacy.get("has_legacy", false)):
			_data = migrate(0, legacy.get("raw", {}))
		else:
			_data = migrate(0, {})
		_write_disk(_data)
		return _data.duplicate(true)
	var old_version := int(read.get("old_version", VERSION))
	var raw: Dictionary = read.get("raw", {})
	if old_version < VERSION:
		_data = migrate(old_version, raw)
		_write_disk(_data)
	else:
		_data = sanitize_data(raw)
		_cached_disk_text = _disk_text()
	return _data.duplicate(true)


static func reload_data() -> Dictionary:
	return load_data(true)


static func get_data() -> Dictionary:
	return load_data()


static func exists() -> bool:
	return FileAccess.file_exists(PATH)


static func save_data(data: Dictionary) -> bool:
	var clean := sanitize_data(data)
	clean["version"] = VERSION
	_data = clean
	_loaded = true
	return _write_disk(clean)


static func delete_file() -> void:
	_loaded = false
	_data = default_data()
	_last_corrupt_backup = ""
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	if FileAccess.file_exists(TMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PATH))
	_cached_disk_text = _disk_text()


static func reset() -> Dictionary:
	delete_file()
	_data = migrate(0, {})
	_loaded = true
	_write_disk(_data)
	return _data.duplicate(true)


static func touch_last_played() -> void:
	var d := load_data()
	d["last_played_at"] = _now()
	save_data(d)


static func owned_product_ids() -> Array:
	return (load_data().get("owned_products", []) as Array).duplicate()


static func set_owned_product_ids(ids: Array) -> bool:
	var d := load_data()
	d["owned_products"] = ids
	d["last_played_at"] = _now()
	return save_data(d)


static func add_owned_product(product_id: String) -> bool:
	var id := str(product_id).strip_edges()
	if not KNOWN_PRODUCTS.has(id):
		return false
	var ids := owned_product_ids()
	if ids.has(id):
		return false
	ids.append(id)
	return set_owned_product_ids(ids)


static func remove_owned_product(product_id: String) -> bool:
	var id := str(product_id).strip_edges()
	var ids := owned_product_ids()
	if not ids.has(id):
		return false
	ids.erase(id)
	return set_owned_product_ids(ids)


static func mission_record(mission_id: String) -> Dictionary:
	var d := load_data()
	var missions: Dictionary = d.get("missions", {})
	if missions.has(mission_id) and missions[mission_id] is Dictionary:
		return sanitize_record(missions[mission_id])
	return _default_record()


static func mission_ids() -> Array:
	var missions: Dictionary = load_data().get("missions", {})
	var ids: Array = missions.keys()
	ids.sort()
	return ids


static func unlocked_mission_ids() -> Array:
	return mission_ids()


static func completed_mission_ids() -> Array:
	var d := load_data()
	var out: Array = []
	for mid in (d.get("missions", {}) as Dictionary).keys():
		var rec = d["missions"][mid]
		if rec is Dictionary and bool(rec.get("completed", false)):
			out.append(str(mid))
	out.sort()
	return out


static func record_mission(mission_id: String, record: Dictionary) -> bool:
	var mid := str(mission_id).strip_edges()
	if mid == "" or not ContentDB.has_id(ContentDB.KIND_MISSION, mid):
		return false
	var d := load_data()
	var missions: Dictionary = d.get("missions", {})
	missions[mid] = sanitize_record(record, str(ContentDB.resolve(ContentDB.KIND_MISSION, mid).get("world_id", "")))
	d["missions"] = missions
	d["last_played_at"] = _now()
	return save_data(d)


static func get_selected_mission_id() -> String:
	return str(load_data().get("selected_mission_id", DEFAULT_MISSION_ID))


static func set_selected_mission_id(mission_id: String) -> bool:
	var d := load_data()
	var clean := str(mission_id).strip_edges()
	d["selected_mission_id"] = clean if ContentDB.has_id(ContentDB.KIND_MISSION, clean) else DEFAULT_MISSION_ID
	d["last_played_at"] = _now()
	return save_data(d)


static func get_selected_rocket_name() -> String:
	return str(load_data().get("selected_rocket_name", DEFAULT_ROCKET_NAME))


static func set_selected_rocket_name(rocket_name: String) -> bool:
	var d := load_data()
	var clean := str(rocket_name).strip_edges()
	d["selected_rocket_name"] = clean if clean != "" else DEFAULT_ROCKET_NAME
	d["last_played_at"] = _now()
	return save_data(d)


## Round 9 custom design APIs. SaveStore owns save.cfg designs and mirrors each
## save to user://rockets.cfg so R1-8 readers and older builds still load them.
static func save_design(design) -> bool:
	if design == null:
		return false
	var raw: Dictionary = {}
	if design is Dictionary:
		raw = (design as Dictionary).duplicate(true)
	elif design.has_method("to_dict"):
		raw = design.to_dict()
	else:
		return false
	var dname := str(raw.get("design_name", "")).strip_edges()
	if dname == "":
		return false
	var clean := sanitize_design(raw, dname)
	clean["design_name"] = dname
	var d := load_data().duplicate(true)
	var designs: Dictionary = d.get("designs", {}) if d.get("designs", {}) is Dictionary else {}
	designs[dname] = clean
	d["designs"] = designs
	d["selected_rocket_name"] = dname
	var save_ok := save_data(d)
	var cfg_ok := RocketDesignScript.save_design(RocketDesignScript.from_dict(clean))
	return save_ok and cfg_ok


static func save_rocket_design(design) -> bool:
	return save_design(design)


static func design_dicts() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	var d := load_data()
	var raw_designs = d.get("designs", {})
	if raw_designs is Dictionary:
		for key in (raw_designs as Dictionary).keys():
			var clean := sanitize_design((raw_designs as Dictionary)[key], str(key))
			var dname := str(clean.get("design_name", "")).strip_edges()
			if dname == "" or seen.has(dname):
				continue
			seen[dname] = true
			out.append(clean)
	# Old rockets.cfg designs still load; save.cfg entries win on a name match.
	for legacy in RocketDesignScript.load_saved_designs():
		var dname := str(legacy.design_name).strip_edges()
		if dname == "" or seen.has(dname):
			continue
		seen[dname] = true
		out.append(legacy.to_dict())
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("design_name", "")).naturalnocasecmp_to(str(b.get("design_name", ""))) < 0)
	return out


static func load_designs() -> Array:
	var out: Array = []
	for raw in design_dicts():
		out.append(RocketDesignScript.from_dict(raw))
	return out


static func load_rocket_designs() -> Array:
	return load_designs()


static func saved_designs() -> Array:
	return load_designs()


static func delete_design(name: String) -> bool:
	var dname := str(name).strip_edges()
	if dname == "":
		return false
	var d := load_data().duplicate(true)
	var designs: Dictionary = d.get("designs", {}) if d.get("designs", {}) is Dictionary else {}
	if designs.has(dname):
		designs.erase(dname)
		d["designs"] = designs
		save_data(d)
	RocketDesignScript.delete_saved_design(dname)
	return true


## Round 10 fleet campaign checkpoint APIs. Keeps one saved fleet in save.cfg.
static func get_fleet_campaign() -> Dictionary:
	var d := load_data()
	return sanitize_fleet(d.get("fleet", {}))


static func save_fleet_campaign(fleet_dict: Dictionary) -> bool:
	var clean := sanitize_fleet(fleet_dict)
	var d := load_data().duplicate(true)
	d["fleet_version"] = FLEET_VERSION
	d["fleet"] = clean
	d["last_played_at"] = _now()
	return save_data(d)


static func save_fleet_state(fleet_dict: Dictionary) -> bool:
	return save_fleet_campaign(fleet_dict)


static func has_fleet_campaign() -> bool:
	return not get_fleet_campaign().is_empty()


static func clear_fleet_campaign() -> bool:
	var d := load_data().duplicate(true)
	d["fleet_version"] = FLEET_VERSION
	d["fleet"] = {}
	d["last_played_at"] = _now()
	return save_data(d)


static func fleet_version() -> int:
	return _to_int(load_data().get("fleet_version", FLEET_VERSION), FLEET_VERSION)


static func migrate_fleet_campaign(raw) -> Dictionary:
	return migrate_fleet(raw)


static func hints_seen() -> Array:
	return (load_data().get("hints_seen", []) as Array).duplicate()


static func set_hints_seen(hints: Array) -> bool:
	var d := load_data()
	d["hints_seen"] = hints
	return save_data(d)


static func mark_hint_seen(hint_id: String) -> bool:
	var id := str(hint_id).strip_edges()
	if not HINT_IDS.has(id):
		return false
	var hints := hints_seen()
	if hints.has(id):
		return false
	hints.append(id)
	return set_hints_seen(hints)


static func clear_hints() -> bool:
	return set_hints_seen([])


static func sync_profile(profile_data: Dictionary) -> bool:
	if not (profile_data is Dictionary):
		return false
	var d := load_data()
	d["xp"] = max(0, _to_int(profile_data.get("xp", d.get("xp", 0)), 0))
	if profile_data.get("missions", null) is Dictionary:
		d["missions"] = (profile_data["missions"] as Dictionary).duplicate(true)
	if profile_data.has("selected_mission_id"):
		d["selected_mission_id"] = profile_data["selected_mission_id"]
	if profile_data.has("selected_rocket_name"):
		d["selected_rocket_name"] = profile_data["selected_rocket_name"]
	return save_data(d)
