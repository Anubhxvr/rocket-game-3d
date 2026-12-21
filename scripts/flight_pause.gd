extends Control
## Round 20 pause layer (30). Dims the frozen scene 55% and shows one sheet:
## 320x318 at 844x390, 360x360 at 1280x720 and 1565x720. No blur, no chips.

const T = preload("res://scripts/ui_tokens.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")

var menu = null
var hud = null
var vp: Vector2 = Vector2(844, 390)
var phone: bool = true
var sheet_rect: Rect2 = Rect2()
var _safe_cache_vp: Vector2 = Vector2.ZERO
var _safe_cache_rev: int = -1
var _safe_cache_rect: Rect2 = Rect2()
var controls: Array = []
var text_items: Array = []
var _showing: bool = false
var draw_count: int = 0
var slide_px: float = 0.0
var transition_mode: String = "fade"
var _confirm_new: bool = false
var _confirm_discard: bool = false

func refresh_flags() -> void:
	queue_redraw()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func apply_tier(_tier: int) -> void:
	queue_redraw()

func apply_layout(p: Vector2) -> void:
	vp = p if p.x >= 100.0 and p.y >= 100.0 else Vector2(844, 390)
	phone = vp.x <= 900.0 or vp.y <= 480.0
	var safe_rev: int = SafeArea.current_revision()
	if _safe_cache_vp != vp or _safe_cache_rev != safe_rev or _safe_cache_rect.size.x <= 1.0:
		_safe_cache_rect = SafeArea.for_viewport(vp)
		_safe_cache_vp = vp
		_safe_cache_rev = safe_rev
	var safe: Rect2 = _safe_cache_rect
	var w: float = minf(320.0 if phone else 360.0, safe.size.x)
	var h: float = minf(334.0 if phone else 360.0, safe.size.y)
	sheet_rect = Rect2(safe.position.x + (safe.size.x - w) * 0.5, safe.position.y + (safe.size.y - h) * 0.5, w, h)
	_build_controls()
	queue_redraw()

func _build_controls() -> void:
	controls.clear()
	if sheet_rect.size.x <= 0.0:
		return
	var r := sheet_rect
	var x0: float = r.position.x + 16.0
	var inner: float = r.size.x - 32.0
	var y: float = r.position.y + 10.0
	# Close X 44x44 at the top right.
	controls.append({"id": "close", "rect": Rect2(r.end.x - 52.0, r.position.y + 6.0, 44, 44)})
	# Segmented SIMPLE | ADVANCED: visual 36 high, hit 44, 8 px apart.
	var seg_y: float = y + 54.0
	controls.append({"id": "seg_simple", "rect": Rect2(x0, seg_y - 4.0, 96, 44), "visual": Rect2(x0, seg_y, 96, 36)})
	controls.append({"id": "seg_advanced", "rect": Rect2(x0 + 104.0, seg_y - 4.0, 96, 44), "visual": Rect2(x0 + 104.0, seg_y, 96, 36)})
	var resume_y: float = seg_y + 52.0
	controls.append({"id": "resume", "rect": Rect2(x0, resume_y, inner, 48)})
	var row_y: float = resume_y + 56.0
	controls.append({"id": "save_exit", "rect": Rect2(x0, row_y, 140, 44)})
	controls.append({"id": "settings", "rect": Rect2(x0 + 148.0, row_y, 140, 44)})
	var help_y: float = row_y + 52.0
	var half: float = (inner - 8.0) * 0.5
	controls.append({"id": "help", "rect": Rect2(x0, help_y, half, 44)})
	controls.append({"id": "new_rocket", "rect": Rect2(x0 + half + 8.0, help_y, half, 44)})
	var retry_y: float = help_y + 52.0
	controls.append({"id": "retry", "rect": Rect2(x0, retry_y, half, 44), "visual": Rect2(x0, retry_y + 6.0, half, 32)})
	controls.append({"id": "discard_flight", "rect": Rect2(x0 + half + 8.0, retry_y, half, 44), "visual": Rect2(x0 + half + 8.0, retry_y + 6.0, half, 32)})
	if _confirm_new:
		var d := _confirm_rect()
		var bw: float = (d.size.x - 32.0 - 8.0) * 0.5
		controls.append({"id": "confirm_stay", "rect": Rect2(d.position.x + 16.0, d.end.y - 56.0, bw, 44)})
		controls.append({"id": "confirm_launch_new", "rect": Rect2(d.position.x + 16.0 + bw + 8.0, d.end.y - 56.0, bw, 44)})
	if _confirm_discard:
		var dd := _confirm_rect()
		var dw: float = (dd.size.x - 32.0 - 8.0) * 0.5
		controls.append({"id": "discard_stay", "rect": Rect2(dd.position.x + 16.0, dd.end.y - 56.0, dw, 44)})
		controls.append({"id": "discard_confirm", "rect": Rect2(dd.position.x + 16.0 + dw + 8.0, dd.end.y - 56.0, dw, 44)})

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
	text_items.append({"text": text, "px": px, "color": color, "rect": Rect2(rx, baseline - float(px), w, float(px) * 1.2)})

