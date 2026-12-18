extends Control
## Round 5 orbital map: a 2D canvas layer (not the 3D viewport) drawn with
## Control draw calls. Shows the primary body, SOI circle + radius, the live
## orbit, Apo/Peri, the target body, the active node and its dashed predicted
## orbit, predicted events, time/warp and the transfer plan. Simple shows the
## essentials; Pro adds elements, radii, delta-v, burn time, time to node,
## phase angle, event times and inclination. Drawn in the orbital XY plane; the
## physics remains 3D (no 3D map tilt).
##
## Cost: geometry is cached per orbital-element signature and the whole frame is
## produced by _render_geometry(); sample_cost_ms() measures the CPU cost.

const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const Round14FlightUIScript = preload("res://scripts/round14_flight_ui.gd")
const UiDepthScript = preload("res://scripts/ui_depth.gd")

const MARGIN := 12.0
const BTN := 88.0
const GAP := 4.0

const COL_BG := Color("0A0908")
const COL_PANEL := Color(0.0706, 0.0667, 0.0627, 0.92)
const COL_BORDER := Color("3D3832")
const COL_TEXT := Color("F4EEE4")
const COL_DIM := Color("C4B9A8")
const COL_ORBIT := Color("8FC7E8")
const COL_PREDICT := Color("FFB454")
const COL_NODE := Color("FFC857")
const COL_EVENT := Color("FF7A45")
const COL_PRIMARY := Color("2A2623")
const COL_TARGET := Color("C4B9A8")
const COL_SOI := Color("FFB454")
const COL_VESSEL := Color("74E0A8")
const COL_GRID := Color(0.239, 0.220, 0.196, 0.55)

var game_manager = null
var hud = null
var session = null

# View state: 0 = vessel, 1 = primary, 2 = target.
var center_mode: int = 0
var manual_view: bool = false
var zoom_scale: float = 0.0
var view_center_world: Vector2 = Vector2.ZERO

var _buttons: Dictionary = {}
var _built: bool = false
var _panning: bool = false
var _pan_moved: float = 0.0
var _pan_last: Vector2 = Vector2.ZERO
var _touches: Dictionary = {}
var _pinch_last: float = 0.0
var _apsis_choice: int = 0
var _feedback: String = ""
var _feedback_until: float = 0.0
var _orbit_cache_key: String = ""
var _orbit_cache_pts: Array = []
var _pred_cache_key: String = ""
var _pred_cache_pts: Array = []
var _render_cache_sig: Array = []
var _render_cache: Dictionary = {}
var _current_scale: float = 1.0
var _current_center: Vector2 = Vector2.ZERO
var last_frame_cost_ms: float = 0.0
var r14_map = null

func setup(gm, hud_ref) -> void:
	game_manager = gm
	hud = hud_ref
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	if not _built:
		_build_buttons()
	if r14_map == null or not is_instance_valid(r14_map):
		r14_map = Round14FlightUIScript.create_map_overlay(self)
		add_child(r14_map)
		r14_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		r14_map.apply_layout(size if size.x > 100.0 else Vector2(1280, 720), map_rect(), size.x <= 900.0)
	set_process(true)

func _build_buttons() -> void:
	_built = true
	_add_btn("Back", "BACK", _on_back)
	_add_btn("Centre", "CENTRE", _on_centre)
	_add_btn("Tier", "PRO", _on_tier)
	_add_btn("ZoomIn", "+", func() -> void: _zoom_by(1.4))
	_add_btn("ZoomOut", "−", func() -> void: _zoom_by(1.0 / 1.4))
	_add_btn("Apsis", "APSIS", _on_apsis)
	_add_btn("Target", "TGT\nMOON", _on_target)
	_add_btn("Minus100", "−100", func() -> void: _edit_node(-100.0))
	_add_btn("Minus10", "−10", func() -> void: _edit_node(-10.0))
	_add_btn("Minus1", "−1", func() -> void: _edit_node(-1.0))
	_add_btn("Plus1", "+1", func() -> void: _edit_node(1.0))
	_add_btn("Plus10", "+10", func() -> void: _edit_node(10.0))
	_add_btn("Plus100", "+100", func() -> void: _edit_node(100.0))
	_add_btn("Cancel", "CANCEL", _on_cancel)
	_add_btn("WarpDown", "WARP−", func() -> void: _warp_step(-1))
	_add_btn("WarpUp", "WARP+", func() -> void: _warp_step(1))
	_add_btn("Stop", "STOP", _on_stop)
	_add_btn("WarpNode", "WARP\nNODE", _on_execute)
	_add_btn("Plan", "PLAN\nTRANSFER", _on_plan)
	_add_btn("Circ", "CIRCULARIZE", _on_circularize)
	_add_btn("Deorbit", "DEORBIT", _on_deorbit)
	_add_btn("Execute", "EXECUTE\nBURN", _on_execute)
	_layout()
	_sync_button_labels()

