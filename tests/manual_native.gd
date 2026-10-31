extends SceneTree
## Real-time native steering smoke test; run without --fixed-fps.
func _initialize() -> void:
	call_deferred("run")

func draw_for(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		await process_frame
		RenderingServer.force_draw()

func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	AudioManager.instance.announcer_enabled = false
	gm.set_physics_process(false)
	gm.menu_controller.show_title(false)
	var body: FlightController = load("res://scenes/ship.tscn").instantiate()
	body.position = Vector3(0, 5000, 0)
	body.is_autopilot = false
	main.get_node("World").add_child(body)
	gm.selected_vehicle = body
	gm.hud_controller.active_vehicle = body
	gm.camera_controller.set_target_vehicle(body, "Ship")
	await draw_for(1.0)
	var initial := body.global_basis
	body.set_engine(true, 0.6)
	Input.action_press("pitch_up")
	gm._process_manual_flight_inputs(0.0)
	await draw_for(4.0)
	var angle := initial.get_rotation_quaternion().angle_to(body.global_basis.get_rotation_quaternion())
	Input.action_release("pitch_up")
	gm._process_manual_flight_inputs(0.0)
	root.get_texture().get_image().save_png("res://docs/validation/manual-native.png")
	await draw_for(4.0)
	var passed := angle > 0.6 and body.angular_velocity.length() < 0.015
	var result := {"pass": passed, "rotation_deg": rad_to_deg(angle), "final_rate": body.angular_velocity.length(), "renderer": RenderingServer.get_current_rendering_method()}
	FileAccess.open("res://docs/validation/manual-native.json", FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	print("MANUAL NATIVE ", result)
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if passed else 1)
