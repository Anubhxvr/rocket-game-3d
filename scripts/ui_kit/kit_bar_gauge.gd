class_name KitBarGauge
extends Control
## K4 BarGauge: any width x 10. Inset track, state fill, threshold ticks,
## right-aligned value. Redraws only when the ratio moves > 0.5 %.

const BAR_HEIGHT := 10.0
const REDRAW_EPSILON := 0.005

var ratio_value: float = 0.0
var display_ratio: float = 0.0
var fill_color: Color = UITokens.SOLAR
var thresholds: Array = []
var show_value: bool = true
var value_text: String = ""
var animate_ms: int = UITokens.T_GAUGE
var redraw_count: int = 0
var accepted_changes: int = 0
var _tween: Tween = null

func _init(p_ratio: float = 0.0, p_color: Color = UITokens.SOLAR, p_value_text: String = "") -> void:
	ratio_value = clampf(p_ratio, 0.0, 1.0)
	display_ratio = ratio_value
	fill_color = p_color
	value_text = p_value_text
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(40.0, BAR_HEIGHT)
	size = Vector2(40.0, BAR_HEIGHT)

func set_ratio(r: float, snap: bool = false, animate: bool = false) -> bool:
	var nr := clampf(r, 0.0, 1.0)
	if absf(nr - ratio_value) <= REDRAW_EPSILON:
		return false
	ratio_value = nr
	accepted_changes += 1
	if snap or not animate or UITokens.is_reduced_motion() or not is_inside_tree():
		display_ratio = nr
		queue_redraw()
	else:
		if _tween != null and _tween.is_valid():
			_tween.kill()
		_tween = create_tween()
		_tween.tween_method(_set_display, display_ratio, nr, float(animate_ms) / 1000.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return true

func _set_display(v: float) -> void:
	display_ratio = clampf(v, 0.0, 1.0)
	queue_redraw()

func set_color(c: Color) -> void:
	fill_color = c
	queue_redraw()

func _draw() -> void:
	redraw_count += 1
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 5, 1), r)
	var inner := r.grow(-1.0)
	var fill_w := maxf(0.0, inner.size.x * clampf(display_ratio, 0.0, 1.0))
	if fill_w > 0.5:
		var fr := Rect2(inner.position, Vector2(fill_w, inner.size.y))
		draw_style_box(UITokens.box(fill_color, fill_color, 4, 0), fr)
	for t in thresholds:
		var tx := inner.position.x + inner.size.x * clampf(float(t), 0.0, 1.0)
		draw_line(Vector2(tx, inner.position.y - 1.0), Vector2(tx, inner.end.y + 1.0), UITokens.SAND, 1.0, true)
	if show_value and value_text != "":
		UITokens.draw_text(self, Vector2(size.x, -4.0), value_text, "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_RIGHT, -1.0)

func estimated_draw_calls() -> int:
	return 3 + (thresholds.size() as int) + (1 if show_value and value_text != "" else 0)
