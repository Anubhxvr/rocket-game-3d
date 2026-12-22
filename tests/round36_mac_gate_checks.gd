extends SceneTree
## Round 36 Mac evidence gate checks. Pure rules first; later steps add the
## dry-run child process and the tier-hook guards.

const CoreScript = preload("res://tools/mac_gate_core.gd")

var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R36_CHECK: " + msg)

func run() -> void:
	await _run_all()

func _run_all() -> void:
	_test_matrix()
	_test_args_and_paths()
	_test_stats()
	_test_causes()
	_test_tier_hook()
	_test_import_cache_rules()
	_test_child_argv_contract()
	await _test_child_process_parser()
	await _test_dry_run_process()
	await _test_failure_process()
	var ok := failures.is_empty()
	print("ROUND36_MAC_GATE_CHECKS %s checks=%d failures=%d" % ["PASS" if ok else "FAIL", checks, failures.size()])
	quit(0 if ok else 1)

func _test_matrix() -> void:
	check(CoreScript.ROUND == 36, "round is 36")
	check(CoreScript.TIERS.size() == 4, "four tiers")
	var ids: Array = []
	for t in CoreScript.TIERS:
		ids.append(str(t.id))
	check(ids == ["low", "balanced", "high", "high_intel"], "tier order Low, Balanced, stock High, Intel High")
	check(bool(CoreScript.tier_by_id("high").force_full), "stock High forces the full GPU path")
	check(not bool(CoreScript.tier_by_id("high_intel").force_full), "Intel High uses detected hardware path")
	check(bool(CoreScript.tier_by_id("high_intel").requires_intel), "Intel High requires an Intel Mac")
	check(float(CoreScript.tier_by_id("high").planned_settings.resolution_scale) == 1.0, "stock High scale 1.0")
	check(str(CoreScript.tier_by_id("high").planned_settings.msaa) == "2x", "stock High uses MSAA 2x")
	check(is_equal_approx(float(CoreScript.tier_by_id("high_intel").planned_settings.resolution_scale), 0.85), "Intel High scale 0.85")
	check(bool(CoreScript.tier_by_id("high_intel").planned_settings.fxaa), "Intel High uses FXAA")
	check(int(CoreScript.tier_by_id("high_intel").planned_settings.cloud_shell_count) == 1, "Intel High starts with one shell")
	check(CoreScript.MOMENTS.size() == 6, "six moments (round 51 adds coast, near_planet and menu)")
	check(str(CoreScript.MOMENTS[0].id) == "pad" and float(CoreScript.MOMENTS[0].alt_m) == 5.0 and float(CoreScript.MOMENTS[0].throttle) == 0.0, "pad is 5 m at zero throttle")
	check(str(CoreScript.MOMENTS[1].id) == "ascent" and float(CoreScript.MOMENTS[1].alt_m) == 5000.0 and is_equal_approx(float(CoreScript.MOMENTS[1].throttle), 0.85), "ascent is 5 km at 0.85 throttle")
	check(str(CoreScript.MOMENTS[2].id) == "vacuum" and float(CoreScript.MOMENTS[2].alt_m) == 34000.0 and is_equal_approx(float(CoreScript.MOMENTS[2].throttle), 0.85), "vacuum is 34 km at 0.85 throttle")
	check(str(CoreScript.MOMENTS[3].id) == "coast" and float(CoreScript.MOMENTS[3].alt_m) == 34000.0 and float(CoreScript.MOMENTS[3].throttle) == 0.0, "coast is in orbit at zero throttle")
	check(str(CoreScript.MOMENTS[4].id) == "near_planet" and float(CoreScript.MOMENTS[4].alt_m) == 100000.0 and float(CoreScript.MOMENTS[4].throttle) == 0.0, "near_planet is a close approach at zero throttle")
	check(str(CoreScript.MOMENTS[5].id) == "menu" and str(CoreScript.MOMENTS[5].scene) == "menu", "menu moment uses the menu scene")
	check(CoreScript.SCREENS.size() == 11, "eleven screens")
	check(CoreScript.SHOT_SIZES.size() == 3, "three screenshot sizes")
	check(CoreScript.SHOT_SIZES[0] == [844, 390] and CoreScript.SHOT_SIZES[1] == [1280, 720] and CoreScript.SHOT_SIZES[2] == [1565, 720], "screenshot sizes exact")
	var shots: Array = CoreScript.screenshot_entries("res://docs/screenshots/run/")
	check(shots.size() == 33, "33 screenshot entries")
	var names := {}
	for s in shots:
		names[str(s.file)] = true
		check(int(s.target_width) > 0 and int(s.target_height) > 0, "shot target size present: " + str(s.file))
		check(str(s.path) == "res://docs/screenshots/run/" + str(s.file), "shot path stable: " + str(s.file))
	check(names.size() == 33, "all screenshot names unique")
	check(names.has("flight_pad_844x390.png") and names.has("high_bay_editor_1565x720.png"), "stable screenshot names")
	check(not names.has("tech_tree_844x390.png"), "old screen not in the gate list")
	for t in CoreScript.TIERS:
		var applied: int = 0
		for m in CoreScript.MOMENTS:
			applied += 1
		check(applied == 6, "six moments per tier")
	check(CoreScript.STAGE_LIMIT_SEC == 300, "perf child hard limit 300 s (round 53)")
	check(CoreScript.STARTUP_LIMIT_SEC == 240, "startup hard limit 240 s")
	check(CoreScript.SHOTS_LIMIT_SEC == 1800, "screenshots child hard limit 1800 s (round 51)")
	check(CoreScript.IMPORT_LIMIT_SEC == 300, "import setup limit 300 s")
	check(CoreScript.WHOLE_LIMIT_SEC == 9000, "whole command guard 9000 s (round 53)")
	check(CoreScript.FILL_LIMIT_SEC == 1800, "round 45 fill stage raises only its own limit to 1800 s")
	check(CoreScript.stage_limit_for("fill_budget") == 1800, "fill_budget stage uses the 1800 s limit")
	check(CoreScript.stage_limit_for("perf_high") == 300 and CoreScript.stage_limit_for("boot_1") == 240 and CoreScript.stage_limit_for("screenshots") == 1800, "stage limits: perf 300, boot 240, screenshots 1800")
	var fill_rows: Array = CoreScript.fill_expected_rows()
	check(fill_rows.size() == 22, "fill gate plan has 22 rows: 10 pad, 10 ascent, 2 near_planet")
	var fill_has_near_full := false
	var fill_has_pad_default := false
	for fr in fill_rows:
		if str(fr.scene) == "near_planet" and str(fr.switch) == "full_look":
			fill_has_near_full = true
		if str(fr.scene) == "pad_idle_high" and str(fr.switch) == "default":
			fill_has_pad_default = true
	check(fill_has_near_full and fill_has_pad_default, "fill gate plan keeps full_look near a default row at near_planet and pad")
	check((CoreScript.FILL_GATE_PLAN["pad_idle_high"] as Array).has("full_look") and (CoreScript.FILL_GATE_PLAN["powered_ascent"] as Array).has("full_look"), "full_look runs at pad_idle_high and powered_ascent")
	check((CoreScript.FILL_GATE_PLAN["near_planet"] as Array) == ["default", "full_look"], "near_planet runs default next to full_look only")
	check(str(CoreScript.moment_by_id("vacuum").id) == "vacuum" and CoreScript.moment_by_id("bad").is_empty(), "moment lookup validates child args")
	check(CoreScript.WARMUP_SEC == 3.0 and CoreScript.SAMPLE_SEC == 20.0, "warm-up 3 s and sample 20 s")
	check(CoreScript.BENCH_SIZE == [844, 390], "benchmark window 844x390")
	check(CoreScript.stage_limit_for("boot_1") == 240 and CoreScript.stage_limit_for("perf_low") == 300 and CoreScript.stage_limit_for("screenshots") == 1800, "stage limits: boot 240 s, perf 300 s, screenshots 1800 s")
	check(CoreScript.stage_limit_for("sandbox_import") == 300 and CoreScript.stage_limit_for("prepare_copy") == 300, "import and copy setup stages use 300 s")
	var lim: Dictionary = CoreScript.stage_limits()
	check(int(lim.normal) == 300 and int(lim.startup) == 240 and int(lim.screenshots) == 1800 and int(lim.import) == 300 and int(lim.whole_command) == 9000 and int(lim.get("fill", 0)) == 1800, "recorded limit table has every limit")
	check(CoreScript.is_blank_or_uniform(0.0, 12) and CoreScript.is_blank_or_uniform(0.5, 2), "blank or uniform image stats fail")
	check(not CoreScript.is_blank_or_uniform(0.1, 40), "real image stats pass")

