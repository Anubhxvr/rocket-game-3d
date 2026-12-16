class_name LaunchSite
extends Node3D

@onready var umbilical_arm: Node3D = $Tower/UmbilicalArm
@onready var hold_clamps: Node3D = $Mount/HoldClamps
@onready var deluge_particles: CPUParticles3D = $Mount/DelugeSteam

var deluge_timer := 0.0

var is_arm_retracted: bool = false
var arm_rotation_angle: float = 0.0

func _process(delta: float) -> void:
	if deluge_timer > 0.0:
		deluge_timer -= delta
		if deluge_timer <= 0.0 and deluge_particles: deluge_particles.emitting = false
	if is_arm_retracted and umbilical_arm:
		arm_rotation_angle = move_toward(arm_rotation_angle, -deg_to_rad(75.0), delta * 1.2)
		umbilical_arm.rotation.y = arm_rotation_angle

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
