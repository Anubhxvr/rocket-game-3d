extends Control
## R21 Builder chrome: 156/220 rail, live 3D centre, 238/320 telemetry,
## Save/Use at panel bottom, Tree/Close/Help in top bar. Legacy panels stay
## hidden, inert and populated for existing numeric/save tests.

const T = preload("res://scripts/ui_tokens.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const ProgressionScript = preload("res://scripts/progression.gd")

const GRID_PATH := "res://assets/ui/r21_builder_grid.png"
const HALO_PATH := "res://assets/ui/r21_builder_halo.png"
const CATS := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]
const CAT_TITLES := {
	"booster_engine": "BOOSTER ENGINE",
	"booster_tank": "BOOSTER TANK",
	"ship_engine": "SHIP ENGINE",
	"ship_tank": "SHIP TANK",
	"nose": "NOSE",
	"fins": "FINS",
	"livery": "LIVERY",
}
const CAT_ICONS := {
	"booster_engine": "wrench",
	"booster_tank": "sliders",
	"ship_engine": "rocket",
	"ship_tank": "console",
	"nose": "next",
	"fins": "branch",
	"livery": "flag",
}

var builder = null
var compact: bool = true
var top_bg: ColorRect = null
var top_line: ColorRect = null
var lbl_title: Label = null
var btn_help: Button = null
var btn_tree: Button = null
var btn_close: Button = null
var line_name: LineEdit = null
var grid: TextureRect = null
var halo: TextureRect = null
var rail: Panel = null
var rail_scroll: ScrollContainer = null
var rail_list: GridContainer = null
var category_buttons: Dictionary = {}
var sheet: Panel = null
var sheet_title: Label = null
var sheet_close: Button = null
var remove_btn: Button = null
var part_scroll: ScrollContainer = null
var part_list: VBoxContainer = null
var part_rows: Dictionary = {}
var preview_host: Control = null
var stage_badge_1: Panel = null
var stage_badge_2: Panel = null
var lbl_stage_1: Label = null
var lbl_stage_2: Label = null
var telemetry_panel: Panel = null
var lbl_telemetry_title: Label = null
var row_labels: Array = []
var lbl_save_status: Label = null
var btn_save: Button = null
var btn_use: Button = null
var _built: bool = false
var _rail_w: float = 156.0
var _stats_w: float = 238.0
var _top_h: float = 48.0
var _last_center_rect: Rect2 = Rect2()

func _init(p_builder = null) -> void:
	builder = p_builder
	name = "R21Builder"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 1

