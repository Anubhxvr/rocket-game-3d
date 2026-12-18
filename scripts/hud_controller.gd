class_name HUDController
extends Control

static func _b(v) -> bool:
	return true if v else false

## Round 3 flight HUD: Simple and Pro views, one-at-a-time warnings, first-flight
## hints, short visual beats, map toggle and the legacy telemetry nodes used by
## the flight code and checks. Text is cached: labels are written only on change.

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const GuidanceShipScript = preload("res://scripts/guidance_ship.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")
const OrbitMapScript = preload("res://scripts/orbit_map.gd")
const OrbitalSessionScript = preload("res://scripts/orbital_session.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const HapticsScript = preload("res://scripts/haptics.gd")
const MotionScript = preload("res://scripts/motion.gd")
const HelpContentScript = preload("res://scripts/help_content.gd")
const Round14FlightUIScript = preload("res://scripts/round14_flight_ui.gd")
const UiDepthScript = preload("res://scripts/ui_depth.gd")

const AMBER := Color(1.0, 0.72, 0.2)
const RED := Color(1.0, 0.35, 0.3)
const TEXT_MAIN := Color(0.97, 0.98, 1.0)
const TEXT_DIM := Color(0.62, 0.78, 0.9)
const WARNING_PRIORITY := ["crash_imminent", "out_of_fuel", "off_course", "low_twr", "low_fuel"]
const HINT_IDS := ["steer", "throttle", "stage", "map", "warp", "lights", "target", "landing"]
const PHONE_REF := Vector2(874.0, 402.0)
const PHONE_SAFE_LEFT := 62.0
const PHONE_SAFE_RIGHT := 62.0
const PHONE_SAFE_TOP := 8.0
const PHONE_SAFE_BOTTOM := 21.0
const HINT_DURATION := 3.5
const HINT_FADE := 0.6
const BEAT_COLORS := {
	"launch": Color("FFB454"),
	"staging": Color("8FC7E8"),
	"touchdown": Color("74E0A8"),
	"blocked": Color("FF5C5C"),
}

## Round 7 phone HUD chip: visual rect follows the brief; hit rect is >=88 px.
class HudChip extends Control:
	signal pressed
	var label_text: String = ""
	var icon_name: String = ""
	var accent: Color = Color("FFB454")
	var active: bool = false
	var visual_size: Vector2 = Vector2(56, 56)
	var hit_size: float = 88.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(hit_size, hit_size)
		size = Vector2(hit_size, hit_size)

	var visual_local: Rect2 = Rect2()

	func set_visual_rect(rect: Rect2, safe: Rect2 = Rect2()) -> void:
		visual_size = rect.size
		hit_size = maxf(88.0, maxf(rect.size.x, rect.size.y))
		size = Vector2(hit_size, hit_size)
		position = rect.get_center() - Vector2(hit_size, hit_size) * 0.5
		if safe.size.x > 0.0 and safe.size.y > 0.0:
			position.x = clampf(position.x, safe.position.x, maxf(safe.position.x, safe.end.x - hit_size))
			position.y = clampf(position.y, safe.position.y, maxf(safe.position.y, safe.end.y - hit_size))
		visual_local = Rect2(rect.position - position, rect.size)
		queue_redraw()

	func get_visual_rect() -> Rect2:
		return Rect2(get_global_rect().position + visual_local.position, visual_local.size)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				pressed.emit()
				accept_event()

	func _draw() -> void:
		var vr := visual_local if visual_local.size.x > 0.0 else Rect2((size - visual_size) * 0.5, visual_size)
		var sb := InterfaceStyle.panel_box(Color(0.07, 0.065, 0.06, 0.90), accent if active else InterfaceStyle.HAIRLINE, 12, 4.0, 2 if active else 1)
		sb.shadow_size = 0
		draw_style_box(sb, vr)
		var icon_rect := Rect2(vr.position + Vector2(vr.size.x * 0.5 - 10.0, 7.0), Vector2(20.0, 20.0))
		if icon_name != "":
			InterfaceStyle.draw_icon(self, icon_name, icon_rect, accent if active else InterfaceStyle.SAND, 1.8)
		var font := InterfaceStyle.body_font(600)
		var fs := 11
		var lines := label_text.split("\n")
		var y := vr.position.y + vr.size.y - 8.0 - float(lines.size() - 1) * 12.0
		for line in lines:
			draw_string(font, Vector2(vr.position.x, y), line, HORIZONTAL_ALIGNMENT_CENTER, vr.size.x, fs, InterfaceStyle.IVORY if active else InterfaceStyle.SAND)
			y += 12.0

# Legacy telemetry labels (kept for flight code and checks).
@onready var lbl_vehicle_name: Label = $TopBar/HBox/LblVehicle
@onready var lbl_flight_phase: Label = $TopBar/HBox/LblPhase
@onready var lbl_mission_time: Label = $TopBar/HBox/LblTime
@onready var lbl_control_mode: Label = $TopBar/HBox/LblControlMode
@onready var lbl_camera_mode: Label = $TopBar/HBox/LblCamMode

@onready var lbl_alt: Label = $TelemetryPanel/VBox/LblAlt
@onready var lbl_clearance: Label = $TelemetryPanel/VBox/LblClearance
@onready var lbl_v_speed: Label = $TelemetryPanel/VBox/LblVSpeed
@onready var lbl_h_speed: Label = $TelemetryPanel/VBox/LblHSpeed
@onready var lbl_total_speed: Label = $TelemetryPanel/VBox/LblTotalSpeed
@onready var lbl_q_pressure: Label = $TelemetryPanel/VBox/LblQ
@onready var bar_throttle: ProgressBar = $TelemetryPanel/VBox/ThrottleBar
@onready var bar_fuel: ProgressBar = $TelemetryPanel/VBox/FuelBar
@onready var lbl_fuel: Label = $TelemetryPanel/VBox/LblFuel

@onready var lbl_booster_phase: Label = $RecoveryPanel/VBox/BoosterBox/LblBPhase
@onready var lbl_booster_dist: Label = $RecoveryPanel/VBox/BoosterBox/LblBDist
@onready var lbl_booster_status: Label = $RecoveryPanel/VBox/BoosterBox/LblBStatus
@onready var lbl_ship_phase: Label = $RecoveryPanel/VBox/ShipBox/LblSPhase
@onready var lbl_ship_dist: Label = $RecoveryPanel/VBox/ShipBox/LblSDist
@onready var lbl_ship_status: Label = $RecoveryPanel/VBox/ShipBox/LblSStatus

@onready var banner_panel: PanelContainer = $NotificationBanner
@onready var lbl_banner: Label = $NotificationBanner/LblNotification
@onready var warning_panel: PanelContainer = $WarningBanner
@onready var lbl_warning_icon: Label = $WarningBanner/HBox/LblWarningIcon
@onready var lbl_warning_text: Label = $WarningBanner/HBox/LblWarningText
@onready var hint_panel: PanelContainer = $HintPanel
@onready var lbl_hint: Label = $HintPanel/LblHint
@onready var navball_control: Control = $NavballContainer/Navball
@onready var map_control: Control = $MapContainer/RadarMap
@onready var map_container: PanelContainer = $MapContainer
@onready var navball_container: PanelContainer = $NavballContainer
@onready var simple_cluster: PanelContainer = $SimpleCluster
@onready var pro_panel: PanelContainer = $TelemetryPanel
@onready var recovery_panel: PanelContainer = $RecoveryPanel
@onready var lbl_objective: Label = $SimpleCluster/VBox/LblObjective
@onready var lbl_alt_cap: Label = $SimpleCluster/VBox/BigRow/AltBox/LblAltCap
@onready var lbl_alt_big: Label = $SimpleCluster/VBox/BigRow/AltBox/LblAltBig
@onready var lbl_speed_cap: Label = $SimpleCluster/VBox/BigRow/SpeedBox/LblSpeedCap
@onready var lbl_speed_big: Label = $SimpleCluster/VBox/BigRow/SpeedBox/LblSpeedBig
@onready var lbl_throttle_big: Label = $SimpleCluster/VBox/BottomRow/LblThrottleBig
@onready var lbl_stage_big: Label = $SimpleCluster/VBox/BottomRow/LblStageBig

var banner_timer: float = 0.0
var _banner_alpha: float = 0.0

# Voice caption (same words as the callout; always shown, even when muted).
var caption_panel: PanelContainer = null
var lbl_caption: Label = null
var _caption_timer: float = 0.0
var _caption_alpha: float = 0.0
var last_caption_text: String = ""
var caption_updates: int = 0

# Vehicle & System references
var active_vehicle: FlightControllerScript = null
var booster_vehicle: FlightControllerScript = null
var ship_vehicle: FlightControllerScript = null
# Round 9: 1-4 stage stack support (defaults to the two-stage builder stack).
var flight_stage_index: int = 1
var flight_stage_total: int = 2

## Sets the visible flight stage, clamped to a 1-4 stage stack.
func set_flight_stage(stage_index: int, stage_total: int) -> void:
	flight_stage_total = clampi(stage_total, 1, 4)
	flight_stage_index = clampi(stage_index, 1, flight_stage_total)
	_update_phone_chips()

func _stage_counter_text() -> String:
	var idx: int = clampi(flight_stage_index, 1, clampi(flight_stage_total, 1, 4))
	var total: int = clampi(flight_stage_total, 1, 4)
	return "%d/%d" % [idx, total]
var guidance_booster = null
var guidance_ship = null
var game_manager = null
var touch_controls = null

var platform_a_pos := Vector3(900.0, 2.0, 60.0)
var platform_b_pos := Vector3(3500.0, 2.0, -60.0)
var mission_elapsed: float = 0.0
var camera_mode_text: String = "CHASE"

# HUD mode (simple/pro), persisted in SettingsStore.
var hud_mode: String = "simple"

# Caching: labels/bars are written only when their value changes.
var text_updates: int = 0
var _navball_sig: Array = []
var _map_sig: Array = []

# Pro grid labels (created in _build_pro_grid).
var pro_header_flight: Label = null
var pro_header_vehicle: Label = null
var pro_header_orbit: Label = null
var pro_alt: Label = null
var pro_vs: Label = null
var pro_hs: Label = null
var pro_speed: Label = null
var pro_q: Label = null
var pro_clear: Label = null
var pro_fuel: Label = null
var pro_phase: Label = null
var pro_control: Label = null
var pro_time: Label = null
var pro_orbit: Label = null
var pro_sep: Label = null
var pro_booster: Label = null
var pro_ship: Label = null
# Round 14d advanced-only orbit/telemetry detail rows (hidden in Simple).
var pro_period: Label = null
var pro_ecc: Label = null
var pro_inc: Label = null
var pro_node: Label = null
var pro_heat: Label = null

# Warnings.
var _active_warning: Dictionary = {}
var _warning_id: String = ""
var _warning_time: float = 0.0
var _warning_border_color: Color = AMBER

# Hints.
var active_hint: String = ""
var hint_history: Array[String] = []
var _hint_timer: float = 0.0

# Beats.
var last_beat: String = ""
var beat_time: float = 0.0
var beat_duration: float = 0.45
var _beat_color: Color = Color(1.0, 0.78, 0.3)
var _beat_drawing: bool = false

# Map and desktop controls.
var _map_user_visible: bool = true
var _controls_bar: HBoxContainer = null
var _btn_telemetry_toggle: Button = null
var orbit_map: Control = null
var orbit_session = null
var _map_preview_session = null
var _orbit_map_open: bool = false
var show_hints_in_pro: bool = false
var _phone_layout: bool = false
var _phone_scale: float = 1.0
var _stage_chip: HudChip = null
var _map_chip: HudChip = null
var _warp_chip: HudChip = null
var _btn_skip_hints: Button = null
var _btn_hint_help: Button = null
var _motion_values: Dictionary = {}
var _bar_targets: Dictionary = {}
# Round 14 HUD instrument layer (kit gauges, tape, heat module, toasts, flash hook).
var r14_hud = null
var _r14_dv_max: float = 0.0
var _r14_orbit_toast: bool = false
var _r14_maxq_toast: bool = false

func _ready() -> void:
	MotionScript.set_reduced(SettingsStore.reduce_motion())
	game_manager = get_node_or_null("../../GameManager")
	_add_controls()
	_add_touch_controls()
	_build_phone_chips()
	_add_orbit_map()
	_add_caption_panel()
	_build_pro_grid()
	_style_panels()
	lbl_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if banner_panel:
		banner_panel.modulate.a = 0.0
	if warning_panel:
		warning_panel.visible = false
	if hint_panel:
		hint_panel.visible = false
		hint_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		hint_panel.gui_input.connect(_on_hint_gui_input)
	if navball_control:
		navball_control.draw.connect(_on_navball_draw)
	if map_control:
		map_control.draw.connect(_on_map_draw)
	hud_mode = SettingsStore.hud_mode()
	_phone_layout = _is_phone_layout()
	_map_user_visible = not _phone_layout
	_apply_hud_mode()
	_layout_hud()
	if map_container != null:
		map_container.visible = _map_user_visible and not _phone_layout
	_update_controls_visibility()
	MotionScript.attach_tree(self)
	_ensure_round14_hud()

func _ensure_round14_hud() -> void:
	if r14_hud == null or not is_instance_valid(r14_hud):
		r14_hud = Round14FlightUIScript.create_hud_overlay(self)
		add_child(r14_hud)
		r14_hud.apply_tier(int(QualityTier.current_tier))
		r14_hud.apply_layout(size if size.x > 100.0 else Vector2(1280, 720), _phone_layout)

func get_round14_hud():
	_ensure_round14_hud()
	return r14_hud

## Round 14 passive hook: full-screen white/amber contact flash (80-200 ms, 0 -> 0.35 -> 0).
## No gameplay trigger yet; round 17 wires contact physics to call this.
func trigger_contact_flash(amber: bool = false) -> void:
	_ensure_round14_hud()
	if r14_hud != null and r14_hud.has_method("trigger_contact_flash"):
		r14_hud.trigger_contact_flash(amber)

## Round 14 engine heat module hook. Telemetry has no engine temperature yet, so the
## widget stays hidden until this is called (round 18 wires heat physics).
func set_engine_heat(k: float, state: String = "") -> void:
	_ensure_round14_hud()
	if r14_hud != null and r14_hud.has_method("set_engine_heat"):
		r14_hud.set_engine_heat(k, state)

# ---------------------------------------------------------------- public API

func set_hud_mode(mode: String) -> void:
	hud_mode = "pro" if str(mode).to_lower() == "pro" else "simple"
	SettingsStore.set_hud_mode(hud_mode)
	_apply_hud_mode()

func get_hud_mode() -> String:
	return hud_mode

func set_hints_in_pro(value: bool) -> void:
	show_hints_in_pro = value
	if hud_mode == "pro" and not show_hints_in_pro and active_hint != "":
		active_hint = ""
		_hint_timer = 0.0
		if hint_panel != null:
			hint_panel.visible = false
		if _btn_skip_hints != null:
			_btn_skip_hints.visible = false

func _is_compact_phone() -> bool:
	var vp := size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	return vp.x <= 900.0 or vp.y <= 480.0

func _is_phone_layout() -> bool:
	if _is_compact_phone():
		return true
	if touch_controls != null and is_instance_valid(touch_controls):
		if touch_controls.visible or _b(touch_controls.get("force_visible")):
			return true
	return false

func _calc_phone_scale() -> float:
	var vp := size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	return minf(vp.x / PHONE_REF.x, vp.y / PHONE_REF.y)

func _phone_rect(x: float, y: float, w: float, h: float) -> Rect2:
	var s := _calc_phone_scale()
	return Rect2(x * s, y * s, w * s, h * s)

func _set_ctrl_rect(ctrl: Control, rect: Rect2) -> void:
	if ctrl == null:
		return
	ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ctrl.position = rect.position
	ctrl.size = rect.size

func _set_font_size(lbl: Label, px: int) -> void:
	if lbl != null:
		lbl.add_theme_font_size_override("font_size", maxi(9, px))

func _apply_hud_mode() -> void:
	_phone_layout = _is_phone_layout()
	var advanced := UiDepthScript.is_advanced()
	if simple_cluster != null:
		simple_cluster.visible = hud_mode != "pro"
	if pro_panel != null:
		pro_panel.visible = hud_mode == "pro"
	if recovery_panel != null:
		recovery_panel.visible = hud_mode == "pro" and not _phone_layout
	var compact_now := _is_compact_phone()
	if navball_container != null:
		navball_container.visible = _phone_layout or hud_mode == "pro"
		# Simple phone keeps the node visible for legacy layout tests, but the
		# artwork is suppressed so only the simple HUD is on screen.
		navball_container.modulate.a = 0.0 if (compact_now and hud_mode != "pro") else 1.0
	if map_container != null and compact_now and hud_mode != "pro":
		# Compact Simple HUD shows only the simple HUD; desktop layout keeps
		# whatever the map toggle chose.
		map_container.visible = false
	for chip in [_stage_chip, _map_chip, _warp_chip]:
		if chip != null:
			chip.visible = _is_compact_phone()
	# Round 14d: advanced-only detail rows use the central UiDepth helper.
	for row in [pro_period, pro_ecc, pro_inc, pro_node, pro_heat]:
		UiDepthScript.apply_detail_row(row, advanced)
	if lbl_alt_cap != null:
		lbl_alt_cap.text = "Altitude"
	if lbl_speed_cap != null:
		lbl_speed_cap.text = UiDepthScript.label("ascent_speed")
	if _btn_telemetry_toggle != null:
		_btn_telemetry_toggle.text = "HUD: Advanced" if hud_mode == "pro" else "HUD: Simple"
	if hud_mode == "pro" and not show_hints_in_pro and active_hint != "":
		active_hint = ""
		_hint_timer = 0.0
		if hint_panel != null:
			hint_panel.visible = false
		if _btn_skip_hints != null:
			_btn_skip_hints.visible = false
	_layout_hud()

## Kept for legacy callers: sizes the Pro panel and all HUD elements.
func _fit_pro_panel() -> void:
	_layout_hud()

func _layout_hud() -> void:
	if not is_node_ready():
		return
	var vp := size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	_phone_layout = _is_phone_layout()
	_phone_scale = _calc_phone_scale() if _phone_layout else 1.0
	var compact_vp := vp.x <= 900.0 or vp.y <= 480.0
	if navball_container != null:
		navball_container.visible = _phone_layout or hud_mode == "pro"
		navball_container.modulate.a = 0.0 if (compact_vp and hud_mode != "pro") else 1.0
	if map_container != null and compact_vp and hud_mode != "pro":
		# Compact Simple HUD hides the legacy minimap; desktop layout keeps
		# whatever the map toggle chose.
		map_container.visible = false
	if recovery_panel != null:
		recovery_panel.visible = hud_mode == "pro" and not _phone_layout
	var top_bar := get_node_or_null("TopBar") as Control
	var s := _phone_scale
	if _phone_layout:
		var compact_phone := vp.x <= 900.0 or vp.y <= 480.0
		if compact_phone:
			_set_ctrl_rect(top_bar, _phone_rect(62, 8, 750, 40))
			if simple_cluster != null:
				var sc_sb := InterfaceStyle.glass_box(12, 6.0)
				simple_cluster.add_theme_stylebox_override("panel", sc_sb)
				var sc_vbox := simple_cluster.get_node_or_null("VBox") as VBoxContainer
				if sc_vbox != null:
					sc_vbox.add_theme_constant_override("separation", 0)
			if lbl_objective != null:
				lbl_objective.visible = false
			_set_ctrl_rect(simple_cluster, _phone_rect(62, 60, 300, 100))
			_set_ctrl_rect(warning_panel, _phone_rect(502, 56, 310, 44))
			_set_ctrl_rect(banner_panel, _phone_rect(502, 104, 310, 40))
		else:
			# Touch forced on a desktop viewport (QA M7): keep the Pro card at the
			# top-left away from the Pause/More column and the lower-right pad.
			_set_ctrl_rect(top_bar, Rect2(16, 8, maxf(200.0, vp.x - 144.0), 40))
			_set_ctrl_rect(warning_panel, Rect2(16, 88, 360, 48))
			_set_ctrl_rect(banner_panel, Rect2(16, 144, 360, 44))
			var tl_y := 96.0
			if warning_panel != null and warning_panel.visible:
				tl_y = 144.0
			if banner_timer > 0.0 or _banner_alpha > 0.0:
				tl_y = 196.0
			_set_ctrl_rect(simple_cluster, Rect2(16, tl_y, 360, 150))
		var pro_rect := _phone_rect(62, 60, 300, 100)
		if pro_panel != null:
			var pro_min := pro_panel.get_combined_minimum_size()
			if not compact_phone:
				pro_rect.size.y = maxf(pro_rect.size.y, pro_min.y)
				if warning_panel != null and warning_panel.visible:
					pro_rect.position.y = maxf(pro_rect.position.y, 144.0)
			pro_panel.clip_contents = compact_phone
			_set_ctrl_rect(pro_panel, pro_rect)
		var nb_size := 120.0 * s
		var nb_center := Vector2(437.0 * s, 318.0 * s)
		if navball_container != null:
			navball_container.position = nb_center - Vector2(nb_size, nb_size) * 0.5
			navball_container.size = Vector2(nb_size, nb_size)
		var safe := Rect2(62.0 * s, 8.0 * s, 750.0 * s, 373.0 * s)
		var compact := vp.x <= 900.0 or vp.y <= 480.0
		if _stage_chip != null:
			_stage_chip.set_visual_rect(_phone_rect(740, 112, 72, 72), safe)
			_stage_chip.visible = compact
		if _map_chip != null:
			_map_chip.set_visual_rect(_phone_rect(756, 220, 56, 56), safe)
			_map_chip.visible = compact
		if _warp_chip != null:
			_warp_chip.set_visual_rect(_phone_rect(756, 284, 56, 56), safe)
			_warp_chip.visible = compact
		if map_container != null:
			if compact_phone:
				_set_ctrl_rect(map_container, _phone_rect(254, 54, 280, 150))
			else:
				_set_ctrl_rect(map_container, Rect2(16, vp.y - 290.0, 280, 150))
		if _controls_bar != null:
			_controls_bar.visible = false
		# Phone typography scaled from the 874x402 reference.
		_set_font_size(lbl_vehicle_name, int(round(11 * s)))
		_set_font_size(lbl_flight_phase, int(round(11 * s)))
		_set_font_size(lbl_mission_time, int(round(11 * s)))
		_set_font_size(lbl_control_mode, int(round(10 * s)))
		_set_font_size(lbl_camera_mode, int(round(10 * s)))
		_set_font_size(lbl_objective, int(round(12 * s)))
		_set_font_size(lbl_alt_big, int(round(44 * s)))
		_set_font_size(lbl_speed_big, int(round(28 * s)))
		_set_font_size(lbl_throttle_big, int(round(13 * s)))
		_set_font_size(lbl_stage_big, int(round(13 * s)))
		_set_font_size(lbl_warning_text, int(round(13 * s)))
		_set_font_size(lbl_warning_icon, int(round(18 * s)))
		_set_font_size(lbl_banner, int(round(12 * s)))
		_set_font_size(lbl_hint, int(round(11 * s)))
		for lbl in [pro_header_flight, pro_header_vehicle, pro_header_orbit]:
			_set_font_size(lbl, int(round(10 * s)))
		for lbl in [pro_alt, pro_vs, pro_hs, pro_speed, pro_q, pro_clear, pro_fuel, pro_phase, pro_control, pro_time, pro_orbit, pro_sep, pro_booster, pro_ship]:
			_set_font_size(lbl, int(round(11 * s)))
		for lbl in [pro_period, pro_ecc, pro_inc, pro_node, pro_heat]:
			_set_font_size(lbl, maxi(9, int(round(11 * s))))
	else:
		_set_ctrl_rect(top_bar, Rect2(16, 8, vp.x - 32.0, 40))
		_set_ctrl_rect(warning_panel, Rect2(16, 88, 360, 48))
		_set_ctrl_rect(banner_panel, Rect2(16, 144, 360, 44))
		var top_left_y := 96.0
		if warning_panel != null and warning_panel.visible:
			top_left_y = 144.0
		if banner_timer > 0.0 or _banner_alpha > 0.0:
			top_left_y = 196.0
		if simple_cluster != null:
			simple_cluster.add_theme_stylebox_override("panel", InterfaceStyle.glass_box(14, 10.0))
			var sc_vbox_d := simple_cluster.get_node_or_null("VBox") as VBoxContainer
			if sc_vbox_d != null:
				sc_vbox_d.add_theme_constant_override("separation", 4)
		if lbl_objective != null:
			lbl_objective.visible = true
		_set_ctrl_rect(simple_cluster, Rect2(16, top_left_y, 360, 150))
		if pro_panel != null:
			pro_panel.clip_contents = false
			_set_ctrl_rect(pro_panel, Rect2(vp.x - 296.0, 300.0, 280.0, 280.0))
		_set_ctrl_rect(recovery_panel, Rect2(vp.x - 296.0, 88.0, 280.0, 200.0))
		if navball_container != null:
			navball_container.position = Vector2((vp.x - 180.0) * 0.5, vp.y - 124.0 - 180.0 - 12.0)
			navball_container.size = Vector2(180, 180)
		_set_ctrl_rect(map_container, Rect2(16, vp.y - 290.0, 280, 150))
		if _controls_bar != null:
			_controls_bar.visible = true
			_controls_bar.position = Vector2(16, vp.y - 124.0)
		for chip in [_stage_chip, _map_chip, _warp_chip]:
			if chip != null:
				chip.visible = false
		_set_font_size(lbl_vehicle_name, 13)
		_set_font_size(lbl_flight_phase, 13)
		_set_font_size(lbl_mission_time, 13)
		_set_font_size(lbl_control_mode, 11)
		_set_font_size(lbl_camera_mode, 11)
		_set_font_size(lbl_objective, 13)
		_set_font_size(lbl_alt_big, 52)
		_set_font_size(lbl_speed_big, 28)
		_set_font_size(lbl_throttle_big, 15)
		_set_font_size(lbl_stage_big, 15)
		_set_font_size(lbl_warning_text, 15)
		_set_font_size(lbl_warning_icon, 22)
		_set_font_size(lbl_banner, 13)
		_set_font_size(lbl_hint, 13)
		for lbl in [pro_header_flight, pro_header_vehicle, pro_header_orbit]:
			_set_font_size(lbl, 11)
		for lbl in [pro_alt, pro_vs, pro_hs, pro_speed, pro_q, pro_clear, pro_fuel, pro_phase, pro_control, pro_time, pro_orbit, pro_sep, pro_booster, pro_ship]:
			_set_font_size(lbl, 15)
		for lbl in [pro_period, pro_ecc, pro_inc, pro_node, pro_heat]:
			_set_font_size(lbl, 11)
	for row in [pro_period, pro_ecc, pro_inc, pro_node, pro_heat]:
		UiDepthScript.apply_detail_row(row, UiDepthScript.is_advanced())
	if active_hint != "":
		_position_hint(active_hint)
	_position_caption_panel()
	_update_phone_chips()
	if r14_hud != null and is_instance_valid(r14_hud):
		r14_hud.apply_layout(vp, _phone_layout)

func _build_phone_chips() -> void:
	_stage_chip = HudChip.new()
	_stage_chip.name = "StageChip"
	_stage_chip.label_text = "STAGE\nSTACK"
	_stage_chip.icon_name = "stage"
	_stage_chip.accent = InterfaceStyle.SOLAR
	add_child(_stage_chip)
	_stage_chip.pressed.connect(_on_stage_chip_pressed)
	_map_chip = HudChip.new()
	_map_chip.name = "MapChip"
	_map_chip.label_text = "MAP"
	_map_chip.icon_name = "map"
	_map_chip.accent = InterfaceStyle.SKY
	add_child(_map_chip)
	_map_chip.pressed.connect(_on_map_chip_pressed)
	_warp_chip = HudChip.new()
	_warp_chip.name = "WarpChip"
	_warp_chip.label_text = "WARP\n1×"
	_warp_chip.icon_name = "warp"
	_warp_chip.accent = InterfaceStyle.PHOSPHOR
	add_child(_warp_chip)
	_warp_chip.pressed.connect(_on_warp_chip_pressed)
	_btn_skip_hints = Button.new()
	_btn_skip_hints.name = "BtnSkipHints"
	_btn_skip_hints.text = "SKIP"
	_btn_skip_hints.focus_mode = Control.FOCUS_NONE
	_btn_skip_hints.custom_minimum_size = Vector2(88, 44)
	_btn_skip_hints.visible = false
	InterfaceStyle.apply_secondary(_btn_skip_hints)
	_btn_skip_hints.pressed.connect(_on_skip_hints_pressed)
	add_child(_btn_skip_hints)
	_btn_hint_help = Button.new()
	_btn_hint_help.name = "BtnHintHelp"
	_btn_hint_help.text = "?"
	_btn_hint_help.focus_mode = Control.FOCUS_NONE
	_btn_hint_help.custom_minimum_size = Vector2(88, 44)
	_btn_hint_help.visible = false
	InterfaceStyle.apply_secondary(_btn_hint_help)
	_btn_hint_help.pressed.connect(_on_hint_help_pressed)
	add_child(_btn_hint_help)

func _update_phone_chips() -> void:
	if _stage_chip != null:
		var stage_name := "STACK"
		if active_vehicle != null and is_instance_valid(active_vehicle):
			stage_name = str(active_vehicle.vehicle_name).to_upper()
		_stage_chip.label_text = "STAGE %s\n%s" % [_stage_counter_text(), stage_name]
		_stage_chip.queue_redraw()
	if _warp_chip != null:
		var mult := 1.0
		if orbit_session != null:
			mult = float(orbit_session.warp_multiplier)
		elif is_instance_valid(game_manager) and "time_warp_multiplier" in game_manager:
			mult = float(game_manager.get("time_warp_multiplier"))
		var mult_txt := "%dx" % int(round(mult)) if mult < 1000.0 else "%.0fk" % (mult / 1000.0)
		_warp_chip.label_text = "WARP\n%s" % mult_txt
		_warp_chip.queue_redraw()
	if _map_chip != null:
		_map_chip.active = (map_container != null and map_container.visible) or _orbit_map_open
		_map_chip.queue_redraw()

func _on_stage_chip_pressed() -> void:
	HapticsScript.tap()
	if AudioManager.instance != null:
		AudioManager.instance.play_event("ui.tap")
	if is_instance_valid(game_manager) and game_manager.has_method("request_stage"):
		game_manager.request_stage()

func _on_map_chip_pressed() -> void:
	HapticsScript.tap()
	if AudioManager.instance != null:
		AudioManager.instance.play_event("ui.tap")
	if is_instance_valid(game_manager) and game_manager.has_method("toggle_orbit_map"):
		game_manager.toggle_orbit_map()
	else:
		toggle_map()
	_update_phone_chips()

func _on_warp_chip_pressed() -> void:
	HapticsScript.tap()
	if AudioManager.instance != null:
		AudioManager.instance.play_event("ui.tap")
	if is_instance_valid(game_manager) and game_manager.has_method("cycle_time_warp"):
		game_manager.cycle_time_warp()
	_update_phone_chips()

func _on_skip_hints_pressed() -> void:
	skip_hints()

func open_help(article_id: String = "controls_flight") -> bool:
	var menu = get_node_or_null("../Menu")
	if menu == null and is_instance_valid(game_manager) and "menu_controller" in game_manager:
		menu = game_manager.menu_controller
	if menu != null and is_instance_valid(menu) and menu.has_method("show_help_article"):
		return bool(menu.show_help_article(article_id))
	if menu != null and is_instance_valid(menu) and menu.has_method("show_controls"):
		menu.show_controls(true)
		return true
	return false

func _on_hint_help_pressed() -> void:
	var hid := active_hint
	if hid == "" and hint_panel != null:
		hid = str(hint_panel.get_meta("hint_id", ""))
	open_help(HelpContentScript.hint_article(hid if hid != "" else "steer"))

func _on_hint_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			skip_hints()
			accept_event()

func skip_hints() -> void:
	for id in HINT_IDS:
		SettingsStore.mark_hint_seen(str(id))
	active_hint = ""
	_hint_timer = 0.0
	if hint_panel != null:
		hint_panel.visible = false
		hint_panel.modulate.a = 1.0
	if _btn_skip_hints != null:
		_btn_skip_hints.visible = false
	if _btn_hint_help != null:
		_btn_hint_help.visible = false

## Results screen: hide the HUD and release any touch state.
func _add_orbit_map() -> void:
	orbit_map = OrbitMapScript.new()
	orbit_map.name = "OrbitMap"
	add_child(orbit_map)
	orbit_map.setup(game_manager, self)
	orbit_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	orbit_map.visible = false
	orbit_map.z_index = 60

func set_orbit_session(sess) -> void:
	orbit_session = sess
	if orbit_map != null:
		if sess != null:
			orbit_map.session = sess
		elif get_map_session() == null:
			orbit_map.session = null
	# Pre-staging orbit missions hold a display-only preview session, so a null
	# real session must not close the map that was opened through the HUD.
	if sess == null and get_map_session() == null:
		close_orbit_map()

func is_orbit_map_open() -> bool:
	return _orbit_map_open

## Round 14b: orbit-profiled missions can open the orbital map before staging.
## A display-only session supplies the map/HUD overlay data until the real
## OrbitalSession hands off at staging; physics and game state are untouched.
func get_map_session():
	if orbit_session != null:
		return orbit_session
	if game_manager != null and is_instance_valid(game_manager):
		var orbit_profile := false
		if game_manager.has_method("is_orbit_profile"):
			orbit_profile = bool(game_manager.is_orbit_profile())
		if orbit_profile:
			if _map_preview_session == null:
				var s = OrbitalSessionScript.new("earth", "moon")
				s.configure_ship(120000.0, 900000.0, 900000.0, 1500000.0, 370.0, 50.0)
				s.target_altitude = 100000.0
				s.target_body_altitude = 100000.0
				var r := 6371000.0 + 100000.0
				var mu := 3.980484e14
				s.begin_after_staging(Vector3(r, 0.0, 0.0), Vector3(0.0, sqrt(mu / r), 0.0))
				_map_preview_session = s
			return _map_preview_session
	return null

## Touch More > MAP: orbital missions open the 2D orbital map; landing missions
## keep the legacy radar map.
func toggle_orbit_map() -> bool:
	if get_map_session() == null:
		return toggle_map()
	if _orbit_map_open:
		close_orbit_map()
		return false
	_orbit_map_open = true
	_map_user_visible = false
	if map_container != null:
		map_container.visible = false
	if touch_controls != null and is_instance_valid(touch_controls):
		if touch_controls.has_method("close_drawer"):
			touch_controls.close_drawer()
		touch_controls.visible = false
	if r14_hud != null and is_instance_valid(r14_hud):
		r14_hud.visible = false
	if orbit_map != null:
		orbit_map.session = get_map_session()
		orbit_map.size = size
		orbit_map.open_map()
	_update_phone_chips()
	return true

func close_orbit_map() -> void:
	_orbit_map_open = false
	if orbit_map != null:
		orbit_map.visible = false
	if r14_hud != null and is_instance_valid(r14_hud):
		r14_hud.visible = visible
	_apply_hud_mode()
	_update_phone_chips()

func hide_for_results() -> void:
	close_orbit_map()
	if touch_controls != null and is_instance_valid(touch_controls):
		if touch_controls.has_method("close_drawer"):
			touch_controls.close_drawer()
		if touch_controls.has_method("_release_all_touches"):
			touch_controls._release_all_touches()
	visible = false

func toggle_map() -> bool:
	_map_user_visible = not _map_user_visible
	if map_container != null:
		map_container.visible = _map_user_visible
	_layout_hud()
	_update_phone_chips()
	return _map_user_visible

func show_notification(text: String, duration: float = 4.0) -> void:
	if lbl_banner and banner_panel:
		_set_text(lbl_banner, text)
		_set_banner_alpha(1.0)
		banner_timer = duration
		_layout_hud()

## Voice callout caption: always shown with the callout's words (also when muted).
func show_caption(text: String, duration: float = 2.0) -> void:
	if text == "" or caption_panel == null or lbl_caption == null:
		return
	last_caption_text = text
	caption_updates += 1
	lbl_caption.text = text
	caption_panel.visible = true
	caption_panel.modulate.a = 1.0
	_caption_alpha = 1.0
	_caption_timer = maxf(0.6, duration)
	_position_caption_panel()

func _add_caption_panel() -> void:
	if caption_panel != null:
		return
	caption_panel = PanelContainer.new()
	caption_panel.name = "CaptionPanel"
	caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.055, 0.085, 0.92)
	sb.border_color = Color(0.45, 0.88, 1.0, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	caption_panel.add_theme_stylebox_override("panel", sb)
	lbl_caption = Label.new()
	lbl_caption.name = "LblCaption"
	lbl_caption.text = ""
	lbl_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_caption.add_theme_font_size_override("font_size", 24)
	lbl_caption.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0))
	caption_panel.add_child(lbl_caption)
	add_child(caption_panel)
	_position_caption_panel()

