extends Control
## Round 20 flight HUD (layer 10). Custom drawn: one sans family, fixed zones,
## 76% surface, 1 px white 10% edge, radius 12, no shadow/blur/glow.
## All state comes from HUDController; this control only presents and routes taps.

const T = preload("res://scripts/ui_tokens.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")

## Round 42: the RCS row is its own cached control so the parent HUD redraw
## does not pay for it when the row text has not changed.
class RcsRow extends Control:
	const Tokens = preload("res://scripts/ui_tokens.gd")
	var label_text: String = ""
	var label_color: Color = Color.WHITE
	var _style: StyleBoxFlat = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func set_row(text: String, color: Color) -> void:
		if text == label_text and color == label_color:
			return
		label_text = text
		label_color = color
		queue_redraw()

	func _draw() -> void:
		if label_text == "" or size.x < 1.0:
			return
		if _style == null:
			_style = StyleBoxFlat.new()
			_style.bg_color = Tokens.A_HUD_SURFACE
			_style.border_color = Tokens.A_HUD_BORDER
			_style.set_border_width_all(1)
			_style.set_corner_radius_all(6)
			_style.anti_aliasing = true
		draw_style_box(_style, Rect2(Vector2.ZERO, size))
		Tokens.a_hud_draw(self, Vector2(8.0, size.y * 0.5 + 4.0), label_text, 12, label_color, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.03)

var hud = null
var vp: Vector2 = Vector2(844, 390)
var phone: bool = true
var zones: Dictionary = {}
var rcs_rect: Rect2 = Rect2()
var rcs_row: RcsRow = null
var controls: Array = []
var text_items: Array = []
var _typed_text: Array = []
var _record_text: bool = true
var draw_count: int = 0
var _drag_throttle: bool = false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	clip_contents = false

var _layout_safe: Rect2 = Rect2()
var _safe_cache_vp: Vector2 = Vector2.ZERO
var _safe_cache_rev: int = -1
var _safe_cache_rect: Rect2 = Rect2()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_rcs_row()

func _ensure_rcs_row() -> void:
	if rcs_row != null and is_instance_valid(rcs_row):
		return
	rcs_row = RcsRow.new()
	rcs_row.position = rcs_rect.position
	rcs_row.size = rcs_rect.size
	add_child(rcs_row)

func apply_layout(p: Vector2) -> void:
	vp = p if p.x >= 100.0 and p.y >= 100.0 else Vector2(844, 390)
	phone = vp.x <= 980.0 or vp.y <= 560.0
	var safe_rev: int = SafeArea.current_revision()
	if _safe_cache_vp != vp or _safe_cache_rev != safe_rev or _safe_cache_rect.size.x <= 1.0:
		_safe_cache_rect = SafeArea.for_viewport(vp)
		_safe_cache_vp = vp
		_safe_cache_rev = safe_rev
	var safe_cur: Rect2 = _safe_cache_rect
	_layout_safe = safe_cur
	var rail_x: float = (safe_cur.end.x - 60.0) if phone else safe_cur.end.x - 84.0
	var stage_x: float = (rail_x - 80.0) if phone else rail_x - 340.0
	var clear: Rect2
	if phone:
		# Round 31: keep every HUD card clear of the phone touch controls.
		# Top-left card sits between the phase pill and the Pause/More row.
		clear = Rect2(maxf(340.0, safe_cur.position.x + 8.0), maxf(167.0, safe_cur.position.y + 159.0), 142, 103)
	else:
		clear = Rect2(320, 154, maxf(320.0, rail_x - 36.0 - 320.0), 406)
	if phone:
		var lx: float = maxf(44.0, safe_cur.position.x)
		var ty: float = safe_cur.position.y
		var ps: float = minf(vp.x / 874.0, vp.y / 402.0)
		var pad_x: float = clampf(500.0 * ps + safe_cur.position.x - (vp.x - safe_cur.end.x), safe_cur.position.x, maxf(safe_cur.position.x, safe_cur.end.x - maxf(88.0, 150.0 * ps)))
		var thr_x: float = clampf(pad_x - 10.0 - 224.0, lx, maxf(lx, safe_cur.end.x - 224.0))
		zones = {
			"safe": Rect2(lx, ty, maxf(300.0, safe_cur.size.x - maxf(0.0, lx - safe_cur.position.x)), safe_cur.size.y),
			"top": Rect2(lx, ty + 2.0, maxf(300.0, safe_cur.size.x - 16.0), 32),
			"clear": clear,
			"telemetry": Rect2(lx, ty + 50.0, 200, 88),
			"advanced": Rect2(lx, ty + 50.0, 200, 112),
			"throttle": Rect2(thr_x, ty + 124.0, 224, 48),
			"stage": Rect2(stage_x, ty + 232.0, 64, 64),
			"rail": Rect2(rail_x, ty + 120.0, 44, 104),
		}
	else:
		var wl: float = safe_cur.position.x + 24.0
		var wtop: float = safe_cur.position.y
		var wbot: float = safe_cur.end.y
		var wtx: float = maxf(stage_x - 408.0, safe_cur.position.x + 384.0)
		var wtw: float = maxf(280.0, stage_x - 8.0 - wtx)
		zones = {
			"safe": Rect2(wl, wtop + 16.0, maxf(300.0, safe_cur.size.x - 48.0), maxf(200.0, safe_cur.size.y - 32.0)),
			"top": Rect2(wl, wtop + 16.0, maxf(300.0, safe_cur.size.x - 48.0), 48),
			"clear": clear,
			"telemetry": Rect2(wl, wbot - 130.0, 264, 110),
			"advanced": Rect2(wl, wbot - 220.0, 276, 200),
			"throttle": Rect2(wtx, wbot - 92.0, wtw, 72),
			"stage": Rect2(stage_x, wbot - 108.0, 72, 72),
			"rail": Rect2(rail_x, wtop + 220.0, 60, 120),
		}
	# Round 42 RCS row: independent strip, clear of all old cards and text.
	if phone:
		# Round 49: 12 px label needs an 18 px strip. Keep it under the top-right
		# button cluster, clear of the top badge and the telemetry card.
		rcs_rect = Rect2(maxf(safe_cur.position.x, safe_cur.end.x - 16.0 - 200.0), safe_cur.position.y + 50.0, 200, 18)
	else:
		rcs_rect = Rect2(safe_cur.position.x + 24.0, safe_cur.position.y + 104.0, 276, 24)
	zones["rcs"] = rcs_rect
	_ensure_rcs_row()
	rcs_row.position = rcs_rect.position
	rcs_row.size = rcs_rect.size
	_build_controls()
	queue_redraw()

