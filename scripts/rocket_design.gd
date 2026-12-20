class_name RocketDesign
extends Resource
## One complete two-stage rocket built from PartCatalog parts.
## All flight numbers come from RocketMath (combo-spec v2.0). This resource
## only stores the selected part ids and exposes thin compatibility wrappers.
## Mass split:
##   booster dry = booster tank mass + booster engine mass
##   ship dry    = ship tank mass + ship engine mass + nose cone mass + fins mass
## Heights:
##   booster height = booster tank length + booster engine length
##   ship height    = ship tank length + ship engine length + nose length
##   stack height   = booster height + ship height
## Thrust:
##   stack launch thrust = booster engine thrust only (no 1.25 factor).

@export var design_name: String = "Custom Rocket"
@export var booster_engine_id: String = "raptor_cluster"
@export var booster_tank_id: String = "standard_850"
@export var ship_engine_id: String = "vector_3"
@export var ship_tank_id: String = "standard_300"
@export var nose_id: String = "starship_nose"
@export var fins_id: String = "grid_fins"
@export var livery_id: String = "stainless"
# Round 28: optional per-tank hangar finishes. Empty keeps the legacy livery look.
@export var booster_finish: String = ""
@export var ship_finish: String = ""

const SAVE_PATH := "user://rockets.cfg"
const STANDARD_GRAVITY := 9.80665
const RocketMathScript = preload("res://scripts/rocket_math.gd")

const SLOT_CATEGORIES: Array[String] = [
	"booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery",
]
const SLOT_FIELDS := {
	"booster_engine": "booster_engine_id",
	"booster_tank": "booster_tank_id",
	"ship_engine": "ship_engine_id",
	"ship_tank": "ship_tank_id",
	"nose": "nose_id",
	"fins": "fins_id",
	"livery": "livery_id",
}
const SLOT_LABELS := {
	"booster_engine": "Booster engine",
	"booster_tank": "Booster tank",
	"ship_engine": "Ship engine",
	"ship_tank": "Ship tank",
	"nose": "Nose",
	"fins": "Fins",
	"livery": "Livery",
}


func get_slot_id(category: String) -> String:
	var field := str(SLOT_FIELDS.get(category, ""))
	if field == "":
		return ""
	return str(get(field)).strip_edges()


func set_slot_id(category: String, part_id: String) -> void:
	var field := str(SLOT_FIELDS.get(category, ""))
	if field != "":
		set(field, str(part_id).strip_edges())


## Empty stack slots in category order. Unknown non-empty ids are reported by
## unknown_slots(); both make the stack incomplete.
func missing_slots() -> Array[String]:
	var out: Array[String] = []
	for category in SLOT_CATEGORIES:
		if get_slot_id(category) == "":
			out.append(category)
	return out


func unknown_slots() -> Array[String]:
	var out: Array[String] = []
	for category in SLOT_CATEGORIES:
		var pid := get_slot_id(category)
		if pid != "" and PartCatalog.get_part(category, pid).is_empty():
			out.append(category)
	return out


func is_complete() -> bool:
	for category in SLOT_CATEGORIES:
		var pid := get_slot_id(category)
		if pid == "" or PartCatalog.get_part(category, pid).is_empty():
			return false
	return true

## Stat helpers fall back to the catalog default when an id is unknown so the
## hangar and headless checks never crash on bad input; validate() reports it.
func _part(category: String, id: String) -> Dictionary:
	var part := PartCatalog.get_part(category, id)
	if part.is_empty():
		part = PartCatalog.get_part(category, PartCatalog.get_default_id(category))
	return part


func booster_propellant_kg() -> float:
	return float(_part("booster_tank", booster_tank_id).get("propellant_kg", 0.0))


func ship_propellant_kg() -> float:
	return float(_part("ship_tank", ship_tank_id).get("propellant_kg", 0.0))


func stack_propellant_kg() -> float:
	return booster_propellant_kg() + ship_propellant_kg()


func booster_dry_mass_kg() -> float:
	return float(_part("booster_tank", booster_tank_id).get("mass_kg", 0.0)) \
		+ float(_part("booster_engine", booster_engine_id).get("mass_kg", 0.0))


func ship_dry_mass_kg() -> float:
	return float(_part("ship_tank", ship_tank_id).get("mass_kg", 0.0)) \
		+ float(_part("ship_engine", ship_engine_id).get("mass_kg", 0.0)) \
		+ float(_part("nose", nose_id).get("mass_kg", 0.0)) \
		+ float(_part("fins", fins_id).get("mass_kg", 0.0))


