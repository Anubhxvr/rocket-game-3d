class_name MenuController
extends Control

static func _b(v) -> bool:
	return true if v else false

## Round 53: compile heavy non-title scripts only on first use.
static var _lazy_scripts: Dictionary = {}
static func _lazy_script(path: String) -> Script:
	var s = _lazy_scripts.get(path)
	if s == null:
		s = load(path)
		_lazy_scripts[path] = s
	return s

## Title, Mission Control (planet map + missions), Rocket Builder entry,
## pause/settings, controls and results screens. Keeps every legacy node path.

const SafeArea = preload("res://scripts/ui_safe_area.gd")
var _settings_styles_ready: bool = false
var _settings_styles_compact: bool = false
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const MotionScript = preload("res://scripts/motion.gd")
const UIBackdropScript = preload("res://scripts/ui_backdrop.gd")

const ACCENT_CYAN := Color(0.45, 0.88, 1.0)
const ACCENT_GOLD := Color(1.0, 0.85, 0.36)
const TEXT_MAIN := Color(0.92, 0.96, 1.0)
const TEXT_DIM := Color(0.68, 0.82, 0.92)
const DANGER := Color(1.0, 0.42, 0.36)
const BLOCKED_BEAT_SECONDS := 0.35
const BLOCKED_BLINK_HZ := 2.0

@export var game_manager: Node

# Title Screen
@onready var title_scene: Control = get_node_or_null("TitleScene")
@onready var btn_launch: Button = $TitleScreen/Panel/VBox/BtnLaunch
@onready var btn_new: Button = get_node_or_null("TitleScreen/Panel/VBox/SecondaryRow/BtnNew")
@onready var btn_campaign_title: Button = get_node_or_null("TitleScreen/Panel/VBox/SecondaryRow/BtnCampaign")
@onready var mission_cards: HBoxContainer = get_node_or_null("TitleScreen/Panel/VBox/MissionCards")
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
@onready var btn_quality_low: Button = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/BtnQualityLow
@onready var btn_quality_balanced: Button = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/BtnQualityBalanced
@onready var btn_quality_high: Button = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/BtnQualityHigh
@onready var slider_master: HSlider = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowMaster/SliderMaster
@onready var slider_music: HSlider = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowMusic/SliderMusic
@onready var slider_sfx: HSlider = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowSfx/SliderSfx
@onready var check_mute: CheckBox = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/CheckMute
@onready var btn_hud_simple: Button = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/HudRow/BtnHudSimple
@onready var btn_hud_pro: Button = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/HudRow/BtnHudPro
@onready var lbl_ui_detail_help: Label = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/LblUiDetailHelp")
@onready var btn_replay_hints: Button = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/BtnReplayHints
@onready var btn_close_settings: Button = $PauseMenu/SettingsPanel/Panel/Scroll/VBox/BtnCloseSettings
@onready var check_haptics: CheckBox = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/HapticsRow/CheckHaptics")
@onready var btn_haptics_test: Button = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/HapticsRow/BtnHapticsTest")
@onready var check_reduce_motion: CheckBox = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/CheckReduceMotion")
@onready var check_shake: CheckBox = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/CheckShake")
@onready var btn_tab_audio: Button = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/TabRow/BtnTabAudio")
@onready var btn_tab_video: Button = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/TabRow/BtnTabVideo")
@onready var btn_tab_controls: Button = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/TabRow/BtnTabControls")
@onready var btn_tab_accessibility: Button = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/TabRow/BtnTabAccessibility")
@onready var btn_open_controls_from_settings: Button = get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/BtnOpenControlsFromSettings")

# Controls Panel
@onready var btn_close_controls: Button = $ControlsPanel/Panel/VBox/BtnClose

# Results Screen
@onready var btn_restart_results: Button = $ResultsScreen/Panel/VBox/ResultNav/BtnRestart
@onready var btn_results_mission_control: Button = $ResultsScreen/Panel/VBox/ResultNav/BtnMissionControl
@onready var btn_results_title: Button = $ResultsScreen/Panel/VBox/ResultNav/BtnTitle
@onready var btn_next_step: Button = $ResultsScreen/Panel/VBox/BtnNextStep

var _resume_btn_title: Button = null
var _resume_btn_mc: Button = null
var _btn_retry_phase_row: Button = null
var _lbl_debrief_numbers: Label = null
var _lbl_debrief_hint: Label = null
var _lbl_debrief_offer: Label = null
var _btn_offer_assist: Button = null
var _debrief_retry_phase: String = ""
@onready var lbl_result_cause: Label = $ResultsScreen/Panel/VBox/LblResultCause
@onready var lbl_result_next: Label = $ResultsScreen/Panel/VBox/LblResultNext
@onready var outcome_card: PanelContainer = get_node_or_null("ResultsScreen/Panel/VBox/OutcomeCard")
@onready var lbl_outcome_tag: Label = get_node_or_null("ResultsScreen/Panel/VBox/OutcomeCard/OutcomeVBox/LblOutcomeTag")
@onready var lbl_outcome_headline: Label = get_node_or_null("ResultsScreen/Panel/VBox/OutcomeCard/OutcomeVBox/LblOutcomeHeadline")
@onready var stats_row: HBoxContainer = get_node_or_null("ResultsScreen/Panel/VBox/StatsRow")
@onready var lbl_stat_time: Label = get_node_or_null("ResultsScreen/Panel/VBox/StatsRow/LblStatTime")
@onready var lbl_stat_booster: Label = get_node_or_null("ResultsScreen/Panel/VBox/StatsRow/LblStatBooster")
@onready var lbl_stat_ship: Label = get_node_or_null("ResultsScreen/Panel/VBox/StatsRow/LblStatShip")
@onready var lbl_stat_best: Label = get_node_or_null("ResultsScreen/Panel/VBox/StatsRow/LblStatBest")

# Mission Control overlay state
var _mission_control: Control = null
var _mc_open: bool = false
var _mc_planet_id: String = "earth"
var _mc_selected_mission_id: String = MissionCatalogScript.get_default_id()
var _planet_buttons: Dictionary = {}
var _mission_list: VBoxContainer = null
var _lbl_mc_progress: Label = null
var _lbl_active_summary: Label = null
var _lbl_active_target: Label = null
var _lbl_active_vehicle: Label = null
var _lbl_active_best: Label = null
var _lbl_active_locked: Label = null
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
var _builder = null
var _hangar_editor: Control = null
var _agency: Control = null
var _hangar_2d: Control = null
var _last_hangar_launch_design: Dictionary = {}
var _builder_return_screen: String = "title"
# Round 10 interplanetary fleet overlay (hidden until opened from Mission Control).
var _interplanetary_ui: Control = null
# Round 11B campaign view (inside Mission Control) and Tech Tree overlay.
var _campaign_view: Control = null
var _campaign_list: VBoxContainer = null
var _lbl_campaign_summary: Label = null
var _campaign_open: bool = false
var _campaign_focus_mission_id: String = ""
var _campaign_cards: Dictionary = {}
var _tech_tree_ui: Control = null

var _result_context: Dictionary = {}
var _next_action: String = "next_mission"
var _ladder_next_mission_id: String = ""
var _controls_paused_game: bool = false

# Round 7: title fade (900 ms), results sequence (~3.2 s), settings tab.
const TITLE_FADE_MS := 900
const RESULTS_SEQUENCE_DURATION := 3.2
var _title_fade_elapsed: float = 0.0
var _title_fade_active: bool = false
var _results_sequence_elapsed: float = 0.0
var _results_sequence_active: bool = false
var _settings_tab: String = "audio"
var _title_cards_built: bool = false

# Launch-block message + short blink beat.
var _lbl_launch_blocked: Label = null
var _lbl_launch_blocked_mc: Label = null
var _top_message_lane: Panel = null
var _lbl_top_message: Label = null
var _btn_top_message_builder: Button = null
var btn_unlock_all_parts: Button = null
var _launch_block_message: String = ""
var _blocked_beat_active: bool = false
var _blocked_beat_elapsed: float = 0.0

# Pause-menu FPS counter and render-stats label (updated only on change).
var _last_fps: int = -1
var fps_label_updates: int = 0
var _lbl_render_stats: Label = null
var _last_render_stats: String = ""
var render_stats_updates: int = 0

var _backdrop = null
var _help_screen = null
var _r13 = null
var _r18_title = null
var _r21_mc = null
var _r22_campaign = null
# Round 39: one Launch Sheet for every launch entry point.
var _launch_sheet = null
var _pending_sheet_mission: String = ""
var _r22_results = null
var _r14_pause = null
var _r20_results: Control = null
var _launch_screen: LoadingScreen = null
var _launch_runner: LoadingRunner = null
var _launch_job_done: bool = false
# Round 37: one captured menu state and one restore path for every launch.
var _launch_context: Dictionary = {}
var _launch_restore_count: int = 0
var _launch_campaign_step: int = 0
var _launch_restore_calls: Dictionary = {}
var refresh_all_count: int = 0
var _hidden_prebuild_stage: int = -1
var _hidden_prebuild_running: bool = false
var _hidden_prebuild_done: bool = false
var _hidden_prebuild_cancelled: int = 0
var _title_boot_overlay: Control = null
var _title_boot_label: Label = null
var _title_boot_fill: ColorRect = null
var _title_boot_loading: bool = false
var _title_boot_hangar_ready: bool = false
var _title_boot_game_ready: bool = false
var _title_after_shown: bool = false

func _ready() -> void:
	if not is_instance_valid(game_manager):
		game_manager = get_node_or_null("../../GameManager")
	var n: Node = self
	while n != null:
		if n.has_meta("staged_boot"):
			return
		n = n.get_parent()
	boot_settings()
	boot_shell()
	boot_screens()
	# Direct scene instantiation builds title cards on first show.
	_title_after_shown = true
	boot_show_title()

# Round 14c staged boot steps. The normal path calls the same methods in order.
func boot_settings() -> void:
	SettingsStore.load_settings()
	MotionScript.set_reduced(SettingsStore.reduce_motion())
	_lbl_render_stats = get_node_or_null("PauseMenu/Panel/VBox/LblRenderStats") as Label

func boot_shell() -> void:
	_ensure_backdrop()
	_setup_style_and_panels()
	if not _is_staged_boot():
		_ensure_help_screen()
	_connect_signals()

func _mark_boot_substep(event_name: String, start_usec: int) -> void:
	LoadingTrace.mark(event_name, {"ms": snappedf(float(Time.get_ticks_usec() - start_usec) / 1000.0, 0.001)})

func boot_screens() -> void:
	# Round 31: staged boot keeps the Title light and builds hidden Mission
	# Control, Campaign and Results on first open. Direct scene instantiation
	# (tests and legacy callers) keeps the eager build.
	var staged: bool = _is_staged_boot()
	if staged:
		var ts0: int = Time.get_ticks_usec()
		_ensure_round12_ui()
		# Round 53: Round 13 UI and Help compile after title_screen_shown.
		_ensure_round18_title()
		_mark_boot_substep("boot_title_only_screens", ts0)
	else:
		var t0: int = Time.get_ticks_usec()
		_build_mission_control()
		_mark_boot_substep("boot_build_mission_control", t0)
		var t1: int = Time.get_ticks_usec()
		_ensure_round12_ui()
		_mark_boot_substep("boot_round12_ui", t1)
		var t2: int = Time.get_ticks_usec()
		_ensure_round13_ui()
		_mark_boot_substep("boot_round13_ui", t2)
		if not staged:
			_hidden_prebuild_done = true
	# Round 14c: the Builder is created on first open, not hidden at boot.
	var t3: int = Time.get_ticks_usec()
	_connect_game_signals()
	_sync_from_game_manager()
	_mark_boot_substep("boot_connect_sync", t3)
	var t4: int = Time.get_ticks_usec()
	_apply_startup_settings()
	_mark_boot_substep("boot_apply_settings", t4)
	var t5: int = Time.get_ticks_usec()
	_refresh_all()
	_mark_boot_substep("boot_refresh_all", t5)
	var t6: int = Time.get_ticks_usec()
	_layout_responsive()
	_mark_boot_substep("boot_layout_responsive", t6)
	var t7: int = Time.get_ticks_usec()
	MotionScript.attach_tree(self)
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_layout_responsive):
		get_viewport().size_changed.connect(_layout_responsive)
	_mark_boot_substep("boot_motion_attach", t7)

func _is_staged_boot() -> bool:
	var n: Node = self
	while n != null:
		if n.has_meta("staged_boot"):
			return true
		n = n.get_parent()
	return false

## Round 37 step 5: build hidden Mission Control/Campaign pieces in small
## deferred steps after title_visible, so opening the Campaign later is cheap.
## Any open screen or launch cancels the deferred work; sync fallback resumes.
func schedule_deferred_hidden_prebuild() -> void:
	if _hidden_prebuild_done or _hidden_prebuild_running:
		return
	_hidden_prebuild_running = true
	call_deferred("_deferred_hidden_prebuild_begin")

func _deferred_hidden_prebuild_begin() -> void:
	if not _hidden_prebuild_running:
		return
	for i in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not _hidden_prebuild_running or _hidden_prebuild_done:
		return
	LoadingTrace.mark("deferred_hidden_begin")
	_hidden_prebuild_stage = 0
	_deferred_hidden_prebuild_step()

func _deferred_hidden_prebuild_should_abort() -> bool:
	if _launch_screen != null or _campaign_open or _mc_open:
		return true
	if is_instance_valid(game_manager) and bool(game_manager.get("is_game_active")):
		return true
	if _builder != null and is_instance_valid(_builder) and _builder.visible:
		return true
	if _agency != null and is_instance_valid(_agency) and _agency.visible:
		return true
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui) and _interplanetary_ui.visible:
		return true
	if has_node("TitleScreen") and not bool($TitleScreen.visible):
		return true
	return false

func _cancel_deferred_hidden_prebuild(reason: String) -> void:
	if not _hidden_prebuild_running and _hidden_prebuild_stage < 0:
		return
	_hidden_prebuild_running = false
	_hidden_prebuild_cancelled += 1
	LoadingTrace.mark("deferred_hidden_abort", {"reason": reason, "stage": _hidden_prebuild_stage})

func _deferred_hidden_prebuild_step() -> void:
	if not _hidden_prebuild_running or _hidden_prebuild_done:
		return
	if not is_inside_tree() or _deferred_hidden_prebuild_should_abort():
		_cancel_deferred_hidden_prebuild("open_screen_or_launch")
		return
	var stage := _hidden_prebuild_stage
	if stage == 0:
		if _mission_control == null:
			_build_mission_control()
	elif stage == 1:
		if _r13 == null:
			_r13 = load("res://scripts/round13_ui.gd").new(self)
		if _mission_control != null:
			_r13.build_mission_control(_mission_control)
		if _campaign_view != null:
			_r13.build_campaign(_campaign_view)
	elif stage == 2:
		_ensure_round12_ui()
	elif stage == 3:
		# Old Mission Control stays lazy: the production title path never loads it.
		pass
	elif stage == 4:
		_ensure_round22_campaign()
	elif stage == 5:
		_ensure_round18_title()
		_connect_game_signals()
		_sync_from_game_manager()
	_hidden_prebuild_stage = stage + 1
	if _hidden_prebuild_stage >= 6:
		_hidden_prebuild_running = false
		_hidden_prebuild_done = true
		LoadingTrace.mark("deferred_hidden_done", {"pieces": 6})
		return
	call_deferred("_deferred_hidden_prebuild_step")

func _ensure_hidden_screens_built() -> void:
	if _hidden_prebuild_done:
		return
	if _hidden_prebuild_running or _hidden_prebuild_stage >= 0:
		_cancel_deferred_hidden_prebuild("sync_build")
	var stage := _hidden_prebuild_stage
	if _mission_control == null:
		_build_mission_control()
	if _r13 == null:
		_r13 = load("res://scripts/round13_ui.gd").new(self)
	if stage < 1:
		_r13.build_mission_control(_mission_control)
		if _campaign_view != null:
			_r13.build_campaign(_campaign_view)
	if stage < 2:
		_ensure_round12_ui()
	if stage < 4:
		_ensure_round22_campaign()
	if stage < 5:
		_ensure_round18_title()
		_connect_game_signals()
		_sync_from_game_manager()
	_hidden_prebuild_stage = 6
	_hidden_prebuild_running = false
	_hidden_prebuild_done = true

func _ensure_results_screen_built() -> void:
	if _r13 == null:
		return
	if _r13.res.is_empty():
		_r13.build_results()

## Round 53: build the non-title menu pieces after the title is on screen.
func boot_after_title() -> void:
	if not _is_staged_boot():
		return
	_title_after_shown = true
	_ensure_help_screen()
	if _r13 == null:
		_r13 = load("res://scripts/round13_ui.gd").new(self)
	_refresh_title_cards()

func boot_show_title() -> void:
	# Round 29: always route through show_title so every flight HUD layer hides
	# on the title, even when the save holds an active flight.
	var t_show: int = Time.get_ticks_usec()
	show_title(true)
	_mark_boot_substep("boot_show_title_call", t_show)
	if title_scene != null and title_scene.has_method("set_active"):
		var t_active: int = Time.get_ticks_usec()
		title_scene.set_active(true)
		_mark_boot_substep("boot_title_set_active", t_active)
	# Headless checks keep the deterministic Earth default; web/desktop reload
	# the saved mission and rocket from the pilot profile.
	if DisplayServer.get_name() != "headless":
		var t_restore: int = Time.get_ticks_usec()
		restore_saved_selection_ui()
		_mark_boot_substep("boot_restore_selection_ui", t_restore)

func _apply_startup_settings() -> void:
	var t0: int = Time.get_ticks_usec()
	SettingsStore.apply_audio()
	_mark_boot_substep("startup_audio", t0)
	var t1: int = Time.get_ticks_usec()
	if is_instance_valid(game_manager) and "camera_controller" in game_manager and game_manager.camera_controller:
		game_manager.camera_controller.shake_enabled = _b(SettingsStore.get_value("camera_shake", true))
	if is_instance_valid(game_manager):
		var main_node := game_manager.get_parent()
		if main_node != null:
			QualityTier.apply(SettingsStore.quality_tier(), main_node, self)
	_mark_boot_substep("startup_quality_tier_apply", t1)
	var t2: int = Time.get_ticks_usec()
	_apply_backdrop_quality()
	_mark_boot_substep("startup_backdrop_quality", t2)
	var t3: int = Time.get_ticks_usec()
	if title_scene != null and title_scene.has_method("set_tier"):
		title_scene.set_tier(int(QualityTier.current_tier))
	_mark_boot_substep("startup_title_set_tier", t3)
	var t4: int = Time.get_ticks_usec()
	var hud := _hud_node()
	if hud != null and hud.has_method("set_hud_mode"):
		hud.set_hud_mode(SettingsStore.hud_mode())
	if _r13 != null:
		_r13.apply_tier(int(QualityTier.current_tier))
	_mark_boot_substep("startup_r13_hud_tier", t4)

func _apply_backdrop_quality() -> void:
	if _backdrop != null and is_instance_valid(_backdrop):
		_backdrop.apply_quality(QualityTier.current_tier)

func _ensure_backdrop() -> void:
	if _backdrop != null and is_instance_valid(_backdrop):
		return
	_backdrop = UIBackdropScript.new()
	_backdrop.name = "UIBackdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.set_dim_alpha(0.16)
	add_child(_backdrop)
	if get_child_count() > 1:
		move_child(_backdrop, 1)
	_backdrop.apply_quality(QualityTier.current_tier)

func get_ui_backdrop():
	return _backdrop

func _ensure_help_screen() -> void:
	if not has_node("ControlsPanel/Panel/VBox"):
		return
	var vbox := $ControlsPanel/Panel/VBox as VBoxContainer
	var old_text := vbox.get_node_or_null("Text") as Control
	if old_text != null:
		old_text.visible = false
		old_text.text = ""
	var title_lbl := vbox.get_node_or_null("Title") as Label
	if title_lbl != null:
		title_lbl.text = "HELP"
	if _help_screen == null or not is_instance_valid(_help_screen):
		_help_screen = load("res://scripts/help_screen.gd").new()
		_help_screen.name = "HelpScreen"
		vbox.add_child(_help_screen)
		var close_idx := (vbox.get_node("BtnClose") as Control).get_index()
		vbox.move_child(_help_screen, close_idx)
		_help_screen.open_article("quick_pick_rocket", false)

func get_help_screen():
	return _help_screen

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
		"BtnCloseSettings", "BtnCloseControls", "BtnClose", "BtnCloseTop", "BtnControls", "BtnControlsPause", "BtnTitle", "BtnMissionControlPause", "BtnResultsMissionControl", "BtnOpenControlsFromSettings":
			_play_ui("ui.back")
		"BtnHudSimple", "BtnHudPro", "BtnQualityLow", "BtnQualityBalanced", "BtnQualityHigh", "BtnReplayHints", "BtnTabAudio", "BtnTabVideo", "BtnTabControls", "BtnTabAccessibility", "BtnNew":
			_play_ui("ui.toggle")
		_:
			_play_ui("ui.tap")

func show_launch_blocked(reason: String, play_sound: bool = true) -> void:
	_launch_block_message = reason
	_update_launch_blocked_labels()
	_start_blocked_beat()
	if play_sound:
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
	for lbl in [_lbl_launch_blocked, _lbl_launch_blocked_mc, _lbl_top_message]:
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
		for lbl in [_lbl_launch_blocked, _lbl_launch_blocked_mc, _lbl_top_message]:
			if lbl != null:
				lbl.modulate.a = 1.0
		for btn in [btn_launch, _mc_launch_button()]:
			if btn != null:
				btn.modulate = Color.WHITE
		return
	# Short pulse: dim for the beat, then steady. Robust when one headless
	# frame delta is close to the whole 0.35 s beat.
	var alpha := 0.45
	for lbl in [_lbl_launch_blocked, _lbl_launch_blocked_mc, _lbl_top_message]:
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
	# Shared top lane sits above Mission Control and Campaign cards.
	var lane_now: bool = visible_now and not $TitleScreen.visible
	if _top_message_lane != null:
		_top_message_lane.visible = lane_now
		if _lbl_top_message != null:
			_lbl_top_message.text = _launch_block_message
			_lbl_top_message.visible = lane_now
	var wants_builder: bool = lane_now and _launch_block_is_builder_fixable(_launch_block_message)
	if _btn_top_message_builder != null:
		_btn_top_message_builder.visible = wants_builder
	if lane_now:
		_layout_top_message_lane()

