class_name QualityTier
extends RefCounted
const FillSwitchScript = preload("res://scripts/fill_switches.gd")
## Three player quality presets: Low, Balanced, High.
##   HIGH     full look (native default on iPhone and Mac, Mobile renderer):
##            100% 3D scale, 64x128 ground grid, 4-octave clouds + cirrus,
##            PSSM 2 splits 2048 shadow atlas, AgX, glow, MSAA 2x, GPU particles,
##            inner plume cone + shock diamonds, radiance 256, sky ambient.
##   BALANCED workload preset inside the same renderer: 0.75 scale, 32x64 grid,
##            2-octave clouds, Orthogonal 1024 shadows, Filmic, no glow, CPU
##            particles, radiance 128, colour ambient, sky reflection.
##   LOW      fastest workload preset: like Balanced at 0.70 scale, radiance 64,
##            colour ambient, reflection cubemap disabled, cheap shader paths.
## No SSR and no volumetric fog on any preset. Only rocket, pad and tower cast shadows.
## "Mobile" is the renderer name on Mac and iPhone, never a quality level.

enum Tier { LOW = 0, BALANCED = 1, HIGH = 2 }

const TIER_LABELS := { Tier.LOW: "Low", Tier.BALANCED: "Balanced", Tier.HIGH: "High" }
const RENDER_SCALE := { Tier.LOW: 0.70, Tier.BALANCED: 0.75, Tier.HIGH: 1.0 }
const GRID_RINGS := { Tier.LOW: 32, Tier.BALANCED: 32, Tier.HIGH: 64 }
const GRID_SEGMENTS := { Tier.LOW: 64, Tier.BALANCED: 64, Tier.HIGH: 128 }
const CLOUD_OCTAVES := { Tier.LOW: 2.0, Tier.BALANCED: 2.0, Tier.HIGH: 4.0 }
const RADIANCE_SIZE := { Tier.LOW: Sky.RADIANCE_SIZE_64, Tier.BALANCED: Sky.RADIANCE_SIZE_128, Tier.HIGH: Sky.RADIANCE_SIZE_256 }
const SHADOW_ATLAS := { Tier.LOW: 1024, Tier.BALANCED: 1024, Tier.HIGH: 2048 }
const SHADOW_MODE := {
	Tier.LOW: DirectionalLight3D.SHADOW_ORTHOGONAL,
	Tier.BALANCED: DirectionalLight3D.SHADOW_ORTHOGONAL,
	Tier.HIGH: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
}
const SHADOW_MAX_DISTANCE := { Tier.LOW: 170.0, Tier.BALANCED: 200.0, Tier.HIGH: 300.0 }
# Round 6 visual budgets. Low = 12-seg core only, no lights, dust decal, <=300 CPU
# particles. Balanced = 16-seg core + cluster, 2 lights, 8 puffs, <=1500 GPU
# particles. High = 24-seg ribs/torus/afterburn, 2-3 lights, 24 puffs, trail/sparks/
# smoke, <=6000 GPU particles. Slow Intel Air keeps High and lowers render scale
# to 0.80 (never cuts effects).
const PLUME_SEGMENTS := { Tier.LOW: 12, Tier.BALANCED: 16, Tier.HIGH: 24 }
const PLUME_LIGHTS := { Tier.LOW: 0, Tier.BALANCED: 2, Tier.HIGH: 2 }
const MAX_PARTICLES := { Tier.LOW: 300, Tier.BALANCED: 1500, Tier.HIGH: 6000 }
const MAX_PUFFS := { Tier.LOW: 0, Tier.BALANCED: 8, Tier.HIGH: 24 }
const TRAIL_PARTICLES := { Tier.LOW: 0, Tier.BALANCED: 60, Tier.HIGH: 300 }
const DUST_PARTICLES := { Tier.LOW: 0, Tier.BALANCED: 60, Tier.HIGH: 400 }
# Round 23: slow Intel Mac High path. 3D scale 0.85 with FXAA; 2D UI stays native.
const SLOW_INTEL_RENDER_SCALE := 0.85
const INTEL_MSAA_RADIANCE := Sky.RADIANCE_SIZE_128
const ADAPTIVE_SCALES := [0.85, 0.78, 0.72]
const ADAPTIVE_LOW_FPS := 10.0
const ADAPTIVE_SAMPLE_S := 1.0
const ADAPTIVE_HOLD_SAMPLES := 4
const PROBE_FLAG := "--probe=1"

