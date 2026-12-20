extends SceneTree
## Round 40 headless frame-work probe (read-only). Same probe runs on base and final.
## Reports hangar frame work, launch path wall/trace ms and first 300 flight frames.
## Run: R40_OUT=docs/round40_after_perf.json XDG_DATA_HOME=/tmp/r40p \
##      godot --headless --fixed-fps 60 --path . --script tools/round40_perf_probe.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const LoadingTraceScript = preload("res://scripts/loading_trace.gd")

var _main: Node = null
var _out: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _frame_work(frames: int) -> Dictionary:
	var samples: Array = []
	for i in frames:
		var t0 := Time.get_ticks_usec()
		await process_frame
		samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	samples.sort()
	var n := samples.size()
	var total := 0.0
	for v in samples:
		total += v
	return {
		"frames": n,
		"mean_ms": snappedf(total / float(n), 0.0001),
		"median_ms": snappedf(float(samples[n / 2]), 0.0001),
		"p95_ms": snappedf(float(samples[int(float(n) * 0.95)]), 0.0001),
	}

func _wait_boot(boot) -> bool:
	var t0 := Time.get_ticks_msec()
	while not boot.boot_ok and not (boot.screen != null and boot.screen.error_active):
		if Time.get_ticks_msec() - t0 > 120000:
			return false
		await process_frame
	return bool(boot.boot_ok)

func _wait_flight(menu, gm, max_frames: int = 240) -> bool:
	for i in max_frames:
		if bool(gm.is_game_active) and menu.get("_launch_screen") == null:
			await _frames(2)
			return true
		await process_frame
	return false

func run() -> void:
	root.content_scale_size = Vector2i(844, 390)
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.size = Vector2i(844, 390)
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	ProgressionScript.sync_profile()
	var boot = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	var ok := await _wait_boot(boot)
	_out["boot_ok"] = ok
	if not ok:
		_finish(1)
		return
	_main = boot.main_node
	var menu = _main.get_node("UI/Menu")
	var gm = _main.get_node("GameManager")
	for i in 240:
		if bool(menu._hidden_prebuild_done):
			break
		await process_frame
	await _frames(6)

	# 1. Hangar: real Title BUILD ROCKET -> Hangar, then 200 uncapped frames.
	var title = menu._r18_title
	title.btn_launch.pressed.emit()
	await _frames(4)
	var agency = menu._agency
	if agency != null and agency.get("entry_tween") != null:
		await _frames(2)
		if agency.has_method("skip_transition"):
			agency.skip_transition()
	await _frames(2)
	_out["hangar_visible"] = agency != null and is_instance_valid(agency) and agency.visible
	_out["hangar_frame_work"] = await _frame_work(200)

	# 2. Launch path: Hangar LAUNCH -> Launch Sheet -> LAUNCH ROCKET -> flight.
	var sheet = menu.get("_launch_sheet")
	if (sheet == null or not bool(sheet.visible)) and agency != null and agency.has_method("launch_button"):
		var lb = agency.launch_button()
		if lb != null:
			lb.pressed.emit()
			await _frames(3)
	sheet = menu.get("_launch_sheet")
	_out["sheet_visible"] = sheet != null and is_instance_valid(sheet) and bool(sheet.visible)
	if sheet != null and sheet.btn_launch != null:
		var ev0 := LoadingTraceScript.events.size()
		var spawn0 := int(gm.stack_spawn_count)
		var t0 := Time.get_ticks_usec()
		sheet.btn_launch.pressed.emit()
		var active := await _wait_flight(menu, gm)
		var wall_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		var click_ms := -1.0
		var ready_ms := -1.0
		for i in range(ev0, LoadingTraceScript.events.size()):
			var e: Dictionary = LoadingTraceScript.events[i]
			if str(e.get("event", "")) == "launch_click" and click_ms < 0.0:
				click_ms = float(e.get("t_ms", 0.0))
			if str(e.get("event", "")) == "mission_ready" and click_ms >= 0.0 and ready_ms < 0.0:
				ready_ms = float(e.get("t_ms", 0.0))
		_out["launch_active"] = active
		_out["launch_path"] = {
			"wall_ms": snappedf(wall_ms, 0.001),
			"launch_click_to_mission_ready_ms": snappedf(ready_ms - click_ms, 0.001),
			"stack_builds": int(gm.stack_spawn_count) - spawn0,
		}
		# 3. First 300 flight frames (countdown/ascent start). No rebuild per frame.
		var stack_before = gm.current_stack
		var id_before := int(stack_before.get_instance_id()) if stack_before != null and is_instance_valid(stack_before) else 0
		var spawn_f0 := int(gm.stack_spawn_count)
		var swap_f0 = int(gm.get("live_swap_count")) if gm.get("live_swap_count") != null else -1
		var fw: Dictionary = await _frame_work(300)
		var stack_after = gm.current_stack
		var id_after := int(stack_after.get_instance_id()) if stack_after != null and is_instance_valid(stack_after) else 0
		var swap_f1 = int(gm.get("live_swap_count")) if gm.get("live_swap_count") != null else -1
		fw["stack_builds_during_flight"] = int(gm.stack_spawn_count) - spawn_f0
		fw["swaps_during_flight"] = swap_f1 - swap_f0 if swap_f0 >= 0 and swap_f1 >= 0 else -1
		fw["same_vehicle_object"] = id_after != 0 and id_before == id_after
		_out["flight_first_300_frames"] = fw
		if gm.has_method("live_vehicle_info"):
			_out["live_flight_info"] = gm.live_vehicle_info()
	_finish(0)

func _finish(code: int) -> void:
	_out["godot"] = str(Engine.get_version_info().get("string", ""))
	var path := OS.get_environment("R40_OUT")
	if path == "":
		path = "user://round40_perf_probe.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_out, "\t"))
		f.close()
	print("R40_PERF_JSON=" + JSON.stringify(_out))
	quit(code)