func _add_btn(id: String, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.name = "MapBtn" + id
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(BTN, BTN)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.clip_text = true
	InterfaceStyle.apply_secondary(b)
	b.add_theme_font_override("font", InterfaceStyle.body_font(600))
	b.add_theme_font_size_override("font_size", 11)
	b.pressed.connect(cb)
	add_child(b)
	_buttons[id] = b

## Layout: two 88px side buttons per side at the top, then two 9-button rows
## (each cell >= 88x88) at the bottom, all inside a 12px safe margin. The canvas
## sits between them. Controls stay >= 88x88 and never overlap at 844x390 and
## 1280x720.
func _layout() -> void:
	if not _built:
		return
	var sz := size
	if sz.x < 100.0 or sz.y < 100.0:
		sz = Vector2(1280.0, 720.0)
	var left_col: Array = ["Back", "Centre"]
	var right_col: Array = ["ZoomIn", "ZoomOut"]
	for i in left_col.size():
		_place(str(left_col[i]), Rect2(MARGIN, MARGIN + i * (BTN + GAP), BTN, BTN))
	for i in right_col.size():
		_place(str(right_col[i]), Rect2(sz.x - MARGIN - BTN, MARGIN + i * (BTN + GAP), BTN, BTN))
	var row1_y := sz.y - MARGIN - BTN
	var row2_y := row1_y - GAP - BTN
	var row1: Array = ["WarpDown", "WarpUp", "Stop", "WarpNode", "Plan", "Circ", "Deorbit", "Execute", "Tier"]
	var row2: Array = ["Target", "Minus100", "Minus10", "Minus1", "Plus1", "Plus10", "Plus100", "Cancel", "Apsis"]
	for row in [row1, row2]:
		var w: float = maxf(BTN, minf(96.0, floorf((sz.x - 2.0 * MARGIN - 8.0 * GAP) / 9.0)))
		var total: float = 9.0 * w + 8.0 * GAP
		var start_x: float = maxf(MARGIN, (sz.x - total) * 0.5)
		var y: float = row1_y if row == row1 else row2_y
		for k in row.size():
			_place(str(row[k]), Rect2(start_x + k * (w + GAP), y, w, BTN))
	if r14_map != null and is_instance_valid(r14_map):
		r14_map.apply_layout(sz, map_rect(), sz.x <= 900.0)
		r14_map.refresh_flags()

func _place(id: String, rect: Rect2) -> void:
	var b := _buttons.get(id) as Control
	if b == null:
		return
	b.position = rect.position
	b.size = rect.size
	b.custom_minimum_size = Vector2(BTN, BTN)

## Rect of the map canvas between the button columns and bottom rows.
func map_rect() -> Rect2:
	var sz := size
	if sz.x < 100.0 or sz.y < 100.0:
		sz = Vector2(1280.0, 720.0)
	var row2_y: float = sz.y - MARGIN - BTN - GAP - BTN
	var w: float = maxf(120.0, sz.x - 2.0 * (MARGIN + BTN + GAP))
	var h: float = maxf(80.0, row2_y - GAP - MARGIN)
	return Rect2(MARGIN + BTN + GAP, MARGIN, w, h)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()

func _sync_button_labels() -> void:
	if not _built:
		return
	# Round 14d: the UI detail button says SIMPLE / ADVANCED.
	var tier := "ADVANCED" if UiDepthScript.is_advanced() else "SIMPLE"
	_set_btn("Tier", tier)
	if game_manager != null and is_instance_valid(game_manager):
		_set_btn("Target", "TGT\n%s" % _short_target(game_manager.transfer_target_label()))
	_set_btn("WarpNode", "WARP\nNODE")
	_set_btn("Execute", "EXECUTE\nBURN")

func _short_target(label: String) -> String:
	if label.contains("200"):
		return "200 km"
	if label.contains("500"):
		return "500 km"
	if label.contains("1000"):
		return "1000 km"
	return "MOON"

func _set_btn(id: String, text: String) -> void:
	var b := _buttons.get(id) as Button
	if b != null:
		b.text = text

func _feedback_now(msg: String) -> void:
	_feedback = msg
	_feedback_until = Time.get_ticks_msec() / 1000.0 + 3.0
	if hud != null and is_instance_valid(hud) and hud.has_method("show_notification"):
		hud.show_notification(msg, 2.2)

func _refresh_view() -> void:
	if hud != null:
		session = hud.get("orbit_session")
	if session == null and game_manager != null and is_instance_valid(game_manager):
		session = game_manager.get_orbit_session()
	if session == null and hud != null and is_instance_valid(hud) and hud.has_method("get_map_session"):
		session = hud.get_map_session()

func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_view()
	if _feed_expired():
		_feedback = ""
	var sig := _signature()
	if sig != _render_cache_sig:
		_render_cache_sig = sig
		queue_redraw()

func _feed_expired() -> bool:
	return _feedback != "" and Time.get_ticks_msec() / 1000.0 > _feedback_until

# ------------------------------------------------------------------ helpers

func _fmt_duration(s: float) -> String:
	if s < 0.0 or not is_finite(s):
		return "n/a"
	# Round 14d human time: 12s, 4m 12s, 1h 42m, 38 d.
	return UiDepthScript.human_time(s)

func _fmt_abs(t: float) -> String:
	if t < 0.0:
		return "n/a"
	if t < 3600.0:
		return "T+%02d:%04.1f" % [int(t / 60.0), fmod(t, 60.0)]
	if t < 86400.0:
		return "T+%02d:%02d:%02d" % [int(t / 3600.0), int(fmod(t, 3600.0) / 60.0), int(fmod(t, 60.0))]
	return "T+%.2f d" % (t / 86400.0)

func _fmt_km(m: float) -> String:
	if not is_finite(m):
		return "∞"
	return "%.1f km" % (m / 1000.0)

func _moon_soi_radius() -> float:
	var earth := PlanetCatalogScript.get_planet("earth")
	var moon := PlanetCatalogScript.get_planet("moon")
	return OrbitMathScript.soi_radius(float(moon.get("mu", 4.890065e12)), float(earth.get("mu", 3.980484e14)), float(moon.get("orbit_radius_m", 384400000.0)))

func _moon_pos_at(t: float) -> Vector2:
	if session == null:
		return Vector2.ZERO
	if str(session.frame) == "moon":
		return Vector2.ZERO
	var tgt: Dictionary = session.target
	var mu_p := float(session.primary.get("mu", 3.980484e14))
	var orb_r := float(tgt.get("orbit_radius_m", 0.0))
	var orb_t := float(tgt.get("orbit_period_s", 0.0))
	if orb_r <= 0.0 or orb_t <= 0.0:
		return Vector2.ZERO
	var bs: Dictionary = OrbitMathScript.circular_body_state(mu_p, orb_r, orb_t, t)
	return Vector2(float(bs.x), float(bs.y))

func _window_seconds() -> float:
	if session == null or str(session.frame) != "earth":
		return -1.0
	if str(session.phase) != "STABLE_ORBIT":
		return -1.0
	var tr: Dictionary = session.transfer
	if bool(tr.get("active", false)) and not bool(tr.get("departed", false)):
		return float(tr.get("wait_time", -1.0))
	var el: Dictionary = session.elements()
	if not bool(el.get("valid", false)):
		return -1.0
	var mu := float(session.mu())
	var r1 := float(el.a) if not bool(el.get("circular", false)) else OrbitMathScript.radius(session.state)
	var phase_now := OrbitMathScript.phase_angle_xy(session.state)
	var choice: int = int(game_manager.orbit_transfer_choice) if game_manager != null else 0
	if choice == 0:
		var tgt: Dictionary = session.target
		var r2 := float(tgt.get("orbit_radius_m", 0.0))
		var t_moon := float(tgt.get("orbit_period_s", 0.0))
		if r2 <= r1 or t_moon <= 0.0:
			return -1.0
		var h: Dictionary = OrbitMathScript.hohmann(mu, r1, r2)
		var n1 := sqrt(mu / (r1 * r1 * r1))
		var nm := OrbitMathScript.TWO_PI / t_moon
		var denom := n1 - nm
		if absf(denom) < 1e-15:
			return -1.0
		var syn := OrbitMathScript.TWO_PI / denom
		var wait := fposmod((nm * float(h.transfer_time) - PI - phase_now) / denom, syn)
		if wait <= 1e-6:
			wait += syn
		if wait > 10.0 * t_moon:
			return -1.0
		return wait
	var alt := 200000.0
	if choice == 2:
		alt = 500000.0
	elif choice == 3:
		alt = 1000000.0
	var r2b := float(session.body_radius()) + alt
	var h2: Dictionary = OrbitMathScript.hohmann(mu, r1, r2b)
	var p2: float = OrbitMathScript.period_for_a(mu, r2b)
	return float(OrbitMathScript.next_window(phase_now, float(h2.phase_angle_rad), p2, 10.0))

func _transfer_info() -> Dictionary:
	if session == null:
		return {}
	var tr: Dictionary = session.transfer
	if bool(tr.get("active", false)):
		return tr
	var el: Dictionary = session.elements()
	if not bool(el.get("valid", false)) or str(session.frame) != "earth":
		return {}
	var mu := float(session.mu())
	var r1 := float(el.a) if not bool(el.get("circular", false)) else OrbitMathScript.radius(session.state)
	var choice: int = int(game_manager.orbit_transfer_choice) if game_manager != null else 0
	if choice == 0:
		var tgt: Dictionary = session.target
		var r2 := float(tgt.get("orbit_radius_m", 0.0))
		if r2 <= r1:
			return {}
		var h: Dictionary = OrbitMathScript.hohmann(mu, r1, r2)
		var wait := _window_seconds()
		return {"active": false, "target_type": "body", "target_id": "moon", "dv1": h.dv1, "dv2": 0.0, "transfer_time": h.transfer_time, "phase_angle_deg": h.phase_angle_deg, "wait_time": wait, "approximate": not bool(el.get("circular", false))}
	var alt := 200000.0
	if choice == 2:
		alt = 500000.0
	elif choice == 3:
		alt = 1000000.0
	var r2b := float(session.body_radius()) + alt
	var h2: Dictionary = OrbitMathScript.hohmann(mu, r1, r2b)
	return {"active": false, "target_type": "altitude", "dv1": h2.dv1, "dv2": h2.dv2, "transfer_time": h2.transfer_time, "phase_angle_deg": h2.phase_angle_deg, "wait_time": _window_seconds(), "approximate": not bool(el.get("circular", false)), "altitude_km": alt / 1000.0}

# ------------------------------------------------------------------ orbit shape

func _ellipse_world(el: Dictionary, mu: float) -> Array:
	var pts: Array = []
	if not bool(el.get("valid", false)):
		return pts
	var e := float(el.e)
	var a := float(el.a)
	if a <= 0.0:
		return pts
	var p := float(el.p) if float(el.p) > 0.0 else a * (1.0 - e * e)
	var raan := float(el.raan)
	var argp := float(el.argp)
	var inc := clampf(float(el.i), 0.0, PI)
	var n_pts := 120
	if e < 1.0:
		for k in n_pts + 1:
			var nu := OrbitMathScript.TWO_PI * float(k) / float(n_pts)
			pts.append(_orbit_xy(p, e, raan, argp, inc, nu))
	else:
		var nu_max := acos(-1.0 / e) - 0.02
		for k in n_pts + 1:
			var nu2 := -nu_max + 2.0 * nu_max * float(k) / float(n_pts)
			pts.append(_orbit_xy(p, e, raan, argp, inc, nu2))
	return pts

func _orbit_xy(p: float, e: float, raan: float, argp: float, inc: float, nu: float) -> Vector2:
	var r := p / maxf(1e-9, 1.0 + e * cos(nu))
	var u := argp + nu
	var cu := cos(u)
	var su := sin(u)
	var cr := cos(raan)
	var sr := sin(raan)
	var ci := cos(inc)
	var x := r * (cr * cu - sr * su * ci)
	var y := r * (sr * cu + cr * su * ci)
	return Vector2(x, y)

func _cached_orbit(el: Dictionary, mu: float, frame_name: String) -> Array:
	var key := "%s|%d|%d|%d|%d|%d" % [frame_name, int(round(float(el.a))), int(round(float(el.e) * 1e6)), int(round(float(el.argp) * 1e4)), int(round(float(el.raan) * 1e4)), int(round(float(el.i) * 1e4))]
	if key != _orbit_cache_key:
		_orbit_cache_key = key
		_orbit_cache_pts = _ellipse_world(el, mu)
	return _orbit_cache_pts

func _cached_predicted(el: Dictionary, mu: float, frame_name: String) -> Array:
	var key := frame_name + "|" + str(el)
	if key != _pred_cache_key:
		_pred_cache_key = key
		_pred_cache_pts = _ellipse_world(el, mu)
	return _pred_cache_pts

# ------------------------------------------------------------------ view + geometry

func _fit_radius() -> float:
	if session == null:
		return 1.0
	var el: Dictionary = session.elements()
	var r_body := float(session.body_radius())
	var frame_now := str(session.frame)
	match center_mode:
		2:
			if frame_now == "earth":
				return _moon_soi_radius() * 1.75
			return r_body * 4.0
		1:
			if frame_now == "earth" and session.target_id != "":
				return float(session.target.get("orbit_radius_m", 384400000.0)) * 1.12
			if frame_now == "moon":
				return _moon_soi_radius() * 1.15
			return r_body * 2.2
		_:
			var r_max := r_body * 1.35
			if bool(el.get("valid", false)):
				if bool(el.get("hyperbolic", false)):
					r_max = maxf(r_max, float(el.periapsis) * 2.0)
				else:
					r_max = maxf(r_max, float(el.apoapsis) * 1.15)
			if frame_now == "earth":
				r_max = minf(r_max, 500000000.0)
			else:
				r_max = minf(r_max, 120000000.0)
			return maxf(r_max, r_body * 1.2)

func _compute_view() -> void:
	if session == null:
		_current_scale = 1.0
		_current_center = Vector2.ZERO
		return
	var mr := map_rect()
	var auto_center := Vector2(float(session.state.x), float(session.state.y))
	if center_mode == 1:
		auto_center = Vector2.ZERO
	elif center_mode == 2:
		auto_center = _moon_pos_at(float(session.time)) if str(session.frame) == "earth" else Vector2.ZERO
	if not manual_view:
		view_center_world = auto_center
		zoom_scale = minf(mr.size.x, mr.size.y) * 0.43 / maxf(_fit_radius(), 1.0)
	if zoom_scale <= 0.0:
		zoom_scale = minf(mr.size.x, mr.size.y) * 0.43 / maxf(_fit_radius(), 1.0)
	_current_scale = zoom_scale
	_current_center = view_center_world

func _to_screen(world: Vector2) -> Vector2:
	var mr := map_rect()
	var c := mr.position + mr.size * 0.5
	return Vector2(c.x + (world.x - _current_center.x) * _current_scale, c.y - (world.y - _current_center.y) * _current_scale)

func _to_world(screen: Vector2) -> Vector2:
	var mr := map_rect()
	var c := mr.position + mr.size * 0.5
	return Vector2(_current_center.x + (screen.x - c.x) / maxf(_current_scale, 1e-12), _current_center.y - (screen.y - c.y) / maxf(_current_scale, 1e-12))

func _signature() -> Array:
	if session == null:
		return [0, size, center_mode, manual_view, zoom_scale, view_center_world]
	var st: Dictionary = session.state
	var hud_mode := UiDepthScript.mode_name()
	var tr: Dictionary = session.transfer
	var node_ref: Dictionary = session.node if session.node.get("active", false) else {}
	return [
		1, size, center_mode, manual_view, zoom_scale, view_center_world, hud_mode,
		snappedf(float(st.x), 10.0), snappedf(float(st.y), 10.0), snappedf(float(st.z), 10.0),
		snappedf(float(st.vx), 0.5), snappedf(float(st.vy), 0.5), snappedf(float(st.vz), 0.5),
		snappedf(float(session.time), 0.2), str(session.phase), str(session.frame), str(session.ship_final),
		session.events.size(), _event_sig(), node_ref.get("time", -1.0), node_ref.get("dv_total", -1.0),
		tr.get("active", false), tr.get("departure_time", -1.0), tr.get("soi_entry_time", -1.0),
		session.warp_multiplier, session.ship_prop, _feedback, game_manager.orbit_transfer_choice if game_manager != null else 0,
	]

func _event_sig() -> String:
	var out := ""
	for ev in session.events:
		out += str(ev.get("type", "")) + ":" + str(snappedf(float(ev.get("time", 0.0)), 0.5)) + ";"
	return out

## Pure geometry pass: returns primitives for _draw. Also used by sample_cost_ms().
func _render_geometry(force: bool = false) -> Dictionary:
	var mr := map_rect()
	var g := {
		"map_rect": mr,
		"circles": [],
		"arcs": [],
		"lines": [],
		"polylines": [],
		"dashed": [],
		"strings": [],
	}
	_refresh_view()
	if session == null:
		g.strings.append([mr.position + Vector2(12, 24), "ORBIT MAP — no orbital session", COL_DIM, 14])
		return g
	_compute_view()
	var scale := _current_scale
	var frame_now := str(session.frame)
	var mu := float(session.mu())
	var r_body := float(session.body_radius())
	var st: Dictionary = session.state
	var el: Dictionary = session.elements()
	var is_pro := UiDepthScript.is_advanced()
	var hud_mode := UiDepthScript.mode_name()
	# Grid ticks (light CPU, gives scale context).
	var cols := 6
	for i in range(1, cols):
		var gx := mr.position.x + mr.size.x * float(i) / float(cols)
		g.lines.append([Vector2(gx, mr.position.y + 4), Vector2(gx, mr.end.y - 4), COL_GRID, 1.0])

	# Primary body.
	var p_screen := _to_screen(Vector2.ZERO)
	var p_px := maxf(2.5, r_body * scale)
	g.circles.append([p_screen, p_px, COL_PRIMARY, true])
	g.arcs.append([p_screen, p_px, Color("8FC7E8"), 1.5])
	g.strings.append([p_screen + Vector2(6, -6), str(session.primary.get("name", "Earth")).to_upper(), COL_TEXT, 13])

	# Earth frame: Moon orbit, target body, Moon SOI circle + radius.
	if frame_now == "earth" and session.target_id != "":
		var tgt: Dictionary = session.target
		var orb_r := float(tgt.get("orbit_radius_m", 0.0))
		var orb_px := orb_r * scale
		if orb_px > p_px + 2.0 and orb_px < 5000.0:
			g.arcs.append([p_screen, orb_px, Color(0.596, 0.557, 0.502, 0.55), 1.0, true])
		var moon_screen := _to_screen(_moon_pos_at(float(session.time)))
		var roi := _moon_soi_radius()
		var soi_px := roi * scale
		var moon_r_px := maxf(2.5, float(tgt.get("radius", 1737400.0)) * scale)
		g.circles.append([moon_screen, moon_r_px, COL_TARGET, true])
		g.arcs.append([moon_screen, moon_r_px, COL_TEXT, 1.2])
		g.strings.append([moon_screen + Vector2(6, -6), "MOON", COL_TARGET, 13])
		if soi_px >= 2.0:
			g.arcs.append([moon_screen, soi_px, COL_SOI, 1.2, true])
		if soi_px >= 12.0 or center_mode == 2:
			var label_pos := moon_screen + Vector2(0, -soi_px - 5.0)
			g.strings.append([label_pos, "MOON SOI %s" % _fmt_km(roi), COL_SOI, 12])
	elif frame_now == "moon":
		# Moon-frame: primary Moon with its SOI circle and radius.
		var roi_m := _moon_soi_radius()
		var soi_px_m := roi_m * scale
		if soi_px_m >= 2.0:
			g.arcs.append([p_screen, soi_px_m, COL_SOI, 1.2, true])
			if soi_px_m >= 12.0 or center_mode == 1:
				g.strings.append([p_screen + Vector2(0, -soi_px_m - 5.0), "MOON SOI %s" % _fmt_km(roi_m), COL_SOI, 12])

	# Live orbit polyline.
	if bool(el.get("valid", false)):
		var orb_world: Array = _cached_orbit(el, mu, frame_now)
		var pts: PackedVector2Array = PackedVector2Array()
		for wp in orb_world:
			pts.append(_to_screen(wp))
		if pts.size() >= 2:
			g.polylines.append([pts, COL_ORBIT, 2.0])
		# Apoapsis / periapsis markers.
		var p_val := float(el.get("p", 0.0))
		if p_val > 0.0:
			var argp := float(el.argp)
			var raan := float(el.raan)
			var inc := float(el.i)
			var e := float(el.e)
			var peri_wp := _orbit_xy(p_val, e, raan, argp, inc, 0.0)
			var peri_s := _to_screen(peri_wp)
			g.circles.append([peri_s, 4.0, COL_ORBIT, true])
			g.strings.append([peri_s + Vector2(6, 14), "Pe %s" % _fmt_km(float(el.periapsis) - r_body), COL_ORBIT, 12])
			if not bool(el.get("hyperbolic", false)):
				var apo_wp := _orbit_xy(p_val, e, raan, argp, inc, PI)
				var apo_s := _to_screen(apo_wp)
				g.circles.append([apo_s, 4.0, COL_ORBIT, true])
				g.strings.append([apo_s + Vector2(6, -8), "Ap %s" % _fmt_km(float(el.apoapsis) - r_body), COL_ORBIT, 12])

	# Predicted events: atmosphere entry, impact, SOI entry.
	var next_event_txt := "none"
	for ev in session.events:
		var etype := str(ev.get("type", ""))
		if not (etype in ["atmosphere_entry", "impact", "soi_entry"]):
			continue
		var et := float(ev.get("time", 0.0))
		if et < float(session.time):
			continue
		var pos_w := Vector2.ZERO
		if etype == "soi_entry":
			pos_w = _moon_pos_at(et)
		else:
			var ev_state: Dictionary = OrbitMathScript.propagate(st, mu, et - float(session.time))
			pos_w = Vector2(float(ev_state.x), float(ev_state.y))
		var es := _to_screen(pos_w)
		var label := "atmosphere entry" if etype == "atmosphere_entry" else ("impact" if etype == "impact" else "SOI entry")
		g.arcs.append([es, 6.0, COL_EVENT, 1.6])
		g.lines.append([es + Vector2(-9, 0), es + Vector2(9, 0), COL_EVENT, 1.4])
		g.lines.append([es + Vector2(0, -9), es + Vector2(0, 9), COL_EVENT, 1.4])
		if center_mode == 2 and etype == "soi_entry":
			# Label is also drawn on the SOI crossing point when zoomed at target.
			g.strings.append([es + Vector2(8, -8), "%s %s" % [label.to_upper(), _fmt_duration(et - float(session.time))], COL_EVENT, 12])
		if next_event_txt == "none":
			next_event_txt = "%s in %s" % [label, _fmt_duration(et - float(session.time))]

	# Transfer patched-conic path / SOI markers.
	var tr: Dictionary = session.transfer
	if bool(tr.get("active", false)):
		if tr.has("predicted_post_burn") and not (session.node.get("active", false)):
			var tr_el: Dictionary = OrbitMathScript.elements_from_state(tr.predicted_post_burn, mu)
			var tr_pts: Array = _ellipse_world(tr_el, mu)
			var tpts: PackedVector2Array = PackedVector2Array()
			for wp in tr_pts:
				tpts.append(_to_screen(wp))
			if tpts.size() >= 2:
				g.dashed.append([tpts, COL_PREDICT, 1.6])
		for pev in tr.get("patched_events", []):
			if str(pev.get("type", "")) == "soi_entry":
				var pet := float(pev.get("time", 0.0))
				var ppos := _to_screen(_moon_pos_at(pet))
				g.arcs.append([ppos, 12.0, COL_PREDICT, 2.0])
				g.strings.append([ppos + Vector2(14, -8), "SOI marker %s" % _fmt_abs(pet), COL_PREDICT, 12])

	# Active node + dashed predicted conic.
	var active_node: Dictionary = {}
	if session.node.get("active", false):
		active_node = session.node
	elif session.burn.get("active", false) and session.burn.has("node"):
		active_node = session.burn.node
	if not active_node.is_empty():
		var nt := float(active_node.get("time", session.time))
		var pred_state: Dictionary = active_node.get("predicted_state", {})
		var node_w := Vector2.ZERO
		if nt >= float(session.time) and pred_state.is_empty():
			var stn: Dictionary = OrbitMathScript.propagate(st, mu, nt - float(session.time))
			node_w = Vector2(float(stn.x), float(stn.y))
		elif not pred_state.is_empty():
			node_w = Vector2(float(pred_state.x), float(pred_state.y))
		var ns := _to_screen(node_w)
		g.arcs.append([ns, 7.0, COL_NODE, 2.0])
		g.lines.append([ns + Vector2(-7, -7), ns + Vector2(7, 7), COL_NODE, 2.0])
		g.lines.append([ns + Vector2(-7, 7), ns + Vector2(7, -7), COL_NODE, 2.0])
		g.strings.append([ns + Vector2(10, -8), "NODE %.1f m/s" % float(active_node.get("dv_total", 0.0)), COL_NODE, 12])
		if not pred_state.is_empty():
			var pred_el: Dictionary = OrbitMathScript.elements_from_state(pred_state, mu)
			var pred_pts: Array = _cached_predicted(pred_el, mu, frame_now)
			var pp := PackedVector2Array()
			for wp in pred_pts:
				pp.append(_to_screen(wp))
			if pp.size() >= 2:
				g.dashed.append([pp, COL_PREDICT, 1.6])

	# Vessel marker + velocity tick.
	var vs := _to_screen(Vector2(float(st.x), float(st.y)))
	g.circles.append([vs, 4.5, COL_VESSEL, true])
	var vel := Vector2(float(st.vx), float(st.vy))
	if vel.length() > 1e-3:
		g.lines.append([vs, vs + vel.normalized() * 16.0, COL_VESSEL, 2.0])
	g.strings.append([vs + Vector2(7, 10), "SHIP", COL_VESSEL, 12])

	# Info panel text.
	var lines: Array = []
	var phase_txt := str(session.phase).replace("_", " ")
	var time_s := float(session.time)
	var warp_txt := "%.0f×" % float(session.warp_multiplier)
	lines.append("ORBIT MAP · %s · %s · WARP %s · %s" % [frame_now.to_upper(), phase_txt, warp_txt, ("ADVANCED" if is_pro else "SIMPLE")])
	if bool(el.get("valid", false)):
		var stable_txt := "STABLE" if str(session.phase) == "STABLE_ORBIT" else ("HYPERBOLIC" if bool(el.get("hyperbolic", false)) else "orbit")
		lines.append("Orbit %s · %s %s · %s %s" % [stable_txt, UiDepthScript.label("high_point"), _fmt_km(float(el.apoapsis) - r_body) if not bool(el.get("hyperbolic", false)) else "∞", UiDepthScript.label("low_point"), _fmt_km(float(el.periapsis) - r_body)])
	else:
		lines.append("Orbit: no valid conic")
	lines.append("Next event: %s" % next_event_txt)
	var node_line := "Node: none (tap orbit or APSIS to place)"
	var n_show: Dictionary = {}
	if session.node.get("active", false):
		n_show = session.node
	elif session.burn.get("active", false) and session.burn.has("node"):
		n_show = session.burn.node
	if not n_show.is_empty():
		var n_time := float(n_show.get("time", 0.0))
		if is_pro:
			node_line = "%s %.1f m/s · %s %s · burn %.1fs" % [UiDepthScript.label("speed_change_needed"), float(n_show.get("dv_total", 0.0)), UiDepthScript.label("time_to_node"), _fmt_duration(maxf(0.0, n_time - time_s)), float(n_show.get("duration", 0.0))]
		else:
			node_line = "Node: %s %.1f m/s · in %s" % [UiDepthScript.label("speed_change_needed"), float(n_show.get("dv_total", 0.0)), _fmt_duration(maxf(0.0, n_time - time_s))]
	lines.append(node_line)
	if not is_pro:
		lines.append("%s: %s" % [UiDepthScript.label("speed_change_left"), UiDepthScript.definition("speed_change_left")])
	var ti: Dictionary = _transfer_info()
	if not ti.is_empty():
		var target_name := "Moon" if str(ti.get("target_type", "")) == "body" else ("%.0f km orbit" % float(ti.get("altitude_km", 0.0)))
		var approx := " (approximate)" if bool(ti.get("approximate", false)) else ""
		var wait_s := float(ti.get("wait_time", -1.0))
		if bool(ti.get("active", false)) and bool(ti.get("departed", false)):
			lines.append("TRANSFER → %s: %s %.1f m/s · %.2f d%s" % [target_name, UiDepthScript.label("speed_change_needed"), float(ti.get("dv1", 0.0)), float(ti.get("transfer_time", 0.0)) / 86400.0, approx])
		else:
			lines.append("TRANSFER → %s%s: %s %.1f m/s · %.2f d · %s" % [target_name, approx, UiDepthScript.label("speed_change_needed"), float(ti.get("dv1", 0.0)), float(ti.get("transfer_time", 0.0)) / 86400.0, UiDepthScript.phase_lead_text(target_name, float(ti.get("phase_angle_deg", 0.0)))])
			lines.append("%s %s — tap TRANSFER" % [UiDepthScript.label("next_launch_window"), _fmt_duration(wait_s)])
	if is_pro:
		if bool(el.get("valid", false)):
			var period_txt := "--"
			if float(el.a) > 0.0 and not bool(el.get("hyperbolic", false)):
				period_txt = UiDepthScript.human_time(OrbitMathScript.period_for_a(mu, float(el.a)))
			lines.append("a %.2f km · e %.5f · i %.2f° · %s %s · %s %.4f · %s %.2f°" % [float(el.a) / 1000.0, float(el.e), rad_to_deg(float(el.i)), UiDepthScript.label("orbit_period"), period_txt, UiDepthScript.label("eccentricity"), float(el.e), UiDepthScript.label("inclination"), rad_to_deg(float(el.i))])
		lines.append("r %s · v %.2f km/s · SOI %s · %s %s" % [_fmt_km(OrbitMathScript.radius(st)), OrbitMathScript.speed(st) / 1000.0, _fmt_km(_moon_soi_radius() if frame_now == "earth" else _moon_soi_radius()), UiDepthScript.label("heat"), _advanced_heat_text()])
		if not n_show.is_empty():
			lines.append("%s P %.1f N %.1f R %.1f · %s %s" % [UiDepthScript.label("speed_change_needed"), float(n_show.get("dv_prograde", 0.0)), float(n_show.get("dv_normal", 0.0)), float(n_show.get("dv_radial", 0.0)), UiDepthScript.label("time_to_node"), _fmt_abs(float(n_show.get("time", 0.0)))])
		else:
			lines.append("%s -- · %s --" % [UiDepthScript.label("speed_change_needed"), UiDepthScript.label("time_to_node")])
		var evs: Array = []
		for ev2 in session.events:
			var et2 := str(ev2.get("type", ""))
			if et2 in ["atmosphere_entry", "impact", "soi_entry"] and float(ev2.get("time", 0.0)) >= time_s:
				evs.append("%s %s" % [et2.replace("atmosphere_entry", "ATM").replace("soi_entry", "SOI"), _fmt_abs(float(ev2.get("time", 0.0)))])
			if evs.size() >= 3:
				break
		lines.append("Events: %s" % (" · ".join(PackedStringArray(evs)) if not evs.is_empty() else "none"))
		if bool(ti.get("active", false)) and not bool(ti.get("departed", false)):
			lines.append("Window %s · departure %s · arrival burn %.1f m/s" % [_fmt_duration(float(ti.get("wait_time", -1.0))), _fmt_abs(float(ti.get("departure_time", 0.0))), float(ti.get("dv2", 0.0))])
		var ship_dv_txt := "--"
		if "ship_dry" in session and "ship_isp" in session:
			var s_dry := maxf(1.0, float(session.get("ship_dry")))
			var s_prop := maxf(0.0, float(session.ship_prop))
			var s_ve := maxf(1.0, float(session.get("ship_isp"))) * 9.80665
			ship_dv_txt = "%.0f m/s" % (s_ve * log((s_dry + s_prop) / s_dry))
		lines.append("Fuel %.0f kg · phase angle %.1f° · %s %s" % [float(session.ship_prop), float(ti.get("phase_angle_deg", 0.0)) if not ti.is_empty() else 0.0, UiDepthScript.label("speed_change_left"), ship_dv_txt])
	if _feedback != "" and not _feed_expired():
		lines.append(_feedback)
	# Fit lines inside the map rect; 13px font with 15px spacing.
	var max_lines := int(maxf(3.0, floorf((mr.size.y - 12.0) / 15.0)))
	var shown := lines.slice(0, max_lines)
	var ty := mr.position.y + 16.0
	for line in shown:
		g.strings.append([Vector2(mr.position.x + 8.0, ty), str(line), COL_TEXT if line == shown[0] else COL_DIM, 12])
		ty += 15.0
	return g

func _advanced_heat_text() -> String:
	if hud != null and is_instance_valid(hud):
		var rh = hud.get("r14_hud") if "r14_hud" in hud else null
		if rh != null and is_instance_valid(rh) and bool(rh.get("engine_heat_visible")):
			return "%d K" % int(round(float(rh.get("engine_heat_k"))))
	return "--"

func legacy_text_suppressed() -> bool:
	return r14_map != null and is_instance_valid(r14_map) and r14_map.visible

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COL_BG, true)
	var mr := map_rect()
	draw_rect(mr, COL_PANEL, true)
	draw_rect(mr, COL_BORDER, false, 1.5)
	# When the R14 map layer is visible it owns all geometry, labels and data.
	if legacy_text_suppressed():
		return
	if session == null:
		_refresh_view()
	var geom: Dictionary = _render_geometry()
	for l in geom.lines:
		draw_line(l[0], l[1], l[2], l[3])
	for c in geom.circles:
		if bool(c[3]):
			draw_circle(c[0], c[1], c[2])
	for a in geom.arcs:
		var arc_dashed := false
		if a.size() > 4:
			arc_dashed = bool(a[4])
		if arc_dashed:
			_draw_dashed_circle(a[0], a[1], a[2], a[3])
		else:
			draw_arc(a[0], a[1], 0.0, TAU, 48, a[2], a[3])
	for pl in geom.polylines:
		draw_polyline(pl[0], pl[1], pl[2], true)
	for d in geom.dashed:
		_draw_dashed_polyline(d[0], d[1], d[2])
	var font: Font = InterfaceStyle.body_font(500)
	for s in geom.strings:
		draw_string(font, s[0], s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(s[3]), s[2])

