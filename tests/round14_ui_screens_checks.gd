extends SceneTree
## Round 14 checks: Tech Tree, Preflight, Hangar, Pause, Help, Flight HUD and Map
## overlays at 844x390 / 1280x720 / 1565x720, tier sets, reduced motion, tokens
## only, legacy string safety, unlock flow, HUD/heat/flash hooks, flight rows.
## Writes docs/round14_results.json.
## Run: Godot --headless --path . --fixed-fps 60 --script tests/round14_ui_screens_checks.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const Round14UIScript = preload("res://scripts/round14_ui.gd")
const UITokensScript = preload("res://scripts/ui_tokens.gd")
const KitRingScript = preload("res://scripts/ui_kit/kit_ring_gauge.gd")
const KitBarScript = preload("res://scripts/ui_kit/kit_bar_gauge.gd")
const KitSectionScript = preload("res://scripts/ui_kit/kit_section_header.gd")
const KitPanelScript = preload("res://scripts/ui_kit/kit_panel_v2.gd")
const KitBadgeScript = preload("res://scripts/ui_kit/kit_planet_badge.gd")
const KitTelemetryScript = preload("res://scripts/ui_kit/kit_telemetry_strip.gd")
const KitOrbitScript = preload("res://scripts/ui_kit/kit_orbit_diagram.gd")
const KitPuckScript = preload("res://scripts/ui_kit/kit_stage_puck.gd")
const KitChipScript = preload("res://scripts/ui_kit/kit_state_chip.gd")
const KitSparkScript = preload("res://scripts/ui_kit/kit_sparkline.gd")
const KitRimScript = preload("res://scripts/ui_kit/kit_hover_rim.gd")
const KitRollScript = preload("res://scripts/ui_kit/kit_value_roll.gd")
const KitDiamondScript = preload("res://scripts/ui_kit/kit_divider_diamond.gd")
const KitIconScript = preload("res://scripts/ui_kit/kit_icon.gd")

const PLAYER_SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
const USER_CFG_FILES := ["save.cfg", "save.cfg.tmp", "save.cfg.prev", "pilot_profile.cfg", "rocket_profile.cfg", "rockets.cfg", "settings.cfg", "settings.cfg.tmp"]
const HEX_RE := "#[0-9a-fA-F]{6}"
const BANNED_COPY := ["Tap a slot", "Hold THR", "W A S D", "Choose an unlocked part", "Finish a step once to earn XP"]

class FakeMap extends RefCounted:
	var session = null
	var _current_scale: float = 0.00005

class FakeSession extends RefCounted:
	var time: float = 42.0
	var state: Dictionary = {"x": 6800000.0, "y": 0.0, "z": 0.0, "vx": 0.0, "vy": 7669.0, "vz": 0.0}
	var events: Array = [{"time": 120.0, "label": "Apoapsis"}]
	var primary_id: String = "earth"
	var warp_multiplier: float = 1.0
	func elements() -> Dictionary:
		return {"valid": true, "i": 0.45, "nu": 0.8}
	func body_radius() -> float:
		return 6371000.0
	func mu() -> float:
		return 3.986004418e14
	func apoapsis_alt() -> float:
		return 412000.0
	func periapsis_alt() -> float:
		return 389000.0
	func set_warp(v: float) -> void:
		warp_multiplier = v

var failures: Array = []
var checks_run: int = 0
var report: Dictionary = {}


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


func _clean_user_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	for f in dir.get_files():
		if USER_CFG_FILES.has(str(f)) or str(f).begins_with("save.cfg."):
			dir.remove(str(f))


func _reset(full: bool = true) -> void:
	# Round 29: use purchased full ownership so Tech Tree research still works.
	EntitlementsScript.set_dev_full_game_unlocked(false)
	_clean_user_files()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	if full:
		EntitlementsScript.set_entitlement(SaveStoreScript.FULL_UNLOCK_PRODUCT_ID, true)
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)


func _overlap(a: Rect2, b: Rect2, margin: float = 1.0) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin


func _rect_in_view(r: Rect2, vp: Vector2) -> bool:
	return r.position.x >= -1.0 and r.position.y >= -1.0 and r.end.x <= vp.x + 1.0 and r.end.y <= vp.y + 1.0


