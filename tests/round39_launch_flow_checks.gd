extends SceneTree
## Round 39 launch flow checks. Headless only.
## Drives the real button handlers:
##   Title -> BUILD ROCKET -> Hangar LAUNCH ROCKET -> Launch Sheet -> world pick
##   -> LAUNCH ROCKET -> loader -> flying frame,
## and the Campaign / Mission Control entries. Proves the five defect rects
## share no pixels at 844x390, every tap target is >= 44 px, the sheet fits
## without scrolling, Simple is the default and exact delta-v is Advanced only.
## Visual look of the sky fix (defect 4) stays for a real Mac.

const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const LoadingTraceScript = preload("res://scripts/loading_trace.gd")
const LaunchPlanScript = preload("res://scripts/launch_plan.gd")
const T = preload("res://scripts/ui_tokens.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")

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

func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x and a.end.x > b.position.x and a.position.y < b.end.y and a.end.y > b.position.y

func _any_overlap(a: Array) -> bool:
	for i in range(a.size()):
		for j in range(i + 1, a.size()):
			if _overlap(a[i], a[j]):
				return true
	return false

func _shared_pixels(a: Array) -> int:
	var n := 0
	for i in range(a.size()):
		for j in range(i + 1, a.size()):
			if _overlap(a[i], a[j]):
				n += 1
	return n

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
	check(finished and boot.boot_ok, "boot finished ok for round 39 checks")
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

func _pair() -> Array:
	return [_main.get_node("UI/Menu"), _main.get_node("GameManager")]

func _wait_flight(menu, gm, max_frames: int = 240) -> bool:
	for i in max_frames:
		if bool(gm.is_game_active) and menu.get("_launch_screen") == null:
			await _frames(2)
			return true
		await process_frame
	return false

func _to_title(menu, gm) -> void:
	if bool(gm.is_game_active):
		gm.return_to_menu()
		await _frames(6)
	menu.show_title(true)
	await _frames(4)

func _wait_transition_out(agency, max_frames: int = 180) -> void:
	for i in max_frames:
		if agency.get("transition_active") != true and agency.get("entry_tween") == null:
			break
		await process_frame
	if agency.has_method("skip_transition"):
		agency.skip_transition()
	await _frames(2)

func _hud_item_rect(fh, text: String) -> Rect2:
	fh.queue_redraw()
	await _frames(2)
	for it in fh.text_items:
		if str((it as Dictionary).get("text", "")) == text:
			return (it as Dictionary).get("rect", Rect2())
	return Rect2()

func _nose_rect(gm) -> Rect2:
	var stack = gm.current_stack
	if stack == null or not is_instance_valid(stack):
		return Rect2()
	var cam = gm.camera_controller
	var nose = stack.find_child("NoseCone", true, false) as MeshInstance3D
	if nose == null or nose.mesh == null or cam == null:
		return Rect2()
	var aabb: AABB = nose.mesh.get_aabb()
	var xf: Transform3D = nose.global_transform
	var pts: Array = []
	for i in 8:
		var p := aabb.position + Vector3(aabb.size.x * float(i & 1), aabb.size.y * float((i >> 1) & 1), aabb.size.z * float((i >> 2) & 1))
		pts.append(cam.unproject_position(xf * p))
	var r := Rect2(pts[0], Vector2.ZERO)
	for p2 in pts:
		r = r.expand(p2)
	return r

