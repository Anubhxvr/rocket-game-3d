extends SceneTree
class CaptureDriver:
	extends Node
	signal drawn
	var camera: Camera3D
	var vehicle: Node3D
	func _process(_delta: float) -> void:
		camera.force_update_transform()
		vehicle.force_update_transform()
		for mesh in vehicle.find_children("*", "MeshInstance3D", true, false): mesh.force_update_transform()
		RenderingServer.force_draw()
		drawn.emit()
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	gm.start_thermal_test()
	var driver := CaptureDriver.new()
	driver.camera = gm.camera_controller
	driver.vehicle = gm.current_ship
	driver.process_priority = 1000 # Capture after camera and vehicle presentation callbacks.
	root.add_child(driver)
	var captured := false
	var char_captured := false
	var frames := 0
	while is_instance_valid(gm.current_ship) and frames < 9000:
		await driver.drawn
		frames += 1
		if frames % 300 == 0: print("THERMAL SAMPLE h=",gm.current_ship.altitude_asl," v=",gm.current_ship.total_speed," T=",gm.current_ship.surface_temperature," plasma=",gm.current_ship.plasma_intensity," char=",gm.current_ship.char_fraction)
		if not captured and gm.current_ship.plasma_intensity > 0.5 and gm.current_ship.surface_temperature > 600:
			var camera: Camera3D = gm.camera_controller
			var center := gm.current_ship.global_position + gm.current_ship.global_basis.y * 25.0
			print("CAMERA VIEW ",camera.global_transform.affine_inverse()*center," distance ",camera.global_position.distance_to(center))
			root.get_texture().get_image().save_png("res://docs/reentry_actual.png")
			captured = true
		if not char_captured and gm.current_ship.char_fraction > 0.12 and gm.current_ship.surface_temperature < 1450:
			root.get_texture().get_image().save_png("res://docs/reentry_charred.png")
			char_captured = true
		if captured and char_captured: break
		if gm.current_ship.recovery_result != "": break
	print("NATIVE THERMAL captured=",captured," peakK=",gm.current_ship.peak_skin_temperature," char=",gm.current_ship.char_fraction)
	driver.queue_free()
	main.queue_free()
	Engine.time_scale = 1.0
	await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if captured and char_captured else 1)
