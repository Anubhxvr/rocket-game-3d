class_name CraftContactBody
extends RefCounted
## Round 41: build contact shapes from the target's drawn body meshes.
## Tanks stay cylinders, the nose stays tapered, fins and flaps stay boxes.
## No fixed box and no saved-design cache comparison.

const SECTION_MESHES := ["TankBody", "MainBarrel", "InterstageRing"]
const NOSE_MESHES := ["NoseCone"]
const FIN_FLAPS := ["FlapLeft", "FlapRight", "AftLeft", "AftRight"]


static func _is_fin(node_name: String) -> bool:
	return node_name.begins_with("Fin") or node_name in FIN_FLAPS


static func _shape_kind(node_name: String) -> String:
	if node_name in SECTION_MESHES:
		return "cylinder"
	if node_name in NOSE_MESHES:
		return "nose"
	if _is_fin(node_name):
		return "box"
	return ""


static func _orthonormal_basis(b: Basis) -> Basis:
	var y := b.y.normalized()
	var x := b.x - y * b.x.dot(y)
	if x.length_squared() < 0.000001:
		x = b.x.normalized() if b.x.length_squared() > 0.000001 else Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)


## Collect one descriptor for every body section and every fin or flap.
static func descriptors(body: RigidBody3D) -> Array:
	var out: Array = []
	var visuals := body.get_node_or_null("Visuals") as Node3D
	if visuals == null:
		return out
	var inv := body.global_transform.affine_inverse()
	for raw in visuals.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := raw as MeshInstance3D
		var mesh := mesh_node.mesh
		var n := str(mesh_node.name)
		var kind := _shape_kind(n)
		if kind == "" or mesh == null:
			continue
		var rel := inv * mesh_node.global_transform
		var clean_basis := _orthonormal_basis(rel.basis)
		var scale_x := rel.basis.x.length()
		var scale_y := rel.basis.y.length()
		var scale_z := rel.basis.z.length()
		var row := {
			"name": n, "kind": kind, "node_path": str(body.get_path_to(mesh_node)),
			"local_transform": Transform3D(clean_basis, rel.origin),
		}
		if kind == "cylinder" and mesh is CylinderMesh:
			var cm := mesh as CylinderMesh
			row["radius"] = maxf(cm.top_radius, cm.bottom_radius) * maxf(scale_x, scale_z)
			row["height"] = cm.height * scale_y
		elif kind == "nose" and mesh is CylinderMesh:
			var nm := mesh as CylinderMesh
			row["bottom_radius"] = nm.bottom_radius * maxf(scale_x, scale_z)
			row["top_radius"] = nm.top_radius * maxf(scale_x, scale_z)
			row["height"] = nm.height * scale_y
		elif kind == "box" and mesh is BoxMesh:
			var bm := mesh as BoxMesh
			row["size"] = Vector3(bm.size.x * scale_x, bm.size.y * scale_y, bm.size.z * scale_z)
		else:
			continue
		out.append(row)
	return out


static func _make_shape(row: Dictionary) -> Shape3D:
	match str(row.kind):
		"cylinder":
			var cyl := CylinderShape3D.new()
			cyl.radius = maxf(0.001, float(row.radius))
			cyl.height = maxf(0.001, float(row.height))
			return cyl
		"nose":
			var bottom := maxf(0.001, float(row.bottom_radius))
			var top := maxf(0.001, float(row.top_radius))
			var hh := maxf(0.001, float(row.height)) * 0.5
			# A true tapered solid, not a box or a full-radius cylinder.
			var points := PackedVector3Array()
			var sides := 24
			for i in sides:
				var a := TAU * float(i) / float(sides)
				points.append(Vector3(cos(a) * bottom, -hh, sin(a) * bottom))
				points.append(Vector3(cos(a) * top, hh, sin(a) * top))
			var cone := ConvexPolygonShape3D.new()
			cone.points = points
			return cone
		"box":
			var box := BoxShape3D.new()
			box.size = row.size
			return box
	return null


