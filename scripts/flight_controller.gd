class_name FlightController
extends RigidBody3D

const AtmosphereScript = preload("res://scripts/atmosphere.gd")

# Identification & Mode
@export var vehicle_name: String = "Vehicle"
@export_enum("Earth","Mars","Sun") var central_body := "Earth"
@export var is_autopilot: bool = true
@export var is_manual_attitude_assist: bool = true # SAS stability assist

# Mass & Fuel
@export var dry_mass: float = 100000.0 # kg
@export var propellant_mass: float = 350000.0 # kg
@export var max_propellant: float = 350000.0 # kg
@export var landing_fuel_reserve: float = 35000.0 # kg
@export var isolated_upper_propellant := 500000.0
@export var booster_recovery_thrust := 18000000.0
@export var upper_stage_thrust := 13000000.0
@export var rover_payload_available := true
@export var plant_payload_available := true

# Propulsion
@export var max_thrust: float = 13000000.0 # Newtons
@export var min_throttle: float = 0.03 # Minimum throttle when ignited
@export var specific_impulse: float = 330.0 # seconds (sea level)
@export var gimbal_range_deg: float = 8.0 # Max engine gimbal angle
@export var gimbal_slew_deg := 45.0 # degrees per second
@export var throttle_response_rate: float = 2.5 # 1/s rate of change

# Aerodynamics
@export var drag_cross_section_frontal: float = 63.6 # m^2 (9m diameter cylinder)
@export var drag_cross_section_side: float = 450.0 # m^2 (broadside belly-flop)
@export var cd_frontal: float = 0.35 # Nose-first or tail-first drag coef
@export var cd_side: float = 1.30 # Broadside drag coef
@export var aero_control_authority: float = 450000.0 # Torque scale for grid fins / flaps

# RCS (Reaction Control System)
@export var rcs_torque: float = 450000.0 # Nm
@export var rcs_fuel_rate: float = 15.0 # kg/s
@export var manual_turn_rate: float = 0.3 # rad/s at full stick
@export var manual_angular_accel: float = 0.18 # rad/s², simplified attitude assist

# Landing Gear
@export var leg_extension_speed: float = 1.5 # 1/s
var legs_deployed: bool = false
var leg_extension: float = 0.0 # 0.0 (retracted) to 1.0 (fully deployed)

# Dynamic State
var engine_ignited: bool = false
var target_throttle: float = 0.0
var current_throttle: float = 0.0
var gimbal_pitch: float = 0.0 # Actual nozzle angle, radians
var gimbal_yaw: float = 0.0 # Actual nozzle angle, radians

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
var peak_dynamic_pressure: float = 0.0
var mach_number: float = 0.0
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
var requested_attitude_torque := Vector3.ZERO
var gimbal_force_local := Vector3.ZERO
var nozzle_direction := Vector3.UP
var surface_temperature := 290.0
var char_fraction := 0.0
var plasma_intensity := 0.0
var heat_flux := 0.0
var peak_altitude := 0.0
var peak_skin_temperature := 290.0
var surface_materials: Array[ShaderMaterial] = []
var engine_bells: Array[MeshInstance3D] = []
var engine_cluster: EngineCluster

func gravity_at(altitude: float) -> float: return CelestialBodies.gravity(central_body,altitude)
func density_at(altitude: float) -> float: return CelestialBodies.density(central_body,altitude)
func pressure_at(altitude: float) -> float: return CelestialBodies.pressure(central_body,altitude)
func sound_speed_at(altitude: float) -> float: return CelestialBodies.sound_speed(central_body,altitude)

func available_thrust() -> float:
	return max_thrust * engine_cluster.available_fraction() if engine_cluster else max_thrust

func fuel_inventory() -> Dictionary:
	# Both stages use methalox; the upper-stage tank is isolated before separation.
	var upper := minf(isolated_upper_propellant, propellant_mass) if vehicle_name == "Stack" else 0.0
	var own := propellant_mass - upper
	return {"methane": own / 4.6, "oxygen": own * 3.6 / 4.6,
		"upper_methane": upper / 4.6, "upper_oxygen": upper * 3.6 / 4.6}

func cool_in_vacuum(delta: float) -> void:
	# Backward Euler radiation is bounded for a multi-month coast, unlike explicit T^4 cooling.
	var coefficient := 0.8*5.670374e-8/12000.0*maxf(0,delta)
	var low := 290.0
	var high := maxf(low,surface_temperature)
	var rhs := high+coefficient*pow(290.0,4)
	for i in 45:
		var middle := (low+high)*0.5
		if middle+coefficient*pow(middle,4) > rhs: high = middle
		else: low = middle
	surface_temperature = (low+high)*0.5
	heat_flux = 0
	plasma_intensity = 0

