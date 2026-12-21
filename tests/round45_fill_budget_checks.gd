extends SceneTree
## Round 45 fill-budget checks.
## - One switch registry, default off, command line parsing, exact flip/restore.
## - Probe matrix: every scene x every switch, 600 frames + 60 warmup, tree counts
##   and no_renderer headless, tier label and comparability.
## - Paired default-path timing against base f4d9c17, 5 interleaved trials, +5%.
## - Default-path draw call / primitive table before (base) and after (current).

const FillSwitchScript = preload("res://scripts/fill_switches.gd")
const QTS = preload("res://scripts/quality_tier.gd")
const ProbeScript = preload("res://scripts/fill_budget_probe.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const Motion = preload("res://scripts/motion.gd")
const Design = preload("res://scripts/rocket_design.gd")

const BASE_COMMIT := "f4d9c17"
const PAIR_TRIALS := 5
const LIMIT_PERCENT := 5.0
const PAIR_PROBE := "tools/round45_perf_probe.gd"
const PAIR_STEPS := ["menu_idle_ms", "hangar_ms", "pad_idle_high_ms", "pad_idle_balanced_ms", "pad_idle_low_ms", "powered_ascent_ms", "coast_orbit_ms", "near_planet_ms", "map_open_ms"]
const EXPECTED_IDS := ["msaa_off", "fxaa_for_msaa", "hdr_off", "scale_085", "cloud_shell2_off_below_65k", "plume_stepdown_above_3_2k", "radiance_128", "shadows_off_static", "full_look"]

var checks: int = 0
var failures: Array = []
var _matrix_result: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		print("FAIL: " + msg)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run_output(cmd: String, args: Array) -> Dictionary:
	var out: Array = []
	var code: int = OS.execute(cmd, args, out, true)
	return {"code": code, "text": str(out[0]) if not out.is_empty() else ""}

func _write_text(path_abs: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path_abs.get_base_dir())
	var f := FileAccess.open(path_abs, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()

func _read_json(path_abs: String) -> Dictionary:
	if not FileAccess.file_exists(path_abs):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path_abs))
	return parsed if parsed is Dictionary else {}

func _median(vals: Array) -> float:
	var a := vals.duplicate()
	a.sort()
	var n := a.size()
	if n == 0:
		return 0.0
	if n % 2 == 1:
		return float(a[n / 2])
	return 0.5 * (float(a[n / 2 - 1]) + float(a[n / 2]))

func _parse_pair(text: String) -> Dictionary:
	for line in text.split("\n"):
		if line.begins_with("R45_PERF_PROBE="):
			var j = JSON.parse_string(line.substr("R45_PERF_PROBE=".length()))
			if j is Dictionary:
				return j
	return {}

# ---------------------------------------------------------------- pure checks

