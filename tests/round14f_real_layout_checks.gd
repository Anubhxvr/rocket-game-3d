extends SceneTree
## Round 14f measured layout checks: all 12 screens at 844x390, 1280x720 and
## 1565x720. Measures real control rects, text widths, scroll positions and
## drawn geometry (not just visibility) so the Mac screenshot defects fail on
## the old code and pass after the repair.

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const UITokensScript = preload("res://scripts/ui_tokens.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]

var failures: Array = []
var checks_run: int = 0
var _main: Node = null
var _menu = null
var _gm = null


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


func _reset() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	SaveStoreScript.dev_unlock_all_nodes()
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})


func _overlap(a: Rect2, b: Rect2, margin: float = 1.5) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin


func _rect_in_view(r: Rect2, vp: Vector2, tol: float = 1.0) -> bool:
	return r.size.x >= 1.0 and r.size.y >= 1.0 and r.position.x >= -tol and r.position.y >= -tol and r.end.x <= vp.x + tol and r.end.y <= vp.y + tol


func _inside(r: Rect2, outer: Rect2, tol: float = 1.0) -> bool:
	return r.position.x >= outer.position.x - tol and r.position.y >= outer.position.y - tol and r.end.x <= outer.end.x + tol and r.end.y <= outer.end.y + tol


func _in_view(c: Control, vp: Vector2) -> bool:
	return c != null and is_instance_valid(c) and c.is_visible_in_tree() and _rect_in_view(c.get_global_rect(), vp)


func _check_buttons(root: Node, names: Array, vp: Vector2, label: String) -> void:
	var rects: Array = []
	for nm in names:
		var b := root.find_child(str(nm), true, false) as Control
		if not check(b != null and b.is_visible_in_tree(), "%s: button %s missing/hidden" % [label, str(nm)]):
			continue
		var r := b.get_global_rect()
		check(r.size.x >= 87.5 and r.size.y >= 87.5, "%s: %s below 88 px: %s" % [label, str(nm), str(r)])
		check(_rect_in_view(r, vp), "%s: %s outside viewport: %s" % [label, str(nm), str(r)])
		rects.append([str(nm), r])
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not _overlap(rects[i][1], rects[j][1]), "%s: %s overlaps %s" % [label, str(rects[i][0]), str(rects[j][0])])


func _check_r21_buttons(root: Control, vp: Vector2, label: String, min_px: float = 44.0) -> void:
	var rects: Array = []
	for raw in root.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var r := b.get_global_rect()
		if r.size.x < 1.0 or r.size.y < 1.0 or not _rect_in_view(r, vp, 2.0):
			continue
		check(r.size.x >= min_px - 0.5 and r.size.y >= min_px - 0.5, "%s: R21 %s below %d px: %s" % [label, str(b.name), int(min_px), str(r)])
		check(_rect_in_view(r, vp), "%s: R21 %s outside viewport: %s" % [label, str(b.name), str(r)])
		rects.append([str(b.name), r])
	for raw in root.find_children("*", "LineEdit", true, false):
		var le := raw as LineEdit
		if le != null and le.is_visible_in_tree() and _rect_in_view(le.get_global_rect(), vp, 2.0):
			var lr := le.get_global_rect()
			check(lr.size.x >= min_px - 0.5 and lr.size.y >= min_px - 0.5, "%s: R21 %s below %d px: %s" % [label, str(le.name), int(min_px), str(lr)])
			rects.append([str(le.name), lr])
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not _overlap(rects[i][1], rects[j][1]), "%s: R21 %s overlaps %s" % [label, str(rects[i][0]), str(rects[j][0])])


func _check_labels(root: Node, vp: Vector2, label: String) -> void:
	var rects: Array = []
	for raw in root.find_children("*", "Label", true, false):
		var l := raw as Label
		if l == null or not l.is_visible_in_tree() or l.text.strip_edges() == "":
			continue
		var r := l.get_global_rect()
		if r.size.x < 2.0 or r.size.y < 2.0 or not _rect_in_view(r, vp, 2.0):
			continue
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var font: Font = l.get_theme_font("font")
			var fs: int = l.get_theme_font_size("font_size")
			if font != null:
				for ln in l.text.split("\n"):
					var w: float = font.get_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
					check(w <= r.size.x + 2.0, "%s: label %s overflows: %.1f > %.1f '%s'" % [label, str(l.name), w, r.size.x, str(ln).substr(0, 32)])
		rects.append([str(l.name) + ":" + l.text.substr(0, 14), r])
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not _overlap(rects[i][1], rects[j][1], 2.0), "%s: label %s overlaps %s" % [label, str(rects[i][0]), str(rects[j][0])])


