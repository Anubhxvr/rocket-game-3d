extends Control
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

signal closed
signal legacy_builder_requested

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
var hint_bar: Control = null
var search_edit: LineEdit = null
var lbl_title: Label = null
var lbl_design: Label = null
var lbl_hint: Label = null
var status_label: Label = null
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
var options_list: VBoxContainer = null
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
var _drag_slot_names: Array = []
var _suppress_family: String = ""
var _hold_slot: String = ""
var _hold_ms: float = 0.0
var _hold_fired: bool = false
var _hold_down: bool = false
var _sheet_right_x: float = 0.0
var last_ui_event: String = ""

func _init() -> void:
	name = "HangarEditor"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

func setup(gm) -> void:
	game_manager = gm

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
	_refresh_all()
	call_deferred("_after_open")

func _after_open() -> void:
	_vp = size if size.x > 10.0 else (get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720))
	apply_layout(_vp)
	_refresh_all()

func _exit_tree() -> void:
	if scene != null and is_instance_valid(scene):
		pass

func _build() -> void:
	_built = true
	_build_3d()
	ui = Control.new()
	ui.name = "HangarUI"
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	_build_top_bar()
	_build_part_panel()
	_build_right_zone()
	_build_hint_bar()
	_build_hotspots()
	_vp = Vector2(1280, 720)
	apply_layout(_vp)

func _build_3d() -> void:
	container = SubViewportContainer.new()
	container.name = "HangarViewportHost"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	viewport = SubViewport.new()
	viewport.name = "HangarViewport"
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.size = Vector2i(1280, 720)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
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
	btn_use.text = "USE"
	_primary(btn_use)
	btn_use.pressed.connect(_on_use)
	top_bar.add_child(btn_use)
	btn_legacy = _secondary_button("BtnLegacyBuilder", "OLD BUILDER")
	btn_legacy.pressed.connect(func() -> void: legacy_builder_requested.emit())
	top_bar.add_child(btn_legacy)
	status_label = _new_label("HangarStatus", "", 10, GO)
	top_bar.add_child(status_label)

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
	options_list = VBoxContainer.new()
	options_list.add_theme_constant_override("separation", 4)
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
	# Colour strip: tank finishes only.
	colour_strip = Panel.new()
	colour_strip.name = "HangarColourStrip"
	colour_strip.add_theme_stylebox_override("panel", Kit.sheet_box(T.A_RADIUS_CARD, 6.0))
	colour_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	colour_strip.visible = false
	ui.add_child(colour_strip)
	colour_title = _new_label("ColourTitle", "TANK\nFINISH", 9, TEXT2, T.a_body_font(true))
	colour_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colour_title.clip_text = false
	colour_strip.add_child(colour_title)
	btn_colour_close = _secondary_button("BtnColourClose", "X")
	btn_colour_close.pressed.connect(func() -> void: _close_colour())
	colour_strip.add_child(btn_colour_close)
	finish_scroll = ScrollContainer.new()
	finish_scroll.name = "FinishScroll"
	finish_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colour_strip.add_child(finish_scroll)
	var fbox := VBoxContainer.new()
	fbox.add_theme_constant_override("separation", 4)
	finish_scroll.add_child(fbox)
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
		fbox.add_child(b)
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
		var lab := _new_label("StatLabel_" + key, str(pair[1]), 9, TEXT3, T.a_body_font(true))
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
		b.add_theme_stylebox_override("normal", Kit.flat_box(Color(0.04, 0.07, 0.11, 0.55), 22, true, 0.0, 0.0))
		b.add_theme_stylebox_override("hover", Kit.flat_box(Color(0.07, 0.11, 0.17, 0.9), 22, true, 0.0, 0.0))
		b.add_theme_stylebox_override("pressed", Kit.flat_box(Color(0.07, 0.11, 0.17, 0.9), 22, true, 0.0, 0.0))
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		ui.add_child(b)
		var slot_name: String = slot
		b.button_down.connect(_on_hotspot_down.bind(slot_name))
		b.button_up.connect(_on_hotspot_up.bind(slot_name))
		b.gui_input.connect(_on_hotspot_gui.bind(slot_name))
		hotspot_buttons[slot] = b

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

