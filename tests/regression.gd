extends SceneTree
var failures: Array[String] = []
var report: Array = []
var main: Node3D
var gm: GameManager
var sm: StagingManager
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
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	gm = main.get_node("GameManager")
	sm = main.get_node("StagingManager")
	var fixed_a := gm.platform_a.global_position
	var fixed_b := gm.platform_b.global_position
	await tick(10)
	check(gm.current_stack.freeze and gm.current_stack.global_position.is_equal_approx(Vector3(0,5,0)), "Stack not securely held")
	for trial in (1 if OS.get_cmdline_user_args().has("--single") else 3):
		if trial == 0:
			gm.start_mission()
		else:
			gm.restart_mission()
		check(sm.mission_elapsed_time == 0.0, "Reset elapsed timer")
		check(sm.guidance_booster == null and sm.guidance_ship == null, "Reset guidance references")
		var frames := 0
		var checked_staging := false
		var before_fuel := 0.0
		while sm.current_state != StagingManager.MissionState.MISSION_COMPLETE and frames < 72000:
			if is_instance_valid(gm.current_stack):
				before_fuel = gm.current_stack.propellant_mass
			await tick()
			frames += 1
			if sm.current_state == StagingManager.MissionState.SEPARATED_FLIGHT:
				if not checked_staging:
					checked_staging = true
					check(absf(gm.current_booster.propellant_mass + gm.current_ship.propellant_mass - before_fuel) < 250.0, "Staging fuel conservation")
					check(gm.current_booster != gm.current_ship, "Independent stages")
					if trial == 1:
						var p := gm.current_booster.global_position
						var t := sm.mission_elapsed_time
						gm.toggle_pause()
						await tick(30)
						check(gm.current_booster.global_position == p and sm.mission_elapsed_time == t, "Pause changed simulation")
						gm.toggle_pause()
						gm.selected_vehicle.is_autopilot = false
						gm.selected_vehicle.cmd_pitch = 0.1
						gm._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
						check(gm.selected_vehicle.cmd_pitch == 0.0, "Focus must clear held steering")
						await tick(12)
						gm.selected_vehicle.is_autopilot = true
				if trial == 1 and frames % 120 == 0:
					gm._toggle_viewed_vehicle()
					gm.camera_controller.cycle_camera_mode()
		check(checked_staging, "Mission never staged")
		for body in [gm.current_booster, gm.current_ship]:
			if not is_instance_valid(body):
				check(false, "Trial %d missing recovery vehicle" % trial)
				continue
			check(body.recovery_result == "SAFE_TOUCHDOWN", "Trial %d %s: %s" % [trial, body.vehicle_name, body.recovery_result])
			check(body.contact_time >= 0.75, "Stable deck contact missing")
			check(body.current_throttle == 0.0 and not body.engine_ignited, "Engine not shut down")
			check(body.propellant_mass > body.landing_fuel_reserve, "No fuel margin")
			var entry: Dictionary = body.recovery_details.duplicate()
			entry["final_position"] = str(body.global_position)
			entry["final_velocity"] = str(body.linear_velocity)
			entry["final_fuel"] = body.propellant_mass
			entry["peak_altitude"] = body.peak_altitude
			entry["peak_skin_temperature"] = body.peak_skin_temperature
			entry["trial"] = trial + 1
			entry["vehicle"] = body.vehicle_name
			entry["mission_seconds"] = sm.mission_elapsed_time
			report.append(entry)
			print(JSON.stringify(entry))
		check(gm.platform_a.global_position == fixed_a and gm.platform_b.global_position == fixed_b, "Platforms moved")
		if not checked_staging:
			break # Preserve a useful failure report instead of accessing absent stages below.
	if not failures.is_empty():
		write_report()
		main.queue_free()
		await tick(2)
		await preload("res://tests/test_support.gd").flush_audio(self)
		quit(1)
		return
	# Independent controllers initialized in a recoverable descent, then adversarial cases.
	for name in ["Booster", "Ship"]:
		var body: FlightController = load("res://scenes/%s.tscn" % name.to_lower()).instantiate()
		body.position = Vector3(3500, 600, -60) if name == "Ship" else Vector3(900,600,60)
		body.linear_velocity = Vector3(3,-35,0)
		main.get_node("World").add_child(body)
		var guide = load("res://scripts/guidance_%s.gd" % name.to_lower()).new()
		body.add_child(guide)
		guide.setup(body, gm.platform_b.get_deck_target_position() if name == "Ship" else gm.platform_a.get_deck_target_position())
		guide.current_phase = guide.Phase.LANDING_BURN
		# Remove nominal recovered body so the deck is free.
		if name == "Ship": gm.current_ship.queue_free()
		else: gm.current_booster.queue_free()
		await tick()
		for i in 9000:
			await tick()
			if body.recovery_result != "": break
		check(body.is_touchdown, "Independent %s recovery: %s" % [name,body.recovery_result])
		print("Independent ", name, ": ", body.recovery_result)
		body.queue_free()
		await tick()
	gm.current_booster = null
	gm.current_ship = null
	gm.restart_mission()
	var staging_frames := 0
	while sm.current_state != StagingManager.MissionState.SEPARATED_FLIGHT and staging_frames < 12000:
		await tick()
		staging_frames += 1
	if sm.current_state != StagingManager.MissionState.SEPARATED_FLIGHT:
		check(false, "Adversarial setup timed out before staging")
		write_report()
		main.queue_free()
		await preload("res://tests/test_support.gd").flush_audio(self)
		quit(1)
		return
	gm.current_booster.propellant_mass = 0.0
	sm.guidance_ship.target_platform_pos = Vector3(100000, 2, 0)
	await tick(5)
	check(sm.guidance_booster.current_phase == sm.guidance_booster.Phase.LANDING_FAILED, "Fuel starvation not failed")
	check(sm.guidance_ship.current_phase == sm.guidance_ship.Phase.LANDING_FAILED, "Unreachable target not failed")
	check(not gm.current_booster.is_touchdown and not gm.current_ship.is_touchdown, "False success in adversarial scenario")
	write_report()
	main.queue_free()
	await tick(2)
	await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if failures.is_empty() else 1)

func write_report() -> void:
	var file := FileAccess.open("res://docs/regression_results.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"missions": report, "failures": failures}, "\t"))
	file.close()
	print("REGRESSION ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