func _test_args_and_paths() -> void:
	var a: Dictionary = CoreScript.parse_args(PackedStringArray(["--dry-run", "--out=docs/x.json"]), "/tmp/p")
	check(bool(a.ok) and bool(a.dry_run), "dry-run and out accepted")
	check(str(a.out) == "res://docs/x.json", "relative output becomes res path")
	var b: Dictionary = CoreScript.parse_args(PackedStringArray(["--nope"]), "/tmp/p")
	check(not bool(b.ok) and str(b.error).contains("Unknown argument"), "unknown argument rejected")
	var c: Dictionary = CoreScript.parse_args(PackedStringArray(["--out=../escape.json"]), "/tmp/p")
	check(not bool(c.ok) and str(c.error).contains(".."), "escape path rejected")
	var d: Dictionary = CoreScript.parse_args(PackedStringArray(["--role=perf-child", "--tier=bogus", "--moment=pad", "--out=/tmp/x"]), "/tmp/p")
	check(not bool(d.ok) and str(d.error).contains("valid --tier"), "child needs valid tier")
	var dm: Dictionary = CoreScript.parse_args(PackedStringArray(["--role=perf-child", "--tier=low", "--moment=bogus", "--out=/tmp/x"]), "/tmp/p")
	check(not bool(dm.ok) and str(dm.error).contains("valid --tier and --moment"), "child needs valid moment")
	var dok: Dictionary = CoreScript.parse_args(PackedStringArray(["--role=perf-child", "--tier=low", "--moment=pad", "--out=/tmp/x"]), "/tmp/p")
	check(bool(dok.ok) and str(dok.moment) == "pad", "perf child tier and moment accepted")
	var fu: Dictionary = CoreScript.parse_args(PackedStringArray(["--role=fill-child", "--out=/tmp/x"]), "/tmp/p")
	check(bool(fu.ok) and str(fu.role) == "fill-child" and str(fu.out) == "/tmp/x", "fill child role accepted")
	var e: Dictionary = CoreScript.parse_args(PackedStringArray(["--role=coordinator"]), "/tmp/p")
	check(not bool(e.ok), "coordinator role cannot be passed by user")
	var f: Dictionary = CoreScript.parse_args(PackedStringArray(["--role=boot-child", "--out=/tmp/x", "--launch-wall=1.5", "--run=2"]), "/tmp/p")
	check(bool(f.ok) and str(f.role) == "boot-child" and is_equal_approx(float(f.launch_wall), 1.5) and int(f.run) == 2, "boot child args including --run accepted")
	var fr: Dictionary = CoreScript.parse_args(PackedStringArray(["--role=boot-child", "--out=/tmp/x", "--run=abc"]), "/tmp/p")
	check(not bool(fr.ok) and str(fr.error).contains("--run"), "bad --run value rejected")
	var fz: Dictionary = CoreScript.parse_args(PackedStringArray(["--role=boot-child", "--out=/tmp/x", "--run=0"]), "/tmp/p")
	check(not bool(fz.ok), "--run=0 rejected")
	var rid: Dictionary = CoreScript.parse_args(PackedStringArray(["--run-id=custom_run"]), "/tmp/p")
	check(bool(rid.ok) and str(rid.run_id) == "custom_run", "coordinator run id keeps its own --run-id name")
	var r: String = str(CoreScript.default_report_res("2026-12-20"))
	check(r == "res://docs/mac_gate_2026-12-20.json", "dated report path")
	check(CoreScript.is_date_key("2026-12-20") and not CoreScript.is_date_key("2026-13-40") and not CoreScript.is_date_key("bad"), "date key validation")
	var s: String = str(CoreScript.default_shots_res("2026-12-20", "143012"))
	check(s == "res://docs/screenshots/mac_gate_2026-12-20_143012/", "one screenshot folder per run")
	# The coordinator builds run_id as date_time_pid; the folder must use only date and time.
	var sim_date := "2026-12-20"
	var sim_time := "143012"
	var sim_run_id := "%s_%s_%d" % [sim_date, sim_time, 20443]
	var sim_folder: String = str(CoreScript.default_shots_res(sim_date, sim_time))
	check(sim_folder == "res://docs/screenshots/mac_gate_2026-12-20_143012/", "folder uses date and time only")
	check(not sim_folder.contains(sim_date + "_" + sim_date) and not sim_folder.contains(sim_time + "_" + sim_time), "folder does not repeat the date")
	var gate_src_paths := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	check(gate_src_paths.contains("var time_key := _now_time_key()") and gate_src_paths.contains("Core.default_shots_res(date_key, time_key)"), "coordinator passes the time key to the screenshot folder")
	check(not gate_src_paths.contains("Core.default_shots_res(date_key, run_id)"), "coordinator does not pass run_id to the screenshot folder")
	var missing: Array = CoreScript.missing_fields({})
	check(missing.has("perf") and missing.has("summary") and missing.has("screenshots"), "schema checker reports missing fields")

