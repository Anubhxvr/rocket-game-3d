extends SceneTree
## Round 36 Mac evidence gate.
## Mac command (from the repo root):
##   /Applications/Godot.app/Contents/MacOS/Godot --path . --script tools/mac_gate.gd
## Cloud dry-run (no renderer, no measured FPS):
##   godot --headless --path . --script tools/mac_gate.gd -- --dry-run --out=docs/mac_gate_dry_run.json
## Real capture needs macOS and a real Metal renderer. Children run in a temporary
## project copy with its own user data folder. The real user:// folder is not used.

const Core = preload("res://tools/mac_gate_core.gd")
const QTS = preload("res://scripts/quality_tier.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const FillProbeScript = preload("res://scripts/fill_budget_probe.gd")
const FillSwitchScript = preload("res://scripts/fill_switches.gd")
## Round 53: preload these so the coordinator parses without a project class cache.
const BootTimingScript = preload("res://scripts/boot_timing.gd")
const LoadingTraceScript = preload("res://scripts/loading_trace.gd")

var args: Dictionary = {}
var _is_child := false
var _child_role := ""
var _run_started_ms := 0
var _cache_fix: Dictionary = {}

func _initialize() -> void:
	_run_started_ms = Time.get_ticks_msec()
	call_deferred("_start")

func _abs_path(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	if p.is_absolute_path():
		return p
	return ProjectSettings.globalize_path("res://").path_join(p)

func _display_path(p: String) -> String:
	var root_abs := ProjectSettings.globalize_path("res://")
	var ap := _abs_path(p)
	if ap.begins_with(root_abs):
		return ap.substr(root_abs.length())
	if p.begins_with("res://"):
		return p.substr(6)
	return p

func _now_date() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]

func _now_time_key() -> String:
	var t := Time.get_time_dict_from_system()
	return "%02d%02d%02d" % [int(t.hour), int(t.minute), int(t.second)]

func _iso_now() -> String:
	var d := Time.get_datetime_dict_from_system(true)
	return "%04d-%02d-%02dT%02d:%02d:%02dZ" % [int(d.year), int(d.month), int(d.day), int(d.hour), int(d.minute), int(d.second)]

func _write_json(path_abs: String, data: Dictionary) -> bool:
	var dir := path_abs.get_base_dir()
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK and err != ERR_ALREADY_EXISTS:
		return false
	var f := FileAccess.open(path_abs, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t", true))
	f.close()
	return true

func _read_json(path_abs: String) -> Dictionary:
	if not FileAccess.file_exists(path_abs):
		return {}
	var txt := FileAccess.get_file_as_string(path_abs)
	var parsed = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}

func _start() -> void:
	args = Core.parse_args(OS.get_cmdline_user_args(), ProjectSettings.globalize_path("res://"))
	if not bool(args.ok):
		printerr("MAC_GATE_ARG_ERROR " + str(args.error))
		quit(2)
		return
	_is_child = str(args.role) != "coordinator"
	_child_role = str(args.role)
	if _is_child:
		await _run_child()
		return
	var date_key := _now_date()
	var time_key := _now_time_key()
	var run_id := "%s_%s_%d" % [date_key, time_key, OS.get_process_id()]
	if str(args.run_id) != "":
		run_id = str(args.run_id)
	var dry: bool = bool(args.dry_run)
	var out_arg := str(args.out)
	if out_arg == "":
		out_arg = "res://docs/mac_gate_dry_run.json" if dry else Core.default_report_res(date_key)
	var shots_arg := str(args.screenshots_dir)
	if shots_arg == "":
		shots_arg = Core.default_shots_res(date_key, time_key)
	shots_arg = _abs_path(shots_arg)
	if not shots_arg.ends_with("/"):
		shots_arg += "/"
	_cache_fix = await _ensure_script_class_cache(ProjectSettings.globalize_path("res://"))
	if not bool(_cache_fix.get("ok", false)):
		var cache_reason := "script class cache refresh failed: " + str(_cache_fix.get("reason", "unknown"))
		printerr("MAC_GATE_CACHE_FAILED " + cache_reason)
		var small_cache := Core.build_failure_result(run_id, _iso_now(), "script_class_cache", cache_reason)
		small_cache["script_cache"] = _cache_fix
		_write_json(_abs_path(out_arg), small_cache)
		quit(2)
		return
	if dry:
		await _run_dry_run(out_arg, shots_arg, run_id, date_key)
		return
	if OS.get_name() != "macOS":
		printerr("MAC_GATE_NEEDS_MACOS Real capture needs macOS and Metal. Use --dry-run in the cloud.")
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		printerr("MAC_GATE_NEEDS_RENDERER Real capture needs a real renderer. Do not pass --headless. Use --dry-run for plumbing checks.")
		quit(2)
		return
	await _run_coordinator(out_arg, shots_arg, run_id, date_key)

# ------------------------------------------------------------------ script class cache

## Round 53: detect a missing or stale script class cache before any script or
## scene is used, then refresh it with a headless import. The import writes only
## the ignored .godot cache; no tracked file is changed.
func _copy_missing_sidecars(src_root: String, dst_root: String) -> int:
	var copied := 0
	var stack: Array = [""]
	while not stack.is_empty():
		var rel: String = str(stack.pop_back())
		var sd := DirAccess.open(src_root.path_join(rel) if rel != "" else src_root)
		if sd == null:
			continue
		sd.list_dir_begin()
		var nm := sd.get_next()
		while nm != "":
			if nm != "." and nm != ".." and nm != ".godot" and nm != ".git":
				var child_rel := nm if rel == "" else rel.path_join(nm)
				var sp := src_root.path_join(child_rel)
				if sd.current_is_dir():
					stack.append(child_rel)
				elif nm.ends_with(".import") or nm.ends_with(".uid"):
					var dp := dst_root.path_join(child_rel)
					if not FileAccess.file_exists(dp):
						DirAccess.make_dir_recursive_absolute(dp.get_base_dir())
						if DirAccess.copy_absolute(sp, dp) == OK:
							copied += 1
			nm = sd.get_next()
		sd.list_dir_end()
	return copied

## Round 53: detect a missing or stale script class cache before any script or
## scene is used, then refresh it in a temporary project copy with a headless
## import. Only the ignored .godot cache and missing .import/.uid sidecars come
## back; every tracked project file stays untouched.
func _ensure_script_class_cache(project_root: String) -> Dictionary:
	var before: Dictionary = Core.script_class_cache_status(project_root)
	if bool(before.get("ok", false)):
		return {"ok": true, "stale": false, "refreshed": false, "before": before, "after": before, "command": [], "reason": ""}
	print("MAC_GATE script class cache stale: %s; refreshing with headless import in a temporary copy." % str(before.get("reason", "")))
	var tmp_root := OS.get_temp_dir().path_join("aether_mac_gate_cache_%d" % Time.get_ticks_msec())
	_cleanup_dir(tmp_root)
	DirAccess.make_dir_recursive_absolute(tmp_root)
	var excludes := [".git", ".godot", "build", "docs", "tests", "addons"]
	var cp := _copy_tree(project_root, tmp_root, excludes)
	if not bool(cp.ok):
		_cleanup_dir(tmp_root)
		var err_reason := "cache refresh copy failed: " + str(cp.error)
		return {"ok": false, "stale": true, "refreshed": false, "before": before, "after": before, "command": [], "reason": err_reason, "error": err_reason}
	var argv: Array = ["--headless", "--path", tmp_root, "--import"]
	var imp := await _run_raw_process(argv, Core.stage_limit_for("sandbox_import"))
	var tmp_status: Dictionary = Core.script_class_cache_status(tmp_root)
	var ok: bool = bool(imp.ok) and bool(tmp_status.get("ok", false))
	var sidecars := 0
	if ok:
		var cache_src := tmp_root.path_join(".godot")
		var cache_dst := project_root.path_join(".godot")
		_cleanup_dir(cache_dst)
		var cc := _copy_tree(cache_src, cache_dst, [])
		if not bool(cc.ok):
			ok = false
			imp["error"] = "cache copy back failed: " + str(cc.error)
		else:
			sidecars = _copy_missing_sidecars(tmp_root, project_root)
	_cleanup_dir(tmp_root)
	var after: Dictionary = Core.script_class_cache_status(project_root)
	ok = ok and bool(after.get("ok", false))
	var reason := ""
	if not bool(imp.ok):
		reason = str(imp.error)
	elif not bool(tmp_status.get("ok", false)):
		reason = str(tmp_status.get("reason", "cache still stale after import"))
	elif not ok:
		reason = "cache could not be copied back into the project"
	if ok:
		print("MAC_GATE script class cache refreshed with headless import (sidecars copied: %d)." % sidecars)
	return {"ok": ok, "stale": true, "refreshed": ok, "before": before, "after": after, "command": argv, "exit_code": int(imp.get("exit_code", -1)), "elapsed_sec": float(imp.get("elapsed_sec", 0.0)), "sidecars": sidecars, "reason": reason, "error": reason}

# ------------------------------------------------------------------ dry run

func _sha256_file(path_abs: String) -> String:
	if not FileAccess.file_exists(path_abs):
		return ""
	return FileAccess.get_sha256(path_abs)

func _check_scene(path: String, required_nodes: Array) -> Dictionary:
	var entry := {"path": path, "loaded": false, "instantiated": false, "nodes": {}, "error": ""}
	if not ResourceLoader.exists(path):
		entry.error = "missing scene"
		return entry
	var ps = load(path)
	if ps == null or not (ps is PackedScene):
		entry.error = "scene did not load"
		return entry
	entry.loaded = true
	var inst = (ps as PackedScene).instantiate()
	if inst == null:
		entry.error = "scene did not instantiate"
		return entry
	entry.instantiated = true
	for np in required_nodes:
		entry.nodes[str(np)] = inst.get_node_or_null(NodePath(str(np))) != null
	inst.free()
	return entry

func _run_dry_run(out_arg: String, shots_abs: String, run_id: String, date_key: String) -> void:
	print("MAC_GATE stage 1/1 dry-run: validate arguments, tiers, paths, scenes, shots and output.")
	var result := _base_result(run_id, date_key, true, out_arg, shots_abs)
	result["schemas"] = {
		"mac_gate_core": _sha256_file(ProjectSettings.globalize_path("res://tools/mac_gate_core.gd")),
		"mac_gate": _sha256_file(ProjectSettings.globalize_path("res://tools/mac_gate.gd")),
	}
	result["script_cache"] = _cache_fix
	result["dry_run_checks"] = {
		"arguments_valid": true,
		"tier_count": Core.TIERS.size(),
		"tier_ids": _tier_ids(),
		"screenshots_expected": Core.SCREENS.size() * Core.SHOT_SIZES.size(),
		"output_write_ok": false,
		"screenshot_folder_write_ok": false,
		"scenes": [],
		"errors": [],
	}
	var fargv: Array = Core.child_args("fill-child", shots_abs.path_join(".dry_run_fill_child.json"), {"launch_wall": 1766233200.125, "sandbox_id": "AetherMacGateSandbox_dryrun"})
	var fparsed: Dictionary = Core.parse_args(PackedStringArray(fargv), ProjectSettings.globalize_path("res://"))
	result.dry_run_checks["fill_contract"] = {
		"role": "fill-child", "argv": fargv, "parsed_ok": bool(fparsed.ok), "parse_error": str(fparsed.error),
		"child_started": false, "limit_sec": Core.FILL_LIMIT_SEC, "frames_per_row": Core.FILL_FRAMES,
		"warmup_frames": Core.FILL_WARMUP, "expected_rows": Core.fill_expected_rows(),
	}
	if not bool(fparsed.ok) or str(fparsed.role) != "fill-child":
		result.dry_run_checks.errors.append("fill-child argument contract rejected: " + str(fparsed.error))
	var scenes: Array = result.dry_run_checks.scenes
	scenes.append(_check_scene("res://scenes/main.tscn", ["GameManager", "CloudSystem", "WorldEnvironment", "UI/Menu", "UI/HUD"]))
	scenes.append(_check_scene("res://scenes/boot.tscn", ["."]))
	scenes.append(_check_scene("res://scenes/space_agency.tscn", ["AgencySet"]))
	for s in scenes:
		if not bool(s.instantiated):
			result.dry_run_checks.errors.append(str(s.path) + ": " + str(s.error))
		else:
			for k in s.nodes.keys():
				if not bool(s.nodes[k]):
					result.dry_run_checks.errors.append("%s missing node %s" % [str(s.path), str(k)])
	var make_err := DirAccess.make_dir_recursive_absolute(shots_abs)
	var write_probe := shots_abs.path_join(".dry_run_write_probe")
	var pf := FileAccess.open(write_probe, FileAccess.WRITE)
	if pf != null:
		pf.store_string("dry-run path check\n")
		pf.close()
		result.dry_run_checks.screenshot_folder_write_ok = true
		DirAccess.remove_absolute(write_probe)
	elif make_err != OK and make_err != ERR_ALREADY_EXISTS:
		result.dry_run_checks.errors.append("cannot create screenshot folder")
	var out_abs := _abs_path(out_arg)
	var pre_err := DirAccess.make_dir_recursive_absolute(out_abs.get_base_dir())
	if pre_err != OK and pre_err != ERR_ALREADY_EXISTS:
		result.dry_run_checks.errors.append("cannot create output folder")
	# JSON write itself is the final check; add its status to the summary after writing once.
	result["summary"] = Core.build_summary([], _display_path(out_arg), _display_rel_shots(shots_abs), false, true)
	result["summary"]["dry_run"] = true
	result["summary"]["note"] = "DRY RUN only. No FPS, GPU counter, pixel or startup value was measured."
	var dry_errors: Array = result.dry_run_checks.errors
	result["ok"] = dry_errors.is_empty()
	result["errors"] = dry_errors.duplicate()
	if not dry_errors.is_empty():
		result["failed_stage"] = "dry_run"
		result["reason"] = str(dry_errors[0])
	if not _write_json(out_abs, result):
		printerr("MAC_GATE_DRY_RUN_WRITE_FAILED " + out_abs)
		quit(2)
		return
	var verify := _read_json(out_abs)
	if verify.is_empty():
		printerr("MAC_GATE_DRY_RUN_READBACK_FAILED " + out_abs)
		quit(2)
		return
	result.dry_run_checks.output_write_ok = true
	result.dry_run_checks["output_readback_ok"] = true
	_write_json(out_abs, result)
	print("MAC_GATE dry-run: tiers=%d perf_rows=%d shots=%d scenes=%d errors=%d" % [Core.TIERS.size(), (result.perf as Array).size(), (result.screenshots.shots as Array).size(), scenes.size(), dry_errors.size()])
	print("MAC_GATE dry-run: no real FPS, GPU counters, pixels or startup timings were measured.")
	if not dry_errors.is_empty():
		print("MAC_GATE_FAILED stage=dry_run reason=" + str(dry_errors[0]))
	_print_paths_and_done(result, out_abs, shots_abs)
	quit(0 if dry_errors.is_empty() else 2)

func _tier_ids() -> Array:
	var out: Array = []
	for t in Core.TIERS:
		out.append(str(t.id))
	return out

func _display_rel_shots(shots_abs: String) -> String:
	var p := _display_path(shots_abs)
	return p if p.ends_with("/") else p + "/"

func _base_result(run_id: String, date_key: String, dry: bool, out_arg: String, shots_abs: String) -> Dictionary:
	var headless := DisplayServer.get_name() == "headless"
	var tiers: Array = []
	for t in Core.TIERS:
		tiers.append({
			"id": str(t.id), "label": str(t.label), "meaning": str(t.meaning),
			"tier": int(t.tier), "force_full_gpu_path": bool(t.force_full),
			"requires_intel": bool(t.requires_intel),
			"settings": (t.planned_settings as Dictionary).duplicate(true),
			"settings_source": "planned_not_measured",
		})
	var perf: Array = []
	for t in Core.TIERS:
		for m in Core.MOMENTS:
			perf.append(_null_row(t, m, "dry_run" if dry else "not_measured"))
	var boot_runs: Array = []
	for i in 3:
		boot_runs.append({
			"run": i + 1, "ok": false, "status": "dry_run" if dry else "not_measured",
			"process_start_to_title_ms": null, "title_to_first_playable_ms": null,
			"launch_path": "campaign_fly", "launch_request_to_mission_ready_ms": null,
			"stack_spawn_count": null, "cloud_shell_rebuilds": null, "loader_process_waits": null, "loader_post_draw_waits": null,
			"error": "",
		})
	var folder_display := _display_rel_shots(shots_abs)
	var shots: Array = []
	for s in Core.screenshot_entries(folder_display):
		var e: Dictionary = (s as Dictionary).duplicate(true)
		e["captured"] = false
		e["captured_width"] = null
		e["captured_height"] = null
		e["sha256"] = ""
		e["mean_luma"] = null
		e["std_luma"] = null
		e["sampled_unique_colors"] = null
		e["error"] = ""
		shots.append(e)
	var result := {
		"round": Core.ROUND,
		"schema_version": 1,
		"tool": "tools/mac_gate.gd",
		"mode": "dry_run" if dry else "mac_real",
		"run_id": run_id,
		"date": date_key,
		"generated_at": _iso_now(),
		"platform": {
			"os": OS.get_name(), "os_version": OS.get_version(),
			"godot": str(Engine.get_version_info().get("string", "")),
			"headless": headless, "display_server": DisplayServer.get_name(),
			"renderer_name": "headless_dummy" if headless else QTS.renderer_label(),
			"driver": "none" if headless else QTS.driver_label(),
			"adapter_vendor": "" if headless else str(RenderingServer.get_video_adapter_vendor()),
			"adapter_name": "" if headless else str(RenderingServer.get_video_adapter_name()),
			"processor": OS.get_processor_name(),
			"gpu_path_detected": QTS.detect_gpu_path(),
		},
		"evidence_scope": {
			"real_renderer": false if dry else true,
			"real_gpu_counters": false if dry else true,
			"real_pixels": false if dry else true,
			"metal_code_proven": false,
			"mac_run_proven": false,
			"note": "DRY RUN: plumbing only. It proves no Metal, GPU counter, pixel or startup number." if dry else "Captured on a Mac with a real renderer. Real Metal paths are not proven in the cloud and stay unproven until this report exists.",
		},
		"method": {
			"benchmark_window": "%dx%d" % [Core.BENCH_SIZE[0], Core.BENCH_SIZE[1]],
			"scripted_flight": {"mission": "earth_coastal_01", "rocket": "Coastal Standard", "source": "same four start steps and hold positions as tools/perf_flight_probe.gd"},
			"moments": Core.MOMENTS.duplicate(true),
			"warmup_sec": Core.WARMUP_SEC, "sample_sec": Core.SAMPLE_SEC,
			"avg_fps": "frame count divided by total measured time",
			"one_percent_low_fps": "1000 divided by the mean of the slowest ceil(1% of frames) frame times",
			"worst_frame_ms": "largest measured frame interval",
			"median_frame_ms": "middle frame interval",
			"vsync": "disabled inside the perf child during measurement",
			"adaptive_scaling": "disabled with QualityTier.probe_mode during every perf row",
			"focus": "window moved to foreground before each row; any focus loss makes the row invalid",
			"sandbox": "temporary project copy with its own custom user folder; real user:// is not used",
			"stage_limits_sec": Core.stage_limits(),
			"instrument_note": "Fixed performance numbers and GPU counters are real only when mode is mac_real.",
		},
		"tiers": tiers,
		"perf": perf,
		"startup": {
			"method": "three separate cold child processes with an empty sandbox user profile; process start to drawn title, then the real Campaign FLY path (Campaign step 1 primary button) to the first drawn playable flight frame",
			"launch_path": "campaign_fly",
			"runs": boot_runs,
			"valid_runs": 0,
			"median_process_start_to_title_ms": null,
			"median_title_to_first_playable_ms": null,
			"median_launch_request_to_mission_ready_ms": null,
			"median_launch_stack_spawns": null,
			"median_cloud_shell_rebuilds": null,
			"median_loader_process_waits": null,
			"median_loader_post_draw_waits": null,
			"boot_timing": {},
		},
		"fill_budget": {
			"mode": "dry_run" if dry else "not_measured",
			"note": "DRY RUN only: fill rows are not measured and no child was started." if dry else "Round 45 fill-budget probe rows.",
			"frames_per_row": Core.FILL_FRAMES, "warmup_frames": Core.FILL_WARMUP,
			"limit_sec": Core.FILL_LIMIT_SEC,
			"planned_rows": Core.fill_expected_rows(),
			"rows": [], "raw_lines": [], "summary_block": [], "failed_rows": [],
		},
		"screenshots": {
			"folder": folder_display,
			"sizes": ["844x390", "1280x720", "1565x720"],
			"screens": Core.SCREENS.duplicate(),
			"profile": "stock High look",
			"capture_method": "viewport texture, no resize",
			"shots": shots,
			"captured_count": 0,
			"failed_count": 0,
		},
		"limits": Core.stage_limits(),
		"summary": {},
	}
	return result

func _null_row(tier: Dictionary, moment: Dictionary, reason: String, applicable: bool = true) -> Dictionary:
	return {
		"tier": str(tier.id), "tier_label": str(tier.label),
		"moment": str(moment.id), "alt_m": float(moment.alt_m), "throttle": float(moment.throttle),
		"applicable": applicable, "real_measurement": false, "valid": false,
		"error": reason,
		"warmup_sec": Core.WARMUP_SEC, "sample_sec": Core.SAMPLE_SEC,
		"frames": 0, "elapsed_sec": null,
		"avg_fps": null, "one_percent_low_fps": null, "worst_frame_ms": null, "median_frame_ms": null,
		"focus": {"samples": 0, "focused_samples": 0, "focus_loss_count": 0, "focused_ratio": null, "always_focused": false},
		"window": {"size": Core.BENCH_SIZE.duplicate(), "content_scale_size": Core.BENCH_SIZE.duplicate(), "vsync_enabled": false},
		"gpu_counters": {"available": false, "source": "unavailable", "draw_calls": null, "primitives": null, "objects": null, "video_mem_bytes": null, "note": "No real renderer data in this row."},
		"active_settings": (tier.planned_settings as Dictionary).duplicate(true),
		"raw": {"frame_times_ms": [], "draw_calls": [], "primitives": [], "video_mem_bytes": []},
	}

# ------------------------------------------------------------------ child roles

func _run_child() -> void:
	if OS.get_name() != "macOS" or DisplayServer.get_name() == "headless":
		printerr("MAC_GATE_CHILD_NEEDS_REAL_MAC_RENDERER")
		quit(2)
		return
	match _child_role:
		"boot-child":
			await _child_boot()
		"shot-child":
			await _child_shots()
		"perf-child":
			await _child_perf()
		"fill-child":
			await _child_fill()
		_:
			quit(2)

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _reset_hook_cleanup(failed: bool, reason: String) -> void:
	Core.reset_stock_high_hook_after_stage(failed, reason)
	QTS.probe_mode = false

func _wait_seconds(sec: float) -> void:
	var t0 := Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - t0) / 1000000.0 < sec:
		await process_frame

