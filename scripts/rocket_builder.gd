class_name RocketBuilder
extends Control
## In-game Rocket Builder (hangar).
##
## Full-screen overlay that lets the player pick parts for a two-stage rocket,
## inspect mass / thrust / TWR / delta-v for the selected world, load presets
## and saved designs, save new designs and hand the finished rocket to the
## GameManager. The whole UI is built in code so the scene file stays minimal.

signal closed

const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const ComboTableScript = preload("res://scripts/combo_table.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")

const CATEGORY_TITLES := {
	"booster_engine": "BOOSTER ENGINE",
	"booster_tank": "BOOSTER TANK",
	"ship_engine": "SHIP ENGINE",
	"ship_tank": "SHIP TANK",
	"nose": "NOSE CONE",
	"fins": "FINS & FLAPS",
	"livery": "LIVERY",
}

const PART_FIELD := {
	"booster_engine": "booster_engine_id",
	"booster_tank": "booster_tank_id",
	"ship_engine": "ship_engine_id",
	"ship_tank": "ship_tank_id",
	"nose": "nose_id",
	"fins": "fins_id",
	"livery": "livery_id",
}

const ACCENT_CYAN := Color("8FC7E8")
const ACCENT_GOLD := Color("FFB454")
const TEXT_MAIN := Color("F4EEE4")
const TEXT_DIM := Color("C4B9A8")

var game_manager: Node = null

var _design: RocketDesign = null
var _dirty: bool = false
var _part_groups: Dictionary = {}
var _part_buttons: Dictionary = {}
var _preview: Control = null
var _line_name: LineEdit = null
var _lbl_planet: Label = null
var _lbl_wet: Label = null
var _lbl_dry: Label = null
var _lbl_propellant: Label = null
var _lbl_thrust: Label = null
var _lbl_twr: Label = null
var _lbl_delta_v: Label = null
var _lbl_height: Label = null
var _lbl_warnings: Label = null
var _lbl_preview_info: Label = null
var _lbl_status: Label = null
var _preset_list: VBoxContainer = null
var _lbl_stage1: Label = null
var _lbl_stage2: Label = null
var _lbl_total_dv: Label = null
var _lbl_to_orbit: Label = null
var _lbl_world_cap: Label = null
var _lbl_mission_list: Label = null
var _lbl_tanker: Label = null
var _world_chips: Dictionary = {}
var _selected_world_id: String = ""
var _payload_kg: float = 100000.0

# ---------------------------------------------------------------- preview art

