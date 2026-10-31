extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void:
	var nav = preload("res://scripts/solar_navigator.gd").new()
	nav.epoch_jd = 2451545
	var atlas = preload("res://scripts/planet_ephemeris.gd")
	for name in ["Earth","Mars","Jupiter"]:
		var state: OrbitalState = nav.state_at(name,0)
		var display: Vector3 = atlas.position_au(nav.records[name],2451545)
		check(absf(state.x/nav.AU-display.x) < 1e-6 and absf(state.y/nav.AU+display.z) < 1e-6 and absf(state.z/nav.AU-display.y) < 1e-6,"JPL frame/position mismatch")
		var before: OrbitalState = nav.state_at(name,-300)
		var after: OrbitalState = nav.state_at(name,300)
		check(absf((after.x-before.x)/600-state.vx) < 0.05 and absf((after.y-before.y)/600-state.vy) < 0.05 and absf((after.z-before.z)/600-state.vz) < 0.05,"Planet velocity derivative mismatch")
	nav.epoch_jd = 2461345
	var plan: Dictionary = nav.find_mars_window(0,6571000,100000,100000,375)
	check(not plan.is_empty(),"No Mars transfer found")
	if not plan.is_empty():
		check(plan.injection_dv > 3000 and plan.injection_dv < 5500,"Mars injection budget outside plausible window")
		var transfer := OrbitalState.new([plan.earth.x,plan.earth.y,plan.earth.z],Array(plan.solution.departure))
		check(OrbitalMechanics.coast(transfer,plan.duration,nav.SUN_MU),"Transfer propagation failed")
		var error := sqrt(pow(transfer.x-plan.mars.x,2)+pow(transfer.y-plan.mars.y,2)+pow(transfer.z-plan.mars.z,2))
		check(error < 10,"Moving Mars intercept endpoint missed")
		FileAccess.open("res://docs/validation/mars-transfer-preview.json",FileAccess.WRITE).store_string(JSON.stringify({"wait_days":plan.wait_days,"flight_days":plan.duration/86400,"injection_dv":plan.injection_dv,"capture_dv":plan.capture_dv,"required_fuel":plan.required_fuel,"endpoint_error_m":error},"  "))
	check(nav.state_at("Earth",50*365.25*86400) == null,"Out-of-fit ephemeris date accepted")
	print("SOLAR NAVIGATION ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
