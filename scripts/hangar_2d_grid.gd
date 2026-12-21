extends RefCounted
## Round 50: pure blue-grid layout for the 2D hangar.
## One cell = 5 m wide x 10 m high. The stack is snapped to whole cells.
## Grid is 18 cols x 14 rows, anchored to the stage panel, never screen-fixed.

const Catalog = preload("res://scripts/part_catalog.gd")

const GRID_COLS := 18
const GRID_ROWS := 14
const CELL_MAX := 15.0
const CELL_WIDTH_M := 5.0
const CELL_HEIGHT_M := 10.0
const LABEL_BAND := 16.0
const BADGE_MARGIN := 18.0
const MIN_PAD := 44.0
const GRID_ALPHA := 0.14
const GRID_MAJOR_ALPHA := 0.26
const PAD_LINE_ALPHA := 0.45
const MAJOR_EVERY := 5
const LEGEND_TEXT := "1 square = 5 m wide, 10 m high"
const GRID_COLOR := Color(0.403922, 0.847059, 0.937255, 1.0) # #67D8EF
const INK_COLOR := Color(0.0392157, 0.0666667, 0.109804, 1.0) # #0A111C
const LEGEND_COLOR := Color(0.435294, 0.494118, 0.568627, 1.0) # #6F7E91
const HEIGHT_COLOR := Color(0.654902, 0.705882, 0.768627, 1.0) # #A7B4C4
const DEFAULT_TANK := "standard_850"
const DEFAULT_NOSE := "starship_nose"
const DEFAULT_SHIP_ENGINE := "vacuum_9"
const DEFAULT_SHIP_TANK := "standard_300"

static func find_part(part_id: String) -> Dictionary:
	if part_id == "":
		return {}
	for cat in Catalog.CATEGORIES:
		var p: Dictionary = Catalog.get_part(str(cat), part_id)
		if not p.is_empty():
			return p
	return {}

static func rows_for(part_id: String) -> int:
	var p := find_part(part_id)
	if p.is_empty():
		return 1
	var length_m := float(p.get("length_m", 0.0))
	return maxi(1, int(round(length_m / CELL_HEIGHT_M)))

static func cols_for(part_id: String) -> int:
	var p := find_part(part_id)
	if p.is_empty():
		return 1
	var radius_m := float(p.get("radius_m", 0.0))
	if radius_m <= 0.0:
		return 1
	return maxi(1, int(round((radius_m * 2.0) / CELL_WIDTH_M)))

## Every catalog part snaps to at least 1 cell each way.
static func snap_cells(part_id: String) -> Vector2i:
	return Vector2i(cols_for(part_id), rows_for(part_id))

static func valid_part(category: String, part_id: String) -> bool:
	if part_id == "":
		return false
	return not Catalog.get_part(category, part_id).is_empty()

static func stage_two_present(design) -> bool:
	if design == null:
		return false
	return valid_part("ship_engine", str(design.get_slot_id("ship_engine"))) and valid_part("ship_tank", str(design.get_slot_id("ship_tank")))

static func _center_col(span: int) -> int:
	# Columns are 0-based; a 2-col tank fills cols 8 and 9 (1-based 9 and 10).
	return 9 - int((span + 1) / 2)

