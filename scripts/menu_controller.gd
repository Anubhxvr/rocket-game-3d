class_name MenuController
extends Control
## Title, Mission Control (planet map + missions), Rocket Builder entry,
## pause, controls and results screens. Keeps every legacy node path.

const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const RocketBuilderScene = preload("res://scenes/rocket_builder.tscn")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")

const RENDER_SCALE_LOW := 0.70
const RENDER_SCALE_BALANCED := 0.75

const ACCENT_CYAN := Color(0.45, 0.88, 1.0)
const ACCENT_GOLD := Color(1.0, 0.85, 0.36)
const TEXT_MAIN := Color(0.92, 0.96, 1.0)
const TEXT_DIM := Color(0.68, 0.82, 0.92)

@export var game_manager: Node

# Buttons in Title Screen
@onready var btn_launch: Button = $TitleScreen/Panel/VBox/BtnLaunch
@onready var btn_controls_title: Button = $TitleScreen/Panel/VBox/BtnControls
@onready var btn_mission_control_title: Button = $TitleScreen/Panel/VBox/BtnMissionControl
@onready var btn_rocket_builder_title: Button = $TitleScreen/Panel/VBox/BtnRocketBuilder
@onready var lbl_title_summary: Label = $TitleScreen/Panel/VBox/LblMissionInfo
@onready var lbl_title_rocket: Label = $TitleScreen/Panel/VBox/LblRocketInfo
@onready var lbl_title_progress: Label = $TitleScreen/Panel/VBox/LblProgress

# Buttons in Pause Menu
@onready var btn_resume: Button = $PauseMenu/Panel/VBox/BtnResume
@onready var btn_restart_pause: Button = $PauseMenu/Panel/VBox/BtnRestart
@onready var btn_controls_pause: Button = $PauseMenu/Panel/VBox/BtnControls
@onready var btn_pause_to_title: Button = $PauseMenu/Panel/VBox/BtnMissionControlPause
@onready var slider_master_vol: HSlider = $PauseMenu/Panel/VBox/MasterVol/Slider
@onready var slider_sfx_vol: HSlider = $PauseMenu/Panel/VBox/SFXVol/Slider
@onready var check_shake: CheckBox = $PauseMenu/Panel/VBox/CheckShake
@onready var lbl_fps: Label = get_node_or_null("PauseMenu/Panel/VBox/LblFPS")

# Controls Panel
@onready var btn_close_controls: Button = $ControlsPanel/Panel/VBox/BtnClose

# Results Screen
@onready var btn_restart_results: Button = $ResultsScreen/Panel/VBox/BtnRestart
@onready var btn_results_mission_control: Button = $ResultsScreen/Panel/VBox/ResultNav/BtnMissionControl
@onready var btn_results_title: Button = $ResultsScreen/Panel/VBox/ResultNav/BtnTitle

# Mission Control overlay state
var _mission_control: Control = null
var _mc_open: bool = false
var _mc_planet_id: String = "earth"
var _mc_selected_mission_id: String = "earth_coastal_01"
var _planet_buttons: Dictionary = {}
var _mission_list: VBoxContainer = null
var _lbl_mc_progress: Label = null
var _lbl_missions_header: Label = null
var _lbl_planet_name: Label = null
var _lbl_planet_subtitle: Label = null
var _lbl_planet_stats: Label = null
var _lbl_planet_desc: Label = null
var _lbl_planet_facts: Label = null
var _lbl_rocket_compat: Label = null

# Builder overlay state
var _builder: RocketBuilder = null
var _builder_return_screen: String = "title"

var _result_context: Dictionary = {}

# Launch-block message (TWR below 1.0 on the selected world).
var _lbl_launch_blocked: Label = null
var _lbl_launch_blocked_mc: Label = null
var _launch_block_message: String = ""

# Pause-menu FPS counter state (updated only when the integer changes).
var _last_fps: int = -1
var fps_label_updates: int = 0

func _ready() -> void:
	_add_options()
	_connect_signals()
	_build_mission_control()
	_ensure_builder()
	_connect_game_signals()
	_sync_from_game_manager()
	_refresh_all()
	# Headless checks keep the deterministic Earth default; web/desktop reload
	# the saved mission and rocket from the pilot profile.
	if DisplayServer.get_name() != "headless":
		restore_saved_selection_ui()

# ---------------------------------------------------------------- public API

func restore_saved_selection_ui() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("restore_saved_selection"):
		game_manager.restore_saved_selection()
	_sync_from_game_manager()
	_refresh_all()

func set_result_context(context: Dictionary) -> void:
	_result_context = context.duplicate(true)

func show_launch_blocked(reason: String) -> void:
	_launch_block_message = reason
	_update_launch_blocked_labels()

func clear_launch_blocked() -> void:
	_launch_block_message = ""
	_update_launch_blocked_labels()

func _update_launch_blocked_labels() -> void:
	if not is_node_ready():
		return
	if _lbl_launch_blocked != null:
		_lbl_launch_blocked.text = _launch_block_message
		_lbl_launch_blocked.visible = _launch_block_message != ""
	if _lbl_launch_blocked_mc != null:
		_lbl_launch_blocked_mc.text = _launch_block_message
		_lbl_launch_blocked_mc.visible = _launch_block_message != ""

