extends SceneTree
## Round 19 (r29) hangar editor probe at 844x390, real renderer, owner save.
## Uses the real editor, records button/tile/hotspot rect sizes and drives the
## part-change path with real mouse events where possible.

const OUT := "/tmp/r29_logs/hang_"
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const HangarModelScript = preload("res://scripts/hangar_editor_model.gd")
var _main: Node = null
var _menu = null
var _gm = null
var _hangar = null
var _shot_i: int = 0


func _initialize() -> void:
	call_deferred("run")


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _shot(tag: String) -> void:
	_shot_i += 1
	await _frames(2)
	var img: Image = get_root().get_texture().get_image()
	var path := "%s%02d_%s.png" % [OUT, _shot_i, tag]
	if img != null and not img.is_empty():
		img.save_png(path)
		print("SHOT ", path)
	else:
		print("SHOT_FAILED ", path)


func _rect(b) -> String:
	if b == null or not is_instance_valid(b):
		return "null"
	var r: Rect2 = b.get_global_rect()
	return "pos=(%.0f,%.0f) size=(%.0fx%.0f) visible=%s" % [r.position.x, r.position.y, r.size.x, r.size.y, str(b.is_visible_in_tree())]


func _click_at(pos: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	Input.parse_input_event(mv)
	await _frames(1)
	var dn := InputEventMouseButton.new()
	dn.position = pos
	dn.global_position = pos
	dn.button_index = MOUSE_BUTTON_LEFT
	dn.pressed = true
	Input.parse_input_event(dn)
	await _frames(2)
	var up := InputEventMouseButton.new()
	up.position = pos
	up.global_position = pos
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	Input.parse_input_event(up)
	await _frames(3)


func _log(tag: String) -> void:
	if _hangar == null:
		return
	var m = _hangar.model
	print("HSTATE[%s] active_chip=%s options_family=%s selected_slot=%s design=(be=%s bt=%s se=%s st=%s nose=%s fins=%s livery=%s) status=[%s] last_ui_event=[%s] undo=%d dragging=%s snap=[%s]" % [
		tag, str(m.active_chip), str(m.options_family), str(m.selected_slot),
		m.design.booster_engine_id, m.design.booster_tank_id, m.design.ship_engine_id, m.design.ship_tank_id,
		m.design.nose_id, m.design.fins_id, m.design.livery_id,
		_hangar.status_label.text, str(_hangar.last_ui_event), m.undo_stack.size(),
		str(_hangar.is_dragging()), str(_hangar.get_drag_snap_slot())])


func run() -> void:
	var rsize := Vector2i(844, 390)
	get_root().content_scale_size = rsize
	get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_root().size = rsize
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(6)
	_menu = _main.get_node("UI/Menu")
	_gm = _main.get_node("GameManager")
	var waited := 0
	while waited < 2400:
		await _frames(1)
		waited += 1
		var title = _menu.get_node_or_null("TitleScreen")
		if title != null and title.visible:
			break
	print("BOOT_WAIT_FRAMES=", waited)
	_menu._open_editor("title")
	await _frames(30)
	_hangar = _menu._hangar_editor
	if _hangar == null or not _hangar.visible:
		print("HANGAR_OPEN_FAILED")
		quit()
		return
	_hangar.apply_layout(Vector2(844, 390))
	await _frames(10)
	await _shot("01_open")
	_log("open")
	print("LAYOUT rects=", str(_hangar.get_layout_rects()))
	for nm in ["btn_back", "btn_undo", "btn_remove", "btn_save", "btn_use", "btn_legacy", "btn_options", "btn_specs", "btn_drag_grip", "btn_sheet_close", "btn_specs_close", "btn_colour_close"]:
		var b = _hangar.get(nm)
		print("BTN %s %s text=[%s]" % [nm, _rect(b), b.text if b != null else ""])
	for cid in _hangar.chip_buttons.keys():
		var cb = _hangar.chip_buttons[cid]
		print("CHIP %s %s text=[%s]" % [cid, _rect(cb), cb.text])
	print("ENGINES_TILES:")
	for fam_id in _hangar.tile_buttons.keys():
		var tb: Button = _hangar.tile_buttons[fam_id]
		var mb: Button = tb.get_node_or_null("BtnTileMenu")
		print("  TILE %s %s   menu_btn %s" % [fam_id, _rect(tb), _rect(mb)])
	for slot in _hangar.hotspot_buttons.keys():
		print("  HOTSPOT %s %s" % [slot, _rect(_hangar.hotspot_buttons[slot])])
	# --- Step 1: place a ship engine by clicking the tile.
	var se_tile: Button = _hangar.tile_buttons.get("ship_engine")
	await _click_at(se_tile.get_global_rect().get_center())
	await _shot("02_ship_engine_tile_click")
	_log("after_ship_engine_tile_click")
	# --- Step 2: options sheet variants.
	print("VARIANTS count=%d" % _hangar.variant_rows.size())
	for vb in _hangar.variant_rows:
		var nm: Label = vb.get_node_or_null("VariantName")
		print("  VARIANT %s text=[%s] %s" % [str(vb.name), nm.text if nm != null else "?", _rect(vb)])
	# Click the 2nd variant (different ship engine).
	if _hangar.variant_rows.size() >= 2:
		var v2: Button = _hangar.variant_rows[1]
		var v2_name: Label = v2.get_node_or_null("VariantName")
		print("CLICK_VARIANT ", str(v2.name), " ", v2_name.text if v2_name != null else "")
		await _click_at(v2.get_global_rect().get_center())
		await _frames(8)
		await _shot("03_after_variant_click")
		_log("after_variant_click")
		await _frames(8)
		await _shot("03b_after_variant_click_settled")
	# --- Step 3: tanks chip -> tile -> colour finish.
	var tank_chip: Button = _hangar.chip_buttons.get("tanks")
	await _click_at(tank_chip.get_global_rect().get_center())
	await _frames(5)
	await _shot("04_tanks_chip")
	_log("tanks_chip")
	print("TANK_TILES:")
	for fam_id in _hangar.tile_buttons.keys():
		var tb: Button = _hangar.tile_buttons[fam_id]
		print("  TILE %s %s" % [fam_id, _rect(tb)])
	var bt_tile: Button = _hangar.tile_buttons.get("booster_tank")
	if bt_tile != null:
		await _click_at(bt_tile.get_global_rect().get_center())
		await _frames(8)
		await _shot("05_booster_tank_selected")
		_log("booster_tank_selected")
		print("COLOUR_STRIP ", _rect(_hangar.colour_strip), " finishes=", _hangar.finish_buttons.size())
		for fid in _hangar.finish_buttons.keys():
			var fb: Button = _hangar.finish_buttons[fid]
			print("  FINISH %s %s" % [fid, _rect(fb)])
		var fkeys: Array = _hangar.finish_buttons.keys()
		if fkeys.size() > 2:
			var fb2: Button = _hangar.finish_buttons[fkeys[2]]
			await _click_at(fb2.get_global_rect().get_center())
			await _frames(8)
			await _shot("06_after_finish_click")
			_log("after_finish_click")
	# --- Step 4: remove a part (select hotspot for fins then REMOVE).
	var fins_hs: Button = _hangar.hotspot_buttons.get("fins")
	if fins_hs != null:
		await _click_at(fins_hs.get_global_rect().get_center())
		await _frames(8)
		_log("after_fins_hotspot_click")
		await _shot("07_fins_selected")
	await _click_at(_hangar.btn_remove.get_global_rect().get_center())
	await _frames(6)
	_log("after_remove_click")
	await _shot("08_after_remove")
	await _click_at(_hangar.btn_undo.get_global_rect().get_center())
	await _frames(6)
	_log("after_undo_click")
	await _shot("09_after_undo")
	# --- Step 5: drag a booster engine tile onto the booster engine attach slot.
	var chip_eng: Button = _hangar.chip_buttons.get("engines")
	await _click_at(chip_eng.get_global_rect().get_center())
	await _frames(5)
	var be_tile: Button = _hangar.tile_buttons.get("booster_engine")
	var hs: Button = _hangar.hotspot_buttons.get("booster_engine")
	var hs_rect: Rect2 = hs.get_global_rect() if hs != null else Rect2()
	print("DRAG from tile ", _rect(be_tile), " to hotspot ", _rect(hs))
	if be_tile != null and hs != null:
		var p0: Vector2 = be_tile.get_global_rect().get_center()
		var p1: Vector2 = hs_rect.get_center()
		var mv0 := InputEventMouseMotion.new()
		mv0.position = p0
		mv0.global_position = p0
		Input.parse_input_event(mv0)
		await _frames(1)
		var dn := InputEventMouseButton.new()
		dn.position = p0
		dn.global_position = p0
		dn.button_index = MOUSE_BUTTON_LEFT
		dn.pressed = true
		Input.parse_input_event(dn)
		await _frames(3)
		for i in range(1, 13):
			var pt: Vector2 = p0.lerp(p1, float(i) / 12.0)
			var mv := InputEventMouseMotion.new()
			mv.position = pt
			mv.global_position = pt
			mv.button_mask = MOUSE_BUTTON_MASK_LEFT
			Input.parse_input_event(mv)
			await _frames(2)
			if i == 6:
				await _shot("10_mid_drag")
			print("  DRAG step %d pt=(%.0f,%.0f) drag=%s snap=[%s]" % [i, pt.x, pt.y, str(_hangar.is_dragging()), str(_hangar.get_drag_snap_slot())])
		var up := InputEventMouseButton.new()
		up.position = p1
		up.global_position = p1
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		Input.parse_input_event(up)
		await _frames(8)
		_log("after_drag_drop")
		await _shot("11_after_drag_drop")
	# --- Step 6: check lock filtering: list families/variants and lock status.
		print("LOCK_CHECK full_game=%s" % str(EntitlementsScript.is_full_unlocked()))
	for cat in ["booster_engine", "ship_engine", "booster_tank", "ship_tank", "nose", "fins"]:
		var parts: Array = HangarModelScript.parts_for_family(cat)
		var ids: Array = []
		for p in parts:
			ids.append("%s:%s" % [str(p.get("id", "")), "ok" if EntitlementsScript.is_part_unlocked(str(p.get("id", ""))) else "LOCKED"])
		print("  LOCK %s -> %s" % [cat, str(ids)])
	print("PROBE_DONE")
	quit()
