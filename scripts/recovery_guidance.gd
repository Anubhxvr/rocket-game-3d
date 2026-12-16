extends Node
## Shared force-based guidance; each instance owns its own state and target.
const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
enum Phase { IDLE, SEPARATION_CLEARANCE, BOOSTBACK_BURN, ENTRY_COAST, AERO_DESCENT, STAGE_2_ASCENT, SECO_AND_COAST, BELLY_FLOP_ENTRY, AERO_BRAKING, FLIP_MANEUVER, LANDING_BURN, TERMINAL_TOUCHDOWN, LANDED_SUCCESS, LANDING_FAILED }
@export var target_platform_pos := Vector3.ZERO
@export var current_phase: Phase = Phase.IDLE
var config = preload("res://assets/default_mission.tres")
# Per-mission flight profile (initialised from the default config resource; staging
# overwrites these from the selected mission's MissionCatalog entry).
var ship_apogee := 18000.0
var ship_ascent_reserve := 100000.0
var recovery_timeout := 650.0
var vehicle: FlightControllerScript
var phase_timer := 0.0
var elapsed := 0.0
var landing_result_text := "ACTIVE"
var target_error_dist := 0.0
var is_ship := false
var peak_altitude := 0.0
# Relay state for very high thrust-to-weight vehicles whose minimum throttle
# exceeds local hover thrust (for example a light ship on the Moon).
var pulse_burn_on := false

func _init() -> void:
	if config:
		ship_apogee = float(config.ship_apogee)
		ship_ascent_reserve = float(config.ship_ascent_reserve)
		recovery_timeout = float(config.recovery_timeout)

## Apply mission-specific apogee, ascent reserve and timeout values.
func apply_mission_params(params: Dictionary) -> void:
	if params.has("ship_apogee") and is_finite(float(params["ship_apogee"])) and float(params["ship_apogee"]) > 0.0:
		ship_apogee = float(params["ship_apogee"])
	if params.has("ship_ascent_reserve") and is_finite(float(params["ship_ascent_reserve"])) and float(params["ship_ascent_reserve"]) >= 0.0:
		ship_ascent_reserve = float(params["ship_ascent_reserve"])
	if params.has("recovery_timeout") and is_finite(float(params["recovery_timeout"])) and float(params["recovery_timeout"]) > 0.0:
		recovery_timeout = float(params["recovery_timeout"])

## Clear all per-flight state so a reused instance starts from the same baseline.
func reset_state() -> void:
	phase_timer = 0.0
	elapsed = 0.0
	landing_result_text = "ACTIVE"
	target_error_dist = 0.0
	peak_altitude = 0.0
	is_ship = false
	pulse_burn_on = false
	current_phase = Phase.IDLE

func setup(body: FlightControllerScript, target: Vector3) -> void:
	reset_state()
	target_platform_pos = target
	if not is_instance_valid(body):
		vehicle = null
		change_phase(Phase.LANDING_FAILED)
		landing_result_text = "NO_VEHICLE"
		return
	vehicle = body
	vehicle.recovery_target = target
	vehicle.has_flown = true
	is_ship = body.vehicle_name == "Ship"
	change_phase(Phase.STAGE_2_ASCENT if is_ship else Phase.SEPARATION_CLEARANCE)

func change_phase(next: Phase) -> void:
	current_phase = next
	phase_timer = 0.0
	if is_instance_valid(vehicle) and next in [Phase.LANDING_BURN, Phase.FLIP_MANEUVER]:
		var manager := vehicle.get_node_or_null("../../StagingManager")
		if manager: manager.stage_notification.emit("%s: %s • press V to switch view" % [vehicle.vehicle_name, get_phase_name()])

func _lose_vehicle() -> void:
	if current_phase != Phase.LANDING_FAILED:
		change_phase(Phase.LANDING_FAILED)
	landing_result_text = "NO_VEHICLE"

## Report a failure result from guidance and update phase/status in the same frame.
func _fail(result: String) -> void:
	if not is_instance_valid(vehicle):
		_lose_vehicle()
		return
	if vehicle.recovery_result == "":
		vehicle.finish_recovery(result)
	_sync_final_phase()

