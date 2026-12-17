extends SceneTree
## Round 3 HUD checks: Simple/Pro modes, big numbers, text caching, one-at-a-time
## warnings (priority, amber/red, 2 Hz blink for 3 cycles then steady, contrast),
## first-flight hints (once, fade, replay), visual beats, map toggle and layout
## at 1565x720 and 1280x720 with the touch overlay forced visible.

const TouchControlsScript = preload("res://scripts/touch_controls.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")

class StubGuide:
	extends RefCounted
	var target_error_dist: float = 0.0
	var current_phase: int = 0
	var landing_result_text: String = ""
	func get_phase_name() -> String:
		return "COAST"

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

func font_size(label: Label) -> int:
	if label == null:
		return 0
	return label.get_theme_font_size("font_size")

func luminance(c: Color) -> float:
	var vals := [c.r, c.g, c.b]
	var out := []
	for v in vals:
		var x: float = v
		if x <= 0.03928:
			x = x / 12.92
		else:
			x = pow((x + 0.055) / 1.055, 2.4)
		out.append(x)
	return 0.2126 * out[0] + 0.7152 * out[1] + 0.0722 * out[2]

func contrast(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func rect_inside(inner: Rect2, outer: Rect2, margin: float = 0.5) -> bool:
	return inner.position.x >= outer.position.x - margin and inner.position.y >= outer.position.y - margin \
		and inner.end.x <= outer.end.x + margin and inner.end.y <= outer.end.y + margin

func rects_overlap(a: Rect2, b: Rect2, margin: float = 1.0) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin \
		and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin

func visible_labels(node: Node, out: Array) -> void:
	if node == null:
		return
	# Touch controls have their own checks (tests/touch_checks.gd).
	if node.name == "TouchControls":
		return
	if node is Label and (node as Label).is_visible_in_tree():
		out.append(node)
	for child in node.get_children():
		visible_labels(child, out)

func touch_main_rects(tc) -> Array:
	var out: Array = []
	if tc == null or not is_instance_valid(tc):
		return out
	if tc.has_method("get_main_button_rects"):
		var r = tc.get_main_button_rects()
		if r is Array:
			for item in r:
				if item is Rect2:
					out.append(item)
			if not out.is_empty():
				return out
	for node_name in ["BtnThrottleUp", "BtnThrottleDown", "BtnStage", "BtnAutopilot", "BtnCamera", "BtnPause", "BtnMore", "SteerPad"]:
		var n = tc.get_node_or_null(node_name)
		if n is Control and (n as Control).is_visible_in_tree():
			out.append((n as Control).get_global_rect())
	return out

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
	var hud: HUDController = main.get_node("UI/HUD")
	var menu: MenuController = main.get_node("UI/Menu")
	var tc = hud.get_node_or_null("TouchControls")
	check(tc != null, "TouchControls child missing under HUD")
	check(hud.has_method("_add_touch_controls"), "HUD missing _add_touch_controls")

	# --- 1. Simple / Pro modes and text sizes ---
	hud.visible = true
	hud.set_process(false)
	hud.set_hud_mode("simple")
	await process_frame
	check(hud.get_hud_mode() == "simple", "Default HUD mode should be simple")
	check(SettingsStore.hud_mode() == "simple", "HUD mode not saved to settings")
	check(hud.simple_cluster.visible, "Simple cluster hidden in Simple mode")
	check(not hud.pro_panel.visible, "Pro panel visible in Simple mode")
	check(not hud.navball_container.visible, "Navball should be hidden in Simple mode")
	check(font_size(hud.lbl_alt_big) >= 44, "Altitude big number font too small: %d" % font_size(hud.lbl_alt_big))
	check(font_size(hud.lbl_speed_big) >= 28, "Speed big number font too small: %d" % font_size(hud.lbl_speed_big))
	check(font_size(hud.lbl_throttle_big) >= 15 and font_size(hud.lbl_stage_big) >= 15, "Throttle/stage font too small")
	check(font_size(hud.lbl_objective) >= 13, "Objective font too small")
	check(hud.lbl_objective.text.contains("Recover"), "Objective text missing: " + hud.lbl_objective.text)
	hud.set_hud_mode("pro")
	await process_frame
	check(hud.get_hud_mode() == "pro" and SettingsStore.hud_mode() == "pro", "Pro mode not saved")
	check(hud.pro_panel.visible, "Pro panel hidden in Pro mode")
	check(hud.navball_container.visible, "Navball hidden in Pro mode")
	check(not hud.simple_cluster.visible, "Simple cluster must be hidden in Pro mode")
	check(hud.pro_header_flight != null and hud.pro_header_vehicle != null and hud.pro_header_orbit != null, "Pro group headers missing")
	for lbl in [hud.pro_header_flight, hud.pro_header_vehicle, hud.pro_header_orbit, hud.pro_alt, hud.pro_vs, hud.pro_hs, hud.pro_speed, hud.pro_q, hud.pro_clear, hud.pro_fuel, hud.pro_phase, hud.pro_control, hud.pro_time, hud.pro_orbit, hud.pro_sep, hud.pro_booster, hud.pro_ship]:
		check(lbl != null and font_size(lbl) >= 11, "Pro label missing or font too small: " + str(lbl))
	check(hud.pro_header_flight.text == "FLIGHT" and hud.pro_header_vehicle.text == "VEHICLE" and hud.pro_header_orbit.text == "ORBIT", "Pro group headers wrong")
	hud.set_hud_mode("simple")

	# --- 2. Caching: no text writes when values are unchanged ---
	var stack: FlightController = gm.current_stack
	check(stack != null, "No current stack")
	hud.active_vehicle = stack
	hud.mission_elapsed = 12.0
	hud._update_header()
	hud._update_telemetry()
	hud._update_recovery_status()
	var first_updates: int = hud.text_updates
	check(first_updates > 0, "HUD did not write any text on first update")
	hud._update_header()
	hud._update_telemetry()
	hud._update_recovery_status()
	check(hud.text_updates == first_updates, "HUD rewrote unchanged text (%d -> %d)" % [first_updates, hud.text_updates])
	check(hud.lbl_alt_big.text.contains("m") or hud.lbl_alt_big.text.contains("km"), "Big altitude text wrong: " + hud.lbl_alt_big.text)
	check(hud.lbl_stage_big.text.contains("STACK"), "Stage text wrong: " + hud.lbl_stage_big.text)

	# --- 3. Warnings: priority, amber/red, one at a time, blink then steady ---
	stack.is_touchdown = false
	stack.recovery_result = ""
	stack.altitude_asl = 100.0
	stack.ground_clearance = 100.0
	stack.vertical_speed = -15.0
	stack.propellant_mass = 0.0
	stack.max_propellant = 850000.0
	stack.engine_ignited = true
	stack.max_thrust = 1000.0
	stack.mass = 1000000.0
	hud.booster_vehicle = null
	hud.ship_vehicle = null
	hud.guidance_booster = null
	hud.guidance_ship = null
	var w: Dictionary = hud.get_active_warning()
	check(str(w.get("id", "")) == "crash_imminent" and str(w.get("severity", "")) == "red" and int(w.get("priority", 0)) == 1, "Crash warning wrong: " + str(w))
	check(hud.WARNING_PRIORITY == ["crash_imminent", "out_of_fuel", "off_course", "low_twr", "low_fuel"], "Warning priority order wrong")

	# Blink 2 Hz for 3 cycles then steady.
	hud._update_warnings(0.0)
	check(hud.warning_panel.visible, "Warning panel not visible")
	check(absf(hud.warning_panel.modulate.a - 1.0) < 0.02, "Warning should start bright: %.2f" % hud.warning_panel.modulate.a)
	hud._update_warnings(0.25)
	check(absf(hud.warning_panel.modulate.a - 0.35) < 0.03, "Warning should blink low at 0.25 s: %.2f" % hud.warning_panel.modulate.a)
	hud._update_warnings(1.5)
	check(absf(hud.warning_panel.modulate.a - 1.0) < 0.02, "Warning should be steady after 1.5 s: %.2f" % hud.warning_panel.modulate.a)
	var warn_text_col := hud.lbl_warning_text.get_theme_color("font_color")
	var warn_bg := Color(0.045, 0.055, 0.07)
	check(contrast(warn_text_col, warn_bg) >= 4.5, "Warning text contrast below 4.5: %.2f" % contrast(warn_text_col, warn_bg))
	check(hud.lbl_warning_icon.text == "▲" and hud.lbl_warning_text.text.contains("CRASH"), "Warning icon/text missing")

	# Out of fuel next (crash cleared).
	stack.vertical_speed = 0.0
	stack.ground_clearance = 1000.0
	stack.altitude_asl = 100.0
	w = hud.get_active_warning()
	check(str(w.get("id", "")) == "out_of_fuel" and str(w.get("severity", "")) == "red" and int(w.get("priority", 0)) == 2, "Out-of-fuel warning wrong: " + str(w))

	# Off course (amber then red) with a stub guidance.
	stack.propellant_mass = 425000.0
	stack.max_thrust = 22500000.0
	stack.mass = 1450000.0
	var guide := StubGuide.new()
	guide.target_error_dist = 5000.0
	hud.booster_vehicle = stack
	hud.active_vehicle = stack
	hud.guidance_booster = guide
	# Off-course is suppressed during ascent/boostback/coast (far downrange is normal).
	guide.current_phase = GuidanceBoosterScript.Phase.STAGE_2_ASCENT
	guide.target_error_dist = 20000.0
	w = hud.get_active_warning()
	check(str(w.get("id", "")) != "off_course", "Off-course must be suppressed during STAGE_2_ASCENT: " + str(w))
	guide.current_phase = GuidanceBoosterScript.Phase.BOOSTBACK_BURN
	w = hud.get_active_warning()
	check(str(w.get("id", "")) != "off_course", "Off-course must be suppressed during BOOSTBACK_BURN: " + str(w))
	guide.current_phase = GuidanceBoosterScript.Phase.LANDING_BURN
	guide.target_error_dist = 5000.0
	w = hud.get_active_warning()
	check(str(w.get("id", "")) == "off_course" and str(w.get("severity", "")) == "amber" and int(w.get("priority", 0)) == 3, "Off-course amber warning wrong: " + str(w))
	guide.target_error_dist = 20000.0
	w = hud.get_active_warning()
	check(str(w.get("id", "")) == "off_course" and str(w.get("severity", "")) == "red", "Off-course red warning wrong: " + str(w))
	hud.guidance_booster = null
	hud.booster_vehicle = null

	# Low TWR (red below 0.9, amber below 1.0).
	stack.max_thrust = 1000.0
	stack.mass = 1000000.0
	stack.altitude_asl = 100.0
	stack.vertical_speed = 0.0
	w = hud.get_active_warning()
	check(str(w.get("id", "")) == "low_twr" and str(w.get("severity", "")) == "red" and int(w.get("priority", 0)) == 4, "Low TWR red warning wrong: " + str(w))
	stack.max_thrust = 9500000.0
	w = hud.get_active_warning()
	check(str(w.get("id", "")) == "low_twr" and str(w.get("severity", "")) == "amber", "Low TWR amber warning wrong: " + str(w))

	# Low fuel (amber <20%, red <8%).
	stack.max_thrust = 22500000.0
	stack.mass = 1450000.0
	stack.propellant_mass = 85000.0
	w = hud.get_active_warning()
	check(str(w.get("id", "")) == "low_fuel" and str(w.get("severity", "")) == "amber" and int(w.get("priority", 0)) == 5, "Low fuel amber warning wrong: " + str(w))
	stack.propellant_mass = 42500.0
	w = hud.get_active_warning()
	check(str(w.get("id", "")) == "low_fuel" and str(w.get("severity", "")) == "red", "Low fuel red warning wrong: " + str(w))

	# No warning when healthy; landed suppresses warnings.
	stack.propellant_mass = 850000.0
	check(hud.get_active_warning().is_empty(), "Healthy vehicle should have no warning: " + str(hud.get_active_warning()))
	stack.is_touchdown = true
	stack.propellant_mass = 0.0
	check(hud.get_active_warning().is_empty(), "Landed vehicle should have no warning")
	stack.is_touchdown = false
	stack.propellant_mass = 850000.0
	hud.active_vehicle = null
	hud._update_warnings(0.0)
	check(not hud.warning_panel.visible, "Warning panel should hide when no warning")

	# --- 4. First-flight hints: once, fade, replay ---
	SettingsStore.clear_hints()
	hud.replay_hints()
	hud.active_vehicle = stack
	gm.start_mission()
	await tick(2)
	await process_frame
	stack = gm.current_stack
	hud.active_vehicle = stack
	hud.mission_elapsed = 2.0
	hud._update_hints(0.0)
	check(hud.active_hint == "steer", "Steer hint did not trigger: " + hud.active_hint)
	check(hud.hint_panel.visible, "Hint panel not visible")
	check(SettingsStore.has_seen_hint("steer"), "Steer hint not marked seen")
	check(not hud.trigger_hint("throttle"), "A second hint must not show at the same time")
	hud._update_hints(3.0)
	check(hud.active_hint == "steer" and hud.hint_panel.modulate.a < 1.0, "Hint should fade near the end")
	hud._update_hints(1.0)
	check(hud.active_hint == "" and not hud.hint_panel.visible, "Hint did not fade out")
	hud.mission_elapsed = 5.0
	hud._update_hints(0.0)
	check(hud.active_hint == "throttle", "Throttle hint did not trigger: " + hud.active_hint)
	hud._update_hints(4.0)
	var hint_schedule := [[7.0, "target"], [9.0, "map"], [21.0, "stage"], [23.0, "warp"], [27.0, "lights"], [31.0, "landing"]]
	for item in hint_schedule:
		hud.mission_elapsed = float(item[0])
		hud._update_hints(0.0)
		check(hud.active_hint == str(item[1]), "Hint did not trigger: %s (got %s)" % [str(item[1]), hud.active_hint])
		hud._update_hints(4.0)
	check(hud.active_hint == "", "Hint did not finish")
	var expected_hints := ["steer", "throttle", "target", "map", "stage", "warp", "lights", "landing"]
	check(hud.hint_history.size() == expected_hints.size(), "Hint count wrong: " + str(hud.hint_history))
	for hi in mini(hud.hint_history.size(), expected_hints.size()):
		check(hud.hint_history[hi] == expected_hints[hi], "Hint history wrong at %d: %s" % [hi, str(hud.hint_history)])
	for hid in hud.HINT_IDS:
		var htxt: String = hud._hint_text(str(hid))
		check(htxt.length() > 0 and htxt.length() <= 90, "Hint text over 90 chars (%s): %s" % [str(hid), htxt])
	check(hud._hint_text("target").contains("100 km"), "Orbit target hint must use the 100 km active mission target: " + hud._hint_text("target"))
	# Shown once: a new mission does not show them again.
	hud.mission_elapsed = 2.0
	hud._update_hints(0.0)
	check(hud.active_hint == "", "Hints must show only once")
	# Replayable.
	hud.replay_hints()
	check(not SettingsStore.has_seen_hint("steer") and hud.hint_history.is_empty(), "Replay hints did not clear seen state")
	hud.mission_elapsed = 2.0
	hud._update_hints(0.0)
	check(hud.active_hint == "steer", "Replay hints did not show steer again")
	hud._update_hints(4.0)

	# --- 5. Visual beats ---
	for kind in ["launch", "staging", "touchdown", "blocked"]:
		hud.play_beat(kind)
		check(hud.last_beat == kind and hud.beat_time > 0.0, "Beat not started: " + kind)
		hud.beat_time = 0.0
	check(hud.last_beat == "blocked", "Last beat not kept")

	# --- 6. Map toggle ---
	var map_before: bool = hud.map_container.visible
	var after_toggle: bool = hud.toggle_map()
	check(hud.map_container.visible == after_toggle and after_toggle != map_before, "toggle_map did not flip map visibility")
	hud.toggle_map()
	check(hud.map_container.visible == map_before, "toggle_map second call did not restore")

	# --- 7. Layout at 1565x720 and 1280x720 with touch overlay forced visible ---
	if tc != null and tc.has_method("set_force_visible"):
		tc.set_force_visible(true)
	await process_frame
	for vp_size in [Vector2i(1565, 720), Vector2i(1280, 720)]:
		root.size = vp_size
		await process_frame
		await process_frame
		hud.visible = true
		hud.set_hud_mode("pro")
		hud.mission_elapsed = 12.0
		hud._update_header()
		hud._update_telemetry()
		hud._update_recovery_status()
		# Show warning + hint + notification for the layout check.
		stack = gm.current_stack
		stack.is_touchdown = false
		stack.recovery_result = ""
		stack.altitude_asl = 100.0
		stack.ground_clearance = 100.0
		stack.vertical_speed = -15.0
		stack.propellant_mass = 850000.0
		hud.active_vehicle = stack
		hud._update_warnings(0.0)
		hud.show_notification("LAYOUT CHECK", 5.0)
		hud.active_hint = ""
		hud._hint_timer = 0.0
		hud.hint_panel.visible = false
		SettingsStore.clear_hints()
		hud.set_hints_in_pro(true)
		hud.trigger_hint("steer")
		await process_frame
		var vp_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		check(absf(hud.size.x - float(vp_size.x)) < 2.0 and absf(hud.size.y - float(vp_size.y)) < 2.0, "HUD size %.0fx%.0f does not match viewport %s" % [hud.size.x, hud.size.y, str(vp_size)])
		var hud_rects := {
			"TopBar": (hud.get_node("TopBar") as Control).get_global_rect(),
			"SimpleCluster": hud.simple_cluster.get_global_rect(),
			"TelemetryPanel": hud.pro_panel.get_global_rect(),
			"WarningBanner": hud.warning_panel.get_global_rect(),
			"NotificationBanner": hud.banner_panel.get_global_rect(),
			"MapContainer": hud.map_container.get_global_rect(),
			"NavballContainer": hud.navball_container.get_global_rect(),
			"HintPanel": hud.hint_panel.get_global_rect(),
		}
		for key in hud_rects.keys():
			check(rect_inside(hud_rects[key], vp_rect), "%s outside viewport %s: %s" % [key, str(vp_size), str(hud_rects[key])])
		# Pro panel: Simple cluster hidden, panel sized from real content inside the viewport.
		check(not hud.simple_cluster.visible, "Simple cluster visible in Pro mode at %s" % str(vp_size))
		var pro_rect: Rect2 = hud_rects["TelemetryPanel"]
		check(pro_rect.position.y >= 64.0 - 0.5, "Pro panel top overlaps TopBar at %s: %s" % [str(vp_size), str(pro_rect)])
		check(pro_rect.size.x <= float(vp_size.x) - 32.0 + 0.5, "Pro panel wider than viewport at %s: %s" % [str(vp_size), str(pro_rect)])
		check(pro_rect.size.x <= 590.0, "Pro panel still uses the old 590-wide layout at %s: %s" % [str(vp_size), str(pro_rect)])
		var pro_min: Vector2 = hud.pro_panel.get_combined_minimum_size()
		check(pro_rect.size.x >= minf(pro_min.x, float(vp_size.x) - 32.0) - 1.0, "Pro panel narrower than its content at %s: %s vs min %s" % [str(vp_size), str(pro_rect), str(pro_min)])
		check(pro_rect.size.y >= minf(pro_min.y, float(vp_size.y) - 72.0) - 1.0, "Pro panel shorter than its content at %s: %s vs min %s" % [str(vp_size), str(pro_rect), str(pro_min)])
		check(not rects_overlap(pro_rect, hud_rects["TopBar"]), "Pro panel overlaps TopBar at %s" % str(vp_size))
		# HUD cluster/pro panel must not overlap the touch main buttons.
		var t_rects := touch_main_rects(tc)
		check(not t_rects.is_empty(), "Touch main button rects missing for layout check")
		for key in ["SimpleCluster", "TelemetryPanel", "WarningBanner", "NotificationBanner", "HintPanel", "MapContainer"]:
			for tr in t_rects:
				check(not rects_overlap(hud_rects[key], tr), "%s overlaps touch control at %s: %s vs %s" % [key, str(vp_size), str(hud_rects[key]), str(tr)])
		# Visible HUD text follows the Round 7 type scale (11 px minimum).
		var labels: Array = []
		visible_labels(hud, labels)
		for lbl in labels:
			var l := lbl as Label
			check(font_size(l) >= 11, "HUD label font below the 11 px type floor: %s (%d)" % [l.name, font_size(l)])
		# Reset for next viewport.
		hud.active_vehicle = null
		hud._update_warnings(0.0)
		hud.active_hint = ""
		hud.hint_panel.visible = false
		hud.set_hints_in_pro(false)
		hud.set_hud_mode("simple")
		await process_frame

	if tc != null and tc.has_method("set_force_visible"):
		tc.set_force_visible(false)
	SettingsStore.delete_file()
	SettingsStore.reload()
	main.queue_free()
	await process_frame
	await tick(2)
	print("HUD_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