func _update_thermal(delta: float) -> void:
	peak_altitude = maxf(peak_altitude, altitude_asl)
	# Sutton-Graves stagnation-point estimate, SI; radiative cooling + lumped skin capacity.
	heat_flux = 1.83e-4 * sqrt(density_at(altitude_asl) / 4.5) * pow(total_speed, 3.0)
	var radiated := 0.8 * 5.670374e-8 * (pow(surface_temperature, 4.0) - pow(290.0, 4.0))
	if delta > 0.1:
		var coefficient := 0.8*5.670374e-8/12000.0*delta
		var rhs := surface_temperature+heat_flux/12000.0*delta+coefficient*pow(290.0,4)
		var low := 200.0; var high := 4500.0
		for i in 45:
			var middle := (low+high)*0.5
			if middle+coefficient*pow(middle,4) > rhs: high = middle
			else: low = middle
		surface_temperature = (low+high)*0.5
	else:
		surface_temperature = clampf(surface_temperature + (heat_flux - radiated) / 12000.0 * delta, 200.0, 4500.0)
	peak_skin_temperature = maxf(peak_skin_temperature, surface_temperature)
	if vertical_speed < 0.0:
		char_fraction = clampf(char_fraction + maxf(0.0, surface_temperature - 700.0) * delta / 180000.0, 0.0, 1.0)
	var shock_temperature := minf(20000.0, 220.0 + total_speed * total_speed / 2010.0)
	plasma_intensity = smoothstep(3000.0, 9000.0, shock_temperature) * smoothstep(0.000001, 0.0001, density_at(altitude_asl)) if vertical_speed < 0 else 0.0

# Ground contact raycast
var ground_ray: RayCast3D = null

# Particles and visual references
var plume_particles: CPUParticles3D = null
var engine_light: OmniLight3D = null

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
	_setup_internal_sensors()
	_find_visual_components()
	engine_cluster = preload("res://scripts/engine_cluster.gd").new()
	engine_cluster.name = "EngineCluster"
	engine_cluster.configure(self)
	add_child(engine_cluster)
	preload("res://scripts/vehicle_visuals.gd").build(self)
	engine_cluster.build_visuals()

func _find_visual_components() -> void:
	plume_particles = get_node_or_null("Plume") as CPUParticles3D
	engine_light = get_node_or_null("EngineLight") as OmniLight3D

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
	_update_thermal(delta)
	previous_velocity = linear_velocity
	_update_fuel_and_mass(delta)
	_update_landing_gear(delta)
	_apply_physics_forces(delta)

func _process(delta: float) -> void:
	_update_visual_effects(delta)
	_update_leg_visuals()

func _update_telemetry(_delta: float) -> void:
	altitude_asl = global_position.y
	var velocity := Vector3.ZERO if freeze and is_touchdown else linear_velocity
	vertical_speed = velocity.y
	var horiz_vel := Vector2(velocity.x, velocity.z)
	horizontal_speed = horiz_vel.length()
	total_speed = velocity.length()

	if ground_ray:
		ground_ray.global_basis = Basis.IDENTITY
		ground_ray.global_position = global_position + Vector3.UP * 0.5
	# Ground / deck clearance
	if freeze and is_touchdown:
		ground_clearance = 0
	elif ground_ray and ground_ray.is_colliding():
		ground_clearance = maxf(0.0, global_position.y - ground_ray.get_collision_point().y)
	else:
		ground_clearance = maxf(0.0, altitude_asl - 2.0)

	dynamic_pressure = 0.5*density_at(altitude_asl)*total_speed*total_speed
	peak_dynamic_pressure = maxf(peak_dynamic_pressure, dynamic_pressure)
	mach_number = total_speed / sound_speed_at(altitude_asl)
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
	if current_throttle > 0.0 and propellant_mass > (isolated_upper_propellant if vehicle_name == "Stack" else 0.0):
		var thrust_newtons := available_thrust() * current_throttle
		var fuel_flow := thrust_newtons / (specific_impulse * 9.80665) # kg/s
		var burned := fuel_flow * delta
		propellant_mass = maxf(isolated_upper_propellant if vehicle_name == "Stack" else 0.0, propellant_mass - burned)
		if propellant_mass <= (isolated_upper_propellant if vehicle_name == "Stack" else 0.0):
			current_throttle = 0.0
			engine_ignited = false

	propellant_mass = maxf(isolated_upper_propellant if vehicle_name == "Stack" else 0.0, propellant_mass - rcs_demand * rcs_fuel_rate * delta)
	rcs_activity = rcs_demand
	rcs_demand = 0.0
	# Stack COM follows the fuel still owned by its booster tank.
	mass = dry_mass + propellant_mass
	if vehicle_name == "Stack":
		var upper_mass := 100000.0 + minf(isolated_upper_propellant, propellant_mass)
		center_of_mass.y = ((mass - upper_mass) * 30.0 + upper_mass * 90.0) / mass

