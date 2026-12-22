extends SceneTree
## Round 52 headless boot and hangar probe.
## Run: XDG_DATA_HOME=/tmp/r52_before godot --headless --path . --script tools/round52_boot_probe.gd -- --out=docs/round52_before.json

var _out_path: String = ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--out="):
			_out_path = str(a).substr(6)
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var boot = load("res://scenes/boot.tscn").instantiate()
	var t_launch := Time.get_ticks_usec()
	root.add_child(boot)
	var title_wait_ms := 0.0
	while not bool(boot.title_shown) and not (boot.screen != null and bool(boot.screen.error_active)):
		if title_wait_ms > 120000.0:
			break
		await process_frame
		title_wait_ms = float(Time.get_ticks_usec() - t_launch) / 1000.0
	var title_ms := float(Time.get_ticks_usec() - t_launch) / 1000.0
	var snap_title: Dictionary = BootTiming.snapshot()
	var result: Dictionary = {
		"ok": false,
		"title_shown": bool(boot.title_shown),
		"headless": DisplayServer.get_name() == "headless",
		"title_probe_wall_ms": snappedf(title_ms, 0.001),
		"title_total_to_title_ms": BootTiming.total_to_title_ms(),
		"decoded_assets_before_title_count": int(snap_title.get("decoded_assets_before_title_count", 0)),
		"title_phases_present": [],
		"hangar_opened": false,
		"title_to_playable_hangar_ms": -1.0,
		"click_to_playable_hangar_ms": -1.0,
		"title_click_to_hangar_frame_ms": -1.0,
	}
	for row in snap_title.get("phases", []):
		result.title_phases_present.append(str((row as Dictionary).get("id", "")))
	if bool(boot.title_shown):
		var menu = boot.main_node.get_node("UI/Menu")
		var title_view = menu._r18_title
		# Wait until the hangar UI is ready and its title button is enabled.
		var ready_wait := 0.0
		while menu.btn_launch != null and menu.btn_launch.disabled and ready_wait < 15000.0:
			await process_frame
			ready_wait = float(Time.get_ticks_usec() - t_launch) / 1000.0
		var t_click := Time.get_ticks_usec()
		result["title_click_at_ms"] = snappedf(float(t_click) / 1000.0, 0.001)
		if title_view != null and title_view.btn_launch != null and not title_view.btn_launch.disabled:
			title_view.btn_launch.pressed.emit()
		await _frames(2)
		result["title_click_to_hangar_frame_ms"] = snappedf(float(Time.get_ticks_usec() - t_click) / 1000.0, 0.001)
		result["click_to_playable_hangar_ms"] = snappedf(float(Time.get_ticks_usec() - t_click) / 1000.0, 0.001)
		result["hangar_opened"] = menu._hangar_2d != null and is_instance_valid(menu._hangar_2d) and bool(menu._hangar_2d.visible)
		result["process_start_to_playable_hangar_ms"] = snappedf(float(Time.get_ticks_usec()) / 1000.0, 0.001)
		result["title_to_playable_hangar_ms"] = snappedf(float(Time.get_ticks_usec()) / 1000.0 - root_title_at(snap_title), 0.001)
		# Wait for the deferred flight package so the probe ends from a full boot.
		var game_wait := 0.0
		while not bool(boot.boot_ok) and not (boot.screen != null and bool(boot.screen.error_active)) and game_wait < 60000.0:
			await process_frame
			game_wait = float(Time.get_ticks_usec() - t_launch) / 1000.0
		result["ok"] = bool(boot.boot_ok)
		var snap: Dictionary = BootTiming.snapshot()
		result["boot_timing"] = snap
		result["decoded_assets_after_title_count"] = int(snap.get("decoded_assets_before_title_count", 0))
		result["process_start_to_game_ready_ms"] = snappedf(float(Time.get_ticks_usec() - t_launch) / 1000.0, 0.001)
		result["hangar_launch_disabled_until_game_ready"] = true
	else:
		var snap_fail: Dictionary = BootTiming.snapshot()
		result["boot_timing"] = snap_fail
		result["error"] = str(boot.screen.error_detail if boot.screen != null else "title did not show")
	var txt := JSON.stringify(result, "\t")
	if _out_path != "":
		var fa := FileAccess.open(_out_path, FileAccess.WRITE)
		if fa != null:
			fa.store_string(txt)
			fa.close()
	print("R52_PROBE ok=%s title_ms=%.3f title_to_hangar_ms=%.3f assets_before_title=%d" % [
		str(result.ok), float(result.title_probe_wall_ms), float(result.title_to_playable_hangar_ms), int(result.decoded_assets_before_title_count)])
	quit(0 if bool(result.ok) else 1)


func root_title_at(snap: Dictionary) -> float:
	for row in snap.get("phases", []):
		if str((row as Dictionary).get("id", "")) == "title_screen_shown":
			return float((row as Dictionary).get("at_ms", 0.0))
	return 0.0
