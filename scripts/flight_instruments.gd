extends RefCounted
## Read-only SI flight estimates; these never command the vehicle or guidance.
const Air = preload("res://scripts/atmosphere.gd")

static func ideal_delta_v(total_mass: float, usable_fuel: float, isp: float) -> float:
	if total_mass <= 0.0 or isp <= 0.0 or usable_fuel <= 0.0:
		return 0.0
	var final_mass := total_mass - usable_fuel
	if final_mass <= 0.0:
		return 0.0
	return isp * Air.SEA_LEVEL_GRAVITY * log(total_mass / final_mass)

static func thrust_to_weight(thrust: float, total_mass: float, altitude: float) -> float:
	return maxf(0.0, thrust) / (total_mass * Air.get_gravity(altitude)) if total_mass > 0.0 else 0.0

static func coast_apogee(altitude: float, vertical_speed: float) -> float:
	# Radial energy conservation under inverse-square gravity; excludes drag,
	# thrust and horizontal/orbital motion. INF means no bound radial apogee.
	var h := maxf(0.0, altitude)
	if vertical_speed <= 0.0:
		return h
	var mu := Air.SEA_LEVEL_GRAVITY * Air.EARTH_RADIUS * Air.EARTH_RADIUS
	var inverse_top_radius := 1.0 / (Air.EARTH_RADIUS + h) - vertical_speed * vertical_speed / (2.0 * mu)
	return 1.0 / inverse_top_radius - Air.EARTH_RADIUS if inverse_top_radius > 0.0 else INF