func _test_stats() -> void:
	var empty: Dictionary = CoreScript.compute_perf_stats([])
	check(empty.avg_fps == null and empty.one_percent_low_fps == null and empty.worst_frame_ms == null and empty.median_frame_ms == null, "empty times give null stats")
	# 100 frames: 99 at 10 ms, 1 at 100 ms. Slowest 1% is exactly the one 100 ms frame.
	var times: Array = []
	for i in 99:
		times.append(10.0)
	times.append(100.0)
	var st: Dictionary = CoreScript.compute_perf_stats(times)
	check(is_equal_approx(float(st.avg_fps), snappedf(1000.0 * 100.0 / 1090.0, 0.01)), "average FPS uses total frame time")
	check(is_equal_approx(float(st.one_percent_low_fps), 10.0), "1% low inverts mean slowest 1% interval")
	check(is_equal_approx(float(st.worst_frame_ms), 100.0), "worst frame is max interval")
	check(is_equal_approx(float(st.median_frame_ms), 10.0), "median frame time")
	check(int(st.frames) == 100 and int(st.one_percent_sample_count) == 1, "frame and slow sample counts")
	var odd: Dictionary = CoreScript.compute_perf_stats([20.0, 10.0, 30.0])
	check(is_equal_approx(float(odd.median_frame_ms), 20.0), "odd median")
	var even: Dictionary = CoreScript.compute_perf_stats([10.0, 40.0, 20.0, 30.0])
	check(is_equal_approx(float(even.median_frame_ms), 25.0), "even median")
	check(CoreScript.compute_perf_stats([0.0, -1.0])["avg_fps"] == null, "non-positive frame times are ignored")

func _mk(tier: String, label: String, moment: String, fps: float, settings: Dictionary, draws = null, prims = null) -> Dictionary:
	return {
		"tier": tier, "tier_label": label, "moment": moment, "avg_fps": fps, "valid": true,
		"frames": 100, "throttle": 0.0 if moment == "pad" else 0.85,
		"active_settings": settings,
		"gpu_counters": {"draw_calls": {"mean": draws}, "primitives": {"mean": prims}},
	}

func _test_causes() -> void:
	var low_s: Dictionary = CoreScript.tier_by_id("low").planned_settings
	var bal_s: Dictionary = CoreScript.tier_by_id("balanced").planned_settings
	var hi_s: Dictionary = CoreScript.tier_by_id("high").planned_settings
	var intel_s: Dictionary = CoreScript.tier_by_id("high_intel").planned_settings
	var rows: Array = [
		_mk("low", "Low", "vacuum", 40.0, low_s, 80, 20000),
		_mk("balanced", "Balanced", "vacuum", 25.0, bal_s, 120, 50000),
		_mk("high", "High", "vacuum", 5.0, hi_s, 300, 150000),
		_mk("high_intel", "High Intel", "vacuum", 20.0, intel_s, 150, 70000),
	]
	var w: Dictionary = CoreScript.worst_row(rows)
	check(str(w.tier) == "high" and str(w.moment) == "vacuum", "worst row is lowest average FPS")
	var causes: Array = CoreScript.build_causes(rows)
	check(causes.size() == 3, "summary always returns three causes with data")
	check(str(causes[0].id) == "msaa_resolution_fill_rate", "MSAA and scale ranked first when stock High trails Intel High")
	check(str(causes[0].confidence) == "likely", "large MSAA gap is labelled likely")
	check(not str(causes[0].note).contains("proves"), "cause note does not claim proof")
	var flat: Array = []
	for t in CoreScript.TIERS:
		flat.append(_mk(str(t.id), str(t.label), "pad", 17.0 + float(flat.size()), t.planned_settings, 200, 90000))
	flat[0].avg_fps = 17.0
	flat[1].avg_fps = 17.5
	flat[2].avg_fps = 18.0
	flat[3].avg_fps = 18.5
	var fc: Array = CoreScript.build_causes(flat)
	check(fc.size() == 3, "flat data still gives three causes")
	var ids: Array = []
	for c in fc:
		ids.append(str(c.id))
	check(ids.has("cpu_or_thermal_limit"), "flat FPS across tiers raises the CPU or thermal candidate")
	var sparse: Array = [_mk("low", "Low", "pad", 12.0, low_s)]
	var sc: Array = CoreScript.build_causes(sparse)
	check(sc.size() == 3, "single row still gives three clearly weak candidates")
	check(str(sc[0].confidence) == "weak", "sparse evidence is weak")
	var dry: Dictionary = CoreScript.build_summary(rows, "docs/x.json", "shots/", false, true)
	check(dry.worst_fps == null and (dry.likely_causes as Array).is_empty(), "dry summary has null FPS and no causes")
	var real_sum: Dictionary = CoreScript.build_summary(rows, "docs/x.json", "shots/", true, false)
	check(is_equal_approx(float(real_sum.worst_fps), 5.0) and str(real_sum.worst_tier) == "high", "real summary reports worst row")
	check((real_sum.likely_causes as Array).size() == 3, "real summary reports three causes")
	check(str(real_sum.json_path) == "docs/x.json" and str(real_sum.screenshot_folder) == "shots/", "summary carries output paths")


