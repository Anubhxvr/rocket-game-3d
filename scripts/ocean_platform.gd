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

func reset_recovery() -> void:
	contact_vehicle = null
	stable_contact_time = 0.0
	final_landing_result = LandingResult.NONE
	final_landing_details = {}

func get_deck_target_position() -> Vector3:
	return global_position + Vector3(0, deck_height_asl, 0)
