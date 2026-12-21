extends Node
## Round 45 fill-budget probe node. Measures at least 600 frames per row after
## 60 warm-up frames. Headless rows report tree counts and no_renderer, never a
## fake FPS. Real-renderer rows fail when frame time or draw calls are missing.

const FillSwitchScript = preload("res://scripts/fill_switches.gd")
const QTS = preload("res://scripts/quality_tier.gd")
const Design = preload("res://scripts/rocket_design.gd")

const SCENE_IDS: Array[String] = [
	"menu_idle", "hangar", "pad_idle_high", "pad_idle_balanced", "pad_idle_low",
	"powered_ascent", "coast_orbit", "near_planet", "map_open",
]
const STATIC_SCENES := ["menu_idle", "hangar", "pad_idle_high", "pad_idle_balanced", "pad_idle_low"]
const GATE_SCENES := ["pad_idle_high", "powered_ascent", "near_planet"]
const GATE_PLAN := {
	"pad_idle_high": ["default", "msaa_off", "fxaa_for_msaa", "hdr_off", "scale_085", "cloud_shell2_off_below_65k", "plume_stepdown_above_3_2k", "radiance_128", "shadows_off_static", "full_look"],
	"powered_ascent": ["default", "msaa_off", "fxaa_for_msaa", "hdr_off", "scale_085", "cloud_shell2_off_below_65k", "plume_stepdown_above_3_2k", "radiance_128", "shadows_off_static", "full_look"],
	"near_planet": ["default", "full_look"],
}

var main: Node = null
var menu: Node = null
var gm: Node = null
var frames_per_row: int = 600
var warmup_frames: int = 60
var _raw_lines: Array = []

func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	for a in args:
		var s := str(a)
		if s.begins_with(key + "="):
			return s.substr(key.length() + 1)
	return fallback

func build_plan(scenes_arg: String, switches_arg: String) -> Dictionary:
	var plan: Dictionary = {}
	if scenes_arg == "gate":
		for s in GATE_SCENES:
			plan[s] = (GATE_PLAN[s] as Array).duplicate()
		return plan
	var scenes: Array = SCENE_IDS.duplicate() if scenes_arg == "" or scenes_arg == "all" else Array(scenes_arg.split(",", false))
	var switches: Array = ["default"]
	if switches_arg == "" or switches_arg == "all":
		switches.append_array(FillSwitchScript.ids())
	elif switches_arg == "default":
		pass
	else:
		for id in switches_arg.split(",", false):
			if str(id) == "default":
				continue
			if not switches.has(str(id)):
				switches.append(str(id))
	for s in scenes:
		plan[str(s)] = switches.duplicate()
	return plan

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _wait_render_frame(real: bool) -> void:
	if real:
		await RenderingServer.frame_post_draw
	else:
		await get_tree().process_frame

func runtime_tier_label() -> String:
	var t := int(QTS.current_tier)
	if t == 0:
		return "Low"
	if t == 1:
		return "Balanced"
	return "High Intel" if bool(QTS.slow_intel_mode) else "High stock"

func _inventory(root_node: Node) -> Dictionary:
	var node_count := 0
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
				draw_units += 1
				var key := "mm:%d" % mmm.get_instance_id()
				if not mesh_cache.has(key):
					mesh_cache[key] = _mesh_triangles(mmm)
				prims += int(mesh_cache[key]) * mmi.multimesh.instance_count
		elif node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			draw_units += mi.mesh.get_surface_count()
			var mkey := "m:%d" % mi.mesh.get_instance_id()
			if not mesh_cache.has(mkey):
				mesh_cache[mkey] = _mesh_triangles(mi.mesh)
			prims += int(mesh_cache[mkey])
	return {"draw_units": draw_units, "primitives": prims, "node_count": node_count}

func _mesh_triangles(mesh: Mesh) -> int:
	return mesh.get_faces().size() / 3

