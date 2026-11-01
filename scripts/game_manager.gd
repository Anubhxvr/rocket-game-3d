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
var thermal_test_active := false
var manual_throttle_target: float = 0.0
signal launch_preparation_finished
var launch_prepared := false
var campaign: EarthCampaign
var orbital_operations: CanvasLayer
var solar_atlas: CanvasLayer
var world_name := "Coastal Expedition"
var manual_launch := false
var booster_camera_handed_over := false
var fleet = preload("res://scripts/fleet_store.gd").new()
var persistence_enabled := false
var autosave_elapsed := 0.0
var view_only := false

func open_orbital_operations() -> void:
	if not launch_prepared: return
	if orbital_operations == null:
		orbital_operations = preload("res://scripts/orbital_operations.gd").new()
		orbital_operations.manager = self
		add_child(orbital_operations)
	orbital_operations.open()

func toggle_solar_atlas() -> void:
	if not launch_prepared: return
	if solar_atlas == null:
		solar_atlas = preload("res://scripts/solar_atlas.gd").new()
		solar_atlas.manager = self
		add_child(solar_atlas)
	if solar_atlas.active: solar_atlas.close()
	else: solar_atlas.open()

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS # Allows running while paused
	var config = preload("res://assets/default_mission.tres")
	platform_a.position = config.platform_a
	platform_b.position = config.platform_b
	staging_manager.staging_speed = config.separation_speed
	_setup_default_inputs()
	_connect_platform_signals()
	_setup_initial_game()
	launch_prepared = DisplayServer.get_name() == "headless"
	if not launch_prepared:
		_prepare_launch.call_deferred()

func _prepare_launch() -> void:
	await preload("res://scripts/launch_preparation.gd").prepare(self)
	launch_prepared = true
	launch_preparation_finished.emit()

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
		"solar_atlas": [KEY_O],
		"separate_stage": [KEY_J],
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
			if launch_site: launch_site.set_countdown("T−%02d" % seconds if seconds else "LIFTOFF")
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

func _spawn_initial_stack(preserve_fleet: bool = false) -> void:
	if not preserve_fleet: fleet.clear()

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

	fleet.register(current_stack)
	selected_vehicle = current_stack
	view_only = false
	booster_camera_handed_over = false

	if camera_controller:
		camera_controller.shake_intensity = 0.0
		camera_controller.set_target_vehicle(current_stack, "Stack")
		camera_controller.platform_a_cam_pos = platform_a.global_position + Vector3(-100,50,70)
		camera_controller.platform_b_cam_pos = platform_b.global_position + Vector3(-100,50,70)
	if hud_controller:
		hud_controller.get_node("RecoveryPanel").hide()
		if hud_controller.engine_panel: hud_controller.engine_panel.show()
		if hud_controller.has_node("Objectives"): hud_controller.get_node("Objectives").text = "OBJECTIVE / Recover both stages\nV switch vehicle · C camera · Esc pause"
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

func enter_space_center(new_name: String, manual: bool, expedition: bool = false) -> void:
	_dispose_campaign()
	persistence_enabled = true
	world_name = new_name
	manual_launch = manual
	_spawn_initial_stack()
	current_stack.is_autopilot = not manual
	if expedition: _create_campaign()
	get_tree().paused = false
	is_paused = false
	is_game_active = true
	menu_controller.show_title(false)
	hud_controller.show_notification("%s / Pad ready. Press Enter or START COUNTDOWN." % world_name, 8.0)

func return_to_menu() -> void:
	if orbital_operations and orbital_operations.active: orbital_operations.close()
	save_world()
	persistence_enabled = false
	_dispose_campaign()
	if solar_atlas and solar_atlas.active: solar_atlas.close()
	get_tree().paused = false
	is_paused = false
	is_game_active = false
	thermal_test_active = false
	Engine.time_scale = 1.0
	staging_manager.set_physics_process(true)
	_spawn_initial_stack()
	menu_controller.show_pause(false)
	menu_controller.show_controls(false)
	menu_controller.get_node("ResultsScreen").hide()
	menu_controller.show_title(true)
	if AudioManager.instance:
		AudioManager.instance.set_engine_state(0, 0, false)
		AudioManager.instance.set_aerodynamic_state(0, 0)
		if AudioManager.instance.voice_id != "": DisplayServer.tts_stop()

