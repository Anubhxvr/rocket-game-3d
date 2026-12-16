extends SceneTree
# Edge-case contract checks for attitude math, mass properties and touchdown classification.
# Run: godot --headless --path . --fixed-fps 60 --script tests/edge_contracts.gd
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func finite_vec(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

func finite_basis(b: Basis) -> bool:
	return finite_vec(b.x) and finite_vec(b.y) and finite_vec(b.z)

func check_attitude_error() -> void:
	# 1. Inverted and near-inverted alignments from several fallback axes.
	var oblique := Vector3(1, 2, 3).normalized()
	var inverted_pairs: Array = [
		[Vector3.UP, Vector3.DOWN, Vector3.RIGHT],
		[Vector3.UP, Vector3.DOWN, Vector3.FORWARD],
		[Vector3.UP, Vector3.DOWN, Vector3.UP], # fallback parallel to current: secondary path
		[Vector3.UP, Vector3.DOWN, Vector3.ZERO], # zero fallback: secondary path
		[Vector3.DOWN, Vector3.UP, Vector3.RIGHT],
		[Vector3.DOWN, Vector3.UP, Vector3.UP], # fallback parallel to both
		[oblique, -oblique, Vector3(0, 0, 1)],
		[Vector3.RIGHT, Vector3.LEFT, Vector3.UP],
	]
	for pair in inverted_pairs:
		var current: Vector3 = pair[0]
		var target: Vector3 = pair[1]
		var fallback: Vector3 = pair[2]
		var error: Vector3 = FlightController.attitude_error(current, target, fallback)
		var label := "inverted %s->%s fb=%s" % [str(current), str(target), str(fallback)]
		check(finite_vec(error), label + ": non-finite " + str(error))
		check(absf(error.length() - PI) < 0.002, label + ": length " + str(error.length()))
		if error.length() > 0.5:
			var axis := error.normalized()
			check(absf(axis.dot(current)) < 0.002 and absf(axis.dot(target)) < 0.002, label + ": axis not perpendicular")

	# Near-inverted: PI-0.001 lands in the antiparallel fallback band; PI-0.2 uses the quaternion path.
	var near_cases: Array = [
		[Vector3.UP.rotated(Vector3.RIGHT, PI - 0.001), Vector3.UP, Vector3.RIGHT, 0.01],
		[Vector3.UP.rotated(Vector3.FORWARD, PI - 0.005), Vector3.UP, Vector3.UP, 0.01],
		[Vector3.UP.rotated(Vector3.RIGHT, PI - 0.2), Vector3.UP, Vector3.RIGHT, 0.005],
		[oblique.rotated(Vector3(0, 0, 1), PI - 0.1), oblique, Vector3(0, 0, 1), 0.005],
	]
	for case in near_cases:
		var current: Vector3 = case[0]
		var target: Vector3 = case[1]
		var fallback: Vector3 = case[2]
		# Expected angle is the true angle between the two unit vectors.
		var expected: float = current.angle_to(target)
		var error: Vector3 = FlightController.attitude_error(current, target, fallback)
		var label := "near-inverted angle=%.3f" % expected
		check(finite_vec(error), label + ": non-finite")
		check(absf(error.length() - expected) <= float(case[3]), label + ": length " + str(error.length()))
		if error.length() > 0.5:
			var axis := error.normalized()
			check(absf(axis.dot(current)) < 0.002 and absf(axis.dot(target)) < 0.002, label + ": axis not perpendicular")
			if error.length() < 0.9999 * PI:
				# Shortest-arc error applied to current must reach the target.
				var rotated := current.rotated(axis, error.length())
				check(rotated.dot(target) > 0.9999, label + ": wrong rotation direction")

	# 2. Small-angle accuracy and zero-target behavior.
	var small_cases: Array = [
		[0.001, Vector3.RIGHT],
		[0.01, Vector3.FORWARD],
		[0.1, Vector3.RIGHT],
		[0.5, Vector3(1, 0, 1).normalized()],
	]
	for case in small_cases:
		var angle: float = case[0]
		var axis: Vector3 = case[1]
		var current := Vector3.UP.rotated(axis, angle)
		var error: Vector3 = FlightController.attitude_error(current, Vector3.UP, axis)
		var label := "small-angle %.3f" % angle
		check(finite_vec(error), label + ": non-finite")
		check(absf(error.length() - angle) < 0.002, label + ": length " + str(error.length()))
		# The error vector is the rotation that moves current back to the target.
		check(absf(error.dot(axis) + angle) < 0.002, label + ": direction " + str(error))
		var rotated := current.rotated(error.normalized(), error.length())
		check(rotated.dot(Vector3.UP) > 0.9999, label + ": does not rotate current to target")

	var zero_error: Vector3 = FlightController.attitude_error(Vector3.UP, Vector3.ZERO, Vector3.RIGHT)
	check(zero_error == Vector3.ZERO, "zero target must return zero error")
	var tiny_target: Vector3 = FlightController.attitude_error(Vector3.UP, Vector3(0.0001, 0, 0), Vector3.RIGHT)
	check(tiny_target == Vector3.ZERO, "tiny target must return zero error")
	var aligned: Vector3 = FlightController.attitude_error(Vector3.UP, Vector3.UP, Vector3.RIGHT)
	check(aligned == Vector3.ZERO, "aligned target must return zero error")
	var scaled_target: Vector3 = FlightController.attitude_error(Vector3.UP.rotated(Vector3.RIGHT, 0.2), Vector3.UP * 3.0, Vector3.RIGHT)
	check(absf(scaled_target.length() - 0.2) < 0.002, "non-unit target must be normalized")

func check_mass_properties() -> void:
	var world := Node3D.new()
	world.name = "EdgeWorld"
	root.add_child(world)
	var specs: Array = [
		["res://scenes/booster.tscn", "Booster", 70.0, 4.5],
		["res://scenes/ship.tscn", "Ship", 50.0, 4.5],
		["res://scenes/rocket_stack.tscn", "Stack", 120.0, 4.5],
	]
	var bodies: Array = []
	for i in specs.size():
		var scene: PackedScene = load(specs[i][0])
		var body: FlightController = scene.instantiate()
		world.add_child(body)
		# Separate the bodies and disable collisions so they fall freely and stay upright.
		body.position = Vector3(float(i) * 500.0, 500.0, 0.0)
		body.collision_layer = 0
		body.collision_mask = 0
		bodies.append(body)
	await physics_frame
	await physics_frame
	for i in bodies.size():
		var body: FlightController = bodies[i]
		var label: String = specs[i][1]
		var height: float = specs[i][2]
		var radius: float = specs[i][3]
		var expected_mass: float = body.dry_mass + body.propellant_mass
		check(absf(body.mass - expected_mass) < 0.5, "%s: mass %.1f != dry+prop %.1f" % [label, body.mass, expected_mass])
		var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
		check(state != null, label + ": no direct body state")
		if state == null:
			continue
		# PhysicsDirectBodyState3D.inverse_inertia is the diagonal (Vector3); the tensor is a Basis.
		var inv: Basis = state.inverse_inertia_tensor
		var inv_diag: Vector3 = state.inverse_inertia
		check(finite_vec(inv_diag) and inv_diag.x > 0.0 and inv_diag.y > 0.0 and inv_diag.z > 0.0,
			label + ": inverse inertia diagonal invalid " + str(inv_diag))
		check(finite_basis(inv), label + ": inverse inertia tensor not finite " + str(inv))
		var diag_max: float = maxf(absf(inv.x.x), maxf(absf(inv.y.y), absf(inv.z.z)))
		check(diag_max > 0.0, label + ": inverse inertia tensor is zero")
		check(inv.determinant() > 0.0, label + ": inverse inertia tensor determinant not positive")
		# Symmetric: off-diagonal pairs must match. Scale-aware tolerance because inertia is ~1e-7..1e-9.
		var eps: float = maxf(1e-12, diag_max * 1e-4)
		check(absf(inv.x.y - inv.y.x) <= eps and absf(inv.x.z - inv.z.x) <= eps and absf(inv.y.z - inv.z.y) <= eps,
			label + ": inverse inertia tensor not symmetric " + str(inv))
		# Tall cylinders are easier to spin about their long axis than broadside.
		check(inv_diag.y > inv_diag.x and inv_diag.y > inv_diag.z,
			label + ": expected axial inverse inertia to exceed transverse " + str(inv_diag))
		var com: Vector3 = body.center_of_mass
		check(is_finite(com.x) and is_finite(com.y) and is_finite(com.z), label + ": center_of_mass not finite")
		check(com.y > 0.0 and com.y < height, "%s: center_of_mass.y %.2f outside 0..%.0f" % [label, com.y, height])
		check(absf(com.x) <= radius and absf(com.z) <= radius, "%s: center_of_mass off axis %s" % [label, str(com)])
		print("EDGE_INERTIA ", label, " mass=", body.mass, " com=", com, " inv_diag=(", str(inv_diag.x), ", ", str(inv_diag.y), ", ", str(inv_diag.z), ")")
	for body in bodies:
		body.queue_free()
	await process_frame
	world.queue_free()
	await process_frame

func check_touchdown_classification() -> void:
	var world := Node3D.new()
	world.name = "EdgeTouchdownWorld"
	root.add_child(world)
	var booster: FlightController = load("res://scenes/booster.tscn").instantiate()
	world.add_child(booster)
	booster.freeze = true
	# [vertical_speed, horizontal_speed, tilt_deg, expect_v, expect_h, expect_tilt, expect_safe]
	var cases: Array = [
		[-2.0, 1.0, 0.0, true, true, true, true],
		[-5.0, 0.5, 0.0, false, true, true, false],
		[-1.0, 3.0, 0.0, true, false, true, false],
		[-1.0, 0.5, 25.0, true, true, false, false],
		[3.0, 2.0, 10.0, true, true, true, true],
		[-4.5, 2.5, 17.9, true, true, true, true],
		[-4.6, 0.0, 0.0, false, true, true, false],
		[-1.0, 2.6, 0.0, true, false, true, false],
		[-1.0, 0.0, 18.5, true, true, false, false],
	]
	for case in cases:
		var vert: float = case[0]
		var horiz: float = case[1]
		var tilt: float = case[2]
		booster.vertical_speed = vert
		booster.horizontal_speed = horiz
		booster.rotation = Vector3(0, 0, deg_to_rad(tilt))
		var result: Dictionary = booster.check_touchdown_conditions()
		for key in ["is_safe", "vert_speed", "horiz_speed", "tilt_deg", "safe_v", "safe_h", "safe_tilt"]:
			check(result.has(key), "touchdown result missing key " + key)
		var label := "touchdown v=%.1f h=%.1f tilt=%.1f" % [vert, horiz, tilt]
		check(result.get("safe_v") == case[3], label + ": safe_v=" + str(result.get("safe_v")))
		check(result.get("safe_h") == case[4], label + ": safe_h=" + str(result.get("safe_h")))
		check(result.get("safe_tilt") == case[5], label + ": safe_tilt=" + str(result.get("safe_tilt")))
		check(result.get("is_safe") == case[6], label + ": is_safe=" + str(result.get("is_safe")))
		check(absf(float(result.get("tilt_deg", -1.0)) - tilt) < 0.05, label + ": tilt_deg=" + str(result.get("tilt_deg")))
	# Custom thresholds must override the defaults.
	booster.vertical_speed = -2.5
	booster.horizontal_speed = 0.5
	booster.rotation = Vector3.ZERO
	var custom: Dictionary = booster.check_touchdown_conditions(2.0, 1.0, 5.0)
	check(custom.get("is_safe") == false and custom.get("safe_v") == false, "custom thresholds ignored")
	booster.vertical_speed = -1.5
	booster.rotation = Vector3(0, 0, deg_to_rad(4.0))
	var custom_safe: Dictionary = booster.check_touchdown_conditions(2.0, 1.0, 5.0)
	check(custom_safe.get("is_safe") == true, "custom safe thresholds reject safe case")
	booster.queue_free()
	await process_frame
	world.queue_free()
	await process_frame

func run() -> void:
	check_attitude_error()
	await check_mass_properties()
	await check_touchdown_classification()
	print("EDGE_CONTRACTS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
