class_name LoadingRunner
extends Node
## Round 14c shared loading state machine. Progress comes only from real job
## fractions and completed jobs. Frames are yielded for rendering; frames never
## add progress. The timeout only drives the error screen.

signal finished(ok: bool)

var screen: LoadingScreen = null
var jobs: Array = []
var timeout_sec: float = 60.0
var yield_between_jobs: bool = true
var wait_first_frame: bool = true
## Round 37: launch-only mode. Paint the opaque loader once, run every job
## without per-job frame waits, then let the menu wait for the flight frame.
var paint_once: bool = false
var process_wait_count: int = 0
var post_draw_wait_count: int = 0
var running: bool = false
var percent: float = 0.0
var current_step: String = ""
var current_index: int = -1
var error_step: String = ""
var error_detail: String = ""
var step_elapsed_ms: float = 0.0


func setup(p_screen: LoadingScreen, p_jobs: Array, p_timeout: float = 60.0, p_yield_between: bool = true, p_wait_first: bool = true, p_paint_once: bool = false) -> void:
	screen = p_screen
	jobs = p_jobs
	timeout_sec = p_timeout
	yield_between_jobs = p_yield_between
	wait_first_frame = p_wait_first
	paint_once = p_paint_once
	process_wait_count = 0
	post_draw_wait_count = 0


func start() -> void:
	if running:
		return
	running = true
	percent = 0.0
	current_index = -1
	error_step = ""
	error_detail = ""
	_run()


func _emit_done(ok: bool) -> void:
	running = false
	finished.emit(ok)


func _fail(step_label: String, detail: String, can_retry: bool = true) -> void:
	error_step = step_label
	error_detail = detail
	LoadingTrace.mark("step_error", {"step": step_label, "detail": detail})
	if screen != null and is_instance_valid(screen):
		screen.set_error(step_label, detail, can_retry)
	_emit_done(false)


func _run() -> void:
	if wait_first_frame:
		process_wait_count += 1
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if paint_once:
		# One painted loader frame before any blocking launch job.
		process_wait_count += 1
		await get_tree().process_frame
		if not is_inside_tree():
			return
		if DisplayServer.get_name() != "headless":
			post_draw_wait_count += 1
			await RenderingServer.frame_post_draw
			if not is_inside_tree():
				return
		LoadingTrace.mark("loader_paint_once", {"process_waits": process_wait_count, "post_draw_waits": post_draw_wait_count})
	var total_weight: float = 0.0
	for j in jobs:
		total_weight += maxf(0.001, float((j as Dictionary).get("weight", 1.0)))
	if total_weight <= 0.0:
		total_weight = 1.0
	var base_weight: float = 0.0
	for i in jobs.size():
		if not is_inside_tree():
			return
		var job: Dictionary = jobs[i]
		current_index = i
		var step_id := str(job.get("id", "step_%d" % i))
		var label := str(job.get("label", step_id))
		var weight: float = maxf(0.001, float(job.get("weight", 1.0)))
		current_step = label
		var base_percent: float = percent
		if screen != null and is_instance_valid(screen):
			screen.set_loading(label, percent)
		if paint_once and bool(job.get("paint_once_wait", false)):
			# Round 37: one progress-label frame before the heavy stack job.
			process_wait_count += 1
			await get_tree().process_frame
			if not is_inside_tree():
				return
		LoadingTrace.mark("step_start", {"index": i, "id": step_id, "label": label})
		var start_usec: int = Time.get_ticks_usec()
		step_elapsed_ms = 0.0
		var start_cb: Callable = job.get("start", Callable())
		if not start_cb.is_valid():
			_fail(label, "No start action for step.")
			return
		if yield_between_jobs and not paint_once:
			# Round 14e: paint the new step label before a blocking start callback.
			process_wait_count += 1
			await get_tree().process_frame
			if not is_inside_tree():
				return
			if DisplayServer.get_name() != "headless":
				post_draw_wait_count += 1
				await RenderingServer.frame_post_draw
				if not is_inside_tree():
					return
		start_cb.call()
		var poll_cb: Callable = job.get("poll", Callable())
		var done: bool = false
		var ok: bool = true
		var detail: String = ""
		var started_ms: int = Time.get_ticks_msec()
		while not done:
			var polled = poll_cb.call() if poll_cb.is_valid() else {"done": true, "fraction": 1.0}
			if not (polled is Dictionary):
				polled = {"done": true, "fraction": 1.0}
			var pd: Dictionary = polled
			var frac: float = clampf(float(pd.get("fraction", 0.0)), 0.0, 1.0)
			var candidate: float = clampf((base_weight + weight * frac) / total_weight, 0.0, 1.0)
			percent = maxf(percent, candidate)
			if screen != null and is_instance_valid(screen):
				screen.set_loading(label, percent)
			ok = bool(pd.get("ok", true))
			detail = str(pd.get("detail", ""))
			done = bool(pd.get("done", false)) or not ok
			if not done and float(Time.get_ticks_msec() - started_ms) / 1000.0 > timeout_sec:
				var can_retry: bool = bool(job.get("retryable", true))
				_fail(label, "This step took too long. " + (detail if detail != "" else "No response from the load task."), can_retry)
				return
			if done:
				break
			await get_tree().process_frame
			if not is_inside_tree():
				return
		if ok:
			# Completion is real work; lock the step contribution at full weight.
			percent = maxf(percent, clampf((base_weight + weight) / total_weight, 0.0, 1.0))
		step_elapsed_ms = float(Time.get_ticks_usec() - start_usec) / 1000.0
		if not ok:
			LoadingTrace.record_step(i, step_id, label, weight, start_usec, Time.get_ticks_usec(), percent, detail)
			_fail(label, detail if detail != "" else "The step returned an error.")
			return
		base_weight += weight
		LoadingTrace.record_step(i, step_id, label, weight, start_usec, Time.get_ticks_usec(), percent, detail)
		LoadingTrace.mark("step_done", {"index": i, "id": step_id, "label": label})
		if yield_between_jobs and not paint_once:
			process_wait_count += 1
			await get_tree().process_frame
			if not is_inside_tree():
				return
	percent = 1.0
	if screen != null and is_instance_valid(screen):
		screen.set_loading("Ready", 1.0)
	current_step = "Ready"
	LoadingTrace.mark("loading_complete", {"percent": 100})
	_emit_done(true)
