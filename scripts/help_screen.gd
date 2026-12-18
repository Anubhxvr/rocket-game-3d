extends Control
## Round 11 data-driven Help screen. Renders HelpContent articles only; screens
## reference article ids. Left category column on desktop, tab bar with a
## sliding indicator pill on compact. Search filters title, keywords and body
## and shows "No match" plus the category list when nothing matches.

signal article_opened(id: String)
signal category_changed(category: String)
signal closed

const HelpContent = preload("res://scripts/help_content.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const MotionScript = preload("res://scripts/motion.gd")
const HapticsScript = preload("res://scripts/haptics.gd")
const Round14UIScript = preload("res://scripts/round14_ui.gd")

var current_article_id: String = "quick_pick_rocket"
var current_category: String = "Quick Start"
var search_query: String = ""
var _compact: bool = false
var _built: bool = false
var _updating_search: bool = false
var _visible_ids: Array = []
var _category_buttons: Dictionary = {}
var _category_bar_buttons: Dictionary = {}
var _diagram_kind: String = ""
var _last_entered_steps: int = 0
var _tab_tween: Tween = null
var r14_art = null

var _root: VBoxContainer = null
var _search_edit: LineEdit = null
var _topic_scroll: ScrollContainer = null
var _topic_chips: HBoxContainer = null
var _main_row: HBoxContainer = null
var _category_column: VBoxContainer = null
var _category_wrap: Control = null
var _category_bar: HBoxContainer = null
var _tab_pill: ColorRect = null
var _content_column: VBoxContainer = null
var _lbl_no_match: Label = null
var _lbl_categories: Label = null
var _lbl_search_status: Label = null
var _article_scroll: ScrollContainer = null
var _article_list: VBoxContainer = null
var _reader_scroll: ScrollContainer = null
var _reader: VBoxContainer = null
var _reader_title: Label = null
var _reader_category: Label = null
var _diagram: HelpDiagram = null
var _reader_steps: VBoxContainer = null

class HelpDiagram extends Control:
	var kind: String = "rocket"
	var accent: Color = Color("FFB454")

	func _init() -> void:
		name = "HelpDiagram"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(180, 96)

	func set_diagram(k: String) -> void:
		kind = k
		queue_redraw()

	func _icon_for_kind() -> String:
		match kind:
			"rocket", "preset", "part_card":
				return "rocket"
			"pad", "landing", "units":
				return "target"
			"ignite", "throttle":
				return "flame"
			"orbit":
				return "orbit"
			"controls":
				return "controls"
			"staging", "stages":
				return "stage"
			"map":
				return "map"
			"warp":
				return "warp"
			"ghost", "colors":
				return "check"
			"symbols", "quick_overview":
				return "help"
		return "globe"

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 8.0 or h < 8.0:
			return
		var bg := Color(0.09, 0.082, 0.075, 0.92)
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = Color(0.24, 0.22, 0.2, 0.95)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(12)
		draw_style_box(sb, Rect2(0, 0, w, h))
		# Faint orbital arc behind the glyph.
		draw_arc(Vector2(w * 0.5, h * 0.62), minf(w, h) * 0.42, PI * 1.08, PI * 1.92, 24, Color(0.56, 0.78, 0.91, 0.28), 1.5, true)
		# Real icon family glyph.
		var icon_size := minf(h * 0.5, 54.0)
		var icon_rect := Rect2(Vector2(w * 0.5 - icon_size * 0.5, h * 0.5 - icon_size * 0.5), Vector2(icon_size, icon_size))
		InterfaceStyle.draw_icon(self, _icon_for_kind(), icon_rect, accent if kind == "ghost" else InterfaceStyle.IVORY, 2.2)
		# Callout numbers with thin connector lines (diagrams over words).
		var callouts := [
			[Vector2(w * 0.24, h * 0.30), "1"],
			[Vector2(w * 0.78, h * 0.26), "2"],
			[Vector2(w * 0.74, h * 0.78), "3"],
		]
		var center := Vector2(w * 0.5, h * 0.5)
		for i in callouts.size():
			var pos: Vector2 = callouts[i][0]
			var num: String = callouts[i][1]
			var col := [InterfaceStyle.SOLAR, InterfaceStyle.PHOSPHOR, InterfaceStyle.SKY][i] as Color
			draw_line(pos, center + (pos - center).normalized() * icon_size * 0.4, Color(col.r, col.g, col.b, 0.35), 1.0, true)
			draw_circle(pos, 11.0, Color(0.07, 0.065, 0.06, 0.98))
			draw_arc(pos, 11.0, 0.0, TAU, 20, Color(col.r, col.g, col.b, 0.9), 1.5, true)
			var font := InterfaceStyle.mono_font(600)
			var tw := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(font, pos + Vector2(-tw * 0.5, 4.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)

func _init() -> void:
	name = "HelpScreen"
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(380, 190)

func _ready() -> void:
	_ensure_built()
	if not resized.is_connected(_layout_help):
		resized.connect(_layout_help)
	_layout_help()
	open_article(current_article_id, false)

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_root = VBoxContainer.new()
	_root.name = "HelpRoot"
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_theme_constant_override("separation", 6)
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_search_edit = LineEdit.new()
	_search_edit.name = "HelpSearch"
	_search_edit.placeholder_text = "Search Help"
	_search_edit.clear_button_enabled = true
	_search_edit.focus_mode = Control.FOCUS_ALL
	_search_edit.custom_minimum_size = Vector2(120, 44)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.add_theme_font_override("font", InterfaceStyle.body_font(400))
	_search_edit.add_theme_font_size_override("font_size", 14)
	_search_edit.add_theme_color_override("font_color", InterfaceStyle.IVORY)
	_search_edit.add_theme_color_override("font_placeholder_color", InterfaceStyle.MUTED)
	var search_normal := InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 10, 10.0, 1)
	search_normal.content_margin_left = 32.0
	var search_focus := InterfaceStyle.panel_box(Color(0.08, 0.075, 0.07, 0.98), InterfaceStyle.SOLAR, 10, 10.0, 2)
	search_focus.content_margin_left = 32.0
	_search_edit.add_theme_stylebox_override("normal", search_normal)
	_search_edit.add_theme_stylebox_override("focus", search_focus)
	_search_edit.text_changed.connect(_on_search_changed)
	_root.add_child(_search_edit)

	_topic_scroll = ScrollContainer.new()
	_topic_scroll.name = "TopicChipsScroll"
	_topic_scroll.custom_minimum_size = Vector2(0, 46)
	_topic_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_topic_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_topic_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(_topic_scroll)
	_topic_chips = HBoxContainer.new()
	_topic_chips.name = "TopicChips"
	_topic_chips.add_theme_constant_override("separation", 6)
	_topic_scroll.add_child(_topic_chips)

	_category_wrap = Control.new()
	_category_wrap.name = "CategoryBarWrap"
	_category_wrap.custom_minimum_size = Vector2(0, 44)
	_category_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.add_child(_category_wrap)
	_tab_pill = ColorRect.new()
	_tab_pill.name = "TabPill"
	_tab_pill.color = Color(InterfaceStyle.SOLAR.r, InterfaceStyle.SOLAR.g, InterfaceStyle.SOLAR.b, 0.9)
	_tab_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_category_wrap.add_child(_tab_pill)
	_category_bar = HBoxContainer.new()
	_category_bar.name = "CategoryBar"
	_category_bar.add_theme_constant_override("separation", 4)
	_category_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_category_wrap.add_child(_category_bar)

	_main_row = HBoxContainer.new()
	_main_row.name = "HelpMainRow"
	_main_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_row.add_theme_constant_override("separation", 8)
	_root.add_child(_main_row)

	_category_column = VBoxContainer.new()
	_category_column.name = "CategoryColumn"
	_category_column.custom_minimum_size = Vector2(132, 0)
	_category_column.add_theme_constant_override("separation", 4)
	_main_row.add_child(_category_column)
	var cats_lbl := Label.new()
	cats_lbl.name = "LblCategoriesHeader"
	cats_lbl.text = "CATEGORIES"
	cats_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InterfaceStyle.style_label(cats_lbl, "label_sm", InterfaceStyle.SKY)
	_category_column.add_child(cats_lbl)
	for cat in HelpContent.CATEGORIES:
		var b := _make_category_button(cat, false)
		_category_column.add_child(b)
		_category_buttons[cat] = b
		_category_bar.add_child(_make_category_button(cat, true))

	_content_column = VBoxContainer.new()
	_content_column.name = "HelpContentColumn"
	_content_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_column.add_theme_constant_override("separation", 4)
	_main_row.add_child(_content_column)

	_lbl_search_status = Label.new()
	_lbl_search_status.name = "LblHelpSearchStatus"
	_lbl_search_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InterfaceStyle.style_label(_lbl_search_status, "label_sm", InterfaceStyle.MUTED)
	_lbl_search_status.visible = false
	_content_column.add_child(_lbl_search_status)

	_lbl_no_match = Label.new()
	_lbl_no_match.name = "LblNoMatch"
	_lbl_no_match.text = "No match"
	_lbl_no_match.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_no_match.add_theme_font_override("font", InterfaceStyle.display_font(600))
	_lbl_no_match.add_theme_font_size_override("font_size", 17)
	_lbl_no_match.add_theme_color_override("font_color", InterfaceStyle.SAND)
	_lbl_no_match.visible = false
	_content_column.add_child(_lbl_no_match)

	_lbl_categories = Label.new()
	_lbl_categories.name = "LblHelpCategories"
	_lbl_categories.text = HelpContent.category_list_text()
	_lbl_categories.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_categories.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_categories.add_theme_font_override("font", InterfaceStyle.body_font(400))
	_lbl_categories.add_theme_font_size_override("font_size", 12)
	_lbl_categories.add_theme_color_override("font_color", InterfaceStyle.SKY)
	_lbl_categories.visible = false
	_content_column.add_child(_lbl_categories)

	var body_row := HBoxContainer.new()
	body_row.name = "HelpBodyRow"
	body_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_row.add_theme_constant_override("separation", 8)
	_content_column.add_child(body_row)

	_article_scroll = ScrollContainer.new()
	_article_scroll.name = "HelpArticleScroll"
	_article_scroll.custom_minimum_size = Vector2(144, 0)
	_article_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_article_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_row.add_child(_article_scroll)
	_article_list = VBoxContainer.new()
	_article_list.name = "HelpArticleList"
	_article_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_article_list.add_theme_constant_override("separation", 4)
	_article_scroll.add_child(_article_list)

	_reader_scroll = ScrollContainer.new()
	_reader_scroll.name = "HelpReaderScroll"
	_reader_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reader_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_reader_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_row.add_child(_reader_scroll)
	if not _reader_scroll.resized.is_connected(_apply_reader_width):
		_reader_scroll.resized.connect(_apply_reader_width)
	if _article_scroll != null and not _article_scroll.resized.is_connected(_apply_reader_width):
		_article_scroll.resized.connect(_apply_reader_width)
	_reader = VBoxContainer.new()
	_reader.name = "HelpReader"
	_reader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reader.add_theme_constant_override("separation", 4)
	_reader_scroll.add_child(_reader)
	var reader := _reader

	_reader_category = Label.new()
	_reader_category.name = "HelpReaderCategory"
	_reader_category.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InterfaceStyle.style_label(_reader_category, "label_sm", InterfaceStyle.SKY)
	reader.add_child(_reader_category)
	_reader_title = Label.new()
	_reader_title.name = "HelpReaderTitle"
	_reader_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reader_title.add_theme_font_override("font", InterfaceStyle.display_font(600))
	_reader_title.add_theme_font_size_override("font_size", 20)
	_reader_title.add_theme_color_override("font_color", InterfaceStyle.IVORY)
	reader.add_child(_reader_title)
	_diagram = HelpDiagram.new()
	_diagram.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diagram.custom_minimum_size = Vector2(180, 96)
	reader.add_child(_diagram)
	_reader_steps = VBoxContainer.new()
	_reader_steps.name = "HelpReaderSteps"
	_reader_steps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reader_steps.add_theme_constant_override("separation", 6)
	reader.add_child(_reader_steps)

	_refresh_all()
	if r14_art == null:
		r14_art = Round14UIScript.attach_help(self)

func _make_category_button(cat: String, compact_bar: bool) -> Button:
	var b := Button.new()
	b.name = ("HelpCatBar_" if compact_bar else "HelpCategory_") + _slug(cat)
	b.text = cat
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = Vector2(88, 44) if compact_bar else Vector2(120, 44)
	if compact_bar:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", InterfaceStyle.body_font(500))
	b.add_theme_font_size_override("font_size", 12)
	b.clip_text = true
	InterfaceStyle.apply_secondary(b, cat == current_category)
	_hide_button_text(b)
	b.pressed.connect(_on_category_pressed.bind(cat))
	MotionScript.attach_button(b)
	if compact_bar:
		_category_bar_buttons[cat] = b
	return b

func _hide_button_text(b: Button) -> void:
	if b == null:
		return
	for col_key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(col_key, Color(0, 0, 0, 0))

func _slug(value: String) -> String:
	var out := ""
	var pending := false
	for ch in value.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			if pending and out != "":
				out += "_"
			out += ch
			pending = false
		else:
			pending = true
	return out

func _refresh_all() -> void:
	if not _built:
		return
	_refresh_category_styles()
	_refresh_topic_chips()
	_refresh_article_list()
	_layout_help()

func _refresh_category_styles() -> void:
	for cat in _category_buttons.keys():
		var b: Button = _category_buttons[cat]
		if b != null:
			InterfaceStyle.apply_secondary(b, str(cat) == current_category)
			_hide_button_text(b)
	for cat in _category_bar_buttons.keys():
		var bb: Button = _category_bar_buttons[cat]
		if bb != null:
			InterfaceStyle.apply_secondary(bb, str(cat) == current_category)
			_hide_button_text(bb)
	if _tab_pill != null:
		_slide_tab_pill(false)
		if is_inside_tree():
			call_deferred("_slide_tab_pill", true)

func _refresh_topic_chips() -> void:
	if _topic_scroll == null or _topic_chips == null:
		return
	for c in _topic_chips.get_children():
		_topic_chips.remove_child(c)
		c.queue_free()
	var in_quick := current_category == "Quick Start" and search_query == ""
	_topic_scroll.visible = in_quick and not _compact
	if not in_quick:
		return
	for id in HelpContent.QUICK_TOPIC_IDS:
		var art := HelpContent.get_article(str(id))
		if art.is_empty():
			continue
		var b := Button.new()
		b.name = "HelpChip_" + _slug(str(id))
		b.text = str(art.get("title", id))
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.custom_minimum_size = Vector2(88, 44)
		b.add_theme_font_override("font", InterfaceStyle.body_font(500))
		b.add_theme_font_size_override("font_size", 12)
		InterfaceStyle.apply_chip(b, str(id) == current_article_id, InterfaceStyle.SOLAR)
		b.pressed.connect(_on_topic_chip_pressed.bind(str(id)))
		MotionScript.attach_button(b)
		_topic_chips.add_child(b)

func _refresh_article_list() -> void:
	if _article_list == null:
		return
	for c in _article_list.get_children():
		_article_list.remove_child(c)
		c.queue_free()
	var results: Array = []
	if search_query != "":
		results = HelpContent.search(search_query)
	else:
		results = HelpContent.articles_in_category(current_category)
	_visible_ids = []
	for a in results:
		var art := a as Dictionary
		var id := str(art.get("id", ""))
		_visible_ids.append(id)
		var b := Button.new()
		b.name = "HelpArticle_" + _slug(id)
		var prefix := ""
		if search_query != "":
			prefix = "%s · " % str(art.get("category", ""))
		b.text = prefix + str(art.get("title", id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.custom_minimum_size = Vector2(88, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_theme_font_override("font", InterfaceStyle.body_font(500))
		b.add_theme_font_size_override("font_size", 12)
		InterfaceStyle.apply_secondary(b, id == current_article_id and search_query == "")
		b.pressed.connect(_on_article_button_pressed.bind(id))
		MotionScript.attach_button(b)
		_article_list.add_child(b)
	var no_match := search_query != "" and results.is_empty()
	if _lbl_no_match != null:
		_lbl_no_match.visible = no_match
	if _lbl_categories != null:
		_lbl_categories.visible = no_match
	if _lbl_search_status != null:
		_lbl_search_status.visible = search_query != "" and not no_match
		if _lbl_search_status.visible:
			_lbl_search_status.text = "%d match%s" % [results.size(), "" if results.size() == 1 else "es"]
	if _article_scroll != null:
		_article_scroll.visible = not no_match

func _on_search_changed(text: String) -> void:
	if _updating_search:
		return
	search_query = text.strip_edges()
	_refresh_topic_chips()
	_refresh_article_list()
	_layout_help()
	if r14_art != null:
		r14_art.queue_redraw()

func set_search(text: String) -> void:
	_ensure_built()
	_updating_search = true
	if _search_edit != null:
		_search_edit.text = text
	_updating_search = false
	search_query = text.strip_edges()
	_refresh_topic_chips()
	_refresh_article_list()
	_layout_help()

func _on_category_pressed(cat: String) -> void:
	HapticsScript.tap()
	if search_query != "":
		set_search("")
	current_category = cat
	current_article_id = HelpContent.first_article_in_category(cat)
	_refresh_category_styles()
	_refresh_topic_chips()
	_refresh_article_list()
	var art := HelpContent.get_article(current_article_id)
	if not art.is_empty():
		_render_reader(art, true)
	article_opened.emit(current_article_id)
	category_changed.emit(current_category)
	_fade_content()

func _on_topic_chip_pressed(id: String) -> void:
	HapticsScript.tap()
	open_article(id, true)

func _on_article_button_pressed(id: String) -> void:
	HapticsScript.tap()
	open_article(id, true)

func open_article(id: String, animate: bool = true) -> bool:
	_ensure_built()
	var art := HelpContent.get_article(id)
	if art.is_empty():
		return false
	if search_query != "":
		set_search("")
	current_article_id = id
	current_category = str(art.get("category", current_category))
	_refresh_category_styles()
	_refresh_topic_chips()
	_refresh_article_list()
	_render_reader(art, animate)
	call_deferred("_scroll_selected_article")
	if animate:
		_fade_content()
	if r14_art != null and r14_art.has_method("pulse_highlight"):
		r14_art.pulse_highlight()
	article_opened.emit(current_article_id)
	return true

func _fade_content() -> void:
	if _content_column == null:
		return
	var m := MotionScript.ensure(_content_column)
	var prev := _content_column.modulate
	_content_column.modulate.a = 0.35
	m.fade(maxf(prev.a, 0.99), MotionScript.TAB_FADE_MS)

func _render_reader(art: Dictionary, animate: bool) -> void:
	if _reader_title == null:
		return
	_diagram_kind = str(art.get("diagram", ""))
	_reader_category.text = str(art.get("category", "")).to_upper()
	_reader_title.text = str(art.get("title", ""))
	_diagram.set_diagram(_diagram_kind)
	_diagram.custom_minimum_size = Vector2(180, 56 if _compact else 96)
	_diagram.visible = not _compact
	for c in _reader_steps.get_children():
		_reader_steps.remove_child(c)
		c.queue_free()
	_last_entered_steps = 0
	var is_table := current_category == "Controls" or current_category == "Reference"
	var steps: Array = art.get("steps", [])
	for i in steps.size():
		var raw := str(steps[i])
		var card := PanelContainer.new()
		card.name = "HelpStep_%d" % i
		card.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.RAISED, InterfaceStyle.HAIRLINE, 10, 8.0, 1))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 0)
		if is_table:
			var row := HBoxContainer.new()
			row.name = "Row"
			row.add_theme_constant_override("separation", 6)
			card.add_child(row)
			var cells := raw.split("|")
			for ci in 3:
				var lbl := Label.new()
				lbl.name = "Cell%d" % ci
				lbl.text = str(cells[ci]) if ci < cells.size() else ""
				lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lbl.add_theme_font_override("font", InterfaceStyle.mono_font(500) if ci == 1 else InterfaceStyle.body_font(400))
				lbl.add_theme_font_size_override("font_size", 12)
				if ci == 0:
					lbl.add_theme_color_override("font_color", InterfaceStyle.IVORY)
					lbl.size_flags_stretch_ratio = 1.1
				elif ci == 1:
					lbl.add_theme_color_override("font_color", InterfaceStyle.SAND)
					lbl.size_flags_stretch_ratio = 1.0
				else:
					lbl.add_theme_color_override("font_color", InterfaceStyle.SKY)
					lbl.size_flags_stretch_ratio = 1.0
				row.add_child(lbl)
		else:
			var row2 := HBoxContainer.new()
			row2.name = "Row"
			row2.add_theme_constant_override("separation", 8)
			card.add_child(row2)
			var num := Label.new()
			num.name = "Num"
			num.text = "%02d" % (i + 1)
			num.mouse_filter = Control.MOUSE_FILTER_IGNORE
			num.custom_minimum_size = Vector2(22, 0)
			num.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			num.add_theme_font_override("font", InterfaceStyle.mono_font(600))
			num.add_theme_font_size_override("font_size", 12)
			num.add_theme_color_override("font_color", Color(0, 0, 0, 0))
			row2.add_child(num)
			var lbl2 := Label.new()
			lbl2.name = "LblStep"
			lbl2.text = raw
			lbl2.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl2.add_theme_font_override("font", InterfaceStyle.body_font(400))
			lbl2.add_theme_font_size_override("font_size", 13)
			lbl2.add_theme_color_override("font_color", InterfaceStyle.IVORY)
			row2.add_child(lbl2)
		_reader_steps.add_child(card)
		_last_entered_steps += 1
		if animate and not MotionScript.reduced:
			card.modulate.a = 0.0
		if animate:
			call_deferred("_enter_step_card_id", card.get_instance_id() if card != null else 0, i)

func _enter_step_card_id(instance_id: int, index: int) -> void:
	var card = instance_from_id(instance_id)
	if card == null or not is_instance_valid(card) or not (card is Control) or not card.is_inside_tree():
		return
	var m := MotionScript.ensure(card)
	m.enter(MotionScript.CARD_ENTRY_RISE_PX, MotionScript.stagger_delay(index), MotionScript.CARD_ENTRY_MS)

func _scroll_selected_article() -> void:
	if _article_scroll == null or _article_list == null:
		return
	for c in _article_list.get_children():
		var b := c as Button
		if b == null:
			continue
		if str(b.name) == "HelpArticle_" + _slug(current_article_id):
			_article_scroll.ensure_control_visible(b)
			break

func _apply_reader_width() -> void:
	if _reader_scroll == null or _reader == null:
		return
	# Derive from the HelpScreen width, never from the scroll rect (feedback loop).
	var aw := 128.0 if _compact else 150.0
	var total_w := size.x if size.x > 1.0 else 700.0
	# Leave room for the 8 px column gap and the two 8 px scrollbar reserves.
	var rw := maxf(120.0, total_w - aw - 24.0)
	if absf(_reader.custom_minimum_size.x - rw) > 0.5:
		_reader.custom_minimum_size.x = rw
	if _article_list != null and absf(_article_list.custom_minimum_size.x - aw) > 0.5:
		_article_list.custom_minimum_size.x = aw

func _layout_help() -> void:
	if not _built:
		return
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		w = 700.0
		h = 540.0
	_compact = w < 640.0 or h < 400.0
	if _root != null:
		_root.add_theme_constant_override("separation", 4 if _compact else 6)
	if _category_column != null:
		_category_column.visible = not _compact
	if _category_wrap != null:
		_category_wrap.visible = _compact
	if _article_scroll != null:
		_article_scroll.custom_minimum_size = Vector2(128, 0) if _compact else Vector2(150, 0)
	if _diagram != null:
		_diagram.custom_minimum_size = Vector2(180, 56 if _compact else 96)
		_diagram.visible = not _compact
	if _article_scroll != null:
		_article_scroll.visible = not (search_query != "" and _visible_ids.is_empty())
	if _topic_scroll != null:
		_topic_scroll.visible = (current_category == "Quick Start" and search_query == "") and not _compact
	_slide_tab_pill(false)
	call_deferred("_scroll_selected_article")
	call_deferred("_apply_reader_width")
	if r14_art != null:
		r14_art.apply_tier(int(QualityTier.current_tier))
		r14_art.queue_redraw()

func _slide_tab_pill(animate: bool) -> void:
	if _tab_pill == null or _category_wrap == null or _category_bar == null:
		return
	if not _category_wrap.visible:
		return
	var active: Button = _category_bar_buttons.get(current_category) as Button
	if active == null:
		return
	var animate_ok := animate and not bool(UITokens.tier_flags().get("flat_panels", false)) and not UITokens.is_reduced_motion()
	var x := active.position.x
	var y := maxf(0.0, _category_bar.size.y - 4.0)
	var target_w := active.size.x
	if target_w <= 0.0:
		target_w = maxf(44.0, _category_wrap.size.x / 5.0 - 3.2)
	if _tab_tween != null and _tab_tween.is_valid():
		_tab_tween.kill()
	_tab_tween = null
	if animate and not MotionScript.reduced and _tab_pill.is_inside_tree():
		_tab_pill.position.y = y
		_tab_pill.size.y = 4.0
		_tab_tween = _tab_pill.create_tween()
		_tab_tween.set_parallel(true)
		_tab_tween.tween_property(_tab_pill, "position:x", x, float(MotionScript.TAB_SLIDE_MS) / 1000.0).set_trans(MotionScript.TAB_TRANS).set_ease(MotionScript.TAB_EASE)
		_tab_tween.tween_property(_tab_pill, "size:x", target_w, float(MotionScript.TAB_SLIDE_MS) / 1000.0).set_trans(MotionScript.TAB_TRANS).set_ease(MotionScript.TAB_EASE)
	else:
		_tab_pill.position = Vector2(x, y)
		_tab_pill.size = Vector2(target_w, 4.0)

func get_current_article_id() -> String:
	return current_article_id

func get_current_category() -> String:
	return current_category

func get_visible_article_ids() -> Array:
	return _visible_ids.duplicate()

func get_diagram_kind() -> String:
	return _diagram_kind

func get_last_entered_steps() -> int:
	return _last_entered_steps

func get_search_edit() -> LineEdit:
	return _search_edit

func get_no_match_label() -> Label:
	return _lbl_no_match

func get_categories_label() -> Label:
	return _lbl_categories

func get_topic_chips() -> HBoxContainer:
	return _topic_chips

func get_article_buttons() -> Array:
	if _article_list == null:
		return []
	return _article_list.get_children()
