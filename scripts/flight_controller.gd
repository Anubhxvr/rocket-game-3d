class_name FlightController
extends RigidBody3D

const AtmosphereScript = preload("res://scripts/atmosphere.gd")

# Identification & Mode
@export var vehicle_name: String = "Vehicle"
@export var is_autopilot: bool = true
@export var is_manual_attitude_assist: bool = true # SAS stability assist

# Mass & Fuel
@export var dry_mass: float = 100000.0 # kg
@export var propellant_mass: float = 350000.0 # kg
@export var max_propellant: float = 350000.0 # kg
@export var landing_fuel_reserve: float = 35000.0 # kg

# Mass-distribution geometry (metres; local +Y is the vehicle axis, base at y=0).
# Spans match the collision cylinders and visual tank sections in scenes/*.tscn.
const BODY_RADIUS := 4.5 # m, common tank radius
const STACK_SHIP_DRY_MASS := 100000.0 # kg, upper-stage dry mass inside the stack
const STACK_SHIP_TANK_MAX := 300000.0 # kg, protected upper-stage propellant
const BOOSTER_TANK_MAX := 850000.0 # kg, booster tank capacity set at staging
const STACK_SHIP_OFFSET := 70.0 # m, ship origin above booster base in the stack
const BOOSTER_DRY_SPAN := Vector2(0.0, 70.0) # m, dry structure base..top
const BOOSTER_TANK_SPAN := Vector2(2.0, 68.0) # m, propellant tank base..top
const SHIP_DRY_SPAN := Vector2(0.0, 50.0)
const SHIP_TANK_SPAN := Vector2(1.0, 33.0)
# Propulsion
@export var max_thrust: float = 13000000.0 # Newtons
@export var min_throttle: float = 0.03 # Minimum throttle when ignited
@export var specific_impulse: float = 330.0 # seconds (sea level)
@export var gimbal_range_deg: float = 8.0 # Max engine gimbal angle
@export var throttle_response_rate: float = 2.5 # 1/s rate of change

# Aerodynamics
@export var drag_cross_section_frontal: float = 63.6 # m^2 (9m diameter cylinder)
@export var drag_cross_section_side: float = 450.0 # m^2 (broadside belly-flop)
@export var cd_frontal: float = 0.35 # Nose-first or tail-first drag coef
@export var cd_side: float = 1.30 # Broadside drag coef
# Game-scale flap/grid-fin authority: torque budget at aero_reference_pressure, linearly
# scaled by dynamic pressure and capped. Zero in vacuum.
@export var aero_control_authority: float = 60000000.0 # Nm at reference dynamic pressure
@export var aero_reference_pressure: float = 10000.0 # Pa

# RCS (Reaction Control System)
@export var rcs_torque: float = 10000000.0 # Nm, bounded RCS torque budget
@export var rcs_fuel_rate: float = 15.0 # kg/s at full RCS demand

# Landing Gear
@export var leg_extension_speed: float = 1.5 # 1/s
var legs_deployed: bool = false
var leg_extension: float = 0.0 # 0.0 (retracted) to 1.0 (fully deployed)

# Dynamic State
var engine_ignited: bool = false
var target_throttle: float = 0.0
var current_throttle: float = 0.0
var gimbal_pitch: float = 0.0 # -1.0 to 1.0
var gimbal_yaw: float = 0.0 # -1.0 to 1.0

# Steering command (-1.0 to 1.0) for manual flight
var cmd_pitch: float = 0.0
var cmd_yaw: float = 0.0
var cmd_roll: float = 0.0

# Telemetry
var altitude_asl: float = 0.0
var ground_clearance: float = 0.0
var vertical_speed: float = 0.0
var horizontal_speed: float = 0.0
var total_speed: float = 0.0
var dynamic_pressure: float = 0.0
var heating_factor: float = 0.0
var is_touchdown: bool = false
var touchdown_velocity: Vector3 = Vector3.ZERO
var recovery_result: String = ""
var impact_velocity: Vector3 = Vector3.ZERO
var previous_velocity: Vector3 = Vector3.ZERO
var contact_time: float = 0.0
var contact_body: Node3D = null
var recovery_target: Vector3 = Vector3.ZERO
var recovery_details: Dictionary = {}
var has_flown: bool = false
var rcs_demand := 0.0
var rcs_activity := 0.0
# Local-space torque request from steer_towards(); spent by the actuator allocator.
var requested_torque := Vector3.ZERO

