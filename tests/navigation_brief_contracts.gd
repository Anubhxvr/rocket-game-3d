extends SceneTree
const Brief = preload("res://scripts/navigation_brief.gd")
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message); push_error(message)
func _initialize() -> void:
	var ship := OrbitalCraft.new()
	ship.fuel = 200000; ship.autopilot = true
	ship.navigation = {"phase":"SOLAR_COAST","source":"Earth","destination":"Mars","deadline":1061,"reserve":100000}
	var before := ship.navigation.duplicate(true)
	var brief := Brief.describe(ship,1000)
	check(brief.objective == "EARTH → MARS" and brief.mode == "AUTOPILOT","Objective or control ownership unclear")
	check(brief.next.ends_with("1 min 1 s"),"Maneuver ETA not derived from shared epoch")
	check(ship.fuel == 200000 and ship.autopilot and ship.navigation == before,"Presentation modified guidance or inventory")
	ship.engines.fill(false)
	check(not Brief.describe(ship,1000).critical,"Intentional coast cutoff reported as immediate hazard")
	ship.navigation.phase = "CAPTURE_BURN"; ship.throttle_target = 0.75; ship.throttle = 0.25
	brief = Brief.describe(ship,1000)
	check(brief.critical and brief.next.contains("75%") and brief.next.contains("25%"),"Burn inhibition or target/actual throttle mismatch hidden")
	ship.engines.fill(true); ship.fuel = 20000; ship.center = "Mars"; ship.navigation.phase = "LANDING_APPROACH"
	brief = Brief.describe(ship,1000)
	check(brief.margin == "Landing propellant: 20.0 t" and brief.caution == "","Using the landing allocation generated a false reserve alarm")
	ship.status = "LANDED"; ship.navigation.phase = "SURFACE_ACTIVE"
	brief = Brief.describe(ship,1000)
	check(brief.mode == "TOUCHDOWN CONFIRMED" and brief.caution == "" and brief.margin == "","Safe touchdown reported as a fuel emergency")
	ship.status = "OUTSIDE ENVELOPE"; ship.navigation.phase = "DESCENT_ABORTED"
	check(Brief.describe(ship,1000).mode == "GUIDANCE STOPPED","Failed descent presented as ongoing guidance")
	check(Brief.duration(-20) == "0 s" and Brief.duration(90061) == "1 d 1 h","Elapsed events or long cruise ETA misleading")
	ship.status = "FLYING"; ship.navigation.clear(); ship.target_id = 48
	ship.maneuver = {"phase":"PHASING_COAST","deadline":1150,"reserve":100000}
	brief = Brief.describe(ship,1000)
	check(brief.objective.ends_with("#048") and brief.phase == "Waiting for target alignment" and brief.next == "Next alignment in 1 min 0 s","Rendezvous ETA or target unclear")
	print("NAVIGATION BRIEF ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
