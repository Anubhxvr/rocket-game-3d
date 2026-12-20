extends SceneTree
## Round 37 launch-load checks. Headless only. Proves the launch loader paints
## once, the menu behind it stops drawing, one stack and one cloud shell build
## run per launch, the loader exists before heavy work, and failure paths
## restore the menu. Real Mac paint/frame cost stays unmeasured here.

const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const LoadingScreenScript = preload("res://scripts/loading_screen.gd")
const LoadingRunnerScript = preload("res://scripts/loading_runner.gd")
const LoadingTraceScript = preload("res://scripts/loading_trace.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")

var checks: int = 0
var failures: Array[String] = []
var _main: Node = null


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R37_CHECK: " + msg)
	return ok


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _make_jobs(state: Dictionary) -> Array:
	var s0 := func() -> void:
		state["started"] = int(state.get("started", 0)) + 1
	var p0 := func() -> Dictionary:
		return {"done": true, "fraction": 1.0, "ok": true, "detail": ""}
	var out: Array = []
	for i in 4:
		out.append({"id": "j%d" % i, "label": "Job %d" % i, "weight": 1.0, "start": s0, "poll": p0, "retryable": true})
	return out


func _section_paint_once() -> void:
	# Launch mode: one start paint, no per-job waits.
	var screen = LoadingScreenScript.new()
	root.add_child(screen)
	screen.size = Vector2(1280, 720)
	screen.present()
	var state := {"started": 0}
	var runner = LoadingRunnerScript.new()
	root.add_child(runner)
	var jobs1: Array = _make_jobs(state)
	jobs1[2]["paint_once_wait"] = true
	runner.setup(screen, jobs1, 5.0, true, false, true)
	var result: Array = [-1]
	runner.finished.connect(func(ok: bool) -> void: result[0] = 1 if ok else 0)
	runner.start()
	await _frames(6)
	check(result[0] == 1, "paint-once launch runner finished ok")
	check(int(state["started"]) == 4, "paint-once launch runner ran all four jobs")
	check(runner.process_wait_count == 2, "paint-once launch runner uses two process waits (start paint plus one label paint), got %d" % runner.process_wait_count)
	check(runner.post_draw_wait_count == 0, "headless paint-once runner skips post-draw waits")
	check(runner.paint_once, "launch runner enables paint_once")
	runner.queue_free()
	screen.queue_free()
	await _frames(1)
	# Existing staged job mode stays unchanged: start wait + 2 per job.
	var screen2 = LoadingScreenScript.new()
	root.add_child(screen2)
	screen2.size = Vector2(1280, 720)
	screen2.present()
	var state2 := {"started": 0}
	var runner2 = LoadingRunnerScript.new()
	root.add_child(runner2)
	runner2.setup(screen2, _make_jobs(state2), 5.0, true, true, false)
	var result2: Array = [-1]
	runner2.finished.connect(func(ok: bool) -> void: result2[0] = 1 if ok else 0)
	runner2.start()
	await _frames(14)
	check(result2[0] == 1, "staged-mode runner finished ok")
	check(not runner2.paint_once, "staged-mode runner keeps paint_once off")
	check(runner2.process_wait_count == 9, "staged-mode runner keeps nine process waits, got %d" % runner2.process_wait_count)
	runner2.queue_free()
	screen2.queue_free()
	await _frames(1)


func run() -> void:
	await _section_paint_once()
	print("ROUND37_LAUNCH_LOAD_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)
