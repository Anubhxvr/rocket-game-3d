extends SceneTree
const PlanetThemeScript = preload("res://scripts/planet_theme.gd")
## Checks PlanetTheme.apply: finite colour changes, idempotence, Earth reset,
## missing-node safety and constant scenery node counts.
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
func shader_vec3(mat: ShaderMaterial, param: String) -> Vector3:
	var v = mat.get_shader_parameter(param)
	if v is Vector3:
		return v
	return Vector3(INF, INF, INF)
func finite_color(c: Color) -> bool:
	return is_finite(c.r) and is_finite(c.g) and is_finite(c.b)
func earth_planet() -> Dictionary:
	return {
		"id": "earth", "name": "Earth",
		"surface_gravity": 9.80665, "radius_m": 6371000.0,
		"surface_density": 1.225, "scale_height": 7500.0, "surface_pressure": 101325.0,
		"atmosphere_top": 50000.0,
		"sky_top": Color(0.25, 0.55, 0.95), "sky_horizon": Color(0.70, 0.82, 0.95), "sky_ground": Color(0.20, 0.35, 0.25),
		"ambient_color": Color(0.65, 0.72, 0.8), "sun_energy": 1.3,
		"ground_color": Color(0.34, 0.41, 0.29), "ocean_color": Color(0.05, 0.2, 0.26),
		"is_gas_giant": false, "accent": Color(0.32, 0.8, 0.87),
	}
func moon_planet() -> Dictionary:
	return {
		"id": "moon", "name": "Moon",
		"surface_density": 0.0, "scale_height": 7500.0, "surface_pressure": 0.0, "atmosphere_top": 25000.0,
		"sky_top": Color(0.002, 0.002, 0.006), "sky_horizon": Color(0.012, 0.012, 0.02), "sky_ground": Color(0.02, 0.02, 0.025),
		"ambient_color": Color(0.35, 0.38, 0.45), "sun_energy": 1.7,
		"ground_color": Color(0.46, 0.46, 0.48), "ocean_color": Color(0.03, 0.03, 0.04),
		"is_gas_giant": false, "accent": Color(0.75, 0.80, 0.90),
	}
func mars_planet() -> Dictionary:
	return {
		"id": "mars", "name": "Mars",
		"surface_density": 0.02, "scale_height": 11100.0, "surface_pressure": 636.0, "atmosphere_top": 40000.0,
		"sky_top": Color(0.30, 0.20, 0.16), "sky_horizon": Color(0.72, 0.48, 0.34), "sky_ground": Color(0.36, 0.22, 0.15),
		"ambient_color": Color(0.70, 0.55, 0.45), "sun_energy": 1.15,
		"ground_color": Color(0.55, 0.27, 0.16), "ocean_color": Color(0.30, 0.16, 0.10),
		"is_gas_giant": false, "accent": Color(1.0, 0.55, 0.25),
	}
func jupiter_planet() -> Dictionary:
	return {
		"id": "jupiter", "name": "Jupiter",
		"surface_density": 0.16, "scale_height": 27000.0, "surface_pressure": 100000.0, "atmosphere_top": 60000.0,
		"sky_top": Color(0.45, 0.36, 0.28), "sky_horizon": Color(0.80, 0.68, 0.52), "sky_ground": Color(0.55, 0.44, 0.35),
		"ambient_color": Color(0.80, 0.74, 0.64), "sun_energy": 0.8,
		"ground_color": Color(0.75, 0.62, 0.45), "ocean_color": Color(0.70, 0.55, 0.40),
		"is_gas_giant": true, "accent": Color(0.95, 0.75, 0.45),
	}