## Lightweight 2D side silhouette of the stack. Scales with the design heights
## and uses the selected livery colours. Safe to instantiate headless.
class RocketPreviewControl extends Control:
	const Catalog = preload("res://scripts/part_catalog.gd")

	var design: RocketDesign = null

	func set_design(next_design: RocketDesign) -> void:
		design = next_design
		queue_redraw()

	func _draw() -> void:
		if design == null or size.x < 24.0 or size.y < 24.0:
			return
		_draw_backdrop()
		var total_h: float = maxf(1.0, design.stack_height_m())
		var scale_y: float = (size.y - 46.0) / total_h
		var scale_x: float = (size.x - 120.0) / 10.0
		var s: float = maxf(0.5, minf(scale_y, scale_x))
		var cx: float = size.x * 0.5
		var base_y: float = size.y - 18.0
		# Slightly thicker than true scale so the silhouette reads well.
		var radius: float = maxf(6.0, 4.5 * s * 1.35)
		var body_w: float = radius * 2.0

		var livery: Dictionary = Catalog.get_part("livery", str(design.livery_id))
		var primary: Color = livery.get("primary_color", Color(0.86, 0.88, 0.9))
		var secondary: Color = livery.get("secondary_color", Color(0.1, 0.1, 0.12))
		var label_col := Color(0.55, 0.8, 0.95, 0.8)

		var booster_tank: Dictionary = Catalog.get_part("booster_tank", str(design.booster_tank_id))
		var booster_engine: Dictionary = Catalog.get_part("booster_engine", str(design.booster_engine_id))
		var ship_tank: Dictionary = Catalog.get_part("ship_tank", str(design.ship_tank_id))
		var ship_engine: Dictionary = Catalog.get_part("ship_engine", str(design.ship_engine_id))
		var nose: Dictionary = Catalog.get_part("nose", str(design.nose_id))
		var fins: Dictionary = Catalog.get_part("fins", str(design.fins_id))
		var bt_h: float = float(booster_tank.get("length_m", 66.0)) * s
		var be_h: float = maxf(4.0, float(booster_engine.get("length_m", 2.0)) * s)
		var st_h: float = float(ship_tank.get("length_m", 30.0)) * s
		var se_h: float = maxf(4.0, float(ship_engine.get("length_m", 2.0)) * s)
		var nose_h: float = float(nose.get("length_m", 18.0)) * s
		var fins_h: float = float(fins.get("length_m", 4.0)) * s

		# Booster engine section and tank.
		draw_rect(Rect2(cx - radius * 0.85, base_y - be_h, body_w * 0.85, be_h), secondary.darkened(0.35), true)
		draw_rect(Rect2(cx - radius, base_y - be_h - bt_h, body_w, bt_h), primary, true)
		draw_rect(Rect2(cx + radius * 0.45, base_y - be_h - bt_h, radius * 0.55, bt_h), secondary, true)
		# Booster grid fins near the top.
		var fin_col: Color = fins.get("color", Color(0.18, 0.2, 0.22))
		var fin_w: float = maxf(6.0, radius * 0.9)
		var fin_hh: float = maxf(8.0, minf(fins_h, bt_h * 0.25))
		var fin_y: float = base_y - be_h - bt_h + fin_hh * 0.25
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - radius, fin_y),
			Vector2(cx - radius - fin_w, fin_y + fin_hh * 0.5),
			Vector2(cx - radius, fin_y + fin_hh),
		]), fin_col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx + radius, fin_y),
			Vector2(cx + radius + fin_w, fin_y + fin_hh * 0.5),
			Vector2(cx + radius, fin_y + fin_hh),
		]), fin_col)
		# Landing legs.
		var leg_col := secondary.lightened(0.25)
		draw_line(Vector2(cx - radius * 0.9, base_y - be_h * 0.2), Vector2(cx - radius * 1.7, base_y), leg_col, 2.0)
		draw_line(Vector2(cx + radius * 0.9, base_y - be_h * 0.2), Vector2(cx + radius * 1.7, base_y), leg_col, 2.0)

		# Ship engine section, tank, flaps and nose cone.
		var ship_base: float = base_y - be_h - bt_h - maxf(2.0, 0.6 * s)
		draw_rect(Rect2(cx - radius * 0.8, ship_base - se_h, body_w * 0.8, se_h), secondary.darkened(0.35), true)
		draw_rect(Rect2(cx - radius, ship_base - se_h - st_h, body_w, st_h), primary, true)
		draw_rect(Rect2(cx + radius * 0.45, ship_base - se_h - st_h, radius * 0.55, st_h), secondary, true)
		var flap_w: float = maxf(5.0, radius * 0.7)
		var flap_h: float = maxf(8.0, st_h * 0.16)
		var aft_y: float = ship_base - se_h - flap_h * 0.4
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - radius, aft_y),
			Vector2(cx - radius - flap_w, aft_y + flap_h),
			Vector2(cx - radius, aft_y + flap_h * 0.82),
		]), secondary)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx + radius, aft_y),
			Vector2(cx + radius + flap_w, aft_y + flap_h),
			Vector2(cx + radius, aft_y + flap_h * 0.82),
		]), secondary)
		var nose_base: float = ship_base - se_h - st_h
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - radius, nose_base),
			Vector2(cx + radius, nose_base),
			Vector2(cx, nose_base - nose_h),
		]), primary)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx + radius * 0.35, nose_base),
			Vector2(cx + radius, nose_base),
			Vector2(cx, nose_base - nose_h),
		]), secondary)
		var fwd_y: float = nose_base + nose_h * 0.08
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - radius, fwd_y),
			Vector2(cx - radius - flap_w * 0.8, fwd_y + flap_h * 0.7),
			Vector2(cx - radius, fwd_y + flap_h * 0.62),
		]), secondary)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx + radius, fwd_y),
			Vector2(cx + radius + flap_w * 0.8, fwd_y + flap_h * 0.7),
			Vector2(cx + radius, fwd_y + flap_h * 0.62),
		]), secondary)

		# Stage labels on the left of the silhouette.
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(8.0, ship_base - se_h - st_h * 0.5), "SHIP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, label_col)
		draw_string(font, Vector2(8.0, base_y - be_h - bt_h * 0.45), "BOOSTER", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, label_col)

	func _draw_backdrop() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.035, 0.06, 0.72), true)
		var ground_y: float = size.y - 14.0
		draw_line(Vector2(12.0, ground_y), Vector2(size.x - 12.0, ground_y), Color(0.25, 0.5, 0.6, 0.45), 1.0)
		# Faint altitude guide lines.
		for i in range(1, 5):
			var y: float = ground_y - (size.y - 40.0) * float(i) / 5.0
			draw_line(Vector2(12.0, y), Vector2(size.x - 12.0, y), Color(0.2, 0.4, 0.5, 0.16), 1.0)

## Round 7 Hangar preview: uses the same VehicleVisuals as flight inside a
## SubViewport. The 3D stack is built from rocket_stack.tscn with the current
## design (livery, nose, fins, engines) so the Hangar matches the launch pad.
class HangarPreview extends Control:
	const StackScene = preload("res://scenes/rocket_stack.tscn")
	const Visuals = preload("res://scripts/vehicle_visuals.gd")
	var design: RocketDesign = null
	var viewport: SubViewport = null
	var container: SubViewportContainer = null
	var rocket: RigidBody3D = null
	var camera: Camera3D = null
	var _built: bool = false

	func _init() -> void:
		set_meta("hangar_3d_preview", true)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_build()

	func _build() -> void:
		if _built:
			return
		_built = true
		container = SubViewportContainer.new()
		container.name = "HangarPreview"
		container.stretch = true
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(container)
		viewport = SubViewport.new()
		viewport.name = "HangarViewport"
		viewport.own_world_3d = true
		viewport.transparent_bg = false
		viewport.size = Vector2i(360, 420)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		container.add_child(viewport)
		var env := WorldEnvironment.new()
		env.name = "HangarEnvironment"
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color("0A0908")
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color("C4B9A8")
		e.ambient_light_energy = 0.35
		env.environment = e
		viewport.add_child(env)
		var key := DirectionalLight3D.new()
		key.name = "HangarKey"
		key.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
		key.light_color = Color("FFE2B8")
		key.light_energy = 1.4
		key.shadow_enabled = false
		viewport.add_child(key)
		var rim := OmniLight3D.new()
		rim.name = "HangarRim"
		rim.position = Vector3(-40.0, 80.0, -60.0)
		rim.light_color = Color("8FC7E8")
		rim.light_energy = 1.2
		rim.omni_range = 240.0
		viewport.add_child(rim)
		camera = Camera3D.new()
		camera.name = "HangarCamera"
		camera.fov = 32.0
		camera.position = Vector3(0.0, 70.0, 210.0)
		viewport.add_child(camera)
		camera.look_at(Vector3(0.0, 62.0, 0.0), Vector3.UP)
		camera.current = true
		_spawn_rocket()

	func _spawn_rocket() -> void:
		if viewport == null or design == null:
			return
		if rocket != null and is_instance_valid(rocket):
			rocket.queue_free()
			rocket = null
		rocket = StackScene.instantiate() as RigidBody3D
		if rocket == null:
			return
		rocket.name = "HangarRocket"
		rocket.freeze = true
		if rocket.has_method("configure_rocket_design"):
			rocket.configure_rocket_design(design)
		viewport.add_child(rocket)
		rocket.freeze = true
		rocket.set_physics_process(false)
		rocket.set_process(false)
		rocket.collision_layer = 0
		rocket.collision_mask = 0
		Visuals.apply_tier(rocket, Visuals.TIER_BALANCED)
		if camera != null:
			var h: float = maxf(1.0, design.stack_height_m())
			camera.position = Vector3(0.0, h * 0.52, h * 1.75 + 40.0)
			camera.look_at(Vector3(0.0, h * 0.48, 0.0), Vector3.UP)

	func set_design(next_design: RocketDesign) -> void:
		design = next_design
		if not _built and is_inside_tree():
			_build()
		elif _built:
			_spawn_rocket()

