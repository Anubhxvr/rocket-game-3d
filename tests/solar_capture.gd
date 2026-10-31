extends SceneTree
var gm: GameManager
var design_only := false

func _initialize() -> void: call_deferred("run")
func draw_frames(count: int = 12) -> void:
	for i in count:
		await process_frame
		RenderingServer.force_draw()
func capture(name: String) -> void:
	await draw_frames()
	root.get_texture().get_image().save_png("res://docs/validation/solar-%s.png" % name)
func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	gm = main.get_node("GameManager")
	design_only = OS.get_cmdline_user_args().has("--design-only")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	AudioManager.instance.announcer_enabled = false
	if not design_only: await capture("title")
	gm.menu_controller.show_title(false)
	gm.set_physics_process(false)
	var ship: FlightController = load("res://scenes/ship.tscn").instantiate()
	ship.position = Vector3(0, 8000, 0)
	ship.freeze = true
	main.get_node("World").add_child(ship)
	ship.set_physics_process(false)
	ship.linear_velocity = Vector3.UP * 310
	ship.altitude_asl = 8000
	ship.dynamic_pressure = 35000
	ship.mach_number = 1.0
	gm.selected_vehicle = ship
	gm.hud_controller.active_vehicle = ship
	gm.camera_controller.set_target_vehicle(ship, "Ship")
	gm.camera_controller.current_mode = CameraController.CameraMode.ORBIT
	gm.camera_controller.orbit_distance = 100
	if not design_only: await capture("transonic")
	ship.mach_number = 2.0
	if not design_only: await capture("compression")
	ship.dynamic_pressure = 0
	ship.mach_number = 0
	gm.camera_controller.orbit_yaw = -PI * 0.65
	gm.camera_controller.orbit_distance = 75
	gm.camera_controller.set_process(false)
	gm.camera_controller.global_position = ship.global_position + Vector3(-60, 41, -60)
	gm.camera_controller.look_at(ship.global_position + Vector3.UP * 25)
	await capture("ship-design")
	if design_only:
		main.queue_free()
		await process_frame
		await preload("res://tests/test_support.gd").flush_audio(self)
		print("SHIP DESIGN CAPTURE PASS")
		quit()
		return
	gm.toggle_solar_atlas()
	var atlas = gm.solar_atlas
	atlas.days_per_second = 0
	for name in ["Earth", "Saturn", "Jupiter", "Moon", "Mars"]:
		atlas.select_body(name)
		atlas.distance = atlas.target_distance
		await capture(name.to_lower())
	atlas.overview()
	atlas.distance = atlas.target_distance
	await capture("overview")
	atlas.close()
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("SOLAR CAPTURE PASS")
	quit()
