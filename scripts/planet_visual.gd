class_name PlanetVisual
extends Node3D
## Round 16b part 1 reusable planet node builder. Not wired into any scene.
## Builds a sphere (96x48 High / 64x32 Balanced / 32x16 Low), a tilt/spin
## hierarchy, a ring ArrayMesh annulus when the world has rings, and exposes
## set_time(u), set_tier(tier), set_sun_dir(dir) and set_ring_shadow(on).

const PlanetDBScript = preload("res://scripts/planet_db.gd")
const PlanetThemeScript = preload("res://scripts/planet_theme.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")
const SurfaceShader = preload("res://shaders/planet_surface.gdshader")
const RingShader = preload("res://shaders/planet_ring.gdshader")

const SPHERE_SEGMENTS := {
	QualityTierScript.Tier.HIGH: Vector2i(96, 48),
	QualityTierScript.Tier.BALANCED: Vector2i(64, 32),
	QualityTierScript.Tier.LOW: Vector2i(32, 16),
}
const RING_SEGMENTS := {
	QualityTierScript.Tier.HIGH: 128,
	QualityTierScript.Tier.BALANCED: 96,
	QualityTierScript.Tier.LOW: 64,
}

var world_id: String = "earth"
var tier: int = QualityTier.Tier.HIGH
var planet_radius: float = 6371000.0
var sun_dir: Vector3 = Vector3(0.0, 0.5, 0.8).normalized()
var spin_time: float = 0.0
var ring_shadow_enabled: bool = true
var _built: bool = false
var _tilt_node: Node3D = null
var _spin_node: Node3D = null
var _sphere: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _surface_mat: ShaderMaterial = null
var _ring_mat: ShaderMaterial = null

func _init() -> void:
	set_process(false)

func build(p_world_id: String = "earth", p_tier: int = -1) -> void:
	world_id = p_world_id if PlanetDBScript.has_world(p_world_id) else "earth"
	tier = clampi(QualityTierScript.current_tier if p_tier < 0 else int(p_tier), QualityTierScript.Tier.LOW, QualityTierScript.Tier.HIGH)
	var row: Dictionary = PlanetDBScript.get_row(world_id)
	planet_radius = float(row.get("radius_m", 6371000.0))
	_clear_built()
	_tilt_node = Node3D.new()
	_tilt_node.name = "Tilt"
	add_child(_tilt_node)
	_spin_node = Node3D.new()
	_spin_node.name = "Spin"
	_tilt_node.add_child(_spin_node)

	var seg: Vector2i = SPHERE_SEGMENTS.get(tier, Vector2i(96, 48))
	var sphere := SphereMesh.new()
	sphere.radius = planet_radius
	sphere.height = planet_radius * 2.0
	sphere.radial_segments = seg.x
	sphere.rings = seg.y
	sphere.is_hemisphere = false
	_sphere = MeshInstance3D.new()
	_sphere.name = "PlanetSphere"
	_sphere.mesh = sphere
	_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin_node.add_child(_sphere)

	_surface_mat = ShaderMaterial.new()
	_surface_mat.shader = SurfaceShader
	_sphere.material_override = _surface_mat
	_apply_surface_material(row)

	if str(row.get("ring", "")) != "" and tier != QualityTierScript.Tier.LOW:
		var inner_r := float(row.get("ring_inner_r", 0.0)) * planet_radius
		var outer_r := float(row.get("ring_outer_r", 0.0)) * planet_radius
		var ring_mesh := build_ring_mesh(inner_r, outer_r, int(RING_SEGMENTS.get(tier, 128)))
		_ring = MeshInstance3D.new()
		_ring.name = "PlanetRing"
		_ring.mesh = ring_mesh
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tilt_node.add_child(_ring)
		_ring_mat = ShaderMaterial.new()
		_ring_mat.shader = RingShader
		_ring.material_override = _ring_mat
		var ring_tex := _load_texture(str(row.get("ring", "")))
		if ring_tex != null:
			_ring_mat.set_shader_parameter("ring_tex", ring_tex)
		_ring_mat.set_shader_parameter("planet_radius", planet_radius)
		_ring_mat.set_shader_parameter("planet_shadow_strength", float(row.get("ring_shadow_strength", 1.0)))
	_built = true
	_tilt_node.basis = Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(float(row.get("tilt_deg", 0.0))))
	spin_time = 0.0
	_spin_node.rotation = Vector3.ZERO
	set_sun_dir(sun_dir)
	set_ring_shadow(ring_shadow_enabled)

