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
@export var smooth_speed: float = 12.0
@export var look_smooth_speed: float = 18.0
@export var look_ahead_time: float = 0.12
@export var max_look_ahead: float = 24.0
@export var orbit_distance: float = 85.0
@export var chase_distance: float = 75.0
@export var chase_elevation: float = 20.0

var tracked_vehicle: Node3D = null
var current_vehicle_name: String = "Stack"
# Last frame's vehicle position, used for feed-forward so the chase camera
# moves with the vehicle instead of trailing behind at high speed.
var _last_vehicle_pos: Vector3 = Vector3.ZERO
var last_look_target: Vector3 = Vector3.ZERO
var last_velocity: Vector3 = Vector3.ZERO

# Fixed landmark locations
var launch_tower_pos: Vector3 = Vector3(-45.0, 40.0, 35.0)
var platform_a_cam_pos: Vector3 = Vector3(900.0 - 55.0, 18.0, 60.0 + 35.0)
var platform_b_cam_pos: Vector3 = Vector3(3500.0 - 55.0, 18.0, -60.0 + 35.0)

# Orbit control angles
var orbit_pitch: float = deg_to_rad(15.0)
var orbit_yaw: float = deg_to_rad(45.0)
var is_mouse_dragging: bool = false
var mouse_sensitivity: float = 0.005

# Last valid up vector, used as a roll fallback at exact vertical look angles.
var _view_up: Vector3 = Vector3.UP

# Screen shake (Round 6 trauma model: trauma^2 decay 1.2/s, 12-25 Hz,
# +-0.06 m and 0.15-0.4 deg at full trauma). shake_intensity is kept as an alias.
var shake_intensity: float = 0.0
var shake_enabled: bool = true
var trauma: float = 0.0
var trauma_time: float = 0.0
var last_shake_offset: Vector3 = Vector3.ZERO
var last_shake_angle_rad: float = 0.0
# Round 16 cloud trauma is separate from contact trauma.
# Effective shake = max(contact trauma, cloud trauma).
var cloud_trauma: float = 0.0
var cloud_trauma_time: float = 0.0
var cloud_nudge_px: float = 0.0
var cloud_nudge_count: int = 0
var cloud_nudge_time: float = 0.0
# Round 17 Low-tier contact nudge, separate from cloud nudge and continuous shake.
var contact_nudge_px: float = 0.0
var contact_nudge_count: int = 0
var contact_nudge_time: float = 0.0
var last_contact_trauma_request: float = 0.0
var last_shake_source: String = "none"
const TRAUMA_DECAY_PER_S := 1.2
const TRAUMA_MAX_OFFSET_M := 0.06
const TRAUMA_MAX_ANGLE_DEG := 0.4
const TRAUMA_FREQ_HZ := 18.0
const CLOUD_TRAUMA_MAX_OFFSET_M := 0.08
const CLOUD_TRAUMA_MAX_ANGLE_DEG := 0.5
const CLOUD_FREQ_LO_HZ := 3.4
const CLOUD_FREQ_MID_HZ := 5.1
const CLOUD_FREQ_HI_HZ := 6.3
const CLOUD_NUDGE_PX := 2.0
const CLOUD_NUDGE_TIME_S := 0.18
const CONTACT_NUDGE_PX := 2.0
const CONTACT_NUDGE_TIME_S := 0.18

func _ready() -> void:
	current = true
	# The curved ground script raises the far plane with the grid radius when needed.
	near = 0.5
	far = 600000.0

func set_target_vehicle(vehicle: Node3D, v_name: String) -> void:
	tracked_vehicle = vehicle
	current_vehicle_name = v_name
	_view_up = Vector3.UP
	last_velocity = Vector3.ZERO
	if is_instance_valid(vehicle):
		_last_vehicle_pos = vehicle.global_position
		last_look_target = vehicle.global_position
		var h := 120.0 if v_name == "Stack" else (70.0 if v_name == "Booster" else 50.0)
		global_position = vehicle.global_position + Vector3(h * 1.3, h * 0.9, h * 1.6)
		look_at(vehicle.global_position + Vector3.UP * h * 0.5)

func _vehicle_velocity() -> Vector3:
	if is_instance_valid(tracked_vehicle) and "linear_velocity" in tracked_vehicle:
		var v = tracked_vehicle.get("linear_velocity")
		if v is Vector3 and (v as Vector3).is_finite():
			return v
	return Vector3.ZERO

