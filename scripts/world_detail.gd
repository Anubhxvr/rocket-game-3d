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
	var grass := material(Color("56694a"))
	var parent := get_parent()
	var site: Node3D = parent.get_node_or_null("LaunchSite")
	if site == null:
		return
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
	for y in range(10,140,10):
		box(site,Vector3(-22,y,0),Vector3(13,0.6,13),marking)
		for z in [-6.1,6.1]:
			var brace := box(site,Vector3(-22,y-5,z),Vector3(0.5,15,0.5),steel)
			brace.rotation.z = 0.8
	for z in [-38,-34,-30]:
		box(site,Vector3(-45,1.2,z),Vector3(80,0.6,0.6),steel)
	box(site,Vector3(17,1,0),Vector3(12,2,18),steel)
	for i in 12:
		var pos := Vector3(-300-i*100, -20, sin(i*1.7)*650)
		var hill := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radial_segments = 12
		mesh.rings = 6
		mesh.radius = 70.0 + i*4
		mesh.height = mesh.radius * 1.5
		hill.mesh = mesh
		hill.material_override = grass
		hill.position = pos
		site.add_child(hill)
	for name in ["PlatformA", "PlatformB"]:
		var platform: Node3D = parent.get_node_or_null(name)
		if platform == null:
			continue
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
	for i in 18:
		var cloud := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radial_segments = 12
		mesh.rings = 4
		mesh.radius = 180
		mesh.height = 80
		cloud.mesh = mesh
		cloud.material_override = cloudmat
		cloud.position = Vector3(sin(i*2.7)*7000,1600+i%4*280,cos(i*2.7)*7000)
		cloud.scale = Vector3(3,1,1)
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cloud)

func _build_coast(site: Node3D) -> void:
	var terrain_root := site.get_node_or_null("Terrain")
	if terrain_root:
		for original in ["CoastLand", "Beach"]:
			var node := terrain_root.get_node_or_null(original)
			if node:
				node.hide()
	for beach in [false, true]:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 80:
			var z0 := -4000.0 + i * 100.0
			var z1 := z0 + 100.0
			var coast0 := 70.0 + 30.0 * sin(z0 * 0.006) + 16.0 * sin(z0 * 0.017)
			var coast1 := 70.0 + 30.0 * sin(z1 * 0.006) + 16.0 * sin(z1 * 0.017)
			var inner0 := coast0 - 55.0 if beach else -6000.0
			var inner1 := coast1 - 55.0 if beach else -6000.0
			var outer0 := coast0 if beach else coast0 - 55.0
			var outer1 := coast1 if beach else coast1 - 55.0
			for v in [Vector3(inner0,0.08,z0),Vector3(outer0,0.08,z0),Vector3(outer1,0.08,z1),Vector3(inner0,0.08,z0),Vector3(outer1,0.08,z1),Vector3(inner1,0.08,z1)]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(v)
		var terrain := MeshInstance3D.new()
		terrain.mesh = surface.commit()
		var mat := material(Color("b4ac88") if beach else Color("4e674b"))
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		terrain.material_override = mat
		site.add_child(terrain)