func show_title(visible_state: bool) -> void:
	# GameManager._ready calls show_title before MenuController._ready runs.
	if not is_node_ready():
		$TitleScreen.visible = visible_state
		var hud_pre := get_node_or_null("../HUD")
		if hud_pre:
			hud_pre.visible = not visible_state
		return
	if visible_state:
		clear_launch_blocked()
		_mc_open = false
		if _mission_control != null:
			_mission_control.visible = false
		if _builder != null and is_instance_valid(_builder):
			_builder.visible = false
		$ResultsScreen.visible = false
		_sync_from_game_manager()
		_refresh_all()
	else:
		_mc_open = false
		if _mission_control != null:
			_mission_control.visible = false
		if _builder != null and is_instance_valid(_builder):
			_builder.visible = false
	$TitleScreen.visible = visible_state
	var hud := get_node_or_null("../HUD")
	if hud:
		hud.visible = not visible_state

func show_pause(visible_state: bool) -> void:
	$PauseMenu.visible = visible_state
	if visible_state:
		_last_fps = -1
		_update_fps_label(int(round(Engine.get_frames_per_second())))

func _process(_delta: float) -> void:
	if $PauseMenu.visible:
		_update_fps_label(int(round(Engine.get_frames_per_second())))

## 0 = Low (phone default), 1 = Balanced (laptop/desktop default).
static func default_quality_index(is_phone: bool) -> int:
	return 0 if is_phone else 1

func _update_fps_label(fps: int) -> void:
	var value := maxi(fps, 0)
	if value == _last_fps:
		return
	_last_fps = value
	fps_label_updates += 1
	if lbl_fps != null:
		lbl_fps.text = "FPS: %d" % value

func show_controls(visible_state: bool) -> void:
	$ControlsPanel.visible = visible_state

func show_results(full_success: bool, elapsed: float, booster_fuel: float, ship_fuel: float, b_success: bool, s_success: bool) -> void:
	$ResultsScreen.visible = true
	var title_lbl: Label = $ResultsScreen/Panel/VBox/LblResultTitle
	var mission_lbl: Label = $ResultsScreen/Panel/VBox/LblResultMission
	var xp_lbl: Label = $ResultsScreen/Panel/VBox/LblResultXP
	var details_lbl: Label = $ResultsScreen/Panel/VBox/LblResultDetails
	if title_lbl:
		title_lbl.text = "FULL MISSION SUCCESS!" if full_success else "MISSION CONCLUDED"
		title_lbl.modulate = Color(0.2, 1.0, 0.4) if full_success else Color(1.0, 0.7, 0.2)

	var mission := _selected_mission_safe()
	var mission_name := str(_result_context.get("mission_name", mission.get("name", "Coastal Flight / 01")))
	if mission_name == "":
		mission_name = "Coastal Flight / 01"
	var planet_name := str(_result_context.get("planet_name", ""))
	if planet_name == "":
		planet_name = _planet_name_from_mission(mission)
	if mission_lbl:
		mission_lbl.text = "%s  ·  %s" % [mission_name, planet_name]

	if xp_lbl:
		var xp_gained := int(_result_context.get("xp_gained", 0))
		var xp_total := int(_result_context.get("xp_after", ProfileScript.get_total_xp()))
		var rank := str(_result_context.get("rank", ProfileScript.get_rank()))
		var record := _result_record()
		var stamp_txt := ""
		if bool(record.get("completed", false)):
			stamp_txt = "  ·  STAMP EARNED" if xp_gained > 0 else "  ·  STAMPED"
		var sign_txt := "+" if xp_gained >= 0 else ""
		xp_lbl.text = "XP %s%d  ·  Total %d XP  ·  %s%s" % [sign_txt, xp_gained, xp_total, rank, stamp_txt]

	if details_lbl:
		var booster_stat: String = "RECOVERED ON PLATFORM A" if b_success else "RECOVERY FAILED"
		var ship_stat: String = "RECOVERED ON PLATFORM B" if s_success else "RECOVERY FAILED"
		var text := "Mission Duration: %.1f seconds\n\nBooster -> %s\nRemaining Propellant: %.0f kg\n\nStarship -> %s\nRemaining Propellant: %.0f kg" % [
			elapsed, booster_stat, booster_fuel, ship_stat, ship_fuel
		]
		var bodies: Array = []
		if is_instance_valid(game_manager):
			bodies = [game_manager.current_booster, game_manager.current_ship]
		for body in bodies:
			if is_instance_valid(body):
				var details: Dictionary = body.recovery_details
				text += "\n%s: %s | error %.2f m | Vv %.2f m/s | Vh %.2f m/s" % [body.vehicle_name, body.recovery_result, details.get("dist_from_center", 0.0), details.get("vert_speed", 0.0), details.get("horiz_speed", 0.0)]
		var record := _result_record()
		if bool(record.get("completed", false)):
			var bb := float(record.get("best_booster_error", -1.0))
			var bs := float(record.get("best_ship_error", -1.0))
			if bb >= 0.0 or bs >= 0.0:
				text += "\n\nBest landing error  ·  Booster %.2f m  ·  Ship %.2f m" % [maxf(bb, 0.0), maxf(bs, 0.0)]
		details_lbl.text = text

