extends Control
const FillSwitchScript = preload("res://scripts/fill_switches.gd")
## Round 28 mouse/desktop 3D hangar editor. The 3D scene sits behind this
## Control; left part panel, right options/specs/colour zone and top actions
## use the "Cold vacuum, warm signal" tokens. Simple is default (UiDepth).

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const ModelScript = preload("res://scripts/hangar_editor_model.gd")
const SceneScript = preload("res://scripts/hangar_scene.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const DesignScript = preload("res://scripts/rocket_design.gd")
const QualityTier = preload("res://scripts/quality_tier.gd")
const UiDepth = preload("res://scripts/ui_depth.gd")
const BuildReadoutScript = preload("res://scripts/build_readout.gd")

signal closed
signal legacy_builder_requested
signal launch_requested

# Round 34: Agency hosts this same editor and scene. Standalone tests keep the
# existing layout and USE path with agency_mode = false.
var agency_mode: bool = false
var interaction_enabled: bool = true
var safe_area_world: Rect2 = Rect2()
var agency_board_height: float = 0.0
var board_layout_callback: Callable = Callable()
var refresh_callback: Callable = Callable()
var last_safe_rect: Rect2 = Rect2()

const VOID := Color("05070C")
const INK := Color("0A111C")
const SLATE := Color("121C2B")
const SLATE_PLUS := Color("1C2A3D")
const LINE := Color("26384E")
const TEXT1 := Color("F2F5F8")
const TEXT2 := Color("A7B4C4")
const TEXT3 := Color("6F7E91")
const AMBER := Color("FFB03A")
const GO := Color("5EE6A0")
const SNAP_GREEN := Color("3BE07A")

var game_manager = null
var model: HangarEditorModel = null
var scene: Node3D = null
var viewport: SubViewport = null
var container: SubViewportContainer = null
var ui: Control = null
var top_bar: Control = null
var part_panel: Control = null
var stats_panel: Control = null
var options_sheet: Control = null
var specs_card: Control = null
var colour_strip: Control = null
var specs_finish_panel: Control = null
var specs_finish_grid: GridContainer = null
var hint_bar: Control = null
var advanced_panel: Control = null
var adv_camera_label: Label = null
var adv_sockets_label: Label = null
var adv_undo_label: Label = null
var search_edit: LineEdit = null
var lbl_title: Label = null
var lbl_design: Label = null
var lbl_hint: Label = null
var status_label: Label = null
var readout_label: Label = null
var btn_back: Button = null
var btn_undo: Button = null
var btn_remove: Button = null
var btn_save: Button = null
var btn_use: Button = null
var btn_legacy: Button = null
var btn_specs: Button = null
var btn_options: Button = null
var btn_sheet_close: Button = null
var btn_drag_grip: Button = null
var btn_specs_close: Button = null
var btn_colour_close: Button = null
var chip_buttons: Dictionary = {}
var tile_buttons: Dictionary = {}
var variant_rows: Array = []
var finish_buttons: Dictionary = {}
var hotspot_buttons: Dictionary = {}
var options_scroll: ScrollContainer = null
var options_list: GridContainer = null
var part_scroll: ScrollContainer = null
var tiles_grid: VBoxContainer = null
var variant_scroll: ScrollContainer = null
var finish_scroll: ScrollContainer = null
var colour_title: Label = null
var options_title: Label = null
var grip_label: Label = null
var specs_labels: Dictionary = {}
var stats_labels: Dictionary = {}
var _icon_cache: Dictionary = {}
var _part_picture_cache: Dictionary = {}
var _picture_load_ms: float = 0.0
var drag_picture: Control = null
var drag_picture_icon: TextureRect = null
var drag_picture_label: Label = null
var _built: bool = false
var _vp: Vector2 = Vector2(1280, 720)
var _compact: bool = true
var _advanced: bool = false
var _press_family: String = ""
var _press_pos: Vector2 = Vector2.ZERO
var _drag_family: String = ""
var _drag_part_id: String = ""
var _drag_active: bool = false
var _drag_pointer: Vector2 = Vector2.ZERO
var _drag_snap: int = -1
var _drag_closer_frames: int = 0
var _drag_candidates: Array = []
var _drag_slots: Array = []
var _drag_destinations: Array = []
var _drag_slot_names: Array = []
var _suppress_family: String = ""
var _hold_slot: String = ""
var _hold_ms: float = 0.0
var _hold_fired: bool = false
var _hold_down: bool = false
var _sheet_right_x: float = 0.0
var last_ui_event: String = ""
# Round 32 touch state. One primary finger drives one gesture; any extra finger
# is ignored during a part drag and only joins a pinch in camera mode.
var _touch_primary: int = -1
var _swallow_touch: int = -1
var _touch_mode: String = ""
var _touch_family: String = ""
var _touch_part_id: String = ""
var _touch_slot: String = ""
var _touch_start: Vector2 = Vector2.ZERO
var _touch_last: Vector2 = Vector2.ZERO
var _touch_drag_started: bool = false
var _touch_fingers: Dictionary = {}
var _touch_order: Array = []
var _pinch_active: bool = false
var _pinch_dist: float = 0.0
var _camera_locked_all: bool = false
# Round 47: live ship readout, quiet save note and write counter.
const SAVE_NOTE_DURATION := 1.0
const SAVE_NOTE_FADE := 0.35
var _readout_last_key: String = ""
var _readout_last: Dictionary = {}
var _readout_change: Dictionary = {}
var _readout_key: String = ""
var _readout_pending: bool = false
var _readout_pending_frames: int = 0
var _save_note_active: bool = false
var _save_note_t: float = 0.0
var save_write_count: int = 0

func _init() -> void:
	name = "HangarEditor"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

func setup(gm) -> void:
	game_manager = gm

func set_agency_mode(on: bool) -> void:
	agency_mode = on
	if btn_use != null:
		btn_use.text = "LAUNCH" if on else "USE"
	if _built:
		apply_layout(_vp)
		_refresh_all()

func _layout_safe_rect(vp: Vector2) -> Rect2:
	var full := Rect2(0, 0, vp.x, vp.y)
	if safe_area_world.size.x > 1.0 and safe_area_world.size.y > 1.0:
		full = safe_area_world.intersection(Rect2(0, 0, vp.x, vp.y))
	last_safe_rect = full
	return full

func open_editor(preload_design = null) -> void:
	if model == null:
		var seed = preload_design
		if seed == null and game_manager != null and game_manager.has_method("get_rocket_design"):
			seed = game_manager.get_rocket_design()
		model = ModelScript.new(seed)
	_advanced = UiDepth.is_advanced()
	if not _built:
		_build()
	visible = true
	_advanced = UiDepth.is_advanced()
	if scene != null and scene.has_method("set_drift_enabled"):
		scene.set_drift_enabled(true)
	_refresh_all()
	call_deferred("_after_open")

func _after_open() -> void:
	_vp = size if size.x > 10.0 else (get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720))
	if scene != null and scene.has_method("reset_camera"):
		scene.reset_camera()
	apply_layout(_vp)
	_refresh_all()
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		FillSwitchScript.apply_overrides(get_tree().root, true)

func _exit_tree() -> void:
	if scene != null and is_instance_valid(scene):
		pass

func _build() -> void:
	_built = true
	_build_3d()
	ui = Control.new()
	ui.name = "HangarUI"
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(ui)
	_build_top_bar()
	_build_part_panel()
	_build_right_zone()
	_build_hint_bar()
	_build_advanced_rows()
	_build_hotspots()
	_build_drag_picture()
	set_process(false)
	_vp = Vector2(1280, 720)
	apply_layout(_vp)

func _build_3d() -> void:
	container = SubViewportContainer.new()
	container.name = "HangarViewportHost"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(container)
	viewport = SubViewport.new()
	viewport.name = "HangarViewport"
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.size = Vector2i(1280, 720)
	# Round 38: draw on demand. UPDATE_ONCE is woken by edits, camera moves and
	# drags instead of re-rendering the same hangar every frame while idle.
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.msaa_3d = Viewport.MSAA_2X if int(QualityTier.current_tier) == 2 else Viewport.MSAA_DISABLED
	container.add_child(viewport)
	scene = SceneScript.new()
	scene.name = "HangarScene"
	viewport.add_child(scene)
	scene.build(model.design, int(QualityTier.current_tier))

func _new_label(nm: String, text: String, px: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.name = nm
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font if font != null else T.a_body_font(false))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _primary(btn: Button) -> void:
	Kit.apply_primary(btn)
	btn.custom_minimum_size = Vector2(44, 44)

func _secondary(btn: Button) -> void:
	Kit.apply_secondary(btn, T.A_RADIUS_CHIP)
	btn.custom_minimum_size = Vector2(44, 44)

func _panel_box(floating: bool = false) -> StyleBoxFlat:
	return Kit.panel_box(floating, T.A_RADIUS_CARD, 8.0)

func _build_top_bar() -> void:
	top_bar = Control.new()
	top_bar.name = "HangarTopBar"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(top_bar)
	var bg := ColorRect.new()
	bg.name = "TopBarBg"
	bg.color = INK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_bar.add_child(bg)
	var line := ColorRect.new()
	line.color = LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.name = "TopBarLine"
	top_bar.add_child(line)
	lbl_title = _new_label("HangarTitle", "HANGAR", 20, TEXT1, T.a_display_font())
	top_bar.add_child(lbl_title)
	lbl_design = _new_label("HangarDesignName", str(model.design.design_name), 12, TEXT2)
	top_bar.add_child(lbl_design)
	btn_back = _secondary_button("BtnHangarBack", "MENU")
	btn_back.pressed.connect(_on_back)
	top_bar.add_child(btn_back)
	btn_undo = _secondary_button("BtnHangarUndo", "UNDO")
	btn_undo.pressed.connect(_on_undo)
	top_bar.add_child(btn_undo)
	btn_remove = _secondary_button("BtnHangarRemove", "REMOVE")
	btn_remove.pressed.connect(_on_remove)
	top_bar.add_child(btn_remove)
	btn_save = _secondary_button("BtnHangarSave", "SAVE")
	btn_save.pressed.connect(_on_save)
	top_bar.add_child(btn_save)
	btn_use = Button.new()
	btn_use.name = "BtnHangarUse"
	btn_use.text = "LAUNCH" if agency_mode else "USE"
	_primary(btn_use)
	btn_use.pressed.connect(_on_use)
	top_bar.add_child(btn_use)
	btn_legacy = _secondary_button("BtnLegacyBuilder", "OLD BUILDER")
	btn_legacy.pressed.connect(func() -> void: legacy_builder_requested.emit())
	top_bar.add_child(btn_legacy)
	status_label = _new_label("HangarStatus", "", 10, GO)
	top_bar.add_child(status_label)
	# Round 47: readout is its own line below the top bar, so it never overlaps it.
	readout_label = _new_label("HangarReadout", "", 10, TEXT2)
	readout_label.add_theme_color_override("font_color", TEXT2)
	ui.add_child(readout_label)

func _secondary_button(nm: String, text: String) -> Button:
	var b := Button.new()
	b.name = nm
	b.text = text
	_secondary(b)
	b.focus_mode = Control.FOCUS_NONE
	return b

