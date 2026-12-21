extends Control
## Round 39 Launch Sheet. One full-screen opaque sheet for the whole launch step:
## left 3x3 world picker (tap targets >= 44 px), right panel with the selected
## world and mission, can/cannot reach in plain words, one fix hint, exact
## delta-v only in Advanced, and one amber LAUNCH ROCKET button.
## Simple is the default. No animation, no per-frame work.

const T = preload("res://scripts/ui_tokens.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const TopBarScript = preload("res://scripts/ui_kit/aether_top_bar.gd")
const LaunchPlanScript = preload("res://scripts/launch_plan.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")

const COLS := 3
const ROWS := 3
const GAP_C := 8.0
const GAP_W := 12.0

var menu = null
var top_bar = null
var bg: ColorRect = null
var grid_panel: Panel = null
var lbl_dest: Label = null
var grid: Control = null
var detail_panel: Panel = null
var lbl_world: Label = null
var lbl_mission: Label = null
var lbl_status: Label = null
var lbl_reason: Label = null
var lbl_fix: Label = null
var lbl_advanced: Label = null
var btn_launch: Button = null
var world_buttons: Dictionary = {}
var world_names: Dictionary = {}
var world_states: Dictionary = {}
var selected_planet: String = "earth"
var mission_override: String = ""
var return_screen: String = "title"
var compact: bool = true
var _built: bool = false
var _last_vp: Vector2 = Vector2(844, 390)
var _last_eval: Dictionary = {}
var _world_eval: Dictionary = {}

func _init(menu_ref = null) -> void:
	menu = menu_ref
	name = "AetherLaunchSheet"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE

func build() -> bool:
	if _built:
		return true
	if menu == null:
		return false
	_built = true
	menu.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	bg = ColorRect.new()
	bg.name = "SheetBackdrop"
	bg.color = T.A_VOID
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	top_bar = TopBarScript.new()
	top_bar.name = "SheetTopBar"
	add_child(top_bar)
	top_bar.back_pressed.connect(_on_back)
	top_bar.build()
	top_bar.btn_help.visible = false
	grid_panel = Panel.new()
	grid_panel.name = "DestPanel"
	grid_panel.add_theme_stylebox_override("panel", Kit.panel_box(false, T.A_RADIUS_CARD, 0.0))
	grid_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(grid_panel)
	lbl_dest = _make_label("DestLabel", "DESTINATION", T.A_TYPE_LABEL_C, T.A_TEXT2, true)
	grid_panel.add_child(lbl_dest)
	grid = Control.new()
	grid.name = "WorldGrid"
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	grid_panel.add_child(grid)
	for pid in LaunchPlanScript.WORLD_ORDER:
		_make_tile(pid)
	detail_panel = Panel.new()
	detail_panel.name = "DetailPanel"
	detail_panel.add_theme_stylebox_override("panel", Kit.panel_box(false, T.A_RADIUS_CARD, 0.0))
	detail_panel.clip_contents = true
	detail_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(detail_panel)
	lbl_world = _make_label("WorldName", "", T.A_TYPE_TITLE_C, T.A_TEXT1, false)
	lbl_world.add_theme_font_override("font", T.a_display_font())
	detail_panel.add_child(lbl_world)
	lbl_mission = _make_label("MissionName", "", T.A_TYPE_BODY_C, T.A_TEXT2, false)
	detail_panel.add_child(lbl_mission)
	lbl_status = _make_label("ReachStatus", "", T.A_TYPE_LABEL_C, T.A_TEXT2, true)
	detail_panel.add_child(lbl_status)
	lbl_reason = _make_label("ReachReason", "", T.A_TYPE_CARD_C, T.A_TEXT1, false)
	lbl_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_reason.max_lines_visible = 3
	detail_panel.add_child(lbl_reason)
	lbl_fix = _make_label("FixHint", "", T.A_TYPE_CARD_C, T.A_AMBER, false)
	lbl_fix.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_fix.max_lines_visible = 2
	detail_panel.add_child(lbl_fix)
	lbl_advanced = _make_label("AdvancedData", "", T.A_TYPE_BODY_C, T.A_TEXT2, false)
	lbl_advanced.add_theme_font_override("font", T.a_mono_font())
	lbl_advanced.max_lines_visible = 2
	detail_panel.add_child(lbl_advanced)
	btn_launch = Button.new()
	btn_launch.name = "BtnSheetLaunch"
	btn_launch.text = "LAUNCH ROCKET"
	btn_launch.add_theme_font_override("font", T.a_body_font(true))
	btn_launch.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_W)
	Kit.apply_primary(btn_launch)
	btn_launch.pressed.connect(_on_launch_pressed)
	detail_panel.add_child(btn_launch)
	visible = false
	apply_layout(menu.get_viewport_rect().size if menu.is_inside_tree() else Vector2(844, 390))
	return true

