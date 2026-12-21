extends Control
## Round 10 interplanetary fleet overlay. Built dynamically under the menu so
## no existing scene node paths change. First Light tokens, calm copy and
## >=88 px touch targets on phone 844x390 and desktop 1280x720 / 1565x720.

const Rules = preload("res://scripts/interplanetary_rules.gd")
const FleetCampaignScript = preload("res://scripts/fleet_campaign.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")

signal closed
signal back_to_campaign_requested(mission_id: String)

const MIN_TARGET := 88.0
const DEFAULT_SEED := 1001
const PUMPS := [0.5, 1.0, 2.0]
const WARPS := [1.0, 5.0, 10.0, 25.0]

class PropellantBar extends Control:
	var prop_kg: float = 0.0
	var max_kg: float = 0.0
	var reserve_kg: float = 0.0
	var required_kg: float = 0.0
	var accent: Color = Color(0.96, 0.70, 0.33)

	func _init() -> void:
		custom_minimum_size = Vector2(80.0, 14.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(p_prop: float, p_max: float, p_reserve: float, p_required: float, p_accent: Color) -> void:
		prop_kg = maxf(0.0, p_prop)
		max_kg = maxf(1.0, p_max)
		reserve_kg = maxf(0.0, p_reserve)
		required_kg = maxf(0.0, p_required)
		accent = p_accent
		queue_redraw()

	func _draw() -> void:
		var w: float = maxf(1.0, size.x)
		var h: float = maxf(1.0, size.y)
		var bg := Color(0.09, 0.08, 0.075, 0.95)
		var track := Color(0.22, 0.20, 0.18, 1.0)
		draw_rect(Rect2(0.0, 0.0, w, h), bg, true)
		draw_rect(Rect2(1.0, 1.0, w - 2.0, h - 2.0), track, true)
		var frac: float = clampf(prop_kg / max_kg, 0.0, 1.0)
		if frac > 0.0:
			draw_rect(Rect2(1.0, 1.0, maxf(0.0, (w - 2.0) * frac), h - 2.0), accent, true)
		var res_frac: float = clampf(reserve_kg / max_kg, 0.0, 1.0)
		if res_frac > 0.0:
			draw_rect(Rect2(1.0, 1.0, maxf(0.0, (w - 2.0) * res_frac), h - 2.0), Color(1.0, 0.78, 0.34, 0.35), true)
		if required_kg > 0.0:
			var req_x: float = clampf(required_kg / max_kg, 0.0, 1.0) * (w - 2.0) + 1.0
			draw_line(Vector2(req_x, 0.0), Vector2(req_x, h), Color(0.96, 0.92, 0.86, 0.95), 2.0)
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.30, 0.27, 0.24, 1.0), false, 1.0)

class DockReticle extends Control:
	var gate_ok: bool = false
	var port_state: String = "Ready"
	var closing_mps: float = 0.0
	var lateral_m: float = 0.0
	var angle_deg: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(200.0, 72.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(p_ok: bool, p_port: String, p_closing: float, p_lateral: float, p_angle: float) -> void:
		gate_ok = p_ok
		port_state = p_port
		closing_mps = p_closing
		lateral_m = p_lateral
		angle_deg = p_angle
		queue_redraw()

	func _draw() -> void:
		var w: float = maxf(1.0, size.x)
		var h: float = maxf(1.0, size.y)
		var c := Vector2(w * 0.5, h * 0.5)
		var col := Color(0.45, 0.88, 0.66) if gate_ok else Color(0.56, 0.52, 0.47)
		if port_state == "Damaged":
			col = Color(1.0, 0.36, 0.36)
		elif port_state == "Hard dock":
			col = Color(0.96, 0.70, 0.33)
		elif port_state == "Soft capture":
			col = Color(0.56, 0.78, 0.91)
		var r: float = minf(h * 0.42, 30.0)
		draw_arc(c, r, 0.0, TAU, 32, col, 2.0, true)
		draw_arc(c, r * 0.55, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.7), 1.5, true)
		draw_line(c + Vector2(-r * 1.5, 0.0), c + Vector2(r * 1.5, 0.0), Color(col.r, col.g, col.b, 0.45), 1.0)
		draw_line(c + Vector2(0.0, -r * 1.4), c + Vector2(0.0, r * 1.4), Color(col.r, col.g, col.b, 0.45), 1.0)
		var lx: float = clampf(lateral_m / 0.20, -1.0, 1.0) * r * 1.2
		var dy: float = clampf(closing_mps / 0.50, 0.0, 1.0) * r * 0.8
		draw_circle(c + Vector2(lx, -dy * 0.2), 4.0, col)

var game_manager: Node = null
var campaign = null
var selected_mission_id: String = "I01"
var active_tab: String = "fleet"
var _show_mission_list: bool = true
var _built: bool = false
var _compact: bool = false
var _layout_size: Vector2 = Vector2(1280.0, 720.0)
var _payload_kg: float = 100000.0
var _result_recorded_sig: String = ""
var _autopilot_pref: bool = true
var _pump_rate: float = 1.0
var _transfer_warp: float = 5.0
var _transfer_manual: bool = false
var _selected_ship_id: String = "crew"
var _ship_design_override = null
var _tanker_design_override = null
var _preview_note: String = ""
var _status_note: String = ""
var _mission_buttons: Dictionary = {}
var _ship_buttons: Dictionary = {}
var _refs: Dictionary = {}

var _backdrop: Control = null
var _header_panel: PanelContainer = null
var _tabs_panel: PanelContainer = null
var _mission_list_panel: PanelContainer = null
var _fleet_panel: PanelContainer = null
var _right_panel: PanelContainer = null
var _timeline_panel: PanelContainer = null
var _results_panel: PanelContainer = null
var _ship_cards: VBoxContainer = null
var _mission_list_vbox: VBoxContainer = null
var _fleet_scroll: ScrollContainer = null
var _right_scroll: ScrollContainer = null
var _results_scroll: ScrollContainer = null
var _fleet_overview: VBoxContainer = null
var _dock_content: VBoxContainer = null
var _fuel_content: VBoxContainer = null
var _plan_content: VBoxContainer = null
var _dock_reticle: DockReticle = null
var _tab_buttons: Dictionary = {}
var _results_vbox: VBoxContainer = null
var _preview_cache_mission: String = ""
var _preview_cache_plan: Dictionary = {}


func _ready() -> void:
	ensure_built()
	set_process(true)
	set_process_unhandled_input(true)
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)


func _on_viewport_resized() -> void:
	if visible:
		apply_layout(get_viewport_rect().size)
		refresh()


func _current_design():
	if _ship_design_override != null:
		return _ship_design_override
	if is_instance_valid(game_manager):
		if game_manager.has_method("get_rocket_design"):
			var d = game_manager.get_rocket_design()
			if d != null:
				return d
		var d2 = game_manager.get("rocket_design")
		if d2 != null:
			return d2
	return RocketDesignScript.default_design()


func _current_tanker_design():
	if _tanker_design_override != null:
		return _tanker_design_override
	return _current_design()


func set_ship_design(design) -> void:
	_ship_design_override = design
	_preview_cache_plan = {}
	refresh()


func set_tanker_design(design) -> void:
	_tanker_design_override = design
	_preview_cache_plan = {}
	refresh()


func _design_name(design) -> String:
	if design == null:
		return ""
	if design is String:
		return str(design)
	if design is Dictionary:
		return str(design.get("design_name", design.get("design_id", "")))
	if design.get("design_name") != null:
		return str(design.get("design_name"))
	return ""


func _preview_plan() -> Dictionary:
	if not _preview_cache_plan.is_empty() and _preview_cache_mission == selected_mission_id:
		return _preview_cache_plan
	var mission: Dictionary = Rules.get_mission(selected_mission_id)
	var ship = _current_design()
	var tanker = _current_tanker_design()
	var p: Dictionary = Rules.plan(mission, ship, tanker, _payload_kg, "", _design_name(ship), _design_name(tanker))
	_preview_cache_mission = selected_mission_id
	_preview_cache_plan = p
	return p


# ---------------------------------------------------------------- build

func _add_label(parent: Node, node_name: String, text: String, font_size: int = 12, color: Color = InterfaceStyle.IVORY, wrap: bool = true) -> Label:
	var lbl := Label.new()
	lbl.name = node_name
	lbl.text = text
	InterfaceStyle.style_label(lbl, "label_sm" if font_size <= 13 else "body", color)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	_refs[node_name] = lbl
	return lbl


func _add_button(parent: Node, node_name: String, text: String, min_w: float = MIN_TARGET, min_h: float = MIN_TARGET, primary: bool = false, font_size: int = 11) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(maxf(MIN_TARGET, min_w), maxf(MIN_TARGET, min_h))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.clip_text = false
	if primary:
		InterfaceStyle.apply_primary(b)
	else:
		InterfaceStyle.apply_secondary(b, false)
	b.add_theme_font_size_override("font_size", font_size)
	parent.add_child(b)
	_refs[node_name] = b
	return b


func _style_button(btn: Button, selected: bool = false, primary: bool = false) -> void:
	if btn == null:
		return
	if primary:
		InterfaceStyle.apply_primary(btn)
	else:
		InterfaceStyle.apply_secondary(btn, selected)
		if btn.disabled:
			var normal := InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 10, 8.0, 1)
			btn.add_theme_stylebox_override("disabled", normal)
			btn.add_theme_color_override("font_disabled_color", InterfaceStyle.MUTED)


func _make_scroll(parent: Node, node_name: String) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.name = node_name
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.follow_focus = false
	parent.add_child(sc)
	return sc


func _make_panel(node_name: String, bg: Color = InterfaceStyle.PANEL, border: Color = InterfaceStyle.HAIRLINE, radius: int = 10, margin: float = 2.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = node_name
	p.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(bg, border, radius, margin, 1))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(p)
	return p


