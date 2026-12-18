extends Control
## Round 11B: Tech Tree overlay. Five named tiers, 30 part nodes (one per
## design part id), existing part thumbnails, name, cost and one of four calm
## states: Unlocked / Can unlock / Not enough XP / Full game locked.
## Existing First Light style, Motion helper on every button, reduce-motion
## aware, >= 88 px targets at 844x390, 1280x720 and 1565x720.

const ProgressionScript = preload("res://scripts/progression.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")
const TechTreeScript = preload("res://scripts/tech_tree.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const MotionScript = preload("res://scripts/motion.gd")
const Round14UIScript = preload("res://scripts/round14_ui.gd")

signal closed
signal help_requested

const MIN_TARGET := 88.0
const NODE_HEIGHT_COMPACT := 92.0
const NODE_HEIGHT_DESKTOP := 112.0

var _built: bool = false
var _compact: bool = false
var _margin: MarginContainer = null
var _panel: PanelContainer = null
var _lbl_xp: Label = null
var _lbl_status: Label = null
var _tech_vbox: VBoxContainer = null
var _scroll: ScrollContainer = null
var _grids: Array = []
var _node_buttons: Dictionary = {}
var _name_labels: Array = []
var _thumb_cache: Dictionary = {}
var _status_text: String = ""
var _status_color: Color = InterfaceStyle.SAND
var _detail_reserve: Control = null
var _bottom_reserve: Control = null
var r14_art = null


func ensure_built() -> void:
	if _built:
		return
	_built = true
	name = "TechTreeUI"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	var backdrop := Panel.new()
	backdrop.name = "Backdrop"
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(Color(0.055, 0.048, 0.042, 0.94), Color(0, 0, 0, 0), 0, 0.0, 0))
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_margin = MarginContainer.new()
	_margin.name = "Layout"
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = PanelContainer.new()
	_panel.name = "MainPanel"
	InterfaceStyle.apply_glass(_panel, 18, 16.0)
	_margin.add_child(_panel)

	var root := VBoxContainer.new()
	root.name = "Root"
	root.add_theme_constant_override("separation", 6)
	_panel.add_child(root)

	var header := HBoxContainer.new()
	header.name = "Header"
	header.custom_minimum_size = Vector2(0.0, MIN_TARGET)
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)

	var title := Label.new()
	title.name = "LblTitle"
	title.text = "TECH TREE"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InterfaceStyle.style_label(title, "display_m", InterfaceStyle.IVORY)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)

	_lbl_xp = Label.new()
	_lbl_xp.name = "LblTechXp"
	_lbl_xp.text = ""
	_lbl_xp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_xp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_xp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_xp.clip_text = true
	_lbl_xp.add_theme_font_override("font", InterfaceStyle.body_font(500))
	_lbl_xp.add_theme_font_size_override("font_size", 13)
	_lbl_xp.add_theme_color_override("font_color", InterfaceStyle.SKY)
	header.add_child(_lbl_xp)

	var btn_help := Button.new()
	btn_help.name = "BtnTechHelp"
	btn_help.text = "?"
	btn_help.focus_mode = Control.FOCUS_NONE
	btn_help.mouse_filter = Control.MOUSE_FILTER_STOP
	btn_help.custom_minimum_size = Vector2(MIN_TARGET, MIN_TARGET)
	btn_help.add_theme_font_size_override("font_size", 16)
	InterfaceStyle.apply_secondary(btn_help)
	btn_help.pressed.connect(func() -> void: emit_signal("help_requested"))
	MotionScript.attach_button(btn_help)
	header.add_child(btn_help)

	var btn_back := Button.new()
	btn_back.name = "BtnTechBack"
	btn_back.text = "BACK"
	btn_back.focus_mode = Control.FOCUS_NONE
	btn_back.mouse_filter = Control.MOUSE_FILTER_STOP
	btn_back.custom_minimum_size = Vector2(100.0, MIN_TARGET)
	btn_back.add_theme_font_size_override("font_size", 13)
	InterfaceStyle.apply_secondary(btn_back)
	btn_back.pressed.connect(close)
	MotionScript.attach_button(btn_back)
	header.add_child(btn_back)

	_lbl_status = Label.new()
	_lbl_status.name = "LblTechStatus"
	_lbl_status.text = ""
	_lbl_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_status.add_theme_font_override("font", InterfaceStyle.body_font(500))
	_lbl_status.add_theme_font_size_override("font_size", 12)
	_lbl_status.add_theme_color_override("font_color", InterfaceStyle.SAND)
	root.add_child(_lbl_status)

	_scroll = ScrollContainer.new()
	_scroll.name = "TechScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_theme_constant_override("h_scroll_separation", 0)
	_scroll.add_theme_constant_override("v_scroll_separation", 0)
	var body := HBoxContainer.new()
	body.name = "R14BodyRow"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	root.add_child(body)
	body.add_child(_scroll)
	_detail_reserve = Control.new()
	_detail_reserve.name = "R14DetailReserve"
	_detail_reserve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_reserve.custom_minimum_size = Vector2(0, 0)
	body.add_child(_detail_reserve)
	_bottom_reserve = Control.new()
	_bottom_reserve.name = "R14DetailBottomReserve"
	_bottom_reserve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_reserve.custom_minimum_size = Vector2(0, 0)
	root.add_child(_bottom_reserve)

	_tech_vbox = VBoxContainer.new()
	_tech_vbox.name = "TechVBox"
	_tech_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tech_vbox.add_theme_constant_override("separation", 8)
	_scroll.add_child(_tech_vbox)
	if r14_art == null:
		r14_art = Round14UIScript.attach_tech_tree(self)


