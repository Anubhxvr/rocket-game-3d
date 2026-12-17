class_name LaunchSite
extends Node3D
## Launch pad controller: tower arm, hold clamps, pad steam + exhaust dust emitters.
## Low/Balanced web tiers use the two CPUParticles3D emitters in the scene; High and
## Mobile tiers use two lazily created GPUParticles3D emitters with the same look.

@onready var umbilical_arm: Node3D = $Tower/UmbilicalArm
@onready var hold_clamps: Node3D = $Mount/HoldClamps
@onready var deluge_particles: CPUParticles3D = $Mount/DelugeSteam
@onready var dust_particles: CPUParticles3D = $Mount/ExhaustDust

var using_gpu_particles: bool = false
var deluge_timer := 0.0
var is_arm_retracted: bool = false
var arm_rotation_angle: float = 0.0
var _beacon_mat: StandardMaterial3D = null
var _beacon_phase := 0.0
var _gpu_built := false
var _gpu_deluge: GPUParticles3D = null
var _gpu_dust: GPUParticles3D = null
# Round 6 pad effects: LOX mist (3 streams), ground fan, 20 s frost.
var _lox_mist_streams: Array = []
var _ground_fan: CPUParticles3D = null
var _frost: MeshInstance3D = null
var _frost_mat: StandardMaterial3D = null
var frost_timer: float = 0.0
var lox_mist_active: bool = false
var ground_fan_active: bool = false

func _ready() -> void:
	if deluge_particles:
		deluge_particles.mesh = preload("res://scripts/vehicle_visuals.gd").particle_mesh(Color(0.86, 0.90, 0.94))
	if dust_particles:
		dust_particles.mesh = preload("res://scripts/vehicle_visuals.gd").particle_mesh(Color(0.70, 0.62, 0.52))
	# Tower obstruction beacon: an emissive mesh only (no dynamic light cost).
	var tower := get_node_or_null("Tower") as Node3D
	if tower and _beacon_mat == null:
		_beacon_mat = StandardMaterial3D.new()
		_beacon_mat.albedo_color = Color(1.0, 0.42, 0.20)
		_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beacon_mat.emission_enabled = true
		_beacon_mat.emission = Color(1.0, 0.42, 0.20)
		_beacon_mat.emission_energy_multiplier = 2.4
		var bulb := MeshInstance3D.new()
		bulb.name = "TowerBeacon"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.4, 1.4, 1.4)
		bulb.mesh = mesh
		bulb.material_override = _beacon_mat
		bulb.position = Vector3(0, 72, 0)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tower.add_child(bulb)
	_build_round6_pad_fx()

## Round 6: 3 LOX mist streams, ground fan and a 20 s frost decal.
func _build_round6_pad_fx() -> void:
	var mount := get_node_or_null("Mount")
	if mount == null:
		return
	var helper = preload("res://scripts/vehicle_visuals.gd")
	var mist_positions := [Vector3(-3.2, 4.2, 2.4), Vector3(3.2, 4.2, -2.4), Vector3(0.0, 4.6, 3.4)]
	for i in mist_positions.size():
		var p := CPUParticles3D.new()
		p.name = "LOXMistStream%d" % (i + 1)
		p.amount = 24
		p.lifetime = 3.4
		p.local_coords = false
		p.emitting = false
		p.visible = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.mesh = helper.particle_mesh(Color(0.86, 0.93, 1.0))
		p.position = mist_positions[i]
		p.direction = Vector3(0.0, -0.8, 0.35).normalized()
		p.spread = 24.0
		p.gravity = Vector3(0.0, -1.4, 0.0)
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 4.5
		p.scale_amount_min = 0.8
		p.scale_amount_max = 2.0
		p.color = Color(0.88, 0.94, 1.0, 0.55)
		mount.add_child(p)
		_lox_mist_streams.append(p)
	_ground_fan = CPUParticles3D.new()
	_ground_fan.name = "GroundFan"
	_ground_fan.amount = 48
	_ground_fan.lifetime = 2.6
	_ground_fan.local_coords = false
	_ground_fan.emitting = false
	_ground_fan.visible = false
	_ground_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_fan.mesh = helper.particle_mesh(Color(0.78, 0.74, 0.68))
	_ground_fan.position = Vector3(0.0, 0.8, 0.0)
	_ground_fan.direction = Vector3(0.0, 0.25, 1.0).normalized()
	_ground_fan.spread = 55.0
	_ground_fan.gravity = Vector3(0.0, 0.4, 0.0)
	_ground_fan.initial_velocity_min = 4.0
	_ground_fan.initial_velocity_max = 9.0
	_ground_fan.scale_amount_min = 1.0
	_ground_fan.scale_amount_max = 2.6
	_ground_fan.color = Color(0.74, 0.70, 0.64, 0.45)
	mount.add_child(_ground_fan)
	_frost = MeshInstance3D.new()
	_frost.name = "PadFrost"
	var quad := QuadMesh.new()
	quad.size = Vector2(18.0, 18.0)
	_frost.mesh = quad
	_frost_mat = StandardMaterial3D.new()
	_frost_mat.albedo_color = Color(0.86, 0.94, 1.0, 0.0)
	_frost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_frost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_frost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_frost.material_override = _frost_mat
	_frost.rotation.x = -PI * 0.5
	_frost.position = Vector3(0.0, 0.06, 0.0)
	_frost.visible = false
	_frost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mount.add_child(_frost)

