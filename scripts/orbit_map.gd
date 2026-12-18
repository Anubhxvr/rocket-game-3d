extends Control
## Round 20 full-screen orbital map (layer 20). Replaces the HUD while open.
## One custom-drawn plot plus an opaque data rail. No old nudge/APSIS/WARP NODE/
## DEORBIT keys. Tags use the 8-slot collision algorithm and a 4/6 cap.

const T = preload("res://scripts/ui_tokens.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

const WARP_VALUES := [1.0, 10.0, 100.0, 1000.0, 10000.0]
const WARP_LABELS := ["1x", "10x", "100x", "1kx", "10kx"]
const TAG_SLOTS := [Vector2(1, 0), Vector2(0.707, -0.707), Vector2(0, -1), Vector2(-0.707, -0.707), Vector2(-1, 0), Vector2(-0.707, 0.707), Vector2(0, 1), Vector2(0.707, 0.707)]

var game_manager = null
var hud = null
var session = null
var vp: Vector2 = Vector2(844, 390)
var phone: bool = true
var plot_rect: Rect2 = Rect2()
var orbit_rect: Rect2 = Rect2()
var rail_rect: Rect2 = Rect2()
var strip_rect: Rect2 = Rect2()
var top_rect: Rect2 = Rect2()
var _open: bool = false
var _fade: float = 1.0
var _controls: Array = []
var _text_items: Array = []
var _geom: Dictionary = {}
var _geom_sig: String = ""
var _zoom: float = 1.0
var _center_world: Vector2 = Vector2.ZERO
var _view_center: Vector2 = Vector2.ZERO
var _scale: float = 1.0
var _selected_marker: String = ""
var _selected_handle: String = "prograde"
var _panning: bool = false
var _pan_start: Vector2 = Vector2.ZERO
var _pan_center: Vector2 = Vector2.ZERO
var _pan_moved: float = 0.0
var _touches: Dictionary = {}
var _pinch_last: float = 0.0
var _last_tap_ms: int = -1000
var _last_tap_pos: Vector2 = Vector2.ZERO
var _feedback: String = ""
var _feedback_until: float = 0.0
var _stars: Array = []
var _tag_cache: Array = []
var _tag_cache_sig: String = ""
var _tag_accum: float = 0.0
var last_frame_cost_ms: float = 0.0
var draw_count: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	_build_stars()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)

func setup(gm, hud_ref) -> void:
	game_manager = gm
	hud = hud_ref
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)

func set_session(s) -> void:
	session = s
	_geom_sig = ""
	queue_redraw()

func open_map() -> void:
	_open = true
	visible = true
	_fade = 0.0
	modulate.a = 0.0
	_geom_sig = ""
	queue_redraw()

func close_map() -> void:
	_open = false
	visible = false
	_panning = false
	_touches.clear()

func is_open() -> bool:
	return _open

func refresh_mode() -> void:
	_geom_sig = ""
	_build_controls()
	queue_redraw()

func apply_layout(p: Vector2) -> void:
	vp = p if p.x >= 100.0 and p.y >= 100.0 else Vector2(844, 390)
	phone = vp.x <= 900.0 or vp.y <= 480.0
	if phone:
		top_rect = Rect2(44, 10, 784, 42)
		plot_rect = Rect2(44, 60, 504, 310)
		orbit_rect = Rect2(56, 72, 480, 250)
		strip_rect = Rect2(44, 330, 504, 40)
		rail_rect = Rect2(560, 60, 268, 310)
	else:
		var rail_x: float = vp.x - 320.0
		top_rect = Rect2(56, 20, vp.x - 112.0, 48)
		plot_rect = Rect2(56, 80, rail_x - 28.0 - 56.0, 600)
		orbit_rect = Rect2(68, 92, plot_rect.size.x - 24.0, 536)
		strip_rect = Rect2(plot_rect.position.x, 636, plot_rect.size.x, 44)
		rail_rect = Rect2(rail_x, 80, 296, 600)
	_geom_sig = ""
	_build_controls()
	queue_redraw()

func _build_stars() -> void:
	_stars.clear()
	var seed_v: int = 2047
	for i in 72:
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var x: float = float(seed_v % 10000) / 10000.0
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var y: float = float(seed_v % 10000) / 10000.0
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var a: float = 0.18 + float(seed_v % 100) / 100.0 * 0.42
		_stars.append({"x": x, "y": y, "a": a})

# ---------------------------------------------------------------- layout helpers

func _top_rects() -> Dictionary:
	if phone:
		return {
			"back": Rect2(44, 10, 44, 44),
			"title": Vector2(100, 37),
			"chips": Rect2(556, 10, 220, 44),
			"help": Rect2(784, 10, 44, 44),
		}
	return {
		"back": Rect2(56, 20, 44, 44),
		"title": Vector2(112, 49),
		"chips": Rect2((vp.x - 220.0) * 0.5, 20, 220, 44),
		"help": Rect2(vp.x - 100.0, 20, 44, 44),
	}

func _chip_rect(i: int) -> Rect2:
	var tr: Dictionary = _top_rects()
	var base: Rect2 = tr["chips"]
	return Rect2(base.position.x + float(i) * 44.0, base.position.y, 44, 44)

func _chip_visual(i: int) -> Rect2:
	var r: Rect2 = _chip_rect(i)
	return Rect2(r.position.x + 2.0, r.position.y + 6.0, 40, 32)

func _tile_size() -> Vector2:
	return Vector2(118, 34) if phone else Vector2(128, 40)

func _tile_rects() -> Array:
	var out: Array = []
	var ts: Vector2 = _tile_size()
	var gap: float = 8.0
	var x0: float = rail_rect.position.x + 12.0
	var y0: float = rail_rect.position.y + 36.0
	var count: int = 8 if _advanced() else 4
	for i in count:
		var col: int = i % 2
		var row: int = i / 2
		out.append(Rect2(x0 + float(col) * (ts.x + gap), y0 + float(row) * (ts.y + gap), ts.x, ts.y))
	return out

func _rail_bottom_rects() -> Dictionary:
	var x0: float = rail_rect.position.x + 12.0
	var w: float = rail_rect.size.x - 24.0
	var bottom: float = rail_rect.end.y - 12.0
	var has_plan: bool = _has_plan()
	var clear_r := Rect2()
	var primary_r := Rect2()
	if has_plan:
		clear_r = Rect2(x0, bottom - 32.0, w, 32.0)
		primary_r = Rect2(x0, clear_r.position.y - 8.0 - 44.0, w, 44.0)
	else:
		primary_r = Rect2(x0, bottom - 44.0, w, 44.0)
	var next_y: float = primary_r.position.y - 24.0
	return {"primary": primary_r, "clear": clear_r, "next_y": next_y}