func _median(vals: Array) -> float:
	var a := vals.duplicate()
	a.sort()
	var n := a.size()
	if n == 0:
		return 0.0
	if n % 2 == 1:
		return float(a[n / 2])
	return 0.5 * (float(a[n / 2 - 1]) + float(a[n / 2]))

func _hold_stack(gm_node, stack, alt: float, throttle: float) -> void:
	if stack == null or not is_instance_valid(stack):
		return
	stack.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	stack.freeze = true
	stack.linear_velocity = Vector3.ZERO
	stack.angular_velocity = Vector3.ZERO
	stack.global_position = Vector3(0.0, alt, 0.0)
	if stack.get("altitude_asl") != null:
		stack.set("altitude_asl", alt)
	if stack.get("current_throttle") != null:
		stack.set("current_throttle", throttle)
	if stack.get("propellant_mass") != null and float(stack.get("propellant_mass")) < 1000.0:
		stack.set("propellant_mass", 10000.0)
	var cam = gm_node.get("camera_controller")
	if cam != null and cam.has_method("set_target_vehicle"):
		cam.set_target_vehicle(stack, "Stack")

func _return_to_title() -> void:
	if menu == null or not is_instance_valid(menu):
		return
	if menu.get("_agency") != null and is_instance_valid(menu.get("_agency")) and menu._agency.has_method("exit_agency"):
		menu._agency.exit_agency()
		await _frames(2)
	if gm != null and is_instance_valid(gm) and bool(gm.get("is_game_active")):
		gm.return_to_menu()
		await _frames(4)
	if menu.has_method("show_title"):
		menu.show_title(true)
	await _frames(2)

func _maintain_hold(scene_id: String) -> void:
	if gm == null or not is_instance_valid(gm):
		return
	var st = gm.get("current_stack")
	if st == null or not is_instance_valid(st):
		return
	match scene_id:
		"pad_idle_high", "pad_idle_balanced", "pad_idle_low":
			_hold_stack(gm, st, 5.0, 0.0)
		"powered_ascent":
			_hold_stack(gm, st, 5000.0, 0.85)
		"coast_orbit":
			_hold_stack(gm, st, 34000.0, 0.0)
		"near_planet", "map_open":
			_hold_stack(gm, st, 100000.0, 0.0)

func _start_coastal(alt: float, throttle: float) -> bool:
	menu.show_title(false)
	await _frames(2)
	gm.select_mission("earth_coastal_01")
	for preset in Design.presets():
		if str(preset.design_name) == "Coastal Standard":
			gm.set_rocket_design(preset)
			break
	await _frames(2)
	gm.start_mission_pre_audio()
	gm.start_mission_prepare_world()
	gm.start_mission_spawn_stack()
	gm.start_mission_activate()
	await _frames(8)
	var stack = gm.get("current_stack")
	if stack == null or not is_instance_valid(stack):
		return false
	for i in 16:
		_hold_stack(gm, stack, alt, throttle)
		await get_tree().process_frame
	return true

func _start_orbit(alt: float) -> bool:
	menu.show_title(false)
	await _frames(2)
	gm.select_mission("earth_orbit_01")
	for preset in Design.presets():
		if str(preset.design_name) == "Orbit Runner":
			gm.set_rocket_design(preset)
			break
	await _frames(2)
	gm.start_mission_pre_audio()
	gm.start_mission_prepare_world()
	gm.start_mission_spawn_stack()
	gm.start_mission_activate()
	await _frames(8)
	var stack = gm.get("current_stack")
	if stack == null or not is_instance_valid(stack):
		return false
	for i in 12:
		_hold_stack(gm, stack, alt, 0.0)
		await get_tree().process_frame
	return true

