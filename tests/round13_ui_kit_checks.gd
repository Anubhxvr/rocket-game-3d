extends SceneTree
## Round 13 "First Light — Instrument Grade" checks: tokens, 14 kit elements,
## 4 rebuilt hub screens at 844x390 / 1280x720 / 1565x720, tier budgets,
## reduced motion, legacy copy safety and planet atlas.
## Run: Godot --headless --path . --fixed-fps 60 --script tests/round13_ui_kit_checks.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const FlightSnapshotScript = preload("res://scripts/flight_snapshot.gd")
const KitIconScript = preload("res://scripts/ui_kit/kit_icon.gd")
const KitTelemetryScript = preload("res://scripts/ui_kit/kit_telemetry_strip.gd")
const KitRingScript = preload("res://scripts/ui_kit/kit_ring_gauge.gd")
const KitBarScript = preload("res://scripts/ui_kit/kit_bar_gauge.gd")
const KitSparkScript = preload("res://scripts/ui_kit/kit_sparkline.gd")
const KitBadgeScript = preload("res://scripts/ui_kit/kit_planet_badge.gd")
const KitOrbitScript = preload("res://scripts/ui_kit/kit_orbit_diagram.gd")
const KitSectionScript = preload("res://scripts/ui_kit/kit_section_header.gd")
const KitChipScript = preload("res://scripts/ui_kit/kit_state_chip.gd")
const KitRollScript = preload("res://scripts/ui_kit/kit_value_roll.gd")
const KitRimScript = preload("res://scripts/ui_kit/kit_hover_rim.gd")
const KitPanelScript = preload("res://scripts/ui_kit/kit_panel_v2.gd")
const KitDiamondScript = preload("res://scripts/ui_kit/kit_divider_diamond.gd")
const KitPuckScript = preload("res://scripts/ui_kit/kit_stage_puck.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")

const PLAYER_SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
const USER_CFG_FILES := ["save.cfg", "save.cfg.tmp", "save.cfg.prev", "pilot_profile.cfg", "rocket_profile.cfg", "rockets.cfg", "settings.cfg", "settings.cfg.tmp"]
const HEX_RE := "#[0-9a-fA-F]{6}"
const FREE_COMBO := ["titan_cluster", "orbital_1800", "vacuum_9", "long_600", "needle_nose", "delta_fins", "arctic_white"]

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


func _reset() -> void:
	EntitlementsScript.clear_dev_full_game_unlocked()
	_clean_user_files()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)



func _make_snap(mission_id: String, phase: String, time_s: float = 42.0) -> Dictionary:
	var mtype := FlightSnapshotScript.mission_type_for(mission_id)
	var sep := phase in ["staging", "orbit_insertion", "transfer_burn", "coast", "arrival", "docking", "landing"]
	var vehicles: Array = []
	if not sep:
		vehicles.append({"name": "Stack", "role": "stack", "pos": [0.0, 14.5, 0.0], "vel": [0.0, 12.5, 1.0], "quat": [0.0, 0.0, 0.0, 1.0], "ang_vel": [0.0, 0.01, 0.0], "propellant_kg": 91000.0, "propellant_max_kg": 120000.0, "engine_ignited": true, "throttle": 0.8, "target_throttle": 1.0, "docked": false, "tanker": false, "flags": {"has_flown": true}})
	else:
		vehicles.append({"name": "Booster", "role": "booster", "pos": [120.0, 4200.0, -80.0], "vel": [-12.0, 180.0, 4.0], "quat": [0.0, 0.02, 0.0, 0.9998], "ang_vel": [0.01, 0.0, 0.02], "propellant_kg": 24000.0, "propellant_max_kg": 60000.0, "engine_ignited": true, "throttle": 0.4, "target_throttle": 0.5, "docked": phase == "docking", "tanker": phase == "docking", "flags": {"has_flown": true, "legs_deployed": phase == "landing"}})
		vehicles.append({"name": "Starship", "role": "ship", "pos": [122.0, 4210.0, -79.0], "vel": [-11.5, 181.0, 4.2], "quat": [0.0, 0.01, 0.0, 0.9999], "ang_vel": [0.0, 0.0, 0.0], "propellant_kg": 33000.0, "propellant_max_kg": 45000.0, "engine_ignited": true, "throttle": 0.6, "target_throttle": 0.7, "docked": phase == "docking", "tanker": phase == "docking", "flags": {"has_flown": true, "docked": phase == "docking"}})
	var design := {"design_name": "Round 13 Probe", "booster_engine_id": "titan_cluster", "booster_tank_id": "orbital_1800", "ship_engine_id": "vacuum_9", "ship_tank_id": "long_600", "nose_id": "needle_nose", "fins_id": "delta_fins", "livery_id": "arctic_white", "ids": FREE_COMBO.duplicate()}
	var flags := {"staged": sep, "liftoff": phase != "pad", "max_q": sep, "orbit_reached": phase in ["orbit_insertion", "transfer_burn", "coast", "arrival", "docking"], "docking": phase == "docking", "transfer_burn": phase == "transfer_burn", "arrived": phase == "arrival", "landed": phase == "landing", "objectives_done": {"orbit": sep}}
	var orbit_state := {"time": time_s, "phase": "STABLE_ORBIT" if phase in ["orbit_insertion", "coast"] else "", "warp_multiplier": 1.0, "primary_id": "earth", "target_id": str(MissionCatalogScript.get_mission(mission_id).get("planet_id", "earth")), "orbit_reached": bool(flags["orbit_reached"]), "stable_orbit_record": {}}
	return FlightSnapshotScript.sanitize({"mission_id": mission_id, "mission_type": mtype, "design": design, "current_stage": 2 if sep else 1, "vehicles": vehicles, "reference_body": "earth", "orbit_state": orbit_state, "flags": flags, "time_s": time_s, "time_warp": 1.0, "camera": {"mode": 1, "follow": "Ship" if sep else "Stack", "distance": 42.0, "mouse_dragging": false}, "active_phase": phase, "pending_result": {}, "checkpoints": {}})

func _drawn(c) -> int:
	if c == null:
		return 0
	var d = c.get("draw_count")
	if d != null:
		return int(d)
	var r = c.get("redraw_count")
	return int(r) if r != null else 0


func _hex(c: Color) -> String:
	return c.to_html(false).to_lower()


func _rect_in_view(r: Rect2, vp: Vector2) -> bool:
	return r.position.x >= -1.0 and r.position.y >= -1.0 and r.end.x <= vp.x + 1.0 and r.end.y <= vp.y + 1.0


func _overlap(a: Rect2, b: Rect2, margin: float = 1.0) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin


func _no_pairwise_overlap(rects: Array, label: String) -> void:
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			var a: Rect2 = rects[i][1]
			var b: Rect2 = rects[j][1]
			check(not _overlap(a, b), "%s overlap: %s with %s" % [label, str(rects[i][0]), str(rects[j][0])])