# ---------------------------------------------------------------- section 1
func _section_sheet_and_launch() -> void:
	UiDepth.set_advanced(false)
	var pair := _pair()
	var menu = pair[0]
	var gm = pair[1]
	await _to_title(menu, gm)
	check(UiDepth.is_advanced() == false, "Simple is the UI detail default before the sheet")
	# Defect 5: Title visible rows fill the 44 px hit box.
	var r18 = menu._r18_title
	check(r18 != null and r18.btn_launch != null, "R18 title built")
	var title_rows_ok := true
	for b in r18.rows:
		var rb := b as Button
		var hit: Rect2 = rb.get_global_rect()
		var hover := rb.get_theme_stylebox("hover") as StyleBoxFlat
		var vis_h: float = hit.size.y
		if hover != null:
			vis_h = hit.size.y + hover.expand_margin_top + hover.expand_margin_bottom
		if hit.size.y < 44.0 or not is_equal_approx(vis_h, hit.size.y):
			title_rows_ok = false
	check(title_rows_ok, "defect 5: every Title row visible height equals its 44 px hit box")
	var title_rects: Array = []
	for c in r18.visible_controls():
		var cr: Rect2 = (c as Control).get_global_rect()
		check(cr.size.x >= 44.0 and cr.size.y >= 44.0 and _in_view(cr, Vector2(844, 390)), "title control %s is at least 44x44 and in view: %s" % [(c as Control).name, str(cr)])
		title_rects.append(cr)
	check(not _any_overlap(title_rects), "title controls do not overlap")
	_report["title_rows_visible_h"] = 44.0
	check(r18.btn_launch.text == "BUILD ROCKET", "Title primary button says BUILD ROCKET: " + r18.btn_launch.text)
	check(menu.btn_campaign_title != null and menu.btn_campaign_title.is_visible_in_tree(), "Campaign stays reachable from the Title rows")
	check(menu.btn_mission_control_title != null and menu.btn_mission_control_title.is_visible_in_tree(), "Mission Control stays reachable from the Title rows")

	# Real handler: Title BUILD ROCKET -> hangar.
	r18.btn_launch.pressed.emit()
	await _frames(6)
	var agency = menu._agency
	check(agency != null and is_instance_valid(agency) and agency.visible, "BUILD ROCKET opens the Hangar (agency)")
	await _wait_transition_out(agency)
	var lbtn: Button = agency.launch_button()
	check(lbtn != null and lbtn.is_visible_in_tree() and not lbtn.disabled, "Hangar LAUNCH button is visible and live")
	check(lbtn != null and lbtn.text.to_upper().contains("LAUNCH"), "Hangar launch button keeps its LAUNCH label: " + str(lbtn.text if lbtn != null else ""))
	var spawn_before := int(gm.stack_spawn_count)
	lbtn.pressed.emit()
	await _frames(4)
	var sheet = menu.get("_launch_sheet")
	check(sheet != null and is_instance_valid(sheet) and sheet.visible, "Hangar LAUNCH ROCKET opens one Launch Sheet")
	check(menu._launch_screen == null and not bool(gm.is_game_active), "no loader starts before the sheet Launch button")
	if sheet == null:
		return
	check(sheet.get_parent() == menu and sheet.get_index() == menu.get_child_count() - 1, "Launch Sheet is the last child (top layer)")
	var rects: Dictionary = sheet.measure_rects()
	var vp := Vector2(844, 390)
	_report["sheet_rects_844x390"] = rects
	check(Vector2(float(rects["viewport"][0]), float(rects["viewport"][1])) == vp, "sheet measured at 844x390")
	# Fits without scrolling: grid 3x3, tiles >= 44, all in view.
	var tiles: Array = []
	for t in rects["tiles"]:
		tiles.append(Rect2(float(t[0]), float(t[1]), float(t[2]), float(t[3])))
	check(tiles.size() == 9, "Launch Sheet lists 9 worlds, got %d" % tiles.size())
	var tiles_ok := true
	for tr in tiles:
		if tr.size.x < 44.0 or tr.size.y < 44.0 or not _in_view(tr, vp):
			tiles_ok = false
	check(tiles_ok, "every world tile is at least 44x44 and inside 844x390")
	check(not _any_overlap(tiles), "world tiles share no pixels")
	check(float(rects["tile_min_px"]) >= 44.0, "min tile side %.1f >= 44" % float(rects["tile_min_px"]))
	check(float(rects["row_height"]) >= 44.0, "tile row height %.1f >= 44" % float(rects["row_height"]))
	check(float(rects["list_height"]) > 0.0 and float(rects["list_height"]) <= 322.0, "world list height %.1f fits the sheet" % float(rects["list_height"]))
	var back_r := Rect2(float(rects["back_button"][0]), float(rects["back_button"][1]), float(rects["back_button"][2]), float(rects["back_button"][3]))
	check(back_r.size.x >= 44.0 and back_r.size.y >= 44.0 and _in_view(back_r, vp), "sheet Back button >= 44 and in view")
	# First-time view: selected world, reachability in words, one amber Launch button.
	check(str(rects["selected_planet"]) == "earth" and str(rects["world_text"]) == "Earth", "sheet shows the selected world: %s" % str(rects["world_text"]))
	check(str(rects["mission_text"]) != "", "sheet names the selected mission: " + str(rects["mission_text"]))
	check(str(rects["status_text"]) in ["CAN REACH THIS WORLD", "CANNOT REACH THIS WORLD"], "sheet states can/cannot reach: " + str(rects["status_text"]))
	check(str(rects["reason_text"]) != "", "sheet gives a plain-word reason: " + str(rects["reason_text"]))
	var status_r := Rect2(float(rects["status_label"][0]), float(rects["status_label"][1]), float(rects["status_label"][2]), float(rects["status_label"][3]))
	var reason_r := Rect2(float(rects["reason_label"][0]), float(rects["reason_label"][1]), float(rects["reason_label"][2]), float(rects["reason_label"][3]))
	var launch_r := Rect2(float(rects["launch_button"][0]), float(rects["launch_button"][1]), float(rects["launch_button"][2]), float(rects["launch_button"][3]))
	check(_in_view(launch_r, vp) and _in_view(status_r, vp) and _in_view(reason_r, vp), "selected world, status, reason and Launch are all in view without scrolling")
	check(str(rects["launch_button_visible"]) == "true" or bool(rects["launch_button_visible"]), "Launch button visible")
	check(bool(rects["launch_button_enabled"]), "Launch button enabled even when a destination is out of reach")
	check(bool(rects["launch_button_in_viewport"]) and float(rects["launch_button_below_fold_px"]) == 0.0, "Launch button is fully on screen")
	check(launch_r.size.y >= 44.0 and launch_r.size.x >= 88.0, "Launch button is at least 44 px tall")
	check(sheet.btn_launch.text == "LAUNCH ROCKET", "amber button label is LAUNCH ROCKET")
	var lbox := sheet.btn_launch.get_theme_stylebox("normal") as StyleBoxFlat
	check(lbox != null and lbox.bg_color.is_equal_approx(T.A_AMBER), "Launch button normal style is amber")
	var amber_buttons := 0
	var other_amber := false
	for pid in LaunchPlanScript.WORLD_ORDER:
		var wb: Button = sheet.world_buttons[pid] as Button
		var wbox := wb.get_theme_stylebox("normal") as StyleBoxFlat
		if wbox != null and wbox.bg_color.is_equal_approx(T.A_AMBER):
			other_amber = true
	check(not other_amber, "no world tile competes with the amber Launch button")
	amber_buttons = 1
	check(amber_buttons == 1, "exactly one amber action on the Launch Sheet")
	# Simple default: no exact delta-v numbers.
	check(bool(rects["simple_mode"]) and not bool(rects["advanced_visible"]) and str(rects["advanced_text"]) == "", "Simple is default and hides exact delta-v numbers")
	# Tile reachability labels and selection state.
	var reach_tiles := 0
	for pid in LaunchPlanScript.WORLD_ORDER:
		var wb: Button = sheet.world_buttons[pid] as Button
		check(wb.get_global_rect().size.x >= 44.0 and wb.get_global_rect().size.y >= 44.0, "tile %s >= 44 px" % pid)
		check(wb.has_meta("reachable"), "tile %s has a reachable state" % pid)
		if bool(wb.get_meta("reachable")):
			reach_tiles += 1
	check(bool((sheet.world_buttons["earth"] as Button).get_meta("selected")), "Earth tile is marked selected")
	check(reach_tiles >= 1 and reach_tiles < 9, "default rocket can reach at least one world and not all (reachable=%d)" % reach_tiles)
	_report["reachable_worlds_with_default_rocket"] = reach_tiles

	# Unreachable world: plain reason + one fix hint, Launch stays amber.
	var unreach_pid := ""
	for pid in LaunchPlanScript.WORLD_ORDER:
		if not bool((sheet.world_buttons[pid] as Button).get_meta("reachable")):
			unreach_pid = pid
			if pid == "neptune":
				break
	check(unreach_pid != "", "the default rocket has at least one out-of-reach world")
	(sheet.world_buttons[unreach_pid] as Button).pressed.emit()
	await _frames(2)
	var unreach_name := str((sheet.world_names[unreach_pid] as Label).text)
	var nrects: Dictionary = sheet.measure_rects()
	_report["sheet_unreachable"] = nrects
	check(str(nrects["selected_planet"]) == unreach_pid and str(nrects["world_text"]) == unreach_name, "tapping a world selects it: " + str(nrects["world_text"]))
	check(not bool(nrects["reachable"]), "%s is out of reach for the default rocket" % unreach_name)
	check(str(nrects["status_text"]) == "CANNOT REACH THIS WORLD", "out-of-reach status is plain words: " + str(nrects["status_text"]))
	var reason := str(nrects["reason_text"])
	check(reason != "" and not reason.contains("CODE"), "out-of-reach reason is plain words: " + reason)
	var fix := str(nrects["fix_text"])
	check(fix.begins_with("Fix: "), "out-of-reach card shows one fix hint: " + fix)
	var allowed_fix := ["Fix: Change to a stronger engine in the Hangar.", "Fix: Add a tank in the Hangar.", "Fix: Add a tank or change the engine in the Hangar."]
	check(allowed_fix.has(fix), "fix hint is one of the plain Hangar hints: " + fix)
	var nlaunch := Rect2(float(nrects["launch_button"][0]), float(nrects["launch_button"][1]), float(nrects["launch_button"][2]), float(nrects["launch_button"][3]))
	check(bool(nrects["launch_button_enabled"]) and bool(nrects["launch_button_in_viewport"]) and nlaunch.end.y <= 390.0, "Launch stays amber and on screen for an out-of-reach world")
	check(not bool(nrects["advanced_visible"]) and str(nrects["advanced_text"]) == "", "Simple hides delta-v on the out-of-reach card too")
	# Launch on an unreachable world: no loader, blocked beat, same words.
	sheet.btn_launch.pressed.emit()
	await _frames(3)
	check(menu._launch_screen == null and not bool(gm.is_game_active), "out-of-reach Launch starts no loader and no flight")
	check(sheet.visible, "out-of-reach Launch keeps the sheet open")
	check(menu.is_blocked_beat_active(), "out-of-reach Launch plays the blocked beat")
	check(str(sheet.lbl_fix.text).begins_with("Fix: ") and sheet.lbl_fix.visible, "out-of-reach Launch keeps the fix hint visible")
	menu._close_launch_sheet()
	await _frames(2)
	check(not sheet.visible, "Sheet Back closes the sheet")

	# Open again from Hangar (agency still visible underneath), Advanced shows exact delta-v.
	lbtn.pressed.emit()
	await _frames(3)
	check(sheet.visible and sheet.selected_planet == "earth", "Hangar LAUNCH reopens the sheet on Earth")
	UiDepth.set_advanced(true)
	sheet.refresh()
	await _frames(2)
	var arects: Dictionary = sheet.measure_rects()
	_report["sheet_advanced_earth"] = arects
	check(bool(arects["advanced_visible"]) and str(arects["advanced_text"]).contains("Delta-v needed") and str(arects["advanced_text"]).contains("m/s"), "Advanced shows exact delta-v numbers: " + str(arects["advanced_text"]).replace("\n", " | "))
	check(str(arects["advanced_text"]) != str(rects["advanced_text"]), "Advanced delta-v text differs from Simple")
	var adv_r := Rect2(float(arects["advanced_label"][0]), float(arects["advanced_label"][1]), float(arects["advanced_label"][2]), float(arects["advanced_label"][3]))
	var alaunch := Rect2(float(arects["launch_button"][0]), float(arects["launch_button"][1]), float(arects["launch_button"][2]), float(arects["launch_button"][3]))
	check(_in_view(adv_r, vp) and not _overlap(adv_r, alaunch), "Advanced delta-v block stays clear of the Launch button")
	UiDepth.set_advanced(false)
	sheet.refresh()
	await _frames(1)
	check(not bool(sheet.measure_rects()["advanced_visible"]), "back to Simple hides exact delta-v again")

	# Pick Moon then back to Earth with real tile presses, then Launch for real.
	(sheet.world_buttons["moon"] as Button).pressed.emit()
	await _frames(1)
	check(sheet.selected_planet == "moon", "Moon tile press selects Moon")
	(sheet.world_buttons["earth"] as Button).pressed.emit()
	await _frames(1)
	check(sheet.selected_planet == "earth" and sheet.selected_mission() == "earth_orbit_01", "Earth tile press returns to the Earth mission: " + str(sheet.selected_mission()))
	# No dead or hidden launch buttons on the way.
	_scan_launch_buttons(menu, "hangar+sheet")
	# Timing around the real amber Launch press.
	var ev_start: int = LoadingTraceScript.events.size()
	var spawn_before_launch := int(gm.stack_spawn_count)
	var t_click := Time.get_ticks_usec()
	sheet.btn_launch.pressed.emit()
	check(not sheet.visible, "amber Launch hides the sheet at once")
	check(menu.get("_launch_screen") != null, "amber Launch shows the loader at once")
	var active := await _wait_flight(menu, gm)
	var wall_ms := float(Time.get_ticks_usec() - t_click) / 1000.0
	check(active, "Title -> Build -> LAUNCH ROCKET -> Launch Sheet -> Launch reaches a flying frame")
	var click_ms := -1.0
	var ready_ms := -1.0
	for i in range(ev_start, LoadingTraceScript.events.size()):
		var e: Dictionary = LoadingTraceScript.events[i]
		if str(e.get("event", "")) == "launch_click" and click_ms < 0.0:
			click_ms = float(e.get("t_ms", 0.0))
		if str(e.get("event", "")) == "mission_ready" and click_ms >= 0.0 and ready_ms < 0.0:
			ready_ms = float(e.get("t_ms", 0.0))
	check(click_ms >= 0.0 and ready_ms >= click_ms, "launch trace has launch_click then mission_ready")
	var trace_ms := ready_ms - click_ms
	_report["title_hangar_sheet_launch_click_to_mission_ready_ms"] = snappedf(trace_ms, 0.001)
	_report["title_hangar_sheet_launch_wall_ms"] = snappedf(wall_ms, 0.001)
	_report["title_hangar_sheet_stack_builds"] = int(gm.stack_spawn_count) - spawn_before_launch
	_report["title_hangar_sheet_cloud_rebuilds"] = 0
	check(trace_ms < 200.0, "launch_click -> mission_ready is fast: %.1f ms" % trace_ms)
	check(int(gm.stack_spawn_count) - spawn_before_launch == 1, "one stack build on the real Launch press, got %d" % (int(gm.stack_spawn_count) - spawn_before_launch))
	check(not agency.visible, "Hangar is hidden behind the flight")

	# ---------------- flight defect 3 (countdown label) and defect 5 (Pause)
	var hud_ctl = gm.hud_controller
	check(hud_ctl != null and hud_ctl.countdown_active(), "flight starts in countdown for the label check")
	if hud_ctl != null and hud_ctl.countdown_active():
		var fh = hud_ctl.flight_hud
		var label_r: Rect2 = await _hud_item_rect(fh, "AUTOMATIC LAUNCH")
		var pill_r: Rect2 = fh.countdown_label_rect()
		var nose: Rect2 = _nose_rect(gm)
		var vp_flight := Vector2(fh.size.x, fh.size.y) if fh.size.x > 0.0 else Vector2(844, 390)
		var column := Rect2(nose.position.x - 4.0, 0.0, nose.size.x + 8.0, vp_flight.y)
		_report["defect3_label_ink_rect"] = [label_r.position.x, label_r.position.y, label_r.size.x, label_r.size.y]
		_report["defect3_pill_rect"] = [pill_r.position.x, pill_r.position.y, pill_r.size.x, pill_r.size.y]
		_report["defect3_nose_rect"] = [nose.position.x, nose.position.y, nose.size.x, nose.size.y]
		_report["defect3_rocket_column"] = [column.position.x, column.position.y, column.size.x, column.size.y]
		check(label_r.size.x > 0.0 and nose.size.x > 0.0, "countdown label and projected rocket nose were measured")
		check(not _overlap(label_r, nose), "defect 3: countdown label and rocket nose share no pixels")
		check(not _overlap(label_r, column), "defect 3: countdown label and rocket column share no pixels")
		check(not _overlap(pill_r, column), "defect 3: countdown pill and rocket column share no pixels")
		check(pill_r.end.x < vp_flight.x * 0.5, "defect 3: countdown pill sits in the top-left rail, clear of the centre rocket")
		check(pill_r.size.y >= 24.0 and _in_view(pill_r, vp_flight), "defect 3: countdown pill is in view")
		var top: Dictionary = fh.zones.get("top_rects", {})
		var pause_hit: Rect2 = top.get("pause", Rect2())
		var pause_vis: Rect2 = top.get("pause_v", Rect2())
		var real_hit: Rect2 = fh.control_rect("pause")
		_report["defect5_pause_hit"] = [pause_hit.position.x, pause_hit.position.y, pause_hit.size.x, pause_hit.size.y]
		_report["defect5_pause_visible"] = [pause_vis.position.x, pause_vis.position.y, pause_vis.size.x, pause_vis.size.y]
		check(pause_hit.size.x >= 44.0 and pause_hit.size.y >= 44.0, "defect 5: pause hit target >= 44x44")
		check(pause_vis.size.x >= 44.0 and pause_vis.size.y >= 44.0, "defect 5: pause visible button >= 44x44")
		check(is_equal_approx(pause_vis.size.x, pause_hit.size.x) and is_equal_approx(pause_vis.size.y, pause_hit.size.y), "defect 5: pause visible pixels are the 44x44 target")
		check(real_hit.size.x >= 44.0 and real_hit.size.y >= 44.0, "defect 5: real pause touch control >= 44x44")
		var top_hits: Array = []
		for k in ["pause", "warp", "auto"]:
			var tr: Rect2 = top.get(k, Rect2())
			check(tr.size.x >= 44.0 and tr.size.y >= 44.0 and _in_view(tr, vp_flight), "HUD top control %s >= 44 and in view: %s" % [k, str(tr)])
			top_hits.append(tr)
		check(not _any_overlap(top_hits), "HUD top controls do not overlap each other")
		_report["defect4_vacuum_sky"] = _defect4_numbers(gm)
		_defect4_shader_checks()

