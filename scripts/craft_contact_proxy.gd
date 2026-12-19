class_name CraftContactProxy
extends RigidBody3D
## Round 24 passive target contact body. A non-active craft within 250 m gets
## this collider. It follows the active craft frame and has no engines, thrust
## or aerodynamic model.

const TARGET_RANGE_M := 250.0

var active_body: Node3D = null
var target_craft_id: String = ""
var local_offset: Vector3 = Vector3.ZERO
var has_engines: bool = false
var has_aero: bool = false
var has_flight_controller: bool = false
var proxy_active: bool = false


func _init() -> void:
	collision_layer = 1
	collision_mask = 1
	gravity_scale = 0.0
	linear_damp = 0.0
	angular_damp = 0.0
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	can_sleep = false


func _ready() -> void:
	_ensure_collider()


func _ensure_collider() -> void:
	if get_node_or_null("ProxyShape") != null:
		return
	var shape := CollisionShape3D.new()
	shape.name = "ProxyShape"
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 20.0, 8.0)
	shape.shape = box
	add_child(shape)


static func within_range(active_pos: Vector3, target_pos: Vector3, distance_m: float = TARGET_RANGE_M) -> bool:
	return active_pos.distance_to(target_pos) <= distance_m


func attach_to(active: Node3D, craft_id: String, offset: Vector3 = Vector3.ZERO) -> bool:
	if active == null or not is_instance_valid(active):
		return false
	active_body = active
	target_craft_id = craft_id
	local_offset = offset
	proxy_active = true
	visible = true
	_ensure_collider()
	_sync_transform()
	return true


func detach_proxy() -> void:
	active_body = null
	target_craft_id = ""
	proxy_active = false
	visible = false


func _sync_transform() -> void:
	if active_body == null or not is_instance_valid(active_body):
		return
	global_transform = active_body.global_transform * Transform3D(Basis.IDENTITY, local_offset)


func _physics_process(_delta: float) -> void:
	if proxy_active:
		_sync_transform()
