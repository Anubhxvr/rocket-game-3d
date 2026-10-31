extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var gm = scene.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	gm.open_orbital_operations()
	var view = gm.orbital_operations
	await process_frame
	check(view.active and paused and gm.is_paused, "Orbital view did not pause local game")
	check(view.ships.size() == 2, "Orbital ships not built")
	if DisplayServer.get_name() != "headless":
		for i in 2: await process_frame
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png("res://docs/validation/orbit-initial.png")
		view.planet_view = true
		for i in 2: await process_frame
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png("res://docs/validation/orbit-planet.png")
	view.model.active().autopilot = true
	for i in 36000:
		view.model.tick(1.0/60)
		if not view.model.link.is_empty(): break
	check(not view.model.link.is_empty(), "Rendered fixture failed proximity docking")
	view.planet_view = false
	view.distance = 100
	view.yaw = 1.3
	view.pitch = 0.2
	for i in 2: await process_frame
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png("res://docs/validation/orbit-docked.png")
	view._switch_ship(false)
	check(view.view_only, "Orbital camera acquired control")
	view.close()
	check(not paused and not gm.is_paused and not view.active, "Orbital view failed state restoration")
	gm.start_mission()
	gm.toggle_pause()
	gm.open_orbital_operations()
	view.close()
	check(paused and gm.is_paused, "Orbital view did not preserve prior pause")
	gm.toggle_pause()
	scene.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("ORBITAL VIEW ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
