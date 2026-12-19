extends SceneTree
## Round 6 checks: variable engine rigs, Raptor/RVac meshes, per-engine plumes,
## underside detail, hull materials/soot, landing legs, re-entry plasma/flap
## glow/trail, Max-Q collar/puffs/shake/rumble, staging vent/ignition hold,
## landing dust, pad LOX mist/frost/fan, QA M4 height scaling, QA M5 design
## visuals, tier budgets, Slow Intel mitigation and deliverables.

const RocketSpecScript = preload("res://scripts/rocket_spec.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const VehicleVisualsScript = preload("res://scripts/vehicle_visuals.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")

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

func as_color(v) -> Color:
	if v is Color:
		return v as Color
	if v is Vector3:
		return Color((v as Vector3).x, (v as Vector3).y, (v as Vector3).z)
	return Color.BLACK

func color_close(a, b, eps: float = 0.02) -> bool:
	var ca := as_color(a)
	var cb := as_color(b)
	return absf(ca.r - cb.r) <= eps and absf(ca.g - cb.g) <= eps and absf(ca.b - cb.b) <= eps

func find_node(root_node: Node, node_name: String) -> Node:
	return root_node.find_child(node_name, true, false)

func count_omni(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		if child is OmniLight3D:
			total += 1
		total += count_omni(child)
	return total

func count_particles(node: Node) -> Dictionary:
	var gpu := 0
	var cpu := 0
	for child in node.get_children():
		if child is GPUParticles3D:
			gpu += (child as GPUParticles3D).amount
		elif child is CPUParticles3D:
			cpu += (child as CPUParticles3D).amount
		var sub := count_particles(child)
		gpu += int(sub["gpu"])
		cpu += int(sub["cpu"])
	return {"gpu": gpu, "cpu": cpu, "total": gpu + cpu}

func count_visible_draws(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).visible:
			total += 1
		elif child is MultiMeshInstance3D and (child as MultiMeshInstance3D).visible:
			total += 1
		elif child is GPUParticles3D and (child as GPUParticles3D).visible:
			total += 1
		elif child is CPUParticles3D and (child as CPUParticles3D).visible:
			total += 1
		total += count_visible_draws(child)
	return total

func make_design(livery: String = "stainless", nose: String = "starship_nose", fins: String = "grid_fins",
		booster_engine: String = "raptor_cluster", ship_engine: String = "vector_3") -> RocketDesign:
	var d := RocketDesignScript.default_design()
	d.livery_id = livery
	d.nose_id = nose
	d.fins_id = fins
	d.booster_engine_id = booster_engine
	d.ship_engine_id = ship_engine
	return d

func add_vehicle(main: Node3D, scene_path: String, bh: float, sh: float, design: RocketDesign, pos: Vector3) -> FlightController:
	var body := load(scene_path).instantiate() as FlightController
	body.freeze = true
	if body.vehicle_name == "Stack":
		body.configure_mass_model(bh, sh, 100000.0, 300000.0, 850000.0)
	elif body.vehicle_name == "Booster":
		body.configure_mass_model(bh)
	else:
		body.configure_mass_model(70.0, sh)
	body.configure_visual_design(str(design.livery_id), str(design.nose_id), str(design.fins_id), design)
	body.position = pos
	main.get_node("World").add_child(body)
	await process_frame
	return body

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await process_frame
	await physics_frame
	var gm: GameManager = main.get_node("GameManager")
	var menu: MenuController = main.get_node("UI/Menu")
	var world: Node3D = main.get_node("World")
	var design_a := make_design("solar_flare", "needle_nose", "heavy_fins")
	var design_b := make_design("midnight", "cargo_blunt", "stub_fins")

	# ================================================================ 1. Specs / meshes
	var rc = RocketSpecScript.for_engine("booster_engine", "raptor_cluster")
	check(int(rc.bell_count) == 33 and rc.ring_count_sum() == 33, "raptor_cluster must be 33 bells")
	check(rc.engine_positions.size() == 33, "raptor_cluster positions must be 33")
	check(near(float(rc.nozzle_exit_radius), 0.66, 0.01), "raptor_cluster exit radius must be 0.66")
	check(near(float(rc.exit_local_z), 0.0), "raptor_cluster exit_local_z must be 0")
	check(near(rc.max_reach_m(), 5.05, 0.1), "raptor_cluster reach must be ~5.05 m")
	var rc_counts: Array = []
	for r in rc.ring_layout:
		rc_counts.append(int((r as Dictionary).get("count", 0)))
	check(rc_counts == [3, 10, 20], "raptor_cluster rings must be 3-10-20")
	var other_counts := {
		"kestrel_light": 9, "merlin_heavy": 24, "titan_cluster": 46, "jupiter_array": 58,
		"vector_3": 6, "mini_vac": 1, "vacuum_9": 9, "titan_ship": 9,
	}
	for id in other_counts.keys():
		var cat := "booster_engine" if id in ["kestrel_light", "merlin_heavy", "titan_cluster", "jupiter_array"] else "ship_engine"
		var sp = RocketSpecScript.for_engine(cat, str(id))
		check(int(sp.bell_count) == int(other_counts[id]), "%s bell_count wrong: %d" % [str(id), int(sp.bell_count)])
		check(sp.engine_positions.size() == int(sp.bell_count), "%s positions != bell_count" % str(id))
		check(int(sp.bell_count) != 33, "%s must not use the 33-bell Raptor layout" % str(id))
		check(sp.ring_layout.size() >= 1, "%s ring layout missing" % str(id))
	var sl: ArrayMesh = load("res://assets/meshes/raptor_sl.mesh")
	var vac: ArrayMesh = load("res://assets/meshes/raptor_vac.mesh")
	var sl_low: ArrayMesh = load("res://assets/meshes/raptor_sl_low.mesh")
	var vac_low: ArrayMesh = load("res://assets/meshes/raptor_vac_low.mesh")
	check(sl != null and vac != null and sl_low != null and vac_low != null, "Raptor/RVac meshes missing")
	if sl != null and vac != null:
		var sa := sl.get_aabb()
		var va := vac.get_aabb()
		check(near(sa.size.y, 3.1, 0.02) and near(sa.size.x, 1.32, 0.03), "Raptor SL mesh size wrong: %s" % str(sa.size))
		check(near(va.size.y, 4.4, 0.02) and near(va.size.x, 2.3, 0.03), "RVac mesh size wrong: %s" % str(va.size))
		check(int(sl.get_meta("radial_segments", 0)) == 24 and int(sl.get_meta("height_segments", 0)) == 16, "Raptor SL High must be 24x16")
		check(int(sl_low.get_meta("radial_segments", 0)) == 12 and int(sl_low.get_meta("height_segments", 0)) == 8, "Raptor SL Low must be 12x8")
		check(near(float(sl.get_meta("top_m", 0.0)), 2.91, 0.01), "Raptor SL top must be 2.91 m")
		check(near(float(sl.get_meta("torus_diameter_m", 0.0)), 0.82, 0.01), "Raptor SL torus must be 0.82 m")
		check(near(float(sl.get_meta("throat_height_m", 0.0)), 1.50, 0.01), "Raptor SL throat must be 1.50 m")
		check(near(float(vac.get_meta("exit_radius", 0.0)), 1.15, 0.01), "RVac exit radius must be 1.15 m")
		check(near(float(vac.get_meta("socket_height_m", 0.0)), 4.4, 0.01), "RVac socket height must be 4.4 m")

	# ================================================================ 2. Shaders / materials
	var exhaust_shader: Shader = load("res://assets/exhaust.gdshader")
	var surface_shader: Shader = load("res://assets/vehicle_surface.gdshader")
	var plasma_shader: Shader = load("res://assets/plasma.gdshader")
	check(exhaust_shader != null and surface_shader != null and plasma_shader != null, "Round 6 shaders missing")
	if exhaust_shader != null:
		var code := exhaust_shader.code
		check(code.contains("blend_add") and code.contains("unshaded") and code.contains("cull_disabled") and code.contains("depth_draw_never"), "Exhaust shader must be additive unshaded depth-tested/no-write")
		check(code.contains("expanded_radius") and code.contains("bend_deg") and code.contains("flicker_amp") and code.contains("startup") and code.contains("green_flash"), "Exhaust shader uniforms missing")
	if surface_shader != null:
		var code := surface_shader.code
		check(code.contains("soot") and code.contains("heat") and code.contains("tile_glow") and code.contains("tile_step") and code.contains("tile_arc_deg"), "Surface shader soot/heat/tile uniforms missing")
		check(code.contains("hex") or code.contains("tile"), "Surface shader hex tiles missing")
	if plasma_shader != null:
		var code := plasma_shader.code
		check(code.contains("blend_add") and code.contains("depth_draw_never") and code.contains("heat") and code.contains("arc_deg") and code.contains("wind_dir"), "Plasma shader contract missing")

	# ================================================================ 3. QA M4 height scaling
	var combos := [[70.0, 50.0], [32.0, 18.0], [112.0, 62.0], [90.0, 40.0]]
	var idx := 0
	for combo in combos:
		var bh: float = combo[0]
		var sh: float = combo[1]
		var stack: FlightController = await add_vehicle(main, "res://scenes/rocket_stack.tscn", bh, sh, design_a, Vector3(7000.0 + idx * 250.0, 300.0, 5000.0))
		idx += 1
		var visuals := stack.get_node_or_null("Visuals") as Node3D
		var bsec := visuals.get_node_or_null("BoosterSection") as Node3D if visuals != null else null
		var ssec := visuals.get_node_or_null("ShipSection") as Node3D if visuals != null else null
		check(bsec != null and ssec != null, "Height combo %.0f/%.0f sections missing" % [bh, sh])
		if bsec != null and ssec != null:
			check(near(bsec.position.y, bh * 0.5, 0.01), "M4 booster section position wrong for %.0f/%.0f" % [bh, sh])
			check(near(bsec.scale.y, bh / 70.0, 0.001), "M4 booster section scale wrong for %.0f/%.0f" % [bh, sh])
			check(near(ssec.position.y, bh + sh * 0.5, 0.01), "M4 ship section position wrong for %.0f/%.0f" % [bh, sh])
			check(near(ssec.scale.y, sh / 50.0, 0.001), "M4 ship section scale wrong for %.0f/%.0f" % [bh, sh])
			var seam_b := bsec.position.y + 35.0 * bsec.scale.y
			var seam_s := ssec.position.y - 25.0 * ssec.scale.y
			check(near(seam_b, bh, 0.01) and near(seam_s, bh, 0.01), "M4 seam %.2f/%.2f != booster height %.2f" % [seam_b, seam_s, bh])
		var truss := stack.get_node_or_null("HotStageTruss") as Node3D
		check(truss != null and near(truss.position.y, bh, 0.01), "Hot-stage truss not at seam for %.0f/%.0f" % [bh, sh])
		var legs := stack.get_node_or_null("LandingLegs") as Node3D
		check(legs != null and legs.get_parent() == stack, "Legs must live in body space for %.0f/%.0f" % [bh, sh])
		if legs != null and legs.get_child_count() > 0:
			var foot := legs.get_child(0).get_node_or_null("Foot") as MeshInstance3D
			check(foot != null, "Leg foot missing for %.0f/%.0f" % [bh, sh])
			if foot != null:
				var local := stack.global_transform.affine_inverse() * foot.global_position
				check(near(local.y, 0.15, 0.05), "M4 leg foot world Y %.3f != 0.15 for %.0f/%.0f" % [local.y, bh, sh])
		var collar := stack.get_node_or_null("MaxQCollar") as MeshInstance3D
		var nose_len := float(PartCatalogScript.get_part("nose", design_a.nose_id).get("length_m", 18.0))
		check(collar != null and near(collar.position.y, bh + sh - nose_len + 1.25, 0.05), "Max-Q collar not at nose shoulder for %.0f/%.0f" % [bh, sh])
		check(near(stack.geometry_booster_height + stack.geometry_ship_height, bh + sh, 0.01), "Stack height must be sum of parts")
		stack.queue_free()
		await process_frame
	# Design stack height = sum of parts (R5b part heights, no fixed 121 m).
	for preset in RocketDesignScript.presets():
		if preset != null:
			check(near(preset.stack_height_m(), preset.booster_height_m() + preset.ship_height_m(), 0.01), "Preset stack height != sum of parts: " + str(preset.design_name))
	check(not near(design_a.stack_height_m(), 121.0, 0.01) or near(design_a.booster_height_m() + design_a.ship_height_m(), 121.0, 0.01), "No fixed 121 m Starship")

	# ================================================================ 4. QA M5 design visuals
	var stack_a: FlightController = await add_vehicle(main, "res://scenes/rocket_stack.tscn", 70.0, 50.0, design_a, Vector3(8000, 300, 5000))
	var stack_b: FlightController = await add_vehicle(main, "res://scenes/rocket_stack.tscn", 70.0, 50.0, design_b, Vector3(8250, 300, 5000))
	check(stack_a.design_ref == design_a and stack_b.design_ref == design_b, "RocketDesign object not passed into VehicleVisuals.build()")
	var livery_a: Dictionary = PartCatalogScript.get_part("livery", "solar_flare")
	var livery_b: Dictionary = PartCatalogScript.get_part("livery", "midnight")
	var fins_a: Dictionary = PartCatalogScript.get_part("fins", "heavy_fins")
	var fins_b: Dictionary = PartCatalogScript.get_part("fins", "stub_fins")
	var sa_tank := find_node(stack_a, "TankBody") as MeshInstance3D
	var sb_tank := find_node(stack_b, "TankBody") as MeshInstance3D
	var sa_mat := sa_tank.material_override as ShaderMaterial if sa_tank != null else null
	var sb_mat := sb_tank.material_override as ShaderMaterial if sb_tank != null else null
	check(sa_mat != null and sb_mat != null, "Stack hull shader material missing")
	if sa_mat != null and sb_mat != null:
		check(color_close(sa_mat.get_shader_parameter("primary_color"), livery_a.get("primary_color", Color.WHITE)), "Stack livery A primary colour wrong")
		check(color_close(sb_mat.get_shader_parameter("primary_color"), livery_b.get("primary_color", Color.WHITE)), "Stack livery B primary colour wrong")
		check(near(float(sa_mat.get_shader_parameter("tile_step")), 0.25, 0.001), "Hex tile step must be 0.25 m")
		check(near(float(sa_mat.get_shader_parameter("tile_arc_deg")), 116.5, 0.1), "Hex tile arc must be 116.5 deg")
		check(near(float(sa_mat.get_shader_parameter("hull_metal")), 1.0, 0.01), "Hull metal must be 1.0")
		var rough := float(sa_mat.get_shader_parameter("roughness_base"))
		check(rough >= 0.22 and rough <= 0.35, "Hull roughness must be 0.22-0.35, got %.2f" % rough)
	var sa_nose := find_node(stack_a, "NoseCone") as MeshInstance3D
	var sb_nose := find_node(stack_b, "NoseCone") as MeshInstance3D
	check(sa_nose != null and sb_nose != null and sa_nose.mesh is CylinderMesh and sb_nose.mesh is CylinderMesh, "Stack nose meshes missing")
	if sa_nose != null and sb_nose != null and sa_nose.mesh is CylinderMesh and sb_nose.mesh is CylinderMesh:
		check(near((sa_nose.mesh as CylinderMesh).height, 24.0, 0.01) and near((sa_nose.mesh as CylinderMesh).top_radius, 0.12, 0.01), "Stack needle nose wrong")
		check(near((sb_nose.mesh as CylinderMesh).height, 10.0, 0.01) and near((sb_nose.mesh as CylinderMesh).top_radius, 2.6, 0.01), "Stack cargo blunt nose wrong")
	var sa_fin := find_node(stack_a, "FinNorth") as MeshInstance3D
	var sb_fin := find_node(stack_b, "FinNorth") as MeshInstance3D
	check(sa_fin != null and sb_fin != null and sa_fin.mesh is BoxMesh and sb_fin.mesh is BoxMesh, "Stack fins missing")
	if sa_fin != null and sb_fin != null and sa_fin.mesh is BoxMesh and sb_fin.mesh is BoxMesh:
		check(near((sa_fin.mesh as BoxMesh).size.z, 4.375, 0.01) and near((sb_fin.mesh as BoxMesh).size.z, 1.75, 0.01), "Stack fin lengths wrong")
		check(color_close((sa_fin.material_override as StandardMaterial3D).albedo_color, fins_a.get("color", Color.WHITE)), "Stack heavy fin colour wrong")
		check(color_close((sb_fin.material_override as StandardMaterial3D).albedo_color, fins_b.get("color", Color.WHITE)), "Stack stub fin colour wrong")
	var sa_flap := find_node(stack_a, "FlapLeft") as MeshInstance3D
	var sb_flap := find_node(stack_b, "FlapLeft") as MeshInstance3D
	if sa_flap != null and sb_flap != null and sa_flap.mesh is BoxMesh and sb_flap.mesh is BoxMesh:
		check(near((sa_flap.mesh as BoxMesh).size.z, 4.75, 0.01) and near((sb_flap.mesh as BoxMesh).size.z, 1.9, 0.01), "Stack flap lengths wrong")
	# Booster and ship also receive livery/nose/fins.
	var booster_a: FlightController = await add_vehicle(main, "res://scenes/booster.tscn", 70.0, 50.0, design_a, Vector3(8500, 300, 5000))
	var booster_b: FlightController = await add_vehicle(main, "res://scenes/booster.tscn", 70.0, 50.0, design_b, Vector3(8750, 300, 5000))
	var ba_tank := find_node(booster_a, "TankBody") as MeshInstance3D
	var bb_tank := find_node(booster_b, "TankBody") as MeshInstance3D
	check(ba_tank != null and bb_tank != null, "Booster tank missing")
	if ba_tank != null and bb_tank != null:
		check(color_close((ba_tank.material_override as ShaderMaterial).get_shader_parameter("primary_color"), livery_a.get("primary_color", Color.WHITE)), "Booster livery A wrong")
		check(color_close((bb_tank.material_override as ShaderMaterial).get_shader_parameter("primary_color"), livery_b.get("primary_color", Color.WHITE)), "Booster livery B wrong")
	var ba_fin := find_node(booster_a, "FinNorth") as MeshInstance3D
	var bb_fin := find_node(booster_b, "FinNorth") as MeshInstance3D
	check(ba_fin != null and bb_fin != null, "Booster fins missing")
	if ba_fin != null and bb_fin != null and ba_fin.mesh is BoxMesh and bb_fin.mesh is BoxMesh:
		check(near((ba_fin.mesh as BoxMesh).size.z, 4.375, 0.01) and near((bb_fin.mesh as BoxMesh).size.z, 1.75, 0.01), "Booster fin lengths wrong")
	var ship_a: FlightController = await add_vehicle(main, "res://scenes/ship.tscn", 70.0, 50.0, design_a, Vector3(9000, 300, 5000))
	var ship_b: FlightController = await add_vehicle(main, "res://scenes/ship.tscn", 70.0, 50.0, design_b, Vector3(9250, 300, 5000))
	var sha_barrel := find_node(ship_a, "MainBarrel") as MeshInstance3D
	var shb_barrel := find_node(ship_b, "MainBarrel") as MeshInstance3D
	check(sha_barrel != null and shb_barrel != null, "Ship barrel missing")
	if sha_barrel != null and shb_barrel != null:
		check(color_close((sha_barrel.material_override as ShaderMaterial).get_shader_parameter("primary_color"), livery_a.get("primary_color", Color.WHITE)), "Ship livery A wrong")
		check(color_close((shb_barrel.material_override as ShaderMaterial).get_shader_parameter("primary_color"), livery_b.get("primary_color", Color.WHITE)), "Ship livery B wrong")
	var sha_nose := find_node(ship_a, "NoseCone") as MeshInstance3D
	var shb_nose := find_node(ship_b, "NoseCone") as MeshInstance3D
	check(sha_nose != null and shb_nose != null and sha_nose.mesh is CylinderMesh and shb_nose.mesh is CylinderMesh, "Ship nose missing")
	if sha_nose != null and shb_nose != null and sha_nose.mesh is CylinderMesh and shb_nose.mesh is CylinderMesh:
		check(near((sha_nose.mesh as CylinderMesh).height, 24.0, 0.01) and near((shb_nose.mesh as CylinderMesh).height, 10.0, 0.01), "Ship nose heights wrong")
		check(near((sha_nose.mesh as CylinderMesh).top_radius, 0.12, 0.01) and near((shb_nose.mesh as CylinderMesh).top_radius, 2.6, 0.01), "Ship nose top radii wrong")
	var sha_flap := find_node(ship_a, "FlapLeft") as MeshInstance3D
	var shb_flap := find_node(ship_b, "FlapLeft") as MeshInstance3D
	if sha_flap != null and shb_flap != null and sha_flap.mesh is BoxMesh and shb_flap.mesh is BoxMesh:
		check(near((sha_flap.mesh as BoxMesh).size.z, 4.75, 0.01) and near((shb_flap.mesh as BoxMesh).size.z, 1.9, 0.01), "Ship flap lengths wrong")
		check(color_close((sha_flap.material_override as StandardMaterial3D).albedo_color, fins_a.get("color", Color.WHITE)), "Ship flap colour wrong")
	stack_a.queue_free(); stack_b.queue_free(); booster_a.queue_free(); booster_b.queue_free(); ship_a.queue_free(); ship_b.queue_free()
	await process_frame

	# ================================================================ 5. Engine rigs / variable layouts
	var engine_cases := [
		["booster", "kestrel_light", 9], ["booster", "merlin_heavy", 24], ["booster", "titan_cluster", 46], ["booster", "jupiter_array", 58],
		["ship", "mini_vac", 1], ["ship", "vacuum_9", 9], ["ship", "titan_ship", 9],
	]
	var case_i := 0
	for ec in engine_cases:
		var scene_kind: String = ec[0]
		var eng_id: String = ec[1]
		var expected: int = ec[2]
		var d := make_design("stainless", "starship_nose", "grid_fins", eng_id if scene_kind == "booster" else "raptor_cluster", eng_id if scene_kind == "ship" else "vector_3")
		var v: FlightController = await add_vehicle(main, "res://scenes/%s.tscn" % scene_kind, 70.0, 50.0, d, Vector3(9500 + case_i * 180, 300, 5000))
		case_i += 1
		var sockets: Array = v.get_meta("engine_sockets", [])
		check(sockets.size() == expected, "%s %s sockets expected %d, found %d" % [scene_kind, eng_id, expected, sockets.size()])
		check(v.get_meta("engine_id", "") == eng_id, "%s engine_id meta wrong" % eng_id)
		for s in sockets:
			var sock := s as Node3D
			check(sock.get_child_count() == 5, "%s socket must have 5 children" % eng_id)
			check(sock.get_node_or_null("PlumeCore") != null and sock.get_node_or_null("PlumeAnchor") != null, "%s socket plume children missing" % eng_id)
		v.set_engine(true, 1.0)
		v.current_throttle = 1.0
		v.propellant_mass = v.max_propellant
		v._update_visual_effects(0.0)
		var active_cores := 0
		for s in sockets:
			var pc := (s as Node3D).get_node_or_null("PlumeCore") as MeshInstance3D
			if pc != null and pc.visible:
				active_cores += 1
		check(active_cores > 0, "%s no active per-engine plumes" % eng_id)
		v.queue_free()
		await process_frame
	# Stack default 33-bell Raptor cluster + ship default 6-bell vector_3.
	var stack_def: FlightController = await add_vehicle(main, "res://scenes/rocket_stack.tscn", 70.0, 50.0, design_a, Vector3(11500, 300, 5000))
	check((stack_def.get_meta("engine_sockets", []) as Array).size() == 33, "Stack must use 33-bell raptor_cluster")
	var ship_def: FlightController = await add_vehicle(main, "res://scenes/ship.tscn", 70.0, 50.0, design_a, Vector3(11700, 300, 5000))
	check((ship_def.get_meta("engine_sockets", []) as Array).size() == 6, "Ship default vector_3 must have 6 bells")
	# Underside detail.
	var detail := stack_def.get_meta("underside_detail", null) as Node3D
	check(detail != null, "UndersideDetail missing")
	if detail != null:
		var cone := detail.get_node_or_null("ThrustCone") as MeshInstance3D
		check(cone != null and cone.mesh is CylinderMesh and near((cone.mesh as CylinderMesh).top_radius, 4.5, 0.01) and near((cone.mesh as CylinderMesh).bottom_radius, 2.2, 0.01), "Thrust cone must be 4.5->2.2 m")
		var dome := detail.get_node_or_null("TiledDome") as Node3D
		check(dome != null and int(dome.get_meta("plate_count", 0)) >= 8 and int(dome.get_meta("plate_count", 0)) <= 12, "Tiled dome must have 8-12 plates")
		var struts := detail.get_node_or_null("TVCStruts") as Node3D
		check(struts != null and int(struts.get_meta("count", 0)) == 13, "TVC struts must be 13")
		var tori := detail.get_node_or_null("ConduitTori") as Node3D
		check(tori != null and int(tori.get_meta("count", 0)) == 3, "Conduit tori must be 3")
		var clamps := detail.get_node_or_null("ConduitClamps") as Node3D
		check(clamps != null and int(clamps.get_meta("count", 0)) == 24, "Conduit clamps must be 24")
	var skirt := find_node(stack_def, "BlackSkirt") as MeshInstance3D
	check(skirt != null and skirt.mesh is CylinderMesh and near((skirt.mesh as CylinderMesh).height * (stack_def.get_node("Visuals/BoosterSection") as Node3D).scale.y, 2.75, 0.02), "Black skirt must be 2.75 m")
	var chines := find_node(stack_def, "Chines") as Node3D
	check(chines != null and near(float(chines.get_meta("length_m", 0.0)), 5.85, 0.01) and int(chines.get_meta("count", 0)) == 4, "Chines must be 4 x 5.85 m")
	# Tier switching on the stack.
	var sockets_def: Array = stack_def.get_meta("engine_sockets", [])
	var lights_def: Array = stack_def.get_meta("engine_lights", [])
	check(lights_def.size() == 2, "Stack must have 2 engine lights")
	stack_def.set_engine(true, 1.0)
	stack_def.current_throttle = 1.0
	stack_def.propellant_mass = stack_def.max_propellant
	for tier in [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH]:
		stack_def.set_visual_tier(tier)
		stack_def._update_visual_effects(0.0)
		var mmi := stack_def.get_meta("low_multimesh", null) as MultiMeshInstance3D
		var cluster := stack_def.get_meta("cluster_plume", null) as MeshInstance3D
		var inner := stack_def.get_meta("plume_inner", null) as MeshInstance3D
		var shock := stack_def.get_meta("shock_diamonds", null) as MeshInstance3D
		var first_socket := sockets_def[0] as Node3D
		var pc := first_socket.get_node_or_null("PlumeCore") as MeshInstance3D
		var ab := first_socket.get_node_or_null("PlumeAfterburn") as MeshInstance3D
		var core := (stack_def.get_meta("engine_pivots", []) as Array)[0].get_node("Core") as MeshInstance3D
		if tier == QualityTier.Tier.LOW:
			check(mmi != null and mmi.visible, "Low must use MultiMesh plume")
			check(pc != null and not pc.visible, "Low must hide per-engine PlumeCore")
			check(cluster != null and cluster.visible, "Low must keep cluster plume")
			check(inner != null and not inner.visible and shock != null and not shock.visible, "Low must hide inner/shocks")
			check(core != null and core.mesh is ArrayMesh and near((core.mesh as ArrayMesh).get_aabb().size.y, 3.1, 0.02), "Low Raptor must use 12x8 mesh")
			for l in lights_def:
				check(not (l as OmniLight3D).visible, "Low must show no engine lights")
		elif tier == QualityTier.Tier.BALANCED:
			check(mmi != null and not mmi.visible, "Balanced must not use Low MultiMesh")
			check(pc != null and pc.visible, "Balanced must show per-engine PlumeCore")
			check(cluster != null and cluster.visible, "Balanced must show cluster plume")
			check(inner != null and not inner.visible and shock != null and not shock.visible, "Balanced must hide inner/shocks")
			check(ab != null and not ab.visible, "Balanced must hide afterburn")
			check(core != null and core.mesh is CylinderMesh and (core.mesh as CylinderMesh).radial_segments == 16, "Balanced bell must be 16-seg")
			for l in lights_def:
				check((l as OmniLight3D).visible, "Balanced must show 2 engine lights")
		else:
			check(pc != null and pc.visible and cluster != null and cluster.visible, "High must show per-engine + cluster plumes")
			check(inner != null and inner.visible and shock != null and shock.visible, "High must show inner/shocks")
			check(ab != null and ab.visible, "High must show afterburn")
			check(core != null and core.mesh is ArrayMesh, "High bell must use Raptor mesh")
			for l in lights_def:
				check((l as OmniLight3D).visible, "High must show 2 engine lights")
	# Particle budgets per tier on the stack.
	for tier in [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH]:
		stack_def.set_visual_tier(tier)
		var pcnt := count_particles(stack_def)
		if tier == QualityTier.Tier.LOW:
			check(int(pcnt["total"]) <= 300, "Low particle budget exceeded: %d" % int(pcnt["total"]))
		elif tier == QualityTier.Tier.BALANCED:
			check(int(pcnt["total"]) <= 1500 and int(pcnt["total"]) < 800, "Balanced particle budget exceeded: %d" % int(pcnt["total"]))
		else:
			check(int(pcnt["total"]) <= 6000 and int(pcnt["total"]) < 4000, "High particle budget exceeded: %d" % int(pcnt["total"]))
		print("ROUND6_COUNTS tier=%s particles=%s draws=%d" % [QualityTier.tier_label(tier), str(pcnt), count_visible_draws(stack_def)])
	stack_def.set_visual_tier(QualityTier.Tier.HIGH)
	stack_def.set_engine(false, 0.0)
	stack_def.current_throttle = 0.0
	stack_def._update_visual_effects(0.0)

	# ================================================================ 6. Plume formulas
	check(near(VehicleVisualsScript.plume_length_for(0.0, false, 1.0), 13.0, 0.01), "SL plume length at 0 m must be 9+4 fan")
	check(near(VehicleVisualsScript.plume_length_for(10000.0, false, 1.0), 12.0, 0.01), "SL plume length at 10 km must be 12")
	check(near(VehicleVisualsScript.plume_length_for(25000.0, false, 1.0), 15.0, 0.01), "SL plume length at 25 km must be 15")
	check(near(VehicleVisualsScript.plume_length_for(45000.0, false, 1.0), 8.0, 0.01), "SL plume length at 45 km must be 8")
	check(near(VehicleVisualsScript.plume_length_for(45000.0, true, 1.0), 12.0, 0.01), "RVac plume length must be 1.5x SL")
	check(near(VehicleVisualsScript.plume_alpha_for(0.0, false), 0.95, 0.01), "SL alpha at 0 m must be 0.95")
	check(near(VehicleVisualsScript.plume_alpha_for(10000.0, false), 0.90, 0.01), "SL alpha at 10 km must be 0.90")
	check(near(VehicleVisualsScript.plume_alpha_for(25000.0, false), 0.60, 0.01), "SL alpha at 25 km must be 0.60")
	check(near(VehicleVisualsScript.plume_alpha_for(45000.0, false), 0.35, 0.01), "SL alpha at 45 km must be 0.35")
	check(near(VehicleVisualsScript.plume_alpha_for(30000.0, true), 0.45, 0.01), "RVac alpha at 30 km must be 0.45")
	check(near(VehicleVisualsScript.plume_alpha_for(45000.0, true), 0.35, 0.01), "RVac alpha at 45 km must be 0.35")
	check(near(VehicleVisualsScript.plume_flicker_amp(0.0, false), 0.12, 0.01), "SL flicker at 0 m must be 12%")
	check(near(VehicleVisualsScript.plume_flicker_amp(10000.0, false), 0.10, 0.01), "SL flicker at 10 km must be 10%")
	check(near(VehicleVisualsScript.plume_flicker_amp(25000.0, false), 0.08, 0.01), "SL flicker at 25 km must be 8%")
	check(near(VehicleVisualsScript.plume_flicker_amp(45000.0, false), 0.05, 0.01), "SL flicker at 45 km must be 5%")
	check(near(VehicleVisualsScript.plume_flicker_amp(45000.0, true), 0.04, 0.01), "RVac flicker must be 4%")
	check(near(VehicleVisualsScript.plume_brightness(0.5), pow(0.5, 0.8), 0.001), "Plume brightness must be throttle^0.8")
	check(near(VehicleVisualsScript.plume_expanded_radius(0.0, false), 1.0, 0.01) and near(VehicleVisualsScript.plume_expanded_radius(45000.0, false), 2.5, 0.01), "Expanded radius must be 1.0->2.5")
	check(near(VehicleVisualsScript.plume_bend_deg(0.0, false), 0.0, 0.01) and near(VehicleVisualsScript.plume_bend_deg(45000.0, false), 15.0, 0.01), "Bend must be 0->15 deg")
	check(near(VehicleVisualsScript.plume_length_for(10000.0, false, 0.5), 12.0 * lerpf(0.35, 1.0, pow(0.5, 0.6)), 0.01), "Throttle length scaling wrong")

	# ================================================================ 7. Max-Q / camera trauma / hooks
	var collar := stack_def.get_node_or_null("MaxQCollar") as MeshInstance3D
	var puffs := stack_def.get_node_or_null("MaxQPuffs") as GPUParticles3D
	check(collar != null and puffs != null, "Max-Q collar/puffs missing")
	if collar != null:
		check(collar.mesh is CylinderMesh and near((collar.mesh as CylinderMesh).top_radius, 5.0, 0.01) and near((collar.mesh as CylinderMesh).bottom_radius, 4.5, 0.01), "Max-Q collar radii must be 4.5->5.0")
		check(near(float(collar.get_meta("opacity", 0.0)), 0.85, 0.01), "Max-Q collar opacity must be 0.85")
		check(near(float(collar.get_meta("chord_m", 0.0)), 2.5, 0.01), "Max-Q collar base chord must be 2.5 m")
	stack_def.trigger_maxq()
	stack_def._update_visual_effects(0.3)
	check(collar != null and collar.visible, "Max-Q collar not visible after 0.3 s")
	if collar != null:
		check(near(collar.scale.y, 3.0 / 2.5, 0.01), "Max-Q collar chord must reach 3 m")
		check(near((collar.material_override as StandardMaterial3D).albedo_color.a, 0.85, 0.01), "Max-Q collar alpha must reach 0.85")
	check(puffs != null and puffs.visible and puffs.emitting, "Max-Q puffs must emit on High")
	stack_def._update_visual_effects(2.0)
	check(collar != null and not collar.visible and puffs != null and not puffs.visible, "Max-Q collar/puffs must end after window")
	stack_def.set_visual_tier(QualityTier.Tier.LOW)
	stack_def.trigger_maxq()
	stack_def._update_visual_effects(0.3)
	check(puffs != null and not puffs.visible, "Low must not show Max-Q puffs")
	stack_def.set_visual_tier(QualityTier.Tier.HIGH)
	stack_def.maxq_active = false
	# Camera trauma model.
	var cam = gm.camera_controller
	cam.reset_shake()
	cam.add_trauma(0.5)
	check(near(cam.trauma, 0.5, 0.001), "Camera trauma did not add")
	cam._process(0.1)
	check(near(cam.trauma, 0.38, 0.01), "Camera trauma must decay 1.2/s: %.3f" % cam.trauma)
	check(cam.last_shake_offset.length() <= 0.06 + 0.001, "Camera shake offset exceeds 0.06 m: %.3f" % cam.last_shake_offset.length())
	check(cam.last_shake_angle_rad <= deg_to_rad(0.4) + 0.0001, "Camera shake angle exceeds 0.4 deg")
	check(cam.TRAUMA_FREQ_HZ >= 12.0 and cam.TRAUMA_FREQ_HZ <= 25.0, "Camera shake frequency must be 12-25 Hz")
	cam.add_camera_shake(0.2)
	check(cam.trauma > 0.38, "add_camera_shake alias must add trauma")
	cam.reset_shake()
	# GameManager Max-Q hook: T+50-75 s, 10-14 km, Mach 1.0-1.5.
	gm._maxq_triggered = false
	gm.maxq_rumble_events = 0
	gm.staging_manager.mission_elapsed_time = 60.0
	var hook_stack: FlightController = gm.current_stack
	hook_stack.altitude_asl = 12000.0
	hook_stack.total_speed = 420.0
	hook_stack.engine_ignited = false
	gm._update_round6_visual_hooks(0.016)
	check(gm._maxq_triggered and gm.maxq_rumble_events == 1, "Max-Q hook did not trigger at T+60 s / 12 km / 420 m/s")
	check(hook_stack.maxq_active, "Max-Q hook did not activate collar")
	check(cam.trauma >= 0.29, "Max-Q hook did not add +0.30 trauma")
	gm._maxq_triggered = false
	gm.maxq_rumble_events = 0
	hook_stack.maxq_active = false
	hook_stack.maxq_timer = 0.0
	cam.reset_shake()

	# ================================================================ 8. Re-entry / plasma / flap glow / trail
	check(near(VehicleVisualsScript.compute_reentry_heat(55000.0, 7500.0), 1.0, 0.01), "Re-entry heat at 55 km / 7.5 km/s must be 1.0")
	check(VehicleVisualsScript.compute_reentry_heat(30000.0, 1020.0) < 1.0, "Re-entry heat must fall by 30 km / Mach 3")
	check(near(VehicleVisualsScript.flap_heat_factor("FlapLeft"), 1.2, 0.01) and near(VehicleVisualsScript.flap_heat_factor("AftLeft"), 0.6, 0.01) and near(VehicleVisualsScript.flap_heat_factor("Other"), 0.3, 0.01), "Flap heat factors must be 1.2/0.6/0.3")
	var c0 := VehicleVisualsScript.flap_heat_color(0.0, 1.0)
	var c1 := VehicleVisualsScript.flap_heat_color(0.5, 1.0)
	var c2 := VehicleVisualsScript.flap_heat_color(1.0, 1.0)
	check(c0.r > c0.g and c1.r > 0.9 and c1.g > 0.2 and c2.r > 0.9 and c2.g > 0.8, "Flap heat colour ramp dark red->orange->warm white wrong")
	var ship_re := await add_vehicle(main, "res://scenes/ship.tscn", 70.0, 50.0, design_a, Vector3(12000, 300, 5000))
	ship_re.set_visual_tier(QualityTier.Tier.HIGH)
	ship_re.set_reentry_heat_override(0.9)
	ship_re._update_visual_effects(0.0)
	check(near(ship_re.entry_heat, 0.9, 0.01), "Re-entry heat override not applied")
	var shell := ship_re.get_meta("plasma_shell", null) as MeshInstance3D
	check(shell != null and shell.visible, "Plasma shell not visible at heat 0.9")
	if shell != null:
		check(near(float(shell.get_meta("arc_deg", 0.0)), 116.5, 0.1), "Plasma shell arc must be 105-128 deg")
		check(near(float(shell.get_meta("radius_m", 0.0)), 4.9, 0.01), "Plasma shell must sit 0.4 m off the 4.5 m hull")
		check(near(float((shell.material_override as ShaderMaterial).get_shader_parameter("heat")), 0.9, 0.01), "Plasma shader heat not updated")
	var flap_nodes: Array = ship_re.get_meta("flap_nodes", [])
	var flap_mats: Array = ship_re.get_meta("flap_materials", [])
	check(flap_nodes.size() >= 4 and flap_mats.size() == flap_nodes.size(), "Ship flap materials missing")
	for fm in flap_mats:
		var sm := fm as StandardMaterial3D
		check(sm != null and sm.emission_enabled and sm.emission_energy_multiplier > 0.0, "Flap glow not enabled at heat 0.9")
	var trail := ship_re.get_meta("reentry_trail", null) as GPUParticles3D
	var sparks := ship_re.get_meta("reentry_sparks", null) as GPUParticles3D
	var smoke := ship_re.get_meta("reentry_smoke", null) as GPUParticles3D
	var ribbon := ship_re.get_meta("reentry_ribbon", null) as MeshInstance3D
	check(trail != null and trail.visible and trail.emitting, "High re-entry trail not emitting")
	check(sparks != null and sparks.visible and smoke != null and smoke.visible, "High re-entry sparks/smoke not visible")
	check(ribbon != null and not ribbon.visible, "High must not use Low ribbon")
	ship_re.set_visual_tier(QualityTier.Tier.BALANCED)
	ship_re._update_visual_effects(0.0)
	check(trail != null and trail.visible and trail.amount == 60, "Balanced trail must be 60 particles")
	check(sparks != null and not sparks.visible and smoke != null and not smoke.visible, "Balanced must hide sparks/smoke")
	ship_re.set_visual_tier(QualityTier.Tier.LOW)
	ship_re._update_visual_effects(0.0)
	check(trail != null and not trail.visible and ribbon != null and ribbon.visible, "Low must use ribbon instead of trail particles")
	ship_re.set_visual_tier(QualityTier.Tier.HIGH)
	# Cool down over 20 s.
	ship_re.set_reentry_heat_override(0.0)
	for i in 25:
		ship_re._update_visual_effects(1.0)
	check(ship_re.entry_heat < 0.05, "Re-entry heat did not cool down: %.3f" % ship_re.entry_heat)
	# Booster entry burn: 3 centre engines, 10 s visual burn.
	var booster_re: FlightController = await add_vehicle(main, "res://scenes/booster.tscn", 70.0, 50.0, design_a, Vector3(12300, 300, 5000))
	booster_re.trigger_entry_burn(8.0)
	booster_re._update_visual_effects(0.0)
	check(booster_re.entry_burn_timer > 0.0 and booster_re.entry_burn_active, "Booster entry burn not active")
	var burn_active := 0
	for s in booster_re.get_meta("engine_sockets", []):
		var pc := (s as Node3D).get_node_or_null("PlumeCore") as MeshInstance3D
		if pc != null and pc.visible:
			burn_active += 1
	check(burn_active == 3, "Booster entry burn must light 3 centre engines, got %d" % burn_active)
	var bcluster := booster_re.get_meta("cluster_plume", null) as MeshInstance3D
	check(bcluster != null and bcluster.visible, "Booster entry burn cluster plume missing")
	booster_re._update_visual_effects(8.1)
	check(booster_re.entry_burn_timer <= 0.0, "Booster entry burn did not end")

	# ================================================================ 9. Landing legs / dust / touchdown
	var ship_land: FlightController = await add_vehicle(main, "res://scenes/ship.tscn", 70.0, 50.0, design_a, Vector3(12600, 300, 5000))
	var legs := ship_land.get_node_or_null("LandingLegs") as Node3D
	check(legs != null and legs.get_parent() == ship_land, "Ship legs must be in body space")
	if legs != null:
		check(legs.visible, "Stowed legs must stay visible")
		var foot0 := legs.get_child(0).get_node_or_null("Foot") as MeshInstance3D
		check(foot0 != null and near(foot0.position.x, 4.8, 0.05) and near(foot0.position.y, 0.15, 0.01), "Stowed foot position wrong")
		check(legs.get_child(0).get_node_or_null("Latch1") != null and (legs.get_child(0).get_node("Latch1") as MeshInstance3D).visible, "Stowed latches must be visible")
		check(legs.get_child(0).get_node_or_null("Latch2") != null, "Second latch missing")
		# 2.8 s deploy: 0.25 latch, 2.05 swing, 0.5 lock + bounce.
		ship_land.deploy_legs(true)
		var bounce_seen := false
		for i in 168:
			ship_land._update_landing_gear(1.0 / 60.0)
			ship_land._update_leg_visuals(1.0 / 60.0)
			var f := legs.get_child(0).get_node_or_null("Foot") as MeshInstance3D
			if f != null and f.position.y > 0.155:
				bounce_seen = true
			check(legs.scale.is_equal_approx(Vector3.ONE), "Legs must never scale from zero")
		check(near(ship_land.leg_extension, 1.0, 0.001), "Legs did not reach 1.0 after 2.8 s")
		var foot1 := legs.get_child(0).get_node_or_null("Foot") as MeshInstance3D
		check(foot1 != null and near(foot1.position.x, 7.5, 0.1) and near(foot1.position.y, 0.15, 0.02), "Deployed foot must be at radius 7.5 m, y 0.15")
		check(bounce_seen, "Leg lock bounce not seen")
		check(not (legs.get_child(0).get_node("Latch1") as MeshInstance3D).visible, "Latches must hide after deploy")
		# Retract 1.5 s.
		ship_land.deploy_legs(false)
		for i in 90:
			ship_land._update_landing_gear(1.0 / 60.0)
			ship_land._update_leg_visuals(1.0 / 60.0)
		check(near(ship_land.leg_extension, 0.0, 0.001), "Legs did not retract in 1.5 s")
		check((legs.get_child(0).get_node("Latch1") as MeshInstance3D).visible, "Latches must show when stowed")
	# Dust formulas and visuals.
	check(near(VehicleVisualsScript.dust_g(0.0, 1.0), 1.0, 0.001) and near(VehicleVisualsScript.dust_g(40.0, 1.0), 0.0, 0.001), "Dust g formula wrong")
	check(near(VehicleVisualsScript.dust_fan_radius(1.0), 100.0, 0.01) and near(VehicleVisualsScript.dust_ring_radius(1.0), 9.0, 0.01), "Dust fan/ring radius wrong")
	ship_land.altitude_asl = 0.0
	ship_land.set_engine(true, 1.0)
	ship_land.current_throttle = 1.0
	ship_land.propellant_mass = ship_land.max_propellant
	ship_land.set_visual_tier(QualityTier.Tier.HIGH)
	ship_land._update_visual_effects(0.0)
	var fan := ship_land.get_meta("dust_fan", null) as MeshInstance3D
	var ring := ship_land.get_meta("dust_ring", null) as MeshInstance3D
	var dust_p := ship_land.get_meta("dust_particles", null) as GPUParticles3D
	var decal := ship_land.get_meta("dust_decal", null) as MeshInstance3D
	var ground_light := ship_land.get_meta("ground_light", null) as OmniLight3D
	check(fan != null and fan.visible and near(fan.scale.x, 100.0, 0.1), "Dust fan radius must be 100 m at g=1")
	check(ring != null and ring.visible and near(ring.scale.x, 9.0, 0.1), "Dust ring radius must be 9 m at g=1")
	check(dust_p != null and dust_p.visible and dust_p.amount == 400, "High dust particles must be 400")
	check(decal != null and not decal.visible, "High must not show Low dust decal")
	check(ground_light != null and ground_light.visible and near(ground_light.light_energy, 3.0, 0.05) and near(ground_light.omni_range, 80.0, 0.1), "Ground light must be 80 m / energy 3*g")
	ship_land.set_visual_tier(QualityTier.Tier.LOW)
	ship_land._update_visual_effects(0.0)
	check(dust_p != null and not dust_p.visible and decal != null and decal.visible, "Low must use dust decal, not particles")
	ship_land.set_visual_tier(QualityTier.Tier.HIGH)
	ship_land.trigger_touchdown_fx()
	check(near(ship_land.touchdown_compress, 0.08, 0.001), "Touchdown compress must be 8 cm")
	var vis_root := ship_land.get_node("Visuals") as Node3D
	ship_land._update_leg_visuals(0.0)
	check(near(vis_root.position.y, ship_land._visual_base_y - 0.08, 0.001), "Touchdown compress not applied to visuals")
	ship_land._update_leg_visuals(1.0)
	check(ship_land.touchdown_compress < 0.08, "Touchdown compress did not recover")

	# ================================================================ 10. Staging vent / ignition hold / soot
	ship_land.set_engine(false, 0.0)
	ship_land.current_throttle = 0.0
	ship_land._update_visual_effects(0.0)
	ship_land.trigger_staging_vent()
	ship_land._update_visual_effects(0.0)
	var vent := ship_land.get_meta("staging_vent", null) as GPUParticles3D
	check(vent != null and vent.visible and vent.emitting, "Staging vent not emitting on High")
	ship_land.set_visual_tier(QualityTier.Tier.LOW)
	ship_land._update_visual_effects(0.0)
	check(vent != null and not vent.visible, "Low must hide staging vent")
	ship_land.set_visual_tier(QualityTier.Tier.HIGH)
	ship_land.visual_ignition_hold = 0.3
	ship_land.set_engine(true, 1.0)
	ship_land.current_throttle = 1.0
	ship_land.propellant_mass = ship_land.max_propellant
	ship_land._update_visual_effects(0.0)
	var scluster := ship_land.get_meta("cluster_plume", null) as MeshInstance3D
	check(scluster != null and not scluster.visible, "Ship ignition hold must delay plume")
	ship_land._update_visual_effects(0.31)
	check(scluster != null and scluster.visible, "Ship plume must appear after 300 ms hold")
	# Soot accumulates and resets on refuel.
	ship_land.set_visual_tier(QualityTier.Tier.HIGH)
	ship_land.soot_level = 0.0
	ship_land._update_visual_effects(1.0)
	check(ship_land.soot_level > 0.0, "Soot did not accumulate")
	var hull_mats: Array = ship_land.get_meta("hull_materials", [])
	check(hull_mats.size() >= 1 and float((hull_mats[0] as ShaderMaterial).get_shader_parameter("soot")) > 0.0, "Hull soot shader parameter not updated")
	ship_land.refuel()
	check(near(ship_land.soot_level, 0.0, 0.001), "Refuel must reset soot")
	check(near(float((hull_mats[0] as ShaderMaterial).get_shader_parameter("soot")), 0.0, 0.001), "Refuel must reset hull soot shader")
	check(ship_land.refuel_count == 1 and near(ship_land.propellant_mass, ship_land.max_propellant, 0.01), "Refuel must refill propellant")
	ship_land.set_engine(false, 0.0)
	ship_land.current_throttle = 0.0
	ship_land._update_visual_effects(0.0)

	# ================================================================ 11. Pad effects
	var site: LaunchSite = gm.launch_site
	check(site.get_lox_mist_streams().size() == 3, "Pad must have 3 LOX mist streams")
	check(site.get_ground_fan() != null and site.get_frost() != null, "Pad ground fan/frost missing")
	site.reset_launch_site()
	site.trigger_ignition_deluge()
	check(site.lox_mist_active and not site.ground_fan_active, "Ignition must start LOX mist only")
	for p in site.get_lox_mist_streams():
		check((p as CPUParticles3D).emitting, "LOX mist stream not emitting")
	site.trigger_liftoff()
	check(site.ground_fan_active and site.get_ground_fan().emitting, "Liftoff must start ground fan")
	check(site.frost_timer > 19.9 and site.get_frost().visible, "Liftoff must start 20 s frost")
	site._process(19.9)
	check(site.frost_timer > 0.0 and site.get_frost().visible, "Frost must last 20 s")
	site._process(0.2)
	check(site.frost_timer <= 0.0 and not site.get_frost().visible, "Frost must end after 20 s")
	check(site.get_active_emitters().size() == 2, "Pad must keep exactly 2 active emitters")
	site.reset_launch_site()

	# ================================================================ 12. Tiers / Slow Intel / renderer
	check(QualityTier.plume_segments(QualityTier.Tier.LOW) == 12 and QualityTier.plume_segments(QualityTier.Tier.BALANCED) == 16 and QualityTier.plume_segments(QualityTier.Tier.HIGH) == 24, "Plume segment budgets wrong")
	check(QualityTier.plume_lights(QualityTier.Tier.LOW) == 0 and QualityTier.plume_lights(QualityTier.Tier.BALANCED) == 2 and QualityTier.plume_lights(QualityTier.Tier.HIGH) == 2, "Plume light budgets wrong")
	check(QualityTier.max_particles(QualityTier.Tier.LOW) == 300 and QualityTier.max_particles(QualityTier.Tier.BALANCED) == 1500 and QualityTier.max_particles(QualityTier.Tier.HIGH) == 6000, "Particle budgets wrong")
	check(QualityTier.max_puffs(QualityTier.Tier.LOW) == 0 and QualityTier.max_puffs(QualityTier.Tier.BALANCED) == 8 and QualityTier.max_puffs(QualityTier.Tier.HIGH) == 24, "Max-Q puff budgets wrong")
	check(QualityTier.trail_particles(QualityTier.Tier.LOW) == 0 and QualityTier.trail_particles(QualityTier.Tier.BALANCED) == 60 and QualityTier.trail_particles(QualityTier.Tier.HIGH) == 300, "Trail budgets wrong")
	check(QualityTier.dust_particles(QualityTier.Tier.LOW) == 0 and QualityTier.dust_particles(QualityTier.Tier.BALANCED) == 60 and QualityTier.dust_particles(QualityTier.Tier.HIGH) == 400, "Dust budgets wrong")
	check(not QualityTier.is_gpu_particle_tier(QualityTier.Tier.LOW) and QualityTier.is_gpu_particle_tier(QualityTier.Tier.BALANCED) and QualityTier.is_gpu_particle_tier(QualityTier.Tier.HIGH), "GPU particles must be Balanced/High only")
	var slow := QualityTier.slow_intel_profile()
	check(float(slow.get("render_scale", 0.0)) >= 0.75 and float(slow.get("render_scale", 0.0)) <= 0.85, "Slow Intel render scale must be 0.75-0.85")
	check(not bool(slow.get("volumetric_fog", true)) and not bool(slow.get("ssao", true)), "Slow Intel must turn off SSAO/volumetric fog")
	check(int(slow.get("tier", -1)) == QualityTier.Tier.HIGH, "Slow Intel must keep High")
	menu._set_tier(QualityTier.Tier.HIGH)
	var mitigated := QualityTier.apply_slow_intel_mitigation(main)
	check(QualityTier.current_tier == QualityTier.Tier.HIGH, "Slow Intel mitigation must keep High")
	check(root.scaling_3d_scale >= 0.75 and root.scaling_3d_scale <= 0.8501, "Slow Intel mitigation render scale out of range")
	check(str(mitigated.get("effects", "")) == "full" and not bool(mitigated.get("effects_cut", false)), "Slow Intel mitigation must not cut effects")
	menu._set_tier(QualityTier.Tier.HIGH)
	check(QualityTier.renderer_label() == "Mobile", "Renderer must be Mobile")
	check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "mobile", "Project renderer must be Mobile")
	check(not str(ProjectSettings.get_setting("rendering/renderer/rendering_method")).contains("forward_plus"), "Forward+ must not be used")

	# ================================================================ 13. Staging integration
	gm.set_rocket_design(design_a)
	await process_frame
	var sm = gm.staging_manager
	sm.configure_mission(gm.get_selected_mission(), design_a)
	sm.current_state = StagingManagerScript.MissionState.ASCENT
	sm.perform_stage_separation()
	check(is_instance_valid(gm.current_ship) and gm.current_ship.design_ref == design_a, "Staged ship did not receive RocketDesign")
	check(is_instance_valid(gm.current_booster) and gm.current_booster.design_ref == design_a, "Staged booster did not receive RocketDesign")
	if is_instance_valid(gm.current_ship):
		check(near(gm.current_ship.visual_ignition_hold, 0.3, 0.001), "Ship ignition hold must be 300 ms after separation")
		check(gm.current_ship.staging_vent_timer > 0.0, "Ship staging vent not triggered")
	if is_instance_valid(gm.current_booster):
		check(gm.current_booster.staging_vent_timer > 0.0, "Booster staging vent not triggered")
	await process_frame

	# ================================================================ 14. Deliverables
	var shots := [
		"pad_underside.png", "stack_on_pad.png", "liftoff_plumes.png", "maxq_collar.png",
		"staging_separation.png", "booster_entry_burn.png", "ship_belly_plasma_flap_glow.png",
		"belly_flop_flip.png", "landing_burn_legs.png", "touchdown_dust.png", "low_vs_high.png",
		"orbit_100km.png", "orbit_200km.png",
	]
	for shot in shots:
		var path: String = "res://docs/screenshots/round6/" + str(shot)
		check(FileAccess.file_exists(path), "Screenshot missing: " + shot)
		if FileAccess.file_exists(path):
			var bytes := FileAccess.get_file_as_bytes(path)
			check(bytes.size() > 1000 and bytes.slice(0, 8).get_string_from_ascii().begins_with("\u0089PNG"), "Screenshot not a PNG: " + shot)
	var results_path := "res://docs/visuals_results.json"
	check(FileAccess.file_exists(results_path), "docs/visuals_results.json missing")
	if FileAccess.file_exists(results_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(results_path))
		check(parsed is Dictionary, "docs/visuals_results.json is not valid JSON")
		if parsed is Dictionary:
			var d := parsed as Dictionary
			for key in ["pass", "renderer", "tiers", "engine_layouts", "height_tests", "qa_m4", "qa_m5", "screenshots", "notes"]:
				check(d.has(key), "docs/visuals_results.json missing key: " + key)

	main.queue_free()
	await process_frame
	print("ROUND6_VISUALS_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
