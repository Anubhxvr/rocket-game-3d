extends SceneTree
## Round 28 checks: hangar editor model (snap hysteresis, coaxial slot placement,
## variant swap, tank finish persistence in save v4, undo, specs numbers) and
## editor UI wiring (3D scene, part panel, options sheet, drag ghost, colour
## strip tanks only, specs card, 844x390 / 1280x720 / 1565x720 layout).

const Model = preload("res://scripts/hangar_editor_model.gd")
const HangarEditorCode = preload("res://scripts/hangar_editor.gd")
const Store = preload("res://scripts/craft_store.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const Design = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const SceneScript = preload("res://scripts/hangar_scene.gd")
const UiDepth = preload("res://scripts/ui_depth.gd")

class FakeGM extends RefCounted:
	var design = null
	var used: int = 0
	func get_rocket_design():
		return design
	func set_rocket_design(d) -> void:
		design = d
		used += 1

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R28_CHECK: " + msg)
	return ok

func near(a: float, b: float, tol: float = 1e-5) -> bool:
	return absf(a - b) <= tol * maxf(1.0, maxf(absf(a), absf(b)))

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _rect_in(rect: Rect2, vp: Vector2, label: String) -> void:
	check(rect.size.x > 0.0 and rect.size.y > 0.0, label + " has zero size")
	check(rect.position.x >= -1.0 and rect.position.y >= -1.0, label + " starts outside viewport: " + str(rect))
	check(rect.position.x + rect.size.x <= vp.x + 1.5 and rect.position.y + rect.size.y <= vp.y + 1.5, label + " ends outside viewport: " + str(rect))

func _overlaps(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and a.end.x > b.position.x + 0.5 and a.position.y < b.end.y - 0.5 and a.end.y > b.position.y + 0.5

func run() -> void:
	_test_model()
	_test_save_v4()
	_test_specs_and_undo()
	await _test_ui()
	await _test_usability_844()
	_test_layouts()
	print("ROUND28_HANGAR_EDITOR_CHECKS: %d checks, %d failures" % [checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)

func _test_model() -> void:
	var cand := [Vector2(100, 100), Vector2(300, 100)]
	var s0: Dictionary = Model.snap_step(cand, Vector2(175, 100), -1, 0)
	check(int(s0.index) == 0 and str(s0.action) == "attract", "80 px attract must choose first node")
	var s_free: Dictionary = Model.snap_step(cand, Vector2(180, 220), -1, 0)
	check(int(s_free.index) == -1 and str(s_free.action) == "none", "outside 80 px must stay free")
	var s_hold: Dictionary = Model.snap_step(cand, Vector2(120, 100), 0, 0)
	check(int(s_hold.index) == 0 and str(s_hold.action) == "hold", "active node must hold inside release radius")
	# 130 px from node 0 is inside 136 px release; node 1 is 70 px away (< 97.5 = 25% closer).
	var p_switch := Vector2(230, 100)
	var h1: Dictionary = Model.snap_step(cand, p_switch, 0, 0)
	var h2: Dictionary = Model.snap_step(cand, p_switch, 0, int(h1.frames))
	var h3: Dictionary = Model.snap_step(cand, p_switch, 0, int(h2.frames))
	check(int(h1.index) == 0 and int(h2.index) == 0 and str(h1.action) == "hold", "switch must wait 3 frames")
	check(int(h3.index) == 1 and str(h3.action) == "switch", "switch must happen after 3 closer frames")
	# Active node beyond 136 px releases; outside attract stays free.
	var rel: Dictionary = Model.snap_step(cand, Vector2(215, 220), 0, 0)
	check(int(rel.index) == -1 and str(rel.action) == "release", "136 px release must free the ghost")
	check(near(Model.attract_world_radius(80.0, 100.0, 390.0, 100.0), 80.0 * 100.0 / 390.0), "world snap radius formula")
	check(near(Model.attract_world_radius(80.0, 100.0, 390.0, 1.0), 0.75), "world snap radius capped at 75% of diameter")
	var ray_pt: Vector3 = Model.ray_plane_point(Vector3(0, 5, 10), Vector3(0, 0, -1), 0.0)
	check(ray_pt.is_equal_approx(Vector3(0, 5, 0)), "mouse ray plane intersection")

	var m := Model.new(Design.default_design())
	check(Model.CHIPS.size() == 4, "four category chips")
	check(Model.finish_ids().size() == 10, "ten tank finishes")
	check(Model.parts_for_family("booster_engine").size() == 8, "booster engine family lists 8 catalog parts")
	check(Model.parts_for_family("ship_tank").size() == 6, "ship tank family lists 6 catalog parts")
	check(m.design.booster_engine_id == "raptor_cluster", "model seeds from design")
	# Dragging a ship tank variant onto the ship engine attach snaps to ship_tank.
	var r1: Dictionary = m.place_at_slot("ship_tank", "long_600")
	check(bool(r1.ok) and bool(r1.changed) and m.design.ship_tank_id == "long_600", "snap placement into ship_tank slot")
	var r2: Dictionary = m.place_at_slot("ship_tank", "raptor_cluster")
	check(not bool(r2.ok), "engine part must not fit a tank attach point")
	# Variant swap on same slot is one undo step.
	var before: String = m.design.booster_engine_id
	var r3: Dictionary = m.swap_variant("booster_engine", "merlin_heavy")
	check(bool(r3.ok) and m.design.booster_engine_id == "merlin_heavy", "variant swap updates booster engine")
	check(m.variant_delta("booster_engine", "merlin_heavy").contains("MN thrust"), "engine variant delta shows thrust")
	check(m.variant_delta("booster_tank", "heavy_1300").contains("t fuel"), "tank variant delta shows fuel")
	# Tanks only get finishes; engines reject.
	check(not m.set_tank_finish("booster_engine", "gold_foil"), "engine must never take a finish")
	check(m.set_tank_finish("booster_tank", "gold_foil"), "booster tank takes finish")
	check(m.finish_for_slot("booster_tank") == "gold_foil" and m.is_tank_selected(), "tank finish and colour strip state")
	m.selected_slot = "booster_engine"
	check(not m.is_tank_selected() and m.finish_for_slot("booster_engine") == "", "engine selection shows no colour")
	# Undo restores the previous finish, then the previous engine variant.
	m.selected_slot = "booster_tank"
	check(m.set_tank_finish("booster_tank", "checker_band"), "second finish")
	check(m.undo() and m.finish_for_slot("booster_tank") == "gold_foil", "undo restores previous finish")
	check(m.undo() and m.finish_for_slot("booster_tank") == "polar_white", "undo removes finish change")
	check(m.undo() and m.design.booster_engine_id == before, "undo restores swapped engine variant")
	m.selected_slot = "ship_tank"
	check(m.remove_selected() and m.design.ship_tank_id == "", "remove clears selected slot")
	check(m.undo() and m.design.ship_tank_id == "long_600", "undo restores removed tank")

func _test_save_v4() -> void:
	var m := Model.new(Design.default_design())
	m.place_at_slot("ship_tank", "long_600")
	m.set_tank_finish("booster_tank", "insulation_orange")
	m.set_tank_finish("ship_tank", "checker_band")
	var d: Dictionary = m.design.to_dict()
	check(d.get("booster_finish", "") == "insulation_orange" and d.get("ship_finish", "") == "checker_band", "design dict has both finishes")
	var sanc: Dictionary = SaveStore.sanitize_design(d, "Round28 Finish")
	check(sanc.get("booster_finish", "") == "insulation_orange", "SaveStore sanitize keeps booster finish")
	check(sanc.get("ship_finish", "") == "checker_band", "SaveStore sanitize keeps ship finish")
	var bad: Dictionary = SaveStore.sanitize_design({"booster_finish": "not_a_finish"}, "Bad")
	check(not bad.has("booster_finish"), "unknown finish is dropped")
	var back: RocketDesign = Design.from_dict(d)
	check(back.booster_finish == "insulation_orange" and back.ship_finish == "checker_band", "RocketDesign round-trip keeps finishes")
	# Save path used by the editor writes save.cfg designs and rockets.cfg mirror.
	var save_name := "Round28 Finish Check"
	var saved: RocketDesign = Design.from_dict(d)
	saved.design_name = save_name
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	check(SaveStore.save_design(saved), "SaveStore.save_design accepts design")
	var found := false
	for row in SaveStore.design_dicts():
		if str(row.get("design_name", "")) == save_name:
			found = str(row.get("ship_finish", "")) == "checker_band" and str(row.get("booster_tank_id", "")) == "standard_850"
	check(found, "saved design list keeps tank finish")
	# Craft save v4 design whitelist and per-part finish.
	var craft := Store.sanitize_craft({
		"id": "c_0042", "name": "Finish Craft", "design": d,
		"parts": [
			{"type": "ship_tank", "variant": "long_600", "finish": "checker_band"},
			{"type": "ship_engine", "variant": "vector_3", "finish": "gold_foil"},
		],
	})
	check(str((craft.get("design", {}) as Dictionary).get("booster_finish", "")) == "insulation_orange", "save v4 design keeps booster finish")
	check(str((craft.get("design", {}) as Dictionary).get("ship_finish", "")) == "checker_band", "save v4 design keeps ship finish")
	var parts: Array = craft.get("parts", [])
	check(parts.size() == 2 and str((parts[0] as Dictionary).get("finish", "")) == "checker_band", "save v4 tank part keeps finish")
	check(not (parts[1] as Dictionary).has("finish"), "save v4 engine part drops finish")
	var roundtrip: Dictionary = Store.sanitize_craft(JSON.parse_string(JSON.stringify(craft)))
	check(str((roundtrip.get("design", {}) as Dictionary).get("ship_finish", "")) == "checker_band", "save v4 JSON round-trip keeps finish")
	check(SaveStore.VERSION == 3, "save.cfg stays version 3")

func _test_specs_and_undo() -> void:
	var m := Model.new(Design.default_design())
	m.selected_slot = "booster_engine"
	var sp: Dictionary = m.specs_for_selected()
	var eng: Dictionary = Catalog.get_part("booster_engine", "raptor_cluster")
	check(str(sp.title) == str(eng.name), "specs title is selected engine")
	check(near(float(sp.dry_mass_t), float(eng.mass_kg) / 1000.0), "specs dry mass matches catalog")
	check(near(float(sp.thrust_mn), float(eng.thrust_n) / 1.0e6), "specs thrust matches catalog")
	check(near(float(sp.isp_s), float(eng.isp_s)), "specs Isp matches catalog")
	check(near(float(sp.stack_wet_t), float(m.design.stack_wet_mass_kg()) / 1000.0), "specs stack wet mass matches design")
	check(str(sp.hint).contains("TWR") and str(sp.hint).contains("Earth"), "engine specs has one computed TWR hint")
	m.selected_slot = "booster_tank"
	var tsp: Dictionary = m.specs_for_selected()
	var tank: Dictionary = Catalog.get_part("booster_tank", "standard_850")
	check(near(float(tsp.propellant_t), float(tank.propellant_kg) / 1000.0), "tank specs propellant matches catalog")
	check(near(float(tsp.wet_mass_t), (float(tank.mass_kg) + float(tank.propellant_kg)) / 1000.0), "tank specs wet mass matches catalog")
	check(str(tsp.hint).contains("propellant"), "tank specs has a computed fuel hint")

func _test_ui() -> void:
	var gm := FakeGM.new()
	gm.design = Design.default_design()
	var ed = HangarEditorCode.new()
	root.add_child(ed)
	ed.setup(gm)
	ed.open_editor()
	await _frames(3)
	check(ed.visible, "editor opens visible")
	check(ed.scene != null and ed.scene.get_node_or_null("BuildPad") != null, "3D build pad exists")
	check(ed.scene.get_node_or_null("LaunchSite/ChopstickA") != null and ed.scene.get_node_or_null("LaunchSite/LaunchSite") == null, "launch tower chopsticks exist")
	check(ed.scene.get_node_or_null("LaunchSite/Apron") != null and ed.scene.get_node_or_null("LaunchSite/CrewArm") != null, "launch pad, apron and crew arm exist")
	check(ed.scene.rocket != null and ed.scene.get_node_or_null("DragGhost") != null, "3D rocket and drag ghost exist")
	check(ed.scene.get_node_or_null("AttachRing_booster_tank") != null, "coaxial attach ring exists")
	check(ed.chip_buttons.size() == 4, "UI has four category chips")
	check((ed.chip_buttons["engines"] as Button).text == "Engines", "Engines chip label")
	check(ed.tile_buttons.has("booster_engine") and ed.tile_buttons.has("ship_engine"), "Engines chip shows 2 engine tiles")
	(ed.chip_buttons["tanks"] as Button).pressed.emit()
	await _frames(1)
	check(ed.tile_buttons.has("booster_tank") and ed.tile_buttons.has("ship_tank"), "Tanks chip shows 2 tank tiles")
	var tile := ed.tile_buttons["booster_tank"] as Button
	check(tile.custom_minimum_size.x >= 64.0 and tile.custom_minimum_size.y >= 64.0, "tile is at least 68x64")
	check(tile.get_parent().get_node_or_null("BtnTileMenu") != null, "tile has a 3-line options button")
	var icon := tile.find_child("Icon", true, false) as TextureRect
	check(icon != null and icon.texture != null, "tile has a rendered icon")
	check((tile.find_child("Role", true, false) as Label).text == "STAGE 1 TANK", "tile shows role text")
	# Three-line button opens the options sheet with variants and a Drag out grip.
	var menu_btn := tile.get_parent().get_node_or_null("BtnTileMenu") as Button
	menu_btn.pressed.emit()
	await _frames(1)
	check(ed.options_sheet.visible and ed.model.options_family == "booster_tank", "3-line button opens tank options sheet")
	check(ed.variant_rows.size() == 5, "tank options lists all 5 booster tank variants")
	check(ed.btn_drag_grip.is_visible_in_tree() and ed.btn_drag_grip.size.y >= 44.0, "Drag out grip is visible and 44 px high")
	check(ed.grip_label.text.contains("DRAG OUT"), "grip says DRAG OUT")
	var where: Vector2 = ed._vp * Vector2(0.5, 0.55)
	ed._begin_drag("booster_tank", "heavy_1300")
	await _frames(1)
	check(ed.is_dragging() and ed.scene.ghost.visible, "drag shows the 3D ghost")
	check(ed.scene.get_node_or_null("AttachRing_booster_tank").visible, "drag opens attach rings")
	var poses: Dictionary = ed.scene.slot_screen_positions()
	var target: Vector2 = Vector2((poses["booster_tank"] as Vector2).x * ed._vp.x, (poses["booster_tank"] as Vector2).y * ed._vp.y)
	ed._update_drag(target)
	await _frames(1)
	check(ed.get_drag_snap_slot() == "booster_tank", "ghost snaps to booster tank attach point")
	check(ed.scene.ghost_outline.visible, "valid snap shows green outline")
	check(ed.scene.outline_mat.albedo_color.is_equal_approx(Color("3BE07A")), "valid outline is #3BE07A")
	# Pull beyond release radius: ghost frees up.
	ed._update_drag(Vector2(10, 10))
	check(not ed.scene.ghost_outline.visible, "pulled ghost shows free state without outline")
	# Drop on target places the variant.
	ed._update_drag(target)
	ed._finish_drag(target)
	await _frames(2)
	check(not ed.is_dragging() and ed.model.design.booster_tank_id == "heavy_1300", "drop on attach point places tank variant")
	check(not ed.scene.ghost.visible, "ghost hides after valid drop")
	# Invalid drop returns the ghost and leaves the design unchanged.
	var before_tank: String = ed.model.design.booster_tank_id
	ed._begin_drag("booster_tank", "scout_400")
	ed._update_drag(Vector2(10, 10))
	ed._finish_drag(Vector2(10, 10))
	await _frames(2)
	check(ed.model.design.booster_tank_id == before_tank, "invalid drop is a no-op")
	# Tank finish lives inside the specs panel (Round 29 one-panel model).
	ed._select_slot("booster_tank")
	ed.model.options_family = ""
	ed._refresh_all()
	await _frames(1)
	check(ed.specs_card.visible and ed.specs_finish_panel.visible, "tank finishes show inside the specs panel")
	check(ed.finish_buttons.size() == 10, "specs panel has ten finishes")
	(ed.finish_buttons["insulation_orange"] as Button).pressed.emit()
	await _frames(1)
	check(ed.model.design.booster_finish == "insulation_orange", "finish button changes tank finish")
	# Selecting an engine hides the tank finish block; right-click / hold and visible SPECS both work.
	ed._select_slot("booster_engine")
	ed._refresh_all()
	await _frames(1)
	check(not ed.specs_finish_panel.visible, "engine specs never show tank finishes")
	check(ed.btn_specs.is_visible_in_tree() and ed.btn_specs.size.x >= 44.0, "SPECS has a visible control")
	ed.btn_specs.pressed.emit()
	await _frames(1)
	check(ed.specs_card.visible, "SPECS button opens specs card")
	check((ed.specs_labels["isp"] as Dictionary)["value"].text == "330 s", "specs card shows engine Isp")
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ed._on_hotspot_gui(ev, "booster_tank")
	await _frames(1)
	check(ed.specs_card.visible and ed.specs_finish_panel.visible and ed.model.selected_slot == "booster_tank", "right-click shortcut opens tank specs with finishes")

	ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ed._on_hotspot_gui(ev, "booster_engine")
	await _frames(1)
	check(ed.specs_card.visible and ed.model.selected_slot == "booster_engine", "right-click shortcut opens engine specs")
	# Long press 450 ms: simulated without waiting wall clock.
	ed._on_hotspot_down("booster_tank")
	ed._hold_ms = 400.0
	ed._process(0.001)
	check(ed.model.selected_slot == "booster_engine", "long press does not fire before 450 ms")
	ed._hold_ms = 450.0
	ed._process(0.001)
	check(ed._hold_fired and ed.model.selected_slot == "booster_tank", "long press fires at 450 ms")
	ed._on_hotspot_up("booster_tank")
	# Undo and remove are visible top-bar controls.
	check(ed.btn_undo.is_visible_in_tree() and not ed.btn_undo.disabled, "Undo is visible and enabled after edits")
	ed.btn_undo.pressed.emit()
	await _frames(1)
	check(ed.model.finish_for_slot("booster_tank") != "insulation_orange", "Undo button reverts finish")
	ed._select_slot("nose")
	ed._refresh_all()
	ed.btn_remove.pressed.emit()
	await _frames(1)
	check(ed.model.design.nose_id == "", "Remove button removes selected part")
	ed.btn_undo.pressed.emit()
	await _frames(1)
	check(ed.model.design.nose_id != "", "Undo button restores removed part")
	# Layout sizes: 844x390, 1280x720, 1565x720; right zone and actions fit.
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		ed.apply_layout(sz)
		await _frames(1)
		var rects: Dictionary = ed.get_layout_rects()
		_rect_in(rects["part_panel"], sz, "part panel " + str(sz))
		_rect_in(rects["hint"], sz, "hint bar " + str(sz))
		ed._on_tile_menu_pressed("booster_tank")
		await _frames(1)
		rects = ed.get_layout_rects()
		_rect_in(rects["options"], sz, "options sheet " + str(sz))
		ed._on_selected_specs()
		await _frames(1)
		rects = ed.get_layout_rects()
		_rect_in(rects["specs"], sz, "specs card " + str(sz))
		check(ed.specs_finish_panel.visible and not ed.options_sheet.visible, "one panel at a time at " + str(sz))
		check((rects["specs"] as Rect2).encloses(rects["finish"]), "finish block inside specs at " + str(sz))
		# Round 31: the HINT row must stay clear of the finish grid.
		var hint_entry: Dictionary = ed.specs_labels.get("hint", {})
		var specs_hint_lab := hint_entry.get("label") as Label
		var specs_hint_val := hint_entry.get("value") as Label
		check(specs_hint_lab != null and specs_hint_val != null, "specs hint labels exist at " + str(sz))
		if specs_hint_lab != null and specs_hint_val != null:
			var hl_rect := specs_hint_lab.get_global_rect()
			var hv_rect := specs_hint_val.get_global_rect()
			var finish_rect: Rect2 = rects["finish"]
			check(hl_rect.size.y >= 10.0 and hv_rect.size.y >= 24.0, "specs hint row has readable height at " + str(sz) + ": " + str([hl_rect, hv_rect]))
			check(not _overlaps(hl_rect, finish_rect), "specs HINT label overlaps finish grid at " + str(sz) + ": " + str(hl_rect) + " vs " + str(finish_rect))
			check(not _overlaps(hv_rect, finish_rect), "specs HINT text overlaps finish grid at " + str(sz) + ": " + str(hv_rect) + " vs " + str(finish_rect))
			check((rects["specs"] as Rect2).encloses(hv_rect), "specs HINT text stays inside specs card at " + str(sz) + ": " + str(hv_rect))
		for b in ed.visible_action_buttons():
			var btn := b as Button
			if btn == ed.btn_sheet_close or btn == ed.btn_specs_close or btn == ed.btn_colour_close or btn == ed.btn_drag_grip or btn in [ed.btn_options, ed.btn_specs, ed.btn_back, ed.btn_undo, ed.btn_remove, ed.btn_save, ed.btn_use]:
				check(btn.size.x >= 44.0 and btn.size.y >= 44.0, "control %s < 44 at %s: %s" % [btn.name, str(sz), str(btn.size)])
	# Use writes the design through GameManager and closes.
	ed._on_use()
	await _frames(2)
	check(gm.used == 1 and not ed.visible, "USE applies design and closes editor")
	ed.queue_free()
	await _frames(2)

func _test_usability_844() -> void:
	# New-player path at 844x390, Simple mode, no instructions: place engine,
	# add tank above it through the 3-line menu + Drag out, change tank colour,
	# open specs. Every step uses a visible control.
	var old_adv: bool = UiDepth.is_advanced()
	UiDepth.set_advanced(false)
	var gm := FakeGM.new()
	gm.design = Design.default_design()
	var ed = HangarEditorCode.new()
	root.add_child(ed)
	ed.setup(gm)
	ed.open_editor()
	await _frames(3)
	ed.apply_layout(Vector2(844, 390))
	await _frames(1)
	# 1. Engines tile -> drag to engine ring.
	(ed.chip_buttons["engines"] as Button).pressed.emit()
	await _frames(1)
	check(ed.tile_buttons.has("booster_engine"), "usability: booster engine tile is visible under Engines")
	ed._on_tile_down("booster_engine")
	ed._drag_pointer = Vector2(80, 180)
	ed._begin_drag("booster_engine", "merlin_heavy")
	var poses: Dictionary = ed.scene.slot_screen_positions()
	var eng_pt := Vector2((poses["booster_engine"] as Vector2).x * 844.0, (poses["booster_engine"] as Vector2).y * 390.0)
	ed._update_drag(eng_pt)
	ed._finish_drag(eng_pt)
	await _frames(1)
	check(ed.model.design.booster_engine_id == "merlin_heavy", "usability: engine placed by drag")
	# 2. Tanks chip -> 3-line button -> variant -> Drag out grip -> tank ring.
	(ed.chip_buttons["tanks"] as Button).pressed.emit()
	await _frames(1)
	var tank_tile := ed.tile_buttons["booster_tank"] as Button
	check(tank_tile != null, "usability: booster tank tile is visible under Tanks")
	(tank_tile.get_parent().get_node_or_null("BtnTileMenu") as Button).pressed.emit()
	await _frames(1)
	check(ed.options_sheet.visible, "usability: 3-line button opens tank options")
	var heavy_row := ed.options_list.find_child("Variant_heavy_1300", true, false) as Button
	check(heavy_row != null, "usability: Heavy Booster Tank row is visible")
	heavy_row.pressed.emit()
	await _frames(1)
	check(ed.model.design.booster_tank_id == "heavy_1300", "usability: variant row swaps tank")
	ed._on_grip_down()
	var tank_pt := Vector2((poses["booster_tank"] as Vector2).x * 844.0, (poses["booster_tank"] as Vector2).y * 390.0)
	ed._update_drag(tank_pt)
	ed._finish_drag(tank_pt)
	await _frames(1)
	check(ed.model.design.booster_tank_id == "heavy_1300" and ed.model.selected_slot == "booster_tank", "usability: tank drag-out places above engine and selects it")
	# 3. Integrated tank finishes in the specs panel -> Gold Foil.
	check(ed.specs_card.visible and ed.specs_finish_panel.visible, "usability: tank finishes appear in the specs panel after placing a tank")
	(ed.finish_buttons["gold_foil"] as Button).pressed.emit()
	await _frames(1)
	check(ed.model.design.booster_finish == "gold_foil", "usability: tank colour changed")
	# 4. Visible SPECS button -> specs card with real tank numbers.
	ed.btn_specs.pressed.emit()
	await _frames(1)
	check(ed.specs_card.visible, "usability: SPECS opens the card")
	check((ed.specs_labels["propellant"] as Dictionary)["value"].text == "1300.0 t", "usability: tank propellant shown in specs")
	for b in [ed.btn_back, ed.btn_save, ed.btn_use, ed.btn_specs]:
		check((b as Button).size.x >= 44.0 and (b as Button).size.y >= 44.0, "usability: visible control >= 44 px: " + str((b as Button).name))
	ed.queue_free()
	await _frames(2)
	UiDepth.set_advanced(old_adv)

func _test_layouts() -> void:
	check(UiDepth.SIMPLE == "simple", "Simple mode helper exists")
	var adv: bool = UiDepth.is_advanced()
	UiDepth.set_advanced(false)
	var m := Model.new(Design.default_design())
	check(m.active_chip == "engines", "model starts on Engines chip")
	UiDepth.set_advanced(adv)