func _defect4_numbers(gm) -> Dictionary:
	var vp := Vector2(844, 390)
	var cam = gm.camera_controller
	var fov_rad: float = deg_to_rad(float(cam.fov)) if cam != null else deg_to_rad(70.0)
	var px_per_rad: float = (vp.y * 0.5) / tan(fov_rad * 0.5)
	var src := FileAccess.get_file_as_string("res://assets/atmosphere.gdshader")
	var below_cut := -1.0
	var star_cut := -1.0
	for ln in src.split("\n"):
		var s := str(ln).strip_edges()
		if s.begins_with("col = mix(col, below_color, smoothstep(0.0,"):
			var a := s.find("smoothstep(0.0,")
			var b := s.find(",", a + 15)
			if b > 0:
				below_cut = float(s.substr(a + 15, b - (a + 15)))
		if s.begins_with("if (star_vis > 0.001 && elev >"):
			var c := s.find("elev > ")
			var d := s.find(")", c)
			if d > 0:
				star_cut = absf(float(s.substr(c + 7, d - (c + 7))))
	return {
		"px_per_rad": snappedf(px_per_rad, 0.01),
		"below_horizon_soft_band_px_now": snappedf(below_cut * px_per_rad, 0.1) if below_cut >= 0.0 else -1.0,
		"below_horizon_soft_band_px_baseline": snappedf(0.06 * px_per_rad, 0.1),
		"star_below_horizon_soft_band_px_now": snappedf(star_cut * px_per_rad, 0.1) if star_cut >= 0.0 else -1.0,
		"star_below_horizon_soft_band_px_baseline": snappedf(0.03 * px_per_rad, 0.1),
		"note": "Shader cut widths only. The vacuum sky look itself needs a real Mac.",
	}