# ---------------------------------------------------------------- setup

func _connect_signals() -> void:
	if btn_launch:
		btn_launch.pressed.connect(_on_launch_pressed)
	if btn_controls_title:
		btn_controls_title.pressed.connect(_on_controls_pressed)
	if btn_mission_control_title:
		btn_mission_control_title.pressed.connect(_open_mission_control)
	if btn_rocket_builder_title:
		btn_rocket_builder_title.pressed.connect(func() -> void: _open_builder("title"))
	if btn_resume:
		btn_resume.pressed.connect(_on_resume_pressed)
	if btn_restart_pause:
		btn_restart_pause.pressed.connect(_on_restart_pressed)
	if btn_controls_pause:
		btn_controls_pause.pressed.connect(_on_controls_pressed)
	if btn_pause_to_title:
		btn_pause_to_title.pressed.connect(_on_pause_to_title_pressed)
	if btn_close_controls:
		btn_close_controls.pressed.connect(_on_close_controls_pressed)
	if btn_restart_results:
		btn_restart_results.pressed.connect(_on_restart_pressed)
	if btn_results_mission_control:
		btn_results_mission_control.pressed.connect(_on_results_mission_control_pressed)
	if btn_results_title:
		btn_results_title.pressed.connect(_on_results_title_pressed)

	if slider_master_vol:
		slider_master_vol.value = 80.0
		slider_master_vol.value_changed.connect(_on_master_vol_changed)
	if slider_sfx_vol:
		slider_sfx_vol.value = 80.0
		slider_sfx_vol.value_changed.connect(_on_sfx_vol_changed)
	if check_shake:
		check_shake.button_pressed = true
		check_shake.toggled.connect(_on_shake_toggled)

func _connect_game_signals() -> void:
	if not is_instance_valid(game_manager):
		return
	for sig_name in ["mission_changed", "rocket_changed"]:
		if game_manager.has_signal(sig_name):
			var cb := Callable(self, "_on_game_mission_changed" if sig_name == "mission_changed" else "_on_game_rocket_changed")
			if not game_manager.is_connected(sig_name, cb):
				game_manager.connect(sig_name, cb)

func _ensure_builder() -> void:
	if _builder != null and is_instance_valid(_builder):
		return
	_builder = RocketBuilderScene.instantiate() as RocketBuilder
	if _builder == null:
		return
	_builder.name = "RocketBuilder"
	add_child(_builder)
	_builder.setup(game_manager)
	_builder.closed.connect(_on_builder_closed)

# ---------------------------------------------------------------- button handlers

func _on_launch_pressed() -> void:
	if not is_instance_valid(game_manager) or not game_manager.has_method("start_mission"):
		_hide_overlays_for_flight()
		return
	var result = game_manager.start_mission()
	if result == null or bool(result):
		_hide_overlays_for_flight()

func _on_resume_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("toggle_pause"):
		game_manager.toggle_pause()

func _on_restart_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("restart_mission"):
		game_manager.restart_mission()

func _on_controls_pressed() -> void:
	show_controls(true)

func _on_close_controls_pressed() -> void:
	show_controls(false)

func _on_pause_to_title_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
		game_manager.return_to_menu()
	else:
		$PauseMenu.visible = false
		show_title(true)

func _on_results_mission_control_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
		game_manager.return_to_menu()
	else:
		$ResultsScreen.visible = false
		show_title(true)
	_open_mission_control()

func _on_results_title_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
		game_manager.return_to_menu()
	else:
		$ResultsScreen.visible = false
		show_title(true)

func _on_master_vol_changed(val: float) -> void:
	if AudioManager.instance:
		AudioManager.instance.master_volume = val / 100.0

func _on_sfx_vol_changed(val: float) -> void:
	if AudioManager.instance:
		AudioManager.instance.sfx_volume = val / 100.0

func _on_shake_toggled(toggled_on: bool) -> void:
	if is_instance_valid(game_manager) and "camera_controller" in game_manager and game_manager.camera_controller:
		game_manager.camera_controller.shake_enabled = toggled_on

# ---------------------------------------------------------------- builder

func _open_builder(return_screen: String) -> void:
	_builder_return_screen = return_screen
	_ensure_builder()
	if _builder == null:
		return
	if _builder.get_parent() == self:
		move_child(_builder, get_child_count() - 1)
	_builder.open_builder()

func _on_builder_closed() -> void:
	_refresh_all()

# ---------------------------------------------------------------- Mission Control

