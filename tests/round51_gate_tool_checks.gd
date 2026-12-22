extends SceneTree
## Round 51 checks for the Mac gate tool.
## - Round 53 limits: perf 300 s, fill 1800 s, whole guard 9000 s; screenshots 1800, startup 240, setup 300.
## - One limit table feeds stage_limits(), stage_limit_for() and the guard.
## - Stage count matches the log total (2 setup + 3 startup + 1 shots + perf + 1 fill).
## - Three new perf rows: coast, near_planet and menu (title and pause).
## - A killed or timed-out stage records ok=false with its reason.
## Headless only. No Mac or renderer needed.

const Core = preload("res://tools/mac_gate_core.gd")

var checks: int = 0
var failures: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R51_CHECK: " + msg)

func run() -> void:
	_test_limits_table()
	_test_stage_count_and_log()
	_test_new_rows()
	_test_killed_stage_record()
	await _test_dry_run_rows()
	var ok := failures.is_empty()
	print("ROUND51_GATE_TOOL_CHECKS %s checks=%d failures=%d" % ["PASS" if ok else "FAIL", checks, failures.size()])
	quit(0 if ok else 1)

func _test_limits_table() -> void:
	var t: Dictionary = Core.STAGE_LIMIT_TABLE
	check(int(t.get("screenshots", 0)) == 1800, "one table: screenshots 1800 s")
	check(int(t.get("whole_command", 0)) == 9000, "one table: whole guard 9000 s")
	check(int(t.get("perf", 0)) == 300, "one table: perf 300 s")
	check(int(t.get("startup", 0)) == 240, "one table: startup 240 s unchanged")
	check(int(t.get("sandbox_import", 0)) == 300, "one table: import 300 s unchanged")
	check(int(t.get("prepare_copy", 0)) == 300, "one table: prepare copy 300 s unchanged")
	check(int(t.get("fill_budget", 0)) == 1800, "one table: fill 1800 s unchanged")
	check(Core.SHOTS_LIMIT_SEC == 1800, "SHOTS_LIMIT_SEC reads the table")
	check(Core.WHOLE_LIMIT_SEC == 9000, "WHOLE_LIMIT_SEC reads the table")
	check(Core.STAGE_LIMIT_SEC == int(t.perf) and Core.STARTUP_LIMIT_SEC == int(t.startup) and Core.IMPORT_LIMIT_SEC == int(t.sandbox_import) and Core.FILL_LIMIT_SEC == int(t.fill_budget), "named constants all read the table")
	var lim: Dictionary = Core.stage_limits()
	check(int(lim.normal) == int(t.perf) and int(lim.startup) == int(t.startup) and int(lim.screenshots) == int(t.screenshots) and int(lim.import) == int(t.sandbox_import) and int(lim.fill) == int(t.fill_budget) and int(lim.whole_command) == int(t.whole_command), "stage_limits() reads the table")
	check(Core.stage_limit_for("prepare_copy") == int(t.prepare_copy), "prepare_copy limit from table")
	check(Core.stage_limit_for("sandbox_import") == int(t.sandbox_import), "import limit from table")
	check(Core.stage_limit_for("boot_1") == int(t.startup) and Core.stage_limit_for("startup_3") == int(t.startup), "startup limit from table")
	check(Core.stage_limit_for("screenshots") == int(t.screenshots), "screenshots limit from table")
	check(Core.stage_limit_for("perf_low_pad") == int(t.perf) and Core.stage_limit_for("perf_high_intel_menu") == int(t.perf), "perf limit from table")
	check(Core.stage_limit_for("fill_budget") == int(t.fill_budget), "fill limit from table")
	# One edit: the old 900 / 3600 values and the old limits must not live anywhere else.
	var core_src := FileAccess.get_file_as_string("res://tools/mac_gate_core.gd")
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	check(not core_src.contains("\"screenshots\": 900") and not core_src.contains("\"whole_command\": 3600"), "core has no old 900 / 3600 limit literals")
	check(not gate_src.contains("3600") and not gate_src.contains("900 s") and not gate_src.contains("stage overran the 900"), "gate has no old 900 / 3600 limit literals")
	check(core_src.contains("const STAGE_LIMIT_TABLE") and gate_src.contains("Core.stage_limit_for(") and gate_src.contains("Core.WHOLE_LIMIT_SEC"), "gate reads limits from the core table")
	check(gate_src.contains("Core.total_stage_count()"), "gate prints stage numbers from the core stage count")
	check(not gate_src.contains("/19"), "gate has no hard-coded /19 stage total")