func _update_landing_gear(delta: float) -> void:
	var target_ext := 1.0 if legs_deployed else 0.0
	leg_extension = move_toward(leg_extension, target_ext, leg_extension_speed * delta)

func _update_leg_visuals() -> void:
	var legs_node := get_node_or_null("Visuals/LandingLegs")
	if legs_node:
		legs_node.visible = leg_extension > 0.05
		legs_node.scale = Vector3(lerpf(0.55,1.0,leg_extension), 1.0, lerpf(0.55,1.0,leg_extension))

func _apply_physics_forces(_delta: float) -> void:
	# 1. Custom Altitude-dependent Gravity (applied at center of mass)
	var g := gravity_at(altitude_asl)
	var grav_force := Vector3.DOWN * (mass * g)
	apply_central_force(grav_force)

	# 2. Rocket Engine Thrust
	if current_throttle > 0.0 and propellant_mass > (isolated_upper_propellant if vehicle_name == "Stack" else 0.0):
		var thrust_magnitude := available_thrust() * current_throttle
		var lever := maxf(1.0, center_of_mass.y)
		var command_torque := requested_attitude_torque if is_autopilot else manual_control_torque()
		var local_torque := global_basis.transposed() * command_torque
		# r=(0,-lever,0): tau.x=-lever*F.z, tau.z=lever*F.x.
		var lateral := Vector3(local_torque.z / lever, 0, -local_torque.x / lever)
		var allowed_angle := gimbal_range_deg
		if is_autopilot:
			allowed_angle = minf(allowed_angle, lerpf(1.0, 8.0, smoothstep(20.0, 300.0, ground_clearance)))
		var movable_thrust := thrust_magnitude*engine_cluster.gimbal_fraction()
		lateral = lateral.limit_length(movable_thrust * sin(deg_to_rad(allowed_angle)))
		var movable_force := Vector3(lateral.x, sqrt(maxf(0.0, movable_thrust*movable_thrust-lateral.length_squared())), lateral.z)
		var desired_nozzle := movable_force.normalized() if movable_thrust > 1 else Vector3.UP
		var angle := nozzle_direction.angle_to(desired_nozzle)
		if angle > 0.000001:
			nozzle_direction = nozzle_direction.slerp(desired_nozzle, minf(1.0, deg_to_rad(gimbal_slew_deg) * _delta / angle)).normalized()
		gimbal_force_local = nozzle_direction * movable_thrust + Vector3.UP*(thrust_magnitude-movable_thrust)
		gimbal_pitch = atan2(nozzle_direction.z,nozzle_direction.y)
		gimbal_yaw = atan2(nozzle_direction.x,nozzle_direction.y)
		apply_central_force(global_basis * gimbal_force_local)
	else:
		gimbal_force_local = Vector3.ZERO
		gimbal_pitch = 0.0
		gimbal_yaw = 0.0
	# Preserve the existing bounded assist for roll and unpowered aerodynamic/RCS control.
	# Powered pitch/yaw torque already delivered by the engine is subtracted, never doubled.
	var engine_torque := global_basis * (Vector3(0, -center_of_mass.y, 0).cross(gimbal_force_local))
	apply_torque(engine_torque)
	# Include the moment from off-center engines in addition to the COM lever arm.
	if engine_cluster and gimbal_force_local.length_squared() > 0:
		apply_torque(global_basis * engine_cluster.off_axis_moment(available_thrust()*current_throttle, nozzle_direction))
	if is_autopilot:
		apply_torque(requested_attitude_torque - engine_torque)

	# 3. Aerodynamics (Drag and Crossflow)
	var rho := density_at(altitude_asl)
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

	# 4. Manual Flight Control (Active when Autopilot is OFF)
	if not is_autopilot and propellant_mass > 0.0 and recovery_result == "":
		var torque := manual_control_torque()
		var inverse_inertia := get_inverse_inertia_tensor()
		var residual := (torque - engine_torque).limit_length(rcs_torque)
		if inverse_inertia.determinant() > 0.0:
			# Same simplified, acceleration-bounded attitude assistance as autopilot.
			# Allocate engine torque first; assist supplies only the remaining demand.
			var accel := (inverse_inertia * (torque - engine_torque)).limit_length(manual_angular_accel)
			residual = inverse_inertia.inverse() * accel
			rcs_demand = accel.length() / maxf(manual_angular_accel, 0.000001)
		else:
			rcs_demand = residual.length() / maxf(rcs_torque, 1.0)
		apply_torque(residual)

