extends Control
## Round 22 menu look R3 Tech Tree.
## Pan/zoom canvas over the baked starfield, five tier rows (all 30 nodes),
## state cards, and one docked detail sheet. No side panel at 844.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const TopBarScript = preload("res://scripts/ui_kit/aether_top_bar.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")

signal back_requested
signal help_requested

const STARFIELD := "res://assets/ui/r21_starfield.png"
const EMPTY_TEXT := "All current tech researched, next tier opens in Campaign"
const NODE_W_C := 104.0
const NODE_H_C := 56.0
const NODE_W_W := 150.0
const NODE_H_W := 76.0
const ROW_GAP_C := 6.0
const ROW_GAP_W := 10.0
const COL_GAP_C := 12.0
const COL_GAP_W := 14.0
const GUTTER_C := 66.0
const GUTTER_W := 98.0
const MIN_ZOOM := 0.8
const MAX_ZOOM := 1.5

class CanvasView extends Control:
	const T = preload("res://scripts/ui_tokens.gd")
	var owner_tree = null
	func _draw() -> void:
		if size.x <= 0.0 or size.y <= 0.0:
			return
		var line := Color(T.A_LINE.r, T.A_LINE.g, T.A_LINE.b, 0.34)
		var x := 0.0
		while x <= size.x:
			draw_line(Vector2(x, 0.0), Vector2(x, size.y), line, 1.0)
			x += 64.0
		var y := 0.0
		while y <= size.y:
			draw_line(Vector2(0.0, y), Vector2(size.x, y), line, 1.0)
			y += 64.0
		# One faint orbit circle keeps the grid from reading as a plain table.
		draw_arc(size * 0.5, minf(size.x, size.y) * 0.62, 0.0, TAU, 72, Color(T.A_CYAN.r, T.A_CYAN.g, T.A_CYAN.b, 0.06), 1.0, true)
	func _gui_input(event: InputEvent) -> void:
		if owner_tree != null:
			owner_tree._canvas_input(event)

class ConnectorLayer extends Control:
	const T = preload("res://scripts/ui_tokens.gd")
	var rows: Array = []
	var spine_x: float = 0.0
	var spine_y0: float = 0.0
	var spine_y1: float = 0.0
	func _draw() -> void:
		var col := Color(T.A_LINE.r, T.A_LINE.g, T.A_LINE.b, 1.0)
		for raw in rows:
			var row: Array = raw
			if row.is_empty():
				continue
			var mid_y: float = (row[0] as Rect2).position.y + (row[0] as Rect2).size.y * 0.5
			draw_line(Vector2(spine_x, mid_y), Vector2((row[0] as Rect2).position.x, mid_y), col, 1.0)
			for i in range(row.size() - 1):
				var a: Rect2 = row[i]
				var b: Rect2 = row[i + 1]
				draw_line(Vector2(a.end.x, mid_y), Vector2(b.position.x, mid_y), col, 1.0)
		draw_line(Vector2(spine_x, spine_y0), Vector2(spine_x, spine_y1), col, 1.0)

var top_bar = null
var bg: ColorRect = null
var starfield: TextureRect = null
var grain: TextureRect = null
var canvas_view: CanvasView = null
var canvas_world: Control = null
var connector: ConnectorLayer = null
var sheet: Panel = null
var thumb_sheet: TextureRect = null
var lbl_sheet_name: Label = null
var lbl_sheet_benefit: Label = null
var lbl_sheet_cost: Label = null
var lbl_sheet_state: Label = null
var btn_research: Button = null
var btn_zoom_in: Button = null
var btn_zoom_out: Button = null
var btn_fit: Button = null
var tier_labels: Array = []
var node_buttons: Dictionary = {}
var selected_node_id: String = ""
var compact: bool = true
var status_text: String = ""
var zoom: float = 1.0
var pan: Vector2 = Vector2.ZERO

var _rows_data: Array = []
var _node_rects: Dictionary = {}
var _tier_rows: Array = []
var _tiers: Array = []
var _built: bool = false
var _laid_size: Vector2 = Vector2.ZERO
var _last_compact: bool = true
var _dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _thumb_cache: Dictionary = {}
var _press_tweens: Dictionary = {}
var _entry_tween: Tween = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	apply_layout(get_viewport_rect().size)