## Round 31: any launch block a rocket change can fix offers the Builder
## button, not only messages that happen to contain "rocket" or "builder".
func _launch_block_is_builder_fixable(reason: String) -> bool:
	var r := reason.strip_edges().to_lower()
	if r == "":
		return false
	if r.begins_with("fleet full"):
		return false
	if r.begins_with("campaign step"):
		return false
	# Mission and entitlement locks use "<name> is locked."; locked rocket
	# parts say "locked parts" and can be fixed in the Builder.
	if r.begins_with("launch blocked:") and r.contains(" is locked.") and not r.contains("locked parts"):
		return false
	return true

func _layout_top_message_lane() -> void:
	if _top_message_lane == null or not _top_message_lane.visible:
		return
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	var compact := vp.x <= 900.0 or vp.y <= 480.0
	var y: float = 50.0 if compact else 72.0
	var x: float = 8.0 if compact else 24.0
	var w: float = vp.x - x * 2.0
	var h: float = 56.0 if compact else 64.0
	_top_message_lane.position = Vector2(x, y)
	_top_message_lane.size = Vector2(w, h)
	var btn_w: float = 178.0 if compact else 220.0
	var show_btn := _btn_top_message_builder != null and _btn_top_message_builder.visible
	var pad: float = 10.0 if compact else 14.0
	if _lbl_top_message != null:
		_lbl_top_message.position = Vector2(pad, 2.0)
		_lbl_top_message.size = Vector2(maxf(120.0, w - pad * 2.0 - (btn_w + 8.0 if show_btn else 0.0)), h - 4.0)
		_lbl_top_message.add_theme_font_size_override("font_size", 11 if compact else 13)
	if _btn_top_message_builder != null:
		_btn_top_message_builder.position = Vector2(w - btn_w - pad, (h - 44.0) * 0.5)
		_btn_top_message_builder.size = Vector2(btn_w, 44.0)
		_btn_top_message_builder.add_theme_font_size_override("font_size", 11 if compact else 12)

func _on_top_message_builder_pressed() -> void:
	_play_ui("ui.tap")
	var back_to: String = "campaign" if _campaign_open else ("mission_control" if _mc_open else "title")
	if _campaign_open:
		_campaign_open = false
		if _campaign_view != null:
			_campaign_view.visible = false
	_open_editor(back_to)

func _on_dev_unlock_pressed() -> void:
	_play_ui("ui.toggle")
	var next_on: bool = not _lazy_script("res://scripts/entitlements.gd").is_dev_full_unlocked()
	_lazy_script("res://scripts/entitlements.gd").set_dev_full_game_unlocked(next_on)
	_refresh_settings_ui()
	clear_launch_blocked()
	if _builder != null and is_instance_valid(_builder) and _builder.has_method("refresh_stats"):
		_builder.refresh_stats()
	if _hangar_editor != null and is_instance_valid(_hangar_editor) and _hangar_editor.visible:
		if _hangar_editor.has_method("refresh_from_entitlements"):
			_hangar_editor.refresh_from_entitlements()
	_refresh_all()

func show_title(visible_state: bool) -> void:
	if not is_node_ready():
		$TitleScreen.visible = visible_state
		var hud_pre := _hud_node()
		if hud_pre != null and is_instance_valid(hud_pre):
			hud_pre.visible = not visible_state
		return
	if visible_state:
		# Round 37: returning to the menu always runs the single restore path.
		_restore_menu_after_launch(true, true, "return_to_menu")
	_controls_paused_game = false
	_campaign_open = false
	if _campaign_view != null:
		_campaign_view.visible = false
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		_tech_tree_ui.visible = false
	if has_node("ControlsPanel"):
		($ControlsPanel as Control).visible = false
	if visible_state:
		_stop_blocked_beat()
		clear_launch_blocked()
		_mc_open = false
		if _hangar_2d != null and is_instance_valid(_hangar_2d):
			_hangar_2d.visible = false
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
		if _hangar_2d != null and is_instance_valid(_hangar_2d):
			_hangar_2d.visible = false
		if _mission_control != null:
			_mission_control.visible = false
		if _builder != null and is_instance_valid(_builder):
			_builder.visible = false
	$TitleScreen.visible = visible_state
	if title_scene != null and title_scene.has_method("set_active"):
		title_scene.set_active(visible_state)
	if visible_state:
		_start_title_fade()
		_layout_responsive()
	var hud_ctl := _hud_node()
	if hud_ctl != null and is_instance_valid(hud_ctl):
		hud_ctl.visible = not visible_state
	if visible_state and hud_ctl != null and hud_ctl.has_method("close_orbit_map"):
		hud_ctl.close_orbit_map()

func show_pause(visible_state: bool) -> void:
	if not is_node_ready():
		return
	$PauseMenu.visible = visible_state
	_ensure_round14_pause()
	var hud := _hud_node()
	if hud != null and hud.has_method("set_paused"):
		hud.set_paused(visible_state)
	if _r14_pause != null and is_instance_valid(_r14_pause) and _r14_pause.has_method("apply_layout"):
		_r14_pause.apply_layout(get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720))
	_update_pause_safety_buttons()
	if visible_state:
		_last_fps = -1
		_last_render_stats = ""
		_update_fps_label(int(round(Engine.get_frames_per_second())))
		_update_render_stats()
		_settings_tab = "audio"
		_refresh_settings_ui()
		_apply_settings_tab()
		_layout_responsive()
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
	if _title_fade_active:
		_update_title_fade(delta)
	if _results_sequence_active:
		_update_results_sequence(delta)
	if $PauseMenu.visible:
		_update_fps_label(int(round(Engine.get_frames_per_second())))
		_update_render_stats()
	_update_backdrop_state()

func _update_backdrop_state() -> void:
	if _backdrop == null or not is_instance_valid(_backdrop):
		return
	var sheet_open: bool = false
	if has_node("ControlsPanel") and ($ControlsPanel as Control).visible:
		sheet_open = true
	if settings_panel != null and settings_panel.visible:
		sheet_open = true
	if $PauseMenu.visible or $ResultsScreen.visible:
		sheet_open = true
	if _builder != null and is_instance_valid(_builder) and _builder.visible:
		sheet_open = true
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui) and _interplanetary_ui.visible:
		sheet_open = true
	# Round 14b: the 2D UI backdrop plate is only for menu screens. In flight
	# (and Pause/Help over flight) it must not cover the 3D scene or HUD.
	var show_backdrop: bool = false
	if $TitleScreen.visible or $ResultsScreen.visible or (_mission_control != null and _mission_control.visible):
		show_backdrop = true
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui) and _tech_tree_ui.visible:
		show_backdrop = true
	if _builder != null and is_instance_valid(_builder) and _builder.visible:
		show_backdrop = true
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui) and _interplanetary_ui.visible:
		show_backdrop = true
	if has_node("ControlsPanel") and ($ControlsPanel as Control).visible and not $PauseMenu.visible and not _b(game_manager.get("is_game_active")):
		show_backdrop = true
	_backdrop.visible = show_backdrop
	if title_scene != null and title_scene.has_method("set_active_backdrop_paused"):
		title_scene.set_active_backdrop_paused(sheet_open)
	if _r18_title != null:
		_r18_title.set_covered(sheet_open)
	_backdrop.set_ui_paused(sheet_open)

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
	btn_hud_pro.text = "%s  Advanced" % ("●" if not simple_on else "○")
	if lbl_ui_detail_help != null:
		lbl_ui_detail_help.text = UiDepth.SIMPLE_HELP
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
	if btn_unlock_all_parts != null:
		btn_unlock_all_parts.text = "Unlock all parts: %s (dev)" % ("On" if _lazy_script("res://scripts/entitlements.gd").is_dev_full_unlocked() else "Off")
		btn_unlock_all_parts.set_meta("active", _lazy_script("res://scripts/entitlements.gd").is_dev_full_unlocked())
	if check_haptics != null:
		check_haptics.set_pressed_no_signal(SettingsStore.haptics_enabled())
	if check_reduce_motion != null:
		check_reduce_motion.set_pressed_no_signal(SettingsStore.reduce_motion())
	if check_shake != null:
		check_shake.set_pressed_no_signal(_b(SettingsStore.get_value("camera_shake", true)))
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

func _on_haptics_toggled(toggled_on: bool) -> void:
	SettingsStore.set_haptics(toggled_on)
	if toggled_on:
		_lazy_script("res://scripts/haptics.gd").tap()
	_play_ui("ui.toggle")

func _on_haptics_test_pressed() -> void:
	_play_ui("ui.tap")
	var ok: bool = _lazy_script("res://scripts/haptics.gd").pulse(35)
	if btn_haptics_test != null:
		btn_haptics_test.text = "SENT" if ok else "NO MOTOR"
		btn_haptics_test.set_meta("haptics_test_ok", ok)

func _on_reduce_motion_toggled(toggled_on: bool) -> void:
	SettingsStore.set_reduce_motion(toggled_on)
	MotionScript.set_reduced(toggled_on)
	_play_ui("ui.toggle")
	if toggled_on:
		_title_fade_active = false
		_results_sequence_active = false
		_apply_results_sequence_alpha(1.0)
		var title_panel := get_node_or_null("TitleScreen/Panel") as Control
		if title_panel != null:
			title_panel.modulate.a = 1.0
	_apply_backdrop_quality()

func _on_tab_pressed(tab: String) -> void:
	_play_ui("ui.tap")
	_settings_tab = tab
	_apply_settings_tab()

func _on_open_controls_from_settings_pressed() -> void:
	_play_ui("ui.tap")
	if settings_panel != null:
		settings_panel.visible = false
	show_controls(true, "controls_flight")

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

func show_controls(visible_state: bool, article_id: String = "") -> void:
	if not has_node("ControlsPanel"):
		return
	var panel := $ControlsPanel as Control
	if visible_state:
		# Opening Help/Controls during an active unpaused flight pauses the mission.
		if is_instance_valid(game_manager) and _b(game_manager.get("is_game_active")) and not _b(game_manager.get("is_paused")) and not _b(game_manager.get("results_active")):
			_controls_paused_game = true
			if game_manager.has_method("toggle_pause"):
				game_manager.toggle_pause()
		# Keep Help above the builder (the builder is a later child of Menu).
		if panel.get_index() != get_child_count() - 1:
			move_child(panel, get_child_count() - 1)
		panel.visible = true
		if _help_screen != null and is_instance_valid(_help_screen):
			var want := article_id if load("res://scripts/help_content.gd").has_article(article_id) else "quick_pick_rocket"
			_help_screen.open_article(want, true)
		var help_panel := panel.get_node_or_null("Panel") as Control
		var help_dim := panel.get_node_or_null("Dim") as CanvasItem
		if help_panel != null:
			MotionScript.ensure(help_panel).slide_in(Vector2(MotionScript.PANEL_SLIDE_PX, 0.0), MotionScript.PANEL_IN_MS, null)
		if help_dim != null and not MotionScript.reduced and panel.is_inside_tree():
			help_dim.modulate.a = 0.0
			MotionScript.ensure(help_dim).fade(1.0, MotionScript.BACKDROP_FADE_MS)
		elif help_dim != null:
			help_dim.modulate.a = 1.0
	else:
		panel.visible = false
		var dim2 := panel.get_node_or_null("Dim") as CanvasItem
		if dim2 != null:
			dim2.modulate.a = 1.0
		if _controls_paused_game:
			_controls_paused_game = false
			if is_instance_valid(game_manager) and _b(game_manager.get("is_paused")) and not _b(game_manager.get("results_active")) and game_manager.has_method("toggle_pause"):
				game_manager.toggle_pause()

## Opens Help as a sheet at a specific article (or keeps it open and switches).
func show_help_article(article_id: String = "") -> bool:
	if not has_node("ControlsPanel"):
		return false
	if ($ControlsPanel as Control).visible:
		if _help_screen != null and is_instance_valid(_help_screen):
			var want := article_id if load("res://scripts/help_content.gd").has_article(article_id) else "quick_pick_rocket"
			_help_screen.open_article(want, true)
		return true
	show_controls(true, article_id)
	return true

## Esc closes the topmost overlay. Returns true when an overlay consumed Esc.
func handle_escape() -> bool:
	if not is_node_ready():
		return false
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui) and _interplanetary_ui.visible:
		if _interplanetary_ui.has_method("handle_escape"):
			_interplanetary_ui.handle_escape()
		else:
			_interplanetary_ui.visible = false
		return true
	if _r13 != null and _campaign_open and _r13.step_index_open:
		_r13.toggle_step_index()
		return true
	if has_node("ControlsPanel") and ($ControlsPanel as Control).visible:
		show_controls(false)
		return true
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui) and _tech_tree_ui.visible:
		if _tech_tree_ui.has_method("handle_escape"):
			_tech_tree_ui.handle_escape()
		else:
			_tech_tree_ui.visible = false
		return true
	if _campaign_open and _campaign_view != null and _campaign_view.visible:
		_close_campaign_view()
		return true
	if _builder != null and is_instance_valid(_builder) and _builder.visible:
		if _builder.has_method("handle_escape"):
			_builder.handle_escape()
		else:
			_builder.close_builder()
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
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui) and _interplanetary_ui.visible:
		return true
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui) and _tech_tree_ui.visible:
		return true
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
	_ensure_results_screen_built()
	$ResultsScreen.visible = true
	$PauseMenu.visible = false
	$TitleScreen.visible = false
	if has_node("ControlsPanel"):
		($ControlsPanel as Control).visible = false
	if settings_panel != null:
		settings_panel.visible = false
	_mc_open = false
	_campaign_open = false
	if _campaign_view != null:
		_campaign_view.visible = false
	if _mission_control != null:
		_mission_control.visible = false
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		_tech_tree_ui.visible = false
	if _builder != null and is_instance_valid(_builder):
		_builder.visible = false
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui):
		_interplanetary_ui.visible = false
	if title_scene != null and title_scene.has_method("set_active"):
		title_scene.set_active(false)
	var title_lbl: Label = $ResultsScreen/Panel/VBox/LblResultTitle
	var mission_lbl: Label = $ResultsScreen/Panel/VBox/LblResultMission
	var xp_lbl: Label = $ResultsScreen/Panel/VBox/LblResultXP
	var details_lbl: Label = $ResultsScreen/Panel/VBox/LblResultDetails
	title_lbl.text = "MISSION SUCCESS" if full_success else "MISSION FAILED"
	title_lbl.add_theme_color_override("font_color", InterfaceStyle.PHOSPHOR if full_success else InterfaceStyle.ALERT)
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
	_ladder_next_mission_id = str(step.get("focus_mission_id", "")) if _next_action in ["ladder_next", "ladder_back_campaign"] else ""
	if lbl_result_next != null:
		lbl_result_next.text = str(step.get("text", "Next step: retry this mission."))
	if btn_next_step != null:
		btn_next_step.text = str(step.get("button", "FLY AGAIN"))
		btn_next_step.set_meta("next_action", _next_action)
		btn_next_step.set_meta("primary", true)
	_apply_debrief_ui(full_success)
	# Round 7 outcome card + stats row (calm copy, no exclamation marks).
	var ship_state_now := str(_result_context.get("ship_state", ""))
	var orbit_profile := str(_result_context.get("flight_profile", "")) == "orbit"
	if lbl_outcome_tag != null:
		lbl_outcome_tag.text = "OUTCOME"
	if lbl_outcome_headline != null:
		if full_success:
			if orbit_profile and (ship_state_now == "STABLE_ORBIT" or ship_state_now == ""):
				lbl_outcome_headline.text = "Booster recovered. Starship in orbit."
			else:
				lbl_outcome_headline.text = "Both vehicles recovered."
		else:
			lbl_outcome_headline.text = "Mission incomplete."
	if outcome_card != null:
		var accent := InterfaceStyle.PHOSPHOR if full_success else InterfaceStyle.ALERT
		outcome_card.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.RAISED, accent, 12, 10.0, 1))
	if lbl_stat_time != null:
		lbl_stat_time.text = "TIME %.1f s" % elapsed
	if lbl_stat_booster != null:
		lbl_stat_booster.text = "BOOSTER OK" if b_success else "BOOSTER FAIL"
		lbl_stat_booster.add_theme_color_override("font_color", InterfaceStyle.PHOSPHOR if b_success else InterfaceStyle.ALERT)
	if lbl_stat_ship != null:
		lbl_stat_ship.text = "STARSHIP OK" if s_success else "STARSHIP FAIL"
		lbl_stat_ship.add_theme_color_override("font_color", InterfaceStyle.PHOSPHOR if s_success else InterfaceStyle.ALERT)
	if lbl_stat_best != null:
		var bb_now := float(record.get("best_booster_error", -1.0))
		var bs_now := float(record.get("best_ship_error", -1.0))
		if bb_now >= 0.0 or bs_now >= 0.0:
			lbl_stat_best.text = "BEST %.2f m" % maxf(maxf(bb_now, 0.0), maxf(bs_now, 0.0))
		else:
			lbl_stat_best.text = "BEST --"
	_refresh_result_primary_styles()
	_layout_responsive()
	if _r13 != null:
		_r13.refresh_results(full_success, elapsed, booster_fuel, ship_fuel, b_success, s_success)
	_ensure_round20_results()
	_start_results_sequence()

func _ensure_round20_results() -> void:
	# Round 22: the full-screen R3 Results is the only end-of-flight view.
	_ensure_round22_results()

func _ensure_round22_results() -> void:
	var screen := get_node_or_null("ResultsScreen") as Control
	if screen == null:
		return
	var legacy_panel := screen.get_node_or_null("Panel") as Control
	if legacy_panel != null:
		legacy_panel.visible = false
		_make_ui_inert(legacy_panel)
	if _r20_results != null and is_instance_valid(_r20_results):
		_r20_results.visible = false
		_make_ui_inert(_r20_results)
	if _r22_results == null or not is_instance_valid(_r22_results):
		_r22_results = load("res://scripts/ui_kit/aether_results.gd").new(self)
		_r22_results.name = "R22Results"
		_r22_results.z_index = 120
		screen.add_child(_r22_results)
		_r22_results.build()
	_r22_results.visible = true
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(844, 390)
	_r22_results.apply_layout(vp)
	_r22_results.refresh()

func _make_ui_inert(c: Node) -> void:
	if c is Control:
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(c as Control).focus_mode = Control.FOCUS_NONE
	for ch in c.get_children():
		_make_ui_inert(ch)

func _result_cause_line(full_success: bool, elapsed: float, b_success: bool, s_success: bool) -> String:
	if not full_success:
		var debrief_now: Dictionary = _result_context.get("failure_debrief", {}) if _result_context.get("failure_debrief", {}) is Dictionary else {}
		if not debrief_now.is_empty():
			return "%s — %s" % [str(debrief_now.get("title", "Flight failed")), str(debrief_now.get("sentence", ""))]
	if str(_result_context.get("flight_profile", "")) == "orbit":
		if full_success:
			if str(_result_context.get("ship_state", "STABLE_ORBIT")) == "STABLE_ORBIT":
				var mission_now := _selected_mission_safe()
				var alt_km := float(mission_now.get("orbit_altitude_km", 100.0))
				return "Booster SAFE_TOUCHDOWN on Platform A; Starship in a stable %.0f km orbit." % alt_km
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
		var mid := str(_result_context.get("mission_id", ""))
		var cur_step: int = _lazy_script("res://scripts/campaign_ladder.gd").step_number_for_mission(mid)
		if cur_step > 0:
			var next_step: Dictionary = _lazy_script("res://scripts/campaign_ladder.gd").get_step(cur_step + 1)
			if next_step.is_empty():
				return {
					"id": "ladder_back_campaign",
					"text": "Campaign complete. Return to Campaign and replay any step.",
					"button": "Back to Campaign",
					"focus_mission_id": mid,
				}
			var next_mid := str(next_step.get("mission_id", ""))
			var next_state: String = str(_lazy_script("res://scripts/progression.gd").step_state(next_mid))
			if next_state == _lazy_script("res://scripts/progression.gd").STEP_LOCKED or next_state == _lazy_script("res://scripts/progression.gd").STEP_FULL_GAME_LOCKED:
				return {
					"id": "ladder_back_campaign",
					"text": "Step %d complete. Return to Campaign for the next step." % cur_step,
					"button": "Back to Campaign",
					"focus_mission_id": next_mid,
				}
			return {
				"id": "ladder_next",
				"text": "Next step: Step %d — %s." % [int(next_step.get("step", 0)), str(next_step.get("title", ""))],
				"button": "Next: step %d — %s" % [int(next_step.get("step", 0)), str(next_step.get("title", ""))],
				"focus_mission_id": next_mid,
			}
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
		"retry_phase":
			var phase := str(btn_next_step.get_meta("retry_phase", _debrief_retry_phase)) if btn_next_step != null else _debrief_retry_phase
			$ResultsScreen.visible = false
			if is_instance_valid(game_manager) and game_manager.has_method("retry_from_phase"):
				game_manager.retry_from_phase(phase)
			else:
				_on_restart_pressed()
			_refresh_resume_cards()
		"ladder_next":
			_finish_flight_if_possible()
			if _ladder_next_mission_id != "":
				_navigate_to_ladder_mission(_ladder_next_mission_id)
		"ladder_back_campaign":
			_finish_flight_if_possible()
			show_title(true)
		"next_mission":
			_finish_flight_if_possible()
			if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
				game_manager.return_to_menu()
			else:
				$ResultsScreen.visible = false
				show_title(true)
			_open_hangar_2d()
		"stronger_rocket":
			_finish_flight_if_possible()
			$ResultsScreen.visible = false
			if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
				game_manager.return_to_menu()
			_open_hangar_2d()
		_:
			if is_instance_valid(game_manager) and _b(game_manager.get("results_active")):
				_on_restart_pressed()
			else:
				$ResultsScreen.visible = false
				show_title(true)
	_refresh_resume_cards()

# ---------------------------------------------------------------- setup

