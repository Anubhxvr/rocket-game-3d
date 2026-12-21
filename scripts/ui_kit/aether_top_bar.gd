class_name AetherTopBar
extends Control
## R1 shared top bar for R2/R3 screens. 48 px at 844, 64 px at 1280.
## Left: Back arrow + label, then screen title (20/28). Right: at most one
## status chip and Help. All targets are at least 44 px.

signal back_pressed
signal help_pressed

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")

var compact: bool = true
var bar_title: String = "Mission Control"
var back_label: String = "Back"
var chip_text: String = ""
var chip_visible: bool = false
var draw_bar: bool = true
var btn_back: Button = null
var lbl_title: Label = null
var panel_chip: PanelContainer = null
var lbl_chip: Label = null
var btn_help: Button = null
var _built: bool = false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0, T.A_TOPBAR_C)
	set_meta("aether_component", "top_bar")

func _ready() -> void:
	build()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	apply_layout()

func _on_resized() -> void:
	apply_layout()

func build() -> void:
	if _built:
		return
	_built = true
	btn_back = Button.new()
	btn_back.name = "TopBarBack"
	btn_back.text = back_label
	btn_back.icon = Kit.icon_texture("back", 48)
	btn_back.add_theme_font_override("font", T.a_body_font(true))
	btn_back.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C)
	Kit.apply_text_button(btn_back, T.A_RADIUS_CHIP)
	btn_back.pressed.connect(func() -> void: back_pressed.emit())
	add_child(btn_back)

	lbl_title = Label.new()
	lbl_title.name = "TopBarTitle"
	lbl_title.text = bar_title
	lbl_title.add_theme_font_override("font", T.a_display_font())
	lbl_title.add_theme_font_size_override("font_size", T.A_TOPBAR_TITLE_C)
	lbl_title.add_theme_color_override("font_color", T.A_TEXT1)
	lbl_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_title.clip_text = true
	lbl_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lbl_title)

	panel_chip = PanelContainer.new()
	panel_chip.name = "TopBarChip"
	panel_chip.add_theme_stylebox_override("panel", Kit.chip_box())
	panel_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_chip.visible = chip_visible and chip_text != ""
	add_child(panel_chip)
	lbl_chip = Label.new()
	lbl_chip.name = "TopBarChipLabel"
	lbl_chip.text = chip_text
	lbl_chip.add_theme_font_override("font", T.a_body_font(true))
	lbl_chip.add_theme_font_size_override("font_size", T.A_TYPE_LABEL_C)
	lbl_chip.add_theme_color_override("font_color", T.A_TEXT2)
	lbl_chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_chip.add_child(lbl_chip)

	btn_help = Button.new()
	btn_help.name = "TopBarHelp"
	btn_help.text = "Help"
	btn_help.icon = Kit.icon_texture("help", 48)
	btn_help.add_theme_font_override("font", T.a_body_font(true))
	btn_help.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C)
	Kit.apply_text_button(btn_help, T.A_RADIUS_CHIP)
	btn_help.pressed.connect(func() -> void: help_pressed.emit())
	add_child(btn_help)

func configure(p_compact: bool, p_title: String = "", p_back: String = "Back", p_chip: String = "") -> void:
	build()
	compact = p_compact
	if p_title != "":
		bar_title = p_title
	back_label = p_back
	chip_text = p_chip
	chip_visible = p_chip != ""
	lbl_title.text = bar_title
	btn_back.text = back_label
	lbl_chip.text = chip_text
	panel_chip.visible = chip_visible
	var title_px: int = T.A_TOPBAR_TITLE_C if compact else T.A_TOPBAR_TITLE_W
	var btn_px: int = T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W
	lbl_title.add_theme_font_size_override("font_size", title_px)
	btn_back.add_theme_font_size_override("font_size", btn_px)
	btn_help.add_theme_font_size_override("font_size", btn_px)
	custom_minimum_size = Vector2(0, T.A_TOPBAR_C if compact else T.A_TOPBAR_W)
	apply_layout()

func set_chip(p_text: String, p_visible: bool = true) -> void:
	build()
	chip_text = p_text
	chip_visible = p_visible and p_text != ""
	lbl_chip.text = chip_text
	panel_chip.visible = chip_visible
	apply_layout()

func apply_layout() -> void:
	if not _built:
		return
	if size.x < 10.0 and get_parent() is Control:
		size.x = (get_parent() as Control).size.x
	var w: float = maxf(size.x, 320.0)
	var h: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	var pad: float = T.A_SPACE_2 if compact else T.A_SPACE_4
	var vp_sz: Vector2 = get_viewport_rect().size
	var safe: Rect2 = SafeArea.for_viewport(Vector2(w, maxf(vp_sz.y, size.y)))
	var btn_w: float = 92.0 if compact else 112.0
	var help_w: float = 84.0 if compact else 96.0
	var by: float = maxf(safe.position.y, (h - T.A_CONTROL_MIN) * 0.5)
	btn_back.position = Vector2(safe.position.x + pad, by)
	btn_back.size = Vector2(btn_w, T.A_CONTROL_MIN)
	btn_help.position = Vector2(safe.end.x - pad - help_w, by)
	btn_help.size = Vector2(help_w, T.A_CONTROL_MIN)
	var chip_w: float = 0.0
	if panel_chip.visible:
		var tw: float = lbl_chip.get_theme_font("font").get_string_size(lbl_chip.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl_chip.get_theme_font_size("font_size")).x if lbl_chip.get_theme_font("font") != null else 96.0
		chip_w = clampf(tw + 24.0, 64.0, 220.0)
		var chip_h: float = 28.0
		panel_chip.position = Vector2(btn_help.position.x - T.A_SPACE_2 - chip_w, by + (T.A_CONTROL_MIN - chip_h) * 0.5)
		panel_chip.size = Vector2(chip_w, chip_h)
	var title_x: float = btn_back.position.x + btn_back.size.x + (T.A_SPACE_2 if compact else T.A_SPACE_3)
	var title_right: float = (panel_chip.position.x - T.A_SPACE_2) if panel_chip.visible else (btn_help.position.x - T.A_SPACE_2)
	lbl_title.position = Vector2(title_x, 0.0)
	lbl_title.size = Vector2(maxf(40.0, title_right - title_x), h)
	queue_redraw()

func _draw() -> void:
	if not draw_bar:
		return
	var w: float = maxf(size.x, 0.0)
	if w <= 0.0:
		return
	var h: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	draw_rect(Rect2(0.0, 0.0, w, h), T.A_INK, true)
	draw_rect(Rect2(0.0, h - 1.0, w, 1.0), T.A_WHITE8, true)

func estimated_draw_calls() -> int:
	return 2
