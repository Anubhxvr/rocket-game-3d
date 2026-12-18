extends Control
## Round 20 layer 40: one message lane, one toast at a time, and the landing
## verdict card. No modal. Flat surface, 2 px severity bar, 16 px line icon.

const T = preload("res://scripts/ui_tokens.gd")

var hud = null
var vp: Vector2 = Vector2(844, 390)
var phone: bool = true
var text_items: Array = []
var draw_count: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func apply_layout(p: Vector2) -> void:
	vp = p if p.x >= 100.0 and p.y >= 100.0 else Vector2(844, 390)
	phone = vp.x <= 900.0 or vp.y <= 480.0
	queue_redraw()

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

func _draw() -> void:
	draw_count += 1
	text_items.clear()
	if hud == null or hud.countdown_active():
		return
	if hud.verdict_visible():
		_draw_verdict()
		return
	var toast: Dictionary = hud.current_toast()
	if not toast.is_empty():
		_draw_toast(toast)
		return
	var warn: Dictionary = hud.active_warning
	if not warn.is_empty():
		_draw_warning(warn)

func _lane_rect(two_line: bool) -> Rect2:
	var w: float = 320.0 if phone else 380.0
	var h: float = (52.0 if two_line else 34.0) if phone else (50.0 if two_line else 36.0)
	var y: float = 83.0 if phone else 114.0
	if two_line and phone:
		y = 66.0
	elif two_line and not phone:
		y = 100.0
	return Rect2((vp.x - w) * 0.5, y, w, h)

func _draw_toast(toast: Dictionary) -> void:
	var detail: String = str(toast.get("detail", ""))
	var two: bool = detail != ""
	var r: Rect2 = _lane_rect(two)
	var a: float = clampf(float(toast.get("alpha", 1.0)), 0.0, 1.0)
	var off: float = clampf(float(toast.get("offset", 0.0)), 0.0, 4.0)
	r.position.y -= off
	var sev: String = str(toast.get("severity", "info"))
	var accent: Color = T.A_HUD_CYAN
	if sev == "success":
		accent = T.A_HUD_GREEN
	elif sev == "warning":
		accent = T.A_HUD_AMBER
	elif sev == "danger":
		accent = T.A_HUD_RED
	var bg := Color(T.A_HUD_RAIL.r, T.A_HUD_RAIL.g, T.A_HUD_RAIL.b, 0.94 * a)
	var border := Color(T.A_HUD_BORDER.r, T.A_HUD_BORDER.g, T.A_HUD_BORDER.b, T.A_HUD_BORDER.a * a)
	_box(r, bg, border, 12)
	draw_rect(Rect2(r.position.x + 8.0, r.position.y + 6.0, 2.0, r.size.y - 12.0), Color(accent.r, accent.g, accent.b, a), true)
	_draw_icon(Vector2(r.position.x + 20.0, r.position.y + r.size.y * 0.5), sev, Color(accent.r, accent.g, accent.b, a))
	var tx: float = r.position.x + 34.0
	var maxw: float = r.size.x - 44.0
	var title: String = str(toast.get("title", ""))
	var title_px: int = 13 if phone else 14
	if two:
		_txt(title, tx, r.position.y + 22.0, title_px, Color(T.A_HUD_TEXT.r, T.A_HUD_TEXT.g, T.A_HUD_TEXT.b, a), true, false, HORIZONTAL_ALIGNMENT_LEFT, maxw)
		_txt(detail, tx, r.position.y + 40.0, 12 if phone else 13, Color(T.A_HUD_TEXT2.r, T.A_HUD_TEXT2.g, T.A_HUD_TEXT2.b, a), false, false, HORIZONTAL_ALIGNMENT_LEFT, maxw)
	else:
		_txt(title, tx, r.position.y + r.size.y * 0.5 + 5.0, title_px, Color(T.A_HUD_TEXT.r, T.A_HUD_TEXT.g, T.A_HUD_TEXT.b, a), true, false, HORIZONTAL_ALIGNMENT_LEFT, maxw)

func _draw_warning(warn: Dictionary) -> void:
	var r: Rect2 = _lane_rect(false)
	var sev: String = str(warn.get("severity", "warning"))
	var accent: Color = T.A_HUD_RED if sev in ["danger", "red"] else T.A_HUD_AMBER
	_box(r, Color(T.A_HUD_RAIL.r, T.A_HUD_RAIL.g, T.A_HUD_RAIL.b, 0.94), T.A_HUD_BORDER, 12)
	draw_rect(Rect2(r.position.x + 8.0, r.position.y + 6.0, 2.0, r.size.y - 12.0), accent, true)
	_draw_icon(Vector2(r.position.x + 20.0, r.position.y + r.size.y * 0.5), "warning", accent)
	_txt(str(warn.get("text", "")), r.position.x + 34.0, r.position.y + r.size.y * 0.5 + 5.0, 13 if phone else 14, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 44.0)

func _draw_verdict() -> void:
	var v: Dictionary = hud.landing_verdict()
	var w: float = 300.0 if phone else 340.0
	var h: float = 72.0 if phone else 80.0
	var r := Rect2((vp.x - w) * 0.5, 86.0 if phone else 116.0, w, h)
	var good: bool = bool(v.get("good", true))
	var accent: Color = T.A_HUD_GREEN if good else T.A_HUD_AMBER
	_box(r, T.A_HUD_RAIL, accent, 12, 1)
	var x0: float = r.position.x + 14.0
	_txt(str(v.get("headline", "SOFT LANDING")), x0, r.position.y + 28.0, 20 if phone else 22, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
	_txt(str(v.get("detail", "1.2 m/s · 2 deg tilt")), x0, r.position.y + 48.0, 13 if phone else 14, T.A_HUD_TEXT2, false, true)
	var bar := Rect2(x0, r.end.y - 14.0, w - 28.0, 8.0)
	draw_rect(bar, Color(1, 1, 1, 0.12), true)
	draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x * clampf(float(v.get("score", 0.8)), 0.0, 1.0), 8.0), accent, true)

func _draw_icon(c: Vector2, sev: String, col: Color) -> void:
	if sev == "success":
		draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(-1, 4), c + Vector2(6, -4)]), col, 2.0, true)
	elif sev in ["warning", "danger", "amber", "red"]:
		draw_polyline(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 5), c + Vector2(-6, 5), c + Vector2(0, -6)]), col, 2.0, true)
		draw_line(c + Vector2(0, -1), c + Vector2(0, 2), col, 2.0, true)
	else:
		draw_arc(c, 6.0, 0.0, TAU, 16, col, 2.0, true)
		draw_line(c + Vector2(0, -2), c + Vector2(0, 2), col, 2.0, true)
		draw_circle(c + Vector2(0, 4), 1.0, col)