func _connect_signals() -> void:
	if btn_launch:
		btn_launch.pressed.connect(_on_title_build_pressed)
	if btn_controls_title:
		btn_controls_title.pressed.connect(func() -> void: show_help_article(load("res://scripts/help_content.gd").screen_article("title")))
	if btn_new:
		btn_new.pressed.connect(_on_new_pressed)
	if btn_campaign_title:
		btn_campaign_title.pressed.connect(_on_campaign_title_pressed)
	if btn_mission_control_title:
		btn_mission_control_title.pressed.connect(_open_mission_control)
	if btn_rocket_builder_title:
		btn_rocket_builder_title.pressed.connect(func() -> void: _open_hangar_2d())
	if btn_resume:
		btn_resume.pressed.connect(_on_resume_pressed)
	if btn_restart_pause:
		btn_restart_pause.pressed.connect(_on_retry_phase_pressed)
	if btn_settings:
		btn_settings.pressed.connect(_on_settings_pressed)
	if btn_controls_pause:
		btn_controls_pause.pressed.connect(func() -> void: show_help_article(load("res://scripts/help_content.gd").screen_article("hud")))
	if btn_pause_to_title:
		btn_pause_to_title.pressed.connect(_on_save_exit_pressed)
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
	if check_haptics:
		check_haptics.toggled.connect(_on_haptics_toggled)
	if btn_haptics_test:
		btn_haptics_test.pressed.connect(_on_haptics_test_pressed)
	if check_reduce_motion:
		check_reduce_motion.toggled.connect(_on_reduce_motion_toggled)
	if btn_tab_audio:
		btn_tab_audio.pressed.connect(_on_tab_pressed.bind("audio"))
	if btn_tab_video:
		btn_tab_video.pressed.connect(_on_tab_pressed.bind("video"))
	if btn_tab_controls:
		btn_tab_controls.pressed.connect(_on_tab_pressed.bind("controls"))
	if btn_tab_accessibility:
		btn_tab_accessibility.pressed.connect(_on_tab_pressed.bind("accessibility"))
	if btn_open_controls_from_settings:
		btn_open_controls_from_settings.pressed.connect(_on_open_controls_from_settings_pressed)

	if slider_master:
		slider_master.value_changed.connect(_on_master_changed)
	if slider_music:
		slider_music.value_changed.connect(_on_music_changed)
	if slider_sfx:
		slider_sfx.value_changed.connect(_on_sfx_changed)
	if check_mute:
		check_mute.toggled.connect(_on_mute_toggled)
	# Round 4: every static menu button plays a UI event through the audio layer.
	# Round 46: only buttons without their own sound handler use the generic map.
	# Dedicated handlers below already play exactly one sound per action.
	for b in [btn_launch, btn_controls_title, btn_mission_control_title, btn_rocket_builder_title, btn_resume, btn_restart_pause, btn_controls_pause, btn_pause_to_title, btn_close_controls, btn_restart_results, btn_results_mission_control, btn_results_title, btn_next_step]:
		if b != null:
			(b as Button).pressed.connect(_on_ui_button_pressed.bind(b))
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

func _ensure_tech_tree() -> void:
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		return
	_tech_tree_ui = load("res://scripts/tech_tree_ui.gd").new()
	_tech_tree_ui.name = "TechTreeUI"
	add_child(_tech_tree_ui)
	_tech_tree_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _tech_tree_ui.has_signal("closed") and not _tech_tree_ui.is_connected("closed", Callable(self, "_on_tech_tree_closed")):
		_tech_tree_ui.connect("closed", Callable(self, "_on_tech_tree_closed"))
	if _tech_tree_ui.has_signal("help_requested") and not _tech_tree_ui.is_connected("help_requested", Callable(self, "_on_tech_tree_help_requested")):
		_tech_tree_ui.connect("help_requested", Callable(self, "_on_tech_tree_help_requested"))

func _open_tech_tree() -> void:
	_ensure_tech_tree()
	if _tech_tree_ui == null:
		return
	if _tech_tree_ui.get_parent() == self:
		move_child(_tech_tree_ui, get_child_count() - 1)
	if _tech_tree_ui.has_method("open"):
		_tech_tree_ui.open()
	_layout_responsive()

func _on_tech_tree_closed() -> void:
	_refresh_all()
	if _builder != null and is_instance_valid(_builder) and _builder.visible and _builder.has_method("refresh_stats"):
		_builder.refresh_stats()
	_layout_responsive()

func _on_tech_tree_help_requested() -> void:
	show_help_article("tech_tree")

func _ensure_builder() -> void:
	if _builder != null and is_instance_valid(_builder):
		return
	_builder = (load("res://scenes/rocket_builder.tscn") as PackedScene).instantiate()
	if _builder == null:
		return
	_builder.name = "RocketBuilder"
	add_child(_builder)
	_builder.setup(game_manager)
	_builder.closed.connect(_on_builder_closed)
	if _builder.has_signal("tech_tree_requested") and not _builder.is_connected("tech_tree_requested", Callable(self, "_open_tech_tree")):
		_builder.connect("tech_tree_requested", Callable(self, "_open_tech_tree"))

# ---------------------------------------------------------------- button handlers

func _on_new_pressed() -> void:
	_play_ui("ui.tap")
	if is_instance_valid(game_manager) and game_manager.has_method("select_mission"):
		game_manager.select_mission(str(MissionCatalogScript.get_default_id()))
	_open_mission_control()

func _on_campaign_title_pressed() -> void:
	_play_ui("ui.tap")
	_open_mission_control()
	_open_campaign("")

func _on_campaign_mc_pressed() -> void:
	_play_ui("ui.tap")
	_open_campaign("")

## Round 37 step 5: shared ordered launch gates. Return {} when launch is valid.
func _current_launch_gate() -> Dictionary:
	if not is_instance_valid(game_manager) or not game_manager.has_method("start_mission"):
		return {"kind": "unavailable", "reason": ""}
	# Round 24: fleet full blocks the player launch, not building.
	if game_manager.has_method("get_fleet_launch_block_reason"):
		var fleet_block: String = str(game_manager.get_fleet_launch_block_reason())
		if fleet_block != "":
			return {"kind": "fleet", "reason": fleet_block}
	# Base launch guard (entitlement, incomplete stack, locked parts, TWR) first:
	# start_mission shows that calm reason and beat itself.
	if game_manager.has_method("get_launch_block_reason"):
		var base_block: String = str(game_manager.get_launch_block_reason())
		if base_block != "":
			return {"kind": "base", "reason": base_block}
	# Mission capability gate: block the Launch button when the rocket cannot
	# complete the selected mission, with the MissionDefs reason.
	if game_manager.has_method("get_mission_block_reason"):
		var mission_block: String = str(game_manager.get_mission_block_reason())
		if mission_block != "":
			return {"kind": "mission", "reason": mission_block}
	return {}

func _show_launch_gate_block(gate: Dictionary) -> void:
	var kind := str(gate.get("kind", ""))
	if kind == "unavailable":
		_hide_overlays_for_flight()
		return
	if kind == "base":
		game_manager.start_mission()
		return
	if kind == "fleet" or kind == "mission":
		show_launch_blocked(str(gate.get("reason", "")))
		var hud_node := _hud_node()
		if hud_node != null and hud_node.has_method("play_beat"):
			hud_node.play_beat("blocked")

## Round 39: the Title primary button (and the legacy Title launch hooks) open
## the hangar first. The Launch Sheet owns the actual launch step.
func _on_title_build_pressed() -> void:
	_open_hangar_2d()

func _ensure_hangar_2d() -> void:
	if _hangar_2d != null and is_instance_valid(_hangar_2d):
		return
	_hangar_2d = load("res://scripts/ui_kit/aether_hangar_2d.gd").new(self)
	_hangar_2d.name = "Hangar2D"
	add_child(_hangar_2d)
	_hangar_2d.closed.connect(_on_hangar_2d_closed)
	_hangar_2d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _saved_design_for_hangar():
	# Only a design the player saved in this save profile loads. A fresh profile
	# must start on the empty pad even when older legacy files exist on disk.
	var selected_name := str(_lazy_script("res://scripts/save_store.gd").get_selected_rocket_name()).strip_edges()
	var data: Dictionary = _lazy_script("res://scripts/save_store.gd").load_data()
	var raw_designs = data.get("designs", {})
	if not (raw_designs is Dictionary) or not (raw_designs as Dictionary).has(selected_name):
		return null
	var raw = (raw_designs as Dictionary)[selected_name]
	if not (raw is Dictionary):
		return null
	var row: Dictionary = raw
	if str(row.get("design_name", "")).strip_edges() != selected_name:
		return null
	var d = _lazy_script("res://scripts/rocket_design.gd").from_dict(row)
	if d.is_complete():
		return d
	return null

## Round 48: the only build screen before flight. A fresh profile opens an empty pad.
func _open_hangar_2d(target_id: String = "") -> void:
	_ensure_hangar_2d()
	if _hangar_2d == null or not is_instance_valid(_hangar_2d):
		return
	_cancel_deferred_hidden_prebuild("open_hangar_2d")
	_mc_open = false
	_campaign_open = false
	if _mission_control != null:
		_mission_control.visible = false
	if _campaign_view != null:
		_campaign_view.visible = false
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		_tech_tree_ui.visible = false
	if _builder != null and is_instance_valid(_builder):
		_builder.visible = false
	if _agency != null and is_instance_valid(_agency):
		_agency.visible = false
	$TitleScreen.visible = false
	$PauseMenu.visible = false
	$ResultsScreen.visible = false
	$ControlsPanel.visible = false
	if title_scene != null and title_scene.has_method("set_active"):
		title_scene.set_active(false)
	var hud := _hud_node()
	if hud != null and is_instance_valid(hud):
		hud.visible = false
	if _hangar_2d.get_parent() == self:
		move_child(_hangar_2d, get_child_count() - 1)
	var tid := target_id
	if tid == "" and is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission_id"):
		tid = str(_lazy_script("res://scripts/launch_plan.gd").world_for_mission(str(game_manager.get_selected_mission_id())))
	if tid == "":
		tid = "earth"
	var seed_design = _saved_design_for_hangar()
	_hangar_2d.open(seed_design, tid)
	_hangar_2d.apply_layout(get_viewport_rect().size if is_inside_tree() else Vector2(844, 390))
	_refresh_all()

func _on_hangar_2d_closed() -> void:
	show_title(true)
	_refresh_all()

func _play_part_place() -> void:
	_play_ui("hangar.place")

## Round 48: Flight Check Launch. Use the same ordered gates and loader as before.
## The exact design shown by the sheet is selected before the loader starts.
func launch_hangar_design(snapshot: Dictionary, mission_id: String) -> String:
	if not is_instance_valid(game_manager):
		return "The launch system is not ready."
	if not MissionCatalogScript.get_ids().has(mission_id):
		return "Pick a target before launching."
	var design = _lazy_script("res://scripts/rocket_design.gd").from_dict(snapshot)
	_last_hangar_launch_design = design.to_dict()
	# The loader spawns the one flight stack; skip the preview respawn here.
	game_manager.set_rocket_design(design, false)
	var selected_ok := false
	if game_manager.has_method("prepare_launch_selection"):
		selected_ok = bool(game_manager.prepare_launch_selection(mission_id))
	elif game_manager.has_method("select_mission"):
		selected_ok = bool(game_manager.select_mission(mission_id))
	if not selected_ok:
		return "This flight is not open yet. Pick another target."
	_mc_selected_mission_id = mission_id
	var gate := _current_launch_gate()
	if not gate.is_empty():
		return str(gate.get("reason", "This launch is blocked."))
	_lazy_script("res://scripts/save_store.gd").save_design(design)
	_last_hangar_launch_design = game_manager.get_rocket_design().to_dict()
	_play_ui("ui.tap")
	# Capture the hangar in the launch context before the loader hides it.
	_launch_context = _capture_launch_context()
	if _hangar_2d != null and is_instance_valid(_hangar_2d):
		_hangar_2d.visible = false
	_pending_sheet_mission = mission_id
	_start_launch_staged()
	return ""

func _ensure_launch_sheet() -> void:
	if _launch_sheet != null and is_instance_valid(_launch_sheet):
		return
	var ls_script = load("res://scripts/ui_kit/aether_launch_sheet.gd")
	if ls_script == null:
		return
	_launch_sheet = ls_script.new(self)
	if not _launch_sheet.build():
		_launch_sheet = null

## Open the one Launch Sheet with the world/mission selected.
## return_screen: title, campaign, mission_control or hangar (only for context).
func open_launch_sheet(mission_id: String = "", return_screen: String = "title") -> void:
	_ensure_hidden_screens_built()
	_ensure_launch_sheet()
	if _launch_sheet == null or not is_instance_valid(_launch_sheet):
		return
	clear_launch_blocked()
	if _launch_sheet.get_parent() == self:
		move_child(_launch_sheet, get_child_count() - 1)
	_launch_sheet.open(mission_id, return_screen)
	_layout_responsive()

func _close_launch_sheet() -> void:
	if _launch_sheet == null or not is_instance_valid(_launch_sheet):
		return
	_play_ui("ui.back")
	_launch_sheet.visible = false
	clear_launch_blocked()

## Round 39: the Launch Sheet's amber button. Re-checks the same gates; a block
## keeps the sheet open with the plain reason and one fix hint.
func _on_launch_sheet_launch() -> void:
	if _launch_sheet == null or not is_instance_valid(_launch_sheet):
		return
	if not is_instance_valid(game_manager):
		return
	var mid: String = str(_launch_sheet.selected_mission())
	if mid == "" or not MissionCatalogScript.get_ids().has(mid):
		return
	var mission: Dictionary = MissionCatalogScript.get_mission(mid)
	var design := _current_design_safe()
	var ev: Dictionary = _lazy_script("res://scripts/launch_plan.gd").evaluate(design, mid, str(mission.get("planet_id", "earth")))
	if not bool(ev.get("reachable", false)):
		_sheet_block(str(ev.get("reason", "Your rocket cannot reach this world.")), str(ev.get("fix_hint", "Change the rocket in the Hangar.")))
		return
	var selected_ok := false
	if game_manager.has_method("prepare_launch_selection"):
		selected_ok = bool(game_manager.prepare_launch_selection(mid))
	elif game_manager.has_method("select_mission"):
		selected_ok = bool(game_manager.select_mission(mid))
	if not selected_ok:
		_sheet_block("This flight is not open yet.", "Pick another world or finish earlier steps.")
		return
	_mc_selected_mission_id = mid
	_mc_planet_id = str(mission.get("planet_id", _mc_planet_id))
	var gate := _current_launch_gate()
	if not gate.is_empty():
		var kind := str(gate.get("kind", ""))
		var why := str(gate.get("reason", "This launch is blocked."))
		var fix: String = _lazy_script("res://scripts/launch_plan.gd").fix_hint(int(ev.get("code", 0)))
		if kind == "fleet":
			fix = "Land a craft or free a bay in Mission Control."
		elif kind == "mission":
			fix = _lazy_script("res://scripts/launch_plan.gd").fix_hint(int(ev.get("code", 0)))
		elif kind == "unavailable":
			why = "The launch system is not ready."
			fix = "Try again in a moment."
		_sheet_block(why, fix)
		return
	_play_ui("ui.tap")
	_launch_sheet.visible = false
	_pending_sheet_mission = mid
	_launch_context = {}
	_start_launch_staged()

func _sheet_block(reason: String, fix: String) -> void:
	if _launch_sheet != null and is_instance_valid(_launch_sheet) and _launch_sheet.visible:
		_launch_sheet.show_block(reason, fix)
	show_launch_blocked(reason)
	var hud_node := _hud_node()
	if hud_node != null and hud_node.has_method("play_beat"):
		hud_node.play_beat("blocked")

func _on_launch_pressed() -> void:
	# Round 39: every launch entry point opens the Launch Sheet for the current
	# mission/world. The sheet then runs the ordered gates on its amber button.
	var mid := ""
	if is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission_id"):
		mid = str(game_manager.get_selected_mission_id())
	var ret := "title"
	if _campaign_open:
		ret = "campaign"
	elif _mc_open:
		ret = "mission_control"
	open_launch_sheet(mid, ret)

func _start_launch_staged() -> void:
	if _launch_screen != null and is_instance_valid(_launch_screen):
		return
	LoadingTrace.mark("launch_click")
	var scr = load("res://scripts/loading_screen.gd").new()
	add_child(scr)
	scr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scr.z_index = 1000
	scr.present()
	scr.set_loading("Preparing launch", 0.0)
	_launch_screen = scr
	_launch_job_done = false
	# Round 37: capture the menu once, then stop drawing title, menus and world
	# behind the opaque loader. The loader is the last child and stays on top.
	_enter_launch_hidden_state()
	LoadingTrace.mark("loader_shown", {"visible": scr.visible, "z_index": scr.z_index, "title_visible": bool($TitleScreen.visible), "world_visible": _world_is_visible()})
	var jobs: Array = [
		{"id": "launch_audio", "label": "Preparing launch", "weight": 1.0, "start": Callable(self, "_launch_job_prepare"), "poll": Callable(self, "_launch_poll_done"), "retryable": true},
		{"id": "launch_world", "label": "Loading mission world", "weight": 2.0, "start": Callable(self, "_launch_job_world"), "poll": Callable(self, "_launch_poll_done"), "retryable": true},
		{"id": "launch_stack", "label": "Assembling rocket", "weight": 2.0, "start": Callable(self, "_launch_job_spawn"), "poll": Callable(self, "_launch_poll_done"), "retryable": true, "paint_once_wait": true},
		{"id": "launch_activate", "label": "Starting countdown", "weight": 1.0, "start": Callable(self, "_launch_job_activate"), "poll": Callable(self, "_launch_poll_done"), "retryable": true},
	]
	var runner = load("res://scripts/loading_runner.gd").new()
	add_child(runner)
	_launch_runner = runner
	runner.finished.connect(_on_launch_loading_finished.bind(scr, runner))
	scr.retry_requested.connect(_on_launch_retry.bind(scr, runner))
	# Round 37: paint the opaque loader once, then run all four jobs without
	# per-job frame waits. Boot keeps its existing staged behavior.
	runner.setup(scr, jobs, 30.0, true, false, true)
	runner.start()

func _launch_job_prepare() -> void:
	_launch_job_done = false
	if is_instance_valid(game_manager):
		if game_manager.has_method("start_mission_pre_audio"):
			game_manager.start_mission_pre_audio()
	_launch_job_done = true

func _launch_job_world() -> void:
	_launch_job_done = false
	var loader_visible: bool = _launch_screen != null and is_instance_valid(_launch_screen) and _launch_screen.visible
	LoadingTrace.mark("loader_before_world_prepare", {"loader_visible": loader_visible})
	if is_instance_valid(game_manager) and game_manager.has_method("start_mission_prepare_world"):
		game_manager.start_mission_prepare_world()
	_launch_job_done = true

func _launch_job_spawn() -> void:
	_launch_job_done = false
	var loader_visible: bool = _launch_screen != null and is_instance_valid(_launch_screen) and _launch_screen.visible
	LoadingTrace.mark("loader_before_stack_spawn", {"loader_visible": loader_visible})
	if is_instance_valid(game_manager) and game_manager.has_method("start_mission_spawn_stack"):
		game_manager.start_mission_spawn_stack()
	_launch_job_done = true

func _launch_job_activate() -> void:
	_launch_job_done = false
	if is_instance_valid(game_manager) and game_manager.has_method("start_mission_activate"):
		game_manager.start_mission_activate()
	_hide_overlays_for_flight()
	_launch_job_done = true

func _launch_poll_done() -> Dictionary:
	return {"done": _launch_job_done, "fraction": 1.0 if _launch_job_done else 0.0, "ok": true}

func _on_launch_loading_finished(ok: bool, scr: LoadingScreen, runner: LoadingRunner) -> void:
	if not is_instance_valid(scr):
		return
	if ok:
		LoadingTrace.mark("mission_ready", {
			"active": bool(game_manager.is_game_active) if is_instance_valid(game_manager) else false,
			"loader_process_waits": runner.process_wait_count if is_instance_valid(runner) else -1,
			"loader_post_draw_waits": runner.post_draw_wait_count if is_instance_valid(runner) else -1,
		})
		# Reveal the launched world before the opaque loader closes.
		_set_world_visible_for_menu(true)
		scr.visible = false
		scr.queue_free()
		if is_instance_valid(runner):
			runner.queue_free()
		if _launch_screen == scr:
			_launch_screen = null
		if _launch_runner == runner:
			_launch_runner = null
		_launch_context = {}
		await get_tree().process_frame
		# Round 37: mark the first frame drawn after the loader closes.
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		LoadingTrace.mark("flight_first_frame")
	else:
		# Failure and timeout: restore the menu under the error loader. Keep
		# the context so TRY AGAIN can relaunch from the same origin.
		var fail_reason := "launch_timeout" if str(runner.error_detail).contains("took too long") else "failed_launch"
		_restore_menu_after_launch(false, false, fail_reason)

func _on_launch_retry(scr: LoadingScreen, runner: LoadingRunner) -> void:
	var ctx: Dictionary = _launch_context.duplicate(true)
	_launch_screen = scr
	_launch_runner = runner
	_restore_menu_after_launch(true, true, "retry")
	_retry_launch_from_context.call_deferred(ctx)

func _retry_launch_from_context(ctx: Dictionary) -> void:
	var sheet_mid := str(ctx.get("launch_sheet_mission", ""))
	if sheet_mid != "":
		_relaunch_from_sheet(sheet_mid)
		return
	var step := int(ctx.get("campaign_step", 0))
	if step > 0 and _campaign_open:
		_on_campaign_card_pressed(step)
	else:
		_on_launch_pressed()

func _relaunch_from_sheet(mid: String) -> void:
	if _launch_sheet != null and is_instance_valid(_launch_sheet):
		_launch_sheet.visible = false
	_pending_sheet_mission = mid
	_launch_context = {}
	_start_launch_staged()

func _on_resume_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("toggle_pause"):
		game_manager.toggle_pause()

func _on_restart_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("restart_mission"):
		game_manager.restart_mission()

func _on_controls_pressed() -> void:
	show_help_article(load("res://scripts/help_content.gd").screen_article("hud"))

func _on_close_controls_pressed() -> void:
	show_controls(false)

func _on_pause_to_title_pressed() -> void:
	call_deferred("_on_save_exit_pressed")

func _finish_flight_if_possible() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("finish_flight"):
		game_manager.finish_flight()

func _on_save_exit_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("save_and_exit"):
		game_manager.save_and_exit()
	else:
		if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
			game_manager.return_to_menu()
		else:
			show_title(true)
	if has_node("PauseMenu"):
		$PauseMenu.visible = false
	if has_node("ResultsScreen"):
		$ResultsScreen.visible = false
	_refresh_resume_cards()

func _on_discard_flight_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("discard_flight"):
		game_manager.discard_flight()
	else:
		_lazy_script("res://scripts/save_store.gd").clear_flight_slot()
		if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
			game_manager.return_to_menu()
		else:
			show_title(true)
	if has_node("PauseMenu"):
		$PauseMenu.visible = false
	if has_node("ResultsScreen"):
		$ResultsScreen.visible = false
	_refresh_resume_cards()

func _on_retry_phase_pressed() -> void:
	var phase := ""
	if is_instance_valid(game_manager):
		if game_manager.has_method("get_active_phase_name"):
			phase = str(game_manager.get_active_phase_name())
		else:
			phase = str(game_manager.get("_active_phase_name"))
	if has_node("PauseMenu"):
		$PauseMenu.visible = false
	if has_node("ResultsScreen"):
		$ResultsScreen.visible = false
	if is_instance_valid(game_manager) and game_manager.has_method("retry_from_phase"):
		game_manager.retry_from_phase(phase)
	else:
		_on_restart_pressed()
	_refresh_resume_cards()

