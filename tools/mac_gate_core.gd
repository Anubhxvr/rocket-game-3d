extends RefCounted
## Pure rules for the round 36 Mac evidence gate.
## No scene access, no renderer access and no file writes live here.

const QualityTierScript = preload("res://scripts/quality_tier.gd")

## The gate is the only writer of the tools-only stock High flag. Every tier
## stage calls this cleanup, including a failed stage or a killed child.
static func set_stock_high_hook(enabled: bool) -> void:
	QualityTierScript.force_full_gpu_path_for_tools = enabled

static func reset_stock_high_hook_after_stage(failed: bool, reason: String = "") -> Dictionary:
	QualityTierScript.force_full_gpu_path_for_tools = false
	return {"failed": failed, "reason": reason, "hook_reset": not QualityTierScript.force_full_gpu_path_for_tools}

const ROUND := 36
## Round 51: one table holds every stage timeout and the whole-run guard.
## Edit a number here only. The named constants, stage_limits() and
## stage_limit_for() all read this table.
## prepare_copy / sandbox_import: setup stages.
## startup: one cold boot child (3 runs).
## screenshots: one child captures 33 shots (raised in round 51).
## perf: one tier x moment child (warms up 3 s and samples 20 s).
## fill_budget: 22 fill rows x at least 660 frames.
## whole_command: guard for the whole run (raised in round 51).
const STAGE_LIMIT_TABLE := {
	"prepare_copy": 300,
	"sandbox_import": 300,
	"startup": 240,
	"screenshots": 1800,
	## Round 53: one perf child loads the project and measures one 23 s row.
	"perf": 300,
	"fill_budget": 1800,
	## Round 53: fill runs before the 24 perf children and the guard covers both.
	"whole_command": 9000,
}
const STAGE_LIMIT_SEC := STAGE_LIMIT_TABLE["perf"]
const STARTUP_LIMIT_SEC := STAGE_LIMIT_TABLE["startup"]
const SHOTS_LIMIT_SEC := STAGE_LIMIT_TABLE["screenshots"]
const IMPORT_LIMIT_SEC := STAGE_LIMIT_TABLE["sandbox_import"]
const WHOLE_LIMIT_SEC := STAGE_LIMIT_TABLE["whole_command"]
const FILL_LIMIT_SEC := STAGE_LIMIT_TABLE["fill_budget"]
const FILL_FRAMES := 600
const FILL_WARMUP := 60
const FILL_SWITCHES := ["default", "msaa_off", "fxaa_for_msaa", "hdr_off", "scale_085", "cloud_shell2_off_below_65k", "plume_stepdown_above_3_2k", "radiance_128", "shadows_off_static", "full_look"]
const FILL_GATE_PLAN := {
	"pad_idle_high": ["default", "msaa_off", "fxaa_for_msaa", "hdr_off", "scale_085", "cloud_shell2_off_below_65k", "plume_stepdown_above_3_2k", "radiance_128", "shadows_off_static", "full_look"],
	"powered_ascent": ["default", "msaa_off", "fxaa_for_msaa", "hdr_off", "scale_085", "cloud_shell2_off_below_65k", "plume_stepdown_above_3_2k", "radiance_128", "shadows_off_static", "full_look"],
	"near_planet": ["default", "full_look"],
}

static func fill_expected_rows() -> Array:
	var out: Array = []
	for scene_id in FILL_GATE_PLAN.keys():
		for sw in FILL_GATE_PLAN[scene_id]:
			out.append({"scene": str(scene_id), "switch": str(sw)})
	return out
