extends Control
## Round 22 menu look R3 Campaign. Top bar, five-row step window on the left,
## selected step detail and actions on the right, baked Earth limb lower-left.
## Uses the existing ladder, Progression and campaign-card handlers.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const TopBarScript = preload("res://scripts/ui_kit/aether_top_bar.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")
const Motion = preload("res://scripts/ui_kit/aether_motion.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const InterplanetaryRulesScript = preload("res://scripts/interplanetary_rules.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")

const STARFIELD := "res://assets/ui/r21_starfield.png"
const EARTH_LIMB := "res://assets/ui/r21_earth_limb.png"
const ROW_COUNT := 5

class Pictograms extends Control:
	const T = preload("res://scripts/ui_tokens.gd")
	var draw_count: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func _draw() -> void:
		draw_count += 1
		var h: float = size.y
		if h <= 4.0:
			return
		var cy: float = h * 0.5
		# 1. Rocket climbing.
		var x0: float = 14.0
		var pts := PackedVector2Array([
			Vector2(x0, cy + 8.0), Vector2(x0, cy - 2.0), Vector2(x0 + 5.0, cy - 10.0),
			Vector2(x0 + 10.0, cy - 2.0), Vector2(x0 + 10.0, cy + 8.0),
		])
		draw_polyline(pts, T.A_CYAN, 1.6, true)
		draw_line(Vector2(x0 - 3.0, cy + 5.0), Vector2(x0 + 1.0, cy + 8.0), T.A_CYAN, 1.6, true)
		draw_line(Vector2(x0 + 13.0, cy + 5.0), Vector2(x0 + 9.0, cy + 8.0), T.A_CYAN, 1.6, true)
		# 2. Orbit ellipse and planet disc.
		x0 = 52.0
		var orbit := PackedVector2Array()
		for i in 25:
			var a: float = TAU * float(i) / 24.0
			orbit.append(Vector2(x0 + cos(a) * 13.0, cy + sin(a) * 5.0))
		draw_polyline(orbit, T.A_AMBER, 1.6, true)
		draw_arc(Vector2(x0, cy), 4.0, 0.0, TAU, 16, T.A_AMBER, 1.6, true)
		# 3. Signal flag on a pole.
		x0 = 90.0
		draw_line(Vector2(x0, cy - 10.0), Vector2(x0, cy + 10.0), T.A_TEXT2, 1.6, true)
		draw_polyline(PackedVector2Array([
			Vector2(x0, cy - 10.0), Vector2(x0 + 13.0, cy - 6.0), Vector2(x0, cy - 2.0),
		]), T.A_TEXT2, 1.6, true)

var menu = null
var top_bar = null
var bg: ColorRect = null
var starfield: TextureRect = null
var earth_limb: TextureRect = null
var grain: TextureRect = null
var ladder_panel: Control = null
var rows: Array = []
var row_items: Array = []
var pictograms: Pictograms = null
var lbl_label: Label = null
var lbl_title: Label = null
var lbl_objective: Label = null
var lbl_lock: Label = null
var obj_rows: Array = []
var btn_primary: Button = null
var btn_prev: Button = null

var compact: bool = true
var selected_step: int = 1
var _window_start: int = 1
var _steps: Array = []
var _built: bool = false
var _entry_pending: bool = false
var _last_vp: Vector2 = Vector2(844, 390)
var _left_rect: Rect2 = Rect2()
var _right_rect: Rect2 = Rect2()

func _init(menu_ref = null) -> void:
	menu = menu_ref
	name = "R22Campaign"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _mk_label(node_name: String, text: String, font: Font, px: int, color: Color) -> Label:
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

func build() -> bool:
	if _built:
		return true
	if menu == null:
		return false
	var cv := menu.get_campaign_view() as Control if menu.has_method("get_campaign_view") else null
	if cv == null:
		return false
	_built = true
	cv.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_hide_legacy(cv)
	_build_background()
	_build_top_bar()
	_build_ladder()
	_build_detail()
	refresh()
	apply_layout(menu.get_viewport_rect().size if menu.is_inside_tree() else Vector2(844, 390))
	return true

func _hide_legacy(cv: Control) -> void:
	for nm in ["CampaignDim", "CampaignMargin"]:
		var c := cv.get_node_or_null(nm) as Control
		if c != null:
			_make_inert(c)

func _make_inert(c: Node) -> void:
	if c is Control:
		(c as Control).visible = false
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(c as Control).focus_mode = Control.FOCUS_NONE
	for ch in c.get_children():
		_make_inert(ch)

func _build_background() -> void:
	bg = ColorRect.new()
	bg.name = "R22CampaignBackdrop"
	bg.color = T.A_VOID
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	starfield = TextureRect.new()
	starfield.name = "R22CampaignStarfield"
	starfield.texture = Kit.asset_texture(STARFIELD)
	starfield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	starfield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	starfield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	starfield.modulate = Color(1, 1, 1, 0.40)
	add_child(starfield)
	starfield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	earth_limb = TextureRect.new()
	earth_limb.name = "R22CampaignEarthLimb"
	earth_limb.texture = Kit.asset_texture(EARTH_LIMB)
	earth_limb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	earth_limb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	earth_limb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	earth_limb.flip_h = true
	earth_limb.modulate = Color(1, 1, 1, 0.72)
	add_child(earth_limb)
	grain = TextureRect.new()
	grain.name = "R22CampaignGrain"
	grain.texture = Kit.grain_texture()
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(grain)
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _build_top_bar() -> void:
	top_bar = TopBarScript.new()
	top_bar.name = "R22CampaignTopBar"
	add_child(top_bar)
	top_bar.configure(true, "Campaign", "Back", "0 of 15")
	top_bar.back_pressed.connect(func() -> void:
		if menu != null and menu.has_method("_close_campaign_view"):
			menu._close_campaign_view())
	top_bar.help_pressed.connect(func() -> void:
		if menu != null and menu.has_method("show_help_article"):
			menu.show_help_article("campaign_ladder"))

func _build_ladder() -> void:
	ladder_panel = Control.new()
	ladder_panel.name = "R22CampaignLadder"
	ladder_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ladder_panel)
	rows.clear()
	row_items.clear()
	for i in ROW_COUNT:
		var b := Button.new()
		b.name = "R22CampaignRow_%d" % i
		b.text = ""
		b.focus_mode = Control.FOCUS_ALL
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.clip_text = true
		b.pressed.connect(_select_window_row.bind(i))
		ladder_panel.add_child(b)
		var icon := TextureRect.new()
		icon.name = "StateIcon"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		b.add_child(icon)
		var dot := ColorRect.new()
		dot.name = "StateDot"
		dot.color = T.A_AMBER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dot)
		var num := _mk_label("StepNumber", "", T.a_mono_font(), T.A_TYPE_LABEL_C, T.A_TEXT2)
		b.add_child(num)
		var nm := _mk_label("StepName", "", T.a_body_font(true), 14, T.A_TEXT1)
		b.add_child(nm)
		Motion.wire_button(b)
		rows.append(b)
		row_items.append({"button": b, "icon": icon, "dot": dot, "num": num, "name": nm})
	pictograms = Pictograms.new()
	pictograms.name = "R22CampaignPictograms"
	ladder_panel.add_child(pictograms)