func _on_resume_flight_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("resume_saved_flight"):
		var ok: bool = game_manager.resume_saved_flight()
		if ok:
			_hide_overlays_for_flight()
		_refresh_resume_cards()

func _on_results_mission_control_pressed() -> void:
	_finish_flight_if_possible()
	if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
		game_manager.return_to_menu()
	else:
		$ResultsScreen.visible = false
		show_title(true)
	_open_hangar_2d()
	_refresh_resume_cards()

func _on_results_title_pressed() -> void:
	_finish_flight_if_possible()
	if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
		game_manager.return_to_menu()
	else:
		$ResultsScreen.visible = false
		show_title(true)
	_refresh_resume_cards()

## Round 20: the pause sheet lives in HUD layer 30. The legacy PauseMenu panel
## stays hidden; its buttons remain as action adapters for existing handlers.
func _ensure_round14_pause() -> void:
	var hud := _hud_node()
	if hud != null and hud.get("pause_sheet") != null:
		_r14_pause = hud.get("pause_sheet")
	var legacy_panel := get_node_or_null("PauseMenu/Panel") as Control
	if legacy_panel != null:
		legacy_panel.visible = false
	var sp := get_node_or_null("PauseMenu/SettingsPanel") as Control
	if sp != null:
		sp.z_index = 50
	if _r14_pause != null and _r14_pause.has_method("apply_layout"):
		_r14_pause.apply_layout(get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720))

func _setup_round14_pause_legacy() -> void:
	pass

func _ensure_round13_ui() -> void:
	var t0: int = Time.get_ticks_usec()
	if _r13 == null:
		_r13 = load("res://scripts/round13_ui.gd").new(self)
	_mark_boot_substep("r13_new", t0)
	if _mission_control != null:
		var t1: int = Time.get_ticks_usec()
		_r13.build_mission_control(_mission_control)
		_mark_boot_substep("r13_build_mc", t1)
	if _campaign_view != null:
		var t2: int = Time.get_ticks_usec()
		_r13.build_campaign(_campaign_view)
		_mark_boot_substep("r13_build_campaign", t2)
	var t3: int = Time.get_ticks_usec()
	_ensure_round22_campaign()
	_mark_boot_substep("r13_r22_campaign", t3)
	var t4: int = Time.get_ticks_usec()
	_r13.build_results()
	_mark_boot_substep("r13_build_results", t4)
	var t5: int = Time.get_ticks_usec()
	_ensure_round18_title()
	_mark_boot_substep("r13_r18_title", t5)
	_mark_boot_substep("r13_r21_mc", Time.get_ticks_usec())

func _ensure_round22_campaign() -> void:
	if _campaign_view == null:
		return
	if _r22_campaign == null or not is_instance_valid(_r22_campaign):
		_r22_campaign = load("res://scripts/ui_kit/aether_campaign.gd").new(self)
	if _r22_campaign.get_parent() == null:
		_r22_campaign.build()
	_r13.apply_tier(int(QualityTier.current_tier))
	_ensure_round14_pause()

## R1: new Title replaces the Round 13 panel/card Title only. R2/R3 screens keep
## their current R13/R14 look until their own rounds.
## Round 52: visible progress line under the title while the rest loads.
## Hidden on every tier once the game is ready, so the final title look is unchanged.
func _ensure_title_boot_overlay() -> void:
	if _title_boot_overlay != null and is_instance_valid(_title_boot_overlay):
		return
	var host := get_node_or_null("TitleScreen") as Control
	if host == null:
		return
	_title_boot_overlay = Panel.new()
	_title_boot_overlay.name = "TitleBootProgress"
	_title_boot_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.09, 0.92)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.14)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	_title_boot_overlay.add_theme_stylebox_override("panel", sb)
	_title_boot_overlay.anchor_left = 0.5
	_title_boot_overlay.anchor_right = 0.5
	_title_boot_overlay.anchor_top = 1.0
	_title_boot_overlay.anchor_bottom = 1.0
	_title_boot_overlay.offset_left = -180.0
	_title_boot_overlay.offset_right = 180.0
	_title_boot_overlay.offset_top = -62.0
	_title_boot_overlay.offset_bottom = -14.0
	host.add_child(_title_boot_overlay)
	_title_boot_label = _make_label("Preparing flight systems", 12, TEXT_MAIN)
	_title_boot_label.name = "TitleBootLabel"
	_title_boot_label.position = Vector2(12.0, 4.0)
	_title_boot_label.size = Vector2(336.0, 20.0)
	_title_boot_overlay.add_child(_title_boot_label)
	var track := ColorRect.new()
	track.name = "TitleBootTrack"
	track.color = Color(0.18, 0.24, 0.31, 1.0)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.position = Vector2(12.0, 28.0)
	track.size = Vector2(336.0, 4.0)
	_title_boot_overlay.add_child(track)
	_title_boot_fill = ColorRect.new()
	_title_boot_fill.name = "TitleBootFill"
	_title_boot_fill.color = ACCENT_CYAN
	_title_boot_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_boot_fill.position = Vector2(0.0, 0.0)
	_title_boot_fill.size = Vector2(0.0, 4.0)
	track.add_child(_title_boot_fill)

func _apply_title_boot_buttons() -> void:
	if not _title_boot_loading:
		if btn_launch != null:
			btn_launch.disabled = false
		if btn_resume != null:
			btn_resume.disabled = false
		for b in [btn_campaign_title, btn_mission_control_title, btn_rocket_builder_title]:
			if b != null:
				b.disabled = false
		if _r18_title != null and _r18_title.root != null:
			var free_done := _r18_title.root.find_child("BtnFreeFlightTitle", true, false) as Button
			if free_done != null:
				free_done.disabled = false
		return
	if btn_launch != null:
		btn_launch.disabled = not _title_boot_hangar_ready
	if btn_resume != null:
		btn_resume.disabled = not _title_boot_game_ready
	for b in [btn_campaign_title, btn_mission_control_title, btn_rocket_builder_title]:
		if b != null:
			b.disabled = not _title_boot_game_ready
	if _r18_title != null and _r18_title.root != null:
		var free_btn := _r18_title.root.find_child("BtnFreeFlightTitle", true, false) as Button
		if free_btn != null:
			free_btn.disabled = not _title_boot_hangar_ready

func set_title_boot_progress(label: String, fraction: float, hangar_ready: bool, game_ready: bool) -> void:
	_title_boot_loading = not game_ready
	_title_boot_hangar_ready = hangar_ready
	_title_boot_game_ready = game_ready
	_ensure_title_boot_overlay()
	if _title_boot_overlay == null:
		return
	_title_boot_overlay.visible = not game_ready
	if _title_boot_label != null:
		_title_boot_label.text = "%s  %d%%" % [label, int(round(clampf(fraction, 0.0, 1.0) * 100.0))]
	if _title_boot_fill != null:
		_title_boot_fill.size = Vector2(336.0 * clampf(fraction, 0.0, 1.0), 4.0)
	_apply_title_boot_buttons()
	if game_ready and _r18_title != null and _r18_title.has_method("refresh"):
		_r18_title.refresh()
	_refresh_launch_button_visual()

func _ensure_round18_title() -> void:
	if _r18_title == null:
		_r18_title = _lazy_script("res://scripts/round18_title.gd").new(self)
	if _r18_title.root == null:
		_r18_title.build()

func _ensure_round21_mc() -> void:
	if _r21_mc == null:
		var mc_script = load("res://scripts/ui_kit/aether_mission_control.gd")
		if mc_script == null:
			return
		_r21_mc = mc_script.new(self)
	if _r21_mc.get_parent() == null:
		_r21_mc.build()

func _ensure_round12_ui() -> void:
	var title_box := get_node_or_null("TitleScreen/Panel/VBox") as VBoxContainer
	if title_box != null and _resume_btn_title == null:
		var rb := _make_button("BtnResumeFlightTitle", "Resume flight", 0.0, 88.0)
		_style_muted_button(rb)
		rb.add_theme_font_size_override("font_size", 13)
		rb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.visible = false
		rb.pressed.connect(_on_resume_flight_pressed)
		title_box.add_child(rb)
		if btn_launch != null:
			title_box.move_child(rb, btn_launch.get_index())
		else:
			title_box.move_child(rb, mini(3, title_box.get_child_count() - 1))
		_resume_btn_title = rb
	if _mission_control != null and _resume_btn_mc == null:
		var right := _mission_control.find_child("RightColumn", true, false) as VBoxContainer
		if right != null:
			var mb := _make_button("BtnResumeFlightMC", "Resume flight", 0.0, 88.0)
			_style_muted_button(mb)
			mb.add_theme_font_size_override("font_size", 13)
			mb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mb.visible = false
			mb.pressed.connect(_on_resume_flight_pressed)
			right.add_child(mb)
			right.move_child(mb, 1)
			_resume_btn_mc = mb
	var pvbox := get_node_or_null("PauseMenu/Panel/VBox") as VBoxContainer
	if pvbox != null and _btn_retry_phase_row == null and btn_restart_pause != null and btn_pause_to_title != null:
		var row := HBoxContainer.new()
		row.name = "PauseSafetyRow"
		row.add_theme_constant_override("separation", 6)
		var idx := btn_restart_pause.get_index()
		pvbox.remove_child(btn_restart_pause)
		pvbox.remove_child(btn_pause_to_title)
		btn_restart_pause.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_pause_to_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_restart_pause.custom_minimum_size = Vector2(0.0, 88.0)
		btn_pause_to_title.custom_minimum_size = Vector2(0.0, 88.0)
		btn_restart_pause.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn_pause_to_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn_pause_to_title.text = "Save and exit"
		row.add_child(btn_restart_pause)
		row.add_child(btn_pause_to_title)
		pvbox.add_child(row)
		pvbox.move_child(row, idx)
		_btn_retry_phase_row = btn_restart_pause
	_update_pause_safety_buttons()
	var rvbox := get_node_or_null("ResultsScreen/Panel/VBox") as VBoxContainer
	if rvbox != null and _lbl_debrief_numbers == null:
		_lbl_debrief_numbers = _make_label("", 13, InterfaceStyle.IVORY)
		_lbl_debrief_numbers.name = "LblDebriefNumbers"
		_lbl_debrief_numbers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lbl_debrief_numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl_debrief_numbers.visible = false
		rvbox.add_child(_lbl_debrief_numbers)
		_lbl_debrief_hint = _make_label("", 13, InterfaceStyle.SAND)
		_lbl_debrief_hint.name = "LblDebriefHint"
		_lbl_debrief_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lbl_debrief_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl_debrief_hint.visible = false
		rvbox.add_child(_lbl_debrief_hint)
		_lbl_debrief_offer = _make_label("", 13, InterfaceStyle.SKY)
		_lbl_debrief_offer.name = "LblDebriefOffer"
		_lbl_debrief_offer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lbl_debrief_offer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl_debrief_offer.visible = false
		rvbox.add_child(_lbl_debrief_offer)
		_btn_offer_assist = _make_button("BtnOfferAssist", "USE AUTOPILOT", 0.0, 88.0)
		_style_muted_button(_btn_offer_assist)
		_btn_offer_assist.add_theme_font_size_override("font_size", 13)
		_btn_offer_assist.visible = false
		_btn_offer_assist.pressed.connect(_on_offer_assist_pressed)
		rvbox.add_child(_btn_offer_assist)
		var nav := get_node_or_null("ResultsScreen/Panel/VBox/ResultNav") as Control
		if nav != null:
			var target_idx := mini(nav.get_index(), rvbox.get_child_count() - 1)
			rvbox.move_child(_lbl_debrief_numbers, target_idx)
			rvbox.move_child(_lbl_debrief_hint, target_idx + 1)
			rvbox.move_child(_lbl_debrief_offer, target_idx + 2)
			rvbox.move_child(_btn_offer_assist, target_idx + 3)

func _phase_label(phase: String) -> String:
	var txt := phase.replace("_", " ").strip_edges()
	return txt if txt != "" else "launch"

func _update_pause_safety_buttons() -> void:
	if _btn_retry_phase_row == null:
		return
	var phase := "launch"
	if is_instance_valid(game_manager):
		if game_manager.has_method("get_active_phase_name"):
			phase = str(game_manager.get_active_phase_name())
		elif game_manager.get("_active_phase_name") != null:
			phase = str(game_manager.get("_active_phase_name"))
	_btn_retry_phase_row.text = "Retry from %s" % _phase_label(phase)
	if btn_pause_to_title != null:
		btn_pause_to_title.text = "Save and exit"

func _resume_card_text() -> String:
	var slot: Dictionary = _lazy_script("res://scripts/save_store.gd").get_flight_slot()
	if slot.is_empty():
		return ""
	var snap: Dictionary = slot.get("snapshot", {}) if slot.get("snapshot", {}) is Dictionary else {}
	if not snap.is_empty():
		var txt := str(load("res://scripts/flight_snapshot.gd").header_text(snap))
		if txt.strip_edges() != "":
			return txt
	return str(_lazy_script("res://scripts/save_store.gd").resume_header_text())

func _refresh_resume_cards() -> void:
	if not is_node_ready():
		return
	var txt := _resume_card_text()
	var has_slot := txt != ""
	for rb in [_resume_btn_title, _resume_btn_mc]:
		if rb != null:
			rb.text = txt if has_slot else ""
			rb.visible = has_slot
			rb.set_meta("resume_text", txt)
			rb.set_meta("slot_present", has_slot)
	_layout_responsive()
	if _r13 != null:
		_r13.title_resume_became_visible()
	if _r18_title != null:
		_r18_title.refresh()

func _apply_debrief_ui(full_success: bool) -> void:
	var debrief: Dictionary = _result_context.get("failure_debrief", {}) if _result_context.get("failure_debrief", {}) is Dictionary else {}
	var has_debrief: bool = not full_success and not debrief.is_empty()
	_debrief_retry_phase = ""
	if _lbl_debrief_numbers != null:
		_lbl_debrief_numbers.visible = has_debrief
		if has_debrief:
			var nums: Array = debrief.get("numbers", []) if debrief.get("numbers", []) is Array else []
			var parts: Array = []
			for n in nums:
				parts.append(str(n))
			_lbl_debrief_numbers.text = "  ·  ".join(parts)
	if _lbl_debrief_hint != null:
		_lbl_debrief_hint.visible = has_debrief and str(debrief.get("hint", "")) != ""
		if has_debrief:
			_lbl_debrief_hint.text = "Hint: %s" % str(debrief.get("hint", ""))
	var offer: Dictionary = debrief.get("offer", {}) if debrief.get("offer", {}) is Dictionary else {}
	if _lbl_debrief_offer != null:
		_lbl_debrief_offer.visible = has_debrief and not offer.is_empty()
		if has_debrief and not offer.is_empty():
			_lbl_debrief_offer.text = "%s: %s" % [str(offer.get("label", "Offer")), str(offer.get("text", ""))]
	if _btn_offer_assist != null:
		var can_assist: bool = has_debrief and not offer.is_empty() and str(offer.get("kind", "")) == "assist"
		_btn_offer_assist.visible = can_assist
		_btn_offer_assist.set_meta("offer_kind", str(offer.get("kind", "")) if not offer.is_empty() else "")
	if btn_next_step != null:
		if has_debrief:
			var phase := str(debrief.get("phase", ""))
			if phase == "":
				phase = str(_result_context.get("failure_phase", ""))
			if phase == "":
				phase = "launch"
			_debrief_retry_phase = phase
			var label := _phase_label(phase)
			_next_action = "retry_phase"
			_ladder_next_mission_id = ""
			btn_next_step.text = "Retry from %s" % label
			btn_next_step.set_meta("next_action", "retry_phase")
			btn_next_step.set_meta("retry_phase", phase)
			btn_next_step.set_meta("primary", true)
			btn_next_step.custom_minimum_size = Vector2(btn_next_step.custom_minimum_size.x, 88.0)
			if lbl_result_next != null:
				lbl_result_next.text = "Retry from %s, or retry from launch." % label
		else:
			btn_next_step.set_meta("retry_phase", "")
			btn_next_step.custom_minimum_size = Vector2(btn_next_step.custom_minimum_size.x, 48.0)
	if btn_restart_results != null:
		if has_debrief:
			btn_restart_results.text = "Retry from launch"
			btn_restart_results.custom_minimum_size = Vector2(btn_restart_results.custom_minimum_size.x, 88.0)
		else:
			btn_restart_results.text = "FLY AGAIN"
			btn_restart_results.custom_minimum_size = Vector2(btn_restart_results.custom_minimum_size.x, 44.0)
	_layout_responsive()

func _on_offer_assist_pressed() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("accept_assist_offer"):
		game_manager.accept_assist_offer()
	if _lbl_debrief_offer != null:
		_lbl_debrief_offer.text = "Autopilot assist will fly the next retry."
	if _btn_offer_assist != null:
		_btn_offer_assist.visible = false

# ---------------------------------------------------------------- builder

func _open_builder(return_screen: String) -> void:
	# Legacy 2D Builder and Hangar stay available from a test flag and from
	# the Advanced OLD BUILDER button in the 3D editor.
	_builder_return_screen = return_screen
	_ensure_builder()
	if _builder == null:
		return
	if _builder.get_parent() == self:
		move_child(_builder, get_child_count() - 1)
	_builder.open_builder()

func _legacy_builder_flag() -> bool:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for a in args:
		if str(a) == "--legacy-builder=1" or str(a) == "--legacy-builder":
			return true
	return false

func _ensure_hangar_editor() -> void:
	if _hangar_editor != null and is_instance_valid(_hangar_editor):
		return
	var he_script = load("res://scripts/hangar_editor.gd")
	if he_script == null:
		return
	_hangar_editor = he_script.new()
	_hangar_editor.name = "HangarEditorRoot"
	add_child(_hangar_editor)
	_hangar_editor.setup(game_manager if is_instance_valid(game_manager) else null)
	_hangar_editor.closed.connect(_on_builder_closed)
	_hangar_editor.legacy_builder_requested.connect(func() -> void:
		if _hangar_editor != null:
			_hangar_editor.visible = false
		_open_builder(_builder_return_screen))

## Round 34: one Agency scene hosts the one existing HangarEditor and HangarScene.
func _ensure_agency() -> void:
	if _agency != null and is_instance_valid(_agency):
		return
	_ensure_hangar_editor()
	if _hangar_editor == null:
		return
	_agency = (load("res://scenes/space_agency.tscn") as PackedScene).instantiate() as Control
	if _agency == null:
		return
	_agency.name = "SpaceAgency"
	add_child(_agency)
	_agency.setup(_hangar_editor, game_manager if is_instance_valid(game_manager) else null, Callable(self, "_on_agency_launch_handoff"))

func _agency_step_for_context(return_screen: String = "") -> int:
	if _campaign_open and _campaign_focus_mission_id != "":
		var st_c: Dictionary = _lazy_script("res://scripts/campaign_ladder.gd").get_step_by_mission(_campaign_focus_mission_id)
		if not st_c.is_empty():
			return int(st_c.get("step", 0))
	if is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission_id"):
		var st_s: Dictionary = _lazy_script("res://scripts/campaign_ladder.gd").get_step_by_mission(str(game_manager.get_selected_mission_id()))
		if not st_s.is_empty():
			return int(st_s.get("step", 0))
	var summary: Dictionary = _lazy_script("res://scripts/progression.gd").campaign_summary()
	var st_n: Dictionary = _lazy_script("res://scripts/campaign_ladder.gd").get_step_by_mission(str(summary.get("next_mission_id", "")))
	if not st_n.is_empty():
		return int(st_n.get("step", 0))
	return 0

func _open_editor(return_screen: String) -> void:
	if _legacy_builder_flag():
		_open_builder(return_screen)
		return
	_builder_return_screen = return_screen
	var focus_step: int = _agency_step_for_context(return_screen)
	_ensure_agency()
	if _agency == null:
		return
	if _agency.get_parent() == self:
		move_child(_agency, get_child_count() - 1)
	_agency.enter_agency(return_screen, focus_step)

func _on_agency_launch_handoff(step_num: int) -> void:
	# Launch goes through the same gates and preflight as today. Interplanetary
	# campaign steps keep their existing plan-preview path, never a fake flight.
	var st: Dictionary = _lazy_script("res://scripts/campaign_ladder.gd").get_step(step_num)
	if not st.is_empty() and bool(st.get("interplanetary", false)):
		_on_campaign_card_pressed(step_num)
		return
	var mid_h := ""
	if not st.is_empty():
		var smid := str(st.get("mission_id", ""))
		if MissionCatalogScript.get_ids().has(smid):
			mid_h = smid
	if mid_h == "" and is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission_id"):
		mid_h = str(game_manager.get_selected_mission_id())
	open_launch_sheet(mid_h, "hangar")

func _finish_agency_handoff_launch() -> void:
	_on_launch_pressed()
	if _launch_screen == null and is_instance_valid(game_manager) and not bool(game_manager.is_game_active):
		if game_manager.has_method("ensure_selected_preview"):
			game_manager.ensure_selected_preview()
		_refresh_all()

func open_legacy_builder(return_screen: String = "title") -> void:
	_open_builder(return_screen)

func _ensure_interplanetary() -> void:
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui):
		return
	_interplanetary_ui = load("res://scripts/interplanetary_ui.gd").new()
	_interplanetary_ui.name = "InterplanetaryUI"
	add_child(_interplanetary_ui)
	_interplanetary_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if is_instance_valid(game_manager):
		_interplanetary_ui.set("game_manager", game_manager)
	if _interplanetary_ui.has_signal("closed") and not _interplanetary_ui.is_connected("closed", Callable(self, "_on_interplanetary_closed")):
		_interplanetary_ui.connect("closed", Callable(self, "_on_interplanetary_closed"))
	if _interplanetary_ui.has_signal("back_to_campaign_requested") and not _interplanetary_ui.is_connected("back_to_campaign_requested", Callable(self, "_on_interplanetary_back_to_campaign")):
		_interplanetary_ui.connect("back_to_campaign_requested", Callable(self, "_on_interplanetary_back_to_campaign"))

func _open_interplanetary(mission_id: String = "I01") -> void:
	_ensure_interplanetary()
	if _interplanetary_ui == null:
		return
	if _interplanetary_ui.get_parent() == self:
		move_child(_interplanetary_ui, get_child_count() - 1)
	_interplanetary_ui.set("game_manager", game_manager if is_instance_valid(game_manager) else null)
	if _interplanetary_ui.has_method("open"):
		_interplanetary_ui.open(mission_id)

