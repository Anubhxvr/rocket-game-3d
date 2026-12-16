class_name LaunchSite
extends Node3D

@onready var umbilical_arm: Node3D = $Tower/UmbilicalArm
@onready var hold_clamps: Node3D = $Mount/HoldClamps
@onready var deluge_particles: CPUParticles3D = $Mount/DelugeSteam

var deluge_timer := 0.0

var is_arm_retracted: bool = false
var arm_rotation_angle: float = 0.0
var _beacon_light: OmniLight3D = null
var _beacon_phase := 0.0

func _process(delta: float) -> void:
	if deluge_timer > 0.0:
		deluge_timer -= delta
		if deluge_timer <= 0.0 and deluge_particles: deluge_particles.emitting = false
	if is_arm_retracted and umbilical_arm:
		arm_rotation_angle = move_toward(arm_rotation_angle, -deg_to_rad(75.0), delta * 1.2)
		umbilical_arm.rotation.y = arm_rotation_angle
	if _beacon_light:
		_beacon_phase += delta
		_beacon_light.light_energy = 1.6 + 1.0 * sin(_beacon_phase * 2.2)

func trigger_ignition_deluge() -> void:
	is_arm_retracted = true
	if deluge_particles:
		deluge_particles.emitting = true

func trigger_liftoff() -> void:
	is_arm_retracted = true
	deluge_timer = 6.0
	if hold_clamps:
		# Lower or open clamps visually
		hold_clamps.position.y = -1.5

func reset_launch_site() -> void:
	is_arm_retracted = false
	arm_rotation_angle = 0.0
	deluge_timer = 0.0
	if umbilical_arm:
		umbilical_arm.rotation.y = 0.0
	if hold_clamps:
		hold_clamps.position.y = 2.5
	if deluge_particles:
		deluge_particles.emitting = false

func _ready() -> void:
	if deluge_particles:
		deluge_particles.mesh = preload("res://scripts/vehicle_visuals.gd").particle_mesh(Color(0.72,0.78,0.8))
	# Tower obstruction beacon; built once in _ready so node counts stay constant.
	var tower := get_node_or_null("Tower") as Node3D
	if tower and _beacon_light == null:
		_beacon_light = OmniLight3D.new()
		_beacon_light.name = "TowerBeacon"
		_beacon_light.light_color = Color(1.0, 0.28, 0.18)
		_beacon_light.light_energy = 2.2
		_beacon_light.omni_range = 70.0
		_beacon_light.position = Vector3(0, 72, 0)
		tower.add_child(_beacon_light)
		var bulb := MeshInstance3D.new()
		bulb.name = "TowerBeaconBulb"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.2, 1.2, 1.2)
		bulb.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.28, 0.18)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.28, 0.18)
		mat.emission_energy_multiplier = 2.0
		bulb.material_override = mat
		bulb.position = Vector3(0, 72, 0)
		tower.add_child(bulb)