func _make_label(node_name: String, text: String, px: int, color: Color, strong: bool) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.add_theme_font_override("font", T.a_body_font(strong))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	return l

func _make_tile(pid: String) -> void:
	var planet: Dictionary = PlanetCatalogScript.get_planet(pid)
	var pname := str(planet.get("name", pid.capitalize()))
	var b := Button.new()
	b.name = "World_" + pid
	b.text = ""
	b.tooltip_text = pname
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(_on_world_pressed.bind(pid))
	grid.add_child(b)
	var nl := _make_label("Name", pname, T.A_TYPE_CARD_C, T.A_TEXT1, true)
	b.add_child(nl)
	var sl := _make_label("State", "", T.A_TYPE_LABEL_C, T.A_TEXT2, false)
	b.add_child(sl)
	world_buttons[pid] = b
	world_names[pid] = nl
	world_states[pid] = sl

func _style_tile(pid: String, is_selected: bool, reachable: bool) -> void:
	var b: Button = world_buttons.get(pid, null) as Button
	if b == null:
		return
	var edge: Color = T.A_AMBER if is_selected else T.A_WHITE8
	var width: int = 2 if is_selected else 1
	var normal := Kit.flat_box(T.A_SLATE if is_selected else T.A_INK, T.A_RADIUS_CARD, true, 0.0, 0.0)
	normal.border_color = edge
	normal.set_border_width_all(width)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = T.A_SLATE_PLUS
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = T.A_SLATE_PLUS
	pressed.border_color = T.A_AMBER
	pressed.set_border_width_all(2)
	var disabled := normal.duplicate() as StyleBoxFlat
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", Kit._focus_box(T.A_RADIUS_CARD, 3.0))
	b.set_meta("selected", is_selected)
	b.set_meta("reachable", reachable)
	var nl: Label = world_names.get(pid, null) as Label
	if nl != null:
		nl.add_theme_color_override("font_color", T.A_TEXT1 if reachable else T.A_TEXT2)
	var sl: Label = world_states.get(pid, null) as Label
	if sl != null:
		sl.text = "Can reach" if reachable else "Needs work"
		sl.add_theme_color_override("font_color", T.A_HUD_GREEN if reachable else T.A_HUD_ORANGE)

func open(mission_id: String = "", return_s: String = "title") -> void:
	return_screen = return_s
	selected_planet = "earth"
	mission_override = ""
	_apply_mission_focus(mission_id)
	visible = true
	refresh()
	apply_layout(_last_vp if _last_vp.x > 0.0 else Vector2(844, 390))

func _apply_mission_focus(mission_id: String) -> void:
	var mid := str(mission_id).strip_edges()
	if mid == "":
		return
	var w := LaunchPlanScript.world_for_mission(mid)
	if w == "":
		return
	selected_planet = w
	if mid == LaunchPlanScript.mission_for_world(w):
		mission_override = ""
	else:
		mission_override = mid

func selected_mission() -> String:
	if mission_override != "" and LaunchPlanScript.world_for_mission(mission_override) == selected_planet:
		return mission_override
	return LaunchPlanScript.mission_for_world(selected_planet)

