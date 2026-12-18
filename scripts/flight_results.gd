extends Control
## Round 20 results sheet: opaque #0B0F16 at 96%, headline 24, body >=14,
## contrast >=7:1, keys 48 px. Sits above the legacy ResultsScreen and reuses
## its button handlers. No scroll at 390 px height.

const T = preload("res://scripts/ui_tokens.gd")

var menu = null
var vp: Vector2 = Vector2(844, 390)
var phone: bool = true
var sheet_rect: Rect2 = Rect2()
var controls: Array = []
var text_items: Array = []
var draw_count: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func apply_layout(p: Vector2) -> void:
	vp = p if p.x >= 100.0 and p.y >= 100.0 else Vector2(844, 390)
	phone = vp.x <= 900.0 or vp.y <= 480.0
	var w: float = vp.x - 88.0 if phone else minf(920.0, vp.x - 48.0)
	var h: float = vp.y - 40.0
	sheet_rect = Rect2((vp.x - w) * 0.5, 20.0, w, h)
	_build_controls()
	queue_redraw()

func _build_controls() -> void:
	controls.clear()
	if sheet_rect.size.x <= 0.0:
		return
	var r := sheet_rect
	var x0: float = r.position.x + 16.0
	var inner: float = r.size.x - 32.0
	var y_bottom: float = r.end.y - 16.0
	var primary := Rect2(x0, y_bottom - 48.0, inner, 48)
	controls.append({"id": "primary", "rect": primary})
	var row_y: float = primary.position.y - 8.0 - 48.0
	var gap: float = 8.0
	var bw: float = (inner - 2.0 * gap) / 3.0
	controls.append({"id": "retry", "rect": Rect2(x0, row_y, bw, 48)})
	controls.append({"id": "mission_control", "rect": Rect2(x0 + bw + gap, row_y, bw, 48)})
	controls.append({"id": "title", "rect": Rect2(x0 + 2.0 * (bw + gap), row_y, bw, 48)})