const WARMUP_SEC := 3.0
const SAMPLE_SEC := 20.0
const BENCH_SIZE := [844, 390]
const SHOT_SIZES := [[844, 390], [1280, 720], [1565, 720]]
const MOMENTS := [
	{"id": "pad", "alt_m": 5.0, "throttle": 0.0, "scene": "flight", "mission": "earth_coastal_01", "rocket": "Coastal Standard"},
	{"id": "ascent", "alt_m": 5000.0, "throttle": 0.85, "scene": "flight", "mission": "earth_coastal_01", "rocket": "Coastal Standard"},
	{"id": "vacuum", "alt_m": 34000.0, "throttle": 0.85, "scene": "flight", "mission": "earth_coastal_01", "rocket": "Coastal Standard"},
	## Round 51: coast (in orbit, engines off), near planet (close approach view) and
	## menu (title and pause). Same child and same hold/sample method as pad and ascent.
	{"id": "coast", "alt_m": 34000.0, "throttle": 0.0, "scene": "flight", "mission": "earth_coastal_01", "rocket": "Coastal Standard"},
	{"id": "near_planet", "alt_m": 100000.0, "throttle": 0.0, "scene": "flight", "mission": "earth_orbit_01", "rocket": "Orbit Runner"},
	{"id": "menu", "alt_m": 0.0, "throttle": 0.0, "scene": "menu", "mission": "", "rocket": "", "pause": true},
]
const SCREENS := [
	"title", "mission_control", "campaign", "space_agency_exterior",
	"high_bay_editor", "flight_pad", "ascent", "vacuum", "map", "results", "settings",
]
const TIERS := [
	{
		"id": "low", "label": "Low", "tier": 0, "force_full": false, "requires_intel": false,
		"meaning": "Low: the lightest look. Smaller 3D image and fewer effects.",
		"planned_settings": {
			"resolution_scale": 0.70, "msaa": "disabled", "fxaa": false, "glow": false,
			"aces": true, "cloud_shell_count": 1, "plume_segments": 12,
			"plume_lod": "off", "weak_gpu_path": false,
		},
	},
	{
		"id": "balanced", "label": "Balanced", "tier": 1, "force_full": false, "requires_intel": false,
		"meaning": "Balanced: a middle look. Lower 3D scale, no MSAA (edge smoothing), glow on.",
		"planned_settings": {
			"resolution_scale": 0.75, "msaa": "disabled", "fxaa": false, "glow": true,
			"aces": true, "cloud_shell_count": 2, "plume_segments": 16,
			"plume_lod": "off", "weak_gpu_path": false,
		},
	},
	{
		"id": "high", "label": "High", "tier": 2, "force_full": true, "requires_intel": false,
		"meaning": "Stock High: the full look measured on this Mac, with full 3D scale and MSAA forced on.",
		"planned_settings": {
			"resolution_scale": 1.0, "msaa": "2x", "fxaa": false, "glow": true,
			"aces": true, "cloud_shell_count": 2, "plume_segments": 24,
			"plume_lod": "off", "weak_gpu_path": false,
		},
	},
	{
		"id": "high_intel", "label": "High Intel", "tier": 2, "force_full": false, "requires_intel": true,
		"meaning": "High Intel: High with the Intel Mac changes. This Mac uses it on its own.",
		"planned_settings": {
			"resolution_scale": 0.85, "msaa": "disabled", "fxaa": true, "glow": true,
			"aces": true, "cloud_shell_count": 1, "plume_segments": 24,
			"plume_lod": "on_above_3200m", "weak_gpu_path": true,
		},
	},
]

static func stage_limits() -> Dictionary:
	return {
		"normal": int(STAGE_LIMIT_TABLE["perf"]),
		"startup": int(STAGE_LIMIT_TABLE["startup"]),
		"screenshots": int(STAGE_LIMIT_TABLE["screenshots"]),
		"import": int(STAGE_LIMIT_TABLE["sandbox_import"]),
		"fill": int(STAGE_LIMIT_TABLE["fill_budget"]),
		"whole_command": int(STAGE_LIMIT_TABLE["whole_command"]),
	}

static func stage_limit_for(stage_name: String) -> int:
	if stage_name == "fill_budget":
		return int(STAGE_LIMIT_TABLE["fill_budget"])
	if stage_name == "sandbox_import" or stage_name == "prepare_copy":
		return int(STAGE_LIMIT_TABLE["sandbox_import"])
	if stage_name.begins_with("boot") or stage_name.begins_with("startup"):
		return int(STAGE_LIMIT_TABLE["startup"])
	if stage_name.begins_with("screenshots"):
		return int(STAGE_LIMIT_TABLE["screenshots"])
	return int(STAGE_LIMIT_TABLE["perf"])

## Total stages in a real run: prepare copy, import, 3 cold startups, screenshots,
## one perf child per tier and moment, and the fill-budget probe.
static func total_stage_count() -> int:
	return 2 + 3 + 1 + TIERS.size() * MOMENTS.size() + 1

