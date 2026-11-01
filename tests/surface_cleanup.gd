extends SceneTree
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/earth-landing-world.json"))
	world.name = "__Surface_Cleanup_Validation__"
	var path: String = gm.fleet.world_path(world.name)
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(world,"",true,true))
	var ok: bool = gm.load_world(world.name)
	if not ok: print("SURFACE CLEANUP FAIL / load"); quit(1); return
	Engine.max_fps = 0
	var owner: int = gm.campaign.session.selected_id
	ok = gm.campaign.surface_regions.size() == 2 and gm.delete_fleet_vehicle(owner)
	await process_frame; await physics_frame
	ok = ok and not gm.campaign.session.craft.has(owner) and gm.campaign.surface_regions.is_empty() and owner not in gm.campaign.session.external_ids
	ok = ok and gm.save_world() == OK and not gm.fleet.read_world(world.name).is_empty()
	gm.persistence_enabled = false; gm.return_to_menu(); DirAccess.remove_absolute(path); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	print("SURFACE CLEANUP ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
