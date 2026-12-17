extends SceneTree
## Round 6 asset generator: saves one RocketSpec .tres per catalog engine and
## procedurally builds the Raptor SL / RVac lathe meshes (High 24x16, Low 12x8).
## Run: /tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --script tools/gen_rocket_assets.gd

const RocketSpecScript = preload("res://scripts/rocket_spec.gd")
const SPEC_DIR := "res://assets/rocket_specs"
const MESH_DIR := "res://assets/meshes"

const RAPTOR_SL_HEIGHT := 3.1
const RAPTOR_SL_EXIT_RADIUS := 0.66
const RAPTOR_VAC_HEIGHT := 4.4
const RAPTOR_VAC_EXIT_RADIUS := 1.15

func _initialize() -> void:
	var spec_dir_abs := ProjectSettings.globalize_path(SPEC_DIR)
	var mesh_dir_abs := ProjectSettings.globalize_path(MESH_DIR)
	DirAccess.make_dir_recursive_absolute(spec_dir_abs)
	DirAccess.make_dir_recursive_absolute(mesh_dir_abs)

	var layouts: Dictionary = RocketSpecScript.all_layouts()
	var spec_count := 0
	for engine_id in layouts.keys():
		var layout: Dictionary = layouts[engine_id]
		var category := str(layout.get("category", "booster_engine"))
		var spec = RocketSpecScript.for_engine(category, str(engine_id))
		spec.resource_name = "RocketSpec_" + str(engine_id)
		var path := "%s/%s.tres" % [SPEC_DIR, str(engine_id)]
		var err := ResourceSaver.save(spec, path)
		if err != OK:
			push_error("Failed to save %s: %s" % [path, str(err)])
		else:
			spec_count += 1
			print("ROCKET_ASSET spec %s bells=%d reach=%.2f" % [str(engine_id), spec.bell_count, spec.max_reach_m()])

	var sl_high := _build_sl_mesh(24, 16)
	var sl_low := _build_sl_mesh(12, 8)
	var vac_high := _build_vac_mesh(24, 16)
	var vac_low := _build_vac_mesh(12, 8)
	var saved_meshes := 0
	for item in [
		["raptor_sl.mesh", sl_high],
		["raptor_sl_low.mesh", sl_low],
		["raptor_vac.mesh", vac_high],
		["raptor_vac_low.mesh", vac_low],
	]:
		var path := "%s/%s" % [MESH_DIR, str(item[0])]
		var err := ResourceSaver.save(item[1], path)
		if err != OK:
			push_error("Failed to save %s: %s" % [path, str(err)])
		else:
			saved_meshes += 1
			var mesh: ArrayMesh = item[1]
			var aabb := mesh.get_aabb()
			print("ROCKET_ASSET mesh %s size=%s" % [str(item[0]), str(aabb.size)])

	print("ROCKET_ASSETS_DONE specs=%d meshes=%d" % [spec_count, saved_meshes])
	quit(0 if spec_count == 9 and saved_meshes == 4 else 1)


## Raptor 2 SL: exit r 0.66 (dia 1.33), 3.1 m tall, lip, throat r 0.23 at
## y = 1.50 m, torus bulge dia 0.82 m, ribbed chamber, powerhead, top 2.91 m.
func _sl_radius(y: float) -> float:
	var r := 0.66
	if y <= 0.0:
		return 0.66
	if y < 0.10:
		# Lathe lip ring at the exit.
		r = 0.66
	elif y < 1.50:
		# Bell contour closes smoothly from the exit to the 0.23 m throat.
		var t := (y - 0.10) / 1.40
		var eased := t * t * (3.0 - 2.0 * t)
		r = lerpf(0.66, 0.23, eased)
	elif y < 1.75:
		# Torus section, diameter 0.82 m (radius 0.41 m) around y = 1.625.
		var t2 := (y - 1.50) / 0.25
		r = 0.23 + 0.18 * sin(clampf(t2, 0.0, 1.0) * PI)
	elif y < 2.45:
		# Ribbed chamber.
		r = 0.34 + 0.055 * sin((y - 1.75) * TAU / 0.16)
	elif y < 2.91:
		# Powerhead taper.
		var t3 := (y - 2.45) / 0.46
		r = lerpf(0.34, 0.25, t3)
	else:
		# Top cap to 3.1 m.
		var t4 := clampf((y - 2.91) / (RAPTOR_SL_HEIGHT - 2.91), 0.0, 1.0)
		r = lerpf(0.25, 0.17, t4)
	return clampf(r, 0.02, RAPTOR_SL_EXIT_RADIUS)