## One record per stage in stage_runs. A killed or timed-out stage sets ok=false,
## overrun=true and keeps its reason so the JSON output has no silent gap.
static func stage_record(stage: String, ok: bool, status: String, reason: String, elapsed_sec: float = 0.0, overrun: bool = false, argv: Array = [], extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"stage": stage, "ok": ok, "status": status,
		"overrun": overrun, "elapsed_sec": elapsed_sec,
		"error": reason, "reason": reason,
		"limit_sec": stage_limit_for(stage),
		"argv": argv.duplicate(true),
	}
	for k in extra.keys():
		rec[k] = extra[k]
	return rec

## Builds the exact user arguments (after "--") for every child role. The
## coordinator launches children with this list and the checks feed the same
## list to parse_args, so the two sides cannot drift apart again.
static func child_args(role: String, out_path: String, extra: Dictionary = {}) -> Array:
	var a: Array = []
	a.append("--launch-wall=%.6f" % float(extra.get("launch_wall", 0.0)))
	a.append("--sandbox-id=" + str(extra.get("sandbox_id", "")))
	a.append("--role=" + role)
	if role == "boot-child":
		a.append("--run=%d" % int(extra.get("run", 1)))
	elif role == "shot-child":
		a.append("--screenshots-dir=" + str(extra.get("screenshots_dir", "")))
	elif role == "perf-child":
		a.append("--tier=" + str(extra.get("tier", "")))
		a.append("--moment=" + str(extra.get("moment", "")))
	a.append("--out=" + out_path)
	return a

static func import_cache_dir(project_root: String) -> String:
	return project_root.path_join(".godot").path_join("imported")

## True only when the source has a non-empty .godot/imported cache file. The copy
## then reuses it and runs --import only to fill gaps.
static func has_usable_import_cache(project_root: String) -> bool:
	var d := import_cache_dir(project_root)
	if not DirAccess.dir_exists_absolute(d):
		return false
	var da := DirAccess.open(d)
	if da == null:
		return false
	var found := false
	da.list_dir_begin()
	var n := da.get_next()
	while n != "":
		if n != "." and n != ".." and not da.current_is_dir():
			var f := FileAccess.open(d.path_join(n), FileAccess.READ)
			if f != null:
				var size := f.get_length()
				f.close()
				if size > 0:
					found = true
					break
		n = da.get_next()
	da.list_dir_end()
	return found

static func import_mode_for(project_root: String) -> String:
	return "cache_copied" if has_usable_import_cache(project_root) else "full_import"

## Small report written when the coordinator stops early. The owner can send this
## back even when no measurements or screenshots were made.
static func build_failure_result(run_id: String, generated_at: String, failed_stage: String, reason: String) -> Dictionary:
	return {
		"round": ROUND,
		"schema_version": 1,
		"tool": "tools/mac_gate.gd",
		"mode": "mac_real",
		"ok": false,
		"run_id": run_id,
		"generated_at": generated_at,
		"failed_stage": failed_stage,
		"reason": reason,
		"limits": stage_limits(),
		"errors": [reason],
		"summary": {
			"worst_tier": null, "worst_moment": null, "worst_fps": null,
			"likely_causes": [],
			"cause_note": "Run failed before a full report was made.",
		},
	}

static func is_blank_or_uniform(std_luma: float, unique_colors: int) -> bool:
	return std_luma < 0.002 or unique_colors <= 2

static func moment_by_id(id: String) -> Dictionary:
	for m in MOMENTS:
		if str(m.id) == id:
			return m
	return {}

static func tier_by_id(id: String) -> Dictionary:
	for t in TIERS:
		if str(t.id) == id:
			return t
	return {}

static func screenshot_entries(folder: String) -> Array:
	var out: Array = []
	for screen in SCREENS:
		for sz in SHOT_SIZES:
			var size_key := "%dx%d" % [int(sz[0]), int(sz[1])]
			out.append({
				"file": "%s_%s.png" % [str(screen), size_key],
				"screen": str(screen),
				"size": size_key,
				"target_width": int(sz[0]),
				"target_height": int(sz[1]),
				"path": folder.path_join("%s_%s.png" % [str(screen), size_key]),
				"status": "planned",
			})
	return out

## Round 53: finalize a perf child result. An empty reason is a success; any
## real reason is kept verbatim instead of the old placeholder.
static func finalize_perf_child(res: Dictionary, fail_reason: String, rows: Array) -> Dictionary:
	var out: Dictionary = res.duplicate(true)
	out["rows"] = rows.duplicate(true)
	out["error"] = fail_reason
	out["ok"] = fail_reason == ""
	return out

