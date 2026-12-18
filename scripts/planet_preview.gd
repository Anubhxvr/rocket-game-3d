class_name PlanetPreview
extends Node
## Round 16b part 2 shared map planet preview. One 256x256 SubViewport is
## created lazily on High/Balanced and reused for every world. Updates use
## UPDATE_ONCE with a rate gate: <= 20 Hz High, <= 15 Hz Balanced. Low creates
## no viewport and no planet; the map draws the portrait atlas instead.

const PlanetDBScript = preload("res://scripts/planet_db.gd")
const PlanetVisualScript = preload("res://scripts/planet_visual.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")

const VIEW_SIZE := 256
const MAX_HZ := {
	QualityTierScript.Tier.HIGH: 20.0,
	QualityTierScript.Tier.BALANCED: 15.0,
	QualityTierScript.Tier.LOW: 0.0,
}
const CAMERA_FOV_DEG := 32.0
const CAMERA_DIR := Vector3(0.35, 0.28, 0.90)
const PREVIEW_SUN_DIR := Vector3(-0.42, 0.34, 0.84)
const NO_RING_FIT := 1.14

var world_id: String = ""
var tier: int = QualityTier.Tier.HIGH
var updates: int = 0
var render_time: float = 0.0
var camera_distance: float = 0.0
var fit_radius: float = 0.0
var _viewport: SubViewport = null
var _world: Node3D = null
var _camera: Camera3D = null
var _planet = null
var _accum: float = 0.0
var _configured_world: String = ""
var _configured_tier: int = -1

func _init() -> void:
	set_process(false)

## Creates the single shared viewport. Called only for High/Balanced.
func _ensure_viewport() -> void:
	if _viewport != null and is_instance_valid(_viewport):
		return
	_viewport = SubViewport.new()
	_viewport.name = "PlanetPreviewViewport"
	_viewport.size = Vector2i(VIEW_SIZE, VIEW_SIZE)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.use_taa = false
	add_child(_viewport)
	_world = Node3D.new()
	_world.name = "PreviewWorld"
	_viewport.add_child(_world)
	_camera = Camera3D.new()
	_camera.name = "PreviewCamera"
	_camera.fov = CAMERA_FOV_DEG
	_camera.near = 0.05
	_camera.far = 40.0
	_camera.current = true
	_viewport.add_child(_camera)

func configure(p_world_id: String, p_tier: int) -> void:
	var n_tier := clampi(int(p_tier), QualityTierScript.Tier.LOW, QualityTierScript.Tier.HIGH)
	if n_tier == QualityTierScript.Tier.LOW:
		_drop_3d()
		tier = n_tier
		return
	var n_world := p_world_id if PlanetDBScript.has_world(p_world_id) else "earth"
	if n_world == _configured_world and n_tier == _configured_tier and _planet != null and _viewport != null:
		world_id = n_world
		tier = n_tier
		return
	_ensure_viewport()
	_clear_planet()
	world_id = n_world
	tier = n_tier
	_planet = PlanetVisualScript.new()
	_planet.name = "PreviewPlanet"
	_world.add_child(_planet)
	_planet.build(world_id, tier)
	var radius := maxf(float(_planet.planet_radius), 1.0)
	_planet.scale = Vector3.ONE / radius
	_planet.position = Vector3.ZERO
	_planet.set_sun_dir(PREVIEW_SUN_DIR)
	_planet.set_ring_shadow(true)
	_planet.set_time(0.0)
	var row: Dictionary = PlanetDBScript.get_row(world_id)
	fit_radius = NO_RING_FIT
	if str(row.get("ring", "")) != "" and tier != QualityTierScript.Tier.LOW:
		fit_radius = maxf(fit_radius, float(row.get("ring_outer_r", 1.0)) * 1.06)
	var half := deg_to_rad(CAMERA_FOV_DEG) * 0.5
	camera_distance = (fit_radius / sin(half)) * 1.03
	var dir := CAMERA_DIR.normalized()
	_camera.position = dir * camera_distance
	_camera.look_at_from_position(_camera.position, Vector3.ZERO, Vector3.UP)
	_accum = 0.0
	updates = 0
	render_time = 0.0
	_configured_world = n_world
	_configured_tier = n_tier

func _clear_planet() -> void:
	if _planet != null and is_instance_valid(_planet):
		_planet.free()
	_planet = null

func _drop_3d() -> void:
	_clear_planet()
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_configured_world = ""
	_configured_tier = -1
	world_id = ""
	_accum = 0.0
	fit_radius = 0.0
	camera_distance = 0.0

## Free the shared viewport on Low so no 3D preview exists there.
func drop() -> void:
	_clear_planet()
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.free()
	_viewport = null
	_world = null
	_camera = null
	_configured_world = ""
	_configured_tier = -1
	world_id = ""
	_accum = 0.0
	fit_radius = 0.0
	camera_distance = 0.0

func has_3d() -> bool:
	return _viewport != null and is_instance_valid(_viewport) and _planet != null and tier != QualityTierScript.Tier.LOW

func max_hz() -> float:
	return float(MAX_HZ.get(tier, 0.0))

## Rate-gated render. Returns true when UPDATE_ONCE was requested this call.
func tick(delta: float, is_active: bool) -> bool:
	if tier == QualityTierScript.Tier.LOW or not has_3d():
		if _viewport != null and is_instance_valid(_viewport):
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return false
	if not is_active:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_accum = 0.0
		return false
	var hz := max_hz()
	if hz <= 0.0:
		return false
	var step := 1.0 / hz
	_accum += maxf(delta, 0.0)
	if _accum + 0.000001 < step:
		return false
	_accum = fmod(_accum, step)
	render_time += delta
	if _planet != null:
		_planet.set_time(render_time)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	updates += 1
	return true

func get_texture() -> Texture2D:
	if not has_3d():
		return null
	return _viewport.get_texture()

func get_viewport_node() -> SubViewport:
	return _viewport

func get_planet_visual():
	return _planet

func get_camera() -> Camera3D:
	return _camera

## True when the whole globe and ring fit inside the camera vertical FOV.
func ring_fits_in_view() -> bool:
	if camera_distance <= fit_radius or fit_radius <= 0.0:
		return false
	var half := deg_to_rad(CAMERA_FOV_DEG) * 0.5
	return asin(clampf(fit_radius / camera_distance, -1.0, 1.0)) <= half * 0.98