## RVac: 2.30 m diameter x 4.4 m tall. Lower 0-1.8 m close ribs, rings at
## 0.3 / 0.85 / 1.8 m; upper chamber and powerhead narrow to the top.
func _vac_radius(y: float) -> float:
	var r := 1.15
	if y <= 0.0:
		return 1.15
	if y < 1.8:
		var t := y / 1.8
		var eased := t * t * (3.0 - 2.0 * t)
		r = lerpf(1.15, 0.62, eased)
		# Close ribbing over the lower bell; keep within the 1.15 m exit radius.
		r += 0.018 * sin(y * TAU / 0.11)
		r = minf(r, 1.15)
	elif y < 2.9:
		var t2 := (y - 1.8) / 1.1
		var eased2 := t2 * t2 * (3.0 - 2.0 * t2)
		r = lerpf(0.62, 0.50, eased2)
	elif y < 4.2:
		var t3 := (y - 2.9) / 1.3
		r = lerpf(0.50, 0.42, t3)
	else:
		var t4 := clampf((y - 4.2) / (RAPTOR_VAC_HEIGHT - 4.2), 0.0, 1.0)
		r = lerpf(0.42, 0.34, t4)
	return clampf(r, 0.02, RAPTOR_VAC_EXIT_RADIUS)


func _build_sl_mesh(radial: int, height_segments: int) -> ArrayMesh:
	var mesh := _build_lathe(radial, height_segments, RAPTOR_SL_HEIGHT, Callable(self, "_sl_radius"))
	mesh.set_meta("engine_type", "raptor_sl")
	mesh.set_meta("radial_segments", radial)
	mesh.set_meta("height_segments", height_segments)
	mesh.set_meta("exit_radius", RAPTOR_SL_EXIT_RADIUS)
	mesh.set_meta("height_m", RAPTOR_SL_HEIGHT)
	mesh.set_meta("socket_height_m", 2.91)
	mesh.set_meta("top_m", 2.91)
	mesh.set_meta("torus_diameter_m", 0.82)
	mesh.set_meta("throat_height_m", 1.50)
	mesh.set_meta("throat_radius_m", 0.23)
	mesh.set_meta("throat_diameter_m", 0.46)
	mesh.set_meta("detail", "high" if height_segments >= 16 else "low")
	return mesh


func _build_vac_mesh(radial: int, height_segments: int) -> ArrayMesh:
	var mesh := _build_lathe(radial, height_segments, RAPTOR_VAC_HEIGHT, Callable(self, "_vac_radius"))
	mesh.set_meta("engine_type", "rvac")
	mesh.set_meta("radial_segments", radial)
	mesh.set_meta("height_segments", height_segments)
	mesh.set_meta("exit_radius", RAPTOR_VAC_EXIT_RADIUS)
	mesh.set_meta("height_m", RAPTOR_VAC_HEIGHT)
	mesh.set_meta("socket_height_m", 4.4)
	mesh.set_meta("top_m", 4.4)
	mesh.set_meta("rings_m", [0.3, 0.85, 1.8])
	mesh.set_meta("detail", "high" if height_segments >= 16 else "low")
	return mesh


func _build_lathe(radial: int, height_segments: int, height: float, radius_fn: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rows := height_segments + 1
	# Side surface vertices: rows x radial, index = row * radial + col.
	for j in rows:
		var y := height * float(j) / float(height_segments)
		var r: float = float(radius_fn.call(y))
		for i in radial:
			var angle := TAU * float(i) / float(radial)
			st.set_uv(Vector2(float(i) / float(radial), float(j) / float(height_segments)))
			st.add_vertex(Vector3(cos(angle) * r, y, sin(angle) * r))
	# Side triangles (outward winding).
	for j in height_segments:
		for i in radial:
			var i1 := (i + 1) % radial
			var a := j * radial + i
			var b := (j + 1) * radial + i
			var c := j * radial + i1
			var d := (j + 1) * radial + i1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
	# Bottom cap (outward -Y).
	var bottom_center := rows * radial
	st.set_uv(Vector2(0.5, 0.0))
	st.add_vertex(Vector3.ZERO)
	for i in radial:
		var i1 := (i + 1) % radial
		st.add_index(bottom_center)
		st.add_index(i)
		st.add_index(i1)
	# Top cap (outward +Y).
	var top_center := rows * radial + 1
	st.set_uv(Vector2(0.5, 1.0))
	st.add_vertex(Vector3(0.0, height, 0.0))
	var top_row := height_segments * radial
	for i in radial:
		var i1 := (i + 1) % radial
		st.add_index(top_center)
		st.add_index(top_row + i1)
		st.add_index(top_row + i)
	st.generate_normals()
	return st.commit()
