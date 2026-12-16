class_name PlanetTheme
extends RefCounted
## Applies a planet dictionary (see docs/ROADMAP_DREAM.md section 1) to the local
## scenery, ocean shader, sky palette, ambient light and sun. Earth reproduces the
## original baseline look. Every call is null-safe and idempotent.

# Baseline Earth values (must match world_detail.gd, ocean.gdshader, atmosphere.gdshader).
const EARTH_AMBIENT := Color(0.65, 0.72, 0.8)
const EARTH_SUN_ENERGY := 1.3
const EARTH_GRASS := Color("56694a")
const EARTH_COAST := Color("4e674b")
const EARTH_BEACH := Color("b4ac88")
const EARTH_CLOUD := Color(0.83, 0.88, 0.9)
const EARTH_PLATFORM_A := Color("52cddd")
const EARTH_PLATFORM_B := Color("f2ae61")
const EARTH_MARKING := Color("d6c28d")
const EARTH_ROCK := Color("6b6760")
const EARTH_LIGHT := Color(0.9, 0.96, 1.0)
const EARTH_OCEAN_DEEP := Color(0.025, 0.12, 0.17)
const EARTH_OCEAN_SHALLOW := Color(0.07, 0.26, 0.31)
const EARTH_SKY_HORIZON := Color(0.57, 0.72, 0.80)
const EARTH_SKY_ZENITH := Color(0.12, 0.36, 0.63)
const EARTH_SPACE_HORIZON := Color(0.055, 0.12, 0.25)
const EARTH_SPACE_ZENITH := Color(0.003, 0.007, 0.025)
const EARTH_BELOW := Color(0.025, 0.07, 0.10)
const EARTH_ATMOSPHERE_TOP := 50000.0