func _stepper_rects() -> Array:
	var out: Array = []
	if not _advanced():
		return out
	var labels: Array = ["-100", "-10", "-1", "+1", "+10", "+100"]
	var total_w: float = 6.0 * 44.0 + 5.0 * 4.0
	var x0: float = orbit_rect.position.x + (orbit_rect.size.x - total_w) * 0.5
	var y: float = strip_rect.position.y - 48.0
	for i in labels.size():
		out.append({"id": "step_" + str(labels[i]), "label": str(labels[i]), "rect": Rect2(x0 + float(i) * 48.0, y, 44, 44)})
	return out

func _advanced() -> bool:
	return hud != null and hud.has_method("is_advanced") and hud.is_advanced()

func _has_plan() -> bool:
	if session == null:
		return false
	if session.node is Dictionary and bool(session.node.get("active", false)):
		return true
	if session.transfer is Dictionary and bool(session.transfer.get("active", false)):
		return true
	return false

func _build_controls() -> void:
	_controls.clear()
	var tr: Dictionary = _top_rects()
	_controls.append({"id": "back", "rect": tr["back"]})
	_controls.append({"id": "help", "rect": tr["help"]})
	for i in 5:
		_controls.append({"id": "warp_%d" % i, "rect": _chip_rect(i), "visual": _chip_visual(i)})
	var rb: Dictionary = _rail_bottom_rects()
	_controls.append({"id": "primary", "rect": rb["primary"]})
	if _has_plan():
		_controls.append({"id": "clear_plan", "rect": rb["clear"]})
	if _advanced():
		for s in _stepper_rects():
			_controls.append({"id": s["id"], "rect": s["rect"], "label": s["label"]})
		# Node handles around the craft marker.
		var g: Dictionary = _compute_geometry()
		var craft: Vector2 = g.get("craft", Vector2.ZERO)
		if craft != Vector2.ZERO:
			_controls.append({"id": "handle_prograde", "rect": Rect2(craft.x + 46.0 - 22.0, craft.y - 22.0, 44, 44), "center": craft + Vector2(24, 0)})
			_controls.append({"id": "handle_retrograde", "rect": Rect2(craft.x - 46.0 - 22.0, craft.y - 22.0, 44, 44), "center": craft + Vector2(-46, 0)})
			_controls.append({"id": "handle_normal", "rect": Rect2(craft.x - 22.0, craft.y - 46.0 - 22.0, 44, 44), "center": craft + Vector2(0, -46)})
			_controls.append({"id": "handle_radial", "rect": Rect2(craft.x - 22.0, craft.y + 46.0 - 22.0, 44, 44), "center": craft + Vector2(0, 46)})

# ---------------------------------------------------------------- geometry

func _orbit_xy(p: float, e: float, raan: float, argp: float, inc: float, nu: float) -> Vector2:
	var r: float = p / maxf(1e-9, 1.0 + e * cos(nu))
	var u: float = argp + nu
	var cu: float = cos(u)
	var su: float = sin(u)
	var cr: float = cos(raan)
	var sr: float = sin(raan)
	var ci: float = cos(inc)
	return Vector2(r * (cr * cu - sr * su * ci), r * (sr * cu + cr * su * ci))

func _ellipse_points(el: Dictionary, n_pts: int = 120) -> Array:
	var pts: Array = []
	if not bool(el.get("valid", false)):
		return pts
	var e: float = float(el.get("e", 0.0))
	var a: float = float(el.get("a", 0.0))
	if a <= 0.0:
		return pts
	var p: float = float(el.get("p", 0.0))
	if p <= 0.0:
		p = a * (1.0 - e * e)
	var raan: float = float(el.get("raan", 0.0))
	var argp: float = float(el.get("argp", 0.0))
	var inc: float = clampf(float(el.get("i", 0.0)), 0.0, PI)
	if e < 1.0:
		for k in n_pts + 1:
			pts.append(_orbit_xy(p, e, raan, argp, inc, TAU * float(k) / float(n_pts)))
	else:
		var nu_max: float = acos(-1.0 / e) - 0.02
		for k in n_pts + 1:
			pts.append(_orbit_xy(p, e, raan, argp, inc, -nu_max + 2.0 * nu_max * float(k) / float(n_pts)))
	return pts

func _fit_radius() -> float:
	if session == null:
		return 1.0
	var r_body: float = float(session.body_radius())
	var r_max: float = r_body * 1.45
	var el: Dictionary = session.elements()
	if bool(el.get("valid", false)):
		var apo: float = float(el.get("apoapsis", 0.0))
		if is_finite(apo) and apo > 0.0:
			r_max = maxf(r_max, apo)
		if bool(el.get("hyperbolic", false)):
			r_max = maxf(r_max, OrbitMathScript.radius(session.state) * 1.8)
	if _advanced():
		var n: Dictionary = session.node if session.node is Dictionary else {}
		if bool(n.get("active", false)):
			var pe: Dictionary = n.get("predicted_elements", {})
			if bool(pe.get("valid", false)) and is_finite(float(pe.get("apoapsis", 0.0))):
				r_max = maxf(r_max, float(pe.apoapsis))
		var tr: Dictionary = session.transfer if session.transfer is Dictionary else {}
		if bool(tr.get("active", false)):
			var post: Dictionary = tr.get("predicted_post_burn", {})
			if not post.is_empty():
				var pel: Dictionary = OrbitMathScript.elements_from_state(post, float(session.mu()))
				if bool(pel.get("valid", false)) and is_finite(float(pel.get("apoapsis", 0.0))):
					r_max = maxf(r_max, float(pel.apoapsis))
	return maxf(r_max, 1.0)

func _compute_view() -> void:
	if session == null:
		_scale = 1.0
		_view_center = Vector2.ZERO
		return
	var fit: float = _fit_radius()
	_scale = minf(orbit_rect.size.x, orbit_rect.size.y) * 0.44 / maxf(fit, 1.0) * _zoom
	_view_center = _center_world

func _to_screen(world: Vector2) -> Vector2:
	var c: Vector2 = orbit_rect.get_center()
	return Vector2(c.x + (world.x - _view_center.x) * _scale, c.y - (world.y - _view_center.y) * _scale)

func _to_world(screen: Vector2) -> Vector2:
	var c: Vector2 = orbit_rect.get_center()
	return Vector2(_view_center.x + (screen.x - c.x) / maxf(_scale, 1e-12), _view_center.y - (screen.y - c.y) / maxf(_scale, 1e-12))

