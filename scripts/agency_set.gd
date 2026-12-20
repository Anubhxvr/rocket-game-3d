extends Node3D
## Round 34 Space Agency set. Procedural exterior coast and high-bay interior.
## No external assets, no shaders, no paid files. Reuses the existing rocket
## meshes in HangarScene; only adds the building, coast and lights around them.

const TIER_LOW := 0
const TIER_BALANCED := 1
const TIER_HIGH := 2

const C_SHELL := Color("27313C")
const C_SHELL_DARK := Color("1B232C")
const C_TRUSS := Color("3B4652")
const C_CONCRETE := Color("777B7D")
const C_FLOOR := Color("4B5056")
const C_DOOR := Color("E2661E")
const C_HAZARD := Color("F2C230")
const C_WATER := Color("315A73")
const C_SAND := Color("B8A783")
const C_LAMP := Color("FFE3B0")
const C_RUNWAY := Color("343A40")
const C_ROCK := Color("6E7478")

var tier: int = TIER_HIGH
var built: bool = false
var stage_h: float = 100.0
var _materials: Dictionary = {}
var _draw_proxy: int = 0
var _primitives: int = 0
var _lights: int = 0
var _shadow_lights: int = 0
var _high_only: Array = []
var _low_only: Array = []

func build_for(hangar_scene, p_tier: int = TIER_HIGH) -> void:
	stage_h = maxf(30.0, float(hangar_scene.stage_height) if hangar_scene != null else 100.0)
	tier = clampi(p_tier, TIER_LOW, TIER_HIGH)
	clear_set()
	built = true
	_make_materials()
	if tier == TIER_LOW:
		_build_low()
	else:
		_build_high()
	if hangar_scene != null and hangar_scene.has_method("set_agency_mode"):
		hangar_scene.set_agency_mode(true)
		if hangar_scene.has_method("set_agency_set"):
			hangar_scene.set_agency_set(self)

func clear_set() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_high_only.clear()
	_low_only.clear()
	_draw_proxy = 0
	_primitives = 0
	_lights = 0
	_shadow_lights = 0
	built = false

func set_tier(p_tier: int) -> void:
	var nt := clampi(p_tier, TIER_LOW, TIER_HIGH)
	var scene := get_parent()
	if scene == null or not built or nt == tier:
		return
	# Keep the parent HangarScene; rebuild only the Agency set children.
	var s = scene
	build_for(s, nt)

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.75, unshaded: bool = false) -> StandardMaterial3D:
	if tier == TIER_LOW:
		unshaded = true
	var key := "%s|%.2f|%.2f|%s" % [color.to_html(true), metallic, roughness, str(unshaded)]
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials[key] = m
	return m

func _make_materials() -> void:
	_materials.clear()
	# Shared materials only. Low uses flat unshaded materials.
	var flat := tier == TIER_LOW
	_mat(C_SHELL, 0.25, 0.65, flat)
	_mat(C_SHELL_DARK, 0.15, 0.8, flat)
	_mat(C_TRUSS, 0.45, 0.5, flat)
	_mat(C_CONCRETE, 0.0, 0.9, flat)
	_mat(C_FLOOR, 0.2, 0.7, flat)
	_mat(C_DOOR, 0.2, 0.55, flat)
	_mat(C_HAZARD, 0.1, 0.6, flat)
	_mat(C_WATER, 0.1, 0.35, flat)
	_mat(C_SAND, 0.0, 0.95, flat)
	_mat(C_RUNWAY, 0.1, 0.85, flat)
	_mat(C_ROCK, 0.1, 0.9, flat)
	# Emissive lamp material is shared by every strip and mast light.
	var key := "%s|emissive" % C_LAMP.to_html(true)
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = C_LAMP
		m.emission_enabled = true
		m.emission = C_LAMP
		m.emission_energy_multiplier = 0.85 if tier == TIER_HIGH else 0.55
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if tier == TIER_LOW else BaseMaterial3D.SHADING_MODE_PER_PIXEL
		_materials[key] = m