func _setup_scene(scene_id: String) -> bool:
	FillSwitchScript.reset_all()
	await _return_to_title()
	var tier := 2
	if scene_id == "pad_idle_balanced":
		tier = 1
	elif scene_id == "pad_idle_low":
		tier = 0
	QTS.apply(tier, main, menu)
	QTS.probe_mode = true
	await _frames(2)
	match scene_id:
		"menu_idle":
			menu.show_title(true)
			if menu.has_method("_refresh_resume_cards"):
				menu._refresh_resume_cards()
			if menu.has_method("_layout_responsive"):
				menu._layout_responsive()
			await _frames(8)
			return true
		"hangar":
			menu.show_title(false)
			menu._open_editor("mission_control")
			await _frames(5)
			if menu.get("_agency") != null and is_instance_valid(menu.get("_agency")):
				if menu._agency.has_method("skip_transition"):
					menu._agency.skip_transition()
				await _frames(3)
				var scene = menu._agency.editor.scene if menu._agency.editor != null else null
				if scene != null and scene.has_method("base_camera_pose"):
					var base: Dictionary = scene.base_camera_pose()
					scene.set_camera_pose(base.get("position", Vector3.ZERO), base.get("target", Vector3.ZERO))
			await _frames(10)
			return true
		"pad_idle_high":
			return await _start_coastal(5.0, 0.0)
		"pad_idle_balanced":
			return await _start_coastal(5.0, 0.0)
		"pad_idle_low":
			return await _start_coastal(5.0, 0.0)
		"powered_ascent":
			return await _start_coastal(5000.0, 0.85)
		"coast_orbit":
			return await _start_coastal(34000.0, 0.0)
		"near_planet":
			return await _start_orbit(100000.0)
		"map_open":
			var ok := await _start_orbit(100000.0)
			if not ok:
				return false
			if gm.get("hud_controller") != null:
				var hc = gm.hud_controller
				if hc.has_method("is_orbit_map_open") and not bool(hc.is_orbit_map_open()):
					hc.toggle_orbit_map()
			for i in 10:
				_maintain_hold("map_open")
				await get_tree().process_frame
			return true
	return false

func _base_row(scene_id: String, switch_id: String, static_scene: bool) -> Dictionary:
	return {
		"scene": scene_id, "switch": switch_id, "switches": switch_id if switch_id != "default" else "default",
		"tier": runtime_tier_label(), "renderer": "no_renderer", "headless": true,
		"static_scene": static_scene, "frames": 0, "warmup_frames": warmup_frames,
		"median_ms": null, "worst_ms": null, "one_percent_low_ms": null, "fps": null,
		"draw_calls": null, "primitives": null, "counters_source": "tree_counts_no_renderer",
		"tree_draw_units": 0, "tree_primitives": 0, "tree_nodes": 0,
		"not_comparable": false, "not_comparable_reason": "",
		"flip_changed": false, "restore_ok": true, "state_equal_after_restore": true, "tree_equal_after_restore": true,
		"ok": false, "status": "not_measured", "error": "",
	}

