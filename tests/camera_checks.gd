extends SceneTree
## Headless camera checks: mode cycling, position/ground limits, frame-rate
## independence of smoothing, continuous roll through vertical look angles, and
## view switching before and after staging. Visual camera feel is not checked.

var failures: Array[String] = []

class MovingTarget extends Node3D:
	var linear_velocity: Vector3 = Vector3.ZERO

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _finite(t: Transform3D) -> bool:
	return t.origin.is_finite() and t.basis.x.is_finite() and t.basis.y.is_finite() and t.basis.z.is_finite()

func _rotation_deg(a: Basis, b: Basis) -> float:
	var qa := a.orthonormalized().get_rotation_quaternion()
	var qb := b.orthonormalized().get_rotation_quaternion()
	return rad_to_deg(qa.angle_to(qb))

func _direction(elevation: float, azimuth: float) -> Vector3:
	return Vector3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))

func _simulate(cam: CameraController, vehicle: Node3D, mode: int, delta: float, steps: int) -> Dictionary:
	cam.set_process(false)
	cam.shake_enabled = false
	cam.shake_intensity = 0.0
	cam.current_mode = mode as CameraController.CameraMode
	cam.set_target_vehicle(vehicle, "Stack")
	for i in steps:
		cam._process(delta)
	return {"pos": cam.global_position, "basis": cam.global_basis}

