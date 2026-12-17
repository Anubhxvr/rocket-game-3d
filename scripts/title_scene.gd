extends SubViewportContainer
## Round 7 "First Light" opening scene.
## Procedural Earth limb, sun, stars; 1 shadowed light; no SSAO; <=25k tris;
## <=60 particles. Camera crane 2.5% over 24 s; ignite push 1.2 s +28%.

const InterfaceStyle = preload("res://scripts/interface_style.gd")
const CloudDBScript = preload("res://scripts/cloud_db.gd")
const CloudSystemScript = preload("res://scripts/cloud_system.gd")

const EARTH_RADIUS := 7.0
const EARTH_CENTER := Vector3(0.0, -6.8, 0.0)
const CAMERA_BASE := Vector3(0.0, 1.55, 9.0)
const CAMERA_TARGET := Vector3(0.0, -2.3, 0.0)
const CRANE_RATIO := 0.025
const CRANE_PERIOD := 24.0
const IGNITE_PUSH_RATIO := 0.28
const IGNITE_PUSH_DURATION := 1.2
const IGNITE_START := 20.0
const TITLE_FADE_MS := 900
const STAR_COUNT := 48
const MOTE_COUNT := 8
const PARTICLE_BUDGET := STAR_COUNT + MOTE_COUNT

var _viewport: SubViewport
var _camera: Camera3D
var _sun_light: DirectionalLight3D
var _flare: MeshInstance3D
var _flare_mat: StandardMaterial3D
var _cloud_shell_mat: ShaderMaterial = null
var _elapsed: float = 0.0
var _active: bool = true
var _triangles: int = 0
var _shadowed_lights: int = 0
var _ssao_enabled: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	var n: Node = self
	while n != null:
		if n.has_meta("staged_boot"):
			return
		n = n.get_parent()
	_build_scene()

func boot_build() -> void:
	if _viewport == null:
		_build_scene()

func _build_scene() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "TitleViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.use_taa = false
	_viewport.size = Vector2i(1280, 720)
	add_child(_viewport)

	var env_node := WorldEnvironment.new()
	env_node.name = "TitleEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0A0908")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.20, 0.28)
	env.ambient_light_energy = 0.22
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 1.04
	env_node.environment = env
	_viewport.add_child(env_node)
	_ssao_enabled = env.ssao_enabled

	_camera = Camera3D.new()
	_camera.name = "TitleCamera"
	_camera.fov = 42.0
	_camera.near = 0.1
	_camera.far = 2000.0
	_camera.current = true
	_camera.position = CAMERA_BASE
	_camera.look_at_from_position(CAMERA_BASE, CAMERA_TARGET, Vector3.UP)
	_viewport.add_child(_camera)

	# One shadowed light: the sun.
	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "TitleSunLight"
	_sun_light.light_color = Color("FFE2B8")
	_sun_light.light_energy = 1.55
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_max_distance = 80.0
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun_light.rotation_degrees = Vector3(-18.0, 38.0, 0.0)
	_viewport.add_child(_sun_light)
	_shadowed_lights = 1

	_build_earth()
	_build_sun()
	_build_stars()
	_build_flare()
	_update_scene(0.0)

func _build_earth() -> void:
	var earth := MeshInstance3D.new()
	earth.name = "EarthLimb"
	var sphere := SphereMesh.new()
	sphere.radius = EARTH_RADIUS
	sphere.height = EARTH_RADIUS * 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	earth.mesh = sphere
	earth.position = EARTH_CENTER
	earth.rotation_degrees = Vector3(0.0, 18.0, 14.0)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_back;