func _clear_built() -> void:
	for child in get_children():
		child.free()
	_sphere = null
	_ring = null
	_surface_mat = null
	_ring_mat = null
	_tilt_node = null
	_spin_node = null
	_built = false

func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	BootTiming.note_asset(path, "planet_visual")
	var res = load(path)
	if res is Texture2D:
		return res as Texture2D
	return null

func _apply_surface_material(row: Dictionary) -> void:
	if _surface_mat == null:
		return
	var low := tier == QualityTierScript.Tier.LOW
	var albedo_tex: Texture2D = _load_texture(PlanetDBScript.PORTRAIT_ATLAS if low else str(row.get("albedo", "")))
	if albedo_tex != null:
		_surface_mat.set_shader_parameter("albedo_tex", albedo_tex)
	_surface_mat.set_shader_parameter("use_atlas", low)
	var cell: Vector2i = PlanetDBScript.atlas_row_col(world_id)
	_surface_mat.set_shader_parameter("atlas_grid", Vector2(PlanetDBScript.ATLAS_COLS, PlanetDBScript.ATLAS_ROWS))
	_surface_mat.set_shader_parameter("atlas_cell", Vector2(cell.x, cell.y))
	_surface_mat.set_shader_parameter("longitude_wrap", float(row.get("longitude_wrap", 1.0)))
	_surface_mat.set_shader_parameter("sun_color", _v3_from_color(PlanetThemeScript.get_theme(world_id).sun_color))
	_surface_mat.set_shader_parameter("ambient_color", _v3_from_color(PlanetThemeScript.get_theme(world_id).ambient_color))
	_surface_mat.set_shader_parameter("rim_color", _to_v3(row.get("rim_color", Color.WHITE)))
	_surface_mat.set_shader_parameter("rim_strength", 0.0 if low else float(row.get("rim_strength", 0.0)) * 0.8)
	_surface_mat.set_shader_parameter("atmosphere_color", _to_v3(row.get("atmosphere_color", Color.WHITE)))
	_surface_mat.set_shader_parameter("atmosphere_strength", 0.0 if low else float(row.get("atmosphere_strength", 0.0)) * 0.7)
	_surface_mat.set_shader_parameter("night_strength", 0.0 if low else float(row.get("night_strength", 0.0)))
	_surface_mat.set_shader_parameter("planet_radius", planet_radius)
	_surface_mat.set_shader_parameter("base_roughness", 0.55 if bool(row.get("is_gas_giant", false)) else 0.85)
	_surface_mat.set_shader_parameter("cap_strength", float((row.get("polar_caps", {}) as Dictionary).get("strength", 0.0)) * (0.55 if low else 1.0))
	_surface_mat.set_shader_parameter("cap_color", _to_v3((row.get("polar_caps", {}) as Dictionary).get("color", Color.WHITE)))
	var caps: Dictionary = row.get("polar_caps", {})
	_surface_mat.set_shader_parameter("cap_north_cos", sin(deg_to_rad(float(caps.get("north_start_lat_deg", 0.0)))))
	_surface_mat.set_shader_parameter("cap_south_cos", sin(deg_to_rad(float(caps.get("south_start_lat_deg", 0.0)))))

	# Round 52: load each optional map once. The old code loaded it for the
	# has_* flag and again for the texture itself.
	var detail_path := "" if low else str(row.get("detail", ""))
	var dtex := _load_texture(detail_path) if detail_path != "" else null
	_surface_mat.set_shader_parameter("has_detail", dtex != null)
	if dtex != null:
		_surface_mat.set_shader_parameter("detail_tex", dtex)
	var night_path := "" if low else str(row.get("night", ""))
	var ntex := _load_texture(night_path) if night_path != "" else null
	_surface_mat.set_shader_parameter("has_night", ntex != null)
	if ntex != null:
		_surface_mat.set_shader_parameter("night_tex", ntex)
	var ring_path := "" if low else str(row.get("ring", ""))
	_surface_mat.set_shader_parameter("ring_inner_r", float(row.get("ring_inner_r", 0.0)))
	_surface_mat.set_shader_parameter("ring_outer_r", float(row.get("ring_outer_r", 0.0)))
	_surface_mat.set_shader_parameter("ring_shadow_strength", float(row.get("ring_shadow_strength", 0.0)))
	if ring_path != "":
		var rtex := _load_texture(ring_path)
		if rtex != null:
			_surface_mat.set_shader_parameter("ring_shadow_tex", rtex)