func request_manual_separation() -> bool:
	if not is_game_active or is_paused or selected_vehicle != current_stack or not is_instance_valid(current_stack): return false
	if current_stack.is_autopilot or staging_manager.current_state != staging_manager.MissionState.ASCENT: return false
	if current_stack.engine_ignited or current_stack.current_throttle > 0.01:
		hud_controller.show_notification("Cut engines [X] before separation [J].")
		return false
	if campaign: return campaign.request_separation()
	staging_manager.perform_stage_separation()
	return true

func start_mission() -> void:
	if not launch_prepared:
		await launch_preparation_finished
	if menu_controller and menu_controller.has_method("show_title"):
		menu_controller.show_title(false)
	is_game_active = true
	get_tree().paused = false
	is_paused = false
	if staging_manager:
		staging_manager.start_mission_countdown()

func restart_mission(preserve_fleet: bool = false) -> void:
	var expedition := campaign != null
	if preserve_fleet and campaign and campaign.ascent and campaign.ascent.phase in ["ASCENT","SHIP ASCENT"]:
		hud_controller.show_notification("Complete the current powered ascent before retaining it for another launch.")
		return
	if preserve_fleet and campaign and campaign.booster and not campaign.booster.handed_to_local:
		hud_controller.show_notification("Wait for booster entry to finish before launching again.")
		return
	if preserve_fleet and is_instance_valid(current_stack):
		hud_controller.show_notification("Separate the current stack before launching with retained vehicles.")
		return
	if not launch_prepared:
		await launch_preparation_finished
	thermal_test_active = false
	Engine.time_scale = 1.0
	staging_manager.set_physics_process(true)
	if AudioManager.instance and AudioManager.instance.voice_id != "": DisplayServer.tts_stop()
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
	if expedition and not preserve_fleet: _dispose_campaign()
	if orbital_operations and orbital_operations.active: orbital_operations.close()
	_spawn_initial_stack(preserve_fleet)
	current_stack.is_autopilot = not manual_launch
	if expedition:
		if campaign: campaign.configure_launch()
		else: _create_campaign()
	is_game_active = true
	if staging_manager:
		staging_manager.start_mission_countdown()

