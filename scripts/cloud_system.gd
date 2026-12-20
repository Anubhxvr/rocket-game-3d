class_name CloudSystem
extends Node3D
## Round 15 cloud core node: orbital cloud shells (Layer 1), sky cirrus (Layer 0
## uniforms on the sky material), ground shadow (Layer 3) and the R16 seam.
## One sun direction comes from the scene DirectionalLight3D, never a constant.

const CloudDBScript = preload("res://scripts/cloud_db.gd")
const CloudDecksScript = preload("res://scripts/cloud_decks.gd")
const CloudFlightScript = preload("res://scripts/cloud_flight.gd")
const ShellShader = preload("res://assets/cloud_shell.gdshader")
const DEFAULT_WORLD := "earth"
const SHELL_SEGMENTS := 64
const SHELL_RINGS := 32
const LOW_SUN_INTERVAL_S := 0.55

var world_id: String = "earth"
var center: Vector3 = Vector3.ZERO
var planet_radius: float = 0.0
var altitude_m: float = 0.0
var tier: int = QualityTier.Tier.HIGH
var weak_gpu: bool = false
var sun_dir: Vector3 = Vector3(0.0, 0.5, 0.8).normalized()
var sun_color: Color = Color.WHITE
var sun_apply_count: int = 0
## Round 37: count real shell rebuilds. Unchanged attach_planet calls skip.
var shell_rebuild_count: int = 0
var shell_skip_count: int = 0
var _shells_attached: bool = false
var _built_tier: int = -1
var decks: CloudDecks = null
var flight: CloudFlight = null
var _overlay: Node = null

var _sun_cooldown: float = 0.0
var _pending_sun: bool = false
var _elapsed: float = 0.0
var _shell_root: Node3D = null
var _shell_nodes: Array[MeshInstance3D] = []
var _shell_materials: Array[ShaderMaterial] = []
var _world_node: Node3D = null
var _environment_world: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _camera: Camera3D = null
var _ground_mat: ShaderMaterial = null
var _sky_mat: ShaderMaterial = null
var _bound: bool = false

func _ready() -> void:
	tier = QualityTier.current_tier
	_ensure_root()
	set_process(true)

func _ensure_root() -> void:
	if _shell_root == null or not is_instance_valid(_shell_root):
		_shell_root = Node3D.new()
		_shell_root.name = "Shells"
		add_child(_shell_root)
	if decks == null or not is_instance_valid(decks):
		decks = CloudDecksScript.new()
		decks.name = "Decks"
		add_child(decks)
	if flight == null or not is_instance_valid(flight):
		flight = CloudFlightScript.new()
		flight.name = "CloudFlight"
		add_child(flight)

func bind_scene(world_node: Node3D, environment_world: WorldEnvironment, sun_light: DirectionalLight3D, camera_controller: Camera3D = null) -> void:
	_world_node = world_node
	_environment_world = environment_world
	_sun_light = sun_light
	_camera = camera_controller
	_bound = true
	_ground_mat = _resolve_ground_material()
	if _ground_mat != null:
		_ground_mat.set_shader_parameter("cloud_shadow_strength", CloudDBScript.GROUND_SHADOW_STRENGTH)
		_ground_mat.set_shader_parameter("cloud_blob_radius", CloudDBScript.CLOUD_BLOB_RADIUS_M)
	_sky_mat = _resolve_sky_material()
	if _sky_mat != null:
		var sky_tex := load_texture(CloudDBScript.sky_texture_path())
		if sky_tex != null:
			_sky_mat.set_shader_parameter("sky_noise_tex", sky_tex)
		_sky_mat.set_shader_parameter("cirrus_fade_alt", CloudDBScript.CIRRUS_FADE_ALT_M)
	if _sun_light != null and is_instance_valid(_sun_light):
		sync_sun_from_light()
	_apply_tier_layers()