func _signature() -> String:
	if session == null:
		return "none|%s|%s|%s|%s" % [str(vp), str(_zoom), str(_center_world), str(_advanced())]
	var st: Dictionary = session.state
	var n: Dictionary = session.node if session.node is Dictionary else {}
	var tr: Dictionary = session.transfer if session.transfer is Dictionary else {}
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		str(vp), str(_zoom), str(_center_world), str(_advanced()),
		snappedf(float(st.get("x", 0.0)), 10.0), snappedf(float(st.get("y", 0.0)), 10.0),
		snappedf(float(st.get("vx", 0.0)), 0.5), snappedf(float(st.get("vy", 0.0)), 0.5),
		str(n.get("active", false)), str(tr.get("active", false)), str(session.phase)
	]

func _compute_geometry(force: bool = false) -> Dictionary:
	var sig: String = _signature()
	if not force and sig == _geom_sig and not _geom.is_empty():
		return _geom
	_geom_sig = sig
	_compute_view()
	var g := {
		"body": Vector2.ZERO, "body_screen": Vector2.ZERO, "craft": Vector2.ZERO, "craft_world": Vector2.ZERO,
		"orbit": PackedVector2Array(), "target": PackedVector2Array(), "planned": PackedVector2Array(),
		"transfer": PackedVector2Array(), "soi": PackedVector2Array(), "ap": Vector2.ZERO, "pe": Vector2.ZERO,
		"ap_valid": false, "pe_valid": false, "pe_impact": false, "target_world": Vector2.ZERO,
		"markers": [], "scale": _scale, "center": _view_center,
	}
	if session == null:
		_geom = g
		return g
	var body_s: Vector2 = _to_screen(Vector2.ZERO)
	g["body_screen"] = body_s
	var st: Dictionary = session.state
	var craft_w: Vector2 = Vector2(float(st.get("x", 0.0)), float(st.get("y", 0.0)))
	var craft_s: Vector2 = _to_screen(craft_w)
	g["craft_world"] = craft_w
	g["craft"] = craft_s
	var el: Dictionary = session.elements()
	var mu: float = float(session.mu())
	var orbit_pts: Array = _ellipse_points(el, 120)
	var packed := PackedVector2Array()
	for p in orbit_pts:
		packed.append(_to_screen(p))
	g["orbit"] = packed
	var r_body: float = float(session.body_radius())
	if bool(el.get("valid", false)):
		var p_sem: float = float(el.get("p", 0.0))
		if p_sem <= 0.0:
			p_sem = float(el.get("a", 0.0)) * (1.0 - float(el.get("e", 0.0)) * float(el.get("e", 0.0)))
		var raan: float = float(el.get("raan", 0.0))
		var argp: float = float(el.get("argp", 0.0))
		var inc: float = clampf(float(el.get("i", 0.0)), 0.0, PI)
		var e: float = float(el.get("e", 0.0))
		var ap_w: Vector2 = _orbit_xy(p_sem, e, raan, argp, inc, PI)
		var pe_w: Vector2 = _orbit_xy(p_sem, e, raan, argp, inc, 0.0)
		g["ap"] = _to_screen(ap_w)
		g["pe"] = _to_screen(pe_w)
		g["ap_valid"] = is_finite(float(el.get("apoapsis", 0.0)))
		g["pe_valid"] = true
		g["pe_impact"] = float(el.get("periapsis", 0.0)) <= r_body
	# Target orbit (orange) and target body.
	var target_id: String = str(session.target_id)
	if target_id != "" and str(session.frame) == "earth":
		var orb_r: float = float(session.target.get("orbit_radius_m", 0.0))
		if orb_r > 0.0:
			var tp := PackedVector2Array()
			for k in 97:
				var ang: float = TAU * float(k) / 96.0
				tp.append(_to_screen(Vector2(cos(ang), sin(ang)) * orb_r))
			g["target"] = tp
			var period: float = float(session.target.get("orbit_period_s", 0.0))
			if period > 0.0:
				var ang2: float = TAU * fposmod(float(session.time) / period, 1.0)
				g["target_world"] = Vector2(cos(ang2), sin(ang2)) * orb_r
	# Advanced: planned orbit, transfer arc, SOI.
	if _advanced():
		var n: Dictionary = session.node if session.node is Dictionary else {}
		if bool(n.get("active", false)):
			var pe: Dictionary = n.get("predicted_elements", {})
			var pp := PackedVector2Array()
			for p in _ellipse_points(pe, 100):
				pp.append(_to_screen(p))
			g["planned"] = pp
		var tr: Dictionary = session.transfer if session.transfer is Dictionary else {}
		if bool(tr.get("active", false)):
			var post: Dictionary = tr.get("predicted_post_burn", {})
			if not post.is_empty():
				var pel: Dictionary = OrbitMathScript.elements_from_state(post, mu)
				var tp2 := PackedVector2Array()
				for p in _ellipse_points(pel, 100):
					tp2.append(_to_screen(p))
				g["transfer"] = tp2
			var soi_r: float = float(session.target.get("soi_radius", 0.0))
			if soi_r > 0.0 and g["target_world"] != Vector2.ZERO:
				var c: Vector2 = _to_screen(g["target_world"])
				var sp := PackedVector2Array()
				for k in 65:
					var a2: float = TAU * float(k) / 64.0
					sp.append(c + Vector2(cos(a2), sin(a2)) * soi_r * _scale)
				g["soi"] = sp
	# Markers and tags.
	var markers: Array = []
	markers.append({"id": "craft", "pos": craft_s, "label": "SHIP", "priority": 0})
	if g["target_world"] != Vector2.ZERO:
		markers.append({"id": "target", "pos": _to_screen(g["target_world"]), "label": str(session.target.get("name", "TARGET")).to_upper(), "priority": 1})
	if bool(g["ap_valid"]):
		markers.append({"id": "ap", "pos": g["ap"], "label": "AP · " + _fmt_alt(float(session.apoapsis_alt())), "priority": 2})
	if bool(g["pe_valid"]):
		var pe_lbl: String = "PE · IMPACT" if bool(g["pe_impact"]) else "PE · " + _fmt_alt(float(session.periapsis_alt()))
		markers.append({"id": "pe", "pos": g["pe"], "label": pe_lbl, "priority": 3})
	markers.append({"id": "body", "pos": body_s, "label": str(session.primary.get("name", "EARTH")).to_upper(), "priority": 4})
	g["markers"] = markers
	_geom = g
	_tag_cache_sig = ""
	return g

func _fmt_alt(m: float) -> String:
	if not is_finite(m):
		return "ESCAPE"
	if m <= 0.0:
		return "IMPACT"
	if m >= 1000.0:
		return "%.0f km" % (m / 1000.0)
	return "%d m" % int(round(m))