func _visible_controls(root: Node, names: Array) -> Array:
	var out: Array = []
	for nm in names:
		var c := root.find_child(str(nm), true, false) as Control
		if c != null and c.is_visible_in_tree() and c.size.x > 1.0 and c.size.y > 1.0:
			out.append([str(nm), c.get_global_rect()])
	return out


func run() -> void:
	_reset()
	await _section_tokens()
	await _section_kit()
	await _section_states_and_motion()
	await _section_screens()
	await _section_draw_proxy()
	await _section_reduced_and_copy()
	await _section_atlas_and_source()
	report["checks_run"] = checks_run
	report["failures"] = failures.size()
	report["failure_list"] = failures
	print("ROUND13_UI_KIT_CHECKS %s checks=%d failures=%s" % ["PASS" if failures.is_empty() else "FAIL", checks_run, str(failures)])
	if failures.is_empty():
		var out := FileAccess.open("res://tests/_logs/round13_ui_kit_checks.json", FileAccess.WRITE)
		if out != null:
			out.store_string(JSON.stringify(report, "  "))
			out.close()
	quit(0 if failures.is_empty() else 1)


func _section_tokens() -> void:
	var expect := {
		"BG_DEEP": "0a0908", "HAIRLINE": "3d3832", "STROKE_STRONG": "5a5148", "IVORY": "f2eadf",
		"SAND": "b9ac9c", "MUTED": "7d7368", "SOLAR": "ffb454", "SOLAR_BRIGHT": "ffd08a",
		"PHOSPHOR": "6fe3a1", "CAUTION": "ffc24b", "ALERT": "ff5a47", "ICE": "7fc8ff", "VIOLET": "9b8cff",
	}
	var tk: Script = load("res://scripts/ui_tokens.gd")
	var consts: Dictionary = tk.get_script_constant_map()
	for key in expect.keys():
		var c: Color = consts.get(key)
		check(_hex(c) == str(expect[key]), "Token %s expected #%s got #%s" % [key, str(expect[key]), _hex(c)])
	check(UITokens.TYPE_DISPLAY == 44 and UITokens.TYPE_H1 == 28 and UITokens.TYPE_H2 == 20 and UITokens.TYPE_VALUE == 17, "Type scale display/h1/h2/value wrong")
	check(UITokens.TYPE_BODY == 15 and UITokens.TYPE_LABEL == 12 and UITokens.TYPE_MICRO == 11, "Type scale body/label/micro wrong")
	check(is_equal_approx(UITokens.TRACKING_DISPLAY, -0.01) and is_equal_approx(UITokens.TRACKING_LABEL, 0.08) and is_equal_approx(UITokens.TRACKING_SUBTITLE, 0.12), "Tracking tokens wrong")
	check(UITokens.GRID == 8.0 and UITokens.ICON_GAP == 4.0 and UITokens.PAD_CHIP_X == 12.0 and UITokens.PAD_PANEL == 16.0 and UITokens.PAD_CARD == 24.0 and UITokens.PAD_SHEET == 32.0 and UITokens.TOUCH_MIN == 88.0, "Spacing/touch tokens wrong")
	check(UITokens.RADIUS_CARD == 14 and UITokens.RADIUS_CHIP == 10 and UITokens.RADIUS_PILL == 999 and UITokens.STROKE == 1.0 and UITokens.STROKE_SELECTED == 2.0, "Radius/stroke tokens wrong")
	check(is_equal_approx(UITokens.SHADOW_REST_ALPHA, 0.30) and is_equal_approx(UITokens.SHADOW_HOVER_ALPHA, 0.35) and is_equal_approx(UITokens.SHADOW_SHEET_ALPHA, 0.50), "Shadow alpha tokens wrong")
	check(UITokens.T_MICRO == 100 and UITokens.T_SHORT == 180 and UITokens.T_MED == 280 and UITokens.T_LONG == 450 and UITokens.T_GAUGE == 320 and UITokens.T_ROLL == 260 and UITokens.T_SWEEP == 1600, "Motion tokens wrong")
	check(UITokens.T_REDUCED_MIN == 90 and UITokens.T_REDUCED_MAX == 100 and UITokens.ROLL_REDUCED_MS == 95, "Reduced motion tokens wrong")
	check(UITokens.TIER_BUDGETS[0]["backdrop_draw_calls"] == 5 and int(UITokens.TIER_BUDGETS[0]["backdrop_ms"] * 10.0) == 6 and UITokens.TIER_BUDGETS[0]["ui_draw_calls"] == 40 and UITokens.TIER_BUDGETS[0]["ui_verts"] == 3500, "Low tier budget wrong: " + str(UITokens.TIER_BUDGETS[0]))
	check(UITokens.TIER_BUDGETS[1]["backdrop_draw_calls"] == 8 and int(UITokens.TIER_BUDGETS[1]["backdrop_ms"] * 10.0) == 10 and UITokens.TIER_BUDGETS[1]["ui_draw_calls"] == 55 and UITokens.TIER_BUDGETS[1]["ui_verts"] == 6000, "Balanced tier budget wrong")
	check(UITokens.TIER_BUDGETS[2]["backdrop_draw_calls"] == 12 and int(UITokens.TIER_BUDGETS[2]["backdrop_ms"] * 10.0) == 15 and UITokens.TIER_BUDGETS[2]["ui_draw_calls"] == 70 and UITokens.TIER_BUDGETS[2]["ui_verts"] == 9000, "High tier budget wrong")
	var hi := UITokens.tier_flags(QualityTier.Tier.HIGH)
	check(bool(hi.get("hover_rim", false)) and bool(hi.get("grain", false)) and bool(hi.get("sweep", false)) and bool(hi.get("sparkline", false)) and not bool(hi.get("flat_panels", true)), "High tier flags wrong")
	var bal := UITokens.tier_flags(QualityTier.Tier.BALANCED)
	check(not bool(bal.get("hover_rim", true)) and not bool(bal.get("grain", true)) and not bool(bal.get("sweep", true)) and bool(bal.get("sparkline", false)) and bool(bal.get("gradient", false)), "Balanced tier flags wrong")
	var low := UITokens.tier_flags(QualityTier.Tier.LOW)
	check(not bool(low.get("sparkline", true)) and not bool(low.get("diagram_anim", true)) and bool(low.get("flat_panels", false)) and bool(low.get("pips_static", false)) and not bool(low.get("value_roll", true)), "Low tier flags wrong")
	report["tokens"] = {"colours": expect.size(), "type_roles": 7, "motion_tokens": 11}