## Seam: attach the active world's shells around the planet centre.
func attach_planet(p_world_id: String, p_center: Vector3, p_radius: float) -> void:
	var next_world: String = p_world_id if CloudDBScript.has_world(p_world_id) else DEFAULT_WORLD
	var next_radius: float = maxf(p_radius, 1.0)
	# Round 37: rebuild only when world, centre, radius or tier really changes.
	if _shells_attached and next_world == world_id and p_center.is_equal_approx(center) and is_equal_approx(next_radius, planet_radius) and tier == _built_tier:
		shell_skip_count += 1
		update_altitude(altitude_m)
		if _sun_light != null and is_instance_valid(_sun_light):
			sync_sun_from_light()
		else:
			_flush_sun()
		return
	world_id = next_world
	center = p_center
	planet_radius = next_radius
	_ensure_root()
	shell_rebuild_count += 1
	_clear_shells()
	var row := CloudDBScript.get_world(world_id)
	var shells: Array = row.get("shells", [])
	for i in shells.size():
		var cfg: Dictionary = shells[i]
		var scale := float(cfg.get("scale", 1.010))
		var mat := make_shell_material(world_id, i)
		if mat == null:
			continue
		var r := planet_radius * scale
		var sphere := SphereMesh.new()
		sphere.radius = r
		sphere.height = r * 2.0
		sphere.radial_segments = SHELL_SEGMENTS
		sphere.rings = SHELL_RINGS
		var mi := MeshInstance3D.new()
		mi.name = "CloudShell%d" % i
		mi.mesh = sphere
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = center
		mi.visible = false
		mi.set_meta("shell_index", i)
		mi.set_meta("shell_radius", r)
		mi.set_meta("shell_scale", scale)
		_shell_root.add_child(mi)
		_shell_nodes.append(mi)
		_shell_materials.append(mat)
	_shells_attached = true
	_built_tier = tier
	_apply_tier_layers()
	if flight != null:
		flight.reset()
		flight.world_id = world_id
		flight.tier = tier
	update_altitude(altitude_m)
	if _sun_light != null and is_instance_valid(_sun_light):
		sync_sun_from_light()
	else:
		_flush_sun()

## Seam: camera altitude in metres. Shells fade in from 8 km to 35 km.
## Round 23: on the Intel High path, one shell below 65 km and detail off;
## second shell and detail return above 65 km. Other GPUs keep both shells.
func update_altitude(alt_m: float) -> void:
	altitude_m = maxf(alt_m, 0.0)
	var fade := altitude_fade_for(altitude_m)
	var row := CloudDBScript.get_world(world_id)
	var rules := CloudDBScript.shell_rules(tier, world_id, altitude_m, weak_gpu)
	var cap := int(rules.get("shells", 0))
	var use_detail := bool(rules.get("detail", false))
	var has_l1 := bool(row.get("l1", false))
	for i in _shell_nodes.size():
		var mi := _shell_nodes[i]
		if not is_instance_valid(mi):
			continue
		var active := has_l1 and i < cap
		if i < _shell_materials.size() and _shell_materials[i] != null:
			_shell_materials[i].set_shader_parameter("altitude_fade", fade if active else 0.0)
			_shell_materials[i].set_shader_parameter("use_detail", 1.0 if (use_detail and active) else 0.0)
		mi.visible = active and fade > 0.0001

## Round 23: true only for the Intel macOS High path. Stock GPUs keep false.
func set_weak_gpu(enabled: bool) -> void:
	if weak_gpu == enabled:
		return
	weak_gpu = enabled
	_apply_tier_layers()
	update_altitude(altitude_m)

## Seam: one sun direction and colour from the scene light.
func update_sun(p_sun_dir: Vector3, p_sun_color: Color) -> void:
	var d := p_sun_dir.normalized() if p_sun_dir.length_squared() > 1e-12 else Vector3(0.0, 0.0, 1.0)
	sun_dir = d
	sun_color = p_sun_color
	_pending_sun = true
	if tier != QualityTier.Tier.LOW or _sun_cooldown <= 0.0:
		_flush_sun()

## Seam: tier switches layer table, shell count, erosion, cirrus mode and shadow.
func set_tier(p_tier: int) -> void:
	var new_tier := clampi(int(p_tier), QualityTier.Tier.LOW, QualityTier.Tier.HIGH)
	var changed := new_tier != tier
	tier = new_tier
	if changed:
		_sun_cooldown = 0.0
		if _pending_sun:
			_flush_sun()
	if flight != null:
		flight.tier = tier
	_apply_tier_layers()
	update_altitude(altitude_m)