func _position_caption_panel() -> void:
	if caption_panel == null:
		return
	var s := size
	if s.x < 100.0 or s.y < 100.0:
		s = Vector2(1280.0, 720.0)
	if _phone_layout and _is_compact_phone():
		var sc := _phone_scale
		caption_panel.size = Vector2(240.0 * sc, 40.0 * sc)
		caption_panel.position = Vector2(254.0 * sc, 104.0 * sc)
		if lbl_caption != null:
			lbl_caption.add_theme_font_size_override("font_size", int(round(13.0 * sc)))
		return
	var w := minf(620.0, maxf(220.0, s.x - 32.0))
	var h := 46.0
	caption_panel.size = Vector2(w, h)
	caption_panel.position = Vector2((s.x - w) * 0.5, 58.0)
	if lbl_caption != null:
		lbl_caption.add_theme_font_size_override("font_size", 20)

func play_beat(kind: String) -> void:
	if not BEAT_COLORS.has(kind):
		return
	last_beat = kind
	_beat_color = BEAT_COLORS[kind]
	beat_time = beat_duration
	_beat_drawing = true
	queue_redraw()
	if kind == "staging":
		_ensure_round14_hud()
		if r14_hud != null and r14_hud.has_method("push_toast"):
			r14_hud.push_toast("stage_separation")

