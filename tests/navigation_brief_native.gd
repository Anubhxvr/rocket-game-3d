extends SceneTree
func _initialize() -> void: run.call_deferred()
func run() -> void:
	# Render a frozen, copied earned arrival snapshot; do not run a duplicate maneuver.
	var supply := "--supply" in OS.get_cmdline_user_args()
	var source := "res://docs/validation/mars-supply-before-selection-restart.json" if supply else "res://docs/validation/earned-mars-arrival-checkpoint.json"
	var snapshot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var world: Dictionary = snapshot.world
	world.name = "__Navigation_Brief_Render__"
	var main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var path: String = gm.fleet.world_path(world.name)
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(world,"",true,true)); file.close()
	if not gm.load_world(world.name): push_error("Navigation brief render could not load copied snapshot"); quit(1); return
	gm.persistence_enabled = false; gm.is_paused = true
	var selected := int(snapshot.evidence.supply.donor) if supply else int(snapshot.ship_id)
	gm.campaign.open_orbit_view(selected,true)
	if supply: gm.campaign.session.target_id = int(snapshot.evidence.supply.carrier)
	gm.campaign.session.message = "Time warp unavailable while another vehicle is landing." # Presentation fixture: denial must stay visible.
	var view = gm.orbital_operations
	view.planet_view = true
	await process_frame; await process_frame
	view._process(0)
	RenderingServer.force_draw(); RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/validation/navigation-brief-supply-native.png" if supply else "res://docs/validation/navigation-brief-native.png")
	var ok: bool = view.navigation_card.visible and view.navigation_card.get_global_rect().end.y <= root.size.y and view.notice.text.contains("Time warp unavailable")
	if not supply:
		ok = ok and view.readouts.text.contains("Location: Earth") and not view.readouts.text.contains("ports 0.00")
	else:
		var expected := 0
		var landed := 0
		for ship: OrbitalCraft in view.model.craft.values():
			if ship.center != view.model.active().center: continue
			if ship.status == "LANDED": landed += 1
			elif ship.status == "FLYING" and is_finite(OrbitalMechanics.elements(ship.state,view.model.craft_mu(ship)).period): expected += 1
		ok = ok and landed > 0 and view.path_mesh.mesh.get_surface_count() == expected
	print("NAVIGATION BRIEF NATIVE ","PASS" if ok else "FAIL")
	gm.return_to_menu(); DirAccess.remove_absolute(path); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	RenderingServer.force_draw(); RenderingServer.force_draw()
	quit(0 if ok else 1)
