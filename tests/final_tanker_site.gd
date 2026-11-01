extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message); push_error(message)
func _initialize() -> void:
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/final-tanker-site-failure.json"))
	for record in world.campaign.session.craft:
		if record.id != 45: continue
		var state := preload("res://scripts/campaign_save.gd").state_from(record.state)
		var frame := SurfaceFrame.new()
		frame.latitude = asin(state.z/state.radius())
		frame.longitude = atan2(state.y,state.x)-frame.rotation_rate*state.epoch
		var terrain := LandingTerrain.new(); terrain.world_body = "Earth"; terrain.surface_frame = frame; terrain.scan_epoch = state.epoch
		var p := frame.position_at(state,state.epoch); var v := frame.velocity_at(state,state.epoch)
		var center := Vector3(p.x+v.x*maxf(1,p.y/maxf(1,-v.y)),0,p.z+v.z*maxf(1,p.y/maxf(1,-v.y)))
		var selected := terrain.scan(center)
		print("SITE / land=",EarthLandingPlanner.land_at(Vector3(state.x,state.y,state.z),state.epoch)," position=",p," v=",v," center=",center," site=",selected)
		check(terrain._scan_grid(center,1500,64).is_empty(),"Regression fixture no longer exercises missed coarse-grid site")
		check(not selected.is_empty(),"Refined survey missed the genuine safe patch")
		if not selected.is_empty():
			check(selected.slope <= 5 and selected.variation <= 0.55 and selected.clearance_radius == 25,"Survey relaxed physical safety limits")
			check(Vector2(selected.position.x-center.x,selected.position.z-center.z).length() <= 1500,"Survey selected an unreachable patch")
		check(terrain.scan(Vector3(50000,0,50000)).is_empty(),"Survey selected terrain outside the collision mesh")
		frame.latitude = 0; frame.longitude = deg_to_rad(-150)-frame.rotation_rate*state.epoch
		check(terrain.scan(center).is_empty(),"Refined survey selected locally green terrain over the Pacific")
		terrain.free()
	print("FINAL TANKER SITE ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
