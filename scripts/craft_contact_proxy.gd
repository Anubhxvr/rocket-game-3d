class_name CraftContactProxy
extends Node
## Round 41 target contact component. It owns no drawn body and no fixed box.
## The target's real stack is the drawn body and the contact body. This
## component builds its shapes once and keeps its pose locked to the active
## craft frame while the 250 m gate holds.

const TARGET_RANGE_M := 250.0
const ContactBody = preload("res://scripts/craft_contact_body.gd")

var active_body: Node3D = null
var target_body: RigidBody3D = null
var target_craft_id: String = ""
var local_offset: Vector3 = Vector3.ZERO
var local_basis: Basis = Basis.IDENTITY
var has_engines: bool = false
var has_aero: bool = false
var has_flight_controller: bool = false
var proxy_active: bool = false
var build_count: int = 0
var shape_count: int = 0


static func within_range(active_pos: Vector3, target_pos: Vector3, distance_m: float = TARGET_RANGE_M) -> bool:
	return active_pos.distance_to(target_pos) <= distance_m


## Build the real contact body once. Call again only for a new encounter.
func attach_target(active: Node3D, target: RigidBody3D, craft_id: String, offset: Vector3 = Vector3.ZERO, basis: Basis = Basis.IDENTITY) -> bool:
	if active == null or not is_instance_valid(active):
		return false
	if target == null or not is_instance_valid(target):
		return false
	active_body = active
	target_body = target
	target_craft_id = craft_id
	local_offset = offset
	local_basis = basis
	# Keep the body out of physics until its first real pose is set.
	target.collision_layer = 0
	target.collision_mask = 0
	var built: Array = ContactBody.apply_to(target)
	shape_count = built.size()
	if shape_count == 0:
		active_body = null
		target_body = null
		return false
	build_count += 1
	proxy_active = true
	# A passive target is static, not a simulated rigid body. It still moves
	# with its active parent and collides with the live craft.
	target.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	# A passive target needs no visual scripts, particles or idle callbacks.
	# Keep it drawn, but stop every per-frame callback on the target tree.
	target.process_mode = Node.PROCESS_MODE_DISABLED
	# Make the drawn target a child of the active frame. Scene-tree transform
	# propagation then moves the body and every section collider together with
	# no per-frame script work and no second pose to drift.
	if target.get_parent() != active:
		target.reparent(active, false)
	_sync_transform()
	target.collision_layer = 1
	target.collision_mask = 1
	return true


## Compatibility name for callers that only attach the pose component.
func attach_to(active: Node3D, craft_id: String, offset: Vector3 = Vector3.ZERO) -> bool:
	if target_body == null or not is_instance_valid(target_body):
		return false
	return attach_target(active, target_body, craft_id, offset)


func detach_proxy() -> void:
	if target_body != null and is_instance_valid(target_body):
		target_body.collision_layer = 0
		target_body.collision_mask = 0
	active_body = null
	target_body = null
	target_craft_id = ""
	proxy_active = false


func _sync_transform() -> void:
	if active_body == null or not is_instance_valid(active_body):
		return
	if target_body == null or not is_instance_valid(target_body):
		return
	# Local pose only. No per-physics-frame write and no allocation.
	target_body.transform = Transform3D(local_basis, local_offset)