func _input(event: InputEvent) -> void:
	if not launch_prepared:
		return
	if orbital_operations and orbital_operations.active: return
	if menu_controller.frontend and menu_controller.frontend.has_modal():
		if event.is_action_pressed("pause_game"):
			if not menu_controller.frontend.close_top_panel(): menu_controller.show_controls(false)
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("solar_atlas"):
		toggle_solar_atlas()
		return
	if solar_atlas != null and solar_atlas.active:
		if event.is_action_pressed("pause_game"): solar_atlas.close()
		return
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
			menu_controller.frontend.show_world_setup()
		return

	if is_paused:
		return
	if view_only and not event.is_action_pressed("switch_vehicle") and not event.is_action_pressed("cycle_camera"):
		return

	if event.is_action_pressed("launch") and staging_manager.current_state == staging_manager.MissionState.PRELAUNCH:
		start_mission()
		return
	if event.is_action_pressed("separate_stage"):
		request_manual_separation()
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
			if selected_vehicle.vehicle_name == "Booster":
				selected_vehicle.is_autopilot = true
				selected_vehicle.cmd_pitch = 0
				selected_vehicle.cmd_yaw = 0
				selected_vehicle.cmd_roll = 0
				hud_controller.show_notification("Booster recovery is automatic. V returns to the ship.")
				return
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
	if selected_vehicle and is_instance_valid(selected_vehicle) and not selected_vehicle.is_autopilot and not view_only:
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

	if thermal_test_active:
		staging_manager.mission_elapsed_time += delta
		if is_instance_valid(current_ship) and current_ship.recovery_result != "" and not current_ship.freeze:
			current_ship.freeze = true
			hud_controller.show_notification("THERMAL TEST COMPLETE / Inspect the cooling, heat-darkened surface. R returns to launch.", 15.0)
	if is_instance_valid(current_booster) and current_booster.is_touchdown and not booster_camera_handed_over:
		booster_camera_handed_over = true
		if selected_vehicle == current_booster and is_instance_valid(current_ship):
			_toggle_viewed_vehicle()
	if persistence_enabled and not thermal_test_active:
		autosave_elapsed += delta
		if autosave_elapsed >= 30.0:
			autosave_elapsed = 0.0
			save_world()
	# Update atmosphere visuals (sky color, stars, horizon)
	_update_environment_atmosphere()
	if AudioManagerScript.instance and is_instance_valid(selected_vehicle):
		AudioManagerScript.instance.set_engine_state(selected_vehicle.current_throttle, selected_vehicle.altitude_asl, selected_vehicle.engine_ignited)
		AudioManagerScript.instance.set_aerodynamic_state(selected_vehicle.dynamic_pressure, selected_vehicle.mach_number)
		var aero := selected_vehicle.get_node_or_null("Aerodynamics")
		if aero and camera_controller:
			camera_controller.add_camera_shake(aero.intensity * delta * 0.18)
			if aero.peak_confirmed and not aero.peak_announced:
				aero.peak_announced = true
				hud_controller.show_notification("MAX Q PASSED / %s • peak %.1f kPa" % [selected_vehicle.vehicle_name, selected_vehicle.peak_dynamic_pressure / 1000.0], 5.0)
				AudioManagerScript.instance.announce("Maximum dynamic pressure passed.")

	# Process manual steering input when autopilot is OFF
	if selected_vehicle and is_instance_valid(selected_vehicle) and not selected_vehicle.is_autopilot and not view_only and not (orbital_operations and orbital_operations.active):
		_process_manual_flight_inputs(delta)

	# Update HUD timers
	if hud_controller and staging_manager:
		hud_controller.mission_elapsed = staging_manager.mission_elapsed_time
		var phase: String = staging_manager.MissionState.keys()[staging_manager.current_state]
		if selected_vehicle == current_booster and is_instance_valid(staging_manager.guidance_booster): phase = staging_manager.guidance_booster.get_phase_name()
		if selected_vehicle == current_ship and is_instance_valid(staging_manager.guidance_ship): phase = staging_manager.guidance_ship.get_phase_name()
		if campaign and selected_vehicle == current_ship and campaign.ascent: phase = campaign.ascent.phase
		if campaign and selected_vehicle == current_booster and campaign.booster and not campaign.booster.handed_to_local: phase = "BOOSTER ATMOSPHERIC BRAKING"
		if thermal_test_active: phase = "THERMAL TEST / HALF SPEED"
		hud_controller.lbl_flight_phase.text = phase.replace("_", " ")

func _update_environment_atmosphere() -> void:
	if not environment_world or not environment_world.environment:
		return

	var current_alt: float = selected_vehicle.altitude_asl if (selected_vehicle and is_instance_valid(selected_vehicle)) else 0.0
	environment_world.environment.fog_density = 0.000035 * exp(-maxf(0.0, current_alt) / 7500.0)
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
	if campaign:
		for surface in campaign.surface_regions.values():
			if surface.screen.visible: return
	var pitch := Input.get_axis("pitch_down", "pitch_up")
	var yaw := Input.get_axis("yaw_right", "yaw_left")
	var roll := Input.get_axis("roll_left", "roll_right")

	selected_vehicle.cmd_pitch = pitch
	selected_vehicle.cmd_yaw = yaw
	selected_vehicle.cmd_roll = roll

	if AudioManagerScript.instance and (absf(pitch) > 0.1 or absf(yaw) > 0.1 or absf(roll) > 0.1):
		AudioManagerScript.instance.play_rcs()