func _fmt_km(m: float) -> String:
	if absf(m) >= 1000.0:
		return "%.1f km" % (m / 1000.0)
	return "%d m" % int(round(m))

func _fmt_speed(v: float) -> String:
	if v >= 1000.0:
		return "%.2f km/s" % (v / 1000.0)
	return "%d m/s" % int(round(v))

func _fmt_duration(sec: float) -> String:
	if not is_finite(sec) or sec < 0.0:
		return "--"
	var s: int = int(round(sec))
	if s < 60:
		return "%ds" % s
	if s < 3600:
		return "%dm %02ds" % [s / 60, s % 60]
	if s < 86400:
		return "%dh %02dm" % [s / 3600, (s % 3600) / 60]
	return "%d d" % int(round(float(s) / 86400.0))

# ---------------------------------------------------------------- tag placement

## Pure tag placement. markers: [{id,pos,label,priority}]. blocked: [Rect2].
## Returns placed tags [{id,rect,text,anchor,leader}] with no overlaps.
static func place_tags(markers: Array, plot: Rect2, blocked: Array, is_phone: bool) -> Array:
	var cap: int = 4 if is_phone else 6
	var tag_h: float = 18.0 if is_phone else 20.0
	var font_px: int = 12 if is_phone else 13
	var max_w: float = 92.0 if is_phone else 110.0
	var sorted: Array = markers.duplicate()
	sorted.sort_custom(func(a, b): return int(a.get("priority", 99)) < int(b.get("priority", 99)))
	var placed: Array = []
	var marker_pts: Array = []
	for m in sorted:
		marker_pts.append(m.get("pos", Vector2.ZERO))
	for m in sorted:
		if placed.size() >= cap:
			break
		var text: String = str(m.get("label", ""))
		if text == "":
			continue
		var tw: float = T.a_hud_text_width(text, font_px, true, false)
		var w: float = tw + 12.0
		if w > max_w:
			continue
		var anchor: Vector2 = m.get("pos", Vector2.ZERO)
		var chosen := Rect2()
		var found: bool = false
		for slot in TAG_SLOTS:
			var dir: Vector2 = slot
			var pos := Vector2.ZERO
			if dir.x > 0.5:
				pos.x = anchor.x + 14.0
			elif dir.x < -0.5:
				pos.x = anchor.x - 14.0 - w
			else:
				pos.x = anchor.x - w * 0.5
			if dir.y > 0.5:
				pos.y = anchor.y + 14.0
			elif dir.y < -0.5:
				pos.y = anchor.y - 14.0 - tag_h
			else:
				pos.y = anchor.y - tag_h * 0.5
			var cand := Rect2(pos, Vector2(w, tag_h))
			if not _tag_slot_ok(cand, placed, marker_pts, plot, blocked):
				continue
			chosen = cand
			found = true
			break
		if not found:
			continue
		var nearest: Vector2 = Vector2(clampf(anchor.x, chosen.position.x, chosen.end.x), clampf(anchor.y, chosen.position.y, chosen.end.y))
		var leader: float = anchor.distance_to(nearest)
		if leader > 40.0:
			continue
		placed.append({"id": str(m.get("id", "")), "rect": chosen, "text": text, "anchor": anchor, "leader": leader})
	return placed

static func _tag_slot_ok(cand: Rect2, placed: Array, marker_pts: Array, plot: Rect2, blocked: Array) -> bool:
	if not plot.grow(-4.0).encloses(cand):
		return false
	var padded: Rect2 = cand.grow(4.0)
	for p in placed:
		if padded.intersects(p["rect"]):
			return false
	for b in blocked:
		if padded.intersects(b):
			return false
	for mp in marker_pts:
		var nearest: Vector2 = Vector2(clampf(mp.x, cand.position.x, cand.end.x), clampf(mp.y, cand.position.y, cand.end.y))
		if nearest.distance_to(mp) <= 10.0:
			return false
	return true

func _blocked_rects() -> Array:
	var tr: Dictionary = _top_rects()
	return [rail_rect, strip_rect, Rect2(tr["back"]), Rect2(tr["help"]), Rect2(tr["chips"])]

func _tags() -> Array:
	var g: Dictionary = _compute_geometry()
	var sig: String = _geom_sig + "|" + str(_selected_marker)
	if sig == _tag_cache_sig:
		return _tag_cache
	_tag_cache_sig = sig
	_tag_cache = place_tags(g.get("markers", []), orbit_rect, _blocked_rects(), phone)
	return _tag_cache

# ---------------------------------------------------------------- drawing

