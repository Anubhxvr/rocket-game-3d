extends SceneTree
## Round 53 checks for the Mac gate tool.
## - Perf child clears its failure reason, writes real rows and real errors.
## - Early perf failures stop before the world load.
## - Fill runs before the 24 perf children inside a 9,000 s guard; limits match docs/JSON.
## - A stale or missing script class cache is detected and refreshed with headless import,
##   with no tracked file changes.
## - Dry-run still passes with null FPS and no PNG files.

const Core = preload("res://tools/mac_gate_core.gd")

var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R53_CHECK: " + msg)

func run() -> void:
	await _run_all()
	var ok := failures.is_empty()
	print("ROUND53_GATE_CHECKS %s checks=%d failures=%d" % ["PASS" if ok else "FAIL", checks, failures.size()])
	quit(0 if ok else 1)

func _run_all() -> void:
	_test_limits_and_order()
	_test_perf_reasons()
	await _test_fast_child_failure()
	await _test_cache_refresh_and_dry_run()

func _test_limits_and_order() -> void:
	var t: Dictionary = Core.STAGE_LIMIT_TABLE
	check(int(t.perf) == 300, "perf stage limit is 300 s")
	check(int(t.fill_budget) == 1800, "fill stage limit stays 1800 s")
	check(int(t.whole_command) == 9000, "whole command guard is 9000 s")
	check(int(t.startup) == 240 and int(t.screenshots) == 1800 and int(t.sandbox_import) == 300 and int(t.prepare_copy) == 300, "other limits stay unchanged")
	var lim: Dictionary = Core.stage_limits()
	check(int(lim.normal) == 300 and int(lim.whole_command) == 9000 and int(lim.fill) == 1800, "stage_limits() reports round 53 values")
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	var fill_pos := gate_src.find("Round 53: fill runs before the 24 perf children")
	var perf_pos := gate_src.find("Round 53: 24 perf children run after the fill stage")
	check(fill_pos >= 0 and perf_pos > fill_pos, "fill stage source sits before the perf stage loop")
	var fill_print := gate_src.find("fill budget probe %d rows")
	var perf_print := gate_src.find("frame capture %s / %s")
	check(fill_print >= 0 and perf_print > fill_print, "fill print runs before perf prints")
	check(not gate_src.contains("var fail_reason := \"perf child did not finish\""), "old perf placeholder is gone")
	check(gate_src.contains("Core.finalize_perf_child("), "perf child builds its result through the core helper")
	var doc := FileAccess.get_file_as_string("res://docs/mac-gate-how-to.md")
	check(doc.contains("9,000 seconds") and doc.contains("150 minutes"), "how-to doc states the 9000 s guard")
	check(not doc.contains("60 minutes (3,600 seconds)") and not doc.contains("60-minute guard"), "how-to doc has no stale 3600 s guard")
	check(doc.contains("stops at 300 seconds") and doc.contains("stops at 1,800 seconds"), "how-to doc states the stage limits")
	check(doc.contains("global_script_class_cache.cfg") and doc.contains("headless import"), "how-to doc notes the cache refresh")

