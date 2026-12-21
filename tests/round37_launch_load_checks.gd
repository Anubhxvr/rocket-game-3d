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
const CloudSystemScript = preload("res://scripts/cloud_system.gd")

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



func _wait_boot(boot, max_sec: float = 120.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not boot.boot_ok and not (boot.screen != null and boot.screen.error_active):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > max_sec:
			return false
		await process_frame
	return true

func _boot_main() -> bool:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	ProgressionScript.sync_profile()
	var boot = load("res://scenes/boot.tscn").instantiate()
	boot.trace_path = "user://round37_launch_load_checks_trace.json"
	root.add_child(boot)
	var finished := await _wait_boot(boot)
	check(finished and boot.boot_ok, "boot finished ok for launch-load checks")
	if not boot.boot_ok:
		return false
	_main = boot.main_node
	_main.set_meta("round37_boot", boot)
	var menu = _main.get_node("UI/Menu")
	var deferred_done := false
	for i in 180:
		if bool(menu._hidden_prebuild_done):
			deferred_done = true
			break
		await process_frame
	check(deferred_done, "deferred hidden-screen prebuild finished after title_visible")
	check(menu._mission_control != null and menu._campaign_view != null, "deferred prebuild built Mission Control and Campaign")
	check(menu._r22_campaign != null and menu._r18_title != null, "deferred prebuild built R22 campaign and R18 title pieces")
	check(menu._r21_mc == null, "old R21 Mission Control stays lazy on the production title path")
	var names: Array = []
	for e in LoadingTraceScript.events:
		names.append(str((e as Dictionary).get("event", "")))
	var begin_i := names.find("deferred_hidden_begin")
	var done_i := names.find("deferred_hidden_done")
	var title_i := names.find("title_visible")
	check(begin_i > title_i and done_i > begin_i, "deferred prebuild trace runs after title_visible")
	return true

func _main_nodes() -> Array:
	var menu = _main.get_node("UI/Menu")
	var gm = _main.get_node("GameManager")
	return [menu, gm]

func _prep_campaign_launch(fresh: bool = false) -> void:
	var pair := _main_nodes()
	var menu = pair[0]
	var gm = pair[1]
	if bool(gm.is_game_active):
		gm.return_to_menu()
		await _frames(4)
	EntitlementsScript.set_dev_full_game_unlocked(true)
	if fresh:
		SaveStoreScript.reset()
		SaveStoreScript.dev_unlock_all_nodes()
		ProgressionScript.sync_profile()
	if str(gm.get_selected_mission_id()) != "earth_coastal_01":
		gm.select_mission("earth_coastal_01")
	var default_design = load("res://scripts/rocket_design.gd").default_design()
	if str(gm.get_rocket_design().design_name) != str(default_design.design_name):
		gm.set_rocket_design(default_design)
	menu.clear_launch_blocked()
	menu.show_title(true)
	await _frames(3)
	menu._on_campaign_title_pressed()
	await _frames(8)
	var r22 = menu.get("_r22_campaign")
	if r22 != null and r22.get("rows") != null and (r22.rows as Array).size() > 0:
		r22.rows[0].pressed.emit()
		await _frames(2)

func _fail_job() -> Dictionary:
	var start_cb := func() -> void: pass
	var poll_cb := func() -> Dictionary:
		return {"done": true, "fraction": 0.2, "ok": false, "detail": "simulated launch failure"}
	return {"id": "launch_fail", "label": "Preparing launch", "weight": 1.0, "start": start_cb, "poll": poll_cb, "retryable": true}

func _hang_job() -> Dictionary:
	var start_cb := func() -> void: pass
	var poll_cb := func() -> Dictionary:
		return {"done": false, "fraction": 0.2, "ok": true, "detail": "no response"}
	return {"id": "launch_hang", "label": "Preparing launch", "weight": 1.0, "start": start_cb, "poll": poll_cb, "retryable": true}

func _sheet_launch(menu) -> bool:
	var sheet = menu.get("_launch_sheet")
	if sheet == null or not is_instance_valid(sheet) or not bool(sheet.visible) or sheet.btn_launch == null:
		return false
	sheet.btn_launch.pressed.emit()
	return true

func _wait_launch_done(menu, gm, max_frames: int = 120) -> bool:
	for i in max_frames:
		if bool(gm.is_game_active) and menu.get("_launch_screen") == null:
			await _frames(2)
			return true
		await process_frame
	return false

func _section_hidden_and_restore() -> void:
	await _prep_campaign_launch(true)
	var pair := _main_nodes()
	var menu = pair[0]
	var gm = pair[1]
	var title = menu.get_node("TitleScene")
	var world = _main.get_node_or_null("World") as Node3D
	var r22 = menu.get("_r22_campaign")
	check(r22 != null and r22.btn_primary != null, "campaign screen ready before FLY")
	if r22 == null or r22.btn_primary == null:
		return
	# 1. Loader appears above hidden title, campaign and world.
	var refresh_before := int(menu.refresh_all_count)
	r22.btn_primary.pressed.emit()
	await _frames(1)
	var sheet = menu.get("_launch_sheet")
	check(int(menu.refresh_all_count) == refresh_before, "valid Campaign FLY skips the full menu refresh")
	check(sheet != null and is_instance_valid(sheet) and bool(sheet.visible), "Round 39: Campaign FLY opens the Launch Sheet")
	check(sheet != null and str(sheet.selected_planet) == "earth" and str(sheet.selected_mission()) == "earth_coastal_01", "Round 39: Launch Sheet opens with the Campaign world selected")
	check(menu._launch_screen == null, "Campaign FLY opens no loader before the sheet Launch button")
	_sheet_launch(menu)
	check(str(gm.get_selected_mission_id()) == "earth_coastal_01", "valid Campaign FLY selects the mission before the loader")
	var scr = menu.get("_launch_screen")
	var runner = menu.get("_launch_runner")
	check(scr != null and is_instance_valid(scr) and scr.visible, "launch loader exists and is visible at Launch press")
	check(scr != null and scr.z_index == 1000, "launch loader stays on top of the menu")
	check(not bool(menu.get_node("TitleScreen").visible), "title screen hidden as soon as loader exists")
	check(menu.get("_campaign_view") != null and not menu._campaign_view.visible, "campaign hidden as soon as loader exists")
	check(menu.get("_mission_control") != null and not menu._mission_control.visible, "hidden Mission Control stays hidden")
	check(world != null and not world.visible, "3D world hidden behind the opaque loader")
	await _frames(1)
	check(title != null and title._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "title viewport stops rendering behind loader")
	# 2. Failed launch: one restore, error loader remains above restored menu.
	var fail_before := int(menu._launch_restore_calls.get("failed_launch", 0))
	if runner != null:
		runner.jobs = [_fail_job(), _fail_job(), _fail_job(), _fail_job()]
		runner.timeout_sec = 30.0
	await _frames(6)
	check(int(menu._launch_restore_calls.get("failed_launch", 0)) == fail_before + 1, "failed launch runs the single restore path once")
	check(scr != null and is_instance_valid(scr) and scr.visible and scr.error_active, "failed launch keeps the error loader above the menu")
	check(bool(menu.get_node("TitleScreen").visible) == false and menu.get("_campaign_view") != null and menu._campaign_view.visible, "failed launch restores the campaign menu")
	check(menu._campaign_open and menu._mission_control != null and menu._mission_control.visible, "failed launch restores hidden Mission Control state")
	check(world != null and world.visible, "failed launch restores the 3D world")
	check(title._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "failed launch restores the title viewport")
	# Cleanup through the single restore path.
	menu._restore_menu_after_launch(true, true, "test_cleanup")
	await _frames(2)

	# 3. Timeout uses the same one restore path and keeps the error loader.
	await _prep_campaign_launch()
	menu = _main_nodes()[0]
	r22 = menu.get("_r22_campaign")
	r22.btn_primary.pressed.emit()
	await _frames(1)
	_sheet_launch(menu)
	runner = menu.get("_launch_runner")
	var timeout_before := int(menu._launch_restore_calls.get("launch_timeout", 0))
	if runner != null:
		runner.jobs = [_hang_job(), _hang_job(), _hang_job(), _hang_job()]
		runner.timeout_sec = -0.001
	await _frames(8)
	check(int(menu._launch_restore_calls.get("launch_timeout", 0)) == timeout_before + 1, "timeout runs the single restore path once")
	check(menu.get("_launch_screen") != null and is_instance_valid(menu._launch_screen) and menu._launch_screen.visible and menu._launch_screen.error_active, "timeout keeps the error loader above the menu")
	check(menu._launch_screen.error_detail.contains("took too long"), "timeout error detail is real")
	check(world.visible and menu._campaign_view.visible and title._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "timeout restores world, campaign and title viewport")
	menu._restore_menu_after_launch(true, true, "test_cleanup")
	await _frames(2)

	# 4. Retry restores, relaunches from Campaign, then return-to-menu restores title.
	await _prep_campaign_launch()
	menu = _main_nodes()[0]
	gm = _main_nodes()[1]
	r22 = menu.get("_r22_campaign")
	r22.btn_primary.pressed.emit()
	await _frames(1)
	_sheet_launch(menu)
	runner = menu.get("_launch_runner")
	if runner != null:
		runner.jobs = [_fail_job(), _fail_job(), _fail_job(), _fail_job()]
		runner.timeout_sec = 30.0
	var retry_before := int(menu._launch_restore_calls.get("retry", 0))
	var return_before := int(menu._launch_restore_calls.get("return_to_menu", 0))
	var clicks_before: int = LoadingTraceScript.events.filter(func(e): return str((e as Dictionary).get("event", "")) == "launch_click").size()
	await _frames(6)
	check(menu._launch_screen != null and menu._launch_screen.error_active, "retry setup reached the error loader")
	menu._launch_screen.press_retry()
	await _frames(1)
	var active := await _wait_launch_done(menu, gm)
	check(active, "retry relaunched and reached active flight")
	var spawn_idx := -1
	var spawn_visible := false
	var world_idx := -1
	var world_visible := false
	var names_retry: Array = []
	for e in LoadingTraceScript.events:
		var ed: Dictionary = e
		names_retry.append(str(ed.get("event", "")))
		if str(ed.get("event", "")) == "loader_before_stack_spawn":
			spawn_idx = names_retry.size() - 1
			spawn_visible = bool((ed.get("data", {}) as Dictionary).get("loader_visible", false))
		if str(ed.get("event", "")) == "loader_before_world_prepare":
			world_idx = names_retry.size() - 1
			world_visible = bool((ed.get("data", {}) as Dictionary).get("loader_visible", false))
	check(spawn_idx >= 0 and spawn_visible, "launch loader exists and is visible before the stack spawn call")
	check(world_idx >= 0 and world_visible, "launch loader exists and is visible before the world prepare call")
	check(world_idx < spawn_idx and spawn_idx < names_retry.find("mission_ready"), "loader mark precedes stack spawn and mission_ready")
	var clicks_after: int = LoadingTraceScript.events.filter(func(e): return str((e as Dictionary).get("event", "")) == "launch_click").size()
	check(int(menu._launch_restore_calls.get("retry", 0)) == retry_before + 1, "retry runs the single restore path once")
	check(clicks_after == clicks_before + 1, "retry uses the Campaign launch path again before=%d after=%d" % [clicks_before, clicks_after])
	check(not bool(menu.get_node("TitleScreen").visible) and menu._campaign_view != null and not menu._campaign_view.visible, "retry flight hides menu and campaign again")
	check(world.visible, "retry flight leaves the world visible under the flight frame")
	gm.return_to_menu()
	await _frames(5)
	check(int(menu._launch_restore_calls.get("return_to_menu", 0)) == return_before + 1, "return to menu runs the single restore path once")
	check(bool(menu.get_node("TitleScreen").visible), "return to menu restores the title screen")
	check(title._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "return to menu restores the title viewport")
	check(world.visible, "return to menu restores the 3D world")
	check(menu.get("_mission_control") == null or not menu._mission_control.visible, "return to menu hides Mission Control")
	check(menu._launch_screen == null, "return to menu leaves no launch loader")

func _section_stack_once() -> void:
	# Valid Campaign FLY builds the launch stack once.
	await _prep_campaign_launch()
	var menu = _main_nodes()[0]
	var gm = _main_nodes()[1]
	var before := int(gm.stack_spawn_count)
	menu._r22_campaign.btn_primary.pressed.emit()
	await _frames(1)
	_sheet_launch(menu)
	var active := await _wait_launch_done(menu, gm)
	check(active, "stack-once campaign launch reached active flight")
	check(int(gm.stack_spawn_count) - before == 1, "valid Campaign FLY builds one rocket stack, got %d" % (int(gm.stack_spawn_count) - before))
	check(gm.current_stack != null and is_instance_valid(gm.current_stack), "one launched stack exists after FLY")
	gm.return_to_menu()
	await _frames(5)

	# Mission Control selection keeps its preview build.
	menu.show_title(true)
	await _frames(2)
	menu._open_mission_control()
	await _frames(4)
	var mc_before := int(gm.stack_spawn_count)
	var preview_before = gm.current_stack
	menu._on_mission_pressed("earth_coastal_01")
	await _frames(3)
	check(menu._launch_screen == null, "Mission Control selection opens no loader")
	check(int(gm.stack_spawn_count) - mc_before == 1, "Mission Control selection keeps one preview build, got %d" % (int(gm.stack_spawn_count) - mc_before))
	check(gm.current_stack != null and is_instance_valid(gm.current_stack), "Mission Control selection leaves a preview stack")
	check(gm.current_stack != preview_before, "Mission Control selection still replaces the preview stack")

	# Interplanetary plan preview: no launch and no extra stack build.
	await _prep_campaign_launch()
	menu = _main_nodes()[0]
	gm = _main_nodes()[1]
	var r22 = menu._r22_campaign
	r22.rows[3].pressed.emit()
	await _frames(3)
	r22 = menu._r22_campaign
	var ip_before := int(gm.stack_spawn_count)
	r22.btn_primary.pressed.emit()
	await _frames(4)
	check(menu._launch_screen == null and not bool(gm.is_game_active), "interplanetary plan preview does not launch")
	check(menu._interplanetary_ui != null and menu._interplanetary_ui.visible and str(menu._interplanetary_ui.selected_mission_id) == "I01", "interplanetary plan preview opens I01")
	check(int(gm.stack_spawn_count) == ip_before, "interplanetary plan preview builds no stack")
	if menu._interplanetary_ui != null and menu._interplanetary_ui.has_method("close"):
		menu._interplanetary_ui.close()
		await _frames(3)

	# Locked campaign step: no loader, no flight, no stack build.
	await _prep_campaign_launch(true)
	EntitlementsScript.set_dev_full_game_unlocked(false)
	menu = _main_nodes()[0]
	gm = _main_nodes()[1]
	r22 = menu._r22_campaign
	r22.rows[3].pressed.emit()
	await _frames(3)
	r22 = menu._r22_campaign
	var locked_before := int(gm.stack_spawn_count)
	r22.btn_primary.pressed.emit()
	await _frames(4)
	check(menu._launch_screen == null and not bool(gm.is_game_active), "locked campaign step creates no loader and no flight")
	check(menu.is_campaign_open(), "locked campaign step keeps Campaign open")
	check(menu._top_message_lane != null and menu._top_message_lane.visible, "locked campaign step shows its block reason")
	check(int(gm.stack_spawn_count) == locked_before, "locked campaign step builds no stack")
	EntitlementsScript.set_dev_full_game_unlocked(true)

	# Playable but launch-blocked step (Orbit with Cargo Hauler) keeps preview.
	await _prep_campaign_launch()
	menu = _main_nodes()[0]
	gm = _main_nodes()[1]
	gm.select_mission("earth_coastal_01")
	var blocked_design = load("res://scripts/rocket_design.gd").default_design()
	for preset in load("res://scripts/rocket_design.gd").presets():
		if str(preset.design_name) == "Cargo Hauler":
			blocked_design = preset
	gm.set_rocket_design(blocked_design)
	await _frames(3)
	r22 = menu._r22_campaign
	r22.rows[1].pressed.emit()
	await _frames(3)
	r22 = menu._r22_campaign
	var block_before := int(gm.stack_spawn_count)
	r22.btn_primary.pressed.emit()
	await _frames(4)
	var bsheet = menu.get("_launch_sheet")
	check(bsheet != null and is_instance_valid(bsheet) and bool(bsheet.visible), "Round 39: blocked FLY step opens the Launch Sheet")
	var brects: Dictionary = bsheet.measure_rects() if bsheet != null else {}
	check(bsheet != null and not bool(brects.get("reachable", true)) and str(brects.get("status_text", "")) == "CANNOT REACH THIS WORLD", "Round 39: sheet says the rocket cannot reach this world")
	check(bsheet != null and str(brects.get("fix_text", "")).begins_with("Fix: "), "Round 39: sheet shows one fix hint: " + str(brects.get("fix_text", "")))
	check(menu._launch_screen == null and not bool(gm.is_game_active), "blocked FLY step creates no loader before Launch")
	if bsheet != null:
		bsheet.btn_launch.pressed.emit()
	await _frames(4)
	check(menu._launch_screen == null and not bool(gm.is_game_active), "blocked Launch creates no loader and no flight")
	check(menu.is_campaign_open(), "blocked Launch keeps Campaign open")
	check(menu.is_blocked_beat_active(), "blocked Launch plays the blocked beat")
	check(menu._top_message_lane != null and menu._top_message_lane.visible, "blocked Launch shows its reason")
	check(bsheet != null and bool(bsheet.visible), "blocked Launch keeps the sheet open")
	check(int(gm.stack_spawn_count) == block_before, "blocked Launch builds no preview stack, got %d" % (int(gm.stack_spawn_count) - block_before))
	menu._close_launch_sheet()
	await _frames(2)

	# Agency LAUNCH hand-off also builds the flight stack once.
	await _prep_campaign_launch()
	menu = _main_nodes()[0]
	gm = _main_nodes()[1]
	var agency_before := int(gm.stack_spawn_count)
	menu._on_agency_launch_handoff(1)
	await _frames(1)
	check(menu._launch_sheet != null and is_instance_valid(menu._launch_sheet) and menu._launch_sheet.visible, "Round 39: agency LAUNCH opens the Launch Sheet")
	_sheet_launch(menu)
	var agency_active := await _wait_launch_done(menu, gm)
	check(agency_active, "agency hand-off reached active flight")
	check(int(gm.stack_spawn_count) - agency_before == 1, "Agency LAUNCH hand-off builds one stack, got %d" % (int(gm.stack_spawn_count) - agency_before))
	gm.return_to_menu()
	await _frames(5)

func _section_cloud_idempotent() -> void:
	var cs = CloudSystemScript.new()
	cs.name = "Round37CloudProbe"
	root.add_child(cs)
	await _frames(1)
	cs.set_tier(QualityTierScript.Tier.HIGH)
	var earth_r: float = 6371000.0
	var earth_c := Vector3(0.0, -earth_r, 0.0)
	cs.attach_planet("earth", earth_c, earth_r)
	check(cs.shell_rebuild_count == 1, "first attach_planet rebuilds shells")
	check(cs.shell_skip_count == 0, "first attach_planet is not a skip")
	var node0 = cs.get_shell_node(0)
	var mat0 = cs.get_shell_material(0)
	cs.attach_planet("earth", earth_c, earth_r)
	check(cs.shell_rebuild_count == 1, "unchanged attach_planet rebuilds no shells")
	check(cs.shell_skip_count == 1, "unchanged attach_planet records one skip")
	check(cs.get_shell_node(0) == node0 and cs.get_shell_material(0) == mat0, "unchanged attach keeps the exact shell nodes and materials")
	cs.attach_planet("earth", earth_c, earth_r + 500.0)
	check(cs.shell_rebuild_count == 2, "changed radius fully rebuilds shells")
	check(cs.get_shell_node(0) != node0, "changed radius creates new shell nodes")
	var mars_r: float = 3389500.0
	var mars_c := Vector3(0.0, -mars_r, 0.0)
	cs.attach_planet("mars", mars_c, mars_r)
	check(cs.shell_rebuild_count == 3 and str(cs.world_id) == "mars", "changed planet fully rebuilds shells")
	var mars_node = cs.get_shell_node(0)
	cs.set_tier(QualityTierScript.Tier.LOW)
	cs.attach_planet("mars", mars_c, mars_r)
	check(cs.shell_rebuild_count == 4, "changed tier fully rebuilds shells on next attach")
	check(cs.get_shell_node(0) != mars_node, "changed tier creates new shell nodes")
	check(cs.active_shell_count() == 1, "changed tier applies Low shell layers after rebuild")
	cs.queue_free()
	await _frames(1)

	# Real Campaign FLY on the same Earth world does not rebuild the cloud shell.
	await _prep_campaign_launch()
	var menu = _main_nodes()[0]
	var gm = _main_nodes()[1]
	var scene_clouds = gm.cloud_system
	check(scene_clouds != null and is_instance_valid(scene_clouds), "main scene cloud system exists")
	var shell_before = scene_clouds.get_shell_node(0)
	var rebuilds_before := int(scene_clouds.shell_rebuild_count)
	var skips_before := int(scene_clouds.shell_skip_count)
	menu._r22_campaign.btn_primary.pressed.emit()
	await _frames(4)
	_sheet_launch(menu)
	var active := await _wait_launch_done(menu, gm)
	check(active, "cloud check campaign launch reached active flight")
	check(int(scene_clouds.shell_rebuild_count) == rebuilds_before, "same-world Campaign FLY runs zero extra cloud shell rebuilds, got %d" % (int(scene_clouds.shell_rebuild_count) - rebuilds_before))
	check(int(scene_clouds.shell_skip_count) >= skips_before + 1, "unchanged flight attach call skips the cloud shell rebuild")
	check(scene_clouds.get_shell_node(0) == shell_before, "same-world Campaign FLY keeps the exact shell node")
	gm.return_to_menu()
	await _frames(5)

func run() -> void:
	await _section_paint_once()
	if await _boot_main():
		await _section_hidden_and_restore()
		await _section_stack_once()
		await _section_cloud_idempotent()
	print("ROUND37_LAUNCH_LOAD_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)
