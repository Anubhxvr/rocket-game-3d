extends SceneTree
const Air = preload("res://scripts/atmosphere.gd")
const Instruments = preload("res://scripts/flight_instruments.gd")
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Independent standard-atmosphere checkpoints: geopotential m, K, Pa, kg/m³.
	for row in [[0.0, 288.15, 101325.0, 1.225], [11000.0, 216.65, 22632.06, 0.363918], [20000.0, 216.65, 5474.889, 0.0880349], [32000.0, 228.65, 868.019, 0.013225], [47000.0, 270.65, 110.906, 0.00142753], [71000.0, 214.65, 3.95642, 0.0000642105]]:
		var geometric: float = row[0] * Air.EARTH_RADIUS / (Air.EARTH_RADIUS - row[0])
		check(absf(Air.get_temperature(geometric) - row[1]) < 0.001, "Layer temperature at %s" % row[0])
		check(absf(Air.get_pressure(geometric) / row[2] - 1.0) < 0.0001, "Layer pressure at %s" % row[0])
		check(absf(Air.get_density(geometric) / row[3] - 1.0) < 0.0001, "Layer density at %s" % row[0])
	check(absf(Air.get_speed_of_sound(0) - 340.294) < 0.01, "Sea-level sound speed")
	check(absf(Air.get_speed_of_sound(15000) - 295.069) < 0.01, "Stratospheric sound speed")
	check(Air.get_density(-100) == Air.get_density(0), "Below-sea-level clamp")
	for h in Air.LAYER_HEIGHTS:
		var geometric: float = h * Air.EARTH_RADIUS / (Air.EARTH_RADIUS - h)
		check(absf(Air.get_pressure(geometric - 0.001) / Air.get_pressure(geometric + 0.001) - 1.0) < 0.000001, "Pressure boundary continuity")
		check(absf(Air.get_density(geometric - 0.001) / Air.get_density(geometric + 0.001) - 1.0) < 0.000001, "Density boundary continuity")
	var previous := Air.get_density(0)
	for altitude in range(100, 200001, 100):
		var density := Air.get_density(altitude)
		check(is_finite(density) and density > 0.0 and density < previous, "Monotone finite atmosphere at %d" % altitude)
		previous = density
	check(absf(Instruments.ideal_delta_v(2000, 1000, 300) - 2039.23554) < 0.01, "Rocket equation analytic case")
	check(Instruments.ideal_delta_v(1000, 0, 300) == 0.0, "Empty tank delta-v")
	check(Instruments.ideal_delta_v(1000, 1000, 300) == 0.0, "Invalid mass delta-v")
	check(absf(Instruments.thrust_to_weight(9806.65, 1000, 0) - 1.0) < 0.00001, "TWR hover")
	check(Instruments.thrust_to_weight(0, 1000, 0) == 0.0, "Engine-off TWR")
	check(Instruments.coast_apogee(1000, -50) == 1000, "Descending coast estimate")
	var apogee := Instruments.coast_apogee(1000, 100)
	check(apogee > 1509.8 and apogee < 1510.2, "Ballistic apogee independent analytic case")
	check(is_inf(Instruments.coast_apogee(0, 12000)), "Escape-speed bound")
	var body: FlightController = load("res://scenes/rocket_stack.tscn").instantiate()
	root.add_child(body)
	body.freeze = true
	body.linear_velocity = Vector3(0, 100, 0)
	body._update_telemetry(0.0)
	var peak := body.peak_dynamic_pressure
	check(peak > 6000.0 and body.mach_number > 0.29, "Live air telemetry")
	body.linear_velocity = Vector3.ZERO
	body._update_telemetry(0.0)
	check(body.dynamic_pressure == 0.0 and body.peak_dynamic_pressure == peak, "Peak-Q retention")
	var hud = load("res://scenes/hud.tscn").instantiate()
	root.add_child(hud)
	hud.active_vehicle = body
	hud._update_telemetry()
	check(hud.lbl_performance.text.contains("TWR 0.00"), "Live engine-off TWR")
	check(hud.lbl_performance.tooltip_text.contains("isolated upper fuel"), "Instrument assumptions visible")
	body.propellant_mass = 500000.0
	hud._update_telemetry()
	check(hud.lbl_performance.text.contains("Δv 0 m/s"), "HUD excludes isolated upper-stage fuel")
	body.queue_free()
	hud.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("ATMOSPHERE / INSTRUMENTS ", "PASS" if failures.is_empty() else "FAIL", failures)
	quit(0 if failures.is_empty() else 1)