## Round 53: early perf precondition check before loading the world.
static func perf_precheck(tier_def: Dictionary, moment_def: Dictionary, gpu_path: String) -> Dictionary:
	if tier_def.is_empty() or moment_def.is_empty():
		return {"ok": false, "applicable": true, "error": "invalid tier or moment for perf child"}
	if bool(tier_def.get("requires_intel", false)) and gpu_path != "intel":
		return {"ok": false, "applicable": false, "error": "not_applicable_not_intel_mac"}
	return {"ok": true, "applicable": true, "error": ""}

## Round 53: script class cache health. A missing cache or a cache that lacks a
## class_name declared under scripts/ is stale, and so is a cache older than the
## newest script file.
static func script_class_cache_path(project_root: String) -> String:
	return project_root.path_join(".godot").path_join("global_script_class_cache.cfg")

static func _collect_gd_files(dir_abs: String, out: Array) -> void:
	var da := DirAccess.open(dir_abs)
	if da == null:
		return
	da.list_dir_begin()
	var n := da.get_next()
	while n != "":
		if n != "." and n != "..":
			var p := dir_abs.path_join(n)
			if da.current_is_dir():
				_collect_gd_files(p, out)
			elif n.ends_with(".gd"):
				out.append(p)
		n = da.get_next()
	da.list_dir_end()

static func project_class_names(project_root: String) -> Array:
	var files: Array = []
	_collect_gd_files(project_root.path_join("scripts"), files)
	var names: Array = []
	for f in files:
		var txt := FileAccess.get_file_as_string(str(f))
		for line in txt.split("\n"):
			var l := str(line).strip_edges()
			if l.begins_with("class_name "):
				var cname := l.substr(11).strip_edges().split(" ")[0]
				if cname != "" and not names.has(cname):
					names.append(cname)
	return names

static func script_class_cache_status(project_root: String) -> Dictionary:
	var cache_path := script_class_cache_path(project_root)
	var classes := project_class_names(project_root)
	if not FileAccess.file_exists(cache_path):
		return {"ok": false, "stale": true, "exists": false, "cache_path": cache_path, "missing_classes": classes.duplicate(), "reason": "script class cache missing"}
	var txt := FileAccess.get_file_as_string(cache_path)
	var missing: Array = []
	for c in classes:
		if not txt.contains("\"class\": &\"" + str(c) + "\"") and not txt.contains("\"class\": \"" + str(c) + "\""):
			missing.append(c)
	var cache_mtime := FileAccess.get_modified_time(cache_path)
	var files: Array = []
	_collect_gd_files(project_root.path_join("scripts"), files)
	var newer: Array = []
	for f in files:
		if FileAccess.get_modified_time(str(f)) > cache_mtime:
			newer.append(str(f).substr(project_root.length()).trim_prefix("/"))
	if not missing.is_empty():
		return {"ok": false, "stale": true, "exists": true, "cache_path": cache_path, "missing_classes": missing, "newer_scripts": newer, "reason": "script class cache lacks: " + ", ".join(PackedStringArray(missing.slice(0, 5)))}
	if not newer.is_empty():
		return {"ok": false, "stale": true, "exists": true, "cache_path": cache_path, "missing_classes": [], "newer_scripts": newer, "reason": "script class cache is older than " + str((newer as Array)[0])}
	return {"ok": true, "stale": false, "exists": true, "cache_path": cache_path, "missing_classes": [], "newer_scripts": [], "reason": ""}

