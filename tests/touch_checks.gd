extends SceneTree
## Headless checks for the touch overlay: buttons exist and are big enough,
## visibility follows game state, and each action matches the keyboard logic.
var failures: Array[String] = []
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)
func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame
func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await tick(3)
	await process_frame
	var gm: GameManager = main.get_node("GameManager")
	var hud = main.get_node("UI/HUD")
	var tc = hud.get_node_or_null("TouchControls")
	check(tc != null, "TouchControls node missing under HUD")
	check(not TouchControls.is_phone_device(), "Headless desktop should not be detected as a phone")
	if tc != null:
		tc.set_force_visible(true)
		await process_frame
		var required := ["BtnPause", "BtnCamera", "BtnVehicle", "BtnAutopilot", "BtnSAS",
			"BtnEngine", "BtnThrottleUp", "BtnThrottleDown", "BtnRestart",
			"BtnPitchUp", "BtnPitchDown", "BtnYawLeft", "BtnYawRight", "BtnRollLeft", "BtnRollRight"]
		for node_name in required:
			var button := tc.get_node_or_null(node_name) as Button
			check(button != null, "Missing touch button " + node_name)
			if button != null:
				check(button.custom_minimum_size.x >= 48.0 and button.custom_minimum_size.y >= 48.0,
					"Touch button too small: %s %s" % [node_name, str(button.custom_minimum_size)])
				check(button.focus_mode == Control.FOCUS_NONE, "Touch button takes focus: " + node_name)
		check(not tc.visible, "Touch overlay visible on title screen")
		check(hud.has_method("_add_touch_controls"), "HUD missing touch hook")
		check(not gm.is_game_active, "Game should start inactive")

		# Start mission: overlay shows while flying.
		gm.start_mission()
		await tick(5)
		await process_frame
		check(gm.is_game_active, "Mission did not activate")
		check(tc.visible, "Touch overlay not visible after mission start")

		# Camera cycle updates HUD text.
		var mode_before: int = int(gm.camera_controller.current_mode)
		(tc.get_node("BtnCamera") as Button).pressed.emit()
		check(int(gm.camera_controller.current_mode) != mode_before, "Camera button did not cycle camera")
		check(hud.camera_mode_text == gm.camera_controller.get_mode_name(), "HUD camera mode text not synced")

		# Pause toggles tree pause, hides overlay while paused; resume after.
		(tc.get_node("BtnPause") as Button).pressed.emit()
		check(gm.is_paused and paused, "Pause button did not pause the game")
		await process_frame
		check(not tc.visible, "Touch overlay still visible while paused")
		gm.toggle_pause()
		await process_frame
		check(not gm.is_paused and not paused, "Unpause failed")
		check(tc.visible, "Touch overlay not visible after resume")

		# Autopilot toggle mirrors the G key.
		var vehicle: FlightController = gm.selected_vehicle
		check(vehicle != null, "No selected vehicle")
		if vehicle != null:
			var ap_before: bool = vehicle.is_autopilot
			(tc.get_node("BtnAutopilot") as Button).pressed.emit()
			check(vehicle.is_autopilot != ap_before, "Autopilot button did not toggle")
			check(not vehicle.is_autopilot, "Autopilot should now be manual")
			# Manual engine and throttle buttons (no physics frame in between).
			(tc.get_node("BtnEngine") as Button).pressed.emit()
			check(vehicle.engine_ignited, "Engine button did not ignite")
			var engine_throttle: float = vehicle.target_throttle
			check(is_equal_approx(engine_throttle, 0.75), "Engine button throttle not 0.75: %f" % engine_throttle)
			(tc.get_node("BtnThrottleUp") as Button).pressed.emit()
			check(is_equal_approx(vehicle.target_throttle, engine_throttle + 0.05), "Throttle+ failed: %f" % vehicle.target_throttle)
			(tc.get_node("BtnThrottleDown") as Button).pressed.emit()
			check(is_equal_approx(vehicle.target_throttle, engine_throttle), "Throttle- failed: %f" % vehicle.target_throttle)
			# Second engine press cuts the engine.
			(tc.get_node("BtnEngine") as Button).pressed.emit()
			check(not vehicle.engine_ignited, "Engine button did not cut")

		# Steering pads press and release InputMap actions while held.
		for pair in [["BtnPitchUp", "pitch_up"], ["BtnPitchDown", "pitch_down"],
				["BtnYawLeft", "yaw_left"], ["BtnYawRight", "yaw_right"],
				["BtnRollLeft", "roll_left"], ["BtnRollRight", "roll_right"]]:
			var steer := tc.get_node(pair[0]) as Button
			check(steer != null, "Missing steering button " + pair[0])
			if steer != null:
				Input.action_release(pair[1])
				steer.button_down.emit()
				check(Input.is_action_pressed(pair[1]), "Steering press did not press " + pair[1])
				steer.button_up.emit()
				check(not Input.is_action_pressed(pair[1]), "Steering release did not release " + pair[1])

		# Vehicle button before staging keeps the stack selected and does not crash.
		(tc.get_node("BtnVehicle") as Button).pressed.emit()
		check(gm.selected_vehicle == gm.current_stack, "Vehicle button changed selection before staging")

		# Restart spawns a fresh stack and keeps the overlay visible.
		(tc.get_node("BtnRestart") as Button).pressed.emit()
		await tick(3)
		await process_frame
		check(tc.visible, "Touch overlay not visible after restart")
		check(gm.current_stack != null and is_instance_valid(gm.current_stack), "Restart did not spawn stack")
		check(gm.selected_vehicle == gm.current_stack, "Restart did not select new stack")

		# Hiding the overlay releases any held steering action.
		var hold := tc.get_node("BtnPitchUp") as Button
		hold.button_down.emit()
		check(Input.is_action_pressed("pitch_up"), "Hold press failed before hide test")
		tc.set_force_visible(false)
		await process_frame
		check(not Input.is_action_pressed("pitch_up"), "Steering action stuck after overlay hidden")
		check(not tc.visible, "Overlay still visible after force off")

	for action in ["pitch_up", "pitch_down", "yaw_left", "yaw_right", "roll_left", "roll_right"]:
		Input.action_release(action)
	if paused:
		paused = false
	main.queue_free()
	await process_frame
	await tick(2)
	print("TOUCH_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