func _new_label(node_name: String, text: String, font: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func build() -> bool:
	if builder == null or _built:
		return _built
	if not builder.is_node_ready():
		return false
	_built = true
	_adopt_legacy_controls()
	_build_topbar()
	_build_background()
	_build_rail()
	_build_sheet()
	_build_preview()
	_build_telemetry()
	builder.add_child(self)
	builder.move_child(self, 0)
	# Keep above backdrop and legacy layout but below overlays and part card.
	z_index = 1
	# Draw order: grid, halo, live preview, badges, then chrome panels.
	if grid != null:
		move_child(grid, 0)
	if halo != null:
		move_child(halo, 1)
	if preview_host != null:
		move_child(preview_host, 2)
	sync_all()
	var vp: Vector2 = builder.size if builder.size.x > 10.0 else (builder.get_viewport_rect().size if builder.is_inside_tree() else Vector2(1280, 720))
	apply_layout(vp)
	return true

func _adopt(node: Control) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != self:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		add_child(node)
	node.focus_mode = Control.FOCUS_ALL
	node.mouse_filter = Control.MOUSE_FILTER_STOP

func _adopt_legacy_controls() -> void:
	line_name = builder.get("_line_name")
	btn_help = builder.get("_btn_builder_help")
	btn_tree = builder.get("_btn_tech_tree")
	btn_close = builder.get("_btn_close_top")
	btn_save = builder.get("_btn_save")
	btn_use = builder.get("_btn_use")
	preview_host = Control.new()
	preview_host.name = "R21PreviewHost"
	preview_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_host.clip_contents = true
	add_child(preview_host)
	for n in [line_name, btn_help, btn_tree, btn_close, btn_save, btn_use]:
		_adopt(n)
	var prev = builder.get("_preview")
	if prev != null and is_instance_valid(prev):
		if prev.get_parent() != preview_host:
			if prev.get_parent() != null:
				prev.get_parent().remove_child(prev)
			preview_host.add_child(prev)
		prev.set_anchors_preset(Control.PRESET_TOP_LEFT)
		prev.position = Vector2.ZERO
		prev.size = Vector2(100, 100)
		prev.visible = true
		prev.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _build_background() -> void:
	grid = TextureRect.new()
	grid.name = "R21BuilderGrid"
	grid.texture = Kit.asset_texture(GRID_PATH)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grid.stretch_mode = TextureRect.STRETCH_TILE
	grid.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(grid)
	halo = TextureRect.new()
	halo.name = "R21BuilderHalo"
	halo.texture = Kit.asset_texture(HALO_PATH)
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	halo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	halo.modulate = Color(1, 1, 1, 0.92)
	add_child(halo)

func _build_topbar() -> void:
	top_bg = ColorRect.new()
	top_bg.name = "R21BuilderTopBarBg"
	top_bg.color = T.A_INK_SOLID
	top_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_bg)
	top_line = ColorRect.new()
	top_line.name = "R21BuilderTopLine"
	top_line.color = T.A_WHITE8
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_line)
	lbl_title = _new_label("R21BuilderTitle", "BUILDER", T.a_display_font(), T.A_TOPBAR_TITLE_C, T.A_TEXT1)
	add_child(lbl_title)
	if line_name != null:
		line_name.name = "LineEditDesignName"
		line_name.custom_minimum_size = Vector2(120, T.A_CONTROL_MIN)
		line_name.add_theme_font_override("font", T.a_body_font(false))
		line_name.add_theme_font_size_override("font_size", T.A_TYPE_BODY_C)
		line_name.add_theme_color_override("font_color", T.A_TEXT1)
		line_name.add_theme_color_override("font_placeholder_color", T.A_TEXT2)
		line_name.add_theme_color_override("caret_color", T.A_AMBER)
		line_name.add_theme_stylebox_override("normal", Kit.flat_box(T.A_SLATE, T.A_RADIUS_CARD, true, 10.0, 0.0))
		line_name.add_theme_stylebox_override("focus", Kit.flat_box(T.A_SLATE_PLUS, T.A_RADIUS_CARD, true, 10.0, 0.0))
		line_name.mouse_filter = Control.MOUSE_FILTER_STOP
		line_name.focus_mode = Control.FOCUS_ALL
		if line_name.get_parent() != self:
			if line_name.get_parent() != null:
				line_name.get_parent().remove_child(line_name)
			add_child(line_name)
		if line_name.text == "" and builder.get("_design") != null:
			line_name.text = str(builder.get("_design").design_name)
	if btn_help != null:
		btn_help.text = "Help"
		btn_help.icon = Kit.icon_texture("help", 48)
		Kit.apply_text_button(btn_help, T.A_RADIUS_CHIP)
		btn_help.custom_minimum_size = Vector2(44, T.A_CONTROL_MIN)
	if btn_tree != null:
		btn_tree.text = "TREE"
		btn_tree.icon = null
		Kit.apply_secondary(btn_tree, T.A_RADIUS_CHIP)
		btn_tree.custom_minimum_size = Vector2(44, T.A_CONTROL_MIN)
		btn_tree.clip_text = true
	if btn_close != null:
		btn_close.text = "CLOSE"
		btn_close.icon = null
		Kit.apply_secondary(btn_close, T.A_RADIUS_CHIP)
		btn_close.custom_minimum_size = Vector2(44, T.A_CONTROL_MIN)
		btn_close.clip_text = true
	for b in [btn_help, btn_tree, btn_close]:
		if b != null and (b as Button).get_parent() != self:
			add_child(b)

