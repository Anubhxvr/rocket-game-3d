class_name UITokens
extends RefCounted
## Round 13 "First Light — Instrument Grade" design tokens.
## One file holds every colour, type, spacing, stroke, shadow and motion token.
## Hub screens in scope and the shared kit read only from here (no hex outside).

const Style = preload("res://scripts/interface_style.gd")
const MotionScript = preload("res://scripts/motion.gd")

# ------------------------------------------------------------------ colour
const BG_DEEP := Color(0.0392157, 0.0352941, 0.0313726, 1.0) # #0A0908
const PANEL_BASE := Color(0.0784314, 0.0666667, 0.0588235, 0.86) # #14110F @ .86
const PANEL_RAISED := Color(0.109804, 0.0941176, 0.0823529, 0.92) # #1C1815 @ .92
const PANEL_INSET := Color(0.0509804, 0.0431373, 0.0392157, 0.70) # #0D0B0A @ .70
const HAIRLINE := Color(0.239216, 0.219608, 0.196078, 1.0) # #3D3832
const STROKE_STRONG := Color(0.352941, 0.317647, 0.282353, 1.0) # #5A5148
const TOP_LIGHT := Color(1.0, 1.0, 1.0, 0.07) # #FFFFFF @ .07
const INNER_SHADOW := Color(0.0, 0.0, 0.0, 0.22) # #000000 @ .22
const IVORY := Color(0.949020, 0.917647, 0.874510, 1.0) # #F2EADF
const SAND := Color(0.725490, 0.674510, 0.611765, 1.0) # #B9AC9C
const MUTED := Color(0.490196, 0.450980, 0.407843, 1.0) # #7D7368
const SOLAR := Color(1.0, 0.705882, 0.329412, 1.0) # #FFB454
const SOLAR_BRIGHT := Color(1.0, 0.815686, 0.541176, 1.0) # #FFD08A
const SOLAR_TINT := Color(1.0, 0.705882, 0.329412, 0.06) # #FFB454 @ .06
const PHOSPHOR := Color(0.435294, 0.890196, 0.631373, 1.0) # #6FE3A1
const CAUTION := Color(1.0, 0.760784, 0.294118, 1.0) # #FFC24B
const ALERT := Color(1.0, 0.352941, 0.278431, 1.0) # #FF5A47
const ICE := Color(0.498039, 0.784314, 1.0, 1.0) # #7FC8FF
const VIOLET := Color(0.607843, 0.549020, 1.0, 1.0) # #9B8CFF
const SCRIM := Color(0.0, 0.0, 0.0, 0.45) # #000000 @ .45 (pause scrim)

# ------------------------------------------------------------------ R1 menu look "Cold vacuum, warm signal"
# New Title and the R2/R3 rounds read only these tokens. The legacy constants
# above stay frozen so other screens do not change look in R1.
const A_VOID := Color(0.0196078, 0.027451, 0.0470588, 1.0) # #05070C
const A_INK := Color(0.0392157, 0.0666667, 0.109804, 0.88) # #0A111C @ .88
const A_INK_SOLID := Color(0.0392157, 0.0666667, 0.109804, 1.0) # #0A111C
const A_SLATE := Color(0.0705882, 0.109804, 0.168627, 1.0) # #121C2B
const A_SLATE_PLUS := Color(0.109804, 0.164706, 0.239216, 1.0) # #1C2A3D
const A_LINE := Color(0.14902, 0.219608, 0.305882, 1.0) # #26384E
const A_TEXT1 := Color(0.94902, 0.960784, 0.972549, 1.0) # #F2F5F8
const A_TEXT2 := Color(0.654902, 0.705882, 0.768627, 1.0) # #A7B4C4
const A_TEXT3 := Color(0.435294, 0.494118, 0.568627, 1.0) # #6F7E91
const A_AMBER := Color(1.0, 0.690196, 0.227451, 1.0) # #FFB03A
const A_AMBER_DEEP := Color(0.85098, 0.541176, 0.109804, 1.0) # #D98A1C
const A_ON_AMBER := Color(0.101961, 0.0705882, 0.0235294, 1.0) # #1A1206
const A_CYAN := Color(0.403922, 0.847059, 0.937255, 1.0) # #67D8EF
const A_GO := Color(0.368627, 0.901961, 0.627451, 1.0) # #5EE6A0
const A_STOP := Color(1.0, 0.419608, 0.368627, 1.0) # #FF6B5E
const A_WHITE8 := Color(1.0, 1.0, 1.0, 0.08) # 1 px edge
const A_SCRIM_ALPHA := 0.92
const A_SHADOW_ALPHA := 0.35
const A_SHADOW_OFFSET := Vector2(0, 4)
const A_SHADOW_SIZE := 12
const A_GRAIN_ALPHA := 0.043

