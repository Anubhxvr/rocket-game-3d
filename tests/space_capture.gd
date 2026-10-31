extends SceneTree
func _initialize() -> void: call_deferred("run")
func capture(name: String) -> void:
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/"+name+".png")
func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	print("ANNOUNCER_VOICE_AVAILABLE ", AudioManager.instance.voice_id != "")
	gm.start_mission()
	while gm.staging_manager.mission_elapsed_time < 2.0:
		await process_frame
		RenderingServer.force_draw()
	await capture("launch_smoke")
	gm.staging_manager.set_physics_process(false)
	gm.current_stack.freeze = true
	gm.current_stack.position.y = 110000
	gm.camera_controller.set_target_vehicle(gm.current_stack, "Stack")
	await create_timer(0.5).timeout
	await capture("space_sky")
	gm.current_stack.position.y = 45000
	gm.current_stack.surface_temperature = 2000
	gm.current_stack.char_fraction = 0.8
	gm.current_stack.plasma_intensity = 0.8
	gm.current_stack.set_physics_process(false)
	gm.camera_controller.set_target_vehicle(gm.current_stack, "Stack")
	await create_timer(0.5).timeout
	await capture("thermal_preview")
	main.queue_free()
	await preload("res://tests/test_support.gd").flush_audio(self)
	quit()
