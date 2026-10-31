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
var external_ascent := false
var booster_removed := false
var ship_removed := false
var booster_removed_success := false
var ship_removed_success := false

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
	booster_removed = false
	ship_removed = false
	booster_removed_success = false
	ship_removed_success = false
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
	countdown_timer -= delta
	var sec := int(ceil(countdown_timer))
	if sec != last_reported_second and sec >= 0:
		last_reported_second = sec
		countdown_tick.emit(sec)
		if AudioManagerScript.instance:
			AudioManagerScript.instance.play_countdown_beep(sec == 0)
			if sec in [1,2,3]: AudioManagerScript.instance.announce(str(sec), true)
			if sec == 0: AudioManagerScript.instance.announce("Liftoff!", true)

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
			if rocket_stack.current_throttle * rocket_stack.available_thrust() < rocket_stack.mass * 9.80665 * 1.05:
				return
			current_state = MissionState.ASCENT
			# Release pad hold-down clamps after measured thrust exceeds weight.
			rocket_stack.freeze = false
		if launch_site_node and launch_site_node.has_method("trigger_liftoff"):
			launch_site_node.trigger_liftoff()
		liftoff_occurred.emit()
		stage_notification.emit("Liftoff! Hold-down release confirmed.")

func _process_stack_ascent(_delta: float) -> void:
	if external_ascent: return
	if not rocket_stack or not is_instance_valid(rocket_stack):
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
	if rocket_stack.is_autopilot and (alt >= staging_altitude or rocket_stack.vertical_speed >= staging_speed or rocket_stack.propellant_mass <= rocket_stack.isolated_upper_propellant):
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
	var upper_fuel := rocket_stack.isolated_upper_propellant
	var booster_capacity := rocket_stack.max_propellant-upper_fuel
	var recovery_thrust := rocket_stack.booster_recovery_thrust
	var ship_thrust := rocket_stack.upper_stage_thrust
	var stack_com := rocket_stack.center_of_mass.y
	var manual_ship := not rocket_stack.is_autopilot
	var engine_mask := rocket_stack.engine_cluster.enabled.duplicate()

	# Cut stack engines
	rocket_stack.set_engine(false, 0.0)

	# 1. Spawn Booster
	booster_vehicle = booster_scene.instantiate() as FlightControllerScript
	booster_vehicle.name = "Booster"
	booster_vehicle.vehicle_name = "Booster"
	booster_vehicle.propellant_mass = maxf(0.0, remaining_fuel - upper_fuel)
	booster_vehicle.max_propellant = booster_capacity
	booster_vehicle.max_thrust = recovery_thrust
	rocket_parent.add_child(booster_vehicle)
	for index in engine_mask.size(): booster_vehicle.engine_cluster.set_enabled(index, engine_mask[index])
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
	ship_vehicle.propellant_mass = minf(upper_fuel, remaining_fuel)
	ship_vehicle.max_propellant = upper_fuel
	ship_vehicle.max_thrust = ship_thrust
	ship_vehicle.specific_impulse = 375.0
	rocket_parent.add_child(ship_vehicle)
	ship_vehicle.is_autopilot = not manual_ship
	ship_vehicle.global_position = stack_pos + stack_basis.y * 70.0
	ship_vehicle.global_transform.basis = stack_basis
	# Separation impulse (+6 m/s along vehicle axis)
	var sep_impulse := stack_basis.y * 6.0
	ship_vehicle.linear_velocity = stack_lin_vel + stack_ang_vel.cross(stack_basis.y * (90.0 - stack_com)) + sep_impulse
	booster_vehicle.linear_velocity -= sep_impulse * ship_vehicle.mass / booster_vehicle.mass
	booster_vehicle.add_collision_exception_with(ship_vehicle)
	ship_vehicle.add_collision_exception_with(booster_vehicle)
	get_tree().create_timer(3.0, false).timeout.connect(
		_clear_separation_exceptions.bind(weakref(booster_vehicle), weakref(ship_vehicle)))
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

func _clear_separation_exceptions(booster_ref: WeakRef, ship_ref: WeakRef) -> void:
	# A reset can free either stage before the timer fires; never capture their raw nodes.
	var booster := booster_ref.get_ref() as PhysicsBody3D
	var ship := ship_ref.get_ref() as PhysicsBody3D
	if is_instance_valid(booster) and is_instance_valid(ship):
		booster.remove_collision_exception_with(ship)
		ship.remove_collision_exception_with(booster)

func _check_mission_conclusion() -> void:
	if external_ascent: return
	if current_state != MissionState.SEPARATED_FLIGHT:
		return

	var booster_done := booster_removed
	var ship_done := ship_removed

	if is_instance_valid(guidance_booster):
		booster_done = (guidance_booster.current_phase == GuidanceBoosterScript.Phase.LANDED_SUCCESS or guidance_booster.current_phase == GuidanceBoosterScript.Phase.LANDING_FAILED)
	if is_instance_valid(guidance_ship):
		ship_done = (guidance_ship.current_phase == GuidanceShipScript.Phase.LANDED_SUCCESS or guidance_ship.current_phase == GuidanceShipScript.Phase.LANDING_FAILED)

	if booster_done and ship_done:
		current_state = MissionState.MISSION_COMPLETE
		var b_success := booster_removed_success or (is_instance_valid(guidance_booster) and guidance_booster.current_phase == GuidanceBoosterScript.Phase.LANDED_SUCCESS)
		var s_success := ship_removed_success or (is_instance_valid(guidance_ship) and guidance_ship.current_phase == GuidanceShipScript.Phase.LANDED_SUCCESS)
		var full_success := b_success and s_success

		var results := {
			"full_success": full_success,
			"booster_success": b_success,
			"ship_success": s_success,
			"elapsed_time": mission_elapsed_time,
			"booster_fuel": booster_vehicle.propellant_mass if booster_vehicle else 0.0,
			"ship_fuel": ship_vehicle.propellant_mass if ship_vehicle else 0.0
		}

		if full_success:
			stage_notification.emit("FULL MISSION SUCCESS! Both Super Heavy and Starship landed safely on their assigned ocean platforms!")
			if AudioManagerScript.instance:
				AudioManagerScript.instance.play_touchdown()
		else:
			stage_notification.emit("Mission concluded. See results screen for recovery analysis.")

		mission_concluded.emit(full_success, results)