func ensure_built() -> void:
	if _built:
		return
	_built = true
	name = "InterplanetaryUI"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	_backdrop = Panel.new()
	_backdrop.name = "Backdrop"
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(Color(0.055, 0.048, 0.042, 0.97), Color(0, 0, 0, 0), 0, 0.0, 0))
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Header
	_header_panel = _make_panel("HeaderPanel", InterfaceStyle.RAISED, InterfaceStyle.HAIRLINE, 10, 0.0)
	var header_margin := MarginContainer.new()
	header_margin.name = "HeaderMargin"
	header_margin.add_theme_constant_override("margin_left", 6)
	header_margin.add_theme_constant_override("margin_right", 6)
	header_margin.add_theme_constant_override("margin_top", 0)
	header_margin.add_theme_constant_override("margin_bottom", 0)
	_header_panel.add_child(header_margin)
	var header_box := HBoxContainer.new()
	header_box.name = "HeaderBox"
	header_box.add_theme_constant_override("separation", 4)
	header_margin.add_child(header_box)
	var btn_back := _add_button(header_box, "BtnInterplanetaryBack", "BACK", 88.0, 88.0, false, 11)
	btn_back.pressed.connect(_on_back_pressed)
	var title := _add_label(header_box, "LblHeaderTitle", "INTERPLANETARY", 16, InterfaceStyle.IVORY, false)
	title.custom_minimum_size = Vector2(142.0, 0.0)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var summary := _add_label(header_box, "LblHeaderSummary", "", 10, InterfaceStyle.SKY, true)
	summary.custom_minimum_size = Vector2(90.0, 0.0)
	summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var btn_missions := _add_button(header_box, "BtnShowMissionList", "MISSIONS", 92.0, 88.0, false, 10)
	btn_missions.pressed.connect(_on_missions_button_pressed)

	# Tabs
	_tabs_panel = _make_panel("TabsPanel", InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 10, 0.0)
	var tabs_box := HBoxContainer.new()
	tabs_box.name = "TabsBox"
	tabs_box.add_theme_constant_override("separation", 4)
	_tabs_panel.add_child(tabs_box)
	for pair in [["fleet", "TabFleet", "FLEET"], ["dock", "TabDock", "DOCK"], ["fuel", "TabFuel", "FUEL"], ["plan", "TabPlan", "PLAN"]]:
		var tb := _add_button(tabs_box, str(pair[1]), str(pair[2]), 88.0, 88.0, false, 12)
		tb.pressed.connect(_on_tab_pressed.bind(str(pair[0])))
		_tab_buttons[str(pair[0])] = tb

	# Mission list
	_mission_list_panel = _make_panel("MissionListPanel", InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 10, 4.0)
	var mscroll := _make_scroll(_mission_list_panel, "MissionListScroll")
	_mission_list_vbox = VBoxContainer.new()
	_mission_list_vbox.name = "MissionList"
	_mission_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mission_list_vbox.add_theme_constant_override("separation", 4)
	mscroll.add_child(_mission_list_vbox)
	_add_label(_mission_list_vbox, "LblMissionListHeader", "INTERPLANETARY MISSIONS  ·  select a mission", 11, InterfaceStyle.SKY)
	for m in Rules.get_campaign_order():
		var view: Dictionary = Rules.mission_view(m)
		var mid := str(view.get("id", ""))
		var row := _add_button(_mission_list_vbox, "MissionRow_" + mid, str(Rules.mission_list_line(view)), 88.0, 88.0, false, 10)
		row.pressed.connect(_on_mission_row_pressed.bind(mid))
		_mission_buttons[mid] = row

	# Fleet panel
	_fleet_panel = _make_panel("FleetPanel", InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 10, 4.0)
	_fleet_scroll = _make_scroll(_fleet_panel, "FleetScroll")
	var fleet_box := VBoxContainer.new()
	fleet_box.name = "FleetVBox"
	fleet_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fleet_box.add_theme_constant_override("separation", 4)
	_fleet_scroll.add_child(fleet_box)
	var row1 := HBoxContainer.new()
	row1.name = "FleetActionRow1"
	row1.add_theme_constant_override("separation", 4)
	fleet_box.add_child(row1)
	var btn_launch_next := _add_button(row1, "BtnLaunchNext", "LAUNCH NEXT TANKER", 88.0, 88.0, false, 10)
	btn_launch_next.pressed.connect(_on_launch_next_pressed)
	var btn_add_tanker := _add_button(row1, "BtnAddTanker", "ADD TANKER +1 / +6 d", 88.0, 88.0, false, 10)
	btn_add_tanker.pressed.connect(_on_add_tanker_pressed)
	var row2 := HBoxContainer.new()
	row2.name = "FleetActionRow2"
	row2.add_theme_constant_override("separation", 4)
	fleet_box.add_child(row2)
	var btn_manage := _add_button(row2, "BtnManageCrew", "MANAGE CREW", 88.0, 88.0, false, 10)
	btn_manage.pressed.connect(_on_manage_pressed.bind("crew"))
	var btn_undock := _add_button(row2, "BtnUndockCrew", "UNDOCK", 88.0, 88.0, false, 10)
	btn_undock.pressed.connect(_on_undock_pressed)
	var btn_transfer := _add_button(row2, "BtnTransferCrew", "TRANSFER", 88.0, 88.0, false, 10)
	btn_transfer.pressed.connect(_on_transfer_action_pressed.bind("crew"))
	_add_label(fleet_box, "LblFleetStatus", "", 11, InterfaceStyle.SAND)
	_add_label(fleet_box, "LblFleetShortcuts", "Shortcuts: 1-4 tabs · S skip · D auto dock · T transfer · P plan burn", 9, InterfaceStyle.MUTED)
	_ship_cards = VBoxContainer.new()
	_ship_cards.name = "ShipCards"
	_ship_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship_cards.add_theme_constant_override("separation", 4)
	fleet_box.add_child(_ship_cards)

	# Right tab content
	_right_panel = _make_panel("RightPanel", InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 10, 4.0)
	_right_scroll = _make_scroll(_right_panel, "RightScroll")
	var right_box := VBoxContainer.new()
	right_box.name = "RightVBox"
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.add_theme_constant_override("separation", 4)
	_right_scroll.add_child(right_box)
	_build_overview_content(right_box)
	_build_dock_content(right_box)
	_build_fuel_content(right_box)
	_build_plan_content(right_box)

	# Timeline
	_timeline_panel = _make_panel("TimelinePanel", InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 10, 0.0)
	var tl_margin := MarginContainer.new()
	tl_margin.name = "TimelineMargin"
	tl_margin.add_theme_constant_override("margin_left", 6)
	tl_margin.add_theme_constant_override("margin_right", 6)
	tl_margin.add_theme_constant_override("margin_top", 0)
	tl_margin.add_theme_constant_override("margin_bottom", 0)
	_timeline_panel.add_child(tl_margin)
	var tl_box := HBoxContainer.new()
	tl_box.name = "TimelineBox"
	tl_box.add_theme_constant_override("separation", 4)
	tl_margin.add_child(tl_box)
	var tl_lbl := _add_label(tl_box, "LblTimeline", "", 10, InterfaceStyle.SAND, true)
	tl_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tl_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var btn_skip := _add_button(tl_box, "BtnSkipEvent", "SKIP TO NEXT EVENT", 124.0, 88.0, false, 10)
	btn_skip.pressed.connect(_on_skip_pressed)
	var btn_hold := _add_button(tl_box, "BtnHoldTimeline", "HOLD", 92.0, 88.0, false, 10)
	btn_hold.pressed.connect(_on_hold_pressed)
	var btn_abort := _add_button(tl_box, "BtnAbortTimeline", "ABORT", 92.0, 88.0, false, 10)
	btn_abort.pressed.connect(_on_abort_pressed)

	# Results
	_results_panel = _make_panel("ResultsPanel", InterfaceStyle.PANEL, InterfaceStyle.SOLAR, 12, 8.0)
	var results_root := VBoxContainer.new()
	results_root.name = "ResultsRoot"
	results_root.add_theme_constant_override("separation", 4)
	_results_panel.add_child(results_root)
	_add_label(results_root, "LblResultsTitle", "RESULTS", 22, InterfaceStyle.IVORY, false)
	_results_scroll = _make_scroll(results_root, "ResultsScroll")
	_results_vbox = VBoxContainer.new()
	_results_vbox.name = "ResultsVBox"
	_results_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_results_vbox.add_theme_constant_override("separation", 3)
	_results_scroll.add_child(_results_vbox)
	_add_label(_results_vbox, "LblResultObjective", "", 12, InterfaceStyle.IVORY)
	_add_label(_results_vbox, "LblResultOutcome", "", 18, InterfaceStyle.PHOSPHOR, false)
	_add_label(_results_vbox, "LblResultReason", "", 12, InterfaceStyle.SAND)
	_add_label(_results_vbox, "LblResultMet", "", 11, InterfaceStyle.IVORY)
	_add_label(_results_vbox, "LblResultTankers", "", 11, InterfaceStyle.IVORY)
	_add_label(_results_vbox, "LblResultPropellant", "", 11, InterfaceStyle.IVORY)
	_add_label(_results_vbox, "LblResultBoiloff", "", 11, InterfaceStyle.IVORY)
	_add_label(_results_vbox, "LblResultDockError", "", 11, InterfaceStyle.IVORY)
	_add_label(_results_vbox, "LblResultTransferRate", "", 11, InterfaceStyle.IVORY)
	_add_label(_results_vbox, "LblResultRealism", "", 11, InterfaceStyle.SKY)
	_add_label(_results_vbox, "LblResultArrivalMethod", "", 11, InterfaceStyle.SAND)
	_add_label(_results_vbox, "LblResultArrivalCard", "", 11, InterfaceStyle.SAND)
	var res_buttons := HBoxContainer.new()
	res_buttons.name = "ResultsButtons"
	res_buttons.add_theme_constant_override("separation", 4)
	results_root.add_child(res_buttons)
	var btn_retry := _add_button(res_buttons, "BtnResultRetry", "RETRY FROM CHECKPOINT", 88.0, 88.0, true, 11)
	btn_retry.pressed.connect(_on_result_retry_pressed)
	var btn_next := _add_button(res_buttons, "BtnResultNext", "NEXT MISSION", 88.0, 88.0, false, 11)
	btn_next.pressed.connect(_on_result_next_pressed)
	var btn_mlist := _add_button(res_buttons, "BtnResultMissionList", "MISSION LIST", 88.0, 88.0, false, 11)
	btn_mlist.pressed.connect(_on_result_mission_list_pressed)


func _build_overview_content(parent: VBoxContainer) -> void:
	_fleet_overview = VBoxContainer.new()
	_fleet_overview.name = "FleetOverviewContent"
	_fleet_overview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fleet_overview.add_theme_constant_override("separation", 3)
	parent.add_child(_fleet_overview)
	_add_label(_fleet_overview, "LblOverviewMission", "", 14, InterfaceStyle.IVORY)
	_add_label(_fleet_overview, "LblHeaderTankers", "", 11, InterfaceStyle.IVORY)
	_add_label(_fleet_overview, "LblHeaderDelivered", "", 11, InterfaceStyle.IVORY)
	_add_label(_fleet_overview, "LblHeaderCrewProp", "", 11, InterfaceStyle.IVORY)
	_add_label(_fleet_overview, "LblHeaderBoiloff", "", 11, InterfaceStyle.IVORY)
	_add_label(_fleet_overview, "LblHeaderNextTanker", "", 11, InterfaceStyle.IVORY)
	_add_label(_fleet_overview, "LblHeaderWindow", "", 11, InterfaceStyle.IVORY)
	_add_label(_fleet_overview, "LblOverviewHint", "2-column Mac shortcuts: 1 Fleet · 2 Dock · 3 Fuel · 4 Plan · S Skip · D Auto dock · T Transfer · P Plan burn · Esc Back. All new deep-space arrivals resolve on rails.", 10, InterfaceStyle.MUTED)


func _build_dock_content(parent: VBoxContainer) -> void:
	_dock_content = VBoxContainer.new()
	_dock_content.name = "DockContent"
	_dock_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dock_content.add_theme_constant_override("separation", 3)
	parent.add_child(_dock_content)
	_add_label(_dock_content, "LblDockTarget", "", 12, InterfaceStyle.IVORY)
	_add_label(_dock_content, "LblDockPortState", "Port state: Ready", 12, InterfaceStyle.PHOSPHOR)
	_dock_reticle = DockReticle.new()
	_dock_reticle.name = "DockReticle"
	_dock_reticle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dock_content.add_child(_dock_reticle)
	_add_label(_dock_content, "LblDockRange", "Range --", 11, InterfaceStyle.IVORY)
	_add_label(_dock_content, "LblDockClosing", "Closing --", 11, InterfaceStyle.IVORY)
	_add_label(_dock_content, "LblDockLateral", "Lateral --", 11, InterfaceStyle.IVORY)
	_add_label(_dock_content, "LblDockAngle", "Angle --", 11, InterfaceStyle.IVORY)
	_add_label(_dock_content, "LblDockLimits", "Gate 10 km. Auto: closing 0-0.10 m/s, lateral <=0.08 m, angle <=1.0 deg, 30 s hold, hard dock 2 s. Manual: closing 0.05-0.15 m/s, lateral <=0.20 m, angle <=3.0 deg, 1.5 s hold, 60-120 s window. Bounce >0.35 m/s or >6 deg: +1-2 h retry, no damage. Damage >0.50 m/s or >10 deg: tanker replaced +1 tanker +6 d; crewed port fails mission.", 10, InterfaceStyle.SAND)
	var half1 := HBoxContainer.new()
	half1.name = "DockAutoRow"
	half1.add_theme_constant_override("separation", 4)
	_dock_content.add_child(half1)
	var btn_auto := _add_button(half1, "BtnDockAuto", "AUTO DOCK", 88.0, 88.0, false, 11)
	btn_auto.pressed.connect(_on_dock_auto_pressed)
	var btn_manual := _add_button(half1, "BtnDockManual", "MANUAL", 88.0, 88.0, false, 11)
	btn_manual.pressed.connect(_on_dock_manual_pressed)
	var grid := GridContainer.new()
	grid.name = "DockAdjustGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_dock_content.add_child(grid)
	var adjustments := [
		["BtnDockClosingMinus", "CLOSING -0.01", "closing_mps", -0.01],
		["BtnDockClosingPlus", "CLOSING +0.01", "closing_mps", 0.01],
		["BtnDockLateralMinus", "LATERAL -0.01", "lateral_mps", -0.01],
		["BtnDockLateralPlus", "LATERAL +0.01", "lateral_mps", 0.01],
		["BtnDockAngleMinus", "ANGLE -0.25", "angle_deg", -0.25],
		["BtnDockAnglePlus", "ANGLE +0.25", "angle_deg", 0.25],
	]
	for adj in adjustments:
		var b := _add_button(grid, str(adj[0]), str(adj[1]), 88.0, 88.0, false, 10)
		b.pressed.connect(_on_dock_adjust_pressed.bind(str(adj[2]), float(adj[3])))
	var half2 := HBoxContainer.new()
	half2.name = "DockManualRow"
	half2.add_theme_constant_override("separation", 4)
	_dock_content.add_child(half2)
	var btn_hold := _add_button(half2, "BtnDockManualHold", "HOLD 1.5 s + HARD DOCK", 88.0, 88.0, false, 10)
	btn_hold.pressed.connect(_on_dock_hold_pressed)
	var btn_abort := _add_button(half2, "BtnDockAbort", "ABORT TO 50 m HOLD", 88.0, 88.0, false, 10)
	btn_abort.pressed.connect(_on_dock_abort_pressed)


