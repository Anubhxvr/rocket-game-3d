class_name MenuController
extends Control

static func _b(v) -> bool:
	return true if v else false

## Title, Mission Control (planet map + missions), Rocket Builder entry,
## pause/settings, controls and results screens. Keeps every legacy node path.

const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const ComboTableScript = preload("res://scripts/combo_table.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const RocketBuilderScene = preload("res://scenes/rocket_builder.tscn")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")

const ACCENT_CYAN := Color(0.45, 0.88, 1.0)
const ACCENT_GOLD := Color(1.0, 0.85, 0.36)
const TEXT_MAIN := Color(0.92, 0.96, 1.0)
const TEXT_DIM := Color(0.68, 0.82, 0.92)
const DANGER := Color(1.0, 0.42, 0.36)
const BLOCKED_BEAT_SECONDS := 0.35
const BLOCKED_BLINK_HZ := 2.0

@export var game_manager: Node

# Title Screen
@onready var btn_launch: Button = $TitleScreen/Panel/VBox/BtnLaunch
@onready var btn_controls_title: Button = $TitleScreen/Panel/VBox/SecondaryRow/BtnControls
@onready var btn_mission_control_title: Button = $TitleScreen/Panel/VBox/SecondaryRow/BtnMissionControl
@onready var btn_rocket_builder_title: Button = $TitleScreen/Panel/VBox/SecondaryRow/BtnRocketBuilder
@onready var lbl_title_summary: Label = $TitleScreen/Panel/VBox/LblMissionInfo
@onready var lbl_title_rocket: Label = $TitleScreen/Panel/VBox/LblRocketInfo
@onready var lbl_title_progress: Label = $TitleScreen/Panel/VBox/LblProgress
@onready var lbl_active_mission: Label = $TitleScreen/Panel/VBox/LblActiveMission
@onready var lbl_active_planet: Label = $TitleScreen/Panel/VBox/LblActivePlanet

# Pause Menu
@onready var btn_resume: Button = $PauseMenu/Panel/VBox/BtnResume
@onready var btn_restart_pause: Button = $PauseMenu/Panel/VBox/BtnRestart
@onready var btn_settings: Button = $PauseMenu/Panel/VBox/BtnSettings
@onready var btn_controls_pause: Button = $PauseMenu/Panel/VBox/BtnControls
@onready var btn_pause_to_title: Button = $PauseMenu/Panel/VBox/BtnMissionControlPause
@onready var lbl_fps: Label = get_node_or_null("PauseMenu/Panel/VBox/LblFPS")
@onready var settings_panel: Control = $PauseMenu/SettingsPanel
@onready var btn_quality_low: Button = $PauseMenu/SettingsPanel/Panel/VBox/BtnQualityLow
@onready var btn_quality_balanced: Button = $PauseMenu/SettingsPanel/Panel/VBox/BtnQualityBalanced
@onready var btn_quality_high: Button = $PauseMenu/SettingsPanel/Panel/VBox/BtnQualityHigh
@onready var slider_master: HSlider = $PauseMenu/SettingsPanel/Panel/VBox/RowMaster/SliderMaster
@onready var slider_music: HSlider = $PauseMenu/SettingsPanel/Panel/VBox/RowMusic/SliderMusic
@onready var slider_sfx: HSlider = $PauseMenu/SettingsPanel/Panel/VBox/RowSfx/SliderSfx
@onready var check_mute: CheckBox = $PauseMenu/SettingsPanel/Panel/VBox/CheckMute
@onready var btn_hud_simple: Button = $PauseMenu/SettingsPanel/Panel/VBox/HudRow/BtnHudSimple
@onready var btn_hud_pro: Button = $PauseMenu/SettingsPanel/Panel/VBox/HudRow/BtnHudPro
@onready var btn_replay_hints: Button = $PauseMenu/SettingsPanel/Panel/VBox/BtnReplayHints
@onready var btn_close_settings: Button = $PauseMenu/SettingsPanel/Panel/VBox/BtnCloseSettings

# Controls Panel
@onready var btn_close_controls: Button = $ControlsPanel/Panel/VBox/BtnClose

# Results Screen
@onready var btn_restart_results: Button = $ResultsScreen/Panel/VBox/ResultNav/BtnRestart
@onready var btn_results_mission_control: Button = $ResultsScreen/Panel/VBox/ResultNav/BtnMissionControl
@onready var btn_results_title: Button = $ResultsScreen/Panel/VBox/ResultNav/BtnTitle
@onready var btn_next_step: Button = $ResultsScreen/Panel/VBox/BtnNextStep
@onready var lbl_result_cause: Label = $ResultsScreen/Panel/VBox/LblResultCause
@onready var lbl_result_next: Label = $ResultsScreen/Panel/VBox/LblResultNext

# Mission Control overlay state
var _mission_control: Control = null
var _mc_open: bool = false
var _mc_planet_id: String = "earth"
var _mc_selected_mission_id: String = MissionCatalogScript.get_default_id()
var _planet_buttons: Dictionary = {}
var _mission_list: VBoxContainer = null
var _lbl_mc_progress: Label = null
var _lbl_active_summary: Label = null
var _lbl_missions_header: Label = null
var _lbl_planet_name: Label = null
var _lbl_planet_subtitle: Label = null
var _lbl_planet_line: Label = null
var _lbl_planet_stats: Label = null
var _lbl_planet_desc: Label = null
var _lbl_planet_facts: Label = null
var _planet_facts_panel: VBoxContainer = null
var _btn_planet_facts: Button = null
var _planet_facts_open: bool = false
var _lbl_rocket_compat: Label = null

# Builder overlay state
var _builder: RocketBuilder = null
var _builder_return_screen: String = "title"

var _result_context: Dictionary = {}
var _next_action: String = "next_mission"
var _controls_paused_game: bool = false

# Launch-block message + short blink beat.
var _lbl_launch_blocked: Label = null
var _lbl_launch_blocked_mc: Label = null
var _launch_block_message: String = ""
var _blocked_beat_active: bool = false
var _blocked_beat_elapsed: float = 0.0

# Pause-menu FPS counter and render-stats label (updated only on change).
var _last_fps: int = -1
var fps_label_updates: int = 0
var _lbl_render_stats: Label = null
var _last_render_stats: String = ""
var render_stats_updates: int = 0

func _ready() -> void:
	SettingsStore.load_settings()
	_lbl_render_stats = get_node_or_null("PauseMenu/Panel/VBox/LblRenderStats") as Label
	_setup_style_and_panels()
	_connect_signals()
	_build_mission_control()
	_ensure_builder()
	_connect_game_signals()
	_sync_from_game_manager()
	_apply_startup_settings()
	_refresh_all()
	# Headless checks keep the deterministic Earth default; web/desktop reload
	# the saved mission and rocket from the pilot profile.
	if DisplayServer.get_name() != "headless":
		restore_saved_selection_ui()

func _apply_startup_settings() -> void:
	SettingsStore.apply_audio()
	if is_instance_valid(game_manager) and "camera_controller" in game_manager and game_manager.camera_controller:
		game_manager.camera_controller.shake_enabled = _b(SettingsStore.get_value("camera_shake", true))
	if is_instance_valid(game_manager):
		var main_node := game_manager.get_parent()
		if main_node != null:
			QualityTier.apply(SettingsStore.quality_tier(), main_node, self)
	var hud := _hud_node()
	if hud != null and hud.has_method("set_hud_mode"):
		hud.set_hud_mode(SettingsStore.hud_mode())

func _hud_node() -> Node:
	if is_instance_valid(game_manager) and "hud_controller" in game_manager:
		return game_manager.hud_controller
	return null

# ---------------------------------------------------------------- public API

func restore_saved_selection_ui() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("restore_saved_selection"):
		game_manager.restore_saved_selection()
	_sync_from_game_manager()
	_refresh_all()

func set_result_context(context: Dictionary) -> void:
	_result_context = context.duplicate(true)

func save_settings() -> void:
	SettingsStore.save_settings()

## Round 4 UI events go through the audio layer (never an AudioStreamPlayer here).
func _play_ui(event_name: String) -> void:
	if AudioManager.instance != null:
		AudioManager.instance.play_event(event_name)

func _on_ui_button_pressed(btn: Button) -> void:
	if btn == null:
		return
	match str(btn.name):
		"BtnCloseSettings", "BtnCloseControls", "BtnClose", "BtnCloseTop", "BtnControls", "BtnControlsPause", "BtnTitle", "BtnMissionControlPause", "BtnResultsMissionControl":
			_play_ui("ui.back")
		"BtnHudSimple", "BtnHudPro", "BtnQualityLow", "BtnQualityBalanced", "BtnQualityHigh", "BtnReplayHints":
			_play_ui("ui.toggle")
		_:
			_play_ui("ui.tap")

func show_launch_blocked(reason: String) -> void:
	_launch_block_message = reason
	_update_launch_blocked_labels()
	_start_blocked_beat()
	_play_ui("ui.deny")

func clear_launch_blocked() -> void:
	_launch_block_message = ""
	_stop_blocked_beat()
	_update_launch_blocked_labels()

func is_blocked_beat_active() -> bool:
	return _blocked_beat_active

func _start_blocked_beat() -> void:
	_blocked_beat_active = true
	_blocked_beat_elapsed = 0.0
	_refresh_launch_button_visual()
	_update_blocked_beat(0.0)

func _stop_blocked_beat() -> void:
	_blocked_beat_active = false
	_blocked_beat_elapsed = 0.0
	for lbl in [_lbl_launch_blocked, _lbl_launch_blocked_mc]:
		if lbl != null:
			lbl.modulate.a = 1.0
	for btn in [btn_launch, _mc_launch_button()]:
		if btn != null:
			btn.modulate = Color.WHITE
	if is_node_ready():
		_refresh_launch_button_visual()

func _update_blocked_beat(delta: float) -> void:
	if not _blocked_beat_active:
		return
	if delta > 0.0:
		_blocked_beat_elapsed += delta
	if _blocked_beat_elapsed >= BLOCKED_BEAT_SECONDS:
		_blocked_beat_active = false
		for lbl in [_lbl_launch_blocked, _lbl_launch_blocked_mc]:
			if lbl != null:
				lbl.modulate.a = 1.0
		for btn in [btn_launch, _mc_launch_button()]:
			if btn != null:
				btn.modulate = Color.WHITE
		return
	# 2 Hz blink (4 half-cycles per second) for 0.35 s, then steady.
	var half_cycle := int(floor(_blocked_beat_elapsed * BLOCKED_BLINK_HZ * 2.0))
	var alpha := 0.45 if half_cycle % 2 == 0 else 1.0
	for lbl in [_lbl_launch_blocked, _lbl_launch_blocked_mc]:
		if lbl != null:
			lbl.modulate.a = alpha
	var pulse := Color(1.0, 0.78, 0.74, 0.72 + 0.28 * (alpha))
	for btn in [btn_launch, _mc_launch_button()]:
		if btn != null:
			btn.modulate = pulse

func _update_launch_blocked_labels() -> void:
	if not is_node_ready():
		return
	var visible_now := _launch_block_message != ""
	for lbl in [_lbl_launch_blocked, _lbl_launch_blocked_mc]:
		if lbl != null:
			lbl.text = _launch_block_message
			lbl.visible = visible_now
			if not visible_now:
				lbl.modulate.a = 1.0

func show_title(visible_state: bool) -> void:
	if not is_node_ready():
		$TitleScreen.visible = visible_state
		var hud_pre := get_node_or_null("../HUD")
		if hud_pre:
			hud_pre.visible = not visible_state
		return
	_controls_paused_game = false
	if has_node("ControlsPanel"):
		($ControlsPanel as Control).visible = false
	if visible_state:
		_stop_blocked_beat()
		clear_launch_blocked()
		_mc_open = false
		if _mission_control != null:
			_mission_control.visible = false
		if _builder != null and is_instance_valid(_builder):
			_builder.visible = false
		$ResultsScreen.visible = false
		$PauseMenu.visible = false
		if settings_panel != null:
			settings_panel.visible = false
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
	if not is_node_ready():
		return
	$PauseMenu.visible = visible_state
	if visible_state:
		_last_fps = -1
		_last_render_stats = ""
		_update_fps_label(int(round(Engine.get_frames_per_second())))
		_update_render_stats()
		_refresh_settings_ui()
		if settings_panel != null:
			settings_panel.visible = false
	else:
		if settings_panel != null:
			settings_panel.visible = false
		SettingsStore.save_settings()

func _process(delta: float) -> void:
	if _blocked_beat_active:
		_update_blocked_beat(delta)
	if not is_node_ready():
		return
	if $PauseMenu.visible:
		_update_fps_label(int(round(Engine.get_frames_per_second())))
		_update_render_stats()

## Native default: index of High in [Low, Balanced, High]; web default: index of Low.
static func default_quality_index(is_phone: bool) -> int:
	return QualityTier.option_index_for_tier(QualityTier.resolve_default_tier(is_phone))

## Tiers shown as rows for a platform. Web lists Low/Balanced; native lists all three.
static func quality_tiers_for_platform(is_web: bool) -> Array:
	if is_web:
		return [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED]
	var out: Array = []
	for t in QualityTier.platform_tiers():
		out.append(int(t))
	return out

func _quality_row_for_tier(tier: int) -> Button:
	match int(tier):
		QualityTier.Tier.LOW:
			return btn_quality_low
		QualityTier.Tier.BALANCED:
			return btn_quality_balanced
		_:
			return btn_quality_high

func _refresh_quality_ui() -> void:
	if not is_node_ready():
		return
	var rows_web := QualityTier.is_web()
	var allowed: Array = quality_tiers_for_platform(rows_web)
	for tier in [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH]:
		var btn := _quality_row_for_tier(int(tier))
		if btn == null:
			continue
		var shown: bool = allowed.has(int(tier))
		btn.visible = shown
		if not shown:
			continue
		var selected: bool = int(QualityTier.current_tier) == int(tier)
		var label := QualityTier.tier_label(int(tier))
		var desc := "full look, all effects"
		if int(tier) == int(QualityTier.Tier.LOW):
			desc = "fastest, lighter sky and sea"
		elif int(tier) == int(QualityTier.Tier.BALANCED):
			desc = "sharper ground and clouds"
		btn.text = "%s  %s — %s" % ["●" if selected else "○", label, desc]
		btn.set_meta("active", selected)
		btn.set_meta("tier", int(tier))
		if selected:
			_apply_selected_row_style(btn)
		else:
			_style_muted_button(btn)

func _on_quality_row_pressed(tier: int) -> void:
	if not quality_tiers_for_platform(QualityTier.is_web()).has(int(tier)):
		return
	_play_ui("ui.toggle")
	_set_tier(int(tier))

func _refresh_hud_mode_ui() -> void:
	if not is_node_ready():
		return
	var mode := SettingsStore.hud_mode()
	var simple_on := mode != "pro"
	btn_hud_simple.text = "%s  Simple" % ("●" if simple_on else "○")
	btn_hud_pro.text = "%s  Pro" % ("●" if not simple_on else "○")
	btn_hud_simple.set_meta("active", simple_on)
	btn_hud_pro.set_meta("active", not simple_on)
	if simple_on:
		_apply_selected_row_style(btn_hud_simple)
		_style_muted_button(btn_hud_pro)
	else:
		_style_muted_button(btn_hud_simple)
		_apply_selected_row_style(btn_hud_pro)

func _refresh_settings_ui() -> void:
	if not is_node_ready():
		return
	slider_master.set_value_no_signal(float(SettingsStore.get_value("master", 80.0)))
	slider_music.set_value_no_signal(float(SettingsStore.get_value("music", 70.0)))
	slider_sfx.set_value_no_signal(float(SettingsStore.get_value("sfx", 80.0)))
	check_mute.set_pressed_no_signal(_b(SettingsStore.get_value("mute", false)))
	if btn_replay_hints != null:
		btn_replay_hints.text = "REPLAY FIRST-FLIGHT HINTS"
		btn_replay_hints.set_meta("hints_reset", false)
	_refresh_quality_ui()
	_refresh_hud_mode_ui()
	_refresh_result_primary_styles()

func _on_master_changed(value: float) -> void:
	SettingsStore.set_value("master", clampf(value, 0.0, 100.0))
	SettingsStore.apply_audio()
	_play_ui("ui.toggle")

func _on_music_changed(value: float) -> void:
	SettingsStore.set_value("music", clampf(value, 0.0, 100.0))
	SettingsStore.apply_audio()
	_play_ui("ui.toggle")

func _on_sfx_changed(value: float) -> void:
	SettingsStore.set_value("sfx", clampf(value, 0.0, 100.0))
	SettingsStore.apply_audio()
	_play_ui("ui.toggle")

func _on_mute_toggled(toggled_on: bool) -> void:
	SettingsStore.set_value("mute", toggled_on)
	SettingsStore.apply_audio()
	_play_ui("ui.toggle")

func _on_shake_toggled(toggled_on: bool) -> void:
	SettingsStore.set_value("camera_shake", toggled_on)
	if is_instance_valid(game_manager) and "camera_controller" in game_manager and game_manager.camera_controller:
		game_manager.camera_controller.shake_enabled = toggled_on

func _on_hud_mode_pressed(mode: String) -> void:
	_play_ui("ui.toggle")
	SettingsStore.set_hud_mode(mode)
	_refresh_hud_mode_ui()
	var hud := _hud_node()
	if hud != null and hud.has_method("set_hud_mode"):
		hud.set_hud_mode(SettingsStore.hud_mode())

func _on_replay_hints_pressed() -> void:
	_play_ui("ui.toggle")
	SettingsStore.clear_hints()
	var hud := _hud_node()
	if hud != null and hud.has_method("replay_hints"):
		hud.replay_hints()
	btn_replay_hints.text = "HINTS WILL REPLAY THIS FLIGHT"
	btn_replay_hints.set_meta("hints_reset", true)

func _on_settings_pressed() -> void:
	_play_ui("ui.tap")
	if settings_panel != null:
		settings_panel.visible = true
	_refresh_settings_ui()

func _on_close_settings_pressed() -> void:
	_play_ui("ui.back")
	if settings_panel != null:
		settings_panel.visible = false
	SettingsStore.save_settings()

func _update_render_stats() -> void:
	if _lbl_render_stats == null:
		return
	var draws := int(round(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	var text := "Graphics: %s (%s) | Draws: %d" % [QualityTier.tier_label(QualityTier.current_tier), QualityTier.renderer_label(), draws]
	if text == _last_render_stats:
		return
	_last_render_stats = text
	render_stats_updates += 1
	_lbl_render_stats.text = text

func _update_fps_label(fps: int) -> void:
	var value := maxi(fps, 0)
	if value == _last_fps:
		return
	_last_fps = value
	fps_label_updates += 1
	if lbl_fps != null:
		lbl_fps.text = "FPS: %d" % value

func show_controls(visible_state: bool) -> void:
	if not has_node("ControlsPanel"):
		return
	var panel := $ControlsPanel as Control
	if visible_state:
		# Opening Help/Controls during an active unpaused flight pauses the mission.
		if is_instance_valid(game_manager) and _b(game_manager.get("is_game_active")) and not _b(game_manager.get("is_paused")) and not _b(game_manager.get("results_active")):
			_controls_paused_game = true
			if game_manager.has_method("toggle_pause"):
				game_manager.toggle_pause()
		panel.visible = true
	else:
		panel.visible = false
		if _controls_paused_game:
			_controls_paused_game = false
			if is_instance_valid(game_manager) and _b(game_manager.get("is_paused")) and not _b(game_manager.get("results_active")) and game_manager.has_method("toggle_pause"):
				game_manager.toggle_pause()

## Esc closes the topmost overlay. Returns true when an overlay consumed Esc.
func handle_escape() -> bool:
	if not is_node_ready():
		return false
	if _builder != null and is_instance_valid(_builder) and _builder.visible:
		_builder.close_builder()
		return true
	if has_node("ControlsPanel") and ($ControlsPanel as Control).visible:
		show_controls(false)
		return true
	if settings_panel != null and settings_panel.visible:
		_on_close_settings_pressed()
		return true
	if _mission_control != null and _mission_control.visible:
		_close_mission_control_to_title()
		return true
	if $ResultsScreen.visible:
		return true
	return false

## True while any menu overlay that must swallow flight shortcuts is open.
func is_modal_overlay_open() -> bool:
	if not is_node_ready():
		return false
	if _builder != null and is_instance_valid(_builder) and _builder.visible:
		return true
	if _mission_control != null and _mission_control.visible:
		return true
	if $ResultsScreen.visible:
		return true
	if has_node("ControlsPanel") and ($ControlsPanel as Control).visible:
		return true
	if $PauseMenu.visible:
		return true
	return false

func show_results(full_success: bool, elapsed: float, booster_fuel: float, ship_fuel: float, b_success: bool, s_success: bool) -> void:
	$ResultsScreen.visible = true
	$PauseMenu.visible = false
	if has_node("ControlsPanel"):
		($ControlsPanel as Control).visible = false
	var title_lbl: Label = $ResultsScreen/Panel/VBox/LblResultTitle
	var mission_lbl: Label = $ResultsScreen/Panel/VBox/LblResultMission
	var xp_lbl: Label = $ResultsScreen/Panel/VBox/LblResultXP
	var details_lbl: Label = $ResultsScreen/Panel/VBox/LblResultDetails
	title_lbl.text = "FULL MISSION SUCCESS!" if full_success else "MISSION FAILED"
	title_lbl.add_theme_color_override("font_color", Color(0.25, 1.0, 0.45) if full_success else Color(1.0, 0.42, 0.36))
	title_lbl.set_meta("success", full_success)

	var mission := _selected_mission_safe()
	var mission_name := str(_result_context.get("mission_name", mission.get("name", "Coastal Flight / 01")))
	if mission_name == "":
		mission_name = "Coastal Flight / 01"
	var planet_name := str(_result_context.get("planet_name", ""))
	if planet_name == "":
		planet_name = _planet_name_from_mission(mission)
	mission_lbl.text = "%s  ·  %s" % [mission_name, planet_name]

	var xp_gained := int(_result_context.get("xp_gained", 0))
	var xp_total := int(_result_context.get("xp_after", ProfileScript.get_total_xp()))
	var rank := str(_result_context.get("rank", ProfileScript.get_rank()))
	var record := _result_record()
	var stamp_txt := ""
	if _b(record.get("completed", false)):
		stamp_txt = "  ·  STAMP EARNED" if xp_gained > 0 else "  ·  STAMPED"
	var sign_txt := "+" if xp_gained >= 0 else ""
	xp_lbl.text = "XP %s%d  ·  Total %d XP  ·  %s%s" % [sign_txt, xp_gained, xp_total, rank, stamp_txt]

	# Legacy detailed lines (kept for checks and players who want the numbers).
	var text := ""
	if _b(_result_context.get("stack_failure", false)):
		var st := str(_result_context.get("failure_stage", "Stack"))
		if st == "":
			st = "Stack"
		var cause := str(_result_context.get("failure_cause", "LAUNCH_FAILED"))
		if cause == "":
			cause = "LAUNCH_FAILED"
		var fuel := float(_result_context.get("failure_fuel", booster_fuel))
		text = "Mission Duration: %.1f seconds\n\n%s -> %s\nRemaining Propellant: %.0f kg" % [elapsed, st, cause, fuel]
	elif str(_result_context.get("flight_profile", "")) == "orbit":
		# Round 5 outcome card names both vehicles: state + platform/cause.
		var b_state := str(_result_context.get("booster_state", ""))
		var s_state := str(_result_context.get("ship_state", ""))
		var booster_stat := "SAFE_TOUCHDOWN on Platform A" if b_success else ("RECOVERY FAILED (%s)" % b_state if b_state != "" else "RECOVERY FAILED")
		var ship_stat := ""
		if s_success and (s_state == "STABLE_ORBIT" or s_state == ""):
			var oa := float(_result_context.get("orbit_apoapsis_km", -1.0))
			var op := float(_result_context.get("orbit_periapsis_km", -1.0))
			if oa >= 0.0 and op >= 0.0:
				ship_stat = "STABLE ORBIT (Apo %.1f km, Peri %.1f km)" % [oa, op]
			else:
				ship_stat = "STABLE ORBIT"
		elif s_success:
			ship_stat = "SAFE_TOUCHDOWN on Platform B"
		else:
			ship_stat = "FAILED (%s)" % (s_state if s_state != "" else "ORBIT_FAILED")
		var hold_s := float(_result_context.get("hold_time_s", 0.0))
		text = "Mission Duration: %.1f seconds  ·  Outcome hold %.1f s\n\nBooster -> %s\nRemaining Propellant: %.0f kg\n\nStarship -> %s\nRemaining Propellant: %.0f kg" % [
			elapsed, hold_s, booster_stat, booster_fuel, ship_stat, ship_fuel
		]
	else:
		var booster_stat: String = "RECOVERED ON PLATFORM A" if b_success else "RECOVERY FAILED"
		var ship_stat: String = "RECOVERED ON PLATFORM B" if s_success else "RECOVERY FAILED"
		text = "Mission Duration: %.1f seconds\n\nBooster -> %s\nRemaining Propellant: %.0f kg\n\nStarship -> %s\nRemaining Propellant: %.0f kg" % [
			elapsed, booster_stat, booster_fuel, ship_stat, ship_fuel
		]
	var bodies: Array = []
	if is_instance_valid(game_manager):
		bodies = [game_manager.current_booster, game_manager.current_ship]
	for body in bodies:
		if is_instance_valid(body) and str(body.recovery_result) != "":
			var details: Dictionary = body.recovery_details
			text += "\n%s: %s | error %.2f m | Vv %.2f m/s | Vh %.2f m/s" % [body.vehicle_name, body.recovery_result, details.get("dist_from_center", 0.0), details.get("vert_speed", 0.0), details.get("horiz_speed", 0.0)]
	if _b(record.get("completed", false)):
		var bb := float(record.get("best_booster_error", -1.0))
		var bs := float(record.get("best_ship_error", -1.0))
		if bb >= 0.0 or bs >= 0.0:
			text += "\n\nBest landing error  ·  Booster %.2f m  ·  Ship %.2f m" % [maxf(bb, 0.0), maxf(bs, 0.0)]
	details_lbl.text = text

	if lbl_result_cause != null:
		lbl_result_cause.text = _result_cause_line(full_success, elapsed, b_success, s_success)
	var step := _compute_next_step(full_success)
	_next_action = str(step.get("id", "retry"))
	if lbl_result_next != null:
		lbl_result_next.text = str(step.get("text", "Next step: retry this mission."))
	if btn_next_step != null:
		btn_next_step.text = str(step.get("button", "FLY AGAIN"))
		btn_next_step.set_meta("next_action", _next_action)
		btn_next_step.set_meta("primary", true)
	_refresh_result_primary_styles()

func _result_cause_line(full_success: bool, elapsed: float, b_success: bool, s_success: bool) -> String:
	if str(_result_context.get("flight_profile", "")) == "orbit":
		if full_success:
			if str(_result_context.get("ship_state", "STABLE_ORBIT")) == "STABLE_ORBIT":
				return "Booster SAFE_TOUCHDOWN on Platform A; Starship in a stable 100 km orbit."
			return "Booster SAFE_TOUCHDOWN on Platform A; Starship SAFE_TOUCHDOWN on Platform B."
		var o_reason := str(_result_context.get("failure_reason", "")).strip_edges()
		if o_reason != "":
			return "What happened: %s." % o_reason.trim_suffix(".")
		return "Orbital mission failed. See the vehicle states above."
	var b_err := _result_number("booster_error", "dist_from_center", 0, -1.0)
	var s_err := _result_number("ship_error", "dist_from_center", 1, -1.0)
	var b_vv := _result_number("booster_vert_speed", "vert_speed", 0, 0.0)
	var s_vv := _result_number("ship_vert_speed", "vert_speed", 1, 0.0)
	if full_success:
		if b_err >= 0.0 and s_err >= 0.0:
			return "Both stages landed safely. Booster error %.2f m, ship error %.2f m." % [b_err, s_err]
		return "Both stages landed safely on their platforms."
	var reason := str(_result_context.get("failure_reason", "")).strip_edges()
	if reason != "":
		var extra := ""
		if b_err >= 0.0 or s_err >= 0.0:
			extra = " Booster error %.1f m, ship error %.1f m." % [maxf(b_err, 0.0), maxf(s_err, 0.0)]
		return "What happened: %s.%s" % [reason.trim_suffix("."), extra]
	var ctx_cause := str(_result_context.get("failure_cause", ""))
	var ctx_stage := str(_result_context.get("failure_stage", ""))
	if ctx_cause != "":
		var ctx_fuel := float(_result_context.get("failure_fuel", 0.0))
		var ctx_elapsed := float(_result_context.get("elapsed", elapsed))
		return "What happened: %s %s after %.1f s (fuel %.0f kg remaining)." % [ctx_stage if ctx_stage != "" else "Stack", ctx_cause, ctx_elapsed, ctx_fuel]
	if _b(_result_context.get("stack_failure", false)):
		return "What happened: Stack launch failed after %.1f s." % elapsed
	if not b_success and not s_success:
		return "Both stages failed recovery after %.1f s." % elapsed
	if not b_success:
		return "Booster failed recovery: error %.1f m, impact %.1f m/s." % [maxf(b_err, 0.0), b_vv]
	return "Starship failed recovery: error %.1f m, impact %.1f m/s." % [maxf(s_err, 0.0), s_vv]

func _result_number(ctx_key: String, detail_key: String, body_index: int, fallback: float) -> float:
	if _result_context.has(ctx_key):
		return float(_result_context.get(ctx_key, fallback))
	if is_instance_valid(game_manager):
		var body = game_manager.current_booster if body_index == 0 else game_manager.current_ship
		if is_instance_valid(body):
			var d: Dictionary = body.recovery_details
			if d.has(detail_key):
				return float(d.get(detail_key, fallback))
	return fallback

func _compute_next_step(full_success: bool) -> Dictionary:
	if full_success:
		return {"id": "next_mission", "text": "Next step: try another mission or a new world.", "button": "NEXT MISSION"}
	var reason := str(_result_context.get("failure_reason", "")).to_lower()
	var cause_extra := ""
	if is_instance_valid(game_manager):
		for body in [game_manager.current_booster, game_manager.current_ship]:
			if is_instance_valid(body):
				cause_extra += " " + str(body.recovery_result).to_lower()
	cause_extra += " " + str(_result_context.get("failure_cause", "")).to_lower() + " " + str(_result_context.get("failure_stage", "")).to_lower()
	var all_text := reason + " " + cause_extra
	if all_text.contains("twr") or all_text.contains("lift off") or all_text.contains("lift-off") or all_text.contains("thrust") or all_text.contains("stronger") or all_text.contains("ignition_failed") or all_text.contains("launch_failed") or all_text.contains("ignition failed") or all_text.contains("launch failed"):
		return {"id": "stronger_rocket", "text": "Next step: pick a stronger rocket in the Rocket Builder.", "button": "BUILD ROCKET"}
	return {"id": "retry", "text": "Next step: retry this mission. Check throttle and landing speed.", "button": "FLY AGAIN"}

func _on_next_step_pressed() -> void:
	match _next_action:
		"next_mission":
			if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
				game_manager.return_to_menu()
			else:
				$ResultsScreen.visible = false
				show_title(true)
			_open_mission_control()
		"stronger_rocket":
			$ResultsScreen.visible = false
			if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
				game_manager.return_to_menu()
			_open_builder("title")
		_:
			if is_instance_valid(game_manager) and _b(game_manager.get("results_active")):
				_on_restart_pressed()
			else:
				$ResultsScreen.visible = false
				show_title(true)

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
	if btn_settings:
		btn_settings.pressed.connect(_on_settings_pressed)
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
	if btn_next_step:
		btn_next_step.pressed.connect(_on_next_step_pressed)
	if btn_close_settings:
		btn_close_settings.pressed.connect(_on_close_settings_pressed)
	if btn_quality_low:
		btn_quality_low.pressed.connect(_on_quality_row_pressed.bind(QualityTier.Tier.LOW))
	if btn_quality_balanced:
		btn_quality_balanced.pressed.connect(_on_quality_row_pressed.bind(QualityTier.Tier.BALANCED))
	if btn_quality_high:
		btn_quality_high.pressed.connect(_on_quality_row_pressed.bind(QualityTier.Tier.HIGH))
	if btn_hud_simple:
		btn_hud_simple.pressed.connect(_on_hud_mode_pressed.bind("simple"))
	if btn_hud_pro:
		btn_hud_pro.pressed.connect(_on_hud_mode_pressed.bind("pro"))
	if btn_replay_hints:
		btn_replay_hints.pressed.connect(_on_replay_hints_pressed)

	if slider_master:
		slider_master.value_changed.connect(_on_master_changed)
	if slider_music:
		slider_music.value_changed.connect(_on_music_changed)
	if slider_sfx:
		slider_sfx.value_changed.connect(_on_sfx_changed)
	if check_mute:
		check_mute.toggled.connect(_on_mute_toggled)
	# Round 4: every static menu button plays a UI event through the audio layer.
	for b in [btn_launch, btn_controls_title, btn_mission_control_title, btn_rocket_builder_title, btn_resume, btn_restart_pause, btn_settings, btn_controls_pause, btn_pause_to_title, btn_close_controls, btn_restart_results, btn_results_mission_control, btn_results_title, btn_next_step, btn_close_settings, btn_hud_simple, btn_hud_pro, btn_replay_hints, btn_quality_low, btn_quality_balanced, btn_quality_high]:
		if b != null:
			(b as Button).pressed.connect(_on_ui_button_pressed.bind(b))
	var check_shake := get_node_or_null("PauseMenu/SettingsPanel/Panel/VBox/CheckShake") as CheckBox
	if check_shake:
		check_shake.set_pressed_no_signal(_b(SettingsStore.get_value("camera_shake", true)))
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
	if result == null or _b(result):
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
	# Esc/close returns to the screen that opened the builder.
	if _builder_return_screen == "mission_control" and _mission_control != null:
		_mc_open = true
		_mission_control.visible = true
		$TitleScreen.visible = false
		var hud := get_node_or_null("../HUD")
		if hud:
			hud.visible = false
		_refresh_mission_control()
	else:
		show_title(true)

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

	# --- Header: one clear active line + progress + back
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)
	var title := _make_label("MISSION CONTROL", 22, ACCENT_GOLD)
	title.name = "LblTitle"
	header.add_child(title)
	_lbl_active_summary = _make_label("", 15, ACCENT_CYAN)
	_lbl_active_summary.name = "LblActiveSummary"
	_lbl_active_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_active_summary.clip_text = true
	_lbl_active_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_lbl_active_summary)
	_lbl_mc_progress = _make_label("", 13, TEXT_DIM)
	_lbl_mc_progress.name = "LblProgress"
	_lbl_mc_progress.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_lbl_mc_progress)
	var btn_back := _make_button("BtnMissionControlBack", "BACK TO TITLE", 170.0, 44.0)
	_style_muted_button(btn_back)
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
	map_vbox.add_child(_make_label("SOLAR SYSTEM MAP  ·  tap a world", 12, ACCENT_CYAN))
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
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	var detail_vbox := VBoxContainer.new()
	detail_vbox.name = "PlanetDetailVBox"
	detail_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_vbox.add_theme_constant_override("separation", 5)
	detail_panel.add_child(detail_vbox)
	_lbl_planet_name = _make_label("", 24, ACCENT_GOLD)
	_lbl_planet_name.name = "LblPlanetName"
	detail_vbox.add_child(_lbl_planet_name)
	_lbl_planet_line = _make_label("", 15, TEXT_MAIN)
	_lbl_planet_line.name = "LblPlanetLine"
	_lbl_planet_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_line.custom_minimum_size = Vector2(386.0, 0.0)
	detail_vbox.add_child(_lbl_planet_line)
	_btn_planet_facts = _make_button("BtnPlanetFacts", "PLANET FACTS ▾", 0.0, 40.0)
	_style_muted_button(_btn_planet_facts)
	_btn_planet_facts.add_theme_font_size_override("font_size", 13)
	_btn_planet_facts.pressed.connect(_toggle_planet_facts)
	detail_vbox.add_child(_btn_planet_facts)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.name = "PlanetDetailScroll"
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_vbox.add_child(detail_scroll)
	_planet_facts_panel = VBoxContainer.new()
	_planet_facts_panel.name = "PlanetFactsPanel"
	_planet_facts_panel.visible = false
	_planet_facts_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planet_facts_panel.add_theme_constant_override("separation", 4)
	detail_scroll.add_child(_planet_facts_panel)
	_lbl_planet_subtitle = _make_label("", 13, ACCENT_CYAN)
	_lbl_planet_subtitle.name = "LblPlanetSubtitle"
	_lbl_planet_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_subtitle.custom_minimum_size = Vector2(386.0, 0.0)
	_planet_facts_panel.add_child(_lbl_planet_subtitle)
	_lbl_planet_stats = _make_label("", 13, TEXT_MAIN)
	_lbl_planet_stats.name = "LblPlanetStats"
	_lbl_planet_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_stats.custom_minimum_size = Vector2(386.0, 0.0)
	_planet_facts_panel.add_child(_lbl_planet_stats)
	_lbl_planet_desc = _make_label("", 13, TEXT_DIM)
	_lbl_planet_desc.name = "LblPlanetDescription"
	_lbl_planet_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_desc.custom_minimum_size = Vector2(386.0, 0.0)
	_planet_facts_panel.add_child(_lbl_planet_desc)
	_lbl_planet_facts = _make_label("", 13, Color(0.82, 0.92, 1.0))
	_lbl_planet_facts.name = "LblPlanetFacts"
	_lbl_planet_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_facts.custom_minimum_size = Vector2(386.0, 0.0)
	_planet_facts_panel.add_child(_lbl_planet_facts)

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
	_lbl_missions_header = _make_label("MISSIONS", 14, ACCENT_CYAN)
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
	_lbl_rocket_compat = _make_label("", 14, TEXT_MAIN)
	_lbl_rocket_compat.name = "LblRocketCompat"
	_lbl_rocket_compat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_rocket_compat.custom_minimum_size = Vector2(0.0, 46.0)
	compat_vbox.add_child(_lbl_rocket_compat)

	_lbl_launch_blocked_mc = _make_label("", 14, DANGER)
	_lbl_launch_blocked_mc.name = "LblLaunchBlockedMC"
	_lbl_launch_blocked_mc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_launch_blocked_mc.visible = false
	right.add_child(_lbl_launch_blocked_mc)

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 10)
	right.add_child(actions)
	# Build Rocket is a muted secondary button; launch is the only bright one.
	var btn_build := _make_button("BtnBuildRocket", "BUILD ROCKET", 0.0, 52.0)
	btn_build.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_build.pressed.connect(func() -> void: _open_builder("mission_control"))
	_style_muted_button(btn_build)
	actions.add_child(btn_build)
	var btn_launch := _make_button("BtnLaunchSelected", "LAUNCH SELECTED MISSION", 0.0, 52.0)
	btn_launch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_launch.add_theme_font_size_override("font_size", 17)
	_apply_primary_button(btn_launch)
	btn_launch.pressed.connect(_on_launch_pressed)
	actions.add_child(btn_launch)