# Ground contact raycast
var ground_ray: RayCast3D = null

# Particles and visual references (cached once after vehicle_visuals.build())
var plume_particles: CPUParticles3D = null
var engine_light: OmniLight3D = null
var exhaust_core: MeshInstance3D = null
var rcs_jets_particles: CPUParticles3D = null
var legs_visual: Node3D = null

func _ready() -> void:
	# Disable engine-level default gravity so we can apply precise altitude-dependent gravity
	gravity_scale = 0.0
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = DAMP_MODE_REPLACE
	angular_damp = 0.0
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = true
	can_sleep = false
	collision_layer = 2
	collision_mask = 3
	mass = dry_mass + propellant_mass
	_update_mass_properties()
	_setup_internal_sensors()
	preload("res://scripts/vehicle_visuals.gd").build(self)
	# Resolve plume/core/jet/light/leg nodes after build() has created its meshes.
	_find_visual_components()

func _find_visual_components() -> void:
	plume_particles = get_node_or_null("Plume") as CPUParticles3D
	engine_light = get_node_or_null("EngineLight") as OmniLight3D
	exhaust_core = get_node_or_null("ExhaustCore") as MeshInstance3D
	rcs_jets_particles = get_node_or_null("RCSJets") as CPUParticles3D
	legs_visual = get_node_or_null("Visuals/LandingLegs") as Node3D

func _setup_internal_sensors() -> void:
	if not ground_ray:
		ground_ray = RayCast3D.new()
		ground_ray.name = "GroundRay"
		ground_ray.target_position = Vector3(0, -50000.0, 0)
		ground_ray.collision_mask = 1 # Ground and platforms
		add_child(ground_ray)

func _physics_process(delta: float) -> void:
	_update_contact(delta)
	_update_telemetry(delta)
	previous_velocity = linear_velocity
	_update_fuel_and_mass(delta)
	_update_landing_gear(delta)
	_apply_physics_forces(delta)

func _process(delta: float) -> void:
	_update_visual_effects(delta)
	_update_leg_visuals()

func _update_telemetry(_delta: float) -> void:
	altitude_asl = global_position.y
	vertical_speed = linear_velocity.y
	var horiz_vel := Vector2(linear_velocity.x, linear_velocity.z)
	horizontal_speed = horiz_vel.length()
	total_speed = linear_velocity.length()

	if ground_ray:
		ground_ray.global_basis = Basis.IDENTITY
		ground_ray.global_position = global_position + Vector3.UP * 0.5
	# Ground / deck clearance
	if ground_ray and ground_ray.is_colliding():
		ground_clearance = maxf(0.0, global_position.y - ground_ray.get_collision_point().y)
	else:
		ground_clearance = maxf(0.0, altitude_asl - 2.0)

	dynamic_pressure = AtmosphereScript.get_dynamic_pressure(altitude_asl, total_speed)
	heating_factor = AtmosphereScript.get_heating_factor(altitude_asl, total_speed)

func _update_fuel_and_mass(delta: float) -> void:
	# Throttle slew
	if engine_ignited and target_throttle > 0.0:
		var clamped_target := clampf(target_throttle, min_throttle, 1.0)
		current_throttle = move_toward(current_throttle, clamped_target, throttle_response_rate * delta)
	else:
		current_throttle = move_toward(current_throttle, 0.0, throttle_response_rate * 2.0 * delta)
		if current_throttle <= 0.001:
			current_throttle = 0.0
			engine_ignited = false

	# Fuel consumption
	if current_throttle > 0.0 and propellant_mass > 0.0:
		var thrust_newtons := max_thrust * current_throttle
		var fuel_flow := thrust_newtons / (specific_impulse * 9.80665) # kg/s
		var burned := fuel_flow * delta
		propellant_mass = maxf(0.0, propellant_mass - burned)
		if propellant_mass <= 0.0:
			current_throttle = 0.0
			engine_ignited = false

	# RCS propellant is metered in _apply_physics_forces() by the fraction of the RCS
	# torque budget actually used that step.
	# Stack COM follows the fuel still owned by its booster tank.
	mass = dry_mass + propellant_mass
	if vehicle_name == "Stack":
		var upper_mass := STACK_SHIP_DRY_MASS + minf(STACK_SHIP_TANK_MAX, propellant_mass)
		center_of_mass.y = ((mass - upper_mass) * 30.0 + upper_mass * 90.0) / mass
	_update_mass_properties()

