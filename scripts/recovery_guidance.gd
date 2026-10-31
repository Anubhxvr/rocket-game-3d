extends Node
## Shared force-based guidance; each instance owns its own state and target.
const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
enum Phase { IDLE, SEPARATION_CLEARANCE, BOOSTBACK_BURN, ENTRY_COAST, AERO_DESCENT, STAGE_2_ASCENT, SECO_AND_COAST, BELLY_FLOP_ENTRY, AERO_BRAKING, FLIP_MANEUVER, LANDING_BURN, TERMINAL_TOUCHDOWN, LANDED_SUCCESS, LANDING_FAILED }
@export var target_platform_pos := Vector3.ZERO
@export var current_phase: Phase = Phase.IDLE
var config = preload("res://assets/default_mission.tres")
var vehicle: FlightControllerScript
var phase_timer := 0.0
var elapsed := 0.0
var landing_result_text := "ACTIVE"
var target_error_dist := 0.0
var is_ship := false
var peak_altitude := 0.0

func setup(body: FlightControllerScript, target: Vector3) -> void:
	vehicle = body
	target_platform_pos = target
	vehicle.recovery_target = target
	vehicle.has_flown = true
	is_ship = body.vehicle_name == "Ship"
	change_phase(Phase.STAGE_2_ASCENT if is_ship else Phase.SEPARATION_CLEARANCE)

func change_phase(next: Phase) -> void:
	current_phase = next
	phase_timer = 0.0
	if AudioManager.instance and is_instance_valid(vehicle):
		AudioManager.instance.announce(vehicle.vehicle_name + ". " + get_phase_name())
	if is_instance_valid(vehicle) and next in [Phase.LANDING_BURN, Phase.FLIP_MANEUVER]:
		var manager := vehicle.get_node_or_null("../../StagingManager")
		if manager: manager.stage_notification.emit("%s: %s • press V to switch view" % [vehicle.vehicle_name, get_phase_name()])

