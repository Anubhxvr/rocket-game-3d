extends RefCounted
## R1 "Cold vacuum, warm signal" Title screen.
## Left-column editorial layout over the live PlanetVisual Earth (or Low baked
## fallback). No glass panel, no cards, no satellites, no "?" tile, no chevrons.
## Reuses the existing Button objects and MenuController handlers so flows and
## resume/launch safety stay unchanged.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const BrandScript = preload("res://scripts/ui_kit/aether_brand.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SafeAreaScript = preload("res://scripts/ui_safe_area.gd")

const ROW_DEFS := [
	["hangar", "Hangar", "wrench"],
	["tech_tree", "Tech Tree", "branch"],
	["free_flight", "Free Flight", "rocket"],
]

var menu = null
var root: Control = null
var scrim: TextureRect = null
var grain: TextureRect = null
var layout: Control = null
var brand: Control = null
var btn_launch: Button = null
var btn_resume: Button = null
var pilot_chip: PanelContainer = null
var pilot_label: Label = null
var rows: Array = []
var text_buttons: Array = []
var btn_settings: Button = null
var btn_help: Button = null
var btn_quit: Button = null
var dim: ColorRect = null
var compact: bool = true
var _covered: bool = false
var _col_rect: Rect2 = Rect2()
var _scrim_key: String = ""

func _init(menu_ref) -> void:
	menu = menu_ref

func build() -> bool:
	if menu == null:
		return false
	var screen := menu.get_node_or_null("TitleScreen") as Control
	if screen == null:
		return false
	var old_panel := screen.get_node_or_null("Panel") as Control
	if old_panel != null:
		old_panel.visible = false
	root = Control.new()
	root.name = "R18Title"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(root)

	scrim = TextureRect.new()
	scrim.name = "TitleScrim"
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(scrim)

	grain = TextureRect.new()
	grain.name = "TitleGrain"
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	grain.texture = Kit.grain_texture()
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(grain)

	layout = Control.new()
	layout.name = "TitleLayout"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(layout)

	brand = BrandScript.new()
	brand.name = "TitleBrand"
	layout.add_child(brand)

	# Primary: reuse the scene Continue button and the Round 12 Resume button.
	btn_launch = menu.btn_launch
	btn_resume = menu._resume_btn_title
	_adopt(btn_launch, layout)
	_adopt(btn_resume, layout)
	if btn_launch != null:
		btn_launch.name = "BtnLaunch"
		btn_launch.text = "BUILD ROCKET"
		btn_launch.add_theme_font_override("font", T.a_body_font(true))
		Kit.apply_primary(btn_launch)
	if btn_resume != null:
		btn_resume.name = "BtnResumeFlightTitle"
		btn_resume.add_theme_font_override("font", T.a_body_font(true))
		Kit.apply_primary(btn_resume)

	# Five quiet rows. Reuse existing buttons so their signal handlers stay valid.
	var campaign: Button = menu.btn_campaign_title
	var mc: Button = menu.btn_mission_control_title
	var hangar: Button = menu.btn_rocket_builder_title
	var tree := Button.new()
	tree.name = "BtnTechTreeTitle"
	tree.pressed.connect(func() -> void:
		if menu.has_method("_play_ui"):
			menu._play_ui("ui.tap")
		menu._open_tech_tree())
	var free := Button.new()
	free.name = "BtnFreeFlightTitle"
	free.pressed.connect(func() -> void:
		if menu.has_method("_play_ui"):
			menu._play_ui("ui.tap")
		menu._open_hangar_2d())
	var row_nodes := {
		"campaign": campaign,
		"mission_control": mc,
		"hangar": hangar,
		"tech_tree": tree,
		"free_flight": free,
	}
	rows.clear()
	for def in ROW_DEFS:
		var key := str(def[0])
		var b := row_nodes.get(key) as Button
		if b == null:
			continue
		_adopt(b, layout)
		b.text = str(def[1])
		b.icon = Kit.icon_texture(str(def[2]), 48)
		b.set_meta("primary", false)
		Kit.apply_row(b, compact)
		rows.append(b)

	# Bottom-right text actions inside the left column.
	btn_settings = Button.new()
	btn_settings.name = "BtnSettingsTitle"
	btn_settings.text = "Settings"
	btn_settings.pressed.connect(func() -> void: menu._on_settings_pressed())
	btn_help = menu.btn_controls_title
	btn_help.name = "BtnControls"
	btn_help.text = "Help"
	btn_help.icon = Kit.icon_texture("help", 48)
	btn_quit = Button.new()
	btn_quit.name = "BtnQuitTitle"
	btn_quit.text = "Quit"
	btn_quit.pressed.connect(func() -> void:
		if menu.has_method("_play_ui"):
			menu._play_ui("ui.back")
		if menu.get_tree() != null:
			menu.get_tree().quit())
	text_buttons = [btn_settings, btn_help, btn_quit]
	for b in text_buttons:
		var tb := b as Button
		_adopt(tb, layout)
		tb.set_meta("primary", false)
		tb.add_theme_font_override("font", T.a_body_font(false))
		Kit.apply_text_button(tb, T.A_RADIUS_CHIP)

	# Pilot chip (status tag, top-right over the Earth sky).
	pilot_chip = PanelContainer.new()
	pilot_chip.name = "TitlePilotChip"
	pilot_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pilot_chip.add_theme_stylebox_override("panel", Kit.chip_box())
	layout.add_child(pilot_chip)
	pilot_label = Label.new()
	pilot_label.name = "LblPilotChip"
	pilot_label.add_theme_font_override("font", T.a_body_font(true))
	pilot_label.add_theme_color_override("font_color", T.A_TEXT2)
	pilot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pilot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pilot_chip.add_child(pilot_label)

	dim = ColorRect.new()
	dim.name = "TitleDim"
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = Color(T.A_VOID.r, T.A_VOID.g, T.A_VOID.b, 0.0)
	dim.visible = false
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	if menu.btn_new != null:
		menu.btn_new.visible = false
	if menu.mission_cards != null:
		menu.mission_cards.visible = false
	refresh()
	apply_layout(menu.get_viewport_rect().size)
	return true