func _draw_dashed_circle(center: Vector2, radius: float, color: Color, width: float) -> void:
	if radius < 1.0:
		return
	var circumference := TAU * radius
	var dashes := clampi(int(circumference / 10.0), 12, 180)
	for i in dashes:
		if i % 2 == 1:
			continue
		var a0 := TAU * float(i) / float(dashes)
		var a1 := TAU * float(i + 1) / float(dashes)
		draw_arc(center, radius, a0, a1, 6, color, width)

func _draw_dashed_polyline(pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	var acc := 0.0
	var dash := 8.0
	var gap := 5.0
	var drawing := true
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		if seg <= 1e-4:
			continue
		var pos := 0.0
		while pos < seg:
			var limit := dash if drawing else gap
			var step := minf(limit - acc, seg - pos)
			if drawing:
				var p0 := a.lerp(b, pos / seg)
				var p1 := a.lerp(b, (pos + step) / seg)
				draw_line(p0, p1, color, width)
			pos += step
			acc += step
			if acc >= limit - 1e-5:
				acc = 0.0
				drawing = not drawing

## CPU cost of one map frame (view + geometry, excluding GPU raster). Invalidate
## caches each iteration so it measures a worst-case state-change frame.
func sample_cost_ms(iterations: int = 40) -> float:
	var t0 := Time.get_ticks_usec()
	if iterations < 1:
		iterations = 1
	for _i in iterations:
		_orbit_cache_key = ""
		_pred_cache_key = ""
		_render_geometry(true)
	var elapsed := float(Time.get_ticks_usec() - t0) / 1000.0
	last_frame_cost_ms = elapsed / float(iterations)
	return last_frame_cost_ms

# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	_refresh_view()
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.25)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.25)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and map_rect().has_point(mb.position):
				_panning = true
				_pan_moved = 0.0
				_pan_last = mb.position
			elif not mb.pressed and _panning:
				_panning = false
				if _pan_moved < 8.0:
					_place_node_at_screen(mb.position)
			accept_event()
	elif event is InputEventMouseMotion and _panning:
		var mm := event as InputEventMouseMotion
		var d := mm.position - _pan_last
		_pan_last = mm.position
		_pan_moved += d.length()
		_pan_by(d)
		accept_event()
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_zoom_at(mg.position, mg.factor)
		accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			if _touches.has(st.index) and _touches.size() == 1 and map_rect().has_point(st.position):
				_place_node_at_screen(st.position)
			_touches.erase(st.index)
		_pinch_last = 0.0
		if _touches.size() == 2:
			var arr := _touches.values()
			_pinch_last = (arr[0] as Vector2).distance_to(arr[1] as Vector2)
		accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touches.has(sd.index):
			var prev: Vector2 = _touches[sd.index]
			_touches[sd.index] = sd.position
			if _touches.size() == 1 and map_rect().has_point(sd.position):
				_pan_by(sd.position - prev)
			elif _touches.size() == 2:
				var arr2 := _touches.values()
				var dist := (arr2[0] as Vector2).distance_to(arr2[1] as Vector2)
				if _pinch_last > 1.0 and dist > 1.0:
					_zoom_at(sd.position, dist / _pinch_last)
				_pinch_last = dist
			accept_event()