func _trace_span_ms(start_event: String, end_event: String) -> float:
	var start_ms := -1.0
	var end_ms := -1.0
	for e in LoadingTraceScript.events:
		var row: Dictionary = e
		var en := str(row.get("event", ""))
		if en == start_event:
			start_ms = float(row.get("t_ms", -1.0))
		elif en == end_event and start_ms >= 0.0:
			end_ms = float(row.get("t_ms", -1.0))
	if start_ms < 0.0 or end_ms < 0.0:
		return -1.0
	return snappedf(maxf(0.0, end_ms - start_ms), 0.01)

func _trace_event_data(event_name: String) -> Dictionary:
	for e in LoadingTraceScript.events:
		var row: Dictionary = e
		if str(row.get("event", "")) == event_name:
			var d = row.get("data", {})
			return d if d is Dictionary else {}
	return {}

func _trace_since(event_name: String) -> Array:
	var out: Array = []
	var seen := false
	for e in LoadingTraceScript.events:
		var row: Dictionary = e
		if not seen and str(row.get("event", "")) == event_name:
			seen = true
		if seen:
			out.append((row as Dictionary).duplicate(true))
	return out

func _child_boot() -> void:
	var out_abs := _abs_path(str(args.out))
	var launch_wall := float(args.launch_wall)
	var run_no := int(args.run)
	var result := {
		"run": run_no, "ok": false, "error": "", "status": "failed",
		"user_data_dir": OS.get_user_data_dir(),
		"process_start_to_title_ms": null, "title_to_first_playable_ms": null,
		"launch_path": "campaign_fly", "campaign_step": null, "campaign_mission": "",
		"launch_request_to_mission_ready_ms": null,
		"stack_spawn_count": null, "cloud_shell_rebuilds": null, "cloud_shell_skips": null,
		"loader_process_waits": null, "loader_post_draw_waits": null,
		"loader_visible_before_world_prepare": null, "loader_visible_before_stack_spawn": null,
		"launch_trace": [],
		"title_wall": null, "platform": OS.get_name(), "display_server": DisplayServer.get_name(),
		"boot_timing": {},
	}
	var boot: Node = null
	var main: Node = null
	var menu = null
	var gm = null
	var failed_reason := "boot did not finish"
	var started := Time.get_ticks_usec()
	boot = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	var boot_limit_usec := 70000000
	# Round 52: title is up before the deferred game scene. Time the title at
	# title_shown, then wait for boot_ok before using GameManager.
	while not bool(boot.title_shown) and not bool(boot.boot_ok) and not (boot.screen != null and bool(boot.screen.error_active)):
		if Time.get_ticks_usec() - started > boot_limit_usec:
			failed_reason = "boot timeout"
			break
		await process_frame
	var title_wall := Time.get_unix_time_from_system()
	var title_mono := Time.get_ticks_usec()
	if bool(boot.title_shown) or bool(boot.boot_ok):
		result["title_wall"] = title_wall
		result["process_start_to_title_ms"] = snappedf(maxf(0.0, (title_wall - launch_wall) * 1000.0), 0.01)
	while not bool(boot.boot_ok) and not (boot.screen != null and bool(boot.screen.error_active)):
		if Time.get_ticks_usec() - started > boot_limit_usec:
			failed_reason = "boot timeout after title"
			break
		await process_frame
	result["boot_timing"] = BootTimingScript.read_saved()
	if (result.boot_timing as Dictionary).is_empty():
		result["boot_timing"] = BootTimingScript.snapshot()
	if bool(boot.boot_ok):
		main = boot.main_node
		if main != null and is_instance_valid(main):
			menu = main.get_node_or_null("UI/Menu")
			gm = main.get_node_or_null("GameManager")
		if menu == null or gm == null:
			failed_reason = "main scene missing menu or GameManager"
		else:
			# Real player path: Title -> Campaign -> step 1 primary FLY button.
			menu._on_campaign_title_pressed()
			await _frames(2)
			var r22 = menu.get("_r22_campaign")
			if r22 == null or r22.get("btn_primary") == null:
				failed_reason = "Campaign screen missing the FLY button"
			else:
				if r22.has_method("_select_step"):
					r22._select_step(1)
				var step_no := int(r22.get("selected_step"))
				var view: Dictionary = ProgressionScript.step_view(step_no)
				result["campaign_step"] = step_no
				result["campaign_mission"] = str(view.get("mission_id", ""))
				LoadingTraceScript.mark("campaign_fly_request")
				r22.btn_primary.pressed.emit()
				await _frames(2)
				# Round 39: FLY opens the Launch Sheet for this world; its amber button loads.
				var sheet_gate = menu.get("_launch_sheet")
				if sheet_gate != null and is_instance_valid(sheet_gate) and bool(sheet_gate.visible):
					sheet_gate.btn_launch.pressed.emit()
				if menu.get("_launch_screen") == null:
					failed_reason = "Campaign FLY -> Launch Sheet Launch did not open the launch loader (step=%d playable=%s)" % [step_no, str(view.get("playable", false))]
				else:
					var wait_started := Time.get_ticks_usec()
					var playable := false
					while Time.get_ticks_usec() - wait_started < 45000000:
						var launch_done: bool = bool(gm.is_game_active) and menu.get("_launch_screen") == null
						if launch_done:
							playable = true
							break
						await process_frame
					if playable:
						await RenderingServer.frame_post_draw
						var play_mono := Time.get_ticks_usec()
						result["title_to_first_playable_ms"] = snappedf(maxf(0.0, float(play_mono - title_mono) / 1000.0), 0.01)
						var span := _trace_span_ms("campaign_fly_request", "mission_ready")
						result["launch_request_to_mission_ready_ms"] = span if span >= 0.0 else null
						result["stack_spawn_count"] = int(gm.get("stack_spawn_count")) if gm.get("stack_spawn_count") != null else null
						var cs = gm.get("cloud_system")
						if cs != null and is_instance_valid(cs):
							result["cloud_shell_rebuilds"] = int(cs.get("shell_rebuild_count")) if cs.get("shell_rebuild_count") != null else null
							result["cloud_shell_skips"] = int(cs.get("shell_skip_count")) if cs.get("shell_skip_count") != null else null
						var mr := _trace_event_data("mission_ready")
						result["loader_process_waits"] = mr.get("loader_process_waits", null)
						result["loader_post_draw_waits"] = mr.get("loader_post_draw_waits", null)
						result["loader_visible_before_world_prepare"] = _trace_event_data("loader_before_world_prepare").get("loader_visible", null)
						result["loader_visible_before_stack_spawn"] = _trace_event_data("loader_before_stack_spawn").get("loader_visible", null)
						result["launch_trace"] = _trace_since("campaign_fly_request")
						result["ok"] = true
						result["status"] = "ok"
					else:
						failed_reason = "launch did not reach a playable frame"
	else:
		failed_reason = "boot failed: " + str(boot.screen.error_detail if boot.screen != null else "unknown")
	result["error"] = "" if bool(result.ok) else failed_reason
	result["user_data_dir"] = OS.get_user_data_dir()
	_reset_hook_cleanup(not bool(result.ok), failed_reason)
	_write_json(out_abs, result)
	print("MAC_GATE_CHILD boot run=%d ok=%s start_to_title=%s title_to_playable=%s" % [run_no, str(result.ok), str(result.process_start_to_title_ms), str(result.title_to_first_playable_ms)])
	if main != null and is_instance_valid(main):
		main.queue_free()
	if boot != null and is_instance_valid(boot):
		boot.queue_free()
	await _frames(2)
	quit(0 if bool(result.ok) else 1)