func open_interplanetary(mission_id: String = "I01") -> void:
	_open_interplanetary(mission_id)

func open_campaign(focus_mission_id: String = "") -> void:
	_open_mission_control()
	_open_campaign(focus_mission_id)

func open_tech_tree() -> void:
	_open_tech_tree()

func is_campaign_open() -> bool:
	return _campaign_open and _campaign_view != null and _campaign_view.visible

func get_campaign_view() -> Control:
	return _campaign_view

func get_tech_tree_ui() -> Control:
	return _tech_tree_ui

func _open_interplanetary_preview(mission_id: String) -> void:
	_ensure_interplanetary()
	if _interplanetary_ui == null:
		return
	if _interplanetary_ui.get_parent() == self:
		move_child(_interplanetary_ui, get_child_count() - 1)
	_interplanetary_ui.set("game_manager", game_manager if is_instance_valid(game_manager) else null)
	if _interplanetary_ui.has_method("open_mission_preview"):
		_interplanetary_ui.open_mission_preview(mission_id)
	elif _interplanetary_ui.has_method("open"):
		_interplanetary_ui.open(mission_id)

func _on_interplanetary_back_to_campaign(mission_id: String) -> void:
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui):
		_interplanetary_ui.visible = false
	if is_instance_valid(game_manager) and _b(game_manager.get("results_active")) and game_manager.has_method("return_to_menu"):
		game_manager.return_to_menu()
	_open_mission_control()
	_open_campaign(str(mission_id))

func _on_interplanetary_closed() -> void:
	_refresh_all()
	if _campaign_open:
		_layout_responsive()

func _on_builder_closed() -> void:
	if _agency != null and is_instance_valid(_agency):
		_agency.close_for_launch()
	_refresh_all()
	if title_scene != null and title_scene.has_method("set_active"):
		title_scene.set_active(true)
	# Esc/close returns to the screen that opened the builder.
	if _builder_return_screen == "mission_control" and _mission_control != null:
		_mc_open = true
		_mission_control.visible = true
		$TitleScreen.visible = false
		var hud := _hud_node()
		if hud != null and is_instance_valid(hud):
			hud.visible = false
		_refresh_mission_control()
	elif _builder_return_screen == "campaign":
		show_title(true)
		_open_mission_control()
		_open_campaign(_campaign_focus_mission_id)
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
	bg.color = Color(0.039, 0.035, 0.031, 0.32)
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
	InterfaceStyle.apply_glass(panel, 18, 16.0)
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
	var title := _make_label("MISSION CONTROL", 24, InterfaceStyle.IVORY)
	title.name = "LblTitle"
	InterfaceStyle.style_label(title, "display_m", InterfaceStyle.IVORY)
	header.add_child(title)
	_lbl_active_summary = _make_label("", 14, InterfaceStyle.SKY)
	_lbl_active_summary.name = "LblActiveSummary"
	_lbl_active_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_active_summary.clip_text = true
	_lbl_active_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_lbl_active_summary)
	_lbl_mc_progress = _make_label("", 12, InterfaceStyle.MUTED)
	_lbl_mc_progress.name = "LblProgress"
	_lbl_mc_progress.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_lbl_mc_progress)
	var btn_help_mc := _make_button("BtnMissionControlHelp", "?", 44.0, 44.0)
	_style_muted_button(btn_help_mc)
	btn_help_mc.pressed.connect(func() -> void: show_help_article(load("res://scripts/help_content.gd").screen_article("mission_control")))
	header.add_child(btn_help_mc)
	var btn_back := _make_button("BtnMissionControlBack", "BACK", 120.0, 44.0)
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
	map_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 10.0, 1))
	left.add_child(map_panel)
	var map_vbox := VBoxContainer.new()
	map_vbox.name = "MapVBox"
	map_vbox.add_theme_constant_override("separation", 5)
	map_panel.add_child(map_vbox)
	var map_title := _make_label("SOLAR SYSTEM", 11, InterfaceStyle.SKY)
	InterfaceStyle.style_label(map_title, "label_sm", InterfaceStyle.SKY)
	map_vbox.add_child(map_title)
	var grid := GridContainer.new()
	grid.name = "PlanetGrid"
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	map_vbox.add_child(grid)
	for planet_id in _lazy_script("res://scripts/planet_catalog.gd").get_ids():
		var planet: Dictionary = _lazy_script("res://scripts/planet_catalog.gd").get_planet(str(planet_id))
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
	var map_hint := _make_label("", 10, InterfaceStyle.MUTED)
	map_hint.name = "LblMapHint"
	map_vbox.add_child(map_hint)

	var detail_panel := PanelContainer.new()
	detail_panel.name = "PlanetDetailPanel"
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 10.0, 1))
	left.add_child(detail_panel)
	var detail_vbox := VBoxContainer.new()
	detail_vbox.name = "PlanetDetailVBox"
	detail_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_vbox.add_theme_constant_override("separation", 5)
	detail_panel.add_child(detail_vbox)
	_lbl_planet_name = _make_label("", 24, InterfaceStyle.IVORY)
	_lbl_planet_name.name = "LblPlanetName"
	InterfaceStyle.style_label(_lbl_planet_name, "display_m", InterfaceStyle.IVORY)
	detail_vbox.add_child(_lbl_planet_name)
	_lbl_planet_line = _make_label("", 14, InterfaceStyle.IVORY)
	_lbl_planet_line.name = "LblPlanetLine"
	_lbl_planet_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_line.custom_minimum_size = Vector2(386.0, 0.0)
	detail_vbox.add_child(_lbl_planet_line)
	_btn_planet_facts = _make_button("BtnPlanetFacts", "PLANET FACTS ▾", 0.0, 44.0)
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
	_lbl_planet_subtitle = _make_label("", 13, InterfaceStyle.SKY)
	_lbl_planet_subtitle.name = "LblPlanetSubtitle"
	_lbl_planet_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_subtitle.custom_minimum_size = Vector2(386.0, 0.0)
	_planet_facts_panel.add_child(_lbl_planet_subtitle)
	_lbl_planet_stats = _make_label("", 13, InterfaceStyle.IVORY)
	_lbl_planet_stats.name = "LblPlanetStats"
	_lbl_planet_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_stats.custom_minimum_size = Vector2(386.0, 0.0)
	_planet_facts_panel.add_child(_lbl_planet_stats)
	_lbl_planet_desc = _make_label("", 13, InterfaceStyle.SAND)
	_lbl_planet_desc.name = "LblPlanetDescription"
	_lbl_planet_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_desc.custom_minimum_size = Vector2(386.0, 0.0)
	_planet_facts_panel.add_child(_lbl_planet_desc)
	_lbl_planet_facts = _make_label("", 13, InterfaceStyle.SAND)
	_lbl_planet_facts.name = "LblPlanetFacts"
	_lbl_planet_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_planet_facts.custom_minimum_size = Vector2(386.0, 0.0)
	_planet_facts_panel.add_child(_lbl_planet_facts)

	var right := VBoxContainer.new()
	right.name = "RightColumn"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)

	var active_card := PanelContainer.new()
	active_card.name = "ActiveMissionCard"
	active_card.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.RAISED, InterfaceStyle.SOLAR, 12, 10.0, 1))
	right.add_child(active_card)
	var active_vbox := VBoxContainer.new()
	active_vbox.name = "ActiveVBox"
	active_vbox.add_theme_constant_override("separation", 2)
	active_card.add_child(active_vbox)
	var active_tag := _make_label("ACTIVE MISSION", 11, InterfaceStyle.SOLAR)
	active_tag.name = "LblActiveTag"
	InterfaceStyle.style_label(active_tag, "label_sm", InterfaceStyle.SOLAR)
	active_vbox.add_child(active_tag)
	_lbl_active_target = _make_label("", 13, InterfaceStyle.IVORY)
	_lbl_active_target.name = "LblActiveTarget"
	active_vbox.add_child(_lbl_active_target)
	_lbl_active_vehicle = _make_label("", 13, InterfaceStyle.SAND)
	_lbl_active_vehicle.name = "LblActiveVehicle"
	active_vbox.add_child(_lbl_active_vehicle)
	_lbl_active_best = _make_label("", 13, InterfaceStyle.SAND)
	_lbl_active_best.name = "LblActiveBest"
	active_vbox.add_child(_lbl_active_best)
	_lbl_active_locked = _make_label("", 13, InterfaceStyle.PHOSPHOR)
	_lbl_active_locked.name = "LblActiveLocked"
	active_vbox.add_child(_lbl_active_locked)

	var missions_panel := PanelContainer.new()
	missions_panel.name = "MissionsPanel"
	missions_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	missions_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 10.0, 1))
	right.add_child(missions_panel)
	var missions_vbox := VBoxContainer.new()
	missions_vbox.name = "MissionsVBox"
	missions_vbox.add_theme_constant_override("separation", 5)
	missions_panel.add_child(missions_vbox)
	_lbl_missions_header = _make_label("MISSIONS", 12, InterfaceStyle.SKY)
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
	compat_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 10.0, 1))
	right.add_child(compat_panel)
	var compat_vbox := VBoxContainer.new()
	compat_vbox.name = "RocketVBox"
	compat_vbox.add_theme_constant_override("separation", 4)
	compat_panel.add_child(compat_vbox)
	var compat_title := _make_label("ROCKET COMPATIBILITY", 11, InterfaceStyle.SKY)
	InterfaceStyle.style_label(compat_title, "label_sm", InterfaceStyle.SKY)
	compat_vbox.add_child(compat_title)
	_lbl_rocket_compat = _make_label("", 13, InterfaceStyle.SAND)
	_lbl_rocket_compat.name = "LblRocketCompat"
	_lbl_rocket_compat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_rocket_compat.custom_minimum_size = Vector2(0.0, 46.0)
	compat_vbox.add_child(_lbl_rocket_compat)

	_lbl_launch_blocked_mc = _make_label("", 13, InterfaceStyle.ALERT)
	_lbl_launch_blocked_mc.name = "LblLaunchBlockedMC"
	_lbl_launch_blocked_mc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_launch_blocked_mc.visible = false
	right.add_child(_lbl_launch_blocked_mc)

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 4)
	right.add_child(actions)
	# Build Rocket is a muted secondary button; launch is the only bright one.
	var btn_build := _make_button("BtnBuildRocket", "BUILDER", 88.0, 48.0)
	btn_build.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_build.add_theme_font_size_override("font_size", 11)
	btn_build.pressed.connect(func() -> void: _open_editor("mission_control"))
	_style_muted_button(btn_build)
	actions.add_child(btn_build)
	var btn_launch := _make_button("BtnLaunchSelected", "FLY", 88.0, 48.0)
	btn_launch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_launch.add_theme_font_size_override("font_size", 17)
	_apply_primary_button(btn_launch)
	btn_launch.pressed.connect(_on_launch_pressed)
	actions.add_child(btn_launch)
	var btn_interplanetary := _make_button("BtnInterplanetary", "FLEET", 88.0, 48.0)
	btn_interplanetary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_interplanetary.add_theme_font_size_override("font_size", 11)
	btn_interplanetary.pressed.connect(func() -> void: _open_interplanetary("I01"))
	_style_muted_button(btn_interplanetary)
	actions.add_child(btn_interplanetary)
	var btn_campaign_mc := _make_button("BtnCampaignMC", "CAMPAIGN", 88.0, 48.0)
	btn_campaign_mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_campaign_mc.add_theme_font_size_override("font_size", 11)
	btn_campaign_mc.pressed.connect(_on_campaign_mc_pressed)
	_style_muted_button(btn_campaign_mc)
	actions.add_child(btn_campaign_mc)
	var btn_tech_tree_mc := _make_button("BtnTechTreeMC", "TREE", 88.0, 48.0)
	btn_tech_tree_mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tech_tree_mc.add_theme_font_size_override("font_size", 11)
	btn_tech_tree_mc.pressed.connect(_open_tech_tree)
	_style_muted_button(btn_tech_tree_mc)
	actions.add_child(btn_tech_tree_mc)
	_build_campaign_view(mc)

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
	_ensure_hidden_screens_built()
	_ensure_round21_mc()
	if _mission_control == null:
		return
	if _campaign_view != null:
		_campaign_view.visible = false
	_campaign_open = false
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		_tech_tree_ui.visible = false
	if _builder != null and is_instance_valid(_builder):
		_builder.visible = false
	$TitleScreen.visible = false
	$PauseMenu.visible = false
	$ResultsScreen.visible = false
	$ControlsPanel.visible = false
	var hud := _hud_node()
	if hud != null and is_instance_valid(hud):
		hud.visible = false
	_planet_facts_open = false
	if _planet_facts_panel != null:
		_planet_facts_panel.visible = false
	if _btn_planet_facts != null:
		_btn_planet_facts.text = "PLANET FACTS ▾"
	_sync_from_game_manager()
	_mc_open = true
	_mission_control.visible = true
	if _r21_mc != null and _r21_mc.is_inside_tree():
		_r21_mc.visible = true
	if title_scene != null and title_scene.has_method("set_active"):
		title_scene.set_active(true)
	_refresh_all()
	_layout_responsive()

func _close_mission_control_to_title() -> void:
	_play_ui("ui.back")
	_mc_open = false
	_campaign_open = false
	if _campaign_view != null:
		_campaign_view.visible = false
	if _mission_control != null:
		_mission_control.visible = false
	show_title(true)

func _hide_overlays_for_flight() -> void:
	if _hangar_2d != null and is_instance_valid(_hangar_2d):
		_hangar_2d.visible = false
	for path in ["TitleScreen", "PauseMenu", "ResultsScreen", "ControlsPanel"]:
		var n := get_node_or_null(path) as Control
		if n != null:
			n.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	_mc_open = false
	_campaign_open = false
	if _campaign_view != null:
		_campaign_view.visible = false
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		_tech_tree_ui.visible = false
	if _mission_control != null:
		_mission_control.visible = false
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui):
		_interplanetary_ui.visible = false
	if _builder != null and is_instance_valid(_builder):
		_builder.visible = false
	if _launch_sheet != null and is_instance_valid(_launch_sheet):
		_launch_sheet.visible = false
	if _agency != null and is_instance_valid(_agency):
		_agency.visible = false
	if title_scene != null and title_scene.has_method("set_active"):
		title_scene.set_active(false)

func _world_is_visible() -> bool:
	if is_instance_valid(game_manager) and game_manager.has_method("_world_visible_for_menu"):
		return bool(game_manager.call("_world_visible_for_menu"))
	var w := get_node_or_null("../World") as Node3D
	return w != null and w.visible

func _set_world_visible_for_menu(vis: bool) -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("_set_world_visible"):
		game_manager.call("_set_world_visible", vis)

func _capture_launch_context() -> Dictionary:
	var ctx := {
		"campaign_step": _launch_campaign_step if _campaign_open else 0,
		"title_screen": bool($TitleScreen.visible),
		"pause_menu": bool($PauseMenu.visible),
		"results_screen": bool($ResultsScreen.visible),
		"controls_panel": bool($ControlsPanel.visible),
		"settings_panel": settings_panel != null and settings_panel.visible,
		"mission_control": _mission_control != null and is_instance_valid(_mission_control) and _mission_control.visible,
		"campaign_view": _campaign_view != null and is_instance_valid(_campaign_view) and _campaign_view.visible,
		"tech_tree": _tech_tree_ui != null and is_instance_valid(_tech_tree_ui) and _tech_tree_ui.visible,
		"interplanetary": _interplanetary_ui != null and is_instance_valid(_interplanetary_ui) and _interplanetary_ui.visible,
		"builder": _builder != null and is_instance_valid(_builder) and _builder.visible,
		"agency": _agency != null and is_instance_valid(_agency) and _agency.visible,
		"hangar_2d": _hangar_2d != null and is_instance_valid(_hangar_2d) and _hangar_2d.visible,
		"launch_sheet": _pending_sheet_mission != "",
		"launch_sheet_mission": _pending_sheet_mission,
		"mc_open": _mc_open,
		"campaign_open": _campaign_open,
		"title_scene_active": title_scene != null and bool(title_scene.get("_active")),
		"title_scene_paused": title_scene != null and bool(title_scene.get("_backdrop_paused")),
	}
	_launch_campaign_step = 0
	_pending_sheet_mission = ""
	return ctx

func _enter_launch_hidden_state() -> void:
	if _launch_context.is_empty():
		_launch_context = _capture_launch_context()
	_hide_overlays_for_flight()
	_set_world_visible_for_menu(false)

## Round 37 single restore path for retry, failure, timeout and return to menu.
func _restore_menu_after_launch(close_loader: bool = true, clear_context: bool = true, reason: String = "restore") -> void:
	var ctx: Dictionary = _launch_context
	if ctx.is_empty():
		ctx = {
			"title_screen": true, "pause_menu": false, "results_screen": false,
			"controls_panel": false, "settings_panel": false,
			"mission_control": false, "campaign_view": false, "tech_tree": false,
			"interplanetary": false, "builder": false, "mc_open": false,
			"campaign_open": false, "title_scene_active": true, "title_scene_paused": false,
		}
	if close_loader:
		if _launch_screen != null and is_instance_valid(_launch_screen):
			_launch_screen.visible = false
			_launch_screen.queue_free()
		if _launch_runner != null and is_instance_valid(_launch_runner):
			_launch_runner.queue_free()
		_launch_screen = null
		_launch_runner = null
	var sheet_restore: bool = bool(ctx.get("launch_sheet", false))
	if _launch_sheet != null and is_instance_valid(_launch_sheet):
		if sheet_restore:
			if _launch_sheet.get_parent() == self:
				move_child(_launch_sheet, get_child_count() - 1)
			_launch_sheet.visible = true
			_launch_sheet.refresh()
		else:
			_launch_sheet.visible = false
	if _agency != null and is_instance_valid(_agency):
		_agency.visible = bool(ctx.get("agency", false))
	if _hangar_2d != null and is_instance_valid(_hangar_2d):
		_hangar_2d.visible = bool(ctx.get("hangar_2d", false))
	var title_node := get_node_or_null("TitleScreen") as Control
	if title_node != null:
		title_node.visible = bool(ctx.get("title_screen", true))
		if _r18_title != null and _r18_title.root != null and is_instance_valid(_r18_title.root):
			_r18_title.root.visible = bool(ctx.get("title_screen", true))
	var pause_node := get_node_or_null("PauseMenu") as Control
	if pause_node != null:
		pause_node.visible = bool(ctx.get("pause_menu", false))
	var results_node := get_node_or_null("ResultsScreen") as Control
	if results_node != null:
		results_node.visible = bool(ctx.get("results_screen", false))
	var controls_node := get_node_or_null("ControlsPanel") as Control
	if controls_node != null:
		controls_node.visible = bool(ctx.get("controls_panel", false))
	if settings_panel != null:
		settings_panel.visible = bool(ctx.get("settings_panel", false))
	if _mission_control != null and is_instance_valid(_mission_control):
		_mission_control.visible = bool(ctx.get("mission_control", false))
	if _campaign_view != null and is_instance_valid(_campaign_view):
		_campaign_view.visible = bool(ctx.get("campaign_view", false))
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		_tech_tree_ui.visible = bool(ctx.get("tech_tree", false))
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui):
		_interplanetary_ui.visible = bool(ctx.get("interplanetary", false))
	if _builder != null and is_instance_valid(_builder):
		_builder.visible = bool(ctx.get("builder", false))
	_mc_open = bool(ctx.get("mc_open", false))
	_campaign_open = bool(ctx.get("campaign_open", false))
	if title_scene != null and title_scene.has_method("set_active"):
		var active: bool = bool(ctx.get("title_scene_active", true))
		title_scene.set_active(active)
		if title_scene.has_method("set_active_backdrop_paused"):
			title_scene.set_active_backdrop_paused(bool(ctx.get("title_scene_paused", false)) if active else false)
	_set_world_visible_for_menu(true)
	_launch_restore_count += 1
	_launch_restore_calls[reason] = int(_launch_restore_calls.get(reason, 0)) + 1
	if clear_context:
		_launch_context = {}

func _on_planet_pressed(planet_id: String) -> void:
	if not _lazy_script("res://scripts/planet_catalog.gd").has_planet(planet_id):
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

# ---------------------------------------------------------------- Round 11B campaign view

func _build_campaign_view(mc: Control) -> void:
	var cv := Control.new()
	cv.name = "CampaignView"
	cv.visible = false
	cv.mouse_filter = Control.MOUSE_FILTER_STOP
	mc.add_child(cv)
	cv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_campaign_view = cv

	var dim := ColorRect.new()
	dim.name = "CampaignDim"
	dim.color = Color(0.035, 0.031, 0.028, 0.97)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	cv.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.name = "CampaignMargin"
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 12)
	cv.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "CampaignPanel"
	InterfaceStyle.apply_glass(panel, 18, 16.0)
	margin.add_child(panel)

	var root := VBoxContainer.new()
	root.name = "CampaignRoot"
	root.add_theme_constant_override("separation", 6)
	panel.add_child(root)

	var header := HBoxContainer.new()
	header.name = "CampaignHeader"
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)
	var title := _make_label("CAMPAIGN", 24, InterfaceStyle.IVORY)
	title.name = "LblCampaignTitle"
	InterfaceStyle.style_label(title, "display_m", InterfaceStyle.IVORY)
	header.add_child(title)
	_lbl_campaign_summary = _make_label("", 12, InterfaceStyle.SKY)
	_lbl_campaign_summary.name = "LblCampaignSummary"
	_lbl_campaign_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_campaign_summary.clip_text = true
	_lbl_campaign_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_lbl_campaign_summary)
	var btn_help := _make_button("BtnCampaignHelp", "?", 44.0, 44.0)
	_style_muted_button(btn_help)
	btn_help.pressed.connect(func() -> void: show_help_article("campaign_ladder"))
	header.add_child(btn_help)
	var btn_back := _make_button("BtnCampaignBack", "BACK", 120.0, 44.0)
	_style_muted_button(btn_back)
	btn_back.pressed.connect(_close_campaign_view)
	header.add_child(btn_back)

	var hint := _make_label("", 11, InterfaceStyle.MUTED)
	hint.name = "LblCampaignHint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.name = "CampaignScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_campaign_list = VBoxContainer.new()
	_campaign_list.name = "CampaignList"
	_campaign_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_campaign_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_campaign_list)