uniform vec3 sun_dir = vec3(0.62, 0.34, -0.70);
uniform vec3 ocean_color : source_color = vec3(0.025, 0.085, 0.17);
uniform vec3 land_color : source_color = vec3(0.16, 0.22, 0.16);
uniform vec3 cloud_color : source_color = vec3(0.86, 0.90, 0.94);
uniform vec3 atmosphere_color : source_color = vec3(0.32, 0.62, 1.0);
varying vec3 world_normal;
varying vec3 world_pos;
float hash(vec3 p) { p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3)); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0,0,0)), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return noise(p) * 0.55 + noise(p * 2.07) * 0.28 + noise(p * 4.13) * 0.17; }
void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(world_normal);
	vec3 s = normalize(sun_dir);
	float ndl = dot(n, s);
	float day = smoothstep(-0.18, 0.42, ndl);
	float land = smoothstep(0.50, 0.60, fbm(n * 3.1 + vec3(1.7, 0.3, 2.2)));
	vec3 base = mix(ocean_color, land_color, land);
	float clouds = smoothstep(0.54, 0.72, fbm(n * 5.2 + vec3(4.1, 1.3, 0.7)));
	base = mix(base, cloud_color, clouds * 0.58);
	vec3 col = base * (0.06 + day * 1.15);
	// Night side: faint city lights on land.
	float night = 1.0 - day;
	col += vec3(1.0, 0.72, 0.38) * land * night * 0.035 * smoothstep(0.62, 0.8, noise(n * 28.0));
	// Atmospheric limb.
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	col += atmosphere_color * rim * (0.22 + day * 1.05);
	ALBEDO = col;
}
"""
	mat.shader = sh
	earth.material_override = mat
	_viewport.add_child(earth)
	_triangles += sphere.radial_segments * sphere.rings * 2

	var atmo := MeshInstance3D.new()
	atmo.name = "EarthAtmosphere"
	var shell := SphereMesh.new()
	shell.radius = EARTH_RADIUS * 1.035
	shell.height = EARTH_RADIUS * 2.07
	shell.radial_segments = 48
	shell.rings = 24
	atmo.mesh = shell
	atmo.position = EARTH_CENTER
	var amat := ShaderMaterial.new()
	var ash := Shader.new()
	ash.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec3 glow_color : source_color = vec3(0.30, 0.58, 1.0);
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.4);
	ALBEDO = glow_color * rim * 0.85;
	ALPHA = clamp(rim * 0.9, 0.0, 1.0);
}
"""
	amat.shader = ash
	atmo.material_override = amat
	atmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(atmo)
	_triangles += shell.radial_segments * shell.rings * 2

	# Round 15: Earth's first orbital cloud shell on the title limb.
	var cmat := CloudSystemScript.make_shell_material("earth", 0)
	if cmat != null:
		var clouds := MeshInstance3D.new()
		clouds.name = "EarthCloudShell"
		var cloud_sphere := SphereMesh.new()
		cloud_sphere.radius = EARTH_RADIUS * float(CloudDBScript.SHELL_RADII[0])
		cloud_sphere.height = cloud_sphere.radius * 2.0
		cloud_sphere.radial_segments = 48
		cloud_sphere.rings = 24
		clouds.mesh = cloud_sphere
		clouds.position = EARTH_CENTER
		clouds.rotation_degrees = Vector3(0.0, 18.0, 14.0)
		cmat.set_shader_parameter("altitude_fade", 1.0)
		cmat.set_shader_parameter("use_detail", 0.0)
		cmat.set_shader_parameter("sun_dir", Vector3(0.62, 0.34, -0.70).normalized())
		clouds.material_override = cmat
		clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_viewport.add_child(clouds)
		_cloud_shell_mat = cmat
		_triangles += cloud_sphere.radial_segments * cloud_sphere.rings * 2