static func apply(planet: Dictionary, world_node: Node3D, environment_world: WorldEnvironment, directional_sun: DirectionalLight3D) -> void:
	var planet_id := str(planet.get("id", "earth"))
	var earth_like := planet_id == "" or planet_id == "earth"

	var ambient := EARTH_AMBIENT
	var sun_energy := EARTH_SUN_ENERGY
	var sun_color := Color.WHITE
	var grass := EARTH_GRASS
	var coast := EARTH_COAST
	var beach := EARTH_BEACH
	var cloud := EARTH_CLOUD
	var accent_a := EARTH_PLATFORM_A
	var accent_b := EARTH_PLATFORM_B
	var marking := EARTH_MARKING
	var rock := EARTH_ROCK
	var light_color := EARTH_LIGHT
	var ocean_deep := EARTH_OCEAN_DEEP
	var ocean_shallow := EARTH_OCEAN_SHALLOW
	var datum_horizon := EARTH_SKY_HORIZON
	var datum_zenith := EARTH_SKY_ZENITH
	var space_horizon := EARTH_SPACE_HORIZON
	var space_zenith := EARTH_SPACE_ZENITH
	var below := EARTH_BELOW
	var atmosphere_top := EARTH_ATMOSPHERE_TOP
	var star_color := Color.WHITE
	var star_surface := 0.0
	var star_gain := 1.0
	var airless := false
	var ground := EARTH_GRASS

	if not earth_like:
		ground = _as_color(planet.get("ground_color"), EARTH_GRASS)
		var ocean := _as_color(planet.get("ocean_color"), EARTH_OCEAN_SHALLOW)
		var accent := _as_color(planet.get("accent"), EARTH_PLATFORM_A)
		ambient = _as_color(planet.get("ambient_color"), EARTH_AMBIENT)
		sun_energy = _finite_float(planet.get("sun_energy"), EARTH_SUN_ENERGY, 0.15, 3.0)
		var sky_top := _as_color(planet.get("sky_top"), EARTH_SKY_ZENITH)
		var sky_horizon := _as_color(planet.get("sky_horizon"), EARTH_SKY_HORIZON)
		var sky_ground := _as_color(planet.get("sky_ground"), Color(0.2, 0.35, 0.25))
		var density := _finite_float(planet.get("surface_density"), 1.225, 0.0, 100000.0)
		airless = density <= 0.0
		atmosphere_top = _finite_float(planet.get("atmosphere_top"), 50000.0, 1000.0, 400000.0)

		grass = ground.darkened(0.08)
		coast = ground.darkened(0.20)
		beach = ground.lerp(Color(0.82, 0.78, 0.66), 0.55)
		cloud = EARTH_CLOUD.lerp(sky_horizon, 0.35).lerp(ground, 0.10)
		accent_a = accent
		accent_b = accent.lerp(Color(1.0, 0.68, 0.30), 0.50)
		marking = accent.lerp(Color.WHITE, 0.55)
		rock = ground.lerp(Color(0.45, 0.43, 0.42), 0.50)
		light_color = accent.lerp(Color.WHITE, 0.40)
		ocean_deep = ocean.darkened(0.45)
		ocean_shallow = ocean.lerp(Color.WHITE, 0.12)
		sun_color = Color.WHITE.lerp(sky_horizon, 0.12)

		datum_zenith = sky_top
		datum_horizon = sky_horizon
		if airless:
			space_zenith = sky_top
			space_horizon = sky_horizon.lerp(sky_top, 0.35)
			star_surface = 0.90
			star_gain = 0.95
			star_color = Color.WHITE.lerp(sky_horizon, 0.10)
			cloud = Color(cloud.r, cloud.g, cloud.b, 0.0)
		else:
			space_zenith = EARTH_SPACE_ZENITH
			space_horizon = sky_horizon.lerp(Color(0.02, 0.05, 0.15), 0.80)
		below = sky_ground.darkened(0.15)

	# --- Environment and sun ---
	if environment_world != null and environment_world.environment != null:
		var env: Environment = environment_world.environment
		env.ambient_light_color = ambient
		var sky: Sky = env.sky
		if sky != null and sky.sky_material is ShaderMaterial:
			var sky_mat := sky.sky_material as ShaderMaterial
			sky_mat.set_shader_parameter("atmosphere_top", atmosphere_top)
			_set_shader_color(sky_mat, "datum_horizon", datum_horizon)
			_set_shader_color(sky_mat, "datum_zenith", datum_zenith)
			_set_shader_color(sky_mat, "space_horizon", space_horizon)
			_set_shader_color(sky_mat, "space_zenith", space_zenith)
			_set_shader_color(sky_mat, "below_color", below)
			_set_shader_color(sky_mat, "star_color", star_color)
			sky_mat.set_shader_parameter("star_surface", star_surface)
			sky_mat.set_shader_parameter("star_gain", star_gain)
	if directional_sun != null:
		directional_sun.light_energy = sun_energy
		directional_sun.light_color = sun_color

	# --- Scenery, ocean and platforms ---
	if world_node == null or not is_instance_valid(world_node):
		return
	var scenery := world_node.get_node_or_null("Scenery")
	if scenery != null:
		var mats: Dictionary = scenery.get_meta("theme_materials", {})
		_set_albedo(mats.get("grass"), grass)
		_set_albedo(mats.get("grass_far"), grass.darkened(0.22))
		_set_albedo(mats.get("coast"), coast)
		_set_albedo(mats.get("beach"), beach)
		_set_albedo(mats.get("marking"), marking)
		_set_albedo(mats.get("rock"), rock)
		_set_albedo(mats.get("platform_a"), accent_a)
		_set_albedo(mats.get("platform_b"), accent_b)
		_set_emissive(mats.get("light"), light_color)
		var cloud_mat: Material = mats.get("cloud")
		if cloud_mat is StandardMaterial3D:
			var cm := cloud_mat as StandardMaterial3D
			if airless:
				cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				cm.albedo_color = Color(cloud.r, cloud.g, cloud.b, 0.0)
			else:
				cm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				cm.albedo_color = Color(cloud.r, cloud.g, cloud.b, 1.0)

	var ocean_node := world_node.get_node_or_null("LaunchSite/Terrain/Ocean") as MeshInstance3D
	if ocean_node != null:
		var ocean_mat: ShaderMaterial = null
		if ocean_node.get_surface_override_material(0) is ShaderMaterial:
			ocean_mat = ocean_node.get_surface_override_material(0) as ShaderMaterial
		elif ocean_node.material_override is ShaderMaterial:
			ocean_mat = ocean_node.material_override as ShaderMaterial
		if ocean_mat != null:
			_set_shader_color(ocean_mat, "deep_color", ocean_deep)
			_set_shader_color(ocean_mat, "shallow_color", ocean_shallow)

	for entry in [["PlatformA", accent_a], ["PlatformB", accent_b]]:
		var plat := world_node.get_node_or_null(entry[0])
		if plat != null and plat.has_method("apply_theme"):
			if earth_like:
				plat.apply_theme(entry[1], ground, true)
			else:
				plat.apply_theme(entry[1], ground, false)

# --- Helpers ---------------------------------------------------------------

static func _as_color(value, fallback: Color) -> Color:
	if value is Color:
		var c := value as Color
		if is_finite(c.r) and is_finite(c.g) and is_finite(c.b):
			return c
	elif value is Vector3:
		var v := value as Vector3
		if is_finite(v.x) and is_finite(v.y) and is_finite(v.z):
			return Color(v.x, v.y, v.z)
	return fallback

static func _finite_float(value, fallback: float, lo: float, hi: float) -> float:
	var f := fallback
	if value is float or value is int:
		f = float(value)
	if not is_finite(f):
		f = fallback
	return clampf(f, lo, hi)

static func _set_shader_color(mat: ShaderMaterial, param: String, color: Color) -> void:
	if mat != null:
		mat.set_shader_parameter(param, Vector3(color.r, color.g, color.b))

static func _set_albedo(mat, color: Color) -> void:
	if mat is StandardMaterial3D:
		(mat as StandardMaterial3D).albedo_color = color

static func _set_emissive(mat, color: Color) -> void:
	if mat is StandardMaterial3D:
		var m := mat as StandardMaterial3D
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