func _process(delta: float) -> void:
	_elapsed += delta
	for mat in _shell_materials:
		if mat != null:
			mat.set_shader_parameter("time_sec", _elapsed)
	var cam_pos := _camera_position()
	if decks != null:
		decks.update_camera(cam_pos, _elapsed)
	if flight != null:
		var v_rel := _camera_speed()
		var sample_pos := Vector3(cam_pos.x, altitude_m, cam_pos.z)
		flight.step(delta, world_id, sample_pos, _elapsed, v_rel, tier, Motion.is_reduced())
		_push_flight_state()
	if _sun_cooldown > 0.0:
		_sun_cooldown = maxf(0.0, _sun_cooldown - delta)
	if _sun_light != null and is_instance_valid(_sun_light):
		var d := _sun_light.global_transform.basis.z.normalized()
		var c := _sun_light.light_color
		if d.distance_to(sun_dir) > 1e-5 or not c.is_equal_approx(sun_color):
			update_sun(d, c)
	if _pending_sun and _sun_cooldown <= 0.0:
		_flush_sun()

func sync_sun_from_light() -> void:
	if _sun_light == null or not is_instance_valid(_sun_light):
		return
	_sun_cooldown = 0.0
	update_sun(_sun_light.global_transform.basis.z.normalized(), _sun_light.light_color)

func _flush_sun() -> void:
	for mat in _shell_materials:
		if mat != null:
			mat.set_shader_parameter("sun_dir", sun_dir)
			mat.set_shader_parameter("sun_color", Vector3(sun_color.r, sun_color.g, sun_color.b))
	if decks != null:
		decks.apply_sun(sun_dir, sun_color, _elapsed)
	sun_apply_count += 1
	_pending_sun = false
	# Low tier (including web Low shader path) throttles sun tint to <= 2 Hz.
	_sun_cooldown = LOW_SUN_INTERVAL_S if tier == QualityTier.Tier.LOW else 0.0

func _camera_position() -> Vector3:
	if _camera != null and is_instance_valid(_camera):
		return _camera.global_position
	return Vector3(center.x, altitude_m, center.z)

func _camera_speed() -> float:
	if _camera is CameraController:
		var vel: Vector3 = (_camera as CameraController).last_velocity
		return vel.length()
	return 0.0

func _push_flight_state() -> void:
	if flight == null:
		return
	if _camera != null and is_instance_valid(_camera) and _camera.has_method("set_cloud_trauma"):
		_camera.call("set_cloud_trauma", flight.trauma, tier, Motion.is_reduced())
	if tier == QualityTier.Tier.LOW and flight.just_entered and not Motion.is_reduced():
		if _camera != null and is_instance_valid(_camera) and _camera.has_method("trigger_low_cloud_nudge"):
			_camera.call("trigger_low_cloud_nudge")
	var audio = AudioManager.instance
	if audio != null and audio.has_method("set_cloud_fx"):
		audio.set_cloud_fx(flight.lowpass_hz, flight.rush_gain, tier)
	if _overlay != null and is_instance_valid(_overlay) and _overlay.has_method("set_visual_state"):
		var in_c := flight.density >= CloudDBScript.ENTRY_DENSITY
		_overlay.call("set_visual_state", flight.whiteout, flight.fog, flight.wetness, flight.frost, flight.droplets, tier, in_c, flight.reentry_glow)

func set_overlay(overlay_node: Node) -> void:
	_overlay = overlay_node

func get_flight() -> CloudFlight:
	_ensure_root()
	return flight

func get_decks() -> CloudDecks:
	_ensure_root()
	return decks

func deck_draw_proxy() -> int:
	if decks == null:
		return 0
	return decks.deck_draw_proxy()

## Draw-call budget proxy = active shell layers + active deck groups
## (Earth High 2+3=5, Balanced 2+2=4, Low 1+1=2).
func total_draw_proxy() -> int:
	return active_shell_count() + deck_draw_proxy()