# ---- screenshots child

func _child_shots() -> void:
	var out_abs := _abs_path(str(args.out))
	var shots_abs := _abs_path(str(args.screenshots_dir))
	DirAccess.make_dir_recursive_absolute(shots_abs)
	var result := {
		"ok": false, "error": "", "shots": [], "user_data_dir": OS.get_user_data_dir(),
		"renderer": QTS.renderer_label(), "display_server": DisplayServer.get_name(),
	}
	var main: Node = null
	var failed := true
	var fail_reason := "screenshot child did not finish"
	_setup_sandbox_profile()
	Core.set_stock_high_hook(true)
	QTS.probe_mode = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(4)
	var menu = main.get_node("UI/Menu")
	var gm = main.get_node("GameManager")
	menu._set_tier(QTS.Tier.HIGH)
	QTS.probe_mode = true
	await _frames(2)
	var old_scale: Vector2i = root.content_scale_size
	var old_mode: int = int(root.content_scale_mode)
	for sz in Core.SHOT_SIZES:
		await _child_shot_size(main, menu, gm, int(sz[0]), int(sz[1]), shots_abs, result)
	root.content_scale_size = old_scale
	root.content_scale_mode = old_mode
	var failed_shots := _failed_shot_count(result.shots)
	result["ok"] = failed_shots == 0
	result["error"] = "" if failed_shots == 0 else "%d screenshot(s) failed" % failed_shots
	failed = failed_shots != 0
	fail_reason = str(result.error)
	_reset_hook_cleanup(failed, fail_reason)
	_write_json(out_abs, result)
	print("MAC_GATE_CHILD shots ok=%s captured=%d failed=%d" % [str(result.ok), (result.shots as Array).size(), failed_shots])
	if main != null and is_instance_valid(main):
		main.queue_free()
	await _frames(2)
	quit(0 if bool(result.ok) else 1)

func _setup_sandbox_profile() -> void:
	var Ent = load("res://scripts/entitlements.gd")
	var Save = load("res://scripts/save_store.gd")
	var Settings = load("res://scripts/settings_store.gd")
	var Motion = load("res://scripts/motion.gd")
	Ent.set_dev_full_game_unlocked(true)
	Save.delete_file()
	Save.reset()
	Save.dev_unlock_all_nodes()
	Settings.delete_file()
	Settings.load_settings(true)
	Motion.set_reduced(false)

func _failed_shot_count(shots: Array) -> int:
	var n := 0
	for s in shots:
		if str((s as Dictionary).get("status", "")) != "captured":
			n += 1
	return n

