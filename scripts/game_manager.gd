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
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const PlanetThemeScript = preload("res://scripts/planet_theme.gd")

signal mission_changed(mission_id: String)
signal rocket_changed(design)
signal menu_entered()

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

# Selected mission and rocket. Defaults are the Earth baseline; the menu calls
# restore_saved_selection() to load the pilot profile on the title screen.
var selected_mission_id: String = ""
var rocket_design = null # RocketDesign resource (never null after _current_design())

func _ready() -> void:
	# Jolt clamps body speeds to 500 m/s by default; orbital-class ascents need more.
	ProjectSettings.set_setting("physics/jolt_physics_3d/limits/max_linear_velocity", 3000.0)
	process_mode = PROCESS_MODE_ALWAYS # Allows running while paused
	selected_mission_id = MissionCatalogScript.get_default_id()
	rocket_design = RocketDesignScript.default_design()
	_setup_default_inputs()
	_connect_platform_signals()
	_apply_preview_environment()
	_setup_initial_game()

# --- Mission / rocket / environment API -------------------------------------

func _current_mission() -> Dictionary:
	var id := selected_mission_id
	if id == "":
		id = MissionCatalogScript.get_default_id()
	return MissionCatalogScript.get_mission(id)

func _current_design() -> RocketDesign:
	if rocket_design == null:
		rocket_design = RocketDesignScript.default_design()
	return rocket_design

func get_selected_mission_id() -> String:
	return str(_current_mission().get("id", MissionCatalogScript.get_default_id()))

func get_selected_mission() -> Dictionary:
	var mission := _current_mission()
	mission["planet"] = PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))
	return mission

func get_selected_planet() -> Dictionary:
	return PlanetCatalogScript.get_planet(str(_current_mission().get("planet_id", "earth")))

func get_rocket_design() -> RocketDesign:
	return _current_design()

## Returns "" when the selected rocket can lift off from the selected mission's
## world. TWR below 1.0 cannot lift off and blocks the launch.
func get_launch_block_reason() -> String:
	var planet := get_selected_planet()
	var design := _current_design()
	var gravity := maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
	var twr := design.twr(gravity)
	if twr >= 1.0:
		return ""
	var planet_name := str(planet.get("name", "this world"))
	var example := ""
	for preset in RocketDesignScript.presets():
		if preset != null and str(preset.design_name) != str(design.design_name) and preset.twr(gravity) >= 1.0:
			example = str(preset.design_name)
			break
	var hint := "Choose or build a rocket with TWR 1.00 or more."
	if example != "":
		hint += " For example %s." % example
	return "Launch blocked: %s has TWR %.2f at %s. It cannot lift off. %s" % [str(design.design_name), twr, planet_name, hint]

func can_launch_selected() -> bool:
	return get_launch_block_reason() == ""

func select_mission(mission_id: String) -> bool:
	if not MissionCatalogScript.get_ids().has(mission_id):
		return false
	selected_mission_id = mission_id
	ProfileScript.set_selected_mission_id(mission_id)
	mission_changed.emit(mission_id)
	if not is_game_active:
		_apply_preview_environment()
		if stack_scene:
			_spawn_initial_stack()
	return true

func set_rocket_design(design) -> void:
	if design == null:
		rocket_design = RocketDesignScript.default_design()
	else:
		rocket_design = design
	ProfileScript.set_selected_rocket_name(str(_current_design().design_name))
	rocket_changed.emit(_current_design())
	if not is_game_active and stack_scene:
		_spawn_initial_stack()

## Load the saved mission and rocket selection from the pilot profile.
func restore_saved_selection() -> void:
	var saved_mission := ProfileScript.get_selected_mission_id()
	if MissionCatalogScript.get_ids().has(saved_mission):
		selected_mission_id = saved_mission
	else:
		selected_mission_id = MissionCatalogScript.get_default_id()
	var saved_name := ProfileScript.get_selected_rocket_name()
	var resolved: RocketDesign = null
	for design in RocketDesignScript.load_saved_designs():
		if str(design.design_name) == saved_name:
			resolved = design
			break
	if resolved == null:
		for preset in RocketDesignScript.presets():
			if str(preset.design_name) == saved_name:
				resolved = preset
				break
	rocket_design = resolved if resolved != null else RocketDesignScript.default_design()
	mission_changed.emit(get_selected_mission_id())
	rocket_changed.emit(_current_design())
	if not is_game_active:
		_apply_preview_environment()
		if stack_scene:
			_spawn_initial_stack()