func _toggle_viewed_vehicle() -> void:
	view_only = false
	if is_instance_valid(selected_vehicle):
		selected_vehicle.cmd_pitch = 0.0
		selected_vehicle.cmd_yaw = 0.0
		selected_vehicle.cmd_roll = 0.0
	var candidates: Array = []
	for body in [current_stack, current_booster, current_ship]:
		if is_instance_valid(body) and not body.is_queued_for_deletion(): candidates.append(body)
	if candidates.is_empty(): return
	var index := candidates.find(selected_vehicle)
	selected_vehicle = candidates[(index + 1) % candidates.size()]
	if campaign and campaign.session.craft.has(fleet.id_of(selected_vehicle)):
		campaign.open_orbit_view(fleet.id_of(selected_vehicle),false)

	if selected_vehicle and is_instance_valid(selected_vehicle):
		if camera_controller:
			camera_controller.set_target_vehicle(selected_vehicle, selected_vehicle.vehicle_name)
		if hud_controller:
			hud_controller.active_vehicle = selected_vehicle
			hud_controller.show_notification("Switched view to %s" % selected_vehicle.vehicle_name)

func _on_staging_occurred(booster_node: Node3D, ship_node: Node3D) -> void:
	if is_instance_valid(current_stack): fleet.vehicles.erase(fleet.id_of(current_stack))
	current_stack = null
	current_booster = booster_node as FlightControllerScript
	current_ship = ship_node as FlightControllerScript
	fleet.register(current_booster)
	fleet.register(current_ship)
	view_only = false
	selected_vehicle = current_booster if current_ship.is_autopilot else current_ship

	if camera_controller:
		camera_controller.set_target_vehicle(selected_vehicle, selected_vehicle.vehicle_name)
	if hud_controller:
		hud_controller.active_vehicle = selected_vehicle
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
	if not is_paused: save_world()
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
	if what == NOTIFICATION_WM_CLOSE_REQUEST: save_world()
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

func start_thermal_test() -> void:
	_dispose_campaign()
	if not launch_prepared:
		await launch_preparation_finished
	restart_mission()
	thermal_test_active = true
	Engine.time_scale = 0.5
	staging_manager.current_state = staging_manager.MissionState.PRELAUNCH
	staging_manager.set_physics_process(false)
	fleet.vehicles.erase(fleet.id_of(current_stack))
	current_stack.queue_free()
	current_stack = null
	current_ship = ship_scene.instantiate()
	current_ship.position = platform_b.get_deck_target_position() + Vector3(0, 90000, 0)
	current_ship.rotation.z = PI * 0.5
	current_ship.linear_velocity = Vector3(0, -7500, 0)
	current_ship.is_autopilot = false
	current_ship.has_flown = true
	current_ship.recovery_target = platform_b.get_deck_target_position()
	world_node.add_child(current_ship)
	fleet.register(current_ship)
	selected_vehicle = current_ship
	camera_controller.set_target_vehicle(current_ship, "Ship")
	hud_controller.active_vehicle = current_ship
	hud_controller.ship_vehicle = current_ship
	hud_controller.get_node("RecoveryPanel").hide()
	hud_controller.get_node("Objectives").text = "THERMAL TEST / Observe heating and damage\nR return to launch · C camera · Esc pause"
	hud_controller.show_notification("HIGH ENERGY THERMAL TEST / 7.5 km/s vertical entry, half speed. Not an orbital trajectory or landing mission. R returns to launch.", 15.0)
	if AudioManager.instance: AudioManager.instance.announce("High energy reentry test. Manual control. Thermal protection under extreme load.", true)

func save_world() -> Error:
	if not persistence_enabled or thermal_test_active: return ERR_UNAVAILABLE
	var error: Error = fleet.save_world(self)
	if error != OK and hud_controller: hud_controller.show_notification("World save failed: %s" % error_string(error))
	return error