func _refresh_all() -> void:
	if not _built:
		return
	_advanced = UiDepth.is_advanced()
	_sync_advanced_visibility()
	_refresh_chips()
	_refresh_tiles()
	_refresh_options()
	_refresh_specs()
	_refresh_colour()
	apply_layout(_vp)
	_refresh_stats()
	_refresh_hint()
	_refresh_hotspots()
	if scene != null and model != null:
		scene.update_design(model.design)

func _sync_advanced_visibility() -> void:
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
		tile.custom_minimum_size = Vector2(68, 64)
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
		bar.size = Vector2(4, 52)
		tile.add_child(bar)
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = _make_part_icon(str(family))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(16, 2)
		icon.size = Vector2(44, 44)
		tile.add_child(icon)
		var name_lbl := _new_label("Name", str(fam.get("name", family)), 10, TEXT1, T.a_body_font(true))
		name_lbl.position = Vector2(8, 44)
		name_lbl.size = Vector2(56, 14)
		name_lbl.add_theme_font_size_override("font_size", 9)
		tile.add_child(name_lbl)
		var role_lbl := _new_label("Role", str(fam.get("role", "")), 7, TEXT2, T.a_body_font(true))
		role_lbl.position = Vector2(8, 56)
		role_lbl.size = Vector2(58, 10)
		role_lbl.add_theme_font_size_override("font_size", 7)
		tile.add_child(role_lbl)
		var menu_btn := Button.new()
		menu_btn.name = "BtnTileMenu"
		menu_btn.text = "☰"
		menu_btn.focus_mode = Control.FOCUS_NONE
		menu_btn.position = Vector2(36, 0)
		menu_btn.size = Vector2(32, 40)
		menu_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		menu_btn.add_theme_font_size_override("font_size", 17)
		menu_btn.add_theme_color_override("font_color", TEXT1)
		menu_btn.add_theme_color_override("font_hover_color", AMBER)
		menu_btn.add_theme_stylebox_override("normal", Kit.flat_box(Color(0, 0, 0, 0), 6, false, 0.0, 0.0))
		menu_btn.add_theme_stylebox_override("hover", Kit.flat_box(SLATE_PLUS, 6, true, 0.0, 0.0))
		menu_btn.add_theme_stylebox_override("pressed", Kit.flat_box(SLATE_PLUS, 6, true, 0.0, 0.0))
		tile.add_child(menu_btn)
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
	for part in parts:
		var pid := str(part.get("id", ""))
		var b := Button.new()
		b.name = "Variant_" + pid
		b.text = ""
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(200, 48)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		var active := pid == current_id
		b.add_theme_stylebox_override("normal", Kit.flat_box(SLATE_PLUS if active else SLATE, T.A_RADIUS_CARD, true, 6.0, 0.0))
		b.add_theme_stylebox_override("hover", Kit.flat_box(SLATE_PLUS, T.A_RADIUS_CARD, true, 6.0, 0.0))
		b.add_theme_stylebox_override("pressed", Kit.flat_box(SLATE_PLUS, T.A_RADIUS_CARD, true, 6.0, 0.0))
		options_list.add_child(b)
		var nm := _new_label("VariantName", str(part.get("name", pid)), 11, TEXT1, T.a_body_font(true))
		nm.position = Vector2(8, 4)
		nm.size = Vector2(184, 17)
		b.add_child(nm)
		var delta := _new_label("VariantDelta", model.variant_delta(fam, pid), 9, AMBER if active else TEXT2)
		delta.position = Vector2(8, 23)
		delta.size = Vector2(184, 16)
		b.add_child(delta)
		if _advanced:
			var exact := _new_label("VariantExact", _exact_variant_line(fam, part), 8, TEXT3, T.a_mono_font())
			exact.position = Vector2(8, 34)
			exact.size = Vector2(184, 12)
			b.add_child(exact)
		b.pressed.connect(_on_variant_pressed.bind(fam, pid))
		variant_rows.append(b)
	grip_label.text = ":::  DRAG OUT  " + str((Catalog.get_part(str(fd.get("category", "")), current_id) as Dictionary).get("name", "Part")).substr(0, 16)
	grip_label.position = Vector2(12, 0)
	grip_label.size = Vector2(200, 44)

