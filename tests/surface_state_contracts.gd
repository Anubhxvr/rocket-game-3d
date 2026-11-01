extends SceneTree
const Save = preload("res://scripts/campaign_save.gd")
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void:
	for file in ["surface-isru-world","mars-departure-world","earth-landing-world"]:
		var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/%s.json" % file))
		var vehicles := {}
		for vehicle in world.vehicles: vehicles[vehicle.id] = vehicle
		check(Save.validate(world.campaign,vehicles),file+" valid snapshot rejected")
		var bad: Dictionary = world.campaign.duplicate(true)
		bad.surfaces[0].cargo.battery = -1
		check(not Save.validate(bad,vehicles),"Negative rover battery accepted")
		bad = world.campaign.duplicate(true); bad.surfaces[0].plant.propellant += 1
		check(not Save.validate(bad,vehicles),"Unbalanced produced fuel accepted")
		if bad.surfaces.size() > 1:
			bad = world.campaign.duplicate(true)
			bad.surfaces[1].site_id = bad.surfaces[0].get("site_id",bad.surfaces[0].id)
			check(not Save.validate(bad,vehicles),"Duplicate outpost identity accepted")
	var terrain := LandingTerrain.new()
	check(terrain.scan(Vector3(100000,0,100000)).is_empty(),"Out-of-sector terrain site accepted")
	var site := terrain.scan(Vector3.ZERO)
	check(not site.is_empty() and site.slope <= 5 and site.variation <= 0.55,"Usable planar slope rejected")
	terrain.free()
	var body := FlightController.new(); body.central_body = "Mars"
	body.surface_temperature = 1500; body.char_fraction = 0.8
	body.cool_in_vacuum(300*86400)
	check(body.surface_temperature >= 290 and body.surface_temperature < 400 and body.char_fraction == 0.8,"Long coast thermal state unstable/lost char")
	body.altitude_asl = 180000; body.total_speed = 3400; body.vertical_speed = -1
	body._update_thermal(16666)
	check(body.surface_temperature > 280 and body.surface_temperature < 400,"Warped thin atmosphere caused a thermal blowup")
	body.free()
	print("SURFACE STATE CONTRACTS ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
