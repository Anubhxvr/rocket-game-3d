extends SceneTree
## Explicit handoff fixture from the real failed terrain survey; not campaign completion.
func _initialize() -> void: run.call_deferred()
func quiet(node: Node) -> void:
	node.set_process(false)
	for child in node.get_children(): quiet(child)
func run() -> void:
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/final-tanker-site-failure.json"))
	world.name = "__Final_Tanker_Touchdown_Fixture__"
	# Retry the rejected handoff with its exact state, fuel and thermal inventory.
	for record in world.campaign.session.craft:
		if record.id == 45:
			record.status = "FLYING"; record.autopilot = true; record.navigation.phase = "SURFACE_HANDOFF"
	var main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	var gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var path: String = gm.fleet.world_path(world.name)
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(world,"",true,true)); file.close()
	if not gm.load_world(world.name): print("FINAL TANKER TOUCHDOWN FIXTURE FAIL / load"); quit(1); return
	gm.persistence_enabled = false; Engine.max_fps = 0; quiet(main)
	var body: FlightController = gm.fleet.vehicles[45]
	for frame in 20000:
		await physics_frame
		if frame % 1200 == 0: quiet(main)
		if body.recovery_result != "" or gm.campaign.session.craft[45].status == "OUTSIDE ENVELOPE": break
	var ok := body.is_touchdown
	print("FINAL TANKER TOUCHDOWN FIXTURE ","PASS" if ok else "FAIL"," result=",body.recovery_result," details=",body.recovery_details," fuel=",body.propellant_mass," message=",gm.campaign.session.message)
	gm.return_to_menu(); DirAccess.remove_absolute(path); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if ok else 1)
