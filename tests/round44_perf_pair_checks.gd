extends SceneTree
## Round 44 paired timing: 5 interleaved trials, base 5a2ff02 vs current,
## same probe, fresh profiles. Steps: startup, menu idle frame, menu relayout,
## Flight frame, Flight relayout. No median step may regress more than +5%.

const BASE_COMMIT := "5a2ff02"
const PAIR_TRIALS := 5
const LIMIT_PERCENT := 5.0
const PROBE := "tools/round44_perf_probe.gd"
const STEPS := ["startup_ms", "menu_idle_ms", "menu_relayout_ms", "flight_frame_ms", "flight_relayout_ms"]

var checks: int = 0
var failures: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		print("FAIL: " + msg)

func _run_output(cmd: String, args: Array) -> Dictionary:
	var out: Array = []
	var code: int = OS.execute(cmd, args, out, true)
	return {"code": code, "text": str(out[0]) if not out.is_empty() else ""}

func _parse_probe(text: String) -> Dictionary:
	var best: Dictionary = {}
	for line in text.split("\n"):
		if line.begins_with("PAIRED_PROBE="):
			var j = JSON.parse_string(line.substr("PAIRED_PROBE=".length()))
			if j is Dictionary:
				best = j
	return best

func _run_probe(wt: String, proj: String, home: String, log_path: String, tag: String) -> Dictionary:
	var exe := OS.get_executable_path()
	var out: Array = []
	var cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home, exe, wt if wt != proj else proj, PROBE, log_path]
	var code: int = OS.execute("bash", ["-c", cmd], out, true)
	var txt := FileAccess.get_file_as_string(log_path) if FileAccess.file_exists(log_path) else ""
	return {"code": code, "data": _parse_probe(txt), "text": txt.right(400)}

func _run_pair(wt: String, proj: String, home_base: String, home_cur: String, tag: String) -> Dictionary:
	var exe := OS.get_executable_path()
	var log_b := "/tmp/r44_pair_b_%s.log" % tag
	var log_c := "/tmp/r44_pair_c_%s.log" % tag
	var base_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home_base, exe, wt, PROBE, log_b]
	var cur_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home_cur, exe, proj, PROBE, log_c]
	var cmd := base_cmd + " & p1=$!; " + cur_cmd + " & p2=$!; wait $p1; c1=$?; wait $p2; c2=$?; echo $c1:$c2"
	var out: Array = []
	OS.execute("bash", ["-c", cmd], out, true)
	var txt_b := FileAccess.get_file_as_string(log_b) if FileAccess.file_exists(log_b) else ""
	var txt_c := FileAccess.get_file_as_string(log_c) if FileAccess.file_exists(log_c) else ""
	return {"base": _parse_probe(txt_b), "current": _parse_probe(txt_c), "codes": str(out[0]).strip_edges() if not out.is_empty() else "", "text_b": txt_b.right(300), "text_c": txt_c.right(300)}

func _median(vals: Array) -> float:
	var a := vals.duplicate()
	a.sort()
	return float(a[int(a.size()) / 2])

func run() -> void:
	var proj: String = ProjectSettings.globalize_path("res://")
	var wt := "/tmp/r44_pair_base_%d" % OS.get_process_id()
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	var add := _run_output("git", ["-C", proj, "worktree", "add", "--detach", wt, BASE_COMMIT])
	check(int(add.get("code", 1)) == 0, "paired base worktree added at %s" % BASE_COMMIT)
	var src_text := FileAccess.get_file_as_string("res://" + PROBE)
	var fb := FileAccess.open(wt + "/" + PROBE, FileAccess.WRITE)
	if fb != null:
		fb.store_string(src_text)
		fb.close()
	var imp := _run_output(OS.get_executable_path(), ["--headless", "--path", wt, "--import"])
	check(int(imp.get("code", 1)) == 0, "paired base worktree import ok")
	var out: Dictionary = {"base_commit": BASE_COMMIT, "trials": PAIR_TRIALS, "limit_percent": LIMIT_PERCENT, "steps": STEPS, "pairs": []}
	var base_vals: Dictionary = {}
	var cur_vals: Dictionary = {}
	for s in STEPS:
		base_vals[s] = []
		cur_vals[s] = []
	for trial in PAIR_TRIALS:
		var hb := "/tmp/r44_perf_base_%d_%d" % [OS.get_process_id(), trial + 1]
		var hc := "/tmp/r44_perf_cur_%d_%d" % [OS.get_process_id(), trial + 1]
		DirAccess.make_dir_recursive_absolute(hb)
		DirAccess.make_dir_recursive_absolute(hc)
		var pair: Dictionary = _run_pair(wt, proj, hb, hc, "%d_%d" % [OS.get_process_id(), trial + 1])
		var rb: Dictionary = pair.get("base", {})
		var rc: Dictionary = pair.get("current", {})
		var ok_trial := true
		for s in STEPS:
			if not rb.has(s) or not rc.has(s):
				ok_trial = false
			else:
				(base_vals[s] as Array).append(float(rb[s]))
				(cur_vals[s] as Array).append(float(rc[s]))
		check(ok_trial, "trial %d parsed all five steps (codes=%s base=%s current=%s)" % [trial + 1, str(pair.get("codes", "")), str(rb), str(rc)])
		if not ok_trial:
			print("PAIR_DEBUG base_tail=" + str(pair.get("text_b", "")).replace("\n", " | ").right(200))
			print("PAIR_DEBUG cur_tail=" + str(pair.get("text_c", "")).replace("\n", " | ").right(200))
		else:
			var rec := {"trial": trial + 1}
			var parts: Array = []
			for s in STEPS:
				rec["base_" + s] = rb[s]
				rec["current_" + s] = rc[s]
				parts.append("%s_base=%.4f %s_current=%.4f" % [s, float(rb[s]), s, float(rc[s])])
			(out["pairs"] as Array).append(rec)
			print("R44_PERF_PAIR trial=%d " % [trial + 1] + " ".join(parts))
	var summary: Dictionary = {}
	for s in STEPS:
		if (base_vals[s] as Array).size() != PAIR_TRIALS or (cur_vals[s] as Array).size() != PAIR_TRIALS:
			check(false, "not enough paired samples for " + s)
			continue
		var bm := _median(base_vals[s])
		var cm := _median(cur_vals[s])
		var ch := (cm - bm) / maxf(0.000001, bm) * 100.0
		summary[s] = {"base_median": snappedf(bm, 0.0001), "current_median": snappedf(cm, 0.0001), "change_percent": snappedf(ch, 0.01)}
		check(ch <= LIMIT_PERCENT, "%s median change %.2f%% <= +%.0f%% (base %.4f current %.4f)" % [s, ch, LIMIT_PERCENT, bm, cm])
		print("R44_PERF_MEDIAN step=%s base=%.4f current=%.4f change=%.2f%%" % [s, bm, cm, ch])
	out["summary"] = summary
	out["checks"] = checks
	out["failures"] = failures
	out["pass"] = failures.is_empty()
	var f := FileAccess.open("res://docs/round44_perf.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	print("ROUND44_PERF_PAIR_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	_run_output("git", ["-C", proj, "worktree", "prune"])
	quit(0 if failures.is_empty() else 1)