func _sample_row(scene_id: String, switch_id: String, static_scene: bool) -> Dictionary:
	var row := _base_row(scene_id, switch_id, static_scene)
	var real := DisplayServer.get_name() != "headless"
	row.headless = not real
	row.renderer = QTS.renderer_label() if real else "no_renderer"
	var warm := maxi(0, warmup_frames)
	var total := maxi(1, frames_per_row)
	for i in warm:
		_maintain_hold(scene_id)
		await _wait_render_frame(real)
	var times: Array = []
	var draws: Array = []
	var prims: Array = []
	var objs: Array = []
	var prev := Time.get_ticks_usec()
	for i in total:
		_maintain_hold(scene_id)
		await _wait_render_frame(real)
		var now := Time.get_ticks_usec()
		var dt_ms := float(now - prev) / 1000.0
		prev = now
		if dt_ms > 0.0:
			times.append(dt_ms)
		if real:
			draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
			prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
			objs.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)))
	var inv := _inventory(main)
	row.tree_draw_units = int(inv.draw_units)
	row.tree_primitives = int(inv.primitives)
	row.tree_nodes = int(inv.node_count)
	row.frames = times.size()
	if times.is_empty():
		row.error = "no frame time"
		row.status = "failed_no_frame_time"
		return row
	var sorted := times.duplicate()
	sorted.sort()
	row.median_ms = snappedf(float(_median(times)), 0.001)
	row.worst_ms = snappedf(float(sorted[sorted.size() - 1]), 0.001)
	var low_n := maxi(1, int(ceil(float(times.size()) * 0.01)))
	var slow_sum := 0.0
	for i in low_n:
		slow_sum += float(sorted[sorted.size() - 1 - i])
	row.one_percent_low_ms = snappedf(slow_sum / float(low_n), 0.001)
	if real:
		var sum_ms := 0.0
		for t in times:
			sum_ms += float(t)
		row.fps = snappedf(1000.0 * float(times.size()) / maxf(0.0001, sum_ms), 0.01)
		var dmean := 0.0
		for d in draws:
			dmean += float(d)
		dmean /= float(maxi(1, draws.size()))
		var pmean := 0.0
		for p in prims:
			pmean += float(p)
		pmean /= float(maxi(1, prims.size()))
		var omean := 0.0
		for o in objs:
			omean += float(o)
		omean /= float(maxi(1, objs.size()))
		row.draw_calls = snappedf(dmean, 0.01)
		row.primitives = snappedf(pmean, 0.01)
		row["objects"] = snappedf(omean, 0.01)
		row.counters_source = "RenderingServer"
		row.status = "ok"
		row.ok = true
		if times.size() < frames_per_row:
			row.ok = false
			row.status = "failed_short_frames"
			row.error = "measured frames %d < %d" % [times.size(), frames_per_row]
		elif float(row.median_ms) <= 0.0 or row.fps == null:
			row.ok = false
			row.status = "failed_no_frame_time"
			row.error = "no frame time"
		elif row.draw_calls == null or float(row.draw_calls) <= 0.0:
			row.ok = false
			row.status = "failed_no_draw_calls"
			row.error = "no draw calls on real renderer"
		elif row.primitives == null or float(row.primitives) <= 0.0:
			row.ok = false
			row.status = "failed_no_primitives"
			row.error = "no primitives on real renderer"
	else:
		row.fps = null
		row.draw_calls = inv.draw_units
		row.primitives = inv.primitives
		row.counters_source = "tree_counts_no_renderer"
		row.status = "ok_headless"
		row.ok = times.size() >= frames_per_row
		if not row.ok:
			row.error = "measured frames %d < %d" % [times.size(), frames_per_row]
	return row

func _fmt_num(v, digits: int = 2) -> String:
	if v == null:
		return "null"
	return str(snappedf(float(v), pow(10.0, -digits)))

func row_raw_line(row: Dictionary) -> String:
	return "R45_FILL scene=%s switch=%s tier=\"%s\" switches=%s renderer=%s frames=%d warmup=%d median_ms=%s worst_ms=%s low1_ms=%s fps=%s draw_calls=%s primitives=%s counters=%s comparable=%s not_comparable=%s status=%s restore_ok=%s state_equal=%s tree_equal=%s error=\"%s\"" % [
		str(row.scene), str(row.switch), str(row.tier), str(row.switches),
		str(row.renderer), int(row.frames), int(row.warmup_frames),
		_fmt_num(row.median_ms, 3), _fmt_num(row.worst_ms, 3), _fmt_num(row.one_percent_low_ms, 3),
		"no_renderer" if row.fps == null else _fmt_num(row.fps, 2),
		_fmt_num(row.draw_calls, 2), _fmt_num(row.primitives, 2), str(row.counters_source),
		"no" if bool(row.not_comparable) else "yes", "yes" if bool(row.not_comparable) else "no",
		str(row.status), str(row.restore_ok), str(row.state_equal_after_restore), str(row.get("tree_equal_after_restore", true)), str(row.error),
	]