## Remove the scene's generic collider and add one real shape per source mesh.
static func apply_to(body: RigidBody3D) -> Array:
	if body == null or not is_instance_valid(body):
		return []
	for raw in body.get_children():
		if raw is CollisionShape3D:
			body.remove_child(raw)
			raw.queue_free()
	var built: Array = []
	var rows := descriptors(body)
	var index := 0
	for raw in rows:
		var row: Dictionary = raw
		var shape := _make_shape(row)
		if shape == null:
			continue
		var cs := CollisionShape3D.new()
		cs.name = "Contact_%s_%d" % [str(row.name), index]
		cs.transform = row.local_transform
		cs.shape = shape
		cs.set_meta("contact_kind", str(row.kind))
		cs.set_meta("contact_section", str(row.name))
		cs.set_meta("contact_node_path", str(row.node_path))
		cs.set_meta("contact_radius", float(row.get("radius", row.get("top_radius", row.get("bottom_radius", 0.0)))))
		body.add_child(cs)
		built.append(cs)
		index += 1
	body.set_meta("contact_shape_count", built.size())
	return built


static func shape_local_aabb(cs: CollisionShape3D) -> AABB:
	var shape := cs.shape
	if shape is BoxShape3D:
		var half := (shape as BoxShape3D).size * 0.5
		return AABB(-half, (shape as BoxShape3D).size)
	if shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		return AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	if shape is ConvexPolygonShape3D:
		var pts := (shape as ConvexPolygonShape3D).points
		if pts.size() == 0:
			return AABB()
		var box := AABB(pts[0], Vector3.ZERO)
		for p in pts:
			box = box.expand(p)
		return box
	return AABB()


## Measured shape error per drawn section, in world space. Tolerance is the
## larger of 0.05 m or 1 percent of that section's radius.
static func measure_sections(body: RigidBody3D) -> Array:
	var out: Array = []
	for raw in body.get_children():
		if not (raw is CollisionShape3D):
			continue
		var cs := raw as CollisionShape3D
		if not cs.has_meta("contact_section"):
			continue
		var mesh_node := body.get_node_or_null(str(cs.get_meta("contact_node_path"))) as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var visual_aabb: AABB = mesh_node.global_transform * mesh_node.mesh.get_aabb()
		var collider_aabb: AABB = cs.global_transform * shape_local_aabb(cs)
		var err_min := (collider_aabb.position - visual_aabb.position).abs()
		var err_max := (collider_aabb.end - visual_aabb.end).abs()
		var err := maxf(maxf(err_min.x, err_min.y), maxf(err_min.z, maxf(err_max.x, maxf(err_max.y, err_max.z))))
		var radius := float(cs.get_meta("contact_radius", 0.0))
		var tolerance := maxf(0.05, 0.01 * radius)
		out.append({
			"name": str(cs.get_meta("contact_section")),
			"kind": "tapered_convex" if cs.shape is ConvexPolygonShape3D else ("cylinder" if cs.shape is CylinderShape3D else "box"),
			"radius": radius, "error_m": err, "tolerance_m": tolerance,
			"pass": err <= tolerance,
			"collider_aabb": [collider_aabb.position, collider_aabb.end],
			"visual_aabb": [visual_aabb.position, visual_aabb.end],
		})
	return out


## World-space port face from the drawn nose tip. Axis points out of the nose.
static func port_face_pose(body: RigidBody3D) -> Dictionary:
	var nose := body.get_node_or_null("Visuals/ShipSection/NoseCone") as MeshInstance3D
	if nose == null:
		nose = body.get_node_or_null("Visuals/NoseCone") as MeshInstance3D
	if nose == null:
		for raw in body.find_children("NoseCone", "MeshInstance3D", true, false):
			nose = raw as MeshInstance3D
			break
	if nose == null or not (nose.mesh is CylinderMesh):
		return {}
	var mesh := nose.mesh as CylinderMesh
	var local_tip := Vector3(0.0, mesh.height * 0.5, 0.0)
	var tip: Vector3 = nose.global_transform * local_tip
	var axis: Vector3 = nose.global_transform.basis.y.normalized()
	return {"position": tip, "axis": axis, "radius": mesh.top_radius * maxf(nose.global_transform.basis.x.length(), nose.global_transform.basis.z.length())}
