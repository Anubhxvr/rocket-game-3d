extends Control
## Round 48: 2D side-view hangar. One amber action on this layer.
## Uses Hangar2DModel for every player-visible number and state.

signal closed

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")
const ModelScript = preload("res://scripts/hangar_2d_model.gd")
const DesignScript = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const GridScript = preload("res://scripts/hangar_2d_grid.gd")

class SlotButton extends Button:
	var slot_id: String = ""
	func _init() -> void:
		text = ""
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_stylebox_override("normal", _empty_box())
		add_theme_stylebox_override("hover", _empty_box())
		add_theme_stylebox_override("pressed", _empty_box())
		add_theme_stylebox_override("focus", _empty_box())
		add_theme_stylebox_override("disabled", _empty_box())
	func _empty_box() -> StyleBoxEmpty:
		var sb := StyleBoxEmpty.new()
		return sb

class GridView extends Control:
	const GS = preload("res://scripts/hangar_2d_grid.gd")
	const TT = preload("res://scripts/ui_tokens.gd")
	var layout: Dictionary = {}
	var panel_size: Vector2 = Vector2(300, 214)
	var scroll_px: float = 0.0
	var selected_slot: String = ""
	var two_stage: bool = false
	var scroll_enabled: bool = false
	var scroll_cb: Callable = Callable()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true
		focus_mode = Control.FOCUS_NONE

	func _gui_input(event: InputEvent) -> void:
		if not scroll_enabled:
			return
		var c: float = GS.cell_px(panel_size)
		var delta := 0.0
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				delta = c * 2.0
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				delta = -c * 2.0
			else:
				return
			accept_event()
		elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			delta = -event.relative.y
			accept_event()
		elif event is InputEventScreenDrag:
			delta = -event.relative.y
			accept_event()
		else:
			return
		if scroll_cb.is_valid():
			scroll_cb.call(delta)

	func _block_local(b: Dictionary, c: float, h: float) -> Rect2:
		var x := float(int(b.get("col", 0))) * c
		var top := h - float(int(b.get("row", 1)) - 1 + int(b.get("rows", 1))) * c + scroll_px
		return Rect2(x, top, float(int(b.get("cols", 1))) * c, float(int(b.get("rows", 1))) * c)

	func _draw() -> void:
		if layout.is_empty() or panel_size.x < 10.0:
			return
		var c := GS.cell_px(panel_size)
		var w := float(GS.GRID_COLS) * c
		var h := float(GS.GRID_ROWS) * c
		draw_rect(Rect2(0, 0, w, h), GS.INK_COLOR, true)
		for i in range(GS.GRID_COLS + 1):
			var a := GS.GRID_MAJOR_ALPHA if i % GS.MAJOR_EVERY == 0 else GS.GRID_ALPHA
			var col := Color(GS.GRID_COLOR.r, GS.GRID_COLOR.g, GS.GRID_COLOR.b, a)
			draw_line(Vector2(float(i) * c, 0.0), Vector2(float(i) * c, h), col, 1.0)
		for j in range(GS.GRID_ROWS + 1):
			var a2 := GS.GRID_MAJOR_ALPHA if j % GS.MAJOR_EVERY == 0 else GS.GRID_ALPHA
			var col2 := Color(GS.GRID_COLOR.r, GS.GRID_COLOR.g, GS.GRID_COLOR.b, a2)
			draw_line(Vector2(0.0, float(j) * c), Vector2(w, float(j) * c), col2, 1.0)
		if two_stage:
			var sep_row := int(layout.get("separator_row", 0))
			var sy := h - float(sep_row) * c + scroll_px
			if sy >= 0.0 and sy <= h:
				draw_line(Vector2(0.0, sy), Vector2(w, sy), Color(GS.GRID_COLOR.r, GS.GRID_COLOR.g, GS.GRID_COLOR.b, GS.PAD_LINE_ALPHA), 1.5)
		for raw in layout.get("blocks", []):
			var b: Dictionary = raw
			var r := _block_local(b, c, h)
			if r.end.y < 0.0 or r.position.y > h:
				continue
			if bool(b.get("filled", false)):
				_draw_filled(str(b.get("slot", "")), r)
			else:
				_draw_empty(b, r)
		_draw_selected(c, h)
		draw_line(Vector2(0.0, h - 1.0), Vector2(w, h - 1.0), Color(GS.GRID_COLOR.r, GS.GRID_COLOR.g, GS.GRID_COLOR.b, GS.PAD_LINE_ALPHA), 2.0)

	func _draw_filled(slot: String, r: Rect2) -> void:
		var x0 := r.position.x
		var y0 := r.position.y
		var x1 := r.end.x
		var y1 := r.end.y
		var ww := r.size.x
		var hh := r.size.y
		match slot:
			"tank", "ship_tank":
				draw_rect(r, TT.A_SLATE_PLUS, true)
				draw_rect(r, TT.A_TEXT2, false, 1.5)
				draw_line(Vector2(x0, y0 + hh / 3.0), Vector2(x1, y0 + hh / 3.0), TT.A_CYAN, 1.0)
				draw_line(Vector2(x0, y0 + hh * 2.0 / 3.0), Vector2(x1, y0 + hh * 2.0 / 3.0), TT.A_CYAN, 1.0)
			"nose":
				var pts := PackedVector2Array([Vector2(x0, y1), Vector2((x0 + x1) * 0.5, y0), Vector2(x1, y1)])
				draw_colored_polygon(pts, TT.A_TEXT2)
				draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), TT.A_TEXT1, 1.2)
			"engine", "ship_engine":
				var ep := PackedVector2Array([Vector2(x0 + ww * 0.15, y0), Vector2(x1 - ww * 0.15, y0), Vector2(x1, y1 - hh * 0.1), Vector2(x0, y1 - hh * 0.1)])
				draw_colored_polygon(ep, TT.A_TEXT3)
				draw_polyline(PackedVector2Array([ep[0], ep[1], ep[2], ep[3], ep[0]]), TT.A_TEXT1, 1.2)
				draw_line(Vector2(x0 + ww * 0.35, y1 - hh * 0.1), Vector2(x0 + ww * 0.25, y1), TT.A_CYAN, 1.5)
				draw_line(Vector2(x1 - ww * 0.35, y1 - hh * 0.1), Vector2(x1 - ww * 0.25, y1), TT.A_CYAN, 1.5)
			"fins_left":
				var fl := PackedVector2Array([Vector2(x1, y0), Vector2(x0, y1), Vector2(x1, y1)])
				draw_colored_polygon(fl, TT.A_TEXT3)
				draw_polyline(PackedVector2Array([fl[0], fl[1], fl[2], fl[0]]), TT.A_TEXT2, 1.0)
			"fins_right":
				var fr := PackedVector2Array([Vector2(x0, y0), Vector2(x1, y1), Vector2(x0, y1)])
				draw_colored_polygon(fr, TT.A_TEXT3)
				draw_polyline(PackedVector2Array([fr[0], fr[1], fr[2], fr[0]]), TT.A_TEXT2, 1.0)

	func _draw_empty(b: Dictionary, r: Rect2) -> void:
		var col := Color(TT.A_CYAN.r, TT.A_CYAN.g, TT.A_CYAN.b, 0.85)
		var rr := Rect2(r.position.x + 1.0, r.position.y + 1.0, maxf(1.0, r.size.x - 2.0), maxf(1.0, r.size.y - 2.0))
		var p_tl := rr.position
		var p_tr := Vector2(rr.end.x, rr.position.y)
		var p_br := rr.end
		var p_bl := Vector2(rr.position.x, rr.end.y)
		draw_dashed_line(p_tl, p_tr, col, 2.0, 4.0)
		draw_dashed_line(p_tr, p_br, col, 2.0, 4.0)
		draw_dashed_line(p_br, p_bl, col, 2.0, 4.0)
		draw_dashed_line(p_bl, p_tl, col, 2.0, 4.0)
		var font: Font = TT.a_body_font(true)
		var label := str(b.get("label", ""))
		if rr.size.y >= 26.0:
			var ctr := r.position + r.size * 0.5
			draw_line(ctr + Vector2(-5.0, -6.0), ctr + Vector2(5.0, -6.0), TT.A_CYAN, 1.5)
			draw_line(ctr + Vector2(0.0, -11.0), ctr + Vector2(0.0, -1.0), TT.A_CYAN, 1.5)
			draw_string(font, Vector2(r.position.x, r.end.y - 4.0), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, TT.A_TEXT3)
		elif rr.size.x >= 20.0 and rr.size.y >= 10.0:
			draw_string(font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 4.0), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, TT.A_TEXT3)

	func _draw_selected(c: float, h: float) -> void:
		if selected_slot == "":
			return
		for raw in layout.get("blocks", []):
			var b: Dictionary = raw
			var slot := str(b.get("slot", ""))
			var hit := slot == selected_slot or (selected_slot == "fins" and slot.begins_with("fins"))
			if not hit:
				continue
			var r := _block_local(b, c, h)
			if r.end.y < -4.0 or r.position.y > h + 4.0:
				continue
			draw_rect(Rect2(r.position.x - 2.0, r.position.y - 2.0, r.size.x + 4.0, r.size.y + 4.0), TT.A_AMBER, false, 2.0)
			draw_rect(Rect2(r.end.x - 10.0, r.position.y - 3.0, 8.0, 4.0), TT.A_AMBER, true)

