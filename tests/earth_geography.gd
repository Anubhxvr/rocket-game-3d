extends SceneTree
func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/earth-return-flight.json"))
	var ship := OrbitalCraft.new(); ship.center = "Earth"; ship.dry_mass = 81000; ship.fuel = data.fuel
	ship.state = preload("res://scripts/campaign_save.gd").state_from(data.state)
	var start := Time.get_ticks_msec()
	var wait := EarthLandingPlanner.find_wait(ship)
	var exact: OrbitalState
	if wait >= 0:
		OrbitalMechanics.coast(ship.state,wait,OrbitalMechanics.EARTH_MU)
		exact = EarthLandingPlanner.forecast(ship)
	var ok := exact != null and EarthLandingPlanner.safe_land(Vector3(exact.x,exact.y,exact.z),exact.epoch)
	print("EARTH GEOGRAPHY ","PASS" if ok else "FAIL"," wait=",wait," wall_ms=",Time.get_ticks_msec()-start)
	quit(0 if ok else 1)