func _pan_by(delta: Vector2) -> void:
	_compute_view()
	manual_view = true
	view_center_world = _current_center - Vector2(delta.x, -delta.y) / maxf(_current_scale, 1e-12)
	zoom_scale = _current_scale
	queue_redraw()

func _zoom_at(pos: Vector2, factor: float) -> void:
	_compute_view()
	var before := _to_world(pos)
	var new_scale := clampf(_current_scale * factor, 1e-9, 200.0 / 1000.0 * 4.0)
	manual_view = true
	zoom_scale = new_scale
	# Keep the world point under the cursor fixed while zooming.
	var mr := map_rect()
	var c := mr.position + mr.size * 0.5
	view_center_world = Vector2(before.x - (pos.x - c.x) / new_scale, before.y + (pos.y - c.y) / new_scale)
	queue_redraw()

func _zoom_by(factor: float) -> void:
	_zoom_at(map_rect().position + map_rect().size * 0.5, factor)

func _place_node_at_screen(pos: Vector2) -> void:
	if session == null:
		return
	if str(session.phase) in ["NODE_BURN", "CIRCULARIZE", "RAISE_APOAPSIS", "DEORBIT_COAST", "DEORBIT_BURN", "ENTRY", "FAILED", "LANDED"]:
		_feedback_now("Cannot place a node during this phase")
		return
	if str(session.phase) in ["STABLE_ORBIT", "COAST_FREE", "COAST_TO_APOAPSIS", "NODE_WAIT", "ENTRY_COAST"]:
		var target_world := _to_world(pos)
		var mu := float(session.mu())
		var el: Dictionary = session.elements()
		if not bool(el.get("valid", false)):
			return
		# The clicked point only selects the node time (true anomaly along the
		# current orbit); drag/zoom stays camera-only.
		var orb_world: Array = _ellipse_world(el, mu)
		var best_t := 0.0
		var best_d := INF
		var period := float(el.get("period", 0.0))
		var span := period if (period > 1.0 and not bool(el.get("hyperbolic", false))) else 3600.0
		var n := 160
		for i in range(1, n):
			var t := span * float(i) / float(n)
			# Match the nearest point on the orbit curve to the clicked world point.
			var wp: Vector2 = orb_world[int(float(i) * float(orb_world.size() - 1) / float(n))]
			var d := wp.distance_to(target_world)
			if d < best_d:
				best_d = d
				best_t = t
		# Convert from parametric anomaly to time using next_apoapsis as reference.
		var node_time := float(session.time) + best_t * _anomaly_time_factor(el, span)
		var cur: Dictionary = session.node if session.node.get("active", false) else {}
		var dvp := float(cur.get("dv_prograde", 0.0))
		var dvn := float(cur.get("dv_normal", 0.0))
		var dvr := float(cur.get("dv_radial", 0.0))
		session.plan_node_at_time(node_time, dvp, dvn, dvr, "custom")
		_feedback_now("Node placed in %s" % _fmt_duration(node_time - float(session.time)))
		queue_redraw()