func replay_hints() -> void:
	SettingsStore.clear_hints()
	hint_history.clear()
	active_hint = ""
	_hint_timer = 0.0
	if hint_panel != null:
		hint_panel.visible = false
		hint_panel.modulate.a = 1.0
	if lbl_hint != null:
		lbl_hint.text = ""
	if _btn_skip_hints != null:
		_btn_skip_hints.visible = false

# ---------------------------------------------------------------- warnings

func get_active_warning() -> Dictionary:
	if not is_instance_valid(active_vehicle):
		return {}
	if _is_landed(active_vehicle):
		return {}
	var v = active_vehicle
	var alt := float(v.altitude_asl)
	var clearance := float(v.ground_clearance)
	var vy := float(v.vertical_speed)
	var fuel_ratio := _fuel_ratio(v)

	# 1. Crash imminent (red).
	if (clearance < 250.0 and vy < -8.0) or (alt < 600.0 and vy < -12.0):
		return _make_warning("crash_imminent", "red", "CRASH IMMINENT · PULL UP", 1)

	# 2. Out of fuel (red).
	if fuel_ratio <= 0.01 and (alt > 50.0 or vy < -1.0 or _b(v.engine_ignited)):
		return _make_warning("out_of_fuel", "red", "OUT OF FUEL", 2)

	# 3. Off course (amber, red when far). Only in terminal landing phases: during
	# ascent/boostback/coast the vehicle is expected to be far downrange.
	var guide = _active_guidance()
	if guide != null:
		var terminal_phase := false
		var phase_v = guide.get("current_phase")
		if phase_v != null:
			var ph := int(phase_v)
			terminal_phase = ph == GuidanceBoosterScript.Phase.FLIP_MANEUVER or ph == GuidanceBoosterScript.Phase.LANDING_BURN or ph == GuidanceBoosterScript.Phase.TERMINAL_TOUCHDOWN
		var err_v = guide.get("target_error_dist")
		if terminal_phase and err_v != null:
			var err := float(err_v)
			if err > 4000.0:
				var sev := "red" if err > 15000.0 else "amber"
				return _make_warning("off_course", sev, "OFF COURSE · %.1f km FROM TARGET" % (err / 1000.0), 3)

	# 4. Low TWR (amber, red below 0.9).
	var mass := float(v.mass) if "mass" in v and float(v.mass) > 0.0 else float(v.dry_mass) + float(v.propellant_mass)
	var thrust := float(v.max_thrust) if "max_thrust" in v else 0.0
	if thrust > 0.0 and mass > 0.0 and alt < 5000.0 and vy < 80.0:
		var gravity := 9.80665
		if is_instance_valid(game_manager) and game_manager.has_method("get_selected_planet"):
			var planet: Dictionary = game_manager.get_selected_planet()
			gravity = maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
		var twr := thrust / maxf(mass * gravity, 1.0)
		if twr < 1.0:
			var sev := "red" if twr < 0.9 else "amber"
			return _make_warning("low_twr", sev, "LOW TWR · %.2f" % twr, 4)

	# 5. Low fuel (amber below 20%, red below 8%).
	if fuel_ratio < 0.20:
		var pct := fuel_ratio * 100.0
		var sev := "red" if pct < 8.0 else "amber"
		return _make_warning("low_fuel", sev, "LOW FUEL · %.0f%%" % pct, 5)
	return {}

