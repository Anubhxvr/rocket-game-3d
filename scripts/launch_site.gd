class_name LaunchSite
extends Node3D

@onready var umbilical_arm: Node3D = $Tower/UmbilicalArm
@onready var hold_clamps: Node3D = $Mount/HoldClamps
@onready var deluge_particles: CPUParticles3D = $Mount/DelugeSteam

var deluge_timer := 0.0
var smoke_time := 0.0
var smoke_material: ShaderMaterial
var countdown_display: Label3D

func set_countdown(text: String) -> void:
	if countdown_display: countdown_display.text = text

var is_arm_retracted: bool = false
var arm_rotation_angle: float = 0.0

func _process(delta: float) -> void:
	if has_node("IgnitionSmoke") and get_node("IgnitionSmoke").visible:
		smoke_time += delta
		smoke_material.set_shader_parameter("smoke_time", smoke_time)
		if smoke_time >= 22.0: get_node("IgnitionSmoke").hide()
	if deluge_timer > 0.0:
		deluge_timer -= delta
		if deluge_timer <= 0.0:
			deluge_particles.emitting = false
	if is_arm_retracted and umbilical_arm:
		arm_rotation_angle = move_toward(arm_rotation_angle, -deg_to_rad(75.0), delta * 1.2)
		umbilical_arm.rotation.y = arm_rotation_angle

func trigger_ignition_deluge() -> void:
	is_arm_retracted = true
	if deluge_particles:
		deluge_particles.emitting = true
		if not get_node("IgnitionSmoke").visible:
			smoke_time = 0.0
			get_node("IgnitionSmoke").show()

func trigger_liftoff() -> void:
	is_arm_retracted = true
	deluge_timer = 12.0
	if hold_clamps:
		# Lower or open clamps visually
		hold_clamps.position.y = -1.5

func reset_launch_site() -> void:
	deluge_timer = 0.0
	set_countdown("PAD READY")
	if has_node("IgnitionSmoke"): get_node("IgnitionSmoke").hide()
	is_arm_retracted = false
	arm_rotation_angle = 0.0
	if umbilical_arm:
		umbilical_arm.rotation.y = 0.0
	if hold_clamps:
		hold_clamps.position.y = 2.5
	if deluge_particles:
		deluge_particles.emitting = false

func _ready() -> void:
	countdown_display = Label3D.new()
	countdown_display.name = "PadCountdown"
	countdown_display.position = Vector3(-19, 22, 9)
	countdown_display.font_size = 96
	countdown_display.pixel_size = 0.075
	countdown_display.modulate = Color(0.45, 1.0, 0.9)
	countdown_display.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	countdown_display.no_depth_test = false
	countdown_display.text = "PAD READY"
	add_child(countdown_display)
	var smoke := MultiMeshInstance3D.new()
	smoke.name = "IgnitionSmoke"
	smoke.position = Vector3(0,5,0)
	smoke.multimesh = MultiMesh.new()
	smoke.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	smoke.multimesh.mesh = QuadMesh.new()
	smoke.multimesh.instance_count = 96
	for i in 96: smoke.multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	smoke.custom_aabb = AABB(Vector3(-200,-10,-200),Vector3(600,250,400))
	smoke_material = ShaderMaterial.new()
	smoke_material.shader = preload("res://assets/launch_smoke.gdshader")
	smoke.material_override = smoke_material
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.visible = false
	add_child(smoke)
	deluge_particles.mesh = preload("res://scripts/vehicle_visuals.gd").particle_mesh(Color(0.72,0.78,0.8))
