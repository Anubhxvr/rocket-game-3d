extends SceneTree
## Staging contract checks: momentum, fuel ownership, collision suppression, once-only firing, reset.
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
var failures: Array[String] = []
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
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	gm = main.get_node("GameManager")
	sm = main.get_node("StagingManager")
	# Round 5: default mission is earth_orbit_01 (no GuidanceShip); this landing
	# staging contract uses the Earth Coastal twin-landing baseline.
	gm.select_mission("earth_coastal_01")
	for preset in RocketDesignScript.presets():
		if preset.design_name == "Coastal Standard":
			gm.set_rocket_design(preset)
			break
	await tick(10)

	var stack: FlightController = gm.current_stack
	if stack == null or not is_instance_valid(stack):
		check(false, "Setup: initial stack missing")
		finish()
		return

	# Seed a non-trivial stack velocity so momentum conservation is meaningful.
	stack.freeze = false
	var stack_velocity := Vector3(4.0, 190.0, -2.0)
	var stack_ang_velocity := Vector3(0.02, 0.03, -0.01)
	stack.linear_velocity = stack_velocity
	stack.angular_velocity = stack_ang_velocity
	var stack_position: Vector3 = stack.global_position
	var stack_basis: Basis = stack.global_transform.basis
	var stack_mass: float = stack.mass
	var stack_com: float = stack.center_of_mass.y
	var momentum_before: Vector3 = stack_mass * stack.linear_velocity
	var remaining_fuel: float = stack.propellant_mass
	var com_world_before: Vector3 = stack.global_position + stack_basis.y * stack_com

	# Direct call avoids a full ascent; the staging guard requires ASCENT state.
	sm.current_state = StagingManager.MissionState.ASCENT
	sm.perform_stage_separation()

	var booster = gm.current_booster
	var ship = gm.current_ship
	check(is_instance_valid(booster) and is_instance_valid(ship), "Staging: missing booster or ship")
	if not is_instance_valid(booster) or not is_instance_valid(ship):
		finish()
		return
	check(booster != ship, "Staging: stages are not independent")
	check(sm.current_state == StagingManager.MissionState.SEPARATED_FLIGHT, "Staging: state not SEPARATED_FLIGHT")
	check(is_instance_valid(sm.guidance_booster) and sm.guidance_booster.vehicle == booster, "Staging: booster guidance not attached")
	check(is_instance_valid(sm.guidance_ship) and sm.guidance_ship.vehicle == ship, "Staging: ship guidance not attached")

	# 1. Fuel ownership: only remaining booster fuel transfers; upper stage cap is 300 t.
	check(absf(booster.propellant_mass - maxf(0.0, remaining_fuel - 300000.0)) < 0.01, "Fuel: booster fuel %.1f from %.1f" % [booster.propellant_mass, remaining_fuel])
	check(absf(ship.propellant_mass - minf(300000.0, remaining_fuel)) < 0.01, "Fuel: ship fuel %.1f from %.1f" % [ship.propellant_mass, remaining_fuel])
	check(absf(booster.propellant_mass + ship.propellant_mass - remaining_fuel) < 0.01, "Fuel: staging changed total fuel")
	check(booster.max_propellant >= booster.propellant_mass, "Fuel: booster propellant above capacity")

	# 2. Geometry and inherited motion.
	check(booster.global_position.distance_to(stack_position) < 0.5, "Geometry: booster not at stack origin")
	check(ship.global_position.distance_to(stack_position + stack_basis.y * 70.0) < 0.5, "Geometry: ship not at stack upper origin")
	check((booster.angular_velocity - stack_ang_velocity).length() < 0.001, "Motion: booster did not inherit angular velocity")
	check((ship.angular_velocity - stack_ang_velocity).length() < 0.001, "Motion: ship did not inherit angular velocity")

	# 3. Total linear momentum equals the stack momentum (separation impulse is equal and opposite).
	var momentum_after: Vector3 = booster.mass * booster.linear_velocity + ship.mass * ship.linear_velocity
	var momentum_scale: float = maxf(1.0, momentum_before.length())
	var momentum_error: float = (momentum_after - momentum_before).length()
	check(momentum_error <= momentum_scale * 0.0001, "Momentum: error %.3f of %.3f kg*m/s" % [momentum_error, momentum_scale])
	# The equal/opposite impulse must not cancel to zero: the two stages must separate.
	var relative_speed: float = (ship.linear_velocity - booster.linear_velocity).dot(stack_basis.y)
	check(relative_speed > 4.0, "Momentum: no separation velocity between stages (%.3f m/s)" % relative_speed)
	# Combined centre of mass velocity is preserved (compare real centres of mass, not node origins).
	var booster_com_world: Vector3 = booster.global_position + booster.global_basis.y * booster.center_of_mass.y
	var ship_com_world: Vector3 = ship.global_position + ship.global_basis.y * ship.center_of_mass.y
	var com_world_after: Vector3 = (booster.mass * booster_com_world + ship.mass * ship_com_world) / (booster.mass + ship.mass)
	check(com_world_after.distance_to(com_world_before) < 1.0, "Momentum: combined centre of mass jumped (%.3f m)" % com_world_after.distance_to(com_world_before))

	# 4. Collision suppression only between the separating pair.
	check(booster.get_collision_exceptions().has(ship), "Collision: booster exception missing after staging")
	check(ship.get_collision_exceptions().has(booster), "Collision: ship exception missing after staging")

	# 5. Separation cannot fire twice.
	var booster_ref: FlightController = booster
	var ship_ref: FlightController = ship
	var booster_guidance_ref = sm.guidance_booster
	sm.perform_stage_separation()
	check(gm.current_booster == booster_ref and gm.current_ship == ship_ref, "Staging: second call replaced vehicles")
	check(sm.guidance_booster == booster_guidance_ref, "Staging: second call replaced guidance")
	check(_count_named(main.get_node("World"), "Booster") == 1 and _count_named(main.get_node("World"), "Ship") == 1, "Staging: second call spawned duplicate stages")
	check(sm.current_state == StagingManager.MissionState.SEPARATED_FLIGHT, "Staging: second call changed state")

	# 6. Suppression is restored after 6 seconds; the stages fly clear of the pad meanwhile.
	await tick(400)
	check(is_instance_valid(booster_ref) and is_instance_valid(ship_ref), "Collision: stages freed during suppression window")
	if is_instance_valid(booster_ref) and is_instance_valid(ship_ref):
		check(not booster_ref.get_collision_exceptions().has(ship_ref), "Collision: booster exception not restored after 6 s")
		check(not ship_ref.get_collision_exceptions().has(booster_ref), "Collision: ship exception not restored after 6 s")

	# 7. A lost guidance controller must conclude the mission as a failure, not hang.
	var concluded: Array = []
	sm.mission_concluded.connect(func(full_success: bool, results: Dictionary): concluded.append([full_success, results]))
	sm.guidance_booster = null
	sm.guidance_ship = null
	await tick(2)
	check(sm.current_state == StagingManager.MissionState.MISSION_COMPLETE, "Lost guidance: mission did not conclude (state=%s)" % StagingManager.MissionState.keys()[sm.current_state])
	check(concluded.size() == 1, "Lost guidance: mission_concluded emitted %d times" % concluded.size())
	if concluded.size() > 0:
		check(concluded[0][0] == false and concluded[0][1].get("full_success", true) == false, "Lost guidance: conclusion not reported as failure")

	# 8. Restart resets state, timer, guidance and vehicles, then launches again.
	gm.restart_mission()
	await tick(5)
	check(sm.current_state == StagingManager.MissionState.COUNTDOWN or sm.current_state == StagingManager.MissionState.ASCENT, "Reset: countdown did not start (state=%s)" % StagingManager.MissionState.keys()[sm.current_state])
	check(sm.mission_elapsed_time == 0.0, "Reset: elapsed timer %.2f" % sm.mission_elapsed_time)
	check(sm.guidance_booster == null and sm.guidance_ship == null, "Reset: guidance references not cleared")
	check(sm.booster_vehicle == null and sm.ship_vehicle == null, "Reset: vehicle references not cleared")
	check(gm.current_booster == null and gm.current_ship == null, "Reset: game manager vehicles not cleared")
	check(not is_instance_valid(booster_ref) and not is_instance_valid(ship_ref), "Reset: old stages still alive")
	check(is_instance_valid(gm.current_stack) and sm.rocket_stack == gm.current_stack, "Reset: new stack missing")
	if is_instance_valid(gm.current_stack):
		check(gm.current_stack.freeze and gm.current_stack.global_position.is_equal_approx(Vector3(0, 5, 0)), "Reset: stack not held on pad")
	var reset_frames := 0
	while sm.current_state != StagingManager.MissionState.ASCENT and reset_frames < 900:
		await tick()
		reset_frames += 1
	check(sm.current_state == StagingManager.MissionState.ASCENT, "Reset: liftoff did not occur within 900 frames (state=%s)" % StagingManager.MissionState.keys()[sm.current_state])
	if is_instance_valid(gm.current_stack):
		check(not gm.current_stack.freeze, "Reset: stack still frozen after liftoff")

	# 9. Real ascent profile: mission staging targets wired, straight up below 1 km,
	# pitch kick after 1 km, and a prograde gravity turn.
	check(absf(sm.staging_altitude - 30000.0) < 0.01, "Default mission staging altitude wired: %.1f m" % sm.staging_altitude)
	check(absf(sm.staging_speed - 900.0) < 0.01, "Default mission staging speed wired: %.1f m/s" % sm.staging_speed)
	var max_tilt_low := 0.0
	var max_tilt_kick := 0.0
	var ascent_frames := 0
	while ascent_frames < 3000 and sm.current_state == StagingManager.MissionState.ASCENT and is_instance_valid(gm.current_stack):
		await tick()
		ascent_frames += 1
		if not is_instance_valid(gm.current_stack):
			break
		var alt: float = gm.current_stack.altitude_asl
		var tilt: float = rad_to_deg(gm.current_stack.global_basis.y.angle_to(Vector3.UP))
		if alt < 950.0:
			max_tilt_low = maxf(max_tilt_low, tilt)
		elif alt > 1300.0 and alt < 8000.0:
			max_tilt_kick = maxf(max_tilt_kick, tilt)
	check(max_tilt_low < 1.0, "Ascent tilted %.2f deg below 1 km (no early tilt on the pad)" % max_tilt_low)
	check(max_tilt_kick > 1.0, "Ascent did not pitch over after 1 km (max %.2f deg)" % max_tilt_kick)
	check(is_instance_valid(gm.current_stack) and gm.current_stack.altitude_asl > 4000.0, "Ascent did not climb normally after the pitch kick")
	finish()

func _count_named(parent: Node, node_name: String) -> int:
	var count := 0
	for child in parent.get_children():
		if child.name == node_name:
			count += 1
	return count

func finish() -> void:
	print("STAGING_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	if is_instance_valid(main):
		main.queue_free()
	await tick(2)
	quit(0 if failures.is_empty() else 1)
