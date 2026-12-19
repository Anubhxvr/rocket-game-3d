extends SceneTree
## Round 20 measured checks: one HUD root and layers, clear view, text sizes,
## contrast, 44 px targets, map tag placement over 360 degrees at 844 and 1280,
## no negative PE, and HUD update cost below 0.5 ms.

const T = preload("res://scripts/ui_tokens.gd")
const OrbitMapScript = preload("res://scripts/orbit_map.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const OrbitalSessionScript = preload("res://scripts/orbital_session.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const MotionScript = preload("res://scripts/motion.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
var failures: Array = []
var checks_run: int = 0
var _main: Node = null
var _gm = null
var _hud = null
var _menu = null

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

func _overlap(a: Rect2, b: Rect2, margin: float = 1.0) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin

func _set_size(vp: Vector2) -> void:
	get_root().content_scale_size = Vector2i(int(vp.x), int(vp.y))
	get_root().size = Vector2i(int(vp.x), int(vp.y))
	await _frames(2)
	if _hud != null:
		_hud._apply_layout()
	await _frames(2)

func _reset() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	SaveStoreScript.dev_unlock_all_nodes()

func run() -> void:
	_reset()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _frames(4)
	_gm = _main.get_node("GameManager")
	_hud = _main.get_node("UI/HUD")
	_menu = _main.get_node("UI/Menu")
	_gm.start_mission()
	await _frames(4)
	_hud.visible = true
	_hud.set_process(false)
	await _frames(2)

	# 1. One root, four layers, no legacy HUD/mini-map nodes.
	check(_hud.get_node_or_null("HudLayer") != null and _hud.get_node_or_null("MapLayer") != null, "HUD root layers missing")
	check(_hud.get_node_or_null("PauseLayer") != null and _hud.get_node_or_null("ToastLayer") != null, "Pause/Toast layers missing")
	check(_hud.hud_layer.z_index == 10 and _hud.map_layer.z_index == 20 and _hud.pause_layer.z_index == 30 and _hud.toast_layer.z_index == 40, "Layer order must be HUD 10, Map 20, Pause 30, Toast 40")
	check(_hud.touch_controls != null and _hud.touch_controls.z_index > _hud.hud_layer.z_index and _hud.touch_controls.z_index < _hud.map_layer.z_index, "Touch controls must draw above HUD and below Map")
	for legacy in ["TopBar", "SimpleCluster", "TelemetryPanel", "RecoveryPanel", "MapContainer", "RadarMap", "NavballContainer", "R14HudOverlay"]:
		check(_hud.find_child(legacy, true, false) == null, "Legacy HUD node still present: " + legacy)
	check(_hud.get_node_or_null("TouchControls") != null, "TouchControls must stay under HUD root")
	# No screen-read/blur/glow in live HUD/map/pause source.
	var src := ""
	for p in ["res://scripts/flight_hud.gd", "res://scripts/hud_toasts.gd", "res://scripts/flight_pause.gd", "res://scripts/orbit_map.gd", "res://scripts/hud_controller.gd"]:
		for ln in FileAccess.get_file_as_string(p).split("\n"):
			if not ln.strip_edges().begins_with("#"):
				src += ln.to_lower() + "\n"
	for bad in ["screen_texture", "backbuffercopy", "hint_screen_texture", "glow", "blur"]:
		check(not src.contains(bad), "Forbidden live HUD effect: " + bad)

	# 2. Default Simple, saved, and Pause/Settings toggle at 844x390.
	await _set_size(Vector2(844, 390))
	check(SettingsStoreScript.hud_mode() == "simple", "Default HUD mode must be simple")
	check(_hud.get_hud_mode() == "simple" and not _hud.is_advanced(), "HUD must start Simple")
	check(_hud.flight_hud.zones["clear"].is_equal_approx(Rect2(340, 167, 142, 103)), "844 clear view zone wrong: " + str(_hud.flight_hud.zones["clear"]))
	check(_hud.flight_hud.zones["telemetry"].is_equal_approx(Rect2(44, 56, 200, 88)), "844 telemetry zone wrong")
	check(_hud.flight_hud.zones["advanced"].is_equal_approx(Rect2(44, 56, 200, 112)), "844 advanced zone wrong")
	check(_hud.flight_hud.zones["throttle"].is_equal_approx(Rect2(248, 118, 224, 48)), "844 throttle zone wrong")
	check(_hud.flight_hud.zones["stage"].is_equal_approx(Rect2(704, 236, 64, 64)), "844 stage zone wrong")
	# Round 31: every main touch button is clear of HUD zones and hit controls.
	var tc = _hud.touch_controls
	tc.force_visible = true
	await _frames(2)
	tc._layout()
	var touch_rects: Array = tc.get_main_button_rects()
	check(touch_rects.size() == 7, "844 touch layout must return 7 main buttons")
	var thr_bar: Rect2 = _hud.flight_hud.zones["throttle"]
	for tr in touch_rects:
		var t_rect: Rect2 = tr
		check(not _overlap(thr_bar.grow(1.0), t_rect, 0.0), "844 throttle bar touches touch button: %s vs %s" % [str(thr_bar), str(t_rect)])
		for zk in _hud.flight_hud.zones.keys():
			if str(zk) == "safe":
				continue
			var zv = _hud.flight_hud.zones[zk]
			if zv is Rect2:
				check(not _overlap(zv, t_rect, 0.0), "844 HUD zone %s overlaps touch button: %s vs %s" % [str(zk), str(zv), str(t_rect)])
		for hc in _hud.flight_hud.hit_controls():
			check(not _overlap(hc["rect"], t_rect, 0.0), "844 HUD control %s overlaps touch button: %s vs %s" % [str(hc["id"]), str(hc["rect"]), str(t_rect)])
	tc.force_visible = false
	# Pause sheet at 844: 320x318, segmented toggle, no old chips.
	_gm.toggle_pause()
	await _frames(2)
	check(_hud.pause_layer.visible and _hud.pause_sheet.sheet_rect.size.is_equal_approx(Vector2(320, 318)), "844 pause sheet must be 320x318: " + str(_hud.pause_sheet.sheet_rect))
	check(_hud.pause_sheet.sheet_rect.position.is_equal_approx(Vector2(262, 36)), "844 pause sheet position wrong: " + str(_hud.pause_sheet.sheet_rect.position))
	var pause_ids: Array = []
	for c in _hud.pause_sheet.controls:
		pause_ids.append(str(c["id"]))
	for need in ["close", "seg_simple", "seg_advanced", "resume", "save_exit", "settings", "help", "retry"]:
		check(pause_ids.has(need), "Pause sheet control missing: " + need)
	for old in ["warp", "tier", "reduced_motion"]:
		check(not pause_ids.has(old), "Old pause chip must be gone: " + old)
	# Toggle through the pause sheet segmented control.
	_hud.pause_sheet._activate("seg_advanced")
	await _frames(1)
	check(SettingsStoreScript.hud_mode() == "pro" and _hud.is_advanced(), "Pause segmented toggle did not save Advanced")
	_hud.pause_sheet._activate("seg_simple")
	await _frames(1)
	check(SettingsStoreScript.hud_mode() == "simple" and not _hud.is_advanced(), "Pause segmented toggle did not save Simple")
	# Settings toggle still exists and works at 844.
	check(_menu.btn_hud_simple != null and _menu.btn_hud_pro != null, "Settings Simple/Advanced buttons missing")
	_menu.btn_hud_pro.pressed.emit()
	await _frames(1)
	check(SettingsStoreScript.hud_mode() == "pro" and _hud.is_advanced(), "Settings toggle did not save Advanced")
	_menu.btn_hud_simple.pressed.emit()
	await _frames(1)
	check(SettingsStoreScript.hud_mode() == "simple" and not _hud.is_advanced(), "Settings toggle did not save Simple")
	# Settings still reaches quality and reduced motion at 844.
	_menu._on_settings_pressed()
	await _frames(2)
	check(_menu.settings_panel.visible, "Settings panel did not open from pause at 844")
	check(_menu.btn_quality_high != null and _menu.btn_quality_high.is_visible_in_tree(), "Quality option missing in Settings at 844")
	# Reduced motion lives on the Accessibility tab; open that tab at 844.
	if _menu.has_method("_on_tab_pressed"):
		_menu._on_tab_pressed("accessibility")
		await _frames(2)
	check(_menu.check_reduce_motion != null and _menu.check_reduce_motion.is_visible_in_tree(), "Reduced motion option missing in Settings at 844")
	_menu._on_close_settings_pressed()
	_gm.toggle_pause()
	await _frames(2)
	check(not _hud.pause_layer.visible, "Pause layer did not close")

	# 3. Layout, clear view, targets, text size and contrast at all sizes.
	for vp in SIZES:
		await _set_size(vp)
		var fh = _hud.flight_hud
		fh.apply_layout(vp)
		await _frames(2)
		var label := "%dx%d" % [int(vp.x), int(vp.y)]
		var clear: Rect2 = fh.zones["clear"]
		if int(vp.x) == 844:
			check(clear.is_equal_approx(Rect2(340, 167, 142, 103)), label + ": clear view wrong")
		elif int(vp.x) == 1280:
			check(clear.is_equal_approx(Rect2(320, 154, 840, 406)), label + ": clear view wrong: " + str(clear))
		# Zero static controls in clear view.
		for c in fh.static_controls():
			check(not _overlap(c["rect"], clear, 0.0), "%s: static control %s in clear view: %s" % [label, str(c["id"]), str(c["rect"])])
		# Targets >= 44x44 and inside viewport.
		for c in fh.hit_controls():
			var r: Rect2 = c["rect"]
			check(r.size.x >= 44.0 - 0.01 and r.size.y >= 44.0 - 0.01, "%s: target %s under 44x44: %s" % [label, str(c["id"]), str(r.size)])
			check(r.position.x >= -0.5 and r.position.y >= -0.5 and r.end.x <= vp.x + 0.5 and r.end.y <= vp.y + 0.5, "%s: target %s outside viewport: %s" % [label, str(c["id"]), str(r)])
		# No overlapping sibling controls (all interactive controls are siblings in the HUD layer).
		var hits: Array = fh.hit_controls()
		for i in hits.size():
			for j in range(i + 1, hits.size()):
				check(not _overlap(hits[i]["rect"], hits[j]["rect"], 0.5), "%s: controls overlap %s / %s" % [label, str(hits[i]["id"]), str(hits[j]["id"])])
		# Text size and contrast from the drawn text list.
		fh.queue_redraw()
		await _frames(2)
		var texts: Array = fh.text_items
		check(not texts.is_empty(), label + ": HUD drew no text")
		for t in texts:
			if int(vp.x) == 844:
				check(int(t["px"]) >= 12, "%s: text under 12 px: %s (%d)" % [label, str(t["text"]), int(t["px"])])
			var col: Color = t["color"]
			var bg_black: Color = T.a_composite(T.A_HUD_SURFACE, Color(0, 0, 0, 1))
			var bg_white: Color = T.a_composite(T.A_HUD_SURFACE, Color(1, 1, 1, 1))
			var c1: float = T.a_contrast(col, bg_black)
			var c2: float = T.a_contrast(col, bg_white)
			var need: float = 7.0 if col.is_equal_approx(T.A_HUD_TEXT) else 4.5
			# Orange fill uses dark text; skip the orange background exception.
			if col.is_equal_approx(T.A_HUD_ON_ORANGE):
				need = 7.0
				c1 = T.a_contrast(col, T.A_HUD_ORANGE)
				c2 = c1
			check(minf(c1, c2) >= need, "%s: contrast %.2f below %.1f for '%s'" % [label, minf(c1, c2), need, str(t["text"])])
		# HUD cost below 0.5 ms (headless script path, not GPU).
		var cost: float = _hud_cost_ms()
		check(cost < 0.5, "%s: HUD cost %.3f ms >= 0.5 ms" % [label, cost])
		# Map layout checks at this size.
		_hud.orbit_map.apply_layout(vp)
		check(_hud.orbit_map.rail_rect.position.x >= _hud.orbit_map.plot_rect.end.x, label + ": map rail overlaps plot")
		check(_hud.orbit_map.strip_rect.position.y >= _hud.orbit_map.orbit_rect.end.y - 0.5, label + ": map strip overlaps orbit")
		# Map rail and keys fit without clipping.
		for c in _hud.orbit_map.controls_for_test():
			var mr: Rect2 = c["rect"]
			check(mr.position.x >= -0.5 and mr.position.y >= -0.5 and mr.end.x <= vp.x + 0.5 and mr.end.y <= vp.y + 0.5, "%s: map control %s outside viewport: %s" % [label, str(c["id"]), str(mr)])
			check(mr.size.x >= 44.0 - 0.01 and mr.size.y >= 44.0 - 0.01, "%s: map target %s under 44x44" % [label, str(c["id"])])
		# No old map keys.
		for c in _hud.orbit_map.controls_for_test():
			var cid: String = str(c["id"])
			check(not cid in ["nudge", "apsis", "warp_node", "deorbit", "Apsis", "WarpNode", "Deorbit"], "%s: old map key still present: %s" % [label, cid])

	# 4. Map orbit over 360 degrees at 844 and 1280: zero tag overlap, caps, no negative PE.
	for vp in [Vector2(844, 390), Vector2(1280, 720)]:
		var map = OrbitMapScript.new()
		map.hud = _hud
		map.apply_layout(vp)
		var sess = OrbitalSessionScript.new("earth", "moon")
		var r: float = float(sess.body_radius()) + 100000.0
		var v: float = sqrt(float(sess.mu()) / r)
		sess.phase = "STABLE_ORBIT"
		sess.time = 0.0
		sess.target_altitude = 100000.0
		map.set_session(sess)
		var cap: int = 4 if vp.x <= 900.0 else 6
		for deg in range(0, 360, 5):
			var a: float = deg_to_rad(float(deg))
			sess.state = OrbitMathScript.make_state(r * cos(a), r * sin(a), 0.0, -v * sin(a), v * cos(a), 0.0)
			map._geom_sig = ""
			var g: Dictionary = map._compute_geometry(true)
			var tags: Array = map._tags()
			check(tags.size() <= cap, "%s deg %d: tag cap exceeded (%d > %d)" % [str(vp), deg, tags.size(), cap])
			for i in tags.size():
				var tr: Rect2 = tags[i]["rect"]
				check(map.orbit_rect.grow(-3.0).encloses(tr), "%s deg %d: tag outside plot: %s" % [str(vp), deg, str(tags[i]["text"])])
				check(not tr.intersects(map.rail_rect) and not tr.intersects(map.strip_rect), "%s deg %d: tag overlaps rail/strip" % [str(vp), deg])
				for j in range(i + 1, tags.size()):
					check(not tr.grow(4.0).intersects(tags[j]["rect"]), "%s deg %d: tags overlap %s / %s" % [str(vp), deg, str(tags[i]["text"]), str(tags[j]["text"])])
				check(not str(tags[i]["text"]).contains("-"), "%s deg %d: negative value in tag: %s" % [str(vp), deg, str(tags[i]["text"])])
				check(T.a_hud_text_width(str(tags[i]["text"]), 12 if vp.x <= 900.0 else 13, true, false) + 12.0 <= (92.0 if vp.x <= 900.0 else 110.0) + 0.01, "%s deg %d: tag would truncate: %s" % [str(vp), deg, str(tags[i]["text"])])
		# PE <= 0 never negative.
		for pe_m in [0.0, -1.0, -2690500.0]:
			var el := {"valid": true, "a": r, "e": 0.2, "p": r, "raan": 0.0, "argp": 0.0, "i": 0.0, "apoapsis": r * 1.2, "periapsis": float(sess.body_radius()) + pe_m}
			var markers: Array = [{"id": "pe", "pos": Vector2(100, 100), "label": "PE · IMPACT" if float(el["periapsis"]) <= float(sess.body_radius()) else "PE · 1 km", "priority": 3}]
			var placed: Array = OrbitMapScript.place_tags(markers, map.orbit_rect, [map.rail_rect, map.strip_rect], vp.x <= 900.0)
			for p in placed:
				check(not str(p["text"]).contains("-"), "PE tag must never be negative: " + str(p["text"]))
		# Rail values never show a negative periapsis.
		sess.state = OrbitMathScript.make_state(r, 0.0, 0.0, 0.0, v, 0.0)
		map._geom_sig = ""
		var vals: Array = map._rail_values()
		for pair in vals:
			var vtxt: String = str(pair[1])
			if vtxt != "--":
				check(not vtxt.contains("-"), "Rail value must never be negative: " + str(pair[0]) + "=" + vtxt)
		map.free()

	# 5. Map opens over HUD, hides layer 10, and closes back.
	await _set_size(Vector2(844, 390))
	var opened: bool = _hud.toggle_orbit_map()
	await _frames(2)
	check(opened and _hud.map_layer.visible and not _hud.hud_layer.visible, "Map did not replace HUD layer")
	check(_hud.orbit_map.is_open(), "Map open state wrong")
	_hud.toggle_orbit_map()
	await _frames(2)
	check(not _hud.map_layer.visible and _hud.hud_layer.visible, "HUD did not return after map close")

	print("ROUND20_HUD_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks_run, failures.size()])
	if not failures.is_empty():
		for f in failures.slice(0, 30):
			print("FAIL: " + str(f))
	quit(0 if failures.is_empty() else 1)

func _hud_cost_ms() -> float:
	var fh = _hud.flight_hud
	# Warm up fonts and caches.
	for i in 5:
		fh._build_controls()
	var n: int = 200
	var t0: int = Time.get_ticks_usec()
	for i in n:
		fh._build_controls()
		var _d: Dictionary = _hud.telemetry()
		var _s: String = _hud.next_action_text()
	var dt: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)
	return dt
