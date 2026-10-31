extends RefCounted
static func apply(root: Control) -> void:
	var theme := Theme.new()
	theme.default_font_size = 14
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.025,0.05,0.075,0.9)
	panel.border_color = Color(0.13,0.29,0.35,0.9)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(6)
	panel.content_margin_left = 12
	panel.content_margin_right = 12
	panel.content_margin_top = 10
	panel.content_margin_bottom = 10
	theme.set_stylebox("panel", "PanelContainer", panel)
	var button := panel.duplicate() as StyleBoxFlat
	button.bg_color = Color(0.07,0.17,0.22)
	theme.set_stylebox("normal", "Button", button)
	var hover := button.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.12,0.28,0.33)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", hover)
	root.theme = theme
