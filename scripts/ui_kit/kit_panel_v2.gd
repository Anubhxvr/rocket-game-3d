class_name KitPanelV2
extends Control
## K12 PanelV2: dark warm glass panel recipe.
## PANEL_BASE fill; +3 % vertical gradient at top; 1 px TOP_LIGHT inner top;
## 1 px HAIRLINE; baked 9-patch shadow; High adds 2 px bottom inner shadow,
## 3 % grain overlay and a 1 px hover rim. Card state accent: 3 px left edge bar
## (phosphor done, solar next, muted locked, violet can-unlock). No fill swap.

const GRAIN_TILE := 64
static var _grain_tex: ImageTexture = null

var accent_state: String = ""
var selected: bool = false
var shadow_kind: String = "rest"
var hovered: bool = false
var tier: int = -1
var radius: float = float(UITokens.RADIUS_CARD)
var panel_bg: Color = UITokens.PANEL_BASE
var draw_count: int = 0

func _init(p_state: String = "", p_selected: bool = false, p_shadow: String = "rest") -> void:
	accent_state = p_state
	selected = p_selected
	shadow_kind = p_shadow
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(80.0, 48.0)

static func grain_texture() -> ImageTexture:
	if _grain_tex != null:
		return _grain_tex
	var img := Image.create(GRAIN_TILE, GRAIN_TILE, false, Image.FORMAT_RGBA8)
	var seed_val := 1234567
	for y in GRAIN_TILE:
		for x in GRAIN_TILE:
			seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
			var v := float((seed_val >> 16) & 0xff) / 255.0
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	_grain_tex = ImageTexture.create_from_image(img)
	return _grain_tex

func set_state(state_name: String) -> void:
	if accent_state != state_name:
		accent_state = state_name
		queue_redraw()

func accent_color() -> Color:
	return UITokens.state_accent(UITokens.step_state_to_accent(accent_state) if UITokens.STEP_STATE_TO_ACCENT.has(accent_state) else accent_state)

func _flags() -> Dictionary:
	return UITokens.tier_flags(tier)

func set_tier(p_tier: int) -> void:
	tier = p_tier
	queue_redraw()

func set_hovered(value: bool) -> void:
	hovered = value
	queue_redraw()

func border_color() -> Color:
	if selected:
		return UITokens.SOLAR
	if hovered:
		return UITokens.STROKE_STRONG
	return UITokens.HAIRLINE

func border_width() -> int:
	return int(UITokens.STROKE_SELECTED) if selected else int(UITokens.STROKE)

