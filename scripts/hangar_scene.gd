extends Node3D
## Round 28 3D hangar: build pad below, rocket, SpaceX-style launch tower and
## mount ahead. Geometry is built once. High keeps full detail; R23 Intel High
## lowers only the 3D scale outside this scene. No per-frame geometry work.

const StackScene = preload("res://scenes/rocket_stack.tscn")
const Visuals = preload("res://scripts/vehicle_visuals.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const Model = preload("res://scripts/hangar_editor_model.gd")
const QualityTier = preload("res://scripts/quality_tier.gd")
const IdleDriftScript = preload("res://scripts/idle_camera_drift.gd")

const C_TOWER := Color("3A3F45")
const C_MOUNT := Color("4B5158")
const C_PAD := Color("6E7276")
const C_PAD_DARK := Color("2E3237")
const C_CONCRETE := Color("9A9C9E")
const C_GRAVEL := Color("A8A49C")
const C_TANK := Color("E6E6E2")
const C_ORANGE := Color("E2661E")
const C_HAZARD := Color("F2C230")
const C_SKY_TOP := Color("0A1730")
const C_SKY_MID := Color("5E7FA6")
const C_SKY_LOW := Color("7C8FA6")
const C_SUN := Color("FFE3C4")

var camera: Camera3D = null
var rocket_root: Node3D = null
var rocket: RigidBody3D = null
var ghost: Node3D = null
var ghost_outline: MeshInstance3D = null
var ghost_mesh: MeshInstance3D = null
var ghost_mat: StandardMaterial3D = null
var outline_mat: StandardMaterial3D = null
var ring_nodes: Array = []
var build_pad: Node3D = null
var tower: Node3D = null
var stage_height: float = 100.0
var rocket_base_y: float = 1.2
var _built: bool = false
var _tier: int = 2
var _max_h_scale: float = 100.0
var _ghost_family: String = ""
var _ghost_part_id: String = ""
var _rocket_serial: int = 0
# Round 32 touch camera: orbit yaw/pitch in radians, zoom = distance scale.
var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.0
var _cam_zoom: float = 1.0
# Round 34: Agency hosts the same scene inside the high-bay set.
var agency_mode: bool = false
var agency_set: Node3D = null
var _env: Environment = null
var _sun: DirectionalLight3D = null
# Round 47 idle camera drift (hangar only, never flight).
var _drift_enabled: bool = false
var _drift_wait: float = 0.0
var _drift_active: bool = false
var _drift_yaw_offset: float = 0.0
var _interaction_busy: bool = false
var _rings_visible: bool = false
var _drift_timer: Timer = null

func build(design, tier: int = 2) -> void:
	if _built:
		return
	_built = true
	_tier = clampi(tier, 0, 2)
	stage_height = maxf(30.0, design.stack_height_m() if design != null and design.has_method("stack_height_m") else 100.0)
	_max_h_scale = stage_height
	_build_environment()
	_build_ground_and_pad()
	_build_launch_site()
	_build_camera()
	_build_rocket(design)
	_build_ghost()
	_build_attach_rings()
	_build_drift_timer()

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.62) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

