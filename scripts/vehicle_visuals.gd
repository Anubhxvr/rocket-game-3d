extends RefCounted
## Shared inexpensive vehicle material and exhaust setup.
static func build(body: RigidBody3D) -> void:
	var visuals: Node3D = body.get_node("Visuals")
	var aero := preload("res://scripts/aerodynamic_effects.gd").new()
	aero.name = "Aerodynamics"
	body.add_child(aero)
	var metal := ShaderMaterial.new()
	metal.shader = preload("res://assets/vehicle_surface.gdshader")
	var ship_metal := metal.duplicate() as ShaderMaterial
	ship_metal.set_shader_parameter("heat_shield", true)
	body.surface_materials.assign([metal, ship_metal])
	var fin_material := ShaderMaterial.new()
	fin_material.shader = preload("res://assets/grid_fin.gdshader")
	var flap_material := ship_metal.duplicate() as ShaderMaterial
	flap_material.set_shader_parameter("panel_heatshield", true)
	body.surface_materials.append(flap_material)
	for node in visuals.find_children("*", "MeshInstance3D", true, false):
		if node.name == "NoseCone":
			node.mesh = ogive_nose()
		if node.name in ["TankBody", "MainBarrel", "NoseCone"]:
			node.material_override = ship_metal if body.vehicle_name == "Ship" or node.get_parent().name == "ShipSection" else metal
		if node.name == "HeatShieldTiles":
			node.visible = false # Replaced by flush surface shader, not intersecting cylinders.
		if node.get_parent().name == "GridFins":
			node.material_override = fin_material
		if node.get_parent().name in ["ForwardFlaps", "AftFlaps"]:
			var forward: bool = node.get_parent().name == "ForwardFlaps"
			node.mesh = swept_flap(3.4 if forward else 4.6, 6.5 if forward else 8.5)
			var sign_x := -1.0 if node.position.z < 0 else 1.0
			node.position = Vector3(sign_x * 4.2, node.position.y, 0)
			node.rotation.y = PI if sign_x < 0 else 0.0
			node.material_override = flap_material
	add_hull_details(body, visuals, metal)
	var legs: Node3D = visuals.get_node_or_null("LandingLegs")
	if legs:
		for old in legs.get_children(): old.queue_free()
		legs.position = Vector3(0,-visuals.position.y,0)
		var leg_mat := StandardMaterial3D.new()
		leg_mat.albedo_color = Color(0.28,0.32,0.34)
		leg_mat.metallic = 0.65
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
			var foot := MeshInstance3D.new()
			var plate := BoxMesh.new()
			plate.size = Vector3(2.2,0.3,2.2)
			foot.mesh = plate
			foot.material_override = leg_mat
			foot.position = Vector3(7.5,0.15,0)
			pivot.add_child(foot)
	var sheath := MeshInstance3D.new()
	sheath.name = "PlasmaSheath"
	var shell := CapsuleMesh.new()
	shell.radius = 6.5
	var height := 120.0 if body.vehicle_name == "Stack" else (70.0 if body.vehicle_name == "Booster" else 50.0)
	shell.height = height + 3.0
	sheath.mesh = shell
	sheath.position.y = height * 0.5
	var plasma := ShaderMaterial.new()
	plasma.shader = preload("res://assets/plasma.gdshader")
	sheath.material_override = plasma
	sheath.visible = false
	sheath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(sheath)
	var plume: CPUParticles3D = body.get_node("Plume")
	plume.mesh = particle_mesh(Color(0.55,0.72,1.0), true)
	plume.color = Color(0.65,0.8,1.0,0.7)
	var core := MeshInstance3D.new()
	core.name = "ExhaustCore"
	var cone := CylinderMesh.new()
	cone.top_radius = 2.0
	cone.bottom_radius = 0.2
	cone.height = 14.0
	cone.radial_segments = 12
	core.mesh = cone
	var core_mat := ShaderMaterial.new()
	core_mat.shader = preload("res://assets/exhaust.gdshader")
	core.material_override = core_mat
	core.position.y = -7.0
	core.visible = false
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(core)
	var jets := CPUParticles3D.new()
	jets.name = "RCSJets"
	jets.amount = 8
	jets.lifetime = 0.12
	jets.emitting = false
	jets.mesh = particle_mesh(Color(0.6,0.8,1.0), true)
	jets.position = Vector3(4.5,40,0)
	jets.direction = Vector3.RIGHT
	jets.gravity = Vector3.ZERO
	jets.initial_velocity_min = 8.0
	jets.initial_velocity_max = 12.0
	body.add_child(jets)
	# Replace legacy aggregate bells with the individually controlled cluster.
	for mesh in visuals.find_children("*", "MeshInstance3D", true, false):
		if mesh.get_parent().name == "EngineCluster": mesh.hide()

