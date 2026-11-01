class_name PlanetGlobe
extends RefCounted
## Equirectangular texture: longitude=0 on +X, north on inertial +Z, matching surface frames.
static func build(radius: float) -> ArrayMesh:
	var vertices := PackedVector3Array(); var normals := PackedVector3Array(); var uv := PackedVector2Array(); var indices := PackedInt32Array()
	const COLUMNS := 256
	const ROWS := 128
	for y in ROWS+1:
		var latitude := PI/2-PI*y/ROWS
		for x in COLUMNS+1:
			var longitude := TAU*x/COLUMNS-PI
			var normal := Vector3(cos(latitude)*cos(longitude),cos(latitude)*sin(longitude),sin(latitude))
			vertices.append(normal*radius); normals.append(normal); uv.append(Vector2(float(x)/COLUMNS,float(y)/ROWS))
	for y in ROWS:
		for x in COLUMNS:
			var a := y*(COLUMNS+1)+x
			indices.append_array(PackedInt32Array([a,a+1,a+COLUMNS+1,a+1,a+COLUMNS+2,a+COLUMNS+1]))
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices; arrays[Mesh.ARRAY_NORMAL] = normals; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
