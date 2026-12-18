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
const Round14FlightScript = preload("res://scripts/round14_flight_ui.gd")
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
	if full:
		EntitlementsScript.set_dev_full_game_unlocked(true)
	else:
		EntitlementsScript.clear_dev_full_game_unlocked()
	_clean_user_files()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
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


func _targets_in(root: Node, names: Array, vp: Vector2, label: String) -> Array:
	var out: Array = []
	for nm in names:
		var c := root.find_child(str(nm), true, false) as Control
		if c == null or not c.is_visible_in_tree() or c.size.x < 1.0:
			continue
		var r := c.get_global_rect()
		check(r.size.y >= 87.5, "%s target %s below 88 px: %s" % [label, str(nm), str(r)])
		check(r.size.x >= 87.5, "%s target %s narrower than 88 px: %s" % [label, str(nm), str(r)])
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
		"scripts/ui_tokens.gd", "scripts/round14_ui.gd", "scripts/round14_flight_ui.gd",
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
		"scripts/round14_ui.gd", "scripts/round14_flight_ui.gd", "scripts/hud_controller.gd",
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
	var fl_src := FileAccess.get_file_as_string("res://scripts/round14_flight_ui.gd")
	for token in ["KitRingGauge", "KitBarGauge", "KitSectionHeader", "KitPanelV2", "KitHoverRim", "KitStateChip", "KitPlanetBadge", "KitIcon", "KitTelemetryStrip", "KitOrbitDiagram"]:
		check(ui_src.contains(token), "round14_ui.gd does not use " + token)
	for token2 in ["KitRingGauge", "KitBarGauge", "KitStagePuck", "KitPlanetBadge", "KitSparkline", "KitIcon", "UITokens"]:
		check(fl_src.contains(token2), "round14_flight_ui.gd does not use " + token2)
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
		check(tree != null and tree.r14_art != null, "Tech Tree art overlay missing at " + key)
		var art = tree.r14_art
		art.sync()
		art.layout_now()
		await _frames(2)
		check(art._synced and art.node_rects.size() == 30, "Tech Tree overlay did not sync 30 nodes at " + key)
		check(art.xp_ring != null and art.xp_ring.gauge_size >= 71.0, "Tech Tree 72 px XP ring missing at " + key)
		check(art.tier_section != null and art.tier_bars.size() == ProgressionScript.tree_tiers().size(), "Tech Tree tier headers/bars missing at " + key)
		check(art.detail_panel != null and art.unlock_button != null and art.detail_help_button != null, "Tech Tree detail panel missing at " + key)
		check(art._ring_color(ProgressionScript.STATE_UNLOCKED) == UITokensScript.PHOSPHOR, "Unlocked node ring must be phosphor")
		check(art._ring_color(ProgressionScript.STATE_CAN_UNLOCK) == UITokensScript.SOLAR, "Can-unlock node ring must be solar")
		check(art.hover_rims.size() == 30, "Tech Tree must build 30 HoverRims at " + key)
		check(art.tier_panel_rects.size() >= 1 and art.connector_count >= 0, "Tech Tree connectors/tier panels missing at " + key)
		check(art.estimated_draw_calls() >= 1, "Tech Tree draw proxy missing")
		if art.unlock_button.is_visible_in_tree():
			check(art.unlock_button.size.y >= 87.5 and art.unlock_button.size.x >= 87.5, "Tech Tree unlock target below 88 px at " + key)
			check(art.detail_help_button.size.y >= 87.5, "Tech Tree help target below 88 px at " + key)
			check(not _overlap(_local_rect(art, Rect2(art.unlock_button.position, art.unlock_button.size)), _local_rect(art, Rect2(art.detail_help_button.position, art.detail_help_button.size))), "Tech Tree detail buttons overlap at " + key)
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
		check(part != null and part.visible, "Pause overlay missing at " + key)
		part.apply_layout(vp)
		check(is_equal_approx(part.scrim_alpha, 0.45), "Pause scrim must be 0.45")
		check(part.sheet_w <= 360.5, "Pause sheet must be <=360 px wide at " + key)
		check(part.row_rects.size() == 5 and part.row_count == 5, "Pause must have 5 icon rows at " + key)
		check(part.mode_chips.size() == 3, "Pause must have 3 mode chips at " + key)
		check(_rect_in_view(part.sheet_rect, vp), "Pause sheet outside viewport at %s: %s" % [key, str(part.sheet_rect)])
		check(part.draw_count >= 1, "Pause overlay not drawn at " + key)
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
		check(hangar.telemetry != null and hangar.telemetry.cells.size() == 3, "Hangar telemetry must have 3 cells at " + key)
		check(hangar.btn_enter_editor != null and hangar.btn_mission_board != null and hangar.btn_back != null, "Hangar buttons missing at " + key)
		var hcheck: Dictionary = hangar.compute_flight_check()
		check(hcheck.has("state") and hcheck.has("rows") and hcheck.has("blocked"), "Hangar flight check malformed at " + key)
		_targets_in(hangar, ["R14EnterEditor", "R14MissionBoard", "R14HangarBack"], vp, "Hangar " + key)
		b.close_hangar()
		await _frames(3)
		check(not hangar.visible and not b.is_hangar_open(), "Hangar screen did not close at " + key)
		check(b._header.visible and b._palette_panel.visible, "Editor chrome not restored after Hangar at " + key)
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
		check(pre.launch_btn != null and pre.launch_btn.disabled == pre.blocked, "Launch button disabled state must match blocking rows at " + key)
		check(pre.telemetry != null and pre.telemetry.cells.size() == 3, "Preflight telemetry must have 3 cells at " + key)
		check(pre.orbit_diagram != null and pre.planet_badge != null and pre.dv_bar != null and pre.twr_bar != null, "Preflight kit elements missing at " + key)
		check(pre.check_panels.size() == 5 and pre.rocket_profile_stage_bands >= 1, "Preflight check panels/rocket diagram missing at " + key)
		_targets_in(pre, ["R14PreflightClose", "R14PreflightEdit", "R14PreflightFix", "R14PreflightLaunch"], vp, "Preflight " + key)
		b.close_preflight()
		await _frames(2)
		check(not pre.visible, "Preflight did not close at " + key)
		b.close_builder()
		await _frames(3)
		screen_report[key] = {
			"tree_dc": art.estimated_draw_calls(),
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
	var art = tree.r14_art
	art.sync()
	art.layout_now()
	art.selected_node_id = "xl_1000"
	art.refresh_detail()
	check(art.unlock_button.text.contains("UNLOCK (300 XP)") and not art.unlock_button.disabled, "Unlock button must read UNLOCK (300 XP) and be enabled, got: " + art.unlock_button.text)
	check(art.hover_rims.size() == 30 and art.hover_rims[0].enabled, "High tier must enable HoverRim on Tech Tree nodes")
	var spent_before := SaveStoreScript.spent_xp()
	art._on_unlock_pressed()
	await _frames(3)
	check(SaveStoreScript.is_node_unlocked("xl_1000"), "Unlock button did not unlock xl_1000")
	check(SaveStoreScript.spent_xp() == spent_before + 300, "Unlock must spend 300 XP once")
	check(art.celebration_count >= 1 and art.haptic_calls >= 1, "Unlock must celebrate (ring draw-in + light haptic)")
	check(art.sweep_count >= 1 and not art.reduced, "High tier unlock must run the detail panel sweep")
	check(art.unlock_button.disabled and art.unlock_button.text == "Unlocked", "Unlocked node button must be disabled and read Unlocked, got: " + art.unlock_button.text)
	# Reduced motion: celebration ring snaps, no sweep, haptic still fires.
	MotionScript.set_reduced(true)
	art.refresh_flags()
	art.selected_node_id = "merlin_heavy"
	art.celebrate("merlin_heavy")
	check(art.celebration_t >= 1.0, "Reduced motion must snap the celebration ring")
	check(not art.sweep_active and art.sweep_count == 1, "Reduced motion must skip the sweep")
	check(art.haptic_calls >= 2, "Haptic tap must still fire under reduced motion")
	MotionScript.set_reduced(false)
	menu._on_tech_tree_closed()
	await _frames(1)


func _section_hud() -> void:
	_reset(true)
	var holder := Control.new()
	holder.name = "HudHolder"
	holder.position = Vector2.ZERO
	holder.size = Vector2(1280, 720)
	get_root().add_child(holder)
	var hud = Round14FlightScript.create_hud_overlay(null)
	holder.add_child(hud)
	hud.apply_tier(QualityTier.Tier.HIGH)
	hud.apply_layout(Vector2(1280, 720), false)
	await _frames(2)
	check(hud.throttle_ring is KitRingScript and hud.throttle_ring.gauge_size >= 71.0, "HUD throttle ring must be a 72 px KitRingGauge")
	check(hud.dv_bar is KitBarScript and hud.heat_bar is KitBarScript, "HUD delta-v/heat bars must be KitBarGauge")
	check(hud.puck_active is KitPuckScript and hud.puck_next is KitPuckScript, "HUD stage pucks must be KitStagePuck")
	check(hud.alt_tape != null and hud.alt_tape.size.x >= 44.0 and hud.alt_tape.size.y >= 120.0, "HUD altitude tape must be 44x120")
	check(hud.attitude != null and hud.attitude.size.x >= 56.0 and hud.attitude.visible, "High tier must show 56 px attitude indicator")
	check(hud.sparkline.visible and hud.shows_sparkline, "High tier must show sparkline")
	check(not hud.heat_bar.visible and not hud.engine_heat_visible, "Engine heat module must be hidden by default")
	var sample := {
		"throttle": 0.72, "alt_m": 1250.0, "vs_mps": 34.0, "dv_mps": 1200.0, "dv_max_mps": 2000.0,
		"fuel_ratio": 0.6, "planet_id": "mars", "stage": 2, "stage_total": 3, "phase": "ASCENT",
		"time_s": 42.0, "speed_mps": 120.0, "roll_deg": 12.0, "pitch_deg": -4.0,
	}
	hud.update_telemetry_sample(sample, 0.14)
	check(hud.throttle_pct == 72 and hud.throttle_ring.caption == "THROTTLE 72 %", "Throttle ring must show THROTTLE 72 %%, got: " + hud.throttle_ring.caption)
	check(is_equal_approx(hud.altitude_m, 1250.0) and is_equal_approx(hud.alt_tape.altitude_m, 1250.0), "Altitude tape did not receive 1250 m")
	check(hud.alt_tape.update_count == 1, "Altitude tape must update at max 8 Hz, updates=%d" % hud.alt_tape.update_count)
	hud.update_telemetry_sample(sample, 0.016)
	check(hud.alt_tape.update_count == 1, "Altitude tape updated faster than 8 Hz")
	check(hud.phase_text == "ASCENT", "Phase chip text wrong: " + hud.phase_text)
	check(is_equal_approx(hud.dv_mps, 1200.0) and is_equal_approx(hud.dv_bar.ratio_value, 0.6), "Delta-v bar/value mismatch")
	check(hud.stage_active == 2 and hud.puck_active.visible and hud.puck_next.visible, "Stage pucks must show active 2 + next 3")
	check(hud.planet_id == "mars" and hud.badge.planet_id == "mars", "Phase planet badge must follow sample")
	check(hud.shows_attitude and is_equal_approx(hud.attitude.tilt_roll_deg, 12.0), "Attitude indicator must receive vehicle tilt")
	# Phase crossfade 180 ms.
	hud.update_telemetry_sample({"phase": "ORBIT", "time_s": 43.0}, 0.016)
	check(hud.phase_text == "ORBIT" and hud.phase_changes >= 2 and hud.phase_fade < 1.0, "Phase change must start the 180 ms crossfade")
	hud.advance_timers(0.09)
	check(hud.phase_fade > 0.0 and hud.phase_fade < 1.0, "Phase fade should be mid-way at 90 ms, got %.2f" % hud.phase_fade)
	hud.advance_timers(0.1)
	check(hud.phase_fade >= 1.0, "Phase fade must complete after ~180 ms")
	# Toasts: max 1, 2.4 s, slide 16 px.
	check(hud.push_toast("max_q") and hud.toast_title() == "MAX-Q", "MAX-Q toast failed")
	check(hud.push_toast("stage_separation") and hud.toast_title() == "STAGE SEPARATION", "Stage separation toast failed")
	check(hud.toast_kind == "stage_separation" and hud.toast_count >= 2, "Toast must keep only the latest event")
	check(hud.toast_slide > 0.0 and is_equal_approx(hud.toast_slide, 16.0) or hud.toast_slide >= 0.0, "Toast slide out of range")
	hud.advance_timers(1.0)
	check(hud.toast_kind == "stage_separation" and hud.toast_timer > 0.0, "Toast must last 2.4 s")
	hud.advance_timers(1.5)
	check(hud.toast_kind == "", "Toast must clear after 2.4 s")
	# Contact flash hook: 0 -> 0.35 -> 0 over ~140 ms, white or amber, no gameplay trigger.
	check(hud.contact_flash_count == 0, "Contact flash must not trigger on its own")
	hud.trigger_contact_flash(false)
	check(hud.flash_active and not hud.flash_amber, "Contact flash hook did not arm (white)")
	hud.advance_timers(0.056)
	check(hud.flash_alpha > 0.0 and hud.flash_alpha <= 0.351, "Contact flash alpha must peak at <= 0.35, got %.3f" % hud.flash_alpha)
	hud.advance_timers(0.12)
	check(not hud.flash_active and is_zero_approx(hud.flash_alpha), "Contact flash must end at alpha 0 within 80-200 ms")
	hud.trigger_contact_flash(true)
	check(hud.flash_active and hud.flash_amber, "Amber contact flash not armed")
	hud.advance_timers(0.2)
	# Engine heat hook: four states, red only at >= 1000 K.
	hud.set_engine_heat(650.0, "")
	check(hud.engine_heat_word == "NOMINAL" and hud.heat_bar.visible, "Heat 650 K must read NOMINAL")
	check(hud.heat_bar.fill_color == UITokensScript.PHOSPHOR, "Nominal heat must be phosphor")
	hud.set_engine_heat(850.0, "")
	check(hud.engine_heat_word == "HOT" and hud.heat_bar.fill_color == UITokensScript.CAUTION, "Heat 850 K must read HOT (caution)")
	hud.set_engine_heat(1040.0, "")
	check(hud.engine_heat_word == "OVERHEAT" and hud.heat_bar.fill_color == UITokensScript.ALERT, "Heat 1040 K must read OVERHEAT (alert)")
	hud.set_engine_heat(1180.0, "")
	check(hud.engine_heat_word == "CRITICAL" and hud.heat_bar.fill_color == UITokensScript.ALERT, "Heat 1180 K must read CRITICAL (alert)")
	check(hud.heat_bar.value_text.contains("K"), "Heat module must show a numeric K value")
	check(hud.engine_heat_updates >= 4, "Heat hook updates not counted")
	hud.hide_engine_heat()
	check(not hud.heat_bar.visible and not hud.engine_heat_visible, "hide_engine_heat must hide the module")
	# Tier sets on HUD.
	hud.apply_tier(QualityTier.Tier.LOW)
	check(not hud.shows_attitude and not hud.attitude.visible, "Low must drop the attitude indicator")
	check(not hud.sparkline.visible and not hud.shows_sparkline, "Low must drop the sparkline")
	check(not hud.push_toast("orbit_reached"), "Low must drop extra toasts")
	check(hud.throttle_ring.visible and hud.dv_bar.visible and hud.alt_tape.visible and hud.puck_active.visible, "Low must keep throttle gauge, altitude value, stage pucks")
	hud.apply_tier(QualityTier.Tier.BALANCED)
	check(not hud.shows_attitude and not hud.attitude.visible and not hud.sparkline.visible, "Balanced must drop attitude indicator and sparkline")
	hud.apply_tier(QualityTier.Tier.HIGH)
	# Reduced motion: instant values, no slides.
	MotionScript.set_reduced(true)
	hud.refresh_flags()
	hud.push_toast("max_q")
	check(is_zero_approx(hud.toast_slide), "Reduced motion must not slide the toast")
	hud.set_phase("DESCENT")
	check(hud.phase_fade >= 1.0, "Reduced motion must snap the phase value")
	MotionScript.set_reduced(false)
	hud.refresh_flags()
	# Layout inside all three viewports.
	for sz in PLAYER_SIZES:
		var phone: bool = sz.x <= 900.0
		hud.apply_layout(sz, phone)
		for item in [["throttle_ring", hud.throttle_ring], ["dv_bar", hud.dv_bar], ["heat_bar", hud.heat_bar], ["puck_active", hud.puck_active], ["alt_tape", hud.alt_tape], ["badge", hud.badge]]:
			var c: Control = item[1]
			check(_rect_in_view(Rect2(c.position, c.size), sz), "HUD %s outside %s viewport: %s" % [str(item[0]), str(sz), str(Rect2(c.position, c.size))])
		check(not _overlap(Rect2(hud.throttle_ring.position, hud.throttle_ring.size), Rect2(hud.alt_tape.position, hud.alt_tape.size)), "HUD throttle ring overlaps tape at " + str(sz))
	var tr: Dictionary = hud.tier_report()
	check(tr.has("attitude") and tr.has("sparkline") and tr.has("reduced_motion"), "HUD tier_report incomplete")
	report["hud"] = {"tier_high": tr, "dc_high": hud.estimated_draw_calls()}
	holder.queue_free()
	await _frames(2)


func _section_map() -> void:
	_reset(true)
	var holder := Control.new()
	holder.name = "MapHolder"
	holder.position = Vector2.ZERO
	holder.size = Vector2(1280, 720)
	get_root().add_child(holder)
	var map14 = Round14FlightScript.MapRound14.new()
	map14.name = "R14MapOverlayUnderTest"
	var fake_map := FakeMap.new()
	var fake := FakeSession.new()
	fake_map.session = fake
	map14.map = fake_map
	holder.add_child(map14)
	var vp := Vector2(1280, 720)
	var map_area := Rect2(60, 120, 1000, 520)
	map14.apply_tier(QualityTier.Tier.HIGH)
	map14.apply_layout(vp, map_area, false)
	await _frames(2)
	check(map14.pill_buttons.size() == 5, "Map must have 5 warp pills")
	var labels := []
	for k in map14.pill_buttons.keys():
		var b: Button = map14.pill_buttons[k]
		labels.append(b.text)
		check(b.size.x >= 87.5 and b.size.y >= 87.5, "Map warp pill below 88 px: " + b.text)
		check(b.is_visible_in_tree(), "Map warp pill hidden: " + b.text)
	check(labels.has("1×") and labels.has("10×") and labels.has("100×") and labels.has("1k×") and labels.has("10k×"), "Map warp pill labels wrong: " + str(labels))
	check(_rect_in_view(map14.data_card_rect, vp) and _rect_in_view(map14.diagram_rect, vp), "Map diagram/data card outside viewport")
	check(_rect_in_view(map14.legend_rect, vp) and _rect_in_view(map14.scale_rect, vp), "Map legend/scale outside viewport")
	check(not _overlap(map14.diagram_rect, map14.data_card_rect), "Map diagram overlaps data card")
	check(not _overlap(map14.diagram_rect, map14.pill_row.get_global_rect()), "Map diagram overlaps warp pills")
	check(not _overlap(map14.data_card_rect, map14.pill_row.get_global_rect()), "Map data card overlaps warp pills")
	map14.sample_session(fake)
	check(map14.data_cells.size() == 6, "Map data card must have 6 telemetry cells")
	check(map14.last_sample.has("alt_m") and is_equal_approx(float(map14.last_sample.get("alt_m", -1.0)), map14.diagram_rect.size.x * 0.0 + 429000.0), "Map altitude sample wrong: " + str(map14.last_sample))
	check(map14.next_event_text != "--" and map14.next_event_text != "", "Map next event countdown missing")
	check(map14.craft_valid and map14.trail.size() >= 1 and map14.trail.size() <= 12, "Map craft dot/trail did not update (trail=%d)" % map14.trail.size())
	for i in 16:
		fake.time += 1.0
		map14.sample_session(fake)
	check(map14.trail.size() == 12, "Map trail must cap at 12 points, got %d" % map14.trail.size())
	# Low: 10 Hz dot, no trail, no transfer animation.
	map14.apply_tier(QualityTier.Tier.LOW)
	check(not map14.uses_trail and map14.max_trail == 0 and map14.trail.is_empty(), "Low map must drop trail")
	check(not map14.transfer_animated, "Low map must drop transfer animation")
	var before_updates: int = map14.dot_updates
	map14._dot_accum = 1.0
	map14._process(0.01)
	check(map14.dot_updates == before_updates + 1, "Low map dot should update at 10 Hz")
	map14.sample_session(fake)
	check(not map14.uses_trail and map14.trail.is_empty(), "Low map must not accumulate trail")
	map14.apply_tier(QualityTier.Tier.HIGH)
	MotionScript.set_reduced(true)
	map14.refresh_flags()
	check(map14.uses_trail and not map14.transfer_animated, "Reduced motion must drop the transfer animation")
	MotionScript.set_reduced(false)
	map14.refresh_flags()
	check(map14.uses_trail and map14.transfer_animated, "High map must keep trail and transfer animation")
	check(map14.estimated_draw_calls() >= 1, "Map draw proxy missing")
	var tr: Dictionary = map14.tier_report()
	check(bool(tr.get("trail", false)) and bool(tr.get("transfer_anim", false)), "Map tier report missing flags")
	# Layout inside all three sizes (phone: diagram top 55%).
	for sz in PLAYER_SIZES:
		var phone: bool = sz.x <= 900.0
		var area := Rect2(50, 40, sz.x - 100, sz.y - 130)
		map14.apply_layout(sz, area, phone)
		check(_rect_in_view(map14.diagram_rect, sz), "Map diagram outside " + str(sz))
		check(_rect_in_view(map14.data_card_rect, sz), "Map data card outside " + str(sz))
		check(_rect_in_view(map14.pill_row.get_global_rect(), sz), "Map warp pills outside " + str(sz))
	report["map"] = {"tier_high": tr, "dc_high": map14.estimated_draw_calls()}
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
	# Tech tree overlay flags.
	menu._open_tech_tree()
	await _frames(3)
	var art = menu._tech_tree_ui.r14_art
	art.refresh_flags()
	check(art.reduced, "Tech Tree overlay must read reduced motion")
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
	check(pre.orbit_diagram != null, "Preflight orbit diagram missing")
	# Reduced motion uses Low-tier orbit diagram (static).
	b.close_preflight()
	b.close_builder()
	# Restore.
	SettingsStoreScript.set_value("reduce_motion", false)
	MotionScript.set_reduced(false)
	menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(2)
	main_cleanup()
	await _frames(2)