func _build_part_panel() -> void:
	part_panel = Panel.new()
	part_panel.name = "HangarPartPanel"
	part_panel.add_theme_stylebox_override("panel", _panel_box(false))
	part_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(part_panel)
	var header := _new_label("PartPanelTitle", "PARTS", 10, TEXT2, T.a_body_font(true))
	header.name = "PartPanelTitle"
	part_panel.add_child(header)
	for chip in ModelScript.CHIPS:
		var cid := str(chip.get("id", ""))
		var b := Button.new()
		b.name = "Chip_" + cid
		b.text = str(chip.get("label", ""))
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.add_theme_font_override("font", T.a_body_font(true))
		b.add_theme_font_size_override("font_size", 10)
		Kit.apply_secondary(b, T.A_RADIUS_CHIP)
		b.pressed.connect(_on_chip.bind(cid))
		part_panel.add_child(b)
		chip_buttons[cid] = b
	var search_label := _new_label("AdvancedSearchLabel", "SEARCH", 9, TEXT2, T.a_body_font(true))
	search_label.name = "AdvancedSearchLabel"
	part_panel.add_child(search_label)
	search_edit = LineEdit.new()
	search_edit.name = "AdvancedSearch"
	search_edit.placeholder_text = "Search parts"
	search_edit.add_theme_font_override("font", T.a_body_font(false))
	search_edit.add_theme_font_size_override("font_size", 11)
	search_edit.add_theme_color_override("font_color", TEXT1)
	search_edit.add_theme_color_override("font_placeholder_color", TEXT3)
	search_edit.add_theme_stylebox_override("normal", Kit.flat_box(SLATE, T.A_RADIUS_CHIP, true, 8.0, 0.0))
	search_edit.add_theme_stylebox_override("focus", Kit.flat_box(SLATE_PLUS, T.A_RADIUS_CHIP, true, 8.0, 0.0))
	search_edit.text_changed.connect(func(_t: String) -> void: _refresh_tiles())
	part_panel.add_child(search_edit)
	part_scroll = ScrollContainer.new()
	part_scroll.name = "PartScroll"
	part_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	part_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	part_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	part_panel.add_child(part_scroll)
	tiles_grid = VBoxContainer.new()
	tiles_grid.name = "PartTiles"
	tiles_grid.add_theme_constant_override("separation", 8)
	part_scroll.add_child(tiles_grid)

func _build_right_zone() -> void:
	# Options sheet: variants + Drag out grip.
	options_sheet = Panel.new()
	options_sheet.name = "HangarOptionsSheet"
	options_sheet.add_theme_stylebox_override("panel", Kit.sheet_box(T.A_RADIUS_CARD, 10.0))
	options_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	options_sheet.visible = false
	ui.add_child(options_sheet)
	options_title = _new_label("OptionsTitle", "OPTIONS", 13, TEXT1, T.a_body_font(true))
	options_sheet.add_child(options_title)
	btn_sheet_close = _secondary_button("BtnOptionsClose", "X")
	btn_sheet_close.pressed.connect(_close_options)
	options_sheet.add_child(btn_sheet_close)
	variant_scroll = ScrollContainer.new()
	variant_scroll.name = "VariantScroll"
	variant_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	options_sheet.add_child(variant_scroll)
	options_list = GridContainer.new()
	options_list.columns = 1
	options_list.add_theme_constant_override("h_separation", 8)
	options_list.add_theme_constant_override("v_separation", 8)
	variant_scroll.add_child(options_list)
	btn_drag_grip = Button.new()
	btn_drag_grip.name = "BtnDragOut"
	btn_drag_grip.text = ""
	btn_drag_grip.focus_mode = Control.FOCUS_NONE
	Kit.apply_secondary(btn_drag_grip, T.A_RADIUS_CHIP)
	btn_drag_grip.button_down.connect(_on_grip_down)
	options_sheet.add_child(btn_drag_grip)
	grip_label = _new_label("DragOutLabel", ":::  DRAG OUT", 12, TEXT1, T.a_body_font(true))
	grip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_drag_grip.add_child(grip_label)
	# Specs card: same numbers as RocketDesign/PartCatalog.
	specs_card = Panel.new()
	specs_card.name = "HangarSpecsCard"
	specs_card.add_theme_stylebox_override("panel", Kit.sheet_box(T.A_RADIUS_CARD, 10.0))
	specs_card.mouse_filter = Control.MOUSE_FILTER_STOP
	specs_card.visible = false
	ui.add_child(specs_card)
	var st := _new_label("SpecsTitle", "SPECS", 13, TEXT1, T.a_body_font(true))
	specs_card.add_child(st)
	btn_specs_close = _secondary_button("BtnSpecsClose", "X")
	btn_specs_close.pressed.connect(func() -> void: _close_specs())
	specs_card.add_child(btn_specs_close)
	var rows := [["part", "PART"], ["dry", "DRY MASS"], ["wet", "WET MASS"], ["thrust", "THRUST"], ["isp", "ISP"], ["propellant", "PROPELLANT"], ["stack", "STACK"], ["hint", "HINT"]]
	for pair in rows:
		var key := str(pair[0])
		var lab := _new_label("SpecLabel_" + key, str(pair[1]), 9, TEXT3, T.a_body_font(true))
		specs_card.add_child(lab)
		var val := _new_label("SpecValue_" + key, "—", 11, TEXT1, T.a_mono_font() if key in ["dry", "wet", "thrust", "isp", "propellant", "stack"] else null)
		val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		val.clip_text = false
		specs_card.add_child(val)
		specs_labels[key] = {"label": lab, "value": val}
	# Round 29: tank finishes are integrated inside the specs panel. No separate
	# colour strip, so only one right-zone panel can ever be open.
	colour_strip = null
	btn_colour_close = null
	specs_finish_panel = VBoxContainer.new()
	specs_finish_panel.name = "HangarTankFinish"
	specs_finish_panel.add_theme_constant_override("separation", 4)
	specs_finish_panel.visible = false
	specs_card.add_child(specs_finish_panel)
	colour_title = _new_label("ColourTitle", "TANK FINISH", 9, TEXT2, T.a_body_font(true))
	specs_finish_panel.add_child(colour_title)
	specs_finish_grid = GridContainer.new()
	specs_finish_grid.name = "FinishGrid"
	specs_finish_grid.columns = 5
	specs_finish_grid.add_theme_constant_override("h_separation", 4)
	specs_finish_grid.add_theme_constant_override("v_separation", 4)
	specs_finish_panel.add_child(specs_finish_grid)
	for fin in ModelScript.FINISHES:
		var fid := str(fin.get("id", ""))
		var b := Button.new()
		b.name = "Finish_" + fid
		b.tooltip_text = str(fin.get("name", fid))
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(44, 44)
		b.icon = _finish_icon(fid)
		b.expand_icon = true
		b.add_theme_stylebox_override("normal", Kit.flat_box(SLATE, 6, true, 3.0, 3.0))
		b.add_theme_stylebox_override("hover", Kit.flat_box(SLATE_PLUS, 6, true, 3.0, 3.0))
		b.add_theme_stylebox_override("pressed", Kit.flat_box(SLATE_PLUS, 6, true, 3.0, 3.0))
		b.pressed.connect(_on_finish_pressed.bind(fid))
		specs_finish_grid.add_child(b)
		finish_buttons[fid] = b
	# Compact telemetry read-out (Advanced adds more rows).
	stats_panel = Panel.new()
	stats_panel.name = "HangarStatsPanel"
	stats_panel.add_theme_stylebox_override("panel", _panel_box(false))
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(stats_panel)
	var rows2 := [["title", "DESIGN"], ["dv", "DELTA-V"], ["twr", "TWR"], ["mass", "WET MASS"], ["thrust", "THRUST"], ["fuel", "PROPELLANT"]]
	for pair in rows2:
		var key := str(pair[0])
		var lab := _new_label("StatLabel_" + key, str(pair[1]), 10, TEXT3, T.a_body_font(true))
		stats_panel.add_child(lab)
		var val := _new_label("StatValue_" + key, "—", 11, TEXT1, T.a_mono_font())
		stats_panel.add_child(val)
		stats_labels[key] = {"label": lab, "value": val}

func _build_hint_bar() -> void:
	hint_bar = Panel.new()
	hint_bar.name = "HangarHintBar"
	hint_bar.add_theme_stylebox_override("panel", _panel_box(false))
	hint_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(hint_bar)
	lbl_hint = _new_label("HangarHint", "", 11, TEXT2)
	hint_bar.add_child(lbl_hint)
	btn_options = _secondary_button("BtnPlacedOptions", "OPTIONS")
	btn_options.pressed.connect(_on_selected_options)
	hint_bar.add_child(btn_options)
	btn_specs = _secondary_button("BtnPlacedSpecs", "SPECS")
	btn_specs.pressed.connect(_on_selected_specs)
	hint_bar.add_child(btn_specs)

func _build_advanced_rows() -> void:
	# Round 32: Advanced only. Exact gesture map, socket numbers and undo history.
	advanced_panel = Panel.new()
	advanced_panel.name = "HangarAdvancedRows"
	advanced_panel.add_theme_stylebox_override("panel", _panel_box(false))
	advanced_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	advanced_panel.visible = false
	ui.add_child(advanced_panel)
	adv_camera_label = _new_label("AdvCameraMap", "", 9, TEXT2)
	adv_camera_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	adv_camera_label.clip_text = true
	advanced_panel.add_child(adv_camera_label)
	adv_sockets_label = _new_label("AdvSockets", "", 9, TEXT2)
	adv_sockets_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	adv_sockets_label.clip_text = true
	advanced_panel.add_child(adv_sockets_label)
	adv_undo_label = _new_label("AdvUndoHistory", "", 9, TEXT2)
	adv_undo_label.clip_text = true
	advanced_panel.add_child(adv_undo_label)

func _build_hotspots() -> void:
	for slot in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]:
		var b := Button.new()
		b.name = "Hotspot_" + slot
		b.text = "≡"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(44, 44)
		b.size = Vector2(44, 44)
		b.add_theme_font_override("font", T.a_display_font())
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_color_override("font_color", TEXT1)
		b.add_theme_color_override("font_hover_color", AMBER)
		b.add_theme_stylebox_override("normal", Kit.flat_box(Color(0.04, 0.07, 0.11, 0.36), 22, true, 0.0, 0.0))
		b.add_theme_stylebox_override("hover", Kit.flat_box(Color(0.07, 0.11, 0.17, 0.86), 22, true, 0.0, 0.0))
		b.add_theme_stylebox_override("pressed", Kit.flat_box(Color(0.07, 0.11, 0.17, 0.86), 22, true, 0.0, 0.0))
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		ui.add_child(b)
		var slot_name: String = slot
		# Round 32: left click and touch press are split in _on_hotspot_gui so a
		# finger tap/hold is owned by the touch handler and never handled twice.
		b.gui_input.connect(_on_hotspot_gui.bind(slot_name))
		hotspot_buttons[slot] = b

func _build_drag_picture() -> void:
	# Round 38: the dragged part's own picture follows the finger. Built once,
	# textures come from the cached real part thumbnails.
	drag_picture = Control.new()
	drag_picture.name = "HangarDragPicture"
	drag_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_picture.size = Vector2(120, 78)
	drag_picture.visible = false
	drag_picture.z_index = 90
	ui.add_child(drag_picture)
	var plate := Panel.new()
	plate.name = "PicturePlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.position = Vector2(32, 0)
	plate.size = Vector2(56, 56)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.08, 0.95)
	sb.border_color = AMBER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	plate.add_theme_stylebox_override("panel", sb)
	drag_picture.add_child(plate)
	drag_picture_icon = TextureRect.new()
	drag_picture_icon.name = "DragPictureIcon"
	drag_picture_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_picture_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	drag_picture_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	drag_picture_icon.position = Vector2(4, 4)
	drag_picture_icon.size = Vector2(48, 48)
	plate.add_child(drag_picture_icon)
	drag_picture_label = _new_label("DragPictureLabel", "", 10, TEXT1, T.a_body_font(true))
	drag_picture_label.position = Vector2(0, 57)
	drag_picture_label.size = Vector2(120, 20)
	drag_picture_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drag_picture_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))
	drag_picture_label.add_theme_constant_override("outline_size", 4)
	drag_picture.add_child(drag_picture_label)

