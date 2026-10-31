extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	gm.start_thermal_test()
	var body: FlightController = gm.current_ship
	var peak_plasma := 0.0
	for frame in 18000:
		await physics_frame
		peak_plasma = maxf(peak_plasma, body.plasma_intensity)
		if body.recovery_result != "": break
	print("THERMAL FLIGHT temp=",body.peak_skin_temperature," char=",body.char_fraction," plasma=",peak_plasma," result=",body.recovery_result)
	var passed := body.peak_skin_temperature > 700 and body.char_fraction > 0 and peak_plasma > 0
	gm.restart_mission()
	passed = passed and Engine.time_scale == 1.0 and is_instance_valid(gm.current_stack)
	main.queue_free()
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("THERMAL FLIGHT ","PASS" if passed else "FAIL")
	quit(0 if passed else 1)