func _test_perf_reasons() -> void:
	var res := {"tier": "low", "moment": "pad", "applicable": true, "ok": false, "error": "", "rows": []}
	var good_row := {"tier": "low", "moment": "pad", "avg_fps": 30.0, "valid": true}
	var ok_res: Dictionary = Core.finalize_perf_child(res, "", [good_row])
	check(bool(ok_res.ok) == true and str(ok_res.error) == "", "empty fail_reason is a success with empty error")
	check((ok_res.rows as Array).size() == 1 and float(ok_res.rows[0].avg_fps) == 30.0, "success keeps the measured row")
	var reason := "no current stack after mission start"
	var bad_res: Dictionary = Core.finalize_perf_child(res, reason, [])
	check(bool(bad_res.ok) == false and str(bad_res.error) == reason, "deliberate failure keeps its real reason")
	check(str(bad_res.error) != "perf child did not finish", "failure error is not the old placeholder")
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	var clear_pos := gate_src.find("var fail_reason := \"\"")
	var measure_pos := gate_src.find("if fail_reason == \"\":", clear_pos)
	var row_pos := gate_src.find("_measure_row(tier_def, moment_def, main, gm, stack)", measure_pos)
	check(clear_pos >= 0 and measure_pos > clear_pos and row_pos > measure_pos, "fail_reason is cleared before the success check and measure")
	var pre_bad: Dictionary = Core.perf_precheck({}, Core.moment_by_id("pad"), "full")
	check(bool(pre_bad.ok) == false and bool(pre_bad.applicable) == true and str(pre_bad.error).contains("invalid tier or moment"), "invalid tier fails fast with a real reason")
	var pre_intel: Dictionary = Core.perf_precheck(Core.tier_by_id("high_intel"), Core.moment_by_id("pad"), "full")
	check(bool(pre_intel.ok) == false and bool(pre_intel.applicable) == false and str(pre_intel.error) == "not_applicable_not_intel_mac", "Intel tier on non-Intel stops as not applicable before load")
	var pre_ok: Dictionary = Core.perf_precheck(Core.tier_by_id("high"), Core.moment_by_id("pad"), "full")
	check(bool(pre_ok.ok) == true and str(pre_ok.error) == "", "valid tier passes the precheck")
	var perf_start := gate_src.find("func _child_perf()")
	var pre_pos := gate_src.find("Core.perf_precheck(", perf_start)
	var load_pos := gate_src.find("load(\"res://scenes/main.tscn\")", pre_pos)
	check(perf_start >= 0 and pre_pos > perf_start and load_pos > pre_pos, "perf precheck runs before the main scene load")
	check(gate_src.contains("_perf_write_failure(out_abs, res, \"main scene did not load: res://scenes/main.tscn\", rows)"), "load failure writes a real reason before stopping")

func _test_fast_child_failure() -> void:
	var out_path := "/tmp/round53_fast_child_%d.json" % OS.get_process_id()
	DirAccess.remove_absolute(out_path)
	var argv: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "tools/mac_gate.gd", "--", "--role=perf-child", "--tier=low", "--moment=pad", "--out=" + out_path]
	var t0 := Time.get_ticks_msec()
	var out: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray(argv), out, true)
	var elapsed_ms := Time.get_ticks_msec() - t0
	var txt := "\n".join(out)
	check(code == 2, "headless perf child exits 2 (needs real Mac renderer)")
	check(txt.contains("MAC_GATE_CHILD_NEEDS_REAL_MAC_RENDERER"), "child failure names what went wrong")
	check(elapsed_ms < 15000, "child failure stops fast, got %d ms" % elapsed_ms)

func _hash_tree(path_abs: String, skip_dirs: Array) -> Dictionary:
	var out := {}
	var stack: Array = [path_abs]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		var da := DirAccess.open(d)
		if da == null:
			continue
		da.list_dir_begin()
		var n := da.get_next()
		while n != "":
			if n != "." and n != "..":
				var p := d.path_join(n)
				if da.current_is_dir():
					if not skip_dirs.has(n):
						stack.append(p)
				else:
					out[p] = FileAccess.get_sha256(p) + ":" + str(FileAccess.get_file_as_bytes(p).size())
			n = da.get_next()
		da.list_dir_end()
	return out