func _process(delta: float) -> void:
	if deluge_timer > 0.0:
		deluge_timer -= delta
		if deluge_timer <= 0.0:
			_stop_all_emitters()
	if frost_timer > 0.0:
		frost_timer = maxf(0.0, frost_timer - delta)
		if _frost_mat != null:
			_frost_mat.albedo_color.a = 0.55 * clampf(frost_timer / 20.0, 0.0, 1.0)
		if _frost != null:
			_frost.visible = frost_timer > 0.0
	if is_arm_retracted and umbilical_arm:
		arm_rotation_angle = move_toward(arm_rotation_angle, -deg_to_rad(75.0), delta * 1.2)
		umbilical_arm.rotation.y = arm_rotation_angle
	if _beacon_mat:
		_beacon_phase += delta
		_beacon_mat.emission_energy_multiplier = 1.8 + 1.0 * sin(_beacon_phase * 2.2)

func trigger_ignition_deluge() -> void:
	is_arm_retracted = true
	_set_emitter("pad", true)
	_set_round6_pad_fx(true, false)

func trigger_liftoff() -> void:
	is_arm_retracted = true
	deluge_timer = 7.0
	_set_emitter("pad", true)
	_set_emitter("dust", true)
	_set_round6_pad_fx(true, true)
	frost_timer = 20.0
	if _frost != null:
		_frost.visible = true
	if _frost_mat != null:
		_frost_mat.albedo_color.a = 0.55
	if hold_clamps:
		hold_clamps.position.y = -1.5

func _set_round6_pad_fx(mist_on: bool, fan_on: bool) -> void:
	lox_mist_active = mist_on
	ground_fan_active = fan_on
	for p in _lox_mist_streams:
		if p is CPUParticles3D:
			(p as CPUParticles3D).emitting = mist_on
			(p as CPUParticles3D).visible = mist_on
	if _ground_fan != null:
		_ground_fan.emitting = fan_on
		_ground_fan.visible = fan_on

func get_lox_mist_streams() -> Array:
	return _lox_mist_streams

func get_ground_fan() -> CPUParticles3D:
	return _ground_fan

func get_frost() -> MeshInstance3D:
	return _frost

func reset_launch_site() -> void:
	is_arm_retracted = false
	arm_rotation_angle = 0.0
	deluge_timer = 0.0
	if umbilical_arm:
		umbilical_arm.rotation.y = 0.0
	if hold_clamps:
		hold_clamps.position.y = 2.5
	frost_timer = 0.0
	if _frost != null:
		_frost.visible = false
	if _frost_mat != null:
		_frost_mat.albedo_color.a = 0.0
	_set_round6_pad_fx(false, false)
	_stop_all_emitters()

## Stop pad deluge and exhaust dust immediately (mission conclusion paths).
func stop_emitters() -> void:
	deluge_timer = 0.0
	_stop_all_emitters()