func _build_fuel_content(parent: VBoxContainer) -> void:
	_fuel_content = VBoxContainer.new()
	_fuel_content.name = "FuelContent"
	_fuel_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fuel_content.add_theme_constant_override("separation", 3)
	parent.add_child(_fuel_content)
	_add_label(_fuel_content, "LblFuelReceiver", "RECEIVER --", 12, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelReceiverLox", "Receiver LOX --", 11, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelReceiverCh4", "Receiver CH4 --", 11, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelReceiverRequired", "Required --", 11, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelReceiverReserve", "Receiver reserve --", 11, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelDonor", "DONOR --", 12, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelDonorDeliverable", "Deliverable --", 11, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelDonorLox", "Donor LOX --", 11, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelDonorCh4", "Donor CH4 --", 11, InterfaceStyle.IVORY)
	_add_label(_fuel_content, "LblFuelTarget", "Target --", 11, InterfaceStyle.SKY)
	_add_label(_fuel_content, "LblTransferMode", "", 11, InterfaceStyle.SAND)
	_add_label(_fuel_content, "LblTransferEta", "ETA --", 11, InterfaceStyle.SKY)
	_add_label(_fuel_content, "LblTransferRateState", "", 11, InterfaceStyle.PHOSPHOR)
	var pump_row := HBoxContainer.new()
	pump_row.name = "PumpRow"
	pump_row.add_theme_constant_override("separation", 4)
	_fuel_content.add_child(pump_row)
	var pump_lbl := _add_label(pump_row, "LblPumpCaption", "PUMP t/s", 10, InterfaceStyle.MUTED, false)
	pump_lbl.custom_minimum_size = Vector2(52.0, 0.0)
	pump_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pump_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pump_specs := [["BtnPump05", "0.5 t/s", 0.5], ["BtnPump10", "1.0 t/s", 1.0], ["BtnPump20", "2.0 t/s", 2.0]]
	for ps in pump_specs:
		var pb := _add_button(pump_row, str(ps[0]), str(ps[1]), 88.0, 88.0, false, 11)
		pb.pressed.connect(_on_pump_pressed.bind(float(ps[2])))
	var warp_row := HBoxContainer.new()
	warp_row.name = "WarpRow"
	warp_row.add_theme_constant_override("separation", 4)
	_fuel_content.add_child(warp_row)
	var warp_lbl := _add_label(warp_row, "LblWarpCaption", "WARP", 10, InterfaceStyle.MUTED, false)
	warp_lbl.custom_minimum_size = Vector2(52.0, 0.0)
	warp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	warp_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for ws in [["BtnTransferWarp1", "1x", 1.0], ["BtnTransferWarp5", "5x", 5.0], ["BtnTransferWarp10", "10x", 10.0], ["BtnTransferWarp25", "25x", 25.0]]:
		var wb := _add_button(warp_row, str(ws[0]), str(ws[1]), 88.0, 88.0, false, 11)
		wb.pressed.connect(_on_warp_pressed.bind(float(ws[2])))
	var action_row := HBoxContainer.new()
	action_row.name = "TransferActionRow"
	action_row.add_theme_constant_override("separation", 4)
	_fuel_content.add_child(action_row)
	var btn_start := _add_button(action_row, "BtnTransferStart", "START", 88.0, 88.0, true, 12)
	btn_start.pressed.connect(_on_transfer_start_pressed)
	var btn_stop := _add_button(action_row, "BtnTransferStop", "STOP", 88.0, 88.0, false, 11)
	btn_stop.pressed.connect(_on_transfer_stop_pressed)
	var btn_vent := _add_button(action_row, "BtnTransferVent", "VENT", 88.0, 88.0, false, 11)
	btn_vent.pressed.connect(_on_transfer_vent_pressed)
	var mode_row := HBoxContainer.new()
	mode_row.name = "TransferModeRow"
	mode_row.add_theme_constant_override("separation", 4)
	_fuel_content.add_child(mode_row)
	var btn_mode := _add_button(mode_row, "BtnTransferMode", "MODE: AUTO", 88.0, 88.0, false, 10)
	btn_mode.pressed.connect(_on_transfer_mode_pressed)
	var btn_add := _add_button(mode_row, "BtnAddTankerFuel", "ADD TANKER +1 TANKER / +6 d", 88.0, 88.0, false, 10)
	btn_add.pressed.connect(_on_add_tanker_pressed)
	_add_label(_fuel_content, "LblTransferLimits", "Never overfill: excess vents. Never take the donor below its RocketMath reserve. Auto transfer runs at 5x. Manual 2.0 t/s held over 30 s raises leak/freeze risk to 10%.", 10, InterfaceStyle.SAND)
	_add_label(_fuel_content, "TransferLog", "No transfer log yet.", 10, InterfaceStyle.IVORY)


func _build_plan_content(parent: VBoxContainer) -> void:
	_plan_content = VBoxContainer.new()
	_plan_content.name = "PlanContent"
	_plan_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plan_content.add_theme_constant_override("separation", 3)
	parent.add_child(_plan_content)
	_add_label(_plan_content, "LblPlanTarget", "", 13, InterfaceStyle.IVORY)
	_add_label(_plan_content, "LblPlanArrivalMode", "", 11, InterfaceStyle.SKY)
	_add_label(_plan_content, "LblPlanRealism", "", 11, InterfaceStyle.SKY)
	_add_label(_plan_content, "LblPlanWindow", "", 11, InterfaceStyle.IVORY)
	_add_label(_plan_content, "LblPlanDv", "", 11, InterfaceStyle.IVORY)
	_add_label(_plan_content, "LblPlanBurnDuration", "", 11, InterfaceStyle.IVORY)
	_add_label(_plan_content, "LblPlanNeeded", "", 11, InterfaceStyle.IVORY)
	_add_label(_plan_content, "LblPlanOnboard", "", 11, InterfaceStyle.IVORY)
	_add_label(_plan_content, "LblPlanMargin", "", 11, InterfaceStyle.IVORY)
	_add_label(_plan_content, "LblPlanPayload", "", 11, InterfaceStyle.SAND)
	_add_label(_plan_content, "LblPlanInfeasible", "", 12, InterfaceStyle.CAUTION)
	var start_row := HBoxContainer.new()
	start_row.name = "PlanStartRow"
	start_row.add_theme_constant_override("separation", 4)
	_plan_content.add_child(start_row)
	var btn_start := _add_button(start_row, "BtnStartCampaign", "START CAMPAIGN", 88.0, 88.0, true, 12)
	btn_start.pressed.connect(_on_start_campaign_pressed)
	var btn_payload := _add_button(start_row, "BtnPayloadToggle", "PAYLOAD: 100 t", 88.0, 88.0, false, 11)
	btn_payload.pressed.connect(_on_payload_toggle_pressed)
	var campaign_row := HBoxContainer.new()
	campaign_row.name = "PlanCampaignRow"
	campaign_row.add_theme_constant_override("separation", 4)
	_plan_content.add_child(campaign_row)
	var btn_auto := _add_button(campaign_row, "BtnAutopilotToggle", "AUTOPILOT: ON", 88.0, 88.0, false, 10)
	btn_auto.pressed.connect(_on_autopilot_toggle_pressed)
	var btn_burn := _add_button(campaign_row, "BtnPlanBurn", "PLAN BURN", 88.0, 88.0, false, 11)
	btn_burn.pressed.connect(_on_plan_burn_pressed)
	var btn_add := _add_button(campaign_row, "BtnAddTankerPlan", "ADD TANKER +1 / +6 d", 88.0, 88.0, false, 10)
	btn_add.pressed.connect(_on_add_tanker_pressed)
	_add_label(_plan_content, "LblPlanHint", "Departure happens only when propellant on board is at or above p_req. Launch payload is 0; the payload loads in LEO after refuelling.", 10, InterfaceStyle.MUTED)


# ---------------------------------------------------------------- layout

func _set_rect(ctrl: Control, rect: Rect2) -> void:
	if ctrl == null:
		return
	ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ctrl.position = rect.position
	ctrl.size = rect.size


func apply_layout(size: Vector2) -> void:
	ensure_built()
	if size.x <= 0.0 or size.y <= 0.0:
		size = Vector2(1280.0, 720.0)
	_layout_size = size
	_compact = size.x <= 900.0 or size.y <= 480.0
	var m: float = 6.0 if _compact else 12.0
	var gap: float = 4.0 if _compact else 8.0
	_set_rect(_backdrop, Rect2(0.0, 0.0, size.x, size.y))
	_set_rect(_header_panel, Rect2(m, m, size.x - m * 2.0, 88.0))
	_set_rect(_tabs_panel, Rect2(m, m + 88.0 + gap, size.x - m * 2.0, 88.0))
	var content_y: float = m + 88.0 + gap + 88.0 + gap
	var content_h: float = maxf(32.0, size.y - content_y - gap - 88.0 - m)
	var content_rect := Rect2(m, content_y, size.x - m * 2.0, content_h)
	var timeline_y: float = content_y + content_h + gap
	_set_rect(_timeline_panel, Rect2(m, timeline_y, size.x - m * 2.0, 88.0))
	var left_w: float = clampf(size.x * 0.34, 360.0, 460.0)
	if _compact:
		left_w = content_rect.size.x
	var right_x: float = m + left_w + gap
	var right_w: float = maxf(88.0, size.x - m * 2.0 - left_w - gap)
	_set_rect(_mission_list_panel, content_rect)
	_set_rect(_fleet_panel, content_rect)
	_set_rect(_right_panel, content_rect)
	if not _compact:
		_set_rect(_fleet_panel, Rect2(m, content_y, left_w, content_h))
		_set_rect(_mission_list_panel, Rect2(m, content_y, left_w, content_h))
		_set_rect(_right_panel, Rect2(right_x, content_y, right_w, content_h))
	var rw: float = 980.0 if not _compact else size.x - 12.0
	var rh: float = 620.0 if not _compact else size.y - 12.0
	rw = minf(rw, size.x - 12.0)
	rh = minf(rh, size.y - 12.0)
	_set_rect(_results_panel, Rect2((size.x - rw) * 0.5, (size.y - rh) * 0.5, rw, rh))
	# Typography tuned per breakpoint.
	var title := _refs.get("LblHeaderTitle") as Label
	if title != null:
		title.add_theme_font_size_override("font_size", 11 if _compact else 18)
		title.custom_minimum_size = Vector2(104.0 if _compact else 180.0, 0.0)
	var summary := _refs.get("LblHeaderSummary") as Label
	if summary != null:
		summary.add_theme_font_size_override("font_size", 9 if _compact else 11)
	var tl_lbl := _refs.get("LblTimeline") as Label
	if tl_lbl != null:
		tl_lbl.add_theme_font_size_override("font_size", 9 if _compact else 11)
	var rt := _refs.get("LblResultsTitle") as Label
	if rt != null:
		rt.add_theme_font_size_override("font_size", 16 if _compact else 22)
	var fn: int = 9 if _compact else 10
	for key in ["BtnInterplanetaryBack", "BtnShowMissionList", "BtnSkipEvent", "BtnHoldTimeline", "BtnAbortTimeline"]:
		var b := _refs.get(key) as Button
		if b != null:
			b.add_theme_font_size_override("font_size", fn)
	# Results buttons stay inside the compact panel width.
	var results_buttons := find_child("ResultsButtons", true, false) as Control
	if results_buttons != null:
		results_buttons.custom_minimum_size = Vector2(0.0, 88.0)


# ---------------------------------------------------------------- visibility

func _update_visibility() -> void:
	if not _built:
		return
	var results_visible: bool = visible and campaign != null and str(campaign.phase) == "results" and not _show_mission_list
	_header_panel.visible = not results_visible
	_tabs_panel.visible = not results_visible
	_timeline_panel.visible = not results_visible
	if results_visible:
		_mission_list_panel.visible = false
		_fleet_panel.visible = false
		_right_panel.visible = false
		_results_panel.visible = true
		return
	_results_panel.visible = false
	if not visible:
		return
	var has_campaign: bool = campaign != null and campaign.mission != null and not (campaign.mission as Dictionary).is_empty()
	var list_mode: bool = _show_mission_list or not has_campaign
	if _compact:
		if list_mode:
			if active_tab == "fleet":
				_mission_list_panel.visible = true
				_fleet_panel.visible = false
				_right_panel.visible = false
			else:
				_mission_list_panel.visible = false
				_fleet_panel.visible = false
				_right_panel.visible = true
		else:
			_mission_list_panel.visible = false
			if active_tab == "fleet":
				_fleet_panel.visible = true
				_right_panel.visible = false
			else:
				_fleet_panel.visible = false
				_right_panel.visible = true
	else:
		if list_mode:
			_mission_list_panel.visible = true
			_fleet_panel.visible = false
		else:
			_mission_list_panel.visible = false
			_fleet_panel.visible = true
		_right_panel.visible = true
	# Right tab content switch.
	if _fleet_overview != null:
		_fleet_overview.visible = active_tab == "fleet"
	if _dock_content != null:
		_dock_content.visible = active_tab == "dock"
	if _fuel_content != null:
		_fuel_content.visible = active_tab == "fuel"
	if _plan_content != null:
		_plan_content.visible = active_tab == "plan"


# ---------------------------------------------------------------- open / close

