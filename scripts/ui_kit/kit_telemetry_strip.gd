class_name KitTelemetryStrip
extends Control
## K2 TelemetryStrip: h 64 (phone 48). 2-5 TelemetryCells: inset box,
## TYPE_LABEL label, mono value + unit, optional thin bar or arrow. Drawn in one _draw().

const MAX_CELLS := 5

var cells: Array = []
var phone: bool = false
var inset: bool = true
var draw_count: int = 0
var tier: int = -1

func _init(p_cells: Array = [], p_phone: bool = false) -> void:
	cells = p_cells.duplicate(true)
	phone = p_phone
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0, strip_height())

func strip_height() -> float:
	return 48.0 if phone else 64.0

func set_phone(value: bool) -> void:
	phone = value
	custom_minimum_size = Vector2(custom_minimum_size.x, strip_height())
	queue_redraw()

func set_cells(p_cells: Array) -> void:
	cells = p_cells.duplicate(true)
	queue_redraw()

func set_cell(index: int, new_cells: Array) -> void:
	cells = new_cells.duplicate(true)
	queue_redraw()

func get_cells() -> Array:
	return cells

func estimated_draw_calls() -> int:
	if cells.is_empty():
		return 1
	var n := mini(cells.size(), MAX_CELLS)
	return 1 + n * 5

func _draw() -> void:
	draw_count += 1
	var r := Rect2(Vector2.ZERO, size)
	var rad := UITokens.RADIUS_CHIP
	if inset:
		draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, rad, 1), r)
	var n := mini(cells.size(), MAX_CELLS)
	if n <= 0:
		return
	var pad_x := 12.0 if phone else 16.0
	var cell_w := (r.size.x - pad_x * 2.0) / float(n)
	var label_y := (r.position.y + (13.0 if phone else 17.0))
	var value_y := (r.position.y + (33.0 if phone else 45.0))
	var compact_font := phone
	for i in n:
		var cell: Dictionary = cells[i] if cells[i] is Dictionary else {}
		var x0 := r.position.x + pad_x + cell_w * float(i)
		if i > 0:
			draw_line(Vector2(x0, r.position.y + 8.0), Vector2(x0, r.end.y - 8.0), UITokens.HAIRLINE, 1.0, true)
		var label := str(cell.get("label", "")).to_upper()
		var color := UITokens.SAND
		UITokens.draw_text(self, Vector2(x0 + 8.0, label_y), label, "micro" if compact_font else "label", color, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL if not compact_font else 0.04)
		var value_txt := str(cell.get("value", "--"))
		var unit_txt := str(cell.get("unit", ""))
		var state := str(cell.get("state", ""))
		var value_color := UITokens.state_accent(state) if state != "" else UITokens.IVORY
		UITokens.draw_text(self, Vector2(x0 + 8.0, value_y), value_txt, "value", value_color)
		if unit_txt != "":
			var vw := UITokens.text_width(value_txt, "value")
			UITokens.draw_text(self, Vector2(x0 + 8.0 + vw + 4.0, value_y), unit_txt, "unit", UITokens.MUTED)
		if cell.has("ratio"):
			var ratio := clampf(float(cell.get("ratio", 0.0)), 0.0, 1.0)
			var bar_rect := Rect2(x0 + 8.0, r.end.y - 9.0, maxf(8.0, cell_w - 22.0), 4.0)
			draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 2, 1), bar_rect)
			var fill_w := maxf(0.0, (bar_rect.size.x - 1.0) * ratio)
			if fill_w > 1.0:
				draw_rect(Rect2(bar_rect.position.x + 0.5, bar_rect.position.y + 0.5, fill_w, 3.0), value_color, true)
		elif cell.has("arrow"):
			var arrow := str(cell.get("arrow", "up"))
			var ax := x0 + 8.0 + UITokens.text_width(value_txt, "value") + 10.0
			var ay := value_y - 7.0
			if arrow == "down":
				draw_colored_polygon(PackedVector2Array([Vector2(ax, ay + 8.0), Vector2(ax - 4.0, ay), Vector2(ax + 4.0, ay)]), value_color)
			else:
				draw_colored_polygon(PackedVector2Array([Vector2(ax, ay - 4.0), Vector2(ax - 4.0, ay + 4.0), Vector2(ax + 4.0, ay + 4.0)]), value_color)
		if i > 0:
			pass
	if not inset:
		# Hairline top rule when used as a bare strip.
		draw_line(Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), UITokens.HAIRLINE, 1.0)
