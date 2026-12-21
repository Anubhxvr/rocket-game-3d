extends SceneTree
## Round 39 launch flow checks, updated for the Round 48/49 production path.
## Title BUILD ROCKET -> 2D Hangar -> Flight Check -> staged loader -> flight.
## The old 3D Hangar / Launch Sheet screens stay on disk but are never loaded by
## this production flow. Headless only.
## Run: godot --headless --path . --fixed-fps 60 --script tests/round39_launch_flow_checks.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const LoadingTraceScript = preload("res://scripts/loading_trace.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const T = preload("res://scripts/ui_tokens.gd")

var checks: int = 0
var failures: Array[String] = []
var _main: Node = null
var _report: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R39_CHECK: " + msg)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _in_view(r: Rect2, vp: Vector2) -> bool:
	return r.position.x >= -0.01 and r.position.y >= -0.01 and r.end.x <= vp.x + 0.01 and r.end.y <= vp.y + 0.01

func _wait_boot(boot, max_sec: float = 120.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not boot.boot_ok and not (boot.screen != null and boot.screen.error_active):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > max_sec:
			return false
		await process_frame
	return true

func _boot_main() -> bool:
	root.content_scale_size = Vector2i(844, 390)
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.size = Vector2i(844, 390)
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	ProgressionScript.sync_profile()
	var boot = load("res://scenes/boot.tscn").instantiate()
	root.add_child(boot)
	var finished := await _wait_boot(boot)
	check(finished and boot.boot_ok, "boot finished ok for launch flow checks")
	if not boot.boot_ok:
		return false
	_main = boot.main_node
	var menu = _main.get_node("UI/Menu")
	for i in 240:
		if bool(menu._hidden_prebuild_done):
			break
		await process_frame
	await _frames(6)
	return true

func _orbit_runner():
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Orbit Runner":
			return RocketDesignScript.from_dict(preset.to_dict())
	return RocketDesignScript.default_design()

func run() -> void:
	if not await _boot_main():
		_finish()
		return
	var menu = _main.get_node("UI/Menu")
	var gm = _main.get_node("GameManager")
	menu.show_title(true)
	await _frames(4)
	var r18 = menu._r18_title
	check(r18 != null and r18.btn_launch != null, "R18 title built")
	check(r18.rows.size() == 3, "Title has three rows (Hangar / Tech Tree / Free Flight), got %d" % r18.rows.size())
	for b in r18.rows:
		var rb := b as Button
		var hit: Rect2 = rb.get_global_rect()
		check(hit.size.y >= 43.9 and hit.size.x >= 43.9, "Title row %s is at least 44x44: %s" % [str(rb.name), str(hit.size)])
		check(_in_view(hit, Vector2(844, 390)), "Title row %s stays in view: %s" % [str(rb.name), str(hit)])
	check(r18.btn_launch.text == "BUILD ROCKET", "Title primary button says BUILD ROCKET: " + r18.btn_launch.text)
	# Legacy production screens are not built before or during the new flow.
	check(menu._agency == null, "old 3D Hangar is not loaded on title")
	check(menu._launch_sheet == null, "old Launch Sheet is not loaded on title")
	check(menu._r21_mc == null, "old Mission Control is not loaded on title")
	# Real handler: Title BUILD ROCKET -> 2D Hangar.
	r18.btn_launch.pressed.emit()
	await _frames(6)
	var h = menu._hangar_2d
	check(h != null and is_instance_valid(h) and h.visible, "BUILD ROCKET opens the 2D Hangar")
	check(menu._agency == null and menu._launch_sheet == null, "2D Hangar path never loads old 3D Hangar or Launch Sheet")
	if h == null:
		_finish()
		return
	h.load_design(_orbit_runner(), "earth")
	await _frames(2)
	check(h.btn_action != null and h.btn_action.is_visible_in_tree() and not h.btn_action.disabled, "2D Hangar main action is visible and live")
	check(h.btn_more != null and h.btn_more.is_visible_in_tree(), "More details is shown only when the Advanced drawer works")
	var spawn_before := int(gm.stack_spawn_count)
	var ev_start: int = LoadingTraceScript.events.size()
	h._on_action_pressed()
	await _frames(2)
	check(h.flight_sheet != null and h.flight_sheet.visible, "Hangar action opens the Flight Check sheet")
	check(menu._launch_screen == null and not bool(gm.is_game_active), "no loader starts before Flight Check Launch")
	if not (h.flight_sheet != null and h.flight_sheet.visible):
		_finish()
		return
	# Single amber control on the Flight Check layer.
	var ambers: Array = []
	for raw in h.find_children("*", "BaseButton", true, false):
		var b := raw as BaseButton
		if b != null and b.is_visible_in_tree():
			var box := b.get_theme_stylebox("normal") as StyleBoxFlat
			if box != null and box.bg_color.is_equal_approx(T.A_AMBER):
				ambers.append(str(b.name))
	check(ambers.size() == 1, "exactly one amber action on Flight Check: " + str(ambers))
	var t_click := Time.get_ticks_usec()
	h._on_launch_pressed()
	var active := false
	for i in 500:
		if bool(gm.is_game_active) and menu._launch_screen == null:
			active = true
			break
		await process_frame
	var wall_ms := float(Time.get_ticks_usec() - t_click) / 1000.0
	check(active, "Hangar -> Flight Check -> Launch reaches a flying frame")
	check(menu._launch_screen == null, "launch loader closes after reaching flight")
	check(not h.visible, "2D Hangar is hidden behind the flight")
	var click_ms := -1.0
	var ready_ms := -1.0
	for i in range(ev_start, LoadingTraceScript.events.size()):
		var e: Dictionary = LoadingTraceScript.events[i]
		if str(e.get("event", "")) == "launch_click" and click_ms < 0.0:
			click_ms = float(e.get("t_ms", 0.0))
		if str(e.get("event", "")) == "mission_ready" and click_ms >= 0.0 and ready_ms < 0.0:
			ready_ms = float(e.get("t_ms", 0.0))
	check(click_ms >= 0.0 and ready_ms >= click_ms, "launch trace has launch_click then mission_ready")
	_report["launch_click_to_mission_ready_ms"] = snappedf(ready_ms - click_ms, 0.001)
	_report["launch_wall_ms"] = snappedf(wall_ms, 0.001)
	_report["stack_builds"] = int(gm.stack_spawn_count) - spawn_before
	check(int(gm.stack_spawn_count) - spawn_before == 1, "one stack build on the real Launch press, got %d" % (int(gm.stack_spawn_count) - spawn_before))
	var hud = gm.hud_controller
	check(hud != null and hud.is_visible_in_tree(), "flight HUD is visible after launch")
	check(hud != null and hud.orbit_map == null and hud.map_layer == null, "flight has no production orbit map layer")
	_finish()

func _finish() -> void:
	print("REPORT_JSON=" + JSON.stringify(_report))
	if failures.is_empty():
		print("ROUND39_LAUNCH_FLOW PASS checks=%d failures=0" % checks)
	else:
		print("ROUND39_LAUNCH_FLOW FAIL checks=%d failures=%d" % [checks, failures.size()])
		for f in failures:
			print("  FAIL: " + f)
	quit(0 if failures.is_empty() else 1)
