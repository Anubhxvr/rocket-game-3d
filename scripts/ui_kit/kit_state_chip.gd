class_name KitStateChip
extends Control
## K9 StateChip: pill h 24, icon 16 + text, 12 % state tint + 1 px state border.
## Done phosphor, Next solar, Locked muted, Can unlock violet, Warning caution, Fail alert.

const CHIP_H := 24.0

var state: String = "done"
var text_value: String = "Done"
var icon_name: String = "check"
var show_info: bool = false
var fontSize: int = UITokens.TYPE_MICRO
var draw_count: int = 0

func _init(p_state: String = "done", p_text: String = "") -> void:
	state = p_state
	text_value = p_text if p_text != "" else str(UITokens.STATE_DEFAULT_LABELS.get(p_state, p_state.capitalize()))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(preferred_width(), CHIP_H)
	size = custom_minimum_size

func set_state(p_state: String, p_text: String = "") -> void:
	state = p_state
	text_value = p_text if p_text != "" else str(UITokens.STATE_DEFAULT_LABELS.get(p_state, p_state.capitalize()))
	icon_name = default_icon(state)
	custom_minimum_size = Vector2(preferred_width(), CHIP_H)
	queue_redraw()

func default_icon(p_state: String) -> String:
	match p_state:
		"done":
			return "check"
		"next":
			return "play"
		"locked":
			return "lock"
		"can_unlock":
			return "orbit"
		"warning":
			return "warn"
		"fail":
			return "cross"
	return "info"

func accent_color() -> Color:
	return UITokens.state_accent(state)

func tint_color() -> Color:
	return UITokens.state_tint(state, 0.12)

func border_color() -> Color:
	return accent_color()

func preferred_width() -> float:
	return 14.0 + 16.0 + 4.0 + UITokens.text_width(text_value, "micro") + 12.0 + (18.0 if show_info else 0.0)

func _draw() -> void:
	draw_count += 1
	var r := Rect2(Vector2.ZERO, Vector2(maxf(size.x, preferred_width()), CHIP_H))
	KitStateChip.draw_chip(self, r, state, text_value, show_info)

## Static chip painter used by cards that draw their own StateChip (no extra node).
static func draw_chip(canvas: CanvasItem, r: Rect2, p_state: String, p_text: String, p_show_info: bool = false, p_icon: String = "") -> void:
	var accent := UITokens.state_accent(p_state)
	var rw := minf(r.size.x, float(p_text.length()) * 6.2 + 44.0 + (18.0 if p_show_info else 0.0)) if p_text != "" and r.size.x < 24.0 else minf(r.size.x, maxf(r.size.x - 2.0, 14.0 + 16.0 + 4.0 + UITokens.text_width(p_text, "micro") + 12.0 + (18.0 if p_show_info else 0.0)))
	var pill := UITokens.box(UITokens.state_tint(p_state, 0.12), Color(accent.r, accent.g, accent.b, 0.85), UITokens.RADIUS_PILL, 1)
	canvas.draw_style_box(pill, r)
	var icon := p_icon if p_icon != "" else _default_icon_for(p_state)
	KitIcon.draw_glyph(canvas, icon, Rect2(r.position.x + 10.0, r.position.y + 4.0, 16.0, 16.0), accent, 1.7)
	var text_col := UITokens.MUTED if p_state == "locked" else accent
	UITokens.draw_text(canvas, Vector2(r.position.x + 30.0, r.position.y + 16.0), p_text, "micro", text_col)
	if p_show_info:
		KitIcon.draw_glyph(canvas, "info", Rect2(r.end.x - 24.0, r.position.y + 4.0, 16.0, 16.0), UITokens.MUTED, 1.7)

static func _default_icon_for(p_state: String) -> String:
	match p_state:
		"done":
			return "check"
		"next":
			return "play"
		"locked":
			return "lock"
		"can_unlock":
			return "orbit"
		"warning":
			return "warn"
		"fail":
			return "cross"
	return "info"

func estimated_draw_calls() -> int:
	return 4 + (1 if show_info else 0)