func _build_detail() -> void:
	lbl_label = _mk_label("R22CampaignStepLabel", "STEP 1 OF 5 · EARTH", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_AMBER)
	add_child(lbl_label)
	lbl_title = _mk_label("R22CampaignTitle", "", T.a_display_font(), T.A_TYPE_TITLE_C, T.A_TEXT1)
	add_child(lbl_title)
	lbl_objective = _mk_label("R22CampaignObjective", "", T.a_body_font(false), 14, T.A_TEXT2)
	add_child(lbl_objective)
	obj_rows.clear()
	for i in 3:
		var row := Control.new()
		row.name = "R22ObjectiveRow_%d" % i
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		var bar := ColorRect.new()
		bar.name = "Mark"
		bar.color = T.A_LINE
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
		var label := _mk_label("ObjectiveLabel", "", T.a_body_font(true), 14, T.A_TEXT2)
		row.add_child(label)
		var value := _mk_label("ObjectiveValue", "", T.a_mono_font(), T.A_TYPE_DATA_C, T.A_TEXT1)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		obj_rows.append({"row": row, "bar": bar, "label": label, "value": value})
	lbl_lock = _mk_label("R22CampaignLock", "", T.a_body_font(false), 14, T.A_TEXT3)
	add_child(lbl_lock)
	btn_prev = Button.new()
	btn_prev.name = "R22CampaignPrevious"
	btn_prev.text = "Previous"
	btn_prev.focus_mode = Control.FOCUS_ALL
	btn_prev.mouse_filter = Control.MOUSE_FILTER_STOP
	btn_prev.add_theme_font_override("font", T.a_body_font(false))
	Kit.apply_text_button(btn_prev, T.A_RADIUS_CHIP)
	btn_prev.pressed.connect(_prev_pressed)
	add_child(btn_prev)
	Motion.wire_button(btn_prev)
	btn_primary = Button.new()
	btn_primary.name = "R22CampaignPrimary"
	btn_primary.text = "FLY"
	btn_primary.focus_mode = Control.FOCUS_ALL
	btn_primary.mouse_filter = Control.MOUSE_FILTER_STOP
	btn_primary.add_theme_font_override("font", T.a_body_font(true))
	Kit.apply_primary(btn_primary)
	btn_primary.pressed.connect(_primary_pressed)
	add_child(btn_primary)
	Motion.wire_button(btn_primary)