func _exact_variant_line(fam: String, part: Dictionary) -> String:
	var category := str((ModelScript.FAMILIES.get(fam, {}) as Dictionary).get("category", ""))
	if category.ends_with("tank"):
		return "%.1f t dry · %.0f t fuel" % [float(part.get("mass_kg", 0.0)) / 1000.0, float(part.get("propellant_kg", 0.0)) / 1000.0]
	if category.ends_with("engine"):
		return "%.1f MN · %.0f s Isp" % [float(part.get("thrust_n", 0.0)) / 1.0e6, float(part.get("isp_s", 0.0))]
	return "%.1f t dry · %.1f m" % [float(part.get("mass_kg", 0.0)) / 1000.0, float(part.get("length_m", 0.0))]

func _refresh_specs() -> void:
	if specs_card == null:
		return
	var sp := model.specs_for_selected()
	var open := not sp.is_empty()
	specs_card.visible = open
	if not open:
		return
	if _advanced:
		(specs_labels["dry"] as Dictionary)["value"].text = "%.1f t  (stack %.1f t)" % [float(sp.get("dry_mass_t", 0.0)), float(sp.get("stack_dry_t", 0.0))]
		(specs_labels["wet"] as Dictionary)["value"].text = "%.1f t  (stack %.1f t)" % [float(sp.get("wet_mass_t", 0.0)), float(sp.get("stack_wet_t", 0.0))]
		(specs_labels["thrust"] as Dictionary)["value"].text = "%.1f MN" % float(sp.get("thrust_mn", 0.0))
		(specs_labels["isp"] as Dictionary)["value"].text = "%.0f s" % float(sp.get("isp_s", 0.0))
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
	if colour_strip == null:
		return
	var open := model != null and model.is_tank_selected()
	colour_strip.visible = open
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

func _refresh_hint() -> void:
	if lbl_hint == null:
		return
	if model.options_family != "":
		lbl_hint.text = "Pick a variant, or press and drag the grip out to place it."
	elif model.selected_slot != "":
		lbl_hint.text = "Part selected. Right-click the part or press SPECS to see its numbers."
	else:
		lbl_hint.text = "Drag a part from the left to the rocket. Press ☰ to open its options."
	if btn_undo != null:
		btn_undo.disabled = not model.can_undo()
	if btn_remove != null:
		btn_remove.disabled = model.selected_slot == "" or model.design.get_slot_id(model.selected_slot) == ""
	if btn_specs != null:
		btn_specs.disabled = model.selected_slot == ""
	if btn_options != null:
		btn_options.disabled = model.selected_slot == ""

func _refresh_hotspots() -> void:
	var positions: Dictionary = scene.slot_screen_positions() if scene != null else {}
	for slot in hotspot_buttons.keys():
		var b := hotspot_buttons[slot] as Button
		var has_part := str(model.design.get_slot_id(str(slot))) != ""
		b.visible = has_part
		b.text = "≡"
		var active: bool = str(model.selected_slot) == str(slot)
		b.add_theme_color_override("font_color", AMBER if active else TEXT1)

# ------------------------------------------------------------------ layout