static func stack_layout(design, two_stage: bool = false) -> Dictionary:
	var blocks: Array = []
	var be_id := str(design.get_slot_id("booster_engine")) if design != null else ""
	var bt_id := str(design.get_slot_id("booster_tank")) if design != null else ""
	var nose_id := str(design.get_slot_id("nose")) if design != null else ""
	var fins_id := str(design.get_slot_id("fins")) if design != null else ""
	var se_id := str(design.get_slot_id("ship_engine")) if design != null else ""
	var st_id := str(design.get_slot_id("ship_tank")) if design != null else ""
	var be_filled := valid_part("booster_engine", be_id)
	var bt_filled := valid_part("booster_tank", bt_id)
	var nose_filled := valid_part("nose", nose_id)
	var fins_filled := valid_part("fins", fins_id)
	var se_filled := valid_part("ship_engine", se_id)
	var st_filled := valid_part("ship_tank", st_id)
	var stage2 := two_stage and se_filled and st_filled
	var tank_span := cols_for(bt_id if bt_filled else DEFAULT_TANK)
	var tank_rows := rows_for(bt_id if bt_filled else DEFAULT_TANK)
	var tank_col := _center_col(tank_span)
	var row := 1
	blocks.append({"slot": "engine", "category": "booster_engine", "part_id": be_id, "filled": be_filled, "row": row, "rows": 1, "col": tank_col, "cols": tank_span, "stage": 1, "label": "ENGINE"})
	row = 2
	blocks.append({"slot": "tank", "category": "booster_tank", "part_id": bt_id, "filled": bt_filled, "row": row, "rows": tank_rows, "col": tank_col, "cols": tank_span, "stage": 1, "label": "TANK"})
	row += tank_rows
	var stage1_end := row - 1
	var top_col := tank_col
	var top_span := tank_span
	if stage2:
		var ship_span := cols_for(st_id)
		var ship_col := _center_col(ship_span)
		var ship_rows := rows_for(st_id)
		blocks.append({"slot": "ship_engine", "category": "ship_engine", "part_id": se_id, "filled": true, "row": row, "rows": 1, "col": ship_col, "cols": ship_span, "stage": 2, "label": ""})
		row += 1
		blocks.append({"slot": "ship_tank", "category": "ship_tank", "part_id": st_id, "filled": true, "row": row, "rows": ship_rows, "col": ship_col, "cols": ship_span, "stage": 2, "label": ""})
		row += ship_rows
		top_col = ship_col
		top_span = ship_span
	var nose_rows := rows_for(nose_id if nose_filled else DEFAULT_NOSE)
	blocks.append({"slot": "nose", "category": "nose", "part_id": nose_id, "filled": nose_filled, "row": row, "rows": nose_rows, "col": top_col, "cols": top_span, "stage": 2 if stage2 else 1, "label": "NOSE"})
	row += nose_rows
	var total_rows := row - 1
	blocks.append({"slot": "fins_left", "category": "fins", "part_id": fins_id, "filled": fins_filled, "row": 1, "rows": 1, "col": tank_col - 1, "cols": 1, "stage": 1, "label": "FINS"})
	blocks.append({"slot": "fins_right", "category": "fins", "part_id": fins_id, "filled": fins_filled, "row": 1, "rows": 1, "col": tank_col + tank_span, "cols": 1, "stage": 1, "label": "FINS"})
	var height_m := 0.0
	for raw in blocks:
		var b: Dictionary = raw
		var slot := str(b.get("slot", ""))
		if not ["engine", "tank", "ship_engine", "ship_tank", "nose"].has(slot):
			continue
		if not bool(b.get("filled", false)):
			continue
		var part := find_part(str(b.get("part_id", "")))
		height_m += float(part.get("length_m", 0.0))
	var stages: Array = []
	stages.append({"id": "S1", "row_start": 1, "row_end": stage1_end})
	if stage2:
		stages.append({"id": "S2", "row_start": stage1_end + 1, "row_end": total_rows})
	return {
		"blocks": blocks,
		"rows": total_rows,
		"height_m": height_m,
		"height_text": "%d m" % int(round(height_m)),
		"stage2": stage2,
		"stages": stages,
		"separator_row": stage1_end if stage2 else 0,
	}

static func height_text(design, two_stage: bool = false) -> String:
	return str(stack_layout(design, two_stage).get("height_text", "0 m"))

static func max_scroll_px(layout: Dictionary, panel_size: Vector2) -> float:
	var beyond := maxi(0, int(layout.get("rows", 0)) - GRID_ROWS)
	return float(beyond) * cell_px(panel_size)