func on_open(focus_mission_id: String = "") -> void:
	if not _built:
		build()
	if not _built:
		return
	_steps = ProgressionScript.campaign_steps()
	selected_step = _resolve_focus(focus_mission_id)
	_window_start = _window_for(selected_step)
	_entry_pending = true
	refresh()

func _resolve_focus(focus_mission_id: String) -> int:
	var total: int = maxi(1, _steps.size())
	var fid := str(focus_mission_id).strip_edges()
	if fid != "":
		for s in _steps:
			if str((s as Dictionary).get("mission_id", "")) == fid:
				return clampi(int((s as Dictionary).get("step", 1)), 1, total)
	var next_mission := str(ProgressionScript.next_step().get("mission_id", ""))
	if next_mission != "":
		for s in _steps:
			if str((s as Dictionary).get("mission_id", "")) == next_mission:
				return clampi(int((s as Dictionary).get("step", 1)), 1, total)
	return 1

func _window_for(step: int) -> int:
	var total: int = _steps.size()
	if total <= ROW_COUNT:
		return 1
	return clampi(step - 2, 1, total - ROW_COUNT + 1)

func _select_window_row(slot: int) -> void:
	var step_num := _window_start + slot
	if step_num < 1 or step_num > _steps.size():
		return
	if menu != null and menu.has_method("_play_ui"):
		menu._play_ui("ui.tap")
	_select_step(step_num)

func _select_step(step_num: int) -> void:
	var total: int = maxi(1, _steps.size())
	selected_step = clampi(step_num, 1, total)
	_window_start = _window_for(selected_step)
	refresh()
	apply_layout(_last_vp)

func _prev_pressed() -> void:
	if selected_step > 1:
		if menu != null and menu.has_method("_play_ui"):
			menu._play_ui("ui.tap")
		_select_step(selected_step - 1)

func _primary_pressed() -> void:
	var view: Dictionary = _selected_view()
	if view.is_empty() or not bool(view.get("playable", false)):
		return
	# Round 46: the menu card handler owns the one tap for this action.
	if menu != null and menu.has_method("_on_campaign_card_pressed"):
		menu._on_campaign_card_pressed(selected_step)

func _selected_view() -> Dictionary:
	if selected_step >= 1 and selected_step <= _steps.size():
		return _steps[selected_step - 1] as Dictionary
	return {}