const A_FONT_DISPLAY := "res://assets/fonts/SpaceGrotesk-SemiBold.ttf"
const A_FONT_BODY := "res://assets/fonts/IBMPlexSans-Regular.ttf"
const A_FONT_BODY_STRONG := "res://assets/fonts/IBMPlexSans-SemiBold.ttf"
const A_FONT_MONO := "res://assets/fonts/IBMPlexMono-Medium.ttf"
const A_TYPE_DISPLAY_C := 36
const A_TYPE_DISPLAY_W := 52
const A_TYPE_TITLE_C := 26
const A_TYPE_TITLE_W := 34
const A_TOPBAR_TITLE_C := 20
const A_TOPBAR_TITLE_W := 28
const A_TYPE_SECTION_C := 16
const A_TYPE_SECTION_W := 20
const A_TYPE_CARD_C := 13
const A_TYPE_CARD_W := 17
const A_TYPE_BUTTON_C := 12
const A_TYPE_BUTTON_W := 14
const A_TYPE_BODY_C := 12
const A_TYPE_BODY_W := 14
const A_TYPE_LABEL_C := 10
const A_TYPE_LABEL_W := 11
const A_TYPE_DATA_C := 13
const A_TYPE_DATA_W := 16
const A_TRACK_BRAND := 0.14
const A_TRACK_LABEL_C := 0.06
const A_TRACK_LABEL_W := 0.08
const A_SPACE_1 := 4.0
const A_SPACE_2 := 8.0
const A_SPACE_3 := 12.0
const A_SPACE_4 := 16.0
const A_MARGIN_C := 20.0
const A_MARGIN_W := 40.0
const A_TOPBAR_C := 48.0
const A_TOPBAR_W := 64.0
const A_CONTROL_MIN := 44.0
const A_RADIUS_CHIP := 4
const A_RADIUS_CARD := 8
const A_RADIUS_SHEET := 12
const A_MOTION_HOVER_MS := 100
const A_MOTION_SHORT_MS := 180
const A_MOTION_STAGGER_MS := 20
const A_MOTION_STAGGER_MAX := 6

