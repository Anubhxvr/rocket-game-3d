extends SceneTree
## Round 14b layout regression checks: all 12 player screens at 844x390 and
## 1280x720. Verifies key controls stay in the viewport with >=88 px targets,
## no overlapping sibling controls or text, no legacy screen showing through a
## new overlay, and single-line label text fits its rect. Also checks that the
## flight HUD is visible in a real mission and that Map opens through the HUD
## and hides the HUD layer while it is open.

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720)]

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


func _in_viewport(c: Control, vp: Vector2) -> bool:
	if c == null or not is_instance_valid(c) or not c.is_visible_in_tree():
		return false
	return _rect_in_view(c.get_global_rect(), vp)


func _is_hidden(root: Node, nm: String) -> bool:
	var c := root.find_child(nm, true, false) as Control
	if c == null:
		return true
	return not c.is_visible_in_tree()


func _count_visible(root: Node, cls: String = "Control") -> int:
	var n := 0
	for raw in root.find_children("*", cls, true, false):
		var c := raw as Control
		if c != null and c.is_visible_in_tree():
			n += 1
	return n


func _find_visible_button(root: Node, nm: String) -> Button:
	var c := root.find_child(nm, true, false) as Button
	if c == null or not is_instance_valid(c) or not c.is_visible_in_tree():
		return null
	return c


func _find_visible_control(root: Node, nm: String) -> Control:
	var c := root.find_child(nm, true, false) as Control
	if c == null or not is_instance_valid(c) or not c.is_visible_in_tree():
		return null
	return c

func _check_button_in_view(root: Node, nm: String, vp: Vector2, label: String) -> Control:
	var b := _find_visible_control(root, nm)
	if not check(b != null, "%s: control %s is not visible" % [label, nm]):
		return null
	var r := b.get_global_rect()
	check(r.size.x >= 87.5 and r.size.y >= 87.5, "%s: %s target below 88 px: %s" % [label, nm, str(r)])
	check(_rect_in_view(r, vp), "%s: %s outside viewport %s: %s" % [label, nm, str(vp), str(r)])
	return b


func _check_controls(root: Node, names: Array, vp: Vector2, label: String) -> Array:
	var rects: Array = []
	for nm in names:
		var b := _check_button_in_view(root, str(nm), vp, label)
		if b != null:
			rects.append([str(nm), b.get_global_rect()])
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not _overlap(rects[i][1], rects[j][1]), "%s: %s overlaps %s (%s vs %s)" % [label, str(rects[i][0]), str(rects[j][0]), str(rects[i][1]), str(rects[j][1])])
	return rects


func _check_all_visible_buttons(root: Node, vp: Vector2, label: String, ignore: Array = []) -> void:
	var rects: Array = []
	for raw in root.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var skip := false
		for ig in ignore:
			if b.name == str(ig):
				skip = true
				break
		if skip:
			continue
		var r := b.get_global_rect()
		if r.size.x < 1.0 or r.size.y < 1.0:
			continue
		check(r.size.x >= 87.5 and r.size.y >= 87.5, "%s: button %s below 88 px: %s" % [label, str(b.name), str(r)])
		check(_rect_in_view(r, vp), "%s: button %s outside viewport %s: %s" % [label, str(b.name), str(vp), str(r)])
		rects.append([str(b.name), r])
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not _overlap(rects[i][1], rects[j][1]), "%s: button %s overlaps %s" % [label, str(rects[i][0]), str(rects[j][0])])


func _check_label_fit(root: Node, vp: Vector2, label: String, ignore: Array = []) -> void:
	for raw in root.find_children("*", "Label", true, false):
		var l := raw as Label
		if l == null or not l.is_visible_in_tree():
			continue
		if l.text.strip_edges() == "":
			continue
		var skip := false
		for ig in ignore:
			if l.name == str(ig):
				skip = true
				break
		if skip:
			continue
		var r := l.get_global_rect()
		if r.size.x < 2.0 or r.size.y < 2.0 or not _rect_in_view(r, vp, 2.0):
			continue
		if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			continue
		var font: Font = l.get_theme_font("font")
		var fs: int = l.get_theme_font_size("font_size")
		if font == null:
			continue
		var lines := l.text.split("\n")
		for ln in lines:
			var w: float = font.get_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			check(w <= r.size.x + 2.0, "%s: label %s text overflows rect: text=%.1f rect=%.1f '%s'" % [label, str(l.name), w, r.size.x, str(ln).substr(0, 40)])


func _clipped_by_ancestor_scroll(c: Control, r: Rect2) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			var vr := (p as Control).get_global_rect()
			if r.position.x < vr.position.x - 1.0 or r.end.x > vr.end.x + 1.0 or r.position.y < vr.position.y - 1.0 or r.end.y > vr.end.y + 1.0:
				return true
		p = p.get_parent()
	return false