func _group_label(step_num: int) -> String:
	var world := str((_steps[step_num - 1] as Dictionary).get("world", ""))
	return "STEP %d OF %d · %s" % [step_num, maxi(1, _steps.size()), world.to_upper()]

func _fmt_int(n: int) -> String:
	var neg: bool = n < 0
	var s: String = str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out

func _objective_values(view: Dictionary) -> Array:
	var mid := str(view.get("mission_id", ""))
	var budget := float(view.get("dv_budget", 0.0))
	var design = menu._current_design_safe() if menu != null and menu.has_method("_current_design_safe") else null
	var dv_avail: float = float(design.stack_delta_v()) if design != null and design.has_method("stack_delta_v") else 0.0
	var margin := "—"
	if budget > 0.0:
		if dv_avail > 0.0:
			var pct: float = (dv_avail - budget) / budget * 100.0
			margin = "%s%d%% · %s m/s" % ["+" if pct >= 0.0 else "", int(round(pct)), _fmt_int(int(round(budget)))]
		else:
			margin = "%s m/s" % _fmt_int(int(round(budget)))
	var time_txt := "—"
	var best := str(view.get("best_result", "")).strip_edges()
	if bool(view.get("interplanetary", false)):
		var im: Dictionary = InterplanetaryRulesScript.get_mission(mid)
		var window_days := float(im.get("window_days", 0.0))
		var transit_days := float(im.get("transit_days", 0.0))
		if window_days > 0.0:
			time_txt = "%d d window" % int(round(window_days))
		elif transit_days > 0.0:
			time_txt = "%d d cruise" % int(round(transit_days))
	else:
		var def_id := "leo_earth" if mid == "earth_orbit_01" else mid
		var mdef: Dictionary = MissionDefsScript.get_def(def_id)
		var limit_s := float(mdef.get("time_limit_s", 0.0))
		if limit_s > 0.0:
			time_txt = "%d s limit" % int(round(limit_s))
	if best != "" and (time_txt == "—" or view.get("state", "") == ProgressionScript.STEP_DONE):
		var clean := best.trim_prefix("Best:").strip_edges()
		time_txt = clean if time_txt == "—" else "%s · best %s" % [time_txt, clean]
	var prop_txt := "—"
	if design != null and design.has_method("stack_propellant_kg"):
		prop_txt = "%s t" % _fmt_int(int(round(float(design.stack_propellant_kg()) / 1000.0)))
	return [margin, time_txt, prop_txt]