func _draw() -> void:
	draw_count += 1
	var flags := _flags()
	var flat := bool(flags.get("flat_panels", false))
	var rect := Rect2(Vector2.ZERO, size)
	var fill := panel_bg
	if selected:
		fill = Color(
			lerpf(panel_bg.r, UITokens.SOLAR.r, 0.06),
			lerpf(panel_bg.g, UITokens.SOLAR.g, 0.06),
			lerpf(panel_bg.b, UITokens.SOLAR.b, 0.06),
			maxf(panel_bg.a, 0.90))
	var spec := UITokens.shadow_spec(shadow_kind)
	var sb := UITokens.box(fill, border_color(), int(radius), border_width())
	if not flat:
		sb.shadow_color = Color(0.0, 0.0, 0.0, float(spec.get("alpha", 0.30)))
		sb.shadow_offset = spec.get("offset", UITokens.SHADOW_REST_OFFSET) as Vector2
		sb.shadow_size = 1 if int(spec.get("offset", Vector2.ZERO).y) <= 8 else 2
		if bool(flags.get("layered_shadow", false)):
			# Extra baked halo behind the panel on High (still no live blur).
			var halo := UITokens.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), int(radius), 0)
			halo.shadow_color = Color(0.0, 0.0, 0.0, float(spec.get("alpha", 0.30)) * 0.55)
			halo.shadow_offset = (spec.get("offset", UITokens.SHADOW_REST_OFFSET) as Vector2) * 0.5 + Vector2(0, 2)
			halo.shadow_size = 6
			draw_style_box(halo, rect)
	draw_style_box(sb, rect)
	var bw := float(border_width())
	var inner := rect.grow(-bw)
	if not flat and bool(flags.get("gradient", true)) and inner.size.y > 6.0 and inner.size.x > radius * 2.0:
		# +3 % vertical gradient at the top (lighter toward the top light).
		var lift := UITokens.PANEL_TOP_LIFT
		var top_col := Color(minf(1.0, fill.r + lift), minf(1.0, fill.g + lift), minf(1.0, fill.b + lift), fill.a)
		var bot_col := Color(fill.r, fill.g, fill.b, fill.a)
		var gh := minf(inner.size.y * 0.5, 56.0)
		var x0 := inner.position.x + minf(radius, inner.size.x * 0.5)
		var x1 := inner.end.x - minf(radius, inner.size.x * 0.5)
		var y0 := inner.position.y
		draw_polygon(
			PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y0 + gh), Vector2(x0, y0 + gh)]),
			PackedColorArray([top_col, top_col, bot_col, bot_col]))
	# 1 px inner top highlight.
	var lx0 := inner.position.x + minf(radius, inner.size.x * 0.5)
	var lx1 := inner.end.x - minf(radius, inner.size.x * 0.5)
	if lx1 > lx0:
		draw_line(Vector2(lx0, inner.position.y + 1.0), Vector2(lx1, inner.position.y + 1.0), UITokens.TOP_LIGHT, 1.0)
	# High only: 2 px bottom inner shadow + 3 % grain overlay.
	if bool(flags.get("inner_shadow", false)) and inner.size.y > 8.0:
		var sx0 := inner.position.x + minf(radius, inner.size.x * 0.5)
		var sx1 := inner.end.x - minf(radius, inner.size.x * 0.5)
		var h := float(UITokens.INNER_SHADOW_PX)
		for i in 2:
			var a := UITokens.INNER_SHADOW.a * (0.55 - 0.18 * float(i))
			draw_line(Vector2(sx0, inner.end.y - 1.0 - float(i)), Vector2(sx1, inner.end.y - 1.0 - float(i)), Color(0, 0, 0, a), 1.0)
	if bool(flags.get("grain", false)) and inner.size.x > 4.0 and inner.size.y > 4.0:
		var tex := grain_texture()
		draw_texture_rect(tex, inner.grow(-2.0), true, Color(1, 1, 1, UITokens.GRAIN_ALPHA))
	# High only: 1 px hover rim light.
	if hovered and bool(flags.get("hover_rim", false)):
		draw_line(Vector2(lx0, inner.position.y + 1.0), Vector2(lx1, inner.position.y + 1.0), Color(UITokens.SOLAR_BRIGHT.r, UITokens.SOLAR_BRIGHT.g, UITokens.SOLAR_BRIGHT.b, 0.55), 1.0, true)
		draw_line(Vector2(inner.position.x + 1.0, inner.position.y + radius), Vector2(inner.position.x + 1.0, inner.end.y - radius), Color(UITokens.SOLAR_BRIGHT.r, UITokens.SOLAR_BRIGHT.g, UITokens.SOLAR_BRIGHT.b, 0.25), 1.0, true)
	# 3 px state accent bar on the left edge.
	if accent_state != "":
		var ac := accent_color()
		var bar := Rect2(inner.position.x + 1.0, inner.position.y + minf(radius, inner.size.y * 0.25), UITokens.ACCENT_BAR_W, maxf(0.0, inner.size.y - minf(radius, inner.size.y * 0.5)))
		if bar.size.x >= UITokens.ACCENT_BAR_W and bar.position.x + UITokens.ACCENT_BAR_W <= inner.end.x:
			draw_rect(bar, ac, true)

func accent_bar_rect() -> Rect2:
	var bw := float(border_width())
	var inner := Rect2(Vector2(bw, bw), size - Vector2(bw * 2.0, bw * 2.0))
	return Rect2(inner.position.x + 1.0, inner.position.y + minf(radius, inner.size.y * 0.25), UITokens.ACCENT_BAR_W, maxf(0.0, inner.size.y - minf(radius, inner.size.y * 0.5)))

func estimated_draw_calls() -> int:
	var flags := _flags()
	var n := 2
	if not bool(flags.get("flat_panels", false)):
		n += 1
	if bool(flags.get("layered_shadow", false)):
		n += 1
	if bool(flags.get("inner_shadow", false)):
		n += 1
	if bool(flags.get("grain", false)):
		n += 1
	if hovered and bool(flags.get("hover_rim", false)):
		n += 2
	if accent_state != "":
		n += 1
	return n