func open(mission_id: String = "", force_fresh: bool = false) -> void:
	ensure_built()
	if force_fresh:
		campaign = null
		_show_mission_list = true
		_results_scroll_visibility_reset()
	if campaign == null and not force_fresh:
		var saved: Dictionary = SaveStoreScript.get_fleet_campaign()
		if not saved.is_empty():
			var restored = FleetCampaignScript.from_dict(saved)
			if restored != null and str(restored.phase) != "invalid" and str(restored.phase) != "idle" and not (restored.mission as Dictionary).is_empty():
				campaign = restored
				_show_mission_list = false
				selected_mission_id = str(restored.mission_id())
				_status_note = str(restored.calm_note)
				if str(restored.phase) == "results":
					active_tab = "fleet"
	if campaign == null and mission_id != "" and Rules.has_mission(mission_id):
		selected_mission_id = str(Rules.get_mission(mission_id).get("id", "I01"))
	visible = true
	apply_layout(get_viewport_rect().size)
	refresh()


func _results_scroll_visibility_reset() -> void:
	pass


func close() -> void:
	visible = false
	emit_signal("closed")


func handle_escape() -> bool:
	if not visible:
		return false
	close()
	return true


# ---------------------------------------------------------------- navigation

func _on_back_pressed() -> void:
	close()


func _on_tab_pressed(tab: String) -> void:
	active_tab = str(tab).strip_edges().to_lower()
	if active_tab not in ["fleet", "dock", "fuel", "plan"]:
		active_tab = "fleet"
	refresh()


func set_tab(tab: String) -> void:
	_on_tab_pressed(tab)


func _on_missions_button_pressed() -> void:
	open_mission_list(true)


## Round 11B: open a mission preview as the next campaign step without
## disturbing an existing saved fleet checkpoint (campaign card / Next flow).
func open_mission_preview(mission_id: String) -> void:
	ensure_built()
	if not Rules.has_mission(mission_id):
		return
	campaign = null
	selected_mission_id = str(Rules.get_mission(mission_id).get("id", "I01"))
	_show_mission_list = false
	active_tab = "plan"
	_preview_note = ""
	_status_note = ""
	_preview_cache_plan = {}
	visible = true
	apply_layout(get_viewport_rect().size)
	refresh()


func open_mission_list(reset_campaign: bool = true) -> void:
	ensure_built()
	if reset_campaign:
		campaign = null
		_show_mission_list = true
		_preview_note = ""
		_status_note = ""
		active_tab = "fleet"
	refresh()


func _on_mission_row_pressed(mid: String) -> void:
	if campaign != null and str(campaign.phase) == "results":
		campaign = null
		_show_mission_list = true
	selected_mission_id = str(mid).to_upper()
	active_tab = "plan"
	_preview_note = ""
	_preview_cache_plan = {}
	refresh()


func select_mission(mid: String) -> void:
	if not Rules.has_mission(mid):
		return
	selected_mission_id = str(Rules.get_mission(mid).get("id", "I01"))
	active_tab = "plan"
	_preview_note = ""
	_preview_cache_plan = {}
	refresh()


# ---------------------------------------------------------------- campaign actions

func start_selected_mission() -> bool:
	var mission: Dictionary = Rules.get_mission(selected_mission_id)
	if mission.is_empty():
		_preview_note = "Unknown mission."
		refresh()
		return false
	if not Rules.is_mission_unlocked(mission):
		_preview_note = Rules.mission_lock_reason(mission)
		refresh()
		return false
	var ship = _current_design()
	var tanker = _current_tanker_design()
	var p: Dictionary = Rules.plan(mission, ship, tanker, _payload_kg, "", _design_name(ship), _design_name(tanker))
	if not bool(p.get("feasible", false)):
		_preview_note = str(p.get("infeasible_text", p.get("message", "Mission not practical.")))
		refresh()
		return false
	var camp = FleetCampaignScript.new()
	var ok: bool = bool(camp.start_campaign(mission, ship, tanker, _payload_kg, "", DEFAULT_SEED))
	if not ok:
		_preview_note = str(camp.calm_note)
		refresh()
		return false
	camp.autopilot_enabled = _autopilot_pref
	campaign = camp
	_show_mission_list = false
	active_tab = "fleet"
	_preview_note = ""
	_status_note = ""
	refresh()
	return true


func _on_start_campaign_pressed() -> void:
	start_selected_mission()


func _on_payload_toggle_pressed() -> void:
	if campaign != null:
		_status_note = "Payload is locked once the campaign starts."
		refresh()
		return
	_payload_kg = 0.0 if _payload_kg > 50000.0 else 100000.0
	_preview_cache_plan = {}
	_preview_note = ""
	refresh()


func _on_autopilot_toggle_pressed() -> void:
	if campaign == null:
		_autopilot_pref = not _autopilot_pref
		refresh()
		return
	campaign.autopilot_enabled = not bool(campaign.autopilot_enabled)
	_autopilot_pref = bool(campaign.autopilot_enabled)
	refresh()


func _on_add_tanker_pressed() -> void:
	if campaign == null:
		return
	var res: Dictionary = campaign.add_tanker_planned()
	_status_note = str(res.get("text", ""))
	refresh()


func _on_launch_next_pressed() -> void:
	fleet_launch_next_tanker()


func _on_manage_pressed(ship_id: String) -> void:
	_selected_ship_id = str(ship_id)
	_status_note = "Selected %s." % str(ship_id)
	refresh()


func _on_undock_pressed() -> void:
	fleet_undock()


func _on_transfer_action_pressed(_ship_id: String = "crew") -> void:
	if campaign == null:
		return
	if str(campaign.phase) in ["docked", "transfer_paused", "transfer"]:
		active_tab = "fuel"
		if str(campaign.phase) == "docked" or str(campaign.phase) == "transfer_paused":
			fleet_start_transfer(_pump_rate, _transfer_warp, _transfer_manual, not _transfer_manual)
			_autosave_flight_phase("transfer_burn")
		else:
			refresh()
		return
	active_tab = "fuel"
	if str(campaign.phase) == "transfer_complete":
		_status_note = "Transfer complete. Undock the tanker, then add the next tanker or depart."
	elif str(campaign.phase) == "tanker_rv" or str(campaign.phase) == "docking":
		_status_note = "Dock the tanker before transfer."
	else:
		_status_note = str(campaign.next_event_summary())
	refresh()


func _on_skip_pressed() -> void:
	fleet_skip()


func _on_hold_pressed() -> void:
	fleet_hold_abort()


func _on_abort_pressed() -> void:
	fleet_hold_abort()


func _autosave_flight_phase(phase: String) -> void:
	if not is_instance_valid(game_manager) or not game_manager.has_method("autosave_phase"):
		return
	var mid := str(campaign.mission_id()) if campaign != null else selected_mission_id
	if mid != "":
		game_manager.autosave_phase(phase, mid)


func _on_dock_auto_pressed() -> void:
	fleet_auto_dock()
	_autosave_flight_phase("docking")


func _on_dock_manual_pressed() -> void:
	if campaign == null:
		return
	campaign.start_docking("manual")
	_autosave_flight_phase("docking")
	_status_note = "Manual docking. Adjust closing, lateral and angle, then hold and hard dock."
	refresh()


func _on_dock_adjust_pressed(field: String, delta: float) -> void:
	if campaign == null:
		return
	if str(campaign.phase) != "docking":
		_status_note = "Start manual docking first."
		refresh()
		return
	campaign.adjust_docking(field, delta)
	refresh()


func _on_dock_hold_pressed() -> void:
	if campaign == null:
		return
	if str(campaign.phase) != "docking":
		_status_note = "Start manual docking first."
		refresh()
		return
	var ds: Dictionary = campaign.dock_state
	var mode := str(ds.get("mode", "manual"))
	var lim: Dictionary = Rules.docking_limits(mode)
	var r: Dictionary = campaign.step_docking(float(lim.get("hold_s", 1.5)) + float(lim.get("hard_dock_s", 2.0)))
	_status_note = str(r.get("reason", ""))
	_autosave_flight_phase("docking")
	refresh()


func _on_dock_abort_pressed() -> void:
	fleet_abort_dock()


func _on_pump_pressed(rate: float) -> void:
	_pump_rate = clampf(rate, 0.5, 2.0)
	refresh()


func _on_warp_pressed(warp: float) -> void:
	if WARPS.has(warp):
		_transfer_warp = warp
	refresh()


func _on_transfer_mode_pressed() -> void:
	_transfer_manual = not _transfer_manual
	refresh()


func _on_transfer_start_pressed() -> void:
	if campaign == null:
		return
	var before_phase := str(campaign.phase)
	if before_phase == "docked" or before_phase == "transfer_paused":
		if bool(campaign.autopilot_enabled) and not _transfer_manual:
			campaign.auto_transfer(_pump_rate)
			_status_note = campaign.transfer_log[-1] if not campaign.transfer_log.is_empty() else "Transfer complete."
			# Auto transfer finishes in one action: no pump start/stop pair.
			if str(campaign.phase) != "transfer_complete" and str(campaign.phase) != "transfer":
				AudioManager.instance.play_refusal(campaign.calm_note)
		else:
			campaign.start_transfer(_pump_rate, _transfer_warp, true, false)
			_status_note = "Transfer started at %.1f t/s, warp %.0f." % [_pump_rate, _transfer_warp]
			if str(campaign.phase) == "transfer" and before_phase != "transfer":
				AudioManager.instance.play_event("transfer.pump_start")
			else:
				AudioManager.instance.play_refusal(campaign.calm_note)
		_autosave_flight_phase("transfer_burn")
	else:
		_status_note = str(campaign.next_event_summary())
		AudioManager.instance.play_refusal(_status_note)
	refresh()


func _on_transfer_stop_pressed() -> void:
	if campaign == null:
		return
	var was_transfer := str(campaign.phase) == "transfer"
	campaign.stop_transfer()
	_status_note = "Transfer stopped."
	if was_transfer:
		AudioManager.instance.play_event("transfer.pump_stop")
	else:
		AudioManager.instance.play_refusal("No transfer is running.")
	refresh()


func _on_transfer_vent_pressed() -> void:
	if campaign == null:
		return
	var r: Dictionary = campaign.vent_excess()
	_status_note = str(r.get("text", ""))
	refresh()


func _on_plan_burn_pressed() -> void:
	if campaign == null:
		_preview_note = "Start a campaign first."
		refresh()
		return
	if campaign.can_depart():
		var ok: bool = bool(campaign.depart())
		if ok:
			_status_note = "Departure burn complete. Cruise started."
		else:
			_status_note = str(campaign.calm_note)
	else:
		var summ: Dictionary = campaign.plan_burn_summary()
		_status_note = str(summ.get("infeasible_text", ""))
		if _status_note == "":
			_status_note = "Undock the tanker and confirm the departure load."
	refresh()


func _on_result_retry_pressed() -> void:
	fleet_retry_checkpoint()


func _on_result_next_pressed() -> void:
	var cur_mid := selected_mission_id
	if campaign != null:
		cur_mid = str(campaign.mission_id())
	var next_id := CampaignLadderScript.next_mission_id(cur_mid)
	if next_id == "":
		# End of the 15-step ladder: hand the player back to Campaign.
		if CampaignLadderScript.has_mission(cur_mid):
			emit_signal("back_to_campaign_requested", cur_mid)
			return
		next_id = Rules.next_mission_id(cur_mid)
	if next_id == "":
		open_mission_list(true)
		return
	if CampaignLadderScript.has_mission(next_id):
		var next_state := ProgressionScript.step_state(next_id)
		if next_state == ProgressionScript.STEP_FULL_GAME_LOCKED:
			emit_signal("back_to_campaign_requested", next_id)
			return
	campaign = null
	selected_mission_id = next_id
	_show_mission_list = true
	active_tab = "plan"
	_preview_note = ""
	_preview_cache_plan = {}
	refresh()


func _on_result_mission_list_pressed() -> void:
	open_mission_list(true)


# ---------------------------------------------------------------- public wrappers

func fleet_launch_crew() -> bool:
	return campaign != null and str(campaign.phase) == "crew_in_leo"


func fleet_launch_next_tanker() -> Dictionary:
	if campaign == null:
		return {}
	if str(campaign.phase) not in ["crew_in_leo", "tanker_wait"]:
		_status_note = str(campaign.next_event_summary())
		refresh()
		return {}
	if not (campaign.active_tanker() as Dictionary).is_empty() or campaign.attempts_left() <= 0:
		var lr: Dictionary = campaign.launch_next_tanker()
		_status_note = str(lr.get("text", ""))
		refresh()
		return lr
	var res: Dictionary = campaign.skip_to_next_event()
	_status_note = str(res.get("text", ""))
	refresh()
	return res


func fleet_launch_tanker_now() -> Dictionary:
	if campaign == null:
		return {}
	var res: Dictionary = campaign.launch_next_tanker()
	_status_note = str(res.get("text", ""))
	refresh()
	return res