## Small lead point ahead of the vehicle along its velocity, clamped so the
## rocket stays near the middle of the frame at orbital speeds.
func _look_ahead_offset(velocity: Vector3) -> Vector3:
	var offset := velocity * look_ahead_time
	if offset.length() > max_look_ahead:
		offset = offset.normalized() * max_look_ahead
	return offset

func cycle_camera_mode() -> void:
	var next_idx := (int(current_mode) + 1) % int(CameraMode.size())
	current_mode = next_idx as CameraMode

func add_camera_shake(amount: float) -> void:
	add_trauma(amount)

## Add trauma (liftoff +0.35, Max-Q +0.30, MECO +0.20, engine +0.15,
## touchdown +0.40, plasma +0.08). Shake amplitude uses trauma^2.
func add_trauma(amount: float) -> void:
	if shake_enabled:
		trauma = clampf(trauma + amount, 0.0, 1.5)
		shake_intensity = trauma

func reset_shake() -> void:
	trauma = 0.0
	shake_intensity = 0.0
	trauma_time = 0.0
	cloud_trauma = 0.0
	cloud_trauma_time = 0.0
	cloud_nudge_px = 0.0
	cloud_nudge_time = 0.0
	contact_nudge_px = 0.0
	contact_nudge_time = 0.0
	last_contact_trauma_request = 0.0
	last_shake_offset = Vector3.ZERO
	last_shake_angle_rad = 0.0
	last_shake_source = "none"

## Round 16: cloud buffet trauma. Low tier gets no continuous shake; reduced
## motion zeroes cloud trauma.
func set_cloud_trauma(amount: float, p_tier: int = QualityTier.Tier.HIGH, p_reduced: bool = false) -> void:
	if not shake_enabled or p_reduced or int(p_tier) == QualityTier.Tier.LOW:
		cloud_trauma = 0.0
		return
	cloud_trauma = clampf(amount, 0.0, 1.5)

func trigger_low_cloud_nudge() -> void:
	if cloud_nudge_px > 0.001:
		return
	cloud_nudge_px = CLOUD_NUDGE_PX
	cloud_nudge_time = 0.0
	cloud_nudge_count += 1

## Round 17: one contact feedback entry point. High/Balanced add bounded contact
## trauma, Low gets one 2 px nudge only, and Reduced Motion / camera_shake off
## give zero motion. Cloud trauma is untouched.
func apply_contact_feedback(amount: float, p_tier: int = QualityTier.Tier.HIGH, p_reduced_motion: bool = false) -> bool:
	last_contact_trauma_request = clampf(amount, 0.0, 1.0)
	if not shake_enabled or p_reduced_motion:
		last_contact_trauma_request = 0.0
		return false
	if int(p_tier) == QualityTier.Tier.LOW:
		if contact_nudge_px <= 0.001:
			contact_nudge_px = CONTACT_NUDGE_PX
			contact_nudge_time = 0.0
			contact_nudge_count += 1
		return true
	add_trauma(last_contact_trauma_request)
	return true

