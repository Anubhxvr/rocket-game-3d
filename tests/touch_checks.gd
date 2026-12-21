extends SceneTree
## Round 3 touch control checks: 6 big thumb controls + More drawer, 88x88 unit
## minimum targets, 24 unit text, safe-area layout at 1565x720 and 1280x720,
## centre clear, 0.35 s Stage hold, two-thumb multi-touch, drawer actions,
## visibility and held-input release.

const TouchControlsScript = preload("res://scripts/touch_controls.gd")

const MAIN_NAMES := ["BtnThrottleUp", "BtnThrottleDown", "BtnStage", "SteerPad", "BtnAutopilot", "BtnCamera", "BtnPause"]
const DRAWER_NAMES := ["BtnMap", "BtnWarp", "BtnSAS", "BtnLights", "BtnHelp", "BtnMenu"]
const ALL_NAMES := ["BtnThrottleUp", "BtnThrottleDown", "BtnStage", "SteerPad", "BtnAutopilot", "BtnCamera", "BtnPause", "BtnMore", "BtnMove", "BtnFine", "BtnFore", "BtnAft", "BtnRollLeft", "BtnRollRight", "BtnMap", "BtnWarp", "BtnSAS", "BtnLights", "BtnHelp", "BtnMenu"]

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame

func rect_inside(inner: Rect2, outer: Rect2, margin: float = 0.5) -> bool:
	return inner.position.x >= outer.position.x - margin and inner.position.y >= outer.position.y - margin \
		and inner.end.x <= outer.end.x + margin and inner.end.y <= outer.end.y + margin

func rects_overlap(a: Rect2, b: Rect2, margin: float = 1.0) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin \
		and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin

func _touch_at(tc, pos: Vector2, index: int) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = true
	tc._input(ev)
	var up := InputEventScreenTouch.new()
	up.index = index
	up.position = pos
	up.pressed = false
	tc._input(up)

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.reload()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await tick(3)
	await process_frame
	var gm: GameManager = main.get_node("GameManager")
	var hud = main.get_node("UI/HUD")
	var menu = main.get_node("UI/Menu")
	var tc = hud.get_node_or_null("TouchControls")
	check(tc != null, "TouchControls node missing under HUD")
	check(not TouchControlsScript.is_phone_device(), "Headless desktop should not be detected as a phone")
	if tc == null:
		_finish(main)
		return

	# --- Constants / unit math ------------------------------------------------
	check(tc.MAIN_BUTTON_SIZE >= 88.0, "Main button size below 44 pt: %s" % str(tc.MAIN_BUTTON_SIZE))
	check(tc.MAIN_BUTTON_SIZE == 112.0, "Main button size should be 112 units: %s" % str(tc.MAIN_BUTTON_SIZE))
	check(tc.SMALL_BUTTON_SIZE >= 88.0, "Pause/More below 88 units: %s" % str(tc.SMALL_BUTTON_SIZE))
	check(tc.PAD_SIZE >= 88.0, "Steer pad too small: %s" % str(tc.PAD_SIZE))
	check(absf(tc.STAGE_HOLD_TIME - 0.35) < 0.001, "Stage hold must be 0.35 s")
	check(tc.DESIGN_SIZE == Vector2(1280.0, 720.0), "Design size must stay 1280x720")
	check(tc.drawer_open == false, "More drawer should start closed")

	# --- Required nodes, sizes, text sizes, focus ----------------------------
	for node_name in ALL_NAMES:
		var c: Control = tc.get_control(node_name)
		check(c != null, "Missing touch control " + node_name)
		if c == null:
			continue
		check(c.focus_mode == Control.FOCUS_NONE, "Touch control takes focus: " + node_name)
		check(c.custom_minimum_size.x >= 88.0 and c.custom_minimum_size.y >= 88.0,
			"Touch control minimum below 88x88: %s %s" % [node_name, str(c.custom_minimum_size)])
		if node_name in DRAWER_NAMES:
			check(tc.drawer != null and tc.drawer.is_ancestor_of(c), "Drawer item not under Drawer: " + node_name)
			check(c.size.x >= 88.0 and c.size.y >= 88.0, "Drawer item size below 88: %s %s" % [node_name, str(c.size)])
		if "font_size" in c:
			check(int(c.get("font_size")) >= 24, "Touch text below 24 units: %s (%d)" % [node_name, int(c.get("font_size"))])
	check(tc.drawer != null and tc.drawer.get_child_count() == 6, "More drawer must have 6 items")

	# --- Visibility follows game state ---------------------------------------
	tc.set_force_visible(true)
	await process_frame
	check(not tc.visible, "Touch overlay visible on title screen")
	gm.start_mission()
	await tick(5)
	await process_frame
	check(gm.is_game_active, "Mission did not activate")
	check(tc.visible, "Touch overlay not visible after mission start")
	var stack: FlightController = gm.current_stack
	check(stack != null, "No current stack after mission start")
	if stack == null:
		_finish(main)
		return

	# --- Layout at 1565x720 (iPhone 17 landscape units) and 1280x720 ---------
	var layouts := [
		{"vp": Vector2i(1565, 720), "safe": Rect2(44.0, 0.0, 1477.0, 699.0)},
		{"vp": Vector2i(1280, 720), "safe": Rect2(0.0, 0.0, 1280.0, 720.0)},
		{"vp": Vector2i(1280, 720), "safe": Rect2(24.0, 12.0, 1232.0, 684.0)},
	]
	for cfg in layouts:
		var vp: Vector2i = cfg["vp"]
		var safe: Rect2 = cfg["safe"]
		root.size = vp
		tc.safe_area_override = safe
		await process_frame
		await process_frame
		await process_frame
		check(absf(tc.size.x - float(vp.x)) < 2.0 and absf(tc.size.y - float(vp.y)) < 2.0,
			"TouchControls size %.0fx%.0f does not match viewport %s" % [tc.size.x, tc.size.y, str(vp)])
		check(tc.last_safe_rect == safe, "Safe rect not applied: %s vs %s" % [str(tc.last_safe_rect), str(safe)])
		# Every target inside the safe area and at least 88x88.
		for node_name in ALL_NAMES:
			var c: Control = tc.get_control(node_name)
			if c == null:
				continue
			var r := c.get_global_rect()
			check(rect_inside(r, safe), "%s outside safe area at %s: %s vs %s" % [node_name, str(vp), str(r), str(safe)])
			check(r.size.x >= 88.0 - 0.01 and r.size.y >= 88.0 - 0.01, "%s smaller than 88x88 at %s: %s" % [node_name, str(vp), str(r)])
		# Main controls do not overlap each other.
		for i in MAIN_NAMES.size():
			for j in range(i + 1, MAIN_NAMES.size()):
				var a: Control = tc.get_control(MAIN_NAMES[i])
				var b: Control = tc.get_control(MAIN_NAMES[j])
				if a == null or b == null:
					continue
				check(not rects_overlap(a.get_global_rect(), b.get_global_rect()),
					"Touch controls overlap at %s: %s vs %s" % [str(vp), MAIN_NAMES[i], MAIN_NAMES[j]])
		# More does not overlap Pause or other main controls.
		var more: Control = tc.get_control("BtnMore")
		for node_name in MAIN_NAMES:
			var c2: Control = tc.get_control(node_name)
			if c2 != null and more != null:
				check(not rects_overlap(c2.get_global_rect(), more.get_global_rect()), "More overlaps %s at %s" % [node_name, str(vp)])
		# Centre of the screen is clear.
		var centre := Rect2(safe.position.x + safe.size.x * 0.32, safe.position.y + 110.0, safe.size.x * 0.36, 420.0)
		for node_name in MAIN_NAMES:
			var c3: Control = tc.get_control(node_name)
			if c3 != null:
				check(not rects_overlap(c3.get_global_rect(), centre, 0.5), "%s intrudes into centre at %s: %s" % [node_name, str(vp), str(c3.get_global_rect())])
		# Main rects array matches the seven main controls.
		check(tc.get_main_button_rects().size() == 7, "get_main_button_rects must return 6 main controls + Pause")
		check(tc.get_all_target_rects(true).size() == ALL_NAMES.size(), "get_all_target_rects count wrong")

	# --- Safe area recompute + debug overlay ---------------------------------
	tc.show_safe_area_debug = true
	await process_frame
	var debug_before: int = tc.debug_draw_count
	tc.safe_area_override = Rect2(100.0, 30.0, 1080.0, 640.0)
	await process_frame
	await process_frame
	check(tc.last_safe_rect == Rect2(100.0, 30.0, 1080.0, 640.0), "Safe area override not recomputed")
	var thr: Control = tc.get_control("BtnThrottleUp")
	check(thr != null and thr.get_global_rect().position.x >= 99.5 and thr.get_global_rect().end.y <= 670.5, "Controls not inside overridden safe area")
	check(tc.debug_draw_count >= 0 and tc.show_safe_area_debug, "Safe area debug flag not set")
	tc.queue_redraw()
	await process_frame
	check(tc.debug_draw_count > debug_before or tc.debug_draw_count > 0, "Safe area debug overlay did not draw")
	tc.show_safe_area_debug = false
	tc.safe_area_override = Rect2()
	await process_frame

	# --- Pause hides overlay, resume shows it --------------------------------
	tc.simulate_tap("BtnPause", 0)
	await process_frame
	check(gm.is_paused and paused, "Pause button did not pause the game")
	check(not tc.visible, "Touch overlay still visible while paused")
	gm.toggle_pause()
	await process_frame
	check(not gm.is_paused and not paused, "Unpause failed")
	check(tc.visible, "Touch overlay not visible after resume")

	# --- Camera, autopilot, throttle handlers --------------------------------
	var mode_before: int = int(gm.camera_controller.current_mode)
	tc.simulate_tap("BtnCamera", 0)
	check(int(gm.camera_controller.current_mode) != mode_before, "Camera button did not cycle camera")
	check(hud.camera_mode_text == gm.camera_controller.get_mode_name(), "HUD camera mode text not synced")

	var vehicle: FlightController = gm.selected_vehicle
	check(vehicle != null, "No selected vehicle")
	check(vehicle.is_autopilot, "Autopilot should start on")
	check(int(tc._manual_dim_state) == 0 and thr != null and thr.dimmed, "Throttle not dimmed while autopilot is on")
	var stage_btn_auto: Control = tc.get_control("BtnStage")
	check(stage_btn_auto != null and not (stage_btn_auto as TouchControlsScript.TouchButton).dimmed, "Stage must not be dimmed under autopilot")
	tc.simulate_tap("BtnAutopilot", 0)
	await process_frame
	check(not vehicle.is_autopilot, "Autopilot button did not switch to manual")
	check(not thr.dimmed and not (tc.get_control("BtnStage") as TouchControlsScript.TouchButton).dimmed, "Throttle/stage still dimmed in manual mode")
	vehicle.target_throttle = 0.75
	vehicle.set_engine(true, 0.75)
	tc.simulate_tap("BtnThrottleUp", 0)
	check(absf(vehicle.target_throttle - 0.80) < 0.001, "Throttle Up failed: %.3f" % vehicle.target_throttle)
	tc.simulate_tap("BtnThrottleDown", 0)
	check(absf(vehicle.target_throttle - 0.75) < 0.001, "Throttle Down failed: %.3f" % vehicle.target_throttle)

	# --- Stage 0.35 s hold with ring, fires once ------------------------------
	var stage_btn: Control = tc.get_control("BtnStage")
	# Short hold (0.2 s) must not fire.
	var before_short: int = tc.get_action_count("BtnStage")
	check(tc.simulate_press("BtnStage", 0), "Stage press failed")
	check(stage_btn.pressed_now, "Stage pressed state not visible immediately")
	tc._process(0.2)
	check(tc.get_action_count("BtnStage") == before_short, "Stage fired before 0.35 s hold")
	check(not stage_btn.hold_fired and stage_btn.hold_progress > 0.4, "Stage hold ring progress wrong: %.2f" % stage_btn.hold_progress)
	tc.simulate_release("BtnStage", 0)
	check(tc.get_action_count("BtnStage") == before_short, "Short Stage tap must not fire")
	# Full hold fires once at 0.35 s, extra hold time does not fire again.
	check(tc.simulate_press("BtnStage", 0), "Second Stage press failed")
	tc._process(0.2)
	tc._process(0.16)
	check(tc.get_action_count("BtnStage") == before_short + 1, "Stage did not fire once after 0.35 s hold: %d" % tc.get_action_count("BtnStage"))
	check(stage_btn.hold_fired and absf(stage_btn.hold_progress - 1.0) < 0.001, "Stage hold ring not complete")
	tc._process(0.5)
	check(tc.get_action_count("BtnStage") == before_short + 1, "Stage fired more than once during one hold")
	tc.simulate_release("BtnStage", 0)
	check(tc.get_action_count("BtnStage") == before_short + 1, "Stage release must not fire a second time")
	check(not stage_btn.pressed_now and stage_btn.touch_index == -1, "Stage button state stuck after release")

	# --- Two-thumb multi-touch: steering pad (index 0) + throttle (index 1) ---
	Input.action_release("pitch_up")
	Input.action_release("pitch_down")
	Input.action_release("yaw_left")
	Input.action_release("yaw_right")
	vehicle.target_throttle = 0.60
	vehicle.set_engine(true, 0.60)
	tc.simulate_pad_drag(0, Vector2(0.85, -0.85))
	check(tc.pad.active_index == 0, "Steer pad did not capture touch index 0")
	check(Input.is_action_pressed("pitch_up"), "Pad up did not press pitch_up")
	check(Input.is_action_pressed("yaw_right"), "Pad right did not press yaw_right")
	check(not Input.is_action_pressed("pitch_down") and not Input.is_action_pressed("yaw_left"), "Pad pressed opposite actions")
	check(tc.simulate_press("BtnThrottleUp", 1), "Second touch press failed while steering")
	tc._process(0.05)
	check(tc.pad.active_index == 0, "Second touch stole the steering pad")
	tc.simulate_release("BtnThrottleUp", 1)
	check(absf(vehicle.target_throttle - 0.65) < 0.001, "Throttle tap with second thumb failed: %.3f" % vehicle.target_throttle)
	check(Input.is_action_pressed("pitch_up") and Input.is_action_pressed("yaw_right"), "Steering released when second thumb lifted")
	# Diagonal down-left.
	tc.simulate_pad_drag(0, Vector2(-0.8, 0.7))
	check(Input.is_action_pressed("pitch_down") and Input.is_action_pressed("yaw_left"), "Pad down-left mapping wrong")
	check(not Input.is_action_pressed("pitch_up") and not Input.is_action_pressed("yaw_right"), "Pad did not clear previous axis")
	# Release pad returns to centre and releases actions.
	tc.simulate_pad_drag(0, Vector2.ZERO)
	check(tc.pad.stick == Vector2.ZERO, "Pad deadzone did not centre stick: %s" % str(tc.pad.stick))
	for action in ["pitch_up", "pitch_down", "yaw_left", "yaw_right"]:
		check(not Input.is_action_pressed(action), "Pad action still held in deadzone: " + action)
	tc.simulate_release("SteerPad", 0)
	check(tc.pad.active_index == -1, "Pad active index not cleared")

	# --- More drawer: 6 items and their actions ------------------------------
	tc.simulate_tap("BtnMore", 0)
	await process_frame
	check(tc.drawer_open and tc.drawer.visible, "More did not open the drawer")
	check(tc.drawer.get_child_count() == 6, "Drawer item count wrong")
	# Drawer sits below both top-right buttons and never covers More.
	var more_rect: Rect2 = (tc.get_control("BtnMore") as Control).get_global_rect()
	var drawer_rect: Rect2 = tc.drawer.get_global_rect()
	check(not rects_overlap(drawer_rect, more_rect), "More drawer covers its own button: %s vs %s" % [str(drawer_rect), str(more_rect)])
	var sas_before_more: bool = vehicle.is_manual_attitude_assist
	_touch_at(tc, more_rect.get_center(), 5)
	await process_frame
	check(not tc.drawer_open, "Tapping More again did not close the drawer")
	check(vehicle.is_manual_attitude_assist == sas_before_more, "Tapping More again fired RCS/SAS")
	# Outside tap closes the drawer without firing the control underneath.
	_touch_at(tc, more_rect.get_center(), 5)
	await process_frame
	check(tc.drawer_open, "Drawer did not reopen")
	var pause_before_outside: bool = gm.is_paused
	_touch_at(tc, (tc.get_control("BtnPause") as Control).get_global_rect().get_center(), 6)
	await process_frame
	check(not tc.drawer_open, "Outside tap did not close the drawer")
	check(gm.is_paused == pause_before_outside, "Outside tap fired the control under the drawer")
	_touch_at(tc, more_rect.get_center(), 5)
	await process_frame
	check(tc.drawer_open, "Drawer did not reopen for item tests")
	var map_before: bool = hud.is_orbit_map_open()
	tc.simulate_tap("BtnMap", 0)
	await process_frame
	check(not tc.drawer_open and not tc.drawer.visible, "Drawer did not close after Map")
	check(not hud.is_orbit_map_open() and hud.orbit_map == null and hud.map_layer == null, "Map item is inert; production map stays removed")
	check(not map_before, "No production map state before the Map tap")
	await process_frame
	# SAS
	var sas_before: bool = vehicle.is_manual_attitude_assist
	tc.simulate_tap("BtnMore", 0)
	await process_frame
	tc.simulate_tap("BtnSAS", 0)
	await process_frame
	check(vehicle.is_manual_attitude_assist != sas_before, "RCS/SAS item did not toggle attitude assist")
	check(not tc.drawer_open, "Drawer did not close after RCS/SAS")
	# Warp and Lights (guarded if GameManager does not expose them yet).
	tc.simulate_tap("BtnMore", 0)
	await process_frame
	check(tc.simulate_tap("BtnWarp", 0), "Warp tap failed")
	await process_frame
	check(not tc.drawer_open, "Drawer did not close after Warp")
	tc.simulate_tap("BtnMore", 0)
	await process_frame
	check(tc.simulate_tap("BtnLights", 0), "Lights tap failed")
	await process_frame
	check(not tc.drawer_open, "Drawer did not close after Lights")
	# Help opens ControlsPanel, pauses the active flight and hides the touch overlay.
	tc.simulate_tap("BtnMore", 0)
	await process_frame
	check(tc.simulate_tap("BtnHelp", 0), "Help tap failed")
	await process_frame
	check(menu.get_node("ControlsPanel").visible, "Help did not open ControlsPanel")
	check(gm.is_paused, "Help did not pause the active flight")
	check(not tc.visible, "Touch overlay still visible while Help is open")
	menu.show_controls(false)
	await process_frame
	check(not gm.is_paused, "Closing Help did not resume the flight")
	check(tc.visible, "Touch overlay did not return after closing Help")
	# Menu item pauses the game.
	tc.simulate_tap("BtnMore", 0)
	await process_frame
	check(tc.simulate_tap("BtnMenu", 0), "Menu tap failed")
	await process_frame
	check(gm.is_paused and not tc.visible, "Menu item did not pause and hide overlay")
	gm.toggle_pause()
	await process_frame
	check(tc.visible, "Overlay not visible after resume from Menu item")

	# --- Restart-equivalent: holding inputs released when overlay hides ------
	tc.simulate_pad_drag(0, Vector2(0.9, 0.0))
	check(Input.is_action_pressed("yaw_right"), "Hold press failed before hide test")
	tc.set_force_visible(false)
	await process_frame
	check(not Input.is_action_pressed("yaw_right"), "Steering action stuck after overlay hidden")
	check(tc.pad.stick == Vector2.ZERO and tc.pad.active_index == -1, "Pad state stuck after overlay hidden")
	check(not tc.visible, "Overlay still visible after force off")

	# --- Touch visibility resumes and pause via game manager -----------------
	tc.set_force_visible(true)
	await process_frame
	gm.toggle_pause()
	await process_frame
	check(not tc.visible, "Overlay visible while paused externally")
	gm.toggle_pause()
	await process_frame
	check(tc.visible, "Overlay hidden after external resume")

	_finish(main)

func _finish(main: Node) -> void:
	for action in ["pitch_up", "pitch_down", "yaw_left", "yaw_right"]:
		Input.action_release(action)
	if paused:
		paused = false
	SettingsStore.delete_file()
	SettingsStore.reload()
	main.queue_free()
	await process_frame
	await tick(2)
	print("TOUCH_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
