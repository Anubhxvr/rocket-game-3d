extends Node
## Shared force-based guidance; each instance owns its own state and target.
const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
enum Phase { IDLE, SEPARATION_CLEARANCE, COAST_TO_APOGEE, COLD_GAS_FLIP, BOOSTBACK_BURN, ENTRY_COAST, AERO_DESCENT, STAGE_2_ASCENT, SECO_AND_COAST, BELLY_FLOP_ENTRY, AERO_BRAKING, FLIP_MANEUVER, LANDING_BURN, TERMINAL_TOUCHDOWN, LANDED_SUCCESS, LANDING_FAILED }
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
# Booster cold-gas flip / boostback telemetry (used by checks and reports).
var cold_gas_flip_seconds := 0.0
var cold_gas_flip_max_rate_deg := 0.0
var cold_gas_flip_rcs_max := 0.0
var cold_gas_flip_altitude := 0.0
var cold_gas_flip_vertical_speed := 0.0
var cold_gas_flip_target_set := false
var cold_gas_flip_dir := Vector3.UP
var boostback_burn_seconds := 0.0
var boostback_target_v := Vector3.ZERO
var boostback_done := false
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
	cold_gas_flip_seconds = 0.0
	cold_gas_flip_max_rate_deg = 0.0
	cold_gas_flip_rcs_max = 0.0
	cold_gas_flip_altitude = 0.0
	cold_gas_flip_vertical_speed = 0.0
	cold_gas_flip_target_set = false
	cold_gas_flip_dir = Vector3.UP
	boostback_burn_seconds = 0.0
	boostback_target_v = Vector3.ZERO
	boostback_done = false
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