func _build_mission_control() -> void:
	var mc := Control.new()
	mc.name = "MissionControl"
	mc.visible = false
	mc.process_mode = Node.PROCESS_MODE_ALWAYS
	mc.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(mc)
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mission_control = mc

	var bg := ColorRect.new()
	bg.name = "DimBackground"
	bg.color = Color(0.005, 0.015, 0.03, 0.88)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	mc.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	mc.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "MainPanel"
	margin.add_child(panel)
	var root := VBoxContainer.new()
	root.name = "Root"
	root.add_theme_constant_override("separation", 8)
	panel.add_child(root)

	# --- Header
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)
	var title := _make_label("MISSION CONTROL", 22, ACCENT_GOLD)
	title.name = "LblTitle"
	header.add_child(title)
	_lbl_mc_progress = _make_label("", 12, TEXT_DIM)
	_lbl_mc_progress.name = "LblProgress"
	_lbl_mc_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_mc_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_mc_progress.clip_text = true
	header.add_child(_lbl_mc_progress)
	var btn_back := _make_button("BtnMissionControlBack", "BACK TO TITLE", 170.0, 44.0)
	btn_back.pressed.connect(_close_mission_control_to_title)
	header.add_child(btn_back)

	# --- Body
	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root.add_child(body)

	var left := VBoxContainer.new()
	left.name = "LeftColumn"
	left.custom_minimum_size = Vector2(430.0, 0.0)
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)

	var map_panel := PanelContainer.new()
	map_panel.name = "MapPanel"
	left.add_child(map_panel)
	var map_vbox := VBoxContainer.new()
	map_vbox.name = "MapVBox"
	map_vbox.add_theme_constant_override("separation", 5)
	map_panel.add_child(map_vbox)
	map_vbox.add_child(_make_label("SOLAR SYSTEM MAP  ·  pick a world", 12, ACCENT_CYAN))
	var grid := GridContainer.new()
	grid.name = "PlanetGrid"
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	map_vbox.add_child(grid)
	for planet_id in PlanetCatalogScript.get_ids():
		var planet := PlanetCatalogScript.get_planet(str(planet_id))
		var btn := Button.new()
		btn.name = "PlanetButton_%s" % str(planet_id)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		btn.custom_minimum_size = Vector2(72.0, 58.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.tooltip_text = "%s — %s" % [str(planet.get("name", planet_id)), str(planet.get("subtitle", ""))]
		btn.pressed.connect(_on_planet_pressed.bind(str(planet_id)))
		grid.add_child(btn)
		_planet_buttons[str(planet_id)] = btn
	var map_hint := _make_label("Sun at the centre  ·  Mercury is closest  ·  Moon orbits Earth", 10, Color(0.6, 0.74, 0.85))
	map_hint.name = "LblMapHint"
	map_vbox.add_child(map_hint)

	var detail_panel := PanelContainer.new()
	detail_panel.name = "PlanetDetailPanel"
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(detail_panel)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.name = "PlanetDetailScroll"
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_panel.add_child(detail_scroll)
	var detail_vbox := VBoxContainer.new()
	detail_vbox.name = "PlanetDetailVBox"
	detail_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_vbox.add_theme_constant_override("separation", 4)
	detail_scroll.add_child(detail_vbox)
	_lbl_planet_name = _make_label("", 20, ACCENT_GOLD)
	_lbl_planet_name.name = "LblPlanetName"
	detail_vbox.add_child(_lbl_planet_name)
	_lbl_planet_subtitle = _make_label("", 12, ACCENT_CYAN)
	_lbl_planet_subtitle.name = "LblPlanetSubtitle"
	_lbl_planet_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_subtitle.custom_minimum_size = Vector2(386.0, 0.0)
	detail_vbox.add_child(_lbl_planet_subtitle)
	_lbl_planet_stats = _make_label("", 12, TEXT_MAIN)
	_lbl_planet_stats.name = "LblPlanetStats"
	_lbl_planet_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_stats.custom_minimum_size = Vector2(386.0, 0.0)
	detail_vbox.add_child(_lbl_planet_stats)
	_lbl_planet_desc = _make_label("", 12, TEXT_DIM)
	_lbl_planet_desc.name = "LblPlanetDescription"
	_lbl_planet_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_desc.custom_minimum_size = Vector2(386.0, 0.0)
	detail_vbox.add_child(_lbl_planet_desc)
	_lbl_planet_facts = _make_label("", 12, Color(0.82, 0.92, 1.0))
	_lbl_planet_facts.name = "LblPlanetFacts"
	_lbl_planet_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_facts.custom_minimum_size = Vector2(386.0, 0.0)
	detail_vbox.add_child(_lbl_planet_facts)

	var right := VBoxContainer.new()
	right.name = "RightColumn"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)

	var missions_panel := PanelContainer.new()
	missions_panel.name = "MissionsPanel"
	missions_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(missions_panel)
	var missions_vbox := VBoxContainer.new()
	missions_vbox.name = "MissionsVBox"
	missions_vbox.add_theme_constant_override("separation", 5)
	missions_panel.add_child(missions_vbox)
	_lbl_missions_header = _make_label("MISSIONS", 13, ACCENT_CYAN)
	_lbl_missions_header.name = "LblMissionsHeader"
	missions_vbox.add_child(_lbl_missions_header)
	var mission_scroll := ScrollContainer.new()
	mission_scroll.name = "MissionsScroll"
	mission_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mission_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	missions_vbox.add_child(mission_scroll)
	_mission_list = VBoxContainer.new()
	_mission_list.name = "MissionList"
	_mission_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mission_list.add_theme_constant_override("separation", 6)
	mission_scroll.add_child(_mission_list)

	var compat_panel := PanelContainer.new()
	compat_panel.name = "RocketPanel"
	right.add_child(compat_panel)
	var compat_vbox := VBoxContainer.new()
	compat_vbox.name = "RocketVBox"
	compat_vbox.add_theme_constant_override("separation", 4)
	compat_panel.add_child(compat_vbox)
	compat_vbox.add_child(_make_label("ROCKET COMPATIBILITY", 12, ACCENT_CYAN))
	_lbl_rocket_compat = _make_label("", 13, TEXT_MAIN)
	_lbl_rocket_compat.name = "LblRocketCompat"
	_lbl_rocket_compat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_rocket_compat.custom_minimum_size = Vector2(0.0, 46.0)
	compat_vbox.add_child(_lbl_rocket_compat)

	_lbl_launch_blocked_mc = _make_label("", 12, Color(1.0, 0.42, 0.36))
	_lbl_launch_blocked_mc.name = "LblLaunchBlockedMC"
	_lbl_launch_blocked_mc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_launch_blocked_mc.visible = false
	right.add_child(_lbl_launch_blocked_mc)

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 8)
	right.add_child(actions)
	var btn_build := _make_button("BtnBuildRocket", "BUILD ROCKET", 0.0, 48.0)
	btn_build.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_build.pressed.connect(func() -> void: _open_builder("mission_control"))
	actions.add_child(btn_build)
	var btn_launch := _make_button("BtnLaunchSelected", "LAUNCH SELECTED MISSION", 0.0, 48.0)
	btn_launch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_launch.add_theme_color_override("font_color", Color(0.35, 1.0, 0.5))
	btn_launch.pressed.connect(_on_launch_pressed)
	actions.add_child(btn_launch)

