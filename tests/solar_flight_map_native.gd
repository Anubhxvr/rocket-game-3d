extends SceneTree
var view: Node
func _initialize() -> void: run.call_deferred()
func capture(name: String) -> void:
	await process_frame
	await process_frame
	view._process(0)
	RenderingServer.force_draw(); RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/validation/%s.png" % name)
func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var return_plan := "--return-plan" in OS.get_cmdline_user_args()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/mars-departure-world.json" if return_plan else "res://docs/validation/earth-orbit-fleet.json"))
	data.name = "__Solar_Flight_Map_Validation__"
	if "--mars" in OS.get_cmdline_user_args():
		var flight: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/interplanetary-flight.json"))
		data.campaign.epoch = flight.epoch
		data.campaign.session.epoch = flight.epoch
		for record in data.campaign.session.craft:
			var state: OrbitalState = preload("res://scripts/campaign_save.gd").state_from(record.state)
			OrbitalMechanics.coast(state,flight.epoch-state.epoch,OrbitalMechanics.EARTH_MU)
			record.state = Array(state.packed())
			if record.id == data.campaign.session.selected_id:
				record.state = flight.state
				record.navigation = flight.navigation
				record.center = "Mars"
				record.fuel = flight.fuel
				record.autopilot = true

	DirAccess.make_dir_recursive_absolute("user://worlds")
	var path: String = gm.fleet.world_path(data.name)
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(data,"",true,true))
	if not gm.load_world(data.name):
		push_error("Could not load actual two-launch fixture")
		quit(1)
		return
	gm.persistence_enabled = false
	view = gm.orbital_operations
	if not view: gm.open_campaign_orbit(); view = gm.orbital_operations
	if "--mars" in OS.get_cmdline_user_args():
		view.planet_view = true
		await capture("mars-capture-native")
		gm.return_to_menu()
		DirAccess.remove_absolute(path)
		main.queue_free()
		await process_frame
		await preload("res://tests/test_support.gd").flush_audio(self)
		print("MARS CAPTURE NATIVE PASS")
		quit()
		return
	view.solar_map_mode = true
	await capture("solar-flight-map")
	view._plan_mars_transfer()
	await capture("earth-return-plan-current" if return_plan else "mars-plan-current")
	view.mars_panel.hide()
	await capture("solar-transfer-preview")
	gm.return_to_menu()
	DirAccess.remove_absolute(path)
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	RenderingServer.force_draw(); RenderingServer.force_draw()
	print("SOLAR FLIGHT MAP NATIVE PASS")
	quit()
