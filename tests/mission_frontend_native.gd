extends SceneTree
var main: Node
var failures: Array[String] = []
func _initialize() -> void: run.call_deferred()
func capture(label: String) -> void:
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/validation/mission-%s.png" % label)
func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	await create_timer(0.5).timeout
	await capture("title")
	var front = gm.menu_controller.frontend
	front.show_settings()
	await capture("settings")
	if front.settings_panel.size.y > 700: failures.append("Settings exceed viewport")
	front.close_top_panel()
	front.world_name.text = "__Native_Frontend_Validation__"
	DirAccess.remove_absolute(gm.fleet.world_path(front.world_name.text))
	front.show_world_setup()
	await capture("world")
	front._enter_world()
	gm.persistence_enabled = false
	await capture("pad")
	gm.start_mission()
	await create_timer(3).timeout
	await capture("ignition")
	await create_timer(4).timeout
	await capture("ascent")
	gm.toggle_pause()
	front.show_settings()
	await capture("paused-settings")
	front.close_top_panel()
	front.fleet_panel.open()
	await capture("fleet")
	front.fleet_panel.close()
	gm.return_to_menu()
	await capture("returned")
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("MISSION NATIVE ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
