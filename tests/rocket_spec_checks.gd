extends SceneTree
## Round 6 asset checks: variable per-engine RocketSpec layouts, saved .tres
## specs for all 9 catalog engines, and Raptor SL / RVac High + Low meshes.

const RocketSpecScript = preload("res://scripts/rocket_spec.gd")
const SPEC_DIR := "res://assets/rocket_specs"
const MESH_DIR := "res://assets/meshes"
const ENGINE_IDS := [
	"raptor_cluster", "kestrel_light", "merlin_heavy", "titan_cluster", "jupiter_array",
	"vector_3", "mini_vac", "vacuum_9", "titan_ship",
]

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps

func ring_counts(spec) -> Array:
	var out: Array = []
	for r in spec.ring_layout:
		out.append(int((r as Dictionary).get("count", 0)))
	return out

func ring_radii(spec) -> Array:
	var out: Array = []
	for r in spec.ring_layout:
		out.append(float((r as Dictionary).get("radius", 0.0)))
	return out

func layout_signature(spec) -> String:
	var parts: Array[String] = []
	for r in spec.ring_layout:
		var d := r as Dictionary
		parts.append("%s:%d@%.2f/%s" % [str(d.get("ring", 0)), int(d.get("count", 0)), float(d.get("radius", 0.0)), str(d.get("type", "sl"))])
	return "|".join(parts)