func _apply_tier_layers() -> void:
	_ensure_root()
	var layer := CloudDBScript.tier_layers(tier)
	var row := CloudDBScript.get_world(world_id)
	var rules := CloudDBScript.shell_rules(tier, world_id, altitude_m, weak_gpu)
	var cap := int(rules.get("shells", 0))
	var use_detail := bool(rules.get("detail", false))
	var has_l1 := bool(row.get("l1", false))
	# Layer 2: local decks rebuild for the active world/tier (Low merged deck).
	if decks != null:
		decks.set_world(world_id, tier)
	# Layer 1: shell count, detail/erosion and visibility.
	for i in _shell_nodes.size():
		var mi := _shell_nodes[i]
		if not is_instance_valid(mi):
			continue
		var active := has_l1 and i < cap
		var mat := _shell_materials[i] if i < _shell_materials.size() else null
		if mat != null:
			mat.set_shader_parameter("use_detail", 1.0 if (use_detail and active) else 0.0)
		if i >= int(layer.get("l1_shells", 1)):
			mi.visible = false
	# Layer 0: sky cirrus mode (0 off, 1 High half-res, 2 Balanced baked).
	if _sky_mat == null:
		_sky_mat = _resolve_sky_material()
	if _sky_mat != null:
		var mode := 0.0
		if bool(row.get("l0", false)):
			var l0_key := str(layer.get("l0", "off"))
			if l0_key == "half_res":
				mode = 1.0
			elif l0_key == "baked":
				mode = 2.0
		_sky_mat.set_shader_parameter("cirrus_mode", mode)
		_sky_mat.set_shader_parameter("cloud_cirrus", 1.0 if mode == 1.0 else 0.0)
		_sky_mat.set_shader_parameter("cirrus_strength", 0.35 if mode > 0.0 else 0.0)
		var shells: Array = row.get("shells", [])
		if shells.size() > 0:
			var first: Dictionary = shells[0]
			var day_hex := str(first.get("day", ""))
			var term_hex := str(first.get("terminator", ""))
			if day_hex != "":
				_sky_mat.set_shader_parameter("cirrus_color", color_vec(parse_hex(day_hex)))
			if term_hex != "":
				_sky_mat.set_shader_parameter("cirrus_warm_color", color_vec(parse_hex(term_hex)))
	# Layer 3: ground shadow mask (High) or one pad blob (Balanced), off on Low.
	if _ground_mat == null:
		_ground_mat = _resolve_ground_material()
	var ground_node := _ground_node()
	if _ground_mat != null:
		var l3_key := str(layer.get("l3", "off"))
		var row_l3 := bool(row.get("l3", false))
		if row_l3 and l3_key == "mask":
			var shadow_tex := load_texture(CloudDBScript.world_texture_path(world_id, false))
			if shadow_tex != null:
				_ground_mat.set_shader_parameter("cloud_shadow_tex", shadow_tex)
			_ground_mat.set_shader_parameter("cloud_shadow_amount", 1.0)
			_ground_mat.set_shader_parameter("cloud_shadow_strength", CloudDBScript.GROUND_SHADOW_STRENGTH)
			_ground_mat.set_shader_parameter("cloud_shadow_tile_m", CloudDBScript.DECK_TILE_KM * 1000.0)
			_ground_mat.set_shader_parameter("cloud_shadow_scroll", 0.0000015)
			_ground_mat.set_shader_parameter("cloud_blob_strength", 0.0)
		elif row_l3 and l3_key == "pad_blob":
			_ground_mat.set_shader_parameter("cloud_shadow_amount", 0.0)
			_ground_mat.set_shader_parameter("cloud_blob_strength", CloudDBScript.CLOUD_BLOB_STRENGTH)
			_ground_mat.set_shader_parameter("cloud_blob_radius", CloudDBScript.CLOUD_BLOB_RADIUS_M)
		else:
			_ground_mat.set_shader_parameter("cloud_shadow_amount", 0.0)
			_ground_mat.set_shader_parameter("cloud_blob_strength", 0.0)
	if ground_node != null and ground_node.has_method("set_cloud_blob_enabled"):
		ground_node.set_cloud_blob_enabled(bool(row.get("l3", false)) and str(layer.get("l3", "off")) == "pad_blob")

static func altitude_fade_for(alt_m: float) -> float:
	return clampf(smoothstep(CloudDBScript.ALT_FADE_MIN_M, CloudDBScript.ALT_FADE_MAX_M, maxf(alt_m, 0.0)), 0.0, 1.0)

static func parse_hex(hex: String) -> Color:
	if hex == "":
		return Color.WHITE
	return Color(hex)

static func color_vec(c: Color) -> Vector3:
	var lin := c.srgb_to_linear()
	return Vector3(lin.r, lin.g, lin.b)

static func load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res as Texture2D
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() <= 0:
		return null
	var img := Image.new()
	var err := img.load_webp_from_buffer(bytes)
	if err != OK:
		err = img.load(ProjectSettings.globalize_path(path))
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)

