extends SceneTree
## Round 35 flight probe. Same command on Linux headless and on a real Mac renderer:
## godot --path . --fixed-fps 60 --script tools/perf_flight_probe.gd -- --tier=high --out=docs/round35_baseline_high.json
## Optional: --tier=low|balanced|high|all (default all), --frames=120, --window=844x390.
## Headless has no GPU counters; JSON records null and structural counts separately.

const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const Perf = preload("res://scripts/perf_flight_counters.gd")
const QTS = preload("res://scripts/quality_tier.gd")

var _main: Node = null
var _gm: Node = null
var _stack: Node = null
var _tier_arg: String = "all"
var _out_path: String = "user://round35_probe.json"
var _frames: int = 120
var _window := Vector2i(844, 390)

func _initialize() -> void:
	call_deferred("_run")

func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		var s := str(a)
		if s.begins_with(key + "="):
			return s.substr(key.length() + 1)
	return fallback

func _frames_n(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	_tier_arg = _arg("--tier", "all").to_lower()
	_out_path = _arg("--out", _out_path)
	_frames = maxi(30, int(_arg("--frames", "120")))
	var win := _arg("--window", "844x390").split("x")
	if win.size() == 2:
		_window = Vector2i(int(win[0]), int(win[1]))
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	SettingsStoreScript.load_settings(true)
	await _frames_n(2)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	root.content_scale_size = _window
	root.size = _window
	await _frames_n(4)
	_gm = _main.get_node("GameManager")
	var tiers: Array = [0, 1, 2] if _tier_arg == "all" else [0 if _tier_arg == "low" else (1 if _tier_arg == "balanced" else 2)]
	var rows: Array = []
	for t in tiers:
		await _run_tier(t, rows)
	var headless := DisplayServer.get_name() == "headless"
	var result := {
		"round": 35,
		"godot": Engine.get_version_info().get("string", ""),
		"platform": OS.get_name(),
		"headless": headless,
		"renderer": QTS.renderer_label() if not headless else "headless_dummy",
		"window": [_window.x, _window.y],
		"fixed_fps": 60,
		"frames_per_moment": _frames,
		"gpu_counters_available": not headless,
		"gpu_counter_note": "RenderingServer draw calls and primitives are real only on a renderer with a GPU. Structural counts are mesh inventory in the active tree and are not GPU counters." if headless else "RenderingServer counters are from the active renderer.",
		"rows": rows,
	}
	var text := JSON.stringify(result, "\t", true)
	var f := FileAccess.open(_out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
	for r in rows:
		print("PERF35 tier=%s moment=%s draw_calls=%s primitives=%s structural_draws=%d structural_prims=%d nodes=%d meshes=%d multimeshes=%d hud_us=%.1f deck_us=%.1f plume_us=%.1f sim_us=%.1f allocs=%s" % [
			str(r.tier), str(r.moment), str(r.rendering_info.draw_calls), str(r.rendering_info.primitives),
			int(r.structural.draw_units), int(r.structural.primitives), int(r.tree.node_count), int(r.tree.mesh_instance_3d_visible), int(r.tree.multimesh_instance_3d_visible),
			float(r.paths_us.get("hud_update", 0.0)) + float(r.paths_us.get("hud_draw", 0.0)), float(r.paths_us.get("cloud_deck", 0.0)), float(r.paths_us.get("exhaust", 0.0)), float(r.paths_us.get("flight_sim", 0.0)), str(r.allocs_per_frame)])
	print("PERF35_SAVED " + _out_path)
	_main.queue_free()
	await _frames_n(2)
	quit(0)

func _run_tier(tier: int, rows: Array) -> void:
	QTS.apply(tier, _main, _main.get_node_or_null("UI/Menu"))
	_gm.select_mission("earth_coastal_01")
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Coastal Standard":
			_gm.set_rocket_design(preset)
			break
	await _frames_n(2)
	_gm.start_mission_pre_audio()
	_gm.start_mission_prepare_world()
	_gm.start_mission_spawn_stack()
	_gm.start_mission_activate()
	await _frames_n(8)
	_stack = _gm.get("current_stack")
	if _stack == null or not is_instance_valid(_stack):
		return
	_stack.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_stack.freeze = true
	for moment in [["pad", 5.0, 0.0], ["ascent", 5000.0, 0.85], ["vacuum", 34000.0, 0.85]]:
		await _hold_at(float(moment[1]), float(moment[2]))
		rows.append(await _sample(QTS.tier_label(tier), str(moment[0]), float(moment[1])))

func _hold_at(alt: float, throttle: float) -> void:
	if _stack == null or not is_instance_valid(_stack):
		return
	_stack.freeze = true
	_stack.linear_velocity = Vector3.ZERO
	_stack.angular_velocity = Vector3.ZERO
	_stack.global_position = Vector3(0.0, alt, 0.0)
	if _stack.get("altitude_asl") != null:
		_stack.set("altitude_asl", alt)
	if _stack.get("current_throttle") != null:
		_stack.set("current_throttle", throttle)
	if _stack.get("propellant_mass") != null and float(_stack.get("propellant_mass")) < 1000.0:
		_stack.set("propellant_mass", 10000.0)
	var cam = _gm.get("camera_controller")
	if cam != null and cam.has_method("set_target_vehicle"):
		cam.set_target_vehicle(_stack, "Stack")
	await _frames_n(20)

func _sample(tier_label: String, moment: String, alt: float) -> Dictionary:
	await _frames_n(10)
	Perf.reset()
	Perf.enabled = true
	for i in _frames:
		await process_frame
		Perf.end_frame()
	Perf.enabled = false
	var draws := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var objects := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	var headless := DisplayServer.get_name() == "headless"
	var inv := _inventory(_main)
	var n := maxf(1.0, float(Perf.frames))
	var paths := {}
	var allocs := {}
	for k in Perf.usec.keys():
		paths[str(k)] = snappedf(float(Perf.usec[k]) / n, 0.01)
	for k in Perf.allocs.keys():
		allocs[str(k)] = snappedf(float(Perf.allocs[k]) / n, 0.01)
	return {
		"tier": tier_label,
		"moment": moment,
		"alt_m": alt,
		"frames": Perf.frames,
		"rendering_info": {
			"draw_calls": null if headless else draws,
			"primitives": null if headless else prims,
			"objects": null if headless else objects,
			"source": "unavailable_headless_dummy_renderer" if headless else "RenderingServer",
		},
		"structural": inv.structural,
		"tree": inv.tree,
		"paths_us": paths,
		"allocs_per_frame": allocs,
	}

func _inventory(root_node: Node) -> Dictionary:
	var node_count := 0
	var mi_visible := 0
	var mmi_visible := 0
	var draw_units := 0
	var prims := 0
	var mesh_cache := {}
	var stack: Array = [root_node]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == null or not is_instance_valid(node):
			continue
		node_count += 1
		for c in node.get_children():
			stack.append(c)
		if node is Node3D and not (node as Node3D).is_visible_in_tree():
			continue
		if node is MultiMeshInstance3D:
			var mmi := node as MultiMeshInstance3D
			var mmm: Mesh = mmi.multimesh.mesh if mmi.multimesh != null else null
			if mmi.multimesh != null and mmm != null:
				mmi_visible += 1
				draw_units += 1
				var key := "mm:%d" % mmm.get_instance_id()
				if not mesh_cache.has(key):
					mesh_cache[key] = _mesh_triangles(mmm)
				prims += int(mesh_cache[key]) * mmi.multimesh.instance_count
		elif node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			mi_visible += 1
			draw_units += mi.mesh.get_surface_count()
			var mkey := "m:%d" % mi.mesh.get_instance_id()
			if not mesh_cache.has(mkey):
				mesh_cache[mkey] = _mesh_triangles(mi.mesh)
			prims += int(mesh_cache[mkey])
	return {
		"structural": {"draw_units": draw_units, "primitives": prims, "note": "Visible mesh inventory in the active tree. Not RenderingServer counters."},
		"tree": {"node_count": node_count, "mesh_instance_3d_visible": mi_visible, "multimesh_instance_3d_visible": mmi_visible},
	}

func _mesh_triangles(mesh: Mesh) -> int:
	var faces := mesh.get_faces()
	return faces.size() / 3
