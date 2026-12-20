extends SceneTree
## Round 38 checks:
## - stacking through the real press-drag-release drop path (touch events via
##   Input.parse_input_event): tank on engine, tank on tank, engine below tank,
##   nose above tank, and the first-stage/ship stage boundary;
## - part pictures are the real assets/ui/parts/<id>.png thumbnails, cached,
##   shown on tiles and as a drag follower that follows the finger;
## - 844x390 hangar layout: measured title, rocket name and LAUNCH rects, no
##   overlap and no clipped visible control;
## - on-demand hangar viewport rendering / idle processing;
## - campaign step 1 starter rocket uses real RocketMath and reaches Earth Orbit
##   with the mission requirement unchanged.

const Model = preload("res://scripts/hangar_editor_model.gd")
const HangarEditorCode = preload("res://scripts/hangar_editor.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const Design = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const UiDepth = preload("res://scripts/ui_depth.gd")
const MissionDefs = preload("res://scripts/mission_defs.gd")
const RocketMath = preload("res://scripts/rocket_math.gd")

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
		push_error("R38_CHECK: " + msg)
	return ok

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
	await _frames(2)

func _button_pt(b: Button) -> Vector2:
	return b.get_global_rect().get_center()

func _tile_pt(ed, family: String) -> Vector2:
	var tile := ed.tile_buttons[family] as Button
	return tile.get_global_rect().position + Vector2(28, 22)

func _slot_pt(ed, slot: String) -> Vector2:
	var p: Vector2 = ed.scene.slot_screen_positions()[slot]
	return Vector2(p.x * ed._vp.x, p.y * ed._vp.y)

func _chip_for(family: String) -> String:
	for chip in Model.CHIPS:
		if ((chip as Dictionary).get("families", []) as Array).has(family):
			return str((chip as Dictionary).get("id", ""))
	return ""

func _close_right_panel(ed) -> void:
	if ed.specs_card.visible:
		await _tap(_button_pt(ed.btn_specs_close))
	if ed.options_sheet.visible:
		await _tap(_button_pt(ed.btn_sheet_close))
	await _frames(1)

func _empty_seed():
	var seed := Design.default_design()
	for slot in Model.SOCKET_ORDER:
		seed.set_slot_id(str(slot), "")
	return seed

func _make_editor(seed, agency: bool = false):
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	UiDepth.set_advanced(false)
	var gm := FakeGM.new()
	gm.design = seed
	var ed = HangarEditorCode.new()
	ed.agency_mode = agency
	root.add_child(ed)
	ed.setup(gm)
	ed.open_editor(Design.from_dict(seed.to_dict()))
	await _frames(4)
	ed.apply_layout(Vector2(844, 390))
	await _frames(2)
	return [ed, gm]

## Real press -> drag -> release from a tile to a socket, plus a dwell on the
## socket so the snap rule runs exactly like a hand. Returns drag state info.
func _drag_tile_to(ed, family: String, socket: String) -> Dictionary:
	var chip := _chip_for(family)
	await _tap(_button_pt(ed.chip_buttons[chip] as Button))
	await _frames(1)
	var tile = ed.tile_buttons.get(family)
	if tile == null:
		return {"snapped": "", "dest": "", "picture": false, "picture_texture": null, "picture_hidden_after": false, "preview": ""}
	var from: Vector2 = _tile_pt(ed, family)
	var to: Vector2 = _slot_pt(ed, socket)
	await _touch(0, from, true)
	await _move(0, from, from + Vector2(18, 0), 2)
	await _move(0, from + Vector2(18, 0), to, 6)
	await _settle(0, to)
	await _frames(1)
	var info := {
		"snapped": ed.get_drag_snap_slot(),
		"dest": ed.get_drag_destination_slot(),
		"picture": ed.drag_picture != null and ed.drag_picture.visible,
		"picture_texture": ed.drag_picture_icon.texture,
		"picture_label": ed.drag_picture_label.text,
		"picture_size": ed.drag_picture_icon.size,
		"picture_mode": ed.viewport.render_target_update_mode,
		"scene_processing": ed.scene.is_processing(),
		"editor_processing": ed.is_processing(),
		"drag_pid": ed._drag_part_id,
		"preview": ed.scene.ghost.position,
	}
	await _touch(0, to, false)
	await _frames(2)
	info["picture_hidden_after"] = ed.drag_picture != null and not ed.drag_picture.visible
	info["mode_after"] = ed.viewport.render_target_update_mode
	info["scene_processing_after"] = ed.scene.is_processing()
	info["editor_processing_after"] = ed.is_processing()
	return info

func _test_stacking_drop_path() -> void:
	# 1. Tank on engine: booster engine already fitted, drag Booster Tank onto
	# the engine socket. The tank goes to its own slot; the engine is kept.
	var seed1 = _empty_seed()
	seed1.set_slot_id("booster_engine", "merlin_heavy")
	var pair = await _make_editor(seed1)
	var ed = pair[0]
	var info: Dictionary = await _drag_tile_to(ed, "booster_tank", "booster_engine")
	check(info.get("dest", "") == "booster_tank", "tank on engine: destination slot is booster_tank: " + str(info))
	check(info.get("snapped", "") == "booster_engine", "tank on engine: snapped to the engine socket")
	check(ed.model.design.booster_engine_id == "merlin_heavy", "tank on engine: host engine kept")
	check(ed.model.design.booster_tank_id != "", "tank on engine: tank placed through real drop")
	check(ed.last_ui_event == "drop:booster_tank", "tank on engine: drop event is booster_tank: " + ed.last_ui_event)
	# Drag follower picture: real part texture, 48 px, visible during drag only.
	check(bool(info.get("picture", false)), "tank on engine: drag picture is visible while dragging")
	check((info.get("picture_size") as Vector2) == Vector2(48, 48), "drag picture icon is 48 px: " + str(info.get("picture_size")))
	check(str(info.get("picture_label", "")) != "", "drag picture has a small part label: " + str(info.get("picture_label")))
	check(info.get("picture_texture") == ed._part_picture(str(info.get("drag_pid", "")), "booster_tank"), "drag picture texture is the dragged part picture")
	check(ed._part_picture(str(info.get("drag_pid", "")), "booster_tank") != null, "drag picture texture is loaded")
	check(bool(info.get("picture_hidden_after", false)), "drag picture hides after release")
	check(int(info.get("picture_mode", -1)) == SubViewport.UPDATE_ALWAYS, "drag wakes viewport to UPDATE_ALWAYS")
	check(int(info.get("mode_after", -1)) == SubViewport.UPDATE_ONCE, "drop returns viewport to UPDATE_ONCE")
	check(bool(info.get("scene_processing", false)) and not bool(info.get("scene_processing_after", true)), "ring pulse runs only during drag")
	check(bool(info.get("editor_processing", false)) and not bool(info.get("editor_processing_after", true)), "editor processes only during drag")
	await _close_right_panel(ed)
	ed.queue_free()
	await _frames(2)

	# 2. Tank on tank: a Heavy Booster Tank is fitted; drag the current tank
	# tile onto the tank socket and the tank stays/places in the tank slot.
	var seed2 = _empty_seed()
	seed2.set_slot_id("booster_tank", "heavy_1300")
	var pair2 = await _make_editor(seed2)
	ed = pair2[0]
	info = await _drag_tile_to(ed, "booster_tank", "booster_tank")
	check(info.get("dest", "") == "booster_tank" and info.get("snapped", "") == "booster_tank", "tank on tank: snaps to the tank socket: " + str(info))
	check(ed.model.design.booster_tank_id == "heavy_1300", "tank on tank: tank kept on tank slot through real drop")
	check(ed.last_ui_event == "drop:booster_tank", "tank on tank: drop event is booster_tank")
	await _close_right_panel(ed)
	ed.queue_free()
	await _frames(2)

	# 3. Engine below tank: ship tank already fitted, drag Ship Engine onto the
	# ship tank socket. The engine goes under the tank in its own slot.
	var seed3 = _empty_seed()
	seed3.set_slot_id("ship_tank", "long_600")
	var pair3 = await _make_editor(seed3)
	ed = pair3[0]
	info = await _drag_tile_to(ed, "ship_engine", "ship_tank")
	check(info.get("dest", "") == "ship_engine" and info.get("snapped", "") == "ship_tank", "engine below tank: snap/destination correct: " + str(info))
	check(ed.model.design.ship_engine_id != "", "engine below tank: ship engine placed")
	check(ed.model.design.ship_tank_id == "long_600", "engine below tank: host tank kept")
	check(ed.last_ui_event == "drop:ship_engine", "engine below tank: drop event is ship_engine")
	await _close_right_panel(ed)
	ed.queue_free()
	await _frames(2)

	# 3b. Booster engine below booster tank socket.
	var seed3b = _empty_seed()
	seed3b.set_slot_id("booster_tank", "heavy_1300")
	var pair3b = await _make_editor(seed3b)
	ed = pair3b[0]
	info = await _drag_tile_to(ed, "booster_engine", "booster_tank")
	check(info.get("dest", "") == "booster_engine" and info.get("snapped", "") == "booster_tank", "booster engine below tank: snap/destination correct: " + str(info))
	check(ed.model.design.booster_engine_id != "" and ed.model.design.booster_tank_id == "heavy_1300", "booster engine below tank: engine placed, tank kept")
	await _close_right_panel(ed)
	ed.queue_free()
	await _frames(2)

	# 4. Nose above tank: ship tank fitted, drag Nose Cone onto ship tank socket.
	var seed4 = _empty_seed()
	seed4.set_slot_id("ship_tank", "standard_300")
	var pair4 = await _make_editor(seed4)
	ed = pair4[0]
	info = await _drag_tile_to(ed, "nose", "ship_tank")
	check(info.get("dest", "") == "nose" and info.get("snapped", "") == "ship_tank", "nose above tank: snap/destination correct: " + str(info))
	check(ed.model.design.nose_id != "", "nose above tank: nose placed")
	check(ed.model.design.ship_tank_id == "standard_300", "nose above tank: host tank kept")
	check(ed.last_ui_event == "drop:nose", "nose above tank: drop event is nose")
	await _close_right_panel(ed)
	ed.queue_free()
	await _frames(2)

	# 5. Stage boundary: a booster tank dropped on a ship socket (far from any
	# booster ring) is invalid; a ship part dropped on the booster engine socket
	# is invalid; both leave design and host untouched.
	var seed5 = Design.default_design()
	var pair5 = await _make_editor(seed5)
	ed = pair5[0]
	var before_bt: String = ed.model.design.booster_tank_id
	var before_st: String = ed.model.design.ship_tank_id
	var before_se: String = ed.model.design.ship_engine_id
	info = await _drag_tile_to(ed, "booster_tank", "nose")
	check(info.get("dest", "") == "", "stage boundary: booster tank has no legal ship socket destination: " + str(info))
	check(ed.last_ui_event == "drop_invalid", "stage boundary: booster tank drop on ship socket is invalid: " + ed.last_ui_event)
	check(ed.model.design.booster_tank_id == before_bt and ed.model.design.nose_id != "", "stage boundary: invalid booster drop changes nothing")
	await _close_right_panel(ed)
	info = await _drag_tile_to(ed, "ship_tank", "booster_engine")
	check(info.get("dest", "") == "", "stage boundary: ship tank cannot use booster engine socket: " + str(info))
	check(ed.last_ui_event == "drop_invalid", "stage boundary: ship tank drop on booster socket invalid")
	check(ed.model.design.ship_tank_id == before_st and ed.model.design.booster_engine_id != "", "stage boundary: invalid ship tank drop changes nothing")
	await _close_right_panel(ed)
	info = await _drag_tile_to(ed, "ship_engine", "booster_engine")
	check(info.get("dest", "") == "", "stage boundary: ship engine cannot use booster engine socket: " + str(info))
	check(ed.last_ui_event == "drop_invalid", "stage boundary: ship engine drop on booster socket invalid")
	check(ed.model.design.ship_engine_id == before_se and ed.model.design.booster_engine_id != "", "stage boundary: invalid ship engine drop changes nothing")
	await _close_right_panel(ed)
	ed.queue_free()
	await _frames(2)

	# Helper-only table spot checks (the drop paths above prove the real rule).
	check(Model.can_place_on_socket("booster_tank", "booster_engine") and Model.can_place_on_socket("booster_tank", "booster_tank"), "helper: booster tank on booster engine/tank")
	check(Model.can_place_on_socket("ship_engine", "ship_tank") and Model.can_place_on_socket("nose", "ship_tank"), "helper: ship engine/nose on ship tank")
	check(not Model.can_place_on_socket("booster_tank", "ship_tank") and not Model.can_place_on_socket("ship_tank", "booster_tank"), "helper: no cross-stage placement")
	check(Model.placement_slot("booster_tank", "booster_engine") == "booster_tank" and Model.placement_slot("nose", "ship_tank") == "nose", "helper: destination is dragged part's own slot")

func _test_pictures() -> void:
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	UiDepth.set_advanced(false)
	var seed = Design.default_design()
	var gm := FakeGM.new()
	gm.design = seed
	var ed = HangarEditorCode.new()
	root.add_child(ed)
	var t0 := Time.get_ticks_usec()
	ed.setup(gm)
	ed.open_editor(Design.from_dict(seed.to_dict()))
	var open_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	await _frames(3)
	ed.apply_layout(Vector2(844, 390))
	await _frames(2)
	var stats: Dictionary = ed.get_picture_stats()
	print("R38_PICTURES available=%d loaded_at_open=%d load_ms=%.3f open_build_ms=%.3f" % [int(stats.available), int(stats.loaded), float(stats.load_ms), open_ms])
	check(int(stats.available) == 41, "41 real part picture assets exist: " + str(stats.available))
	check(int(stats.loaded) >= 2, "pictures load lazily for the first chip: " + str(stats.loaded))
	check(ed.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE, "idle hangar viewport is UPDATE_ONCE")
	check(not ed.is_processing() and not ed.scene.is_processing(), "idle editor and ring pulse do not process")
	# All design part ids have a real picture file.
	for cat in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]:
		for pid in Catalog.get_part_ids(cat):
			check(ResourceLoader.exists("res://assets/ui/parts/%s.png" % str(pid)), "picture exists for part " + str(pid))
	# Every tile icon is the fitted variant's real picture, not a family glyph.
	(ed.chip_buttons["tanks"] as Button).pressed.emit()
	await _frames(1)
	var tile := ed.tile_buttons["booster_tank"] as Button
	var icon := tile.find_child("Icon", true, false) as TextureRect
	var fitted: String = ed.model.design.booster_tank_id
	check(icon != null and icon.texture != null and icon.texture == ed._part_picture(fitted, "booster_tank"), "tile icon is the fitted booster tank picture")
	var before_tex: Texture2D = icon.texture
	# Open options, swap to Heavy Booster Tank, and check the tile picture changes.
	(tile.find_child("BtnTileMenu", true, false) as Button).pressed.emit()
	await _frames(1)
	var row := ed.options_list.find_child("Variant_heavy_1300", true, false) as Button
	check(row != null, "Heavy Booster Tank row exists")
	if row != null:
		row.pressed.emit()
		await _frames(1)
	check(ed.model.design.booster_tank_id == "heavy_1300", "variant swap selects heavy tank")
	tile = ed.tile_buttons["booster_tank"] as Button
	icon = tile.find_child("Icon", true, false) as TextureRect
	check(icon != null and icon.texture == ed._part_picture("heavy_1300", "booster_tank"), "tile icon follows swapped variant picture")
	check(icon != null and icon.texture != before_tex, "tile icon changes picture on variant swap")
	check(ed._part_picture("heavy_1300", "booster_tank") != null, "heavy tank picture loaded")
	# Loading the same picture again is cached (no new cache entry, no reload).
	var loaded_before := int(ed.get_picture_stats().loaded)
	ed._part_picture("heavy_1300", "booster_tank")
	check(int(ed.get_picture_stats().loaded) == loaded_before, "picture cache hit does not reload")
	# A real tile drag shows the dragged part's picture (not a generic icon).
	(tile.find_child("BtnTileMenu", true, false) as Button).pressed.emit()
	await _frames(1)
	var from: Vector2 = _tile_pt(ed, "booster_tank")
	var to: Vector2 = _slot_pt(ed, "booster_engine")
	await _touch(0, from, true)
	await _move(0, from, from + Vector2(18, 0), 2)
	await _move(0, from + Vector2(18, 0), to, 6)
	await _settle(0, to)
	await _frames(1)
	check(ed.drag_picture.visible and ed.drag_picture_icon.texture == ed._part_picture("heavy_1300", "booster_tank"), "drag follower shows the dragged part's own picture")
	check(ed.drag_picture_icon.size.x >= 44.0 and ed.drag_picture_icon.size.x <= 64.0, "drag follower picture is 44-64 px: " + str(ed.drag_picture_icon.size))
	check(ed.drag_picture_label.text == "Heavy Booster Tank", "drag follower label names the part: " + ed.drag_picture_label.text)
	# Picture is clamped inside the 844x390 view while following the finger.
	check(ed.drag_picture.position.x >= 0.0 and ed.drag_picture.position.y >= 0.0 and ed.drag_picture.position.x + ed.drag_picture.size.x <= 844.0 and ed.drag_picture.position.y + ed.drag_picture.size.y <= 390.0, "drag follower stays inside the screen: " + str(ed.drag_picture.position))
	await _touch(0, to, false)
	await _frames(2)
	check(not ed.drag_picture.visible, "drag follower hides after drop")
	ed.queue_free()
	await _frames(2)

