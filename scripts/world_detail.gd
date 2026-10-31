extends Node3D
## Lightweight local scenery; no distant collision geometry or additional viewports.
func material(color: Color, metal: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = 0.65
	return mat
func box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.visibility_range_end = 2400.0
	parent.add_child(node)
	return node
func _ready() -> void:
	var steel := material(Color("536875"), 0.6)
	var concrete := material(Color("626663"))
	var road := material(Color("303c40"))
	var marking := material(Color("d6c28d"))
	var site: Node3D = get_parent().get_node("LaunchSite")
	_build_coast(site)
	box(site, Vector3(-105,0.12,70), Vector3(280,0.12,15),road)
	box(site, Vector3(-70,0.14,0),Vector3(140,0.15,90),concrete)
	for i in 20:
		box(site,Vector3(-240+i*14,0.22,70),Vector3(6,0.08,0.35),marking)
	for z in [-65,95]:
		for i in 25:
			box(site,Vector3(-250+i*12,2,z),Vector3(0.2,4,0.2),steel)
		box(site,Vector3(-106,1.2,z),Vector3(290,0.12,0.12),steel)
		box(site,Vector3(-106,3,z),Vector3(290,0.12,0.12),steel)
	_build_tower(site, steel)
	for z in [-38,-34,-30]:
		box(site,Vector3(-45,1.2,z),Vector3(80,0.6,0.6),steel)
	box(site,Vector3(17,1,0),Vector3(12,2,18),steel)
	_build_dunes(site)
	_build_far_terrain(site)
	for name in ["PlatformA", "PlatformB"]:
		var platform: Node3D = get_parent().get_node(name)
		platform.get_node("LandingRing").hide()
		var deck_material := ShaderMaterial.new()
		deck_material.shader = preload("res://assets/landing_deck.gdshader")
		platform.get_node("DeckMesh").material_override = deck_material
		var color := material(Color("52cddd") if name == "PlatformA" else Color("f2ae61"))
		for x in [-39,39]: box(platform,Vector3(x,2.1,0),Vector3(0.6,0.1,44),color)
		for z in [-21,21]: box(platform,Vector3(0,2.1,z),Vector3(78,0.1,0.6),color)
		box(platform,Vector3(-32,5,12),Vector3(9,6,12),steel)
		var label := Label3D.new()
		label.text = "A / BOOSTER" if name == "PlatformA" else "B / SHIP"
		label.position = Vector3(0,2.2,12)
		label.rotation_degrees.x = -90
		label.pixel_size = 0.12
		label.font_size = 64
		platform.add_child(label)
	# Sparse low clouds drawn with shared low-poly geometry, no volumetric rendering.
	var cloudmat := material(Color(0.83,0.88,0.9))
	for i in 32:
		var cloud := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radial_segments = 12
		mesh.rings = 4
		mesh.radius = 400
		mesh.height = 250
		cloud.mesh = mesh
		cloud.material_override = cloudmat
		cloud.position = Vector3(sin(i*2.7)*(12000+i*1500),2500+i%7*900,cos(i*2.7)*(12000+i*1500))
		cloud.scale = Vector3(3,1,1)
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cloud)

func _build_coast(site: Node3D) -> void:
	site.get_node("Terrain/CoastLand").hide()
	site.get_node("Terrain/Beach").hide()
	for beach in [false, true]:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 80:
			var z0 := -4000.0 + i * 100.0
			var z1 := z0 + 100.0
			var coast0 := 70.0 + 30.0 * sin(z0 * 0.006) + 16.0 * sin(z0 * 0.017)
			var coast1 := 70.0 + 30.0 * sin(z1 * 0.006) + 16.0 * sin(z1 * 0.017)
			var inner0 := coast0 - 55.0 if beach else -240.0
			var inner1 := coast1 - 55.0 if beach else -240.0
			var outer0 := coast0 if beach else coast0 - 55.0
			var outer1 := coast1 if beach else coast1 - 55.0
			for v in [Vector3(inner0,0.08,z0),Vector3(outer0,0.08,z0),Vector3(outer1,0.08,z1),Vector3(inner0,0.08,z0),Vector3(outer1,0.08,z1),Vector3(inner1,0.08,z1)]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(v)
		var terrain := MeshInstance3D.new()
		terrain.mesh = surface.commit()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://assets/terrain.gdshader")
		mat.set_shader_parameter("sand", beach)
		terrain.material_override = mat
		site.add_child(terrain)