func _apply_margins() -> void:
	if _margin == null:
		return
	_margin.add_theme_constant_override("margin_left", 12 if _compact else 16)
	_margin.add_theme_constant_override("margin_right", 12 if _compact else 16)
	_margin.add_theme_constant_override("margin_top", 8 if _compact else 12)
	_margin.add_theme_constant_override("margin_bottom", 8 if _compact else 12)


func _apply_layout_refs() -> void:
	_apply_margins()
	var cols := 2 if _compact else 3
	for grid in _grids:
		if grid != null and is_instance_valid(grid):
			(grid as GridContainer).columns = cols
	var node_h := NODE_HEIGHT_COMPACT if _compact else NODE_HEIGHT_DESKTOP
	for raw in _node_buttons.values():
		var b := raw as Button
		if b != null and is_instance_valid(b):
			b.custom_minimum_size = Vector2(b.custom_minimum_size.x, node_h)
	for raw_lbl in _name_labels:
		var l := raw_lbl as Label
		if l != null and is_instance_valid(l):
			l.add_theme_font_size_override("font_size", 12 if _compact else 14)
	var hdr := find_child("Header", true, false) as Control
	if hdr != null:
		hdr.custom_minimum_size = Vector2(0.0, 80.0 if _compact else 88.0)
	for gi in _grids.size():
		var h_i := find_child("TierHeader_%d" % (gi + 1), true, false) as Control
		if h_i != null:
			h_i.custom_minimum_size = Vector2(0.0, 36.0 if _compact else 40.0)


func apply_layout(viewport_size: Vector2 = Vector2.ZERO) -> void:
	var vp := viewport_size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	_compact = vp.x <= 900.0 or vp.y <= 480.0
	if _detail_reserve != null:
		_detail_reserve.custom_minimum_size = Vector2(0.0 if _compact else 288.0, 0.0)
	if _bottom_reserve != null:
		_bottom_reserve.custom_minimum_size = Vector2(0.0, 118.0 if _compact else 0.0)
	if _panel != null:
		var pm := _panel.get_theme_stylebox("panel")
		if pm is StyleBoxFlat:
			(pm as StyleBoxFlat).content_margin_left = 10.0 if _compact else 16.0
			(pm as StyleBoxFlat).content_margin_right = 10.0 if _compact else 16.0
			(pm as StyleBoxFlat).content_margin_top = 8.0 if _compact else 12.0
			(pm as StyleBoxFlat).content_margin_bottom = 8.0 if _compact else 12.0
	_apply_layout_refs()
	if r14_art != null:
		r14_art.apply_tier(int(QualityTier.current_tier))
		r14_art.schedule_sync()


