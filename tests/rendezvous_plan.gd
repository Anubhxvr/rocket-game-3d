extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func burn(state: OrbitalState, dv: float) -> void:
	var r := sqrt(state.x*state.x+state.y*state.y)
	state.vx -= state.y/r*dv
	state.vy += state.x/r*dv
func _initialize() -> void:
	var mu := OrbitalMechanics.EARTH_MU
	var r := 6571000.0
	for phase in [-1.2,-0.5235987756,0.05,0.5235987756,1.2]:
		for difference in [0.0,20000.0]:
			var other_r: float = r+difference
			var ship := OrbitalState.new([r,0,0],[0,sqrt(mu/r),0])
			var other := OrbitalState.new([other_r*cos(phase),other_r*sin(phase),0],[-sqrt(mu/other_r)*sin(phase),sqrt(mu/other_r)*cos(phase),0])
			var plan: Dictionary = preload("res://scripts/rendezvous_plan.gd").build(ship,other,mu,6371000,268000,375)
			check(not plan.is_empty(),"Phasing plan failed")
			if plan.is_empty(): continue
			burn(ship,plan.burns[0])
			OrbitalMechanics.coast(ship,plan.first_coast,mu)
			burn(ship,plan.burns[1])
			OrbitalMechanics.coast(ship,plan.phasing_coast,mu)
			burn(ship,plan.burns[2])
			OrbitalMechanics.coast(ship,plan.second_coast,mu)
			burn(ship,plan.burns[3])
			OrbitalMechanics.coast(other,plan.duration,mu)
			var error := sqrt(pow(ship.x-other.x,2)+pow(ship.y-other.y,2)+pow(ship.z-other.z,2))
			check(error < 1,"Phasing endpoint error %.6f m" % error)
			check(absf(ship.vx-other.vx)+absf(ship.vy-other.vy) < 0.001,"Phasing left mismatched velocity")
			check(plan.fuel < 10000 and plan.delta_v < 150,"Phasing wasted propellant")
	print("RENDEZVOUS PLAN ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
