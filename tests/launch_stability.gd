extends SceneTree

# Native, real-time launch/reset smoke test. Do not use --fixed-fps: it masks stalls.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene := preload("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var gm: GameManager = scene.get_node("GameManager")
	var sm: StagingManager = scene.get_node("StagingManager")
	var results: Array[Dictionary] = []
	if not gm.launch_prepared:
		await gm.launch_preparation_finished
	if OS.get_cmdline_user_args().has("--no-speech"):
		AudioManager.instance.announcer_enabled = false
	if not gm.current_stack.freeze or gm.current_stack.engine_ignited or gm.current_stack.current_throttle != 0.0 or gm.current_stack.propellant_mass != 1150000.0:
		failures.append("Launch preparation changed the held vehicle's physical state")
	if gm.launch_site.is_arm_retracted or gm.launch_site.deluge_particles.emitting:
		failures.append("Launch preparation did not reset the launch site")
	await create_timer(1.0).timeout
	for cycle in 2:
		if cycle == 0: gm.start_mission()
		else: gm.restart_mission()
		var started := Time.get_ticks_usec()
		var previous := started
		var previous_phase := "T-4"
		var phases := {}
		while sm.mission_elapsed_time < 10.0:
			await process_frame
			RenderingServer.force_draw()
			var now := Time.get_ticks_usec()
			var ms := (now - previous) / 1000.0
			var stats: Dictionary = phases.get(previous_phase, {"frames": 0, "max_ms": 0.0})
			stats.frames += 1
			stats.max_ms = maxf(stats.max_ms, ms)
			phases[previous_phase] = stats
			previous = now
			previous_phase = "ascent" if sm.current_state == StagingManager.MissionState.ASCENT else "T-%d" % maxi(0, int(ceil(sm.countdown_timer)))
			if now - started > 45000000:
				failures.append("Launch timed out in cycle %d" % cycle)
				break
		if sm.current_state != StagingManager.MissionState.ASCENT or gm.current_stack.altitude_asl < 20.0:
			failures.append("Vehicle did not ascend in cycle %d" % cycle)
		for phase: String in phases:
			if phase.begins_with("T-") and phases[phase].max_ms > 1000.0:
				failures.append("Countdown stalled for over one second at %s in cycle %d" % [phase, cycle])
		results.append({"cycle": cycle, "phases": phases, "altitude_m": gm.current_stack.altitude_asl})
	root.get_texture().get_image().save_png("res://docs/validation/launch-stability.png")
	var result := {"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(), "speech_enabled": AudioManager.instance.announcer_enabled, "cycles": results, "failures": failures, "measurement": "real-time forced native draws; first launch and reset; 10 s ascent each"}
	var file := FileAccess.open("res://docs/validation/launch-stability.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("LAUNCH_STABILITY ", JSON.stringify(result))
	scene.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	quit(0 if failures.is_empty() else 1)