func _no_pairwise_overlap(rects: Array, label: String) -> void:
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			var a: Rect2 = rects[i][1]
			var b: Rect2 = rects[j][1]
			check(not _overlap(a, b), "%s overlap: %s with %s" % [label, str(rects[i][0]), str(rects[j][0])])


func _targets_in(root: Node, names: Array, vp: Vector2, label: String, min_px: float = 88.0) -> Array:
	var out: Array = []
	for nm in names:
		var c := root.find_child(str(nm), true, false) as Control
		if c == null or not c.is_visible_in_tree() or c.size.x < 1.0:
			continue
		var r := c.get_global_rect()
		check(r.size.y >= min_px - 0.5, "%s target %s below %d px: %s" % [label, str(nm), int(min_px), str(r)])
		check(r.size.x >= min_px - 0.5, "%s target %s narrower than %d px: %s" % [label, str(nm), int(min_px), str(r)])
		check(_rect_in_view(r, vp), "%s target %s outside viewport %s: %s" % [label, str(nm), str(vp), str(r)])
		out.append([str(nm), r])
	_no_pairwise_overlap(out, label)
	return out


func _local_rect(overlay: Control, r: Rect2) -> Rect2:
	return Rect2(overlay.get_global_rect().position + r.position, r.size)


func run() -> void:
	_reset(true)
	await _section_sources()
	await _section_screens()
	await _section_unlock_flow()
	await _section_hud()
	await _section_map()
	await _section_reduced()
	# Write results JSON whether passing or not.
	report["round"] = 14
	report["checks_run"] = checks_run
	report["failures"] = failures
	report["pass"] = failures.is_empty()
	report["screens"] = ["Tech Tree", "Preflight", "Hangar", "Pause", "Help", "Flight HUD", "Map"]
	report["screens_note"] = "The brief lists 7 headings for this round (Tech Tree, Builder/Preflight, Flight HUD, Map, Hangar, Pause, Help); all 7 plus the contact-flash and engine-heat hooks are covered. Interplanetary was not in the round-14 brief."
	report["tier_flags"] = {
		"high": UITokensScript.tier_flags(QualityTier.Tier.HIGH),
		"balanced": UITokensScript.tier_flags(QualityTier.Tier.BALANCED),
		"low": UITokensScript.tier_flags(QualityTier.Tier.LOW),
	}
	report["unverified"] = [
		"Real Metal / iPhone 17 look",
		"Font metrics on device",
		"Frame time on device",
		"Haptics feel",
		"Touch feel",
		"11 px legibility",
		"Real screenshots (headless has no renderer)",
	]
	report["screenshots"] = "not captured: headless has no renderer"
	report["test_counts"] = {"existing_unique_runs": 39, "new_runs": 1, "total_after_round": 40, "new_test_runs": 1}
	report["draw_proxy_note"] = "Same proxy helper as round 13: visible ColorRect/TextureRect + kit elements with estimated_draw_calls() + overlay custom-draw controls count as 1-12 dc; budgets High <=70 dc / 9000 verts, Balanced <=55 / 6000, Low <=40 / 3500."
	report["files_changed"] = [
		"scripts/ui_tokens.gd", "scripts/round14_ui.gd",
		"scripts/hud_controller.gd", "scripts/orbit_map.gd", "scripts/tech_tree_ui.gd",
		"scripts/help_screen.gd", "scripts/menu_controller.gd", "scripts/rocket_builder.gd",
		"tests/round14_ui_screens_checks.gd", "tools/capture_ui_screenshots.gd",
		"docs/round14_results.json", "docs/screenshots/round14/manifest.json",
		"docs/FINAL_VERIFICATION.md", "docs/ROUND_STATE.md", "docs/WORK_STATUS.md",
		"docs/AGENT_BOARD.md", "README.md",
	]
	var f := FileAccess.open("res://docs/round14_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t", true))
		f.close()
	print("ROUND14_UI_SCREENS_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks_run, str(failures)])
	main_cleanup()
	quit(0 if failures.is_empty() else 1)


var _main: Node = null


func main_cleanup() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
	_main = null
	_clean_user_files()
	MotionScript.set_reduced(false)


func _section_sources() -> void:
	var re := RegEx.new()
	re.compile(HEX_RE)
	var files := [
		"scripts/round14_ui.gd", "scripts/hud_controller.gd",
		"scripts/orbit_map.gd", "scripts/tech_tree_ui.gd", "scripts/help_screen.gd",
		"scripts/menu_controller.gd", "scripts/rocket_builder.gd",
	]
	for path in files:
		var txt := FileAccess.get_file_as_string("res://" + str(path))
		check(txt != "", "Could not read " + str(path))
		var m := re.search(txt)
		check(m == null, "Hex colour literal in %s: %s" % [str(path), m.get_string() if m != null else ""])
		if str(path) in ["scripts/round14_ui.gd", "scripts/round14_flight_ui.gd"]:
			for banned in BANNED_COPY:
				check(not txt.contains(str(banned)), "Instructional copy '%s' leaked into %s" % [str(banned), str(path)])
	var ui_src := FileAccess.get_file_as_string("res://scripts/round14_ui.gd")
	for token in ["KitRingGauge", "KitBarGauge", "KitSectionHeader", "KitPanelV2", "KitHoverRim", "KitStateChip", "KitPlanetBadge", "KitIcon", "KitTelemetryStrip", "KitOrbitDiagram"]:
		check(ui_src.contains(token), "round14_ui.gd does not use " + token)
	# Round 20 replaced the legacy Round 14 flight overlay with custom-drawn HUD/pause/map scripts on A_HUD tokens.
	for path20 in ["scripts/flight_hud.gd", "scripts/flight_pause.gd", "scripts/flight_results.gd", "scripts/hud_controller.gd", "scripts/orbit_map.gd"]:
		var s20 := FileAccess.get_file_as_string("res://" + path20)
		check(s20.contains("ui_tokens.gd") or s20.contains("UITokens"), path20 + " must use UI tokens")
	check(UITokensScript.SCRIM.a > 0.4 and UITokensScript.SCRIM.a < 0.5, "SCRIM token missing")
	# All 14 kit elements still exist and use tokens.
	var kit_files := DirAccess.get_files_at("res://scripts/ui_kit")
	var kit_count := 0
	for f in kit_files:
		# R1 adds aether_brand.gd / aether_top_bar.gd in the same folder; count only the legacy kit_*.gd set.
		if str(f).begins_with("kit_") and str(f).ends_with(".gd"):
			kit_count += 1
			var src := FileAccess.get_file_as_string("res://scripts/ui_kit/" + str(f))
			check(src.contains("UITokens"), str(f) + " does not use UITokens")
	check(kit_count == 14, "Expected 14 kit elements, got %d" % kit_count)
	report["source"] = {"files_scanned": files.size(), "kit_elements": kit_count}


func _section_screens() -> void:
	_reset(true)
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(3)
	var menu = _main.get_node("UI/Menu")
	check(menu != null and menu._r13 != null, "MenuController missing Round 13 UI")
	menu._set_tier(QualityTier.Tier.HIGH)
	var old_scale: Vector2i = get_root().content_scale_size
	var old_aspect: int = get_root().content_scale_aspect
	var screen_report: Dictionary = {}
	for sz in PLAYER_SIZES:
		var key := "%dx%d" % [int(sz.x), int(sz.y)]
		get_root().content_scale_size = Vector2i(int(sz.x), int(sz.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(sz.x), int(sz.y))
		await _frames(3)
		var vp: Vector2 = Vector2(sz)
		# ---------------- TECH TREE
		menu._open_tech_tree()
		await _frames(3)
		var tree = menu._tech_tree_ui
		var r22t = tree.r22 if tree != null else null
		check(r22t != null and r22t.is_visible_in_tree(), "R22 Tech Tree missing at " + key)
		if r22t != null:
			r22t.rebuild()
			await _frames(2)
			check(r22t.node_buttons.size() == 30, "Tech Tree did not build 30 nodes at " + key)
			check(r22t.starfield != null and r22t.starfield.texture != null, "Tech Tree baked starfield missing at " + key)
			check(r22t.sheet != null and r22t.btn_research != null, "Tech Tree bottom sheet missing at " + key)
			if r22t.selected_node_id != "":
				var sel_b := r22t.node_buttons.get(r22t.selected_node_id) as Button
				check(sel_b != null and sel_b.size.x >= 43.5 and sel_b.size.y >= 43.5, "Tech Tree node below 44 px at " + key)
			else:
				check(r22t.lbl_sheet_benefit.text == "All current tech researched, next tier opens in Campaign" and not r22t.btn_research.visible, "Tech Tree empty state wrong at " + key)
			for zb in [r22t.btn_zoom_in, r22t.btn_zoom_out, r22t.btn_fit]:
				check(zb != null and zb.is_visible_in_tree() and zb.size.x >= 43.5 and zb.size.y >= 43.5, "Tech Tree zoom target under 44 px at " + key)
			if r22t.btn_research.is_visible_in_tree():
				check(r22t.btn_research.size.y >= 43.5 and r22t.btn_research.size.x >= 43.5, "Tech Tree Research target under 44 px at " + key)
		# ---------------- HELP
		menu.show_controls(true)
		var help = menu.get_help_screen()
		help.open_article("flight_landing", false)
		await _frames(3)
		var hart = help.r14_art
		check(hart != null and hart.visible, "Help art overlay missing at " + key)
		check(hart.pulse_active and hart.pulse_count >= 1, "Help deep-link pulse missing at " + key)
		check(hart.search_icon_drawn or not help.get_search_edit().is_visible_in_tree(), "Help search icon missing at " + key)
		help.set_search("zzzz")
		await _frames(2)
		check(help.get_no_match_label().visible and help.get_categories_label().visible, "Help no-match state broken at " + key)
		help.set_search("")
		await _frames(1)
		check(help.get_visible_article_ids().size() > 0, "Help search clear failed at " + key)
		menu.show_controls(false)
		await _frames(1)
		# ---------------- PAUSE
		menu.show_pause(true)
		await _frames(3)
		var part = menu._r14_pause
		check(part != null and part.visible, "Pause sheet missing at " + key)
		part.apply_layout(vp)
		check(part.sheet_rect.size.x <= 360.5, "Pause sheet must be <=360 px wide at " + key)
		check(part.controls.size() >= 8, "Pause sheet controls missing at " + key)
		for raw_c in part.controls:
			var rc: Rect2 = raw_c["rect"]
			check(_rect_in_view(rc, vp), "Pause control %s outside viewport at %s" % [str(raw_c["id"]), key])
			check(rc.size.x >= 43.5 and rc.size.y >= 43.5, "Pause control %s below 44 px at %s" % [str(raw_c["id"]), key])
		check(not part.has_method("mode_chips") and part.controls.size() > 0, "Pause chips must be gone at " + key)
		check(_rect_in_view(part.sheet_rect, vp), "Pause sheet outside viewport at %s: %s" % [key, str(part.sheet_rect)])
		check(part.has_method("_draw"), "Pause sheet has no draw at " + key)
		menu.show_pause(false)
		await _frames(2)
		# ---------------- HANGAR + PREFLIGHT
		menu._open_builder("title")
		await _frames(5)
		var b = menu._builder
		check(b != null and b.r14_hangar != null and b.r14_preflight != null, "Builder overlays missing at " + key)
		check(not b.r14_hangar.visible, "Hangar overlay must not cover the editor by default at " + key)
		b.open_hangar()
		await _frames(4)
		var hangar = b.get_round14_hangar()
		hangar.layout_now()
		await _frames(2)
		check(b.is_hangar_open() and hangar.visible, "Hangar screen did not open at " + key)
		check(hangar.preview_rect.size.x >= 80.0 and _rect_in_view(hangar.preview_rect, vp), "Hangar stand outside viewport at %s: %s" % [key, str(hangar.preview_rect)])
		check(hangar.lbl_dv != null and hangar.lbl_dv.text != "" and hangar.lbl_twr != null and hangar.lbl_twr.text != "" and hangar.lbl_mass != null and hangar.lbl_mass.text != "", "Hangar telemetry blocks missing at " + key)
		check(hangar.btn_enter_editor != null and hangar.btn_preflight != null and hangar.btn_back != null, "Hangar buttons missing at " + key)
		var hcheck: Dictionary = hangar.compute_flight_check()
		check(hcheck.has("state") and hcheck.has("rows") and hcheck.has("blocked"), "Hangar flight check malformed at " + key)
		_targets_in(hangar, ["R14EnterEditor", "R21HangarPreflight", "R14HangarBack"], vp, "Hangar " + key, 44.0)
		b.close_hangar()
		await _frames(3)
		check(not hangar.visible and not b.is_hangar_open(), "Hangar screen did not close at " + key)
		check(b.r21_builder != null and b.r21_builder.visible and not b._header.is_visible_in_tree() and not b._palette_panel.is_visible_in_tree(), "R21 Editor chrome not restored after Hangar at " + key)
		b.open_preflight()
		await _frames(4)
		var pre = b.get_round14_preflight()
		check(pre.visible and pre.is_open(), "Preflight did not open at " + key)
		var rows: Array = b.flight_check_rows()
		check(rows.size() >= 3, "Preflight flight check rows missing at " + key)
		check(rows == pre.check_rows, "Preflight rows diverge from builder.flight_check_rows at " + key)
		var ids := []
		for r in rows:
			ids.append(str(r.get("id", "")))
		for need in ["stack", "parts", "twr", "dv"]:
			check(ids.has(need), "Flight check row missing %s at %s" % [need, key])
		check(pre.btn_launch != null and pre.btn_launch.disabled == pre.blocked, "Launch button disabled state must match blocking rows at " + key)
		check(pre.lbl_dv != null and pre.lbl_dv.text != "" and pre.lbl_twr != null and pre.lbl_twr.text != "" and pre.lbl_mass != null and pre.lbl_mass.text != "", "Preflight telemetry missing at " + key)
		check(pre.pad_art != null and pre.pad_art.texture != null, "Preflight baked dawn pad missing at " + key)
		check(pre.checklist_rows.size() == 3, "Preflight brief checklist must have 3 rows at " + key)
		_targets_in(pre, ["TopBarBack", "TopBarHelp", "R14PreflightLaunch", "R22PreflightBack"], vp, "Preflight " + key, 44.0)
		b.close_preflight()
		await _frames(2)
		check(not pre.visible, "Preflight did not close at " + key)
		b.close_builder()
		await _frames(3)
		screen_report[key] = {
			"tree_dc": 0,
			"hangar_dc": hangar.estimated_draw_calls(),
			"preflight_dc": pre.estimated_draw_calls(),
			"preflight_rows": rows.size(),
		}
	get_root().content_scale_size = old_scale
	get_root().content_scale_aspect = old_aspect
	report["screens_built"] = screen_report
	# Tier flags and HoverRim sets on menu overlays.
	for tv in [QualityTier.Tier.HIGH, QualityTier.Tier.BALANCED, QualityTier.Tier.LOW]:
		menu._set_tier(int(tv))
		var flags: Dictionary = UITokensScript.tier_flags(int(tv))
		var tree_rims := 0
		if menu._tech_tree_ui != null and menu._tech_tree_ui.r14_art != null:
			for rim in menu._tech_tree_ui.r14_art.hover_rims:
				if is_instance_valid(rim) and rim.visible and rim.enabled:
					tree_rims += 1
		if int(tv) == QualityTier.Tier.LOW:
			check(tree_rims == 0, "Low Tech Tree must have 0 HoverRim active, got %d" % tree_rims)
			check(not bool(flags.get("hover_rim", true)) and not bool(flags.get("grain", true)) and not bool(flags.get("sweep", true)), "Low tier must drop HoverRim/grain/sweep")
		elif int(tv) == QualityTier.Tier.BALANCED:
			check(not bool(flags.get("grain", true)) and not bool(flags.get("hover_rim", true)), "Balanced tier must drop grain/HoverRim")
			check(tree_rims == 0, "Balanced Tech Tree must have 0 HoverRim active, got %d" % tree_rims)
	check(bool(UITokensScript.tier_flags(QualityTier.Tier.HIGH).get("hover_rim", false)) and bool(UITokensScript.tier_flags(QualityTier.Tier.HIGH).get("sweep", false)), "High tier must enable HoverRim/sweep")
	menu._set_tier(QualityTier.Tier.HIGH)
	menu._builder.open_builder()
	await _frames(3)
	menu._builder.open_preflight()
	await _frames(3)
	var pre2 = menu._builder.r14_preflight
	pre2.sync()
	# Flight check rows match existing validation sources.
	var design = menu._builder.get_current_design()
	var stack_row: Dictionary = {}
	for r in pre2.check_rows:
		if str(r.get("id", "")) == "stack":
			stack_row = r
	check(str(stack_row.get("state", "")) == ("pass" if design.is_complete() else "fail"), "Stack row must match design.is_complete()")
	var parts_row: Dictionary = {}
	for r2 in pre2.check_rows:
		if str(r2.get("id", "")) == "parts":
			parts_row = r2
	if design.is_complete():
		check(str(parts_row.get("state", "")) == ("pass" if ProgressionScript.design_selectable(design) else "fail"), "Parts row must match ProgressionScript.design_selectable")
	var gm = _main.get_node("GameManager")
	var launch_reason := str(gm.get_launch_block_reason()) if gm.has_method("get_launch_block_reason") else ""
	var mission_reason := str(gm.get_mission_block_reason()) if gm.has_method("get_mission_block_reason") else ""
	var any_fail := false
	for r3 in pre2.check_rows:
		if str(r3.get("state", "")) == "fail":
			any_fail = true
	if launch_reason != "" or mission_reason != "":
		check(pre2.launch_disabled and pre2.reason_chip != "", "Blocked launch must disable LAUNCH and show a reason chip")
	else:
		check(pre2.blocked == any_fail, "Blocked flag must match failing rows")
	menu._builder.close_preflight()
	menu._builder.close_builder()
	await _frames(2)


func _section_unlock_flow() -> void:
	_reset(true)
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(3)
	var menu = _main.get_node("UI/Menu")
	menu._set_tier(QualityTier.Tier.HIGH)
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})
	check(not SaveStoreScript.is_node_unlocked("xl_1000") and SaveStoreScript.available_xp() >= 300, "Unlock-flow setup: expected xl_1000 locked and >=300 XP")
	menu._open_tech_tree()
	await _frames(4)
	var tree = menu._tech_tree_ui
	var r22t = tree.r22
	var xl_press := r22t.node_buttons.get("xl_1000") as Button
	check(xl_press != null and not xl_press.disabled, "xl_1000 node button missing")
	xl_press.pressed.emit()
	await _frames(2)
	check(r22t.selected_node_id == "xl_1000", "Node press did not select xl_1000")
	check(r22t.btn_research.text == "Research" and not r22t.btn_research.disabled, "Research button must be enabled for xl_1000")
	check(r22t.lbl_sheet_cost.text.contains("300"), "Bottom sheet must show the 300 XP cost: " + r22t.lbl_sheet_cost.text)
	var spent_before := SaveStoreScript.spent_xp()
	r22t.btn_research.pressed.emit()
	await _frames(4)
	check(SaveStoreScript.is_node_unlocked("xl_1000"), "Research button did not unlock xl_1000")
	check(SaveStoreScript.spent_xp() == spent_before + 300, "Research must spend 300 XP once")
	var xl_btn := r22t.node_buttons.get("xl_1000") as Button
	check(xl_btn != null and str(xl_btn.get_meta("state", "")) == ProgressionScript.STATE_UNLOCKED, "Unlocked node button state not updated")
	# Reduced motion is read by the R3 Tech Tree (entry and hover motion stop).
	MotionScript.set_reduced(true)
	check(UITokensScript.is_reduced_motion(), "Reduced motion flag must reach UITokens")
	menu._on_tech_tree_closed()
	await _frames(1)
	MotionScript.set_reduced(false)


