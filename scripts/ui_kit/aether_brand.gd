extends Control
## R1 monochrome brand: thin orbit ellipse over a solid planet disc, then the
## AETHER wordmark in Space Grotesk SemiBold with +0.14em tracking.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")

var compact: bool = true
var draw_count: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_meta("aether_component", "brand")

func configure(p_compact: bool) -> void:
	compact = p_compact
	queue_redraw()

func _draw() -> void:
	draw_count += 1
	var px: int = T.A_TYPE_DISPLAY_C if compact else T.A_TYPE_DISPLAY_W
	var mark_r: float = 15.0 if compact else 21.0
	var cx: float = mark_r + 2.0
	var cy: float = (25.0 if compact else 37.0)
	# Thin orbit ellipse, rotated, then solid planet disc in the same mono ink.
	var pts := PackedVector2Array()
	var rx: float = mark_r
	var ry: float = mark_r * 0.40
	var rot: float = deg_to_rad(-20.0)
	for i in 41:
		var a: float = TAU * float(i) / 40.0
		pts.append(Vector2(cx, cy) + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	draw_polyline(pts, T.A_TEXT1, 1.6 if compact else 2.0, true)
	draw_circle(Vector2(cx, cy), mark_r * 0.46, T.A_TEXT1)
	var tx: float = cx + mark_r + (12.0 if compact else 16.0)
	var word_font: Font = T.a_tracked(T.a_display_font(), px, T.A_TRACK_BRAND)
	var word_y: float = 33.0 if compact else 47.0
	draw_string(word_font, Vector2(tx, word_y), "AETHER", HORIZONTAL_ALIGNMENT_LEFT, -1, px, T.A_TEXT1)
	var lab_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
	var lab_font: Font = T.a_tracked(T.a_body_font(true), lab_px, T.A_TRACK_LABEL_C if compact else T.A_TRACK_LABEL_W)
	var lab_y: float = 47.0 if compact else 66.0
	draw_string(lab_font, Vector2(tx + 1.0, lab_y), "AETHER SPACE PROGRAM", HORIZONTAL_ALIGNMENT_LEFT, -1, lab_px, T.A_TEXT2)

func wordmark_text() -> String:
	return "AETHER"

func label_text() -> String:
	return "AETHER SPACE PROGRAM"
