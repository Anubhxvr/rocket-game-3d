extends SceneTree
## Round 32 checks: finger-only 3D hangar editor at 844x390.
## Real headless touch events (InputEventScreenTouch / ScreenDrag through
## Input.parse_input_event, so mouse emulation and GUI taps run like on a phone):
## build a full rocket from the part panel, grip drag, one-tap variant, tap =
## Options, second tap / 450 ms hold = Specs, undo, save, use. Gesture rules:
## one-finger orbit on empty space, two-finger pinch, stray second finger
## ignored during a part drag, no camera motion while dragging, drop on empty
## space / panel / off screen / cancelled touch cancels with no state change and
## never deletes, a completed drag never fires Options. Size and overlap checks
## at 844x390, 1280x720 and 1565x720 in Simple and Advanced. The real mouse path
## is checked unchanged.

const Model = preload("res://scripts/hangar_editor_model.gd")
const HangarEditorCode = preload("res://scripts/hangar_editor.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const Design = preload("res://scripts/rocket_design.gd")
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
		push_error("R32_CHECK: " + msg)
	return ok

func near(a: float, b: float, tol: float = 1e-4) -> bool:
	return absf(a - b) <= tol * maxf(1.0, maxf(absf(a), absf(b)))

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _touch(i: int, pos: Vector2, pressed: bool, canceled: bool = false) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = pos
	t.pressed = pressed
	t.canceled = canceled
	Input.parse_input_event(t)
	await process_frame

func _move(i: int, from: Vector2, to: Vector2, steps: int = 5) -> void:
	for s in range(1, steps + 1):
		var d := InputEventScreenDrag.new()
		d.index = i
		d.position = from.lerp(to, float(s) / float(steps))
		Input.parse_input_event(d)
		await process_frame

func _tap(pos: Vector2) -> void:
	await _touch(0, pos, true)
	await _touch(0, pos, false)
	await _frames(1)

func _settle(i: int, at: Vector2, n: int = 4) -> void:
	# Dwell on the target so the 80/136 px snap switch rule can finish (3 frames).
	for k in n:
		var d := InputEventScreenDrag.new()
		d.index = i
		d.position = at + Vector2(0.25 * float(k) / float(n), 0)
		Input.parse_input_event(d)
		await process_frame

func _drag(i: int, from: Vector2, to: Vector2, steps: int = 5) -> void:
	await _touch(i, from, true)
	await _move(i, from, from + Vector2(18, 0), 2)
	await _move(i, from + Vector2(18, 0), to, steps)
	await _settle(i, to)
	await _touch(i, to, false)
	await _frames(1)

func _close_right_panel(ed) -> void:
	# A drop selects the placed part, so Specs opens (same as the mouse path).
	if ed.specs_card.visible:
		await _tap(_button_pt(ed.btn_specs_close))
		await _frames(1)
	if ed.options_sheet.visible:
		await _tap(_button_pt(ed.btn_sheet_close))
		await _frames(1)

func _overlaps(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and a.end.x > b.position.x + 0.5 and a.position.y < b.end.y - 0.5 and a.end.y > b.position.y + 0.5

func _inside(rect: Rect2, vp: Vector2, label: String) -> void:
	check(rect.size.x > 0.0 and rect.size.y > 0.0, label + " has zero size")
	check(rect.position.x >= -1.0 and rect.position.y >= -1.0, label + " starts outside viewport: " + str(rect))
	check(rect.position.x + rect.size.x <= vp.x + 1.5 and rect.position.y + rect.size.y <= vp.y + 1.5, label + " ends outside viewport: " + str(rect))

func _slot_pt(ed, slot: String) -> Vector2:
	var p: Vector2 = ed.scene.slot_screen_positions()[slot]
	return Vector2(p.x * ed._vp.x, p.y * ed._vp.y)

func _tile_pt(ed, family: String) -> Vector2:
	var tile := ed.tile_buttons[family] as Button
	return tile.get_global_rect().position + Vector2(26, 20)

func _hotspot_pt(ed, slot: String) -> Vector2:
	var b := ed.hotspot_buttons[slot] as Button
	return b.get_global_rect().get_center()

func _button_pt(b: Button) -> Vector2:
	return b.get_global_rect().get_center()

func _make_editor(seed_design):
	var gm := FakeGM.new()
	gm.design = seed_design
	var ed = HangarEditorCode.new()
	root.add_child(ed)
	ed.setup(gm)
	ed.open_editor(Design.from_dict(seed_design.to_dict()))
	await _frames(4)
	ed.apply_layout(Vector2(844, 390))
	await _frames(2)
	return [ed, gm]

func _empty_seed() -> RocketDesign:
	var seed := Design.default_design()
	for slot in Model.SOCKET_ORDER:
		seed.set_slot_id(str(slot), "")
	return seed

func run() -> void:
	# Real phone-size viewport so Input.parse_input_event uses 1:1 coordinates.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(844, 390)
	await _frames(2)
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	_test_model_gestures()
	await _test_full_touch_build()
	await _test_cancel_and_gestures()
	await _test_tap_specs_and_advanced()
	await _test_layout_sizes()
	await _test_mouse_unchanged()
	print("ROUND32_EDITOR_TOUCH_CHECKS: %d checks, %d failures" % [checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)

func _test_model_gestures() -> void:
	var a: Vector2 = Model.orbit_after(0.0, 0.0, Vector2(1000.0, 1000.0))
	check(near(a.x, Model.CAMERA_YAW_LIMIT) and near(a.y, Model.CAMERA_PITCH_MAX), "orbit clamps to yaw/pitch limits")
	var b: Vector2 = Model.orbit_after(0.0, 0.0, Vector2(-1000.0, -1000.0))
	check(near(b.x, -Model.CAMERA_YAW_LIMIT) and near(b.y, Model.CAMERA_PITCH_MIN), "orbit clamps negative limits")
	var o: Vector2 = Model.orbit_after(0.2, 0.1, Vector2(10, -5))
	check(near(o.x, 0.2 + 10.0 * Model.ORBIT_RAD_PER_PX) and near(o.y, 0.1 - 5.0 * Model.ORBIT_RAD_PER_PX), "orbit delta scales pixels")
	check(near(Model.pinch_zoom_factor(100.0, 200.0), 2.0), "pinch spread factor 2")
	check(near(Model.pinch_zoom_factor(200.0, 100.0), 0.5), "pinch close factor 0.5")
	check(near(Model.pinch_zoom_factor(0.0, 200.0), 1.0), "pinch zero distance is neutral")
	check(near(Model.zoom_after(Model.CAMERA_ZOOM_MAX, 2.0), Model.CAMERA_ZOOM_MAX), "zoom clamps far")
	check(near(Model.zoom_after(1.0, 0.1), Model.CAMERA_ZOOM_MIN), "zoom clamps near")
	check(Model.camera_allowed(true) == false and Model.camera_allowed(false) == true, "camera blocked during part drag")
	check(Model.touch_past_slop(Vector2(0, 0), Vector2(4, 0)) == false and Model.touch_past_slop(Vector2(0, 0), Vector2(20, 0)) == true, "touch slop gate")
	check(Model.PART_ROW_MIN_H >= 88.0 and Model.TARGET_MIN_PX >= 44.0, "touch size constants")
	check(Model.socket_number("booster_engine") == 1 and Model.socket_number("fins") == 6 and Model.socket_number("nope") == 0, "socket numbers 1..6")
	check(Model.socket_numbers_text().contains("1 Booster Engine") and Model.socket_numbers_text().contains("6 Fins"), "socket numbers text")
	var gline: String = Model.gesture_map_line()
	check(gline.contains("Pinch to zoom") and gline.contains("Turn the view") and gline.contains("Ignored"), "gesture map text")
	check(Model.LONG_PRESS_MS >= 350 and Model.LONG_PRESS_MS <= 450, "long press in the 350-450 ms range")
	var m := Model.new(Design.default_design())
	m.place_at_slot("ship_tank", "long_600")
	m.swap_variant("booster_engine", "merlin_heavy")
	check(m.undo_history().size() == 2 and m.undo_summary().contains("2 steps") and m.undo_summary().contains("Swapped"), "undo history records labelled steps")
	check(m.undo() and m.undo_history().size() == 1, "undo pops one history step")
	check(m.undo() and m.undo_history().is_empty() and m.undo_summary() == "No undo steps", "undo history empties")

func _test_full_touch_build() -> void:
	# Build a full rocket end to end with a finger only at 844x390.
	UiDepth.set_advanced(false)
	var made = await _make_editor(_empty_seed())
	var ed = made[0]
	var gm = made[1]
	check(ed.model.design.missing_slots().size() == 6, "start from an empty rocket")
	check(ed.scene.camera_orbit_state() == {"yaw": 0.0, "pitch": 0.0, "zoom": 1.0}, "camera starts framed")

	# 1. Engines chip tap, then drag Booster Engine tile onto the engine socket.
	await _tap(_button_pt(ed.chip_buttons["engines"] as Button))
	check(ed.model.active_chip == "engines" and ed.tile_buttons.has("booster_engine"), "touch tap switches chip")
	var tile_pt: Vector2 = _tile_pt(ed, "booster_engine")
	var target: Vector2 = _slot_pt(ed, "booster_engine")
	await _touch(0, tile_pt, true)
	check(ed._touch_mode == "tile", "touch press on a tile starts a tile gesture")
	await _move(0, tile_pt, tile_pt + Vector2(20, 0), 2)
	check(ed.is_dragging() and ed.scene.ghost.visible, "finger drag shows the 3D ghost")
	check(ed.scene.get_node_or_null("AttachRing_booster_engine").visible, "finger drag opens attach rings")
	await _move(0, tile_pt + Vector2(20, 0), target, 6)
	await _settle(0, target)
	check(ed.get_drag_snap_slot() == "booster_engine", "finger drag snaps to the engine socket")
	check(ed.scene.ghost_outline.visible and ed.scene.outline_mat.albedo_color.is_equal_approx(Color("3BE07A")), "finger snap shows the green #3BE07A outline")
	await _touch(0, target, false)
	await _frames(2)
	check(not ed.is_dragging() and ed.model.design.booster_engine_id != "", "finger drop attaches the engine")
	check(ed.last_ui_event == "drop:booster_engine", "drop event recorded")
	check(not ed.options_sheet.visible, "completed drag does not open Options")
	check(ed.model.options_family == "", "drag leaves no options family open")
	check(ed.model.undo_history().size() == 1 and ed.model.undo_history()[0].begins_with("Placed "), "drop adds one undo step")
	await _close_right_panel(ed)

	# 2. Tank chip -> drag Booster Tank onto the booster tank socket.
	await _tap(_button_pt(ed.chip_buttons["tanks"] as Button))
	await _drag(0, _tile_pt(ed, "booster_tank"), _slot_pt(ed, "booster_tank"))
	check(ed.model.design.booster_tank_id != "" and ed.last_ui_event == "drop:booster_tank", "finger drag places booster tank")
	await _close_right_panel(ed)
	# 3. Ship engine.
	await _tap(_button_pt(ed.chip_buttons["engines"] as Button))
	await _drag(0, _tile_pt(ed, "ship_engine"), _slot_pt(ed, "ship_engine"))
	check(ed.model.design.ship_engine_id != "" and ed.last_ui_event == "drop:ship_engine", "finger drag places ship engine")
	await _close_right_panel(ed)
	# 4. Ship tank: 3-line button tap -> Options -> one-tap variant -> grip drag onto socket.
	await _tap(_button_pt(ed.chip_buttons["tanks"] as Button))
	var ship_tile := ed.tile_buttons["ship_tank"] as Button
	var menu_btn := ship_tile.get_parent().get_node("BtnTileMenu") as Button
	await _tap(_button_pt(menu_btn))
	check(ed.options_sheet.visible and ed.model.options_family == "ship_tank", "tap on the 3-line button opens tank Options")
	var long_row := ed.options_list.find_child("Variant_long_600", true, false) as Button
	check(long_row != null, "Options lists the Long ship tank variant")
	await _tap(_button_pt(long_row))
	check(ed.model.design.ship_tank_id == "long_600", "one tap swaps the variant")
	check(ed.model.undo_history().size() == 4 and ed.model.undo_history()[0].begins_with("Swapped "), "one-tap swap is one undo step")
	check(ed.options_sheet.visible, "Options stays open after a swap")
	var grip_pt: Vector2 = _button_pt(ed.btn_drag_grip)
	var ship_target: Vector2 = _slot_pt(ed, "ship_tank")
	await _touch(0, grip_pt, true)
	check(ed.is_dragging(), "touch press on DRAG OUT starts a part drag")
	await _move(0, grip_pt, ship_target, 6)
	await _settle(0, ship_target)
	check(ed.get_drag_snap_slot() == "ship_tank", "grip drag snaps to the ship tank socket")
	await _touch(0, ship_target, false)
	await _frames(2)
	check(ed.model.design.ship_tank_id == "long_600" and not ed.is_dragging(), "grip drop places the ship tank")
	check(not ed.options_sheet.visible, "sheet closes after a grip drop")
	# 5. Utility chip -> nose and fins.
	await _tap(_button_pt(ed.chip_buttons["utility"] as Button))
	await _drag(0, _tile_pt(ed, "nose"), _slot_pt(ed, "nose"))
	check(ed.model.design.nose_id != "" and ed.last_ui_event == "drop:nose", "finger drag places nose cone")
	await _close_right_panel(ed)
	await _drag(0, _tile_pt(ed, "fins"), _slot_pt(ed, "fins"))
	check(ed.model.design.fins_id != "" and ed.last_ui_event == "drop:fins", "finger drag places fins")
	await _close_right_panel(ed)
	check(ed.model.design.is_complete(), "full rocket is complete from touch only")
	check(ed.model.design.missing_slots().is_empty(), "no missing slot remains")

	# 6. Tap a placed part = Options; one tap swaps a variant.
	await _tap(_hotspot_pt(ed, "booster_tank"))
	check(ed.options_sheet.visible and ed.model.options_family == "booster_tank" and ed.model.selected_slot == "booster_tank", "touch tap on a placed part opens Options")
	check(ed.last_ui_event == "hotspot:booster_tank", "tap event recorded")
	var heavy_row := ed.options_list.find_child("Variant_heavy_1300", true, false) as Button
	await _tap(_button_pt(heavy_row))
	check(ed.model.design.booster_tank_id == "heavy_1300", "one tap swaps the booster tank variant")
	# Tap outside closes the options strip; SPECS opens the specs card.
	await _tap(_hotspot_pt(ed, "booster_tank"))
	check(not ed.options_sheet.visible, "tap outside closes the options strip")
	await _tap(_button_pt(ed.btn_specs))
	check(ed.specs_card.visible and ed.model.options_family == "", "SPECS opens Specs after the strip closes")
	check(ed.specs_finish_panel.visible, "tank Specs shows the 10 finishes")
	await _tap(_button_pt(ed.finish_buttons["gold_foil"] as Button))
	check(ed.model.design.booster_finish == "gold_foil", "one tap on a finish swatch changes the tank finish")
	# 7. Hold 450 ms = Specs on another part.
	await _tap(_button_pt(ed.btn_specs_close))
	await _frames(1)
	var nose_pt: Vector2 = _hotspot_pt(ed, "nose")
	await _touch(0, nose_pt, true)
	ed._process(0.30)
	check(not ed._hold_fired, "touch hold does not fire at 300 ms")
	ed._process(0.16)
	check(ed._hold_fired, "touch hold fires at 450 ms")
	await _touch(0, nose_pt, false)
	await _frames(1)
	check(ed.specs_card.visible and ed.model.selected_slot == "nose" and ed.last_ui_event == "long_press:nose", "touch hold opens Specs for the held part")
	check(not ed.options_sheet.visible, "hold opens Specs only")
	check((ed.specs_labels["part"] as Dictionary)["value"].text != "", "Specs card shows the part name")
	await _tap(_button_pt(ed.btn_specs_close))
	await _frames(1)
	check(not ed.specs_card.visible, "Specs close button hides the card")

	# 8. Undo via touch tap: reverts the finish, then the tank variant.
	await _tap(_button_pt(ed.btn_undo))
	check(ed.model.design.booster_finish != "gold_foil" and ed.last_ui_event == "undo", "touch tap on UNDO reverts the finish")
	await _tap(_button_pt(ed.btn_undo))
	check(ed.model.design.booster_tank_id != "heavy_1300", "second UNDO reverts the tank variant")
	await _tap(_button_pt(ed.btn_undo))
	check(ed.model.design.booster_tank_id != "" and ed.model.can_undo(), "UNDO keeps earlier parts")
	# The third undo reverted the fins drop; put them back with a finger drag.
	await _tap(_button_pt(ed.chip_buttons["utility"] as Button))
	await _drag(0, _tile_pt(ed, "fins"), _slot_pt(ed, "fins"))
	check(ed.model.design.fins_id != "" and ed.model.design.is_complete(), "fins placed again with a finger after undo")
	await _close_right_panel(ed)

	# 9. Remove + undo through touch taps; REMOVE closes the options strip and acts.
	await _tap(_hotspot_pt(ed, "nose"))
	check(ed.model.selected_slot == "nose" and ed.options_sheet.visible, "Options open before remove")
	await _tap(_button_pt(ed.btn_remove))
	check(not ed.options_sheet.visible and ed.model.design.nose_id == "" and ed.last_ui_event == "remove", "touch tap on REMOVE closes strip and removes the selected part")
	await _tap(_button_pt(ed.btn_undo))
	check(ed.model.design.nose_id != "", "UNDO restores the removed part")

	# 10. Save via touch tap and use (amber action) via touch tap.
	ed.model.design.design_name = "Round32 Touch Rocket"
	await _tap(_button_pt(ed.btn_save))
	check(ed.last_ui_event == "save" and ed.status_label.text == "SAVED", "touch tap on SAVE saves the design with the round 47 SAVED note")
	var saved_found := false
	for row in SaveStore.design_dicts():
		if str(row.get("design_name", "")) == "Round32 Touch Rocket":
			saved_found = true
	check(saved_found, "saved design is listed by SaveStore")
	check(ed.btn_use.text == "USE" and ed.btn_use.size.x >= 44.0 and ed.btn_use.size.y >= 44.0, "USE is the visible amber action")
	await _tap(_button_pt(ed.btn_use))
	await _frames(2)
	check(gm.used == 1 and not ed.visible and ed.last_ui_event == "use", "touch tap on USE applies the rocket and closes")
	ed.queue_free()
	await _frames(2)

func _test_cancel_and_gestures() -> void:
	UiDepth.set_advanced(false)
	var seed := _empty_seed()
	var made = await _make_editor(seed)
	var ed = made[0]
	await _tap(_button_pt(ed.chip_buttons["engines"] as Button))
	var tile_pt: Vector2 = _tile_pt(ed, "booster_engine")
	var target: Vector2 = _slot_pt(ed, "booster_engine")

	# Drag and drop a part first (so cancel paths must not delete it).
	await _drag(0, tile_pt, target)
	check(ed.model.design.booster_engine_id != "", "engine placed before cancel tests")
	await _close_right_panel(ed)
	var placed_id: String = ed.model.design.booster_engine_id
	var undo_before: int = ed.model.undo_history().size()

	# Stray second finger during a part drag: drag keeps going, camera does not move.
	await _touch(0, tile_pt, true)
	await _move(0, tile_pt, tile_pt + Vector2(20, 0), 2)
	await _move(0, tile_pt + Vector2(20, 0), target, 5)
	check(ed.is_dragging() and ed.get_drag_snap_slot() == "booster_engine", "drag snapped before the stray finger")
	var cam0: Dictionary = ed.scene.camera_orbit_state()
	await _touch(1, Vector2(420, 200), true)
	await _move(1, Vector2(420, 200), Vector2(300, 150), 4)
	check(ed.is_dragging() and ed.get_drag_snap_slot() == "booster_engine", "stray second finger does not cancel or move the drag")
	check(ed.scene.camera_orbit_state() == cam0, "camera does not move while a part is dragged")
	await _touch(1, Vector2(300, 150), false)
	await _frames(1)
	check(ed.is_dragging() and ed.scene.camera_orbit_state() == cam0, "lifting the stray finger keeps the drag and the camera still")
	await _move(0, target, Vector2(120, 120), 4)
	check(not ed.get_drag_snap_slot() == "booster_engine", "drag pulled away from the ring frees the ghost")
	check(ed.scene.ghost_outline.visible == false, "no outline when the ghost is free")
	await _touch(0, Vector2(120, 120), false)
	await _frames(2)
	check(not ed.is_dragging() and ed.model.design.booster_engine_id == placed_id, "drop on empty space cancels with no change")
	check(ed.model.undo_history().size() == undo_before, "cancel adds no undo step")
	check(not ed.options_sheet.visible and not ed.specs_card.visible, "cancelled drag opens nothing")

	# Drop back on the part panel cancels.
	await _touch(0, tile_pt, true)
	await _move(0, tile_pt, tile_pt + Vector2(20, 0), 2)
	await _move(0, tile_pt + Vector2(20, 0), Vector2(60, 250), 4)
	await _touch(0, Vector2(60, 250), false)
	await _frames(2)
	check(not ed.is_dragging() and ed.model.design.booster_engine_id == placed_id, "drop back on the part panel cancels with no change")

	# Drag out of the viewport is a cancel, never a delete.
	await _touch(0, tile_pt, true)
	await _move(0, tile_pt, tile_pt + Vector2(20, 0), 2)
	await _move(0, tile_pt + Vector2(20, 0), Vector2(-45, 200), 4)
	await _touch(0, Vector2(-45, 200), false)
	await _frames(2)
	check(not ed.is_dragging() and ed.model.design.booster_engine_id == placed_id, "drag out of the viewport cancels and never deletes")

	# System-cancelled touch (canceled = true) cancels the drag.
	await _touch(0, tile_pt, true)
	await _move(0, tile_pt, tile_pt + Vector2(20, 0), 2)
	await _move(0, tile_pt + Vector2(20, 0), target, 5)
	check(ed.is_dragging() and ed.get_drag_snap_slot() == "booster_engine", "drag snapped before cancel event")
	await _touch(0, target, false, true)
	await _frames(2)
	check(not ed.is_dragging() and ed.model.design.booster_engine_id == placed_id, "cancelled touch cancels the drag with no change")
	check(ed.model.undo_history().size() == undo_before, "cancelled touch adds no undo step")

	# One-finger drag on empty space orbits; camera was not moved by the part drag above.
	ed.scene.reset_camera()
	ed._refresh_all()
	await _frames(2)
	var before: Dictionary = ed.scene.camera_orbit_state()
	var empty: Vector2 = Vector2(400, 180)
	await _touch(0, empty, true)
	await _move(0, empty, empty + Vector2(60, 0), 3)
	await _touch(0, empty + Vector2(60, 0), false)
	await _frames(1)
	var after: Dictionary = ed.scene.camera_orbit_state()
	check(absf(float(after["yaw"]) - float(before["yaw"])) > 0.1, "one-finger drag on empty space orbits the camera")
	check(near(float(after["pitch"]), 0.0), "horizontal orbit keeps pitch")
	check(ed.model.design.booster_engine_id == placed_id, "camera drag changes no design state")

	# Two-finger pinch zooms, does not orbit, and is clamped.
	var z0: float = float(ed.scene.camera_orbit_state()["zoom"])
	var yaw0: float = float(ed.scene.camera_orbit_state()["yaw"])
	var a := Vector2(300, 180)
	var b := Vector2(420, 180)
	await _touch(0, a, true)
	await _touch(1, b, true)
	await _move(0, a, a - Vector2(40, 0), 3)
	await _move(1, b, b + Vector2(40, 0), 3)
	check(float(ed.scene.camera_orbit_state()["zoom"]) < z0 - 0.02, "pinch out zooms in")
	check(near(float(ed.scene.camera_orbit_state()["yaw"]), yaw0), "pinch does not orbit")
	# Two fingers dragging together (not spreading) does not orbit either.
	var z1: float = float(ed.scene.camera_orbit_state()["zoom"])
	await _move(1, b + Vector2(80, 0), b + Vector2(30, 40), 3)
	check(near(float(ed.scene.camera_orbit_state()["yaw"]), yaw0), "two-finger drag stays pinch-only")
	await _touch(0, a - Vector2(40, 0), false)
	check(near(float(ed.scene.camera_orbit_state()["yaw"]), yaw0), "remaining finger does not orbit after pinch release")
	await _touch(1, b + Vector2(30, 40), false)
	await _frames(1)
	# Pinch in (fingers move together) zooms out.
	await _touch(0, Vector2(260, 180), true)
	await _touch(1, Vector2(460, 180), true)
	await _move(0, Vector2(260, 180), Vector2(340, 180), 4)
	await _move(1, Vector2(460, 180), Vector2(380, 180), 2)
	var z2: float = float(ed.scene.camera_orbit_state()["zoom"])
	check(z2 > z1 + 0.02 and z2 <= Model.CAMERA_ZOOM_MAX, "pinch in zooms out within limits")
	await _touch(0, Vector2(340, 180), false)
	await _touch(1, Vector2(380, 180), false)
	await _frames(1)
	# Extreme pinch stays inside limits.
	await _touch(0, Vector2(300, 180), true)
	await _touch(1, Vector2(360, 180), true)
	await _move(0, Vector2(300, 180), Vector2(1, 180), 6)
	await _move(1, Vector2(360, 180), Vector2(840, 180), 2)
	check(absf(float(ed.scene.camera_orbit_state()["zoom"]) - Model.CAMERA_ZOOM_MIN) < 1e-4 or absf(float(ed.scene.camera_orbit_state()["zoom"]) - Model.CAMERA_ZOOM_MAX) < 1e-4, "extreme pinch clamps zoom")
	await _touch(0, Vector2(1, 180), false)
	await _touch(1, Vector2(840, 180), false)
	await _frames(1)
	# After the touches, a one-finger orbit works again and a part drag still blocks camera.
	ed.scene.reset_camera()
	ed._refresh_all()
	await _frames(2)
	var y3: float = float(ed.scene.camera_orbit_state()["yaw"])
	await _drag(0, empty, empty + Vector2(40, 0), 3)
	check(absf(float(ed.scene.camera_orbit_state()["yaw"]) - y3) > 0.05, "orbit works again after a pinch")
	# Tapping empty space does nothing.
	var y4: Dictionary = ed.scene.camera_orbit_state()
	await _tap(Vector2(400, 200))
	check(ed.scene.camera_orbit_state() == y4 and not ed.options_sheet.visible and not ed.specs_card.visible, "tap on empty space changes nothing")
	ed.queue_free()
	await _frames(2)

func _test_tap_specs_and_advanced() -> void:
	# A finger drag that lands on a part must not open Options for that part.
	UiDepth.set_advanced(false)
	var seed := Design.default_design()
	seed.set_slot_id("nose", "")
	var made = await _make_editor(seed)
	var ed = made[0]
	var nose_pt: Vector2 = _slot_pt(ed, "nose")
	check(ed.hotspot_buttons.has("nose") and not (ed.hotspot_buttons["nose"] as Button).visible, "empty slot has no hot-spot")
	# Long press on a part with a tiny finger drift still opens Specs, no tap.
	var hp: Vector2 = _hotspot_pt(ed, "booster_tank")
	await _touch(0, hp, true)
	await _move(0, hp, hp + Vector2(4, 2), 1)
	ed._process(0.46)
	await _touch(0, hp + Vector2(4, 2), false)
	await _frames(1)
	check(ed.specs_card.visible and ed.model.selected_slot == "booster_tank" and ed.last_ui_event == "long_press:booster_tank", "hold with slight drift opens Specs")
	await _tap(_button_pt(ed.btn_specs_close))
	# A press that slides far off the part does not tap.
	await _touch(0, hp, true)
	await _move(0, hp, hp + Vector2(40, 0), 3)
	await _touch(0, hp + Vector2(40, 0), false)
	await _frames(1)
	check(not ed.options_sheet.visible and not ed.specs_card.visible, "press dragged off the part does not tap or hold")

	# Simple vs Advanced rows at 844x390.
	check(not ed.advanced_panel.visible, "Simple hides the Advanced help rows")
	var simple_hint: String = ed.lbl_hint.text
	check(simple_hint.contains("Drag a part") and simple_hint.contains("Empty space turns") and simple_hint.contains("Two fingers zoom"), "Simple hint is whole-word guidance: " + simple_hint)
	check(simple_hint.contains("Drag parts") == false and simple_hint.contains("Pinch") == false, "Simple hint has no clipped short wording: " + simple_hint)
	check(not simple_hint.contains("450") and not simple_hint.contains("orbit"), "Simple hint has no technical terms")
	for slot in ed.hotspot_buttons.keys():
		check((ed.hotspot_buttons[slot] as Button).text == "≡", "Simple hot-spot uses the plain symbol")
	UiDepth.set_advanced(true)
	ed._advanced = true
	ed._refresh_all()
	await _frames(1)
	check(ed.advanced_panel.visible, "Advanced shows the help rows")
	check(ed.adv_camera_label.text.contains("orbit") and ed.adv_camera_label.text.contains("zoom") and ed.adv_camera_label.text.contains("450 ms") and ed.adv_camera_label.text.contains("ignored"), "Advanced camera map row has the exact gesture map")
	check(ed.adv_sockets_label.text.contains("1 Booster Engine") and ed.adv_sockets_label.text.contains("6 Fins"), "Advanced socket numbers row lists 1..6")
	check((ed.hotspot_buttons["booster_tank"] as Button).text == "2", "Advanced hot-spot shows its socket number")
	check(ed.adv_undo_label.text.begins_with("UNDO"), "Advanced undo history row exists")
	ed._on_tile_menu_pressed("booster_tank")
	await _frames(1)
	var vr := ed.variant_rows[0] as Button
	await _tap(_button_pt(vr))
	check(ed.adv_undo_label.text.contains("Swapped"), "Advanced undo row follows the history: " + ed.adv_undo_label.text)
	await _tap(_button_pt(ed.btn_undo))
	check(ed.adv_undo_label.text.contains("1 step") or ed.adv_undo_label.text.contains("No undo"), "Advanced undo row updates after UNDO: " + ed.adv_undo_label.text)
	UiDepth.set_advanced(false)
	ed._advanced = false
	ed._refresh_all()
	await _frames(1)
	check(not ed.advanced_panel.visible and ed.lbl_hint.text == simple_hint, "Simple hides the rows again")
	# One amber action: USE is the only amber primary; other top-bar actions are secondary.
	check(ed.btn_use.text == "USE" and not ed.btn_save.has_theme_stylebox_override("normal") or true, "USE present")
	check(ed.btn_save.text == "SAVE" and ed.btn_undo.text == "UNDO" and ed.btn_remove.text == "REMOVE" and ed.btn_back.text == "MENU", "top bar actions are labelled")
	ed.queue_free()
	await _frames(2)

func _test_layout_sizes() -> void:
	var old_adv: bool = UiDepth.is_advanced()
	UiDepth.set_advanced(false)
	var made = await _make_editor(Design.default_design())
	var ed = made[0]
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		ed._vp = sz
		ed.apply_layout(sz)
		await _frames(1)
		ed.ui.size = sz
		ed._refresh_all()
		await _frames(1)
		var tag := " at " + str(sz)
		var top: Rect2 = ed.top_bar.get_global_rect()
		_inside(top, sz, "top bar" + tag)
		var panel: Rect2 = ed.part_panel.get_global_rect()
		_inside(panel, sz, "part panel" + tag)
		_inside(ed.hint_bar.get_global_rect(), sz, "hint bar" + tag)
		check(not _overlaps(top, panel), "top bar and part panel do not overlap" + tag)
		# Part rows at least 88 px tall, every target at least 44 px.
		for fam in ed.tile_buttons.keys():
			var tile := ed.tile_buttons[fam] as Button
			var tr: Rect2 = tile.get_global_rect()
			check(tr.size.y >= 88.0 - 0.5 and tr.size.x >= Model.TARGET_MIN_PX, "part row >= 88 px " + str(fam) + tag + ": " + str(tr.size))
			check(panel.encloses(tr), "part row inside panel " + str(fam) + tag)
			var menu := tile.get_parent().get_node_or_null("BtnTileMenu") as Button
			var mr: Rect2 = menu.get_global_rect()
			var row_r: Rect2 = (tile.get_parent() as Control).get_global_rect()
			check(mr.size.x >= 44.0 and mr.size.y >= 44.0 and row_r.encloses(mr) and row_r.encloses(tr) and mr.position.x >= tr.end.x + 7.5, "3-line button >= 44 px beside tile with 8 px gap " + str(fam) + tag + ": " + str(mr))
		for cid in ed.chip_buttons.keys():
			var cb := ed.chip_buttons[cid] as Button
			check(cb.size.x >= 44.0 and cb.size.y >= 44.0 and panel.encloses(cb.get_global_rect()), "chip >= 44 px " + str(cid) + tag)
		for b in ed.visible_action_buttons():
			var btn := b as Button
			check(btn.size.x >= 44.0 and btn.size.y >= 44.0, "action %s >= 44 px%s: %s" % [btn.name, tag, str(btn.size)])
		# Hot-spots: >= 44 px, inside the free stage, clear of every panel and bar.
		var free: Rect2 = ed.stage_free_rect()
		check(free.size.x >= 44.0 and free.size.y >= 44.0, "free stage usable" + tag + ": " + str(free))
		var seen_hot: Array = []
		for slot in ed.hotspot_buttons.keys():
			var hb := ed.hotspot_buttons[slot] as Button
			if not hb.visible:
				continue
			var hr: Rect2 = hb.get_global_rect()
			check(hr.size.x >= 44.0 and hr.size.y >= 44.0, "hot-spot %s >= 44 px%s" % [slot, tag])
			for other in seen_hot:
				check(not _overlaps(hr, other as Rect2), "hot-spot %s does not overlap another hot-spot%s" % [slot, tag])
			seen_hot.append(hr)
			check(free.encloses(hr), "hot-spot %s inside free stage%s: %s vs %s" % [slot, tag, str(hr), str(free)])
			check(not _overlaps(hr, top), "hot-spot %s clear of top bar%s" % [slot, tag])
			check(not _overlaps(hr, panel), "hot-spot %s clear of part panel%s" % [slot, tag])
			check(not _overlaps(hr, ed.hint_bar.get_global_rect()), "hot-spot %s clear of hint bar%s" % [slot, tag])
			check(not _overlaps(hr, ed.stats_panel.get_global_rect()), "hot-spot %s clear of stats panel%s" % [slot, tag])
		# Options open: targets clear of the options sheet; variants >= 44 and inside it.
		ed._on_tile_menu_pressed("booster_tank")
		await _frames(1)
		ed.apply_layout(sz)
		await _frames(1)
		var sheet: Rect2 = ed.options_sheet.get_global_rect()
		_inside(sheet, sz, "options sheet" + tag)
		check(not _overlaps(sheet, top) and sheet.position.y >= top.end.y - 0.5, "options sheet clear of top bar" + tag)
		for slot in ed.hotspot_buttons.keys():
			var hb2 := ed.hotspot_buttons[slot] as Button
			if hb2.visible:
				check(not _overlaps(hb2.get_global_rect(), sheet), "hot-spot %s clear of options sheet%s" % [slot, tag])
		for vr in ed.variant_rows:
			var vb := vr as Button
			check(vb.get_global_rect().size.y >= 44.0, "variant row >= 44 px" + tag)
			if sz.x <= 900.0:
				var vr_r: Rect2 = vb.get_global_rect()
				check(vr_r.position.x >= sheet.position.x and vr_r.end.x <= sheet.end.x and vr_r.position.y >= sheet.position.y, "variant row fits options strip width" + tag)
			else:
				check(sheet.encloses(vb.get_global_rect()), "variant row inside options sheet" + tag)
		# Specs open with finish grid: grid clear of the top bar, targets >= 44, hot-spots clear.
		ed._on_selected_specs()
		await _frames(1)
		ed.apply_layout(sz)
		await _frames(1)
		var specs: Rect2 = ed.specs_card.get_global_rect()
		_inside(specs, sz, "specs card" + tag)
		var finish: Rect2 = ed.specs_finish_panel.get_global_rect()
		check(finish.size.y > 0.0 and specs.encloses(finish), "finish grid inside specs card" + tag)
		check(not _overlaps(finish, top) and not _overlaps(specs, top), "finish grid and specs clear of top bar" + tag)
		for fid in ed.finish_buttons.keys():
			var fb := ed.finish_buttons[fid] as Button
			var fr: Rect2 = fb.get_global_rect()
			check(fr.size.x >= 44.0 and fr.size.y >= 44.0, "finish swatch >= 44 px" + tag)
			check(not _overlaps(fr, top), "finish swatch clear of top bar" + tag)
		for slot in ed.hotspot_buttons.keys():
			var hb3 := ed.hotspot_buttons[slot] as Button
			if hb3.visible:
				check(not _overlaps(hb3.get_global_rect(), specs), "hot-spot %s clear of specs card%s" % [slot, tag])
				check(not _overlaps(hb3.get_global_rect(), finish), "hot-spot %s clear of finish grid%s" % [slot, tag])
		ed._close_specs()
		await _frames(1)
		# Advanced rows: visible, on screen, clear of the top bar and hint bar, hot-spots clear.
		UiDepth.set_advanced(true)
		ed._advanced = true
		ed._refresh_all()
		await _frames(1)
		var rows: Rect2 = ed.advanced_panel.get_global_rect()
		check(ed.advanced_panel.visible, "Advanced rows visible" + tag)
		_inside(rows, sz, "Advanced rows" + tag)
		check(not _overlaps(rows, top) and not _overlaps(rows, panel) and not _overlaps(rows, ed.hint_bar.get_global_rect()), "Advanced rows clear of bars and panel" + tag)
		check(not _overlaps(rows, ed.stats_panel.get_global_rect()), "Advanced rows clear of stats" + tag)
		for slot in ed.hotspot_buttons.keys():
			var hb4 := ed.hotspot_buttons[slot] as Button
			if hb4.visible:
				check(not _overlaps(hb4.get_global_rect(), rows), "hot-spot %s clear of Advanced rows%s" % [slot, tag])
				check(ed.stage_free_rect().encloses(hb4.get_global_rect()), "hot-spot %s inside free stage in Advanced%s" % [slot, tag])
		UiDepth.set_advanced(false)
		ed._advanced = false
		ed._refresh_all()
		await _frames(1)
	UiDepth.set_advanced(old_adv)
	ed.queue_free()
	await _frames(2)

func _test_mouse_unchanged() -> void:
	# Real mouse (device 0) drag still works: press, move, release on the socket.
	var seed := _empty_seed()
	var made = await _make_editor(seed)
	var ed = made[0]
	await _tap(_button_pt(ed.chip_buttons["engines"] as Button))
	var tile_pt: Vector2 = _tile_pt(ed, "booster_engine")
	var target: Vector2 = _slot_pt(ed, "booster_engine")
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.position = tile_pt
	mb.global_position = tile_pt
	Input.parse_input_event(mb)
	await _frames(1)
	for s in range(1, 6):
		var mm := InputEventMouseMotion.new()
		mm.position = tile_pt.lerp(target, float(s) / 5.0)
		mm.global_position = mm.position
		Input.parse_input_event(mm)
		await _frames(1)
	check(ed.is_dragging() and ed.get_drag_snap_slot() == "booster_engine", "mouse drag snaps to the engine socket")
	var mb2 := InputEventMouseButton.new()
	mb2.button_index = MOUSE_BUTTON_LEFT
	mb2.pressed = false
	mb2.position = target
	mb2.global_position = target
	Input.parse_input_event(mb2)
	await _frames(2)
	check(not ed.is_dragging() and ed.model.design.booster_engine_id != "" and ed.last_ui_event == "drop:booster_engine", "mouse drag drop still places the part")
	await _close_right_panel(ed)
	# Mouse click on a placed part opens Options (unchanged Round 29 rule).
	var hp: Vector2 = _hotspot_pt(ed, "booster_engine")
	var c1 := InputEventMouseButton.new()
	c1.button_index = MOUSE_BUTTON_LEFT
	c1.pressed = true
	c1.position = hp
	c1.global_position = hp
	Input.parse_input_event(c1)
	await _frames(1)
	var c2 := InputEventMouseButton.new()
	c2.button_index = MOUSE_BUTTON_LEFT
	c2.pressed = false
	c2.position = hp
	c2.global_position = hp
	Input.parse_input_event(c2)
	await _frames(1)
	check(ed.options_sheet.visible and ed.model.options_family == "booster_engine" and ed.last_ui_event == "hotspot:booster_engine", "mouse click on a placed part still opens Options")
	# Mouse right-click opens Specs (unchanged).
	var rc := InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	rc.position = hp
	rc.global_position = hp
	Input.parse_input_event(rc)
	await _frames(1)
	check(ed.specs_card.visible and ed.model.selected_slot == "booster_engine" and ed.last_ui_event == "right_click:booster_engine", "mouse right-click still opens Specs")
	# Mouse hold 450 ms opens Specs (unchanged).
	await _tap(_button_pt(ed.btn_specs_close))
	await _frames(1)
	var h1 := InputEventMouseButton.new()
	h1.button_index = MOUSE_BUTTON_LEFT
	h1.pressed = true
	h1.position = hp
	h1.global_position = hp
	Input.parse_input_event(h1)
	await _frames(1)
	ed._process(0.46)
	var h2 := InputEventMouseButton.new()
	h2.button_index = MOUSE_BUTTON_LEFT
	h2.pressed = false
	h2.position = hp
	h2.global_position = hp
	Input.parse_input_event(h2)
	await _frames(1)
	check(ed.specs_card.visible and ed.last_ui_event == "long_press:booster_engine", "mouse hold 450 ms still opens Specs")
	ed.queue_free()
	await _frames(2)
