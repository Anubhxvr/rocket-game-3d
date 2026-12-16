class_name MissionCatalog
extends RefCounted
## Catalog of missions. Every mission flies in one world's environment and
## carries its own flight-profile numbers. Platform positions are deck target
## positions (Y = 2.0 m deck top).

const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

const DEFAULT_ID := "earth_coastal_01"

const _ORDER := [
	"earth_coastal_01",
	"earth_express",
	"earth_heavy_haul",
	"moon_touchdown",
	"moon_high_hop",
	"mercury_dash",
	"venus_descent",
	"mars_landing",
	"saturn_rings",
	"uranus_ice",
	"neptune_deep",
	"jupiter_clouds",
]

static func get_ids() -> Array:
	return _ORDER.duplicate()

static func get_default_id() -> String:
	return DEFAULT_ID

# Suggested rocket preset for each mission (menu hint + planet mission checks).
const RECOMMENDED_ROCKETS := {
	"earth_coastal_01": "Coastal Standard",
	"earth_express": "Interplanetary Heavy",
	"earth_heavy_haul": "Interplanetary Heavy",
	"moon_touchdown": "Lunar Scout",
	"moon_high_hop": "Lunar Scout",
	"mercury_dash": "Lunar Scout",
	"venus_descent": "Interplanetary Heavy",
	"mars_landing": "Lunar Scout",
	"saturn_rings": "Interplanetary Heavy",
	"uranus_ice": "Interplanetary Heavy",
	"neptune_deep": "Interplanetary Heavy",
	"jupiter_clouds": "Titan Ultra",
}

static func get_recommended_rocket_name(id: String) -> String:
	var key := id if RECOMMENDED_ROCKETS.has(id) else DEFAULT_ID
	return str(RECOMMENDED_ROCKETS.get(key, "Coastal Standard"))

static func get_mission(id: String) -> Dictionary:
	var missions := _build()
	var key := id if missions.has(id) else DEFAULT_ID
	var mission := (missions[key] as Dictionary).duplicate(true)
	mission["recommended_rocket"] = get_recommended_rocket_name(key)
	return mission

static func get_missions_for_planet(planet_id: String) -> Array:
	var out: Array = []
	var missions := _build()
	for id in _ORDER:
		var mission: Dictionary = missions[id]
		if mission.planet_id == planet_id:
			var copy: Dictionary = mission.duplicate(true)
			copy["recommended_rocket"] = get_recommended_rocket_name(id)
			out.append(copy)
	return out

