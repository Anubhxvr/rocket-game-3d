class_name QualityTier
extends RefCounted
## Quality tiers: same game, different graphics targets.
##   HIGH     native desktop (MacBook / Forward+): full sky, 4-octave clouds + cirrus,
##            64x128 ground grid, PSSM 2 splits 2048 shadow atlas, AgX, glow, MSAA 2x,
##            GPU particles, inner plume cone + shock diamonds, radiance 256.
##   MOBILE   native phone (iPhone / Mobile renderer): 3-octave clouds, 48x96 grid,
##            PSSM 2 splits 1024 atlas, AgX, glow, GPU particles, radiance 128.
##   LOW      web phone / fastest preset: 0.70 render scale, 2-octave clouds, 32x64 grid,
##            Orthogonal 1024 shadow atlas, Filmic, no glow, CPU particles, colour
##            ambient, radiance 64, reflection cubemap disabled.
##   BALANCED web laptop preset: like LOW but 0.75 render scale and radiance 128
##            with sky reflections enabled (2-octave web clouds).
## No SSR and no volumetric fog on any tier. Only rocket, pad and tower cast shadows.

enum Tier { LOW = 0, BALANCED = 1, MOBILE = 2, HIGH = 3 }

const TIER_LABELS := { Tier.LOW: "Low", Tier.BALANCED: "Balanced", Tier.MOBILE: "Mobile", Tier.HIGH: "High" }
const RENDER_SCALE := { Tier.LOW: 0.70, Tier.BALANCED: 0.75, Tier.MOBILE: 1.0, Tier.HIGH: 1.0 }
const GRID_RINGS := { Tier.LOW: 32, Tier.BALANCED: 32, Tier.MOBILE: 48, Tier.HIGH: 64 }
const GRID_SEGMENTS := { Tier.LOW: 64, Tier.BALANCED: 64, Tier.MOBILE: 96, Tier.HIGH: 128 }
const CLOUD_OCTAVES := { Tier.LOW: 2.0, Tier.BALANCED: 2.0, Tier.MOBILE: 3.0, Tier.HIGH: 4.0 }
const RADIANCE_SIZE := { Tier.LOW: Sky.RADIANCE_SIZE_64, Tier.BALANCED: Sky.RADIANCE_SIZE_128, Tier.MOBILE: Sky.RADIANCE_SIZE_128, Tier.HIGH: Sky.RADIANCE_SIZE_256 }
const SHADOW_ATLAS := { Tier.LOW: 1024, Tier.BALANCED: 1024, Tier.MOBILE: 1024, Tier.HIGH: 2048 }
const SHADOW_MODE := {
	Tier.LOW: DirectionalLight3D.SHADOW_ORTHOGONAL,
	Tier.BALANCED: DirectionalLight3D.SHADOW_ORTHOGONAL,
	Tier.MOBILE: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
	Tier.HIGH: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
}
const SHADOW_MAX_DISTANCE := { Tier.LOW: 170.0, Tier.BALANCED: 200.0, Tier.MOBILE: 250.0, Tier.HIGH: 300.0 }

static var current_tier: int = Tier.HIGH
static var last_shadow_atlas_size: int = 2048
static var applied_count: int = 0

static func is_web() -> bool:
	return OS.has_feature("web")

static func is_mobile_platform() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("ios") or OS.has_feature("android")

static func platform_tiers() -> Array[int]:
	if is_web():
		return [Tier.LOW, Tier.BALANCED]
	if is_mobile_platform():
		return [Tier.LOW, Tier.MOBILE]
	return [Tier.LOW, Tier.HIGH]

static func option_labels() -> Array[String]:
	var out: Array[String] = []
	for tier in platform_tiers():
		match int(tier):
			Tier.LOW: out.append("Graphics: Low (fast)")
			Tier.BALANCED: out.append("Graphics: Balanced")
			Tier.MOBILE: out.append("Graphics: Mobile")
			_: out.append("Graphics: High")
	return out

static func tier_for_option(index: int) -> int:
	var tiers := platform_tiers()
	return int(tiers[clampi(index, 0, tiers.size() - 1)])

