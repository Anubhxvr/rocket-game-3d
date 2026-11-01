class_name CargoDeployment
extends Node3D
## A powered telescoping delivery ramp constrains the rover until its ground release.
enum Stage { STOWED, OPENING, ASSEMBLING, LOWERING, DEPLOYED, RETRACTING, RETRACTED }
var surface: PlanetSurface
var rover: RoverVehicle
var stage := Stage.STOWED
var elapsed := 0.0
var payload_released := false
var ramp: MeshInstance3D
var ramp_body: StaticBody3D
var ramp_collider: CollisionShape3D
var hinge := Vector3.ZERO
var end := Vector3.ZERO
var ramp_basis := Basis.IDENTITY
var ramp_length := 4.0
var has_rover := true
var original_barrel: Mesh
var interior: Array[Node3D] = []
func setup(owner_surface: PlanetSurface, saved: Dictionary = {}) -> void:
	surface = owner_surface
	var ship := surface.body
	var barrel := ship.get_node("Visuals/MainBarrel") as MeshInstance3D
	original_barrel = barrel.mesh
	if surface.ground_ship_present: barrel.mesh = _open_barrel()
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.025,0.03,0.035); dark.roughness = 0.8
	if surface.ground_ship_present:
		interior.append(_box(ship,Vector3(4.1,4,0.2),Vector3(0,30,3.2),dark))
		interior.append(_box(ship,Vector3(4.1,0.2,3),Vector3(0,27.9,3.2),dark))
	var metal := StandardMaterial3D.new(); metal.albedo_color = Color(0.36,0.39,0.40); metal.metallic = 0.7; metal.roughness = 0.4
	ramp = _box(self,Vector3(4,0.15,4),Vector3.ZERO,metal)
	ramp_body = StaticBody3D.new(); ramp_body.collision_layer = 1; ramp_body.collision_mask = 4; add_child(ramp_body)
	ramp_collider = CollisionShape3D.new(); ramp_collider.shape = BoxShape3D.new(); ramp_body.add_child(ramp_collider)
	rover = preload("res://scripts/rover_vehicle.gd").new(); rover.central_body = surface.world_body; add_child(rover)
	has_rover = ship.rover_payload_available or saved.get("payload_released",false)
	rover.visible = has_rover
	if not saved.is_empty():
		stage = int(saved.stage); elapsed = saved.elapsed; payload_released = saved.payload_released
		rover.battery = saved.battery; rover.panels_deployed = saved.panels; rover.parked = saved.get("parked",false)
		rover.panel_extension = 1.0 if saved.panels else 0.0
		rover.global_position = preload("res://scripts/campaign_save.gd").vector_from(saved.position)
		rover.quaternion = preload("res://scripts/campaign_save.gd").quaternion_from(saved.orientation)
		rover.linear_velocity = preload("res://scripts/campaign_save.gd").vector_from(saved.velocity)
		rover.angular_velocity = preload("res://scripts/campaign_save.gd").vector_from(saved.angular_velocity)
	_update_geometry(0)
	rover.freeze = not ground_rover() or rover.parked
	rover.collision_layer = 4 if ground_rover() else 0
	rover.collision_mask = 7 if ground_rover() else 0
func begin() -> bool:
	if stage != Stage.STOWED or not surface.body.is_touchdown or not surface.body.rover_payload_available: return false
	stage = Stage.OPENING; elapsed = 0
	return true
func _physics_process(dt: float) -> void:
	if surface.campaign.manager.is_paused: return
	if transition_active(): elapsed += dt
	if stage == Stage.OPENING and elapsed >= 12: stage = Stage.ASSEMBLING; elapsed = 0
	elif stage == Stage.ASSEMBLING and elapsed >= 8:
		stage = Stage.LOWERING; elapsed = 0
		if not payload_released:
			surface.body.rover_payload_available = false
			surface.body.dry_mass -= RoverVehicle.PAYLOAD_MASS
			surface.campaign.session.craft[surface.ship_id].dry_mass = surface.body.dry_mass
			payload_released = true
	elif stage == Stage.LOWERING and elapsed >= 30:
		stage = Stage.DEPLOYED; elapsed = 0
		rover.collision_layer = 4; rover.collision_mask = 7
		rover.freeze = false
		rover.panels_deployed = true
	elif stage == Stage.RETRACTING and elapsed >= 12:
		stage = Stage.RETRACTED; elapsed = 0
	_update_geometry(dt)