static var current_tier: int = Tier.HIGH
static var last_shadow_atlas_size: int = 2048
static var applied_count: int = 0
static var _renderer_logged: bool = false
static var slow_intel_mode: bool = false
# Tools only (round 36 Mac gate): force stock High for measurement on an Intel Mac.
# Default false. Never written by settings, saves or any screen. The gate clears it.
static var force_full_gpu_path_for_tools: bool = false
static var probe_mode: bool = false
static var adaptive_scale_index: int = 0
static var adaptive_sample_accum: float = 0.0
static var adaptive_low_samples: int = 0

static func is_web() -> bool:
	return OS.has_feature("web")

static func is_mobile_platform() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("ios") or OS.has_feature("android")

## Pure GPU gate. Only Intel graphics on macOS uses the reduced High path.
## iPhone, Apple silicon, Windows and web always keep the full High look.
static func gpu_path_for(platform: String, vendor: String, adapter_name: String, web: bool = false) -> String:
	if web or platform.to_lower() != "macos":
		return "full"
	var v := vendor.to_lower()
	var n := adapter_name.to_lower()
	if v.contains("intel") or v.contains("0x8086") or n.contains("intel"):
		return "intel"
	return "full"

static func detect_gpu_path() -> String:
	if force_full_gpu_path_for_tools:
		return "full"
	if is_web() or OS.get_name() != "macOS":
		return "full"
	return gpu_path_for(OS.get_name(), RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(), false)

static func is_intel_macos_gpu() -> bool:
	return detect_gpu_path() == "intel"

## Pure viewport settings for a tier. weak_high is true only for Intel macOS High.
static func viewport_perf_for(tier: int, weak_high: bool) -> Dictionary:
	var t := int(tier)
	if t == Tier.HIGH and weak_high:
		return {
			"msaa": Viewport.MSAA_DISABLED,
			"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA,
			"render_scale": SLOW_INTEL_RENDER_SCALE,
			"radiance": INTEL_MSAA_RADIANCE,
		}
	return {
		"msaa": Viewport.MSAA_2X if t == Tier.HIGH else Viewport.MSAA_DISABLED,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
		"render_scale": float(RENDER_SCALE.get(t, 1.0)),
		"radiance": int(RADIANCE_SIZE.get(t, Sky.RADIANCE_SIZE_64)),
	}

## Pure adaptive step rule: down only after 4 consecutive low FPS samples.
static func next_adaptive_index(index: int, consecutive_low_samples: int) -> int:
	var i := clampi(int(index), 0, ADAPTIVE_SCALES.size() - 1)
	if int(consecutive_low_samples) >= ADAPTIVE_HOLD_SAMPLES and i < ADAPTIVE_SCALES.size() - 1:
		return i + 1
	return i

## Probe flag parser. Normal gameplay has no probe flag and never starts a probe.
static func probe_requested(args: PackedStringArray) -> bool:
	for arg in args:
		if str(arg) == PROBE_FLAG or str(arg).begins_with(PROBE_FLAG + ","):
			return true
	return false

static func is_probe_requested() -> bool:
	return probe_requested(OS.get_cmdline_args()) or probe_requested(OS.get_cmdline_user_args())

## Web lists Low and Balanced only; native iPhone and Mac list Low, Balanced, High.
static func platform_tiers() -> Array[int]:
	if is_web():
		return [Tier.LOW, Tier.BALANCED]
	return [Tier.LOW, Tier.BALANCED, Tier.HIGH]

static func option_labels() -> Array[String]:
	var out: Array[String] = []
	for tier in platform_tiers():
		out.append("Graphics: " + tier_label(tier))
	return out