func _anomaly_time_factor(el: Dictionary, span: float) -> float:
	# For near-circular orbits parametric index maps ~linearly to time; keep it exact
	# enough for pointing (node editing uses exact times).
	var e := float(el.get("e", 0.0))
	if e < 0.05:
		return 1.0
	return 0.85

func _edit_node(delta: float) -> void:
	if session == null:
		return
	if str(session.phase) in ["NODE_BURN", "CIRCULARIZE", "RAISE_APOAPSIS", "DEORBIT_BURN", "ENTRY", "FAILED", "LANDED"]:
		_feedback_now("Node editing is locked during this burn/phase")
		return
	var cur: Dictionary = session.node
	var t_abs := 0.0
	var dvp := 0.0
	var dvn := 0.0
	var dvr := 0.0
	if bool(cur.get("active", false)):
		t_abs = float(cur.get("time", 0.0))
		dvp = float(cur.get("dv_prograde", 0.0)) + delta
		dvn = float(cur.get("dv_normal", 0.0))
		dvr = float(cur.get("dv_radial", 0.0))
	else:
		t_abs = float(session.next_apoapsis_time())
		if t_abs < 0.0:
			t_abs = float(session.time) + 60.0
		dvp = delta
	var n: Dictionary = session.plan_node_at_time(t_abs, dvp, dvn, dvr, "custom")
	_feedback_now("Node Δv %.1f m/s in %s" % [float(n.get("dv_total", 0.0)), _fmt_duration(maxf(0.0, t_abs - float(session.time)))])
	queue_redraw()

