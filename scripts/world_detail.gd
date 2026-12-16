extends Node3D
## Lightweight local scenery; no distant collision geometry or additional viewports.
## All geometry is built once in _ready(); runtime flight never adds nodes.
## Static details are merged into one mesh per material to keep draw calls low.
## PlanetTheme reads the shared materials through the "theme_materials" metadata.

const DEFAULT_COLORS := {
	"grass": Color("56694a"),
	"coast": Color("4e674b"),
	"beach": Color("b4ac88"),
	"cloud": Color(0.83, 0.88, 0.9),
	"platform_a": Color("52cddd"),
	"platform_b": Color("f2ae61"),
	"marking": Color("d6c28d"),
	"rock": Color("6b6760"),
	"light": Color(0.9, 0.96, 1.0),
}

## Tiny ground details farther than this from the pad are dropped.
const DETAIL_RANGE := 300.0

var theme_materials: Dictionary = {}

func material(color: Color, metal: float = 0.0, roughness: float = 0.65) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = roughness
	return mat

func glow_material(color: Color, energy: float = 1.8) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

## Collects primitive meshes into one SurfaceTool per material, then commits one
## MeshInstance3D per material. This keeps draw calls low while every material
## stays shared with PlanetTheme through "theme_materials".
class MeshBatch:
	var tools: Dictionary = {}
	var order: Array = []

	func add(mat: Material, mesh: Mesh, xform: Transform3D) -> void:
		var st: SurfaceTool
		if tools.has(mat):
			st = tools[mat]
		else:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[mat] = st
			order.append(mat)
		st.append_from(mesh, 0, xform)

	func add_box(mat: Material, pos: Vector3, size: Vector3, rot_z: float = 0.0) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		var basis := Basis.IDENTITY
		if rot_z != 0.0:
			basis = Basis(Vector3(0, 0, 1), rot_z)
		add(mat, mesh, Transform3D(basis, pos))

	func add_cylinder(mat: Material, pos: Vector3, radius: float, height: float, segments: int = 12) -> void:
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = segments
		mesh.rings = 1
		add(mat, mesh, Transform3D(Basis.IDENTITY, pos))

	func add_sphere(mat: Material, pos: Vector3, radius: float, height: float, radial: int = 8, rings: int = 4, scale: Vector3 = Vector3.ONE) -> void:
		var mesh := SphereMesh.new()
		mesh.radial_segments = radial
		mesh.rings = rings
		mesh.radius = radius
		mesh.height = height
		add(mat, mesh, Transform3D(Basis.from_scale(scale), pos))

	func commit_into(parent: Node3D, prefix: String, range_end: float, cast_shadow: bool = false) -> int:
		var count := 0
		for mat in order:
			var st: SurfaceTool = tools[mat]
			var mesh := st.commit()
			if mesh == null:
				continue
			var node := MeshInstance3D.new()
			node.name = "%s_%d" % [prefix, count]
			node.mesh = mesh
			node.material_override = mat
			node.visibility_range_end = range_end
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(node)
			count += 1
		return count

