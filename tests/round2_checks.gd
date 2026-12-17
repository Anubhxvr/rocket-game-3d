extends SceneTree

static func _b(v) -> bool:
	return true if v else false

## Round 2 checks: Aether Space Program naming, curved-horizon formula and grid
## radius, sky shader contracts (Compatibility-safe source, altitude uniform, sun
## sign, 0.5 deg disc, density-based stars, airless rules), 9 planet themes, tier
## contracts (Low / Balanced / High), shadow casters, no SSR/fog, and
## launch smoke backends. Run headless (also run once with
## --rendering-method gl_compatibility to prove shader compilation there).

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func near(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps

func star_vis(density: float, star_surface: float) -> float:
	return maxf(star_surface, 1.0 - smoothstep(0.00006, 0.0007, density))

func strip_comments(code: String) -> String:
	var out := ""
	for line in code.split("\n"):
		var idx := line.find("//")
		out += (line.substr(0, idx) if idx >= 0 else line) + "\n"
	return out

func is_allowed_caster(mi: MeshInstance3D) -> bool:
	if mi.name in ["ExhaustCore", "PlumeInner", "ShockDiamonds", "TowerBeacon"]:
		return false
	if mi.is_in_group("shadow_caster"):
		return true
	var path := str(mi.get_path())
	if path.contains("/LaunchSite/Mount/") or path.contains("/LaunchSite/Tower/"):
		return true
	var ancestor := mi.get_parent()
	while ancestor != null:
		if ancestor is RigidBody3D and "vehicle_name" in ancestor:
			return true
		ancestor = ancestor.get_parent()
	return false

func run() -> void:
	preload("res://scripts/save_store.gd").delete_file()
	# --- Naming and renderer configuration ---
	check(str(ProjectSettings.get_setting("application/config/name")) == "Aether Space Program", "Project/window title must be Aether Space Program")
	check(_b(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)), "use_custom_user_dir must be on so saves survive the game name")
	check(str(ProjectSettings.get_setting("application/config/custom_user_dir_name", "")) == "AetherSpaceProgram", "custom_user_dir_name must be AetherSpaceProgram")
	check(str(ProjectSettings.get_setting("application/config/icon", "")) == "res://icon.png", "App icon must be the 1024x1024 PNG")
	check(str(ProjectSettings.get_setting("application/config/macos_native_icon", "")) == "res://icon.icns", "macOS native icon must be res://icon.icns")
	check(FileAccess.file_exists("res://icon.png") and FileAccess.file_exists("res://icon.icns"), "icon.png / icon.icns missing")
	var icon_img := Image.new()
	if icon_img.load("res://icon.png") == OK:
		check(icon_img.get_width() == 1024 and icon_img.get_height() == 1024, "icon.png must be 1024x1024")
	var icns_bytes := FileAccess.get_file_as_bytes("res://icon.icns")
	check(icns_bytes.size() > 8 and icns_bytes.slice(0, 4).get_string_from_ascii() == "icns", "icon.icns header invalid")
	check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "mobile", "Base renderer must be Mobile (Mac and iPhone High)")
	var project_text := FileAccess.get_file_as_string("res://project.godot")
	check(not project_text.contains("rendering_method.mobile"), "rendering_method.mobile override must be deleted")
	check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.web")) == "gl_compatibility", "Web renderer must be GL Compatibility")
	var features = ProjectSettings.get_setting("application/config/features", PackedStringArray())
	check(str(features).contains("Mobile") and not str(features).contains("GL Compatibility"), "config/features must say Mobile, not GL Compatibility: " + str(features))
	check(QualityTier.renderer_label() == "Mobile", "Native renderer label must be Mobile, got " + QualityTier.renderer_label())
	check(QualityTier.platform_tiers() == [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH], "Native platform tiers must be Low/Balanced/High")
	check(QualityTier.option_labels().size() == 3 and QualityTier.option_labels()[2] == "Graphics: High", "Native option labels wrong: " + str(QualityTier.option_labels()))
	check(QualityTier.resolve_default_tier(true) == QualityTier.Tier.HIGH and QualityTier.resolve_default_tier(false) == QualityTier.Tier.HIGH, "Native default quality must be High")
	check(QualityTier.default_option_index(false) == 2, "Native default option must be High (2)")
	check(QualityTier.renderer_log_line_for("web_ios", "OpenGL") == "AETHER_RENDERER platform=web_ios renderer=GL Compatibility driver=OpenGL", "web_ios renderer log line wrong")
	check(QualityTier.renderer_log_line_for("macos", "Metal") == "AETHER_RENDERER platform=macos renderer=Mobile driver=Metal", "macOS renderer log line wrong")
	check(QualityTier.renderer_log_line_for("ios", "Metal") == "AETHER_RENDERER platform=ios renderer=Mobile driver=Metal", "iOS renderer log line wrong")
	check(QualityTier.renderer_log_line_for("linux", "Vulkan") == "AETHER_RENDERER platform=linux renderer=Mobile driver=Vulkan", "Desktop renderer log line wrong")
	check(QualityTier.renderer_log_line() == "AETHER_RENDERER platform=%s renderer=Mobile driver=Vulkan" % QualityTier.platform_tag(), "Live renderer log line wrong: " + QualityTier.renderer_log_line())

	# --- Shader source contracts ---
	var sky_shader: Shader = load("res://assets/atmosphere.gdshader")
	var ground_shader: Shader = load("res://assets/ground.gdshader")
	check(sky_shader != null and sky_shader.code != "", "Sky shader failed to load")
	check(ground_shader != null and ground_shader.code != "", "Ground shader failed to load")
	var sky_code := strip_comments(sky_shader.code)
	var ground_code := strip_comments(ground_shader.code)
	check(sky_code.contains("shader_type sky"), "Sky shader type wrong")
	check(sky_code.contains("uniform float altitude"), "Sky shader must use the altitude uniform")
	check(not sky_code.contains("POSITION"), "Sky shader must not use POSITION.y")
	check(sky_code.contains("exp(-h / H)") and sky_code.contains("surface_density") and sky_code.contains("scale_height"), "Sky must compute physics density exp(-h/H) from theme values")
	check(sky_code.contains("dot(dir, sun_dir)") or sky_code.contains("dot(EYEDIR"), "Sky sun dot missing")
	check(sky_code.contains("LIGHT0_DIRECTION") and not sky_code.contains("-LIGHT0_DIRECTION") and not sky_code.contains("- LIGHT0_DIRECTION"), "Sky sun must use positive LIGHT0_DIRECTION (sun sign)")
	check(sky_code.contains("0.99999048") and sky_code.contains("0.99999159"), "Sky sun disc 0.5 degree angular radius constants missing")
	var disc_deg := rad_to_deg(2.0 * acos(0.99999048))
	check(absf(disc_deg - 0.5) < 0.02, "Sun disc diameter constant is not 0.5 deg: %.4f" % disc_deg)
	check(sky_code.contains("star_surface") and sky_code.contains("star_vis"), "Sky stars contract missing")
	check(sky_code.contains("cloud_octaves") and sky_code.contains("cloud_cirrus") and sky_code.contains("intersect_shell"), "Sky cloud layer contract missing")
	check(sky_code.contains("low_detail"), "Sky low_detail branch missing")
	check(sky_code.contains("haze_color") and sky_code.contains("rim_color") and sky_code.contains("sunset_color"), "Sky haze/limb/sunset colours missing")
	for line in sky_code.split("\n"):
		check(not line.contains(" and "), "Sky shader uses 'and' instead of '&&': " + line)

	check(ground_code.contains("shader_type spatial"), "Ground shader type wrong")
	check(not ground_code.contains("world_vertex_coords"), "Ground shader must not use world_vertex_coords")
	check(ground_code.contains("VERTEX.xz"), "Ground curvature must use raw local coords VERTEX.xz")
	check(ground_code.contains("d2 / (R + root)") or ground_code.contains("d2 / (R + sqrt"), "Ground exact sphere drop formula missing")
	check(ground_code.contains("planet_radius"), "Ground shader must use the theme planet_radius uniform")
	check(not ground_code.contains("6371000"), "Ground shader must not hardcode Earth radius")
	check(ground_code.contains("coast_x") and ground_code.contains("foam") and ground_code.contains("fresnel") and ground_code.contains("0.02"), "Ground sea/coast/foam/fresnel F0 contract missing")
	check(ground_code.contains("sun_dir") and ground_code.contains("glint"), "Ground sun glint contract missing")
	check(ground_code.contains("airless") and ground_code.contains("is_gas_giant") and ground_code.contains("has_ocean"), "Ground world-type branches missing")
	check(ground_code.contains("cloud_amount") and ground_code.contains("cloud_height") and ground_code.contains("cloud_fbm"), "Ground cloud overlay contract missing")
	check(ground_code.contains("low_detail") and ground_code.contains("detail_level"), "Ground detail uniforms missing")

	# --- Theme resources and physics consistency ---
	PlanetTheme.clear_cache()
	var themes: Dictionary = PlanetTheme.load_all()
	check(themes.size() == 9, "Expected 9 PlanetTheme resources, got %d" % themes.size())
	for id in themes.keys():
		var th := themes[id] as PlanetTheme
		var planet: Dictionary = PlanetCatalog.get_planet(str(id))
		check(th != null and near(th.radius_m, float(planet.get("radius_m")), 0.001), "Theme radius mismatch vs physics: " + str(id))
		check(near(th.scale_height, float(planet.get("scale_height")), 0.001), "Theme scale height mismatch: " + str(id))
		check(near(th.atmosphere_top, float(planet.get("atmosphere_top")), 0.001), "Theme atmosphere top mismatch: " + str(id))
		check(near(th.surface_gravity, float(planet.get("surface_gravity")), 0.0001), "Theme gravity mismatch: " + str(id))
		check(near(th.surface_density, float(planet.get("surface_density")), 0.0000001), "Theme density mismatch: " + str(id))
		# Grid radius covers at least 1.2x the horizon at 80 km for every world.
		var h80 := CurvedGround.horizon_distance(th.radius_m, 80000.0)
		var gr := CurvedGround.grid_radius_for(th.radius_m, 80000.0)
		check(gr >= 1.2 * h80 - 1.0, "Grid radius %.0f below 1.2x horizon %.0f for %s" % [gr, 1.2 * h80, str(id)])
		# Sun elevation is always 25-35 degrees up and the sun sits in the sky.
		var sdir := PlanetTheme.sun_direction(th)
		check(th.sun_elevation_deg >= 25.0 and th.sun_elevation_deg <= 35.0 and sdir.y > 0.4, "Sun elevation rule broken: " + str(id))
	# Airless rules and stars.
	for air_id in ["mercury", "moon"]:
		var at := themes[air_id] as PlanetTheme
		check(at.airless and at.star_always and at.surface_density == 0.0, air_id + ": airless flags")
		check(at.cloud_amount == 0.0 and not at.has_clouds and not at.has_ocean, air_id + ": airless has no clouds or sea")
		check(near(star_vis(at.surface_density, 1.0), 1.0), air_id + ": airless must show stars at the surface")
	var earth := themes["earth"] as PlanetTheme
	var dens_5 := earth.surface_density * exp(-5000.0 / earth.scale_height)
	var dens_30 := earth.surface_density * exp(-30000.0 / earth.scale_height)
	var dens_70 := earth.surface_density * exp(-70000.0 / earth.scale_height)
	var dens_80 := earth.surface_density * exp(-80000.0 / earth.scale_height)
	check(star_vis(dens_5, 0.0) < 0.01 and star_vis(dens_30, 0.0) < 0.01, "Earth stars should not show at 5/30 km")
	check(star_vis(dens_80, 0.0) > 0.9, "Earth stars should show at 80 km: %.2f" % star_vis(dens_80, 0.0))
	check(star_vis(dens_70, 0.0) > 0.25, "Earth stars should begin by about 70 km: %.2f" % star_vis(dens_70, 0.0))
	for gas_id in ["jupiter", "saturn", "uranus", "neptune"]:
		var gt := themes[gas_id] as PlanetTheme
		check(gt.is_gas_giant and not gt.has_ocean and gt.has_clouds, gas_id + ": gas giant cloud-top rules")

	# --- Horizon formula math ---
	for r_pair in [[6371000.0, 0.0], [6371000.0, 80000.0], [1737400.0, 30000.0], [69911000.0, 20000.0]]:
		var R: float = r_pair[0]
		for d in [0.0, 10000.0, 100000.0, 500000.0, 1000000.0]:
			var dd: float = minf(float(d), R * 0.5)
			var exact := R - sqrt(R * R - dd * dd)
			var got := CurvedGround.curvature_drop(dd, R)
			check(absf(got - exact) <= maxf(0.01, absf(exact) * 1e-5), "Curvature drop mismatch at d=%.0f R=%.0f: %.4f vs %.4f" % [dd, R, got, exact])
	var earth_h80 := CurvedGround.horizon_distance(earth.radius_m, 80000.0)
	check(absf(earth_h80 - 1012900.0) < 2000.0, "Earth horizon at 80 km unexpected: %.0f" % earth_h80)
	var earth_grid80 := CurvedGround.grid_radius_for(earth.radius_m, 80000.0)
	check(earth_grid80 >= 1.2 * earth_h80, "Earth grid radius at 80 km below 1.2x horizon")
	print("ROUND2_HORIZON horizon_80km=%.0f grid_radius_80km=%.0f ratio=%.2f drop_500km=%.1f" % [earth_h80, earth_grid80, earth_grid80 / earth_h80, CurvedGround.curvature_drop(500000.0, earth.radius_m)])

	# --- Live scene checks ---
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await process_frame
	await physics_frame
	var gm: GameManager = main.get_node("GameManager")
	var menu: MenuController = main.get_node("UI/Menu")
	var env: Environment = gm.environment_world.environment
	var sun: DirectionalLight3D = gm.directional_sun
	var world: Node3D = gm.world_node
	var ground := world.get_node_or_null("LaunchSite/Terrain/Ocean") as CurvedGround
	var sky_mat := env.sky.sky_material as ShaderMaterial
	var ground_mat := ground.get_ground_material()
	check(ground != null and sky_mat != null and ground_mat != null, "Render nodes missing")

	# Title label and window title.
	var title_lbl := menu.get_node_or_null("TitleScreen/Panel/VBox/Title") as Label
	check(title_lbl != null and title_lbl.text == "AETHER SPACE PROGRAM", "Title screen must show AETHER SPACE PROGRAM")

	# Sun sign: light +Z, ground sun_dir, and sky source all agree; sun is 30 deg up over the sea.
	var sun_z := sun.global_transform.basis.z.normalized()
	var theme_dir := PlanetTheme.sun_direction(earth)
	check(sun_z.dot(theme_dir) > 0.9999, "Sun light +Z must equal the theme sun direction")
	check(sun_z.y > 0.45 and sun_z.x > 0.4 and sun_z.z < 0.0, "Earth sun must be about 30 deg up over the sea (+X, ahead of -Z views)")
	var gsun := ground_mat.get_shader_parameter("sun_dir") as Vector3
	check(gsun != null and gsun.dot(sun_z) > 0.9999, "Ground sun_dir must match the sun light (+Z), not its negative")
	check(gsun != null and gsun.y > 0.4, "Ground sun_dir must point above the horizon")
	check(near(float(ground_mat.get_shader_parameter("planet_radius")), earth.radius_m, 0.5), "Ground planet_radius not from theme")
	check(near(float(sky_mat.get_shader_parameter("planet_radius")), earth.radius_m, 0.5), "Sky planet_radius not from theme")

	# Live grid coverage at 80 km and snapping.
	ground.update_grid(Vector3(123.4, 80000.0, -77.7), 80000.0)
	check(ground.grid_radius >= 1.2 * CurvedGround.horizon_distance(earth.radius_m, 80000.0), "Live grid radius below 1.2x horizon at 80 km")
	check(near(fmod(absf(ground.snapped_center.x), CurvedGround.SNAP_STEP), 0.0, 0.001) and near(fmod(absf(ground.snapped_center.z), CurvedGround.SNAP_STEP), 0.0, 0.001), "Grid centre is not snapped")
	check(ground.position.x == ground.snapped_center.x and ground.position.z == ground.snapped_center.z, "Grid node does not follow the snapped centre")
	check(ground.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Ground/sea must cast no shadows")
	# Live theme: Moon airless stars, Earth restore.
	PlanetTheme.apply(PlanetCatalog.get_planet("moon"), world, gm.environment_world, sun)
	check(near(float(sky_mat.get_shader_parameter("star_surface")), 1.0), "Moon airless stars not active in live sky")
	check(near(float(ground_mat.get_shader_parameter("airless")), 1.0), "Moon airless ground not active")
	PlanetTheme.apply(PlanetCatalog.get_planet("earth"), world, gm.environment_world, sun)
	check(near(float(sky_mat.get_shader_parameter("cloud_amount")), 1.0), "Earth clouds not restored")

	# Shadow casters: only rocket, pad and tower.
	var caster_count := 0
	var bad_casters: Array[String] = []
	for node in main.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			caster_count += 1
			if not is_allowed_caster(mi):
				bad_casters.append(str(mi.get_path()))
	check(caster_count > 0, "No shadow casters found")
	check(bad_casters.is_empty(), "Only rocket/pad/tower may cast shadows, found: " + str(bad_casters))
	var ground_caster := false
	var platform_caster := false
	for node in main.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and str(mi.get_path()).contains("/LaunchSite/Terrain/Ocean"):
			ground_caster = true
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and str(mi.get_path()).contains("/Platform"):
			platform_caster = true
	check(not ground_caster, "Curved ground/sea casts shadows")
	check(not platform_caster, "Platforms cast shadows")
	print("ROUND2_COUNTS casters=%d bad_casters=%d ground_rings=%dx%d" % [caster_count, bad_casters.size(), ground.ring_count, ground.segment_count])

	# --- All three presets on the live scene (Low / Balanced / High) ---
	for tier in [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH]:
		menu._set_tier(tier)
		await process_frame
		check(QualityTier.current_tier == tier, "Tier not applied: " + str(tier))
		check(ground.ring_count == QualityTier.grid_rings(tier) and ground.segment_count == QualityTier.grid_segments(tier), "Grid size wrong for tier " + str(tier))
		check(is_equal_approx(float(sky_mat.get_shader_parameter("cloud_octaves")), QualityTier.cloud_octaves(tier)), "Cloud octaves wrong for tier " + str(tier))
		check(near(float(sky_mat.get_shader_parameter("cloud_cirrus")), 1.0 if tier == QualityTier.Tier.HIGH else 0.0), "Cirrus must be High only")
		check(near(float(ground_mat.get_shader_parameter("low_detail")), 1.0 if tier == QualityTier.Tier.LOW else 0.0), "Ground low_detail wrong for tier " + str(tier))
		check(not env.ssr_enabled and not env.volumetric_fog_enabled, "SSR/volumetric fog must stay off on every tier")
		var site := gm.launch_site
		var gpu_expected: bool = tier >= QualityTier.Tier.BALANCED
		check(site.using_gpu_particles == gpu_expected, "Launch particle backend wrong for tier " + str(tier))
		var pad_em := site.get_pad_emitter()
		var dust_em := site.get_dust_emitter()
		if gpu_expected:
			check(pad_em is GPUParticles3D and dust_em is GPUParticles3D, "Balanced/High must use GPUParticles3D pad steam + exhaust dust")
		else:
			check(pad_em is CPUParticles3D and dust_em is CPUParticles3D, "Low must use CPUParticles3D pad steam + exhaust dust")
		var stack := gm.current_stack
		check(stack != null and stack.plume_high_detail == (tier == QualityTier.Tier.HIGH), "Plume inner/shock High-only flag wrong for tier " + str(tier))
		var inner := stack.find_child("PlumeInner", true, false) as MeshInstance3D
		var shocks := stack.find_child("ShockDiamonds", true, false) as MeshInstance3D
		check(inner != null and shocks != null, "Plume High-tier nodes missing")
		if tier == QualityTier.Tier.HIGH:
			stack.set_engine(true, 1.0)
			stack.current_throttle = 1.0
			stack._update_visual_effects(0.0)
			check(inner.visible and shocks.visible, "High tier must show inner cone and shock diamonds at throttle")
			stack.set_engine(false, 0.0)
			stack.current_throttle = 0.0
			stack._update_visual_effects(0.0)
			check(not inner.visible and not shocks.visible, "High tier inner/shocks must hide at cutoff")
		else:
			check(not inner.visible and not shocks.visible, "Inner cone/shocks must be hidden below High tier")
		# Tier shadow/lighting contract.
		check(sun.shadow_enabled, "Shadows must be on for rocket/pad/tower on tier " + str(tier))
		if tier == QualityTier.Tier.LOW:
			check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL, "Low shadow mode must be Orthogonal")
			check(env.tonemap_mode == Environment.TONE_MAPPER_ACES and not env.glow_enabled and not env.fog_enabled, "Low must be ACES without glow or fog")
			check(env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR, "Low must use colour ambient")
			check(env.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED, "Low should skip the reflection cubemap")
		elif tier == QualityTier.Tier.BALANCED:
			check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL, "Balanced shadow mode must be Orthogonal")
			check(env.tonemap_mode == Environment.TONE_MAPPER_ACES and env.glow_enabled and env.fog_enabled, "Balanced must be ACES with glow and fog")
		else:
			check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "High shadow mode must be PSSM 2 splits")
			check(QualityTier.last_shadow_atlas_size == 2048, "High shadow atlas must be 2048")
			check(env.tonemap_mode == Environment.TONE_MAPPER_ACES and env.glow_enabled and env.fog_enabled, "High must be ACES with glow and fog")
			check(env.sky.radiance_size == Sky.RADIANCE_SIZE_256, "High radiance must be 256")
			check(root.msaa_3d == Viewport.MSAA_2X, "High should enable MSAA 2x")
	menu._set_tier(QualityTier.resolve_default_tier(false))

	# Launch smoke triggers on the active backend.
	var site2: LaunchSite = gm.launch_site
	site2.trigger_ignition_deluge()
	check(site2.get_pad_emitter().emitting and not site2.get_dust_emitter().emitting, "Ignition must start pad steam only")
	site2.trigger_liftoff()
	check(site2.get_pad_emitter().emitting and site2.get_dust_emitter().emitting, "Lift-off must start steam and exhaust dust")
	site2.reset_launch_site()
	check(not site2.get_pad_emitter().emitting and not site2.get_dust_emitter().emitting, "Reset must stop smoke")

	# FPS/draw stats label contract (real FPS is measured in the browser preview).
	var lbl_stats := menu.get_node_or_null("PauseMenu/Panel/VBox/LblRenderStats") as Label
	check(lbl_stats != null, "Pause render-stats label missing")
	if lbl_stats != null:
		menu._last_render_stats = ""
		menu._update_render_stats()
		check(lbl_stats.text.contains("Draws:") and lbl_stats.text.contains("Graphics:"), "Render stats label incomplete: " + lbl_stats.text)

	main.queue_free()
	await process_frame
	print("ROUND2_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