func _make_warning(id: String, severity: String, text: String, priority: int) -> Dictionary:
	return {
		"id": id,
		"severity": severity,
		"text": text,
		"priority": priority,
		"color": RED if severity == "red" else AMBER,
	}

func _active_guidance():
	if is_instance_valid(booster_vehicle) and active_vehicle == booster_vehicle and is_instance_valid(guidance_booster):
		return guidance_booster
	if is_instance_valid(ship_vehicle) and active_vehicle == ship_vehicle and is_instance_valid(guidance_ship):
		return guidance_ship
	return null

func _is_landed(v) -> bool:
	if v == null or not is_instance_valid(v):
		return false
	if _b(v.is_touchdown):
		return true
	return str(v.recovery_result) != ""

func _fuel_ratio(v) -> float:
	if v == null or not is_instance_valid(v):
		return 1.0
	if v.has_method("get_fuel_ratio"):
		return clampf(float(v.get_fuel_ratio()), 0.0, 1.0)
	var max_p := float(v.max_propellant)
	return clampf(float(v.propellant_mass) / maxf(max_p, 1.0), 0.0, 1.0)

func _update_warnings(delta: float) -> void:
	var w := get_active_warning()
	if w.is_empty():
		_active_warning = {}
		_warning_id = ""
		if warning_panel != null and warning_panel.visible:
			warning_panel.visible = false
			_layout_hud()
		return
	var id := str(w.get("id", ""))
	if id != _warning_id:
		_warning_id = id
		_warning_time = 0.0
		# warn.new: once when a new top-priority warning appears; silent for blink cycles.
		if AudioManager.instance != null:
			AudioManager.instance.play_event("warn.new")
	_active_warning = w
	if warning_panel != null:
		if not warning_panel.visible:
			warning_panel.visible = true
			_layout_hud()
		warning_panel.visible = true
	_set_text(lbl_warning_text, str(w.get("text", "")))
	_set_text(lbl_warning_icon, "▲")
	var col: Color = w.get("color", AMBER)
	if lbl_warning_icon != null:
		lbl_warning_icon.add_theme_color_override("font_color", col)
	if col != _warning_border_color:
		_warning_border_color = col
		_style_warning_panel(col)
	_warning_time += delta
	var alpha := 1.0
	if _warning_time < 1.5:
		# 2 Hz blink for 3 cycles (1.5 s), then steady.
		alpha = 0.35 + 0.65 * (0.5 + 0.5 * cos(TAU * 2.0 * _warning_time))
	if warning_panel != null:
		warning_panel.modulate.a = alpha

# ---------------------------------------------------------------- hints

func trigger_hint(id: String) -> bool:
	if not HINT_IDS.has(id):
		return false
	if active_hint != "":
		return false
	if hud_mode == "pro" and not show_hints_in_pro:
		return false
	if SettingsStore.has_seen_hint(id):
		return false
	active_hint = id
	_hint_timer = HINT_DURATION
	SettingsStore.mark_hint_seen(id)
	hint_history.append(id)
	_set_text(lbl_hint, _format_hint(_hint_text(id)))
	_position_hint(id)
	if hint_panel != null:
		hint_panel.visible = true
		hint_panel.modulate.a = 1.0
	if _btn_skip_hints != null:
		_btn_skip_hints.visible = not _phone_layout
	if _btn_hint_help != null:
		_btn_hint_help.visible = true
	MotionScript.ensure(hint_panel).slide_in(Vector2(0.0, 16.0), MotionScript.ALERT_IN_MS, null)
	hint_panel.set_meta("hint_id", id)
	return true

func _mission_data() -> Dictionary:
	if is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission"):
		var m = game_manager.get_selected_mission()
		if m is Dictionary and not (m as Dictionary).is_empty():
			return m as Dictionary
	return {}

func _hint_text(id: String) -> String:
	var touch := _phone_layout or TouchControlsScript.is_touch_device()
	if touch_controls != null and is_instance_valid(touch_controls):
		if "force_visible" in touch_controls and _b(touch_controls.get("force_visible")):
			touch = true
	var mission := _mission_data()
	var orbit := not mission.is_empty() and str(mission.get("flight_profile", "")) == "orbit"
	var orbit_km := float(mission.get("orbit_altitude_km", 100.0))
	var apogee_km := float(mission.get("ship_apogee", 65000.0)) / 1000.0
	var sep_alt_km := float(mission.get("separation_altitude", 30000.0)) / 1000.0
	var sep_spd := float(mission.get("separation_speed", 900.0))
	match id:
		"steer":
			return "Steer: right pad" if touch else "Steer: W A S D"
		"throttle":
			return "Throttle: THR + / -" if touch else "Throttle: Up / Down"
		"stage":
			if orbit:
				return "Separate at %.0f km · %.0f m/s" % [sep_alt_km, sep_spd]
			return "Stage: hold STAGE" if touch else "Stage: Enter or STAGE"
		"map":
			return "Map: orbit and target" if not touch else "Map: tap MAP"
		"warp":
			return "Warp: next event"
		"lights":
			return "Lights: MORE > LIGHTS" if touch else "Lights: L"
		"target":
			if orbit:
				return "Target: reach %.0f km orbit" % orbit_km
			return "Target: %.0f km hop, land both stages" % apogee_km
		"landing":
			if orbit:
				return "Recover booster, then deorbit the ship"
			return "Landing: under 4 m/s"
	return ""