## QualityTier calls this: true on High/Mobile (GPU particles), false on Low/Balanced (CPU).
func set_particle_backend(use_gpu: bool) -> void:
	using_gpu_particles = use_gpu
	if use_gpu:
		_ensure_gpu_emitters()
	_stop_all_emitters()
	if deluge_particles:
		deluge_particles.visible = not use_gpu
		deluge_particles.emitting = false
	if dust_particles:
		dust_particles.visible = not use_gpu
		dust_particles.emitting = false
	if _gpu_built:
		if _gpu_deluge:
			_gpu_deluge.visible = use_gpu
		if _gpu_dust:
			_gpu_dust.visible = use_gpu

func is_gpu_backend_active() -> bool:
	return using_gpu_particles and _gpu_built

func get_active_emitters() -> Array:
	var out: Array = []
	if using_gpu_particles:
		if _gpu_deluge != null:
			out.append(_gpu_deluge)
		if _gpu_dust != null:
			out.append(_gpu_dust)
	else:
		if deluge_particles != null:
			out.append(deluge_particles)
		if dust_particles != null:
			out.append(dust_particles)
	return out

func get_pad_emitter() -> Node3D:
	if using_gpu_particles and _gpu_deluge != null:
		return _gpu_deluge
	return deluge_particles

func get_dust_emitter() -> Node3D:
	if using_gpu_particles and _gpu_dust != null:
		return _gpu_dust
	return dust_particles

func _set_emitter(kind: String, on: bool) -> void:
	if using_gpu_particles:
		_ensure_gpu_emitters()
		var node: Node3D = _gpu_deluge if kind == "pad" else _gpu_dust
		if node is GPUParticles3D:
			(node as GPUParticles3D).emitting = on
	elif kind == "pad":
		if deluge_particles:
			deluge_particles.emitting = on
	else:
		if dust_particles:
			dust_particles.emitting = on

func _stop_all_emitters() -> void:
	if deluge_particles:
		deluge_particles.emitting = false
	if dust_particles:
		dust_particles.emitting = false
	if _gpu_deluge:
		_gpu_deluge.emitting = false
	if _gpu_dust:
		_gpu_dust.emitting = false
	_set_round6_pad_fx(false, false)

func _ensure_gpu_emitters() -> void:
	if _gpu_built:
		return
	var mount := get_node_or_null("Mount")
	if mount == null:
		return
	var helper = preload("res://scripts/vehicle_visuals.gd")
	_gpu_deluge = _make_gpu_emitter("GpuPadSteam", helper.particle_mesh(Color(0.86, 0.90, 0.94)), 128, 3.6,
		Color(0.93, 0.95, 0.98, 0.62), Vector3(1, 0.75, 0), 65.0, 28.0, 58.0, 6.0, 17.0, 1.8)
	_gpu_dust = _make_gpu_emitter("GpuExhaustDust", helper.particle_mesh(Color(0.70, 0.62, 0.52)), 96, 5.4,
		Color(0.66, 0.60, 0.52, 0.56), Vector3(1, 0.35, 0.2), 62.0, 38.0, 76.0, 8.0, 22.0, 2.2)
	_gpu_deluge.position = Vector3(0, 1.0, 0)
	_gpu_dust.position = Vector3(0, 2.2, 0)
	mount.add_child(_gpu_deluge)
	mount.add_child(_gpu_dust)
	_gpu_built = true
	_gpu_deluge.visible = using_gpu_particles
	_gpu_dust.visible = using_gpu_particles

func _make_gpu_emitter(emitter_name: String, mesh: PrimitiveMesh, amount: int, lifetime: float, color: Color,
		direction: Vector3, spread: float, v_min: float, v_max: float, s_min: float, s_max: float, gravity_y: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = emitter_name
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 0.3
	p.randomness = 0.45
	p.local_coords = false
	p.emitting = false
	p.visible = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 3.0
	mat.direction = direction.normalized()
	mat.spread = spread
	mat.gravity = Vector3(0, gravity_y, 0)
	mat.initial_velocity_min = v_min
	mat.initial_velocity_max = v_max
	mat.scale_min = s_min
	mat.scale_max = s_max
	mat.color = color
	mat.damping_min = 1.2
	mat.damping_max = 2.6
	p.process_material = mat
	p.draw_pass_1 = mesh
	return p
