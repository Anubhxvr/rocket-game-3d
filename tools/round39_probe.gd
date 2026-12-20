extends SceneTree
## Round 39 baseline / after probe (headless, read-only).
## Measures:
##  - the five Round 39 defect rects at 844x390;
##  - menu headless frame work (uncapped with --fixed-fps 60);
##  - the real-button launch path to a flying frame and launch_click -> mission_ready ms.
## Run:
##   R39_OUT=docs/round39_after.json XDG_DATA_HOME=/tmp/r39p \
##   godot --headless --fixed-fps 60 --path . --script tools/round39_probe.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const LoadingTraceScript = preload("res://scripts/loading_trace.gd")
const FlightHudScript = preload("res://scripts/flight_hud.gd")
const DesignScript = preload("res://scripts/rocket_design.gd")

var _main: Node = null
var _out: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _r(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.01), snappedf(r.position.y, 0.01), snappedf(r.size.x, 0.01), snappedf(r.size.y, 0.01)]

func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x and a.end.x > b.position.x and a.position.y < b.end.y and a.end.y > b.position.y

func _frame_work(label: String, frames: int = 200) -> Dictionary:
	# Uncapped headless frame work, same method as Round 38 measure_hangar.gd.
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
	var mean := total / float(n)
	var med: float = float(samples[n / 2])
	var p95: float = float(samples[int(float(n) * 0.95)])
	return {"label": label, "frames": n, "mean_ms": snappedf(mean, 0.0001), "median_ms": snappedf(med, 0.0001), "p95_ms": snappedf(p95, 0.0001)}

func _hud_text_rect(hud_ctl, needle: String) -> Rect2:
	var fh = hud_ctl.flight_hud
	if fh == null:
		return Rect2()
	fh.queue_redraw()
	await process_frame
	await process_frame
	for it in fh.text_items:
		if str((it as Dictionary).get("text", "")) == needle:
			return (it as Dictionary).get("rect", Rect2())
	return Rect2()