func _on_resized() -> void:
	apply_layout(size if size.x > 10.0 else get_viewport_rect().size)

func build() -> void:
	if _built:
		return
	_built = true
	bg = ColorRect.new()
	bg.name = "R22TreeBackdrop"
	bg.color = T.A_VOID
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	starfield = TextureRect.new()
	starfield.name = "R22TreeStarfield"
	starfield.texture = Kit.asset_texture(STARFIELD)
	starfield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	starfield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	starfield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	starfield.modulate = Color(1, 1, 1, 0.62)
	starfield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(starfield)
	canvas_view = CanvasView.new()
	canvas_view.name = "R22TreeCanvas"
	canvas_view.owner_tree = self
	canvas_view.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_view.focus_mode = Control.FOCUS_NONE
	canvas_view.clip_contents = true
	add_child(canvas_view)
	canvas_view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	canvas_world = Control.new()
	canvas_world.name = "R22TreeWorld"
	canvas_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_world.focus_mode = Control.FOCUS_NONE
	canvas_view.add_child(canvas_world)
	connector = ConnectorLayer.new()
	connector.name = "R22TreeConnectors"
	connector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_world.add_child(connector)
	top_bar = TopBarScript.new()
	top_bar.name = "R22TreeTopBar"
	add_child(top_bar)
	top_bar.configure(true, "Tech Tree", "Back", "SCIENCE · 0 XP")
	top_bar.back_pressed.connect(func() -> void: back_requested.emit())
	top_bar.help_pressed.connect(func() -> void: help_requested.emit())
	_wire_button(top_bar.btn_back)
	_wire_button(top_bar.btn_help)
	# Zoom controls in a right-side rail; they never sit over a node card.
	btn_zoom_in = _make_rail_button("R22TreeZoomIn", "+")
	btn_zoom_out = _make_rail_button("R22TreeZoomOut", "−")
	btn_fit = _make_rail_button("R22TreeFit", "Fit")
	btn_zoom_in.pressed.connect(func() -> void: _zoom_at(1.15, canvas_view.size * 0.5))
	btn_zoom_out.pressed.connect(func() -> void: _zoom_at(1.0 / 1.15, canvas_view.size * 0.5))
	btn_fit.pressed.connect(func() -> void: fit_view())
	_build_sheet()
	grain = TextureRect.new()
	grain.name = "R22TreeGrain"
	grain.texture = Kit.grain_texture()
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(grain)