func refresh() -> void:
	if not _built:
		return
	if _steps.is_empty():
		_steps = ProgressionScript.campaign_steps()
	var total: int = _steps.size()
	selected_step = clampi(selected_step, 1, maxi(1, total))
	_window_start = _window_for(selected_step)
	var summary: Dictionary = ProgressionScript.campaign_summary()
	var done: int = int(summary.get("completed", 0))
	if top_bar != null:
		top_bar.set_chip("%d of %d done" % [done, int(summary.get("total", total))], true)
	# Five ladder rows.
	for i in ROW_COUNT:
		var entry: Dictionary = row_items[i]
		var b := entry["button"] as Button
		var step_num: int = _window_start + i
		if step_num < 1 or step_num > total:
			b.visible = false
			continue
		b.visible = true
		var view: Dictionary = _steps[step_num - 1]
		var state := str(view.get("state", ProgressionScript.STEP_LOCKED))
		var is_sel := step_num == selected_step
		b.set_meta("step", step_num)
		b.set_meta("state", state)
		b.set_meta("selected", is_sel)
		b.tooltip_text = "Step %d · %s" % [step_num, str(view.get("title", ""))]
		(entry["num"] as Label).text = str(view.get("label", "%02d" % step_num))
		(entry["name"] as Label).text = str(view.get("title", ""))
		var icon := entry["icon"] as TextureRect
		var dot := entry["dot"] as ColorRect
		icon.visible = false
		dot.visible = false
		if state == ProgressionScript.STEP_DONE:
			icon.texture = Kit.icon_texture("check", 24)
			icon.modulate = Color(T.A_AMBER.r, T.A_AMBER.g, T.A_AMBER.b, 1.0)
			icon.visible = true
		elif state == ProgressionScript.STEP_NEXT:
			dot.color = T.A_AMBER
			dot.visible = true
		elif state == ProgressionScript.STEP_OPEN:
			dot.color = T.A_TEXT3
			dot.visible = true
		else:
			icon.texture = Kit.icon_texture("lock", 24)
			icon.modulate = Color(0.55, 0.60, 0.68, 1.0)
			icon.visible = true
		var locked: bool = state == ProgressionScript.STEP_LOCKED or state == ProgressionScript.STEP_FULL_GAME_LOCKED
		var fg: Color = T.A_TEXT3 if locked else T.A_TEXT1
		(entry["name"] as Label).add_theme_color_override("font_color", fg)
		(entry["num"] as Label).add_theme_color_override("font_color", T.A_AMBER if is_sel else (T.A_TEXT3 if locked else T.A_TEXT2))
		var normal := Kit.flat_box(T.A_SLATE if is_sel else Color(0, 0, 0, 0), T.A_RADIUS_CARD, false, 8.0, 0.0)
		normal.draw_center = is_sel
		if is_sel:
			normal.border_width_left = 2
			normal.border_color = T.A_AMBER
		var hover := Kit.flat_box(T.A_SLATE_PLUS, T.A_RADIUS_CARD, false, 8.0, 0.0)
		hover.border_width_left = 2 if is_sel else 0
		hover.border_color = T.A_AMBER if is_sel else T.A_WHITE8
		var pressed := Kit.flat_box(T.A_SLATE_PLUS.darkened(0.1), T.A_RADIUS_CARD, false, 8.0, 0.0)
		pressed.border_width_left = 2 if is_sel else 0
		pressed.border_color = T.A_AMBER if is_sel else T.A_WHITE8
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", pressed)
		b.add_theme_stylebox_override("focus", Kit._focus_box(T.A_RADIUS_CARD, 3.0))
	# Right detail.
	var view: Dictionary = _selected_view()
	if view.is_empty():
		return
	var state := str(view.get("state", ""))
	lbl_label.text = _group_label(selected_step)
	lbl_title.text = str(view.get("title", ""))
	var objective := str(view.get("learn", "")).strip_edges()
	if objective == "":
		objective = str(view.get("brief", "")).strip_edges()
	lbl_objective.text = objective
	lbl_objective.tooltip_text = objective
	var vals: Array = _objective_values(view)
	var names := ["Margin", "Time", "Propellant"]
	for i in obj_rows.size():
		var e: Dictionary = obj_rows[i]
		(e["label"] as Label).text = names[i]
		(e["value"] as Label).text = str(vals[i])
		(e["value"] as Label).tooltip_text = str(vals[i])
	var playable: bool = bool(view.get("playable", false))
	var is_plan: bool = bool(view.get("interplanetary", false))
	btn_primary.disabled = not playable
	if playable:
		if is_plan:
			btn_primary.text = "OPEN PLAN"
		else:
			btn_primary.text = "REPLAY" if state == ProgressionScript.STEP_DONE else "FLY"
	else:
		btn_primary.text = "LOCKED"
	btn_prev.disabled = selected_step <= 1
	var why := str(view.get("lock_reason", "")).strip_edges()
	var note := ""
	if not playable:
		note = why
	elif is_plan:
		# Round 31: the card states that the press opens the fleet plan, not flight.
		note = "Opens the fleet plan for this step."
	lbl_lock.text = note
	lbl_lock.visible = note != ""
	if btn_primary.disabled and why != "" and menu != null and menu.has_method("show_launch_blocked"):
		# Passive refresh shows the lock label but does not play a refusal beep.
		menu.show_launch_blocked("Campaign step %d is locked: %s" % [selected_step, why], false)
	if top_bar != null:
		top_bar.configure(compact, "Campaign", "Back", top_bar.chip_text)