func _test_stage_count_and_log() -> void:
	var total: int = Core.total_stage_count()
	check(total == 2 + 3 + 1 + Core.TIERS.size() * Core.MOMENTS.size() + 1, "stage count = 2 setup + 3 startup + 1 shots + tiers x moments + 1 fill")
	check(Core.TIERS.size() == 4 and Core.MOMENTS.size() == 6, "4 tiers x 6 moments")
	check(total == 31, "31 stages in a real run: 6 fixed + 24 perf children + 1 fill")
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	# Every start print includes the stage limit.
	check(gate_src.contains("prepare safe temporary project copy (limit %d s)"), "prepare stage logs its limit")
	check(gate_src.contains("import assets in the temporary copy (mode=%s, limit %d s)"), "import stage logs its limit")
	check(gate_src.contains("startup cold run %d/3 (limit %d s)"), "startup stage logs its limit")
	check(gate_src.contains("screenshots (33 shots, limit %d s)"), "screenshots stage logs its limit")
	check(gate_src.contains("frame capture %s / %s (limit %d s)"), "perf stage logs its limit")
	check(gate_src.contains("fill budget probe %d rows (limit %d s, frames %d + warmup %d)"), "fill stage logs its limit")

func _test_new_rows() -> void:
	var ids: Array = []
	for m in Core.MOMENTS:
		ids.append(str(m.id))
	check(ids == ["pad", "ascent", "vacuum", "coast", "near_planet", "menu"], "moment order keeps pad/ascent/vacuum and adds coast/near_planet/menu: " + str(ids))
	var coast: Dictionary = Core.moment_by_id("coast")
	check(not coast.is_empty() and float(coast.alt_m) == 34000.0 and float(coast.throttle) == 0.0, "coast row: 34 km orbit, engines off")
	check(str(coast.get("mission", "")) == "earth_coastal_01" and str(coast.get("rocket", "")) == "Coastal Standard", "coast row uses the same mission and rocket as pad/ascent")
	var near: Dictionary = Core.moment_by_id("near_planet")
	check(not near.is_empty() and float(near.alt_m) == 100000.0 and float(near.throttle) == 0.0, "near_planet row: close approach view")
	check(str(near.get("mission", "")) == "earth_orbit_01" and str(near.get("rocket", "")) == "Orbit Runner", "near_planet row uses the orbit mission and rocket")
	var menu: Dictionary = Core.moment_by_id("menu")
	check(not menu.is_empty() and str(menu.get("scene", "")) == "menu" and bool(menu.get("pause", false)), "menu row: title and pause")
	# Every tier gets all three new rows, like pad and ascent.
	for t in Core.TIERS:
		for id in ["coast", "near_planet", "menu"]:
			check(not Core.moment_by_id(id).is_empty(), "tier %s has moment %s" % [str(t.id), id])
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	check(gate_src.contains("menu.show_title(true)") and gate_src.contains("menu.show_pause(true)"), "menu row shows the title and the pause menu")
	check(gate_src.contains("_measure_row(tier_def, moment_def, main, gm, stack)"), "new rows use the same sampling function as pad/ascent")
	check(gate_src.contains("WARMUP_SEC") and gate_src.contains("SAMPLE_SEC") and gate_src.contains("window_is_focused"), "same warm-up, sample and focus rules")