func open() -> void:
	ensure_built()
	visible = true
	_apply_layout_refs()
	rebuild()
	if _scroll != null:
		_scroll.scroll_vertical = 0
	apply_layout(get_viewport_rect().size)


func close() -> void:
	if not visible:
		return
	visible = false
	emit_signal("closed")


func handle_escape() -> bool:
	if not visible:
		return false
	close()
	return true


func _state_color(state: String) -> Color:
	match state:
		ProgressionScript.STATE_UNLOCKED:
			return InterfaceStyle.PHOSPHOR
		ProgressionScript.STATE_CAN_UNLOCK:
			return InterfaceStyle.SOLAR
		ProgressionScript.STATE_NOT_ENOUGH_XP:
			return InterfaceStyle.CAUTION
		ProgressionScript.STATE_FULL_GAME_LOCKED:
			return InterfaceStyle.MUTED
	return InterfaceStyle.SAND


func _node_style(state: String) -> StyleBoxFlat:
	var bg := InterfaceStyle.PANEL
	var border := InterfaceStyle.HAIRLINE
	var bw := 1
	match state:
		ProgressionScript.STATE_UNLOCKED:
			border = Color(InterfaceStyle.PHOSPHOR.r, InterfaceStyle.PHOSPHOR.g, InterfaceStyle.PHOSPHOR.b, 0.55)
		ProgressionScript.STATE_CAN_UNLOCK:
			bg = InterfaceStyle.RAISED
			border = InterfaceStyle.SOLAR
			bw = 2
		ProgressionScript.STATE_NOT_ENOUGH_XP:
			border = Color(InterfaceStyle.CAUTION.r, InterfaceStyle.CAUTION.g, InterfaceStyle.CAUTION.b, 0.45)
		ProgressionScript.STATE_FULL_GAME_LOCKED:
			bg = Color(0.11, 0.10, 0.09, 0.9)
			border = InterfaceStyle.HAIRLINE
	return InterfaceStyle.panel_box(bg, border, 10, 6.0, bw)


func _style_node_button(btn: Button, state: String) -> void:
	var normal := _node_style(state)
	normal.shadow_size = 0
	btn.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.18, 0.16, 0.98)
	hover.border_color = InterfaceStyle.SOLAR
	btn.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.16, 0.14, 0.12, 0.98)
	btn.add_theme_stylebox_override("pressed", pressed)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = InterfaceStyle.SKY
	btn.add_theme_stylebox_override("focus", focus)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.10, 0.09, 0.082, 0.92) if state != ProgressionScript.STATE_UNLOCKED else Color(0.105, 0.12, 0.105, 0.92)
	btn.add_theme_stylebox_override("disabled", disabled)


func _thumb(part_id: String) -> Texture2D:
	if _thumb_cache.has(part_id):
		return _thumb_cache[part_id] as Texture2D
	var path := "res://assets/ui/parts/%s.png" % part_id
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(path)) == OK:
			tex = ImageTexture.create_from_image(img)
	if tex == null:
		var fallback := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		fallback.fill(Color(0, 0, 0, 0))
		for y in 64:
			for x in 64:
				var d := Vector2(float(x) - 32.0, float(y) - 32.0).length()
				if d <= 24.0:
					var px := Color(0.62, 0.56, 0.48, clampf((24.0 - d) / 3.0, 0.0, 1.0))
					fallback.set_pixel(x, y, px)
		tex = ImageTexture.create_from_image(fallback)
	_thumb_cache[part_id] = tex
	return tex