func apply_layout(vp: Vector2) -> void:
	_vp = vp
	_compact = vp.x <= 900.0 or vp.y <= 480.0
	if not _built:
		return
	var W := vp.x
	var H := vp.y
	var top_h := 48.0
	var left_w := 152.0
	var right_w := 232.0 if not _compact else 220.0
	var gap := 8.0
	if container != null:
		container.position = Vector2.ZERO
		container.size = vp
	if ui != null:
		ui.size = vp
	# Top bar.
	top_bar.position = Vector2.ZERO
	top_bar.size = Vector2(W, top_h)
	var top_line := top_bar.get_node_or_null("TopBarLine") as Control
	if top_line != null:
		top_line.position = Vector2(0, top_h - 1.0)
		top_line.size = Vector2(W, 1.0)
	var x := 8.0
	lbl_title.position = Vector2(x, 0)
	lbl_title.size = Vector2(76, top_h)
	x += 78.0
	lbl_design.position = Vector2(x, 0)
	lbl_design.size = Vector2(maxf(40.0, W * 0.18), top_h)
	var bw := 44.0 if _compact else 56.0
	var right_x := W - 8.0
	btn_use.position = Vector2(right_x - 72.0, 2.0)
	btn_use.size = Vector2(72.0, top_h - 4.0)
	right_x -= 80.0
	btn_save.position = Vector2(right_x - bw, 2.0)
	btn_save.size = Vector2(bw, top_h - 4.0)
	right_x -= bw + 6.0
	btn_remove.position = Vector2(right_x - bw - 8.0, 2.0)
	btn_remove.size = Vector2(bw + 8.0, top_h - 4.0)
	right_x -= bw + 14.0
	btn_undo.position = Vector2(right_x - bw, 2.0)
	btn_undo.size = Vector2(bw, top_h - 4.0)
	right_x -= bw + 6.0
	btn_back.position = Vector2(right_x - bw, 2.0)
	btn_back.size = Vector2(bw, top_h - 4.0)
	right_x -= bw + 8.0
	btn_legacy.position = Vector2(right_x - 82.0, 2.0)
	btn_legacy.size = Vector2(82.0, top_h - 4.0)
	right_x -= 88.0
	status_label.position = Vector2(maxf(200.0, W * 0.28), 0)
	status_label.size = Vector2(maxf(40.0, right_x - W * 0.28), top_h)
	# Part panel.
	part_panel.position = Vector2(gap, top_h + gap)
	part_panel.size = Vector2(left_w, H - top_h - gap * 2.0)
	var ptitle := part_panel.get_node_or_null("PartPanelTitle") as Label
	if ptitle != null:
		ptitle.position = Vector2(8, 2)
		ptitle.size = Vector2(130, 14)
	# 2 x 2 category chips.
	var cw := (left_w - 16.0 - 4.0) * 0.5
	var chip_ids := ["engines", "tanks", "boosters", "utility"]
	for i in chip_ids.size():
		var cb := chip_buttons[chip_ids[i]] as Button
		cb.position = Vector2(8.0 + float(i % 2) * (cw + 4.0), 16.0 + float(i / 2) * 22.0)
		cb.size = Vector2(cw, 20.0)
		cb.add_theme_font_size_override("font_size", 9)
	var y := 62.0
	if _advanced:
		var sl := part_panel.get_node_or_null("AdvancedSearchLabel") as Control
		if sl != null:
			sl.position = Vector2(8, 60)
			sl.size = Vector2(left_w - 16, 12)
		if search_edit != null:
			search_edit.position = Vector2(8, 72)
			search_edit.size = Vector2(left_w - 16, 24)
			search_edit.add_theme_font_size_override("font_size", 10)
		y = 100.0
	if part_scroll != null:
		part_scroll.position = Vector2(6, y)
		part_scroll.size = Vector2(left_w - 12, maxf(44.0, part_panel.size.y - y - 6.0))
	# Right zone anchors.
	var tank_selected: bool = model != null and model.is_tank_selected()
	_sheet_right_x = W - right_w - 16.0 - (58.0 if tank_selected else 0.0)
	options_sheet.position = Vector2(_sheet_right_x, top_h + 16.0)
	options_sheet.size = Vector2(right_w, minf(266.0, H - top_h - 72.0))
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
	specs_card.position = Vector2(_sheet_right_x, top_h + 16.0)
	specs_card.size = Vector2(right_w, minf(270.0, H - top_h - 72.0))
	_layout_specs(right_w, specs_card.size.y)
	# Colour strip right edge, only shown by refresh for a tank.
	var strip_w := 56.0
	colour_strip.position = Vector2(W - strip_w - 6.0, top_h + 24.0)
	colour_strip.size = Vector2(strip_w, minf(240.0, H - top_h - 56.0))
	btn_colour_close.position = Vector2(6, 2)
	btn_colour_close.size = Vector2(44, 44)
	colour_title.position = Vector2(4, 46)
	colour_title.size = Vector2(48, 18)
	if finish_scroll != null:
		finish_scroll.position = Vector2(6, 66)
		finish_scroll.size = Vector2(50.0, maxf(44.0, colour_strip.size.y - 72.0))
	# Stats panel below the right zone or bottom-left free space.
	var stats_w := right_w
	var stats_h := 108.0 if _compact else (126.0 if _advanced else 108.0)
	stats_panel.position = Vector2(W - stats_w - 16.0, H - stats_h - 10.0)
	stats_panel.size = Vector2(stats_w, stats_h)
	_layout_stats(stats_w, stats_h)
	# Hint bar bottom centre between left panel and right zone.
	var hx := left_w + gap * 2.0
	var hw := maxf(180.0, W - hx - stats_w - 26.0)
	hint_bar.position = Vector2(hx, H - 56.0)
	hint_bar.size = Vector2(hw, 46.0)
	lbl_hint.position = Vector2(10, 2)
	lbl_hint.size = Vector2(maxf(40.0, hw - 154.0), 42.0)
	lbl_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_hint.clip_text = false
	btn_options.position = Vector2(hw - 146.0, 2.0)
	btn_options.size = Vector2(68.0, 42.0)
	btn_specs.position = Vector2(hw - 74.0, 2.0)
	btn_specs.size = Vector2(68.0, 42.0)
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
	var y := 48.0
	for key in order:
		var e: Dictionary = specs_labels.get(key, {})
		var lab := e.get("label") as Label
		var val := e.get("value") as Label
		if lab == null or val == null:
			continue
		if key == "hint":
			lab.position = Vector2(10, y)
			lab.size = Vector2(w - 20, 12)
			y += 12.0
			val.position = Vector2(10, y)
			val.size = Vector2(w - 20, maxf(24.0, h - y - 6.0))
			val.add_theme_font_size_override("font_size", 10)
			val.add_theme_color_override("font_color", TEXT2)
			val.clip_text = true
			continue
		lab.position = Vector2(10, y)
		lab.size = Vector2(70, 15)
		lab.add_theme_font_size_override("font_size", 8)
		val.position = Vector2(82, y - 1.0)
		val.size = Vector2(w - 92, 17)
		val.add_theme_font_size_override("font_size", 10)
		if key == "part":
			val.add_theme_font_override("font", T.a_body_font(true))
			val.text = val.text.split(" · ")[0]
		y += 17.0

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
		lab.size = Vector2(cw - 4.0, 12.0)
		val.position = Vector2(10.0 + col * cw, ty + 12.0)
		val.size = Vector2(cw - 4.0, 20.0)
		i += 1