func _test_tier_hook() -> void:
	var QTS = load("res://scripts/quality_tier.gd")
	check(QTS.force_full_gpu_path_for_tools == false, "tools-only hook defaults to false")
	var before: String = QTS.detect_gpu_path()
	check(before == "full", "normal detection is unchanged on this headless Linux host")
	check(QTS.gpu_path_for("macOS", "Intel", "Intel Iris Plus") == "intel", "normal Intel Mac detection is unchanged")
	check(QTS.gpu_path_for("macOS", "Apple", "M5") == "full", "normal Apple Silicon detection is unchanged")
	var core = load("res://tools/mac_gate_core.gd")
	core.set_stock_high_hook(true)
	check(QTS.force_full_gpu_path_for_tools == true, "gate helper can set the hook for stock High")
	check(QTS.detect_gpu_path() == "full", "hook forces the full path")
	core.reset_stock_high_hook_after_stage(true, "simulated stage failure")
	check(QTS.force_full_gpu_path_for_tools == false, "hook resets after a failed stage")
	check(QTS.detect_gpu_path() == before, "detection returns to normal after reset")
	check(QTS.force_full_gpu_path_for_tools == false, "hook stays false after reset")
	var writers: Array = []
	var bad_reads: Array = []
	var dir := DirAccess.open("res://scripts")
	if dir != null:
		for f in dir.get_files():
			if not f.ends_with(".gd"):
				continue
			var src := FileAccess.get_file_as_string("res://scripts/" + f)
			if src.contains("force_full_gpu_path_for_tools"):
				if f != "quality_tier.gd":
					writers.append(f)
				if src.contains("force_full_gpu_path_for_tools = true") or src.contains("force_full_gpu_path_for_tools=true"):
					writers.append(f)
				if f != "quality_tier.gd":
					bad_reads.append(f)
	check(writers.is_empty(), "no game script writes the tools-only hook: " + str(writers))
	check(bad_reads.is_empty(), "only QualityTier reads the tools-only hook: " + str(bad_reads))
	var qsrc := FileAccess.get_file_as_string("res://scripts/quality_tier.gd")
	check(qsrc.contains("static var force_full_gpu_path_for_tools: bool = false"), "hook declaration stays default false")
	var ref_count := qsrc.count("force_full_gpu_path_for_tools")
	check(ref_count == 2, "QualityTier only declares and reads the hook")
	check(not qsrc.contains("force_full_gpu_path_for_tools =") and not qsrc.contains("force_full_gpu_path_for_tools="), "QualityTier has no assignment to the hook")
	var settings_src := FileAccess.get_file_as_string("res://scripts/settings_store.gd")
	var save_src := FileAccess.get_file_as_string("res://scripts/save_store.gd")
	check(not settings_src.contains("force_full_gpu_path_for_tools") and not save_src.contains("force_full_gpu_path_for_tools"), "settings and saves never touch the hook")
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate_core.gd")
	check(gate_src.contains("reset_stock_high_hook_after_stage"), "failed-stage reset helper lives in the gate rules")


func _test_import_cache_rules() -> void:
	var pid := OS.get_process_id()
	var root := "/tmp/round36_import_cache_%d" % pid
	_rm_tree(root)
	DirAccess.make_dir_recursive_absolute(root)
	check(not CoreScript.has_usable_import_cache(root), "no .godot cache means full import")
	check(CoreScript.import_mode_for(root) == "full_import", "missing cache records full_import")
	DirAccess.make_dir_recursive_absolute(root.path_join(".godot/imported"))
	check(not CoreScript.has_usable_import_cache(root), "empty cache folder means full import")
	var zero := FileAccess.open(root.path_join(".godot/imported/empty.ctex"), FileAccess.WRITE)
	if zero != null:
		zero.close()
	check(not CoreScript.has_usable_import_cache(root), "zero-byte cache file is not usable")
	var good := FileAccess.open(root.path_join(".godot/imported/sample.ctex"), FileAccess.WRITE)
	if good != null:
		good.store_string("cache")
		good.close()
	check(CoreScript.has_usable_import_cache(root), "non-empty import cache is usable")
	check(CoreScript.import_mode_for(root) == "cache_copied", "usable cache records cache_copied")
	check(CoreScript.import_cache_dir(root) == root.path_join(".godot/imported"), "cache path is .godot/imported")
	var f: Dictionary = CoreScript.build_failure_result("run_1", "2026-12-20T00:00:00Z", "sandbox_import", "stage overran the 300 s limit and was killed")
	check(bool(f.has("ok")) and bool(f.ok) == false, "failure report has ok false")
	check(str(f.failed_stage) == "sandbox_import" and str(f.reason).contains("300 s"), "failure report names stage and reason")
	check(int(f.limits.import) == 300 and int(f.limits.whole_command) == 9000 and int(f.limits.normal) == 300 and int(f.limits.startup) == 240 and int(f.limits.screenshots) == 1800 and int(f.limits.get("fill", 0)) == 1800, "failure report carries all limits")
	var root2 := "/tmp/round36_child_argv_%d" % pid
	_rm_tree(root2)
	DirAccess.make_dir_recursive_absolute(root2)
	check(CoreScript.child_args("boot-child", root2 + "/b.json", {"run": 3, "launch_wall": 1.5, "sandbox_id": "S"}).has("--run=3"), "child argv builder emits the boot run number")
	_rm_tree(root2)
	_rm_tree(root)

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