static func scroll_rows(layout: Dictionary) -> int:
	return maxi(0, int(layout.get("rows", 0)) - GRID_ROWS)

static func cell_px(panel_size: Vector2) -> float:
	var by_w := floorf((panel_size.x - 40.0) / float(GRID_COLS))
	var by_h := floorf((panel_size.y - 18.0) / float(GRID_ROWS))
	return clampf(minf(CELL_MAX, minf(by_w, by_h)), 1.0, CELL_MAX)

static func grid_rect(panel_size: Vector2) -> Rect2:
	var c := cell_px(panel_size)
	var gw := c * float(GRID_COLS)
	var gh := c * float(GRID_ROWS)
	var x := (panel_size.x - gw) * 0.5
	var bottom := panel_size.y - LABEL_BAND
	return Rect2(x, bottom - gh, gw, gh)

static func _block_by_slot(layout: Dictionary, slot: String) -> Dictionary:
	for raw in layout.get("blocks", []):
		var b: Dictionary = raw
		if str(b.get("slot", "")) == slot:
			return b
	return {}

static func block_view_rect(block: Dictionary, panel_size: Vector2, scroll_px: float = 0.0) -> Rect2:
	var c := cell_px(panel_size)
	var gr := grid_rect(panel_size)
	return _block_rect_c(block, gr, c, scroll_px)

static func _block_rect_c(block: Dictionary, gr: Rect2, c: float, scroll: float) -> Rect2:
	var x := gr.position.x + float(block.get("col", 0)) * c
	var row := int(block.get("row", 1))
	var rows := int(block.get("rows", 1))
	var top := gr.end.y - float(row - 1 + rows) * c + scroll
	return Rect2(x, top, float(block.get("cols", 1)) * c, float(rows) * c)

static func _clip_rect(r: Rect2, b: Rect2) -> Rect2:
	var x0 := maxf(r.position.x, b.position.x)
	var y0 := maxf(r.position.y, b.position.y)
	var x1 := minf(r.end.x, b.end.x)
	var y1 := minf(r.end.y, b.end.y)
	if x1 <= x0 + 0.001 or y1 <= y0 + 0.001:
		return Rect2(0, 0, 0, 0)
	return Rect2(x0, y0, x1 - x0, y1 - y0)

static func _overlaps(a: Rect2, b: Rect2) -> bool:
	if a.size.x <= 0.01 or a.size.y <= 0.01 or b.size.x <= 0.01 or b.size.y <= 0.01:
		return false
	return a.position.x < b.end.x - 0.01 and a.end.x > b.position.x + 0.01 and a.position.y < b.end.y - 0.01 and a.end.y > b.position.y + 0.01

static func _expand_inside(block: Rect2, bounds: Rect2, min_side: float) -> Rect2:
	var out := block
	for axis in 2:
		var lo := block.position.x if axis == 0 else block.position.y
		var hi := block.end.x if axis == 0 else block.end.y
		var b_lo := bounds.position.x if axis == 0 else bounds.position.y
		var b_hi := bounds.end.x if axis == 0 else bounds.end.y
		var size := hi - lo
		if size < min_side:
			size = min_side
		var pos := (lo + hi) * 0.5 - size * 0.5
		pos = clampf(pos, b_lo, maxf(b_lo, b_hi - size))
		if axis == 0:
			out.position.x = pos
			out.size.x = size
		else:
			out.position.y = pos
			out.size.y = size
	return _clip_rect(out, bounds)