# Transverse moment of inertia contribution of one uniform solid-cylinder segment
# about the vehicle's rotational reference (local COM), using the parallel-axis theorem:
# I = m*(L^2/12 + r^2/4) + m*d^2, d = segment centroid - reference.
func _add_segment(segments: Array, segment_mass: float, span: Vector2, reference_y: float) -> void:
	if segment_mass <= 0.0 or span.y <= span.x:
		return
	var length := span.y - span.x
	var centroid := 0.5 * (span.x + span.y)
	var own := segment_mass * (length * length / 12.0 + BODY_RADIUS * BODY_RADIUS / 4.0)
	var offset := centroid - reference_y
	segments.append(own + segment_mass * offset * offset)

# Propellant occupies the aft (bottom) part of its tank up to the current fill fraction.
# Its column gets shorter as fuel drains, which moves mass down and lowers inertia.
func _add_propellant_column(segments: Array, fluid_mass: float, tank_capacity: float, tank_span: Vector2, reference_y: float) -> void:
	var fill := clampf(fluid_mass / maxf(1.0, tank_capacity), 0.0, 1.0)
	if fill <= 0.0:
		return
	var column_span := Vector2(tank_span.x, tank_span.x + (tank_span.y - tank_span.x) * fill)
	_add_segment(segments, fluid_mass, column_span, reference_y)

# Transverse inertia of the current dry-body + propellant distribution.
# Referenced to the existing center_of_mass so the solver tensor and the torque
# scaling in steer_towards describe the same rotation point.
func _compute_transverse_inertia() -> float:
	var reference_y := center_of_mass.y
	var segments: Array = []
	match vehicle_name:
		"Stack":
			# Booster tank feeds ascent; upper-stage propellant is protected until it drains.
			var ship_prop := minf(STACK_SHIP_TANK_MAX, propellant_mass)
			var booster_prop := maxf(0.0, propellant_mass - STACK_SHIP_TANK_MAX)
			var ship_shift := Vector2(STACK_SHIP_OFFSET, STACK_SHIP_OFFSET)
			_add_segment(segments, dry_mass - STACK_SHIP_DRY_MASS, BOOSTER_DRY_SPAN, reference_y)
			_add_segment(segments, STACK_SHIP_DRY_MASS, SHIP_DRY_SPAN + ship_shift, reference_y)
			_add_propellant_column(segments, booster_prop, BOOSTER_TANK_MAX, BOOSTER_TANK_SPAN, reference_y)
			_add_propellant_column(segments, ship_prop, STACK_SHIP_TANK_MAX, SHIP_TANK_SPAN + ship_shift, reference_y)
		"Booster":
			_add_segment(segments, dry_mass, BOOSTER_DRY_SPAN, reference_y)
			_add_propellant_column(segments, propellant_mass, max_propellant, BOOSTER_TANK_SPAN, reference_y)
		_:
			_add_segment(segments, dry_mass, SHIP_DRY_SPAN, reference_y)
			_add_propellant_column(segments, propellant_mass, max_propellant, SHIP_TANK_SPAN, reference_y)
	var total := 0.0
	for contribution in segments:
		total += float(contribution)
	return total

# Writes the distribution-based tensor to the rigid body. Godot/Jolt treats a non-zero
# RigidBody3D.inertia as the local-space principal inertia about center_of_mass instead of
# the uniform-cylinder shape estimate, so the solver follows the fuel-dependent model.
func _update_mass_properties() -> void:
	var transverse := _compute_transverse_inertia()
	if transverse <= 0.0:
		return
	# Axial inertia about the long axis of a solid cylinder: I = m*r^2/2.
	var axial := 0.5 * mass * BODY_RADIUS * BODY_RADIUS
	var next_inertia := Vector3(transverse, axial, transverse)
	if not inertia.is_equal_approx(next_inertia):
		inertia = next_inertia