func _ready() -> void:
	var steel := material(Color("536875"), 0.6)
	var dark_steel := material(Color("3c4a54"), 0.7)
	var concrete := material(Color("626663"))
	var road := material(Color("303c40"))
	var marking := material(DEFAULT_COLORS.marking)
	var grass := material(DEFAULT_COLORS.grass)
	var grass_far := material(DEFAULT_COLORS.grass.darkened(0.22))
	var rock_mat := material(DEFAULT_COLORS.rock, 0.05, 0.85)
	var hazard := material(Color("d6a23c"))
	var light_mat := glow_material(DEFAULT_COLORS.light, 1.8)
	var red_light := glow_material(Color(1.0, 0.28, 0.18), 2.2)
	var accent_a := material(DEFAULT_COLORS.platform_a)
	var accent_b := material(DEFAULT_COLORS.platform_b)
	var parent := get_parent()
	var site: Node3D = parent.get_node_or_null("LaunchSite")
	if site == null:
		return
	var coast_mats := _build_coast(site)
	var site_batch := MeshBatch.new()

	# --- Launch complex ground plane, road and fence ---
	site_batch.add_box(road, Vector3(-105, 0.12, 70), Vector3(280, 0.12, 15))
	site_batch.add_box(concrete, Vector3(-70, 0.14, 0), Vector3(140, 0.15, 90))
	for i in 20:
		site_batch.add_box(marking, Vector3(-240 + i * 14, 0.22, 70), Vector3(6, 0.08, 0.35))
	for z in [-65, 95]:
		for i in 25:
			site_batch.add_box(steel, Vector3(-250 + i * 12, 2, z), Vector3(0.2, 4, 0.2))
		site_batch.add_box(steel, Vector3(-106, 1.2, z), Vector3(290, 0.12, 0.12))
		site_batch.add_box(steel, Vector3(-106, 3, z), Vector3(290, 0.12, 0.12))

	# --- Tower bracing and service arms ---
	for y in range(10, 140, 10):
		site_batch.add_box(marking, Vector3(-22, y, 0), Vector3(13, 0.6, 13))
		for z in [-6.1, 6.1]:
			site_batch.add_box(steel, Vector3(-22, y - 5, z), Vector3(0.5, 15, 0.5), 0.8)
	for z in [-38, -34, -30]:
		site_batch.add_box(steel, Vector3(-45, 1.2, z), Vector3(80, 0.6, 0.6))
	site_batch.add_box(steel, Vector3(17, 1, 0), Vector3(12, 2, 18))

	# --- Flame trench shadow and hazard apron around the mount ---
	site_batch.add_box(dark_steel, Vector3(0, 0.235, 0), Vector3(19, 0.03, 19))
	site_batch.add_box(hazard, Vector3(0, 0.25, 10.6), Vector3(20, 0.04, 0.5))
	site_batch.add_box(hazard, Vector3(-10.6, 0.25, 0), Vector3(0.5, 0.04, 20))

	# --- Lightning protection masts with red warning lights ---
	for corner in [Vector3(-13, 0, -13), Vector3(-13, 0, 13), Vector3(-31, 0, -13), Vector3(-31, 0, 13)]:
		site_batch.add_box(steel, corner + Vector3(0, 74, 0), Vector3(0.45, 148, 0.45))
		site_batch.add_box(red_light, corner + Vector3(0, 149.2, 0), Vector3(1.2, 0.9, 1.2))

	# --- Floodlight poles around the pad ---
	for pole in [Vector2(-62, 58), Vector2(-62, -58), Vector2(-12, 54), Vector2(-12, -54), Vector2(-98, 32), Vector2(-98, -32)]:
		var px: float = pole.x
		var pz: float = pole.y
		site_batch.add_box(steel, Vector3(px, 6.5, pz), Vector3(0.4, 13, 0.4))
		site_batch.add_box(light_mat, Vector3(px, 13.3, pz), Vector3(2.6, 0.5, 0.8))

	# --- Support buildings, vertical tanks and pipes ---
	site_batch.add_box(concrete, Vector3(-152, 3.2, -42), Vector3(26, 6.4, 14))
	site_batch.add_box(dark_steel, Vector3(-152, 7.06, -42), Vector3(26.6, 0.3, 14.6))
	site_batch.add_box(light_mat, Vector3(-152, 4.0, -34.6), Vector3(6, 2.4, 0.3))
	site_batch.add_box(steel, Vector3(-186, 2.6, 52), Vector3(18, 5.2, 11))
	site_batch.add_cylinder(steel, Vector3(-72, 2.4, -68), 2.2, 9.0)
	site_batch.add_cylinder(steel, Vector3(-65, 2.4, -68), 2.2, 9.0)
	site_batch.add_box(steel, Vector3(-86, 0.9, -48), Vector3(30, 0.5, 0.7))

	# --- Low-poly bushes and rocks near the shoreline (dropped past 300 m) ---
	for i in 14:
		var angle := 0.35 + i * 0.41
		var rx := 40.0 + sin(angle * 2.3) * 240.0
		var rz := cos(angle * 1.7) * 520.0 + sin(i * 5.1) * 60.0
		if Vector2(rx, rz).length() > DETAIL_RANGE:
			continue
		var rsize := 1.6 + fmod(absf(sin(i * 2.7)) * 3.4, 3.0)
		site_batch.add_sphere(grass if i % 3 == 0 else rock_mat, Vector3(rx, rsize * 0.35, rz), rsize, rsize * 1.5, 7, 4, Vector3(1.0, 0.7, 1.0))

	# --- Distant and nearer low-poly hills ---
	for i in 12:
		var pos := Vector3(-300 - i * 100, -20, sin(i * 1.7) * 650)
		site_batch.add_sphere(grass_far, pos, 70.0 + i * 4, (70.0 + i * 4) * 1.5, 12, 6)
	for i in 6:
		var hx := -360.0 - i * 85.0
		var hz := sin(i * 2.1 + 0.7) * 480.0
		var hr := 34.0 + (i % 3) * 9.0
		site_batch.add_sphere(grass, Vector3(hx, -14, hz), hr, hr * 1.5, 12, 6)
	site_batch.commit_into(site, "SiteDetails", 6000.0)

	# --- Ocean platforms: merged markings, deck lights, labels ---
	for name in ["PlatformA", "PlatformB"]:
		var platform: Node3D = parent.get_node_or_null(name)
		if platform == null:
			continue
		var color_mat: Material = accent_a if name == "PlatformA" else accent_b
		var batch := MeshBatch.new()
		for x in [-39, 39]:
			batch.add_box(color_mat, Vector3(x, 2.1, 0), Vector3(0.6, 0.1, 44))
		for z in [-21, 21]:
			batch.add_box(color_mat, Vector3(0, 2.1, z), Vector3(78, 0.1, 0.6))
		batch.add_box(steel, Vector3(-32, 5, 12), Vector3(9, 6, 12))
		batch.add_box(dark_steel, Vector3(-32, 8.2, 12), Vector3(9.8, 0.4, 12.8))
		batch.add_box(steel, Vector3(33, 5.5, -14), Vector3(1.4, 7, 1.4))
		batch.add_box(light_mat, Vector3(33, 9.2, -14), Vector3(2.4, 0.4, 2.4))
		for cx in [-35.0, 35.0]:
			for cz in [-18.0, 18.0]:
				batch.add_box(color_mat, Vector3(cx, 2.22, cz), Vector3(1.3, 0.22, 1.3))
		batch.add_box(hazard, Vector3(0, 2.2, 15.5), Vector3(62, 0.06, 0.4))
		batch.add_box(hazard, Vector3(0, 2.2, -15.5), Vector3(62, 0.06, 0.4))
		batch.commit_into(platform, "PlatformDetails", 4000.0)
		var label := Label3D.new()
		label.text = "A / BOOSTER" if name == "PlatformA" else "B / SHIP"
		label.position = Vector3(0, 2.2, 12)
		label.rotation_degrees.x = -90
		label.pixel_size = 0.12
		label.font_size = 64
		platform.add_child(label)

	# --- Simple flat cloud layer: one merged mesh, direct child of Scenery so quality can toggle it ---
	var cloudmat := material(DEFAULT_COLORS.cloud, 0.0, 1.0)
	var cloud_batch := MeshBatch.new()
	for i in 14:
		var ang := i * 2.399
		var dist := 1400.0 + fmod(i * 733.0, 4200.0)
		var cx := cos(ang) * dist
		var cz := sin(ang) * dist
		var cy := 1500.0 + float(i % 4) * 180.0
		var cw := 420.0 + fmod(i * 197.0, 520.0)
		var cd := 260.0 + fmod(i * 131.0, 320.0)
		cloud_batch.add_box(cloudmat, Vector3(cx, cy, cz), Vector3(cw, 14.0, cd))
	cloud_batch.commit_into(self, "CloudLayer", 30000.0)

	theme_materials = {
		"grass": grass,
		"grass_far": grass_far,
		"coast": coast_mats.get("coast"),
		"beach": coast_mats.get("beach"),
		"cloud": cloudmat,
		"platform_a": accent_a,
		"platform_b": accent_b,
		"marking": marking,
		"rock": rock_mat,
		"light": light_mat,
	}
	set_meta("theme_materials", theme_materials)

func _build_coast(site: Node3D) -> Dictionary:
	var result := {}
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
			for v in [Vector3(inner0, 0.08, z0), Vector3(outer0, 0.08, z0), Vector3(outer1, 0.08, z1), Vector3(inner0, 0.08, z0), Vector3(outer1, 0.08, z1), Vector3(inner1, 0.08, z1)]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(v)
		var terrain := MeshInstance3D.new()
		terrain.mesh = surface.commit()
		var mat := material(DEFAULT_COLORS.beach if beach else DEFAULT_COLORS.coast)
		mat.roughness = 0.85
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		terrain.material_override = mat
		site.add_child(terrain)
		result["beach" if beach else "coast"] = mat
	return result