# ------------------------------------------------------------------ Round 20 flight HUD / map
# Append-only. Legacy and R1 constants above stay frozen.
const A_HUD_SURFACE := Color(0.0392157, 0.0509804, 0.0745098, 0.76) # #0A0D13 @ .76
const A_HUD_MAP_BG := Color(0.0274510, 0.0431373, 0.0705882, 1.0) # #070B12
const A_HUD_RAIL := Color(0.0509804, 0.0666667, 0.0941176, 0.96) # #0D1118 @ .96
const A_HUD_RESULTS := Color(0.0431373, 0.0588235, 0.0862745, 0.96) # #0B0F16 @ .96
const A_HUD_BORDER := Color(1.0, 1.0, 1.0, 0.10)
const A_HUD_TEXT := Color(0.949020, 0.960784, 0.972549, 1.0) # #F2F5F8
const A_HUD_TEXT2 := Color(0.717647, 0.752941, 0.803922, 1.0) # #B7C0CD
const A_HUD_ORANGE := Color(1.0, 0.701961, 0.278431, 1.0) # #FFB347
const A_HUD_CYAN := Color(0.435294, 0.839216, 1.0, 1.0) # #6FD6FF
const A_HUD_GREEN := Color(0.427451, 0.890196, 0.603922, 1.0) # #6DE39A
const A_HUD_AMBER := Color(1.0, 0.784314, 0.341176, 1.0) # #FFC857
const A_HUD_RED := Color(1.0, 0.419608, 0.419608, 1.0) # #FF6B6B
const A_HUD_ON_ORANGE := Color(0.101961, 0.0705882, 0.0235294, 1.0) # #1A1206
const A_HUD_RADIUS := 12
const A_HUD_PAD := 10.0
const A_HUD_GAP := 16.0
const A_HUD_TARGET := 44.0
const A_HUD_SCRIM_PX := 56.0
const A_HUD_SCRIM_ALPHA := 0.62
const A_HUD_PHONE := [12, 12, 13, 17, 22, 40] # label, small, body, value, large, hero
const A_HUD_DESKTOP := [12, 14, 15, 20, 26, 48]
const A_HUD_MAP_PHONE := [12, 13, 15, 16]
const A_HUD_MAP_DESKTOP := [12, 13, 15, 16]

# Panel recipe extras.
const PANEL_TOP_LIFT := 0.03
const GRAIN_ALPHA := 0.03
const INNER_SHADOW_PX := 2.0

# ------------------------------------------------------------------ type (existing fonts only)
const TYPE_DISPLAY := 44
const TYPE_H1 := 28
const TYPE_H2 := 20
const TYPE_VALUE := 17
const TYPE_BODY := 15
const TYPE_LABEL := 12
const TYPE_UNIT_SCALE := 0.8
const TYPE_MICRO := 11
const TYPE_DISPLAY_SMALL := 28
const TRACKING_DISPLAY := -0.01
const TRACKING_LABEL := 0.08
const TRACKING_SUBTITLE := 0.12
const WEIGHT_BOLD := 700
const WEIGHT_SEMIBOLD := 600
const WEIGHT_MEDIUM := 500
const WEIGHT_REGULAR := 400
const MIN_FONT_PX := 11

# ------------------------------------------------------------------ shape
const GRID := 8.0
const ICON_GAP := 4.0
const PAD_CHIP_X := 12.0
const PAD_CHIP_Y := 8.0
const PAD_PANEL := 16.0
const PAD_CARD := 24.0
const PAD_SHEET := 32.0
const PAD_PHONE_BAR := 12.0
const RADIUS_CARD := 14
const RADIUS_CHIP := 10
const RADIUS_PILL := 999
const RADIUS_THUMBNAIL_PAD := 12
const STROKE := 1.0
const STROKE_HOVER := 1.0
const STROKE_SELECTED := 2.0
const FOCUS_OFFSET := 2.0
const SHADOW_REST_ALPHA := 0.30
const SHADOW_REST_OFFSET := Vector2(0, 8)
const SHADOW_HOVER_ALPHA := 0.35
const SHADOW_HOVER_OFFSET := Vector2(0, 14)
const SHADOW_SHEET_ALPHA := 0.50
const SHADOW_SHEET_OFFSET := Vector2(0, 24)
const ACCENT_BAR_W := 3.0
const TOUCH_MIN := 88.0

# ------------------------------------------------------------------ motion (ms)
const T_MICRO := 100
const T_SHORT := 180
const T_MED := 280
const T_LONG := 450
const T_GAUGE := 320
const T_ROLL := 260
const T_STAGGER := 40
const T_STAGGER_MAX := 7
const T_SWEEP := 1600
const T_HOVER_OUT := 140
const T_REDUCED_MIN := 90
const T_REDUCED_MAX := 100
const ROLL_REDUCED_MS := 95
const ROLL_OFFSET_PX := 6.0