func fleet_auto_dock() -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.auto_dock()
	_status_note = "Hard dock complete." if str(campaign.phase) == "docked" else str(campaign.next_event_summary())
	if str(campaign.phase) != "docked":
		AudioManager.instance.play_refusal(_status_note)
	_autosave_flight_phase("docking")
	refresh()
	return r


func fleet_manual_dock(closing: float = 0.10, lateral: float = 0.05, angle: float = 1.0) -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.manual_dock(closing, lateral, angle)
	_status_note = "Hard dock complete." if str(campaign.phase) == "docked" else str(r.get("reason", campaign.calm_note))
	if str(campaign.phase) != "docked":
		AudioManager.instance.play_refusal(_status_note)
	_autosave_flight_phase("docking")
	refresh()
	return r


func fleet_start_docking(mode: String = "manual", range_m: float = -1.0, closing: float = -1.0, lateral: float = -1.0, angle: float = -1.0) -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.start_docking(mode, range_m, closing, lateral, angle)
	refresh()
	return r


func fleet_step_docking(dt_s: float = 1.0, role: String = "tanker") -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.step_docking(dt_s, role)
	if str(r.get("reason", "")) != "":
		_status_note = str(r.get("reason", ""))
	refresh()
	return r


func fleet_abort_dock() -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.abort_docking()
	_status_note = "Abort to 50 m hold." if not r.is_empty() else str(campaign.calm_note)
	refresh()
	return r


func fleet_adjust_docking(field: String, delta: float) -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.adjust_docking(field, delta)
	refresh()
	return r


func fleet_start_transfer(rate_tps: float = 1.0, warp: float = 5.0, manual: bool = false, auto: bool = true, held_s: float = 0.0) -> Dictionary:
	if campaign == null:
		return {}
	var before_phase := str(campaign.phase)
	_pump_rate = rate_tps
	_transfer_warp = warp
	if manual or not auto:
		campaign.start_transfer(rate_tps, warp, manual, false, held_s)
	else:
		campaign.auto_transfer(rate_tps)
	if str(campaign.phase) == "transfer" and before_phase != "transfer":
		AudioManager.instance.play_event("transfer.pump_start")
	elif str(campaign.phase) != "transfer_complete" and str(campaign.phase) != "transfer" and str(campaign.calm_note) != "":
		AudioManager.instance.play_refusal(str(campaign.calm_note))
	_autosave_flight_phase("transfer_burn")
	if str(campaign.phase) == "transfer_complete" and not campaign.transfer_log.is_empty():
		_status_note = str(campaign.transfer_log[-1])
	elif str(campaign.calm_note) != "":
		_status_note = str(campaign.calm_note)
	refresh()
	return campaign.transfer_state


func fleet_auto_transfer(rate_tps: float = 1.0) -> Dictionary:
	return fleet_start_transfer(rate_tps, 5.0, false, true, 0.0)


func fleet_step_transfer(dt_s: float) -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.step_transfer(dt_s)
	if str(campaign.phase) == "transfer_complete" and not campaign.transfer_log.is_empty():
		_status_note = str(campaign.transfer_log[-1])
	refresh()
	return r


func fleet_stop_transfer() -> Dictionary:
	if campaign == null:
		return {}
	var was_transfer := str(campaign.phase) == "transfer"
	var r: Dictionary = campaign.stop_transfer()
	_status_note = "Transfer stopped."
	if was_transfer:
		AudioManager.instance.play_event("transfer.pump_stop")
	elif r.is_empty():
		AudioManager.instance.play_refusal("No transfer is running.")
	refresh()
	return r


func fleet_vent() -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.vent_excess()
	_status_note = str(r.get("text", ""))
	refresh()
	return r


func fleet_undock() -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.undock_active_tanker()
	_status_note = str(r.get("text", campaign.calm_note))
	refresh()
	return r


func fleet_depart() -> bool:
	if campaign == null:
		return false
	if campaign.can_depart():
		var ok: bool = bool(campaign.depart())
		_status_note = "Departure burn complete. Cruise started." if ok else str(campaign.calm_note)
		refresh()
		return ok
	var summ: Dictionary = campaign.plan_burn_summary()
	_status_note = str(summ.get("infeasible_text", ""))
	if _status_note == "":
		_status_note = "Undock the tanker and confirm the departure load."
	refresh()
	return false


func fleet_skip() -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.skip_to_next_event()
	_status_note = str(r.get("text", ""))
	refresh()
	return r


func fleet_hold_abort() -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.hold_or_abort()
	_status_note = str(r.get("text", ""))
	refresh()
	return r


func fleet_add_tanker() -> Dictionary:
	if campaign == null:
		return {}
	var r: Dictionary = campaign.add_tanker_planned()
	_status_note = str(r.get("text", ""))
	refresh()
	return r


func fleet_retry_checkpoint() -> bool:
	var restored = FleetCampaignScript.retry_from_checkpoint()
	if restored == null or str(restored.phase) == "invalid":
		_status_note = str(restored.calm_note) if restored != null else "No checkpoint to restore."
		refresh()
		return false
	campaign = restored
	_show_mission_list = false
	selected_mission_id = str(campaign.mission_id())
	active_tab = "fleet"
	_status_note = "Restored last checkpoint."
	refresh()
	return true


func retry_checkpoint() -> bool:
	return fleet_retry_checkpoint()


func next_mission() -> void:
	_on_result_next_pressed()


func open_mission_list_view() -> void:
	open_mission_list(true)


# ---------------------------------------------------------------- refresh

func _active_plan() -> Dictionary:
	if campaign != null:
		return campaign.plan
	return _preview_plan()


func _active_mission_dict() -> Dictionary:
	if campaign != null:
		return campaign.mission
	return Rules.get_mission(selected_mission_id)


func _is_results_visible() -> bool:
	return campaign != null and str(campaign.phase) == "results" and not _show_mission_list


func refresh() -> void:
	ensure_built()
	if not visible:
		return
	_preview_cache_plan = {} if campaign == null else _preview_cache_plan
	_maybe_record_campaign_result()
	_update_visibility()
	_refresh_header()
	_refresh_mission_buttons()
	_refresh_overview()
	_rebuild_ship_cards()
	_refresh_fleet_actions()
	_refresh_dock()
	_refresh_fuel()
	_refresh_plan()
	_refresh_timeline()
	_refresh_results()
	_refresh_tabs()


## Round 11B: successful interplanetary arrival completes its ladder step once.
## Replays give 0 XP (SaveStore is idempotent); trial never earns XP here
## because ladder steps 4-15 are full-game locked in the trial.
func _maybe_record_campaign_result() -> void:
	if campaign == null or str(campaign.phase) != "results":
		return
	var res: Dictionary = campaign.results
	if not bool(res.get("success", false)):
		return
	var mid := str(campaign.mission_id())
	var sig := "%s|%.2f" % [mid, float(res.get("met_s", 0.0))]
	if sig == _result_recorded_sig:
		return
	_result_recorded_sig = sig
	if not CampaignLadderScript.has_mission(mid):
		return
	if not EntitlementsScript.is_full_unlocked():
		return
	var step := CampaignLadderScript.get_step_by_mission(mid)
	var elapsed := float(res.get("met_s", 0.0))
	var best_text := "Arrival on rails · %s" % str(res.get("arrival_mode", ""))
	SaveStoreScript.record_mission(mid, {
		"planet_id": str(step.get("world_id", "earth")),
		"completed": true,
		"attempts": 1,
		"best_booster_error": -1.0,
		"best_ship_error": -1.0,
		"best_elapsed": elapsed,
	})
	ProgressionScript.complete_ladder_step(mid, {
		"elapsed": elapsed,
		"best_result": best_text,
	})


func _refresh_tabs() -> void:
	for key in _tab_buttons.keys():
		var b := _tab_buttons[key] as Button
		if b != null:
			_style_button(b, key == active_tab, false)
			b.add_theme_font_size_override("font_size", 11 if _compact else 12)


func _refresh_mission_buttons() -> void:
	for mid in _mission_buttons.keys():
		var b := _mission_buttons[mid] as Button
		if b == null:
			continue
		var m := Rules.get_mission(str(mid))
		var view: Dictionary = Rules.mission_view(m)
		var unlocked: bool = bool(view.get("unlocked", false))
		var line: String = Rules.mission_list_line(view)
		var selected: bool = str(mid) == selected_mission_id and campaign == null
		b.text = ("● " if selected else "") + line
		b.disabled = not unlocked
		_style_button(b, selected and unlocked, false)
		b.add_theme_font_size_override("font_size", 9 if _compact else 10)
		b.custom_minimum_size = Vector2(88.0, 88.0)


func _refresh_header() -> void:
	var text := ""
	if campaign != null:
		var plan: Dictionary = campaign.plan
		var tankers_txt := "Tankers %d/%d" % [campaign.tankers_launched, campaign.tankers_planned]
		if campaign.tankers_lost > 0:
			tankers_txt += " (lost %d" % campaign.tankers_lost
			if campaign.tankers_damaged > 0:
				tankers_txt += ", damaged %d" % campaign.tankers_damaged
			tankers_txt += ")"
		var next_txt := "Next tanker: none"
		if campaign.attempts_left() > 0:
			next_txt = "Next tanker %.1f d" % maxf(0.0, campaign.next_tanker_day - campaign.day)
		elif not (campaign.active_tanker() as Dictionary).is_empty():
			next_txt = "Next tanker: none (active %s)" % str(campaign.active_tanker().get("id", "tanker"))
		var delivered_need_t: float = maxf(1.0, float(plan.get("deficit_kg", 0.0))) / 1000.0
		text = "%s · Delivered %.1f/%.1f t · Crew prop %.1f/%.1f t · Boil-off %.1f t · %s · Window %.1f d" % [
			tankers_txt, campaign.delivered_kg / 1000.0, delivered_need_t, campaign.crew_prop_kg() / 1000.0,
			campaign.required_prop_kg() / 1000.0, campaign.boiloff_kg / 1000.0, next_txt, campaign.window_remaining_days,
		]
	else:
		var plan: Dictionary = _preview_plan()
		var mission: Dictionary = Rules.get_mission(selected_mission_id)
		var n_txt := "Tankers %d planned" % int(plan.get("n_tankers", 0)) if bool(plan.get("feasible", false)) else "Tankers --"
		var status_txt := "Preview %s" % str(mission.get("label", ""))
		text = "%s · %s · p_req %.1f t · Deficit %.1f t · Delivery %.1f t · Crew prop %.1f t · Window %.1f d" % [
			status_txt, n_txt, float(plan.get("p_req_kg", 0.0)) / 1000.0, float(plan.get("deficit_kg", 0.0)) / 1000.0,
			float(plan.get("delivery_kg", 0.0)) / 1000.0, float(plan.get("prop_left_leo_kg", 0.0)) / 1000.0,
			float(plan.get("window_days", 0.0)),
		]
		var lock_txt := Rules.mission_lock_reason(mission)
		if lock_txt != "":
			text += " · " + lock_txt
		elif not bool(plan.get("feasible", false)):
			text += " · " + str(plan.get("infeasible_text", "Mission not practical."))
	var summary := _refs.get("LblHeaderSummary") as Label
	if summary != null:
		summary.text = text


func _refresh_overview() -> void:
	var mission: Dictionary = _active_mission_dict()
	var plan: Dictionary = _active_plan()
	var lbl_m := _refs.get("LblOverviewMission") as Label
	if lbl_m != null:
		if campaign != null:
			lbl_m.text = "Campaign %s %s · class %s · arrival %s · %s" % [
				str(mission.get("label", "")), str(mission.get("name", "")), str(mission.get("mission_class", "")),
				str(mission.get("arrival_mode", "")), str(mission.get("realism_tag", "Mission profile")),
			]
		else:
			lbl_m.text = "Select a mission from the list · realism: %s · arrival on rails" % str(mission.get("realism_tag", "Mission profile"))
	var tankers_lbl := _refs.get("LblHeaderTankers") as Label
	var delivered_lbl := _refs.get("LblHeaderDelivered") as Label
	var crew_lbl := _refs.get("LblHeaderCrewProp") as Label
	var boil_lbl := _refs.get("LblHeaderBoiloff") as Label
	var next_lbl := _refs.get("LblHeaderNextTanker") as Label
	var win_lbl := _refs.get("LblHeaderWindow") as Label
	if campaign != null:
		if tankers_lbl != null:
			tankers_lbl.text = "Tankers %d/%d · lost %d · damaged %d" % [campaign.tankers_launched, campaign.tankers_planned, campaign.tankers_lost, campaign.tankers_damaged]
		if delivered_lbl != null:
			delivered_lbl.text = "Delivered %.1f/%.1f t needed" % [campaign.delivered_kg / 1000.0, maxf(1.0, float(plan.get("deficit_kg", 1.0))) / 1000.0]
		if crew_lbl != null:
			crew_lbl.text = "Crewed ship propellant %.1f / %.1f t required" % [campaign.crew_prop_kg() / 1000.0, campaign.required_prop_kg() / 1000.0]
		if boil_lbl != null:
			boil_lbl.text = "Boil-off %.1f t · profile %s" % [campaign.boiloff_kg / 1000.0, campaign.boiloff_profile]
		if next_lbl != null:
			if campaign.attempts_left() > 0:
				next_lbl.text = "Next tanker ETA %.1f d" % maxf(0.0, campaign.next_tanker_day - campaign.day)
			else:
				next_lbl.text = "Next tanker ETA: none scheduled"
		if win_lbl != null:
			win_lbl.text = "Target window %.1f d remaining of %.1f d" % [campaign.window_remaining_days, float(plan.get("window_days", 0.0))]
	else:
		var n: int = int(plan.get("n_tankers", 0)) if bool(plan.get("feasible", false)) else 0
		if tankers_lbl != null:
			tankers_lbl.text = "Tankers %d planned" % n if bool(plan.get("feasible", false)) else "Tankers --"
		if delivered_lbl != null:
			delivered_lbl.text = "Delivered 0.0 t"
		if crew_lbl != null:
			crew_lbl.text = "Crewed ship propellant %.1f t for p_req %.1f t" % [float(plan.get("prop_left_leo_kg", 0.0)) / 1000.0, float(plan.get("p_req_kg", 0.0)) / 1000.0]
		if boil_lbl != null:
			boil_lbl.text = "Boil-off 0.0 t · profile %s" % str(plan.get("boiloff_profile", "active"))
		if next_lbl != null:
			next_lbl.text = "Next tanker ETA %.1f d at 6-day spacing" % Rules.TANKER_SPACING_DAYS
		if win_lbl != null:
			win_lbl.text = "Target window %.1f d remaining" % float(plan.get("window_days", 0.0))


