extends SceneTree
var failures: Array[String] = []
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func run() -> void:
	for angle in [0.0, 0.001, PI - 0.001, PI]:
		var target := Vector3.UP.rotated(Vector3.RIGHT, angle)
		var error := FlightController.attitude_error(Vector3.UP, target, Vector3.RIGHT)
		check(error.is_finite() and absf(error.length() - angle) < 0.002, "Attitude error at " + str(angle))
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	var menu: Control = main.get_node("UI/Menu")
	var probe: FlightController = load("res://scenes/booster.tscn").instantiate()
	probe.freeze = true
	probe.is_autopilot = false
	main.get_node("World").add_child(probe)
	probe.rotation = Vector3(0.2, 0.4, -0.3)
	await physics_frame
	await physics_frame
	for command in [Vector3.ONE, Vector3(0.02, 0.02, 0.02), Vector3.ZERO]:
		probe.cmd_pitch = command.x
		probe.cmd_yaw = command.y
		probe.cmd_roll = command.z
		probe.angular_velocity = Vector3(-2, 3, 1)
		var torque := probe.manual_control_torque()
		var accel := probe.get_inverse_inertia_tensor() * torque
		check(torque.is_finite() and accel.length() <= probe.manual_angular_accel + 0.0001, "Combined manual/SAS acceleration exceeds assist budget")
		probe._apply_physics_forces(1.0 / 60.0)
		var fuel_before := probe.propellant_mass
		probe._update_fuel_and_mass(0.1)
		check(absf(fuel_before - probe.propellant_mass - accel.length() / probe.manual_angular_accel * probe.rcs_fuel_rate * 0.1) < 0.001, "Manual/SAS fuel does not match applied acceleration")
	probe.finish_recovery("CRASH")
	probe._apply_physics_forces(1.0 / 60.0)
	check(probe.rcs_demand == 0.0, "Resolved recovery still commands RCS")
	probe.queue_free()
	gm.camera_controller.is_mouse_dragging = true
	gm.camera_controller._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not gm.camera_controller.is_mouse_dragging, "Focus loss left orbit drag held")
	for pair in [["launch",KEY_ENTER],["throttle_up",KEY_UP],["throttle_down",KEY_DOWN],["pause_game",KEY_ESCAPE]]:
		check(InputMap.action_get_events(pair[0])[0].physical_keycode == pair[1], "Wrong key " + pair[0])
	for height in [12000.0,50000.0]:
		check(absf(Atmosphere.get_density(height-0.1)-Atmosphere.get_density(height+0.1)) < 0.001, "Density discontinuity")
		check(Atmosphere.get_sky_parameters(height-0.1).ground_bottom.is_equal_approx(Atmosphere.get_sky_parameters(height+0.1).ground_bottom), "Sky discontinuity")
	menu._set_quality(0)
	check(not gm.directional_sun.shadow_enabled and root.msaa_3d == Viewport.MSAA_DISABLED,"Economy settings")
	menu._set_quality(1)
	check(gm.directional_sun.shadow_enabled and root.msaa_3d == Viewport.MSAA_2X,"Balanced settings")
	# Actual contact cases, independent of autopilot and with pre-impact speeds retained.
	for scenario in ["wrong", "hard", "miss", "stowed", "deploying"]:
		var body: FlightController = load("res://scenes/booster.tscn").instantiate()
		body.position = Vector3(3500,2.2,-60) if scenario == "wrong" else Vector3(900,2.2,60)
		if scenario == "miss": body.position = Vector3(1200,-0.5,60)
		body.is_autopilot = false
		body.has_flown = true
		body.legs_deployed = scenario != "stowed"
		if scenario == "deploying":
			body.leg_extension = 0.4
			body.leg_extension_speed = 0.0
		body.linear_velocity = Vector3(0,-18,0) if scenario == "hard" else Vector3(0,-1,0)
		body.previous_velocity = body.linear_velocity
		main.get_node("World").add_child(body)
		for i in 120:
			await physics_frame
			if body.recovery_result != "": break
		var expected := {"wrong":"WRONG_PLATFORM","hard":"CRASH","miss":"OCEAN_IMPACT", "stowed":"", "deploying":""}
		check(body.recovery_result == expected[scenario],scenario+": "+body.recovery_result)
		body.queue_free()
		await physics_frame
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("CONTRACTS ", "PASS" if failures.is_empty() else "FAIL", failures)
	quit(0 if failures.is_empty() else 1)