func _line_value(out_text: String, prefix: String) -> String:
	for line in out_text.split("\n"):
		if line.begins_with(prefix):
			return line.substr(prefix.length()).strip_edges()
	return ""

func _test_failure_process() -> void:
	var pid := OS.get_process_id()
	var block := "/tmp/round36_mac_gate_block_%d" % pid
	var out_path := "/tmp/round36_mac_gate_fail_%d.json" % pid
	_rm_tree(block)
	DirAccess.remove_absolute(out_path)
	var bf := FileAccess.open(block, FileAccess.WRITE)
	if bf != null:
		bf.store_string("block folder creation")
		bf.close()
	var bad_shots := block.path_join("shots")
	var r: Dictionary = _run_tool(["--dry-run", "--out=" + out_path, "--screenshots-dir=" + bad_shots])
	var out_text := str(r.out)
	check(int(r.code) == 2, "failed run exits with code 2: " + out_text.right(300))
	check(out_text.contains("MAC_GATE_DONE ok=false errors=1"), "failed run prints ok=false with its error count")
	check(out_text.contains("MAC_GATE_FAILED stage=dry_run"), "failed run names the failed stage and reason")
	var printed_json := _line_value(out_text, "MAC_GATE_JSON ")
	check(printed_json != "" and FileAccess.file_exists(printed_json), "failed run prints only an existing JSON path")
	check(_line_value(out_text, "MAC_GATE_SHOTS ") == "", "failed run does not print a missing screenshot folder path")
	check(FileAccess.file_exists(out_path), "failed run writes the JSON file")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(out_path)) if FileAccess.file_exists(out_path) else null
	check(parsed is Dictionary, "failed-run JSON parses")
	if parsed is Dictionary:
		var j: Dictionary = parsed
		check(j.get("ok", true) == false, "failed-run JSON has ok false")
		check(str(j.get("failed_stage", "")) == "dry_run" and str(j.get("reason", "")) != "", "failed-run JSON has failed stage and reason")
		check(int(j.get("limits", {}).get("import", 0)) == 300 and int(j.get("limits", {}).get("whole_command", 0)) == 9000 and int(j.get("limits", {}).get("screenshots", 0)) == 1800 and int(j.get("limits", {}).get("normal", 0)) == 300 and int(j.get("limits", {}).get("startup", 0)) == 240 and int(j.get("limits", {}).get("fill", 0)) == 1800, "failed-run JSON carries the limits")
		check((j.get("errors", []) as Array).size() == 1, "failed-run JSON carries the error")
	check(not DirAccess.dir_exists_absolute(bad_shots), "failed run creates no screenshot folder")
	DirAccess.remove_absolute(out_path)
	DirAccess.remove_absolute(block)

func _run_tool(extra: Array) -> Dictionary:
	var out: Array = []
	var a: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "tools/mac_gate.gd", "--"]
	a.append_array(extra)
	var code := OS.execute(OS.get_executable_path(), PackedStringArray(a), out, true)
	return {"code": code, "out": "\n".join(out)}

func _check_child_argv(label: String, role: String, out_path: String, extra: Dictionary) -> Dictionary:
	var opts: Dictionary = extra.duplicate()
	opts["launch_wall"] = 1766233200.125
	opts["sandbox_id"] = "AetherMacGateSandbox_test"
	var argv: Array = CoreScript.child_args(role, out_path, opts)
	var parsed: Dictionary = CoreScript.parse_args(PackedStringArray(argv), "/tmp/p")
	check(bool(parsed.ok), "%s child argv accepted by parser: %s (%s)" % [role, label, str(parsed.error)])
	check(str(parsed.role) == role and str(parsed.out) == out_path, "%s child argv keeps role and out: %s" % [role, label])
	check(is_equal_approx(float(parsed.launch_wall), 1766233200.125) and str(parsed.sandbox_id) == "AetherMacGateSandbox_test", "%s child argv keeps launch time and sandbox: %s" % [role, label])
	if role == "boot-child":
		check(int(parsed.run) == int(opts.run), "boot child argv carries run %d" % int(opts.run))
	elif role == "shot-child":
		check(str(parsed.screenshots_dir) == str(opts.screenshots_dir), "shot child argv carries screenshots dir")
	elif role == "perf-child":
		check(str(parsed.tier) == str(opts.tier) and str(parsed.moment) == str(opts.moment), "perf child argv carries tier and moment: " + label)
	elif role == "fill-child":
		check(str(parsed.out) != "", "fill child argv carries its output path: " + label)
	return parsed