func row_summary_line(row: Dictionary) -> String:
	return "R45_SUMMARY scene=%s switch=%s tier=\"%s\" fps=%s median_ms=%s draw_calls=%s primitives=%s" % [
		str(row.scene), str(row.switch), str(row.tier),
		"no_renderer" if row.fps == null else _fmt_num(row.fps, 2),
		_fmt_num(row.median_ms, 3), _fmt_num(row.draw_calls, 2), _fmt_num(row.primitives, 2),
	]

func _sort_rows(rows: Array) -> Array:
	var a := rows.duplicate()
	a.sort_custom(func(x, y):
		var fx = x.get("fps")
		var fy = y.get("fps")
		if fx != null and fy != null:
			if not is_equal_approx(float(fx), float(fy)):
				return float(fx) > float(fy)
		elif fx != null and fy == null:
			return true
		elif fx == null and fy != null:
			return false
		elif fx == null and fy == null:
			var mx = x.get("median_ms")
			var my = y.get("median_ms")
			if mx != null and my != null and not is_equal_approx(float(mx), float(my)):
				return float(mx) < float(my)
		var kx := "%s|%s" % [str(x.get("scene", "")), str(x.get("switch", ""))]
		var ky := "%s|%s" % [str(y.get("scene", "")), str(y.get("switch", ""))]
		return kx < ky)
	return a