func _format_hint(text: String) -> String:
	if not (_phone_layout and _is_compact_phone()):
		return text
	var out := ""
	var line := ""
	for word in text.split(" "):
		var w := str(word)
		if line.length() + w.length() + 1 > 30 and line != "":
			out += line + "\n"
			line = w
		else:
			line = w if line == "" else line + " " + w
	out += line
	return out

func _position_hint(id: String) -> void:
	if hint_panel == null:
		return
	var s := size
	if s.x < 100.0 or s.y < 100.0:
		s = Vector2(1280.0, 720.0)
	if _phone_layout and _is_compact_phone():
		var sc := _phone_scale
		var sz := Vector2(240.0 * sc, 44.0 * sc)
		var pos := Vector2(254.0 * sc, 176.0 * sc)
		if lbl_hint != null:
			lbl_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
			lbl_hint.clip_text = false
			lbl_hint.custom_minimum_size = Vector2(0.0, 0.0)
			lbl_hint.size = Vector2(sz.x - 12.0, sz.y - 12.0)
		hint_panel.clip_contents = true
		hint_panel.custom_minimum_size = Vector2(sz.x, 0.0)
		hint_panel.position = pos
		hint_panel.size = Vector2(sz.x, maxf(sz.y, hint_panel.get_combined_minimum_size().y))
		if _btn_skip_hints != null:
			_btn_skip_hints.visible = false
		if _btn_hint_help != null:
			_btn_hint_help.visible = hint_panel.visible
			_btn_hint_help.position = Vector2(pos.x + sz.x - 96.0, pos.y - 50.0)
			_btn_hint_help.size = Vector2(88.0, 44.0)
		return
	if lbl_hint != null:
		lbl_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl_hint.custom_minimum_size = Vector2(0.0, 0.0)
	if hint_panel != null:
		hint_panel.clip_contents = false
	var sz := Vector2(440.0, 52.0)
	var pos := Vector2((s.x - sz.x) * 0.5, s.y - 128.0)
	if id == "steer":
		pos.y = s.y - 252.0
	pos.x = clampf(pos.x, 16.0, maxf(16.0, s.x - sz.x - 16.0))
	pos.y = clampf(pos.y, 16.0, maxf(16.0, s.y - sz.y - 16.0))
	hint_panel.custom_minimum_size = sz
	hint_panel.position = pos
	hint_panel.size = sz
	if _btn_skip_hints != null:
		_btn_skip_hints.visible = hint_panel.visible
		_btn_skip_hints.position = Vector2(pos.x + sz.x + 8.0, pos.y + 4.0)
		_btn_skip_hints.size = Vector2(88.0, 44.0)
	if _btn_hint_help != null:
		_btn_hint_help.visible = hint_panel.visible
		_btn_hint_help.position = Vector2(pos.x + sz.x + 8.0, pos.y + 52.0)
		_btn_hint_help.size = Vector2(88.0, 44.0)

func _update_hints(delta: float) -> void:
	if active_hint != "":
		_hint_timer -= delta
		if _hint_timer <= HINT_FADE and hint_panel != null:
			hint_panel.modulate.a = clampf(_hint_timer / HINT_FADE, 0.0, 1.0)
		if _hint_timer <= 0.0:
			active_hint = ""
			_hint_timer = 0.0
			if hint_panel != null:
				hint_panel.visible = false
				hint_panel.modulate.a = 1.0
			if _btn_skip_hints != null:
				_btn_skip_hints.visible = false
			if _btn_hint_help != null:
				_btn_hint_help.visible = false
		return
	if not is_instance_valid(game_manager):
		return
	if not _b(game_manager.get("is_game_active")) or _b(game_manager.get("is_paused")):
		return
	if hud_mode == "pro" and not show_hints_in_pro:
		return
	var elapsed := mission_elapsed
	if elapsed > 1.5 and not SettingsStore.has_seen_hint("steer"):
		trigger_hint("steer")
		return
	if elapsed > 4.0 and not SettingsStore.has_seen_hint("throttle"):
		trigger_hint("throttle")
		return
	if elapsed > 6.0 and not SettingsStore.has_seen_hint("target"):
		trigger_hint("target")
		return
	if elapsed > 8.0 and not SettingsStore.has_seen_hint("map"):
		trigger_hint("map")
		return
	var sep_alt := 32000.0
	var sm = game_manager.get("staging_manager")
	if sm != null and is_instance_valid(sm):
		sep_alt = float(sm.staging_altitude)
	var alt := float(active_vehicle.altitude_asl) if is_instance_valid(active_vehicle) else 0.0
	if (alt >= sep_alt * 0.6 or elapsed > 20.0) and not SettingsStore.has_seen_hint("stage"):
		trigger_hint("stage")
		return
	if elapsed > 22.0 and not SettingsStore.has_seen_hint("warp"):
		trigger_hint("warp")
		return
	if elapsed > 26.0 and not SettingsStore.has_seen_hint("lights"):
		trigger_hint("lights")
		return
	if elapsed > 30.0 and not SettingsStore.has_seen_hint("landing"):
		trigger_hint("landing")

# ---------------------------------------------------------------- drawing / beats

func _draw() -> void:
	if beat_time > 0.0 and beat_duration > 0.0:
		var p := 1.0 - beat_time / beat_duration
		var a := (1.0 - p) * (1.0 - p)
		var col := Color(_beat_color.r, _beat_color.g, _beat_color.b, a * 0.85)
		draw_rect(Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0)), col, false, 4.0)
		var w := 240.0 * (1.0 - p * 0.5)
		draw_rect(Rect2(Vector2((size.x - w) * 0.5, 0.0), Vector2(w, 5.0)), col, true)

func _set_banner_alpha(alpha: float) -> void:
	if not banner_panel:
		return
	if not is_equal_approx(_banner_alpha, alpha):
		_banner_alpha = alpha
		banner_panel.modulate.a = alpha

func _set_text(label: Label, text: String) -> void:
	if label == null:
		return
	if label.text != text:
		label.text = text
		text_updates += 1
		if (label == lbl_alt_big or label == lbl_speed_big) and is_inside_tree():
			MotionScript.ensure(label).pulse()

func _set_modulate(item: CanvasItem, color: Color) -> void:
	if item == null:
		return
	if item.modulate != color:
		item.modulate = color

func _set_bar(bar: ProgressBar, value: float, tooltip: String) -> void:
	if bar == null:
		return
	if not is_equal_approx(_bar_target(bar), value):
		bar.set_meta("bar_target", value)
		if bar.has_meta("bar_tween"):
			var prev = bar.get_meta("bar_tween")
			if prev != null and prev is Tween and (prev as Tween).is_valid():
				(prev as Tween).kill()
		if MotionScript.reduced or not is_inside_tree():
			bar.value = value
		else:
			var tw := bar.create_tween()
			bar.set_meta("bar_tween", tw)
			tw.tween_property(bar, "value", value, float(MotionScript.BAR_MS) / 1000.0).set_trans(MotionScript.BAR_TRANS).set_ease(MotionScript.BAR_EASE)
	if bar.tooltip_text != tooltip:
		bar.tooltip_text = tooltip

func _bar_target(bar: ProgressBar) -> float:
	if bar.has_meta("bar_target"):
		return float(bar.get_meta("bar_target"))
	return bar.value

func _process(delta: float) -> void:
	if not visible:
		return
	# Voice caption fade
	if _caption_timer > 0.0:
		_caption_timer -= delta
		var ca := 1.0 if _caption_timer > 0.25 else clampf(_caption_timer / 0.25, 0.0, 1.0)
		if not is_equal_approx(ca, _caption_alpha):
			_caption_alpha = ca
			if caption_panel != null:
				caption_panel.modulate.a = ca
		if _caption_timer <= 0.0:
			_caption_timer = 0.0
			if caption_panel != null:
				caption_panel.visible = false
				caption_panel.modulate.a = 1.0
			_caption_alpha = 1.0

	# Toast banner fade
	if banner_timer > 0.0:
		banner_timer -= delta
		if banner_timer <= 0.8:
			_set_banner_alpha(clampf(banner_timer / 0.8, 0.0, 1.0))
		else:
			_set_banner_alpha(1.0)
	elif _banner_alpha != 0.0:
		_set_banner_alpha(0.0)
		_layout_hud()

	# Beat timer
	if beat_time > 0.0:
		beat_time = maxf(0.0, beat_time - delta)
		queue_redraw()
		if beat_time <= 0.0:
			_beat_drawing = false
	elif _beat_drawing:
		_beat_drawing = false
		queue_redraw()

	_update_warnings(delta)
	_update_hints(delta)
	_update_header()
	_update_telemetry()
	_update_recovery_status()
	_update_draws()
	_update_controls_visibility()
	_update_round14_hud(delta)

func _update_round14_hud(delta: float) -> void:
	if r14_hud == null or not is_instance_valid(r14_hud) or not visible:
		return
	if _orbit_map_open:
		if r14_hud.visible:
			r14_hud.visible = false
		return
	if not r14_hud.visible:
		r14_hud.visible = true
	if int(QualityTier.current_tier) != int(r14_hud.tier):
		r14_hud.apply_tier(int(QualityTier.current_tier))
	var sample: Dictionary = {"throttle": 0.0, "alt_m": 0.0, "vs_mps": 0.0, "dv_mps": 0.0, "fuel_ratio": 1.0, "planet_id": "earth", "stage": 1, "stage_total": 2, "phase": "PRE-LAUNCH", "time_s": mission_elapsed}
	if orbit_session != null and is_instance_valid(game_manager) and not bool(game_manager.get("orbit_entry_active")):
		var sess = orbit_session
		sample["alt_m"] = float(sess.altitude())
		sample["throttle"] = 0.0
		sample["phase"] = str(sess.phase).replace("_", " ")
		sample["time_s"] = float(sess.time)
		sample["planet_id"] = str(sess.primary_id)
		sample["stage"] = 1
		sample["stage_total"] = 1
		sample["fuel_ratio"] = clampf(float(sess.ship_prop) / maxf(1.0, float(sess.ship_prop_max)), 0.0, 1.0)
		var dry := maxf(1.0, float(sess.ship_dry))
		var prop := maxf(0.0, float(sess.ship_prop))
		var ve := maxf(1.0, float(sess.ship_isp)) * 9.80665
		sample["dv_mps"] = ve * log((dry + prop) / dry)
		if bool(sess.orbit_reached) and not _r14_orbit_toast:
			_r14_orbit_toast = true
			r14_hud.push_toast("orbit_reached")
	else:
		_r14_orbit_toast = false
		if active_vehicle and is_instance_valid(active_vehicle):
			var v = active_vehicle
			var alt := float(v.altitude_asl)
			var q := float(v.dynamic_pressure)
			sample["alt_m"] = alt
			sample["vs_mps"] = float(v.vertical_speed)
			sample["throttle"] = clampf(float(v.current_throttle), 0.0, 1.0)
			sample["fuel_ratio"] = _fuel_ratio(v)
			var dry2 := maxf(1.0, float(v.dry_mass))
			var prop2 := maxf(0.0, float(v.propellant_mass))
			var ve2 := maxf(1.0, float(v.specific_impulse)) * 9.80665
			sample["dv_mps"] = ve2 * log((dry2 + prop2) / dry2)
			if float(sample["dv_mps"]) > _r14_dv_max:
				_r14_dv_max = float(sample["dv_mps"])
			sample["dv_max_mps"] = maxf(1.0, _r14_dv_max)
			sample["stage"] = flight_stage_index
			sample["stage_total"] = flight_stage_total
			sample["phase"] = lbl_flight_phase.text if lbl_flight_phase != null else "ASCENT"
			if is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission"):
				var mission: Dictionary = game_manager.get_selected_mission()
				sample["planet_id"] = str(mission.get("planet_id", "earth"))
			var basis: Basis = v.global_transform.basis
			var up := basis.y
			sample["roll_deg"] = rad_to_deg(atan2(up.x, maxf(0.001, up.y)))
			sample["pitch_deg"] = rad_to_deg(asin(clampf(-up.z, -1.0, 1.0)))
			sample["speed_mps"] = float(v.total_speed)
			if q > 25000.0 and alt < 60000.0 and not _r14_maxq_toast:
				_r14_maxq_toast = true
				r14_hud.push_toast("max_q")
			if q < 500.0 and alt < 1000.0:
				_r14_maxq_toast = false
		else:
			_r14_dv_max = 0.0
			_r14_maxq_toast = false
	r14_hud.update_telemetry_sample(sample, delta)