# ------------------------------------------------------------------ states
const STATE_DONE := "done"
const STATE_NEXT := "next"
const STATE_LOCKED := "locked"
const STATE_CAN_UNLOCK := "can_unlock"
const STATE_WARNING := "warning"
const STATE_FAIL := "fail"
const STATE_OPEN := "open"
const STATE_CHIP_ACCENTS := {
	"done": PHOSPHOR,
	"next": SOLAR,
	"locked": MUTED,
	"can_unlock": VIOLET,
	"warning": CAUTION,
	"fail": ALERT,
	"open": ICE,
}
const STATE_DEFAULT_LABELS := {
	"done": "Done",
	"next": "Next",
	"locked": "Locked",
	"can_unlock": "Can unlock",
	"warning": "Warning",
	"fail": "Fail",
	"open": "Open",
}
const STEP_STATE_TO_ACCENT := {
	"done": "done",
	"next": "next",
	"locked": "locked",
	"full_game_locked": "locked",
	"open": "open",
}

# Panel accent states: 3 px vertical bar on the left edge.
const PANEL_ACCENT_STATES := {
	"done": PHOSPHOR,
	"next": SOLAR,
	"locked": MUTED,
	"can_unlock": VIOLET,
	"warning": CAUTION,
	"fail": ALERT,
	"": HAIRLINE,
}

# ------------------------------------------------------------------ tiers
const TIER_BUDGETS := {
	0: {"backdrop_draw_calls": 5, "backdrop_ms": 0.6, "ui_draw_calls": 40, "ui_verts": 3500},
	1: {"backdrop_draw_calls": 8, "backdrop_ms": 1.0, "ui_draw_calls": 55, "ui_verts": 6000},
	2: {"backdrop_draw_calls": 12, "backdrop_ms": 1.5, "ui_draw_calls": 70, "ui_verts": 9000},
}

static var _font_cache: Dictionary = {}

static func display_font(weight: int = WEIGHT_BOLD) -> Font:
	return Style.display_font(weight)

static func body_font(weight: int = WEIGHT_REGULAR) -> Font:
	return Style.body_font(weight)

static func mono_font(weight: int = WEIGHT_SEMIBOLD) -> Font:
	return Style.mono_font(weight)

## Font for a type role; tracking_em adds letter spacing via FontVariation.
static func role_font(role: String, tracking_em: float = 0.0) -> Font:
	var base: Font = body_font(WEIGHT_REGULAR)
	var weight := WEIGHT_REGULAR
	match role:
		"display", "h1":
			base = display_font(WEIGHT_BOLD)
			weight = WEIGHT_BOLD
		"h2":
			base = display_font(WEIGHT_SEMIBOLD)
			weight = WEIGHT_SEMIBOLD
		"value", "unit":
			base = mono_font(WEIGHT_SEMIBOLD if role == "value" else WEIGHT_MEDIUM)
			weight = WEIGHT_SEMIBOLD if role == "value" else WEIGHT_MEDIUM
		"label":
			base = body_font(WEIGHT_SEMIBOLD)
			weight = WEIGHT_SEMIBOLD
		"micro":
			base = body_font(WEIGHT_SEMIBOLD)
			weight = WEIGHT_SEMIBOLD
		_:
			base = body_font(WEIGHT_REGULAR)
			weight = WEIGHT_REGULAR
	if absf(tracking_em) < 0.0001:
		return base
	var key := "%s:%s:%.3f" % [role, str(weight), tracking_em]
	if _font_cache.has(key):
		return _font_cache[key] as Font
	var fv := FontVariation.new()
	fv.base_font = base
	fv.spacing_glyph = int(round(float(role_size(role)) * tracking_em))
	_font_cache[key] = fv
	return fv