func _mc_launch_button() -> Button:
	if _mission_control == null:
		return null
	return _mission_control.find_child("BtnLaunchSelected", true, false) as Button

func _toggle_planet_facts() -> void:
	_play_ui("ui.toggle")
	_planet_facts_open = not _planet_facts_open
	if _planet_facts_panel != null:
		_planet_facts_panel.visible = _planet_facts_open
	if _btn_planet_facts != null:
		_btn_planet_facts.text = "PLANET FACTS ▴" if _planet_facts_open else "PLANET FACTS ▾"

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
	_planet_facts_open = false
	if _planet_facts_panel != null:
		_planet_facts_panel.visible = false
	if _btn_planet_facts != null:
		_btn_planet_facts.text = "PLANET FACTS ▾"
	_sync_from_game_manager()
	_mc_open = true
	_mission_control.visible = true
	_refresh_all()

func _close_mission_control_to_title() -> void:
	_play_ui("ui.back")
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
	_play_ui("ui.tap")
	_mc_planet_id = planet_id
	clear_launch_blocked()
	_refresh_all()

func _on_mission_pressed(mission_id: String) -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("select_mission"):
		if not game_manager.select_mission(mission_id):
			return
	_play_ui("ui.tap")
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
	var mission_name := str(mission.get("name", "Coastal Flight / 01"))
	if lbl_active_mission != null:
		lbl_active_mission.text = mission_name.to_upper()
	if lbl_active_planet != null:
		lbl_active_planet.text = planet_name.to_upper()
	if lbl_title_summary != null:
		lbl_title_summary.text = "MISSION: %s  ·  WORLD: %s" % [mission_name, planet_name]
	if lbl_title_rocket != null:
		var gravity := maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
		var twr := design.twr(gravity)
		var rec := float(planet.get("recommended_twr", 1.2))
		lbl_title_rocket.text = "ROCKET: %s  ·  TWR %.2f at %s" % [str(design.design_name), twr, planet_name]
		if twr < StagingManagerScript.LAUNCH_TWR_MIN:
			lbl_title_rocket.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
		elif twr < rec:
			lbl_title_rocket.add_theme_color_override("font_color", Color(1.0, 0.78, 0.4))
		else:
			lbl_title_rocket.add_theme_color_override("font_color", Color(0.78, 0.92, 1.0))
	if lbl_title_progress != null:
		lbl_title_progress.text = "XP %d  ·  %s  ·  %d/%d missions stamped" % [ProfileScript.get_total_xp(), ProfileScript.get_rank(), ProfileScript.get_completed_count(), MissionCatalogScript.get_ids().size()]
	if btn_launch != null:
		# Keep the button clickable so a blocked rocket shows the reason + beat.
		btn_launch.disabled = false
		_refresh_launch_button_visual()