## End the current flight and show the title screen with a fresh stack on the pad.
func return_to_menu() -> void:
	get_tree().paused = false
	is_paused = false
	is_game_active = false
	if camera_controller:
		camera_controller.current_mode = camera_controller.CameraMode.CHASE
		camera_controller.is_mouse_dragging = false
		camera_controller.shake_intensity = 0.0
	if hud_controller:
		hud_controller.camera_mode_text = "CHASE"
		hud_controller.banner_timer = 0.0
		hud_controller.mission_elapsed = 0.0
	if menu_controller:
		if menu_controller.has_method("show_pause"):
			menu_controller.show_pause(false)
		if menu_controller.has_method("show_controls"):
			menu_controller.show_controls(false)
		var res_node: Control = menu_controller.get_node_or_null("ResultsScreen")
		if res_node:
			res_node.visible = false
	_apply_preview_environment()
	if stack_scene:
		_spawn_initial_stack()
	if menu_controller and menu_controller.has_method("show_title"):
		menu_controller.show_title(true)
	menu_entered.emit()

func _set_sky_altitude(altitude: float) -> void:
	if not environment_world or not environment_world.environment:
		return
	var sky: Sky = environment_world.environment.sky
	if sky == null:
		return
	if sky.sky_material is ShaderMaterial:
		sky.sky_material.set_shader_parameter("altitude", altitude)
	elif sky.sky_material is ProceduralSkyMaterial:
		var params := AtmosphereScript.get_sky_parameters(altitude)
		var mat := sky.sky_material as ProceduralSkyMaterial
		mat.sky_top_color = params.sky_top
		mat.sky_horizon_color = params.sky_horizon
		mat.ground_bottom_color = params.ground_bottom

func _set_platforms_from_mission(mission: Dictionary) -> void:
	if platform_a:
		var target_a: Vector3 = mission.get("platform_a", Vector3(900.0, 2.0, 60.0))
		platform_a.position = Vector3(target_a.x, target_a.y - platform_a.deck_height_asl, target_a.z)
	if platform_b:
		var target_b: Vector3 = mission.get("platform_b", Vector3(3500.0, 2.0, -60.0))
		platform_b.position = Vector3(target_b.x, target_b.y - platform_b.deck_height_asl, target_b.z)

func _update_camera_platform_views() -> void:
	if camera_controller:
		if platform_a:
			camera_controller.platform_a_cam_pos = platform_a.global_position + Vector3(-100, 50, 70)
		if platform_b:
			camera_controller.platform_b_cam_pos = platform_b.global_position + Vector3(-100, 50, 70)

func _atmosphere_planet_setup(mission: Dictionary, planet: Dictionary) -> void:
	AtmosphereScript.set_active_planet(str(planet.get("id", "earth")))
	_set_platforms_from_mission(mission)
	PlanetThemeScript.apply(planet, world_node, environment_world, directional_sun)
	_set_sky_altitude(0.0)
	_update_camera_platform_views()
	if hud_controller:
		hud_controller.platform_a_pos = platform_a.get_deck_target_position() if platform_a else mission.get("platform_a", Vector3(900.0, 2.0, 60.0))
		hud_controller.platform_b_pos = platform_b.get_deck_target_position() if platform_b else mission.get("platform_b", Vector3(3500.0, 2.0, -60.0))

## Title-screen preview: selected planet palette, platforms and sky at datum.
func _apply_preview_environment() -> void:
	var mission := _current_mission()
	var planet := PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))
	_atmosphere_planet_setup(mission, planet)

## Apply the selected RocketDesign to a Stack FlightController.
func _configure_stack_design(stack) -> void:
	if not is_instance_valid(stack):
		return
	var design := _current_design()
	stack.dry_mass = design.stack_dry_mass_kg()
	stack.propellant_mass = design.stack_propellant_kg()
	stack.max_propellant = design.stack_propellant_kg()
	stack.max_thrust = design.stack_thrust_n()
	stack.specific_impulse = design.specific_impulse_s()
	stack.drag_cross_section_side = 450.0 * (design.stack_height_m() / 120.0)
	stack.configure_mass_model(design.booster_height_m(), design.ship_height_m(),
		design.ship_dry_mass_kg(), design.ship_propellant_kg(), design.booster_propellant_kg())