static func tier_for_option(index: int) -> int:
	var tiers := platform_tiers()
	return int(tiers[clampi(index, 0, tiers.size() - 1)])

static func option_index_for_tier(tier: int) -> int:
	var tiers := platform_tiers()
	var idx := tiers.find(int(tier))
	return idx if idx >= 0 else 0

## Web -> Low; native iPhone and Mac -> High. is_phone is kept for callers.
static func resolve_default_tier(_is_phone: bool = false) -> int:
	if is_web():
		return Tier.LOW
	return Tier.HIGH

## Round 23: reset the down-only adaptive scale at the start of each flight.
static func begin_flight(main_node: Node) -> void:
	adaptive_scale_index = 0
	adaptive_sample_accum = 0.0
	adaptive_low_samples = 0
	if main_node == null or not slow_intel_mode:
		return
	var vp: Viewport = main_node.get_viewport()
	if vp != null:
		vp.scaling_3d_scale = float(ADAPTIVE_SCALES[0])

## Sampling runs from GameManager._process. It only steps down and never in probe mode.
static func tick_adaptive(delta: float, main_node: Node) -> int:
	if not slow_intel_mode or probe_mode or delta <= 0.0:
		return adaptive_scale_index
	adaptive_sample_accum += delta
	if adaptive_sample_accum < ADAPTIVE_SAMPLE_S:
		return adaptive_scale_index
	adaptive_sample_accum = 0.0
	if Engine.get_frames_per_second() < ADAPTIVE_LOW_FPS:
		adaptive_low_samples += 1
	else:
		adaptive_low_samples = 0
	var next := next_adaptive_index(adaptive_scale_index, adaptive_low_samples)
	if next != adaptive_scale_index:
		adaptive_scale_index = next
		adaptive_low_samples = 0
		if main_node != null:
			var vp: Viewport = main_node.get_viewport()
			if vp != null:
				vp.scaling_3d_scale = float(ADAPTIVE_SCALES[adaptive_scale_index])
	return adaptive_scale_index

static func default_option_index(is_phone: bool) -> int:
	return option_index_for_tier(resolve_default_tier(is_phone))

static func tier_label(tier: int) -> String:
	return str(TIER_LABELS.get(int(tier), "High"))

## "Mobile" is the renderer on Mac and iPhone; web uses GL Compatibility.
static func renderer_label() -> String:
	if is_web():
		return "GL Compatibility"
	return "Mobile"

static func platform_tag() -> String:
	if OS.has_feature("web_ios"):
		return "web_ios"
	if OS.has_feature("web_android"):
		return "web_android"
	if OS.has_feature("web"):
		return "web"
	if OS.has_feature("ios"):
		return "ios"
	if OS.has_feature("android"):
		return "android"
	match OS.get_name():
		"macOS":
			return "macos"
		"Windows":
			return "windows"
		"Linux":
			return "linux"
		_:
			return OS.get_name().to_lower()

static func driver_label() -> String:
	if is_web():
		return "OpenGL"
	var platform := platform_tag()
	if platform in ["macos", "ios"]:
		return "Metal"
	return "Vulkan"

static func renderer_log_line_for(platform: String, driver: String) -> String:
	var web := platform.begins_with("web")
	var renderer := "GL Compatibility" if web else "Mobile"
	return "AETHER_RENDERER platform=%s renderer=%s driver=%s" % [platform, renderer, driver]

static func renderer_log_line() -> String:
	return renderer_log_line_for(platform_tag(), driver_label())

## Prints one startup line: active platform, renderer method and graphics driver.
static func log_renderer_once() -> String:
	var line := renderer_log_line()
	if _renderer_logged:
		return line
	_renderer_logged = true
	print(line)
	return line

## Round 6: Balanced and High use GPUParticles3D; Low uses CPUParticles3D.
static func is_gpu_particle_tier(tier: int = -1) -> bool:
	var t := current_tier if tier < 0 else int(tier)
	return t >= Tier.BALANCED