func _refresh_mission_control() -> void:
	if _lbl_mc_progress != null:
		_lbl_mc_progress.text = "XP %d  ·  %s  ·  %d/%d stamped" % [ProfileScript.get_total_xp(), ProfileScript.get_rank(), ProfileScript.get_completed_count(), MissionCatalogScript.get_ids().size()]
	var mission := MissionCatalogScript.get_mission(_mc_selected_mission_id)
	var planet_name := str(PlanetCatalogScript.get_planet(str(mission.get("planet_id", _mc_planet_id))).get("name", ""))
	if _lbl_active_summary != null:
		_lbl_active_summary.text = "ACTIVE: %s  ·  %s" % [str(mission.get("name", _mc_selected_mission_id)), planet_name]
	_update_planet_buttons()
	_update_planet_detail(_mc_planet_id)
	_update_rocket_compat(_mc_planet_id)
	_refresh_launch_button_visual()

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
		if selected:
			btn.text = "● %s\nACTIVE" % str(planet.get("name", pid))
		else:
			btn.text = "%s\n%s" % [str(planet.get("name", pid)), status_txt]
		btn.set_meta("active", selected)
		_style_planet_button(btn, planet, selected, completed)

func _style_planet_button(btn: Button, planet: Dictionary, selected: bool, completed: bool) -> void:
	var accent: Color = planet.get("accent", ACCENT_CYAN)
	var normal := StyleBoxFlat.new()
	if selected:
		normal.bg_color = accent.darkened(0.34)
		normal.border_color = accent.lightened(0.45)
		normal.set_border_width_all(4)
	else:
		normal.bg_color = accent.darkened(0.78)
		normal.border_color = accent.darkened(0.35)
		normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 4.0
	normal.content_margin_right = 4.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = accent.darkened(0.46)
	hover.border_color = accent.lightened(0.3)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if selected:
		btn.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	elif completed:
		btn.add_theme_color_override("font_color", Color(0.64, 1.0, 0.74))
	else:
		btn.add_theme_color_override("font_color", Color(0.72, 0.82, 0.9))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