func _test_child_argv_contract() -> void:
	# Every child stage the coordinator can start: boot x3, screenshots, 12 perf rows.
	var accepted_roles := {}
	for i in 3:
		var p: Dictionary = _check_child_argv("run_%d" % (i + 1), "boot-child", "/tmp/r36_boot_%d.json" % (i + 1), {"run": i + 1})
		if bool(p.ok):
			accepted_roles["boot-child"] = true
	var sp: Dictionary = _check_child_argv("all_shots", "shot-child", "/tmp/r36_shots.json", {"screenshots_dir": "/tmp/r36_shots/"})
	if bool(sp.ok):
		accepted_roles["shot-child"] = true
	for t in CoreScript.TIERS:
		for m in CoreScript.MOMENTS:
			var label := "%s_%s" % [str(t.id), str(m.id)]
			var pp: Dictionary = _check_child_argv(label, "perf-child", "/tmp/r36_perf_%s.json" % label, {"tier": str(t.id), "moment": str(m.id)})
			if bool(pp.ok):
				accepted_roles["perf-child"] = true
	var fp: Dictionary = _check_child_argv("gate_plan", "fill-child", "/tmp/r45_fill.json", {})
	if bool(fp.ok):
		accepted_roles["fill-child"] = true
	check(accepted_roles.size() == 4, "all four child roles pass the argv contract")
	var fc_argv: Array = CoreScript.child_args("fill-child", "/tmp/r45_fill.json", {})
	check(fc_argv.has("--role=fill-child") and fc_argv.has("--out=/tmp/r45_fill.json"), "fill child argv has role and out")
	# The argv builder must not emit the old rejected name.
	var boot_argv: Array = CoreScript.child_args("boot-child", "/tmp/x.json", {"run": 1})
	check(boot_argv.has("--run=1") and not boot_argv.has("--run-id=1"), "boot argv uses the --run name only")
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	check(gate_src.contains("--run=%d") == false, "coordinator does not hard-code a second boot run flag")

func _test_child_process_parser() -> void:
	var pid := OS.get_process_id()
	var out_path := "/tmp/round36_child_parser_%d.json" % pid
	DirAccess.remove_absolute(out_path)
	var cases: Array = [
		["boot", CoreScript.child_args("boot-child", out_path, {"run": 1, "launch_wall": 1.0, "sandbox_id": "AetherMacGateSandbox_test"})],
		["shots", CoreScript.child_args("shot-child", out_path, {"screenshots_dir": "/tmp/round36_child_parser_shots_%d/" % pid, "launch_wall": 1.0, "sandbox_id": "AetherMacGateSandbox_test"})],
		["perf", CoreScript.child_args("perf-child", out_path, {"tier": "low", "moment": "pad", "launch_wall": 1.0, "sandbox_id": "AetherMacGateSandbox_test"})],
		["fill", CoreScript.child_args("fill-child", out_path, {"launch_wall": 1.0, "sandbox_id": "AetherMacGateSandbox_test"})],
	]
	for c in cases:
		var r: Dictionary = _run_tool(c[1])
		var txt := str(r.out)
		check(not txt.contains("MAC_GATE_ARG_ERROR"), "%s child argv reaches the parser without an arg error" % str(c[0]))
		check(txt.contains("MAC_GATE_CHILD_NEEDS_REAL_MAC_RENDERER") and int(r.code) == 2, "%s child parses argv then stops for the headless renderer check" % str(c[0]))
	check(not FileAccess.file_exists(out_path), "headless child writes no result file")

