extends RefCounted
## Shared vehicle materials, gimbal bell pivots, additive plume cones, shock
## diamonds and RCS jets. High tier shows the inner cone + shock diamonds;
## every tier has one outer additive plume cone and one warm nozzle light.

static func build(body: RigidBody3D) -> void:
	var visuals: Node3D = body.get_node_or_null("Visuals")
	var metal := ShaderMaterial.new()
	metal.shader = preload("res://assets/vehicle_surface.gdshader")
	var ship_metal := metal.duplicate() as ShaderMaterial
	ship_metal.set_shader_parameter("heat_shield", true)
	if visuals:
		for node in visuals.find_children("*", "MeshInstance3D", true, false):
			if node.name in ["TankBody", "MainBarrel", "NoseCone"]:
				node.material_override = ship_metal if body.vehicle_name == "Ship" or node.get_parent().name == "ShipSection" else metal
			if node.name == "HeatShieldTiles":
				node.visible = false # Replaced by flush surface shader, not intersecting cylinders.
	var legs: Node3D = visuals.get_node_or_null("LandingLegs") if visuals else null
	if legs:
		for old in legs.get_children(): old.queue_free()
		legs.position = Vector3(0,-visuals.position.y,0)
		var leg_mat := StandardMaterial3D.new()
		leg_mat.albedo_color = Color(0.28,0.32,0.34)
		leg_mat.metallic = 0.65
		var piston_mat := StandardMaterial3D.new()
		piston_mat.albedo_color = Color(0.62, 0.66, 0.70)
		piston_mat.metallic = 0.85
		piston_mat.roughness = 0.3
		for i in 4:
			var pivot := Node3D.new()
			pivot.rotation.y = i * PI * 0.5
			legs.add_child(pivot)
			var strut := MeshInstance3D.new()
			var beam := BoxMesh.new()
			beam.size = Vector3(0.6,4.24,0.6)
			strut.mesh = beam
			strut.material_override = leg_mat
			strut.position = Vector3(6,1.5,0)
			strut.rotation.z = PI * 0.25
			pivot.add_child(strut)
			var piston := MeshInstance3D.new()
			var piston_mesh := BoxMesh.new()
			piston_mesh.size = Vector3(0.28, 2.4, 0.28)
			piston.mesh = piston_mesh
			piston.material_override = piston_mat
			piston.position = Vector3(7.0, 2.7, 0.0)
			piston.rotation.z = PI * 0.25
			pivot.add_child(piston)
			var foot := MeshInstance3D.new()
			var plate := BoxMesh.new()
			plate.size = Vector3(2.2,0.3,2.2)
			foot.mesh = plate
			foot.material_override = leg_mat
			foot.position = Vector3(7.5,0.15,0)
			pivot.add_child(foot)

	# --- One outer additive plume cone (all tiers) ---
	var exhaust_shader: Shader = preload("res://assets/exhaust.gdshader")
	var core := MeshInstance3D.new()
	core.name = "ExhaustCore"
	var cone := CylinderMesh.new()
	cone.top_radius = 2.0
	cone.bottom_radius = 0.2
	cone.height = 14.0
	cone.radial_segments = 20
	cone.rings = 2
	core.mesh = cone
	var exhaust_mat := ShaderMaterial.new()
	exhaust_mat.shader = exhaust_shader
	core.material_override = exhaust_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.position.y = -7.0
	core.visible = false
	body.add_child(core)

	# --- High-tier extras: inner bright cone and shock diamonds (hidden elsewhere) ---
	var inner := MeshInstance3D.new()
	inner.name = "PlumeInner"
	var inner_cone := CylinderMesh.new()
	inner_cone.top_radius = 1.1
	inner_cone.bottom_radius = 0.08
	inner_cone.height = 9.0
	inner_cone.radial_segments = 16
	inner_cone.rings = 2
	inner.mesh = inner_cone
	var inner_mat := ShaderMaterial.new()
	inner_mat.shader = exhaust_shader
	inner_mat.set_shader_parameter("core_color", Color(1.0, 0.98, 0.92, 1.0))
	inner_mat.set_shader_parameter("outer_color", Color(1.0, 0.74, 0.34, 1.0))
	inner_mat.set_shader_parameter("intensity", 1.45)
	inner.material_override = inner_mat
	inner.position = Vector3(0.0, -4.5, 0.0)
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner.visible = false
	body.add_child(inner)

	var shock := MeshInstance3D.new()
	shock.name = "ShockDiamonds"
	var shock_tool := SurfaceTool.new()
	shock_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var diamond := SphereMesh.new()
	diamond.radial_segments = 10
	diamond.rings = 5
	diamond.radius = 1.0
	diamond.height = 1.35
	for i in 5:
		var y_off := -1.4 - float(i) * 1.45
		var rad := 0.72 - float(i) * 0.10
		var xf := Transform3D(Basis.from_scale(Vector3(rad * 0.9, 0.36, rad * 0.9)), Vector3(0.0, y_off, 0.0))
		shock_tool.append_from(diamond, 0, xf)
	shock.mesh = shock_tool.commit()
	var shock_mat := StandardMaterial3D.new()
	shock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shock_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shock_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shock_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shock_mat.albedo_color = Color(1.0, 0.88, 0.64, 0.9)
	shock.material_override = shock_mat
	shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shock.visible = false
	body.add_child(shock)

	var jets := CPUParticles3D.new()
	jets.name = "RCSJets"
	jets.amount = 8
	jets.lifetime = 0.14
	jets.emitting = false
	jets.mesh = particle_mesh(Color(0.62,0.82,1.0), true)
	jets.position = Vector3(4.5,40,0)
	jets.direction = Vector3.RIGHT
	jets.spread = 22.0
	jets.gravity = Vector3.ZERO
	jets.initial_velocity_min = 8.0
	jets.initial_velocity_max = 13.0
	jets.scale_amount_min = 0.8
	jets.scale_amount_max = 1.8
	body.add_child(jets)
	# Engine nozzles remain visible on the assembled stack too.
	if body.vehicle_name == "Stack" and visuals:
		var bell_mat := StandardMaterial3D.new()
		bell_mat.albedo_color = Color(0.08,0.10,0.12)
		bell_mat.metallic = 0.85
		bell_mat.roughness = 0.35
		for i in 7:
			var bell := MeshInstance3D.new()
			bell.name = "Bell%d" % (i + 1)
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.5
			mesh.bottom_radius = 1.0
			mesh.height = 1.8
			mesh.radial_segments = 12
			bell.mesh = mesh
			bell.material_override = bell_mat
			bell.position = Vector3(cos(i*TAU/6)*2.7,0.5,sin(i*TAU/6)*2.7) if i < 6 else Vector3(0,0.5,0)
			bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_add_gimbal_pivot(visuals, bell, 1.8)
	# Separated stages: wrap the scene's engine bells in top-mounted gimbal pivots.
	if visuals and body.vehicle_name != "Stack":
		var engine_root_name := "EngineSection" if body.vehicle_name == "Booster" else ("EngineCluster" if body.vehicle_name == "Ship" else "")
		var engine_root := visuals.get_node_or_null(engine_root_name) as Node3D if engine_root_name != "" else null
		if engine_root:
			for child in engine_root.get_children():
				if child is MeshInstance3D and child.mesh is CylinderMesh:
					var bell_mesh := child.mesh as CylinderMesh
					_add_gimbal_pivot(engine_root, child as MeshInstance3D, bell_mesh.height)

# Wrap one engine bell in a pivot at the top of the nozzle so gimbal rotation swings
# the bell from its mount instead of its center. The pivot is found by name prefix.
static func _add_gimbal_pivot(parent: Node3D, bell: MeshInstance3D, height: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "GimbalPivot_" + bell.name
	pivot.position = bell.position + Vector3(0.0, height * 0.5, 0.0)
	pivot.set_meta("gimbal_bell", true)
	parent.add_child(pivot)
	if bell.get_parent():
		bell.get_parent().remove_child(bell)
	pivot.add_child(bell)
	bell.position = Vector3(0.0, -height * 0.5, 0.0)
	bell.rotation = Vector3.ZERO
	return pivot

static func particle_mesh(color: Color, glowing: bool = false) -> PrimitiveMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false
	mat.vertex_color_use_as_albedo = true
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([Color(1,1,1,1), Color(1,1,1,0.7), Color(1,1,1,0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5,0.5)
	texture.fill_to = Vector2(1,0.5)
	mat.albedo_texture = texture
	mat.emission_enabled = glowing
	mat.emission = color
	mesh.material = mat
	return mesh
