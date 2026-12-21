extends Control
## R21 Hangar: left info column, right 60% live 3D turntable (or baked fallback),
## 3 mono data blocks, Flight ready check, amber Enter Builder + Preflight.
## No framed preview box, no tiny rocket, no ghost blocked chip, no MISSION button.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const UITokensScript = preload("res://scripts/ui_tokens.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")
const HelpContentScript = preload("res://scripts/help_content.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")

const STARFIELD := "res://assets/ui/r21_starfield.png"
const ROCKET_HERO := "res://assets/ui/r21_rocket_hero.png"

var builder = null
var preflight = null
var tier: int = -1
var flags: Dictionary = {}
var reduced: bool = false
var telemetry = null
var btn_enter_editor: Button = null
var btn_preflight: Button = null
var btn_mission_board: Button = null
var btn_back: Button = null
var flight_check_state: String = "done"
var flight_check_text: String = "Ready"
var flight_state: String = "done"
var flight_state_text: String = "Flight ready"
var preview_rect: Rect2 = Rect2()
var layout_done: bool = false
var draw_count: int = 0
var room_lights: int = 2
var compact: bool = true

var bg: ColorRect = null
var starfield: TextureRect = null
var left_panel: ColorRect = null
var lbl_title: Label = null
var lbl_name: Label = null
var lbl_class: Label = null
var lbl_dv_label: Label = null
var lbl_dv: Label = null
var lbl_twr_label: Label = null
var lbl_twr: Label = null
var lbl_mass_label: Label = null
var lbl_mass: Label = null
var check_icon: TextureRect = null
var lbl_check: Label = null
var fallback: TextureRect = null
var _laid_size: Vector2 = Vector2.ZERO
var _covered: bool = false

func _init(p_builder = null) -> void:
	builder = p_builder
	tier = int(QualityTierScript.current_tier)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_nodes()
	refresh_flags()