func _update_landing_gear(delta: float) -> void:
	var target_ext := 1.0 if legs_deployed else 0.0
	leg_extension = move_toward(leg_extension, target_ext, leg_extension_speed * delta)

# Render-only: reads physical leg_extension, writes visual node state. Never called from physics.
func _update_leg_visuals() -> void:
	if not is_instance_valid(legs_visual):
		return
	legs_visual.visible = leg_extension > 0.05
	legs_visual.scale = Vector3(lerpf(0.55,1.0,leg_extension), 1.0, lerpf(0.55,1.0,leg_extension))

func _apply_physics_forces(delta: float) -> void:
	# 1. Custom Altitude-dependent Gravity (applied at center of mass)
	var g := AtmosphereScript.get_gravity(altitude_asl)
	var grav_force := Vector3.DOWN * (mass * g)
	apply_central_force(grav_force)

	# 2. Thrust, gimbal TVC, aerodynamic surfaces and RCS.
	_apply_actuators(delta)

	# 3. Aerodynamics (Drag and Crossflow)
	var rho := AtmosphereScript.get_density(altitude_asl)
	if rho > 0.0001 and total_speed > 0.5:
		var vel_dir := linear_velocity.normalized()
		var rocket_up := global_transform.basis.y.normalized()
		var cos_angle := clampf(rocket_up.dot(vel_dir), -1.0, 1.0)
		var sin_angle := sqrt(maxf(0.0, 1.0 - cos_angle * cos_angle))

		var effective_area := lerpf(drag_cross_section_frontal, drag_cross_section_side, sin_angle)
		var effective_cd := lerpf(cd_frontal, cd_side, sin_angle)

		var drag_magnitude := 0.5 * rho * total_speed * total_speed * effective_cd * effective_area
		var drag_force := -vel_dir * drag_magnitude
		apply_central_force(drag_force)

# Body-frame torque request: guidance request when autopilot is on, stick command when off.
func _control_torque_request() -> Vector3:
	if is_autopilot:
		return requested_torque
	if propellant_mass <= 0.0:
		return Vector3.ZERO
	var request := Vector3(cmd_pitch, cmd_roll * 0.5, cmd_yaw) * rcs_torque
	if is_manual_attitude_assist and absf(cmd_pitch) < 0.05 and absf(cmd_yaw) < 0.05 and absf(cmd_roll) < 0.05:
		# Manual SAS: angular-rate damping expressed as a body-frame torque request.
		var assist_world := (-angular_velocity * (mass * 50.0)).limit_length(rcs_torque)
		request = global_basis.transposed() * assist_world
	return request

# Allocates one bounded torque request across independent actuators: engine gimbal (TVC),
# aerodynamic surfaces and RCS. Every torque is bounded by its own budget; RCS propellant
# is metered by the share of the RCS budget used. Earlier attempts applied a single
# unrestricted torque, so the attitude loop asked for rates no real actuator could give.
func _apply_actuators(delta: float) -> void:
	var request := _control_torque_request()
	requested_torque = Vector3.ZERO

	# --- Engine thrust and thrust-vector control -------------------------------------
	# Thrust acts along the gimbaled engine axis at local (0, -lever, 0), so the same
	# force appears as an axial central force plus the lateral torque (-lever*fz, 0, lever*fx).
	var thrust_mag := max_thrust * current_throttle if (current_throttle > 0.0 and propellant_mass > 0.0) else 0.0
	var engine_lever := maxf(center_of_mass.y, 1.0) # engines at local y = 0, COM above origin
	var range_rad := deg_to_rad(clampf(gimbal_range_deg, 0.0, 45.0))
	var lateral_thrust_max := thrust_mag * sin(range_rad)
	var tvc_torque := Vector3.ZERO # body frame, lateral axes only (gimbal cannot roll the vehicle)
	gimbal_pitch = 0.0
	gimbal_yaw = 0.0
	if thrust_mag > 0.0:
		tvc_torque = Vector3(request.x, 0.0, request.z).limit_length(engine_lever * lateral_thrust_max)
		var fx := tvc_torque.z / engine_lever
		var fz := -tvc_torque.x / engine_lever
		var flat := sqrt(fx * fx + fz * fz)
		if flat > 0.000001:
			var angle := asin(clampf(flat / thrust_mag, 0.0, 1.0))
			# gimbal_pitch / gimbal_yaw are deflections in -1..1 of gimbal_range_deg.
			gimbal_pitch = (angle / maxf(range_rad, 0.000001)) * (fz / flat)
			gimbal_yaw = (angle / maxf(range_rad, 0.000001)) * (fx / flat)
		var axial := sqrt(maxf(0.0, thrust_mag * thrust_mag - flat * flat))
		apply_central_force(global_basis * Vector3(fx, axial, fz))
		apply_torque(global_basis * tvc_torque)

	var remaining := request - tvc_torque

	# --- Aerodynamic control surfaces ------------------------------------------------
	# Torque budget grows with dynamic pressure and is capped at aero_control_authority.
	var aero_limit := aero_control_authority * clampf(dynamic_pressure / maxf(aero_reference_pressure, 1.0), 0.0, 1.0)
	var aero_torque := remaining.limit_length(aero_limit)
	if aero_limit > 0.0:
		apply_torque(global_basis * aero_torque)
	remaining -= aero_torque

	# --- Reaction control system -----------------------------------------------------
	var rcs_fraction := remaining.length() / maxf(rcs_torque, 1.0)
	var rcs_torque_applied := remaining.limit_length(rcs_torque)
	apply_torque(global_basis * rcs_torque_applied)
	rcs_demand = rcs_fraction
	rcs_activity = clampf(rcs_fraction, 0.0, 1.0)
	if rcs_activity > 0.0:
		propellant_mass = maxf(0.0, propellant_mass - rcs_activity * rcs_fuel_rate * delta)
		mass = dry_mass + propellant_mass