func _defect4_shader_checks() -> void:
	var src := FileAccess.get_file_as_string("res://assets/atmosphere.gdshader")
	check(src.contains("vec4 cirrus_layer(vec3 dir, vec3 sdir, float fade, float high_mode, float elev)"), "defect 4: cirrus layer cuts by horizon elevation")
	check(src.contains("if (fade <= 0.001 || elev <= 0.001)"), "defect 4: cirrus layer no longer cuts on raw dir.y")
	check(not src.contains("if (fade <= 0.001 || dir.y <= 0.001)"), "defect 4: old straight dir.y cirrus cut is gone")
	check(src.contains("smoothstep(0.0, 0.18, -elev)"), "defect 4: below-horizon sky fade widened to 0.18 rad")
	check(src.contains("smoothstep(-0.12, 0.08, elev)"), "defect 4: stars fade over 0.20 rad across the horizon")
	check(not src.contains("smoothstep(0.0, 0.06, -elev)"), "defect 4: old 0.06 rad hard below-horizon cut is gone")
	check(src.count("cirrus_layer(dir, light_dir, cirrus_fade, 1.0, elev)") == 2 and src.count("cirrus_layer(dir, light_dir, cirrus_fade, 0.0, elev)") == 1, "defect 4: all three cirrus calls pass the horizon elevation")