func stack_dry_mass_kg() -> float:
	return booster_dry_mass_kg() + ship_dry_mass_kg()


func booster_thrust_n() -> float:
	return float(_part("booster_engine", booster_engine_id).get("thrust_n", 0.0))


func ship_thrust_n() -> float:
	return float(_part("ship_engine", ship_engine_id).get("thrust_n", 0.0))


func stack_thrust_n() -> float:
	return booster_thrust_n()


func specific_impulse_s() -> float:
	return RocketMathScript.part_isp_sl(_part("booster_engine", booster_engine_id))


func booster_height_m() -> float:
	return float(_part("booster_tank", booster_tank_id).get("length_m", 0.0)) \
		+ float(_part("booster_engine", booster_engine_id).get("length_m", 0.0))


func ship_height_m() -> float:
	return float(_part("ship_tank", ship_tank_id).get("length_m", 0.0)) \
		+ float(_part("ship_engine", ship_engine_id).get("length_m", 0.0)) \
		+ float(_part("nose", nose_id).get("length_m", 0.0))


func stack_height_m() -> float:
	return booster_height_m() + ship_height_m()


func stack_wet_mass_kg() -> float:
	return stack_dry_mass_kg() + stack_propellant_kg()


## Launch thrust-to-weight ratio at the given surface gravity (m/s^2).
func twr(gravity: float) -> float:
	if gravity <= 0.0:
		return 0.0
	var wet := stack_wet_mass_kg()
	if wet <= 0.0:
		return 0.0
	return stack_thrust_n() / (wet * gravity)


## Two-stage ideal delta-v sum (stage 1 + stage 2 at default 100 t payload).
func stack_delta_v() -> float:
	var c: Dictionary = RocketMathScript.combo_from_design(self)
	return RocketMathScript.dv1_ideal(c) + RocketMathScript.dv2_ideal(c, RocketMathScript.PAYLOAD_DEFAULT)


func booster_delta_v() -> float:
	var c: Dictionary = RocketMathScript.combo_from_design(self)
	return RocketMathScript.dv1_ideal(c)


func ship_delta_v() -> float:
	var c: Dictionary = RocketMathScript.combo_from_design(self)
	return RocketMathScript.dv2_ideal(c, RocketMathScript.PAYLOAD_DEFAULT)


## Compatibility wrapper; menu and builder use RocketMath + ComboTable directly.
func validate(gravity: float) -> Array[String]:
	var warnings: Array[String] = RocketMathScript.validate_design(self, gravity)
	for category in SLOT_CATEGORIES:
		if get_slot_id(category) == "":
			warnings.append("Missing %s part" % category)
	return warnings


func to_dict() -> Dictionary:
	return {
		"design_name": design_name,
		"booster_engine_id": booster_engine_id,
		"booster_tank_id": booster_tank_id,
		"ship_engine_id": ship_engine_id,
		"ship_tank_id": ship_tank_id,
		"nose_id": nose_id,
		"fins_id": fins_id,
		"livery_id": livery_id,
		"booster_finish": booster_finish,
		"ship_finish": ship_finish,
	}


static func from_dict(d: Dictionary) -> RocketDesign:
	var design := RocketDesign.new()
	var name_value := str(d.get("design_name", design.design_name)).strip_edges()
	design.design_name = name_value if not name_value.is_empty() else design.design_name
	design.booster_engine_id = _id_or_default(d, "booster_engine_id", design.booster_engine_id)
	design.booster_tank_id = _id_or_default(d, "booster_tank_id", design.booster_tank_id)
	design.ship_engine_id = _id_or_default(d, "ship_engine_id", design.ship_engine_id)
	design.ship_tank_id = _id_or_default(d, "ship_tank_id", design.ship_tank_id)
	design.nose_id = _id_or_default(d, "nose_id", design.nose_id)
	design.fins_id = _id_or_default(d, "fins_id", design.fins_id)
	design.livery_id = _id_or_default(d, "livery_id", design.livery_id)
	design.booster_finish = str(d.get("booster_finish", design.booster_finish)).strip_edges()
	design.ship_finish = str(d.get("ship_finish", design.ship_finish)).strip_edges()
	return design