func _adopt(node: Control, parent: Node) -> void:
	if node == null or parent == null:
		return
	if node.get_parent() != parent:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		parent.add_child(node)
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.mouse_filter = Control.MOUSE_FILTER_STOP

func _mission_display() -> String:
	var mission: Dictionary = {}
	if menu != null and menu.has_method("_selected_mission_safe"):
		mission = menu._selected_mission_safe()
	if mission.is_empty():
		mission = MissionCatalogScript.get_mission(MissionCatalogScript.get_default_id())
	var mid := str(mission.get("id", MissionCatalogScript.get_default_id()))
	var title := str(mission.get("name", "Earth Orbit / 01"))
	var slash := title.find(" / ")
	if slash > 0:
		title = title.substr(0, slash)
	var code := ""
	if mid == "earth_orbit_01":
		code = "M01"
	elif mid.begins_with("I") and mid.length() == 3:
		code = "M" + mid.substr(1)
	return (code + " " + title).strip_edges()

func refresh() -> void:
	if root == null:
		return
	# Round 39: one clear entry: BUILD ROCKET opens the hangar.
	if btn_launch != null:
		btn_launch.text = "BUILD ROCKET"
	var has_resume: bool = btn_resume != null and btn_resume.visible
	if btn_launch != null:
		btn_launch.visible = not has_resume
	var rank := "Cadet"
	var raw := str(ProfileScript.get_rank()).strip_edges()
	if raw != "":
		rank = raw
	if pilot_label != null:
		pilot_label.text = "PILOT · " + rank.to_upper()
	apply_layout(menu.get_viewport_rect().size)
	if scrim != null:
		scrim.queue_redraw()

func style_primary(btn: Button) -> void:
	if btn != null:
		btn.set_meta("primary", true)
		btn.add_theme_font_override("font", T.a_body_font(true))
		Kit.apply_primary(btn)

func apply_tier(_tier: int) -> void:
	# R1 Title has one flat look on every tier; Low keeps the baked Earth fallback.
	if root != null:
		refresh_icons()

func refresh_icons() -> void:
	for i in ROW_DEFS.size():
		var b := rows[i] as Button if i < rows.size() else null
		if b != null:
			b.icon = Kit.icon_texture(str(ROW_DEFS[i][2]), 48)

func set_covered(covered: bool) -> void:
	_covered = covered
	if dim == null:
		return
	dim.visible = covered
	dim.color = Color(T.A_VOID.r, T.A_VOID.g, T.A_VOID.b, 0.46 if covered else 0.0)

func is_covered() -> bool:
	return _covered

func set_fade_alpha(a: float) -> void:
	if root != null:
		root.modulate.a = clampf(a, 0.0, 1.0)