func apply_layout(vp: Vector2) -> void:
	if not _built or vp.x <= 0.0 or vp.y <= 0.0:
		return
	_last_vp = vp
	compact = vp.x <= 900.0 or vp.y <= 480.0
	var top_h: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	var safe: Rect2 = SafeArea.for_viewport(vp)
	var margin: float = T.A_MARGIN_C if compact else T.A_MARGIN_W
	var gap: float = 20.0 if compact else 32.0
	var left_w: float = 260.0 if compact else 340.0
	var content_y: float = safe.position.y + top_h + (16.0 if compact else 18.0)
	var content_bottom: float = safe.end.y - (12.0 if compact else 24.0)
	var content_h: float = maxf(120.0, content_bottom - content_y)
	if top_bar != null:
		top_bar.position = Vector2(0, safe.position.y)
		top_bar.size = Vector2(vp.x, top_h)
		top_bar.configure(compact, "Campaign", "Back", top_bar.chip_text)
	# Baked Earth limb, lower-left, 25% of viewport width.
	if earth_limb != null:
		var lw: float = vp.x * 0.25
		var lh: float = lw * (512.0 / 768.0)
		earth_limb.position = Vector2(0.0, vp.y - lh * 0.92)
		earth_limb.size = Vector2(lw, lh)
	# Ladder.
	_left_rect = Rect2(safe.position.x + margin, content_y, left_w, content_h)
	var row_h: float = 44.0 if compact else 52.0
	var row_gap: float = 8.0
	for i in row_items.size():
		var entry: Dictionary = row_items[i]
		var b := entry["button"] as Button
		var ry: float = content_y + float(i) * (row_h + row_gap)
		b.position = Vector2(safe.position.x + margin, ry)
		b.size = Vector2(left_w, row_h)
		b.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
		(entry["icon"] as TextureRect).position = Vector2(10.0, (row_h - 16.0) * 0.5)
		(entry["icon"] as TextureRect).size = Vector2(16.0, 16.0)
		(entry["dot"] as ColorRect).position = Vector2(14.0, (row_h - 8.0) * 0.5)
		(entry["dot"] as ColorRect).size = Vector2(8.0, 8.0)
		var num := entry["num"] as Label
		num.position = Vector2(34.0, 0.0)
		num.size = Vector2(28.0, row_h)
		var nm := entry["name"] as Label
		nm.position = Vector2(64.0, 0.0)
		nm.size = Vector2(left_w - 64.0 - 10.0, row_h)
		nm.add_theme_font_size_override("font_size", 14 if compact else 15)
	if pictograms != null:
		pictograms.position = Vector2(safe.position.x + margin, content_bottom - 24.0)
		pictograms.size = Vector2(116.0, 24.0)
		pictograms.queue_redraw()
	# Right detail, no outer card.
	var rx: float = safe.position.x + margin + left_w + gap
	var rw: float = maxf(220.0, safe.end.x - margin - rx)
	_right_rect = Rect2(rx, content_y, rw, content_h)
	var label_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
	var title_px: int = T.A_TYPE_TITLE_C if compact else T.A_TYPE_TITLE_W
	var y: float = content_y
	lbl_label.add_theme_font_size_override("font_size", label_px)
	lbl_label.position = Vector2(rx, y)
	lbl_label.size = Vector2(rw, label_px + 10.0)
	y += label_px + (12.0 if compact else 14.0)
	lbl_title.add_theme_font_size_override("font_size", title_px)
	lbl_title.position = Vector2(rx, y)
	lbl_title.size = Vector2(rw, title_px + 10.0)
	y += title_px + (8.0 if compact else 12.0)
	var body_px: int = 14
	lbl_objective.add_theme_font_size_override("font_size", body_px)
	lbl_objective.position = Vector2(rx, y)
	lbl_objective.size = Vector2(rw, body_px + 10.0)
	y += body_px + (14.0 if compact else 20.0)
	var row_h2: float = 30.0 if compact else 34.0
	for i in obj_rows.size():
		var e: Dictionary = obj_rows[i]
		var row := e["row"] as Control
		row.position = Vector2(rx, y)
		row.size = Vector2(rw, row_h2)
		var mark := e["bar"] as ColorRect
		mark.position = Vector2(0.0, (row_h2 - 12.0) * 0.5)
		mark.size = Vector2(2.0, 12.0)
		var ol := e["label"] as Label
		ol.add_theme_font_size_override("font_size", 14)
		ol.position = Vector2(12.0, 0.0)
		var ol_w: float = clampf(rw * 0.28, 78.0, 118.0)
		ol.size = Vector2(ol_w, row_h2)
		var ov := e["value"] as Label
		ov.add_theme_font_size_override("font_size", T.A_TYPE_DATA_C if compact else T.A_TYPE_DATA_W)
		ov.position = Vector2(12.0 + ol_w + 8.0, 0.0)
		ov.size = Vector2(maxf(40.0, rw - (12.0 + ol_w + 8.0)), row_h2)
		y += row_h2
	lbl_lock.add_theme_font_size_override("font_size", 14)
	lbl_lock.position = Vector2(rx, y + 6.0)
	lbl_lock.size = Vector2(rw, 24.0)
	# Footer actions, bottom-right. Previous is quiet text.
	var btn_h: float = 48.0 if compact else 56.0
	var by: float = content_bottom - btn_h
	var primary_w: float = 132.0 if compact else 168.0
	var prev_w: float = 96.0 if compact else 116.0
	var agap: float = 8.0 if compact else 12.0
	btn_primary.position = Vector2(safe.end.x - margin - primary_w, by)
	btn_primary.size = Vector2(primary_w, btn_h)
	btn_primary.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
	btn_primary.add_theme_font_size_override("font_size", T.A_TYPE_CARD_C if compact else T.A_TYPE_CARD_W)
	btn_prev.position = Vector2(btn_primary.position.x - agap - prev_w, by + (btn_h - 44.0) * 0.5)
	btn_prev.size = Vector2(prev_w, 44.0)
	btn_prev.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
	btn_prev.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W)
	# Fit the one-line objective to the right column width.
	var f := T.a_body_font(false)
	lbl_objective.text = T.fit_text(str(_selected_view().get("learn", "")).strip_edges(), "body", rw) if f != null else lbl_objective.text
	# A plain one-line fit uses the Aether body face and 14 px; keep the full copy in the tooltip.
	var full_obj := str(_selected_view().get("learn", "")).strip_edges()
	if full_obj == "":
		full_obj = str(_selected_view().get("brief", "")).strip_edges()
	var out := full_obj
	if T.a_body_font(false).get_string_size(out, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > rw:
		while out.length() > 1 and T.a_body_font(false).get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > rw:
			out = out.substr(0, out.length() - 1)
		out = out.strip_edges(false, true) + "…"
	lbl_objective.text = out
	if _entry_pending:
		_entry_pending = false
		var items: Array = []
		for e in row_items:
			items.append(e["button"])
		items.append(lbl_label)
		items.append(lbl_title)
		items.append(lbl_objective)
		for e2 in obj_rows:
			items.append(e2["row"])
		items.append(btn_primary)
		for i in items.size():
			Motion.rise_in(items[i] as Control, i, (items[i] as Control).position)

func visible_controls() -> Array:
	var out: Array = []
	for b in rows:
		if b != null and (b as Button).is_visible_in_tree():
			out.append(b)
	for b2 in [btn_prev, btn_primary]:
		if b2 != null and (b2 as Button).is_visible_in_tree():
			out.append(b2)
	if top_bar != null:
		if top_bar.btn_back != null and top_bar.btn_back.is_visible_in_tree():
			out.append(top_bar.btn_back)
		if top_bar.btn_help != null and top_bar.btn_help.is_visible_in_tree():
			out.append(top_bar.btn_help)
	return out