func _build_sun() -> void:
	var sun_dir := Vector3(0.62, 0.34, -0.70).normalized()
	var sun_pos := sun_dir * 180.0
	var sun := MeshInstance3D.new()
	sun.name = "SunDisc"
	var disc := SphereMesh.new()
	disc.radius = 5.2
	disc.height = 10.4
	disc.radial_segments = 16
	disc.rings = 8
	sun.mesh = disc
	sun.position = sun_pos
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color("FFF1D6")
	smat.emission_enabled = true
	smat.emission = Color("FFD9A0")
	smat.emission_energy_multiplier = 3.0
	sun.material_override = smat
	sun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(sun)
	_triangles += disc.radial_segments * disc.rings * 2

	var halo := MeshInstance3D.new()
	halo.name = "SunHalo"
	var hsphere := SphereMesh.new()
	hsphere.radius = 13.0
	hsphere.height = 26.0
	hsphere.radial_segments = 16
	hsphere.rings = 8
	halo.mesh = hsphere
	halo.position = sun_pos
	var hmat := ShaderMaterial.new()
	var hsh := Shader.new()
	hsh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec3 halo_color : source_color = vec3(1.0, 0.72, 0.42);
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	ALBEDO = halo_color * rim * 1.6;
	ALPHA = clamp(rim * 0.8, 0.0, 1.0);
}
"""
	hmat.shader = hsh
	halo.material_override = hmat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(halo)
	_triangles += hsphere.radial_segments * hsphere.rings * 2

func _build_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var total := STAR_COUNT + MOTE_COUNT
	for i in total:
		var is_mote := i >= STAR_COUNT
		var az := rng.randf_range(0.0, TAU)
		var el := rng.randf_range(-0.15, 1.25)
		if is_mote:
			az = rng.randf_range(0.35, 1.35)
			el = rng.randf_range(0.05, 0.55)
		var dir := Vector3(cos(el) * sin(az), sin(el), -cos(el) * cos(az))
		var dist := rng.randf_range(260.0, 420.0)
		var pos := dir * dist
		var size := rng.randf_range(0.35, 1.15) if not is_mote else rng.randf_range(0.18, 0.36)
		var right := dir.cross(Vector3.UP).normalized() * size
		var up := right.cross(dir).normalized() * size
		var base := verts.size()
		verts.append(pos - right - up)
		verts.append(pos + right - up)
		verts.append(pos + right + up)
		verts.append(pos - right + up)
		var tint := Color(0.82, 0.88, 1.0) if not is_mote else Color(1.0, 0.78, 0.52)
		var bright := rng.randf_range(0.45, 1.0) if not is_mote else rng.randf_range(0.35, 0.7)
		var c := Color(tint.r * bright, tint.g * bright, tint.b * bright, 1.0)
		for k in 4:
			cols.append(c)
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var stars := MeshInstance3D.new()
	stars.name = "Stars"
	stars.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	stars.material_override = mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(stars)
	_triangles += total * 2

func _build_flare() -> void:
	_flare = MeshInstance3D.new()
	_flare.name = "IgniteFlare"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	_flare.mesh = quad
	_flare.position = Vector3(2.6, 0.15, -4.0)
	_flare_mat = StandardMaterial3D.new()
	_flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flare_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flare_mat.albedo_color = Color(1.0, 0.72, 0.38, 0.0)
	_flare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flare_mat.no_depth_test = true
	_flare.material_override = _flare_mat
	_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(_flare)
	_triangles += 2

func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	_update_scene(_elapsed)

func _update_scene(t: float) -> void:
	if _camera == null:
		return
	var base_dist := CAMERA_BASE.distance_to(CAMERA_TARGET)
	var crane_span := base_dist * CRANE_RATIO
	var phase := fposmod(t, CRANE_PERIOD) / CRANE_PERIOD
	var crane := crane_span * (0.5 - 0.5 * cos(TAU * phase))
	var ignite_t := fposmod(t, CRANE_PERIOD) - IGNITE_START
	var push := 0.0
	if ignite_t >= 0.0 and ignite_t <= IGNITE_PUSH_DURATION + 2.8:
		if ignite_t <= IGNITE_PUSH_DURATION:
			push = InterfaceStyle.ease_out(ignite_t / IGNITE_PUSH_DURATION)
		elif ignite_t <= IGNITE_PUSH_DURATION + 0.4:
			push = 1.0
		else:
			push = 1.0 - InterfaceStyle.ease_out((ignite_t - IGNITE_PUSH_DURATION - 0.4) / 2.4)
	var forward := (CAMERA_TARGET - CAMERA_BASE).normalized()
	var pos := CAMERA_BASE + Vector3(0.0, crane, 0.0) + forward * (base_dist * IGNITE_PUSH_RATIO * push)
	_camera.look_at_from_position(pos, CAMERA_TARGET + Vector3(0.0, crane * 0.35, 0.0), Vector3.UP)
	if _flare_mat != null:
		var glow := clampf(push, 0.0, 1.0)
		_flare_mat.albedo_color = Color(1.0, 0.72, 0.38, 0.85 * glow)
		_flare.scale = Vector3.ONE * (0.6 + 1.4 * glow)
	if _cloud_shell_mat != null:
		_cloud_shell_mat.set_shader_parameter("time_sec", t)

func set_active(active: bool) -> void:
	_active = active
	visible = active
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	set_process(active)

func reset_time(t: float = 0.0) -> void:
	_elapsed = t
	_update_scene(_elapsed)

func get_elapsed() -> float:
	return _elapsed

func get_budget() -> Dictionary:
	return {
		"triangles": _triangles,
		"triangle_budget": 25000,
		"particles": PARTICLE_BUDGET,
		"particle_budget": 60,
		"shadowed_lights": _shadowed_lights,
		"ssao_enabled": _ssao_enabled,
		"camera_crane_ratio": CRANE_RATIO,
		"camera_crane_period_s": CRANE_PERIOD,
		"ignite_push_ratio": IGNITE_PUSH_RATIO,
		"ignite_push_duration_s": IGNITE_PUSH_DURATION,
		"title_fade_ms": TITLE_FADE_MS,
		"earth_limb": true,
		"earth_cloud_shell": _cloud_shell_mat != null,
		"sun": true,
		"stars": true,
	}

func get_camera_position() -> Vector3:
	return _camera.position if _camera != null else Vector3.ZERO
