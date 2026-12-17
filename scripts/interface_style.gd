extends RefCounted
## Round 7 "First Light" design system: palette, type, motion and code-drawn icons.
## Free fonts only (SIL OFL): Space Grotesk display, Inter body, JetBrains Mono numbers.

# Palette (brief).
const VOID := Color("0A0908")
const BASE := Color("121110")
const GLASS := Color(0.0706, 0.0667, 0.0627, 0.80)
const PANEL := Color("1C1A18")
const RAISED := Color("2A2623")
const HAIRLINE := Color("3D3832")
const IVORY := Color("F4EEE4")
const SAND := Color("C4B9A8")
const MUTED := Color("988E80")
const SOLAR := Color("FFB454")
const EMBER := Color("FF7A45")
const PHOSPHOR := Color("74E0A8")
const CAUTION := Color("FFC857")
const ALERT := Color("FF5C5C")
const SKY := Color("8FC7E8")

# Type scale (size / line height).
const DISPLAY_XL := 44
const DISPLAY_XL_LH := 64
const DISPLAY_L := 32
const DISPLAY_L_LH := 40
const DISPLAY_M := 24
const DISPLAY_M_LH := 28
const TITLE := 20
const TITLE_LH := 22
const BODY := 17
const BODY_LH := 17
const LABEL := 13
const LABEL_SM := 11
const NUM_XL := 44
const NUM_XL_LH := 52
const NUM_LG := 28
const NUM_LG_LH := 32
const NUM_MD := 20
const NUM_MD_LH := 22
const NUM_SM := 15
const NUM_SM_LH := 16

# Motion (ms).
const MOTION := [0, 100, 180, 280, 450, 900, 1300, 2000]
const MOTION_INSTANT := 0
const MOTION_FAST := 100
const MOTION_SHORT := 180
const MOTION_BASE := 280
const MOTION_MEDIUM := 450
const MOTION_TITLE_FADE := 900
const MOTION_RESULTS := 3200

const FONT_DISPLAY := "res://assets/fonts/SpaceGrotesk.ttf"
const FONT_BODY := "res://assets/fonts/Inter.ttf"
const FONT_MONO := "res://assets/fonts/JetBrainsMono.ttf"

static var _font_cache: Dictionary = {}

static func _load_font(path: String) -> FontFile:
	if _font_cache.has(path):
		return _font_cache[path] as FontFile
	# Exported builds pack the imported .fontdata and remap the .ttf path to it,
	# so prefer ResourceLoader; fall back to the raw .ttf for editor/headless runs
	# without an import cache (and when the raw file is included as a fallback).
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is FontFile:
			_font_cache[path] = res
			return res as FontFile
	var f := FontFile.new()
	var err := f.load_dynamic_font(path)
	if err != OK:
		_font_cache[path] = null
		return null
	_font_cache[path] = f
	return f

static func _variation(path: String, weight: int, opsz: int = 0) -> Font:
	var base := _load_font(path)
	if base == null:
		return ThemeDB.fallback_font
	var key := "%s:%d:%d" % [path, weight, opsz]
	if _font_cache.has(key):
		return _font_cache[key] as Font
	var fv := FontVariation.new()
	fv.base_font = base
	var axes := {"wght": weight}
	if opsz > 0:
		axes["opsz"] = opsz
	fv.variation_opentype = axes
	_font_cache[key] = fv
	return fv

static func display_font(weight: int = 600) -> Font:
	return _variation(FONT_DISPLAY, weight)

static func body_font(weight: int = 400) -> Font:
	return _variation(FONT_BODY, weight)

static func mono_font(weight: int = 500) -> Font:
	return _variation(FONT_MONO, weight)

static func ease_out(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)

static func motion_ms(ms: int) -> int:
	if SettingsStore.get_value("reduce_motion", false):
		return 0
	return ms

static func motion_seconds(ms: int) -> float:
	return float(motion_ms(ms)) / 1000.0