func _test_cache_refresh_and_dry_run() -> void:
	var pid := OS.get_process_id()
	var src_root := ProjectSettings.globalize_path("res://")
	var tmp := "/tmp/round53_gate_project_%d" % pid
	_rm_tree(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	for sub in ["scripts", "scenes", "tools", "assets"]:
		OS.execute("/bin/cp", ["-R", src_root.path_join(sub), tmp.path_join(sub)])
	OS.execute("/bin/cp", [src_root.path_join("project.godot"), tmp.path_join("project.godot")])
	OS.execute("/bin/cp", [src_root.path_join("default_bus_layout.tres"), tmp.path_join("default_bus_layout.tres")])
	# Reuse the import cache so the refresh import is quick.
	var cache_src := src_root.path_join(".godot").path_join("imported")
	if DirAccess.dir_exists_absolute(cache_src):
		DirAccess.make_dir_recursive_absolute(tmp.path_join(".godot"))
		OS.execute("/bin/cp", ["-R", cache_src, tmp.path_join(".godot").path_join("imported")])
	# Write a stale cache that lacks the project classes.
	var stale_cache := tmp.path_join(".godot").path_join("global_script_class_cache.cfg")
	DirAccess.make_dir_recursive_absolute(stale_cache.get_base_dir())
	var sf := FileAccess.open(stale_cache, FileAccess.WRITE)
	if sf != null:
		sf.store_string("list=[]\n")
		sf.close()
	var status: Dictionary = Core.script_class_cache_status(tmp)
	check(bool(status.stale) == true and not bool(status.ok), "stale cache is detected")
	check((status.missing_classes as Array).has("BootTiming"), "detection names the missing BootTiming class")
	check(Core.script_class_cache_status(tmp.path_join("no_such_project")).stale == true, "missing cache is reported as stale")
	var before := _hash_tree(tmp, [".godot", ".git"])
	var out_path := tmp.path_join(".godot").path_join("dry_out.json")
	var shots_path := tmp.path_join(".godot").path_join("dry_shots")
	var argv: Array = ["--headless", "--path", tmp, "--script", "tools/mac_gate.gd", "--", "--dry-run", "--out=" + out_path, "--screenshots-dir=" + shots_path]
	var out: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray(argv), out, true)
	var txt := "\n".join(out)
	check(code == 0, "gate dry-run on stale cache exits 0: " + txt.right(240))
	check(txt.contains("MAC_GATE script class cache stale"), "gate reports the stale cache")
	check(txt.contains("MAC_GATE script class cache refreshed with headless import"), "gate refreshes the cache with headless import")
	var after := _hash_tree(tmp, [".godot", ".git"])
	var tracked_same := before.size() > 0
	for k in before:
		if not after.has(k) or after[k] != before[k]:
			tracked_same = false
	var extra_ok := true
	for k in after:
		if not before.has(k) and not (str(k).ends_with(".import") or str(k).ends_with(".uid")):
			extra_ok = false
	check(tracked_same and extra_ok, "no tracked project file changes during cache refresh (new .import/.uid sidecars allowed)")
	var cache_txt := FileAccess.get_file_as_string(stale_cache)
	check(cache_txt.contains("BootTiming"), "refreshed cache contains BootTiming")
	check(bool(Core.script_class_cache_status(tmp).ok), "cache status is healthy after the refresh")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(out_path)) if FileAccess.file_exists(out_path) else null
	check(parsed is Dictionary, "dry-run JSON parses after refresh")
	if parsed is Dictionary:
		var j: Dictionary = parsed
		check(bool(j.ok) == true, "dry-run JSON is ok")
		check(j.get("script_cache") is Dictionary and bool(j.script_cache.stale) == true and bool(j.script_cache.refreshed) == true, "dry-run JSON records stale and refreshed cache")
		check(int(j.limits.whole_command) == 9000 and int(j.limits.normal) == 300 and int(j.limits.fill) == 1800, "dry-run JSON limits match the new table")
		var perf: Array = j.perf
		check(perf.size() == 24, "dry-run has 24 perf rows")
		var null_fps := true
		for r in perf:
			if r.avg_fps != null or r.one_percent_low_fps != null:
				null_fps = false
		check(null_fps, "dry-run perf rows keep null FPS")
		var shots: Array = j.screenshots.shots
		var no_png := true
		for s in shots:
			if bool(s.get("captured", false)):
				no_png = false
		check(no_png and shots.size() == 33, "dry-run marks 33 shots not captured")
		check(not DirAccess.dir_exists_absolute(shots_path) or DirAccess.open(shots_path).get_files().is_empty(), "dry-run writes no PNG files")
	check(txt.contains("MAC_GATE_DONE ok=true errors=0"), "dry-run ends ok")
	_rm_tree(tmp)

func _rm_tree(path_abs: String) -> void:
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
				_rm_tree(p)
			else:
				DirAccess.remove_absolute(p)
		nm = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(path_abs)