static func parse_args(args: PackedStringArray, project_root: String = "") -> Dictionary:
	var out := {
		"ok": true, "error": "", "dry_run": false, "out": "",
		"screenshots_dir": "", "role": "coordinator", "tier": "", "moment": "",
		"run_id": "", "run": 1, "launch_wall": 0.0, "sandbox_id": "", "root": project_root,
	}
	var role_seen := false
	for a in args:
		var s := str(a)
		if s == "--dry-run":
			out.dry_run = true
		elif s.begins_with("--out="):
			out.out = s.substr(6)
		elif s.begins_with("--screenshots-dir="):
			out.screenshots_dir = s.substr(18)
		elif s.begins_with("--role="):
			out.role = s.substr(7)
			role_seen = true
		elif s.begins_with("--tier="):
			out.tier = s.substr(7)
		elif s.begins_with("--moment="):
			out.moment = s.substr(9)
		elif s.begins_with("--run-id="):
			out.run_id = s.substr(9)
		elif s.begins_with("--run="):
			var rv := s.substr(6)
			if not rv.is_valid_int() or int(rv) < 1:
				out.ok = false
				out.error = "--run needs a positive integer."
				return out
			out.run = int(rv)
		elif s.begins_with("--launch-wall="):
			out.launch_wall = float(s.substr(14)) if s.substr(14).is_valid_float() else 0.0
		elif s.begins_with("--sandbox-id="):
			out.sandbox_id = s.substr(13)
		elif s.begins_with("--child-result="):
			pass
		else:
			out.ok = false
			out.error = "Unknown argument: " + s
			return out
	var is_child := str(out.role) != "coordinator"
	if not is_child and role_seen:
		out.ok = false
		out.error = "Internal role arguments are not accepted from the command line."
		return out
	if is_child:
		if str(out.role) not in ["boot-child", "shot-child", "perf-child", "fill-child"]:
			out.ok = false
			out.error = "Unknown internal role: " + str(out.role)
			return out
		if str(out.out) == "":
			out.ok = false
			out.error = "Child role needs --out=<file>."
			return out
		if str(out.role) == "perf-child" and (tier_by_id(str(out.tier)).is_empty() or moment_by_id(str(out.moment)).is_empty()):
			out.ok = false
			out.error = "Child role needs a valid --tier and --moment."
			return out
		return out
	if str(out.out).contains("..") or str(out.screenshots_dir).contains(".."):
		out.ok = false
		out.error = "Output paths must not contain '..'."
		return out
	if str(out.out) != "" and not (str(out.out).begins_with("res://") or str(out.out).begins_with("user://") or str(out.out).begins_with("/")):
		out.out = "res://" + str(out.out)
	if str(out.screenshots_dir) != "" and not (str(out.screenshots_dir).begins_with("res://") or str(out.screenshots_dir).begins_with("user://") or str(out.screenshots_dir).begins_with("/")):
		out.screenshots_dir = "res://" + str(out.screenshots_dir)
	if str(out.screenshots_dir) != "":
		var sd := str(out.screenshots_dir)
		if not sd.ends_with("/"):
			sd += "/"
		out.screenshots_dir = sd
	return out

static func default_report_res(date: String) -> String:
	return "res://docs/mac_gate_%s.json" % date

static func default_shots_res(date: String, time_key: String) -> String:
	return "res://docs/screenshots/mac_gate_%s_%s/" % [date, time_key]

static func is_date_key(s: String) -> bool:
	if s.length() != 10:
		return false
	var parts := s.split("-")
	if parts.size() != 3:
		return false
	for p in parts:
		if not str(p).is_valid_int():
			return false
	return int(parts[0]) >= 2020 and int(parts[1]) >= 1 and int(parts[1]) <= 12 and int(parts[2]) >= 1 and int(parts[2]) <= 31

static func compute_perf_stats(times_ms: Array) -> Dictionary:
	var vals: Array = []
	for v in times_ms:
		if v != null and float(v) > 0.0:
			vals.append(float(v))
	if vals.is_empty():
		return {"avg_fps": null, "one_percent_low_fps": null, "worst_frame_ms": null, "median_frame_ms": null, "frames": 0, "elapsed_sec": null}
	vals.sort()
	var n := vals.size()
	var total := 0.0
	for v in vals:
		total += v
	var slow_n := maxi(1, int(ceil(float(n) * 0.01)))
	var slow_total := 0.0
	for i in slow_n:
		slow_total += vals[n - 1 - i]
	var slow_mean := slow_total / float(slow_n)
	var median_ms := 0.0
	if n % 2 == 1:
		median_ms = float(vals[(n - 1) / 2])
	else:
		median_ms = (float(vals[n / 2 - 1]) + float(vals[n / 2])) * 0.5
	var stats: Dictionary = {
		"avg_fps": snappedf(1000.0 * float(n) / total, 0.01),
		"one_percent_low_fps": snappedf(1000.0 / slow_mean, 0.01),
		"worst_frame_ms": snappedf(float(vals[n - 1]), 0.001),
		"median_frame_ms": snappedf(median_ms, 0.001),
		"frames": n,
		"elapsed_sec": snappedf(total / 1000.0, 0.001),
		"one_percent_sample_count": slow_n,
	}
	return stats

