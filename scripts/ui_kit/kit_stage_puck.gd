class_name KitStagePuck
extends Control
## K14 StagePuck: 32 px (44 tap on phone) mono stage number with a rocket notch,
## solar border on the active stage.

var stage: int = 1
var active: bool = false
var phone: bool = false
var draw_count: int = 0

func _init(p_stage: int = 1, p_active: bool = false, p_phone: bool = false) -> void:
	stage = p_stage
	active = p_active
	phone = p_phone
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	apply_size()

func tap_size() -> float:
	return 44.0 if phone else 32.0

func apply_size() -> void:
	var px := tap_size()
	custom_minimum_size = Vector2(px, px)
	size = Vector2(px, px)

func set_phone(value: bool) -> void:
	phone = value
	apply_size()
	queue_redraw()

func set_stage(p_stage: int, p_active: bool = false) -> void:
	stage = p_stage
	active = p_active
	queue_redraw()

func tap_rect() -> Rect2:
	var px := tap_size()
	return Rect2((size - Vector2(px, px)) * 0.5, Vector2(px, px))

func _draw() -> void:
	draw_count += 1
	var c := size * 0.5
	var r := 16.0
	draw_circle(c, r, UITokens.PANEL_INSET)
	var border_col := UITokens.SOLAR if active else UITokens.HAIRLINE
	draw_arc(c, r - 1.0, 0.0, TAU, 28, border_col, 2.0 if active else 1.0, true)
	# Rocket notch: small downward chevron cut at the top edge.
	var notch := PackedVector2Array([c + Vector2(-4.0, -r + 0.5), c + Vector2(0.0, -r + 5.0), c + Vector2(4.0, -r + 0.5), c + Vector2(0.0, -r + 2.6)])
	draw_colored_polygon(notch, UITokens.PANEL_BASE if not active else UITokens.SOLAR)
	var label := str(stage)
	var fsize := 13 if label.length() <= 1 else 11
	var f := UITokens.mono_font(UITokens.WEIGHT_SEMIBOLD)
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	draw_string(f, Vector2(c.x - w * 0.5, c.y + fsize * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, UITokens.IVORY if active else UITokens.SAND)

func estimated_draw_calls() -> int:
	return 4