## Real pre-rendered part picture (assets/ui/parts/<part_id>.png). Loaded once
## per part id and cached. The procedural family icon is only a fallback for
## a missing asset.
func _part_picture(part_id: String, family: String) -> Texture2D:
	var key := str(part_id)
	if key != "" and _part_picture_cache.has(key):
		return _part_picture_cache[key]
	var tex: Texture2D = null
	var path := "res://assets/ui/parts/%s.png" % key
	if key != "" and ResourceLoader.exists(path):
		var t0 := Time.get_ticks_usec()
		tex = load(path) as Texture2D
		_picture_load_ms += float(Time.get_ticks_usec() - t0) / 1000.0
	if tex == null:
		tex = _make_part_icon(family)
	if key != "":
		_part_picture_cache[key] = tex
	return tex

func get_picture_stats() -> Dictionary:
	var available := 0
	for id in Catalog.get_design_part_ids():
		if ResourceLoader.exists("res://assets/ui/parts/%s.png" % str(id)):
			available += 1
	if ResourceLoader.exists("res://assets/ui/parts/stainless.png") and not Catalog.get_design_part_ids().has("stainless"):
		available += 1
	return {"available": available, "loaded": _part_picture_cache.size(), "load_ms": _picture_load_ms}

func _set_viewport_mode(mode: int) -> void:
	if viewport != null:
		viewport.render_target_update_mode = mode

func _wake_viewport() -> void:
	# Keep live rendering during a drag; otherwise request one frame only.
	_set_viewport_mode(SubViewport.UPDATE_ALWAYS if _drag_active else SubViewport.UPDATE_ONCE)

func _sync_process_state() -> void:
	set_process(_drag_active or _hold_down or _readout_pending or _save_note_active)
	_sync_scene_busy()

func _sync_scene_busy() -> void:
	if scene == null or not scene.has_method("set_interaction_busy"):
		return
	var busy: bool = _drag_active or _hold_down or _touch_mode == "camera" or _touch_primary >= 0 or _press_family != ""
	scene.set_interaction_busy(busy)

func get_save_write_count() -> int:
	return save_write_count

func is_save_note_active() -> bool:
	return _save_note_active

