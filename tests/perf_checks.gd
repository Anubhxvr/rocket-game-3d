extends SceneTree
## Headless performance-contract checks: merged scenery, curved ground grid,
## two launch emitters, quality tiers (Low / Balanced / Mobile / High), pause FPS
## and render-stats labels, HUD text caching and dynamic minimap bounds.
const MenuControllerScript = preload("res://scripts/menu_controller.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func count_meshes(node: Node) -> int:
	if node == null:
		return 0
	var total := 0
	for child in node.get_children():
		if child is MeshInstance3D:
			total += 1
		total += count_meshes(child)
	return total

func count_omni(node: Node) -> int:
	if node == null:
		return 0
	var total := 0
	for child in node.get_children():
		if child is OmniLight3D:
			total += 1
		total += count_omni(child)
	return total

func shader_param(mat: Material, param: String) -> float:
	if mat is ShaderMaterial:
		var v = (mat as ShaderMaterial).get_shader_parameter(param)
		if v is float or v is int:
			return float(v)
	return -1.0

func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await process_frame
	await physics_frame
	var gm: GameManager = main.get_node("GameManager")
	var menu: MenuController = main.get_node("UI/Menu")
	var hud: HUDController = main.get_node("UI/HUD")
	var world: Node3D = main.get_node("World")
	var scenery: Node3D = world.get_node_or_null("Scenery")
	var site: Node3D = world.get_node_or_null("LaunchSite")
	var plat_a: Node3D = world.get_node_or_null("PlatformA")
	var plat_b: Node3D = world.get_node_or_null("PlatformB")
	check(scenery != null and site != null and plat_a != null and plat_b != null, "World nodes missing")

	# --- Merged scenery and site draw budget ---
	var scenery_meshes := count_meshes(scenery)
	var site_meshes := count_meshes(site)
	var plat_a_meshes := count_meshes(plat_a)
	var plat_b_meshes := count_meshes(plat_b)
	print("PERF_COUNTS scenery_meshes=%d site_meshes=%d platform_a_meshes=%d platform_b_meshes=%d" % [scenery_meshes, site_meshes, plat_a_meshes, plat_b_meshes])
	check(scenery_meshes >= 1 and scenery_meshes <= 4, "Scenery should be a few merged hill meshes, found %d" % scenery_meshes)
	check(site_meshes <= 32, "Launch site has too many meshes: %d" % site_meshes)
	check(plat_a_meshes <= 16 and plat_b_meshes <= 16, "Platforms have too many meshes: %d / %d" % [plat_a_meshes, plat_b_meshes])
	check(count_omni(site) == 0 and count_omni(plat_a) == 0 and count_omni(plat_b) == 0, "Dynamic OmniLight3D beacons still present")

	# --- Curved ground ring grid replaces the flat ocean plane ---
	var ground := site.get_node_or_null("Terrain/Ocean") as CurvedGround if site else null
	check(ground != null, "Terrain/Ocean must be CurvedGround")
	if ground:
		check(ground.mesh is ArrayMesh, "Curved ground must use the ring-grid ArrayMesh")
		check(ground.material_override is ShaderMaterial, "Curved ground shader material missing")
		ground.update_grid(Vector3(0, 80000, 0), 80000.0)
		var horizon80 := CurvedGround.horizon_distance(ground.planet_radius, 80000.0)
		check(ground.grid_radius >= 1.2 * horizon80, "Grid radius %.0f below 1.2x horizon %.0f at 80 km" % [ground.grid_radius, 1.2 * horizon80])
		check(ground.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Curved ground must not cast shadows")
		check(ground.is_queued_for_deletion() == false, "Ground grid state invalid")
	# --- Two launch emitters, capped CPU particle counts ---
	var deluge := site.get_node_or_null("Mount/DelugeSteam") as CPUParticles3D if site else null
	var dust := site.get_node_or_null("Mount/ExhaustDust") as CPUParticles3D if site else null
	check(deluge != null and deluge.amount <= 64, "Pad steam particle count not bounded")
	check(dust != null and dust.amount <= 64, "Exhaust dust particle count not bounded")
	if site != null and site.has_method("get_active_emitters"):
		check(site.get_active_emitters().size() == 2, "Launch site must expose two active emitters")

	# --- Platform defaults and pause options ---
	check(MenuControllerScript.default_quality_index(true) == 0, "Phone default quality should be Low (option 0)")
	check(MenuControllerScript.default_quality_index(false) == 1, "Laptop default quality should be the higher option (1)")
	check(not TouchControlsScript.is_phone_device(), "Headless desktop detected as a phone")
	var opt_quality := menu.get_node_or_null("PauseMenu/Panel/VBox/OptQuality") as OptionButton
	check(opt_quality != null, "OptQuality missing")
	if opt_quality != null:
		check(opt_quality.item_count == 2, "OptQuality should have 2 options")
		var labels := QualityTier.option_labels()
		check(opt_quality.get_item_text(0).contains("Low"), "Low option label missing: " + opt_quality.get_item_text(0))
		check(opt_quality.get_item_text(1) == labels[1], "Second option label wrong: " + opt_quality.get_item_text(1))
		check(opt_quality.selected == 1, "Default option should be 1, got %d" % opt_quality.selected)

	var sky_mat: ShaderMaterial = null
	if gm.environment_world and gm.environment_world.environment and gm.environment_world.environment.sky:
		sky_mat = gm.environment_world.environment.sky.sky_material as ShaderMaterial
	check(sky_mat != null, "Sky shader material missing")
	var ground_mat: ShaderMaterial = ground.get_ground_material() if ground else null
	check(ground_mat != null, "Ground shader material missing")
	var env: Environment = gm.environment_world.environment
	var sun: DirectionalLight3D = gm.directional_sun
	var stack: FlightController = gm.current_stack
	var site_node := site as LaunchSite

	# --- Tier contracts -------------------------------------------------------
	var expect := {
		QualityTier.Tier.LOW: {"scale": 0.70, "mode": DirectionalLight3D.SHADOW_ORTHOGONAL, "atlas": 1024, "tonemap": Environment.TONE_MAPPER_FILMIC, "glow": false, "rad": Sky.RADIANCE_SIZE_64, "ambient": Environment.AMBIENT_SOURCE_COLOR, "reflect": Environment.REFLECTION_SOURCE_DISABLED, "rings": 32, "segs": 64, "oct": 2.0, "cirrus": 0.0, "detail": 0.0, "low": 1.0, "gpu": false, "msaa": Viewport.MSAA_DISABLED, "highfx": false},
		QualityTier.Tier.BALANCED: {"scale": 0.75, "mode": DirectionalLight3D.SHADOW_ORTHOGONAL, "atlas": 1024, "tonemap": Environment.TONE_MAPPER_FILMIC, "glow": false, "rad": Sky.RADIANCE_SIZE_128, "ambient": Environment.AMBIENT_SOURCE_COLOR, "reflect": Environment.REFLECTION_SOURCE_SKY, "rings": 32, "segs": 64, "oct": 2.0, "cirrus": 0.0, "detail": 1.0, "low": 0.0, "gpu": false, "msaa": Viewport.MSAA_DISABLED, "highfx": false},
		QualityTier.Tier.MOBILE: {"scale": 1.0, "mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "atlas": 1024, "tonemap": Environment.TONE_MAPPER_AGX, "glow": true, "rad": Sky.RADIANCE_SIZE_128, "ambient": Environment.AMBIENT_SOURCE_SKY, "reflect": Environment.REFLECTION_SOURCE_SKY, "rings": 48, "segs": 96, "oct": 3.0, "cirrus": 0.0, "detail": 2.0, "low": 0.0, "gpu": true, "msaa": Viewport.MSAA_DISABLED, "highfx": false},
		QualityTier.Tier.HIGH: {"scale": 1.0, "mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "atlas": 2048, "tonemap": Environment.TONE_MAPPER_AGX, "glow": true, "rad": Sky.RADIANCE_SIZE_256, "ambient": Environment.AMBIENT_SOURCE_SKY, "reflect": Environment.REFLECTION_SOURCE_SKY, "rings": 64, "segs": 128, "oct": 4.0, "cirrus": 1.0, "detail": 3.0, "low": 0.0, "gpu": true, "msaa": Viewport.MSAA_2X, "highfx": true},
	}
	for tier in [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.MOBILE, QualityTier.Tier.HIGH]:
		var e: Dictionary = expect[tier]
		menu._set_tier(tier)
		var tag := QualityTier.tier_label(tier)
		check(QualityTier.current_tier == tier, tag + ": current tier not set")
		check(absf(root.scaling_3d_scale - float(e.scale)) < 0.001, "%s render scale %.3f expected %.3f" % [tag, root.scaling_3d_scale, e.scale])
		check(root.msaa_3d == int(e.msaa), tag + ": MSAA wrong")
		check(sun.shadow_enabled, tag + ": sun shadows must be on for rocket/pad/tower")
		check(sun.directional_shadow_mode == int(e.mode), tag + ": shadow mode wrong")
		check(QualityTier.last_shadow_atlas_size == int(e.atlas), tag + ": shadow atlas wrong")
		check(env.tonemap_mode == int(e.tonemap), tag + ": tonemap wrong")
		check(env.glow_enabled == bool(e.glow), tag + ": glow wrong")
		check(env.ssr_enabled == false and env.volumetric_fog_enabled == false and env.fog_enabled == false, tag + ": SSR/volumetric fog/fog must be off")
		check(env.ambient_light_source == int(e.ambient), tag + ": ambient source wrong")
		check(env.reflected_light_source == int(e.reflect), tag + ": reflection source wrong")
		check(env.sky.radiance_size == int(e.rad), tag + ": radiance size wrong")
		check(is_equal_approx(shader_param(sky_mat, "low_detail"), float(e.low)), tag + ": sky low_detail wrong")
		check(is_equal_approx(shader_param(sky_mat, "cloud_octaves"), float(e.oct)), tag + ": sky cloud_octaves wrong")
		check(is_equal_approx(shader_param(sky_mat, "cloud_cirrus"), float(e.cirrus)), tag + ": sky cloud_cirrus wrong")
		check(ground != null and ground.ring_count == int(e.rings) and ground.segment_count == int(e.segs), tag + ": ground grid rings wrong")
		check(is_equal_approx(shader_param(ground_mat, "low_detail"), float(e.low)), tag + ": ground low_detail wrong")
		check(is_equal_approx(shader_param(ground_mat, "detail_level"), float(e.detail)), tag + ": ground detail_level wrong")
		check(site_node != null and site_node.using_gpu_particles == bool(e.gpu), tag + ": particle backend wrong")
		check(stack != null and stack.plume_high_detail == bool(e.highfx), tag + ": plume high detail wrong")
		check(gm.camera_controller.far >= 600000.0, tag + ": camera far too small")
		if opt_quality != null:
			check(opt_quality.selected == QualityTier.option_index_for_tier(tier), tag + ": option button selection not synced")
	# Leave the default (higher) tier selected.
	menu._set_tier(QualityTier.resolve_default_tier(false))

	# --- Pause menu FPS counter and render-stats label ---
	var lbl_fps := menu.get_node_or_null("PauseMenu/Panel/VBox/LblFPS") as Label
	check(lbl_fps != null, "Pause menu FPS label missing")
	if lbl_fps != null:
		menu._update_fps_label(58)
		check(lbl_fps.text == "FPS: 58", "FPS label text wrong: " + lbl_fps.text)
		var updates_before: int = menu.fps_label_updates
		menu._update_fps_label(58)
		check(menu.fps_label_updates == updates_before, "FPS label updated for an unchanged value")
		menu._update_fps_label(61)
		check(lbl_fps.text == "FPS: 61" and menu.fps_label_updates == updates_before + 1, "FPS label did not update on change")
	var lbl_stats := menu.get_node_or_null("PauseMenu/Panel/VBox/LblRenderStats") as Label
	check(lbl_stats != null, "Pause menu render-stats label missing")
	if lbl_stats != null:
		menu._last_render_stats = ""
		menu._update_render_stats()
		var stats_text := lbl_stats.text
		check(stats_text.contains("Graphics:") and stats_text.contains("Draws:"), "Render stats label format wrong: " + stats_text)
		var stats_updates := menu.render_stats_updates
		menu._update_render_stats()
		check(menu.render_stats_updates == stats_updates, "Render stats label updated with no change")

	# --- HUD: no work while hidden, no text writes when values are unchanged ---
	check(not hud.visible, "HUD should be hidden on the title screen")
	var hidden_updates_before: int = hud.text_updates
	for i in 6:
		await process_frame
	check(hud.text_updates == hidden_updates_before, "Hidden HUD updated text")
	hud.visible = true
	hud.set_process(false)
	hud.active_vehicle = gm.current_stack
	hud.mission_elapsed = 12.0
	hud._update_header()
	hud._update_telemetry()
	hud._update_recovery_status()
	var first_updates: int = hud.text_updates
	check(first_updates > 0, "HUD did not write any text on first update")
	hud._update_header()
	hud._update_telemetry()
	hud._update_recovery_status()
	check(hud.text_updates == first_updates, "HUD rewrote unchanged text (%d -> %d)" % [first_updates, hud.text_updates])
	hud.visible = false

	# --- Minimap bounds cover far platforms and the pad ---
	hud.active_vehicle = null
	hud.booster_vehicle = null
	hud.ship_vehicle = null
	hud.platform_a_pos = Vector3(900, 2, 60)
	hud.platform_b_pos = Vector3(120000, 2, -40000)
	var bounds: Rect2 = hud.get_map_bounds()
	check(bounds.has_point(Vector2(0, 0)), "Minimap bounds miss the pad: " + str(bounds))
	check(bounds.has_point(Vector2(900, 60)), "Minimap bounds miss Platform A: " + str(bounds))
	check(bounds.has_point(Vector2(120000, -40000)), "Minimap bounds miss far Platform B: " + str(bounds))
	check(bounds.size.x > 100000.0, "Minimap bounds did not grow for far platforms: " + str(bounds))
	hud.platform_b_pos = Vector3(60000, 2, -90000)
	var bounds2: Rect2 = hud.get_map_bounds()
	check(bounds2.has_point(Vector2(0, 0)) and bounds2.has_point(Vector2(60000, -90000)), "Minimap bounds miss far negative Z platform: " + str(bounds2))
	hud.platform_a_pos = Vector3(900, 2, 60)
	hud.platform_b_pos = Vector3(3500, 2, -60)

	main.queue_free()
	await process_frame
	print("PERF_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