func _make_rail_button(node_name: String, text: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = Vector2(T.A_CONTROL_MIN, T.A_CONTROL_MIN)
	b.add_theme_font_override("font", T.a_body_font(true))
	b.add_theme_font_size_override("font_size", 14)
	Kit.apply_secondary(b, T.A_RADIUS_CHIP)
	add_child(b)
	_wire_button(b)
	return b

func _new_label(node_name: String, text: String, font: Font, px: int, color: Color) -> Label:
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

func _build_sheet() -> void:
	sheet = Panel.new()
	sheet.name = "R22TreeSheet"
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = T.A_INK_SOLID
	sb.border_color = T.A_WHITE8
	sb.border_width_top = 1
	sb.anti_aliasing = true
	sheet.add_theme_stylebox_override("panel", sb)
	add_child(sheet)
	thumb_sheet = TextureRect.new()
	thumb_sheet.name = "R22TreeSheetThumb"
	thumb_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb_sheet.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sheet.add_child(thumb_sheet)
	lbl_sheet_name = _new_label("R22TreeSheetName", "", T.a_display_font(), T.A_TYPE_SECTION_C, T.A_TEXT1)
	sheet.add_child(lbl_sheet_name)
	lbl_sheet_benefit = _new_label("R22TreeSheetBenefit", "", T.a_body_font(false), T.A_TYPE_BODY_C, T.A_TEXT2)
	sheet.add_child(lbl_sheet_benefit)
	lbl_sheet_cost = _new_label("R22TreeSheetCost", "", T.a_mono_font(), T.A_TYPE_DATA_C, T.A_AMBER)
	lbl_sheet_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sheet.add_child(lbl_sheet_cost)
	lbl_sheet_state = _new_label("R22TreeSheetState", "", T.a_body_font(false), T.A_TYPE_LABEL_C, T.A_TEXT2)
	lbl_sheet_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sheet.add_child(lbl_sheet_state)
	btn_research = Button.new()
	btn_research.name = "R22TreeResearch"
	btn_research.text = "Research"
	btn_research.focus_mode = Control.FOCUS_ALL
	btn_research.mouse_filter = Control.MOUSE_FILTER_STOP
	btn_research.clip_text = true
	Kit.apply_primary(btn_research)
	btn_research.pressed.connect(_on_research_pressed)
	sheet.add_child(btn_research)
	_wire_button(btn_research)

func _wire_button(b: Button) -> void:
	if b == null:
		return
	b.set_meta("motion", true)
	if b.has_meta("r22_wired"):
		return
	b.set_meta("r22_wired", true)
	b.mouse_entered.connect(_hover_button.bind(b, 1.06))
	b.mouse_exited.connect(_hover_button.bind(b, 1.0))
	b.button_down.connect(_press_button.bind(b, 0.92))
	b.button_up.connect(_hover_button.bind(b, 1.06 if b.is_hovered() else 1.0))

func _hover_button(b: Button, factor: float) -> void:
	if b == null or not is_instance_valid(b):
		return
	var target := Color(factor, factor, factor, 1.0)
	if T.is_reduced_motion():
		b.self_modulate = target
		return
	var old: Tween = _press_tweens.get(b, null)
	if old != null and old.is_valid():
		old.kill()
	var tw := create_tween()
	_press_tweens[b] = tw
	tw.tween_property(b, "self_modulate", target, float(T.A_MOTION_HOVER_MS) / 1000.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _press_button(b: Button, factor: float) -> void:
	_hover_button(b, factor)

func open() -> void:
	build()
	visible = true
	zoom = 1.0
	pan = Vector2.ZERO
	status_text = ""
	_tiers = ProgressionScript.tree_tiers()
	selected_node_id = _first_available()
	apply_layout(get_viewport_rect().size)
	rebuild()
	_ensure_selected_visible()
	_animate_open()

func close() -> void:
	visible = false

func _animate_open() -> void:
	if not is_inside_tree():
		return
	if _entry_tween != null and _entry_tween.is_valid():
		_entry_tween.kill()
	top_bar.modulate.a = 1.0
	canvas_view.modulate.a = 1.0
	sheet.modulate.a = 1.0
	if T.is_reduced_motion():
		return
	_entry_tween = create_tween().set_parallel(true)
	_entry_tween.tween_property(top_bar, "modulate:a", 1.0, 0.0)
	_entry_tween.tween_property(canvas_view, "modulate:a", 1.0, 0.18).from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entry_tween.tween_property(sheet, "modulate:a", 1.0, 0.18).from(0.0).set_delay(float(T.A_MOTION_STAGGER_MS) / 1000.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _first_available() -> String:
	for tier_raw in _tiers:
		var tier: Dictionary = tier_raw
		for node_raw in tier.get("nodes", []):
			var n: Dictionary = node_raw
			if str(n.get("state", "")) == ProgressionScript.STATE_CAN_UNLOCK:
				return str(n.get("id", ""))
	return ""

func _find_status(node_id: String) -> Dictionary:
	for tier_raw in _tiers:
		for node_raw in (tier_raw as Dictionary).get("nodes", []):
			if str((node_raw as Dictionary).get("id", "")) == node_id:
				return node_raw as Dictionary
	return {}

func rebuild() -> void:
	build()
	if not (_tiers is Array) or _tiers.is_empty():
		_tiers = ProgressionScript.tree_tiers()
	if selected_node_id != "" and _find_status(selected_node_id).is_empty():
		selected_node_id = _first_available()
	for ch in canvas_world.get_children():
		if ch != connector:
			canvas_world.remove_child(ch)
			ch.queue_free()
	tier_labels.clear()
	node_buttons.clear()
	_node_rects.clear()
	_tier_rows.clear()
	var gutter: float = GUTTER_C if compact else GUTTER_W
	var node_w: float = NODE_W_C if compact else NODE_W_W
	var node_h: float = NODE_H_C if compact else NODE_H_W
	var gap_x: float = COL_GAP_C if compact else COL_GAP_W
	var gap_y: float = ROW_GAP_C if compact else ROW_GAP_W
	var gutter_gap: float = 10.0 if compact else 14.0
	var max_count: int = 1
	var row_index: int = 0
	for tier_raw in _tiers:
		var tier: Dictionary = tier_raw
		var nodes: Array = tier.get("nodes", [])
		max_count = maxi(max_count, nodes.size())
		var row_y: float = float(row_index) * (node_h + gap_y)
		var label := _new_label("TierHeader_%d" % int(tier.get("tier", row_index + 1)),
			"%02d\n%s" % [int(tier.get("tier", row_index + 1)), str(tier.get("name", "")).to_upper()],
			T.a_body_font(true), T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W, T.A_TEXT2)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.clip_text = false
		label.max_lines_visible = 3
		label.add_theme_constant_override("line_spacing", -2)
		label.position = Vector2(4.0, row_y)
		label.size = Vector2(gutter - 10.0, node_h)
		canvas_world.add_child(label)
		tier_labels.append(label)
		var row_rects: Array = []
		var x: float = gutter + gutter_gap
		for node_raw in nodes:
			var status: Dictionary = node_raw
			var rect := Rect2(x, row_y, node_w, node_h)
			_node_rects[str(status.get("id", ""))] = rect
			row_rects.append(rect)
			var b := _build_node_button(status, rect)
			canvas_world.add_child(b)
			node_buttons[str(status.get("id", ""))] = b
			x += node_w + gap_x
		_tier_rows.append(row_rects)
		row_index += 1
	var world_w: float = gutter + gutter_gap + float(max_count) * node_w + float(maxi(0, max_count - 1)) * gap_x + 16.0
	var world_h: float = float(maxi(1, _tiers.size())) * node_h + float(maxi(0, _tiers.size() - 1)) * gap_y + 8.0
	canvas_world.size = Vector2(world_w, world_h)
	canvas_world.custom_minimum_size = canvas_world.size
	connector.rows = _tier_rows.duplicate(true)
	connector.spine_x = gutter - 12.0
	connector.spine_y0 = node_h * 0.5 if not _tier_rows.is_empty() else 0.0
	connector.spine_y1 = (float(_tiers.size() - 1) * (node_h + gap_y) + node_h * 0.5) if not _tier_rows.is_empty() else 0.0
	connector.position = Vector2.ZERO
	connector.size = canvas_world.size
	connector.queue_redraw()
	_apply_pan_zoom()
	_refresh_sheet()
	_refresh_xp()

func _build_node_button(status: Dictionary, rect: Rect2) -> Button:
	var nid := str(status.get("id", ""))
	var state := str(status.get("state", ""))
	var b := Button.new()
	b.name = "TechNode_%s" % nid
	b.text = ""
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.clip_contents = true
	b.position = rect.position
	b.size = rect.size
	b.custom_minimum_size = rect.size
	b.set_meta("node_id", nid)
	b.set_meta("state", state)
	b.set_meta("cost", int(status.get("cost", 0)))
	b.set_meta("unlocked", bool(status.get("unlocked", false)))
	b.tooltip_text = "%s · %s" % [str(status.get("name", nid)), str(status.get("state_label", ""))]
	var is_selected: bool = nid == selected_node_id
	var base := Kit.flat_box(T.A_SLATE, 6, true, 0.0, 0.0)
	base.border_color = Color(1, 1, 1, 0.25) if state == ProgressionScript.STATE_CAN_UNLOCK else T.A_WHITE8
	if is_selected:
		base.border_color = T.A_AMBER
		base.border_width_left = 2
		base.border_width_top = 2
		base.border_width_right = 2
		base.border_width_bottom = 2
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color = T.A_SLATE_PLUS
	var pressed := base.duplicate() as StyleBoxFlat
	pressed.bg_color = T.A_SLATE_PLUS.darkened(0.12)
	b.add_theme_stylebox_override("normal", base)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", Kit._focus_box(6, 3.0))
	b.add_theme_stylebox_override("disabled", base)
	if state != ProgressionScript.STATE_UNLOCKED and state != ProgressionScript.STATE_CAN_UNLOCK:
		b.modulate = Color(1, 1, 1, 0.45)
	_wire_button(b)
	b.pressed.connect(_on_node_button_pressed.bind(nid))

	var pad: float = 7.0 if compact else 10.0
	var icon_px: float = 14.0 if compact else 18.0
	var name_px: int = T.A_TYPE_CARD_C if compact else T.A_TYPE_CARD_W
	var cost_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
	var icon_holder: Control = null
	if state == ProgressionScript.STATE_UNLOCKED:
		var ic := TextureRect.new()
		ic.name = "NodeStateIcon"
		ic.texture = Kit.icon_texture("check", 24)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = T.A_AMBER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_holder = ic
	elif state == ProgressionScript.STATE_CAN_UNLOCK:
		var dot := ColorRect.new()
		dot.name = "NodeStateDot"
		dot.color = T.A_AMBER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_holder = dot
	else:
		var lk := TextureRect.new()
		lk.name = "NodeStateIcon"
		lk.texture = Kit.icon_texture("lock", 24)
		lk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lk.modulate = T.A_TEXT2
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_holder = lk
	icon_holder.position = Vector2(pad, pad + (2.0 if compact else 3.0))
	icon_holder.size = Vector2(8.0, 8.0) if state == ProgressionScript.STATE_CAN_UNLOCK else Vector2(icon_px, icon_px)
	b.add_child(icon_holder)

	var name_x: float = pad + (14.0 if compact else 20.0) + (icon_px if state != ProgressionScript.STATE_CAN_UNLOCK else 0.0)
	name_x = pad + icon_px + (5.0 if compact else 7.0)
	var name_w: float = rect.size.x - name_x - pad
	var name_lbl := _new_label("NodeName", _fit(str(status.get("name", nid)), T.a_body_font(true), name_px, name_w), T.a_body_font(true), name_px, T.A_TEXT1 if state != ProgressionScript.STATE_FULL_GAME_LOCKED else T.A_TEXT2)
	name_lbl.position = Vector2(name_x, pad - 2.0 if compact else pad)
	name_lbl.size = Vector2(name_w, float(name_px) + 8.0)
	b.add_child(name_lbl)

	var cost_lbl := _new_label("NodeCost", "Cost: %s" % str(status.get("cost_label", "Start")), T.a_mono_font(), cost_px, T.A_AMBER if state == ProgressionScript.STATE_CAN_UNLOCK else T.A_TEXT2)
	cost_lbl.position = Vector2(pad, rect.size.y - float(cost_px) - (8.0 if compact else 12.0))
	cost_lbl.size = Vector2(rect.size.x - pad * 2.0, float(cost_px) + 6.0)
	b.add_child(cost_lbl)
	return b

func _fit(text: String, font: Font, px: int, maxw: float) -> String:
	if maxw <= 1.0 or text == "" or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= maxw:
		return text
	var out := text
	while out.length() > 1 and font.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > maxw:
		out = out.substr(0, out.length() - 1)
	return out.strip_edges(false, true) + "…"

func _thumb(part_id: String) -> Texture2D:
	if _thumb_cache.has(part_id):
		return _thumb_cache[part_id] as Texture2D
	var path := "res://assets/ui/parts/%s.png" % part_id
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(path)) == OK:
			tex = ImageTexture.create_from_image(img)
	_thumb_cache[part_id] = tex
	return tex

func _refresh_xp() -> void:
	if top_bar != null:
		top_bar.set_chip("SCIENCE · %d XP" % ProgressionScript.available_xp(), true)

func get_xp_text() -> String:
	return "XP %d total  ·  %d spent  ·  %d available" % [ProgressionScript.xp_total(), ProgressionScript.spent_xp(), ProgressionScript.available_xp()]

func get_status_text() -> String:
	return status_text

func _refresh_sheet() -> void:
	if sheet == null:
		return
	var status := _find_status(selected_node_id) if selected_node_id != "" else {}
	if status.is_empty():
		thumb_sheet.visible = false
		lbl_sheet_name.text = "Tech Tree"
		lbl_sheet_benefit.text = EMPTY_TEXT
		lbl_sheet_cost.visible = false
		lbl_sheet_state.visible = false
		btn_research.visible = false
		lbl_sheet_name.visible = true
		lbl_sheet_benefit.visible = true
		return
	var nid := str(status.get("id", ""))
	var state := str(status.get("state", ""))
	thumb_sheet.visible = true
	thumb_sheet.texture = _thumb(nid)
	lbl_sheet_name.visible = true
	lbl_sheet_benefit.visible = true
	lbl_sheet_name.text = str(status.get("name", nid))
	lbl_sheet_benefit.text = str(status.get("description", ""))
	if lbl_sheet_benefit.text.strip_edges() == "":
		lbl_sheet_benefit.text = "Unlock this part for your rockets."
	lbl_sheet_cost.visible = true
	lbl_sheet_cost.text = "Cost: %s" % str(status.get("cost_label", "Start"))
	lbl_sheet_state.visible = true
	lbl_sheet_state.text = str(status.get("state_label", ""))
	lbl_sheet_state.add_theme_color_override("font_color", _state_color(state))
	btn_research.visible = true
	btn_research.disabled = state != ProgressionScript.STATE_CAN_UNLOCK
	btn_research.text = "Research"

func _state_color(state: String) -> Color:
	match state:
		ProgressionScript.STATE_UNLOCKED:
			return T.A_GO
		ProgressionScript.STATE_CAN_UNLOCK:
			return T.A_AMBER
		ProgressionScript.STATE_NOT_ENOUGH_XP:
			return T.A_TEXT2
		ProgressionScript.STATE_FULL_GAME_LOCKED:
			return T.A_TEXT3
	return T.A_TEXT2

func _on_node_button_pressed(node_id: String) -> void:
	var nid := str(node_id).strip_edges()
	if _find_status(nid).is_empty():
		status_text = "Unknown node."
		return
	if nid == selected_node_id:
		return
	selected_node_id = nid
	status_text = ""
	rebuild()

func _on_research_pressed() -> void:
	_research_selected()

func _research_selected() -> void:
	if selected_node_id == "":
		status_text = EMPTY_TEXT
		return
	var nid := selected_node_id
	var res: Dictionary = ProgressionScript.unlock_node(nid)
	if bool(res.get("ok", false)):
		status_text = str(res.get("calm_text", "Unlocked %s." % XpRulesScript.node_name(nid)))
		_tiers = ProgressionScript.tree_tiers()
		var next_id := _first_available()
		selected_node_id = next_id
		apply_layout(get_viewport_rect().size if size.x < 10.0 else size)
		rebuild()
		if selected_node_id != "":
			_ensure_selected_visible()
	else:
		status_text = _calm_reason(res)
		AudioManager.instance.play_refusal(status_text)
		_tiers = ProgressionScript.tree_tiers()
		rebuild()

## Compatibility helper for the old content checks and new tests:
## selects the node and presses its Research action when it is available.
func press_node(node_id: String) -> void:
	var nid := str(node_id).strip_edges()
	if ProgressionScript.is_node_known(nid) == false:
		status_text = "Unknown node."
		return
	var status := _find_status(nid)
	if status.is_empty():
		_tiers = ProgressionScript.tree_tiers()
		status = _find_status(nid)
	selected_node_id = nid
	status_text = ""
	if str(status.get("state", "")) == ProgressionScript.STATE_CAN_UNLOCK:
		_research_selected()
	else:
		status_text = _unavailable_reason(status)
		AudioManager.instance.play_refusal(status_text)
		rebuild()

func _unavailable_reason(status: Dictionary) -> String:
	var state := str(status.get("state", ""))
	if state == ProgressionScript.STATE_FULL_GAME_LOCKED:
		return "Full game only."
	if state == ProgressionScript.STATE_NOT_ENOUGH_XP:
		return "Not enough XP. %s costs %d XP." % [str(status.get("name", "")), int(status.get("cost", 0))]
	if state == ProgressionScript.STATE_UNLOCKED:
		return "%s is already unlocked." % str(status.get("name", ""))
	return str(status.get("state_label", ""))

func _calm_reason(res: Dictionary) -> String:
	match str(res.get("reason", "")):
		"already_unlocked":
			return "%s is already unlocked." % XpRulesScript.node_name(str(res.get("node_id", "")))
		"full_game_locked":
			return "Full game only."
		"not_enough_xp":
			return "Not enough XP. %s costs %d XP." % [XpRulesScript.node_name(str(res.get("node_id", ""))), XpRulesScript.node_cost(str(res.get("node_id", "")))]
	return str(res.get("calm_text", ""))

func get_node_button(node_id: String) -> Button:
	return node_buttons.get(str(node_id).strip_edges()) as Button

func _layout_chrome(vp: Vector2) -> void:
	var top_h: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	var sheet_h: float = 92.0 if compact else 116.0
	if top_bar != null:
		top_bar.position = Vector2.ZERO
		top_bar.size = Vector2(vp.x, top_h)
		top_bar.configure(compact, "Tech Tree", "Back", "SCIENCE · %d XP" % ProgressionScript.available_xp())
	var rail_x: float = vp.x - (T.A_CONTROL_MIN + (8.0 if compact else 16.0))
	var rail_y: float = top_h + (8.0 if compact else 16.0)
	var gap: float = 6.0 if compact else 8.0
	for i in 3:
		var b: Button = [btn_zoom_in, btn_zoom_out, btn_fit][i]
		if b != null:
			b.position = Vector2(rail_x, rail_y + float(i) * (T.A_CONTROL_MIN + gap))
			b.size = Vector2(T.A_CONTROL_MIN, T.A_CONTROL_MIN)
			b.custom_minimum_size = Vector2(T.A_CONTROL_MIN, T.A_CONTROL_MIN)
			b.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W)
	var cw: float = maxf(120.0, rail_x - (8.0 if compact else 16.0))
	var ch: float = maxf(120.0, vp.y - top_h - sheet_h)
	if canvas_view != null:
		canvas_view.position = Vector2(0.0, top_h)
		canvas_view.size = Vector2(cw, ch)
		canvas_view.queue_redraw()
	if sheet != null:
		sheet.position = Vector2(0.0, vp.y - sheet_h)
		sheet.size = Vector2(vp.x, sheet_h)
		var pad_x: float = 12.0 if compact else 20.0
		var thumb_px: float = 44.0 if compact else 64.0
		var text_x: float = pad_x + thumb_px + (8.0 if compact else 16.0)
		var btn_w: float = 136.0 if compact else 168.0
		var btn_h: float = T.A_CONTROL_MIN if compact else 48.0
		var action_x: float = vp.x - pad_x - btn_w
		thumb_sheet.position = Vector2(pad_x, 24.0 if compact else 26.0)
		thumb_sheet.size = Vector2(thumb_px, thumb_px)
		var name_px: int = T.A_TYPE_SECTION_C if compact else T.A_TYPE_SECTION_W
		var body_px: int = T.A_TYPE_BODY_C if compact else T.A_TYPE_BODY_W
		var data_px: int = T.A_TYPE_DATA_C if compact else T.A_TYPE_DATA_W
		var label_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
		lbl_sheet_name.add_theme_font_size_override("font_size", name_px)
		lbl_sheet_benefit.add_theme_font_size_override("font_size", body_px)
		lbl_sheet_cost.add_theme_font_size_override("font_size", data_px)
		lbl_sheet_state.add_theme_font_size_override("font_size", label_px)
		var name_y: float = 6.0 if compact else 14.0
		lbl_sheet_name.position = Vector2(text_x, name_y)
		lbl_sheet_name.size = Vector2(maxf(80.0, action_x - text_x - 12.0), float(name_px) + 8.0)
		if selected_node_id == "":
			lbl_sheet_benefit.position = Vector2(pad_x, name_y + float(name_px) + (8.0 if compact else 12.0))
			lbl_sheet_benefit.size = Vector2(vp.x - pad_x * 2.0, float(body_px) * 2.0 + 8.0)
			lbl_sheet_benefit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl_sheet_benefit.clip_text = false
		else:
			lbl_sheet_benefit.position = Vector2(text_x, 28.0 if compact else 46.0)
			lbl_sheet_benefit.size = Vector2(maxf(80.0, action_x - text_x - 12.0), float(body_px) + 8.0)
			lbl_sheet_benefit.autowrap_mode = TextServer.AUTOWRAP_OFF
			lbl_sheet_benefit.clip_text = true
		lbl_sheet_cost.position = Vector2(action_x, 6.0 if compact else 12.0)
		lbl_sheet_cost.size = Vector2(btn_w, float(data_px) + 8.0)
		lbl_sheet_state.position = Vector2(action_x, 23.0 if compact else 35.0)
		lbl_sheet_state.size = Vector2(btn_w, float(label_px) + 8.0)
		btn_research.position = Vector2(action_x, sheet_h - btn_h - (6.0 if compact else 12.0))
		btn_research.size = Vector2(btn_w, btn_h)
		btn_research.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
		btn_research.add_theme_font_override("font", T.a_body_font(true))
		btn_research.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W)
	_fit_sheet_texts()