func _set_window_size(w: int, h: int) -> void:
	root.content_scale_size = Vector2i(w, h)
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	DisplayServer.window_set_size(Vector2i(w, h))
	root.size = Vector2i(w, h)

func _shot_teardown(menu, gm, which: String) -> void:
	match which:
		"results":
			menu.get_node("ResultsScreen").visible = false
		"settings":
			menu._on_close_settings_pressed()
			menu.show_pause(false)
		"campaign":
			menu.handle_escape()
		"space_agency_exterior", "high_bay_editor":
			if menu._agency != null and is_instance_valid(menu._agency):
				menu._agency.exit_agency()
		"map":
			if gm != null and gm.hud_controller != null:
				if gm.hud_controller.is_orbit_map_open():
					gm.hud_controller.toggle_orbit_map()
	if gm != null and is_instance_valid(gm) and bool(gm.is_game_active):
		gm.return_to_menu()
		await _frames(4)
	menu.show_title(true)
	await _frames(2)

func _hold_for_shot(gm, stack, alt: float, throttle: float) -> void:
	if stack == null or not is_instance_valid(stack):
		return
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
	var cam = gm.get("camera_controller")
	if cam != null and cam.has_method("set_target_vehicle"):
		cam.set_target_vehicle(stack, "Stack")
	await _frames(8)

func _start_shot_flight(gm, mission_id: String, rocket_name: String):
	if gm == null or not is_instance_valid(gm):
		return null
	var Design = load("res://scripts/rocket_design.gd")
	var design = Design.default_design()
	for preset in Design.presets():
		if str(preset.design_name) == rocket_name:
			design = preset
			break
	gm.select_mission(mission_id)
	gm.set_rocket_design(design)
	await _frames(2)
	gm.start_mission_pre_audio()
	gm.start_mission_prepare_world()
	gm.start_mission_spawn_stack()
	gm.start_mission_activate()
	await _frames(8)
	return gm.get("current_stack")

func _child_shot_size(main: Node, menu, gm, w: int, h: int, shots_abs: String, result: Dictionary) -> void:
	var size_key := "%dx%d" % [w, h]
	_set_window_size(w, h)
	await _frames(2)
	for screen in Core.SCREENS:
		var entry := {"file": "%s_%s.png" % [str(screen), size_key], "screen": str(screen), "size": size_key, "target_width": w, "target_height": h, "path": shots_abs.path_join("%s_%s.png" % [str(screen), size_key]), "captured": false, "status": "not_captured", "error": "", "captured_width": null, "captured_height": null, "sha256": "", "mean_luma": null, "std_luma": null, "sampled_unique_colors": null}
		if w == 844 and h == 390:
			print("MAC_GATE_CHILD shots %s" % str(screen))
		var stack = null
		match str(screen):
			"title":
				menu.show_title(true)
				menu._refresh_resume_cards()
				menu._layout_responsive()
				await _frames(6)
			"mission_control":
				menu.show_title(false)
				menu._open_mission_control()
				await _frames(6)
			"campaign":
				menu._open_mission_control()
				menu._open_campaign("")
				await _frames(6)
			"space_agency_exterior", "high_bay_editor":
				menu._open_editor("mission_control")
				await _frames(5)
				if menu._agency != null and is_instance_valid(menu._agency):
					menu._agency.skip_transition()
					await _frames(3)
					var scene = menu._agency.editor.scene if menu._agency.editor != null else null
					var aset = menu._agency.agency_set
					if scene != null and aset != null:
						var base: Dictionary = scene.base_camera_pose()
						if str(screen) == "space_agency_exterior":
							var p: Vector3 = scene.to_global(aset.flyin_start_local())
							var t: Vector3 = scene.to_global(aset.flyin_mid_target_local())
							scene.set_camera_pose(p, t)
						else:
							scene.set_camera_pose(base.get("position", Vector3.ZERO), base.get("target", Vector3.ZERO))
						await _frames(6)
			"flight_pad", "ascent", "vacuum":
				if gm == null or not bool(gm.is_game_active):
					stack = await _start_shot_flight(gm, "earth_coastal_01", "Coastal Standard")
				else:
					stack = gm.get("current_stack")
				var alt := 5.0 if str(screen) == "flight_pad" else (5000.0 if str(screen) == "ascent" else 34000.0)
				var thr := 0.0 if str(screen) == "flight_pad" else 0.85
				await _hold_for_shot(gm, stack, alt, thr)
			"map":
				if gm != null and bool(gm.is_game_active):
					gm.return_to_menu()
					await _frames(4)
				menu.show_title(false)
				stack = await _start_shot_flight(gm, "earth_orbit_01", "Orbit Runner")
				await _frames(8)
				if gm.hud_controller != null:
					if gm.hud_controller.is_orbit_map_open():
						gm.hud_controller.toggle_orbit_map()
						await _frames(2)
					gm.hud_controller.toggle_orbit_map()
				await _frames(8)
			"results":
				menu.set_result_context({"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "booster_state": "SAFE_TOUCHDOWN", "orbit_altitude_km": 120.0, "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true, "best_booster_error": 0.8, "best_ship_error": 1.1}})
				menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
				var wait_ms := Time.get_ticks_msec()
				while menu.is_results_sequence_active() and Time.get_ticks_msec() - wait_ms < 6000:
					await process_frame
				await _frames(6)
			"settings":
				menu.show_title(false)
				menu._open_mission_control()
				await _frames(3)
				menu.show_pause(true)
				menu._on_settings_pressed()
				await _frames(5)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		if img == null or img.is_empty():
			entry.status = "failed_no_image"
			entry.error = "viewport texture returned no image"
		else:
			entry.captured_width = img.get_width()
			entry.captured_height = img.get_height()
			var saved := img.save_png(str(entry.path)) == OK
			entry.captured = saved
			entry.sha256 = _sha256_file(str(entry.path))
			var st := _image_stats(img)
			entry.mean_luma = st.mean_luma
			entry.std_luma = st.std_luma
			entry.sampled_unique_colors = st.sampled_unique_colors
			if not saved:
				entry.status = "failed_write"
				entry.error = "PNG write failed"
			elif img.get_width() != w or img.get_height() != h:
				entry.status = "failed_size_mismatch"
				entry.error = "captured size differs from target; image was not resized"
			elif Core.is_blank_or_uniform(float(st.std_luma), int(st.sampled_unique_colors)):
				entry.status = "failed_blank_or_uniform"
				entry.error = "image is blank or uniform"
			else:
				entry.status = "captured"
		result.shots.append(entry)
		await _shot_teardown(menu, gm, str(screen))