func apply_layout(vp: Vector2) -> void:
	if root == null or vp.x <= 0.0 or vp.y <= 0.0:
		return
	compact = vp.x <= 900.0 or vp.y <= 480.0
	var safe: Rect2 = SafeAreaScript.for_viewport(vp)
	var low: bool = safe.size.y < 480.0
	var margin: float = T.A_MARGIN_C if compact else T.A_MARGIN_W
	var col_w: float = minf(520.0 if compact else 480.0, maxf(260.0, safe.size.x - margin * 2.0))
	var top: float = T.A_SPACE_2 if compact else 24.0
	var brand_h: float = 50.0 if compact else 72.0
	var primary_h: float = T.A_CONTROL_MIN if compact else 56.0
	var row_h: float = T.A_CONTROL_MIN if compact else 48.0
	var gap_brand: float = T.A_SPACE_2
	var gap_row: float = 10.0
	var bottom_margin: float = T.A_SPACE_2
	var row_font_px: int = T.A_TYPE_SECTION_C if compact else T.A_TYPE_SECTION_W
	var btn_font_px: int = T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W
	var col_x: float = safe.position.x + margin
	var full_w: float = maxf(220.0, safe.size.x - margin * 2.0)
	_col_rect = Rect2(col_x, safe.position.y, full_w, safe.size.y)
	var y: float = safe.position.y + top
	brand.position = Vector2(col_x, y)
	brand.size = Vector2(minf(full_w, col_w), brand_h)
	if brand.has_method("configure"):
		brand.configure(compact)
	y += brand_h + gap_brand
	var row_xs: Array = []
	var row_ys: Array = []
	if low:
		# 844x390: three rows left, two right, so the amber action stays in the
		# lower half and every target keeps 8 px of clear space.
		var grid_w: float = full_w
		var cw: float = floorf((grid_w - gap_row) * 0.5)
		for i in rows.size():
			var col := 0 if i % 2 == 0 else 1
			var r := i / 2
			row_xs.append(col_x + float(col) * (cw + gap_row))
			row_ys.append(y + float(r) * (row_h + gap_row))
		var row_end: float = y + 3.0 * row_h + 2.0 * gap_row
		var primary_y: float = maxf(row_end + gap_row, safe.position.y + safe.size.y * 0.5)
		primary_y = minf(primary_y, safe.end.y - bottom_margin - T.A_CONTROL_MIN)
		var widths_low: Array = []
		var total_low: float = 0.0
		var text_px_low: int = T.A_TYPE_BUTTON_C
		for b in text_buttons:
			var tb0 := b as Button
			var tw0: float = T.a_body_font(false).get_string_size(tb0.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_px_low).x
			var bw0: float = maxf(T.A_CONTROL_MIN, tw0 + (48.0 if tb0.icon != null else 28.0))
			widths_low.append(bw0)
			total_low += bw0
		total_low += float(maxi(0, text_buttons.size() - 1)) * gap_row
		var primary_w: float = maxf(T.A_CONTROL_MIN, cw - total_low)
		if btn_launch != null:
			btn_launch.custom_minimum_size = Vector2(primary_w, primary_h)
			btn_launch.position = Vector2(col_x, primary_y)
			btn_launch.size = Vector2(primary_w, primary_h)
			btn_launch.add_theme_font_size_override("font_size", btn_font_px)
		if btn_resume != null:
			btn_resume.custom_minimum_size = Vector2(primary_w, primary_h)
			btn_resume.position = Vector2(col_x, primary_y)
			btn_resume.size = Vector2(primary_w, primary_h)
			btn_resume.add_theme_font_size_override("font_size", btn_font_px)
		var bx_low: float = col_x + full_w - total_low
		for i in text_buttons.size():
			var tb := text_buttons[i] as Button
			tb.position = Vector2(bx_low, primary_y)
			tb.size = Vector2(float(widths_low[i]), T.A_CONTROL_MIN)
			tb.custom_minimum_size = Vector2(float(widths_low[i]), T.A_CONTROL_MIN)
			tb.add_theme_font_size_override("font_size", text_px_low)
			bx_low += float(widths_low[i]) + gap_row
	else:
		for i in rows.size():
			row_xs.append(col_x)
			row_ys.append(y + float(i) * (row_h + gap_row))
		var rows_end: float = y + float(rows.size()) * row_h + float(maxi(0, rows.size() - 1)) * gap_row
		var text_px: int = T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W
		var widths: Array = []
		var total_w: float = 0.0
		for b in text_buttons:
			var tb1 := b as Button
			var tw1: float = T.a_body_font(false).get_string_size(tb1.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_px).x
			var bw1: float = maxf(T.A_CONTROL_MIN, tw1 + (48.0 if tb1.icon != null else 28.0))
			widths.append(bw1)
			total_w += bw1
		total_w += float(maxi(0, text_buttons.size() - 1)) * gap_row
		# Keep the primary action clearly in the lower half even when the button's
		# natural minimum height is a little taller than the requested height.
		var primary_y2: float = maxf(rows_end + gap_row, safe.position.y + safe.size.y * 0.5 + 8.0)
		primary_y2 = minf(primary_y2, safe.end.y - bottom_margin - T.A_CONTROL_MIN - gap_row - primary_h)
		if btn_launch != null:
			btn_launch.custom_minimum_size = Vector2(col_w, primary_h)
			btn_launch.position = Vector2(col_x, primary_y2)
			btn_launch.size = Vector2(col_w, primary_h)
			btn_launch.add_theme_font_size_override("font_size", btn_font_px)
		if btn_resume != null:
			btn_resume.custom_minimum_size = Vector2(col_w, primary_h)
			btn_resume.position = Vector2(col_x, primary_y2)
			btn_resume.size = Vector2(col_w, primary_h)
			btn_resume.add_theme_font_size_override("font_size", btn_font_px)
		var bx: float = col_x + col_w - total_w
		var by: float = primary_y2 + primary_h + gap_row
		for i in text_buttons.size():
			var tb2 := text_buttons[i] as Button
			tb2.position = Vector2(bx, by)
			tb2.size = Vector2(float(widths[i]), T.A_CONTROL_MIN)
			tb2.custom_minimum_size = Vector2(float(widths[i]), T.A_CONTROL_MIN)
			tb2.add_theme_font_size_override("font_size", text_px)
			bx += float(widths[i]) + gap_row
	for i in rows.size():
		var rb := rows[i] as Button
		var rw: float = full_w if low else col_w
		if low:
			var grid_w2: float = full_w
			rw = floorf((grid_w2 - gap_row) * 0.5)
		rb.position = Vector2(float(row_xs[i]), float(row_ys[i]))
		rb.size = Vector2(rw, row_h)
		rb.custom_minimum_size = Vector2(rw, row_h)
		rb.add_theme_font_size_override("font_size", row_font_px)
		Kit.apply_row(rb, compact)
	# Pilot chip top-right, clear of the title block.
	if pilot_chip != null and pilot_label != null:
		pilot_label.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
		pilot_label.add_theme_font_override("font", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W, T.A_TRACK_LABEL_C if compact else T.A_TRACK_LABEL_W))
		var pmin: Vector2 = pilot_chip.get_combined_minimum_size()
		var chip_w: float = maxf(pmin.x, 120.0 if compact else 144.0)
		var chip_h: float = 28.0 if compact else 32.0
		pilot_chip.position = Vector2(safe.end.x - margin - chip_w, safe.position.y + top)
		pilot_chip.size = Vector2(chip_w, chip_h)
	# Scrim: 92% Void under the full text column, then fade to 0 left to right.
	var hold_px: float = col_x + full_w
	var fade_end_px: float = hold_px + (260.0 if compact else 420.0)
	fade_end_px = minf(fade_end_px, vp.x)
	var key := "%d:%d" % [int(vp.x), int(vp.y)]
	if scrim != null and key != _scrim_key:
		_scrim_key = key
		scrim.texture = Kit.make_scrim_texture(hold_px / vp.x, fade_end_px / vp.x)
	# Grain is 64 px tiled at its 4.3% alpha.
	if grain != null:
		grain.modulate = Color(1, 1, 1, 1)

func column_rect() -> Rect2:
	return _col_rect

func primary_rect() -> Rect2:
	if btn_resume != null and btn_resume.visible:
		return btn_resume.get_global_rect()
	return btn_launch.get_global_rect() if btn_launch != null else Rect2()

func visible_controls() -> Array:
	var out: Array = []
	if btn_resume != null and btn_resume.visible:
		out.append(btn_resume)
	elif btn_launch != null and btn_launch.visible:
		out.append(btn_launch)
	for b in rows:
		var rb := b as Button
		if rb != null and is_instance_valid(rb) and rb.visible:
			out.append(rb)
	for b in text_buttons:
		var tb := b as Button
		if tb != null and is_instance_valid(tb) and tb.visible:
			out.append(tb)
	return out