func _check_text_overlap(root: Node, vp: Vector2, label: String, ignore: Array = []) -> void:
	var rects: Array = []
	for raw in root.find_children("*", "Label", true, false):
		var l := raw as Label
		if l == null or not l.is_visible_in_tree():
			continue
		if l.text.strip_edges() == "":
			continue
		var skip := false
		for ig in ignore:
			if l.name == str(ig):
				skip = true
				break
		if skip:
			continue
		var r := l.get_global_rect()
		if r.size.x < 4.0 or r.size.y < 4.0 or not _rect_in_view(r, vp, 2.0):
			continue
		if _clipped_by_ancestor_scroll(l, r):
			continue
		rects.append([str(l.name) + ":" + l.text.substr(0, 18), r])
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not _overlap(rects[i][1], rects[j][1], 2.0), "%s: label %s overlaps %s" % [label, str(rects[i][0]), str(rects[j][0])])


func _has_parent_named(c: Control, nm: String) -> bool:
	var p := c.get_parent()
	while p != null:
		if str(p.name) == nm:
			return true
		p = p.get_parent()
	return false


func _check_hidden_names(root: Node, names: Array, label: String) -> void:
	for nm in names:
		var c := root.find_child(str(nm), true, false) as Control
		if c != null:
			check(not c.is_visible_in_tree(), "%s: legacy %s is still visible" % [label, str(nm)])


func _section_title(vp: Vector2, label: String) -> void:
	# R1 Title: no panel, 44 px targets, one amber primary, five rows.
	_menu.show_title(true)
	_menu._refresh_resume_cards()
	_menu._layout_responsive()
	await _frames(5)
	var title := _menu.get_node("TitleScreen") as Control
	var r18 = _menu._r18_title
	check(r18 != null and r18.root != null, label + ": R18Title missing")
	if r18 == null or r18.root == null:
		return
	var panel := title.get_node_or_null("Panel") as Control
	check(panel != null and not panel.is_visible_in_tree(), label + ": old title glass panel must be hidden")
	var names_all: Array = []
	for raw in title.find_children("*", "Button", true, false):
		var b := raw as Button
		if b != null and b.is_visible_in_tree():
			names_all.append(str(b.name))
			var r := b.get_global_rect()
			check(r.size.x >= 43.5 and r.size.y >= 43.5, "%s/title: button %s below 44 px: %s" % [label, str(b.name), str(r)])
			check(_rect_in_view(r, vp, 1.0), "%s/title: button %s outside viewport: %s" % [label, str(b.name), str(r)])
	check(names_all.size() >= 9, "%s: expected >=9 visible title buttons, got %d" % [label, names_all.size()])
	_check_hidden_names(title, ["Eyebrow", "Title", "Subtitle", "LblActiveMission", "LblActivePlanet", "LblMissionInfo", "LblRocketInfo", "LblProgress", "Brief"], label + "/title")
	for nm in ["R18Title", "TitleBrand", "TitleScrim", "TitlePilotChip", "TitleLayout"]:
		var c := title.find_child(nm, true, false) as Control
		check(c != null and _in_viewport(c, vp), "%s: %s outside viewport or missing" % [label, nm])
	check(r18.rows.size() == 5, "%s/title: expected 5 rows, got %d" % [label, r18.rows.size()])
	var launch := title.find_child("BtnLaunch", true, false) as Button
	if launch != null and launch.is_visible_in_tree():
		check(launch.get_theme_color("font_color").a >= 0.99, label + ": BtnLaunch primary text must be visible")
		check(launch.text.begins_with("Continue · "), label + ": BtnLaunch primary copy wrong: " + launch.text)
	_check_label_fit(title, vp, label + "/title")
	_check_text_overlap(title, vp, label + "/title")