func steer_towards(desired_up_world: Vector3, kp: float = 4.0, kd: float = 2.8) -> void:
	if propellant_mass <= 0.0 or recovery_result != "":
		requested_torque = Vector3.ZERO
		return
	var current_up := global_transform.basis.y.normalized()
	var cross := attitude_error(current_up, desired_up_world, global_basis.x)
	var desired_accel := cross * kp - angular_velocity * kd
	# Bounded attitude-rate demand; the allocator hands it to the actuators in _apply_actuators.
	var limit := 0.45 + 0.55 * AtmosphereScript.get_density(altitude_asl) / 1.225
	var accel_local := global_basis.transposed() * desired_accel.limit_length(limit)
	# Rotate with the solver tensor: transverse inertia for pitch/yaw, axial inertia for roll.
	# Using the transverse value on the roll axis over-gained roll by ~100x in earlier code.
	var transverse := _compute_transverse_inertia()
	var axial := 0.5 * mass * BODY_RADIUS * BODY_RADIUS
	requested_torque = Vector3(transverse * accel_local.x, axial * accel_local.y, transverse * accel_local.z)

static func attitude_error(current_up: Vector3, desired_up: Vector3, fallback_axis: Vector3) -> Vector3:
	if desired_up.length_squared() < 0.000001:
		return Vector3.ZERO
	var target := desired_up.normalized()
	var alignment := clampf(current_up.dot(target), -1.0, 1.0)
	if alignment < -0.9999:
		var axis := current_up.cross(fallback_axis).normalized()
		if axis.length_squared() < 0.5:
			axis = current_up.cross(Vector3.RIGHT if absf(current_up.x) < 0.9 else Vector3.UP).normalized()
		return axis * PI
	var error := Quaternion(current_up, target).normalized()
	# Preserve small-angle tuning while avoiding the cross-product singularity at pi.
	return error.get_axis() * error.get_angle() if error.get_angle() > 0.000001 else Vector3.ZERO

# Render-only: reads simulation state (throttle, fuel, rcs_activity), writes visuals.
# Uses cached references; is_instance_valid() tolerates a node freed with its parent.
func _update_visual_effects(_delta: float) -> void:
	if is_instance_valid(rcs_jets_particles):
		rcs_jets_particles.emitting = rcs_activity > 0.15 and recovery_result == ""
	if is_instance_valid(exhaust_core):
		exhaust_core.visible = current_throttle > 0.01 and propellant_mass > 0.0
		exhaust_core.scale.y = maxf(0.05, current_throttle)
		exhaust_core.position.y = -7.0 * exhaust_core.scale.y
	if is_instance_valid(plume_particles):
		plume_particles.emitting = (current_throttle > 0.01 and propellant_mass > 0.0)
		if plume_particles.emitting:
			var expansion := clampf(1.0 + (altitude_asl / 15000.0) * 1.5, 1.0, 2.5)
			plume_particles.scale = Vector3(expansion, current_throttle * 1.2, expansion)

	if is_instance_valid(engine_light):
		engine_light.visible = (current_throttle > 0.01 and propellant_mass > 0.0)
		if engine_light.visible:
			engine_light.light_energy = current_throttle * 5.0

