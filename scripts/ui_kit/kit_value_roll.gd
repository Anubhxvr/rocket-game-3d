class_name KitValueRoll
extends Control
## K10 ValueRoll: shows a number; on change runs T_ROLL (old numeral up 6 px
## fade, new from 6 px below). Reduced motion: 90-100 ms crossfade. Low: instant.

var value: float = 0.0
var prefix: String = ""
var suffix: String = ""
var decimals: int = 0
var color: Color = UITokens.IVORY
var roll_progress: float = 1.0
var rolling: bool = false
var roll_mode: String = "idle"
var roll_duration_ms: int = 0
var tween_count: int = 0
var draw_count: int = 0
var _old_text: String = ""
var _new_text: String = ""
var _tween: Tween = null

func _init(p_value: float = 0.0, p_prefix: String = "", p_suffix: String = "") -> void:
	value = p_value
	prefix = p_prefix
	suffix = p_suffix
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(80.0, 28.0)
	size = custom_minimum_size
	_new_text = _format(value)
	_old_text = _new_text

func _format(v: float) -> String:
	var num := str(int(round(v))) if decimals <= 0 else ("%." + str(decimals) + "f") % v
	return prefix + num + suffix

func display_text() -> String:
	return _format(value)

func _flags() -> Dictionary:
	return UITokens.tier_flags()

## Returns true when a roll animation ran.
func set_value(new_value: float, instant: bool = false) -> bool:
	if is_equal_approx(new_value, value):
		return false
	var old_text := display_text()
	value = new_value
	var new_text := display_text()
	_new_text = new_text
	_old_text = old_text
	if _tween != null and _tween.is_valid():
		_tween.kill()
		_tween = null
	var flags := _flags()
	if instant or not bool(flags.get("value_roll", true)) or not is_inside_tree():
		roll_progress = 1.0
		rolling = false
		roll_mode = "instant"
		roll_duration_ms = 0
		queue_redraw()
		return false
	tween_count += 1
	rolling = true
	roll_progress = 0.0
	var reduced := UITokens.is_reduced_motion()
	roll_duration_ms = UITokens.roll_ms()
	roll_mode = "crossfade" if reduced else "roll"
	_tween = create_tween()
	_tween.tween_method(_set_progress, 0.0, 1.0, float(roll_duration_ms) / 1000.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.finished.connect(func() -> void:
		rolling = false
		roll_progress = 1.0
		queue_redraw())
	queue_redraw()
	return true

func set_value_instant(new_value: float) -> void:
	set_value(new_value, true)

func _set_progress(p: float) -> void:
	roll_progress = clampf(p, 0.0, 1.0)
	queue_redraw()

func is_rolling() -> bool:
	return rolling

func _draw() -> void:
	draw_count += 1
	var base_y := size.y - 6.0
	if not rolling or roll_progress >= 1.0:
		UITokens.draw_text(self, Vector2(0.0, base_y), _new_text, "value", color)
		return
	var t := clampf(roll_progress, 0.0, 1.0)
	if roll_mode == "crossfade":
		UITokens.draw_text(self, Vector2(0.0, base_y), _old_text, "value", Color(color.r, color.g, color.b, 1.0 - t))
		UITokens.draw_text(self, Vector2(0.0, base_y), _new_text, "value", Color(color.r, color.g, color.b, t))
		return
	if t < 0.5:
		UITokens.draw_text(self, Vector2(0.0, base_y - UITokens.ROLL_OFFSET_PX * t * 2.0), _old_text, "value", Color(color.r, color.g, color.b, 1.0 - t * 2.0))
	else:
		var nt := (t - 0.5) * 2.0
		UITokens.draw_text(self, Vector2(0.0, base_y + UITokens.ROLL_OFFSET_PX * (1.0 - nt)), _new_text, "value", Color(color.r, color.g, color.b, nt))