func _layout_campaign_view(_vp: Vector2, compact: bool) -> void:
	if _campaign_view == null:
		return
	var margin := _campaign_view.get_node_or_null("CampaignMargin") as MarginContainer
	if margin != null:
		margin.add_theme_constant_override("margin_left", 8 if compact else 16)
		margin.add_theme_constant_override("margin_right", 8 if compact else 16)
		margin.add_theme_constant_override("margin_top", 4 if compact else 12)
		margin.add_theme_constant_override("margin_bottom", 4 if compact else 12)
	var panel := _campaign_view.get_node_or_null("CampaignPanel") as PanelContainer
	if panel != null:
		var sb := panel.get_theme_stylebox("panel")
		if sb is StyleBoxFlat:
			var pad := 8.0 if compact else 16.0
			(sb as StyleBoxFlat).content_margin_left = pad
			(sb as StyleBoxFlat).content_margin_right = pad
			(sb as StyleBoxFlat).content_margin_top = pad
			(sb as StyleBoxFlat).content_margin_bottom = pad
	var croot := _campaign_view.get_node_or_null("CampaignRoot") as VBoxContainer
	if croot != null:
		croot.add_theme_constant_override("separation", 4 if compact else 6)
	if _lbl_campaign_summary != null:
		_lbl_campaign_summary.add_theme_font_size_override("font_size", 11 if compact else 12)
	# Hide the Mission Control body while Campaign is open so no ghost text shows through.
	if _mission_control != null:
		var mc_margin := _mission_control.get_node_or_null("Margin") as Control
		if mc_margin != null:
			mc_margin.visible = false
	if _r21_mc != null and _r21_mc.is_inside_tree():
		_r21_mc.visible = not (_campaign_open and _campaign_view.visible)
	if _r22_campaign != null and is_instance_valid(_r22_campaign):
		_r22_campaign.visible = _campaign_open and _campaign_view.visible
		if _r22_campaign.visible:
			_r22_campaign.apply_layout(_vp)
	var cdim := _campaign_view.get_node_or_null("CampaignDim") as ColorRect
	if cdim != null:
		cdim.color = Color(0.035, 0.031, 0.028, 0.97)
	if _campaign_open and _campaign_view.visible:
		_refresh_campaign_view()
		call_deferred("_scroll_campaign_to_focus")


func _refresh_campaign_view() -> void:
	if _campaign_list == null or _lbl_campaign_summary == null:
		return
	for child in _campaign_list.get_children():
		_campaign_list.remove_child(child)
		child.queue_free()
	_campaign_cards.clear()
	var summary: Dictionary = _lazy_script("res://scripts/progression.gd").campaign_summary()
	_lbl_campaign_summary.text = "Steps %d / %d done  ·  XP %d total  ·  %d spent  ·  %d available" % [
		int(summary.get("completed", 0)), int(summary.get("total", 0)),
		int(summary.get("xp_total", 0)), int(summary.get("xp_spent", 0)), int(summary.get("xp_available", 0)),
	]
	_lbl_campaign_summary.tooltip_text = _lbl_campaign_summary.text
	var compact := get_viewport_rect().size.x <= 900.0 or get_viewport_rect().size.y <= 480.0
	var wrap_cols := 74 if compact else 112
	var group_idx := 0
	for raw_group in _lazy_script("res://scripts/progression.gd").campaign_groups():
		var group: Dictionary = raw_group
		var steps: Array = group.get("steps", [])
		var first_step := int((steps[0] as Dictionary).get("step", 0)) if not steps.is_empty() else 0
		var last_step := int((steps[steps.size() - 1] as Dictionary).get("step", 0)) if not steps.is_empty() else 0
		var heading_text := str(group.get("title", group.get("world", "")))
		if not heading_text.to_lower().contains("steps") and first_step > 0 and first_step != last_step:
			heading_text = "%s · steps %d-%d" % [heading_text, first_step, last_step]
		var head := HBoxContainer.new()
		head.name = "CampaignWorldRow_%d" % group_idx
		head.add_theme_constant_override("separation", 8)
		_campaign_list.add_child(head)
		var world_lbl := Label.new()
		world_lbl.name = "CampaignWorldGroup_%d" % group_idx
		world_lbl.text = heading_text
		world_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		world_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		world_lbl.add_theme_font_override("font", InterfaceStyle.display_font(600))
		world_lbl.add_theme_font_size_override("font_size", 13 if compact else 15)
		world_lbl.add_theme_color_override("font_color", InterfaceStyle.SKY)
		world_lbl.set_meta("world", str(group.get("world", "")))
		head.add_child(world_lbl)
		var done_count := 0
		for raw_step in steps:
			if str((raw_step as Dictionary).get("state", "")) == _lazy_script("res://scripts/progression.gd").STEP_DONE:
				done_count += 1
		var prog_lbl := Label.new()
		prog_lbl.name = "CampaignWorldProgress_%d" % group_idx
		prog_lbl.text = "%d / %d done" % [done_count, steps.size()]
		prog_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prog_lbl.add_theme_font_override("font", InterfaceStyle.mono_font(500))
		prog_lbl.add_theme_font_size_override("font_size", 11)
		prog_lbl.add_theme_color_override("font_color", InterfaceStyle.MUTED)
		head.add_child(prog_lbl)
		group_idx += 1
		for raw_step in steps:
			var view: Dictionary = raw_step
			var btn := _build_campaign_card(view, compact, wrap_cols)
			_campaign_list.add_child(btn)
			MotionScript.attach_card(btn)
			_campaign_cards[str(view.get("mission_id", ""))] = btn
	if _lbl_campaign_summary != null:
		_lbl_campaign_summary.text = _lbl_campaign_summary.text
	if _r13 != null:
		_r13.post_build_campaign()


func _build_campaign_card(view: Dictionary, compact: bool, wrap_cols: int) -> Button:
	var state := str(view.get("state", _lazy_script("res://scripts/progression.gd").STEP_LOCKED))
	var playable := bool(view.get("playable", false))
	var step_num := int(view.get("step", 0))
	var btn := Button.new()
	btn.name = "CampaignStep_%d" % step_num
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_override("font", InterfaceStyle.body_font(500))
	btn.add_theme_font_size_override("font_size", 11 if compact else 13)
	var state_line := str(view.get("state_label", "Locked"))
	if state == _lazy_script("res://scripts/progression.gd").STEP_LOCKED:
		var why := str(view.get("lock_reason", "")).strip_edges()
		state_line = "Locked" if why == "" else "Locked · " + why
	var lines: Array[String] = []
	lines.append("Step %d  ·  %s  ·  %s" % [step_num, str(view.get("world", "")), str(view.get("title", ""))])
	lines.append(state_line)
	lines.append(_wrap_text(str(view.get("learn", "")), wrap_cols))
	if state == _lazy_script("res://scripts/progression.gd").STEP_DONE:
		var best := str(view.get("best_result", "")).strip_edges()
		if best != "":
			best = best.trim_prefix("Best:").strip_edges()
			lines.append("Best: %s" % best)
	var joined := "\n".join(PackedStringArray(lines))
	btn.text = joined
	var line_count := joined.count("\n") + 1
	var line_h := 15.0 if compact else 18.0
	btn.custom_minimum_size = Vector2(0.0, maxf(88.0, 18.0 + line_h * float(line_count)))
	btn.set_meta("step", step_num)
	btn.set_meta("mission_id", str(view.get("mission_id", "")))
	btn.set_meta("state", state)
	btn.set_meta("title", str(view.get("title", "")))
	btn.set_meta("world", str(view.get("world", "")))
	btn.set_meta("learn", str(view.get("learn", "")))
	btn.set_meta("best_result", str(view.get("best_result", "")))
	btn.set_meta("playable", playable)
	btn.set_meta("locked", state == _lazy_script("res://scripts/progression.gd").STEP_LOCKED or state == _lazy_script("res://scripts/progression.gd").STEP_FULL_GAME_LOCKED)
	btn.set_meta("trial", bool(view.get("trial", false)))
	btn.set_meta("interplanetary", bool(view.get("interplanetary", false)))
	btn.tooltip_text = str(view.get("brief", ""))
	var border := InterfaceStyle.HAIRLINE
	var bg := InterfaceStyle.PANEL
	var bw := 1
	var fg := InterfaceStyle.SAND
	var prog_step: Script = _lazy_script("res://scripts/progression.gd")
	if state == prog_step.STEP_DONE:
		border = Color(InterfaceStyle.PHOSPHOR.r, InterfaceStyle.PHOSPHOR.g, InterfaceStyle.PHOSPHOR.b, 0.65)
		fg = InterfaceStyle.SAND
	elif state == prog_step.STEP_NEXT:
		bg = InterfaceStyle.RAISED
		border = InterfaceStyle.SOLAR
		bw = 2
		fg = InterfaceStyle.IVORY
	elif state == prog_step.STEP_OPEN:
		fg = InterfaceStyle.SAND
	elif state == prog_step.STEP_LOCKED or state == prog_step.STEP_FULL_GAME_LOCKED:
		bg = Color(0.10, 0.09, 0.082, 0.92)
		border = InterfaceStyle.HAIRLINE
		fg = InterfaceStyle.MUTED
	var sb := InterfaceStyle.panel_box(bg, border, 10, 6.0, bw)
	sb.shadow_size = 0
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	btn.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.18, 0.16, 0.98) if playable else bg
	hover.border_color = InterfaceStyle.SOLAR if playable else border
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var disabled_sb := sb.duplicate() as StyleBoxFlat
	disabled_sb.bg_color = bg
	disabled_sb.border_color = border
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", Color.WHITE if playable else fg)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE if playable else fg)
	btn.add_theme_color_override("font_focus_color", fg)
	btn.add_theme_color_override("font_disabled_color", fg)
	btn.disabled = not playable
	btn.pressed.connect(_on_campaign_card_pressed.bind(step_num))
	return btn


func _open_campaign(focus_mission_id: String = "") -> void:
	_ensure_hidden_screens_built()
	_ensure_round21_mc()
	if _campaign_view == null:
		return
	# Round 39 defect 1: the Campaign screen is full-screen; always hide the Title
	# (its wordmark drew over the Back button when this was opened directly).
	$TitleScreen.visible = false
	if _r18_title != null and _r18_title.root != null and is_instance_valid(_r18_title.root):
		_r18_title.root.visible = false
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		_tech_tree_ui.visible = false
	_campaign_open = true
	_campaign_view.visible = true
	if _r13 != null:
		_r13._next_sweep_played = false
		if _r13.step_index_open:
			_r13.toggle_step_index()
	_campaign_focus_mission_id = str(focus_mission_id).strip_edges()
	if _campaign_focus_mission_id == "":
		var summary: Dictionary = _lazy_script("res://scripts/progression.gd").campaign_summary()
		_campaign_focus_mission_id = str(summary.get("next_mission_id", ""))
		if _campaign_focus_mission_id == "":
			_campaign_focus_mission_id = _lazy_script("res://scripts/campaign_ladder.gd").mission_id_for_step(_lazy_script("res://scripts/campaign_ladder.gd").total_steps())
	_refresh_campaign_view()
	_ensure_round22_campaign()
	if _r22_campaign != null and is_instance_valid(_r22_campaign):
		_r22_campaign.visible = true
		_r22_campaign.on_open(_campaign_focus_mission_id)
	_layout_responsive()
	call_deferred("_scroll_campaign_to_focus")


func _close_campaign_view() -> void:
	_play_ui("ui.back")
	if _r13 != null and _r13.step_index_open:
		_r13.toggle_step_index()
	_campaign_open = false
	if _campaign_view != null:
		_campaign_view.visible = false
	if _r22_campaign != null and is_instance_valid(_r22_campaign):
		_r22_campaign.visible = false
	_refresh_all()
	_layout_responsive()


func _scroll_campaign_to_focus() -> void:
	if not _campaign_open or _campaign_view == null or _campaign_list == null:
		return
	await get_tree().process_frame
	if not _campaign_open or _campaign_view == null or not _campaign_view.visible:
		return
	var btn: Button = _campaign_cards.get(_campaign_focus_mission_id) as Button
	if btn == null or not is_instance_valid(btn):
		return
	var scroll := _campaign_view.find_child("CampaignScroll", true, false) as ScrollContainer
	if scroll == null:
		return
	# Align the scroll to the focused row's world-group heading, not mid-card.
	var row: Node = btn.get_parent()
	var heading: Control = null
	for ch in _campaign_list.get_children():
		if str(ch.name).begins_with("CampaignWorldRow_"):
			heading = ch as Control
		if ch == row:
			break
	var target: Control = heading if heading != null else (row as Control)
	if target == null:
		return
	var max_scroll := maxf(0.0, _campaign_list.size.y - scroll.size.y)
	scroll.scroll_vertical = int(clampf(target.position.y, 0.0, max_scroll))


func _on_campaign_card_pressed(step_num: int) -> void:
	var view: Dictionary = _lazy_script("res://scripts/progression.gd").step_view(step_num)
	if view.is_empty() or not bool(view.get("playable", false)):
		if not view.is_empty():
			show_launch_blocked("Campaign step %d is locked: %s" % [step_num, str(view.get("lock_reason", "finish earlier steps first"))])
		return
	var mid := str(view.get("mission_id", ""))
	_play_ui("ui.tap")
	if bool(view.get("interplanetary", false)):
		_open_interplanetary_preview(mid)
		return
	_launch_campaign_mission(mid, step_num)

## Round 37 step 5: one Campaign launch path. Cheap mission ID selection makes
## the gates exact; valid launches show the loader before world/stack work and
## skip the full refresh. Blocked launches keep the legacy preview behavior.
func _launch_campaign_mission(mid: String, step_num: int) -> void:
	# Round 39: Campaign cards open the one Launch Sheet with that world selected.
	if not is_instance_valid(game_manager) or not game_manager.has_method("select_mission"):
		return
	var selected_ok := false
	if game_manager.has_method("prepare_launch_selection"):
		selected_ok = bool(game_manager.prepare_launch_selection(mid))
	elif game_manager.has_method("select_mission_for_launch"):
		selected_ok = bool(game_manager.select_mission_for_launch(mid))
	else:
		selected_ok = bool(game_manager.select_mission(mid))
	if not selected_ok:
		return
	_mc_selected_mission_id = mid
	var mission := MissionCatalogScript.get_mission(mid)
	_mc_planet_id = str(mission.get("planet_id", _mc_planet_id))
	_launch_campaign_step = step_num
	open_launch_sheet(mid, "campaign")


func _leave_results_to_menu() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("return_to_menu"):
		game_manager.return_to_menu()
	else:
		$ResultsScreen.visible = false
		show_title(true)


func _navigate_to_ladder_mission(mission_id: String) -> void:
	var mid: String = _lazy_script("res://scripts/campaign_ladder.gd").canonical_mission_id(mission_id)
	var step: Dictionary = _lazy_script("res://scripts/campaign_ladder.gd").get_step_by_mission(mid)
	if step.is_empty():
		_open_campaign_from_results("")
		return
	_leave_results_to_menu()
	if bool(step.get("trial", false)):
		if is_instance_valid(game_manager) and game_manager.has_method("select_mission"):
			game_manager.select_mission(mid)
		_mc_selected_mission_id = mid
		var mission := MissionCatalogScript.get_mission(mid)
		_mc_planet_id = str(mission.get("planet_id", _mc_planet_id))
		_open_mission_control()
	else:
		_open_mission_control()
		_open_interplanetary_preview(mid)


func _open_campaign_from_results(focus_mission_id: String = "") -> void:
	_leave_results_to_menu()
	_open_mission_control()
	_open_campaign(focus_mission_id)

# ---------------------------------------------------------------- refresh

func _refresh_all() -> void:
	if not is_node_ready():
		return
	refresh_all_count += 1
	_refresh_title()
	_refresh_resume_cards()
	if _mission_control != null:
		_refresh_mission_control()
	if _campaign_open and _campaign_view != null and _campaign_view.visible:
		_refresh_campaign_view()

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
		var rec := float(planet.get("recommended_twr", 1.2))
		if not design.is_complete():
			lbl_title_rocket.text = "ROCKET: %s  ·  incomplete stack — finish in the Builder" % str(design.design_name)
			lbl_title_rocket.add_theme_color_override("font_color", InterfaceStyle.ALERT)
		else:
			var wi_title: int = _lazy_script("res://scripts/rocket_math.gd").world_index(str(planet.get("id", "earth")))
			if wi_title < 0:
				wi_title = 2
			var ev_title: Dictionary = _lazy_script("res://scripts/rocket_math.gd").evaluate(design, wi_title, _lazy_script("res://scripts/rocket_math.gd").PAYLOAD_DEFAULT)
			var twr := float(ev_title.get("twr_launch", 0.0))
			var dv1 := float(ev_title.get("dv1_ideal", 0.0))
			var dv2 := float(ev_title.get("dv2_ideal", 0.0))
			lbl_title_rocket.text = "ROCKET: %s  ·  TWR %.2f at %s  ·  S1 %.0f / S2 %.0f m/s" % [str(design.design_name), twr, planet_name, dv1, dv2]
			const StagingGuard = preload("res://scripts/staging_manager.gd")
			if twr < StagingGuard.LAUNCH_TWR_MIN:
				lbl_title_rocket.add_theme_color_override("font_color", InterfaceStyle.ALERT)
			elif twr < rec:
				lbl_title_rocket.add_theme_color_override("font_color", InterfaceStyle.CAUTION)
			else:
				lbl_title_rocket.add_theme_color_override("font_color", InterfaceStyle.PHOSPHOR)
	if lbl_title_progress != null:
		lbl_title_progress.text = "XP %d  ·  %s  ·  %d/%d missions stamped" % [ProfileScript.get_total_xp(), ProfileScript.get_rank(), ProfileScript.get_completed_count(), MissionCatalogScript.get_ids().size()]
	if btn_launch != null:
		# Keep the button clickable so a blocked rocket shows the reason + beat.
		btn_launch.disabled = _title_boot_loading and not _title_boot_hangar_ready
		btn_launch.text = "CONTINUE"
		_refresh_launch_button_visual()
		if _title_after_shown or _r18_title == null:
			_refresh_title_cards()
	if _r13 != null:
		_r13.refresh_title()
	if _r18_title != null:
		_r18_title.refresh()

func _mission_target_text(mission: Dictionary) -> String:
	if MissionCatalogScript.is_orbit_mission(mission):
		return "Target: %.0f km orbit" % float(mission.get("orbit_altitude_km", 100.0))
	return "Target: %.0f km hop" % (float(mission.get("ship_apogee", 0.0)) / 1000.0)

func _mission_vehicle_text(mission: Dictionary) -> String:
	return "Vehicle: %s" % str(mission.get("recommended_rocket", "Coastal Standard"))

func _mission_best_text(mission: Dictionary) -> String:
	var id := str(mission.get("id", ""))
	if ProfileScript.is_completed(id):
		var rec := ProfileScript.get_mission_record(id)
		var bs := float(rec.get("best_ship_error", -1.0))
		if bs >= 0.0:
			return "Best: %.2f m" % bs
		return "Best: stamped"
	return "Best: --"

func _mission_lock_info(mission: Dictionary) -> Dictionary:
	var id := str(mission.get("id", ""))
	# Round 8 entitlement gate first: trial worlds Earth/Moon and trial mission
	# ids only; locked rocket parts lock launch calmly as well.
	var ent_reason: String = _lazy_script("res://scripts/entitlements.gd").mission_lock_reason(id)
	if ent_reason != "":
		return {"locked": true, "reason": "LOCKED · " + ent_reason.to_lower().trim_suffix("."), "detail": ent_reason}
	var design_now := _current_design_safe()
	if not design_now.is_complete():
		var missing_labels: Array[String] = []
		for cat in design_now.missing_slots():
			missing_labels.append(str(_lazy_script("res://scripts/rocket_design.gd").SLOT_LABELS.get(cat, cat)))
		for cat in design_now.unknown_slots():
			missing_labels.append("%s (unknown part)" % str(_lazy_script("res://scripts/rocket_design.gd").SLOT_LABELS.get(cat, cat)))
		return {
			"locked": true,
			"reason": "LOCKED · incomplete stack",
			"detail": "Stack is incomplete: missing %s. Finish it in the Builder." % ", ".join(PackedStringArray(missing_labels)),
		}
	if not _lazy_script("res://scripts/entitlements.gd").is_design_unlocked(design_now):
		var locked_parts: Array = _lazy_script("res://scripts/entitlements.gd").locked_parts_in_design(design_now)
		return {
			"locked": true,
			"reason": "LOCKED · locked parts",
			"detail": "Rocket has locked parts: %s. Change the rocket in the Builder." % ", ".join(PackedStringArray(locked_parts)),
		}
	var mdef: Dictionary = _lazy_script("res://scripts/mission_defs.gd").get_def(id)
	if mdef.is_empty():
		return {"locked": false, "reason": "READY", "detail": ""}
	var design := design_now
	var code: int = _lazy_script("res://scripts/mission_defs.gd").evaluate_design(design, mdef)
	if code == 0:
		return {"locked": false, "reason": "READY", "detail": ""}
	var detail: String = _lazy_script("res://scripts/mission_defs.gd").reason_text(code, mdef, design)
	var short := "LOCKED · check rocket"
	match code:
		2:
			short = "LOCKED · cannot lift off"
		3:
			short = "LOCKED · low TWR"
		4:
			short = "LOCKED · ship engine"
		5, 6, 7, 8, 9:
			short = "LOCKED · low delta-v"
		10, 11:
			short = "LOCKED · needs tankers"
	return {"locked": true, "reason": short, "detail": detail}