func _test_registry_and_cli() -> void:
	FillSwitchScript.reset_all()
	check(FillSwitchScript.ids() == EXPECTED_IDS, "switch ids exact and ordered: " + str(FillSwitchScript.ids()))
	check(FillSwitchScript.cut_ids().size() == 8 and not FillSwitchScript.cut_ids().has("full_look"), "eight cut switches plus full_look")
	for id in EXPECTED_IDS:
		check(FillSwitchScript.is_known(id), "switch exists: " + id)
		check(not FillSwitchScript.is_on(id), "switch default off: " + id)
	check(FillSwitchScript.switch_list_text() == "default", "no active switch reads default")
	check(FillSwitchScript.active_ids().is_empty(), "default active list is empty")
	var p_none := FillSwitchScript.parse_switch_args(PackedStringArray([]))
	check(bool(p_none.ok) and (p_none.switches as Array).is_empty(), "no args keeps default off")
	var p_one := FillSwitchScript.parse_switch_args(PackedStringArray(["--fill-switch=scale_085"]))
	check(bool(p_one.ok) and p_one.switches == ["scale_085"], "single CLI switch accepted")
	var p_many := FillSwitchScript.parse_switch_args(PackedStringArray(["--fill-switches=hdr_off,scale_085", "--fill-switch=radiance_128"]))
	check(bool(p_many.ok) and p_many.switches == ["hdr_off", "scale_085", "radiance_128"], "comma and repeated CLI switches accepted in order")
	var p_all := FillSwitchScript.parse_switch_args(PackedStringArray(["--fill-switch=all"]))
	check(bool(p_all.ok) and (p_all.switches as Array).size() == 8 and not (p_all.switches as Array).has("full_look"), "all means the eight cut switches without full_look")
	var p_none2 := FillSwitchScript.parse_switch_args(PackedStringArray(["--fill-switch=none"]))
	check(bool(p_none2.ok) and (p_none2.switches as Array).is_empty(), "none explicitly keeps default")
	var p_bad := FillSwitchScript.parse_switch_args(PackedStringArray(["--fill-switch=not_a_switch"]))
	check(not bool(p_bad.ok) and str(p_bad.error).contains("Unknown fill switch"), "unknown CLI switch rejected")
	var p_mix := FillSwitchScript.parse_switch_args(PackedStringArray(["--fill-switches=full_look,scale_085"]))
	check(not bool(p_mix.ok) and str(p_mix.error).contains("full_look"), "full_look cannot mix with cut switches")
	# No settings or save writes anywhere in the switch path.
	var settings_src := FileAccess.get_file_as_string("res://scripts/settings_store.gd")
	var save_src := FileAccess.get_file_as_string("res://scripts/save_store.gd")
	check(not settings_src.contains("fill_switches") and not settings_src.contains("--fill-switch"), "settings store never reads or writes fill switches")
	check(not save_src.contains("fill_switches") and not save_src.contains("--fill-switch"), "save store never reads or writes fill switches")
	var switch_src := FileAccess.get_file_as_string("res://scripts/fill_switches.gd")
	check(not switch_src.contains("SettingsStore") and not switch_src.contains("SaveStore") and not switch_src.contains("FileAccess"), "switch registry writes no files and no settings")
	var hooks := {
		"cloud_db.gd": "cloud_shell_mode",
		"vehicle_visuals.gd": "plume_mode",
		"quality_tier.gd": "apply_overrides",
		"boot_controller.gd": "apply_from_cmdline",
		"hangar_editor.gd": "apply_overrides",
	}
	for fname in hooks.keys():
		var src := FileAccess.get_file_as_string("res://scripts/" + fname)
		check(src.contains("res://scripts/fill_switches.gd") and src.contains(str(hooks[fname])), "%s has its fill switch hook" % fname)
	# Phone hangar hint wording is whole-word and fits.
	var hint_src := FileAccess.get_file_as_string("res://scripts/hangar_editor.gd")
	check(hint_src.contains("Drag a part to fit it. Empty space turns. Two fingers zoom."), "hangar hint uses whole-word guidance")
	check(hint_src.contains("AUTOWRAP_WORD_SMART") and hint_src.contains("clip_text = true"), "hangar hint keeps word wrap and clip rules")

# ------------------------------------------------------- live switch checks

func _roundtrip(main: Node, menu: Node, id: String, static_scene: bool, label: String) -> Dictionary:
	FillSwitchScript.reset_all()
	var before: Dictionary = FillSwitchScript.capture_state(main)
	var applied: Dictionary = FillSwitchScript.apply_switch(id, main, menu, static_scene)
	check(bool(applied.get("ok", false)), "%s apply ok: %s" % [label, str(applied.get("error", ""))])
	if not bool(applied.get("ok", false)):
		return {}
	var flip: Dictionary = FillSwitchScript.capture_state(main)
	var settings_changed := JSON.stringify(before.get("settings", {})) != JSON.stringify(flip.get("settings", {}))
	var tree_changed := str(before.get("tree", "")) != str(flip.get("tree", ""))
	check(settings_changed or tree_changed, "%s changes settings or tree when flipped" % label)
	check(FillSwitchScript.is_on(id), "%s registry shows on after flip" % label)
	var restored: Dictionary = FillSwitchScript.restore_snapshot(applied.snapshot, main)
	check(FillSwitchScript.states_equal(before, restored), "%s restores exact settings and tree after unflip" % label)
	check(not FillSwitchScript.is_on(id), "%s registry shows off after unflip" % label)
	return {"before": before, "flip": flip, "restored": restored, "settings_changed": settings_changed, "tree_changed": tree_changed}