static func panel_box(bg: Color = PANEL, border: Color = HAIRLINE, radius: int = 14, margin: float = 14.0, border_width: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb

static func glass_box(radius: int = 16, margin: float = 16.0) -> StyleBoxFlat:
	var sb := panel_box(GLASS, Color(HAIRLINE.r, HAIRLINE.g, HAIRLINE.b, 0.85), radius, margin, 1)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 4)
	return sb

static func apply(root: Control) -> void:
	var theme := Theme.new()
	theme.default_font = body_font(400)
	theme.default_font_size = BODY

	var panel := glass_box(16, 16.0)
	theme.set_stylebox("panel", "PanelContainer", panel)

	var normal := panel_box(RAISED, HAIRLINE, 10, 10.0, 1)
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	normal.shadow_size = 2
	normal.shadow_offset = Vector2(0, 1)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.20, 0.18, 1.0)
	hover.border_color = Color(SOLAR.r, SOLAR.g, SOLAR.b, 0.75)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.16, 0.14, 0.12, 1.0)
	pressed.border_color = SOLAR
	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(0, 0, 0, 0)
	focus.draw_center = false
	focus.border_color = SKY
	focus.set_border_width_all(2)
	focus.shadow_size = 0
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.10, 0.09, 0.08, 0.75)
	disabled.border_color = Color(HAIRLINE.r, HAIRLINE.g, HAIRLINE.b, 0.55)
	disabled.shadow_size = 0

	for type_name in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type_name, normal)
		theme.set_stylebox("hover", type_name, hover)
		theme.set_stylebox("pressed", type_name, pressed)
		theme.set_stylebox("focus", type_name, focus)
		theme.set_stylebox("disabled", type_name, disabled)
		theme.set_font("font", type_name, body_font(500))
		theme.set_font_size("font_size", type_name, BODY)
		theme.set_color("font_color", type_name, IVORY)
		theme.set_color("font_hover_color", type_name, Color.WHITE)
		theme.set_color("font_pressed_color", type_name, SOLAR)
		theme.set_color("font_disabled_color", type_name, MUTED)

	theme.set_font("font", "Label", body_font(400))
	theme.set_color("font_color", "Label", IVORY)
	theme.set_font("font", "CheckBox", body_font(500))
	theme.set_color("font_color", "CheckBox", IVORY)
	theme.set_color("font_hover_color", "CheckBox", Color.WHITE)
	theme.set_color("font_pressed_color", "CheckBox", SOLAR)
	theme.set_font("font", "LineEdit", body_font(500))
	theme.set_color("font_color", "LineEdit", IVORY)
	theme.set_color("caret_color", "LineEdit", SOLAR)
	theme.set_stylebox("normal", "LineEdit", panel_box(Color(0.08, 0.075, 0.07, 0.95), HAIRLINE, 8, 10.0, 1))
	theme.set_stylebox("focus", "LineEdit", panel_box(Color(0.08, 0.075, 0.07, 0.98), SOLAR, 8, 10.0, 2))

	var slider_track := StyleBoxFlat.new()
	slider_track.bg_color = Color(0.16, 0.14, 0.12, 1.0)
	slider_track.set_corner_radius_all(4)
	slider_track.content_margin_top = 4.0
	slider_track.content_margin_bottom = 4.0
	var slider_fill := slider_track.duplicate() as StyleBoxFlat
	slider_fill.bg_color = SOLAR
	theme.set_stylebox("slider", "HSlider", slider_track)
	theme.set_stylebox("grabber_area", "HSlider", slider_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.12, 0.11, 0.10, 0.95)
	bar_bg.set_corner_radius_all(4)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = SOLAR
	bar_fill.set_corner_radius_all(4)
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	theme.set_stylebox("fill", "ProgressBar", bar_fill)
	theme.set_font("font", "ProgressBar", mono_font(500))
	theme.set_font_size("font_size", "ProgressBar", LABEL_SM)
	theme.set_color("font_color", "ProgressBar", IVORY)

	root.theme = theme

