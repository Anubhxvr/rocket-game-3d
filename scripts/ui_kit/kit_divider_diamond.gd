class_name KitDividerDiamond
extends Control
## K13 DividerDiamond: 12 px rule with a tiny rotated square at centre
## (Balanced/High; Low draws the plain hairline only).

var tier: int = -1
var draw_count: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0.0, 12.0)
	size = Vector2(120.0, 12.0)

func set_tier(p_tier: int) -> void:
	tier = p_tier
	queue_redraw()

func _draw() -> void:
	draw_count += 1
	var cy := size.y * 0.5
	draw_line(Vector2(0.0, cy), Vector2(size.x, cy), UITokens.HAIRLINE, 1.0, true)
	var flags := UITokens.tier_flags(tier)
	if bool(flags.get("flat_panels", false)):
		return
	var c := Vector2(size.x * 0.5, cy)
	var s := 6.0
	var diamond := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)])
	draw_colored_polygon(diamond, UITokens.PANEL_BASE)
	diamond.append(diamond[0])
	draw_polyline(diamond, UITokens.SAND, 1.0, true)

func estimated_draw_calls() -> int:
	var flags := UITokens.tier_flags(tier)
	return 1 if bool(flags.get("flat_panels", false)) else 3