static func _build() -> Dictionary:
	var out := {}
	out["earth_coastal_01"] = _make(
		"earth_coastal_01", "Coastal Flight / 01", "earth",
		"The classic two-stage coastal launch and twin sea recovery on Earth.",
		"Launch from the coastal complex, separate at 220 m/s and land the booster on Platform A and the ship on Platform B.",
		"Easy", 100, 18000.0, 220.0, 100000.0, 650.0, 300000.0,
		900.0, 60.0, 3500.0, -60.0)
	out["earth_express"] = _make(
		"earth_express", "Orbital Express", "earth",
		"A high, fast suborbital arc for a ship that wants to see the edge of space.",
		"Push the upper stage to a 42 km apogee. Separation at 260 m/s gives a faster fall and a hotter entry.",
		"Moderate", 250, 42000.0, 260.0, 100000.0, 700.0, 300000.0,
		900.0, 60.0, 3500.0, -60.0)
	out["earth_heavy_haul"] = _make(
		"earth_heavy_haul", "Heavy Haul", "earth",
		"A long-range sea recovery over farther platforms. Bring a rocket you built for the job.",
		"Recover over a wider ocean range: Platform A sits 1.1 km offshore and Platform B 3.9 km offshore.",
		"Moderate", 200, 18000.0, 220.0, 100000.0, 700.0, 300000.0,
		1100.0, 75.0, 3900.0, -90.0)
	out["moon_touchdown"] = _make(
		"moon_touchdown", "Lunar Touchdown", "moon",
		"Airless grey plains, low gravity and a black sky full of stars.",
		"Launch in lunar gravity (1.62 m/s²), separate at 180 m/s and set both stages down on the lunar decks.",
		"Easy", 200, 20000.0, 180.0, 100000.0, 800.0, 300000.0,
		700.0, 45.0, 2600.0, -75.0)
	out["moon_high_hop"] = _make(
		"moon_high_hop", "Lunar High Hop", "moon",
		"A towering ballistic hop over the Moon's craters, then a precise powered return.",
		"Reach a 34 km apogee over the Moon. With no atmosphere to slow you, all braking is on the engines.",
		"Moderate", 300, 34000.0, 210.0, 100000.0, 1000.0, 300000.0,
		700.0, 45.0, 2600.0, -75.0)
	out["mercury_dash"] = _make(
		"mercury_dash", "Mercury Dash", "mercury",
		"Close to the Sun, fast and airless. A bright, hard challenge on grey plains.",
		"Fly a 22 km hop in 3.70 m/s² gravity with no air. Every m/s of braking comes from the tanks.",
		"Moderate", 250, 22000.0, 200.0, 100000.0, 650.0, 300000.0,
		700.0, 50.0, 2500.0, -80.0)
	out["venus_descent"] = _make(
		"venus_descent", "Venus Descent", "venus",
		"Thick golden skies and heavy air. A slow, hot descent to the cloud-shrouded decks.",
		"Lift off through dense air in 8.87 m/s² gravity, then fall slowly through the orange sky to land both stages.",
		"Hard", 350, 18000.0, 200.0, 100000.0, 650.0, 300000.0,
		850.0, 55.0, 3200.0, -70.0)
	out["mars_landing"] = _make(
		"mars_landing", "Mars Landing", "mars",
		"Rusty horizons, thin cold air and lower gravity. Plant both stages on the Red Planet.",
		"Fly a 20 km arc in 3.71 m/s² gravity. The thin atmosphere helps a little on the way down, not much.",
		"Moderate", 300, 20000.0, 200.0, 100000.0, 650.0, 300000.0,
		800.0, 50.0, 3000.0, -70.0)
	out["saturn_rings"] = _make(
		"saturn_rings", "Saturn Ring Station", "saturn",
		"Golden haze and a distant Sun. Land beside the rings at the cloud-deck platforms.",
		"Ascend in 10.44 m/s² gravity to a 22 km apogee, separate at 220 m/s and recover both stages on the golden cloud sea.",
		"Extreme", 500, 22000.0, 220.0, 100000.0, 750.0, 300000.0,
		1000.0, 70.0, 3600.0, -80.0)
	out["uranus_ice"] = _make(
		"uranus_ice", "Uranus Ice Giant", "uranus",
		"Pale cyan skies on a tilted ice giant; weak sunlight over cool cloud tops.",
		"Fly a 22 km arc in 8.87 m/s² gravity. Separation at 210 m/s; plan your fuel carefully for the floating decks.",
		"Hard", 450, 22000.0, 210.0, 100000.0, 700.0, 300000.0,
		900.0, 55.0, 3200.0, -65.0)
	out["neptune_deep"] = _make(
		"neptune_deep", "Neptune Deep Blue", "neptune",
		"The farthest world, lit by a dim Sun. Dark blue cloud decks wait at the edge of the map.",
		"A 24 km arc in 11.15 m/s² gravity above the cloud sea. Separate at 230 m/s and land gently in dim sunlight.",
		"Extreme", 550, 24000.0, 230.0, 100000.0, 750.0, 300000.0,
		950.0, 60.0, 3300.0, -70.0)
	out["jupiter_clouds"] = _make(
		"jupiter_clouds", "Jupiter Cloud Deck", "jupiter",
		"King of Planets. Huge gravity and towering cloud tops make this the hardest flight.",
		"Bring a rocket built for extreme gravity: Jupiter pulls with 24.79 m/s². Separate at 300 m/s, climb above 12 km and recover both stages on the floating cloud decks.",
		"Legendary", 600, 8000.0, 300.0, 100000.0, 750.0, 300000.0,
		900.0, 65.0, 2200.0, -75.0)
	return out

static func _make(
		id: String, name: String, planet_id: String, description: String, brief: String,
		difficulty: String, reward_xp: int, ship_apogee: float, separation_speed: float,
		ship_ascent_reserve: float, recovery_timeout: float, ship_propellant: float,
		a_x: float, a_z: float, b_x: float, b_z: float) -> Dictionary:
	assert(PlanetCatalogScript.has_planet(planet_id), "Unknown planet in mission " + id)
	return {
		"id": id,
		"name": name,
		"planet_id": planet_id,
		"description": description,
		"brief": brief,
		"difficulty": difficulty,
		"reward_xp": reward_xp,
		"ship_apogee": ship_apogee,
		"separation_speed": separation_speed,
		"ship_ascent_reserve": ship_ascent_reserve,
		"recovery_timeout": recovery_timeout,
		"ship_propellant": ship_propellant,
		"platform_a": Vector3(a_x, 2.0, a_z),
		"platform_b": Vector3(b_x, 2.0, b_z),
	}
