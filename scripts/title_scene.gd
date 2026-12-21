extends SubViewportContainer
## Round 7 "First Light" opening scene.
## Procedural Earth limb, sun, stars; 1 shadowed light; no SSAO; <=25k tris;
## <=60 particles. Camera crane 2.5% over 24 s; ignite push 1.2 s +28%.

const InterfaceStyle = preload("res://scripts/interface_style.gd")
const UITokens = preload("res://scripts/ui_tokens.gd")
const CloudDBScript = preload("res://scripts/cloud_db.gd")
const CloudSystemScript = preload("res://scripts/cloud_system.gd")
const PlanetDBScript = preload("res://scripts/planet_db.gd")
const PlanetVisualScript = preload("res://scripts/planet_visual.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")
const IdleDriftScript = preload("res://scripts/idle_camera_drift.gd")
const TitleAtmosphereShader = preload("res://assets/title_atmosphere.gdshader")
const TitleSunHaloShader = preload("res://assets/title_sun_halo.gdshader")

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
const TITLE_SUN_DIR := Vector3(0.62, 0.34, -0.70)

var _viewport: SubViewport
var _camera: Camera3D
var _sun_light: DirectionalLight3D
var _flare: MeshInstance3D
var _flare_mat: StandardMaterial3D
var _cloud_shell_mat: ShaderMaterial = null
var _cloud_shell: MeshInstance3D = null
var _atmo_shell: MeshInstance3D = null
var _earth_offset_x: float = 0.0
var _planet_visual = null
var _tier: int = QualityTierScript.current_tier
var _planet_tier: int = -1
var _scene_built: bool = false
var _earth_tilt_basis: Basis = Basis.IDENTITY
var _earth_spin_rad_s: float = 0.0
var _elapsed: float = 0.0
var _active: bool = true
var _backdrop_paused: bool = false
var _triangles: int = 0
var _shadowed_lights: int = 0
var _ssao_enabled: bool = false
# Round 47: slow idle camera drift around Earth; any input stops it in place.
var _drift_wait: float = 0.0
var _drift_active: bool = false
var _drift_yaw_offset: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	_tier = int(QualityTierScript.current_tier)
	var n: Node = self
	while n != null:
		if n.has_meta("staged_boot"):
			return
		n = n.get_parent()
	_build_scene()

func boot_build() -> void:
	if _viewport == null or not _scene_built or _planet_tier != _tier:
		_build_scene()

## Round 16b: High/Balanced build the PlanetVisual Earth; Low keeps the baked
## title backdrop and creates no 3D globe.
func set_tier(p_tier: int) -> void:
	var n_tier := clampi(int(p_tier), QualityTierScript.Tier.LOW, QualityTierScript.Tier.HIGH)
	if n_tier == _tier and _scene_built:
		return
	_tier = n_tier
	if _viewport != null and is_instance_valid(_viewport):
		_build_scene()
	else:
		_apply_active_state()

func _build_scene() -> void:
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.free()
	_viewport = null
	_planet_visual = null
	_cloud_shell = null
	_atmo_shell = null
	_earth_offset_x = 0.0
	_cloud_shell_mat = null
	_camera = null
	_sun_light = null
	_flare = null
	_flare_mat = null
	_triangles = 0
	_shadowed_lights = 0
	_ssao_enabled = false
	_scene_built = true
	_planet_tier = _tier
	_viewport = SubViewport.new()
	_viewport.name = "TitleViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.use_taa = false
	_viewport.size = Vector2i(1280, 720)
	add_child(_viewport)
	if _tier == QualityTierScript.Tier.LOW:
		_apply_active_state()
		return

	var env_node := WorldEnvironment.new()
	env_node.name = "TitleEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = UITokens.A_VOID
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
	_apply_active_state()

func _build_earth() -> void:
	# Round 16b: Earth uses the shared planet_visual layer (sunlit shading, rim,
	# polar caps, night lights, tilt and spin). Scale real metres to title units.
	var row: Dictionary = PlanetDBScript.get_row("earth")
	var pv = PlanetVisualScript.new()
	pv.name = "TitlePlanet"
	_viewport.add_child(pv)
	pv.build("earth", _tier)
	pv.position = EARTH_CENTER
	pv.scale = Vector3.ONE * (EARTH_RADIUS / maxf(float(row.get("radius_m", 6371000.0)), 1.0))
	pv.set_sun_dir(TITLE_SUN_DIR)
	pv.set_ring_shadow(false)
	var limb := pv.get_sphere_node()
	if limb != null:
		limb.name = "EarthLimb"
		_triangles += limb.mesh.radial_segments * limb.mesh.rings * 2
	_planet_visual = pv
	_earth_tilt_basis = Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(float(row.get("tilt_deg", 23.44))))
	_earth_spin_rad_s = float(row.get("spin_rad_s", 0.0))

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
	amat.shader = TitleAtmosphereShader
	atmo.material_override = amat
	atmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(atmo)
	_atmo_shell = atmo
	_triangles += shell.radial_segments * shell.rings * 2

	# Round 15: Earth's first orbital cloud shell on the title limb. It stays at
	# the same centre and radius as the new globe and follows its tilt and spin.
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
		clouds.basis = _earth_tilt_basis
		cmat.set_shader_parameter("altitude_fade", 1.0)
		cmat.set_shader_parameter("use_detail", 0.0)
		cmat.set_shader_parameter("sun_dir", TITLE_SUN_DIR.normalized())
		clouds.material_override = cmat
		clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_viewport.add_child(clouds)
		_cloud_shell_mat = cmat
		_cloud_shell = clouds
		_triangles += cloud_sphere.radial_segments * cloud_sphere.rings * 2
	_apply_earth_framing()

