extends SceneTree
# Bounded scenario sweep for the independent recovery controllers.
# Each scenario instantiates a fresh booster or ship above its assigned platform,
# steps real physics frames and records the outcome. No gameplay code is changed.
#
# Expectations per scenario:
#   "safe"    - must end in SAFE_TOUCHDOWN with is_touchdown true.
#               Optional "require_reserve" also demands fuel above landing_fuel_reserve.
#   "fail"    - must end in an honest failure (not SAFE_TOUCHDOWN, never no result).
#   "bounded" - any honest completion is allowed; actuator bounds and finite state are checked.
#               Optional "require_saturation" demands the gimbal reached >= 99% of its range.
# Timestep pairs: the same recoverable scenario at 60 Hz and 120 Hz must both land safely
# with a landing-error difference below TIMESTEP_ERROR_TOLERANCE_M.
#
# Run: godot --headless --path . --fixed-fps 60 --disable-render-loop --script tests/scenario_sweep.gd

const MAX_FRAMES_AT_60HZ := 9000 # 150 s of simulated time per scenario
const GIMBAL_BOUND := 1.0001 # normalized gimbal demand must stay in [-1, 1]
const SATURATION_FRACTION := 0.99
const TIMESTEP_ERROR_TOLERANCE_M := 1.0
const DEFAULT_VELOCITY := Vector3(3.0, -35.0, 0.0)

var failures: Array[String] = []
var records: Array = []
var main: Node3D
var gm: GameManager
var world: Node3D

func _initialize() -> void:
	call_deferred("run")

func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame

func scenarios() -> Array:
	return [
		# High fuel = full tanks (booster 180 t, ship 300 t); also the 60 Hz timestep baselines.
		{"name": "booster_high_fuel", "vehicle": "Booster", "expect": "safe"},
		{"name": "ship_high_fuel", "vehicle": "Ship", "expect": "safe"},
		# Initial attitude tilt offsets (+-10 deg about x/z).
		{"name": "booster_tilt_+10_x", "vehicle": "Booster", "tilt_deg": 10.0, "tilt_axis": Vector3.RIGHT, "expect": "safe"},
		{"name": "booster_tilt_-10_z", "vehicle": "Booster", "tilt_deg": -10.0, "tilt_axis": Vector3(0, 0, 1), "expect": "safe"},
		{"name": "ship_tilt_-10_x", "vehicle": "Ship", "tilt_deg": -10.0, "tilt_axis": Vector3.RIGHT, "expect": "safe"},
		{"name": "ship_tilt_+10_z", "vehicle": "Ship", "tilt_deg": 10.0, "tilt_axis": Vector3(0, 0, 1), "expect": "safe"},
		# Initial angular rate offsets (+-0.2 rad/s): x = pitch, y = roll about the long axis.
		{"name": "booster_rate_+0.2_pitch", "vehicle": "Booster", "angular_rate": Vector3(0.2, 0, 0), "expect": "safe"},
		{"name": "booster_rate_-0.2_roll", "vehicle": "Booster", "angular_rate": Vector3(0, -0.2, 0), "expect": "safe"},
		{"name": "ship_rate_-0.2_pitch", "vehicle": "Ship", "angular_rate": Vector3(-0.2, 0, 0), "expect": "safe"},
		{"name": "ship_rate_+0.2_roll", "vehicle": "Ship", "angular_rate": Vector3(0, 0.2, 0), "expect": "safe"},
		# Inverted and near-inverted ship starts for the flip maneuver.
		{"name": "ship_inverted_flip", "vehicle": "Ship", "tilt_deg": 180.0, "tilt_axis": Vector3.RIGHT, "phase": "FLIP_MANEUVER", "expect": "safe"},
		{"name": "ship_near_inverted_flip", "vehicle": "Ship", "tilt_deg": 170.0, "tilt_axis": Vector3.RIGHT, "phase": "FLIP_MANEUVER", "expect": "safe"},
		# Fuel variation: low fuel still above the landing reserve, then starvation.
		{"name": "booster_low_fuel_65t", "vehicle": "Booster", "fuel": 65000.0, "expect": "safe", "require_reserve": true},
		{"name": "ship_low_fuel_60t", "vehicle": "Ship", "fuel": 60000.0, "expect": "safe", "require_reserve": true},
		{"name": "booster_starvation", "vehicle": "Booster", "fuel": 2000.0, "expect": "fail"},
		{"name": "ship_starvation", "vehicle": "Ship", "fuel": 2000.0, "expect": "fail"},
		# Thrust variation (+-10% engine thrust).
		{"name": "booster_thrust_90pct", "vehicle": "Booster", "thrust_scale": 0.9, "expect": "safe"},
		{"name": "ship_thrust_110pct", "vehicle": "Ship", "thrust_scale": 1.1, "expect": "safe"},
		# Actuator saturation from a large initial attitude error.
		{"name": "booster_large_error_45deg", "vehicle": "Booster", "tilt_deg": 45.0, "tilt_axis": Vector3.RIGHT, "expect": "bounded", "require_saturation": true},
		# Timestep sensitivity pairs (120 Hz runs use the same simulated time cap).
		{"name": "booster_high_fuel_120hz", "vehicle": "Booster", "hz": 120, "expect": "safe"},
		{"name": "ship_high_fuel_120hz", "vehicle": "Ship", "hz": 120, "expect": "safe"},
	]