func _make_part_icon(family: String) -> Texture2D:
	if _icon_cache.has(family):
		return _icon_cache[family]
	var img := Image.create(44, 44, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var role: Color = ModelScript.role_color(family)
	for y in 44:
		for x in 44:
			var dx := float(x) - 21.5
			var body := false
			if family.ends_with("engine"):
				body = absf(dx) < 8.0 + (float(y) / 44.0) * 5.0 and y >= 8 and y <= 36
			elif family.ends_with("tank"):
				body = absf(dx) < 10.0 and y >= 5 and y <= 39
			elif family == "nose":
				var half := 11.0 * (1.0 - float(y) / 40.0)
				body = absf(dx) <= half and y >= 4 and y <= 39
			else:
				body = (absf(dx) > 7.0 and absf(dx) < 12.0 and y >= 14 and y <= 38) or (absf(dx) < 9.0 and y > 34)
			if body:
				var shade := 0.72 + 0.28 * (1.0 - absf(dx) / 16.0)
				img.set_pixel(x, y, Color(role.r * shade + 0.18, role.g * shade + 0.2, role.b * shade + 0.22, 1.0))
			elif x >= 2 and x <= 5 and y >= 8 and y <= 39:
				img.set_pixel(x, y, role)
	# one small highlight seam, drawn once
	for y in range(16, 20):
		for x in range(14, 30):
			if img.get_pixel(x, y).a > 0.5:
				img.set_pixel(x, y, img.get_pixel(x, y).lightened(0.3))
	var tex := ImageTexture.create_from_image(img)
	_icon_cache[family] = tex
	return tex

func _finish_icon(fid: String) -> Texture2D:
	var key := "finish:" + fid
	if _icon_cache.has(key):
		return _icon_cache[key]
	var fin := ModelScript.finish_by_id(fid)
	var base := Color(str(fin.get("base_color", "ECEDEF")))
	var band := Color(str(fin.get("band_color", "1B1D21")))
	var mode := int(fin.get("band_mode", 0))
	var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	for y in 36:
		for x in 36:
			var c := base
			if mode == 1 and ((y / 9) % 2) == 1:
				c = band
			elif mode == 2 and (((x / 9) + (y / 9)) % 2) == 1:
				c = band
			var edge := x < 1 or y < 1 or x > 34 or y > 34
			img.set_pixel(x, y, Color(1, 1, 1, 0.22) if edge else c)
	var tex := ImageTexture.create_from_image(img)
	_icon_cache[key] = tex
	return tex

func refresh_from_entitlements() -> void:
	_refresh_all()

func _refresh_all() -> void:
	if not _built:
		return
	if refresh_callback.is_valid():
		refresh_callback.call()
	_advanced = UiDepth.is_advanced()
	_sync_advanced_visibility()
	_refresh_chips()
	_refresh_tiles()
	_refresh_options()
	_refresh_specs()
	_refresh_colour()
	# One panel at a time: the options sheet and specs card are exclusive, and
	# stats hide while either right-zone panel is open.
	if model != null and model.options_family != "":
		specs_card.visible = false
		specs_finish_panel.visible = false
	if stats_panel != null:
		stats_panel.visible = not (options_sheet.visible or specs_card.visible)
	apply_layout(_vp)
	_refresh_stats()
	_refresh_readout()
	_refresh_hint()
	_refresh_advanced_rows()
	_refresh_hotspots()
	if scene != null and model != null:
		scene.update_design(model.design)
	_wake_viewport()
	_sync_process_state()

func _sync_advanced_visibility() -> void:
	if advanced_panel != null:
		advanced_panel.visible = _advanced
	if search_edit != null:
		search_edit.visible = _advanced
	var sl := part_panel.get_node_or_null("AdvancedSearchLabel") as Control
	if sl != null:
		sl.visible = _advanced
	if btn_legacy != null:
		btn_legacy.visible = _advanced
	apply_layout(_vp)

func _refresh_chips() -> void:
	for cid in chip_buttons.keys():
		var b := chip_buttons[cid] as Button
		var active: bool = str(cid) == str(model.active_chip)
		b.add_theme_color_override("font_color", AMBER if active else TEXT2)
		b.add_theme_color_override("font_hover_color", TEXT1)
		b.add_theme_stylebox_override("normal", Kit.flat_box(SLATE_PLUS if active else SLATE, T.A_RADIUS_CHIP, true, 6.0, 0.0))

func _refresh_tiles() -> void:
	if tiles_grid == null:
		return
	for c in tiles_grid.get_children():
		c.queue_free()
	tile_buttons.clear()
	var query := search_edit.text.strip_edges().to_lower() if (search_edit != null and _advanced) else ""
	var families: Array = ModelScript.families_for_chip(model.active_chip)
	for family in families:
		var fam: Dictionary = ModelScript.FAMILIES.get(family, {})
		if fam.is_empty():
			continue
		var row := HBoxContainer.new()
		row.name = "TileRow_" + str(family)
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tiles_grid.add_child(row)
		var tile := Button.new()
		tile.name = "Tile_" + str(family)
		# Round 32: part panel rows are at least 88 px tall for a finger.
		tile.custom_minimum_size = Vector2(160, ModelScript.PART_ROW_MIN_H)
		tile.focus_mode = Control.FOCUS_NONE
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.add_theme_stylebox_override("normal", Kit.flat_box(INK, T.A_RADIUS_CARD, true, 0.0, 0.0))
		tile.add_theme_stylebox_override("hover", Kit.flat_box(SLATE, T.A_RADIUS_CARD, true, 0.0, 0.0))
		tile.add_theme_stylebox_override("pressed", Kit.flat_box(SLATE_PLUS, T.A_RADIUS_CARD, true, 0.0, 0.0))
		row.add_child(tile)
		var bar := ColorRect.new()
		bar.color = ModelScript.role_color(str(family))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.position = Vector2(0, 6)
		bar.size = Vector2(4, ModelScript.PART_ROW_MIN_H - 12.0)
		tile.add_child(bar)
		var icon := TextureRect.new()
		icon.name = "Icon"
		var shown_id := model.design.get_slot_id(str(family))
		if shown_id == "":
			shown_id = str(Catalog.get_default_id(str(fam.get("category", family))))
		icon.texture = _part_picture(shown_id, str(family))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(4, 22)
		icon.size = Vector2(44, 44)
		tile.add_child(icon)
		var name_lbl := _new_label("Name", str(fam.get("name", family)), 10, TEXT1, T.a_body_font(true))
		name_lbl.position = Vector2(52, 5)
		name_lbl.size = Vector2(78, 18)
		name_lbl.add_theme_font_size_override("font_size", 10)
		name_lbl.tooltip_text = str(fam.get("name", family))
		tile.add_child(name_lbl)
		var role_lbl := _new_label("Role", str(fam.get("short_role", "")), 10, TEXT2, T.a_body_font(true))
		role_lbl.position = Vector2(52, 23)
		role_lbl.size = Vector2(78, 16)
		role_lbl.add_theme_font_size_override("font_size", 10)
		role_lbl.tooltip_text = str(fam.get("role", ""))
		tile.add_child(role_lbl)
		var menu_btn := Button.new()
		menu_btn.name = "BtnTileMenu"
		menu_btn.text = "☰"
		menu_btn.focus_mode = Control.FOCUS_NONE
		menu_btn.position = Vector2(88, 42)
		menu_btn.size = Vector2(44, 44)
		menu_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		menu_btn.add_theme_font_size_override("font_size", 17)
		menu_btn.add_theme_color_override("font_color", TEXT1)
		menu_btn.add_theme_color_override("font_hover_color", AMBER)
		menu_btn.add_theme_stylebox_override("normal", Kit.flat_box(Color(0, 0, 0, 0), 6, false, 0.0, 0.0))
		menu_btn.add_theme_stylebox_override("hover", Kit.flat_box(SLATE_PLUS, 6, true, 0.0, 0.0))
		menu_btn.add_theme_stylebox_override("pressed", Kit.flat_box(SLATE_PLUS, 6, true, 0.0, 0.0))
		menu_btn.custom_minimum_size = Vector2(44, 44)
		menu_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(menu_btn)
		var fam_id := str(family)
		menu_btn.pressed.connect(_on_tile_menu_pressed.bind(fam_id))
		tile.button_down.connect(_on_tile_down.bind(fam_id))
		tile.pressed.connect(_on_tile_pressed.bind(fam_id))
		tile_buttons[fam_id] = tile
	# Advanced search results can add matching variants as extra tiles.
	if query != "":
		for category in ["booster_engine", "ship_engine", "booster_tank", "ship_tank", "nose", "fins"]:
			if not ModelScript.FAMILIES.has(category):
				continue
			for part in Catalog.get_parts(category):
				if str(part.get("name", "")).to_lower().contains(query) or str(part.get("id", "")).to_lower().contains(query):
					var b := _secondary_button("SearchTile_" + str(part.get("id", "")), str(part.get("name", "")).substr(0, 18))
					b.custom_minimum_size = Vector2(144, 44)
					b.pressed.connect(_on_search_tile.bind(category, str(part.get("id", ""))))
					tiles_grid.add_child(b)

func _refresh_options() -> void:
	if options_sheet == null:
		return
	var fam := model.options_family
	var open := fam != "" and ModelScript.FAMILIES.has(fam)
	options_sheet.visible = open
	if not open:
		return
	var fd: Dictionary = ModelScript.FAMILIES[fam]
	options_title.text = str(fd.get("name", "Options")).to_upper()
	for c in options_list.get_children():
		c.queue_free()
	variant_rows.clear()
	var parts := ModelScript.parts_for_family(fam)
	var current_id := model.design.get_slot_id(fam)
	# Simple mode: put the fitted part first so the sheet opens on the current part.
	if not _advanced and current_id != "":
		for i in parts.size():
			if str((parts[i] as Dictionary).get("id", "")) == current_id:
				var cur_part: Dictionary = parts[i]
				parts.remove_at(i)
				parts.push_front(cur_part)
				break
	for part in parts:
		var pid := str(part.get("id", ""))
		var b := Button.new()
		b.name = "Variant_" + pid
		b.text = ""
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(228, 44)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		var active := pid == current_id
		b.set_meta("active", active)
		b.add_theme_stylebox_override("normal", Kit.flat_box(SLATE_PLUS if active else SLATE, T.A_RADIUS_CARD, true, 6.0, 0.0))
		b.add_theme_stylebox_override("hover", Kit.flat_box(SLATE_PLUS, T.A_RADIUS_CARD, true, 6.0, 0.0))
		b.add_theme_stylebox_override("pressed", Kit.flat_box(SLATE_PLUS, T.A_RADIUS_CARD, true, 6.0, 0.0))
		options_list.add_child(b)
		var nm := _new_label("VariantName", str(part.get("name", pid)), 11, TEXT1, T.a_body_font(true))
		nm.position = Vector2(10, 3)
		nm.size = Vector2(216, 16)
		nm.tooltip_text = str(part.get("name", pid))
		b.add_child(nm)
		var delta_text: String = model.variant_delta(fam, pid) if _advanced else model.variant_delta_plain(fam, pid)
		if active and not _advanced:
			delta_text = "In use"
		var delta := _new_label("VariantDelta", delta_text, 10, AMBER if active else TEXT2)
		delta.position = Vector2(10, 21)
		delta.size = Vector2(216, 15)
		b.add_child(delta)
		if _advanced:
			var exact := _new_label("VariantExact", _exact_variant_line(fam, part), 10, TEXT3, T.a_mono_font())
			exact.position = Vector2(10, 37)
			exact.size = Vector2(216, 12)
			b.add_child(exact)
		b.pressed.connect(_on_variant_pressed.bind(fam, pid))
		variant_rows.append(b)
	grip_label.text = ":::  DRAG OUT  " + str((Catalog.get_part(str(fd.get("category", "")), current_id) as Dictionary).get("name", "Part")).substr(0, 18)
	grip_label.position = Vector2(12, 0)
	grip_label.size = Vector2(220, 44)
	grip_label.clip_text = true
	grip_label.tooltip_text = grip_label.text

func _exact_variant_line(fam: String, part: Dictionary) -> String:
	var category := str((ModelScript.FAMILIES.get(fam, {}) as Dictionary).get("category", ""))
	if category.ends_with("tank"):
		return "%.1f t dry · %.0f t fuel" % [float(part.get("mass_kg", 0.0)) / 1000.0, float(part.get("propellant_kg", 0.0)) / 1000.0]
	if category.ends_with("engine"):
		return "%.1f MN · %.0f s vac / %.0f s sea level" % [float(part.get("thrust_n", 0.0)) / 1.0e6, ModelScript._isp_main(part), ModelScript._isp_sl(part)]
	return "%.1f t dry · %.1f m" % [float(part.get("mass_kg", 0.0)) / 1000.0, float(part.get("length_m", 0.0))]

func _refresh_specs() -> void:
	if specs_card == null:
		return
	var sp := model.specs_for_selected()
	# Round 29: options and specs are exclusive. First click opens options;
	# second click on the same part (or right-click / SPECS) opens specs.
	var open := not sp.is_empty() and model.options_family == ""
	specs_card.visible = open
	if not open:
		if specs_finish_panel != null:
			specs_finish_panel.visible = false
		return
	if _advanced:
		(specs_labels["dry"] as Dictionary)["value"].text = "%.1f t  (stack %.1f t)" % [float(sp.get("dry_mass_t", 0.0)), float(sp.get("stack_dry_t", 0.0))]
		(specs_labels["wet"] as Dictionary)["value"].text = "%.1f t  (stack %.1f t)" % [float(sp.get("wet_mass_t", 0.0)), float(sp.get("stack_wet_t", 0.0))]
		(specs_labels["thrust"] as Dictionary)["value"].text = "%.1f MN" % float(sp.get("thrust_mn", 0.0))
		(specs_labels["isp"] as Dictionary)["value"].text = "%.0f s vac / %.0f s sea level" % [float(sp.get("isp_s", 0.0)), float(sp.get("isp_sl_s", sp.get("isp_s", 0.0)))]
		(specs_labels["propellant"] as Dictionary)["value"].text = "%.1f t" % float(sp.get("propellant_t", 0.0))
	else:
		(specs_labels["dry"] as Dictionary)["value"].text = "%.1f t" % float(sp.get("dry_mass_t", 0.0))
		(specs_labels["wet"] as Dictionary)["value"].text = "%.1f t" % float(sp.get("wet_mass_t", 0.0))
		(specs_labels["thrust"] as Dictionary)["value"].text = "%.1f MN" % float(sp.get("thrust_mn", 0.0))
		(specs_labels["isp"] as Dictionary)["value"].text = "%.0f s" % float(sp.get("isp_s", 0.0))
		(specs_labels["propellant"] as Dictionary)["value"].text = "%.1f t" % float(sp.get("propellant_t", 0.0))
	(specs_labels["part"] as Dictionary)["value"].text = "%s · %s" % [str(sp.get("title", "")), str(sp.get("hint", ""))]
	(specs_labels["stack"] as Dictionary)["value"].text = "%.1f t wet · %.1f t dry" % [float(sp.get("stack_wet_t", 0.0)), float(sp.get("stack_dry_t", 0.0))]
	(specs_labels["hint"] as Dictionary)["value"].text = str(sp.get("hint", ""))
	# Simple hides exact numbers and stack rows.
	(specs_labels["stack"] as Dictionary)["label"].visible = _advanced
	(specs_labels["stack"] as Dictionary)["value"].visible = _advanced

func _refresh_colour() -> void:
	if specs_finish_panel == null:
		return
	var open := model != null and model.is_tank_selected() and model.options_family == "" and specs_card.visible
	specs_finish_panel.visible = open
	if not open:
		return
	var current := model.finish_for_slot(model.selected_slot)
	for fid in finish_buttons.keys():
		var b := finish_buttons[fid] as Button
		var active: bool = str(fid) == str(current)
		b.add_theme_stylebox_override("normal", Kit.flat_box(SLATE_PLUS if active else SLATE, 6, true, 3.0, 3.0))
		b.modulate = Color(1, 1, 1, 1) if active else Color(1, 1, 1, 0.82)

func _refresh_stats() -> void:
	if stats_panel == null or model == null:
		return
	var d := model.design
	var dv := float(d.stack_delta_v())
	var twr := float(d.twr(9.80665))
	var wet := float(d.stack_wet_mass_kg()) / 1000.0
	var thrust := float(d.stack_thrust_n()) / 1.0e6
	var fuel := float(d.stack_propellant_kg()) / 1000.0
	(stats_labels["title"] as Dictionary)["value"].text = str(d.design_name).substr(0, 20)
	(stats_labels["dv"] as Dictionary)["value"].text = ("%.0f m/s" % dv) if _advanced else ("%.1f km/s" % (dv / 1000.0))
	(stats_labels["twr"] as Dictionary)["value"].text = "%.2f" % twr
	(stats_labels["mass"] as Dictionary)["value"].text = "%.1f t" % wet
	(stats_labels["thrust"] as Dictionary)["value"].text = "%.1f MN" % thrust
	(stats_labels["fuel"] as Dictionary)["value"].text = "%.0f t" % fuel
	(stats_labels["dv"] as Dictionary)["label"].visible = _advanced
	(stats_labels["dv"] as Dictionary)["value"].visible = _advanced
	(stats_labels["thrust"] as Dictionary)["label"].visible = _advanced
	(stats_labels["thrust"] as Dictionary)["value"].visible = _advanced

func _refresh_readout() -> void:
	if readout_label == null or model == null:
		return
	var key := BuildReadoutScript.design_key(model.design)
	if _readout_pending and key == _readout_key:
		readout_label.text = BuildReadoutScript.format_pending(_advanced, not _readout_last.is_empty())
		return
	if not _readout_last.is_empty() and key == _readout_last_key:
		_readout_pending = false
		_readout_key = key
		_readout_change = {}
		readout_label.text = BuildReadoutScript.format_value(_readout_last, _advanced, {})
		return
	_readout_key = key
	_readout_pending = true
	var delay := maxi(0, BuildReadoutScript.eval_delay_frames)
	if delay <= 0:
		_complete_readout(key)
		return
	_readout_pending_frames = delay
	readout_label.text = BuildReadoutScript.format_pending(_advanced, not _readout_last.is_empty())

func _complete_readout(key: String) -> void:
	if model == null or key != BuildReadoutScript.design_key(model.design):
		return
	var value: Dictionary = BuildReadoutScript.evaluate(model.design)
	_readout_change = BuildReadoutScript.change_between(_readout_last, value) if not _readout_last.is_empty() else {}
	_readout_last = value
	_readout_last_key = key
	_readout_pending = false
	_readout_pending_frames = 0
	if readout_label != null:
		readout_label.text = BuildReadoutScript.format_value(_readout_last, _advanced, _readout_change)

func get_readout_text() -> String:
	return readout_label.text if readout_label != null else ""

func get_readout_value() -> Dictionary:
	return _readout_last.duplicate(true)

func is_readout_pending() -> bool:
	return _readout_pending

func _refresh_hint() -> void:
	if lbl_hint == null:
		return
	# Round 32: Simple uses plain words only. Advanced adds the exact rows in
	# _refresh_advanced_rows (camera map, socket numbers, undo history).
	if _drag_active:
		if _advanced:
			lbl_hint.text = "Let go on a ring to place the part. Let go on empty space or the panel to cancel."
		else:
			lbl_hint.text = "Let go on a ring to place it. Let go away to cancel."
	elif model.options_family != "":
		if _advanced:
			lbl_hint.text = "Tap a variant to swap it in one step. Drag the grip out to place the part on the rocket."
		else:
			lbl_hint.text = "Tap a part name to swap it. Drag the grip to move the part."
	elif model.selected_slot != "":
		if _advanced:
			lbl_hint.text = "Tap the part for Options. Tap it again or hold 450 ms for Specs."
		else:
			lbl_hint.text = "Tap the part again for Specs."
	else:
		if _advanced:
			lbl_hint.text = "Drag a part onto the rocket. Drag empty space to turn the view. Pinch to zoom."
		else:
			lbl_hint.text = "Drag a part to fit it. Empty space turns. Two fingers zoom."
	if btn_undo != null:
		btn_undo.disabled = not model.can_undo()
	if btn_remove != null:
		btn_remove.disabled = model.selected_slot == "" or model.design.get_slot_id(model.selected_slot) == ""
	if btn_specs != null:
		btn_specs.disabled = model.selected_slot == ""
	if btn_options != null:
		btn_options.disabled = model.selected_slot == ""

func _refresh_advanced_rows() -> void:
	if advanced_panel == null:
		return
	if adv_camera_label != null:
		adv_camera_label.text = "CAMERA  1 finger part = drag · 1 finger empty = orbit · 2 fingers = zoom · tap = Options · tap again or hold 450 ms = Specs · 2nd finger in a drag = ignored"
	if adv_sockets_label != null:
		adv_sockets_label.text = "SOCKETS  " + ModelScript.socket_numbers_text()
	if adv_undo_label != null:
		adv_undo_label.text = "UNDO  " + (model.undo_summary() if model != null else "No undo steps")

func _refresh_hotspots() -> void:
	var positions: Dictionary = scene.slot_screen_positions() if scene != null else {}
	for slot in hotspot_buttons.keys():
		var b := hotspot_buttons[slot] as Button
		var has_part := str(model.design.get_slot_id(str(slot))) != ""
		b.visible = has_part
		# Advanced shows the socket number that matches the SOCKETS row.
		b.text = str(ModelScript.socket_number(str(slot))) if _advanced else "≡"
		var active: bool = str(model.selected_slot) == str(slot)
		b.add_theme_color_override("font_color", AMBER if active else TEXT1)

# ------------------------------------------------------------------ layout

func apply_layout(vp: Vector2) -> void:
	_vp = vp
	_compact = vp.x <= 900.0 or vp.y <= 480.0
	if not _built:
		return
	var safe := _layout_safe_rect(vp)
	if container != null:
		container.position = Vector2.ZERO
		container.size = vp
	if ui != null:
		ui.position = safe.position
		ui.size = safe.size
	var W := safe.size.x
	var H := safe.size.y
	var base_top_h := 44.0 if agency_mode else 48.0
	var content_y := base_top_h + 21.0
	var panel_top := content_y + 4.0
	var left_w := 220.0
	var right_w := 284.0 if not _compact else 252.0
	var gap := 8.0
	# Top bar.
	top_bar.position = Vector2.ZERO
	top_bar.size = Vector2(W, base_top_h)
	var top_line := top_bar.get_node_or_null("TopBarLine") as Control
	if top_line != null:
		top_line.position = Vector2(0, base_top_h - 1.0)
		top_line.size = Vector2(W, 1.0)
	if readout_label != null:
		readout_label.position = Vector2(8.0, base_top_h + 3.0)
		readout_label.size = Vector2(maxf(40.0, W - 16.0), 18.0)
		readout_label.add_theme_font_size_override("font_size", 10)
	var x := 8.0
	lbl_title.position = Vector2(x, 0)
	lbl_title.size = Vector2(92, base_top_h)
	lbl_title.tooltip_text = "Hangar"
	x += 100.0
	# Compact top bar: keep every label readable and each target >= 44 px.
	var compact_btn := _compact
	var bw_back: float = 66.0 if compact_btn else 78.0
	var bw_undo: float = 64.0 if compact_btn else 74.0
	var bw_save: float = 62.0 if compact_btn else 70.0
	var bw_remove: float = 82.0 if compact_btn else 96.0
	var bw_use: float = 88.0
	var bw_legacy: float = 104.0 if compact_btn else 128.0
	var gap_btn: float = 8.0
	var show_legacy: bool = _advanced and btn_legacy != null
	var top_font: int = 10 if compact_btn else 12
	var btn_y: float = 0.0 if agency_mode else 2.0
	var btn_h: float = 44.0 if agency_mode else (base_top_h - 4.0)
	for b in [btn_back, btn_undo, btn_save, btn_remove, btn_use, btn_legacy]:
		if b != null:
			(b as Button).add_theme_font_size_override("font_size", top_font)
	var right_x := W - 8.0
	var _strip_open: bool = _compact and options_sheet != null and options_sheet.visible
	var use_y: float = (H - minf(H - 56.0, maxf(200.0, floorf(H * 0.52))) - 52.0) if _strip_open else (H - 8.0 - 44.0)
	btn_use.position = Vector2(W - 8.0 - bw_use, use_y)
	btn_use.size = Vector2(bw_use, 44.0)
	btn_save.position = Vector2(right_x - bw_save, btn_y)
	btn_save.size = Vector2(bw_save, btn_h)
	right_x -= bw_save + gap_btn
	btn_remove.position = Vector2(right_x - bw_remove, btn_y)
	btn_remove.size = Vector2(bw_remove, btn_h)
	right_x -= bw_remove + gap_btn
	btn_undo.position = Vector2(right_x - bw_undo, btn_y)
	btn_undo.size = Vector2(bw_undo, btn_h)
	right_x -= bw_undo + gap_btn
	btn_back.position = Vector2(right_x - bw_back, btn_y)
	btn_back.size = Vector2(bw_back, btn_h)
	right_x -= bw_back + gap_btn
	if show_legacy:
		btn_legacy.position = Vector2(right_x - bw_legacy, btn_y)
		btn_legacy.size = Vector2(bw_legacy, btn_h)
		right_x -= bw_legacy + gap_btn
	else:
		btn_legacy.position = Vector2(-500, 0)
	lbl_design.position = Vector2(x, 0)
	lbl_design.size = Vector2(maxf(60.0, minf(192.0, right_x - x - 8.0)), base_top_h)
	lbl_design.tooltip_text = str(model.design.design_name)
	lbl_design.clip_text = true
	status_label.position = Vector2(x + lbl_design.size.x + 6.0, 0)
	status_label.size = Vector2(maxf(0.0, right_x - status_label.position.x - 4.0), base_top_h)

	# Part panel.
	part_panel.position = Vector2(gap, panel_top)
	part_panel.size = Vector2(left_w, H - panel_top - gap)
	var ptitle := part_panel.get_node_or_null("PartPanelTitle") as Label
	if ptitle != null:
		ptitle.position = Vector2(8, 2)
		ptitle.size = Vector2(130, 14)
		ptitle.add_theme_font_size_override("font_size", 11)
	# 2 x 2 category chips, 44 px targets.
	var cw := floorf((left_w - 16.0 - 8.0) * 0.5)
	var chip_ids := ["engines", "tanks", "boosters", "utility"]
	for i in chip_ids.size():
		var cb := chip_buttons[chip_ids[i]] as Button
		cb.position = Vector2(8.0 + float(i % 2) * (cw + 8.0), 16.0 + float(i / 2) * 52.0)
		cb.size = Vector2(cw, 44.0)
		cb.add_theme_font_size_override("font_size", 10)
	var y := 120.0
	if _advanced:
		var sl := part_panel.get_node_or_null("AdvancedSearchLabel") as Control
		if sl != null:
			sl.visible = false
		if search_edit != null:
			search_edit.position = Vector2(8, 110)
			search_edit.size = Vector2(left_w - 16, 30)
			search_edit.add_theme_font_size_override("font_size", 10)
		y = 156.0
	if part_scroll != null:
		part_scroll.position = Vector2(6, y)
		part_scroll.size = Vector2(left_w - 12, maxf(44.0, part_panel.size.y - y - 4.0))
	for fam_id in tile_buttons.keys():
		var tb := tile_buttons[fam_id] as Button
		if tb != null:
			_layout_tile(tb, maxf(130.0, left_w - 18.0 - 52.0))

	# Right zone: one panel at a time, no colour strip offset.
	var panel_open: bool = (model != null and model.options_family != "") or specs_card.visible
	_sheet_right_x = W - right_w - 12.0
	var panel_y: float = panel_top
	var panel_h: float = maxf(180.0, H - panel_y - 10.0)
	if not panel_open:
		panel_h = minf(panel_h, 270.0)
	if _compact and part_scroll != null:
		var st_h: float = minf(H - 56.0, maxf(200.0, floorf(H * 0.52)))
		if options_sheet != null and options_sheet.visible:
			var scroll_local_y: float = part_panel.position.y + part_scroll.position.y
			part_scroll.size.y = maxf(44.0, H - st_h - 6.0 - scroll_local_y)
	if _compact and options_sheet != null and options_sheet.visible:
		# Phone: options open as a bottom strip across the full safe width.
		var strip_h: float = minf(H - 56.0, maxf(200.0, floorf(H * 0.52)))
		options_sheet.position = Vector2(0.0, H - strip_h)
		options_sheet.size = Vector2(W, strip_h)
		options_title.position = Vector2(12, 0)
		options_title.size = Vector2(W - 72, 44)
		btn_sheet_close.position = Vector2(W - 8 - 44, 0)
		btn_sheet_close.size = Vector2(44, 44)
		var strip_hh := options_sheet.size.y
		btn_drag_grip.position = Vector2(8, strip_hh - 48.0)
		btn_drag_grip.size = Vector2(W - 16.0, 44.0)
		if variant_scroll != null:
			variant_scroll.position = Vector2(8, 48)
			variant_scroll.size = Vector2(W - 16.0, maxf(44.0, strip_hh - 104.0))
		options_list.columns = 2
		var vcol_w: float = floorf((W - 8.0 * 3.0) * 0.5)
		for vr in variant_rows:
			var vb0 := vr as Button
			if vb0 != null:
				vb0.custom_minimum_size = Vector2(vcol_w, 44.0)
		var sel_tile := tile_buttons.get(model.options_family, null) as Control
		if sel_tile != null and part_scroll != null:
			part_scroll.call_deferred("ensure_control_visible", sel_tile)
	else:
		options_sheet.position = Vector2(_sheet_right_x, panel_y)
		options_sheet.size = Vector2(right_w, panel_h)
		options_title.position = Vector2(10, 2)
		options_title.size = Vector2(right_w - 58, 44)
		btn_sheet_close.position = Vector2(right_w - 46, 2)
		btn_sheet_close.size = Vector2(44, 44)
		var sheet_h := options_sheet.size.y
		btn_drag_grip.position = Vector2(10, sheet_h - 48.0)
		btn_drag_grip.size = Vector2(right_w - 20.0, 44.0)
		if variant_scroll != null:
			variant_scroll.position = Vector2(8, 48)
			variant_scroll.size = Vector2(right_w - 16.0, maxf(44.0, sheet_h - 102.0))
		options_list.columns = 1
		for vr in variant_rows:
			var vb := vr as Button
			if vb != null:
				vb.custom_minimum_size = Vector2(maxf(220.0, right_w - 16.0), 52.0)
	specs_card.position = Vector2(_sheet_right_x, panel_y)
	specs_card.size = Vector2(right_w, panel_h)
	_layout_specs(right_w, specs_card.size.y)
	# Stats panel below the right zone; hidden while a right panel is open.
	var stats_w := right_w
	var stats_h := 108.0 if _compact else (126.0 if _advanced else 108.0)
	var stats_bottom: float = H - 6.0 if not _compact else H - 8.0 - 44.0 - 8.0
	stats_panel.position = Vector2(W - stats_w - 12.0, stats_bottom - stats_h)
	stats_panel.size = Vector2(stats_w, stats_h)
	stats_panel.visible = not (options_sheet.visible or specs_card.visible)
	_layout_stats(stats_w, stats_h)
	# Hint bar bottom centre between left panel and right zone.
	var hx := left_w + gap * 2.0
	var hw := maxf(160.0, W - hx - right_w - 28.0)
	# Round 45: the whole-word phone hint wraps to more lines in a narrow safe
	# box, so give the bar room for the wrapped text and keep the 44 px buttons.
	var hint_bar_h: float = 88.0 if _compact else 52.0
	hint_bar.position = Vector2(hx, H - hint_bar_h - 6.0)
	hint_bar.size = Vector2(hw, hint_bar_h)
	var hint_btn_w: float = 80.0 if _compact else 96.0
	var hint_btn_y: float = floorf((hint_bar_h - 44.0) * 0.5)
	lbl_hint.position = Vector2(8, 1.0)
	lbl_hint.size = Vector2(maxf(40.0, hw - hint_btn_w * 2.0 - 20.0), hint_bar_h - 2.0)
	lbl_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_hint.clip_text = true
	lbl_hint.add_theme_font_size_override("font_size", 10 if _compact else 11)
	btn_options.position = Vector2(hw - hint_btn_w * 2.0 - 8.0, hint_btn_y)
	btn_options.size = Vector2(hint_btn_w, 44.0)
	btn_specs.position = Vector2(hw - hint_btn_w, hint_btn_y)
	btn_specs.size = Vector2(hint_btn_w, 44.0)
	for hb in [btn_options, btn_specs]:
		if hb != null:
			(hb as Button).add_theme_font_size_override("font_size", 10 if _compact else 11)
	# Advanced help rows above the hint bar (Advanced only, never in Simple).
	if advanced_panel != null:
		var adv_h := 88.0 if _compact else 92.0
		advanced_panel.position = Vector2(hx, hint_bar.position.y - adv_h - 6.0)
		advanced_panel.size = Vector2(hw, adv_h)
		advanced_panel.visible = _advanced
		var adv_font: int = 8 if _compact else 9
		if adv_camera_label != null:
			adv_camera_label.position = Vector2(8, 4)
			adv_camera_label.size = Vector2(hw - 16.0, 34.0)
			adv_camera_label.add_theme_font_size_override("font_size", adv_font)
		if adv_sockets_label != null:
			adv_sockets_label.position = Vector2(8, 38)
			adv_sockets_label.size = Vector2(hw - 16.0, 26.0)
			adv_sockets_label.add_theme_font_size_override("font_size", adv_font)
		if adv_undo_label != null:
			adv_undo_label.position = Vector2(8, adv_h - 20.0)
			adv_undo_label.size = Vector2(hw - 16.0, 18.0)
			adv_undo_label.add_theme_font_size_override("font_size", adv_font)
	# Round 34: mission board sits at the top of the free stage. Its callback
	# reports the used height so hot-spots stay clear of it.
	if board_layout_callback.is_valid():
		board_layout_callback.call()
	# Hotspots follow projected coaxial slot positions.
	_refresh_hotspot_positions()

func _layout_specs(w: float, h: float) -> void:
	var order := ["part", "dry", "wet", "thrust", "isp", "propellant", "stack", "hint"]
	var stitle := specs_card.get_node_or_null("SpecsTitle") as Control
	if stitle != null:
		stitle.position = Vector2(10, 2)
		stitle.size = Vector2(w - 58, 44)
	btn_specs_close.position = Vector2(w - 46, 2)
	btn_specs_close.size = Vector2(44, 44)
	var y := 42.0
	for key in order:
		var e: Dictionary = specs_labels.get(key, {})
		var lab := e.get("label") as Label
		var val := e.get("value") as Label
		if lab == null or val == null:
			continue
		if key == "hint":
			# Round 31: measure the hint row, then place finishes below it so the
			# grid never paints over the hint text at 844x390 or wider.
			lab.position = Vector2(10, y)
			lab.size = Vector2(w - 20, 12)
			y += 12.0
			var hint_val_h := 24.0
			val.position = Vector2(10, y)
			val.size = Vector2(w - 20, hint_val_h)
			val.add_theme_font_size_override("font_size", 10)
			val.add_theme_color_override("font_color", TEXT2)
			val.clip_text = true
			y += hint_val_h
			continue
		lab.position = Vector2(10, y)
		lab.size = Vector2(70, 13)
		lab.add_theme_font_size_override("font_size", 8)
		val.position = Vector2(82, y - 1.0)
		val.size = Vector2(w - 92, 15)
		val.add_theme_font_size_override("font_size", 10)
		if key == "part":
			val.add_theme_font_override("font", T.a_body_font(true))
			val.text = val.text.split(" · ")[0]
		y += 14.0
	if specs_finish_panel != null:
		var fy: float = minf(y + 2.0, maxf(44.0, h - 102.0))
		if fy < y + 2.0:
			fy = y + 2.0
		specs_finish_panel.position = Vector2(8.0, fy)
		specs_finish_panel.size = Vector2(w - 16.0, 98.0)
		specs_finish_panel.add_theme_constant_override("separation", 4)
		if colour_title != null:
			colour_title.add_theme_font_size_override("font_size", 9 if _compact else 10)
		if specs_finish_grid != null:
			specs_finish_grid.columns = 5
			for fid in finish_buttons.keys():
				var fb := finish_buttons[fid] as Button
				if fb != null:
					fb.custom_minimum_size = Vector2(44.0, 44.0)
					fb.size = Vector2(44.0, 44.0)

func _layout_stats(w: float, h: float) -> void:
	var title := stats_panel.get_node_or_null("StatValue_title") as Label
	if title != null:
		title.position = Vector2(10, 4)
		title.size = Vector2(w - 20, 18)
	var tlab := stats_panel.get_node_or_null("StatLabel_title") as Label
	if tlab != null:
		tlab.visible = false
	var keys := ["dv", "twr", "mass", "thrust", "fuel"]
	var i := 0
	for key in keys:
		var e: Dictionary = stats_labels.get(key, {})
		var lab := e.get("label") as Label
		var val := e.get("value") as Label
		if lab == null or val == null:
			continue
		if not lab.visible:
			continue
		var col := i % 2
		var row := int(i / 2)
		var cw := (w - 20.0) * 0.5
		var ty := 26.0 + float(row) * 36.0
		lab.position = Vector2(10.0 + col * cw, ty)
		lab.size = Vector2(cw - 4.0, 14.0)
		val.position = Vector2(10.0 + col * cw, ty + 15.0)
		val.size = Vector2(cw - 4.0, 20.0)
		i += 1

func _layout_tile(tile: Button, w: float) -> void:
	tile.custom_minimum_size = Vector2(w, ModelScript.PART_ROW_MIN_H)
	tile.size = Vector2(w, ModelScript.PART_ROW_MIN_H)
	var bar := tile.get_node_or_null("HangarRoleBar") as ColorRect
	var icon := tile.get_node_or_null("Icon") as Control
	var nm := tile.get_node_or_null("Name") as Control
	var role := tile.get_node_or_null("Role") as Control
	var menu := tile.get_node_or_null("BtnTileMenu") as Control
	if icon != null:
		icon.position = Vector2(4, 22)
		icon.size = Vector2(44, 44)
	if nm != null:
		nm.position = Vector2(52, 5)
		nm.size = Vector2(maxf(30.0, w - 56.0), 18)
	if role != null:
		role.position = Vector2(52, 23)
		role.size = Vector2(maxf(30.0, w - 56.0), 16)
	if menu != null:
		# 44x44 target sits beside the tile in its row, with an 8 px gap.
		menu.custom_minimum_size = Vector2(44, 44)
		menu.size = Vector2(44, 44)
	if bar != null:
		bar.size = Vector2(4, ModelScript.PART_ROW_MIN_H - 12.0)

## Free 3D stage area between the panels, top bar, hint bar and open right zone.
## Hot-spots are clamped inside it so no target sits under a panel or the top bar.
func stage_free_rect() -> Rect2:
	var left := 0.0
	if part_panel != null:
		left = part_panel.position.x + part_panel.size.x + 6.0
	var top := 0.0
	if top_bar != null:
		top = top_bar.size.y + 4.0
	if readout_label != null and readout_label.visible:
		top = maxf(top, readout_label.position.y + readout_label.size.y + 4.0)
	if agency_mode and agency_board_height > 0.0:
		top += agency_board_height + 4.0
	var layout_w: float = (ui.size.x if ui != null and ui.size.x > 1.0 else _vp.x)
	var layout_h: float = (ui.size.y if ui != null and ui.size.y > 1.0 else _vp.y)
	var right := layout_w - 4.0
	if options_sheet != null and options_sheet.visible and not _compact:
		right = minf(right, options_sheet.position.x - 4.0)
	if specs_card != null and specs_card.visible:
		right = minf(right, specs_card.position.x - 4.0)
	if stats_panel != null and stats_panel.visible:
		right = minf(right, stats_panel.position.x - 4.0)
	var bottom := layout_h - 4.0
	if options_sheet != null and options_sheet.visible and _compact:
		bottom = minf(bottom, options_sheet.position.y - 6.0)
	if hint_bar != null:
		bottom = minf(bottom, hint_bar.position.y - 4.0)
	if advanced_panel != null and advanced_panel.visible:
		bottom = minf(bottom, advanced_panel.position.y - 4.0)
	return Rect2(Vector2(left, top), Vector2(maxf(0.0, right - left), maxf(0.0, bottom - top)))

func _hotspot_free(rect: Rect2, placed: Array) -> bool:
	for r in placed:
		if rect.intersects(r as Rect2):
			return false
	return true

func _refresh_hotspot_positions() -> void:
	if scene == null or hotspot_buttons.is_empty():
		return
	# Round 38: the six 44 px edit buttons sit in a compact 2 x 3 grid at the
	# top-left of the free stage, clear of the rocket, mission board and panels.
	# They no longer cover the rocket or each other at 844x390.
	var free: Rect2 = stage_free_rect()
	var size: float = ModelScript.TARGET_MIN_PX
	var step: float = size + 8.0
	var h_cols: int = 2
	if free.end.y - free.position.y < step * 3.0 - 8.0:
		if free.end.x - free.position.x >= step * 6.0 - 8.0:
			h_cols = 6
		elif free.end.x - free.position.x >= step * 3.0 - 8.0:
			h_cols = 3
	var max_x := maxf(free.position.x, free.end.x - size)
	var max_y := maxf(free.position.y, free.end.y - size)
	for i in ModelScript.SOCKET_ORDER.size():
		var slot := str(ModelScript.SOCKET_ORDER[i])
		if not hotspot_buttons.has(slot):
			continue
		var b := hotspot_buttons[slot] as Button
		var col := i % h_cols
		var row := int(i / h_cols)
		var p := Vector2(
			clampf(free.position.x + float(col) * step, free.position.x, max_x),
			clampf(free.position.y + float(row) * step, free.position.y, max_y))
		# Keep left grid when the free rect is very short.
		if row > 0 and free.position.y + float(row) * step > max_y:
			var alt_row := maxi(0, int((free.end.y - free.position.y) / step) - 1)
			p.y = clampf(free.position.y + float(alt_row) * step, free.position.y, max_y)
		b.position = p
		b.size = Vector2(size, size)

# ------------------------------------------------------------------ actions

func _on_chip(cid: String) -> void:
	model.active_chip = cid
	last_ui_event = "chip:" + cid
	_refresh_chips()
	_refresh_tiles()
	apply_layout(_vp)

func _on_tile_down(family: String) -> void:
	if _suppress_family == family:
		return
	_press_family = family
	_press_pos = get_viewport().get_mouse_position()
	_drag_active = false
	_sync_scene_busy()

func _on_tile_pressed(family: String) -> void:
	if _suppress_family == family:
		_suppress_family = ""
		return
	_apply_tile_tap(family)

func _apply_tile_tap(family: String) -> void:
	# Short tap on the tile opens its options sheet (visible path to variants).
	model.options_family = family
	model.selected_slot = family
	last_ui_event = "tile:" + family
	_refresh_all()

func _on_tile_menu_pressed(family: String) -> void:
	_suppress_family = family
	_press_family = ""
	_drag_active = false
	model.options_family = family
	model.selected_slot = family
	last_ui_event = "menu:" + family
	_refresh_all()

func _on_search_tile(category: String, part_id: String) -> void:
	model.options_family = category
	model.selected_slot = category
	var res: Dictionary = model.place(category, part_id)
	if bool(res.get("changed", false)):
		AudioManager.instance.play_event("hangar.place")
	_refresh_all()

func _on_variant_pressed(family: String, part_id: String) -> void:
	var res: Dictionary = model.swap_variant(family, part_id)
	last_ui_event = "variant:" + part_id
	if bool(res.get("changed", false)):
		AudioManager.instance.play_event("hangar.place")
		status_label.text = "Part swapped"
	_refresh_all()

func _on_grip_down() -> void:
	if _drag_active:
		return
	if model.options_family == "":
		return
	_start_grip_drag(model.options_family, get_viewport().get_mouse_position())

func _start_grip_drag(family: String, pos: Vector2) -> void:
	var category := str((ModelScript.FAMILIES.get(family, {}) as Dictionary).get("category", ""))
	var pid := model.design.get_slot_id(family)
	if pid == "":
		pid = str(Catalog.get_default_id(category))
	_press_family = family
	_drag_part_id = pid
	_press_pos = pos
	_drag_active = false
	# The grip always drags, even for a tiny movement.
	_begin_drag(family, pid)

func _on_finish_pressed(fid: String) -> void:
	if model.set_tank_finish(model.selected_slot, fid):
		last_ui_event = "finish:" + fid
		status_label.text = "Finish: " + str(ModelScript.finish_by_id(fid).get("name", fid))
		_refresh_all()

func _on_hotspot_down(slot: String) -> void:
	_hold_slot = slot
	_hold_down = true
	_hold_ms = 0.0
	_hold_fired = false
	_sync_process_state()

func _on_hotspot_up(slot: String) -> void:
	_hold_down = false
	_sync_process_state()
	if _hold_fired:
		_hold_fired = false
		return
	if _hold_slot == slot:
		# Round 29: first click on a placed part opens options; a second click
		# on the same part opens specs. Only one panel is open at a time.
		if model.selected_slot == slot and model.options_family == slot:
			model.options_family = ""
			last_ui_event = "specs:" + slot
		else:
			model.selected_slot = slot
			model.options_family = slot
			last_ui_event = "hotspot:" + slot
		_refresh_all()

func _on_hotspot_gui(event: InputEvent, slot: String) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			# Round 32: the mouse emulated from a finger is ignored here; the
			# touch handler owns tap, second tap and the 450 ms hold.
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_select_slot(slot)
				model.options_family = ""
				last_ui_event = "right_click:" + slot
				_refresh_all()
				accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_hotspot_down(slot)
			else:
				_on_hotspot_up(slot)
			accept_event()

func _process(delta: float) -> void:
	if not visible or not _built:
		return
	if not interaction_enabled:
		return
	if _readout_pending:
		_readout_pending_frames -= 1
		if _readout_pending_frames <= 0:
			_complete_readout(_readout_key)
	if _save_note_active and status_label != null:
		if status_label.text != "SAVED":
			_save_note_active = false
			status_label.modulate.a = 1.0
		else:
			_save_note_t -= delta
			if _save_note_t <= 0.0:
				_save_note_active = false
				status_label.text = ""
				status_label.modulate.a = 1.0
			else:
				status_label.modulate.a = clampf(_save_note_t / SAVE_NOTE_FADE, 0.0, 1.0)
	if _hold_down and _hold_slot != "" and not _hold_fired:
		_hold_ms += delta * 1000.0
		if _hold_ms >= ModelScript.LONG_PRESS_MS:
			_hold_fired = true
			_select_slot(_hold_slot)
			model.options_family = ""
			last_ui_event = "long_press:" + _hold_slot
			_refresh_all()
	if scene != null and scene.ghost != null and scene.ghost.visible and _drag_active:
		scene.ghost.rotate_y(delta * 0.8)
	_sync_process_state()

func _select_slot(slot: String) -> void:
	model.selected_slot = slot

func _on_selected_options() -> void:
	if model.selected_slot == "":
		return
	model.options_family = model.selected_slot
	last_ui_event = "selected_options"
	_refresh_all()

func _on_selected_specs() -> void:
	if model.selected_slot == "":
		return
	model.options_family = ""
	last_ui_event = "selected_specs"
	_refresh_all()

func _close_options() -> void:
	model.options_family = ""
	last_ui_event = "close_options"
	_refresh_all()

func _close_specs() -> void:
	# Close specs by deselecting; colour strip closes with it.
	model.selected_slot = ""
	last_ui_event = "close_specs"
	_refresh_all()

func _close_colour() -> void:
	model.selected_slot = ""
	last_ui_event = "close_colour"
	_refresh_all()

func _on_undo() -> void:
	if model.undo():
		status_label.text = "Undone"
		last_ui_event = "undo"
		_refresh_all()

func _on_remove() -> void:
	if model.remove_selected():
		status_label.text = "Part removed"
		last_ui_event = "remove"
		_refresh_all()

func _on_save() -> void:
	last_ui_event = "save"
	if BuildReadoutScript.saved_matches(model.design):
		status_label.modulate.a = 1.0
		status_label.text = "No changes"
		_save_note_active = false
		_refresh_all()
		return
	var ok := SaveStoreScript.save_design(model.design)
	if ok:
		save_write_count += 1
		status_label.modulate.a = 1.0
		status_label.text = "SAVED"
		_save_note_active = true
		_save_note_t = SAVE_NOTE_DURATION
	else:
		status_label.modulate.a = 1.0
		status_label.text = "Could not save"
		_save_note_active = false
	_refresh_all()

func _on_use() -> void:
	if not model.design.is_complete():
		status_label.text = "Add the missing parts first"
		return
	if not BuildReadoutScript.saved_matches(model.design):
		if SaveStoreScript.save_design(model.design):
			save_write_count += 1
	if game_manager != null and game_manager.has_method("set_rocket_design"):
		game_manager.set_rocket_design(DesignScript.from_dict(model.design.to_dict()))
	last_ui_event = "use"
	status_label.text = ("Launching " if agency_mode else "Using ") + str(model.design.design_name)
	if agency_mode:
		if refresh_callback.is_valid():
			refresh_callback.call()
		launch_requested.emit()
		return
	_close_editor()

func _on_back() -> void:
	last_ui_event = "back"
	_close_editor()

func _close_editor() -> void:
	visible = false
	_drag_active = false
	_press_family = ""
	if scene != null and scene.has_method("set_drift_enabled"):
		scene.set_drift_enabled(false)
	_sync_scene_busy()
	if drag_picture != null:
		drag_picture.visible = false
	_reset_touch_state()
	_sync_process_state()
	if scene != null and scene.ghost != null:
		scene.ghost.visible = false
		if scene.has_method("set_attach_rings_visible"):
			scene.set_attach_rings_visible(false)
	closed.emit()

# ------------------------------------------------------------------ drag and drop

func _input(event: InputEvent) -> void:
	if not visible or not _built or not interaction_enabled:
		return
	if scene != null and scene.has_method("note_activity"):
		scene.note_activity()
	if event is InputEventScreenTouch:
		_handle_touch(event as InputEventScreenTouch)
		return
	if event is InputEventScreenDrag:
		_handle_touch_drag(event as InputEventScreenDrag)
		return
	if event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).device == InputEvent.DEVICE_ID_EMULATION:
			# Round 32: mouse emulated from a finger is handled by the touch layer.
			return
		_drag_pointer = (event as InputEventMouseMotion).position
		if _press_family != "" and not _drag_active:
			if _drag_pointer.distance_to(_press_pos) > 10.0:
				var pid := _drag_part_id
				if pid == "":
					var category := str((ModelScript.FAMILIES.get(_press_family, {}) as Dictionary).get("category", ""))
					pid = model.design.get_slot_id(_press_family)
					if pid == "":
						pid = str(Catalog.get_default_id(category))
				_suppress_family = _press_family
				_begin_drag(_press_family, pid)
		if _drag_active:
			_update_drag(_drag_pointer)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and options_sheet != null and options_sheet.visible and not options_sheet.get_global_rect().has_point(mb.position):
			_close_options()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if _press_family != "":
				_press_family = ""
			if _drag_active:
				_finish_drag(mb.position)