func _refresh_hotspot_positions() -> void:
	if scene == null or hotspot_buttons.is_empty():
		return
	var poses: Dictionary = scene.slot_screen_positions()
	for slot in hotspot_buttons.keys():
		var b := hotspot_buttons[slot] as Button
		var uv: Vector2 = poses.get(slot, Vector2(0.5, 0.5))
		b.position = Vector2(clampf(uv.x * _vp.x - 22.0, 160.0, _vp.x - 300.0), clampf(uv.y * _vp.y - 22.0, 52.0, _vp.y - 110.0))
		b.size = Vector2(44, 44)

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

func _on_tile_pressed(family: String) -> void:
	if _suppress_family == family:
		_suppress_family = ""
		return
	# Short click on the tile opens its options sheet (visible path to variants).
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
	model.place(category, part_id)
	_refresh_all()

func _on_variant_pressed(family: String, part_id: String) -> void:
	var res: Dictionary = model.swap_variant(family, part_id)
	last_ui_event = "variant:" + part_id
	if bool(res.get("changed", false)):
		status_label.text = "Part swapped"
	_refresh_all()

func _on_grip_down() -> void:
	if model.options_family == "":
		return
	var family := model.options_family
	var category := str((ModelScript.FAMILIES.get(family, {}) as Dictionary).get("category", ""))
	var pid := model.design.get_slot_id(family)
	if pid == "":
		pid = str(Catalog.get_default_id(category))
	_press_family = family
	_drag_part_id = pid
	_press_pos = get_viewport().get_mouse_position()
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

