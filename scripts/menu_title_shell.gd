extends Control

## Round 53: title-shell script. It holds only the pre-title boot code; after
## title_screen_shown boot_after_title() swaps to menu_controller_full.gd.
## The small script keeps the first-frame parse cheap on the Intel Mac.
## Heavy non-title functions here are stubs; the full script replaces them.

static var _lazy_scripts: Dictionary = {}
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
@onready var btn_close_controls: Button = $ControlsPanel/Panel/VBox/BtnClose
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
var _builder: Control = null
var _hangar_editor: Control = null
var _agency: Control = null
var _hangar_2d: Control = null
var _last_hangar_launch_design: Dictionary = {}
var _builder_return_screen: String = "title"
var _interplanetary_ui: Control = null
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
const TITLE_FADE_MS := 900
const RESULTS_SEQUENCE_DURATION := 3.2
var _title_fade_elapsed: float = 0.0
var _title_fade_active: bool = false
var _results_sequence_elapsed: float = 0.0
var _results_sequence_active: bool = false
var _settings_tab: String = "audio"
var _title_cards_built: bool = false
var _lbl_launch_blocked: Label = null
var _lbl_launch_blocked_mc: Label = null
var _top_message_lane: Panel = null
var _lbl_top_message: Label = null
var _btn_top_message_builder: Button = null
var btn_unlock_all_parts: Button = null
var _launch_block_message: String = ""
var _blocked_beat_active: bool = false
var _blocked_beat_elapsed: float = 0.0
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
var _launch_sheet = null
var _pending_sheet_mission: String = ""
var _r22_results = null
var _r14_pause = null
var _r20_results: Control = null
var _launch_screen: Control = null
var _launch_runner: Node = null
var _launch_job_done: bool = false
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

static func _b(v) -> bool:
	return true if v else false


static func _lazy_script(path: String) -> Script:
	var s = _lazy_scripts.get(path)
	if s == null:
		s = load(path)
		_lazy_scripts[path] = s
	return s


func _enter_tree() -> void:
	# Direct scene instantiation (tests and legacy callers) needs the full script
	# before the normal ready notification runs once.
	if not _is_staged_boot():
		var gm_keep = game_manager
		var full_script = load("res://scripts/menu_controller.gd")
		if full_script != null:
			set_script(full_script)
			game_manager = gm_keep
			if not is_instance_valid(game_manager):
				game_manager = get_node_or_null("../../GameManager") as Node

func _ready() -> void:
	if _is_staged_boot():
		return
	var gm_keep = game_manager
	var full_script = load("res://scripts/menu_controller.gd")
	if full_script != null:
		set_script(full_script)
		if is_instance_valid(gm_keep):
			game_manager = gm_keep
		else:
			game_manager = get_node_or_null("../../GameManager")
		notification(NOTIFICATION_READY)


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


func _cancel_deferred_hidden_prebuild(reason: String) -> void:
	if not _hidden_prebuild_running and _hidden_prebuild_stage < 0:
		return
	_hidden_prebuild_running = false
	_hidden_prebuild_cancelled += 1
	LoadingTrace.mark("deferred_hidden_abort", {"reason": reason, "stage": _hidden_prebuild_stage})


func _ensure_hidden_screens_built() -> void:
	pass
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
	pass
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


func _ensure_help_screen() -> void:
	pass
func _hud_node() -> Node:
	if is_instance_valid(game_manager) and "hud_controller" in game_manager:
		return game_manager.hud_controller
	return null


func restore_saved_selection_ui() -> void:
	if is_instance_valid(game_manager) and game_manager.has_method("restore_saved_selection"):
		game_manager.restore_saved_selection()
	_sync_from_game_manager()
	_refresh_all()


func _play_ui(event_name: String) -> void:
	pass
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


func _start_blocked_beat() -> void:
	pass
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
	pass
func _update_launch_blocked_labels() -> void:
	pass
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
	pass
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


static func default_quality_index(is_phone: bool) -> int:
	return QualityTier.option_index_for_tier(QualityTier.resolve_default_tier(is_phone))


static func quality_tiers_for_platform(is_web: bool) -> Array:
	if is_web:
		return [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED]
	var out: Array = []
	for t in QualityTier.platform_tiers():
		out.append(int(t))
	return out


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


func show_help_article(article_id: String = "") -> bool:
	return false
func _connect_game_signals() -> void:
	pass
func _ensure_tech_tree() -> void:
	pass
func _open_tech_tree() -> void:
	pass
func _on_tech_tree_closed() -> void:
	pass
func _on_tech_tree_help_requested() -> void:
	pass
func _ensure_builder() -> void:
	pass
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


func _open_hangar_2d(target_id: String = "") -> void:
	pass
func _ensure_launch_sheet() -> void:
	pass
func open_launch_sheet(mission_id: String = "", return_screen: String = "title") -> void:
	pass
func _ensure_round14_pause() -> void:
	pass
func _ensure_round13_ui() -> void:
	pass
func _ensure_round22_campaign() -> void:
	pass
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
	pass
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
	pass