# ---------------------------------------------------------------- fleet cards

func _rebuild_ship_cards() -> void:
	if _ship_cards == null:
		return
	for child in _ship_cards.get_children():
		_ship_cards.remove_child(child)
		child.queue_free()
	_ship_buttons = {}
	if campaign == null or not (campaign.mission as Dictionary) or (campaign.mission as Dictionary).is_empty():
		_add_label(_ship_cards, "LblNoFleet", "No fleet yet. Choose a mission from the list, open Plan and start the campaign.", 11, InterfaceStyle.SAND)
		return
	if campaign.ships.is_empty():
		_add_label(_ship_cards, "LblNoFleet", "Fleet launches with the crewed ship. Start the campaign in Plan.", 11, InterfaceStyle.SAND)
		return
	for s in campaign.ships:
		if not (s is Dictionary):
			continue
		_build_ship_card(s as Dictionary)


func _build_ship_card(ship: Dictionary) -> void:
	var sid := str(ship.get("id", "ship"))
	var role := str(ship.get("role", "tanker"))
	var is_crew: bool = role == "crewed"
	var selected: bool = sid == _selected_ship_id
	var card := PanelContainer.new()
	card.name = "ShipCard_" + sid
	var accent: Color = InterfaceStyle.SOLAR if is_crew else InterfaceStyle.SKY
	card.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.RAISED if selected else InterfaceStyle.PANEL, accent if selected else InterfaceStyle.HAIRLINE, 8, 4.0, 2 if selected else 1))
	_ship_cards.add_child(card)
	var box := VBoxContainer.new()
	box.name = "ShipBox_" + sid
	box.add_theme_constant_override("separation", 3)
	card.add_child(box)
	var role_lbl := _add_label(box, "LblShipRole_" + sid, ("CREWED SHIP" if is_crew else "TANKER " + sid), 11, accent, false)
	role_lbl.name = "LblShipRole_" + sid
	var info_lbl := _add_label(box, "LblShipInfo_" + sid, "", 10, InterfaceStyle.IVORY)
	info_lbl.name = "LblShipInfo_" + sid
	var design_name: String = str(ship.get("design_id", ""))
	if design_name == "":
		design_name = "Custom stack"
	var docked_txt := ""
	if str(ship.get("docked_with", "")) != "":
		docked_txt = " · docked with %s" % str(ship.get("docked_with", ""))
	info_lbl.text = "%s · %s · %s%s" % [design_name, str(ship.get("location", "")), str(ship.get("state", "")), docked_txt]
	var bar := PropellantBar.new()
	bar.name = "ShipBar_" + sid
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(bar)
	var prop: float = float(ship.get("propellant_kg", 0.0))
	var maxp: float = float(ship.get("propellant_max_kg", 0.0))
	var reserve: float = float(ship.get("reserve_kg", 0.0))
	var required: float = float(campaign.required_prop_kg()) if is_crew else 0.0
	bar.set_values(prop, maxp, reserve, required, accent)
	var prop_lbl := _add_label(box, "LblShipProp_" + sid, "", 10, InterfaceStyle.SAND)
	prop_lbl.name = "LblShipProp_" + sid
	if is_crew:
		prop_lbl.text = "Propellant %.1f / %.1f t · required %.1f t · reserve %.1f t" % [prop / 1000.0, maxp / 1000.0, required / 1000.0, reserve / 1000.0]
	else:
		prop_lbl.text = "Propellant %.1f / %.1f t · deliverable %.1f t · reserve %.1f t" % [prop / 1000.0, maxp / 1000.0, float(ship.get("deliverable_kg", 0.0)) / 1000.0, reserve / 1000.0]
	var btn_row := HBoxContainer.new()
	btn_row.name = "ShipButtons_" + sid
	btn_row.add_theme_constant_override("separation", 4)
	box.add_child(btn_row)
	var btn_manage := _add_button(btn_row, "BtnCardManage_" + sid, "MANAGE", 88.0, 88.0, false, 10)
	btn_manage.pressed.connect(_on_manage_pressed.bind(sid))
	var btn_undock := _add_button(btn_row, "BtnCardUndock_" + sid, "UNDOCK", 88.0, 88.0, false, 10)
	btn_undock.pressed.connect(_on_undock_pressed)
	var btn_transfer := _add_button(btn_row, "BtnCardTransfer_" + sid, "TRANSFER", 88.0, 88.0, false, 10)
	btn_transfer.pressed.connect(_on_transfer_action_pressed.bind(sid))
	_ship_buttons[sid] = {"manage": btn_manage, "undock": btn_undock, "transfer": btn_transfer}


func _refresh_fleet_actions() -> void:
	var has_campaign: bool = campaign != null
	var status := ""
	if campaign != null:
		status = campaign.next_event_summary()
		if campaign.calm_note != "":
			status = campaign.calm_note if status == "" else status + " · " + campaign.calm_note
	if _status_note != "" and campaign != null:
		status = _status_note if status == "" else status + " · " + _status_note
	elif _status_note != "" and campaign == null:
		status = _status_note
	var status_lbl := _refs.get("LblFleetStatus") as Label
	if status_lbl != null:
		status_lbl.text = status if status != "" else "Select a mission to preview its tanker plan."
	var b_launch := _refs.get("BtnLaunchNext") as Button
	if b_launch != null:
		b_launch.disabled = not (campaign != null and str(campaign.phase) in ["crew_in_leo", "tanker_wait"] and campaign.attempts_left() > 0 and (campaign.active_tanker() as Dictionary).is_empty())
		_style_button(b_launch, false, false)
		b_launch.add_theme_font_size_override("font_size", 10)
	var b_add := _refs.get("BtnAddTanker") as Button
	if b_add != null:
		b_add.disabled = not (campaign != null and campaign.tankers_planned < RocketMathScript.MAX_TANKERS and str(campaign.phase) in ["crew_in_leo", "tanker_wait", "ready_departure"])
		var fleet_delivery_kg: float = float(campaign.plan.get("delivery_kg", 0.0)) if campaign != null else 0.0
		b_add.text = "ADD TANKER +1 · +6 d · +%.1f t" % (fleet_delivery_kg / 1000.0)
		_style_button(b_add, false, false)
		b_add.add_theme_font_size_override("font_size", 10)
	var b_manage := _refs.get("BtnManageCrew") as Button
	if b_manage != null:
		b_manage.disabled = not has_campaign
		_style_button(b_manage, false, false)
		b_manage.add_theme_font_size_override("font_size", 10)
	var b_undock := _refs.get("BtnUndockCrew") as Button
	if b_undock != null:
		b_undock.disabled = not (campaign != null and str(campaign.phase) == "transfer_complete")
		_style_button(b_undock, false, false)
		b_undock.add_theme_font_size_override("font_size", 10)
	var b_transfer := _refs.get("BtnTransferCrew") as Button
	if b_transfer != null:
		b_transfer.disabled = not has_campaign
		_style_button(b_transfer, false, false)
		b_transfer.add_theme_font_size_override("font_size", 10)
	for sid in _ship_buttons.keys():
		var pair: Dictionary = _ship_buttons[sid]
		var undock_btn := pair.get("undock") as Button
		var transfer_btn := pair.get("transfer") as Button
		var is_crew: bool = str(sid) == "crew"
		if undock_btn != null:
			var can_undock: bool = campaign != null and ((is_crew and str(campaign.phase) == "transfer_complete") or (not is_crew and str(campaign.phase) == "transfer_complete" and str((campaign.active_tanker() as Dictionary).get("id", "")) == str(sid)))
			undock_btn.disabled = not can_undock
			_style_button(undock_btn, false, false)
			undock_btn.add_theme_font_size_override("font_size", 10)
		if transfer_btn != null:
			transfer_btn.disabled = not has_campaign
			_style_button(transfer_btn, false, false)
			transfer_btn.add_theme_font_size_override("font_size", 10)


# ---------------------------------------------------------------- dock

func _refresh_dock() -> void:
	var target_lbl := _refs.get("LblDockTarget") as Label
	var port_lbl := _refs.get("LblDockPortState") as Label
	var range_lbl := _refs.get("LblDockRange") as Label
	var closing_lbl := _refs.get("LblDockClosing") as Label
	var lateral_lbl := _refs.get("LblDockLateral") as Label
	var angle_lbl := _refs.get("LblDockAngle") as Label
	var active_t: Dictionary = campaign.active_tanker() if campaign != null else {}
	var ds: Dictionary = campaign.dock_state if campaign != null else {}
	var has_controls: bool = campaign != null and not active_t.is_empty() and not ds.is_empty()
	var mode := str(ds.get("mode", "none")) if has_controls else "auto"
	var range_m: float = float(ds.get("range_m", 0.0)) if has_controls else 0.0
	var closing: float = float(ds.get("closing_mps", 0.0)) if has_controls else 0.0
	var lateral: float = float(ds.get("lateral_mps", 0.0)) if has_controls else 0.0
	var angle: float = float(ds.get("angle_deg", 0.0)) if has_controls else 0.0
	var port_state := str(ds.get("port_state", Rules.PORT_READY)) if has_controls else Rules.PORT_READY
	var gate_mode: String = mode if mode in ["auto", "manual"] else "auto"
	var gate: Dictionary = Rules.docking_gate(gate_mode, range_m, closing, lateral, angle)
	if target_lbl != null:
		if has_controls:
			var mission: Dictionary = campaign.mission
			target_lbl.text = "%s %s · Tanker %s · %s" % [str(mission.get("label", "")), str(mission.get("name", "")), str(active_t.get("id", "")), str(campaign.phase)]
		elif campaign != null:
			target_lbl.text = "No active tanker. Launch the next tanker, then auto approach to 10 km and 50 m hold."
		else:
			target_lbl.text = "No active tanker. Start a campaign to use the docking gate."
	if port_lbl != null:
		port_lbl.text = "Port state: %s" % port_state
		var c: Color = InterfaceStyle.PHOSPHOR
		if port_state == Rules.PORT_DAMAGED:
			c = InterfaceStyle.ALERT
		elif port_state == Rules.PORT_SOFT_CAPTURE:
			c = InterfaceStyle.SKY
		elif port_state == Rules.PORT_HARD_DOCK:
			c = InterfaceStyle.SOLAR
		port_lbl.add_theme_color_override("font_color", c)
	if range_lbl != null:
		range_lbl.text = "Range %.0f m · gate 10 km · hold 50 m" % range_m if has_controls else "Range -- · gate 10 km · hold 50 m"
	if closing_lbl != null:
		closing_lbl.text = "Closing %.3f m/s" % closing if has_controls else "Closing -- m/s"
	if lateral_lbl != null:
		lateral_lbl.text = "Lateral %.2f m" % lateral if has_controls else "Lateral -- m"
	if angle_lbl != null:
		angle_lbl.text = "Angle %.2f deg" % angle if has_controls else "Angle -- deg"
	if _dock_reticle != null:
		_dock_reticle.set_values(bool(gate.get("gate_ok", false)) and has_controls, port_state, closing, lateral, angle)
	var can_start_dock: bool = campaign != null and not active_t.is_empty() and str(campaign.phase) in ["tanker_rv", "docking"]
	for nm in ["BtnDockAuto", "BtnDockManual", "BtnDockAbort"]:
		var b := _refs.get(nm) as Button
		if b != null:
			b.disabled = not can_start_dock
			_style_button(b, false, false)
			b.add_theme_font_size_override("font_size", 11)
	var b_hold := _refs.get("BtnDockManualHold") as Button
	if b_hold != null:
		b_hold.disabled = not (campaign != null and str(campaign.phase) == "docking")
		_style_button(b_hold, false, false)
		b_hold.add_theme_font_size_override("font_size", 10)
	for nm in ["BtnDockClosingMinus", "BtnDockClosingPlus", "BtnDockLateralMinus", "BtnDockLateralPlus", "BtnDockAngleMinus", "BtnDockAnglePlus"]:
		var b2 := _refs.get(nm) as Button
		if b2 != null:
			b2.disabled = not (campaign != null and str(campaign.phase) == "docking" and mode == "manual")
			_style_button(b2, false, false)
			b2.add_theme_font_size_override("font_size", 10)