func _image_stats(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var step := maxi(1, int(float(w) / 64.0))
	var n := 0
	var total := 0.0
	var total2 := 0.0
	var colors := {}
	for y in range(0, h, step):
		for x in range(0, w, step):
			var c := img.get_pixel(x, y)
			var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			total += l
			total2 += l * l
			colors[c.to_rgba32()] = true
			n += 1
	var mean := total / float(maxi(1, n))
	var var_l := maxf(0.0, total2 / float(maxi(1, n)) - mean * mean)
	return {"mean_luma": snappedf(mean, 0.0001), "std_luma": snappedf(sqrt(var_l), 0.0001), "sampled_unique_colors": colors.size()}

# ---- performance child

func _perf_write_failure(out_abs: String, res: Dictionary, fail_reason: String, rows: Array) -> void:
	var done: Dictionary = Core.finalize_perf_child(res, fail_reason, rows)
	_write_json(out_abs, done)
	print("MAC_GATE_CHILD perf %s %s ok=false rows=%d %s" % [str(res.get("tier", "")), str(res.get("moment", "")), (done.rows as Array).size(), fail_reason])

func _child_perf() -> void:
	var out_abs := _abs_path(str(args.out))
	var tier_def: Dictionary = Core.tier_by_id(str(args.tier))
	var moment_def: Dictionary = Core.moment_by_id(str(args.moment))
	var res := {
		"tier": str(tier_def.get("id", args.tier)), "moment": str(moment_def.get("id", args.moment)),
		"applicable": true, "ok": false, "error": "", "rows": [],
		"settings": {}, "user_data_dir": OS.get_user_data_dir(),
		"renderer": QTS.renderer_label(), "display_server": DisplayServer.get_name(),
	}
	var main: Node = null
	var rows: Array = []
	# Round 53: fast precheck before the expensive scene load. A real reason is
	# written at once instead of loading the world first.
	var pre: Dictionary = Core.perf_precheck(tier_def, moment_def, QTS.detect_gpu_path())
	if not bool(pre.get("ok", false)):
		res.applicable = bool(pre.get("applicable", true))
		if not bool(res.applicable):
			rows.append(_null_row(tier_def, moment_def, str(pre.error), false))
			var done: Dictionary = Core.finalize_perf_child(res, str(pre.error), rows)
			_write_json(out_abs, done)
			print("MAC_GATE_CHILD perf %s %s not applicable on this GPU" % [str(tier_def.id), str(moment_def.id)])
			quit(0)
			return
		_perf_write_failure(out_abs, res, str(pre.error), rows)
		quit(1)
		return
	_setup_sandbox_profile()
	QTS.probe_mode = true
	Core.set_stock_high_hook(bool(tier_def.force_full))
	root.content_scale_size = Vector2i(Core.BENCH_SIZE[0], Core.BENCH_SIZE[1])
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	DisplayServer.window_set_size(Vector2i(Core.BENCH_SIZE[0], Core.BENCH_SIZE[1]))
	root.size = Vector2i(Core.BENCH_SIZE[0], Core.BENCH_SIZE[1])
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var packed = load("res://scenes/main.tscn") if ResourceLoader.exists("res://scenes/main.tscn") else null
	if packed == null or not (packed is PackedScene):
		_perf_write_failure(out_abs, res, "main scene did not load: res://scenes/main.tscn", rows)
		_reset_hook_cleanup(true, "main scene did not load")
		quit(1)
		return
	main = (packed as PackedScene).instantiate()
	if main == null:
		_perf_write_failure(out_abs, res, "main scene did not instantiate", rows)
		_reset_hook_cleanup(true, "main scene did not instantiate")
		quit(1)
		return
	root.add_child(main)
	await _frames(4)
	var menu = main.get_node_or_null("UI/Menu")
	var gm = main.get_node_or_null("GameManager")
	# Round 53: clear the placeholder explicitly before the success path.
	var fail_reason := ""
	if menu == null or gm == null:
		fail_reason = "main scene missing UI/Menu or GameManager"
	else:
		menu._set_tier(int(tier_def.tier))
		QTS.probe_mode = true
		await _frames(2)
		if str(tier_def.id) == "high" and bool(QTS.slow_intel_mode):
			fail_reason = "stock High still used the Intel path"
		elif str(tier_def.id) == "high_intel" and not bool(QTS.slow_intel_mode):
			fail_reason = "Intel High did not use the Intel path"
		else:
			var Design = load("res://scripts/rocket_design.gd")
			var stack = null
			if str(moment_def.get("scene", "flight")) == "menu":
				# Round 51 menu row: title screen and pause menu, same sample method.
				menu.show_title(true)
				if menu.has_method("_refresh_resume_cards"):
					menu._refresh_resume_cards()
				if menu.has_method("_layout_responsive"):
					menu._layout_responsive()
				if bool(moment_def.get("pause", false)):
					menu.show_pause(true)
				await _frames(8)
			else:
				gm.select_mission(str(moment_def.get("mission", "earth_coastal_01")))
				for preset in Design.presets():
					if str(preset.design_name) == str(moment_def.get("rocket", "Coastal Standard")):
						gm.set_rocket_design(preset)
						break
				await _frames(2)
				gm.start_mission_pre_audio()
				gm.start_mission_prepare_world()
				gm.start_mission_spawn_stack()
				gm.start_mission_activate()
				await _frames(8)
				stack = gm.get("current_stack")
				if stack == null or not is_instance_valid(stack):
					fail_reason = "no current stack after mission start"
				else:
					stack.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
					stack.freeze = true
			if fail_reason == "":
				var row := await _measure_row(tier_def, moment_def, main, gm, stack)
				rows.append(row)
				if row.get("active_settings") is Dictionary:
					res.settings = row.get("active_settings", {})
				if not bool(row.get("valid", false)):
					fail_reason = str(row.get("error", "measured row was invalid"))
	var done_row: Dictionary = Core.finalize_perf_child(res, fail_reason, rows)
	_reset_hook_cleanup(fail_reason != "", fail_reason)
	_write_json(out_abs, done_row)
	print("MAC_GATE_CHILD perf %s %s ok=%s rows=%d %s" % [str(tier_def.id), str(moment_def.id), str(fail_reason == ""), (done_row.rows as Array).size(), fail_reason])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	if main != null and is_instance_valid(main):
		main.queue_free()
	await _frames(2)
	quit(0 if fail_reason == "" else 1)

func _hold_stack(gm, stack, alt: float, throttle: float) -> void:
	if stack == null or not is_instance_valid(stack):
		return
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
	var cam = gm.get("camera_controller")
	if cam != null and cam.has_method("set_target_vehicle"):
		cam.set_target_vehicle(stack, "Stack")

func _msaa_name(v: int) -> String:
	if v == Viewport.MSAA_2X:
		return "2x"
	if v == Viewport.MSAA_4X:
		return "4x"
	if v == Viewport.MSAA_8X:
		return "8x"
	return "disabled"

func _read_active_settings(main: Node, gm, stack, alt: float) -> Dictionary:
	var vp: Viewport = root.get_viewport()
	var env_node := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env: Environment = env_node.environment if env_node != null else null
	var cs = main.get_node_or_null("CloudSystem")
	if cs == null and gm != null:
		cs = gm.get("cloud_system")
	var shells := 0
	if cs != null and is_instance_valid(cs):
		if cs.has_method("active_shell_count"):
			shells = int(cs.call("active_shell_count"))
		elif cs.has_method("get_shell_count"):
			shells = int(cs.call("get_shell_count"))
	var weak_meta := false
	var lod_active := false
	if stack != null and is_instance_valid(stack):
		weak_meta = bool(stack.get_meta("perf_weak_gpu", false))
		lod_active = bool(stack.get_meta("plume_lod_active", false))
	return {
		"resolution_scale": snappedf(float(vp.scaling_3d_scale), 0.001),
		"msaa": _msaa_name(int(vp.msaa_3d)),
		"msaa_id": int(vp.msaa_3d),
		"fxaa": int(vp.screen_space_aa) == Viewport.SCREEN_SPACE_AA_FXAA,
		"glow": bool(env.glow_enabled) if env != null else false,
		"aces": env != null and int(env.tonemap_mode) == Environment.TONE_MAPPER_ACES,
		"tonemap_mode": int(env.tonemap_mode) if env != null else -1,
		"cloud_shell_count": shells,
		"cloud_shell_nodes": int(cs.call("get_shell_count")) if cs != null and cs.has_method("get_shell_count") else shells,
		"cloud_weak_gpu": bool(cs.get("weak_gpu")) if cs != null and cs.get("weak_gpu") != null else false,
		"plume_segments": QTS.plume_segments(int(QTS.current_tier)),
		"plume_lights": QTS.plume_lights(int(QTS.current_tier)),
		"plume_lod": "active" if lod_active else "off",
		"plume_lod_active": lod_active,
		"plume_lod_rule": "hidden above 3200 m on Intel High",
		"weak_gpu_path": bool(QTS.slow_intel_mode) or weak_meta,
		"tier_id": QTS.tier_label(int(QTS.current_tier)),
		"adaptive_disabled": bool(QTS.probe_mode),
		"alt_m": alt,
	}

func _measure_row(tier_def: Dictionary, moment: Dictionary, main: Node, gm, stack) -> Dictionary:
	var alt := float(moment.alt_m)
	var thr := float(moment.throttle)
	DisplayServer.window_move_to_foreground()
	var focus_wait := Time.get_ticks_msec()
	while not DisplayServer.window_is_focused() and Time.get_ticks_msec() - focus_wait < 2000:
		await process_frame
	_hold_stack(gm, stack, alt, thr)
	await _frames(20)
	var warm_start := Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - warm_start) / 1000000.0 < Core.WARMUP_SEC:
		_hold_stack(gm, stack, alt, thr)
		await process_frame
	_hold_stack(gm, stack, alt, thr)
	await RenderingServer.frame_post_draw
	var raw_times: Array = []
	var raw_dc: Array = []
	var raw_pr: Array = []
	var raw_ob: Array = []
	var raw_vm: Array = []
	var focus_samples := 0
	var focus_ok := 0
	var sample_start := Time.get_ticks_usec()
	var last_usec := sample_start
	while float(Time.get_ticks_usec() - sample_start) / 1000000.0 < Core.SAMPLE_SEC:
		_hold_stack(gm, stack, alt, thr)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var dt_ms := float(now - last_usec) / 1000.0
		last_usec = now
		if dt_ms > 0.0:
			raw_times.append(snappedf(dt_ms, 0.001))
		var dc := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var pr := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var ob := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
		var vm := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		raw_dc.append(dc)
		raw_pr.append(pr)
		raw_ob.append(ob)
		raw_vm.append(vm if vm > 0 else null)
		focus_samples += 1
		if DisplayServer.window_is_focused():
			focus_ok += 1
	var elapsed := float(Time.get_ticks_usec() - sample_start) / 1000000.0
	var st: Dictionary = Core.compute_perf_stats(raw_times)
	var settings: Dictionary = _read_active_settings(main, gm, stack, alt)
	var focused_ratio := float(focus_ok) / float(maxi(1, focus_samples))
	var valid := int(st.frames) > 0 and focus_ok == focus_samples
	var row := {
		"tier": str(tier_def.id), "tier_label": str(tier_def.label),
		"moment": str(moment.id), "alt_m": alt, "throttle": thr,
		"applicable": true, "real_measurement": true, "valid": valid,
		"error": "" if valid else "window lost focus during the row",
		"warmup_sec": Core.WARMUP_SEC, "sample_sec": Core.SAMPLE_SEC,
		"frames": int(st.frames), "elapsed_sec": snappedf(elapsed, 0.001),
		"avg_fps": st.avg_fps, "one_percent_low_fps": st.one_percent_low_fps,
		"worst_frame_ms": st.worst_frame_ms, "median_frame_ms": st.median_frame_ms,
		"one_percent_sample_count": int(st.one_percent_sample_count) if st.has("one_percent_sample_count") else 0,
		"focus": {"samples": focus_samples, "focused_samples": focus_ok, "focus_loss_count": focus_samples - focus_ok, "focused_ratio": snappedf(focused_ratio, 0.0001), "always_focused": focus_ok == focus_samples},
		"window": {"size": [root.size.x, root.size.y], "content_scale_size": [root.content_scale_size.x, root.content_scale_size.y], "vsync_enabled": false, "window_focused_at_end": DisplayServer.window_is_focused()},
		"gpu_counters": _counter_summary(raw_dc, raw_pr, raw_ob, raw_vm),
		"active_settings": settings,
		"raw": {"frame_times_ms": raw_times, "draw_calls": raw_dc, "primitives": raw_pr, "objects": raw_ob, "video_mem_bytes": raw_vm},
	}
	print("MAC_GATE_CHILD perf %s %s avg_fps=%s 1pct_low=%s worst_ms=%s median_ms=%s valid=%s" % [str(tier_def.id), str(moment.id), str(row.avg_fps), str(row.one_percent_low_fps), str(row.worst_frame_ms), str(row.median_frame_ms), str(valid)])
	return row

func _counter_summary(dc: Array, pr: Array, ob: Array, vm: Array) -> Dictionary:
	var vd: Array = []
	var vp: Array = []
	var vo: Array = []
	var vv: Array = []
	for v in dc:
		vd.append(float(v))
	for v in pr:
		vp.append(float(v))
	for v in ob:
		vo.append(float(v))
	for v in vm:
		if v != null:
			vv.append(float(v))
	return {
		"available": not vd.is_empty(),
		"source": "RenderingServer",
		"draw_calls": _series(vd),
		"primitives": _series(vp),
		"objects": _series(vo),
		"video_mem_bytes": _series(vv) if not vv.is_empty() else null,
		"video_mem_available": not vv.is_empty(),
		"note": "Per-frame raw values are in raw. Video memory is null when the renderer reports no positive value.",
	}

func _series(values: Array) -> Dictionary:
	if values.is_empty():
		return {"mean": null, "min": null, "max": null, "last": null}
	var total := 0.0
	var mn := float(values[0])
	var mx := float(values[0])
	for v in values:
		var f := float(v)
		total += f
		mn = minf(mn, f)
		mx = maxf(mx, f)
	return {"mean": snappedf(total / float(values.size()), 0.01), "min": int(mn), "max": int(mx), "last": int(values[values.size() - 1])}

# ------------------------------------------------------------------ coordinator

func _tier_row(tier_id: String) -> Dictionary:
	return Core.tier_by_id(tier_id)

