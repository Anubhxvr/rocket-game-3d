class_name PlanetTheme
extends Resource
## One resource per world (assets/themes/<id>.tres). Holds the same physical
## values physics uses (PlanetCatalog overlays them onto its planet dictionary)
## plus the sky, haze, cloud and ground palette shared by the sky shader, the
## curved ground shader, the sun, the platforms and the old scenery materials.
## All apply helpers are null-safe and idempotent.

@export var planet_id: String = "earth"
@export var display_name: String = "Earth"

# --- Physics parameters (synced with PlanetCatalog; physics reads these) ---
@export var radius_m: float = 0.0
@export var surface_gravity: float = 0.0
@export var surface_density: float = 0.0
@export var scale_height: float = 7500.0
@export var surface_pressure: float = 0.0
@export var atmosphere_top: float = 50000.0
# Round 5: orbital parameters (stable body IDs; μ doubles).
@export var mu: float = 0.0
@export var parent_id: String = ""
@export var orbit_radius_m: float = 0.0
@export var orbit_period_s: float = 0.0

# --- Theme rules ---
@export var airless: bool = false
@export var has_ocean: bool = false
@export var is_gas_giant: bool = false
@export var has_clouds: bool = false
@export var star_always: bool = false

# --- Lighting / sun ---
@export var sun_energy: float = 1.0
@export var sun_elevation_deg: float = 30.0
@export var sun_azimuth_deg: float = 100.0
@export var exposure: float = 1.0

# --- Clouds ---
@export var cloud_height_m: float = 4500.0
@export var cloud_amount: float = 0.0

# --- Palette ---
@export_group("Palette")
@export var sea_deep: Color = Color(0.012, 0.075, 0.22)
@export var sea_shallow: Color = Color(0.03, 0.26, 0.32)
@export var land_green: Color = Color(0.16, 0.33, 0.12)
@export var land_brown: Color = Color(0.36, 0.28, 0.17)
@export var sand: Color = Color(0.78, 0.70, 0.52)
@export var rock: Color = Color(0.42, 0.40, 0.38)
@export var foam: Color = Color(0.95, 0.97, 1.0)
@export var sky_zenith: Color = Color(0.09, 0.31, 0.72)
@export var sky_horizon: Color = Color(0.58, 0.78, 0.94)
@export var sky_haze: Color = Color(0.82, 0.90, 0.97)
@export var sky_deep_blue: Color = Color(0.025, 0.10, 0.32)
@export var sky_space_zenith: Color = Color(0.001, 0.002, 0.006)
@export var sky_space_horizon: Color = Color(0.006, 0.015, 0.04)
@export var sky_rim: Color = Color(0.35, 0.62, 1.0)
@export var sun_color: Color = Color(1.0, 0.96, 0.88)
@export var sunset_color: Color = Color(1.0, 0.52, 0.25)
@export var cloud_color: Color = Color(0.96, 0.97, 0.99)
@export var ambient_color: Color = Color(0.65, 0.72, 0.80)
@export var light_color: Color = Color(0.95, 0.97, 1.0)
@export var platform_a: Color = Color(0.25, 0.85, 0.95)
@export var platform_b: Color = Color(0.95, 0.68, 0.38)

const THEME_DIR := "res://assets/themes/"
const WORLD_IDS := ["mercury", "venus", "earth", "moon", "mars", "jupiter", "saturn", "uranus", "neptune"]

static var _theme_cache: Dictionary = {}

static func theme_path(id: String) -> String:
	return THEME_DIR + id + ".tres"

## Loads one theme resource; falls back to Earth when the id or file is missing.
static func get_theme(id: String) -> PlanetTheme:
	var key := id if WORLD_IDS.has(id) else "earth"
	if _theme_cache.has(key):
		var cached = _theme_cache[key]
		if cached is PlanetTheme:
			return cached as PlanetTheme
	var path := theme_path(key)
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is PlanetTheme:
			_theme_cache[key] = res
			return res as PlanetTheme
	if key != "earth":
		return get_theme("earth")
	var fallback := PlanetTheme.new()
	fallback.planet_id = "earth"
	fallback.display_name = "Earth"
	_theme_cache["earth"] = fallback
	return fallback

static func load_all() -> Dictionary:
	var out: Dictionary = {}
	for id in WORLD_IDS:
		out[id] = get_theme(id)
	return out