# ---------------------------------------------------------------- fuel

func _refresh_fuel() -> void:
	var crew: Dictionary = campaign.crew_ship() if campaign != null else {}
	var t: Dictionary = campaign.active_tanker() if campaign != null else {}
	var recv: float = float(crew.get("propellant_kg", 0.0))
	var cap: float = float(crew.get("propellant_max_kg", 0.0))
	var rlox: float = float(crew.get("propellant_lox_kg", Rules.lox_kg(recv)))
	var rch4: float = float(crew.get("propellant_ch4_kg", Rules.ch4_kg(recv)))
	var required: float = float(campaign.plan.get("p_req_kg", 0.0)) if campaign != null else 0.0
	var ship_reserve: float = float(campaign.plan.get("ship_reserve_kg", 0.0)) if campaign != null else 0.0
	var set_lbl := func(nm: String, txt: String) -> void:
		var l := _refs.get(nm) as Label
		if l != null:
			l.text = txt
	set_lbl.call("LblFuelReceiver", "RECEIVER crewed ship: %.1f / %.1f t" % [recv / 1000.0, cap / 1000.0] if campaign != null else "RECEIVER --")
	set_lbl.call("LblFuelReceiverLox", "Receiver LOX %.1f t (78.26%%)" % (rlox / 1000.0) if campaign != null else "Receiver LOX --")
	set_lbl.call("LblFuelReceiverCh4", "Receiver CH4 %.1f t (21.74%%)" % (rch4 / 1000.0) if campaign != null else "Receiver CH4 --")
	set_lbl.call("LblFuelReceiverRequired", "Required at departure p_req %.1f t" % (required / 1000.0) if campaign != null else "Required --")
	set_lbl.call("LblFuelReceiverReserve", "Receiver reserve %.1f t" % (ship_reserve / 1000.0) if campaign != null else "Receiver reserve --")
	var donor_prop: float = float(t.get("propellant_kg", 0.0))
	var donor_max: float = float(t.get("propellant_max_kg", 0.0))
	var donor_del_active: float = maxf(0.0, minf(donor_prop - float(t.get("reserve_kg", 0.0)), float(t.get("deliverable_kg", 0.0)))) if not t.is_empty() else 0.0
	var donor_res: float = float(t.get("reserve_kg", 0.0))
	set_lbl.call("LblFuelDonor", "DONOR %s: %.1f / %.1f t" % [str(t.get("id", "")), donor_prop / 1000.0, donor_max / 1000.0] if not t.is_empty() else "DONOR: none docked")
	set_lbl.call("LblFuelDonorDeliverable", "Deliverable %.1f t" % (donor_del_active / 1000.0) if not t.is_empty() else "Deliverable --")
	set_lbl.call("LblFuelDonorLox", "Donor LOX %.1f t" % (float(t.get("propellant_lox_kg", Rules.lox_kg(donor_prop))) / 1000.0) if not t.is_empty() else "Donor LOX --")
	set_lbl.call("LblFuelDonorCh4", "Donor CH4 %.1f t" % (float(t.get("propellant_ch4_kg", Rules.ch4_kg(donor_prop))) / 1000.0) if not t.is_empty() else "Donor CH4 --")
	var target_kg: float = 0.0
	var deficit: float = maxf(0.0, required - recv) if campaign != null else 0.0
	if campaign != null and not t.is_empty():
		if bool(campaign.plan.get("full_transfer", false)):
			target_kg = donor_del_active
		else:
			target_kg = minf(deficit, donor_del_active)
	set_lbl.call("LblFuelTarget", "Target min(deficit %.1f t, deliverable %.1f t) = %.1f t" % [deficit / 1000.0, donor_del_active / 1000.0, target_kg / 1000.0] if campaign != null else "Target --")
	var mode_txt := "MANUAL" if _transfer_manual else "AUTO"
	set_lbl.call("LblTransferMode", "Pump mode: %s · pump %.1f t/s · warp %.0f · %s" % [mode_txt, _pump_rate, _transfer_warp, "auto transfer at 5x" if not _transfer_manual else "manual hold risk applies"])
	var remaining_for_eta: float = target_kg
	if campaign != null and not campaign.transfer_state.is_empty() and not bool(campaign.transfer_state.get("done", false)):
		remaining_for_eta = float(campaign.transfer_state.get("remaining_kg", target_kg))
	var eta_warp: float = 5.0 if (not _transfer_manual and bool(campaign.autopilot_enabled if campaign != null else _autopilot_pref)) else _transfer_warp
	var eta: float = Rules.transfer_eta_seconds(remaining_for_eta, _pump_rate, eta_warp)
	set_lbl.call("LblTransferEta", "ETA %.1f s for %.1f t at %.1f t/s, warp %.0f" % [eta, remaining_for_eta / 1000.0, _pump_rate, eta_warp])
	var state_txt := "Pump idle."
	if campaign != null:
		match str(campaign.phase):
			"transfer", "transfer_paused":
				state_txt = "Transfer %s at %.1f t/s, warp %.0f" % ["paused" if str(campaign.phase) == "transfer_paused" else "running", float(campaign.transfer_state.get("rate_tps", _pump_rate)), float(campaign.transfer_state.get("warp", _transfer_warp))]
				if bool(campaign.transfer_state.get("leak_active", false)):
					state_txt += " · leak/freeze %s, rate halved, lost %.1f t" % [str(campaign.transfer_state.get("leak_kind", "")), float(campaign.transfer_state.get("leak_loss_kg", 0.0)) / 1000.0]
			"transfer_complete":
				state_txt = "Transfer complete. Vent excess if needed, then undock."
			"docked":
				state_txt = "Tanker hard docked. START to transfer."
			"tanker_rv", "docking":
				state_txt = "Dock the tanker before transfer."
			_:
				state_txt = str(campaign.next_event_summary())
	set_lbl.call("LblTransferRateState", state_txt)
	var log_lines: Array = []
	if campaign != null:
		for line in campaign.transfer_log:
			log_lines.append(str(line))
		var ev_added := 0
		for i in range(campaign.events.size() - 1, -1, -1):
			var ev: Dictionary = campaign.events[i]
			var typ := str(ev.get("type", ""))
			if typ in ["transfer_failure", "vent", "add_tanker", "transfer_stopped", "transfer_started"]:
				log_lines.append(str(ev.get("text", "")))
				ev_added += 1
				if ev_added >= 4:
					break
	if log_lines.is_empty():
		log_lines.append("No transfer log yet.")
	var log_lbl := _refs.get("TransferLog") as Label
	if log_lbl != null:
		log_lbl.text = "\n".join(log_lines)
	# Selected pump / warp button styles.
	for ps in [["BtnPump05", 0.5], ["BtnPump10", 1.0], ["BtnPump20", 2.0]]:
		var b := _refs.get(str(ps[0])) as Button
		if b != null:
			_style_button(b, absf(_pump_rate - float(ps[1])) < 0.001, false)
			b.add_theme_font_size_override("font_size", 11)
	for ws in [["BtnTransferWarp1", 1.0], ["BtnTransferWarp5", 5.0], ["BtnTransferWarp10", 10.0], ["BtnTransferWarp25", 25.0]]:
		var b := _refs.get(str(ws[0])) as Button
		if b != null:
			_style_button(b, absf(_transfer_warp - float(ws[1])) < 0.001, false)
			b.add_theme_font_size_override("font_size", 11)
	var b_start := _refs.get("BtnTransferStart") as Button
	if b_start != null:
		b_start.disabled = not (campaign != null and str(campaign.phase) in ["docked", "transfer_paused"])
		_style_button(b_start, false, true)
		b_start.add_theme_font_size_override("font_size", 12)
	var b_stop := _refs.get("BtnTransferStop") as Button
	if b_stop != null:
		b_stop.disabled = not (campaign != null and str(campaign.phase) == "transfer")
		_style_button(b_stop, false, false)
		b_stop.add_theme_font_size_override("font_size", 11)
	var b_vent := _refs.get("BtnTransferVent") as Button
	if b_vent != null:
		b_vent.disabled = not (campaign != null and str(campaign.phase) != "results")
		_style_button(b_vent, false, false)
		b_vent.add_theme_font_size_override("font_size", 11)
	var b_mode := _refs.get("BtnTransferMode") as Button
	if b_mode != null:
		b_mode.text = "MODE: MANUAL" if _transfer_manual else "MODE: AUTO"
		b_mode.disabled = not (campaign != null and str(campaign.phase) in ["docked", "transfer_paused"])
		_style_button(b_mode, _transfer_manual, false)
		b_mode.add_theme_font_size_override("font_size", 10)
	var b_add := _refs.get("BtnAddTankerFuel") as Button
	if b_add != null:
		b_add.disabled = not (campaign != null and campaign.tankers_planned < RocketMathScript.MAX_TANKERS and str(campaign.phase) in ["crew_in_leo", "tanker_wait", "ready_departure"])
		var add_delivery_kg: float = float(campaign.plan.get("delivery_kg", 0.0)) if campaign != null else float(_preview_plan().get("delivery_kg", 0.0))
		b_add.text = "ADD TANKER +1 · +6 d · +%.1f t" % (add_delivery_kg / 1000.0)
		_style_button(b_add, false, false)
		b_add.add_theme_font_size_override("font_size", 10)


# ---------------------------------------------------------------- plan