func run() -> void:
	preload("res://scripts/save_store.gd").delete_file()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	var cam: CameraController = gm.camera_controller
	cam.shake_enabled = false
	await process_frame
	await process_frame

	# 1. Every mode reachable by cycling is valid and keeps a finite camera above water.
	var seen := {}
	var mode_count: int = CameraController.CameraMode.size()
	for i in mode_count * 2:
		cam.cycle_camera_mode()
		var mode := int(cam.current_mode)
		check(mode >= 0 and mode < mode_count, "Mode cycle out of range: %d" % mode)
		seen[mode] = true
		for f in 4:
			await process_frame
		check(_finite(cam.global_transform), "Non-finite camera transform in mode %d" % mode)
		check(cam.global_position.y >= 0.0, "Camera below ground in mode %d (y=%.2f)" % [mode, cam.global_position.y])
		check(cam.get_mode_name() != "CAMERA", "Mode %d has no name" % mode)
	check(seen.size() == mode_count, "Camera cycle missed modes, saw %s" % str(seen.keys()))

	# 1b. Orbit camera pitched steeply down near the pad must not sink below sea level.
	cam.current_mode = CameraController.CameraMode.ORBIT
	cam.orbit_pitch = -deg_to_rad(80.0)
	cam.orbit_distance = 15.0
	cam.set_target_vehicle(gm.current_stack, "Stack")
	cam.set_process(false)
	for f in 180:
		cam._process(1.0 / 60.0)
	check(_finite(cam.global_transform), "Orbit camera transform not finite at low pitch")
	check(cam.global_position.y >= 1.0, "Orbit camera below ground: y=%.2f" % cam.global_position.y)

	# 2. Smoothing at 30 fps and 120 fps reaches the same state over the same time.
	# 2. Smoothing at 30 fps and 120 fps reaches the same state over the same time.
	for mode in [CameraController.CameraMode.CHASE, CameraController.CameraMode.LAUNCH_TOWER]:
		var slow := _simulate(cam, gm.current_stack, mode, 1.0 / 30.0, 15)    # 0.5 s
		var fast := _simulate(cam, gm.current_stack, mode, 1.0 / 120.0, 60)   # 0.5 s
		var pos_delta: float = slow["pos"].distance_to(fast["pos"])
		var rot_delta: float = _rotation_deg(slow["basis"], fast["basis"])
		check(pos_delta < 0.02, "Mode %d frame-rate dependent position (%.5f m apart)" % [mode, pos_delta])
		# During a fast swing the tracked target lags by a small O(delta) amount
		# (about 1 deg at 30 fps); the settled orientation below is the strict check.
		check(rot_delta < 2.5, "Mode %d frame-rate dependent look (%.5f deg apart)" % [mode, rot_delta])
		# After the transient has decayed (10 s) both frame rates settle identically.
		var settled_slow := _simulate(cam, gm.current_stack, mode, 1.0 / 30.0, 300)
		var settled_fast := _simulate(cam, gm.current_stack, mode, 1.0 / 120.0, 1200)
		check(settled_slow["pos"].distance_to(settled_fast["pos"]) < 0.02, "Mode %d settles differently by frame rate" % mode)
		check(_rotation_deg(settled_slow["basis"], settled_fast["basis"]) < 0.2, "Mode %d look settles differently by frame rate" % mode)
		# Catch-up is faster now (smooth_speed 12), so check the transient at 0.2 s.
		var early := _simulate(cam, gm.current_stack, mode, 1.0 / 30.0, 6)
		check(settled_slow["pos"].distance_to(early["pos"]) > 1.0, "Mode %d smoothing did not settle over 10 s" % mode)

	# 3. Looking past vertical must stay finite and roll smoothly (no up-vector snap).
	cam.set_process(false)
	var dummy := Node3D.new()
	gm.world_node.add_child(dummy)
	cam.current_mode = CameraController.CameraMode.LAUNCH_TOWER
	cam.tracked_vehicle = dummy
	cam.current_vehicle_name = "Stack"
	cam.global_position = cam.launch_tower_pos
	cam.set_target_vehicle(dummy, "Stack")
	cam.global_position = cam.launch_tower_pos
	for f in 120:
		cam._process(1.0 / 60.0)
	check(_finite(cam.global_transform), "Tower camera transform not finite before vertical sweep")
	for azimuth_deg in [0.0, 90.0, 180.0, 270.0]:
		# Settle at the sweep start before measuring, so the azimuth change is not counted.
		dummy.global_position = cam.launch_tower_pos + _direction(deg_to_rad(60.0), deg_to_rad(azimuth_deg)) * 500.0
		for f in 360:
			cam._process(1.0 / 60.0)
		var max_step := 0.0
		var max_at := 0.0
		var prev := cam.global_basis.orthonormalized()
		var elevations: Array[float] = []
		for tenths in range(600, 902):
			elevations.append(float(tenths) / 10.0)
		for k in range(elevations.size() - 2, -1, -1):
			elevations.append(elevations[k])
		for elevation_deg in elevations:
			dummy.global_position = cam.launch_tower_pos + _direction(deg_to_rad(elevation_deg), deg_to_rad(azimuth_deg)) * 500.0
			cam._process(1.0 / 60.0)
			var current := cam.global_basis.orthonormalized()
			var step := _rotation_deg(prev, current)
			if step > max_step:
				max_step = step
				max_at = elevation_deg
			prev = current
		check(_finite(cam.global_transform), "Vertical sweep produced non-finite camera at azimuth %.0f" % azimuth_deg)
		check(cam.global_position.y >= 0.0, "Vertical sweep put camera below ground at azimuth %.0f" % azimuth_deg)
		check(max_step < 5.0, "Camera roll snapped %.2f deg in one frame at azimuth %.0f (elevation %.1f)" % [max_step, azimuth_deg, max_at])
	# Direct jump to straight up from a horizontal view must also stay finite.
	dummy.global_position = cam.launch_tower_pos + Vector3(0, 500, 0)
	for f in 90:
		cam._process(1.0 / 60.0)
	check(_finite(cam.global_transform), "Camera transform not finite when target is straight up")
	dummy.queue_free()
	await process_frame
	cam._process(1.0 / 60.0)
	check(_finite(cam.global_transform), "Camera transform not finite after tracked target freed")

	# 4. View switching before staging and in separated flight.
	cam.set_process(true)
	cam.current_mode = CameraController.CameraMode.CHASE
	cam.set_target_vehicle(gm.current_stack, "Stack")
	gm._toggle_viewed_vehicle()
	await process_frame
	await process_frame
	check(gm.selected_vehicle == gm.current_stack, "Pre-staging switch left the stack")
	check(cam.tracked_vehicle == gm.current_stack, "Camera target changed before staging")
	check(_finite(cam.global_transform), "Camera transform not finite after pre-staging switch")

	var booster: FlightController = load("res://scenes/booster.tscn").instantiate()
	var ship: FlightController = load("res://scenes/ship.tscn").instantiate()
	booster.position = Vector3(900.0, 600.0, 60.0)
	ship.position = Vector3(3500.0, 600.0, -60.0)
	gm.world_node.add_child(booster)
	gm.world_node.add_child(ship)
	await physics_frame
	# Enter the separated-flight state directly instead of flying a full ascent.
	gm.staging_manager.current_state = StagingManager.MissionState.SEPARATED_FLIGHT
	gm._on_staging_occurred(booster, ship)
	await process_frame
	check(cam.tracked_vehicle == ship, "Camera did not stay on the ship after staging")
	check(gm.selected_vehicle == ship, "Ship was not selected after staging")
	check(_finite(cam.global_transform), "Camera transform not finite after staging")
	for i in 6:
		gm._toggle_viewed_vehicle()
		await process_frame
		await process_frame
		var expected: FlightController = booster if i % 2 == 0 else ship
		check(gm.selected_vehicle == expected, "View switch %d selected the wrong vehicle" % i)
		check(cam.tracked_vehicle == expected, "Camera did not follow selected vehicle on switch %d" % i)
		check(_finite(cam.global_transform), "Camera transform not finite on switch %d" % i)
		check(cam.global_position.y >= 0.0, "Camera below ground on switch %d" % i)

	# 5. Near/far planes cover the enlarged map (platforms far downrange, 600 km ocean).
	check(cam.near > 0.0 and cam.near <= 1.0, "Camera near plane out of range: %.3f" % cam.near)
	check(cam.far >= 600000.0, "Camera far plane too small: %.1f" % cam.far)

	# 6. High-speed chase: feed-forward + look-ahead keeps the vehicle in frame and never trails.
	cam.set_process(false)
	cam.shake_enabled = false
	cam.shake_intensity = 0.0
	var mover := MovingTarget.new()
	gm.world_node.add_child(mover)
	var ahead_offset: Vector3 = cam._look_ahead_offset(Vector3(1800.0, 0.0, 0.0))
	check(ahead_offset.length() > 0.5 and ahead_offset.length() <= cam.max_look_ahead + 0.001, "Look-ahead offset out of range: %.2f m" % ahead_offset.length())
	check(ahead_offset.dot(Vector3.RIGHT) > 0.0, "Look-ahead offset is not along velocity")
	check(cam._look_ahead_offset(Vector3.ZERO).length() < 0.0001, "Look-ahead offset nonzero at rest")
	for velocity in [Vector3(1800.0, 0.0, 0.0), Vector3(900.0, 1500.0, 0.0)]:
		mover.position = Vector3(0.0, 2000.0, 0.0)
		mover.linear_velocity = velocity
		cam.current_mode = CameraController.CameraMode.CHASE
		cam.set_target_vehicle(mover, "Ship")
		var max_angle := 0.0
		var max_dist := 0.0
		for i in 300:  # 5 s at 60 fps
			mover.position += velocity / 60.0
			cam._process(1.0 / 60.0)
			if i >= 60:
				var to_vehicle := mover.global_position + Vector3.UP * 25.0 - cam.global_position
				var angle := rad_to_deg((-cam.global_basis.z).angle_to(to_vehicle))
				max_angle = maxf(max_angle, angle)
				max_dist = maxf(max_dist, cam.global_position.distance_to(mover.global_position))
		check(_finite(cam.global_transform), "High-speed chase camera not finite at %s" % str(velocity))
		check(cam.global_position.y >= 0.0, "High-speed chase camera below ground")
		check(max_dist < 350.0, "Chase camera trailed vehicle at %s: max distance %.1f m" % [str(velocity), max_dist])
		check(max_angle < 35.0, "Vehicle left chase view at %s: max angle %.1f deg" % [str(velocity), max_angle])
		var target_center := mover.global_position + Vector3.UP * 25.0
		var ahead := (cam.last_look_target - target_center).dot(velocity.normalized())
		check(ahead > 0.5 and ahead <= cam.max_look_ahead + 0.1, "Chase look-ahead wrong at %s: %.2f m" % [str(velocity), ahead])
		check(cam.last_velocity.distance_to(velocity) < 0.01, "Chase did not read vehicle velocity at %s" % str(velocity))

	# 7. High-speed chase is frame-rate independent (30 vs 120 fps).
	var chase_results: Array = []
	for fps in [30, 120]:
		mover.position = Vector3(0.0, 2000.0, 0.0)
		mover.linear_velocity = Vector3(1800.0, 0.0, 0.0)
		cam.current_mode = CameraController.CameraMode.CHASE
		cam.set_target_vehicle(mover, "Ship")
		for i in 3 * fps:
			mover.position += mover.linear_velocity / float(fps)
			cam._process(1.0 / float(fps))
		chase_results.append({"rel": cam.global_position - mover.global_position, "basis": cam.global_basis})
	var rel_delta: float = chase_results[0]["rel"].distance_to(chase_results[1]["rel"])
	check(rel_delta < 0.5, "High-speed chase offset depends on frame rate: %.3f m" % rel_delta)
	check(_rotation_deg(chase_results[0]["basis"], chase_results[1]["basis"]) < 0.5, "High-speed chase look depends on frame rate")
	mover.queue_free()
	await process_frame

	print("CAMERA_CHECKS ", "PASS" if failures.is_empty() else "FAIL " + str(failures))
	booster.queue_free()
	ship.queue_free()
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