# ---------------------------------------------------------------- helpers

static func style_label(label: Label, role: String = "body", color: Color = IVORY) -> void:
	if label == null:
		return
	match role:
		"display_xl":
			label.add_theme_font_override("font", display_font(600))
			label.add_theme_font_size_override("font_size", DISPLAY_XL)
		"display_l":
			label.add_theme_font_override("font", display_font(600))
			label.add_theme_font_size_override("font_size", DISPLAY_L)
		"display_m":
			label.add_theme_font_override("font", display_font(600))
			label.add_theme_font_size_override("font_size", DISPLAY_M)
		"title":
			label.add_theme_font_override("font", display_font(600))
			label.add_theme_font_size_override("font_size", TITLE)
		"label":
			label.add_theme_font_override("font", body_font(600))
			label.add_theme_font_size_override("font_size", LABEL)
		"label_sm":
			label.add_theme_font_override("font", body_font(600))
			label.add_theme_font_size_override("font_size", LABEL_SM)
		"num_xl":
			label.add_theme_font_override("font", mono_font(600))
			label.add_theme_font_size_override("font_size", NUM_XL)
		"num_lg":
			label.add_theme_font_override("font", mono_font(600))
			label.add_theme_font_size_override("font_size", NUM_LG)
		"num_md":
			label.add_theme_font_override("font", mono_font(500))
			label.add_theme_font_size_override("font_size", NUM_MD)
		"num_sm":
			label.add_theme_font_override("font", mono_font(500))
			label.add_theme_font_size_override("font_size", NUM_SM)
		_:
			label.add_theme_font_override("font", body_font(400))
			label.add_theme_font_size_override("font_size", BODY)
	label.add_theme_color_override("font_color", color)

static func apply_primary(btn: Button, text_color: Color = Color(0.10, 0.08, 0.06)) -> void:
	if btn == null:
		return
	btn.set_meta("primary", true)
	var normal := panel_box(SOLAR, Color(1.0, 0.82, 0.55, 1.0), 12, 14.0, 1)
	normal.content_margin_top = 10.0
	normal.content_margin_bottom = 10.0
	normal.shadow_size = 6
	normal.shadow_color = Color(SOLAR.r, SOLAR.g, SOLAR.b, 0.18)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1.0, 0.78, 0.45, 1.0)
	hover.border_color = Color(1.0, 0.92, 0.78, 1.0)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.90, 0.62, 0.28, 1.0)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.22, 0.20, 0.18, 0.9)
	disabled.border_color = HAIRLINE
	disabled.shadow_size = 0
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_override("font", body_font(700))
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", Color(0.08, 0.06, 0.04))
	btn.add_theme_color_override("font_pressed_color", Color(0.08, 0.06, 0.04))
	btn.add_theme_color_override("font_disabled_color", MUTED)

static func apply_secondary(btn: Button, selected: bool = false) -> void:
	if btn == null:
		return
	btn.set_meta("primary", selected)
	var normal := panel_box(RAISED if not selected else Color(0.20, 0.18, 0.15, 0.98), SOLAR if selected else HAIRLINE, 10, 12.0, 2 if selected else 1)
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	normal.shadow_size = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.18, 0.16, 1.0)
	hover.border_color = Color(SOLAR.r, SOLAR.g, SOLAR.b, 0.8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_override("font", body_font(600))
	btn.add_theme_color_override("font_color", IVORY if not selected else SOLAR)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

static func apply_ghost(btn: Button) -> void:
	if btn == null:
		return
	btn.set_meta("primary", false)
	var normal := panel_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 8, 8.0, 0)
	normal.shadow_size = 0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1, 1, 1, 0.06)
	hover.border_color = Color(HAIRLINE.r, HAIRLINE.g, HAIRLINE.b, 0.8)
	hover.set_border_width_all(1)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_override("font", body_font(500))
	btn.add_theme_color_override("font_color", SAND)
	btn.add_theme_color_override("font_hover_color", IVORY)