static func clear_cache() -> void:
	_theme_cache.clear()

static func sun_direction(theme: PlanetTheme) -> Vector3:
	if theme == null:
		return Vector3(0.3, 0.5, 0.8).normalized()
	var el := deg_to_rad(clampf(theme.sun_elevation_deg, 2.0, 85.0))
	var az := deg_to_rad(theme.sun_azimuth_deg)
	return Vector3(cos(el) * sin(az), sin(el), cos(el) * cos(az)).normalized()

static func _sun_basis(dir: Vector3) -> Basis:
	var z := dir.normalized()
	var x := Vector3.UP.cross(z)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)

static func apply_sun(directional_sun: DirectionalLight3D, theme: PlanetTheme) -> void:
	if directional_sun == null:
		return
	var theme_use := theme if theme != null else get_theme("earth")
	var dir := sun_direction(theme_use)
	# DirectionalLight3D shines along local -Z, so local +Z points to the Sun.
	directional_sun.transform = Transform3D(_sun_basis(dir), Vector3(0.0, 100.0, 0.0))
	directional_sun.light_color = theme_use.sun_color
	directional_sun.light_energy = theme_use.sun_energy
	if "sky_mode" in directional_sun:
		directional_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY

## Backwards-compatible entry: takes a planet dictionary (PlanetCatalog shape).
static func apply(planet: Dictionary, world_node: Node3D, environment_world: WorldEnvironment, directional_sun: DirectionalLight3D) -> void:
	var id := str(planet.get("id", "earth")) if planet != null else "earth"
	apply_theme(get_theme(id), world_node, environment_world, directional_sun)