func _build_sun() -> void:
	var sun_dir := TITLE_SUN_DIR.normalized()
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
	hmat.shader = TitleSunHaloShader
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

func _input(event: InputEvent) -> void:
	if not _active or _backdrop_paused or _tier == QualityTierScript.Tier.LOW:
		return
	var hit := false
	if event is InputEventKey:
		hit = true
	elif event is InputEventScreenTouch:
		hit = true
	elif event is InputEventScreenDrag:
		hit = true
	elif event is InputEventMouseButton:
		hit = true
	elif event is InputEventMouseMotion:
		hit = true
	if hit:
		note_activity()

func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	advance_drift(delta)
	_update_scene(_elapsed)

func _drift_can_run() -> bool:
	if not _active or _backdrop_paused or _tier == QualityTierScript.Tier.LOW:
		return false
	if not is_inside_tree() or get_tree() == null or get_tree().paused:
		return false
	return IdleDriftScript.runtime_allowed()

func note_activity() -> void:
	_drift_wait = 0.0
	_drift_active = false

func advance_drift(delta: float) -> void:
	if not _drift_can_run():
		_drift_wait = 0.0
		_drift_active = false
		return
	var st: Dictionary = IdleDriftScript.step(_drift_wait, _drift_active, delta, IdleDriftScript.TITLE_YAW_SPEED_RAD_S)
	_drift_wait = float(st.get("wait_s", 0.0))
	_drift_active = bool(st.get("active", false))
	_drift_yaw_offset += float(st.get("yaw_rad", 0.0))

func is_drifting() -> bool:
	return _drift_active

func drift_wait_s() -> float:
	return _drift_wait

func drift_angle_rad() -> float:
	return _drift_yaw_offset

func drift_idle_delay_s() -> float:
	return IdleDriftScript.IDLE_DELAY_S

func drift_max_speed_rad_s() -> float:
	return IdleDriftScript.MAX_ANGULAR_SPEED_RAD_S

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
	if absf(_drift_yaw_offset) > 0.000001:
		var earth_center := EARTH_CENTER + Vector3(_earth_offset_x, 0.0, 0.0)
		pos = earth_center + (pos - earth_center).rotated(Vector3.UP, _drift_yaw_offset)
	_camera.look_at_from_position(pos, CAMERA_TARGET + Vector3(0.0, crane * 0.35, 0.0), Vector3.UP)
	if _flare_mat != null:
		var glow := clampf(push, 0.0, 1.0)
		_flare_mat.albedo_color = Color(1.0, 0.72, 0.38, 0.85 * glow)
		_flare.scale = Vector3.ONE * (0.6 + 1.4 * glow)
	if _cloud_shell_mat != null:
		_cloud_shell_mat.set_shader_parameter("time_sec", t)
	if _planet_visual != null:
		_planet_visual.set_time(t)
	if _cloud_shell != null:
		_cloud_shell.position = EARTH_CENTER + Vector3(_earth_offset_x, 0.0, 0.0)
		_cloud_shell.basis = Basis(Vector3.UP, t * _earth_spin_rad_s) * _earth_tilt_basis

func set_active(active: bool) -> void:
	_active = active
	if active:
		_drift_wait = 0.0
		_drift_active = false
	_apply_active_state()

## Round 14e: pause rendering/updates while an opaque menu sheet covers the title.
func set_active_backdrop_paused(paused: bool) -> void:
	_backdrop_paused = paused
	_apply_active_state()

func is_active_backdrop_paused() -> bool:
	return _backdrop_paused

func _apply_active_state() -> void:
	var low: bool = _tier == QualityTierScript.Tier.LOW
	var running: bool = _active and not _backdrop_paused and not low
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if running else SubViewport.UPDATE_DISABLED
	visible = _active and not low
	set_process(running)

## R1: at the phone landscape size keep Earth right of centre so the left
## column and scrim do not cover the whole limb. Framing only, same PlanetVisual.
func _apply_earth_framing() -> void:
	var compact: bool = size.x > 0.0 and (size.x <= 900.0 or size.y <= 480.0)
	_earth_offset_x = 3.35 if compact else 0.0
	var center := EARTH_CENTER + Vector3(_earth_offset_x, 0.0, 0.0)
	if _planet_visual != null and is_instance_valid(_planet_visual):
		_planet_visual.position = center
	if _atmo_shell != null and is_instance_valid(_atmo_shell):
		_atmo_shell.position = center
	if _cloud_shell != null and is_instance_valid(_cloud_shell):
		_cloud_shell.position = center

func earth_offset_x() -> float:
	return _earth_offset_x

func earth_live_running() -> bool:
	return _viewport != null and is_instance_valid(_viewport) and _viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_earth_framing()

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
		"earth_limb": _planet_visual != null,
		"earth_cloud_shell": _cloud_shell_mat != null,
		"earth_source": "planet_visual" if _planet_visual != null else "baked_backdrop",
		"planet_tier": QualityTierScript.tier_label(_tier),
		"sun": true,
		"stars": true,
	}

func get_camera_position() -> Vector3:
	return _camera.position if _camera != null else Vector3.ZERO