func _rocket_nose_rect(gm) -> Rect2:
	var stack = gm.current_stack
	if stack == null or not is_instance_valid(stack):
		return Rect2()
	var cam = gm.camera_controller
	if cam == null or not is_instance_valid(cam):
		return Rect2()
	var nose = stack.find_child("NoseCone", true, false) as MeshInstance3D
	if nose == null or nose.mesh == null:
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
	var tb := Time.get_ticks_msec()
	while not boot.boot_ok and not (boot.screen != null and boot.screen.error_active):
		if Time.get_ticks_msec() - tb > 120000:
			_out["boot"] = "timeout"
			_finish(1)
			return
		await process_frame
	_out["boot_ok"] = bool(boot.boot_ok)
	_out["godot"] = str(Engine.get_version_info().get("string", ""))
	_main = boot.main_node
	var menu = _main.get_node("UI/Menu")
	var gm = _main.get_node("GameManager")
	for i in 240:
		if bool(menu._hidden_prebuild_done):
			break
		await process_frame
		await process_frame
	await _frames(10)

	# ---------------- Defect 5: title rows + pause target sizes
	var title = menu.get_node("TitleScreen")
	var r18 = menu._r18_title
	var row_vis: Array = []
	var row_hit: Array = []
	if r18 != null:
		for i in range(1, mini(3, r18.rows.size())):
			var rb := r18.rows[i] as Button
			row_hit.append(rb.get_global_rect())
			var sb := rb.get_theme_stylebox("hover") as StyleBoxFlat
			var vis_r: Rect2 = rb.get_global_rect()
			if sb != null:
				vis_r = Rect2(vis_r.position.x - sb.expand_margin_left, vis_r.position.y - sb.expand_margin_top,
					vis_r.size.x + sb.expand_margin_left + sb.expand_margin_right, vis_r.size.y + sb.expand_margin_top + sb.expand_margin_bottom)
			row_vis.append(vis_r)
	_out["title_row_hit_before"] = [_r(row_hit[0]), _r(row_hit[1])] if row_hit.size() > 1 else []
	_out["title_row_visible_before"] = [_r(row_vis[0]), _r(row_vis[1])] if row_vis.size() > 1 else []
	_out["title_primary_text"] = str(r18.btn_launch.text) if r18 != null and r18.btn_launch != null else ""
	var title_row_texts: Array = []
	if r18 != null:
		for b in r18.rows:
			title_row_texts.append(str((b as Button).text))
	_out["title_rows_text"] = title_row_texts

	# ---------------- Menu frame work: Title
	_out["frame_title"] = await _frame_work("title")

	# ---------------- Defect 1: Campaign top bar brand vs Back
	# Path used by the screenshot tools (tools/capture_ui_screenshots.gd, old gate): _open_campaign("") from title.
	menu._open_campaign("")
	await _frames(8)
	var r22 = menu._r22_campaign
	var back_r: Rect2 = r22.top_bar.btn_back.get_global_rect() if r22 != null and r22.top_bar != null else Rect2()
	var brand_r := Rect2()
	var brand_vis := false
	if r18 != null and r18.brand != null:
		brand_vis = r18.brand.is_visible_in_tree()
		brand_r = r18.brand.get_global_rect()
	_out["campaign_topbar_back_before"] = _r(back_r)
	_out["campaign_topbar_brand_before"] = _r(brand_r) if brand_vis else []
	_out["campaign_topbar_brand_visible_before"] = brand_vis
	_out["campaign_topbar_overlap_before"] = brand_vis and _overlap(brand_r, back_r)
	_out["frame_campaign"] = await _frame_work("campaign")
	menu._close_campaign_view()
	await _frames(2)
	menu._close_mission_control_to_title()
	await _frames(3)
	# Real Title Campaign button path
	_out["title_campaign_button_present"] = menu.btn_campaign_title != null and menu.btn_campaign_title.is_visible_in_tree() and menu.btn_campaign_title.text != ""
	menu._on_campaign_title_pressed()
	await _frames(8)
	var brand_vis_btn: bool = r18 != null and r18.brand != null and bool(r18.brand.is_visible_in_tree())
	_out["campaign_topbar_brand_visible_button_path"] = brand_vis_btn
	menu._close_campaign_view()
	await _frames(2)
	menu._close_mission_control_to_title()
	await _frames(4)

	# ---------------- Defect 2: Mission Control campaign strip
	menu._open_mission_control()
	await _frames(8)
	var r21 = menu._r21_mc
	if r21 != null:
		var tag_r: Rect2 = r21.lbl_campaign_tag.get_global_rect()
		var count_r: Rect2 = r21.lbl_campaign_count.get_global_rect()
		var btn_r: Rect2 = r21.btn_campaign.get_global_rect()
		var tag_f: Font = r21.lbl_campaign_tag.get_theme_font("font")
		var count_f: Font = r21.lbl_campaign_count.get_theme_font("font")
		var btn_f: Font = r21.btn_campaign.get_theme_font("font")
		var tag_tw: float = tag_f.get_string_size(r21.lbl_campaign_tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, r21.lbl_campaign_tag.get_theme_font_size("font_size")).x if tag_f != null else 0.0
		var count_tw: float = count_f.get_string_size(r21.lbl_campaign_count.text, HORIZONTAL_ALIGNMENT_LEFT, -1, r21.lbl_campaign_count.get_theme_font_size("font_size")).x if count_f != null else 0.0
		var btn_tw: float = btn_f.get_string_size(r21.btn_campaign.text, HORIZONTAL_ALIGNMENT_LEFT, -1, r21.btn_campaign.get_theme_font_size("font_size")).x if btn_f != null else 0.0
		var tag_ink := Rect2(tag_r.position, Vector2(tag_tw, tag_r.size.y))
		var count_ink := Rect2(count_r.position, Vector2(count_tw, count_r.size.y))
		if int(r21.lbl_campaign_count.horizontal_alignment) == int(HORIZONTAL_ALIGNMENT_RIGHT):
			count_ink = Rect2(Vector2(count_r.end.x - count_tw, count_r.position.y), Vector2(count_tw, count_r.size.y))
		var btn_ink := Rect2(btn_r.position + Vector2((btn_r.size.x - btn_tw) * 0.5, 0.0), Vector2(btn_tw, btn_r.size.y))
		_out["mc_strip_before"] = {
			"panel": _r(r21.campaign_panel.get_global_rect()),
			"tag": _r(tag_r), "count": _r(count_r), "button": _r(btn_r),
			"tag_ink": _r(tag_ink), "count_ink": _r(count_ink), "button_ink": _r(btn_ink),
			"texts": [str(r21.lbl_campaign_tag.text), str(r21.lbl_campaign_count.text), str(r21.btn_campaign.text)],
		}
		# The four things the owner saw in the strip row: tag ink, count ink, count box, button box.
		var items4 := [tag_ink, count_ink, btn_ink, btn_r]
		var pairs := 0
		for a in range(items4.size()):
			for b in range(a + 1, items4.size()):
				if _overlap(items4[a], items4[b]):
					pairs += 1
		_out["mc_strip_overlap_pairs_before"] = pairs
	_out["frame_mc"] = await _frame_work("mission_control")
	menu._close_mission_control_to_title()
	await _frames(4)

	# ---------------- Real launch path to flight (and defects 3 and 4)
	DesignScript.default_design()
	menu.show_title(true)
	await _frames(4)
	var launch_click_usec := 0
	var path_steps: Array = []
	# Title -> Build (real primary button handler)
	var title_btn = r18.btn_launch if r18 != null else null
	var opened_hangar := false
	if title_btn != null and title_btn.is_visible_in_tree() and title_btn.text.to_upper().contains("BUILD"):
		title_btn.pressed.emit()
		path_steps.append("title:" + str(title_btn.text))
		await _frames(6)
		opened_hangar = menu._agency != null and menu._agency.visible
	else:
		# Old code: Title -> Campaign -> FLY
		if menu.btn_campaign_title != null:
			menu.btn_campaign_title.pressed.emit()
			path_steps.append("title:campaign")
			await _frames(8)
		var r22b = menu._r22_campaign
		if r22b != null and r22b.rows.size() > 0:
			r22b.rows[0].pressed.emit()
			await _frames(2)
			path_steps.append("campaign:step1")
		opened_hangar = false
	if opened_hangar:
		var agency = menu._agency
		if agency != null and agency.has_method("skip_transition"):
			agency.skip_transition()
		await _frames(4)
		var lbtn = agency.launch_button()
		if lbtn != null:
			path_steps.append("hangar:" + str(lbtn.text))
			LoadingTraceScript.mark("path_launch_button")
			lbtn.pressed.emit()
		await _frames(4)
	else:
		var r22c = menu._r22_campaign
		if r22c != null and r22c.btn_primary != null:
			path_steps.append("campaign:" + str(r22c.btn_primary.text))
			r22c.btn_primary.pressed.emit()
		await _frames(2)
	# New flow: launch sheet pick + Launch
	var sheet = menu.get("_launch_sheet")
	if sheet != null and is_instance_valid(sheet) and sheet.visible:
		path_steps.append("launch_sheet_open")
		var wb = sheet.world_buttons.get(sheet.selected_planet, null) if sheet.get("world_buttons") != null else null
		if wb != null and sheet.selected_planet != "earth":
			wb.pressed.emit()
			path_steps.append("sheet_world:" + str(sheet.selected_planet))
		elif sheet.world_buttons.has("earth"):
			sheet.world_buttons["earth"].pressed.emit()
			path_steps.append("sheet_world:earth")
		await _frames(2)
		_out["launch_sheet_visible_at_launch"] = true
		if sheet.btn_launch != null:
			path_steps.append("sheet:" + str(sheet.btn_launch.text))
			LoadingTraceScript.mark("path_sheet_launch")
			launch_click_usec = Time.get_ticks_usec()
			sheet.btn_launch.pressed.emit()
		_out["launch_sheet_rects_at_launch"] = sheet.measure_rects() if sheet.has_method("measure_rects") else {}
	await _frames(1)
	if launch_click_usec == 0:
		launch_click_usec = Time.get_ticks_usec()
	var t_wait := Time.get_ticks_msec()
	var active_frame := -1
	var frames_waited := 0
	while not (bool(gm.is_game_active) and menu.get("_launch_screen") == null):
		frames_waited += 1
		if Time.get_ticks_msec() - t_wait > 15000:
			break
		await process_frame
	if bool(gm.is_game_active):
		await process_frame
		active_frame = Time.get_ticks_msec() - t_wait
	_out["path_steps"] = path_steps
	_out["path_active"] = bool(gm.is_game_active)
	_out["path_frames_waited"] = frames_waited
	_out["path_wall_ms_from_launch_click"] = active_frame
	var click_ms := -1.0
	var ready_ms := -1.0
	for e in LoadingTraceScript.events:
		var ev := str((e as Dictionary).get("event", ""))
		if ev == "launch_click" and click_ms < 0.0:
			click_ms = float((e as Dictionary).get("t_ms", 0.0))
		if ev == "mission_ready" and click_ms >= 0.0 and ready_ms < 0.0:
			ready_ms = float((e as Dictionary).get("t_ms", 0.0))
	if click_ms >= 0.0 and ready_ms >= 0.0:
		_out["launch_click_to_mission_ready_ms"] = snappedf(ready_ms - click_ms, 0.001)
	_out["stack_builds"] = int(gm.stack_spawn_count)

	if bool(gm.is_game_active):
		# ---------------- Defect 3: AUTOMATIC LAUNCH label vs rocket nose (countdown frame)
		var hud_ctl = gm.hud_controller
		var cd: bool = hud_ctl != null and hud_ctl.countdown_active()
		_out["countdown_active"] = cd
		if cd:
			var label_r: Rect2 = await _hud_text_rect(hud_ctl, "AUTOMATIC LAUNCH")
			var nose_r: Rect2 = _rocket_nose_rect(gm)
			_out["flight_label_before"] = _r(label_r)
			_out["flight_nose_before"] = _r(nose_r)
			_out["flight_label_nose_overlap_before"] = _overlap(label_r, nose_r)
			if hud_ctl.flight_hud != null:
				_out["pause_hit_rect"] = _r(hud_ctl.flight_hud.control_rect("pause"))
				var top: Dictionary = hud_ctl.flight_hud.zones.get("top_rects", {})
				_out["pause_visible_rect"] = _r((top.get("pause_v", Rect2()) as Rect2).grow(0.0)) if top.has("pause_v") else []
		# ---------------- Defect 4: vacuum sky hard edge (Earth at 34 km, gate "vacuum" moment)
		var stack = gm.current_stack
		if stack != null and is_instance_valid(stack):
			stack.freeze = true
			stack.linear_velocity = Vector3.ZERO
			stack.angular_velocity = Vector3.ZERO
			stack.global_position = Vector3(0.0, 34000.0, 0.0)
			if stack.get("altitude_asl") != null:
				stack.set("altitude_asl", 34000.0)
			if stack.get("current_throttle") != null:
				stack.set("current_throttle", 0.85)
			var cam2 = gm.camera_controller
			if cam2 != null and cam2.has_method("set_target_vehicle"):
				cam2.set_target_vehicle(stack, "Stack")
			await _frames(10)
			var ground = _main.get_node_or_null("World/LaunchSite/Terrain/Ocean")
			var grid_radius: float = float(ground.get("grid_radius")) if ground != null and ground.get("grid_radius") != null else 0.0
			var horizon_m: float = sqrt(2.0 * 6371000.0 * 34000.0 + 34000.0 * 34000.0)
			var globe_visible: bool = false
			var globe_sphere = null
			if gm.planet_visual != null and is_instance_valid(gm.planet_visual):
				globe_sphere = gm.planet_visual.get_sphere_node() if gm.planet_visual.has_method("get_sphere_node") else null
				globe_visible = globe_sphere != null and bool(globe_sphere.is_visible_in_tree())
			var sel_alt: float = float(gm.selected_vehicle.altitude_asl) if gm.selected_vehicle != null and is_instance_valid(gm.selected_vehicle) else -1.0
			var ground_vis: bool = ground != null and bool(ground.is_visible_in_tree())
			var covered_expected: bool = gm.globe_covered_by_ground(6371000.0, 34000.0, float(grid_radius)) if gm.has_method("globe_covered_by_ground") else false
			var fov_rad: float = deg_to_rad(float(cam2.fov)) if cam2 != null else deg_to_rad(70.0)
			var px_per_rad: float = (390.0 * 0.5) / tan(fov_rad * 0.5)
			_out["vacuum_sky"] = {
				"grid_radius_m": snappedf(grid_radius, 0.1),
				"horizon_m": snappedf(horizon_m, 0.1),
				"grid_horizon_ratio": snappedf(grid_radius / maxf(horizon_m, 1.0), 0.001),
				"globe_sphere_visible": globe_visible,
				"selected_alt": snappedf(sel_alt, 0.1),
				"ground_visible": ground_vis,
				"covered_expected_34km": covered_expected,
				"px_per_rad": snappedf(px_per_rad, 0.01),
			}
			var shader_src := FileAccess.get_file_as_string("res://assets/atmosphere.gdshader")
			var below_cut := 0.06
			var star_cut := 0.03
			for ln in shader_src.split("\n"):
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
			_out["vacuum_sky"]["below_horizon_cut_rad"] = below_cut
			_out["vacuum_sky"]["below_horizon_band_px"] = snappedf(below_cut * px_per_rad, 0.1)
			_out["vacuum_sky"]["star_under_horizon_cut_rad"] = star_cut
			_out["vacuum_sky"]["star_under_horizon_band_px"] = snappedf(star_cut * px_per_rad, 0.1)
		gm.return_to_menu()
		await _frames(6)

	# ---------------- Launch sheet layout (new flow) at 844x390
	var sheet2 = menu.get("_launch_sheet")
	if sheet2 != null and is_instance_valid(sheet2):
		menu.open_launch_sheet("earth_orbit_01", "title")
		await _frames(6)
		_out["launch_sheet_rects"] = sheet2.measure_rects() if sheet2.has_method("measure_rects") else {}
		if sheet2.has_method("measure_frame_work"):
			pass
		_out["frame_launch_sheet"] = await _frame_work("launch_sheet")
		menu._close_launch_sheet()
		await _frames(3)
	_out["menu_frame_work"] = [_out.get("frame_title", {}), _out.get("frame_mc", {}), _out.get("frame_campaign", {}), _out.get("frame_launch_sheet", {})]
	_finish(0)

func _finish(code: int) -> void:
	var txt := JSON.stringify(_out, "  ")
	var path := OS.get_environment("R39_OUT")
	if path != "":
		var fa := FileAccess.open(path, FileAccess.WRITE)
		if fa != null:
			fa.store_string(txt)
			fa.close()
	print("R39_PROBE_BEGIN")
	print(txt)
	print("R39_PROBE_END")
	quit(code)