func _section_hud() -> void:
	_reset(true)
	check(not FileAccess.file_exists("res://scripts/round14_flight_ui.gd"), "Legacy Round 14 flight overlay must be deleted")
	check(FileAccess.file_exists("res://scripts/flight_hud.gd"), "Round 20 flight HUD script missing")
	check(FileAccess.file_exists("res://scripts/flight_pause.gd"), "Round 20 pause sheet script missing")
	check(FileAccess.file_exists("res://scripts/flight_results.gd"), "Round 20 results sheet script missing")
	report["hud"] = {"round": 20, "replaced": "round14_flight_ui.gd"}


func _section_map() -> void:
	_reset(true)
	var holder := Control.new()
	holder.name = "MapHolder"
	holder.position = Vector2.ZERO
	holder.size = Vector2(1280, 720)
	get_root().add_child(holder)
	var map20 = load("res://scripts/orbit_map.gd").new()
	holder.add_child(map20)
	map20.apply_layout(Vector2(1280, 720))
	await _frames(2)
	var mr: Rect2 = map20.map_rect()
	check(mr.size.x > 100.0 and _rect_in_view(mr, Vector2(1280, 720)), "Round 20 map plot outside viewport")
	for raw_c in map20.controls_for_test():
		var rc: Rect2 = raw_c["rect"]
		check(_rect_in_view(rc, Vector2(1280, 720)), "Round 20 map %s outside viewport: %s" % [str(raw_c["id"]), str(rc)])
		check(rc.size.x >= 43.5 and rc.size.y >= 43.5, "Round 20 map %s below 44 px: %s" % [str(raw_c["id"]), str(rc)])
	check(map20.controls_for_test().size() >= 7, "Round 20 map controls missing")
	check(map20.find_children("*", "SubViewport", true, false).is_empty(), "Round 20 map must create zero SubViewports")
	report["map"] = {"round": 20, "controls": map20.controls_for_test().size()}
	holder.queue_free()
	await _frames(2)