func _button_text_fits(b: Button, left_pad: float, right_pad: float, label: String) -> void:
	if b == null or not b.is_visible_in_tree():
		return
	var font: Font = b.get_theme_font("font")
	var fs: int = b.get_theme_font_size("font_size")
	if font == null:
		return
	var tw: float = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var avail: float = b.size.x - left_pad - right_pad
	check(tw <= avail + 1.0, "%s: button %s text %.1f > available %.1f (rect %.1f)" % [label, str(b.name), tw, avail, b.size.x])


func _orbit_inside(diag, label: String) -> void:
	if diag == null or not is_instance_valid(diag):
		check(false, label + ": orbit diagram missing")
		return
	if diag.has_method("_build_cache"):
		diag._build_cache()
	var sz: Vector2 = diag.size
	var pts: PackedVector2Array = diag.get("_orbit_pts")
	check(pts.size() >= 8, label + ": orbit points missing")
	var ok := true
	for p in pts:
		if p.x < -0.5 or p.y < -0.5 or p.x > sz.x + 0.5 or p.y > sz.y + 0.5:
			ok = false
			break
	check(ok, label + ": orbit ellipse clips outside diagram rect %s" % str(sz))


func _start_orbit() -> void:
	var design = null
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Orbit Runner":
			design = RocketDesignScript.from_dict(preset.to_dict())
			break
	_gm.select_mission("earth_orbit_01")
	_gm.set_rocket_design(design)
	_gm.start_mission()
	await _frames(8)
	_menu._hide_overlays_for_flight()
	if _gm.hud_controller != null:
		_gm.hud_controller.visible = true


func _section_title(vp: Vector2, label: String, compact: bool) -> void:
	# R1 Title spec: left column, no glass panel, one amber primary, five rows,
	# bottom-right text actions. 44 px targets replace the old 88 px cards.
	_menu.show_title(true)
	_menu._refresh_resume_cards()
	_menu._layout_responsive()
	await _frames(5)
	var title := _menu.get_node("TitleScreen") as Control
	var r18 = _menu._r18_title
	check(r18 != null and r18.root != null, label + "/title: R18Title missing")
	if r18 == null or r18.root == null:
		return
	var root := r18.root as Control
	check(_in_view(root, vp), label + "/title: R18Title outside viewport")
	var panel := title.get_node_or_null("Panel") as Control
	check(panel == null or not panel.visible, label + "/title: old glass panel still visible")
	check(r18.rows.size() == 5, "%s/title: expected 5 rows, got %d" % [label, r18.rows.size()])
	var expected_rows := ["BtnCampaign", "BtnMissionControl", "BtnRocketBuilder", "BtnTechTreeTitle", "BtnFreeFlightTitle"]
	for i in r18.rows.size():
		var rb := r18.rows[i] as Button
		check(rb != null and rb.visible and str(rb.name) == str(expected_rows[i]), "%s/title: row %d wrong: %s" % [label, i, str(rb.name) if rb != null else "null"])
		if rb != null:
			_button_text_fits(rb, 24.0, 14.0, label + "/title")
	for raw in title.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var r := b.get_global_rect()
		check(r.size.x >= 43.5 and r.size.y >= 43.5, "%s/title: %s below 44: %s" % [label, str(b.name), str(r)])
		check(_rect_in_view(r, vp), "%s/title: %s outside viewport: %s" % [label, str(b.name), str(r)])
		if b == r18.btn_launch or b == r18.btn_resume:
			_button_text_fits(b, 16.0, 16.0, label + "/title")
		else:
			_button_text_fits(b, 11.0, 11.0, label + "/title")
	var brand := title.find_child("TitleBrand", true, false) as Control
	check(brand != null and _in_view(brand, vp), label + "/title: brand outside viewport")
	var chip := title.find_child("TitlePilotChip", true, false) as Control
	check(chip != null and _in_view(chip, vp), label + "/title: pilot chip outside viewport")
	var primary: Rect2 = r18.primary_rect()
	check(is_equal_approx(primary.size.y, 44.0 if compact else 56.0) and _rect_in_view(primary, vp), "%s/title: primary layout wrong: %s" % [label, str(primary)])
	check(title.find_children("R13Title*", "", true, false).is_empty(), label + "/title: legacy R13 title widgets still exist")
	_check_labels(title, vp, label + "/title")