func _planet_short_atmo(planet: Dictionary) -> String:
	var density := float(planet.get("surface_density", 0.0))
	if density <= 0.0:
		return "Airless"
	if _b(planet.get("is_gas_giant", false)):
		return "Cloud deck"
	if density < 0.05:
		return "Thin air"
	return "Air"

func _update_planet_detail(planet_id: String) -> void:
	var planet := PlanetCatalogScript.get_planet(planet_id)
	var pname := str(planet.get("name", planet_id))
	if _lbl_planet_name != null:
		_lbl_planet_name.text = pname
	if _lbl_planet_line != null:
		_lbl_planet_line.text = "%s  ·  gravity %.2f m/s²  ·  %s  ·  rec TWR %.2f" % [pname, float(planet.get("surface_gravity", 9.80665)), _planet_short_atmo(planet), float(planet.get("recommended_twr", 1.2))]
	if _lbl_planet_subtitle != null:
		_lbl_planet_subtitle.text = str(planet.get("subtitle", ""))
	if _lbl_planet_stats != null:
		var density := float(planet.get("surface_density", 0.0))
		var atmo := "Airless — no air, no drag"
		if density > 0.0:
			if _b(planet.get("is_gas_giant", false)):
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
		_lbl_missions_header.text = "MISSIONS AT %s  ·  tap to make active" % str(planet.get("name", planet_id)).to_upper()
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
	btn.add_theme_font_size_override("font_size", 13)
	btn.tooltip_text = str(mission.get("description", ""))
	btn.set_meta("active", selected)
	btn.set_meta("mission_id", mission_id)

	var completed := ProfileScript.is_completed(mission_id)
	var record := ProfileScript.get_mission_record(mission_id)
	var lines: Array[String] = []
	var head := "%s  ·  %s  ·  +%d XP" % [str(mission.get("name", mission_id)), str(mission.get("difficulty", "")), int(mission.get("reward_xp", 0))]
	if completed:
		head += "  ·  STAMPED"
	if selected:
		head = "● ACTIVE  ·  " + head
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

	var accent: Color = planet.get("accent", ACCENT_CYAN)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	if selected:
		sb.bg_color = Color(0.08, 0.22, 0.30, 0.98)
		sb.border_color = accent.lightened(0.45)
		sb.set_border_width_all(3)
		btn.add_theme_color_override("font_color", Color(0.98, 1.0, 1.0))
	else:
		sb.bg_color = Color(0.045, 0.08, 0.115, 0.92)
		sb.border_color = Color(0.15, 0.27, 0.34, 0.85)
		sb.set_border_width_all(1)
		btn.add_theme_color_override("font_color", Color(0.76, 0.85, 0.93))
	btn.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = sb.bg_color.lightened(0.06) if selected else Color(0.07, 0.13, 0.18, 0.96)
	hover.border_color = accent.lightened(0.35)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return btn

