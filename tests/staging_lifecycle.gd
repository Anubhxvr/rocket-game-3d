extends SceneTree
## Reset/destroy while separation cleanup is pending; no dangling timer captures.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	var sm: StagingManager = main.get_node("StagingManager")
	gm.start_mission()
	for frame in 12000:
		await physics_frame
		if sm.current_state == StagingManager.MissionState.SEPARATED_FLIGHT:
			break
	if sm.current_state != StagingManager.MissionState.SEPARATED_FLIGHT:
		push_error("Lifecycle setup never staged")
		quit(1)
		return
	gm.restart_mission()
	await create_timer(3.2, false).timeout
	if not is_instance_valid(gm.current_stack) or is_instance_valid(gm.current_booster):
		push_error("Restart did not preserve a fresh stack")
		quit(1)
		return
	# Also exercise destruction of the timer's callback owner.
	for frame in 12000:
		await physics_frame
		if sm.current_state == StagingManager.MissionState.SEPARATED_FLIGHT:
			break
	if sm.current_state != StagingManager.MissionState.SEPARATED_FLIGHT:
		push_error("Lifecycle second setup never staged")
		quit(1)
		return
	main.queue_free()
	await create_timer(3.2, false).timeout
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("STAGING LIFECYCLE PASS")
	quit()