class LegendLabel extends Control:
	const TT = preload("res://scripts/ui_tokens.gd")
	var text: String = ""
	var font_px: int = 12
	var color: Color = Color(0.435294, 0.494118, 0.568627, 1.0)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
	func _draw() -> void:
		if text == "":
			return
		var font: Font = TT.a_body_font(false)
		var baseline := minf(size.y - 2.0, float(font_px) + 1.0)
		draw_string(font, Vector2(0.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, size.x, font_px, color)

class ThumbArt extends Control:
	const TT = preload("res://scripts/ui_tokens.gd")
	var kind: String = "engine"
	func _draw() -> void:
		if size.x < 4.0:
			return
		var cx := size.x * 0.5
		var h := size.y
		if kind == "tank":
			draw_rect(Rect2(cx - 7, 3, 14, h - 6), TT.A_TEXT2, true)
			draw_rect(Rect2(cx - 7, 3, 14, h - 6), TT.A_TEXT1, false, 1.0)
		elif kind == "nose":
			var p := PackedVector2Array([Vector2(cx - 8, h - 3), Vector2(cx, 2), Vector2(cx + 8, h - 3)])
			draw_colored_polygon(p, TT.A_TEXT2)
			draw_polyline(PackedVector2Array([p[0], p[1], p[2], p[0]]), TT.A_TEXT1, 1.0)
		elif kind == "fins":
			var p2 := PackedVector2Array([Vector2(cx - 2, 3), Vector2(cx + 9, h - 4), Vector2(cx - 2, h - 4)])
			draw_colored_polygon(p2, TT.A_TEXT2)
			draw_line(Vector2(cx - 6, 4), Vector2(cx - 6, h - 4), TT.A_TEXT1, 2.0)
		else:
			var p3 := PackedVector2Array([Vector2(cx - 6, 4), Vector2(cx + 6, 4), Vector2(cx + 9, h - 7), Vector2(cx - 9, h - 7)])
			draw_colored_polygon(p3, TT.A_TEXT2)
			draw_polyline(PackedVector2Array([p3[0], p3[1], p3[2], p3[3], p3[0]]), TT.A_TEXT1, 1.0)

var menu = null
var model = null
var visible_close: Callable = Callable()
var compact: bool = true
var _built: bool = false
var _vp: Vector2 = Vector2(844, 390)
var _safe: Rect2 = Rect2(44, 10, 784, 360)
var _last_action: Dictionary = {}
var _launching: bool = false
var _launch_token: int = 0
var _last_launch_result: String = ""
var _last_launch_snapshot: Dictionary = {}

var root_bg: ColorRect = null
var top_back: Button = null
var lbl_title: Label = null
var btn_undo: Button = null
var btn_help: Button = null
var btn_start: Button = null
var progress_panel: Panel = null
var progress_labels: Array = []
var hint_panel: Panel = null
var lbl_hint: Label = null
var btn_target: Button = null
var part_panel: Panel = null
var lbl_part_header: Label = null
var card_buttons: Array = []
var stage_panel: Panel = null
var grid_view: GridView = null
var slot_buttons: Dictionary = {}
var lbl_grid_legend: LegendLabel = null
var lbl_height: Label = null
var lbl_stage1: Label = null
var lbl_stage2: Label = null
var grid_scroll_px: float = 0.0
var grid_layout: Dictionary = {}
var stats_panel: Panel = null
var lbl_status: Label = null
var lbl_dv_label: Label = null
var lbl_dv_value: Label = null
var dv_bar_bg: ColorRect = null
var dv_bar_fill: ColorRect = null
var dv_bar_need: ColorRect = null
var lbl_lift_label: Label = null
var lbl_lift_value: Label = null
var lbl_stat_parts: Label = null
var btn_more: Button = null
var bottom_panel: Panel = null
var lbl_bottom_status: Label = null
var btn_action: Button = null
var scrim: ColorRect = null
var target_sheet: Panel = null
var lbl_target_header: Label = null
var btn_target_close: Button = null
var target_scroll: ScrollContainer = null
var target_rows_box: VBoxContainer = null
var target_rows_ui: Dictionary = {}
var repair_sheet: Panel = null
var lbl_repair_header: Label = null
var btn_repair_close: Button = null
var lbl_repair_msg: Label = null
var lbl_repair_numbers: Label = null
var btn_repair_action: Button = null
var btn_repair_secondary: Button = null
var btn_repair_target: Button = null
var flight_sheet: Panel = null
var lbl_fc_header: Label = null
var btn_fc_close: Button = null
var fc_row_labels: Array = []
var fc_row_values: Array = []
var fc_row_checks: Array = []
var btn_fc_back: Button = null
var btn_fc_launch: Button = null
var lbl_fc_error: Label = null
var fc_snapshot: Dictionary = {}
var advanced_panel: Panel = null
var lbl_adv_header: Label = null
var btn_adv_done: Button = null
var adv_scroll: ScrollContainer = null
var adv_box: VBoxContainer = null
var btn_adv_add_stage: Button = null
var btn_adv_remove_stage: Button = null
var adv_rows_built: bool = false

func _init(menu_ref = null) -> void:
	menu = menu_ref
	name = "Hangar2D"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()

func _label(node_name: String, text: String, font: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _button(node_name: String, text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		Kit.apply_primary(b)
		b.add_theme_font_size_override("font_size", 13)
	else:
		Kit.apply_secondary(b, T.A_RADIUS_CARD)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var sb := Kit.flat_box(T.A_SLATE if state == "normal" or state == "disabled" else T.A_SLATE_PLUS, T.A_RADIUS_CARD, true, 5.0, 0.0)
			b.add_theme_stylebox_override(state, sb)
		b.add_theme_font_size_override("font_size", 12)
	return b

func _text_button(node_name: String, text: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	Kit.apply_secondary(b, T.A_RADIUS_CARD)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := Kit.flat_box(Color(0, 0, 0, 0) if state == "normal" or state == "disabled" else T.A_SLATE, T.A_RADIUS_CARD, false, 6.0, 0.0)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_font_size_override("font_size", 12)
	return b

func _panel(node_name: String, alpha: float = 0.88) -> Panel:
	var p := Panel.new()
	p.name = node_name
	var sb := Kit.flat_box(Color(T.A_INK.r, T.A_INK.g, T.A_INK.b, alpha), T.A_RADIUS_CARD, true, 0.0, 0.0)
	sb.border_color = T.A_LINE
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _build() -> void:
	if _built:
		return
	_built = true
	root_bg = ColorRect.new()
	root_bg.name = "Hangar2DBg"
	root_bg.color = T.A_VOID
	root_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_bg)

	top_back = _text_button("Hangar2DBack", "Back")
	add_child(top_back)
	top_back.pressed.connect(_on_back)
	lbl_title = _label("Hangar2DTitle", "HANGAR", T.a_display_font(), 20, T.A_TEXT1)
	add_child(lbl_title)
	btn_undo = _text_button("Hangar2DUndo", "Undo")
	add_child(btn_undo)
	btn_undo.pressed.connect(_on_undo)
	btn_help = _text_button("Hangar2DHelp", "Help")
	add_child(btn_help)
	btn_help.pressed.connect(func() -> void:
		if menu != null and menu.has_method("show_help_article"):
			menu.show_help_article("hangar_2d"))
	btn_start = _text_button("Hangar2DStartChoice", "Start: Empty pad")
	add_child(btn_start)
	btn_start.pressed.connect(_on_start_choice_pressed)

	progress_panel = _panel("Hangar2DProgress")
	add_child(progress_panel)
	for i in 3:
		var l := _label("Step%d" % (i + 1), "%d %s" % [i + 1, ["Build", "Check", "Launch"][i]], T.a_body_font(true), 12, T.A_TEXT1 if i == 0 else T.A_TEXT2)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		progress_panel.add_child(l)
		progress_labels.append(l)
	hint_panel = _panel("Hangar2DHint")
	add_child(hint_panel)
	lbl_hint = _label("Hangar2DHintText", "Tap a slot, then pick a part.", T.a_body_font(false), 12, T.A_TEXT2)
	lbl_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_hint.clip_text = false
	lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_panel.add_child(lbl_hint)
	btn_target = _text_button("Hangar2DTargetButton", "Target: Earth Orbit")
	add_child(btn_target)
	btn_target.pressed.connect(_on_target_button)

	part_panel = _panel("Hangar2DParts")
	add_child(part_panel)
	lbl_part_header = _label("Hangar2DPartHeader", "ENGINE PARTS", T.a_body_font(true), 12, T.A_TEXT2)
	part_panel.add_child(lbl_part_header)
	for i in 4:
		var b := Button.new()
		b.name = "HangarCard%d" % i
		b.text = ""
		b.focus_mode = Control.FOCUS_ALL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_stylebox_override("normal", Kit.flat_box(T.A_SLATE, 6, true, 0.0, 0.0))
		b.add_theme_stylebox_override("hover", Kit.flat_box(T.A_SLATE_PLUS, 6, true, 0.0, 0.0))
		b.add_theme_stylebox_override("pressed", Kit.flat_box(T.A_SLATE_PLUS, 6, true, 0.0, 0.0))
		b.add_theme_stylebox_override("focus", Kit._focus_box(6, 2.0))
		var th := ThumbArt.new()
		th.name = "Thumb"
		th.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(th)
		var nl := _label("Name", "", T.a_body_font(true), 12, T.A_TEXT1)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.clip_text = false
		nl.max_lines_visible = 2
		b.add_child(nl)
		var el := _label("Effect", "", T.a_mono_font(), 12, T.A_TEXT2)
		b.add_child(el)
		var cl := _label("Check", "✓", T.a_body_font(true), 14, T.A_CYAN)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cl.visible = false
		b.add_child(cl)
		part_panel.add_child(b)
		b.pressed.connect(_on_card_pressed.bind(i))
		card_buttons.append({"button": b, "thumb": th, "name": nl, "effect": el, "check": cl})

	stage_panel = _panel("Hangar2DStage")
	stage_panel.clip_contents = true
	add_child(stage_panel)
	grid_view = GridView.new()
	grid_view.name = "Hangar2DGrid"
	grid_view.scroll_cb = Callable(self, "_scroll_grid_by")
	stage_panel.add_child(grid_view)
	for slot in ["nose", "tank", "engine", "fins_left", "fins_right"]:
		var sb := SlotButton.new()
		sb.name = "Slot_" + slot
		var base_slot := "fins" if slot.begins_with("fins") else str(slot)
		sb.slot_id = base_slot
		sb.pressed.connect(_on_slot_pressed.bind(base_slot))
		grid_view.add_child(sb)
		slot_buttons[slot] = {"button": sb}
	lbl_grid_legend = LegendLabel.new()
	lbl_grid_legend.name = "Hangar2DGridLegend"
	lbl_grid_legend.text = GridScript.LEGEND_TEXT
	lbl_grid_legend.font_px = 12
	lbl_grid_legend.color = GridScript.LEGEND_COLOR
	stage_panel.add_child(lbl_grid_legend)
	lbl_stage1 = _label("Hangar2DStageBadge1", "S1", T.a_body_font(true), 12, T.A_CYAN)
	lbl_stage1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_stage1.visible = false
	stage_panel.add_child(lbl_stage1)
	lbl_stage2 = _label("Hangar2DStageBadge2", "S2", T.a_body_font(true), 12, T.A_CYAN)
	lbl_stage2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_stage2.visible = false
	stage_panel.add_child(lbl_stage2)

	stats_panel = _panel("Hangar2DStats")
	add_child(stats_panel)
	lbl_status = _label("Hangar2DStatus", "NOT READY", T.a_body_font(true), 13, T.A_TEXT1)
	lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_status.clip_text = false
	lbl_status.max_lines_visible = 2
	stats_panel.add_child(lbl_status)
	lbl_height = _label("Hangar2DHeight", "0 m", T.a_mono_font(), 12, GridScript.HEIGHT_COLOR)
	lbl_height.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats_panel.add_child(lbl_height)
	lbl_dv_label = _label("Hangar2DDvLabel", "dv - HAVE / NEED", T.a_body_font(true), 12, T.A_TEXT2)
	stats_panel.add_child(lbl_dv_label)
	lbl_dv_value = _label("Hangar2DDvValue", "0 / 0 m/s", T.a_mono_font(), 18, T.A_TEXT1)
	stats_panel.add_child(lbl_dv_value)
	dv_bar_bg = ColorRect.new()
	dv_bar_bg.name = "DvBarBg"
	dv_bar_bg.color = T.A_SLATE_PLUS
	dv_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.add_child(dv_bar_bg)
	dv_bar_fill = ColorRect.new()
	dv_bar_fill.name = "DvBarFill"
	dv_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.add_child(dv_bar_fill)
	dv_bar_need = ColorRect.new()
	dv_bar_need.name = "DvBarNeed"
	dv_bar_need.color = T.A_TEXT1
	dv_bar_need.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.add_child(dv_bar_need)
	lbl_lift_label = _label("Hangar2DLiftLabel", "LIFT OFF PAD (TWR)", T.a_body_font(true), 12, T.A_TEXT2)
	stats_panel.add_child(lbl_lift_label)
	lbl_lift_value = _label("Hangar2DLiftValue", "0.00 - Too weak", T.a_mono_font(), 14, T.A_TEXT1)
	stats_panel.add_child(lbl_lift_value)
	lbl_stat_parts = _label("Hangar2DPartsCount", "", T.a_body_font(false), 12, T.A_TEXT2)
	stats_panel.add_child(lbl_stat_parts)
	btn_more = _button("Hangar2DMore", "More details", false)
	stats_panel.add_child(btn_more)
	btn_more.pressed.connect(_on_more_pressed)

	bottom_panel = _panel("Hangar2DBottom")
	add_child(bottom_panel)
	lbl_bottom_status = _label("Hangar2DBottomStatus", "", T.a_body_font(false), 13, T.A_TEXT1)
	lbl_bottom_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_bottom_status.clip_text = false
	lbl_bottom_status.max_lines_visible = 2
	bottom_panel.add_child(lbl_bottom_status)
	btn_action = _button("Hangar2DAction", "Choose Engine", true)
	bottom_panel.add_child(btn_action)
	btn_action.pressed.connect(_on_action_pressed)

	scrim = ColorRect.new()
	scrim.name = "Hangar2DScrim"
	scrim.color = Color(0, 0, 0, 0.60)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.visible = false
	add_child(scrim)
	_build_target_sheet()
	_build_repair_sheet()
	_build_flight_sheet()
	_build_advanced_drawer()
	visible = false
	BootTiming.record("hangar_built", -1.0, {"path": "hangar_2d"})
	BootTiming.record("hangar_interactive", -1.0, {"path": "hangar_2d", "prebuilt": true, "visible": false})

func _build_target_sheet() -> void:
	target_sheet = _panel("TargetSheet", 0.98)
	target_sheet.visible = false
	add_child(target_sheet)
	lbl_target_header = _label("TargetHeader", "CHOOSE TARGET", T.a_display_font(), 18, T.A_TEXT1)
	target_sheet.add_child(lbl_target_header)
	btn_target_close = _button("TargetClose", "Close", false)
	target_sheet.add_child(btn_target_close)
	btn_target_close.pressed.connect(_on_sheet_close)
	target_scroll = ScrollContainer.new()
	target_scroll.name = "TargetScroll"
	target_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	target_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	target_sheet.add_child(target_scroll)
	target_rows_box = VBoxContainer.new()
	target_rows_box.name = "TargetRows"
	target_rows_box.add_theme_constant_override("separation", 0)
	target_scroll.add_child(target_rows_box)
	for pid in ModelScript.TARGET_IDS:
		var b := Button.new()
		b.name = "TargetRow_" + str(pid)
		b.text = ""
		b.custom_minimum_size = Vector2(488, 48)
		b.focus_mode = Control.FOCUS_ALL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var nl := _label("Name", "", T.a_body_font(true), 13, T.A_TEXT1)
		var need := _label("Need", "", T.a_body_font(false), 12, T.A_TEXT2)
		var state := _label("State", "", T.a_body_font(true), 12, T.A_TEXT2)
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for c in [nl, need, state]:
			b.add_child(c)
		target_rows_box.add_child(b)
		target_rows_ui[str(pid)] = {"button": b, "name": nl, "need": need, "state": state}
		b.pressed.connect(_on_target_row.bind(str(pid)))

func _build_repair_sheet() -> void:
	repair_sheet = _panel("RepairSheet", 0.98)
	repair_sheet.visible = false
	add_child(repair_sheet)
	lbl_repair_header = _label("RepairHeader", "FIX THIS ROCKET", T.a_display_font(), 18, T.A_TEXT1)
	repair_sheet.add_child(lbl_repair_header)
	btn_repair_close = _button("RepairClose", "Close", false)
	repair_sheet.add_child(btn_repair_close)
	btn_repair_close.pressed.connect(_on_sheet_close)
	lbl_repair_msg = _label("RepairMessage", "", T.a_body_font(false), 14, T.A_TEXT1)
	lbl_repair_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_repair_msg.clip_text = false
	lbl_repair_msg.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	lbl_repair_msg.max_lines_visible = 4
	repair_sheet.add_child(lbl_repair_msg)
	lbl_repair_numbers = _label("RepairNumbers", "", T.a_mono_font(), 12, T.A_TEXT2)
	repair_sheet.add_child(lbl_repair_numbers)
	btn_repair_action = _button("RepairAction", "Use part", true)
	repair_sheet.add_child(btn_repair_action)
	btn_repair_action.pressed.connect(_on_action_pressed)
	btn_repair_secondary = _button("RepairSecondary", "Choose a tank myself", false)
	repair_sheet.add_child(btn_repair_secondary)
	btn_repair_secondary.pressed.connect(_on_repair_secondary)
	btn_repair_target = _button("RepairChangeTarget", "Change Target", false)
	repair_sheet.add_child(btn_repair_target)
	btn_repair_target.pressed.connect(func() -> void: _on_target_button())

func _build_flight_sheet() -> void:
	flight_sheet = _panel("FlightCheckSheet", 0.98)
	flight_sheet.visible = false
	add_child(flight_sheet)
	lbl_fc_header = _label("FlightCheckHeader", "FLIGHT CHECK", T.a_display_font(), 18, T.A_TEXT1)
	flight_sheet.add_child(lbl_fc_header)
	btn_fc_close = _button("FlightCheckClose", "Close", false)
	flight_sheet.add_child(btn_fc_close)
	btn_fc_close.pressed.connect(_on_sheet_close)
	for i in 3:
		var ll := _label("FlightCheckLabel%d" % i, "", T.a_body_font(false), 13, T.A_TEXT2)
		var vl := _label("FlightCheckValue%d" % i, "", T.a_body_font(true), 13, T.A_TEXT1)
		var cl := _label("FlightCheckMark%d" % i, "✓", T.a_body_font(true), 16, T.A_GO)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		flight_sheet.add_child(ll)
		flight_sheet.add_child(vl)
		flight_sheet.add_child(cl)
		fc_row_labels.append(ll)
		fc_row_values.append(vl)
		fc_row_checks.append(cl)
	lbl_fc_error = _label("FlightCheckError", "", T.a_body_font(false), 12, T.A_STOP)
	lbl_fc_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_fc_error.clip_text = false
	flight_sheet.add_child(lbl_fc_error)
	btn_fc_back = _button("FlightCheckBack", "Back to Build", false)
	flight_sheet.add_child(btn_fc_back)
	btn_fc_back.pressed.connect(_on_fc_back)
	btn_fc_launch = _button("FlightCheckLaunch", "Launch", true)
	flight_sheet.add_child(btn_fc_launch)
	btn_fc_launch.pressed.connect(_on_launch_pressed)

func _build_advanced_drawer() -> void:
	advanced_panel = _panel("AdvancedDrawer", 0.96)
	advanced_panel.visible = false
	add_child(advanced_panel)
	lbl_adv_header = _label("AdvancedHeader", "ADVANCED", T.a_display_font(), 18, T.A_TEXT1)
	advanced_panel.add_child(lbl_adv_header)
	btn_adv_done = _button("AdvancedDone", "Done", true)
	advanced_panel.add_child(btn_adv_done)
	btn_adv_done.pressed.connect(_on_adv_done)
	adv_scroll = ScrollContainer.new()
	adv_scroll.name = "AdvancedScroll"
	adv_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	adv_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	advanced_panel.add_child(adv_scroll)
	adv_box = VBoxContainer.new()
	adv_box.name = "AdvancedContent"
	adv_box.add_theme_constant_override("separation", 6)
	adv_scroll.add_child(adv_box)

func _adv_label(text: String, mono: bool = false) -> Label:
	var l := _label("AdvLabel", text, T.a_mono_font() if mono else T.a_body_font(false), 12, T.A_TEXT1 if mono else T.A_TEXT2)
	l.clip_text = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(0, 18)
	return l

func _refresh_advanced() -> void:
	if advanced_panel == null:
		return
	advanced_panel.visible = model != null and bool(model.advanced_open)
	if model == null or not bool(model.advanced_open):
		return
	var info: Dictionary = model.advanced_info()
	if adv_rows_built:
		return
	adv_rows_built = true
	for ch in adv_box.get_children():
		ch.queue_free()
	adv_box.add_child(_adv_label("dv · %s" % str(info.get("dv", "")), true))
	adv_box.add_child(_adv_label(str(info.get("dv_line", ""))))
	for tile in info.get("tiles", []):
		var row: Array = tile
		adv_box.add_child(_adv_label("%s  %s" % [str(row[0]), str(row[1])], true))
	for sr in info.get("stage_rows", []):
		var srow: Dictionary = sr
		adv_box.add_child(_adv_label("DECOUPLER BAND"))
		adv_box.add_child(_adv_label("%s · %s" % [str(srow.get("name", "")), str(srow.get("dv", ""))], true))
		adv_box.add_child(_adv_label("%s · %s · %s" % [str(srow.get("dry", "")), str(srow.get("wet", "")), str(srow.get("fuel", ""))]))
	btn_adv_add_stage = _button("AdvancedAddStage", "Add stage", false)
	btn_adv_add_stage.custom_minimum_size = Vector2(296, 44)
	btn_adv_add_stage.disabled = not bool(info.get("can_add_stage", false))
	btn_adv_add_stage.pressed.connect(_on_adv_add_stage)
	adv_box.add_child(btn_adv_add_stage)
	btn_adv_remove_stage = _button("AdvancedRemoveStage", "Remove last stage", false)
	btn_adv_remove_stage.custom_minimum_size = Vector2(296, 44)
	btn_adv_remove_stage.visible = bool(info.get("can_remove_stage", false))
	btn_adv_remove_stage.pressed.connect(_on_adv_remove_stage)
	adv_box.add_child(btn_adv_remove_stage)
	adv_box.add_child(_adv_label("FULL PART LIST"))
	for row2 in info.get("part_rows", []):
		adv_box.add_child(_adv_label(str(row2)))

func _on_more_pressed() -> void:
	if model == null or _launching:
		return
	if bool(model.advanced_open):
		model.close_advanced()
	else:
		model.open_advanced()
	if menu != null and menu.has_method("_play_ui"):
		menu._play_ui("ui.tap")
	refresh()

func _on_adv_done() -> void:
	if model == null:
		return
	model.close_advanced()
	if menu != null and menu.has_method("_play_ui"):
		menu._play_ui("ui.tap")
	refresh()

func _on_adv_add_stage() -> void:
	if model != null and model.add_stage():
		adv_rows_built = false
		refresh()

func _on_adv_remove_stage() -> void:
	if model != null and model.remove_last_stage():
		adv_rows_built = false
		refresh()

func _on_start_choice_pressed() -> void:
	if model == null or _launching:
		return
	var next := ModelScript.START_EMPTY if str(model.start_choice_label()).contains("First Rocket") else ModelScript.START_FIRST
	model.apply_start_choice(next)
	adv_rows_built = false
	if menu != null and menu.has_method("_play_ui"):
		menu._play_ui("ui.tap")
	refresh()

func open(design = null, target_id: String = "earth") -> void:
	_last_launch_result = ""
	_launching = false
	adv_rows_built = false
	model = ModelScript.new(design, target_id)
	_apply_saved_slot_if_any()
	model.layer = ""
	visible = true
	refresh()
	apply_layout(_vp if _vp.x > 0.0 else Vector2(844, 390))
	if _vp.x <= 0.0:
		_vp = Vector2(844, 390)

func _apply_saved_slot_if_any() -> void:
	# Keep a complete existing saved design intact. A fresh or incomplete design
	# opens as the guided empty pad.
	if model != null and not model.is_complete_for_flight():
		model.hint_visible = true

func load_design(design, target_id: String = "earth") -> void:
	adv_rows_built = false
	model = ModelScript.new(design, target_id, ModelScript.START_EMPTY)
	model.layer = ""
	visible = true
	refresh()
	apply_layout(_vp)
	visible = true

func close() -> void:
	_launch_token += 1
	_launching = false
	visible = false
	closed.emit()

func _on_back() -> void:
	if menu != null and menu.has_method("_play_ui"):
		menu._play_ui("ui.back")
	close()

func _on_undo() -> void:
	if model != null and model.undo():
		if menu != null and menu.has_method("_play_ui"):
			menu._play_ui("ui.tap")
		refresh()

func _on_slot_pressed(slot: String) -> void:
	if model == null or _launching:
		return
	if slot == "fins" and model.layer == "target":
		return
	model.close_layer()
	if model.select_slot(slot):
		if menu != null and menu.has_method("_play_ui"):
			menu._play_ui("ui.tap")
	refresh()

func _on_card_pressed(index: int) -> void:
	if model == null or _launching:
		return
	var rows: Array = model.cards(str(model.selected_slot))
	if index < 0 or index >= rows.size():
		return
	var card: Dictionary = rows[index]
	if bool(card.get("equipped", false)):
		return
	var before: Dictionary = model.evaluate()
	var changed: bool = model.install(str(model.selected_slot), str(card.get("id", "")))
	if not changed:
		return
	_last_action = {"delta": float(model.evaluate().get("have_dv", 0.0)) - float(before.get("have_dv", 0.0)), "time_ms": Time.get_ticks_msec()}
	if menu != null and menu.has_method("_play_part_place"):
		menu._play_part_place()
	refresh()

func _on_target_button() -> void:
	if model == null or _launching:
		return
	model.open_target()
	refresh()

func _on_target_row(pid: String) -> void:
	if model == null:
		return
	model.open_target()
	model.set_target(pid)
	if menu != null and menu.has_method("_play_ui"):
		menu._play_ui("ui.tap")
	refresh()

func _on_sheet_close() -> void:
	if model == null:
		return
	model.close_layer()
	refresh()

func _on_repair_secondary() -> void:
	if model == null:
		return
	var rep: Dictionary = model.repair_info()
	if str(rep.get("secondary_action_id", "")) == "change_target":
		model.open_target()
		refresh()
		return
	if str(rep.get("secondary_action_id", "")) == "repair_apply_lighter":
		model.apply_repair(rep.get("secondary_repair", {}))
		model.close_layer()
		adv_rows_built = false
		refresh()
		return
	var slot := str(rep.get("slot", "tank"))
	model.close_layer()
	model.select_slot(slot)
	refresh()

func _on_fc_back() -> void:
	_on_sheet_close()

func _on_action_pressed() -> void:
	if model == null or _launching:
		return
	var ro: Dictionary = model.readout()
	var id := str(ro.get("action_id", ""))
	if id == "choose":
		var slot := str(ro.get("missing_slot", "engine"))
		if slot == "stage":
			model.add_stage()
		else:
			model.selected_slot = slot
		refresh()
	elif id == "fix":
		model.open_repair()
		refresh()
	elif id == "check_flight":
		if model.open_flight_check():
			refresh()
	elif id == "launch":
		_on_launch_pressed()
	elif id == "repair_apply":
		var rep: Dictionary = model.repair_info()
		if bool(rep.get("has_fix", false)):
			model.apply_repair(rep)
			model.close_layer()
			adv_rows_built = false
		refresh()
	elif id == "repair_slot":
		var reps: Dictionary = model.repair_info()
		var slot2 := str(reps.get("slot", "engine"))
		model.close_layer()
		if slot2 == "stage":
			model.add_stage()
		else:
			model.selected_slot = slot2
		refresh()
	elif id == "add_stage":
		model.add_stage()
		model.close_layer()
		refresh()
	elif id == "change_target":
		model.open_target()
		refresh()

func _on_launch_pressed() -> void:
	if model == null or _launching or _launch_token < 0:
		return
	if str(model.layer) != "flight_check":
		return
	_launching = true
	_launch_token += 1
	var token := _launch_token
	fc_snapshot = model.launch_design_snapshot()
	_last_launch_snapshot = fc_snapshot.duplicate(true)
	var mission_id: String = model.target_mission()
	lbl_fc_error.text = ""
	# Close the sheet in 150 ms, then use the existing menu gates and loader.
	await get_tree().create_timer(0.15).timeout
	if token != _launch_token or not visible:
		return
	flight_sheet.visible = false
	var result := ""
	if menu != null and menu.has_method("launch_hangar_design"):
		result = str(menu.launch_hangar_design(fc_snapshot, mission_id))
	_last_launch_result = result
	if result == "":
		_launching = false
		return
	# A gate outside the sheet refused. Keep the same design and say why.
	_launching = false
	flight_sheet.visible = true
	lbl_fc_error.text = result
	refresh()

func refresh() -> void:
	if model == null or not _built:
		return
	var ro: Dictionary = model.readout()
	lbl_title.text = "HANGAR"
	btn_start.text = model.start_choice_label()
	lbl_hint.visible = bool(model.hint_visible)
	lbl_hint.text = "Tap a slot, then pick a part."
	btn_target.text = str(ro.get("target_button", "Target: Earth Orbit"))
	# Top and progress.
	var adv_open := bool(model.advanced_open)
	if model.layer == "target":
		scrim.visible = true
		target_sheet.visible = true
		repair_sheet.visible = false
		flight_sheet.visible = false
	elif model.layer == "repair":
		scrim.visible = true
		target_sheet.visible = false
		repair_sheet.visible = true
		flight_sheet.visible = false
	elif model.layer == "flight_check":
		scrim.visible = true
		target_sheet.visible = false
		repair_sheet.visible = false
		flight_sheet.visible = true
	else:
		scrim.visible = false
		target_sheet.visible = false
		repair_sheet.visible = false
		flight_sheet.visible = false
	_refresh_advanced()
	if advanced_panel != null:
		advanced_panel.visible = adv_open
	# Part cards.
	var slot: String = str(model.selected_slot)
	lbl_part_header.text = str(ModelScript.SLOT_HEADER.get(slot, "PARTS"))
	var cards: Array = model.cards(slot)
	for i in 4:
		var ui: Dictionary = card_buttons[i]
		var b: Button = ui["button"] as Button
		if i >= cards.size():
			b.visible = false
			continue
		b.visible = true
		var c: Dictionary = cards[i]
		(ui["name"] as Label).text = str(c.get("name", ""))
		(ui["effect"] as Label).text = str(c.get("effect_text", ""))
		(ui["effect"] as Label).add_theme_color_override("font_color", T.A_TEXT2)
		(ui["check"] as Label).visible = bool(c.get("equipped", false))
		(ui["thumb"] as ThumbArt).kind = str(ModelScript.SLOT_CATEGORY.get(slot, "engine"))
		(ui["thumb"] as ThumbArt).queue_redraw()
		b.set_meta("equipped", bool(c.get("equipped", false)))
		b.set_meta("part_id", str(c.get("id", "")))
		var sb: StyleBoxFlat = Kit.flat_box(T.A_SLATE_PLUS if bool(c.get("equipped", false)) else T.A_SLATE, 6, true, 0.0, 0.0)
		sb.border_color = T.A_CYAN if bool(c.get("equipped", false)) else T.A_LINE
		b.add_theme_stylebox_override("normal", sb)
	# Grid layout, slots and labels.
	_refresh_grid_layout()
	# Stats.
	lbl_status.text = "%s\n%s" % [str(ro.get("status_title", "")), str(ro.get("status_sub", ""))]
	lbl_status.add_theme_color_override("font_color", T.A_GO if bool(ro.get("ready", false)) else T.A_STOP)
	lbl_dv_label.text = str(ro.get("dv_label", "dv - HAVE / NEED"))
	lbl_dv_value.text = str(ro.get("dv_value", "0 / 0 m/s"))
	lbl_lift_label.text = str(ro.get("lift_label", "LIFT OFF PAD (TWR)"))
	lbl_lift_value.text = str(ro.get("lift_value", "0.00 - Too weak"))
	lbl_lift_value.add_theme_color_override("font_color", T.A_GO if bool(ro.get("lift_ok", false)) else T.A_STOP)
	lbl_stat_parts.text = "%d parts - %d stage%s" % [int(ro.get("parts_count", 0)), int(ro.get("stage_count", 0)), "" if int(ro.get("stage_count", 0)) == 1 else "s"]
	lbl_bottom_status.text = str(ro.get("sentence", ""))
	btn_action.text = str(ro.get("action", "Choose Engine"))
	btn_action.disabled = false
	btn_action.visible = str(model.layer) == "" and not adv_open
	btn_more.visible = true
	# Bar values are computed by the layout pass.
	_refresh_target_rows()
	_refresh_repair()
	_refresh_flight()
	_update_progress()
	apply_layout(_vp)

func _update_progress() -> void:
	var current := 0
	if str(model.layer) == "flight_check":
		current = 2
	elif bool(model.readout().get("ready", false)):
		current = 1
	for i in progress_labels.size():
		var l: Label = progress_labels[i] as Label
		l.add_theme_color_override("font_color", T.A_TEXT1 if i == current else T.A_TEXT2)
	progress_panel.queue_redraw()

func _refresh_target_rows() -> void:
	var rows: Array = model.targets()
	for r in rows:
		var pid := str(r.get("id", ""))
		if not target_rows_ui.has(pid):
			continue
		var ui: Dictionary = target_rows_ui[pid]
		(ui["name"] as Label).text = str(r.get("name", pid))
		(ui["need"] as Label).text = str(r.get("need_text", ""))
		var st: Label = ui["state"] as Label
		st.text = str(r.get("state", ""))
		st.add_theme_color_override("font_color", T.A_GO if bool(r.get("ready", false)) else T.A_STOP)
		var b: Button = ui["button"] as Button
		var sb := Kit.flat_box(T.A_SLATE if bool(r.get("selected", false)) else Color(0, 0, 0, 0), 4, false, 0.0, 0.0)
		sb.border_color = T.A_LINE if not bool(r.get("selected", false)) else T.A_CYAN
		sb.border_width_bottom = 1
		sb.border_width_left = 2 if bool(r.get("selected", false)) else 0
		b.add_theme_stylebox_override("normal", sb)
		var hv: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
		hv.bg_color = T.A_SLATE_PLUS
		b.add_theme_stylebox_override("hover", hv)
		var pr: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
		pr.bg_color = T.A_SLATE_PLUS
		b.add_theme_stylebox_override("pressed", pr)
		b.add_theme_stylebox_override("focus", Kit._focus_box(4, 2.0))
		b.set_meta("selected", bool(r.get("selected", false)))
		b.set_meta("state", str(r.get("state", "")))

func _refresh_repair() -> void:
	if model == null or str(model.layer) != "repair":
		return
	var rep: Dictionary = model.repair_info()
	lbl_repair_msg.text = str(rep.get("message", ""))
	lbl_repair_numbers.text = str(rep.get("numbers", ""))
	btn_repair_action.text = str(rep.get("action", "Back to Build"))
	btn_repair_action.disabled = false
	var sec := str(rep.get("secondary", ""))
	btn_repair_secondary.visible = sec != ""
	btn_repair_secondary.text = sec
	btn_repair_target.visible = true

func _refresh_flight() -> void:
	if model == null or str(model.layer) != "flight_check":
		return
	var rows: Array = model.flight_check_rows()
	for i in 3:
		var r: Dictionary = rows[i] if i < rows.size() else {}
		(fc_row_labels[i] as Label).text = str(r.get("label", ""))
		(fc_row_values[i] as Label).text = str(r.get("value", ""))
		(fc_row_checks[i] as Label).visible = bool(r.get("check", false))
	lbl_fc_error.text = str(_last_launch_result)

func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	# 32 px grid at 4% white only behind the stage area.
	var x0 := _safe.position.x + _safe.size.x * 0.25
	var x1 := _safe.position.x + _safe.size.x * 0.72
	var y0 := _safe.position.y + 96.0
	var y1 := _safe.position.y + minf(_safe.size.y, 332.0)
	var col := Color(1, 1, 1, 0.04)
	var gx := x0
	while gx < x1:
		draw_line(Vector2(gx, y0), Vector2(gx, y1), col, 1.0)
		gx += 32.0
	var gy := y0
	while gy < y1:
		draw_line(Vector2(x0, gy), Vector2(x1, gy), col, 1.0)
		gy += 32.0
	# Current progress step: cyan rule, never amber.
	if progress_panel != null and progress_panel.visible:
		var step_w: float = progress_panel.size.x / 3.0
		var cur := 2 if (model != null and str(model.layer) == "flight_check") else (1 if (model != null and bool(model.readout().get("ready", false))) else 0)
		draw_rect(Rect2(progress_panel.position.x + step_w * float(cur), progress_panel.position.y + progress_panel.size.y - 2.0, step_w, 2.0), T.A_CYAN, true)

func apply_layout(vp: Vector2) -> void:
	if not _built or vp.x <= 0.0 or vp.y <= 0.0:
		return
	_vp = vp
	compact = vp.x <= 900.0 or vp.y <= 480.0
	var raw_safe: Rect2 = SafeArea.for_viewport(vp)
	# Spec safe frame at 844x390: x 44..828, y 10..370. Notches only tighten it.
	var fx0: float = maxf(raw_safe.position.x, 44.0)
	var fy0: float = maxf(raw_safe.position.y, 10.0)
	var fx1: float = minf(raw_safe.end.x, vp.x - 16.0)
	var fy1: float = minf(raw_safe.end.y, vp.y - 20.0)
	if fx1 - fx0 < 320.0:
		fx0 = 0.0
		fx1 = vp.x
	if fy1 - fy0 < 240.0:
		fy0 = 0.0
		fy1 = vp.y
	var safe := Rect2(fx0, fy0, fx1 - fx0, fy1 - fy0)
	_safe = safe
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_bg.position = Vector2.ZERO
	root_bg.size = vp
	var w: float = maxf(320.0, safe.size.x)
	var h: float = maxf(240.0, safe.size.y)
	var sx: float = w / 784.0
	var sy: float = h / 360.0
	var ox: float = safe.position.x
	var oy: float = safe.position.y
	# Top bar.
	_set_rect(top_back, ox + 0.0, oy + 0.0, 64.0, 44.0)
	_set_rect(lbl_title, ox + 76.0 * sx, oy, 180.0 * sx, 44.0)
	_set_rect(btn_undo, ox + w - 144.0, oy, 72.0, 44.0)
	_set_rect(btn_help, ox + w - 64.0, oy, 64.0, 44.0)
	_set_rect(btn_start, ox + w - 328.0, oy, 176.0, 44.0)
	# Second row: progress, hint, target.
	var y2 := oy + 46.0 * sy
	var progress_w := 268.0 * sx
	_set_rect(progress_panel, ox, y2, progress_w, 44.0)
	_set_rect(hint_panel, ox + 272.0 * sx, y2, maxf(108.0, 260.0 * sx), 44.0)
	_set_rect(btn_target, ox + 536.0 * sx, y2, w - 536.0 * sx, 44.0)
	for i in 3:
		var l: Label = progress_labels[i] as Label
		l.position = Vector2(progress_w * float(i) / 3.0, 0)
		l.size = Vector2(progress_w / 3.0, 42.0)
		l.add_theme_font_size_override("font_size", 12)
	_set_rect(lbl_hint, 4.0, 2.0, hint_panel.size.x - 8.0, 40.0)
	# Main row: parts, rocket, stats.
	var y3 := oy + 96.0 * sy
	var gap := 12.0 * sx
	var parts_w := 196.0 * sx
	var stats_w := 264.0 * sx
	var stage_w := maxf(220.0, w - parts_w - stats_w - gap * 2.0)
	_set_rect(part_panel, ox, y3, parts_w, 214.0 * sy)
	_set_rect(stage_panel, ox + parts_w + gap, y3, stage_w, 214.0 * sy)
	_set_rect(stats_panel, ox + w - stats_w, y3, stats_w, 214.0 * sy)
	# Part rail children (spec base positions at 844x390).
	lbl_part_header.position = Vector2(8.0, 2.0)
	lbl_part_header.size = Vector2(parts_w - 16.0, 22.0)
	var cw: float = minf(90.0, (parts_w - 8.0) / 2.0)
	for i in 4:
		var ui: Dictionary = card_buttons[i]
		var b: Button = ui["button"] as Button
		var colx: float = 4.0 + float(i % 2) * (cw + 2.0)
		var rowy: float = 26.0 + float(i / 2) * 98.0
		b.position = Vector2(colx, rowy)
		b.size = Vector2(cw, 90.0)
		var th: ThumbArt = ui["thumb"] as ThumbArt
		th.position = Vector2(cw * 0.5 - 14.0, 5.0)
		th.size = Vector2(28.0, 34.0)
		var nl: Label = ui["name"] as Label
		nl.position = Vector2(4.0, 38.0)
		nl.size = Vector2(cw - 8.0, 30.0)
		nl.add_theme_font_size_override("font_size", 11 if cw < 89.0 else 12)
		var el: Label = ui["effect"] as Label
		el.position = Vector2(4.0, 69.0)
		el.size = Vector2(cw - 8.0, 18.0)
		el.add_theme_font_size_override("font_size", 11 if cw < 89.0 else 12)
		var cl: Label = ui["check"] as Label
		cl.position = Vector2(cw - 22.0, 2.0)
		cl.size = Vector2(18.0, 18.0)
	# Blue grid is panel-relative, never screen-fixed.
	_refresh_grid_layout()
	# Stats panel.
	var pad := 12.0
	var inner := stats_w - pad * 2.0
	_set_rect(lbl_status, pad, 4.0, inner - 68.0, 30.0)
	_set_rect(lbl_height, pad + inner - 64.0, 4.0, 64.0, 18.0)
	_set_rect(lbl_dv_label, pad, 34.0, inner, 16.0)
	_set_rect(lbl_dv_value, pad, 50.0, inner, 28.0)
	_set_rect(dv_bar_bg, pad, 80.0, inner, 6.0)
	var ro: Dictionary = model.readout() if model != null else {}
	var ratio: float = 0.0
	var need_ratio: float = 0.0
	if float(ro.get("need_dv", 0.0)) > 0.0:
		ratio = clampf(float(ro.get("have_dv", 0.0)) / float(ro.get("need_dv", 0.0)), 0.0, 1.0)
		need_ratio = clampf(1.0 / (float(ro.get("have_dv", 0.0)) / float(ro.get("need_dv", 0.0))), 0.0, 1.0) if float(ro.get("have_dv", 0.0)) > 0.0 else 1.0
	_set_rect(dv_bar_fill, pad, 80.0, inner * ratio, 6.0)
	dv_bar_fill.color = T.A_GO if bool(ro.get("bar_ok", false)) else T.A_STOP
	_set_rect(dv_bar_need, pad + clampf(inner * need_ratio, 0.0, inner - 2.0), 78.0, 2.0, 10.0)
	_set_rect(lbl_lift_label, pad, 90.0, inner, 16.0)
	_set_rect(lbl_lift_value, pad, 106.0, inner, 24.0)
	_set_rect(lbl_stat_parts, pad, 132.0, inner, 18.0)
	_set_rect(btn_more, pad, 156.0, inner, 44.0)
	# Bottom bar.
	var yb := oy + 316.0 * sy
	_set_rect(bottom_panel, ox, yb, w, 44.0)
	var action_w: float = minf(220.0 * sx, w - 120.0)
	_set_rect(btn_action, w - action_w, 0.0, action_w, 44.0)
	_set_rect(lbl_bottom_status, 10.0, 0.0, maxf(60.0, w - action_w - 18.0), 44.0)
	btn_action.add_theme_font_size_override("font_size", 13)
	# Scrim and sheets.
	scrim.position = Vector2.ZERO
	scrim.size = vp
	_layout_target_sheet(w, h)
	_layout_repair_sheet(w, h)
	_layout_flight_sheet(w, h)
	_layout_advanced_drawer(w, h)
	queue_redraw()

func _refresh_grid_layout() -> void:
	if stage_panel == null or grid_view == null:
		return
	var psize: Vector2 = stage_panel.size
	if psize.x < 10.0 or psize.y < 10.0:
		return
	var design = model.design if model != null else null
	var two_stage: bool = model != null and bool(model.advanced_open) and GridScript.stage_two_present(design)
	grid_layout = GridScript.stack_layout(design, two_stage)
	var gr: Rect2 = GridScript.grid_rect(psize)
	var max_scroll: float = GridScript.max_scroll_px(grid_layout, psize)
	grid_scroll_px = clampf(grid_scroll_px, 0.0, max_scroll)
	grid_view.position = gr.position
	grid_view.size = gr.size
	grid_view.panel_size = psize
	grid_view.layout = grid_layout
	grid_view.scroll_px = grid_scroll_px
	grid_view.two_stage = two_stage
	grid_view.scroll_enabled = GridScript.scroll_rows(grid_layout) > 0
	grid_view.selected_slot = str(model.selected_slot) if model != null else ""
	grid_view.queue_redraw()
	var pad_map: Dictionary = GridScript.pads(grid_layout, psize, grid_scroll_px)
	for raw_key in slot_buttons.keys():
		var key := str(raw_key)
		var su: Dictionary = slot_buttons[key]
		var sb: SlotButton = su["button"] as SlotButton
		var pr: Rect2 = pad_map.get(key, Rect2(0, 0, 0, 0))
		if pr.size.x > 0.5 and pr.size.y > 0.5:
			sb.visible = true
			sb.position = pr.position - gr.position
			sb.size = pr.size
		else:
			sb.visible = false
			sb.position = Vector2.ZERO
			sb.size = Vector2(1, 1)
	if lbl_grid_legend != null:
		lbl_grid_legend.position = Vector2(4.0, psize.y - GridScript.LABEL_BAND)
		lbl_grid_legend.size = Vector2(maxf(40.0, psize.x - 8.0), GridScript.LABEL_BAND)
		lbl_grid_legend.text = GridScript.LEGEND_TEXT
		lbl_grid_legend.queue_redraw()
	if lbl_height != null:
		lbl_height.text = str(grid_layout.get("height_text", "0 m"))
	var badge: Dictionary = GridScript.badge_rects(grid_layout, psize, grid_scroll_px)
	var b1: Rect2 = badge.get("S1", Rect2(0, 0, 0, 0))
	var b2: Rect2 = badge.get("S2", Rect2(0, 0, 0, 0))
	for pair in [[lbl_stage1, b1], [lbl_stage2, b2]]:
		var lab: Label = pair[0] as Label
		var r: Rect2 = pair[1] as Rect2
		if lab == null:
			continue
		if r.size.x > 0.5 and r.size.y > 0.5:
			lab.visible = true
			lab.position = r.position
			lab.size = r.size
		else:
			lab.visible = false

func _scroll_grid_by(delta_px: float) -> void:
	if model == null or stage_panel == null or grid_view == null:
		return
	var max_scroll: float = GridScript.max_scroll_px(grid_layout, stage_panel.size)
	if max_scroll <= 0.0:
		return
	var next_px: float = clampf(grid_scroll_px + delta_px, 0.0, max_scroll)
	if absf(next_px - grid_scroll_px) < 0.001:
		return
	grid_scroll_px = next_px
	_refresh_grid_layout()

func _sheet_rect(local_x: float, local_y: float, local_w: float, local_h: float, ww: float, hh: float, base_w: float, base_h: float) -> Rect2:
	var sx := ww / 784.0
	var sy := hh / 360.0
	var sw := minf(base_w * sx, ww - 8.0)
	var sh := minf(base_h * sy, hh - 8.0)
	var x := clampf(local_x * sx + (sw - base_w * sx) * 0.5, 0.0, ww - sw)
	var y := clampf(local_y * sy, 0.0, hh - sh)
	return Rect2(_safe.position.x + x, _safe.position.y + y, sw, sh)

func _layout_target_sheet(ww: float, hh: float) -> void:
	var r := _sheet_rect(118.0, 60.0, 520.0, 248.0, ww, hh, 520.0, 248.0)
	_set_rect(target_sheet, r.position.x, r.position.y, r.size.x, r.size.y)
	var sw := r.size.x
	_set_rect(lbl_target_header, 16.0, 8.0, sw - 80.0, 32.0)
	_set_rect(btn_target_close, sw - 60.0, 8.0, 44.0, 44.0)
	target_scroll.position = Vector2(16.0, 62.0)
	target_scroll.size = Vector2(sw - 32.0, r.size.y - 74.0)
	target_rows_box.custom_minimum_size = Vector2(sw - 32.0, 0)
	for pid in target_rows_ui.keys():
		var ui: Dictionary = target_rows_ui[pid]
		var b: Button = ui["button"] as Button
		b.custom_minimum_size = Vector2(sw - 32.0, 48.0)
		(ui["name"] as Label).position = Vector2(12.0, 0)
		(ui["name"] as Label).size = Vector2(180.0, 48.0)
		(ui["need"] as Label).position = Vector2(200.0, 0)
		(ui["need"] as Label).size = Vector2(160.0, 48.0)
		(ui["state"] as Label).position = Vector2(sw - 32.0 - 144.0, 0)
		(ui["state"] as Label).size = Vector2(132.0, 48.0)

func _layout_repair_sheet(ww: float, hh: float) -> void:
	var r := _sheet_rect(118.0, 50.0, 520.0, 268.0, ww, hh, 520.0, 268.0)
	_set_rect(repair_sheet, r.position.x, r.position.y, r.size.x, r.size.y)
	var sw := r.size.x
	_set_rect(lbl_repair_header, 16.0, 8.0, sw - 80.0, 40.0)
	_set_rect(btn_repair_close, sw - 60.0, 8.0, 44.0, 44.0)
	_set_rect(lbl_repair_msg, 16.0, 54.0, sw - 32.0, 44.0)
	_set_rect(lbl_repair_numbers, 16.0, 100.0, sw - 32.0, 22.0)
	var action_w: float = minf(220.0, maxf(120.0, sw - 32.0))
	var sec_w: float = maxf(100.0, sw - 32.0 - action_w - 8.0)
	_set_rect(btn_repair_secondary, 16.0, 126.0, sec_w, 44.0)
	_set_rect(btn_repair_action, sw - 16.0 - action_w, 126.0, action_w, 44.0)
	_set_rect(btn_repair_target, 16.0, 184.0, 200.0, 44.0)

func _layout_advanced_drawer(ww: float, hh: float) -> void:
	if advanced_panel == null:
		return
	var dw: float = minf(320.0, ww)
	var dh: float = hh
	var dx: float = _safe.position.x + ww - dw
	var dy: float = _safe.position.y
	_set_rect(advanced_panel, dx, dy, dw, dh)
	_set_rect(lbl_adv_header, 16.0, 8.0, dw - 104.0, 44.0)
	_set_rect(btn_adv_done, dw - 16.0 - 72.0, 8.0, 72.0, 44.0)
	_set_rect(adv_scroll, 12.0, 58.0, dw - 24.0, maxf(44.0, dh - 68.0))
	if adv_box != null:
		adv_box.custom_minimum_size = Vector2(maxf(100.0, dw - 40.0), 0)
	for ch in adv_box.get_children() if adv_box != null else []:
		if ch is Button:
			(ch as Button).custom_minimum_size = Vector2(maxf(120.0, dw - 40.0), 44.0)

func _layout_flight_sheet(ww: float, hh: float) -> void:
	var r := _sheet_rect(156.0, 60.0, 444.0, 244.0, ww, hh, 444.0, 244.0)
	_set_rect(flight_sheet, r.position.x, r.position.y, r.size.x, r.size.y)
	var sw := r.size.x
	_set_rect(lbl_fc_header, 16.0, 8.0, sw - 80.0, 32.0)
	_set_rect(btn_fc_close, sw - 60.0, 8.0, 44.0, 44.0)
	for i in 3:
		_set_rect(fc_row_labels[i] as Label, 16.0, 52.0 + float(i) * 28.0, 78.0, 24.0)
		_set_rect(fc_row_values[i] as Label, 96.0, 52.0 + float(i) * 28.0, sw - 140.0, 24.0)
		_set_rect(fc_row_checks[i] as Label, sw - 40.0, 52.0 + float(i) * 28.0, 24.0, 24.0)
	_set_rect(lbl_fc_error, 16.0, 142.0, sw - 32.0, 36.0)
	_set_rect(btn_fc_back, 16.0, 190.0, 140.0, 44.0)
	_set_rect(btn_fc_launch, sw - 176.0, 190.0, 160.0, 44.0)

func _set_rect(c: Control, x: float, y: float, ww: float, hh: float) -> void:
	if c == null or not is_instance_valid(c):
		return
	c.position = Vector2(x, y)
	c.size = Vector2(maxf(0.0, ww), maxf(0.0, hh))

func action_rect() -> Rect2:
	return btn_action.get_global_rect() if btn_action != null else Rect2()

func sheet_action_rect() -> Rect2:
	if flight_sheet != null and flight_sheet.visible:
		return btn_fc_launch.get_global_rect()
	if repair_sheet != null and repair_sheet.visible:
		return btn_repair_action.get_global_rect()
	return Rect2()