func _update_draws() -> void:
	if navball_control and navball_control.is_visible_in_tree():
		var nsig := _navball_signature()
		if nsig != _navball_sig:
			_navball_sig = nsig
			navball_control.queue_redraw()
	if map_control and map_control.is_visible_in_tree():
		var msig := _map_signature()
		if msig != _map_sig:
			_map_sig = msig
			map_control.queue_redraw()

func _navball_signature() -> Array:
	if active_vehicle and is_instance_valid(active_vehicle):
		var b := active_vehicle.global_transform.basis
		return [active_vehicle.get_instance_id(), b.x, b.y, b.z, navball_control.size]
	return [0, navball_control.size]

func _map_signature() -> Array:
	var sig: Array = [platform_a_pos, platform_b_pos, map_control.size]
	for v in [booster_vehicle, ship_vehicle, active_vehicle]:
		if v and is_instance_valid(v):
			sig.append(v.get_instance_id())
			sig.append(v.global_position)
			sig.append(v.linear_velocity)
		else:
			sig.append(0)
	return sig

# ---------------------------------------------------------------- legacy updates

func _update_header() -> void:
	var mins := int(mission_elapsed / 60.0)
	var secs := int(mission_elapsed) % 60
	var time_txt := "T+%02d:%02d" % [mins, secs]
	if mission_elapsed >= 3600.0:
		time_txt = "T+%02d:%02d:%02d" % [int(mission_elapsed / 3600.0), int(fmod(mission_elapsed, 3600.0) / 60.0), secs]
	_set_text(lbl_mission_time, time_txt)
	_set_text(lbl_camera_mode, "CAM: %s" % camera_mode_text)
	if active_vehicle and is_instance_valid(active_vehicle):
		_set_text(lbl_vehicle_name, "TRACKING: %s" % active_vehicle.vehicle_name.to_upper())
		_set_text(lbl_control_mode, "AUTOPILOT: ON" if active_vehicle.is_autopilot else "MANUAL [G]")
		_set_modulate(lbl_control_mode, Color(0.2, 0.9, 0.4) if active_vehicle.is_autopilot else Color(1.0, 0.7, 0.2))
		_set_text(pro_control, "%s · %s" % ["AUTO" if active_vehicle.is_autopilot else "MANUAL", camera_mode_text])
	else:
		_set_text(lbl_vehicle_name, "NO VEHICLE")
		_set_text(pro_control, "NO VEHICLE")
	_set_text(pro_time, time_txt)
	_update_phone_chips()

func _update_telemetry() -> void:
	# Orbital mission telemetry (session state in double precision) until the entry
	# handoff returns the ship to the Jolt landing controller.
	if orbit_session != null and is_instance_valid(game_manager) and not bool(game_manager.get("orbit_entry_active")):
		_update_orbit_telemetry(orbit_session)
		return
	if not active_vehicle or not is_instance_valid(active_vehicle):
		return
	var alt := float(active_vehicle.altitude_asl)
	var alt_txt := "%.2f km" % (alt / 1000.0) if alt > 1000.0 else "%.0f m" % alt
	_set_text(lbl_alt, "ALT: %s" % alt_txt)
	_set_text(lbl_alt_big, alt_txt)
	if lbl_alt_cap != null:
		_set_text(lbl_alt_cap, "Altitude")
	if lbl_speed_cap != null:
		_set_text(lbl_speed_cap, UiDepthScript.label("ascent_speed"))

	var clearance := float(active_vehicle.ground_clearance)
	_set_text(lbl_clearance, "CLEARANCE: %.1f m" % clearance)

	var vy := float(active_vehicle.vertical_speed)
	_set_text(lbl_v_speed, "VERT V: %+.1f m/s" % vy)
	if vy < -10.0:
		_set_modulate(lbl_v_speed, RED)
	elif vy < -4.5:
		_set_modulate(lbl_v_speed, AMBER)
	else:
		# Round 14d: normal numbers stay neutral; only warnings use colour.
		_set_modulate(lbl_v_speed, TEXT_MAIN)

	var vh := float(active_vehicle.horizontal_speed)
	_set_text(lbl_h_speed, "HORIZ V: %.1f m/s" % vh)
	var total := float(active_vehicle.total_speed)
	_set_text(lbl_total_speed, "%s: %.1f m/s (Mach %.2f)" % [UiDepthScript.label("ascent_speed"), total, total / 340.0])
	_set_text(lbl_speed_big, "%.0f m/s" % total if total >= 100.0 else "%.1f m/s" % total)
	var q := float(active_vehicle.dynamic_pressure)
	_set_text(lbl_q_pressure, "Q: %.1f kPa" % (q / 1000.0))

	var throttle := float(active_vehicle.current_throttle)
	_set_bar(bar_throttle, throttle * 100.0, "Throttle: %.0f%%" % (throttle * 100.0))
	_set_text(lbl_throttle_big, "THROTTLE %d%%" % int(round(throttle * 100.0)))
	_set_text(lbl_stage_big, "STAGE %s: %s" % [_stage_counter_text(), active_vehicle.vehicle_name.to_upper()])

	var fuel_pct := _fuel_ratio(active_vehicle) * 100.0
	_set_bar(bar_fuel, fuel_pct, "")
	_set_text(lbl_fuel, "FUEL: %.0f kg (%.1f%%)" % [float(active_vehicle.propellant_mass), fuel_pct])
	if fuel_pct < 15.0:
		_set_modulate(bar_fuel, Color(1.0, 0.2, 0.2))
	elif fuel_pct < 30.0:
		_set_modulate(bar_fuel, Color(1.0, 0.8, 0.2))
	else:
		_set_modulate(bar_fuel, Color(0.2, 0.8, 1.0))

	# Pro grid (grouped Flight / Vehicle / Orbit rows).
	_set_text(pro_alt, "ALT %s" % alt_txt)
	_set_text(pro_vs, "V/S %+.0f m/s" % vy)
	_set_text(pro_hs, "H/S %.0f m/s" % vh)
	_set_text(pro_speed, "%s %.0f m/s" % [UiDepthScript.label("ascent_speed"), total])
	_set_text(pro_q, "Q %.1f kPa" % (q / 1000.0))
	_set_text(pro_clear, "CLR %.0f m" % clearance)
	_set_text(pro_fuel, "FUEL %.1f t" % (float(active_vehicle.propellant_mass) / 1000.0))
	var phase_txt := lbl_flight_phase.text if lbl_flight_phase != null else "PRE-LAUNCH"
	_set_text(pro_phase, "%.0f%% · %s" % [fuel_pct, _short_phase(phase_txt)])
	_set_advanced_detail("--", "--", "--", "--", _heat_detail_txt())
	_update_phone_chips()

func _short_phase(phase_txt: String) -> String:
	var p := phase_txt.to_upper()
	if p.contains("ASCENT"):
		return "ASCENT"
	if p.contains("COAST"):
		return "COAST"
	if p.contains("LAND"):
		return "LANDED"
	if p.contains("SEP"):
		return "SEP"
	if p.contains("PRE"):
		return "PRE"
	return p.substr(0, 4)

func _update_recovery_status() -> void:
	_set_modulate(lbl_booster_status, Color.WHITE)
	_set_modulate(lbl_ship_status, Color.WHITE)
	# Booster
	if guidance_booster and is_instance_valid(guidance_booster):
		_set_text(lbl_booster_phase, "Phase: %s" % guidance_booster.get_phase_name())
		var booster_reserve_t := booster_vehicle.propellant_mass / 1000.0 if is_instance_valid(booster_vehicle) else 0.0
		_set_text(lbl_booster_dist, "Error: %.0f m | reserve %.0f t" % [guidance_booster.target_error_dist, booster_reserve_t])
		_set_text(lbl_booster_status, "Status: %s" % guidance_booster.landing_result_text)
		if guidance_booster.landing_result_text == "LANDED_SUCCESS":
			_set_modulate(lbl_booster_status, Color(0.2, 1.0, 0.4))
			_set_text(pro_booster, "BOOSTER LANDED")
		elif guidance_booster.current_phase == guidance_booster.Phase.LANDING_FAILED:
			_set_modulate(lbl_booster_status, Color(1.0, 0.2, 0.2))
			_set_text(pro_booster, "BOOSTER FAILED")
		else:
			var berr := float(guidance_booster.target_error_dist)
			_set_text(pro_booster, "BOOSTER %.1f km" % (berr / 1000.0) if berr >= 1000.0 else "BOOSTER %.0f m" % berr)
	else:
		_set_text(lbl_booster_phase, "Phase: STACK ASCENT")
		_set_text(lbl_booster_dist, "Target: Platform A")
		_set_text(lbl_booster_status, "Status: ATTACHED")
		_set_text(pro_booster, "BOOSTER ATTACH")

	# Ship
	if guidance_ship and is_instance_valid(guidance_ship):
		_set_text(lbl_ship_phase, "Phase: %s" % guidance_ship.get_phase_name())
		var ship_reserve_t := ship_vehicle.propellant_mass / 1000.0 if is_instance_valid(ship_vehicle) else 0.0
		_set_text(lbl_ship_dist, "Error: %.0f m | reserve %.0f t" % [guidance_ship.target_error_dist, ship_reserve_t])
		_set_text(lbl_ship_status, "Status: %s" % guidance_ship.landing_result_text)
		if guidance_ship.landing_result_text == "LANDED_SUCCESS":
			_set_modulate(lbl_ship_status, Color(0.2, 1.0, 0.4))
			_set_text(pro_ship, "SHIP LANDED")
		elif guidance_ship.current_phase == guidance_ship.Phase.LANDING_FAILED:
			_set_modulate(lbl_ship_status, Color(1.0, 0.2, 0.2))
			_set_text(pro_ship, "SHIP FAILED")
		else:
			var serr := float(guidance_ship.target_error_dist)
			_set_text(pro_ship, "SHIP %.1f km" % (serr / 1000.0) if serr >= 1000.0 else "SHIP %.0f m" % serr)
	else:
		_set_text(lbl_ship_phase, "Phase: STACK ASCENT")
		_set_text(lbl_ship_dist, "Target: Platform B")
		_set_text(lbl_ship_status, "Status: ATTACHED")
		_set_text(pro_ship, "SHIP ATTACH")

	_update_objective()
	_update_orbit_info()