func _design():
	if menu != null and menu.has_method("_current_design_safe"):
		return menu._current_design_safe()
	return null

func _short_reason(s: String) -> String:
	var out := s.strip_edges()
	if out.length() <= 150:
		return out
	var cut := out.substr(0, 150)
	var sp := cut.rfind(" ")
	if sp > 60:
		cut = cut.substr(0, sp)
	return cut.strip_edges() + "..."

func refresh() -> void:
	if not _built:
		return
	var design = _design()
	_world_eval.clear()
	for pid in LaunchPlanScript.WORLD_ORDER:
		var m: String = mission_override if (mission_override != "" and LaunchPlanScript.world_for_mission(mission_override) == pid) else LaunchPlanScript.mission_for_world(pid)
		var we: Dictionary = LaunchPlanScript.evaluate(design, m, pid)
		_world_eval[pid] = we
		_style_tile(pid, pid == selected_planet, bool(we.get("reachable", false)))
	var mid := selected_mission()
	var ev: Dictionary = LaunchPlanScript.evaluate(design, mid, selected_planet)
	_last_eval = ev
	lbl_world.text = str(ev.get("planet_name", selected_planet.capitalize()))
	var mission: Dictionary = MissionCatalogScript.get_mission(mid)
	var mname := str(mission.get("name", ev.get("mission_name", mid)))
	lbl_mission.text = mname
	var reachable: bool = bool(ev.get("reachable", false))
	if reachable:
		lbl_status.text = "CAN REACH THIS WORLD"
		lbl_status.add_theme_color_override("font_color", T.A_HUD_GREEN)
		lbl_reason.text = "Your rocket can reach this world."
		lbl_reason.add_theme_color_override("font_color", T.A_TEXT1)
		lbl_fix.text = ""
		lbl_fix.visible = false
	else:
		lbl_status.text = "CANNOT REACH THIS WORLD"
		lbl_status.add_theme_color_override("font_color", T.A_HUD_ORANGE)
		lbl_reason.text = _short_reason(str(ev.get("reason", "Your rocket is too weak for this world.")))
		lbl_reason.add_theme_color_override("font_color", T.A_TEXT1)
		lbl_fix.text = "Fix: " + str(ev.get("fix_hint", "Change the rocket in the Hangar."))
		lbl_fix.visible = true
	var adv: bool = UiDepth.is_advanced()
	lbl_advanced.visible = adv
	if adv:
		lbl_advanced.text = "Delta-v needed  %.0f m/s\nRocket delta-v  %.0f m/s" % [float(ev.get("need_dv", 0.0)), float(ev.get("have_dv", 0.0))]

func show_block(reason: String, fix: String) -> void:
	# Same sheet, same words lane: a gate outside the math (mission lock, fleet).
	if not _built:
		return
	lbl_status.text = "CANNOT LAUNCH YET"
	lbl_status.add_theme_color_override("font_color", T.A_HUD_ORANGE)
	lbl_reason.text = _short_reason(reason)
	lbl_reason.add_theme_color_override("font_color", T.A_TEXT1)
	lbl_fix.text = "Fix: " + fix
	lbl_fix.visible = true
	lbl_advanced.visible = false

func _on_world_pressed(pid: String) -> void:
	if not LaunchPlanScript.WORLD_ORDER.has(pid):
		return
	if menu != null and menu.has_method("_play_ui"):
		menu._play_ui("ui.tap")
	if pid == selected_planet:
		return
	selected_planet = pid
	mission_override = ""
	refresh()

func _on_launch_pressed() -> void:
	if menu != null and menu.has_method("_on_launch_sheet_launch"):
		menu._on_launch_sheet_launch()

func _on_back() -> void:
	if menu != null and menu.has_method("_close_launch_sheet"):
		menu._close_launch_sheet()