func _test_killed_stage_record() -> void:
	var killed: Dictionary = Core.stage_record("screenshots", false, "killed", "stage overran the 1800 s limit and was killed", 1800.0, true, ["--role=shot-child"])
	check(bool(killed.ok) == false and bool(killed.overrun) == true, "killed stage record is failed and overrun")
	check(str(killed.status) == "killed" and str(killed.reason).contains("1800 s limit"), "killed stage record keeps its reason")
	check(str(killed.error) == str(killed.reason) and int(killed.limit_sec) == 1800, "killed stage record carries the limit and error")
	check(str(killed.stage) == "screenshots" and (killed.argv as Array).size() == 1, "killed stage record names the stage")
	var skipped: Dictionary = Core.stage_record("perf_high_coast", false, "skipped_whole_guard", "whole command time guard (9000 s) hit before stage start", 0.0, false, [], {"tier": "high", "moment": "coast"})
	check(bool(skipped.ok) == false and str(skipped.status) == "skipped_whole_guard" and str(skipped.reason).contains("9000"), "skipped stage record is failed with its reason")
	check(str(skipped.tier) == "high" and str(skipped.moment) == "coast" and int(skipped.limit_sec) == 300, "skipped perf stage keeps tier, moment and limit")
	var gate_src := FileAccess.get_file_as_string("res://tools/mac_gate.gd")
	check(gate_src.contains("Core.stage_record(") and gate_src.contains("\"status\": \"killed\""), "killed child and stage_runs share the failure record")
	check(gate_src.contains("guard_hit_reason") and gate_src.contains("skipped_whole_guard"), "guard-skipped stages record a failed reason")
	check(gate_src.contains("result stage_runs") == false, "no stale placeholder stage runner")

func _test_dry_run_rows() -> void:
	var pid := OS.get_process_id()
	var out_path := "/tmp/round51_gate_dry_%d.json" % pid
	var shots_path := "/tmp/round51_gate_shots_%d" % pid
	DirAccess.remove_absolute(out_path)
	_rm_tree(shots_path)
	var out: Array = []
	var argv: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "tools/mac_gate.gd", "--", "--dry-run", "--out=" + out_path, "--screenshots-dir=" + shots_path]
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray(argv), out, true)
	var txt := "\n".join(out)
	check(code == 0, "headless dry-run exits 0: " + txt.right(240))
	check(not txt.contains("SCRIPT ERROR") and not txt.contains("Parse Error"), "gate script parses and loads headless")
	check(FileAccess.file_exists(out_path), "dry-run writes its JSON report")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(out_path)) if FileAccess.file_exists(out_path) else null
	check(parsed is Dictionary, "dry-run JSON parses")
	if not (parsed is Dictionary):
		return
	var j: Dictionary = parsed
	check(Core.missing_fields(j).is_empty(), "dry-run JSON has every required field: " + str(Core.missing_fields(j)))
	check(int(j.limits.screenshots) == 1800 and int(j.limits.whole_command) == 9000, "dry-run JSON reports the new limits")
	check(int(j.limits.normal) == 300 and int(j.limits.startup) == 240 and int(j.limits.import) == 300 and int(j.limits.fill) == 1800, "dry-run JSON keeps the other limits")
	check(int(j.method.stage_limits_sec.screenshots) == 1800 and int(j.method.stage_limits_sec.whole_command) == 9000, "method block reports the new limits")
	var perf: Array = j.perf
	check(perf.size() == 24, "dry-run has 24 perf cells (4 tiers x 6 moments), got %d" % perf.size())
	for t in Core.TIERS:
		for id in ["coast", "near_planet", "menu"]:
			var found := {}
			for row in perf:
				if str(row.tier) == str(t.id) and str(row.moment) == id:
					found = row
			check(not found.is_empty(), "dry-run has row %s/%s" % [str(t.id), id])
			if not found.is_empty():
				check(found.avg_fps == null and found.one_percent_low_fps == null and found.worst_frame_ms == null and found.median_frame_ms == null, "dry-run row %s/%s has no fake FPS" % [str(t.id), id])
				check(bool(found.real_measurement) == false and str(found.error) == "dry_run", "dry-run row %s/%s is marked dry_run" % [str(t.id), id])
				check(found.active_settings is Dictionary and not (found.active_settings as Dictionary).is_empty(), "dry-run row %s/%s carries planned settings" % [str(t.id), id])
	DirAccess.remove_absolute(out_path)
	_rm_tree(shots_path)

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