func effective_trauma() -> float:
	return maxf(trauma, cloud_trauma)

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
	# Decay trauma at 1.2/s; shake amplitude is trauma^2.
	if not shake_enabled:
		trauma = 0.0
		shake_intensity = 0.0
	elif trauma > 0.001:
		trauma = move_toward(trauma, 0.0, delta * TRAUMA_DECAY_PER_S)
		shake_intensity = trauma
	else:
		trauma = 0.0
		shake_intensity = 0.0
	trauma_time += delta
	cloud_trauma_time += delta
	if cloud_nudge_px > 0.001:
		cloud_nudge_time += delta
		cloud_nudge_px = maxf(0.0, CLOUD_NUDGE_PX * (1.0 - cloud_nudge_time / CLOUD_NUDGE_TIME_S))
	if contact_nudge_px > 0.001:
		contact_nudge_time += delta
		contact_nudge_px = maxf(0.0, CONTACT_NUDGE_PX * (1.0 - contact_nudge_time / CONTACT_NUDGE_TIME_S))
	v_offset = -cloud_nudge_px * 0.004

	if not is_instance_valid(tracked_vehicle):
		return

	var height := 120.0 if current_vehicle_name == "Stack" else (70.0 if current_vehicle_name == "Booster" else 50.0)
	var vehicle_pos := tracked_vehicle.global_position
	var target_pos := vehicle_pos + tracked_vehicle.global_basis.y * height * 0.5
	var velocity := _vehicle_velocity()
	last_velocity = velocity
	var look_target := target_pos + _look_ahead_offset(velocity)
	last_look_target = look_target
	# Exponential smoothing factors: independent of frame rate, never clamped
	# before use (clamping at large delta would add hidden frame-rate dependence).
	var dt_factor := 1.0 - exp(-smooth_speed * delta)
	var look_factor := 1.0 - exp(-look_smooth_speed * delta)

	# Feed-forward: carry the camera with the vehicle's motion, then smooth only
	# the residual offset. This removes the steady-state lag at high speed.
	# Large jumps (teleport/reset) are ignored; set_target_vehicle snaps instead.
	var vehicle_delta := vehicle_pos - _last_vehicle_pos
	var follows_vehicle := current_mode == CameraMode.CHASE or current_mode == CameraMode.ORBIT or (current_mode == CameraMode.CINEMATIC and target_pos.y >= 400.0)
	if follows_vehicle and vehicle_delta.length() <= 500.0:
		global_position += vehicle_delta
	_last_vehicle_pos = vehicle_pos

	match current_mode:
		CameraMode.CHASE:
			# Chase camera positioned behind vehicle trajectory or local orientation
			var back_offset := Vector3(0.65, 0.18, 1.0).normalized() * maxf(chase_distance, height * 1.9)
			# Also ensure elevation above target
			var desired_pos := target_pos + back_offset + Vector3.UP * chase_elevation
			global_position = global_position.lerp(desired_pos, dt_factor)
			# Look slightly above vehicle center of mass and a little ahead of travel
			_smooth_look_at(look_target, look_factor)

		CameraMode.ORBIT:
			# Spherical coordinate positioning centered on vehicle
			var offset := Vector3(
				sin(orbit_yaw) * cos(orbit_pitch),
				sin(orbit_pitch),
				cos(orbit_yaw) * cos(orbit_pitch)
			) * maxf(orbit_distance, height * 1.4)
			var desired_pos := target_pos + offset
			# Keep the orbit camera clear of the sea/deck when pitched down.
			desired_pos.y = maxf(desired_pos.y, 1.0)
			global_position = global_position.lerp(desired_pos, dt_factor)
			_smooth_look_at(target_pos, dt_factor)

		CameraMode.LAUNCH_TOWER:
			# Fixed at tower looking tracking the ascending rocket
			global_position = global_position.lerp(launch_tower_pos, dt_factor)
			_smooth_look_at(target_pos, look_factor)

		CameraMode.PLATFORM_A:
			# Fixed at Platform A drone ship looking up at incoming stage
			global_position = global_position.lerp(platform_a_cam_pos, dt_factor)
			_smooth_look_at(target_pos, look_factor)

		CameraMode.PLATFORM_B:
			# Fixed at Platform B drone ship looking up at incoming ship
			global_position = global_position.lerp(platform_b_cam_pos, dt_factor)
			_smooth_look_at(target_pos, look_factor)

		CameraMode.CINEMATIC:
			# Auto-select the most dramatic camera angle based on altitude and clearance
			if target_pos.y < 150.0 and target_pos.x < 300.0:
				# Near pad -> Tower camera
				global_position = global_position.lerp(launch_tower_pos, dt_factor)
				_smooth_look_at(target_pos, look_factor)
			elif target_pos.y < 400.0:
				# Approaching landing platform -> Platform view
				var plat_cam := platform_a_cam_pos if current_vehicle_name == "Booster" else platform_b_cam_pos
				global_position = global_position.lerp(plat_cam, dt_factor)
				_smooth_look_at(target_pos, look_factor)
			else:
				# High altitude flight -> Dramatic chase angle
				var cinematic_offset := Vector3(-chase_distance * 0.8, chase_elevation * 1.2, chase_distance * 0.6)
				var desired_pos := target_pos + cinematic_offset
				global_position = global_position.lerp(desired_pos, dt_factor)
				_smooth_look_at(look_target, look_factor)

	# Apply effective trauma^2 shake: contact = 12-25 Hz (unchanged), cloud = 3-7 Hz
	# buffet. Whichever of contact/cloud trauma is larger drives the frame.
	var effective := effective_trauma()
	if shake_enabled and effective > 0.001:
		if cloud_trauma > trauma:
			var c_amp := cloud_trauma * cloud_trauma
			var shake_offset := Vector3(
				sin(cloud_trauma_time * TAU * CLOUD_FREQ_LO_HZ) * CLOUD_TRAUMA_MAX_OFFSET_M * c_amp,
				sin(cloud_trauma_time * TAU * CLOUD_FREQ_MID_HZ + 1.1) * CLOUD_TRAUMA_MAX_OFFSET_M * c_amp,
				sin(cloud_trauma_time * TAU * CLOUD_FREQ_HI_HZ + 2.3) * CLOUD_TRAUMA_MAX_OFFSET_M * 0.5 * c_amp
			)
			var shake_angle := deg_to_rad(CLOUD_TRAUMA_MAX_ANGLE_DEG) * c_amp
			global_position += shake_offset
			rotate_object_local(Vector3.RIGHT, sin(cloud_trauma_time * TAU * CLOUD_FREQ_MID_HZ + 0.6) * shake_angle)
			rotate_object_local(Vector3.UP, sin(cloud_trauma_time * TAU * (CLOUD_FREQ_HI_HZ * 0.82) + 1.7) * shake_angle * 0.7)
			last_shake_offset = shake_offset
			last_shake_angle_rad = shake_angle
			last_shake_source = "cloud"
		else:
			var amp := trauma * trauma
			var freq := TRAUMA_FREQ_HZ
			var shake_offset := Vector3(
				sin(trauma_time * TAU * freq) * TRAUMA_MAX_OFFSET_M * amp,
				sin(trauma_time * TAU * (freq * 1.17) + 1.3) * TRAUMA_MAX_OFFSET_M * amp,
				sin(trauma_time * TAU * (freq * 0.83) + 2.1) * TRAUMA_MAX_OFFSET_M * 0.5 * amp
			)
			var shake_angle := deg_to_rad(TRAUMA_MAX_ANGLE_DEG) * amp
			global_position += shake_offset
			rotate_object_local(Vector3.RIGHT, sin(trauma_time * TAU * freq + 0.7) * shake_angle)
			rotate_object_local(Vector3.UP, sin(trauma_time * TAU * (freq * 1.31) + 1.9) * shake_angle * 0.7)
			last_shake_offset = shake_offset
			last_shake_angle_rad = shake_angle
			last_shake_source = "contact"
	else:
		last_shake_offset = Vector3.ZERO
		last_shake_angle_rad = 0.0
		last_shake_source = "none"
	if contact_nudge_px > 0.001:
		global_position += Vector3(0.0, contact_nudge_px * 0.004, 0.0)
	# Safety floor: never let the camera fall below sea level.
	global_position.y = maxf(global_position.y, 1.0)

