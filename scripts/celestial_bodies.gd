class_name CelestialBodies
extends RefCounted
const SUN_MU := 1.32712440018e20
const EARTH_SOI := 924000000.0
const MARS_SOI := 577000000.0
static func mu(name: String) -> float:
	return SUN_MU if name == "Sun" else (OrbitalMechanics.MARS_MU if name == "Mars" else OrbitalMechanics.EARTH_MU)
static func radius(name: String) -> float:
	return 696340000.0 if name == "Sun" else (OrbitalMechanics.MARS_RADIUS if name == "Mars" else OrbitalMechanics.EARTH_RADIUS)
static func rotation(name: String) -> float:
	return 7.0882181e-5 if name == "Mars" else (SurfaceFrame.OMEGA if name == "Earth" else 0.0)
static func gravity(name: String, altitude: float) -> float:
	if name == "Earth": return Atmosphere.get_gravity(altitude)
	return mu(name)/pow(radius(name)+maxf(0,altitude),2)
static func pressure(name: String, altitude: float) -> float:
	if name == "Earth": return Atmosphere.get_pressure(altitude)
	return 610.0*exp(-maxf(0,altitude)/11100.0) if name == "Mars" else 0.0
static func density(name: String, altitude: float) -> float:
	if name == "Earth": return Atmosphere.get_density(altitude)
	return pressure(name,altitude)/(188.92*210.0) if name == "Mars" else 0.0
static func sound_speed(name: String, altitude: float) -> float:
	return Atmosphere.get_speed_of_sound(altitude) if name == "Earth" else sqrt(1.29*188.92*210.0)
