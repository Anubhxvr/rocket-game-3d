class_name KitRingGauge
extends Control
## K3 RingGauge: 96 (phone 72), 270 degree arc, track, state-colour fill,
## value + unit centred, label under. Redraws only when the value moves > 0.5 %.

const ARC_START_DEG := 135.0
const ARC_SPAN_DEG := 270.0
const REDRAW_EPSILON := 0.005

var value: float = 0.0
var max_value: float = 100.0
var unit: String = ""
var caption: String = ""
var accent: Color = UITokens.VIOLET
var gauge_size: float = 96.0
var display_ratio: float = 0.0
var redraw_count: int = 0
var value_changes_accepted: int = 0
var _last_ratio: float = 0.0
var _tween: Tween = null

func _init(p_size: float = 96.0, p_accent: Color = UITokens.VIOLET) -> void:
	gauge_size = p_size
	accent = p_accent
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(p_size, p_size + 16.0)
	size = custom_minimum_size

func setup(p_value: float, p_max: float, p_unit: String, p_caption: String, p_accent: Color = accent, instant: bool = true) -> void:
	value = p_value
	max_value = maxf(0.0001, p_max)
	unit = p_unit
	caption = p_caption
	accent = p_accent
	_last_ratio = clampf(value / max_value, 0.0, 1.0)
	if instant or gauge_size <= 0.0:
		display_ratio = _last_ratio
		queue_redraw()

## Updates the value. Returns true when the gauge accepted the change (> 0.5 %).
func set_value(new_value: float, snap: bool = false) -> bool:
	var old_ratio := clampf(value / maxf(0.0001, max_value), 0.0, 1.0)
	var new_ratio := clampf(new_value / maxf(0.0001, max_value), 0.0, 1.0)
	if absf(new_ratio - old_ratio) <= REDRAW_EPSILON:
		value = new_value
		return false
	value = new_value
	value_changes_accepted += 1
	var full_redraw := snap or UITokens.is_reduced_motion() or not is_inside_tree()
	if full_redraw:
		display_ratio = new_ratio
		queue_redraw()
	else:
		if _tween != null and _tween.is_valid():
			_tween.kill()
		_tween = create_tween()
		_tween.tween_method(_set_display_ratio, display_ratio, new_ratio, float(UITokens.T_GAUGE) / 1000.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return true

func _set_display_ratio(r: float) -> void:
	display_ratio = clampf(r, 0.0, 1.0)
	queue_redraw()

func ratio() -> float:
	return clampf(display_ratio, 0.0, 1.0)

func _draw() -> void:
	redraw_count += 1
	var s := gauge_size
	var center := Vector2(size.x * 0.5, s * 0.5)
	var radius := s * 0.5 - 6.0
	var track_w := maxf(6.0, s * 0.085)
	# Track: 270 degree arc.
	var start := deg_to_rad(ARC_START_DEG)
	var end := deg_to_rad(ARC_START_DEG + ARC_SPAN_DEG)
	draw_arc(center, radius, start, end, 40, UITokens.PANEL_RAISED, track_w, true)
	draw_arc(center, radius + track_w * 0.5, start, end, 40, Color(UITokens.STROKE_STRONG.r, UITokens.STROKE_STRONG.g, UITokens.STROKE_STRONG.b, 0.75), 1.0, true)
	var fill_end := start + deg_to_rad(ARC_SPAN_DEG * ratio())
	if ratio() > 0.001:
		draw_arc(center, radius, start, fill_end, 40, accent, track_w, true)
		var head := center + Vector2(cos(fill_end), sin(fill_end)) * radius
		draw_circle(head, track_w * 0.34, UITokens.SOLAR_BRIGHT if accent.is_equal_approx(UITokens.SOLAR) or accent.is_equal_approx(UITokens.VIOLET) else Color(accent.r, accent.g, accent.b, 1.0).lightened(0.35))
	# Value + unit centred.
	var value_txt := str(int(round(value)))
	var value_size := maxi(10, int(round(s * 0.235)))
	var unit_size := maxi(9, int(round(s * 0.125)))
	var vf := UITokens.mono_font(UITokens.WEIGHT_SEMIBOLD)
	var vw := vf.get_string_size(value_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, value_size).x
	var uw := 0.0
	var uf := UITokens.body_font(UITokens.WEIGHT_MEDIUM)
	if unit != "":
		uw = uf.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, unit_size).x + 3.0
	var start_x := center.x - (vw + uw) * 0.5
	var base_y := center.y + float(value_size) * 0.36
	draw_string(vf, Vector2(start_x, base_y), value_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, value_size, UITokens.IVORY)
	if unit != "":
		draw_string(uf, Vector2(start_x + vw + 3.0, base_y), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, unit_size, UITokens.MUTED)
	if caption != "":
		UITokens.draw_text(self, Vector2(0.0, s + 10.0), caption.to_upper(), "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_CENTER, size.x, 0.04)

func estimated_draw_calls() -> int:
	return 6
