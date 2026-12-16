extends SceneTree
# Prints solver inverse inertia tensors for the three vehicle scenes and fails on bad values.
# Run: godot --headless --path . --fixed-fps 60 --script test_inertia.gd
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func finite_basis(b: Basis) -> bool:
	for v in [b.x, b.y, b.z]:
		if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)):
			return false
	return true

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var results: Array = []
	var paths := ["res://scenes/rocket_stack.tscn", "res://scenes/booster.tscn", "res://scenes/ship.tscn"]
	for i in paths.size():
		var body: FlightController = load(paths[i]).instantiate()
		world.add_child(body)
		# Keep bodies apart and collision-free so their tensors reflect pure mass properties.
		body.position = Vector3(float(i) * 500.0, 500.0, 0.0)
		body.collision_layer = 0
		body.collision_mask = 0
		results.append(body)
	await physics_frame
	await physics_frame
	for body in results:
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		if state == null:
			failures.append("%s: null direct state" % body.vehicle_name)
			continue
		var inv_diag: Vector3 = state.inverse_inertia
		var inv: Basis = state.inverse_inertia_tensor
		print(body.vehicle_name, " inverse_inertia=(", str(inv_diag.x), ", ", str(inv_diag.y), ", ", str(inv_diag.z), ")")
		print("  tensor=[", str(inv.x.x), " ", str(inv.x.y), " ", str(inv.x.z), "; ", str(inv.y.x), " ", str(inv.y.y), " ", str(inv.y.z), "; ", str(inv.z.x), " ", str(inv.z.y), " ", str(inv.z.z), "]")
		var valid: bool = finite_basis(inv) and is_finite(inv_diag.x) and is_finite(inv_diag.y) and is_finite(inv_diag.z)
		if not valid or inv_diag.x <= 0.0 or inv_diag.y <= 0.0 or inv_diag.z <= 0.0:
			failures.append("%s: invalid inverse inertia diagonal %s" % [body.vehicle_name, str(inv_diag)])
			continue
		var diag_max: float = maxf(absf(inv.x.x), maxf(absf(inv.y.y), absf(inv.z.z)))
		var eps: float = maxf(1e-15, diag_max * 1e-4)
		if absf(inv.x.y - inv.y.x) > eps or absf(inv.x.z - inv.z.x) > eps or absf(inv.y.z - inv.z.y) > eps:
			failures.append("%s: inverse inertia tensor not symmetric %s" % [body.vehicle_name, str(inv)])
	for body in results:
		body.queue_free()
	await process_frame
	world.queue_free()
	await process_frame
	print("TEST_INERTIA ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