func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await process_frame
	var gm: GameManager = main.get_node("GameManager")
	var world: Node3D = main.get_node("World")
	var env_node: WorldEnvironment = main.get_node("WorldEnvironment")
	var sun: DirectionalLight3D = main.get_node("DirectionalSun")
	var scenery: Node3D = world.get_node_or_null("Scenery")
	check(scenery != null, "Scenery node missing")
	var scenery_count := count_descendants(scenery) if scenery else 0
	check(scenery_count > 0, "Scenery built no nodes")
	var sky_mat := env_node.environment.sky.sky_material as ShaderMaterial
	check(sky_mat != null, "Sky shader material missing")
	var ocean_node := world.get_node_or_null("LaunchSite/Terrain/Ocean") as MeshInstance3D
	var ocean_mat: ShaderMaterial = null
	if ocean_node != null:
		if ocean_node.get_surface_override_material(0) is ShaderMaterial:
			ocean_mat = ocean_node.get_surface_override_material(0) as ShaderMaterial
		elif ocean_node.material_override is ShaderMaterial:
			ocean_mat = ocean_node.material_override as ShaderMaterial
	check(ocean_mat != null, "Ocean shader material missing")

	# --- Moon apply ---
	PlanetThemeScript.apply(moon_planet(), world, env_node, sun)
	var moon_ambient := env_node.environment.ambient_light_color
	check(finite_color(moon_ambient) and moon_ambient.is_equal_approx(Color(0.35, 0.38, 0.45)), "Moon ambient colour not applied")
	check(is_finite(sun.light_energy) and is_equal_approx(sun.light_energy, 1.7), "Moon sun energy not applied")
	if sky_mat:
		check(shader_vec3(sky_mat, "datum_zenith").is_equal_approx(Vector3(0.002, 0.002, 0.006)), "Moon sky zenith not applied")
		var star_surface = sky_mat.get_shader_parameter("star_surface")
		check(star_surface != null and is_equal_approx(float(star_surface), 0.90), "Airless star_surface not set")
		check(is_equal_approx(float(sky_mat.get_shader_parameter("atmosphere_top")), 25000.0), "Moon atmosphere_top not set")
	if ocean_mat:
		var deep := shader_vec3(ocean_mat, "deep_color")
		var shallow := shader_vec3(ocean_mat, "shallow_color")
		check(deep.is_finite() and shallow.is_finite() and not deep.is_equal_approx(shallow), "Moon ocean colours not set")
	var mats: Dictionary = scenery.get_meta("theme_materials", {})
	check(not mats.is_empty(), "Theme materials metadata missing")
	var cloud_nodes := 0
	for child in scenery.get_children():
		if child is MeshInstance3D:
			cloud_nodes += 1
			check(not ((child as MeshInstance3D).mesh is SphereMesh), "Cloud layer still uses SphereMesh")
	check(cloud_nodes >= 1 and cloud_nodes <= 4, "Cloud layer should be a few merged meshes, found %d" % cloud_nodes)
	var cloud_mat := mats.get("cloud") as StandardMaterial3D
	check(cloud_mat != null and cloud_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and is_zero_approx(cloud_mat.albedo_color.a), "Airless clouds not hidden")
	check(mats.get("platform_a") is StandardMaterial3D and (mats.get("platform_a") as StandardMaterial3D).albedo_color.is_equal_approx(Color(0.75, 0.80, 0.90)), "Platform A accent not applied")
	var ring_mesh := world.get_node("PlatformA").get_node("LandingRing") as MeshInstance3D
	var ring_a := ring_mesh.get_surface_override_material(0) as StandardMaterial3D
	if ring_a == null:
		ring_a = ring_mesh.material_override as StandardMaterial3D
	check(ring_a != null and finite_color(ring_a.albedo_color), "Platform ring material missing")
	var moon_ring_color := ring_a.albedo_color if ring_a else Color.BLACK

	# --- Mars apply changes values and is finite ---
	PlanetThemeScript.apply(mars_planet(), world, env_node, sun)
	var mars_ambient := env_node.environment.ambient_light_color
	check(finite_color(mars_ambient) and mars_ambient.is_equal_approx(Color(0.70, 0.55, 0.45)), "Mars ambient colour not applied")
	check(not mars_ambient.is_equal_approx(moon_ambient), "Mars ambient did not change from Moon")
	check(is_equal_approx(sun.light_energy, 1.15), "Mars sun energy not applied")
	var grass_mat := mats.get("grass") as StandardMaterial3D
	check(grass_mat != null and finite_color(grass_mat.albedo_color) and grass_mat.albedo_color.is_equal_approx(Color(0.55, 0.27, 0.16).darkened(0.08)), "Mars grass tint not applied")
	check(cloud_mat != null and cloud_mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and is_equal_approx(cloud_mat.albedo_color.a, 1.0), "Mars clouds not restored")
	var mars_ring_color := ring_a.albedo_color if ring_a else Color.BLACK
	check(not mars_ring_color.is_equal_approx(moon_ring_color), "Platform ring did not change with planet")
	if sky_mat:
		check(shader_vec3(sky_mat, "datum_zenith").is_equal_approx(Vector3(0.30, 0.20, 0.16)), "Mars sky zenith not applied")
		check(is_equal_approx(float(sky_mat.get_shader_parameter("star_surface")), 0.0), "Mars star_surface should be 0")
		check(is_equal_approx(float(sky_mat.get_shader_parameter("atmosphere_top")), 40000.0), "Mars atmosphere_top not set")

	# --- Idempotence ---
	var grass_before := grass_mat.albedo_color if grass_mat else Color.BLACK
	var ocean_deep_before := shader_vec3(ocean_mat, "deep_color") if ocean_mat else Vector3.ZERO
	PlanetThemeScript.apply(mars_planet(), world, env_node, sun)
	check(grass_mat != null and grass_mat.albedo_color.is_equal_approx(grass_before), "Applying Mars twice changed grass colour")
	check(ocean_mat != null and shader_vec3(ocean_mat, "deep_color").is_equal_approx(ocean_deep_before), "Applying Mars twice changed ocean colour")
	check(env_node.environment.ambient_light_color.is_equal_approx(mars_ambient), "Applying Mars twice changed ambient colour")

	# --- Jupiter gas giant data keys do not break maths ---
	PlanetThemeScript.apply(jupiter_planet(), world, env_node, sun)
	check(finite_color(env_node.environment.ambient_light_color) and is_equal_approx(sun.light_energy, 0.8), "Jupiter theme not applied")
	check(shader_vec3(ocean_mat, "deep_color").is_finite(), "Jupiter ocean colour not finite")

	# --- Earth restores the baseline ---
	PlanetThemeScript.apply(earth_planet(), world, env_node, sun)
	check(env_node.environment.ambient_light_color.is_equal_approx(PlanetThemeScript.EARTH_AMBIENT), "Earth ambient not restored")
	check(is_equal_approx(sun.light_energy, 1.3), "Earth sun energy not restored")
	check(sun.light_color.is_equal_approx(Color.WHITE), "Earth sun colour not restored")
	if sky_mat:
		check(is_equal_approx(float(sky_mat.get_shader_parameter("atmosphere_top")), 50000.0), "Earth atmosphere_top not restored")
		check(shader_vec3(sky_mat, "datum_zenith").is_equal_approx(Vector3(0.12, 0.36, 0.63)), "Earth sky zenith not restored")
		check(is_equal_approx(float(sky_mat.get_shader_parameter("star_surface")), 0.0), "Earth star_surface not restored")
	if ocean_mat:
		check(shader_vec3(ocean_mat, "deep_color").is_equal_approx(Vector3(0.025, 0.12, 0.17)), "Earth ocean deep colour not restored")
		check(shader_vec3(ocean_mat, "shallow_color").is_equal_approx(Vector3(0.07, 0.26, 0.31)), "Earth ocean shallow colour not restored")
	check(grass_mat != null and grass_mat.albedo_color.is_equal_approx(PlanetThemeScript.EARTH_GRASS), "Earth grass not restored")
	check(cloud_mat != null and cloud_mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "Earth clouds not restored")
	check(ring_a != null and ring_a.albedo_color.is_equal_approx(Color(0.95, 0.75, 0.1)), "Earth ring colour not restored")

	# --- Missing nodes and partial dicts are safe ---
	PlanetThemeScript.apply({}, null, null, null)
	PlanetThemeScript.apply(moon_planet(), null, env_node, sun)
	PlanetThemeScript.apply(moon_planet(), world, null, null)
	PlanetThemeScript.apply({}, world, env_node, sun)
	# Restore Earth after the partial dict call.
	PlanetThemeScript.apply(earth_planet(), world, env_node, sun)
	check(count_descendants(scenery) == scenery_count, "Scenery node count changed after planet theme calls")

	main.queue_free()
	await process_frame
	print("PLANET_THEME_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