func _next_rect() -> Rect2:
	if phone:
		var sr: Rect2 = _layout_safe if _layout_safe.size.x > 1.0 else SafeArea.for_viewport(vp)
		var w: float = minf(300.0, sr.size.x - 16.0)
		return Rect2(sr.position.x + (sr.size.x - w) * 0.5, maxf(50.0, sr.position.y + 42.0), w, 30)
	var wr: Rect2 = _layout_safe if _layout_safe.size.x > 1.0 else SafeArea.for_viewport(vp)
	return Rect2(wr.position.x + (wr.size.x - 340.0) * 0.5, wr.position.y + 72.0, 340, 36)

func _message_rect(h_two: bool = false) -> Rect2:
	var w: float = 320.0 if phone else 380.0
	var h: float = (52.0 if h_two else 34.0) if phone else (50.0 if h_two else 36.0)
	var y: float = 83.0 if phone else 114.0
	if h_two and phone:
		y = 66.0
	elif h_two and not phone:
		y = 100.0
	if phone:
		var sr: Rect2 = _layout_safe if _layout_safe.size.x > 1.0 else SafeArea.for_viewport(vp)
		w = minf(w, sr.size.x - 16.0)
		y = maxf(y, sr.position.y + 58.0)
		return Rect2(sr.position.x + (sr.size.x - w) * 0.5, y, w, h)
	var wr2: Rect2 = _layout_safe if _layout_safe.size.x > 1.0 else SafeArea.for_viewport(vp)
	y = maxf(y, wr2.position.y + 20.0)
	return Rect2(wr2.position.x + (wr2.size.x - w) * 0.5, wr2.position.y + y, w, h)

func _top_rects() -> Dictionary:
	var out := {}
	if phone:
		var sr: Rect2 = _layout_safe if _layout_safe.size.x > 1.0 else SafeArea.for_viewport(vp)
		var lx: float = maxf(44.0, sr.position.x)
		var ty: float = sr.position.y + 2.0
		var pause_r := Rect2(sr.end.x - 16.0 - 44.0, ty, 44, 44)
		var warp_r := Rect2(pause_r.position.x - 8.0 - 44.0, ty, 44, 44)
		var auto_r := Rect2(warp_r.position.x - 8.0 - 52.0, ty, 52, 44)
		out = {
			"phase": Rect2(lx, ty + 6.0, 190, 32),
			"clock": Rect2(sr.position.x + (sr.size.x - 96.0) * 0.5, ty + 6.0, 96, 32),
			"auto": auto_r, "auto_v": Rect2(auto_r.position.x, ty + 8.0, 52, 28),
			"warp": warp_r, "warp_v": Rect2(warp_r.position.x, ty + 6.0, 44, 32),
			"pause": pause_r, "pause_v": pause_r,
		}
	else:
		var ws: Rect2 = _layout_safe if _layout_safe.size.x > 1.0 else SafeArea.for_viewport(vp)
		var wy: float = ws.position.y + 6.0
		var pause_h := Rect2(ws.end.x - 24.0 - 44.0, wy, 44, 44)
		var warp_h := Rect2(pause_h.position.x - 8.0 - 44.0, wy, 44, 44)
		var auto_h := Rect2(warp_h.position.x - 8.0 - 64.0, wy, 64, 44)
		out = {
			"phase": Rect2(ws.position.x + 24.0, ws.position.y + 20.0, 250, 48),
			"clock": Rect2(ws.position.x + (ws.size.x - 120.0) * 0.5, ws.position.y + 20.0, 120, 48),
			"auto": auto_h, "auto_v": Rect2(auto_h.position.x, wy + 14.0, 64, 32),
			"warp": warp_h, "warp_v": Rect2(warp_h.position.x + 4.0, wy + 14.0, 36, 32),
			"pause": pause_h, "pause_v": pause_h,
		}
	return out

