extends SceneTree
## Round 14c checks: boot scene, opaque loading screen at both sizes, real
## progress (never from time/frames), timeout error screen, lazy Builder,
## worker ComboTable with identical bytes, staged UI launch and unchanged gates.
## Run: godot --headless --path . --fixed-fps 60 --script tests/round14c_loading_checks.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const OLD_COMBO_SHA256 := "0496168b5dc627828a4fb71f2a1d457b7dbc0688fd3bcde83aa1c40e25384adf"
const NEW_FILES := [
	"res://scripts/loading_screen.gd",
	"res://scripts/loading_runner.gd",
	"res://scripts/loading_trace.gd",
	"res://scripts/boot_controller.gd",
	"res://scenes/boot.tscn",
]
const BOOT_LABELS := [
	"Starting systems",
	"Preparing flight data",
	"Loading audio",
	"Loading models and textures",
	"Building launch site",
	"Preparing launch pad",
	"Preparing menus",
	"Compiling title view",
]

var failures: Array[String] = []
var checks_run: int = 0
var _boot: Node = null
var _main: Node = null
var _trace = null


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)
	return ok


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _reset_state() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(false)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)


func _section_source() -> bool:
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	check(main_scene == "res://scenes/boot.tscn", "project main scene is not res://scenes/boot.tscn: " + main_scene)
	var all_ok := true
	for p in NEW_FILES:
		var ok: bool = ResourceLoader.exists(p)
		check(ok, "missing Round 14c file: " + p)
		all_ok = all_ok and ok
	return all_ok


func _section_screen(screen_script) -> void:
	for sz in [Vector2(844, 390), Vector2(1280, 720)]:
		var screen = screen_script.new()
		get_root().add_child(screen)
		screen.position = Vector2.ZERO
		screen.size = sz
		screen.present()
		screen.set_loading("Loading models and textures", 0.42)
		await _frames(2)
		var label := "screen@%dx%d" % [int(sz.x), int(sz.y)]
		check(screen.visible, label + ": not visible")
		check(screen.z_index >= 100, label + ": z_index below 100")
		check(screen.mouse_filter == Control.MOUSE_FILTER_STOP, label + ": does not block legacy input")
		check(screen.title_text == "AETHER SPACE PROGRAM", label + ": game name wrong")
		check(screen.status_text == "Loading models and textures", label + ": status text wrong")
		check(screen.get_percent() == 42, label + ": percent does not match progress")
		check(screen.draw_count > 0, label + ": screen did not draw")
		check(is_equal_approx(screen.bar_rect.size.x, clampf(sz.x - 72.0, 240.0, 520.0)), label + ": bar width wrong")
		check(screen.bar_rect.position.x >= 0.0 and screen.bar_rect.end.x <= sz.x + 0.5, label + ": bar outside width")
		check(screen.bar_rect.position.y >= 0.0 and screen.bar_rect.end.y <= sz.y, label + ": bar outside height")
		check(screen.animation_center.x >= 0.0 and screen.animation_center.x <= sz.x, label + ": animation outside width")
		check(screen.animation_center.y >= 0.0 and screen.animation_center.y <= sz.y, label + ": animation outside height")
		var legacy := 0
		for nm in ["TitleScreen", "MissionControl", "ResultsScreen", "PauseMenu", "HUD", "RocketBuilder"]:
			if screen.find_child(nm, true, false) != null:
				legacy += 1
		check(legacy == 0, label + ": legacy UI is a child of the loader")
		# Error view with the exact step name and usable buttons inside the viewport.
		var got_retry := [0]
		screen.retry_requested.connect(func() -> void: got_retry[0] += 1)
		screen.set_error("Loading models and textures", "Missing resource: res://assets/example.webp", true)
		await _frames(2)
		check(screen.error_active, label + ": error view not active")
		check(screen.error_step == "Loading models and textures", label + ": error step name not exact")
		check(screen.retry_rect.size.x >= 44.0 and screen.retry_rect.size.y >= 44.0, label + ": retry button too small")
		check(screen.quit_rect.size.x >= 44.0 and screen.quit_rect.size.y >= 44.0, label + ": quit button too small")
		for r in [screen.retry_rect, screen.quit_rect]:
			var rr: Rect2 = r
			check(rr.position.x >= 0.0 and rr.position.y >= 0.0 and rr.end.x <= sz.x + 0.5 and rr.end.y <= sz.y + 0.5, label + ": error button outside viewport")
		screen.press_retry()
		check(got_retry[0] == 1, label + ": retry button did not emit")
		screen.set_error("Loading audio", "bad stream", false)
		await _frames(1)
		check(not screen.retry_visible, label + ": retry should be hidden when not retryable")
		screen.queue_free()
		await _frames(1)


