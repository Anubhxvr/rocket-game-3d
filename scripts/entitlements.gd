class_name Entitlements
extends RefCounted
## Round 8: one place for ownership. Sources in order:
## 1. Round 29 dev unlock: this build unlocks everything by default. Flip
##    UNLOCK_ALL_PARTS_DEV (or the Settings > Advanced dev row) to restore locks.
## 2. purchased entitlement stored in the save.
## 3. trial rules (Earth and Moon only; trial mission ids; 15 free parts).
## Grant/remove always goes through set_entitlement() and writes the save.

## Round 29: one constant turns every lock back on when set to false. The
## store and save entitlement code stay unchanged.
const UNLOCK_ALL_PARTS_DEV := true

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ContentDB = preload("res://scripts/content_db.gd")

const PRODUCT_FULL_UNLOCK := "com.aetherspaceprogram.fullunlock"
const GAME_BUNDLE_ID := "com.aetherspaceprogram.game"
const DEV_SETTING_KEYS := ["game/full_game_unlocked", "full_game_unlocked", "aether/full_game_unlocked"]

const TRIAL_WORLDS := ["earth", "moon"]
const TRIAL_MISSIONS := ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]
const DEFAULT_FINISH := "stainless"

## Exact 15 of 40 design IDs free in the trial.
const TRIAL_FREE_PARTS := [
	"raptor_cluster", "kestrel_light", "titan_cluster",
	"scout_400", "standard_850", "orbital_1800",
	"vector_3", "vacuum_9",
	"short_150", "standard_300", "long_600",
	"starship_nose", "needle_nose",
	"delta_fins",
	"arctic_white",
]