func _on_hotspot_up(slot: String) -> void:
	_hold_down = false
	if _hold_fired:
		_hold_fired = false
		return
	if _hold_slot == slot:
		_select_slot(slot)
		model.options_family = slot
		last_ui_event = "hotspot:" + slot
		_refresh_all()

func _on_hotspot_gui(event: InputEvent, slot: String) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			_select_slot(slot)
			model.options_family = ""
			last_ui_event = "right_click:" + slot
			_refresh_all()
			accept_event()

func _process(delta: float) -> void:
	if not visible or not _built:
		return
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
	var ok := SaveStoreScript.save_design(model.design)
	status_label.text = "Saved" if ok else "Could not save"
	last_ui_event = "save"
	_refresh_all()

func _on_use() -> void:
	if not model.design.is_complete():
		status_label.text = "Add the missing parts first"
		return
	SaveStoreScript.save_design(model.design)
	if game_manager != null and game_manager.has_method("set_rocket_design"):
		game_manager.set_rocket_design(DesignScript.from_dict(model.design.to_dict()))
	last_ui_event = "use"
	status_label.text = "Using " + str(model.design.design_name)
	_close_editor()

func _on_back() -> void:
	last_ui_event = "back"
	_close_editor()

func _close_editor() -> void:
	visible = false
	_drag_active = false
	_press_family = ""
	if scene != null and scene.ghost != null:
		scene.ghost.visible = false
		if scene.has_method("set_attach_rings_visible"):
			scene.set_attach_rings_visible(false)
	closed.emit()

# ------------------------------------------------------------------ drag and drop

func _input(event: InputEvent) -> void:
	if not visible or not _built:
		return
	if event is InputEventMouseMotion:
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
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if _press_family != "":
				_press_family = ""
			if _drag_active:
				_finish_drag(mb.position)

func _begin_drag(family: String, part_id: String) -> void:
	_drag_family = family
	_drag_part_id = part_id
	_drag_active = true
	_drag_snap = -1
	_drag_closer_frames = 0
	_drag_candidates.clear()
	_drag_slots.clear()
	var kind := str((ModelScript.FAMILIES.get(family, {}) as Dictionary).get("kind", ""))
	var all_slots := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]
	var poses: Dictionary = scene.slot_screen_positions()
	for slot in all_slots:
		var sk := str((ModelScript.FAMILIES.get(slot, {}) as Dictionary).get("kind", ""))
		if sk != kind:
			continue
		_drag_slots.append(slot)
		_drag_candidates.append(Vector2((poses.get(slot, Vector2(0.5, 0.5)) as Vector2).x * _vp.x, (poses.get(slot, Vector2(0.5, 0.5)) as Vector2).y * _vp.y))
	scene.set_attach_rings_visible(true)
	scene.set_ghost(family, part_id, true, "free")
	last_ui_event = "drag_start:" + family
	_update_drag(_drag_pointer if _drag_pointer != Vector2.ZERO else _press_pos)