static func option_index_for_tier(tier: int) -> int:
	var tiers := platform_tiers()
	var idx := tiers.find(int(tier))
	return idx if idx >= 0 else 0

## Phone web -> LOW; laptop web -> BALANCED; native phone -> MOBILE; desktop -> HIGH.
static func resolve_default_tier(is_phone: bool) -> int:
	if is_web():
		return Tier.LOW if is_phone else Tier.BALANCED
	if is_mobile_platform():
		return Tier.MOBILE if is_phone else Tier.LOW
	return Tier.LOW if is_phone else Tier.HIGH

static func default_option_index(is_phone: bool) -> int:
	return option_index_for_tier(resolve_default_tier(is_phone))

static func tier_label(tier: int) -> String:
	return str(TIER_LABELS.get(int(tier), "High"))

static func renderer_label() -> String:
	if is_web():
		return "GL Compatibility"
	if is_mobile_platform():
		return "Mobile"
	return "Forward+"

static func is_gpu_particle_tier(tier: int = -1) -> bool:
	var t := current_tier if tier < 0 else int(tier)
	return t == Tier.HIGH or t == Tier.MOBILE

static func grid_rings(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(GRID_RINGS.get(t, 32))

static func grid_segments(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(GRID_SEGMENTS.get(t, 64))

static func cloud_octaves(tier: int = -1) -> float:
	var t := current_tier if tier < 0 else int(tier)
	return float(CLOUD_OCTAVES.get(t, 2.0))

static func shadow_atlas(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(SHADOW_ATLAS.get(t, 1024))

static func shadow_mode(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(SHADOW_MODE.get(t, DirectionalLight3D.SHADOW_ORTHOGONAL))

## Applies one tier to the live scene. main_node is the Main scene root (parent of GameManager).
static func apply(tier: int, main_node: Node, _menu_node: Node = null) -> void:
	current_tier = int(clamp(tier, Tier.LOW, Tier.HIGH))
	applied_count += 1
	if main_node == null:
		return
	var gm: Node = main_node.get_node_or_null("GameManager")
	var env_node: WorldEnvironment = main_node.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null and gm != null:
		env_node = gm.get("environment_world") as WorldEnvironment
	var sun: DirectionalLight3D = main_node.get_node_or_null("DirectionalSun") as DirectionalLight3D
	if sun == null and gm != null:
		sun = gm.get("directional_sun") as DirectionalLight3D
	var world: Node3D = main_node.get_node_or_null("World") as Node3D
	if world == null and gm != null:
		world = gm.get("world_node") as Node3D
	var cam: Camera3D = main_node.get_node_or_null("CameraController") as Camera3D
	if cam == null and gm != null:
		cam = gm.get("camera_controller") as Camera3D
	var vp: Viewport = main_node.get_viewport()

	var t := current_tier
	var web_tier := t == Tier.LOW or t == Tier.BALANCED
	var low_detail := 1.0 if t == Tier.LOW else 0.0

	# --- Viewport ---
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_2X if t == Tier.HIGH else Viewport.MSAA_DISABLED
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = float(RENDER_SCALE.get(t, 1.0))

	# --- Environment: tonemap, glow, ambient and reflections ---
	if env_node != null and env_node.environment != null:
		var env: Environment = env_node.environment
		env.tonemap_mode = Environment.TONE_MAPPER_AGX if (t == Tier.HIGH or t == Tier.MOBILE) else Environment.TONE_MAPPER_FILMIC
		env.glow_enabled = t == Tier.HIGH or t == Tier.MOBILE
		if env.glow_enabled:
			env.glow_intensity = 0.55
			env.glow_strength = 0.95
			env.glow_bloom = 0.05
			env.glow_hdr_threshold = 1.0
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
		env.fog_enabled = false
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if web_tier else Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.0 if web_tier else 0.65
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if t == Tier.LOW else Environment.REFLECTION_SOURCE_SKY
		var sky: Sky = env.sky
		if sky != null:
			sky.radiance_size = int(RADIANCE_SIZE.get(t, Sky.RADIANCE_SIZE_64))
			sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			if sky.sky_material is ShaderMaterial:
				var sm := sky.sky_material as ShaderMaterial
				sm.set_shader_parameter("low_detail", low_detail)
				sm.set_shader_parameter("cloud_octaves", cloud_octaves(t))
				sm.set_shader_parameter("cloud_cirrus", 1.0 if t == Tier.HIGH else 0.0)
				# Native tiers use the full 3D noise cloud layer; web uses a cheaper 2D fbm
				# on the same analytic sphere hit (same look, half the fragment cost).
				sm.set_shader_parameter("cloud_2d", 1.0 if web_tier else 0.0)

	# --- Curved ground grid + shader detail ---
	if world != null:
		var ground := world.get_node_or_null("LaunchSite/Terrain/Ocean")
		if ground != null:
			if ground.has_method("configure_rings"):
				ground.configure_rings(grid_rings(t), grid_segments(t))
			var gmat: ShaderMaterial = null
			if ground.has_method("get_ground_material"):
				gmat = ground.get_ground_material() as ShaderMaterial
			elif ground is MeshInstance3D:
				var mi := ground as MeshInstance3D
				if mi.material_override is ShaderMaterial:
					gmat = mi.material_override as ShaderMaterial
				elif mi.get_surface_override_material(0) is ShaderMaterial:
					gmat = mi.get_surface_override_material(0) as ShaderMaterial
			if gmat != null:
				gmat.set_shader_parameter("low_detail", low_detail)
				var level := 0.0
				if t == Tier.BALANCED:
					level = 1.0
				elif t == Tier.MOBILE:
					level = 2.0
				elif t == Tier.HIGH:
					level = 3.0
				gmat.set_shader_parameter("detail_level", level)
		var site := world.get_node_or_null("LaunchSite")
		if site != null and site.has_method("set_particle_backend"):
			site.set_particle_backend(is_gpu_particle_tier(t))

	# --- Lighting: two-split High/Mobile, orthogonal Low/Balanced; only rocket/pad/tower cast ---
	RenderingServer.directional_shadow_atlas_set_size(int(SHADOW_ATLAS.get(t, 1024)), true)
	last_shadow_atlas_size = int(SHADOW_ATLAS.get(t, 1024))
	if sun != null:
		sun.shadow_enabled = true
		sun.directional_shadow_mode = shadow_mode(t)
		sun.directional_shadow_max_distance = float(SHADOW_MAX_DISTANCE.get(t, 170.0))
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	apply_shadow_casters(main_node)

	# --- Camera: cover the curved horizon grid on every tier ---
	if cam != null:
		cam.near = 0.5
		cam.far = 600000.0

	# --- Vehicles: High-only inner cone + shock diamonds; rocket shadows ---
	for node in main_node.find_children("*", "RigidBody3D", true, false):
		if "set_high_detail_plume" in node:
			node.set_high_detail_plume(t == Tier.HIGH)

## Called by GameManager after spawning a vehicle so new rockets get the tier look.
static func configure_vehicle(body: Node) -> void:
	if body == null:
		return
	if "set_high_detail_plume" in body:
		body.set_high_detail_plume(current_tier == Tier.HIGH)

## Only rocket meshes and meshes under LaunchSite/Mount or LaunchSite/Tower cast shadows.
static func apply_shadow_casters(main_node: Node) -> void:
	if main_node == null:
		return
	for node in main_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		var caster := _is_allowed_caster(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if caster else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _is_allowed_caster(mi: MeshInstance3D) -> bool:
	if mi.name in ["ExhaustCore", "PlumeInner", "ShockDiamonds", "TowerBeacon"]:
		return false
	if mi.is_in_group("shadow_caster"):
		return true
	var path := str(mi.get_path())
	if path.contains("/LaunchSite/Mount/") or path.contains("/LaunchSite/Tower/"):
		return true
	# Rocket meshes: any MeshInstance3D whose ancestor is a vehicle RigidBody3D.
	if path.contains("ExhaustCore") or path.contains("PlumeInner") or path.contains("ShockDiamonds"):
		return false
	var ancestor := mi.get_parent()
	while ancestor != null:
		if ancestor is RigidBody3D and "vehicle_name" in ancestor:
			return true
		ancestor = ancestor.get_parent()
	return false