# ------------------------------------------------------------------ touch (Round 32)

func _reset_touch_state() -> void:
	_touch_primary = -1
	_touch_mode = ""
	_touch_family = ""
	_touch_part_id = ""
	_touch_slot = ""
	_touch_drag_started = false
	_touch_fingers.clear()
	_touch_order.clear()
	_pinch_active = false
	_pinch_dist = 0.0
	_camera_locked_all = false
	_hold_down = false
	_hold_slot = ""
	_hold_fired = false

func _touch_handled_mode() -> bool:
	return _touch_mode in ["tile", "menu", "grip", "hotspot", "camera"]

func _vprect() -> Rect2:
	return Rect2(Vector2.ZERO, _vp)

func _pos_in_ui(pos: Vector2) -> bool:
	var rects: Array = []
	if top_bar != null:
		rects.append(top_bar)
	if part_panel != null:
		rects.append(part_panel)
	if hint_bar != null:
		rects.append(hint_bar)
	if options_sheet != null and options_sheet.visible:
		rects.append(options_sheet)
	if specs_card != null and specs_card.visible:
		rects.append(specs_card)
	if stats_panel != null and stats_panel.visible:
		rects.append(stats_panel)
	for c in rects:
		var ctrl := c as Control
		if ctrl != null and ctrl.get_global_rect().has_point(pos):
			return true
	return false