static func ogive_nose() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var radius := (18.0 * 18.0 + 4.5 * 4.5) / 9.0
	for row in 33:
		var y := row / 32.0 * 18.0
		var r := maxf(0.002, sqrt(radius * radius - y * y) - (radius - 4.5))
		for col in 65:
			var a := col / 64.0 * TAU
			vertices.append(Vector3(cos(a) * r, y - 9.0, sin(a) * r))
			# Gradient of the generating circle, revolved around the long axis.
			normals.append(Vector3(cos(a), y / sqrt(radius * radius - y * y), sin(a)).normalized())
			uvs.append(Vector2(col / 64.0, row / 32.0))
			if row < 32 and col < 64:
				var n := row * 65 + col
				indices.append_array(PackedInt32Array([n, n + 1, n + 65, n + 1, n + 66, n + 65]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func swept_flap(span: float, length: float) -> ArrayMesh:
	var points := [Vector3(0, length * 0.5, 0), Vector3(span, length * 0.1, 0), Vector3(span * 0.7, -length * 0.5, 0), Vector3(0, -length * 0.5, 0)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		for i in ([0, 1, 2, 0, 2, 3] if side > 0 else [0, 2, 1, 0, 3, 2]):
			tool.set_normal(Vector3(0, 0, side))
			tool.set_uv(Vector2(points[i].x / span, points[i].y / length + 0.5))
			tool.add_vertex(points[i] + Vector3(0, 0, side * 0.16))
	var mesh := tool.commit()
	# Both faces are visible from either side; thin edge caps are cosmetic.
	return mesh

static func add_hull_details(body: Node3D, visuals: Node3D, steel: Material) -> void:
	var details := Node3D.new()
	details.name = "HullDetails"
	body.add_child(details)
	var ship_base := 70.0 if body.vehicle_name == "Stack" else 0.0
	if body.vehicle_name == "Ship":
		var cluster: Node3D = visuals.get_node("EngineCluster")
		for i in 3:
			var bell := MeshInstance3D.new()
			bell.name = "VacuumBell%d" % i
			var nozzle := CylinderMesh.new()
			nozzle.top_radius = 0.45
			nozzle.bottom_radius = 1.35
			nozzle.height = 2.8
			nozzle.radial_segments = 32
			bell.mesh = nozzle
			bell.material_override = steel
			bell.position = Vector3(cos(i * TAU / 3) * 2.65, -0.1, sin(i * TAU / 3) * 2.65)
			cluster.add_child(bell)
	if body.vehicle_name != "Booster":
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.025, 0.035, 0.045)
		dark.metallic = 0.35
		for side in [-1.0, 1.0]:
			var raceway := MeshInstance3D.new()
			var beam := BoxMesh.new()
			beam.size = Vector3(0.5, 27.0, 0.25)
			raceway.mesh = beam
			raceway.material_override = steel
			raceway.position = Vector3(side * 2.4, ship_base + 17, -3.85)
			details.add_child(raceway)
		for row in 3:
			var port := MeshInstance3D.new()
			var disk := CylinderMesh.new()
			disk.top_radius = 0.42
			disk.bottom_radius = 0.42
			disk.height = 0.08
			port.mesh = disk
			port.material_override = dark
			port.rotation.x = PI * 0.5
			port.position = Vector3(0, ship_base + 29 + row * 2.0, -4.5)
			details.add_child(port)
		var badge := Label3D.new()
		badge.text = "COASTAL\nFLIGHT / 01"
		badge.font_size = 64
		badge.pixel_size = 0.014
		badge.position = Vector3(0, ship_base + 18, -4.54)
		badge.rotation.y = PI
		badge.modulate = Color(0.08, 0.11, 0.14)
		details.add_child(badge)
	# Reinforced skirt and tank weld bands; meshes stay cosmetic and collision-free.
	var band_heights := [2.0, 12.0, 32.0] if body.vehicle_name == "Ship" else [2.0, 18.0, 42.0, 65.0]
	for y in band_heights:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 4.43
		torus.outer_radius = 4.58
		torus.rings = 48
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = steel
		ring.position.y = y
		details.add_child(ring)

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
	gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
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