func _section_runner(screen_script, runner_script) -> void:
	# Job 1 stays at fraction 0.25 over many frames. Progress must not move.
	var screen = screen_script.new()
	get_root().add_child(screen)
	screen.size = Vector2(1280, 720)
	screen.present()
	var state: Dictionary = {"release": false, "starts": 0, "poll": 0}
	var start_a := func() -> void:
		state["starts"] = int(state["starts"]) + 1
	var poll_a := func() -> Dictionary:
		state["poll"] = int(state["poll"]) + 1
		return {"done": bool(state["release"]), "fraction": 0.25, "ok": true, "detail": "waiting"}
	var start_b := func() -> void:
		pass
	var poll_b := func() -> Dictionary:
		return {"done": true, "fraction": 1.0, "ok": true, "detail": "done"}
	var jobs: Array = [
		{"id": "a", "label": "Step A", "weight": 1.0, "start": start_a, "poll": poll_a, "retryable": true},
		{"id": "b", "label": "Step B", "weight": 1.0, "start": start_b, "poll": poll_b, "retryable": true},
	]
	var runner = runner_script.new()
	get_root().add_child(runner)
	runner.setup(screen, jobs, 5.0, false, false)
	var result: Array = [-1]
	runner.finished.connect(func(ok: bool) -> void: result[0] = 1 if ok else 0)
	runner.start()
	await _frames(5)
	check(int(state["starts"]) == 1, "runner: step did not start")
	check(screen.status_text == "Step A", "runner: status does not name current step")
	check(is_equal_approx(runner.percent, 0.125), "runner: percent not from real fraction: " + str(runner.percent))
	check(screen.get_percent() == 13, "runner: screen percent not 13")
	var held_percent: float = runner.percent
	await _frames(12)
	check(is_equal_approx(runner.percent, held_percent), "runner: percent moved without work")
	check(state["starts"] == 1 and result[0] == -1, "runner: step completed without real work")
	state["release"] = true
	await _frames(4)
	check(result[0] == 1, "runner: did not finish ok")
	check(is_equal_approx(runner.percent, 1.0), "runner: final percent not 1")
	check(screen.get_percent() == 100, "runner: final screen percent not 100")
	check(screen.status_text == "Ready", "runner: final status not Ready")
	screen.queue_free()
	runner.queue_free()
	await _frames(1)

	# Timeout: no progress change, exact step name on the error screen.
	var screen2 = screen_script.new()
	get_root().add_child(screen2)
	screen2.size = Vector2(844, 390)
	screen2.present()
	var poll_hang := func() -> Dictionary:
		return {"done": false, "fraction": 0.1, "ok": true, "detail": "no response"}
	var jobs2: Array = [
		{"id": "hang", "label": "Compiling title view", "weight": 1.0, "start": start_b, "poll": poll_hang, "retryable": true},
	]
	var runner2 = runner_script.new()
	get_root().add_child(runner2)
	runner2.setup(screen2, jobs2, -0.001, false, false)
	var result2: Array = [-1]
	runner2.finished.connect(func(ok: bool) -> void: result2[0] = 1 if ok else 0)
	runner2.start()
	await _frames(3)
	check(result2[0] == 0, "runner: hang did not fail")
	check(screen2.error_active, "runner: hang did not show error view")
	check(screen2.error_step == "Compiling title view", "runner: error view missing exact step name")
	check(is_equal_approx(runner2.percent, 0.1), "runner: timeout changed progress")
	check(screen2.retry_visible, "runner: error view retry missing")
	screen2.queue_free()
	runner2.queue_free()
	await _frames(1)

	# Failed job result shows its detail, not a fake success.
	var screen3 = screen_script.new()
	get_root().add_child(screen3)
	screen3.size = Vector2(1280, 720)
	screen3.present()
	var poll_fail := func() -> Dictionary:
		return {"done": true, "fraction": 0.4, "ok": false, "detail": "Failed to load: res://missing.scn"}
	var jobs3: Array = [
		{"id": "load", "label": "Loading models and textures", "weight": 2.0, "start": start_b, "poll": poll_fail, "retryable": true},
	]
	var runner3 = runner_script.new()
	get_root().add_child(runner3)
	runner3.setup(screen3, jobs3, 5.0, false, false)
	var result3: Array = [-1]
	runner3.finished.connect(func(ok: bool) -> void: result3[0] = 1 if ok else 0)
	runner3.start()
	await _frames(3)
	check(result3[0] == 0, "runner: failed job did not fail")
	check(screen3.error_active and screen3.error_step == "Loading models and textures", "runner: failed job step missing")
	check(screen3.error_detail.contains("res://missing.scn"), "runner: failed job detail missing")
	screen3.queue_free()
	runner3.queue_free()
	await _frames(1)