func _section_mission_control(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu._open_mission_control()
	await _frames(6)
	var mc := _menu.get_node("MissionControl") as Control
	check(mc.is_visible_in_tree(), label + "/mc: MissionControl not visible")
	var margin := mc.get_node_or_null("Margin") as Control
	var main_panel := mc.find_child("MainPanel", true, false) as Control
	check(main_panel != null and _in_viewport(main_panel, vp), label + "/mc: main panel outside viewport")
	var keys := ["BtnMissionControlHelp", "BtnMissionControlBack", "BtnBuildRocket", "BtnLaunchSelected", "BtnBriefMC", "BtnCampaignMC", "BtnTechTreeMC", "BtnInterplanetary", "BtnFreeFlightMC"]
	_check_controls(mc, keys, vp, label + "/mc")
	_check_hidden_names(mc, ["LblActiveSummary", "LblActiveTarget", "LblActiveVehicle", "LblActiveBest", "LblActiveLocked", "LblProgress", "RocketPanel", "MissionsPanel"], label + "/mc")
	if compact:
		check(_is_hidden(mc, "PlanetDetailPanel"), label + "/mc: PlanetDetailPanel should be hidden compact")
		check(_is_hidden(mc, "R13MCSection"), label + "/mc: R13MCSection should be hidden compact")
		check(_is_hidden(mc, "R13MCPips"), label + "/mc: R13MCPips should be hidden compact")
	for nm in ["R13HeroPanelV2", "R13HubGrid", "MapPanel"]:
		var c := mc.find_child(nm, true, false) as Control
		check(c != null and c.is_visible_in_tree(), "%s/mc: %s missing or hidden" % [label, nm])
	if not compact:
		var pips_c := mc.find_child("R13MCPips", true, false) as Control
		check(pips_c != null and pips_c.is_visible_in_tree(), label + "/mc: R13MCPips missing or hidden on desktop")
	var world_scroll := mc.find_child("WorldStripScroll", true, false) as Control
	check(world_scroll != null and _in_viewport(world_scroll, vp), label + "/mc: world strip outside viewport")
	for raw in mc.find_children("PlanetButton_*", "Button", true, false):
		var pb := raw as Button
		check(pb.custom_minimum_size.x >= 87.5 and pb.custom_minimum_size.y >= 87.5, label + "/mc: planet button below 88: " + str(pb.name))
	# All visible buttons must be either inside the horizontal world strip scroll or in viewport.
	for raw in mc.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var r := b.get_global_rect()
		check(r.size.x >= 87.5 and r.size.y >= 87.5, "%s/mc: button %s below 88 px: %s" % [label, str(b.name), str(r)])
		if not _has_parent_named(b, "WorldStripScroll"):
			check(_rect_in_view(r, vp), "%s/mc: button %s outside viewport %s: %s" % [label, str(b.name), str(vp), str(r)])
	_check_label_fit(mc, vp, label + "/mc")
	_check_text_overlap(mc, vp, label + "/mc")
	_menu._close_mission_control_to_title()
	await _frames(2)


func _section_campaign(vp: Vector2, label: String) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu._open_mission_control()
	await _frames(3)
	_menu._open_campaign("")
	await _frames(6)
	var cv := _menu.get_campaign_view() as Control
	check(cv != null and cv.is_visible_in_tree(), label + "/campaign: campaign view not visible")
	_check_controls(cv, ["BtnStepIndex", "BtnCampaignHelp", "BtnCampaignBack"], vp, label + "/campaign")
	_check_hidden_names(cv, ["LblCampaignHint", "LblCampaignSummary"], label + "/campaign")
	var header := cv.find_child("CampaignHeader", true, false) as Control
	check(header != null and _in_viewport(header, vp), label + "/campaign: header outside viewport")
	var panel := cv.find_child("CampaignPanel", true, false) as Control
	check(panel != null and _in_viewport(panel, vp), label + "/campaign: panel outside viewport")
	var prog := cv.find_child("R13CampaignProgress", true, false) as Control
	check(prog != null and _in_viewport(prog, vp), label + "/campaign: progress outside viewport")
	var cards := cv.find_children("CampaignStep_*", "Button", true, false)
	check(cards.size() == 15, "%s/campaign: expected 15 step cards, got %d" % [label, cards.size()])
	for raw in cards:
		var b := raw as Button
		if b != null and b.is_visible_in_tree():
			check(b.get_theme_color("font_color").a <= 0.01, label + "/campaign: legacy card text visible on " + str(b.name))
	_check_label_fit(cv, vp, label + "/campaign")
	_check_text_overlap(cv, vp, label + "/campaign")
	_menu._close_campaign_view()
	_menu._close_mission_control_to_title()
	await _frames(2)


func _section_results(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	await _frames(2)
	# Make sure overlays exist, then show results and verify they are hidden under it.
	_menu._open_tech_tree()
	await _frames(3)
	_menu.show_title(true)
	await _frames(2)
	_menu.set_result_context({"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true}})
	_menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
	await _frames(48)
	var rs := _menu.get_node("ResultsScreen") as Control
	check(rs.is_visible_in_tree(), label + "/results: ResultsScreen not visible")
	var panel := rs.get_node_or_null("Panel") as Control
	check(panel != null and _in_viewport(panel, vp), label + "/results: panel outside viewport")
	_check_controls(rs, ["BtnNextStep", "BtnRestart", "BtnMissionControl", "BtnTitle", "BtnResultBrief", "BtnResultShare"], vp, label + "/results")
	_check_all_visible_buttons(rs, vp, label + "/results")
	_check_hidden_names(rs, ["LblResultTitle", "LblResultMission", "LblResultXP", "LblResultCause", "LblResultDetails", "R13Medals"], label + "/results")
	var outcome := _menu.outcome_card as Control
	if outcome != null:
		if compact:
			check(not outcome.is_visible_in_tree(), label + "/results: outcome_card should be hidden compact")
		else:
			check(outcome.is_visible_in_tree(), label + "/results: outcome_card must stay visible at 1280x720")
	for nm in ["TitleScreen", "MissionControl", "CampaignView", "TechTreeUI", "RocketBuilder"]:
		var c := _menu.get_node_or_null(nm) as Control
		if c != null:
			check(not c.is_visible_in_tree(), "%s/results: %s visible under results" % [label, nm])
	_check_label_fit(rs, vp, label + "/results")
	_check_text_overlap(rs, vp, label + "/results")
	# Failure with debrief must keep the retry controls and debrief rows in view.
	_menu.set_result_context({"mission_id": "earth_coastal_01", "mission_name": "Coastal Flight / 01", "planet_name": "Earth", "xp_gained": 0, "xp_after": 300, "rank": "Cadet", "record": {"completed": false}, "failure_debrief": {"title": "Hard landing", "sentence": "Vertical speed was too high at touchdown.", "numbers": ["Vv -18.0 m/s", "Limit 8.0 m/s"], "hint": "Burn earlier and touch down slower.", "phase": "landing"}, "failure_phase": "landing", "retry_phase": "landing", "failure_reason": "Booster CRASH", "booster_error": 12.5, "ship_error": 0.8, "booster_vert_speed": -18.0, "ship_vert_speed": -1.2})
	_menu.show_results(false, 95.0, 900.0, 700.0, false, true)
	await _frames(30)
	check(rs.is_visible_in_tree(), label + "/results-fail: ResultsScreen not visible")
	check(panel != null and _in_viewport(panel, vp), label + "/results-fail: panel outside viewport")
	_check_controls(rs, ["BtnNextStep", "BtnRestart", "BtnMissionControl", "BtnTitle", "BtnResultBrief", "BtnResultShare"], vp, label + "/results-fail")
	_check_all_visible_buttons(rs, vp, label + "/results-fail")
	for nm in ["LblDebriefNumbers", "LblDebriefHint"]:
		var dl := rs.find_child(nm, true, false) as Control
		check(dl != null and _in_viewport(dl, vp), "%s/results-fail: %s outside viewport or missing" % [label, nm])
	_check_label_fit(rs, vp, label + "/results-fail")
	_check_text_overlap(rs, vp, label + "/results-fail")
	rs.visible = false
	_menu.show_title(true)
	await _frames(2)


func _section_tech_tree(vp: Vector2, label: String) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu._open_tech_tree()
	await _frames(8)
	var ui := _menu.get_tech_tree_ui() as Control
	check(ui != null and ui.visible, label + "/tech: TechTreeUI not visible")
	var art = ui.r14_art
	check(art != null, label + "/tech: R14TechTreeArt missing")
	_check_controls(ui, ["BtnTechHelp", "BtnTechBack", "R14TreeUnlock", "R14TreeDetailHelp"], vp, label + "/tech")
	_check_hidden_names(ui, ["LblTechStatus", "LblTechXp", "LblTitle", "LblTechTier_1", "LblTechTierProgress_1", "LblTechTierSub_1"], label + "/tech")
	check(art.node_rects.size() == 30, "%s/tech: expected 30 node rects, got %d" % [label, art.node_rects.size()])
	var in_view_nodes := 0
	for nid in art.node_rects.keys():
		if _rect_in_view(art.node_rects[nid], vp):
			in_view_nodes += 1
	check(in_view_nodes >= 2, "%s/tech: no node cards visible in viewport (%d)" % [label, in_view_nodes])
	check(_rect_in_view(art.detail_rect, vp), "%s/tech: detail rect outside viewport %s" % [label, str(art.detail_rect)])
	check(art.detail_panel != null and _in_viewport(art.detail_panel, vp), label + "/tech: detail panel outside viewport")
	check(art.detail_art != null and _in_viewport(art.detail_art, vp), label + "/tech: detail canvas outside viewport")
	check(art.selected_node_id != "", label + "/tech: no selected node")
	check(art.unlock_button != null and str(art.unlock_button.text) != "", label + "/tech: unlock text missing")
	check(art.unlock_button.get_global_rect().position.distance_to(art.detail_art.get_global_rect().position + Vector2(12.0, art.detail_rect.size.y - art.unlock_button.size.y - 10.0)) < 3.0, "%s/tech: unlock button not docked inside detail sheet: %s" % [label, str(art.unlock_button.get_global_rect())])
	var first_btn := ui.get_node_button("xl_1000") as Button
	if first_btn != null:
		check(first_btn.custom_minimum_size.x >= 87.5 and first_btn.custom_minimum_size.y >= 87.5, label + "/tech: node button below 88 px")
	# Header buttons should be in the R14 art layer and not overlap the detail sheet.
	var hb := ui.find_child("BtnTechHelp", true, false) as Button
	var bb := ui.find_child("BtnTechBack", true, false) as Button
	if hb != null and bb != null:
		check(not _overlap(bb.get_global_rect(), hb.get_global_rect()), label + "/tech: header buttons overlap")
		check(hb.get_parent() == art and bb.get_parent() == art, label + "/tech: legacy header buttons not reparented into R14 art (double layer)")
	_check_label_fit(ui, vp, label + "/tech")
	_check_text_overlap(ui, vp, label + "/tech")
	_menu._on_tech_tree_closed()
	_menu.show_title(true)
	await _frames(2)


func _section_builder(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(10)
	var b = _menu._builder
	check(b != null and b.visible, label + "/builder: builder not visible")
	_check_controls(b, ["BtnHangar", "BtnPreflight", "BtnBuilderHelp", "BtnCloseTop", "BtnSave", "BtnUse", "BtnBuilderTechTree", "BtnClose"], vp, label + "/builder")
	var header := b.find_child("Header", true, false) as Control
	check(header != null and _in_viewport(header, vp), label + "/builder: header outside viewport")
	for nm in ["PalettePanel", "StatsPanel", "StackPanel", "Preview"]:
		var c := b.find_child(nm, true, false) as Control
		check(c != null and _in_viewport(c, vp), "%s/builder: %s outside viewport or missing" % [label, nm])
	var stats_scroll := b.find_child("StatsScroll", true, false) as Control
	var stats_panel := b.find_child("StatsPanel", true, false) as Control
	check(stats_scroll != null and stats_panel != null, label + "/builder: stats missing")
	if stats_scroll != null and stats_panel != null:
		check(stats_scroll.get_global_rect().size.y >= 40.0, label + "/builder: StatsScroll collapsed too small")
	for nm in ["BtnSave", "BtnUse", "BtnBuilderTechTree", "BtnClose"]:
		var btn := b.find_child(nm, true, false) as Button
		if btn != null and stats_scroll != null:
			check(not _overlap(btn.get_global_rect(), stats_scroll.get_global_rect()), "%s/builder: %s overlaps StatsScroll" % [label, nm])
	var line_edit := b.find_child("LineEditDesignName", true, false) as Control
	var title_lbl := b.find_child("LblTitle", true, false) as Control
	if line_edit != null and title_lbl != null:
		check(not _overlap(line_edit.get_global_rect(), title_lbl.get_global_rect()), label + "/builder: title overlaps design name field")
		check(_rect_in_view(line_edit.get_global_rect(), vp), label + "/builder: name field outside viewport")
	_check_label_fit(b, vp, label + "/builder")
	_check_text_overlap(b, vp, label + "/builder")
	# Hangar overlay.
	b.open_hangar()
	await _frames(8)
	var hangar = b.r14_hangar
	check(hangar != null and hangar.is_visible_in_tree(), label + "/hangar: hangar overlay not visible")
	_check_controls(hangar, ["R14HangarBack", "R14EnterEditor", "R14MissionBoard"], vp, label + "/hangar")
	var tele := hangar.find_child("R14HangarTelemetry", true, false) as Control
	check(tele != null and _in_viewport(tele, vp), label + "/hangar: telemetry outside viewport")
	for nm in ["R14HangarBack", "R14EnterEditor", "R14MissionBoard"]:
		var hb := hangar.find_child(nm, true, false) as Control
		if hb != null and tele != null:
			check(not _overlap(hb.get_global_rect(), tele.get_global_rect()), "%s/hangar: %s overlaps telemetry" % [label, nm])
	check(_rect_in_view(hangar.preview_rect, vp), "%s/hangar: preview_rect outside viewport: %s" % [label, str(hangar.preview_rect)])
	var prev := b.find_child("Preview", true, false) as Control
	check(prev != null and _in_viewport(prev, vp), label + "/hangar: rocket preview is not in viewport")
	check(prev != null and prev.get_parent() == hangar, label + "/hangar: preview not reparented into overlay (legacy stack still shows)")
	for nm in ["Header", "PalettePanel", "StatsPanel", "StackPanel"]:
		var lc := b.find_child(nm, true, false) as Control
		check(lc != null and not lc.is_visible_in_tree(), "%s/hangar: legacy %s visible under hangar" % [label, nm])
	_check_label_fit(hangar, vp, label + "/hangar")
	_check_text_overlap(hangar, vp, label + "/hangar")
	b.close_hangar()
	await _frames(4)
	check(b.get("_header") != null and (b.get("_header") as Control).is_visible_in_tree(), label + "/hangar: header not restored after close")
	check(b.get("_palette_panel") != null and (b.get("_palette_panel") as Control).is_visible_in_tree(), label + "/hangar: palette not restored after close")
	check(b.get("_stack_panel") != null and (b.get("_stack_panel") as Control).is_visible_in_tree(), label + "/hangar: stack panel not restored after close")
	check(prev != null and prev.get_parent() != hangar, label + "/hangar: preview not returned to builder")
	# Preflight overlay.
	b.open_preflight()
	await _frames(8)
	var pre = b.r14_preflight
	check(pre != null and pre.is_visible_in_tree(), label + "/preflight: preflight overlay not visible")
	var pre_keys := ["R14PreflightClose", "R14PreflightEdit", "R14PreflightLaunch"]
	if _find_visible_button(pre, "R14PreflightFix") != null:
		pre_keys.append("R14PreflightFix")
	_check_controls(pre, pre_keys, vp, label + "/preflight")
	check(_rect_in_view(pre.mission_rect, vp), "%s/preflight: mission rect outside viewport: %s" % [label, str(pre.mission_rect)])
	check(_rect_in_view(pre.rocket_rect, vp), "%s/preflight: rocket rect outside viewport: %s" % [label, str(pre.rocket_rect)])
	check(not _overlap(pre.mission_rect, pre.rocket_rect), label + "/preflight: mission and rocket cards overlap")
	var pte := pre.find_child("R14PreflightTelemetry", true, false) as Control
	check(pte != null and _in_viewport(pte, vp), label + "/preflight: telemetry outside viewport")
	check(pre.rocket_profile_stage_bands >= 1, label + "/preflight: rocket profile missing")
	check(pre.check_rows.size() == b.flight_check_rows().size(), "%s/preflight: check rows differ from builder rows (%d vs %d)" % [label, pre.check_rows.size(), b.flight_check_rows().size()])
	var panel_rects: Array = []
	for cp in pre.check_panels:
		var p := cp as Control
		if p != null and p.is_visible_in_tree():
			var pr := p.get_global_rect()
			check(_rect_in_view(pr, vp), "%s/preflight: check panel outside viewport: %s" % [label, str(pr)])
			for prev_r in panel_rects:
				check(not _overlap(pr, prev_r), "%s/preflight: check panels overlap" % label)
			panel_rects.append(pr)
	for raw in pre.find_children("*", "Button", true, false):
		var pb := raw as Button
		if pb != null and pb.is_visible_in_tree():
			for pr in panel_rects:
				check(not _overlap(pb.get_global_rect(), pr), "%s/preflight: button %s overlaps a check row" % [label, str(pb.name)])
	_check_label_fit(pre, vp, label + "/preflight")
	_check_text_overlap(pre, vp, label + "/preflight")
	b.close_preflight()
	b.close_builder()
	await _frames(3)
	_menu.show_title(true)
	await _frames(2)


func _section_pause(vp: Vector2, label: String, compact: bool) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu.show_pause(true)
	await _frames(8)
	var pm := _menu.get_node("PauseMenu") as Control
	var art = _menu._r14_pause
	check(pm.is_visible_in_tree(), label + "/pause: PauseMenu not visible")
	check(art != null and art.is_visible_in_tree(), label + "/pause: R14PauseArt not visible")
	_check_hidden_names(pm, ["Title", "LblPauseSub", "LblFPS", "LblRenderStats"], label + "/pause")
	check(art.row_rects.size() == 5, "%s/pause: expected 5 rows, got %d" % [label, art.row_rects.size()])
	check(_rect_in_view(art.sheet_rect, vp), "%s/pause: sheet outside viewport: %s" % [label, str(art.sheet_rect)])
	check(art.sheet_rect.size.x <= 360.5, "%s/pause: sheet wider than 360: %s" % [label, str(art.sheet_rect)])
	var row_rects: Array = []
	for i in art.row_rects.size():
		var rr: Rect2 = art.row_rects[i]
		check(_rect_in_view(rr, vp), "%s/pause: row %d outside viewport: %s" % [label, i, str(rr)])
		check(rr.size.x >= 87.5 and rr.size.y >= 43.5, "%s/pause: row %d too small: %s" % [label, i, str(rr)])
		for j in row_rects.size():
			check(not _overlap(rr, row_rects[j]), "%s/pause: row %d overlaps row %d (%s vs %s)" % [label, i, j, str(rr), str(row_rects[j])])
		row_rects.append(rr)
	var hit_names := ["BtnResume", "BtnMissionControlPause", "BtnRestart", "BtnControls", "BtnSettings"]
	var expected := ["BtnResume", "BtnMissionControlPause", "BtnRestart", "BtnControls", "BtnSettings"]
	for i in hit_names.size():
		var b := _find_visible_button(pm, str(hit_names[i]))
		if not check(b != null, "%s/pause: hit button %s not visible" % [label, str(hit_names[i])]):
			continue
		var br := b.get_global_rect()
		check(br.size.x >= 87.5 and br.size.y >= 87.5, "%s/pause: %s below 88 px: %s" % [label, str(hit_names[i]), str(br)])
		check(_rect_in_view(br, vp), "%s/pause: %s outside viewport: %s" % [label, str(hit_names[i]), str(br)])
		check(br.position.distance_to((art.row_rects[i] as Rect2).position) < 3.0 and br.size.distance_to((art.row_rects[i] as Rect2).size) < 3.0, "%s/pause: %s not aligned to drawn row %d: %s vs %s" % [label, str(hit_names[i]), i, str(br), str(art.row_rects[i])])
		check(b.get_theme_color("font_color").a <= 0.01, "%s/pause: %s legacy font visible over R14 art" % [label, str(hit_names[i])])
		check(b.get_theme_stylebox("normal") is StyleBoxEmpty or (b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.a <= 0.01, "%s/pause: %s legacy panel visible over R14 art" % [label, str(hit_names[i])])
	for i in hit_names.size():
		var a := _find_visible_button(pm, str(hit_names[i]))
		for j in range(i + 1, hit_names.size()):
			var c := _find_visible_button(pm, str(hit_names[j]))
			if a != null and c != null:
				check(not _overlap(a.get_global_rect(), c.get_global_rect()), "%s/pause: %s overlaps %s" % [label, str(hit_names[i]), str(hit_names[j])])
	_check_label_fit(pm, vp, label + "/pause")
	_check_text_overlap(pm, vp, label + "/pause")
	_menu.show_pause(false)
	await _frames(3)


func _section_help(vp: Vector2, label: String) -> void:
	_menu.show_title(true)
	await _frames(2)
	_menu.show_controls(true, "flight_landing")
	await _frames(8)
	var cp := _menu.get_node("ControlsPanel") as Control
	check(cp.is_visible_in_tree(), label + "/help: ControlsPanel not visible")
	var panel := cp.get_node_or_null("Panel") as Control
	check(panel != null and _in_viewport(panel, vp), label + "/help: panel outside viewport")
	var help = _menu.get_help_screen()
	check(help != null, label + "/help: HelpScreen missing")
	var search := cp.find_child("HelpSearch", true, false) as Control
	check(search != null and _in_viewport(search, vp), label + "/help: search outside viewport")
	var close_b := _check_button_in_view(cp, "BtnClose", vp, label + "/help")
	check(close_b != null, label + "/help: close missing")
	var title_lbl := cp.find_child("Title", true, false) as Control
	check(title_lbl != null and _in_viewport(title_lbl, vp), label + "/help: title outside viewport")
	check(_is_hidden(cp, "Text"), label + "/help: legacy Text visible")
	var art = help.r14_art
	check(art != null and art.is_visible_in_tree(), label + "/help: R14HelpArt not visible")
	var active_cat := cp.find_child("HelpCatBar_*", true, false)
	for raw in cp.find_children("HelpCatBar_*", "Button", true, false):
		var cb := raw as Button
		if cb != null and cb.is_visible_in_tree():
			check(_rect_in_view(cb.get_global_rect(), vp), "%s/help: category tab %s outside viewport" % [label, str(cb.name)])
			check(cb.get_theme_color("font_color").a <= 0.01, label + "/help: legacy category button text shows under R14 icon rail: " + str(cb.name))
			check(not _overlap(cb.get_global_rect(), search.get_global_rect()), label + "/help: category tab overlaps search")
			check(not _overlap(cb.get_global_rect(), close_b.get_global_rect()), label + "/help: category tab overlaps close")
	var reader_title := cp.find_child("HelpReaderTitle", true, false) as Control
	check(reader_title != null and reader_title.is_visible_in_tree(), label + "/help: reader title missing")
	var steps := cp.find_child("HelpReaderSteps", true, false) as Control
	check(steps != null and steps.get_child_count() >= 1, label + "/help: no step cards")
	for raw in cp.find_children("Num", "Label", true, false):
		var nl := raw as Label
		if nl != null and nl.is_visible_in_tree():
			check(nl.get_theme_color("font_color").a <= 0.01, label + "/help: legacy step Num visible under R14 numbered dots")
	_check_label_fit(cp, vp, label + "/help")
	_check_text_overlap(cp, vp, label + "/help")
	_menu.show_controls(false)
	await _frames(3)


func _section_flight(vp: Vector2, label: String) -> void:
	_menu.show_title(true)
	await _frames(2)
	var design = null
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Orbit Runner":
			design = RocketDesignScript.from_dict(preset.to_dict())
			break
	if design == null:
		for preset in RocketDesignScript.presets():
			if preset.is_complete():
				design = RocketDesignScript.from_dict(preset.to_dict())
				break
	if design == null:
		design = RocketDesignScript.default_design()
	check(_gm.select_mission("earth_orbit_01"), label + "/flight: could not select earth_orbit_01")
	_gm.set_rocket_design(design)
	var started: bool = _gm.start_mission()
	await _frames(10)
	check(started and _gm.is_game_active, label + "/flight: mission did not start")
	var hud = _gm.hud_controller
	check(hud != null and hud.is_visible_in_tree(), label + "/flight: HUD not visible after mission start")
	var backdrop = _menu.get_node_or_null("UIBackdrop") as Control
	check(backdrop != null and not backdrop.is_visible_in_tree(), label + "/flight: UIBackdrop still visible over flight (sky seam layer)")
	var r14 = hud.get_round14_hud() as Control
	check(r14 != null and r14.is_visible_in_tree(), label + "/flight: R14HudOverlay not visible")
	var hud_names := ["R14ThrottleRing", "R14AltTape", "R14DeltaVBar", "R14StageActive"]
	var hud_rects: Array = []
	for nm in hud_names:
		var c := r14.find_child(nm, true, false) as Control
		if not check(c != null and _in_viewport(c, vp), "%s/flight: HUD %s outside viewport or hidden" % [label, nm]):
			continue
		hud_rects.append([nm, c.get_global_rect()])
	for i in hud_rects.size():
		for j in range(i + 1, hud_rects.size()):
			check(not _overlap(hud_rects[i][1], hud_rects[j][1]), "%s/flight: HUD %s overlaps %s" % [label, str(hud_rects[i][0]), str(hud_rects[j][0])])
	_check_label_fit(r14, vp, label + "/flight")
	# Open Map through the HUD toggle.
	var opened: bool = hud.toggle_orbit_map()
	await _frames(6)
	check(opened, label + "/map: toggle_orbit_map did not open")
	check(hud.orbit_map != null and hud.orbit_map.visible, label + "/map: orbit_map not visible")
	check(hud.is_orbit_map_open(), label + "/map: HUD map state not open")
	check(not r14.is_visible_in_tree(), label + "/map: R14 HUD still visible over map (shots would match)")
	var map = hud.orbit_map
	var r14m = map.r14_map
	check(r14m != null and r14m.is_visible_in_tree(), label + "/map: R14MapOverlay not visible")
	var mr: Rect2 = map.map_rect()
	check(_rect_in_view(mr, vp), "%s/map: map rect outside viewport: %s" % [label, str(mr)])
	check(r14m != null, label + "/map: r14_map missing")
	if r14m != null:
		check(r14m.diagram_rect.size.x > 40.0 and _rect_in_view(r14m.diagram_rect, vp), "%s/map: diagram outside viewport: %s" % [label, str(r14m.diagram_rect)])
		check(r14m.data_card_rect.size.x > 40.0 and _rect_in_view(r14m.data_card_rect, vp), "%s/map: data card outside viewport: %s" % [label, str(r14m.data_card_rect)])
		check(_rect_in_view(r14m.legend_rect, vp), "%s/map: legend outside viewport: %s" % [label, str(r14m.legend_rect)])
		check(_rect_in_view(r14m.scale_rect, vp), "%s/map: scale outside viewport: %s" % [label, str(r14m.scale_rect)])
		check(not _overlap(r14m.diagram_rect, r14m.data_card_rect), label + "/map: diagram overlaps data card")
		var pr: Rect2 = r14m.pill_row.get_global_rect()
		check(_rect_in_view(pr, vp), "%s/map: pill row outside viewport: %s" % [label, str(pr)])
		check(not _overlap(r14m.diagram_rect, pr), label + "/map: diagram overlaps warp pills")
		check(not _overlap(r14m.data_card_rect, pr), label + "/map: data card overlaps warp pills")
		check(pr.position.x >= mr.position.x - 1.0 and pr.end.x <= mr.end.x + 1.0 and pr.position.y >= mr.position.y - 1.0 and pr.end.y <= mr.end.y + 1.0, "%s/map: warp pills spill outside map rect %s vs %s" % [label, str(pr), str(mr)])
		check(r14m.data_cells.size() == 6, "%s/map: expected 6 data cells, got %d" % [label, r14m.data_cells.size()])
		check(r14m.pill_buttons.size() == 5, "%s/map: expected 5 warp pills, got %d" % [label, r14m.pill_buttons.size()])
		var pill_rects: Array = []
		for raw in r14m.pill_buttons.values():
			var pb := raw as Button
			var pbr := pb.get_global_rect()
			check(pbr.size.x >= 87.5 and pbr.size.y >= 87.5, "%s/map: warp pill below 88: %s" % [label, str(pb.name)])
			check(_rect_in_view(pbr, vp), "%s/map: warp pill outside viewport: %s" % [label, str(pbr)])
			for pj in pill_rects.size():
				check(not _overlap(pbr, pill_rects[pj]), "%s/map: warp pills overlap" % label)
			pill_rects.append(pbr)
	# Map's own key buttons should be reachable at both sizes.
	for nm in ["MapBtnBack", "MapBtnCentre", "MapBtnZoomIn", "MapBtnZoomOut"]:
		var mb := map.find_child(nm, true, false) as Button
		check(mb != null and _in_viewport(mb, vp), "%s/map: button %s outside viewport" % [label, nm])
	# Close Map through HUD and check HUD returns.
	var closed_toggle: bool = hud.toggle_orbit_map()
	await _frames(4)
	check(not closed_toggle and not map.visible, label + "/map: toggle_orbit_map did not close")
	check(r14.is_visible_in_tree(), label + "/map: R14 HUD not restored after closing map")
	_gm.return_to_menu()
	await _frames(8)
	check(not _gm.is_game_active, label + "/flight: mission did not return to menu")
	_menu.show_title(true)
	await _frames(3)


func run() -> void:
	_reset()
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(5)
	_menu = _main.get_node("UI/Menu")
	_gm = _main.get_node("GameManager")
	_main.set_process(false) if _main.has_method("set_process") else null
	for sz in SIZES:
		get_root().content_scale_size = Vector2i(int(sz.x), int(sz.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(sz.x), int(sz.y))
		await _frames(5)
		var compact: bool = sz.x <= 900.0 or sz.y <= 480.0
		var label := "14b@%dx%d" % [int(sz.x), int(sz.y)]
		_menu._set_tier(QualityTier.Tier.HIGH)
		await _frames(2)
		await _section_title(sz, label)
		await _section_mission_control(sz, label, compact)
		await _section_campaign(sz, label)
		await _section_results(sz, label, compact)
		await _section_tech_tree(sz, label)
		await _section_builder(sz, label, compact)
		await _section_pause(sz, label, compact)
		await _section_help(sz, label)
		await _section_flight(sz, label)
		await _frames(3)
	if _main != null:
		_main.queue_free()
	await _frames(3)
	print("ROUND14B_LAYOUT checks=%d failures=%d" % [checks_run, failures.size()])
	if failures.is_empty():
		print("ROUND14B_LAYOUT PASS")
	else:
		print("ROUND14B_LAYOUT FAIL")
		for f in failures.slice(0, 80):
			print("  FAIL: " + str(f))
	quit(0 if failures.is_empty() else 1)