func apply_layout(vp: Vector2) -> void:
	if not _built or vp.x <= 0.0 or vp.y <= 0.0:
		return
	_last_vp = vp
	compact = vp.x <= 900.0 or vp.y <= 480.0
	var safe: Rect2 = SafeArea.for_viewport(vp)
	var top_h: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	var margin: float = T.A_MARGIN_C if compact else 40.0
	var gap: float = 16.0 if compact else 28.0
	var content_y: float = safe.position.y + top_h + (8.0 if compact else 18.0)
	var content_bottom: float = safe.end.y - (12.0 if compact else 24.0)
	var content_h: float = maxf(120.0, content_bottom - content_y)
	var left_w: float = floorf((safe.size.x - margin * 2.0 - gap) * 0.546)
	var right_x: float = safe.position.x + margin + left_w + gap
	var right_w: float = safe.end.x - margin - right_x
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if bg != null:
		bg.position = Vector2.ZERO
		bg.size = vp
	if top_bar != null:
		top_bar.position = Vector2(0, safe.position.y)
		top_bar.size = Vector2(vp.x, top_h)
		top_bar.configure(compact, "LAUNCH ROCKET", "Back", "")
		top_bar.btn_help.visible = false
	if grid_panel != null:
		grid_panel.position = Vector2(safe.position.x + margin, content_y)
		grid_panel.size = Vector2(left_w, content_h)
	var pad: float = 10.0 if compact else 16.0
	var head_h: float = 22.0 if compact else 28.0
	if lbl_dest != null:
		lbl_dest.position = Vector2(pad + 2.0, pad - 4.0)
		lbl_dest.size = Vector2(left_w - pad * 2.0, head_h)
	grid.position = Vector2(pad, pad + head_h - 2.0)
	grid.size = Vector2(left_w - pad * 2.0, maxf(60.0, content_h - pad * 2.0 - head_h + 2.0))
	_layout_tiles()
	if detail_panel != null:
		detail_panel.position = Vector2(right_x, content_y)
		detail_panel.size = Vector2(right_w, content_h)
	var dp: float = 14.0 if compact else 20.0
	var iw: float = right_w - dp * 2.0
	var y: float = 8.0 if compact else 14.0
	var world_h: float = 34.0 if compact else 42.0
	lbl_world.position = Vector2(dp, y)
	lbl_world.size = Vector2(iw, world_h)
	lbl_world.add_theme_font_size_override("font_size", T.A_TYPE_TITLE_C if compact else T.A_TYPE_TITLE_W)
	y += world_h - 2.0
	lbl_mission.position = Vector2(dp, y)
	lbl_mission.size = Vector2(iw, 18.0 if compact else 22.0)
	y += (20.0 if compact else 26.0)
	lbl_status.position = Vector2(dp, y)
	lbl_status.size = Vector2(iw, 16.0)
	y += (20.0 if compact else 24.0)
	var reason_h: float = 54.0 if compact else 64.0
	lbl_reason.position = Vector2(dp, y)
	lbl_reason.size = Vector2(iw, reason_h)
	y += reason_h + 2.0
	var fix_h: float = 36.0 if compact else 40.0
	lbl_fix.position = Vector2(dp, y)
	lbl_fix.size = Vector2(iw, fix_h)
	y += fix_h + 2.0
	lbl_advanced.position = Vector2(dp, y)
	lbl_advanced.size = Vector2(iw, 38.0 if compact else 44.0)
	var btn_h: float = 52.0 if compact else 56.0
	var btn_y: float = content_h - dp - btn_h
	btn_launch.position = Vector2(dp, btn_y)
	btn_launch.size = Vector2(iw, btn_h)
	btn_launch.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C + 1 if compact else T.A_TYPE_BUTTON_W + 1)

