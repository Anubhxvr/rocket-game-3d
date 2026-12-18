class_name KitOrbitDiagram
extends Control
## K7 OrbitDiagram: 160x100. Body, launch dot, orbit circle, transfer ellipse,
## craft dot + arrow. Static points are cached once; the craft dot animates only
## on hero cards on High/Balanced and never under reduced motion.

const NOMINAL := Vector2(160.0, 100.0)

var body_color: Color = UITokens.ICE
var orbit_color: Color = UITokens.ICE
var transfer_color: Color = UITokens.SOLAR
var craft_angle: float = -0.6
var animate_craft: bool = false
var running: bool = false
var draw_count: int = 0
var process_updates: int = 0
var _orbit_pts: PackedVector2Array = PackedVector2Array()
var _transfer_pts: PackedVector2Array = PackedVector2Array()
var _cache_key: String = ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = NOMINAL
	size = NOMINAL

func set_colors(p_body: Color, p_orbit: Color = UITokens.ICE, p_transfer: Color = UITokens.SOLAR) -> void:
	body_color = p_body
	orbit_color = p_orbit
	transfer_color = p_transfer
	_cache_key = ""
	queue_redraw()

func set_animated(value: bool) -> void:
	animate_craft = value
	_refresh_processing()

func _refresh_processing() -> void:
	var tier_ok := bool(UITokens.tier_flags().get("diagram_anim", true))
	running = animate_craft and tier_ok and not UITokens.is_reduced_motion()
	set_process(running and is_visible_in_tree())

func _ready() -> void:
	_refresh_processing()

func _process(delta: float) -> void:
	if not running or not is_visible_in_tree():
		return
	craft_angle = fposmod(craft_angle + delta * 0.7, TAU)
	process_updates += 1
	queue_redraw()

func _build_cache() -> void:
	_cache_key = "%s:%s:%s" % [str(size), str(body_color), str(orbit_color)]
	var body := _body_center()
	var rx := minf(minf(size.x * 0.44, size.y * 0.78), minf(body.x - 4.0, size.x - body.x - 4.0))
	var ry := minf(size.y * 0.34, minf(body.y - 4.0, size.y - body.y - 4.0))
	_orbit_pts = PackedVector2Array()
	for i in 33:
		var a := TAU * float(i) / 32.0
		_orbit_pts.append(body + Vector2(cos(a) * rx, sin(a) * ry))
	_transfer_pts = PackedVector2Array()
	var trx := minf(rx * 1.15, minf(body.x - 3.0, size.x - body.x - 3.0))
	var try_ := minf(ry * 0.85, minf(body.y - 3.0, size.y - body.y - 3.0))
	var tc := body + Vector2(0.0, -ry * 0.15)
	for i in 33:
		var a := TAU * float(i) / 32.0
		_transfer_pts.append(tc + Vector2(cos(a) * trx, sin(a) * try_))

func _body_center() -> Vector2:
	return Vector2(size.x * 0.46, size.y * 0.62)

func _draw() -> void:
	draw_count += 1
	var key := "%s:%s:%s" % [str(size), str(body_color), str(orbit_color)]
	if key != _cache_key or _orbit_pts.is_empty():
		_build_cache()
	var body := _body_center()
	var rr := minf(size.x, size.y) * 0.155
	# Orbit circle (static cache).
	draw_polyline(_orbit_pts, Color(orbit_color.r, orbit_color.g, orbit_color.b, 0.55), 1.2, true)
	# Transfer ellipse (static cache).
	draw_polyline(_transfer_pts, Color(transfer_color.r, transfer_color.g, transfer_color.b, 0.75), 1.2, true)
	# Body.
	draw_circle(body, rr, body_color)
	draw_circle(body + Vector2(rr * 0.35, rr * 0.25), rr * 0.74, Color(UITokens.BG_DEEP.r, UITokens.BG_DEEP.g, UITokens.BG_DEEP.b, 0.45))
	# Launch dot.
	var launch := body + Vector2(rr * 0.95, -rr * 1.35)
	draw_circle(launch, 2.0, UITokens.SAND)
	# Craft dot + arrow on the orbit ellipse.
	var rx := minf(minf(size.x * 0.44, size.y * 0.78), minf(body.x - 4.0, size.x - body.x - 4.0))
	var ry := minf(size.y * 0.34, minf(body.y - 4.0, size.y - body.y - 4.0))
	var p := body + Vector2(cos(craft_angle) * rx, sin(craft_angle) * ry)
	var tangent := Vector2(-sin(craft_angle) * rx, cos(craft_angle) * ry).normalized()
	var side := Vector2(-tangent.y, tangent.x)
	draw_circle(p, 3.2, UITokens.SOLAR_BRIGHT)
	var tip := p + tangent * 8.0
	draw_line(p, tip, UITokens.SOLAR_BRIGHT, 1.8, true)
	draw_line(tip, tip - tangent * 4.0 + side * 2.6, UITokens.SOLAR_BRIGHT, 1.8, true)
	draw_line(tip, tip - tangent * 4.0 - side * 2.6, UITokens.SOLAR_BRIGHT, 1.8, true)

func estimated_draw_calls() -> int:
	return 7