func _to_v3(c: Variant) -> Vector3:
	var col: Color = c if c is Color else Color.WHITE
	var lin := col.srgb_to_linear()
	return Vector3(lin.r, lin.g, lin.b)

func _v3_from_color(col: Color) -> Vector3:
	var lin := col.srgb_to_linear()
	return Vector3(lin.r, lin.g, lin.b)

## absolute time in seconds; spin angle = time * row.spin_rad_s.
func set_time(u: float) -> void:
	spin_time = u
	if not _built or _spin_node == null:
		return
	var row: Dictionary = PlanetDBScript.get_row(world_id)
	_spin_node.rotation = Vector3(0.0, u * float(row.get("spin_rad_s", 0.0)), 0.0)

func set_tier(p_tier: int) -> void:
	var new_tier := clampi(int(p_tier), QualityTierScript.Tier.LOW, QualityTierScript.Tier.HIGH)
	if _built and new_tier == tier:
		return
	var keep_time := spin_time
	var keep_sun := sun_dir
	build(world_id, new_tier)
	set_time(keep_time)
	set_sun_dir(keep_sun)

func set_sun_dir(dir: Vector3) -> void:
	sun_dir = dir.normalized() if dir.length_squared() > 1e-12 else Vector3(0.0, 0.0, 1.0)
	if _surface_mat != null:
		_surface_mat.set_shader_parameter("sun_dir", sun_dir)
	if _ring_mat != null:
		_ring_mat.set_shader_parameter("sun_dir", sun_dir)
	_update_ring_frame()

func set_ring_shadow(enabled: bool) -> void:
	ring_shadow_enabled = enabled
	if _surface_mat != null:
		_surface_mat.set_shader_parameter("ring_shadow_enabled", enabled and _ring_mat != null)

func _update_ring_frame() -> void:
	if _ring_mat == null or _tilt_node == null:
		return
	var xf: Transform3D = _tilt_node.global_transform if is_inside_tree() else _tilt_node.transform
	_ring_mat.set_shader_parameter("ring_axis", xf.basis.y.normalized())
	_ring_mat.set_shader_parameter("planet_center", xf.origin)

## Round 23: hide only the globe mesh when curved ground fully covers it.
## Rings stay visible because they can extend above the horizon.
func set_globe_visible(visible_now: bool) -> void:
	if _sphere != null:
		_sphere.visible = visible_now

func get_sphere_node() -> MeshInstance3D:
	return _sphere

func get_ring_node() -> MeshInstance3D:
	return _ring

func get_surface_material() -> ShaderMaterial:
	return _surface_mat

func get_ring_material() -> ShaderMaterial:
	return _ring_mat

func get_sphere_mesh() -> SphereMesh:
	return _sphere.mesh as SphereMesh if _sphere != null else null

## Flat annulus in the local XZ plane. UV.x = radial 0..1, UV.y = around.
static func build_ring_mesh(inner_r: float, outer_r: float, segments: int = 128) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var seg := maxi(3, int(segments))
	for i in seg + 1:
		var a := TAU * float(i) / float(seg)
		var ca := cos(a)
		var sa := sin(a)
		for k in 2:
			var r := inner_r if k == 0 else outer_r
			verts.append(Vector3(ca * r, 0.0, sa * r))
			normals.append(Vector3.UP)
			uvs.append(Vector2(float(k), float(i) / float(seg)))
	for i in seg:
		var a0 := i * 2
		var b0 := a0 + 1
		var a1 := a0 + 2
		var b1 := a0 + 3
		indices.append_array(PackedInt32Array([a0, b0, a1, b0, b1, a1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
