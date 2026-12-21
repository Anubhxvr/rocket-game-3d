extends SceneTree
## Round 49 checks: full Repair sheet, Advanced drawer, both start variants,
## HUD/pause minimums, sky/ground seam agreement and production route isolation.
## Headless. Starts at 844x390 and checks the four safe-area profiles.

const SaveStore = preload("res://scripts/save_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const MotionScript = preload("res://scripts/motion.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Design = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const T = preload("res://scripts/ui_tokens.gd")
const Model = preload("res://scripts/hangar_2d_model.gd")

const SIZES := [Vector2(844, 390)]
var checks: int = 0
var failures: Array = []
var main: Node = null
var gm = null
var menu = null
var hud = null
var safe = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R49_CHECK: " + msg)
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
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.remove("hangar_start_choice.cfg")

func overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.01 and a.end.x > b.position.x + 0.01 and a.position.y < b.end.y - 0.01 and a.end.y > b.position.y + 0.01

func _profiles(vp: Vector2) -> Array:
	return [
		{"id": "zero", "rect": Rect2(0, 0, vp.x, vp.y)},
		{"id": "left_heavy", "rect": Rect2(45, 0, vp.x - 45, vp.y - 21)},
		{"id": "right_heavy", "rect": Rect2(0, 0, vp.x - 45, vp.y - 21)},
		{"id": "both_notch", "rect": Rect2(45, 8, vp.x - 90, vp.y - 29)},
	]

func _is_amber(b: BaseButton) -> bool:
	var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
	return sb != null and sb.bg_color.is_equal_approx(T.A_AMBER)

func _check_repair_model() -> void:
	var slots := ["engine", "tank", "nose", "fins"]
	var card_lists: Array = [Model.CARD_IDS["engine"], Model.CARD_IDS["tank"], Model.CARD_IDS["nose"], Model.CARD_IDS["fins"]]
	var designs: Array = []
	# Every curated 4 x 4 x 4 x 4 complete design, plus the guided empty pad.
	designs.append(Model.empty_design())
	for a in 4:
		for b in 4:
			for c in 4:
				for d in 4:
					var x = Design.default_design()
					x.booster_engine_id = str(card_lists[0][a])
					x.booster_tank_id = str(card_lists[1][b])
					x.nose_id = str(card_lists[2][c])
					x.fins_id = str(card_lists[3][d])
					designs.append(x)
	var checked := 0
	for raw in designs:
		var m = Model.new(raw, "earth", Model.START_EMPTY)
		var reached := false
		for step in 8:
			if bool(m.readout().ready):
				reached = true
				break
			m.open_repair()
			var ro: Dictionary = m.readout()
			var rep: Dictionary = m.repair_info()
			# Every displayed repair number uses the same readout strings.
			check(str(rep.get("numbers", "")) == "dv %s · TWR %s" % [str(ro.get("dv_value", "")), str(ro.get("lift_value", ""))], "repair numbers match readout for %s" % str(raw.design_name))
			var aid := str(rep.get("action_id", ""))
			check(str(rep.get("action", "")) != "" and aid != "", "repair always has a live action: " + str(rep.get("action", "")))
			if aid == "change_target":
				m.open_target()
				check(str(m.layer) == "target", "Change Target opens the target layer")
				reached = true
				break
			if bool(rep.get("has_fix", false)):
				var before: Dictionary = m.design.to_dict()
				check(m.apply_repair(rep), "repair apply succeeds for " + str(rep.get("action", "")))
				check(m.design.to_dict() != before, "repair apply changes the design, not a dead end")
				m.close_layer()
			elif aid == "repair_slot":
				var sl := str(rep.get("slot", "engine"))
				m.close_layer()
				check(Model.SLOT_ORDER.has(sl), "repair slot is a real slot: " + sl)
				var ids: Array = Model.CARD_IDS.get(sl, [])
				check(not ids.is_empty() and m.install(sl, str(ids[0])), "guided repair installs a real part in " + sl)
			elif aid == "add_stage":
				check(m.add_stage(), "repair add stage works")
				m.close_layer()
			else:
				check(false, "unknown repair action id: " + aid)
				break
		check(reached, "repair reaches ready or Change Target for a design: " + str(raw.design_name))
		checked += 1
	check(checked == 257, "repair loop covers empty pad and all 256 curated complete designs, got %d" % checked)
	# Too weak rocket: lighter payload path is offered and changes the outcome.
	var heavy = Design.default_design()
	heavy.booster_engine_id = "kestrel_light"
	heavy.booster_tank_id = "orbital_1800"
	heavy.ship_engine_id = "vacuum_9"
	heavy.ship_tank_id = "xl_1000"
	heavy.nose_id = "starship_nose"
	heavy.fins_id = "grid_fins"
	var mh = Model.new(heavy, "earth", Model.START_EMPTY)
	mh.open_repair()
	var rh: Dictionary = mh.repair_info()
	var lift_short := not bool(mh.evaluate().get("lift_ok", false))
	check(lift_short, "heavy rocket is lift-short")
	var offers_lighter := str(rh.get("action", "")).to_lower().contains("lighter") or str(rh.get("secondary", "")).to_lower().contains("lighter")
	check(offers_lighter, "lift-short repair offers a lighter-payload path: %s / %s" % [str(rh.get("action", "")), str(rh.get("secondary", ""))])
	var apply_rep: Dictionary = rh
	if str(rh.get("secondary_action_id", "")) == "repair_apply_lighter":
		apply_rep = rh.get("secondary_repair", {})
	var mass_before := float(mh.evaluate().get("wet_mass_kg", 0.0))
	check(mh.apply_repair(apply_rep), "lighter-payload action applies a real part")
	check(float(mh.evaluate().get("wet_mass_kg", 0.0)) < mass_before - 0.5, "lighter-payload action lowers wet mass")
	check(str(mh.design.ship_tank_id) != "xl_1000", "lighter-payload action changes the ship tank")

func _layout_hangar(h, vp: Vector2, prof: Dictionary, tag: String) -> void:
	root.content_scale_size = Vector2i(int(vp.x), int(vp.y))
	root.size = Vector2i(int(vp.x), int(vp.y))
	safe.set_override(prof["rect"], vp)
	await frames(2)
	h.apply_layout(vp)
	await frames(2)

func _check_advanced(h) -> void:
	check(h.btn_more != null and h.btn_more.visible, "More details control exists and is visible because the drawer is built")
	check(h.advanced_panel != null and not h.advanced_panel.visible, "Advanced drawer starts closed")
	for vp in SIZES:
		for prof in _profiles(vp):
			var tag := "%dx%d/%s" % [int(vp.x), int(vp.y), str(prof["id"])]
			await _layout_hangar(h, vp, prof, tag)
			h.load_design(Design.default_design(), "earth")
			await frames(1)
			h._on_more_pressed()
			await frames(2)
			check(h.advanced_panel.visible, "More details opens the Advanced drawer at " + tag)
			var safe_r: Rect2 = h._safe
			var dr: Rect2 = h.advanced_panel.get_global_rect()
			check(absf(dr.size.x - 320.0) < 0.6, "Advanced drawer is 320 px wide at %s: %.2f" % [tag, dr.size.x])
			check(safe_r.grow(0.6).encloses(dr), "Advanced drawer fits inside safe frame at %s: %s vs %s" % [tag, str(dr), str(safe_r)])
			check(dr.end.x <= vp.x + 0.6 and dr.end.y <= vp.y + 0.6 and dr.position.x >= -0.6 and dr.position.y >= -0.6, "Advanced drawer inside viewport at " + tag)
			# One amber control on the layer: only Done. The main action is hidden.
			var ambers: Array = []
			for raw in h.find_children("*", "BaseButton", true, false):
				var b := raw as BaseButton
				if b != null and b.is_visible_in_tree() and _is_amber(b):
					ambers.append(str(b.name))
			check(ambers.size() == 1 and ambers[0] == "AdvancedDone", "exactly one amber control with drawer open at %s: %s" % [tag, str(ambers)])
			check(not h.btn_action.visible, "main hangar amber action hidden under drawer at " + tag)
			# Drawer controls fit, are >= 44 px and do not overlap each other.
			var own: Array = []
			for raw2 in h.advanced_panel.find_children("*", "BaseButton", true, false):
				var b2 := raw2 as BaseButton
				if b2 != null and b2.is_visible_in_tree():
					var rr := b2.get_global_rect()
					check(rr.size.x >= 43.9 and rr.size.y >= 43.9, "drawer target %s >=44 at %s: %s" % [b2.name, tag, str(rr.size)])
					# Scroll children keep their full width inside the 320 px drawer; vertically
					# they live in the scroll window and are clipped there when taller.
					check(rr.position.x >= dr.position.x - 0.6 and rr.end.x <= dr.end.x + 0.6, "drawer target %s inside drawer width at %s" % [b2.name, tag])
					own.append(rr)
			for i in own.size():
				for j in range(i + 1, own.size()):
					check(not overlap(own[i], own[j]), "drawer targets do not overlap at " + tag)
			for raw3 in h.advanced_panel.find_children("*", "Label", true, false):
				var l := raw3 as Label
				if l != null and l.is_visible_in_tree() and l.text.strip_edges() != "":
					check(int(l.get_theme_font_size("font_size")) >= 12, "drawer label >=12 at %s: %s" % [tag, l.name])
			# Drawer content is taller than the scroll view and really scrolls.
			var sc: ScrollContainer = h.adv_scroll
			var content: Control = h.adv_box
			check(content.size.y > sc.size.y + 1.0, "drawer content is taller than the scroll window at %s: %.1f vs %.1f" % [tag, content.size.y, sc.size.y])
			sc.scroll_vertical = 0
			await frames(1)
			sc.scroll_vertical = 100000
			await frames(2)
			check(sc.scroll_vertical > 0, "Advanced drawer scrolls at " + tag)
			check(safe_r.grow(0.6).encloses(sc.get_global_rect()), "Advanced scroll window is inside the safe frame at " + tag)
			# Stage controls in the scrolled content stay inside the scroll window's x range.
			for raw4 in [h.btn_adv_add_stage, h.btn_adv_remove_stage]:
				var sb := raw4 as BaseButton
				if sb != null and sb.is_visible_in_tree():
					var sbr := sb.get_global_rect()
					var scr_r := sc.get_global_rect()
					check(sbr.position.x >= scr_r.position.x - 0.6 and sbr.end.x <= scr_r.end.x + 0.6, "stage control stays inside scroll width at %s: %s vs %s" % [tag, str(sbr), str(scr_r)])
			h._on_adv_done()
			await frames(1)
			check(not h.advanced_panel.visible and h.btn_action.visible, "Done closes Advanced and restores the single hangar action at " + tag)

func _launch_current(h) -> bool:
	h._on_action_pressed()
	await frames(1)
	check(h.flight_sheet.visible, "Flight Check is open before launch")
	h._on_launch_pressed()
	var flight_ok := false
	for i in 500:
		if bool(gm.is_game_active) and menu._launch_screen == null:
			flight_ok = true
			break
		await process_frame
	return flight_ok

func _check_flight_minimums() -> void:
	var fh = hud.flight_hud
	var tc = hud.touch_controls
	check(fh != null and tc != null, "flight HUD and touch controls exist")
	if fh == null or tc == null:
		return
	for prof in _profiles(Vector2(844, 390)):
		safe.set_override(prof["rect"], Vector2(844, 390))
		await frames(1)
		hud._apply_layout()
		fh.queue_redraw()
		tc._layout()
		await frames(3)
		var sr: Rect2 = safe.rect_for(Vector2(844, 390))
		var pr: Rect2 = fh._top_rects()["pause"]
		check(pr.size.x >= 43.9 and pr.size.y >= 43.9, "HUD pause target >=44 at %s: %s" % [str(prof["id"]), str(pr.size)])
		check(sr.grow(0.6).encloses(pr), "HUD pause target inside safe area at %s: %s" % [str(prof["id"]), str(pr)])
		var tp = tc.get_control("BtnPause")
		check(tp != null, "touch Pause control exists")
		if tp != null:
			var tr: Rect2 = (tp as Control).get_global_rect()
			check(tr.size.x >= 43.9 and tr.size.y >= 43.9, "touch Pause target >=44 at %s: %s" % [str(prof["id"]), str(tr.size)])
			check(sr.grow(0.6).encloses(tr), "touch Pause target inside safe area at %s: %s" % [str(prof["id"]), str(tr)])
		for item in fh.text_items:
			var it: Dictionary = item
			check(int(it.get("px", 0)) >= 12, "HUD drawn text >=12 px at %s: '%s' px=%s" % [str(prof["id"]), str(it.get("text", "")), str(it.get("px", 0))])
	safe.clear_override()

func _check_seam_and_routes() -> void:
	var sky := FileAccess.get_file_as_string("res://assets/atmosphere.gdshader")
	var ground := FileAccess.get_file_as_string("res://assets/ground.gdshader")
	var theme := FileAccess.get_file_as_string("res://scripts/planet_theme.gd")
	check(sky.contains("vec3 seam_below = mix(horizon_color, haze_color, 0.5);"), "sky below-horizon seam uses horizon + haze 0.5")
	check(sky.contains("seam_below = mix(seam_below, space_horizon, smoothstep(0.10, 0.001, rel));"), "sky seam follows altitude density to space horizon")
	check(sky.contains("col = mix(col, seam_below, smoothstep(0.0, 0.18, -elev));"), "sky seam keeps the soft 0.18 rad below-horizon band")
	check(not sky.contains("vec3(0.01, 0.02, 0.04)"), "sky default is no longer the dark navy wedge colour")
	check(ground.contains("mix(sky_horizon_color, haze_color, 0.5)"), "ground far sea uses the same horizon + haze 0.5 seam")
	check(theme.contains("sky_horizon.lerp(t.sky_haze, 0.5)"), "theme below_color uses the same seam colour")
	check(sky.count("float limb = exp(-up * 190.0);") == 1 and sky.find("seam_below = mix(seam_below, space_horizon") > sky.find("float limb = exp(-up * 190.0);") and sky.find("col = mix(col, seam_below") > sky.find("col += rim_color * limb"), "below-horizon seam mix comes after the limb glow so the sky lands on the ground colour")
	var menu_src := FileAccess.get_file_as_string("res://scripts/menu_controller.gd")
	var hud_src := FileAccess.get_file_as_string("res://scripts/hud_controller.gd")
	check(not menu_src.contains("preload(\"res://scripts/ui_kit/aether_mission_control.gd\")"), "menu controller does not preload Mission Control")
	check(not menu_src.contains("preload(\"res://scripts/ui_kit/aether_launch_sheet.gd\")"), "menu controller does not preload Launch Sheet")
	check(not menu_src.contains("preload(\"res://scripts/hangar_editor.gd\")"), "menu controller does not preload the old 3D hangar editor")
	check(not hud_src.contains("preload(\"res://scripts/orbit_map.gd\")"), "HUD controller does not preload the orbital map")
	for path in ["res://scripts/ui_kit/aether_mission_control.gd", "res://scripts/ui_kit/aether_launch_sheet.gd", "res://scripts/hangar_editor.gd", "res://scripts/hangar_scene.gd", "res://scripts/orbit_map.gd"]:
		check(FileAccess.file_exists(path), "old unwired source file still kept: " + path)
	check(menu._mission_control == null or not menu._mission_control.visible, "Mission Control is not active on the production title path")
	check(menu._launch_sheet == null or not menu._launch_sheet.visible, "Launch Sheet is not active on the production path")
	check(hud.orbit_map == null, "orbital map is not created in production flight")
	check(hud.map_layer == null, "no map layer is created in production HUD")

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
	_check_repair_model()
	_check_seam_and_routes()
	# Open the 2D hangar directly from the production menu path.
	menu.show_title(true)
	await frames(4)
	menu._open_hangar_2d()
	await frames(4)
	var h = menu._hangar_2d
	check(h != null and h.visible, "2D hangar opens from production route")
	await _check_advanced(h)
	# Start choice storage: separate from design and save.cfg.
	var save_before: Dictionary = SaveStore.load_data().duplicate(true)
	var d = Design.default_design()
	check(not d.to_dict().has("start_choice") and not d.to_dict().has("start"), "rocket design has no start choice field")
	Model.save_start_choice(Model.START_FIRST)
	check(Model.load_start_choice() == Model.START_FIRST, "start choice persists in its own config")
	Model.save_start_choice(Model.START_EMPTY)
	check(Model.load_start_choice() == Model.START_EMPTY, "empty pad remains the default choice")
	SaveStore.reload_data()
	check(SaveStore.load_data() == save_before, "start choice writes do not alter save data")
	# Existing v4 profile: a complete saved design still opens unchanged when start choice is First Rocket.
	reset_state()
	var old_design = Design.default_design()
	old_design.design_name = "Existing V4"
	old_design.booster_engine_id = "titan_cluster"
	old_design.booster_tank_id = "heavy_1300"
	SaveStore.save_design(old_design)
	var raw_data: Dictionary = SaveStore.load_data().duplicate(true)
	raw_data["selected_rocket_name"] = "Existing V4"
	raw_data["version"] = 4
	SaveStore.save_data(raw_data)
	Model.save_start_choice(Model.START_FIRST)
	var before_v4: Dictionary = SaveStore.load_data().duplicate(true)
	menu._open_hangar_2d()
	await frames(3)
	check(str(h.model.design.design_name) == "Existing V4", "existing saved design still loads with start choice First Rocket")
	check(not h.model.design.to_dict().has("start_choice"), "start choice never enters design fields")
	SaveStore.reload_data()
	check(SaveStore.load_data() == before_v4, "opening an existing v4 profile does not change or lose save data")
	# Empty pad variant: real taps through Flight Check and launch.
	reset_state()
	Model.save_start_choice(Model.START_EMPTY)
	menu._open_hangar_2d()
	await frames(3)
	check(str(h.model.design.booster_engine_id) == "" and str(h.model.design.nose_id) == "", "empty pad variant opens with an empty pad")
	h._on_action_pressed()
	await frames(1)
	h._on_card_pressed(0)
	await frames(1)
	h._on_slot_pressed("tank")
	await frames(1)
	h._on_card_pressed(1)
	await frames(1)
	h._on_slot_pressed("nose")
	await frames(1)
	h._on_card_pressed(0)
	await frames(1)
	check(bool(h.model.readout().ready), "empty pad variant becomes ready with real parts")
	var empty_ready := await _launch_current(h)
	check(empty_ready, "empty pad variant launches through Flight Check")
	check(gm.get_rocket_design().booster_engine_id == "raptor_cluster", "empty pad launch carries the real design")
	if bool(gm.is_game_active):
		gm.return_to_menu()
		await frames(5)
	# First Rocket variant: all four slots filled, ready, launch through Flight Check.
	reset_state()
	Model.save_start_choice(Model.START_FIRST)
	menu.show_title(true)
	await frames(3)
	menu._open_hangar_2d()
	await frames(3)
	check(str(h.model.design.booster_engine_id) != "" and str(h.model.design.booster_tank_id) != "" and str(h.model.design.nose_id) != "" and str(h.model.design.fins_id) != "", "First Rocket starts with all four slots filled from real catalog parts")
	check(bool(h.model.readout().ready), "First Rocket is ready for Earth Orbit")
	var first_ready := await _launch_current(h)
	check(first_ready, "First Rocket variant launches through Flight Check")
	# Flight HUD and Pause minimums after the real flight is active.
	await frames(4)
	await _check_flight_minimums()
	# Finish cleanly and restore default empty choice for later test scripts.
	Model.save_start_choice(Model.START_EMPTY)
	if bool(gm.is_game_active):
		gm.return_to_menu()
		await frames(4)
	safe.clear_override()
	main.queue_free()
	await frames(3)
	print("ROUND49_ROUND_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