func _run_coordinator(out_arg: String, shots_abs: String, run_id: String, date_key: String) -> void:
	_run_started_ms = Time.get_ticks_msec()
	var out_abs := _abs_path(out_arg)
	var result := _base_result(run_id, date_key, false, out_arg, shots_abs)
	result["schemas"] = {
		"mac_gate_core": _sha256_file(ProjectSettings.globalize_path("res://tools/mac_gate_core.gd")),
		"mac_gate": _sha256_file(ProjectSettings.globalize_path("res://tools/mac_gate.gd")),
	}
	result["evidence_scope"]["note"] = "Captured on a Mac with a real renderer. Metal paths are not proven in the cloud and stay unproven until this report exists."
	result["script_cache"] = _cache_fix
	result["stage_runs"] = []
	var errors: Array = []
	var total_stages: int = Core.total_stage_count()
	var guard_hit_reason := "whole command time guard (%d s) hit before stage start" % Core.WHOLE_LIMIT_SEC
	var prep_t0 := Time.get_ticks_msec()
	print("MAC_GATE stage 1/%d prepare safe temporary project copy (limit %d s)" % [total_stages, Core.stage_limit_for("prepare_copy")])
	var sandbox_id := "AetherMacGateSandbox_%s_%d" % [run_id.replace("-", "").replace("_", ""), OS.get_process_id()]
	var temp_root := OS.get_temp_dir()
	var sandbox_root := temp_root.path_join("aether_mac_gate_" + run_id)
	var copy_info := _prepare_sandbox(sandbox_root, sandbox_id)
	var prep_elapsed := snappedf(float(Time.get_ticks_msec() - prep_t0) / 1000.0, 0.01)
	if not bool(copy_info.ok):
		printerr("MAC_GATE_COPY_FAILED " + str(copy_info.error))
		var prep_fail: Array = [Core.stage_record("prepare_copy", false, "failed", str(copy_info.error), prep_elapsed, false, [])]
		_fail_coordinator(result, out_abs, shots_abs, "prepare_copy", str(copy_info.error), sandbox_root, sandbox_id, prep_fail)
		return
	result.stage_runs.append(Core.stage_record("prepare_copy", true, "ok", "", prep_elapsed, false, [], {"import_mode": str(copy_info.get("import_mode", "full_import")), "cache_files": int(copy_info.get("cache_files", 0))}))
	var import_mode := str(copy_info.get("import_mode", "full_import"))
	# The import stage always runs. With a copied cache Godot only fills gaps.
	print("MAC_GATE stage 2/%d import assets in the temporary copy (mode=%s, limit %d s)" % [total_stages, import_mode, Core.stage_limit_for("sandbox_import")])
	var imp_argv: Array = ["--headless", "--path", sandbox_root, "--import"]
	var imp := await _run_raw_process(imp_argv, Core.stage_limit_for("sandbox_import"))
	result.stage_runs.append(Core.stage_record("sandbox_import", bool(imp.ok), "ok" if bool(imp.ok) else ("killed" if bool(imp.overrun) else "failed"), str(imp.error), float(imp.elapsed_sec), bool(imp.overrun), imp_argv, {
		"import_mode": import_mode, "import_limit_sec": Core.stage_limit_for("sandbox_import"),
		"cache_files": int(copy_info.get("cache_files", 0)),
	}))
	if not bool(imp.ok):
		printerr("MAC_GATE_IMPORT_FAILED " + str(imp.error) + " — stopped instead of running on a half copy.")
		_fail_coordinator(result, out_abs, shots_abs, "sandbox_import", str(imp.error), sandbox_root, sandbox_id, result.stage_runs)
		return
	var tmp_results := sandbox_root.get_base_dir().path_join("aether_mac_gate_results_" + run_id)
	DirAccess.make_dir_recursive_absolute(tmp_results)
	# 3 cold startup runs.
	var boot_runs: Array = []
	for i in 3:
		if _whole_guard_hit():
			print("MAC_GATE stage %d/%d startup cold run %d/3 (limit %d s) skipped: whole command time guard" % [3 + i, total_stages, i + 1, Core.stage_limit_for("boot_%d" % (i + 1))])
			boot_runs.append({"run": i + 1, "ok": false, "status": "skipped_whole_guard", "process_start_to_title_ms": null, "title_to_first_playable_ms": null, "error": "whole command time guard"})
			result.stage_runs.append(Core.stage_record("startup_%d" % (i + 1), false, "skipped_whole_guard", guard_hit_reason, 0.0, false, [], {"run": i + 1}))
			continue
		_clear_sandbox_user(sandbox_id)
		var res_path := tmp_results.path_join("boot_%d.json" % (i + 1))
		print("MAC_GATE stage %d/%d startup cold run %d/3 (limit %d s)" % [3 + i, total_stages, i + 1, Core.stage_limit_for("boot_%d" % (i + 1))])
		var run := await _run_child_stage("boot_%d" % (i + 1), "boot-child", res_path, {"run": i + 1}, Core.stage_limit_for("boot_%d" % (i + 1)), sandbox_root, sandbox_id)
		result.stage_runs.append(Core.stage_record("startup_%d" % (i + 1), bool(run.ok), str(run.get("status", "ok" if bool(run.ok) else "failed")), str(run.error), float(run.elapsed_sec), bool(run.overrun), run.argv, {"run": i + 1}))
		var br: Dictionary = run.data if run.data is Dictionary and not (run.data as Dictionary).is_empty() else {}
		if br.is_empty():
			br = {"run": i + 1, "ok": false, "status": "overrun" if bool(run.overrun) else "failed", "process_start_to_title_ms": null, "title_to_first_playable_ms": null, "error": run.error, "title_wall": null}
		boot_runs.append(br)
		if not bool(run.ok):
			errors.append("startup run %d: %s" % [i + 1, str(run.error)])
		result.startup = _startup_summary(boot_runs)
	_clear_sandbox_user(sandbox_id)
	# Screenshots stage.
	var shots_res_path := tmp_results.path_join("shots.json")
	print("MAC_GATE stage 6/%d screenshots (33 shots, limit %d s)" % [total_stages, Core.stage_limit_for("screenshots")])
	if _whole_guard_hit():
		errors.append("screenshots skipped: whole command time guard")
		result.screenshots = _failed_shots_result(result.screenshots, "skipped_whole_guard")
		result.stage_runs.append(Core.stage_record("screenshots", false, "skipped_whole_guard", guard_hit_reason, 0.0, false, []))
	else:
		var sr := await _run_child_stage("screenshots", "shot-child", shots_res_path, {"screenshots_dir": shots_abs}, Core.stage_limit_for("screenshots"), sandbox_root, sandbox_id)
		result.stage_runs.append(Core.stage_record("screenshots", bool(sr.ok), str(sr.get("status", "ok" if bool(sr.ok) else "failed")), str(sr.error), float(sr.elapsed_sec), bool(sr.overrun), sr.argv))
		# A killed child can leave no shots or a partial list. Never keep a gap.
		if not bool(sr.overrun) and sr.data is Dictionary and (sr.data as Dictionary).has("shots") and ((sr.data as Dictionary).shots as Array).size() == Core.screenshot_entries("").size():
			result.screenshots.shots = (sr.data as Dictionary).shots
			result.screenshots.captured_count = (result.screenshots.shots as Array).size() - _failed_shot_count(result.screenshots.shots)
			result.screenshots.failed_count = _failed_shot_count(result.screenshots.shots)
		else:
			result.screenshots = _failed_shots_result(result.screenshots, str(sr.error))
		if not bool(sr.ok):
			errors.append("screenshots: " + str(sr.error))
	# Round 53: fill runs before the 24 perf children so the whole-run guard
	# cannot skip it on a slow Mac.
	var stage_no := 7
	# Round 45 fill-budget stage, stage 19 of 19. Only this stage uses FILL_LIMIT_SEC.
	var fb: Dictionary = result.fill_budget
	if _whole_guard_hit():
		var guard_msg := "fill stage skipped: whole command time guard"
		print("MAC_GATE stage %d/%d fill budget probe %d rows (limit %d s, frames %d + warmup %d) skipped: whole command time guard" % [stage_no, total_stages, Core.fill_expected_rows().size(), Core.stage_limit_for("fill_budget"), Core.FILL_FRAMES, Core.FILL_WARMUP])
		fb.failed_rows = ["fill stage: " + guard_msg]
		fb["error"] = guard_msg
		errors.append("fill_budget: " + guard_msg)
		result.stage_runs.append(Core.stage_record("fill_budget", false, "skipped_whole_guard", guard_hit_reason, 0.0, false, []))
	else:
		_clear_sandbox_user(sandbox_id)
		var fill_res_path := tmp_results.path_join("fill_budget.json")
		print("MAC_GATE stage %d/%d fill budget probe %d rows (limit %d s, frames %d + warmup %d)" % [stage_no, total_stages, Core.fill_expected_rows().size(), Core.stage_limit_for("fill_budget"), Core.FILL_FRAMES, Core.FILL_WARMUP])
		var frun := await _run_child_stage("fill_budget", "fill-child", fill_res_path, {}, Core.stage_limit_for("fill_budget"), sandbox_root, sandbox_id)
		Core.reset_stock_high_hook_after_stage(not bool(frun.ok), str(frun.error))
		result.stage_runs.append(Core.stage_record("fill_budget", bool(frun.ok), str(frun.get("status", "ok" if bool(frun.ok) else "failed")), str(frun.error), float(frun.elapsed_sec), bool(frun.overrun), frun.argv))
		var fd: Dictionary = frun.data if frun.data is Dictionary else {}
		if fd.is_empty():
			fb.failed_rows = ["fill stage: " + str(frun.error)]
			fb["error"] = str(frun.error)
			errors.append("fill_budget: " + str(frun.error))
		else:
			fb.rows = fd.get("rows", [])
			fb.raw_lines = fd.get("raw_lines", [])
			fb.summary_block = fd.get("summary_block", [])
			fb.failed_rows = fd.get("failed_rows", [])
			fb.frames_per_row = fd.get("frames_per_row", Core.FILL_FRAMES)
			fb.warmup_frames = fd.get("warmup_frames", Core.FILL_WARMUP)
			fb["renderer"] = fd.get("renderer", "")
			fb["tier"] = fd.get("tier", "")
			fb["gpu_path"] = fd.get("gpu_path", "")
			fb["mode"] = "measured"
			if not bool(frun.ok) or not (fb.failed_rows as Array).is_empty():
				if (fb.failed_rows as Array).is_empty():
					fb.failed_rows = ["fill stage: " + str(frun.error)]
				errors.append("fill_budget: " + (str(frun.error) if str(frun.error) != "" else str((fb.failed_rows as Array)[0])))
	stage_no += 1
	# Round 53: 24 perf children run after the fill stage, each under its own limit.
	var perf_lookup := {}
	var live_tier_settings := {}
	for t in Core.TIERS:
		for m in Core.MOMENTS:
			var key := str(t.id) + "/" + str(m.id)
			var perf_stage := "perf_%s_%s" % [str(t.id), str(m.id)]
			if _whole_guard_hit():
				print("MAC_GATE stage %d/%d frame capture %s / %s (limit %d s) skipped: whole command time guard" % [stage_no, total_stages, str(t.label), str(m.id), Core.stage_limit_for(perf_stage)])
				perf_lookup[key] = _null_row(t, m, "skipped_whole_guard")
				result.stage_runs.append(Core.stage_record(perf_stage, false, "skipped_whole_guard", guard_hit_reason, 0.0, false, [], {"tier": str(t.id), "moment": str(m.id)}))
				stage_no += 1
				continue
			_clear_sandbox_user(sandbox_id)
			var pres_path := tmp_results.path_join("perf_%s_%s.json" % [str(t.id), str(m.id)])
			print("MAC_GATE stage %d/%d frame capture %s / %s (limit %d s)" % [stage_no, total_stages, str(t.label), str(m.id), Core.stage_limit_for(perf_stage)])
			var prun := await _run_child_stage(perf_stage, "perf-child", pres_path, {"tier": str(t.id), "moment": str(m.id)}, Core.stage_limit_for(perf_stage), sandbox_root, sandbox_id)
			# Reset the tools-only hook in the coordinator too, even if the child failed or was killed.
			Core.reset_stock_high_hook_after_stage(not bool(prun.ok), str(prun.error))
			result.stage_runs.append(Core.stage_record(perf_stage, bool(prun.ok), str(prun.get("status", "ok" if bool(prun.ok) else "failed")), str(prun.error), float(prun.elapsed_sec), bool(prun.overrun), prun.argv, {"tier": str(t.id), "moment": str(m.id)}))
			var pd: Dictionary = prun.data if prun.data is Dictionary else {}
			if pd.is_empty():
				perf_lookup[key] = _null_row(t, m, str(prun.error), true)
			else:
				var applicable: bool = bool(pd.get("applicable", true))
				var rows: Array = pd.get("rows", [])
				if not rows.is_empty() and rows[0] is Dictionary:
					perf_lookup[key] = rows[0]
					if rows[0].get("active_settings") is Dictionary and not (rows[0].active_settings as Dictionary).is_empty():
						live_tier_settings[str(t.id)] = rows[0].active_settings
				else:
					perf_lookup[key] = _null_row(t, m, str(prun.error), applicable)
			if not bool(prun.ok) and not (pd.has("applicable") and not bool(pd.applicable)):
				errors.append("perf %s/%s: %s" % [str(t.id), str(m.id), str(prun.error)])
			stage_no += 1
	for fr_row in fb.failed_rows:
		print("MAC_GATE_FILL_FAILED row=" + str(fr_row))
	print("MAC_GATE_FILL_BLOCK_BEGIN")
	for line in fb.summary_block:
		print(str(line))
	print("MAC_GATE_FILL_BLOCK_END")
	var final_rows: Array = []
	for t in Core.TIERS:
		for m in Core.MOMENTS:
			final_rows.append(perf_lookup.get(str(t.id) + "/" + str(m.id), _null_row(t, m, "missing")))
	result.perf = final_rows
	for tr in result.tiers:
		if live_tier_settings.has(str(tr.id)):
			tr.settings = live_tier_settings[str(tr.id)]
			tr.settings_source = "measured"
	result.summary = Core.build_summary(final_rows, _display_path(out_arg), _display_rel_shots(shots_abs), true, false)
	result.summary["note"] = "One run on this Mac. Causes are candidates from settings and rows, not a profiler result."
	result["summary_paths"] = {"json": _display_path(out_arg), "screenshots": _display_rel_shots(shots_abs)}
	result["ok"] = errors.is_empty()
	if errors.is_empty():
		result["failed_stage"] = null
		result["reason"] = ""
	else:
		var failed_stage := "coordinator"
		for sr in result.stage_runs:
			if sr is Dictionary and not bool(sr.get("ok", true)):
				failed_stage = str(sr.get("stage", "coordinator"))
				break
		result["failed_stage"] = failed_stage
		result["reason"] = str(errors[0])
	result["limits"] = Core.stage_limits()
	result["errors"] = errors
	if not _write_json(out_abs, result):
		printerr("MAC_GATE_WRITE_FAILED " + out_abs)
		errors.append("cannot write JSON report")
		result["errors"] = errors
		result["ok"] = false
	_cleanup_sandbox(sandbox_root, sandbox_id)
	_cleanup_dir(tmp_results)
	_print_coord_summary(result, out_abs, shots_abs)
	quit(0 if errors.is_empty() else 2)