func _update_rocket_compat(planet_id: String) -> void:
	if _lbl_rocket_compat == null:
		return
	ComboTableScript.ensure_loaded()
	var planet := PlanetCatalogScript.get_planet(planet_id)
	var design := _current_design_safe()
	var planet_name := str(planet.get("name", "this world"))
	var gravity := maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
	var rec := float(planet.get("recommended_twr", 1.2))
	var wi: int = RocketMathScript.world_index(planet_id)
	if wi < 0:
		wi = 2
	var ids: Array = RocketMathScript.combo_ids_from_design(design)
	var c: Dictionary = RocketMathScript.combo_from_ids(ids)
	var idx: int = ComboTableScript.index_from_ids(ids)
	var ints: PackedInt32Array = ComboTableScript.row_ints(idx)
	var twr: float = RocketMathScript.twr_launch(c, wi, 0.0)
	var cap: int = int(ints[1 + wi])
	var text := "Rocket: %s\n" % str(design.design_name)
	var severe := twr < StagingManagerScript.LAUNCH_TWR_MIN
	if severe:
		text += "TWR %.2f — this rocket cannot lift off here. Build a stronger rocket." % twr
	elif twr < rec:
		text += "TWR %.2f at %s (recommended %.2f). Below the recommended thrust: build a stronger rocket or expect a hard ascent." % [twr, planet_name, rec]
	else:
		text += "TWR %.2f at %s (recommended %.2f). This rocket can lift off here." % [twr, planet_name, rec]
	var has_other_warning := false
	var mdef: Dictionary = MissionDefsScript.get_def(_mc_selected_mission_id)
	if not mdef.is_empty() and str(mdef.get("planet_id", "")) == planet_id:
		var code: int = RocketMathScript.evaluate_mission_combo(c, mdef)
		text += "\n• " + MissionDefsScript.reason_text(code, mdef, design, c)
		has_other_warning = code != 0
	else:
		var cap_text: String = MissionDefsScript.world_cap_text(cap, wi, c, "")
		text += "\n• " + cap_text
		has_other_warning = cap < 5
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
	button.add_theme_font_size_override("font_size", 14)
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
		if handle_escape():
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