func rebuild() -> void:
	if not _built:
		ensure_built()
	if _tech_vbox == null:
		return
	if r14_art != null:
		r14_art.call_deferred("sync")
	for child in _tech_vbox.get_children():
		_tech_vbox.remove_child(child)
		child.queue_free()
	_grids.clear()
	_node_buttons.clear()
	_name_labels.clear()
	_lbl_xp.text = "XP %d total  ·  %d spent  ·  %d available" % [
		ProgressionScript.xp_total(), ProgressionScript.spent_xp(), ProgressionScript.available_xp(),
	]
	_lbl_status.text = _status_text
	_lbl_status.add_theme_color_override("font_color", _status_color)
	var compact_cols := 2 if _compact else 3
	for tier_raw in ProgressionScript.tree_tiers():
		var tier: Dictionary = tier_raw
		var tier_num := int(tier.get("tier", 0))
		var tier_panel := PanelContainer.new()
		tier_panel.name = "TechTierPanel_%d" % tier_num
		tier_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tier_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 8.0, 1))
		_tech_vbox.add_child(tier_panel)
		var tv := VBoxContainer.new()
		tv.name = "TierVBox_%d" % tier_num
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 4)
		tier_panel.add_child(tv)
		var head := HBoxContainer.new()
		head.name = "TierHeader_%d" % tier_num
		head.add_theme_constant_override("separation", 8)
		tv.add_child(head)
		var title_lbl := Label.new()
		title_lbl.name = "LblTechTier_%d" % tier_num
		title_lbl.text = "Tier %d · %s" % [tier_num, str(tier.get("name", ""))]
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_override("font", InterfaceStyle.display_font(600))
		title_lbl.add_theme_font_size_override("font_size", 15 if _compact else 17)
		title_lbl.add_theme_color_override("font_color", InterfaceStyle.IVORY)
		head.add_child(title_lbl)
		var progress_lbl := Label.new()
		progress_lbl.name = "LblTechTierProgress_%d" % tier_num
		var locked_trial := bool(tier.get("full_game_locked", false))
		progress_lbl.text = "Locked in full game" if locked_trial else str(tier.get("progress_label", ""))
		progress_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		progress_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		progress_lbl.add_theme_font_override("font", InterfaceStyle.mono_font(500))
		progress_lbl.add_theme_font_size_override("font_size", 11 if _compact else 12)
		progress_lbl.add_theme_color_override("font_color", InterfaceStyle.MUTED if locked_trial else (InterfaceStyle.PHOSPHOR if int(tier.get("unlocked_count", 0)) >= int(tier.get("total_count", 0)) else InterfaceStyle.SAND))
		head.add_child(progress_lbl)
		var sub := Label.new()
		sub.name = "LblTechTierSub_%d" % tier_num
		var sub_text := str(tier.get("subtitle", ""))
		if locked_trial:
			sub_text = "Locked in full game. " + sub_text
		sub.text = sub_text
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub.add_theme_font_override("font", InterfaceStyle.body_font(400))
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", InterfaceStyle.SAND if not locked_trial else InterfaceStyle.MUTED)
		tv.add_child(sub)
		var grid := GridContainer.new()
		grid.name = "TierGrid_%d" % tier_num
		grid.columns = compact_cols
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		tv.add_child(grid)
		_grids.append(grid)
		for node_raw in tier.get("nodes", []):
			var status: Dictionary = node_raw
			grid.add_child(_build_node_button(status))
	_apply_layout_refs()