func _wait_boot(boot, max_sec: float = 120.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not boot.boot_ok and not (boot.screen != null and boot.screen.error_active):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > max_sec:
			return false
		await process_frame
	return true


func _combo_hash(combo) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(combo.get_float_rows().to_byte_array())
	ctx.update(combo.get_int_rows().to_byte_array())
	return ctx.finish().hex_encode()


func _section_boot() -> void:
	_reset_state()
	var combo = load("res://scripts/combo_table.gd")
	combo.reset_for_tests()
	combo.invalidate_cache_for_tests()
	var boot_scene = load("res://scenes/boot.tscn")
	check(boot_scene != null, "boot.tscn did not load")
	if boot_scene == null:
		return
	_boot = boot_scene.instantiate()
	_boot.auto_start = false
	_boot.trace_path = "user://round14c_loading_checks_trace.json"
	get_root().add_child(_boot)
	await _frames(1)
	var jobs: Array = _boot._build_jobs()
	var ids: Array = []
	for j in jobs:
		ids.append(str((j as Dictionary).get("id", "")))
	check(ids.size() == 8, "boot job count wrong: " + str(ids))
	var labels: Array = []
	for j in jobs:
		labels.append(str((j as Dictionary).get("label", "")))
	check(labels == BOOT_LABELS, "boot step labels/order wrong: " + str(labels))
	check(ids.find("flight_data") < ids.find("launch_site") and ids.find("flight_data") < ids.find("menus"), "combo worker must finish before main/menu starts")
	_boot._start_boot()
	var finished := await _wait_boot(_boot)
	check(finished, "boot did not finish within time")
	check(_boot.boot_ok, "boot reported failure: " + str(_boot.screen.error_step))
	if not _boot.boot_ok:
		return
	_main = _boot.main_node
	var snap: Dictionary = _trace.snapshot()
	var step_ids: Array = []
	var last_pct: float = -1.0
	var monotonic := true
	for s in snap.get("steps", []):
		step_ids.append(str((s as Dictionary).get("id", "")))
		var pct: float = float((s as Dictionary).get("percent", 0.0))
		if pct < last_pct - 0.001:
			monotonic = false
		last_pct = pct
	check(step_ids == ["systems", "flight_data", "audio", "assets", "launch_site", "launch_pad", "menus", "title_view"], "boot trace step order wrong: " + str(step_ids))
	check(monotonic, "boot progress went backward")
	check(is_equal_approx(last_pct, 1.0), "boot did not record 100%")
	var event_names: Array = []
	for e in snap.get("events", []):
		event_names.append(str((e as Dictionary).get("event", "")))
	check(event_names.has("loader_first_frame"), "trace missing loader_first_frame")
	check(event_names.has("loading_complete"), "trace missing loading_complete")
	check(event_names.has("title_visible"), "trace missing title_visible")
	check(event_names.find("step_done") >= 0, "trace missing step_done")
	check(_boot.screen != null and not _boot.screen.visible, "loading screen still visible after boot")
	check(FileAccess.file_exists(ProjectSettings.globalize_path("user://round14c_loading_checks_trace.json")), "boot trace JSON was not written")
	var menu = _main.get_node("UI/Menu")
	var gm = _main.get_node("GameManager")
	var title = menu.get_node("TitleScene")
	check(title._viewport != null, "title view was not built")
	check(title._cloud_shell_mat != null, "High title cloud shell missing")
	check(menu._builder == null, "hidden Builder was created at boot")
	var combo_built: bool = bool(combo.is_loaded())
	check(combo_built, "combo table not loaded after boot")
	check(_combo_hash(combo) == OLD_COMBO_SHA256, "ComboTable bytes differ from old build")
	var trace_meta: Dictionary = snap.get("meta", {})
	check(str(trace_meta.get("combo_source", "")) == "built", "cold test combo source not built: " + str(trace_meta.get("combo_source", "")))
	check(float(trace_meta.get("combo_job_ms", 0.0)) >= 0.0, "combo job timing missing")
	# Builder opens lazily and works after the worker result exists.
	menu._open_builder("title")
	await _frames(2)
	check(menu._builder != null and menu._builder.visible, "Builder did not open lazily on demand")
	if menu._builder != null:
		menu._builder.close_builder()
		await _frames(2)
	menu.show_title(true)
	await _frames(2)

	# Trial gate unchanged: a locked mission must not create the launch loader.
	_reset_state()
	gm.select_mission("earth_express")
	await _frames(2)
	menu._on_launch_pressed()
	await _frames(2)
	var sheet_trial = menu.get("_launch_sheet")
	check(sheet_trial != null and is_instance_valid(sheet_trial) and sheet_trial.visible, "blocked launch opens the Launch Sheet with the reason")
	if sheet_trial != null:
		sheet_trial.btn_launch.pressed.emit()
	await _frames(2)
	check(menu._launch_screen == null, "blocked launch opened the loading screen")
	check(not gm.is_game_active, "blocked launch started the mission")
	check(menu.is_blocked_beat_active(), "blocked launch did not keep the existing blocked beat")
	check(sheet_trial != null and sheet_trial.visible and str(sheet_trial.measure_rects().get("status_text", "")) == "CANNOT LAUNCH YET", "blocked launch keeps the sheet open with CANNOT LAUNCH YET")
	menu._close_launch_sheet()
	await _frames(1)
	# Staged UI launch passes the same checks and then loads with real steps.
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	ProgressionScript.sync_profile()
	gm.select_mission("earth_coastal_01")
	gm.set_rocket_design(RocketDesignScript.default_design())
	menu.clear_launch_blocked()
	await _frames(3)
	check(gm.can_launch_selected(), "valid Earth default is still blocked: " + str(gm.get_launch_block_reason()))
	menu.show_title(true)
	await _frames(2)
	menu._on_launch_pressed()
	await _frames(1)
	var sheet_go = menu.get("_launch_sheet")
	check(sheet_go != null and is_instance_valid(sheet_go) and sheet_go.visible, "launch opens the Launch Sheet")
	if sheet_go != null:
		sheet_go.btn_launch.pressed.emit()
	check(menu._launch_screen != null, "staged launch did not show loading screen")
	check(not gm.is_game_active, "staged launch became active before loader work")
	var t0 := Time.get_ticks_msec()
	while not gm.is_game_active or menu._launch_screen != null:
		if Time.get_ticks_msec() - t0 > 10000:
			break
		await process_frame
	check(gm.is_game_active, "staged launch did not reach active flight")
	check(menu._launch_screen == null, "staged launch loader did not close")
	await _frames(3)
	var launch_events: Array = []
	for e in _trace.events:
		launch_events.append(str((e as Dictionary).get("event", "")))
	check(launch_events.has("launch_click"), "launch trace missing launch_click")
	check(launch_events.has("mission_ready"), "launch trace missing mission_ready")
	check(launch_events.has("flight_first_frame"), "launch trace missing flight_first_frame")
	check(launch_events.find("launch_click") < launch_events.find("mission_ready"), "mission ready before launch click")
	check(launch_events.find("mission_ready") <= launch_events.find("flight_first_frame"), "flight frame before mission ready")
	# Synchronous API stays synchronous.
	gm.return_to_menu()
	await _frames(3)
	var sync_started: bool = gm.start_mission()
	check(sync_started and gm.is_game_active, "synchronous start_mission() changed behavior")
	gm.return_to_menu()
	await _frames(2)


func run() -> void:
	var files_ok := _section_source()
	if not files_ok:
		print("ROUND14C_LOADING checks=%d failures=%d" % [checks_run, failures.size()])
		print("ROUND14C_LOADING FAIL")
		for f in failures.slice(0, 40):
			print("  FAIL: " + str(f))
		quit(1)
		return
	var screen_script = load("res://scripts/loading_screen.gd")
	var runner_script = load("res://scripts/loading_runner.gd")
	_trace = load("res://scripts/loading_trace.gd")
	await _section_screen(screen_script)
	await _section_runner(screen_script, runner_script)
	await _section_boot()
	if _boot != null and is_instance_valid(_boot):
		if _boot.main_node != null and is_instance_valid(_boot.main_node):
			_boot.main_node.queue_free()
		_boot.queue_free()
	await _frames(2)
	print("ROUND14C_LOADING checks=%d failures=%d" % [checks_run, failures.size()])
	if failures.is_empty():
		print("ROUND14C_LOADING PASS")
	else:
		print("ROUND14C_LOADING FAIL")
		for f in failures.slice(0, 80):
			print("  FAIL: " + str(f))
	quit(0 if failures.is_empty() else 1)
