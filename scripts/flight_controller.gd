class_name FlightController
extends RigidBody3D

const AtmosphereScript = preload("res://scripts/atmosphere.gd")
const CloudDBScript = preload("res://scripts/cloud_db.gd")
const CloudDensityScript = preload("res://scripts/cloud_density.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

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
# Baseline defaults describe the Stock Stack (70 m booster + 50 m ship), Booster
# and Ship scenes. GameManager/staging overwrite them from the selected
# RocketDesign before the node enters the tree.
const BODY_RADIUS := 4.5 # m, common tank radius
const DEFAULT_BOOSTER_HEIGHT := 70.0
const DEFAULT_SHIP_HEIGHT := 50.0
const DEFAULT_STACK_HEIGHT := 120.0
# Propellant tank spans as fractions of stage height (baseline: 2..68 of 70, 1..33 of 50).
const TANK_FRACTIONS_BOOSTER := Vector2(2.0 / 70.0, 68.0 / 70.0)
const TANK_FRACTIONS_SHIP := Vector2(1.0 / 50.0, 33.0 / 50.0)
var geometry_booster_height: float = DEFAULT_BOOSTER_HEIGHT
var geometry_ship_height: float = DEFAULT_SHIP_HEIGHT
var geometry_ship_dry_mass: float = 100000.0 # kg, upper-stage dry mass inside the stack
var geometry_ship_tank_max: float = 300000.0 # kg, protected upper-stage propellant
var geometry_booster_tank_max: float = 850000.0 # kg, booster tank capacity inside the stack
# Propulsion
@export var max_thrust: float = 13000000.0 # Newtons
@export var min_throttle: float = 0.03 # Minimum throttle when ignited
@export var specific_impulse: float = 330.0 # seconds (sea level)
@export var specific_impulse_sl: float = 0.0 # sea-level Isp when it differs from vacuum
@export var specific_impulse_vac: float = 0.0 # vacuum Isp when it differs from sea level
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
# R16c cloud drag gate: flight-sim physics only; planning never reads this flag.
@export var cloud_drag_enabled: bool = true

# RCS (Reaction Control System)
@export var rcs_torque: float = 10000000.0 # Nm, bounded RCS torque budget
@export var rcs_translation_accel: float = 0.50 # m/s^2, bounded RCS translation budget
# 0.50 m/s^2 cancels the 0.2 m/s docking capture speed in 0.4 s. Full one-axis
# demand costs one full RCS fuel share (15 kg/s), like full rotation demand.
@export var rcs_fuel_rate: float = 15.0 # kg/s at full RCS demand
@export var rcs_fine_scale: float = 0.20 # fine mode: 20% of manual demand on both paths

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
# Manual translation command in the body frame: +X right, +Y nose, +Z dorsal.
var cmd_translation := Vector3.ZERO
var rcs_translation_mode: bool = false
var rcs_fine_mode: bool = false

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
# Measured outputs of the last allocator step (body frame).
var rcs_torque_applied := Vector3.ZERO
var rcs_translation_applied := Vector3.ZERO
var rcs_rotation_share: float = 0.0
var rcs_translation_share: float = 0.0
var rcs_fuel_used_step: float = 0.0
var rcs_authority_scale: float = 1.0
var cloud_drag_active: bool = false
var cloud_drag_density: float = 0.0
var cloud_drag_deck_id: String = ""
var cloud_sim_time: float = 0.0

# Ground contact raycast
var ground_ray: RayCast3D = null

# Plume and visual references (cached once after vehicle_visuals.build())
var plume_high_detail: bool = false
var engine_light: OmniLight3D = null
var exhaust_core: MeshInstance3D = null
var plume_inner: MeshInstance3D = null
var shock_diamonds: MeshInstance3D = null
var rcs_jets_particles: CPUParticles3D = null
var legs_visual: Node3D = null
var gimbal_bell_pivots: Array[Node3D] = []
# Shared lights flag (GameManager toggle_lights) and selected design visuals.
var lights_enabled: bool = true
var design_livery_id: String = "stainless"
var design_nose_id: String = "starship_nose"
var design_fins_id: String = "grid_fins"
var design_booster_engine_id: String = "raptor_cluster"
var design_ship_engine_id: String = "vector_3"
var design_ref = null

# Round 6 visual state (render-only; never read by physics/guidance).
var visual_tier: int = 2
var plume_tessellation: int = 24
var engine_spec = null
var engine_sockets: Array = []
var engine_pivots: Array = []
var engine_lights: Array = []
var cluster_plume: MeshInstance3D = null
var low_multimesh: MultiMeshInstance3D = null
var plasma_shell: MeshInstance3D = null
var reentry_trail: GPUParticles3D = null
var reentry_ribbon: MeshInstance3D = null
var landing_dust: Node3D = null
var dust_fan: MeshInstance3D = null
var dust_ring: MeshInstance3D = null
var dust_particles: GPUParticles3D = null
var dust_decal: MeshInstance3D = null
var ground_light: OmniLight3D = null
var staging_vent: GPUParticles3D = null
var maxq_collar: MeshInstance3D = null
var maxq_puffs: GPUParticles3D = null
var hull_materials: Array = []
var flap_nodes: Array = []
var flap_materials: Array = []
var soot_level: float = 0.0
var heat_level: float = 0.0
var tile_glow: float = 0.0
var entry_heat: float = 0.0
var entry_heat_override: float = 0.0
var entry_burn_timer: float = 0.0
var entry_burn_done: bool = false
var entry_burn_active: bool = false
var maxq_active: bool = false
var maxq_timer: float = 0.0
var staging_vent_timer: float = 0.0
var startup_timer: float = 0.0
var green_flash_timer: float = 0.0
var visual_time: float = 0.0
var visual_ignition_hold: float = 0.0
var touchdown_compress: float = 0.0
var _visual_engine_was_on: bool = false
var _visual_base_y: float = 0.0
var refuel_count: int = 0

## Apply the selected RocketDesign's livery, nose and fins to the 3D visuals.
## Call before add_child() so _ready() builds the visuals with the design.
## QA M5: pass the RocketDesign object as the optional fourth argument so
## VehicleVisuals.build() receives livery_id, nose_id and fins_id directly.
func configure_visual_design(livery_id: String, nose_id: String, fins_id: String, design = null) -> void:
	design_livery_id = livery_id if livery_id != "" else "stainless"
	design_nose_id = nose_id if nose_id != "" else "starship_nose"
	design_fins_id = fins_id if fins_id != "" else "grid_fins"
	if design != null:
		design_ref = design
		var be = design.get("booster_engine_id")
		var se = design.get("ship_engine_id")
		if be != null and str(be) != "":
			design_booster_engine_id = str(be)
		if se != null and str(se) != "":
			design_ship_engine_id = str(se)

func configure_rocket_design(design) -> void:
	if design == null:
		return
	configure_visual_design(str(design.get("livery_id")), str(design.get("nose_id")), str(design.get("fins_id")), design)

func _ready() -> void:
	assert(CloudDBScript.cloud_drag_k_allowed(CloudDBScript.CLOUD_DRAG_K), "cloud drag k exceeds the 15 m/s deck dv limit")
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
	_apply_geometry_scaling()
	_setup_internal_sensors()
	preload("res://scripts/vehicle_visuals.gd").build(self, design_ref)
	# Resolve plume/core/jet/light/leg nodes after build() has created its meshes.
	_find_visual_components()

func _find_visual_components() -> void:
	engine_spec = get_meta("engine_spec", null)
	engine_sockets = get_meta("engine_sockets", [])
	engine_pivots = get_meta("engine_pivots", [])
	engine_lights = get_meta("engine_lights", [])
	engine_light = engine_lights[0] as OmniLight3D if engine_lights.size() > 0 else get_node_or_null("EngineLight") as OmniLight3D
	exhaust_core = get_meta("cluster_plume", null) as MeshInstance3D
	if exhaust_core == null:
		exhaust_core = get_node_or_null("ExhaustCore") as MeshInstance3D
	cluster_plume = exhaust_core
	plume_inner = get_meta("plume_inner", null) as MeshInstance3D
	if plume_inner == null:
		plume_inner = get_node_or_null("PlumeInner") as MeshInstance3D
	shock_diamonds = get_meta("shock_diamonds", null) as MeshInstance3D
	if shock_diamonds == null:
		shock_diamonds = get_node_or_null("ShockDiamonds") as MeshInstance3D
	low_multimesh = get_meta("low_multimesh", null) as MultiMeshInstance3D
	plasma_shell = get_meta("plasma_shell", null) as MeshInstance3D
	reentry_trail = get_meta("reentry_trail", null) as GPUParticles3D
	reentry_ribbon = get_meta("reentry_ribbon", null) as MeshInstance3D
	landing_dust = get_meta("landing_dust", null) as Node3D
	dust_fan = get_meta("dust_fan", null) as MeshInstance3D
	dust_ring = get_meta("dust_ring", null) as MeshInstance3D
	dust_particles = get_meta("dust_particles", null) as GPUParticles3D
	dust_decal = get_meta("dust_decal", null) as MeshInstance3D
	ground_light = get_meta("ground_light", null) as OmniLight3D
	staging_vent = get_meta("staging_vent", null) as GPUParticles3D
	maxq_collar = get_meta("maxq_collar", null) as MeshInstance3D
	maxq_puffs = get_meta("maxq_puffs", null) as GPUParticles3D
	hull_materials = get_meta("hull_materials", [])
	flap_nodes = get_meta("flap_nodes", [])
	flap_materials = get_meta("flap_materials", [])
	rcs_jets_particles = get_node_or_null("RCSJets") as CPUParticles3D
	if plume_inner != null:
		plume_inner.visible = false
	if shock_diamonds != null:
		shock_diamonds.visible = false
	legs_visual = get_node_or_null("LandingLegs") as Node3D
	if legs_visual == null:
		legs_visual = get_node_or_null("Visuals/LandingLegs") as Node3D
	gimbal_bell_pivots.clear()
	for p in engine_pivots:
		if p is Node3D:
			gimbal_bell_pivots.append(p as Node3D)
	if gimbal_bell_pivots.is_empty():
		var visuals := get_node_or_null("Visuals") as Node3D
		if visuals:
			for node in visuals.find_children("GimbalPivot_*", "Node3D", true, false):
				if node is Node3D:
					gimbal_bell_pivots.append(node as Node3D)
	var visuals_root := get_node_or_null("Visuals") as Node3D
	_visual_base_y = visuals_root.position.y if visuals_root != null else 0.0

func _setup_internal_sensors() -> void:
	if not ground_ray:
		ground_ray = RayCast3D.new()
		ground_ray.name = "GroundRay"
		ground_ray.target_position = Vector3(0, -50000.0, 0)
		ground_ray.collision_mask = 1 # Ground and platforms
		add_child(ground_ray)

func _physics_process(delta: float) -> void:
	var _pf_t0 := PerfFlightCounters.start()
	cloud_sim_time += delta
	_update_contact(delta)
	_update_telemetry(delta)
	previous_velocity = linear_velocity
	_update_fuel_and_mass(delta)
	_update_landing_gear(delta)
	_apply_physics_forces(delta)
	PerfFlightCounters.add_usec("flight_sim", _pf_t0)

func _process(delta: float) -> void:
	_update_visual_effects(delta)
	_update_leg_visuals(delta)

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
		var isp_eff: float = specific_impulse
		if specific_impulse_sl > 0.0 and specific_impulse_vac > 0.0:
			var pressure_frac: float = clampf(AtmosphereScript.get_density(altitude_asl) / 1.225, 0.0, 1.0)
			isp_eff = lerpf(specific_impulse_vac, specific_impulse_sl, pressure_frac)
		var fuel_flow := thrust_newtons / (isp_eff * 9.80665) # kg/s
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
		var upper_mass := geometry_ship_dry_mass + minf(geometry_ship_tank_max, propellant_mass)
		# Baseline 30 m / 90 m centres scale with the design stage heights.
		var booster_com := geometry_booster_height * (30.0 / DEFAULT_BOOSTER_HEIGHT)
		var ship_com := geometry_booster_height + geometry_ship_height * (20.0 / DEFAULT_SHIP_HEIGHT)
		center_of_mass.y = ((mass - upper_mass) * booster_com + upper_mass * ship_com) / mass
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
func _booster_dry_span() -> Vector2:
	return Vector2(0.0, geometry_booster_height)


func _booster_tank_span() -> Vector2:
	return Vector2(geometry_booster_height * TANK_FRACTIONS_BOOSTER.x, geometry_booster_height * TANK_FRACTIONS_BOOSTER.y)


func _ship_dry_span() -> Vector2:
	return Vector2(0.0, geometry_ship_height)


func _ship_tank_span() -> Vector2:
	return Vector2(geometry_ship_height * TANK_FRACTIONS_SHIP.x, geometry_ship_height * TANK_FRACTIONS_SHIP.y)


func _compute_transverse_inertia() -> float:
	var reference_y := center_of_mass.y
	var segments: Array = []
	match vehicle_name:
		"Stack":
			# Booster tank feeds ascent; upper-stage propellant is protected until it drains.
			var ship_prop := minf(geometry_ship_tank_max, propellant_mass)
			var booster_prop := maxf(0.0, propellant_mass - geometry_ship_tank_max)
			var ship_shift := Vector2(geometry_booster_height, geometry_booster_height)
			_add_segment(segments, dry_mass - geometry_ship_dry_mass, _booster_dry_span(), reference_y)
			_add_segment(segments, geometry_ship_dry_mass, _ship_dry_span() + ship_shift, reference_y)
			_add_propellant_column(segments, booster_prop, geometry_booster_tank_max, _booster_tank_span(), reference_y)
			_add_propellant_column(segments, ship_prop, geometry_ship_tank_max, _ship_tank_span() + ship_shift, reference_y)
		"Booster":
			_add_segment(segments, dry_mass, _booster_dry_span(), reference_y)
			_add_propellant_column(segments, propellant_mass, max_propellant, _booster_tank_span(), reference_y)
		_:
			_add_segment(segments, dry_mass, _ship_dry_span(), reference_y)
			_add_propellant_column(segments, propellant_mass, max_propellant, _ship_tank_span(), reference_y)
	var total := 0.0
	for contribution in segments:
		total += float(contribution)
	return total


## Apply the selected RocketDesign's stage heights, upper-stage dry mass and tank
## capacities to the mass/inertia model. Baseline defaults stay exact; call before
## add_child() so _ready() also scales the collision cylinder and visuals. Safe to
## call again at runtime (no-op for the baseline dimensions).
func configure_mass_model(booster_height: float = DEFAULT_BOOSTER_HEIGHT, ship_height: float = DEFAULT_SHIP_HEIGHT,
		ship_dry_mass: float = 100000.0, ship_tank_max: float = 300000.0, booster_tank_max: float = 850000.0) -> void:
	geometry_booster_height = maxf(1.0, booster_height)
	geometry_ship_height = maxf(1.0, ship_height)
	geometry_ship_dry_mass = maxf(0.0, ship_dry_mass)
	geometry_ship_tank_max = maxf(0.0, ship_tank_max)
	geometry_booster_tank_max = maxf(1.0, booster_tank_max)
	if is_inside_tree():
		_update_mass_properties()


# Scale the collision cylinder and visual body for non-baseline stage heights while
# keeping the rocket base at local y=0. Booster and Ship sections are scaled and
# positioned independently so the visual join matches the geometry booster height.
func _apply_geometry_scaling() -> void:
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	var visuals := get_node_or_null("Visuals") as Node3D
	if vehicle_name == "Stack":
		var bh := geometry_booster_height
		var sh := geometry_ship_height
		var height := bh + sh
		if absf(height - DEFAULT_STACK_HEIGHT) >= 0.01 and height > 0.0:
			if shape_node and shape_node.shape is CylinderShape3D:
				# Duplicate so separate instances never share one mutable shape resource.
				var cylinder := shape_node.shape.duplicate() as CylinderShape3D
				cylinder.height = height
				shape_node.shape = cylinder
				shape_node.position.y = height * 0.5
		if visuals:
			var booster_section := visuals.get_node_or_null("BoosterSection") as Node3D
			var ship_section := visuals.get_node_or_null("ShipSection") as Node3D
			if booster_section:
				booster_section.scale.y = bh / DEFAULT_BOOSTER_HEIGHT
				booster_section.position.y = bh * 0.5
			if ship_section:
				ship_section.scale.y = sh / DEFAULT_SHIP_HEIGHT
				ship_section.position.y = bh + sh * 0.5
		return
	var default_height := DEFAULT_BOOSTER_HEIGHT if vehicle_name == "Booster" else DEFAULT_SHIP_HEIGHT
	var height := geometry_booster_height if vehicle_name == "Booster" else geometry_ship_height
	if absf(height - default_height) < 0.01 or height <= 0.0:
		return
	var scale_y := height / default_height
	if shape_node and shape_node.shape is CylinderShape3D:
		var cylinder := shape_node.shape.duplicate() as CylinderShape3D
		cylinder.height = height
		shape_node.shape = cylinder
		shape_node.position.y = height * 0.5
	if visuals:
		visuals.scale.y = scale_y
		visuals.position.y = height * 0.5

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
	# Round 6: 2.8 s deploy (0.25 s latch, 2.05 s swing 2->34 deg, 0.5 s lock
	# 36->35 deg + bounce) and 1.5 s retract. Never scale from zero.
	if legs_deployed:
		leg_extension = move_toward(leg_extension, 1.0, delta / 2.8)
	else:
		leg_extension = move_toward(leg_extension, 0.0, delta / 1.5)

# Render-only: reads physical leg_extension, writes visual node state. Never called from physics.
func _update_leg_visuals(delta: float = 0.0) -> void:
	if not is_instance_valid(legs_visual):
		return
	legs_visual.visible = true
	legs_visual.scale = Vector3.ONE
	var ext := clampf(leg_extension, 0.0, 1.0)
	var t := ext * 2.8
	var swing_deg := 2.0
	var bounce := 0.0
	if t >= 2.3:
		var u := clampf((t - 2.3) / 0.5, 0.0, 1.0)
		swing_deg = lerpf(36.0, 35.0, u) + sin(u * PI) * 1.5
		bounce = sin(u * PI) * 0.02
	elif t > 0.25:
		swing_deg = lerpf(2.0, 34.0, (t - 0.25) / 2.05)
	var foot_r := lerpf(4.8, 7.5, clampf((swing_deg - 2.0) / 33.0, 0.0, 1.0))
	var latch_visible := t < 0.25
	for pivot in legs_visual.get_children():
		if not (pivot is Node3D):
			continue
		var p := pivot as Node3D
		var foot := p.get_node_or_null("Foot") as MeshInstance3D
		if foot != null:
			foot.position = Vector3(foot_r, 0.15 + bounce, 0.0)
		var dx := foot_r - 4.6
		var dy := 0.15 - 1.8
		var strut := p.get_node_or_null("Strut") as MeshInstance3D
		if strut != null:
			strut.position = Vector3(4.6 + dx * 0.5, 1.8 + dy * 0.5, 0.0)
			strut.rotation.z = -atan2(dx, -dy)
		var piston := p.get_node_or_null("Piston") as MeshInstance3D
		if piston != null:
			piston.position = Vector3(4.6 + dx * 0.35, 1.8 + dy * 0.35, 0.0)
			piston.rotation.z = -atan2(dx, -dy)
		for latch_name in ["Latch1", "Latch2"]:
			var latch := p.get_node_or_null(latch_name) as MeshInstance3D
			if latch != null:
				latch.visible = latch_visible
	touchdown_compress = move_toward(touchdown_compress, 0.0, delta * 0.16)
	var visuals := get_node_or_null("Visuals") as Node3D
	if visuals != null:
		visuals.position.y = _visual_base_y - touchdown_compress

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

	# 4. Cloud deck drag (R16c): flight-sim only, gated by planet, deck band and
	# 0.01 surface-density floor. Magnitude is k * 9.81 * density * mass, opposite velocity.
	var cloud_force := cloud_drag_force_at(AtmosphereScript.active_planet_id, global_position, linear_velocity, cloud_sim_time)
	if cloud_force != Vector3.ZERO:
		apply_central_force(cloud_force)

func cloud_drag_force_at(planet_id: String, position: Vector3, velocity: Vector3, sim_time: float) -> Vector3:
	cloud_drag_active = false
	cloud_drag_density = 0.0
	cloud_drag_deck_id = ""
	if not cloud_drag_enabled:
		return Vector3.ZERO
	if not PlanetCatalogScript.has_planet(planet_id):
		return Vector3.ZERO
	var planet := PlanetCatalogScript.get_planet(planet_id)
	if not CloudDBScript.cloud_drag_environment_ok(planet, position.y):
		return Vector3.ZERO
	var speed := velocity.length()
	if speed <= 0.5:
		return Vector3.ZERO
	# Tier only changes render/audio fields; density and deck_id are tier-independent.
	var sample := CloudDensityScript.sample(planet_id, position, sim_time, speed, QualityTier.Tier.HIGH)
	cloud_drag_density = float(sample.get("density", 0.0))
	cloud_drag_deck_id = str(sample.get("deck_id", ""))
	if cloud_drag_deck_id == "" or cloud_drag_density <= 0.0:
		return Vector3.ZERO
	cloud_drag_active = true
	var accel := CloudDBScript.CLOUD_DRAG_K * CloudDBScript.CLOUD_DRAG_G_FACTOR * cloud_drag_density
	return -velocity / speed * (mass * accel)

# Body-frame translation demand in m/s^2. Autopilot never asks for manual translation.
func _control_translation_request() -> Vector3:
	if is_autopilot or propellant_mass <= 0.0:
		return Vector3.ZERO
	var scale := rcs_fine_scale if rcs_fine_mode else 1.0
	return cmd_translation.limit_length(1.0) * rcs_translation_accel * scale

# Body-frame torque request: guidance request when autopilot is on, stick command when off.
func _control_torque_request() -> Vector3:
	if is_autopilot:
		return requested_torque
	if propellant_mass <= 0.0:
		return Vector3.ZERO
	var fine := rcs_fine_scale if rcs_fine_mode else 1.0
	var request := Vector3(cmd_pitch, cmd_roll * 0.5, cmd_yaw) * rcs_torque * fine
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
	# Keep the idle rotation-only path cheap: do not build a translation request
	# or touch the allocator's new outputs when no manual translation is asked.
	var translation_request := Vector3.ZERO
	if not is_autopilot and propellant_mass > 0.0 and not cmd_translation.is_zero_approx():
		translation_request = _control_translation_request()
	requested_torque = Vector3.ZERO
	rcs_torque_applied = Vector3.ZERO
	rcs_translation_applied = Vector3.ZERO
	rcs_rotation_share = 0.0
	rcs_translation_share = 0.0
	rcs_fuel_used_step = 0.0
	rcs_authority_scale = 1.0
	# Idle path: no torque, no translation and no engine thrust. Old allocator
	# produced all zero outputs here; return before the budget math.
	if request.length_squared() == 0.0 and translation_request.length_squared() == 0.0 and not (current_throttle > 0.0 and propellant_mass > 0.0):
		gimbal_pitch = 0.0
		gimbal_yaw = 0.0
		rcs_demand = 0.0
		rcs_activity = 0.0
		return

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
	# Rotation and translation use separate budgets and separate actuators. The force
	# acts at the centre of mass, so a push adds no torque; a torque adds no force.
	var rcs_torque_desired := remaining.limit_length(rcs_torque)
	var rcs_translation_desired := translation_request.limit_length(rcs_translation_accel)
	var rot_share := rcs_torque_desired.length() / maxf(rcs_torque, 1.0)
	var trans_share := rcs_translation_desired.length() / maxf(rcs_translation_accel, 0.0001)
	var total_share := rot_share + trans_share
	# Fuel gates delivery before it is applied. A last step with little fuel delivers
	# the matching part of the impulse, not a full step.
	if total_share > 0.0 and propellant_mass > 0.0 and delta > 0.0:
		var available_share := propellant_mass / maxf(rcs_fuel_rate * delta, 0.000001)
		if available_share < total_share:
			rcs_authority_scale = clampf(available_share / total_share, 0.0, 1.0)
	elif total_share > 0.0:
		rcs_authority_scale = 0.0
	rcs_torque_applied = rcs_torque_desired * rcs_authority_scale
	rcs_translation_applied = rcs_translation_desired * rcs_authority_scale
	rcs_rotation_share = rot_share * rcs_authority_scale
	rcs_translation_share = trans_share * rcs_authority_scale
	rcs_demand = rcs_rotation_share + rcs_translation_share
	rcs_activity = clampf(rcs_demand, 0.0, 1.0)
	if rcs_torque_applied.length_squared() > 0.0:
		apply_torque(global_basis * rcs_torque_applied)
	if rcs_translation_applied.length_squared() > 0.0:
		apply_central_force(global_basis * (rcs_translation_applied * mass))
	if rcs_demand > 0.0 and propellant_mass > 0.0:
		rcs_fuel_used_step = minf(propellant_mass, rcs_demand * rcs_fuel_rate * delta)
		propellant_mass = maxf(0.0, propellant_mass - rcs_fuel_used_step)
		mass = dry_mass + propellant_mass

## Round 43: one manual docking translation step using the same command budget,
## fuel gate and propellant meter as the physics RCS allocator. Returns the
## body-frame delta-v in m/s delivered this step. The live orbital ship is
## frozen in 3D, so the docking session applies this real RCS output.
func manual_docking_rcs_step(delta: float) -> Vector3:
	if is_autopilot or propellant_mass <= 0.0 or delta <= 0.0 or cmd_translation.is_zero_approx():
		rcs_translation_applied = Vector3.ZERO
		rcs_translation_share = 0.0
		rcs_fuel_used_step = 0.0
		return Vector3.ZERO
	var desired := _control_translation_request().limit_length(rcs_translation_accel)
	var trans_share := desired.length() / maxf(rcs_translation_accel, 0.0001)
	var available_share := propellant_mass / maxf(rcs_fuel_rate * delta, 0.000001)
	var scale := clampf(available_share / maxf(trans_share, 0.000001), 0.0, 1.0)
	rcs_translation_applied = desired * scale
	rcs_translation_share = trans_share * scale
	rcs_fuel_used_step = minf(propellant_mass, rcs_translation_share * rcs_fuel_rate * delta)
	propellant_mass = maxf(0.0, propellant_mass - rcs_fuel_used_step)
	mass = dry_mass + propellant_mass
	return rcs_translation_applied * delta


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
func _update_visual_effects(delta: float) -> void:
	if is_instance_valid(rcs_jets_particles):
		rcs_jets_particles.emitting = rcs_activity > 0.15 and recovery_result == ""
	preload("res://scripts/vehicle_visuals.gd").update_visuals(self, delta)
	entry_burn_active = entry_burn_timer > 0.0

## QualityTier calls this: High shows the inner cone and shock diamonds.
func set_high_detail_plume(enabled: bool) -> void:
	plume_high_detail = enabled
	_update_visual_effects(0.0)

## Round 6 tier switch: Low 12-seg/MultiMesh/no lights, Balanced 16-seg/core+cluster,
## High 24-seg/ribs/torus/afterburn/trail/sparks/smoke.
func set_visual_tier(tier: int) -> void:
	visual_tier = clampi(tier, 0, 2)
	plume_high_detail = visual_tier == 2
	preload("res://scripts/vehicle_visuals.gd").apply_tier(self, visual_tier)

func set_plume_tessellation(segments: int) -> void:
	plume_tessellation = segments
	preload("res://scripts/vehicle_visuals.gd").set_plume_tessellation(self, segments)

func trigger_maxq() -> void:
	maxq_active = true
	maxq_timer = 0.0
	_update_visual_effects(0.0)

func trigger_entry_burn(duration: float = 10.0) -> void:
	entry_burn_timer = maxf(0.1, duration)
	entry_burn_done = true
	_update_visual_effects(0.0)

func trigger_staging_vent() -> void:
	staging_vent_timer = 1.5
	_update_visual_effects(0.0)

func set_reentry_heat_override(heat: float) -> void:
	entry_heat_override = clampf(heat, 0.0, 1.0)
	_update_visual_effects(0.0)

func reset_soot() -> void:
	soot_level = 0.0
	for hm in hull_materials:
		var sm := hm as ShaderMaterial
		if sm != null:
			sm.set_shader_parameter("soot", 0.0)
	_update_visual_effects(0.0)

## Refuel resets soot and refills propellant (visual soot reset on refuel).
func refuel() -> void:
	propellant_mass = max_propellant
	mass = dry_mass + propellant_mass
	refuel_count += 1
	reset_soot()

func trigger_touchdown_fx() -> void:
	touchdown_compress = 0.08
	_update_visual_effects(0.0)

func set_engine(ignite: bool, throttle_level: float = 1.0) -> void:
	if recovery_result != "": ignite = false
	engine_ignited = ignite
	target_throttle = clampf(throttle_level, 0.0, 1.0) if ignite else 0.0

func deploy_legs(deploy: bool) -> void:
	# Edge detection: guidance calls deploy_legs(h < 150.0) every physics frame, so
	# legs.deploy fires once on the false -> true edge, at the start of leg extension.
	if deploy and not legs_deployed:
		legs_deployed = true
		var audio = AudioManager.instance
		if audio != null:
			audio.play_event("legs.deploy")
	else:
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
		touchdown_compress = 0.08
	if is_instance_valid(contact_body) and contact_body.has_signal("vehicle_touchdown"):
		contact_body.vehicle_touchdown.emit(vehicle_name, result, recovery_details)