func timestep_pairs() -> Array:
	return [
		["booster_high_fuel", "booster_high_fuel_120hz"],
		["ship_high_fuel", "ship_high_fuel_120hz"],
	]

func run_scenario(spec: Dictionary) -> Dictionary:
	var name: String = spec["name"]
	var vehicle: String = spec.get("vehicle", "Booster")
	var hz: int = spec.get("hz", 60)
	var previous_hz := Engine.physics_ticks_per_second
	if hz != previous_hz:
		Engine.physics_ticks_per_second = hz
	var platform: OceanPlatform = gm.platform_a if vehicle == "Booster" else gm.platform_b
	var target: Vector3 = platform.get_deck_target_position()
	var body: FlightController = load("res://scenes/%s.tscn" % vehicle.to_lower()).instantiate()
	var start := Vector3(target.x, 600.0, target.z)
	var tilt_rad := deg_to_rad(float(spec.get("tilt_deg", 0.0)))
	var tilt_axis: Vector3 = spec.get("tilt_axis", Vector3.RIGHT)
	var initial_basis := Basis(tilt_axis, tilt_rad) if tilt_rad != 0.0 else Basis.IDENTITY
	body.transform = Transform3D(initial_basis, start)
	body.linear_velocity = spec.get("velocity", DEFAULT_VELOCITY)
	body.angular_velocity = spec.get("angular_rate", Vector3.ZERO)
	var fuel: float = spec.get("fuel", -1.0)
	if fuel >= 0.0:
		body.propellant_mass = clampf(fuel, 0.0, body.max_propellant)
	var thrust_scale: float = spec.get("thrust_scale", 1.0)
	if thrust_scale != 1.0:
		body.max_thrust *= thrust_scale
	world.add_child(body)
	var guide = load("res://scripts/guidance_%s.gd" % vehicle.to_lower()).new()
	body.add_child(guide)
	guide.setup(body, target)
	guide.current_phase = guide.Phase.FLIP_MANEUVER if spec.get("phase", "LANDING_BURN") == "FLIP_MANEUVER" else guide.Phase.LANDING_BURN
	await tick(1)

	var start_fuel := body.propellant_mass
	var frames := 0
	var max_gimbal := 0.0
	var sat_frames := 0
	var finite := true
	var gimbal_bounded := true
	# Same simulated time cap at every tick rate.
	var max_frames: int = MAX_FRAMES_AT_60HZ * hz / 60
	while body.recovery_result == "" and frames < max_frames and finite:
		await tick(1)
		frames += 1
		if not is_finite(body.gimbal_pitch) or not is_finite(body.gimbal_yaw):
			finite = false
			break
		var gimbal := maxf(absf(body.gimbal_pitch), absf(body.gimbal_yaw))
		max_gimbal = maxf(max_gimbal, gimbal)
		if gimbal >= SATURATION_FRACTION:
			sat_frames += 1
		if gimbal > GIMBAL_BOUND:
			gimbal_bounded = false
		if not body.global_position.is_finite() or not body.linear_velocity.is_finite() or not is_finite(body.propellant_mass):
			finite = false
			break

	var result: String = body.recovery_result if body.recovery_result != "" else "NO_RESULT"
	var details: Dictionary = body.recovery_details.duplicate()
	var record := {
		"name": name,
		"vehicle": vehicle,
		"hz": hz,
		"result": result,
		"is_touchdown": body.is_touchdown,
		"error_m": float(details.get("dist_from_center", -1.0)),
		"vert_speed": float(details.get("vert_speed", 0.0)),
		"fuel_left": body.propellant_mass,
		"fuel_used": start_fuel - body.propellant_mass,
		"reserve": body.landing_fuel_reserve,
		"frames": frames,
		"sim_seconds": float(frames) / float(hz),
		"max_gimbal": max_gimbal,
		"sat_frames": sat_frames,
		"finite": finite,
		"gimbal_bounded": gimbal_bounded,
		"pass": true,
	}
	body.queue_free()
	await tick(2)
	if Engine.physics_ticks_per_second != previous_hz:
		Engine.physics_ticks_per_second = previous_hz
		await tick(1)
	return record

