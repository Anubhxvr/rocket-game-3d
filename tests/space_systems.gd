extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	check(ProjectSettings.get_setting("physics/jolt_physics_3d/limits/max_linear_velocity") >= 8000, "Engine clips reentry speeds")
	var body: FlightController = load("res://scenes/rocket_stack.tscn").instantiate()
	root.add_child(body)
	body.freeze = true
	var inventory := body.fuel_inventory()
	check(absf(inventory.upper_methane + inventory.upper_oxygen - 500000) < 0.01, "Upper-stage isolation")
	body.propellant_mass = 500001
	body.current_throttle = 1
	body.set_engine(true)
	body._update_fuel_and_mass(1)
	check(body.propellant_mass == 500000 and not body.engine_ignited, "Booster drained upper-stage tanks")
	body.propellant_mass = 600000
	body.current_throttle = 1
	body.requested_attitude_torque = Vector3(1e12,0,1e12)
	body._apply_physics_forces(1.0/60)
	check(body.gimbal_force_local.angle_to(Vector3.UP) <= deg_to_rad(body.gimbal_range_deg) + 0.0001, "Gimbal cone bound")
	var movable := body.max_thrust*13.0/33.0
	var expected := body.nozzle_direction*movable+Vector3.UP*(body.max_thrust-movable)
	check(body.gimbal_force_local.distance_to(expected) < 10,"Fixed outer engines incorrectly gimbaled")
	check(body.nozzle_direction.angle_to(Vector3.UP) <= deg_to_rad(body.gimbal_range_deg)+0.0001,"Inner nozzle exceeded cone")
	for i in 13: body.engine_cluster.set_enabled(i,false)
	body._apply_physics_forces(1.0/60)
	check(absf(body.gimbal_force_local.x)+absf(body.gimbal_force_local.z) < 1,"Fixed engines generated gimbal thrust")
	body.altitude_asl = 45000
	body.total_speed = 7500
	body.vertical_speed = -7500
	for i in 600: body._update_thermal(1.0/60)
	check(body.plasma_intensity > 0 and body.char_fraction > 0, "Fast reentry lacks heating/char/plasma")
	var charred := body.char_fraction
	body.total_speed = 0
	for i in 600: body._update_thermal(1.0/60)
	check(body.char_fraction >= charred, "Char damage disappeared on cooling")
	body.queue_free()
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("SPACE SYSTEMS ", "PASS" if failures.is_empty() else "FAIL", failures)
	quit(0 if failures.is_empty() else 1)