## Mirror the vehicle's own result; success requires confirmed touchdown, not just a label.
func _sync_final_phase() -> void:
	if not is_instance_valid(vehicle):
		_lose_vehicle()
		return
	if vehicle.recovery_result == "":
		return
	var success := vehicle.recovery_result == "SAFE_TOUCHDOWN" and vehicle.is_touchdown
	var final_phase := Phase.LANDED_SUCCESS if success else Phase.LANDING_FAILED
	if current_phase != final_phase:
		change_phase(final_phase)
	landing_result_text = "LANDED_SUCCESS" if success else vehicle.recovery_result

func _physics_process(delta: float) -> void:
	if not is_instance_valid(vehicle):
		_lose_vehicle()
		return
	var position := vehicle.global_position
	var velocity := vehicle.linear_velocity
	if not position.is_finite() or not velocity.is_finite() or not target_platform_pos.is_finite():
		_fail("UNREACHABLE")
		return
	var error := target_platform_pos - position
	target_error_dist = Vector2(error.x, error.z).length()
	peak_altitude = maxf(peak_altitude, position.y)
	if vehicle.recovery_result != "":
		_sync_final_phase()
		return
	elapsed += delta
	if vehicle.propellant_mass <= 0.0:
		_fail("FUEL_EXHAUSTED")
		return
	if elapsed > recovery_timeout or target_error_dist > 20000.0:
		_fail("UNREACHABLE")
		return
	if not vehicle.is_autopilot:
		return
	phase_timer += delta
	var h := maxf(0.0, -error.y)
	var v := velocity
	var g := maxf(AtmosphereScript.get_gravity(vehicle.altitude_asl), 0.001)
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
			if h + maxf(0.0, v.y) * maxf(0.0, v.y) / (2.0 * g) >= ship_apogee or vehicle.propellant_mass <= ship_ascent_reserve:
				change_phase(Phase.SECO_AND_COAST)
		Phase.BOOSTBACK_BURN, Phase.SECO_AND_COAST:
			# Correct predicted impact velocity while preserving a ballistic vertical arc.
			if horizontal_accel.length() > 0.22 and h > 1500.0:
				# On very high gravity (Jupiter) a nearly horizontal burn tips the booster
				# past recovery; add enough upward component to keep the tilt moderate.
				var boost_up := 1.5 if g < 15.0 else maxf(1.5, g * 0.65)
				command_acceleration(horizontal_accel + Vector3.UP * boost_up)
			else:
				vehicle.set_engine(false)
				vehicle.steer_towards(Vector3.UP)
			if v.y < -20.0:
				change_phase(Phase.BELLY_FLOP_ENTRY if is_ship else Phase.AERO_DESCENT)
		Phase.BELLY_FLOP_ENTRY, Phase.AERO_DESCENT:
			var decel := maxf(2.0, vehicle.max_thrust / maxf(vehicle.mass, 1.0) * 0.75 - g)
			var braking_height := v.y * v.y / (2.0 * decel) + absf(v.y) * 5.0 + 400.0
			if h < maxf(braking_height, 2200.0):
				change_phase(Phase.FLIP_MANEUVER if is_ship else Phase.LANDING_BURN)
			else:
				# Thin-air or airless worlds (Mars, Moon, Mercury) have almost no drag to
				# steer with. Let the ship translate toward the deck under power while it
				# keeps falling, so the landing burn starts close to the target.
				var thin_air := float(AtmosphereScript.get_active_planet().get("surface_density", 1.225)) <= 0.03
				if is_ship and thin_air and horizontal_accel.length() > 0.15:
					var hold_accel := g * 0.9
					var lateral := horizontal_accel.limit_length(hold_accel * tan(deg_to_rad(24.0)))
					command_acceleration(lateral + Vector3.UP * hold_accel)
				else:
					vehicle.set_engine(false)
					vehicle.steer_towards(Vector3.RIGHT if is_ship else Vector3.UP)
		Phase.FLIP_MANEUVER:
			vehicle.steer_towards(Vector3.UP)
			vehicle.set_engine(false)
			if vehicle.global_basis.y.dot(Vector3.UP) > 0.97:
				change_phase(Phase.LANDING_BURN)
		Phase.LANDING_BURN, Phase.TERMINAL_TOUCHDOWN:
			vehicle.deploy_legs(h < 150.0)
			var desired_horizontal := (horizontal * 0.16).limit_length(40.0)
			var a_horizontal := (desired_horizontal - horizontal_v) * 0.65
			var descent := minf(65.0, sqrt(maxf(0.0, h) * 3.0) + 0.65)
			# Slow descent until horizontal interception is achievable; bounded by fuel and timeout.
			if target_error_dist > 10.0 and h < 300.0:
				descent = minf(descent, maxf(0.5, h / maxf(5.0, target_error_dist / 10.0)))
			# Also slow down close to the deck while still sliding sideways, so there is
			# time to null horizontal speed before the legs touch.
			if h < 60.0 and horizontal_v.length() > 1.5:
				descent = minf(descent, maxf(0.6, h * 0.08))
			# Smooth low gate: 0.8 m/s at the deck rising continuously with height
			# (a hard jump to 0.8 below 8 m caused a hover limit cycle on low gravity).
			descent = minf(descent, maxf(0.8, h * 0.6 + 0.8))
			var vertical_accel := g + (-descent - v.y) * 1.2
			var vertical_cmd := maxf(0.0, vertical_accel)
			# Keep the commanded thrust vector inside a tilt cone. In low gravity a raw
			# 4 m/s^2 lateral command would tilt the rocket past the 0.85 engine alignment
			# gate, cutting thrust and dropping it. The cone widens with altitude for fast
			# horizontal interception and narrows near the deck for a safe upright touchdown.
			var tilt_cap_deg := 8.0 if h < 20.0 else lerpf(8.0, 28.0, clampf((h - 20.0) / 180.0, 0.0, 1.0))
			var min_thrust_accel := vehicle.min_throttle * vehicle.max_thrust / maxf(vehicle.mass, 1.0)
			var cmd_throttle := vertical_cmd * vehicle.mass / maxf(vehicle.max_thrust, 1.0)
			# Pulse only when the vertical request is below the minimum throttle. During
			# high-speed braking cmd_throttle is large, so normal proportional control runs.
			if min_thrust_accel > g * 1.1 and cmd_throttle < vehicle.min_throttle * 1.1:
				# Minimum throttle alone pushes harder than local gravity (over-powered
				# lander, e.g. a light ship on the Moon). A proportional throttle request
				# would clamp at minimum throttle and hover forever, so pulse the engine:
				# burn at minimum throttle until ascent crosses the target descent rate,
				# then coast down to the lower hysteresis edge and burn again.
				var up_ref := maxf(g, 0.25)
				var a_capped := a_horizontal.limit_length(minf(up_ref * tan(deg_to_rad(tilt_cap_deg)), 12.0))
				var target_v := -descent
				if pulse_burn_on:
					if v.y > target_v + 0.3:
						pulse_burn_on = false
				else:
					if v.y < target_v - 0.3:
						pulse_burn_on = true
				var dir := (a_capped + Vector3.UP * up_ref).normalized()
				vehicle.steer_towards(dir, 2.5, 3.2)
				var alignment := maxf(0.0, vehicle.global_basis.y.dot(dir))
				if pulse_burn_on and alignment > 0.85 and vehicle.propellant_mass > 0.0:
					vehicle.set_engine(true, vehicle.min_throttle)
				else:
					vehicle.set_engine(false)
			else:
				pulse_burn_on = false
				var lateral_cap := minf(vertical_cmd * tan(deg_to_rad(tilt_cap_deg)), 12.0)
				a_horizontal = a_horizontal.limit_length(lateral_cap)
				command_acceleration(a_horizontal + Vector3.UP * vertical_cmd)
			if h < 20.0 and current_phase != Phase.TERMINAL_TOUCHDOWN:
				change_phase(Phase.TERMINAL_TOUCHDOWN)
			if vehicle.contact_time > 0.0:
				vehicle.set_engine(false)

func command_acceleration(accel: Vector3) -> void:
	if not is_instance_valid(vehicle):
		return
	if not accel.is_finite() or accel.length() < 0.01 or vehicle.mass <= 0.0 or vehicle.max_thrust <= 0.0:
		vehicle.set_engine(false)
		return
	vehicle.steer_towards(accel.normalized(), 2.5, 3.2)
	var alignment := maxf(0.0, vehicle.global_basis.y.dot(accel.normalized()))
	var throttle := accel.length() * vehicle.mass / vehicle.max_thrust
	vehicle.set_engine(alignment > 0.85, clampf(throttle, 0.0, 1.0))

func get_phase_name() -> String:
	return Phase.keys()[current_phase].replace("_", " ")
