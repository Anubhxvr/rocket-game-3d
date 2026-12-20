extends Control
## Round 34 Space Agency flow: entry, one 1.6 s fly-in per session (tap to
## skip, reduced-motion path), mission board, exit and launch hand-off.
## The editor is the existing HangarEditor and the 3D scene is the same
## HangarScene; this script only hosts them inside the Agency set.

signal closed
signal launch_handoff_requested

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const QualityTier = preload("res://scripts/quality_tier.gd")
const UiDepth = preload("res://scripts/ui_depth.gd")
const MotionScript = preload("res://scripts/motion.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const InterplanetaryRulesScript = preload("res://scripts/interplanetary_rules.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const DesignScript = preload("res://scripts/rocket_design.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const ContentDBScript = preload("res://scripts/content_db.gd")

const FLYIN_DURATION := 1.6
const FADE_DURATION := 0.24
const REDUCED_DURATION := 0.12
const TOP_H := 44.0
const BOARD_H := 62.0

static var _session_flyin_played: bool = false

var editor = null
var game_manager = null
var agency_set: Node3D = null
var mission_board: Panel = null
var lbl_step: Label = null
var lbl_world: Label = null
var lbl_dv: Label = null
var lbl_reason: Label = null
var board_layout_callback: Callable = Callable()
var focus_step: int = 0
var safe_rect_override: Rect2 = Rect2()
var transition_active: bool = false
var transition_mode: String = ""
var transition_elapsed: float = 0.0
var transition_duration: float = 0.0
var last_transition_mode: String = ""
var last_transition_skipped: bool = false
var last_board_data: Dictionary = {}
var launch_handler: Callable = Callable()
var closed_handler: Callable = Callable()
var _cam_start: Vector3 = Vector3.ZERO
var _cam_mid_target: Vector3 = Vector3.ZERO
var _cam_end_pos: Vector3 = Vector3.ZERO
var _cam_end_target: Vector3 = Vector3.ZERO
var _back_screen: String = "mission_control"
var _bound_editor: Control = null
var _board_built: bool = false

func _init() -> void:
	name = "SpaceAgency"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

static func reset_session_for_tests() -> void:
	_session_flyin_played = false

static func flyin_played_this_session() -> bool:
	return _session_flyin_played

func _ready() -> void:
	if agency_set == null:
		agency_set = get_node_or_null("AgencySet") as Node3D
	if not is_connected("resized", Callable(self, "_on_resized")):
		resized.connect(_on_resized)

func _on_resized() -> void:
	if visible and editor != null and is_instance_valid(editor):
		apply_safe_area(editor._vp)

## Bind the one existing HangarEditor (and through it the one HangarScene).
func setup(p_editor, p_gm, p_launch_handler: Callable = Callable(), p_closed_handler: Callable = Callable()) -> void:
	if agency_set == null:
		agency_set = get_node_or_null("AgencySet") as Node3D
	editor = p_editor
	game_manager = p_gm
	launch_handler = p_launch_handler
	closed_handler = p_closed_handler
	if editor == null:
		return
	if editor.get_parent() != self:
		if editor.get_parent() != null:
			editor.get_parent().remove_child(editor)
		add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ensure_board()
	if _bound_editor != editor:
		_bound_editor = editor
		editor.set_agency_mode(true)
		editor.board_layout_callback = Callable(self, "layout_mission_board")
		editor.refresh_callback = Callable(self, "refresh_mission_board")
		editor.closed.connect(_on_editor_closed)
		editor.launch_requested.connect(_on_launch_requested)

func _on_editor_closed() -> void:
	visible = false
	transition_active = false
	editor.interaction_enabled = true
	editor.modulate = Color.WHITE
	closed.emit()
	if closed_handler.is_valid():
		closed_handler.call()

## Entry from Mission Control Build or a campaign card / Builder button.
func enter_agency(return_screen: String = "mission_control", step_num: int = 0, preload_design = null) -> void:
	_back_screen = return_screen
	focus_step = step_num
	visible = true
	editor.visible = true
	editor.set_agency_mode(true)
	editor.open_editor(preload_design)
	# open_editor builds the scene on first open; attach the procedural set.
	_attach_set()
	apply_safe_area(editor._vp)
	refresh_mission_board()
	editor.apply_layout(editor._vp)
	_start_transition()

func set_safe_area_world(rect: Rect2) -> void:
	safe_rect_override = rect
	if visible and editor != null and is_instance_valid(editor):
		apply_safe_area(editor._vp)

func apply_safe_area(vp: Vector2) -> void:
	if editor == null or not is_instance_valid(editor):
		return
	var rect := Rect2(0, 0, vp.x, vp.y)
	if safe_rect_override.size.x > 1.0 and safe_rect_override.size.y > 1.0:
		rect = safe_rect_override
	else:
		var ds := DisplayServer.get_display_safe_area()
		var win := DisplayServer.window_get_size()
		if ds.size.x > 1 and ds.size.y > 1 and win.x > 0 and win.y > 0:
			var sx: float = vp.x / float(win.x)
			var sy: float = vp.y / float(win.y)
			rect = Rect2(float(ds.position.x) * sx, float(ds.position.y) * sy, float(ds.size.x) * sx, float(ds.size.y) * sy)
	editor.safe_area_world = rect
	editor.apply_layout(vp)

func _attach_set() -> void:
	if editor == null or editor.scene == null or agency_set == null:
		return
	if agency_set.get_parent() != editor.scene:
		if agency_set.get_parent() != null:
			agency_set.get_parent().remove_child(agency_set)
		editor.scene.add_child(agency_set)
	var want_tier: int = int(QualityTier.current_tier)
	if not bool(agency_set.get("built")) or int(agency_set.get("tier")) != want_tier or absf(float(agency_set.get("stage_h")) - float(editor.scene.stage_height)) > 8.0:
		agency_set.build_for(editor.scene, want_tier)
	editor.scene.set_agency_mode(true)

func set_tier(tier: int) -> void:
	if editor != null and editor.scene != null and agency_set != null:
		agency_set.build_for(editor.scene, tier)

# ---------------------------------------------------------------- transitions

func _start_transition() -> void:
	last_transition_skipped = false
	if editor.scene == null:
		transition_active = false
		return
	var end_pose: Dictionary = editor.scene.base_camera_pose()
	_cam_end_pos = end_pose.get("position", Vector3.ZERO)
	_cam_end_target = end_pose.get("target", Vector3.ZERO)
	var reduced: bool = MotionScript.is_reduced()
	if not _session_flyin_played and not reduced:
		_session_flyin_played = true
		transition_mode = "flyin"
		last_transition_mode = "flyin"
		transition_duration = FLYIN_DURATION
		transition_elapsed = 0.0
		_cam_start = editor.scene.to_global(agency_set.flyin_start_local())
		_cam_mid_target = editor.scene.to_global(agency_set.flyin_mid_target_local())
		editor.scene.set_camera_pose(_cam_start, _cam_mid_target)
		editor.interaction_enabled = false
		editor.modulate = Color.WHITE
		board_layout_callback = Callable(self, "layout_mission_board")
		if mission_board != null:
			mission_board.modulate = Color.WHITE
		transition_active = true
	elif not _session_flyin_played and reduced:
		_session_flyin_played = true
		transition_mode = "reduced"
		last_transition_mode = "reduced"
		transition_duration = REDUCED_DURATION
		transition_elapsed = 0.0
		editor.scene.set_camera_pose(_cam_end_pos, _cam_end_target)
		editor.interaction_enabled = false
		editor.modulate = Color(1, 1, 1, 0.0)
		if mission_board != null:
			mission_board.modulate = Color(1, 1, 1, 0.0)
		transition_active = true
	else:
		transition_mode = "fade"
		last_transition_mode = "fade"
		transition_duration = FADE_DURATION
		transition_elapsed = 0.0
		editor.scene.set_camera_pose(_cam_end_pos, _cam_end_target)
		editor.interaction_enabled = true
		editor.modulate = Color(1, 1, 1, 0.0)
		if mission_board != null:
			mission_board.modulate = Color(1, 1, 1, 0.0)
		transition_active = true

func skip_transition() -> void:
	if not transition_active:
		return
	last_transition_skipped = true
	_finish_transition()

func _finish_transition() -> void:
	transition_active = false
	editor.interaction_enabled = true
	editor.modulate = Color.WHITE
	if mission_board != null:
		mission_board.modulate = Color.WHITE
	if editor.scene != null:
		editor.scene.set_camera_pose(_cam_end_pos, _cam_end_target)

func _process(delta: float) -> void:
	if not transition_active or editor == null or not is_instance_valid(editor):
		return
	transition_elapsed += delta
	var t: float = clampf(transition_elapsed / maxf(0.01, transition_duration), 0.0, 1.0)
	if transition_mode == "flyin":
		var e: float = t * t * (3.0 - 2.0 * t)
		var pos: Vector3 = _cam_start.lerp(_cam_end_pos, e)
		var tgt: Vector3 = _cam_mid_target.lerp(_cam_end_target, e)
		if editor.scene != null:
			editor.scene.set_camera_pose(pos, tgt)
	elif transition_mode == "fade" or transition_mode == "reduced":
		var a: float = t if transition_mode == "fade" else minf(1.0, t)
		editor.modulate = Color(1, 1, 1, a)
		if mission_board != null:
			mission_board.modulate = Color(1, 1, 1, a)
	if t >= 1.0:
		_finish_transition()

func _input(event: InputEvent) -> void:
	if not visible or not transition_active:
		return
	var tap := false
	if event is InputEventScreenTouch:
		tap = (event as InputEventScreenTouch).pressed
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		tap = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventKey:
		tap = (event as InputEventKey).pressed
	if tap:
		skip_transition()
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- mission board

func _ensure_board() -> void:
	if _board_built or editor == null or editor.ui == null:
		return
	_board_built = true
	mission_board = Panel.new()
	mission_board.name = "AgencyMissionBoard"
	mission_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mission_board.add_theme_stylebox_override("panel", Kit.panel_box(false, T.A_RADIUS_CARD, 8.0))
	editor.ui.add_child(mission_board)
	lbl_step = _mk_label("BoardStep", "STEP 1", 11, T.A_TEXT1, true)
	mission_board.add_child(lbl_step)
	lbl_world = _mk_label("BoardWorld", "Earth", 10, T.A_TEXT2, false)
	mission_board.add_child(lbl_world)
	lbl_dv = _mk_label("BoardDv", "Needs 0 m/s", 10, T.A_TEXT1, true)
	mission_board.add_child(lbl_dv)
	lbl_reason = _mk_label("BoardReason", "", 9, T.A_TEXT2, false)
	lbl_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_reason.clip_text = true
	mission_board.add_child(lbl_reason)

func _mk_label(nm: String, text: String, px: int, color: Color, display_font: bool) -> Label:
	var l := Label.new()
	l.name = nm
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", T.a_display_font() if display_font else T.a_body_font(false))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func layout_mission_board() -> void:
	if mission_board == null or editor == null:
		return
	var W: float = editor.last_safe_rect.size.x if editor.last_safe_rect.size.x > 1.0 else editor._vp.x
	var compact: bool = W <= 900.0
	var left_w: float = 160.0 if not compact else 152.0
	var right_w: float = 284.0 if not compact else 252.0
	var gap: float = 8.0
	var bx: float = left_w + gap * 2.0
	var by: float = TOP_H + 4.0
	var bw: float = maxf(210.0, W - bx - right_w - 24.0)
	var bh: float = BOARD_H if compact else 68.0
	mission_board.position = Vector2(bx, by)
	mission_board.size = Vector2(bw, bh)
	editor.agency_board_height = bh
	var pad := 8.0
	lbl_step.position = Vector2(pad, 1.0)
	lbl_step.size = Vector2(maxf(80.0, bw * 0.52), 20.0)
	lbl_world.position = Vector2(bw * 0.54, 1.0)
	lbl_world.size = Vector2(maxf(40.0, bw * 0.18), 20.0)
	lbl_dv.position = Vector2(bw - pad - 96.0, 1.0)
	lbl_dv.size = Vector2(88.0, 20.0)
	lbl_reason.position = Vector2(pad, 20.0)
	lbl_reason.size = Vector2(bw - pad * 2.0, maxf(20.0, bh - 22.0))

func set_board_step(step_num: int) -> void:
	focus_step = step_num
	refresh_mission_board()

func _resolve_step() -> Dictionary:
	if focus_step > 0:
		var st: Dictionary = CampaignLadderScript.get_step(focus_step)
		if not st.is_empty():
			return st
	var mid := ""
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission_id"):
		mid = str(game_manager.get_selected_mission_id())
	if mid != "":
		var st2: Dictionary = CampaignLadderScript.get_step_by_mission(mid)
		if not st2.is_empty():
			return st2
	var summary: Dictionary = ProgressionScript.campaign_summary()
	var next_id := str(summary.get("next_mission_id", ""))
	var st3: Dictionary = CampaignLadderScript.get_step_by_mission(next_id)
	if not st3.is_empty():
		return st3
	return CampaignLadderScript.get_step(1)

func _current_design():
	if editor != null and editor.model != null and editor.model.design != null:
		return editor.model.design
	if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("get_rocket_design"):
		return game_manager.get_rocket_design()
	return DesignScript.default_design()

func board_data_for_step(step_num: int) -> Dictionary:
	var st: Dictionary = CampaignLadderScript.get_step(step_num)
	if st.is_empty():
		return {}
	return _board_data_for(st)

func _board_data_for(st: Dictionary) -> Dictionary:
	var design = _current_design()
	var mid := str(st.get("mission_id", ""))
	var step_num := int(st.get("step", 0))
	var label := str(st.get("label", mid))
	var title := str(st.get("title", ""))
	var world := str(st.get("world", ""))
	var dv_budget := float(st.get("dv_budget", 0.0))
	var display_name := str(st.get("mission_name", "%s %s" % [label, title]))
	var reason := ""
	var dname := str(design.design_name) if design != null else "Rocket"
	if design == null or not design.is_complete():
		var missing: Array = design.missing_slots() if design != null else []
		reason = "Launch blocked: %s is incomplete. Missing %s. Finish the stack in the Builder." % [dname, ", ".join(PackedStringArray(missing))]
	elif not ProgressionScript.design_selectable(design):
		reason = "Launch blocked: %s has locked parts. Choose unlocked parts in the Builder." % dname
	elif bool(st.get("interplanetary", false)):
		var plan: Dictionary = InterplanetaryRulesScript.plan(st, design)
		var feasible: bool = bool(plan.get("feasible", false))
		var can_start: bool = bool(plan.get("can_start", false))
		if not feasible or not can_start:
			var why := str(plan.get("infeasible_text", ""))
			if why == "":
				why = str(plan.get("message", ""))
			if why == "":
				why = "The design cannot make this step."
			reason = "Launch blocked: %s cannot complete %s. %s" % [dname, display_name, why]
	else:
		var def_id := "leo_earth" if mid == "earth_orbit_01" else mid
		var mdef: Dictionary = MissionDefsScript.get_def(def_id)
		if not mdef.is_empty():
			if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission_id") and str(game_manager.get_selected_mission_id()) == mid:
				if game_manager.has_method("get_launch_block_reason"):
					reason = str(game_manager.get_launch_block_reason())
				if reason == "" and game_manager.has_method("get_mission_block_reason"):
					reason = str(game_manager.get_mission_block_reason())
			if reason == "":
				var ids: Array = RocketMathScript.combo_ids_from_design(design)
				var code: int = RocketMathScript.evaluate_mission(ids, mdef)
				if code != 0:
					reason = "Launch blocked: %s cannot complete %s. %s" % [dname, display_name, MissionDefsScript.reason_text(code, mdef, design)]
	return {
		"step": step_num, "mission_id": mid, "label": label, "title": title,
		"display_name": display_name, "world": world, "world_id": str(st.get("world_id", "")),
		"dv_budget": dv_budget, "reason": reason, "launch_allowed": reason == "",
		"interplanetary": bool(st.get("interplanetary", false)),
	}

func refresh_mission_board() -> void:
	if editor == null or not is_instance_valid(editor) or editor.model == null:
		return
	if mission_board == null:
		_ensure_board()
	if mission_board == null:
		return
	var st: Dictionary = _resolve_step()
	var data: Dictionary = _board_data_for(st)
	last_board_data = data
	var reason := str(data.get("reason", ""))
	if lbl_step != null:
		lbl_step.text = "STEP %d · %s %s" % [int(data.get("step", 0)), str(data.get("label", "")), str(data.get("title", ""))]
	if lbl_world != null:
		lbl_world.text = str(data.get("world", ""))
	if lbl_dv != null:
		lbl_dv.text = "Needs %.0f m/s" % float(data.get("dv_budget", 0.0))
	if lbl_reason != null:
		lbl_reason.text = reason if reason != "" else "Ready to launch."
		lbl_reason.add_theme_color_override("font_color", T.A_TEXT2 if reason != "" else T.A_GO)
	var blocked: bool = reason != ""
	if editor.btn_use != null:
		editor.btn_use.disabled = blocked
		editor.btn_use.tooltip_text = reason
		editor.btn_use.modulate = Color(0.62, 0.66, 0.70, 1.0) if blocked else Color.WHITE

# ---------------------------------------------------------------- launch/exit

func _on_launch_requested() -> void:
	# Re-check right before any hand-off. Never start a flight the game blocks.
	refresh_mission_board()
	if not bool(last_board_data.get("launch_allowed", false)):
		return
	if game_manager != null and is_instance_valid(game_manager):
		if game_manager.has_method("get_selected_mission_id"):
			var sel := str(game_manager.get_selected_mission_id())
			var mid := str(last_board_data.get("mission_id", ""))
			if sel == mid:
				if game_manager.has_method("get_launch_block_reason") and str(game_manager.get_launch_block_reason()) != "":
					refresh_mission_board()
					return
				if game_manager.has_method("get_mission_block_reason") and str(game_manager.get_mission_block_reason()) != "":
					refresh_mission_board()
					return
	if not launch_handler.is_valid():
		return
	transition_active = false
	visible = false
	editor.visible = false
	editor.interaction_enabled = true
	editor.modulate = Color.WHITE
	if mission_board != null:
		mission_board.modulate = Color.WHITE
	launch_handoff_requested.emit()
	launch_handler.call(int(last_board_data.get("step", 0)))

func exit_agency() -> void:
	if editor != null and is_instance_valid(editor):
		editor._on_back()

func close_for_launch() -> void:
	transition_active = false
	visible = false
	if editor != null and is_instance_valid(editor):
		editor.visible = false
		editor.interaction_enabled = true
		editor.modulate = Color.WHITE
	if mission_board != null:
		mission_board.modulate = Color.WHITE

func launch_button() -> Button:
	return editor.btn_use if editor != null else null

func board_rect() -> Rect2:
	return mission_board.get_global_rect() if mission_board != null else Rect2()

func set_interaction_enabled(on: bool) -> void:
	if editor != null and is_instance_valid(editor):
		editor.interaction_enabled = on