static func role_size(role: String) -> int:
	match role:
		"display":
			return TYPE_DISPLAY
		"h1":
			return TYPE_H1
		"h2":
			return TYPE_H2
		"value":
			return TYPE_VALUE
		"unit":
			return int(round(float(TYPE_VALUE) * TYPE_UNIT_SCALE))
		"body":
			return TYPE_BODY
		"label":
			return TYPE_LABEL
		"micro":
			return TYPE_MICRO
		"display_small":
			return TYPE_DISPLAY_SMALL
	return TYPE_BODY

static func text_width(text: String, role: String, tracking_em: float = 0.0) -> float:
	var f := role_font(role, tracking_em)
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, role_size(role)).x

## Draws one line of text with tokens only. pos is the left baseline.
static func draw_text(canvas: CanvasItem, pos: Vector2, text: String, role: String, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, tracking_em: float = 0.0) -> void:
	if canvas == null or text == "":
		return
	# Godot ignores RIGHT alignment when width is negative. Anchor it from the
	# measured text width so callers can pass a right edge directly.
	if align == HORIZONTAL_ALIGNMENT_RIGHT and width < 0.0:
		pos.x -= text_width(text, role, tracking_em)
		align = HORIZONTAL_ALIGNMENT_LEFT
	canvas.draw_string(role_font(role, tracking_em), pos, text, align, width, role_size(role), color)

static func fit_text(text: String, role: String, max_width: float, tracking_em: float = 0.0) -> String:
	if max_width <= 1.0 or text == "" or text_width(text, role, tracking_em) <= max_width:
		return text
	var out := text
	var ell := "…"
	while out.length() > 1 and text_width(out + ell, role, tracking_em) > max_width:
		out = out.substr(0, out.length() - 1)
	out = out.strip_edges(false, true)
	return out + ell

static func wrap_text(text: String, role: String, max_width: float, max_lines: int = 3, tracking_em: float = 0.0) -> Array:
	var out: Array = []
	if text == "" or max_lines <= 0:
		return out
	var font := role_font(role, tracking_em)
	var px := role_size(role)
	var cur := ""
	for raw_word in text.split(" ", false):
		var word := str(raw_word)
		var trial := word if cur == "" else cur + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_width or cur == "":
			cur = trial
		else:
			out.append(cur)
			cur = word
			if out.size() >= max_lines:
				break
	if out.size() < max_lines and cur != "":
		out.append(cur)
	elif cur != "" and out.size() >= max_lines:
		var last_i := out.size() - 1
		out[last_i] = fit_text(str(out[last_i]) + " " + cur, role, max_width, tracking_em)
	return out

static func tracked(font: Font, px: int, tracking_em: float) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = font
	fv.spacing_glyph = int(round(float(px) * tracking_em))
	return fv

static func style_label(label: Label, role: String, color: Color, tracking_em: float = 0.0) -> void:
	if label == null:
		return
	label.add_theme_font_override("font", role_font(role, tracking_em))
	label.add_theme_font_size_override("font_size", role_size(role))
	label.add_theme_color_override("font_color", color)

# ------------------------------------------------------------------ shape helpers