func _open_builder(return_screen: String) -> void:
	pass
func _legacy_builder_flag() -> bool:
	return false
func _ensure_hangar_editor() -> void:
	pass
func _ensure_agency() -> void:
	pass
func _agency_step_for_context(return_screen: String = "") -> int:
	return 0
func _open_editor(return_screen: String) -> void:
	pass
func _on_agency_launch_handoff(step_num: int) -> void:
	pass
func _ensure_interplanetary() -> void:
	pass
func _open_interplanetary(mission_id: String = "I01") -> void:
	pass
func _open_interplanetary_preview(mission_id: String) -> void:
	pass
func _on_interplanetary_back_to_campaign(mission_id: String) -> void:
	pass
func _on_interplanetary_closed() -> void:
	pass
func _build_mission_control() -> void:
	pass
func _mc_launch_button() -> Button:
	if _mission_control == null:
		return null
	return _mission_control.find_child("BtnLaunchSelected", true, false) as Button


func _open_mission_control() -> void:
	pass
func _set_world_visible_for_menu(vis: bool) -> void:
	pass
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


func _on_game_mission_changed(mission_id: String) -> void:
	pass
func _build_campaign_view(mc: Control) -> void:
	pass
func _layout_campaign_view(_vp: Vector2, compact: bool) -> void:
	pass
func _refresh_campaign_view() -> void:
	pass
func _build_campaign_card(view: Dictionary, compact: bool, wrap_cols: int) -> Button:
	return null
func _open_campaign(focus_mission_id: String = "") -> void:
	pass
func _on_campaign_card_pressed(step_num: int) -> void:
	pass
func _launch_campaign_mission(mid: String, step_num: int) -> void:
	pass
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


func _refresh_mission_control() -> void:
	pass
func _update_planet_buttons() -> void:
	pass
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
	pass
func _rebuild_mission_list(planet: Dictionary) -> void:
	pass
func _build_mission_button(mission: Dictionary, planet: Dictionary, selected: bool) -> Button:
	return null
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
	pass
func _selected_mission_safe() -> Dictionary:
	if is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission"):
		var m = game_manager.get_selected_mission()
		if m is Dictionary and not (m as Dictionary).is_empty():
			return m as Dictionary
	return MissionCatalogScript.get_mission(str(MissionCatalogScript.get_default_id()))


func _current_design_safe() -> Resource:
	if is_instance_valid(game_manager) and game_manager.has_method("get_rocket_design"):
		var d = game_manager.get_rocket_design()
		if d != null:
			return d
	return _lazy_script("res://scripts/rocket_design.gd").default_design()


func _planet_from_mission(mission: Dictionary) -> Dictionary:
	var planet = mission.get("planet", null)
	if planet is Dictionary and not (planet as Dictionary).is_empty():
		return planet as Dictionary
	return _lazy_script("res://scripts/planet_catalog.gd").get_planet(str(mission.get("planet_id", "earth")))


func _planet_completed(planet_id: String) -> bool:
	var missions: Array = MissionCatalogScript.get_missions_for_planet(planet_id)
	for mission in missions:
		if mission is Dictionary and ProfileScript.is_completed(str((mission as Dictionary).get("id", ""))):
			return true
	return false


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


func _apply_primary_button(btn: Button, text_color: Color = Color(0.10, 0.08, 0.06)) -> void:
	if btn == btn_launch and _r18_title != null:
		_r18_title.style_primary(btn)
		return
	InterfaceStyle.apply_primary(btn, text_color)


func _style_muted_button(btn: Button, selected: bool = false) -> void:
	InterfaceStyle.apply_secondary(btn, selected)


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


func _set_ctrl_rect(ctrl: Control, rect: Rect2) -> void:
	pass
func _apply_settings_styles(compact: bool) -> void:
	pass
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


func _on_top_message_builder_pressed() -> void:
	pass

func _on_dev_unlock_pressed() -> void:
	pass

func _on_hangar_2d_closed() -> void:
	pass

func _on_resume_flight_pressed() -> void:
	pass

func _on_offer_assist_pressed() -> void:
	pass

func _on_mission_pressed(mission_id: String) -> void:
	pass

func _enter_title_card_id(instance_id: int, index: int) -> void:
	pass

func _connect_signals() -> void:
	pass

## Round 53: swap to the full script once the title is on screen.
func boot_after_title() -> void:
	if not _is_staged_boot():
		return
	var full_script = load("res://scripts/menu_controller.gd")
	if full_script == null:
		return
	var saved: Dictionary = {}
	for p in get_property_list():
		if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			saved[p.name] = get(p.name)
	set_script(full_script)
	notification(NOTIFICATION_READY)
	for k in saved:
		set(k, saved[k])
	set("_title_after_shown", true)
	call("_connect_signals")
	call("_ensure_help_screen")
	if get("_r13") == null or not is_instance_valid(get("_r13")):
		set("_r13", load("res://scripts/round13_ui.gd").new(self))
	call("_refresh_title_cards")