func _open_mission_control() -> void:
	if _mission_control == null:
		return
	if _builder != null and is_instance_valid(_builder):
		_builder.visible = false
	$TitleScreen.visible = false
	$PauseMenu.visible = false
	$ResultsScreen.visible = false
	$ControlsPanel.visible = false
	var hud := get_node_or_null("../HUD")
	if hud:
		hud.visible = false
	_sync_from_game_manager()
	_mc_open = true
	_mission_control.visible = true
	_refresh_all()

func _close_mission_control_to_title() -> void:
	_mc_open = false
	if _mission_control != null:
		_mission_control.visible = false
	show_title(true)

func _hide_overlays_for_flight() -> void:
	_mc_open = false
	if _mission_control != null:
		_mission_control.visible = false
	if _builder != null and is_instance_valid(_builder):
		_builder.visible = false

func _on_planet_pressed(planet_id: String) -> void:
	if not PlanetCatalogScript.has_planet(planet_id):
		return
	_mc_planet_id = planet_id
	clear_launch_blocked()
	_refresh_all()

func _on_mission_pressed(mission_id: String) -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("select_mission"):
		if not game_manager.select_mission(mission_id):
			return
	var mission := MissionCatalogScript.get_mission(mission_id)
	_mc_selected_mission_id = mission_id
	_mc_planet_id = str(mission.get("planet_id", _mc_planet_id))
	_refresh_all()

func _on_game_mission_changed(mission_id: String) -> void:
	if not MissionCatalogScript.get_ids().has(mission_id):
		return
	clear_launch_blocked()
	_mc_selected_mission_id = mission_id
	var mission := MissionCatalogScript.get_mission(mission_id)
	_mc_planet_id = str(mission.get("planet_id", _mc_planet_id))
	_refresh_all()

func _on_game_rocket_changed(_design) -> void:
	clear_launch_blocked()
	_refresh_all()

# ---------------------------------------------------------------- refresh

func _refresh_all() -> void:
	if not is_node_ready():
		return
	_refresh_title()
	if _mission_control != null:
		_refresh_mission_control()

func _refresh_title() -> void:
	var mission := _selected_mission_safe()
	var planet := _planet_from_mission(mission)
	var design := _current_design_safe()
	var planet_name := str(planet.get("name", "Earth"))
	if lbl_title_summary != null:
		lbl_title_summary.text = "MISSION: %s  ·  WORLD: %s" % [str(mission.get("name", "Coastal Flight / 01")), planet_name]
	if lbl_title_rocket != null:
		var gravity := maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
		var twr := design.twr(gravity)
		var rec := float(planet.get("recommended_twr", 1.2))
		lbl_title_rocket.text = "ROCKET: %s  ·  TWR %.2f at %s" % [str(design.design_name), twr, planet_name]
		if twr < 1.0:
			lbl_title_rocket.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
		elif twr < rec:
			lbl_title_rocket.add_theme_color_override("font_color", Color(1.0, 0.78, 0.4))
		else:
			lbl_title_rocket.add_theme_color_override("font_color", Color(0.78, 0.92, 1.0))
	if lbl_title_progress != null:
		lbl_title_progress.text = "XP %d  ·  %s  ·  %d/%d missions stamped" % [ProfileScript.get_total_xp(), ProfileScript.get_rank(), ProfileScript.get_completed_count(), MissionCatalogScript.get_ids().size()]

