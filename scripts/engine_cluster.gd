class_name EngineCluster
extends Node
## Per-engine isolation. Installed thrust remains the vehicle's configured game rating.
var enabled: Array[bool] = []
var positions: Array[Vector3] = []
var plume_instances: MultiMesh
var plume_material: ShaderMaterial
var body: RigidBody3D

func configure(owner_body: RigidBody3D) -> void:
	body = owner_body
	var rings := [[3, 0.85], [10, 2.0], [20, 3.55]] if body.vehicle_name != "Ship" else [[3, 1.25], [3, 2.8]]
	for ring in rings:
		for index in int(ring[0]):
			var angle := TAU * index / float(ring[0])
			positions.append(Vector3(cos(angle) * float(ring[1]), 0, sin(angle) * float(ring[1])))
			enabled.append(true)

func set_enabled(index: int, active: bool) -> bool:
	if index < 0 or index >= enabled.size(): return false
	enabled[index] = active
	if plume_instances:
		plume_instances.set_instance_custom_data(index, Color(1.0 if active else 0.0, index * 0.13, 1.0 if is_gimbaled(index) else 0.0, 1))
	return true

func available_fraction() -> float:
	return float(enabled.count(true)) / maxf(1.0, enabled.size())

func is_gimbaled(index: int) -> bool:
	return index < (13 if enabled.size() == 33 else 3)

func gimbal_fraction() -> float:
	var count := 0
	for i in enabled.size():
		if enabled[i] and is_gimbaled(i): count += 1
	return float(count)/maxf(1,enabled.count(true))

func off_axis_moment(total_thrust: float, nozzle: Vector3) -> Vector3:
	var moment := Vector3.ZERO
	var per_engine := total_thrust/maxf(1,enabled.count(true))
	for i in enabled.size():
		if enabled[i]: moment += positions[i].cross(nozzle if is_gimbaled(i) else Vector3.UP)*per_engine
	return moment

func thrust_center() -> Vector3:
	var center := Vector3.ZERO
	for i in positions.size():
		if enabled[i]: center += positions[i]
	return center / maxf(1.0, enabled.count(true))

func build_visuals() -> void:
	var cluster := Node3D.new()
	cluster.name = "IndividualEngines"
	body.add_child(cluster)
	var bell_mesh := CylinderMesh.new()
	bell_mesh.top_radius = 0.28
	bell_mesh.bottom_radius = 0.48 if positions.size() == 33 else 0.9
	bell_mesh.height = 1.4
	bell_mesh.radial_segments = 12
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.19, 0.22)
	metal.metallic = 0.85
	for i in positions.size():
		var bell := MeshInstance3D.new()
		bell.name = "Raptor%02d" % (i + 1)
		bell.mesh = bell_mesh
		bell.material_override = metal
		bell.position = positions[i] + Vector3.UP * 0.6
		cluster.add_child(bell)
		body.engine_bells.append(bell)
	var exhaust := MultiMeshInstance3D.new()
	exhaust.name = "IndividualPlumes"
	plume_instances = MultiMesh.new()
	plume_instances.transform_format = MultiMesh.TRANSFORM_3D
	plume_instances.use_custom_data = true
	var cone := CylinderMesh.new()
	cone.top_radius = 0.42 if positions.size() == 33 else 0.85
	cone.bottom_radius = 0.08
	cone.height = 1.0
	cone.radial_segments = 10
	plume_instances.mesh = cone
	plume_instances.instance_count = positions.size()
	for i in positions.size():
		plume_instances.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
		plume_instances.set_instance_custom_data(i, Color(1, i * 0.13, 1.0 if is_gimbaled(i) else 0.0, 1))
	exhaust.multimesh = plume_instances
	plume_material = ShaderMaterial.new()
	plume_material.shader = preload("res://assets/engine_plumes.gdshader")
	exhaust.material_override = plume_material
	exhaust.custom_aabb = AABB(Vector3(-20, -100, -20), Vector3(40, 110, 40))
	exhaust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cluster.add_child(exhaust)

func update_visuals(throttle: float, expansion: float, nozzle: Vector3) -> void:
	if not plume_material: return
	plume_material.set_shader_parameter("throttle", throttle)
	plume_material.set_shader_parameter("expansion", expansion)
	plume_material.set_shader_parameter("nozzle", nozzle)
