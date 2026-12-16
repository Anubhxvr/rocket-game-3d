extends RefCounted
## Shared UI theme. Keeps the original dark-blue panel look with clearer borders,
## rounded corners, hover/pressed/focus states and light shadows.

static func apply(root: Control) -> void:
	var theme := Theme.new()
	theme.default_font_size = 14

	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.03, 0.055, 0.085, 0.92)
	panel.border_color = Color(0.16, 0.38, 0.46, 0.95)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(8)
	panel.shadow_color = Color(0.0, 0.0, 0.0, 0.32)
	panel.shadow_size = 5
	panel.shadow_offset = Vector2(0, 2)
	panel.content_margin_left = 12
	panel.content_margin_right = 12
	panel.content_margin_top = 10
	panel.content_margin_bottom = 10
	theme.set_stylebox("panel", "PanelContainer", panel)

	var normal := panel.duplicate() as StyleBoxFlat
	normal.bg_color = Color(0.075, 0.18, 0.24, 0.96)
	normal.border_color = Color(0.22, 0.48, 0.55, 0.9)
	normal.set_corner_radius_all(7)
	normal.shadow_size = 2
	normal.shadow_offset = Vector2(0, 1)
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.12, 0.30, 0.37, 1.0)
	hover.border_color = Color(0.36, 0.80, 0.90, 1.0)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.045, 0.12, 0.16, 1.0)
	pressed.border_color = Color(0.36, 0.80, 0.90, 1.0)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.draw_center = false
	focus.border_color = Color(0.60, 0.88, 1.0, 0.95)
	focus.set_border_width_all(2)
	focus.shadow_size = 0
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.08, 0.10, 0.12, 0.7)
	disabled.border_color = Color(0.15, 0.20, 0.24, 0.7)
	disabled.shadow_size = 0

	for type_name in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type_name, normal)
		theme.set_stylebox("hover", type_name, hover)
		theme.set_stylebox("pressed", type_name, pressed)
		theme.set_stylebox("focus", type_name, focus)
		theme.set_stylebox("disabled", type_name, disabled)
		theme.set_color("font_color", type_name, Color(0.9, 0.95, 1.0))
		theme.set_color("font_hover_color", type_name, Color(1.0, 1.0, 1.0))
		theme.set_color("font_pressed_color", type_name, Color(0.85, 0.97, 1.0))

	theme.set_color("font_color", "Label", Color(0.9, 0.95, 1.0))
	theme.set_color("font_color", "CheckBox", Color(0.9, 0.95, 1.0))
	root.theme = theme