static func _id_or_default(d: Dictionary, key: String, fallback: String) -> String:
	# Missing keys keep the default so old partial dicts still load. An explicit
	# empty or unknown id is preserved so the stack editor can show the empty
	# slot and report it calmly instead of silently substituting a part.
	if not d.has(key):
		return fallback
	return str(d.get(key, "")).strip_edges()


static func default_design() -> RocketDesign:
	var design := RocketDesign.new()
	design.design_name = "Coastal Standard"
	design.booster_engine_id = "raptor_cluster"
	design.booster_tank_id = "standard_850"
	design.ship_engine_id = "vacuum_9"
	design.ship_tank_id = "standard_300"
	design.nose_id = "starship_nose"
	design.fins_id = "grid_fins"
	design.livery_id = "stainless"
	return design


static func _preset(name: String, be: String, bt: String, se: String, st: String, nose: String, fins: String, livery: String) -> RocketDesign:
	var d := RocketDesign.new()
	d.design_name = name
	d.booster_engine_id = be
	d.booster_tank_id = bt
	d.ship_engine_id = se
	d.ship_tank_id = st
	d.nose_id = nose
	d.fins_id = fins
	d.livery_id = livery
	return d


static func presets() -> Array:
	return [
		_preset("Coastal Standard", "raptor_cluster", "standard_850", "vacuum_9", "standard_300", "starship_nose", "grid_fins", "stainless"),
		_preset("Lunar Scout", "kestrel_light", "scout_400", "vacuum_9", "short_150", "needle_nose", "delta_fins", "arctic_white"),
		_preset("Interplanetary Heavy", "titan_cluster", "orbital_1800", "vacuum_9", "standard_300", "cargo_blunt", "heavy_fins", "solar_flare"),
		_preset("Cargo Hauler", "titan_cluster", "heavy_1300", "titan_ship", "xl_1000", "cargo_blunt", "heavy_fins", "arctic_white"),
		_preset("Titan Ultra", "jupiter_array", "heavy_1300", "titan_ship", "standard_300", "needle_nose", "delta_fins", "gilded"),
		_preset("Lightest", "kestrel_light", "scout_400", "mini_vac", "short_150", "needle_nose", "stub_fins", "arctic_white"),
		_preset("Heaviest", "jupiter_array", "orbital_1800", "titan_ship", "xl_1000", "cargo_blunt", "heavy_fins", "solar_flare"),
		_preset("Orbit Runner", "titan_cluster", "orbital_1800", "vacuum_9", "long_600", "needle_nose", "delta_fins", "arctic_white"),
		_preset("Tanker XL", "raptor_cluster", "standard_850", "vacuum_9", "xl_1000", "needle_nose", "stub_fins", "midnight"),
	]


# ---------------------------------------------------------------------------
# Saved designs (user://rockets.cfg)
# ---------------------------------------------------------------------------

static func _load_config_lenient() -> ConfigFile:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(SAVE_PATH):
		if cfg.load(SAVE_PATH) != OK:
			cfg = ConfigFile.new()
	return cfg


static func save_design(design: RocketDesign) -> bool:
	if design == null:
		return false
	var key := design.design_name.strip_edges()
	if key.is_empty():
		return false
	var cfg := _load_config_lenient()
	cfg.set_value("designs", key, design.to_dict())
	return cfg.save(SAVE_PATH) == OK


static func load_saved_designs() -> Array:
	var result: Array = []
	if not FileAccess.file_exists(SAVE_PATH):
		return result
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return result
	if not cfg.has_section("designs"):
		return result
	for key in cfg.get_section_keys("designs"):
		var value = cfg.get_value("designs", key)
		if value is Dictionary:
			result.append(from_dict(value))
	result.sort_custom(func(a: RocketDesign, b: RocketDesign) -> bool:
		return a.design_name.naturalnocasecmp_to(b.design_name) < 0)
	return result


static func delete_saved_design(name: String) -> bool:
	var key := name.strip_edges()
	if key.is_empty() or not FileAccess.file_exists(SAVE_PATH):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	if not cfg.has_section_key("designs", key):
		return false
	var remaining := {}
	for existing in cfg.get_section_keys("designs"):
		if existing != key:
			remaining[existing] = cfg.get_value("designs", existing)
	cfg.erase_section("designs")
	for existing in remaining:
		cfg.set_value("designs", existing, remaining[existing])
	return cfg.save(SAVE_PATH) == OK