func _update_orbit_telemetry(sess) -> void:
	var alt := float(sess.altitude())
	var alt_txt := "%.2f km" % (alt / 1000.0) if alt > 1000.0 else "%.0f m" % alt
	var total := float(OrbitMathScript.speed(sess.state))
	var fuel := float(sess.ship_prop)
	var fuel_max := maxf(1.0, float(sess.ship_prop_max))
	var fuel_pct := clampf(fuel / fuel_max, 0.0, 1.0) * 100.0
	_set_text(lbl_alt, "ALT: %s" % alt_txt)
	_set_text(lbl_alt_big, alt_txt)
	if lbl_alt_cap != null:
		_set_text(lbl_alt_cap, "Altitude")
	if lbl_speed_cap != null:
		_set_text(lbl_speed_cap, UiDepthScript.label("orbit_speed"))
	_set_text(lbl_total_speed, "%s: %.1f m/s" % [UiDepthScript.label("orbit_speed"), total])
	_set_text(lbl_speed_big, "%.0f m/s" % total if total >= 100.0 else "%.1f m/s" % total)
	_set_bar(bar_fuel, fuel_pct, "")
	_set_text(lbl_fuel, "FUEL: %.0f kg (%.1f%%)" % [fuel, fuel_pct])
	_set_text(pro_alt, "ALT %s" % alt_txt)
	var high_txt := _orbit_km_txt(float(sess.apoapsis_alt()))
	var low_txt := _orbit_km_txt(float(sess.periapsis_alt()))
	_set_text(pro_vs, "%s %s" % [UiDepthScript.label("high_point"), high_txt])
	_set_text(pro_hs, "%s %s" % [UiDepthScript.label("low_point"), low_txt])
	_set_text(pro_speed, "%s %.0f m/s" % [UiDepthScript.label("orbit_speed"), total])
	_set_text(pro_fuel, "FUEL %.1f t" % (fuel / 1000.0))
	_set_text(pro_phase, "%s" % str(sess.phase).replace("_", " "))
	_set_text(pro_orbit, "%s %s" % [UiDepthScript.label("high_point"), high_txt])
	_set_text(pro_sep, "%s %s" % [UiDepthScript.label("low_point"), low_txt])
	_set_text(pro_q, "WARP %.0fx" % float(sess.warp_multiplier))
	_set_text(pro_clear, "FRAME %s" % str(sess.frame).to_upper())
	var el: Dictionary = sess.elements()
	var valid_el := bool(el.get("valid", false)) and not bool(el.get("hyperbolic", false))
	var a_val := float(el.get("a", 0.0)) if valid_el else 0.0
	var period_txt := UiDepthScript.human_time(OrbitMathScript.period_for_a(float(sess.mu()), a_val)) if a_val > 0.0 else "--"
	var ecc_txt := "%.4f" % float(el.get("e", 0.0)) if valid_el else "--"
	var inc_txt := "%.2f°" % rad_to_deg(float(el.get("i", 0.0))) if valid_el else "--"
	var node_txt := "--"
	var n: Dictionary = {}
	if sess.node.get("active", false):
		n = sess.node
	elif sess.burn.get("active", false) and sess.burn.has("node"):
		n = sess.burn.node
	if not n.is_empty():
		node_txt = UiDepthScript.human_time(maxf(0.0, float(n.get("time", 0.0)) - float(sess.time)))
	_set_advanced_detail(period_txt, ecc_txt, inc_txt, node_txt, _heat_detail_txt())
	_update_phone_chips()

func _orbit_km_txt(m: float) -> String:
	if not is_finite(m):
		return "∞"
	return "%.1f km" % (m / 1000.0)

func _heat_detail_txt() -> String:
	if r14_hud != null and is_instance_valid(r14_hud) and bool(r14_hud.get("engine_heat_visible")):
		return "%d K" % int(round(float(r14_hud.get("engine_heat_k"))))
	return "--"

## Round 14d: writes the five Advanced-only rows. The rows stay hidden in Simple
## through UiDepth.apply_detail_row in _apply_hud_mode and _layout_hud.
func _set_advanced_detail(period_txt: String, ecc_txt: String, inc_txt: String, node_txt: String, heat_txt: String) -> void:
	if pro_period != null:
		_set_text(pro_period, "%s %s" % [UiDepthScript.label("orbit_period"), period_txt])
	if pro_ecc != null:
		_set_text(pro_ecc, "%s %s" % [UiDepthScript.label("eccentricity"), ecc_txt])
	if pro_inc != null:
		_set_text(pro_inc, "%s %s" % [UiDepthScript.label("inclination"), inc_txt])
	if pro_node != null:
		_set_text(pro_node, "%s %s" % [UiDepthScript.label("time_to_node"), node_txt])
	if pro_heat != null:
		_set_text(pro_heat, "%s %s" % [UiDepthScript.label("heat"), heat_txt])

func _update_objective() -> void:
	if orbit_session != null:
		_set_text(lbl_objective, "%s" % str(orbit_session.phase).replace("_", " "))
		return
	var b_ok: bool = is_instance_valid(guidance_booster) and str(guidance_booster.landing_result_text) == "LANDED_SUCCESS"
	var s_ok: bool = is_instance_valid(guidance_ship) and str(guidance_ship.landing_result_text) == "LANDED_SUCCESS"
	if b_ok and s_ok:
		_set_text(lbl_objective, "Both stages recovered")
	elif b_ok:
		_set_text(lbl_objective, "Recover the ship")
	elif s_ok:
		_set_text(lbl_objective, "Recover the booster")
	else:
		_set_text(lbl_objective, "Recover both stages")

func _update_orbit_info() -> void:
	var sep_alt := 32000.0
	var sep_spd := 900.0
	var apo := 65000.0
	if is_instance_valid(game_manager):
		var sm = game_manager.get("staging_manager")
		if sm != null and is_instance_valid(sm):
			sep_alt = float(sm.staging_altitude)
			sep_spd = float(sm.staging_speed)
		if game_manager.has_method("get_selected_mission"):
			var mission: Dictionary = game_manager.get_selected_mission()
			apo = float(mission.get("apogee", 65000.0))
	_set_text(pro_orbit, "APO %.0f km" % (apo / 1000.0))
	_set_text(pro_sep, "SEP %.1f km" % (sep_alt / 1000.0))

# ---------------------------------------------------------------- custom 2D drawing

func _on_navball_draw() -> void:
	if not active_vehicle or not is_instance_valid(active_vehicle):
		return
	var rect_size := navball_control.size
	var center := rect_size * 0.5
	var radius := minf(center.x, center.y) - 4.0
	navball_control.draw_circle(center, radius, Color(0.07, 0.065, 0.06, 0.92))
	var basis := active_vehicle.global_transform.basis
	var up := basis.y.normalized()
	var pitch_deg := rad_to_deg(asin(clampf(up.y, -1.0, 1.0)))
	var pitch_pixel_offset := clampf((pitch_deg / 90.0) * radius, -radius, radius)
	var p1 := Vector2(center.x - radius, center.y + pitch_pixel_offset)
	var p2 := Vector2(center.x + radius, center.y + pitch_pixel_offset)
	navball_control.draw_line(p1, p2, InterfaceStyle.SKY, 2.0)
	navball_control.draw_line(Vector2(center.x - 12, center.y), Vector2(center.x + 12, center.y), InterfaceStyle.SOLAR, 2.0)
	navball_control.draw_line(Vector2(center.x, center.y - 12), Vector2(center.x, center.y + 12), InterfaceStyle.SOLAR, 2.0)
	navball_control.draw_circle(center, 3.0, InterfaceStyle.IVORY)
	navball_control.draw_arc(center, radius, 0.0, TAU, 40, InterfaceStyle.HAIRLINE, 2.0)

func get_map_bounds() -> Rect2:
	var min_x := 0.0
	var max_x := 0.0
	var min_z := 0.0
	var max_z := 0.0
	var points: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(platform_a_pos.x, platform_a_pos.z),
		Vector2(platform_b_pos.x, platform_b_pos.z),
	]
	for v in [booster_vehicle, ship_vehicle, active_vehicle]:
		if v and is_instance_valid(v):
			points.append(Vector2(v.global_position.x, v.global_position.z))
	for p in points:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.y)
		max_z = maxf(max_z, p.y)
	var cx := (min_x + max_x) * 0.5
	var cz := (min_z + max_z) * 0.5
	var half := maxf(maxf(max_x - min_x, max_z - min_z) * 0.5, 500.0) * 1.12
	return Rect2(cx - half, cz - half, half * 2.0, half * 2.0)

func _on_map_draw() -> void:
	var rect_size := map_control.size
	var bg_rect := Rect2(Vector2.ZERO, rect_size)
	map_control.draw_rect(bg_rect, Color(0.07, 0.065, 0.06, 0.92))
	map_control.draw_rect(bg_rect, InterfaceStyle.HAIRLINE, false, 1.5)
	var bounds := get_map_bounds()
	var map_min_x := bounds.position.x
	var map_max_x := bounds.end.x
	var map_min_z := bounds.position.y
	var map_max_z := bounds.end.y
	var px_per_m := (rect_size.x - 20.0) / maxf(bounds.size.x, 1.0)
	var to_screen := func(world_x: float, world_z: float) -> Vector2:
		var tx: float = (world_x - map_min_x) / (map_max_x - map_min_x)
		var tz: float = (world_z - map_min_z) / (map_max_z - map_min_z)
		return Vector2(lerpf(10.0, rect_size.x - 10.0, tx), lerpf(rect_size.y - 10.0, 10.0, tz))
	var coast_p1: Vector2 = to_screen.call(0.0, map_min_z)
	var coast_p2: Vector2 = to_screen.call(0.0, map_max_z)
	map_control.draw_line(coast_p1, coast_p2, Color(InterfaceStyle.PHOSPHOR.r, InterfaceStyle.PHOSPHOR.g, InterfaceStyle.PHOSPHOR.b, 0.55), 2.0)
	var pad_screen: Vector2 = to_screen.call(0.0, 0.0)
	map_control.draw_circle(pad_screen, 4.0, InterfaceStyle.IVORY)
	var plat_a_screen: Vector2 = to_screen.call(platform_a_pos.x, platform_a_pos.z)
	map_control.draw_circle(plat_a_screen, 5.0, InterfaceStyle.SKY)
	map_control.draw_string(InterfaceStyle.body_font(500), plat_a_screen + Vector2(-15, -8), "Plat A", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, InterfaceStyle.SKY)
	var plat_b_screen: Vector2 = to_screen.call(platform_b_pos.x, platform_b_pos.z)
	map_control.draw_circle(plat_b_screen, 5.0, InterfaceStyle.SOLAR)
	map_control.draw_string(InterfaceStyle.body_font(500), plat_b_screen + Vector2(-15, -8), "Plat B", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, InterfaceStyle.SOLAR)
	if booster_vehicle and is_instance_valid(booster_vehicle):
		var b_screen: Vector2 = to_screen.call(booster_vehicle.global_position.x, booster_vehicle.global_position.z)
		map_control.draw_circle(b_screen, 4.0, InterfaceStyle.PHOSPHOR)
		var b_vel := Vector2(booster_vehicle.linear_velocity.x, -booster_vehicle.linear_velocity.z) * px_per_m * 6.0
		if b_vel.length() > 28.0:
			b_vel = b_vel.normalized() * 28.0
		map_control.draw_line(b_screen, b_screen + b_vel, InterfaceStyle.PHOSPHOR, 1.5)
	if ship_vehicle and is_instance_valid(ship_vehicle):
		var s_screen: Vector2 = to_screen.call(ship_vehicle.global_position.x, ship_vehicle.global_position.z)
		map_control.draw_circle(s_screen, 4.0, InterfaceStyle.SOLAR)
		var s_vel := Vector2(ship_vehicle.linear_velocity.x, -ship_vehicle.linear_velocity.z) * px_per_m * 6.0
		if s_vel.length() > 28.0:
			s_vel = s_vel.normalized() * 28.0
		map_control.draw_line(s_screen, s_screen + s_vel, InterfaceStyle.SOLAR, 1.5)
	if active_vehicle and is_instance_valid(active_vehicle) and active_vehicle.vehicle_name == "Stack":
		var st_screen: Vector2 = to_screen.call(active_vehicle.global_position.x, active_vehicle.global_position.z)
		map_control.draw_circle(st_screen, 4.5, InterfaceStyle.IVORY)