func select_fleet_vehicle(id: int, take_control: bool = false) -> bool:
	var body = fleet.vehicles.get(id)
	if not is_instance_valid(body): return false
	if is_instance_valid(selected_vehicle):
		selected_vehicle.cmd_pitch = 0
		selected_vehicle.cmd_yaw = 0
		selected_vehicle.cmd_roll = 0
	selected_vehicle = body
	view_only = not take_control or body.vehicle_name == "Booster"
	if campaign and campaign.session.craft.has(id): campaign.open_orbit_view(id,view_only)
	camera_controller.set_target_vehicle(body, body.vehicle_name)
	hud_controller.active_vehicle = body
	return true

func delete_fleet_vehicle(id: int) -> bool:
	var body = fleet.vehicles.get(id)
	var terminal_orbit: bool = campaign != null and campaign.session.craft.has(id) and campaign.session.craft[id].status in ["COLLISION","OUTSIDE ENVELOPE"]
	if not is_instance_valid(body) or body.recovery_result == "" and not terminal_orbit or body == current_stack: return false
	if body == current_booster:
		staging_manager.booster_removed = true
		staging_manager.booster_removed_success = body.is_touchdown
		staging_manager.booster_vehicle = null
		staging_manager.guidance_booster = null
		hud_controller.booster_vehicle = null
		hud_controller.guidance_booster = null
		current_booster = null
	if body == current_ship:
		staging_manager.ship_removed = true
		staging_manager.ship_removed_success = body.is_touchdown
		staging_manager.ship_vehicle = null
		staging_manager.guidance_ship = null
		hud_controller.ship_vehicle = null
		hud_controller.guidance_ship = null
		current_ship = null
	if body == selected_vehicle:
		selected_vehicle = current_ship if is_instance_valid(current_ship) else current_booster
		if not is_instance_valid(selected_vehicle): selected_vehicle = current_stack
		if is_instance_valid(selected_vehicle): select_fleet_vehicle(fleet.id_of(selected_vehicle), true)
		else:
			hud_controller.active_vehicle = null
			camera_controller.tracked_vehicle = null
	if campaign: campaign.remove_vehicle(id)
	fleet.remove(id)
	save_world()
	return true