func run() -> void:
	# --- All 9 catalog engine specs exist as loadable RocketSpec .tres ----------
	for id in ENGINE_IDS:
		var path := "%s/%s.tres" % [SPEC_DIR, id]
		check(ResourceLoader.exists(path), "Missing spec resource " + path)
		var loaded = load(path) if ResourceLoader.exists(path) else null
		check(loaded != null and loaded is Resource, "Spec did not load: " + path)
		if loaded == null:
			continue
		check(loaded.get_script() == RocketSpecScript, "Spec script mismatch: " + id)
		check(str(loaded.engine_id) == id, "Spec engine_id mismatch for %s: %s" % [id, str(loaded.engine_id)])
		var cat := "booster_engine" if id in ["raptor_cluster", "kestrel_light", "merlin_heavy", "titan_cluster", "jupiter_array"] else "ship_engine"
		check(str(loaded.category) == cat, "Spec category mismatch for " + id)
		check(int(loaded.bell_count) == loaded.engine_positions.size(), "%s bell_count %d != positions %d" % [id, int(loaded.bell_count), loaded.engine_positions.size()])
		check(int(loaded.bell_count) == loaded.ring_count_sum(), "%s bell_count %d != ring sum %d" % [id, int(loaded.bell_count), loaded.ring_count_sum()])
		check(int(loaded.bell_count) > 0, "Spec has no bells: " + id)
		check(near(float(loaded.exit_local_z), 0.0), "exit_local_z must be 0 for " + id)
		check(float(loaded.nozzle_exit_radius) > 0.0, "Nozzle exit radius missing for " + id)
		check(float(loaded.socket_height_m) > 0.0, "Socket height missing for " + id)
		check(str(loaded.engine_type) in ["raptor_sl", "rvac", "mixed"], "Bad engine_type for %s: %s" % [id, str(loaded.engine_type)])
		check(loaded.ring_layout.size() > 0, "Ring layout empty for " + id)
		# Positions: one for every ring bell and every position finite.
		var positions: Array = loaded.engine_positions
		for p in positions:
			check((p as Vector3).is_finite(), "Non-finite engine position for " + id)

	# --- Layout table: 9 distinct layouts, variable bell counts and rings -------
	var layouts: Dictionary = RocketSpecScript.all_layouts()
	check(layouts.size() == 9, "all_layouts expected 9, got %d" % layouts.size())
	var signatures: Dictionary = {}
	for id in layouts.keys():
		var spec = RocketSpecScript.for_engine(str((layouts[id] as Dictionary).get("category", "booster_engine")), str(id))
		signatures[layout_signature(spec)] = true
	check(signatures.size() == 9, "Engine layouts must be distinct, got %d signatures" % signatures.size())

	var booster_counts: Array = []
	for id in ["raptor_cluster", "kestrel_light", "merlin_heavy", "titan_cluster", "jupiter_array"]:
		var spec = RocketSpecScript.for_engine("booster_engine", id)
		booster_counts.append(int(spec.bell_count))
	check(booster_counts == [33, 9, 24, 46, 58], "Booster bell counts wrong: " + str(booster_counts))

	var ship_counts: Array = []
	for id in ["vector_3", "mini_vac", "vacuum_9", "titan_ship"]:
		var spec = RocketSpecScript.for_engine("ship_engine", id)
		ship_counts.append(int(spec.bell_count))
	check(ship_counts == [6, 1, 9, 9], "Ship bell counts wrong: " + str(ship_counts))
	var ship_all_six := true
	for c in ship_counts:
		if int(c) != 6:
			ship_all_six = false
	check(not ship_all_six, "Ship layouts must not all be 3+3 = 6 bells")
	check(RocketSpecScript.for_engine("ship_engine", "vector_3").engine_type == "mixed", "vector_3 must be a mixed SL + RVac layout")
	check(RocketSpecScript.for_engine("ship_engine", "mini_vac").engine_type == "rvac", "mini_vac must be RVac")
	check(RocketSpecScript.for_engine("ship_engine", "vacuum_9").engine_type == "rvac", "vacuum_9 must be RVac")
	check(RocketSpecScript.for_engine("ship_engine", "titan_ship").engine_type == "mixed", "titan_ship must be mixed")
	check(RocketSpecScript.for_engine("ship_engine", "vector_3").has_vacuum_bells(), "vector_3 must include RVac bells")
	check(not RocketSpecScript.for_engine("booster_engine", "raptor_cluster").has_vacuum_bells(), "raptor_cluster must be SL only")
	check(RocketSpecScript.for_engine("booster_engine", "nope").engine_id == "raptor_cluster", "Unknown booster engine must fall back to raptor_cluster")
	check(RocketSpecScript.for_engine("ship_engine", "nope").engine_id == "vector_3", "Unknown ship engine must fall back to vector_3")

	# --- Raptor cluster reference: 3-10-20 at r 1.1 / 2.5 / 4.4, 8 cm gap -----
	var rc = load(SPEC_DIR + "/raptor_cluster.tres")
	check(rc != null, "raptor_cluster spec missing")
	if rc != null:
		check(int(rc.bell_count) == 33, "raptor_cluster must have 33 bells")
		check(ring_counts(rc) == [3, 10, 20], "raptor_cluster rings must be 3-10-20, got " + str(ring_counts(rc)))
		check(ring_radii(rc) == [1.1, 2.5, 4.4], "raptor_cluster ring radii must be 1.1/2.5/4.4, got " + str(ring_radii(rc)))
		check(near(float(rc.nozzle_exit_radius), 0.66), "raptor_cluster exit radius must be 0.66 m")
		check(near(float(rc.socket_height_m), 2.91), "raptor_cluster socket height must be 2.91 m")
		check(near(float(rc.bell_height_m), 3.1), "raptor_cluster bell height must be 3.1 m")
		check(near(float(rc.ring_gap_m), 0.08), "raptor_cluster ring gap must be 0.08 m")
		var reach: float = rc.max_reach_m()
		check(reach >= 5.05 - 0.001 and reach <= 5.06 + 0.001, "raptor_cluster reach %.3f not in 5.05-5.06" % reach)
		# Verify ring positions in engine_positions: 3 at r 1.1, 10 at 2.5, 20 at 4.4.
		var counts_by_radius := {1.1: 0, 2.5: 0, 4.4: 0}
		for p in rc.engine_positions:
			var v := p as Vector3
			var rr := Vector2(v.x, v.z).length()
			for radius in counts_by_radius.keys():
				if absf(rr - float(radius)) < 0.002:
					counts_by_radius[radius] += 1
		check(int(counts_by_radius[1.1]) == 3 and int(counts_by_radius[2.5]) == 10 and int(counts_by_radius[4.4]) == 20,
			"raptor_cluster positions do not match 3-10-20 rings: " + str(counts_by_radius))
		# Mixed ship layout ring types.
		var v3 = load(SPEC_DIR + "/vector_3.tres")
		check(v3 != null and ring_counts(v3) == [1, 2, 3], "vector_3 ring counts must be [1,2,3]")
		if v3 != null:
			var types: Array = []
			for r in v3.ring_layout:
				types.append(str((r as Dictionary).get("type", "")))
			check(types == ["sl", "sl", "vac"], "vector_3 ring types must be SL, SL, RVac: " + str(types))
			check(v3.positions_by_type("vac").size() == 3, "vector_3 must expose 3 RVac positions")
			check(v3.positions_by_type("sl").size() == 3, "vector_3 must expose 3 SL positions")
		var miniv = load(SPEC_DIR + "/mini_vac.tres")
		check(miniv != null and int(miniv.bell_count) == 1 and near(float(miniv.nozzle_exit_radius), 1.15), "mini_vac must be 1 RVac with 1.15 m exit radius")
		if miniv != null:
			check(near(float(miniv.socket_height_m), 4.4), "RVac socket height must be 4.4 m")

	# --- Saved meshes: sizes, metadata and detail counts ------------------------
	var sl_path := MESH_DIR + "/raptor_sl.mesh"
	var sl_low_path := MESH_DIR + "/raptor_sl_low.mesh"
	var vac_path := MESH_DIR + "/raptor_vac.mesh"
	var vac_low_path := MESH_DIR + "/raptor_vac_low.mesh"
	for path in [sl_path, sl_low_path, vac_path, vac_low_path]:
		check(ResourceLoader.exists(path), "Missing mesh resource " + path)
	var sl = load(sl_path) if ResourceLoader.exists(sl_path) else null
	var sl_low = load(sl_low_path) if ResourceLoader.exists(sl_low_path) else null
	var vac = load(vac_path) if ResourceLoader.exists(vac_path) else null
	var vac_low = load(vac_low_path) if ResourceLoader.exists(vac_low_path) else null
	check(sl is ArrayMesh, "raptor_sl.mesh must be an ArrayMesh")
	check(sl_low is ArrayMesh, "raptor_sl_low.mesh must be an ArrayMesh")
	check(vac is ArrayMesh, "raptor_vac.mesh must be an ArrayMesh")
	check(vac_low is ArrayMesh, "raptor_vac_low.mesh must be an ArrayMesh")
	if sl is ArrayMesh:
		var aabb: AABB = sl.get_aabb()
		check(near(aabb.size.y, 3.1, 0.01), "Raptor SL mesh height %.3f != 3.1" % aabb.size.y)
		check(near(aabb.size.x, 1.33, 0.02) and near(aabb.size.z, 1.33, 0.02), "Raptor SL mesh width %.3f x %.3f != ~1.33" % [aabb.size.x, aabb.size.z])
		check(int(sl.get_meta("radial_segments", 0)) == 24 and int(sl.get_meta("height_segments", 0)) == 16, "Raptor SL High must be 24x16")
		check(str(sl.get_meta("engine_type", "")) == "raptor_sl", "Raptor SL engine_type metadata wrong")
		check(near(float(sl.get_meta("exit_radius", 0.0)), 0.66), "Raptor SL exit radius metadata wrong")
		check(near(float(sl.get_meta("socket_height_m", 0.0)), 2.91), "Raptor SL socket height metadata wrong")
		check(near(float(sl.get_meta("top_m", 0.0)), 2.91), "Raptor SL top metadata must be 2.91")
		check(near(float(sl.get_meta("torus_diameter_m", 0.0)), 0.82), "Raptor SL torus diameter metadata must be 0.82")
		check(near(float(sl.get_meta("throat_height_m", 0.0)), 1.50), "Raptor SL throat height metadata must be 1.50")
		check(near(float(sl.get_meta("throat_radius_m", 0.0)), 0.23), "Raptor SL throat radius metadata must be 0.23")
		check(sl.get_surface_count() >= 1 and sl.surface_get_array_len(0) > 0, "Raptor SL mesh has no geometry")
	if sl_low is ArrayMesh:
		check(int(sl_low.get_meta("radial_segments", 0)) == 12 and int(sl_low.get_meta("height_segments", 0)) == 8, "Raptor SL Low must be 12x8")
		check(sl_low.get_surface_count() >= 1 and sl_low.surface_get_array_len(0) < sl.surface_get_array_len(0), "Raptor SL Low mesh must have fewer vertices than High")
		var low_aabb: AABB = sl_low.get_aabb()
		check(near(low_aabb.size.y, 3.1, 0.02), "Raptor SL Low height wrong: %.3f" % low_aabb.size.y)
	if vac is ArrayMesh:
		var va: AABB = vac.get_aabb()
		check(near(va.size.x, 2.30, 0.02) and near(va.size.z, 2.30, 0.02), "RVac mesh diameter %.3f x %.3f != 2.30" % [va.size.x, va.size.z])
		check(near(va.size.y, 4.4, 0.01), "RVac mesh height %.3f != 4.4" % va.size.y)
		check(int(vac.get_meta("radial_segments", 0)) == 24 and int(vac.get_meta("height_segments", 0)) == 16, "RVac High must be 24x16")
		check(str(vac.get_meta("engine_type", "")) == "rvac", "RVac engine_type metadata wrong")
		check(near(float(vac.get_meta("exit_radius", 0.0)), 1.15), "RVac exit radius metadata wrong")
		check(near(float(vac.get_meta("socket_height_m", 0.0)), 4.4), "RVac socket height metadata wrong")
		var rings = vac.get_meta("rings_m", [])
		check(rings is Array and (rings as Array).size() == 3, "RVac rings_m metadata missing")
		if rings is Array and (rings as Array).size() == 3:
			check(near(float(rings[0]), 0.3) and near(float(rings[1]), 0.85) and near(float(rings[2]), 1.8), "RVac rings metadata wrong: " + str(rings))
		check(vac.get_surface_count() >= 1 and vac.surface_get_array_len(0) > 0, "RVac mesh has no geometry")
	if vac_low is ArrayMesh and vac is ArrayMesh:
		check(int(vac_low.get_meta("radial_segments", 0)) == 12 and int(vac_low.get_meta("height_segments", 0)) == 8, "RVac Low must be 12x8")
		check(vac_low.get_surface_count() >= 1 and vac_low.surface_get_array_len(0) < vac.surface_get_array_len(0), "RVac Low mesh must have fewer vertices than High")

	print("ROCKET_SPEC_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
