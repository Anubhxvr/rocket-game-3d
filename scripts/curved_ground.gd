class_name CurvedGround
extends MeshInstance3D
## Camera-following ring-grid ground/sea mesh for the curved horizon.
## The vertex shader bends raw local VERTEX.xz by the exact sphere drop; the node
## follows the camera on XZ snapped to a 16 m grid so the near field stays dense
## and the horizon is always covered. Radius and altitude come from the active
## PlanetTheme and the vehicle altitude; no Earth-specific constants live here.

const RINGS_LOW := 32
const SEG_LOW := 64
const RINGS_MOBILE := 48
const SEG_MOBILE := 96
const RINGS_HIGH := 64
const SEG_HIGH := 128
const SNAP_STEP := 16.0
const FALLBACK_GRID_RADIUS := 1000000.0
const MAX_GRID_RADIUS := 6000000.0

var ring_count: int = RINGS_LOW
var segment_count: int = SEG_LOW
var grid_radius: float = FALLBACK_GRID_RADIUS
var planet_radius: float = 0.0
var snapped_center: Vector3 = Vector3.ZERO
var altitude_hint: float = 0.0
var _ground_mat: ShaderMaterial = null
var _built_radius: float = -1.0
var _built_rings: int = -1
var _built_segments: int = -1
var cloud_blob_enabled: bool = false
var cloud_blob_time: float = 0.0

func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = preload("res://assets/ground.gdshader")
	material_override = _ground_mat
	_ground_mat.set_shader_parameter("planet_radius", planet_radius)
	_ground_mat.set_shader_parameter("perf_lod", 0.0)
	_ground_mat.set_shader_parameter("perf_altitude_m", 0.0)
	_rebuild_mesh(grid_radius, ring_count, segment_count)

func get_ground_material() -> ShaderMaterial:
	if _ground_mat == null:
		_ground_mat = material_override as ShaderMaterial
		if _ground_mat == null:
			_ground_mat = ShaderMaterial.new()
			_ground_mat.shader = preload("res://assets/ground.gdshader")
			material_override = _ground_mat
	return _ground_mat

func get_shader_param(name: String):
	var mat := get_ground_material()
	if mat != null:
		return mat.get_shader_parameter(name)
	return null

## Round 15 Balanced Layer 3: one slow dark blob near the pad (well inside 2 km).
static func cloud_blob_offset(t: float) -> Vector2:
	return Vector2(cos(t * 0.03) * 700.0, sin(t * 0.022) * 450.0)

func set_cloud_blob_enabled(enabled: bool) -> void:
	cloud_blob_enabled = enabled
	_apply_cloud_blob()

func get_cloud_blob_center() -> Vector2:
	return cloud_blob_offset(cloud_blob_time)

func advance_cloud_blob(delta: float) -> void:
	if not cloud_blob_enabled:
		return
	cloud_blob_time += maxf(delta, 0.0)
	_apply_cloud_blob()

func _apply_cloud_blob() -> void:
	var mat := get_ground_material()
	if mat != null:
		mat.set_shader_parameter("cloud_blob_center", cloud_blob_offset(cloud_blob_time))

func configure_rings(rings: int, segments: int) -> void:
	ring_count = maxi(4, rings)
	segment_count = maxi(8, segments)
	if ring_count != _built_rings or segment_count != _built_segments:
		_rebuild_mesh(grid_radius, ring_count, segment_count)

## Called by PlanetTheme with the radius held by the theme resource.
func set_planet_radius(radius: float) -> void:
	planet_radius = maxf(0.0, radius)
	var mat := get_ground_material()
	if mat != null:
		mat.set_shader_parameter("planet_radius", planet_radius)
	var target := _target_radius_for(altitude_hint)
	if absf(target - _built_radius) > 1.0:
		grid_radius = target
		_rebuild_mesh(grid_radius, ring_count, segment_count)

func set_altitude(height: float) -> void:
	altitude_hint = maxf(0.0, height)
	# Round 23 altitude LOD input for the Intel High path (perf_lod is 0 elsewhere).
	if _ground_mat != null:
		_ground_mat.set_shader_parameter("perf_altitude_m", altitude_hint)

static func horizon_distance(radius: float, altitude: float) -> float:
	var r := maxf(radius, 0.0)
	var h := maxf(altitude, 0.0)
	return sqrt(maxf(0.0, 2.0 * r * h + h * h))

## Exact sphere drop over horizontal distance d: R - sqrt(R^2 - d^2), written in the
## numerically stable form used by the vertex shader.
static func curvature_drop(distance: float, radius: float) -> float:
	if radius <= 0.0:
		return 0.0
	var d := clampf(distance, 0.0, radius)
	var d2 := d * d
	return d2 / (radius + sqrt(maxf(radius * radius - d2, 0.0)))

