extends SceneTree
## Round 14c cloud timing tool. Run once with a fresh user profile (cold cache)
## and once with the same profile (warm cache):
##   XDG_DATA_HOME=/tmp/r14c_cold godot --headless --path . --fixed-fps 60 --script tools/measure_round14c_loading.gd
## Output JSON path: AETHER_MEASURE_OUT (default /tmp/r14c_measure.json).
## Headless measures CPU/file work only. GPU/Metal time is not measured.

const EntitlementsScript = preload("res://scripts/entitlements.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")

var _boot: Node = null


func _initialize() -> void:
	call_deferred("run")


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _event_time(snap: Dictionary, name: String) -> float:
	for e in snap.get("events", []):
		if str((e as Dictionary).get("event", "")) == name:
			return float((e as Dictionary).get("t_ms", 0.0))
	return -1.0


func run() -> void:
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.dev_unlock_all_nodes()
	var pre_data: Dictionary = SaveStoreScript.get_data()
	pre_data["selected_mission_id"] = "earth_coastal_01"
	pre_data["selected_rocket_name"] = "Coastal Standard"
	SaveStoreScript.save_data(pre_data)
	# Clearing static state gives a true cold build even inside the editor binary;
	# a fresh XDG_DATA_HOME still controls the disk cache.
	var combo = load("res://scripts/combo_table.gd")
	if OS.get_environment("AETHER_MEASURE_FORCE_COLD") == "1":
		combo.reset_for_tests()
		combo.invalidate_cache_for_tests()
	var boot_scene = load("res://scenes/boot.tscn")
	_boot = boot_scene.instantiate()
	_boot.auto_start = false
	_boot.trace_path = "user://loading_measure_trace.json"
	get_root().add_child(_boot)
	await _frames(1)
	_boot._start_boot()
	var t0 := Time.get_ticks_msec()
	while not _boot.boot_ok and not (_boot.screen != null and _boot.screen.error_active):
		if Time.get_ticks_msec() - t0 > 120000:
			break
		await process_frame
	var boot_snap: Dictionary = LoadingTrace.snapshot()
	var out: Dictionary = {
		"mode": "cold" if str(boot_snap.get("meta", {}).get("combo_source", "")) == "built" else "warm",
		"boot_ok": bool(_boot.boot_ok),
		"headless": DisplayServer.get_name() == "headless",
		"boot_events": boot_snap.get("events", []),
		"boot_steps": boot_snap.get("steps", []),
		"meta": boot_snap.get("meta", {}),
		"timings_ms": {
			"boot_start": _event_time(boot_snap, "boot_start"),
			"loader_first_frame": _event_time(boot_snap, "loader_first_frame"),
			"title_visible": _event_time(boot_snap, "title_visible"),
			"loading_complete": _event_time(boot_snap, "loading_complete"),
		},
	}
	if _boot.boot_ok:
		var main: Node = _boot.main_node
		var menu = main.get_node("UI/Menu")
		var gm = main.get_node("GameManager")
		menu._on_launch_pressed()
		await _frames(1)
		var _sheet = menu.get("_launch_sheet")
		if _sheet != null and is_instance_valid(_sheet) and bool(_sheet.visible):
			LoadingTrace.mark("launch_click")
			_sheet.btn_launch.pressed.emit()
		var t1 := Time.get_ticks_msec()
		while (not gm.is_game_active or menu._launch_screen != null) and Time.get_ticks_msec() - t1 < 30000:
			await process_frame
		await _frames(2)
		var launch_snap: Dictionary = LoadingTrace.snapshot()
		out["launch_ok"] = bool(gm.is_game_active)
		out["launch_events"] = launch_snap.get("events", [])
		out["timings_ms"]["launch_click"] = _event_time(launch_snap, "launch_click")
		out["timings_ms"]["mission_ready"] = _event_time(launch_snap, "mission_ready")
		out["timings_ms"]["flight_first_frame"] = _event_time(launch_snap, "flight_first_frame")
		out["launch_delta_ms"] = {
			"click_to_mission_ready": _event_time(launch_snap, "mission_ready") - _event_time(launch_snap, "launch_click"),
			"click_to_first_flight_frame": _event_time(launch_snap, "flight_first_frame") - _event_time(launch_snap, "launch_click"),
			"title_to_click": _event_time(launch_snap, "launch_click") - _event_time(boot_snap, "title_visible"),
		}
	var dst := OS.get_environment("AETHER_MEASURE_OUT")
	if dst == "":
		dst = "/tmp/r14c_measure.json"
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
	print("ROUND14C_MEASURE mode=%s boot_ok=%s boot_ms=%.2f loader_first_ms=%.2f title_ms=%.2f launch_ms=%.2f" % [
		str(out["mode"]), str(out["boot_ok"]),
		float(out["timings_ms"].get("title_visible", 0.0)),
		float(out["timings_ms"].get("loader_first_frame", 0.0)),
		float(out["timings_ms"].get("title_visible", 0.0)),
		float(out.get("launch_delta_ms", {}).get("click_to_first_flight_frame", 0.0)),
	])
	var final_ok: bool = bool(out.get("boot_ok", false))
	if _boot.main_node != null and is_instance_valid(_boot.main_node):
		_boot.main_node.queue_free()
	_boot.queue_free()
	await _frames(2)
	quit(0 if final_ok else 1)
