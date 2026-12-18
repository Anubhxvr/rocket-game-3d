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
