extends SceneTree
## Verify aerodynamic regimes and post-peak detection during real powered ascent.
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	gm.start_mission()
	var peak_q := 0.0
	var peak_vapor := 0.0
	var peak_shock := 0.0
	var max_q_passed := false
	var announced := false
	for i in 60 * 150:
		await physics_frame
		var ship := gm.current_ship
		if not is_instance_valid(ship): continue
		var aero = ship.get_node("Aerodynamics")
		var state: Dictionary = aero.sample(ship.dynamic_pressure, ship.mach_number, Atmosphere.get_density(ship.altitude_asl))
		peak_q = maxf(peak_q, ship.dynamic_pressure)
		peak_vapor = maxf(peak_vapor, state.vapor)
		peak_shock = maxf(peak_shock, state.shock)
		if aero.peak_confirmed:
			max_q_passed = true
			gm.selected_vehicle = ship
			gm._physics_process(1.0 / 60)
			announced = aero.peak_announced
			break
	if peak_q < 10000 or peak_vapor < 0.05 or peak_shock < 0.05: failures.append("Actual ascent did not exercise aerodynamic effects")
	if not max_q_passed or not announced: failures.append("Actual ascent did not confirm/announce Max Q")
	var result := {"peak_q_pa": peak_q, "peak_vapor": peak_vapor, "peak_shock": peak_shock, "max_q_passed": max_q_passed, "announced_on_selection": announced, "failures": failures}
	FileAccess.open("res://docs/validation/aero-flight.json", FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	print("AERO FLIGHT ", "PASS" if failures.is_empty() else "FAIL", " ", result)
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if failures.is_empty() else 1)
