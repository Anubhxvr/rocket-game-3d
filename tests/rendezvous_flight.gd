extends SceneTree
func _initialize() -> void:
	var model = preload("res://scripts/orbital_session.gd").new()
	model.seed_earth_orbit()
	if OS.get_cmdline_user_args().has("--second"):
		model.selected_id = 2
		model.target_id = 1
	var a: OrbitalCraft = model.active()
	var b: OrbitalCraft = model.target()
	a.target_id = b.id
	a.fuel = 168000; a.max_fuel = 1200000; a.max_thrust = 15000000
	b.fuel = 168000; b.max_fuel = 1200000
	var phase := -0.5 if OS.get_cmdline_user_args().has("--ahead") else 0.5
	var r := b.state.radius()
	b.state = OrbitalState.new([r*cos(phase),r*sin(phase),0],[-sqrt(model.mu/r)*sin(phase),sqrt(model.mu/r)*cos(phase),0])
	a.state = OrbitalState.new([r,0,0],[0,sqrt(model.mu/r),0])
	a.autopilot = true
	var phases: Array = []
	for i in 600000:
		if RendezvousGuidance.can_warp(a,model.epoch): model.set_warp(1000)
		model.tick(1.0/60)
		var current: String = a.maneuver.get("phase","PROXIMITY")
		if phases.is_empty() or phases[-1].phase != current:
			phases.append({"phase":current,"epoch":model.epoch,"fuel":a.fuel,"relative":model.relative_metrics()})
		if not model.link.is_empty() or not a.autopilot: break
	var success: bool = not model.link.is_empty() and a.fuel >= 100000
	FileAccess.open("res://docs/validation/rendezvous-flight.json",FileAccess.WRITE).store_string(JSON.stringify({"success":success,"message":model.message,"phases":phases,"epoch":model.epoch,"fuel":a.fuel,"relative":model.relative_metrics()},"  "))
	print("RENDEZVOUS FLIGHT ","PASS" if success else "FAIL"," t=",model.epoch," fuel=",a.fuel," ",model.message)
	quit(0 if success else 1)