static func _valid_rows(rows: Array) -> Array:
	var out: Array = []
	for r in rows:
		if r is Dictionary and r.get("avg_fps") != null and bool(r.get("valid", true)):
			out.append(r)
	return out

static func _row(rows: Array, tier: String, moment: String) -> Dictionary:
	for r in rows:
		if str(r.get("tier", "")) == tier and str(r.get("moment", "")) == moment and r.get("avg_fps") != null and bool(r.get("valid", true)):
			return r
	return {}

static func _f(v) -> float:
	return 0.0 if v == null else float(v)

static func worst_row(rows: Array) -> Dictionary:
	var valid := _valid_rows(rows)
	if valid.is_empty():
		return {}
	var best: Dictionary = valid[0]
	for r in valid:
		if float(r.avg_fps) < float(best.avg_fps) - 0.0001:
			best = r
	return best

static func build_causes(rows: Array, tiers: Array = TIERS) -> Array:
	var valid := _valid_rows(rows)
	if valid.is_empty():
		return []
	var w := worst_row(valid)
	var wt := str(w.tier)
	var wm := str(w.moment)
	var wfps := float(w.avg_fps)
	var candidates: Array = []
	var settings_cache := {}
	for r in valid:
		if not settings_cache.has(str(r.tier)):
			settings_cache[str(r.tier)] = r.get("active_settings", {})

	# 1. MSAA and full resolution scale: stock High much slower than Intel High at the same moment.
	var hi := _row(valid, "high", wm)
	var intel := _row(valid, "high_intel", wm)
	if not hi.is_empty() and not intel.is_empty():
		var hs: Dictionary = settings_cache.get("high", {})
		var iset: Dictionary = settings_cache.get("high_intel", {})
		var hf := float(hi.avg_fps)
		var inf := float(intel.avg_fps)
		if hf > 0.0 and inf > hf * 1.08 and str(hs.get("msaa", "")) == "2x" and float(hs.get("resolution_scale", 1.0)) > float(iset.get("resolution_scale", 0.85)):
			candidates.append({
				"id": "msaa_resolution_fill_rate",
				"label": "MSAA (edge smoothing) and full 3D scale",
				"confidence": "likely" if inf >= hf * 1.25 else "possible",
				"evidence": ["Stock High at %s: %.2f FPS at scale %.2f with MSAA %s." % [wm, hf, float(hs.get("resolution_scale", 1.0)), str(hs.get("msaa", ""))], "High Intel at %s: %.2f FPS at scale %.2f with FXAA %s." % [wm, inf, float(iset.get("resolution_scale", 0.85)), str(iset.get("fxaa", false))]],
				"note": "A lower pixel count and no MSAA are the main setting differences. This is a candidate, not a profiler result.",
				"score": 10.0 + (inf / hf - 1.0) * 10.0,
			})

	# 2. Glow and post effects: Balanced much slower than Low, or High slower than Balanced.
	var bal := _row(valid, "balanced", wm)
	var low := _row(valid, "low", wm)
	if not bal.is_empty() and not low.is_empty():
		var bs: Dictionary = settings_cache.get("balanced", {})
		var ls: Dictionary = settings_cache.get("low", {})
		var bf := float(bal.avg_fps)
		var lf := float(low.avg_fps)
		if bf > 0.0 and lf > bf * 1.12 and bool(bs.get("glow", false)) != bool(ls.get("glow", false)):
			candidates.append({
				"id": "glow_post_processing",
				"label": "Glow and post effects",
				"confidence": "possible",
				"evidence": ["Low at %s: %.2f FPS with glow %s." % [wm, lf, str(ls.get("glow", false))], "Balanced at %s: %.2f FPS with glow %s." % [wm, bf, str(bs.get("glow", false))]],
				"note": "Glow is one difference between these rows. Other scale and scene differences also exist.",
				"score": 8.0 + (lf / bf - 1.0) * 8.0,
			})

	# 3. Plume work: worse under throttle than on the pad.
	var wrow := _row(valid, wt, wm)
	var pad := _row(valid, wt, "pad")
	if not pad.is_empty() and wm != "pad":
		var pf := float(pad.avg_fps)
		if pf > 0.0 and pf > wfps * 1.12:
			var ws: Dictionary = wrow.get("active_settings", {})
			var segs := int(ws.get("plume_segments", 0))
			var lod := str(ws.get("plume_lod", "off"))
			candidates.append({
				"id": "plume_engine_work",
				"label": "Engine plume work at throttle",
				"confidence": "likely" if (pf > wfps * 1.35 and segs >= 16) else "possible",
				"evidence": ["%s/%s: %.2f FPS at throttle %.2f versus %s/pad %.2f FPS at throttle 0." % [wt, wm, wfps, float(wrow.get("throttle", 0.0)), wt, pf], "Plume segments %d; plume altitude reduction %s." % [segs, lod]],
				"note": "The pad and the later moments differ by throttle and scene position. This does not prove plume cost.",
				"score": 9.0 + (pf / maxf(wfps, 0.01) - 1.0) * 7.0,
			})

	# 4. Cloud shells in vacuum/ascent.
	if wm != "pad":
		var ws2: Dictionary = wrow.get("active_settings", {})
		var shells := int(ws2.get("cloud_shell_count", 0))
		if shells > 0:
			candidates.append({
				"id": "cloud_shells",
				"label": "Cloud shell fill cost",
				"confidence": "possible" if wm == "vacuum" else "weak",
				"evidence": ["Worst row %s/%s is %.2f FPS with %d active cloud shell(s)." % [wt, wm, wfps, shells], "Cloud decks are not active in vacuum."],
				"note": "Cloud shells draw over the whole planet. A layer-off test is needed to measure their share.",
				"score": 7.0 + (2.0 if wm == "vacuum" else 0.0) + float(shells) * 0.5,
			})

	# 5. Draw-call / primitive submission load.
	var dc = w.get("gpu_counters", {}).get("draw_calls", {}).get("mean")
	var pc = w.get("gpu_counters", {}).get("primitives", {}).get("mean")
	if dc != null or pc != null:
		var high_draw := _f(dc) >= 200.0 or _f(pc) >= 100000.0
		candidates.append({
			"id": "draw_submission",
			"label": "Draw submission and scene detail",
			"confidence": "possible" if high_draw else "weak",
			"evidence": ["Worst row %s/%s reported mean draw calls %s and mean primitives %s." % [wt, wm, "unavailable" if dc == null else "%.1f" % _f(dc), "unavailable" if pc == null else "%.0f" % _f(pc)]],
			"note": "Many draws can cost CPU time even when the GPU is not full.",
			"score": 6.0 + (_f(dc) / 100.0) + (_f(pc) / 100000.0),
		})

	# 6. Flat frame rate across very different tiers points away from fill rate.
	var fps_min := 1.0e12
	var fps_max := 0.0
	for r in valid:
		fps_min = minf(fps_min, float(r.avg_fps))
		fps_max = maxf(fps_max, float(r.avg_fps))
	if fps_max > 0.0 and fps_min / fps_max > 0.78 and valid.size() >= 3:
		candidates.append({
			"id": "cpu_or_thermal_limit",
			"label": "CPU or thermal limit, not fill rate",
			"confidence": "possible" if fps_min / fps_max > 0.86 else "weak",
			"evidence": ["FPS across all valid tier and moment rows stays between %.2f and %.2f." % [fps_min, fps_max], "The rows use different resolution scale, MSAA and glow settings but keep similar FPS."],
			"note": "This is an exclusion signal. CPU time, window focus and heat were not profiled by this kit.",
			"score": 6.5 + (fps_min / fps_max) * 3.0,
		})

	# Always return three candidates. Fallbacks stay clearly weak.
	if candidates.is_empty():
		candidates.append({
			"id": "worst_row_scene_load",
			"label": "Scene work in the slowest row",
			"confidence": "weak",
			"evidence": ["Slowest valid row is %s/%s at %.2f FPS." % [wt, wm, wfps]],
			"note": "Captured settings do not separate one cause. Use the raw frame times and counters for the next test.",
			"score": 3.0,
		})
	while candidates.size() < 3:
		var idx := candidates.size()
		if idx == 1:
			candidates.append({
				"id": "resolution_and_aa",
				"label": "Resolution scale and anti-aliasing cost",
				"confidence": "weak",
				"evidence": ["Slowest row %s/%s is %.2f FPS; captured settings are in that row." % [wt, wm, wfps]],
				"note": "A fixed-setting comparison is needed to separate this from other costs.",
				"score": 2.0,
			})
		else:
			candidates.append({
				"id": "scene_complexity",
				"label": "General scene load",
				"confidence": "weak",
				"evidence": ["Slowest row %s/%s is %.2f FPS with %d frame(s)." % [wt, wm, wfps, int(w.get("frames", 0))]],
				"note": "No single captured setting stands out. Treat this as a low-confidence lead.",
				"score": 1.0,
			})
	candidates.sort_custom(func(a, b):
		if is_equal_approx(float(a.score), float(b.score)):
			return str(a.id) < str(b.id)
		return float(a.score) > float(b.score))
	var out: Array = []
	for c in candidates.slice(0, 3):
		out.append({"id": c.id, "label": c.label, "confidence": c.confidence, "evidence": c.evidence, "note": c.note})
	return out

