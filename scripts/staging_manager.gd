class_name StagingManager
extends Node

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const GuidanceShipScript = preload("res://scripts/guidance_ship.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
const OrbitalSessionScript = preload("res://scripts/orbital_session.gd")
const AutoLandScript = preload("res://scripts/auto_land.gd")
## Round 5: both-vehicle end waits 2.5 s after every vehicle is final before the
## outcome card opens (it can be cancelled by starting a deorbit during the hold).
const CONCLUSION_HOLD_S := 2.5
## Round 17: real-time hold after a contact ending, before results/debrief.
const CONTACT_DEBRIEF_HOLD_S := 0.9
## One shared launch threshold: the launch guard and the countdown both use this
## value so a rocket that passes the guard can always lift off.
const LAUNCH_TWR_MIN := 1.05

signal countdown_tick(seconds_left: int)
signal liftoff_occurred()
signal staging_occurred(booster_node: Node3D, ship_node: Node3D)
signal mission_concluded(is_full_success: bool, results: Dictionary)
signal stage_notification(msg: String)
signal orbit_entry_handoff(handoff: Dictionary)

enum MissionState {
	PRELAUNCH,
	COUNTDOWN,
	ASCENT,
	SEPARATED_FLIGHT,
	MISSION_COMPLETE
}

@export var staging_altitude: float = 32000.0 # meters
@export var staging_speed: float = 1000.0 # m/s
@export var countdown_start_seconds: float = 4.0
## Round 20: HUD HOLD freezes only the countdown clock and automatic liftoff.
var countdown_hold: bool = false

# Gravity-turn profile: straight up to ~1 km, a small pitch kick, then follow prograde.
const GRAVITY_TURN_ALTITUDE := 1000.0
const PITCH_KICK_DEG := 12.0
const PITCH_KICK_END_ALTITUDE := 4000.0
const PITCH_KICK_MAX_TIME := 12.0

var current_state: MissionState = MissionState.PRELAUNCH
var _ignition_called: bool = false
var countdown_timer: float = 4.0
var last_reported_second: int = 5
var mission_elapsed_time: float = 0.0
var ascent_phase: String = "VERTICAL"
var ascent_pitch_kick_deg: float = 6.0
var ascent_kick_done: bool = false
var ascent_kick_timer: float = 0.0
var last_staging_altitude: float = 0.0
var last_staging_speed: float = 0.0
var last_staging_time: float = 0.0

# Vehicle references
var rocket_stack: FlightControllerScript = null
var booster_vehicle: FlightControllerScript = null
var ship_vehicle: FlightControllerScript = null

# Guidance controllers
var guidance_booster: GuidanceBoosterScript = null
var guidance_ship: GuidanceShipScript = null

# Scene spawners
var booster_scene: PackedScene = null
var ship_scene: PackedScene = null

# Platforms
var platform_a_pos: Vector3 = Vector3(2200.0, 2.0, 150.0)
var platform_b_pos: Vector3 = Vector3(6500.0, 2.0, -100.0)

# Launch site animation hook
var launch_site_node: Node3D = null

# Mission and rocket configuration. Empty params + null design keep the baseline
# Earth mission numbers used by existing checks.
var mission_params: Dictionary = {}
var rocket_design = null # RocketDesign resource or null for baseline defaults

# Round 5 orbital flight state (only used when flight_profile == "orbit").
var orbit_enabled: bool = false
var orbit_session: OrbitalSession = null
var orbit_entry_jolt: bool = false
var _hold_timer: float = 0.0
var _conclusion_pending: bool = false
var _conclusion_started_ms: int = 0
var _conclusion_base_s: float = 0.0
var _conclusion_contact_s: float = 0.0
var _prev_b_status: int = 0
var _prev_s_status: int = 0
var _last_final_was_contact: bool = false
var _pending_conclusion: Dictionary = {}
## Tests may set this to a fixed millisecond clock; -1 uses real monotonic time.
var conclusion_clock_ms_override: int = -1
## Round 43: orbital docking/refueling operations keep the mission live;
## stable orbit alone must not open the results card mid-maneuver.
var orbit_conclusion_deferred: bool = false
var _handoff_emitted: bool = false
var _stable_orbit_notified: bool = false

## Called by GameManager before a mission starts: mission flight profile and rocket.
func configure_mission(mission: Dictionary, design) -> void:
	mission_params = {
		"ship_apogee": float(mission.get("ship_apogee", 65000.0)),
		"ship_ascent_reserve": float(mission.get("ship_ascent_reserve", 100000.0)),
		"recovery_timeout": float(mission.get("recovery_timeout", 900.0)),
		"ship_propellant": float(mission.get("ship_propellant", 300000.0)),
		"flight_profile": str(mission.get("flight_profile", "twin_landing")),
		"orbit_altitude_m": float(mission.get("orbit_altitude_m", 100000.0)),
		"target_body_id": str(mission.get("target_body_id", "earth")),
		"planet_id": str(mission.get("planet_id", "earth")),
		"booster_reserve_min": float(mission.get("booster_reserve_min", 700000.0)),
	}
	orbit_enabled = str(mission_params.get("flight_profile", "twin_landing")) == "orbit" or bool(mission.get("orbit_mission", false))
	if mission.has("separation_altitude"):
		staging_altitude = float(mission["separation_altitude"])
	if mission.has("separation_speed"):
		staging_speed = float(mission["separation_speed"])
	ascent_pitch_kick_deg = clampf(float(mission.get("pitch_kick_deg", 6.0)), 1.0, 20.0)
	rocket_design = design

func _has_design() -> bool:
	return rocket_design != null and rocket_design.has_method("stack_dry_mass_kg")

func _design_combo() -> Dictionary:
	if not _has_design():
		return {}
	return RocketMathScript.combo_from_design(rocket_design)

func _ship_tank_capacity() -> float:
	var combo := _design_combo()
	if bool(combo.get("valid", false)):
		return maxf(0.0, float(combo.m_ps))
	if _has_design():
		return maxf(0.0, float(rocket_design.ship_propellant_kg()))
	return maxf(0.0, float(mission_params.get("ship_propellant", 300000.0)))

func _booster_tank_capacity() -> float:
	var combo := _design_combo()
	if bool(combo.get("valid", false)):
		return maxf(1.0, float(combo.m_pb))
	if _has_design():
		return maxf(1.0, float(rocket_design.booster_propellant_kg()))
	return 850000.0

func _booster_height() -> float:
	if _has_design():
		return maxf(1.0, float(rocket_design.booster_height_m()))
	return 70.0

func _ship_height() -> float:
	if _has_design():
		return maxf(1.0, float(rocket_design.ship_height_m()))
	return 50.0

func _booster_engine_isp() -> float:
	var combo := _design_combo()
	if bool(combo.get("valid", false)):
		return float(combo.Ib)
	if _has_design():
		var part: Dictionary = PartCatalogScript.get_part("booster_engine", str(rocket_design.booster_engine_id))
		if part.has("isp_s"):
			return float(part["isp_s"])
	return 330.0

func _ship_engine_isp() -> float:
	var combo := _design_combo()
	if bool(combo.get("valid", false)):
		return float(combo.Is)
	if _has_design():
		var part: Dictionary = PartCatalogScript.get_part("ship_engine", str(rocket_design.ship_engine_id))
		return RocketMathScript.part_isp_vac(part)
	return 330.0

# Original staging trigger: remaining stack propellant < 500 t of 1150 t. Scale the
# same fraction for custom rocket tank sizes so small rockets do not stage instantly.
func _ascent_fuel_threshold() -> float:
	var cap := 1150000.0
	if is_instance_valid(rocket_stack) and rocket_stack.max_propellant > 0.0:
		cap = rocket_stack.max_propellant
	if absf(cap - 1150000.0) < 1.0:
		return 500000.0
	return cap * (500000.0 / 1150000.0)

func _recovery_error(body) -> float:
	if is_instance_valid(body):
		var details: Dictionary = body.recovery_details
		if details.has("dist_from_center"):
			var value = details["dist_from_center"]
			if value is float or value is int:
				return float(value)
	return -1.0

func setup_manager(stack: FlightControllerScript, booster_scn: PackedScene, ship_scn: PackedScene, plat_a: Vector3, plat_b: Vector3, launch_site: Node3D = null) -> void:
	mission_elapsed_time = 0.0
	ascent_phase = "VERTICAL"
	ascent_kick_done = false
	ascent_kick_timer = 0.0
	last_staging_altitude = 0.0
	last_staging_speed = 0.0
	last_staging_time = 0.0
	booster_vehicle = null
	ship_vehicle = null
	guidance_booster = null
	guidance_ship = null
	orbit_session = null
	orbit_entry_jolt = false
	reset_conclusion_hold()
	_handoff_emitted = false
	_stable_orbit_notified = false
	rocket_stack = stack
	booster_scene = booster_scn
	ship_scene = ship_scn
	platform_a_pos = plat_a
	platform_b_pos = plat_b
	launch_site_node = launch_site
	current_state = MissionState.PRELAUNCH
	_ignition_called = false
	countdown_timer = countdown_start_seconds
	last_reported_second = int(countdown_start_seconds) + 1

func start_mission_countdown() -> void:
	if current_state == MissionState.PRELAUNCH:
		current_state = MissionState.COUNTDOWN
		_ignition_called = false
		countdown_hold = false
		countdown_timer = countdown_start_seconds
		last_reported_second = int(countdown_start_seconds) + 1
		stage_notification.emit("T-minus 4 seconds and counting. Automatic launch sequence initiated.")

## Complete result dictionary for a failure before stage separation (stack still
## attached): cause, vehicle/stage name, elapsed time and remaining fuel.
func _stack_failure_results(cause: String, elapsed: float) -> Dictionary:
	var fuel := 0.0
	var stack_name := "Stack"
	if is_instance_valid(rocket_stack):
		fuel = rocket_stack.propellant_mass
		stack_name = rocket_stack.vehicle_name
	return {
		"full_success": false,
		"booster_success": false,
		"ship_success": false,
		"elapsed_time": elapsed,
		"booster_fuel": fuel,
		"ship_fuel": 0.0,
		"fuel": fuel,
		"booster_error": -1.0,
		"ship_error": -1.0,
		"cause": cause,
		"stage": stack_name,
		"vehicle": stack_name,
		"stack_failure": true,
	}

## Every mission conclusion goes through here: stop the pad emitters first, then
## emit the conclusion signal with a complete result dictionary.
func _conclude(is_full_success: bool, results: Dictionary) -> void:
	current_state = MissionState.MISSION_COMPLETE
	_hold_timer = 0.0
	if launch_site_node and is_instance_valid(launch_site_node):
		if launch_site_node.has_method("stop_emitters"):
			launch_site_node.stop_emitters()
		elif launch_site_node.has_method("reset_launch_site"):
			launch_site_node.reset_launch_site()
	mission_concluded.emit(is_full_success, results)

func _physics_process(delta: float) -> void:
	match current_state:
		MissionState.COUNTDOWN:
			_process_countdown(delta)
		MissionState.ASCENT:
			mission_elapsed_time += delta
			_process_stack_ascent(delta)
		MissionState.SEPARATED_FLIGHT:
			mission_elapsed_time += delta
			_advance_orbit(delta)
			_check_mission_conclusion()

func _process_countdown(delta: float) -> void:
	if countdown_hold:
		return
	if not is_instance_valid(rocket_stack):
		stage_notification.emit("Launch failed: vehicle lost during countdown.")
		_conclude(false, _stack_failure_results("VEHICLE_LOST", 0.0))
		return
	countdown_timer -= delta
	var sec := int(ceil(countdown_timer))
	if sec != last_reported_second and sec >= 0:
		last_reported_second = sec
		countdown_tick.emit(sec)

	# T-2.0s: Ignition buildup & deluge
	if countdown_timer <= 2.0 and countdown_timer > 0.0:
		if rocket_stack:
			rocket_stack.set_engine(true, 0.45)
		if not _ignition_called:
			_ignition_called = true
			if AudioManagerScript.instance:
				AudioManagerScript.instance.notify_voice("ignition")
		if launch_site_node and launch_site_node.has_method("trigger_ignition_deluge"):
			launch_site_node.trigger_ignition_deluge()

	# T-0.0s: Liftoff!
	if countdown_timer <= 0.0:
		if rocket_stack:
			rocket_stack.set_engine(true, 1.0)
			if countdown_timer < -15.0:
				var elapsed := maxf(0.0, countdown_start_seconds - countdown_timer)
				rocket_stack.finish_recovery("IGNITION_FAILED")
				stage_notification.emit("Launch failed: ignition failed after %.1f s." % elapsed)
				_conclude(false, _stack_failure_results("IGNITION_FAILED", elapsed))
				return
			var local_g := AtmosphereScript.get_gravity(maxf(0.0, rocket_stack.altitude_asl))
			if rocket_stack.current_throttle * rocket_stack.max_thrust < rocket_stack.mass * local_g * LAUNCH_TWR_MIN:
				return
			current_state = MissionState.ASCENT
			# Release pad hold-down clamps after measured thrust exceeds weight.
			rocket_stack.freeze = false
		if launch_site_node and launch_site_node.has_method("trigger_liftoff"):
			launch_site_node.trigger_liftoff()
		liftoff_occurred.emit()
		stage_notification.emit("Liftoff. Hold-down release confirmed.")

func _process_stack_ascent(delta: float) -> void:
	if not is_instance_valid(rocket_stack):
		stage_notification.emit("Launch failed: vehicle lost during ascent.")
		_conclude(false, _stack_failure_results("VEHICLE_LOST", mission_elapsed_time))
		return

	var alt := rocket_stack.altitude_asl
	var speed := rocket_stack.linear_velocity.length()
	if mission_elapsed_time > 300.0 or rocket_stack.propellant_mass <= 0.0 or (mission_elapsed_time > 10.0 and alt < 1.0):
		rocket_stack.finish_recovery("LAUNCH_FAILED")
		stage_notification.emit("Launch failed after %.1f s." % mission_elapsed_time)
		_conclude(false, _stack_failure_results("LAUNCH_FAILED", mission_elapsed_time))
		return
	if rocket_stack.is_autopilot:
		var desired_up := Vector3.UP
		if alt < GRAVITY_TURN_ALTITUDE:
			# Straight up off the pad: no tilt below ~1 km.
			ascent_phase = "VERTICAL"
			desired_up = Vector3.UP
		elif not ascent_kick_done:
			# Small pitch kick toward downrange (+X). Hold it until the velocity vector
			# itself has tilted, so the following prograde turn has a real flight-path angle.
			ascent_phase = "PITCH_KICK"
			var kick_rad := deg_to_rad(ascent_pitch_kick_deg)
			var kick_dir := (Vector3.UP * cos(kick_rad) + Vector3.RIGHT * sin(kick_rad)).normalized()
			desired_up = kick_dir
			ascent_kick_timer += delta
			var vel_dir := rocket_stack.linear_velocity.normalized() if speed > 1.0 else Vector3.UP
			var vel_tilt := vel_dir.angle_to(Vector3.UP)
			if vel_tilt >= kick_rad * 0.8 or alt >= PITCH_KICK_END_ALTITUDE or ascent_kick_timer >= PITCH_KICK_MAX_TIME:
				ascent_kick_done = true
		elif orbit_enabled:
			# Orbital ascent guidance: a smooth pitch program that puts most of the
			# velocity downrange before staging, so the ship can reach 100 km apoapsis.
			ascent_phase = "ORBITAL_PITCH"
			var pitch_frac := clampf((alt - 12000.0) / 20000.0, 0.0, 1.0)
			var theta := deg_to_rad(clampf(pitch_frac * 85.0, 0.0, 86.0))
			desired_up = (Vector3.UP * cos(theta) + Vector3.RIGHT * sin(theta)).normalized()
		else:
			# Gravity turn: follow the direction of travel (prograde).
			ascent_phase = "GRAVITY_TURN"
			desired_up = rocket_stack.linear_velocity.normalized() if speed > 5.0 else Vector3.UP
		_steer_stack(desired_up)
		rocket_stack.set_engine(true, 1.0)
	# Stage at the (altitude, speed) target OR when the booster reaches its 5%
	# return reserve, whichever comes first. The reserve stays in the booster.
	var booster_reserve: float = 0.05 * _booster_tank_capacity()
	var stage_reserve_total: float = _ship_tank_capacity() + booster_reserve
	if (alt >= staging_altitude and speed >= staging_speed) or rocket_stack.propellant_mass <= stage_reserve_total:
		perform_stage_separation()
	elif rocket_stack.propellant_mass <= _ship_tank_capacity() + 1.0:
		# Booster propellant is gone before both staging targets were reached.
		rocket_stack.finish_recovery("LAUNCH_FAILED")
		stage_notification.emit("Launch failed after %.1f s." % mission_elapsed_time)
		_conclude(false, _stack_failure_results("LAUNCH_FAILED", mission_elapsed_time))
		return

func _steer_stack(desired_up_world: Vector3) -> void:
	if rocket_stack:
		rocket_stack.steer_towards(desired_up_world, 4.0, 2.8)

# Cold-gas thrusters must be able to turn the whole stage. The default 10 MN*m
# budget is sized for the 70 m baseline booster; long custom tanks have much more
# inertia, so scale the RCS budget with stage mass and height. The steering loop
# still limits the requested angular acceleration, so larger stages keep a
# gentle, damped flip.
func _rcs_budget_for(stage_wet_mass: float, height: float) -> float:
	return maxf(10000000.0, 0.04 * maxf(stage_wet_mass, 1.0) * height * height)

func perform_stage_separation() -> void:
	if current_state != MissionState.ASCENT:
		return

	last_staging_altitude = rocket_stack.altitude_asl if is_instance_valid(rocket_stack) else 0.0
	last_staging_speed = rocket_stack.linear_velocity.length() if is_instance_valid(rocket_stack) else 0.0
	last_staging_time = mission_elapsed_time
	current_state = MissionState.SEPARATED_FLIGHT
	stage_notification.emit("MECO confirmed at %.1f km and %.0f m/s. Staging sequence initiated. Separating Super Heavy Booster and Starship." % [last_staging_altitude / 1000.0, last_staging_speed])

	var stack_pos := rocket_stack.global_position
	var stack_basis := rocket_stack.global_transform.basis
	var stack_lin_vel := rocket_stack.linear_velocity
	var stack_ang_vel := rocket_stack.angular_velocity
	var rocket_parent := rocket_stack.get_parent()
	var remaining_fuel := rocket_stack.propellant_mass
	var stack_com := rocket_stack.center_of_mass.y

	# Design-driven stage properties (defaults reproduce the original baseline).
	var ship_cap := _ship_tank_capacity()
	var booster_cap := _booster_tank_capacity()
	var booster_dry := 200000.0
	var ship_dry := 100000.0
	var booster_thrust := 18000000.0
	var ship_thrust := 13000000.0
	if _has_design():
		var combo := _design_combo()
		if bool(combo.get("valid", false)):
			booster_dry = float(combo.m_db)
			ship_dry = float(combo.m_ds)
			booster_thrust = float(combo.Tb)
			ship_thrust = float(combo.Ts)
		else:
			booster_dry = float(rocket_design.booster_dry_mass_kg())
			ship_dry = float(rocket_design.ship_dry_mass_kg())
			booster_thrust = float(rocket_design.booster_thrust_n())
			ship_thrust = float(rocket_design.ship_thrust_n())
	var booster_height := _booster_height()
	var ship_height := _ship_height()
	# Inherited point velocities use the scaled stage centres (baseline 30 m / 90 m).
	var booster_pivot := booster_height * (30.0 / 70.0)
	var ship_pivot := booster_height + ship_height * (20.0 / 50.0)

	# Cut stack engines
	rocket_stack.set_engine(false, 0.0)

	# 1. Spawn Booster
	booster_vehicle = booster_scene.instantiate() as FlightControllerScript
	booster_vehicle.name = "Booster"
	booster_vehicle.vehicle_name = "Booster"
	booster_vehicle.dry_mass = booster_dry
	booster_vehicle.propellant_mass = maxf(0.0, remaining_fuel - ship_cap)
	booster_vehicle.max_propellant = booster_cap
	booster_vehicle.max_thrust = booster_thrust
	booster_vehicle.specific_impulse = _booster_engine_isp()
	if _has_design():
		var bcombo := _design_combo()
		if bool(bcombo.get("valid", false)):
			booster_vehicle.specific_impulse_sl = float(bcombo.Ib_sl)
			booster_vehicle.specific_impulse_vac = float(bcombo.Ib_vac)
			booster_vehicle.min_throttle = float(bcombo.booster_throttle_min)
	booster_vehicle.drag_cross_section_side = 450.0 * (booster_height / 70.0)
	booster_vehicle.configure_mass_model(booster_height)
	if _has_design():
		booster_vehicle.configure_visual_design(str(rocket_design.livery_id), str(rocket_design.nose_id), str(rocket_design.fins_id), rocket_design)
	booster_vehicle.rcs_torque = _rcs_budget_for(booster_dry + booster_cap, booster_height)
	rocket_parent.add_child(booster_vehicle)
	booster_vehicle.reset_soot()
	booster_vehicle.trigger_staging_vent()
	booster_vehicle.global_position = stack_pos
	booster_vehicle.global_transform.basis = stack_basis
	booster_vehicle.linear_velocity = stack_lin_vel + stack_ang_vel.cross(stack_basis.y * (booster_pivot - stack_com))
	booster_vehicle.angular_velocity = stack_ang_vel

	# Attach Booster Guidance
	guidance_booster = GuidanceBoosterScript.new()
	guidance_booster.name = "GuidanceBooster"
	booster_vehicle.add_child(guidance_booster)
	guidance_booster.setup(booster_vehicle, platform_a_pos)
	guidance_booster.apply_mission_params(mission_params)
	# Round 29: auto-land uses the existing landing-system requirement. Without
	# a landing system the booster stays manual and the HUD says why.
	var booster_has_gear: bool = AutoLandScript.design_has_landing_system(rocket_design if _has_design() else null)
	booster_vehicle.is_autopilot = booster_has_gear
	booster_vehicle.set_meta("has_landing_system", booster_has_gear)

	# 2. Spawn Upper Ship
	ship_vehicle = ship_scene.instantiate() as FlightControllerScript
	ship_vehicle.name = "Ship"
	ship_vehicle.vehicle_name = "Ship"
	ship_vehicle.dry_mass = ship_dry
	ship_vehicle.propellant_mass = minf(ship_cap, remaining_fuel)
	ship_vehicle.max_propellant = maxf(1.0, ship_cap)
	ship_vehicle.max_thrust = ship_thrust
	ship_vehicle.specific_impulse = _ship_engine_isp()
	if _has_design():
		var scombo := _design_combo()
		if bool(scombo.get("valid", false)):
			ship_vehicle.specific_impulse_sl = float(scombo.Is_sl)
			ship_vehicle.specific_impulse_vac = float(scombo.Is_vac)
			ship_vehicle.min_throttle = float(scombo.ship_throttle_min)
			ship_vehicle.cd_side = 1.30 * float(scombo.get("descent_area_factor", 1.0))
	ship_vehicle.drag_cross_section_side = 450.0 * (ship_height / 50.0)
	ship_vehicle.configure_mass_model(70.0, ship_height)
	if _has_design():
		ship_vehicle.configure_visual_design(str(rocket_design.livery_id), str(rocket_design.nose_id), str(rocket_design.fins_id), rocket_design)
	ship_vehicle.rcs_torque = _rcs_budget_for(ship_dry + ship_cap, ship_height)
	rocket_parent.add_child(ship_vehicle)
	ship_vehicle.reset_soot()
	ship_vehicle.visual_ignition_hold = 0.3
	ship_vehicle.trigger_staging_vent()
	ship_vehicle.global_position = stack_pos + stack_basis.y * booster_height
	ship_vehicle.global_transform.basis = stack_basis
	# Separation impulse (+15 m/s along vehicle axis) so the stages clear each other
	# quickly even in dense air, where the lighter ship decelerates faster than the booster.
	var sep_impulse := stack_basis.y * 15.0
	ship_vehicle.linear_velocity = stack_lin_vel + stack_ang_vel.cross(stack_basis.y * (ship_pivot - stack_com)) + sep_impulse
	booster_vehicle.linear_velocity -= sep_impulse * ship_vehicle.mass / booster_vehicle.mass
	booster_vehicle.add_collision_exception_with(ship_vehicle)
	ship_vehicle.add_collision_exception_with(booster_vehicle)
	var separating_booster := booster_vehicle
	var separating_ship := ship_vehicle
	get_tree().create_timer(6.0, false).timeout.connect(func():
		if is_instance_valid(separating_booster) and is_instance_valid(separating_ship):
			separating_booster.remove_collision_exception_with(separating_ship)
			separating_ship.remove_collision_exception_with(separating_booster))
	ship_vehicle.angular_velocity = stack_ang_vel

	# Attach Ship Guidance (landing missions) or the orbital session (orbit mission).
	if orbit_enabled:
		guidance_ship = null
		_attach_orbit_session(ship_dry, ship_cap, ship_thrust, ship_height)
	else:
		guidance_ship = GuidanceShipScript.new()
		guidance_ship.name = "GuidanceShip"
		ship_vehicle.add_child(guidance_ship)
		guidance_ship.setup(ship_vehicle, platform_b_pos)
		guidance_ship.apply_mission_params(mission_params)

	# Remove stack
	rocket_stack.freeze = true
	rocket_stack.collision_layer = 0
	rocket_stack.collision_mask = 0
	rocket_stack.queue_free()
	rocket_stack = null

	staging_occurred.emit(booster_vehicle, ship_vehicle)
	if orbit_enabled:
		stage_notification.emit("Staging complete. Booster returning to Platform A; Ship on orbital ascent guidance.")
	else:
		stage_notification.emit("Staging complete. Booster returning to Platform A; Ship climbing to near space.")

## Orbit mission: hand the ship's double-precision orbital state to the session.
## The Jolt ship body is frozen until a deorbit entry hands it back for landing.
func _attach_orbit_session(ship_dry: float, ship_cap: float, ship_thrust: float, ship_height: float) -> void:
	orbit_session = OrbitalSessionScript.new("earth", "moon")
	orbit_session.configure_ship(ship_dry, ship_vehicle.propellant_mass, ship_cap, ship_thrust, _ship_engine_isp(), ship_height)
	orbit_session.target_altitude = float(mission_params.get("orbit_altitude_m", 100000.0))
	orbit_session.target_body_altitude = 100000.0
	orbit_session.time = last_staging_time
	orbit_session.begin_after_staging(ship_vehicle.global_position, ship_vehicle.linear_velocity)
	orbit_entry_jolt = false
	_handoff_emitted = false
	_hold_timer = 0.0
	if is_instance_valid(ship_vehicle):
		ship_vehicle.set_engine(false, 0.0)
		ship_vehicle.freeze = true
		ship_vehicle.collision_layer = 0
		ship_vehicle.collision_mask = 0

func _advance_orbit(delta: float) -> void:
	if orbit_session == null or not orbit_enabled:
		return
	if not orbit_entry_jolt and orbit_session.phase != "ENTRY_HANDOFF":
		orbit_session.advance(delta)
		mission_elapsed_time = maxf(mission_elapsed_time, orbit_session.time)
		if is_instance_valid(ship_vehicle):
			ship_vehicle.propellant_mass = clampf(orbit_session.ship_prop, 0.0, ship_vehicle.max_propellant)
		if orbit_session.phase == "STABLE_ORBIT" and not _stable_orbit_notified:
			_stable_orbit_notified = true
			orbit_session.warp_multiplier = 1.0
			stage_notification.emit("Stable orbit reached. Apoapsis %.1f km, periapsis %.1f km." % [orbit_session.apoapsis_alt() / 1000.0, orbit_session.periapsis_alt() / 1000.0])
	if orbit_session.phase == "ENTRY_HANDOFF" and not _handoff_emitted:
		_handoff_emitted = true
		orbit_entry_jolt = true
		orbit_entry_handoff.emit(orbit_session.entry_handoff)

func reset_conclusion_hold() -> void:
	_hold_timer = 0.0
	_conclusion_pending = false
	_conclusion_started_ms = 0
	_conclusion_base_s = 0.0
	_conclusion_contact_s = 0.0
	_prev_b_status = 0
	_prev_s_status = 0
	_last_final_was_contact = false
	_pending_conclusion = {}
	conclusion_clock_ms_override = -1

func conclusion_now_ms() -> int:
	return conclusion_clock_ms_override if conclusion_clock_ms_override >= 0 else Time.get_ticks_msec()

func get_conclusion_hold_state() -> Dictionary:
	return {
		"active": _conclusion_pending,
		"started_ms": _conclusion_started_ms,
		"now_ms": conclusion_now_ms(),
		"base_s": _conclusion_base_s,
		"contact_s": _conclusion_contact_s,
		"hold_timer_s": _hold_timer,
		"snapshot": _pending_conclusion.duplicate(true),
	}

func _is_contact_final(body, guide) -> bool:
	if is_instance_valid(body) and str(body.recovery_result) in ["SAFE_TOUCHDOWN", "HARD_LANDING", "CRASH", "OCEAN_IMPACT", "WRONG_PLATFORM", "PLATFORM_MISS"]:
		return true
	if guide != null:
		return int(guide.current_phase) == int(GuidanceBoosterScript.Phase.LANDING_FAILED)
	return false

func _orbit_ship_status() -> int:
	if orbit_session == null:
		return -1
	if orbit_entry_jolt or is_instance_valid(guidance_ship):
		if is_instance_valid(ship_vehicle) and str(ship_vehicle.recovery_result) != "":
			return 1 if str(ship_vehicle.recovery_result) == "SAFE_TOUCHDOWN" else -1
		return _stage_status(guidance_ship)
	match orbit_session.phase:
		"STABLE_ORBIT":
			return 1
		"FAILED":
			return -1
	return 0

func _build_conclusion_results(b_status: int, s_status: int, elapsed_for_result: float) -> Dictionary:
	var b_success := b_status == 1
	var s_success := s_status == 1
	var full_success := b_success and s_success
	var b_fuel := booster_vehicle.propellant_mass if is_instance_valid(booster_vehicle) else 0.0
	var s_fuel := ship_vehicle.propellant_mass if is_instance_valid(ship_vehicle) else 0.0
	if orbit_enabled and orbit_session != null and not is_instance_valid(ship_vehicle):
		s_fuel = orbit_session.ship_prop
	var b_cause := _stage_cause(guidance_booster, booster_vehicle)
	var s_cause := _stage_cause(guidance_ship, ship_vehicle)
	if orbit_enabled and orbit_session != null:
		if orbit_session.phase == "STABLE_ORBIT":
			s_cause = "STABLE_ORBIT"
		elif s_success:
			s_cause = "SAFE_TOUCHDOWN"
		elif orbit_session.phase == "FAILED":
			s_cause = str(orbit_session.ship_final) if str(orbit_session.ship_final) != "" else "ORBIT_FAILED"

	var results := {
		"full_success": full_success,
		"booster_success": b_success,
		"ship_success": s_success,
		"elapsed_time": elapsed_for_result,
		"booster_fuel": b_fuel,
		"ship_fuel": s_fuel,
		"fuel": b_fuel + s_fuel,
		"booster_error": _recovery_error(booster_vehicle),
		"ship_error": _recovery_error(ship_vehicle),
		"booster_cause": b_cause,
		"ship_cause": s_cause,
		"cause": "RECOVERY_FAILED" if not full_success else "",
		"stage": "Booster" if not b_success else ("Ship" if not s_success else "Stack"),
		"stack_failure": false,
		"flight_profile": "orbit" if orbit_enabled else "twin_landing",
		"booster_state": b_cause,
		"ship_state": s_cause,
		"hold_time_s": CONCLUSION_HOLD_S if orbit_enabled else 0.0,
	}
	if orbit_enabled and orbit_session != null:
		var stable_rec: Dictionary = orbit_session.stable_orbit_record
		if stable_rec.has("apoapsis_m") and stable_rec.has("periapsis_m"):
			results["orbit_apoapsis_km"] = float(stable_rec.apoapsis_m) / 1000.0
			results["orbit_periapsis_km"] = float(stable_rec.periapsis_m) / 1000.0
			results["orbit_e"] = float(stable_rec.get("e", 0.0))
		else:
			var el := orbit_session.elements()
			if bool(el.get("valid", false)):
				if not bool(el.get("hyperbolic", false)):
					results["orbit_apoapsis_km"] = (float(el.apoapsis) - orbit_session.body_radius()) / 1000.0
					results["orbit_periapsis_km"] = (float(el.periapsis) - orbit_session.body_radius()) / 1000.0
					results["orbit_e"] = float(el.e)
		results["orbit_body"] = str(stable_rec.get("body", orbit_session.frame))
	return results

func _check_mission_conclusion() -> void:
	if current_state != MissionState.SEPARATED_FLIGHT:
		return
	if orbit_enabled and orbit_conclusion_deferred:
		_hold_timer = 0.0
		_conclusion_pending = false
		_pending_conclusion = {}
		_conclusion_base_s = 0.0
		_conclusion_contact_s = 0.0
		return

	var b_status := _stage_status(guidance_booster)
	var s_status := _orbit_ship_status() if orbit_enabled else _stage_status(guidance_ship)

	# Remember which stage became final last and whether that ending was a contact.
	if b_status != 0 and _prev_b_status == 0:
		_last_final_was_contact = _is_contact_final(booster_vehicle, guidance_booster)
	if s_status != 0 and _prev_s_status == 0:
		var ship_contact := false
		if orbit_enabled and orbit_session != null and orbit_session.phase == "STABLE_ORBIT" and not is_instance_valid(ship_vehicle):
			ship_contact = false
		else:
			ship_contact = _is_contact_final(ship_vehicle, guidance_ship)
		_last_final_was_contact = ship_contact
	_prev_b_status = b_status
	_prev_s_status = s_status

	if b_status != 0 and s_status != 0:
		if not _conclusion_pending:
			_conclusion_pending = true
			_conclusion_started_ms = conclusion_now_ms()
			_conclusion_base_s = CONCLUSION_HOLD_S if orbit_enabled else 0.0
			_conclusion_contact_s = CONTACT_DEBRIEF_HOLD_S if _last_final_was_contact else 0.0
			# Old orbit results included the 2.5 s hold in elapsed time; keep that
			# exact value and exclude only the new 0.9 s contact hold.
			var elapsed_snapshot := mission_elapsed_time + _conclusion_base_s
			var results := _build_conclusion_results(b_status, s_status, elapsed_snapshot)
			_pending_conclusion = {"full_success": bool(results.get("full_success", false)), "results": results}
		var elapsed_s := float(conclusion_now_ms() - _conclusion_started_ms) / 1000.0
		_hold_timer = elapsed_s
		var total_s := _conclusion_base_s + _conclusion_contact_s
		if elapsed_s + 0.000001 < total_s:
			return
		var snap: Dictionary = _pending_conclusion
		var full_success := bool(snap.get("full_success", false))
		var results: Dictionary = snap.get("results", {})
		_conclusion_pending = false
		_pending_conclusion = {}
		_hold_timer = 0.0
		if full_success:
			if orbit_enabled:
				stage_notification.emit("Mission success. Orbital mission complete; both vehicles accounted for.")
			else:
				stage_notification.emit("Mission success. Both Super Heavy and Starship landed safely on their assigned ocean platforms.")
		else:
			stage_notification.emit("Mission concluded. See results screen for recovery analysis.")
		_conclude(full_success, results)
	else:
		_hold_timer = 0.0
		_conclusion_pending = false
		_pending_conclusion = {}
		_conclusion_base_s = 0.0
		_conclusion_contact_s = 0.0

func _stage_cause(guide, body) -> String:
	if is_instance_valid(body) and str(body.recovery_result) != "":
		return str(body.recovery_result)
	if not is_instance_valid(guide):
		return "LOST"
	match guide.current_phase:
		GuidanceBoosterScript.Phase.LANDED_SUCCESS:
			return "SAFE_TOUCHDOWN"
		GuidanceBoosterScript.Phase.LANDING_FAILED:
			var txt := str(guide.landing_result_text)
			return txt if txt != "" else "LANDING_FAILED"
	return "ACTIVE"

func _stage_status(guide) -> int:
	# 0 = active, 1 = landed, -1 = failed or controller lost.
	if not is_instance_valid(guide):
		return -1
	match guide.current_phase:
		GuidanceBoosterScript.Phase.LANDED_SUCCESS:
			return 1
		GuidanceBoosterScript.Phase.LANDING_FAILED:
			return -1
	return 0