func evaluate(spec: Dictionary, m: Dictionary) -> void:
	var name: String = spec["name"]
	var before := failures.size()
	if m["result"] == "NO_RESULT":
		failures.append("%s: no recovery result within %d frames" % [name, m["frames"]])
	if not m["finite"]:
		failures.append("%s: non-finite state during run" % name)
	if not m["gimbal_bounded"]:
		failures.append("%s: gimbal demand exceeded bound (max %.4f)" % [name, m["max_gimbal"]])
	match spec.get("expect", "safe"):
		"safe":
			if m["result"] != "SAFE_TOUCHDOWN" or not m["is_touchdown"]:
				failures.append("%s: expected SAFE_TOUCHDOWN, got %s" % [name, m["result"]])
			if spec.get("require_reserve", false) and m["fuel_left"] <= m["reserve"]:
				failures.append("%s: fuel %.0f kg not above reserve %.0f kg" % [name, m["fuel_left"], m["reserve"]])
		"fail":
			if m["result"] == "SAFE_TOUCHDOWN" or m["is_touchdown"]:
				failures.append("%s: starvation reported false success" % name)
		"bounded":
			if spec.get("require_saturation", false) and m["max_gimbal"] < SATURATION_FRACTION:
				failures.append("%s: large initial error did not reach gimbal saturation (max %.3f)" % [name, m["max_gimbal"]])
	m["pass"] = failures.size() == before

func check_timestep_pair(base_name: String, alt_name: String, by_name: Dictionary) -> void:
	var a: Dictionary = by_name[base_name]
	var b: Dictionary = by_name[alt_name]
	var diff: float = absf(b["error_m"] - a["error_m"])
	print("TIMESTEP_PAIR %s@%dHz err=%.3f m | %s@%dHz err=%.3f m | diff=%.3f m (tol %.2f m) | fuel_left %.0f kg vs %.0f kg" % [
		base_name, a["hz"], a["error_m"], alt_name, b["hz"], b["error_m"], diff,
		TIMESTEP_ERROR_TOLERANCE_M, a["fuel_left"], b["fuel_left"]])
	if a["result"] != "SAFE_TOUCHDOWN" or b["result"] != "SAFE_TOUCHDOWN":
		failures.append("timestep %s/%s: both tick rates must land safely" % [base_name, alt_name])
	if diff > TIMESTEP_ERROR_TOLERANCE_M:
		failures.append("timestep %s/%s: landing error difference %.3f m exceeds %.2f m" % [base_name, alt_name, diff, TIMESTEP_ERROR_TOLERANCE_M])

func run() -> void:
	preload("res://scripts/save_store.gd").delete_file()
	var wall_start := Time.get_ticks_msec()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	gm = main.get_node("GameManager")
	world = main.get_node("World")
	await tick(5)

	var specs := scenarios()
	var by_name := {}
	for spec in specs:
		var m: Dictionary = await run_scenario(spec)
		evaluate(spec, m)
		records.append(m)
		by_name[m["name"]] = m

	for pair in timestep_pairs():
		check_timestep_pair(pair[0], pair[1], by_name)

	print("SCENARIO SUMMARY")
	print("name | vehicle | hz | result | err_m | fuel_left_kg | max_gimbal | sat_frames | frames | sim_s | verdict")
	for m in records:
		print("%s | %s | %d | %s | %.3f | %.0f | %.3f | %d | %d | %.1f | %s" % [
			m["name"], m["vehicle"], m["hz"], m["result"], m["error_m"], m["fuel_left"],
			m["max_gimbal"], m["sat_frames"], m["frames"], m["sim_seconds"],
			"PASS" if m["pass"] else "FAIL"])
	var wall_ms := Time.get_ticks_msec() - wall_start
	print("SCENARIO_SWEEP ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures, " scenarios=", records.size(), " wall_ms=", wall_ms)
	main.queue_free()
	await tick(2)
	quit(0 if failures.is_empty() else 1)
