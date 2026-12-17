extends SceneTree
func _initialize() -> void:
	call_deferred("capture")
func capture() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/title.png")
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	main.get_node("GameManager").start_mission()
	await create_timer(7.0).timeout
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/launch.png")
	main.get_node("GameManager").toggle_pause()
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/pause.png")
	main.get_node("UI/Menu").show_controls(true)
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/controls.png")
	main.queue_free()
	await process_frame
	quit()