# ---------------------------------------------------------------- UI construction

func _style_panels() -> void:
	var glass := InterfaceStyle.glass_box(14, 10.0)
	for panel in [simple_cluster, pro_panel, recovery_panel, map_container, navball_container]:
		if panel != null:
			if panel == pro_panel:
				panel.add_theme_stylebox_override("panel", InterfaceStyle.glass_box(12, 8.0))
			else:
				panel.add_theme_stylebox_override("panel", glass)
	var top_bar := get_node_or_null("TopBar") as PanelContainer
	if top_bar != null:
		var sb := InterfaceStyle.glass_box(12, 8.0)
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		top_bar.add_theme_stylebox_override("panel", sb)
	if warning_panel != null:
		_style_warning_panel(InterfaceStyle.CAUTION)
	if banner_panel != null:
		banner_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 8.0, 1))
	if hint_panel != null:
		hint_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.SKY, 12, 8.0, 1))
	# Typography: Space Grotesk display, Inter body, JetBrains Mono numbers.
	InterfaceStyle.style_label(lbl_vehicle_name, "label_sm", InterfaceStyle.SOLAR)
	InterfaceStyle.style_label(lbl_flight_phase, "label_sm", InterfaceStyle.IVORY)
	InterfaceStyle.style_label(lbl_mission_time, "num_sm", InterfaceStyle.SKY)
	InterfaceStyle.style_label(lbl_control_mode, "label_sm", InterfaceStyle.PHOSPHOR)
	InterfaceStyle.style_label(lbl_camera_mode, "label_sm", InterfaceStyle.MUTED)
	InterfaceStyle.style_label(lbl_objective, "label", InterfaceStyle.SKY)
	for path in ["SimpleCluster/VBox/BigRow/AltBox/LblAltCap", "SimpleCluster/VBox/BigRow/SpeedBox/LblSpeedCap"]:
		InterfaceStyle.style_label(get_node_or_null(path) as Label, "label_sm", InterfaceStyle.MUTED)
	InterfaceStyle.style_label(lbl_alt_big, "num_xl", InterfaceStyle.IVORY)
	InterfaceStyle.style_label(lbl_speed_big, "num_lg", InterfaceStyle.IVORY)
	InterfaceStyle.style_label(lbl_throttle_big, "num_sm", InterfaceStyle.SOLAR)
	InterfaceStyle.style_label(lbl_stage_big, "num_sm", InterfaceStyle.SKY)
	InterfaceStyle.style_label(lbl_warning_icon, "title", InterfaceStyle.CAUTION)
	InterfaceStyle.style_label(lbl_warning_text, "body", InterfaceStyle.IVORY)
	InterfaceStyle.style_label(lbl_banner, "body", InterfaceStyle.IVORY)
	InterfaceStyle.style_label(lbl_hint, "body", InterfaceStyle.IVORY)
	if lbl_hint != null:
		lbl_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl_hint.clip_text = false
	for lbl in [lbl_booster_phase, lbl_booster_dist, lbl_booster_status, lbl_ship_phase, lbl_ship_dist, lbl_ship_status]:
		InterfaceStyle.style_label(lbl, "label_sm", InterfaceStyle.SAND)
	if caption_panel != null:
		caption_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.SKY, 12, 8.0, 1))
	if lbl_caption != null:
		InterfaceStyle.style_label(lbl_caption, "title", InterfaceStyle.IVORY)

func _style_warning_panel(color: Color) -> void:
	if warning_panel == null:
		return
	var sb := InterfaceStyle.panel_box(Color(0.07, 0.065, 0.06, 0.95), color, 12, 8.0, 2)
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	warning_panel.add_theme_stylebox_override("panel", sb)

func _build_pro_grid() -> void:
	var vbox := get_node_or_null("TelemetryPanel/VBox") as VBoxContainer
	if vbox == null:
		return
	for child in vbox.get_children():
		if child is CanvasItem:
			(child as CanvasItem).visible = false
	pro_header_flight = _make_pro_header("ProHeaderFlight", "FLIGHT")
	vbox.add_child(pro_header_flight)
	var grid := GridContainer.new()
	grid.name = "ProGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 0)
	vbox.add_child(grid)
	pro_alt = _make_pro_label("ProAlt", "ALT 0 m")
	pro_vs = _make_pro_label("ProVS", "V/S +0 m/s")
	pro_hs = _make_pro_label("ProHS", "H/S 0 m/s")
	pro_speed = _make_pro_label("ProSpeed", "SPD 0 m/s")
	pro_q = _make_pro_label("ProQ", "Q 0.0 kPa")
	pro_clear = _make_pro_label("ProClear", "CLR 0 m")
	for lbl in [pro_alt, pro_vs, pro_hs, pro_speed, pro_q, pro_clear]:
		grid.add_child(lbl)
	pro_header_vehicle = _make_pro_header("ProHeaderVehicle", "VEHICLE")
	vbox.add_child(pro_header_vehicle)
	var grid2 := GridContainer.new()
	grid2.name = "ProGridVehicle"
	grid2.columns = 2
	grid2.add_theme_constant_override("h_separation", 4)
	grid2.add_theme_constant_override("v_separation", 0)
	vbox.add_child(grid2)
	pro_fuel = _make_pro_label("ProFuel", "FUEL 0 t")
	pro_phase = _make_pro_label("ProPhase", "0% · PRE")
	pro_control = _make_pro_label("ProControl", "AUTO · CHASE")
	pro_time = _make_pro_label("ProTime", "T+00:00")
	for lbl in [pro_fuel, pro_phase, pro_control, pro_time]:
		grid2.add_child(lbl)
	pro_header_orbit = _make_pro_header("ProHeaderOrbit", "ORBIT")
	vbox.add_child(pro_header_orbit)
	var grid3 := GridContainer.new()
	grid3.name = "ProGridOrbit"
	grid3.columns = 2
	grid3.add_theme_constant_override("h_separation", 4)
	grid3.add_theme_constant_override("v_separation", 0)
	vbox.add_child(grid3)
	pro_orbit = _make_pro_label("ProOrbit", "AP 65 km")
	pro_sep = _make_pro_label("ProSep", "SEP 31 km")
	pro_booster = _make_pro_label("ProBooster", "BOOSTER ATTACH")
	pro_ship = _make_pro_label("ProShip", "SHIP ATTACH")
	for lbl in [pro_orbit, pro_sep, pro_booster, pro_ship]:
		grid3.add_child(lbl)
	# Round 14d Advanced-only detail rows: one readable full-width row each.
	var detail_box := VBoxContainer.new()
	detail_box.name = "ProDetailBox"
	detail_box.add_theme_constant_override("separation", 0)
	vbox.add_child(detail_box)
	pro_period = _make_pro_detail_label("ProPeriod", UiDepthScript.label("orbit_period") + " --")
	pro_ecc = _make_pro_detail_label("ProEcc", UiDepthScript.label("eccentricity") + " --")
	pro_inc = _make_pro_detail_label("ProInc", UiDepthScript.label("inclination") + " --")
	pro_node = _make_pro_detail_label("ProNode", UiDepthScript.label("time_to_node") + " --")
	pro_heat = _make_pro_detail_label("ProHeat", UiDepthScript.label("heat") + " --")
	for lbl in [pro_period, pro_ecc, pro_inc, pro_node, pro_heat]:
		detail_box.add_child(lbl)
	UiDepthScript.apply_detail_row(pro_period, UiDepthScript.is_advanced())
	UiDepthScript.apply_detail_row(pro_ecc, UiDepthScript.is_advanced())
	UiDepthScript.apply_detail_row(pro_inc, UiDepthScript.is_advanced())
	UiDepthScript.apply_detail_row(pro_node, UiDepthScript.is_advanced())
	UiDepthScript.apply_detail_row(pro_heat, UiDepthScript.is_advanced())

func _make_pro_header(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InterfaceStyle.style_label(label, "label_sm", InterfaceStyle.SKY)
	return label

func _pro_column_width() -> float:
	var font: Font = InterfaceStyle.mono_font(500)
	if font == null:
		return 120.0
	var samples := ["ALT 999.9 km", "V/S -999 m/s", "H/S 999 m/s", "SPD 9999 m/s", "Q 99.9 kPa", "CLR 99.9 km", "FUEL 1,150 t", "100% · TERM", "AUTO · CHASE", "T+00:00", "AP 999 km", "SEP 999 km", "BOOSTER ATTACH", "SHIP ATTACH"]
	var w := 0.0
	for s in samples:
		w = maxf(w, font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x)
	return ceilf(w) + 2.0

func _make_pro_label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InterfaceStyle.style_label(label, "num_sm", InterfaceStyle.IVORY)
	label.custom_minimum_size = Vector2(_pro_column_width(), 0.0)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label

## Round 14d: full-width Advanced-only detail row (smaller type, no column widening).
func _make_pro_detail_label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InterfaceStyle.style_label(label, "label_sm", InterfaceStyle.IVORY)
	label.custom_minimum_size = Vector2(0.0, 0.0)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label

func _add_controls() -> void:
	InterfaceStyle.apply(self)
	_controls_bar = HBoxContainer.new()
	_controls_bar.name = "ControlsBar"
	_controls_bar.position = Vector2(16, 596)
	_controls_bar.add_theme_constant_override("separation", 8)
	add_child(_controls_bar)
	var controls := Button.new()
	controls.name = "BtnControls"
	controls.text = "?"
	controls.focus_mode = Control.FOCUS_NONE
	controls.custom_minimum_size = Vector2(0, 40)
	InterfaceStyle.apply_secondary(controls)
	controls.add_theme_font_size_override("font_size", 13)
	controls.pressed.connect(func() -> void:
		if AudioManager.instance != null:
			AudioManager.instance.play_event("ui.tap")
		open_help(HelpContentScript.screen_article("hud")))
	_controls_bar.add_child(controls)
	_btn_telemetry_toggle = Button.new()
	_btn_telemetry_toggle.name = "BtnTelemetryToggle"
	_btn_telemetry_toggle.text = "HUD: Simple"
	_btn_telemetry_toggle.focus_mode = Control.FOCUS_NONE
	_btn_telemetry_toggle.custom_minimum_size = Vector2(0, 40)
	InterfaceStyle.apply_secondary(_btn_telemetry_toggle)
	_btn_telemetry_toggle.add_theme_font_size_override("font_size", 13)
	_btn_telemetry_toggle.pressed.connect(func() -> void:
		if AudioManager.instance != null:
			AudioManager.instance.play_event("ui.toggle")
		set_hud_mode("pro" if hud_mode == "simple" else "simple"))
	_controls_bar.add_child(_btn_telemetry_toggle)

func _add_touch_controls() -> void:
	touch_controls = TouchControlsScript.new()
	touch_controls.name = "TouchControls"
	add_child(touch_controls)
	if touch_controls.has_method("setup"):
		touch_controls.setup(game_manager)

func _update_controls_visibility() -> void:
	if _controls_bar == null:
		return
	var touch_visible := TouchControlsScript.is_touch_device()
	if touch_controls != null and is_instance_valid(touch_controls):
		if "force_visible" in touch_controls and _b(touch_controls.get("force_visible")):
			touch_visible = true
	_controls_bar.visible = not touch_visible and not _phone_layout

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_hud()
