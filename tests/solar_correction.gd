extends SceneTree
func _initialize() -> void:
	var m := OrbitalSession.new()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/interplanetary-flight.json"))
	var s := OrbitalCraft.new(); s.center = "Sun"; s.navigation = data.navigation
	s.state = preload("res://scripts/campaign_save.gd").state_from(data.state)
	var target := m.navigator.state_at("Mars",s.navigation.arrival)
	var r1 := PackedFloat64Array([s.state.x,s.state.y,s.state.z]); var r2 := PackedFloat64Array([target.x,target.y,target.z])
	var duration: float = float(s.navigation.arrival)-s.state.epoch
	var n1 := s.state.radius(); var n2 := target.radius()
	var c := (r1[0]*r2[0]+r1[1]*r2[1]+r1[2]*r2[2])/(n1*n2)
	print("SHORT ",duration," cosine=",c," cross=",r1[0]*r2[1]-r1[1]*r2[0]," result=",OrbitalMechanics.lambert(r1,r2,duration,CelestialBodies.SUN_MU))
	print("VEL ",InterplanetaryGuidance._solar_velocity(s,m))
	quit()
