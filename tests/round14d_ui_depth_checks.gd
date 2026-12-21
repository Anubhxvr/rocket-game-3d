extends SceneTree
## Round 14d checks: saved "UI detail: Simple / Advanced" setting through the
## central UiDepth helper. Checks default Simple, save/load persistence, exact
## label swaps, Advanced-only rows hidden in Simple and shown in Advanced,
## human time formatting, the Speed change left definition, settings/HUD/map
## layouts at 844x390 + 1280x720 + 1565x720, and protected files unchanged.
## Run: godot --headless --path . --fixed-fps 60 --script tests/round14d_ui_depth_checks.gd

const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const UiDepthScript = preload("res://scripts/ui_depth.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const MotionScript = preload("res://scripts/motion.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
const PROTECTED_HASHES := {
	"scripts/rocket_math.gd": "892e0ce6bf7cc1239efddc24f76a65f488eb212c2af5f02a331276ddb14383f4",
	"scripts/combo_table.gd": "491d747c854f9009564a3744eac3957a9036461d4ffb91cc848dd19ad97016d4",
	"scripts/rocket_design.gd": "0e36d1a83c76ac507bf2b8c0e4c717942ba09f337eec8d84b53baec8a3969e2e",
	"scripts/mission_defs.gd": "7a6398a5b75ef663fb959a9446eb891e5dad3836bcbe47d5e1e16912c98654c9",
	"scripts/campaign_ladder.gd": "491323f38ffefbce02d071cfa2e510a64b6082c2dbfb34808d35ac4b07ad37e1",
	"scripts/save_store.gd": "01b888896057ad991896e3574822753cf9d908df17dd80dc330064dc9b110586",
}
const EXPECTED_LABELS := {
	"ascent_speed": ["Speed", "Surface speed"],
	"orbit_speed": ["Speed around Earth", "Orbital speed"],
	"high_point": ["High point", "Apoapsis (Ap)"],
	"low_point": ["Low point", "Periapsis (Pe)"],
	"speed_change_left": ["Speed change left", "Ship dv"],
	"speed_change_needed": ["Speed change needed", "Node dv"],
	"speed_vs_target": ["Speed vs target", "Relative velocity"],
	"closest_pass": ["Closest pass", "Time to closest approach"],
	"next_launch_window": ["Next launch window", "Transfer window"],
}

var failures: Array[String] = []
var checks_run: int = 0
var _main: Node = null
var report: Dictionary = {"round": "14d", "date": "2026-12-17", "checks": {}}


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error("R14D_CHECK: " + message)
	return ok


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _sha256_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()


func _overlap(a: Rect2, b: Rect2, margin: float = 1.5) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin


func _rect_in_view(r: Rect2, vp: Vector2, tol: float = 1.0) -> bool:
	return r.size.x >= 1.0 and r.size.y >= 1.0 and r.position.x >= -tol and r.position.y >= -tol and r.end.x <= vp.x + tol and r.end.y <= vp.y + tol


func _join_strings(strings: Array) -> String:
	var out := ""
	for s in strings:
		out += str(s[1]) + " | "
	return out


func _section_defaults_and_labels() -> void:
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	check(not UiDepthScript.is_advanced(), "Default UI detail must be Simple")
	check(UiDepthScript.SIMPLE == "simple" and UiDepthScript.ADVANCED == "advanced", "Mode names wrong")
	check(UiDepthScript.mode_name() == "simple" and UiDepthScript.mode_label() == "Simple", "Default mode label wrong")
	check(SettingsStoreScript.hud_mode() == "simple", "Default stored setting must be simple")
	check(int(SettingsStoreScript.get_value("version", 0)) == 1, "Settings version must stay 1")
	check(UiDepthScript.SIMPLE_HELP == "Simple uses plain words. Advanced shows exact orbit terms and more numbers.", "Settings helper line wrong")
	check(UiDepthScript.definition("speed_change_left") == "How much faster or slower the ship can still go.", "Speed change left definition wrong")
	check(UiDepthScript.definition("unknown") == "", "Unknown definition must be empty")
	# Label swaps in Simple.
	for key in EXPECTED_LABELS.keys():
		var pair: Array = EXPECTED_LABELS[key]
		check(UiDepthScript.label(str(key)) == str(pair[0]), "Simple label wrong for %s: %s" % [str(key), UiDepthScript.label(str(key))])
	check(UiDepthScript.phase_lead_text("Mars", 44.0) == "Mars leads by 44 deg", "Simple phase label wrong: " + UiDepthScript.phase_lead_text("Mars", 44.0))
	# Switch to Advanced (saved through existing settings key).
	UiDepthScript.set_advanced(true)
	check(UiDepthScript.is_advanced(), "Advanced mode not set")
	check(SettingsStoreScript.hud_mode() == "pro", "Advanced mode must use existing pro key")
	for key in EXPECTED_LABELS.keys():
		var pair2: Array = EXPECTED_LABELS[key]
		check(UiDepthScript.label(str(key)) == str(pair2[1]), "Advanced label wrong for %s: %s" % [str(key), UiDepthScript.label(str(key))])
	check(UiDepthScript.phase_lead_text("Mars", 44.0) == "Phase angle 44° / Ejection angle 44°", "Advanced phase label wrong: " + UiDepthScript.phase_lead_text("Mars", 44.0))
	check(UiDepthScript.detail_visible(true) and not UiDepthScript.detail_visible(false), "detail_visible wrong in Advanced")
	UiDepthScript.set_advanced(false)
	check(not UiDepthScript.detail_visible(true), "detail_visible must be false in Simple")
	# Human time formats.
	check(UiDepthScript.human_time(12.0) == "12s", "human_time 12s wrong: " + UiDepthScript.human_time(12.0))
	check(UiDepthScript.human_time(252.0) == "4m 12s", "human_time 4m 12s wrong: " + UiDepthScript.human_time(252.0))
	check(UiDepthScript.human_time(6120.0) == "1h 42m", "human_time 1h 42m wrong: " + UiDepthScript.human_time(6120.0))
	check(UiDepthScript.human_time(38.0 * 86400.0) == "38 d", "human_time 38 d wrong: " + UiDepthScript.human_time(38.0 * 86400.0))
	check(UiDepthScript.human_time(-1.0) == "--", "human_time negative must be --")
	# Helper show/hide row.
	var row := Label.new()
	check(not UiDepthScript.apply_detail_row(row, true), "apply_detail_row must return false in Simple")
	check(not row.visible, "apply_detail_row must hide row in Simple")
	UiDepthScript.set_advanced(true)
	check(UiDepthScript.apply_detail_row(row, true) and row.visible, "apply_detail_row must show row in Advanced")
	check(not UiDepthScript.apply_detail_row(row, false) and not row.visible, "apply_detail_row must hide unavailable row in Advanced")
	row.free()
	UiDepthScript.set_advanced(false)
	# Persistence after save/load.
	UiDepthScript.set_advanced(true)
	SettingsStoreScript.save_settings()
	SettingsStoreScript._loaded = false
	var loaded: Dictionary = SettingsStoreScript.load_settings()
	check(str(loaded.get("hud_mode", "")) == "pro", "Advanced did not persist across save/load")
	check(UiDepthScript.is_advanced(), "UiDepth not Advanced after reload")
	UiDepthScript.set_advanced(false)
	SettingsStoreScript.save_settings()
	SettingsStoreScript._loaded = false
	SettingsStoreScript.load_settings()
	check(not UiDepthScript.is_advanced(), "Simple did not persist across save/load")
	# Old settings file with hud_mode=pro still loads as Advanced, no new keys needed.
	var f := FileAccess.open(SettingsStoreScript.PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("[settings]\nversion=1\nquality=\"high\"\nhud_mode=\"pro\"\nmaster=72\nmusic=35\nsfx=90\nmute=false\ncamera_shake=true\nhints_seen=[\"steer\"]\n")
		f.close()
	SettingsStoreScript._loaded = false
	SettingsStoreScript.load_settings()
	check(UiDepthScript.is_advanced(), "Legacy settings.cfg with hud_mode pro must load Advanced")
	check(is_equal_approx(float(SettingsStoreScript.get_value("master", 0.0)), 72.0), "Legacy settings data lost")
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	check(not UiDepthScript.is_advanced(), "Reset must return to Simple")
	report["defaults_labels"] = {"labels": EXPECTED_LABELS.size(), "human_time": [UiDepthScript.human_time(12.0), UiDepthScript.human_time(252.0), UiDepthScript.human_time(6120.0), UiDepthScript.human_time(38.0 * 86400.0)]}


func _section_protected() -> void:
	for path in PROTECTED_HASHES.keys():
		var got := _sha256_file("res://" + str(path))
		check(got == str(PROTECTED_HASHES[path]), "Protected file hash changed: %s got %s" % [str(path), got])
	check(MissionDefsScript.get_defs().size() == 37, "MissionDefs must stay 37")
	check(MissionDefsScript.get_ids().size() == 37, "MissionDefs IDs must stay 37")
	check(RocketDesignScript.presets().size() == 9, "RocketDesign presets must stay 9")
	check(CampaignLadderScript.STEPS.size() == 15, "Campaign ladder must stay 15 steps")
	check(SaveStoreScript.VERSION == 3, "SaveStore VERSION must stay 3, got %d" % SaveStoreScript.VERSION)
	check(SettingsStoreScript.VERSION == 1, "Settings version must stay 1")
	report["protected"] = {"hashes": PROTECTED_HASHES, "mission_defs": 37, "presets": 9, "ladder": 15, "save_version": SaveStoreScript.VERSION}


func _reset_state() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	SaveStoreScript.dev_unlock_all_nodes()


func _section_settings_ui() -> void:
	_reset_state()
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(4)
	var menu = _main.get_node("UI/Menu")
	var hud = _main.get_node("UI/HUD")
	check(hud.get_hud_mode() == "simple", "HUD default mode must be simple")
	menu.get_node("PauseMenu").visible = true
	menu._on_settings_pressed()
	menu._settings_tab = "video"
	menu._apply_settings_tab()
	await _frames(3)
	var helper := menu.find_child("LblUiDetailHelp", true, false) as Label
	check(helper != null and helper.visible, "UI detail helper label missing")
	if helper != null:
		check(helper.text == UiDepthScript.SIMPLE_HELP, "UI detail helper text wrong: " + helper.text)
	check(menu.btn_hud_simple.text.contains("Simple") and menu.btn_hud_pro.text.contains("Advanced"), "Settings buttons must say Simple / Advanced: %s / %s" % [menu.btn_hud_simple.text, menu.btn_hud_pro.text])
	check(menu.btn_hud_simple.get_meta("active", false) and not menu.btn_hud_pro.get_meta("active", false), "Simple must be active by default")
	var lbl_hud := menu.find_child("LblHud", true, false) as Label
	check(lbl_hud != null and lbl_hud.text == "UI DETAIL", "Settings label must say UI DETAIL")
	# Toggle through the real settings buttons and check persistence.
	menu.btn_hud_pro.pressed.emit()
	await _frames(2)
	check(UiDepthScript.is_advanced() and hud.get_hud_mode() == "pro", "Advanced button did not apply")
	check(menu.btn_hud_pro.text.begins_with("●") and menu.btn_hud_simple.text.begins_with("○"), "Advanced active mark wrong")
	check(bool(hud.pro_period.visible), "Advanced detail row should be visible in Advanced")
	menu.btn_hud_simple.pressed.emit()
	await _frames(2)
	check(not UiDepthScript.is_advanced() and hud.get_hud_mode() == "simple", "Simple button did not apply")
	# Layout at all sizes: settings panel + helper inside viewport, no overlap.
	for sz in SIZES:
		get_root().content_scale_size = Vector2i(int(sz.x), int(sz.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(sz.x), int(sz.y))
		await _frames(4)
		menu._layout_responsive()
		await _frames(2)
		var vp: Vector2 = sz
		var label := "settings@%dx%d" % [int(vp.x), int(vp.y)]
		var panel := menu.settings_panel.get_node("Panel") as Control
		check(_rect_in_view(panel.get_global_rect(), vp, 1.5), label + ": panel outside viewport " + str(panel.get_global_rect()))
		var help_r := helper.get_global_rect()
		check(_rect_in_view(help_r, vp), label + ": helper outside viewport " + str(help_r))
		check(panel.get_global_rect().encloses(help_r), label + ": helper outside panel " + str(help_r))
		var row_r: Rect2 = menu.get_node("PauseMenu/SettingsPanel/Panel/Scroll/VBox/HudRow").get_global_rect()
		check(not _overlap(row_r, help_r), label + ": helper overlaps Simple/Advanced row")
		var close_r: Rect2 = menu.btn_close_settings.get_global_rect()
		check(_rect_in_view(close_r, vp), label + ": close outside viewport " + str(close_r))
		check(not _overlap(help_r, close_r), label + ": helper overlaps close")
		check(_rect_in_view(menu.btn_hud_pro.get_global_rect(), vp) and _rect_in_view(menu.btn_hud_simple.get_global_rect(), vp), label + ": Simple/Advanced buttons outside viewport")
		# HUD Simple vs Advanced at this size.
		hud.set_hud_mode("simple")
		hud._layout_hud()
		await _frames(2)
		check(hud.simple_cluster.visible and not hud.pro_panel.visible, label + ": Simple HUD visibility wrong")
		check(not hud.pro_period.visible and not hud.pro_ecc.visible and not hud.pro_inc.visible and not hud.pro_node.visible and not hud.pro_heat.visible, label + ": Advanced rows visible in Simple")
		check(hud.lbl_speed_cap.text == "Speed", label + ": HUD Simple speed caption wrong: " + hud.lbl_speed_cap.text)
		var simple_cluster_r: Rect2 = hud.simple_cluster.get_global_rect()
		check(_rect_in_view(simple_cluster_r, vp, 2.0), label + ": Simple HUD cluster outside viewport " + str(simple_cluster_r))
		hud.set_hud_mode("pro")
		hud._layout_hud()
		await _frames(2)
		check(hud.pro_panel.visible and not hud.simple_cluster.visible, label + ": Advanced HUD visibility wrong")
		check(hud.pro_period.visible and hud.pro_ecc.visible and hud.pro_inc.visible and hud.pro_node.visible and hud.pro_heat.visible, label + ": Advanced detail rows hidden in Advanced")
		var pro_r: Rect2 = hud.pro_panel.get_global_rect()
		check(_rect_in_view(pro_r, vp, 2.0), label + ": Advanced HUD panel outside viewport " + str(pro_r))
		hud.set_hud_mode("simple")
		await _frames(1)
	report["settings_ui"] = {"sizes": ["844x390", "1280x720", "1565x720"], "helper": UiDepthScript.SIMPLE_HELP}


func _section_map_and_hud_data() -> void:
	# Load earth_orbit_01 so HUD/map have live orbital data.
	var menu = _main.get_node("UI/Menu")
	var gm = _main.get_node("GameManager")
	var hud = _main.get_node("UI/HUD")
	menu.show_title(true)
	await _frames(2)
	var design = null
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Orbit Runner":
			design = RocketDesignScript.from_dict(preset.to_dict())
			break
	if design == null:
		design = RocketDesignScript.default_design()
	check(gm.select_mission("earth_orbit_01"), "Could not select earth_orbit_01")
	gm.set_rocket_design(design)
	var started: bool = gm.start_mission()
	await _frames(10)
	check(started and gm.is_game_active, "earth_orbit_01 did not start")
	get_root().content_scale_size = Vector2i(844, 390)
	get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_root().size = Vector2i(844, 390)
	await _frames(4)
	hud.set_hud_mode("simple")
	hud._update_telemetry()
	hud._update_recovery_status()
	await _frames(2)
	# Advanced rows hidden in Simple and their labels are ready; safe orbit check.
	check(not hud.pro_period.visible and not hud.pro_ecc.visible and not hud.pro_inc.visible and not hud.pro_node.visible and not hud.pro_heat.visible, "HUD Advanced rows must be hidden in Simple")
	check(hud._btn_telemetry_toggle.text == "HUD: Simple", "HUD toggle label Simple wrong: " + hud._btn_telemetry_toggle.text)
	hud.set_hud_mode("pro")
	hud._update_telemetry()
	await _frames(2)
	for row in [hud.pro_period, hud.pro_ecc, hud.pro_inc, hud.pro_node, hud.pro_heat]:
		check(row.visible, "HUD Advanced row hidden in Advanced: " + str(row.name))
	check(hud.pro_period.text.begins_with("Orbital period"), "Period row label wrong: " + hud.pro_period.text)
	check(hud.pro_ecc.text.begins_with("Eccentricity"), "Eccentricity row label wrong: " + hud.pro_ecc.text)
	check(hud.pro_inc.text.begins_with("Inclination"), "Inclination row label wrong: " + hud.pro_inc.text)
	check(hud.pro_node.text.begins_with("Time to node"), "Time to node row label wrong: " + hud.pro_node.text)
	check(hud.pro_heat.text.begins_with("Heat"), "Heat row label wrong: " + hud.pro_heat.text)
	check(hud._btn_telemetry_toggle.text == "HUD: Advanced", "HUD toggle label Advanced wrong: " + hud._btn_telemetry_toggle.text)
	# Map overlay data card labels in both modes.
	hud.set_hud_mode("simple")
	var opened: bool = hud.toggle_orbit_map()
	await _frames(6)
	check(opened and hud.orbit_map != null and hud.orbit_map.visible, "Orbit map did not open")
	var map = hud.orbit_map
	var r14m = map.r14_map
	check(map.session != null, "Map session missing")
	if map.session != null:
		r14m.sample_session(map.session)
		map._render_cache_sig = []
		var simple_labels: Array = []
		for cell in r14m.data_cells:
			simple_labels.append(str(cell.get("label", "")))
		check(simple_labels.has("Speed around Earth"), "Simple map card missing Speed around Earth: " + str(simple_labels))
		check(simple_labels.has("High point") and simple_labels.has("Low point"), "Simple map card missing High/Low point: " + str(simple_labels))
		check(simple_labels.has("Closest pass"), "Simple map card missing Closest pass: " + str(simple_labels))
		check(not simple_labels.has("Orbital speed") and not simple_labels.has("Apoapsis (Ap)") and not simple_labels.has("Inclination"), "Advanced labels leaked into Simple map card: " + str(simple_labels))
		map._sync_button_labels()
		check(str(map._buttons["Tier"].text) == "SIMPLE", "Map detail button should say SIMPLE in Simple")
		var simple_geom: Dictionary = map._render_geometry(true)
		var simple_txt := _join_strings(simple_geom.strings)
		check(simple_txt.contains("High point") and simple_txt.contains("Low point"), "Simple map geometry missing plain orbit labels")
		check(simple_txt.contains("Speed change left: How much faster or slower the ship can still go."), "Simple map missing Speed change left definition")
		check(simple_txt.contains("Speed change needed") and simple_txt.contains("Next launch window"), "Simple map missing plain node/window labels")
		for adv_only in ["Events:", "Orbital period", "Eccentricity", "Inclination", "Time to node", "Heat "]:
			check(not simple_txt.contains(str(adv_only)), "Advanced-only text leaked into Simple map: " + str(adv_only))
		# Advanced: detail rows and exact terms.
		hud.set_hud_mode("pro")
		await _frames(2)
		if map.session != null:
			r14m.sample_session(map.session)
		var adv_labels: Array = []
		for cell in r14m.data_cells:
			adv_labels.append(str(cell.get("label", "")))
		check(adv_labels.has("Orbital speed"), "Advanced map card missing Orbital speed: " + str(adv_labels))
		check(adv_labels.has("Apoapsis (Ap)") and adv_labels.has("Periapsis (Pe)"), "Advanced map card missing Ap/Pe: " + str(adv_labels))
		check(adv_labels.has("Inclination"), "Advanced map card missing Inclination: " + str(adv_labels))
		check(adv_labels.has("Time to closest approach"), "Advanced map card missing Time to closest approach: " + str(adv_labels))
		map._sync_button_labels()
		check(str(map._buttons["Tier"].text) == "ADVANCED", "Map detail button should say ADVANCED in Advanced")
		var adv_geom: Dictionary = map._render_geometry(true)
		var adv_txt := _join_strings(adv_geom.strings)
		check(adv_txt.contains("Apoapsis (Ap)") and adv_txt.contains("Periapsis (Pe)"), "Advanced map missing Ap/Pe labels")
		for adv_only2 in ["Events:", "Orbital period", "Eccentricity", "Inclination", "Time to node", "Heat ", "Ship dv", "Node dv", "Transfer window"]:
			check(adv_txt.contains(str(adv_only2)), "Advanced map missing detail text: " + str(adv_only2))
		check(adv_geom.strings.size() > simple_geom.strings.size(), "Advanced map must show more lines than Simple")
		report["map_modes"] = {"simple_lines": simple_geom.strings.size(), "advanced_lines": adv_geom.strings.size(), "simple_labels": simple_labels, "advanced_labels": adv_labels}
	hud.set_hud_mode("simple")
	hud.toggle_orbit_map()
	await _frames(2)
	gm.return_to_menu()
	await _frames(4)


func run() -> void:
	await _section_defaults_and_labels()
	_section_protected()
	await _section_settings_ui()
	await _section_map_and_hud_data()
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		_main = null
	await _frames(2)
	_reset_state()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	report["checks_run"] = checks_run
	report["failures"] = failures
	var f := FileAccess.open("res://docs/round14d_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t", true))
		f.close()
	print("ROUND14D_UI_DEPTH_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks_run, str(failures)])
	quit(0 if failures.is_empty() else 1)