# ---------------------------------------------------------------- lifecycle

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not is_inside_tree():
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	if _design == null:
		_design = RocketDesignScript.new()
	InterfaceStyle.apply(self)
	_build_ui()
	_refresh_presets()
	refresh_stats()

func setup(gm: Node) -> void:
	game_manager = gm
	if is_node_ready():
		_refresh_presets()
		refresh_stats()

func open_builder() -> void:
	if _design == null:
		_design = RocketDesignScript.new()
	# Seed from the current game rocket only while the player has not edited.
	if not _dirty and is_instance_valid(game_manager) and game_manager.has_method("get_rocket_design"):
		var current = game_manager.get_rocket_design()
		if current != null:
			_design = RocketDesignScript.from_dict(current.to_dict())
	_dirty = false
	if _line_name != null:
		_line_name.text = _design.design_name
	if _lbl_status != null:
		_lbl_status.text = ""
	_refresh_presets()
	refresh_stats()
	visible = true

func close_builder() -> void:
	visible = false
	_release_input_focus()
	closed.emit()

func get_current_design() -> RocketDesign:
	if _design == null:
		_design = RocketDesignScript.new()
	return _design

func select_part(category: String, id: String) -> void:
	if _design == null:
		_design = RocketDesignScript.new()
	if not PART_FIELD.has(category):
		return
	if PartCatalogScript.get_part(category, id).is_empty():
		return
	if not EntitlementsScript.is_part_unlocked(id):
		# Trial lock: keep the current design and show a calm locked state.
		if _lbl_status != null:
			_lbl_status.text = "Locked part: %s. Choose an unlocked part." % id
			_lbl_status.modulate = InterfaceStyle.MUTED
		return
	_design.set(PART_FIELD[category], id)
	_dirty = true
	_sync_part_buttons()
	refresh_stats()

# ---------------------------------------------------------------- UI building

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.039, 0.035, 0.031, 0.94)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.name = "Layout"
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var main_panel := PanelContainer.new()
	main_panel.name = "MainPanel"
	main_panel.add_theme_stylebox_override("panel", InterfaceStyle.glass_box(16, 12.0))
	margin.add_child(main_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.name = "MainVBox"
	main_vbox.add_theme_constant_override("separation", 8)
	main_panel.add_child(main_vbox)
	main_vbox.add_child(_build_header())
	main_vbox.add_child(_build_body())

func _build_header() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 10)

	var title := _make_label("HANGAR", 24, ACCENT_GOLD)
	title.name = "LblTitle"
	title.add_theme_font_override("font", InterfaceStyle.display_font(600))
	header.add_child(title)

	var name_lbl := _make_label("NAME", 11, ACCENT_CYAN)
	header.add_child(name_lbl)

	_line_name = LineEdit.new()
	_line_name.name = "LineEditDesignName"
	_line_name.custom_minimum_size = Vector2(200.0, 40.0)
	_line_name.max_length = 32
	_line_name.placeholder_text = "Custom Rocket"
	_line_name.text = _design.design_name
	_line_name.add_theme_font_size_override("font_size", 14)
	_line_name.add_theme_color_override("font_color", TEXT_MAIN)
	_line_name.add_theme_color_override("font_placeholder_color", InterfaceStyle.MUTED)
	_line_name.add_theme_color_override("caret_color", ACCENT_CYAN)
	_line_name.add_theme_font_override("font", InterfaceStyle.body_font(400))
	_line_name.add_theme_stylebox_override("normal", _line_style(InterfaceStyle.HAIRLINE))
	_line_name.add_theme_stylebox_override("focus", _line_style(ACCENT_CYAN))
	_line_name.text_changed.connect(_on_name_changed)
	_line_name.text_submitted.connect(func(_text: String) -> void:
		_on_name_changed(_line_name.text)
	)
	header.add_child(_line_name)

	_lbl_planet = _make_label("", 12, TEXT_DIM)
	_lbl_planet.name = "LblPlanetContext"
	_lbl_planet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_planet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_planet.clip_text = true
	header.add_child(_lbl_planet)

	var btn_back := _make_button("BtnCloseTop", "BACK", 90.0, 44.0)
	btn_back.pressed.connect(close_builder)
	header.add_child(btn_back)
	return header

