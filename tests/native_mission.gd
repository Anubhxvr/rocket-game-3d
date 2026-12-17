extends SceneTree
var frames := 0
var samples: Array[float] = []
func _initialize() -> void:
	call_deferred("run")
func capture(name: String) -> void:
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("res://docs/" + name + ".png")
func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var gm: GameManager = scene.get_node("GameManager")
	var sm: StagingManager = scene.get_node("StagingManager")
	await create_timer(2.0).timeout
	await capture("title")
	gm.start_mission()
	var captured := {}
	var started := Time.get_ticks_msec()
	var previous := started
	while sm.current_state != StagingManager.MissionState.MISSION_COMPLETE:
		await process_frame
		RenderingServer.force_draw()
		var now := Time.get_ticks_msec()
		if now > previous: samples.append(1000.0 / (now - previous))
		previous = now
		frames += 1
		if sm.mission_elapsed_time > 5 and not captured.has("launch"):
			captured["launch"] = true
			await capture("launch")
		if is_instance_valid(gm.current_booster):
			if gm.current_booster.is_touchdown and not captured.has("booster"):
				captured["booster"] = true
				await capture("booster_landed")
				gm._toggle_viewed_vehicle()
		if sm.mission_elapsed_time > 600: break
	await capture("mission_results")
	var duration := (Time.get_ticks_msec() - started) / 1000.0
	samples.sort()
	var result := {"seconds": duration, "frames": frames, "average_fps": frames / duration, "measurement": "forced native viewport draws, Economy, 1280x720; includes screenshot stalls",
		"frame_fps_p10": samples[int(samples.size()*0.1)], "renderer": RenderingServer.get_video_adapter_name(),
		"booster": gm.current_booster.recovery_details, "ship": gm.current_ship.recovery_details}
	var file := FileAccess.open("res://docs/native_results.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("NATIVE_RESULT ", JSON.stringify(result))
	scene.queue_free()
	await process_frame
	quit()
