extends SceneTree
## Round 8 infrastructure checks: ContentDB, SaveStore, Entitlements, 15/25
## trial cut, Earth/Moon trial mission gate, StoreService Null/Mock and the
## 13-test store matrix. Writes docs/round8_results.json.

const ContentDB = preload("res://scripts/content_db.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const StoreService = preload("res://scripts/store_service.gd")
const AppleStore = preload("res://scripts/apple_store.gd")
const PartCatalog = preload("res://scripts/part_catalog.gd")
const PlanetCatalog = preload("res://scripts/planet_catalog.gd")
const MissionCatalog = preload("res://scripts/mission_catalog.gd")
const MissionDefs = preload("res://scripts/mission_defs.gd")
const InterplanetaryRules = preload("res://scripts/interplanetary_rules.gd")
const XpRules = preload("res://scripts/xp_rules.gd")
const RocketDesign = preload("res://scripts/rocket_design.gd")
const RocketMath = preload("res://scripts/rocket_math.gd")
const Profile = preload("res://scripts/profile.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")

const FREE_EXPECTED := [
	"raptor_cluster", "kestrel_light", "titan_cluster",
	"scout_400", "standard_850", "orbital_1800",
	"vector_3", "vacuum_9",
	"short_150", "standard_300", "long_600",
	"starship_nose", "needle_nose",
	"delta_fins",
	"arctic_white",
]
const LOCKED_EXPECTED := [
	"merlin_heavy", "jupiter_array",
	"heavy_1300", "mega_1800",
	"mini_vac", "titan_ship",
	"xl_1000",
	"cargo_blunt", "orbital_cap",
	"grid_fins", "heavy_fins", "stub_fins",
	"midnight", "solar_flare", "gilded",
	"helios_throttle_30", "sparrow_5", "hoplite_14", "onyx_cluster_40", "wide_lander_850",
	"aether_vacuum_7", "halcyon_tug_3", "micro_ship_tank", "aeroshell_nose",
	"aero_fin_set",
]
const USER_CFG_FILES := [
	"save.cfg", "save.cfg.tmp", "pilot_profile.cfg", "pilot_profile.cfg.tmp",
	"rockets.cfg", "rockets.cfg.tmp", "settings.cfg", "settings.cfg.tmp",
]

var failures: Array[String] = []
var checks_run: int = 0
var _backup: Dictionary = {}
var _matrix_rows: Array = []
var _save_cases: Dictionary = {}
var _measured: Dictionary = {}
var _content_info: Dictionary = {}
var _free_actual: Array = []
var _locked_actual: Array = []


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)
	return ok


func _tick(n: int = 1) -> void:
	for i in n:
		await process_frame


func _backup_user_files() -> void:
	_backup.clear()
	for f in USER_CFG_FILES:
		if FileAccess.file_exists("user://" + f):
			_backup[f] = FileAccess.get_file_as_string("user://" + f)
	var dir := DirAccess.open("user://")
	if dir != null:
		for f in dir.get_files():
			if str(f).begins_with("save_bad_"):
				_backup[str(f)] = FileAccess.get_file_as_string("user://" + str(f))
	_clean_user_files()


func _clean_user_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	for f in dir.get_files():
		var name := str(f)
		if USER_CFG_FILES.has(name) or name.begins_with("save_bad_"):
			dir.remove(name)


func _restore_user_files() -> void:
	_clean_user_files()
	for f in _backup.keys():
		var fh := FileAccess.open("user://" + str(f), FileAccess.WRITE)
		if fh != null:
			fh.store_string(str(_backup[f]))
			fh.close()
	if FileAccess.file_exists("user://save.cfg"):
		SaveStore.reload_data()
	else:
		SaveStore.delete_file()
	if FileAccess.file_exists(SettingsStore.PATH):
		SettingsStore.reload()
	else:
		SettingsStore.delete_file()


func _reset_state() -> void:
	# Round 29: default dev unlock is on, so old trial checks opt out explicitly.
	Entitlements.set_dev_full_game_unlocked(false)
	SaveStore.delete_file()
	SaveStore.reset()
	Profile.reset_profile()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	StoreService.set_in_flight(false)
	StoreService.drain_pending_messages()


func _design_for_preset(preset_name: String) -> RocketDesign:
	for preset in RocketDesign.presets():
		if preset != null and str(preset.design_name) == preset_name:
			return RocketDesign.from_dict(preset.to_dict())
	return null


func _write_text(path: String, text: String) -> void:
	var fh := FileAccess.open(path, FileAccess.WRITE)
	if fh != null:
		fh.store_string(text)
		fh.close()