func _settings_open() -> bool:
	if menu == null or not is_instance_valid(menu):
		return false
	var sp = menu.get("settings_panel")
	return sp != null and is_instance_valid(sp) and (sp as Control).visible

func _draw() -> void:
	draw_count += 1
	text_items.clear()
	_build_controls()
	# Dim the frozen scene 55%.
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.55), true)
	if _settings_open():
		return
	var r := sheet_rect
	_box(r, Color(T.A_HUD_RAIL.r, T.A_HUD_RAIL.g, T.A_HUD_RAIL.b, 0.96), Color(1, 1, 1, 0.12), 16)
	var x0: float = r.position.x + 16.0
	var inner: float = r.size.x - 32.0
	var y: float = r.position.y + 10.0
	_txt("PAUSED", x0, y + 22.0, 20, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.08)
	var ctx: String = str(hud.context_line()) if hud != null else "EARTH · ORBIT"
	_txt(ctx, x0, y + 42.0, 12, T.A_HUD_TEXT2, false, true)
	# Close X.
	var cr := Rect2(r.end.x - 52.0, r.position.y + 6.0, 44, 44)
	_box(cr, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	var cc := cr.get_center()
	draw_line(cc + Vector2(-6, -6), cc + Vector2(6, 6), T.A_HUD_TEXT, 2.0, true)
	draw_line(cc + Vector2(6, -6), cc + Vector2(-6, 6), T.A_HUD_TEXT, 2.0, true)
	# Segmented SIMPLE | ADVANCED.
	var seg_y: float = y + 54.0
	var advanced: bool = hud != null and hud.is_advanced()
	var seg := Rect2(x0, seg_y, 200, 36)
	_box(seg, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	var simple_r := Rect2(x0 + 2.0, seg_y + 2.0, 94, 32)
	var adv_r := Rect2(x0 + 104.0, seg_y + 2.0, 94, 32)
	if not advanced:
		_box(simple_r, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 10, 0)
	else:
		_box(adv_r, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 10, 0)
	_txt("SIMPLE", simple_r.position.x + simple_r.size.x * 0.5, simple_r.position.y + 21.0, 12, T.A_HUD_ON_ORANGE if not advanced else T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.06)
	_txt("ADVANCED", adv_r.position.x + adv_r.size.x * 0.5, adv_r.position.y + 21.0, 12, T.A_HUD_ON_ORANGE if advanced else T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 0.06)
	# Resume 48 full width orange.
	var resume_y: float = seg_y + 52.0
	var rr := Rect2(x0, resume_y, inner, 48)
	_box(rr, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 12, 0)
	_txt("Resume", rr.position.x + rr.size.x * 0.5, rr.position.y + 30.0, 15, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	# Save & exit + Settings 140x44.
	var row_y: float = resume_y + 56.0
	for item in [["save_exit", "Save & exit", x0], ["settings", "Settings", x0 + 148.0]]:
		var br := Rect2(float(item[2]), row_y, 140, 44)
		_box(br, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
		_txt(str(item[1]), br.position.x + br.size.x * 0.5, br.position.y + 28.0, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	# Help + New Rocket, each 44 px tall.
	var help_y: float = row_y + 52.0
	var half: float = (inner - 8.0) * 0.5
	var hr := Rect2(x0, help_y, half, 44)
	_box(hr, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	_txt("Help", hr.position.x + hr.size.x * 0.5, hr.position.y + 28.0, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	var nr := Rect2(x0 + half + 8.0, help_y, half, 44)
	_box(nr, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	_txt("New Rocket", nr.position.x + nr.size.x * 0.5, nr.position.y + 19.0, 12, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	_txt("Keep this fleet flying", nr.position.x + nr.size.x * 0.5, nr.position.y + 35.0, 10, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_CENTER)
	# Retry from pad / Discard flight: 32 px visual, 44 px hit.
	var retry_y: float = help_y + 52.0
	_txt("Retry from pad", x0 + half * 0.5, retry_y + 26.0, 13, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	_txt("Discard flight", x0 + half + 8.0 + half * 0.5, retry_y + 26.0, 13, T.A_HUD_TEXT2, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	if _confirm_new:
		_draw_confirm_new()
	elif _confirm_discard:
		_draw_confirm_discard()

func _confirm_rect() -> Rect2:
	var w: float = 320.0 if phone else 360.0
	var h: float = 190.0
	return Rect2((vp.x - w) * 0.5, (vp.y - h) * 0.5, w, h)


func _fleet_count() -> int:
	if menu == null:
		return 0
	var gm = menu.get("game_manager")
	if gm != null:
		if gm.get("craft_fleet") != null:
			return int(gm.craft_fleet.count())
		if gm.has_method("get_craft_fleet"):
			var f = gm.get_craft_fleet()
			if f != null:
				return int(f.count())
	return 0


func new_rocket_helper_text() -> String:
	return "Keep this fleet flying"


func confirm_new_rocket_text() -> String:
	return "Launch a new rocket? This flight is discarded; your %d fleet craft stay saved." % _fleet_count()

func confirm_discard_text() -> String:
	return "Discard this flight? The saved flight is removed and cannot be resumed."


func _draw_confirm_new() -> void:
	var d := _confirm_rect()
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.45), true)
	_box(d, Color(T.A_HUD_RAIL.r, T.A_HUD_RAIL.g, T.A_HUD_RAIL.b, 0.98), T.A_HUD_BORDER, 16)
	var x0: float = d.position.x + 16.0
	_txt("Launch a new rocket?", x0, d.position.y + 34.0, 16, T.A_HUD_TEXT, true)
	_txt(confirm_new_rocket_text(), x0, d.position.y + 62.0, 12, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_LEFT, d.size.x - 32.0)
	_txt("Fleet craft stay saved.", x0, d.position.y + 82.0, 11, T.A_HUD_TEXT2)
	var bw: float = (d.size.x - 32.0 - 8.0) * 0.5
	var stay := Rect2(d.position.x + 16.0, d.end.y - 56.0, bw, 44)
	var launch := Rect2(d.position.x + 16.0 + bw + 8.0, d.end.y - 56.0, bw, 44)
	_box(stay, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	_txt("Stay Here", stay.position.x + stay.size.x * 0.5, stay.position.y + 28.0, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	_box(launch, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 12, 0)
	_txt("Launch New", launch.position.x + launch.size.x * 0.5, launch.position.y + 28.0, 13, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_confirm_discard() -> void:
	var d := _confirm_rect()
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.45), true)
	_box(d, Color(T.A_HUD_RAIL.r, T.A_HUD_RAIL.g, T.A_HUD_RAIL.b, 0.98), T.A_HUD_BORDER, 16)
	var x0: float = d.position.x + 16.0
	_txt("Discard this flight?", x0, d.position.y + 34.0, 16, T.A_HUD_TEXT, true)
	_txt(confirm_discard_text(), x0, d.position.y + 62.0, 12, T.A_HUD_TEXT2, false, false, HORIZONTAL_ALIGNMENT_LEFT, d.size.x - 32.0)
	_txt("Fleet craft stay saved.", x0, d.position.y + 82.0, 11, T.A_HUD_TEXT2)
	var bw: float = (d.size.x - 32.0 - 8.0) * 0.5
	var stay := Rect2(d.position.x + 16.0, d.end.y - 56.0, bw, 44)
	var discard := Rect2(d.position.x + 16.0 + bw + 8.0, d.end.y - 56.0, bw, 44)
	_box(stay, T.A_HUD_SURFACE, T.A_HUD_BORDER, 12)
	_txt("Stay Here", stay.position.x + stay.size.x * 0.5, stay.position.y + 28.0, 13, T.A_HUD_TEXT, true, false, HORIZONTAL_ALIGNMENT_CENTER)
	_box(discard, T.A_HUD_ORANGE, T.A_HUD_ORANGE, 12, 0)
	_txt("Discard", discard.position.x + discard.size.x * 0.5, discard.position.y + 28.0, 13, T.A_HUD_ON_ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER)


func text_items_for_test() -> Array:
	return text_items


func _gui_input(event: InputEvent) -> void:
	if menu == null or _settings_open():
		return
	var pos := Vector2.ZERO
	var pressed := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pos = mb.position
			pressed = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			pos = st.position
			pressed = true
	if not pressed:
		return
	if _confirm_new or _confirm_discard:
		for c in controls:
			var cid := str(c.get("id", ""))
			if not (cid.begins_with("confirm_") or cid.begins_with("discard_")):
				continue
			if (c["rect"] as Rect2).has_point(pos):
				_activate(cid)
				accept_event()
				return
		return
	for c in controls:
		if (c["rect"] as Rect2).has_point(pos):
			_activate(str(c["id"]))
			accept_event()
			return
	# Tap outside resumes.
	if not sheet_rect.has_point(pos):
		_activate("resume")
		accept_event()

func _activate(id: String) -> void:
	if menu == null or not is_instance_valid(menu):
		return
	match id:
		"close", "resume":
			if menu.has_method("_on_resume_pressed"):
				menu._on_resume_pressed()
		"save_exit":
			if menu.has_method("_on_save_exit_pressed"):
				menu._on_save_exit_pressed()
		"settings":
			if menu.has_method("_on_settings_pressed"):
				menu._on_settings_pressed()
		"help":
			if menu.has_method("_on_controls_pressed"):
				menu._on_controls_pressed()
		"new_rocket":
			_confirm_new = true
			_confirm_discard = false
			_build_controls()
			queue_redraw()
		"confirm_stay":
			_confirm_new = false
			_build_controls()
			queue_redraw()
		"confirm_launch_new":
			_confirm_new = false
			_build_controls()
			var gm = menu.get("game_manager")
			if gm != null and gm.has_method("request_new_rocket"):
				gm.request_new_rocket()
			elif menu.has_method("_on_new_pressed"):
				menu._on_new_pressed()
			queue_redraw()
		"discard_flight":
			_confirm_discard = true
			_confirm_new = false
			_build_controls()
			queue_redraw()
		"discard_stay":
			_confirm_discard = false
			_build_controls()
			queue_redraw()
		"discard_confirm":
			_confirm_discard = false
			_build_controls()
			var gm_d = menu.get("game_manager")
			if gm_d != null and gm_d.has_method("discard_flight"):
				gm_d.discard_flight()
			elif menu.has_method("_on_discard_flight_pressed"):
				menu._on_discard_flight_pressed()
			queue_redraw()
		"retry":
			if menu.has_method("_on_restart_pressed"):
				menu._on_restart_pressed()
		"seg_simple", "seg_advanced":
			var mode := "pro" if id == "seg_advanced" else "simple"
			SettingsStore.set_hud_mode(mode)
			if hud != null and hud.has_method("set_hud_mode"):
				hud.set_hud_mode(mode)
			if menu.has_method("_refresh_hud_mode_ui"):
				menu._refresh_hud_mode_ui()
			queue_redraw()