static func apply_chip(btn: Button, active: bool = false, accent: Color = SOLAR) -> void:
	if btn == null:
		return
	var normal := panel_box(Color(0.10, 0.09, 0.08, 0.92), accent if active else HAIRLINE, 10, 8.0, 2 if active else 1)
	normal.shadow_size = 0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.16, 0.14, 0.12, 0.98)
	hover.border_color = accent
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_override("font", body_font(600))
	btn.add_theme_color_override("font_color", IVORY if active else SAND)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

static func apply_glass(panel: PanelContainer, radius: int = 16, margin: float = 16.0) -> void:
	if panel == null:
		return
	panel.add_theme_stylebox_override("panel", glass_box(radius, margin))

# ---------------------------------------------------------------- code-drawn icons

static func draw_icon(canvas: CanvasItem, icon_name: String, rect: Rect2, color: Color, width: float = 2.0) -> void:
	if canvas == null:
		return
	var c := rect.get_center()
	var s := minf(rect.size.x, rect.size.y)
	var r := s * 0.5
	var w := maxf(1.5, width)
	match icon_name:
		"rocket":
			canvas.draw_polyline(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.42, -r * 0.1), c + Vector2(r * 0.42, r * 0.55), c + Vector2(0, r * 0.85), c + Vector2(-r * 0.42, r * 0.55), c + Vector2(-r * 0.42, -r * 0.1), c + Vector2(0, -r)]), color, w, true)
			canvas.draw_circle(c + Vector2(0, -r * 0.15), r * 0.16, color)
			canvas.draw_line(c + Vector2(-r * 0.42, r * 0.35), c + Vector2(-r * 0.78, r * 0.72), color, w, true)
			canvas.draw_line(c + Vector2(r * 0.42, r * 0.35), c + Vector2(r * 0.78, r * 0.72), color, w, true)
		"globe":
			canvas.draw_arc(c, r * 0.82, 0.0, TAU, 32, color, w, true)
			canvas.draw_line(c + Vector2(-r * 0.82, 0), c + Vector2(r * 0.82, 0), color, w, true)
			canvas.draw_arc(c, r * 0.82, -PI * 0.5, PI * 0.5, 16, color, w, true)
			canvas.draw_arc(c, r * 0.82, PI * 0.5, PI * 1.5, 16, color, w, true)
		"play":
			canvas.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.72), c + Vector2(r * 0.78, 0), c + Vector2(-r * 0.55, r * 0.72)]), color)
		"pause":
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.55, -r * 0.65), Vector2(r * 0.36, r * 1.3)), color, true)
			canvas.draw_rect(Rect2(c + Vector2(r * 0.19, -r * 0.65), Vector2(r * 0.36, r * 1.3)), color, true)
		"settings":
			canvas.draw_arc(c, r * 0.42, 0.0, TAU, 20, color, w, true)
			for i in 8:
				var a := TAU * float(i) / 8.0
				canvas.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.55, c + Vector2(cos(a), sin(a)) * r * 0.88, color, w, true)
		"map":
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.85, -r * 0.55), c + Vector2(-r * 0.28, -r * 0.78), c + Vector2(r * 0.28, -r * 0.55), c + Vector2(r * 0.85, -r * 0.78), c + Vector2(r * 0.85, r * 0.55), c + Vector2(r * 0.28, r * 0.78), c + Vector2(-r * 0.28, r * 0.55), c + Vector2(-r * 0.85, r * 0.78), c + Vector2(-r * 0.85, -r * 0.55)]), color, w, true)
			canvas.draw_line(c + Vector2(-r * 0.28, -r * 0.78), c + Vector2(-r * 0.28, r * 0.55), color, w, true)
			canvas.draw_line(c + Vector2(r * 0.28, -r * 0.55), c + Vector2(r * 0.28, r * 0.78), color, w, true)
		"warp":
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.45), c + Vector2(-r * 0.15, 0), c + Vector2(-r * 0.8, r * 0.45)]), color, w, true)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.1, -r * 0.45), c + Vector2(r * 0.55, 0), c + Vector2(-r * 0.1, r * 0.45)]), color, w, true)
			canvas.draw_line(c + Vector2(r * 0.55, 0), c + Vector2(r * 0.9, 0), color, w, true)
		"lights":
			canvas.draw_arc(c + Vector2(0, -r * 0.15), r * 0.45, PI, TAU, 16, color, w, true)
			canvas.draw_line(c + Vector2(-r * 0.45, -r * 0.15), c + Vector2(-r * 0.45, r * 0.25), color, w, true)
			canvas.draw_line(c + Vector2(r * 0.45, -r * 0.15), c + Vector2(r * 0.45, r * 0.25), color, w, true)
			canvas.draw_line(c + Vector2(-r * 0.45, r * 0.25), c + Vector2(r * 0.45, r * 0.25), color, w, true)
			canvas.draw_line(c + Vector2(-r * 0.25, r * 0.55), c + Vector2(r * 0.25, r * 0.55), color, w, true)
			canvas.draw_line(c + Vector2(-r * 0.15, r * 0.78), c + Vector2(r * 0.15, r * 0.78), color, w, true)
		"help":
			canvas.draw_arc(c, r * 0.82, 0.0, TAU, 28, color, w, true)
			canvas.draw_arc(c + Vector2(0, -r * 0.15), r * 0.28, PI * 0.9, PI * 2.35, 12, color, w, true)
			canvas.draw_line(c + Vector2(0, r * 0.12), c + Vector2(0, r * 0.32), color, w, true)
			canvas.draw_circle(c + Vector2(0, r * 0.52), w * 0.7, color)
		"menu":
			for i in 3:
				var y := c.y + (float(i) - 1.0) * r * 0.5
				canvas.draw_line(Vector2(c.x - r * 0.75, y), Vector2(c.x + r * 0.75, y), color, w, true)
		"lock":
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.55, -r * 0.05), Vector2(r * 1.1, r * 0.8)), color, false, w)
			canvas.draw_arc(c + Vector2(0, -r * 0.05), r * 0.38, PI, TAU, 14, color, w, true)
		"check":
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.65, 0), c + Vector2(-r * 0.15, r * 0.5), c + Vector2(r * 0.7, -r * 0.55)]), color, w + 0.5, true)
		"arrow_right":
			canvas.draw_line(c + Vector2(-r * 0.7, 0), c + Vector2(r * 0.65, 0), color, w, true)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(r * 0.15, -r * 0.5), c + Vector2(r * 0.65, 0), c + Vector2(r * 0.15, r * 0.5)]), color, w, true)
		"close":
			canvas.draw_line(c + Vector2(-r * 0.6, -r * 0.6), c + Vector2(r * 0.6, r * 0.6), color, w, true)
			canvas.draw_line(c + Vector2(r * 0.6, -r * 0.6), c + Vector2(-r * 0.6, r * 0.6), color, w, true)
		"sound":
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.25), c + Vector2(-r * 0.4, -r * 0.25), c + Vector2(0, -r * 0.65), c + Vector2(0, r * 0.65), c + Vector2(-r * 0.4, r * 0.25), c + Vector2(-r * 0.8, r * 0.25), c + Vector2(-r * 0.8, -r * 0.25)]), color, w, true)
			canvas.draw_arc(c + Vector2(r * 0.1, 0), r * 0.45, -PI * 0.3, PI * 0.3, 10, color, w, true)
			canvas.draw_arc(c + Vector2(r * 0.1, 0), r * 0.75, -PI * 0.3, PI * 0.3, 12, color, w, true)
		"video":
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.85, -r * 0.55), Vector2(r * 1.7, r * 1.1)), color, false, w)
			canvas.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.25, -r * 0.25), c + Vector2(r * 0.35, 0), c + Vector2(-r * 0.25, r * 0.25)]), color)
		"controls":
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.85, -r * 0.45), Vector2(r * 1.7, r * 0.9)), color, false, w)
			canvas.draw_line(c + Vector2(-r * 0.55, -r * 0.1), c + Vector2(-r * 0.15, -r * 0.1), color, w, true)
			canvas.draw_line(c + Vector2(r * 0.15, -r * 0.1), c + Vector2(r * 0.55, -r * 0.1), color, w, true)
			canvas.draw_circle(c + Vector2(0, -r * 0.1), w * 0.8, color)
			canvas.draw_line(c + Vector2(-r * 0.45, r * 0.2), c + Vector2(r * 0.45, r * 0.2), color, w, true)
		"accessibility":
			canvas.draw_circle(c + Vector2(0, -r * 0.62), r * 0.2, color)
			canvas.draw_line(c + Vector2(0, -r * 0.35), c + Vector2(0, r * 0.2), color, w, true)
			canvas.draw_line(c + Vector2(-r * 0.65, -r * 0.1), c + Vector2(r * 0.65, -r * 0.1), color, w, true)
			canvas.draw_line(c + Vector2(0, r * 0.2), c + Vector2(-r * 0.45, r * 0.8), color, w, true)
			canvas.draw_line(c + Vector2(0, r * 0.2), c + Vector2(r * 0.45, r * 0.8), color, w, true)
		"stage":
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.35, -r * 0.8), Vector2(r * 0.7, r * 0.65)), color, false, w)
			canvas.draw_rect(Rect2(c + Vector2(-r * 0.35, r * 0.05), Vector2(r * 0.7, r * 0.65)), color, false, w)
			canvas.draw_line(c + Vector2(-r * 0.8, -r * 0.1), c + Vector2(r * 0.8, -r * 0.1), color, w, true)
		"target":
			canvas.draw_arc(c, r * 0.75, 0.0, TAU, 24, color, w, true)
			canvas.draw_circle(c, r * 0.16, color)
			canvas.draw_line(c + Vector2(-r * 0.95, 0), c + Vector2(-r * 0.45, 0), color, w, true)
			canvas.draw_line(c + Vector2(r * 0.45, 0), c + Vector2(r * 0.95, 0), color, w, true)
			canvas.draw_line(c + Vector2(0, -r * 0.95), c + Vector2(0, -r * 0.45), color, w, true)
			canvas.draw_line(c + Vector2(0, r * 0.45), c + Vector2(0, r * 0.95), color, w, true)
		"orbit":
			canvas.draw_arc(c, r * 0.78, 0.0, TAU, 28, color, w, true)
			canvas.draw_circle(c + Vector2(r * 0.78, 0), r * 0.16, color)
			canvas.draw_arc(c, r * 0.35, 0.0, TAU, 16, color, w * 0.8, true)
		"flame":
			canvas.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 0.85), c + Vector2(r * 0.45, 0), c + Vector2(r * 0.25, r * 0.65), c + Vector2(0, r * 0.85), c + Vector2(-r * 0.25, r * 0.65), c + Vector2(-r * 0.45, 0), c + Vector2(0, -r * 0.85)]), color, w, true)
			canvas.draw_line(c + Vector2(0, -r * 0.2), c + Vector2(0, r * 0.45), color, w, true)
		_:
			canvas.draw_circle(c, r * 0.7, color)


## Small code-drawn icon control for buttons and cards.
class UIIcon extends Control:
	var icon_name: String = "rocket"
	var color: Color = Color("F4EEE4")
	var stroke: float = 2.0

	func _init(name_value: String = "rocket", color_value: Color = Color("F4EEE4"), px: float = 24.0) -> void:
		icon_name = name_value
		color = color_value
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(px, px)
		size = Vector2(px, px)

	func _draw() -> void:
		preload("res://scripts/interface_style.gd").draw_icon(self, icon_name, Rect2(Vector2.ZERO, size), color, stroke)
