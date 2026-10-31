class_name Atmosphere
extends Node

# Atmospheric constants (Earth approximation)
const SEA_LEVEL_DENSITY: float = 1.225 # kg/m^3
const SEA_LEVEL_PRESSURE: float = 101325.0 # Pa
const ATMOSPHERE_TOP: float = 100000.0 # Karman reference; density still decays continuously
const EARTH_RADIUS: float = 6371000.0 # meters
const SEA_LEVEL_GRAVITY: float = 9.80665 # m/s^2
const AIR_GAS_CONSTANT: float = 287.05287 # J/(kg K), dry air
# ISA lapse layers, geopotential metres. RocketPy reference and notice:
# docs/GITHUB_REFERENCES.md and docs/references/RocketPy-LICENSE.txt.
const LAYER_HEIGHTS = [0.0, 11000.0, 20000.0, 32000.0, 47000.0, 51000.0, 71000.0, 84852.0]
const LAYER_TEMPERATURES = [288.15, 216.65, 216.65, 228.65, 270.65, 270.65, 214.65, 186.946]
const LAPSE_RATES = [-0.0065, 0.0, 0.001, 0.0028, 0.0, -0.0028, -0.002, 0.0]
static var layer_pressures: PackedFloat64Array = _build_layer_pressures()

static func _pressure_in_layer(index: int, delta_h: float, base_pressure: float) -> float:
	var temperature: float = LAYER_TEMPERATURES[index]
	var lapse: float = LAPSE_RATES[index]
	if lapse == 0.0:
		return base_pressure * exp(-SEA_LEVEL_GRAVITY * delta_h / (AIR_GAS_CONSTANT * temperature))
	return base_pressure * pow(temperature / (temperature + lapse * delta_h), SEA_LEVEL_GRAVITY / (AIR_GAS_CONSTANT * lapse))

static func _build_layer_pressures() -> PackedFloat64Array:
	var pressures := PackedFloat64Array([SEA_LEVEL_PRESSURE])
	for i in range(1, LAYER_HEIGHTS.size()):
		pressures.append(_pressure_in_layer(i - 1, LAYER_HEIGHTS[i] - LAYER_HEIGHTS[i - 1], pressures[i - 1]))
	return pressures

static func _geopotential_height(altitude_m: float) -> float:
	var h := maxf(0.0, altitude_m)
	# Hydrostatic layers use constant g at geopotential height, not geometric ASL.
	return EARTH_RADIUS * h / (EARTH_RADIUS + h)

static func _layer_index(height: float) -> int:
	for i in range(LAYER_HEIGHTS.size() - 1, -1, -1):
		if height >= LAYER_HEIGHTS[i]:
			return i
	return 0

static func get_temperature(altitude_m: float) -> float:
	var height := _geopotential_height(altitude_m)
	var i := _layer_index(height)
	# Above ~86 km geometric altitude: continuous isothermal game extension,
	# not a thermosphere/composition model. Local Mach is only indicative there.
	return LAYER_TEMPERATURES[i] + LAPSE_RATES[i] * (height - LAYER_HEIGHTS[i])

static func get_speed_of_sound(altitude_m: float) -> float:
	return sqrt(1.4 * AIR_GAS_CONSTANT * get_temperature(altitude_m))

# Visual sky color milestones
const COLOR_SEA_LEVEL_TOP := Color(0.25, 0.55, 0.95)
const COLOR_SEA_LEVEL_HORIZON := Color(0.70, 0.82, 0.95)
const COLOR_SEA_LEVEL_GROUND := Color(0.20, 0.35, 0.25)

const COLOR_STRATO_TOP := Color(0.06, 0.12, 0.32)
const COLOR_STRATO_HORIZON := Color(0.22, 0.45, 0.75)

const COLOR_SPACE_TOP := Color(0.01, 0.01, 0.03)
const COLOR_SPACE_HORIZON := Color(0.08, 0.20, 0.45) # thin blue atmospheric rim
const COLOR_SPACE_GROUND := Color(0.02, 0.04, 0.08)

# Singleton helper
static var instance: Atmosphere = null

func _init() -> void:
	instance = self

static func get_density(altitude_m: float) -> float:
	return get_pressure(altitude_m) / (AIR_GAS_CONSTANT * get_temperature(altitude_m))

static func get_pressure(altitude_m: float) -> float:
	var height := _geopotential_height(altitude_m)
	var i := _layer_index(height)
	return _pressure_in_layer(i, height - LAYER_HEIGHTS[i], layer_pressures[i])

static func get_gravity(altitude_m: float) -> float:
	var r := EARTH_RADIUS + maxf(0.0, altitude_m)
	var ratio := EARTH_RADIUS / r
	return SEA_LEVEL_GRAVITY * (ratio * ratio)

static func get_dynamic_pressure(altitude_m: float, speed_mps: float) -> float:
	var rho := get_density(altitude_m)
	return 0.5 * rho * speed_mps * speed_mps

# Aerothermal heating parameter (proportional to rho * v^3)
# Returns 0.0 to 1.0 intensity
static func get_heating_factor(altitude_m: float, speed_mps: float) -> float:
	if speed_mps < 250.0 or altitude_m > ATMOSPHERE_TOP:
		return 0.0
	var rho := get_density(altitude_m)
	# Normalization: At 600 m/s at 15 km (rho ~ 0.16), heating is prominent
	var raw := rho * pow(speed_mps / 500.0, 3.0) * 1.5
	return clampf(raw, 0.0, 1.0)

# Continuous sky parameters based on altitude
static func get_sky_parameters(altitude_m: float) -> Dictionary:
	var h := maxf(0.0, altitude_m)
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