func _on_apsis() -> void:
	if session == null:
		return
	var t_abs := float(session.next_apoapsis_time()) if _apsis_choice == 0 else float(session.next_periapsis_time())
	if t_abs < 0.0:
		_feedback_now("No %s in this orbit" % ("apoapsis" if _apsis_choice == 0 else "periapsis"))
		return
	var cur: Dictionary = session.node if session.node.get("active", false) else {}
	var dvp := float(cur.get("dv_prograde", 0.0))
	var dvn := float(cur.get("dv_normal", 0.0))
	var dvr := float(cur.get("dv_radial", 0.0))
	session.plan_node_at_time(t_abs, dvp, dvn, dvr, "custom")
	_feedback_now("Node snapped to %s (in %s)" % ["apoapsis" if _apsis_choice == 0 else "periapsis", _fmt_duration(t_abs - float(session.time))])
	_apsis_choice = 1 - _apsis_choice
	queue_redraw()

func _sync_warp_index() -> void:
	if game_manager == null or session == null:
		return
	var steps: Array = preload("res://scripts/time_warp.gd").ANALYTIC_STEPS
	var idx := 0
	for i in steps.size():
		if float(steps[i]) <= float(session.warp_multiplier) + 1e-6:
			idx = i
	game_manager._warp_index = idx

