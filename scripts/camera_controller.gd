class_name CameraController
extends Camera3D

enum CameraMode {
	CHASE,
	ORBIT,
	LAUNCH_TOWER,
	PLATFORM_A,
	PLATFORM_B,
	CINEMATIC
}

@export var current_mode: CameraMode = CameraMode.CHASE
@export var smooth_speed: float = 6.0
@export var orbit_distance: float = 85.0
@export var chase_distance: float = 75.0
@export var chase_elevation: float = 20.0

var last_vehicle_position := Vector3.ZERO
var tracked_vehicle: Node3D = null
var current_vehicle_name: String = "Stack"

# Fixed landmark locations
var launch_tower_pos: Vector3 = Vector3(-45.0, 40.0, 35.0)
var platform_a_cam_pos: Vector3 = Vector3(900.0 - 55.0, 18.0, 60.0 + 35.0)
var platform_b_cam_pos: Vector3 = Vector3(3500.0 - 55.0, 18.0, -60.0 + 35.0)

# Orbit control angles
var orbit_pitch: float = deg_to_rad(15.0)
var orbit_yaw: float = deg_to_rad(45.0)
var is_mouse_dragging: bool = false
var mouse_sensitivity: float = 0.005

# Screen shake
var shake_intensity: float = 0.0
var shake_enabled: bool = true

func _ready() -> void:
	current = true

func set_target_vehicle(vehicle: Node3D, v_name: String) -> void:
	tracked_vehicle = vehicle
	last_vehicle_position = vehicle.global_position if is_instance_valid(vehicle) else Vector3.ZERO
	current_vehicle_name = v_name
	if is_instance_valid(vehicle):
		var h := 120.0 if v_name == "Stack" else (70.0 if v_name == "Booster" else 50.0)
		global_position = vehicle.global_position + Vector3(h * 1.3, h * 0.9, h * 1.6)
		look_at(vehicle.global_position + Vector3.UP * h * 0.5)

func cycle_camera_mode() -> void:
	is_mouse_dragging = false
	var next_idx := (int(current_mode) + 1) % 6
	current_mode = next_idx as CameraMode

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		is_mouse_dragging = false

func add_camera_shake(amount: float) -> void:
	if shake_enabled:
		shake_intensity = clampf(shake_intensity + amount, 0.0, 1.5)

func _unhandled_input(event: InputEvent) -> void:
	if current_mode == CameraMode.ORBIT:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
				is_mouse_dragging = event.pressed
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				orbit_distance = clampf(orbit_distance - 5.0, 15.0, 300.0)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				orbit_distance = clampf(orbit_distance + 5.0, 15.0, 300.0)

		elif event is InputEventMouseMotion and is_mouse_dragging:
			orbit_yaw -= event.relative.x * mouse_sensitivity
			orbit_pitch = clampf(orbit_pitch - event.relative.y * mouse_sensitivity, -deg_to_rad(80.0), deg_to_rad(85.0))

