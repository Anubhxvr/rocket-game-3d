extends Control
const SafeArea = preload("res://scripts/ui_safe_area.gd")
## Round 20 full-screen orbital map (layer 20). Replaces the HUD while open.
## One custom-drawn plot plus an opaque data rail. No old nudge/APSIS/WARP NODE/
## DEORBIT keys. Tags use the 8-slot collision algorithm and a 4/6 cap.

const T = preload("res://scripts/ui_tokens.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const DockingScript = preload("res://scripts/docking.gd")
const FuelTransferScript = preload("res://scripts/fuel_transfer.gd")
const TransferPlanScript = preload("res://scripts/transfer_plan.gd")

const WARP_VALUES := [1.0, 10.0, 100.0, 1000.0, 10000.0]
const WARP_LABELS := ["1x", "10x", "100x", "1kx", "10kx"]
const TAG_SLOTS := [Vector2(1, 0), Vector2(0.707, -0.707), Vector2(0, -1), Vector2(-0.707, -0.707), Vector2(-1, 0), Vector2(-0.707, 0.707), Vector2(0, 1), Vector2(0.707, 0.707)]
const PLANET_PATH_WIDTH := 2.5
const PLANET_CLOSEST_COLOR := Color(1.0, 0.35, 0.9, 1.0)
const TRANSFER_TITLE := "Docked - Fuel Transfer"
const TRANSFER_QUESTION := "Who should receive fuel?"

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
# Round 24 fleet overlay state.
var _fleet = null
var _fleet_open: bool = false
var _fleet_page: int = 0
var _fleet_selected_id: String = ""
var _fleet_show_craft: bool = true
var _fleet_show_debris: bool = true
var _fleet_show_orbits: bool = true
var _fleet_debris_orbits: bool = true
var _fleet_defaults_done: bool = false
var _fleet_confirm_clean: bool = false
var _fleet_rename_id: String = ""
var _fleet_rename_edit: LineEdit = null
var _fleet_feedback: String = ""
# Round 25 Time Skip overlay state.
var _skip_open: bool = false
var _skip_target: String = "custom"
var _skip_days: float = 1.0
var _skip_feedback: String = ""
var _skip_preview: Dictionary = {}
var _skip_summary: String = ""
var _skip_summary_detail: String = ""
# Round 26 docking target card state.
var _dock_plan: Dictionary = {}
var _dock_session: Dictionary = {}
var _dock_feedback: String = ""
var _dock_tracked_target: String = "__unset__"
# Round 27 fuel transfer sheet state.
var _transfer_open: bool = false
var _transfer_receiver: int = 0
var _transfer_mode: String = "fill"
var _transfer_custom_kg: float = 0.0
var _transfer_plan: Dictionary = {}
var _transfer_feedback: String = ""
var _transfer_pumping: bool = false
var _transfer_pump_t: float = 0.0
var _transfer_pump_plan: Dictionary = {}
var _transfer_page: int = 0
var _transfer_edit: LineEdit = null
# Round 27 planet target card / system view state.
var _system_view: bool = false
var _planet_card_body: String = ""
var _planet_card: Dictionary = {}
var _planet_path_visible: bool = false
var _planet_path: Dictionary = {}
var _planet_feedback: String = ""
var _skip_running: bool = false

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

func set_craft_fleet(f) -> void:
	_fleet = f
	_fleet_defaults_done = false
	_geom_sig = ""
	queue_redraw()

func _get_fleet():
	if _fleet != null:
		return _fleet
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("get_craft_fleet"):
		_fleet = game_manager.get_craft_fleet()
	return _fleet

func _init_fleet_defaults() -> void:
	if _fleet_defaults_done:
		return
	_fleet_defaults_done = true
	var f = _get_fleet()
	if f != null:
		# Debris orbits are off by default when there are more than 4 craft.
		_fleet_debris_orbits = f.count() <= 4
		if _fleet_selected_id == "" or f.get_craft(_fleet_selected_id).is_empty():
			_fleet_selected_id = f.active_id()

func open_fleet_sheet() -> void:
	_init_fleet_defaults()
	_skip_open = false
	_fleet_open = true
	_fleet_page = 0
	_fleet_confirm_clean = false
	_fleet_feedback = ""
	_build_controls()
	queue_redraw()

func close_fleet_sheet() -> void:
	_fleet_open = false
	_fleet_confirm_clean = false
	_cancel_rename()
	_build_controls()
	queue_redraw()

func fleet_sheet_open() -> bool:
	return _fleet_open

func open_skip_sheet() -> void:
	_init_fleet_defaults()
	_fleet_open = false
	_skip_open = true
	_skip_feedback = ""
	if _skip_target == "":
		_skip_target = "custom"
	_refresh_skip_preview()
	_build_controls()
	queue_redraw()

func close_skip_sheet() -> void:
	_skip_open = false
	_skip_feedback = ""
	_build_controls()
	queue_redraw()

func skip_sheet_open() -> bool:
	return _skip_open

func open_map() -> void:
	_open = true
	_planet_feedback = ""
	visible = true
	_fade = 0.0
	modulate.a = 0.0
	_geom_sig = ""
	queue_redraw()

func close_map() -> void:
	# Closing or leaving the sheet before the pump ends cancels with no fuel moved.
	if _transfer_open or _transfer_pumping:
		close_transfer_sheet()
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

func _fleet_exists() -> bool:
	return _get_fleet() != null

func _top_rects() -> Dictionary:
	if phone:
		var chips_x: float = 476.0 if _fleet_exists() else 556.0
		var out := {
			"back": Rect2(44, 10, 44, 44),
			"title": Vector2(100, 37),
			"chips": Rect2(chips_x, 10, 220, 44),
			"help": Rect2(784, 10, 44, 44),
		}
		if _fleet_exists():
			out["fleet"] = Rect2(700, 10, 76, 44)
		return out
	var help_x: float = vp.x - 100.0
	var out2 := {
		"back": Rect2(56, 20, 44, 44),
		"title": Vector2(112, 49),
		"chips": Rect2((vp.x - 220.0) * 0.5, 20, 220, 44),
		"help": Rect2(help_x, 20, 44, 44),
	}
	if _fleet_exists():
		var fr := Rect2(help_x - 84.0, 20, 76, 44)
		out2["fleet"] = fr
		out2["chips"] = Rect2(fr.position.x - 224.0, 20, 220, 44)
	return out2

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

func _system_toggle_rect() -> Rect2:
	if phone:
		return Rect2(244, 10, 64, 44)
	return Rect2(244, 20, 64, 44)

func _has_plan() -> bool:
	if session == null:
		return false
	if session.node is Dictionary and bool(session.node.get("active", false)):
		return true
	if session.transfer is Dictionary and bool(session.transfer.get("active", false)):
		return true
	return false

func _build_controls() -> void:
	_init_fleet_defaults()
	_dock_sync_state()
	_controls.clear()
	var tr: Dictionary = _top_rects()
	_controls.append({"id": "back", "rect": tr["back"]})
	_controls.append({"id": "help", "rect": tr["help"]})
	_controls.append({"id": "system_toggle", "rect": _system_toggle_rect()})
	if tr.has("fleet"):
		_controls.append({"id": "fleet_toggle", "rect": tr["fleet"]})
	for i in 5:
		_controls.append({"id": "warp_%d" % i, "rect": _chip_rect(i), "visual": _chip_visual(i)})
	var rb: Dictionary = _rail_bottom_rects()
	_controls.append({"id": "primary", "rect": rb["primary"]})
	if _has_plan():
		_controls.append({"id": "clear_plan", "rect": rb["clear"]})
	if _fleet_open and _get_fleet() != null:
		for c in _fleet_sheet_controls():
			_controls.append(c)
	if _skip_open and _get_fleet() != null:
		for c in _skip_sheet_controls():
			_controls.append(c)
	if _dock_card_visible():
		for c in _dock_card_controls():
			_controls.append(c)
	if _transfer_open:
		for c in _transfer_controls():
			_controls.append(c)
	if _planet_card_visible():
		for c in _planet_card_controls():
			_controls.append(c)
	_layout_transfer_edit()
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


# ---------------------------------------------------------------- Round 24 fleet

func _fleet_visible(craft: Dictionary) -> bool:
	var f = _get_fleet()
	if f == null:
		return false
	var debris: bool = f.is_debris(craft)
	if debris and not _fleet_show_debris:
		return false
	if not debris and not _fleet_show_craft:
		return false
	return true

func _fleet_world_pos(craft: Dictionary) -> Vector2:
	var f = _get_fleet()
	var mode := str(craft.get("mode", "pad"))
	if f != null and str(craft.get("id", "")) == f.active_id() and session != null:
		var st: Dictionary = session.state
		return Vector2(float(st.get("x", 0.0)), float(st.get("y", 0.0)))
	if mode == "orbit":
		var t := float(session.time) if session != null else float(f.data.get("ut", 0.0))
		var st2: Dictionary = preload("res://scripts/craft_rails.gd").state_for_craft(craft, t)
		return Vector2(float(st2.get("x", 0.0)), float(st2.get("y", 0.0)))
	var body := str(craft.get("body", "earth"))
	var r: float = float(preload("res://scripts/craft_rails.gd").body_radius(body)) + float((craft.get("landed", {}) as Dictionary).get("alt", 0.0))
	var lon: float = deg_to_rad(float((craft.get("landed", {}) as Dictionary).get("lon", 0.0)))
	return Vector2(cos(lon), sin(lon)) * r

func _fleet_orbit_points(craft: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var orbit: Dictionary = craft.get("orbit", {}) if craft.get("orbit", {}) is Dictionary else {}
	if float(orbit.get("a", 0.0)) <= 0.0 or float(orbit.get("e", 0.0)) >= 1.0:
		return out
	var el := {
		"valid": true, "a": float(orbit.get("a", 0.0)), "e": float(orbit.get("e", 0.0)),
		"i": float(orbit.get("i", 0.0)), "raan": float(orbit.get("raan", 0.0)),
		"argp": float(orbit.get("argp", 0.0)), "p": float(orbit.get("a", 0.0)) * (1.0 - float(orbit.get("e", 0.0)) * float(orbit.get("e", 0.0))),
	}
	for p in _ellipse_points(el, 120):
		var sp: Vector2 = _to_screen(p)
		if orbit_rect.grow(8.0).has_point(sp):
			out.append(sp)
	return out

func _fleet_groups() -> Array:
	var f = _get_fleet()
	if f == null:
		return []
	# Markers use screen positions, so make sure the view/geometry is current.
	_compute_geometry()
	var pts: Array = []
	for c in f.craft_list():
		if str((c as Dictionary).get("mode", "")) == "destroyed":
			continue
		if not _fleet_visible(c):
			continue
		pts.append({"craft": c, "id": str((c as Dictionary).get("id", "")), "pos": _to_screen(_fleet_world_pos(c))})
	var parent: Array = []
	for i in pts.size():
		parent.append(i)
	var find_root := func(x: int) -> int:
		var r := x
		while int(parent[r]) != r:
			r = int(parent[r])
		return r
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			if ((pts[i] as Dictionary)["pos"] as Vector2).distance_to((pts[j] as Dictionary)["pos"] as Vector2) <= 32.0:
				var ri = find_root.call(i)
				var rj = find_root.call(j)
				if ri != rj:
					parent[int(rj)] = int(ri)
	var grouped: Dictionary = {}
	for i in pts.size():
		var r2 = find_root.call(i)
		if not grouped.has(int(r2)):
			grouped[int(r2)] = []
		(grouped[int(r2)] as Array).append(pts[i])
	var active_id: String = f.active_id()
	var target_id: String = str(f.target().get("id", ""))
	var out: Array = []
	for r3 in grouped.keys():
		var members: Array = grouped[r3]
		var center := Vector2.ZERO
		var ids: Array = []
		var has_selected := false
		var first_craft: Dictionary = (members[0] as Dictionary)["craft"]
		var first_id: String = str((members[0] as Dictionary)["id"])
		for m in members:
			center += (m as Dictionary)["pos"] as Vector2
			ids.append(str((m as Dictionary)["id"]))
			if str((m as Dictionary)["id"]) == _fleet_selected_id:
				has_selected = true
		center /= float(members.size())
		var is_cluster: bool = members.size() > 1
		var selected: bool = has_selected or (not is_cluster and first_id == _fleet_selected_id)
		var radius: float = (9.0 if is_cluster else 8.0)
		if selected:
			radius = 13.0
		out.append({
			"id": ("cluster_" + first_id) if is_cluster else first_id,
			"craft_id": first_id, "ids": ids, "craft": first_craft,
			"pos": center, "radius": radius, "selected": selected, "cluster": is_cluster,
			"cluster_count": members.size(),
			"is_active": first_id == active_id, "is_target": first_id == target_id,
			"debris": f.is_debris(first_craft),
			"tap_rect": Rect2(center.x - 22.0, center.y - 22.0, 44.0, 44.0),
		})
	return out

func _fleet_sheet_rect() -> Rect2:
	var sr: Rect2 = SafeArea.for_viewport(vp)
	if vp.y < 420.0:
		var m: float = 8.0
		return Rect2(sr.position.x + m, sr.position.y + m, maxf(320.0, sr.size.x - m * 2.0), maxf(280.0, sr.size.y - m * 2.0))
	var w: float = minf(620.0, maxf(320.0, sr.size.x - 16.0))
	var h: float = minf(380.0, maxf(280.0, sr.size.y - 16.0))
	return Rect2(sr.position.x + (sr.size.x - w) * 0.5, sr.position.y + maxf(8.0, (sr.size.y - h) * 0.5), w, h)

func _fleet_rows_per_page() -> int:
	return 3 if _fleet_sheet_rect().size.y < 375.0 else 4

func _fleet_total_pages() -> int:
	var f = _get_fleet()
	if f == null:
		return 1
	var shown := 0
	for c in f.craft_list():
		if _fleet_visible(c):
			shown += 1
	return maxi(1, int(ceil(float(shown) / float(_fleet_rows_per_page()))))

func _fleet_shown_records() -> Array:
	var f = _get_fleet()
	var out: Array = []
	if f == null:
		return out
	for c in f.craft_list():
		if _fleet_visible(c):
			out.append(c)
	return out

func _fleet_sheet_controls() -> Array:
	var out: Array = []
	var f = _get_fleet()
	if f == null:
		return out
	var r := _fleet_sheet_rect()
	var x0: float = r.position.x + 12.0
	var y0: float = r.position.y + 8.0
	out.append({"id": "fleet_close", "rect": Rect2(r.end.x - 12.0 - 44.0, y0, 44, 44)})
	out.append({"id": "fleet_page_prev", "rect": Rect2(x0, y0, 44, 44)})
	out.append({"id": "fleet_page_next", "rect": Rect2(x0 + 52.0, y0, 44, 44)})
	var chip_y: float = y0 + 52.0
	for i in 3:
		out.append({"id": "fleet_chip_" + ["craft", "debris", "orbits"][i], "rect": Rect2(x0 + float(i) * 88.0, chip_y, 80, 44)})
	out.append({"id": "fleet_skip", "rect": Rect2(x0 + 264.0, chip_y, 96, 44)})
	out.append({"id": "fleet_clean_debris", "rect": Rect2(r.end.x - 12.0 - 136.0, chip_y, 136, 44)})
	var row_y0: float = chip_y + 52.0
	var rpp: int = _fleet_rows_per_page()
	var shown: Array = _fleet_shown_records()
	var pages: int = maxi(1, int(ceil(float(shown.size()) / float(rpp))))
	_fleet_page = clampi(_fleet_page, 0, pages - 1)
	for i in rpp:
		var idx: int = _fleet_page * rpp + i
		if idx >= shown.size():
			break
		var c: Dictionary = shown[idx]
		out.append({"id": "fleet_row_" + str(c.get("id", "")), "rect": Rect2(x0, row_y0 + float(i) * 52.0, r.size.x - 24.0, 44.0), "craft_id": str(c.get("id", ""))})
	var act_y: float = row_y0 + float(rpp) * 52.0
	if _fleet_confirm_clean:
		var half: float = (r.size.x - 32.0) * 0.5
		out.append({"id": "fleet_clean_cancel", "rect": Rect2(x0, act_y + 18.0, half, 44)})
		out.append({"id": "fleet_clean_confirm", "rect": Rect2(x0 + half + 8.0, act_y + 18.0, half, 44)})
	elif _fleet_rename_id != "":
		out.append({"id": "fleet_rename_cancel", "rect": Rect2(r.end.x - 196.0, act_y, 88, 44)})
		out.append({"id": "fleet_rename_save", "rect": Rect2(r.end.x - 100.0, act_y, 88, 44)})
	else:
		var gap: float = 8.0
		var bw: float = (r.size.x - 24.0 - gap * 3.0) / 4.0
		for i in 4:
			out.append({"id": "fleet_action_" + ["fly", "target", "rename", "delete"][i], "rect": Rect2(x0 + float(i) * (bw + gap), act_y, bw, 44)})
	return out

func _fleet_draw_orbit(pts: PackedVector2Array, color: Color, width: float, dashed: bool, body_s: Vector2, br: float) -> void:
	if pts.size() < 2:
		return
	var dash: float = 7.0
	var gap: float = 5.0
	var period: float = dash + gap
	var carry: float = 0.0
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		if seg <= 0.001:
			continue
		var mid: Vector2 = (a + b) * 0.5
		var col := color
		if mid.distance_to(body_s) < br:
			col.a *= 0.45
		if not dashed:
			draw_line(a, b, col, width, true)
		else:
			var dir: Vector2 = (b - a) / seg
			var t: float = 0.0
			while t < seg:
				var phase: float = fposmod(carry + t, period)
				if phase < dash:
					var run: float = minf(seg - t, dash - phase)
					draw_line(a + dir * t, a + dir * (t + run), col, width, true)
					t += run
				else:
					t += minf(seg - t, period - phase)
			carry = fposmod(carry + seg, period)

func _draw_fleet_orbits(g: Dictionary) -> void:
	var f = _get_fleet()
	if f == null or not _fleet_show_orbits or session == null:
		return
	var body_s: Vector2 = g.get("body_screen", Vector2.ZERO)
	var br: float = 11.0 if phone else 12.0
	var target_id: String = str(f.target().get("id", ""))
	var active_id: String = f.active_id()
	for c in f.craft_list():
		if not _fleet_visible(c):
			continue
		var debris: bool = f.is_debris(c)
		if debris and not _fleet_debris_orbits:
			continue
		var cid: String = str((c as Dictionary).get("id", ""))
		var pts: PackedVector2Array = _fleet_orbit_points(c)
		if pts.is_empty():
			continue
		var col: Color = Color(0.35, 0.72, 1.0, 1.0)
		var width: float = 2.0
		var dashed: bool = false
		if cid == active_id:
			col = T.A_HUD_TEXT
			width = 3.0
		elif cid == target_id:
			col = T.A_HUD_ORANGE
			width = 3.0
		elif debris:
			col = Color(0.60, 0.63, 0.68, 0.85)
			width = 1.5
			dashed = true
		_fleet_draw_orbit(pts, col, width, dashed, body_s, br)

func _draw_fleet_markers(_g: Dictionary) -> void:
	var f = _get_fleet()
	if f == null:
		return
	for m in _fleet_groups():
		var pos: Vector2 = m["pos"]
		var radius: float = float(m["radius"])
		var color: Color = Color(0.35, 0.72, 1.0, 1.0)
		if bool(m["debris"]):
			color = Color(0.62, 0.65, 0.70, 1.0)
		elif bool(m["is_active"]):
			color = T.A_HUD_TEXT
		elif bool(m["is_target"]):
			color = T.A_HUD_ORANGE
		if bool(m["cluster"]):
			draw_circle(pos, radius, Color(0.05, 0.07, 0.10, 0.92))
			draw_arc(pos, radius, 0.0, TAU, 28, T.A_HUD_ORANGE if bool(m["selected"]) else T.A_HUD_BORDER, 2.0, true)
			_txt(str(int(m["cluster_count"])), pos.x, pos.y + 4.0, 12, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			draw_circle(pos, radius, color)
			draw_circle(pos, maxf(2.0, radius - 4.0), Color(T.A_HUD_MAP_BG.r, T.A_HUD_MAP_BG.g, T.A_HUD_MAP_BG.b, 0.75))
		if bool(m["selected"]):
			draw_arc(pos, radius + 3.0, 0.0, TAU, 28, T.A_HUD_ORANGE, 2.0, true)

func _draw_fleet_sheet() -> void:
	if not _fleet_open:
		return
	var f = _get_fleet()
	if f == null:
		return
	var r := _fleet_sheet_rect()
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.30), true)
	_box(r, T.A_HUD_RAIL, T.A_HUD_BORDER, 14)
	var x0: float = r.position.x + 12.0
	var y0: float = r.position.y + 8.0
	var rpp: int = _fleet_rows_per_page()
	var pages: int = maxi(1, int(ceil(float(_fleet_shown_records().size()) / float(rpp))))
	_txt("FLEET (%d)" % f.count(), x0 + 100.0, y0 + 28.0, 15, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
	_txt("%d/%d" % [_fleet_page + 1, pages], x0 + 96.0, y0 + 40.0, 10, T.A_HUD_TEXT2, true, true)
	# Close X.
	var cr := Rect2(r.end.x - 12.0 - 44.0, y0, 44, 44)
	var cc := cr.get_center()
	draw_line(cc + Vector2(-6, -6), cc + Vector2(6, 6), T.A_HUD_TEXT, 2.0, true)
	draw_line(cc + Vector2(6, -6), cc + Vector2(-6, 6), T.A_HUD_TEXT, 2.0, true)
	# Chips.
	var chip_y: float = y0 + 52.0
	var chips: Array = [["fleet_chip_craft", "Craft", _fleet_show_craft], ["fleet_chip_debris", "Debris", _fleet_show_debris], ["fleet_chip_orbits", "Orbits", _fleet_show_orbits]]
	for i in chips.size():
		var ch: Array = chips[i]
		var bg: Color = Color(T.A_HUD_ORANGE.r, T.A_HUD_ORANGE.g, T.A_HUD_ORANGE.b, 0.18) if bool(ch[2]) else T.A_HUD_SURFACE
		_box(Rect2(x0 + float(i) * 88.0, chip_y, 80, 44), bg, T.A_HUD_ORANGE if bool(ch[2]) else T.A_HUD_BORDER, 10, 2 if bool(ch[2]) else 1)
		_txt(str(ch[1]), x0 + float(i) * 88.0 + 40.0, chip_y + 27.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	var skip_r := Rect2(x0 + 264.0, chip_y, 96, 44)
	_box(skip_r, T.A_HUD_SURFACE, T.A_HUD_CYAN, 10)
	_txt("Time Skip", skip_r.position.x + skip_r.size.x * 0.5, skip_r.position.y + 27.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	var clean_r := Rect2(r.end.x - 12.0 - 136.0, chip_y, 136, 44)
	_box(clean_r, T.A_HUD_SURFACE, T.A_HUD_BORDER, 10)
	_txt("Clean Debris", clean_r.position.x + clean_r.size.x * 0.5, clean_r.position.y + 27.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	# Rows.
	var row_y0: float = chip_y + 52.0
	var shown: Array = _fleet_shown_records()
	for i in rpp:
		var idx: int = _fleet_page * rpp + i
		if idx >= shown.size():
			break
		var c: Dictionary = shown[idx]
		var cid: String = str(c.get("id", ""))
		var rr := Rect2(x0, row_y0 + float(i) * 52.0, r.size.x - 24.0, 44.0)
		var sel: bool = cid == _fleet_selected_id
		_box(rr, T.A_HUD_SURFACE, T.A_HUD_ORANGE if sel else T.A_HUD_BORDER, 10, 2 if sel else 1)
		var nm: String = str(c.get("name", cid))
		if nm.length() > 18:
			nm = nm.left(17) + "..."
		_txt(nm, rr.position.x + 10.0, rr.position.y + 27.0, 12, T.A_HUD_TEXT, true)
		_txt(str(c.get("body", "")).to_upper(), rr.position.x + 210.0, rr.position.y + 27.0, 10, T.A_HUD_TEXT2, true)
		_txt("%d%%" % int(round(f.fuel_percent(c))), rr.position.x + 292.0, rr.position.y + 27.0, 11, T.A_HUD_TEXT, true, true)
		_txt(f.status_text(c), rr.position.x + rr.size.x - 10.0, rr.position.y + 27.0, 10, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_RIGHT)
	# Action row or confirm.
	var act_y: float = row_y0 + float(rpp) * 52.0
	if _fleet_confirm_clean:
		_txt(f.debris_confirm_text(), x0, act_y + 14.0, 11, T.A_HUD_TEXT, false, false, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24.0)
		var half: float = (r.size.x - 32.0) * 0.5
		var c0 := Rect2(x0, act_y, half, 44)
		var c1 := Rect2(x0 + half + 8.0, act_y, half, 44)
		_box(c0, T.A_HUD_SURFACE, T.A_HUD_BORDER, 10)
		_txt("Stay", c0.position.x + c0.size.x * 0.5, c0.position.y + 27.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
		_box(c1, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 10, 0)
		_txt("Remove Debris", c1.position.x + c1.size.x * 0.5, c1.position.y + 27.0, 12, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	elif _fleet_rename_id != "":
		var c0r := Rect2(r.end.x - 196.0, act_y, 88, 44)
		var c1r := Rect2(r.end.x - 100.0, act_y, 88, 44)
		_box(c0r, T.A_HUD_SURFACE, T.A_HUD_BORDER, 10)
		_txt("Cancel", c0r.position.x + c0r.size.x * 0.5, c0r.position.y + 27.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
		_box(c1r, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 10, 0)
		_txt("Save", c1r.position.x + c1r.size.x * 0.5, c1r.position.y + 27.0, 11, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var gap: float = 8.0
		var bw: float = (r.size.x - 24.0 - gap * 3.0) / 4.0
		var labels: Array = ["Fly", "Target", "Rename", "Delete"]
		for i in 4:
			var br2 := Rect2(x0 + float(i) * (bw + gap), act_y, bw, 44)
			var primary: bool = i == 0
			_box(br2, T.A_HUD_ORANGE if primary else T.A_HUD_SURFACE, T.A_HUD_ORANGE if primary else T.A_HUD_BORDER, 10, 0 if primary else 1)
			_txt(str(labels[i]), br2.position.x + br2.size.x * 0.5, br2.position.y + 27.0, 11, T.A_HUD_ON_ORANGE if primary else T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	if _fleet_feedback != "" and not _fleet_confirm_clean and _fleet_rename_id == "":
		_txt(_fleet_feedback, x0, r.end.y - 6.0, 10, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24.0)

# ---------------------------------------------------------------- Round 25 Time Skip

func _skip_rect() -> Rect2:
	return _fleet_sheet_rect()

func _skip_now() -> float:
	if session != null and "time" in session:
		return float(session.time)
	var f = _get_fleet()
	return float(f.data.get("ut", 0.0)) if f != null and "data" in f and f.data is Dictionary else 0.0

func _skip_request() -> Dictionary:
	return {"target": _skip_target, "days": _skip_days, "ut": _skip_now(), "body_id": "mars"}

func _skip_context() -> Dictionary:
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("_fleet_context"):
		if game_manager.has_method("time_skip_context"):
			var tc: Dictionary = game_manager.time_skip_context()
			if fuel_transfer_active():
				tc["fuel_transfer"] = true
			return tc
		var fc: Dictionary = game_manager._fleet_context()
		if fuel_transfer_active():
			fc["fuel_transfer"] = true
		return fc
	return {"fuel_transfer": fuel_transfer_active()}

func _refresh_skip_preview() -> void:
	var f = _get_fleet()
	if f == null:
		_skip_preview = {"ok": false, "reason": "Can't skip: no fleet."}
		return
	var req := _skip_request()
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("plan_time_skip"):
		_skip_preview = game_manager.plan_time_skip(req)
	else:
		_skip_preview = f.plan_time_skip(req, _skip_context())

func _skip_target_labels() -> Array:
	if _advanced():
		return ["Window", "Maneuver", "Apoapsis", "Closest pass", "Periapsis", "Custom"]
	return ["Window", "Maneuver", "High point", "Closest pass", "Low point", "Custom"]

func _skip_target_ids() -> Array:
	return ["window", "maneuver", "apoapsis", "closest_pass", "periapsis", "custom"]

func _skip_sheet_controls() -> Array:
	var out: Array = []
	var f = _get_fleet()
	if f == null:
		return out
	var r := _skip_rect()
	var x0: float = r.position.x + 12.0
	var y0: float = r.position.y + 8.0
	var w: float = r.size.x - 24.0
	out.append({"id": "skip_close", "rect": Rect2(r.end.x - 52.0, y0, 44, 44)})
	var ty: float = y0 + 44.0
	var gap: float = 4.0
	var bw: float = (w - gap * 5.0) / 6.0
	var ids: Array = _skip_target_ids()
	for i in ids.size():
		out.append({"id": "skip_target_" + str(ids[i]), "rect": Rect2(x0 + float(i) * (bw + gap), ty, floor(bw), 44)})
	var dy: float = ty + 48.0
	var sw: float = 64.0
	out.append({"id": "skip_days_m10", "label": "-10", "rect": Rect2(x0, dy, sw, 44)})
	out.append({"id": "skip_days_m1", "label": "-1", "rect": Rect2(x0 + 68.0, dy, sw, 44)})
	out.append({"id": "skip_days_p1", "label": "+1", "rect": Rect2(x0 + 136.0, dy, sw, 44)})
	out.append({"id": "skip_days_p10", "label": "+10", "rect": Rect2(x0 + 204.0, dy, sw, 44)})
	var by: float = r.end.y - 52.0
	var half: float = (w - 8.0) * 0.5
	out.append({"id": "skip_cancel", "rect": Rect2(x0, by, half, 44)})
	out.append({"id": "skip_go", "rect": Rect2(x0 + half + 8.0, by, half, 44)})
	return out

func _draw_skip_sheet() -> void:
	if not _skip_open:
		return
	var f = _get_fleet()
	if f == null:
		return
	var r := _skip_rect()
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.30), true)
	_box(r, T.A_HUD_RAIL, T.A_HUD_BORDER, 14)
	var x0: float = r.position.x + 12.0
	var y0: float = r.position.y + 8.0
	var w: float = r.size.x - 24.0
	_txt("TIME SKIP", x0 + 100.0, y0 + 28.0, 15, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
	var cr := Rect2(r.end.x - 52.0, y0, 44, 44)
	var cc := cr.get_center()
	draw_line(cc + Vector2(-6, -6), cc + Vector2(6, 6), T.A_HUD_TEXT, 2.0, true)
	draw_line(cc + Vector2(6, -6), cc + Vector2(-6, 6), T.A_HUD_TEXT, 2.0, true)
	# Target buttons.
	var ty: float = y0 + 44.0
	var gap: float = 4.0
	var bw: float = floor((w - gap * 5.0) / 6.0)
	var labels: Array = _skip_target_labels()
	var ids: Array = _skip_target_ids()
	for i in ids.size():
		var tr := Rect2(x0 + float(i) * (bw + gap), ty, bw, 44)
		var sel: bool = str(ids[i]) == _skip_target
		var bg: Color = Color(T.A_HUD_ORANGE.r, T.A_HUD_ORANGE.g, T.A_HUD_ORANGE.b, 0.18) if sel else T.A_HUD_SURFACE
		_box(tr, bg, T.A_HUD_ORANGE if sel else T.A_HUD_BORDER, 10, 2 if sel else 1)
		_txt(str(labels[i]), tr.position.x + tr.size.x * 0.5, tr.position.y + 27.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	# Custom days stepper.
	var dy: float = ty + 48.0
	for item in [["-10", 0.0], ["-1", 68.0], ["+1", 136.0], ["+10", 204.0]]:
		var br := Rect2(x0 + float(item[1]), dy, 64, 44)
		_box(br, T.A_HUD_SURFACE, T.A_HUD_BORDER, 10)
		_txt(str(item[0]), br.position.x + br.size.x * 0.5, br.position.y + 27.0, 12, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_CENTER)
	_txt("Days: %s" % UiDepth.human_time(_skip_days * 86400.0), x0 + 284.0, dy + 27.0, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w - 284.0)
	# Preview lines: plain words by default, exact detail only in Advanced.
	var py: float = dy + 44.0 + 22.0
	var pv: Dictionary = _skip_preview
	if pv.is_empty():
		_txt("Choose a time to skip to.", x0, py, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	elif bool(pv.get("ok", false)):
		var dur := float(pv.get("duration_s", 0.0))
		_txt("Will jump: %s" % UiDepth.human_time(dur), x0, py, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		var stop_txt := str(pv.get("stop_reason", ""))
		var line2 := ""
		if bool(pv.get("stopped_early", false)):
			line2 = "Stops early: " + stop_txt
		else:
			line2 = "Stop: " + stop_txt
		_txt(line2, x0, py + 22.0, 12, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		if _advanced():
			_txt("Target: %.0f s  ·  Stop: %.0f s  ·  %s" % [float(pv.get("target_ut", 0.0)), float(pv.get("stop_ut", 0.0)), str(pv.get("stop_kind", ""))], x0, py + 44.0, 11, T.A_HUD_TEXT2, false, true, HORIZONTAL_ALIGNMENT_LEFT, w)
	else:
		_txt(str(pv.get("reason", "Can't skip now.")), x0, py, 13, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	var fb := _skip_feedback if _skip_feedback != "" else (str(pv.get("reason", "")) if not pv.is_empty() and not bool(pv.get("ok", false)) else "")
	if fb != "":
		_txt(fb, x0, py + (44.0 if bool(pv.get("ok", false)) and _advanced() else 22.0), 12, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	# Bottom actions: Cancel neutral, Skip amber (one amber action).
	var by: float = r.end.y - 52.0
	var half: float = (w - 8.0) * 0.5
	var c0 := Rect2(x0, by, half, 44)
	var c1 := Rect2(x0 + half + 8.0, by, half, 44)
	_box(c0, T.A_HUD_SURFACE, T.A_HUD_BORDER, 10)
	_txt("Cancel", c0.position.x + c0.size.x * 0.5, c0.position.y + 27.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	_box(c1, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 10, 0)
	_txt("Skip", c1.position.x + c1.size.x * 0.5, c1.position.y + 27.0, 13, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_skip_summary() -> void:
	if _skip_summary == "":
		return
	var w: float = minf(plot_rect.size.x - 16.0, maxf(260.0, T.a_hud_text_width(_skip_summary, 14, true, false) + 32.0))
	var h: float = 46.0 if _skip_summary_detail == "" else 66.0
	var r := Rect2(plot_rect.position.x + (plot_rect.size.x - w) * 0.5, plot_rect.position.y + 8.0, w, h)
	_box(r, Color(T.A_HUD_RAIL.r, T.A_HUD_RAIL.g, T.A_HUD_RAIL.b, 0.96), T.A_HUD_ORANGE, 12, 2)
	_txt(_skip_summary, r.position.x + r.size.x * 0.5, r.position.y + 20.0, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0)
	if _skip_summary_detail != "":
		_txt(_skip_summary_detail, r.position.x + r.size.x * 0.5, r.position.y + 40.0, 11, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0)

func _clear_skip_summary() -> void:
	if _skip_summary != "" or _skip_summary_detail != "":
		_skip_summary = ""
		_skip_summary_detail = ""
		queue_redraw()

func skip_set_days_for_test(days: float) -> void:
	_skip_days = clampf(days, 1.0, 800.0)
	_skip_target = "custom"
	_refresh_skip_preview()
	_build_controls()
	queue_redraw()

func _skip_do_target(target_id: String) -> void:
	_skip_target = target_id
	_skip_feedback = ""
	_refresh_skip_preview()
	_build_controls()
	queue_redraw()

func _skip_adjust_days(delta: float) -> void:
	_skip_target = "custom"
	_skip_days = clampf(_skip_days + delta, 1.0, 800.0)
	_skip_feedback = ""
	_refresh_skip_preview()
	_build_controls()
	queue_redraw()

func _skip_go() -> void:
	var f = _get_fleet()
	if f == null:
		return
	_refresh_skip_preview()
	var req := _skip_request()
	var result: Dictionary = {}
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("run_time_skip"):
		result = game_manager.run_time_skip(req)
	else:
		result = f.run_time_skip(req, _skip_context())
	if not bool(result.get("ok", false)):
		_skip_feedback = str(result.get("reason", "Can't skip now."))
		_skip_preview = result
		_build_controls()
		queue_redraw()
		return
	_skip_summary = str(result.get("summary", ""))
	_skip_summary_detail = str(result.get("stop_message", ""))
	_skip_feedback = ""
	_skip_open = false
	_fleet_open = false
	_fleet_confirm_clean = false
	_cancel_rename()
	_geom_sig = ""
	_build_controls()
	queue_redraw()

func skip_controls_for_test() -> Array:
	return _skip_sheet_controls()

func skip_plan_preview_for_test() -> Dictionary:
	return _skip_preview

func skip_summary_for_test() -> String:
	return _skip_summary

func skip_summary_detail_for_test() -> String:
	return _skip_summary_detail

func skip_feedback() -> String:
	return _skip_feedback

func skip_sheet_rect_for_test() -> Rect2:
	return _skip_rect()

## Round 26 docking target card: [Plan Dock] -> [Auto Dock] [Manual], [Stop],
## then [Fuel Transfer] and [Undock] on a docked assembly.
func _dock_target_craft() -> Dictionary:
	var f = _get_fleet()
	if f == null:
		return {}
	var tgt: Dictionary = f.target()
	if str(tgt.get("kind", "")) != "craft":
		return {}
	var cid := str(tgt.get("id", ""))
	if cid == "" or cid == f.active_id():
		return {}
	return f.get_craft(cid)


func _dock_active_assembly() -> Dictionary:
	var f = _get_fleet()
	if f == null:
		return {}
	var c: Dictionary = f.active_craft()
	return c if bool(c.get("docked", false)) else {}


func _dock_sync_state() -> void:
	if _dock_tracked_target == "__unset__":
		_dock_tracked_target = str(_get_fleet().target().get("id", "")) if _get_fleet() != null else ""
		return
	var cur := str(_get_fleet().target().get("id", "")) if _get_fleet() != null else ""
	if cur != _dock_tracked_target:
		_dock_tracked_target = cur
		_dock_plan = {}
		_dock_feedback = ""
		_dock_session = {}


func _dock_card_visible() -> bool:
	if _fleet_open or _skip_open or _transfer_open or _planet_card_body != "":
		return false
	return not _dock_target_craft().is_empty() or not _dock_active_assembly().is_empty()


func _dock_card_rect() -> Rect2:
	if phone:
		return Rect2(plot_rect.position.x + 8.0, plot_rect.position.y + 14.0, plot_rect.size.x - 16.0, 168.0)
	return Rect2(plot_rect.position.x + 16.0, plot_rect.position.y + 16.0, 400.0, 172.0)


func _dock_now() -> float:
	if session != null and "time" in session:
		return float(session.time)
	return _skip_now()


func _dock_context() -> Dictionary:
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("docking_context"):
		return game_manager.docking_context()
	var f = _get_fleet()
	var active: Dictionary = f.active_craft() if f != null else {}
	return {
		"ut": _dock_now(), "throttle": 0.0, "engines_on": false, "rcs": false,
		"autopilot_burn": false, "has_rcs": true, "rcs_fuel": true,
		"target_has_rcs": true, "target_rcs_fuel": true, "target_spin_dps": 0.0,
		"dv_available_mps": 3000.0, "engine_accel_mps2": 10.0,
		"active_id": str(active.get("id", "")),
	}


func _dock_card_controls() -> Array:
	var out: Array = []
	var r := _dock_card_rect()
	var x0: float = r.position.x + 12.0
	var w: float = r.size.x - 24.0
	var by: float = r.end.y - 52.0
	if not _dock_active_assembly().is_empty():
		var gap := 8.0
		var bw := (w - gap) * 0.5
		out.append({"id": "dock_fuel_entry", "label": "Fuel", "rect": Rect2(x0, by, bw, 44.0), "amber": true})
		out.append({"id": "dock_undock", "label": "Undock", "rect": Rect2(x0 + bw + gap, by, bw, 44.0), "amber": false})
		return out
	var phase := str(_dock_session.get("phase", ""))
	var session_live: bool = not _dock_session.is_empty() and bool(_dock_session.get("ok", true)) and phase in ["coast", "terminal", "captured"]
	if session_live:
		out.append({"id": "dock_stop", "label": "Stop", "rect": Rect2(x0, by, w, 44.0), "amber": true})
		return out
	if bool(_dock_plan.get("ok", false)):
		var gap2 := 8.0
		var bw2 := (w - gap2) * 0.5
		out.append({"id": "dock_auto", "label": "Auto Dock", "rect": Rect2(x0, by, bw2, 44.0), "amber": true})
		out.append({"id": "dock_manual", "label": "Manual", "rect": Rect2(x0 + bw2 + gap2, by, bw2, 44.0), "amber": false})
		return out
	out.append({"id": "dock_plan", "label": "Plan Dock", "rect": Rect2(x0, by, w, 44.0), "amber": true})
	return out


func _dock_plan_now() -> void:
	var f = _get_fleet()
	if f == null:
		return
	var target: Dictionary = _dock_target_craft()
	if target.is_empty():
		_dock_feedback = "Choose a target craft first."
		AudioManager.instance.play_refusal(_dock_feedback)
		_build_controls()
		queue_redraw()
		return
	var result: Dictionary = {}
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("plan_docking"):
		result = game_manager.plan_docking({"ut": _dock_now(), "target_id": str(target.get("id", "")), "active_id": f.active_id()})
	else:
		var ctx := _dock_context()
		ctx["active_id"] = f.active_id()
		ctx["target_id"] = str(target.get("id", ""))
		result = f.plan_docking({"ut": _dock_now(), "target_id": str(target.get("id", "")), "active_id": f.active_id()}, ctx)
	_dock_plan = result
	_dock_session = {}
	_dock_feedback = "Dock plan ready" if bool(result.get("ok", false)) else str(result.get("reason", "Can't dock now."))
	if not bool(result.get("ok", false)):
		AudioManager.instance.play_refusal(_dock_feedback)
	_build_controls()
	queue_redraw()


func _dock_start(mode: String) -> void:
	if not bool(_dock_plan.get("ok", false)):
		_dock_plan_now()
		if not bool(_dock_plan.get("ok", false)):
			return
	var res: Dictionary = {}
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("start_docking"):
		res = game_manager.start_docking(_dock_plan, mode)
	else:
		res = DockingScript.start_session(_dock_plan, mode)
	_dock_session = res
	if bool(res.get("ok", false)):
		_dock_feedback = "Manual docking started" if mode == "manual" else "Auto Dock started"
	else:
		_dock_feedback = str(res.get("reason", "Can't start docking."))
	_build_controls()
	queue_redraw()


func _dock_stop() -> void:
	if _dock_session.is_empty():
		return
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("abort_docking"):
		_dock_session = game_manager.abort_docking("pilot pressed Stop")
	else:
		DockingScript.abort_session(_dock_session, "pilot pressed Stop")
	_dock_feedback = str(_dock_session.get("abort_reason", "Docking aborted: pilot pressed Stop"))
	_build_controls()
	queue_redraw()


func _dock_undock() -> void:
	var f = _get_fleet()
	if f == null:
		return
	var out: Dictionary = {}
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("undock_active_assembly"):
		out = game_manager.undock_active_assembly(0.5)
	else:
		out = f.undock_assembly(f.active_id(), 0.5, {"ut": _dock_now()})
	if bool(out.get("ok", false)):
		_dock_feedback = "Undocked into %d craft" % (out.get("craft_ids", []) as Array).size()
		_dock_plan = {}
		_dock_session = {}
	else:
		_dock_feedback = str(out.get("reason", "Can't undock."))
	_build_controls()
	queue_redraw()


func _dock_fuel_entry() -> void:
	open_transfer_sheet()


# ------------------------------------------------------------ Round 27 fuel transfer

func transfer_sheet_open() -> bool:
	return _transfer_open


func fuel_transfer_active() -> bool:
	return _transfer_open and _transfer_pumping


func _transfer_rect() -> Rect2:
	if phone:
		return Rect2(32, 8, 780, 374)
	return Rect2((vp.x - 700.0) * 0.5, maxf(24.0, (vp.y - 420.0) * 0.5), 700, 420)


func _transfer_asm() -> Dictionary:
	return _dock_active_assembly()


func _transfer_ctx() -> Dictionary:
	var ctx: Dictionary = {}
	if game_manager != null and is_instance_valid(game_manager):
		if game_manager.has_method("time_skip_context"):
			ctx = game_manager.time_skip_context().duplicate(true)
		elif game_manager.has_method("docking_context"):
			ctx = game_manager.docking_context().duplicate(true)
		if game_manager.has_method("docking_context"):
			var dc: Dictionary = game_manager.docking_context()
			if not ctx.has("dv_available_mps"):
				ctx["dv_available_mps"] = float(dc.get("dv_available_mps", 0.0))
		else:
			var f = _get_fleet()
			if not ctx.has("ut"):
				ctx["ut"] = float(f.data.get("ut", 0.0)) if f != null else 0.0
	else:
		ctx["ut"] = _dock_now()
	if bool(ctx.get("fuel_transfer", false)) and not _transfer_pumping:
		# A non-pumping sheet is not an active transfer for its own preview.
		ctx["fuel_transfer"] = false
	return ctx


func _transfer_cards() -> Array:
	return FuelTransferScript.sections_info(_transfer_asm())


func _transfer_page_count() -> int:
	return maxi(1, int(ceil(float(_transfer_cards().size()) / 4.0)))


func _transfer_card_rects() -> Array:
	var out: Array = []
	var r := _transfer_rect()
	var w: float = r.size.x - 24.0
	var x0: float = r.position.x + 12.0
	var yc: float = r.position.y + 8.0 + 56.0
	var gap := 6.0
	var cw: float = (w - gap) * 0.5
	var ch := 54.0
	var cards: Array = _transfer_cards()
	_transfer_page = clampi(_transfer_page, 0, _transfer_page_count() - 1)
	for slot in 4:
		var idx: int = _transfer_page * 4 + slot
		if idx >= cards.size():
			break
		var col: int = slot % 2
		var row: int = slot / 2
		out.append({"index": idx, "rect": Rect2(x0 + float(col) * (cw + gap), yc + float(row) * (ch + gap), cw, ch)})
	return out


func _transfer_mode_y() -> float:
	return _transfer_rect().position.y + 8.0 + 56.0 + 2.0 * 54.0 + 6.0 + 6.0


func _transfer_controls() -> Array:
	var out: Array = []
	if not _transfer_open:
		return out
	var r := _transfer_rect()
	var x0: float = r.position.x + 12.0
	var w: float = r.size.x - 24.0
	for raw in _transfer_card_rects():
		var c: Dictionary = raw
		out.append({"id": "transfer_section_%d" % int(c["index"]), "rect": c["rect"], "section": int(c["index"])})
	if _transfer_page_count() > 1:
		out.append({"id": "transfer_prev", "rect": Rect2(r.end.x - 12.0 - 96.0, r.position.y + 8.0, 44, 44)})
		out.append({"id": "transfer_next", "rect": Rect2(r.end.x - 12.0 - 46.0, r.position.y + 8.0, 44, 44)})
	var my: float = _transfer_mode_y()
	var gap := 8.0
	var bw: float = (w - gap * 2.0) / 3.0
	for i in 3:
		var id: String = ["transfer_mode_fill", "transfer_mode_half", "transfer_mode_custom"][i]
		out.append({"id": id, "rect": Rect2(x0 + float(i) * (bw + gap), my, bw, 44)})
	var by: float = r.end.y - 52.0
	var half: float = (w - 8.0) * 0.5
	out.append({"id": "transfer_later", "rect": Rect2(x0, by, half, 44)})
	out.append({"id": "transfer_go", "rect": Rect2(x0 + half + 8.0, by, half, 44), "amber": true})
	return out


func _layout_transfer_edit() -> void:
	var want: bool = _transfer_open and _transfer_mode == "custom" and not _transfer_pumping
	if not want:
		if _transfer_edit != null and is_instance_valid(_transfer_edit):
			_transfer_edit.visible = false
		return
	if _transfer_edit == null or not is_instance_valid(_transfer_edit):
		_transfer_edit = LineEdit.new()
		_transfer_edit.name = "TransferCustomEdit"
		_transfer_edit.max_length = 9
		_transfer_edit.placeholder_text = "Amount in kg"
		_transfer_edit.text_changed.connect(_on_transfer_edit_changed)
		add_child(_transfer_edit)
	var r := _transfer_rect()
	_transfer_edit.position = Vector2(r.position.x + 12.0, _transfer_mode_y() + 48.0)
	_transfer_edit.size = Vector2(200.0, 44.0)
	_transfer_edit.visible = true


func _on_transfer_edit_changed(text: String) -> void:
	var clean := text.strip_edges().replace(",", "")
	_transfer_custom_kg = float(clean) if clean.is_valid_float() else 0.0
	_transfer_mode = "custom"
	_refresh_transfer_preview()
	queue_redraw()


func _refresh_transfer_preview() -> void:
	var asm: Dictionary = _transfer_asm()
	if asm.is_empty():
		_transfer_plan = {"ok": false, "reason": "Can't transfer: no docked assembly."}
		return
	var ctx: Dictionary = _transfer_ctx()
	ctx["pumping"] = false
	_transfer_plan = FuelTransferScript.preview(asm, _transfer_receiver, _transfer_mode, _transfer_custom_kg, ctx)


func open_transfer_sheet() -> void:
	var f = _get_fleet()
	if f == null:
		return
	var asm: Dictionary = _transfer_asm()
	if asm.is_empty():
		_dock_feedback = "Can't transfer: no docked assembly."
		return
	_fleet_open = false
	_skip_open = false
	_transfer_open = true
	_transfer_pumping = false
	_transfer_pump_t = 0.0
	_transfer_pump_plan = {}
	_transfer_feedback = ""
	_transfer_mode = "fill"
	_transfer_custom_kg = 0.0
	_transfer_page = 0
	var cards: Array = _transfer_cards()
	_transfer_receiver = 0
	for raw in cards:
		var c: Dictionary = raw
		if bool(c.get("fuel_owner", true)) and float(c.get("cur", 0.0)) < float(c.get("max", 0.0)) - 1e-6:
			_transfer_receiver = int(c.get("index", 0))
			break
	_refresh_transfer_preview()
	_build_controls()
	queue_redraw()


func close_transfer_sheet() -> void:
	# Closing or leaving before the 2 s pump ends cancels with no fuel moved.
	if _transfer_pumping:
		AudioManager.instance.play_event("transfer.pump_stop")
	_transfer_open = false
	_transfer_pumping = false
	_transfer_pump_t = 0.0
	_transfer_pump_plan = {}
	_transfer_plan = {}
	_transfer_feedback = ""
	_layout_transfer_edit()
	_build_controls()
	queue_redraw()


func _transfer_select_receiver(idx: int) -> void:
	if _transfer_pumping:
		return
	_transfer_receiver = idx
	_transfer_feedback = ""
	_refresh_transfer_preview()
	_build_controls()
	queue_redraw()


func _transfer_set_mode(mode: String) -> void:
	if _transfer_pumping:
		return
	_transfer_mode = mode if mode in ["fill", "half", "custom"] else "fill"
	_transfer_feedback = ""
	if _transfer_mode == "custom" and _transfer_custom_kg <= 0.0:
		# Start from half of the free room so the preview is useful at once.
		var asm: Dictionary = _transfer_asm()
		var ctx: Dictionary = _transfer_ctx()
		ctx["pumping"] = false
		var half_plan: Dictionary = FuelTransferScript.preview(asm, _transfer_receiver, "half", 0.0, ctx)
		if bool(half_plan.get("ok", false)):
			_transfer_custom_kg = maxf(1.0, round(float(half_plan.amount)))
	_layout_transfer_edit()
	if _transfer_mode == "custom" and _transfer_edit != null and is_instance_valid(_transfer_edit):
		_transfer_edit.text = str(int(round(_transfer_custom_kg)))
	_refresh_transfer_preview()
	_build_controls()
	queue_redraw()


func _transfer_start() -> void:
	if not _transfer_open or _transfer_pumping:
		return
	_refresh_transfer_preview()
	if not bool(_transfer_plan.get("ok", false)):
		_transfer_feedback = str(_transfer_plan.get("reason", "Can't transfer now."))
		AudioManager.instance.play_refusal(_transfer_feedback)
		_build_controls()
		queue_redraw()
		return
	_transfer_pumping = true
	_transfer_pump_t = 0.0
	_transfer_pump_plan = _transfer_plan.duplicate(true)
	AudioManager.instance.play_event("transfer.pump_start")
	_transfer_feedback = ""
	_layout_transfer_edit()
	_build_controls()
	queue_redraw()


func _transfer_tick(dt: float) -> void:
	if not _transfer_open or not _transfer_pumping:
		return
	_transfer_pump_t += maxf(0.0, dt)
	if not FuelTransferScript.pump_complete(_transfer_pump_t):
		queue_redraw()
		return
	# Commit only here, at the end of the 2 s pump.
	_transfer_pumping = false
	_transfer_pump_t = 0.0
	AudioManager.instance.play_event("transfer.pump_stop")
	var plan: Dictionary = _transfer_pump_plan
	_transfer_pump_plan = {}
	var f = _get_fleet()
	var res: Dictionary = {}
	if f != null:
		res = f.commit_transfer(plan, _transfer_ctx())
	if bool(res.get("ok", false)):
		if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("sync_live_fuel_from_fleet"):
			game_manager.sync_live_fuel_from_fleet()
		var moved: float = float(res.get("moved", 0.0))
		_transfer_open = false
		_transfer_plan = {}
		_transfer_feedback = ""
		_dock_feedback = "Fuel moved: %s kg" % FuelTransferScript.fmt_kg(moved)
	else:
		_transfer_feedback = str(res.get("reason", "Can't transfer now."))
	_refresh_transfer_preview()
	_layout_transfer_edit()
	_build_controls()
	queue_redraw()


func _draw_transfer_sheet() -> void:
	if not _transfer_open:
		return
	var r := _transfer_rect()
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.30), true)
	_box(r, T.A_HUD_RAIL, T.A_HUD_BORDER, 14)
	var x0: float = r.position.x + 12.0
	var y0: float = r.position.y + 8.0
	var w: float = r.size.x - 24.0
	_txt(TRANSFER_TITLE, x0, y0 + 26.0, 15, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.03)
	_txt(TRANSFER_QUESTION, x0, y0 + 48.0, 13, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	var cards: Array = _transfer_cards()
	for raw in _transfer_card_rects():
		var c: Dictionary = raw
		var idx: int = int(c["index"])
		var cr: Rect2 = c["rect"]
		var info: Dictionary = cards[idx] if idx < cards.size() else {}
		var sel: bool = idx == _transfer_receiver and not _transfer_pumping
		_box(cr, Color(T.A_HUD_ORANGE.r, T.A_HUD_ORANGE.g, T.A_HUD_ORANGE.b, 0.16) if sel else T.A_HUD_SURFACE, T.A_HUD_ORANGE if sel else T.A_HUD_BORDER, 10, 2 if sel else 1)
		var nm: String = str(info.get("name", "Section"))
		if nm.length() > 22:
			nm = nm.left(21) + "..."
		_txt(nm, cr.position.x + 10.0, cr.position.y + 18.0, 12, T.A_HUD_TEXT, true)
		if _advanced():
			_txt("%s/%s kg  %d tanks" % [FuelTransferScript.fmt_kg(float(info.get("cur", 0.0))), FuelTransferScript.fmt_kg(float(info.get("max", 0.0))), int(info.get("tank_count", 0))], cr.position.x + cr.size.x - 10.0, cr.position.y + 17.0, 10, T.A_HUD_TEXT2, true, true, HORIZONTAL_ALIGNMENT_RIGHT)
		var bar := Rect2(cr.position.x + 10.0, cr.position.y + 30.0, cr.size.x - 20.0, 10.0)
		_box(bar, Color(1, 1, 1, 0.06), T.A_HUD_BORDER, 5)
		var frac: float = clampf(float(info.get("percent", 0.0)) / 100.0, 0.0, 1.0)
		if frac > 0.001:
			_box(Rect2(bar.position.x, bar.position.y, maxf(4.0, bar.size.x * frac), bar.size.y), T.A_HUD_CYAN if not bool(info.get("fuel_owner", true)) else T.A_HUD_GREEN, T.A_HUD_CYAN if not bool(info.get("fuel_owner", true)) else T.A_HUD_GREEN, 5, 0)
		if not bool(info.get("fuel_owner", true)):
			_txt("No fuel rights", cr.position.x + 10.0, cr.position.y + 50.0, 10, T.A_HUD_TEXT2)
	var my: float = _transfer_mode_y()
	var gap := 8.0
	var bw: float = (w - gap * 2.0) / 3.0
	var labels: Array = ["Fill", "Half", "Custom"]
	var modes: Array = ["fill", "half", "custom"]
	for i in 3:
		var br := Rect2(x0 + float(i) * (bw + gap), my, bw, 44)
		var ms: bool = _transfer_mode == str(modes[i])
		_box(br, Color(T.A_HUD_ORANGE.r, T.A_HUD_ORANGE.g, T.A_HUD_ORANGE.b, 0.16) if ms else T.A_HUD_SURFACE, T.A_HUD_ORANGE if ms else T.A_HUD_BORDER, 10, 2 if ms else 1)
		_txt(str(labels[i]), br.position.x + br.size.x * 0.5, br.position.y + 27.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	var py: float = my + 48.0 + (44.0 if _transfer_mode == "custom" else 0.0) + 18.0
	if _transfer_pumping:
		var frac2: float = clampf(_transfer_pump_t / FuelTransferScript.PUMP_S, 0.0, 1.0)
		var bar2 := Rect2(x0, py - 10.0, w, 10.0)
		_box(bar2, T.A_HUD_SURFACE, T.A_HUD_BORDER, 5)
		if frac2 > 0.001:
			_box(Rect2(bar2.position.x, bar2.position.y, maxf(5.0, bar2.size.x * frac2), bar2.size.y), T.A_HUD_AMBER, T.A_HUD_AMBER, 5, 0)
		_txt("Pumping... %d%%" % int(round(frac2 * 100.0)), x0, py + 18.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	else:
		var pv: Dictionary = _transfer_plan
		if bool(pv.get("ok", false)):
			var lines: Array = pv.get("lines", [])
			if _advanced():
				_txt("Moves %s kg  ·  %s  ·  %s" % [FuelTransferScript.fmt_kg(float(pv.get("amount", 0.0))), str(pv.get("resource", "")), str(pv.get("receiver_name", ""))], x0, py, 11, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
				for li in lines.size():
					_txt(str(lines[li]), x0, py + 18.0 + float(li) * 16.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
			else:
				if lines.size() <= 2:
					for li in lines.size():
						_txt(str(lines[li]), x0, py + float(li) * 16.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
				else:
					_txt(str(pv.get("preview_text", "")), x0, py, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		else:
			var msg := str(pv.get("reason", "Choose an amount to transfer.")) if not pv.is_empty() else "Choose an amount to transfer."
			_txt(msg, x0, py, 12, T.A_HUD_ORANGE if _transfer_feedback != "" or (not pv.is_empty()) else T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	var fb := _transfer_feedback
	if fb != "" and not _transfer_pumping:
		_txt(fb, x0, py + 34.0, 11, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	var by: float = r.end.y - 52.0
	var half: float = (w - 8.0) * 0.5
	var c0 := Rect2(x0, by, half, 44)
	var c1 := Rect2(x0 + half + 8.0, by, half, 44)
	_box(c0, T.A_HUD_SURFACE, T.A_HUD_BORDER, 10)
	_txt("Later", c0.position.x + c0.size.x * 0.5, c0.position.y + 27.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	_box(c1, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 10, 0)
	_txt("Pumping" if _transfer_pumping else "Transfer", c1.position.x + c1.size.x * 0.5, c1.position.y + 27.0, 13, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	if _transfer_page_count() > 1:
		for item in [["transfer_prev", "<", r.end.x - 12.0 - 96.0], ["transfer_next", ">", r.end.x - 12.0 - 46.0]]:
			var pr := Rect2(float(item[2]), r.position.y + 8.0, 44, 44)
			_box(pr, T.A_HUD_SURFACE, T.A_HUD_BORDER, 10)
			_txt(str(item[1]), pr.position.x + pr.size.x * 0.5, pr.position.y + 27.0, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)


func transfer_controls_for_test() -> Array:
	_build_controls()
	return _transfer_controls()


func transfer_header_texts_for_test() -> Array:
	return [TRANSFER_TITLE, TRANSFER_QUESTION]


func transfer_sheet_rect_for_test() -> Rect2:
	return _transfer_rect()


func transfer_plan_for_test() -> Dictionary:
	return _transfer_plan


func transfer_feedback_text() -> String:
	return _transfer_feedback


func transfer_custom_edit_for_test() -> LineEdit:
	return _transfer_edit


func transfer_set_custom_for_test(kg: float) -> void:
	_transfer_mode = "custom"
	_transfer_custom_kg = kg
	_layout_transfer_edit()
	if _transfer_edit != null and is_instance_valid(_transfer_edit):
		_transfer_edit.text = str(int(round(kg)))
	_refresh_transfer_preview()
	_build_controls()
	queue_redraw()


func transfer_tick_for_test(dt: float) -> void:
	_transfer_tick(dt)


func transfer_state_for_test() -> Dictionary:
	return {"open": _transfer_open, "pumping": _transfer_pumping, "pump_t": _transfer_pump_t, "receiver": _transfer_receiver, "mode": _transfer_mode, "custom_kg": _transfer_custom_kg}


# ------------------------------------------------------------ Round 27 planet card

func _planet_now() -> float:
	if session != null and "time" in session:
		return float(session.time)
	return _dock_now()


func _planet_dv_available() -> float:
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("docking_context"):
		var dc: Dictionary = game_manager.docking_context()
		return float(dc.get("dv_available_mps", 0.0))
	return 6000.0


func _build_planet_card() -> void:
	var f = _get_fleet()
	if f == null:
		_planet_card = {"ok": false, "reason": "No fleet.", "texts": []}
		return
	var active: Dictionary = f.active_craft()
	if active.is_empty():
		_planet_card = {"ok": false, "reason": "No active craft.", "texts": []}
		return
	var ctx: Dictionary = {"ut": _planet_now()}
	if session != null and session.has_method("elements"):
		var el: Dictionary = session.elements()
		if bool(el.get("valid", false)):
			ctx["elements"] = el
	_planet_card = TransferPlanScript.compute(active, _planet_card_body, _planet_now(), _planet_dv_available(), ctx)


func open_planet_card(body: String) -> void:
	if body == "":
		return
	_planet_card_body = body
	_planet_feedback = ""
	_planet_path_visible = false
	_planet_path = {}
	_planet_card = {}
	_build_planet_card()
	_build_controls()
	queue_redraw()


func clear_planet_card() -> void:
	_planet_card_body = ""
	_planet_card = {}
	_planet_path = {}
	_planet_path_visible = false
	_planet_feedback = ""
	_build_controls()
	queue_redraw()


func _planet_card_visible() -> bool:
	if _planet_card_body == "" or _fleet_open or _skip_open or _transfer_open:
		return false
	return true


func _planet_card_rect() -> Rect2:
	if phone:
		return Rect2(plot_rect.position.x + 8.0, plot_rect.position.y + 8.0, plot_rect.size.x - 16.0, 236.0)
	return Rect2(plot_rect.position.x + 16.0, plot_rect.position.y + 16.0, 430.0, 244.0)


func _planet_card_controls() -> Array:
	var out: Array = []
	if not _planet_card_visible():
		return out
	var r := _planet_card_rect()
	var x0: float = r.position.x + 10.0
	var w: float = r.size.x - 20.0
	var gap := 6.0
	var bw: float = (w - gap * 2.0) / 3.0
	var by: float = r.end.y - 50.0
	out.append({"id": "planet_show_path", "label": "Show Path", "rect": Rect2(x0, by, bw, 44)})
	out.append({"id": "planet_skip_window", "label": "Skip to Window", "rect": Rect2(x0 + bw + gap, by, bw, 44), "amber": true})
	out.append({"id": "planet_clear", "label": "Clear", "rect": Rect2(x0 + 2.0 * (bw + gap), by, bw, 44)})
	return out


func _planet_show_path() -> void:
	if _planet_card_body == "":
		return
	_build_planet_card()
	if not bool(_planet_card.get("ok", false)):
		_planet_feedback = str(_planet_card.get("reason", "No path for this planet."))
		return
	_planet_path = (_planet_card.get("path", {}) as Dictionary).duplicate(true)
	_planet_path_visible = true
	_system_view = true
	_planet_feedback = "Path shown"
	_build_controls()
	queue_redraw()


func _planet_skip_window() -> void:
	if _planet_card_body == "":
		return
	var f = _get_fleet()
	if f == null:
		_planet_feedback = "Can't skip: no fleet."
		return
	_build_planet_card()
	var ut: float = _planet_now()
	var req: Dictionary = TransferPlanScript.window_request(ut, _planet_card_body)
	var result: Dictionary = {}
	_skip_running = true
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("run_time_skip"):
		result = game_manager.run_time_skip(req)
	else:
		result = f.run_time_skip(req, _skip_context())
	_skip_running = false
	if bool(result.get("ok", false)):
		_skip_summary = str(result.get("summary", ""))
		_skip_summary_detail = str(result.get("stop_message", ""))
		_planet_feedback = "Skipped to window"
		_geom_sig = ""
		_build_planet_card()
		# Keep the path data current for the new time.
		if _planet_path_visible:
			_planet_path = (_planet_card.get("path", {}) as Dictionary).duplicate(true)
	else:
		_planet_feedback = str(result.get("reason", "Can't skip now."))
	_build_controls()
	queue_redraw()


func _system_geom() -> Dictionary:
	var spec: Dictionary = TransferPlanScript.window_spec("mars")
	var r1 := float(spec.get("r1", 1.0))
	var r2 := float(spec.get("r2", 1.5))
	var max_r: float = maxf(r1, r2) * 1.12
	var sc: float = minf(orbit_rect.size.x, orbit_rect.size.y) * 0.44 / maxf(max_r, 1.0)
	var center: Vector2 = orbit_rect.get_center()
	var phase: float = deg_to_rad(TransferPlanScript.TimeSkipScript.window_phase_deg(spec, _planet_now()))
	return {"spec": spec, "r1": r1, "r2": r2, "scale": sc, "center": center, "phase": phase}


func _system_screen(world: Vector2) -> Vector2:
	var sg: Dictionary = _system_geom()
	var c: Vector2 = sg["center"]
	var sc: float = float(sg["scale"])
	return Vector2(c.x + world.x * sc, c.y - world.y * sc)


func _planet_markers() -> Array:
	var sg: Dictionary = _system_geom()
	var r1 := float(sg["r1"])
	var r2 := float(sg["r2"])
	var earth_pos: Vector2 = _system_screen(Vector2(r1, 0.0))
	var mars_pos: Vector2 = _system_screen(Vector2(r2, 0.0).rotated(float(sg["phase"])))
	var rad: float = 11.0 if phone else 12.0
	return [
		{"id": "planet_earth", "body": "earth", "name": "Earth", "pos": earth_pos, "radius": rad, "tap_rect": Rect2(earth_pos.x - 22.0, earth_pos.y - 22.0, 44.0, 44.0)},
		{"id": "planet_mars", "body": "mars", "name": "Mars", "pos": mars_pos, "radius": rad, "tap_rect": Rect2(mars_pos.x - 22.0, mars_pos.y - 22.0, 44.0, 44.0)},
	]


func planet_marker_for_test(body: String) -> Dictionary:
	for raw in _planet_markers():
		if str((raw as Dictionary).get("body", "")) == body:
			return raw
	return {}


func planet_card_for_test() -> Dictionary:
	return _planet_card


func planet_card_controls_for_test() -> Array:
	_build_controls()
	return _planet_card_controls()


func planet_card_rect_for_test() -> Rect2:
	return _planet_card_rect()


func planet_show_path_data_for_test() -> Dictionary:
	return _planet_path


func planet_card_body_for_test() -> String:
	return _planet_card_body


func planet_path_visible_for_test() -> bool:
	return _planet_path_visible


func planet_feedback_text() -> String:
	return _planet_feedback


func planet_path_style_for_test() -> Dictionary:
	return {"color": T.A_HUD_GREEN, "width": PLANET_PATH_WIDTH, "dashed": true, "closest_color": PLANET_CLOSEST_COLOR}


func system_view_for_test() -> bool:
	return _system_view


func _draw_planet_system() -> void:
	var sg: Dictionary = _system_geom()
	var c: Vector2 = sg["center"]
	var sc: float = float(sg["scale"])
	var r1 := float(sg["r1"])
	var r2 := float(sg["r2"])
	# Orbit rings and Sun.
	for rr in [r1, r2]:
		var ring := PackedVector2Array()
		for k in 65:
			var a: float = TAU * float(k) / 64.0
			ring.append(c + Vector2(cos(a), -sin(a)) * rr * sc)
		_draw_dashed(ring, Color(1, 1, 1, 0.16), 1.0, 3.0, 4.0)
	draw_circle(c, 7.0, T.A_HUD_AMBER)
	draw_arc(c, 11.0, 0.0, TAU, 24, Color(T.A_HUD_AMBER.r, T.A_HUD_AMBER.g, T.A_HUD_AMBER.b, 0.4), 1.5, true)
	# Predicted transfer orbit: green dotted 2.5 px.
	if _planet_path_visible and not _planet_path.is_empty():
		var pts := PackedVector2Array()
		var norm: float = float(_planet_path.get("normalized_by", 1.0))
		for raw in (_planet_path.get("points", []) as Array):
			pts.append(_system_screen((raw as Vector2) * norm))
		if pts.size() >= 2:
			_draw_dashed(pts, T.A_HUD_GREEN, PLANET_PATH_WIDTH, 5.0, 4.0)
		var closest = _planet_path.get("closest", null)
		if closest is Dictionary and bool((closest as Dictionary).get("known", false)):
			var cp: Vector2 = _system_screen(((closest as Dictionary).get("point", Vector2.ZERO) as Vector2) * norm)
			var mag: Color = PLANET_CLOSEST_COLOR
			draw_circle(cp, 5.0, mag)
			draw_arc(cp, 9.0, 0.0, TAU, 20, mag, 2.0, true)
	# Planet markers 22/24 px with labels.
	for raw in _planet_markers():
		var m: Dictionary = raw
		var pos: Vector2 = m["pos"]
		var rad: float = float(m["radius"])
		var body := str(m["body"])
		var col: Color = T.A_HUD_CYAN if body == "earth" else Color(0.86, 0.42, 0.24, 1.0)
		if body == _planet_card_body:
			draw_arc(pos, rad + 4.0, 0.0, TAU, 28, T.A_HUD_ORANGE, 2.0, true)
		draw_circle(pos, rad, col)
		draw_arc(pos, rad, 0.0, TAU, 28, T.A_HUD_BORDER, 1.5, true)
		_txt(str(m["name"]), pos.x, pos.y + rad + 14.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	if _planet_card_body == "":
		_txt("Tap Mars for a transfer estimate.", c.x, orbit_rect.end.y - 10.0, 11, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_CENTER, orbit_rect.size.x)


func _draw_planet_card() -> void:
	if not _planet_card_visible():
		return
	var r := _planet_card_rect()
	_box(r, T.A_HUD_RAIL, T.A_HUD_BORDER, 12)
	var x0: float = r.position.x + 10.0
	var w: float = r.size.x - 20.0
	var y: float = r.position.y + 18.0
	var card: Dictionary = _planet_card
	if not bool(card.get("ok", false)):
		_txt(str(card.get("reason", "No estimate for this planet.")), x0, y + 8.0, 12, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	if bool(card.get("ok", false)):
		var tname := str(card.get("target_name", _planet_card_body.capitalize())).to_upper()
		_txt("TARGET: %s" % tname, x0, y, 12, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
		_txt(str(card.get("when_text", "")), x0, y + 20.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		_txt(str(card.get("leave_text", "")), x0, y + 38.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		_txt(str(card.get("arrive_text", "")), x0, y + 56.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		_txt(str(card.get("trip_text", "")), x0, y + 74.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		var fuel_col: Color = T.A_HUD_TEXT if bool(card.get("can_reach", false)) else T.A_HUD_RED
		_txt(str(card.get("fuel_text", "")), x0, y + 92.0, 11, fuel_col, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		_txt(str(card.get("estimate_label", "")), x0, y + 110.0, 10, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		var om := str(card.get("orbit_message", ""))
		if om != "":
			_txt(om, x0, y + 128.0, 11, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		elif _advanced():
			_txt("a_t %s km  ·  e %.3f  ·  T %s  ·  syn %s" % [TransferPlanScript.fmt_int(float(card.get("a_t", 0.0)) / 1000.0), float(card.get("e_t", 0.0)), TransferPlanScript.TimeSkipScript.human_time(float(card.get("t_h", 0.0))), TransferPlanScript.TimeSkipScript.human_time(float(card.get("synodic_s", 0.0)))], x0, y + 128.0, 10, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		if _planet_feedback != "":
			_txt(_planet_feedback, x0, y + 148.0, 11, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	if not bool(card.get("ok", false)):
		if _planet_feedback != "":
			_txt(_planet_feedback, x0, y + 32.0, 11, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	for raw in _planet_card_controls():
		var c: Dictionary = raw
		var br: Rect2 = c.get("rect", Rect2())
		var amber: bool = bool(c.get("amber", false))
		_box(br, T.A_HUD_ORANGE if amber else T.A_HUD_SURFACE, T.A_HUD_ORANGE if amber else T.A_HUD_BORDER, 10, 0 if amber else 1)
		_txt(str(c.get("label", "")), br.position.x + br.size.x * 0.5, br.position.y + 27.0, 11 if br.size.x < 104.0 else 12, T.A_HUD_ON_ORANGE if amber else T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_docking_card() -> void:
	if not _dock_card_visible():
		return
	var r := _dock_card_rect()
	_box(r, T.A_HUD_RAIL, T.A_HUD_BORDER, 12)
	var x0: float = r.position.x + 12.0
	var w: float = r.size.x - 24.0
	var y: float = r.position.y + 20.0
	var asm: Dictionary = _dock_active_assembly()
	var f = _get_fleet()
	if not asm.is_empty():
		_txt("DOCKED ASSEMBLY", x0, y, 12, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
		var names: Array = []
		for sec in (asm.get("sections", []) as Array):
			names.append(str((sec as Dictionary).get("name", "Section")))
		var line := ", ".join(PackedStringArray(names))
		_txt(line, x0, y + 20.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		_txt("Fuel moves only inside this docked assembly.", x0, y + 38.0, 10, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		if _dock_feedback != "":
			_txt(_dock_feedback, x0, y + 58.0, 11, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	else:
		var target: Dictionary = _dock_target_craft()
		var tn := str(target.get("name", target.get("id", "Target")))
		var phase := str(_dock_session.get("phase", ""))
		var session_live: bool = not _dock_session.is_empty() and phase in ["coast", "terminal", "captured"]
		if session_live:
			var mode_lbl := "Manual" if str(_dock_session.get("mode", "auto")) == "manual" else "Auto Dock"
			_txt("DOCKING: %s (%s)" % [tn, mode_lbl], x0, y, 12, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
			var ro: Dictionary = DockingScript.session_readouts(_dock_session)
			_txt("%s  ·  %s" % [str(ro.get("closest_pass_text", "")), str(ro.get("speed_vs_target_text", ""))], x0, y + 22.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
			_txt("%s  ·  %s  ·  %s  ·  %s" % [str(ro.get("distance_text", "")), str(ro.get("closing_text", "")), str(ro.get("offset_text", "")), str(ro.get("align_text", ""))], x0, y + 42.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
			if _dock_feedback != "":
				_txt(_dock_feedback, x0, y + 66.0, 11, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		elif bool(_dock_plan.get("ok", false)):
			var ro2: Dictionary = _dock_plan.get("readouts", {}) if _dock_plan.get("readouts", {}) is Dictionary else {}
			_txt("DOCK: %s" % tn, x0, y, 12, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
			_txt("%s  ·  %s  ·  %s" % [str(ro2.get("target_ahead_text", "")), str(ro2.get("wait_text", "")), str(ro2.get("catch_up_text", ""))], x0, y + 20.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
			_txt("%s  ·  %s  ·  %s" % [str(ro2.get("burn_text", "")), str(ro2.get("total_text", "")), str(ro2.get("trip_text", ""))], x0, y + 40.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
			_txt(str(ro2.get("dv_left_text", "")), x0, y + 60.0, 10, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
			if _advanced():
				_txt("%s  ·  %s" % [str(ro2.get("plane_text", "")), str(ro2.get("closest_pass_text", ""))], x0, y + 78.0, 10, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
			if _dock_feedback != "":
				_txt(_dock_feedback, x0, y + (94.0 if _advanced() else 82.0), 10, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
		else:
			_txt("TARGET: %s" % tn, x0, y, 12, T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
			var msg: String = _dock_feedback if _dock_feedback != "" else "Plan a dock to see speed change, wait and trip."
			_txt(msg, x0, y + 22.0, 11, T.A_HUD_ORANGE if _dock_feedback != "" else T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, w)
	var labels := {"dock_plan": "Plan Dock", "dock_auto": "Auto Dock", "dock_manual": "Manual", "dock_stop": "Stop", "dock_fuel_entry": "Fuel Transfer", "dock_undock": "Undock"}
	for raw in _dock_card_controls():
		var c: Dictionary = raw
		var br: Rect2 = c.get("rect", Rect2())
		var amber: bool = bool(c.get("amber", false))
		_box(br, T.A_HUD_ORANGE if amber else T.A_HUD_SURFACE, T.A_HUD_ORANGE if amber else T.A_HUD_BORDER, 10, 0 if amber else 1)
		_txt(str(labels.get(str(c.get("id", "")), str(c.get("label", "")))), br.position.x + br.size.x * 0.5, br.position.y + 27.0, 12, T.A_HUD_ON_ORANGE if amber else T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)


func docking_controls_for_test() -> Array:
	_build_controls()
	return _dock_card_controls()


func docking_card_rect_for_test() -> Rect2:
	return _dock_card_rect()


func docking_plan_for_test() -> Dictionary:
	return _dock_plan


func docking_session_for_test() -> Dictionary:
	return _dock_session


func docking_feedback_text() -> String:
	return _dock_feedback


func _fleet_select(craft_id: String) -> void:
	_fleet_selected_id = craft_id
	_fleet_feedback = ""
	_build_controls()
	queue_redraw()

func _cancel_rename() -> void:
	_fleet_rename_id = ""
	if _fleet_rename_edit != null and is_instance_valid(_fleet_rename_edit):
		_fleet_rename_edit.visible = false

func _start_rename() -> void:
	if _fleet_selected_id == "":
		return
	if _fleet_rename_edit == null or not is_instance_valid(_fleet_rename_edit):
		_fleet_rename_edit = LineEdit.new()
		_fleet_rename_edit.name = "FleetRenameEdit"
		_fleet_rename_edit.max_length = 32
		_fleet_rename_edit.text_submitted.connect(func(_t: String) -> void: _commit_rename())
		add_child(_fleet_rename_edit)
	_fleet_rename_id = _fleet_selected_id
	var r := _fleet_sheet_rect()
	var act_y: float = r.position.y + 8.0 + 44.0 + 44.0 + 4.0 * 44.0
	_fleet_rename_edit.position = Vector2(r.position.x + 12.0, act_y)
	_fleet_rename_edit.size = Vector2(r.size.x - 24.0 - 192.0, 44.0)
	_fleet_rename_edit.text = _get_fleet().craft_display_name(_fleet_rename_id)
	_fleet_rename_edit.visible = true
	_fleet_rename_edit.grab_focus()
	_build_controls()
	queue_redraw()

func _commit_rename() -> void:
	if _fleet_rename_id == "" or _fleet_rename_edit == null or not is_instance_valid(_fleet_rename_edit):
		return
	var ok: bool = _get_fleet().rename_craft(_fleet_rename_id, _fleet_rename_edit.text)
	_fleet_feedback = "" if ok else "Rename failed"
	_cancel_rename()
	_build_controls()
	queue_redraw()

func _fleet_do_action(action: String, arg: String = "") -> bool:
	var f = _get_fleet()
	if f == null:
		return false
	var cid: String = arg if arg != "" else _fleet_selected_id
	if cid == "" and not f.craft_list().is_empty():
		cid = str((f.craft_list()[0] as Dictionary).get("id", ""))
	match action:
		"target":
			if f.select_target(cid):
				_fleet_feedback = "Target set: " + f.craft_display_name(cid)
				_dock_plan = {}
				_dock_session = {}
				_dock_feedback = ""
				_dock_tracked_target = "__unset__"
				_build_controls()
				queue_redraw()
				return true
		"rename":
			if cid != "":
				_fleet_selected_id = cid
				_start_rename()
				return true
		"delete":
			if cid == f.active_id() and f.count() > 1:
				_fleet_feedback = "Can't delete the active craft."
				queue_redraw()
				return false
			var okd: bool = f.delete_craft(cid)
			if okd:
				_fleet_feedback = "Craft deleted"
				_fleet_selected_id = f.active_id()
				_build_controls()
				queue_redraw()
			return okd
		"clean":
			_fleet_confirm_clean = true
			_fleet_feedback = ""
			_build_controls()
			queue_redraw()
			return true
		"fly":
			if cid == "":
				return false
			if cid == f.active_id():
				_fleet_feedback = "Already flying this craft."
				queue_redraw()
				return false
			var ctx: Dictionary = game_manager._fleet_context() if game_manager != null and game_manager.has_method("_fleet_context") else {}
			var reason: String = f.fly_block_reason(cid, ctx)
			if reason != "":
				_fleet_feedback = reason
				queue_redraw()
				return false
			var ok: bool = false
			if game_manager != null and game_manager.has_method("switch_active_craft"):
				ok = bool(game_manager.switch_active_craft(cid))
			else:
				ok = f.switch_to(cid, ctx)
			if ok:
				_fleet_selected_id = cid
				_fleet_feedback = "Flying " + f.craft_display_name(cid)
			else:
				_fleet_feedback = f.fly_block_reason(cid, ctx)
			_build_controls()
			queue_redraw()
			return ok
	return false

func fleet_action(action: String, arg: String = "") -> bool:
	if action == "open":
		open_fleet_sheet()
		return true
	if action == "close":
		close_fleet_sheet()
		return true
	if action == "rename_submit":
		_commit_rename()
		return true
	return _fleet_do_action(action, arg)

func fleet_markers_for_test() -> Array:
	return _fleet_groups()

func fleet_sheet_controls_for_test() -> Array:
	return _fleet_sheet_controls()

func fleet_feedback() -> String:
	return _fleet_feedback

func fleet_set_rename_text_for_test(text: String) -> void:
	if _fleet_rename_edit != null:
		_fleet_rename_edit.text = text

func fleet_sheet_rect_for_test() -> Rect2:
	return _fleet_sheet_rect()

func planet_marker_diameter_for_test() -> float:
	return 22.0 if phone else 24.0

func fleet_debris_orbits_enabled_for_test() -> bool:
	_init_fleet_defaults()
	return _fleet_debris_orbits

func fleet_orbit_style_for_test(craft_id: String) -> Dictionary:
	var f = _get_fleet()
	if f == null:
		return {}
	var c: Dictionary = f.get_craft(craft_id)
	if c.is_empty():
		return {}
	if craft_id == f.active_id():
		return {"color": T.A_HUD_TEXT, "width": 3.0, "dashed": false, "alpha": 1.0}
	if craft_id == str(f.target().get("id", "")):
		return {"color": T.A_HUD_ORANGE, "width": 3.0, "dashed": false, "alpha": 1.0}
	if f.is_debris(c):
		return {"color": Color(0.60, 0.63, 0.68, 0.85), "width": 1.5, "dashed": true, "alpha": 0.45}
	return {"color": Color(0.35, 0.72, 1.0, 1.0), "width": 2.0, "dashed": false, "alpha": 1.0}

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
	if _open and _transfer_open and _transfer_pumping:
		_transfer_tick(delta)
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
	if not _system_view:
		_draw_fleet_orbits(g)
	_draw_plot(g)
	if not _system_view:
		_draw_fleet_markers(g)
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
	_draw_fleet_sheet()
	_draw_skip_sheet()
	_draw_docking_card()
	_draw_planet_card()
	_draw_transfer_sheet()
	_draw_skip_summary()

func _draw_plot(g: Dictionary) -> void:
	# System view: heliocentric planet markers and predicted transfer path.
	if _system_view:
		_draw_planet_system()
		return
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
	# Planet marker 22/24 px (Round 24 map marker rule).
	var br: float = 11.0 if phone else 12.0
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
	if _system_view:
		title = "SOL · PLANETS"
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
	if tr.has("fleet"):
		var fr: Rect2 = tr["fleet"]
		_box(fr, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
		var f = _get_fleet()
		_txt("Fleet (%d)" % int(f.count()) if f != null else "Fleet", fr.position.x + fr.size.x * 0.5, fr.position.y + 27.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	var sr: Rect2 = _system_toggle_rect()
	_box(sr, Color(T.A_HUD_ORANGE.r, T.A_HUD_ORANGE.g, T.A_HUD_ORANGE.b, 0.16) if _system_view else T.A_HUD_SURFACE, T.A_HUD_ORANGE if _system_view else T.A_HUD_BORDER, 12, 2 if _system_view else 1)
	_txt("Orbit" if _system_view else "System", sr.position.x + sr.size.x * 0.5, sr.position.y + 27.0, 11, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)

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
				_clear_skip_summary()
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
			_clear_skip_summary()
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

func _fleet_tap(pos: Vector2) -> bool:
	var f = _get_fleet()
	if f == null or not _fleet_open and not _fleet_show_orbits:
		pass
	if f == null:
		return false
	var groups: Array = _fleet_groups()
	var best: Dictionary = {}
	var best_d: float = 44.0
	for m in groups:
		var d: float = pos.distance_to((m as Dictionary)["pos"] as Vector2)
		if d <= best_d:
			best_d = d
			best = m
	if not best.is_empty():
		if bool(best.get("cluster", false)):
			open_fleet_sheet()
		else:
			_fleet_select(str(best.get("craft_id", "")))
			if _fleet_open:
				_build_controls()
				queue_redraw()
		return true
# Orbit-line tap priority is below planet markers.
	return false

func _fleet_orbit_tap(pos: Vector2) -> bool:
	var f = _get_fleet()
	if f == null or not _fleet_show_orbits:
		return false
	var active_id: String = f.active_id()
	var best_id: String = ""
	var best_d: float = 8.0
	for c in f.craft_list():
		if not _fleet_visible(c):
			continue
		if f.is_debris(c) and not _fleet_debris_orbits:
			continue
		var pts: PackedVector2Array = _fleet_orbit_points(c)
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var ab: Vector2 = b - a
			var t: float = clampf((pos - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
			var d: float = pos.distance_to(a + ab * t)
			if d <= best_d:
				best_d = d
				best_id = str((c as Dictionary).get("id", ""))
	if best_id != "" or (active_id == "" and best_id == ""):
		if best_id != "":
			_fleet_select(best_id)
			return true
	return false

func _tap_plot(pos: Vector2) -> void:
	_clear_skip_summary()
	if _transfer_open:
		return
	if _system_view:
		for raw in _planet_markers():
			var pm: Dictionary = raw
			if pos.distance_to(pm.get("pos", Vector2.ZERO) as Vector2) <= 22.0:
				_selected_marker = str(pm.get("id", ""))
				if str(pm.get("body", "")) != "earth":
					open_planet_card(str(pm.get("body", "")))
				queue_redraw()
				return
		return
	var now: int = Time.get_ticks_msec()
	var g: Dictionary = _compute_geometry()
	# Tap priority: fleet craft marker > planet > orbit line.
	if _fleet_tap(pos):
		return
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
	if _fleet_orbit_tap(pos):
		return
	_selected_marker = ""
	queue_redraw()

func _activate_transfer(id: String) -> void:
	if id == "transfer_later":
		close_transfer_sheet()
		return
	if id == "transfer_go":
		_transfer_start()
		return
	if id.begins_with("transfer_section_"):
		_transfer_select_receiver(int(id.substr(17)))
		return
	if id == "transfer_mode_fill":
		_transfer_set_mode("fill")
		return
	if id == "transfer_mode_half":
		_transfer_set_mode("half")
		return
	if id == "transfer_mode_custom":
		_transfer_set_mode("custom")
		return
	if id == "transfer_prev":
		_transfer_page = maxi(0, _transfer_page - 1)
		_build_controls()
		queue_redraw()
		return
	if id == "transfer_next":
		_transfer_page = mini(_transfer_page_count() - 1, _transfer_page + 1)
		_build_controls()
		queue_redraw()
		return


func _activate(id: String) -> void:
	if _transfer_open:
		if id.begins_with("transfer_"):
			_activate_transfer(id)
			return
		if id != "back":
			return
	if id == "system_toggle":
		_system_view = not _system_view
		_geom_sig = ""
		_build_controls()
		queue_redraw()
		return
	if id == "planet_show_path":
		_planet_show_path()
		return
	if id == "planet_skip_window":
		_planet_skip_window()
		return
	if id == "planet_clear":
		clear_planet_card()
		return
	if id == "fleet_toggle":
		if _fleet_open:
			close_fleet_sheet()
		else:
			open_fleet_sheet()
		return
	if id == "fleet_close":
		close_fleet_sheet()
		return
	if id == "fleet_skip":
		open_skip_sheet()
		return
	if id == "dock_plan":
		_dock_plan_now()
		return
	if id == "dock_auto":
		_dock_start("auto")
		return
	if id == "dock_manual":
		_dock_start("manual")
		return
	if id == "dock_stop":
		_dock_stop()
		return
	if id == "dock_fuel_entry":
		_dock_fuel_entry()
		return
	if id == "dock_undock":
		if _transfer_open:
			close_transfer_sheet()
		_dock_undock()
		return
	if id == "skip_close" or id == "skip_cancel":
		close_skip_sheet()
		return
	if id.begins_with("skip_target_"):
		_skip_do_target(id.substr(12))
		return
	if id == "skip_days_m10":
		_skip_adjust_days(-10.0)
		return
	if id == "skip_days_m1":
		_skip_adjust_days(-1.0)
		return
	if id == "skip_days_p1":
		_skip_adjust_days(1.0)
		return
	if id == "skip_days_p10":
		_skip_adjust_days(10.0)
		return
	if id == "skip_go":
		_skip_go()
		return
	if id == "fleet_page_prev":
		_fleet_page = maxi(0, _fleet_page - 1)
		_build_controls()
		queue_redraw()
		return
	if id == "fleet_page_next":
		_fleet_page = mini(_fleet_total_pages() - 1, _fleet_page + 1)
		_build_controls()
		queue_redraw()
		return
	if id.begins_with("fleet_chip_"):
		match id.substr(11):
			"craft":
				_fleet_show_craft = not _fleet_show_craft
			"debris":
				_fleet_show_debris = not _fleet_show_debris
			"orbits":
				_fleet_show_orbits = not _fleet_show_orbits
		_fleet_page = 0
		_build_controls()
		queue_redraw()
		return
	if id.begins_with("fleet_row_"):
		_fleet_select(id.substr(10))
		return
	if id.begins_with("fleet_action_"):
		_fleet_do_action(id.substr(13))
		return
	if id == "fleet_clean_debris":
		_fleet_do_action("clean")
		return
	if id == "fleet_clean_cancel":
		_fleet_confirm_clean = false
		_build_controls()
		queue_redraw()
		return
	if id == "fleet_clean_confirm":
		var removed: int = _get_fleet().clean_debris() if _get_fleet() != null else 0
		_fleet_confirm_clean = false
		_fleet_feedback = "Removed %d debris" % removed
		_fleet_selected_id = _get_fleet().active_id() if _get_fleet() != null else ""
		_build_controls()
		queue_redraw()
		return
	if id == "fleet_rename_save":
		_commit_rename()
		return
	if id == "fleet_rename_cancel":
		_cancel_rename()
		_build_controls()
		queue_redraw()
		return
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
