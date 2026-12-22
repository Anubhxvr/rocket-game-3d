class_name AetherKit
extends RefCounted
## R1 "Cold vacuum, warm signal" shared surface, control and icon kit.
## Flat fills, 1 px white 8% edge, one drop shadow on floating sheets/primary.
## No blur, frost, BackBufferCopy, screen reads or glow. All colours live in UITokens.

const T = preload("res://scripts/ui_tokens.gd")
const ICON_DIR := "res://assets/ui/icons/aether/"
const ICONS := [
	"flag", "console", "rocket", "wrench", "branch", "clipboard-check", "medal", "sliders",
	"help", "back", "next", "plus", "check", "lock", "warning", "info", "save", "close",
]
const ICON_SIZES := [24, 48, 72]
const GRAIN_PATH := "res://assets/ui/aether_grain.png"
static var _icon_cache: Dictionary = {}
static var _asset_cache: Dictionary = {}

static func asset_texture(path: String) -> Texture2D:
	if _asset_cache.has(path):
		return _asset_cache[path] as Texture2D
	var tex: Texture2D = null
	BootTiming.note_asset(path, "aether_kit_asset")
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(path)) == OK:
			tex = ImageTexture.create_from_image(img)
	_asset_cache[path] = tex
	return tex

static func apply_secondary(btn: Button, radius: int = T.A_RADIUS_SHEET) -> void:
	if btn == null:
		return
	var normal := flat_box(T.A_SLATE, radius, true, 14.0, 0.0)
	var hover := flat_box(T.A_SLATE_PLUS, radius, true, 14.0, 0.0)
	var pressed := flat_box(T.A_SLATE_PLUS.darkened(0.12), radius, true, 14.0, 0.0)
	var disabled := flat_box(T.A_SLATE, radius, true, 14.0, 0.0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", _focus_box(radius, 3.0))
	btn.add_theme_font_override("font", T.a_body_font(true))
	btn.add_theme_color_override("font_color", T.A_TEXT1)
	btn.add_theme_color_override("font_hover_color", T.A_TEXT1)
	btn.add_theme_color_override("font_pressed_color", T.A_TEXT1)
	btn.add_theme_color_override("font_focus_color", T.A_TEXT1)
	btn.add_theme_color_override("font_disabled_color", T.A_TEXT3)
	btn.add_theme_constant_override("h_separation", 8)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.autowrap_mode = TextServer.AUTOWRAP_OFF
	btn.clip_text = true
	btn.set_meta("aether_style", "secondary")

static func icon_texture(icon_name: String, png_px: int = 48) -> Texture2D:
	var key := "%s:%d" % [icon_name, png_px]
	if _icon_cache.has(key):
		return _icon_cache[key] as Texture2D
	var path := "%s%s_%d.png" % [ICON_DIR, icon_name, png_px]
	var tex: Texture2D = null
	BootTiming.note_asset(path, "aether_kit_icon")
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	_icon_cache[key] = tex
	return tex

static func grain_texture() -> Texture2D:
	BootTiming.note_asset(GRAIN_PATH, "aether_kit_grain")
	var res: Resource = ResourceLoader.load(GRAIN_PATH) if ResourceLoader.exists(GRAIN_PATH) else null
	return res as Texture2D if res is Texture2D else null

static func flat_box(bg: Color, radius: int = T.A_RADIUS_CARD, edge: bool = true, pad_h: float = 0.0, pad_v: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = T.A_WHITE8
	sb.set_border_width_all(1 if edge else 0)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb

static func panel_box(floating: bool = false, radius: int = T.A_RADIUS_CARD, pad: float = 16.0) -> StyleBoxFlat:
	var sb := flat_box(T.A_INK, radius, true, pad, pad)
	if floating:
		apply_single_shadow(sb)
	return sb

static func sheet_box(radius: int = T.A_RADIUS_SHEET, pad: float = 16.0) -> StyleBoxFlat:
	return panel_box(true, radius, pad)

static func chip_box() -> StyleBoxFlat:
	return flat_box(T.A_INK, 999, true, 12.0, 4.0)

static func apply_single_shadow(sb: StyleBoxFlat) -> void:
	sb.shadow_color = Color(0.0, 0.0, 0.0, T.A_SHADOW_ALPHA)
	sb.shadow_offset = T.A_SHADOW_OFFSET
	sb.shadow_size = T.A_SHADOW_SIZE

static func _focus_box(radius: int, inset: float = 3.0) -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = T.A_TEXT1
	f.set_border_width_all(2)
	f.set_corner_radius_all(radius)
	f.expand_margin_left = -inset
	f.expand_margin_right = -inset
	f.expand_margin_top = -inset
	f.expand_margin_bottom = -inset
	f.anti_aliasing = true
	return f

static func apply_primary(btn: Button) -> void:
	if btn == null:
		return
	btn.set_meta("aether_style", "primary")
	var normal := flat_box(T.A_AMBER, T.A_RADIUS_SHEET, false, 16.0, 0.0)
	apply_single_shadow(normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = T.A_AMBER.lightened(0.08)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = T.A_AMBER_DEEP
	pressed.shadow_color = Color(0, 0, 0, 0)
	pressed.shadow_size = 0
	var disabled := flat_box(T.A_SLATE_PLUS, T.A_RADIUS_SHEET, true, 16.0, 0.0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", _focus_box(T.A_RADIUS_SHEET, 3.0))
	btn.add_theme_color_override("font_color", T.A_ON_AMBER)
	btn.add_theme_color_override("font_hover_color", T.A_ON_AMBER)
	btn.add_theme_color_override("font_pressed_color", T.A_ON_AMBER)
	btn.add_theme_color_override("font_focus_color", T.A_ON_AMBER)
	btn.add_theme_color_override("font_disabled_color", T.A_TEXT3)
	btn.add_theme_constant_override("h_separation", 8)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.autowrap_mode = TextServer.AUTOWRAP_OFF
	btn.clip_text = true
	btn.set_meta("aether_style", "primary")

static func _quiet_base_focus(btn: Button, radius: int, inset: float) -> void:
	btn.add_theme_stylebox_override("focus", _focus_box(radius, inset))
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.autowrap_mode = TextServer.AUTOWRAP_OFF
	btn.clip_text = true

static func apply_row(btn: Button, compact: bool) -> void:
	if btn == null:
		return
	var pad_l := 10.0
	var pad_r := 12.0
	var normal := flat_box(Color(0, 0, 0, 0), T.A_RADIUS_CARD, false, pad_l, 0.0)
	normal.draw_center = false
	normal.content_margin_right = pad_r
	var hover := flat_box(T.A_SLATE, T.A_RADIUS_CARD, false, pad_l, 0.0)
	hover.content_margin_right = pad_r
	var pressed := flat_box(T.A_SLATE_PLUS, T.A_RADIUS_CARD, false, pad_l, 0.0)
	pressed.content_margin_right = pad_r
	# Round 39 defect 5: the visible row surface fills the whole 44 px hit box.
	var disabled := flat_box(Color(T.A_SLATE_PLUS.r, T.A_SLATE_PLUS.g, T.A_SLATE_PLUS.b, 0.55), T.A_RADIUS_CARD, false, pad_l, 0.0)
	disabled.content_margin_right = pad_r
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	_quiet_base_focus(btn, T.A_RADIUS_CARD, 3.0)
	btn.add_theme_color_override("font_color", T.A_TEXT2)
	btn.add_theme_color_override("font_hover_color", T.A_TEXT1)
	btn.add_theme_color_override("font_pressed_color", T.A_TEXT1)
	btn.add_theme_color_override("font_focus_color", T.A_TEXT1)
	btn.add_theme_color_override("font_disabled_color", T.A_TEXT3)
	for col_key in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		btn.add_theme_color_override(col_key, T.A_TEXT2)
	btn.add_theme_color_override("icon_disabled_color", T.A_TEXT3)
	btn.add_theme_constant_override("h_separation", 12)
	btn.add_theme_constant_override("icon_max_width", 24)
	btn.expand_icon = true
	btn.set_meta("aether_style", "row")
	btn.set_meta("visual_row_h", 44.0 if compact else 48.0)

static func apply_text_button(btn: Button, radius: int = T.A_RADIUS_CHIP) -> void:
	if btn == null:
		return
	var normal := flat_box(Color(0, 0, 0, 0), radius, false, 10.0, 0.0)
	normal.draw_center = false
	var hover := flat_box(T.A_SLATE, radius, false, 10.0, 0.0)
	var pressed := flat_box(T.A_SLATE_PLUS, radius, false, 10.0, 0.0)
	var disabled := flat_box(Color(0, 0, 0, 0), radius, false, 10.0, 0.0)
	disabled.draw_center = false
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	_quiet_base_focus(btn, radius, 3.0)
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_color_override("font_color", T.A_TEXT2)
	btn.add_theme_color_override("font_hover_color", T.A_TEXT1)
	btn.add_theme_color_override("font_pressed_color", T.A_TEXT1)
	btn.add_theme_color_override("font_focus_color", T.A_TEXT1)
	btn.add_theme_color_override("font_disabled_color", T.A_TEXT3)
	for col_key in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		btn.add_theme_color_override(col_key, T.A_TEXT2)
	btn.add_theme_color_override("icon_disabled_color", T.A_TEXT3)
	btn.add_theme_constant_override("h_separation", 8)
	btn.add_theme_constant_override("icon_max_width", 20)
	btn.expand_icon = true
	btn.set_meta("aether_style", "text")

static func make_scrim_texture(hold_frac: float, fade_end_frac: float) -> GradientTexture2D:
	var g := Gradient.new()
	var h := clampf(hold_frac, 0.0, 1.0)
	var e := clampf(maxf(fade_end_frac, h + 0.001), 0.001, 1.0)
	g.offsets = PackedFloat32Array([0.0, h, e, 1.0])
	var c_hold := Color(T.A_VOID.r, T.A_VOID.g, T.A_VOID.b, T.A_SCRIM_ALPHA)
	var c_clear := Color(T.A_VOID.r, T.A_VOID.g, T.A_VOID.b, 0.0)
	g.colors = PackedColorArray([c_hold, c_hold, c_clear, c_clear])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 8
	gt.fill = GradientTexture2D.FILL_LINEAR
	gt.fill_from = Vector2(0.0, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	return gt