func _refresh_mission_control() -> void:
	if _lbl_mc_progress != null:
		_lbl_mc_progress.text = "XP %d  ·  %s  ·  %d/%d missions stamped" % [ProfileScript.get_total_xp(), ProfileScript.get_rank(), ProfileScript.get_completed_count(), MissionCatalogScript.get_ids().size()]
	_update_planet_buttons()
	_update_planet_detail(_mc_planet_id)
	_update_rocket_compat(_mc_planet_id)

func _update_planet_buttons() -> void:
	for planet_id in PlanetCatalogScript.get_ids():
		var pid := str(planet_id)
		var btn: Button = _planet_buttons.get(pid)
		if btn == null:
			continue
		var planet := PlanetCatalogScript.get_planet(pid)
		var completed := _planet_completed(pid)
		var selected := pid == _mc_planet_id
		var status_txt := "STAMPED" if completed else str(planet.get("difficulty", ""))
		btn.text = "%s%s\n%s" % ["> " if selected else "", str(planet.get("name", pid)), status_txt]
		_style_planet_button(btn, planet, selected, completed)

func _style_planet_button(btn: Button, planet: Dictionary, selected: bool, completed: bool) -> void:
	var accent: Color = planet.get("accent", ACCENT_CYAN)
	var normal := StyleBoxFlat.new()
	normal.bg_color = accent.darkened(0.48) if selected else accent.darkened(0.74)
	normal.border_color = accent.lightened(0.35) if selected else accent.darkened(0.15)
	normal.set_border_width_all(3 if selected else 1)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 4.0
	normal.content_margin_right = 4.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = accent.darkened(0.52)
	hover.border_color = accent.lightened(0.22)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", Color(0.64, 1.0, 0.74) if completed and not selected else Color(0.94, 0.97, 1.0))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

func _update_planet_detail(planet_id: String) -> void:
	var planet := PlanetCatalogScript.get_planet(planet_id)
	if _lbl_planet_name != null:
		_lbl_planet_name.text = str(planet.get("name", planet_id))
	if _lbl_planet_subtitle != null:
		_lbl_planet_subtitle.text = str(planet.get("subtitle", ""))
	if _lbl_planet_stats != null:
		var density := float(planet.get("surface_density", 0.0))
		var atmo := "Airless — no air, no drag"
		if density > 0.0:
			if bool(planet.get("is_gas_giant", false)):
				atmo = "Cloud deck (gas giant) · density %.2f kg/m³" % density
			elif density < 0.05:
				atmo = "Thin air · density %.3f kg/m³" % density
			else:
				atmo = "Air · density %.2f kg/m³" % density
		_lbl_planet_stats.text = "Difficulty: %s\nSurface gravity: %.2f m/s²\nAtmosphere: %s\nRecommended launch TWR: %.2f" % [
			str(planet.get("difficulty", "")), float(planet.get("surface_gravity", 9.80665)), atmo, float(planet.get("recommended_twr", 1.2))
		]
	if _lbl_planet_desc != null:
		_lbl_planet_desc.text = str(planet.get("description", ""))
	if _lbl_planet_facts != null:
		var facts_raw = planet.get("facts", [])
		var facts_text := ""
		if facts_raw is Array:
			for fact in facts_raw:
				if facts_text != "":
					facts_text += "\n"
				facts_text += "• " + str(fact)
		_lbl_planet_facts.text = facts_text
	_rebuild_mission_list(planet)

func _rebuild_mission_list(planet: Dictionary) -> void:
	if _mission_list == null:
		return
	for child in _mission_list.get_children():
		_mission_list.remove_child(child)
		child.queue_free()
	var planet_id := str(planet.get("id", "earth"))
	if _lbl_missions_header != null:
		_lbl_missions_header.text = "MISSIONS AT %s  ·  click a mission to make it active" % str(planet.get("name", planet_id)).to_upper()
	var missions: Array = MissionCatalogScript.get_missions_for_planet(planet_id)
	if missions.is_empty():
		var empty_lbl := _make_label("No missions for this world yet.", 13, TEXT_DIM)
		empty_lbl.name = "LblNoMissions"
		_mission_list.add_child(empty_lbl)
		return
	for mission in missions:
		if not (mission is Dictionary):
			continue
		var btn := _build_mission_button(mission as Dictionary, planet, _mc_selected_mission_id == str((mission as Dictionary).get("id", "")))
		btn.pressed.connect(_on_mission_pressed.bind(str((mission as Dictionary).get("id", ""))))
		_mission_list.add_child(btn)