## Stopping height for the landing burn. Average the available deceleration over
## the burn (70% of entry mass) and add time for a ship flip or booster attitude
## recovery plus a fixed safety margin.
func _braking_height() -> float:
	if not is_instance_valid(vehicle):
		return 2200.0
	var g := maxf(AtmosphereScript.get_gravity(vehicle.altitude_asl), 0.001)
	var burn_mass := maxf(vehicle.mass * 0.7, vehicle.dry_mass + 1000.0)
	var decel := maxf(2.0, vehicle.max_thrust / burn_mass * 0.85 - g)
	var speed_down := absf(minf(vehicle.linear_velocity.y, 0.0))
	var reaction_time := 4.2 if is_ship else 2.0
	# Height lost during the flip/reorientation (including gravity gain) and the
	# extra stopping distance for the speed gained during that time.
	var gravity_gain := g * reaction_time
	var gravity_extra := (speed_down * gravity_gain + 0.5 * gravity_gain * gravity_gain) / decel
	var stopping := speed_down * speed_down / (2.0 * decel) + speed_down * reaction_time + 0.5 * g * reaction_time * reaction_time + gravity_extra + 800.0
	# Thick atmospheres slow a booster with drag as it falls. Keep the landing-burn
	# gate low enough that drag does its share instead of burning fuel at altitude.
	var rho_surface := float(AtmosphereScript.get_active_planet().get("surface_density", 1.225))
	if not is_ship and rho_surface > 0.6:
		return minf(stopping, 7000.0)
	return stopping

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
		# Do not fail an already-landed vehicle inside the 0.75 s touchdown settle
		# window: losing the last fuel while resting safely on the deck is not a
		# recovery failure.
		var settling: bool = vehicle.contact_time > 0.0 and vehicle.legs_deployed and vehicle.check_touchdown_conditions().is_safe
		if not settling:
			_fail("FUEL_EXHAUSTED")
			return
	# Long-range ascents, boostback and high-altitude entry can be far from the target;
	# enforce the 20 km reach limit only for the final landing phases or below 5 km.
	# A 300 km hard bound still catches targets outside the map.
	var terminal_phase := current_phase in [Phase.FLIP_MANEUVER, Phase.LANDING_BURN, Phase.TERMINAL_TOUCHDOWN]
	var altitude_above_target := maxf(0.0, -error.y)
	if elapsed > recovery_timeout or (terminal_phase and target_error_dist > 20000.0) or (altitude_above_target < 5000.0 and target_error_dist > 20000.0 and vehicle.linear_velocity.y < 0.0) or target_error_dist > 300000.0:
		_fail("UNREACHABLE")
		return
	# Terminal landing gear: deploy once below 150 m in manual flight too, so a
	# manual descent can pass the legs_deployed touchdown gate.
	var h := maxf(0.0, -error.y)
	if vehicle.vehicle_name != "Stack":
		vehicle.deploy_legs(h < 150.0)
	if not vehicle.is_autopilot:
		return
	phase_timer += delta
	var v := velocity
	var g := maxf(AtmosphereScript.get_gravity(vehicle.altitude_asl), 0.001)
	var fall_time := maxf(2.0, (v.y + sqrt(v.y * v.y + 2.0 * g * h)) / g)
	var horizontal := Vector3(error.x, 0, error.z)
	var horizontal_v := Vector3(v.x, 0, v.z)
	# The ship may cross tens of km downrange during ascent/coast, so allow a larger
	# horizontal correction there. Terminal phases keep the tight 90 m/s / 5 m/s^2 limits.
	var steering_phase := current_phase in [Phase.STAGE_2_ASCENT, Phase.SECO_AND_COAST, Phase.BELLY_FLOP_ENTRY, Phase.AERO_DESCENT]
	var boostback_phase := (not is_ship) and current_phase == Phase.BOOSTBACK_BURN
	var max_desired_h := 500.0 if (is_ship and steering_phase) else (600.0 if boostback_phase else 90.0)
	var max_h_accel := 10.0 if ((is_ship and steering_phase) or boostback_phase) else 5.0
	# Steering phases and boostback aim to arrive at the platform at touchdown time
	# (factor 1.0); terminal phases keep the tighter 0.65 lead factor used for landing.
	var lead_factor := 1.0 if (steering_phase or boostback_phase) else 0.65
	var desired_v := (horizontal / maxf(8.0, fall_time * lead_factor)).limit_length(max_desired_h)
	var horizontal_accel := ((desired_v - horizontal_v) * 0.4).limit_length(max_h_accel)
	var boost_up := 1.5 if g < 15.0 else maxf(1.5, g * 0.65)
	match current_phase:
		Phase.SEPARATION_CLEARANCE:
			vehicle.set_engine(false)
			vehicle.steer_towards(Vector3.UP, 2.0, 2.5)
			if phase_timer > 2.5:
				change_phase(Phase.COAST_TO_APOGEE)
		Phase.COAST_TO_APOGEE:
			# Engine off: coast to the top of the arc before the cold-gas flip.
			vehicle.set_engine(false)
			var coast_dir := v.normalized() if v.length() > 5.0 else Vector3.UP
			vehicle.steer_towards(coast_dir, 1.5, 2.5)
			if v.y <= 30.0 or phase_timer > 320.0:
				change_phase(Phase.COLD_GAS_FLIP)
		Phase.COLD_GAS_FLIP:
			# Gentle RCS-only flip near apogee: engine stays off and the commanded
			# attitude moves toward the boostback thrust direction (~10 deg/s).
			vehicle.set_engine(false)
			if not cold_gas_flip_target_set:
				cold_gas_flip_target_set = true
				cold_gas_flip_dir = Vector3.UP
				if horizontal.length() > 1.0:
					# Aim just above horizontal (the boostback thrust direction).
					cold_gas_flip_dir = (horizontal.normalized() + Vector3.UP * 0.12).normalized()
			var current_up := vehicle.global_basis.y.normalized()
			var angle := current_up.angle_to(cold_gas_flip_dir)
			var axis := current_up.cross(cold_gas_flip_dir)
			# Aim ~22 deg ahead of the current attitude so the PD controller produces a
			# steady, gentle RCS rotation (~15 deg/s) instead of a tiny error.
			var lookahead := minf(angle, deg_to_rad(22.0))
			var target_up := current_up
			if axis.length() > 0.0001:
				target_up = current_up.rotated(axis.normalized(), lookahead)
			vehicle.steer_towards(target_up, 2.0, 3.0)
			cold_gas_flip_seconds += delta
			cold_gas_flip_max_rate_deg = maxf(cold_gas_flip_max_rate_deg, rad_to_deg(vehicle.angular_velocity.length()))
			cold_gas_flip_rcs_max = maxf(cold_gas_flip_rcs_max, vehicle.rcs_activity)
			if cold_gas_flip_altitude <= 0.0:
				cold_gas_flip_altitude = position.y
				cold_gas_flip_vertical_speed = v.y
			if angle <= deg_to_rad(4.0) or phase_timer > 30.0:
				boostback_done = false
				change_phase(Phase.BOOSTBACK_BURN)
		Phase.STAGE_2_ASCENT:
			command_acceleration(horizontal_accel + Vector3.UP * (g + 14.0))
			if h + maxf(0.0, v.y) * maxf(0.0, v.y) / (2.0 * g) >= ship_apogee or vehicle.propellant_mass <= ship_ascent_reserve:
				change_phase(Phase.SECO_AND_COAST)
		Phase.BOOSTBACK_BURN:
			# Retrograde boostback burn toward the return velocity needed to reach the
			# platform in the remaining fall time. Burn hard (25 m/s^2) so the burn is
			# short and the booster keeps most of its fall time to coast back.
			if h < maxf(_braking_height(), 2200.0):
				# Never fall past the landing-burn gate while still boosting back.
				boostback_done = true
				vehicle.set_engine(false)
				change_phase(Phase.ENTRY_COAST)
			else:
				var boost_desired := (horizontal / maxf(2.0, fall_time)).limit_length(2000.0)
				boostback_target_v = boost_desired
				var boost_dv := boost_desired - horizontal_v
				if boost_dv.length() > 1.0 and h > 1500.0:
					# Horizontal-only burn keeps the ballistic vertical arc (and the fall-time
					# prediction) valid, so the boostback converges without chasing its own thrust.
					command_acceleration(boost_dv.normalized() * 25.0)
					boostback_burn_seconds += delta
				else:
					boostback_done = true
					vehicle.set_engine(false)
					vehicle.steer_towards(Vector3.UP, 2.0, 2.5)
					change_phase(Phase.ENTRY_COAST)
		Phase.ENTRY_COAST:
			# Mid-course trim closes the gap to the deck while the vehicle is still high.
			# Burns are horizontal-only, so the ballistic vertical arc (and fall-time
			# prediction) stays valid. Terminal guidance handles the last few metres.
			var entry_gate := maxf(_braking_height(), 2200.0)
			if h < entry_gate:
				change_phase(Phase.AERO_DESCENT)
			else:
				var coast_desired := (horizontal / maxf(2.0, fall_time)).limit_length(2000.0)
				var coast_dv := coast_desired - horizontal_v
				if h > maxf(9000.0, entry_gate * 1.2 + 1500.0) and coast_dv.length() > 1.0 and target_error_dist > 25.0:
					command_acceleration(coast_dv.normalized() * clampf(coast_dv.length() * 0.8, 3.0, 8.0))
				else:
					vehicle.set_engine(false)
					vehicle.steer_towards(Vector3.UP, 2.0, 3.5)
		Phase.SECO_AND_COAST:
			# Correct predicted impact velocity with a mostly horizontal burn so the
			# ballistic vertical arc (and apogee) stays close to the plan.
			if horizontal_accel.length() > 0.22 and h > 1500.0:
				command_acceleration(horizontal_accel + Vector3.UP * 0.2)
			else:
				vehicle.set_engine(false)
				vehicle.steer_towards(Vector3.UP, 2.0, 3.5)
			if v.y < -20.0:
				change_phase(Phase.BELLY_FLOP_ENTRY if is_ship else Phase.AERO_DESCENT)
		Phase.BELLY_FLOP_ENTRY, Phase.AERO_DESCENT:
			if h < maxf(_braking_height(), 2200.0):
				change_phase(Phase.FLIP_MANEUVER if is_ship else Phase.LANDING_BURN)
			else:
				# Thin-air or airless worlds have almost no drag to steer with, so hold
				# most of the weight while translating. Thick-air ships keep falling fast
				# (drag brakes them) and use a small upward thrust component to turn.
				var thin_air := float(AtmosphereScript.get_active_planet().get("surface_density", 1.225)) <= 0.03
				var need_lateral := target_error_dist > (10.0 if is_ship else 25.0) and horizontal_accel.length() > 0.12
				if need_lateral:
					if thin_air:
						# Hold most of the weight while translating; there is no drag to help.
						var support := maxf(g * 0.9, 1.0)
						var lateral := horizontal_accel.limit_length(support * tan(deg_to_rad(24.0)))
						command_acceleration(lateral + Vector3.UP * support)
					elif is_ship:
						# Thick-air ship: belly-flop sideways thrust mostly cancels horizontal
						# error without fighting gravity; drag keeps braking the fall.
						var lateral := horizontal_accel.limit_length(8.0)
						var support := maxf(0.3, 0.15 * lateral.length())
						command_acceleration(lateral + Vector3.UP * support)
					else:
						var support := maxf(1.5, g * 0.35)
						var lateral := horizontal_accel.limit_length(support * tan(deg_to_rad(55.0)))
						command_acceleration(lateral + Vector3.UP * support)
				else:
					vehicle.set_engine(false)
					vehicle.steer_towards(Vector3.RIGHT if is_ship else Vector3.UP, 2.0, 3.5)
		Phase.FLIP_MANEUVER:
			vehicle.steer_towards(Vector3.UP, 2.0, 3.5)
			vehicle.set_engine(false)
			if vehicle.global_basis.y.dot(Vector3.UP) > 0.97:
				change_phase(Phase.LANDING_BURN)
		Phase.LANDING_BURN, Phase.TERMINAL_TOUCHDOWN:
			# Keep the commanded thrust vector inside a tilt cone. In low gravity a raw
			# 4 m/s^2 lateral command would tilt the rocket past the 0.85 engine alignment
			# gate, cutting thrust and dropping it. The cone widens with altitude for fast
			# horizontal interception and narrows near the deck for a safe upright touchdown.
			var tilt_cap_deg := 8.0 if h < 20.0 else lerpf(8.0, 28.0, clampf((h - 20.0) / 180.0, 0.0, 1.0))
			var desired_horizontal := (horizontal * 0.22).limit_length(35.0)
			var h_gain := 0.8
			if h < 20.0:
				h_gain = 0.5
			if h < 15.0:
				# Cap sideways speed near the deck for a safe touchdown (limit 2.5 m/s).
				desired_horizontal = desired_horizontal.limit_length(maxf(0.0, (h - 1.0) * 0.22))
			var a_horizontal := (desired_horizontal - horizontal_v) * h_gain

			# Allow a faster descent from high apogees so the landing burn does not hover
			# for minutes; the low gate below still slows the vehicle near the deck.
			var descent := minf(250.0, sqrt(maxf(0.0, h) * 6.0) + 0.65)
			# Slow the descent while horizontal error remains, based on the lateral
			# acceleration the current tilt cone can give.
			if target_error_dist > 3.0 and h > 2.0:
				var lateral_est := maxf(0.12, g * tan(deg_to_rad(tilt_cap_deg)) * 0.85)
				var lateral_time := 2.0 * sqrt(target_error_dist / lateral_est)
				descent = minf(descent, maxf(0.4, h / maxf(lateral_time, 2.0)))
			# Also slow down close to the deck while still sliding sideways, so there is
			# time to null horizontal speed before the legs touch.
			if h < 60.0 and horizontal_v.length() > 1.5:
				descent = minf(descent, maxf(0.45, h * 0.08))
			# Smooth low gate: 0.8 m/s at the deck rising continuously with height
			# (a hard jump to 0.8 below 8 m caused a hover limit cycle on low gravity).
			descent = minf(descent, maxf(0.8, h * 0.6 + 0.8))
			var vertical_accel := g + (-descent - v.y) * 1.2
			var vertical_cmd := maxf(0.0, vertical_accel)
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
	# Long boosters have much larger inertia; scale the attitude gains down so the
	# controller does not saturate the gimbal/RCS and overshoot during landing.
	var size_scale := 1.0
	if vehicle.vehicle_name == "Booster":
		size_scale = clampf(70.0 / maxf(vehicle.geometry_booster_height, 70.0), 0.35, 1.0)
	elif vehicle.vehicle_name == "Ship":
		size_scale = clampf(50.0 / maxf(vehicle.geometry_ship_height, 50.0), 0.35, 1.0)
	vehicle.steer_towards(accel.normalized(), 2.5 * size_scale, 3.2 + 1.5 * (1.0 - size_scale))
	var alignment := maxf(0.0, vehicle.global_basis.y.dot(accel.normalized()))
	var throttle := accel.length() * vehicle.mass / vehicle.max_thrust
	# Ignite once the vehicle is within ~53 deg of the requested thrust direction so a
	# tilted handoff (for example from ENTRY_COAST) still brakes immediately.
	vehicle.set_engine(alignment > 0.6, clampf(throttle, 0.0, 1.0))

func get_phase_name() -> String:
	return Phase.keys()[current_phase].replace("_", " ")