func _add_box(parent: Node3D, nm: String, pos: Vector3, size: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, nm: String, pos: Vector3, radius: float, height: float, mat: Material, rot: Vector3 = Vector3.ZERO, segs: int = 16, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segs
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "HangarEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = C_SKY_TOP
	sm.sky_horizon_color = C_SKY_MID
	sm.ground_horizon_color = C_SKY_LOW
	sm.ground_bottom_color = Color("1A1F29")
	sm.sun_angle_max = 8.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7393BA")
	env.ambient_light_energy = 0.38 if _tier == 2 else 0.46
	env.tonemap_mode = Environment.TONE_MAPPER_ACES if _tier == 2 else Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = _tier == 2
	env.glow_intensity = 0.12
	env.fog_enabled = true
	env.fog_light_color = Color("7F93AB")
	env.fog_density = 0.0010
	env.fog_sky_affect = 0.12
	we.environment = env
	_env = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "HangarSun"
	sun.rotation_degrees = Vector3(-10.0, -32.0, 0.0)
	sun.light_color = C_SUN
	sun.light_energy = 1.6 if _tier == 2 else 1.3
	sun.shadow_enabled = _tier == 2
	sun.directional_shadow_max_distance = 420.0
	add_child(sun)
	_sun = sun
	_apply_look()

func _build_ground_and_pad() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "GravelGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	ground.mesh = plane
	ground.material_override = _mat(C_GRAVEL, 0.0, 0.95)
	ground.position.y = -0.02
	add_child(ground)
	build_pad = Node3D.new()
	build_pad.name = "BuildPad"
	add_child(build_pad)
	# 14 m staging disc, 1.2 m high, hazard ring and six hold-down clamps.
	_add_cyl(build_pad, "StagingPad", Vector3(0, 0.6, 0), 7.0, 1.2, _mat(C_PAD, 0.2, 0.7), Vector3.ZERO, 48)
	_add_cyl(build_pad, "PadHazardRing", Vector3(0, 1.21, 0), 6.2, 0.04, _mat(C_HAZARD, 0.1, 0.6), Vector3.ZERO, 48, false)
	_add_cyl(build_pad, "PadTop", Vector3(0, 1.24, 0), 5.4, 0.06, _mat(C_PAD_DARK, 0.25, 0.68), Vector3.ZERO, 48, false)
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.2
		_add_box(build_pad, "HoldClamp_%d" % i, Vector3(cos(a) * 5.7, 1.55, sin(a) * 5.7), Vector3(0.75, 0.9, 0.55), _mat(C_ORANGE, 0.3, 0.5))

func _build_launch_site() -> void:
	tower = Node3D.new()
	tower.name = "LaunchSite"
	add_child(tower)
	var H := stage_height
	var tz := -1.7 * H
	var tower_h := 1.35 * H
	var tower_w := 0.083 * H
	var mount_h := 0.16 * tower_h
	var mount_w := 0.33 * tower_h
	var mat_tower := _mat(C_TOWER, 0.55, 0.42)
	var mat_mount := _mat(C_MOUNT, 0.45, 0.48)
	var mat_conc := _mat(C_CONCRETE, 0.0, 0.9)
	# Concrete apron and flame trench opening away from the camera.
	_add_box(tower, "Apron", Vector3(0, 0.08, tz), Vector3(H * 1.3, 0.16, H * 1.1), mat_conc, false)
	_add_box(tower, "FlameTrench", Vector3(-H * 0.24, 0.17, tz), Vector3(H * 0.5, 0.05, H * 0.12), _mat(Color("14181E"), 0.0, 0.95), false)
	# Launch mount: table on six legs, deflector opening sideways-left.
	_add_box(tower, "MountTable", Vector3(0, mount_h, tz), Vector3(mount_w, mount_h * 0.2, mount_w), mat_mount)
	for i in 6:
		var sx := -1.0 if i % 2 == 0 else 1.0
		var sz := -1.0 if i < 2 else (0.0 if i < 4 else 1.0)
		_add_box(tower, "MountLeg_%d" % i, Vector3(sx * mount_w * 0.42, mount_h * 0.42, tz + sz * mount_w * 0.36), Vector3(mount_w * 0.09, mount_h * 0.84, mount_w * 0.09), mat_mount)
	_add_box(tower, "Deflector", Vector3(-mount_w * 0.32, mount_h * 0.3, tz), Vector3(mount_w * 0.62, mount_h * 0.16, mount_w * 0.74), _mat(Color("2B3038"), 0.5, 0.5)).rotation_degrees.z = -18.0
	# Tower: six sections, base 0.083 H, mast, chopsticks 65-70%, QD arms, crew arm.
	var tx := tower_h * 0.16
	_add_box(tower, "TowerBase", Vector3(tx, tower_h * 0.08, tz - tower_w * 2.5), Vector3(tower_w * 1.5, tower_h * 0.16, tower_w * 1.5), mat_conc)
	var sections := 6
	for i in sections:
		var sy := tower_h * (0.16 + 0.84 * (float(i) + 0.5) / float(sections))
		var sh := tower_h * 0.84 / float(sections)
		_add_box(tower, "TowerSection_%d" % i, Vector3(tx, sy, tz - tower_w * 2.5), Vector3(tower_w, sh, tower_w), mat_tower)
		_add_box(tower, "TowerBrace_%d" % i, Vector3(tx - tower_w * 0.52, sy, tz - tower_w * 2.5), Vector3(0.18, sh * 0.92, 0.18), _mat(Color("565D66"), 0.5, 0.42))
		_add_box(tower, "TowerBraceR_%d" % i, Vector3(tx + tower_w * 0.52, sy, tz - tower_w * 2.5), Vector3(0.18, sh * 0.92, 0.18), _mat(Color("565D66"), 0.5, 0.42))
	_add_cyl(tower, "TowerMast", Vector3(tx, tower_h + 0.08 * H, tz - tower_w * 2.5), 0.16, 0.16 * H, mat_tower, Vector3.ZERO, 10)
	var arm_len := absf(tx) + tower_w
	var chop_y := tower_h * 0.68
	_add_box(tower, "ChopstickA", Vector3(tx * 0.55, chop_y + 0.45, tz - tower_w * 0.5), Vector3(arm_len, 0.5, 0.55), _mat(Color("5A6068"), 0.6, 0.4))
	_add_box(tower, "ChopstickB", Vector3(tx * 0.55, chop_y - 0.45, tz - tower_w * 0.5), Vector3(arm_len, 0.5, 0.55), _mat(Color("5A6068"), 0.6, 0.4))
	_add_box(tower, "QDarmLow", Vector3(tx * 0.45, tower_h * 0.45, tz - tower_w * 0.9), Vector3(arm_len * 0.8, 0.32, 0.32), mat_mount)
	_add_box(tower, "QDarmHigh", Vector3(tx * 0.45, tower_h * 0.75, tz - tower_w * 0.9), Vector3(arm_len * 0.8, 0.32, 0.32), mat_mount)
	_add_box(tower, "CrewArm", Vector3(tx * 0.45, tower_h * 0.75 + 0.6, tz - tower_w * 1.25), Vector3(arm_len * 0.75, 0.38, 0.55), _mat(C_TANK, 0.1, 0.5))
	# Tank farm right-rear, water tower left, crawlerway lanes, lightning towers at High only.
	var mat_tank := _mat(C_TANK, 0.25, 0.4)
	for i in 3:
		var px := H * 0.42 + float(i) * H * 0.11
		var pz := tz - H * 0.16 - float(i) * H * 0.05
		_add_cyl(tower, "FarmTank_%d" % i, Vector3(px, H * 0.12, pz), H * 0.055, H * 0.24, mat_tank, Vector3.ZERO, 20)
		_add_cyl(tower, "FarmTankCap_%d" % i, Vector3(px, H * 0.245, pz), H * 0.058, H * 0.02, _mat(C_ORANGE, 0.3, 0.5), Vector3.ZERO, 20)
	_add_cyl(tower, "WaterTowerStem", Vector3(-H * 0.46, H * 0.35, tz - H * 0.1), H * 0.014, H * 0.7, mat_tower, Vector3.ZERO, 12)
	_add_cyl(tower, "WaterTowerTank", Vector3(-H * 0.46, H * 0.76, tz - H * 0.1), H * 0.075, H * 0.16, mat_tank, Vector3.ZERO, 24)
	for lane in [-1.0, 1.0]:
		_add_box(tower, "CrawlerLane_%d" % int(lane), Vector3(lane * (H * 0.08 + 2.0), 0.06, -H * 0.55), Vector3(4.0, 0.08, H * 1.1), _mat(Color("4A4E54"), 0.1, 0.9), false)
	if _tier == 2:
		for side_raw in [-1.0, 1.0]:
			var side := float(side_raw)
			var lx := side * H * 0.62
			var lz := tz - H * 0.18
			_add_cyl(tower, "LightningTower_%d" % int(side), Vector3(lx, tower_h, lz), H * 0.012, tower_h * 2.0, mat_tower, Vector3.ZERO, 8, false)
			var lamp := _add_box(tower, "Lamp_%d" % int(side), Vector3(tx + side * tower_w * 0.6, tower_h * 0.9, tz - tower_w * 2.4), Vector3(tower_w * 0.22, tower_w * 0.16, 0.2), _mat(C_HAZARD, 0.0, 0.4), false)
			var lm := lamp.material_override as StandardMaterial3D
			lm.emission_enabled = true
			lm.emission = C_HAZARD
			lm.emission_energy_multiplier = 1.6

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "HangarCamera"
	camera.fov = 50.0
	camera.near = 0.5
	camera.far = 3000.0
	add_child(camera)
	_frame_camera()
	camera.current = true

func _frame_camera() -> void:
	if camera == null:
		return
	var H := stage_height
	# Research framing: 1.8 H behind, 0.55 H up, aim 0.45 H, +0.15 H x offset.
	# Round 32: the same frame with user orbit (yaw/pitch) and zoom on top.
	var base_pos := Vector3(H * 0.15, H * 0.55, H * 1.8)
	var target := Vector3(-H * 0.06, H * 0.45, 0.0)
	var off := (base_pos - target) * _cam_zoom
	off = off.rotated(Vector3.UP, _cam_yaw + _drift_yaw_offset).rotated(Vector3.RIGHT, -_cam_pitch)
	camera.position = target + off
	if camera.position.distance_to(target) > 0.01:
		camera.look_at(target, Vector3.UP)

## One-finger drag on empty space. Delta is in logical pixels.
func orbit_by(delta_px: Vector2) -> void:
	note_activity()
	var a: Vector2 = Model.orbit_after(_cam_yaw, _cam_pitch, delta_px)
	_cam_yaw = a.x
	_cam_pitch = a.y
	_frame_camera()
	_wake_draw()

## Distance scale: factor above 1 moves the camera away.
func zoom_by(factor: float) -> void:
	note_activity()
	_cam_zoom = Model.zoom_after(_cam_zoom, factor)
	_frame_camera()
	_wake_draw()

func reset_camera() -> void:
	_cam_yaw = 0.0
	_cam_pitch = 0.0
	_cam_zoom = 1.0
	_drift_yaw_offset = 0.0
	_drift_wait = 0.0
	_drift_active = false
	_set_drift_render(false)
	_frame_camera()
	_wake_draw()

func camera_orbit_state() -> Dictionary:
	return {"yaw": _cam_yaw + _drift_yaw_offset, "pitch": _cam_pitch, "zoom": _cam_zoom}

func _build_drift_timer() -> void:
	if IdleDriftScript.is_headless():
		return
	_drift_timer = Timer.new()
	_drift_timer.name = "HangarIdleDriftTimer"
	_drift_timer.one_shot = true
	_drift_timer.wait_time = IdleDriftScript.IDLE_DELAY_S
	_drift_timer.timeout.connect(_on_drift_timeout)
	add_child(_drift_timer)

func _arm_drift_timer() -> void:
	if _drift_timer == null:
		return
	_drift_timer.stop()
	if not _drift_enabled or _interaction_busy or _drift_active:
		return
	if not IdleDriftScript.runtime_allowed() or not _drift_host_active():
		return
	_drift_timer.wait_time = IdleDriftScript.IDLE_DELAY_S
	_drift_timer.start()

func _on_drift_timeout() -> void:
	if not _drift_can_run():
		_arm_drift_timer()
		return
	_drift_wait = 0.0
	_drift_active = true
	_set_drift_render(true)
	set_process(true)

func set_drift_enabled(on: bool) -> void:
	_drift_enabled = on
	_drift_wait = 0.0
	if not on:
		_drift_active = false
		if _drift_timer != null:
			_drift_timer.stop()
		_set_drift_render(false)
		if not _rings_visible:
			set_process(false)
	else:
		_arm_drift_timer()

func set_interaction_busy(on: bool) -> void:
	_interaction_busy = on
	if on:
		note_activity()
	else:
		_arm_drift_timer()

func note_activity() -> void:
	_drift_wait = 0.0
	if _drift_active:
		_drift_active = false
		_set_drift_render(false)
		if not _rings_visible:
			set_process(false)
	_arm_drift_timer()

func _drift_host_active() -> bool:
	var n: Node = get_parent()
	while n != null:
		if n is Control and str(n.name) == "HangarEditor":
			var ctrl := n as Control
			if not ctrl.visible:
				return false
			var ie = ctrl.get("interaction_enabled")
			if ie != null and not bool(ie):
				return false
			return true
		n = n.get_parent()
	return true

func _drift_can_run() -> bool:
	if not _drift_enabled or _interaction_busy:
		return false
	if not _drift_host_active():
		return false
	if not is_inside_tree() or get_tree() == null or get_tree().paused:
		return false
	return IdleDriftScript.runtime_allowed()

func _set_drift_render(on: bool) -> void:
	var vp := get_viewport() as SubViewport
	if vp == null:
		return
	if on:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	elif not _interaction_busy:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func advance_drift(delta: float) -> void:
	if not _drift_can_run():
		if _drift_active:
			_drift_active = false
			_set_drift_render(false)
		_drift_wait = 0.0
		return
	var was: bool = _drift_active
	var st: Dictionary = IdleDriftScript.step(_drift_wait, _drift_active, delta, IdleDriftScript.HANGAR_YAW_SPEED_RAD_S)
	_drift_wait = float(st.get("wait_s", 0.0))
	_drift_active = bool(st.get("active", false))
	if _drift_active and not was:
		_set_drift_render(true)
		if _drift_timer != null:
			_drift_timer.stop()
		set_process(true)
	elif was and not _drift_active:
		_set_drift_render(false)
	var dy := float(st.get("yaw_rad", 0.0))
	if dy != 0.0:
		_drift_yaw_offset += dy
		_frame_camera()
		_wake_draw()

func is_drifting() -> bool:
	return _drift_active

func drift_wait_s() -> float:
	return _drift_wait

func drift_angle_rad() -> float:
	return _drift_yaw_offset

func drift_idle_delay_s() -> float:
	return IdleDriftScript.IDLE_DELAY_S

func drift_max_speed_rad_s() -> float:
	return IdleDriftScript.MAX_ANGULAR_SPEED_RAD_S

func _build_rocket(design) -> void:
	if rocket_root != null and is_instance_valid(rocket_root):
		remove_child(rocket_root)
		rocket_root.queue_free()
	rocket_root = Node3D.new()
	rocket_root.name = "RocketMount"
	add_child(rocket_root)
	rocket = StackScene.instantiate() as RigidBody3D
	if rocket == null:
		return
	_rocket_serial += 1
	rocket.name = "HangarRocket"
	rocket.freeze = true
	if design != null:
		rocket.configure_rocket_design(design)
	else:
		rocket.configure_rocket_design(Model.DesignScript.default_design())
	rocket_root.add_child(rocket)
	rocket.freeze = true
	rocket.set_physics_process(false)
	rocket.set_process(false)
	rocket.collision_layer = 0
	rocket.collision_mask = 0
	rocket.rotation_degrees = Vector3(0.0, 18.0, 0.0)
	rocket.position = Vector3(0.0, rocket_base_y, 0.0)
	# Keep High look. Balanced only for Low/Balanced tiers.
	Visuals.apply_tier(rocket, _tier if _tier < 2 else Visuals.TIER_HIGH)

func _apply_look() -> void:
	# Round 38: the agency high bay is lit by its own cool work lights. Hide
	# the outdoor sun, cut ambient and fog, and turn glow off there so the
	# walls do not wash out and the sky does not bleed orange/pink through.
	if _env != null:
		_env.ambient_light_energy = (0.26 if _tier == 2 else 0.34) if agency_mode else (0.38 if _tier == 2 else 0.46)
		_env.glow_enabled = (_tier == 2) and not agency_mode
		_env.fog_density = 0.00035 if agency_mode else 0.0010
		_env.fog_light_color = Color("52657A") if agency_mode else Color("7F93AB")
	if _sun != null:
		_sun.visible = not agency_mode

func _wake_draw() -> void:
	if not _built:
		return
	var vp := get_viewport() as SubViewport
	if vp != null and vp.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func update_design(design) -> void:
	stage_height = maxf(30.0, design.stack_height_m() if design != null and design.has_method("stack_height_m") else stage_height)
	_build_rocket(design)
	if agency_mode and agency_set != null and is_instance_valid(agency_set) and absf(stage_height - float(agency_set.stage_h)) > 8.0:
		agency_set.build_for(self, int(agency_set.tier))
	_frame_camera()
	_reposition_attachments()
	_wake_draw()

func set_agency_mode(on: bool) -> void:
	agency_mode = on
	if tower != null and is_instance_valid(tower):
		tower.visible = not on
	if not on:
		agency_set = null
	_apply_look()
	_wake_draw()

func set_agency_set(set_node) -> void:
	agency_set = set_node

## The normal editor framing, independent of temporary orbit offsets.
func base_camera_pose() -> Dictionary:
	var H := stage_height
	return {"position": Vector3(H * 0.15, H * 0.55, H * 1.8), "target": Vector3(-H * 0.06, H * 0.45, 0.0)}

func set_camera_pose(pos: Vector3, target: Vector3) -> void:
	if camera == null:
		return
	camera.position = pos
	if pos.distance_to(target) > 0.01:
		camera.look_at(target, Vector3.UP)
	_wake_draw()

func _reposition_attachments() -> void:
	# Rings stay anchored to coaxial attachment points at current rocket height.
	for raw in ring_nodes:
		var entry: Dictionary = raw
		var node := entry.get("node") as Node3D
		if node != null and is_instance_valid(node):
			node.position = slot_world_pos(str(entry.get("slot", "")))

func design_height() -> float:
	return stage_height

func rocket_diameter() -> float:
	return 9.0

func _part_length(category: String, id: String, fallback: float) -> float:
	var p := Catalog.get_part(category, id)
	if p.is_empty():
		p = Catalog.get_part(category, Catalog.get_default_id(category))
	return float(p.get("length_m", fallback))

## Coaxial slot positions in world space (y up). The rocket mesh is built to
## these same RocketDesign heights.
func slot_world_pos(slot: String) -> Vector3:
	var be := 2.0
	var bt_id := "standard_850"
	var se_id := "vector_3"
	var st_id := "standard_300"
	if rocket != null and is_instance_valid(rocket):
		bt_id = str(rocket.get("design_booster_tank_id")) if rocket.get("design_booster_tank_id") != null else bt_id
		se_id = str(rocket.get("design_ship_engine_id")) if rocket.get("design_ship_engine_id") != null else se_id
		st_id = str(rocket.get("design_ship_tank_id")) if rocket.get("design_ship_tank_id") != null else st_id
	var bt := _part_length("booster_tank", bt_id, 68.0)
	var se := _part_length("ship_engine", se_id, 2.0)
	var st := _part_length("ship_tank", st_id, 30.0)
	var bh := be + bt
	var total := bh + se + st + 18.0
	var scale_h := stage_height / maxf(1.0, total)
	var y0 := rocket_base_y
	match slot:
		"booster_engine":
			return Vector3(0, y0 + be * 0.35 * scale_h, 0)
		"booster_tank":
			return Vector3(0, y0 + (be + bt) * scale_h, 0)
		"ship_engine":
			return Vector3(0, y0 + (bh + se * 0.35) * scale_h, 0)
		"ship_tank":
			return Vector3(0, y0 + (bh + se + st) * scale_h, 0)
		"nose":
			return Vector3(0, y0 + (bh + se + st + 9.0) * scale_h, 0)
		"fins":
			return Vector3(0, y0 + (be + bt * 0.85) * scale_h, 0)
	return Vector3(0, y0 + total * 0.5 * scale_h, 0)

func slot_screen_positions() -> Dictionary:
	var out := {}
	var sz := Vector2(1280, 720)
	if get_viewport() != null:
		sz = Vector2(get_viewport().get_visible_rect().size)
	for slot in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]:
		if camera != null:
			out[slot] = camera.unproject_position(slot_world_pos(slot)) / sz
	return out