func set_engine(ignite: bool, throttle_level: float = 1.0) -> void:
	if recovery_result != "": ignite = false
	engine_ignited = ignite
	target_throttle = clampf(throttle_level, 0.0, 1.0) if ignite else 0.0

func deploy_legs(deploy: bool) -> void:
	legs_deployed = deploy

func get_fuel_ratio() -> float:
	return propellant_mass / maxf(1.0, max_propellant)

func check_touchdown_conditions(max_vert_speed: float = 4.5, max_horiz_speed: float = 2.5, max_tilt_deg: float = 18.0) -> Dictionary:
	var tilt := rad_to_deg(global_transform.basis.y.angle_to(Vector3.UP))
	var safe_v := absf(vertical_speed) <= max_vert_speed
	var safe_h := horizontal_speed <= max_horiz_speed
	var safe_tilt := tilt <= max_tilt_deg
	var safe := safe_v and safe_h and safe_tilt

	return {
		"is_safe": safe,
		"vert_speed": vertical_speed,
		"horiz_speed": horizontal_speed,
		"tilt_deg": tilt,
		"safe_v": safe_v,
		"safe_h": safe_h,
		"safe_tilt": safe_tilt
	}

func _update_contact(delta: float) -> void:
	if freeze or recovery_result != "":
		return
	if global_position.y > 150.0:
		has_flown = true
	if not has_flown or vehicle_name == "Stack":
		return
	var bodies := get_colliding_bodies()
	if bodies.is_empty():
		contact_time = 0.0
		contact_body = null
		if global_position.y < 0.0:
			finish_recovery("OCEAN_IMPACT")
		return
	var body := bodies[0]
	if contact_body != body:
		contact_body = body
		impact_velocity = previous_velocity
		contact_time = 0.0
	if not body.has_method("get_deck_target_position"):
		finish_recovery("CRASH")
		return
	var deck: Vector3 = body.get_deck_target_position()
	var local := global_position - deck
	if body.assigned_vehicle_name != vehicle_name:
		finish_recovery("WRONG_PLATFORM")
		return
	if absf(impact_velocity.y) > 4.8 or Vector2(impact_velocity.x, impact_velocity.z).length() > 2.8:
		finish_recovery("HARD_LANDING" if impact_velocity.length() < 12.0 else "CRASH")
		return
	if absf(local.x) > body.deck_size.x * 0.5 - 5.0 or absf(local.z) > body.deck_size.y * 0.5 - 5.0:
		finish_recovery("PLATFORM_MISS")
		return
	if global_basis.y.dot(Vector3.UP) < cos(deg_to_rad(18.0)):
		finish_recovery("CRASH")
		return
	if not check_touchdown_conditions().is_safe or not legs_deployed:
		contact_time = 0.0
		return
	set_engine(false)
	current_throttle = 0.0
	contact_time += delta
	if contact_time >= 0.75:
		finish_recovery("SAFE_TOUCHDOWN")

func finish_recovery(result: String) -> void:
	if recovery_result != "":
		return
	recovery_result = result
	is_touchdown = result == "SAFE_TOUCHDOWN"
	touchdown_velocity = impact_velocity
	set_engine(false)
	current_throttle = 0.0
	recovery_details = {"result": result, "vert_speed": impact_velocity.y,
		"horiz_speed": Vector2(impact_velocity.x, impact_velocity.z).length(),
		"dist_from_center": Vector2(global_position.x - recovery_target.x, global_position.z - recovery_target.z).length(),
		"fuel_remaining": propellant_mass}
	if is_touchdown:
		# Secure the vehicle only after measured stable physical contact, without moving it.
		freeze = true
	if is_instance_valid(contact_body) and contact_body.has_signal("vehicle_touchdown"):
		contact_body.vehicle_touchdown.emit(vehicle_name, result, recovery_details)