func _test_live_switches(main: Node, menu: Node, probe: Node) -> void:
	FillSwitchScript.reset_all()
	var ok: bool = bool(await probe._setup_scene("pad_idle_high"))
	check(ok, "live pad_idle_high scene ready for switch checks")
	for id in ["msaa_off", "fxaa_for_msaa", "hdr_off", "scale_085", "radiance_128", "shadows_off_static"]:
		_roundtrip(main, menu, id, true, id + " at pad_idle_high")
	FillSwitchScript.reset_all()
	ok = bool(await probe._setup_scene("powered_ascent"))
	check(ok, "live powered_ascent scene ready for plume check")
	var stack = main.get_node("GameManager").get("current_stack")
	if stack != null and is_instance_valid(stack):
		if stack.get("visual_ignition_hold") != null:
			stack.set("visual_ignition_hold", 0.0)
		stack.call("_update_visual_effects", 0.0)
	var rt_plume := _roundtrip(main, menu, "plume_stepdown_above_3_2k", false, "plume_stepdown_above_3_2k at powered_ascent")
	if stack != null and is_instance_valid(stack):
		var lod_meta := bool(stack.get_meta("plume_lod_active", false))
		check(lod_meta == false, "plume LOD returns off after unflip at ascent")
		check(bool(rt_plume.get("tree_changed", false)) or bool(rt_plume.get("settings_changed", false)), "plume stepdown changes the ascent tree")
	else:
		check(false, "ascent stack exists for plume check")
	# Cloud shell switch is visible where shells fade in, so check it at 34 km coast.
	FillSwitchScript.reset_all()
	ok = bool(await probe._setup_scene("coast_orbit"))
	check(ok, "live coast_orbit scene ready for cloud shell check")
	var cs_coast = main.get_node_or_null("CloudSystem")
	if cs_coast == null:
		cs_coast = main.get_node("GameManager").get("cloud_system")
	if cs_coast != null:
		FillSwitchScript.reset_all()
		var cloud_before: Dictionary = FillSwitchScript.capture_state(main)
		var shells_before := int(cs_coast.call("active_shell_count"))
		var cloud_applied: Dictionary = FillSwitchScript.apply_switch("cloud_shell2_off_below_65k", main, menu, false)
		var shells_flip := int(cs_coast.call("active_shell_count"))
		var cloud_flip: Dictionary = FillSwitchScript.capture_state(main)
		var cloud_tree_changed := str(cloud_before.get("tree", "")) != str(cloud_flip.get("tree", ""))
		check(shells_flip < shells_before, "cloud shell switch lowers active shells below 65 km (%d -> %d)" % [shells_before, shells_flip])
		check(cloud_tree_changed, "cloud shell switch changes the coast tree")
		var cloud_restored: Dictionary = FillSwitchScript.restore_snapshot(cloud_applied.snapshot, main)
		check(FillSwitchScript.states_equal(cloud_before, cloud_restored), "cloud shell switch restores exact settings and tree at coast")
		check(int(cs_coast.call("active_shell_count")) == shells_before, "cloud shell switch restores the second shell after unflip")
	else:
		check(false, "cloud system exists for coast check")
	# full_look from a reduced Balanced baseline.
	FillSwitchScript.reset_all()
	QTS.apply(1, main, menu)
	QTS.probe_mode = true
	await _frames(4)
	var rt_full_bal := _roundtrip(main, menu, "full_look", false, "full_look from Balanced baseline at pad")
	check(bool(rt_full_bal.get("settings_changed", false)), "full_look flips settings from the Balanced baseline")
	# full_look from an Intel-like reduced baseline: one shell below 65 km and plume LOD on.
	FillSwitchScript.reset_all()
	ok = bool(await probe._setup_scene("pad_idle_high"))
	QTS.probe_mode = true
	var gm = main.get_node("GameManager")
	var cs2 = main.get_node_or_null("CloudSystem")
	if cs2 == null:
		cs2 = gm.get("cloud_system")
	var stack2 = gm.get("current_stack")
	var rvp: Viewport = root.get_viewport()
	rvp.msaa_3d = Viewport.MSAA_DISABLED
	rvp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	rvp.scaling_3d_scale = 0.85
	var env_node := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node != null and env_node.environment != null:
		env_node.environment.glow_enabled = true
		if env_node.environment.sky != null:
			env_node.environment.sky.radiance_size = Sky.RADIANCE_SIZE_128
	if cs2 != null:
		cs2.call("set_weak_gpu", true)
		cs2.call("set_tier", 2)
	if stack2 != null and is_instance_valid(stack2):
		stack2.set_meta("perf_weak_gpu", true)
		stack2.set("altitude_asl", 5000.0)
		stack2.set("current_throttle", 0.85)
		stack2.call("set_visual_tier", 2)
		stack2.call("_update_visual_effects", 0.0)
	FillSwitchScript.reset_all()
	var shells_before_full := int(cs2.call("active_shell_count")) if cs2 != null else -1
	var before_full: Dictionary = FillSwitchScript.capture_state(main)
	var applied_full: Dictionary = FillSwitchScript.apply_switch("full_look", main, menu, false)
	check(bool(applied_full.get("ok", false)), "full_look applies on Intel-like baseline")
	var shells_after_full := int(cs2.call("active_shell_count")) if cs2 != null else -1
	check(shells_after_full > shells_before_full, "full_look restores the second cloud shell below 65 km (%d -> %d)" % [shells_before_full, shells_after_full])
	var flip_full: Dictionary = FillSwitchScript.capture_state(main)
	check(str(before_full.get("tree", "")) != str(flip_full.get("tree", "")) or JSON.stringify(before_full.get("settings", {})) != JSON.stringify(flip_full.get("settings", {})), "full_look changes Intel-like tree or settings")
	if stack2 != null and is_instance_valid(stack2):
		stack2.call("_update_visual_effects", 0.0)
	var restored_full: Dictionary = FillSwitchScript.restore_snapshot(applied_full.snapshot, main)
	check(FillSwitchScript.states_equal(before_full, restored_full), "full_look restores exact Intel-like settings and tree")
	check(int(cs2.call("active_shell_count")) == shells_before_full if cs2 != null else true, "full_look unflip restores the one-shell Intel cloud baseline")
	FillSwitchScript.reset_all()
	QTS.apply(2, main, menu)
	QTS.probe_mode = true
	await _frames(2)