func _new_label(node_name: String, text: String, font: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _build_nodes() -> void:
	bg = ColorRect.new()
	bg.name = "R21HangarBackdrop"
	bg.color = T.A_VOID
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	starfield = TextureRect.new()
	starfield.name = "R21HangarStarfield"
	starfield.texture = Kit.asset_texture(STARFIELD)
	starfield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	starfield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	starfield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	starfield.modulate = Color(1, 1, 1, 0.62)
	starfield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(starfield)
	left_panel = ColorRect.new()
	left_panel.name = "R21HangarInfoColumn"
	left_panel.color = T.A_INK_SOLID
	left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_panel)
	fallback = TextureRect.new()
	fallback.name = "R21HangarFallback"
	fallback.texture = Kit.asset_texture(ROCKET_HERO)
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallback.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fallback.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fallback.visible = false
	add_child(fallback)

	btn_back = Button.new()
	btn_back.name = "R14HangarBack"
	btn_back.text = "Back"
	btn_back.icon = Kit.icon_texture("back", 48)
	btn_back.focus_mode = Control.FOCUS_ALL
	btn_back.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.apply_text_button(btn_back, T.A_RADIUS_CHIP)
	add_child(btn_back)
	btn_back.pressed.connect(_on_back)

	lbl_title = _new_label("R21HangarTitle", "HANGAR", T.a_display_font(), T.A_TOPBAR_TITLE_C, T.A_TEXT1)
	add_child(lbl_title)

	lbl_name = _new_label("R21HangarName", "Custom Rocket", T.a_display_font(), T.A_TYPE_TITLE_C, T.A_TEXT1)
	lbl_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_name.clip_text = false
	lbl_name.max_lines_visible = 2
	add_child(lbl_name)
	lbl_class = _new_label("R21HangarClass", "Medium lift · 2 stages", T.a_body_font(false), T.A_TYPE_BODY_C, T.A_TEXT2)
	add_child(lbl_class)

	lbl_dv_label = _new_label("R21HangarDvLabel", "DELTA-V", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	add_child(lbl_dv_label)
	lbl_dv = _new_label("R21HangarDv", "— m/s", T.a_mono_font(), 18, T.A_TEXT1)
	add_child(lbl_dv)
	lbl_twr_label = _new_label("R21HangarTwrLabel", "TWR", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	add_child(lbl_twr_label)
	lbl_twr = _new_label("R21HangarTwr", "—", T.a_mono_font(), 18, T.A_TEXT1)
	add_child(lbl_twr)
	lbl_mass_label = _new_label("R21HangarMassLabel", "MASS", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	add_child(lbl_mass_label)
	lbl_mass = _new_label("R21HangarMass", "—", T.a_mono_font(), 18, T.A_TEXT1)
	add_child(lbl_mass)

	check_icon = TextureRect.new()
	check_icon.name = "R21HangarCheckIcon"
	check_icon.texture = Kit.icon_texture("check", 24)
	check_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	check_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	check_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(check_icon)
	lbl_check = _new_label("R21HangarCheck", "Flight ready", T.a_body_font(true), T.A_TYPE_BODY_C, T.A_GO)
	add_child(lbl_check)

	btn_preflight = Button.new()
	btn_preflight.name = "R21HangarPreflight"
	btn_preflight.text = "PREFLIGHT"
	btn_preflight.focus_mode = Control.FOCUS_ALL
	btn_preflight.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.apply_secondary(btn_preflight, T.A_RADIUS_SHEET)
	add_child(btn_preflight)
	btn_preflight.pressed.connect(_on_preflight)

	btn_enter_editor = Button.new()
	btn_enter_editor.name = "R14EnterEditor"
	btn_enter_editor.text = "ENTER BUILDER"
	btn_enter_editor.focus_mode = Control.FOCUS_ALL
	btn_enter_editor.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.apply_primary(btn_enter_editor)
	add_child(btn_enter_editor)
	btn_enter_editor.pressed.connect(_on_enter_editor)

func refresh_flags() -> void:
	flags = UITokensScript.tier_flags(tier)
	reduced = UITokensScript.is_reduced_motion()
	room_lights = 1 if tier == int(QualityTierScript.Tier.LOW) else 2
	if telemetry != null:
		telemetry.visible = false
		telemetry.mouse_filter = Control.MOUSE_FILTER_IGNORE
		telemetry.focus_mode = Control.FOCUS_NONE
		telemetry.queue_redraw()
	_update_preview_state()

func apply_tier(p_tier: int) -> void:
	tier = int(p_tier)
	refresh_flags()
	layout_now()

func _on_back() -> void:
	if builder != null and is_instance_valid(builder) and builder.has_method("close_builder"):
		builder.close_builder()

func _on_enter_editor() -> void:
	if builder == null or not is_instance_valid(builder):
		return
	if builder.has_method("close_hangar"):
		builder.close_hangar()
	if not builder.has_method("open_slot_palette"):
		return
	var cat := "booster_engine"
	var d = builder.get_current_design() if builder.has_method("get_current_design") else null
	if d != null:
		for c in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]:
			if str(d.get_slot_id(c)) == "":
				cat = c
				break
	builder.open_slot_palette(cat)

func _on_preflight() -> void:
	if builder != null and is_instance_valid(builder) and builder.has_method("open_preflight"):
		builder.open_preflight()

func schedule_stats() -> void:
	call_deferred("refresh_stats")

func refresh_stats() -> void:
	if builder == null or not is_instance_valid(builder):
		return
	var ev: Dictionary = builder.get("_last_eval") if builder.get("_last_eval") != null else {}
	var design = builder.get_current_design() if builder.has_method("get_current_design") else null
	var dv: float = float(ev.get("total_ideal_payload", 0.0)) if not ev.is_empty() else (design.stack_delta_v() if design != null else 0.0)
	var twr: float = float(ev.get("twr_launch", 0.0)) if not ev.is_empty() else (design.twr(9.80665) if design != null else 0.0)
	var mass: float = float(ev.get("wet_mass_kg", 0.0)) if not ev.is_empty() else (design.stack_wet_mass_kg() if design != null else 0.0)
	if lbl_dv != null:
		lbl_dv.text = "%s m/s" % _fmt_int(int(round(dv)))
	if lbl_twr != null:
		lbl_twr.text = "%.2f" % twr
		lbl_twr.add_theme_color_override("font_color", T.A_GO if twr >= 1.05 else T.A_STOP)
	if lbl_mass != null:
		lbl_mass.text = "%s t" % _fmt_int(int(round(mass / 1000.0)))
	if design != null:
		var dname := str(design.design_name).strip_edges()
		if lbl_name != null:
			lbl_name.text = dname if dname != "" else "Custom Rocket"
		if lbl_class != null:
			lbl_class.text = "%s · %d stages" % [_lift_class(mass), _stage_count(design)]
	compute_flight_check()
	if lbl_check != null:
		if flight_state == "done":
			lbl_check.text = "Flight ready"
			lbl_check.add_theme_color_override("font_color", T.A_GO)
			if check_icon != null:
				check_icon.modulate = Color(1, 1, 1, 1)
		else:
			lbl_check.text = flight_state_text
			lbl_check.add_theme_color_override("font_color", T.A_TEXT2 if flight_state == "warning" else T.A_STOP)
			if check_icon != null:
				check_icon.texture = Kit.icon_texture("warning" if flight_state == "warning" else "close", 24)
				check_icon.modulate = Color(1, 1, 1, 1)
	_update_preview_state()
	layout_now()

func _lift_class(mass_kg: float) -> String:
	var tonnes: float = mass_kg / 1000.0
	if tonnes <= 300.0:
		return "Light lift"
	if tonnes <= 1500.0:
		return "Medium lift"
	if tonnes <= 5000.0:
		return "Heavy lift"
	return "Super heavy"

func _stage_count(design) -> int:
	var count := 0
	if str(design.get_slot_id("booster_engine")) != "":
		count += 1
	if str(design.get_slot_id("ship_engine")) != "":
		count += 1
	return maxi(1, count)

func _fmt_int(n: int) -> String:
	var neg: bool = n < 0
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out

func compute_flight_check() -> Dictionary:
	var rows: Array = []
	if builder != null and is_instance_valid(builder) and builder.has_method("flight_check_rows"):
		rows = builder.flight_check_rows()
	var warnings := 0
	var blocked := false
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("state", "pass")) == "fail":
			blocked = true
		elif str(row.get("state", "pass")) == "warn":
			warnings += 1
	if blocked:
		flight_state = "fail"
		flight_check_state = "fail"
		flight_check_text = "Blocked"
		flight_state_text = "Flight blocked"
	elif warnings > 0:
		flight_state = "warning"
		flight_check_state = "warning"
		flight_check_text = "%d warning%s" % [warnings, "" if warnings == 1 else "s"]
		flight_state_text = "Flight: " + flight_check_text
	else:
		flight_state = "done"
		flight_check_state = "done"
		flight_check_text = "Ready"
		flight_state_text = "Flight ready"
	return {"state": flight_check_state, "text": flight_check_text, "rows": rows, "blocked": blocked, "warnings": warnings}

func _on_process_covered() -> bool:
	if not is_visible_in_tree():
		return true
	if preflight != null and is_instance_valid(preflight) and preflight.visible:
		return true
	if builder != null and is_instance_valid(builder):
		if not bool(builder.get("_hangar_mode")):
			return true
		var menu = builder._menu_controller() if builder.has_method("_menu_controller") else null
		if menu != null and menu.has_node("ControlsPanel"):
			var cp := menu.get_node_or_null("ControlsPanel") as Control
			if cp != null and cp.visible:
				return true
	return false

func _update_preview_state() -> void:
	var prev = builder.get("_preview") if builder != null and is_instance_valid(builder) else null
	var low: bool = tier == int(QualityTierScript.Tier.LOW)
	var show_fallback: bool = low or prev == null or not is_instance_valid(prev)
	if fallback != null:
		fallback.visible = show_fallback
		if show_fallback:
			var fh: float = 250.0 if compact else 480.0
			var fw: float = fh * 0.5
			var cx: float = preview_rect.position.x + preview_rect.size.x * 0.5
			var cy: float = preview_rect.position.y + preview_rect.size.y * 0.5
			fallback.position = Vector2(cx - fw * 0.5, cy - fh * 0.5)
			fallback.size = Vector2(fw, fh)
	if prev != null and is_instance_valid(prev):
		if prev.has_method("set_turntable_enabled"):
			prev.set_turntable_enabled(not low)
		prev.visible = not show_fallback
		if prev.has_method("set_covered"):
			prev.set_covered(_on_process_covered() or low)
	_covered = _on_process_covered() or low

func _process(_delta: float) -> void:
	if visible:
		if not layout_done or size != _laid_size:
			_laid_size = size
			layout_now()
		_update_preview_state()
	else:
		var prev = builder.get("_preview") if builder != null and is_instance_valid(builder) else null
		if prev != null and is_instance_valid(prev) and prev.has_method("set_covered"):
			prev.set_covered(true)

func layout_now() -> void:
	if builder == null or not is_instance_valid(builder):
		return
	var vp := size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = Vector2(1280, 720)
	compact = vp.x <= 900.0 or vp.y <= 480.0
	var top_h: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	var safe: Rect2 = SafeArea.for_viewport(vp)
	var left_w: float = minf(280.0 if compact else 420.0, safe.size.x * 0.46)
	var pad: float = 16.0 if compact else 24.0
	# Right 60% preview, no bordered frame.
	preview_rect = Rect2(safe.position.x + left_w, safe.position.y + top_h, safe.size.x - left_w, safe.size.y - top_h)
	if left_panel != null:
		left_panel.position = safe.position
		left_panel.size = Vector2(left_w, safe.size.y)
	var prev = builder.get("_preview") if builder.has_method("get") else null
	if prev != null and is_instance_valid(prev) and prev.get_parent() == self:
		prev.set_anchors_preset(Control.PRESET_TOP_LEFT)
		prev.position = preview_rect.position
		prev.size = preview_rect.size
	# Top bar: Back (44) + title, no giant tile.
	var btn_px: int = T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W
	var title_px: int = T.A_TOPBAR_TITLE_C if compact else T.A_TOPBAR_TITLE_W
	if btn_back != null:
		var bw: float = 92.0 if compact else 112.0
		btn_back.position = Vector2(safe.position.x + pad, safe.position.y + maxf(0.0, (top_h - T.A_CONTROL_MIN) * 0.5))
		btn_back.size = Vector2(bw, T.A_CONTROL_MIN)
		btn_back.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
		btn_back.add_theme_font_size_override("font_size", btn_px)
	if lbl_title != null:
		lbl_title.add_theme_font_size_override("font_size", title_px)
		lbl_title.position = Vector2(btn_back.position.x + btn_back.size.x + (10.0 if compact else 12.0), safe.position.y + maxf(0.0, (top_h - T.A_CONTROL_MIN) * 0.5))
		lbl_title.size = Vector2(maxf(40.0, safe.position.x + left_w - lbl_title.position.x - pad), T.A_CONTROL_MIN)
	# Info column.
	var x: float = safe.position.x + pad
	var y: float = safe.position.y + top_h + (10.0 if compact else 20.0)
	var inner_w: float = left_w - pad * 2.0
	var name_px: int = T.A_TYPE_TITLE_C if compact else T.A_TYPE_TITLE_W
	if lbl_name != null:
		lbl_name.add_theme_font_size_override("font_size", name_px)
		lbl_name.position = Vector2(x, y)
		lbl_name.size = Vector2(inner_w, (name_px + 8.0) * 2.0)
		y += (name_px + 8.0) * 2.0 + (4.0 if compact else 8.0)
	var body_px: int = T.A_TYPE_BODY_C if compact else T.A_TYPE_BODY_W
	if lbl_class != null:
		lbl_class.add_theme_font_size_override("font_size", body_px)
		lbl_class.position = Vector2(x, y)
		lbl_class.size = Vector2(inner_w, body_px + 8.0)
		y += body_px + (10.0 if compact else 18.0)
	var label_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
	var value_px: int = 18 if compact else 26
	var block_step: float = float(label_px + value_px) + (10.0 if compact else 14.0)
	var blocks := [[lbl_dv_label, "DELTA-V", lbl_dv], [lbl_twr_label, "TWR", lbl_twr], [lbl_mass_label, "MASS", lbl_mass]]
	for entry in blocks:
		var ll := entry[0] as Label
		var vl := entry[2] as Label
		if ll != null:
			ll.text = str(entry[1])
			ll.add_theme_font_size_override("font_size", label_px)
			ll.position = Vector2(x, y)
			ll.size = Vector2(inner_w, label_px + 4.0)
		if vl != null:
			vl.add_theme_font_size_override("font_size", value_px)
			vl.position = Vector2(x, y + label_px + 4.0)
			vl.size = Vector2(inner_w, value_px + 4.0)
		y += block_step
	if check_icon != null:
		var isz: float = 20.0 if compact else 24.0
		check_icon.position = Vector2(x, y + 2.0)
		check_icon.size = Vector2(isz, isz)
	if lbl_check != null:
		lbl_check.add_theme_font_size_override("font_size", body_px)
		lbl_check.position = Vector2(x + (26.0 if compact else 32.0), y)
		lbl_check.size = Vector2(inner_w - (26.0 if compact else 32.0), (20.0 if compact else 24.0) + 8.0)
	# Buttons at the bottom of the left column.
	var btn_h: float = T.A_CONTROL_MIN if compact else 56.0
	var by: float = safe.end.y - (12.0 if compact else 24.0) - btn_h
	var gap: float = 10.0
	var pre_w: float = 100.0 if compact else 140.0
	var enter_w: float = inner_w - pre_w - gap
	if prev != null and is_instance_valid(prev) and prev.has_method("set_desired_height_px"):
		prev.set_desired_height_px(250.0 if compact else 480.0, preview_rect.size.y)
	if btn_enter_editor != null:
		btn_enter_editor.position = Vector2(x, by)
		btn_enter_editor.size = Vector2(enter_w, btn_h)
		btn_enter_editor.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
		btn_enter_editor.add_theme_font_size_override("font_size", btn_px)
	if btn_preflight != null:
		btn_preflight.position = Vector2(x + enter_w + gap, by)
		btn_preflight.size = Vector2(pre_w, btn_h)
		btn_preflight.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
		btn_preflight.add_theme_font_size_override("font_size", btn_px)
	layout_done = true
	_update_preview_state()
	queue_redraw()

func _draw() -> void:
	draw_count += 1
	# Flat surfaces only: Ink left column over the baked starfield; no preview border.

func draw_icons(_canvas: CanvasItem) -> void:
	pass

func estimated_draw_calls() -> int:
	return 0