func _touch_hit(pos: Vector2) -> Dictionary:
	var out := {"mode": "camera", "family": "", "part_id": "", "slot": ""}
	if not _vprect().has_point(pos):
		out["mode"] = "ignore"
		return out
	# Placed-part hot-spots sit on the 3D stage and own tap, second tap and hold.
	for slot in hotspot_buttons.keys():
		var hb := hotspot_buttons[slot] as Button
		if hb != null and hb.visible and hb.get_global_rect().has_point(pos):
			out["mode"] = "hotspot"
			out["slot"] = str(slot)
			return out
	if part_panel != null and part_panel.get_global_rect().has_point(pos):
		for fam in tile_buttons.keys():
			var tile := tile_buttons[fam] as Button
			if tile == null or not is_instance_valid(tile) or not tile.is_visible_in_tree():
				continue
			if part_scroll != null and not part_scroll.get_global_rect().has_point(pos):
				continue
			if not tile.get_global_rect().has_point(pos):
				continue
			var row_parent := tile.get_parent()
			var menu := row_parent.get_node_or_null("BtnTileMenu") as Button if row_parent != null else null
			if menu != null and menu.get_global_rect().has_point(pos):
				# The 3-line button is a normal Button tap (mouse or finger).
				out["mode"] = "menu"
				out["family"] = str(fam)
				return out
			out["mode"] = "tile"
			out["family"] = str(fam)
			var category := str((ModelScript.FAMILIES.get(out["family"], {}) as Dictionary).get("category", ""))
			var pid := model.design.get_slot_id(str(out["family"]))
			if pid == "":
				pid = str(Catalog.get_default_id(category))
			out["part_id"] = pid
			return out
		# Empty panel area: leave the touch alone so panel scrolling still works.
		out["mode"] = "ignore"
		return out
	if options_sheet != null and options_sheet.visible and btn_drag_grip != null and btn_drag_grip.is_visible_in_tree() and btn_drag_grip.get_global_rect().has_point(pos):
		out["mode"] = "grip"
		out["family"] = model.options_family
		return out
	if options_sheet != null and options_sheet.visible and options_sheet.get_global_rect().has_point(pos):
		out["mode"] = "ignore"
		return out
	if _pos_in_ui(pos):
		out["mode"] = "ignore"
	return out