## Places one pad: inside bounds, at least 44 px on one axis, never over another pad.
static func _place_pad(block: Rect2, bounds: Rect2, placed: Array) -> Rect2:
	var r := _expand_inside(block, bounds, MIN_PAD)
	if r.size.x <= 0.01 or r.size.y <= 0.01:
		return Rect2(0, 0, 0, 0)
	for _pass in 4:
		var changed := false
		for raw in placed:
			var p: Rect2 = raw
			if not _overlaps(r, p):
				continue
			changed = true
			var same_col := absf(r.position.x - p.position.x) < 0.5 and absf(r.size.x - p.size.x) < 0.5
			if same_col:
				var r_mid := r.position.y + r.size.y * 0.5
				var p_mid := p.position.y + p.size.y * 0.5
				if r_mid >= p_mid:
					var new_top := maxf(r.position.y, p.end.y)
					r.size.y = r.end.y - new_top
					r.position.y = new_top
				else:
					var new_bottom := minf(r.end.y, p.position.y)
					r.size.y = new_bottom - r.position.y
				if r.size.y <= 0.01:
					return Rect2(0, 0, 0, 0)
			else:
				var r_cx := r.position.x + r.size.x * 0.5
				var p_cx := p.position.x + p.size.x * 0.5
				if r_cx >= p_cx:
					var new_left := maxf(r.position.x, p.end.x)
					r.size.x = r.end.x - new_left
					r.position.x = new_left
				else:
					var new_right := minf(r.end.x, p.position.x)
					r.size.x = new_right - r.position.x
				if r.size.x <= 0.01:
					return Rect2(0, 0, 0, 0)
		if not changed:
			break
	# Grow shorter axis away from the blocking pad, if bounds and neighbours allow.
	if r.size.y < MIN_PAD and r.size.x >= MIN_PAD - 0.01:
		var lacking := MIN_PAD - r.size.y
		var up := Rect2(r.position.x, r.position.y - lacking, r.size.x, MIN_PAD)
		var down := Rect2(r.position.x, r.position.y, r.size.x, MIN_PAD)
		for cand in [up, down]:
			var c: Rect2 = cand
			if c.position.y < bounds.position.y - 0.01 or c.end.y > bounds.end.y + 0.01:
				continue
			var ok := true
			for raw2 in placed:
				if _overlaps(c, raw2 as Rect2):
					ok = false
					break
			if ok:
				r = c
				break
	return r

## Borrow space from a neighbour pad when a slot still has less than 44 px in one axis.
static func _fill_short_pads(pads: Dictionary, order: Array, bounds: Rect2, horizontal_enabled: bool = false) -> void:
	for key in order:
		var r: Rect2 = pads.get(key, Rect2(0, 0, 0, 0))
		if r.size.x <= 0.01 or r.size.y <= 0.01:
			continue
		for axis in 2:
			if axis == 0 and not horizontal_enabled:
				continue
			var short_side := r.size.x if axis == 0 else r.size.y
			if short_side >= MIN_PAD - 0.01:
				continue
			var other_side := r.size.y if axis == 0 else r.size.x
			if other_side < MIN_PAD - 0.01:
				continue
			var lacking := MIN_PAD - short_side
			for dir in [1.0, -1.0]:
				for nkey in order:
					if str(nkey) == str(key):
						continue
					var n: Rect2 = pads.get(nkey, Rect2(0, 0, 0, 0))
					if n.size.x <= 0.01 or n.size.y <= 0.01:
						continue
					var same_col := absf(r.position.x - n.position.x) < 0.5 and absf(r.size.x - n.size.x) < 0.5
					if axis == 1 and not same_col:
						continue
					if axis == 0 and same_col:
						continue
					# Check n touches r on the chosen side.
					var touching := false
					if axis == 1:
						touching = absf(r.end.y - n.position.y) < 0.5 if dir > 0.0 else absf(r.position.y - n.end.y) < 0.5
					else:
						touching = absf(r.end.x - n.position.x) < 0.5 if dir > 0.0 else absf(r.position.x - n.end.x) < 0.5
					if not touching:
						continue
					var n_len := n.size.y if axis == 1 else n.size.x
					var give := minf(lacking, maxf(0.0, n_len - MIN_PAD))
					if give <= 0.01:
						continue
					if axis == 1:
						if dir > 0.0:
							r.size.y += give
							n.position.y += give
							n.size.y -= give
						else:
							r.position.y -= give
							r.size.y += give
							n.size.y -= give
					else:
						if dir > 0.0:
							r.size.x += give
							n.position.x += give
							n.size.x -= give
						else:
							r.position.x -= give
							r.size.x += give
							n.size.x -= give
					pads[nkey] = n
					lacking -= give
					if lacking <= 0.01:
						break
				if lacking <= 0.01:
					break
			var raw_pad: Rect2 = _clip_rect(r, bounds)
			r = raw_pad
			pads[key] = r