func _build_controls() -> void:
	PerfFlightCounters.add_alloc("hud_draw", 1)
	controls.clear()
	if hud == null:
		return
	var top := _top_rects()
	zones["top_rects"] = top
	var countdown: bool = hud.countdown_active()
	var docking: bool = bool(hud.dock_state().get("active", false))
	if not countdown:
		controls.append({"id": "auto", "rect": top["auto"], "kind": "hit"})
		controls.append({"id": "warp", "rect": top["warp"], "kind": "hit"})
	if not hud.hide_pause():
		controls.append({"id": "pause", "rect": top["pause"], "kind": "hit"})
	if countdown:
		var hold_sr: Rect2 = (_layout_safe if _layout_safe.size.x > 1.0 else SafeArea.for_viewport(vp)) if phone else Rect2()
		var hold_r := Rect2(((vp.x * 0.5) + 78.0) if not phone else clampf((hold_sr.position.x + hold_sr.size.x * 0.5) + 38.0, hold_sr.position.x, hold_sr.end.x - 72.0), 62 if phone else 118, 72, 44)
		controls.append({"id": "hold", "rect": hold_r, "kind": "hit"})
		return
	if docking:
		var dock_size: float = 64.0 if phone else 72.0
		var dkey := Rect2(zones["stage"].position.x, maxf(zones["stage"].end.y, zones["safe"].end.y - 84.0), 64, 64) if phone else Rect2(zones["stage"].position, Vector2(dock_size, dock_size))
		controls.append({"id": "dock", "rect": dkey, "kind": "hit", "disabled": not bool(hud.dock_state().get("all_green", false))})
	else:
		var na: String = str(hud.next_action_text())
		if na != "":
			var nr := _next_rect()
			controls.append({"id": "next_action", "rect": Rect2(nr.position.x - 8.0, nr.position.y - 7.0, nr.size.x + 16.0, 44), "kind": "hit"})
		if hud.is_stage_armed():
			controls.append({"id": "stage", "rect": zones["stage"], "kind": "hit"})
	# Rail: CAM, and DATA only in Advanced. Round 48 removes the MAP control.
	var rail: Rect2 = zones["rail"]
	var map_r := Rect2(rail.position.x, rail.position.y, 44, 48) if phone else Rect2(rail.position.x, rail.position.y, 52, 56)
	var cam_y: float = rail.position.y
	var cam_r := Rect2(map_r.position.x, cam_y, map_r.size.x, map_r.size.y)
	controls.append({"id": "cam", "rect": cam_r, "kind": "hit"})
	if hud.is_advanced():
		var data_y: float = cam_y + cam_r.size.y + 8.0
		controls.append({"id": "data", "rect": Rect2(map_r.position.x, data_y, map_r.size.x, map_r.size.y), "kind": "hit"})
	# Throttle track: 44 px hit height.
	var tr: Rect2 = zones["throttle"]
	var th := Rect2(tr.position.x, tr.position.y + (2.0 if phone else 8.0), tr.size.x, 44.0)
	controls.append({"id": "throttle", "rect": th, "kind": "hit"})
	if hud.autopilot_popover_open:
		var pop := _popover_rect()
		controls.append({"id": "ap_close", "rect": pop, "kind": "hit"})
		var manual_r := Rect2(pop.position.x + 12, pop.end.y - 50.0, pop.size.x - 24.0, 44.0)
		controls.append({"id": "ap_manual", "rect": manual_r, "kind": "hit"})

func _popover_rect() -> Rect2:
	if phone:
		var sr: Rect2 = SafeArea.for_viewport(vp)
		return Rect2(sr.end.x - 8.0 - 232.0, sr.position.y + 48.0, minf(232.0, sr.size.x - 16.0), 88)
	var wr3: Rect2 = SafeArea.for_viewport(vp)
	return Rect2(wr3.end.x - 24.0 - 232.0, wr3.position.y + 66.0, 232, 88)

func _box(r: Rect2, bg: Color = T.A_HUD_SURFACE, border: Color = T.A_HUD_BORDER, radius: int = T.A_HUD_RADIUS, bw: int = 1) -> void:
	PerfFlightCounters.add_alloc("hud_draw", 1)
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
	if _record_text:
		var w: float = T.a_hud_text_width(text, px, strong, tabular, tracking)
		var rx := x
		if align == HORIZONTAL_ALIGNMENT_CENTER:
			rx = x - w * 0.5 if width < 0.0 else x
		elif align == HORIZONTAL_ALIGNMENT_RIGHT:
			rx = x - w if width < 0.0 else x
		text_items.append({"text": text, "px": px, "color": color, "rect": Rect2(rx, baseline - float(px), w, float(px) * 1.2)})

func _type_sizes() -> Array:
	return T.A_HUD_PHONE if phone else T.A_HUD_DESKTOP

func _draw() -> void:
	var _pf_t0 := PerfFlightCounters.start()
	draw_count += 1
	text_items.clear()
	_typed_text.clear()
	if hud == null:
		PerfFlightCounters.add_usec("hud_draw", _pf_t0)
		return
	_build_controls()
	var ts: Array = _type_sizes()
	var label_px: int = ts[0]
	var small_px: int = ts[1]
	var body_px: int = ts[2]
	var value_px: int = ts[3]
	var large_px: int = ts[4]
	var hero_px: int = ts[5]
	# Top and bottom scrims: flat bands, 62% to 0, no texture/screen read.
	_scrim(true)
	_scrim(false)
	_draw_top(ts)
	if hud.countdown_active():
		_draw_countdown(ts)
	elif hud.liftoff_flash() > 0.0:
		_draw_liftoff(ts)
	else:
		var docking: bool = bool(hud.dock_state().get("active", false))
		if docking:
			_draw_docking(ts)
		else:
			_draw_next(ts)
			_draw_simple_status(ts)
		_draw_telemetry(ts)
		_draw_rcs(ts)
		_draw_throttle(ts)
		if hud.is_stage_armed():
			_draw_stage_key(ts)
		elif docking:
			_draw_dock_key(ts)
		_draw_rail(ts)
	if hud.autopilot_popover_open and not hud.countdown_active():
		_draw_popover(ts)
	# Data drawer (Advanced only), on top of HUD.
	if hud.is_advanced() and hud.data_drawer_open and not hud.countdown_active():
		_draw_data_drawer(ts)
	PerfFlightCounters.add_usec("hud_draw", _pf_t0)

