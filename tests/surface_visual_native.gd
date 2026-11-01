extends SceneTree
func _initialize() -> void: run.call_deferred()
func capture(surface: PlanetSurface, name: String) -> void:
	await process_frame
	await process_frame
	surface._process(0)
	RenderingServer.force_draw(); RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/validation/%s.png" % name)
func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var earth := "--earth" in OS.get_cmdline_user_args()
	var fixture := "earth-reentry-world" if earth else "surface-isru-world"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/%s.json" % fixture))
	data.name = "__Earth_Surface_Visual_Validation__" if earth else "__Surface_Visual_Validation__"
	var path: String = gm.fleet.world_path(data.name)
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(data,"",true,true))
	if not gm.load_world(data.name): push_error("Native surface fixture restore failed"); quit(1); return
	gm.persistence_enabled = false; Engine.max_fps = 0
	var surface: PlanetSurface
	for candidate in gm.campaign.surface_regions.values():
		if candidate.world_body == ("Earth" if earth else "Mars"): surface = candidate
	surface.show_surface()
	if earth:
		surface.camera_distance = 90; surface.yaw = atan2(surface.body.global_basis.z.x,surface.body.global_basis.z.z)+0.6
		surface.body._update_visual_effects(0)
		await capture(surface,"earth-charred-touchdown")
	else: surface.driving_rover = true
	if not earth: await capture(surface,"mars-rover-native")
	surface.driving_rover = false; surface.camera_distance = 320; surface.yaw = -2.1
	if not earth: await capture(surface,"mars-base-native")
	gm.return_to_menu(); DirAccess.remove_absolute(path); main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	RenderingServer.force_draw(); RenderingServer.force_draw()
	print("SURFACE VISUAL NATIVE PASS")
	quit()