## Builds a shell material from the cloud_db row. No colour literals live here.
static func make_shell_material(p_world_id: String, shell_index: int) -> ShaderMaterial:
	var row := CloudDBScript.get_world(p_world_id)
	var shells: Array = row.get("shells", [])
	if shell_index < 0 or shell_index >= shells.size():
		return null
	var cfg: Dictionary = shells[shell_index]
	var mat := ShaderMaterial.new()
	mat.shader = ShellShader
	var tex := load_texture(CloudDBScript.world_texture_path(p_world_id, false))
	if tex != null:
		mat.set_shader_parameter("cloud_tex", tex)
	if p_world_id == "earth":
		var detail_tex := load_texture(CloudDBScript.world_texture_path(p_world_id, true))
		if detail_tex != null:
			mat.set_shader_parameter("detail_tex", detail_tex)
	mat.set_shader_parameter("use_detail", 0.0)
	mat.set_shader_parameter("coverage", float(cfg.get("coverage", 0.5)))
	mat.set_shader_parameter("shell_alpha", float(cfg.get("alpha", 0.5)))
	mat.set_shader_parameter("scroll_uv_s", float(cfg.get("scroll_rad_s", 0.0004)) / TAU)
	mat.set_shader_parameter("time_sec", 0.0)
	mat.set_shader_parameter("altitude_fade", 0.0)
	var day_hex := str(cfg.get("day", ""))
	var night_hex := str(cfg.get("night", ""))
	var term_hex := str(cfg.get("terminator", ""))
	if day_hex != "":
		mat.set_shader_parameter("day_col", color_vec(parse_hex(day_hex)))
	if night_hex != "":
		mat.set_shader_parameter("night_col", color_vec(parse_hex(night_hex)))
	if term_hex != "":
		mat.set_shader_parameter("terminator_col", color_vec(parse_hex(term_hex)))
	return mat

## R16 deck seam: wrap a sprite offset relative to the camera on a 64 km tile.
## The wrapped delta is continuous while the camera crosses a 64 km boundary.
static func wrapped_deck_delta(target: Vector3, camera_pos: Vector3, tile_km: float = CloudDBScript.DECK_TILE_KM) -> Vector3:
	var tile := maxf(tile_km, 0.001) * 1000.0
	var half := tile * 0.5
	var dx := fposmod(target.x - camera_pos.x + half, tile) - half
	var dz := fposmod(target.z - camera_pos.z + half, tile) - half
	return Vector3(dx, target.y - camera_pos.y, dz)

func active_shell_count() -> int:
	var row := CloudDBScript.get_world(world_id)
	if not bool(row.get("l1", false)):
		return 0
	if weak_gpu and tier == QualityTier.Tier.HIGH:
		return int(CloudDBScript.shell_rules(tier, world_id, altitude_m, true).get("shells", 0))
	return mini(int(row.get("shell_count", 0)), int(CloudDBScript.tier_layers(tier).get("l1_shells", 1)))

func draw_call_proxy() -> int:
	var count := 0
	for mi in _shell_nodes:
		if is_instance_valid(mi) and mi.visible:
			count += 1
	return count

func get_shell_count() -> int:
	return _shell_nodes.size()

func get_shell_node(index: int) -> MeshInstance3D:
	if index < 0 or index >= _shell_nodes.size():
		return null
	return _shell_nodes[index]

func get_shell_material(index: int) -> ShaderMaterial:
	if index < 0 or index >= _shell_materials.size():
		return null
	return _shell_materials[index]

func _clear_shells() -> void:
	for mi in _shell_nodes:
		if is_instance_valid(mi):
			var parent := mi.get_parent()
			if parent != null:
				parent.remove_child(mi)
			mi.queue_free()
	_shell_nodes.clear()
	_shell_materials.clear()

func _world_node_ref() -> Node3D:
	if _world_node != null and is_instance_valid(_world_node):
		return _world_node
	var main := get_parent()
	if main != null:
		return main.get_node_or_null("World") as Node3D
	return null

func _ground_node() -> Node:
	var w := _world_node_ref()
	if w == null:
		return null
	return w.get_node_or_null("LaunchSite/Terrain/Ocean")

func _resolve_ground_material() -> ShaderMaterial:
	var ground := _ground_node()
	if ground == null:
		return null
	if ground.has_method("get_ground_material"):
		return ground.get_ground_material() as ShaderMaterial
	if ground is MeshInstance3D:
		var mi := ground as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			return mi.material_override as ShaderMaterial
		if mi.get_surface_override_material(0) is ShaderMaterial:
			return mi.get_surface_override_material(0) as ShaderMaterial
	return null

func _resolve_sky_material() -> ShaderMaterial:
	var env_node := _environment_world
	if env_node == null or not is_instance_valid(env_node):
		var main := get_parent()
		if main != null:
			env_node = main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null or env_node.environment == null or env_node.environment.sky == null:
		return null
	var mat = env_node.environment.sky.sky_material
	if mat is ShaderMaterial:
		return mat as ShaderMaterial
	return null