func _apply_rail_box(b: Button, active: bool, hover: bool = false) -> void:
	if b == null:
		return
	var bg := T.A_SLATE if (active or hover) else Color(0, 0, 0, 0)
	var sb := Kit.flat_box(bg, T.A_RADIUS_CARD, false, 8.0, 0.0)
	sb.content_margin_right = 4.0
	if active:
		sb.border_color = T.A_AMBER
		sb.border_width_left = 2
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	b.add_theme_stylebox_override("normal", sb)
	var hover_sb := Kit.flat_box(T.A_SLATE if not active else T.A_SLATE_PLUS, T.A_RADIUS_CARD, false, 8.0, 0.0)
	hover_sb.content_margin_right = 4.0
	if active:
		hover_sb.border_color = T.A_AMBER
		hover_sb.border_width_left = 2
	hover_sb.border_width_top = 0
	hover_sb.border_width_right = 0
	hover_sb.border_width_bottom = 0
	b.add_theme_stylebox_override("hover", hover_sb)
	b.add_theme_stylebox_override("pressed", hover_sb)
	b.add_theme_stylebox_override("focus", Kit._focus_box(T.A_RADIUS_CARD, 3.0))
	b.add_theme_color_override("font_color", T.A_TEXT1 if active else T.A_TEXT2)
	b.add_theme_color_override("font_hover_color", T.A_TEXT1)
	b.add_theme_color_override("font_pressed_color", T.A_TEXT1)
	b.add_theme_color_override("font_focus_color", T.A_TEXT1)
	for col_key in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(col_key, T.A_AMBER if active else T.A_TEXT2)

func _build_rail() -> void:
	rail = Panel.new()
	rail.name = "R21BuilderRail"
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	rail.add_theme_stylebox_override("panel", Kit.flat_box(T.A_INK_SOLID, 0, false, 0.0, 0.0))
	add_child(rail)
	rail_scroll = ScrollContainer.new()
	rail_scroll.name = "R21RailScroll"
	rail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rail_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	rail.add_child(rail_scroll)
	rail_list = GridContainer.new()
	rail_list.name = "R21RailList"
	rail_list.columns = 1
	rail_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail_list.add_theme_constant_override("h_separation", 8)
	rail_list.add_theme_constant_override("v_separation", 8)
	rail_scroll.add_child(rail_list)
	for cat in CATS:
		var b := Button.new()
		b.name = "R21Category_%s" % cat
		b.text = str(CAT_TITLES[cat])
		b.icon = Kit.icon_texture(str(CAT_ICONS[cat]), 48)
		b.focus_mode = Control.FOCUS_ALL
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.custom_minimum_size = Vector2(44, T.A_CONTROL_MIN)
		b.clip_text = true
		b.add_theme_font_override("font", T.a_body_font(true))
		b.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C)
		b.add_theme_constant_override("h_separation", 6)
		b.add_theme_constant_override("icon_max_width", 18)
		b.expand_icon = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("category", cat)
		b.pressed.connect(func() -> void:
			if builder != null and builder.has_method("open_slot_palette"):
				builder.open_slot_palette(cat))
		rail_list.add_child(b)
		category_buttons[cat] = b
		_apply_rail_box(b, false)