# ---------------------------------------------------------------- style & options

func _apply_primary_button(btn: Button, text_color: Color = Color(0.96, 1.0, 0.97)) -> void:
	if btn == null:
		return
	btn.set_meta("primary", true)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.46, 0.25, 1.0)
	normal.border_color = Color(0.35, 1.0, 0.58, 1.0)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(9)
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.12, 0.58, 0.32, 1.0)
	hover.border_color = Color(0.6, 1.0, 0.74, 1.0)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.05, 0.32, 0.17, 1.0)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.16, 0.20, 0.20, 0.9)
	disabled.border_color = Color(0.3, 0.36, 0.38, 0.8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.62, 0.62))

func _style_muted_button(btn: Button, selected: bool = false) -> void:
	if btn == null:
		return
	btn.set_meta("primary", selected)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.10, 0.14, 0.94)
	normal.border_color = Color(0.2, 0.34, 0.42, 0.9) if not selected else ACCENT_CYAN
	normal.set_border_width_all(1 if not selected else 2)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 12.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 7.0
	normal.content_margin_bottom = 7.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.09, 0.17, 0.22, 0.98)
	hover.border_color = Color(0.36, 0.58, 0.68, 0.95)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", Color(0.82, 0.9, 0.96) if not selected else Color(0.96, 1.0, 1.0))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