func _physics_process(delta: float) -> void:
	if not is_instance_valid(vehicle):
		return
	var error := target_platform_pos - vehicle.global_position
	target_error_dist = Vector2(error.x, error.z).length()
	peak_altitude = maxf(peak_altitude, vehicle.global_position.y)
	if vehicle.recovery_result != "":
		current_phase = Phase.LANDED_SUCCESS if vehicle.is_touchdown else Phase.LANDING_FAILED
		landing_result_text = "LANDED_SUCCESS" if vehicle.is_touchdown else vehicle.recovery_result
		return
	elapsed += delta
	if vehicle.propellant_mass <= 0.0 or elapsed > config.recovery_timeout or target_error_dist > 20000.0:
		vehicle.finish_recovery("FUEL_EXHAUSTED" if vehicle.propellant_mass <= 0.0 else "UNREACHABLE")
		return
	if not vehicle.is_autopilot:
		return
	phase_timer += delta
	var h := maxf(0.0, -error.y)
	var v := vehicle.linear_velocity
	var g := vehicle.gravity_at(vehicle.altitude_asl)
	var fall_time := maxf(8.0, (v.y + sqrt(v.y * v.y + 2.0 * g * h)) / g)
	var horizontal := Vector3(error.x, 0, error.z)
	var horizontal_v := Vector3(v.x, 0, v.z)
	var desired_v := (horizontal / maxf(8.0, fall_time * 0.65)).limit_length(90.0)
	var horizontal_accel := ((desired_v - horizontal_v) * 0.4).limit_length(5.0)
	match current_phase:
		Phase.SEPARATION_CLEARANCE:
			vehicle.set_engine(false)
			vehicle.steer_towards(Vector3.UP)
			if phase_timer > 3.0:
				change_phase(Phase.BOOSTBACK_BURN)
		Phase.STAGE_2_ASCENT:
			command_acceleration(horizontal_accel + Vector3.UP * (g + 14.0))
			if h + maxf(0.0, v.y) * maxf(0.0, v.y) / (2.0 * g) >= config.ship_apogee or vehicle.propellant_mass <= config.ship_ascent_reserve:
				change_phase(Phase.SECO_AND_COAST)
		Phase.BOOSTBACK_BURN, Phase.SECO_AND_COAST:
			# Correct predicted impact velocity while preserving a ballistic vertical arc.
			if horizontal_accel.length() > 0.22 and h > 1500.0:
				command_acceleration(horizontal_accel + Vector3.UP * 1.5)
			else:
				vehicle.set_engine(false)
				vehicle.steer_towards(Vector3.UP)
			if v.y < -20.0:
				change_phase(Phase.BELLY_FLOP_ENTRY if is_ship else Phase.AERO_DESCENT)
		Phase.BELLY_FLOP_ENTRY, Phase.AERO_DESCENT:
			vehicle.set_engine(false)
			vehicle.steer_towards(Vector3.RIGHT if is_ship else Vector3.UP)
			var decel := maxf(2.0, vehicle.available_thrust() / vehicle.mass * 0.75 - g)
			var braking_height := v.y * v.y / (2.0 * decel) + absf(v.y) * 5.0 + 400.0
			if h < maxf(braking_height, 2200.0):
				change_phase(Phase.FLIP_MANEUVER if is_ship else Phase.LANDING_BURN)
		Phase.FLIP_MANEUVER:
			vehicle.steer_towards(Vector3.UP)
			vehicle.set_engine(false)
			if vehicle.global_basis.y.dot(Vector3.UP) > 0.97:
				change_phase(Phase.LANDING_BURN)
		Phase.LANDING_BURN, Phase.TERMINAL_TOUCHDOWN:
			vehicle.deploy_legs(h < 150.0)
			var desired_horizontal := (horizontal * 0.16).limit_length(40.0)
			var a_horizontal := ((desired_horizontal - horizontal_v) * 0.65).limit_length(4.0)
			# Follow a braking envelope rather than hovering down tens of kilometres at 65 m/s.
			var descent := minf(900.0, sqrt(maxf(0.0, h) * 3.0) + 0.65)
			# Slow descent until horizontal interception is achievable; bounded by fuel and timeout.
			if target_error_dist > 10.0 and h < 300.0:
				descent = minf(descent, maxf(0.5, h / maxf(5.0, target_error_dist / 10.0)))
			if h < 30.0 and (target_error_dist > 2.0 or horizontal_v.length() > 1.0):
				# Arrest descent above the deck until lateral interception is safe.
				# A negative descent command climbs back toward the 12 m holding height.
				descent = clampf((h - 12.0) * 0.4, -2.0, 2.0)
			if h < 8.0:
				descent = minf(descent, 0.8)
			var vertical_accel := g + (-descent - v.y) * 1.2
			command_acceleration(a_horizontal + Vector3.UP * maxf(0.0, vertical_accel))
			if h < 20.0:
				current_phase = Phase.TERMINAL_TOUCHDOWN
			if vehicle.contact_time > 0.0:
				vehicle.set_engine(false)

func command_acceleration(accel: Vector3) -> void:
	if accel.length() < 0.01:
		vehicle.set_engine(false)
		return
	# Account for the nozzle's lateral reaction when choosing the body attitude.
	var resultant := vehicle.gimbal_force_local.normalized() if vehicle.gimbal_force_local.length_squared() > 0 else Vector3.UP
	var nozzle_offset := vehicle.global_basis * Vector3(resultant.x, 0, resultant.z)
	vehicle.steer_towards((accel.normalized() - nozzle_offset).normalized(), 2.5, 3.2)
	var alignment := maxf(0.0, vehicle.global_basis.y.dot(accel.normalized()))
	var throttle := accel.length() * vehicle.mass / maxf(1.0, vehicle.available_thrust())
	vehicle.set_engine(alignment > 0.85, clampf(throttle, 0.0, 1.0))

func get_phase_name() -> String:
	return Phase.keys()[current_phase].replace("_", " ")
