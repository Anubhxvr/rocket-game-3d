extends SceneTree
## Headless performance-contract checks: render scale, quality defaults, pause
## FPS counter, merged scenery, cheap Low shaders, HUD text caching and the
## dynamic minimap bounds.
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

func count_sphere_meshes(node: Node) -> int:
	if node == null:
		return 0
	var total := 0
	for child in node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh is SphereMesh:
			total += 1
		total += count_sphere_meshes(child)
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

	# --- Merged scenery: few meshes, no cloud spheres, no dynamic beacons ---
	var scenery_meshes := count_meshes(scenery)
	var site_meshes := count_meshes(site)
	var plat_a_meshes := count_meshes(plat_a)
	var plat_b_meshes := count_meshes(plat_b)
	print("PERF_COUNTS scenery_meshes=%d site_meshes=%d platform_a_meshes=%d platform_b_meshes=%d" % [scenery_meshes, site_meshes, plat_a_meshes, plat_b_meshes])
	check(scenery_meshes >= 1 and scenery_meshes <= 4, "Scenery should be a few cloud meshes, found %d" % scenery_meshes)
	check(site_meshes <= 32, "Launch site has too many meshes: %d" % site_meshes)
	check(plat_a_meshes <= 16 and plat_b_meshes <= 16, "Platforms have too many meshes: %d / %d" % [plat_a_meshes, plat_b_meshes])
	check(count_sphere_meshes(scenery) == 0, "Cloud layer still uses SphereMesh")
	check(count_omni(site) == 0 and count_omni(plat_a) == 0 and count_omni(plat_b) == 0, "Dynamic OmniLight3D beacons still present")
	var mats: Dictionary = scenery.get_meta("theme_materials", {}) if scenery else {}
	var cloud_mat = mats.get("cloud")
	check(cloud_mat is StandardMaterial3D, "Cloud material is not StandardMaterial3D")
	var cloud_layer: MeshInstance3D = null
	if scenery:
		for child in scenery.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).material_override == cloud_mat:
				cloud_layer = child as MeshInstance3D
				break
	check(cloud_layer != null, "Cloud layer mesh missing")
	check(cloud_layer != null and not (cloud_layer.mesh is SphereMesh), "Cloud layer must be flat shapes, not spheres")

	# --- Ocean plane covers the larger map ---
	var ocean := site.get_node_or_null("Terrain/Ocean") as MeshInstance3D if site else null
	var ocean_mesh := ocean.mesh as PlaneMesh if ocean else null
	check(ocean_mesh != null and ocean_mesh.size.x >= 600000.0 and ocean_mesh.size.y >= 600000.0, "Ocean plane smaller than 600 km")
	var deluge := site.get_node_or_null("Mount/DelugeSteam") as CPUParticles3D if site else null
	check(deluge != null and deluge.amount <= 64, "Deluge steam particle count not reduced")

	# --- Quality presets, render scale and cheap Low shaders ---
	check(MenuControllerScript.default_quality_index(true) == 0, "Phone default quality should be Low (0)")
	check(MenuControllerScript.default_quality_index(false) == 1, "Laptop default quality should be Balanced (1)")
	check(not TouchControlsScript.is_phone_device(), "Headless desktop detected as a phone")
	var opt_quality := menu.get_node_or_null("PauseMenu/Panel/VBox/OptQuality") as OptionButton
	check(opt_quality != null, "OptQuality missing")
	if opt_quality != null:
		check(opt_quality.item_count == 2, "OptQuality should have 2 presets")
		check(opt_quality.get_item_text(0).contains("Low"), "Low preset label missing: " + opt_quality.get_item_text(0))
		check(opt_quality.get_item_text(1).contains("Balanced"), "Balanced preset label missing: " + opt_quality.get_item_text(1))
		check(opt_quality.selected == 1, "Laptop default should select Balanced, got %d" % opt_quality.selected)
	var sky_mat: Material = null
	if gm.environment_world and gm.environment_world.environment and gm.environment_world.environment.sky:
		sky_mat = gm.environment_world.environment.sky.sky_material
	var ocean_mat: Material = null
	if ocean:
		ocean_mat = ocean.get_surface_override_material(0)
		if ocean_mat == null:
			ocean_mat = ocean.material_override
	menu._set_quality(0)
	check(absf(root.scaling_3d_scale - 0.70) < 0.001, "Low render scale should be 0.70, got %.3f" % root.scaling_3d_scale)
	check(not gm.directional_sun.shadow_enabled and root.msaa_3d == Viewport.MSAA_DISABLED, "Low must keep shadows and MSAA off")
	check(is_equal_approx(shader_param(sky_mat, "low_detail"), 1.0), "Low sky shader low_detail not 1.0")
	check(is_equal_approx(shader_param(ocean_mat, "low_detail"), 1.0), "Low ocean shader low_detail not 1.0")
	check(cloud_layer != null and not cloud_layer.visible, "Cloud layer should be hidden on Low")
	menu._set_quality(1)
	check(absf(root.scaling_3d_scale - 0.75) < 0.001, "Balanced render scale should be 0.75, got %.3f" % root.scaling_3d_scale)
	check(not gm.directional_sun.shadow_enabled and root.msaa_3d == Viewport.MSAA_DISABLED, "Balanced must keep shadows and MSAA off")
	check(is_equal_approx(shader_param(sky_mat, "low_detail"), 0.0), "Balanced sky shader low_detail not 0.0")
	check(is_equal_approx(shader_param(ocean_mat, "low_detail"), 0.0), "Balanced ocean shader low_detail not 0.0")
	check(cloud_layer != null and cloud_layer.visible, "Cloud layer should be visible on Balanced")

	# --- Pause menu FPS counter ---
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
