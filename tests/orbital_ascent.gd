extends SceneTree
func _initialize() -> void:
	var run = preload("res://scripts/orbital_ascent.gd").new()
	var dt := 0.25 if OS.get_cmdline_user_args().has("--coarse") else 1.0/60
	var samples: Array = []
	while run.elapsed < 1200 and run.phase not in ["ORBIT","FUEL EXHAUSTED","IMPACT"]:
		run.tick(dt)
		if int(run.elapsed/dt) % int(20/dt) == 0:
			samples.append({"t":run.elapsed,"h":run.state.radius()-6371000,"vr":run.state.radial_speed(),"v":run.state.speed(),"fuel":run.ship_fuel,"phase":run.phase})
	var elements: Dictionary = preload("res://scripts/orbital_mechanics.gd").elements(run.state,3.986004418e14)
	var report := {"phase":run.phase,"time":run.elapsed,"altitude":run.state.radius()-6371000,"fuel":run.ship_fuel,"peak_q":run.peak_q,"separation_time":run.separation_time,"separation_momentum_error":run.separation_momentum_error,"elements":elements,"samples":samples}
	FileAccess.open("res://docs/validation/orbital-ascent.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	var success: bool = run.phase == "ORBIT" and run.separation_momentum_error < 0.01 and run.ship_fuel >= run.reserve
	print("ORBITAL ASCENT ","PASS" if success else "FAIL"," phase=",run.phase," t=",run.elapsed," h=",report.altitude," fuel=",run.ship_fuel," peri=",elements.periapsis-6371000," apo=",elements.apoapsis-6371000)
	quit(0 if success else 1)
