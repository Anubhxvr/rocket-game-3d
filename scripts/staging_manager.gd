class_name StagingManager
extends Node

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const GuidanceShipScript = preload("res://scripts/guidance_ship.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")

signal countdown_tick(seconds_left: int)
signal liftoff_occurred()
signal staging_occurred(booster_node: Node3D, ship_node: Node3D)
signal mission_concluded(is_full_success: bool, results: Dictionary)
signal stage_notification(msg: String)

enum MissionState {
	PRELAUNCH,
	COUNTDOWN,
	ASCENT,
	SEPARATED_FLIGHT,
	MISSION_COMPLETE
}

@export var staging_altitude: float = 9000.0 # meters
@export var staging_speed: float = 220.0 # m/s
@export var countdown_start_seconds: float = 4.0

var current_state: MissionState = MissionState.PRELAUNCH
var countdown_timer: float = 4.0
var last_reported_second: int = 5
var mission_elapsed_time: float = 0.0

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

func setup_manager(stack: FlightControllerScript, booster_scn: PackedScene, ship_scn: PackedScene, plat_a: Vector3, plat_b: Vector3, launch_site: Node3D = null) -> void:
	mission_elapsed_time = 0.0
	booster_vehicle = null
	ship_vehicle = null
	guidance_booster = null
	guidance_ship = null
	rocket_stack = stack
	booster_scene = booster_scn
	ship_scene = ship_scn
	platform_a_pos = plat_a
	platform_b_pos = plat_b
	launch_site_node = launch_site
	current_state = MissionState.PRELAUNCH
	countdown_timer = countdown_start_seconds
	last_reported_second = int(countdown_start_seconds) + 1

func start_mission_countdown() -> void:
	if current_state == MissionState.PRELAUNCH:
		current_state = MissionState.COUNTDOWN
		countdown_timer = countdown_start_seconds
		last_reported_second = int(countdown_start_seconds) + 1
		stage_notification.emit("T-minus 4 seconds and counting. Automatic launch sequence initiated.")

func _physics_process(delta: float) -> void:
	match current_state:
		MissionState.COUNTDOWN:
			_process_countdown(delta)
		MissionState.ASCENT:
			mission_elapsed_time += delta
			_process_stack_ascent(delta)
		MissionState.SEPARATED_FLIGHT:
			mission_elapsed_time += delta
			_check_mission_conclusion()

func _process_countdown(delta: float) -> void:
	if not is_instance_valid(rocket_stack):
		current_state = MissionState.MISSION_COMPLETE
		stage_notification.emit("Launch failed: vehicle lost during countdown.")
		mission_concluded.emit(false, {"elapsed_time": 0.0})
		return
	countdown_timer -= delta
	var sec := int(ceil(countdown_timer))
	if sec != last_reported_second and sec >= 0:
		last_reported_second = sec
		countdown_tick.emit(sec)
		if AudioManagerScript.instance:
			AudioManagerScript.instance.play_countdown_beep(sec == 0)

	# T-2.0s: Ignition buildup & deluge
	if countdown_timer <= 2.0 and countdown_timer > 0.0:
		if rocket_stack:
			rocket_stack.set_engine(true, 0.45)
		if launch_site_node and launch_site_node.has_method("trigger_ignition_deluge"):
			launch_site_node.trigger_ignition_deluge()

	# T-0.0s: Liftoff!
	if countdown_timer <= 0.0:
		if rocket_stack:
			rocket_stack.set_engine(true, 1.0)
			if countdown_timer < -15.0:
				rocket_stack.finish_recovery("IGNITION_FAILED")
				current_state = MissionState.MISSION_COMPLETE
				mission_concluded.emit(false, {})
				return
			if rocket_stack.current_throttle * rocket_stack.max_thrust < rocket_stack.mass * 9.80665 * 1.05:
				return
			current_state = MissionState.ASCENT
			# Release pad hold-down clamps after measured thrust exceeds weight.
			rocket_stack.freeze = false
		if launch_site_node and launch_site_node.has_method("trigger_liftoff"):
			launch_site_node.trigger_liftoff()
		liftoff_occurred.emit()
		stage_notification.emit("Liftoff! Hold-down release confirmed.")

func _process_stack_ascent(_delta: float) -> void:
	if not is_instance_valid(rocket_stack):
		current_state = MissionState.MISSION_COMPLETE
		stage_notification.emit("Launch failed: vehicle lost during ascent.")
		mission_concluded.emit(false, {"elapsed_time": mission_elapsed_time})
		return

	var alt := rocket_stack.altitude_asl
	if mission_elapsed_time > 300.0 or rocket_stack.propellant_mass <= 0.0 or (mission_elapsed_time > 10.0 and alt < 1.0):
		rocket_stack.finish_recovery("LAUNCH_FAILED")
		current_state = MissionState.MISSION_COMPLETE
		mission_concluded.emit(false, {"elapsed_time": mission_elapsed_time})
		return
	if rocket_stack.is_autopilot:
		_steer_stack((Vector3.UP + Vector3.RIGHT * clampf(alt / 80000.0, 0.0, 0.06)).normalized())
		rocket_stack.set_engine(true, 1.0)
	if alt >= staging_altitude or rocket_stack.vertical_speed >= staging_speed or rocket_stack.propellant_mass < 500000.0:
		perform_stage_separation()