func _process(delta: float) -> void:
	# Decay screen shake
	if shake_intensity > 0.001:
		shake_intensity = move_toward(shake_intensity, 0.0, delta * 2.5)

	if not tracked_vehicle or not is_instance_valid(tracked_vehicle):
		return

	# Carry the camera with target translation before smoothing its relative offset.
	# Otherwise kilometre-per-second entry leaves the camera far behind the vehicle.
	global_position += tracked_vehicle.global_position - last_vehicle_position
	last_vehicle_position = tracked_vehicle.global_position
	near = clampf(tracked_vehicle.global_position.y * 0.0005, 0.1, 20.0)
	var height := 120.0 if current_vehicle_name == "Stack" else (70.0 if current_vehicle_name == "Booster" else 50.0)
	var target_pos := tracked_vehicle.global_position + tracked_vehicle.global_basis.y * height * 0.5
	var target_basis := tracked_vehicle.global_transform.basis
	var dt_factor := 1.0 - exp(-smooth_speed * delta)

	match current_mode:
		CameraMode.CHASE:
			# Chase camera positioned behind vehicle trajectory or local orientation
			var back_offset := Vector3(0.65, 0.18, 1.0).normalized() * maxf(chase_distance, height * 1.9)
			# Also ensure elevation above target
			var desired_pos := target_pos + back_offset + Vector3.UP * chase_elevation
			global_position = global_position.lerp(desired_pos, dt_factor)
			# Look slightly above vehicle center of mass
			_smooth_look_at(target_pos, dt_factor)

		CameraMode.ORBIT:
			# Spherical coordinate positioning centered on vehicle
			var offset := Vector3(
				sin(orbit_yaw) * cos(orbit_pitch),
				sin(orbit_pitch),
				cos(orbit_yaw) * cos(orbit_pitch)
			) * maxf(orbit_distance, height * 1.4)
			var desired_pos := target_pos + offset
			global_position = global_position.lerp(desired_pos, dt_factor)
			_smooth_look_at(target_pos, dt_factor)

		CameraMode.LAUNCH_TOWER:
			# Fixed at tower looking tracking the ascending rocket
			global_position = global_position.lerp(launch_tower_pos, dt_factor)
			_smooth_look_at(target_pos, dt_factor * 1.5)

		CameraMode.PLATFORM_A:
			# Fixed at Platform A drone ship looking up at incoming stage
			global_position = global_position.lerp(platform_a_cam_pos, dt_factor)
			_smooth_look_at(target_pos, dt_factor * 1.5)

		CameraMode.PLATFORM_B:
			# Fixed at Platform B drone ship looking up at incoming ship
			global_position = global_position.lerp(platform_b_cam_pos, dt_factor)
			_smooth_look_at(target_pos, dt_factor * 1.5)

		CameraMode.CINEMATIC:
			# Auto-select the most dramatic camera angle based on altitude and clearance
			if target_pos.y < 150.0 and target_pos.x < 300.0:
				# Near pad -> Tower camera
				global_position = global_position.lerp(launch_tower_pos, dt_factor)
				_smooth_look_at(target_pos, dt_factor)
			elif target_pos.y < 400.0:
				# Approaching landing platform -> Platform view
				var plat_cam := platform_a_cam_pos if current_vehicle_name == "Booster" else platform_b_cam_pos
				global_position = global_position.lerp(plat_cam, dt_factor)
				_smooth_look_at(target_pos, dt_factor)
			else:
				# High altitude flight -> Dramatic chase angle
				var cinematic_offset := Vector3(-chase_distance * 0.8, chase_elevation * 1.2, chase_distance * 0.6)
				var desired_pos := target_pos + cinematic_offset
				global_position = global_position.lerp(desired_pos, dt_factor)
				_smooth_look_at(target_pos, dt_factor)

	# Apply subtle screen shake
	if shake_intensity > 0.001:
		var shake_offset := Vector3(
			randf_range(-1.0, 1.0) * shake_intensity * 0.4,
			randf_range(-1.0, 1.0) * shake_intensity * 0.4,
			randf_range(-1.0, 1.0) * shake_intensity * 0.2
		)
		global_position += shake_offset

func _smooth_look_at(look_target: Vector3, _factor: float) -> void:
	var forward := (look_target - global_position).normalized()
	if forward.length_squared() > 0.001:
		# Use Vector3.UP as up vector, handling near-vertical singularities cleanly
		var up := Vector3.UP
		if absf(forward.dot(up)) > 0.98:
			up = Vector3.FORWARD
		var desired := Transform3D.IDENTITY.looking_at(forward, up).basis
		global_basis = global_basis.slerp(desired, clampf(_factor, 0.0, 1.0))

func get_mode_name() -> String:
	match current_mode:
		CameraMode.CHASE: return "CHASE"
		CameraMode.ORBIT: return "ORBIT (DRAG/WHEEL)"
		CameraMode.LAUNCH_TOWER: return "LAUNCH TOWER"
		CameraMode.PLATFORM_A: return "PLATFORM A VIEW"
		CameraMode.PLATFORM_B: return "PLATFORM B VIEW"
		CameraMode.CINEMATIC: return "CINEMATIC AUTO"
		_: return "CAMERA"