## Panel-local tap pads for the five interactive slots. Hidden slots get Rect2().
static func pads(layout: Dictionary, panel_size: Vector2, scroll_px: float = 0.0) -> Dictionary:
	var c := cell_px(panel_size)
	var gr := grid_rect(panel_size)
	var total_rows := int(layout.get("rows", GRID_ROWS))
	var scroll := clampf(scroll_px, 0.0, float(maxi(0, total_rows - GRID_ROWS)) * c)
	var out := {"engine": Rect2(0, 0, 0, 0), "tank": Rect2(0, 0, 0, 0), "nose": Rect2(0, 0, 0, 0), "fins_left": Rect2(0, 0, 0, 0), "fins_right": Rect2(0, 0, 0, 0)}
	var bounds := gr
	var placed: Array = []
	var main_order := ["engine", "tank", "nose"]
	for key in main_order:
		var b := _block_by_slot(layout, str(key))
		if b.is_empty():
			continue
		var blk := _block_rect_c(b, gr, c, scroll)
		var pad := _place_pad(blk, bounds, placed)
		out[key] = pad
		if pad.size.x > 0.01 and pad.size.y > 0.01:
			placed.append(pad)
	_fill_short_pads(out, main_order, bounds, false)
	# Restore non-overlap invariant after borrowing (borrowing only trims neighbours' free side).
	var main_x0 := panel_size.x * 0.5 - MIN_PAD * 0.5
	var main_x1 := panel_size.x * 0.5 + MIN_PAD * 0.5
	for key in ["fins_left", "fins_right"]:
		var b2 := _block_by_slot(layout, str(key))
		if b2.is_empty():
			continue
		var zone := Rect2(gr.position.x, gr.position.y, main_x0 - gr.position.x, gr.size.y)
		if key == "fins_right":
			zone = Rect2(main_x1, gr.position.y, gr.end.x - main_x1, gr.size.y)
		if zone.size.x <= 0.01:
			continue
		var blk2 := _block_rect_c(b2, gr, c, scroll)
		var pad2 := _place_pad(blk2, zone, placed)
		out[key] = pad2
		if pad2.size.x > 0.01 and pad2.size.y > 0.01:
			placed.append(pad2)
	_fill_short_pads(out, ["fins_left", "fins_right"], bounds, false)
	return out

static func badge_rects(layout: Dictionary, panel_size: Vector2, scroll_px: float = 0.0) -> Dictionary:
	var out := {}
	if not bool(layout.get("stage2", false)):
		return out
	var c := cell_px(panel_size)
	var gr := grid_rect(panel_size)
	var total_rows := int(layout.get("rows", GRID_ROWS))
	var scroll := clampf(scroll_px, 0.0, float(maxi(0, total_rows - GRID_ROWS)) * c)
	for raw in layout.get("stages", []):
		var st: Dictionary = raw
		var r0 := int(st.get("row_start", 1))
		var r1 := int(st.get("row_end", 1))
		var center_row := (float(r0) + float(r1)) * 0.5
		var y_center := gr.end.y - (center_row - 0.5) * c + scroll
		var y0 := clampf(y_center - 8.0, gr.position.y, maxf(gr.position.y, gr.end.y - 16.0))
		if y_center < gr.position.y or y_center > gr.end.y:
			out[str(st.get("id", ""))] = Rect2(0, 0, 0, 0)
			continue
		out[str(st.get("id", ""))] = Rect2(2.0, y0, BADGE_MARGIN - 4.0, 16.0)
	return out