func _refresh_title_cards() -> void:
	if mission_cards == null:
		return
	for child in mission_cards.get_children():
		mission_cards.remove_child(child)
		child.queue_free()
	var ids: Array = MissionCatalogScript.get_ids()
	var active_id := str(_selected_mission_safe().get("id", MissionCatalogScript.get_default_id()))
	var start_idx := ids.find(active_id)
	if start_idx < 0:
		start_idx = 0
	var picks: Array = []
	for i in 3:
		if ids.is_empty():
			break
		picks.append(str(ids[(start_idx + i) % ids.size()]))
	var compact := get_viewport_rect().size.y <= 480.0 or get_viewport_rect().size.x <= 900.0
	for mid in picks:
		var mission := MissionCatalogScript.get_mission(str(mid))
		var selected := str(mid) == active_id
		var lock := _mission_lock_info(mission)
		var card := Button.new()
		card.name = "TitleMissionCard_%s" % str(mid)
		card.focus_mode = Control.FOCUS_NONE
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 88 if compact else 120)
		card.add_theme_font_override("font", InterfaceStyle.body_font(500))
		card.add_theme_font_size_override("font_size", 10 if compact else 11)
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var head := ("● " if selected else "") + str(mission.get("name", mid))
		card.text = "%s\n%s\n%s\n%s\n%s\n%s" % [head, _mission_target_text(mission), _mission_vehicle_text(mission), _mission_best_text(mission), _selected_rocket_line(mission), str(lock.get("reason", "READY"))]
		card.tooltip_text = str(lock.get("detail", ""))
		card.set_meta("mission_id", str(mid))
		card.set_meta("active", selected)
		card.set_meta("locked", _b(lock.get("locked", false)))
		card.set_meta("target", _mission_target_text(mission))
		card.set_meta("vehicle", _mission_vehicle_text(mission))
		card.set_meta("best", _mission_best_text(mission))
		var sb := InterfaceStyle.panel_box(InterfaceStyle.RAISED if selected else InterfaceStyle.PANEL, InterfaceStyle.SOLAR if selected else InterfaceStyle.HAIRLINE, 10, 8.0, 2 if selected else 1)
		sb.shadow_size = 0
		var hover := sb.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.20, 0.18, 0.16, 0.98)
		hover.border_color = InterfaceStyle.SOLAR
		card.add_theme_stylebox_override("normal", sb)
		card.add_theme_stylebox_override("hover", hover)
		card.add_theme_stylebox_override("pressed", hover)
		card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		card.add_theme_color_override("font_color", InterfaceStyle.IVORY if selected else InterfaceStyle.SAND)
		card.add_theme_color_override("font_hover_color", Color.WHITE)
		card.pressed.connect(_on_mission_pressed.bind(str(mid)))
		mission_cards.add_child(card)
		MotionScript.attach_card(card)
		var card_idx := mission_cards.get_child_count() - 1
		call_deferred("_enter_title_card_id", card.get_instance_id() if card != null else 0, card_idx)
	_title_cards_built = true

func _enter_title_card_id(instance_id: int, index: int) -> void:
	var card = instance_from_id(instance_id)
	if card == null or not is_instance_valid(card) or not (card is Control) or not card.is_inside_tree():
		return
	if not $TitleScreen.visible:
		return
	MotionScript.ensure(card).enter(MotionScript.CARD_ENTRY_RISE_PX, MotionScript.stagger_delay(index), MotionScript.CARD_ENTRY_MS)

func _refresh_mission_control() -> void:
	if _lbl_mc_progress != null:
		_lbl_mc_progress.text = "XP %d  ·  %s  ·  %d/%d stamped" % [ProfileScript.get_total_xp(), ProfileScript.get_rank(), ProfileScript.get_completed_count(), MissionCatalogScript.get_ids().size()]
	var mission := MissionCatalogScript.get_mission(_mc_selected_mission_id)
	var planet_name := str(_lazy_script("res://scripts/planet_catalog.gd").get_planet(str(mission.get("planet_id", _mc_planet_id))).get("name", ""))
	if _lbl_active_summary != null:
		_lbl_active_summary.text = "ACTIVE: %s  ·  %s" % [str(mission.get("name", _mc_selected_mission_id)), planet_name]
	var lock := _mission_lock_info(mission)
	if _lbl_active_target != null:
		_lbl_active_target.text = _mission_target_text(mission)
	if _lbl_active_vehicle != null:
		_lbl_active_vehicle.text = _mission_vehicle_text(mission)
	if _lbl_active_best != null:
		_lbl_active_best.text = _mission_best_text(mission)
	if _lbl_active_locked != null:
		_lbl_active_locked.text = str(lock.get("reason", "READY"))
		_lbl_active_locked.add_theme_color_override("font_color", InterfaceStyle.CAUTION if _b(lock.get("locked", false)) else InterfaceStyle.PHOSPHOR)
	_update_planet_buttons()
	_update_planet_detail(_mc_planet_id)
	_update_rocket_compat(_mc_planet_id)
	_refresh_launch_button_visual()
	if _r13 != null:
		_r13.refresh_mission_control()
	if _r21_mc != null and _r21_mc.is_inside_tree():
		_r21_mc.refresh()

func _update_planet_buttons() -> void:
	for planet_id in _lazy_script("res://scripts/planet_catalog.gd").get_ids():
		var pid := str(planet_id)
		var btn: Button = _planet_buttons.get(pid)
		if btn == null:
			continue
		var planet: Dictionary = _lazy_script("res://scripts/planet_catalog.gd").get_planet(pid)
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
	var accent: Color = planet.get("accent", InterfaceStyle.SKY)
	var normal := InterfaceStyle.panel_box(InterfaceStyle.RAISED if selected else InterfaceStyle.PANEL, InterfaceStyle.SOLAR if selected else InterfaceStyle.HAIRLINE, 8, 4.0, 2 if selected else 1)
	normal.shadow_size = 0
	if not selected and completed:
		normal.border_color = Color(InterfaceStyle.PHOSPHOR.r, InterfaceStyle.PHOSPHOR.g, InterfaceStyle.PHOSPHOR.b, 0.65)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.18, 0.16, 0.98)
	hover.border_color = InterfaceStyle.SOLAR if selected else accent
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if selected:
		btn.add_theme_color_override("font_color", InterfaceStyle.IVORY)
	elif completed:
		btn.add_theme_color_override("font_color", InterfaceStyle.PHOSPHOR)
	else:
		btn.add_theme_color_override("font_color", InterfaceStyle.SAND)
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
	var planet: Dictionary = _lazy_script("res://scripts/planet_catalog.gd").get_planet(planet_id)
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
		_lbl_missions_header.text = "MISSIONS AT %s" % str(planet.get("name", planet_id)).to_upper()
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
		MotionScript.attach_card(btn)

func _build_mission_button(mission: Dictionary, planet: Dictionary, selected: bool) -> Button:
	var mission_id := str(mission.get("id", ""))
	var btn := Button.new()
	btn.name = "MissionButton_%s" % mission_id
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var compact := get_viewport_rect().size.y <= 480.0 or get_viewport_rect().size.x <= 900.0
	btn.add_theme_font_override("font", InterfaceStyle.body_font(500))
	btn.add_theme_font_size_override("font_size", 11 if compact else 13)
	btn.tooltip_text = str(mission.get("description", ""))
	btn.set_meta("active", selected)
	btn.set_meta("mission_id", mission_id)

	var completed := ProfileScript.is_completed(mission_id)
	var record := ProfileScript.get_mission_record(mission_id)
	var lock := _mission_lock_info(mission)
	btn.set_meta("locked", _b(lock.get("locked", false)))
	btn.set_meta("target", _mission_target_text(mission))
	btn.set_meta("vehicle", _mission_vehicle_text(mission))
	btn.set_meta("best", _mission_best_text(mission))
	var lines: Array[String] = []
	var head := "%s  ·  %s  ·  +%d XP" % [str(mission.get("name", mission_id)), str(mission.get("difficulty", "")), int(mission.get("reward_xp", 0))]
	if completed:
		head += "  ·  STAMPED"
	if selected:
		head = "● ACTIVE  ·  " + head
	lines.append(head)
	lines.append("%s  ·  %s" % [_mission_target_text(mission), _mission_vehicle_text(mission)])
	lines.append(_selected_rocket_line(mission))
	lines.append("%s  ·  %s" % [_mission_best_text(mission), str(lock.get("reason", "READY"))])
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
	btn.custom_minimum_size = Vector2(0.0, 18.0 + (15.0 if compact else 18.0) * float(line_count))

	var sb := InterfaceStyle.panel_box(InterfaceStyle.RAISED if selected else InterfaceStyle.PANEL, InterfaceStyle.SOLAR if selected else InterfaceStyle.HAIRLINE, 10, 10.0, 2 if selected else 1)
	sb.shadow_size = 0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	if selected:
		btn.add_theme_color_override("font_color", InterfaceStyle.IVORY)
	else:
		btn.add_theme_color_override("font_color", InterfaceStyle.SAND)
	btn.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.18, 0.16, 0.98)
	hover.border_color = InterfaceStyle.SOLAR
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return btn

func _selected_rocket_line(mission: Dictionary) -> String:
	var design := _current_design_safe()
	var planet_id := str(mission.get("planet_id", "earth"))
	var wi: int = _lazy_script("res://scripts/rocket_math.gd").world_index(planet_id)
	if wi < 0:
		wi = 2
	if not design.is_complete():
		return "Selected: %s · incomplete stack" % str(design.design_name)
	var ev: Dictionary = _lazy_script("res://scripts/rocket_math.gd").evaluate(design, wi, _lazy_script("res://scripts/rocket_math.gd").PAYLOAD_DEFAULT)
	if not bool(ev.get("valid", false)):
		return "Selected: %s · unknown part" % str(design.design_name)
	return "Selected: %s · S1 Δv %.0f · S2 %.0f m/s · orbit %.0f/%.0f m/s" % [
		str(design.design_name),
		float(ev.get("dv1_ideal", 0.0)),
		float(ev.get("dv2_ideal", 0.0)),
		float(ev.get("orbit_available", 0.0)),
		float(ev.get("orbit_required", 0.0)),
	]

func _update_rocket_compat(planet_id: String) -> void:
	if _lbl_rocket_compat == null:
		return
	_lazy_script("res://scripts/combo_table.gd").ensure_loaded()
	var planet: Dictionary = _lazy_script("res://scripts/planet_catalog.gd").get_planet(planet_id)
	var design := _current_design_safe()
	var planet_name := str(planet.get("name", "this world"))
	var rec := float(planet.get("recommended_twr", 1.2))
	var wi: int = _lazy_script("res://scripts/rocket_math.gd").world_index(planet_id)
	if wi < 0:
		wi = 2
	if not design.is_complete():
		var missing_labels: Array[String] = []
		for cat in design.missing_slots():
			missing_labels.append(str(_lazy_script("res://scripts/rocket_design.gd").SLOT_LABELS.get(cat, cat)))
		for cat in design.unknown_slots():
			missing_labels.append("%s (unknown part)" % str(_lazy_script("res://scripts/rocket_design.gd").SLOT_LABELS.get(cat, cat)))
		_lbl_rocket_compat.text = "Rocket: %s\nStack incomplete — missing %s." % [str(design.design_name), ", ".join(PackedStringArray(missing_labels))]
		_lbl_rocket_compat.add_theme_color_override("font_color", InterfaceStyle.ALERT)
		return
	var ids: Array = _lazy_script("res://scripts/rocket_math.gd").combo_ids_from_design(design)
	var c: Dictionary = _lazy_script("res://scripts/rocket_math.gd").combo_from_ids(ids)
	var ev: Dictionary = _lazy_script("res://scripts/rocket_math.gd").evaluate(design, wi, _lazy_script("res://scripts/rocket_math.gd").PAYLOAD_DEFAULT)
	var twr: float = float(ev.get("twr_launch", 0.0))
	var cap: int = int(ev.get("world_cap", 0))
	var text := "Rocket: %s\n" % str(design.design_name)
	const StagingGuard = preload("res://scripts/staging_manager.gd")
	var severe := twr < StagingGuard.LAUNCH_TWR_MIN
	if severe:
		text += "TWR %.2f — this rocket cannot lift off here. Build a stronger rocket." % twr
	elif twr < rec:
		text += "TWR %.2f at %s (recommended %.2f). Below the recommended thrust: build a stronger rocket or expect a hard ascent." % [twr, planet_name, rec]
	else:
		text += "TWR %.2f at %s (recommended %.2f). This rocket can lift off here." % [twr, planet_name, rec]
	if bool(ev.get("valid", false)):
		text += "\nStage 1 (booster): Δv ideal %.0f m/s · TWR %.2f · burn %.1f s" % [float(ev.get("dv1_ideal", 0.0)), twr, float(ev.get("burn1_s", 0.0))]
		text += "\nStage 2 (ship, 100 t): Δv ideal %.0f m/s · TWR %.2f · burn %.1f s" % [float(ev.get("dv2_100t", 0.0)), float(ev.get("twr_stage2", 0.0)), float(ev.get("burn2_s", 0.0))]
		var orbit_ok: bool = float(ev.get("orbit_available", 0.0)) + 0.0001 >= float(ev.get("orbit_required", 0.0))
		text += "\nTo orbit: %.0f / %.0f m/s — %s" % [float(ev.get("orbit_available", 0.0)), float(ev.get("orbit_required", 0.0)), ("available" if orbit_ok else "required")]
	var has_other_warning := false
	var mdef: Dictionary = _lazy_script("res://scripts/mission_defs.gd").get_def(_mc_selected_mission_id)
	if not mdef.is_empty() and str(mdef.get("planet_id", "")) == planet_id:
		var code: int = _lazy_script("res://scripts/rocket_math.gd").evaluate_mission_combo(c, mdef)
		text += "\n• " + _lazy_script("res://scripts/mission_defs.gd").reason_text(code, mdef, design, c)
		has_other_warning = code != 0
	else:
		var cap_text: String = _lazy_script("res://scripts/mission_defs.gd").world_cap_text(cap, wi, c, "")
		text += "\n• " + cap_text
		has_other_warning = cap < 5
	_lbl_rocket_compat.text = text
	if severe:
		_lbl_rocket_compat.add_theme_color_override("font_color", InterfaceStyle.ALERT)
	elif twr < rec or has_other_warning:
		_lbl_rocket_compat.add_theme_color_override("font_color", InterfaceStyle.CAUTION)
	else:
		_lbl_rocket_compat.add_theme_color_override("font_color", InterfaceStyle.PHOSPHOR)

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
	return _lazy_script("res://scripts/rocket_design.gd").default_design()

func _planet_from_mission(mission: Dictionary) -> Dictionary:
	var planet = mission.get("planet", null)
	if planet is Dictionary and not (planet as Dictionary).is_empty():
		return planet as Dictionary
	return _lazy_script("res://scripts/planet_catalog.gd").get_planet(str(mission.get("planet_id", "earth")))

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
	MotionScript.attach_button(button)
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
	if code == KEY_M or code == KEY_B:
		_open_hangar_2d()
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- style & options

func _apply_primary_button(btn: Button, text_color: Color = Color(0.10, 0.08, 0.06)) -> void:
	if btn == btn_launch and _r18_title != null:
		_r18_title.style_primary(btn)
		return
	InterfaceStyle.apply_primary(btn, text_color)

func _style_muted_button(btn: Button, selected: bool = false) -> void:
	InterfaceStyle.apply_secondary(btn, selected)

func _apply_selected_row_style(btn: Button) -> void:
	InterfaceStyle.apply_secondary(btn, true)

func _refresh_launch_button_visual() -> void:
	if btn_launch != null:
		if btn_launch.disabled:
			_apply_primary_button(btn_launch, Color(0.55, 0.52, 0.48))
		else:
			_apply_primary_button(btn_launch)
		if _r13 != null and _r18_title == null:
			for col_key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				btn_launch.add_theme_color_override(col_key, Color(0, 0, 0, 0))
	var mc_launch := _mc_launch_button()
	if mc_launch != null:
		if _r21_mc != null and _r21_mc.is_inside_tree():
			_r21_mc.style_primary(mc_launch)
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
	if has_node("TitleScreen/Panel/VBox/SecondaryRow/BtnCampaign"):
		btn_campaign_title.text = "CAMPAIGN"
	# Panels: glass over the First Light scene.
	InterfaceStyle.apply_glass($TitleScreen/Panel as PanelContainer, 18, 16.0)
	InterfaceStyle.apply_glass($PauseMenu/Panel as PanelContainer, 18, 16.0)
	InterfaceStyle.apply_glass($PauseMenu/SettingsPanel/Panel as PanelContainer, 18, 16.0)
	InterfaceStyle.apply_glass($ControlsPanel/Panel as PanelContainer, 18, 16.0)
	InterfaceStyle.apply_glass($ResultsScreen/Panel as PanelContainer, 18, 16.0)
	# Title: Continue is the only bright button; secondary actions are muted.
	_apply_primary_button(btn_launch)
	for b in [btn_new, btn_campaign_title, btn_mission_control_title, btn_rocket_builder_title, btn_controls_title]:
		_style_muted_button(b)
	# Title typography.
	InterfaceStyle.style_label($TitleScreen/Panel/VBox/Eyebrow as Label, "label_sm", InterfaceStyle.SOLAR)
	InterfaceStyle.style_label($TitleScreen/Panel/VBox/Title as Label, "display_l", InterfaceStyle.IVORY)
	InterfaceStyle.style_label($TitleScreen/Panel/VBox/Subtitle as Label, "body", InterfaceStyle.SAND)
	InterfaceStyle.style_label(lbl_active_mission, "title", InterfaceStyle.IVORY)
	InterfaceStyle.style_label(lbl_active_planet, "label", InterfaceStyle.SKY)
	InterfaceStyle.style_label(lbl_title_summary, "label_sm", InterfaceStyle.SAND)
	InterfaceStyle.style_label(lbl_title_rocket, "label_sm", InterfaceStyle.SAND)
	InterfaceStyle.style_label(lbl_title_progress, "label_sm", InterfaceStyle.MUTED)
	InterfaceStyle.style_label($TitleScreen/Panel/VBox/Brief as Label, "label_sm", InterfaceStyle.MUTED)
	if has_node("TitleScreen/Panel/VBox/Brief"):
		($TitleScreen/Panel/VBox/Brief as Label).text = "New pilot? Open Help."
	btn_controls_title.text = "?"
	btn_controls_pause.text = "HELP"
	if btn_open_controls_from_settings != null:
		btn_open_controls_from_settings.text = "OPEN HELP"
	var controls_summary := get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/LblControlsSummary") as Label
	if controls_summary != null:
		controls_summary.text = "Keyboard and touch controls are in Help."
	# Title blocked label, inserted right above the launch button.
	var title_box: VBoxContainer = $TitleScreen/Panel/VBox
	var blocked_title := _make_label("", 14, InterfaceStyle.ALERT)
	blocked_title.name = "LblLaunchBlocked"
	blocked_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blocked_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blocked_title.visible = false
	title_box.add_child(blocked_title)
	title_box.move_child(blocked_title, btn_launch.get_index())
	_lbl_launch_blocked = blocked_title
	# Round 29 shared top message lane: above Mission Control and Campaign cards.
	if _top_message_lane == null:
		_top_message_lane = Panel.new()
		_top_message_lane.name = "TopMessageLane"
		_top_message_lane.z_index = 60
		_top_message_lane.mouse_filter = Control.MOUSE_FILTER_STOP
		_top_message_lane.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.RAISED, InterfaceStyle.SOLAR, 10, 10.0, 2))
		_top_message_lane.visible = false
		add_child(_top_message_lane)
		_lbl_top_message = _make_label("", 12, InterfaceStyle.IVORY)
		_lbl_top_message.name = "LblTopMessage"
		_lbl_top_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lbl_top_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_top_message_lane.add_child(_lbl_top_message)
		_btn_top_message_builder = _make_button("BtnTopMessageBuilder", "Change the rocket in the Builder", 178.0, 44.0)
		_btn_top_message_builder.add_theme_font_size_override("font_size", 11)
		_style_muted_button(_btn_top_message_builder)
		_btn_top_message_builder.pressed.connect(_on_top_message_builder_pressed)
		_top_message_lane.add_child(_btn_top_message_builder)
	# Pause: RESUME is the primary; everything else muted.
	_apply_primary_button(btn_resume)
	for b in [btn_restart_pause, btn_settings, btn_controls_pause, btn_pause_to_title, btn_close_controls, btn_close_settings]:
		_style_muted_button(b)
	InterfaceStyle.style_label($PauseMenu/Panel/VBox/Title as Label, "display_m", InterfaceStyle.IVORY)
	InterfaceStyle.style_label($PauseMenu/Panel/VBox/LblPauseSub as Label, "body", InterfaceStyle.SAND)
	InterfaceStyle.style_label(lbl_fps, "label_sm", InterfaceStyle.MUTED)
	InterfaceStyle.style_label(_lbl_render_stats, "label_sm", InterfaceStyle.MUTED)
	# Settings panel rows and tabs.
	for b in [btn_quality_low, btn_quality_balanced, btn_quality_high, btn_hud_simple, btn_hud_pro, btn_replay_hints, btn_haptics_test, btn_open_controls_from_settings, btn_tab_audio, btn_tab_video, btn_tab_controls, btn_tab_accessibility]:
		_style_muted_button(b)
	InterfaceStyle.style_label($PauseMenu/SettingsPanel/Panel/Scroll/VBox/Title as Label, "display_m", InterfaceStyle.IVORY)
	for path in ["LblAudio", "LblGraphics", "LblHud", "LblControlsTab", "LblAccessibility"]:
		var lbl := get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/" + path) as Label
		InterfaceStyle.style_label(lbl, "label_sm", InterfaceStyle.SKY)
	InterfaceStyle.style_label(get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/LblControlsSummary") as Label, "body", InterfaceStyle.SAND)
	InterfaceStyle.style_label(lbl_ui_detail_help, "label_sm", InterfaceStyle.SAND)
	# Controls panel.
	InterfaceStyle.style_label($ControlsPanel/Panel/VBox/Title as Label, "title", InterfaceStyle.IVORY)
	InterfaceStyle.style_label($ControlsPanel/Panel/VBox/Text as Label, "body", InterfaceStyle.SAND)
	# Results.
	InterfaceStyle.style_label($ResultsScreen/Panel/VBox/LblResultTitle as Label, "display_l", InterfaceStyle.PHOSPHOR)
	InterfaceStyle.style_label($ResultsScreen/Panel/VBox/LblResultMission as Label, "body", InterfaceStyle.SAND)
	InterfaceStyle.style_label($ResultsScreen/Panel/VBox/LblResultXP as Label, "label_sm", InterfaceStyle.SKY)
	InterfaceStyle.style_label(lbl_result_cause, "body", InterfaceStyle.IVORY)
	InterfaceStyle.style_label($ResultsScreen/Panel/VBox/LblResultDetails as Label, "num_sm", InterfaceStyle.SAND)
	InterfaceStyle.style_label(lbl_result_next, "body", InterfaceStyle.SKY)
	InterfaceStyle.style_label(lbl_outcome_tag, "label_sm", InterfaceStyle.SOLAR)
	InterfaceStyle.style_label(lbl_outcome_headline, "title", InterfaceStyle.IVORY)
	for lbl in [lbl_stat_time, lbl_stat_booster, lbl_stat_ship, lbl_stat_best]:
		InterfaceStyle.style_label(lbl, "num_sm", InterfaceStyle.IVORY)
	if outcome_card != null:
		outcome_card.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.RAISED, InterfaceStyle.HAIRLINE, 12, 10.0, 1))
	if stats_row != null:
		stats_row.add_theme_constant_override("separation", 8)
	# Camera shake checkbox (kept in settings).
	var settings_vbox: VBoxContainer = $PauseMenu/SettingsPanel/Panel/Scroll/VBox
	# Round 29: one dev row under UI detail. It is the only way locks return.
	if btn_unlock_all_parts == null:
		var dev_btn := Button.new()
		dev_btn.name = "BtnUnlockAllParts"
		dev_btn.focus_mode = Control.FOCUS_NONE
		dev_btn.custom_minimum_size = Vector2(0, 44)
		dev_btn.add_theme_font_size_override("font_size", 13)
		dev_btn.text = "Unlock all parts: On (dev)"
		_style_muted_button(dev_btn)
		dev_btn.pressed.connect(_on_dev_unlock_pressed)
		settings_vbox.add_child(dev_btn)
		settings_vbox.move_child(dev_btn, lbl_ui_detail_help.get_index() + 1)
		btn_unlock_all_parts = dev_btn
	if check_shake == null:
		var shake := CheckBox.new()
		shake.name = "CheckShake"
		shake.focus_mode = Control.FOCUS_NONE
		shake.add_theme_font_size_override("font_size", 14)
		shake.text = "Camera shake"
		settings_vbox.add_child(shake)
		settings_vbox.move_child(shake, btn_replay_hints.get_index())
		check_shake = shake
	# Results: primary next step + muted secondary navigation.
	_refresh_result_primary_styles()
	_apply_settings_tab()