# --------------------------------------------------------- probe matrix

func _test_probe_matrix(probe: Node) -> void:
	FillSwitchScript.reset_all()
	QTS.apply(2, probe.main, probe.main.get_node_or_null("UI/Menu"))
	var plan: Dictionary = probe.build_plan("all", "all")
	_matrix_result = await probe.run_plan(plan, 600, 60)
	check(bool(_matrix_result.get("ok", false)), "full probe matrix passes headless: " + str(_matrix_result.get("error", "")))
	var rows: Array = _matrix_result.get("rows", [])
	check(rows.size() == 90, "matrix has 9 scenes x 10 rows = 90 (got %d)" % rows.size())
	check((_matrix_result.get("raw_lines", []) as Array).size() == rows.size(), "one raw R45_FILL line per matrix row")
	check((_matrix_result.get("summary_block", []) as Array).size() == rows.size(), "one compact summary line per matrix row")
	check(bool(_matrix_result.get("headless", false)) and str(_matrix_result.get("renderer", "")) == "no_renderer", "matrix runs headless with no_renderer")
	var seen := {}
	var defaults := {}
	for r in rows:
		var scene := str(r.scene)
		var sw := str(r.switch)
		seen[scene + "/" + sw] = true
		if sw == "default":
			defaults[scene] = r
	for scene in ProbeScript.SCENE_IDS:
		check(defaults.has(scene), "matrix has default row for scene " + scene)
		for id in ["default"] + EXPECTED_IDS:
			check(seen.has(scene + "/" + id), "matrix has row %s/%s" % [scene, id])
	for r in rows:
		var label := "%s/%s" % [str(r.scene), str(r.switch)]
		check(bool(r.ok), "matrix row ok: " + label + " (" + str(r.error) + ")")
		check(r.fps == null, "headless row never prints a fake FPS: " + label)
		check(int(r.frames) >= 600 and int(r.warmup_frames) == 60, "row has 600 frames and 60 warmup: " + label)
		check(str(r.renderer) == "no_renderer" and str(r.counters_source) == "tree_counts_no_renderer", "row is marked no_renderer/tree counts: " + label)
		check(r.median_ms != null and r.worst_ms != null and r.one_percent_low_ms != null, "row has ms stats: " + label)
		check(r.draw_calls != null and r.primitives != null, "row prints draw calls and primitives: " + label)
		check(int(r.tree_draw_units) >= 0 and int(r.tree_primitives) >= 0, "row has tree counts: " + label)
		check(str(r.tier) != "", "row prints runtime tier: " + label)
		check(bool(r.restore_ok) and bool(r.state_equal_after_restore), "row restores settings exactly: " + label)
		check(bool(r.not_comparable) == false and str(r.not_comparable_reason) == "", "row tier matches its default row so it stays comparable: " + label)
		var d = defaults.get(str(r.scene))
		if d != null:
			check(str(r.tier) == str(d.tier), "tier string identical to default row for %s" % label)
		print("R45_TEST_COUNTS scene=%s switch=%s tier=\"%s\" fps=%s draw_calls=%s primitives=%s median_ms=%s status=%s" % [
			str(r.scene), str(r.switch), str(r.tier), "no_renderer", str(r.draw_calls), str(r.primitives), str(r.median_ms), str(r.status)])