static func build_summary(rows: Array, json_path: String, shots_folder: String, real: bool, dry_run: bool) -> Dictionary:
	var w := worst_row(rows) if real and not dry_run else {}
	var causes: Array = []
	if real and not dry_run and not w.is_empty():
		causes = build_causes(rows)
	return {
		"worst_tier": str(w.get("tier", "")) if not w.is_empty() else null,
		"worst_tier_label": str(w.get("tier_label", "")) if not w.is_empty() else null,
		"worst_moment": str(w.get("moment", "")) if not w.is_empty() else null,
		"worst_fps": w.get("avg_fps", null) if not w.is_empty() else null,
		"likely_causes": causes,
		"cause_note": "Candidates from captured settings and row comparisons, not a profiler diagnosis." if not causes.is_empty() else ("Dry run: no FPS data and no causes." if dry_run else "No valid frame rows; no causes."),
		"json_path": json_path,
		"screenshot_folder": shots_folder,
	}

static func missing_fields(result: Dictionary) -> Array:
	var miss: Array = []
	for k in ["round", "schema_version", "mode", "run_id", "generated_at", "platform", "evidence_scope", "method", "tiers", "perf", "startup", "screenshots", "fill_budget", "summary"]:
		if not result.has(k):
			miss.append(k)
	if result.has("perf") and result.perf is Array:
		var expected_perf := TIERS.size() * MOMENTS.size()
		if result.perf.size() != expected_perf:
			miss.append("perf.size==%d" % expected_perf)
		for r in result.perf:
			for k in ["tier", "tier_label", "moment", "applicable", "real_measurement", "avg_fps", "one_percent_low_fps", "worst_frame_ms", "median_frame_ms", "raw", "gpu_counters", "active_settings", "valid"]:
				if not (r as Dictionary).has(k):
					miss.append("perf.%s.%s" % [str(r.get("tier", "?")), k])
	if result.has("startup") and result.startup is Dictionary:
		for k in ["runs", "median_process_start_to_title_ms", "median_title_to_first_playable_ms", "launch_path", "median_launch_request_to_mission_ready_ms", "median_launch_stack_spawns", "median_cloud_shell_rebuilds", "median_loader_process_waits", "median_loader_post_draw_waits", "boot_timing", "method"]:
			if not result.startup.has(k):
				miss.append("startup." + k)
		if result.startup.has("runs") and (result.startup.runs as Array).size() != 3:
			miss.append("startup.runs==3")
	if result.has("screenshots") and result.screenshots is Dictionary:
		for k in ["folder", "sizes", "screens", "shots"]:
			if not result.screenshots.has(k):
				miss.append("screenshots." + k)
		if result.screenshots.has("shots") and (result.screenshots.shots as Array).size() != 33:
			miss.append("screenshots.shots==33")
	if result.has("fill_budget") and result.fill_budget is Dictionary:
		for k in ["rows", "raw_lines", "summary_block", "failed_rows", "frames_per_row", "warmup_frames", "limit_sec"]:
			if not result.fill_budget.has(k):
				miss.append("fill_budget." + k)
	if result.has("summary") and result.summary is Dictionary:
		for k in ["worst_tier", "worst_moment", "worst_fps", "likely_causes", "json_path", "screenshot_folder"]:
			if not result.summary.has(k):
				miss.append("summary." + k)
	return miss