func manual_control_torque() -> Vector3:
	var stick := Vector3(cmd_pitch, cmd_roll, cmd_yaw).limit_length(1.0)
	var local_rate := global_basis.transposed() * angular_velocity
	var accel := stick * manual_angular_accel
	if is_manual_attitude_assist:
		# Stick requests body-axis angular rates; release brakes rotation on every axis.
		accel = (stick * manual_turn_rate - local_rate) * 2.0
	var world_accel := global_basis * accel.limit_length(manual_angular_accel)
	var inverse_inertia := get_inverse_inertia_tensor()
	if inverse_inertia.determinant() > 0.0:
		return inverse_inertia.inverse() * world_accel
	return (global_basis * stick * rcs_torque).limit_length(maxf(0.0, rcs_torque))

func steer_towards(desired_up_world: Vector3, kp: float = 4.0, kd: float = 2.8) -> void:
	if propellant_mass <= 0.0 or recovery_result != "": return
	var current_up := global_transform.basis.y.normalized()
	var cross := attitude_error(current_up, desired_up_world, global_basis.x)
	var desired_accel := cross * kp - angular_velocity * kd
	# Bounded fictional RCS plus density-dependent aerodynamic authority.
	var limit := 0.45 + 0.55 * density_at(altitude_asl) / 1.225
	rcs_demand = minf(1.0, desired_accel.length() / limit) * (1.0 - 0.55 * density_at(altitude_asl) / 1.225)
	var inverse_inertia := get_inverse_inertia_tensor()
	if inverse_inertia.determinant() > 0.0:
		# Jolt's world-space tensor accounts for orientation, mass and unequal axial inertia.
		# A transverse rod scalar over-damps roll and becomes unstable at larger timesteps.
		requested_attitude_torque = inverse_inertia.inverse() * desired_accel.limit_length(limit)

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

func _update_visual_effects(_delta: float) -> void:
	for mat in surface_materials:
		mat.set_shader_parameter("char_fraction", char_fraction)
		mat.set_shader_parameter("skin_temperature", surface_temperature)
	for i in engine_bells.size():
		engine_bells[i].rotation = Vector3(gimbal_pitch, 0, -gimbal_yaw) if engine_cluster.is_gimbaled(i) else Vector3.ZERO
	var sheath: MeshInstance3D = get_node_or_null("PlasmaSheath")
	if sheath:
		sheath.visible = plasma_intensity > 0.01
		sheath.material_override.set_shader_parameter("intensity", plasma_intensity)
	var jets: CPUParticles3D = get_node_or_null("RCSJets")
	if jets: jets.emitting = rcs_activity > 0.15 and recovery_result == ""
	var core: MeshInstance3D = get_node_or_null("ExhaustCore")
	if core:
		core.visible = false # Replaced by GPU-instanced individual engine plumes.
		var expansion := clampf(sqrt(101325.0 / maxf(pressure_at(altitude_asl), 1500.0)), 1.0, 5.0)
		core.scale = Vector3(1, maxf(0.05, current_throttle) * (1.0 + expansion * 0.25), 1)
		(core.mesh as CylinderMesh).bottom_radius = 0.2 + (expansion - 1.0)
		core.rotation = Vector3(gimbal_pitch, 0, -gimbal_yaw)
		core.position = -nozzle_direction * 7.0 * core.scale.y
	if engine_cluster:
		var expansion := clampf(sqrt(101325.0 / maxf(pressure_at(altitude_asl), 1500.0)), 1.0, 5.0)
		engine_cluster.update_visuals(current_throttle if propellant_mass > 0.0 else 0.0, expansion, nozzle_direction)
	if plume_particles:
		plume_particles.emitting = false
		if plume_particles.emitting:
			plume_particles.direction = -gimbal_force_local.normalized() if gimbal_force_local.length() > 1 else Vector3.DOWN
			var expansion := clampf(1.0 + (altitude_asl / 15000.0) * 1.5, 1.0, 2.5)
			plume_particles.scale = Vector3(expansion, current_throttle * 1.2, expansion)

	if engine_light:
		engine_light.visible = (current_throttle > 0.01 and propellant_mass > 0.0 and available_thrust() > 0)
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
	if not check_touchdown_conditions().is_safe or not legs_deployed or leg_extension < 0.95:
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
	requested_attitude_torque = Vector3.ZERO
	rcs_demand = 0.0
	rcs_activity = 0.0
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
