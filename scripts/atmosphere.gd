class_name Atmosphere
extends Node

const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

# Earth constants kept for compatibility with existing scripts and tests.
const SEA_LEVEL_DENSITY: float = 1.225 # kg/m^3
const SEA_LEVEL_PRESSURE: float = 101325.0 # Pa
const SCALE_HEIGHT: float = 7500.0 # meters
const ATMOSPHERE_TOP: float = 50000.0 # meters (near space)
const EARTH_RADIUS: float = 6371000.0 # meters
const SEA_LEVEL_GRAVITY: float = 9.80665 # m/s^2

# Visual sky color milestones (Earth)
const COLOR_SEA_LEVEL_TOP := Color(0.25, 0.55, 0.95)
const COLOR_SEA_LEVEL_HORIZON := Color(0.70, 0.82, 0.95)
const COLOR_SEA_LEVEL_GROUND := Color(0.20, 0.35, 0.25)

const COLOR_STRATO_TOP := Color(0.06, 0.12, 0.32)
const COLOR_STRATO_HORIZON := Color(0.22, 0.45, 0.75)

const COLOR_SPACE_TOP := Color(0.01, 0.01, 0.03)
const COLOR_SPACE_HORIZON := Color(0.08, 0.20, 0.45) # thin blue atmospheric rim
const COLOR_SPACE_GROUND := Color(0.02, 0.04, 0.08)

# Generic space palette used by non-Earth atmospheric worlds.
const COLOR_GENERIC_SPACE_HORIZON := Color(0.04, 0.08, 0.18)
const AIRLESS_STAR_OPACITY := 0.95

# Active world used by every atmosphere helper.
static var active_planet_id: String = "earth"
static var _planet_cache: Dictionary = {}

# Singleton helper
static var instance: Atmosphere = null

func _init() -> void:
	instance = self

static func _active_planet() -> Dictionary:
	if not _planet_cache.has(active_planet_id):
		_planet_cache[active_planet_id] = PlanetCatalogScript.get_planet(active_planet_id)
	return _planet_cache[active_planet_id]

static func set_active_planet(id: String) -> void:
	if PlanetCatalogScript.has_planet(id):
		active_planet_id = id
	else:
		active_planet_id = PlanetCatalogScript.EARTH_ID

static func get_active_planet() -> Dictionary:
	return PlanetCatalogScript.get_planet(active_planet_id)

static func reset_to_earth() -> void:
	active_planet_id = PlanetCatalogScript.EARTH_ID

static func get_density(altitude_m: float) -> float:
	var planet := _active_planet()
	var surface: float = planet.surface_density
	if surface <= 0.0:
		return 0.0
	if altitude_m <= 0.0:
		return surface
	var scale := maxf(1.0, float(planet.scale_height))
	return surface * exp(-altitude_m / scale)

static func get_pressure(altitude_m: float) -> float:
	var planet := _active_planet()
	var surface: float = planet.surface_pressure
	if surface <= 0.0:
		return 0.0
	if altitude_m <= 0.0:
		return surface
	var scale := maxf(1.0, float(planet.scale_height))
	return surface * exp(-altitude_m / scale)

static func get_gravity(altitude_m: float) -> float:
	var planet := _active_planet()
	var radius := maxf(1.0, float(planet.radius_m))
	var r := radius + maxf(0.0, altitude_m)
	var ratio := radius / r
	return float(planet.surface_gravity) * (ratio * ratio)

static func get_dynamic_pressure(altitude_m: float, speed_mps: float) -> float:
	var rho := get_density(altitude_m)
	return 0.5 * rho * speed_mps * speed_mps

# Aerothermal heating parameter (proportional to rho * v^3)
# Returns 0.0 to 1.0 intensity
static func get_heating_factor(altitude_m: float, speed_mps: float) -> float:
	# Smooth ramp-in above 250 m/s and no altitude cutoff: density decay already
	# drives heating to zero at high altitude, so both transitions stay continuous.
	var speed_factor := clampf((speed_mps - 250.0) / 150.0, 0.0, 1.0)
	if speed_factor <= 0.0:
		return 0.0
	var rho := get_density(altitude_m)
	if rho <= 0.0:
		return 0.0
	# Normalization: At 600 m/s at 15 km (rho ~ 0.16), heating is prominent
	var raw := rho * pow(speed_mps / 500.0, 3.0) * 1.5 * speed_factor
	return clampf(raw, 0.0, 1.0)

# Continuous sky parameters based on altitude for the active world.
static func get_sky_parameters(altitude_m: float) -> Dictionary:
	var h := maxf(0.0, altitude_m)
	if active_planet_id == PlanetCatalogScript.EARTH_ID:
		return _earth_sky_parameters(h)
	var planet := _active_planet()
	if float(planet.surface_density) <= 0.0:
		# Airless world: near-black sky and bright stars at every altitude.
		return {
			"sky_top": Color(0.01, 0.01, 0.03),
			"sky_horizon": Color(0.015, 0.02, 0.04),
			"ground_bottom": COLOR_SPACE_GROUND,
			"star_opacity": AIRLESS_STAR_OPACITY,
		}
	var top_alt := maxf(1.0, float(planet.atmosphere_top))
	var t := clampf(h / top_alt, 0.0, 1.0)
	# Stars fade in gently during the second half of the climb.
	var star_t := t * t
	return {
		"sky_top": (planet.sky_top as Color).lerp(COLOR_SPACE_TOP, t),
		"sky_horizon": (planet.sky_horizon as Color).lerp(COLOR_GENERIC_SPACE_HORIZON, t),
		"ground_bottom": (planet.sky_ground as Color).lerp(COLOR_SPACE_GROUND, t),
		"star_opacity": lerpf(0.0, 0.90, star_t),
	}

# Original Earth sky model, kept exactly for parity with existing tests and visuals.
static func _earth_sky_parameters(h: float) -> Dictionary:
	var top_color: Color
	var horizon_color: Color
	var ground_color: Color
	var star_opacity: float

	if h < 12000.0:
		# Troposphere: 0 -> 12km
		var t := h / 12000.0
		top_color = COLOR_SEA_LEVEL_TOP.lerp(COLOR_STRATO_TOP, t)
		horizon_color = COLOR_SEA_LEVEL_HORIZON.lerp(COLOR_STRATO_HORIZON, t)
		ground_color = COLOR_SEA_LEVEL_GROUND.lerp(COLOR_SPACE_GROUND, t * 0.5)
		star_opacity = 0.0
	elif h < 50000.0:
		# Stratosphere: 12km -> 50km
		var t := (h - 12000.0) / 38000.0
		top_color = COLOR_STRATO_TOP.lerp(COLOR_SPACE_TOP, t)
		horizon_color = COLOR_STRATO_HORIZON.lerp(COLOR_SPACE_HORIZON, t)
		ground_color = COLOR_SEA_LEVEL_GROUND.lerp(COLOR_SPACE_GROUND, 0.5 + t * 0.5)
		star_opacity = lerpf(0.0, 0.75, t)
	else:
		# Mesosphere & Space: 50km+
		var t := clampf((h - 50000.0) / 30000.0, 0.0, 1.0)
		top_color = COLOR_SPACE_TOP
		horizon_color = COLOR_SPACE_HORIZON.lerp(Color(0.02, 0.05, 0.15), t)
		ground_color = COLOR_SPACE_GROUND
		star_opacity = lerpf(0.75, 1.0, t)

	return {
		"sky_top": top_color,
		"sky_horizon": horizon_color,
		"ground_bottom": ground_color,
		"star_opacity": star_opacity
	}
