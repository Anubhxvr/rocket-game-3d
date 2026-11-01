class_name OrbitalCraft
extends RefCounted
var id := 0
var name := "Starship"
var state: OrbitalState
var center := "Earth"
var navigation: Dictionary = {}
var navigation_direction := Vector3.ZERO
var navigation_throttle := 0.0
var orientation := Quaternion.IDENTITY
var angular_velocity := Vector3.ZERO
var fuel := 500000.0
var max_fuel := 500000.0
var dry_mass := 100000.0
var max_thrust := 13000000.0
var isp := 375.0
var engines: Array[bool] = [true,true,true,true,true,true]
var throttle_target := 0.0
var throttle := 0.0
var rotation_input := Vector3.ZERO
var translation_input := Vector3.ZERO
var autopilot := false
var hatch_target := false
var hatch := 0.0
var docked_to := 0
var docking_approach := false
var target_id := 0
var rcs_activity := 0.0
var status := "FLYING"
var maneuver: Dictionary = {}

func mass() -> float: return dry_mass + fuel
func thrust() -> float: return max_thrust * engines.count(true) / maxf(1,engines.size())
func port_position() -> Vector3: return Basis(orientation) * Vector3(0,0,4.5)