func _build_ghost() -> void:
	ghost = Node3D.new()
	ghost.name = "DragGhost"
	add_child(ghost)
	ghost.visible = false
	ghost_mesh = MeshInstance3D.new()
	ghost_mesh.name = "GhostMesh"
	ghost_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.add_child(ghost_mesh)
	ghost_outline = MeshInstance3D.new()
	ghost_outline.name = "GhostOutline"
	ghost_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.add_child(ghost_outline)
	ghost_mat = StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(0.91, 0.93, 0.95, 0.45)
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline_mat = StandardMaterial3D.new()
	outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outline_mat.albedo_color = Color("3BE07A")
	outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	outline_mat.grow = true
	outline_mat.grow_amount = 0.18
	ghost_outline.material_override = outline_mat
	ghost_outline.visible = false

func _build_attach_rings() -> void:
	for slot in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]:
		var r := MeshInstance3D.new()
		r.name = "AttachRing_" + slot
		var ring := TorusMesh.new()
		ring.inner_radius = 0.6
		ring.outer_radius = 0.82
		ring.rings = 20
		ring.ring_segments = 8
		r.mesh = ring
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color("E8ECF2")
		rm.no_depth_test = true
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color.a = 0.7
		r.material_override = rm
		r.rotation_degrees = Vector3(90, 0, 0)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(r)
		r.position = slot_world_pos(slot)
		ring_nodes.append({"slot": slot, "node": r, "material": rm})
	set_attach_rings_visible(false)