func _warp_step(dir: int) -> void:
	if session == null:
		return
	var got := float(session.next_warp(dir))
	_sync_warp_index()
	_feedback_now("Warp %.0f×" % got)
	queue_redraw()

func _on_stop() -> void:
	if session == null:
		return
	session.set_warp(1.0)
	_sync_warp_index()
	_feedback_now("Warp 1×")
	queue_redraw()

func _on_execute() -> void:
	if session == null:
		return
	if not bool(session.node.get("active", false)):
		_feedback_now("No node planned")
		return
	if str(session.phase) in ["NODE_WAIT", "NODE_BURN"]:
		_feedback_now("Node already executing")
		return
	var n: Dictionary = session.node
	if bool(session.execute_node()):
		if game_manager != null:
			var steps: Array = preload("res://scripts/time_warp.gd").ANALYTIC_STEPS
			game_manager._warp_index = steps.size() - 1
			Engine.time_scale = 1.0
			session.set_warp(float(steps[steps.size() - 1]))
		_feedback_now("Executing %.1f m/s at T+%.0fs — warping to burn start" % [float(n.get("dv_total", 0.0)), float(n.get("time", 0.0))])
	queue_redraw()

func _on_cancel() -> void:
	if session == null:
		return
	session.cancel_node()
	if session.has_method("cancel_execution"):
		session.cancel_execution()
	if session.has_method("cancel_transfer"):
		session.cancel_transfer()
	_sync_warp_index()
	_feedback_now("Node cancelled")
	queue_redraw()