func _section_mc(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu._open_mission_control()
	await _frames(6)
	var mc := _menu.get_node("MissionControl") as Control
	check(mc.is_visible_in_tree(), label + "/mc: not visible")
	var r21 = _menu._r21_mc
	check(r21 != null and r21.is_visible_in_tree(), label + "/mc: R21 hub missing")
	if r21 == null:
		return
	var card: Control = r21.active_card as Control
	var worlds: Control = r21.worlds_panel as Control
	check(card != null and _in_view(card, vp), label + "/mc: active card outside viewport")
	check(worlds != null and _in_view(worlds, vp), label + "/mc: worlds panel outside viewport")
	check(absf(card.get_global_rect().size.x - (310.0 if compact else 430.0)) <= 1.5, label + "/mc: active card width wrong")
	check(r21.lbl_mission_title.get_theme_font_size("font_size") == (26 if compact else 34), label + "/mc: title font wrong")
	check(r21.earth_disc.get_global_rect().size.x == (64.0 if compact else 96.0), label + "/mc: Earth disc size wrong")
	for pid in ["earth", "moon", "mars", "jupiter"]:
		var entry: Dictionary = r21.world_buttons.get(pid, {})
		check(not entry.is_empty() and _in_view(entry["button"], vp), label + "/mc: world tile missing/outside: " + pid)
		for raw in mc.find_children("ScrollContainer", "", true, false):
			pass
	var vis_scrollers := 0
	for raw in worlds.find_children("*", "ScrollContainer", true, false):
		if (raw as Control).is_visible_in_tree():
			vis_scrollers += 1
	check(vis_scrollers == 0, label + "/mc: worlds panel must not scroll")
	_check_r21_buttons(r21, vp, label + "/mc", 44.0)
	_check_labels(r21, vp, label + "/mc")
	# Legacy widgets remain hidden and inert.
	for nm in ["MainPanel", "R13MCXPRing", "R13HubGrid", "BtnMissionControlBack", "BtnMissionControlHelp", "BtnBuildRocket"]:
		var old := mc.find_child(nm, true, false) as Control
		if old != null:
			check(not old.is_visible_in_tree(), "%s/mc: legacy %s still visible" % [label, nm])
	_menu._close_mission_control_to_title()
	await _frames(2)


func _section_campaign(vp: Vector2, label: String) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu._open_mission_control()
	await _frames(3)
	_menu._open_campaign("")
	await _frames(8)
	var cv := _menu.get_campaign_view() as Control
	check(cv != null and cv.is_visible_in_tree(), label + "/campaign: not visible")
	var r22 = _menu._r22_campaign
	check(r22 != null and r22.is_visible_in_tree(), label + "/campaign: R22 Campaign not visible")
	var mc_margin := _menu.get_node("MissionControl").get_node_or_null("Margin") as Control
	check(mc_margin != null and not mc_margin.visible, label + "/campaign: MissionControl body still visible under Campaign")
	check(cv.find_child("CampaignMargin", true, false) != null and not (cv.find_child("CampaignMargin", true, false) as Control).is_visible_in_tree(), label + "/campaign: legacy cards visible under R3")
	if r22 != null:
		_check_r21_buttons(r22, vp, label + "/campaign", 44.0)
		check(r22.rows.size() == 5 and r22.btn_primary.is_visible_in_tree(), label + "/campaign: ladder window or primary missing")
		check(r22.earth_limb != null and absf(r22.earth_limb.size.x - vp.x * 0.25) <= 1.0 and r22.earth_limb.position.x <= 1.0 and r22.earth_limb.position.y > vp.y * 0.5, label + "/campaign: Earth limb must be lower-left 25% width")
		_check_labels(r22, vp, label + "/campaign")
	_menu._close_campaign_view()
	await _frames(3)
	check(_menu._r21_mc != null and _menu._r21_mc.visible and not mc_margin.visible, label + "/campaign: R21 Mission Control hub not restored after close")
	_menu._close_mission_control_to_title()
	await _frames(2)


func _section_results(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu.set_result_context({"mission_id": "earth_coastal_01", "mission_name": "Coastal Flight / 01", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true}})
	_menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
	await _frames(36)
	var rs := _menu.get_node("ResultsScreen") as Control
	check(rs.is_visible_in_tree(), label + "/results: not visible")
	var r22 = _menu._r22_results
	check(r22 != null and r22.is_visible_in_tree(), label + "/results: R22 Results not visible")
	check(not (rs.get_node("Panel") as Control).is_visible_in_tree(), label + "/results: legacy panel still visible")
	if r22 != null:
		_check_r21_buttons(r22, vp, label + "/results", 44.0)
		check(r22.patch_control.is_visible_in_tree() and _in_view(r22.patch_control, vp), label + "/results: patch outside viewport")
		check(r22.btn_primary.is_visible_in_tree() and _in_view(r22.btn_primary, vp), label + "/results: primary outside viewport")
		_check_labels(r22, vp, label + "/results")
	rs.visible = false
	await _frames(2)


func _section_tech(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu._open_tech_tree()
	await _frames(10)
	var tree := _menu.get_tech_tree_ui() as Control
	check(tree != null and tree.is_visible_in_tree(), label + "/tech: not visible")
	var r22 = tree.r22
	check(r22 != null and r22.is_visible_in_tree(), label + "/tech: R22 Tech Tree not visible")
	if r22 != null:
		_check_r21_buttons(r22.top_bar, vp, label + "/tech", 44.0)
		_check_r21_buttons(r22.sheet, vp, label + "/tech", 44.0)
		check(r22.node_buttons.size() == 30, label + "/tech: expected 30 nodes, got %d" % r22.node_buttons.size())
		var cv_rect: Rect2 = r22.canvas_view.get_global_rect()
		check(_in_view(r22.canvas_view, vp), label + "/tech: canvas outside viewport")
		check(_in_view(r22.sheet, vp) and absf(r22.sheet.get_global_rect().size.y - (92.0 if compact else 116.0)) <= 1.0, label + "/tech: bottom sheet size/position wrong")
		check(absf(cv_rect.end.y - r22.sheet.get_global_rect().position.y) <= 1.5, label + "/tech: canvas overlaps bottom sheet")
		check(_in_view(r22.top_bar, vp), label + "/tech: top bar outside viewport")
		for zb in [r22.btn_zoom_in, r22.btn_zoom_out, r22.btn_fit]:
			check(zb != null and _in_view(zb, vp) and zb.size.x >= 43.5 and zb.size.y >= 43.5, label + "/tech: zoom control missing or small")
		if r22.selected_node_id != "":
			var sel := r22.node_buttons.get(r22.selected_node_id) as Button
			check(sel != null and _inside(sel.get_global_rect(), cv_rect, 2.0), label + "/tech: selected node not visible in canvas")
		else:
			check(r22.lbl_sheet_benefit.text == "All current tech researched, next tier opens in Campaign" and not r22.btn_research.is_visible_in_tree(), label + "/tech: empty-state text wrong")
		_check_labels(r22.top_bar, vp, label + "/tech")
		_check_labels(r22.sheet, vp, label + "/tech")
	_menu._on_tech_tree_closed()
	await _frames(3)


func _section_builder(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(10)
	var b = _menu._builder
	check(b != null and b.is_visible_in_tree(), label + "/builder: not visible")
	var r21 = b.r21_builder
	check(r21 != null and r21.is_visible_in_tree(), label + "/builder: R21 chrome missing")
	if r21 == null:
		return
	var rail: Control = r21.rail as Control
	var tele: Control = r21.telemetry_panel as Control
	check(rail != null and _in_view(rail, vp) and absf(rail.get_global_rect().size.x - (156.0 if compact else 220.0)) <= 1.5, label + "/builder: rail wrong")
	check(tele != null and _in_view(tele, vp) and absf(tele.get_global_rect().size.x - (238.0 if compact else 320.0)) <= 1.5, label + "/builder: telemetry wrong")
	for nm in ["Layout", "Header", "PalettePanel", "StatsPanel", "StackPanel", "PartInfoCard"]:
		var old := b.find_child(nm, true, false) as Control
		check(old != null and not old.is_visible_in_tree(), "%s/builder: legacy %s visible" % [label, nm])
	_check_r21_buttons(r21, vp, label + "/builder", 44.0)
	var env := b.find_child("HangarEnvironment", true, false) as WorldEnvironment
	check(env != null and env.environment != null and env.environment.ambient_light_energy >= 0.5, label + "/builder: hangar ambient too dark")
	check(b.find_child("HangarFill", true, false) != null, label + "/builder: hangar fill light missing")
	_check_labels(r21, vp, label + "/builder")
	b.close_builder()
	await _frames(3)


func _section_preflight(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(6)
	_menu._builder.open_preflight()
	await _frames(8)
	var pre = _menu._builder.r14_preflight
	check(pre != null and pre.is_visible_in_tree(), label + "/preflight: not visible")
	if pre == null:
		return
	pre.sync()
	await _frames(2)
	pre.reflow()
	await _frames(2)
	_check_r21_buttons(pre, vp, label + "/preflight", 44.0)
	for nm in ["TopBarBack", "TopBarHelp", "R14PreflightLaunch", "R22PreflightBack"]:
		var pb := pre.find_child(nm, true, false) as Button
		check(pb != null and pb.is_visible_in_tree() and _in_view(pb, vp), "%s/preflight: button %s missing" % [label, nm])
	for nm2 in ["R22BriefCheck_rocket", "R22BriefCheck_pad", "R22BriefCheck_flight"]:
		var rc := pre.find_child(nm2, true, false) as Control
		check(rc != null and rc.is_visible_in_tree() and _in_view(rc, vp), "%s/preflight: brief row %s missing" % [label, nm2])
	check(pre.pad_art != null and pre.pad_art.is_visible_in_tree() and _in_view(pre.pad_art, vp), label + "/preflight: dawn pad art outside viewport")
	check(pre.pad_art != null and absf(pre.pad_art.position.x - (300.0 if compact else 460.0)) <= 1.0, label + "/preflight: dawn pad not in right column")
	for pair in [[pre.lbl_dv, "Dv"], [pre.lbl_twr, "TWR"], [pre.lbl_mass, "Mass"]]:
		var vl := pair[0] as Label
		check(vl != null and vl.is_visible_in_tree() and _in_view(vl, vp), "%s/preflight: %s outside viewport" % [label, str(pair[1])])
	_check_labels(pre, vp, label + "/preflight")
	_menu._builder.close_preflight()
	_menu._builder.close_builder()
	await _frames(3)


func _section_hangar(vp: Vector2, label: String) -> void:
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(6)
	_menu._builder.open_hangar()
	await _frames(10)
	var hangar = _menu._builder.r14_hangar
	check(hangar != null and hangar.is_visible_in_tree(), label + "/hangar: not visible")
	check(_menu._builder.r21_builder != null and not _menu._builder.r21_builder.visible, label + "/hangar: Builder chrome visible")
	_check_r21_buttons(hangar, vp, label + "/hangar", 44.0)
	var back := hangar.find_child("R14HangarBack", true, false) as Button
	check(back != null and back.text == "Back", label + "/hangar: Back missing")
	check(hangar.find_child("R14MissionBoard", true, false) == null or not (hangar.find_child("R14MissionBoard", true, false) as Control).is_visible_in_tree(), label + "/hangar: separate MISSION button still visible")
	var env := _menu._builder.find_child("HangarEnvironment", true, false) as WorldEnvironment
	check(env != null and env.environment != null and env.environment.ambient_light_energy >= 0.5, label + "/hangar: preview ambient too dark")
	check(_menu._builder.find_child("HangarFill", true, false) != null, label + "/hangar: preview fill light missing")
	check(_rect_in_view(hangar.preview_rect, vp), label + "/hangar: preview rect outside viewport")
	check(absf(hangar.preview_rect.position.x - vp.x * 0.4) <= 1.5, label + "/hangar: preview not right 60%%")
	_check_labels(hangar, vp, label + "/hangar")
	_menu._builder.close_hangar()
	_menu._builder.close_builder()
	await _frames(3)


func _section_flight(vp: Vector2, label: String, compact: bool) -> void:
	await _start_orbit()
	await _frames(12)
	var hud = _gm.hud_controller
	check(hud != null and hud.is_visible_in_tree(), label + "/hud: HUD not visible")
	hud.set_hud_mode("simple")
	await _frames(4)
	var fhud = hud.flight_hud as Control
	check(fhud != null and fhud.is_visible_in_tree(), label + "/hud: flight HUD layer missing")
	check(hud.hud_layer.visible and not hud.map_layer.visible, label + "/hud: layer state wrong for flight")
	check(hud.is_simple(), label + "/hud: default mode must be Simple")
	for c in fhud.static_controls():
		var rr: Rect2 = c["rect"]
		check(_rect_in_view(rr, vp), "%s/hud: %s outside viewport: %s" % [label, str(c.get("id", "?")), str(rr)])
		check(rr.size.x >= 43.5 and rr.size.y >= 43.5, "%s/hud: %s below 44 px: %s" % [label, str(c.get("id", "?")), str(rr)])
	# Advanced HUD shows data rows and the DATA drawer key inside the viewport.
	hud.set_hud_mode("pro")
	await _frames(5)
	check(hud.is_advanced(), label + "/hud-pro: Advanced mode not active")
	if not hud.countdown_active():
		var drawer_rect: Rect2 = fhud.control_rect("data")
		check(drawer_rect.size.x >= 43.5 and drawer_rect.size.y >= 43.5 and _rect_in_view(drawer_rect, vp), label + "/hud-pro: DATA drawer key missing/outside viewport")
	for c in fhud.static_controls():
		var rr2: Rect2 = c["rect"]
		check(_rect_in_view(rr2, vp), "%s/hud-pro: %s outside viewport: %s" % [label, str(c.get("id", "?")), str(rr2)])
	hud.set_hud_mode("simple")
	await _frames(3)
	# Map screen.
	var opened: bool = hud.toggle_orbit_map()
	await _frames(8)
	check(opened and hud.orbit_map != null and hud.orbit_map.visible, label + "/map: map did not open")
	check(not hud.hud_layer.visible, label + "/map: HUD layer visible over map")
	var map = hud.orbit_map
	var mr: Rect2 = map.map_rect()
	check(mr.size.x > 100.0 and mr.size.y > 60.0 and _rect_in_view(mr, vp), label + "/map: map rect outside viewport")
	for c in map.controls_for_test():
		var cr: Rect2 = c["rect"]
		check(_rect_in_view(cr, vp), "%s/map: control %s outside viewport: %s" % [label, str(c["id"]), str(cr)])
		check(cr.size.x >= 43.5 and cr.size.y >= 43.5, "%s/map: control %s below 44 px: %s" % [label, str(c["id"]), str(cr)])
	hud.toggle_orbit_map()
	await _frames(4)
	_gm.return_to_menu()
	await _frames(8)


func _section_pause(vp: Vector2, label: String) -> void:
	await _start_orbit()
	await _frames(10)
	_gm.toggle_pause()
	await _frames(8)
	var pause = _menu._r14_pause
	check(pause != null and pause.is_visible_in_tree(), label + "/pause: pause sheet missing")
	if pause != null:
		check(_rect_in_view(pause.sheet_rect, vp), "%s/pause: sheet outside viewport: %s" % [label, str(pause.sheet_rect)])
		var rects: Array = []
		for raw in pause.controls:
			var rr: Rect2 = raw["rect"]
			check(_rect_in_view(rr, vp), "%s/pause: control %s outside viewport: %s" % [label, str(raw["id"]), str(rr)])
			check(rr.size.x >= 43.5 and rr.size.y >= 43.5, "%s/pause: control %s below 44 px: %s" % [label, str(raw["id"]), str(rr)])
			for prev in rects:
				check(not _overlap(rr, prev), "%s/pause: controls overlap" % label)
			rects.append(rr)
	_gm.toggle_pause()
	await _frames(3)
	_gm.return_to_menu()
	await _frames(8)


func _section_help(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	_menu.show_controls(true, "flight_landing")
	await _frames(10)
	var cp := _menu.get_node("ControlsPanel") as Control
	var help = _menu.get_help_screen()
	check(cp != null and cp.is_visible_in_tree() and help != null, label + "/help: help not visible")
	var panel := cp.find_child("HelpScreen", true, false) as Control
	var root := cp.find_child("HelpRoot", true, false) as Control
	check(panel != null and _in_view(panel, vp), label + "/help: HelpScreen outside viewport")
	if panel != null and root != null:
		check(root.get_global_rect().end.y >= panel.get_global_rect().end.y - 24.0, "%s/help: HelpRoot collapsed (root %s vs panel %s)" % [label, str(root.get_global_rect()), str(panel.get_global_rect())])
	var topic := cp.find_child("HelpTopicScroll", true, false) as Control
	if topic == null:
		topic = help._topic_scroll as Control
	if compact:
		check(topic != null and not topic.is_visible_in_tree(), label + "/help: compact topic chips still take body height")
	var ascroll := help._article_scroll as Control
	check(ascroll != null and ascroll.is_visible_in_tree() and _in_view(ascroll, vp), label + "/help: article list outside viewport")
	if ascroll != null:
		check(ascroll.get_global_rect().size.y >= 80.0, "%s/help: article list collapsed height %.1f" % [label, ascroll.get_global_rect().size.y])
		var selected: Button = null
		for raw in help._article_list.get_children():
			var b := raw as Button
			if b != null and b.is_visible_in_tree() and str(b.name) == "HelpArticle_" + help._slug(help.current_article_id):
				selected = b
				break
		check(selected != null, label + "/help: selected article button missing")
		if selected != null:
			check(_inside(selected.get_global_rect(), ascroll.get_global_rect(), 2.0), "%s/help: selected article not scrolled into view: %s vs %s" % [label, str(selected.get_global_rect()), str(ascroll.get_global_rect())])
	var reader := help._reader as Control
	check(reader != null and reader.is_visible_in_tree() and _in_view(reader, vp), label + "/help: reader outside viewport")
	if compact:
		var tabs: Array = []
		for raw in cp.find_children("HelpCatBar_*", "Button", true, false):
			var tb := raw as Button
			if tb != null and tb.is_visible_in_tree():
				tabs.append(tb)
				check(tb.get_global_rect().size.x >= 87.5 and tb.get_global_rect().size.y >= 43.5, "%s/help: compact tab %s below target: %s" % [label, str(tb.name), str(tb.get_global_rect())])
				check(_rect_in_view(tb.get_global_rect(), vp), "%s/help: compact tab %s outside viewport" % [label, str(tb.name)])
		check(tabs.size() == 5, "%s/help: expected 5 compact tabs, got %d" % [label, tabs.size()])
	_check_labels(cp, vp, label + "/help")
	_menu.show_controls(false)
	await _frames(3)


func run() -> void:
	_reset()
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(4)
	_menu = _main.get_node("UI/Menu")
	_gm = _main.get_node("GameManager")
	for sz in SIZES:
		var vp: Vector2 = sz
		var key := "%dx%d" % [int(vp.x), int(vp.y)]
		var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
		get_root().content_scale_size = Vector2i(int(vp.x), int(vp.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(vp.x), int(vp.y))
		await _frames(4)
		_menu._set_tier(QualityTier.Tier.HIGH)
		await _frames(2)
		await _section_title(vp, key, compact)
		await _section_mc(vp, key, compact)
		await _section_campaign(vp, key)
		await _section_results(vp, key, compact)
		await _section_tech(vp, key, compact)
		await _section_builder(vp, key, compact)
		await _section_preflight(vp, key, compact)
		await _section_hangar(vp, key)
		await _section_flight(vp, key, compact)
		await _section_pause(vp, key)
		await _section_help(vp, key, compact)
	print("ROUND14F_REAL_LAYOUT checks=%d failures=%d" % [checks_run, failures.size()])
	for f in failures:
		print("FAIL: " + str(f))
	quit(0 if failures.is_empty() else 1)
