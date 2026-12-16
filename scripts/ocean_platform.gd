class_name OceanPlatform
extends StaticBody3D

const FlightControllerScript = preload("res://scripts/flight_controller.gd")

signal vehicle_touchdown(vehicle_name: String, result: String, details: Dictionary)

enum LandingResult {
	NONE,
	SAFE_TOUCHDOWN,
	HARD_LANDING,
	WRONG_PLATFORM,
	CRASH
}

@export var platform_id: String = "Platform A"
@export var assigned_vehicle_name: String = "Booster"
@export var deck_size: Vector2 = Vector2(80.0, 45.0) # Length (X), Width (Z)
@export var deck_height_asl: float = 2.0 # Top deck elevation above sea level

var contact_vehicle: Node3D = null
var stable_contact_time: float = 0.0
var final_landing_result: LandingResult = LandingResult.NONE
var final_landing_details: Dictionary = {}

@onready var landing_area: Area3D = $LandingArea
@onready var deck_mesh: MeshInstance3D = $DeckMesh
@onready var beacon_lights: Node3D = $Beacons
@onready var landing_ring: MeshInstance3D = $LandingRing

var _ring_mat: StandardMaterial3D = null
var _marker_mat: StandardMaterial3D = null
var _beacon_mat: StandardMaterial3D = null

func _ready() -> void:
	_build_deck_details()

func _build_deck_details() -> void:
	# Duplicate the ring material per platform so theming never leaks between decks.
	if landing_ring:
		var ring_src := landing_ring.get_surface_override_material(0) as StandardMaterial3D
		if ring_src == null:
			ring_src = landing_ring.material_override as StandardMaterial3D
		if ring_src != null:
			_ring_mat = ring_src.duplicate() as StandardMaterial3D
			landing_ring.set_surface_override_material(0, _ring_mat)
	_marker_mat = StandardMaterial3D.new()
	_marker_mat.albedo_color = Color(0.9, 0.96, 1.0)
	_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marker_mat.emission_enabled = true
	_marker_mat.emission = Color(0.9, 0.96, 1.0)
	_marker_mat.emission_energy_multiplier = 1.6
	# Built once; markers and stripes are merged into one mesh per material.
	var marker_tool := SurfaceTool.new()
	marker_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var marker_mesh := BoxMesh.new()
	marker_mesh.size = Vector3(1.4, 0.25, 1.4)
	for corner in [Vector3(-36.5, 2.22, -18.5), Vector3(36.5, 2.22, -18.5), Vector3(-36.5, 2.22, 18.5), Vector3(36.5, 2.22, 18.5)]:
		marker_tool.append_from(marker_mesh, 0, Transform3D(Basis.IDENTITY, corner))
	var marker_node := MeshInstance3D.new()
	marker_node.name = "DeckMarkers"
	marker_node.mesh = marker_tool.commit()
	marker_node.material_override = _marker_mat
	marker_node.visibility_range_end = 4000.0
	marker_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker_node)
	var hazard := StandardMaterial3D.new()
	hazard.albedo_color = Color(0.85, 0.62, 0.16)
	hazard.roughness = 0.6
	var stripe_tool := SurfaceTool.new()
	stripe_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(1.6, 0.08, 38.0)
	for side in [-1.0, 1.0]:
		stripe_tool.append_from(stripe_mesh, 0, Transform3D(Basis.IDENTITY, Vector3(side * 37.6, 2.14, 0.0)))
	var stripe_node := MeshInstance3D.new()
	stripe_node.name = "DeckStripes"
	stripe_node.mesh = stripe_tool.commit()
	stripe_node.material_override = hazard
	stripe_node.visibility_range_end = 4000.0
	stripe_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stripe_node)
	# Emissive beacon markers (no OmniLight3D cost).
	if beacon_lights:
		_beacon_mat = StandardMaterial3D.new()
		_beacon_mat.albedo_color = Color(0.2, 1.0, 0.3)
		_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beacon_mat.emission_enabled = true
		_beacon_mat.emission = Color(0.2, 1.0, 0.3)
		_beacon_mat.emission_energy_multiplier = 2.0
		for child in beacon_lights.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).material_override = _beacon_mat
				(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Called by PlanetTheme. classic=true restores the original Earth look.
func apply_theme(accent: Color, _ground_color: Color, classic: bool = false) -> void:
	if _ring_mat:
		_ring_mat.albedo_color = Color(0.95, 0.75, 0.1) if classic else accent.lerp(Color(0.95, 0.8, 0.25), 0.25)
	if _marker_mat:
		var light_color := Color(0.9, 0.96, 1.0) if classic else accent.lerp(Color.WHITE, 0.45)
		_marker_mat.albedo_color = light_color
		_marker_mat.emission = light_color
	if beacon_lights:
		var beacon_color := Color(0.2, 1.0, 0.3) if classic else accent.lerp(Color(0.3, 1.0, 0.4), 0.35)
		if _beacon_mat:
			_beacon_mat.albedo_color = beacon_color
			_beacon_mat.emission = beacon_color
		for child in beacon_lights.get_children():
			if child is OmniLight3D:
				(child as OmniLight3D).light_color = beacon_color

func reset_recovery() -> void:
	contact_vehicle = null
	stable_contact_time = 0.0
	final_landing_result = LandingResult.NONE
	final_landing_details = {}

func get_deck_target_position() -> Vector3:
	return global_position + Vector3(0, deck_height_asl, 0)