## Apply mission world, platforms, staging profile and rocket before flight/restart.
func _apply_selected_mission_for_flight() -> void:
	var mission := _current_mission()
	var planet := PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))
	_atmosphere_planet_setup(mission, planet)
	var design := _current_design()
	if staging_manager:
		staging_manager.staging_altitude = float(mission.get("separation_altitude", 32000.0))
		staging_manager.staging_speed = float(mission.get("separation_speed", 1000.0))
		staging_manager.configure_mission(mission, design)
	_configure_stack_design(current_stack)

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

	var mission := _current_mission()
	var design := _current_design()
	_set_platforms_from_mission(mission)
	if platform_a:
		platform_a.reset_recovery()
	if platform_b:
		platform_b.reset_recovery()
	# Reset Launch Site
	if launch_site:
		launch_site.reset_launch_site()

	# Spawn new stack on launch mount
	current_stack = stack_scene.instantiate() as FlightControllerScript
	current_stack.name = "RocketStack"
	current_stack.vehicle_name = "Stack"
	_configure_stack_design(current_stack)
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
		_update_camera_platform_views()
	if hud_controller:
		hud_controller.active_vehicle = current_stack
		hud_controller.booster_vehicle = null
		hud_controller.ship_vehicle = null
		hud_controller.guidance_booster = null
		hud_controller.guidance_ship = null
		hud_controller.mission_elapsed = 0.0
		hud_controller.banner_timer = 0.0
		hud_controller.platform_a_pos = platform_a.get_deck_target_position() if platform_a else mission.platform_a
		hud_controller.platform_b_pos = platform_b.get_deck_target_position() if platform_b else mission.platform_b

	var plat_a_pos: Vector3 = platform_a.get_deck_target_position() if platform_a else mission.platform_a
	var plat_b_pos: Vector3 = platform_b.get_deck_target_position() if platform_b else mission.platform_b
	if staging_manager:
		staging_manager.staging_altitude = float(mission.get("separation_altitude", 32000.0))
		staging_manager.staging_speed = float(mission.get("separation_speed", 1000.0))
		staging_manager.configure_mission(mission, design)
		staging_manager.setup_manager(current_stack, booster_scene, ship_scene, plat_a_pos, plat_b_pos, launch_site)

func start_mission() -> bool:
	var block_reason := get_launch_block_reason()
	if block_reason != "":
		if menu_controller and menu_controller.has_method("show_launch_blocked"):
			menu_controller.show_launch_blocked(block_reason)
		return false
	if menu_controller and menu_controller.has_method("clear_launch_blocked"):
		menu_controller.clear_launch_blocked()
	_apply_selected_mission_for_flight()
	# Respawn the pad stack so its RigidBody3D is created after the runtime Jolt
	# velocity-limit setting is active (the preview stack can keep the 500 m/s cap).
	_spawn_initial_stack()
	if menu_controller and menu_controller.has_method("show_title"):
		menu_controller.show_title(false)
	is_game_active = true
	get_tree().paused = false
	is_paused = false
	if staging_manager:
		staging_manager.start_mission_countdown()
	return true

func restart_mission() -> bool:
	var block_reason := get_launch_block_reason()
	if block_reason != "":
		return_to_menu()
		if menu_controller and menu_controller.has_method("show_launch_blocked"):
			menu_controller.show_launch_blocked(block_reason)
		return false
	if menu_controller and menu_controller.has_method("clear_launch_blocked"):
		menu_controller.clear_launch_blocked()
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
	_apply_selected_mission_for_flight()
	_spawn_initial_stack()
	is_game_active = true
	if staging_manager:
		staging_manager.start_mission_countdown()
	return true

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
	# Stay on the ship after staging. The booster view is one V press away.
	selected_vehicle = current_ship

	if camera_controller:
		camera_controller.set_target_vehicle(current_ship, "Ship")
	if hud_controller:
		hud_controller.active_vehicle = current_ship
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
	var mission := _current_mission()
	var planet := PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))
	var xp_before := ProfileScript.get_total_xp()
	var record := ProfileScript.record_mission(
		str(mission.get("id", get_selected_mission_id())),
		str(mission.get("planet_id", "earth")),
		full_success,
		bool(results.get("booster_success", false)),
		bool(results.get("ship_success", false)),
		float(results.get("elapsed_time", 0.0)),
		float(results.get("booster_error", -1.0)),
		float(results.get("ship_error", -1.0)),
		int(mission.get("reward_xp", 0))
	)
	var xp_after := ProfileScript.get_total_xp()
	var context := {
		"mission_id": str(mission.get("id", "")),
		"mission_name": str(mission.get("name", "")),
		"planet_id": str(planet.get("id", "earth")),
		"planet_name": str(planet.get("name", "")),
		"xp_before": xp_before,
		"xp_after": xp_after,
		"xp_gained": xp_after - xp_before,
		"record": record,
		"rank": ProfileScript.get_rank(),
	}
	if menu_controller and menu_controller.has_method("set_result_context"):
		menu_controller.set_result_context(context)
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