func _build_sheet() -> void:
	sheet = Panel.new()
	sheet.name = "R21PartSheet"
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.visible = false
	sheet.add_theme_stylebox_override("panel", Kit.sheet_box(T.A_RADIUS_CARD, 10.0))
	add_child(sheet)
	sheet_title = _new_label("R21SheetTitle", "BOOSTER ENGINE", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	sheet.add_child(sheet_title)
	sheet_close = Button.new()
	sheet_close.name = "R21PartSheetClose"
	sheet_close.text = "Close"
	sheet_close.focus_mode = Control.FOCUS_ALL
	sheet_close.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.apply_text_button(sheet_close, T.A_RADIUS_CHIP)
	sheet_close.pressed.connect(func() -> void:
		if builder != null and builder.has_method("close_palette"):
			builder.close_palette())
	sheet.add_child(sheet_close)
	part_scroll = ScrollContainer.new()
	part_scroll.name = "R21PartScroll"
	part_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	part_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sheet.add_child(part_scroll)
	part_list = VBoxContainer.new()
	part_list.name = "R21PartList"
	part_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	part_list.add_theme_constant_override("separation", 2)
	part_scroll.add_child(part_list)
	for cat in CATS:
		for part in PartCatalogScript.get_parts(str(cat)):
			var pid := str(part.get("id", ""))
			var row := Button.new()
			row.name = "R21PartButton_%s_%s" % [cat, pid]
			row.text = ""
			row.focus_mode = Control.FOCUS_ALL
			row.mouse_filter = Control.MOUSE_FILTER_STOP
			row.custom_minimum_size = Vector2(44, T.A_CONTROL_MIN)
			row.clip_text = true
			row.set_meta("category", cat)
			row.set_meta("part_id", pid)
			row.set_meta("part_name", str(part.get("name", pid)))
			var unlocked: bool = ProgressionScript.part_selectable(pid)
			row.disabled = not unlocked
			row.set_meta("locked", not unlocked)
			var thumb := TextureRect.new()
			thumb.name = "Thumb"
			thumb.texture = builder.get_part_thumbnail(pid) if builder.has_method("get_part_thumbnail") else null
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			thumb.position = Vector2(8, 6)
			thumb.size = Vector2(32, 32)
			row.add_child(thumb)
			var lbl := _new_label("Name", str(part.get("name", pid)) + ("" if unlocked else " · LOCKED"), T.a_body_font(false), T.A_TYPE_BODY_C, T.A_TEXT1)
			lbl.position = Vector2(48, 0)
			lbl.size = Vector2(150, T.A_CONTROL_MIN)
			row.add_child(lbl)
			row.pressed.connect(func() -> void:
				if builder != null and builder.has_method("_on_part_button_pressed"):
					builder._on_part_button_pressed(cat, pid)
					if builder.has_method("refresh_stats"):
						builder.refresh_stats()
					sync_all())
			row.set_meta("label", lbl)
			part_list.add_child(row)
			part_rows["%s/%s" % [cat, pid]] = row
	remove_btn = Button.new()
	remove_btn.name = "R21RemovePart"
	remove_btn.text = "REMOVE PART"
	remove_btn.focus_mode = Control.FOCUS_ALL
	remove_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.apply_secondary(remove_btn, T.A_RADIUS_CHIP)
	remove_btn.pressed.connect(func() -> void:
		var cat := str(builder.get("_active_category")) if builder != null else ""
		if builder != null and cat != "" and builder.has_method("remove_part"):
			builder.remove_part(cat, true)
			if builder.has_method("refresh_stats"):
				builder.refresh_stats()
			sync_all())
	sheet.add_child(remove_btn)

func _build_preview() -> void:
	stage_badge_1 = Panel.new()
	stage_badge_1.name = "R21StageBadge1"
	stage_badge_1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_badge_1.add_theme_stylebox_override("panel", Kit.flat_box(T.A_INK_SOLID, T.A_RADIUS_CHIP, true, 8.0, 2.0))
	add_child(stage_badge_1)
	lbl_stage_1 = _new_label("R21Stage1Label", "STAGE 1 · BOOSTER", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_AMBER)
	stage_badge_1.add_child(lbl_stage_1)
	stage_badge_2 = Panel.new()
	stage_badge_2.name = "R21StageBadge2"
	stage_badge_2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_badge_2.add_theme_stylebox_override("panel", Kit.flat_box(T.A_INK_SOLID, T.A_RADIUS_CHIP, true, 8.0, 2.0))
	add_child(stage_badge_2)
	lbl_stage_2 = _new_label("R21Stage2Label", "STAGE 2 · SHIP", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	stage_badge_2.add_child(lbl_stage_2)

func _build_telemetry() -> void:
	telemetry_panel = Panel.new()
	telemetry_panel.name = "R21TelemetryPanel"
	telemetry_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	telemetry_panel.add_theme_stylebox_override("panel", Kit.flat_box(T.A_INK_SOLID, 0, false, 0.0, 0.0))
	add_child(telemetry_panel)
	lbl_telemetry_title = _new_label("R21TelemetryTitle", "TELEMETRY", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	telemetry_panel.add_child(lbl_telemetry_title)
	var specs := [
		["R21DvLabel", "DELTA-V", "R21DvValue", "— m/s"],
		["R21TwrLabel", "TWR", "R21TwrValue", "—"],
		["R21WetMassLabel", "WET MASS", "R21WetMassValue", "—"],
		["R21PropellantLabel", "PROPELLANT", "R21PropellantValue", "—"],
	]
	for spec in specs:
		var ll := _new_label(str(spec[0]), str(spec[1]), T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
		telemetry_panel.add_child(ll)
		var vl := _new_label(str(spec[2]), str(spec[3]), T.a_mono_font(), T.A_TYPE_DATA_C, T.A_TEXT1)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		telemetry_panel.add_child(vl)
		row_labels.append({"label": ll, "value": vl})
	lbl_save_status = _new_label("R21SaveStatus", "", T.a_body_font(false), T.A_TYPE_LABEL_C, T.A_TEXT2)
	telemetry_panel.add_child(lbl_save_status)
	if btn_save != null:
		if btn_save.get_parent() != null:
			btn_save.get_parent().remove_child(btn_save)
		telemetry_panel.add_child(btn_save)
		btn_save.text = "SAVE"
		Kit.apply_secondary(btn_save, T.A_RADIUS_SHEET)
		btn_save.custom_minimum_size = Vector2(44, T.A_CONTROL_MIN)
		btn_save.add_theme_font_override("font", T.a_body_font(true))
	if btn_use != null:
		if btn_use.get_parent() != null:
			btn_use.get_parent().remove_child(btn_use)
		telemetry_panel.add_child(btn_use)
		btn_use.text = "USE"
		Kit.apply_primary(btn_use)
		btn_use.custom_minimum_size = Vector2(44, T.A_CONTROL_MIN)
		btn_use.add_theme_font_override("font", T.a_body_font(true))

func sync_all() -> void:
	if builder == null or not is_instance_valid(builder):
		return
	sync_palette()
	refresh_stats()

func sync_palette() -> void:
	if builder == null:
		return
	var open: bool = bool(builder.get("_palette_open"))
	var active_cat := str(builder.get("_active_category"))
	if sheet != null:
		sheet.visible = open and active_cat != ""
	if sheet_title != null:
		sheet_title.text = str(CAT_TITLES.get(active_cat, "PARTS"))
	for cat in category_buttons.keys():
		var b := category_buttons[cat] as Button
		_apply_rail_box(b, open and str(cat) == active_cat)
	var design = builder.get_current_design() if builder.has_method("get_current_design") else null
	for key in part_rows.keys():
		var row := part_rows[key] as Button
		var parts: PackedStringArray = str(key).split("/")
		var cat := str(parts[0])
		var pid := str(parts[1])
		row.visible = cat == active_cat
		var selected: bool = design != null and str(design.get_slot_id(cat)) == pid
		var unlocked: bool = ProgressionScript.part_selectable(pid)
		var sb := Kit.flat_box(T.A_SLATE if selected else Color(0, 0, 0, 0), T.A_RADIUS_CARD, selected, 6.0, 0.0)
		if selected:
			sb.border_color = T.A_AMBER
			sb.border_width_left = 2
		var hover := Kit.flat_box(T.A_SLATE_PLUS, T.A_RADIUS_CARD, false, 6.0, 0.0)
		row.add_theme_stylebox_override("normal", sb)
		row.add_theme_stylebox_override("hover", hover)
		row.add_theme_stylebox_override("pressed", hover)
		row.add_theme_stylebox_override("focus", Kit._focus_box(T.A_RADIUS_CARD, 3.0))
		row.add_theme_stylebox_override("disabled", Kit.flat_box(Color(0, 0, 0, 0), T.A_RADIUS_CARD, false, 6.0, 0.0))
		row.add_theme_color_override("font_disabled_color", T.A_TEXT3)
		var lbl := row.get_node_or_null("Name") as Label
		if lbl != null:
			lbl.add_theme_color_override("font_color", T.A_TEXT1 if unlocked else T.A_TEXT3)
		var thumb := row.get_node_or_null("Thumb") as TextureRect
		if thumb != null:
			thumb.modulate = Color(1, 1, 1, 1 if unlocked else 0.45)
	if remove_btn != null:
		var has_part: bool = design != null and str(design.get_slot_id(active_cat)) != ""
		remove_btn.disabled = not has_part
		remove_btn.modulate = Color(1, 1, 1, 1 if has_part else 0.55)

func refresh_stats() -> void:
	if builder == null or not is_instance_valid(builder):
		return
	var ev: Dictionary = builder.get("_last_eval") if builder.get("_last_eval") != null else {}
	var design = builder.get_current_design() if builder.has_method("get_current_design") else null
	var valid: bool = not ev.is_empty() and design != null and design.is_complete()
	var dv: float = float(ev.get("total_ideal_payload", 0.0)) if not ev.is_empty() else 0.0
	var twr: float = float(ev.get("twr_launch", 0.0)) if not ev.is_empty() else 0.0
	var wet: float = float(ev.get("wet_mass_kg", 0.0)) if not ev.is_empty() else 0.0
	var prop: float = float(ev.get("propellant_kg", 0.0)) if not ev.is_empty() else 0.0
	if row_labels.size() >= 4:
		(row_labels[0]["value"] as Label).text = ("%s m/s" % _fmt_int(int(round(dv)))) if valid else "—"
		(row_labels[1]["value"] as Label).text = ("%.2f" % twr) if valid else "—"
		(row_labels[1]["value"] as Label).add_theme_color_override("font_color", T.A_GO if valid and twr >= 1.05 else (T.A_STOP if valid and twr < 1.0 else T.A_TEXT1))
		(row_labels[2]["value"] as Label).text = ("%s t" % _fmt_int(int(round(wet / 1000.0)))) if valid else "—"
		(row_labels[3]["value"] as Label).text = ("%s t" % _fmt_int(int(round(prop / 1000.0)))) if valid else "—"
	if lbl_save_status != null:
		var st = builder.get("_lbl_status")
		var st_txt: String = str(st.text) if st != null else ""
		lbl_save_status.text = st_txt
		lbl_save_status.tooltip_text = st_txt
	if design != null:
		var ship_ok: bool = str(design.get_slot_id("ship_engine")) != ""
		if stage_badge_2 != null:
			stage_badge_2.visible = ship_ok
		if stage_badge_1 != null:
			stage_badge_1.visible = str(design.get_slot_id("booster_engine")) != ""
	var prev = builder.get("_preview")
	if prev != null and is_instance_valid(prev) and prev.has_method("set_desired_height_px"):
		prev.set_desired_height_px(330.0 if compact else 480.0, preview_host.size.y if preview_host != null else 342.0)
	apply_layout(builder.size if builder.size.x > 10.0 else (builder.get_viewport_rect().size if builder.is_inside_tree() else Vector2(1280, 720)))

func _fmt_int(n: int) -> String:
	var neg: bool = n < 0
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out

func apply_layout(vp: Vector2) -> void:
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	compact = vp.x <= 900.0 or vp.y <= 480.0
	_top_h = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	var safe: Rect2 = SafeArea.for_viewport(vp)
	_rail_w = 172.0 if compact else 220.0
	_stats_w = 238.0 if compact else 320.0
	var btn_px: int = T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W
	var title_px: int = T.A_TOPBAR_TITLE_C if compact else T.A_TOPBAR_TITLE_W
	# Top bar.
	if top_bg != null:
		top_bg.position = safe.position
		top_bg.size = Vector2(safe.size.x, _top_h)
	if top_line != null:
		top_line.position = Vector2(safe.position.x, safe.position.y + _top_h - 1.0)
		top_line.size = Vector2(safe.size.x, 1.0)
	var padx: float = 10.0 if compact else 16.0
	var top_y: float = safe.position.y + maxf(0.0, (_top_h - T.A_CONTROL_MIN) * 0.5)
	if lbl_title != null:
		lbl_title.add_theme_font_size_override("font_size", title_px)
		lbl_title.position = Vector2(safe.position.x + padx, top_y)
		lbl_title.size = Vector2(94.0 if compact else 126.0, T.A_CONTROL_MIN)
	var line_x: float = safe.position.x + padx + (94.0 if compact else 126.0) + 8.0
	var close_w: float = 69.0 if compact else 92.0
	var tree_w: float = 64.0 if compact else 88.0
	var help_w: float = 80.0 if compact else 92.0
	var gap_top: float = 8.0
	var right_x: float = safe.end.x - padx
	var close_x: float = right_x - close_w
	var tree_x: float = close_x - gap_top - tree_w
	var help_x: float = tree_x - gap_top - help_w
	var line_w: float = maxf(96.0, help_x - gap_top - line_x)
	if line_name != null:
		line_name.position = Vector2(line_x, top_y)
		line_name.size = Vector2(line_w, T.A_CONTROL_MIN)
		line_name.custom_minimum_size = Vector2(96.0, T.A_CONTROL_MIN)
		line_name.add_theme_font_size_override("font_size", T.A_TYPE_BODY_C if compact else T.A_TYPE_BODY_W)
	for entry in [[btn_help, help_x, help_w], [btn_tree, tree_x, tree_w], [btn_close, close_x, close_w]]:
		var b := entry[0] as Button
		if b != null:
			b.position = Vector2(float(entry[1]), top_y)
			b.size = Vector2(float(entry[2]), T.A_CONTROL_MIN)
			b.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
			b.add_theme_font_size_override("font_size", btn_px)
	# Rail.
	var body_h: float = safe.size.y - _top_h
	if rail != null:
		rail.position = Vector2(safe.position.x, safe.position.y + _top_h)
		rail.size = Vector2(_rail_w, body_h)
		var rp: float = 6.0 if compact else 12.0
		if rail_scroll != null:
			rail_scroll.position = Vector2(rp, rp)
			rail_scroll.size = Vector2(_rail_w - rp * 2.0, body_h - rp * 2.0)
		var cols: int = 2 if compact else 1
		var inner_rail: float = _rail_w - rp * 2.0
		var col_w: float = inner_rail if cols == 1 else floorf((inner_rail - 8.0) * 0.5)
		if rail_list != null:
			rail_list.columns = cols
			rail_list.custom_minimum_size = Vector2(inner_rail, 0)
		for cat in category_buttons.keys():
			var rb := category_buttons[cat] as Button
			rb.icon = null if compact else Kit.icon_texture(str(CAT_ICONS[cat]), 48)
			rb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if compact else TextServer.AUTOWRAP_OFF
			rb.custom_minimum_size = Vector2(col_w, T.A_CONTROL_MIN)
			rb.size = Vector2(col_w, T.A_CONTROL_MIN)
			rb.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
	# Part sheet.
	if sheet != null:
		var sp: float = 8.0
		var sx: float = safe.position.x + _rail_w + (6.0 if compact else 10.0)
		var sy: float = safe.position.y + _top_h + sp
		var sw: float = 224.0 if compact else 288.0
		var sh: float = maxf(120.0, safe.end.y - sy - sp)
		sheet.position = Vector2(sx, sy)
		sheet.size = Vector2(sw, sh)
		var pad_s: float = 8.0
		if sheet_title != null:
			sheet_title.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
			sheet_title.position = Vector2(pad_s + 2.0, 0)
			sheet_title.size = Vector2(sw - 84.0, T.A_CONTROL_MIN)
		if sheet_close != null:
			sheet_close.position = Vector2(sw - 72.0, 0)
			sheet_close.size = Vector2(64.0, T.A_CONTROL_MIN)
			sheet_close.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
			sheet_close.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W)
		if remove_btn != null:
			var rw: float = sw - pad_s * 2.0
			remove_btn.position = Vector2(pad_s, T.A_CONTROL_MIN + 2.0)
			remove_btn.size = Vector2(rw, T.A_CONTROL_MIN)
			remove_btn.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
			remove_btn.add_theme_font_size_override("font_size", btn_px)
		if part_scroll != null:
			var scroll_y: float = T.A_CONTROL_MIN + 2.0 + T.A_CONTROL_MIN + 6.0
			part_scroll.position = Vector2(pad_s, scroll_y)
			part_scroll.size = Vector2(sw - pad_s * 2.0, maxf(44.0, sh - scroll_y - pad_s))
		if part_list != null:
			part_list.custom_minimum_size = Vector2(sw - pad_s * 2.0 - 2.0, 0)
		for key in part_rows.keys():
			var row := part_rows[key] as Button
			var rw2: float = sw - pad_s * 2.0 - 4.0
			row.custom_minimum_size = Vector2(rw2, T.A_CONTROL_MIN)
			row.size = Vector2(rw2, T.A_CONTROL_MIN)
			var lbl := row.get_node_or_null("Name") as Label
			if lbl != null:
				lbl.add_theme_font_size_override("font_size", T.A_TYPE_BODY_C if compact else T.A_TYPE_BODY_W)
				lbl.position = Vector2(46.0, 0)
				lbl.size = Vector2(maxf(40.0, rw2 - 52.0), T.A_CONTROL_MIN)
	# Centre preview + halo + badges.
	var cx: float = safe.position.x + _rail_w
	var cw: float = maxf(80.0, safe.size.x - _rail_w - _stats_w)
	_last_center_rect = Rect2(cx, safe.position.y + _top_h, cw, body_h)
	if halo != null:
		var hs: float = minf(cw * 0.94, body_h * 0.92)
		hs = maxf(120.0, hs)
		halo.position = Vector2(cx + (cw - hs) * 0.5, safe.position.y + _top_h + (body_h - hs) * 0.5)
		halo.size = Vector2(hs, hs)
	if preview_host != null:
		preview_host.position = _last_center_rect.position
		preview_host.size = _last_center_rect.size
		var prev = builder.get("_preview") if builder != null else null
		if prev != null and is_instance_valid(prev) and prev.get_parent() == preview_host:
			prev.position = Vector2.ZERO
			prev.size = preview_host.size
			prev.custom_minimum_size = Vector2(0, 0)
			if prev.has_method("set_desired_height_px"):
				prev.set_desired_height_px(330.0 if compact else 480.0, preview_host.size.y)
	var badge_h: float = 26.0
	var badge_w: float = 132.0 if compact else 164.0
	if stage_badge_2 != null:
		stage_badge_2.position = Vector2(cx + 8.0, _top_h + body_h * 0.32)
		stage_badge_2.size = Vector2(badge_w, badge_h)
		if lbl_stage_2 != null:
			lbl_stage_2.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
			lbl_stage_2.position = Vector2(2, 0)
			lbl_stage_2.size = Vector2(badge_w - 4.0, badge_h - 4.0)
	if stage_badge_1 != null:
		stage_badge_1.position = Vector2(cx + 8.0, _top_h + body_h * 0.62)
		stage_badge_1.size = Vector2(badge_w, badge_h)
		if lbl_stage_1 != null:
			lbl_stage_1.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
			lbl_stage_1.position = Vector2(2, 0)
			lbl_stage_1.size = Vector2(badge_w - 4.0, badge_h - 4.0)
	# Telemetry panel.
	if telemetry_panel != null:
		telemetry_panel.position = Vector2(safe.end.x - _stats_w, safe.position.y + _top_h)
		telemetry_panel.size = Vector2(_stats_w, body_h)
		var tp: float = 14.0 if compact else 24.0
		var inner_w: float = _stats_w - tp * 2.0
		var outer_pad: float = 8.0 if compact else 0.0
		var ty: float = tp
		if lbl_telemetry_title != null:
			lbl_telemetry_title.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
			lbl_telemetry_title.position = Vector2(outer_pad + tp, ty)
			lbl_telemetry_title.size = Vector2(inner_w, 18.0)
			ty += 24.0
		var row_h: float = 42.0 if compact else 54.0
		for entry in row_labels:
			var ll := entry["label"] as Label
			var vl := entry["value"] as Label
			ll.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
			ll.position = Vector2(outer_pad + tp, ty)
			ll.size = Vector2(inner_w * 0.5, row_h)
			vl.add_theme_font_size_override("font_size", T.A_TYPE_DATA_C if compact else T.A_TYPE_DATA_W)
			vl.position = Vector2(outer_pad + tp + inner_w * 0.52, ty)
			vl.size = Vector2(inner_w * 0.48, row_h)
			ty += row_h
		if lbl_save_status != null:
			var btn_h2: float = T.A_CONTROL_MIN if compact else 56.0
			var by: float = body_h - (12.0 if compact else 24.0) - btn_h2
			lbl_save_status.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
			lbl_save_status.position = Vector2(outer_pad + tp, by - 24.0)
			lbl_save_status.size = Vector2(inner_w, 20.0)
			var btn_gap: float = 8.0 if compact else 12.0
			var bw: float = (inner_w - btn_gap) * 0.5
			if btn_save != null:
				btn_save.position = Vector2(outer_pad + tp, by)
				btn_save.size = Vector2(bw, btn_h2)
				btn_save.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
				btn_save.add_theme_font_size_override("font_size", btn_px)
			if btn_use != null:
				btn_use.position = Vector2(outer_pad + tp + bw + btn_gap, by)
				btn_use.size = Vector2(bw, btn_h2)
				btn_use.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
				btn_use.add_theme_font_size_override("font_size", btn_px)
	queue_redraw()

func visible_controls() -> Array:
	var out: Array = []
	if top_bg == null:
		return out
	for b in [line_name, btn_help, btn_tree, btn_close, btn_save, btn_use, sheet_close, remove_btn]:
		if b != null and is_instance_valid(b) and (b as Control).is_visible_in_tree():
			out.append(b)
	for cat in category_buttons.keys():
		var rb := category_buttons[cat] as Button
		if rb != null and rb.is_visible_in_tree():
			out.append(rb)
	if sheet != null and sheet.visible:
		for key in part_rows.keys():
			var row := part_rows[key] as Button
			if row != null and row.is_visible_in_tree():
				out.append(row)
	return out