static func grid_radius_for(radius: float, altitude: float) -> float:
	if radius <= 0.0:
		return FALLBACK_GRID_RADIUS
	var h := maxf(altitude, 0.0)
	var wanted := 1.25 * horizon_distance(radius, h)
	return clampf(wanted, 30000.0, minf(MAX_GRID_RADIUS, 0.92 * radius))

func _target_radius_for(altitude: float) -> float:
	if planet_radius <= 0.0:
		return FALLBACK_GRID_RADIUS
	# Tiny altitude band keeps the grid just past the horizon (>= 1.2x horizon at the
	# tested 80 km), which keeps far-ring overdraw and depth layering small.
	var band_alt := maxf(50.0, altitude * 1.03 + 10.0)
	return grid_radius_for(planet_radius, band_alt)

func update_grid(camera_pos: Vector3, altitude: float) -> void:
	altitude_hint = maxf(altitude, 0.0)
	var sx := roundf(camera_pos.x / SNAP_STEP) * SNAP_STEP
	var sz := roundf(camera_pos.z / SNAP_STEP) * SNAP_STEP
	snapped_center = Vector3(sx, 0.0, sz)
	position = snapped_center
	if planet_radius > 0.0:
		var target := _target_radius_for(altitude_hint)
		# Rebuild only on a real change (> 18%) or when a new tier sets the grid size.
		if _built_radius <= 0.0 or absf(target - _built_radius) / maxf(_built_radius, 1.0) > 0.18:
			grid_radius = target
			_rebuild_mesh(grid_radius, ring_count, segment_count)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		# Keep the far plane just past the visible grid so depth precision stays usable.
		cam.far = maxf(600000.0, grid_radius + altitude_hint * 2.5 + 200000.0)

func _process(_delta: float) -> void:
	if cloud_blob_enabled:
		cloud_blob_time += maxf(_delta, 0.0)
		_apply_cloud_blob()
	if planet_radius <= 0.0:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var cam_pos := cam.global_position
	var alt := maxf(altitude_hint, maxf(cam_pos.y, 0.0))
	update_grid(cam_pos, alt)

func _rebuild_mesh(radius: float, rings: int, segments: int) -> void:
	grid_radius = maxf(radius, 1000.0)
	_built_radius = grid_radius
	_built_rings = rings
	_built_segments = segments
	mesh = _build_ring_grid(grid_radius, rings, segments)
	set_meta("ring_count", rings)
	set_meta("segment_count", segments)
	set_meta("grid_radius", grid_radius)

## Polar ring grid with dense inner rings (linear up to ~2 km) and geometric outer
## rings to the grid edge. Vertex 0 is the centre vertex.
func _build_ring_grid(radius: float, rings: int, segments: int) -> ArrayMesh:
	var radii := PackedFloat32Array()
	radii.resize(rings + 1)
	radii[0] = 0.0
	var near_end := minf(2000.0, radius * 0.05)
	var near_rings := maxi(3, int(round(float(rings) * (0.30 if rings <= 32 else 0.36))))
	near_rings = mini(near_rings, rings - 4)
	var near_limit := maxf(radius * 0.25, near_end + 1.0)
	near_end = minf(near_end, near_limit)
	for i in range(1, rings + 1):
		if i <= near_rings:
			radii[i] = near_end * float(i) / float(near_rings)
		else:
			var k := float(i - near_rings) / float(rings - near_rings)
			radii[i] = near_end * pow(radius / near_end, k)
	radii[rings] = radius
	var verts := PackedVector3Array()
	verts.append(Vector3.ZERO)
	for i in range(1, rings + 1):
		var r := radii[i]
		for s in segments:
			var ang := TAU * float(s) / float(segments)
			verts.append(Vector3(cos(ang) * r, 0.0, sin(ang) * r))
	var indices := PackedInt32Array()
	# Centre fan to the first ring.
	for s in segments:
		var a := 1 + s
		var b := 1 + (s + 1) % segments
		indices.append(0)
		indices.append(a)
		indices.append(b)
	# Quads between rings.
	for i in range(1, rings):
		var row_a := 1 + (i - 1) * segments
		var row_b := 1 + i * segments
		for s in segments:
			var s2 := (s + 1) % segments
			var a := row_a + s
			var b := row_a + s2
			var c := row_b + s
			var d := row_b + s2
			indices.append(a)
			indices.append(c)
			indices.append(b)
			indices.append(b)
			indices.append(c)
			indices.append(d)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh_out := ArrayMesh.new()
	mesh_out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh_out