func _section_kit() -> void:
	# Planet atlas: 9 cells of 128 px.
	check(FileAccess.file_exists("res://assets/ui/planets.png"), "Planet atlas missing")
	var atlas := load("res://assets/ui/planets.png") as Texture2D
	check(atlas != null and atlas.get_width() == 9 * 128 and atlas.get_height() == 128, "Planet atlas must be 1152x128: " + (str(atlas.get_size()) if atlas != null else "null"))
	# Kit icon glyph count.
	check(KitIconScript.GLYPHS.size() >= 28, "Kit icon needs ~28 glyphs, has %d" % KitIconScript.GLYPHS.size())
	# Instantiate and draw every kit element at the three player sizes.
	var holder := Control.new()
	holder.name = "R13KitHolder"
	holder.size = Vector2(844, 390)
	get_root().add_child(holder)
	var instances: Array = []
	var icon := KitIconScript.new("rocket", UITokens.IVORY, 24.0, 2.0)
	instances.append(["KitIcon", icon])
	var strip := KitTelemetryScript.new([{"label": "Rank", "value": "Pilot"}, {"label": "XP", "value": "1,250", "unit": "xp"}, {"label": "Ladder", "value": "4/15"}], false)
	instances.append(["KitTelemetryStrip", strip])
	var ring := KitRingScript.new(72.0, UITokens.VIOLET)
	instances.append(["KitRingGauge", ring])
	var bar := KitBarScript.new(0.5, UITokens.SOLAR, "")
	instances.append(["KitBarGauge", bar])
	var spark := KitSparkScript.new()
	spark.set_samples([0.0, 1.0, 3.0, 5.0, 7.5, 9.0, 12.0, 12.0])
	instances.append(["KitSparkline", spark])
	var badge := KitBadgeScript.new("earth", 40.0, false)
	instances.append(["KitPlanetBadge", badge])
	var orbit := KitOrbitScript.new()
	instances.append(["KitOrbitDiagram", orbit])
	var sec := KitSectionScript.new("Campaign progress", "4 / 15")
	instances.append(["KitSectionHeader", sec])
	var chip := KitChipScript.new("done", "")
	instances.append(["KitStateChip", chip])
	var roll := KitRollScript.new(0.0, "+", " XP")
	instances.append(["KitValueRoll", roll])
	var rim_btn := Button.new()
	rim_btn.size = Vector2(200, 88)
	var rim := KitRimScript.new()
	rim_btn.add_child(rim)
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.bind(rim_btn)
	holder.add_child(rim_btn)
	instances.append(["KitHoverRim", rim])
	var pv2 := KitPanelScript.new("next", true, "rest")
	pv2.size = Vector2(240, 96)
	instances.append(["KitPanelV2", pv2])
	var diamond := KitDiamondScript.new()
	diamond.size = Vector2(200, 12)
	instances.append(["KitDividerDiamond", diamond])
	var puck := KitPuckScript.new(2, true, false)
	instances.append(["KitStagePuck", puck])
	var y := 0.0
	for it in instances:
		var c := it[1] as Control
		if c == rim:
			continue
		holder.add_child(c)
		c.position = Vector2(10.0, y)
		if c.size.x <= 1.0 or c.size.y <= 1.0:
			c.size = Vector2(200.0, maxf(40.0, c.custom_minimum_size.y))
		y += maxf(36.0, c.size.y + 6.0)
	await _frames(2)
	# Trigger draws at each player size.
	for sz in PLAYER_SIZES:
		holder.size = sz
		for it in instances:
			var c2 := it[1] as Control
			if c2 == rim:
				continue
			c2.queue_redraw()
		await _frames(2)
		for it in instances:
			if (it[1] as Control) == rim:
				continue
			var c3 := it[1] as Control
			check(_drawn(c3) >= 1, "%s did not draw at %s" % [str(it[0]), str(sz)])
		# Sizes: icon 24, ring 72, badge 40, puck 32, chip 24 high.
		check(is_equal_approx(icon.pixel_size, 24.0), "KitIcon must be 24 px")
		check(is_equal_approx(ring.gauge_size, 72.0), "KitRingGauge size must be 72")
		check(is_equal_approx(badge.badge_size, 40.0), "KitPlanetBadge size wrong")
		check(is_equal_approx(puck.tap_size(), 32.0), "KitStagePuck desktop size must be 32")
	# Every glyph draws through draw_calls_for.
	for g in KitIconScript.GLYPHS:
		check(KitIconScript.draw_calls_for(str(g)) >= 2, "Glyph has no draw recipe: " + str(g))
	# Badge ids map to 9 atlas cells.
	var seen := {}
	for pid in ["earth", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]:
		var idx_b := int(KitBadgeScript.world_index(pid))
		check(idx_b >= 0 and idx_b < 9 and not seen.has(idx_b), "Planet badge index wrong for " + pid + ": " + str(idx_b))
		seen[idx_b] = true
	# HoverRim: High shows, Balanced/Low hides; hover draw.
	rim.set_tier(QualityTier.Tier.HIGH)
	rim.set_hovered(true)
	check(rim.enabled and rim.is_active(), "HoverRim must be active on hover on High")
	rim.queue_redraw()
	await _frames(2)
	check(rim.draw_count >= 1 and rim.estimated_draw_calls() == 6, "HoverRim must draw on High")
	rim.set_tier(QualityTier.Tier.BALANCED)
	check(not rim.enabled and not rim.is_active(), "HoverRim must be off on Balanced")
	rim.set_tier(QualityTier.Tier.LOW)
	check(not rim.enabled and not rim.is_active(), "HoverRim must be off on Low")
	# PanelV2 tier behaviour: grain only High.
	pv2.set_tier(QualityTier.Tier.HIGH)
	check(pv2._flags().has("grain") and bool(pv2._flags().get("grain", false)), "PanelV2 grain flag missing on High")
	pv2.set_tier(QualityTier.Tier.BALANCED)
	check(not bool(pv2._flags().get("grain", true)), "PanelV2 grain must be off on Balanced")
	# DividerDiamond Low draws hairline only (1 call), High 3.
	diamond.set_tier(QualityTier.Tier.LOW)
	check(diamond.estimated_draw_calls() == 1, "DividerDiamond Low must be a plain hairline")
	diamond.set_tier(QualityTier.Tier.HIGH)
	check(diamond.estimated_draw_calls() == 3, "DividerDiamond High must draw 3 calls")
	# Sparkline throttles updates (33 ms minimum interval).
	spark.set_samples([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	check(spark.update_count >= 1, "Sparkline did not accept samples")
	# ValueRoll + RingGauge + BarGauge animate on High, snap on Low.
	QualityTier.current_tier = QualityTier.Tier.HIGH
	roll.set_value(120.0)
	check(roll.is_rolling() and roll.roll_duration_ms == UITokens.T_ROLL, "ValueRoll must roll on High: %d" % roll.roll_duration_ms)
	# Reduced motion: crossfade 90-100 ms.
	MotionScript.set_reduced(true)
	SettingsStoreScript.set_value("reduce_motion", true)
	var roll2 := KitRollScript.new(0.0, "+", " XP")
	holder.add_child(roll2)
	await _frames(1)
	roll2.set_value(90.0)
	check(roll2.roll_mode == "crossfade" and roll2.roll_duration_ms >= 90 and roll2.roll_duration_ms <= 100, "Reduced ValueRoll must be a 90-100 ms crossfade: mode=%s ms=%d" % [roll2.roll_mode, roll2.roll_duration_ms])
	check(UITokens.motion_ms(UITokens.T_LONG) == 0, "Reduced motion must zero movement tokens")
	check(UITokens.roll_ms() >= 90 and UITokens.roll_ms() <= 100, "Reduced roll_ms must be 90-100")
	MotionScript.set_reduced(false)
	SettingsStoreScript.set_value("reduce_motion", false)
	holder.queue_free()
	await _frames(2)
	report["kit"] = {"elements": instances.size(), "glyphs": KitIconScript.GLYPHS.size(), "sizes": ["844x390", "1280x720", "1565x720"]}


func _section_states_and_motion() -> void:
	var maps := {"done": "PHOSPHOR", "next": "SOLAR", "locked": "MUTED", "can_unlock": "VIOLET", "warning": "CAUTION", "fail": "ALERT", "open": "ICE"}
	for st in maps.keys():
		var accent := UITokens.state_accent(str(st))
		var tk2: Script = load("res://scripts/ui_tokens.gd")
		var want: Color = (tk2.get_script_constant_map() as Dictionary).get(str(maps[st]))
		check(accent.is_equal_approx(want), "StateChip accent map wrong for %s" % str(st))
		check(KitChipScript.new(str(st), "").text_value == str(UITokens.STATE_DEFAULT_LABELS[str(st)]), "StateChip default label wrong for %s" % str(st))
	for st2 in ["done", "next", "locked", "can_unlock", "warning", "fail"]:
		var pv := KitPanelScript.new(str(st2), true, "rest")
		check(pv.accent_color().is_equal_approx(UITokens.PANEL_ACCENT_STATES[str(st2)]), "PanelV2 accent wrong for " + str(st2))
		check(pv.border_width() >= 1, "PanelV2 border width missing for " + str(st2))
	check(UITokens.step_state_to_accent("done") == "done" and UITokens.step_state_to_accent("next") == "next" and UITokens.step_state_to_accent("locked") == "locked" and UITokens.step_state_to_accent("full_game_locked") == "locked" and UITokens.step_state_to_accent("open") == "open", "Step-to-chip state map wrong")


func _section_screens() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await _frames(3)
	var menu = main.get_node("UI/Menu")
	check(menu != null and menu._r13 != null, "MenuController did not build Round 13 UI")
	if menu == null or menu._r13 == null:
		return
	check(menu.get_node_or_null("UIBackdrop") != null, "Round 11 backdrop must stay")
	var old_scale: Vector2i = get_root().content_scale_size
	var old_aspect: int = int(get_root().content_scale_aspect)
	var screen_reports: Dictionary = {}
	# --- Title screen checks once on desktop high.
	menu._set_tier(QualityTier.Tier.HIGH)
	menu.show_title(true)
	await _frames(2)
	check(menu.btn_launch.text == "CONTINUE", "Legacy Continue text changed")
	check((menu.get_node("TitleScreen/Panel/VBox/Title") as Control).visible == false and (menu.get_node("TitleScreen/Panel/VBox/Subtitle") as Control).visible == false, "Legacy title labels must be hidden behind lockup")
	check(menu.mission_cards != null and not menu.mission_cards.visible, "Legacy title mission cards must stay hidden")
	var lockup = menu.get_node_or_null("TitleScreen/Panel/VBox/R13TitleLockup")
	check(lockup != null and lockup.visible and lockup.draw_count >= 1, "Title lockup missing or not drawn")
	var strip = menu.find_child("R13TitleTelemetry", true, false)
	check(strip != null and strip.cells.size() == 4, "Title telemetry strip must have 4 cells")
	check((strip as Control).get_node_or_null("R13TitleXPBar") != null, "Title XP bar missing")
	check(menu.find_child("R13TitleStatus", true, false) != null, "Title status line missing")
	check(menu.find_child("BtnTechTreeTitle", true, false) != null and menu.find_child("BtnFreeFlightTitle", true, false) != null and menu.find_child("BtnSettingsTitle", true, false) != null, "Title secondary row 2 buttons missing")
	var prim_lum: float = (menu.btn_launch.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.get_luminance()
	var sec_lum: float = (menu.btn_new.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.get_luminance()
	check(prim_lum > sec_lum + 0.15, "Continue card must be the single bright SOLAR primary: %.2f vs %.2f" % [prim_lum, sec_lum])
	check(bool(menu.btn_launch.get_meta("primary", false)), "Continue must carry primary meta")
	# Tier flags applied to titles: HoverRims only on High.
	var rim_on_high: int = 0
	for rim in menu._r13._hover_rims:
		if is_instance_valid(rim) and rim.visible and rim.enabled:
			rim_on_high += 1
	check(rim_on_high > 0, "High tier must enable HoverRim")
	menu._set_tier(QualityTier.Tier.LOW)
	var rim_low: int = 0
	for rim2 in menu._r13._hover_rims:
		if is_instance_valid(rim2) and rim2.visible and rim2.enabled:
			rim_low += 1
	check(rim_low == 0, "Low tier must have 0 HoverRim active, got %d" % rim_low)
	check(not bool(UITokens.tier_flags(QualityTier.Tier.LOW).get("sparkline", true)) and not bool(UITokens.tier_flags(QualityTier.Tier.LOW).get("grain", true)), "Low tier must drop sparkline/grain")
	menu._set_tier(QualityTier.Tier.HIGH)
	# Campaign fixture: step 1 done so Next is step 2 and trial steps 4..15 locked.
	SaveStoreScript.dev_unlock_all_nodes()
	ProgressionScript.complete_ladder_step("earth_coastal_01", {"elapsed": 95.5, "best_result": "Best: 1.25 m"})
	# Synthetic flight slot to check Resume card.
	var snap := _make_snap("I04", "coast", 65.0)
	check(not snap.is_empty() and SaveStoreScript.save_flight_slot({"header": FlightSnapshotScript.header(snap), "snapshot": snap, "checkpoints": {}}), "Could not save synthetic flight slot")
	for sz in PLAYER_SIZES:
		var compact_now: bool = sz.x <= 900.0 or sz.y <= 480.0
		get_root().content_scale_size = Vector2i(int(sz.x), int(sz.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(sz.x), int(sz.y))
		await _frames(3)
		var vp_now: Vector2 = Vector2(get_root().size)
		var key := "%dx%d" % [int(sz.x), int(sz.y)]
		# ---------------- TITLE
		menu.show_title(true)
		menu._close_mission_control_to_title()
		menu._refresh_resume_cards()
		menu._layout_responsive()
		await _frames(2)
		check(menu._resume_btn_title.visible and menu._resume_btn_title.text.begins_with("Resume: M04"), "Title resume card text/visibility wrong at " + key)
		check(not menu.btn_launch.visible, "Continue card must hide while resume card is visible at " + key)
		var rb_rect: Rect2 = menu._resume_btn_title.get_global_rect()
		check(rb_rect.size.y >= 87.5 and _rect_in_view(rb_rect, vp_now), "Title resume card must be >=88 and in view at %s: %s" % [key, str(rb_rect)])
		check(menu._r13.title.get("continue_art") != null and menu._r13.title["continue_art"].step_label != "", "Continue art has no next step label")
		var title_rects: Array = _visible_controls(menu.get_node("TitleScreen/Panel"), ["BtnResumeFlightTitle", "BtnNew", "BtnCampaign", "BtnMissionControl", "BtnRocketBuilder", "BtnControls", "BtnTechTreeTitle", "BtnFreeFlightTitle", "BtnSettingsTitle"])
		for tr in title_rects:
			var tc: Control = menu.get_node("TitleScreen/Panel").find_child(str(tr[0]), true, false) as Control
			check(float(tr[1].size.y) >= 87.5, "Title button %s below 88 at %s: %s" % [str(tr[0]), key, str(tr[1])])
			check(tc.visible, "Title button hidden unexpectedly: " + str(tr[0]))
		_no_pairwise_overlap(title_rects, "Title %s" % key)
		# Without resume card: Continue primary card visible.
		SaveStoreScript.clear_flight_slot()
		menu._refresh_resume_cards()
		menu._layout_responsive()
		await _frames(2)
		check(menu.btn_launch.visible and not menu._resume_btn_title.visible, "Continue card must show without a flight slot at " + key)
		var lb: Rect2 = menu.btn_launch.get_global_rect()
		check(lb.size.y >= 87.5 and _rect_in_view(lb, vp_now), "Continue card layout wrong at %s: %s" % [key, str(lb)])
		check((menu._r13.title.get("continue_art") as Control).draw_count >= 1, "Continue card art not drawn at " + key)
		# ---------------- MISSION CONTROL
		menu._open_mission_control()
		menu._layout_responsive()
		await _frames(3)
		var mc_node: Control = menu._mission_control
		check(mc_node.visible, "Mission Control did not open at " + key)
		var mc_ring = mc_node.find_child("R13MCXPRing", true, false)
		check(mc_ring != null and mc_ring.visible and mc_ring.gauge_size == 72.0 and int(mc_ring.redraw_count) >= 1, "MC XP RingGauge missing at " + key)
		check(mc_node.find_child("R13MCVersion", true, false) != null, "MC version chip missing")
		check(mc_node.find_child("LblR13HeroStep", true, false) != null and mc_node.find_child("LblR13HeroLearn", true, false) != null, "MC hero kit labels missing")
		check(mc_node.find_child("R13HeroBadge", true, false) != null and (mc_node.find_child("R13HeroBadge", true, false) as Control).visible, "MC hero PlanetBadge missing")
		var hero_strip = mc_node.find_child("R13HeroStrip", true, false)
		check(hero_strip != null and hero_strip.cells.size() == 3, "MC hero telemetry strip must have 3 cells")
		check(mc_node.find_child("R13HeroDiagram", true, false) != null, "MC hero OrbitDiagram missing")
		check(mc_node.find_child("R13HeroPanelV2", true, false) != null, "MC hero PanelV2 missing")
		check(mc_node.find_child("R13MCSection", true, false) != null and mc_node.find_child("R13MCPips", true, false) != null, "MC Campaign progress header/pips missing")
		var pips = mc_node.find_child("R13MCPips", true, false)
		check(pips != null and pips.states.size() == 15, "MC progress pips must contain 15 steps")
		var hub_names := ["BtnCampaignMC", "BtnTechTreeMC", "BtnInterplanetary", "BtnFreeFlightMC"]
		for hn in hub_names:
			var hb := mc_node.find_child(str(hn), true, false) as Button
			check(hb != null and hb.is_visible_in_tree() and hb.custom_minimum_size.y >= 87.5, "MC hub card %s missing/small at %s" % [str(hn), key])
			check(hb != null and hb.find_child("R13HubArt", true, false) != null, "MC hub card art missing: " + str(hn))
		var hub_grid := mc_node.find_child("R13HubGrid", true, false) as GridContainer
		check(hub_grid != null and hub_grid.columns == (2 if compact_now else 4), "MC hub grid columns wrong at " + key)
		var badges_ok := 0
		for pid in menu._planet_buttons.keys():
			var pbtn: Button = menu._planet_buttons[pid]
			if pbtn != null and pbtn.is_visible_in_tree():
				check(pbtn.custom_minimum_size.x >= 87.5 and pbtn.custom_minimum_size.y >= 87.5, "World strip button %s below 88 at %s: %s" % [str(pid), key, str(pbtn.custom_minimum_size)])
				if pbtn.find_child("R13WorldBadge", true, false) != null:
					badges_ok += 1
		check(badges_ok == 9, "World strip must show 9 PlanetBadges at %s (got %d)" % [key, badges_ok])
		var world_scroll := mc_node.find_child("WorldStripScroll", true, false)
		check(world_scroll != null, "World strip scroll container missing")
		for act_nm in ["BtnBuildRocket", "BtnLaunchSelected", "BtnBriefMC"]:
			var ab := mc_node.find_child(str(act_nm), true, false) as Button
			check(ab != null and ab.is_visible_in_tree() and ab.custom_minimum_size.y >= 87.5, "MC action %s missing/small at %s" % [str(act_nm), key])
			check(ab != null and str(ab.text) != "", "MC action %s lost its label" % str(act_nm))
		check(not (mc_node.find_child("RocketPanel", true, false) as Control).visible, "Legacy RocketPanel must be hidden visually")
		check(str((mc_node.find_child("LblActiveTarget", true, false) as Label).text) != "", "Legacy LblActiveTarget text must stay populated")
		var mc_rects: Array = _visible_controls(mc_node, ["BtnCampaignMC", "BtnTechTreeMC", "BtnInterplanetary", "BtnFreeFlightMC", "BtnLaunchSelected", "BtnBuildRocket", "BtnBriefMC", "BtnMissionControlBack", "BtnMissionControlHelp"])
		_no_pairwise_overlap(mc_rects, "Mission Control %s" % key)
		# Resume card in MC.
		check(SaveStoreScript.save_flight_slot({"header": FlightSnapshotScript.header(snap), "snapshot": snap, "checkpoints": {}}), "Could not re-save synthetic slot")
		menu._refresh_resume_cards()
		menu._layout_responsive()
		await _frames(2)
		var mcr: Rect2 = menu._resume_btn_mc.get_global_rect()
		check(menu._resume_btn_mc.visible and mcr.size.y >= 87.5 and mcr.position.x >= -1.0 and mcr.position.y >= -1.0, "MC resume card wrong at %s: %s" % [key, str(mcr)])
		# ---------------- CAMPAIGN
		menu._open_campaign()
		await _frames(3)
		var cv: Control = menu._campaign_view
		check(cv.visible, "Campaign did not open at " + key)
		check(cv.find_child("R13CampaignProgress", true, false) != null and (cv.find_child("R13CampaignProgress", true, false) as Control).visible, "Campaign progress header missing at " + key)
		check(cv.find_child("LblCampaignHint", true, false) != null and not (cv.find_child("LblCampaignHint", true, false) as Control).visible, "Instructional campaign hint must be hidden outside Help")
		var cards := cv.find_children("CampaignStep_*", "Button", true, false)
		check(cards.size() == 15, "Campaign must build 15 step cards, got %d" % cards.size())
		var groups := cv.find_children("CampaignWorldGroup_*", "Label", true, false)
		check(groups.size() >= 9, "Campaign group labels wrong: %d" % groups.size())
		check(cv.find_child("CampaignWorldGroup_0", true, false) != null and str((cv.find_child("CampaignWorldGroup_0", true, false) as Label).text) == "Earth · steps 1-2", "Legacy Earth group heading changed")
		var art_drawn := 0
		var lock_help := 0
		var planned_sweep_cards := 0
		for ch in cards:
			var btn := ch as Button
			var art = btn.find_child("R13CampaignArt", true, false)
			check(art != null and btn.custom_minimum_size.y >= 87.5, "Campaign card %s missing art or height" % str(btn.name))
			if art != null and int(art.draw_count) >= 1:
				art_drawn += 1
			if art != null and str(art.view.get("state", "")) == ProgressionScript.STEP_NEXT:
				planned_sweep_cards += 1
			if str(btn.get_meta("state", "")) == ProgressionScript.STEP_FULL_GAME_LOCKED:
				lock_help += 1
				var ib := btn.get_parent().find_child("BtnCampaignLockHelp_%d" % int(btn.get_meta("step", 0)), true, false) as Button
				check(ib != null and ib.custom_minimum_size.y >= 87.5, "Trial lock card lacks 88 px info button: " + str(btn.name))
				check(str(btn.text).contains("Step "), "Legacy campaign card text must stay intact")
			if str(btn.get_meta("state", "")) == ProgressionScript.STEP_DONE:
				check(str(btn.text).contains("Best:"), "Legacy done card text missing best line")
		check(art_drawn >= 15, "Campaign cards not drawing: %d/15 at %s" % [art_drawn, key])
		check(lock_help == 12, "Trial lock info buttons expected 12, got %d" % lock_help)
		check(planned_sweep_cards == 1, "Expected exactly one Next card, got %d" % planned_sweep_cards)
		var chips_badges := 0
		for grp in groups:
			if grp.get_parent().find_child("R13WorldBadge", true, false) != null:
				chips_badges += 1
		check(chips_badges == groups.size(), "Every campaign world group needs a 24 px PlanetBadge")
		# Step index: toggle open, contains 15 rows, never unlocks, Esc closes it first.
		var idx_btn := cv.find_child("BtnStepIndex", true, false) as Button
		check(idx_btn != null and idx_btn.custom_minimum_size.y >= 87.5 and idx_btn.text == "STEP INDEX", "Step index button missing/small")
		idx_btn.pressed.emit()
		await _frames(2)
		var idx_panel := cv.find_child("StepIndexPanel", true, false) as Control
		check(idx_panel != null and idx_panel.visible, "Step index panel did not open")
		check(cv.find_children("StepIndexRow_*", "Label", true, false).size() == 15, "Step index must list 15 steps")
		check(int(ProgressionScript.campaign_summary().get("completed", 0)) == 1, "Step index must not unlock/complete anything")
		var esc1: bool = menu.handle_escape()
		await _frames(2)
		check(esc1 and not idx_panel.visible and cv.visible, "Esc must close StepIndex before Campaign")
		var esc2: bool = menu.handle_escape()
		await _frames(2)
		check(esc2 and not cv.visible, "Second Esc must close Campaign")
		# ---------------- RESULTS (orbit success + failure debrief)
		menu.set_result_context({
			"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth",
			"flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "booster_state": "SAFE_TOUCHDOWN",
			"orbit_altitude_km": 120.0, "xp_gained": 250, "xp_after": 1450, "rank": "Pilot",
			"record": {"completed": true, "best_booster_error": 0.8, "best_ship_error": 1.1},
		})
		menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
		await _frames(40)
		check(menu.get_node("ResultsScreen").visible, "Results did not open at " + key)
		var banner := menu.find_child("R13VerdictBanner", true, false)
		check(banner != null and str(banner.verdict) == "ORBIT REACHED", "Results verdict banner must say ORBIT REACHED, got " + (str(banner.verdict) if banner != null else "missing"))
		check(menu.find_child("R13VerdictPanelV2", true, false) != null, "Verdict banner needs PanelV2")
		var head = menu.find_child("R13Headline", true, false)
		check(head != null and str(head.caption) != "" and str(head.value_text) != "--", "Results headline stat missing")
		var tele = menu.find_child("R13Telemetry", true, false)
		check(tele != null and tele.strip.cells.size() == 4, "Results telemetry must show 4 cells")
		check(tele != null and tele.bars.size() == 4, "Results telemetry must have 4 BarGauges")
		var spd := menu.find_child("R13SparkSpeed", true, false) as Control
		check(spd != null and spd.visible == (int(QualityTier.current_tier) == QualityTier.Tier.HIGH), "Speed sparkline must be High only")
		check((menu.find_child("R13XpRow", true, false) as Control).get_node_or_null("R13XpRoll") != null and (menu.find_child("R13XpRow", true, false) as Control).get_node_or_null("R13XpBar") != null, "XP row needs ValueRoll + BarGauge")
		check(menu.find_child("R13Medals", true, false) != null, "Mastery medals row missing")
		check(menu.find_child("BtnResultBrief", true, false) != null, "BRIEF button missing on Results")
		var share_btn := menu.find_child("BtnResultShare", true, false) as Button
		check(share_btn != null and share_btn.disabled and share_btn.text.contains("soon"), "SHARE button must be present and disabled with soon label")
		check(str((menu.get_node("ResultsScreen/Panel/VBox/LblResultTitle") as Label).text) == "MISSION SUCCESS", "Legacy results title text changed")
		check(str(menu.btn_next_step.text) != "", "Results next button lost label: " + str(menu.btn_next_step.text))
		var res_btns: Array = [menu.btn_next_step, menu.btn_restart_results, menu.get_node_or_null("ResultsScreen/Panel/VBox/ResultNav/BtnResultBrief"), menu.get_node_or_null("ResultsScreen/Panel/VBox/ResultNav/BtnResultShare")]
		for rb2 in res_btns:
			check(rb2 != null and (rb2 as Control).is_visible_in_tree() and (rb2 as Control).size.y >= 87.5, "Results button %s below 88 at %s: %s" % [str((rb2 as Control).name) if rb2 != null else "null", key, str((rb2 as Control).size) if rb2 != null else "missing"])
		check((menu.find_child("R13SparkAltitude", true, false) as Control).visible == bool(UITokens.tier_flags(QualityTier.Tier.HIGH).get("sparkline", false)), "Altitude sparkline visible state wrong")
		menu.get_node("ResultsScreen").visible = false
		# Failure + round 12 debrief fields.
		var fake_debrief := {"cause_id": "impact_speed", "title": "Hard landing", "sentence": "The vehicle touched down faster than its landing limit.", "numbers": ["Speed at impact 42 m/s", "Landing limit 8 m/s"], "hint": "Tap THR + earlier on descent and keep vertical speed under the landing limit.", "phase": "landing", "retry_phase": "landing", "count": 1, "offer": {}}
		menu.set_result_context({"mission_id": "earth_coastal_01", "mission_name": "Coastal Flight / 01", "planet_name": "Earth", "xp_gained": 0, "xp_after": 0, "rank": "Cadet", "record": {"completed": false}, "failure_debrief": fake_debrief, "failure_phase": "landing", "retry_phase": "landing", "failure_reason": "Booster CRASH", "booster_error": 12.5, "ship_error": 0.8, "booster_vert_speed": -18.0, "ship_vert_speed": -1.2})
		menu.show_results(false, 80.0, 0.0, 0.0, false, true)
		await _frames(40)
		check(menu.find_child("R13VerdictBanner", true, false).verdict == "MISSION FAILED", "Failure verdict must say MISSION FAILED")
		check(menu._lbl_debrief_numbers.visible and menu._lbl_debrief_numbers.text.contains("Speed at impact") and menu._lbl_debrief_hint.visible, "Round 12 debrief numbers/hint must stay visible")
		check(menu.lbl_result_cause.text.contains("Hard landing"), "Round 12 cause line must stay populated")
		check(menu.btn_next_step.text == "Retry from landing" and menu.btn_restart_results.text == "Retry from launch", "Round 12 results button texts changed")
		var tele_fail = menu.find_child("R13Telemetry", true, false)
		check(tele_fail != null and str(tele_fail.strip.cells[2]["state"]) == "fail" and str(tele_fail.strip.cells[2]["value"]) == "42.0", "Failure telemetry must flag 42 m/s landing speed: " + str(tele_fail.strip.cells if tele_fail != null else []))
		menu.get_node("ResultsScreen").visible = false
		menu.show_title(true)
		await _frames(1)
		screen_reports[key] = {"title_buttons": title_rects.size(), "campaign_cards": cards.size(), "compact": compact_now}
	SaveStoreScript.clear_flight_slot()
	get_root().content_scale_size = old_scale
	get_root().content_scale_aspect = old_aspect
	get_root().size = Vector2i(old_scale.x, old_scale.y)
	await _frames(2)
	report["screens"] = screen_reports
	main.queue_free()
	await _frames(2)


func _section_draw_proxy() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await _frames(3)
	var menu = main.get_node("UI/Menu")
	if menu == null or menu._r13 == null:
		return
	var old_scale: Vector2i = get_root().content_scale_size
	var old_aspect: int = int(get_root().content_scale_aspect)
	get_root().content_scale_size = Vector2i(1280, 720)
	get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_root().size = Vector2i(1280, 720)
	await _frames(2)
	var out: Dictionary = {}
	for tier_v in [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH]:
		menu._set_tier(tier_v)
		await _frames(2)
		var bd = menu.get_ui_backdrop()
		var budget: Dictionary = UITokens.TIER_BUDGETS[int(tier_v)]
		var tname: String = QualityTier.tier_label(int(tier_v)).to_lower()
		out[tname] = {}
		menu.show_title(true)
		await _frames(2)
		var p_title: Dictionary = menu._r13.draw_proxy(menu.get_node("TitleScreen"), bd)
		out[tname]["title"] = p_title
		menu._open_mission_control()
		await _frames(3)
		out[tname]["mission_control"] = menu._r13.draw_proxy(menu._mission_control, bd)
		menu._open_campaign()
		await _frames(3)
		out[tname]["campaign"] = menu._r13.draw_proxy(menu._campaign_view, bd)
		menu.handle_escape()
		await _frames(2)
		menu._close_mission_control_to_title()
		await _frames(1)
		menu.set_result_context({"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true}})
		menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
		await _frames(40)
		out[tname]["results"] = menu._r13.draw_proxy(menu.get_node("ResultsScreen"), bd)
		menu.get_node("ResultsScreen").visible = false
		for scr in ["title", "mission_control", "campaign", "results"]:
			var pr: Dictionary = out[tname][scr]
			var ui_calls: int = int(pr["draw_calls"]) - int(pr["backdrop_draw_calls"])
			check(int(pr["backdrop_draw_calls"]) <= int(budget["backdrop_draw_calls"]), "%s %s backdrop dc %d > %d" % [tname, scr, int(pr["backdrop_draw_calls"]), int(budget["backdrop_draw_calls"])])
			check(ui_calls <= int(budget["ui_draw_calls"]), "%s %s UI proxy dc %d > %d" % [tname, scr, ui_calls, int(budget["ui_draw_calls"])])
			check(int(pr["verts"]) <= int(budget["ui_verts"]) + int(pr["backdrop_draw_calls"]) * 80, "%s %s proxy verts %d > %d" % [tname, scr, int(pr["verts"]), int(budget["ui_verts"])])
		menu.show_title(true)
		await _frames(1)
	report["draw_proxy"] = out
	get_root().content_scale_size = old_scale
	get_root().content_scale_aspect = old_aspect
	get_root().size = Vector2i(old_scale.x, old_scale.y)
	await _frames(2)
	main.queue_free()
	await _frames(2)


func _section_atlas_and_source() -> void:
	# No raw hex colour literals outside ui_tokens.gd.
	var re := RegEx.new()
	re.compile(HEX_RE)
	var files := ["scripts/round13_ui.gd"]
	for f in DirAccess.get_files_at("res://scripts/ui_kit"):
		if str(f).ends_with(".gd"):
			files.append("scripts/ui_kit/" + str(f))
	var scanned := 0
	for path in files:
		var txt := FileAccess.get_file_as_string("res://" + str(path))
		check(txt != "", "Could not read " + str(path))
		var m := re.search(txt)
		check(m == null, "Hex colour literal in %s: %s" % [str(path), m.get_string() if m != null else ""])
		scanned += 1
	check(scanned >= 15, "Expected 15 kit/UI files scanned, got %d" % scanned)
	# 14 kit elements exist and use tokens.
	for cls_file in ["kit_icon", "kit_telemetry_strip", "kit_ring_gauge", "kit_bar_gauge", "kit_sparkline", "kit_planet_badge", "kit_orbit_diagram", "kit_section_header", "kit_state_chip", "kit_value_roll", "kit_hover_rim", "kit_panel_v2", "kit_divider_diamond", "kit_stage_puck"]:
		var src := FileAccess.get_file_as_string("res://scripts/ui_kit/%s.gd" % cls_file)
		check(src.contains("UITokens"), "%s does not use UITokens" % cls_file)
	# Out-of-scope files untouched vs git base? Check docs later; here just verify no instructional campaign hint text stays visible and kit file count.
	report["source"] = {"files_scanned": scanned, "kit_elements": 14}


func _section_reduced_and_copy() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await _frames(3)
	var menu = main.get_node("UI/Menu")
	if menu == null or menu._r13 == null:
		return
	# Tier sets: backdrop satellites + cloud band + HoverRim/grain flags.
	var bd = menu.get_ui_backdrop()
	for tv in [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH]:
		menu._set_tier(int(tv))
		await _frames(2)
		var flags: Dictionary = UITokens.tier_flags(int(tv))
		var rims_on := 0
		for rim in menu._r13._hover_rims:
			if is_instance_valid(rim) and rim.visible and rim.enabled and rim.is_active():
				rims_on += 1
		check(rims_on == 0, "No HoverRim may be active without hover at tier " + QualityTier.tier_label(int(tv)))
		if int(tv) == QualityTier.Tier.LOW:
			check(int(bd.satellite_count) == 2, "Low backdrop must use 2 satellites, got %d" % int(bd.satellite_count))
			check(not bool(flags.get("hover_rim", true)) and not bool(flags.get("grain", true)) and not bool(flags.get("sparkline", true)), "Low tier must have no HoverRim/grain/sparkline")
		elif int(tv) == QualityTier.Tier.BALANCED:
			check(int(bd.satellite_count) == 4, "Balanced backdrop must use 4 satellites, got %d" % int(bd.satellite_count))
			check(not bool(flags.get("hover_rim", true)) and not bool(flags.get("grain", true)) and bool(flags.get("sparkline", false)), "Balanced tier must drop HoverRim/grain but keep sparkline")
		else:
			check(int(bd.satellite_count) == 4 and bool(bd.cloud_band_enabled), "High backdrop must keep 4 satellites + cloud band")
			check(bool(flags.get("hover_rim", false)) and bool(flags.get("grain", false)) and bool(flags.get("sparkline", false)) and bool(flags.get("sweep", false)), "High tier must enable HoverRim/grain/sparkline/sweep")
		var tr: Dictionary = menu._r13.tier_report()
		check(str(tr.get("tier", "")).to_upper() == QualityTier.tier_label(int(tv)).to_upper(), "Tier report label wrong")
	# Reduced motion: no sweep tween, no roll tween, ring/bar snap.
	SettingsStoreScript.set_value("reduce_motion", true)
	MotionScript.set_reduced(true)
	menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(2)
	menu._open_mission_control()
	await _frames(2)
	menu._open_campaign()
	await _frames(4)
	var cv: Control = menu._campaign_view
	var swept := 0
	var sweep_ran := 0
	for art in cv.find_children("R13CampaignArt", "Control", true, false):
		if str(art.view.get("state", "")) == ProgressionScript.STEP_NEXT:
			swept += 1
			var tw = art.get("_sweep_tween")
			if int(art.sweep_count) > 0 or art.sweep_progress < 0.999 or (tw != null and tw is Tween and (tw as Tween).is_running()):
				sweep_ran += 1
	check(swept >= 1 and sweep_ran == 0, "Reduced motion must suppress the Next-card sweep (swept=%d ran=%d)" % [swept, sweep_ran])
	menu.handle_escape()
	await _frames(2)
	menu._close_mission_control_to_title()
	menu.set_result_context({"mission_id": "I04", "mission_name": "Orbital Coast / 04", "planet_name": "Earth", "flight_profile": "orbit", "ship_state": "STABLE_ORBIT", "xp_gained": 250, "xp_after": 1450, "rank": "Pilot", "record": {"completed": true}})
	menu.show_results(true, 132.0, 1200.0, 900.0, true, true)
	await _frames(3)
	var banner := menu.find_child("R13VerdictBanner", true, false)
	check(banner != null and int(banner.sweep_count) == 0 and is_equal_approx(float(banner.sweep_progress), 1.0), "Reduced motion must suppress the verdict banner sweep")
	var xp_row = menu.find_child("R13XpRow", true, false)
	check(xp_row != null and not bool(xp_row.roll.is_rolling()) and xp_row.roll.roll_mode != "roll", "Reduced motion must not run the XP roll tween: " + str(xp_row.roll.roll_mode if xp_row != null else "missing"))
	var ring = menu._mission_control.find_child("R13MCXPRing", true, false)
	var ring_set := ring != null and absf(float(ring.display_ratio) - clampf(float(ring.value) / maxf(1.0, float(ring.max_value)), 0.0, 1.0)) < 0.02
	var ring_tweening := ring != null and ring._tween != null and is_instance_valid(ring._tween) and (ring._tween as Tween).is_running()
	check(ring_set and not ring_tweening, "Reduced motion must snap and not tween the XP ring")
	check(float(menu.get_results_sequence_duration()) > 0.0, "Results sequence duration must stay positive")
	menu.get_node("ResultsScreen").visible = false
	menu.show_title(true)
	await _frames(1)
	SettingsStoreScript.set_value("reduce_motion", false)
	MotionScript.set_reduced(false)
	# No instructional paragraphs outside Help.
	var banned := ["Tap a slot", "Hold THR", "W A S D", "Choose an unlocked part", "Finish a step once to earn XP"]
	var srcs := ["scenes/menu.tscn", "scripts/menu_controller.gd", "scripts/round13_ui.gd"]
	for path in srcs:
		var txt := FileAccess.get_file_as_string("res://" + str(path))
		for phrase in banned:
			check(not txt.contains(str(phrase)), "Instructional copy leaked into %s: %s" % [str(path), str(phrase)])
	for scr in ["TitleScreen", "ResultsScreen"]:
		for lbl in menu.get_node(str(scr)).find_children("*", "Label", true, false):
			var l := lbl as Label
			if l.is_visible_in_tree():
				check(l.text.length() <= 180, "Visible instructional paragraph too long on %s: %s" % [str(scr), l.name])
	main.queue_free()
	await _frames(2)
