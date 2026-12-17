extends SceneTree
## Checks the planet catalog, mission catalog and multi-planet atmosphere model.
## Run: godot --headless --path . --fixed-fps 60 --script tests/worlds_checks.gd
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")

var failures: Array[String] = []
var checks_run := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)

func near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func color_near(a: Color, b: Color, tol: float = 0.002) -> bool:
	return near(a.r, b.r, tol) and near(a.g, b.g, tol) and near(a.b, b.b, tol)

func finite_color(c: Color) -> bool:
	return is_finite(c.r) and is_finite(c.g) and is_finite(c.b)

func finite_vec(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

func sky_near(a: Dictionary, b: Dictionary, tol: float = 0.002) -> bool:
	return color_near(a.sky_top, b.sky_top, tol) and color_near(a.sky_horizon, b.sky_horizon, tol) \
		and color_near(a.ground_bottom, b.ground_bottom, tol) and near(a.star_opacity, b.star_opacity, tol)

func check_planets() -> void:
	var expected_order := ["mercury", "venus", "earth", "moon", "mars", "jupiter", "saturn", "uranus", "neptune"]
	check(PlanetCatalogScript.get_ids() == expected_order, "Planet order mismatch: " + str(PlanetCatalogScript.get_ids()))
	check(PlanetCatalogScript.get_ids().size() == 9, "Expected 9 worlds")
	check(not PlanetCatalogScript.has_planet("pluto"), "Unknown id 'pluto' must not exist")
	for id in expected_order:
		check(PlanetCatalogScript.has_planet(id), "Missing planet " + id)
		var p: Dictionary = PlanetCatalogScript.get_planet(id)
		var label: String = "planet " + str(id)
		check(p.get("id") == id, label + ": id mismatch")
		for key in ["name", "subtitle", "description", "difficulty"]:
			check(typeof(p.get(key)) == TYPE_STRING and String(p.get(key)).length() > 0, label + ": bad string " + key)
		check(p.difficulty in ["Easy", "Moderate", "Hard", "Extreme", "Legendary"], label + ": difficulty " + str(p.difficulty))
		check(typeof(p.get("facts")) == TYPE_ARRAY and p.facts.size() == 3, label + ": needs 3 facts")
		if typeof(p.get("facts")) == TYPE_ARRAY:
			for fact in p.facts:
				check(typeof(fact) == TYPE_STRING and String(fact).length() > 0, label + ": fact not a string")
		check(typeof(p.get("is_gas_giant")) == TYPE_BOOL, label + ": is_gas_giant not bool")
		for key in ["surface_gravity", "radius_m", "surface_density", "scale_height", "surface_pressure",
				"atmosphere_top", "sun_energy", "apogee", "separation_altitude", "separation_speed", "ship_ascent_reserve",
				"recovery_timeout", "ship_propellant", "recommended_twr"]:
			var value = p.get(key)
			check((typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and is_finite(float(value)) and float(value) >= 0.0,
				label + ": bad number " + key + " = " + str(value))
		check(float(p.surface_gravity) > 0.0 and float(p.radius_m) > 0.0, label + ": gravity/radius must be positive")
		check(float(p.scale_height) > 0.0 and float(p.atmosphere_top) > 0.0, label + ": scale height/top must be positive")
		check(float(p.apogee) > 0.0 and float(p.separation_speed) > 0.0 and float(p.separation_altitude) > 0.0, label + ": mission numbers must be positive")
		check(float(p.separation_altitude) < float(p.apogee), label + ": separation altitude must be below apogee")
		check(float(p.ship_ascent_reserve) > 0.0 and float(p.recovery_timeout) > 0.0 and float(p.ship_propellant) > 0.0, label + ": fuel/time values must be positive")
		check(float(p.recommended_twr) >= 1.0, label + ": recommended_twr too low")
		check(typeof(p.get("xp_reward")) == TYPE_INT and int(p.xp_reward) >= 100 and int(p.xp_reward) <= 600, label + ": xp_reward out of range")
		for key in ["sky_top", "sky_horizon", "sky_ground", "ambient_color", "ground_color", "ocean_color", "accent"]:
			check(typeof(p.get(key)) == TYPE_COLOR and finite_color(p[key]), label + ": bad color " + key)
		for key in ["platform_a", "platform_b"]:
			var pos = p.get(key)
			check(typeof(pos) == TYPE_VECTOR3 and finite_vec(pos), label + ": bad platform " + key)
			if typeof(pos) == TYPE_VECTOR3:
				check(near(pos.y, 2.0, 1e-6), label + ": platform deck target Y must be 2.0")
				check(pos.x > 0.0 and pos.x <= 250000.0, label + ": platform X out of range")
				check(absf(pos.z) <= 150.0, label + ": platform Z out of range")
		if id in ["moon", "mercury"]:
			check(near(float(p.surface_density), 0.0, 1e-9) and near(float(p.surface_pressure), 0.0, 1e-9), label + ": airless world must have zero density and pressure")
			check(not p.is_gas_giant, label + ": airless rocky world marked gas giant")
		if id in ["jupiter", "saturn", "uranus", "neptune"]:
			check(p.is_gas_giant, label + ": must be a gas giant")
			check(float(p.surface_density) > 0.0, label + ": gas giant needs thin cloud-deck atmosphere")
		if id in ["earth", "venus", "mars"]:
			check(not p.is_gas_giant, label + ": must not be a gas giant")
			check(float(p.surface_density) > 0.0, label + ": needs atmosphere density")
			check(float(p.surface_pressure) > 0.0, label + ": needs atmosphere pressure")
	# get_planet returns a copy.
	var earth_copy: Dictionary = PlanetCatalogScript.get_planet("earth")
	earth_copy.name = "MUTATED"
	earth_copy.platform_a = Vector3.ZERO
	earth_copy.facts.append("extra")
	var earth_again: Dictionary = PlanetCatalogScript.get_planet("earth")
	check(earth_again.name == "Earth", "get_planet did not return a copy (name)")
	check(earth_again.platform_a.is_equal_approx(Vector3(900, 2, 60)), "get_planet did not return a copy (platform)")
	check(earth_again.facts.size() == 3, "get_planet did not deep-copy facts")
	var unknown: Dictionary = PlanetCatalogScript.get_planet("not_a_planet")
	check(unknown.get("id") == "earth", "Unknown planet id must fall back to earth")

func check_earth_baseline() -> void:
	var e: Dictionary = PlanetCatalogScript.get_planet("earth")
	check(near(float(e.surface_gravity), 9.80665, 1e-9), "Earth gravity baseline")
	check(near(float(e.radius_m), 6371000.0, 1e-6), "Earth radius baseline")
	check(near(float(e.surface_density), 1.225, 1e-9), "Earth density baseline")
	check(near(float(e.scale_height), 7500.0, 1e-9), "Earth scale height baseline")
	check(near(float(e.surface_pressure), 101325.0, 1e-6), "Earth pressure baseline")
	check(near(float(e.atmosphere_top), 50000.0, 1e-9), "Earth atmosphere top baseline")
	check(color_near(e.sky_top, Color(0.25, 0.55, 0.95)), "Earth sky top baseline")
	check(color_near(e.sky_horizon, Color(0.70, 0.82, 0.95)), "Earth sky horizon baseline")
	check(color_near(e.sky_ground, Color(0.20, 0.35, 0.25)), "Earth sky ground baseline")
	check(e.platform_a.is_equal_approx(Vector3(900, 2, 60)), "Earth platform A baseline")
	check(e.platform_b.is_equal_approx(Vector3(45000, 2, -60)), "Earth platform B baseline")
	check(near(float(e.apogee), 65000.0, 1e-9), "Earth apogee baseline")
	check(near(float(e.separation_altitude), 30000.0, 1e-9), "Earth separation altitude baseline")
	check(near(float(e.separation_speed), 900.0, 1e-9), "Earth separation speed baseline")
	check(near(float(e.ship_ascent_reserve), 100000.0, 1e-9), "Earth ascent reserve baseline")
	check(near(float(e.recovery_timeout), 900.0, 1e-9), "Earth recovery timeout baseline")
	check(near(float(e.ship_propellant), 300000.0, 1e-9), "Earth ship propellant baseline")
	check(int(e.xp_reward) == 100, "Earth xp reward baseline")

func check_missions() -> void:
	var ids: Array = MissionCatalogScript.get_ids()
	check(ids.size() >= 10, "Expected at least 10 missions, got %d" % ids.size())
	check(MissionCatalogScript.get_default_id() == "earth_orbit_01", "Default mission id")
	check(ids.has("earth_orbit_01") and ids.has("earth_coastal_01"), "Default mission must be in ids")
	var seen := {}
	for id in ids:
		check(not seen.has(id), "Duplicate mission id " + str(id))
		seen[id] = true
		var m: Dictionary = MissionCatalogScript.get_mission(id)
		var label := "mission " + str(id)
		check(m.get("id") == id, label + ": id mismatch")
		for key in ["name", "description", "brief", "difficulty", "planet_id"]:
			check(typeof(m.get(key)) == TYPE_STRING and String(m.get(key)).length() > 0, label + ": bad string " + key)
		check(PlanetCatalogScript.has_planet(String(m.planet_id)), label + ": unknown planet_id " + str(m.planet_id))
		check(m.difficulty in ["Easy", "Moderate", "Hard", "Extreme", "Legendary"], label + ": difficulty " + str(m.difficulty))
		check(typeof(m.get("reward_xp")) == TYPE_INT and int(m.reward_xp) > 0, label + ": reward_xp")
		for key in ["ship_apogee", "separation_altitude", "separation_speed", "ship_ascent_reserve", "recovery_timeout", "ship_propellant"]:
			var value = m.get(key)
			check((typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and is_finite(float(value)) and float(value) > 0.0, label + ": bad number " + key)
		check(float(m.separation_altitude) < float(m.ship_apogee), label + ": separation altitude must be below ship apogee")
		for key in ["platform_a", "platform_b"]:
			var pos = m.get(key)
			check(typeof(pos) == TYPE_VECTOR3 and finite_vec(pos) and near(pos.y, 2.0, 1e-6) and pos.x > 0.0 and pos.x <= 250000.0 and absf(pos.z) <= 150.0, label + ": bad " + key)
	# Unknown id falls back to default.
	check(MissionCatalogScript.get_mission("no_such_mission").get("id") == "earth_orbit_01", "Unknown mission must fall back to default")
	# Default mission equals baseline numbers.
	var d: Dictionary = MissionCatalogScript.get_mission("earth_coastal_01")
	check(d.planet_id == "earth", "Default mission planet")
	check(near(float(d.ship_apogee), 65000.0, 1e-9), "Default mission apogee")
	check(near(float(d.separation_altitude), 30000.0, 1e-9), "Default mission separation altitude")
	check(near(float(d.separation_speed), 900.0, 1e-9), "Default mission separation speed")
	check(near(float(d.ship_ascent_reserve), 100000.0, 1e-9), "Default mission ascent reserve")
	check(near(float(d.recovery_timeout), 900.0, 1e-9), "Default mission timeout")
	check(near(float(d.ship_propellant), 300000.0, 1e-9), "Default mission ship propellant")
	check(d.platform_a.is_equal_approx(Vector3(900, 2, 60)), "Default mission platform A")
	check(d.platform_b.is_equal_approx(Vector3(45000, 2, -60)), "Default mission platform B")
	# Real staging targets: Earth hops separate at 30-40 km and 900-1200 m/s;
	# the orbital mission separates at 65-70 km and 1.6-2.0 km/s.
	for hop_id in ["earth_coastal_01", "earth_heavy_haul"]:
		var hop: Dictionary = MissionCatalogScript.get_mission(hop_id)
		check(float(hop.separation_altitude) >= 30000.0 and float(hop.separation_altitude) <= 40000.0, hop_id + ": hop separation altitude not in 30-40 km")
		check(float(hop.separation_speed) >= 900.0 and float(hop.separation_speed) <= 1200.0, hop_id + ": hop separation speed not in 900-1200 m/s")
	var orbital: Dictionary = MissionCatalogScript.get_mission("earth_express")
	check(float(orbital.separation_altitude) >= 65000.0 and float(orbital.separation_altitude) <= 70000.0, "earth_express: orbital separation altitude not in 65-70 km")
	check(float(orbital.separation_speed) >= 1600.0 and float(orbital.separation_speed) <= 2000.0, "earth_express: orbital separation speed not in 1.6-2.0 km/s")
	# Downrange Platform B positions match the staging profile (larger map).
	check(float(orbital.platform_b.x) > 20000.0, "earth_express: Platform B should be far downrange for the orbital mission")
	# Every planet has at least one mission; Earth has extra variants.
	for pid in PlanetCatalogScript.get_ids():
		var list: Array = MissionCatalogScript.get_missions_for_planet(pid)
		check(list.size() >= 1, "No mission for planet " + pid)
		for m in list:
			check(m.planet_id == pid, "get_missions_for_planet returned wrong planet for " + str(m.id))
	var earth_missions: Array = MissionCatalogScript.get_missions_for_planet("earth")
	check(earth_missions.size() >= 3, "Earth should have the baseline plus at least two extra variants")
	var moon_missions: Array = MissionCatalogScript.get_missions_for_planet("moon")
	check(moon_missions.size() >= 2, "Moon should have at least two missions")
	# get_mission returns a copy.
	var m_copy: Dictionary = MissionCatalogScript.get_mission("mars_landing")
	m_copy.name = "MUTATED"
	m_copy.platform_a = Vector3.ZERO
	check(MissionCatalogScript.get_mission("mars_landing").name != "MUTATED", "get_mission did not return a copy")
	check(MissionCatalogScript.get_mission("mars_landing").platform_a.is_equal_approx(Vector3(800, 2, 50)), "get_mission platform copy failure")

func check_atmosphere() -> void:
	Atmosphere.reset_to_earth()
	check(Atmosphere.active_planet_id == "earth", "Default active planet")
	# Earth baseline formulas.
	check(near(Atmosphere.get_density(0.0), 1.225, 1e-9), "Earth density at datum")
	check(near(Atmosphere.get_density(-10.0), 1.225, 1e-9), "Earth density clamped below datum")
	check(near(Atmosphere.get_pressure(0.0), 101325.0, 1e-6), "Earth pressure at datum")
	check(near(Atmosphere.get_pressure(-10.0), 101325.0, 1e-6), "Earth pressure clamped below datum")
	check(near(Atmosphere.get_gravity(0.0), 9.80665, 1e-9), "Earth gravity at datum")
	check(near(Atmosphere.get_gravity(0.0), Atmosphere.get_gravity(-50.0), 1e-9), "Earth gravity clamped below datum")
	for h in [12000.0, 50000.0, 100000.0]:
		var rho_expected := Atmosphere.SEA_LEVEL_DENSITY * exp(-h / Atmosphere.SCALE_HEIGHT)
		check(near(Atmosphere.get_density(h), rho_expected, rho_expected * 1e-6), "Earth density formula at %.0f" % h)
		var p_expected := Atmosphere.SEA_LEVEL_PRESSURE * exp(-h / Atmosphere.SCALE_HEIGHT)
		check(near(Atmosphere.get_pressure(h), p_expected, p_expected * 1e-6), "Earth pressure formula at %.0f" % h)
		var g_expected := Atmosphere.SEA_LEVEL_GRAVITY * pow(Atmosphere.EARTH_RADIUS / (Atmosphere.EARTH_RADIUS + h), 2.0)
		check(near(Atmosphere.get_gravity(h), g_expected, g_expected * 1e-6), "Earth gravity formula at %.0f" % h)
	check(near(Atmosphere.get_dynamic_pressure(0.0, 100.0), 0.5 * 1.225 * 100.0 * 100.0, 1e-6), "Earth dynamic pressure")
	check(near(Atmosphere.get_heating_factor(15000.0, 600.0), 0.1658 * pow(1.2, 3.0) * 1.5, 0.01), "Earth heating reference value")
	# Legacy Earth sky parity at milestones.
	var s0: Dictionary = Atmosphere.get_sky_parameters(0.0)
	check(color_near(s0.sky_top, Atmosphere.COLOR_SEA_LEVEL_TOP), "Earth 0 km top")
	check(color_near(s0.sky_horizon, Atmosphere.COLOR_SEA_LEVEL_HORIZON), "Earth 0 km horizon")
	check(color_near(s0.ground_bottom, Atmosphere.COLOR_SEA_LEVEL_GROUND), "Earth 0 km ground")
	check(near(s0.star_opacity, 0.0, 1e-6), "Earth 0 km stars")
	var s12: Dictionary = Atmosphere.get_sky_parameters(12000.0)
	check(color_near(s12.sky_top, Atmosphere.COLOR_STRATO_TOP), "Earth 12 km top")
	check(color_near(s12.sky_horizon, Atmosphere.COLOR_STRATO_HORIZON), "Earth 12 km horizon")
	check(color_near(s12.ground_bottom, Atmosphere.COLOR_SEA_LEVEL_GROUND.lerp(Atmosphere.COLOR_SPACE_GROUND, 0.5)), "Earth 12 km ground")
	check(near(s12.star_opacity, 0.0, 1e-6), "Earth 12 km stars")
	var s50: Dictionary = Atmosphere.get_sky_parameters(50000.0)
	check(color_near(s50.sky_top, Atmosphere.COLOR_SPACE_TOP), "Earth 50 km top")
	check(color_near(s50.sky_horizon, Atmosphere.COLOR_SPACE_HORIZON), "Earth 50 km horizon")
	check(color_near(s50.ground_bottom, Atmosphere.COLOR_SPACE_GROUND), "Earth 50 km ground")
	check(near(s50.star_opacity, 0.75, 1e-6), "Earth 50 km stars")
	var s80: Dictionary = Atmosphere.get_sky_parameters(80000.0)
	check(near(s80.star_opacity, 1.0, 1e-6), "Earth 80 km stars")
	for h in [12000.0, 50000.0]:
		check(sky_near(Atmosphere.get_sky_parameters(h - 0.01), Atmosphere.get_sky_parameters(h + 0.01)), "Earth sky continuity at %.0f" % h)

	var top_altitudes := {"moon": 30000.0, "mercury": 30000.0, "mars": 40000.0, "venus": 60000.0, "earth": 50000.0, "jupiter": 80000.0, "saturn": 90000.0, "uranus": 60000.0, "neptune": 60000.0}
	for id in PlanetCatalogScript.get_ids():
		Atmosphere.set_active_planet(id)
		var planet: Dictionary = Atmosphere.get_active_planet()
		var label: String = "atmosphere " + str(id)
		check(Atmosphere.active_planet_id == id and planet.get("id") == id, label + ": active planet not applied")
		var rho0: float = planet.surface_density
		var p0: float = planet.surface_pressure
		var g0: float = planet.surface_gravity
		var radius: float = planet.radius_m
		var scale: float = planet.scale_height
		var top: float = float(top_altitudes[id])
		check(near(float(planet.atmosphere_top), top, 1e-6), label + ": unexpected atmosphere_top")
		check(near(Atmosphere.get_density(0.0), rho0, 1e-9), label + ": datum density")
		check(near(Atmosphere.get_density(-5.0), rho0, 1e-9), label + ": negative altitude density clamp")
		check(near(Atmosphere.get_pressure(0.0), p0, maxf(1e-6, absf(p0) * 1e-9)), label + ": datum pressure")
		check(near(Atmosphere.get_pressure(-5.0), p0, maxf(1e-6, absf(p0) * 1e-9)), label + ": negative altitude pressure clamp")
		check(near(Atmosphere.get_gravity(0.0), g0, 1e-6), label + ": datum gravity")
		check(near(Atmosphere.get_gravity(-5.0), g0, 1e-6), label + ": negative altitude gravity clamp")
		check(near(Atmosphere.get_gravity(radius), g0 * 0.25, g0 * 1e-6), label + ": inverse-square gravity at one radius altitude")
		check(Atmosphere.get_dynamic_pressure(0.0, 100.0) >= 0.0 and is_finite(Atmosphere.get_dynamic_pressure(0.0, 100.0)), label + ": dynamic pressure finite")
		check(near(Atmosphere.get_heating_factor(10000.0, 100.0), 0.0, 1e-9), label + ": slow flight heating")
		var heating := Atmosphere.get_heating_factor(10000.0, 600.0)
		check(heating >= 0.0 and heating <= 1.0 and is_finite(heating), label + ": heating range")
		var sky0: Dictionary = Atmosphere.get_sky_parameters(0.0)
		var sky_top: Dictionary = Atmosphere.get_sky_parameters(top)
		var sky_high: Dictionary = Atmosphere.get_sky_parameters(top + 50000.0)
		for s in [sky0, sky_top, sky_high]:
			check(finite_color(s.sky_top) and finite_color(s.sky_horizon) and finite_color(s.ground_bottom), label + ": non-finite sky color")
			check(is_finite(s.star_opacity) and s.star_opacity >= 0.0 and s.star_opacity <= 1.0, label + ": star opacity range")
		check(sky_near(Atmosphere.get_sky_parameters(0.0), Atmosphere.get_sky_parameters(0.001), 0.001), label + ": sky continuity at datum")
		check(sky_near(Atmosphere.get_sky_parameters(top - 0.01), Atmosphere.get_sky_parameters(top + 0.01)), label + ": sky continuity at top")
		if id != "earth":
			check(sky_near(sky_top, sky_high), label + ": sky constant above top")
		if rho0 <= 0.0:
			check(near(Atmosphere.get_density(0.0), 0.0, 1e-9) and near(Atmosphere.get_density(100000.0), 0.0, 1e-9), label + ": airless density must be zero")
			check(near(Atmosphere.get_pressure(0.0), 0.0, 1e-9) and near(Atmosphere.get_pressure(100000.0), 0.0, 1e-9), label + ": airless pressure must be zero")
			check(near(Atmosphere.get_heating_factor(10000.0, 600.0), 0.0, 1e-9), label + ": airless heating must be zero")
			check(near(Atmosphere.get_dynamic_pressure(0.0, 100.0), 0.0, 1e-9), label + ": airless dynamic pressure must be zero")
			check(near(sky0.star_opacity, Atmosphere.AIRLESS_STAR_OPACITY, 1e-6) and sky0.star_opacity >= 0.9, label + ": airless stars must stay visible at datum")
			check(sky0.sky_top.r < 0.05 and sky0.sky_top.g < 0.05 and sky0.sky_top.b < 0.05, label + ": airless sky must be near black")
			check(sky_near(sky0, sky_top, 0.0001), label + ": airless sky must not change with altitude")
		else:
			check(near(Atmosphere.get_density(top), rho0 * exp(-top / scale), rho0 * exp(-top / scale) * 1e-5), label + ": density formula")
			check(near(Atmosphere.get_density(100000.0), rho0 * exp(-100000.0 / scale), maxf(1e-12, rho0 * exp(-100000.0 / scale) * 1e-5)), label + ": density formula at 100 km")
			check(near(Atmosphere.get_pressure(top), p0 * exp(-top / scale), maxf(1e-6, p0 * exp(-top / scale) * 1e-5)), label + ": pressure formula")
			check(near(Atmosphere.get_density(top - 0.01), Atmosphere.get_density(top + 0.01), maxf(1e-9, rho0 * 1e-4)), label + ": density continuous at top")
			check(near(sky0.sky_top.r, Color(planet.sky_top).r, 1e-5) and near(sky0.sky_top.g, Color(planet.sky_top).g, 1e-5), label + ": datum sky_top uses planet palette")
			check(near(sky0.sky_horizon.b, Color(planet.sky_horizon).b, 1e-5), label + ": datum sky_horizon uses planet palette")
			check(near(sky0.star_opacity, 0.0, 1e-6), label + ": stars hidden at datum")
			check(color_near(sky_top.sky_top, Atmosphere.COLOR_SPACE_TOP), label + ": top sky reaches space palette")
			if id != "earth":
				check(near(sky_top.star_opacity, 0.90, 1e-6), label + ": top star opacity")
			check(Atmosphere.get_heating_factor(top, 600.0) >= 0.0, label + ": heating at top finite")
	Atmosphere.set_active_planet("nope")
	check(Atmosphere.active_planet_id == "earth", "Invalid planet id must fall back to earth")
	Atmosphere.reset_to_earth()
	check(near(Atmosphere.get_density(0.0), 1.225, 1e-9), "reset_to_earth density")
	check(color_near(Atmosphere.get_sky_parameters(0.0).sky_top, Atmosphere.COLOR_SEA_LEVEL_TOP), "reset_to_earth sky")

func run() -> void:
	check_planets()
	check_earth_baseline()
	check_missions()
	check_atmosphere()
	print("WORLDS_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks_run, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