func load_world(saved_name: String) -> bool:
	if not launch_prepared: return false
	var data: Dictionary = fleet.read_world(saved_name)
	if data.is_empty(): return false
	_dispose_campaign()
	get_tree().paused = false
	is_paused = false
	thermal_test_active = false
	Engine.time_scale = 1
	fleet.clear()
	current_stack = null
	current_booster = null
	current_ship = null
	platform_a.reset_recovery()
	platform_b.reset_recovery()
	launch_site.reset_launch_site()
	if data.has("campaign"):
		campaign = preload("res://scripts/earth_campaign.gd").new()
		campaign.manager = self
		add_child(campaign)
		campaign.prepare_saved_frame(data.campaign)
	var guidance_by_id := {}
	for record in data.vehicles:
		var scene: PackedScene = stack_scene if record.type == "Stack" else (booster_scene if record.type == "Booster" else ship_scene)
		var body: FlightController = scene.instantiate()
		world_node.add_child(body)
		fleet.restore_body(body, record)
		if body.vehicle_name == "Booster": body.is_autopilot = true
		body.set_meta("fleet_id", int(record.id))
		fleet.vehicles[int(record.id)] = body
		if record.has("guidance"):
			var guidance: Node = preload("res://scripts/guidance_booster.gd").new() if record.type == "Booster" else preload("res://scripts/guidance_ship.gd").new()
			guidance.name = "GuidanceBooster" if record.type == "Booster" else "GuidanceShip"
			body.add_child(guidance)
			guidance.setup(body, body.recovery_target)
			guidance.current_phase = int(record.guidance.phase)
			guidance.phase_timer = record.guidance.timer
			guidance.elapsed = record.guidance.elapsed
			guidance.peak_altitude = record.guidance.peak
			guidance_by_id[int(record.id)] = guidance
	fleet.next_id = int(data.next_id)
	for id in fleet.vehicles: fleet.next_id = maxi(fleet.next_id, id + 1)
	current_stack = fleet.vehicles.get(int(data.active.get("stack", 0)))
	current_booster = fleet.vehicles.get(int(data.active.get("booster", 0)))
	current_ship = fleet.vehicles.get(int(data.active.get("ship", 0)))
	selected_vehicle = fleet.vehicles.get(int(data.active.get("view", 0)))
	if not is_instance_valid(selected_vehicle): selected_vehicle = current_stack if is_instance_valid(current_stack) else current_ship
	staging_manager.setup_manager(current_stack, booster_scene, ship_scene, platform_a.get_deck_target_position(), platform_b.get_deck_target_position(), launch_site)
	staging_manager.set_physics_process(true)
	staging_manager.current_state = int(data.state)
	staging_manager.mission_elapsed_time = data.elapsed
	staging_manager.countdown_timer = data.countdown
	staging_manager.booster_vehicle = current_booster
	staging_manager.ship_vehicle = current_ship
	if is_instance_valid(current_booster) and is_instance_valid(current_ship) and current_booster.global_position.distance_to(current_ship.global_position) < 150:
		current_booster.add_collision_exception_with(current_ship)
		current_ship.add_collision_exception_with(current_booster)
		get_tree().create_timer(3.0, false).timeout.connect(staging_manager._clear_separation_exceptions.bind(weakref(current_booster), weakref(current_ship)))
	staging_manager.guidance_booster = guidance_by_id.get(fleet.id_of(current_booster))
	staging_manager.guidance_ship = guidance_by_id.get(fleet.id_of(current_ship))
	staging_manager.booster_removed = data.get("booster_removed", false)
	staging_manager.ship_removed = data.get("ship_removed", false)
	staging_manager.booster_removed_success = data.get("booster_removed_success", false)
	staging_manager.ship_removed_success = data.get("ship_removed_success", false)
	hud_controller.booster_vehicle = current_booster
	hud_controller.ship_vehicle = current_ship
	hud_controller.guidance_booster = staging_manager.guidance_booster
	hud_controller.guidance_ship = staging_manager.guidance_ship
	world_name = saved_name
	manual_launch = data.get("manual_launch", false)
	persistence_enabled = true
	booster_camera_handed_over = false
	is_game_active = true
	view_only = false
	menu_controller.show_title(false)
	menu_controller.show_pause(false)
	menu_controller.get_node("ResultsScreen").hide()
	if campaign: campaign.restore(data.campaign)
	if is_instance_valid(selected_vehicle): select_fleet_vehicle(fleet.id_of(selected_vehicle), not data.get("view_only",false))
	hud_controller.show_notification("Resumed %s / %d vehicles" % [world_name, fleet.vehicles.size()])
	return true

func _create_campaign() -> void:
	campaign = preload("res://scripts/earth_campaign.gd").new()
	campaign.manager = self
	add_child(campaign)
	campaign.configure_launch()

func _dispose_campaign() -> void:
	if not campaign: return
	if orbital_operations and orbital_operations.campaign_mode:
		if orbital_operations.active: orbital_operations.close()
		orbital_operations.queue_free()
		orbital_operations = null
	if is_instance_valid(campaign.recovery_sector): campaign.recovery_sector.queue_free()
	campaign.set_physics_process(false)
	campaign.queue_free()
	campaign = null
	staging_manager.external_ascent = false
	world_node.global_transform = Transform3D.IDENTITY
	platform_a.position = preload("res://assets/default_mission.tres").platform_a
	platform_a.rotation = Vector3.ZERO

func open_campaign_orbit() -> void:
	if not campaign or campaign.session.craft.is_empty():
		hud_controller.show_notification("Launch an expedition and separate the upper stage first.")
		return
	var id: int = fleet.id_of(selected_vehicle)
	if not campaign.session.craft.has(id): id = campaign.session.selected_id
	campaign.open_orbit_view(id,false)