func _scrim(top: bool) -> void:
	var px: float = T.A_HUD_SCRIM_PX
	var y0: float = 0.0 if top else vp.y - px
	for i in 8:
		var a: float = T.A_HUD_SCRIM_ALPHA * (1.0 - float(i) / 8.0)
		if not top:
			a = T.A_HUD_SCRIM_ALPHA * (float(i) / 8.0)
		draw_rect(Rect2(0, y0 + float(i) * px / 8.0, vp.x, px / 8.0 + 0.5), Color(0, 0, 0, a), true)

func _draw_top(ts: Array) -> void:
	var top: Dictionary = zones["top_rects"]
	var label_px: int = ts[0]
	var body_px: int = ts[2]
	var phase_r: Rect2 = top["phase"]
	var badge: String = str(hud.phase_badge())
	var phase_col: Color = T.A_HUD_CYAN
	if badge == "ASCENT" or badge == "PRE-LAUNCH":
		phase_col = T.A_HUD_ORANGE
	elif badge == "DESCENT" or badge == "DOCKING":
		phase_col = T.A_HUD_AMBER
	var dot := Vector2(phase_r.position.x + 12.0, phase_r.position.y + phase_r.size.y * 0.5)
	draw_circle(dot, 3.0, phase_col)
	var tx: float = dot.x + 10.0
	var tw: float = T.a_hud_text_width(badge, label_px, true, false, 0.06)
	var pill := Rect2(phase_r.position.x, phase_r.position.y, minf(phase_r.size.x, tw + 34.0), phase_r.size.y)
	_box(pill, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	_txt(badge, tx, pill.position.y + pill.size.y * 0.5 + 4.0, label_px, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
	# One clock (hidden while the countdown hero shows the clock).
	if not hud.countdown_active():
		var cr: Rect2 = top["clock"]
		var clock: String = str(hud.clock_text())
		_box(cr, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
		_txt(clock, cr.position.x + cr.size.x * 0.5, cr.position.y + cr.size.y * 0.5 + 5.0, body_px, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_CENTER)
	# Right cluster: AUTO, warp, pause.
	if not hud.countdown_active():
		var auto_h: Rect2 = top["auto"]
		var auto_v: Rect2 = top["auto_v"]
		var on: bool = hud.autopilot_on()
		var acol: Color = T.A_HUD_GREEN if on else T.A_HUD_ORANGE
		_box(auto_v, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
		draw_circle(Vector2(auto_v.position.x + 10.0, auto_v.position.y + auto_v.size.y * 0.5), 3.0, acol)
		_txt("AUTO" if on else "MANUAL", auto_v.position.x + auto_v.size.x * 0.5 + 4.0, auto_v.position.y + auto_v.size.y * 0.5 + 4.0, label_px, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.04)
		var warp_h: Rect2 = top["warp"]
		var warp_v: Rect2 = top["warp_v"]
		_box(warp_v, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
		_txt(str(hud.warp_label()), warp_v.position.x + warp_v.size.x * 0.5, warp_v.position.y + warp_v.size.y * 0.5 + 4.0, label_px, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_CENTER)
	var pause_h: Rect2 = top["pause"]
	var pause_v: Rect2 = top["pause_v"]
	_box(pause_v, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	var pc := pause_v.get_center()
	draw_line(Vector2(pc.x - 6, pc.y - 5), Vector2(pc.x - 6, pc.y + 5), T.A_HUD_TEXT, 2.0, true)
	draw_line(Vector2(pc.x + 6, pc.y - 5), Vector2(pc.x + 6, pc.y + 5), T.A_HUD_TEXT, 2.0, true)

func _draw_next(ts: Array) -> void:
	var na: String = str(hud.next_action_text())
	if na == "":
		return
	var body_px: int = ts[2]
	var r: Rect2 = _next_rect()
	_box(r, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 999, 0)
	var chev := Vector2(r.position.x + 14.0, r.position.y + r.size.y * 0.5)
	draw_line(chev + Vector2(-2, -4), chev + Vector2(2, 0), T.A_HUD_ON_ORANGE, 2.0, true)
	draw_line(chev + Vector2(2, 0), chev + Vector2(-2, 4), T.A_HUD_ON_ORANGE, 2.0, true)
	_txt(na, r.position.x + r.size.x * 0.5 + 6.0, r.position.y + r.size.y * 0.5 + 5.0, body_px, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_simple_status(ts: Array) -> void:
	if hud == null or not hud.is_simple():
		return
	var msg: String = str(hud.simple_status_text())
	if msg == "":
		return
	var label_px: int = ts[0]
	var small_px: int = ts[1]
	var r: Rect2 = _message_rect(false)
	_box(r, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	_txt(msg, r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5 + 4.0, label_px if phone else small_px, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_countdown(ts: Array) -> void:
	var hero_px: int = ts[5]
	var label_px: int = ts[0]
	var rem: float = hud.countdown_remaining()
	var sec := int(ceil(maxf(0.0, rem)))
	var text := "T-%02d:%02d" % [sec / 60, sec % 60]
	var col: Color = T.A_HUD_ORANGE if rem <= 3.0 else T.A_HUD_TEXT
	var hero_y: float = 102.0 if phone else 166.0
	var hero_x: float = vp.x * 0.5 - 44.0 if phone else vp.x * 0.5 - 60.0
	_txt(text, hero_x, hero_y, hero_px, col, true, true, HORIZONTAL_ALIGNMENT_CENTER)
	var hr := Rect2((vp.x * 0.5) + 78.0, 62 if phone else 118, 72, 44)
	var held: bool = hud.countdown_held()
	_box(hr, T.A_HUD_ORANGE if held else T.A_HUD_SURFACE, T.A_HUD_ORANGE if held else T.A_HUD_BORDER, 12, 1)
	_txt("HOLD", hr.position.x + hr.size.x * 0.5, hr.position.y + hr.size.y * 0.5 + 5.0, label_px, T.A_HUD_ON_ORANGE if held else T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.06)
	# Round 39 defect 3: the countdown status sits in a pill on the top-left rail,
	# never over the rocket column in the middle of the screen.
	var line := "LAUNCH HELD" if held else "AUTOMATIC LAUNCH"
	var lr: Rect2 = countdown_label_rect(label_px, held)
	_box(lr, T.A_HUD_SURFACE, T.A_HUD_ORANGE if held else T.A_HUD_BORDER, 12, 1)
	_txt(line, lr.position.x + 12.0, lr.position.y + lr.size.y * 0.5 + 4.0, label_px, T.A_HUD_ORANGE if held else T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.08)

## Round 39: countdown status pill rect (top-left rail, clear of the rocket).
func countdown_label_rect(label_px: int = 0, held: bool = false) -> Rect2:
	var px: int = label_px if label_px > 0 else int(_type_sizes()[0])
	var line := "LAUNCH HELD" if held else "AUTOMATIC LAUNCH"
	var tw: float = T.a_hud_text_width(line, px, true, false, 0.08)
	if phone:
		return Rect2(44.0, 58.0, tw + 24.0, 30.0)
	return Rect2(24.0, 76.0, tw + 24.0, 30.0)

func _draw_liftoff(ts: Array) -> void:
	var hero_px: int = ts[5]
	_txt("LIFTOFF", vp.x * 0.5, 102.0 if phone else 166.0, hero_px, T.A_HUD_GREEN, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.06)

func _draw_telemetry(ts: Array) -> void:
	var label_px: int = ts[0]
	var small_px: int = ts[1]
	var body_px: int = ts[2]
	var value_px: int = ts[3]
	var large_px: int = ts[4]
	var d: Dictionary = hud.telemetry()
	var landing: bool = hud.landing_active()
	if hud.is_advanced():
		var ar: Rect2 = zones["advanced"]
		_box(ar, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
		var x0: float = ar.position.x + 10.0
		var y0: float = ar.position.y + 8.0
		var alt_txt: String = str(d.get("alt_text", "0 m"))
		var spd_txt: String = str(d.get("speed_text", "0 m/s"))
		var rows: Array = [
			["V/S", str(d.get("vs_text", "0 m/s")), "TWR", str(d.get("twr_text", "1.00"))],
			["AP", str(d.get("ap_text", "--")), "PE", str(d.get("pe_text", "--"))],
			["Q", str(d.get("q_text", "0 kPa")), "MASS", str(d.get("mass_text", "0 t"))],
			["STAGE", "%d/%d" % [int(d.get("stage_index", 1)), int(d.get("stage_total", 2))], "STACK", str(d.get("stage_name", "STACK"))],
		]
		if phone:
			# Round 31 compact phone card: fits above the touch Pause/More row.
			_txt("ALTITUDE", x0, y0 + 10.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
			_txt("SPEED", x0 + 98.0, y0 + 10.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
			_txt(alt_txt, x0, y0 + 27.0, body_px, T.A_HUD_TEXT, true, true)
			_txt(spd_txt, x0 + 98.0, y0 + 27.0, body_px, T.A_HUD_TEXT, true, true)
			var ry: float = y0 + 44.0
			for row in rows:
				_txt(str(row[0]), x0, ry, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
				_txt(str(row[1]), x0 + 28.0, ry, small_px, T.A_HUD_TEXT, true, true)
				_txt(str(row[2]), x0 + 96.0, ry, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
				_txt(str(row[3]), x0 + 132.0, ry, small_px, T.A_HUD_TEXT, true, true)
				ry += 16.0
			return
		_txt("ALTITUDE", x0, y0 + 12.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
		_txt("SPEED", x0 + 112.0, y0 + 12.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
		_txt(alt_txt, x0, y0 + 36.0, large_px, T.A_HUD_TEXT, true, true)
		_txt(spd_txt, x0 + 112.0, y0 + 34.0, value_px, T.A_HUD_TEXT, true, true)
		var ry: float = y0 + 56.0
		for row in rows:
			_txt(str(row[0]), x0, ry, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
			_txt(str(row[1]), x0 + 48.0, ry, small_px, T.A_HUD_TEXT, true, true)
			_txt(str(row[2]), x0 + 112.0, ry, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
			_txt(str(row[3]), x0 + 152.0, ry, small_px, T.A_HUD_TEXT, true, true)
			ry += 28.0
		return
	var r: Rect2 = zones["telemetry"]
	_box(r, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	var x: float = r.position.x + 10.0
	var top: float = r.position.y
	if landing:
		# Descent leads with altitude above ground and vertical speed chevron.
		var agl: float = float(d.get("agl_m", 0.0))
		var vs: float = float(d.get("vs_mps", 0.0))
		var vcol: Color = T.A_HUD_GREEN if absf(vs) < 5.0 else (T.A_HUD_AMBER if absf(vs) <= 12.0 else T.A_HUD_RED)
		_txt("ALTITUDE AGL", x, top + 16.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
		_txt(_num_unit(agl, "m"), x, top + 40.0, large_px, T.A_HUD_TEXT, true, true)
		var vs_txt := "%+.1f m/s" % vs
		var chev_y: float = top + 58.0
		if vs < 0.0:
			draw_polyline(PackedVector2Array([Vector2(x, chev_y - 5.0), Vector2(x + 5.0, chev_y), Vector2(x + 10.0, chev_y - 5.0)]), vcol, 2.0, true)
		else:
			draw_polyline(PackedVector2Array([Vector2(x, chev_y + 4.0), Vector2(x + 5.0, chev_y - 1.0), Vector2(x + 10.0, chev_y + 4.0)]), vcol, 2.0, true)
		_txt(vs_txt, x + 16.0, top + 64.0, value_px, vcol, true, true)
		_draw_stage_line(d, x, top + 82.0, label_px, small_px)
		return
	# Standard Simple telemetry.
	_txt("ALTITUDE", x, top + 16.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
	var alt_parts: Array = _value_parts(float(d.get("alt_m", 0.0)), "m", 1000.0)
	_txt(str(alt_parts[0]), x, top + 40.0, large_px, T.A_HUD_TEXT, true, true)
	_txt(str(alt_parts[1]), x + T.a_hud_text_width(str(alt_parts[0]), large_px, true, true) + 4.0, top + 40.0, small_px, T.A_HUD_TEXT2, true, false)
	_txt("SPEED", x, top + 57.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
	var spd_parts: Array = _value_parts(float(d.get("speed_mps", 0.0)), "m/s", 100000.0)
	_txt(str(spd_parts[0]), x, top + 74.0, value_px, T.A_HUD_TEXT, true, true)
	_txt(str(spd_parts[1]), x + T.a_hud_text_width(str(spd_parts[0]), value_px, true, true) + 3.0, top + 74.0, small_px, T.A_HUD_TEXT2, true, false)
	_draw_stage_line(d, r.position.x + r.size.x - 84.0, top + 76.0, label_px, small_px)
	var stage_lbl := "STAGE %d/%d · %s" % [int(d.get("stage_index", 1)), int(d.get("stage_total", 2)), str(d.get("stage_name", "STACK"))]
	_txt(stage_lbl, x, top + 84.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)

func _draw_stage_line(d: Dictionary, x: float, y: float, label_px: int, small_px: int) -> void:
	var idx: int = int(d.get("stage_index", 1))
	var total: int = int(d.get("stage_total", 2))
	if w_int(_draw_stage_line_helper(d, x, y, idx, total)) < 0:
		return

func _draw_stage_line_helper(d: Dictionary, x: float, y: float, idx: int, total: int) -> int:
	for i in total:
		var c: Color = T.A_HUD_ORANGE if i < idx else Color(T.A_HUD_TEXT2.r, T.A_HUD_TEXT2.g, T.A_HUD_TEXT2.b, 0.35)
		draw_rect(Rect2(x + float(i) * 12.0, y - 8.0, 10.0, 10.0), c, true)
	return 0

func w_int(v: int) -> int:
	return v

func _draw_throttle(ts: Array) -> void:
	var label_px: int = ts[0]
	var body_px: int = ts[2]
	var small_px: int = ts[1]
	var r: Rect2 = zones["throttle"]
	_box(r, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	var x0: float = r.position.x + 10.0
	var inner_w: float = r.size.x - 20.0
	var d: Dictionary = hud.telemetry()
	var thr: float = clampf(float(d.get("throttle", 0.0)), 0.0, 1.0)
	var fuel: float = clampf(float(d.get("fuel", 1.0)), 0.0, 1.0)
	var top: float = r.position.y
	var track_h: float = 8.0 if phone else 10.0
	var track_y: float = top + 18.0 if phone else top + 28.0
	_txt("THROTTLE", x0, top + 14.0 if phone else top + 22.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.06)
	_txt("%d%%" % int(round(thr * 100.0)), x0 + inner_w, top + 14.0 if phone else top + 22.0, body_px, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_RIGHT)
	# Track 8 px, orange fill; 24 px thumb; 44 px hit is in controls.
	draw_rect(Rect2(x0, track_y, inner_w, track_h), Color(1, 1, 1, 0.12), true)
	draw_rect(Rect2(x0, track_y, inner_w * thr, track_h), T.A_HUD_ORANGE, true)
	var thumb_x: float = x0 + inner_w * thr
	draw_circle(Vector2(clampf(thumb_x, x0 + 6.0, x0 + inner_w - 6.0), track_y + track_h * 0.5), 6.0, T.A_HUD_ORANGE)
	var fuel_y: float = top + 38.0 if phone else top + 52.0
	var fuel_lbl := "FUEL %d%%" % int(round(fuel * 100.0))
	_txt(fuel_lbl, x0, fuel_y, label_px, T.A_HUD_CYAN if fuel > 0.15 else T.A_HUD_AMBER, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
	if hud.is_advanced():
		var dv_txt: String = "Dv %s m/s" % T.format_int(int(round(float(d.get("dv_mps", 0.0)))))
		_txt(dv_txt, x0 + inner_w, fuel_y, small_px, T.A_HUD_CYAN, true, true, HORIZONTAL_ALIGNMENT_RIGHT)
	var ftrack_y: float = top + 42.0 if phone else top + 58.0
	draw_rect(Rect2(x0, ftrack_y, inner_w, 4.0), Color(1, 1, 1, 0.12), true)
	draw_rect(Rect2(x0, ftrack_y, inner_w * fuel, 4.0), T.A_HUD_CYAN, true)

func _draw_rcs(_ts: Array) -> void:
	if rcs_rect.size.x < 1.0:
		return
	var d: Dictionary = hud.telemetry()
	var empty: bool = bool(d.get("rcs_empty", false))
	var move: bool = bool(d.get("rcs_move", false))
	var fine: bool = bool(d.get("rcs_fine", false))
	var line := "RCS EMPTY · NO CONTROL"
	if not empty:
		line = "RCS %s" % ("MOVE" if move else "ROT")
		if fine:
			line += " · FINE"
		line += " · FUEL %d%%" % int(d.get("rcs_fuel_pct", 100))
	var col: Color = T.A_HUD_AMBER if (empty or fine) else T.A_HUD_TEXT2
	# Record the same text item as other HUD text for layout checks, but the
	# cached child owns the pixels and redraws only when this row changes.
	if _record_text:
		var baseline: float = rcs_rect.position.y + rcs_rect.size.y * 0.5 + 4.0
		var w: float = T.a_hud_text_width(line, 12, true, false, 0.03)
		text_items.append({"text": line, "px": 12, "color": col, "rect": Rect2(rcs_rect.position.x + 8.0, baseline - 12.0, w, 15.0)})
	_ensure_rcs_row()
	rcs_row.position = rcs_rect.position
	rcs_row.size = rcs_rect.size
	rcs_row.set_row(line, col)

func _draw_stage_key(ts: Array) -> void:
	var label_px: int = ts[0]
	var r: Rect2 = zones["stage"]
	_box(r, T.A_HUD_SURFACE, T.A_HUD_ORANGE, 999, 2)
	_txt("STAGE", r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5 + 4.0, label_px, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.06)

func _draw_dock_key(ts: Array) -> void:
	var label_px: int = ts[0]
	var small_px: int = ts[1]
	var st: Dictionary = hud.dock_state()
	var all_green: bool = bool(st.get("all_green", false))
	var r: Rect2 = zones["stage"]
	_box(r, T.A_HUD_SURFACE, T.A_HUD_GREEN if all_green else Color(T.A_HUD_TEXT2.r, T.A_HUD_TEXT2.g, T.A_HUD_TEXT2.b, 0.35), 999, 2 if all_green else 1)
	_txt("DOCK", r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5 + (1.0 if all_green else -3.0), label_px, T.A_HUD_TEXT if all_green else T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.06)
	if not all_green:
		_txt(str(st.get("reason", "WAIT")), r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5 + 14.0, 12, T.A_HUD_AMBER, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.04)

func _draw_rail(ts: Array) -> void:
	var label_px: int = ts[0]
	var rail: Rect2 = zones["rail"]
	for c in controls:
		var id: String = str(c.get("id", ""))
		if not id in ["cam", "data"]:
			continue
		var r: Rect2 = c["rect"]
		var active: bool = (id == "data" and hud.data_drawer_open)
		_box(r, T.A_HUD_SURFACE, T.A_HUD_ORANGE if active else T.A_HUD_BORDER, 12, 2 if active else 1)
		var text: String = "CAM" if id == "cam" else "DATA"
		if id == "cam":
			text = str(hud.camera_mode_text).to_upper()
		_txt(text, r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5 + 4.0, label_px if id != "cam" else 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.04)

func _draw_docking(ts: Array) -> void:
	var label_px: int = ts[0]
	var body_px: int = ts[2]
	var small_px: int = ts[1]
	var value_px: int = ts[3]
	var st: Dictionary = hud.dock_state()
	var w: float = 320.0 if phone else 380.0
	var h: float = 64.0 if phone else 72.0
	var y: float = 50.0 if phone else 72.0
	var r := Rect2((vp.x - w) * 0.5, y, w, h)
	_box(r, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	var x0: float = r.position.x + 12.0
	var range_txt := "%s" % _fmt_range(float(st.get("range_m", 0.0)))
	var closing_txt := "%.1f m/s" % absf(float(st.get("closing", 0.0)))
	_txt("APPROACH · %s · %s" % [range_txt, closing_txt], x0, r.position.y + 20.0, value_px if phone else body_px, T.A_HUD_TEXT, true, true)
	var lights: Array = [
		["ALIGN", _gate_color(float(st.get("angle", 99.0)) < 2.0, float(st.get("angle", 99.0)) < 4.0)],
		["RANGE", _gate_color(float(st.get("lateral", 99.0)) < 0.5, float(st.get("lateral", 99.0)) < 1.0)],
		["SPEED", _gate_color(float(st.get("closing", -1.0)) >= 0.1 and float(st.get("closing", -1.0)) <= 0.3, float(st.get("closing", -1.0)) >= 0.0 and float(st.get("closing", -1.0)) <= 0.5)],
	]
	var lx: float = x0
	for item in lights:
		draw_circle(Vector2(lx + 4.0, r.position.y + 36.0), 4.0, item[1])
		_txt(str(item[0]), lx + 12.0, r.position.y + 40.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
		lx += 74.0
	if hud.is_advanced():
		_txt("LATERAL %.2f m · VERTICAL %.2f m · ROLL %.0f deg" % [float(st.get("lateral", 0.0)), float(st.get("vertical", 0.0)), float(st.get("roll", 0.0))], x0, r.position.y + 56.0, small_px, T.A_HUD_TEXT2, false, true)

func _gate_color(green: bool, amber: bool) -> Color:
	if green:
		return T.A_HUD_GREEN
	if amber:
		return T.A_HUD_AMBER
	return T.A_HUD_RED

func _frac_text(v: float) -> String:
	var s: String = "%.2f" % v
	s = s.rstrip("0")
	if s.ends_with("."):
		s += "0"
	return s

func _draw_popover(ts: Array) -> void:
	var label_px: int = ts[0]
	var body_px: int = ts[2]
	var small_px: int = ts[1]
	var r: Rect2 = _popover_rect()
	_box(r, Color(T.A_HUD_RAIL.r, T.A_HUD_RAIL.g, T.A_HUD_RAIL.b, 0.98), T.A_HUD_BORDER, 12)
	var x0: float = r.position.x + 12.0
	_txt("AUTOPILOT · %s" % str(hud.autopilot_mode()).to_upper(), x0, r.position.y + 20.0, small_px, T.A_HUD_GREEN if hud.autopilot_on() else T.A_HUD_ORANGE, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
	var mr := Rect2(r.position.x + 12.0, r.end.y - 50.0, r.size.x - 24.0, 44.0)
	var manual: bool = not hud.autopilot_on()
	_box(mr, T.A_HUD_ORANGE if not manual else T.A_HUD_SURFACE, T.A_HUD_ORANGE if not manual else T.A_HUD_BORDER, 12)
	_txt("MANUAL ACTIVE" if manual else "TAKE MANUAL", mr.position.x + mr.size.x * 0.5, mr.position.y + 28.0, body_px, T.A_HUD_ON_ORANGE if not manual else T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_data_drawer(ts: Array) -> void:
	var label_px: int = ts[0]
	var body_px: int = ts[2]
	var small_px: int = ts[1]
	var w: float = 320.0
	var r := Rect2(vp.x - w - 16.0, 92.0, w, 278.0) if phone else Rect2(vp.x - w - 24.0, 152.0, w, 360.0)
	_box(r, T.A_HUD_RAIL, T.A_HUD_BORDER, 12)
	var x0: float = r.position.x + 12.0
	var d: Dictionary = hud.telemetry()
	_txt("DATA", x0, r.position.y + 24.0, body_px, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.08)
	_txt("ADVANCED", r.end.x - 12.0, r.position.y + 22.0, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_RIGHT, -1.0, 0.06)
	var rows: Array = [
		["THRUST", str(d.get("thrust_text", "0 kN"))],
		["ISP", str(d.get("isp_text", "330 s"))],
		["PROPELLANT", str(d.get("prop_text", "0 t"))],
		["ATTITUDE", str(d.get("attitude_text", "0 / 0 deg"))],
		["NODE DV", str(d.get("node_dv_text", "--"))],
		["AUTOPILOT", str(hud.autopilot_mode())],
		["HEAT", str(hud.heat_text())],
		["TOUCHDOWN", str(d.get("touchdown_speed_text", "--"))],
	]
	var y: float = r.position.y + 52.0
	for row in rows:
		_txt(str(row[0]), x0, y, label_px, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
		_txt(str(row[1]), r.end.x - 12.0, y, small_px, T.A_HUD_TEXT, true, true, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_line(Vector2(x0, y + 8.0), Vector2(r.end.x - 12.0, y + 8.0), Color(1, 1, 1, 0.06), 1.0)
		y += 28.0 if phone else 37.0

func _value_parts(v: float, unit: String, km_at: float) -> Array:
	if absf(v) >= km_at:
		return ["%.1f" % (v / 1000.0), "km" if unit == "m" else "km/s"]
	return [_fmt_int(int(round(absf(v)))) if v >= 0.0 else "-" + _fmt_int(int(round(absf(v)))), unit]

func _num_unit(v: float, unit: String) -> String:
	return "%s %s" % _value_parts(v, unit, 1000.0)

func _fmt_int(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out

func _fmt_range(m: float) -> String:
	if m >= 1000.0:
		return "%.1f km" % (m / 1000.0)
	if m >= 10.0:
		return "%d m" % int(round(m))
	return "%.1f m" % maxf(0.0, m)

func _gui_input(event: InputEvent) -> void:
	if hud == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var hit: Dictionary = _hit(mb.position)
			if not hit.is_empty():
				_drag_throttle = str(hit["id"]) == "throttle"
				if _drag_throttle:
					_set_throttle_from_x(mb.position.x)
				else:
					hud.on_hud_action(str(hit["id"]), hit)
				accept_event()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_drag_throttle = false
	elif event is InputEventMouseMotion and _drag_throttle:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_set_throttle_from_x(mm.position.x)
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			var h2: Dictionary = _hit(st.position)
			if not h2.is_empty():
				hud.on_hud_action(str(h2["id"]), h2)

func _set_throttle_from_x(x: float) -> void:
	var r: Rect2 = zones["throttle"]
	var track_x: float = r.position.x + 10.0
	var track_w: float = r.size.x - 20.0
	var ratio: float = clampf((x - track_x) / maxf(1.0, track_w), 0.0, 1.0)
	hud.set_throttle_ratio(ratio)

func _hit(pos: Vector2) -> Dictionary:
	# Topmost last: drawer/popover first, then reverse order.
	if hud.is_advanced() and hud.data_drawer_open:
		var dr := Rect2(vp.x - 336.0, 92.0, 320.0, 278.0) if phone else Rect2(vp.x - 344.0, 152.0, 320.0, 360.0)
		if not dr.has_point(pos):
			hud.data_drawer_open = false
			queue_redraw()
			return {}
	for i in range(controls.size() - 1, -1, -1):
		var c: Dictionary = controls[i]
		var r: Rect2 = c["rect"]
		if r.has_point(pos):
			return c
	if hud.autopilot_popover_open:
		hud.autopilot_popover_open = false
		queue_redraw()
	return {}

func hit_controls() -> Array:
	# Returns interactive rectangles only (excludes disabled dock key).
	var out: Array = []
	for c in controls:
		if not bool(c.get("disabled", false)):
			out.append(c)
	return out

func control_rect(id: String) -> Rect2:
	for c in controls:
		if str(c.get("id", "")) == id:
			return c["rect"]
	return Rect2()

func static_controls() -> Array:
	# All visible static controls except transient popovers, drawer, countdown and dock strip.
	var out: Array = []
	if hud == null or hud.countdown_active():
		return out
	for c in controls:
		var id: String = str(c.get("id", ""))
		if id in ["ap_manual", "ap_close", "dock"]:
			continue
		if id in ["next_action", "hold"]:
			continue
		out.append({"id": id, "rect": c["rect"]})
	return out
