extends SceneTree
## Exercise actual rigid-body rotation, input mapping, braking and G handback.
var failures: Array[String] = []
var results: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func tick(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	gm.set_physics_process(false)
	await tick(3)
	for scene in ["rocket_stack", "booster", "ship"]:
		for powered in [false, true]:
			for action in ["pitch_up", "yaw_left", "roll_right"]:
				Engine.physics_ticks_per_second = 60
				var body: FlightController = load("res://scenes/%s.tscn" % scene).instantiate()
				body.position = Vector3(0, 20000, 0)
				body.rotation = Vector3(0.1, 0.3, -0.1)
				body.is_autopilot = false
				main.get_node("World").add_child(body)
				gm.selected_vehicle = body
				await tick(3)
				var initial := body.global_basis
				var fuel_before := body.propellant_mass
				if powered: body.set_engine(true, 0.6)
				Input.action_press(action)
				gm._process_manual_flight_inputs(1.0 / 60)
				await tick(240)
				var angle := initial.get_rotation_quaternion().angle_to(body.global_basis.get_rotation_quaternion())
				var rate := initial.transposed() * body.angular_velocity
				var component: float = rate.x if action == "pitch_up" else (rate.z if action == "yaw_left" else rate.y)
				check(angle > 0.6 and component > 0.15, "%s %s powered=%s: insufficient/wrong body rotation" % [scene, action, powered])
				check(body.nozzle_direction.angle_to(Vector3.UP) <= deg_to_rad(body.gimbal_range_deg) + 0.0001, "Manual gimbal outside cone")
				Input.action_release(action)
				gm._process_manual_flight_inputs(1.0 / 60)
				await tick(240)
				check(body.angular_velocity.length() < 0.015, "SAS failed to arrest " + scene + " " + action)
				check(body.propellant_mass < fuel_before, "Attitude/engine control consumed no fuel")
				if scene == "ship" and action == "pitch_up" and not powered:
					body.is_manual_attitude_assist = false
					body.cmd_pitch = 1.0
					await tick(60)
					body.cmd_pitch = 0.0
					var coasting_rate := body.angular_velocity.length()
					await tick(60)
					check(absf(body.angular_velocity.length() - coasting_rate) < 0.015, "SAS off did not retain rotation")
				results.append({"scene": scene, "powered": powered, "axis": action, "rotation_deg": rad_to_deg(angle)})
				body.queue_free()
				await tick(2)
	for hz in [30, 60, 120]:
		Engine.physics_ticks_per_second = hz
		for scene in ["booster", "ship"]:
			for angle in [PI / 2, PI]:
				var body: FlightController = load("res://scenes/%s.tscn" % scene).instantiate()
				var target: Vector3 = gm.platform_a.get_deck_target_position() if scene == "booster" else gm.platform_b.get_deck_target_position()
				body.position = target + Vector3(12, 4000, -8)
				body.rotation.z = angle
				body.linear_velocity = Vector3(3, -35, -2)
				body.angular_velocity = Vector3(0.12, -0.08, 0.1)
				body.is_autopilot = false
				main.get_node("World").add_child(body)
				var guide = load("res://scripts/guidance_%s.gd" % scene).new()
				body.add_child(guide)
				guide.setup(body, target)
				guide.current_phase = guide.Phase.LANDING_BURN
				await tick(hz)
				gm.selected_vehicle = body
				gm.is_game_active = true
				gm.launch_prepared = true
				var event := InputEventAction.new()
				event.action = "toggle_autopilot"
				event.pressed = true
				gm._input(event)
				check(body.is_autopilot and body.cmd_pitch == 0, "G failed handback")
				for i in hz * 180:
					await physics_frame
					if body.recovery_result != "": break
				check(body.is_touchdown, "%s %d Hz %.0f degree handback: %s" % [scene, hz, rad_to_deg(angle), body.recovery_result])
				results.append({"scene": scene, "hz": hz, "handback_deg": rad_to_deg(angle), "result": body.recovery_result, "details": body.recovery_details})
				body.queue_free()
				await tick(2)
	FileAccess.open("res://docs/validation/manual-attitude.json", FileAccess.WRITE).store_string(JSON.stringify({"cases": results, "failures": failures}, "\t"))
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("MANUAL ATTITUDE ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