func _child_fill() -> void:
	var out_abs := _abs_path(str(args.out))
	var res := {
		"ok": false, "error": "", "status": "failed", "rows": [], "raw_lines": [],
		"summary_block": [], "failed_rows": [], "errors": [],
		"frames_per_row": Core.FILL_FRAMES, "warmup_frames": Core.FILL_WARMUP,
		"renderer": QTS.renderer_label(), "display_server": DisplayServer.get_name(),
		"user_data_dir": OS.get_user_data_dir(),
	}
	var main: Node = null
	var failed := true
	var fail_reason := "fill child did not finish"
	_setup_sandbox_profile()
	QTS.probe_mode = true
	root.content_scale_size = Vector2i(Core.BENCH_SIZE[0], Core.BENCH_SIZE[1])
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	DisplayServer.window_set_size(Vector2i(Core.BENCH_SIZE[0], Core.BENCH_SIZE[1]))
	root.size = Vector2i(Core.BENCH_SIZE[0], Core.BENCH_SIZE[1])
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(4)
	var menu = main.get_node("UI/Menu")
	var gm = main.get_node("GameManager")
	# Keep the detected hardware path: Intel Mac uses High Intel as the default row.
	menu._set_tier(2)
	QTS.probe_mode = true
	FillSwitchScript.reset_all()
	await _frames(2)
	if gm == null or menu == null:
		fail_reason = "fill child could not find menu or GameManager"
	else:
		var probe = FillProbeScript.new()
		probe.name = "FillBudgetProbe"
		probe.main = main
		root.add_child(probe)
		await _frames(1)
		var plan: Dictionary = probe.build_plan("gate", "all")
		var pr: Dictionary = await probe.run_plan(plan, Core.FILL_FRAMES, Core.FILL_WARMUP)
		res["rows"] = pr.get("rows", [])
		res["raw_lines"] = pr.get("raw_lines", [])
		res["summary_block"] = pr.get("summary_block", [])
		res["failed_rows"] = pr.get("failed_rows", [])
		res["errors"] = pr.get("errors", [])
		res["frames_per_row"] = pr.get("frames_per_row", Core.FILL_FRAMES)
		res["warmup_frames"] = pr.get("warmup_frames", Core.FILL_WARMUP)
		res["renderer"] = pr.get("renderer", QTS.renderer_label())
		res["headless"] = pr.get("headless", DisplayServer.get_name() == "headless")
		res["tier"] = pr.get("tier", "")
		res["gpu_path"] = pr.get("gpu_path", "")
		failed = not bool(pr.get("ok", false))
		fail_reason = "" if not failed else str(pr.get("error", "one or more fill rows failed"))
	res["ok"] = not failed
	res["status"] = "ok" if not failed else "failed_rows"
	res["error"] = fail_reason
	_reset_hook_cleanup(failed, fail_reason)
	_write_json(out_abs, res)
	print("MAC_GATE_CHILD fill ok=%s rows=%d failed=%d tier=\"%s\" renderer=%s" % [str(res.ok), (res.rows as Array).size(), (res.failed_rows as Array).size(), str(res.get("tier", "")), str(res.get("renderer", ""))])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	if main != null and is_instance_valid(main):
		main.queue_free()
	await _frames(2)
	quit(0 if bool(res.ok) else 1)

func _whole_guard_hit() -> bool:
	return float(Time.get_ticks_msec() - _run_started_ms) / 1000.0 >= float(Core.WHOLE_LIMIT_SEC)

func _startup_summary(runs: Array) -> Dictionary:
	var start_vals: Array = []
	var play_vals: Array = []
	var launch_vals: Array = []
	var stack_vals: Array = []
	var cloud_vals: Array = []
	var wait_vals: Array = []
	var draw_vals: Array = []
	var first_boot_timing: Dictionary = {}
	var ok_runs := 0
	for r in runs:
		if r is Dictionary and bool(r.get("ok", false)):
			ok_runs += 1
			if first_boot_timing.is_empty() and r.get("boot_timing") is Dictionary:
				first_boot_timing = (r.boot_timing as Dictionary).duplicate(true)
			if r.get("process_start_to_title_ms") != null:
				start_vals.append(float(r.process_start_to_title_ms))
			if r.get("title_to_first_playable_ms") != null:
				play_vals.append(float(r.title_to_first_playable_ms))
			if r.get("launch_request_to_mission_ready_ms") != null:
				launch_vals.append(float(r.launch_request_to_mission_ready_ms))
			if r.get("stack_spawn_count") != null:
				stack_vals.append(float(r.stack_spawn_count))
			if r.get("cloud_shell_rebuilds") != null:
				cloud_vals.append(float(r.cloud_shell_rebuilds))
			if r.get("loader_process_waits") != null:
				wait_vals.append(float(r.loader_process_waits))
			if r.get("loader_post_draw_waits") != null:
				draw_vals.append(float(r.loader_post_draw_waits))
	return {
		"method": "three separate cold child processes with an empty sandbox user profile; process start to drawn title, then the real Campaign FLY path (Campaign step 1 primary button) to the first drawn playable flight frame",
		"launch_path": "campaign_fly",
		"runs": runs,
		"valid_runs": ok_runs,
		"median_process_start_to_title_ms": _median_exact(start_vals, 3),
		"median_title_to_first_playable_ms": _median_exact(play_vals, 3),
		"median_launch_request_to_mission_ready_ms": _median_exact(launch_vals, 3),
		"median_launch_stack_spawns": _median_exact(stack_vals, 3),
		"median_cloud_shell_rebuilds": _median_exact(cloud_vals, 3),
		"median_loader_process_waits": _median_exact(wait_vals, 3),
		"median_loader_post_draw_waits": _median_exact(draw_vals, 3),
		"boot_timing": first_boot_timing,
		"note": "Median is null unless all three cold runs are valid.",
	}

func _median_exact(vals: Array, required: int) -> Variant:
	if vals.size() < required or vals.is_empty():
		return null
	var s: Array = vals.duplicate()
	s.sort()
	var n := s.size()
	if n % 2 == 1:
		return snappedf(float(s[n / 2]), 0.01)
	return snappedf((float(s[n / 2 - 1]) + float(s[n / 2])) * 0.5, 0.01)

func _failed_shots_result(sh: Dictionary, reason: String) -> Dictionary:
	var out: Array = []
	for s in Core.screenshot_entries(str(sh.get("folder", ""))):
		var e: Dictionary = (s as Dictionary).duplicate(true)
		e["status"] = "failed_stage"
		e["error"] = reason
		e["captured"] = false
		out.append(e)
	sh["shots"] = out
	sh["captured_count"] = 0
	sh["failed_count"] = out.size()
	return sh

func _print_coord_summary(result: Dictionary, out_abs: String, shots_abs: String) -> void:
	var s: Dictionary = result.get("summary", {})
	print("MAC_GATE_SUMMARY worst_tier=%s worst_moment=%s worst_fps=%s" % [str(s.get("worst_tier", "null")), str(s.get("worst_moment", "null")), str(s.get("worst_fps", "null"))])
	var causes: Array = s.get("likely_causes", [])
	for i in causes.size():
		var c: Dictionary = causes[i]
		print("MAC_GATE_CAUSE %d: %s [%s] — %s" % [i + 1, str(c.get("label", "")), str(c.get("confidence", "")), str((c.get("evidence", []) as Array)[0] if not (c.get("evidence", []) as Array).is_empty() else "")])
	_print_paths_and_done(result, out_abs, shots_abs)

func _print_paths_and_done(result: Dictionary, out_abs: String, shots_abs: String) -> void:
	if FileAccess.file_exists(out_abs):
		print("MAC_GATE_JSON " + out_abs)
	if DirAccess.dir_exists_absolute(shots_abs):
		print("MAC_GATE_SHOTS " + shots_abs)
	var errs: Array = result.get("errors", [])
	var ok := bool(result.get("ok", errs.is_empty()))
	print("MAC_GATE_DONE ok=%s errors=%d" % ["true" if ok else "false", errs.size()])

