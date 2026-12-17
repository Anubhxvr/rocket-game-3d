extends SceneTree
const PlanetThemeScript = preload("res://scripts/planet_theme.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
## Round 2 theme checks: 9 PlanetTheme resources load, physical fields match
## PlanetCatalog exactly, airless and gas-giant rules hold, sun direction sign is
## consistent between the light (+Z), sky and curved ground, apply is null-safe,
## idempotent and restores colours, and persistent scenery node counts stay fixed.

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func count_descendants(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		total += 1 + count_descendants(child)
	return total

func finite_color(c: Color) -> bool:
	return is_finite(c.r) and is_finite(c.g) and is_finite(c.b)

func v3_from_color(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

func lin(c: Color) -> Color:
	return c.srgb_to_linear()

func shader_color(mat: ShaderMaterial, param: String) -> Color:
	var v = mat.get_shader_parameter(param)
	if v is Vector3:
		var vv := v as Vector3
		return Color(vv.x, vv.y, vv.z)
	return Color(INF, INF, INF)

func near(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps

func run() -> void:
	preload("res://scripts/save_store.gd").delete_file()
	PlanetThemeScript.clear_cache()
	var themes: Dictionary = PlanetThemeScript.load_all()
	var ids: Array = PlanetCatalogScript.get_ids()
	check(themes.size() == 9 and ids.size() == 9, "Expected 9 themes, got %d" % themes.size())
	var all_finite := true
	for id in ids:
		var t = themes.get(id)
		check(t is PlanetTheme, "Theme missing for " + str(id))
		if not (t is PlanetTheme):
			continue
		var th := t as PlanetTheme
		check(th.planet_id == str(id), "Theme id mismatch: " + str(id))
		check(th.radius_m > 0.0 and th.surface_gravity > 0.0 and th.scale_height > 0.0 and th.atmosphere_top > 0.0, "Non-finite physical values: " + str(id))
		# Physics values come from the same resource.
		var planet: Dictionary = PlanetCatalogScript.get_planet(str(id))
		for field in ["radius_m", "surface_gravity", "surface_density", "scale_height", "surface_pressure", "atmosphere_top"]:
			check(near(float(planet.get(field, -1.0)), float(th.get(field)), 0.000001), "Physics mismatch %s.%s: %s vs %s" % [str(id), field, str(planet.get(field)), str(th.get(field))])
		check(th.sun_elevation_deg >= 25.0 and th.sun_elevation_deg <= 35.0, "Sun elevation out of 25-35 deg: " + str(id))
		check(th.sun_energy > 0.0 and is_finite(th.sun_energy), "Sun energy invalid: " + str(id))
		for color_field in ["sea_deep", "sea_shallow", "land_green", "land_brown", "sand", "rock", "foam", "sky_zenith", "sky_horizon", "sky_haze", "sky_deep_blue", "sky_space_zenith", "sky_space_horizon", "sky_rim", "sun_color", "sunset_color", "cloud_color", "ambient_color", "light_color", "platform_a", "platform_b"]:
			var c = th.get(color_field)
			if not (c is Color and finite_color(c as Color)):
				all_finite = false
	check(all_finite, "Some theme colours are not finite")

	# --- Airless rules (Mercury, Moon) ---
	for air_id in ["mercury", "moon"]:
		var t := themes[air_id] as PlanetTheme
		check(t.airless and t.star_always, air_id + ": must be airless with stars always")
		check(t.surface_density == 0.0 and t.atmosphere_top > 0.0, air_id + ": airless density/top")
		check(not t.has_ocean and not t.has_clouds and t.cloud_amount == 0.0, air_id + ": airless must have no ocean/clouds")
		check(t.has_clouds == false and t.cloud_amount == 0.0, air_id + ": clouds off")
	# --- Gas giant rules ---
	for gas_id in ["jupiter", "saturn", "uranus", "neptune"]:
		var t := themes[gas_id] as PlanetTheme
		check(t.is_gas_giant, gas_id + ": must be a gas giant")
		check(not t.has_ocean, gas_id + ": gas giant has no solid surface/ocean")
		check(t.has_clouds and t.cloud_amount > 0.5, gas_id + ": gas giant cloud-top theme")
	# --- Earth rules ---
	var earth := themes["earth"] as PlanetTheme
	check(earth.has_ocean and earth.has_clouds and not earth.airless and not earth.is_gas_giant, "Earth flags wrong")
	check(earth.sun_elevation_deg >= 25.0 and earth.sun_elevation_deg <= 35.0, "Earth sun elevation must be 25-35 deg")
	var earth_dir := PlanetThemeScript.sun_direction(earth)
	check(earth_dir.y > 0.45 and earth_dir.y < 0.56, "Earth sun is not about 30 deg up: %.3f" % earth_dir.y)
	check(earth_dir.x > 0.4 and earth_dir.z < 0.0, "Earth sun should be over the sea (+X) ahead of the -Z view for glint: " + str(earth_dir))
	check(not (themes["mars"] as PlanetTheme).airless and not (themes["venus"] as PlanetTheme).airless, "Mars/Venus must have atmospheres")

	# --- Live scene apply/reset checks ---
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await process_frame
	var world: Node3D = main.get_node("World")
	var env_node: WorldEnvironment = main.get_node("WorldEnvironment")
	var sun: DirectionalLight3D = main.get_node("DirectionalSun")
	var scenery: Node3D = world.get_node_or_null("Scenery")
	check(scenery != null, "Scenery node missing")
	var scenery_count := count_descendants(scenery) if scenery else 0
	var sky_mat := env_node.environment.sky.sky_material as ShaderMaterial
	check(sky_mat != null, "Sky shader material missing")
	var ground := world.get_node_or_null("LaunchSite/Terrain/Ocean")
	check(ground != null and ground.has_method("get_ground_material"), "Curved ground node missing")
	var ground_mat: ShaderMaterial = ground.get_ground_material() if ground else null
	check(ground_mat != null, "Ground shader material missing")

	# Apply Moon (airless).
	PlanetThemeScript.apply(PlanetCatalogScript.get_planet("moon"), world, env_node, sun)
	var moon := themes["moon"] as PlanetTheme
	check(env_node.environment.ambient_light_color.is_equal_approx(moon.ambient_color), "Moon ambient not applied")
	check(is_equal_approx(sun.light_energy, moon.sun_energy), "Moon sun energy not applied")
	check(shader_color(sky_mat, "zenith_color").is_equal_approx(lin(moon.sky_zenith)), "Moon sky zenith not applied")
	check(near(float(sky_mat.get_shader_parameter("star_surface")), 1.0), "Airless star_surface not 1.0")
	check(near(float(sky_mat.get_shader_parameter("surface_density")), 0.0), "Airless density not 0")
	check(near(float(sky_mat.get_shader_parameter("cloud_amount")), 0.0), "Airless cloud_amount not 0")
	check(near(float(sky_mat.get_shader_parameter("atmosphere_top")), moon.atmosphere_top), "Moon atmosphere_top not set")
	check(near(float(sky_mat.get_shader_parameter("planet_radius")), moon.radius_m, 0.5), "Moon planet_radius not set")
	if ground_mat:
		check(near(float(ground_mat.get_shader_parameter("airless")), 1.0), "Moon ground airless not set")
		check(near(float(ground_mat.get_shader_parameter("has_ocean")), 0.0), "Moon ground has_ocean not 0")
		check(shader_color(ground_mat, "land_green").is_equal_approx(lin(moon.land_green)), "Moon ground land_green not applied")
		check(near(float(ground_mat.get_shader_parameter("planet_radius")), moon.radius_m, 0.5), "Moon ground radius not applied")
	var moon_dir := PlanetThemeScript.sun_direction(moon)
	check(sun.global_transform.basis.z.dot(moon_dir) > 0.9999, "Sun light +Z does not match moon sun direction")
	if ground_mat:
		var gsun = ground_mat.get_shader_parameter("sun_dir")
		check(gsun is Vector3 and (gsun as Vector3).dot(sun.global_transform.basis.z) > 0.9999, "Ground sun_dir sign differs from sun light")
		check(gsun is Vector3 and (gsun as Vector3).y > 0.0, "Ground sun_dir not above horizon")
	var mats: Dictionary = scenery.get_meta("theme_materials", {})
	var grass_mat := mats.get("grass") as StandardMaterial3D
	check(grass_mat != null and grass_mat.albedo_color.is_equal_approx(moon.land_green), "Moon grass material not applied")
	var ring_mesh := world.get_node("PlatformA").get_node("LandingRing") as MeshInstance3D
	var ring_a := ring_mesh.get_surface_override_material(0) as StandardMaterial3D
	if ring_a == null:
		ring_a = ring_mesh.material_override as StandardMaterial3D
	check(ring_a != null and finite_color(ring_a.albedo_color), "Platform ring material missing")
	var moon_ring := ring_a.albedo_color if ring_a else Color.BLACK

	# Apply Mars (dry, thin atmosphere) — colours change, finiteness holds.
	PlanetThemeScript.apply(PlanetCatalogScript.get_planet("mars"), world, env_node, sun)
	var mars := themes["mars"] as PlanetTheme
	check(env_node.environment.ambient_light_color.is_equal_approx(mars.ambient_color), "Mars ambient not applied")
	check(not env_node.environment.ambient_light_color.is_equal_approx(moon.ambient_color), "Mars ambient did not change from Moon")
	check(is_equal_approx(sun.light_energy, mars.sun_energy), "Mars sun energy not applied")
	check(shader_color(sky_mat, "zenith_color").is_equal_approx(lin(mars.sky_zenith)), "Mars sky zenith not applied")
	check(near(float(sky_mat.get_shader_parameter("star_surface")), 0.0), "Mars star_surface should be 0")
	check(near(float(sky_mat.get_shader_parameter("cloud_amount")), mars.cloud_amount), "Mars cloud amount not applied")
	check(grass_mat != null and grass_mat.albedo_color.is_equal_approx(mars.land_green), "Mars grass tint not applied")
	if ground_mat:
		check(near(float(ground_mat.get_shader_parameter("has_ocean")), 0.0), "Dry Mars should have has_ocean 0")
		check(near(float(ground_mat.get_shader_parameter("airless")), 0.0), "Mars is not airless")
		check(shader_color(ground_mat, "sea_shallow").is_equal_approx(lin(mars.sea_shallow)), "Mars sea_shallow not applied")
		check((ground_mat.get_shader_parameter("sun_dir") as Vector3).dot(sun.global_transform.basis.z) > 0.9999, "Mars sun_dir mismatch")
	check(ring_a != null and not ring_a.albedo_color.is_equal_approx(moon_ring), "Platform ring did not change with planet")
	var mars_ring_color := ring_a.albedo_color if ring_a else Color.BLACK

	# Idempotence.
	var grass_before := grass_mat.albedo_color if grass_mat else Color.BLACK
	var land_before: Color = shader_color(ground_mat, "land_green") if ground_mat else Color.BLACK
	PlanetThemeScript.apply(PlanetCatalogScript.get_planet("mars"), world, env_node, sun)
	check(grass_mat != null and grass_mat.albedo_color.is_equal_approx(grass_before), "Applying Mars twice changed grass")
	check(env_node.environment.ambient_light_color.is_equal_approx(mars.ambient_color), "Applying Mars twice changed ambient")
	if ground_mat:
		check(shader_color(ground_mat, "land_green").is_equal_approx(land_before), "Applying Mars twice changed ground colour")
	check(ring_a != null and ring_a.albedo_color.is_equal_approx(mars_ring_color), "Applying Mars twice changed ring")

	# Gas giant Jupiter: cloud-top theme, no solid surface.
	PlanetThemeScript.apply(PlanetCatalogScript.get_planet("jupiter"), world, env_node, sun)
	var jupiter := themes["jupiter"] as PlanetTheme
	check(env_node.environment.ambient_light_color.is_equal_approx(jupiter.ambient_color), "Jupiter ambient not applied")
	check(is_equal_approx(sun.light_energy, jupiter.sun_energy), "Jupiter sun energy not applied")
	if ground_mat:
		check(near(float(ground_mat.get_shader_parameter("is_gas_giant")), 1.0), "Jupiter is_gas_giant not set on ground")
		check(near(float(ground_mat.get_shader_parameter("has_ocean")), 0.0), "Jupiter must have no solid surface/ocean")
		check(shader_color(ground_mat, "land_green").is_equal_approx(lin(jupiter.land_green)), "Jupiter palette not applied")
		check(shader_color(ground_mat, "sea_shallow").is_equal_approx(lin(jupiter.sea_shallow)), "Jupiter cloud band palette not applied")
	check(near(float(sky_mat.get_shader_parameter("cloud_amount")), jupiter.cloud_amount), "Jupiter cloud amount not applied")

	# Earth restores the baseline palette and sun direction.
	PlanetThemeScript.apply(PlanetCatalogScript.get_planet("earth"), world, env_node, sun)
	check(env_node.environment.ambient_light_color.is_equal_approx(earth.ambient_color), "Earth ambient not restored")
	check(is_equal_approx(sun.light_energy, earth.sun_energy), "Earth sun energy not restored")
	check(shader_color(sky_mat, "zenith_color").is_equal_approx(lin(earth.sky_zenith)), "Earth sky zenith not restored")
	check(shader_color(sky_mat, "haze_color").is_equal_approx(lin(earth.sky_haze)), "Earth haze not restored")
	check(near(float(sky_mat.get_shader_parameter("star_surface")), 0.0), "Earth star_surface not restored")
	check(near(float(sky_mat.get_shader_parameter("planet_radius")), earth.radius_m, 0.5), "Earth radius not restored")
	if ground_mat:
		check(shader_color(ground_mat, "sea_deep").is_equal_approx(lin(earth.sea_deep)), "Earth sea_deep not restored")
		check(shader_color(ground_mat, "sea_shallow").is_equal_approx(lin(earth.sea_shallow)), "Earth sea_shallow not restored")
		check(near(float(ground_mat.get_shader_parameter("has_ocean")), 1.0), "Earth has_ocean not restored")
		check(near(float(ground_mat.get_shader_parameter("airless")), 0.0), "Earth airless not restored")
		check(near(float(ground_mat.get_shader_parameter("is_gas_giant")), 0.0), "Earth is_gas_giant not restored")
		check((ground_mat.get_shader_parameter("sun_dir") as Vector3).dot(PlanetThemeScript.sun_direction(earth)) > 0.9999, "Earth ground sun_dir mismatch")
	check(grass_mat != null and grass_mat.albedo_color.is_equal_approx(earth.land_green), "Earth land colour not restored")
	check(ring_a != null and ring_a.albedo_color.is_equal_approx(Color(0.95, 0.75, 0.1)), "Earth ring colour not restored to classic gold")
	check(near(float(ground.get_shader_param("planet_radius")), earth.radius_m, 0.5), "CurvedGround planet_radius not restored")

	# Missing nodes and partial dicts are safe.
	PlanetThemeScript.apply({}, null, null, null)
	PlanetThemeScript.apply(PlanetCatalogScript.get_planet("moon"), null, env_node, sun)
	PlanetThemeScript.apply(PlanetCatalogScript.get_planet("moon"), world, null, null)
	PlanetThemeScript.apply({}, world, env_node, sun)
	PlanetThemeScript.apply(PlanetCatalogScript.get_planet("earth"), world, env_node, sun)
	check(count_descendants(scenery) == scenery_count, "Scenery node count changed after planet theme calls")

	main.queue_free()
	await process_frame
	print("PLANET_THEME_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