func _on_plan() -> void:
	if game_manager != null and game_manager.has_method("request_plan_transfer"):
		var ok: bool = bool(game_manager.request_plan_transfer())
		if ok:
			center_mode = 1
			manual_view = false
			zoom_scale = 0.0
			var ti: Dictionary = _transfer_info()
			_feedback_now("Transfer planned: %.1f m/s, window in %s" % [float(ti.get("dv1", 0.0)), _fmt_duration(float(ti.get("wait_time", -1.0)))])
		else:
			_feedback_now("Plan transfer needs a stable Earth orbit")
	queue_redraw()

func _on_circularize() -> void:
	if game_manager != null and game_manager.has_method("request_circularize"):
		var ok: bool = bool(game_manager.request_circularize())
		_feedback_now("Circularize node planned and warping to apsis" if ok else "Circularize needs a valid orbit")
		_sync_warp_index()
	queue_redraw()

func _on_deorbit() -> void:
	if game_manager != null and game_manager.has_method("request_deorbit"):
		var ok: bool = bool(game_manager.request_deorbit())
		_feedback_now("Deorbit burn planned — warping to apoapsis" if ok else "Deorbit needs a stable orbit")
		_sync_warp_index()
	queue_redraw()

func _on_target() -> void:
	if game_manager == null:
		return
	var label := ""
	if game_manager.has_method("cycle_transfer_target"):
		label = str(game_manager.cycle_transfer_target())
	_feedback_now("Transfer target: %s" % label)
	_sync_button_labels()
	queue_redraw()

func _on_tier() -> void:
	if hud != null and is_instance_valid(hud) and hud.has_method("set_hud_mode"):
		var next_mode := "pro" if str(hud.get("hud_mode")) != "pro" else "simple"
		hud.set_hud_mode(next_mode)
	_sync_button_labels()
	queue_redraw()

func _on_centre() -> void:
	var n_modes := 3 if (session != null and str(session.frame) == "earth" and session.target_id != "") else 2
	center_mode = (center_mode + 1) % n_modes
	manual_view = false
	zoom_scale = 0.0
	var names := ["vessel", "primary", "target"]
	_feedback_now("Centre: %s" % names[center_mode])
	queue_redraw()

func _on_back() -> void:
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("toggle_orbit_map"):
		game_manager.toggle_orbit_map()
	elif hud != null and is_instance_valid(hud) and hud.has_method("close_orbit_map"):
		hud.close_orbit_map()
	else:
		visible = false

func open_map() -> void:
	_refresh_view()
	visible = true
	_layout()
	_sync_button_labels()
	_render_cache_sig = _signature()
	if r14_map != null and is_instance_valid(r14_map):
		r14_map.apply_layout(size if size.x > 100.0 else Vector2(1280, 720), map_rect(), size.x <= 900.0)
		r14_map.refresh_pills()
	queue_redraw()