func _update_geometry(dt: float) -> void:
	var ship_transform := surface.body.global_transform if surface.ground_ship_present else surface.anchor_transform
	hinge = ship_transform*Vector3(0,28,4.5)
	end = ship_transform*Vector3(0,0,36)
	end.y = surface.terrain.surface_height(end.x,end.z)+0.12
	var direction := (end-hinge).normalized()
	var right := ship_transform.basis.x.normalized()
	var up := direction.cross(right).normalized()
	right = up.cross(direction).normalized()
	ramp_basis = Basis(right,up,direction)
	ramp_length = hinge.distance_to(end)
	var progress := clampf(elapsed/12,0,1) if stage == Stage.OPENING else (0.0 if stage == Stage.STOWED else 1.0)
	if stage == Stage.RETRACTING: progress = 1-clampf(elapsed/12,0,1)
	if stage == Stage.RETRACTED: progress = 0
	var closed := ship_transform.basis*Basis(Vector3.RIGHT,-PI/2)
	var attitude := closed.get_rotation_quaternion().slerp(ramp_basis.get_rotation_quaternion(),smoothstep(0,0.7,progress))
	var length := lerpf(4,ramp_length,smoothstep(0.5,1,progress))
	ramp.global_basis = Basis(attitude)
	ramp.global_position = hinge+ramp.global_basis.z*length*0.5
	(ramp.mesh as BoxMesh).size = Vector3(4,0.15,length)
	ramp_body.global_transform = ramp.global_transform
	(ramp_collider.shape as BoxShape3D).size = Vector3(4,0.15,length)
	ramp_collider.disabled = stage in [Stage.STOWED,Stage.OPENING,Stage.RETRACTING,Stage.RETRACTED]
	ramp.visible = stage != Stage.RETRACTED
	if not ground_rover():
		var travel := clampf(elapsed/30,0,1) if stage == Stage.LOWERING else 0.0
		var rail := travel*1.12
		var p := hinge.lerp(end,minf(1,rail))+up*0.25
		var ground_direction := Vector3(direction.x,0,direction.z).normalized()
		var ground_basis := Basis(Vector3.UP.cross(ground_direction),Vector3.UP,ground_direction)
		if rail > 1:
			p = end+ground_direction*(rail-1)*ramp_length
			p.y = surface.terrain.surface_height(p.x,p.z)+0.09
		rover.global_position = p
		if stage == Stage.LOWERING:
			rover.global_basis = Basis(ramp_basis.get_rotation_quaternion().slerp(ground_basis.get_rotation_quaternion(),smoothstep(0.82,0.91,travel)))
		else: rover.global_basis = ship_transform.basis
		rover.assembly = clampf(elapsed/8,0,1) if stage == Stage.ASSEMBLING else (1.0 if stage == Stage.LOWERING else 0.0)
		if stage == Stage.LOWERING: rover.wheel_travel += ramp_length/30*dt/0.43
	else:
		rover.assembly = 1
func ground_rover() -> bool: return stage in [Stage.DEPLOYED,Stage.RETRACTING,Stage.RETRACTED]
func transition_active() -> bool: return stage in [Stage.OPENING,Stage.ASSEMBLING,Stage.LOWERING,Stage.RETRACTING]
func prepare_launch() -> void:
	var barrel := surface.body.get_node("Visuals/MainBarrel") as MeshInstance3D
	barrel.mesh = original_barrel
	for node in interior:
		if is_instance_valid(node): node.queue_free()
	interior.clear()

func serialize() -> Dictionary:
	var save = preload("res://scripts/campaign_save.gd")
	return {"stage":stage,"elapsed":elapsed,"payload_released":payload_released,"battery":rover.battery,"panels":rover.panels_deployed,"parked":rover.parked,"position":save.vector_data(rover.global_position),"orientation":save.quaternion_data(rover.quaternion),"velocity":save.vector_data(rover.linear_velocity),"angular_velocity":save.vector_data(rover.angular_velocity)}
func _box(parent: Node3D, size: Vector3, offset: Vector3, material: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new(); var mesh := BoxMesh.new(); mesh.size = size
	visual.mesh = mesh; visual.position = offset; visual.material_override = material; parent.add_child(visual)
	return visual
func _open_barrel() -> ArrayMesh:
	var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Barrel spans local y=-16..16, world y=1..33. Omit only the cargo aperture.
	var levels := [-16.0,11.0,15.0,16.0]
	for band in 3:
		for i in 96:
			var a := TAU*i/96; var b := TAU*(i+1)/96
			if band == 1 and cos((a+b)*0.5) > 0.9: continue
			for point in [Vector2(a,levels[band]),Vector2(a,levels[band+1]),Vector2(b,levels[band]),Vector2(b,levels[band]),Vector2(a,levels[band+1]),Vector2(b,levels[band+1])]:
				tool.set_normal(Vector3(sin(point.x),0,cos(point.x)))
				tool.set_uv(Vector2(point.x/TAU,(point.y+16)/32))
				tool.add_vertex(Vector3(4.5*sin(point.x),point.y,4.5*cos(point.x)))
	return tool.commit()