func set_attach_rings_visible(on: bool) -> void:
	# Ring pulse only runs while a drag is active; idle hangar does no per-frame
	# ring work. Round 47 uses _process only for rings or an active drift.
	_rings_visible = on
	set_process(on or _drift_active)
	for raw in ring_nodes:
		var node := (raw as Dictionary).get("node") as Node3D
		if node != null:
			node.visible = on
			if not on:
				node.scale = Vector3.ONE
	_wake_draw()

func highlight_attach_ring(slot: String) -> void:
	for raw in ring_nodes:
		var e: Dictionary = raw
		var node := e.get("node") as Node3D
		if node == null:
			continue
		var active := str(e.get("slot", "")) == slot
		var rm := e.get("material") as StandardMaterial3D
		if rm != null:
			rm.albedo_color = Color("3BE07A") if active else Color("E8ECF2")
			rm.albedo_color.a = 1.0 if active else 0.7
		if active:
			node.scale = Vector3.ONE * 1.35

func set_ghost(family: String, part_id: String, on: bool, state: String = "free") -> void:
	_ghost_family = family
	_ghost_part_id = part_id
	if ghost == null:
		return
	ghost.visible = on
	if not on:
		return
	# One real procedural mesh sized from the catalog; outline on valid snap.
	var category := str((Model.FAMILIES.get(family, {}) as Dictionary).get("category", ""))
	var part := Catalog.get_part(category, part_id)
	var is_engine := category.ends_with("engine")
	var m: PrimitiveMesh
	if is_engine:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.9
		cm.bottom_radius = 1.35
		cm.height = 2.6
		cm.radial_segments = 24
		m = cm
	else:
		var cm2 := CylinderMesh.new()
		var r := minf(4.5, maxf(2.4, float(part.get("radius_m", 4.5))))
		cm2.top_radius = r
		cm2.bottom_radius = r
		cm2.height = 10.0 if not category.ends_with("tank") else 16.0
		cm2.radial_segments = 28
		m = cm2
	ghost_mesh.mesh = m
	ghost_outline.mesh = m
	ghost_mesh.material_override = ghost_mat
	var valid := state == "valid"
	outline_mat.albedo_color = Color("3BE07A")
	outline_mat.albedo_color.a = 1.0 if valid else (0.45 if state == "invalid" else 0.0)
	ghost_outline.visible = valid or state == "invalid"
	ghost_mat.albedo_color = Color(0.91, 0.93, 0.95, 0.8 if state == "free" else (0.45 if state == "invalid" else 1.0))
	ghost.scale = Vector3.ONE * (stage_height / 100.0)

func move_ghost(ndc: Vector2) -> Vector3:
	if camera == null:
		return Vector3.ZERO
	var origin := camera.project_ray_origin(Vector2(ndc.x * 1280.0, ndc.y * 720.0))
	var dir := camera.project_ray_normal(Vector2(ndc.x * 1280.0, ndc.y * 720.0))
	var p := Model.ray_plane_point(origin, dir, 0.0)
	if ghost != null:
		ghost.position = p
	return p

func _process(delta: float) -> void:
	if camera == null:
		return
	if _rings_visible:
		for raw in ring_nodes:
			var e: Dictionary = raw
			var node := e.get("node") as Node3D
			if node != null and node.visible:
				node.scale = Vector3.ONE * (1.1 + 0.12 * sin(Time.get_ticks_msec() * 0.00628))
	if _drift_active:
		advance_drift(delta)
	if not _rings_visible and not _drift_active:
		set_process(false)