func _layout_tiles() -> void:
	var n: int = LaunchPlanScript.WORLD_ORDER.size()
	var gap: float = GAP_C if compact else GAP_W
	var gw: float = grid.size.x
	var gh: float = grid.size.y
	var tw: float = floorf((gw - gap * float(COLS - 1)) / float(COLS))
	var th: float = floorf((gh - gap * float(ROWS - 1)) / float(ROWS))
	for i in n:
		var pid: String = LaunchPlanScript.WORLD_ORDER[i]
		var b: Button = world_buttons.get(pid, null) as Button
		if b == null:
			continue
		var col: int = i % COLS
		var row: int = i / COLS
		b.position = Vector2(float(col) * (tw + gap), float(row) * (th + gap))
		b.size = Vector2(tw, th)
		var nl: Label = world_names.get(pid, null) as Label
		if nl != null:
			nl.position = Vector2(10.0, 8.0)
			nl.size = Vector2(tw - 20.0, 20.0)
			nl.add_theme_font_size_override("font_size", T.A_TYPE_CARD_C if compact else T.A_TYPE_CARD_W)
		var sl: Label = world_states.get(pid, null) as Label
		if sl != null:
			sl.position = Vector2(10.0, th - 24.0)
			sl.size = Vector2(tw - 20.0, 16.0)

static func _arr(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.01), snappedf(r.position.y, 0.01), snappedf(r.size.x, 0.01), snappedf(r.size.y, 0.01)]

## Measured rects and wording for the Round 39 test and the probe.
func measure_rects() -> Dictionary:
	var tiles: Array = []
	var tile_min: float = 9999.0
	for pid in LaunchPlanScript.WORLD_ORDER:
		var b: Button = world_buttons.get(pid, null) as Button
		if b == null:
			continue
		var r: Rect2 = b.get_global_rect()
		tiles.append(_arr(r))
		tile_min = minf(tile_min, minf(r.size.x, r.size.y))
	var lr: Rect2 = btn_launch.get_global_rect()
	var vp_rect := Rect2(Vector2.ZERO, _last_vp)
	var adv_vis: bool = lbl_advanced != null and lbl_advanced.is_visible_in_tree()
	return {
		"viewport": [snappedf(_last_vp.x, 0.01), snappedf(_last_vp.y, 0.01)],
		"top_bar": _arr(top_bar.get_global_rect()),
		"back_button": _arr(top_bar.btn_back.get_global_rect()),
		"grid_panel": _arr(grid_panel.get_global_rect()),
		"grid": _arr(grid.get_global_rect()),
		"tiles": tiles,
		"tile_min_px": snappedf(tile_min, 0.01),
		"list_height": snappedf(grid.size.y, 0.01),
		"row_height": snappedf((world_buttons[LaunchPlanScript.WORLD_ORDER[0]] as Button).size.y, 0.01),
		"columns": COLS,
		"rows": ROWS,
		"detail_panel": _arr(detail_panel.get_global_rect()),
		"world_label": _arr(lbl_world.get_global_rect()),
		"mission_label": _arr(lbl_mission.get_global_rect()),
		"status_label": _arr(lbl_status.get_global_rect()),
		"reason_label": _arr(lbl_reason.get_global_rect()),
		"fix_label": _arr(lbl_fix.get_global_rect()),
		"advanced_label": _arr(lbl_advanced.get_global_rect()),
		"launch_button": _arr(lr),
		"launch_button_visible": btn_launch.is_visible_in_tree(),
		"launch_button_enabled": not btn_launch.disabled,
		"launch_button_in_viewport": vp_rect.encloses(lr),
		"launch_button_below_fold_px": snappedf(maxf(0.0, lr.end.y - _last_vp.y), 0.01),
		"advanced_visible": adv_vis,
		"simple_mode": not UiDepth.is_advanced(),
		"selected_planet": selected_planet,
		"selected_mission": selected_mission(),
		"world_text": str(lbl_world.text),
		"mission_text": str(lbl_mission.text),
		"status_text": str(lbl_status.text),
		"reason_text": str(lbl_reason.text),
		"fix_text": str(lbl_fix.text) if lbl_fix.visible else "",
		"advanced_text": str(lbl_advanced.text) if adv_vis else "",
		"reachable": bool(_last_eval.get("reachable", false)),
		"need_dv": float(_last_eval.get("need_dv", 0.0)),
		"have_dv": float(_last_eval.get("have_dv", 0.0)),
	}
