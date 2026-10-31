extends SceneTree
const Ephemeris = preload("res://scripts/planet_ephemeris.gd")
const Aero = preload("res://scripts/aerodynamic_effects.gd")
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)
func tick(count: int) -> void:
	for i in count: await physics_frame

func run() -> void:
	for e in [0.0, 0.0167, 0.2056, 0.95]:
		for m in [-PI, -1.0, 0.0, 2.0, PI - 0.001]:
			var anomaly := Ephemeris.solve_kepler(m, e)
			check(absf(anomaly - e * sin(anomaly) - wrapf(m, -PI, PI)) < 1e-9, "Kepler residual")
	check(absf(Ephemeris.circular_speed(398600.44, 6571.0) - 7.7885) < 0.001, "200 km Earth orbit speed")
	var records: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/planets/orbital_elements.json"))
	check(records.size() == 8, "Missing planetary elements")
	for record in records:
		for jd in [Ephemeris.MIN_JD, Ephemeris.J2000, 2461345.0, Ephemeris.MAX_JD]:
			var p := Ephemeris.position_au(record, jd)
			var elements := Ephemeris.elements_at(record, jd)
			check(p.is_finite() and p.length() >= elements[0] * (1.0 - elements[1]) - 0.0001 and p.length() <= elements[0] * (1.0 + elements[1]) + 0.0001, "Invalid orbit " + record.name)
			check(Ephemeris.display_position(p).is_finite(), "Invalid display coordinate")
		if record.name == "Earth": check(Ephemeris.position_au(record, Ephemeris.J2000).distance_to(Vector3(-0.17717, -0.00000026, -0.96721)) < 0.0001, "Earth J2000 reference position")
	var still := Aero.sample(0.0, 0.0, 1.225)
	var transonic := Aero.sample(35000.0, 1.0, 0.5)
	var supersonic := Aero.sample(35000.0, 2.0, 0.5)
	var vacuum := Aero.sample(0.0, 8.0, 0.0)
	check(still.vapor == 0 and still.shock == 0 and still.buffet == 0, "Effects while stationary")
	check(transonic.vapor > 0.8 and transonic.shock == 0, "Transonic condensation missing")
	check(supersonic.vapor < 0.01 and supersonic.shock > 0.8 and absf(supersonic.pressure_ratio - 4.5) < 0.001, "Supersonic shock/pressure ratio")
	check(vacuum.vapor == 0 and vacuum.shock == 0, "Aerodynamic effects in vacuum")
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	var open_event := InputEventAction.new()
	open_event.action = "solar_atlas"
	open_event.pressed = true
	gm._input(open_event)
	check(gm.solar_atlas.active and not gm.is_game_active, "O failed to open atlas from title")
	var close_event := InputEventAction.new()
	close_event.action = "pause_game"
	close_event.pressed = true
	gm._input(close_event)
	check(not gm.solar_atlas.active and not gm.is_paused and not gm.is_game_active, "Esc failed to return to title")
	gm.start_mission()
	await tick(30)
	var before_position := gm.current_stack.global_position
	var before_fuel := gm.current_stack.propellant_mass
	var before_time := gm.staging_manager.mission_elapsed_time
	var before_countdown := gm.staging_manager.countdown_timer
	gm.toggle_solar_atlas()
	var atlas = gm.solar_atlas
	check(atlas.active and paused, "Atlas did not pause mission")
	await tick(30)
	check(gm.current_stack.global_position == before_position and gm.current_stack.propellant_mass == before_fuel and gm.staging_manager.mission_elapsed_time == before_time and gm.staging_manager.countdown_timer == before_countdown, "Atlas altered mission state")
	for name in atlas.bodies:
		atlas.select_body(name)
		atlas._process(0.016)
		check(atlas.camera.global_position.is_finite() and atlas.info.text.contains(name.to_upper()), "Atlas selection " + name)
	atlas.select_body("Earth")
	atlas._process(0)
	var moon_offset: Vector3 = atlas.bodies.Moon.anchor.position - atlas.bodies.Earth.anchor.position
	var triton_offset: Vector3 = atlas.bodies.Triton.anchor.position - atlas.bodies.Neptune.anchor.position
	atlas.jd += 0.001
	atlas._process(0)
	var moon_next: Vector3 = atlas.bodies.Moon.anchor.position - atlas.bodies.Earth.anchor.position
	var triton_next: Vector3 = atlas.bodies.Triton.anchor.position - atlas.bodies.Neptune.anchor.position
	var neptune_pole := Vector3.UP.rotated(Vector3.BACK, deg_to_rad(atlas.META.Neptune[2]))
	check(moon_offset.cross(moon_next).dot(Vector3.UP) > 0 and triton_offset.cross(triton_next).dot(neptune_pole) < 0, "Moon/Triton orbit direction")
	check(atlas.bodies.size() == 23, "Missing planets/moons")
	atlas.days_per_second = 0
	var day: float = atlas.jd
	atlas._process(2.0)
	check(atlas.jd == day, "Atlas clock failed pause")
	atlas.close()
	check(not paused and not gm.is_paused, "Atlas did not restore running mission")
	await tick(30)
	check(gm.staging_manager.countdown_timer < before_countdown, "Mission did not resume")
	gm.toggle_pause()
	gm.toggle_solar_atlas()
	atlas.close()
	check(paused and gm.is_paused, "Atlas lost previous pause state")
	gm.toggle_pause()
	var audio := AudioManager.instance
	check(not audio.player_engine.stream_paused and not audio.player_aero.stream_paused, "Atlas left audio paused after returning from pause menu")
	check(audio.stream_engine_rumble.get_length() > 10.0, "Engine sample too short")
	audio.set_engine_state(1, 0, true)
	audio.set_aerodynamic_state(35000, 1)
	audio._process(0.5)
	check(audio.engine_gain > 0 and audio.aero_gain > 0, "Audio failed engine/Max Q layers")
	audio.set_mute(true)
	audio._process(1)
	check(not audio.player_engine.playing and not audio.player_aero.playing, "Mute leaked sound")
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("SOLAR UPGRADE ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