## Exact 25 locked design IDs (stainless is the free default finish alias).
const TRIAL_LOCKED_PARTS := [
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

const DESIGN_PART_FIELDS := [
	["booster_engine", "booster_engine_id"],
	["booster_tank", "booster_tank_id"],
	["ship_engine", "ship_engine_id"],
	["ship_tank", "ship_tank_id"],
	["nose", "nose_id"],
	["fins", "fins_id"],
	["livery", "livery_id"],
]

static var _dev_override = null
## Direct debug flags (default false) for testers/tools.
static var dev_full_game_unlocked: bool = false
static var full_game_unlocked: bool = false


static func set_dev_full_game_unlocked(value: bool) -> void:
	_dev_override = bool(value)
	dev_full_game_unlocked = bool(value)
	full_game_unlocked = bool(value)


static func set_dev_full_unlocked(value: bool) -> void:
	set_dev_full_game_unlocked(value)


static func clear_dev_full_game_unlocked() -> void:
	_dev_override = null
	dev_full_game_unlocked = false
	full_game_unlocked = false


## Round 29: true when the dev unlock is active by default or switch.
static func dev_unlock_all_active() -> bool:
	return is_dev_full_unlocked()


static func clear_dev_full_unlocked() -> void:
	clear_dev_full_game_unlocked()


static func is_dev_full_unlocked() -> bool:
	if _dev_override != null:
		return bool(_dev_override)
	if dev_full_game_unlocked or full_game_unlocked:
		return true
	for key in DEV_SETTING_KEYS:
		if ProjectSettings.has_setting(str(key)) and bool(ProjectSettings.get_setting(str(key))):
			return true
	return UNLOCK_ALL_PARTS_DEV


static func owned_product_ids() -> Array:
	return SaveStoreScript.owned_product_ids()


static func owns_product(product_id: String) -> bool:
	var id := str(product_id).strip_edges()
	return owned_product_ids().has(id)


static func _owns_full_product() -> bool:
	var ids := owned_product_ids()
	return ids.has(PRODUCT_FULL_UNLOCK) or ids.has(GAME_BUNDLE_ID)


static func is_full_unlocked() -> bool:
	if is_dev_full_unlocked():
		return true
	return _owns_full_product()


## Single write path for granting/removing ownership. Returns true if the saved
## entitlement list changed.
static func set_entitlement(product_id: String, owned: bool) -> bool:
	var id := str(product_id).strip_edges()
	if not SaveStoreScript.KNOWN_PRODUCTS.has(id):
		return false
	var ids := owned_product_ids()
	var has := ids.has(id)
	if bool(owned) == has:
		return false
	if bool(owned):
		ids.append(id)
	else:
		ids.erase(id)
	return SaveStoreScript.set_owned_product_ids(ids)


static func grant_entitlement(product_id: String) -> bool:
	return set_entitlement(product_id, true)


static func revoke_entitlement(product_id: String) -> bool:
	return set_entitlement(product_id, false)


static func grant_product(product_id: String) -> bool:
	return set_entitlement(product_id, true)


static func revoke_product(product_id: String) -> bool:
	return set_entitlement(product_id, false)


static func grant(product_id: String) -> bool:
	return set_entitlement(product_id, true)


static func revoke(product_id: String) -> bool:
	return set_entitlement(product_id, false)


static func remove(product_id: String) -> bool:
	return set_entitlement(product_id, false)


static func set_owned(product_id: String, owned: bool) -> bool:
	return set_entitlement(product_id, owned)


static func is_part_unlocked(part_id: String) -> bool:
	var id := str(part_id).strip_edges()
	if id == "" or not ContentDB.has_id(ContentDB.KIND_PART, id):
		return false
	if is_full_unlocked():
		return true
	if id == DEFAULT_FINISH:
		return true
	return TRIAL_FREE_PARTS.has(id)


static func is_world_unlocked(world_id: String) -> bool:
	var id := str(world_id).strip_edges()
	if id == "" or not ContentDB.has_id(ContentDB.KIND_WORLD, id):
		return false
	if is_full_unlocked():
		return true
	return TRIAL_WORLDS.has(id)


static func is_mission_unlocked(mission_id: String) -> bool:
	var id := str(mission_id).strip_edges()
	if id == "" or not ContentDB.has_id(ContentDB.KIND_MISSION, id):
		return false
	if is_full_unlocked():
		return true
	return TRIAL_MISSIONS.has(id)


static func _design_value(design, field: String) -> String:
	if design == null:
		return ""
	if design is Dictionary:
		return str((design as Dictionary).get(field, ""))
	return str(design.get(field))


static func locked_parts_in_design(design) -> Array:
	var locked: Array = []
	if design == null:
		return locked
	for pair in DESIGN_PART_FIELDS:
		var pid := _design_value(design, str(pair[1])).strip_edges()
		if pid != "" and not is_part_unlocked(pid):
			if not locked.has(pid):
				locked.append(pid)
	return locked


static func is_design_unlocked(design) -> bool:
	if design == null:
		return false
	for pair in DESIGN_PART_FIELDS:
		var pid := _design_value(design, str(pair[1])).strip_edges()
		if pid == "" or not is_part_unlocked(pid):
			return false
	return true


static func design_lock_reason(design) -> String:
	if design == null:
		return "Rocket design is missing."
	var locked := locked_parts_in_design(design)
	if locked.is_empty():
		return ""
	return "Locked parts: %s." % ", ".join(PackedStringArray(locked))


static func mission_lock_reason(mission_id: String) -> String:
	var id := str(mission_id).strip_edges()
	if id == "" or not ContentDB.has_id(ContentDB.KIND_MISSION, id):
		return "Mission locked."
	if is_full_unlocked():
		return ""
	var entry := ContentDB.resolve(ContentDB.KIND_MISSION, id)
	var world_id := str(entry.get("world_id", ""))
	if not is_world_unlocked(world_id):
		return "World locked."
	if not is_mission_unlocked(id):
		return "Mission locked."
	return ""


static func is_preset_unlocked(preset_name: String) -> bool:
	if not ContentDB.has_id(ContentDB.KIND_PRESET, preset_name):
		return false
	var entry := ContentDB.resolve(ContentDB.KIND_PRESET, preset_name)
	for pid in (entry.get("parts", []) as Array):
		if not is_part_unlocked(str(pid)):
			return false
	return true