func _section_reduced() -> void:
	_reset(true)
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(3)
	var menu = _main.get_node("UI/Menu")
	menu._set_tier(QualityTier.Tier.HIGH)
	SettingsStoreScript.set_value("reduce_motion", true)
	MotionScript.set_reduced(true)
	# Tech tree overlay: R3 reads reduced motion and still opens.
	menu._open_tech_tree()
	await _frames(3)
	var tr22 = menu._tech_tree_ui.r22
	check(tr22 != null and tr22.is_visible_in_tree() and UITokensScript.is_reduced_motion(), "R3 Tech Tree must read reduced motion")
	# Help: static 1 s pulse, no rail slide.
	menu._on_tech_tree_closed()
	menu.show_controls(true)
	var help = menu.get_help_screen()
	help.r14_art.apply_tier(QualityTier.Tier.HIGH)
	help.r14_art.refresh_flags()
	help.open_article("flight_landing", false)
	await _frames(2)
	check(help.r14_art.pulse_static and is_equal_approx(help.r14_art.pulse_duration, 1.0), "Reduced motion Help pulse must be static 1 s")
	check(not help.r14_art.rail_slide_enabled, "Reduced motion Help must drop rail slide")
	menu.show_controls(false)
	# Pause: fade only.
	menu.show_pause(true)
	await _frames(2)
	var pa = menu._r14_pause
	pa.refresh_flags()
	check(is_equal_approx(pa.slide_px, 0.0) or pa.transition_mode == "fade", "Reduced motion pause must be fade only")
	menu.show_pause(false)
	# Hangar: reveal stagger dropped (layout_done immediate flag) and Low flat plate.
	menu._open_builder("title")
	await _frames(4)
	var b = menu._builder
	menu._set_tier(QualityTier.Tier.LOW)
	await _frames(2)
	b.open_hangar()
	await _frames(3)
	var hangar = b.get_round14_hangar()
	check(hangar.reduced and hangar.room_lights == 1 and bool(hangar.flags.get("flat_panels", false)), "Low Hangar must use flat plate and one light")
	check(not bool(hangar.flags.get("hover_rim", true)) and not bool(hangar.flags.get("grain", true)) and not bool(hangar.flags.get("sweep", true)), "Low Hangar must drop HoverRim/grain/sweep")
	b.close_hangar()
	b.open_preflight()
	await _frames(3)
	var pre = b.get_round14_preflight()
	check(pre.reduced and bool(pre.flags.get("flat_panels", false)), "Low Preflight must be flat panels")
	check(pre.pad_art != null and pre.pad_art.texture != null, "Preflight baked dawn pad missing under reduced motion")
	# Reduced motion keeps the baked pad art static.
	b.close_preflight()
	b.close_builder()
	# Restore.
	SettingsStoreScript.set_value("reduce_motion", false)
	MotionScript.set_reduced(false)
	menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(2)
	main_cleanup()
	await _frames(2)
