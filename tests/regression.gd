extends SceneTree
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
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
func _valid(node) -> bool:
	return node != null and is_instance_valid(node)
func _body_state(node) -> String:
	if node == null:
		return "null"
	return "freed" if not is_instance_valid(node) else "valid"
func write_report() -> void:
	var file := FileAccess.open("res://docs/regression_results.json", FileAccess.WRITE)
	if file == null:
		push_error("Cannot write docs/regression_results.json")
		return
	file.store_string(JSON.stringify({"missions": report, "failures": failures}, "\t"))
	file.close()
func abort(message: String) -> void:
	failures.append(message)
	push_error(message)
	write_report()
	print("REGRESSION FAIL failures=", failures)
	quit(1)
func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame
func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	gm = main.get_node("GameManager")
	sm = main.get_node("StagingManager")
	# Round 5: default mission is earth_orbit_01; this regression flies the legacy
	# Earth Coastal twin-landing mission and checks the old landing values.
	gm.select_mission("earth_coastal_01")
	for preset in RocketDesignScript.presets():
		if preset.design_name == "Coastal Standard":
			gm.set_rocket_design(preset)
			break
	var fixed_a := gm.platform_a.global_position
	var fixed_b := gm.platform_b.global_position
	await tick(10)
	if not _valid(gm.current_stack):
		abort("Initial stack missing or freed (%s)" % _body_state(gm.current_stack))
		return
	check(gm.current_stack.freeze and gm.current_stack.global_position.is_equal_approx(Vector3(0,5,0)), "Stack not securely held")
	for trial in 3:
		if trial == 0:
			gm.start_mission()
		else:
			gm.restart_mission()
		check(sm.mission_elapsed_time == 0.0, "Reset elapsed timer")
		check(sm.guidance_booster == null and sm.guidance_ship == null, "Reset guidance references")
		var frames := 0
		var checked_staging := false
		var before_fuel := 0.0
		while sm.current_state != StagingManager.MissionState.MISSION_COMPLETE and frames < 54000:
			if is_instance_valid(gm.current_stack):
				before_fuel = gm.current_stack.propellant_mass
			await tick()
			frames += 1
			if sm.current_state == StagingManager.MissionState.SEPARATED_FLIGHT:
				if not checked_staging:
					checked_staging = true
					if not _valid(gm.current_booster) or not _valid(gm.current_ship):
						check(false, "Trial %d staged with missing body (booster=%s ship=%s)" % [trial + 1, _body_state(gm.current_booster), _body_state(gm.current_ship)])
					else:
						check(absf(gm.current_booster.propellant_mass + gm.current_ship.propellant_mass - before_fuel) < 250.0, "Trial %d staging fuel conservation" % (trial + 1))
						check(gm.current_booster != gm.current_ship, "Trial %d stages are not independent" % (trial + 1))
					if trial == 1:
						if not _valid(gm.current_booster):
							check(false, "Trial %d pause check skipped: booster %s" % [trial + 1, _body_state(gm.current_booster)])
						elif not _valid(gm.selected_vehicle):
							check(false, "Trial %d manual check skipped: selected_vehicle %s" % [trial + 1, _body_state(gm.selected_vehicle)])
						else:
							var p := gm.current_booster.global_position
							var t := sm.mission_elapsed_time
							gm.toggle_pause()
							await tick(30)
							check(gm.current_booster.global_position == p and sm.mission_elapsed_time == t, "Trial %d pause changed simulation" % (trial + 1))
							gm.toggle_pause()
							gm.selected_vehicle.is_autopilot = false
							gm.selected_vehicle.cmd_pitch = 0.1
							gm._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
							check(gm.selected_vehicle.cmd_pitch == 0.0, "Trial %d focus must clear held steering" % (trial + 1))
							await tick(12)
							gm.selected_vehicle.is_autopilot = true
				if trial == 1 and frames % 120 == 0 and _valid(gm.current_booster) and _valid(gm.current_ship):
					gm._toggle_viewed_vehicle()
					if _valid(gm.camera_controller):
						gm.camera_controller.cycle_camera_mode()
		if sm.current_state != StagingManager.MissionState.MISSION_COMPLETE:
			check(false, "Trial %d mission did not complete within 54000 frames (state=%s elapsed=%.1f)" % [trial + 1, StagingManager.MissionState.keys()[sm.current_state], sm.mission_elapsed_time])
		check(checked_staging, "Trial %d mission never staged" % (trial + 1))
		for pair in [["Booster", gm.current_booster], ["Ship", gm.current_ship]]:
			var label: String = pair[0]
			var body = pair[1]
			if not _valid(body):
				check(false, "Trial %d %s: body missing or freed (%s)" % [trial + 1, label, _body_state(body)])
				continue
			check(body.recovery_result == "SAFE_TOUCHDOWN", "Trial %d %s: %s" % [trial + 1, body.vehicle_name, body.recovery_result])
			check(body.contact_time >= 0.75, "Trial %d %s stable deck contact missing" % [trial + 1, label])
			check(body.current_throttle == 0.0 and not body.engine_ignited, "Trial %d %s engine not shut down" % [trial + 1, label])
			check(body.propellant_mass > body.landing_fuel_reserve, "Trial %d %s no fuel margin" % [trial + 1, label])
			var entry: Dictionary = body.recovery_details.duplicate()
			entry["trial"] = trial + 1
			entry["vehicle"] = body.vehicle_name
			entry["mission_seconds"] = sm.mission_elapsed_time
			report.append(entry)
			print(JSON.stringify(entry))
		check(gm.platform_a.global_position == fixed_a and gm.platform_b.global_position == fixed_b, "Platforms moved")
	# Round 4b: the results screen freezes the mission tree; unpause for the independent
	# controller checks below (they run outside the mission flow).
	paused = false
	# Independent controllers initialized in a recoverable descent, then adversarial cases.
	for name in ["Booster", "Ship"]:
		var body: FlightController = load("res://scenes/%s.tscn" % name.to_lower()).instantiate()
		var deck_target: Vector3 = gm.platform_b.get_deck_target_position() if name == "Ship" else gm.platform_a.get_deck_target_position()
		body.position = Vector3(deck_target.x, 600.0, deck_target.z)
		body.linear_velocity = Vector3(3,-35,0)
		main.get_node("World").add_child(body)
		var guide = load("res://scripts/guidance_%s.gd" % name.to_lower()).new()
		body.add_child(guide)
		guide.setup(body, gm.platform_b.get_deck_target_position() if name == "Ship" else gm.platform_a.get_deck_target_position())
		guide.current_phase = guide.Phase.LANDING_BURN
		# Remove nominal recovered body so the deck is free.
		var nominal = gm.current_ship if name == "Ship" else gm.current_booster
		if _valid(nominal):
			nominal.queue_free()
		else:
			check(false, "Independent %s setup: nominal body %s" % [name, _body_state(nominal)])
		await tick()
		var independent_frames := 0
		for i in 9000:
			await tick()
			independent_frames += 1
			if body.recovery_result != "": break
		if body.recovery_result == "":
			check(false, "Independent %s recovery: no result within %d frames" % [name, independent_frames])
		check(body.is_touchdown, "Independent %s recovery: %s" % [name, body.recovery_result])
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
		abort("Adversarial setup timed out before staging after %d frames (state=%s)" % [staging_frames, StagingManager.MissionState.keys()[sm.current_state]])
		return
	if not _valid(gm.current_booster) or not _valid(gm.current_ship) or not _valid(sm.guidance_booster) or not _valid(sm.guidance_ship):
		abort("Adversarial setup: missing body or guidance (booster=%s ship=%s guidance_booster=%s guidance_ship=%s)" % [_body_state(gm.current_booster), _body_state(gm.current_ship), _body_state(sm.guidance_booster), _body_state(sm.guidance_ship)])
		return
	gm.current_booster.propellant_mass = 0.0
	sm.guidance_ship.target_platform_pos = Vector3(400000, 2, 0)
	await tick(5)
	check(sm.guidance_booster.current_phase == sm.guidance_booster.Phase.LANDING_FAILED, "Fuel starvation not failed")
	check(sm.guidance_ship.current_phase == sm.guidance_ship.Phase.LANDING_FAILED, "Unreachable target not failed")
	check(not gm.current_booster.is_touchdown and not gm.current_ship.is_touchdown, "False success in adversarial scenario")
	write_report()
	print("REGRESSION ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	main.queue_free()
	await tick(2)
	quit(0 if failures.is_empty() else 1)
