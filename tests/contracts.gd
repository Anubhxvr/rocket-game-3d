extends SceneTree
var failures: Array[String] = []
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _shader_param(mat: Material, param: String) -> float:
	if mat is ShaderMaterial:
		var v = (mat as ShaderMaterial).get_shader_parameter(param)
		if v is float or v is int:
			return float(v)
	return -1.0
func _low_detail(gm: GameManager) -> float:
	var sky_val := -1.0
	if gm.environment_world and gm.environment_world.environment and gm.environment_world.environment.sky:
		sky_val = _shader_param(gm.environment_world.environment.sky.sky_material, "low_detail")
	var ocean_val := -1.0
	if gm.world_node:
		var ocean := gm.world_node.get_node_or_null("LaunchSite/Terrain/Ocean") as MeshInstance3D
		if ocean:
			var om = ocean.get_surface_override_material(0)
			if om == null:
				om = ocean.material_override
			ocean_val = _shader_param(om, "low_detail")
	if is_equal_approx(sky_val, ocean_val):
		return sky_val
	return -1.0
func run() -> void:
	preload("res://scripts/save_store.gd").delete_file()
	for angle in [0.0, 0.001, PI - 0.001, PI]:
		var target := Vector3.UP.rotated(Vector3.RIGHT, angle)
		var error := FlightController.attitude_error(Vector3.UP, target, Vector3.RIGHT)
		check(error.is_finite() and absf(error.length() - angle) < 0.002, "Attitude error at " + str(angle))
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	var menu: Control = main.get_node("UI/Menu")
	for pair in [["launch",KEY_ENTER],["throttle_up",KEY_UP],["throttle_down",KEY_DOWN],["pause_game",KEY_ESCAPE]]:
		check(InputMap.action_get_events(pair[0])[0].physical_keycode == pair[1], "Wrong key " + pair[0])
	for height in [12000.0,50000.0]:
		check(absf(Atmosphere.get_density(height-0.1)-Atmosphere.get_density(height+0.1)) < 0.001, "Density discontinuity")
		check(Atmosphere.get_sky_parameters(height-0.1).ground_bottom.is_equal_approx(Atmosphere.get_sky_parameters(height+0.1).ground_bottom), "Sky discontinuity")
	menu._set_tier(QualityTier.Tier.LOW)
	check(gm.directional_sun.shadow_enabled and gm.directional_sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL and root.msaa_3d == Viewport.MSAA_DISABLED,"Low lighting settings")
	check(absf(root.scaling_3d_scale - 0.70) < 0.001, "Low render scale: %.3f" % root.scaling_3d_scale)
	check(is_equal_approx(_low_detail(gm), 1.0), "Low shaders not in cheap mode: %.2f" % _low_detail(gm))
	menu._set_tier(QualityTier.Tier.BALANCED)
	# Balanced web preset: 0.75 render scale, full web shaders, orthogonal 1024 shadow atlas, no MSAA/glow.
	check(gm.directional_sun.shadow_enabled and gm.directional_sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL and root.msaa_3d == Viewport.MSAA_DISABLED, "Balanced lighting settings")
	check(absf(root.scaling_3d_scale - 0.75) < 0.001, "Balanced render scale: %.3f" % root.scaling_3d_scale)
	check(is_equal_approx(_low_detail(gm), 0.0), "Balanced shaders not in full mode: %.2f" % _low_detail(gm))
	menu._set_tier(QualityTier.Tier.HIGH)
	# Actual contact cases, independent of autopilot and with pre-impact speeds retained.
	# Positions are relative to the live platform decks so mission retuning cannot break this.
	var plat_a: Vector3 = gm.platform_a.get_deck_target_position()
	var plat_b: Vector3 = gm.platform_b.get_deck_target_position()
	for scenario in ["wrong", "hard", "miss"]:
		var body: FlightController = load("res://scenes/booster.tscn").instantiate()
		if scenario == "wrong":
			body.position = plat_b + Vector3(0, 0.2, 0)
		elif scenario == "hard":
			body.position = plat_a + Vector3(0, 0.2, 0)
		else:
			body.position = plat_a + Vector3(300, -2.5, 0)
		body.is_autopilot = false
		body.has_flown = true
		body.legs_deployed = true
		body.linear_velocity = Vector3(0,-18,0) if scenario == "hard" else Vector3(0,-1,0)
		body.previous_velocity = body.linear_velocity
		main.get_node("World").add_child(body)
		for i in 120:
			await physics_frame
			if body.recovery_result != "": break
		var expected := {"wrong":"WRONG_PLATFORM","hard":"CRASH","miss":"OCEAN_IMPACT"}
		check(body.recovery_result == expected[scenario],scenario+": "+body.recovery_result)
		body.queue_free()
		await physics_frame
	main.queue_free()
	await process_frame
	print("CONTRACTS ", "PASS" if failures.is_empty() else "FAIL", failures)
	quit(0 if failures.is_empty() else 1)