func _box(r: Rect2, bg: Color, border: Color, radius: int = 12, bw: int = 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	draw_style_box(sb, r)

func _txt(text: String, x: float, baseline: float, px: int, color: Color, strong: bool = false, tabular: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, tracking: float = 0.0) -> void:
	if text == "":
		return
	T.a_hud_draw(self, Vector2(x, baseline), text, px, color, strong, tabular, align, width, tracking)
	var w: float = T.a_hud_text_width(text, px, strong, tabular, tracking)
	var rx := x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		rx = x - w * 0.5 if width < 0.0 else x
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		rx = x - w if width < 0.0 else x
	_text_items.append({"text": text, "px": px, "color": color, "rect": Rect2(rx, baseline - float(px), w, float(px) * 1.2)})

func _process(delta: float) -> void:
	if not _open:
		return
	if _fade < 1.0:
		_fade = minf(1.0, _fade + delta / 0.16)
		modulate.a = _fade
	_tag_accum += delta
	if _tag_accum >= 0.1:
		_tag_accum = 0.0
		_tag_cache_sig = ""
		queue_redraw()
	if _feedback != "" and Time.get_ticks_msec() / 1000.0 > _feedback_until:
		_feedback = ""
		queue_redraw()

func _draw() -> void:
	draw_count += 1
	_text_items.clear()
	_build_controls()
	# Opaque map background + static stars.
	draw_rect(Rect2(Vector2.ZERO, vp), T.A_HUD_MAP_BG, true)
	for s in _stars:
		draw_circle(Vector2(float(s["x"]) * vp.x, float(s["y"]) * vp.y), 1.0, Color(1, 1, 1, float(s["a"])))
	var g: Dictionary = _compute_geometry()
	_draw_plot(g)
	_draw_top()
	_draw_rail(g)
	_draw_strip(g)
	if _advanced():
		_draw_handles(g)
		_draw_steppers()
	if _feedback != "":
		var fw: float = minf(plot_rect.size.x - 24.0, T.a_hud_text_width(_feedback, 13, true, false) + 24.0)
		var fr := Rect2(plot_rect.position.x + (plot_rect.size.x - fw) * 0.5, plot_rect.end.y - 58.0, fw, 28)
		_box(fr, Color(T.A_HUD_RAIL.r, T.A_HUD_RAIL.g, T.A_HUD_RAIL.b, 0.94), T.A_HUD_BORDER, 12)
		_txt(_feedback, fr.position.x + fr.size.x * 0.5, fr.position.y + 19.0, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_plot(g: Dictionary) -> void:
	# Plot clip: tags and markers stay inside the plot.
	var body_s: Vector2 = g.get("body_screen", Vector2.ZERO)
	# SOI (Advanced, dotted white 25%).
	if _advanced() and not (g.get("soi", PackedVector2Array()) as PackedVector2Array).is_empty():
		_draw_dashed(g["soi"], Color(1, 1, 1, 0.25), 1.0, 3.0, 4.0)
	# Transfer arc (green 2 px), target orbit (orange 1.5), current orbit (cyan 2.5).
	if not (g.get("transfer", PackedVector2Array()) as PackedVector2Array).is_empty():
		draw_polyline(g["transfer"], T.A_HUD_GREEN, 2.0, true)
	if not (g.get("target", PackedVector2Array()) as PackedVector2Array).is_empty():
		draw_polyline(g["target"], T.A_HUD_ORANGE, 1.5, true)
	if not (g.get("orbit", PackedVector2Array()) as PackedVector2Array).is_empty():
		draw_polyline(g["orbit"], T.A_HUD_CYAN, 2.5, true)
	if _advanced() and not (g.get("planned", PackedVector2Array()) as PackedVector2Array).is_empty():
		_draw_dashed(g["planned"], T.A_HUD_TEXT, 2.0, 6.0, 4.0)
	# Body disc fixed 36/48 px.
	var br: float = 18.0 if phone else 24.0
	draw_circle(body_s, br, Color(0.16, 0.36, 0.56, 1.0))
	draw_arc(body_s, br, 0.0, TAU, 32, T.A_HUD_CYAN, 1.5, true)
	draw_arc(body_s, br * 0.62, -0.8, 0.8, 16, Color(0.43, 0.89, 0.60, 0.55), 1.5, true)
	_txt("not to scale", body_s.x, body_s.y + br + 14.0, 12, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_CENTER)
	# Target body dot.
	if g.get("target_world", Vector2.ZERO) != Vector2.ZERO:
		var ts: Vector2 = _to_screen(g["target_world"])
		draw_circle(ts, 5.0, T.A_HUD_ORANGE)
	# Ap square, Pe diamond.
	if bool(g.get("ap_valid", false)):
		var ap: Vector2 = g["ap"]
		draw_rect(Rect2(ap.x - 3.0, ap.y - 3.0, 6.0, 6.0), T.A_HUD_TEXT, true)
	if bool(g.get("pe_valid", false)):
		var pe: Vector2 = g["pe"]
		var col: Color = T.A_HUD_RED if bool(g.get("pe_impact", false)) else T.A_HUD_TEXT
		draw_polyline(PackedVector2Array([pe + Vector2(0, -4), pe + Vector2(4, 0), pe + Vector2(0, 4), pe + Vector2(-4, 0), pe + Vector2(0, -4)]), col, 2.0, true)
	# Craft: 8 px white dot + 2 px cyan ring + direction wedge.
	var craft: Vector2 = g.get("craft", Vector2.ZERO)
	if session != null:
		var st: Dictionary = session.state
		var vel: Vector2 = Vector2(float(st.get("vx", 0.0)), float(st.get("vy", 0.0)))
		if vel.length() > 0.01:
			var d: Vector2 = vel.normalized()
			var side := Vector2(-d.y, d.x)
			draw_colored_polygon(PackedVector2Array([craft + d * 15.0, craft + d * 8.0 + side * 4.0, craft + d * 8.0 - side * 4.0]), T.A_HUD_CYAN)
	draw_circle(craft, 6.0, T.A_HUD_CYAN)
	draw_circle(craft, 4.0, T.A_HUD_TEXT)
	# Tags: leader then pill then text.
	for tag in _tags():
		var r: Rect2 = tag["rect"]
		var anchor: Vector2 = tag["anchor"]
		var nearest: Vector2 = Vector2(clampf(anchor.x, r.position.x, r.end.x), clampf(anchor.y, r.position.y, r.end.y))
		draw_line(anchor, nearest, Color(1, 1, 1, 0.35), 1.0, true)
		var sel: bool = str(tag["id"]) == _selected_marker
		_box(r, Color(0.04, 0.05, 0.07, 0.72), T.A_HUD_ORANGE if sel else T.A_HUD_BORDER, 8, 2 if sel else 1)
		_txt(str(tag["text"]), r.position.x + 6.0, r.position.y + (13.0 if phone else 14.0), 12 if phone else 13, T.A_HUD_TEXT, true, false)

func _draw_dashed(pts: PackedVector2Array, color: Color, width: float, dash: float, gap: float) -> void:
	if pts.size() < 2:
		return
	var period: float = dash + gap
	var carry: float = 0.0
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		if seg <= 0.001:
			continue
		var dir: Vector2 = (b - a) / seg
		var t: float = 0.0
		while t < seg:
			var phase: float = fposmod(carry + t, period)
			if phase < dash:
				var run: float = minf(seg - t, dash - phase)
				draw_line(a + dir * t, a + dir * (t + run), color, width, true)
				t += run
			else:
				t += minf(seg - t, period - phase)
		carry = fposmod(carry + seg, period)

func _draw_top() -> void:
	var tr: Dictionary = _top_rects()
	var back: Rect2 = tr["back"]
	_box(back, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	var bc: Vector2 = back.get_center()
	draw_polyline(PackedVector2Array([bc + Vector2(4, -6), bc + Vector2(-2, 0), bc + Vector2(4, 6)]), T.A_HUD_TEXT, 2.0, true)
	var title_pos: Vector2 = tr["title"]
	var title: String = "EARTH · ORBIT"
	if session != null:
		title = "%s · %s" % [str(session.primary.get("name", "Earth")).to_upper(), "ORBIT" if str(session.frame) == "earth" else "MOON"]
	_txt(title, title_pos.x, title_pos.y, 16, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
	# Warp chips.
	var active_i: int = _active_warp_index()
	for i in 5:
		var vr: Rect2 = _chip_visual(i)
		var active: bool = i == active_i
		var bg: Color = Color(T.A_HUD_ORANGE.r, T.A_HUD_ORANGE.g, T.A_HUD_ORANGE.b, 0.18) if active else T.A_HUD_SURFACE
		_box(vr, bg, T.A_HUD_ORANGE if active else T.A_HUD_BORDER, 12, 2 if active else 1)
		_txt(WARP_LABELS[i], vr.position.x + vr.size.x * 0.5, vr.position.y + vr.size.y * 0.5 + 4.0, 12, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_CENTER)
	var help: Rect2 = tr["help"]
	_box(help, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	_txt("?", help.position.x + help.size.x * 0.5, help.position.y + help.size.y * 0.5 + 5.0, 16, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _active_warp_index() -> int:
	var mult: float = 1.0
	if session != null:
		mult = float(session.warp_multiplier)
	elif game_manager != null and "time_warp_multiplier" in game_manager:
		mult = float(game_manager.get("time_warp_multiplier"))
	var best: int = 0
	var best_d: float = INF
	for i in WARP_VALUES.size():
		var d: float = absf(log(maxf(0.001, float(WARP_VALUES[i]))) - log(maxf(0.001, mult)))
		if d < best_d:
			best_d = d
			best = i
	return best

func _draw_rail(g: Dictionary) -> void:
	_box(rail_rect, T.A_HUD_RAIL, T.A_HUD_BORDER, 12)
	var x0: float = rail_rect.position.x + 12.0
	_txt("FLIGHT DATA", x0, rail_rect.position.y + 24.0, 12, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.08)
	var tiles: Array = _tile_rects()
	var vals: Array = _rail_values()
	for i in tiles.size():
		var r: Rect2 = tiles[i]
		var sel: bool = (i == 1 and _selected_marker in ["ap", "target"]) or (i == 2 and _selected_marker == "pe")
		_box(r, T.A_HUD_SURFACE, T.A_HUD_ORANGE if sel else T.A_HUD_BORDER, 8, 2 if sel else 1)
		_txt(str(vals[i][0]), r.position.x + 8.0, r.position.y + 14.0, 12, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
		_txt(str(vals[i][1]), r.position.x + 8.0, r.position.y + (29.0 if phone else 34.0), 15, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0)
	var rb: Dictionary = _rail_bottom_rects()
	var next_txt: String = _next_event_text()
	_txt(next_txt, x0, float(rb["next_y"]) + 16.0, 13, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, rail_rect.size.x - 24.0)
	var pr: Rect2 = rb["primary"]
	_box(pr, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 12, 0)
	_txt(_primary_label(), pr.position.x + pr.size.x * 0.5, pr.position.y + 28.0, 14, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.04)
	if _has_plan():
		var cr: Rect2 = rb["clear"]
		_box(cr, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
		_txt("CLEAR PLAN", cr.position.x + cr.size.x * 0.5, cr.position.y + 21.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.06)

func _rail_values() -> Array:
	var out: Array = []
	if session == null:
		return [["ALTITUDE", "--"], ["APOAPSIS", "--"], ["PERIAPSIS", "--"], ["NEXT EVENT", "--"], ["SPEED", "--"], ["PERIOD", "--"], ["INCLINATION", "--"], ["NODE DV", "--"]]
	var alt: float = float(session.altitude())
	var apo: float = float(session.apoapsis_alt())
	var peri: float = float(session.periapsis_alt())
	var el: Dictionary = session.elements()
	var period: float = float(el.get("period", 0.0)) if bool(el.get("valid", false)) else 0.0
	var inc: float = rad_to_deg(float(el.get("i", 0.0))) if bool(el.get("valid", false)) else 0.0
	var node_dv: String = "--"
	if session.node is Dictionary and bool(session.node.get("active", false)):
		node_dv = "%.1f m/s" % float(session.node.get("dv_total", 0.0))
	out = [
		["ALTITUDE", _fmt_km(alt)],
		["APOAPSIS", "Impact" if apo <= 0.0 else _fmt_km(apo)],
		["PERIAPSIS", "Impact" if peri <= 0.0 else _fmt_km(peri)],
		["NEXT EVENT", _next_event_short()],
		["SPEED", _fmt_speed(OrbitMathScript.speed(session.state))],
		["PERIOD", _fmt_duration(period)],
		["INCLINATION", "%.1f deg" % inc],
		["NODE DV", node_dv],
	]
	return out

func _next_event_obj() -> Dictionary:
	if session == null or not (session.events is Array):
		return {}
	var now: float = float(session.time)
	for ev in session.events:
		if ev is Dictionary and float(ev.get("time", -1.0)) >= now:
			return ev
	return {}

func _next_event_short() -> String:
	var ev: Dictionary = _next_event_obj()
	if ev.is_empty():
		return "Coast"
	var t: float = maxf(0.0, float(ev.get("time", 0.0)) - float(session.time))
	return "%s in %s" % [str(ev.get("type", "event")).replace("_", " ").to_upper(), _fmt_duration(t)]

func _next_event_text() -> String:
	var ev: Dictionary = _next_event_obj()
	if ev.is_empty():
		return "NEXT · COAST"
	return "NEXT · " + _next_event_short()

func _primary_label() -> String:
	if _has_plan():
		return "EXECUTE BURN"
	if session == null:
		return "PLAN MOON TRANSFER"
	var apo: float = float(session.apoapsis_alt())
	var peri: float = float(session.periapsis_alt())
	var target: float = float(session.target_altitude)
	if is_finite(apo) and apo < target * 0.98:
		return "RAISE APOAPSIS"
	if is_finite(apo) and is_finite(peri) and absf(apo - peri) > maxf(2000.0, target * 0.05):
		return "CIRCULARIZE"
	return "PLAN MOON TRANSFER"

func _draw_strip(g: Dictionary) -> void:
	# Legend left, scale right, 80% backing.
	var strip := strip_rect
	_box(strip, Color(0.03, 0.04, 0.06, 0.80), T.A_HUD_BORDER, 8)
	var x: float = strip.position.x + 10.0
	var cy: float = strip.position.y + strip.size.y * 0.5
	var items: Array = [["Orbit", T.A_HUD_CYAN], ["Target", T.A_HUD_ORANGE], ["Ship", T.A_HUD_TEXT]]
	if _advanced():
		items.append(["Planned", T.A_HUD_TEXT])
		items.append(["Transfer", T.A_HUD_GREEN])
	var px: int = 12 if phone else 13
	for it in items:
		var col: Color = it[1]
		draw_line(Vector2(x, cy), Vector2(x + 16.0, cy), col, 2.0, true)
		x += 20.0
		_txt(str(it[0]), x, cy + 4.0, px, T.A_HUD_TEXT, false, false, HORIZONTAL_ALIGNMENT_LEFT)
		x += T.a_hud_text_width(str(it[0]), px, false, false) + 12.0
	# Scale bar: 1-2-5 step, 48-88 px.
	var sb: Dictionary = _scale_bar()
	var bar_w: float = float(sb["px"])
	var sx1: float = strip.end.x - 10.0
	var sx0: float = sx1 - bar_w
	_txt(str(sb["label"]), sx1, strip.position.y + 15.0, px, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_RIGHT)
	var by: float = strip.position.y + strip.size.y - 10.0
	draw_line(Vector2(sx0, by), Vector2(sx1, by), T.A_HUD_TEXT, 2.0, true)
	draw_line(Vector2(sx0, by - 4.0), Vector2(sx0, by + 2.0), T.A_HUD_TEXT, 2.0, true)
	draw_line(Vector2(sx1, by - 4.0), Vector2(sx1, by + 2.0), T.A_HUD_TEXT, 2.0, true)

func _scale_bar() -> Dictionary:
	var m_per_px: float = 1.0 / maxf(_scale, 1e-12)
	var target_px: float = 68.0
	var raw_m: float = m_per_px * target_px
	var exp: float = floor(log(maxf(raw_m, 1e-6)) / log(10.0))
	var base: float = pow(10.0, exp)
	var nice: float = base
	for mult in [1.0, 2.0, 5.0, 10.0]:
		if base * mult >= raw_m * 0.72:
			nice = base * mult
			break
	var px: float = clampf(nice / m_per_px, 48.0, 88.0)
	var label: String = ""
	if nice >= 1000.0:
		label = "%s km" % _fmt_int(int(round(nice / 1000.0)))
	else:
		label = "%s m" % _fmt_int(int(round(nice)))
	return {"px": px, "label": label, "meters": nice}

func _fmt_int(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out

func _draw_handles(g: Dictionary) -> void:
	var craft: Vector2 = g.get("craft", Vector2.ZERO)
	if craft == Vector2.ZERO:
		return
	var handles: Array = [
		["prograde", craft + Vector2(46, 0), "P"],
		["retrograde", craft + Vector2(-46, 0), "R"],
		["normal", craft + Vector2(0, -46), "N"],
		["radial", craft + Vector2(0, 46), "D"],
	]
	for h in handles:
		var id: String = str(h[0])
		var c: Vector2 = h[1]
		var sel: bool = id == _selected_handle
		draw_circle(c, 10.0, T.A_HUD_SURFACE)
		draw_arc(c, 10.0, 0.0, TAU, 20, T.A_HUD_ORANGE if sel else T.A_HUD_TEXT2, 2.0, true)
		_txt(str(h[2]), c.x, c.y + 4.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_steppers() -> void:
	for s in _stepper_rects():
		var r: Rect2 = s["rect"]
		_box(r, T.A_HUD_SURFACE, T.A_HUD_BORDER, 8)
		_txt(str(s["label"]), r.position.x + r.size.x * 0.5, r.position.y + 27.0, 12, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- input

func _hit(pos: Vector2) -> Dictionary:
	for i in range(_controls.size() - 1, -1, -1):
		var c: Dictionary = _controls[i]
		if (c["rect"] as Rect2).has_point(pos):
			return c
	return {}

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit: Dictionary = _hit(mb.position)
				if not hit.is_empty():
					_activate(str(hit["id"]))
					accept_event()
					return
				if plot_rect.has_point(mb.position):
					_panning = true
					_pan_start = mb.position
					_pan_center = _center_world
					_pan_moved = 0.0
					accept_event()
			else:
				if _panning:
					_panning = false
					if _pan_moved < 8.0:
						_tap_plot(mb.position)
					accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and plot_rect.has_point(mb.position):
			_zoom_at(mb.position, 1.2)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and plot_rect.has_point(mb.position):
			_zoom_at(mb.position, 1.0 / 1.2)
			accept_event()
	elif event is InputEventMouseMotion and _panning:
		var mm := event as InputEventMouseMotion
		var d: Vector2 = mm.position - _pan_start
		_pan_moved = maxf(_pan_moved, d.length())
		_center_world = _pan_center - Vector2(d.x / maxf(_scale, 1e-12), -d.y / maxf(_scale, 1e-12))
		_geom_sig = ""
		queue_redraw()
		accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				var hit2: Dictionary = _hit(st.position)
				if not hit2.is_empty():
					_activate(str(hit2["id"]))
					_touches.erase(st.index)
					accept_event()
					return
				if plot_rect.has_point(st.position):
					_panning = true
					_pan_start = st.position
					_pan_center = _center_world
					_pan_moved = 0.0
			elif _touches.size() == 2:
				_panning = false
				_pinch_last = _touch_dist()
		else:
			_touches.erase(st.index)
			if _panning and _touches.is_empty():
				_panning = false
				if _pan_moved < 8.0:
					_tap_plot(st.position)
			_pinch_last = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			var d2: float = _touch_dist()
			if _pinch_last > 0.0 and d2 > 0.0:
				var mid: Vector2 = _touch_mid()
				_zoom_at(mid, d2 / _pinch_last)
			_pinch_last = d2
		elif _panning:
			var delta: Vector2 = sd.position - _pan_start
			_pan_moved = maxf(_pan_moved, delta.length())
			_center_world = _pan_center - Vector2(delta.x / maxf(_scale, 1e-12), -delta.y / maxf(_scale, 1e-12))
			_geom_sig = ""
			queue_redraw()

func _touch_dist() -> float:
	var pts: Array = _touches.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)

func _touch_mid() -> Vector2:
	var pts: Array = _touches.values()
	if pts.size() < 2:
		return Vector2.ZERO
	return ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5

func _zoom_at(pos: Vector2, factor: float) -> void:
	var before: Vector2 = _to_world(pos)
	_zoom = clampf(_zoom * factor, 0.25, 8.0)
	_geom_sig = ""
	_compute_view()
	var after: Vector2 = _to_world(pos)
	_center_world += before - after
	_geom_sig = ""
	queue_redraw()

func _tap_plot(pos: Vector2) -> void:
	var now: int = Time.get_ticks_msec()
	var g: Dictionary = _compute_geometry()
	# Double tap centres the ship.
	if now - _last_tap_ms < 300 and pos.distance_to(_last_tap_pos) < 24.0:
		_center_world = g.get("craft_world", Vector2.ZERO)
		_geom_sig = ""
		_last_tap_ms = -1000
		queue_redraw()
		return
	_last_tap_ms = now
	_last_tap_pos = pos
	# Tap markers with 44 px slop.
	var best: String = ""
	var best_d: float = 44.0
	for m in g.get("markers", []):
		var d: float = pos.distance_to(m["pos"])
		if d <= best_d:
			best_d = d
			best = str(m["id"])
	if best != "":
		_selected_marker = best
		if best == "craft":
			_center_world = g.get("craft_world", Vector2.ZERO)
			_geom_sig = ""
		elif best == "body":
			_center_world = Vector2.ZERO
			_geom_sig = ""
		queue_redraw()
		return
	_selected_marker = ""
	queue_redraw()

func _activate(id: String) -> void:
	if id == "back":
		if game_manager != null and game_manager.has_method("toggle_orbit_map"):
			game_manager.toggle_orbit_map()
		elif hud != null:
			hud.close_orbit_map()
		return
	if id == "help":
		if game_manager != null and game_manager.menu_controller != null and game_manager.menu_controller.has_method("show_help_article"):
			game_manager.menu_controller.show_help_article("controls_flight")
		return
	if id.begins_with("warp_"):
		var idx: int = int(id.substr(5))
		_set_warp(idx)
		return
	if id == "primary":
		_primary_action()
		return
	if id == "clear_plan":
		_clear_plan()
		return
	if id.begins_with("handle_"):
		_selected_handle = id.substr(7)
		_ensure_node()
		queue_redraw()
		return
	if id.begins_with("step_"):
		var dv: float = float(id.substr(5))
		_adjust_node(dv)
		return

func _set_warp(idx: int) -> void:
	var want: float = float(WARP_VALUES[clampi(idx, 0, WARP_VALUES.size() - 1)])
	if session != null:
		var got: float = float(session.set_warp(want))
		if game_manager != null:
			var steps: Array = preload("res://scripts/time_warp.gd").ANALYTIC_STEPS
			var wi: int = 0
			for i in steps.size():
				if float(steps[i]) <= got + 1e-6:
					wi = i
			game_manager._warp_index = wi
		_feedback_now("Warp %s" % _warp_text(got))
	elif game_manager != null and game_manager.has_method("set_time_warp_index"):
		game_manager.set_time_warp_index(idx)
		_feedback_now("Warp %s" % WARP_LABELS[clampi(idx, 0, 4)])
	queue_redraw()

func _warp_text(mult: float) -> String:
	if mult >= 1000.0:
		return "%dkx" % int(round(mult / 1000.0))
	return "%dx" % int(round(mult))

func _primary_action() -> void:
	if session == null:
		return
	if _has_plan():
		if bool(session.node.get("active", false)):
			if bool(session.execute_node()):
				if game_manager != null:
					var steps: Array = preload("res://scripts/time_warp.gd").ANALYTIC_STEPS
					game_manager._warp_index = steps.size() - 1
					Engine.time_scale = 1.0
					session.set_warp(float(steps[steps.size() - 1]))
				_feedback_now("Executing burn")
			else:
				_feedback_now("Burn cannot start now")
		else:
			_feedback_now("No burn node")
		queue_redraw()
		return
	var label: String = _primary_label()
	if label == "CIRCULARIZE":
		if game_manager != null and game_manager.has_method("request_circularize"):
			var ok: bool = bool(game_manager.request_circularize())
			_feedback_now("Circularize node planned" if ok else "Circularize needs a valid orbit")
	elif label == "PLAN MOON TRANSFER":
		if game_manager != null and game_manager.has_method("request_plan_transfer"):
			var ok2: bool = bool(game_manager.request_plan_transfer())
			_feedback_now("Transfer planned" if ok2 else "Plan transfer needs a stable orbit")
	else:
		# RAISE APOAPSIS: prograde 100 m/s node at the next apoapsis.
		var t_abs: float = float(session.next_apoapsis_time()) if session.has_method("next_apoapsis_time") else -1.0
		if t_abs < 0.0:
			_feedback_now("No apoapsis in this orbit")
		else:
			var n: Dictionary = session.plan_node_at_time(t_abs, 100.0, 0.0, 0.0, "custom")
			_feedback_now("Raise apoapsis node: %.1f m/s" % float(n.get("dv_total", 100.0)))
	_geom_sig = ""
	queue_redraw()

func _clear_plan() -> void:
	if session == null:
		return
	if session.has_method("cancel_execution"):
		session.cancel_execution()
	if session.has_method("cancel_node"):
		session.cancel_node()
	if session.has_method("cancel_transfer"):
		session.cancel_transfer()
	_feedback_now("Plan cleared")
	_geom_sig = ""
	queue_redraw()

func _ensure_node() -> void:
	if session == null:
		return
	if session.node is Dictionary and bool(session.node.get("active", false)):
		return
	var t_abs: float = float(session.next_apoapsis_time()) if session.has_method("next_apoapsis_time") else float(session.time) + 60.0
	if t_abs < 0.0:
		t_abs = float(session.time) + 60.0
	session.plan_node_at_time(t_abs, 0.0, 0.0, 0.0, "custom")
	_geom_sig = ""

func _adjust_node(delta: float) -> void:
	if session == null:
		return
	_ensure_node()
	var n: Dictionary = session.node if session.node is Dictionary else {}
	if n.is_empty():
		return
	var dvp: float = float(n.get("dv_prograde", 0.0))
	var dvn: float = float(n.get("dv_normal", 0.0))
	var dvr: float = float(n.get("dv_radial", 0.0))
	match _selected_handle:
		"prograde":
			dvp += delta
		"retrograde":
			dvp -= delta
		"normal":
			dvn += delta
		"radial":
			dvr += delta
	var t_abs: float = float(n.get("time", float(session.time) + 60.0))
	session.plan_node_at_time(t_abs, dvp, dvn, dvr, "custom")
	_geom_sig = ""
	_feedback_now("Node %.1f m/s" % float(session.node.get("dv_total", 0.0)))
	queue_redraw()

func _feedback_now(msg: String) -> void:
	_feedback = msg
	_feedback_until = Time.get_ticks_msec() / 1000.0 + 2.2
	queue_redraw()

# ---------------------------------------------------------------- test / cost hooks

func sample_cost_ms(iterations: int = 40) -> float:
	var n: int = maxi(1, iterations)
	var t0: int = Time.get_ticks_usec()
	for i in n:
		_geom_sig = ""
		_compute_geometry(true)
		_tags()
	var dt: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)
	last_frame_cost_ms = dt
	return dt

func _render_geometry(force: bool = false) -> Dictionary:
	return _compute_geometry(force)

func map_rect() -> Rect2:
	return plot_rect

func controls_for_test() -> Array:
	_build_controls()
	return _controls

func tags_for_test() -> Array:
	return _tags()

func text_items_for_test() -> Array:
	return _text_items