func run_plan(plan: Dictionary, p_frames: int = 600, p_warmup: int = 60) -> Dictionary:
	frames_per_row = maxi(1, p_frames)
	warmup_frames = maxi(0, p_warmup)
	_raw_lines = []
	var rows: Array = []
	var errors: Array = []
	if main == null or not is_instance_valid(main):
		return {"ok": false, "error": "probe needs a live main scene", "rows": [], "raw_lines": [], "summary_block": [], "failed_rows": ["probe: no main scene"], "renderer": "no_renderer", "headless": DisplayServer.get_name() == "headless", "tier": runtime_tier_label(), "gpu_path": QTS.detect_gpu_path(), "frames_per_row": frames_per_row, "warmup_frames": warmup_frames}
	menu = main.get_node_or_null("UI/Menu")
	gm = main.get_node_or_null("GameManager")
	if menu == null or gm == null:
		return {"ok": false, "error": "probe needs menu and GameManager", "rows": [], "raw_lines": [], "summary_block": [], "failed_rows": ["probe: no menu or GameManager"], "renderer": "no_renderer", "headless": DisplayServer.get_name() == "headless", "tier": runtime_tier_label(), "gpu_path": QTS.detect_gpu_path(), "frames_per_row": frames_per_row, "warmup_frames": warmup_frames}
	for scene_raw in plan.keys():
		var scene_id := str(scene_raw)
		if not SCENE_IDS.has(scene_id):
			for sw in plan[scene_raw]:
				var bad := _base_row(scene_id, str(sw), false)
				bad.error = "Unknown scene: " + scene_id
				bad.status = "failed_scene_setup"
				rows.append(bad)
				errors.append("%s/%s: %s" % [scene_id, str(sw), bad.error])
			continue
		var setup_ok := false
		var setup_err := ""
		var res = await _setup_scene(scene_id)
		setup_ok = bool(res) if not (res is Dictionary) else bool(res.get("ok", false))
		if not setup_ok:
			setup_err = "scene setup failed"
		if not setup_ok:
			for sw in plan[scene_raw]:
				var failrow := _base_row(scene_id, str(sw), STATIC_SCENES.has(scene_id))
				failrow.error = setup_err
				failrow.status = "failed_scene_setup"
				failrow.frames = 0
				rows.append(failrow)
				errors.append("%s/%s: %s" % [scene_id, str(sw), setup_err])
				_raw_lines.append(row_raw_line(failrow))
			continue
		var switches: Array = plan[scene_raw]
		var ordered: Array = []
		if switches.has("default"):
			ordered.append("default")
		for sw in switches:
			if str(sw) != "default":
				ordered.append(str(sw))
		for sw_raw in ordered:
			var sw := str(sw_raw)
			var static_scene := STATIC_SCENES.has(scene_id)
			var row: Dictionary = {}
			if sw == "default":
				row = await _sample_row(scene_id, "default", static_scene)
				row.switches = "default"
				row.tier = runtime_tier_label()
			else:
				if not FillSwitchScript.is_known(sw):
					row = _base_row(scene_id, sw, static_scene)
					row.error = "missing switch: " + sw
					row.status = "failed_missing_switch"
					rows.append(row)
					errors.append("%s/%s: %s" % [scene_id, sw, row.error])
					_raw_lines.append(row_raw_line(row))
					continue
				var before := FillSwitchScript.capture_state(main)
				var applied := FillSwitchScript.apply_switch(sw, main, menu, static_scene)
				if not bool(applied.get("ok", false)):
					row = _base_row(scene_id, sw, static_scene)
					row.error = str(applied.get("error", "apply failed"))
					row.status = "failed_switch_apply"
					rows.append(row)
					errors.append("%s/%s: %s" % [scene_id, sw, row.error])
					_raw_lines.append(row_raw_line(row))
					continue
				row.flip_changed = not FillSwitchScript.states_equal(before, applied.after_state)
				await _frames(2)
				row = await _sample_row(scene_id, sw, static_scene)
				var restored := FillSwitchScript.restore_snapshot(applied.snapshot, main)
				row.restore_ok = true
				row.state_equal_after_restore = FillSwitchScript.settings_equal(before, restored)
				row.tree_equal_after_restore = str(before.get("tree", "")) == str(restored.get("tree", ""))
				if not bool(row.state_equal_after_restore):
					row.ok = false
					row.error = ((str(row.error) + "; ") if str(row.error) != "" else "") + "settings changed after restore"
					row.status = "failed_restore"
			rows.append(row)
			_raw_lines.append(row_raw_line(row))
			print(_raw_lines[_raw_lines.size() - 1])
	# Comparability against the default row for the same scene.
	var defaults := {}
	for r in rows:
		if str(r.switch) == "default":
			defaults[str(r.scene)] = r
	for r in rows:
		var d = defaults.get(str(r.scene))
		if d == null:
			r.not_comparable = true
			r.not_comparable_reason = "no default row for this scene"
		elif str(r.tier) != str(d.tier):
			r.not_comparable = true
			r.not_comparable_reason = "tier %s differs from default row tier %s" % [str(r.tier), str(d.tier)]
		else:
			r.not_comparable = false
			r.not_comparable_reason = ""
	var failed_rows: Array = []
	for r in rows:
		if not bool(r.ok):
			failed_rows.append("%s/%s: %s" % [str(r.scene), str(r.switch), str(r.error) if str(r.error) != "" else str(r.status)])
		elif bool(r.not_comparable):
			pass
	var sorted := _sort_rows(rows)
	var block: Array = []
	for r in sorted:
		block.append(row_summary_line(r))
	for fr in failed_rows:
		print("R45_FILL_FAILED row=" + str(fr))
	print("R45_FILL_BLOCK_BEGIN")
	for line in block:
		print(str(line))
	print("R45_FILL_BLOCK_END")
	return {
		"ok": failed_rows.is_empty(),
		"error": "" if failed_rows.is_empty() else str(failed_rows[0]),
		"rows": rows, "raw_lines": _raw_lines, "summary_block": block,
		"failed_rows": failed_rows, "errors": errors,
		"frames_per_row": frames_per_row, "warmup_frames": warmup_frames,
		"renderer": QTS.renderer_label() if DisplayServer.get_name() != "headless" else "no_renderer",
		"headless": DisplayServer.get_name() == "headless",
		"tier": runtime_tier_label(),
		"gpu_path": QTS.detect_gpu_path(),
	}
