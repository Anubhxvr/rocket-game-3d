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
	_check_buttons(mc, ["BtnMissionControlHelp", "BtnMissionControlBack", "BtnBuildRocket", "BtnLaunchSelected", "BtnBriefMC", "BtnCampaignMC", "BtnTechTreeMC", "BtnInterplanetary", "BtnFreeFlightMC"], vp, label + "/mc")
	var title_lbl := mc.find_child("LblTitle", true, false) as Label
	var help_btn := mc.find_child("BtnMissionControlHelp", true, false) as Control
	if title_lbl != null and help_btn != null:
		check(not _overlap(title_lbl.get_global_rect(), help_btn.get_global_rect()), "%s/mc: rank title overlaps help button (%s vs %s)" % [label, str(title_lbl.get_global_rect()), str(help_btn.get_global_rect())])
	var ring := mc.find_child("R13MCXPRing", true, false) as Control
	check(ring != null and _in_view(ring, vp), label + "/mc: XP ring outside viewport")
	if ring != null:
		var unit_txt := str(ring.get("unit"))
		var val_txt := str(int(round(float(ring.get("value")))))
		var vf: Font = UITokensScript.mono_font(UITokensScript.WEIGHT_SEMIBOLD)
		var vw: float = vf.get_string_size(val_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var uw: float = 0.0
		if unit_txt != "":
			uw = UITokensScript.body_font(UITokensScript.WEIGHT_MEDIUM).get_string_size(unit_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 3.0
		check(vw + uw <= 50.0, "%s/mc: XP ring value+unit %.1f spills out of the ring (unit='%s')" % [label, vw + uw, unit_txt])
	var tag := mc.find_child("LblActiveTag", true, false) as Control
	check(tag != null and not tag.is_visible_in_tree(), label + "/mc: legacy ACTIVE MISSION tag still visible")
	var hero := mc.find_child("ActiveMissionCard", true, false) as PanelContainer
	if hero != null:
		var hsb := hero.get_theme_stylebox("panel")
		if hsb is StyleBoxFlat:
			check((hsb as StyleBoxFlat).content_margin_left >= 12.0, "%s/mc: hero content margin %.1f < 12" % [label, (hsb as StyleBoxFlat).content_margin_left])
	var world_scroll := mc.find_child("WorldStripScroll", true, false) as ScrollContainer
	var world_grid := mc.find_child("PlanetGrid", true, false) as GridContainer
	check(world_scroll != null and _in_view(world_scroll, vp), label + "/mc: world strip outside viewport")
	if world_scroll != null and world_grid != null:
		if compact:
			check(world_grid.columns == 9 and world_scroll.size.y <= 104.0, "%s/mc: compact world strip should be 9 cols <=104 high, got %d cols %.1f" % [label, world_grid.columns, world_scroll.size.y])
		else:
			check(world_grid.columns == 4 and world_scroll.size.y >= 268.0, "%s/mc: desktop world strip should be 4 cols >=268 high, got %d cols %.1f" % [label, world_grid.columns, world_scroll.size.y])
			var sr := world_scroll.get_global_rect()
			for raw in mc.find_children("PlanetButton_*", "Button", true, false):
				var pb := raw as Button
				if pb != null and pb.is_visible_in_tree():
					check(_inside(pb.get_global_rect(), sr, 2.0), "%s/mc: planet %s outside desktop world strip %s" % [label, str(pb.name), str(pb.get_global_rect())])
	var actions := mc.find_child("Actions", true, false) as HBoxContainer
	if actions != null:
		check(actions.get_theme_constant("separation") >= 6, "%s/mc: actions separation < 6" % label)
		for raw in actions.get_children():
			var ab := raw as Button
			if ab != null and ab.is_visible_in_tree():
				check(ab.custom_minimum_size.x >= 108.0, "%s/mc: action %s min width %.1f < 108" % [label, str(ab.name), ab.custom_minimum_size.x])
	var hub := mc.find_child("R13HubGrid", true, false) as GridContainer
	if hub != null:
		check(hub.columns == (2 if compact else 4), "%s/mc: hub columns %d wrong" % [label, hub.columns])
	var diag = mc.find_child("R13HeroDiagram", true, false)
	if diag != null and diag.is_visible_in_tree():
		_orbit_inside(diag, label + "/mc")
	_check_labels(mc, vp, label + "/mc")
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
	_check_buttons(cv, ["BtnStepIndex", "BtnCampaignHelp", "BtnCampaignBack"], vp, label + "/campaign")
	var dim := cv.find_child("CampaignDim", true, false) as ColorRect
	check(dim != null and dim.color.a >= 0.95, "%s/campaign: dim alpha %.2f < 0.95" % [label, dim.color.a if dim != null else -1.0])
	var mc_margin := _menu.get_node("MissionControl").get_node_or_null("Margin") as Control
	check(mc_margin != null and not mc_margin.visible, label + "/campaign: MissionControl body still visible under Campaign")
	var prog := cv.find_child("R13CampaignProgress", true, false) as Control
	var scroll := cv.find_child("CampaignScroll", true, false) as ScrollContainer
	check(prog != null and scroll != null and _in_view(prog, vp) and _in_view(scroll, vp), label + "/campaign: progress/scroll outside viewport")
	if prog != null and scroll != null:
		check(prog.get_global_rect().end.y <= scroll.get_global_rect().position.y + 1.0, "%s/campaign: progress overlaps scroll (%s vs %s)" % [label, str(prog.get_global_rect()), str(scroll.get_global_rect())])
		var list := cv.find_child("CampaignList", true, false) as Control
		if list != null:
			var top_y := float(scroll.scroll_vertical)
			var top_child: Control = null
			for ch in list.get_children():
				var c := ch as Control
				if c != null and c.position.y <= top_y + 1.0 and c.position.y + c.size.y > top_y + 1.0:
					top_child = c
					break
			check(top_child != null and str(top_child.name).begins_with("CampaignWorldRow_"), "%s/campaign: scroll top is not a world heading (top=%s scroll=%d)" % [label, str(top_child.name) if top_child != null else "<none>", scroll.scroll_vertical])
	_check_labels(cv, vp, label + "/campaign")
	_menu._close_campaign_view()
	await _frames(3)
	check(mc_margin != null and mc_margin.visible, label + "/campaign: MissionControl body not restored after close")
	_menu._close_mission_control_to_title()
	await _frames(2)


func _section_results(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu.set_result_context({"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true}})
	_menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
	# Wait for the staged reveal (bounded) like the capture tool now does.
	var waited := 0
	while _menu.is_results_sequence_active() and waited < 360:
		await _frames(1)
		waited += 1
	await _frames(12)
	check(not _menu.is_results_sequence_active(), label + "/results: reveal did not finish")
	var rs := _menu.get_node("ResultsScreen") as Control
	check(rs.is_visible_in_tree(), label + "/results: not visible")
	var panel := rs.get_node_or_null("Panel") as Control
	check(panel != null and _in_view(panel, vp), label + "/results: panel outside viewport")
	_check_buttons(rs, ["BtnNextStep", "BtnRestart", "BtnMissionControl", "BtnTitle", "BtnResultBrief", "BtnResultShare"], vp, label + "/results")
	for nm in ["R13VerdictBanner", "R13Headline", "R13Telemetry", "R13SparkRow", "R13XpRow"]:
		var c := rs.find_child(nm, true, false) as Control
		check(c != null and c.is_visible_in_tree() and _in_view(c, vp), "%s/results: %s missing/outside viewport" % [label, nm])
		if c != null:
			check(c.modulate.a >= 0.99, "%s/results: %s still fading alpha=%.2f" % [label, nm, c.modulate.a])
	if not compact:
		var oc := _menu.outcome_card as Control
		check(oc != null and oc.is_visible_in_tree() and oc.modulate.a >= 0.99, label + "/results: outcome card not settled")
	_check_labels(rs, vp, label + "/results")
	rs.visible = false


func _section_tech(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu._open_tech_tree()
	await _frames(10)
	var tree := _menu.get_tech_tree_ui() as Control
	check(tree != null and tree.is_visible_in_tree(), label + "/tech: not visible")
	_check_buttons(tree, ["BtnTechHelp", "BtnTechBack", "R14TreeUnlock", "R14TreeDetailHelp"], vp, label + "/tech")
	var art = tree.r14_art
	var ring := tree.find_child("R14TreeXPRing", true, false) as Control
	check(ring != null and _in_view(ring, vp), label + "/tech: XP ring outside viewport")
	if ring != null:
		check(ring.position.x >= 24.0, "%s/tech: XP ring clipped at left x=%.1f" % [label, ring.position.x])
	var scroll := tree.find_child("TechScroll", true, false) as ScrollContainer
	check(scroll != null and _in_view(scroll, vp), label + "/tech: scroll outside viewport")
	var first_btn: Button = null
	var first_panel: Control = null
	for raw in tree.find_children("TechNode_*", "Button", true, false):
		var b := raw as Button
		if b != null and b.is_visible_in_tree():
			first_btn = b
			break
	if first_btn != null and scroll != null:
		var br := first_btn.get_global_rect()
		var sr := scroll.get_global_rect()
		check(br.position.y >= sr.position.y - 1.0 and br.end.y <= sr.end.y + 1.0, "%s/tech: first node not fully visible at scroll top: node=%s scroll=%s" % [label, str(br), str(sr)])
		var tp := first_btn.get_parent().get_parent().get_parent() as Control
		if tp != null:
			first_panel = tp
			check(br.position.y >= tp.get_global_rect().position.y + 44.0, "%s/tech: tier header too short, node starts at +%.1f" % [label, br.position.y - tp.get_global_rect().position.y])
	if art != null:
		var dr: Rect2 = art.detail_rect
		check(_rect_in_view(dr, vp), "%s/tech: detail sheet outside viewport: %s" % [label, str(dr)])
		if compact:
			check(dr.size.y <= 132.0, "%s/tech: compact detail sheet too tall: %.1f" % [label, dr.size.y])
			if scroll != null:
				check(dr.position.y >= scroll.get_global_rect().end.y - 1.0, "%s/tech: compact detail sheet overlaps scroll (%s vs %s)" % [label, str(dr), str(scroll.get_global_rect())])
		else:
			if scroll != null:
				check(scroll.get_global_rect().end.x <= dr.position.x - 8.0, "%s/tech: scroll overlaps desktop detail sheet" % label)
	_check_labels(tree, vp, label + "/tech")
	_menu._on_tech_tree_closed()
	await _frames(3)


func _section_builder(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(10)
	var b = _menu._builder
	check(b != null and b.is_visible_in_tree(), label + "/builder: not visible")
	_check_buttons(b, ["BtnHangar", "BtnPreflight", "BtnBuilderHelp", "BtnCloseTop"], vp, label + "/builder")
	var wscroll := b.find_child("WorldChipsScroll", true, false) as ScrollContainer
	check(wscroll != null and (compact or _in_view(wscroll, vp)), label + "/builder: WorldChipsScroll missing/outside viewport")
	if wscroll != null:
		check(wscroll.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED, label + "/builder: world chips row does not scroll horizontally")
		var sr := wscroll.get_global_rect()
		var first_y := -9999.0
		var chips: Array = []
		for raw in b.find_children("WorldChip_*", "Button", true, false):
			var chip := raw as Button
			if chip == null or not chip.is_visible_in_tree():
				continue
			var cr := chip.get_global_rect()
			chips.append(chip)
			if first_y < -9000.0:
				first_y = cr.position.y
			check(absf(cr.position.y - first_y) <= 1.0, "%s/builder: world chip %s not on one row (y=%.1f vs %.1f)" % [label, str(chip.name), cr.position.y, first_y])
			check(cr.position.y >= sr.position.y - 1.0 and cr.end.y <= sr.end.y + 1.0, "%s/builder: world chip %s outside row rect %s" % [label, str(chip.name), str(cr)])
			check(chip.custom_minimum_size.x >= 87.5 and chip.custom_minimum_size.y >= 87.5, "%s/builder: world chip %s below 88" % [label, str(chip.name)])
		check(chips.size() == 9, "%s/builder: expected 9 world chips, got %d" % [label, chips.size()])
	if compact:
		var lm := b.get_node_or_null("Layout") as MarginContainer
		check(lm != null and lm.get_theme_constant("margin_left") == 10 and lm.get_theme_constant("margin_right") == 6 and lm.get_theme_constant("margin_top") == 6 and lm.get_theme_constant("margin_bottom") == 6, label + "/builder: compact margins wrong")
	var env := b.find_child("HangarEnvironment", true, false) as WorldEnvironment
	check(env != null and env.environment != null and env.environment.ambient_light_energy >= 0.5, label + "/builder: hangar ambient too dark")
	check(b.find_child("HangarFill", true, false) != null, label + "/builder: hangar fill light missing")
	_check_labels(b, vp, label + "/builder")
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
	var pre_btns := ["R14PreflightClose", "R14PreflightEdit", "R14PreflightLaunch"]
	if pre.launch_disabled:
		pre_btns.append("R14PreflightFix")
	_check_buttons(pre, pre_btns, vp, label + "/preflight")
	var tel := pre.telemetry as Control
	check(tel != null and _in_view(tel, vp), label + "/preflight: telemetry outside viewport")
	if compact and tel != null:
		check(tel.position.x >= 230.0, "%s/preflight: compact telemetry starts at x=%.1f (overlaps rocket name)" % [label, tel.position.x])
		var design = _menu._builder.get_current_design()
		var dname := str(design.design_name) if design != null and str(design.design_name) != "" else "Custom Rocket"
		var name_x: float = pre.rocket_rect.position.x + 12.0 + UITokensScript.text_width("ROCKET", "micro", 0.04) + 10.0
		var name_w: float = UITokensScript.text_width(dname, "label")
		check(name_x + name_w <= tel.position.x - 4.0, "%s/preflight: rocket name spills under telemetry (%.1f > %.1f)" % [label, name_x + name_w, tel.position.x - 4.0])
		for i in pre.check_panels.size():
			var p := pre.check_panels[i] as Control
			if p != null and p.visible:
				check(p.position.x >= 230.0, "%s/preflight: check row %d starts at x=%.1f" % [label, i, p.position.x])
				check(not _overlap(p.get_global_rect(), pre.launch_btn.get_global_rect()), "%s/preflight: check row %d overlaps Launch" % [label, i])
	var diag = pre.orbit_diagram
	_orbit_inside(diag, label + "/preflight")
	if diag != null:
		check(_rect_in_view(diag.get_global_rect(), vp), label + "/preflight: orbit diagram outside viewport")
		check(diag.get_global_rect().position.x >= pre.mission_rect.position.x - 1.0 and diag.get_global_rect().end.x <= pre.mission_rect.end.x + 1.0, label + "/preflight: orbit diagram outside mission card")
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
	_check_buttons(hangar, ["R14HangarBack", "R14EnterEditor", "R14MissionBoard"], vp, label + "/hangar")
	var back := hangar.find_child("R14HangarBack", true, false) as Button
	if back != null:
		check(back.alignment == HORIZONTAL_ALIGNMENT_RIGHT, label + "/hangar: BACK label is not right-aligned")
		var sb := back.get_theme_stylebox("normal")
		if sb is StyleBoxFlat:
			check((sb as StyleBoxFlat).content_margin_left >= 32.0 and (sb as StyleBoxFlat).content_margin_right >= 8.0, label + "/hangar: BACK content margins wrong")
	var env := _menu._builder.find_child("HangarEnvironment", true, false) as WorldEnvironment
	check(env != null and env.environment != null and env.environment.ambient_light_energy >= 0.5, label + "/hangar: preview ambient too dark")
	check(_menu._builder.find_child("HangarFill", true, false) != null, label + "/hangar: preview fill light missing")
	check(_rect_in_view(hangar.preview_rect, vp), label + "/hangar: preview rect outside viewport")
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
	var r14 = hud.get_round14_hud() as Control
	check(r14 != null and r14.is_visible_in_tree(), label + "/hud: R14 overlay missing")
	var simple_cluster := hud.simple_cluster as Control
	check(simple_cluster != null and simple_cluster.is_visible_in_tree() and _in_view(simple_cluster, vp), label + "/hud: SimpleCluster missing/outside viewport")
	var map_c := hud.map_container as Control
	var nav_c := hud.navball_container as Control
	if compact:
		check(r14.get("simple_compact") == true, label + "/hud: simple_compact flag not set")
		check(map_c != null and not map_c.is_visible_in_tree(), label + "/hud: legacy MapContainer visible over Simple HUD")
		check(nav_c != null and nav_c.modulate.a <= 0.01, "%s/hud: navball artwork visible over Simple HUD (alpha %.2f)" % [label, nav_c.modulate.a if nav_c != null else -1.0])
		for nm in ["R14ThrottleRing", "R14DeltaVBar", "R14AltTape", "R14Attitude", "R14StageActive", "R14StageNext"]:
			var c := r14.find_child(nm, true, false) as Control
			check(c != null and c.modulate.a <= 0.01, "%s/hud: %s artwork visible over Simple HUD (alpha %.2f)" % [label, nm, c.modulate.a if c != null else -1.0])
	else:
		check(not (r14.get("simple_compact") == true), label + "/hud: desktop simple must not use simple_compact")
		var controls := hud.get_node_or_null("ControlsBar") as Control
		var ring := r14.find_child("R14ThrottleRing", true, false) as Control
		check(controls != null and controls.is_visible_in_tree(), label + "/hud: ControlsBar missing")
		check(ring != null and ring.modulate.a >= 0.99, label + "/hud: throttle ring hidden on desktop simple")
		if controls != null and ring != null:
			check(ring.get_global_rect().end.y <= controls.get_global_rect().position.y - 4.0, "%s/hud: throttle cluster overlaps ControlsBar (ring end %.1f, bar top %.1f)" % [label, ring.get_global_rect().end.y, controls.get_global_rect().position.y])
		for nm in ["R14ThrottleRing", "R14DeltaVBar", "R14AltTape", "R14Attitude", "R14StageActive"]:
			var c2 := r14.find_child(nm, true, false) as Control
			check(c2 != null and _in_view(c2, vp), "%s/hud: %s outside viewport" % [label, nm])
	# Advanced HUD (motion/telemetry overlay) must stay visible and inside the viewport.
	hud.set_hud_mode("pro")
	await _frames(5)
	var pro := hud.pro_panel as Control
	check(pro != null and pro.is_visible_in_tree() and _in_view(pro, vp), label + "/hud-pro: Pro panel missing/outside viewport")
	check(nav_c != null and nav_c.is_visible_in_tree() and nav_c.modulate.a >= 0.99, label + "/hud-pro: navball hidden in Advanced")
	check(not (r14.get("simple_compact") == true), label + "/hud-pro: simple_compact still set in Advanced")
	for nm in ["R14ThrottleRing", "R14DeltaVBar", "R14AltTape", "R14Attitude", "R14StageActive"]:
		var c3 := r14.find_child(nm, true, false) as Control
		check(c3 != null and c3.modulate.a >= 0.99 and _in_view(c3, vp), "%s/hud-pro: %s hidden/outside viewport" % [label, nm])
	hud.set_hud_mode("simple")
	await _frames(3)
	# Map screen.
	var opened: bool = hud.toggle_orbit_map()
	await _frames(8)
	check(opened and hud.orbit_map != null and hud.orbit_map.visible, label + "/map: map did not open")
	var map = hud.orbit_map
	var r14m = map.r14_map
	check(r14m != null and r14m.is_visible_in_tree(), label + "/map: R14 map overlay missing")
	check(map.has_method("legacy_text_suppressed") and bool(map.legacy_text_suppressed()), label + "/map: legacy map geometry/text not suppressed under R14 layer")
	var mr: Rect2 = map.map_rect()
	check(_rect_in_view(mr, vp), label + "/map: map rect outside viewport")
	if r14m != null:
		for nm2 in ["diagram_rect", "data_card_rect", "legend_rect", "scale_rect"]:
			var rr: Rect2 = r14m.get(nm2)
			check(_rect_in_view(rr, vp), "%s/map: %s outside viewport: %s" % [label, nm2, str(rr)])
		check(not _overlap(r14m.diagram_rect, r14m.data_card_rect), label + "/map: diagram overlaps data card")
		var pr: Rect2 = r14m.pill_row.get_global_rect()
		check(_rect_in_view(pr, vp) and pr.position.x >= mr.position.x - 1.0 and pr.end.x <= mr.end.x + 1.0 and pr.position.y >= mr.position.y - 1.0 and pr.end.y <= mr.end.y + 1.0, "%s/map: warp pills spill outside map rect: %s vs %s" % [label, str(pr), str(mr)])
		check(not _overlap(r14m.diagram_rect, pr) and not _overlap(r14m.data_card_rect, pr), label + "/map: pills overlap diagram/data card")
		for raw in r14m.pill_buttons.values():
			var pb := raw as Button
			check(pb != null and pb.is_visible_in_tree() and _rect_in_view(pb.get_global_rect(), vp), "%s/map: pill %s outside viewport" % [label, str(pb.name) if pb != null else "?"])
	_check_buttons(map, ["MapBtnBack", "MapBtnCentre", "MapBtnZoomIn", "MapBtnZoomOut"], vp, label + "/map")
	hud.toggle_orbit_map()
	await _frames(4)
	_gm.return_to_menu()
	await _frames(8)


func _section_pause(vp: Vector2, label: String) -> void:
	await _start_orbit()
	await _frames(10)
	_menu.show_pause(true)
	await _frames(8)
	var pause = _menu._r14_pause
	check(pause != null and pause.is_visible_in_tree(), label + "/pause: PauseArt missing")
	if pause != null:
		check(_rect_in_view(pause.sheet_rect, vp), "%s/pause: sheet outside viewport: %s" % [label, str(pause.sheet_rect)])
		var rects: Array = []
		for r in pause.row_rects:
			var rr := r as Rect2
			check(_rect_in_view(rr, vp), "%s/pause: row outside viewport: %s" % [label, str(rr)])
			for prev in rects:
				check(not _overlap(rr, prev), "%s/pause: rows overlap" % label)
			rects.append(rr)
		check(pause.row_rects.size() == 5, label + "/pause: expected 5 rows")
	_check_buttons(_menu.get_node("PauseMenu"), ["BtnResume", "BtnMissionControlPause", "BtnRestart", "BtnControls", "BtnSettings"], vp, label + "/pause")
	_menu.show_pause(false)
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
