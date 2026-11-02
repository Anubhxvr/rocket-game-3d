extends "res://tests/campaign_mars_expedition.gd"
## Frozen save/selection contract, not an additional flight or delivery claim.
func _initialize() -> void: verify.call_deferred()
func verify() -> void:
	var snapshot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/mars-expedition-checkpoint.json"))
	var world: Dictionary = snapshot.world
	world.name = "__Supply_Selection_Contract__"
	evidence = snapshot.evidence; ship_id = int(snapshot.ship_id)
	checkpoint_path = "res://docs/validation/supply-selection-contract.json"
	# Exercise legacy rendezvous metadata even if the live donor has since advanced to another phase.
	var job: Dictionary = evidence.supply
	job.phase = "EARTH_RENDEZVOUS"; job.erase("active_id"); job.erase("target_id")
	var donor := int(job.donor); var carrier := int(job.carrier)
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	gm = main.get_node("GameManager")
	if not gm.launch_prepared: await gm.launch_preparation_finished
	var path: String = gm.fleet.world_path(world.name)
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(world,"",true,true)); file.close()
	check(gm.load_world(world.name),"Selection fixture load failed")
	gm.persistence_enabled = false; gm.is_paused = true; quiet(main)
	var supply := preload("res://tests/mars_supply_chain.gd").new()
	supply.driver = self; supply.gm = gm; supply.job = job
	var state: PackedFloat64Array = gm.campaign.session.craft[donor].state.packed()
	var fuel: float = gm.campaign.session.craft[donor].fuel
	var next_id: int = gm.fleet.next_id
	check(supply.restore_selection(),"Legacy donor selection could not restore")
	check(gm.campaign.session.selected_id == donor and gm.campaign.session.target_id == carrier,"Resume selected the explorer instead of the docking donor")
	check(supply.save(job.phase),"Supplier selection snapshot failed")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(checkpoint_path))
	check(saved.world.campaign.session.selected_id == ship_id,"Outer expedition checkpoint lost its original explorer")
	check(saved.evidence.supply.active_id == donor and saved.evidence.supply.target_id == carrier,"Supplier selection not persisted separately")
	check(gm.load_world(world.name),"Supplier selection world reload failed")
	gm.persistence_enabled = false; gm.is_paused = true; quiet(main)
	supply.job = saved.evidence.supply
	check(supply.restore_selection(),"Saved donor selection could not restore")
	check(gm.campaign.session.selected_id == donor and gm.campaign.session.target_id == carrier,"Saved donor/receiver pair changed on reload")
	check(gm.fleet.next_id == next_id and gm.campaign.session.craft[donor].state.packed() == state and absf(gm.campaign.session.craft[donor].fuel-fuel) < 0.01,"Selection/reload launched a vehicle or changed physics/inventory")
	print("SUPPLY RESUME SELECTION ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	gm.return_to_menu(); DirAccess.remove_absolute(path); DirAccess.remove_absolute(checkpoint_path); main.queue_free()
	await process_frame; await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if failures.is_empty() else 1)
