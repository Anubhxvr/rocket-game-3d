class_name RocketDesign
extends Resource
## One complete two-stage rocket built from PartCatalog parts.
##
## Mass split (keeps the baseline rocket exactly):
##   booster dry = booster tank mass + booster engine mass
##   ship dry    = ship tank mass + ship engine mass + nose cone mass + fins mass
##   stack dry   = booster dry + ship dry
## Heights:
##   booster height = booster tank length + booster engine length
##   ship height    = ship tank length + ship engine length + nose length
##   stack height   = booster height + ship height
## Thrust:
##   stack launch thrust = 1.25 * booster engine thrust (booster cluster with
##   upper-stage engine assist, matching the 22.5 MN baseline stack).

@export var design_name: String = "Custom Rocket"
@export var booster_engine_id: String = "raptor_cluster"
@export var booster_tank_id: String = "standard_850"
@export var ship_engine_id: String = "vector_3"
@export var ship_tank_id: String = "standard_300"
@export var nose_id: String = "starship_nose"
@export var fins_id: String = "grid_fins"
@export var livery_id: String = "stainless"

const SAVE_PATH := "user://rockets.cfg"
const STANDARD_GRAVITY := 9.80665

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
	return 1.25 * booster_thrust_n()


func specific_impulse_s() -> float:
	return float(_part("booster_engine", booster_engine_id).get("isp_s", 0.0))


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


## Tsiolkovsky rocket equation: delta-v = Isp * g0 * ln(m_wet / m_dry).
func stack_delta_v() -> float:
	var dry := stack_dry_mass_kg()
	var wet := stack_wet_mass_kg()
	if dry <= 0.0 or wet <= dry:
		return 0.0
	return specific_impulse_s() * STANDARD_GRAVITY * log(wet / dry)


func booster_delta_v() -> float:
	var dry := booster_dry_mass_kg()
	var prop := booster_propellant_kg()
	if dry <= 0.0 or prop <= 0.0:
		return 0.0
	var isp := float(_part("booster_engine", booster_engine_id).get("isp_s", 0.0))
	return isp * STANDARD_GRAVITY * log((dry + prop) / dry)


func ship_delta_v() -> float:
	var dry := ship_dry_mass_kg()
	var prop := ship_propellant_kg()
	if dry <= 0.0 or prop <= 0.0:
		return 0.0
	var isp := float(_part("ship_engine", ship_engine_id).get("isp_s", 0.0))
	return isp * STANDARD_GRAVITY * log((dry + prop) / dry)


## Returns warning strings; empty means the rocket is valid for this gravity.
func validate(gravity: float) -> Array[String]:
	var warnings: Array[String] = []
	var chosen := {
		"booster_engine": booster_engine_id,
		"booster_tank": booster_tank_id,
		"ship_engine": ship_engine_id,
		"ship_tank": ship_tank_id,
		"nose": nose_id,
		"fins": fins_id,
		"livery": livery_id,
	}
	for category in chosen:
		if PartCatalog.get_part(category, str(chosen[category])).is_empty():
			warnings.append("Unknown %s part: %s" % [category, str(chosen[category])])
	if gravity <= 0.0:
		warnings.append("Invalid gravity: %.2f m/s^2" % gravity)
		return warnings
	var dry := stack_dry_mass_kg()
	var prop := stack_propellant_kg()
	if dry <= 0.0:
		warnings.append("Rocket has no dry mass")
	if prop <= 0.0:
		warnings.append("Rocket has no propellant")
	if dry <= 0.0 or prop <= 0.0:
		return warnings
	var ratio := twr(gravity)
	if ratio < 1.05:
		warnings.append("Thrust-to-weight %.2f: cannot lift off (needs 1.05)" % ratio)
	elif ratio < 1.2:
		warnings.append("Low thrust-to-weight %.2f (below 1.20)" % ratio)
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
	return design


static func _id_or_default(d: Dictionary, key: String, fallback: String) -> String:
	var value := str(d.get(key, fallback)).strip_edges()
	return value if not value.is_empty() else fallback


static func default_design() -> RocketDesign:
	var design := RocketDesign.new()
	design.design_name = "Coastal Standard"
	design.booster_engine_id = "raptor_cluster"
	design.booster_tank_id = "standard_850"
	design.ship_engine_id = "vector_3"
	design.ship_tank_id = "standard_300"
	design.nose_id = "starship_nose"
	design.fins_id = "grid_fins"
	design.livery_id = "stainless"
	return design


static func presets() -> Array:
	var result: Array = [default_design()]

	var lunar := RocketDesign.new()
	lunar.design_name = "Lunar Scout"
	lunar.booster_engine_id = "kestrel_light"
	lunar.booster_tank_id = "scout_400"
	lunar.ship_engine_id = "vacuum_9"
	lunar.ship_tank_id = "short_150"
	lunar.nose_id = "needle_nose"
	lunar.fins_id = "delta_fins"
	lunar.livery_id = "arctic_white"
	result.append(lunar)

	var interplanetary := RocketDesign.new()
	interplanetary.design_name = "Interplanetary Heavy"
	interplanetary.booster_engine_id = "titan_cluster"
	interplanetary.booster_tank_id = "orbital_1800"
	interplanetary.ship_engine_id = "vacuum_9"
	interplanetary.ship_tank_id = "standard_300"
	interplanetary.nose_id = "cargo_blunt"
	interplanetary.fins_id = "heavy_fins"
	interplanetary.livery_id = "solar_flare"
	result.append(interplanetary)

	var cargo := RocketDesign.new()
	cargo.design_name = "Cargo Hauler"
	cargo.booster_engine_id = "titan_cluster"
	cargo.booster_tank_id = "heavy_1300"
	cargo.ship_engine_id = "titan_ship"
	cargo.ship_tank_id = "xl_1000"
	cargo.nose_id = "cargo_blunt"
	cargo.fins_id = "heavy_fins"
	cargo.livery_id = "arctic_white"
	result.append(cargo)

	var titan := RocketDesign.new()
	titan.design_name = "Titan Ultra"
	titan.booster_engine_id = "jupiter_array"
	titan.booster_tank_id = "heavy_1300"
	titan.ship_engine_id = "titan_ship"
	titan.ship_tank_id = "standard_300"
	titan.nose_id = "needle_nose"
	titan.fins_id = "delta_fins"
	titan.livery_id = "gilded"
	result.append(titan)

	# Round 5 orbital-class preset: built from the new orbital parts. It carries
	# enough delta-v for launch losses, 100 km orbit insertion, deorbit and landing.
	var orbital := RocketDesign.new()
	orbital.design_name = "Orbital Clipper"
	orbital.booster_engine_id = "raptor_orbital_heavy"
	orbital.booster_tank_id = "orbital_1800"
	orbital.ship_engine_id = "vacuum_orbital"
	orbital.ship_tank_id = "orbital_1500"
	orbital.nose_id = "needle_nose"
	orbital.fins_id = "stub_fins"
	orbital.livery_id = "arctic_white"
	result.append(orbital)

	return result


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