func _build_mission_button(mission: Dictionary, planet: Dictionary, selected: bool) -> Button:
	var mission_id := str(mission.get("id", ""))
	var btn := Button.new()
	btn.name = "MissionButton_%s" % mission_id
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 12)
	btn.tooltip_text = str(mission.get("description", ""))

	var completed := ProfileScript.is_completed(mission_id)
	var record := ProfileScript.get_mission_record(mission_id)
	var lines: Array[String] = []
	var head := "%s  ·  %s  ·  +%d XP" % [str(mission.get("name", mission_id)), str(mission.get("difficulty", "")), int(mission.get("reward_xp", 0))]
	if completed:
		head += "  ·  STAMPED"
	if selected:
		head = "> ACTIVE  ·  " + head
	lines.append(head)
	lines.append(_wrap_text(str(mission.get("brief", mission.get("description", ""))), 94))
	var extra := ""
	var recommended := str(mission.get("recommended_rocket", ""))
	if recommended != "":
		extra = "Recommended rocket: %s" % recommended
	if completed and float(record.get("best_ship_error", -1.0)) >= 0.0:
		if extra != "":
			extra += "   |   "
		extra += "Best ship landing error %.2f m" % float(record.get("best_ship_error", -1.0))
	if extra != "":
		lines.append(extra)
	var joined := "\n".join(PackedStringArray(lines))
	btn.text = joined
	var line_count := 1
	for i in joined.length():
		if joined.unicode_at(i) == 10:
			line_count += 1
	btn.custom_minimum_size = Vector2(0.0, 20.0 + 18.0 * float(line_count))

	if selected:
		var accent: Color = planet.get("accent", ACCENT_CYAN)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.07, 0.19, 0.26, 0.98)
		sb.border_color = accent.lightened(0.25)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(7)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0))
	return btn

func _update_rocket_compat(planet_id: String) -> void:
	if _lbl_rocket_compat == null:
		return
	var planet := PlanetCatalogScript.get_planet(planet_id)
	var design := _current_design_safe()
	var planet_name := str(planet.get("name", "this world"))
	var gravity := maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
	var rec := float(planet.get("recommended_twr", 1.2))
	var twr := design.twr(gravity)
	var text := "Rocket: %s\n" % str(design.design_name)
	var severe := twr < 1.0
	if severe:
		text += "TWR %.2f — this rocket cannot lift off here. Build a stronger rocket." % twr
	elif twr < rec:
		text += "TWR %.2f at %s (recommended %.2f). Below the recommended thrust: build a stronger rocket or expect a hard ascent." % [twr, planet_name, rec]
	else:
		text += "TWR %.2f at %s (recommended %.2f). This rocket can lift off here." % [twr, planet_name, rec]
	var warnings: Array = design.validate(gravity)
	var has_other_warning := false
	for w in warnings:
		var wt := str(w)
		if severe and (wt.contains("cannot lift off") or wt.contains("Low thrust-to-weight")):
			continue
		text += "\n• " + wt
		has_other_warning = true
	_lbl_rocket_compat.text = text
	if severe:
		_lbl_rocket_compat.add_theme_color_override("font_color", Color(1.0, 0.42, 0.36))
	elif twr < rec or has_other_warning:
		_lbl_rocket_compat.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
	else:
		_lbl_rocket_compat.add_theme_color_override("font_color", Color(0.6, 0.96, 0.68))

# ---------------------------------------------------------------- helpers

func _selected_mission_safe() -> Dictionary:
	if is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission"):
		var m = game_manager.get_selected_mission()
		if m is Dictionary and not (m as Dictionary).is_empty():
			return m as Dictionary
	return MissionCatalogScript.get_mission(str(MissionCatalogScript.get_default_id()))

func _current_design_safe() -> RocketDesign:
	if is_instance_valid(game_manager) and game_manager.has_method("get_rocket_design"):
		var d = game_manager.get_rocket_design()
		if d != null and d is RocketDesign:
			return d as RocketDesign
	return RocketDesignScript.default_design()

func _planet_from_mission(mission: Dictionary) -> Dictionary:
	var planet = mission.get("planet", null)
	if planet is Dictionary and not (planet as Dictionary).is_empty():
		return planet as Dictionary
	return PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))

func _planet_name_from_mission(mission: Dictionary) -> String:
	return str(_planet_from_mission(mission).get("name", "Earth"))

func _planet_completed(planet_id: String) -> bool:
	var missions: Array = MissionCatalogScript.get_missions_for_planet(planet_id)
	for mission in missions:
		if mission is Dictionary and ProfileScript.is_completed(str((mission as Dictionary).get("id", ""))):
			return true
	return false

func _result_record() -> Dictionary:
	var rec = _result_context.get("record", {})
	if rec is Dictionary:
		return rec as Dictionary
	return {}

func _wrap_text(text: String, width: int) -> String:
	var out := ""
	var line_len := 0
	for word in text.split(" ", false):
		var w: String = str(word)
		if line_len > 0 and line_len + w.length() + 1 > width:
			out += "\n"
			line_len = 0
		elif line_len > 0:
			out += " "
			line_len += 1
		out += w
		line_len += w.length()
	return out

func _sync_from_game_manager() -> void:
	var mission := _selected_mission_safe()
	var id := str(mission.get("id", ""))
	if id != "":
		_mc_selected_mission_id = id
		_mc_planet_id = str(mission.get("planet_id", _mc_planet_id if _mc_planet_id != "" else "earth"))
	if _mc_planet_id == "":
		_mc_planet_id = "earth"