static func apply_theme(theme: PlanetTheme, world_node: Node3D, environment_world: WorldEnvironment, directional_sun: DirectionalLight3D) -> void:
	var t: PlanetTheme = theme if theme != null else get_theme("earth")
	var sun_dir := sun_direction(t)
	var cloud_amt := t.cloud_amount if t.has_clouds and not t.airless else 0.0

	# --- Sky shader uniforms (theme-owned only; tier uniforms untouched) ---
	if environment_world != null and environment_world.environment != null:
		var env: Environment = environment_world.environment
		env.ambient_light_color = t.ambient_color
		env.tonemap_exposure = clampf(t.exposure, 0.3, 2.5)
		var sky: Sky = env.sky
		if sky != null and sky.sky_material is ShaderMaterial:
			var sm := sky.sky_material as ShaderMaterial
			sm.set_shader_parameter("planet_radius", t.radius_m)
			sm.set_shader_parameter("atmosphere_top", t.atmosphere_top)
			sm.set_shader_parameter("scale_height", t.scale_height)
			sm.set_shader_parameter("surface_density", t.surface_density)
			sm.set_shader_parameter("star_surface", 1.0 if (t.star_always or t.airless) else 0.0)
			sm.set_shader_parameter("zenith_color", _v3(t.sky_zenith))
			sm.set_shader_parameter("horizon_color", _v3(t.sky_horizon))
			sm.set_shader_parameter("haze_color", _v3(t.sky_haze))
			sm.set_shader_parameter("deep_blue", _v3(t.sky_deep_blue))
			sm.set_shader_parameter("space_zenith", _v3(t.sky_space_zenith))
			sm.set_shader_parameter("space_horizon", _v3(t.sky_space_horizon))
			sm.set_shader_parameter("rim_color", _v3(t.sky_rim))
			sm.set_shader_parameter("sun_color", _v3(t.sun_color))
			sm.set_shader_parameter("sunset_color", _v3(t.sunset_color))
			sm.set_shader_parameter("below_color", _v3(t.sky_horizon.lerp(t.sky_haze, 0.5)))
			sm.set_shader_parameter("cloud_color", _v3(t.cloud_color))
			sm.set_shader_parameter("star_color", Vector3(1.0, 0.97, 0.92))
			sm.set_shader_parameter("cloud_amount", cloud_amt)
			sm.set_shader_parameter("cloud_height", t.cloud_height_m)

	apply_sun(directional_sun, t)

	# --- Curved ground / sea material ---
	if world_node != null and is_instance_valid(world_node):
		var ground_node := world_node.get_node_or_null("LaunchSite/Terrain/Ocean")
		if ground_node != null:
			if ground_node.has_method("set_planet_radius"):
				ground_node.set_planet_radius(t.radius_m)
			var gm: ShaderMaterial = null
			if ground_node.has_method("get_ground_material"):
				gm = ground_node.get_ground_material() as ShaderMaterial
			elif ground_node is MeshInstance3D:
				var mi := ground_node as MeshInstance3D
				if mi.material_override is ShaderMaterial:
					gm = mi.material_override as ShaderMaterial
				elif mi.get_surface_override_material(0) is ShaderMaterial:
					gm = mi.get_surface_override_material(0) as ShaderMaterial
			if gm != null:
				gm.set_shader_parameter("planet_radius", t.radius_m)
				gm.set_shader_parameter("sun_dir", Vector3(sun_dir.x, sun_dir.y, sun_dir.z))
				gm.set_shader_parameter("sun_color", _v3(t.sun_color))
				gm.set_shader_parameter("sea_deep", _v3(t.sea_deep))
				gm.set_shader_parameter("sea_shallow", _v3(t.sea_shallow))
				gm.set_shader_parameter("land_green", _v3(t.land_green))
				gm.set_shader_parameter("land_brown", _v3(t.land_brown))
				gm.set_shader_parameter("sand_color", _v3(t.sand))
				gm.set_shader_parameter("rock_color", _v3(t.rock))
				gm.set_shader_parameter("foam_color", _v3(t.foam))
				gm.set_shader_parameter("sky_horizon_color", _v3(t.sky_horizon))
				gm.set_shader_parameter("sky_zenith_color", _v3(t.sky_zenith))
				gm.set_shader_parameter("haze_color", _v3(t.sky_haze))
				gm.set_shader_parameter("rim_color", _v3(t.sky_rim))
				gm.set_shader_parameter("cloud_color", _v3(t.cloud_color))
				gm.set_shader_parameter("ambient_color", _v3(t.ambient_color))
				gm.set_shader_parameter("airless", 1.0 if t.airless else 0.0)
				gm.set_shader_parameter("is_gas_giant", 1.0 if t.is_gas_giant else 0.0)
				gm.set_shader_parameter("has_ocean", 1.0 if (t.has_ocean and not t.airless) else 0.0)
				gm.set_shader_parameter("cloud_amount", cloud_amt)
				gm.set_shader_parameter("cloud_height", t.cloud_height_m)

		# --- Scenery materials (old low-poly props) ---
		var scenery := world_node.get_node_or_null("Scenery")
		if scenery != null:
			var mats: Dictionary = scenery.get_meta("theme_materials", {})
			_set_albedo(mats.get("grass"), t.land_green)
			_set_albedo(mats.get("grass_far"), t.land_green.darkened(0.22))
			_set_albedo(mats.get("coast"), t.land_green.darkened(0.2))
			_set_albedo(mats.get("beach"), t.sand)
			var accent_a := t.platform_a
			var accent_b := t.platform_b
			_set_albedo(mats.get("marking"), accent_a.lerp(Color.WHITE, 0.55))
			_set_albedo(mats.get("rock"), t.rock)
			_set_albedo(mats.get("platform_a"), accent_a)
			_set_albedo(mats.get("platform_b"), accent_b)
			_set_emissive(mats.get("light"), t.light_color)

		# --- Platforms ---
		var earth_like := t.planet_id == "earth"
		for entry in [["PlatformA", t.platform_a], ["PlatformB", t.platform_b]]:
			var plat := world_node.get_node_or_null(entry[0])
			if plat != null and plat.has_method("apply_theme"):
				plat.apply_theme(entry[1], t.land_green, earth_like)

# --- Helpers ---------------------------------------------------------------

## Theme colours are authored in sRGB; shader ALBEDO/COLOR work in linear space.
static func _v3(c: Color) -> Vector3:
	var lin := c.srgb_to_linear()
	return Vector3(lin.r, lin.g, lin.b)

static func _set_albedo(mat, color: Color) -> void:
	if mat is StandardMaterial3D:
		(mat as StandardMaterial3D).albedo_color = color

static func _set_emissive(mat, color: Color) -> void:
	if mat is StandardMaterial3D:
		var m := mat as StandardMaterial3D
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