func _build_body() -> HBoxContainer:
	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	body.add_child(_build_parts_panel())
	body.add_child(_build_stats_panel())
	body.add_child(_build_preview_panel())
	return body

func _build_parts_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "PartsPanel"
	panel.custom_minimum_size = Vector2(408.0, 0.0)
	panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 10.0, 1))

	var vbox := VBoxContainer.new()
	vbox.name = "PartsVBox"
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	vbox.add_child(_named_label("LblPartsHeader", "PARTS — pick one per category", 13, ACCENT_CYAN))

	var scroll := ScrollContainer.new()
	scroll.name = "PartsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.name = "PartsList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)

	for category in PartCatalogScript.get_categories():
		var cat_label := _make_label(str(CATEGORY_TITLES.get(category, str(category).to_upper())), 11, ACCENT_GOLD)
		cat_label.name = "CategoryHeader_%s" % category
		list.add_child(cat_label)
		var group := ButtonGroup.new()
		group.allow_unpress = false
		_part_groups[category] = group
		for part in PartCatalogScript.get_parts(category):
			list.add_child(_make_part_button(category, part, group))
	return panel

func _make_part_button(category: String, part: Dictionary, group: ButtonGroup) -> Button:
	var pid := str(part.get("id", ""))
	var button := Button.new()
	button.name = "PartButton_%s_%s" % [category, pid]
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.custom_minimum_size = Vector2(0.0, 64.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unlocked: bool = EntitlementsScript.is_part_unlocked(pid)
	button.disabled = not unlocked
	button.set_meta("locked", not unlocked)
	button.set_meta("part_name", str(part.get("name", pid)))
	button.tooltip_text = str(part.get("description", "")) + ("" if unlocked else " · Locked in the trial.")

	var pad := MarginContainer.new()
	pad.name = "TextPad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 4)
	button.add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.name = "TextBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(box)

	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = str(part.get("name", pid)) + ("" if unlocked else "  ·  LOCKED")
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.clip_text = true
	name_label.add_theme_font_override("font", InterfaceStyle.body_font(500))
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.add_theme_color_override("font_color", InterfaceStyle.IVORY)
	box.add_child(name_label)

	var stats_label := Label.new()
	stats_label.name = "Stats"
	stats_label.text = _part_stats_text(category, part)
	stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_label.clip_text = true
	stats_label.add_theme_font_override("font", InterfaceStyle.mono_font(400))
	stats_label.add_theme_font_size_override("font_size", 11)
	stats_label.add_theme_color_override("font_color", InterfaceStyle.SAND)
	box.add_child(stats_label)

	button.pressed.connect(_on_part_button_pressed.bind(category, pid))
	_part_buttons["%s/%s" % [category, pid]] = button
	return button

func _build_stats_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "StatsPanel"
	panel.custom_minimum_size = Vector2(318.0, 0.0)
	panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 10.0, 1))

	var vbox := VBoxContainer.new()
	vbox.name = "StatsVBox"
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	vbox.add_child(_named_label("LblStatsHeader", "ROCKET STATS", 13, ACCENT_CYAN))

	_lbl_wet = _make_stat_label("LblWetMass", 13)
	vbox.add_child(_lbl_wet)
	_lbl_dry = _make_stat_label("LblDryMass", 12)
	vbox.add_child(_lbl_dry)
	_lbl_propellant = _make_stat_label("LblPropellant", 12)
	vbox.add_child(_lbl_propellant)
	_lbl_thrust = _make_stat_label("LblThrust", 12)
	vbox.add_child(_lbl_thrust)
	_lbl_twr = _make_stat_label("LblTWR", 15)
	vbox.add_child(_lbl_twr)
	_lbl_delta_v = _make_stat_label("LblDeltaV", 12)
	vbox.add_child(_lbl_delta_v)
	_lbl_height = _make_stat_label("LblHeight", 12)
	vbox.add_child(_lbl_height)

	_lbl_stage1 = _make_stat_label("LblStage1", 11)
	vbox.add_child(_lbl_stage1)
	_lbl_stage2 = _make_stat_label("LblStage2", 11)
	vbox.add_child(_lbl_stage2)
	_lbl_total_dv = _make_stat_label("LblTotalDV", 11)
	vbox.add_child(_lbl_total_dv)
	_lbl_to_orbit = _make_stat_label("LblToOrbit", 11)
	vbox.add_child(_lbl_to_orbit)

	_lbl_world_cap = _make_stat_label("LblWorldCap", 11)
	_lbl_world_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_lbl_world_cap)
	var chips := GridContainer.new()
	chips.name = "WorldChips"
	chips.columns = 3
	chips.add_theme_constant_override("h_separation", 4)
	chips.add_theme_constant_override("v_separation", 4)
	vbox.add_child(chips)
	for wid in RocketMathScript.WORLD_IDS:
		var chip := _make_button("WorldChip_%s" % wid, str(wid).substr(0, 3).to_upper(), 0.0, 36.0)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", 10)
		chip.pressed.connect(_on_world_chip_pressed.bind(str(wid)))
		chips.add_child(chip)
		_world_chips[str(wid)] = chip

	var mission_scroll := ScrollContainer.new()
	mission_scroll.name = "MissionScroll"
	mission_scroll.custom_minimum_size = Vector2(0.0, 96.0)
	mission_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mission_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(mission_scroll)
	_lbl_mission_list = _make_label("", 10, InterfaceStyle.SAND)
	_lbl_mission_list.name = "LblMissionList"
	_lbl_mission_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_mission_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mission_scroll.add_child(_lbl_mission_list)

	_lbl_tanker = _make_stat_label("LblTankerPanel", 11)
	_lbl_tanker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_lbl_tanker)
	var payload_btn := _make_button("BtnPayloadToggle", "Payload: 100 t", 0.0, 38.0)
	payload_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	payload_btn.pressed.connect(_on_payload_toggle_pressed)
	vbox.add_child(payload_btn)

	_lbl_warnings = Label.new()
	_lbl_warnings.name = "LblWarnings"
	_lbl_warnings.text = ""
	_lbl_warnings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_warnings.custom_minimum_size = Vector2(0.0, 58.0)
	_lbl_warnings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_warnings.add_theme_font_override("font", InterfaceStyle.body_font(400))
	_lbl_warnings.add_theme_font_size_override("font_size", 12)
	_lbl_warnings.add_theme_color_override("font_color", InterfaceStyle.SAND)
	vbox.add_child(_lbl_warnings)

	var preset_header := _named_label("LblPresetsHeader", "PRESETS & SAVED", 13, ACCENT_CYAN)
	vbox.add_child(preset_header)

	var scroll := ScrollContainer.new()
	scroll.name = "PresetsScroll"
	scroll.custom_minimum_size = Vector2(0.0, 150.0)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_preset_list = VBoxContainer.new()
	_preset_list.name = "PresetList"
	_preset_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_preset_list)

	_lbl_status = _make_label("", 12, InterfaceStyle.PHOSPHOR)
	_lbl_status.name = "LblSavedStatus"
	_lbl_status.clip_text = true
	vbox.add_child(_lbl_status)
	return panel