# --------------------------------------------------- paired timing + tables

func _run_pair(wt: String, proj: String, home_base: String, home_cur: String, tag: String) -> Dictionary:
	var exe := OS.get_executable_path()
	var log_b := "/tmp/r45_pair_b_%s.log" % tag
	var log_c := "/tmp/r45_pair_c_%s.log" % tag
	var base_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home_base, exe, wt, PAIR_PROBE, log_b]
	var cur_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home_cur, exe, proj, PAIR_PROBE, log_c]
	var cmd := base_cmd + " & p1=$!; " + cur_cmd + " & p2=$!; wait $p1; c1=$?; wait $p2; c2=$?; echo $c1:$c2"
	var out: Array = []
	OS.execute("bash", ["-c", cmd], out, true)
	var txt_b := FileAccess.get_file_as_string(log_b) if FileAccess.file_exists(log_b) else ""
	var txt_c := FileAccess.get_file_as_string(log_c) if FileAccess.file_exists(log_c) else ""
	return {"base": _parse_pair(txt_b), "current": _parse_pair(txt_c), "codes": str(out[0]).strip_edges() if not out.is_empty() else "", "text_b": txt_b.right(400), "text_c": txt_c.right(400)}

func _copy_file(src: String, dst: String) -> bool:
	var text := FileAccess.get_file_as_string(src)
	if text == "":
		return false
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true

