extends SceneTree
## Temp probe: real-display FPS in earth_orbit_01 with Coastal Standard at 844x390.
## Order: High, Balanced, Low, twice; then Balanced@0.80 and Low@0.80 (manual 3D scale).

var _main: Node = null
var _gm = null
var _menu = null
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")

func _initialize() -> void:
	call_deferred("run")

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _measure(tier: int, label: String) -> Dictionary:
	_menu._set_tier(tier)
	await _frames(20)
	var scale := 1.0
	if label.ends_with("@0.80"):
		get_root().scaling_3d_scale = 0.80
		scale = 0.80
	var vp_scale := float(_main.get_viewport().scaling_3d_scale)
	var state0 := ""
	if _gm.staging_manager != null:
		state0 = "%d" % int(_gm.staging_manager.current_state)
	var t0 := Time.get_ticks_usec()
	var frames := 0
	while Time.get_ticks_usec() - t0 < 10000000:
		await process_frame
		frames += 1
	var wall := float(Time.get_ticks_usec() - t0) / 1000000.0
	var state1 := ""
	if _gm.staging_manager != null:
		state1 = "%d" % int(_gm.staging_manager.current_state)
	var res := {
		"label": label, "tier": QualityTier.tier_label(int(QualityTier.current_tier)),
		"frames": frames, "wall_s": snappedf(wall, 0.001),
		"fps": snappedf(float(frames) / wall, 0.01),
		"viewport_scaling_3d_scale": snappedf(vp_scale, 0.001),
		"requested_scale": scale, "state_start": state0, "state_end": state1,
		"game_active": bool(_gm.is_game_active),
	}
	print("FPS_R29 ", JSON.stringify(res))
	return res

func run() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	get_root().content_scale_size = Vector2i(844, 390)
	get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_root().size = Vector2i(844, 390)
	await _frames(6)
	_menu = _main.get_node("UI/Menu")
	_gm = _main.get_node("GameManager")
	_menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(4)
	var design = null
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Coastal Standard":
			design = RocketDesignScript.from_dict(preset.to_dict())
			break
	if design == null:
		print("FPS_R29 ERROR no Coastal Standard preset")
		quit(1)
		return
	_gm.select_mission("earth_orbit_01")
	_gm.set_rocket_design(design)
	EntitlementsScript.set_dev_full_game_unlocked(true)
	print("PROBE pre_start block=", _gm.get_launch_block_reason())
	var started: bool = _gm.start_mission()
	print("FPS_R29 start_mission=", started, " display=", DisplayServer.get_name(), " window=", get_root().size)
	await _frames(8)
	if _menu != null:
		_menu._hide_overlays_for_flight()
	if _gm.hud_controller != null:
		_gm.hud_controller.visible = true
	# Wait for liftoff and real climb: mission state ASCENT (1?) and altitude > 150 m.
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 60000:
		var st := int(_gm.staging_manager.current_state)
		var alt := 0.0
		if is_instance_valid(_gm.current_stack):
			alt = float(_gm.current_stack.altitude_asl)
		if st != int(_gm.staging_manager.MissionState.COUNTDOWN) and st != int(_gm.staging_manager.MissionState.PRELAUNCH) and alt > 150.0:
			break
		await process_frame
	print("FPS_R29 liftoff_wait_s=", snappedf(float(Time.get_ticks_usec() - t0) / 1000000.0, 0.01),
		" state=", int(_gm.staging_manager.current_state),
		" alt=", snappedf(float(_gm.current_stack.altitude_asl) if is_instance_valid(_gm.current_stack) else -1.0, 0.1))
	var out: Array = []
	for pair in [[QualityTier.Tier.HIGH, "High"], [QualityTier.Tier.BALANCED, "Balanced"], [QualityTier.Tier.LOW, "Low"]]:
		out.append(await _measure(int(pair[0]), "r29:%s" % str(pair[1])))
	var f := FileAccess.open("/tmp/r29_logs/fps_r29.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
	print("FPS_R29 done")
	_main.queue_free()
	await _frames(2)
	quit(0)
