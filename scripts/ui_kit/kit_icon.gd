class_name KitIcon
extends Control
## K1 Icon: 24x24 thin-line family, 2 px stroke, round caps, drawn with _draw().
## No emoji, no texture. ~30 glyphs.

const GLYPHS := [
	"rocket", "engine", "tank", "nose", "fins", "leg", "chute", "heat", "decouple",
	"sun", "planet", "orbit", "lock", "check", "cross", "warn", "clock", "delta_v",
	"mass", "thrust", "undo", "redo", "rotate", "symmetry", "trash", "move", "help",
	"play", "pause", "search", "chevron_right", "chevron_down", "info", "settings",
]

var glyph_name: String = "rocket"
var color: Color = UITokens.IVORY
var stroke: float = 2.0
var pixel_size: float = 24.0
var draw_count: int = 0

func _init(p_glyph: String = "rocket", p_color: Color = UITokens.IVORY, p_px: float = 24.0, p_stroke: float = 2.0) -> void:
	glyph_name = p_glyph
	color = p_color
	pixel_size = p_px
	stroke = p_stroke
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(p_px, p_px)
	size = Vector2(p_px, p_px)

func set_glyph(p_glyph: String, p_color: Color = color) -> void:
	glyph_name = p_glyph
	color = p_color
	queue_redraw()

func _draw() -> void:
	draw_count += 1
	KitIcon.draw_glyph(self, glyph_name, Rect2(Vector2.ZERO, size), color, stroke)

func _pt(o: Vector2, u: float, x: float, y: float) -> Vector2:
	return o + Vector2(x, y) * u