func _touch_distance() -> float:
	if _touch_order.size() < 2:
		return 0.0
	var a: Vector2 = _touch_fingers.get(int(_touch_order[0]), Vector2.ZERO)
	var b: Vector2 = _touch_fingers.get(int(_touch_order[1]), Vector2.ZERO)
	return a.distance_to(b)

func _handle_touch(t: InputEventScreenTouch) -> void:
	var pos := t.position
	if not t.pressed and t.index == _swallow_touch:
		_swallow_touch = -1
		_touch_fingers.erase(t.index)
		_touch_order.erase(t.index)
		get_viewport().set_input_as_handled()
		return
	if t.pressed:
		_touch_fingers[t.index] = pos
		_touch_order.append(t.index)
		if _touch_mode == "" and _touch_primary < 0 and _touch_order.size() == 1:
			_begin_touch_primary(t.index, pos)
		elif _touch_mode == "camera" and not _drag_active and not _camera_locked_all and _touch_order.size() == 2 and ModelScript.camera_allowed(_drag_active):
			# Second finger on empty space starts a pinch.
			_pinch_active = true
			_pinch_dist = _touch_distance()
		# Any other extra finger is ignored: it never cancels a part drag or orbits.
		if _touch_handled_mode():
			get_viewport().set_input_as_handled()
		return
	# Release or cancel.
	var was_primary: bool = t.index == _touch_primary
	_touch_fingers.erase(t.index)
	_touch_order.erase(t.index)
	if _touch_order.size() < 2:
		_pinch_active = false
		_pinch_dist = 0.0
	if was_primary and _touch_mode != "":
		_end_touch_primary(pos, t.canceled)
	if _touch_handled_mode():
		get_viewport().set_input_as_handled()