func _make_label(text: String, font_size: int = 13, color: Color = TEXT_MAIN) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _make_button(node_name: String, text: String, min_width: float = 0.0, min_height: float = 44.0) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(min_width, min_height)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.add_theme_font_size_override("font_size", 13)
	return button

# ---------------------------------------------------------------- keyboard shortcuts

func _unhandled_input(event: InputEvent) -> void:
	if not is_node_ready() or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code: int = int(key.keycode)
	if code == 0:
		code = int(key.physical_keycode)
	if code == KEY_ESCAPE:
		var controls_open := ($ControlsPanel as Control).visible if has_node("ControlsPanel") else false
		if _mission_control != null and _mission_control.visible and not controls_open:
			_close_mission_control_to_title()
			get_viewport().set_input_as_handled()
		return
	if _mission_control != null and _mission_control.visible:
		return
	if _builder != null and is_instance_valid(_builder) and _builder.visible:
		return
	var controls_visible := ($ControlsPanel as Control).visible if has_node("ControlsPanel") else false
	if not $TitleScreen.visible or controls_visible:
		return
	if code == KEY_M:
		_open_mission_control()
		get_viewport().set_input_as_handled()
	elif code == KEY_B:
		_open_builder("title")
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- options & style

func _add_options() -> void:
	InterfaceStyle.apply(self)
	var opaque := theme.get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	opaque.bg_color.a = 1.0
	$ControlsPanel/Panel.add_theme_stylebox_override("panel", opaque)
	var title_box: VBoxContainer = $TitleScreen/Panel/VBox
	var blocked_title := _make_label("", 12, Color(1.0, 0.42, 0.36))
	blocked_title.name = "LblLaunchBlocked"
	blocked_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blocked_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blocked_title.visible = false
	title_box.add_child(blocked_title)
	title_box.move_child(blocked_title, btn_launch.get_index())
	_lbl_launch_blocked = blocked_title
	var cinema := CheckBox.new()
	cinema.name = "CheckCinematic"
	cinema.focus_mode = Control.FOCUS_NONE
	cinema.text = "Start with cinematic camera"
	cinema.toggled.connect(func(value: bool) -> void:
		if is_instance_valid(game_manager) and game_manager.camera_controller:
			var cam: CameraController = game_manager.camera_controller
			cam.current_mode = CameraController.CameraMode.CINEMATIC if value else CameraController.CameraMode.CHASE
			if game_manager.hud_controller:
				game_manager.hud_controller.camera_mode_text = cam.get_mode_name())
	title_box.add_child(cinema)
	var options: VBoxContainer = $PauseMenu/Panel/VBox
	var quality := OptionButton.new()
	quality.name = "OptQuality"
	quality.focus_mode = Control.FOCUS_NONE
	quality.add_item("Graphics: Low (fast)")
	quality.add_item("Graphics: Balanced")
	var default_index := default_quality_index(TouchControlsScript.is_phone_device())
	quality.select(default_index)
	quality.item_selected.connect(_set_quality)
	options.add_child(quality)
	_set_quality(default_index)
	var mute := CheckBox.new()
	mute.name = "CheckMute"
	mute.focus_mode = Control.FOCUS_NONE
	mute.text = "Mute audio"
	mute.toggled.connect(func(value: bool) -> void:
		if AudioManager.instance:
			AudioManager.instance.set_mute(value))
	options.add_child(mute)

func _set_quality(index: int) -> void:
	if not is_instance_valid(game_manager):
		return
	var balanced := index >= 1
	# Shadows and MSAA are the largest GPU costs on laptop and web GPUs. Both
	# presets keep them off: Balanced uses a higher render scale, clouds and the
	# full sky/sea shaders; Low uses 0.70 scale and the cheap sky/sea.
	if game_manager.directional_sun:
		game_manager.directional_sun.shadow_enabled = false
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_DISABLED
		# 3D is drawn at 0.70/0.75 of the window and stretched to fill; UI text
		# stays at native resolution because CanvasItems ignore scaling_3d_scale.
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = RENDER_SCALE_BALANCED if balanced else RENDER_SCALE_LOW
	var low_detail := 0.0 if balanced else 1.0
	if game_manager.environment_world and game_manager.environment_world.environment and game_manager.environment_world.environment.sky:
		var sky_mat = game_manager.environment_world.environment.sky.sky_material
		if sky_mat is ShaderMaterial:
			(sky_mat as ShaderMaterial).set_shader_parameter("low_detail", low_detail)
	if game_manager.world_node:
		var ocean_node = game_manager.world_node.get_node_or_null("LaunchSite/Terrain/Ocean") as MeshInstance3D
		if ocean_node:
			var ocean_mat = ocean_node.get_surface_override_material(0)
			if ocean_mat == null:
				ocean_mat = ocean_node.material_override
			if ocean_mat is ShaderMaterial:
				(ocean_mat as ShaderMaterial).set_shader_parameter("low_detail", low_detail)
		var scenery: Node3D = game_manager.world_node.get_node_or_null("Scenery")
		if scenery:
			for cloud in scenery.get_children():
				cloud.visible = balanced