func _update_drag(pointer: Vector2) -> void:
	if not _drag_active:
		return
	_drag_pointer = pointer
	var step: Dictionary = ModelScript.snap_step(_drag_candidates, pointer, _drag_snap, _drag_closer_frames)
	_drag_snap = int(step.get("index", -1))
	_drag_closer_frames = int(step.get("frames", 0))
	var target_slot := ""
	if _drag_snap >= 0 and _drag_snap < _drag_slots.size():
		target_slot = str(_drag_slots[_drag_snap])
	var state := "free"
	if target_slot != "":
		state = "valid"
	scene.highlight_attach_ring(target_slot)
	scene.set_ghost(_drag_family, _drag_part_id, true, state)
	var ndc := Vector2(clampf(pointer.x / maxf(1.0, _vp.x), 0.0, 1.0), clampf(pointer.y / maxf(1.0, _vp.y), 0.0, 1.0))
	if target_slot != "":
		# Magnet: ghost sits on the real 3D coaxial point.
		scene.ghost.position = scene.slot_world_pos(target_slot)
	else:
		scene.move_ghost(ndc)

func _finish_drag(pointer: Vector2) -> void:
	if not _drag_active:
		return
	_update_drag(pointer)
	var target_slot := ""
	if _drag_snap >= 0 and _drag_snap < _drag_slots.size():
		target_slot = str(_drag_slots[_drag_snap])
	var family := _drag_family
	var pid := _drag_part_id
	_drag_active = false
	_drag_family = ""
	_press_family = ""
	_press_pos = Vector2.ZERO
	_drag_part_id = ""
	scene.set_attach_rings_visible(false)
	scene.highlight_attach_ring("")
	if target_slot != "":
		# The snapped slot decides the stage. Use dragged variant if it fits,
		# otherwise that slot category's matching option (same family).
		var category := str((ModelScript.FAMILIES.get(target_slot, {}) as Dictionary).get("category", ""))
		var place_id := pid
		if Catalog.get_part(category, place_id).is_empty():
			place_id = str(Catalog.get_default_id(category))
		var res: Dictionary = model.place_at_slot(target_slot, place_id)
		last_ui_event = "drop:" + target_slot
		if bool(res.get("ok", false)):
			status_label.text = "Placed on " + str((ModelScript.FAMILIES.get(target_slot, {}) as Dictionary).get("name", "rocket")).to_lower()
		model.options_family = ""
		scene.set_ghost(family, pid, true, "valid")
		scene.ghost.visible = false
		_refresh_all()
	else:
		last_ui_event = "drop_invalid"
		status_label.text = "Not near an attach point"
		# Free drop is a no-op: ghost flies back to the panel in 150 ms.
		var start: Vector3 = scene.ghost.position
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(scene.ghost, "position", Vector3(-80.0, scene.stage_height * 0.6, start.z), 0.15)
		tw.tween_callback(func() -> void:
			if not _drag_active:
				scene.set_ghost(family, pid, false)
		)

# ------------------------------------------------------------------ public read API (tests)

func is_dragging() -> bool:
	return _drag_active

func get_drag_snap_slot() -> String:
	if _drag_snap >= 0 and _drag_snap < _drag_slots.size():
		return str(_drag_slots[_drag_snap])
	return ""

func get_layout_rects() -> Dictionary:
	return {
		"part_panel": part_panel.get_global_rect(),
		"options": options_sheet.get_global_rect(),
		"specs": specs_card.get_global_rect(),
		"colour": colour_strip.get_global_rect(),
		"hint": hint_bar.get_global_rect(),
	}

func visible_action_buttons() -> Array:
	var out: Array = []
	for b in [btn_back, btn_undo, btn_remove, btn_save, btn_use, btn_options, btn_specs, btn_sheet_close, btn_drag_grip, btn_specs_close, btn_colour_close]:
		if b != null and b.is_visible_in_tree():
			out.append(b)
	return out
