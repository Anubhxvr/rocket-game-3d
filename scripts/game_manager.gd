class_name GameManager
extends Node

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")
const CameraControllerScript = preload("res://scripts/camera_controller.gd")
const HUDControllerScript = preload("res://scripts/hud_controller.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const OceanPlatformScript = preload("res://scripts/ocean_platform.gd")
const LaunchSiteScript = preload("res://scripts/launch_site.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")

# Node References in Scene
@export var camera_controller: CameraControllerScript
@export var hud_controller: HUDControllerScript
@export var staging_manager: StagingManagerScript
@export var launch_site: LaunchSiteScript
@export var platform_a: OceanPlatformScript
@export var platform_b: OceanPlatformScript
@export var environment_world: WorldEnvironment
@export var directional_sun: DirectionalLight3D
@export var world_node: Node3D
@export var menu_controller: Control

# Packed Scenes for Vehicle Spawning
var stack_scene: PackedScene = null
var booster_scene: PackedScene = null
var ship_scene: PackedScene = null

# Vehicles
var current_stack: FlightControllerScript = null
var current_booster: FlightControllerScript = null
var current_ship: FlightControllerScript = null
var selected_vehicle: FlightControllerScript = null

var is_paused: bool = false
var is_game_active: bool = false
var manual_throttle_target: float = 0.0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS # Allows running while paused
	var config = preload("res://assets/default_mission.tres")
	platform_a.position = config.platform_a
	platform_b.position = config.platform_b
	staging_manager.staging_speed = config.separation_speed
	_setup_default_inputs()
	_connect_platform_signals()
	_setup_initial_game()

func _setup_default_inputs() -> void:
	var mappings := {
		"launch": [KEY_ENTER, KEY_KP_ENTER],
		"switch_vehicle": [KEY_V],
		"cycle_camera": [KEY_C],
		"toggle_autopilot": [KEY_G],
		"toggle_engine": [KEY_SPACE],
		"throttle_up": [KEY_UP],
		"throttle_down": [KEY_DOWN],
		"pitch_up": [KEY_W],
		"pitch_down": [KEY_S],
		"yaw_left": [KEY_A],
		"yaw_right": [KEY_D],
		"roll_left": [KEY_Q],
		"roll_right": [KEY_E],
		"cut_engine": [KEY_X],
		"toggle_attitude_assist": [KEY_T],
		"restart_mission": [KEY_R],
		"pause_game": [KEY_ESCAPE],
	}
	for action: String in mappings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var existing := InputMap.action_get_events(action)
		if existing.is_empty():
			for keycode: int in mappings[action]:
				var ev := InputEventKey.new()
				ev.physical_keycode = keycode as Key
				InputMap.action_add_event(action, ev)

func _connect_platform_signals() -> void:
	if platform_a:
		platform_a.vehicle_touchdown.connect(_on_platform_touchdown)
	if platform_b:
		platform_b.vehicle_touchdown.connect(_on_platform_touchdown)
	if staging_manager:
		staging_manager.countdown_tick.connect(func(seconds: int):
			if hud_controller: hud_controller.show_notification("T−%d / automatic launch sequence" % seconds, 1.5))
		staging_manager.staging_occurred.connect(_on_staging_occurred)
		staging_manager.mission_concluded.connect(_on_mission_concluded)
		staging_manager.stage_notification.connect(_on_stage_notification)

func _setup_initial_game() -> void:
	if not stack_scene and ResourceLoader.exists("res://scenes/rocket_stack.tscn"):
		stack_scene = load("res://scenes/rocket_stack.tscn")
	if not booster_scene and ResourceLoader.exists("res://scenes/booster.tscn"):
		booster_scene = load("res://scenes/booster.tscn")
	if not ship_scene and ResourceLoader.exists("res://scenes/ship.tscn"):
		ship_scene = load("res://scenes/ship.tscn")

	if stack_scene:
		_spawn_initial_stack()
	if menu_controller and menu_controller.has_method("show_title"):
		menu_controller.show_title(true)
	is_game_active = false

func _spawn_initial_stack() -> void:
	# Clear existing vehicles
	if current_stack and is_instance_valid(current_stack):
		current_stack.queue_free()
	if current_booster and is_instance_valid(current_booster):
		current_booster.queue_free()
	if current_ship and is_instance_valid(current_ship):
		current_ship.queue_free()

	current_stack = null
	current_booster = null
	current_ship = null

	platform_a.reset_recovery()
	platform_b.reset_recovery()
	# Reset Launch Site
	if launch_site:
		launch_site.reset_launch_site()

	# Spawn new stack on launch mount
	current_stack = stack_scene.instantiate() as FlightControllerScript
	current_stack.name = "RocketStack"
	current_stack.vehicle_name = "Stack"
	# Mount deck height is Y = 5.0m, rocket base is at local Y = 0.0m
	current_stack.position = Vector3(0.0, 5.0, 0.0)
	current_stack.freeze = true # Hold down until countdown T-0
	var parent_world := world_node if world_node else get_node_or_null("../World")
	if parent_world:
		parent_world.add_child(current_stack)
	else:
		get_parent().add_child(current_stack)

	selected_vehicle = current_stack

	if camera_controller:
		camera_controller.shake_intensity = 0.0
		camera_controller.set_target_vehicle(current_stack, "Stack")
		camera_controller.platform_a_cam_pos = platform_a.global_position + Vector3(-100,50,70)
		camera_controller.platform_b_cam_pos = platform_b.global_position + Vector3(-100,50,70)
	if hud_controller:
		hud_controller.active_vehicle = current_stack
		hud_controller.booster_vehicle = null
		hud_controller.ship_vehicle = null
		hud_controller.guidance_booster = null
		hud_controller.guidance_ship = null
		hud_controller.mission_elapsed = 0.0
		hud_controller.banner_timer = 0.0
		hud_controller.platform_a_pos = platform_a.get_deck_target_position()
		hud_controller.platform_b_pos = platform_b.get_deck_target_position()

	var plat_a_pos := platform_a.get_deck_target_position() if platform_a else Vector3(900.0, 2.0, 60.0)
	var plat_b_pos := platform_b.get_deck_target_position() if platform_b else Vector3(3500.0, 2.0, -60.0)
	if staging_manager:
		staging_manager.setup_manager(current_stack, booster_scene, ship_scene, plat_a_pos, plat_b_pos, launch_site)

func start_mission() -> void:
	if menu_controller and menu_controller.has_method("show_title"):
		menu_controller.show_title(false)
	is_game_active = true
	get_tree().paused = false
	is_paused = false
	if staging_manager:
		staging_manager.start_mission_countdown()

func restart_mission() -> void:
	if camera_controller:
		camera_controller.current_mode = camera_controller.CameraMode.CHASE
		camera_controller.is_mouse_dragging = false
	if hud_controller: hud_controller.camera_mode_text = "CHASE"
	get_tree().paused = false
	is_paused = false
	if menu_controller:
		if menu_controller.has_method("show_title"):
			menu_controller.show_title(false)
		if menu_controller.has_method("show_pause"):
			menu_controller.show_pause(false)
		var res_node: Control = menu_controller.get_node_or_null("ResultsScreen")
		if res_node:
			res_node.visible = false
	if menu_controller: menu_controller.show_controls(false)
	_spawn_initial_stack()
	is_game_active = true
	if staging_manager:
		staging_manager.start_mission_countdown()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
		if menu_controller and menu_controller.get_node("ControlsPanel").visible:
			menu_controller.show_controls(false)
			return
		toggle_pause()
		return

	if event.is_action_pressed("restart_mission"):
		restart_mission()
		return

	if not is_game_active:
		if event.is_action_pressed("launch"):
			start_mission()
		return

	if is_paused:
		return

	# Camera cycle
	if event.is_action_pressed("cycle_camera"):
		if camera_controller:
			camera_controller.cycle_camera_mode()
			if hud_controller:
				hud_controller.camera_mode_text = camera_controller.get_mode_name()
		return

	# Switch tracked vehicle
	if event.is_action_pressed("switch_vehicle"):
		_toggle_viewed_vehicle()
		return

	# Autopilot toggle on selected vehicle
	if event.is_action_pressed("toggle_autopilot"):
		if selected_vehicle and is_instance_valid(selected_vehicle):
			selected_vehicle.cmd_pitch = 0.0
			selected_vehicle.cmd_yaw = 0.0
			selected_vehicle.cmd_roll = 0.0
			selected_vehicle.is_autopilot = not selected_vehicle.is_autopilot
			if hud_controller:
				hud_controller.show_notification("%s Autopilot: %s" % [selected_vehicle.vehicle_name, "ON" if selected_vehicle.is_autopilot else "MANUAL"])
		return

	# Attitude assist (SAS) toggle
	if event.is_action_pressed("toggle_attitude_assist"):
		if selected_vehicle and is_instance_valid(selected_vehicle):
			selected_vehicle.is_manual_attitude_assist = not selected_vehicle.is_manual_attitude_assist
			if hud_controller:
				hud_controller.show_notification("Attitude Assist (SAS): %s" % ("ON" if selected_vehicle.is_manual_attitude_assist else "OFF"))
		return

	# Manual engine controls (active only when in manual mode)
	if selected_vehicle and is_instance_valid(selected_vehicle) and not selected_vehicle.is_autopilot:
		if event.is_action_pressed("toggle_engine"):
			var next_state := not selected_vehicle.engine_ignited
			selected_vehicle.set_engine(next_state, 0.75 if next_state else 0.0)
		elif event.is_action_pressed("cut_engine"):
			selected_vehicle.set_engine(false, 0.0)
		elif event.is_action_pressed("throttle_up"):
			var new_t := clampf(selected_vehicle.target_throttle + 0.05, selected_vehicle.min_throttle, 1.0)
			selected_vehicle.set_engine(true, new_t)
		elif event.is_action_pressed("throttle_down"):
			var new_t := clampf(selected_vehicle.target_throttle - 0.05, 0.0, 1.0)
			selected_vehicle.set_engine(new_t > 0.01, new_t)

func _physics_process(delta: float) -> void:
	if not is_game_active or is_paused:
		return

	# Update atmosphere visuals (sky color, stars, horizon)
	_update_environment_atmosphere()
	if AudioManagerScript.instance and is_instance_valid(selected_vehicle):
		AudioManagerScript.instance.set_engine_state(selected_vehicle.current_throttle, selected_vehicle.altitude_asl, selected_vehicle.engine_ignited)

	# Process manual steering input when autopilot is OFF
	if selected_vehicle and is_instance_valid(selected_vehicle) and not selected_vehicle.is_autopilot:
		_process_manual_flight_inputs(delta)

	# Update HUD timers
	if hud_controller and staging_manager:
		hud_controller.mission_elapsed = staging_manager.mission_elapsed_time
		var phase: String = staging_manager.MissionState.keys()[staging_manager.current_state]
		if selected_vehicle == current_booster and is_instance_valid(staging_manager.guidance_booster): phase = staging_manager.guidance_booster.get_phase_name()
		if selected_vehicle == current_ship and is_instance_valid(staging_manager.guidance_ship): phase = staging_manager.guidance_ship.get_phase_name()
		hud_controller.lbl_flight_phase.text = phase.replace("_", " ")

func _update_environment_atmosphere() -> void:
	if not environment_world or not environment_world.environment:
		return

	var current_alt: float = selected_vehicle.altitude_asl if (selected_vehicle and is_instance_valid(selected_vehicle)) else 0.0
	var sky_params := AtmosphereScript.get_sky_parameters(current_alt)
	var sky: Sky = environment_world.environment.sky
	if sky and sky.sky_material is ProceduralSkyMaterial:
		var mat := sky.sky_material as ProceduralSkyMaterial
		mat.sky_top_color = sky_params.sky_top
		mat.sky_horizon_color = sky_params.sky_horizon
		mat.ground_bottom_color = sky_params.ground_bottom
	elif sky and sky.sky_material is ShaderMaterial:
		sky.sky_material.set_shader_parameter("altitude", current_alt)

func _process_manual_flight_inputs(_delta: float) -> void:
	var pitch := Input.get_axis("pitch_down", "pitch_up")
	var yaw := Input.get_axis("yaw_right", "yaw_left")
	var roll := Input.get_axis("roll_left", "roll_right")

	selected_vehicle.cmd_pitch = pitch
	selected_vehicle.cmd_yaw = yaw
	selected_vehicle.cmd_roll = roll
	selected_vehicle.gimbal_pitch = -pitch * 0.8
	selected_vehicle.gimbal_yaw = -yaw * 0.8

	if AudioManagerScript.instance and (absf(pitch) > 0.1 or absf(yaw) > 0.1 or absf(roll) > 0.1):
		AudioManagerScript.instance.play_rcs()

func _toggle_viewed_vehicle() -> void:
	if is_instance_valid(selected_vehicle):
		selected_vehicle.cmd_pitch = 0.0
		selected_vehicle.cmd_yaw = 0.0
		selected_vehicle.cmd_roll = 0.0
	# After staging, toggle between Booster and Ship
	if staging_manager.current_state == StagingManagerScript.MissionState.SEPARATED_FLIGHT or staging_manager.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE:
		if selected_vehicle == current_booster:
			selected_vehicle = current_ship
		else:
			selected_vehicle = current_booster
	elif current_stack and is_instance_valid(current_stack):
		selected_vehicle = current_stack

	if selected_vehicle and is_instance_valid(selected_vehicle):
		if camera_controller:
			camera_controller.set_target_vehicle(selected_vehicle, selected_vehicle.vehicle_name)
		if hud_controller:
			hud_controller.active_vehicle = selected_vehicle
			hud_controller.show_notification("Switched view to %s" % selected_vehicle.vehicle_name)

func _on_staging_occurred(booster_node: Node3D, ship_node: Node3D) -> void:
	current_stack = null
	current_booster = booster_node as FlightControllerScript
	current_ship = ship_node as FlightControllerScript
	selected_vehicle = current_booster # Default view follows booster recovery first, user can press V anytime

	if camera_controller:
		camera_controller.set_target_vehicle(current_booster, "Booster")
	if hud_controller:
		hud_controller.active_vehicle = current_booster
		hud_controller.booster_vehicle = current_booster
		hud_controller.ship_vehicle = current_ship
		hud_controller.guidance_booster = staging_manager.guidance_booster
		hud_controller.guidance_ship = staging_manager.guidance_ship

func _on_platform_touchdown(v_name: String, result: String, details: Dictionary) -> void:
	var msg := "%s TOUCHDOWN: %s (Vv: %+.1f m/s, Dist: %.1f m)" % [v_name, result, details.get("vert_speed", 0.0), details.get("dist_from_center", 0.0)]
	if hud_controller:
		hud_controller.show_notification(msg, 6.0)
	if camera_controller: camera_controller.add_camera_shake(0.4)

func _on_stage_notification(msg: String) -> void:
	if hud_controller:
		hud_controller.show_notification(msg, 5.0)
	if camera_controller: camera_controller.add_camera_shake(0.2)

func _on_mission_concluded(full_success: bool, results: Dictionary) -> void:
	if menu_controller and menu_controller.has_method("show_results"):
		menu_controller.show_results(
			full_success,
			results.get("elapsed_time", 0.0),
			results.get("booster_fuel", 0.0),
			results.get("ship_fuel", 0.0),
			results.get("booster_success", false),
			results.get("ship_success", false)
		)

func toggle_pause() -> void:
	if not is_game_active: return
	is_paused = not is_paused
	get_tree().paused = is_paused
	if menu_controller and menu_controller.has_method("show_pause"):
		menu_controller.show_pause(is_paused)

func toggle_controls_panel() -> void:
	if menu_controller and menu_controller.has_method("show_controls"):
		var ctrl_node: Control = menu_controller.get_node_or_null("ControlsPanel")
		var is_vis: bool = ctrl_node.visible if ctrl_node else false
		menu_controller.show_controls(not is_vis)

func _notification(what: int) -> void:
	# Clear held inputs when window focus is lost (Requirement 12)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if camera_controller: camera_controller.is_mouse_dragging = false
		if is_instance_valid(selected_vehicle):
			selected_vehicle.cmd_pitch = 0.0
			selected_vehicle.cmd_yaw = 0.0
			selected_vehicle.cmd_roll = 0.0
		Input.action_release("pitch_up")
		Input.action_release("pitch_down")
		Input.action_release("yaw_left")
		Input.action_release("yaw_right")
		Input.action_release("roll_left")
		Input.action_release("roll_right")
		Input.action_release("throttle_up")
		Input.action_release("throttle_down")
