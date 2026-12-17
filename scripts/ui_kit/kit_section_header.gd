class_name KitSectionHeader
extends Control
## K8 SectionHeader: TYPE_LABEL text + 1 px rule fading right + optional count chip.

var text_value: String = ""
var count_text: String = ""
var color: Color = UITokens.SAND
var draw_count: int = 0

func _init(p_text: String = "", p_count: String = "") -> void:
	text_value = p_text
	count_text = p_count
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0.0, 24.0)
	size = Vector2(200.0, 24.0)

func set_text(p_text: String, p_count: String = count_text) -> void:
	text_value = p_text
	count_text = p_count
	queue_redraw()

func _draw() -> void:
	draw_count += 1
	var cy := size.y * 0.5
	var tx := 0.0
	if text_value != "":
		UITokens.draw_text(self, Vector2(0.0, cy + 4.0), text_value.to_upper(), "label", color, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)
		tx = UITokens.text_width(text_value.to_upper(), "label", UITokens.TRACKING_LABEL) + 10.0
	var end_x := size.x
	if count_text != "":
		var cw := maxf(24.0, UITokens.text_width(count_text, "micro") + 14.0)
		var chip := Rect2(size.x - cw, cy - 9.0, cw, 18.0)
		draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 9, 1), chip)
		UITokens.draw_text(self, Vector2(chip.position.x, cy + 4.0), count_text, "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_CENTER, cw)
		end_x = chip.position.x - 8.0
	if end_x > tx + 4.0:
		var steps := 8
		for i in steps:
			var a := float(i) / float(steps)
			var b := float(i + 1) / float(steps)
			var c := Color(UITokens.HAIRLINE.r, UITokens.HAIRLINE.g, UITokens.HAIRLINE.b, 1.0 - a)
			draw_line(Vector2(lerpf(tx, end_x, a), cy), Vector2(lerpf(tx, end_x, b), cy), c, 1.0, true)

func estimated_draw_calls() -> int:
	return 4 if count_text != "" else 2