func _begin_touch_primary(index: int, pos: Vector2) -> void:
	_touch_primary = index
	_touch_start = pos
	_touch_last = pos
	_touch_drag_started = false
	_camera_locked_all = false
	if options_sheet != null and options_sheet.visible and not options_sheet.get_global_rect().has_point(pos):
		_close_options()
		_touch_mode = "ignore"
		_swallow_touch = index
		get_viewport().set_input_as_handled()
		return
	var hit: Dictionary = _touch_hit(pos)
	_touch_mode = str(hit.get("mode", "ignore"))
	_touch_family = str(hit.get("family", ""))
	_touch_part_id = str(hit.get("part_id", ""))
	_touch_slot = str(hit.get("slot", ""))
	match _touch_mode:
		"tile":
			# Block the mouse-emulated Button pressed; the touch release applies the tap,
			# or the drag begins after the slop and the release drops the part.
			_suppress_family = _touch_family
			_press_family = _touch_family
			_press_pos = pos
			_drag_part_id = _touch_part_id
		"grip":
			if _touch_family != "" and not _drag_active:
				_start_grip_drag(_touch_family, pos)
		"hotspot":
			_on_hotspot_down(_touch_slot)
		_:
			pass
	_sync_scene_busy()

func _handle_touch_drag(d: InputEventScreenDrag) -> void:
	var pos := d.position
	_touch_fingers[d.index] = pos
	if d.index != _touch_primary:
		# Extra finger: it can only pinch in camera mode, never during a part drag.
		if _touch_mode == "camera" and not _camera_locked_all and not _drag_active and _touch_fingers.size() >= 2 and scene != null and ModelScript.camera_allowed(_drag_active):
			var dist := _touch_distance()
			if _pinch_active and _pinch_dist > 0.001:
				scene.zoom_by(1.0 / ModelScript.pinch_zoom_factor(_pinch_dist, dist))
			_pinch_dist = dist
			_pinch_active = true
			get_viewport().set_input_as_handled()
		return
	if _touch_mode == "" or _camera_locked_all:
		return
	match _touch_mode:
		"tile":
			if not _touch_drag_started:
				if not ModelScript.touch_past_slop(_touch_start, pos):
					return
				_touch_drag_started = true
				_pinch_active = false
				_suppress_family = _touch_family
				_begin_drag(_touch_family, _touch_part_id)
			_update_drag(pos)
			get_viewport().set_input_as_handled()
		"grip":
			_touch_drag_started = true
			if _drag_active:
				_update_drag(pos)
			get_viewport().set_input_as_handled()
		"hotspot":
			# The hold keeps counting; release decides tap versus no tap.
			pass
		"camera":
			if _touch_fingers.size() >= 2:
				# Pinch only: two fingers never orbit.
				var dist2 := _touch_distance()
				if _pinch_active and _pinch_dist > 0.001 and scene != null:
					scene.zoom_by(1.0 / ModelScript.pinch_zoom_factor(_pinch_dist, dist2))
				_pinch_dist = dist2
			elif not _drag_active and scene != null and ModelScript.camera_allowed(_drag_active):
				scene.orbit_by(pos - _touch_last)
			_touch_last = pos
			get_viewport().set_input_as_handled()
		_:
			pass

func _end_touch_primary(pos: Vector2, canceled: bool) -> void:
	var mode := _touch_mode
	var started := _touch_drag_started
	var family := _touch_family
	var slot := _touch_slot
	_touch_mode = ""
	_touch_primary = -1
	_touch_drag_started = false
	match mode:
		"tile", "grip":
			if _drag_active:
				# Drop on empty space, on any panel, or off screen always cancels.
				if canceled or not _vprect().has_point(pos) or _pos_in_ui(pos):
					_cancel_drag()
				else:
					_finish_drag(pos)
			if mode == "tile" and not started and not canceled:
				_apply_tile_tap(family)
			if _suppress_family == family:
				_suppress_family = ""
			_touch_family = ""
			_touch_part_id = ""
		"hotspot":
			if _hold_slot == slot:
				_hold_down = false
				if canceled or ModelScript.touch_past_slop(_touch_start, pos):
					# Finger moved off the part or the gesture was cancelled: no tap.
					_hold_slot = ""
					_hold_fired = false
				else:
					_on_hotspot_up(slot)
			_touch_slot = ""
		"camera":
			_pinch_active = false
			_pinch_dist = 0.0
			if not _touch_order.is_empty():
				# A finger is still down: no orbit or pinch until every finger lifts.
				_camera_locked_all = true
		_:
			pass
	_sync_scene_busy()

func _cancel_drag() -> void:
	if not _drag_active:
		return
	# Same cancel path as an invalid drop: no state change, ghost flies back.
	var far := Vector2(-10000.0, -10000.0)
	_drag_snap = -1
	_finish_drag(far)

func _begin_drag(family: String, part_id: String) -> void:
	_drag_family = family
	_drag_part_id = part_id
	_drag_active = true
	_drag_snap = -1
	_drag_closer_frames = 0
	_drag_candidates.clear()
	_drag_slots.clear()
	_drag_destinations.clear()
	# Round 38: the model legality helper is the only snap rule.
	var poses: Dictionary = scene.slot_screen_positions()
	for slot in ModelScript.legal_snap_slots(family):
		var dest: String = ModelScript.placement_slot(family, str(slot))
		_drag_slots.append(str(slot))
		_drag_destinations.append(dest)
		_drag_candidates.append(Vector2((poses.get(slot, Vector2(0.5, 0.5)) as Vector2).x * _vp.x, (poses.get(slot, Vector2(0.5, 0.5)) as Vector2).y * _vp.y))
	scene.set_attach_rings_visible(true)
	scene.set_ghost(family, part_id, true, "free")
	# Drag picture is the dragged part's own picture plus a small name label.
	if drag_picture != null:
		drag_picture_icon.texture = _part_picture(part_id, family)
		var category := str((ModelScript.FAMILIES.get(family, {}) as Dictionary).get("category", family))
		var pname := str(Catalog.get_part(category, part_id).get("name", (ModelScript.FAMILIES.get(family, {}) as Dictionary).get("name", family)))
		drag_picture_label.text = pname.substr(0, 22)
		drag_picture.visible = true
	_set_viewport_mode(SubViewport.UPDATE_ALWAYS)
	_sync_process_state()
	last_ui_event = "drag_start:" + family
	_update_drag(_drag_pointer if _drag_pointer != Vector2.ZERO else _press_pos)

func _update_drag_picture(pointer: Vector2) -> void:
	if drag_picture == null:
		return
	# Float above-left of the finger; clamp inside the logical viewport.
	var p := pointer - Vector2(60.0, 82.0)
	p.x = clampf(p.x, 2.0, maxf(2.0, _vp.x - drag_picture.size.x - 2.0))
	p.y = clampf(p.y, 2.0, maxf(2.0, _vp.y - drag_picture.size.y - 2.0))
	drag_picture.position = p

func _update_drag(pointer: Vector2) -> void:
	if not _drag_active:
		return
	_drag_pointer = pointer
	var step: Dictionary = ModelScript.snap_step(_drag_candidates, pointer, _drag_snap, _drag_closer_frames)
	_drag_snap = int(step.get("index", -1))
	_drag_closer_frames = int(step.get("frames", 0))
	var target_slot := ""
	var dest_slot := ""
	if _drag_snap >= 0 and _drag_snap < _drag_slots.size():
		target_slot = str(_drag_slots[_drag_snap])
		dest_slot = str(_drag_destinations[_drag_snap])
	var state := "free"
	if target_slot != "":
		state = "valid"
	scene.highlight_attach_ring(target_slot)
	scene.set_ghost(_drag_family, _drag_part_id, true, state)
	var ndc := Vector2(clampf(pointer.x / maxf(1.0, _vp.x), 0.0, 1.0), clampf(pointer.y / maxf(1.0, _vp.y), 0.0, 1.0))
	if dest_slot != "":
		# Magnet: ghost sits on the destination slot's real 3D coaxial point.
		scene.ghost.position = scene.slot_world_pos(dest_slot)
	else:
		scene.move_ghost(ndc)
	_update_drag_picture(pointer)

func _finish_drag(pointer: Vector2) -> void:
	if not _drag_active:
		return
	_update_drag(pointer)
	var target_slot := ""
	var dest_slot := ""
	if _drag_snap >= 0 and _drag_snap < _drag_slots.size():
		target_slot = str(_drag_slots[_drag_snap])
		dest_slot = str(_drag_destinations[_drag_snap])
	var family := _drag_family
	var pid := _drag_part_id
	_drag_active = false
	_drag_family = ""
	_press_family = ""
	_press_pos = Vector2.ZERO
	_drag_part_id = ""
	if drag_picture != null:
		drag_picture.visible = false
	scene.set_attach_rings_visible(false)
	scene.highlight_attach_ring("")
	_sync_process_state()
	if target_slot != "" and dest_slot != "":
		var place_id := pid
		if Catalog.get_part(dest_slot, place_id).is_empty():
			place_id = str(Catalog.get_default_id(dest_slot))
		var res: Dictionary = model.place_at_slot(dest_slot, place_id)
		last_ui_event = "drop:" + dest_slot
		if bool(res.get("ok", false)):
			if bool(res.get("changed", false)):
				AudioManager.instance.play_event("hangar.place")
			status_label.text = "Placed on " + str((ModelScript.FAMILIES.get(target_slot, {}) as Dictionary).get("name", "rocket")).to_lower()
		model.options_family = ""
		scene.set_ghost(family, pid, true, "valid")
		scene.ghost.visible = false
		_refresh_all()
	else:
		last_ui_event = "drop_invalid"
		status_label.text = "Not near an attach point"
		# Free drop is a no-op: ghost flies back to the panel in 150 ms.
		_set_viewport_mode(SubViewport.UPDATE_ALWAYS)
		var start: Vector3 = scene.ghost.position
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(scene.ghost, "position", Vector3(-80.0, scene.stage_height * 0.6, start.z), 0.15)
		tw.tween_callback(func() -> void:
			if not _drag_active:
				scene.set_ghost(family, pid, false)
				_wake_viewport()
		)

# ------------------------------------------------------------------ public read API (tests)

func is_dragging() -> bool:
	return _drag_active

func get_drag_snap_slot() -> String:
	if _drag_snap >= 0 and _drag_snap < _drag_slots.size():
		return str(_drag_slots[_drag_snap])
	return ""

func get_drag_destination_slot() -> String:
	if _drag_snap >= 0 and _drag_snap < _drag_destinations.size():
		return str(_drag_destinations[_drag_snap])
	return ""

func get_layout_rects() -> Dictionary:
	return {
		"top_bar": top_bar.get_global_rect(),
		"readout": readout_label.get_global_rect() if readout_label != null else Rect2(),
		"part_panel": part_panel.get_global_rect(),
		"options": options_sheet.get_global_rect(),
		"specs": specs_card.get_global_rect(),
		"finish": specs_finish_panel.get_global_rect() if specs_finish_panel != null else Rect2(),
		"hint": hint_bar.get_global_rect(),
		"stats": stats_panel.get_global_rect(),
		"advanced": advanced_panel.get_global_rect() if advanced_panel != null else Rect2(),
	}

func visible_action_buttons() -> Array:
	var out: Array = []
	for b in [btn_back, btn_undo, btn_remove, btn_save, btn_use, btn_options, btn_specs, btn_sheet_close, btn_drag_grip, btn_specs_close, btn_colour_close]:
		if b != null and b.is_visible_in_tree():
			out.append(b)
	return out