func _fit_sheet_texts() -> void:
	if lbl_sheet_name == null or lbl_sheet_benefit == null:
		return
	var name_font: Font = lbl_sheet_name.get_theme_font("font")
	var name_px: int = lbl_sheet_name.get_theme_font_size("font_size")
	if name_font != null and lbl_sheet_name.text != "":
		lbl_sheet_name.text = _fit(lbl_sheet_name.text, name_font, name_px, lbl_sheet_name.size.x)
	var body_font: Font = lbl_sheet_benefit.get_theme_font("font")
	var body_px: int = lbl_sheet_benefit.get_theme_font_size("font_size")
	if body_font != null and lbl_sheet_benefit.text != "" and lbl_sheet_benefit.autowrap_mode == TextServer.AUTOWRAP_OFF:
		lbl_sheet_benefit.text = _fit(lbl_sheet_benefit.text, body_font, body_px, lbl_sheet_benefit.size.x)

func apply_layout(vp: Vector2) -> void:
	if not _built:
		build()
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		vp = Vector2(1280, 720)
	_laid_size = vp
	var new_compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	compact = new_compact
	if _tiers.is_empty():
		_tiers = ProgressionScript.tree_tiers()
	_layout_chrome(vp)
	if _last_compact != compact or node_buttons.is_empty():
		_last_compact = compact
		rebuild()
	else:
		_refresh_sheet()
		_fit_sheet_texts()
		_apply_pan_zoom()