func _smooth_look_at(look_target: Vector3, factor: float) -> void:
	var offset := look_target - global_position
	if offset.length_squared() < 0.0001:
		return
	var forward := offset.normalized()
	var up := _stable_view_up(forward)
	var desired := Transform3D.IDENTITY.looking_at(forward, up).basis
	if not desired.is_finite():
		return
	global_basis = global_basis.orthonormalized().slerp(desired, clampf(factor, 0.0, 1.0))

## Returns an up vector perpendicular to `forward`. Away from vertical the
## horizon stays level (world up projected onto the view plane). Near vertical
## that projection vanishes, so the roll reference blends smoothly to the
## camera's carried up vector instead of jumping to a different axis.
func _stable_view_up(forward: Vector3) -> Vector3:
	var vertical := absf(forward.dot(Vector3.UP))
	# 0 below 0.95 (about 71.8 deg elevation), 1 above 0.999 (about 87.4 deg).
	var blend := smoothstep(0.95, 0.999, vertical)
	var world_up := Vector3.UP - forward * forward.y
	var carried := global_basis.y - forward * global_basis.y.dot(forward)
	if carried.length_squared() < 0.000001:
		carried = _view_up - forward * _view_up.dot(forward)
	var up: Vector3
	if world_up.length_squared() > 0.000001:
		up = world_up.normalized()
		if blend > 0.0 and carried.length_squared() > 0.000001:
			var carried_dir := carried.normalized()
			var roll := atan2(forward.dot(up.cross(carried_dir)), clampf(up.dot(carried_dir), -1.0, 1.0))
			up = up.rotated(forward, roll * blend)
	elif carried.length_squared() > 0.000001:
		up = carried.normalized()
	else:
		up = Vector3.FORWARD - forward * forward.z
		if up.length_squared() < 0.000001:
			up = Vector3.RIGHT - forward * forward.x
	up = up.normalized()
	if absf(up.dot(forward)) < 0.01:
		_view_up = up
	return up

func get_mode_name() -> String:
	match current_mode:
		CameraMode.CHASE: return "CHASE"
		CameraMode.ORBIT: return "ORBIT (DRAG/WHEEL)"
		CameraMode.LAUNCH_TOWER: return "LAUNCH TOWER"
		CameraMode.PLATFORM_A: return "PLATFORM A VIEW"
		CameraMode.PLATFORM_B: return "PLATFORM B VIEW"
		CameraMode.CINEMATIC: return "CINEMATIC AUTO"
		_: return "CAMERA"