static func box(bg: Color, border: Color, radius: int = RADIUS_CARD, border_width: int = 1, margin: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	sb.anti_aliasing = true
	return sb

static func shadow_spec(kind: String = "rest") -> Dictionary:
	match kind:
		"hover":
			return {"alpha": SHADOW_HOVER_ALPHA, "offset": SHADOW_HOVER_OFFSET}
		"sheet":
			return {"alpha": SHADOW_SHEET_ALPHA, "offset": SHADOW_SHEET_OFFSET}
		"none":
			return {"alpha": 0.0, "offset": Vector2.ZERO}
	return {"alpha": SHADOW_REST_ALPHA, "offset": SHADOW_REST_OFFSET}

static func state_accent(state: String) -> Color:
	if STATE_CHIP_ACCENTS.has(state):
		return STATE_CHIP_ACCENTS[state] as Color
	if PANEL_ACCENT_STATES.has(state):
		return PANEL_ACCENT_STATES[state] as Color
	return MUTED

static func state_tint(state: String, alpha: float = 0.12) -> Color:
	var c := state_accent(state)
	return Color(c.r, c.g, c.b, alpha)

static func step_state_to_accent(state: String) -> String:
	return str(STEP_STATE_TO_ACCENT.get(state, "locked"))

static func tier_flags(tier: int = -1) -> Dictionary:
	var t := QualityTier.current_tier if tier < 0 else int(tier)
	match t:
		QualityTier.Tier.HIGH:
			return {
				"grain": true, "inner_shadow": true, "hover_rim": true, "sweep": true,
				"sparkline": true, "diagram_anim": true, "gradient": true,
				"baked_shadow": true, "layered_shadow": true, "flat_panels": false,
				"pips_static": false, "value_roll": true, "emblem_shadow": true,
			}
		QualityTier.Tier.BALANCED:
			return {
				"grain": false, "inner_shadow": false, "hover_rim": false, "sweep": false,
				"sparkline": true, "diagram_anim": true, "gradient": true,
				"baked_shadow": true, "layered_shadow": false, "flat_panels": false,
				"pips_static": false, "value_roll": true, "emblem_shadow": true,
			}
	return {
		"grain": false, "inner_shadow": false, "hover_rim": false, "sweep": false,
		"sparkline": false, "diagram_anim": false, "gradient": false,
		"baked_shadow": false, "layered_shadow": false, "flat_panels": true,
		"pips_static": true, "value_roll": false, "emblem_shadow": false,
	}

static func tier_budget(tier: int = -1) -> Dictionary:
	var t := QualityTier.current_tier if tier < 0 else int(tier)
	return TIER_BUDGETS.get(t, TIER_BUDGETS[2])

static func motion_ms(ms: int) -> int:
	if SettingsStore.get_value("reduce_motion", false) or MotionScript.is_reduced():
		return 0
	return ms

static func motion_seconds(ms: int) -> float:
	return float(motion_ms(ms)) / 1000.0

static func roll_ms() -> int:
	if SettingsStore.get_value("reduce_motion", false) or MotionScript.is_reduced():
		return ROLL_REDUCED_MS
	return T_ROLL

static func is_reduced_motion() -> bool:
	return SettingsStore.get_value("reduce_motion", false) or MotionScript.is_reduced()

static func stagger_seconds(index: int) -> float:
	if is_reduced_motion():
		return 0.0
	return float(clampi(index, 0, T_STAGGER_MAX - 1) * T_STAGGER) / 1000.0

# ------------------------------------------------------------------ R1 fonts and contrast

static func _load_aether_font(path: String) -> FontFile:
	var key := "aether:" + path
	if _font_cache.has(key):
		return _font_cache[key] as FontFile
	var font: FontFile = null
	BootTiming.note_asset(path, "ui_tokens_font")
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is FontFile:
			font = res as FontFile
	if font == null:
		var raw := FontFile.new()
		if raw.load_dynamic_font(path) == OK:
			font = raw
	_font_cache[key] = font
	return font

static func a_display_font() -> Font:
	var key := "aether:display600"
	if _font_cache.has(key):
		return _font_cache[key] as Font
	var base := _load_aether_font(A_FONT_DISPLAY)
	if base == null:
		return ThemeDB.fallback_font
	# The OFL Space Grotesk file is variable; lock the display face to SemiBold 600.
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {"wght": 600}
	_font_cache[key] = fv
	return fv

static func a_body_font(strong: bool = false) -> Font:
	var f := _load_aether_font(A_FONT_BODY_STRONG if strong else A_FONT_BODY)
	return f if f != null else ThemeDB.fallback_font

static func a_mono_font() -> Font:
	var f := _load_aether_font(A_FONT_MONO)
	return f if f != null else ThemeDB.fallback_font

## Round 20: one sans family for flight. Numeric text asks for tabular figures.
static func a_hud_font(strong: bool = false, tabular: bool = false) -> Font:
	var key := "aether-hud:%s:%s" % [str(strong), str(tabular)]
	if _font_cache.has(key):
		return _font_cache[key] as Font
	var base := a_body_font(strong)
	if not tabular:
		_font_cache[key] = base
		return base
	var fv := FontVariation.new()
	fv.base_font = base
	fv.opentype_features = {"tnum": 1}
	_font_cache[key] = fv
	return fv

static func a_hud_text_width(text: String, px: int, strong: bool = false, tabular: bool = false, tracking_em: float = 0.0) -> float:
	var f := a_hud_font(strong, tabular)
	if absf(tracking_em) > 0.0001:
		f = a_tracked(f, px, tracking_em)
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

static func a_hud_draw(canvas: CanvasItem, pos: Vector2, text: String, px: int, color: Color, strong: bool = false, tabular: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, tracking_em: float = 0.0) -> void:
	if canvas == null or text == "":
		return
	var f := a_hud_font(strong, tabular)
	if absf(tracking_em) > 0.0001:
		f = a_tracked(f, px, tracking_em)
	if align == HORIZONTAL_ALIGNMENT_RIGHT and width < 0.0:
		pos.x -= f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		align = HORIZONTAL_ALIGNMENT_LEFT
	elif align == HORIZONTAL_ALIGNMENT_CENTER and width < 0.0:
		pos.x -= f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
		align = HORIZONTAL_ALIGNMENT_LEFT
	canvas.draw_string(f, pos, text, align, width, px, color)

## Composite a translucent surface over a background, for contrast checks.
static func a_composite(fg: Color, bg: Color) -> Color:
	var a := clampf(fg.a, 0.0, 1.0)
	return Color(fg.r * a + bg.r * (1.0 - a), fg.g * a + bg.g * (1.0 - a), fg.b * a + bg.b * (1.0 - a), 1.0)

static func a_font_ok() -> bool:
	return _load_aether_font(A_FONT_DISPLAY) != null and _load_aether_font(A_FONT_BODY) != null and _load_aether_font(A_FONT_BODY_STRONG) != null and _load_aether_font(A_FONT_MONO) != null

static func a_tracked(font: Font, px: int, tracking_em: float) -> FontVariation:
	var key := "aether-track:%d:%.3f:%d" % [font.get_instance_id(), tracking_em, px]
	if _font_cache.has(key):
		return _font_cache[key] as FontVariation
	var fv := FontVariation.new()
	fv.base_font = font
	fv.spacing_glyph = int(round(float(px) * tracking_em))
	_font_cache[key] = fv
	return fv

static func a_contrast(fg: Color, bg: Color) -> float:
	var a := _relative_luminance(fg)
	var b := _relative_luminance(bg)
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)

static func _relative_luminance(c: Color) -> float:
	var lin := func(v: float) -> float:
		return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * float(lin.call(c.r)) + 0.7152 * float(lin.call(c.g)) + 0.0722 * float(lin.call(c.b))

# ------------------------------------------------------------------ formatting

static func format_int(value: int) -> String:
	var s := str(absi(value))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if value < 0 else "") + out

static func format_clock(seconds: float) -> String:
	var total := int(maxf(0.0, seconds))
	var m := total / 60
	var s := total % 60
	return "%d:%02d" % [m, s]

static func format_t_plus(seconds: float) -> String:
	return "T+ " + format_clock(seconds)

static func format_number(value: float, decimals: int = 0) -> String:
	if decimals <= 0:
		return str(int(round(value)))
	return str(snappedf(value, pow(10.0, -decimals)))