func _build_node_button(status: Dictionary) -> Button:
	var nid := str(status.get("id", ""))
	var state := str(status.get("state", ""))
	var btn := Button.new()
	btn.name = "TechNode_%s" % nid
	btn.text = ""
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.clip_contents = true
	btn.custom_minimum_size = Vector2(MIN_TARGET, NODE_HEIGHT_COMPACT if _compact else NODE_HEIGHT_DESKTOP)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.disabled = state != ProgressionScript.STATE_CAN_UNLOCK
	btn.set_meta("node_id", nid)
	btn.set_meta("state", state)
	btn.set_meta("cost", int(status.get("cost", 0)))
	btn.set_meta("unlocked", bool(status.get("unlocked", false)))
	btn.tooltip_text = "%s · %s" % [str(status.get("name", nid)), str(status.get("state_label", ""))]
	_style_node_button(btn, state)
	MotionScript.attach_button(btn)
	btn.pressed.connect(_on_node_pressed.bind(nid))
	_node_buttons[nid] = btn

	var margin := MarginContainer.new()
	margin.name = "NodePad"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	btn.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var row := HBoxContainer.new()
	row.name = "NodeRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)

	var thumb_pad := PanelContainer.new()
	thumb_pad.name = "NodeThumbPad"
	thumb_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_pad.custom_minimum_size = Vector2(60.0, 60.0)
	thumb_pad.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumb_pad.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(Color(0.11, 0.10, 0.09, 0.96), Color(0.31, 0.27, 0.22, 0.9), 10, 2.0, 1))
	row.add_child(thumb_pad)
	var thumb := TextureRect.new()
	thumb.name = "NodeThumb"
	thumb.texture = _thumb(nid)
	thumb.custom_minimum_size = Vector2(52.0, 52.0)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_pad.add_child(thumb)

	var col := VBoxContainer.new()
	col.name = "NodeText"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)

	var name_lbl := Label.new()
	name_lbl.name = "NodeName"
	name_lbl.text = str(status.get("name", nid))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.max_lines_visible = 2
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_override("font", InterfaceStyle.body_font(600))
	name_lbl.add_theme_font_size_override("font_size", 12 if _compact else 14)
	name_lbl.add_theme_color_override("font_color", InterfaceStyle.IVORY if state != ProgressionScript.STATE_FULL_GAME_LOCKED else InterfaceStyle.SAND)
	col.add_child(name_lbl)
	_name_labels.append(name_lbl)

	var cost_lbl := Label.new()
	cost_lbl.name = "NodeCost"
	cost_lbl.text = "Cost: %s" % str(status.get("cost_label", ""))
	cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cost_lbl.clip_text = true
	cost_lbl.add_theme_font_override("font", InterfaceStyle.mono_font(500))
	cost_lbl.add_theme_font_size_override("font_size", 11)
	cost_lbl.add_theme_color_override("font_color", InterfaceStyle.SAND)
	col.add_child(cost_lbl)

	var state_lbl := Label.new()
	state_lbl.name = "NodeState"
	state_lbl.text = str(status.get("state_label", ""))
	state_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state_lbl.add_theme_font_override("font", InterfaceStyle.body_font(600))
	state_lbl.add_theme_font_size_override("font_size", 11)
	state_lbl.add_theme_color_override("font_color", _state_color(state))
	col.add_child(state_lbl)
	return btn


func _on_node_pressed(node_id: String) -> void:
	var nid := str(node_id).strip_edges()
	if not ProgressionScript.is_node_known(nid):
		_status_text = "Unknown node."
		_status_color = InterfaceStyle.CAUTION
		rebuild()
		return
	var res: Dictionary = ProgressionScript.unlock_node(nid)
	_status_text = str(res.get("calm_text", ""))
	_status_color = InterfaceStyle.PHOSPHOR if bool(res.get("ok", false)) else InterfaceStyle.CAUTION
	if not bool(res.get("ok", false)) and str(res.get("reason", "")) != "":
		_status_text = _calm_reason(res)
	rebuild()


func _calm_reason(res: Dictionary) -> String:
	match str(res.get("reason", "")):
		"already_unlocked":
			return "%s is already unlocked." % XpRulesScript.node_name(str(res.get("node_id", "")))
		"full_game_locked":
			return "Locked in full game."
		"not_enough_xp":
			return "Not enough XP. %s costs %d XP." % [XpRulesScript.node_name(str(res.get("node_id", ""))), XpRulesScript.node_cost(str(res.get("node_id", "")))]
	return str(res.get("calm_text", ""))


func get_node_button(node_id: String) -> Button:
	return _node_buttons.get(str(node_id).strip_edges()) as Button


func press_node(node_id: String) -> void:
	_on_node_pressed(str(node_id))


func get_status_text() -> String:
	return _status_text


func get_xp_text() -> String:
	return _lbl_xp.text if _lbl_xp != null else ""