func _apply_settings_tab() -> void:
	if not is_node_ready():
		return
	var tab := _settings_tab
	var groups := {
		"audio": ["LblAudio", "RowMaster", "RowMusic", "RowSfx", "CheckMute", "HapticsRow"],
		"video": ["LblGraphics", "BtnQualityLow", "BtnQualityBalanced", "BtnQualityHigh", "LblHud", "HudRow", "LblUiDetailHelp", "BtnUnlockAllParts"],
		"controls": ["LblControlsTab", "LblControlsSummary", "BtnOpenControlsFromSettings"],
		"accessibility": ["LblAccessibility", "CheckReduceMotion", "CheckShake", "BtnReplayHints"],
	}
	for key in groups.keys():
		var shown: bool = key == tab
		for node_name in groups[key]:
			var n := get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/" + str(node_name)) as Control
			if n != null:
				n.visible = shown
	var tab_buttons := {"audio": btn_tab_audio, "video": btn_tab_video, "controls": btn_tab_controls, "accessibility": btn_tab_accessibility}
	for key in tab_buttons.keys():
		var b: Button = tab_buttons[key]
		if b != null:
			InterfaceStyle.apply_secondary(b, key == tab)

func _title_fade_target() -> Control:
	if _r18_title != null and _r18_title.root != null and is_instance_valid(_r18_title.root):
		return _r18_title.root as Control
	return get_node_or_null("TitleScreen/Panel") as Control

func _start_title_fade() -> void:
	var panel := _title_fade_target()
	if panel == null:
		return
	if SettingsStore.reduce_motion():
		panel.modulate.a = 1.0
		_title_fade_active = false
		_title_fade_elapsed = float(TITLE_FADE_MS) / 1000.0
		return
	_title_fade_elapsed = 0.0
	_title_fade_active = true
	panel.modulate.a = 0.0

func _update_title_fade(delta: float) -> void:
	var panel := _title_fade_target()
	if panel == null:
		_title_fade_active = false
		return
	_title_fade_elapsed += delta
	var dur := float(TITLE_FADE_MS) / 1000.0
	var t := clampf(_title_fade_elapsed / dur, 0.0, 1.0)
	panel.modulate.a = InterfaceStyle.ease_out(t)
	if t >= 1.0:
		_title_fade_active = false

func get_title_fade_ms() -> int:
	return TITLE_FADE_MS

func _start_results_sequence() -> void:
	if SettingsStore.reduce_motion():
		_results_sequence_active = false
		_results_sequence_elapsed = RESULTS_SEQUENCE_DURATION
		_apply_results_sequence_alpha(1.0)
		return
	_results_sequence_elapsed = 0.0
	_results_sequence_active = true
	_apply_results_sequence_alpha(0.0)

func _update_results_sequence(delta: float) -> void:
	_results_sequence_elapsed += delta
	var p := clampf(_results_sequence_elapsed / RESULTS_SEQUENCE_DURATION, 0.0, 1.0)
	_apply_results_sequence_alpha(p)
	if p >= 1.0:
		_results_sequence_active = false

func _apply_results_sequence_alpha(progress: float) -> void:
	if _r13 != null:
		_r13.apply_results_sequence(progress)
	var items: Array = [
		[outcome_card, 0.0],
		[$ResultsScreen/Panel/VBox/LblResultTitle, 0.06],
		[$ResultsScreen/Panel/VBox/LblResultMission, 0.14],
		[$ResultsScreen/Panel/VBox/LblResultXP, 0.22],
		[lbl_result_cause, 0.28],
		[stats_row, 0.36],
		[$ResultsScreen/Panel/VBox/LblResultDetails, 0.45],
		[lbl_result_next, 0.62],
		[btn_next_step, 0.72],
		[$ResultsScreen/Panel/VBox/ResultNav, 0.82],
	]
	for item in items:
		var ctrl := item[0] as Control
		if ctrl == null:
			continue
		var start := float(item[1])
		var span := maxf(0.001, 1.0 - start)
		var a := InterfaceStyle.ease_out(clampf((progress - start) / span, 0.0, 1.0))
		ctrl.modulate.a = a

func get_results_sequence_duration() -> float:
	return RESULTS_SEQUENCE_DURATION

func is_results_sequence_active() -> bool:
	return _results_sequence_active

func _set_ctrl_rect(ctrl: Control, rect: Rect2) -> void:
	if ctrl == null:
		return
	ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ctrl.position = rect.position
	ctrl.size = rect.size

func _apply_settings_styles(compact: bool) -> void:
	var settings_scroll := get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll") as ScrollContainer
	if settings_scroll != null:
		settings_scroll.clip_contents = true
		settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		settings_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var settings_vbox := get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox") as VBoxContainer
	if settings_vbox != null:
		settings_vbox.add_theme_constant_override("separation", 8)
		settings_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var settings_title := settings_vbox.get_node_or_null("Title") as Label if settings_vbox != null else null
	if settings_title != null:
		settings_title.add_theme_font_size_override("font_size", 18 if compact else 22)
		settings_title.custom_minimum_size = Vector2(0, 24 if compact else 30)
	if lbl_ui_detail_help != null:
		lbl_ui_detail_help.add_theme_font_size_override("font_size", 11 if compact else 12)
		lbl_ui_detail_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tab_row := get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/TabRow") as HBoxContainer
	if tab_row != null:
		tab_row.add_theme_constant_override("separation", 8)
		tab_row.custom_minimum_size = Vector2(0, 44)
	for row_name in ["RowMaster", "RowMusic", "RowSfx", "HapticsRow"]:
		var row := get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/" + row_name) as HBoxContainer
		if row != null:
			row.add_theme_constant_override("separation", 8)
			row.custom_minimum_size = Vector2(0, 44)
			for ch in row.get_children():
				if ch is Control:
					(ch as Control).custom_minimum_size = Vector2((ch as Control).custom_minimum_size.x, 44)
					if ch is Label:
						(ch as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for cb in [check_mute, check_haptics, check_reduce_motion, check_shake]:
		if cb != null:
			cb.custom_minimum_size = Vector2(0, 44)
			cb.add_theme_font_size_override("font_size", 14)
			cb.set_meta("no_scale", true)
	for sb in [btn_quality_low, btn_quality_balanced, btn_quality_high, btn_hud_simple, btn_hud_pro, btn_close_settings, btn_tab_audio, btn_tab_video, btn_tab_controls, btn_tab_accessibility, btn_unlock_all_parts, btn_open_controls_from_settings, btn_replay_hints, btn_haptics_test]:
		if sb != null:
			sb.custom_minimum_size = Vector2(sb.custom_minimum_size.x, 44)
			sb.add_theme_font_size_override("font_size", 13 if compact else 14)
			sb.set_meta("no_scale", true)
	for hdr in ["LblAudio", "LblGraphics", "LblHud", "LblControlsTab", "LblAccessibility"]:
		var hl := settings_vbox.get_node_or_null(hdr) as Label if settings_vbox != null else null
		if hl != null:
			hl.custom_minimum_size = Vector2(0, 14)

func _layout_responsive() -> void:
	if not is_node_ready():
		return
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280, 720)
	var compact := vp.x <= 900.0 or vp.y <= 480.0
	var phone := vp.x <= 900.0
	if _hangar_2d != null and is_instance_valid(_hangar_2d) and _hangar_2d.visible:
		_hangar_2d.apply_layout(vp)
	# Title panel: left glass card on desktop, full-width sheet on phone.
	var title_panel := get_node_or_null("TitleScreen/Panel") as Control
	if title_panel != null:
		if compact:
			_set_ctrl_rect(title_panel, Rect2(4, 2, vp.x - 8, vp.y - 4))
		else:
			var w := minf(720.0, vp.x * 0.52)
			_set_ctrl_rect(title_panel, Rect2(48, 44, w, vp.y - 88))
		var tsb := title_panel.get_theme_stylebox("panel")
		if tsb is StyleBoxFlat:
			var tm := 2.0 if compact else 16.0
			var td := (tsb as StyleBoxFlat).duplicate() as StyleBoxFlat
			td.content_margin_left = tm
			td.content_margin_right = tm
			td.content_margin_top = tm
			td.content_margin_bottom = tm
			if not compact:
				td.bg_color = Color(td.bg_color.r, td.bg_color.g, td.bg_color.b, 0.94)
			title_panel.add_theme_stylebox_override("panel", td)
	var title_vbox := get_node_or_null("TitleScreen/Panel/VBox") as VBoxContainer
	if title_vbox != null:
		title_vbox.add_theme_constant_override("separation", 2 if compact else 6)
	# Title typography and redundant legacy lines on compact.
	var title_lbl := get_node_or_null("TitleScreen/Panel/VBox/Title") as Label
	if title_lbl != null:
		title_lbl.add_theme_font_size_override("font_size", 32 if compact else 44)
	var sub_lbl := get_node_or_null("TitleScreen/Panel/VBox/Subtitle") as Label
	if sub_lbl != null:
		sub_lbl.add_theme_font_size_override("font_size", 13 if compact else 17)
	for path in ["LblMissionInfo", "LblRocketInfo", "LblProgress", "Brief"]:
		var lbl := get_node_or_null("TitleScreen/Panel/VBox/" + path) as Control
		if lbl != null:
			lbl.visible = not compact
	if mission_cards != null:
		mission_cards.custom_minimum_size = Vector2(0, 76 if compact else 104)
		# R1 Title removes the old mission cards; keep the legacy node hidden.
		mission_cards.visible = false
	if _resume_btn_title != null:
		_resume_btn_title.custom_minimum_size = Vector2(0, 88.0)
	if _resume_btn_mc != null:
		_resume_btn_mc.custom_minimum_size = Vector2(0, 88.0)
	for pname in ["LblPauseSub", "LblFPS", "LblRenderStats"]:
		var plbl := get_node_or_null("PauseMenu/Panel/VBox/" + pname) as Control
		if plbl != null:
			plbl.visible = not compact
	# Pause panel (legacy panel stays hidden under the Round 14 PauseArt sheet).
	var pause_panel := get_node_or_null("PauseMenu/Panel") as Control
	if pause_panel != null:
		pause_panel.visible = false
		if compact:
			_set_ctrl_rect(pause_panel, Rect2(12, 8, vp.x - 24, vp.y - 29))
		else:
			_set_ctrl_rect(pause_panel, Rect2((vp.x - 560.0) * 0.5, (vp.y - 600.0) * 0.5, 560, 600))
	# Settings panel. Compact and safe-rect fit, tab content scrolls in its own ScrollContainer.
	var settings_p := get_node_or_null("PauseMenu/SettingsPanel/Panel") as Control
	if settings_p != null:
		var sp_safe: Rect2 = SafeArea.for_viewport(vp)
		if compact:
			var pm: float = 8.0
			_set_ctrl_rect(settings_p, Rect2(sp_safe.position.x + pm, sp_safe.position.y + pm, maxf(300.0, sp_safe.size.x - pm * 2.0), maxf(240.0, sp_safe.size.y - pm * 2.0)))
		else:
			var sw := minf(680.0, maxf(320.0, sp_safe.size.x - 48.0))
			var sh := minf(680.0, maxf(300.0, sp_safe.size.y - 40.0))
			_set_ctrl_rect(settings_p, Rect2(sp_safe.position.x + (sp_safe.size.x - sw) * 0.5, sp_safe.position.y + (sp_safe.size.y - sh) * 0.5, sw, sh))
		var ssb := settings_p.get_theme_stylebox("panel")
		if ssb is StyleBoxFlat:
			var sm := 8.0 if compact else 16.0
			(ssb as StyleBoxFlat).content_margin_left = sm
			(ssb as StyleBoxFlat).content_margin_right = sm
			(ssb as StyleBoxFlat).content_margin_top = sm
			(ssb as StyleBoxFlat).content_margin_bottom = sm
		if not _settings_styles_ready or _settings_styles_compact != compact:
			_settings_styles_ready = true
			_settings_styles_compact = compact
			_apply_settings_styles(compact)
	_layout_top_message_lane()
	# Controls panel.
	var controls_p := get_node_or_null("ControlsPanel/Panel") as Control
	if controls_p != null:
		if compact:
			_set_ctrl_rect(controls_p, Rect2(8, 4, vp.x - 16, vp.y - 8))
		else:
			var cw := minf(700.0, vp.x - 48.0)
			var ch := minf(600.0, vp.y - 40.0)
			_set_ctrl_rect(controls_p, Rect2((vp.x - cw) * 0.5, (vp.y - ch) * 0.5, cw, ch))
		var csb := controls_p.get_theme_stylebox("panel")
		if csb is StyleBoxFlat:
			var cm := 8.0 if compact else 16.0
			(csb as StyleBoxFlat).content_margin_left = cm
			(csb as StyleBoxFlat).content_margin_right = cm
			(csb as StyleBoxFlat).content_margin_top = cm
			(csb as StyleBoxFlat).content_margin_bottom = cm
	var help_vbox := get_node_or_null("ControlsPanel/Panel/VBox") as VBoxContainer
	if help_vbox != null:
		help_vbox.add_theme_constant_override("separation", 4 if compact else 6)
	var help_title := get_node_or_null("ControlsPanel/Panel/VBox/Title") as Label
	if help_title != null:
		help_title.add_theme_font_size_override("font_size", 24 if compact else 28)
	if btn_close_controls != null:
		btn_close_controls.custom_minimum_size = Vector2(maxf(88.0, btn_close_controls.custom_minimum_size.x), 88.0)
	# Results panel.
	var results_p := get_node_or_null("ResultsScreen/Panel") as Control
	if results_p != null:
		if compact:
			_set_ctrl_rect(results_p, Rect2(4, 2, vp.x - 8, vp.y - 4))
		else:
			var rw := minf(800.0, vp.x - 48.0)
			var rh := minf(660.0, vp.y - 40.0)
			_set_ctrl_rect(results_p, Rect2((vp.x - rw) * 0.5, (vp.y - rh) * 0.5, rw, rh))
		var rsb := results_p.get_theme_stylebox("panel")
		if rsb is StyleBoxFlat:
			var rm := 2.0 if compact else 16.0
			(rsb as StyleBoxFlat).content_margin_left = rm
			(rsb as StyleBoxFlat).content_margin_right = rm
			(rsb as StyleBoxFlat).content_margin_top = rm
			(rsb as StyleBoxFlat).content_margin_bottom = rm
	var res_vbox := get_node_or_null("ResultsScreen/Panel/VBox") as VBoxContainer
	if res_vbox != null:
		res_vbox.add_theme_constant_override("separation", 0 if compact else 4)
	if stats_row != null:
		stats_row.visible = not compact
	if outcome_card != null:
		outcome_card.visible = not compact
	var res_title := get_node_or_null("ResultsScreen/Panel/VBox/LblResultTitle") as Label
	if res_title != null:
		res_title.add_theme_font_size_override("font_size", 28 if compact else 32)
	var res_cause := get_node_or_null("ResultsScreen/Panel/VBox/LblResultCause") as Label
	if res_cause != null:
		res_cause.add_theme_font_size_override("font_size", 14 if compact else 16)
		res_cause.custom_minimum_size = Vector2(0 if compact else 680, 0)
	var res_details := get_node_or_null("ResultsScreen/Panel/VBox/LblResultDetails") as Label
	if res_details != null:
		res_details.add_theme_font_size_override("font_size", 10 if compact else 11)
		res_details.custom_minimum_size = Vector2(0 if compact else 680, 0)
	var res_next := get_node_or_null("ResultsScreen/Panel/VBox/LblResultNext") as Label
	if res_next != null:
		res_next.add_theme_font_size_override("font_size", 13 if compact else 15)
		res_next.custom_minimum_size = Vector2(0 if compact else 680, 0)
		res_next.visible = not compact
	for dbg_name in ["LblDebriefNumbers", "LblDebriefHint"]:
		var dbg := get_node_or_null("ResultsScreen/Panel/VBox/" + dbg_name) as Label
		if dbg != null:
			dbg.add_theme_font_size_override("font_size", 11 if compact else (17 if dbg_name == "LblDebriefNumbers" else 12))
			dbg.autowrap_mode = TextServer.AUTOWRAP_OFF if compact else TextServer.AUTOWRAP_WORD_SMART
	# Mission Control responsive tweaks.
	if _mission_control != null:
		var margin := _mission_control.get_node_or_null("Margin") as MarginContainer
		if margin != null:
			margin.add_theme_constant_override("margin_left", 4 if compact else 20)
			margin.add_theme_constant_override("margin_right", 4 if compact else 20)
			margin.add_theme_constant_override("margin_top", 2 if compact else 16)
			margin.add_theme_constant_override("margin_bottom", 2 if compact else 16)
		var mc_panel := _mission_control.find_child("MainPanel", true, false) as PanelContainer
		if mc_panel != null:
			var msb := mc_panel.get_theme_stylebox("panel")
			if msb is StyleBoxFlat:
				var mm := 4.0 if compact else 16.0
				(msb as StyleBoxFlat).content_margin_left = mm
				(msb as StyleBoxFlat).content_margin_right = mm
				(msb as StyleBoxFlat).content_margin_top = mm
				(msb as StyleBoxFlat).content_margin_bottom = mm
		var mc_root := _mission_control.find_child("Root", true, false) as VBoxContainer
		if mc_root != null:
			mc_root.add_theme_constant_override("separation", 4 if compact else 8)
		var mc_header := _mission_control.find_child("Header", true, false) as HBoxContainer
		if mc_header != null:
			mc_header.add_theme_constant_override("separation", 6 if compact else 10)
		var mc_body := _mission_control.find_child("Body", true, false) as HBoxContainer
		if mc_body != null:
			mc_body.add_theme_constant_override("separation", 6 if compact else 10)
		var left := _mission_control.find_child("LeftColumn", true, false) as Control
		if left != null:
			left.custom_minimum_size = Vector2(280 if compact else 430, 0)
		var map_hint := _mission_control.find_child("LblMapHint", true, false) as Control
		if map_hint != null:
			map_hint.visible = not compact
		for pid in _planet_buttons.keys():
			var pb: Button = _planet_buttons[pid]
			if pb != null:
				pb.custom_minimum_size = Vector2(52 if compact else 72, 44 if compact else 58)
				pb.add_theme_font_size_override("font_size", 10 if compact else 11)
		if _lbl_planet_line != null:
			_lbl_planet_line.custom_minimum_size = Vector2(0, 0)
		if _lbl_planet_subtitle != null:
			_lbl_planet_subtitle.custom_minimum_size = Vector2(0, 0)
		if _lbl_planet_stats != null:
			_lbl_planet_stats.custom_minimum_size = Vector2(0, 0)
		if _lbl_planet_desc != null:
			_lbl_planet_desc.custom_minimum_size = Vector2(0, 0)
		if _lbl_planet_facts != null:
			_lbl_planet_facts.custom_minimum_size = Vector2(0, 0)
		if _lbl_rocket_compat != null:
			_lbl_rocket_compat.custom_minimum_size = Vector2(0, 0)
	# Rebuild title cards with compact sizing.
	if _title_cards_built:
		_refresh_title_cards()
	if _interplanetary_ui != null and is_instance_valid(_interplanetary_ui):
		if _interplanetary_ui.has_method("apply_layout"):
			_interplanetary_ui.apply_layout(vp)
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui):
		if _tech_tree_ui.has_method("apply_layout"):
			_tech_tree_ui.apply_layout(vp)
	if _campaign_view != null:
		_layout_campaign_view(vp, compact)
	if _r13 != null:
		_r13.apply_layout(vp, compact)
	if _r18_title != null:
		_r18_title.apply_layout(vp)
	if _r21_mc != null and _r21_mc.is_inside_tree():
		_r21_mc.apply_layout(vp)
	if _r22_campaign != null and is_instance_valid(_r22_campaign):
		_r22_campaign.apply_layout(vp)
	if _launch_sheet != null and is_instance_valid(_launch_sheet):
		_launch_sheet.apply_layout(vp)
	if _r22_results != null and is_instance_valid(_r22_results):
		_r22_results.apply_layout(vp)
	if _r14_pause != null and is_instance_valid(_r14_pause):
		_r14_pause.apply_layout(vp)

func _set_quality(index: int) -> void:
	_set_tier(QualityTier.tier_for_option(index))

## Public for the pause settings rows and for headless tier checks.
func _set_tier(tier: int) -> void:
	if not is_instance_valid(game_manager):
		return
	var main_node := game_manager.get_parent()
	QualityTier.apply(tier, main_node, self)
	_apply_backdrop_quality()
	if title_scene != null and title_scene.has_method("set_tier"):
		title_scene.set_tier(int(QualityTier.current_tier))
	var q := QualityTier.tier_label(int(QualityTier.current_tier)).to_lower()
	if SettingsStore.QUALITY_VALUES.has(q):
		SettingsStore.set_quality(q)
	_last_render_stats = ""
	_refresh_quality_ui()
	_update_render_stats()
	if _r13 != null:
		_r13.apply_tier(tier)
	if _r18_title != null:
		_r18_title.apply_tier(tier)
	if _r14_pause != null and is_instance_valid(_r14_pause):
		_r14_pause.apply_tier(tier)
	if _tech_tree_ui != null and is_instance_valid(_tech_tree_ui) and _tech_tree_ui.r14_art != null:
		_tech_tree_ui.r14_art.apply_tier(tier)
	if _help_screen != null and is_instance_valid(_help_screen) and _help_screen.r14_art != null:
		_help_screen.r14_art.apply_tier(tier)
	if _builder != null and is_instance_valid(_builder) and _builder.has_method("apply_round14_tier"):
		_builder.apply_round14_tier(tier)