func _inside(rect: Rect2, vp: Vector2, label: String) -> void:
	check(rect.size.x > 0.0 and rect.size.y > 0.0, label + " has zero size")
	check(rect.position.x >= -0.5 and rect.position.y >= -0.5, label + " starts outside viewport: " + str(rect))
	check(rect.position.x + rect.size.x <= vp.x + 0.5 and rect.position.y + rect.size.y <= vp.y + 0.5, label + " ends outside viewport: " + str(rect))

func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and a.end.x > b.position.x + 0.5 and a.position.y < b.end.y - 0.5 and a.end.y > b.position.y + 0.5

func _test_layout_844() -> void:
	# Agency-style top bar (LAUNCH) at 844x390.
	var pair = await _make_editor(Design.default_design(), true)
	var ed = pair[0]
	var vp := Vector2(844, 390)
	var title_rect: Rect2 = ed.lbl_title.get_global_rect()
	var name_rect: Rect2 = ed.lbl_design.get_global_rect()
	var launch_rect: Rect2 = ed.btn_use.get_global_rect()
	var back_rect: Rect2 = ed.btn_back.get_global_rect()
	print("R38_RECT title=%s name=%s launch=%s" % [str(title_rect), str(name_rect), str(launch_rect)])
	_inside(title_rect, vp, "title")
	_inside(name_rect, vp, "rocket name")
	_inside(launch_rect, vp, "LAUNCH")
	check(ed.btn_use.text == "LAUNCH", "action reads LAUNCH in agency mode")
	check(not _overlap(title_rect, name_rect), "title and rocket name do not overlap: %s vs %s" % [str(title_rect), str(name_rect)])
	check(not _overlap(name_rect, back_rect), "rocket name and MENU do not overlap: %s vs %s" % [str(name_rect), str(back_rect)])
	check(name_rect.position.x >= title_rect.end.x + 2.0, "rocket name starts clear of the title")
	check(name_rect.size.x >= 100.0, "rocket name has room for the full name: " + str(name_rect.size))
	var title_font: Font = ed.lbl_title.get_theme_font("font") as Font
	var title_w: float = title_font.get_string_size("HANGAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	check(title_w <= title_rect.size.x + 0.5, "HANGAR title text fits its rect: %.1f <= %.1f" % [title_w, title_rect.size.x])
	var name_font: Font = ed.lbl_design.get_theme_font("font") as Font
	var name_w: float = name_font.get_string_size(str(ed.model.design.design_name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	check(name_w <= name_rect.size.x + 0.5, "rocket name text fits its rect: %.1f <= %.1f" % [name_w, name_rect.size.x])
	# Top-bar controls do not overlap each other and stay on screen.
	var top_btns: Array = [ed.btn_back, ed.btn_undo, ed.btn_remove, ed.btn_save, ed.btn_use]
	for i in top_btns.size():
		var b := top_btns[i] as Button
		_inside(b.get_global_rect(), vp, "top button " + str(b.name))
		check(b.size.x >= 44.0 and b.size.y == 44.0, "top button >= 44 px: " + str(b.name) + " " + str(b.size))
		for j in range(i + 1, top_btns.size()):
			var b2 := top_btns[j] as Button
			check(not _overlap(b.get_global_rect(), b2.get_global_rect()), "top buttons do not overlap: %s / %s" % [b.name, b2.name])
	for b in top_btns:
		var btn := b as Button
		check(not _overlap(btn.get_global_rect(), name_rect) or btn == ed.btn_use, "rocket name clear of top button " + str(btn.name))
	# Panels and hint bar do not overlap each other or leave the viewport.
	var panel_rects: Array = [
		ed.part_panel.get_global_rect(), ed.hint_bar.get_global_rect(),
		ed.stats_panel.get_global_rect(), ed.top_bar.get_global_rect(),
	]
	for i in panel_rects.size():
		_inside(panel_rects[i], vp, "panel %d" % i)
		for j in range(i + 1, panel_rects.size()):
			check(not _overlap(panel_rects[i], panel_rects[j]), "panels %d / %d do not overlap" % [i, j])
	# Hotspots: 44 px, inside free stage, no overlap with each other or panels.
	var free_rect: Rect2 = ed.stage_free_rect()
	var hot_rects: Array = []
	for slot in ed.hotspot_buttons.keys():
		var hb := ed.hotspot_buttons[slot] as Button
		check(hb.visible and hb.size.x >= 44.0 and hb.size.y >= 44.0, "hotspot %s is 44 px" % str(slot))
		_inside(hb.get_global_rect(), vp, "hotspot " + str(slot))
		check(free_rect.encloses(hb.get_global_rect()), "hotspot %s inside free stage: %s vs %s" % [str(slot), str(hb.get_global_rect()), str(free_rect)])
		for pr in panel_rects:
			check(not _overlap(hb.get_global_rect(), pr as Rect2), "hotspot %s clear of panel" % str(slot))
		for hr in hot_rects:
			check(not _overlap(hb.get_global_rect(), hr as Rect2), "hotspots do not overlap: " + str(slot))
		hot_rects.append(hb.get_global_rect())
	# Every visible button in the hangar stays inside the viewport (no clipped control).
	var clipped: Array = []
	for raw in ed.ui.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var r: Rect2 = b.get_global_rect()
		if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > vp.x + 0.5 or r.end.y > vp.y + 0.5:
			clipped.append("%s=%s" % [str(b.name), str(r)])
		if b.size.x < 44.0 or b.size.y < 44.0:
			clipped.append("small %s=%s" % [str(b.name), str(b.size)])
	check(clipped.is_empty(), "no visible hangar button is clipped or under 44 px: " + str(clipped))
	# Standalone (USE) bar also keeps title/name/buttons in place.
	ed.queue_free()
	await _frames(2)
	var pair2 = await _make_editor(Design.default_design(), false)
	ed = pair2[0]
	_inside(ed.lbl_title.get_global_rect(), vp, "standalone title")
	_inside(ed.lbl_design.get_global_rect(), vp, "standalone rocket name")
	_inside(ed.btn_use.get_global_rect(), vp, "standalone USE")
	check(not _overlap(ed.lbl_title.get_global_rect(), ed.lbl_design.get_global_rect()), "standalone title/name no overlap")
	ed.queue_free()
	await _frames(2)

func _test_campaign_step1() -> void:
	# Real RocketMath numbers for the starter Coastal Standard and unchanged
	# Earth Orbit mission requirement.
	var design = Design.default_design()
	var ids: Array = RocketMath.combo_ids_from_design(design)
	var c: Dictionary = RocketMath.combo_from_design(design)
	var coastal_def: Dictionary = MissionDefs.get_def("earth_coastal_01")
	var orbit_def: Dictionary = MissionDefs.get_def("earth_orbit_01")
	if orbit_def.is_empty():
		# GameManager uses the real leo_earth mission definition for the
		# earth_orbit_01 card when no separate earth_orbit_01 def exists.
		orbit_def = MissionDefs.get_def("leo_earth")
	check(not coastal_def.is_empty() and not orbit_def.is_empty(), "real mission definitions exist")
	var code_coastal: int = RocketMath.evaluate_mission(ids, coastal_def)
	var code_orbit: int = RocketMath.evaluate_mission(ids, orbit_def)
	check(code_coastal == 0, "starter Coastal Standard passes campaign step 1: code=%d" % code_coastal)
	check(code_orbit == 0, "starter Coastal Standard passes Earth Orbit with real RocketMath: code=%d" % code_orbit)
	check(design.ship_engine_id == "vacuum_9", "starter ship engine is Vacuum Nine: " + design.ship_engine_id)
	check(ids.has("vacuum_9"), "real combo ids include vacuum_9")
	var dv1: float = RocketMath.dv1_ideal(c)
	var dv2_0: float = RocketMath.dv2_ideal(c, 0.0)
	var dv_total: float = dv1 + dv2_0
	var need_orbit := float(orbit_def.get("dv_budget", 0.0))
	print("R38_CAMPAIGN dv1=%.4f dv2_0kg=%.4f total=%.4f mission_dv_budget=%.4f margin=%.4f required=%.4f" % [dv1, dv2_0, dv_total, need_orbit, RocketMath.MARGIN, RocketMath.MARGIN * need_orbit])
	check(dv1 > 3200.0 and dv1 < 3500.0, "starter real booster delta-v: %.1f" % dv1)
	check(dv_total > 10000.0 and dv_total < 11000.0, "starter real total delta-v: %.1f" % dv_total)
	check(dv_total >= RocketMath.MARGIN * need_orbit, "starter real delta-v clears the mission margin: %.1f >= %.1f" % [dv_total, RocketMath.MARGIN * need_orbit])
	# Requirement was not lowered: the real Orbit mission still carries the
	# RocketMath orbit delta-v budget. No mission definition file was edited.
	check(need_orbit > 0.0 and absf(need_orbit - RocketMath.dv_orbit(2)) < 0.01, "Earth Orbit requirement is the real RocketMath orbit budget: %.1f" % need_orbit)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(844, 390)
	await _frames(2)
	await _test_stacking_drop_path()
	await _test_pictures()
	await _test_layout_844()
	_test_campaign_step1()
	print("ROUND38_HANGAR_ROUND_CHECKS: %d checks, %d failures" % [checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)