func _lamp_mat() -> Material:
	return _materials["%s|emissive" % C_LAMP.to_html(true)] as Material

func _box(parent: Node3D, nm: String, pos: Vector3, size: Vector3, mat: Material, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_draw_proxy += 1
	_primitives += 12
	return mi

func _plane(parent: Node3D, nm: String, pos: Vector3, size: Vector2, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var mesh := PlaneMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_draw_proxy += 1
	_primitives += 2
	return mi

func _multibox(parent: Node3D, nm: String, transforms: Array, size: Vector3, mat: Material, cast_shadow: bool = true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	var mesh := BoxMesh.new()
	mesh.size = size
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i] as Transform3D)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	_draw_proxy += 1
	_primitives += 12 * transforms.size()
	return mmi

func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	return Transform3D(b.scaled(scl), pos)

# ------------------------------------------------------------------ High set

func _build_high() -> void:
	var H := stage_h
	var ext := Node3D.new()
	ext.name = "AgencyExterior"
	add_child(ext)
	# Coast: water, sand shelf and service road outside the bay.
	_plane(ext, "AgencyWater", Vector3(0, -0.35, 0), Vector2(H * 16.0, H * 16.0), _mat(C_WATER))
	_plane(ext, "AgencySand", Vector3(0, -0.08, 0), Vector2(H * 7.0, H * 7.0), _mat(C_SAND))
	_box(ext, "AgencyRunway", Vector3(0, -0.03, H * 3.0), Vector3(H * 0.34, 0.08, H * 2.2), _mat(C_RUNWAY), false)
	var rocks: Array = []
	for i in 10:
		var side := -1.0 if i % 2 == 0 else 1.0
		var rx := side * (H * (1.7 + 0.22 * float(i % 5)))
		var rz := H * (2.6 + 0.45 * float(i / 2))
		rocks.append(_xf(Vector3(rx, 0.25, rz), Vector3(0, 25.0 * float(i), 0), Vector3(0.8 + 0.12 * float(i % 3), 0.6, 0.9)))
	_multibox(ext, "AgencyCoastProps", rocks, Vector3(H * 0.07, H * 0.06, H * 0.09), _mat(C_ROCK), true)
	var posts: Array = []
	for i in 6:
		posts.append(_xf(Vector3((-1.0 if i % 2 == 0 else 1.0) * H * 0.21, H * 0.10, H * (2.25 + 0.42 * float(i / 2))), Vector3.ZERO))
	_multibox(ext, "AgencyRoadPosts", posts, Vector3(0.18, H * 0.20, 0.18), _mat(C_DOOR), true)

	var bay := Node3D.new()
	bay.name = "AgencyHighBay"
	add_child(bay)
	var floor_mat := _mat(C_FLOOR)
	var wall_mat := _mat(C_SHELL, 0.15, 0.85)
	var dark_mat := _mat(C_SHELL_DARK, 0.1, 0.9)
	# Shelter shell: floor, back wall, two side walls and roof slab.
	_box(bay, "BayFloor", Vector3(0, 0.02, H * 0.55), Vector3(H * 2.9, 0.12, H * 3.7), floor_mat, false)
	_box(bay, "BayBackWall", Vector3(0, H * 0.82, -H * 1.28), Vector3(H * 2.9, H * 1.64, H * 0.14), wall_mat)
	_box(bay, "BayLeftWall", Vector3(-H * 1.43, H * 0.82, H * 0.55), Vector3(H * 0.12, H * 1.64, H * 3.7), wall_mat)
	_box(bay, "BayRightWall", Vector3(H * 1.43, H * 0.82, H * 0.55), Vector3(H * 0.12, H * 1.64, H * 3.7), wall_mat)
	_box(bay, "BayRoof", Vector3(0, H * 1.69, H * 0.55), Vector3(H * 3.0, H * 0.16, H * 3.8), dark_mat)
	# Open bay door frame at the seaward end. Header and pillars are one MultiMesh.
	var frame: Array = []
	frame.append(_xf(Vector3(0, H * 1.50, H * 2.38), Vector3.ZERO))
	frame.append(_xf(Vector3(-H * 1.24, H * 0.75, H * 2.38), Vector3.ZERO))
	frame.append(_xf(Vector3(H * 1.24, H * 0.75, H * 2.38), Vector3.ZERO))
	var fsize := Vector3(H * 0.28, H * 0.20, H * 0.18)
	_multibox(bay, "AgencyBayDoorFrame", frame, fsize, _mat(C_DOOR), true)
	# Hazard sill at the door threshold.
	_box(bay, "AgencyBaySill", Vector3(0, 0.10, H * 2.34), Vector3(H * 2.45, 0.10, H * 0.12), _mat(C_HAZARD), false)
	# Interior wall ribs and roof trusses are batched draw calls.
	var ribs: Array = []
	for i in 8:
		var z := -H * 1.1 + H * 3.25 * (float(i) + 0.5) / 8.0
		ribs.append(_xf(Vector3(-H * 1.34, H * 0.82, z)))
		ribs.append(_xf(Vector3(H * 1.34, H * 0.82, z)))
	_multibox(bay, "AgencyWallRibs", ribs, Vector3(H * 0.07, H * 1.52, H * 0.07), _mat(C_TRUSS), true)
	var trusses: Array = []
	for i in 5:
		var z2 := -H * 0.95 + H * 2.55 * float(i) / 4.0
		trusses.append(_xf(Vector3(0, H * 1.56, z2)))
	_multibox(bay, "AgencyRoofTrusses", trusses, Vector3(H * 2.72, H * 0.09, H * 0.08), _mat(C_TRUSS), true)
	# Warm work lights: one emissive strip group plus one shadowed spot and one fill.
	var strips: Array = []
	for i in 3:
		var z3 := H * (0.15 + 0.75 * float(i))
		strips.append(_xf(Vector3(-H * 0.62, H * 1.54, z3)))
		strips.append(_xf(Vector3(H * 0.62, H * 1.54, z3)))
	_multibox(bay, "AgencyLightStrips", strips, Vector3(H * 0.34, H * 0.035, H * 0.12), _lamp_mat(), false)
	var work := SpotLight3D.new()
	work.name = "AgencyWorkLight"
	work.light_color = Color("E4EEFF")
	work.light_energy = 1.6
	work.spot_range = H * 2.6
	work.spot_angle = 38.0
	work.shadow_enabled = true
	work.position = Vector3(0, H * 1.50, H * 1.25)
	work.rotation_degrees = Vector3(-76.0, 0.0, 0.0)
	bay.add_child(work)
	_lights += 1
	_shadow_lights += 1
	var fill := OmniLight3D.new()
	fill.name = "AgencyFillLight"
	fill.light_color = Color("B8D4F2")
	fill.light_energy = 0.55
	fill.omni_range = H * 2.8
	fill.shadow_enabled = false
	fill.position = Vector3(0, H * 0.95, H * 2.0)
	bay.add_child(fill)
	_lights += 1
	# Gantry crane, hoist and service catwalk: three boxes and one rail batch.
	_box(bay, "AgencyGantryBeam", Vector3(0, H * 1.34, H * 0.18), Vector3(H * 2.5, H * 0.10, H * 0.13), _mat(C_TRUSS), true)
	_box(bay, "AgencyGantryHoist", Vector3(H * 0.34, H * 1.22, H * 0.18), Vector3(H * 0.16, H * 0.20, H * 0.16), _mat(C_DOOR), true)
	_box(bay, "AgencyCatwalk", Vector3(-H * 1.08, H * 0.62, H * 0.25), Vector3(H * 0.34, H * 0.06, H * 2.0), _mat(C_CONCRETE), true)
	var rails: Array = []
	for i in 5:
		rails.append(_xf(Vector3(-H * 0.92, H * 0.86, -H * 0.55 + H * 0.4 * float(i))))
	_multibox(bay, "AgencyCatwalkRails", rails, Vector3(H * 0.035, H * 0.44, H * 0.035), _mat(C_TRUSS), false)
	_box(bay, "AgencyBaySign", Vector3(0, H * 1.47, H * 2.47), Vector3(H * 0.78, H * 0.13, H * 0.03), _mat(C_HAZARD), false)

# ------------------------------------------------------------------ Low set

func _build_low() -> void:
	var H := stage_h
	var ext := Node3D.new()
	ext.name = "AgencyExterior"
	add_child(ext)
	# Fewer props: water and sand only.
	_plane(ext, "AgencyWater", Vector3(0, -0.35, 0), Vector2(H * 12.0, H * 12.0), _mat(C_WATER))
	_plane(ext, "AgencySand", Vector3(0, -0.08, 0), Vector2(H * 5.0, H * 5.0), _mat(C_SAND))
	var bay := Node3D.new()
	bay.name = "AgencyHighBay"
	add_child(bay)
	var floor_mat := _mat(C_FLOOR)
	var wall_mat := _mat(C_SHELL, 0.15, 0.85)
	_box(bay, "BayFloor", Vector3(0, 0.02, H * 0.55), Vector3(H * 2.9, 0.12, H * 3.7), floor_mat, false)
	_box(bay, "BayBackWall", Vector3(0, H * 0.82, -H * 1.28), Vector3(H * 2.9, H * 1.64, H * 0.14), wall_mat, false)
	_box(bay, "BayLeftWall", Vector3(-H * 1.43, H * 0.82, H * 0.55), Vector3(H * 0.12, H * 1.64, H * 3.7), wall_mat, false)
	_box(bay, "BayRightWall", Vector3(H * 1.43, H * 0.82, H * 0.55), Vector3(H * 0.12, H * 1.64, H * 3.7), wall_mat, false)
	_box(bay, "BayRoof", Vector3(0, H * 1.69, H * 0.55), Vector3(H * 3.0, H * 0.16, H * 3.8), _mat(C_SHELL_DARK), false)
	_box(bay, "AgencyBayDoorFrame", Vector3(0, H * 1.50, H * 2.38), Vector3(H * 2.76, H * 0.20, H * 0.18), _mat(C_DOOR), false)
	_box(bay, "AgencyLightStrips", Vector3(0, H * 1.54, H * 1.10), Vector3(H * 1.0, H * 0.035, H * 0.12), _lamp_mat(), false)
	var fill := OmniLight3D.new()
	fill.name = "AgencyFillLight"
	fill.light_color = Color("D6E4F5")
	fill.light_energy = 0.7
	fill.omni_range = H * 2.8
	fill.shadow_enabled = false
	fill.position = Vector3(0, H * 1.05, H * 1.2)
	bay.add_child(fill)
	_lights += 1

# ------------------------------------------------------------------ helpers

func stats() -> Dictionary:
	return {
		"tier": "Low" if tier == TIER_LOW else ("Balanced" if tier == TIER_BALANCED else "High"),
		"tier_id": tier,
		"draw_calls": _draw_proxy,
		"primitives": _primitives,
		"lights": _lights,
		"shadow_lights": _shadow_lights,
		"shadow_lights_total_scene": _shadow_lights + 1,
		"meshes": _draw_proxy,
		"shader_noise": "none",
	}

func flyin_start_local() -> Vector3:
	var H := stage_h
	return Vector3(H * 0.72, H * 0.74, H * 4.9)

func flyin_mid_target_local() -> Vector3:
	return Vector3(0.0, stage_h * 0.42, stage_h * 1.1)

func flyin_has_full_set() -> bool:
	return tier == TIER_HIGH or tier == TIER_BALANCED

func has_high_props() -> bool:
	return get_node_or_null("AgencyHighBay/AgencyRoofTrusses") != null and get_node_or_null("AgencyExterior/AgencyCoastProps") != null
