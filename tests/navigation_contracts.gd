extends SceneTree
var failures: Array[String] = []
const Save = preload("res://scripts/campaign_save.gd")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void:
	var m := OrbitalSession.new(); m.seed_earth_orbit()
	var s := m.active(); m.craft.erase(2); m.target_id = 0
	var p := m.navigator.find_mars_window(0,s.state.radius(),s.dry_mass,100000,s.isp)
	check(InterplanetaryGuidance.start(m,s,p) != "" and s.navigation.is_empty(),"Low fuel departure changed state")
	s.fuel = 1200000; s.max_fuel = 1200000
	check(InterplanetaryGuidance.start(m,s,p) == "","Full departure rejected")
	check(Save.valid_navigation(s.navigation,"Earth"),"Departure cannot save")
	var corrupt := s.navigation.duplicate(true); corrupt.excess = [0,"bad",0]
	check(not Save.valid_navigation(corrupt,"Earth"),"Corrupt vector accepted")
	corrupt = s.navigation.duplicate(true); corrupt.phase = "CORRECTION_BURN"
	check(not Save.valid_navigation(corrupt,"Earth"),"Wrong frame/phase accepted")
	corrupt = s.navigation.duplicate(true); corrupt.deadline = INF
	check(not Save.valid_navigation(corrupt,"Earth"),"Infinite deadline accepted")
	# Manual steering/throttle remain entirely manual even while navigation supplies a recommendation.
	s.autopilot = false; s.navigation.deadline = 0; s.throttle = 0; s.throttle_target = 0
	var fuel := s.fuel
	m.tick(1.0/60)
	check(s.throttle == 0 and absf(s.fuel-fuel) < 0.001 and s.navigation_direction.length() > 0.9,"Manual navigation applied engine/attitude commands")
	# Coast warp stops before burn alignment rather than crossing the deadline.
	s.navigation.phase = "DEPARTURE_COAST"; s.navigation.deadline = m.epoch+400; s.autopilot = true
	s.angular_velocity = Vector3.ZERO
	check(m.set_warp(1000000),"High coast warp rejected")
	var dt := m.next_step_duration(1.0/60)
	check(absf(dt-280) < 0.001 and m.warp == 1,"Warp skipped alignment")
	# SOI guard stops even a huge coast increment close to Earth escape.
	s.navigation.clear(); s.autopilot = false
	s.state = OrbitalState.new([CelestialBodies.EARTH_SOI-1000,0,0],[4000,0,0])
	check(PlanetaryEncounters.duration(m,1e6) <= 0.1,"Escape event skipped")
	s.state.x = CelestialBodies.EARTH_SOI+20
	var before := m.heliocentric(s).packed()
	PlanetaryEncounters.update(m,s)
	check(s.center == "Sun","Automatic Earth SOI transition absent")
	var after := m.heliocentric(s).packed()
	for i in 6: check(absf(before[i]-after[i]) < 0.001,"Encounter changed physical state")
	# Date gate must stop shared time, including one unwarped tick at the boundary.
	m.epoch = (2469807.5-m.navigator.epoch_jd)*86400
	m.warp = 1000000
	check(m.next_step_duration(1.0/60) == 0,"Simulation crossed ephemeris validity boundary")
	# Short heliocentric arc that is ill-conditioned in the universal Lambert equation.
	var initial := m.navigator.state_at("Earth",0)
	var end := initial.copy()
	OrbitalMechanics.coast(end,3*86400,CelestialBodies.SUN_MU)
	var goal := PackedFloat64Array([end.x,end.y,end.z])
	var solved := OrbitalTargeting.intercept(initial,goal,3*86400,CelestialBodies.SUN_MU,PackedFloat64Array([initial.vx+20,initial.vy-10,initial.vz+5]))
	check(not solved.is_empty(),"Short arc shooting failed")
	if not solved.is_empty():
		var transfer := OrbitalState.new([initial.x,initial.y,initial.z],Array(solved.departure))
		OrbitalMechanics.coast(transfer,3*86400,CelestialBodies.SUN_MU)
		check(transfer.relative_position(end).length() < 0.5,"Short arc endpoint residual")
	print("NAVIGATION CONTRACTS ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