func _test_base_pair_and_tables() -> void:
	var proj: String = ProjectSettings.globalize_path("res://")
	var wt := "/tmp/r45_pair_base_%d" % OS.get_process_id()
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	var add := _run_output("git", ["-C", proj, "worktree", "add", "--detach", wt, BASE_COMMIT])
	check(int(add.get("code", 1)) == 0, "base worktree added at %s: %s" % [BASE_COMMIT, str(add.get("text", "")).right(160)])
	if int(add.get("code", 1)) != 0:
		return
	check(_copy_file("res://" + PAIR_PROBE, wt + "/" + PAIR_PROBE), "paired probe copied into base worktree")
	check(_copy_file("res://scripts/fill_switches.gd", wt + "/scripts/fill_switches.gd"), "switch registry copied into base worktree")
	check(_copy_file("res://scripts/fill_budget_probe.gd", wt + "/scripts/fill_budget_probe.gd"), "probe node copied into base worktree")
	check(_copy_file("res://tools/fill_budget_probe.gd", wt + "/tools/fill_budget_probe.gd"), "probe CLI copied into base worktree")
	var imp := _run_output(OS.get_executable_path(), ["--headless", "--path", wt, "--import"])
	check(int(imp.get("code", 1)) == 0, "base worktree import ok")
	# 5 interleaved trials base vs current.
	var base_vals := {}
	var cur_vals := {}
	for s in PAIR_STEPS:
		base_vals[s] = []
		cur_vals[s] = []
	var pairs_out: Array = []
	for trial in PAIR_TRIALS:
		var hb := "/tmp/r45_perf_base_%d_%d" % [OS.get_process_id(), trial + 1]
		var hc := "/tmp/r45_perf_cur_%d_%d" % [OS.get_process_id(), trial + 1]
		DirAccess.make_dir_recursive_absolute(hb)
		DirAccess.make_dir_recursive_absolute(hc)
		var pair: Dictionary = _run_pair(wt, proj, hb, hc, "%d_%d" % [OS.get_process_id(), trial + 1])
		var rb: Dictionary = pair.get("base", {})
		var rc: Dictionary = pair.get("current", {})
		var ok_trial := true
		var parts: Array = []
		var rec := {"trial": trial + 1}
		for s in PAIR_STEPS:
			if not rb.has(s) or not rc.has(s) or float(rb[s]) <= 0.0 or float(rc[s]) <= 0.0:
				ok_trial = false
			else:
				(base_vals[s] as Array).append(float(rb[s]))
				(cur_vals[s] as Array).append(float(rc[s]))
				rec["base_" + s] = rb[s]
				rec["current_" + s] = rc[s]
				parts.append("%s_base=%.4f %s_current=%.4f" % [s, float(rb[s]), s, float(rc[s])])
		check(ok_trial, "paired trial %d parsed all 9 steps (codes=%s)" % [trial + 1, str(pair.get("codes", ""))])
		if not ok_trial:
			print("R45_PAIR_DEBUG base=" + str(rb) + " current=" + str(rc))
			print("R45_PAIR_DEBUG base_tail=" + str(pair.get("text_b", "")).replace("\n", " | ").right(250))
			print("R45_PAIR_DEBUG cur_tail=" + str(pair.get("text_c", "")).replace("\n", " | ").right(250))
		else:
			pairs_out.append(rec)
			print("R45_PERF_PAIR trial=%d " % [trial + 1] + " ".join(parts))
	var paired_summary: Dictionary = {}
	for s in PAIR_STEPS:
		if (base_vals[s] as Array).size() != PAIR_TRIALS or (cur_vals[s] as Array).size() != PAIR_TRIALS:
			check(false, "not enough paired samples for " + s)
			continue
		var bm := _median(base_vals[s])
		var cm := _median(cur_vals[s])
		var change := (cm - bm) / maxf(0.000001, bm) * 100.0
		paired_summary[s] = {"base_median": snappedf(bm, 0.0001), "current_median": snappedf(cm, 0.0001), "change_percent": snappedf(change, 0.01)}
		check(change <= LIMIT_PERCENT, "%s median change %.2f%% <= +%.0f%% (base %.4f current %.4f)" % [s, change, LIMIT_PERCENT, bm, cm])
		print("R45_PERF_MEDIAN step=%s base=%.4f current=%.4f change=%.2f%%" % [s, bm, cm, change])
	# Default-path draw call table before (base) and after (current).
	var base_json := "/tmp/r45_base_default_%d.json" % OS.get_process_id()
	var base_log := "/tmp/r45_base_default_%d.log" % OS.get_process_id()
	var home_base := "/tmp/r45_base_default_home_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(home_base)
	var base_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://tools/fill_budget_probe.gd -- --scenes=all --switches=default --out=%s > %s 2>&1" % [home_base, OS.get_executable_path(), wt, base_json, base_log]
	var out_b: Array = []
	var code_b: int = OS.execute("bash", ["-c", base_cmd], out_b, true)
	check(code_b == 0, "base default-path probe exits 0")
	var base_data := _read_json(base_json)
	var base_rows: Array = base_data.get("rows", [])
	check(base_rows.size() == 9, "base default probe has 9 scene rows (got %d)" % base_rows.size())
	var base_by_scene := {}
	for r in base_rows:
		base_by_scene[str(r.scene)] = r
	var current_by_scene := {}
	for r in _matrix_result.get("rows", []):
		if str(r.switch) == "default":
			current_by_scene[str(r.scene)] = r
	var table_out: Array = []
	for scene in ProbeScript.SCENE_IDS:
		var br = base_by_scene.get(scene)
		var cr = current_by_scene.get(scene)
		check(br != null and cr != null, "default table has before and after for " + scene)
		if br == null or cr == null:
			continue
		check(int(br.get("draw_calls", -1)) == int(cr.get("draw_calls", -2)), "default draw calls unchanged before/after %s (%s vs %s)" % [scene, str(br.get("draw_calls")), str(cr.get("draw_calls"))])
		check(int(br.get("primitives", -1)) == int(cr.get("primitives", -2)), "default primitives unchanged before/after %s (%s vs %s)" % [scene, str(br.get("primitives")), str(cr.get("primitives"))])
		var row := {
			"scene": scene,
			"before_draw_calls": br.get("draw_calls"), "before_primitives": br.get("primitives"),
			"after_draw_calls": cr.get("draw_calls"), "after_primitives": cr.get("primitives"),
		}
		table_out.append(row)
		print("R45_DEFAULT_TABLE scene=%s before_draw_calls=%s before_primitives=%s after_draw_calls=%s after_primitives=%s" % [scene, str(br.get("draw_calls")), str(br.get("primitives")), str(cr.get("draw_calls")), str(cr.get("primitives"))])
	var result_doc := {
		"round": 45, "base_commit": BASE_COMMIT, "trials": PAIR_TRIALS, "limit_percent": LIMIT_PERCENT,
		"steps": PAIR_STEPS, "pairs": pairs_out, "paired_summary": paired_summary,
		"default_table": table_out,
		"fill_matrix": {
			"rows": _matrix_result.get("rows", []), "raw_lines": _matrix_result.get("raw_lines", []),
			"summary_block": _matrix_result.get("summary_block", []),
			"tier": _matrix_result.get("tier", ""), "renderer": _matrix_result.get("renderer", "no_renderer"),
		},
		"checks": checks, "failures": failures, "pass": failures.is_empty(),
	}
	_write_text("res://docs/round45_results.json", JSON.stringify(result_doc, "\t", true))
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	_run_output("git", ["-C", proj, "worktree", "prune"])