func _build_preview_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "PreviewPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(320.0, 0.0)
	panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 10.0, 1))

	var vbox := VBoxContainer.new()
	vbox.name = "PreviewVBox"
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	vbox.add_child(_named_label("LblPreviewHeader", "HANGAR PREVIEW", 13, ACCENT_CYAN))

	_preview = HangarPreview.new()
	_preview.name = "Preview"
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(240.0, 280.0)
	_preview.clip_contents = true
	vbox.add_child(_preview)

	_lbl_preview_info = _make_label("", 12, InterfaceStyle.SAND)
	_lbl_preview_info.name = "LblPreviewInfo"
	_lbl_preview_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_preview_info.clip_text = true
	vbox.add_child(_lbl_preview_info)

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 8)
	vbox.add_child(actions)

	var btn_save := _make_button("BtnSave", "SAVE DESIGN", 110.0, 48.0)
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.add_theme_font_size_override("font_size", 13)
	btn_save.pressed.connect(_on_save_pressed)
	actions.add_child(btn_save)

	var btn_use := _make_button("BtnUse", "USE ROCKET", 110.0, 48.0)
	btn_use.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_use.add_theme_font_size_override("font_size", 13)
	InterfaceStyle.apply_primary(btn_use)
	btn_use.pressed.connect(_on_use_pressed)
	actions.add_child(btn_use)

	var btn_close := _make_button("BtnClose", "CLOSE", 96.0, 48.0)
	btn_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_close.add_theme_font_size_override("font_size", 13)
	btn_close.pressed.connect(close_builder)
	actions.add_child(btn_close)
	return panel

# ---------------------------------------------------------------- helpers

func _make_label(text: String, font_size: int = 13, color: Color = TEXT_MAIN) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", InterfaceStyle.body_font(500))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _named_label(node_name: String, text: String, font_size: int = 13, color: Color = TEXT_MAIN) -> Label:
	var label := _make_label(text, font_size, color)
	label.name = node_name
	return label

func _make_stat_label(node_name: String, font_size: int = 13) -> Label:
	var label := _make_label("", font_size, InterfaceStyle.IVORY)
	label.name = node_name
	label.add_theme_font_override("font", InterfaceStyle.mono_font(500))
	label.clip_text = false
	return label

func _make_button(node_name: String, text: String, min_width: float = 0.0, min_height: float = 44.0) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(min_width, min_height)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	InterfaceStyle.apply_secondary(button)
	button.add_theme_font_size_override("font_size", 13)
	return button

func _line_style(border: Color) -> StyleBoxFlat:
	return InterfaceStyle.panel_box(InterfaceStyle.PANEL, border, 10, 8.0, 1)

func _part_stats_text(category: String, part: Dictionary) -> String:
	match category:
		"booster_engine", "ship_engine":
			return "Thrust %.1f MN · Isp %.0f s · Dry %.0f t" % [
				float(part.get("thrust_n", 0.0)) / 1.0e6,
				float(part.get("isp_s", 0.0)),
				float(part.get("mass_kg", 0.0)) / 1000.0,
			]
		"booster_tank", "ship_tank":
			return "Fuel %.0f t · Dry %.0f t · %.0f m" % [
				float(part.get("propellant_kg", 0.0)) / 1000.0,
				float(part.get("mass_kg", 0.0)) / 1000.0,
				float(part.get("length_m", 0.0)),
			]
		"nose":
			return "Dry %.1f t · %.0f m" % [
				float(part.get("mass_kg", 0.0)) / 1000.0,
				float(part.get("length_m", 0.0)),
			]
		"fins":
			return "Dry %.1f t · %.0f m span" % [
				float(part.get("mass_kg", 0.0)) / 1000.0,
				float(part.get("length_m", 0.0)),
			]
		"livery":
			var primary: Color = part.get("primary_color", Color(0.86, 0.88, 0.9))
			var secondary: Color = part.get("secondary_color", Color(0.1, 0.1, 0.12))
			return "Paint #%s / #%s" % [primary.to_html(false), secondary.to_html(false)]
	return ""