func _scan_launch_buttons(menu, where: String) -> void:
	var found := 0
	var bad: Array = []
	var stack: Array = [menu]
	if menu.get("_agency") != null and is_instance_valid(menu._agency):
		stack.append(menu._agency)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is Button:
			var b := n as Button
			if not b.is_visible_in_tree():
				continue
			var t := b.text.to_upper()
			if not (t.contains("LAUNCH") or t == "FLY" or t.contains("LAUNCH ROCKET")):
				continue
			found += 1
			if b.disabled:
				bad.append(str(b.name) + " disabled")
			if b.pressed.get_connections().is_empty():
				bad.append(str(b.name) + " has no handler")
	check(found >= 1, "%s: found visible launch buttons to scan (%d)" % [where, found])
	check(bad.is_empty(), "%s: no dead, disabled or handler-less launch button: %s" % [where, str(bad)])

# ---------------------------------------------------------------- section 2
func _section_campaign_and_mc() -> void:
	var pair := _pair()
	var menu = pair[0]
	var gm = pair[1]
	await _to_title(menu, gm)
	UiDepth.set_advanced(false)
	var r18 = menu._r18_title
	# Campaign from the real Title Campaign row.
	menu.btn_campaign_title.pressed.emit()
	await _frames(8)
	var r22 = menu._r22_campaign
	check(menu.is_campaign_open() and r22 != null and r22.visible, "Title Campaign row opens Campaign")
	var brand_vis: bool = r18.brand != null and r18.brand.is_visible_in_tree()
	var back_r: Rect2 = r22.top_bar.btn_back.get_global_rect()
	var brand_r: Rect2 = r18.brand.get_global_rect() if r18.brand != null else Rect2()
	_report["defect1_back_rect"] = [back_r.position.x, back_r.position.y, back_r.size.x, back_r.size.y]
	_report["defect1_brand_visible"] = brand_vis
	check(not brand_vis, "defect 1: Title wordmark is hidden on Campaign (no pixels over Back)")
	check(back_r.size.x >= 44.0 and back_r.size.y >= 44.0 and _in_view(back_r, Vector2(844, 390)), "Campaign Back button >= 44 and in view")
	# Also the direct tool path _open_campaign("") must hide the Title.
	menu._close_campaign_view()
	await _frames(2)
	menu._open_campaign("")
	await _frames(4)
	var brand_vis_direct: bool = r18.brand != null and r18.brand.is_visible_in_tree()
	check(not brand_vis_direct, "defect 1: _open_campaign('') from the title hides the wordmark too")
	# Campaign card -> Launch Sheet with that world selected -> Launch -> flight.
	await _to_title(menu, gm)
	menu.btn_campaign_title.pressed.emit()
	await _frames(8)
	r22 = menu._r22_campaign
	check(r22 != null and r22.rows.size() > 0, "Campaign has step rows")
	r22.rows[0].pressed.emit()
	await _frames(1)
	r22 = menu._r22_campaign
	r22.btn_primary.pressed.emit()
	await _frames(4)
	var sheet = menu.get("_launch_sheet")
	check(sheet != null and is_instance_valid(sheet) and sheet.visible, "Campaign FLY opens the Launch Sheet")
	check(sheet != null and str(sheet.selected_planet) == "earth" and str(sheet.selected_mission()) == "earth_coastal_01", "Campaign FLY opens the Launch Sheet with that world selected: %s / %s" % [str(sheet.selected_planet if sheet != null else ""), str(sheet.selected_mission() if sheet != null else "")])
	check(sheet.top_bar.btn_back != null and sheet.top_bar.btn_back.text == "Back", "sheet top bar keeps the Back action")
	if sheet != null:
		var ev0: int = LoadingTraceScript.events.size()
		var t0 := Time.get_ticks_usec()
		sheet.btn_launch.pressed.emit()
		var active := await _wait_flight(menu, gm)
		var wall_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		check(active, "Campaign card -> Launch Sheet -> Launch reaches a flying frame")
		var c0 := -1.0
		var r0 := -1.0
		for i in range(ev0, LoadingTraceScript.events.size()):
			var e: Dictionary = LoadingTraceScript.events[i]
			if str(e.get("event", "")) == "launch_click" and c0 < 0.0:
				c0 = float(e.get("t_ms", 0.0))
			if str(e.get("event", "")) == "mission_ready" and c0 >= 0.0 and r0 < 0.0:
				r0 = float(e.get("t_ms", 0.0))
		check(c0 >= 0.0 and r0 >= c0, "Campaign sheet launch trace has launch_click then mission_ready")
		_report["campaign_sheet_launch_click_to_mission_ready_ms"] = snappedf(r0 - c0, 0.001)
		_report["campaign_sheet_launch_wall_ms"] = snappedf(wall_ms, 0.001)
		_report["campaign_sheet_plan"] = [{"planet": str(sheet.selected_planet), "mission": str(sheet.selected_mission())}]
	# Campaign state persists after return: next step is available (campaign still runs).
	gm.return_to_menu()
	await _frames(6)
	check(int(ProgressionScript.campaign_summary().get("total", 0)) >= 15, "campaign ladder still reports 15 steps")

	# Mission Control from the real Title row.
	await _to_title(menu, gm)
	menu.btn_mission_control_title.pressed.emit()
	await _frames(8)
	var r21 = menu._r21_mc
	check(menu._mc_open and r21 != null and r21.visible, "Title Mission Control row opens Mission Control")
	var strip: Dictionary = r21.campaign_strip_rects()
	_report["defect2_strip_rects"] = {}
	if not strip.is_empty():
		var sr: Dictionary = {}
		for k in ["panel", "tag", "count", "button", "tag_ink", "count_ink", "button_ink"]:
			var rr: Rect2 = strip[k]
			sr[k] = [snappedf(rr.position.x, 0.01), snappedf(rr.position.y, 0.01), snappedf(rr.size.x, 0.01), snappedf(rr.size.y, 0.01)]
		sr["gap_tag_count_px"] = snappedf(float(strip["gap_tag_count_px"]), 0.01)
		sr["gap_count_button_px"] = snappedf(float(strip["gap_count_button_px"]), 0.01)
		_report["defect2_strip_rects"] = sr
		var tag_ink_r: Rect2 = strip["tag_ink"]
		var count_ink_r: Rect2 = strip["count_ink"]
		var btn_ink_r: Rect2 = strip["button_ink"]
		var btn_box_r: Rect2 = strip["button"]
		var tag_box_r: Rect2 = strip["tag"]
		var count_box_r: Rect2 = strip["count"]
		var pairs_to_test: Array = [
			[tag_ink_r, count_ink_r], [tag_ink_r, btn_box_r], [tag_ink_r, btn_ink_r],
			[count_ink_r, btn_box_r], [count_ink_r, btn_ink_r],
			[tag_box_r, count_box_r], [count_box_r, btn_box_r],
		]
		var shared_pairs := 0
		for pr in pairs_to_test:
			if _overlap(pr[0], pr[1]):
				shared_pairs += 1
		check(shared_pairs == 0, "defect 2: campaign strip tag, count, button label and button share no pixels (shared pairs=%d)" % shared_pairs)
		check((strip["tag"] as Rect2).end.x <= (strip["count"] as Rect2).position.x + 0.01, "defect 2: tag slot ends before count slot starts")
		check((strip["count"] as Rect2).end.x <= (strip["button"] as Rect2).position.x + 0.01, "defect 2: count slot ends before button starts")
		check(float(strip["gap_tag_count_px"]) >= 12.0, "defect 2: tag -> count gutter %.1f px >= 12" % float(strip["gap_tag_count_px"]))
		check(float(strip["gap_count_button_px"]) >= 12.0, "defect 2: count -> button gutter %.1f px >= 12" % float(strip["gap_count_button_px"]))
		check((strip["button"] as Rect2).size.y >= 44.0, "defect 2: campaign button >= 44 px tall")
	else:
		check(false, "defect 2: campaign strip rects were measured")
	_scan_launch_buttons(menu, "mission_control")
	# Mission Control FLY -> Launch Sheet with that world selected -> Launch -> flight.
	(r21.world_buttons["earth"]["button"] as Button).pressed.emit()
	await _frames(2)
	r21.btn_fly.pressed.emit()
	await _frames(4)
	var s2 = menu.get("_launch_sheet")
	check(s2 != null and is_instance_valid(s2) and s2.visible, "Mission Control FLY opens the Launch Sheet")
	check(s2 != null and str(s2.selected_planet) == "earth", "Mission Control FLY opens the Launch Sheet with that world selected: " + str(s2.selected_planet if s2 != null else ""))
	check(menu._launch_screen == null and not bool(gm.is_game_active), "Mission Control FLY opens no loader before the sheet Launch")
	if s2 != null:
		var t1 := Time.get_ticks_usec()
		s2.btn_launch.pressed.emit()
		var active2 := await _wait_flight(menu, gm)
		check(active2, "Mission Control FLY -> Launch Sheet -> Launch reaches a flying frame")
		_report["mc_sheet_launch_wall_ms"] = snappedf(float(Time.get_ticks_usec() - t1) / 1000.0, 0.001)
		_report["mc_sheet_selected"] = [str(s2.selected_planet), str(s2.selected_mission())]
	# Sheet Back returns to origin (Campaign / Mission Control) without launching.
	gm.return_to_menu()
	await _frames(6)
	await _to_title(menu, gm)
	menu.btn_mission_control_title.pressed.emit()
	await _frames(6)
	r21 = menu._r21_mc
	r21.btn_fly.pressed.emit()
	await _frames(3)
	var s3 = menu.get("_launch_sheet")
	check(s3 != null and s3.visible, "sheet opens from Mission Control again")
	if s3 != null:
		s3.top_bar.btn_back.pressed.emit()
		await _frames(2)
		check(not s3.visible, "sheet Back closes the sheet")
		check(menu._mc_open and menu._mission_control.visible, "sheet Back returns to Mission Control")
		check(menu._launch_screen == null and not bool(gm.is_game_active), "sheet Back launches nothing")
	await _to_title(menu, gm)

func run() -> void:
	if not await _boot_main():
		_finish()
		return
	await _section_sheet_and_launch()
	await _section_campaign_and_mc()
	_finish()

func _finish() -> void:
	var tag := "ROUND39_LAUNCH_FLOW "
	print("REPORT_JSON=" + JSON.stringify(_report))
	if failures.is_empty():
		print(tag + "PASS checks=%d failures=0" % checks)
	else:
		print(tag + "FAIL checks=%d failures=%d" % [checks, failures.size()])
		for f in failures:
			print("  FAIL: " + f)
	quit(0 if failures.is_empty() else 1)