func _dune_point(x: float, z: float) -> Vector3:
	var ridge := sin(x * 0.003 + sin(z * 0.0017)) * cos(z * 0.0023)
	var inland := smoothstep(-240.0, -850.0, x)
	var edge := smoothstep(4000.0, 3500.0, absf(z))
	# Meet the coastal strip at its edge; never overlap a second coplanar land surface.
	return Vector3(x, maxf(0.0, ridge * 95.0 + 25.0) * inland * edge + 0.08, z)

func _build_dunes(site: Node3D) -> void:
	# One connected terrain mesh replaces isolated sphere hills; no extra collision cost.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in 48:
		for z in 64:
			var x0 := -6000.0 + x * 120.0
			var z0 := -4000.0 + z * 125.0
			var a := _dune_point(x0, z0)
			var b := _dune_point(x0 + 120.0, z0)
			var c := _dune_point(x0 + 120.0, z0 + 125.0)
			var d := _dune_point(x0, z0 + 125.0)
			for point in [a, b, c, a, c, d]:
				surface.add_vertex(point)
	surface.index()
	surface.generate_normals()
	var dunes := MeshInstance3D.new()
	dunes.mesh = surface.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/terrain.gdshader")
	dunes.material_override = mat
	site.add_child(dunes)

func _build_tower(site: Node3D, steel: Material) -> void:
	site.get_node("Tower/TowerMesh").hide()
	var beams: Array[Transform3D] = []
	for x in [-28.0, -16.0]:
		for z in [-6.0, 6.0]:
			beams.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.9,140,0.9)), Vector3(x,70,z)))
	for level in 14:
		var y := level * 10.0
		for z in [-6.0, 6.0]:
			beams.append(Transform3D(Basis.IDENTITY.scaled(Vector3(12,0.5,0.5)),Vector3(-22,y,z)))
		for x in [-28.0, -16.0]:
			beams.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.5,0.5,12)),Vector3(x,y,0)))
		for side in 4:
			var a := Vector3(-28,y,-6)
			var b := Vector3(-16,y+10,-6)
			if side == 1:
				a.z = 6; b.z = 6
			elif side >= 2:
				a = Vector3(-28 if side == 2 else -16,y,-6)
				b = a + Vector3(0,10,12)
			# Rotate each shared unit beam from local +Y into its brace direction.
			var basis := Basis(Quaternion(Vector3.UP, (b-a).normalized())).scaled(Vector3(0.35,(b-a).length(),0.35))
			beams.append(Transform3D(basis,(a+b)*0.5))
	var lattice := MultiMeshInstance3D.new()
	lattice.name = "TowerLattice"
	lattice.multimesh = MultiMesh.new()
	lattice.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	lattice.multimesh.mesh = mesh
	lattice.multimesh.instance_count = beams.size()
	for i in beams.size():
		lattice.multimesh.set_instance_transform(i, beams[i])
	lattice.material_override = steel
	lattice.visibility_range_end = 4000.0
	site.add_child(lattice)

func _build_far_terrain(site: Node3D) -> void:
	# A coarse distant landmass provides scale above the cloud deck; no extra collisions.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs: Array[float] = []
	var zs: Array[float] = []
	for i in 65:
		xs.append(-250000.0 + i / 64.0 * 244000.0)
		zs.append(-160000.0 + i * 5000.0)
	xs.append(-240.0); xs.append(0.0)
	zs.append(-4000.0); zs.append(4000.0); zs.sort()
	for x in xs.size()-1:
		for z in zs.size()-1:
			if xs[x] >= -6000.0 and zs[z] >= -4000.0 and zs[z+1] <= 4000.0: continue
			var points: Array[Vector3] = []
			for corner in [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
				var px: float = xs[x+corner.x]
				var pz: float = zs[z+corner.y]
				if px == 0.0:
					px = 70.0 + 30.0*sin(pz*0.006) + 16.0*sin(pz*0.017) + sin(pz*0.00003)*2000.0*smoothstep(4000.0,16000.0,absf(pz))
				var ridge := maxf(0.0, sin(px * 0.00006 + sin(pz * 0.00004)) * cos(pz * 0.00003))
				points.append(Vector3(px, 0.08 + ridge * 1800.0 * smoothstep(-6000.0,-20000.0,px), pz))
			for index in [0,1,2,0,2,3]: surface.add_vertex(points[index])
	surface.index()
	surface.generate_normals()
	var land := MeshInstance3D.new()
	land.name = "DistantLandmass"
	land.mesh = surface.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/terrain.gdshader")
	land.material_override = mat
	site.add_child(land)