func _apply_selected_row_style(btn: Button) -> void:
	if btn == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.22, 0.3, 0.98)
	normal.border_color = ACCENT_CYAN
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 12.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 7.0
	normal.content_margin_bottom = 7.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.11, 0.28, 0.37, 1.0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

func _refresh_launch_button_visual() -> void:
	if btn_launch != null:
		if btn_launch.disabled:
			_apply_primary_button(btn_launch, Color(0.55, 0.62, 0.62))
		else:
			_apply_primary_button(btn_launch)
	var mc_launch := _mc_launch_button()
	if mc_launch != null:
		var blocked := _launch_block_message != ""
		if blocked:
			_apply_primary_button(mc_launch, Color(1.0, 0.72, 0.66))
		else:
			_apply_primary_button(mc_launch)

func _refresh_result_primary_styles() -> void:
	if is_node_ready():
		if btn_next_step != null:
			_apply_primary_button(btn_next_step)
		for b in [btn_restart_results, btn_results_mission_control, btn_results_title]:
			_style_muted_button(b)

func _setup_style_and_panels() -> void:
	InterfaceStyle.apply(self)
	# Title: START MISSION is the only bright button; secondary actions are muted.
	_apply_primary_button(btn_launch)
	for b in [btn_mission_control_title, btn_rocket_builder_title, btn_controls_title]:
		_style_muted_button(b)
	if lbl_active_mission != null:
		lbl_active_mission.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	# Title blocked label, inserted right above the launch button.
	var title_box: VBoxContainer = $TitleScreen/Panel/VBox
	var blocked_title := _make_label("", 15, DANGER)
	blocked_title.name = "LblLaunchBlocked"
	blocked_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blocked_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blocked_title.visible = false
	title_box.add_child(blocked_title)
	title_box.move_child(blocked_title, btn_launch.get_index())
	_lbl_launch_blocked = blocked_title
	# Pause: RESUME is the primary; everything else muted.
	_apply_primary_button(btn_resume)
	for b in [btn_restart_pause, btn_settings, btn_controls_pause, btn_pause_to_title, btn_close_controls, btn_close_settings]:
		_style_muted_button(b)
	# Settings panel row buttons.
	for b in [btn_quality_low, btn_quality_balanced, btn_quality_high, btn_hud_simple, btn_hud_pro, btn_replay_hints]:
		_style_muted_button(b)
	# Controls panel opaque background.
	var opaque := theme.get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	opaque.bg_color.a = 1.0
	$ControlsPanel/Panel.add_theme_stylebox_override("panel", opaque)
	# Camera shake checkbox (kept in settings).
	var settings_vbox: VBoxContainer = $PauseMenu/SettingsPanel/Panel/VBox
	if settings_vbox.get_node_or_null("CheckShake") == null:
		var shake := CheckBox.new()
		shake.name = "CheckShake"
		shake.focus_mode = Control.FOCUS_NONE
		shake.add_theme_font_size_override("font_size", 15)
		shake.text = "Camera shake"
		settings_vbox.add_child(shake)
		settings_vbox.move_child(shake, btn_replay_hints.get_index())
	# Results: primary next step + muted secondary navigation.
	_refresh_result_primary_styles()

func _set_quality(index: int) -> void:
	_set_tier(QualityTier.tier_for_option(index))

## Public for the pause settings rows and for headless tier checks.
func _set_tier(tier: int) -> void:
	if not is_instance_valid(game_manager):
		return
	var main_node := game_manager.get_parent()
	QualityTier.apply(tier, main_node, self)
	var q := QualityTier.tier_label(int(QualityTier.current_tier)).to_lower()
	if SettingsStore.QUALITY_VALUES.has(q):
		SettingsStore.set_quality(q)
	_last_render_stats = ""
	_refresh_quality_ui()
	_update_render_stats()