func _steer_stack(desired_up_world: Vector3) -> void:
	if rocket_stack:
		rocket_stack.steer_towards(desired_up_world, 4.0, 2.8)

func perform_stage_separation() -> void:
	if current_state != MissionState.ASCENT:
		return

	current_state = MissionState.SEPARATED_FLIGHT
	stage_notification.emit("MECO confirmed. Staging sequence initiated. Separating Super Heavy Booster and Starship.")

	if AudioManagerScript.instance:
		AudioManagerScript.instance.play_staging()

	var stack_pos := rocket_stack.global_position
	var stack_basis := rocket_stack.global_transform.basis
	var stack_lin_vel := rocket_stack.linear_velocity
	var stack_ang_vel := rocket_stack.angular_velocity
	var rocket_parent := rocket_stack.get_parent()
	var remaining_fuel := rocket_stack.propellant_mass
	var stack_com := rocket_stack.center_of_mass.y

	# Cut stack engines
	rocket_stack.set_engine(false, 0.0)

	# 1. Spawn Booster
	booster_vehicle = booster_scene.instantiate() as FlightControllerScript
	booster_vehicle.name = "Booster"
	booster_vehicle.vehicle_name = "Booster"
	booster_vehicle.propellant_mass = maxf(0.0, remaining_fuel - 300000.0)
	booster_vehicle.max_propellant = 850000.0
	booster_vehicle.max_thrust = 18000000.0
	rocket_parent.add_child(booster_vehicle)
	booster_vehicle.global_position = stack_pos
	booster_vehicle.global_transform.basis = stack_basis
	booster_vehicle.linear_velocity = stack_lin_vel + stack_ang_vel.cross(stack_basis.y * (30.0 - stack_com))
	booster_vehicle.angular_velocity = stack_ang_vel

	# Attach Booster Guidance
	guidance_booster = GuidanceBoosterScript.new()
	guidance_booster.name = "GuidanceBooster"
	booster_vehicle.add_child(guidance_booster)
	guidance_booster.setup(booster_vehicle, platform_a_pos)

	# 2. Spawn Upper Ship
	ship_vehicle = ship_scene.instantiate() as FlightControllerScript
	ship_vehicle.name = "Ship"
	ship_vehicle.vehicle_name = "Ship"
	ship_vehicle.propellant_mass = minf(300000.0, remaining_fuel)
	rocket_parent.add_child(ship_vehicle)
	ship_vehicle.global_position = stack_pos + stack_basis.y * 70.0
	ship_vehicle.global_transform.basis = stack_basis
	# Separation impulse (+6 m/s along vehicle axis)
	var sep_impulse := stack_basis.y * 6.0
	ship_vehicle.linear_velocity = stack_lin_vel + stack_ang_vel.cross(stack_basis.y * (90.0 - stack_com)) + sep_impulse
	booster_vehicle.linear_velocity -= sep_impulse * ship_vehicle.mass / booster_vehicle.mass
	booster_vehicle.add_collision_exception_with(ship_vehicle)
	ship_vehicle.add_collision_exception_with(booster_vehicle)
	var separating_booster := booster_vehicle
	var separating_ship := ship_vehicle
	get_tree().create_timer(3.0, false).timeout.connect(func():
		if is_instance_valid(separating_booster) and is_instance_valid(separating_ship):
			separating_booster.remove_collision_exception_with(separating_ship)
			separating_ship.remove_collision_exception_with(separating_booster))
	ship_vehicle.angular_velocity = stack_ang_vel

	# Attach Ship Guidance
	guidance_ship = GuidanceShipScript.new()
	guidance_ship.name = "GuidanceShip"
	ship_vehicle.add_child(guidance_ship)
	guidance_ship.setup(ship_vehicle, platform_b_pos)

	# Remove stack
	rocket_stack.freeze = true
	rocket_stack.collision_layer = 0
	rocket_stack.collision_mask = 0
	rocket_stack.queue_free()
	rocket_stack = null

	staging_occurred.emit(booster_vehicle, ship_vehicle)
	stage_notification.emit("Staging complete! Booster returning to Platform A; Ship climbing to near space.")

func _check_mission_conclusion() -> void:
	if current_state != MissionState.SEPARATED_FLIGHT:
		return

	var b_status := _stage_status(guidance_booster)
	var s_status := _stage_status(guidance_ship)

	if b_status != 0 and s_status != 0:
		current_state = MissionState.MISSION_COMPLETE
		var b_success := b_status == 1
		var s_success := s_status == 1
		var full_success := b_success and s_success

		var results := {
			"full_success": full_success,
			"booster_success": b_success,
			"ship_success": s_success,
			"elapsed_time": mission_elapsed_time,
			"booster_fuel": booster_vehicle.propellant_mass if is_instance_valid(booster_vehicle) else 0.0,
			"ship_fuel": ship_vehicle.propellant_mass if is_instance_valid(ship_vehicle) else 0.0
		}

		if full_success:
			stage_notification.emit("FULL MISSION SUCCESS! Both Super Heavy and Starship landed safely on their assigned ocean platforms!")
			if AudioManagerScript.instance:
				AudioManagerScript.instance.play_touchdown()
		else:
			stage_notification.emit("Mission concluded. See results screen for recovery analysis.")

		mission_concluded.emit(full_success, results)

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
