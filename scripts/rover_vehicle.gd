class_name RoverVehicle
extends RigidBody3D
## Six metered wheel contacts with suspension and bounded motor/side forces in Jolt.
const PAYLOAD_MASS := 1000.0
var central_body := "Mars"
var throttle_input := 0.0
var steering_input := 0.0
var parked := false
var warp_locked := false
var brake_timer := 0.0
var battery := 80000000.0
var panels_deployed := false
var assembly := 0.0
var wheel_travel := 0.0
var contacts: Array[RayCast3D] = []
var wheels: Array[Node3D] = []
var arms: Array[MeshInstance3D] = []
var panels: Array[Node3D] = []
var panel_extension := 0.0
var solar_watts := 0.0
var contact_count := 0
var drive_force := 0.0
var support_force := 0.0
func _ready() -> void:
	mass = PAYLOAD_MASS
	gravity_scale = 0
	collision_layer = 4; collision_mask = 7
	linear_damp_mode = DAMP_MODE_REPLACE; linear_damp = 0
	angular_damp_mode = DAMP_MODE_REPLACE; angular_damp = 0.1
	freeze = true
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new(); shape.size = Vector3(2.2,0.6,3.2)
	collider.shape = shape; collider.position.y = 0.9; add_child(collider)
	_box(self,Vector3(2.2,0.6,3.2),Vector3(0,0.9,0),Color(0.74,0.73,0.64))
	_box(self,Vector3(1.4,0.7,1.2),Vector3(0,1.5,-0.4),Color(0.88,0.88,0.82))
	_box(self,Vector3(0.12,1.3,0.12),Vector3(0,2.1,0.8),Color(0.3,0.32,0.34))
	_box(self,Vector3(0.55,0.3,0.25),Vector3(0,2.8,0.8),Color(0.12,0.15,0.18))
	for side in [-1,1]:
		for z in [-1.2,0.0,1.2]:
			var ray := RayCast3D.new(); ray.position = Vector3(side*1.35,1,z)
			ray.target_position = Vector3(0,-1.15,0); ray.collision_mask = 3; ray.add_exception(self)
			add_child(ray); contacts.append(ray)
			var pivot := Node3D.new(); pivot.position = Vector3(side*1.35,0.45,z); add_child(pivot); wheels.append(pivot)
			var wheel := MeshInstance3D.new(); var tire := CylinderMesh.new()
			tire.top_radius = 0.43; tire.bottom_radius = 0.43; tire.height = 0.3; tire.radial_segments = 16
			wheel.mesh = tire; wheel.rotation.z = PI/2; wheel.material_override = _material(Color(0.1,0.11,0.12)); pivot.add_child(wheel)
			arms.append(_box(self,Vector3(0.9,0.12,0.12),Vector3(side,0.7,z),Color(0.42,0.43,0.41)))
		var hinge := Node3D.new(); hinge.position = Vector3(side*1.05,1.3,-0.45); add_child(hinge); panels.append(hinge)
		_box(hinge,Vector3(1.7,0.035,2.1),Vector3(side*0.85,0,0),Color(0.045,0.11,0.24))
		for stripe in 9: _box(hinge,Vector3(0.015,0.04,2.1),Vector3(side*(0.1+stripe*0.18),0,0),Color(0.2,0.32,0.47))
func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new(); material.albedo_color = color; material.roughness = 0.7
	return material
func _box(parent: Node3D, size: Vector3, offset: Vector3, color: Color) -> MeshInstance3D:
	var visual := MeshInstance3D.new(); var mesh := BoxMesh.new(); mesh.size = size
	visual.mesh = mesh; visual.position = offset; visual.material_override = _material(color); parent.add_child(visual)
	return visual
func _physics_process(dt: float) -> void:
	if absf(throttle_input)+absf(steering_input) > 0.001 and not warp_locked:
		parked = false; freeze = false; sleeping = false; brake_timer = 0
	if parked or warp_locked:
		freeze = true
		return
	if freeze: return
	if absf(throttle_input)+absf(steering_input) < 0.001 and contact_count >= 4 and linear_velocity.length() < 0.5 and angular_velocity.length() < 0.1:
		brake_timer += dt
		if brake_timer > 1:
			# Ground parking latch absorbs the remaining sub-0.5 m/s motion after braking.
			linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
			parked = true; freeze = true
			return
	else: brake_timer = 0
	apply_central_force(Vector3.DOWN*mass*CelestialBodies.gravity(central_body,global_position.y))
	contact_count = 0
	drive_force = 0; support_force = 0
	var demand := 0.0
	for ray in contacts:
		if not ray.is_colliding(): continue
		contact_count += 1
		var point := ray.get_collision_point()
		var normal := ray.get_collision_normal()
		var arm := point-global_position
		var velocity := linear_velocity+angular_velocity.cross(arm)
		var compression := clampf(1.15-ray.global_position.distance_to(point),0,0.55)
		var support := clampf(compression*9000-velocity.dot(normal)*1400,0,12000)
		var forward := (global_basis.z-normal*global_basis.z.dot(normal)).normalized()
		var sideways := normal.cross(forward).normalized()
		var goal := throttle_input*5.0 if battery > 0 else 0.0
		var gravity := Vector3.DOWN*CelestialBodies.gravity(central_body,global_position.y)
		# Feed forward slope load; tire friction and electric power still bound authority.
		var motor := (goal-velocity.dot(forward))*mass/3-mass/6*gravity.dot(forward)
		var power_limit := (5500.0*0.7/6)/maxf(1,absf(velocity.dot(forward)))
		motor = clampf(motor,-minf(mass*0.8,power_limit),minf(mass*0.8,power_limit))
		var lateral := clampf(-velocity.dot(sideways)*mass/6*5-mass/6*gravity.dot(sideways),-support*0.8,support*0.8)
		var tire := (forward*motor+sideways*lateral).limit_length(support*0.85)
		drive_force += tire.dot(forward); support_force += support
		apply_force(normal*support+tire,arm)
		demand += absf(tire.dot(forward)*velocity.dot(forward))/0.7
	if contact_count > 2 and battery > 0:
		var torque := clampf((steering_input*0.35-angular_velocity.y)*mass*5,-mass*3,mass*3)
		apply_torque(Vector3.UP*torque)
		demand += absf(torque*angular_velocity.y)
	battery = clampf(battery+-minf(6000,demand)*dt,0,80000000)
	wheel_travel += linear_velocity.dot(global_basis.z)*dt/0.43
func _process(dt: float) -> void:
	panel_extension = move_toward(panel_extension,1.0 if panels_deployed else 0.0,dt*0.3)
	for i in wheels.size():
		wheels[i].position.x = (-1 if i < 3 else 1)*lerpf(0.55,1.35,assembly)
		wheels[i].rotation.x = wheel_travel
		arms[i].scale.x = maxf(0.05,assembly)
	for i in panels.size(): panels[i].rotation.z = (-1 if i == 0 else 1)*PI/2*(1-panel_extension)