func run() -> void:
	var pair_only := OS.get_cmdline_user_args().has("--pair-only")
	var live_only := OS.get_cmdline_user_args().has("--live-only")
	var main = null
	if not pair_only:
		_test_registry_and_cli()
		Entitlements.set_dev_full_game_unlocked(true)
		SaveStore.delete_file()
		SaveStore.reset()
		SaveStore.dev_unlock_all_nodes()
		SettingsStore.delete_file()
		SettingsStore.load_settings(true)
		Motion.set_reduced(false)
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await _frames(4)
		var menu = main.get_node_or_null("UI/Menu")
		var gm = main.get_node_or_null("GameManager")
		check(menu != null and gm != null, "main scene has Menu and GameManager")
		var probe = ProbeScript.new()
		probe.name = "FillBudgetProbe"
		probe.main = main
		probe.menu = menu
		probe.gm = gm
		root.add_child(probe)
		await _frames(1)
		if menu != null and gm != null:
			await _test_live_switches(main, menu, probe)
			if not live_only:
				await _test_probe_matrix(probe)
	if pair_only:
		var prev := _read_json("res://docs/round45_results.json")
		_matrix_result = prev.get("fill_matrix", {})
	if not live_only:
		await _test_base_pair_and_tables()
	var ok := failures.is_empty()
	print("ROUND45_FILL_BUDGET_CHECKS %s checks=%d failures=%d" % ["PASS" if ok else "FAIL", checks, failures.size()])
	if main != null and is_instance_valid(main):
		main.queue_free()
	await _frames(2)
	quit(0 if ok else 1)
