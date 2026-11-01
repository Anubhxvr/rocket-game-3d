class_name LandingTerrain
extends StaticBody3D
## Scanner and collision share the same sampled terrain. No hidden landing platform.
const CELLS := 257
const SPACING := 64.0
var world_body := "Mars"
var surface_frame: SurfaceFrame
var scan_epoch := 0.0
var assigned_vehicle_name := "Ship"
var deck_size := Vector2(50,50)
var landing_target := Vector3.ZERO
var noise := FastNoiseLite.new()
var heights := PackedFloat32Array()
func _init() -> void:
	noise.seed = 42179
	noise.frequency = 0.0011
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.45
func height_at(x: float, z: float) -> float:
	return 220*noise.get_noise_2d(x,z)+380*exp(-pow((x-4200)/1700,2)-pow((z+2800)/2200,2))
func surface_height(x: float, z: float) -> float:
	# Piecewise-linear height of the same triangles used by rendering and collision.
	var gx := x/SPACING+(CELLS-1)*0.5
	var gz := z/SPACING+(CELLS-1)*0.5
	var ix := floorf(gx); var iz := floorf(gz)
	var u := gx-ix; var v := gz-iz
	var px := (ix-(CELLS-1)*0.5)*SPACING
	var pz := (iz-(CELLS-1)*0.5)*SPACING
	var h00 := height_at(px,pz); var h10 := height_at(px+SPACING,pz)
	var h01 := height_at(px,pz+SPACING); var h11 := height_at(px+SPACING,pz+SPACING)
	return h00+(h10-h00)*u+(h01-h00)*v if u+v <= 1 else h11+(h01-h11)*(1-u)+(h10-h11)*(1-v)
func scan(center: Vector3, reach: float = 1500) -> Dictionary:
	var result := _scan_grid(center,reach,64)
	# A translated coarse grid can miss a small safe patch between its samples.
	# Refine only a failed survey; slope, clearance and roughness limits stay identical.
	if result.is_empty(): result = _scan_grid(center,reach,16)
	if not result.is_empty(): landing_target = result.position
	return result

func _scan_grid(center: Vector3, reach: float, spacing: int) -> Dictionary:
	var best := INF
	var result := {}
	for x in range(-int(reach),int(reach)+1,spacing):
		for z in range(-int(reach),int(reach)+1,spacing):
			var p := Vector3(center.x+x,0,center.z+z)
			if absf(p.x) > 7500 or absf(p.z) > 7500 or Vector2(x,z).length() > reach: continue
			p.y = surface_height(p.x,p.z)
			var gx := (surface_height(p.x+25,p.z)-surface_height(p.x-25,p.z))/50
			var gz := (surface_height(p.x,p.z+25)-surface_height(p.x,p.z-25))/50
			var slope := atan(sqrt(gx*gx+gz*gz))
			if slope > deg_to_rad(5): continue
			var variation := 0.0
			for i in 12:
				var angle := TAU*i/12
				variation = maxf(variation,absf(surface_height(p.x+cos(angle)*25,p.z+sin(angle)*25)-(p.y+gx*cos(angle)*25+gz*sin(angle)*25)))
			if variation > 0.55: continue
			if world_body == "Earth" and surface_frame:
				var inertial := surface_frame.to_inertial(p,Vector3.ZERO,scan_epoch)
				if not EarthLandingPlanner.safe_land(Vector3(inertial.x,inertial.y,inertial.z),scan_epoch,1000): continue
			var score := Vector2(x,z).length()+variation*300
			if score < best:
				best = score
				result = {"position":p,"variation":variation,"clearance_radius":25.0,"samples":12,"slope":rad_to_deg(slope),"normal":Vector3(-gx,1,-gz).normalized()}
	return result
func get_deck_target_position() -> Vector3: return landing_target
func build() -> void:
	collision_layer = 1
	collision_mask = 2
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	heights.resize(CELLS*CELLS)
	for z in CELLS:
		for x in CELLS:
			var px := (x-(CELLS-1)*0.5)*SPACING
			var pz := (z-(CELLS-1)*0.5)*SPACING
			var height := height_at(px,pz)
			heights[z*CELLS+x] = height
			vertices.append(Vector3(px,height,pz))
			normals.append(Vector3(height_at(px-1,pz)-height_at(px+1,pz),2,height_at(px,pz-1)-height_at(px,pz+1)).normalized())
			var low := Color(0.12,0.18,0.07) if world_body == "Earth" else Color(0.42,0.19,0.10)
			var high := Color(0.38,0.37,0.23) if world_body == "Earth" else Color(0.68,0.40,0.23)
			colors.append(low.lerp(high,clampf(height/250+0.5,0,1)))
	for z in CELLS-1:
		for x in CELLS-1:
			var a := z*CELLS+x
			indices.append_array(PackedInt32Array([a,a+1,a+CELLS,a+1,a+CELLS+1,a+CELLS]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices; arrays[Mesh.ARRAY_NORMAL] = normals; arrays[Mesh.ARRAY_COLOR] = colors; arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/terrain_surface.gdshader")
	mat.set_shader_parameter("earth",world_body == "Earth")
	visual.material_override = mat
	add_child(visual)
	var faces := PackedVector3Array()
	for index in indices: faces.append(vertices[index])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)
