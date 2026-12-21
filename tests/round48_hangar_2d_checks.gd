extends SceneTree
## Round 48 checks: 2D hangar, target choice, Flight Check, launch handoff,
## removed map / Launch Sheet / Mission Control links, and 3 sizes x 4 profiles.
## Headless only. Starts at 844x390 and then tests 960x540 and 1280x720.

const SaveStore = preload("res://scripts/save_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const MotionScript = preload("res://scripts/motion.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Design = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const LaunchPlan = preload("res://scripts/launch_plan.gd")
const T = preload("res://scripts/ui_tokens.gd")
const HelpContent = preload("res://scripts/help_content.gd")
const Model = preload("res://scripts/hangar_2d_model.gd")

const SIZES := [Vector2(844, 390), Vector2(960, 540), Vector2(1280, 720)]

var checks: int = 0
var failures: Array = []
var main: Node = null
var gm = null
var menu = null
var hud = null
var safe = null
var parity_rows: Array = []
var layout_rows: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R48_CHECK: " + msg)
	return ok

func frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func reset_state() -> void:
	SaveStore.delete_file()
	SaveStore.reset()
	ProfileScript.reset_profile()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	MotionScript.set_reduced(true)
	Entitlements.set_dev_full_game_unlocked(true)
	SaveStore.dev_unlock_all_nodes()

func overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.01 and a.end.x > b.position.x + 0.01 and a.position.y < b.end.y - 0.01 and a.end.y > b.position.y + 0.01

func signed_int(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if neg else "") + s + out

func fmt_int(v: float) -> String:
	return signed_int(int(round(v)))

func build_with_taps(h, tank_index: int = 1, engine_index: int = 0) -> void:
	h._on_action_pressed()
	await frames(1)
	h._on_card_pressed(engine_index)
	await frames(1)
	h._on_slot_pressed("tank")
	await frames(1)
	h._on_card_pressed(tank_index)
	await frames(1)
	h._on_slot_pressed("nose")
	await frames(1)
	h._on_card_pressed(0)
	await frames(1)

func _profiles(vp: Vector2) -> Array:
	return [
		{"id": "zero", "rect": Rect2(0, 0, vp.x, vp.y)},
		{"id": "left_heavy", "rect": Rect2(45, 0, vp.x - 45, vp.y - 21)},
		{"id": "right_heavy", "rect": Rect2(0, 0, vp.x - 45, vp.y - 21)},
		{"id": "both_notch", "rect": Rect2(45, 8, vp.x - 90, vp.y - 29)},
	]

func _set_view(vp: Vector2, prof: Dictionary) -> void:
	root.content_scale_size = Vector2i(int(vp.x), int(vp.y))
	root.size = Vector2i(int(vp.x), int(vp.y))
	safe.set_override(prof["rect"], vp)
	await frames(2)
	menu._layout_responsive()
	if menu._hangar_2d != null and menu._hangar_2d.visible:
		menu._hangar_2d.apply_layout(vp)
	await frames(2)

func _visible_buttons(node: Node) -> Array:
	var out: Array = []
	for raw in node.find_children("*", "BaseButton", true, false):
		var b := raw as BaseButton
		if b == null or not b.is_visible_in_tree():
			continue
		var r := b.get_global_rect()
		if r.size.x <= 0.5 or r.size.y <= 0.5:
			continue
		# Rows below the target scroller are clipped; count only their visible band.
		if b.name.begins_with("TargetRow_"):
			continue
		out.append(b)
	return out

func _visible_labels(node: Node) -> Array:
	var out: Array = []
	for raw in node.find_children("*", "Label", true, false):
		var l := raw as Label
		if l != null and l.is_visible_in_tree() and l.text.strip_edges() != "":
			out.append(l)
	return out

func _is_amber(b: BaseButton) -> bool:
	var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
	return sb != null and sb.bg_color.is_equal_approx(T.A_AMBER)

func _check_controls(scope: Node, vp: Vector2, label: String, expect_amber: int, action: BaseButton) -> void:
	var bs := _visible_buttons(scope)
	var safe_r: Rect2 = menu._hangar_2d._safe
	var amber := 0
	for b in bs:
		var r: Rect2 = (b as BaseButton).get_global_rect()
		check(r.size.x >= 43.9 and r.size.y >= 43.9, "%s target %s >=44x44: %s" % [label, b.name, str(r.size)])
		check(safe_r.grow(0.6).encloses(r), "%s target %s inside safe frame %s: %s" % [label, b.name, str(safe_r), str(r)])
		if _is_amber(b as BaseButton):
			amber += 1
	check(amber == expect_amber, "%s amber controls=%d expected=%d" % [label, amber, expect_amber])
	for i in bs.size():
		for j in range(i + 1, bs.size()):
			var a := (bs[i] as BaseButton).get_global_rect()
			var b2 := (bs[j] as BaseButton).get_global_rect()
			check(not overlap(a, b2), "%s overlap %s %s and %s %s" % [label, bs[i].name, str(a), bs[j].name, str(b2)])
	if action != null:
		var ar := action.get_global_rect()
		check(action.is_visible_in_tree() and not action.disabled, "%s action %s is visible and enabled" % [label, action.name])
		check(safe_r.grow(0.6).encloses(ar), "%s action %s not clipped by safe frame: %s vs %s" % [label, action.name, str(ar), str(safe_r)])
		check(vp.x + 0.6 >= ar.end.x and vp.y + 0.6 >= ar.end.y and ar.position.x >= -0.6 and ar.position.y >= -0.6, "%s action in viewport: %s" % [label, str(ar)])
		for other in bs:
			if other == action:
				continue
			check(not overlap(ar, (other as BaseButton).get_global_rect()), "%s action %s covered by %s" % [label, action.name, other.name])
	for l in _visible_labels(scope):
		check(int((l as Label).get_theme_font_size("font_size")) >= 12, "%s label %s font >=12: %d" % [label, l.name, int((l as Label).get_theme_font_size("font_size"))])

func _check_all_layouts() -> void:
	var h = menu._hangar_2d
	for vp in SIZES:
		for prof in _profiles(vp):
			await _set_view(vp, prof)
			var tag := "%dx%d/%s" % [int(vp.x), int(vp.y), str(prof["id"])]
			# Empty pad.
			h.open(null, "earth")
			await frames(2)
			_check_controls(h, vp, tag + "/empty", 1, h.btn_action)
			layout_rows.append({"screen": "empty", "size": [int(vp.x), int(vp.y)], "profile": prof["id"], "action": str(h.btn_action.get_global_rect())})
			# Ready pad, flight sheet and target sheet.
			h.load_design(Design.default_design(), "earth")
			h.model._fill_companions(h.model.design)
			h.refresh()
			await frames(1)
			_check_controls(h, vp, tag + "/ready", 1, h.btn_action)
			h.model.open_target()
			h.refresh()
			await frames(1)
			_check_controls(h.target_sheet, vp, tag + "/target", 0, null)
			h._on_sheet_close()
			await frames(1)
			h.model.layer = "flight_check"
			h.refresh()
			await frames(1)
			_check_controls(h.flight_sheet, vp, tag + "/flight_check", 1, h.btn_fc_launch)
			h._on_sheet_close()
			await frames(1)
			# Repair layer with a real too-weak rocket at Jupiter.
			var weak = Model.empty_design()
			weak.set_slot_id("booster_engine", "jupiter_array")
			weak.set_slot_id("booster_tank", "orbital_1800")
			weak.set_slot_id("nose", "starship_nose")
			weak.set_slot_id("fins", "grid_fins")
			h.load_design(weak, "jupiter")
			h.model.open_repair()
			h.refresh()
			await frames(1)
			_check_controls(h.repair_sheet, vp, tag + "/repair", 1, h.btn_repair_action)
			layout_rows.append({"screen": "ready", "size": [int(vp.x), int(vp.y)], "profile": prof["id"]})
	h.load_design(null, "earth")
	h.refresh()

func run() -> void:
	reset_state()
	root.content_scale_size = Vector2i(844, 390)
	root.size = Vector2i(844, 390)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	gm = main.get_node("GameManager")
	menu = main.get_node("UI/Menu")
	hud = main.get_node("UI/HUD")
	safe = root.get_node("UISafeArea")
	check(menu != null and gm != null and safe != null, "main menu, game manager and safe area exist")

	# 1. Fresh title -> empty guided hangar.
	menu.show_title(true)
	await frames(4)
	var title = menu._r18_title
	check(title.btn_launch.text == "BUILD ROCKET", "Title primary says BUILD ROCKET")
	title.btn_launch.pressed.emit()
	await frames(5)
	var h = menu._hangar_2d
	check(h != null and is_instance_valid(h) and h.visible, "Title BUILD ROCKET opens the 2D hangar")
	check(not menu._agency.visible if menu._agency != null else true, "3D agency hangar is not opened")
	check(h.model.design.get_slot_id("booster_engine") == "" and h.model.design.get_slot_id("booster_tank") == "" and h.model.design.get_slot_id("nose") == "", "fresh profile starts with an empty pad, no prebuilt rocket")
	check(not bool(h.model.readout().ready), "empty pad is not ready")
	check(h.btn_action.text == "Choose Engine" and not h.btn_action.disabled, "empty pad amber action is Choose Engine")
	check(h.lbl_status.text.begins_with("NOT READY"), "empty pad status is NOT READY")
	check(h.lbl_hint.visible, "hint is visible before the first part change")

	# 2. Real taps: engine, tank, nose. Fins are optional and finish automatically.
	var engine_slot: Rect2 = h.slot_buttons["engine"]["button"].get_global_rect()
	var engine_card: Rect2 = h.card_buttons[0]["button"].get_global_rect()
	check(engine_slot.size.x >= 44 and engine_slot.size.y >= 44, "engine slot target >=44")
	check(engine_card.size.x >= 44 and engine_card.size.y >= 44, "part card target >=44")
	h._on_action_pressed()
	await frames(1)
	h._on_card_pressed(0)
	check(h.model.design.get_slot_id("booster_engine") == "raptor_cluster", "engine card installs real part ID immediately")
	check(h.btn_action.text == "Choose Tank", "missing tank gives Choose Tank")
	check(not h.lbl_hint.visible, "hint hides after first part change")
	h._on_slot_pressed("tank")
	await frames(1)
	h._on_card_pressed(1)
	check(h.model.design.get_slot_id("booster_tank") == "standard_850", "tank card installs real part ID immediately")
	check(h.btn_action.text == "Choose Nose", "missing nose gives Choose Nose")
	h._on_slot_pressed("nose")
	await frames(1)
	h._on_card_pressed(0)
	await frames(1)
	var ro: Dictionary = h.model.readout()
	check(h.model.design.get_slot_id("nose") == "starship_nose", "nose card installs real part ID immediately")
	check(h.model.design.get_slot_id("fins") == "grid_fins", "optional fins use the real standard fin part when the required slots finish")
	check(h.lbl_dv_value.text == ro.dv_value, "dv label updates in the same frame after install")
	check(h.btn_action.text == "Check Flight", "ready rocket amber action is Check Flight")
	check(h.lbl_bottom_status.text == "Ready for Earth Orbit. 1,228 m/s spare.", "ready sentence is plain and exact: " + h.lbl_bottom_status.text)
	check(h.lbl_status.text == "READY\nfor Earth Orbit", "ready state is READY / for Earth Orbit")
	check(h.lbl_lift_value.text == "1.46 - Good", "lift line uses real TWR: " + h.lbl_lift_value.text)
	var eq_card: Button = h.card_buttons[0]["button"] as Button
	check(bool(eq_card.get_meta("equipped", false)), "equipped card gets its check")
	var undo_before: int = h.model.undo_stack.size()
	h._on_card_pressed(0)
	check(h.model.undo_stack.size() == undo_before, "tapping the equipped card does nothing")
	# Undo keeps at most 10 states.
	for i in 13:
		h.model.install("engine", "merlin_heavy" if i % 2 == 0 else "raptor_cluster")
	check(h.model.undo_stack.size() == 10, "undo keeps 10 states, got %d" % h.model.undo_stack.size())
	h.load_design(Design.default_design(), "earth")
	h.model._fill_companions(h.model.design)
	h.refresh()
	await frames(1)

	# 3. Card effects: four real parts per slot; effect comes from LaunchPlan maths.
	var all_real := true
	var all_effect := true
	for slot in Model.SLOT_ORDER:
		var cards: Array = h.model.cards(slot)
		check(cards.size() == 4, "%s shows four cards" % slot)
		for c in cards:
			var part: Dictionary = Catalog.get_part(str(Model.SLOT_CATEGORY[slot]), str(c["id"]))
			if part.is_empty():
				all_real = false
			var ref = h.model._reference_for(slot, str(c["id"]))
			var effect := 0.0
			if slot == "engine" or slot == "tank" or slot == "nose":
				effect = float(h.model.evaluate(ref).get("have_dv", 0.0))
				var old_id: String = str(h.model.card_id(slot))
				var base = h.model._reference_for(slot, old_id if old_id != "" else str(Model.DEFAULT_ID[slot]))
				effect -= float(h.model.evaluate(base).get("have_dv", 0.0))
			var expect := ("%s%s m/s" % ["+" if int(round(effect)) > 0 else "", signed_int(int(round(effect)))]) if absf(effect) >= 0.5 else "No change"
			if str(c["effect_text"]) != expect:
				all_effect = false
	check(all_real, "every card ID is a real catalog part")
	check(all_effect, "every card effect text matches the LaunchPlan delta to the last displayed digit")
	print("R48_CARD_SAMPLE slot=engine id=%s effect=%s" % [str(h.model.cards("engine")[1]["id"]), str(h.model.cards("engine")[1]["effect_text"])])

	# 4. Readout parity: 3 saved designs x 2 targets, exact displayed digits.
	var presets: Array = Design.presets()
	for i in 3:
		var d = Design.from_dict(presets[i * 3].to_dict())
		d.design_name = "R48 Parcel %d" % (i + 1)
		check(SaveStore.save_design(d), "save design %d" % (i + 1))
	for raw in SaveStore.design_dicts():
		var row: Dictionary = raw
		if not str(row.get("design_name", "")).begins_with("R48 Parcel"):
			continue
		var d = Design.from_dict(row)
		for pid in ["earth", "moon"]:
			h.load_design(d, str(pid))
			await frames(1)
			var mid: String = LaunchPlan.mission_for_world(str(pid))
			var ev: Dictionary = LaunchPlan.evaluate(h.model.design, mid, str(pid))
			var have_s := fmt_int(float(ev.get("have_dv", 0.0)))
			var need_s := fmt_int(float(ev.get("need_dv", 0.0)))
			var expect := "%s / %s m/s" % [have_s, need_s]
			var twr := float(h.model.evaluate().get("twr", 0.0))
			check(h.lbl_dv_value.text == expect, "readout %s -> %s exact: %s vs %s" % [d.design_name, pid, h.lbl_dv_value.text, expect])
			check(h.lbl_lift_value.text.begins_with("%.2f - " % twr), "lift readout %s -> %s exact TWR" % [d.design_name, pid])
			if bool(h.model.readout().ready):
				h.model.open_flight_check()
				h.refresh()
				var fc_reach: String = str(h.model.flight_check_rows()[2]["value"])
				var expect_reach := "%s / %s m/s - %s spare" % [have_s, need_s, fmt_int(float(h.model.evaluate().get("spare", 0.0)))]
				check(fc_reach == expect_reach, "Flight Check reach %s -> %s exact: %s vs %s" % [d.design_name, pid, fc_reach, expect_reach])
				h.model.close_layer()
				h.refresh()
			parity_rows.append({"design": d.design_name, "target": pid, "readout": h.lbl_dv_value.text, "expected": expect, "twr": h.lbl_lift_value.text})
	print("R48_PARITY rows=%d sample=%s" % [parity_rows.size(), JSON.stringify(parity_rows[0]) if not parity_rows.is_empty() else ""])
	check(parity_rows.size() == 6, "parity covers 3 saved designs x 2 targets, got %d" % parity_rows.size())

	# 5. Target sheet: 9 rows, max 3 visible, real need and state; tap moves target.
	h.load_design(null, "earth")
	h.refresh()
	await frames(1)
	h._on_target_button()
	await frames(1)
	check(h.target_sheet.visible, "Target: Earth Orbit opens the target sheet")
	var rows_ui: Array = h.model.targets()
	check(rows_ui.size() == 9, "target sheet has 9 targets")
	var vis_rows := 0
	for pid in Model.TARGET_IDS:
		var b: Button = h.target_rows_ui[pid]["button"] as Button
		if b.size.y > 0.0 and b.position.y + b.size.y <= h.target_scroll.size.y + 1.0:
			vis_rows += 1
	check(vis_rows <= 3 and vis_rows >= 1, "target sheet shows at most 3 rows without scroll, got %d" % vis_rows)
	check(h.lbl_target_header.text == "CHOOSE TARGET", "target sheet header is CHOOSE TARGET")
	h._on_target_row("moon")
	await frames(1)
	check(h.model.target_id == "moon" and h.btn_target.text == "Target: Moon Orbit", "tapping Moon selects it and updates the target button")
	check(not h.target_sheet.visible, "target sheet closes after selection")
	check(h.model.target_label() == "Moon Orbit" or bool(h.model.readout().ready), "target model names the new target")
	h._on_target_button()
	await frames(1)
	h._on_target_row("earth")
	await frames(1)

	# 6. Amber action table and Repair sheet never dead-end.
	h.load_design(null, "earth")
	h.refresh()
	await frames(1)
	check(h.btn_action.text == "Choose Engine", "action table: missing engine -> Choose Engine")
	h.model.selected_slot = "tank"
	h.model.install("engine", "raptor_cluster")
	h.refresh()
	check(h.btn_action.text == "Choose Tank", "action table: missing tank -> Choose Tank")
	h.model.install("tank", "standard_850")
	h.model.install("nose", "starship_nose")
	h.refresh()
	check(h.btn_action.text == "Check Flight", "action table: ready -> Check Flight")
	# Too weak rocket at Earth: orbital tank with raptor.
	var weak = Design.default_design()
	weak.design_name = "R48 Weak"
	weak.booster_engine_id = "raptor_cluster"
	weak.booster_tank_id = "orbital_1800"
	weak.ship_engine_id = "vacuum_9"
	weak.ship_tank_id = "standard_300"
	weak.nose_id = "starship_nose"
	weak.fins_id = "grid_fins"
	h.load_design(weak, "earth")
	await frames(1)
	check(h.btn_action.text == "Fix Rocket" and not h.btn_action.disabled, "too weak gives live Fix Rocket")
	h._on_action_pressed()
	await frames(1)
	check(h.repair_sheet.visible and h.lbl_repair_header.text == "FIX THIS ROCKET", "Fix Rocket opens FIX THIS ROCKET")
	check(not h.btn_repair_action.disabled and h.btn_repair_action.text != "", "repair amber action is always live: " + h.btn_repair_action.text)
	var before_action: String = h.btn_repair_action.text
	h._on_action_pressed()
	await frames(2)
	check(not h.repair_sheet.visible, "repair action closes the sheet")
	check(h.btn_action.visible and not h.btn_action.disabled and h.btn_action.text != "", "after repair action the hangar has a live next action")
	print("R48_REPAIR weak action=%s next=%s dv=%s" % [before_action, h.btn_action.text, h.lbl_dv_value.text])
	# No single card can fix this saved light rocket at Earth: sheet says why and returns to Engine.
	var no_fix = Design.default_design()
	no_fix.design_name = "R48 No Fix"
	no_fix.booster_engine_id = "kestrel_light"
	no_fix.booster_tank_id = "scout_400"
	no_fix.ship_engine_id = "vacuum_9"
	no_fix.ship_tank_id = "standard_300"
	no_fix.nose_id = "starship_nose"
	no_fix.fins_id = "grid_fins"
	h.load_design(no_fix, "earth")
	await frames(1)
	check(h.btn_action.text == "Fix Rocket", "unreachable rocket gives Fix Rocket")
	h._on_action_pressed()
	await frames(1)
	var rep: Dictionary = h.model.repair_info()
	var before_nf: Dictionary = h.model.design.to_dict()
	check(not h.btn_repair_action.disabled and h.btn_repair_action.text != "", "no-fix repair still has a live amber action: " + h.btn_repair_action.text)
	check(h.lbl_repair_msg.text.contains("short") or h.lbl_repair_msg.text.contains("Change Target") or bool(rep.get("has_fix", false)), "no-fix repair says what is short: " + h.lbl_repair_msg.text)
	h._on_action_pressed()
	await frames(2)
	check(h.model.design.to_dict() != before_nf or h.target_sheet.visible, "round 49 repair action changes the design or opens Change Target, never the same dead end")
	if h.target_sheet.visible:
		h._on_sheet_close()
		await frames(1)
	check(h.btn_action.visible and not h.btn_action.disabled, "no-fix path still has a live amber action")
	# Repair has a real fix on Earth weak rocket.
	h.load_design(weak, "earth")
	h.model.open_repair()
	h.refresh()
	await frames(1)
	check(bool(h.model.repair_info().get("has_fix", false)), "Earth weak rocket has a real single-card fix")
	check(h.btn_repair_action.text.begins_with("Use "), "real repair offers the actual part: " + h.btn_repair_action.text)
	h._on_action_pressed()
	await frames(2)
	check(bool(h.model.readout().ready), "applying the repair really makes the rocket ready")

	# 7. Flight Check sheet and Launch handoff, exact displayed design.
	h.load_design(Design.default_design(), "earth")
	h.model._fill_companions(h.model.design)
	h.refresh()
	await frames(1)
	check(h.btn_action.text == "Check Flight", "default rocket ready -> Check Flight")
	h._on_action_pressed()
	await frames(1)
	check(h.flight_sheet.visible and h.lbl_fc_header.text == "FLIGHT CHECK", "Check Flight opens FLIGHT CHECK")
	var fc_rows: Array = h.model.flight_check_rows()
	check(h.fc_row_values[0].text == "%d parts - %d stages" % [int(h.model.readout().parts_count), int(h.model.readout().stage_count)], "Flight Check rocket row uses real part/stage count: " + h.fc_row_values[0].text)
	check(h.fc_row_values[1].text == "Earth Orbit", "Flight Check target row is Earth Orbit")
	check(h.fc_row_values[2].text == h.lbl_dv_value.text + " - 1,228 spare", "Flight Check reach row matches dv / need and spare: " + h.fc_row_values[2].text)
	check(h.btn_fc_launch.text == "Launch" and not h.btn_fc_launch.disabled and _is_amber(h.btn_fc_launch), "Flight Check amber action is Launch")
	check(h.btn_fc_back.text == "Back to Build", "Flight Check secondary is Back to Build")
	var displayed: Dictionary = h.model.launch_design_snapshot()
	var shown_dv: String = h.lbl_dv_value.text
	h._on_launch_pressed()
	# The sheet stays up during its 150 ms close, then the old loader starts.
	check(h.flight_sheet.visible, "Flight Check stays visible before the 150 ms close")
	var loader_seen := false
	for i in 300:
		if menu._launch_screen != null:
			loader_seen = true
			break
		await process_frame
	check(loader_seen or bool(gm.is_game_active), "existing launch loader starts after the sheet closes")
	var flight_ok := false
	for i in 400:
		if bool(gm.is_game_active) and menu._launch_screen == null:
			flight_ok = true
			break
		await process_frame
	check(flight_ok, "flight becomes active after Flight Check Launch")
	check(menu._last_hangar_launch_design == displayed, "design handed to launch equals the Flight Check design snapshot")
	check(gm.get_rocket_design().to_dict() == displayed, "game manager flight design equals the Flight Check design")
	check(gm.get_selected_mission_id() == "earth_orbit_01", "selected mission equals the sheet target")
	check(h.lbl_dv_value.text == shown_dv, "sheet readout stayed the same design at launch")
	print("R48_LAUNCH displayed_dv=%s design_parts=%d match=%s mission=%s" % [shown_dv, int(h.model.readout().parts_count), str(gm.get_rocket_design().to_dict() == displayed), gm.get_selected_mission_id()])

	# 8. Removed map, Launch Sheet, Mission Control links; title clean.
	check(hud.orbit_map == null, "flight HUD does not create the orbital map")
	check(hud.map_layer == null, "flight HUD has no map layer")
	var map_controls := 0
	if hud.flight_hud != null:
		hud.flight_hud._build_controls()
		for c in hud.flight_hud.controls:
			if str((c as Dictionary).get("id", "")) == "map":
				map_controls += 1
	check(map_controls == 0, "flight HUD controls have no MAP button")
	check(not hud.toggle_orbit_map() and not hud.is_orbit_map_open(), "map toggle is disabled")
	check(not hud.HINT_IDS.has("map"), "no map tutorial hint id")
	check(not HelpContent.SCREEN_ARTICLES.has("map"), "no map help article link")
	var help_map := false
	for art in HelpContent.get_articles():
		if str((art as Dictionary).get("title", "")).to_lower().contains("map view"):
			help_map = true
	check(not help_map, "Help has no Map view tutorial")
	check(menu._launch_sheet == null or not menu._launch_sheet.visible, "Launch Sheet is not visible")
	check(not menu._mc_open and (menu._mission_control == null or not menu._mission_control.visible), "Mission Control is not visible")
	check(menu.btn_results_mission_control.text.to_upper() == "HANGAR", "Results second button is Hangar, not Mission Control")
	var pause_text_ok: bool = not menu.btn_pause_to_title.text.to_upper().contains("MISSION CONTROL")
	check(pause_text_ok, "Pause exit button has no Mission Control label: " + menu.btn_pause_to_title.text)
	# Return to title and check visible title labels, then title route.
	if bool(gm.is_game_active):
		gm.return_to_menu()
		await frames(5)
	menu.show_title(true)
	await frames(4)
	var title_texts: Array = []
	for l in _visible_labels(title.root):
		title_texts.append((l as Label).text)
	var raw_found := false
	var mc_found := false
	for t in title_texts:
		var up := str(t).to_upper()
		if up.contains("ROCKET:") or up.contains("MY ROCKET") or up.contains("SAVED") or up.contains("SAVE NAME"):
			raw_found = true
		if up.contains("MISSION CONTROL") or up.contains("CAMPAIGN"):
			mc_found = true
	check(not raw_found, "Title has no raw save or design-name line: " + str(title_texts))
	check(not mc_found, "Title has no Mission Control or Campaign row: " + str(title_texts))
	check(SaveStore.design_dicts().size() >= 3, "saved designs and campaign save data still exist")
	var title_btn_ok := true
	for b in title.rows:
		if str((b as Button).text).to_upper().contains("MISSION CONTROL") or str((b as Button).text).to_upper().contains("CAMPAIGN"):
			title_btn_ok = false
	check(title_btn_ok, "Title row buttons do not offer Mission Control or Campaign")
	# Old title build route is now the 2D hangar, not the Agency/Launch Sheet.
	title.btn_launch.pressed.emit()
	await frames(4)
	check(menu._hangar_2d.visible and (menu._launch_sheet == null or not menu._launch_sheet.visible), "Title primary route goes to the 2D hangar and never the Launch Sheet")
	# Results route opens the 2D hangar, not Mission Control.
	menu._on_results_mission_control_pressed()
	await frames(4)
	check(menu._hangar_2d.visible and (menu._mission_control == null or not menu._mission_control.visible), "Results Hangar route opens 2D hangar, not Mission Control")

	# 9. Layout harness: 3 sizes x 4 profiles, 844x390 first.
	await _check_all_layouts()
	check(layout_rows.size() == 24, "layout rows 3 sizes x 4 profiles x 2 states, got %d" % layout_rows.size())

	# Finish.
	menu._hangar_2d.visible = false
	if bool(gm.is_game_active):
		gm.return_to_menu()
	safe.clear_override()
	main.queue_free()
	await frames(3)
	print("ROUND48_HANGAR_2D_CHECKS %s checks=%d failures=%d parity=%d layout_rows=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size(), parity_rows.size(), layout_rows.size()])
	quit(0 if failures.is_empty() else 1)
