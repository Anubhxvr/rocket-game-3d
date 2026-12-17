class_name KitHoverRim
extends Control
## K11 HoverRim: 1 px gradient rim that brightens under the pointer.
## High only; Balanced and Low draw nothing.

var enabled: bool = true
var hovered: bool = false
var rim_color: Color = UITokens.SOLAR_BRIGHT
var draw_count: int = 0

func _init(p_enabled: bool = true) -> void:
	enabled = p_enabled
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func set_tier(tier: int = -1) -> void:
	var flags := UITokens.tier_flags(tier)
	enabled = bool(flags.get("hover_rim", false))
	if not enabled:
		hovered = false
	queue_redraw()

func set_hovered(value: bool) -> void:
	if not enabled:
		hovered = false
		return
	if hovered != value:
		hovered = value
		queue_redraw()

func bind(button: Control) -> void:
	if button == null:
		return
	if not button.mouse_entered.is_connected(_on_enter):
		button.mouse_entered.connect(_on_enter)
	if not button.mouse_exited.is_connected(_on_leave):
		button.mouse_exited.connect(_on_leave)

func _on_enter() -> void:
	set_hovered(true)

func _on_leave() -> void:
	set_hovered(false)

func is_active() -> bool:
	return enabled and hovered

func _draw() -> void:
	if not enabled or not hovered or size.x <= 2.0 or size.y <= 2.0:
		return
	draw_count += 1
	var r := Rect2(Vector2.ZERO, size)
	var rad := float(UITokens.RADIUS_CARD)
	var steps := 6
	# Top edge: brightest; then fading down the sides and bottom (gradient rim).
	for i in steps:
		var a := float(i) / float(steps)
		var b := float(i + 1) / float(steps)
		var x0 := lerpf(rad, r.end.x - rad, a)
		var x1 := lerpf(rad, r.end.x - rad, b)
		var ca := Color(rim_color.r, rim_color.g, rim_color.b, 0.62 * (1.0 - a * 0.55))
		var cb := Color(rim_color.r, rim_color.g, rim_color.b, 0.62 * (1.0 - b * 0.55))
		draw_line(Vector2(x0, 1.0), Vector2(x1, 1.0), ca.lerp(cb, 0.5), 1.0, true)
	draw_line(Vector2(1.0, r.position.y + rad), Vector2(1.0, r.end.y - rad), Color(rim_color.r, rim_color.g, rim_color.b, 0.30), 1.0, true)
	draw_line(Vector2(r.end.x - 1.0, r.position.y + rad), Vector2(r.end.x - 1.0, r.end.y - rad), Color(rim_color.r, rim_color.g, rim_color.b, 0.12), 1.0, true)
	draw_line(Vector2(rad, r.end.y - 1.0), Vector2(r.end.x - rad, r.end.y - 1.0), Color(rim_color.r, rim_color.g, rim_color.b, 0.08), 1.0, true)

func estimated_draw_calls() -> int:
	return steps_calls() if (enabled and hovered) else 0

func steps_calls() -> int:
	return 6