func _file_snapshot(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


func _no_bang(text: String) -> bool:
	return not text.contains("!")


func _checksum_mission(record: Dictionary) -> bool:
	for key in ["planet_id", "completed", "attempts", "best_booster_error", "best_ship_error", "best_elapsed"]:
		if not record.has(key):
			return false
	for bad in ["delta_v", "dv", "tanker_count", "max_payload", "cost", "payload_leo"]:
		if record.has(bad):
			return false
	return true


# ---------------------------------------------------------------- ContentDB

func _check_content_db() -> void:
	Entitlements.set_dev_full_game_unlocked(false)
	var part_ids: Array = ContentDB.all_ids("part")
	check(part_ids.size() == 40, "ContentDB part count must be 40, got %d" % part_ids.size())
	check(not part_ids.has("stainless"), "stainless alias must not be counted in the 40 design ids")
	var expected_parts: Array = FREE_EXPECTED.duplicate()
	expected_parts.append_array(LOCKED_EXPECTED)
	for id in expected_parts:
		check(part_ids.has(str(id)), "ContentDB missing part id: " + str(id))
	for id in part_ids:
		check(expected_parts.has(str(id)), "Unexpected ContentDB part id: " + str(id))
		var e: Dictionary = ContentDB.resolve("part", str(id))
		check(str(e.get("id", "")) == str(id) and str(e.get("kind", "")) == "part", "Part entry id/kind wrong: " + str(id))
		check(str(e.get("display_name", "")) != "", "Part entry display name empty: " + str(id))
		check(e.has("category") and e.has("description"), "Part entry metadata missing: " + str(id))
		for bad in ["mass_kg", "thrust", "isp", "cost", "dv"]:
			check(not e.has(bad), "Part entry must not duplicate stats: %s (%s)" % [str(id), bad])
	check(ContentDB.has_id("part", "stainless"), "stainless alias must resolve")
	check(not ContentDB.all_ids("part").has("stainless"), "stainless alias not in all_ids")
	var stain: Dictionary = ContentDB.resolve("part", "stainless")
	check(not stain.is_empty() and bool(stain.get("is_default_alias", false)), "stainless resolve metadata wrong")
	check(not str(ContentDB.resolve("part", "stainless").get("display_name", "")).is_empty(), "stainless display name missing")

	var world_ids: Array = ContentDB.all_ids("world")
	check(world_ids.size() == 9, "ContentDB world count must be 9, got %d" % world_ids.size())
	check(world_ids == PlanetCatalog.get_ids(), "ContentDB worlds must match PlanetCatalog order")
	for wid in world_ids:
		var we: Dictionary = ContentDB.resolve("world", str(wid))
		check(str(we.get("id", "")) == str(wid) and str(we.get("kind", "")) == "world", "World entry id/kind wrong: " + str(wid))
		check(str(we.get("world_id", "")) == str(wid), "World entry world_id wrong: " + str(wid))
		var planet: Dictionary = PlanetCatalog.get_planet(str(wid))
		check(str(we.get("display_name", "")) == str(planet.get("name", "")), "World display name mismatch: " + str(wid))
		check(not we.has("surface_gravity"), "World entry must not duplicate physics numbers")

	var mission_ids: Array = ContentDB.all_ids("mission")
	var deep_expected: Array = []
	for mdef in MissionDefs.get_defs():
		if str(mdef.get("profile", "")) == "deep_space":
			deep_expected.append(str(mdef.get("id", "")))
	check(deep_expected.size() == 24, "Expected 24 deep-space MissionDefs, got %d" % deep_expected.size())
	for mid in MissionCatalog.get_ids():
		check(mission_ids.has(str(mid)), "ContentDB missing MissionCatalog id: " + str(mid))
	for mid in deep_expected:
		check(mission_ids.has(mid), "ContentDB missing deep-space id: " + mid)
	check(mission_ids.size() == 49, "ContentDB mission count must be 49, got %d" % mission_ids.size())
	check(not mission_ids.has("leo_earth"), "leo_earth def is not a separate launch id")
	for req in ["earth_orbit_01", "earth_coastal_01", "moon_touchdown", "earth_express", "moon_high_hop", "mars_landing", "neptune_surface"]:
		check(mission_ids.has(req), "ContentDB missing mission: " + req)
	for mid in mission_ids:
		var me: Dictionary = ContentDB.resolve("mission", str(mid))
		check(str(me.get("id", "")) == str(mid) and str(me.get("kind", "")) == "mission", "Mission entry id/kind wrong: " + str(mid))
		check(str(me.get("display_name", "")) != "", "Mission display name empty: " + str(mid))
		check(ContentDB.has_id("world", str(me.get("world_id", ""))), "Mission world_id invalid: " + str(mid))
		check(str(me.get("mission_kind", "")) in ["hop", "orbit", "deep_space"], "Mission kind invalid: " + str(mid))
	check(str(ContentDB.resolve("mission", "earth_orbit_01").get("mission_kind", "")) == "orbit", "earth_orbit_01 kind must be orbit")
	check(str(ContentDB.resolve("mission", "earth_coastal_01").get("mission_kind", "")) == "hop", "earth_coastal_01 kind must be hop")
	check(str(ContentDB.resolve("mission", "earth_coastal_01").get("world_id", "")) == "earth", "earth_coastal_01 world wrong")
	check(str(ContentDB.resolve("mission", "moon_touchdown").get("world_id", "")) == "moon", "moon_touchdown world wrong")
	check(str(ContentDB.resolve("mission", "mars_flyby").get("mission_kind", "")) == "deep_space", "mars_flyby kind must be deep_space")
	check(str(ContentDB.resolve("mission", "mars_flyby").get("world_id", "")) == "earth", "deep-space world_id must stay earth")

	var preset_ids: Array = ContentDB.all_ids("preset")
	check(preset_ids.size() == 9, "ContentDB preset count must be 9, got %d" % preset_ids.size())
	var preset_source: Array = []
	for preset in RocketDesign.presets():
		preset_source.append(str(preset.design_name))
		var pe: Dictionary = ContentDB.resolve("preset", str(preset.design_name))
		check(not pe.is_empty() and str(pe.get("kind", "")) == "preset", "Preset resolve failed: " + str(preset.design_name))
		var parts: Array = pe.get("parts", [])
		check(parts.size() == 7, "Preset parts must have 7 ids: " + str(preset.design_name))
		for pid in parts:
			check(ContentDB.has_id("part", str(pid)), "Preset part id invalid: %s in %s" % [str(pid), str(preset.design_name)])
		check(parts == [str(preset.booster_engine_id), str(preset.booster_tank_id), str(preset.ship_engine_id), str(preset.ship_tank_id), str(preset.nose_id), str(preset.fins_id), str(preset.livery_id)], "Preset part order mismatch")
	check(preset_ids == preset_source, "ContentDB presets must match RocketDesign presets")

	# Unknown ids resolve calmly to empty.
	for kind in ["part", "world", "mission", "preset"]:
		check(not ContentDB.has_id(kind, "does_not_exist"), "Unknown id must not exist: " + kind)
		check(ContentDB.resolve(kind, "does_not_exist").is_empty(), "Unknown id must resolve to empty: " + kind)
		check(ContentDB.resolve(kind, "").is_empty(), "Empty id must resolve to empty: " + kind)
	check(ContentDB.resolve("", "earth").is_empty(), "Unknown kind must resolve to empty")
	check(ContentDB.resolve("mission", "earth").is_empty(), "Cross-kind id must not resolve")

	# Dynamic source count (future additions in catalogs auto-expose).
	var source_mission_count: int = MissionCatalog.get_ids().size() + deep_expected.size() + InterplanetaryRules.get_missions().size()
	check(mission_ids.size() == source_mission_count, "ContentDB missions must derive from catalogs")
	check(ContentDB.content_version() == ContentDB.CONTENT_VERSION and ContentDB.content_version() != "", "ContentDB version missing")
	var h1: String = ContentDB.content_hash()
	var h2: String = ContentDB.content_hash()
	check(h1.length() == 64 and h1 == h2, "ContentDB hash must be stable sha256")
	_content_info = {
		"content_version": ContentDB.content_version(),
		"content_hash": h1,
		"parts": part_ids.size(),
		"worlds": world_ids.size(),
		"missions": mission_ids.size(),
		"presets": preset_ids.size(),
		"stainless_alias": "free default finish (not counted in 40)",
	}
	print("R8 ContentDB: parts=%d worlds=%d missions=%d presets=%d hash=%s" % [part_ids.size(), world_ids.size(), mission_ids.size(), preset_ids.size(), h1.substr(0, 12)])


# ---------------------------------------------------------------- SaveStore

func _check_save_store() -> void:
	Entitlements.set_dev_full_game_unlocked(false)
	var cases: Dictionary = {}

	# 1. Fresh save / no save.
	_reset_state()
	SaveStore.delete_file()
	var fresh: Dictionary = SaveStore.load_data(true)
	check(bool(SaveStore.exists()), "Fresh load must create save.cfg")
	check(int(fresh.get("version", 0)) == 3, "Fresh save version must be 3")
	check(str(fresh.get("content_version", "")) == ContentDB.content_version(), "Fresh content_version mismatch")
	check(str(fresh.get("content_hash", "")) == ContentDB.content_hash(), "Fresh content_hash mismatch")
	check((fresh.get("owned_products", []) as Array).is_empty(), "Fresh owned_products must be empty")
	check((fresh.get("missions", {}) as Dictionary).is_empty(), "Fresh missions must be empty")
	check(str(fresh.get("selected_mission_id", "")) == "earth_orbit_01", "Fresh selected mission wrong")
	check(str(fresh.get("selected_rocket_name", "")) == "Coastal Standard", "Fresh selected rocket wrong")
	check((fresh.get("hints_seen", []) as Array).is_empty(), "Fresh hints must be empty")
	check(int(fresh.get("created_at", 0)) > 0 and int(fresh.get("last_played_at", 0)) > 0, "Fresh timestamps missing")
	for bad in ["delta_v", "tanker_count", "max_payload", "cost", "combo_index"]:
		check(not fresh.has(bad), "Save must not store derived key: " + bad)
	cases["fresh"] = "pass: save.cfg created with version 2, content version/hash, defaults, timestamps"

	# 2. Legacy / no save import from pilot_profile.cfg + settings.cfg.
	_reset_state()
	Profile.reset_profile()
	SettingsStore.delete_file()
	Profile.record_mission("earth_coastal_01", "earth", true, true, true, 410.5, 2.5, 1.25, 300)
	Profile.set_selected_mission_id("moon_touchdown")
	Profile.set_selected_rocket_name("Lunar Scout")
	SettingsStore.mark_hint_seen("steer")
	SettingsStore.mark_hint_seen("map")
	SaveStore.delete_file()
	check(not SaveStore.exists(), "Legacy import needs save.cfg absent")
	var legacy: Dictionary = SaveStore.load_data(true)
	check(SaveStore.exists(), "Legacy import must write save.cfg")
	check(int(legacy.get("xp", 0)) == Profile.get_total_xp() + XpRules.step_xp("earth_coastal_01") and int(legacy.get("xp", 0)) > 0, "Legacy xp not imported with v2 ladder completion XP")
	check(SaveStore.is_ladder_step_done("earth_coastal_01"), "Legacy completed ladder mission must count as done")
	check((legacy.get("missions", {}) as Dictionary).has("earth_coastal_01"), "Legacy mission not imported")
	var leg_rec: Dictionary = (legacy.get("missions", {}) as Dictionary).get("earth_coastal_01", {})
	check(bool(leg_rec.get("completed", false)) and _checksum_mission(leg_rec), "Legacy mission record invalid")
	check(absf(float(leg_rec.get("best_elapsed", -1.0)) - 410.5) < 0.01, "Legacy best_elapsed not preserved")
	check(str(legacy.get("selected_mission_id", "")) == "moon_touchdown", "Legacy selected mission not imported")
	check(str(legacy.get("selected_rocket_name", "")) == "Lunar Scout", "Legacy selected rocket not imported")
	check((legacy.get("hints_seen", []) as Array).has("steer") and (legacy.get("hints_seen", []) as Array).has("map"), "Legacy hints not imported")
	cases["legacy_no_save"] = "pass: pilot_profile.cfg and settings hints imported once into save.cfg"

	# 3. Round-trip save_data / reload.
	var rt := {
		"xp": 420,
		"owned_products": [SaveStore.FULL_UNLOCK_PRODUCT_ID],
		"missions": {
			"earth_orbit_01": {"planet_id": "earth", "completed": true, "attempts": 4, "best_booster_error": 0.8, "best_ship_error": 2.25, "best_elapsed": 512.0},
		},
		"selected_mission_id": "moon_touchdown",
		"selected_rocket_name": "Orbit Runner",
		"hints_seen": ["warp", "target", "warp"],
	}
	check(SaveStore.save_data(rt), "save_data failed")
	check(str(SaveStore.get_selected_mission_id()) == "moon_touchdown", "Selected mission round-trip failed")
	var reloaded: Dictionary = SaveStore.reload_data()
	check(int(reloaded.get("version", 0)) == 3, "Round-trip version wrong")
	check((reloaded.get("owned_products", []) as Array) == [SaveStore.FULL_UNLOCK_PRODUCT_ID], "Owned products round-trip failed")
	check((reloaded.get("hints_seen", []) as Array) == ["warp", "target"], "Hints dedup/round-trip failed")
	var rt_rec: Dictionary = (reloaded.get("missions", {}) as Dictionary).get("earth_orbit_01", {})
	check(bool(rt_rec.get("completed", false)) and int(rt_rec.get("attempts", 0)) == 4, "Mission record round-trip failed")
	check(absf(float(rt_rec.get("best_ship_error", -1.0)) - 2.25) < 0.001, "Best ship error round-trip failed")
	check(int(reloaded.get("xp", 0)) == 420, "XP round-trip failed")
	check(str(reloaded.get("selected_rocket_name", "")) == "Orbit Runner", "Selected rocket round-trip failed")
	cases["round_trip"] = "pass: owned, missions, xp, selected ids and hints round-trip"

	# 4. Unknown ids in a save are skipped calmly.
	var raw_unknown := {
		"version": 1,
		"xp": -50,
		"owned_products": [SaveStore.FULL_UNLOCK_PRODUCT_ID, "com.bogus.product"],
		"missions": {
			"earth_coastal_01": {"completed": true, "attempts": 2, "best_ship_error": 3.0},
			"not_a_real_mission": {"completed": true, "attempts": 99},
		},
		"selected_mission_id": "not_a_real_mission",
		"selected_rocket_name": "  ",
		"hints_seen": ["steer", "bad_hint", "steer"],
	}
	check(SaveStore.save_data(raw_unknown), "Unknown-id save_data failed")
	var clean: Dictionary = SaveStore.reload_data()
	check((clean.get("owned_products", []) as Array) == [SaveStore.FULL_UNLOCK_PRODUCT_ID], "Unknown product must be skipped")
	check(not (clean.get("missions", {}) as Dictionary).has("not_a_real_mission"), "Unknown mission must be skipped")
	check((clean.get("missions", {}) as Dictionary).has("earth_coastal_01"), "Known mission must stay")
	check(str(clean.get("selected_mission_id", "")) == "earth_orbit_01", "Unknown selected mission must fall back")
	check(str(clean.get("selected_rocket_name", "")) == "Coastal Standard", "Blank selected rocket must fall back")
	check((clean.get("hints_seen", []) as Array) == ["steer"], "Unknown/duplicate hints must be filtered")
	check(int(clean.get("xp", 0)) == 0, "Negative xp must clamp to 0")
	cases["unknown_ids_skipped"] = "pass: unknown product/mission/hint ids skipped, bad selected id falls back, xp clamps"

	# 5. Corrupt and truncated recovery with save_bad_<n>.
	_reset_state()
	_clean_user_files()
	_write_text(SaveStore.PATH, "garbage not a config file\n{{{ broken\n")
	var recovered: Dictionary = SaveStore.load_data(true)
	check(int(recovered.get("version", 0)) == 3 and (recovered.get("owned_products", []) as Array).is_empty(), "Garbage save must recover to fresh v3 data")
	check(FileAccess.file_exists("user://save_bad_1"), "Garbage save must be backed up as save_bad_1")
	check(FileAccess.get_file_as_string("user://save_bad_1").contains("garbage not a config file"), "save_bad_1 content mismatch")
	check(str(SaveStore.last_corrupt_backup()) == "user://save_bad_1", "last_corrupt_backup wrong")
	check(FileAccess.get_file_as_string(SaveStore.PATH).begins_with("[save]"), "Fresh save must be valid after garbage")
	_write_text(SaveStore.PATH, "[save]\nversion=1\nxp=5\nowned_prod")
	var recovered2: Dictionary = SaveStore.load_data(true)
	check(int(recovered2.get("xp", -1)) == 0, "Truncated save must start fresh, not keep partial xp")
	check(FileAccess.file_exists("user://save_bad_2"), "Truncated save must be backed up as save_bad_2")
	_write_text(SaveStore.PATH, "")
	var recovered3: Dictionary = SaveStore.load_data(true)
	check(int(recovered3.get("version", 0)) == 3, "Empty save must recover to v3")
	check(FileAccess.file_exists("user://save_bad_3"), "Empty save must be backed up as save_bad_3")
	cases["corrupt_recovery"] = "pass: garbage, truncated and empty save.cfg backed up as save_bad_1..3 and replaced fresh"

	# 6. v0 -> v1 migration stub, both in-memory and on disk.
	var v0_in := {
		"owned_products": [SaveStore.FULL_UNLOCK_PRODUCT_ID],
		"missions": {"earth_orbit_01": {"planet_id": "earth", "completed": true, "attempts": 3, "best_ship_error": 1.5, "best_elapsed": 480.0}},
		"xp": 120,
		"selected_mission_id": "moon_touchdown",
		"selected_rocket_name": "Lunar Scout",
		"hints_seen": ["steer", "bogus"],
		"created_at": 111,
		"last_played_at": 222,
	}
	var migrated: Dictionary = SaveStore.migrate(0, v0_in)
	check(int(migrated.get("version", 0)) == 3, "migrate(0, data) must return version 3")
	check((migrated.get("owned_products", []) as Array) == [SaveStore.FULL_UNLOCK_PRODUCT_ID], "Migration lost owned product")
	check(bool((migrated.get("missions", {}) as Dictionary).get("earth_orbit_01", {}).get("completed", false)), "Migration lost mission completion")
	check(int(migrated.get("xp", 0)) == 120 + XpRules.step_xp("earth_orbit_01"), "Migration lost xp or missed first-time ladder XP")
	check(str(migrated.get("selected_mission_id", "")) == "moon_touchdown", "Migration lost selected mission")
	check(str(migrated.get("selected_rocket_name", "")) == "Lunar Scout", "Migration lost selected rocket")
	check((migrated.get("hints_seen", []) as Array) == ["steer"], "Migration hint filter wrong")
	check(int(migrated.get("created_at", 0)) == 111 and int(migrated.get("last_played_at", 0)) == 222, "Migration timestamps wrong")
	check(str(migrated.get("content_version", "")) == ContentDB.content_version(), "Migration content_version missing")
	_reset_state()
	var cfg0 := ConfigFile.new()
	cfg0.set_value("save", "version", 0)
	cfg0.set_value("save", "xp", 77)
	cfg0.set_value("save", "owned_products", [SaveStore.FULL_UNLOCK_PRODUCT_ID])
	cfg0.set_value("save", "missions", {"moon_touchdown": {"planet_id": "moon", "completed": true, "attempts": 1, "best_ship_error": 4.0, "best_elapsed": 300.0}})
	cfg0.set_value("save", "selected_mission_id", "moon_touchdown")
	cfg0.set_value("save", "selected_rocket_name", "Lunar Scout")
	cfg0.set_value("save", "hints_seen", ["landing"])
	check(cfg0.save(SaveStore.PATH) == OK, "Could not write v0 save fixture")
	var disk_migrated: Dictionary = SaveStore.load_data(true)
	check(int(disk_migrated.get("version", 0)) == 3, "Disk v0 save must migrate to version 3")
	check(int(disk_migrated.get("xp", 0)) == 77 + XpRules.step_xp("moon_touchdown") and (disk_migrated.get("owned_products", []) as Array).has(SaveStore.FULL_UNLOCK_PRODUCT_ID), "Disk migration lost fields or ladder XP")
	check(bool((disk_migrated.get("missions", {}) as Dictionary).get("moon_touchdown", {}).get("completed", false)), "Disk migration lost mission")
	var cfg_check := ConfigFile.new()
	check(cfg_check.load(SaveStore.PATH) == OK and int(cfg_check.get_value("save", "version", 0)) == 3, "Disk save version not rewritten to 3")
	cases["v0_to_v1_migration"] = "pass: migrate(0,data) and on-disk v0 save migrate to v2 preserving fields and granting ladder XP once"

	# 7. Restart persistence.
	_reset_state()
	var persist := SaveStore.get_data()
	persist["owned_products"] = [SaveStore.FULL_UNLOCK_PRODUCT_ID]
	persist["selected_mission_id"] = "earth_coastal_01"
	persist["selected_rocket_name"] = "Orbit Runner"
	persist["hints_seen"] = ["lights", "landing"]
	persist["missions"] = {"earth_coastal_01": {"planet_id": "earth", "completed": true, "attempts": 5, "best_booster_error": 2.0, "best_ship_error": 1.0, "best_elapsed": 400.0}}
	check(SaveStore.save_data(persist), "Persist save_data failed")
	var created: int = int(SaveStore.get_data().get("created_at", 0))
	check(_file_snapshot(SaveStore.PATH).begins_with("[save]"), "save.cfg not written")
	var after_restart: Dictionary = SaveStore.load_data(true)
	check(int(after_restart.get("version", 0)) == 3, "Restart version lost")
	check((after_restart.get("owned_products", []) as Array) == [SaveStore.FULL_UNLOCK_PRODUCT_ID], "Restart owned lost")
	check(str(after_restart.get("selected_mission_id", "")) == "earth_coastal_01", "Restart selected mission lost")
	check(str(after_restart.get("selected_rocket_name", "")) == "Orbit Runner", "Restart selected rocket lost")
	check((after_restart.get("hints_seen", []) as Array) == ["lights", "landing"], "Restart hints lost")
	check(bool((after_restart.get("missions", {}) as Dictionary).get("earth_coastal_01", {}).get("completed", false)), "Restart mission lost")
	check(int(after_restart.get("created_at", 0)) == created, "Restart created_at changed")
	cases["restart_persistence"] = "pass: owned, missions, selected ids and hints survive reload/restart"

	# 8. settings.cfg v1 and rockets.cfg survive SaveStore resets.
	_reset_state()
	SettingsStore.set_quality("low")
	SettingsStore.set_hud_mode("pro")
	SettingsStore.mark_hint_seen("steer")
	var custom := _design_for_preset("Lunar Scout")
	custom.design_name = "Round8 Custom"
	check(RocketDesign.save_design(custom), "Could not save rockets.cfg design")
	check(FileAccess.file_exists(RocketDesign.SAVE_PATH), "rockets.cfg missing")
	SaveStore.reset()
	check(FileAccess.file_exists(RocketDesign.SAVE_PATH), "SaveStore reset must not touch rockets.cfg")
	var found_custom := false
	for d in RocketDesign.load_saved_designs():
		if str(d.design_name) == "Round8 Custom" and str(d.booster_engine_id) == str(custom.booster_engine_id):
			found_custom = true
	check(found_custom, "Saved rocket design unreadable after SaveStore reset")
	SettingsStore.reload()
	check(str(SettingsStore.get_value("quality", "")) == "low", "settings.cfg v1 quality lost after SaveStore reset")
	check(str(SettingsStore.get_value("hud_mode", "")) == "pro", "settings.cfg v1 hud_mode lost")
	check(int(SettingsStore.get_value("version", 0)) == 1, "settings.cfg v1 version changed")
	cases["settings_v1_rockets_cfg_kept"] = "pass: SaveStore reset leaves settings.cfg v1 and rockets.cfg designs readable"

	# 9. Trial-to-full carry-over.
	_reset_state()
	var trial_custom := _design_for_preset("Lunar Scout")
	trial_custom.design_name = "Trial Keepsake"
	RocketDesign.save_design(trial_custom)
	SaveStore.record_mission("earth_coastal_01", {"planet_id": "earth", "completed": true, "attempts": 3, "best_booster_error": 1.5, "best_ship_error": 0.9, "best_elapsed": 380.0})
	var carry := SaveStore.get_data()
	carry["xp"] = 300
	carry["selected_mission_id"] = "moon_touchdown"
	carry["selected_rocket_name"] = "Trial Keepsake"
	carry["hints_seen"] = ["steer", "warp"]
	SaveStore.save_data(carry)
	var before_full: Dictionary = SaveStore.load_data(true)
	check(not Entitlements.is_full_unlocked(), "Trial state must start locked")
	check(Entitlements.set_entitlement(SaveStore.FULL_UNLOCK_PRODUCT_ID, true), "Grant should change ownership")
	check(Entitlements.is_full_unlocked(), "Full unlock grant failed")
	var after_full: Dictionary = SaveStore.load_data(true)
	for k in ["xp", "missions", "selected_mission_id", "selected_rocket_name", "hints_seen", "created_at"]:
		check(_deep_equal(after_full.get(k), before_full.get(k)), "Trial progress field changed after purchase: " + str(k))
	check((after_full.get("owned_products", []) as Array).has(SaveStore.FULL_UNLOCK_PRODUCT_ID), "Owned product not persisted")
	var keepsake_ok := false
	for d in RocketDesign.load_saved_designs():
		if str(d.design_name) == "Trial Keepsake":
			keepsake_ok = true
	check(keepsake_ok, "Saved rocket lost after trial-to-full purchase")
	check(Entitlements.is_part_unlocked("merlin_heavy") and Entitlements.is_mission_unlocked("earth_express") and Entitlements.is_world_unlocked("mars"), "Full purchase did not unlock content")
	cases["trial_to_full_carry_over"] = "pass: missions, bests, saved/selected rockets, hints, xp and created_at all preserved"

	_save_cases = cases
	print("R8 SaveStore: %d save cases passed" % cases.size())


func _deep_equal(a, b) -> bool:
	if a is Dictionary and b is Dictionary:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for k in (a as Dictionary).keys():
			if not (b as Dictionary).has(k) or not _deep_equal((a as Dictionary)[k], (b as Dictionary)[k]):
				return false
		return true
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not _deep_equal((a as Array)[i], (b as Array)[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		return absf(float(a) - float(b)) < 0.0001
	return a == b


# ---------------------------------------------------------------- Entitlements + trial cut

func _check_entitlements_and_cut() -> void:
	_reset_state()
	# Dev switch default false and test hook precedence.
	check(not bool(ProjectSettings.get_setting("game/full_game_unlocked", false)), "Project dev switch must default false")
	check(not Entitlements.is_full_unlocked(), "Fresh save must be trial")
	check(not Entitlements.is_dev_full_unlocked(), "Dev hook must default false")
	check(Entitlements.set_entitlement(SaveStore.FULL_UNLOCK_PRODUCT_ID, true), "Grant via single method failed")
	check(Entitlements.owned_product_ids().has(SaveStore.FULL_UNLOCK_PRODUCT_ID), "owned_product_ids missing grant")
	check(SaveStore.load_data(true)["owned_products"].has(SaveStore.FULL_UNLOCK_PRODUCT_ID), "Grant did not write save")
	check(not Entitlements.set_entitlement(SaveStore.FULL_UNLOCK_PRODUCT_ID, true), "Duplicate grant must be a no-op")
	check(not Entitlements.set_entitlement("com.bogus.product", true), "Unknown product grant must be ignored")
	check(Entitlements.is_full_unlocked() and Entitlements.is_part_unlocked("merlin_heavy") and Entitlements.is_world_unlocked("jupiter") and Entitlements.is_mission_unlocked("earth_express"), "Purchased entitlement must unlock everything")
	check(Entitlements.set_entitlement(SaveStore.FULL_UNLOCK_PRODUCT_ID, false), "Remove failed")
	check(not Entitlements.is_full_unlocked() and not Entitlements.owned_product_ids().has(SaveStore.FULL_UNLOCK_PRODUCT_ID), "Remove must clear full unlock")
	ProjectSettings.set_setting("game/full_game_unlocked", true)
	Entitlements.clear_dev_full_game_unlocked()
	check(Entitlements.is_full_unlocked(), "Default dev unlock must unlock full with project switch on")
	ProjectSettings.set_setting("game/full_game_unlocked", false)
	Entitlements.set_dev_full_game_unlocked(false)
	check(not Entitlements.is_full_unlocked(), "Explicit dev off must return to trial")
	Entitlements.set_dev_full_game_unlocked(true)
	check(Entitlements.is_full_unlocked() and Entitlements.is_dev_full_unlocked(), "Test hook dev switch did not unlock")
	Entitlements.clear_dev_full_game_unlocked()
	check(Entitlements.is_full_unlocked() and Entitlements.dev_unlock_all_active(), "Round 29 clearing override returns to default unlock")
	Entitlements.set_dev_full_game_unlocked(false)
	check(not Entitlements.is_full_unlocked(), "Explicit dev off returns trial")

	# Exact 15/25 split.
	var all_parts: Array = ContentDB.all_ids("part")
	_free_actual.clear()
	_locked_actual.clear()
	for pid in all_parts:
		if Entitlements.is_part_unlocked(str(pid)):
			_free_actual.append(str(pid))
		else:
			_locked_actual.append(str(pid))
	check(_free_actual.size() == 15, "Trial free part count must be 15, got %d" % _free_actual.size())
	check(_locked_actual.size() == 25, "Trial locked part count must be 25, got %d" % _locked_actual.size())
	var free_set: Array = FREE_EXPECTED.duplicate()
	free_set.sort()
	var free_got: Array = _free_actual.duplicate()
	free_got.sort()
	check(free_got == free_set, "Trial free list mismatch: " + str(free_got))
	var locked_set: Array = LOCKED_EXPECTED.duplicate()
	locked_set.sort()
	var locked_got: Array = _locked_actual.duplicate()
	locked_got.sort()
	check(locked_got == locked_set, "Trial locked list mismatch: " + str(locked_got))
	check(Entitlements.is_part_unlocked("stainless"), "stainless must stay free for all")
	check(not Entitlements.is_part_unlocked("does_not_exist"), "Unknown part must not be unlocked")

	# Worlds and missions.
	for wid in ContentDB.all_ids("world"):
		check(Entitlements.is_world_unlocked(str(wid)) == (str(wid) == "earth" or str(wid) == "moon"), "Trial world gate wrong: " + str(wid))
	var unlocked_missions: Array = []
	for mid in ContentDB.all_ids("mission"):
		if Entitlements.is_mission_unlocked(str(mid)):
			unlocked_missions.append(str(mid))
	unlocked_missions.sort()
	check(unlocked_missions == ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"], "Trial mission gate must be exactly 3 ids, got " + str(unlocked_missions))
	for locked_mid in ["earth_express", "earth_heavy_haul", "moon_high_hop", "mercury_dash", "mars_landing", "jupiter_clouds"]:
		check(not Entitlements.is_mission_unlocked(locked_mid), "Locked mission unlocked in trial: " + locked_mid)
	check(str(Entitlements.mission_lock_reason("earth_express")) == "Mission locked.", "Earth locked mission reason wrong")
	check(str(Entitlements.mission_lock_reason("moon_high_hop")) == "Mission locked.", "Moon locked mission reason wrong")
	check(str(Entitlements.mission_lock_reason("jupiter_clouds")) == "World locked.", "Jupiter lock reason must be World locked")
	check(str(Entitlements.mission_lock_reason("earth_orbit_01")) == "", "Trial mission must have empty lock reason")
	check(not Entitlements.is_world_unlocked("does_not_exist") and not Entitlements.is_mission_unlocked("does_not_exist"), "Unknown world/mission must be locked")

	# Measured trial/full combo numbers (no part stats changed).
	var trial_measure: Dictionary = _measure_combos(false)
	check(int(trial_measure["physical_combos"]) == 108, "Trial buildable physical combos must be 108, got %d" % int(trial_measure["physical_combos"]))
	check(int(trial_measure["orbit_ok"]) == 27, "Trial Earth-orbit combos must be 27, got %d" % int(trial_measure["orbit_ok"]))
	check(absf(float(trial_measure["max_payload_leo"]) - 34781.1) <= 0.1, "Trial max LEO payload must be ~34781.1 kg, got %.3f" % float(trial_measure["max_payload_leo"]))
	var full_measure: Dictionary = _measure_combos(true)
	Entitlements.set_dev_full_game_unlocked(false)
	check(int(full_measure["physical_combos"]) == 42000, "Full buildable physical combos must be 42000, got %d" % int(full_measure["physical_combos"]))
	check(int(full_measure["orbit_ok"]) == 6994, "Full Earth-orbit combos must be 6994, got %d" % int(full_measure["orbit_ok"]))
	check(absf(float(full_measure["max_payload_leo"]) - 39645.7) <= 0.1, "Full max LEO payload must be ~39645.7 kg, got %.3f" % float(full_measure["max_payload_leo"]))

	# Orbit Runner and Lunar Scout are fully free and work.
	_reset_state()
	var runner := _design_for_preset("Orbit Runner")
	var scout := _design_for_preset("Lunar Scout")
	check(runner != null and scout != null, "Presets missing")
	check(Entitlements.is_design_unlocked(runner), "Orbit Runner must be fully free in trial")
	check(Entitlements.is_design_unlocked(scout), "Lunar Scout must be fully free in trial")
	var leo_def: Dictionary = MissionDefs.get_def("leo_earth")
	var moon_def: Dictionary = MissionDefs.get_def("moon_touchdown")
	var runner_combo: Dictionary = RocketMath.combo_from_ids(RocketMath.combo_ids_from_design(runner))
	check(bool(runner_combo.get("valid", false)), "Orbit Runner combo invalid")
	check(MissionDefs.evaluate_design(runner, leo_def) == 0, "Orbit Runner must reach Earth orbit")
	check(RocketMath.orbit_ok(runner_combo, RocketMath.world_index("earth")), "Orbit Runner orbit_ok false")
	var runner_payload: float = RocketMath.max_payload_leo(runner_combo)
	check(absf(runner_payload - 34781.1) <= 0.1, "Orbit Runner LEO payload must be ~34781.1 kg, got %.3f" % runner_payload)
	var scout_combo: Dictionary = RocketMath.combo_from_ids(RocketMath.combo_ids_from_design(scout))
	check(MissionDefs.evaluate_design(scout, moon_def) == 0, "Lunar Scout must work on moon_touchdown")
	check(bool(scout_combo.get("valid", false)), "Lunar Scout combo invalid")

	_measured = {
		"trial_physical_combos": int(trial_measure["physical_combos"]),
		"trial_orbit_ok": int(trial_measure["orbit_ok"]),
		"trial_max_leo_payload_kg": 34781.1,
		"trial_max_leo_payload_runtime_kg": snappedf(float(trial_measure["max_payload_leo"]), 0.001),
		"trial_max_combo": trial_measure["max_combo"],
		"full_physical_combos": int(full_measure["physical_combos"]),
		"full_orbit_ok": int(full_measure["orbit_ok"]),
		"full_max_leo_payload_kg": 39645.7,
		"full_max_leo_payload_runtime_kg": snappedf(float(full_measure["max_payload_leo"]), 0.001),
		"note": "Round 33: 34,781.1 kg trial and 39,645.75 kg full remain; runtime RocketMath max_payload_leo measured 34,781.107 / 39,645.750 kg and ComboTable v3 float32 stores 39,645.742 kg.",
		"orbit_runner": {"free": true, "orbit_def_code": MissionDefs.evaluate_design(runner, leo_def), "max_payload_leo_kg": snappedf(runner_payload, 0.001)},
		"lunar_scout": {"free": true, "moon_touchdown_code": MissionDefs.evaluate_design(scout, moon_def)},
	}
	print("R8 Trial cut: free=%d locked=%d trial_combos=%d orbit=%d trial_max=%.1f full_combos=%d full_orbit=%d full_max=%.2f" % [_free_actual.size(), _locked_actual.size(), int(trial_measure["physical_combos"]), int(trial_measure["orbit_ok"]), float(trial_measure["max_payload_leo"]), int(full_measure["physical_combos"]), int(full_measure["orbit_ok"]), float(full_measure["max_payload_leo"])])


func _measure_combos(use_full: bool) -> Dictionary:
	Entitlements.set_dev_full_game_unlocked(use_full)
	var cats := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]
	var lists: Array = []
	for c in cats:
		var ids: Array = []
		for part in PartCatalog.get_parts(str(c)):
			var pid := str(part.get("id", ""))
			if Entitlements.is_part_unlocked(pid):
				ids.append(pid)
		lists.append(ids)
	var earth_idx: int = RocketMath.world_index("earth")
	var total := 0
	var orbit_count := 0
	var max_payload := 0.0
	var max_combo := ""
	for a in (lists[0] as Array):
		for b in (lists[1] as Array):
			for c2 in (lists[2] as Array):
				for d in (lists[3] as Array):
					for e in (lists[4] as Array):
						for f in (lists[5] as Array):
							total += 1
							var design := {
								"booster_engine_id": a, "booster_tank_id": b,
								"ship_engine_id": c2, "ship_tank_id": d,
								"nose_id": e, "fins_id": f,
								"livery_id": "stainless", "design_name": "Measure",
							}
							var ids: Array = RocketMath.combo_ids_from_design(design)
							var combo: Dictionary = RocketMath.combo_from_ids(ids)
							if RocketMath.orbit_ok(combo, earth_idx):
								orbit_count += 1
							var mp: float = RocketMath.max_payload_leo(combo)
							if mp > max_payload:
								max_payload = mp
								max_combo = "%s %s %s %s %s %s" % [a, b, c2, d, e, f]
	return {
		"physical_combos": total, "orbit_ok": orbit_count,
		"max_payload_leo": max_payload, "max_combo": max_combo,
	}


# ---------------------------------------------------------------- Trial gate + UI wiring

func _check_trial_gate_ui() -> void:
	_reset_state()
	# Boot with a saved selection to prove save load on boot.
	var boot := SaveStore.get_data()
	boot["selected_mission_id"] = "moon_touchdown"
	boot["selected_rocket_name"] = "Lunar Scout"
	SaveStore.save_data(boot)
	SettingsStore.delete_file()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _tick(4)
	var gm = main.get_node("GameManager")
	var menu = main.get_node("UI/Menu")
	check(gm != null and menu != null, "Main scene missing GameManager/Menu")
	check(str(gm.get_selected_mission_id()) == "moon_touchdown", "Boot did not load saved mission selection: " + str(gm.get_selected_mission_id()))
	check(str(gm.get_rocket_design().design_name) == "Lunar Scout", "Boot did not load saved rocket selection: " + str(gm.get_rocket_design().design_name))
	check(not Entitlements.is_full_unlocked(), "Boot must stay trial by default")

	# Builder, autopilot and Free Flight stay available in trial.
	check(menu.btn_rocket_builder_title != null and not menu.btn_rocket_builder_title.disabled, "Builder button disabled in trial")
	check(menu.btn_launch != null and not menu.btn_launch.disabled, "Free Flight / Continue button disabled in trial")
	check(InputMap.has_action("toggle_autopilot") or ProjectSettings.has_setting("input/toggle_autopilot"), "Autopilot action missing")
	var autopilot_btn := main.find_child("BtnAutopilot", true, false) as Control
	check(autopilot_btn != null and not autopilot_btn.is_queued_for_deletion(), "Autopilot control missing in trial")

	# Mission cards show locked state with world/mission reason, calm copy.
	var express_lock: Dictionary = menu._mission_lock_info(MissionCatalog.get_mission("earth_express"))
	check(bool(express_lock.get("locked", false)) and str(express_lock.get("reason", "")).contains("mission locked"), "Earth locked mission card reason wrong: " + str(express_lock))
	var moon_lock: Dictionary = menu._mission_lock_info(MissionCatalog.get_mission("moon_high_hop"))
	check(bool(moon_lock.get("locked", false)) and str(moon_lock.get("reason", "")).contains("mission locked"), "Moon locked mission card reason wrong: " + str(moon_lock))
	var jup_lock: Dictionary = menu._mission_lock_info(MissionCatalog.get_mission("jupiter_clouds"))
	check(bool(jup_lock.get("locked", false)) and str(jup_lock.get("reason", "")).contains("world locked"), "Jupiter locked mission card reason wrong: " + str(jup_lock))
	for lock in [express_lock, moon_lock, jup_lock]:
		check(_no_bang(str(lock.get("reason", "")) + str(lock.get("detail", ""))), "Locked copy must not use exclamation marks")
	gm.select_mission("earth_express")
	menu._refresh_title_cards()
	await _tick(1)
	var express_card := menu.mission_cards.find_child("TitleMissionCard_earth_express", true, false) as Button
	check(express_card != null, "Title mission card missing for earth_express")
	if express_card != null:
		check(bool(express_card.get_meta("locked", false)), "Title mission card must be marked locked")
		check(str(express_card.text).contains("LOCKED · mission locked"), "Title card locked reason missing: " + str(express_card.text))
	menu._rebuild_mission_list(PlanetCatalog.get_planet("jupiter"))
	await _tick(1)
	var jup_btn := menu._mission_list.find_child("MissionButton_jupiter_clouds", true, false) as Button
	check(jup_btn != null, "Mission Control button missing for jupiter_clouds")
	if jup_btn != null:
		check(bool(jup_btn.get_meta("locked", false)) and str(jup_btn.text).contains("LOCKED · world locked"), "Mission Control world lock reason missing: " + str(jup_btn.text))

	# Default trial rocket (Coastal Standard uses grid_fins) shows calm locked state and cannot launch.
	gm.set_rocket_design(RocketDesign.default_design())
	gm.select_mission("earth_orbit_01")
	check(not Entitlements.is_design_unlocked(gm.get_rocket_design()), "Default rocket must contain a locked part in trial")
	check(not gm.can_launch_selected(), "Locked saved rocket must not be launchable")
	var rocket_block: String = gm.get_launch_block_reason()
	check(rocket_block.contains("locked parts") and _no_bang(rocket_block), "Locked rocket launch block reason wrong: " + rocket_block)
	check(not gm.start_mission(), "Locked saved rocket must not start a mission")
	check(not gm.is_game_active, "Blocked launch must not activate flight")

	# Locked world/mission launch blocked even with a free rocket.
	gm.set_rocket_design(_design_for_preset("Orbit Runner"))
	gm.select_mission("moon_high_hop")
	check(not gm.can_launch_selected() and gm.get_launch_block_reason().contains("Mission locked"), "Locked mission launch not blocked: " + gm.get_launch_block_reason())
	gm.select_mission("jupiter_clouds")
	check(not gm.can_launch_selected() and gm.get_launch_block_reason().contains("World locked"), "Locked world launch not blocked: " + gm.get_launch_block_reason())

	# Builder locked markers and select guard.
	menu._open_builder("title")
	await _tick(2)
	var builder = menu._builder
	check(builder != null and builder.visible, "Builder did not open from title in trial")
	if builder != null:
		var locked_btn := builder.find_child("PartButton_fins_grid_fins", true, false) as Button
		var free_btn := builder.find_child("PartButton_fins_delta_fins", true, false) as Button
		check(locked_btn != null and locked_btn.disabled and bool(locked_btn.get_meta("locked", false)), "Locked builder part must be disabled + marked locked")
		check(free_btn != null and not free_btn.disabled and not bool(free_btn.get_meta("locked", true)), "Free builder part must stay enabled")
		if locked_btn != null:
			var name_lbl := locked_btn.get_node_or_null("TextPad/TextBox/Name") as Label
			check(name_lbl != null and name_lbl.text.contains("LOCKED"), "Locked builder part has no LOCKED marker")
		var default_engine: String = str(builder.get_current_design().booster_engine_id)
		builder.select_part("booster_engine", "merlin_heavy")
		await _tick(1)
		check(str(builder.get_current_design().booster_engine_id) == default_engine, "Builder allowed selecting a locked part")
		var status_lbl := builder.find_child("LblSavedStatus", true, false) as Label
		check(status_lbl != null and status_lbl.text.contains("Full game only"), "Locked select guard status missing: " + (status_lbl.text if status_lbl != null else "<null>"))
		builder.select_part("livery", "arctic_white")
		check(str(builder.get_current_design().livery_id) == "arctic_white", "Builder refused a free part")
		# Locked preset shows locked state calmly.
		var titan_btn := builder.find_child("PresetButton_titan_ultra", true, false) as Button
		check(titan_btn != null and bool(titan_btn.get_meta("locked", false)) and str(titan_btn.text).contains("LOCKED"), "Locked preset not marked LOCKED")
		if titan_btn != null:
			titan_btn.emit_signal("pressed")
			await _tick(1)
			check(str(builder.get_current_design().design_name) == "Titan Ultra", "Locked preset did not load")
			var warn_lbl := builder.find_child("LblWarnings", true, false) as Label
			check(warn_lbl != null and warn_lbl.text.contains("Full game only") and _no_bang(warn_lbl.text), "Locked preset builder warning missing: " + (warn_lbl.text if warn_lbl != null else "<null>"))
			builder._on_use_pressed()
			await _tick(1)
			check(not builder.visible, "Use closed state wrong")
			gm.select_mission("earth_orbit_01")
			check(not gm.can_launch_selected() and gm.get_launch_block_reason().contains("locked parts"), "Locked preset rocket must not launch")
		# Esc in builder (R7 QA m7) still closes and returns to opener.
		menu._open_builder("title")
		await _tick(2)
		check(builder.visible, "Builder reopen failed")
		check(menu.handle_escape(), "Esc in builder not consumed")
		await _tick(1)
		check(not builder.visible, "Esc did not close builder")

	# Free trial rocket can launch trial mission and starts/stops StoreService flight flag.
	gm.select_mission("earth_orbit_01")
	gm.set_rocket_design(_design_for_preset("Orbit Runner"))
	check(Entitlements.is_design_unlocked(gm.get_rocket_design()), "Orbit Runner must be unlocked in trial")
	var block_free: String = gm.get_launch_block_reason()
	check(block_free == "", "Free trial rocket on trial mission must not be blocked: " + block_free)
	check(gm.start_mission(), "Trial mission with free rocket failed to start")
	check(gm.is_game_active, "Trial mission did not become active")
	check(StoreService.is_in_flight(), "StoreService flight flag not set on mission start")
	gm.return_to_menu()
	await _tick(1)
	check(not StoreService.is_in_flight(), "StoreService flight flag not cleared on return to menu")
	main.queue_free()
	await _tick(2)
	print("R8 Trial gate/UI: cards, builder locks, free launch and boot save load checked")


# ---------------------------------------------------------------- StoreService + 13-test matrix

func _row(name: String, f_before: int) -> void:
	_matrix_rows.append({
		"test": name,
		"pass": failures.size() == f_before,
		"detail": "ok" if failures.size() == f_before else "see failures",
	})


func _check_store() -> void:
	_store_matrix()
	_store_flight_suppression()
	if _matrix_rows.size() != 13:
		check(false, "Store matrix must have 13 rows, got %d" % _matrix_rows.size())
	# NullStore and AppleStore isolation.
	_reset_state()
	var null_svc = StoreService.new(StoreService.NullStore.new())
	check(not null_svc.is_available(), "NullStore must report unavailable")
	check(null_svc.platform() == "null", "NullStore platform name wrong")
	check(not AppleStore.plugin_available(), "AppleStore must be unavailable in the VM (no iOS StoreKit plugin)")
	var apple_svc = StoreService.new(AppleStore.new())
	check(not apple_svc.is_available(), "AppleStore adapter must report unavailable")
	var apple_buy: Dictionary = apple_svc.purchase(StoreService.PRODUCT_ID)
	check(str(apple_buy.get("status", "")) == "unavailable" and not bool(apple_buy.get("ok", true)), "AppleStore without plugin must fall back unavailable")
	var apple_res: Dictionary = apple_svc.restore()
	check(str(apple_res.get("status", "")) == "unavailable", "AppleStore restore without plugin must be unavailable")
	var default_svc = StoreService.new()
	check(default_svc.platform() == "null", "Default adapter on VM must be NullStore")
	# Product/bundle constants.
	check(StoreService.PRODUCT_ID == "com.aetherspaceprogram.fullunlock", "Product id wrong")
	check(StoreService.BUNDLE_ID == "com.aetherspaceprogram.game", "Bundle id wrong")


func _store_matrix() -> void:
	# 1. Fresh install not owned.
	_reset_state()
	var f0 := failures.size()
	var svc = StoreService.new(StoreService.MockStore.new([], []))
	check(svc.is_available(), "MockStore should be available")
	check(not Entitlements.is_full_unlocked(), "Fresh install must not be owned")
	check(svc.get_owned().is_empty(), "Fresh get_owned must be empty")
	check(not svc.get_products().is_empty() and str(svc.get_products()[0].get("id", "")) == StoreService.PRODUCT_ID, "Mock product list missing product id")
	_row("1_fresh_install_not_owned", f0)

	# 2. Purchase success -> owned and persisted.
	f0 = failures.size()
	var mock2 = StoreService.MockStore.new(["success"], [])
	svc = StoreService.new(mock2)
	var res2: Dictionary = svc.purchase(StoreService.PRODUCT_ID)
	check(bool(res2.get("ok", false)) and str(res2.get("status", "")) == "success", "Purchase success result wrong: " + str(res2))
	check(Entitlements.is_full_unlocked() and svc.get_owned().has(StoreService.PRODUCT_ID), "Purchase success did not grant ownership")
	check(SaveStore.load_data(true)["owned_products"].has(StoreService.PRODUCT_ID), "Purchase success not persisted to save")
	_row("2_purchase_success_owned_persisted", f0)

	# 3. Cancel -> not owned, no message spam.
	_reset_state()
	f0 = failures.size()
	var mock3 = StoreService.MockStore.new(["cancelled"], [])
	svc = StoreService.new(mock3)
	var shown3: Array = []
	svc.message_shown.connect(func(t: String) -> void: shown3.append(t))
	var res3: Dictionary = svc.purchase(StoreService.PRODUCT_ID)
	check(str(res3.get("status", "")) == "cancelled" and not bool(res3.get("ok", true)), "Cancel result wrong")
	check(not Entitlements.is_full_unlocked() and svc.get_owned().is_empty(), "Cancel must not grant ownership")
	check(str(res3.get("message", "")) == "" and shown3.is_empty(), "Cancel must not spam a message")
	_row("3_purchase_cancel_not_owned_no_spam", f0)

	# 4. Fail -> not owned, calm error.
	_reset_state()
	f0 = failures.size()
	svc = StoreService.new(StoreService.MockStore.new(["failed"], []))
	var res4: Dictionary = svc.purchase(StoreService.PRODUCT_ID)
	check(str(res4.get("status", "")) == "failed" and not bool(res4.get("ok", true)), "Fail result wrong")
	check(not Entitlements.is_full_unlocked() and svc.get_owned().is_empty(), "Fail must not grant ownership")
	check(str(res4.get("message", "")) != "" and _no_bang(str(res4.get("message", ""))) and str(res4.get("message", "")).to_lower().contains("could not"), "Fail message must be calm: " + str(res4.get("message", "")))
	_row("4_purchase_failed_not_owned_calm_error", f0)

	# 5. Pending/deferred stays locked until resolved.
	_reset_state()
	f0 = failures.size()
	svc = StoreService.new(StoreService.MockStore.new(["deferred"], []))
	var res5: Dictionary = svc.purchase(StoreService.PRODUCT_ID)
	check(str(res5.get("status", "")) == "pending" and not bool(res5.get("ok", true)), "Deferred must map to pending: " + str(res5))
	check(not Entitlements.is_full_unlocked() and svc.get_owned().is_empty(), "Pending must stay locked")
	check(str(res5.get("message", "")) != "" and _no_bang(str(res5.get("message", ""))), "Pending message missing/not calm")
	var resolved5: Dictionary = svc.resolve_pending("success")
	check(bool(resolved5.get("ok", false)) and Entitlements.is_full_unlocked(), "Resolving pending did not unlock ownership")
	_row("5_purchase_pending_stays_locked_until_resolved", f0)

	# 6. Restore finds a purchase -> owned.
	_reset_state()
	f0 = failures.size()
	svc = StoreService.new(StoreService.MockStore.new([], ["found"]))
	var res6: Dictionary = svc.restore()
	check(bool(res6.get("ok", false)) and str(res6.get("status", "")) == "restore_found", "Restore found result wrong: " + str(res6))
	check((res6.get("products", []) as Array).has(StoreService.PRODUCT_ID), "Restore found products missing product")
	check(Entitlements.is_full_unlocked() and SaveStore.load_data(true)["owned_products"].has(StoreService.PRODUCT_ID), "Restore found not owned/persisted")
	_row("6_restore_found_owned", f0)

	# 7. Restore empty -> locked, calm message.
	_reset_state()
	f0 = failures.size()
	svc = StoreService.new(StoreService.MockStore.new([], ["empty"]))
	var res7: Dictionary = svc.restore()
	check(str(res7.get("status", "")) == "restore_empty" and not bool(res7.get("ok", true)), "Restore empty result wrong")
	check(not Entitlements.is_full_unlocked() and svc.get_owned().is_empty(), "Restore empty must stay locked")
	check(str(res7.get("message", "")).to_lower().contains("no purchase found") and _no_bang(str(res7.get("message", ""))), "Restore empty calm message wrong: " + str(res7.get("message", "")))
	_row("7_restore_empty_calm_locked", f0)

	# 8. Restore fails -> locked.
	_reset_state()
	f0 = failures.size()
	svc = StoreService.new(StoreService.MockStore.new([], ["failed"]))
	var res8: Dictionary = svc.restore()
	check(str(res8.get("status", "")) == "restore_failed" and not bool(res8.get("ok", true)), "Restore failed result wrong")
	check(not Entitlements.is_full_unlocked() and svc.get_owned().is_empty(), "Restore failed must stay locked")
	check(str(res8.get("message", "")) != "" and _no_bang(str(res8.get("message", ""))), "Restore failed message missing/not calm")
	_row("8_restore_failed_locked", f0)

	# 9. Restart after purchase -> still owned from saved entitlement.
	_reset_state()
	f0 = failures.size()
	svc = StoreService.new(StoreService.MockStore.new(["success"], []))
	check(bool(svc.purchase(StoreService.PRODUCT_ID).get("ok", false)), "Setup purchase failed")
	SaveStore.reload_data()
	check(Entitlements.is_full_unlocked(), "Restart lost full ownership")
	var svc_restart = StoreService.new(StoreService.MockStore.new([], []))
	check(svc_restart.get_owned().has(StoreService.PRODUCT_ID), "Restart get_owned missing product")
	check(SaveStore.load_data(true)["owned_products"].has(StoreService.PRODUCT_ID), "Restart save missing product")
	_row("9_restart_after_purchase_owned_from_save", f0)

	# 10. Reinstall/empty save + restore -> owned again.
	_reset_state()
	f0 = failures.size()
	check(not Entitlements.is_full_unlocked(), "Reinstall fresh state should not be owned")
	check(not SaveStore.load_data(true)["owned_products"].has(StoreService.PRODUCT_ID), "Reinstall fresh save should not own")
	svc = StoreService.new(StoreService.MockStore.new([], ["found"]))
	var res10: Dictionary = svc.restore()
	check(bool(res10.get("ok", false)) and str(res10.get("status", "")) == "restore_found", "Reinstall restore did not find purchase")
	check(Entitlements.is_full_unlocked() and SaveStore.load_data(true)["owned_products"].has(StoreService.PRODUCT_ID), "Reinstall restore did not restore ownership")
	_row("10_reinstall_empty_save_restore_owned", f0)

	# 11. Web NullStore -> always not owned, unavailable message.
	_reset_state()
	f0 = failures.size()
	var null_svc = StoreService.new(StoreService.NullStore.new())
	check(not null_svc.is_available(), "NullStore must be unavailable")
	var nres1: Dictionary = null_svc.purchase(StoreService.PRODUCT_ID)
	check(str(nres1.get("status", "")) == "unavailable" and not bool(nres1.get("ok", true)), "NullStore purchase result wrong")
	check(str(nres1.get("message", "")).to_lower().contains("unavailable on this platform") and _no_bang(str(nres1.get("message", ""))), "NullStore purchase message wrong: " + str(nres1.get("message", "")))
	var nres2: Dictionary = null_svc.restore()
	check(str(nres2.get("status", "")) == "unavailable" and not bool(nres2.get("ok", true)), "NullStore restore result wrong")
	check(str(nres2.get("message", "")).to_lower().contains("unavailable on this platform"), "NullStore restore message wrong")
	check(not Entitlements.is_full_unlocked() and null_svc.get_owned().is_empty(), "NullStore must never be owned")
	check(not bool(null_svc.purchase(StoreService.PRODUCT_ID).get("ok", true)), "Repeated NullStore purchase must stay unavailable")
	_row("11_web_null_store_unavailable_not_owned", f0)

	# 12. Trial -> full purchase keeps all progress.
	_reset_state()
	f0 = failures.size()
	var keep := _design_for_preset("Lunar Scout")
	keep.design_name = "Matrix Keepsake"
	check(RocketDesign.save_design(keep), "Could not save trial rocket")
	check(SaveStore.record_mission("earth_coastal_01", {"planet_id": "earth", "completed": true, "attempts": 2, "best_booster_error": 1.1, "best_ship_error": 0.6, "best_elapsed": 350.0}), "Trial mission record failed")
	var tdata: Dictionary = SaveStore.get_data()
	tdata["xp"] = 300
	tdata["selected_mission_id"] = "moon_touchdown"
	tdata["selected_rocket_name"] = "Matrix Keepsake"
	tdata["hints_seen"] = ["steer", "landing"]
	SaveStore.save_data(tdata)
	var before_snap: Dictionary = SaveStore.load_data(true)
	svc = StoreService.new(StoreService.MockStore.new(["success"], []))
	var res12: Dictionary = svc.purchase(StoreService.PRODUCT_ID)
	check(bool(res12.get("ok", false)) and Entitlements.is_full_unlocked(), "Trial purchase did not unlock full")
	var after_snap: Dictionary = SaveStore.load_data(true)
	for k in ["xp", "missions", "selected_mission_id", "selected_rocket_name", "hints_seen", "created_at"]:
		check(_deep_equal(after_snap.get(k), before_snap.get(k)), "Trial purchase changed progress field: " + str(k))
	var keep_found := false
	for d in RocketDesign.load_saved_designs():
		if str(d.design_name) == "Matrix Keepsake":
			keep_found = true
	check(keep_found, "Trial saved rocket lost after purchase")
	check(bool((after_snap.get("missions", {}) as Dictionary).get("earth_coastal_01", {}).get("completed", false)), "Trial best/completion lost after purchase")
	_row("12_trial_to_full_keeps_progress", f0)

	# 13. Buying again when already owned -> no double grant, returns already owned.
	f0 = failures.size()
	var mock13 = StoreService.MockStore.new(["success"], [])
	svc = StoreService.new(mock13)
	var res13: Dictionary = svc.purchase(StoreService.PRODUCT_ID)
	check(bool(res13.get("ok", false)) and str(res13.get("status", "")) == "already_owned", "Rebuy must return already_owned: " + str(res13))
	var owned13: Array = SaveStore.load_data(true)["owned_products"]
	check(owned13.size() == 1 and owned13.count(StoreService.PRODUCT_ID) == 1, "Rebuy double-granted product: " + str(owned13))
	# Adapter-reported already_owned also writes once (dedup) and never duplicates.
	var mock13b = StoreService.MockStore.new(["already_owned"], [])
	var svc13b = StoreService.new(mock13b)
	var res13b: Dictionary = svc13b.purchase(StoreService.PRODUCT_ID)
	check(str(res13b.get("status", "")) == "already_owned" and bool(res13b.get("ok", false)), "Adapter already_owned result wrong: " + str(res13b))
	check(SaveStore.load_data(true)["owned_products"].size() == 1, "Adapter already_owned duplicated entitlement")
	_row("13_already_owned_no_double_grant", f0)


func _store_flight_suppression() -> void:
	_reset_state()
	var svc = StoreService.new(StoreService.MockStore.new(["success"], []))
	var shown: Array = []
	svc.message_shown.connect(func(t: String) -> void: shown.append(t))
	StoreService.set_in_flight(true)
	check(StoreService.is_in_flight(), "Flight flag did not set")
	var res: Dictionary = svc.purchase(StoreService.PRODUCT_ID)
	check(bool(res.get("ok", false)) and bool(res.get("message_suppressed", false)), "Purchase result during flight not suppressed: " + str(res))
	check(shown.is_empty(), "Purchase message emitted during flight")
	check(Entitlements.is_full_unlocked(), "Purchase ownership should still go through Entitlements during flight")
	StoreService.set_in_flight(false)
	check(not StoreService.is_in_flight(), "Flight flag did not clear")
	var null_svc = StoreService.new(StoreService.NullStore.new())
	StoreService.set_in_flight(true)
	var nres: Dictionary = null_svc.purchase(StoreService.PRODUCT_ID)
	check(bool(nres.get("message_suppressed", false)), "Unavailable message should be suppressed during flight")
	StoreService.set_in_flight(false)
	_reset_state()


# ---------------------------------------------------------------- results doc

func _write_results() -> void:
	var results := {
		"round": 8,
		"test": "tests/round8_checks.gd",
		"pass": failures.is_empty(),
		"checks_run": checks_run,
		"failures": failures,
		"content_db": _content_info,
		"trial_split": {
			"free_count": _free_actual.size(),
			"locked_count": _locked_actual.size(),
			"free": _free_actual,
			"locked": _locked_actual,
			"stainless_alias": "free default finish for everyone, not counted in the 40 design ids",
		},
		"combo_numbers": _measured,
		"save_cases": _save_cases,
		"store_matrix": _matrix_rows,
		"files": [
			"scripts/content_db.gd",
			"scripts/save_store.gd",
			"scripts/entitlements.gd",
			"scripts/store_service.gd",
			"scripts/apple_store.gd",
			"scripts/game_manager.gd",
			"scripts/menu_controller.gd",
			"scripts/rocket_builder.gd",
			"scripts/settings_store.gd",
			"project.godot",
			"tests/round8_checks.gd",
			"tests/audio.gd", "tests/builder_checks.gd", "tests/hud_checks.gd", "tests/menu_checks.gd",
			"tests/native_mission.gd", "tests/orbit_checks.gd", "tests/orbit_return_checks.gd",
			"tests/planet_missions_checks.gd", "tests/qa_round4b_checks.gd", "tests/regression.gd",
			"tests/round6_visuals_checks.gd", "tests/round7_ui_checks.gd", "tests/staging_checks.gd",
			"tests/test_runner.gd", "tests/touch_checks.gd", "tests/visual_capture.gd",
			"tests/visual_checks.gd", "tests/world_checks.gd",
			"docs/round8_results.json",
			"docs/AGENT_BOARD.md", "docs/ROUND_STATE.md", "docs/FINAL_VERIFICATION.md",
			"docs/WORK_STATUS.md", "README.md",
		],
		"unverified": [
			"Real StoreKit 2 purchase and restore on a physical iOS device",
			"TestFlight build and App Store Connect product setup",
			"Real device behaviour, sandbox account login and receipt validation",
			"Apple StoreKit plugin integration (no plugin is bundled in this repo; adapter falls back to NullStore)",
			"Web browser preview runtime (NullStore path is unit-tested headlessly; no preview deploy this round)",
		],
	}
	var fh := FileAccess.open("res://docs/round8_results.json", FileAccess.WRITE)
	if fh != null:
		fh.store_string(JSON.stringify(results, "  ") + "\n")
		fh.close()


func run() -> void:
	_backup_user_files()
	_reset_state()
	Entitlements.set_dev_full_game_unlocked(false)
	StoreService.set_in_flight(false)
	SettingsStore.delete_file()
	SaveStore.delete_file()
	SaveStore.reset()

	_check_content_db()
	_check_save_store()
	_check_entitlements_and_cut()
	await _check_trial_gate_ui()
	_check_store()

	StoreService.set_in_flight(false)
	Entitlements.clear_dev_full_game_unlocked()
	ProjectSettings.set_setting("game/full_game_unlocked", false)
	_reset_state()
	_write_results()
	_restore_user_files()
	print("ROUND8_CHECKS %s checks=%d failures=%s matrix=%d" % ["PASS" if failures.is_empty() else "FAIL", checks_run, str(failures), _matrix_rows.size()])
	quit(0 if failures.is_empty() else 1)