func _fail_coordinator(result: Dictionary, out_abs: String, shots_abs: String, failed_stage: String, reason: String, sandbox_root: String = "", sandbox_id: String = "", stage_runs: Array = []) -> void:
	if sandbox_root != "":
		_cleanup_sandbox(sandbox_root, sandbox_id)
	var small := Core.build_failure_result(str(result.get("run_id", "")), str(result.get("generated_at", "")), failed_stage, reason)
	if not stage_runs.is_empty():
		small["stage_runs"] = stage_runs
	if not _write_json(out_abs, small):
		printerr("MAC_GATE_WRITE_FAILED " + out_abs)
	print("MAC_GATE_FAILED stage=%s reason=%s" % [failed_stage, reason])
	_print_paths_and_done(small, out_abs, shots_abs)
	quit(2)

# ---- coordinator process helpers and safe sandbox

func _run_raw_process(cmd_args: Array, limit_sec: float) -> Dictionary:
	var pid := OS.create_process(OS.get_executable_path(), PackedStringArray(cmd_args))
	if pid <= 0:
		return {"ok": false, "overrun": false, "elapsed_sec": 0.0, "error": "could not start process"}
	var t0 := Time.get_ticks_msec()
	var overrun := false
	while OS.is_process_running(pid):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > limit_sec:
			overrun = true
			OS.kill(pid)
			await _frames(2)
			break
		await process_frame
	var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
	var code := OS.get_process_exit_code(pid)
	if overrun:
		return {"ok": false, "overrun": true, "elapsed_sec": snappedf(elapsed, 0.01), "error": "stage overran the %d s limit and was killed" % int(limit_sec)}
	return {"ok": code == 0, "overrun": false, "elapsed_sec": snappedf(elapsed, 0.01), "error": "" if code == 0 else "process exited with code %d" % code, "exit_code": code}

func _run_child_stage(stage: String, role: String, result_path: String, extra: Dictionary, limit_sec: float, sandbox_root: String, sandbox_id: String) -> Dictionary:
	var opts: Dictionary = extra.duplicate()
	opts["launch_wall"] = Time.get_unix_time_from_system()
	opts["sandbox_id"] = sandbox_id
	var user_args: Array = Core.child_args(role, result_path, opts)
	var full: Array = ["--path", sandbox_root, "--script", "res://tools/mac_gate.gd", "--"]
	full.append_array(user_args)
	var pid := OS.create_process(OS.get_executable_path(), PackedStringArray(full))
	if pid <= 0:
		Core.reset_stock_high_hook_after_stage(true, "could not start child")
		return {"ok": false, "overrun": false, "status": "failed", "elapsed_sec": 0.0, "error": "could not start child process", "data": {}, "argv": user_args}
	var t0 := Time.get_ticks_msec()
	var overrun := false
	while OS.is_process_running(pid):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > limit_sec:
			overrun = true
			OS.kill(pid)
			await _frames(2)
			break
		await process_frame
	var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
	var code := OS.get_process_exit_code(pid)
	var data := _read_json(result_path) if result_path != "" else {}
	if overrun:
		Core.reset_stock_high_hook_after_stage(true, "stage overrun")
		return {"ok": false, "overrun": true, "status": "killed", "elapsed_sec": snappedf(elapsed, 0.01), "error": "stage overran the %d s limit and was killed" % int(limit_sec), "data": data, "exit_code": code, "argv": user_args}
	var err := ""
	if code != 0:
		err = str(data.get("error", "")) if data is Dictionary else ""
		if err == "":
			err = "child exited with code %d" % code
	return {"ok": code == 0, "overrun": false, "status": "ok" if code == 0 else "failed", "elapsed_sec": snappedf(elapsed, 0.01), "error": err, "data": data, "exit_code": code, "argv": user_args}

func _dir_size_bytes(path_abs: String, excludes: Array) -> int:
	var total := 0
	var stack: Array = [path_abs]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		var da := DirAccess.open(d)
		if da == null:
			continue
		da.list_dir_begin()
		var name := da.get_next()
		while name != "":
			if name == "." or name == "..":
				name = da.get_next()
				continue
			var full := d.path_join(name)
			var rel := full.substr(path_abs.length()).trim_prefix("/")
			var top := rel.split("/")[0]
			if da.current_is_dir():
				if not excludes.has(top) and name != ".git":
					stack.append(full)
			else:
				var f := FileAccess.open(full, FileAccess.READ)
				if f != null:
					total += f.get_length()
					f.close()
			name = da.get_next()
		da.list_dir_end()
	return total

func _copy_tree(src: String, dst: String, excludes: Array) -> Dictionary:
	var copied := 0
	var stack: Array = [["", src]]
	var dir := DirAccess.open(src)
	if dir == null:
		return {"ok": false, "files": 0, "error": "cannot open project root"}
	dir.list_dir_begin()
	var nm := dir.get_next()
	while nm != "":
		if nm == "." or nm == ".." or excludes.has(nm) or nm == ".git":
			nm = dir.get_next()
			continue
		stack.append([nm, src.path_join(nm)])
		nm = dir.get_next()
	dir.list_dir_end()
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var rel: String = str(pair[0])
		var sp: String = str(pair[1])
		if rel == "":
			continue
		var dp := dst.path_join(rel)
		var sd := DirAccess.open(sp)
		if sd != null:
			var mk := DirAccess.make_dir_recursive_absolute(dp)
			if mk != OK and mk != ERR_ALREADY_EXISTS:
				return {"ok": false, "files": copied, "error": "cannot create " + dp}
			sd.list_dir_begin()
			var child := sd.get_next()
			while child != "":
				if child != "." and child != ".." and child != ".git":
					stack.append([rel.path_join(child), sp.path_join(child)])
				child = sd.get_next()
			sd.list_dir_end()
		else:
			var err := DirAccess.copy_absolute(sp, dp)
			if err != OK:
				return {"ok": false, "files": copied, "error": "copy failed for " + rel}
			copied += 1
	return {"ok": true, "files": copied, "error": ""}

func _prepare_sandbox(sandbox_root: String, sandbox_id: String) -> Dictionary:
	var src_root := ProjectSettings.globalize_path("res://")
	# .godot is not copied as editor state. Only .godot/imported is copied below.
	var excludes := [".git", ".godot", "build", "docs", "tests", "addons"]
	var size_excludes := ["build", "docs", "tests", "addons"]
	var t0 := Time.get_ticks_msec()
	var needed := _dir_size_bytes(src_root, size_excludes)
	var df := _free_bytes_kb(sandbox_root.get_base_dir())
	if df >= 0 and df < (needed / 1024) * 2 + 256000:
		return {"ok": false, "error": "disk space is short: need about %d MB, have %d MB" % [int((needed / 1048576) * 2 + 256), int(df / 1024)]}
	_cleanup_dir(sandbox_root)
	var mk := DirAccess.make_dir_recursive_absolute(sandbox_root)
	if mk != OK and mk != ERR_ALREADY_EXISTS:
		return {"ok": false, "error": "cannot create temporary project copy"}
	var cp := _copy_tree(src_root, sandbox_root, excludes)
	if not bool(cp.ok):
		_cleanup_dir(sandbox_root)
		return {"ok": false, "error": str(cp.error)}
	var import_mode := Core.import_mode_for(src_root)
	var cache_files := 0
	if import_mode == "cache_copied":
		var cache_src := Core.import_cache_dir(src_root)
		var cache_dst := Core.import_cache_dir(sandbox_root)
		DirAccess.make_dir_recursive_absolute(cache_dst)
		var cc := _copy_tree(cache_src, cache_dst, [])
		if bool(cc.ok) and int(cc.files) > 0:
			cache_files = int(cc.files)
		else:
			# A broken cache copy falls back to a full import.
			_cleanup_dir(sandbox_root.path_join(".godot"))
			import_mode = "full_import"
	if float(Time.get_ticks_msec() - t0) / 1000.0 > float(Core.IMPORT_LIMIT_SEC):
		_cleanup_dir(sandbox_root)
		return {"ok": false, "error": "project copy overran the %d s setup limit" % Core.IMPORT_LIMIT_SEC}
	var pg_path := sandbox_root.path_join("project.godot")
	var pg := FileAccess.get_file_as_string(pg_path)
	if pg == "":
		_cleanup_dir(sandbox_root)
		return {"ok": false, "error": "project.godot missing in temporary copy"}
	pg = pg.replace("config/name=\"Aether Space Program\"", "config/name=\"%s\"" % sandbox_id)
	pg = pg.replace("config/custom_user_dir_name=\"AetherSpaceProgram\"", "config/custom_user_dir_name=\"%s\"" % sandbox_id)
	var wf := FileAccess.open(pg_path, FileAccess.WRITE)
	if wf == null:
		_cleanup_dir(sandbox_root)
		return {"ok": false, "error": "cannot rename temporary project"}
	wf.store_string(pg)
	wf.close()
	if not pg.contains(sandbox_id):
		_cleanup_dir(sandbox_root)
		return {"ok": false, "error": "temporary project name was not applied"}
	print("MAC_GATE sandbox=%s files=%d size_mb=%.1f import_mode=%s cache_files=%d (excluded .git, build, docs, tests; .godot editor state not copied)" % [sandbox_root, int(cp.files), float(needed) / 1048576.0, import_mode, cache_files])
	return {"ok": true, "error": "", "import_mode": import_mode, "cache_files": cache_files}

func _free_bytes_kb(path_abs: String) -> int:
	var out: Array = []
	if not FileAccess.file_exists("/bin/df"):
		return -1
	var code := OS.execute("/bin/df", ["-Pk", path_abs], out, false)
	if code != 0 or out.is_empty():
		return -1
	var lines := str(out[0]).strip_edges().split("\n")
	if lines.size() < 2:
		return -1
	var cols := str(lines[lines.size() - 1]).split(" ", false)
	if cols.size() < 4 or not str(cols[3]).is_valid_int():
		return -1
	return int(cols[3])

func _sandbox_user_dir(sandbox_id: String) -> String:
	if OS.get_name() == "macOS":
		return OS.get_user_data_dir().get_base_dir().path_join(sandbox_id)
	return ""

func _clear_sandbox_user(sandbox_id: String) -> void:
	if not sandbox_id.begins_with("AetherMacGateSandbox_"):
		return
	var p := _sandbox_user_dir(sandbox_id)
	if p != "":
		_cleanup_dir(p)

func _cleanup_dir(path_abs: String) -> void:
	if path_abs == "" or not DirAccess.dir_exists_absolute(path_abs):
		return
	var da := DirAccess.open(path_abs)
	if da == null:
		return
	da.list_dir_begin()
	var nm := da.get_next()
	while nm != "":
		if nm != "." and nm != "..":
			var p := path_abs.path_join(nm)
			if da.current_is_dir():
				_cleanup_dir(p)
			else:
				DirAccess.remove_absolute(p)
		nm = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(path_abs)

func _cleanup_sandbox(sandbox_root: String, sandbox_id: String) -> void:
	_clear_sandbox_user(sandbox_id)
	_cleanup_dir(sandbox_root)