func _refresh_plan() -> void:
	var mission: Dictionary = _active_mission_dict()
	var plan: Dictionary = _active_plan()
	var set_lbl := func(nm: String, txt: String) -> void:
		var l := _refs.get(nm) as Label
		if l != null:
			l.text = txt
	var tutorial: bool = bool(plan.get("tutorial", false))
	var label := str(mission.get("label", ""))
	var name := str(mission.get("name", ""))
	var arrival := str(mission.get("arrival_mode", ""))
	var realism := str(mission.get("realism_tag", "Mission profile"))
	var dv: float = float(plan.get("dv_budget", 0.0))
	var dv_req: float = float(plan.get("dv_required", dv * RocketMathScript.MARGIN))
	var transit: float = float(plan.get("transit_days", 0.0))
	var window_days: float = float(plan.get("window_days", 0.0))
	var burn_dur: float = float(plan.get("burn_duration_s", 0.0))
	var profile := str(plan.get("boiloff_profile", "active"))
	var rate: float = Rules.boiloff_rate_per_day(profile)
	var payload: float = _payload_kg if campaign == null else float(campaign.plan.get("payload_kg", _payload_kg))
	if campaign != null:
		var summ: Dictionary = campaign.plan_burn_summary()
		var window_rem: float = float(summ.get("window_remaining_days", window_days))
		set_lbl.call("LblPlanTarget", "Target %s %s · %s" % [label, name, str(mission.get("destination", "")).capitalize()])
		set_lbl.call("LblPlanArrivalMode", "Arrival mode: %s · resolved on rails" % arrival)
		set_lbl.call("LblPlanRealism", "Realism: %s" % realism)
		set_lbl.call("LblPlanWindow", "Target window %.0f d · %.1f d remaining · transit %.0f d" % [window_days, window_rem, transit])
		set_lbl.call("LblPlanDv", "dv budget %.0f m/s · required with 1.05 margin %.0f m/s" % [dv, dv_req])
		if tutorial:
			set_lbl.call("LblPlanBurnDuration", "Tutorial coast %.0f d · one tanker full transfer · return to Earth" % transit)
		else:
			set_lbl.call("LblPlanBurnDuration", "Arrival burn duration %.1f s · boil-off profile %s (%.4f per day)" % [burn_dur, profile, rate])
		set_lbl.call("LblPlanNeeded", "Required propellant p_req %.1f t · deficit %.1f t · tankers %d planned" % [float(summ.get("required_prop_kg", 0.0)) / 1000.0, float(campaign.plan.get("deficit_kg", 0.0)) / 1000.0, int(summ.get("tankers_planned", 0))])
		set_lbl.call("LblPlanOnboard", "Onboard propellant %.1f t · departure load %.1f t" % [float(summ.get("onboard_kg", 0.0)) / 1000.0, campaign.crew_prop_kg() / 1000.0])
		var margin_kg: float = float(summ.get("margin_kg", 0.0))
		set_lbl.call("LblPlanMargin", "Margin %s%.1f t · reserve %.1f t · payload %.1f t" % ["+" if margin_kg >= 0.0 else "", margin_kg / 1000.0, float(summ.get("reserve_kg", 0.0)) / 1000.0, payload / 1000.0])
		set_lbl.call("LblPlanPayload", "Payload loaded in LEO after refuelling: %.1f t selected · launch payload 0 kg" % (payload / 1000.0))
		var inf_txt: String = str(summ.get("infeasible_text", ""))
		if inf_txt == "":
			match str(campaign.phase):
				"docked", "transfer", "transfer_paused", "transfer_complete":
					if campaign.crew_prop_kg() + 0.5 >= campaign.required_prop_kg():
						inf_txt = "Undock the tanker to depart."
					else:
						inf_txt = "Need %.1f t more: add 1 tanker" % (campaign.remaining_deficit_kg() / 1000.0)
				"crew_in_leo", "tanker_wait":
					if campaign.remaining_deficit_kg() > 0.5:
						inf_txt = "Need %.1f t more: add 1 tanker" % (campaign.remaining_deficit_kg() / 1000.0)
					else:
						inf_txt = "Departure ready."
				"ready_departure":
					inf_txt = "Departure ready. Execute burn."
				"cruise":
					inf_txt = "Cruise to arrival day %.1f." % campaign.arrival_day
				"results":
					inf_txt = str(campaign.results.get("calm_text", "Mission complete."))
		if _status_note != "" and str(campaign.phase) != "results":
			inf_txt = _status_note if inf_txt == "" else inf_txt + " · " + _status_note
		set_lbl.call("LblPlanInfeasible", inf_txt)
	else:
		var m_view: Dictionary = Rules.mission_view(mission)
		var lock_txt: String = str(m_view.get("lock_reason", ""))
		set_lbl.call("LblPlanTarget", "Target %s %s · %s" % [label, name, str(mission.get("destination", "")).capitalize()])
		set_lbl.call("LblPlanArrivalMode", "Arrival mode: %s · resolved on rails" % arrival)
		set_lbl.call("LblPlanRealism", "Realism: %s" % realism)
		set_lbl.call("LblPlanWindow", "Target window %.0f d · transit %.0f d" % [window_days, transit])
		set_lbl.call("LblPlanDv", "dv budget %.0f m/s · required with 1.05 margin %.0f m/s" % [dv, dv_req])
		if tutorial:
			set_lbl.call("LblPlanBurnDuration", "Tutorial coast %.0f d · one tanker full transfer · return to Earth" % transit)
		else:
			set_lbl.call("LblPlanBurnDuration", "Arrival burn duration %.1f s · boil-off profile %s (%.4f per day)" % [burn_dur, profile, rate])
		set_lbl.call("LblPlanNeeded", "Required propellant p_req %.1f t · deficit %.1f t · tankers needed %d" % [float(plan.get("p_req_kg", 0.0)) / 1000.0, float(plan.get("deficit_kg", 0.0)) / 1000.0, int(plan.get("n_tankers", 0))])
		set_lbl.call("LblPlanOnboard", "Crewed ship propellant in LEO %.1f t · departure load %.1f t" % [float(plan.get("prop_left_leo_kg", 0.0)) / 1000.0, float(plan.get("departure_load_kg", 0.0)) / 1000.0])
		set_lbl.call("LblPlanMargin", "Tank capacity %.1f t · reserve %.1f t · payload %.1f t · tanker delivery %.1f t" % [float(plan.get("ship_tank_kg", 0.0)) / 1000.0, float(plan.get("ship_reserve_kg", 0.0)) / 1000.0, payload / 1000.0, float(plan.get("delivery_kg", 0.0)) / 1000.0])
		set_lbl.call("LblPlanPayload", "Payload loaded in LEO after refuelling: %.1f t selected · launch payload 0 kg" % (payload / 1000.0))
		var inf_txt := ""
		if lock_txt != "":
			inf_txt = lock_txt
		elif not bool(plan.get("feasible", false)):
			inf_txt = str(plan.get("infeasible_text", plan.get("message", "Mission not practical.")))
		elif _preview_note != "":
			inf_txt = _preview_note
		else:
			inf_txt = "Plan ready. Start campaign to launch the crewed ship to LEO."
		set_lbl.call("LblPlanInfeasible", inf_txt)
	var b_start := _refs.get("BtnStartCampaign") as Button
	if b_start != null:
		if campaign != null:
			b_start.disabled = true
			b_start.text = "CAMPAIGN ACTIVE"
		else:
			var view: Dictionary = Rules.mission_view(mission)
			var can_start: bool = bool(plan.get("feasible", false)) and bool(view.get("unlocked", false))
			b_start.disabled = not can_start
			b_start.text = "START CAMPAIGN"
		_style_button(b_start, false, true)
		b_start.add_theme_font_size_override("font_size", 12)
	var b_payload := _refs.get("BtnPayloadToggle") as Button
	if b_payload != null:
		b_payload.text = "PAYLOAD: 0 kg" if _payload_kg <= 50000.0 else "PAYLOAD: 100 t"
		b_payload.disabled = campaign != null
		_style_button(b_payload, false, false)
		b_payload.add_theme_font_size_override("font_size", 11)
	var b_auto := _refs.get("BtnAutopilotToggle") as Button
	if b_auto != null:
		var auto_on: bool = bool(campaign.autopilot_enabled) if campaign != null else _autopilot_pref
		b_auto.text = "AUTOPILOT: ON" if auto_on else "AUTOPILOT: OFF"
		b_auto.disabled = false
		_style_button(b_auto, auto_on, false)
		b_auto.add_theme_font_size_override("font_size", 10)
	var b_burn := _refs.get("BtnPlanBurn") as Button
	if b_burn != null:
		var can_exec: bool = false
		if campaign != null:
			var s2: Dictionary = campaign.plan_burn_summary()
			can_exec = bool(s2.get("can_execute", false))
		b_burn.text = "EXECUTE BURN" if can_exec else "PLAN BURN"
		b_burn.disabled = not (campaign != null and str(campaign.phase) != "results")
		_style_button(b_burn, can_exec, false)
		b_burn.add_theme_font_size_override("font_size", 11)
	var b_add := _refs.get("BtnAddTankerPlan") as Button
	if b_add != null:
		b_add.disabled = not (campaign != null and campaign.tankers_planned < RocketMathScript.MAX_TANKERS and str(campaign.phase) in ["crew_in_leo", "tanker_wait", "ready_departure"])
		var plan_delivery_kg: float = float(plan.get("delivery_kg", 0.0))
		b_add.text = "ADD TANKER +1 · +6 d · +%.1f t" % (plan_delivery_kg / 1000.0)
		_style_button(b_add, false, false)
		b_add.add_theme_font_size_override("font_size", 10)


# ---------------------------------------------------------------- timeline / results

func _refresh_timeline() -> void:
	var lbl := _refs.get("LblTimeline") as Label
	if lbl != null:
		if campaign != null:
			lbl.text = "Timeline · day %.1f · MET %.1f d · %s" % [campaign.day, campaign.met_s / 86400.0, campaign.next_event_summary()]
		else:
			lbl.text = "Select a mission, then open Plan to start the campaign."
	var b_skip := _refs.get("BtnSkipEvent") as Button
	if b_skip != null:
		b_skip.disabled = not (campaign != null and str(campaign.phase) not in ["ready", "infeasible", "locked", "results", "invalid"])
		_style_button(b_skip, false, false)
		b_skip.add_theme_font_size_override("font_size", 9 if _compact else 10)
	var b_hold := _refs.get("BtnHoldTimeline") as Button
	if b_hold != null:
		b_hold.disabled = not (campaign != null and str(campaign.phase) in ["docking", "transfer", "cruise", "burn"])
		_style_button(b_hold, false, false)
		b_hold.add_theme_font_size_override("font_size", 11)
	var b_abort := _refs.get("BtnAbortTimeline") as Button
	if b_abort != null:
		b_abort.disabled = not (campaign != null and str(campaign.phase) in ["docking", "transfer", "cruise", "burn", "tanker_rv"])
		_style_button(b_abort, false, false)
		b_abort.add_theme_font_size_override("font_size", 11)


func _refresh_results() -> void:
	if campaign == null or campaign.results.is_empty():
		return
	var r: Dictionary = campaign.results
	var set_lbl := func(nm: String, txt: String) -> void:
		var l := _refs.get(nm) as Label
		if l != null:
			l.text = txt
	set_lbl.call("LblResultObjective", "Objective: " + str(r.get("objective", "")))
	var outcome_lbl := _refs.get("LblResultOutcome") as Label
	if outcome_lbl != null:
		outcome_lbl.text = str(r.get("result", "MISSION FAILED"))
		outcome_lbl.add_theme_color_override("font_color", InterfaceStyle.PHOSPHOR if bool(r.get("success", false)) else InterfaceStyle.ALERT)
	set_lbl.call("LblResultReason", str(r.get("calm_text", "")))
	set_lbl.call("LblResultMet", "MET %.2f d (%.0f s)" % [float(r.get("met_days", 0.0)), float(r.get("met_s", 0.0))])
	set_lbl.call("LblResultTankers", "Tankers launched %d · lost %d · damaged %d · delivered %.1f t" % [int(r.get("tankers_launched", 0)), int(r.get("tankers_lost", 0)), int(r.get("tankers_damaged", 0)), float(r.get("delivered_t", 0.0))])
	set_lbl.call("LblResultPropellant", "Propellant remaining %.1f t · reserve %.1f t" % [float(r.get("remaining_t", 0.0)), float(r.get("reserve_t", 0.0))])
	set_lbl.call("LblResultBoiloff", "Boil-off %.1f t" % float(r.get("boiloff_t", 0.0)))
	set_lbl.call("LblResultDockError", "Max docking error %.2f m lateral · %.2f deg" % [float(r.get("max_docking_error_m", 0.0)), float(r.get("max_docking_error_deg", 0.0))])
	set_lbl.call("LblResultTransferRate", "Max transfer rate %.1f t/s" % float(r.get("max_transfer_rate_tps", 0.0)))
	set_lbl.call("LblResultRealism", "Realism: " + str(r.get("realism_tag", "Mission profile")))
	set_lbl.call("LblResultArrivalMethod", "Arrival mode: %s · flown: no · resolved on rails" % str(r.get("arrival_mode", "")))
	set_lbl.call("LblResultArrivalCard", str(r.get("arrival_card", "")))
	var b_next := _refs.get("BtnResultNext") as Button
	if b_next != null:
		var cur_mid := str(campaign.mission_id())
		var next_mid := CampaignLadderScript.next_mission_id(cur_mid)
		var next_step := CampaignLadderScript.get_step_by_mission(next_mid)
		if not next_step.is_empty():
			b_next.text = "Next: step %d — %s" % [int(next_step.get("step", 0)), str(next_step.get("title", ""))]
			b_next.disabled = false
		elif CampaignLadderScript.has_mission(cur_mid):
			b_next.text = "Back to Campaign"
			b_next.disabled = false
		else:
			b_next.text = "NEXT MISSION"
			b_next.disabled = Rules.next_mission_id(cur_mid) == ""
		_style_button(b_next, false, false)
		b_next.add_theme_font_size_override("font_size", 10 if _compact else 11)
	var b_retry := _refs.get("BtnResultRetry") as Button
	if b_retry != null:
		_style_button(b_retry, false, true)
		b_retry.add_theme_font_size_override("font_size", 10 if _compact else 11)
	var b_mlist := _refs.get("BtnResultMissionList") as Button
	if b_mlist != null:
		_style_button(b_mlist, false, false)
		b_mlist.add_theme_font_size_override("font_size", 10 if _compact else 11)


# ---------------------------------------------------------------- process / input

func _process(delta: float) -> void:
	if not visible or campaign == null:
		return
	if str(campaign.phase) == "transfer":
		campaign.step_transfer(delta)
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey):
		return
	var kev := event as InputEventKey
	if not kev.pressed or kev.echo:
		return
	if str(campaign.phase) == "results":
		return
	match kev.keycode:
		KEY_1:
			set_tab("fleet")
			get_viewport().set_input_as_handled()
		KEY_2:
			set_tab("dock")
			get_viewport().set_input_as_handled()
		KEY_3:
			set_tab("fuel")
			get_viewport().set_input_as_handled()
		KEY_4:
			set_tab("plan")
			get_viewport().set_input_as_handled()
		KEY_S:
			fleet_skip()
			get_viewport().set_input_as_handled()
		KEY_D:
			fleet_auto_dock()
			get_viewport().set_input_as_handled()
		KEY_T:
			_on_transfer_action_pressed("crew")
			get_viewport().set_input_as_handled()
		KEY_P:
			_on_plan_burn_pressed()
			get_viewport().set_input_as_handled()