static func _line(canvas: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	canvas.draw_line(a, b, col, w, true)
	canvas.draw_circle(a, w * 0.5, col)
	canvas.draw_circle(b, w * 0.5, col)

static func _poly(canvas: CanvasItem, pts: Array, col: Color, w: float, closed: bool = false) -> void:
	for i in range(pts.size() - 1):
		_line(canvas, pts[i], pts[i + 1], col, w)
	if closed and pts.size() > 2:
		_line(canvas, pts[pts.size() - 1], pts[0], col, w)

static func draw_glyph(canvas: CanvasItem, glyph: String, rect: Rect2, col: Color, width: float = 2.0) -> void:
	var s := minf(rect.size.x, rect.size.y)
	if s <= 0.5:
		return
	var u := s / 24.0
	var o := rect.position + (rect.size - Vector2(s, s)) * 0.5
	var w := maxf(1.0, width * (s / 24.0))
	match glyph:
		"rocket":
			# Body capsule + window + fins + exhaust.
			_poly(canvas, [P(o, u, 12, 2.5), P(o, u, 16.5, 8), P(o, u, 16.5, 15.5), P(o, u, 12, 19), P(o, u, 7.5, 15.5), P(o, u, 7.5, 8)], col, w, true)
			canvas.draw_arc(P(o, u, 12, 9.2), 1.5 * u, 0.0, TAU, 12, col, w * 0.8, true)
			_line(canvas, P(o, u, 7.5, 14), P(o, u, 4.5, 17.5), col, w)
			_line(canvas, P(o, u, 16.5, 14), P(o, u, 19.5, 17.5), col, w)
			_line(canvas, P(o, u, 10.5, 19.5), P(o, u, 10.5, 22), col, w * 0.8)
			_line(canvas, P(o, u, 13.5, 19.5), P(o, u, 13.5, 22), col, w * 0.8)
		"engine":
			_poly(canvas, [P(o, u, 8, 4), P(o, u, 16, 4), P(o, u, 17.5, 10), P(o, u, 20, 18), P(o, u, 4, 18), P(o, u, 6.5, 10)], col, w, true)
			_line(canvas, P(o, u, 8.5, 13.5), P(o, u, 15.5, 13.5), col, w)
		"tank":
			canvas.draw_arc(P(o, u, 12, 7), 5.5 * u, PI, TAU, 12, col, w, true)
			_line(canvas, P(o, u, 6.5, 7), P(o, u, 6.5, 19), col, w)
			_line(canvas, P(o, u, 17.5, 7), P(o, u, 17.5, 19), col, w)
			canvas.draw_arc(P(o, u, 12, 19), 5.5 * u, 0.0, PI, 12, col, w, true)
			_line(canvas, P(o, u, 6.5, 11.5), P(o, u, 17.5, 11.5), col, w * 0.8)
		"nose":
			_poly(canvas, [P(o, u, 12, 3), P(o, u, 17, 11), P(o, u, 17, 21), P(o, u, 7, 21), P(o, u, 7, 11)], col, w, true)
			_line(canvas, P(o, u, 7, 15), P(o, u, 17, 15), col, w * 0.8)
		"fins":
			_line(canvas, P(o, u, 12, 3), P(o, u, 12, 21), col, w)
			_poly(canvas, [P(o, u, 12, 13), P(o, u, 3, 21), P(o, u, 9, 21), P(o, u, 12, 18)], col, w)
			_poly(canvas, [P(o, u, 12, 13), P(o, u, 21, 21), P(o, u, 15, 21), P(o, u, 12, 18)], col, w)
		"leg":
			_line(canvas, P(o, u, 7, 4), P(o, u, 7, 14), col, w)
			_line(canvas, P(o, u, 7, 14), P(o, u, 3, 20), col, w)
			_line(canvas, P(o, u, 3, 20), P(o, u, 11, 20), col, w)
			_line(canvas, P(o, u, 7, 11), P(o, u, 11, 14), col, w * 0.8)
		"chute":
			canvas.draw_arc(P(o, u, 12, 9), 8 * u, PI, TAU, 16, col, w, true)
			_line(canvas, P(o, u, 4, 9), P(o, u, 9, 19), col, w * 0.8)
			_line(canvas, P(o, u, 20, 9), P(o, u, 15, 19), col, w * 0.8)
			_line(canvas, P(o, u, 12, 1), P(o, u, 12, 19), col, w * 0.8)
		"heat":
			_poly(canvas, [P(o, u, 12, 3), P(o, u, 12, 8), P(o, u, 17, 5), P(o, u, 16, 11), P(o, u, 20, 11), P(o, u, 17, 17), P(o, u, 12, 21), P(o, u, 7, 17), P(o, u, 4, 11), P(o, u, 8, 11), P(o, u, 7, 5), P(o, u, 12, 8)], col, w, true)
		"decouple":
			_poly(canvas, [P(o, u, 5, 3), P(o, u, 9, 3), P(o, u, 9, 9), P(o, u, 5, 9)], col, w, true)
			_poly(canvas, [P(o, u, 15, 15), P(o, u, 19, 15), P(o, u, 19, 21), P(o, u, 15, 21)], col, w, true)
			_line(canvas, P(o, u, 7, 10), P(o, u, 7, 13), col, w * 0.8)
			_line(canvas, P(o, u, 17, 11), P(o, u, 17, 14), col, w * 0.8)
			_line(canvas, P(o, u, 10, 17), P(o, u, 14, 17), col, w * 0.8)
		"sun":
			canvas.draw_arc(P(o, u, 12, 12), 4.2 * u, 0.0, TAU, 16, col, w, true)
			for i in 8:
				var a := TAU * float(i) / 8.0
				_line(canvas, P(o, u, 12, 12) + Vector2(cos(a), sin(a)) * 6.4 * u, P(o, u, 12, 12) + Vector2(cos(a), sin(a)) * 10 * u, col, w)
		"planet":
			canvas.draw_arc(P(o, u, 12, 12), 6.2 * u, 0.0, TAU, 18, col, w, true)
			canvas.draw_arc(P(o, u, 12, 12), 9.8 * u, -0.35, 0.55, 12, col, w * 0.8, true)
			canvas.draw_arc(P(o, u, 12, 12), 9.8 * u, PI - 0.35, PI + 0.55, 12, col, w * 0.8, true)
		"orbit":
			canvas.draw_arc(P(o, u, 12, 12), 5.5 * u, 0.0, TAU, 18, col, w, true)
			canvas.draw_circle(P(o, u, 19.5, 8), 2.0 * u, col)
			canvas.draw_arc(P(o, u, 12, 12), 9.2 * u, -0.7, 2.1, 18, col, w * 0.7, true)
		"lock":
			_poly(canvas, [P(o, u, 6, 11), P(o, u, 18, 11), P(o, u, 18, 21), P(o, u, 6, 21)], col, w, true)
			canvas.draw_arc(P(o, u, 12, 11), 4 * u, PI, TAU, 12, col, w, true)
			canvas.draw_circle(P(o, u, 12, 16), 1.4 * u, col)
		"check":
			_poly(canvas, [P(o, u, 4, 12.5), P(o, u, 9.5, 18), P(o, u, 20, 6)], col, w)
		"cross":
			_line(canvas, P(o, u, 6, 6), P(o, u, 18, 18), col, w)
			_line(canvas, P(o, u, 18, 6), P(o, u, 6, 18), col, w)
		"warn":
			_poly(canvas, [P(o, u, 12, 3), P(o, u, 21, 20), P(o, u, 3, 20)], col, w, true)
			_line(canvas, P(o, u, 12, 9), P(o, u, 12, 14.5), col, w)
			canvas.draw_circle(P(o, u, 12, 17.3), w * 0.6, col)
		"clock":
			canvas.draw_arc(P(o, u, 12, 12), 8.5 * u, 0.0, TAU, 20, col, w, true)
			_poly(canvas, [P(o, u, 12, 7), P(o, u, 12, 12), P(o, u, 16, 14.5)], col, w)
		"delta_v":
			# Delta triangle + v.
			_poly(canvas, [P(o, u, 4, 19), P(o, u, 11, 5), P(o, u, 18, 19)], col, w, true)
			_line(canvas, P(o, u, 15, 10), P(o, u, 19, 19), col, w)
			_line(canvas, P(o, u, 19, 19), P(o, u, 22, 10), col, w * 0.8)
		"mass":
			canvas.draw_arc(P(o, u, 12, 8), 3.5 * u, 0.0, TAU, 12, col, w, true)
			_poly(canvas, [P(o, u, 6, 21), P(o, u, 8, 12), P(o, u, 16, 12), P(o, u, 18, 21)], col, w, true)
			_line(canvas, P(o, u, 8, 16), P(o, u, 16, 16), col, w * 0.8)
		"thrust":
			_line(canvas, P(o, u, 12, 3), P(o, u, 12, 15), col, w)
			_poly(canvas, [P(o, u, 7, 10), P(o, u, 12, 15), P(o, u, 17, 10)], col, w)
			_poly(canvas, [P(o, u, 8, 18), P(o, u, 12, 21), P(o, u, 16, 18)], col, w * 0.8)
		"undo":
			canvas.draw_arc(P(o, u, 12, 13), 7 * u, PI * 1.0, PI * 2.15, 16, col, w, true)
			_poly(canvas, [P(o, u, 5, 6), P(o, u, 5, 13), P(o, u, 12, 13)], col, w)
		"redo":
			canvas.draw_arc(P(o, u, 12, 13), 7 * u, -PI * 0.15, PI * 1.0, 16, col, w, true)
			_poly(canvas, [P(o, u, 19, 6), P(o, u, 19, 13), P(o, u, 12, 13)], col, w)
		"rotate":
			canvas.draw_arc(P(o, u, 12, 12), 7.5 * u, -0.4, PI * 1.25, 18, col, w, true)
			_poly(canvas, [P(o, u, 15, 3.5), P(o, u, 19.5, 6), P(o, u, 15, 8.5)], col, w)
		"symmetry":
			_line(canvas, P(o, u, 12, 3), P(o, u, 12, 21), col, w)
			_poly(canvas, [P(o, u, 9, 6), P(o, u, 3, 12), P(o, u, 9, 18)], col, w)
			_poly(canvas, [P(o, u, 15, 6), P(o, u, 21, 12), P(o, u, 15, 18)], col, w)
		"trash":
			_line(canvas, P(o, u, 4, 7), P(o, u, 20, 7), col, w)
			_line(canvas, P(o, u, 9, 7), P(o, u, 10, 4), col, w)
			_line(canvas, P(o, u, 14, 4), P(o, u, 15, 7), col, w)
			_poly(canvas, [P(o, u, 6, 7), P(o, u, 7.5, 21), P(o, u, 16.5, 21), P(o, u, 18, 7)], col, w, true)
			_line(canvas, P(o, u, 10, 11), P(o, u, 10.5, 17), col, w * 0.7)
			_line(canvas, P(o, u, 14, 11), P(o, u, 13.5, 17), col, w * 0.7)
		"move":
			var c := P(o, u, 12, 12)
			for d_raw in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var d: Vector2 = d_raw
				_line(canvas, c, c + d * 8.0 * u, col, w)
				var tip: Vector2 = c + d * 8.0 * u
				var side: Vector2 = Vector2(-d.y, d.x) * 2.4 * u
				_line(canvas, tip, tip - d * 2.6 * u + side, col, w)
				_line(canvas, tip, tip - d * 2.6 * u - side, col, w)
		"help":
			canvas.draw_arc(P(o, u, 12, 12), 9 * u, 0.0, TAU, 20, col, w, true)
			canvas.draw_arc(P(o, u, 12, 9.5), 2.8 * u, PI * 0.9, PI * 2.3, 12, col, w, true)
			_line(canvas, P(o, u, 12, 12), P(o, u, 12, 14), col, w)
			canvas.draw_circle(P(o, u, 12, 17.5), w * 0.6, col)
		"play":
			_poly(canvas, [P(o, u, 7, 4.5), P(o, u, 19.5, 12), P(o, u, 7, 19.5)], col, w, true)
		"pause":
			_line(canvas, P(o, u, 9, 5), P(o, u, 9, 19), col, w * 1.2)
			_line(canvas, P(o, u, 15, 5), P(o, u, 15, 19), col, w * 1.2)
		"search":
			canvas.draw_arc(P(o, u, 10.5, 10.5), 6.2 * u, 0.0, TAU, 18, col, w, true)
			_line(canvas, P(o, u, 15.2, 15.2), P(o, u, 21, 21), col, w)
		"chevron_right":
			_poly(canvas, [P(o, u, 9, 5), P(o, u, 16, 12), P(o, u, 9, 19)], col, w)
		"chevron_down":
			_poly(canvas, [P(o, u, 5, 9), P(o, u, 12, 16), P(o, u, 19, 9)], col, w)
		"info":
			canvas.draw_arc(P(o, u, 12, 12), 9 * u, 0.0, TAU, 20, col, w, true)
			_line(canvas, P(o, u, 12, 10.5), P(o, u, 12, 17), col, w)
			canvas.draw_circle(P(o, u, 12, 7.2), w * 0.6, col)
		"settings":
			canvas.draw_arc(P(o, u, 12, 12), 3.6 * u, 0.0, TAU, 16, col, w, true)
			for i in 8:
				var a := TAU * float(i) / 8.0
				_line(canvas, P(o, u, 12, 12) + Vector2(cos(a), sin(a)) * 6.4 * u, P(o, u, 12, 12) + Vector2(cos(a), sin(a)) * 9.6 * u, col, w)
		_:
			canvas.draw_arc(P(o, u, 12, 12), 7 * u, 0.0, TAU, 16, col, w, true)

static func P(o: Vector2, u: float, x: float, y: float) -> Vector2:
	return o + Vector2(x, y) * u

static func draw_calls_for(glyph: String) -> int:
	return 8 if GLYPHS.has(glyph) else 2
