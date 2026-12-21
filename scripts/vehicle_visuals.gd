extends RefCounted
const FillSwitchScript = preload("res://scripts/fill_switches.gd")
## Round 6 vehicle visuals: variable per-engine Raptor/RVac bells, per-engine
## overlapping plumes, underside detail, hull/soot/hex-tile materials, landing
## legs, re-entry plasma/flap glow/trail, Max-Q collar/puffs, staging vent,
## landing dust and tier-specific budgets. All geometry is procedural or built
## from the saved Raptor/RVac meshes; nothing here changes flight physics.

const RocketSpecScript = preload("res://scripts/rocket_spec.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
const EXHAUST_SHADER_PATH := "res://assets/exhaust.gdshader"
const SURFACE_SHADER_PATH := "res://assets/vehicle_surface.gdshader"
const PLASMA_SHADER_PATH := "res://assets/plasma.gdshader"
const MESH_SL := "res://assets/meshes/raptor_sl.mesh"
const MESH_SL_LOW := "res://assets/meshes/raptor_sl_low.mesh"
const MESH_VAC := "res://assets/meshes/raptor_vac.mesh"
const MESH_VAC_LOW := "res://assets/meshes/raptor_vac_low.mesh"

const TIER_LOW := 0
const TIER_BALANCED := 1
const TIER_HIGH := 2

const PLUME_CORE_COLOR := Color(1.0, 0.949, 0.784, 1.0) # #fff2c8
const PLUME_MID_COLOR := Color(1.0, 0.541, 0.227, 1.0) # #ff8a3a
const PLUME_TAIL_COLOR := Color(0.478, 0.424, 1.0, 1.0) # #7a6cff
const PLUME_TAIL_BLUE := Color(0.31, 0.49, 1.0, 1.0) # #4f7dff
const PLUME_VAC_CORE := Color(0.91, 0.94, 1.0, 1.0) # #e8f0ff
const PLUME_VAC_TAIL := Color(0.56, 0.66, 1.0, 1.0) # #8fa8ff
const GREEN_FLASH := Color(0.49, 1.0, 0.69, 1.0) # #7dffb0
const BELL_METAL := Color(0.227, 0.239, 0.259, 1.0) # #3a3d42
const BELL_HIGHLIGHT := Color(0.333, 0.345, 0.369, 1.0) # #55585e
const BELL_HEAT_TINT := Color(0.42, 0.353, 0.29, 1.0) # #6b5a4a
const HULL_STEEL := Color(0.725, 0.737, 0.753, 1.0) # #b9bcc0

const RAPTOR_SL_HEIGHT := 3.1
const RAPTOR_VAC_HEIGHT := 4.4
const RAPTOR_SL_SOCKET_H := 2.91
const RAPTOR_VAC_SOCKET_H := 4.4
const CLUSTER_START_OFFSET := 3.0
const CLUSTER_RADIUS := 4.9
const CLUSTER_ALPHA := 0.45
const MAXQ_COLLAR_OPACITY := 0.85
const MAXQ_COLLAR_CHORD := 2.5
const MAXQ_IN_S := 0.3
const MAXQ_OUT_S := 0.6
const MAXQ_HOLD_S := 1.2
const LEG_DEPLOY_S := 2.8
const LEG_RETRACT_S := 1.5
const LEG_HINGE_HEIGHT := 1.8
const LEG_LENGTH := 5.2
const LEG_DEPLOY_ANGLE_DEG := 35.0
const LEG_FOOT_RADIUS := 7.5
const LEG_PAD_SIZE := 1.0
const LEG_THICKNESS := 0.22
const TOUCHDOWN_COMPRESS_M := 0.08
const DUST_FAN_BASE := 30.0
const DUST_FAN_GAIN := 70.0
const DUST_RING_BASE := 3.0
const DUST_RING_GAIN := 6.0
const GROUND_LIGHT_RANGE := 80.0
const GROUND_LIGHT_ENERGY := 3.0

# ------------------------------------------------------------------ helpers

static func _design_id(body: RigidBody3D, prop: String, fallback: String) -> String:
	var value = body.get(prop)
	if value == null:
		return fallback
	var s := str(value)
	return s if s != "" else fallback

static func _design_field(design, prop: String, fallback: String) -> String:
	if design == null:
		return fallback
	var value = design.get(prop)
	if value == null:
		return fallback
	var s := str(value)
	return s if s != "" else fallback

static func _part(category: String, id: String) -> Dictionary:
	var p := PartCatalogScript.get_part(category, id)
	if p.is_empty():
		p = PartCatalogScript.get_part(category, PartCatalogScript.get_default_id(category))
	return p

static func _no_shadow(node: Node3D) -> void:
	node.add_to_group("no_shadow")
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, no_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	if no_shadow:
		_no_shadow(mi)
	parent.add_child(mi)
	return mi

static func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

static func _additive_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m

static func particle_mesh(color: Color, glowing: bool = false) -> PrimitiveMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false
	mat.vertex_color_use_as_albedo = true
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([Color(1,1,1,1), Color(1,1,1,0.7), Color(1,1,1,0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5,0.5)
	texture.fill_to = Vector2(1,0.5)
	mat.albedo_texture = texture
	mat.emission_enabled = glowing
	mat.emission = color
	mesh.material = mat
	return mesh

static func additive_particle_mesh(color: Color) -> PrimitiveMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	gradient.colors = PackedColorArray([Color(1,1,1,1), Color(1,1,1,0.65), Color(1,1,1,0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5,0.5)
	texture.fill_to = Vector2(1,0.5)
	mat.albedo_texture = texture
	mesh.material = mat
	return mesh

# ------------------------------------------------------------------ formulas

static func plume_length_for(alt: float, vac: bool, throttle: float) -> float:
	var base := 9.0
	if alt <= 10000.0:
		base = lerpf(9.0, 12.0, clampf(alt / 10000.0, 0.0, 1.0))
	elif alt <= 25000.0:
		base = lerpf(12.0, 15.0, clampf((alt - 10000.0) / 15000.0, 0.0, 1.0))
	else:
		base = lerpf(15.0, 8.0, clampf((alt - 25000.0) / 20000.0, 0.0, 1.0))
	if vac:
		base *= 1.5
	if alt < 30.0:
		base += 4.0
	var t := clampf(throttle, 0.0, 1.0)
	return base * lerpf(0.35, 1.0, pow(t, 0.6))

static func plume_alpha_for(alt: float, vac: bool) -> float:
	if vac:
		return 0.45 if alt < 45000.0 else 0.35
	if alt <= 0.0:
		return 0.95
	if alt <= 10000.0:
		return lerpf(0.95, 0.9, alt / 10000.0)
	if alt <= 25000.0:
		return lerpf(0.9, 0.6, (alt - 10000.0) / 15000.0)
	if alt <= 45000.0:
		return lerpf(0.6, 0.35, (alt - 25000.0) / 20000.0)
	return 0.35

static func plume_flicker_amp(alt: float, vac: bool) -> float:
	if vac:
		return 0.04
	if alt <= 10000.0:
		return lerpf(0.12, 0.10, clampf(alt / 10000.0, 0.0, 1.0))
	if alt <= 25000.0:
		return lerpf(0.10, 0.08, (alt - 10000.0) / 15000.0)
	if alt <= 45000.0:
		return lerpf(0.08, 0.05, (alt - 25000.0) / 20000.0)
	return 0.04

static func plume_brightness(throttle: float) -> float:
	return pow(clampf(throttle, 0.0, 1.0), 0.8)

# Round 23 Intel High plume LOD: per-engine cones collapse to the cluster,
# inner cone and shock diamonds above 3.2 km; they return below 3.0 km.
const PLUME_LOD_ON_ALT_M := 3200.0
const PLUME_LOD_OFF_ALT_M := 3000.0

static func plume_lod_for(alt: float, was_lod: bool, weak_gpu: bool, tier: int) -> bool:
	var fill_mode := FillSwitchScript.plume_mode
	if fill_mode == 1:
		return false
	if fill_mode == 2:
		if was_lod:
			return float(alt) > PLUME_LOD_OFF_ALT_M
		return float(alt) > PLUME_LOD_ON_ALT_M
	if not weak_gpu or int(tier) != TIER_HIGH:
		return false
	if was_lod:
		return float(alt) > PLUME_LOD_OFF_ALT_M
	return float(alt) > PLUME_LOD_ON_ALT_M

static func _plume_set(cache: Dictionary, mat: ShaderMaterial, param: String, value: Variant) -> void:
	if mat == null:
		return
	var key := "%d:%s" % [mat.get_instance_id(), param]
	if cache.has(key):
		var old = cache[key]
		if old is float and value is float and is_equal_approx(float(old), float(value)):
			return
		if old == value:
			return
	cache[key] = value
	mat.set_shader_parameter(param, value)

static func plume_expanded_radius(alt: float, vac: bool) -> float:
	if vac:
		return 2.5
	return lerpf(1.0, 2.5, clampf(alt / 45000.0, 0.0, 1.0))

static func plume_bend_deg(alt: float, vac: bool) -> float:
	if vac:
		return 15.0
	return lerpf(0.0, 15.0, clampf(alt / 45000.0, 0.0, 1.0))

static func compute_reentry_heat(alt: float, speed: float) -> float:
	var rho := AtmosphereScript.get_density(alt)
	var rho_ref := AtmosphereScript.get_density(55000.0)
	if rho_ref <= 0.000000001:
		return 0.0
	var v_ref := 7500.0
	return clampf((rho * speed * speed) / (rho_ref * v_ref * v_ref), 0.0, 1.0)

static func flap_heat_factor(flap_name: String) -> float:
	if flap_name.begins_with("Flap"):
		return 1.2
	if flap_name.begins_with("Aft"):
		return 0.6
	return 0.3

static func flap_heat_color(heat: float, factor: float) -> Color:
	var h := clampf(heat * factor, 0.0, 1.2)
	var dark_red := Color(0.25, 0.02, 0.02)
	var orange := Color(1.0, 0.353, 0.102) # #ff5a1a
	var warm_white := Color(1.0, 0.941, 0.784) # #fff0c8
	if h <= 0.5:
		return dark_red.lerp(orange, clampf(h / 0.5, 0.0, 1.0))
	return orange.lerp(warm_white, clampf((h - 0.5) / 0.5, 0.0, 1.0))

static func dust_g(alt: float, throttle: float) -> float:
	return clampf(1.0 - alt / 40.0, 0.0, 1.0) * clampf(throttle, 0.0, 1.0)

static func dust_fan_radius(g: float) -> float:
	return DUST_FAN_BASE + DUST_FAN_GAIN * clampf(g, 0.0, 1.0)

static func dust_ring_radius(g: float) -> float:
	return DUST_RING_BASE + DUST_RING_GAIN * clampf(g, 0.0, 1.0)

# ------------------------------------------------------------------ build

static func build(body: RigidBody3D, design = null) -> void:
	var visuals: Node3D = body.get_node_or_null("Visuals")
	# QA M5: RocketDesign (livery_id, nose_id, fins_id) is passed into build().
	var livery_id := _design_field(design, "livery_id", _design_id(body, "design_livery_id", "stainless"))
	var nose_id := _design_field(design, "nose_id", _design_id(body, "design_nose_id", "starship_nose"))
	var fins_id := _design_field(design, "fins_id", _design_id(body, "design_fins_id", "grid_fins"))
	var booster_engine_id := _design_field(design, "booster_engine_id", _design_id(body, "design_booster_engine_id", "raptor_cluster"))
	var ship_engine_id := _design_field(design, "ship_engine_id", _design_id(body, "design_ship_engine_id", "vector_3"))
	var livery := PartCatalogScript.get_part("livery", livery_id)
	if livery.is_empty():
		livery = PartCatalogScript.get_part("livery", "stainless")
	var primary: Color = livery.get("primary_color", Color(0.86, 0.88, 0.9))
	var secondary: Color = livery.get("secondary_color", Color(0.1, 0.1, 0.12))
	var nose_part := PartCatalogScript.get_part("nose", nose_id)
	if nose_part.is_empty():
		nose_part = PartCatalogScript.get_part("nose", "starship_nose")
	var nose_length := float(nose_part.get("length_m", 18.0))
	var nose_top_radius := 0.5
	match nose_id:
		"needle_nose":
			nose_top_radius = 0.12
		"cargo_blunt":
			nose_top_radius = 2.6
		"orbital_cap":
			nose_top_radius = 1.1
		_:
			nose_top_radius = 0.5
	var fins_part := PartCatalogScript.get_part("fins", fins_id)
	if fins_part.is_empty():
		fins_part = PartCatalogScript.get_part("fins", "grid_fins")
	var fins_color: Color = fins_part.get("color", Color(0.18, 0.2, 0.22))
	var fins_length := float(fins_part.get("length_m", 4.0))
	var fins_factor := clampf(fins_length / 4.0, 0.25, 2.0)

	var metal := ShaderMaterial.new()
	metal.shader = preload(SURFACE_SHADER_PATH)
	metal.set_shader_parameter("primary_color", Vector3(primary.r, primary.g, primary.b))
	metal.set_shader_parameter("secondary_color", Vector3(secondary.r, secondary.g, secondary.b))
	metal.set_shader_parameter("soot", 0.0)
	metal.set_shader_parameter("heat", 0.0)
	metal.set_shader_parameter("tile_glow", 0.0)
	metal.set_shader_parameter("tile_step", 0.25)
	metal.set_shader_parameter("tile_arc_deg", 116.5)
	metal.set_shader_parameter("hull_metal", 1.0)
	metal.set_shader_parameter("roughness_base", 0.28)
	metal.set_meta("primary_color", primary)
	metal.set_meta("secondary_color", secondary)
	var ship_metal := metal.duplicate() as ShaderMaterial
	ship_metal.set_shader_parameter("heat_shield", true)
	ship_metal.set_shader_parameter("primary_color", Vector3(primary.r, primary.g, primary.b))
	ship_metal.set_shader_parameter("secondary_color", Vector3(secondary.r, secondary.g, secondary.b))
	ship_metal.set_meta("primary_color", primary)
	ship_metal.set_meta("secondary_color", secondary)
	# Round 28: per-tank finishes. Empty finish keeps the legacy livery appearance.
	_apply_tank_finish(metal, str(design.get("booster_finish")) if design != null else "")
	_apply_tank_finish(ship_metal, str(design.get("ship_finish")) if design != null else "")
	var trim_mat := _mat(secondary, 0.7, 0.42)
	var fins_mat := _mat(fins_color, 0.7, 0.45)
	var bell_mat := _mat(BELL_METAL, 0.9, 0.35)
	bell_mat.emission_enabled = true
	bell_mat.emission = BELL_HEAT_TINT
	bell_mat.emission_energy_multiplier = 0.0
	bell_mat.metallic_specular = 0.6

	var hull_materials: Array[ShaderMaterial] = [metal, ship_metal]
	var flap_nodes: Array[MeshInstance3D] = []
	var flap_materials: Array[StandardMaterial3D] = []

	if visuals:
		for node in visuals.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := node as MeshInstance3D
			var node_name := str(node.name)
			if node.name in ["TankBody", "MainBarrel", "NoseCone"]:
				mesh_node.material_override = ship_metal if body.vehicle_name == "Ship" or node.get_parent().name == "ShipSection" else metal
			if node.name == "HeatShieldTiles":
				node.visible = false # Replaced by flush surface shader, not intersecting cylinders.
			if node.name == "InterstageRing":
				mesh_node.material_override = trim_mat
			if node.name == "NoseCone" and mesh_node.mesh is CylinderMesh:
				var nose_mesh := mesh_node.mesh.duplicate() as CylinderMesh
				nose_mesh.height = nose_length
				nose_mesh.top_radius = nose_top_radius
				nose_mesh.bottom_radius = 4.5
				mesh_node.mesh = nose_mesh
				mesh_node.position.y = 8.0 + nose_length * 0.5
			if node_name.begins_with("Fin"):
				mesh_node.material_override = fins_mat
				if mesh_node.mesh is BoxMesh:
					var fin_mesh := mesh_node.mesh.duplicate() as BoxMesh
					fin_mesh.size = Vector3(fin_mesh.size.x, fin_mesh.size.y, 3.5 * fins_factor)
					mesh_node.mesh = fin_mesh
					var fp := mesh_node.position
					if absf(fp.z) >= absf(fp.x):
						fp.z = signf(fp.z) * 5.8 * fins_factor
					else:
						fp.x = signf(fp.x) * 5.8 * fins_factor
					mesh_node.position = fp
			if node_name in ["FlapLeft", "FlapRight", "AftLeft", "AftRight"]:
				mesh_node.material_override = fins_mat
				flap_nodes.append(mesh_node)
				flap_materials.append(fins_mat)
				if mesh_node.mesh is BoxMesh:
					var flap_mesh := mesh_node.mesh.duplicate() as BoxMesh
					var base_len := 3.8 if node_name.begins_with("Flap") else 5.2
					flap_mesh.size = Vector3(flap_mesh.size.x, flap_mesh.size.y, base_len * fins_factor)
					mesh_node.mesh = flap_mesh
					var rp := mesh_node.position
					var base_r := 4.8 if node_name.begins_with("Flap") else 5.2
					rp.z = signf(rp.z) * base_r * fins_factor
					mesh_node.position = rp

	# --- Geometry-driven hull, nose, skirt, chines and hot-stage truss --------
	_build_hull_details(body, visuals, design, nose_length, trim_mat)

	# --- Landing legs in body space (QA M4) -----------------------------------
	_build_legs(body, visuals)

	# --- Engine rig, sockets, plumes, underside detail and lights -------------
	var vname: String = str(body.get("vehicle_name"))
	var engine_id: String = ship_engine_id if vname == "Ship" else booster_engine_id
	var category: String = "ship_engine" if vname == "Ship" else "booster_engine"
	var spec = RocketSpecScript.for_engine(category, engine_id)
	_build_engine_rig(body, visuals, spec, engine_id, bell_mat)

	# --- RCS jets -------------------------------------------------------------
	var jets := CPUParticles3D.new()
	jets.name = "RCSJets"
	jets.amount = 8
	jets.lifetime = 0.14
	jets.emitting = false
	jets.mesh = particle_mesh(Color(0.62, 0.82, 1.0), true)
	jets.position = Vector3(4.5, 40, 0)
	jets.direction = Vector3.RIGHT
	jets.spread = 22.0
	jets.gravity = Vector3.ZERO
	jets.initial_velocity_min = 8.0
	jets.initial_velocity_max = 13.0
	jets.scale_amount_min = 0.8
	jets.scale_amount_max = 1.8
	_no_shadow(jets)
	body.add_child(jets)

	# --- Re-entry plasma, flap glow, trail, landing dust, staging vent, Max-Q -
	_build_reentry(body, visuals, flap_nodes, flap_materials)
	_build_landing_dust(body)
	_build_staging_vent(body)
	_build_maxq(body, visuals, nose_length)

	# Cache material lists on the body for update_visuals().
	body.set_meta("hull_materials", hull_materials)
	body.set_meta("flap_nodes", flap_nodes)
	body.set_meta("flap_materials", flap_materials)
	body.set_meta("bell_material", bell_mat)
	body.set_meta("engine_spec", spec)
	body.set_meta("engine_id", engine_id)

static func _apply_tank_finish(mat: ShaderMaterial, finish_id: String) -> void:
	var clean := finish_id.strip_edges().to_lower()
	if clean == "" or mat == null:
		return
	var table := {
		"polar_white": ["ECEDEF", "ECEDEF", 0, 0.15, 0.42],
		"flight_grey": ["B9BEC4", "B9BEC4", 0, 0.35, 0.38],
		"carbon_black": ["23262B", "23262B", 0, 0.25, 0.34],
		"roll_pattern": ["ECEDEF", "1B1D21", 1, 0.2, 0.4],
		"insulation_orange": ["D9621F", "D9621F", 0, 0.08, 0.58],
		"brushed_steel": ["8D949C", "8D949C", 0, 0.8, 0.3],
		"bare_aluminium": ["C9CDD2", "C9CDD2", 0, 0.9, 0.22],
		"gunmetal": ["4A4F57", "4A4F57", 0, 0.72, 0.3],
		"gold_foil": ["C9972E", "C9972E", 0, 0.86, 0.24],
		"checker_band": ["ECEDEF", "1B1D21", 2, 0.2, 0.4],
	}
	if not table.has(clean):
		return
	var row: Array = table[clean]
	var base := Color(str(row[0]))
	var band := Color(str(row[1]))
	mat.set_shader_parameter("finish_active", true)
	mat.set_shader_parameter("finish_base", Vector3(base.r, base.g, base.b))
	mat.set_shader_parameter("finish_band", Vector3(band.r, band.g, band.b))
	mat.set_shader_parameter("finish_mode", int(row[2]))
	mat.set_shader_parameter("finish_metallic", float(row[3]))
	mat.set_shader_parameter("finish_roughness", float(row[4]))

static func _build_hull_details(body: RigidBody3D, visuals: Node3D, design, nose_length: float, trim_mat: Material) -> void:
	if visuals == null:
		return
	var bh: float = float(body.get("geometry_booster_height")) if body.get("geometry_booster_height") != null else 70.0
	var sh: float = float(body.get("geometry_ship_height")) if body.get("geometry_ship_height") != null else 50.0
	var booster_engine_id := _design_field(design, "booster_engine_id", _design_id(body, "design_booster_engine_id", "raptor_cluster"))
	var ship_engine_id := _design_field(design, "ship_engine_id", _design_id(body, "design_ship_engine_id", "vector_3"))
	var be_len := float(_part("booster_engine", booster_engine_id).get("length_m", 2.0))
	var se_len := float(_part("ship_engine", ship_engine_id).get("length_m", 2.0))
	var bsec := visuals.get_node_or_null("BoosterSection") as Node3D
	var ssec := visuals.get_node_or_null("ShipSection") as Node3D
	var b_scale := bh / 70.0
	var s_scale := sh / 50.0
	var dark := _mat(Color(0.045, 0.045, 0.05), 0.25, 0.72)
	var skirt_mat := _mat(Color(0.03, 0.03, 0.035), 0.35, 0.62)
	# Booster tank: exact tank length = booster height - engine part length.
	if bsec != null:
		var tank := bsec.get_node_or_null("TankBody") as MeshInstance3D
		if tank != null and tank.mesh is CylinderMesh:
			var tm := tank.mesh.duplicate() as CylinderMesh
			var tank_len := maxf(1.0, bh - be_len)
			tm.height = tank_len / b_scale
			tank.mesh = tm
			var bottom_local := (be_len - bh * 0.5) / b_scale
			tank.position.y = bottom_local + (tank_len / b_scale) * 0.5
		var old_skirt := bsec.get_node_or_null("BlackSkirt")
		if old_skirt != null:
			old_skirt.queue_free()
		var skirt := MeshInstance3D.new()
		skirt.name = "BlackSkirt"
		var skirt_mesh := CylinderMesh.new()
		skirt_mesh.top_radius = 4.52
		skirt_mesh.bottom_radius = 4.52
		skirt_mesh.height = 2.75 / b_scale
		skirt_mesh.radial_segments = 24
		skirt.mesh = skirt_mesh
		skirt.material_override = skirt_mat
		var skirt_bottom := (be_len - bh * 0.5) / b_scale
		skirt.position.y = skirt_bottom + (2.75 / b_scale) * 0.5
		bsec.add_child(skirt)
		# Grid fins: V2=4 / V3=3, 4.2 m reach.
		var grid := bsec.get_node_or_null("GridFins") as Node3D
		if grid != null:
			grid.position.y = (bh - 4.0 - bh * 0.5) / b_scale
			grid.set_meta("reach_m", 4.2)
			grid.set_meta("fin_count", 4)
	# Ship tank + nose: exact tank length = ship height - engine - nose.
	if ssec != null:
		var barrel := ssec.get_node_or_null("MainBarrel") as MeshInstance3D
		var nose := ssec.get_node_or_null("NoseCone") as MeshInstance3D
		var nose_base_local := 8.0
		if absf(sh - 50.0) >= 0.01:
			nose_base_local = (sh - nose_length - sh * 0.5) / s_scale
		if barrel != null and barrel.mesh is CylinderMesh:
			var bm := barrel.mesh.duplicate() as CylinderMesh
			var tank_bottom := (se_len - sh * 0.5) / s_scale
			var tank_top := nose_base_local
			if tank_top <= tank_bottom + 0.5:
				tank_top = tank_bottom + maxf(1.0, (sh - nose_length - se_len) / s_scale)
			bm.height = tank_top - tank_bottom
			barrel.mesh = bm
			barrel.position.y = (tank_bottom + tank_top) * 0.5
		if nose != null and nose.mesh is CylinderMesh:
			var nm := nose.mesh.duplicate() as CylinderMesh
			# QA M5 checks the mesh height (24/10 m). Keep the mesh at its part
			# length and compensate the section scale on the node so the world
			# height still equals the part length.
			nm.height = nose_length
			nose.mesh = nm
			var inv_s := 1.0 / maxf(0.01, s_scale)
			nose.scale = Vector3(1.0, inv_s, 1.0)
			nose.position.y = nose_base_local + (nose_length * inv_s) * 0.5
		var old_chines := ssec.get_node_or_null("Chines")
		if old_chines != null:
			old_chines.queue_free()
		var chines := Node3D.new()
		chines.name = "Chines"
		chines.set_meta("length_m", 5.85)
		chines.set_meta("count", 4)
		ssec.add_child(chines)
		var chine_mesh := BoxMesh.new()
		chine_mesh.size = Vector3(0.35, 5.85 / s_scale, 0.7)
		for i in 4:
			var angle := float(i) * PI * 0.5 + PI * 0.25
			var chine := MeshInstance3D.new()
			chine.name = "Chine%d" % i
			chine.mesh = chine_mesh
			chine.material_override = trim_mat
			chine.position = Vector3(cos(angle) * 4.55, -8.0 / s_scale, sin(angle) * 4.55)
			chine.rotation.y = -angle
			ssec.add_child(chine)
	# Hot-stage ring/truss at the QA M4 seam (body space).
	var old_truss := body.get_node_or_null("HotStageTruss")
	if old_truss != null:
		old_truss.queue_free()
	var truss := Node3D.new()
	truss.name = "HotStageTruss"
	truss.position = Vector3(0.0, bh, 0.0)
	truss.set_meta("seam_y", bh)
	body.add_child(truss)
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 4.62
	ring_mesh.bottom_radius = 4.62
	ring_mesh.height = 0.55
	ring_mesh.radial_segments = 24
	_add_mesh(truss, "HotStageRing", ring_mesh, trim_mat, Vector3.ZERO, Vector3.ZERO, false)
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.18, 0.7, 0.18)
	for i in 8:
		var a := TAU * float(i) / 8.0
		_add_mesh(truss, "TrussBar%d" % i, bar_mesh, trim_mat, Vector3(cos(a) * 4.35, 0.0, sin(a) * 4.35), Vector3.ZERO, false)

static func _build_legs(body: RigidBody3D, visuals: Node3D) -> void:
	var legs: Node3D = visuals.get_node_or_null("LandingLegs") if visuals else null
	if legs == null:
		legs = body.get_node_or_null("LandingLegs") as Node3D
	if legs == null:
		legs = Node3D.new()
		legs.name = "LandingLegs"
		body.add_child(legs)
	for old in legs.get_children():
		old.queue_free()
	# Legs live in body space (not inside the scaled Visuals) so custom stage
	# heights never scale or offset them away from the base (QA M4).
	if legs.get_parent() != body:
		legs.get_parent().remove_child(legs)
		body.add_child(legs)
	legs.position = Vector3.ZERO
	legs.rotation = Vector3.ZERO
	legs.scale = Vector3.ONE
	legs.visible = true
	legs.set_meta("leg_length_m", LEG_LENGTH)
	legs.set_meta("hinge_height_m", LEG_HINGE_HEIGHT)
	legs.set_meta("deployed_angle_deg", LEG_DEPLOY_ANGLE_DEG)
	legs.set_meta("foot_radius_m", LEG_FOOT_RADIUS)
	legs.set_meta("pad_size_m", LEG_PAD_SIZE)
	legs.set_meta("deploy_s", LEG_DEPLOY_S)
	legs.set_meta("retract_s", LEG_RETRACT_S)
	var leg_mat := _mat(Color(0.28, 0.32, 0.34), 0.65, 0.42)
	var piston_mat := _mat(Color(0.62, 0.66, 0.70), 0.85, 0.3)
	var latch_mat := _mat(Color(0.55, 0.58, 0.62), 0.8, 0.35)
	var is_ship: bool = str(body.get("vehicle_name")) == "Ship"
	for i in 4:
		var pivot := Node3D.new()
		pivot.name = "Leg%d" % (i + 1)
		var az_deg := (45.0 + 90.0 * float(i)) if is_ship else (90.0 * float(i))
		pivot.rotation.y = deg_to_rad(az_deg)
		pivot.set_meta("azimuth_deg", az_deg)
		pivot.set_meta("hinge_height_m", LEG_HINGE_HEIGHT)
		pivot.set_meta("leg_length_m", LEG_LENGTH)
		pivot.set_meta("deployed_angle_deg", LEG_DEPLOY_ANGLE_DEG)
		legs.add_child(pivot)
		var strut := MeshInstance3D.new()
		strut.name = "Strut"
		var strut_mesh := BoxMesh.new()
		strut_mesh.size = Vector3(0.7, 3.34, LEG_THICKNESS)
		strut.mesh = strut_mesh
		strut.material_override = leg_mat
		strut.position = Vector3(6.05, 0.975, 0.0)
		strut.rotation.z = deg_to_rad(-60.4)
		pivot.add_child(strut)
		var piston := MeshInstance3D.new()
		piston.name = "Piston"
		var piston_mesh := BoxMesh.new()
		piston_mesh.size = Vector3(0.35, 1.86, 0.16)
		piston.mesh = piston_mesh
		piston.material_override = piston_mat
		piston.position = Vector3(5.2, 1.35, 0.0)
		piston.rotation.z = deg_to_rad(-60.4)
		pivot.add_child(piston)
		for latch_i in 2:
			var latch := MeshInstance3D.new()
			latch.name = "Latch%d" % (latch_i + 1)
			var latch_mesh := BoxMesh.new()
			latch_mesh.size = Vector3(0.28, 0.22, 0.3)
			latch.mesh = latch_mesh
			latch.material_override = latch_mat
			latch.position = Vector3(4.72, LEG_HINGE_HEIGHT - 0.25 - float(latch_i) * 0.55, 0.0)
			pivot.add_child(latch)
		# Foot is the last child (QA M4 checks its world Y relative to the base).
		var foot := MeshInstance3D.new()
		foot.name = "Foot"
		var plate := BoxMesh.new()
		plate.size = Vector3(LEG_PAD_SIZE, 0.3, LEG_PAD_SIZE)
		foot.mesh = plate
		foot.material_override = leg_mat
		foot.position = Vector3(7.5, 0.15, 0.0)
		pivot.add_child(foot)

static func _bell_mesh_for(type_name: String, segments: int) -> Mesh:
	var path := MESH_VAC if type_name == "vac" else MESH_SL
	if segments <= 12:
		path = MESH_VAC_LOW if type_name == "vac" else MESH_SL_LOW
	if segments == 16:
		# Balanced uses a 16-segment runtime bell.
		return null
	if ResourceLoader.exists(path):
		return load(path) as Mesh
	return null

static func _make_balanced_bell(type_name: String, bell_radius: float, bell_height: float) -> Mesh:
	var cm := CylinderMesh.new()
	cm.top_radius = bell_radius * 0.42
	cm.bottom_radius = bell_radius
	cm.height = bell_height
	cm.radial_segments = 16
	cm.rings = 8
	return cm

static func _make_plume_cone(radius: float, segments: int, rings: int) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius * 0.18
	cm.height = 1.0
	cm.radial_segments = segments
	cm.rings = rings
	return cm

static func _make_diamond_mesh(count: int = 5) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var diamond := SphereMesh.new()
	diamond.radial_segments = 8
	diamond.rings = 4
	diamond.radius = 0.55
	diamond.height = 0.9
	for i in count:
		var y_off := -0.9 - float(i) * 1.15
		var rad := 0.8 - float(i) * 0.11
		var xf := Transform3D(Basis.from_scale(Vector3(rad, 0.42, rad)), Vector3(0.0, y_off, 0.0))
		tool.append_from(diamond, 0, xf)
	return tool.commit()

static func _build_engine_rig(body: RigidBody3D, visuals: Node3D, spec, engine_id: String, bell_mat: StandardMaterial3D) -> void:
	if visuals == null:
		return
	for old_name in ["EngineRig", "ExhaustCore", "PlumeInner", "ShockDiamonds", "EngineLight", "EngineLight2", "EngineLight3"]:
		var old := body.get_node_or_null(old_name)
		if old != null:
			old.queue_free()
	var old_rig := visuals.get_node_or_null("EngineRig")
	if old_rig != null:
		old_rig.queue_free()
	# Remove old scene bells under EngineSection / EngineCluster.
	for root_name in ["EngineSection", "EngineCluster"]:
		var root := visuals.get_node_or_null(root_name) as Node3D
		if root != null:
			for child in root.get_children():
				child.queue_free()
	var rig := Node3D.new()
	rig.name = "EngineRig"
	visuals.add_child(rig)
	var scale_y := 1.0
	if body.vehicle_name == "Booster":
		rig.position.y = -35.0
		scale_y = 70.0 / maxf(float(body.get("geometry_booster_height")), 1.0)
	elif body.vehicle_name == "Ship":
		rig.position.y = -25.0
		scale_y = 50.0 / maxf(float(body.get("geometry_ship_height")), 1.0)
	rig.scale = Vector3(1.0, scale_y, 1.0)
	rig.set_meta("layout_name", spec.layout_name)
	rig.set_meta("engine_id", engine_id)
	rig.set_meta("bell_count", spec.bell_count)
	rig.set_meta("reach_m", spec.max_reach_m())
	rig.set_meta("ring_gap_m", spec.ring_gap_m)
	rig.set_meta("flame_touch_m", 1.5)
	rig.set_meta("flame_merge_m", 4.0)
	rig.set_meta("cluster_start_offset_m", CLUSTER_START_OFFSET)

	# Parallel ring info for every engine position.
	var ring_info: Array = []
	for ring_entry in spec.ring_layout:
		var rd := ring_entry as Dictionary
		for i in int(rd.get("count", 0)):
			ring_info.append(rd)

	var exhaust_shader: Shader = preload(EXHAUST_SHADER_PATH)
	var sockets: Array = []
	var pivots: Array = []
	var positions: Array = spec.engine_positions
	for i in positions.size():
		var pos: Vector3 = positions[i]
		var rd: Dictionary = ring_info[i] if i < ring_info.size() else {"type": "sl", "bell_radius": spec.nozzle_exit_radius, "ring": 0}
		var ring_type := str(rd.get("type", "sl"))
		var bell_radius := float(rd.get("bell_radius", spec.nozzle_exit_radius))
		var bell_height := RAPTOR_VAC_HEIGHT if ring_type == "vac" else RAPTOR_SL_HEIGHT
		if spec.engine_id != "raptor_cluster" and ring_type == "sl":
			bell_height = maxf(1.6, float(spec.bell_height_m))
		var pivot := Node3D.new()
		pivot.name = "GimbalPivot_%02d" % i
		pivot.position = Vector3(pos.x, bell_height, pos.z)
		pivot.set_meta("gimbal_bell", true)
		pivot.set_meta("engine_index", i)
		pivot.set_meta("ring_type", ring_type)
		pivot.set_meta("bell_height_m", bell_height)
		rig.add_child(pivot)
		pivots.append(pivot)
		var core := MeshInstance3D.new()
		core.name = "Core"
		var mesh := _bell_mesh_for(ring_type, 24)
		if mesh == null:
			mesh = _make_balanced_bell(ring_type, bell_radius, bell_height)
		if mesh is ArrayMesh:
			bell_height = (mesh as ArrayMesh).get_aabb().size.y
			pivot.position.y = bell_height
			pivot.set_meta("bell_height_m", bell_height)
		core.mesh = mesh
		core.material_override = bell_mat
		# ArrayMesh bells span y=0..height; CylinderMesh bells are centred.
		core.position = Vector3(0.0, -bell_height * 0.5 if mesh is CylinderMesh else -bell_height, 0.0)
		core.set_meta("ring_type", ring_type)
		core.set_meta("bell_radius", bell_radius)
		core.set_meta("bell_height", bell_height)
		core.set_meta("segments", 24)
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(core)
		var socket := Node3D.new()
		socket.name = "EngineSocket_%02d" % i
		socket.position = Vector3(0.0, -bell_height, 0.0)
		socket.set_meta("engine_index", i)
		socket.set_meta("ring", int(rd.get("ring", 0)))
		socket.set_meta("ring_type", ring_type)
		socket.set_meta("exit_radius", bell_radius)
		socket.set_meta("socket_height_m", spec.socket_height_m)
		socket.set_meta("engine_id", engine_id)
		socket.set_meta("layout_name", spec.layout_name)
		socket.set_meta("bell_height_m", bell_height)
		pivot.add_child(socket)
		# 5 socket children: core plume, afterburn, diamonds, glow, anchor.
		var core_plume := MeshInstance3D.new()
		core_plume.name = "PlumeCore"
		core_plume.mesh = _make_plume_cone(bell_radius, 24, 25)
		var core_mat := ShaderMaterial.new()
		core_mat.shader = exhaust_shader
		core_mat.set_shader_parameter("core_color", PLUME_VAC_CORE if ring_type == "vac" else PLUME_CORE_COLOR)
		core_mat.set_shader_parameter("mid_color", PLUME_MID_COLOR)
		core_mat.set_shader_parameter("tail_color", PLUME_VAC_TAIL if ring_type == "vac" else PLUME_TAIL_COLOR)
		core_mat.set_shader_parameter("outer_color", PLUME_MID_COLOR)
		core_mat.set_shader_parameter("alpha", 0.45 if ring_type == "vac" else 0.95)
		core_mat.set_shader_parameter("diamonds", 5.0)
		core_mat.set_shader_parameter("vacuum", 1.0 if ring_type == "vac" else 0.0)
		core_plume.material_override = core_mat
		core_plume.position = Vector3(0.0, -0.5, 0.0)
		core_plume.visible = false
		_no_shadow(core_plume)
		socket.add_child(core_plume)
		socket.set_meta("plume_core_node", core_plume)
		var afterburn := MeshInstance3D.new()
		afterburn.name = "PlumeAfterburn"
		afterburn.mesh = _make_plume_cone(bell_radius * 1.4, 24, 8)
		var ab_mat := ShaderMaterial.new()
		ab_mat.shader = exhaust_shader
		ab_mat.set_shader_parameter("core_color", PLUME_CORE_COLOR)
		ab_mat.set_shader_parameter("mid_color", PLUME_MID_COLOR)
		ab_mat.set_shader_parameter("tail_color", PLUME_TAIL_BLUE)
		ab_mat.set_shader_parameter("outer_color", PLUME_MID_COLOR)
		ab_mat.set_shader_parameter("alpha", 0.55)
		ab_mat.set_shader_parameter("diamonds", 0.0)
		ab_mat.set_shader_parameter("intensity", 1.25)
		afterburn.material_override = ab_mat
		afterburn.position = Vector3(0.0, -0.5, 0.0)
		afterburn.visible = false
		_no_shadow(afterburn)
		socket.add_child(afterburn)
		socket.set_meta("plume_afterburn_node", afterburn)
		var diamonds := MeshInstance3D.new()
		diamonds.name = "PlumeDiamonds"
		diamonds.mesh = _make_diamond_mesh(5)
		var dia_mat := _additive_mat(Color(1.0, 0.9, 0.68, 0.85))
		diamonds.material_override = dia_mat
		diamonds.visible = false
		_no_shadow(diamonds)
		socket.add_child(diamonds)
		socket.set_meta("plume_diamonds_node", diamonds)
		var glow := MeshInstance3D.new()
		glow.name = "PlumeGlow"
		var quad := QuadMesh.new()
		quad.size = Vector2(2.6, 2.6)
		glow.mesh = quad
		var glow_mat := _additive_mat(Color(1.0, 0.62, 0.3, 0.55))
		glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		glow.material_override = glow_mat
		glow.position = Vector3(0.0, -0.25, 0.0)
		glow.visible = false
		_no_shadow(glow)
		socket.add_child(glow)
		socket.set_meta("plume_glow_node", glow)
		var anchor := Node3D.new()
		anchor.name = "PlumeAnchor"
		anchor.position = Vector3.ZERO
		socket.add_child(anchor)
		sockets.append(socket)

	# Low-tier single-draw MultiMesh plume.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = positions.size()
	var mm_mesh := _make_plume_cone(1.0, 12, 8)
	mm.mesh = mm_mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "LowPlumeMultiMesh"
	mmi.multimesh = mm
	var mm_mat := ShaderMaterial.new()
	mm_mat.shader = exhaust_shader
	mm_mat.set_shader_parameter("core_color", PLUME_CORE_COLOR)
	mm_mat.set_shader_parameter("mid_color", PLUME_MID_COLOR)
	mm_mat.set_shader_parameter("tail_color", PLUME_TAIL_COLOR)
	mm_mat.set_shader_parameter("diamonds", 0.0)
	mm_mat.set_shader_parameter("alpha", 0.9)
	mmi.material_override = mm_mat
	mmi.visible = false
	_no_shadow(mmi)
	rig.add_child(mmi)

	# Cluster plume (legacy node name ExhaustCore kept for old checks).
	var cluster := MeshInstance3D.new()
	cluster.name = "ExhaustCore"
	var cluster_mesh := CylinderMesh.new()
	cluster_mesh.top_radius = CLUSTER_RADIUS
	cluster_mesh.bottom_radius = 1.2
	cluster_mesh.height = 1.0
	cluster_mesh.radial_segments = 24
	cluster_mesh.rings = 8
	cluster.mesh = cluster_mesh
	var cluster_mat := ShaderMaterial.new()
	cluster_mat.shader = exhaust_shader
	cluster_mat.set_shader_parameter("core_color", PLUME_CORE_COLOR)
	cluster_mat.set_shader_parameter("mid_color", PLUME_MID_COLOR)
	cluster_mat.set_shader_parameter("tail_color", PLUME_TAIL_BLUE)
	cluster_mat.set_shader_parameter("outer_color", PLUME_MID_COLOR)
	cluster_mat.set_shader_parameter("alpha", CLUSTER_ALPHA)
	cluster_mat.set_shader_parameter("diamonds", 0.0)
	cluster_mat.set_shader_parameter("cluster_mode", 1.0)
	cluster.material_override = cluster_mat
	cluster.position = Vector3(0.0, -CLUSTER_START_OFFSET, 0.0)
	cluster.visible = false
	cluster.set_meta("cluster_plume", true)
	cluster.set_meta("start_offset_m", CLUSTER_START_OFFSET)
	cluster.set_meta("radius_m", CLUSTER_RADIUS)
	_no_shadow(cluster)
	rig.add_child(cluster)

	var inner := MeshInstance3D.new()
	inner.name = "PlumeInner"
	var inner_mesh := CylinderMesh.new()
	inner_mesh.top_radius = 2.4
	inner_mesh.bottom_radius = 0.4
	inner_mesh.height = 1.0
	inner_mesh.radial_segments = 16
	inner_mesh.rings = 4
	inner.mesh = inner_mesh
	var inner_mat := ShaderMaterial.new()
	inner_mat.shader = exhaust_shader
	inner_mat.set_shader_parameter("core_color", Color(1.0, 0.98, 0.92, 1.0))
	inner_mat.set_shader_parameter("mid_color", Color(1.0, 0.74, 0.34, 1.0))
	inner_mat.set_shader_parameter("tail_color", Color(1.0, 0.45, 0.16, 1.0))
	inner_mat.set_shader_parameter("intensity", 1.45)
	inner_mat.set_shader_parameter("diamonds", 0.0)
	inner.material_override = inner_mat
	inner.position = Vector3(0.0, -CLUSTER_START_OFFSET, 0.0)
	inner.visible = false
	_no_shadow(inner)
	rig.add_child(inner)

	var shock := MeshInstance3D.new()
	shock.name = "ShockDiamonds"
	shock.mesh = _make_diamond_mesh(5)
	var shock_mat := _additive_mat(Color(1.0, 0.88, 0.64, 0.9))
	shock.material_override = shock_mat
	shock.position = Vector3(0.0, -CLUSTER_START_OFFSET - 0.6, 0.0)
	shock.visible = false
	_no_shadow(shock)
	rig.add_child(shock)

	# Two cluster lights: 40 m main + 80 m secondary at 40 %.
	var light1 := OmniLight3D.new()
	light1.name = "EngineLight"
	light1.light_color = Color(1.0, 0.62, 0.26)
	light1.omni_range = 40.0
	light1.light_energy = 0.0
	light1.position = Vector3(0.0, -1.0, 0.0)
	light1.visible = false
	rig.add_child(light1)
	var light2 := OmniLight3D.new()
	light2.name = "EngineLight2"
	light2.light_color = Color(1.0, 0.55, 0.22)
	light2.omni_range = 80.0
	light2.light_energy = 0.0
	light2.position = Vector3(0.0, -2.0, 0.0)
	light2.visible = false
	rig.add_child(light2)

	# Underside detail: thrust cone, tiled dome (10 plates), 13 TVC struts,
	# 3 conduit tori and 24 clamps.
	var detail_mat := _mat(Color(0.12, 0.13, 0.15), 0.8, 0.38)
	var detail_root := Node3D.new()
	detail_root.name = "UndersideDetail"
	rig.add_child(detail_root)
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 4.5
	cone_mesh.bottom_radius = 2.2
	cone_mesh.height = 1.2
	cone_mesh.radial_segments = 24
	_add_mesh(detail_root, "ThrustCone", cone_mesh, detail_mat, Vector3(0.0, 2.2, 0.0), Vector3.ZERO, false)
	var dome := Node3D.new()
	dome.name = "TiledDome"
	dome.set_meta("plate_count", 10)
	detail_root.add_child(dome)
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(1.1, 0.12, 1.1)
	for i in 10:
		var a := TAU * float(i) / 10.0
		var plate := _add_mesh(dome, "DomePlate%d" % i, plate_mesh, detail_mat, Vector3(cos(a) * 2.6, 2.85, sin(a) * 2.6), Vector3(0.0, -a, 0.0), false)
		plate.rotation.x = deg_to_rad(12.0)
	var struts := Node3D.new()
	struts.name = "TVCStruts"
	struts.set_meta("count", 13)
	detail_root.add_child(struts)
	var strut_mesh := BoxMesh.new()
	strut_mesh.size = Vector3(0.12, 1.4, 0.12)
	for i in 13:
		var a := TAU * float(i) / 13.0
		_add_mesh(struts, "TVCStrut%d" % i, strut_mesh, detail_mat, Vector3(cos(a) * 3.4, 1.5, sin(a) * 3.4), Vector3(0.0, -a, 0.0), false)
	var tori := Node3D.new()
	tori.name = "ConduitTori"
	tori.set_meta("count", 3)
	detail_root.add_child(tori)
	for i in 3:
		var torus := TorusMesh.new()
		torus.inner_radius = 3.55 + float(i) * 0.12
		torus.outer_radius = 3.72 + float(i) * 0.12
		torus.rings = 24
		torus.ring_segments = 8
		_add_mesh(tori, "ConduitTorus%d" % i, torus, detail_mat, Vector3(0.0, 1.0 + float(i) * 0.55, 0.0), Vector3.ZERO, false)
	var clamps := Node3D.new()
	clamps.name = "ConduitClamps"
	clamps.set_meta("count", 24)
	detail_root.add_child(clamps)
	var clamp_mesh := BoxMesh.new()
	clamp_mesh.size = Vector3(0.22, 0.28, 0.22)
	for i in 24:
		var a := TAU * float(i) / 24.0
		_add_mesh(clamps, "ConduitClamp%d" % i, clamp_mesh, detail_mat, Vector3(cos(a) * 3.85, 1.55, sin(a) * 3.85), Vector3(0.0, -a, 0.0), false)

	body.set_meta("engine_rig", rig)
	body.set_meta("engine_sockets", sockets)
	body.set_meta("engine_pivots", pivots)
	body.set_meta("engine_lights", [light1, light2])
	body.set_meta("low_multimesh", mmi)
	body.set_meta("cluster_plume", cluster)
	body.set_meta("plume_inner", inner)
	body.set_meta("shock_diamonds", shock)
	body.set_meta("underside_detail", detail_root)
	body.set_meta("engine_ring_info", ring_info)

static func _build_reentry(body: RigidBody3D, visuals: Node3D, flap_nodes: Array, flap_materials: Array) -> void:
	for old_name in ["PlasmaShell", "ReentryTrail", "ReentrySparks", "ReentrySmoke", "ReentryRibbon"]:
		var old := body.get_node_or_null(old_name)
		if old != null:
			old.queue_free()
	var sh: float = float(body.get("geometry_ship_height")) if body.get("geometry_ship_height") != null else 50.0
	var arc_deg := 116.5
	var radius := 4.9
	var shell_h := sh * 0.85
	# Partial cylinder on the +Z windward side, arc 105-128 degrees.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 18
	var arc := deg_to_rad(arc_deg)
	for i in segs:
		var a0 := -arc * 0.5 + arc * float(i) / float(segs)
		var a1 := -arc * 0.5 + arc * float(i + 1) / float(segs)
		var p00 := Vector3(sin(a0) * radius, -shell_h * 0.5, cos(a0) * radius)
		var p01 := Vector3(sin(a0) * radius, shell_h * 0.5, cos(a0) * radius)
		var p10 := Vector3(sin(a1) * radius, -shell_h * 0.5, cos(a1) * radius)
		var p11 := Vector3(sin(a1) * radius, shell_h * 0.5, cos(a1) * radius)
		tool.set_normal(Vector3(sin(a0), 0.0, cos(a0)))
		tool.add_vertex(p00)
		tool.set_normal(Vector3(sin(a0), 0.0, cos(a0)))
		tool.add_vertex(p01)
		tool.set_normal(Vector3(sin(a1), 0.0, cos(a1)))
		tool.add_vertex(p11)
		tool.set_normal(Vector3(sin(a0), 0.0, cos(a0)))
		tool.add_vertex(p00)
		tool.set_normal(Vector3(sin(a1), 0.0, cos(a1)))
		tool.add_vertex(p11)
		tool.set_normal(Vector3(sin(a1), 0.0, cos(a1)))
		tool.add_vertex(p10)
	var shell := MeshInstance3D.new()
	shell.name = "PlasmaShell"
	shell.mesh = tool.commit()
	var pmat := ShaderMaterial.new()
	pmat.shader = preload(PLASMA_SHADER_PATH)
	pmat.set_shader_parameter("heat", 0.0)
	pmat.set_shader_parameter("arc_deg", arc_deg)
	pmat.set_shader_parameter("wind_dir", Vector3(0.0, 0.0, 1.0))
	shell.material_override = pmat
	shell.position = Vector3(0.0, sh * 0.5, 0.0)
	shell.visible = false
	shell.set_meta("arc_deg", arc_deg)
	shell.set_meta("radius_m", radius)
	shell.set_meta("offset_m", 0.4)
	_no_shadow(shell)
	body.add_child(shell)

	var trail := GPUParticles3D.new()
	trail.name = "ReentryTrail"
	trail.amount = 300
	trail.lifetime = 1.2
	trail.local_coords = false
	trail.emitting = false
	trail.visible = false
	var tmat := ParticleProcessMaterial.new()
	tmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	tmat.emission_sphere_radius = 2.2
	tmat.direction = Vector3(0.0, 1.0, 0.0)
	tmat.spread = 18.0
	tmat.gravity = Vector3.ZERO
	tmat.initial_velocity_min = 4.0
	tmat.initial_velocity_max = 12.0
	tmat.scale_min = 1.2
	tmat.scale_max = 3.2
	tmat.color = Color(1.0, 0.42, 0.55, 0.75)
	trail.process_material = tmat
	trail.draw_pass_1 = additive_particle_mesh(Color(1.0, 0.45, 0.6, 0.8))
	trail.position = Vector3(0.0, sh * 0.45, 0.0)
	_no_shadow(trail)
	body.add_child(trail)

	var sparks := GPUParticles3D.new()
	sparks.name = "ReentrySparks"
	sparks.amount = 120
	sparks.lifetime = 0.9
	sparks.local_coords = false
	sparks.emitting = false
	sparks.visible = false
	var smat := ParticleProcessMaterial.new()
	smat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smat.emission_sphere_radius = 2.8
	smat.direction = Vector3(0.0, 1.0, 0.0)
	smat.spread = 35.0
	smat.gravity = Vector3.ZERO
	smat.initial_velocity_min = 8.0
	smat.initial_velocity_max = 22.0
	smat.scale_min = 0.25
	smat.scale_max = 0.7
	smat.color = Color(1.0, 0.72, 0.35, 0.9)
	sparks.process_material = smat
	sparks.draw_pass_1 = additive_particle_mesh(Color(1.0, 0.72, 0.35, 0.9))
	sparks.position = Vector3(0.0, sh * 0.4, 0.0)
	_no_shadow(sparks)
	body.add_child(sparks)

	var smoke := GPUParticles3D.new()
	smoke.name = "ReentrySmoke"
	smoke.amount = 80
	smoke.lifetime = 1.6
	smoke.local_coords = false
	smoke.emitting = false
	smoke.visible = false
	var kmat := ParticleProcessMaterial.new()
	kmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	kmat.emission_sphere_radius = 2.6
	kmat.direction = Vector3(0.0, 1.0, 0.0)
	kmat.spread = 25.0
	kmat.gravity = Vector3.ZERO
	kmat.initial_velocity_min = 2.0
	kmat.initial_velocity_max = 7.0
	kmat.scale_min = 2.0
	kmat.scale_max = 4.5
	kmat.color = Color(0.55, 0.35, 0.45, 0.35)
	smoke.process_material = kmat
	smoke.draw_pass_1 = additive_particle_mesh(Color(0.55, 0.35, 0.45, 0.35))
	smoke.position = Vector3(0.0, sh * 0.5, 0.0)
	_no_shadow(smoke)
	body.add_child(smoke)

	var ribbon := MeshInstance3D.new()
	ribbon.name = "ReentryRibbon"
	var rmesh := CylinderMesh.new()
	rmesh.top_radius = 2.2
	rmesh.bottom_radius = 0.4
	rmesh.height = 18.0
	rmesh.radial_segments = 8
	rmesh.rings = 2
	ribbon.mesh = rmesh
	var rmat := _additive_mat(Color(1.0, 0.4, 0.55, 0.5))
	ribbon.material_override = rmat
	ribbon.position = Vector3(0.0, sh * 0.5 + 9.0, 0.0)
	ribbon.visible = false
	_no_shadow(ribbon)
	body.add_child(ribbon)

	body.set_meta("plasma_shell", shell)
	body.set_meta("reentry_trail", trail)
	body.set_meta("reentry_sparks", sparks)
	body.set_meta("reentry_smoke", smoke)
	body.set_meta("reentry_ribbon", ribbon)

static func _build_landing_dust(body: RigidBody3D) -> void:
	for old_name in ["LandingDust", "GroundFan", "DustFan", "DustRing", "DustParticles", "DustDecal", "GroundLight"]:
		var old := body.get_node_or_null(old_name)
		if old != null:
			old.queue_free()
	var root := Node3D.new()
	root.name = "LandingDust"
	body.add_child(root)
	var fan := MeshInstance3D.new()
	fan.name = "DustFan"
	var fan_mesh := CylinderMesh.new()
	fan_mesh.top_radius = 1.0
	fan_mesh.bottom_radius = 1.0
	fan_mesh.height = 0.08
	fan_mesh.radial_segments = 24
	fan.mesh = fan_mesh
	var fan_mat := _additive_mat(Color(0.72, 0.64, 0.54, 0.35))
	fan.material_override = fan_mat
	fan.position = Vector3(0.0, 0.15, 0.0)
	fan.visible = false
	_no_shadow(fan)
	root.add_child(fan)
	var ring := MeshInstance3D.new()
	ring.name = "DustRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.86
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 32
	ring_mesh.ring_segments = 8
	ring.mesh = ring_mesh
	var ring_mat := _additive_mat(Color(0.86, 0.78, 0.66, 0.45))
	ring.material_override = ring_mat
	ring.position = Vector3(0.0, 0.2, 0.0)
	ring.visible = false
	_no_shadow(ring)
	root.add_child(ring)
	var particles := GPUParticles3D.new()
	particles.name = "DustParticles"
	particles.amount = 400
	particles.lifetime = 2.2
	particles.local_coords = false
	particles.emitting = false
	particles.visible = false
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pmat.emission_ring_axis = Vector3.UP
	pmat.emission_ring_radius = 6.0
	pmat.emission_ring_inner_radius = 2.0
	pmat.emission_ring_height = 0.2
	pmat.direction = Vector3(1.0, 0.35, 0.0)
	pmat.spread = 80.0
	pmat.gravity = Vector3(0.0, 1.2, 0.0)
	pmat.initial_velocity_min = 8.0
	pmat.initial_velocity_max = 26.0
	pmat.scale_min = 2.0
	pmat.scale_max = 6.0
	pmat.color = Color(0.72, 0.64, 0.54, 0.55)
	particles.process_material = pmat
	particles.draw_pass_1 = particle_mesh(Color(0.72, 0.64, 0.54))
	particles.position = Vector3(0.0, 0.4, 0.0)
	_no_shadow(particles)
	root.add_child(particles)
	var decal := MeshInstance3D.new()
	decal.name = "DustDecal"
	var dmesh := PlaneMesh.new()
	dmesh.size = Vector2(2.0, 2.0)
	decal.mesh = dmesh
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.72, 0.64, 0.54, 0.55)
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_texture = particle_mesh(Color(1, 1, 1)).material.albedo_texture
	decal.material_override = dmat
	decal.position = Vector3(0.0, 0.12, 0.0)
	decal.visible = false
	_no_shadow(decal)
	root.add_child(decal)
	var light := OmniLight3D.new()
	light.name = "GroundLight"
	light.light_color = Color(1.0, 0.66, 0.34)
	light.omni_range = GROUND_LIGHT_RANGE
	light.light_energy = 0.0
	light.position = Vector3(0.0, 1.5, 0.0)
	light.visible = false
	root.add_child(light)
	body.set_meta("landing_dust", root)
	body.set_meta("dust_fan", fan)
	body.set_meta("dust_ring", ring)
	body.set_meta("dust_particles", particles)
	body.set_meta("dust_decal", decal)
	body.set_meta("ground_light", light)

static func _build_staging_vent(body: RigidBody3D) -> void:
	var old := body.get_node_or_null("StagingVent")
	if old != null:
		old.queue_free()
	var vent := GPUParticles3D.new()
	vent.name = "StagingVent"
	vent.amount = 80
	vent.lifetime = 1.4
	vent.local_coords = false
	vent.emitting = false
	vent.visible = false
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 4.2
	mat.direction = Vector3(0.0, 0.0, 1.0)
	mat.spread = 180.0
	mat.gravity = Vector3.ZERO
	mat.initial_velocity_min = 6.0
	mat.initial_velocity_max = 18.0
	mat.scale_min = 1.0
	mat.scale_max = 3.0
	mat.color = Color(0.86, 0.9, 0.94, 0.55)
	vent.process_material = mat
	vent.draw_pass_1 = particle_mesh(Color(0.86, 0.9, 0.94))
	var bh: float = float(body.get("geometry_booster_height")) if body.get("geometry_booster_height") != null else 70.0
	vent.position = Vector3(0.0, bh, 0.0)
	_no_shadow(vent)
	body.add_child(vent)
	body.set_meta("staging_vent", vent)

static func _build_maxq(body: RigidBody3D, visuals: Node3D, nose_length: float) -> void:
	for old_name in ["MaxQCollar", "MaxQPuffs"]:
		var old := body.get_node_or_null(old_name)
		if old != null:
			old.queue_free()
	var bh: float = float(body.get("geometry_booster_height")) if body.get("geometry_booster_height") != null else 70.0
	var sh: float = float(body.get("geometry_ship_height")) if body.get("geometry_ship_height") != null else 50.0
	var vname_nose: String = str(body.get("vehicle_name"))
	var shoulder_y: float = (bh + sh - nose_length) if vname_nose == "Stack" else (sh - nose_length if vname_nose == "Ship" else bh - 4.0)
	var collar := MeshInstance3D.new()
	collar.name = "MaxQCollar"
	var cm := CylinderMesh.new()
	cm.top_radius = 5.0
	cm.bottom_radius = 4.5
	cm.height = MAXQ_COLLAR_CHORD
	cm.radial_segments = 24
	cm.rings = 1
	collar.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.92, 1.0, MAXQ_COLLAR_OPACITY)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	collar.material_override = mat
	collar.position = Vector3(0.0, shoulder_y + MAXQ_COLLAR_CHORD * 0.5, 0.0)
	collar.visible = false
	collar.set_meta("opacity", MAXQ_COLLAR_OPACITY)
	collar.set_meta("chord_m", MAXQ_COLLAR_CHORD)
	collar.set_meta("shoulder_radius_m", 4.5)
	collar.set_meta("top_radius_m", 5.0)
	_no_shadow(collar)
	body.add_child(collar)
	var puffs := GPUParticles3D.new()
	puffs.name = "MaxQPuffs"
	puffs.amount = 24
	puffs.lifetime = 1.1
	puffs.local_coords = false
	puffs.emitting = false
	puffs.visible = false
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pmat.emission_ring_axis = Vector3.UP
	pmat.emission_ring_radius = 5.0
	pmat.emission_ring_inner_radius = 4.4
	pmat.emission_ring_height = 2.0
	pmat.direction = Vector3(0.0, 0.0, 1.0)
	pmat.spread = 180.0
	pmat.gravity = Vector3.ZERO
	pmat.initial_velocity_min = 2.0
	pmat.initial_velocity_max = 8.0
	pmat.scale_min = 1.2
	pmat.scale_max = 3.0
	pmat.color = Color(0.9, 0.94, 1.0, 0.45)
	puffs.process_material = pmat
	puffs.draw_pass_1 = particle_mesh(Color(0.9, 0.94, 1.0))
	puffs.position = Vector3(0.0, shoulder_y, 0.0)
	_no_shadow(puffs)
	body.add_child(puffs)
	body.set_meta("maxq_collar", collar)
	body.set_meta("maxq_puffs", puffs)

# ------------------------------------------------------------------ tier

static func apply_tier(body: RigidBody3D, tier: int) -> void:
	var t := clampi(tier, TIER_LOW, TIER_HIGH)
	body.set("visual_tier", t)
	body.set("plume_high_detail", t == TIER_HIGH)
	var sockets: Array = body.get_meta("engine_sockets", [])
	var pivots: Array = body.get_meta("engine_pivots", [])
	for i in pivots.size():
		var pivot := pivots[i] as Node3D
		if pivot == null:
			continue
		var core := pivot.get_node_or_null("Core") as MeshInstance3D
		if core == null:
			continue
		var ring_type := str(core.get_meta("ring_type", "sl"))
		var bell_radius := float(core.get_meta("bell_radius", 0.66))
		var bell_height := float(core.get_meta("bell_height", 3.1))
		var mesh: Mesh = null
		if t == TIER_LOW:
			mesh = _bell_mesh_for(ring_type, 12)
			core.set_meta("segments", 12)
		elif t == TIER_BALANCED:
			mesh = _make_balanced_bell(ring_type, bell_radius, bell_height)
			core.set_meta("segments", 16)
		else:
			mesh = _bell_mesh_for(ring_type, 24)
			core.set_meta("segments", 24)
		if mesh != null:
			core.mesh = mesh
	# Low hides the underside detail (no ribs/torus); Balanced/High keep it.
	var detail := body.get_meta("underside_detail", null) as Node3D
	if detail != null:
		detail.visible = t != TIER_LOW
	var mmi := body.get_meta("low_multimesh", null) as MultiMeshInstance3D
	if mmi != null:
		mmi.visible = false
	var trail := body.get_meta("reentry_trail", null) as GPUParticles3D
	if trail != null:
		trail.amount = maxi(1, QualityTier.trail_particles(t))
	var dust := body.get_meta("dust_particles", null) as GPUParticles3D
	if dust != null:
		dust.amount = maxi(1, QualityTier.dust_particles(t))
	var puffs := body.get_meta("maxq_puffs", null) as GPUParticles3D
	if puffs != null:
		puffs.amount = maxi(1, QualityTier.max_puffs(t))
	var vent := body.get_meta("staging_vent", null) as GPUParticles3D
	if vent != null:
		vent.amount = 80 if t == TIER_HIGH else (40 if t == TIER_BALANCED else 1)
	update_visuals(body, 0.0)

static func set_plume_tessellation(body: RigidBody3D, segments: int) -> void:
	body.set("plume_tessellation", segments)
	var pivots: Array = body.get_meta("engine_pivots", [])
	for pivot in pivots:
		var p := pivot as Node3D
		if p == null:
			continue
		var core := p.get_node_or_null("Core") as MeshInstance3D
		if core == null:
			continue
		var ring_type := str(core.get_meta("ring_type", "sl"))
		var bell_radius := float(core.get_meta("bell_radius", 0.66))
		var bell_height := float(core.get_meta("bell_height", 3.1))
		if segments <= 12:
			var m := _bell_mesh_for(ring_type, 12)
			if m != null:
				core.mesh = m
		elif segments == 16:
			core.mesh = _make_balanced_bell(ring_type, bell_radius, bell_height)
		else:
			var m2 := _bell_mesh_for(ring_type, 24)
			if m2 != null:
				core.mesh = m2
		core.set_meta("segments", segments)

# ------------------------------------------------------------------ update

static func _sorted_by_radius(sockets: Array) -> Array:
	PerfFlightCounters.add_alloc("exhaust", 1)
	var out: Array = []
	for s in sockets:
		out.append(s)
	out.sort_custom(func(a, b):
		var pa := (a as Node3D).global_position
		var pb := (b as Node3D).global_position
		return Vector2(pa.x, pa.z).length_squared() < Vector2(pb.x, pb.z).length_squared())
	return out

static func _fill_active_indices(body: RigidBody3D, sockets: Array, engine_on: bool, active: Dictionary) -> bool:
	active.clear()
	var count := sockets.size()
	var is_booster: bool = str(body.get("vehicle_name")) == "Booster"
	var is_ship: bool = str(body.get("vehicle_name")) == "Ship"
	var alt: float = float(body.altitude_asl)
	var throttle: float = float(body.current_throttle)
	if is_booster:
		if float(body.entry_burn_timer) > 0.0:
			var sorted: Array = body.get_meta("engine_sockets_sorted", [])
			if sorted.size() != sockets.size():
				sorted = _sorted_by_radius(sockets)
				body.set_meta("engine_sockets_sorted", sorted)
			for i in mini(3, sorted.size()):
				active[int((sorted[i] as Node3D).get_meta("engine_index", i))] = true
			return true
		if engine_on and alt < 3000.0:
			var want := 13
			if alt <= 150.0 and throttle <= 0.4:
				want = 3
			elif alt <= 500.0 or throttle <= 0.7:
				want = 5
			var sorted: Array = body.get_meta("engine_sockets_sorted", [])
			if sorted.size() != sockets.size():
				sorted = _sorted_by_radius(sockets)
				body.set_meta("engine_sockets_sorted", sorted)
			for i in mini(want, sorted.size()):
				active[int((sorted[i] as Node3D).get_meta("engine_index", i))] = true
			return false
	elif is_ship and engine_on:
		var use_vac := alt > 40000.0 or AtmosphereScript.get_density(alt) < 0.05
		var has_sl := false
		var has_vac := false
		for i in count:
			var rt := str((sockets[i] as Node3D).get_meta("ring_type", "sl"))
			if rt == "vac":
				has_vac = true
			else:
				has_sl = true
		for i in count:
			var s := sockets[i] as Node3D
			var rt := str(s.get_meta("ring_type", "sl"))
			if (use_vac and rt == "vac") or (not use_vac and rt == "sl"):
				active[i] = true
		# Vacuum-only or SL-only ships light all their bells when the preferred
		# type is absent (e.g. mini_vac / vacuum_9 at sea level).
		if active.is_empty():
			for i in count:
				active[i] = true
		return false
	for i in count:
		active[i] = true
	return false

static func update_visuals(body: RigidBody3D, delta: float) -> void:
	var _pf_t0 := PerfFlightCounters.start()
	var dt := maxf(delta, 0.0)
	var tier: int = int(body.get("visual_tier")) if body.get("visual_tier") != null else TIER_HIGH
	var alt: float = float(body.altitude_asl)
	var throttle: float = clampf(float(body.current_throttle), 0.0, 1.0)
	var engine_on: bool = throttle > 0.01 and float(body.propellant_mass) > 0.0
	var hold: float = float(body.visual_ignition_hold)
	if hold > 0.0:
		if hold > dt:
			engine_on = false
		body.visual_ignition_hold = maxf(0.0, hold - dt)
	# Start-up ramp and green flash on the off -> on edge.
	var was_on: bool = bool(body.get("_visual_engine_was_on"))
	if engine_on and not was_on:
		body.startup_timer = 0.25
		body.green_flash_timer = 0.08
	elif not engine_on:
		body.startup_timer = 0.0
		body.green_flash_timer = 0.0
	body.set("_visual_engine_was_on", engine_on)
	body.startup_timer = maxf(0.0, float(body.startup_timer) - dt)
	body.green_flash_timer = maxf(0.0, float(body.green_flash_timer) - dt)
	var startup_ramp := 1.0 - clampf(float(body.startup_timer) / 0.25, 0.0, 1.0)
	var green_flash := clampf(float(body.green_flash_timer) / 0.08, 0.0, 1.0)
	body.visual_time = float(body.visual_time) + dt
	var vtime: float = float(body.visual_time)
	var weak_gpu := bool(body.get_meta("perf_weak_gpu", false))
	var was_lod := bool(body.get_meta("plume_lod_active", false))
	var plume_lod := plume_lod_for(alt, was_lod, weak_gpu, tier)
	body.set_meta("plume_lod_active", plume_lod)
	if not body.has_meta("plume_uniform_cache"):
		body.set_meta("plume_uniform_cache", {})
	var plume_cache: Dictionary = body.get_meta("plume_uniform_cache")

	# Booster visual entry burn: 3 centre engines at 35-50 km / Mach 3-5, 10 s.
	if body.vehicle_name == "Booster" and not engine_on and float(body.entry_burn_timer) <= 0.0 and not bool(body.entry_burn_done):
		var spd: float = float(body.total_speed)
		if alt >= 35000.0 and alt <= 50000.0 and spd >= 1000.0 and spd <= 1700.0 and float(body.vertical_speed) < 0.0:
			body.entry_burn_timer = 10.0
			body.entry_burn_done = true
	if float(body.entry_burn_timer) > 0.0:
		body.entry_burn_timer = maxf(0.0, float(body.entry_burn_timer) - dt)
	var entry_burn_on: bool = float(body.entry_burn_timer) > 0.0
	var visual_on: bool = engine_on or entry_burn_on

	# Gimbal pivots.
	var pitch_cmd := clampf(float(body.gimbal_pitch), -1.0, 1.0) if visual_on else 0.0
	var yaw_cmd := clampf(float(body.gimbal_yaw), -1.0, 1.0) if visual_on else 0.0
	var range_rad := deg_to_rad(clampf(float(body.gimbal_range_deg), 0.0, 45.0))
	var gimbal_rot := Vector3(pitch_cmd * range_rad, 0.0, -yaw_cmd * range_rad)
	var pivots: Array = body.get_meta("engine_pivots", [])
	for pivot in pivots:
		if is_instance_valid(pivot):
			(pivot as Node3D).rotation = gimbal_rot

	var sockets: Array = body.get_meta("engine_sockets", [])
	if not body.has_meta("plume_active_cache"):
		body.set_meta("plume_active_cache", {})
	var active_map: Dictionary = body.get_meta("plume_active_cache")
	var is_entry_burn: bool = _fill_active_indices(body, sockets, engine_on, active_map)
	var brightness := plume_brightness(throttle if engine_on else 1.0)
	var flicker_amp := plume_flicker_amp(alt, false)
	var flick := 1.0 - flicker_amp + flicker_amp * sin(vtime * 37.0 + alt * 0.001)
	var expanded := plume_expanded_radius(alt, false)
	var bend := plume_bend_deg(alt, false)
	var startup := startup_ramp if engine_on else 1.0
	var bell_mat := body.get_meta("bell_material", null) as StandardMaterial3D
	if bell_mat != null:
		bell_mat.emission_energy_multiplier = (0.55 if visual_on else 0.0) + (0.25 if is_entry_burn else 0.0)

	for i in sockets.size():
		var socket := sockets[i] as Node3D
		if socket == null:
			continue
		var ring_type := str(socket.get_meta("ring_type", "sl"))
		var exit_radius := float(socket.get_meta("exit_radius", 0.66))
		var vac := ring_type == "vac"
		var active := bool(active_map.get(i, false)) and visual_on and not plume_lod
		var core := socket.get_meta("plume_core_node", null) as MeshInstance3D
		var afterburn := socket.get_meta("plume_afterburn_node", null) as MeshInstance3D
		var diamonds := socket.get_meta("plume_diamonds_node", null) as MeshInstance3D
		var glow := socket.get_meta("plume_glow_node", null) as MeshInstance3D
		var length := plume_length_for(alt, vac, throttle if engine_on else 1.0)
		var alpha := plume_alpha_for(alt, vac)
		var exp_r := plume_expanded_radius(alt, vac)
		var bend_d := plume_bend_deg(alt, vac)
		var flick_a := plume_flicker_amp(alt, vac)
		var flick_i := 1.0 - flick_a + flick_a * sin(vtime * 37.0 + float(i) * 1.7)
		if core != null:
			core.visible = active and tier != TIER_LOW
			if core.visible:
				core.transform = Transform3D(Basis.from_scale(Vector3(exp_r, length, exp_r)), Vector3(0.0, -length * 0.5, 0.0))
				var cm := core.material_override as ShaderMaterial
				if cm != null:
					_plume_set(plume_cache, cm, "alpha", alpha)
					_plume_set(plume_cache, cm, "bend_deg", bend_d)
					_plume_set(plume_cache, cm, "flicker_amp", flick_a)
					_plume_set(plume_cache, cm, "brightness", brightness * (0.8 if is_entry_burn else 1.0))
					_plume_set(plume_cache, cm, "startup", startup)
					_plume_set(plume_cache, cm, "green_flash", green_flash)
					_plume_set(plume_cache, cm, "expanded_radius", exp_r)
					_plume_set(plume_cache, cm, "time_offset", float(i) * 1.7)
		if afterburn != null:
			afterburn.visible = active and tier == TIER_HIGH and not vac and engine_on
			if afterburn.visible:
				var ab_len := length * 1.4
				afterburn.transform = Transform3D(Basis.from_scale(Vector3(exp_r * 1.4, ab_len, exp_r * 1.4)), Vector3(0.0, -ab_len * 0.5, 0.0))
				var am := afterburn.material_override as ShaderMaterial
				if am != null:
					_plume_set(plume_cache, am, "alpha", alpha * 0.6)
					_plume_set(plume_cache, am, "bend_deg", bend_d)
					_plume_set(plume_cache, am, "flicker_amp", flick_a)
					_plume_set(plume_cache, am, "brightness", brightness)
					_plume_set(plume_cache, am, "startup", startup)
					_plume_set(plume_cache, am, "green_flash", green_flash)
					_plume_set(plume_cache, am, "time_offset", float(i) * 1.7 + 0.4)
		if diamonds != null:
			diamonds.visible = false
		if glow != null:
			glow.visible = false

	# Low-tier single-draw MultiMesh plume.
	var mmi := body.get_meta("low_multimesh", null) as MultiMeshInstance3D
	if mmi != null:
		mmi.visible = visual_on and tier == TIER_LOW
		if mmi.visible and mmi.multimesh != null:
			var mm := mmi.multimesh
			for i in sockets.size():
				var socket := sockets[i] as Node3D
				var vac := str(socket.get_meta("ring_type", "sl")) == "vac"
				var exit_radius := float(socket.get_meta("exit_radius", 0.66))
				var active := bool(active_map.get(i, false))
				var length := plume_length_for(alt, vac, throttle if engine_on else 1.0)
				var exp_r := plume_expanded_radius(alt, vac)
				var pivot := socket.get_parent() as Node3D
				var origin := pivot.position if pivot != null else Vector3.ZERO
				origin.y -= float(socket.get_meta("bell_height_m", 3.1))
				if active:
					mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(exit_radius * exp_r, length, exit_radius * exp_r)), origin + Vector3(0.0, -length * 0.5, 0.0)))
				else:
					mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), origin))
			var mm_mat := mmi.material_override as ShaderMaterial
			if mm_mat != null:
				mm_mat.set_shader_parameter("alpha", plume_alpha_for(alt, false))
				mm_mat.set_shader_parameter("bend_deg", bend)
				mm_mat.set_shader_parameter("flicker_amp", flicker_amp)
				mm_mat.set_shader_parameter("brightness", brightness)
				mm_mat.set_shader_parameter("startup", startup)
				mm_mat.set_shader_parameter("green_flash", green_flash)

	# Cluster plume (starts 3 m below the lowest engine, r 4.9 m, length 25-60 m).
	var cluster := body.get_meta("cluster_plume", null) as MeshInstance3D
	var inner := body.get_meta("plume_inner", null) as MeshInstance3D
	var shock := body.get_meta("shock_diamonds", null) as MeshInstance3D
	var gimbal_basis := Basis.from_euler(gimbal_rot)
	var cluster_len := 25.0 + 35.0 * clampf(alt / 45000.0, 0.0, 1.0)
	if body.vehicle_name == "Ship":
		cluster_len *= 1.5
	cluster_len *= lerpf(0.35, 1.0, pow(throttle if engine_on else 1.0, 0.6))
	var cluster_alpha := CLUSTER_ALPHA * clampf(1.0 - (alt - 20000.0) / 25000.0, 0.0, 1.0)
	cluster_alpha *= plume_brightness(throttle if engine_on else 1.0)
	var flatten := 0.35 if alt < 30.0 else 1.0
	if cluster != null:
		cluster.visible = visual_on
		if cluster.visible:
			cluster.transform = Transform3D(gimbal_basis * Basis.from_scale(Vector3(flatten, cluster_len, 1.0)), gimbal_basis * Vector3(0.0, -CLUSTER_START_OFFSET - cluster_len * 0.5, 0.0))
			var cm := cluster.material_override as ShaderMaterial
			if cm != null:
				_plume_set(plume_cache, cm, "alpha", cluster_alpha)
				_plume_set(plume_cache, cm, "bend_deg", bend)
				_plume_set(plume_cache, cm, "flicker_amp", flicker_amp)
				_plume_set(plume_cache, cm, "brightness", brightness)
				_plume_set(plume_cache, cm, "startup", startup)
				_plume_set(plume_cache, cm, "green_flash", green_flash)
				_plume_set(plume_cache, cm, "flatten", flatten)
	if inner != null:
		inner.visible = visual_on and bool(body.plume_high_detail)
		if inner.visible:
			var ilen := cluster_len * 0.72
			inner.transform = Transform3D(gimbal_basis * Basis.from_scale(Vector3(flatten, ilen, 1.0)), gimbal_basis * Vector3(0.0, -CLUSTER_START_OFFSET - ilen * 0.5, 0.0))
	if shock != null:
		shock.visible = visual_on and bool(body.plume_high_detail)
		if shock.visible:
			shock.transform = Transform3D(gimbal_basis, gimbal_basis * Vector3(0.0, -CLUSTER_START_OFFSET - 0.6, 0.0))

	# Cluster lights: 2 OmniLight3D (40 m main, 80 m secondary at 40 %).
	var lights: Array = body.get_meta("engine_lights", [])
	var lights_enabled: bool = bool(body.get("lights_enabled")) if body.get("lights_enabled") != null else true
	for li in lights.size():
		var light := lights[li] as OmniLight3D
		if light == null:
			continue
		light.visible = visual_on and lights_enabled and tier != TIER_LOW
		if light.visible:
			var base_energy := 4.0 if li == 0 else 1.6
			light.light_energy = base_energy * brightness * flick * (0.8 if is_entry_burn else 1.0)
			light.omni_range = 40.0 if li == 0 else 80.0

	# Landing dust: g = clamp(1 - alt/40, 0, 1) * throttle.
	var g := dust_g(alt, throttle) if visual_on else 0.0
	var fan := body.get_meta("dust_fan", null) as MeshInstance3D
	var ring := body.get_meta("dust_ring", null) as MeshInstance3D
	var dust_p := body.get_meta("dust_particles", null) as GPUParticles3D
	var decal := body.get_meta("dust_decal", null) as MeshInstance3D
	var ground_light := body.get_meta("ground_light", null) as OmniLight3D
	if fan != null:
		fan.visible = g > 0.01
		if fan.visible:
			var fr := dust_fan_radius(g)
			fan.scale = Vector3(fr, 1.0, fr)
	if ring != null:
		ring.visible = g > 0.01
		if ring.visible:
			var rr := dust_ring_radius(g)
			ring.scale = Vector3(rr, 1.0, rr)
	if dust_p != null:
		dust_p.visible = g > 0.05 and tier != TIER_LOW
		dust_p.emitting = g > 0.05 and tier != TIER_LOW
	if decal != null:
		decal.visible = g > 0.01 and tier == TIER_LOW
		if decal.visible:
			var dr := dust_fan_radius(g) * 0.5
			decal.scale = Vector3(dr, 1.0, dr)
	if ground_light != null:
		ground_light.visible = g > 0.01 and lights_enabled and tier != TIER_LOW
		if ground_light.visible:
			ground_light.light_energy = GROUND_LIGHT_ENERGY * g
			ground_light.omni_range = GROUND_LIGHT_RANGE

	# Re-entry heat, plasma shell, flap glow and trail.
	var heat_target := 0.0
	var override_heat: float = float(body.get("entry_heat_override"))
	if override_heat > 0.0:
		heat_target = clampf(override_heat, 0.0, 1.0)
		if dt > 0.0:
			body.entry_heat_override = maxf(0.0, override_heat - dt / 20.0)
	elif body.vehicle_name == "Ship" and float(body.vertical_speed) < 0.0 and alt < 100000.0 and float(body.total_speed) > 1000.0 and alt > 30000.0:
		heat_target = compute_reentry_heat(alt, float(body.total_speed))
	if dt <= 0.0:
		body.entry_heat = heat_target
	elif heat_target > float(body.entry_heat):
		body.entry_heat = move_toward(float(body.entry_heat), heat_target, dt / 15.0)
	else:
		body.entry_heat = move_toward(float(body.entry_heat), heat_target, dt / 20.0)
	var heat := clampf(float(body.entry_heat), 0.0, 1.0)
	body.heat_level = heat
	body.tile_glow = heat
	var shell := body.get_meta("plasma_shell", null) as MeshInstance3D
	if shell != null:
		shell.visible = heat > 0.02
		if shell.visible:
			var pm := shell.material_override as ShaderMaterial
			if pm != null:
				pm.set_shader_parameter("heat", heat)
				pm.set_shader_parameter("wind_dir", body.global_basis.z.normalized() if body.is_inside_tree() else Vector3(0, 0, 1))
	var flap_nodes: Array = body.get_meta("flap_nodes", [])
	var flap_mats: Array = body.get_meta("flap_materials", [])
	var flap_heat_values: Array = []
	for i in flap_nodes.size():
		var fn := flap_nodes[i] as MeshInstance3D
		var fm := flap_mats[i] as StandardMaterial3D if i < flap_mats.size() else null
		var factor := flap_heat_factor(str(fn.name) if fn != null else "")
		var fh := clampf(heat * factor, 0.0, 1.2)
		flap_heat_values.append(fh)
		if fm != null:
			fm.emission_enabled = heat > 0.01
			fm.emission = flap_heat_color(heat, factor)
			fm.emission_energy_multiplier = fh * 2.5
	body.set_meta("flap_heat_values", flap_heat_values)
	var trail := body.get_meta("reentry_trail", null) as GPUParticles3D
	var sparks := body.get_meta("reentry_sparks", null) as GPUParticles3D
	var smoke := body.get_meta("reentry_smoke", null) as GPUParticles3D
	var ribbon := body.get_meta("reentry_ribbon", null) as MeshInstance3D
	var trail_on := heat > 0.05
	if trail != null:
		trail.visible = trail_on and tier != TIER_LOW
		trail.emitting = trail_on and tier != TIER_LOW
	if sparks != null:
		sparks.visible = trail_on and tier == TIER_HIGH
		sparks.emitting = trail_on and tier == TIER_HIGH
	if smoke != null:
		smoke.visible = trail_on and tier == TIER_HIGH
		smoke.emitting = trail_on and tier == TIER_HIGH
	if ribbon != null:
		ribbon.visible = trail_on and tier == TIER_LOW

	# Hull soot and heat glow.
	if engine_on and dt > 0.0:
		body.soot_level = minf(1.0, float(body.soot_level) + 0.02 * throttle * dt)
	if heat > 0.2 and dt > 0.0:
		body.soot_level = minf(1.0, float(body.soot_level) + 0.03 * heat * dt)
	var hull_mats: Array = body.get_meta("hull_materials", [])
	var soot_now := clampf(float(body.soot_level), 0.0, 1.0)
	var last_soot := float(body.get_meta("hull_last_soot", -1.0))
	var last_heat := float(body.get_meta("hull_last_heat", -1.0))
	if absf(soot_now - last_soot) > 0.000001 or absf(heat - last_heat) > 0.000001:
		body.set_meta("hull_last_soot", soot_now)
		body.set_meta("hull_last_heat", heat)
		for hm in hull_mats:
			var sm := hm as ShaderMaterial
			if sm != null:
				sm.set_shader_parameter("soot", soot_now)
				sm.set_shader_parameter("heat", heat)
				sm.set_shader_parameter("tile_glow", heat)

	# Max-Q collar and puffs.
	if bool(body.maxq_active):
		body.maxq_timer = float(body.maxq_timer) + dt
		var tq: float = float(body.maxq_timer)
		var total := MAXQ_IN_S + MAXQ_HOLD_S + MAXQ_OUT_S
		var collar := body.get_meta("maxq_collar", null) as MeshInstance3D
		var puffs := body.get_meta("maxq_puffs", null) as GPUParticles3D
		if tq >= total:
			body.maxq_active = false
			if collar != null:
				collar.visible = false
			if puffs != null:
				puffs.visible = false
				puffs.emitting = false
		else:
			var ramp := clampf(tq / MAXQ_IN_S, 0.0, 1.0)
			if tq > MAXQ_IN_S + MAXQ_HOLD_S:
				ramp = clampf(1.0 - (tq - MAXQ_IN_S - MAXQ_HOLD_S) / MAXQ_OUT_S, 0.0, 1.0)
			if collar != null:
				collar.visible = true
				var chord := lerpf(1.0, 3.0, ramp)
				collar.scale = Vector3(1.0, chord / MAXQ_COLLAR_CHORD, 1.0)
				var cmat := collar.material_override as StandardMaterial3D
				if cmat != null:
					cmat.albedo_color.a = MAXQ_COLLAR_OPACITY * ramp
			if puffs != null:
				puffs.visible = tier != TIER_LOW and ramp > 0.05
				puffs.emitting = tier != TIER_LOW and ramp > 0.05

	# Staging vent puffs.
	if float(body.staging_vent_timer) > 0.0:
		body.staging_vent_timer = maxf(0.0, float(body.staging_vent_timer) - dt)
	var vent := body.get_meta("staging_vent", null) as GPUParticles3D
	if vent != null:
		var vent_on := float(body.staging_vent_timer) > 0.0 and tier != TIER_LOW
		vent.visible = vent_on
		vent.emitting = vent_on
	PerfFlightCounters.add_usec("exhaust", _pf_t0)
