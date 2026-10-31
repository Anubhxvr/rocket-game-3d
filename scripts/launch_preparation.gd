extends RefCounted
## Compile first-use launch effects behind a loading cover, before mission time starts.

static func prepare(gm: GameManager) -> void:
	var tree := gm.get_tree()
	var cover := ColorRect.new()
	cover.color = Color(0.02, 0.04, 0.06)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "Preparing launch effects…"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(label)
	gm.menu_controller.add_child(cover)
	await tree.process_frame
	RenderingServer.force_draw()
	var stack := gm.current_stack
	# Keep physics and propellant untouched; only expose the visual variants to the GPU.
	stack.set_process(false)
	var aero := stack.get_node("Aerodynamics")
	aero.set_process(false)
	for shell in [aero.vapor, aero.bow]:
		shell.visible = true
		shell.material_override.set_shader_parameter("intensity", 0.3)
	stack.current_throttle = 0.45
	stack._update_visual_effects(0.0)
	stack.current_throttle = 0.0
	gm.launch_site.trigger_ignition_deluge()
	# The HUD is hidden on the title screen, so its first draw also needs preparing.
	gm.hud_controller.show()
	gm.hud_controller.show_notification("T−4 / automatic launch sequence", 10.0)
	var audio := AudioManager.instance
	var sfx_volume_db := audio.player_sfx.volume_db if audio else 0.0
	if audio:
		# Prepare first playback/resampling while the loading cover is still present.
		audio.player_sfx.stream = audio.stream_countdown_short
		audio.player_sfx.volume_db = -80.0
		audio.player_sfx.play()
		audio.player_engine.volume_db = -80.0
		audio.player_engine.play()
	if audio and audio.announcer_enabled and not audio.is_muted and audio.voice_id != "":
		# macOS initializes speech lazily on the first utterance. Do it silently here.
		DisplayServer.tts_speak("3", audio.voice_id, 0, 1.0, 1.1)
	for frame in 4:
		await tree.process_frame
		RenderingServer.force_draw()
	var deadline := Time.get_ticks_msec() + 10000
	while DisplayServer.tts_is_speaking() and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	if audio and audio.voice_id != "": DisplayServer.tts_stop()
	if audio:
		audio.player_sfx.stop()
		audio.player_sfx.volume_db = sfx_volume_db
		audio.player_engine.stop()
	gm.launch_site.reset_launch_site()
	stack._update_visual_effects(0.0)
	stack.set_process(true)
	aero.set_process(true)
	for shell in [aero.vapor, aero.bow]: shell.visible = false
	# Draw the unlit pad/HUD combination and each countdown glyph as well.
	for second in range(4, -1, -1):
		gm.hud_controller.show_notification("T−%d / automatic launch sequence" % second, 10.0)
		await tree.process_frame
		RenderingServer.force_draw()
	gm.hud_controller.banner_timer = 0.0
	gm.hud_controller.hide()
	cover.queue_free()