func _slug(value: String) -> String:
	var out := ""
	var pending_sep := false
	for ch in value.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			if pending_sep and out != "":
				out += "_"
			out += ch
			pending_sep = false
		else:
			pending_sep = true
	return out

func _release_input_focus() -> void:
	if _line_name != null:
		_line_name.release_focus()

# ---------------------------------------------------------------- state sync

func _selected_planet() -> Dictionary:
	if _selected_world_id != "" and PlanetCatalogScript.has_planet(_selected_world_id):
		return PlanetCatalogScript.get_planet(_selected_world_id)
	if is_instance_valid(game_manager) and game_manager.has_method("get_selected_planet"):
		var planet = game_manager.get_selected_planet()
		if planet is Dictionary and not (planet as Dictionary).is_empty():
			return planet
	return PlanetCatalogScript.get_planet("earth")

func _fmt_int(value: float) -> String:
	var n: int = int(round(value))
	var neg: bool = n < 0
	var s: String = str(abs(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out

func _planet_gravity() -> float:
	var planet := _selected_planet()
	return maxf(0.01, float(planet.get("surface_gravity", 9.80665)))

func _sync_part_buttons() -> void:
	if _design == null:
		return
	for category in PART_FIELD.keys():
		var current := str(_design.get(PART_FIELD[category]))
		for pid in PartCatalogScript.get_part_ids(category):
			var btn: Button = _part_buttons.get("%s/%s" % [category, pid])
			if btn != null:
				var unlocked: bool = EntitlementsScript.is_part_unlocked(pid)
				btn.disabled = not unlocked
				btn.set_meta("locked", not unlocked)
				var lbl := btn.get_node_or_null("TextPad/TextBox/Name") as Label
				if lbl != null:
					var base_name := str(btn.get_meta("part_name", pid))
					lbl.text = base_name + ("" if unlocked else "  ·  LOCKED")
				btn.set_pressed_no_signal(current == pid)

func _refresh_presets() -> void:
	if _preset_list == null:
		return
	for child in _preset_list.get_children():
		_preset_list.remove_child(child)
		child.queue_free()

	var entries: Array = []
	var seen: Dictionary = {}
	for preset in RocketDesignScript.presets():
		seen[preset.design_name] = entries.size()
		entries.append({"design": preset, "saved": false})
	for saved in RocketDesignScript.load_saved_designs():
		if seen.has(saved.design_name):
			entries[int(seen[saved.design_name])] = {"design": saved, "saved": true}
		else:
			seen[saved.design_name] = entries.size()
			entries.append({"design": saved, "saved": true})

	var gravity := _planet_gravity()
	for entry in entries:
		var d: RocketDesign = entry["design"]
		var button := _make_button("PresetItem", "", 0.0, 40.0)
		button.name = ("SavedButton_" if entry["saved"] else "PresetButton_") + _slug(d.design_name)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var preset_locked: bool = not EntitlementsScript.is_design_unlocked(d)
		button.text = "%s%s  ·  TWR %.2f%s" % [("SAVED  " if entry["saved"] else ""), d.design_name, d.twr(gravity), ("  ·  LOCKED" if preset_locked else "")]
		button.set_meta("locked", preset_locked)
		button.tooltip_text = "%s · %.0f t wet · %.0f m/s delta-v%s" % [
			d.design_name,
			d.stack_wet_mass_kg() / 1000.0,
			d.stack_delta_v(),
			(" · Locked parts in the trial." if preset_locked else ""),
		]
		button.pressed.connect(_on_preset_pressed.bind(d))
		_preset_list.add_child(button)

## Updates every label, warning row, preset button and the silhouette preview.
## All numbers come from RocketMath + the ComboTable v2 row (combo-spec 4.3).
func refresh_stats() -> void:
	if _design == null:
		_design = RocketDesignScript.new()
	ComboTableScript.ensure_loaded()
	var planet := _selected_planet()
	var world_id: String = str(planet.get("id", "earth"))
	var wi: int = RocketMathScript.world_index(world_id)
	if wi < 0:
		wi = 2
	var gravity: float = RocketMathScript.world_g(wi)
	var planet_name: String = str(planet.get("name", "Earth"))
	var recommended: float = RocketMathScript.world_rec_twr(wi)

	if _lbl_planet != null:
		_lbl_planet.text = "World: %s · gravity %.2f m/s² · recommended TWR %.2f" % [planet_name, gravity, recommended]

	var ids: Array = RocketMathScript.combo_ids_from_design(_design)
	var c: Dictionary = RocketMathScript.combo_from_ids(ids)
	var valid: bool = bool(c.get("valid", false))
	var payload: float = _payload_kg
	var payload_label: String = "100 t" if payload > 0.0 else "0 kg"
	var wet: float = float(c.get("m_db", 0.0)) + float(c.get("m_pb", 0.0)) + float(c.get("m_ds", 0.0)) + float(c.get("m_ps", 0.0))
	var dry: float = float(c.get("m_db", 0.0)) + float(c.get("m_ds", 0.0))
	var prop: float = float(c.get("m_pb", 0.0)) + float(c.get("m_ps", 0.0))
	var thrust: float = float(c.get("Tb", 0.0))
	var twr: float = RocketMathScript.twr_launch(c, wi, 0.0) if valid else 0.0
	var dv1: float = RocketMathScript.dv1_ideal(c) if valid else 0.0
	var dv2_100: float = RocketMathScript.dv2_ideal(c, 100000.0) if valid else 0.0
	var dv2_0: float = RocketMathScript.dv2_ideal(c, 0.0) if valid else 0.0
	var total_h := _design.stack_height_m()
	var booster_h := _design.booster_height_m()
	var ship_h := _design.ship_height_m()

	if _lbl_wet != null:
		_lbl_wet.text = "Wet mass: %.0f kg (%.0f t)" % [wet, wet / 1000.0]
	if _lbl_dry != null:
		_lbl_dry.text = "Dry mass: %.0f kg (%.0f t)" % [dry, dry / 1000.0]
	if _lbl_propellant != null:
		_lbl_propellant.text = "Propellant: %.0f kg (%.0f t)" % [prop, prop / 1000.0]
	if _lbl_thrust != null:
		_lbl_thrust.text = "Launch thrust: %.2f MN" % [thrust / 1.0e6]
	if _lbl_twr != null:
		_lbl_twr.text = "TWR at %s: %.2f" % [planet_name, twr]
		if twr < 1.0:
			_lbl_twr.modulate = Color(1.0, 0.4, 0.36)
		elif twr < recommended:
			_lbl_twr.modulate = Color(1.0, 0.8, 0.36)
		else:
			_lbl_twr.modulate = Color(0.38, 1.0, 0.52)
	if _lbl_delta_v != null:
		_lbl_delta_v.text = "Total ideal Δv: %s m/s (100 t) / %s m/s (0 kg)" % [_fmt_int(dv1 + dv2_100), _fmt_int(dv1 + dv2_0)]
	if _lbl_height != null:
		_lbl_height.text = "Height: %.0f m (booster %.0f m + ship %.0f m)" % [total_h, booster_h, ship_h]
	if _lbl_preview_info != null:
		var shown_name := _design.design_name if _design.design_name != "" else "Custom Rocket"
		_lbl_preview_info.text = "%s · %.0f m tall · booster %.0f m / ship %.0f m" % [shown_name, total_h, booster_h, ship_h]

	var burn1: float = RocketMathScript.burn_time(float(c.get("m_pb", 0.0)), float(c.get("Ib", 0.0)), float(c.get("Tb", 0.0))) if valid else 0.0
	var burn2: float = RocketMathScript.burn_time(float(c.get("m_ps", 0.0)), float(c.get("Is", 0.0)), float(c.get("Ts", 0.0))) if valid else 0.0
	var twr2: float = RocketMathScript.twr_ship_sep(c, wi, payload) if valid else 0.0
	var dv2_pay: float = RocketMathScript.dv2_ideal(c, payload) if valid else 0.0
	if _lbl_stage1 != null:
		_lbl_stage1.text = "Stage 1 (booster): Δv ideal %s m/s · TWR %s %.2f · burn %.0f s" % [_fmt_int(dv1), planet_name, twr, burn1]
	if _lbl_stage2 != null:
		_lbl_stage2.text = "Stage 2 (ship, %s): Δv ideal %s m/s · TWR %s %.2f · burn %.0f s" % [payload_label, _fmt_int(dv2_pay), planet_name, twr2, burn2]
	if _lbl_total_dv != null:
		_lbl_total_dv.text = "Total ideal Δv: %s m/s (100 t) / %s m/s (0 kg)" % [_fmt_int(dv1 + dv2_100), _fmt_int(dv1 + dv2_0)]
	var avail_orbit: float = 0.0
	var req_orbit: float = RocketMathScript.MARGIN * RocketMathScript.dv_orbit(wi)
	if valid:
		avail_orbit = RocketMathScript.orbit_avail(c, wi, 1, 0.0) + RocketMathScript.orbit_avail(c, wi, 2, 0.0)
	if _lbl_to_orbit != null:
		_lbl_to_orbit.text = "To orbit: %s / %s m/s" % [_fmt_int(avail_orbit), _fmt_int(req_orbit)]
		_lbl_to_orbit.modulate = Color(0.42, 0.95, 0.56) if avail_orbit >= req_orbit else Color(1.0, 0.42, 0.36)

	var cap: int = RocketMathScript.world_cap(c, wi) if valid else 0
	var defs: Array = MissionDefsScript.get_defs()
	var mission_lines: Array[String] = []
	var first_deep_name: String = ""
	for mdef in defs:
		var mplanet: String = str(mdef.get("planet_id", "earth"))
		if mplanet != world_id:
			continue
		var code: int = RocketMathScript.evaluate_mission_combo(c, mdef) if valid else 1
		var reason: String = MissionDefsScript.reason_text(code, mdef, _design, c)
		mission_lines.append(("✓ " if code == 0 else "✗ ") + str(mdef.get("id", "")) + " — " + reason)
		if code == 0 and str(mdef.get("profile", "")) == "deep_space" and first_deep_name == "":
			first_deep_name = str(mdef.get("id", ""))
	if _lbl_mission_list != null:
		_lbl_mission_list.text = "\n".join(mission_lines)
	if _lbl_world_cap != null:
		_lbl_world_cap.text = MissionDefsScript.world_cap_text(cap, wi, c, first_deep_name)
		_lbl_world_cap.modulate = Color(0.42, 0.95, 0.56) if cap == 5 else (Color(1.0, 0.42, 0.36) if cap <= 1 else Color(1.0, 0.78, 0.42))

	for wid in RocketMathScript.WORLD_IDS:
		var chip: Button = _world_chips.get(wid)
		if chip == null:
			continue
		var cwi: int = RocketMathScript.world_index(wid)
		var ccap: int = RocketMathScript.world_cap(c, cwi) if valid else 0
		var col := Color(1.0, 0.42, 0.36)
		if ccap == 1:
			col = Color(1.0, 0.78, 0.42)
		elif ccap == 2:
			col = Color(0.75, 0.75, 0.8)
		elif ccap == 3:
			col = Color(0.45, 0.72, 1.0)
		elif ccap >= 4:
			col = Color(0.42, 0.95, 0.56)
		chip.add_theme_color_override("font_color", col)
		chip.modulate = Color(1.0, 1.0, 1.0, 1.0) if wid == world_id else Color(0.72, 0.78, 0.84)

	if _lbl_tanker != null:
		if valid and cap == 5:
			var n_raw: int = RocketMathScript.tankers_needed_raw(c)
			var n_cap: int = RocketMathScript.tankers_needed(c)
			var dv_full: float = RocketMathScript.dv2_ideal(c, payload)
			var tanker_txt: String = "Interplanetary: %s · %s tankers · full tanks %s m/s" % [first_deep_name if first_deep_name != "" else "deep space", str(n_cap if n_cap != 255 else n_raw), _fmt_int(dv_full)]
			_lbl_tanker.text = tanker_txt
		elif valid and cap == 4:
			_lbl_tanker.text = "Interplanetary: reaches orbit, cannot leave"
		else:
			_lbl_tanker.text = "Interplanetary: no deep-space capability"
	var payload_btn: Button = find_child("BtnPayloadToggle", true, false) as Button
	if payload_btn != null:
		payload_btn.text = "Payload: %s" % payload_label

	if _lbl_warnings != null:
		var warn_text: String = MissionDefsScript.world_cap_text(cap, wi, c, first_deep_name) if valid else "Unknown part"
		_lbl_warnings.text = warn_text
		_lbl_warnings.modulate = Color(0.42, 0.95, 0.56) if cap == 5 else (Color(1.0, 0.4, 0.36) if cap <= 1 else Color(1.0, 0.72, 0.4))
	var locked_parts: Array = EntitlementsScript.locked_parts_in_design(_design)
	if not locked_parts.is_empty() and _lbl_warnings != null:
		_lbl_warnings.text = "Locked parts: %s. Change them in the parts list." % ", ".join(PackedStringArray(locked_parts))
		_lbl_warnings.modulate = Color(1.0, 0.78, 0.42)

	if _preview != null:
		_preview.set_design(_design)
	_sync_part_buttons()
	if _line_name != null and _line_name.text != _design.design_name:
		_line_name.text = _design.design_name

func _on_world_chip_pressed(world_id: String) -> void:
	_selected_world_id = world_id
	refresh_stats()

func _on_payload_toggle_pressed() -> void:
	_payload_kg = 0.0 if _payload_kg > 0.0 else 100000.0
	refresh_stats()

# ---------------------------------------------------------------- handlers

func _on_name_changed(new_text: String) -> void:
	if _design == null:
		return
	_design.design_name = new_text.strip_edges()
	_dirty = true
	if _lbl_preview_info != null:
		var shown_name := _design.design_name if _design.design_name != "" else "Custom Rocket"
		_lbl_preview_info.text = "%s · %.0f m tall · booster %.0f m / ship %.0f m" % [
			shown_name,
			_design.stack_height_m(),
			_design.booster_height_m(),
			_design.ship_height_m(),
		]

func _on_part_button_pressed(category: String, id: String) -> void:
	select_part(category, id)

func _on_preset_pressed(source_design: RocketDesign) -> void:
	if source_design == null:
		return
	_design = RocketDesignScript.from_dict(source_design.to_dict())
	if _line_name != null:
		_line_name.text = _design.design_name
	_dirty = true
	if _lbl_status != null:
		_lbl_status.text = "Loaded '%s'" % _design.design_name
		if not EntitlementsScript.is_design_unlocked(_design):
			_lbl_status.text += " · locked parts"
	refresh_stats()

func _sync_name_from_field() -> void:
	if _line_name == null or _design == null:
		return
	var clean := _line_name.text.strip_edges()
	if clean.is_empty():
		clean = "Custom Rocket"
	_line_name.text = clean
	_design.design_name = clean

func _on_save_pressed() -> void:
	if _design == null:
		_design = RocketDesignScript.new()
	_sync_name_from_field()
	var ok := RocketDesignScript.save_design(_design)
	if _lbl_status != null:
		_lbl_status.text = ("Saved '%s'" if ok else "Could not save '%s'") % _design.design_name
		_lbl_status.modulate = InterfaceStyle.PHOSPHOR if ok else InterfaceStyle.ALERT
	_refresh_presets()
	refresh_stats()

func _on_use_pressed() -> void:
	if _design == null:
		_design = RocketDesignScript.new()
	_sync_name_from_field()
	RocketDesignScript.save_design(_design)
	if is_instance_valid(game_manager) and game_manager.has_method("set_rocket_design"):
		game_manager.set_rocket_design(RocketDesignScript.from_dict(_design.to_dict()))
	_dirty = false
	if _lbl_status != null:
		_lbl_status.text = "Using '%s'" % _design.design_name
	visible = false
	_release_input_focus()
	closed.emit()