static func plume_segments(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(PLUME_SEGMENTS.get(t, 24))

static func plume_lights(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(PLUME_LIGHTS.get(t, 2))

static func max_particles(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(MAX_PARTICLES.get(t, 6000))

static func max_puffs(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(MAX_PUFFS.get(t, 24))

static func trail_particles(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(TRAIL_PARTICLES.get(t, 300))

static func dust_particles(tier: int = -1) -> int:
	var t := current_tier if tier < 0 else int(tier)
	return int(DUST_PARTICLES.get(t, 400))

## Slow Intel Mac Air profile: stays on High, lowers 3D render scale to 0.80 and
## turns off optional SSAO/volumetric fog (already off); never cuts effects.
static func slow_intel_profile() -> Dictionary:
	return {
		"tier": Tier.HIGH,
		"render_scale": SLOW_INTEL_RENDER_SCALE,
		"plume_tessellation": 24,
		"ssao": false,
		"volumetric_fog": false,
		"effects": "full",
		"msaa": false,
		"fxaa": true,
		"radiance": 128,
		"adaptive_scales": ADAPTIVE_SCALES.duplicate(),
	}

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

## Applies one preset to the live scene. main_node is the Main scene root (parent of GameManager).
static func apply(tier: int, main_node: Node, _menu_node: Node = null) -> void:
	current_tier = int(clamp(tier, Tier.LOW, Tier.HIGH))
	var weak_high := current_tier == Tier.HIGH and is_intel_macos_gpu()
	slow_intel_mode = weak_high
	adaptive_scale_index = 0
	adaptive_sample_accum = 0.0
	adaptive_low_samples = 0
	var perf := viewport_perf_for(current_tier, weak_high)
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

	# --- Viewport: Intel High uses FXAA + 0.85 3D scale; capable GPUs keep MSAA 2x ---
	if vp != null:
		vp.msaa_3d = int(perf.msaa)
		vp.screen_space_aa = int(perf.screen_space_aa)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = float(perf.render_scale)

	# --- Environment: tonemap, glow, ambient and reflections ---
	if env_node != null and env_node.environment != null:
		var env: Environment = env_node.environment
		# Round 6 post: ACES on every tier, glow on Balanced/High, light distance fog
		# on Balanced/High. SSR and volumetric fog stay off on every tier.
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.glow_enabled = t >= Tier.BALANCED
		if env.glow_enabled:
			env.glow_intensity = 0.55
			env.glow_strength = 0.95
			env.glow_bloom = 0.05
			env.glow_hdr_threshold = 1.0
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
		env.fog_enabled = t >= Tier.BALANCED
		if env.fog_enabled:
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.000012
			env.fog_light_color = Color(0.55, 0.68, 0.82)
			env.fog_sky_affect = 0.0
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if t == Tier.HIGH else Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_sky_contribution = 0.65 if t == Tier.HIGH else 0.0
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if t == Tier.LOW else Environment.REFLECTION_SOURCE_SKY
		var sky: Sky = env.sky
		if sky != null:
			sky.radiance_size = int(perf.radiance)
			sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			if sky.sky_material is ShaderMaterial:
				var sm := sky.sky_material as ShaderMaterial
				sm.set_shader_parameter("low_detail", low_detail)
				sm.set_shader_parameter("cloud_octaves", cloud_octaves(t))
				sm.set_shader_parameter("cloud_cirrus", 1.0 if t == Tier.HIGH else 0.0)
				# Web Compatibility presets use a cheaper 2D fbm cloud layer on the same
				# analytic sphere hit; native presets use the full 3D noise layer.
				sm.set_shader_parameter("cloud_2d", 1.0 if (web_tier and is_web()) else 0.0)

	# --- Curved ground sphere-patch grid + shader detail ---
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
				elif t == Tier.HIGH:
					level = 3.0
				gmat.set_shader_parameter("detail_level", level)
				gmat.set_shader_parameter("perf_lod", 1.0 if weak_high else 0.0)
		var site := world.get_node_or_null("LaunchSite")
		if site != null and site.has_method("set_particle_backend"):
			site.set_particle_backend(is_gpu_particle_tier(t))

	# --- Lighting: two-split High, orthogonal Balanced/Low; only rocket/pad/tower cast ---
	RenderingServer.directional_shadow_atlas_set_size(int(SHADOW_ATLAS.get(t, 1024)), true)
	last_shadow_atlas_size = int(SHADOW_ATLAS.get(t, 1024))
	if sun != null:
		sun.shadow_enabled = true
		sun.directional_shadow_mode = shadow_mode(t)
		sun.directional_shadow_max_distance = float(SHADOW_MAX_DISTANCE.get(t, 170.0))
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	apply_shadow_casters(main_node)

	# --- Camera: cover the curved horizon grid on every preset ---
	if cam != null:
		cam.near = 0.5
		cam.far = 600000.0

	# --- Round 15 cloud layers: shell count, cirrus mode, L3 shadow ---
	var cloud_node: Node = main_node.get_node_or_null("CloudSystem")
	if cloud_node == null and gm != null:
		cloud_node = gm.get("cloud_system") as Node
	if cloud_node != null and cloud_node.has_method("set_weak_gpu"):
		cloud_node.set_weak_gpu(weak_high)
	if cloud_node != null and cloud_node.has_method("set_tier"):
		cloud_node.set_tier(t)

	# --- Round 16b flight globe: High/Balanced only; Low frees it ---
	if gm != null and gm.has_method("apply_planet_visual_tier"):
		gm.apply_planet_visual_tier(t)

	# --- Vehicles: tier-specific plume detail, lights, particles and effects ---
	for node in main_node.find_children("*", "RigidBody3D", true, false):
		node.set_meta("perf_weak_gpu", weak_high)
		if "set_visual_tier" in node:
			node.set_visual_tier(t)
		elif "set_high_detail_plume" in node:
			node.set_high_detail_plume(t == Tier.HIGH)
	FillSwitchScript.apply_overrides(main_node, false)

## Called by GameManager after spawning a vehicle so new rockets get the preset look.
static func configure_vehicle(body: Node) -> void:
	if body == null:
		return
	body.set_meta("perf_weak_gpu", slow_intel_mode)
	if "set_visual_tier" in body:
		body.set_visual_tier(current_tier)
	elif "set_high_detail_plume" in body:
		body.set_high_detail_plume(current_tier == Tier.HIGH)

## Slow Intel Air mitigation: keep High and all effects, lower 3D render scale to
## 0.80 and use 16-segment plumes. Never auto-cuts High.
static func apply_slow_intel_mitigation(main_node: Node) -> Dictionary:
	var profile := slow_intel_profile()
	slow_intel_mode = true
	current_tier = Tier.HIGH
	adaptive_scale_index = 0
	adaptive_sample_accum = 0.0
	adaptive_low_samples = 0
	if main_node != null:
		var vp: Viewport = main_node.get_viewport()
		if vp != null:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.scaling_3d_scale = float(profile["render_scale"])
		for node in main_node.find_children("*", "RigidBody3D", true, false):
			node.set_meta("perf_weak_gpu", true)
			if "set_visual_tier" in node:
				node.set_visual_tier(Tier.HIGH)
			if "set_plume_tessellation" in node:
				node.set_plume_tessellation(int(profile["plume_tessellation"]))
	return profile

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
	if mi.is_in_group("no_shadow"):
		return false
	if mi.name in ["ExhaustCore", "PlumeInner", "ShockDiamonds", "TowerBeacon"]:
		return false
	var n := str(mi.name)
	for prefix in ["Core", "Afterburn", "Diamonds", "Glow", "ClusterPlume", "GroundFan", "PlasmaShell", "Reentry", "LandingDust", "DustFan", "DustRing", "DustDecal", "StagingVent", "MaxQCollar", "MaxQPuffs", "LoxMist", "Frost", "PadGroundFan"]:
		if n.begins_with(prefix):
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
