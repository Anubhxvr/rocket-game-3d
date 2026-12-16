extends Node3D
## Local coastal launch-site scenery and platform dressing. All geometry is built
## once in _ready() and merged per material so runtime flight adds no nodes.
## Ground, sea, coast, beach and foam are drawn by the curved ground shader
## (LaunchSite/Terrain/Ocean); clouds live in the sky shader. This script adds the
## launch pad, tower lattice, tank farm, warm floodlights, coastal rocks/trees and
## the distant hills under Scenery. PlanetTheme updates the shared materials via
## the "theme_materials" metadata.

const DEFAULT_COLORS := {
	"grass": Color("56694a"),
	"coast": Color("4e674b"),
	"beach": Color("b4ac88"),
	"platform_a": Color("52cddd"),
	"platform_b": Color("f2ae61"),
	"marking": Color("d6c28d"),
	"rock": Color("6b6760"),
	"light": Color(0.95, 0.97, 1.0),
}

## Tiny props farther than this from the pad are dropped.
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

## Earth coastline (must match coast_x() in assets/ground.gdshader).
static func coast_x(z: float) -> float:
	return 45.0 + 60.0 * sin(z * 0.0045) + 24.0 * sin(z * 0.013 + 1.3) + 8.0 * sin(z * 0.031 + 0.4)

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

	func add_box(mat: Material, pos: Vector3, size: Vector3, rot_z: float = 0.0, rot_y: float = 0.0) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		var basis := Basis.IDENTITY
		if rot_z != 0.0:
			basis = Basis(Vector3(0, 0, 1), rot_z)
		if rot_y != 0.0:
			basis = Basis(Vector3(0, 1, 0), rot_y) * basis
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

	func add_cone(mat: Material, pos: Vector3, bottom_radius: float, height: float, segments: int = 7) -> void:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.15
		mesh.bottom_radius = bottom_radius
		mesh.height = height
		mesh.radial_segments = segments
		mesh.rings = 1
		add(mat, mesh, Transform3D(Basis.IDENTITY, pos))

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
	# Warm steel, concrete and floodlight materials for the pad and tower.
	var steel := material(Color("4d5c66"), 0.72, 0.34)
	var dark_steel := material(Color("2f3a42"), 0.78, 0.42)
	var concrete := material(Color("77705f"), 0.04, 0.88)
	var pad_concrete := material(Color("7d7565"), 0.02, 0.86)
	var road := material(Color("31383c"), 0.05, 0.82)
	var marking := material(DEFAULT_COLORS.marking, 0.1, 0.6)
	var grass := material(DEFAULT_COLORS.grass, 0.0, 0.9)
	var grass_far := material(DEFAULT_COLORS.grass.darkened(0.22), 0.0, 0.92)
	var rock_mat := material(DEFAULT_COLORS.rock, 0.04, 0.86)
	var hazard := material(Color("e0a63a"), 0.12, 0.55)
	var warm_light := glow_material(Color(1.0, 0.80, 0.50), 2.2)
	var light_mat := glow_material(DEFAULT_COLORS.light, 1.6)
	var red_light := glow_material(Color(1.0, 0.32, 0.18), 2.4)
	var accent_a := material(DEFAULT_COLORS.platform_a, 0.15, 0.5)
	var accent_b := material(DEFAULT_COLORS.platform_b, 0.15, 0.5)
	var coast_mat := material(DEFAULT_COLORS.coast, 0.0, 0.9)
	var beach_mat := material(DEFAULT_COLORS.beach, 0.0, 0.9)
	var parent := get_parent()
	var site: Node3D = parent.get_node_or_null("LaunchSite")
	if site == null:
		return
	var terrain := site.get_node_or_null("Terrain")
	if terrain:
		for old_name in ["CoastLand", "Beach"]:
			var old_node := terrain.get_node_or_null(old_name)
			if old_node is Node3D:
				(old_node as Node3D).visible = false

	var site_batch := MeshBatch.new()

	# --- Launch complex apron, road, fence and markings ---
	site_batch.add_box(road, Vector3(-105, 0.12, 70), Vector3(280, 0.12, 15))
	site_batch.add_box(concrete, Vector3(-70, 0.14, 0), Vector3(140, 0.15, 90))
	for i in 20:
		site_batch.add_box(marking, Vector3(-240 + i * 14, 0.22, 70), Vector3(6, 0.08, 0.35))
	for z in [-65, 95]:
		for i in 25:
			site_batch.add_box(steel, Vector3(-250 + i * 12, 2, z), Vector3(0.2, 4, 0.2))
		site_batch.add_box(steel, Vector3(-106, 1.2, z), Vector3(290, 0.12, 0.12))
		site_batch.add_box(steel, Vector3(-106, 3, z), Vector3(290, 0.12, 0.12))
	# Concrete pads under the tank farm and service buildings.
	site_batch.add_box(concrete, Vector3(-72, 0.15, -45), Vector3(72, 0.18, 28))
	site_batch.add_box(concrete, Vector3(-152, 0.15, -42), Vector3(32, 0.18, 20))
	site_batch.add_box(concrete, Vector3(-186, 0.15, 52), Vector3(24, 0.18, 17))

	# --- Flame trench shadow and hazard apron around the mount ---
	site_batch.add_box(dark_steel, Vector3(0, 0.235, 0), Vector3(19, 0.03, 19))
	for side in [-12.2, 12.2]:
		site_batch.add_box(hazard, Vector3(side, 0.25, 0), Vector3(0.5, 0.04, 22))
		site_batch.add_box(hazard, Vector3(0, 0.25, side), Vector3(22, 0.04, 0.5))
	# Flame trench deflectors on the seaward side (+X) so launch smoke blows out over the pad.
	site_batch.add_box(dark_steel, Vector3(14.5, 1.1, 0), Vector3(3.5, 2.2, 13), 0.0, 0.0)
	site_batch.add_box(steel, Vector3(14.0, 2.25, 0), Vector3(4.4, 0.25, 14))

	# --- Lightning protection masts with red warning lights ---
	for corner in [Vector3(-13, 0, -13), Vector3(-13, 0, 13), Vector3(-31, 0, -13), Vector3(-31, 0, 13)]:
		site_batch.add_box(steel, corner + Vector3(0, 74, 0), Vector3(0.45, 148, 0.45))
		site_batch.add_box(red_light, corner + Vector3(0, 149.2, 0), Vector3(1.2, 0.9, 1.2))

	# --- Warm floodlight poles around the pad ---
	for pole in [Vector2(-62, 58), Vector2(-62, -58), Vector2(-12, 54), Vector2(-12, -54), Vector2(-98, 32), Vector2(-98, -32)]:
		var px: float = pole.x
		var pz: float = pole.y
		site_batch.add_box(steel, Vector3(px, 6.5, pz), Vector3(0.4, 13, 0.4))
		site_batch.add_box(warm_light, Vector3(px, 13.3, pz), Vector3(2.8, 0.55, 0.9))
		site_batch.add_box(dark_steel, Vector3(px, 12.8, pz), Vector3(3.2, 0.3, 1.2))

	# --- Support buildings, vertical tanks, pipes and service structures ---
	site_batch.add_box(concrete, Vector3(-152, 3.2, -42), Vector3(26, 6.4, 14))
	site_batch.add_box(dark_steel, Vector3(-152, 7.06, -42), Vector3(26.6, 0.3, 14.6))
	site_batch.add_box(warm_light, Vector3(-152, 4.0, -34.6), Vector3(6, 2.4, 0.3))
	site_batch.add_box(steel, Vector3(-186, 2.6, 52), Vector3(18, 5.2, 11))
	site_batch.add_box(dark_steel, Vector3(-186, 5.35, 52), Vector3(18.6, 0.3, 11.6))
	site_batch.add_cylinder(steel, Vector3(-72, 2.4, -68), 2.2, 9.0)
	site_batch.add_cylinder(steel, Vector3(-65, 2.4, -68), 2.2, 9.0)
	site_batch.add_box(steel, Vector3(-86, 0.9, -48), Vector3(30, 0.5, 0.7))
	site_batch.add_box(steel, Vector3(-86, 0.9, -40), Vector3(30, 0.5, 0.7))
	# Water tower for the deluge system (storm-cloud white) with a warm obstruction lamp.
	site_batch.add_cylinder(steel, Vector3(66, 14, 46), 0.6, 28.0, 10)
	site_batch.add_cylinder(marking, Vector3(66, 29, 46), 4.6, 6.5, 14)
	site_batch.add_box(red_light, Vector3(66, 32.8, 46), Vector3(0.8, 0.8, 0.8))

	# --- Coastal rocks, cliffs and trees on the land side of the shoreline ---
	for i in 22:
		var rz_prop := -380.0 + i * 36.0 + sin(i * 2.7) * 14.0
		var shore := coast_x(rz_prop)
		var rx_prop := shore - 8.0 - fmod(i * 7.3, 26.0)
		var rsize := 2.2 + fmod(i * 1.9, 4.8)
		if Vector2(rx_prop, rz_prop).length() > DETAIL_RANGE * 3.5:
			site_batch.add_sphere(rock_mat, Vector3(rx_prop, rsize * 0.28, rz_prop), rsize, rsize * 1.5, 7, 4, Vector3(1.0, 0.72, 1.0))
		else:
			site_batch.add_sphere(rock_mat, Vector3(rx_prop, rsize * 0.28, rz_prop), rsize, rsize * 1.5, 7, 4, Vector3(1.0, 0.72, 1.0))
	for i in 34:
		var tz := -420.0 + i * 24.0 + sin(i * 1.31) * 11.0
		var shore_t := coast_x(tz)
		var tx := shore_t - 34.0 - fmod(i * 17.0, 190.0)
		if Vector2(tx, tz).length() < 95.0:
			continue
		if tx > -260.0 and tx < 58.0 and absf(tz) < 90.0:
			continue
		var th := 4.5 + fmod(i * 2.13, 4.5)
		var far_thin := Vector2(tx, tz).length() > DETAIL_RANGE
		if far_thin:
			continue
		site_batch.add_cone(grass if i % 3 != 0 else grass_far, Vector3(tx, th * 0.5 + 1.2, tz), 1.2 + th * 0.22, th * 1.2, 7)
		site_batch.add_box(dark_steel, Vector3(tx, 0.9, tz), Vector3(0.45, 1.8, 0.45))
	for i in 12:
		var bush_x := coast_x(float(i) * 23.0 - 80.0) - 20.0 - fmod(i * 9.0, 70.0)
		var bush_z := float(i) * 23.0 - 80.0
		if Vector2(bush_x, bush_z).length() < 35.0:
			continue
		var bsize := 1.5 + fmod(i * 1.3, 2.0)
		site_batch.add_sphere(grass, Vector3(bush_x, bsize * 0.45, bush_z), bsize, bsize * 1.5, 7, 4, Vector3(1.0, 0.75, 1.0))
	site_batch.commit_into(site, "SiteDetails", 6000.0)

	# --- Pad apron directly under the mount (casts shadow with the pad) ---
	var mount := site.get_node_or_null("Mount") as Node3D
	if mount:
		var apron_batch := MeshBatch.new()
		apron_batch.add_box(pad_concrete, Vector3(0, 2.56, 0), Vector3(28, 0.10, 28))
		apron_batch.commit_into(mount, "PadApron", 6000.0, true)
		mount.add_to_group("shadow_caster")

	# --- Tower lattice frame: columns, ring platforms, cross-bracing and service arms ---
	var tower := site.get_node_or_null("Tower") as Node3D
	if tower:
		var frame := MeshBatch.new()
		for cx in [-5.6, 5.6]:
			for cz in [-5.6, 5.6]:
				frame.add_box(steel, Vector3(cx, 0.0, cz), Vector3(0.75, 140.0, 0.75))
		for y in range(-62, 71, 14):
			frame.add_box(dark_steel, Vector3(0, float(y), 0), Vector3(13.5, 0.55, 13.5))
			frame.add_box(marking, Vector3(0, float(y) + 0.55, 6.9), Vector3(11.0, 0.22, 0.25))
			frame.add_box(marking, Vector3(0, float(y) + 0.55, -6.9), Vector3(11.0, 0.22, 0.25))
		for i in 9:
			var yb := -62.0 + float(i) * 14.0 + 7.0
			for sz in [-6.05, 6.05]:
				frame.add_box(steel, Vector3(0, yb, sz), Vector3(19.0, 0.55, 0.55), 0.62)
				frame.add_box(steel, Vector3(0, yb + 3.0, sz), Vector3(19.0, 0.55, 0.55), -0.62)
			for sx in [-6.05, 6.05]:
				frame.add_box(steel, Vector3(sx, yb, 0), Vector3(0.55, 0.55, 19.0), 0.0, 0.0)
		# Service arms reaching toward the rocket and a warm-lit work platform near the top.
		for y_arm in [21.0, 44.0, 57.0]:
			frame.add_box(marking, Vector3(11.5, y_arm, 0), Vector3(17.0, 1.0, 4.6))
			frame.add_box(steel, Vector3(19.5, y_arm - 0.9, 0), Vector3(0.6, 1.4, 4.2))
		frame.add_box(dark_steel, Vector3(0, 65.0, 0), Vector3(16.0, 0.35, 16.0))
		frame.add_box(warm_light, Vector3(8.2, 64.4, 8.2), Vector3(0.9, 0.5, 0.9))
		frame.add_box(warm_light, Vector3(-8.2, 64.4, -8.2), Vector3(0.9, 0.5, 0.9))
		frame.commit_into(tower, "TowerFrame", 7000.0, true)
		tower.add_to_group("shadow_caster")

	# --- Ocean platforms: merged markings, deck lights, labels ---
	for pname in ["PlatformA", "PlatformB"]:
		var platform: Node3D = parent.get_node_or_null(pname)
		if platform == null:
			continue
		var color_mat: Material = accent_a if pname == "PlatformA" else accent_b
		var batch := MeshBatch.new()
		for x in [-39, 39]:
			batch.add_box(color_mat, Vector3(x, 2.1, 0), Vector3(0.6, 0.1, 44))
		for z in [-21, 21]:
			batch.add_box(color_mat, Vector3(0, 2.1, z), Vector3(78, 0.1, 0.6))
		batch.add_box(steel, Vector3(-32, 5, 12), Vector3(9, 6, 12))
		batch.add_box(dark_steel, Vector3(-32, 8.2, 12), Vector3(9.8, 0.4, 12.8))
		batch.add_box(steel, Vector3(33, 5.5, -14), Vector3(1.4, 7, 1.4))
		batch.add_box(warm_light, Vector3(33, 9.2, -14), Vector3(2.4, 0.4, 2.4))
		for cx in [-35.0, 35.0]:
			for cz in [-18.0, 18.0]:
				batch.add_box(color_mat, Vector3(cx, 2.22, cz), Vector3(1.3, 0.22, 1.3))
		batch.add_box(hazard, Vector3(0, 2.2, 15.5), Vector3(62, 0.06, 0.4))
		batch.add_box(hazard, Vector3(0, 2.2, -15.5), Vector3(62, 0.06, 0.4))
		batch.commit_into(platform, "PlatformDetails", 4000.0)
		var label := Label3D.new()
		label.text = "A / BOOSTER" if pname == "PlatformA" else "B / SHIP"
		label.position = Vector3(0, 2.2, 12)
		label.rotation_degrees.x = -90
		label.pixel_size = 0.12
		label.font_size = 64
		platform.add_child(label)

	# --- Distant hills live under Scenery (two merged meshes) ---
	var far_batch := MeshBatch.new()
	for i in 12:
		var pos := Vector3(-300 - i * 100, -20, sin(i * 1.7) * 650)
		far_batch.add_sphere(grass_far, pos, 70.0 + i * 4, (70.0 + i * 4) * 1.5, 12, 6)
	far_batch.commit_into(self, "FarHills", 9000.0)
	var near_batch := MeshBatch.new()
	for i in 6:
		var hx := -360.0 - i * 85.0
		var hz := sin(i * 2.1 + 0.7) * 480.0
		var hr := 34.0 + (i % 3) * 9.0
		near_batch.add_sphere(grass, Vector3(hx, -14, hz), hr, hr * 1.5, 12, 6)
	near_batch.commit_into(self, "NearHills", 6000.0)

	theme_materials = {
		"grass": grass,
		"grass_far": grass_far,
		"coast": coast_mat,
		"beach": beach_mat,
		"platform_a": accent_a,
		"platform_b": accent_b,
		"marking": marking,
		"rock": rock_mat,
		"light": warm_light,
	}
	set_meta("theme_materials", theme_materials)
