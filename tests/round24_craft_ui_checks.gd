extends SceneTree
## Round 24 map and pause UI checks: fleet button and sheet, Simple/Advanced
## layout at 844x390 / 1280x720 / 1565x720, markers 14-18 px and planet 22/24,
## 44 px tap targets, clusters, styles, chips, debris orbit default, tap
## priority, fly/switch/target/rename/delete/clean flows, pause and confirm text.

const Store = preload("res://scripts/craft_store.gd")
const Fleet = preload("res://scripts/craft_fleet.gd")
const Rails = preload("res://scripts/craft_rails.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const MapScript = preload("res://scripts/orbit_map.gd")
const PauseScript = preload("res://scripts/flight_pause.gd")
const T = preload("res://scripts/ui_tokens.gd")

class FakeSession extends RefCounted:
	var state: Dictionary = {}
	var node: Dictionary = {}
	var transfer: Dictionary = {}
	var phase: String = "coast"
	var time: float = 0.0
	var warp_multiplier: float = 1.0
	var target_id: String = ""
	var frame: String = "earth"
	var target: Dictionary = {}
	var primary: Dictionary = {"name": "Earth"}
	var events: Array = []
	var target_altitude: float = 200000.0
	var el: Dictionary = {}
	var mu_v: float = 398600441800000.0
	var body_r: float = 6371000.0
	func elements() -> Dictionary: return el
	func mu() -> float: return mu_v
	func body_radius() -> float: return body_r
	func altitude() -> float: return maxf(0.0, OrbitMath.radius(state) - body_r)
	func apoapsis_alt() -> float: return maxf(0.0, float(el.get("apoapsis", body_r)) - body_r)
	func periapsis_alt() -> float: return maxf(0.0, float(el.get("periapsis", body_r)) - body_r)
	func set_warp(w: float) -> float:
		warp_multiplier = w
		return w
	func execute_node() -> bool: return false
	func plan_node_at_time(_t: float, _p: float, _n: float, _r: float, _l: String) -> bool: return false
	func cancel_execution() -> void: pass
	func cancel_node() -> void: pass
	func cancel_transfer() -> void: pass

class FakeGM extends RefCounted:
	var fleet = null
	var craft_fleet = null
	var ctx: Dictionary = {}
	var discarded: int = 0
	func get_craft_fleet(): return fleet
	func _fleet_context() -> Dictionary: return ctx
	func switch_active_craft(cid: String) -> bool:
		return fleet.switch_to(cid, ctx)
	func discard_flight() -> bool:
		discarded += 1
		return true

class FakeMenu extends Control:
	var game_manager = null
	var new_pressed: int = 0
	func _on_new_pressed() -> void: new_pressed += 1
	func _on_resume_pressed() -> void: pass

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R24_UI_CHECK: " + msg)
	return ok

func _part(type_name: String, variant: String) -> Dictionary:
	return {"type": type_name, "variant": variant, "section": 0, "parent": -1, "pos": [0,0,0], "rot": [0,0,0,1], "palette": [], "fuel": [], "heat": 0.0}

func _orbit(radius: float, phase: float = 0.0) -> Dictionary:
	var mu: float = Rails.body_mu("earth")
	var v: float = sqrt(mu / radius)
	var st: Dictionary = OrbitMath.make_state(radius * cos(phase), radius * sin(phase), 0.0, -v * sin(phase), v * cos(phase), 0.0)
	return Rails.elements_from_state(st, mu).orbit

func _add(fleet, id: String, name: String, mode: String, parts: Array, radius: float = 7000000.0, lon: float = 0.0, phase: float = 0.0) -> String:
	var raw := {"id": id, "name": name, "body": "earth", "mode": mode, "epoch": 0.0, "orbit": _orbit(radius, phase), "landed": {"lat": 0.0, "lon": lon, "alt": 0.0, "facing": 0.0, "sit": 1.0}, "sections": [{"name": "S", "fuel_owner": true}], "parts": parts}
	return Store.add_craft(fleet.data, raw)

func _control(controls: Array, id: String) -> Dictionary:
	for c in controls:
		if str((c as Dictionary).get("id", "")) == id:
			return c
	return {}

func _sheet_control(controls: Array, id: String) -> Rect2:
	var c := _control(controls, id)
	return (c.get("rect", Rect2()) as Rect2)

func _assert_touch(controls: Array, label: String) -> void:
	for c in controls:
		var r: Rect2 = (c as Dictionary).get("rect", Rect2())
		var id := str((c as Dictionary).get("id", ""))
		if not id.begins_with("fleet_"):
			continue
		check(r.size.x >= 44.0 and r.size.y >= 44.0, "%s: fleet control %s under 44 px: %s" % [label, id, str(r)])

func run() -> void:
	Store.delete_all()
	# Build a 6-craft fleet: active orbit + close wingman (cluster), target orbit, landed, 2 debris.
	var fleet = Fleet.new(false)
	fleet.data = Store.default_data()
	var c1 := _add(fleet, "c_0001", "Pathfinder", "orbit", [_part("command", "pod"), _part("ship_tank", "ship_standard_300")], 7000000.0)
	var c2 := _add(fleet, "c_0002", "Wingman", "orbit", [_part("command", "pod")], 7000000.0)
	var c3 := _add(fleet, "c_0003", "Surveyor", "orbit", [_part("command", "pod")], 7800000.0, 0.0, PI * 0.5)
	var c4 := _add(fleet, "c_0004", "Base Camp", "landed", [_part("command", "pod")], 7000000.0, 45.0, 0.0)
	var c5 := _add(fleet, "c_0005", "Spent Booster", "orbit", [_part("booster_tank", "standard_850")], 8200000.0, 0.0, PI)
	var c6 := _add(fleet, "c_0006", "Old Stage", "orbit", [_part("booster_tank", "standard_850")], 8400000.0, 0.0, PI * 1.5)
	fleet.data["active"] = c1
	fleet.select_target(c3)
	check(fleet.count() == 6 and fleet.debris_count() == 2, "fixture fleet setup wrong")

	var session := FakeSession.new()
	var mu: float = Rails.body_mu("earth")
	session.mu_v = mu
	session.body_r = Rails.body_radius("earth")
	var st0: Dictionary = OrbitMath.make_state(7000000.0, 0.0, 0.0, 0.0, sqrt(mu / 7000000.0), 0.0)
	session.state = st0
	session.el = Rails.elements_from_state(st0, mu).orbit
	var gm := FakeGM.new()
	gm.fleet = fleet
	gm.ctx = {"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "speed": 0.0, "rest_time_s": 1.0}

	var map = MapScript.new()
	root.add_child(map)
	map.setup(gm, null)
	map.set_session(session)
	map.set_craft_fleet(fleet)
	map.apply_layout(Vector2(844, 390))
	map.open_map()
	map.open_fleet_sheet()

	# 1. Fleet button and sheet.
	var top_controls: Array = map.controls_for_test()
	var toggle := _control(top_controls, "fleet_toggle")
	check(not toggle.is_empty() and (toggle["rect"] as Rect2).size.x >= 44.0 and (toggle["rect"] as Rect2).size.y >= 44.0, "Fleet button missing or under 44 px")
	check(map.fleet_sheet_open(), "fleet sheet must open")
	var sheet_rect: Rect2 = map.fleet_sheet_rect_for_test()
	check(sheet_rect.position.x >= 0.0 and sheet_rect.position.y >= 0.0 and sheet_rect.end.x <= 844.0 and sheet_rect.end.y <= 390.0, "phone fleet sheet must fit 844x390: " + str(sheet_rect))
	check(not map.fleet_debris_orbits_enabled_for_test(), "debris orbits must default off with more than 4 craft")

	# 2. Markers, cluster, selected and tap targets.
	var markers: Array = map.fleet_markers_for_test()
	check(markers.size() == 5, "6 craft with 2 debris and one 2-craft cluster must show 5 markers: %d" % markers.size())
	var cluster: Dictionary = {}
	var normal: Dictionary = {}
	var debris_marker: Dictionary = {}
	for m in markers:
		var r: Rect2 = (m as Dictionary).tap_rect
		check(r.size.x >= 44.0 and r.size.y >= 44.0, "craft marker tap target under 44 px")
		if bool((m as Dictionary).cluster):
			cluster = m
		elif bool((m as Dictionary).debris):
			debris_marker = m
		elif str((m as Dictionary).craft_id) == c3:
			normal = m
	check(not cluster.is_empty() and int(cluster.cluster_count) == 2, "2 craft within 32 px must collapse into a stack badge")
	check(not normal.is_empty() and is_equal_approx(float(normal.radius) * 2.0, 16.0), "normal craft marker must be 16 px (14-18 px)")
	check(not debris_marker.is_empty() and is_equal_approx(float(debris_marker.radius) * 2.0, 16.0), "debris marker must be 16 px")
	check(fleet.active_id() == c1 and bool(cluster.is_active), "cluster must carry active state")
	map._fleet_select(c3)
	var selected_found := false
	for m in map.fleet_markers_for_test():
		if str((m as Dictionary).craft_id) == c3 and not bool((m as Dictionary).cluster):
			selected_found = bool((m as Dictionary).selected) and is_equal_approx(float((m as Dictionary).radius) * 2.0, 26.0)
	check(selected_found, "selected craft marker must be 26 px")
	check(is_equal_approx(map.planet_marker_diameter_for_test(), 22.0), "phone planet marker must be 22 px (20-24 px)")

	# 3. Styles: active white solid 3, target amber 3, other sky blue 2, debris grey dashed 1.5.
	var s_active: Dictionary = map.fleet_orbit_style_for_test(c1)
	var s_target: Dictionary = map.fleet_orbit_style_for_test(c3)
	var s_other: Dictionary = map.fleet_orbit_style_for_test(c2)
	var s_debris: Dictionary = map.fleet_orbit_style_for_test(c5)
	check(s_active.color == T.A_HUD_TEXT and is_equal_approx(float(s_active.width), 3.0) and not bool(s_active.dashed), "active orbit style wrong")
	check(s_target.color == T.A_HUD_ORANGE and is_equal_approx(float(s_target.width), 3.0) and not bool(s_target.dashed), "target orbit style wrong")
	check(s_other.color == Color(0.35, 0.72, 1.0, 1.0) and is_equal_approx(float(s_other.width), 2.0) and not bool(s_other.dashed), "other craft orbit style wrong")
	check(is_equal_approx(float(s_debris.width), 1.5) and bool(s_debris.dashed), "debris orbit must be grey dashed 1.5 px")
	check(is_equal_approx(float(s_debris.alpha), 0.45), "orbit behind globe fade target must be 45%")

	# 4. Chips Craft/Debris/Orbits filtering.
	var sheet_controls: Array = map.fleet_sheet_controls_for_test()
	_assert_touch(sheet_controls, "phone")
	check(not _control(sheet_controls, "fleet_chip_craft").is_empty(), "Craft chip missing")
	check(not _control(sheet_controls, "fleet_chip_debris").is_empty(), "Debris chip missing")
	check(not _control(sheet_controls, "fleet_chip_orbits").is_empty(), "Orbits chip missing")
	map._activate("fleet_chip_debris")
	check(map.fleet_markers_for_test().size() == 3, "Debris chip off must hide 2 debris markers")
	map._activate("fleet_chip_debris")
	check(map.fleet_markers_for_test().size() == 5, "Debris chip on must restore debris markers")
	map._activate("fleet_chip_craft")
	check(map.fleet_markers_for_test().size() == 2, "Craft chip off must show only debris")
	map._activate("fleet_chip_craft")
	map._activate("fleet_chip_orbits")
	check(not bool(map._fleet_show_orbits), "Orbits chip must turn orbits off")
	map._activate("fleet_chip_orbits")
	check(bool(map._fleet_show_orbits), "Orbits chip must turn orbits back on")

	# 5. Tap priority: craft marker > planet > orbit.
	map._fleet_select(c3)
	var c3_pos := Vector2.ZERO
	for m in map.fleet_markers_for_test():
		if str((m as Dictionary).craft_id) == c3 and not bool((m as Dictionary).cluster):
			c3_pos = (m as Dictionary).pos
	map._fleet_select(c1)
	map._tap_plot(c3_pos)
	check(str(map._fleet_selected_id) == c3, "tapping a craft marker must select it first")
	var g: Dictionary = map._compute_geometry(true)
	var body_s: Vector2 = g.body_screen
	map._tap_plot(body_s)
	check(map._selected_marker == "body", "tapping the planet (not near a craft) must select the planet marker")
	var pts: PackedVector2Array = map._fleet_orbit_points(fleet.get_craft(c3))
	var orbit_pt := Vector2.ZERO
	if pts.size() > 10:
		orbit_pt = pts[pts.size() / 3]
	map._fleet_select(c1)
	map._tap_plot(orbit_pt)
	check(str(map._fleet_selected_id) == c3, "tapping an orbit line (not near planet/craft) must select that craft")

	# 6. Touch targets, sheet flow and usability.
	map._activate("fleet_chip_craft")
	map._activate("fleet_chip_craft")
	map._fleet_select(c3)
	sheet_controls = map.fleet_sheet_controls_for_test()
	check(not _control(sheet_controls, "fleet_row_" + c3).is_empty(), "fleet row for selected craft missing")
	for aid in ["fleet_action_fly", "fleet_action_target", "fleet_action_rename", "fleet_action_delete"]:
		var rr := _sheet_control(sheet_controls, aid)
		check(not rr.size == Vector2.ZERO and rr.position.x >= sheet_rect.position.x and rr.end.x <= sheet_rect.end.x and rr.position.y >= sheet_rect.position.y and rr.end.y <= sheet_rect.end.y, "action control %s must stay inside sheet: %s" % [aid, str(rr)])
	# Page next shows remaining craft.
	check(not _control(sheet_controls, "fleet_page_next").is_empty(), "page next control missing")
	map._activate("fleet_page_next")
	var page2: Array = map.fleet_sheet_controls_for_test()
	check(not _control(page2, "fleet_row_" + c5).is_empty() or not _control(page2, "fleet_row_" + c6).is_empty(), "page 2 must show remaining craft rows")
	map._activate("fleet_page_prev")
	# Rename flow.
	check(map.fleet_action("rename", c3), "rename action failed")
	check(str(map._fleet_rename_id) == c3 and map._fleet_rename_edit != null and map._fleet_rename_edit.visible, "rename must open the LineEdit")
	var rename_controls: Array = map.fleet_sheet_controls_for_test()
	check(not _control(rename_controls, "fleet_rename_save").is_empty() and not _control(rename_controls, "fleet_rename_cancel").is_empty(), "rename save/cancel controls missing")
	var edit_r: Rect2 = Rect2(map._fleet_rename_edit.position, map._fleet_rename_edit.size)
	check(not edit_r.intersects(_sheet_control(rename_controls, "fleet_rename_save")), "rename edit must not overlap Save")
	map.fleet_set_rename_text_for_test("Surveyor II")
	map.fleet_action("rename_submit")
	check(str(fleet.get_craft(c3).name) == "Surveyor II", "rename submit did not update craft name")
	# Target flow.
	check(map.fleet_action("target", c3) and str(fleet.target().id) == c3, "Target action must set target")
	# Fly blocked with engines on.
	gm.ctx = {"throttle": 0.7, "in_atmosphere": false, "safe_orbit": true}
	map._fleet_select(c3)
	check(not map.fleet_action("fly", c3), "fly must be blocked with engines on")
	check(map.fleet_feedback() == "Can't switch: engines are on.", "fly blocked feedback wrong: " + map.fleet_feedback())
	check(fleet.active_id() == c1, "blocked fly must not switch active craft")
	# Fly allowed.
	gm.ctx = {"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "speed": 0.0, "rest_time_s": 1.0}
	check(map.fleet_action("fly", c3), "fly to safe orbit craft must succeed: " + map.fleet_feedback())
	check(fleet.active_id() == c3, "fly must switch active craft")
	# Delete non-active craft.
	check(map.fleet_action("delete", c4) and fleet.get_craft(c4).is_empty(), "Delete action must remove selected non-active craft")
	# Clean Debris bulk button and confirm.
	map._fleet_select(c3)
	map._activate("fleet_clean_debris")
	check(bool(map._fleet_confirm_clean), "Clean Debris button must open confirm")
	sheet_controls = map.fleet_sheet_controls_for_test()
	var cancel_r := _sheet_control(sheet_controls, "fleet_clean_cancel")
	var confirm_r := _sheet_control(sheet_controls, "fleet_clean_confirm")
	check(not cancel_r.size == Vector2.ZERO and not confirm_r.size == Vector2.ZERO, "clean confirm controls missing")
	check(cancel_r.position.y >= sheet_rect.position.y and confirm_r.end.y <= sheet_rect.end.y, "clean confirm buttons must stay inside sheet: %s %s" % [str(cancel_r), str(confirm_r)])
	check(not cancel_r.intersects(confirm_r), "clean confirm buttons overlap")
	check(fleet.debris_confirm_text() == "Remove 2 debris? Craft with a command part or docking port stay.", "bulk confirm text wrong: " + fleet.debris_confirm_text())
	map._activate("fleet_clean_cancel")
	check(not bool(map._fleet_confirm_clean), "Stay must cancel clean confirm")
	map._activate("fleet_clean_debris")
	map._activate("fleet_clean_confirm")
	check(fleet.debris_count() == 0 and fleet.count() == 3, "Remove Debris must remove the 2 debris only: count=%d debris=%d" % [fleet.count(), fleet.debris_count()])
	check(fleet.get_craft(c1).is_empty() == false and fleet.get_craft(c3).is_empty() == false, "craft with command part must stay after clean")
	map.close_fleet_sheet()

	# 7. Layouts: 844x390, 1280x720, 1565x720.
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		map.apply_layout(sz)
		map.open_fleet_sheet()
		var sr: Rect2 = map.fleet_sheet_rect_for_test()
		check(sr.position.x >= 0.0 and sr.position.y >= 0.0 and sr.end.x <= sz.x and sr.end.y <= sz.y, "fleet sheet outside %s: %s" % [str(sz), str(sr)])
		var sc: Array = map.fleet_sheet_controls_for_test()
		_assert_touch(sc, str(sz))
		var all_inside := true
		for c in sc:
			var cr: Rect2 = (c as Dictionary).rect
			if cr.position.x < sr.position.x or cr.position.y < sr.position.y or cr.end.x > sr.end.x or cr.end.y > sr.end.y:
				all_inside = false
		check(all_inside, "fleet sheet control outside sheet at %s" % str(sz))
		for i in sc.size():
			for j in range(i + 1, sc.size()):
				if ((sc[i] as Dictionary).rect as Rect2).intersects((sc[j] as Dictionary).rect as Rect2):
					check(false, "fleet controls overlap at %s: %s / %s" % [str(sz), str((sc[i] as Dictionary).id), str((sc[j] as Dictionary).id)])
		var expect_planet: float = 22.0 if sz == Vector2(844, 390) else 24.0
		check(is_equal_approx(map.planet_marker_diameter_for_test(), expect_planet), "planet marker diameter wrong at %s" % str(sz))
		for m in map.fleet_markers_for_test():
			var tr: Rect2 = (m as Dictionary).tap_rect
			check(tr.size.x >= 44.0 and tr.size.y >= 44.0, "marker tap target under 44 px at %s" % str(sz))
		map.close_fleet_sheet()
	# Debris orbit default with 4 or fewer craft.
	var f4 = Fleet.new(false)
	f4.data = Store.default_data()
	for i in 4:
		_add(f4, "", "C%d" % i, "orbit", [_part("command", "pod")], 7000000.0 + float(i) * 200000.0)
	check(f4.count() == 4, "4 craft fixture wrong")
	map.set_craft_fleet(f4)
	map._fleet_defaults_done = false
	map.open_fleet_sheet()
	check(map.fleet_debris_orbits_enabled_for_test(), "debris orbits may default on with 4 or fewer craft")
	map.close_fleet_sheet()
	map.queue_free()

	# 8. Pause wording, New Rocket helper, confirm dialog and 44 px controls.
	var pause = PauseScript.new()
	root.add_child(pause)
	var menu := FakeMenu.new()
	root.add_child(menu)
	var fleet3 = Fleet.new(false)
	fleet3.data = Store.default_data()
	for i in 3:
		_add(fleet3, "", "C%d" % i, "orbit", [_part("command", "pod")], 7000000.0 + float(i) * 100000.0)
	check(fleet3.count() == 3, "3 craft fixture wrong")
	var gm3 := FakeGM.new()
	gm3.fleet = fleet3
	gm3.craft_fleet = fleet3
	menu.game_manager = gm3
	pause.menu = menu
	pause.apply_layout(Vector2(844, 390))
	var p_new := _control(pause.controls, "new_rocket")
	check(not p_new.is_empty() and (p_new["rect"] as Rect2).size.y >= 44.0, "New Rocket control must be 44 px high")
	check(pause.new_rocket_helper_text() == "Keep this fleet flying", "New Rocket helper text wrong")
	check(is_equal_approx(pause.sheet_rect.size.x, 320.0) and is_equal_approx(pause.sheet_rect.size.y, 334.0), "pause sheet phone size must be 320x334 after Round44 row gaps")
	pause._activate("new_rocket")
	check(pause._confirm_new, "New Rocket must open confirm dialog, not launch directly")
	check(pause.confirm_new_rocket_text() == "Launch a new rocket? This flight is discarded; your 3 fleet craft stay saved.", "confirm wording wrong: " + pause.confirm_new_rocket_text())
	var stay := _control(pause.controls, "confirm_stay")
	var launch := _control(pause.controls, "confirm_launch_new")
	check(not stay.is_empty() and not launch.is_empty() and (stay["rect"] as Rect2).size.y >= 44.0 and (launch["rect"] as Rect2).size.y >= 44.0, "confirm Stay Here / Launch New controls missing or under 44 px")
	pause._activate("confirm_stay")
	check(not pause._confirm_new and menu.new_pressed == 0, "Stay Here must close confirm without launching")
	pause._activate("new_rocket")
	pause._activate("confirm_launch_new")
	check(not pause._confirm_new and menu.new_pressed == 1, "Launch New must request New Rocket flow: %d" % menu.new_pressed)
	# Round 31: Discard flight control and confirm path.
	var p_discard := _control(pause.controls, "discard_flight")
	check(not p_discard.is_empty() and (p_discard["rect"] as Rect2).size.y >= 44.0, "Discard flight control missing or under 44 px")
	pause._activate("discard_flight")
	check(pause._confirm_discard and not pause._confirm_new, "Discard flight must open its own confirm")
	var d_stay := _control(pause.controls, "discard_stay")
	var d_confirm := _control(pause.controls, "discard_confirm")
	check(not d_stay.is_empty() and not d_confirm.is_empty() and (d_stay["rect"] as Rect2).size.y >= 44.0 and (d_confirm["rect"] as Rect2).size.y >= 44.0, "discard confirm buttons missing or under 44 px")
	pause._activate("discard_stay")
	check(not pause._confirm_discard and gm3.discarded == 0, "Stay Here must close discard confirm")
	pause._activate("discard_flight")
	pause._activate("discard_confirm")
	check(not pause._confirm_discard and gm3.discarded == 1, "Discard confirm must call discard_flight")
	pause.apply_layout(Vector2(1280, 720))
	check(is_equal_approx(pause.sheet_rect.size.x, 360.0) and is_equal_approx(pause.sheet_rect.size.y, 360.0), "pause sheet desktop size must stay 360x360")
	pause.queue_free()
	menu.queue_free()

	Store.delete_all()
	print("ROUND24_CRAFT_UI_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks, str(failures)])
	quit(0 if failures.is_empty() else 1)