func _box(r: Rect2, bg: Color, border: Color, radius: int = 12, bw: int = 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	draw_style_box(sb, r)

func _txt(text: String, x: float, baseline: float, px: int, color: Color, strong: bool = false, tabular: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, tracking: float = 0.0) -> void:
	if text == "":
		return
	T.a_hud_draw(self, Vector2(x, baseline), text, px, color, strong, tabular, align, width, tracking)
	var w: float = T.a_hud_text_width(text, px, strong, tabular, tracking)
	var rx := x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		rx = x - w * 0.5 if width < 0.0 else x
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		rx = x - w if width < 0.0 else x
	text_items.append({"text": text, "px": px, "color": color, "rect": Rect2(rx, baseline - float(px), w, float(px) * 1.2)})

func _wrap(text: String, px: int, maxw: float, max_lines: int) -> Array:
	var out: Array = []
	var cur := ""
	for word in text.split(" ", false):
		var trial: String = str(word) if cur == "" else cur + " " + str(word)
		if T.a_hud_text_width(trial, px, false, false) <= maxw or cur == "":
			cur = trial
		else:
			out.append(cur)
			cur = str(word)
			if out.size() >= max_lines:
				break
	if out.size() < max_lines and cur != "":
		out.append(cur)
	return out

func _draw() -> void:
	draw_count += 1
	text_items.clear()
	_build_controls()
	if menu == null:
		return
	# Full-screen dark base + opaque sheet.
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.62), true)
	var r := sheet_rect
	_box(r, T.A_HUD_RESULTS, Color(1, 1, 1, 0.12), 16)
	var x0: float = r.position.x + 16.0
	var inner: float = r.size.x - 32.0
	var y: float = r.position.y + 16.0
	var title: String = "MISSION COMPLETE"
	var title_lbl = menu.get("lbl_result_title")
	if title_lbl != null and is_instance_valid(title_lbl):
		title = str(title_lbl.text)
	var success: bool = title.to_lower().contains("success")
	var tcol: Color = T.A_HUD_GREEN if success else T.A_HUD_RED
	_txt(title, x0, y + 26.0, 24 if phone else 28, tcol, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
	var mission: String = ""
	var ml = menu.get("lbl_result_mission")
	if ml != null and is_instance_valid(ml):
		mission = str(ml.text)
	_txt(mission, x0, y + 48.0 if phone else y + 56.0, 14 if phone else 16, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_LEFT, inner)
	y += 68.0 if phone else 80.0
	var cause: String = ""
	var cl = menu.get("lbl_result_cause")
	if cl != null and is_instance_valid(cl):
		cause = str(cl.text)
	var body_px: int = 14 if phone else 16
	var lines: Array = _wrap(cause, body_px, inner, 3 if phone else 4)
	for line in lines:
		_txt(str(line), x0, y + float(body_px), body_px, T.A_HUD_TEXT, false, false, HORIZONTAL_ALIGNMENT_LEFT, inner)
		y += float(body_px) + 4.0
	y += 6.0
	# Stats line.
	var st: String = ""
	var sm = menu.get("lbl_result_details")
	if sm != null and is_instance_valid(sm):
		for sl in str(sm.text).split("\n", false):
			if str(sl).strip_edges().begins_with("Mission Duration"):
				st = str(sl).strip_edges()
				break
	if st != "":
		_txt(st, x0, y + body_px, body_px, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_LEFT, inner)
		y += float(body_px) + 8.0
	# Score bar 8 px from the next-step/debrief hint seed.
	var bar_w: float = inner
	var bar := Rect2(x0, y, bar_w, 8.0)
	draw_rect(bar, Color(1, 1, 1, 0.12), true)
	var score: float = 1.0 if success else 0.35
	draw_rect(Rect2(bar.position.x, bar.position.y, bar_w * score, 8.0), tcol, true)
	y += 18.0
	var next_txt: String = ""
	var nl = menu.get("lbl_result_next")
	if nl != null and is_instance_valid(nl):
		next_txt = str(nl.text)
	if next_txt != "" and y < (r.end.y - 16.0 - 112.0):
		_txt(next_txt, x0, y + body_px, body_px, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_LEFT, inner)
	# Keys.
	for c in controls:
		var id: String = str(c["id"])
		var cr: Rect2 = c["rect"]
		if id == "primary":
			_box(cr, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 12, 0)
			var label := "FLY AGAIN"
			var nb = menu.get("btn_next_step")
			if nb != null and is_instance_valid(nb) and str((nb as Button).text) != "":
				label = str((nb as Button).text)
			_txt(label, cr.position.x + cr.size.x * 0.5, cr.position.y + cr.size.y * 0.5 + 5.0, 15, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_box(cr, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
			var label2: String = "RETRY" if id == "retry" else ("MISSION CONTROL" if id == "mission_control" else "TITLE")
			_txt(label2, cr.position.x + cr.size.x * 0.5, cr.position.y + cr.size.y * 0.5 + 5.0, 14, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _gui_input(event: InputEvent) -> void:
	if menu == null:
		return
	var pos := Vector2.ZERO
	var pressed := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pos = mb.position
			pressed = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			pos = st.position
			pressed = true
	if not pressed:
		return
	for c in controls:
		if (c["rect"] as Rect2).has_point(pos):
			_activate(str(c["id"]))
			accept_event()
			return

func _activate(id: String) -> void:
	if menu == null or not is_instance_valid(menu):
		return
	match id:
		"primary":
			if menu.has_method("_on_next_step_pressed"):
				menu._on_next_step_pressed()
		"retry":
			if menu.has_method("_on_restart_pressed"):
				menu._on_restart_pressed()
		"mission_control":
			if menu.has_method("_on_results_mission_control_pressed"):
				menu._on_results_mission_control_pressed()
		"title":
			if menu.has_method("_on_results_title_pressed"):
				menu._on_results_title_pressed()