func _apply_pan_zoom() -> void:
	if canvas_world == null:
		return
	canvas_world.position = pan
	canvas_world.scale = Vector2(zoom, zoom)

func fit_view() -> void:
	zoom = 1.0
	pan = Vector2.ZERO
	_apply_pan_zoom()

func _zoom_at(factor: float, at_local: Vector2) -> void:
	var next_zoom: float = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(next_zoom, zoom):
		return
	var world_pt: Vector2 = (at_local - pan) / zoom
	zoom = next_zoom
	pan = at_local - world_pt * zoom
	_apply_pan_zoom()

func _ensure_selected_visible() -> void:
	if selected_node_id == "" or not _node_rects.has(selected_node_id) or canvas_view == null:
		return
	var r: Rect2 = _node_rects[selected_node_id]
	var screen_r := Rect2(pan + r.position * zoom, r.size * zoom)
	var view := Rect2(Vector2.ZERO, canvas_view.size)
	if view.grow(-8.0).encloses(screen_r):
		return
	var margin: float = 12.0
	if screen_r.position.x < margin:
		pan.x += margin - screen_r.position.x
	elif screen_r.end.x > view.size.x - margin:
		pan.x -= screen_r.end.x - (view.size.x - margin)
	if screen_r.position.y < margin:
		pan.y += margin - screen_r.position.y
	elif screen_r.end.y > view.size.y - margin:
		pan.y -= screen_r.end.y - (view.size.y - margin)
	_apply_pan_zoom()

func _canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(1.1, mb.position)
			canvas_view.accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(1.0 / 1.1, mb.position)
			canvas_view.accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_drag_last = mb.position
			if mb.pressed:
				canvas_view.accept_event()
			return
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		pan += mm.position - _drag_last
		_drag_last = mm.position
		_apply_pan_zoom()
		canvas_view.accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_dragging = st.pressed
		_drag_last = st.position
		if st.pressed:
			canvas_view.accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		pan += sd.position - _drag_last
		_drag_last = sd.position
		_apply_pan_zoom()
		canvas_view.accept_event()

## Exposed for the round 22 checks.
func node_rect(node_id: String) -> Rect2:
	return _node_rects.get(str(node_id), Rect2())