func _test_dry_run_process() -> void:
	var pid := OS.get_process_id()
	var out_path := "/tmp/round36_mac_gate_dry_%d.json" % pid
	var shots_path := "/tmp/round36_mac_gate_shots_%d" % pid
	DirAccess.remove_absolute(out_path)
	var r: Dictionary = _run_tool(["--dry-run", "--out=" + out_path, "--screenshots-dir=" + shots_path])
	check(int(r.code) == 0, "dry-run child exits 0: " + str(r.out).right(300))
	check(str(r.out).contains("MAC_GATE stage 1/1 dry-run"), "dry-run prints a stage progress line")
	check(str(r.out).contains("no real FPS"), "dry-run says no real FPS was measured")
	check(str(r.out).contains("MAC_GATE_DONE ok=true errors=0"), "successful run prints ok=true with zero errors")
	var printed_json := _line_value(str(r.out), "MAC_GATE_JSON ")
	var printed_shots := _line_value(str(r.out), "MAC_GATE_SHOTS ")
	check(printed_json != "" and FileAccess.file_exists(printed_json), "printed JSON path exists")
	check(printed_shots != "" and DirAccess.dir_exists_absolute(printed_shots), "printed screenshot folder exists")
	check(FileAccess.file_exists(out_path), "dry-run writes the JSON file")
	var txt := FileAccess.get_file_as_string(out_path) if FileAccess.file_exists(out_path) else ""
	var parsed = JSON.parse_string(txt)
	check(parsed is Dictionary, "dry-run JSON parses")
	if not (parsed is Dictionary):
		return
	var j: Dictionary = parsed
	check(j.get("round", 0) == 36 and j.get("mode", "") == "dry_run", "dry-run JSON has round 36 and mode")
	check(str(j.get("run_id", "")) != "" and str(j.get("generated_at", "")).ends_with("Z"), "dry-run JSON has run id and UTC time")
	check(CoreScript.missing_fields(j).is_empty(), "dry-run JSON has every required field: " + str(CoreScript.missing_fields(j)))
	check(bool(j.evidence_scope.real_renderer) == false and bool(j.evidence_scope.real_gpu_counters) == false and bool(j.evidence_scope.real_pixels) == false, "dry-run evidence scope is false")
	check(bool(j.evidence_scope.metal_code_proven) == false and bool(j.evidence_scope.mac_run_proven) == false, "dry-run does not claim Mac or Metal proof")
	check(str(j.evidence_scope.note).contains("DRY RUN"), "dry-run carries an explicit scope note")
	check((j.tiers as Array).size() == 4, "dry-run JSON has four tiers")
	for tr in j.tiers:
		check(str(tr.settings_source) == "planned_not_measured", "tier settings are marked planned: " + str(tr.id))
		check(not (tr.settings as Dictionary).is_empty(), "tier planned settings exist: " + str(tr.id))
	check((j.perf as Array).size() == 24, "dry-run JSON has 24 perf cells (4 tiers x 6 moments)")
	var all_null := true
	for row in j.perf:
		if row.avg_fps != null or row.one_percent_low_fps != null or row.worst_frame_ms != null or row.median_frame_ms != null:
			all_null = false
		if bool(row.real_measurement) or row.frames != 0:
			all_null = false
		if not (row.raw.frame_times_ms as Array).is_empty() or not (row.raw.draw_calls as Array).is_empty():
			all_null = false
		if bool(row.gpu_counters.available):
			all_null = false
		if row.active_settings.is_empty() or str(row.error) != "dry_run":
			all_null = false
	check(all_null, "every dry-run FPS, frame time, raw sample and GPU counter is null or empty")
	check((j.startup.runs as Array).size() == 3 and int(j.startup.valid_runs) == 0, "dry-run JSON has three startup runs, none valid")
	var startup_null := true
	for br in j.startup.runs:
		if br.process_start_to_title_ms != null or br.title_to_first_playable_ms != null or bool(br.ok):
			startup_null = false
	check(startup_null and j.startup.median_process_start_to_title_ms == null and j.startup.median_title_to_first_playable_ms == null, "dry-run startup values and medians are null")
	check(str(j.startup.get("launch_path", "")) == "campaign_fly", "dry-run startup names the real Campaign FLY path")
	check(j.startup.get("median_launch_request_to_mission_ready_ms", "missing") == null and j.startup.get("median_launch_stack_spawns", "missing") == null and j.startup.get("median_cloud_shell_rebuilds", "missing") == null, "dry-run default launch medians are null")
	check(j.startup.get("median_loader_process_waits", "missing") == null and j.startup.get("median_loader_post_draw_waits", "missing") == null, "dry-run loader wait medians are null")
	var shots: Array = j.screenshots.shots
	check(shots.size() == 33 and str(j.screenshots.capture_method).contains("viewport texture"), "dry-run JSON has 33 planned viewport shots")
	var shot_ok := true
	for s in shots:
		if str(s.status) != "planned" or bool(s.captured):
			shot_ok = false
		if s.captured_width != null or s.captured_height != null:
			shot_ok = false
		if not str(s.file).begins_with(str(s.screen) + "_"):
			shot_ok = false
	check(shot_ok, "all dry-run shots are planned with no captured pixels")
	var png_count := 0
	var sdir := DirAccess.open(shots_path)
	if sdir != null:
		for f in sdir.get_files():
			if f.ends_with(".png"):
				png_count += 1
	check(png_count == 0, "dry-run writes no PNG files")
	check(j.summary.worst_fps == null and j.summary.worst_tier == null and j.summary.worst_moment == null, "dry-run summary has null worst values")
	check((j.summary.likely_causes as Array).is_empty(), "dry-run summary invents no causes")
	check(str(j.summary.json_path).contains("round36_mac_gate_dry_%d.json" % pid), "dry-run summary names the JSON path")
	check(str(j.summary.screenshot_folder) != "", "dry-run summary names the screenshot folder")
	check(bool(j.dry_run_checks.output_write_ok) and bool(j.dry_run_checks.output_readback_ok), "dry-run validates output write and readback")
	check(bool(j.dry_run_checks.screenshot_folder_write_ok) and (j.dry_run_checks.errors as Array).is_empty(), "dry-run validates screenshot folder write and has no errors")
	var fc: Dictionary = j.dry_run_checks.get("fill_contract", {})
	check(not fc.is_empty() and str(fc.get("role", "")) == "fill-child" and bool(fc.get("parsed_ok", false)), "dry-run proves the fill-child argument contract")
	check(str(fc.get("parse_error", "x")) == "" and bool(fc.get("child_started", true)) == false, "dry-run fill contract starts no child and has no parse error")
	check(int(fc.get("limit_sec", 0)) == 1800 and int(fc.get("frames_per_row", 0)) == 600 and int(fc.get("warmup_frames", 0)) == 60, "dry-run fill contract carries 1800 s, 600 frames and 60 warmup")
	check((fc.get("expected_rows", []) as Array).size() == 22, "dry-run fill contract lists 22 expected rows")
	var fc_argv: Array = fc.get("argv", [])
	var fc_parsed: Dictionary = CoreScript.parse_args(PackedStringArray(fc_argv), "/tmp/p")
	var fc_out := ""
	for a in fc_argv:
		if str(a).begins_with("--out="):
			fc_out = str(a).substr(6)
	check(bool(fc_parsed.ok) and str(fc_parsed.role) == "fill-child" and fc_out != "" and str(fc_parsed.out) == fc_out, "dry-run fill argv parses with role and out")
	check(str(j.fill_budget.get("mode", "")) == "dry_run" and (j.fill_budget.get("rows", []) as Array).is_empty(), "dry-run fill budget has no measured rows")
	check((j.fill_budget.get("raw_lines", []) as Array).is_empty() and (j.fill_budget.get("summary_block", []) as Array).is_empty() and (j.fill_budget.get("failed_rows", []) as Array).is_empty(), "dry-run fill budget has no raw lines, summary block or failed rows")
	check((j.fill_budget.get("planned_rows", []) as Array).size() == 22 and int(j.fill_budget.get("limit_sec", 0)) == 1800, "dry-run fill budget carries planned rows and limit")
	check(int(j.limits.get("fill", 0)) == 1800 and int(j.limits.get("normal", 0)) == 300 and int(j.limits.get("startup", 0)) == 240 and int(j.limits.get("screenshots", 0)) == 1800 and int(j.limits.get("import", 0)) == 300 and int(j.limits.get("whole_command", 0)) == 9000, "dry-run limits match the round 51 table")
	var sc: Array = j.dry_run_checks.scenes
	check(sc.size() == 3, "dry-run loads three scenes")
	for s in sc:
		check(bool(s.loaded) and bool(s.instantiated), "dry-run scene loads and instantiates: " + str(s.path))
		var nodes_ok := true
		for k in (s.nodes as Dictionary).keys():
			if not bool(s.nodes[k]):
				nodes_ok = false
		check(nodes_ok, "dry-run required nodes exist: " + str(s.path))
	# Bad arguments fail and write no report.
	var bad_out := "/tmp/round36_mac_gate_bad_%d.json" % pid
	DirAccess.remove_absolute(bad_out)
	var bad: Dictionary = _run_tool(["--not-a-flag", "--out=" + bad_out])
	check(int(bad.code) != 0 and str(bad.out).contains("MAC_GATE_ARG_ERROR"), "unknown argument exits nonzero with a clear line")
	check(not FileAccess.file_exists(bad_out), "bad arguments write no report")
	# Real mode without a real Mac renderer fails before any measurement or report.
	var real_out := "/tmp/round36_mac_gate_real_%d.json" % pid
	DirAccess.remove_absolute(real_out)
	var real_try: Dictionary = _run_tool(["--out=" + real_out])
	check(int(real_try.code) != 0 and (str(real_try.out).contains("MAC_GATE_NEEDS_MACOS") or str(real_try.out).contains("MAC_GATE_NEEDS_RENDERER")), "headless real mode is refused with a clear line")
	check(not FileAccess.file_exists(real_out), "refused real mode writes no fake report")
	# Source guards: no perf_probe reuse, explicit cleanup, timers and safe copy.
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	check(not gate_src.contains("load(\"res://scripts/perf_probe.gd\")"), "kit does not load scripts/perf_probe.gd")
	check(gate_src.contains("is_instance_valid") and gate_src.contains("_cleanup_sandbox"), "kit checks live nodes and removes the sandbox")
	check(gate_src.contains("OS.kill(pid)") and gate_src.contains("stage overran"), "kit kills and records an overrun stage")
	check(gate_src.contains("VSYNC_DISABLED") and gate_src.contains("window_is_focused") and gate_src.contains("probe_mode = true"), "kit disables vsync, records focus and disables adaptive scaling")
	check(gate_src.contains("force_full_gpu_path_for_tools") == false, "kit uses the core hook helpers, not direct flag writes")
	check(gate_src.contains("reset_stock_high_hook_after_stage"), "coordinator resets the hook after each perf child")
	check(gate_src.contains("\".git\", \".godot\", \"build\", \"docs\", \"tests\", \"addons\""), "sandbox copy excludes .git, .godot editor state, build and test output folders")
	check(gate_src.contains("\"import_mode\": import_mode") and gate_src.contains("\"import_mode\": import_mode"), "import stage records import_mode")
	check(gate_src.contains("\"cache_copied\"") and gate_src.contains("\".godot/imported\"") == false or gate_src.contains("Core.import_cache_dir"), "cache path comes from the core helper")
	check(CoreScript.import_mode_for("res://") == "cache_copied" or CoreScript.import_mode_for("res://") == "full_import", "source tree reports a valid import mode")
	check(gate_src.contains("Core.IMPORT_LIMIT_SEC") and gate_src.contains("Core.stage_limits()"), "gate uses import limit and records the limit table")
	check(gate_src.contains("Core.stage_limit_for(") and gate_src.contains("Core.WHOLE_LIMIT_SEC"), "gate uses the core limit table for every stage and the guard")
	check(gate_src.contains("Core.child_args(") and gate_src.count("Core.stage_record(") >= 5, "coordinator builds every child argv from the core helper and records it per stage")
	check(gate_src.contains("imp_argv") and gate_src.contains("run.argv") and gate_src.contains("sr.argv") and gate_src.contains("prun.argv") and gate_src.contains("frun.argv"), "every stage entry carries its argv")
	check(gate_src.contains("float(imp.elapsed_sec)") and gate_src.contains("float(run.elapsed_sec)") and gate_src.contains("float(sr.elapsed_sec)") and gate_src.contains("float(prun.elapsed_sec)") and gate_src.contains("float(frun.elapsed_sec)"), "every stage entry carries real elapsed seconds")
	check(not gate_src.contains("_arg(") and not gate_src.contains("--run-id=%d"), "gate has no second argument parser for children")
	check(gate_src.contains("fill-child") and gate_src.contains("Core.fill_expected_rows()") and gate_src.contains("Core.FILL_LIMIT_SEC"), "gate wires the fill child, plan and limit from core")
	check(gate_src.contains("MAC_GATE_FILL_FAILED row=") and gate_src.contains("MAC_GATE_FILL_BLOCK_BEGIN") and gate_src.contains("MAC_GATE_FILL_BLOCK_END"), "gate prints failing fill rows above the compact block")
	check(gate_src.contains("bool(frun.ok)") and gate_src.contains("float(frun.elapsed_sec)") and gate_src.contains("frun.argv"), "fill stage records ok, elapsed and argv")
	check(gate_src.contains("_on_campaign_title_pressed()") and gate_src.contains("btn_primary.pressed.emit()"), "startup child uses the real Campaign to FLY path")
	check(not gate_src.contains("menu._on_launch_pressed()"), "startup child no longer calls the direct title launch handler")
	check(gate_src.contains("campaign_fly_request") and gate_src.contains("loader_before_stack_spawn") and gate_src.contains("loader_before_world_prepare"), "startup child records the loader-before-heavy-work trace marks")
	check(gate_src.contains("launch_request_to_mission_ready_ms") and gate_src.contains("median_launch_request_to_mission_ready_ms") and gate_src.contains("median_launch_stack_spawns") and gate_src.contains("median_cloud_shell_rebuilds"), "gate result and startup summary carry the round 37 launch fields")
	check(gate_src.contains("failed_blank_or_uniform") and gate_src.contains("get_texture().get_image()"), "shots use viewport texture and fail blank images")
	check(gate_src.contains("failed = failed_shots != 0") and gate_src.contains("result[\"ok\"] = failed_shots == 0"), "a failed or blank shot makes the screenshot stage fail")
	check(gate_src.contains("force_full_gpu_path_for_tools") == false and gate_src.contains("Core.set_stock_high_hook"), "gate sets the stock High flag through the core helper")
	DirAccess.remove_absolute(out_path)
	var sd2 := DirAccess.open(shots_path)
	if sd2 != null:
		for f in sd2.get_files():
			DirAccess.remove_absolute(shots_path.path_join(f))
	DirAccess.remove_absolute(shots_path)
