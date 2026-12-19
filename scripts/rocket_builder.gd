class_name RocketBuilder
extends Control
## Round 9 touch-first stack rocket builder (9A editor core).
##
## Full-screen landscape editor with three zones:
##   left  - part palette (slot categories)
##   center - live rocket stack (slot buttons, true-scale diagram, 3D hangar)
##   right - flight numbers, world strip, missions, presets and actions
## On 844x390 compact screens the palette becomes a bottom sheet.
## All numbers come from RocketMath/ComboTable; ids, saves and the trial gate
## come from R8 ContentDB/SaveStore/Entitlements. The whole UI is built in code.

signal closed
signal tech_tree_requested

const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const Round14UIScript = preload("res://scripts/round14_ui.gd")
const AetherBuilderScript = preload("res://scripts/ui_kit/aether_builder.gd")
const AetherPreflightScript = preload("res://scripts/ui_kit/aether_preflight.gd")
const ComboTableScript = preload("res://scripts/combo_table.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const ContentDBScript = preload("res://scripts/content_db.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const InterfaceStyle = preload("res://scripts/interface_style.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")
const MotionScript = preload("res://scripts/motion.gd")
const UIBackdropScript = preload("res://scripts/ui_backdrop.gd")
const HelpContentScript = preload("res://scripts/help_content.gd")
const GhostServiceScript = preload("res://scripts/ghost_service.gd")

const SLOT_ORDER := [
	"booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery",
]
const PHYSICAL_SLOT_ORDER := [
	"booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins",
]
const PART_FIELD := {
	"booster_engine": "booster_engine_id",
	"booster_tank": "booster_tank_id",
	"ship_engine": "ship_engine_id",
	"ship_tank": "ship_tank_id",
	"nose": "nose_id",
	"fins": "fins_id",
	"livery": "livery_id",
}
const CATEGORY_TITLES := {
	"booster_engine": "BOOSTER ENGINE",
	"booster_tank": "BOOSTER TANK",
	"ship_engine": "SHIP ENGINE",
	"ship_tank": "SHIP TANK",
	"nose": "NOSE CONE",
	"fins": "FINS & FLAPS",
	"livery": "LIVERY",
}
const SLOT_LABELS := {
	"booster_engine": "Booster Engine",
	"booster_tank": "Booster Tank",
	"ship_engine": "Ship Engine",
	"ship_tank": "Ship Tank",
	"nose": "Nose Cone",
	"fins": "Fins & Flaps",
	"livery": "Livery",
}
const WORLD_CAP_REASONS := {
	0: "Cannot take off",
	1: "Low TWR",
	2: "Ship engine too weak",
	3: "Suborbital only",
	4: "Reaches orbit cannot leave",
	5: "Deep space",
}
const WORLD_CAP_COLORS := {
	0: Color(1.0, 0.42, 0.36),
	1: Color(1.0, 0.78, 0.42),
	2: Color(0.86, 0.62, 0.48),
	3: Color(0.68, 0.70, 0.74),
	4: Color(0.45, 0.72, 1.0),
	5: Color(0.42, 0.95, 0.56),
}
const TARGET_PX := 88.0
const DEFAULT_PAYLOAD_KG := 100000.0

const ACCENT_CYAN := Color("8FC7E8")
const ACCENT_GOLD := Color("FFB454")
const TEXT_MAIN := Color("F4EEE4")
const TEXT_DIM := Color("C4B9A8")

var game_manager: Node = null

var _design: RocketDesign = null
var _dirty: bool = false
var _compact: bool = false
var _layout_ready: bool = false
var _applying_layout: bool = false
var _palette_open: bool = false
var _active_category: String = "booster_engine"
var _selected_world_id: String = ""
var _payload_kg: float = DEFAULT_PAYLOAD_KG
var _active_preset_name: String = ""
var _edited_preset: bool = false
var _skipped_on_load: Array[String] = []
var _last_eval: Dictionary = {}
var _world_caps: Dictionary = {}
var _mission_rows: Array = []
var _entry_designs: Array = []

var _part_groups: Dictionary = {}
var _part_buttons: Dictionary = {}
var _remove_buttons: Dictionary = {}
var _world_chips: Dictionary = {}
var _slot_buttons: Dictionary = {}

var _preview = null
var r21_builder = null
var r14_hangar = null
var r14_preflight = null
var _r14_legacy_preflight = null
var _r14_tier: int = -1
var _btn_preflight: Button = null
var _btn_hangar: Button = null
var _hangar_mode: bool = false
var _stack_diagram = null
var _backdrop = null
var _ghost = null
var _part_info_card: PanelContainer = null
var _card_canvas: Control = null
var _card_thumb_pad: PanelContainer = null
var _card_thumb: TextureRect = null
var _card_name: Label = null
var _card_role: Label = null
var _card_stats: VBoxContainer = null
var _btn_card_place: Button = null
var _btn_card_help: Button = null
var _btn_builder_help: Button = null
var _thumb_cache: Dictionary = {}
var _thumb_fallbacks: Dictionary = {}
var _thumb_fallback_count: int = 0
var _preview_category: String = ""
var _preview_part_id: String = ""
var _ghost_valid: bool = true
var _ghost_slot: String = ""
var _ghost_state: Dictionary = {}
var _part_card_stat_count: int = 0
var _line_name: LineEdit = null
var _lbl_title: Label = null
var _lbl_name_header: Label = null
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
var _lbl_stage1: Label = null
var _lbl_stage2: Label = null
var _lbl_total_dv: Label = null
var _lbl_to_orbit: Label = null
var _lbl_world_cap: Label = null
var _lbl_mission_list: Label = null
var _lbl_tanker: Label = null
var _lbl_palette_header: Label = null
var _lbl_stack_hint: Label = null
var _lbl_inter_dest: Label = null
var _lbl_inter_tankers: Label = null
var _lbl_inter_dv: Label = null
var _lbl_inter_budget: Label = null
var _inter_payload_btn: Button = null
var _opt_destination: OptionButton = null
var _opt_class: OptionButton = null
var _interplanetary_panel: VBoxContainer = null
var _preset_list: VBoxContainer = null
var _stats_scroll: ScrollContainer = null
var _stats_header: Label = null
var _palette_scroll: ScrollContainer = null
var _palette_panel: PanelContainer = null
var _palette_content: VBoxContainer = null
var _palette_collapsed: Button = null
var _stack_panel: PanelContainer = null
var _stack_scroll: ScrollContainer = null
var _stats_panel: PanelContainer = null
var _stats_vbox: VBoxContainer = null
var _stats_order_default: Array = []
var _preview_orig_parent: Node = null
var _preview_orig_index: int = -1
var _preview_orig_min: Vector2 = Vector2(180.0, 220.0)
var _header: HBoxContainer = null
var _main_vbox: VBoxContainer = null
var _desktop_body: HBoxContainer = null
var _compact_body: VBoxContainer = null
var _compact_top: HBoxContainer = null
var _actions: HBoxContainer = null
var _btn_save: Button = null
var _btn_use: Button = null
var _btn_tech_tree: Button = null
var _btn_close: Button = null
var _btn_close_top: Button = null
var _payload_btn: Button = null

# ---------------------------------------------------------------- preview art

## Lightweight true-scale 2D side diagram of the ordered stack. Heights and
## widths use the catalog length_m / radius_m values so a tank change changes
## the drawn rocket height at once, even when the 3D viewport is not rendered.
class StackDiagram extends Control:
	const Catalog = preload("res://scripts/part_catalog.gd")
	var design: RocketDesign = null
	var missing_hint: String = ""

	func set_design(next_design: RocketDesign, hint: String = "") -> void:
		design = next_design
		missing_hint = hint
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.035, 0.06, 0.78), true)
		if size.x < 32.0 or size.y < 32.0:
			return
		var ground_y := size.y - 10.0
		draw_line(Vector2(8.0, ground_y), Vector2(size.x - 8.0, ground_y), Color(0.25, 0.5, 0.6, 0.45), 1.0)
		if design == null:
			return
		var livery: Dictionary = Catalog.get_part("livery", str(design.livery_id))
		if livery.is_empty():
			livery = Catalog.get_part("livery", "stainless")
		var primary: Color = livery.get("primary_color", Color(0.86, 0.88, 0.9))
		var secondary: Color = livery.get("secondary_color", Color(0.1, 0.1, 0.12))
		var drop_order := [
			["booster_engine", "booster_engine_id"],
			["booster_tank", "booster_tank_id"],
			["ship_engine", "ship_engine_id"],
			["ship_tank", "ship_tank_id"],
			["nose", "nose_id"],
		]
		var parts: Array = []
		var total_h := 0.0
		var max_radius := 0.5
		for pair in drop_order:
			var part: Dictionary = Catalog.get_part(str(pair[0]), str(design.get(str(pair[1]))))
			var length_m: float = float(part.get("length_m", 0.0)) if not part.is_empty() else 0.0
			var radius_m: float = float(part.get("radius_m", 4.5)) if not part.is_empty() else 4.5
			parts.append({"cat": str(pair[0]), "part": part, "length": length_m, "radius": radius_m})
			total_h += maxf(0.0, length_m)
			max_radius = maxf(max_radius, radius_m)
		if total_h <= 0.0:
			var font := ThemeDB.fallback_font
			draw_string(font, Vector2(10.0, size.y * 0.5), "Empty stack", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.72, 0.66))
			return
		var scale_y: float = (size.y - 24.0) / total_h
		var scale_x: float = (size.x * 0.42) / maxf(1.0, max_radius)
		var s: float = maxf(0.01, minf(scale_y, scale_x))
		var cx: float = size.x * 0.5
		var y: float = ground_y
		var booster_top := y
		var ship_started := false
		var fins_part: Dictionary = Catalog.get_part("fins", str(design.fins_id))
		var fins_length: float = float(fins_part.get("length_m", 4.0)) if not fins_part.is_empty() else 0.0
		var fins_color: Color = fins_part.get("color", Color(0.18, 0.2, 0.22))
		var label_col := Color(0.55, 0.8, 0.95, 0.85)
		var font := ThemeDB.fallback_font
		for entry in parts:
			var cat: String = entry["cat"]
			var part: Dictionary = entry["part"]
			var length_m: float = float(entry["length"])
			if part.is_empty() or length_m <= 0.0:
				continue
			if cat == "ship_engine" and not ship_started:
				ship_started = true
				booster_top = y
				draw_line(Vector2(cx - 26.0, y), Vector2(cx + 26.0, y), Color(0.55, 0.8, 0.95, 0.45), 1.0)
			var radius_m: float = float(entry["radius"])
			var h: float = maxf(1.0, length_m * s)
			var w: float = maxf(2.0, radius_m * 2.0 * s)
			if cat == "nose":
				var nose_h := maxf(2.0, length_m * s)
				draw_colored_polygon(PackedVector2Array([
					Vector2(cx - w * 0.5, y),
					Vector2(cx + w * 0.5, y),
					Vector2(cx, y - nose_h),
				]), primary)
				draw_colored_polygon(PackedVector2Array([
					Vector2(cx + w * 0.12, y),
					Vector2(cx + w * 0.5, y),
					Vector2(cx, y - nose_h),
				]), secondary)
				y -= nose_h
				continue
			var col := primary
			if cat == "booster_engine" or cat == "ship_engine":
				col = secondary.darkened(0.35)
			draw_rect(Rect2(cx - w * 0.5, y - h, w, h), col, true)
			if cat == "booster_tank" or cat == "ship_tank":
				draw_rect(Rect2(cx + w * 0.25, y - h, w * 0.25, h), secondary, true)
			if cat == "booster_tank":
				var fh: float = maxf(2.0, fins_length * s)
				var fw: float = maxf(3.0, w * 0.65)
				draw_colored_polygon(PackedVector2Array([
					Vector2(cx - w * 0.5, y - fh * 0.9),
					Vector2(cx - w * 0.5 - fw, y - fh * 0.55),
					Vector2(cx - w * 0.5, y - fh * 0.15),
				]), fins_color)
				draw_colored_polygon(PackedVector2Array([
					Vector2(cx + w * 0.5, y - fh * 0.9),
					Vector2(cx + w * 0.5 + fw, y - fh * 0.55),
					Vector2(cx + w * 0.5, y - fh * 0.15),
				]), fins_color)
			y -= h
		if ship_started:
			draw_string(font, Vector2(8.0, booster_top - 4.0), "BOOSTER", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, label_col)
			draw_string(font, Vector2(8.0, y + (booster_top - y) * 0.45), "SHIP", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, label_col)
		if missing_hint != "":
			draw_string(font, Vector2(8.0, size.y - 14.0), missing_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.78, 0.42))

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
	var _pending_rebuild: bool = false
	var _covered: bool = false
	var _turntable: bool = true
	var _desired_height_px: float = 0.0
	var _host_h: float = 342.0
	var _last_fit_size: Vector2 = Vector2.ZERO

	func set_covered(covered: bool) -> void:
		if _covered == covered and viewport != null:
			return
		_covered = covered
		if viewport != null:
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if covered else SubViewport.UPDATE_ALWAYS

	func set_turntable_enabled(enabled: bool) -> void:
		_turntable = enabled

	func set_desired_height_px(px: float, host_h: float) -> void:
		_desired_height_px = maxf(1.0, px)
		_host_h = maxf(1.0, host_h)
		if size.y > 1.0:
			_apply_camera_framing()

	func _process(delta: float) -> void:
		if viewport == null:
			return
		if _covered or not is_visible_in_tree():
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
			return
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if _turntable and rocket != null and is_instance_valid(rocket):
			rocket.rotate_y(delta * 0.32)
		if size != _last_fit_size:
			_last_fit_size = size
			_apply_camera_framing()

	func _apply_camera_framing() -> void:
		if camera == null or design == null:
			return
		var h: float = maxf(1.0, design.stack_height_m())
		var vh: float = maxf(40.0, size.y if size.y > 1.0 else _host_h)
		var desired: float = _desired_height_px if _desired_height_px > 0.0 else vh * 0.72
		var fov_rad: float = deg_to_rad(maxf(10.0, camera.fov))
		var dist: float = h * vh / (2.0 * tan(fov_rad * 0.5) * maxf(20.0, desired))
		dist = clampf(dist, h * 1.15, h * 8.0 + 100.0)
		camera.position = Vector3(0.0, h * 0.52, dist)
		camera.look_at(Vector3(0.0, h * 0.48, 0.0), Vector3.UP)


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
		e.background_color = Color("070B12")
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color("C4D2E4")
		e.ambient_light_energy = 0.58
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
		var fill := OmniLight3D.new()
		fill.name = "HangarFill"
		fill.position = Vector3(55.0, 75.0, 135.0)
		fill.light_color = Color("FFD9B0")
		fill.light_energy = 1.0
		fill.omni_range = 420.0
		viewport.add_child(fill)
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
			if rocket.get_parent() == viewport:
				viewport.remove_child(rocket)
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
		rocket.rotation_degrees = Vector3(0.0, 24.0, 0.0)
		Visuals.apply_tier(rocket, Visuals.TIER_BALANCED)
		var rim_l := viewport.get_node_or_null("HangarRim") as Node3D
		if rim_l != null:
			rim_l.visible = int(QualityTier.current_tier) != QualityTier.Tier.LOW
		_apply_camera_framing()

	func _apply_pending_design() -> void:
		if not _pending_rebuild:
			return
		_pending_rebuild = false
		if design != null:
			_spawn_rocket()

	func set_design(next_design: RocketDesign) -> void:
		design = next_design
		if not _built and is_inside_tree():
			_build()
		elif _built:
			# Coalesce rapid edits in one frame into one 3D rebuild.
			if not _pending_rebuild:
				_pending_rebuild = true
				call_deferred("_apply_pending_design")

# ---------------------------------------------------------------- lifecycle

func _retire_legacy_preflight(old) -> void:
	if old == null or not is_instance_valid(old):
		return
	old.name = "R14LegacyPreflight"
	for nm in ["R14PreflightLaunch", "R14PreflightClose", "R14PreflightEdit", "R14PreflightFix", "R14PreflightContent", "R14PreflightTelemetry", "R14PreflightOrbit", "R14PreflightBadge"]:
		var ch: Node = old.find_child(nm, true, false)
		if ch != null:
			ch.name = "Legacy" + nm
	old.visible = false
	_make_legacy_inert(old)

func _ensure_round14() -> void:
	if r14_hangar == null or not is_instance_valid(r14_hangar):
		var pair = Round14UIScript.attach_hangar_preflight(self)
		r14_hangar = pair["hangar"]
		_r14_legacy_preflight = pair["preflight"]
		_retire_legacy_preflight(_r14_legacy_preflight)
		r14_preflight = AetherPreflightScript.new(self, _r14_legacy_preflight)
		r14_preflight.name = "R14Preflight"
		r14_preflight.z_index = 3
		add_child(r14_preflight)
		r14_preflight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		r14_preflight.visible = false
		r14_preflight.build()
	_r14_tier = int(QualityTier.current_tier)
	if r14_hangar != null and r14_hangar.has_method("refresh_flags"):
		r14_hangar.refresh_flags()
	if r14_preflight != null and r14_preflight.has_method("refresh_flags"):
		r14_preflight.refresh_flags()

func apply_round14_tier(p_tier: int) -> void:
	_ensure_round14()
	_r14_tier = int(p_tier)
	if r14_hangar != null and r14_hangar.has_method("apply_tier"):
		r14_hangar.apply_tier(_r14_tier)
	if r14_preflight != null and r14_preflight.has_method("apply_tier"):
		r14_preflight.apply_tier(_r14_tier)

func _ensure_r21_builder() -> void:
	if r21_builder == null or not is_instance_valid(r21_builder):
		r21_builder = AetherBuilderScript.new(self)
		if not r21_builder.build():
			r21_builder = null
			return
	_hide_legacy_for_r21()
	if r21_builder != null and is_instance_valid(r21_builder):
		r21_builder.visible = not _hangar_mode and not is_preflight_open()
		r21_builder.sync_all()

func _make_legacy_inert(c: Node) -> void:
	if c is Control:
		var ctl := c as Control
		ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ctl.focus_mode = Control.FOCUS_NONE
	for ch in c.get_children():
		_make_legacy_inert(ch)

func _hide_legacy_for_r21() -> void:
	for nm in ["Backdrop", "Background", "Layout"]:
		var c := get_node_or_null(nm) as Control
		if c != null:
			c.visible = false
			_make_legacy_inert(c)
	if _part_info_card != null and is_instance_valid(_part_info_card):
		_part_info_card.visible = false
		_make_legacy_inert(_part_info_card)

func _part_card_visible_for_legacy() -> bool:
	return false if r21_builder != null and is_instance_valid(r21_builder) else true

func _set_legacy_ui_visible(show_state: bool) -> void:
	if r21_builder != null and is_instance_valid(r21_builder):
		r21_builder.visible = show_state
		if not show_state and _part_info_card != null and is_instance_valid(_part_info_card):
			_part_info_card.visible = false
		return
	for c in [_header, _palette_panel, _stats_panel, _stack_panel, _lbl_preview_info, _lbl_stack_hint, _stack_diagram]:
		if c != null and is_instance_valid(c):
			(c as Control).visible = show_state
	if not show_state and _part_info_card != null and is_instance_valid(_part_info_card):
		_part_info_card.visible = false

func open_preflight() -> void:
	_ensure_round14()
	if r14_preflight != null:
		if not _hangar_mode:
			_set_legacy_ui_visible(false)
		if r14_hangar != null and is_instance_valid(r14_hangar):
			r14_hangar.visible = false
		r14_preflight.open()

func close_preflight() -> void:
	if r14_preflight != null:
		r14_preflight.close()
	if _hangar_mode:
		if r14_hangar != null and is_instance_valid(r14_hangar):
			r14_hangar.visible = true
			r14_hangar.layout_done = false
			r14_hangar._laid_size = Vector2.ZERO
			r14_hangar.layout_now()
	else:
		_set_legacy_ui_visible(true)
		_apply_layout()

func is_preflight_open() -> bool:
	return r14_preflight != null and is_instance_valid(r14_preflight) and r14_preflight.visible

func flight_check_rows() -> Array:
	_ensure_round14()
	if r14_preflight != null:
		r14_preflight.sync()
		return r14_preflight.check_rows.duplicate(true)
	return []

func get_round14_hangar():
	_ensure_round14()
	return r14_hangar

func get_round14_preflight():
	_ensure_round14()
	return r14_preflight

func open_hangar() -> void:
	_ensure_round14()
	close_preflight()
	if _hangar_mode:
		return
	_hangar_mode = true
	_set_legacy_ui_visible(false)
	if _preview != null and is_instance_valid(_preview) and r14_hangar != null and is_instance_valid(r14_hangar):
		if _preview.get_parent() != r14_hangar:
			_preview_orig_parent = _preview.get_parent()
			_preview_orig_index = _preview.get_index() if _preview.get_parent() != null else -1
			_preview_orig_min = _preview.custom_minimum_size
			if _preview.get_parent() != null:
				_preview.get_parent().remove_child(_preview)
			r14_hangar.add_child(_preview)
		_preview.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_preview.visible = true
	if r14_hangar != null and is_instance_valid(r14_hangar):
		r14_hangar.visible = true
		r14_hangar.layout_done = false
		r14_hangar._laid_size = Vector2.ZERO
		r14_hangar.schedule_stats()
		r14_hangar.layout_now()

func close_hangar() -> void:
	if not _hangar_mode:
		return
	_hangar_mode = false
	if r14_hangar != null and is_instance_valid(r14_hangar):
		r14_hangar.visible = false
	if _preview != null and is_instance_valid(_preview):
		if _preview.get_parent() == r14_hangar and _preview_orig_parent != null and is_instance_valid(_preview_orig_parent):
			_preview.get_parent().remove_child(_preview)
			_preview_orig_parent.add_child(_preview)
			var idx := clampi(_preview_orig_index, 0, maxi(0, _preview_orig_parent.get_child_count() - 1))
			_preview_orig_parent.move_child(_preview, idx)
		_preview.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_preview.custom_minimum_size = _preview_orig_min
		_preview.visible = true
	if not is_preflight_open():
		_set_legacy_ui_visible(true)
	_apply_layout()
	refresh_stats()

func is_hangar_open() -> bool:
	return _hangar_mode

func get_round14_hangar_screen():
	_ensure_round14()
	return r14_hangar


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not is_inside_tree():
		return
	MotionScript.set_reduced(SettingsStore.reduce_motion())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	if _design == null:
		_design = _make_default_design()
	InterfaceStyle.apply(self)
	_build_ui()
	_selected_world_id = str(_selected_planet().get("id", "earth"))
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_refresh_presets()
	_apply_layout()
	refresh_stats()
	_ensure_round14()
	if r14_hangar != null:
		r14_hangar.schedule_stats()
	_ensure_r21_builder()
	MotionScript.attach_tree(self)

func _process(_delta: float) -> void:
	_update_backdrop_pause()

func _update_backdrop_pause() -> void:
	if _backdrop == null or not is_instance_valid(_backdrop):
		return
	var help_open := false
	var menu = _menu_controller()
	if menu != null and menu.has_node("ControlsPanel"):
		var cp := menu.get_node_or_null("ControlsPanel") as Control
		help_open = cp != null and cp.visible
	var sheet_open := help_open or (_compact and _palette_open)
	_backdrop.set_ui_paused(sheet_open)

func _menu_controller():
	if get_parent() != null and get_parent().has_method("show_help_article"):
		return get_parent()
	if is_instance_valid(game_manager) and "menu_controller" in game_manager:
		return game_manager.menu_controller
	return null

func _on_builder_help_pressed() -> void:
	_show_builder_help("builder")

func _show_builder_help(screen_key: String) -> void:
	var menu = _menu_controller()
	if menu != null and menu.has_method("show_help_article"):
		menu.show_help_article(HelpContentScript.screen_article(screen_key))
	elif menu != null and menu.has_method("show_controls"):
		menu.show_controls(true)

func setup(gm: Node) -> void:
	game_manager = gm
	if is_node_ready():
		_refresh_presets()
		refresh_stats()

func _on_resized() -> void:
	if is_node_ready():
		_apply_layout()

func _make_default_design() -> RocketDesign:
	var d := RocketDesignScript.new()
	# Fresh design starts flyable with owned AND unlocked parts only.
	for category in SLOT_ORDER:
		var pid := d.get_slot_id(category)
		if pid != "" and not ProgressionScript.part_selectable(pid):
			d.set_slot_id(category, _first_free_part(category))
	return d

func _first_free_part(category: String) -> String:
	for part in PartCatalogScript.get_parts(category):
		var pid := str(part.get("id", ""))
		if ProgressionScript.part_selectable(pid):
			return pid
	return str(PartCatalogScript.get_default_id(category))

func _part_lock_tag(pid: String) -> String:
	var reason := ProgressionScript.part_lock_reason(pid)
	if reason == "Locked in full game":
		return "  ·  LOCKED · full game"
	if reason == "Not unlocked yet":
		return "  ·  LOCKED · not unlocked yet"
	if reason != "":
		return "  ·  LOCKED"
	return ""

func _part_lock_short(pid: String) -> String:
	var reason := ProgressionScript.part_lock_reason(pid)
	if reason == "Locked in full game":
		return " · LOCKED · full game"
	if reason == "Not unlocked yet":
		return " · LOCKED · not unlocked yet"
	if reason != "":
		return " · LOCKED"
	return ""

func _state_lock_tag(ls: Dictionary, spacing: String = "  ·  ") -> String:
	if bool(ls.get("selectable", true)):
		return ""
	var full_locked: bool = bool(ls.get("has_full_game_locked", false))
	var not_unlocked: bool = bool(ls.get("has_not_unlocked", false))
	if full_locked and not not_unlocked:
		return spacing + "LOCKED · Locked in full game"
	if not_unlocked and not full_locked:
		return spacing + "LOCKED · not unlocked yet"
	return spacing + "LOCKED · Locked in full game · not unlocked yet"

func open_builder() -> void:
	if _design == null:
		_design = _make_default_design()
	_skipped_on_load.clear()
	# Seed from the current game rocket only while the player has not edited.
	if not _dirty and is_instance_valid(game_manager) and game_manager.has_method("get_rocket_design"):
		var current = game_manager.get_rocket_design()
		if current != null:
			_design = RocketDesignScript.from_dict(current.to_dict())
			_active_preset_name = _design.design_name if _is_preset_name(_design.design_name) else ""
			_edited_preset = false
			_skipped_on_load = _sanitize_loaded_design(_design)
	var selected_planet := str(_selected_planet().get("id", "earth"))
	if _selected_world_id == "" or RocketMathScript.world_index(_selected_world_id) < 0:
		_selected_world_id = selected_planet
	_palette_open = false
	_clear_part_preview()
	_active_category = "booster_engine" if _active_category == "" else _active_category
	if _line_name != null:
		_line_name.text = _design.design_name
	if _lbl_status != null:
		_lbl_status.text = ""
		_lbl_status.modulate = InterfaceStyle.PHOSPHOR
	visible = true
	if _hangar_mode:
		close_hangar()
	close_preflight()
	_apply_layout()
	_refresh_presets()
	refresh_stats()
	if not _skipped_on_load.is_empty() and _lbl_status != null:
		_lbl_status.text = "Loaded with skipped unknown part: %s." % ", ".join(PackedStringArray(_skipped_on_load))
		_lbl_status.modulate = InterfaceStyle.CAUTION
	call_deferred("_after_open_layout")

func _after_open_layout() -> void:
	if visible:
		_apply_layout()
		_layout_part_info_card()

func close_builder() -> void:
	close_preflight()
	if _hangar_mode:
		close_hangar()
	visible = false
	_palette_open = false
	_clear_part_preview()
	_release_input_focus()
	closed.emit()

## Esc path (QA m7): palette first, then builder. Returns true when consumed.
func handle_escape() -> bool:
	if not visible:
		return false
	var menu = _menu_controller()
	if menu != null and menu.has_node("ControlsPanel"):
		var cp := menu.get_node_or_null("ControlsPanel") as Control
		if cp != null and cp.visible:
			return false
	if r14_preflight != null and is_instance_valid(r14_preflight) and r14_preflight.visible:
		close_preflight()
		return true
	if _hangar_mode:
		close_hangar()
		return true
	if _palette_open:
		close_palette()
		return true
	close_builder()
	return true

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code: int = int(key.keycode)
	if code == 0:
		code = int(key.physical_keycode)
	if code == KEY_ESCAPE:
		if handle_escape():
			get_viewport().set_input_as_handled()
		return
	# Typing in the name field never reaches flight shortcuts.
	if _line_name != null and _line_name.has_focus():
		get_viewport().set_input_as_handled()

func get_current_design() -> RocketDesign:
	if _design == null:
		_design = _make_default_design()
	return _design

# ---------------------------------------------------------------- stack API

func get_stack_ids() -> Array:
	var ids: Array = []
	if _design == null:
		return ids
	for category in PHYSICAL_SLOT_ORDER:
		ids.append(_design.get_slot_id(category))
	return ids

func get_all_slot_ids() -> Array:
	var ids: Array = []
	if _design == null:
		return ids
	for category in SLOT_ORDER:
		ids.append(_design.get_slot_id(category))
	return ids

func get_slot_states() -> Array:
	var out: Array = []
	for category in SLOT_ORDER:
		var pid := _design.get_slot_id(category) if _design != null else ""
		var part: Dictionary = PartCatalogScript.get_part(category, pid) if pid != "" else {}
		out.append({
			"category": category,
			"label": str(SLOT_LABELS.get(category, category)),
			"part_id": pid,
			"part_name": str(part.get("name", "")),
			"empty": pid == "",
			"unknown": pid != "" and part.is_empty(),
			"locked": pid != "" and not EntitlementsScript.is_part_unlocked(pid),
		})
	return out

func missing_slots() -> Array[String]:
	if _design == null:
		return []
	return _design.missing_slots()

func unknown_slots() -> Array[String]:
	if _design == null:
		return []
	return _design.unknown_slots()

func is_stack_complete() -> bool:
	return _design != null and _design.is_complete()

func get_missing_summary() -> String:
	var names: Array[String] = []
	for category in missing_slots():
		names.append(str(SLOT_LABELS.get(category, category)))
	for category in unknown_slots():
		names.append("Unknown %s" % str(SLOT_LABELS.get(category, category)).to_lower())
	return ", ".join(PackedStringArray(names))

func _sanitize_loaded_design(d: RocketDesign) -> Array[String]:
	var skipped: Array[String] = []
	if d == null:
		return skipped
	for category in SLOT_ORDER:
		var pid := d.get_slot_id(category)
		if pid != "" and PartCatalogScript.get_part(category, pid).is_empty():
			d.set_slot_id(category, "")
			skipped.append("%s (%s)" % [str(SLOT_LABELS.get(category, category)), pid])
	return skipped

func select_part(category: String, id: String) -> bool:
	return place_part(category, id)

func set_slot_part(category: String, id: String, refresh: bool = true) -> bool:
	return place_part(category, id, refresh)

func place_part(category: String, id: String, refresh: bool = true) -> bool:
	if _design == null:
		_design = _make_default_design()
	if not PART_FIELD.has(category):
		return false
	if PartCatalogScript.get_part(category, id).is_empty():
		return false
	if not ProgressionScript.part_selectable(id):
		# Calm locked state; ownership and progression gates stay separate.
		if _lbl_status != null:
			var lock_reason := ProgressionScript.part_lock_reason(id)
			if lock_reason == "Locked in full game":
				_lbl_status.text = "Locked in full game."
			elif lock_reason == "Not unlocked yet":
				_lbl_status.text = "Locked — not unlocked yet. Unlock this part in the Tech Tree."
			else:
				_lbl_status.text = "Locked — this part cannot be placed."
			_lbl_status.modulate = InterfaceStyle.CAUTION
		return false
	var before := _design.get_slot_id(category)
	if before != id:
		_design.set_slot_id(category, id)
		_dirty = true
		_mark_custom_after_edit()
		if _lbl_status != null and _lbl_status.text.to_lower().contains("locked"):
			_lbl_status.text = ""
	_refresh_color_swatch(category, id)
	if refresh:
		refresh_stats()
	else:
		_sync_category_buttons(category)
	return true

func remove_part(category: String, refresh: bool = true) -> bool:
	if _design == null or not PART_FIELD.has(category):
		return false
	var before := _design.get_slot_id(category)
	if before == "":
		return false
	_design.set_slot_id(category, "")
	_dirty = true
	_mark_custom_after_edit()
	if _lbl_status != null:
		_lbl_status.text = "Slot empty: %s." % str(SLOT_LABELS.get(category, category))
		_lbl_status.modulate = InterfaceStyle.MUTED
	if refresh:
		refresh_stats()
	else:
		_sync_category_buttons(category)
	return true

func clear_stack(refresh: bool = true) -> void:
	if _design == null:
		_design = _make_default_design()
	for category in SLOT_ORDER:
		_design.set_slot_id(category, "")
	_dirty = true
	_active_preset_name = ""
	_edited_preset = true
	if refresh:
		refresh_stats()
	else:
		_sync_part_buttons()
		_sync_slot_buttons()

## Sets the 6 physical stack slots in canonical order (optional 7th livery).
func set_stack_ids(ids: Array, refresh: bool = true) -> bool:
	if _design == null:
		_design = _make_default_design()
	if ids.size() < 6:
		return false
	for i in 6:
		_design.set_slot_id(PHYSICAL_SLOT_ORDER[i], str(ids[i]).strip_edges())
	if ids.size() >= 7:
		_design.set_slot_id("livery", str(ids[6]).strip_edges())
	_mark_custom_after_edit()
	_dirty = true
	if refresh:
		refresh_stats()
	else:
		_sync_part_buttons()
		_sync_slot_buttons()
	return true

func _refresh_color_swatch(category: String, id: String) -> void:
	if category != "livery":
		return

func _first_preset_name() -> String:
	var presets := RocketDesignScript.presets()
	return str(presets[0].design_name) if not presets.is_empty() else ""

func _is_preset_name(design_name: String) -> bool:
	var clean := str(design_name).strip_edges()
	if clean == "":
		return false
	for preset in RocketDesignScript.presets():
		if str(preset.design_name).strip_edges() == clean:
			return true
	return false

func _unique_custom_name(base: String) -> String:
	var clean := str(base).strip_edges()
	if clean == "":
		clean = "Custom Rocket"
	if not _is_preset_name(clean) and not _saved_name_exists(clean):
		return clean
	var root := clean
	if _is_preset_name(clean):
		root = clean + " Custom"
	var candidate := root.substr(0, 32)
	var n := 2
	while _is_preset_name(candidate) or _saved_name_exists(candidate):
		var suffix := " %d" % n
		candidate = root.substr(0, 32 - suffix.length()) + suffix
		n += 1
	return candidate

func _saved_name_exists(design_name: String) -> bool:
	for raw in SaveStoreScript.design_dicts():
		if str(raw.get("design_name", "")).strip_edges() == design_name:
			return true
	return false

func _mark_custom_after_edit() -> void:
	if _design == null:
		return
	var current_name := _design.design_name.strip_edges()
	if _active_preset_name != "" and not _edited_preset and (current_name == _active_preset_name or current_name == ""):
		_edited_preset = true
		var edited_name := _unique_custom_name(_active_preset_name)
		_design.design_name = edited_name
		_active_preset_name = ""
		if _line_name != null:
			_line_name.text = edited_name
		if _lbl_status != null:
			_lbl_status.text = "Edited preset · Custom"
			_lbl_status.modulate = InterfaceStyle.SAND
	elif _is_preset_name(current_name):
		# Programmatic edit while a preset name is still on the design.
		var edited_name2 := _unique_custom_name(current_name)
		_design.design_name = edited_name2
		_active_preset_name = ""
		_edited_preset = true
		if _line_name != null:
			_line_name.text = edited_name2
		if _lbl_status != null:
			_lbl_status.text = "Edited preset · Custom"
			_lbl_status.modulate = InterfaceStyle.SAND

# ---------------------------------------------------------------- palette

func open_slot_palette(category: String) -> bool:
	if not PART_FIELD.has(category):
		return false
	_active_category = category
	_palette_open = true
	_sync_palette_visibility()
	_sync_palette_buttons()
	_scroll_palette_to_active()
	_begin_preview_for_category(category)
	if r21_builder != null and is_instance_valid(r21_builder):
		r21_builder.sync_all()
	call_deferred("_layout_part_info_card")
	return true

func close_palette() -> void:
	_palette_open = false
	_clear_part_preview()
	_sync_palette_visibility()
	_sync_palette_buttons()
	if r21_builder != null and is_instance_valid(r21_builder):
		r21_builder.sync_all()

func is_palette_open() -> bool:
	return _palette_open

func get_active_slot() -> String:
	return _active_category if _palette_open else ""

func _on_slot_pressed(category: String) -> void:
	open_slot_palette(category)
	var slot_btn: Button = _slot_buttons.get(category)
	if slot_btn != null and is_instance_valid(slot_btn):
		MotionScript.ensure(slot_btn).selection_pop()

func _on_palette_collapsed_pressed() -> void:
	open_slot_palette(_active_category if _active_category != "" else "booster_engine")

func _on_remove_pressed(category: String) -> void:
	remove_part(category, true)

func _on_part_button_pressed(category: String, id: String) -> void:
	var ok := select_part(category, id)
	if not ok:
		return
	_play_part_pop()
	var placed_slot := GhostServiceScript.slot_for_category(category)
	_advance_ghost_after_place(placed_slot)

func _scroll_palette_to_active() -> void:
	if not is_inside_tree():
		return
	call_deferred("_scroll_palette_to_active_now")

func _scroll_palette_to_active_now() -> void:
	if _palette_scroll == null:
		return
	var group: Control = _part_groups.get(_active_category)
	if group != null and is_instance_valid(group) and group.is_visible_in_tree():
		_palette_scroll.ensure_control_visible(group)

# ---------------------------------------------------------------- UI building

func _build_ui() -> void:
	_backdrop = UIBackdropScript.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_dim_alpha(0.64)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_backdrop.apply_quality(QualityTier.current_tier)

	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.039, 0.035, 0.031, 0.18)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.name = "Layout"
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_main_vbox = VBoxContainer.new()
	_main_vbox.name = "MainVBox"
	_main_vbox.add_theme_constant_override("separation", 4)
	margin.add_child(_main_vbox)

	_header = _build_header()
	_main_vbox.add_child(_header)

	_desktop_body = HBoxContainer.new()
	_desktop_body.name = "DesktopBody"
	_desktop_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_desktop_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desktop_body.add_theme_constant_override("separation", 6)
	_main_vbox.add_child(_desktop_body)

	_compact_body = VBoxContainer.new()
	_compact_body.name = "CompactBody"
	_compact_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_compact_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compact_body.add_theme_constant_override("separation", 4)
	_compact_body.visible = false
	_main_vbox.add_child(_compact_body)
	_compact_top = HBoxContainer.new()
	_compact_top.name = "CompactTopRow"
	_compact_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_compact_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compact_top.add_theme_constant_override("separation", 4)
	_compact_body.add_child(_compact_top)

	_palette_panel = _build_palette_panel()
	_stack_panel = _build_stack_panel()
	_stats_panel = _build_stats_panel()
	_desktop_body.add_child(_palette_panel)
	_desktop_body.add_child(_stack_panel)
	_desktop_body.add_child(_stats_panel)
	_build_part_info_card()

func _build_part_info_card() -> void:
	_part_info_card = PanelContainer.new()
	_part_info_card.name = "PartInfoCard"
	_part_info_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_part_info_card.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(Color(0.085, 0.079, 0.072, 0.97), InterfaceStyle.HAIRLINE, 14, 10.0, 1))
	_part_info_card.visible = false
	_part_info_card.z_index = 20
	add_child(_part_info_card)
	_card_canvas = Control.new()
	_card_canvas.name = "CardCanvas"
	_card_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_part_info_card.add_child(_card_canvas)

	_card_thumb_pad = PanelContainer.new()
	_card_thumb_pad.name = "CardThumbPad"
	_card_thumb_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pad_sb := StyleBoxFlat.new()
	pad_sb.bg_color = Color(0.11, 0.10, 0.09, 0.96)
	pad_sb.border_color = Color(0.31, 0.27, 0.22, 0.9)
	pad_sb.set_border_width_all(1)
	pad_sb.set_corner_radius_all(12)
	_card_thumb_pad.add_theme_stylebox_override("panel", pad_sb)
	_card_canvas.add_child(_card_thumb_pad)
	_card_thumb = TextureRect.new()
	_card_thumb.name = "CardThumb"
	_card_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_thumb_pad.add_child(_card_thumb)

	_card_name = Label.new()
	_card_name.name = "CardName"
	_card_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_name.clip_text = true
	_card_name.add_theme_font_override("font", InterfaceStyle.display_font(600))
	_card_name.add_theme_font_size_override("font_size", 17)
	_card_name.add_theme_color_override("font_color", InterfaceStyle.IVORY)
	_card_canvas.add_child(_card_name)

	_card_role = Label.new()
	_card_role.name = "CardRole"
	_card_role.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_role.clip_text = true
	_card_role.add_theme_font_override("font", InterfaceStyle.body_font(400))
	_card_role.add_theme_font_size_override("font_size", 11)
	_card_role.add_theme_color_override("font_color", InterfaceStyle.SAND)
	_card_canvas.add_child(_card_role)

	_card_stats = VBoxContainer.new()
	_card_stats.name = "CardStats"
	_card_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_stats.add_theme_constant_override("separation", 2)
	_card_canvas.add_child(_card_stats)

	_btn_card_place = _make_button("BtnCardPlace", "PLACE", 96.0, 88.0)
	_btn_card_place.custom_minimum_size = Vector2(96, 88)
	_btn_card_place.add_theme_font_override("font", InterfaceStyle.body_font(600))
	_btn_card_place.add_theme_font_size_override("font_size", 14)
	InterfaceStyle.apply_primary(_btn_card_place)
	_btn_card_place.pressed.connect(_on_card_place_pressed)
	MotionScript.attach_button(_btn_card_place, {"haptic": true})
	_card_canvas.add_child(_btn_card_place)

	_btn_card_help = _make_button("BtnCardHelp", "?", 88.0, 88.0)
	_btn_card_help.custom_minimum_size = Vector2(88, 88)
	_btn_card_help.pressed.connect(func() -> void: _show_builder_help("builder_part_card"))
	_card_canvas.add_child(_btn_card_help)
	_btn_card_place.disabled = true

func _layout_part_info_card() -> void:
	if _part_info_card == null or not is_instance_valid(_part_info_card):
		return
	if not _part_info_card.visible:
		return
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		var vp := get_viewport_rect().size
		w = vp.x if vp.x > 1.0 else 1280.0
		h = vp.y if vp.y > 1.0 else 720.0
	if _compact:
		var cw := minf(520.0, maxf(360.0, w - 16.0))
		var ch := 140.0
		_part_info_card.custom_minimum_size = Vector2(cw, ch)
		_part_info_card.size = Vector2(cw, ch)
		_part_info_card.position = Vector2((w - cw) * 0.5, maxf(4.0, h - ch - 6.0))
		# Phone layout: thumbnail | name/role/stats | Place + ? in one 140 px row.
		_card_thumb_pad.position = Vector2(10, 22)
		_card_thumb_pad.size = Vector2(96, 96)
		_card_thumb.custom_minimum_size = Vector2(92, 92)
		_card_thumb_pad.add_theme_constant_override("margin_left", 2)
		_card_thumb_pad.add_theme_constant_override("margin_right", 2)
		_card_thumb_pad.add_theme_constant_override("margin_top", 2)
		_card_thumb_pad.add_theme_constant_override("margin_bottom", 2)
		var help_x := cw - 10.0 - 88.0
		var place_x := help_x - 8.0 - 96.0
		_btn_card_help.position = Vector2(help_x, 26)
		_btn_card_help.size = Vector2(88, 88)
		_btn_card_place.position = Vector2(place_x, 26)
		_btn_card_place.size = Vector2(96, 88)
		var info_x := 114.0
		var info_w := maxf(60.0, place_x - 8.0 - info_x)
		_card_name.position = Vector2(info_x, 10)
		_card_name.size = Vector2(info_w, 24)
		_card_role.position = Vector2(info_x, 36)
		_card_role.size = Vector2(info_w, 16)
		_card_stats.position = Vector2(info_x, 56)
		_card_stats.size = Vector2(info_w, 68)
		_card_stats.custom_minimum_size = Vector2(info_w, 0)
	else:
		var cw2 := 260.0
		var ch2 := 208.0
		_part_info_card.custom_minimum_size = Vector2(cw2, ch2)
		_part_info_card.size = Vector2(cw2, ch2)
		var pal_x := 12.0
		var pal_w := 288.0
		if _palette_panel != null and is_instance_valid(_palette_panel):
			pal_x = _palette_panel.global_position.x - global_position.x
			pal_w = _palette_panel.size.x
		_part_info_card.position = Vector2(clampf(pal_x + maxf(4.0, (pal_w - cw2) * 0.5), 4.0, maxf(4.0, w - cw2 - 4.0)), maxf(4.0, h - ch2 - 8.0))
		_card_thumb_pad.position = Vector2(10, 10)
		_card_thumb_pad.size = Vector2(96, 96)
		_card_thumb.custom_minimum_size = Vector2(92, 92)
		_card_thumb_pad.add_theme_constant_override("margin_left", 2)
		_card_thumb_pad.add_theme_constant_override("margin_right", 2)
		_card_thumb_pad.add_theme_constant_override("margin_top", 2)
		_card_thumb_pad.add_theme_constant_override("margin_bottom", 2)
		_card_name.position = Vector2(114, 10)
		_card_name.size = Vector2(136, 24)
		_card_role.position = Vector2(114, 36)
		_card_role.size = Vector2(136, 16)
		_card_stats.position = Vector2(114, 56)
		_card_stats.size = Vector2(136, 50)
		_card_stats.custom_minimum_size = Vector2(136, 0)
		_btn_card_place.position = Vector2(10, 110)
		_btn_card_place.size = Vector2(144, 88)
		_btn_card_help.position = Vector2(162, 110)
		_btn_card_help.size = Vector2(88, 88)

func get_part_thumbnail(part_id: String) -> Texture2D:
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
		tex = _capture_fallback_thumbnail(part_id)
	_thumb_cache[part_id] = tex
	return tex

## Runtime fallback: if a thumbnail file is missing, capture one placeholder per
## part_id into a dictionary and reuse it forever. No SubViewport is created or
## kept in the background for cards.
func _capture_fallback_thumbnail(part_id: String) -> Texture2D:
	if _thumb_fallbacks.has(part_id):
		return _thumb_fallbacks[part_id] as Texture2D
	_thumb_fallback_count += 1
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var col := Color(0.62, 0.56, 0.48, 0.95)
	for cat in SLOT_ORDER:
		var part: Dictionary = PartCatalogScript.get_part(cat, part_id)
		if not part.is_empty():
			var c = part.get("primary_color", col)
			if c is Color:
				col = c
			break
	for y in 128:
		for x in 128:
			var d := Vector2(float(x) - 64.0, float(y) - 64.0).length()
			if d <= 46.0:
				var px := col.darkened(0.15 + 0.35 * (d / 46.0))
				px.a = clampf((46.0 - d) / 3.0, 0.0, 1.0)
				img.set_pixel(x, y, px)
	var tex := ImageTexture.create_from_image(img)
	_thumb_fallbacks[part_id] = tex
	return tex

func get_thumbnail_fallback_count() -> int:
	return _thumb_fallback_count

func _begin_preview_for_category(category: String) -> void:
	if _design == null or not PART_FIELD.has(category):
		return
	var pid := _design.get_slot_id(category)
	if pid == "":
		pid = _first_free_part(category)
	if pid == "":
		return
	preview_part(category, pid, GhostServiceScript.slot_for_category(category), _part_card_visible_for_legacy())

func preview_part(category: String, part_id: String, preferred_slot: String = "", show_card: bool = true) -> bool:
	if _design == null:
		_design = _make_default_design()
	if PartCatalogScript.get_part(category, part_id).is_empty():
		return false
	if not PART_FIELD.has(category):
		return false
	_preview_category = category
	_preview_part_id = part_id
	var slot := preferred_slot if preferred_slot != "" else GhostServiceScript.slot_for_category(category)
	_ghost_slot = slot
	_ghost_state = GhostServiceScript.ghost_state(_design, category, part_id, slot)
	_ghost_valid = bool(_ghost_state.get("valid", false))
	_fill_part_card(category, part_id)
	if _ghost != null and is_instance_valid(_ghost):
		var tex := get_part_thumbnail(part_id)
		_ghost.configure(part_id, slot, _ghost_valid, tex, int(_ghost_state.get("stage", 0)))
		_ghost.has_connector_target = true
		var stage_num := int(_ghost_state.get("stage", 0))
		_ghost.connector_target = Vector2(_ghost.size.x * (0.28 if stage_num <= 1 else 0.72), _ghost.size.y * 0.84)
		_ghost.queue_redraw()
	if _btn_card_place != null:
		_btn_card_place.disabled = not _ghost_valid
		_btn_card_place.modulate = Color(1, 1, 1, 0.5) if not _ghost_valid else Color.WHITE
	if _part_info_card != null:
		_part_info_card.visible = show_card
		if show_card:
			_layout_part_info_card()
	return true

func set_preview_target_slot(slot_category: String) -> Dictionary:
	if _preview_part_id == "":
		return {}
	preview_part(_preview_category, _preview_part_id, slot_category, true)
	return _ghost_state.duplicate(true)

func place_previewed_part() -> bool:
	if _preview_category == "" or _preview_part_id == "" or not _ghost_valid:
		return false
	var cat := _preview_category
	var pid := _preview_part_id
	var placed_slot := _ghost_slot if _ghost_slot != "" else GhostServiceScript.slot_for_category(cat)
	var ok := place_part(cat, pid, true)
	if not ok:
		preview_part(cat, pid, placed_slot, true)
		return false
	_play_part_pop()
	_advance_ghost_after_place(placed_slot)
	return true

func _on_card_place_pressed() -> void:
	place_previewed_part()

func _advance_ghost_after_place(placed_slot: String) -> void:
	if _design == null:
		return
	# Prefer the next empty slot in build order. If the stack is full, walk to
	# the next slot so the player can still place several parts in a row.
	var next_slot := GhostServiceScript.next_free_slot_after(_design, placed_slot)
	if next_slot == "":
		next_slot = GhostServiceScript.next_slot_in_order(placed_slot)
	if next_slot == "" or not PART_FIELD.has(next_slot):
		preview_part(_preview_category, _preview_part_id, GhostServiceScript.slot_for_category(_preview_category), _part_card_visible_for_legacy())
		return
	var next_cat := next_slot
	var next_part := _design.get_slot_id(next_cat)
	if next_part == "":
		next_part = _first_free_part(next_cat)
	preview_part(next_cat, next_part, next_slot, _part_card_visible_for_legacy())

func _play_part_pop() -> void:
	# 180 ms selection pop (scale to 1.15 and settle, BACK/OUT).
	if _preview != null and is_instance_valid(_preview):
		MotionScript.ensure(_preview).selection_pop()

func _clear_part_preview() -> void:
	_preview_category = ""
	_preview_part_id = ""
	_ghost_slot = ""
	_ghost_valid = true
	_ghost_state = {}
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.clear_ghost()
	if _part_info_card != null and is_instance_valid(_part_info_card):
		_part_info_card.visible = false
	if _btn_card_place != null:
		_btn_card_place.disabled = true

func _fill_part_card(category: String, part_id: String) -> void:
	var part: Dictionary = PartCatalogScript.get_part(category, part_id)
	if part.is_empty():
		return
	if _card_name != null:
		_card_name.text = str(part.get("name", part_id))
	if _card_thumb != null:
		_card_thumb.texture = get_part_thumbnail(part_id)
	if _card_role != null:
		_card_role.text = _part_role_line(category)
	if _card_stats == null:
		return
	for c in _card_stats.get_children():
		_card_stats.remove_child(c)
		c.queue_free()
	_part_card_stat_count = 0
	var rows: Array = _part_card_stat_rows(category, part)
	for row_data in rows:
		_add_card_stat_row(str(row_data[0]), float(row_data[1]), str(row_data[2]), row_data[3] as Color)
	_part_card_stat_count = rows.size()

func _part_role_line(category: String) -> String:
	match category:
		"booster_engine":
			return "Booster engine · Stage 1"
		"booster_tank":
			return "Booster tank · Stage 1"
		"ship_engine":
			return "Ship engine · Stage 2"
		"ship_tank":
			return "Ship tank · Stage 2"
		"nose":
			return "Nose cone · Stage 2"
		"fins":
			return "Fins & flaps · Stage 1"
		"livery":
			return "Livery · Cosmetic"
	return str(CATEGORY_TITLES.get(category, category)).capitalize()

func _part_card_stat_rows(category: String, part: Dictionary) -> Array:
	var parts: Array = PartCatalogScript.get_parts(category)
	var max_mass := 0.001
	var max_thrust := 0.001
	var max_isp := 0.001
	var max_prop := 0.001
	var max_len := 0.001
	for p in parts:
		var pd := p as Dictionary
		max_mass = maxf(max_mass, float(pd.get("mass_kg", 0.0)) / 1000.0)
		max_thrust = maxf(max_thrust, float(pd.get("thrust_n", 0.0)) / 1.0e6)
		max_isp = maxf(max_isp, float(pd.get("isp_s", 0.0)))
		max_prop = maxf(max_prop, float(pd.get("propellant_kg", 0.0)) / 1000.0)
		max_len = maxf(max_len, float(pd.get("length_m", 0.0)))
	var out: Array = []
	match category:
		"booster_engine", "ship_engine":
			var mass := float(part.get("mass_kg", 0.0)) / 1000.0
			var thrust := float(part.get("thrust_n", 0.0)) / 1.0e6
			var isp := float(part.get("isp_s", 0.0))
			out.append(["Mass", mass / max_mass, "%.0f t" % mass, InterfaceStyle.SKY])
			out.append(["Thrust", thrust / max_thrust, "%.1f MN" % thrust, InterfaceStyle.SOLAR])
			out.append(["Isp", isp / max_isp, "%.0f s" % isp, InterfaceStyle.PHOSPHOR])
		"booster_tank", "ship_tank":
			var fuel := float(part.get("propellant_kg", 0.0)) / 1000.0
			var dry := float(part.get("mass_kg", 0.0)) / 1000.0
			var length := float(part.get("length_m", 0.0))
			out.append(["Fuel", fuel / max_prop, "%.0f t" % fuel, InterfaceStyle.SOLAR])
			out.append(["Dry", dry / max_mass, "%.1f t" % dry, InterfaceStyle.SKY])
			out.append(["Length", length / max_len, "%.0f m" % length, InterfaceStyle.PHOSPHOR])
		"nose":
			var nmass := float(part.get("mass_kg", 0.0)) / 1000.0
			var nlen := float(part.get("length_m", 0.0))
			out.append(["Mass", nmass / max_mass, "%.1f t" % nmass, InterfaceStyle.SKY])
			out.append(["Length", nlen / max_len, "%.0f m" % nlen, InterfaceStyle.PHOSPHOR])
		"fins":
			var fmass := float(part.get("mass_kg", 0.0)) / 1000.0
			var flen := float(part.get("length_m", 0.0))
			out.append(["Mass", fmass / max_mass, "%.1f t" % fmass, InterfaceStyle.SKY])
			out.append(["Span", flen / max_len, "%.1f m" % flen, InterfaceStyle.PHOSPHOR])
		"livery":
			var primary: Color = part.get("primary_color", Color(0.86, 0.88, 0.9))
			var secondary: Color = part.get("secondary_color", Color(0.1, 0.1, 0.12))
			out.append(["Paint A", 1.0, "#" + primary.to_html(false), primary])
			out.append(["Paint B", 1.0, "#" + secondary.to_html(false), secondary])
	return out

func _add_card_stat_row(label_text: String, ratio: float, value_text: String, bar_color: Color) -> void:
	var idx := _card_stats.get_child_count()
	var row := HBoxContainer.new()
	row.name = "CardStat_%d" % idx
	row.custom_minimum_size = Vector2(0, 15)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	var lbl := Label.new()
	lbl.name = "Lbl"
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(34, 0)
	lbl.clip_text = true
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", InterfaceStyle.body_font(400))
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", InterfaceStyle.MUTED)
	row.add_child(lbl)
	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(ratio, 0.0, 1.0)
	bar.custom_minimum_size = Vector2(34, 6)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", InterfaceStyle.panel_box(Color(0.13, 0.12, 0.10, 0.95), InterfaceStyle.HAIRLINE, 3, 0.0, 1))
	bar.add_theme_stylebox_override("fill", InterfaceStyle.panel_box(bar_color, bar_color, 3, 0.0, 0))
	bar.set_meta("ratio", clampf(ratio, 0.0, 1.0))
	row.add_child(bar)
	var val := Label.new()
	val.name = "Value"
	val.text = value_text
	val.custom_minimum_size = Vector2(46, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.clip_text = true
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val.add_theme_font_override("font", InterfaceStyle.mono_font(500))
	val.add_theme_font_size_override("font_size", 11)
	val.add_theme_color_override("font_color", InterfaceStyle.IVORY)
	row.add_child(val)
	_card_stats.add_child(row)

func get_ghost_state() -> Dictionary:
	return _ghost_state.duplicate(true)

func get_ghost_node():
	return _ghost

func get_part_info_card() -> PanelContainer:
	return _part_info_card

func get_part_card_stat_count() -> int:
	return _part_card_stat_count

func _build_header() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.name = "Header"
	header.custom_minimum_size = Vector2(0.0, TARGET_PX)
	header.add_theme_constant_override("separation", 8)

	_lbl_title = _make_label("HANGAR", 22, ACCENT_GOLD)
	_lbl_title.name = "LblTitle"
	_lbl_title.add_theme_font_override("font", InterfaceStyle.display_font(600))
	header.add_child(_lbl_title)

	var name_lbl := _make_label("NAME", 11, ACCENT_CYAN)
	name_lbl.name = "LblNameHeader"
	_lbl_name_header = name_lbl
	header.add_child(name_lbl)

	_line_name = LineEdit.new()
	_line_name.name = "LineEditDesignName"
	_line_name.custom_minimum_size = Vector2(190.0, TARGET_PX)
	_line_name.max_length = 32
	_line_name.placeholder_text = "Custom Rocket"
	_line_name.text = _design.design_name if _design != null else "Custom Rocket"
	_line_name.add_theme_font_size_override("font_size", 15)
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

	var spacer := Control.new()
	spacer.name = "HeaderSpacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_btn_hangar = _make_button("BtnHangar", "HANGAR", 88.0, TARGET_PX)
	_btn_hangar.pressed.connect(open_hangar)
	header.add_child(_btn_hangar)

	_btn_preflight = _make_button("BtnPreflight", "CHECK", 88.0, TARGET_PX)
	_btn_preflight.pressed.connect(open_preflight)
	header.add_child(_btn_preflight)

	_btn_builder_help = _make_button("BtnBuilderHelp", "?", 88.0, TARGET_PX)
	_btn_builder_help.pressed.connect(_on_builder_help_pressed)
	header.add_child(_btn_builder_help)

	_btn_close_top = _make_button("BtnCloseTop", "BACK", 90.0, TARGET_PX)
	_btn_close_top.pressed.connect(close_builder)
	header.add_child(_btn_close_top)
	return header

func _build_palette_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "PalettePanel"
	panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 8.0, 1))

	var vbox := VBoxContainer.new()
	vbox.name = "PaletteVBox"
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	_lbl_palette_header = _named_label("LblPaletteHeader", "PARTS", 12, ACCENT_CYAN)
	_lbl_palette_header.clip_text = true
	vbox.add_child(_lbl_palette_header)

	_palette_collapsed = _make_button("BtnPaletteToggle", "PARTS", 0.0, TARGET_PX)
	_palette_collapsed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_palette_collapsed.visible = false
	_palette_collapsed.pressed.connect(_on_palette_collapsed_pressed)
	vbox.add_child(_palette_collapsed)

	_palette_content = VBoxContainer.new()
	_palette_content.name = "PaletteContent"
	_palette_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette_content.add_theme_constant_override("separation", 4)
	vbox.add_child(_palette_content)

	_palette_scroll = ScrollContainer.new()
	_palette_scroll.name = "PaletteScroll"
	_palette_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_palette_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_palette_scroll.custom_minimum_size = Vector2(0.0, 92.0)
	_palette_content.add_child(_palette_scroll)

	var list := VBoxContainer.new()
	list.name = "PaletteList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	_palette_scroll.add_child(list)

	for category in PartCatalogScript.get_categories():
		var group := VBoxContainer.new()
		group.name = "PaletteGroup_%s" % category
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.add_theme_constant_override("separation", 4)
		list.add_child(group)
		_part_groups[category] = group

		var header_row := HBoxContainer.new()
		header_row.name = "HeaderRow"
		header_row.add_theme_constant_override("separation", 4)
		group.add_child(header_row)
		var cat_label := _make_label(str(CATEGORY_TITLES.get(category, str(category).to_upper())), 11, ACCENT_GOLD)
		cat_label.name = "CategoryHeader_%s" % category
		cat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header_row.add_child(cat_label)
		if category == "livery":
			header_row.add_child(_make_label("cosmetic", 10, TEXT_DIM))

		var group_btn := ButtonGroup.new()
		group_btn.allow_unpress = false
		for part in PartCatalogScript.get_parts(category):
			group.add_child(_make_part_button(category, part, group_btn))
		var remove_btn := _make_button("RemoveButton_%s" % category, "REMOVE", 0.0, TARGET_PX)
		remove_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		remove_btn.add_theme_font_size_override("font_size", 12)
		remove_btn.pressed.connect(_on_remove_pressed.bind(category))
		group.add_child(remove_btn)
		_remove_buttons[category] = remove_btn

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
	button.custom_minimum_size = Vector2(TARGET_PX, TARGET_PX)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	var unlocked: bool = ProgressionScript.part_selectable(pid)
	button.disabled = not unlocked
	button.set_meta("locked", not unlocked)
	button.set_meta("lock_reason", ProgressionScript.part_lock_reason(pid))
	button.set_meta("part_name", str(part.get("name", pid)))
	button.set_meta("part_id", pid)
	button.set_meta("part_category", category)
	button.tooltip_text = ""

	var pad := MarginContainer.new()
	pad.name = "TextPad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 6)
	pad.add_theme_constant_override("margin_right", 6)
	pad.add_theme_constant_override("margin_top", 3)
	pad.add_theme_constant_override("margin_bottom", 3)
	button.add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.name = "TextBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(box)

	var thumb := TextureRect.new()
	thumb.name = "Thumb"
	thumb.texture = get_part_thumbnail(pid)
	thumb.custom_minimum_size = Vector2(30, 30)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(thumb)

	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = str(part.get("name", pid)) + ("" if unlocked else _part_lock_tag(pid))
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
	stats_label.add_theme_font_size_override("font_size", 10)
	stats_label.add_theme_color_override("font_color", InterfaceStyle.SAND)
	box.add_child(stats_label)

	button.pressed.connect(_on_part_button_pressed.bind(category, pid))
	_part_buttons["%s/%s" % [category, pid]] = button
	MotionScript.attach_button(button, {"haptic": true})
	return button

func _build_stack_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "StackPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 8.0, 1))

	var vbox := VBoxContainer.new()
	vbox.name = "StackRootVBox"
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	vbox.add_child(_named_label("LblStackHeader", "ROCKET STACK", 12, ACCENT_CYAN))

	_stack_scroll = ScrollContainer.new()
	_stack_scroll.name = "StackScroll"
	_stack_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stack_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stack_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_stack_scroll)

	var stack_vbox := VBoxContainer.new()
	stack_vbox.name = "StackVBox"
	stack_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack_vbox.add_theme_constant_override("separation", 6)
	_stack_scroll.add_child(stack_vbox)

	_lbl_preview_info = _make_label("", 11, InterfaceStyle.SAND)
	_lbl_preview_info.name = "LblPreviewInfo"
	_lbl_preview_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_preview_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack_vbox.add_child(_lbl_preview_info)

	_lbl_stack_hint = _make_label("", 10, TEXT_DIM)
	_lbl_stack_hint.name = "LblStackHint"
	_lbl_stack_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_stack_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack_vbox.add_child(_lbl_stack_hint)

	var slots := GridContainer.new()
	slots.name = "StackSlots"
	slots.columns = 2
	slots.add_theme_constant_override("h_separation", 4)
	slots.add_theme_constant_override("v_separation", 4)
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack_vbox.add_child(slots)
	for category in SLOT_ORDER:
		var slot := _make_button("Slot_%s" % category, "", 124.0, TARGET_PX)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_theme_font_size_override("font_size", 11)
		slot.clip_text = true
		slot.set_meta("category", category)
		slot.pressed.connect(_on_slot_pressed.bind(category))
		slots.add_child(slot)
		_slot_buttons[category] = slot

	_stack_diagram = StackDiagram.new()
	_stack_diagram.name = "StackDiagram"
	_stack_diagram.custom_minimum_size = Vector2(180.0, 190.0)
	_stack_diagram.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stack_diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack_vbox.add_child(_stack_diagram)

	_preview = HangarPreview.new()
	_preview.design = _design
	_preview.name = "Preview"
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(180.0, 220.0)
	_preview.clip_contents = true
	stack_vbox.add_child(_preview)
	# Round 14b: preview sits right under the preview info so it is visible
	# at the top of the compact stack scroll.
	stack_vbox.move_child(_preview, 1)
	_ghost = GhostServiceScript.GhostOverlay.new()
	_ghost.name = "Ghost"
	_preview.add_child(_ghost)
	_ghost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.visible = false
	return panel

func _build_stats_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "StatsPanel"
	panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 8.0, 1))

	var vbox := VBoxContainer.new()
	vbox.name = "StatsRootVBox"
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	_stats_header = _named_label("LblStatsHeader", "FLIGHT NUMBERS", 12, ACCENT_CYAN)
	vbox.add_child(_stats_header)

	_lbl_planet = _make_label("", 10, TEXT_DIM)
	_lbl_planet.name = "LblPlanetContext"
	_lbl_planet.clip_text = true
	_lbl_planet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_lbl_planet)

	_lbl_status = _make_label("", 10, InterfaceStyle.PHOSPHOR)
	_lbl_status.name = "LblSavedStatus"
	_lbl_status.clip_text = true
	_lbl_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_lbl_status)

	_stats_scroll = ScrollContainer.new()
	_stats_scroll.name = "StatsScroll"
	_stats_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_stats_scroll)

	var stats := VBoxContainer.new()
	stats.name = "StatsVBox"
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation", 4)
	_stats_scroll.add_child(stats)
	_stats_vbox = stats

	_lbl_wet = _make_stat_label("LblWetMass", 12)
	stats.add_child(_lbl_wet)
	_lbl_dry = _make_stat_label("LblDryMass", 11)
	stats.add_child(_lbl_dry)
	_lbl_propellant = _make_stat_label("LblPropellant", 11)
	stats.add_child(_lbl_propellant)
	_lbl_thrust = _make_stat_label("LblThrust", 11)
	stats.add_child(_lbl_thrust)
	_lbl_twr = _make_stat_label("LblTWR", 14)
	stats.add_child(_lbl_twr)
	_lbl_height = _make_stat_label("LblHeight", 11)
	stats.add_child(_lbl_height)
	_lbl_stage1 = _make_stat_label("LblStage1", 11)
	_lbl_stage1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_stage1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_lbl_stage1)
	_lbl_stage2 = _make_stat_label("LblStage2", 11)
	_lbl_stage2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_stage2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_lbl_stage2)
	_lbl_total_dv = _make_stat_label("LblTotalDV", 11)
	_lbl_total_dv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_total_dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_lbl_total_dv)
	_lbl_delta_v = _make_stat_label("LblDeltaV", 10)
	_lbl_delta_v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_delta_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_lbl_delta_v)
	_lbl_to_orbit = _make_stat_label("LblToOrbit", 12)
	_lbl_to_orbit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_to_orbit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_lbl_to_orbit)
	_payload_btn = _make_button("BtnPayloadToggle", "Payload: 100 t", 0.0, TARGET_PX)
	_payload_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_payload_btn.pressed.connect(_on_payload_toggle_pressed)
	stats.add_child(_payload_btn)

	# World strip: 9 capability chips (3 x 3).
	var world_header := _named_label("LblWorldHeader", "WORLD CAPABILITY", 11, ACCENT_GOLD)
	stats.add_child(world_header)
	# One horizontal row that scrolls sideways, so the actions stay above the fold.
	var chips_scroll := ScrollContainer.new()
	chips_scroll.name = "WorldChipsScroll"
	chips_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	chips_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	chips_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips_scroll.custom_minimum_size = Vector2(0.0, 98.0)
	stats.add_child(chips_scroll)
	var chips := HBoxContainer.new()
	chips.name = "WorldChips"
	chips.add_theme_constant_override("separation", 4)
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips_scroll.add_child(chips)
	for wid in RocketMathScript.WORLD_IDS:
		var chip := _make_button("WorldChip_%s" % wid, "", 0.0, TARGET_PX)
		chip.custom_minimum_size = Vector2(92.0, 88.0)
		chip.add_theme_font_size_override("font_size", 9)
		chip.clip_text = true
		chip.set_meta("world_id", str(wid))
		chip.pressed.connect(_on_world_chip_pressed.bind(str(wid)))
		chips.add_child(chip)
		_world_chips[str(wid)] = chip

	_lbl_world_cap = _make_stat_label("LblWorldCap", 11)
	_lbl_world_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_world_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_lbl_world_cap)

	_lbl_mission_list = _make_label("", 10, InterfaceStyle.SAND)
	_lbl_mission_list.name = "LblMissionList"
	_lbl_mission_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_mission_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_lbl_mission_list)

	_interplanetary_panel = VBoxContainer.new()
	_interplanetary_panel.name = "InterplanetaryPanel"
	_interplanetary_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_interplanetary_panel.add_theme_constant_override("separation", 4)
	_interplanetary_panel.visible = false
	stats.add_child(_interplanetary_panel)
	_interplanetary_panel.add_child(_named_label("LblInterplanetaryHeader", "INTERPLANETARY", 11, ACCENT_GOLD))
	_lbl_inter_dest = _make_label("", 10, TEXT_DIM)
	_lbl_inter_dest.name = "LblInterplanetaryDestination"
	_lbl_inter_dest.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_inter_dest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_interplanetary_panel.add_child(_lbl_inter_dest)
	_opt_destination = OptionButton.new()
	_opt_destination.name = "OptInterplanetaryDestination"
	_opt_destination.custom_minimum_size = Vector2(TARGET_PX, TARGET_PX)
	_opt_destination.focus_mode = Control.FOCUS_NONE
	_opt_destination.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_destination.add_theme_font_size_override("font_size", 11)
	for dest in MissionDefsScript.DEEP_DESTS:
		var pname := str(PlanetCatalogScript.get_planet(str(dest)).get("name", str(dest)))
		_opt_destination.add_item(pname, _opt_destination.item_count)
		_opt_destination.set_item_metadata(_opt_destination.item_count - 1, str(dest))
	_opt_destination.item_selected.connect(_on_interplanetary_changed)
	_interplanetary_panel.add_child(_opt_destination)
	_opt_class = OptionButton.new()
	_opt_class.name = "OptInterplanetaryClass"
	_opt_class.custom_minimum_size = Vector2(TARGET_PX, TARGET_PX)
	_opt_class.focus_mode = Control.FOCUS_NONE
	_opt_class.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_class.add_theme_font_size_override("font_size", 11)
	for cls in MissionDefsScript.DEEP_CLASSES:
		_opt_class.add_item(str(cls).capitalize(), _opt_class.item_count)
		_opt_class.set_item_metadata(_opt_class.item_count - 1, str(cls))
	_opt_class.item_selected.connect(_on_interplanetary_changed)
	_interplanetary_panel.add_child(_opt_class)
	_lbl_inter_tankers = _make_stat_label("LblInterplanetaryTankers", 11)
	_lbl_inter_tankers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_inter_tankers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_interplanetary_panel.add_child(_lbl_inter_tankers)
	_lbl_inter_dv = _make_stat_label("LblInterplanetaryDv", 11)
	_lbl_inter_dv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_inter_dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_interplanetary_panel.add_child(_lbl_inter_dv)
	_lbl_inter_budget = _make_stat_label("LblInterplanetaryBudget", 10)
	_lbl_inter_budget.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_inter_budget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_interplanetary_panel.add_child(_lbl_inter_budget)
	_inter_payload_btn = _make_button("BtnInterplanetaryPayload", "Payload: 100 t", 0.0, TARGET_PX)
	_inter_payload_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inter_payload_btn.pressed.connect(_on_payload_toggle_pressed)
	_interplanetary_panel.add_child(_inter_payload_btn)

	_lbl_tanker = _make_stat_label("LblTankerPanel", 10)
	_lbl_tanker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_tanker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_lbl_tanker)

	_lbl_warnings = Label.new()
	_lbl_warnings.name = "LblWarnings"
	_lbl_warnings.text = ""
	_lbl_warnings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_warnings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_warnings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_warnings.add_theme_font_override("font", InterfaceStyle.body_font(400))
	_lbl_warnings.add_theme_font_size_override("font_size", 12)
	_lbl_warnings.add_theme_color_override("font_color", InterfaceStyle.SAND)
	stats.add_child(_lbl_warnings)

	stats.add_child(_named_label("LblPresetsHeader", "PRESETS & SAVED", 12, ACCENT_CYAN))
	_preset_list = VBoxContainer.new()
	_preset_list.name = "PresetList"
	_preset_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_list.add_theme_constant_override("separation", 4)
	stats.add_child(_preset_list)

	_stats_order_default = stats.get_children().duplicate()
	_actions = HBoxContainer.new()
	_actions.name = "Actions"
	_actions.custom_minimum_size = Vector2(0.0, TARGET_PX)
	_actions.add_theme_constant_override("separation", 4)
	vbox.add_child(_actions)
	_btn_save = _make_button("BtnSave", "SAVE", 90.0, TARGET_PX)
	_btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_save.pressed.connect(_on_save_pressed)
	_actions.add_child(_btn_save)
	_btn_use = _make_button("BtnUse", "USE", 90.0, TARGET_PX)
	_btn_use.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	InterfaceStyle.apply_primary(_btn_use)
	_btn_use.pressed.connect(_on_use_pressed)
	_actions.add_child(_btn_use)
	_btn_tech_tree = _make_button("BtnBuilderTechTree", "TREE", 88.0, TARGET_PX)
	_btn_tech_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_tech_tree.tooltip_text = "Open the Tech Tree to unlock parts with XP."
	_btn_tech_tree.pressed.connect(func() -> void: tech_tree_requested.emit())
	_actions.add_child(_btn_tech_tree)
	_btn_close = _make_button("BtnClose", "CLOSE", 90.0, TARGET_PX)
	_btn_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_close.pressed.connect(close_builder)
	_actions.add_child(_btn_close)
	return panel

# ---------------------------------------------------------------- responsive layout

func _is_compact_size() -> bool:
	var s := size
	if s.x <= 0.0 or s.y <= 0.0:
		s = get_viewport_rect().size
	if s.x < 1100.0 or s.y < 520.0:
		return true
	# Phone landscape uses 1565x720 logical units under canvas_items expand;
	# keep the compact bottom-sheet layout on real phones as well.
	if s.y <= 760.0 and s.x / maxf(1.0, s.y) >= 2.0 and TouchControlsScript.is_phone_device():
		return true
	return false

func is_compact_layout() -> bool:
	return _compact

func _apply_stats_order(compact: bool) -> void:
	if _stats_vbox == null or not is_instance_valid(_stats_vbox):
		return
	if compact:
		var primary := [_lbl_wet, _lbl_twr, _lbl_total_dv, _lbl_propellant, _lbl_thrust, _lbl_dry, _lbl_height, _lbl_stage1, _lbl_stage2, _lbl_delta_v, _lbl_to_orbit, _payload_btn]
		for i in primary.size():
			var n = primary[i]
			if n != null and is_instance_valid(n) and (n as Node).get_parent() == _stats_vbox:
				_stats_vbox.move_child(n as Node, i)
		var small_sizes := {
			"LblWetMass": 11, "LblTWR": 12, "LblTotalDV": 10, "LblPropellant": 10,
			"LblThrust": 10, "LblDryMass": 10, "LblHeight": 10, "LblStage1": 10,
			"LblStage2": 10, "LblDeltaV": 10, "LblToOrbit": 11,
		}
		for n2 in primary:
			if n2 != null and is_instance_valid(n2) and n2 is Label and small_sizes.has(str((n2 as Node).name)):
				(n2 as Label).add_theme_font_size_override("font_size", int(small_sizes[str((n2 as Node).name)]))
	else:
		for i in _stats_order_default.size():
			var n3 = _stats_order_default[i]
			if n3 != null and is_instance_valid(n3) and (n3 as Node).get_parent() == _stats_vbox:
				_stats_vbox.move_child(n3 as Node, i)
		var normal_sizes := {
			"LblWetMass": 12, "LblTWR": 14, "LblTotalDV": 11, "LblPropellant": 11,
			"LblThrust": 11, "LblDryMass": 11, "LblHeight": 11, "LblStage1": 11,
			"LblStage2": 11, "LblDeltaV": 10, "LblToOrbit": 12,
		}
		for n4 in _stats_order_default:
			if n4 != null and is_instance_valid(n4) and n4 is Label and normal_sizes.has(str((n4 as Node).name)):
				(n4 as Label).add_theme_font_size_override("font_size", int(normal_sizes[str((n4 as Node).name)]))

func _apply_layout() -> void:
	if not _layout_ready and _main_vbox == null:
		return
	if _applying_layout:
		return
	_applying_layout = true
	var compact := _is_compact_size()
	var mode_changed := compact != _compact or not _layout_ready
	_compact = compact
	_layout_ready = true
	var layout_margin := get_node_or_null("Layout") as MarginContainer
	if layout_margin != null:
		layout_margin.add_theme_constant_override("margin_left", 10 if compact else 6)
		layout_margin.add_theme_constant_override("margin_right", 6 if compact else 6)
		layout_margin.add_theme_constant_override("margin_top", 6 if compact else 4)
		layout_margin.add_theme_constant_override("margin_bottom", 6 if compact else 4)
	if mode_changed:
		_desktop_body.visible = not compact
		_compact_body.visible = compact
		if compact:
			_move_panel(_stack_panel, _compact_top)
			_move_panel(_stats_panel, _compact_top)
			_move_panel(_palette_panel, _compact_body)
			_compact_top.move_child(_stack_panel, 0)
			_compact_top.move_child(_stats_panel, 1)
			if _palette_panel.get_parent() == _compact_body:
				_compact_body.move_child(_palette_panel, _compact_body.get_child_count() - 1)
		else:
			_move_panel(_palette_panel, _desktop_body)
			_move_panel(_stack_panel, _desktop_body)
			_move_panel(_stats_panel, _desktop_body)
			_desktop_body.move_child(_palette_panel, 0)
			_desktop_body.move_child(_stack_panel, 1)
			_desktop_body.move_child(_stats_panel, 2)
	if compact:
		_palette_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_palette_panel.size_flags_vertical = Control.SIZE_FILL
		_palette_panel.custom_minimum_size = Vector2(0.0, 126.0 if _palette_open else 96.0)
		_stack_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stack_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_stack_panel.size_flags_stretch_ratio = 0.40
		_stack_panel.custom_minimum_size = Vector2(230.0, 0.0)
		_stats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stats_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_stats_panel.size_flags_stretch_ratio = 0.60
		_stats_panel.custom_minimum_size = Vector2(400.0, 0.0)
		_palette_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 4.0, 1))
		_stats_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 4.0, 1))
		_stack_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 4.0, 1))
		_stats_header.visible = false
		_lbl_status.visible = false
		_lbl_planet.autowrap_mode = TextServer.AUTOWRAP_OFF
		_lbl_planet.max_lines_visible = 1
		_palette_scroll.custom_minimum_size = Vector2(0.0, 92.0)
		_stack_diagram.custom_minimum_size = Vector2(150.0, 130.0)
		_preview.custom_minimum_size = Vector2(150.0, 90.0)
		_lbl_title.add_theme_font_size_override("font_size", 18)
		if _lbl_name_header != null:
			_lbl_name_header.visible = false
		if _lbl_palette_header != null:
			_lbl_palette_header.visible = false
		if _lbl_stack_hint != null:
			_lbl_stack_hint.visible = false
	else:
		_palette_panel.size_flags_horizontal = Control.SIZE_FILL
		_palette_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_palette_panel.custom_minimum_size = Vector2(288.0, 0.0)
		_stack_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stack_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_stack_panel.size_flags_stretch_ratio = 1.0
		_stack_panel.custom_minimum_size = Vector2(280.0, 0.0)
		_stats_panel.size_flags_horizontal = Control.SIZE_FILL
		_stats_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_stats_panel.size_flags_stretch_ratio = 1.0
		_stats_panel.custom_minimum_size = Vector2(440.0, 0.0)
		_palette_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 8.0, 1))
		_stats_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 8.0, 1))
		_stack_panel.add_theme_stylebox_override("panel", InterfaceStyle.panel_box(InterfaceStyle.PANEL, InterfaceStyle.HAIRLINE, 12, 8.0, 1))
		_stats_header.visible = true
		_lbl_status.visible = true
		_lbl_planet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lbl_planet.max_lines_visible = -1
		_palette_scroll.custom_minimum_size = Vector2(0.0, 92.0)
		_stack_diagram.custom_minimum_size = Vector2(180.0, 190.0)
		_preview.custom_minimum_size = Vector2(180.0, 220.0)
		_lbl_title.add_theme_font_size_override("font_size", 22)
		if _lbl_name_header != null:
			_lbl_name_header.visible = true
		if _lbl_palette_header != null:
			_lbl_palette_header.visible = true
		if _lbl_stack_hint != null:
			_lbl_stack_hint.visible = true
	_apply_stats_order(compact)
	_sync_palette_visibility()
	_layout_part_info_card()
	call_deferred("_layout_part_info_card")
	_applying_layout = false
	# Round 14b: overlays follow builder size changes.
	if r14_hangar != null and is_instance_valid(r14_hangar) and r14_hangar.visible:
		r14_hangar._laid_size = Vector2.ZERO
		r14_hangar.layout_now()
	if r14_preflight != null and is_instance_valid(r14_preflight) and r14_preflight.visible:
		r14_preflight.reflow()
	if r21_builder != null and is_instance_valid(r21_builder):
		r21_builder.apply_layout(size if size.x > 10.0 else get_viewport_rect().size)

func _move_panel(panel: Control, target: Control) -> void:
	if panel.get_parent() != target:
		if panel.get_parent() != null:
			panel.get_parent().remove_child(panel)
		target.add_child(panel)

func _sync_palette_visibility() -> void:
	if r21_builder != null and is_instance_valid(r21_builder):
		r21_builder.sync_palette()
		return
	if _palette_panel == null:
		return
	if _compact:
		_palette_collapsed.visible = not _palette_open
		_palette_content.visible = _palette_open
		_palette_panel.custom_minimum_size.y = 126.0 if _palette_open else 96.0
		if _palette_collapsed != null:
			_palette_collapsed.text = "PARTS · %s" % str(CATEGORY_TITLES.get(_active_category, "CHOOSE A SLOT"))
		for category in _part_groups.keys():
			var group: Control = _part_groups[category]
			if group != null:
				group.visible = category == _active_category
		_lbl_palette_header.text = "PARTS · %s" % str(CATEGORY_TITLES.get(_active_category, "CHOOSE A SLOT"))
	else:
		_palette_collapsed.visible = false
		_palette_content.visible = true
		_palette_panel.custom_minimum_size.y = 0.0
		for category in _part_groups.keys():
			var group: Control = _part_groups[category]
			if group != null:
				group.visible = true
		if _palette_open:
			_lbl_palette_header.text = "PARTS · %s" % str(CATEGORY_TITLES.get(_active_category, "PART"))
		else:
			_lbl_palette_header.text = "PARTS"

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

func _make_button(node_name: String, text: String, min_width: float = 0.0, min_height: float = TARGET_PX) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(maxf(min_width, TARGET_PX), maxf(min_height, TARGET_PX))
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	InterfaceStyle.apply_secondary(button)
	button.add_theme_font_size_override("font_size", 12)
	button.clip_text = true
	MotionScript.attach_button(button)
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

func _fmt_num(value: float, digits: int = 1) -> String:
	if digits <= 0:
		return _fmt_int(value)
	var scaled: float = round(value * pow(10.0, digits))
	var neg: bool = scaled < 0.0
	var whole: float = floor(absf(scaled) / pow(10.0, digits))
	var frac: int = int(round(absf(scaled) - whole * pow(10.0, digits)))
	var whole_txt: String = _fmt_int(whole)
	return ("-" if neg else "") + whole_txt + "." + str(frac).pad_zeros(digits)

func _planet_gravity() -> float:
	var planet := _selected_planet()
	return maxf(0.01, float(planet.get("surface_gravity", 9.80665)))

func _sync_palette_buttons() -> void:
	_sync_part_buttons()


func _sync_part_buttons() -> void:
	if _design == null:
		return
	for category in PART_FIELD.keys():
		_sync_category_part_buttons(str(category))
	_sync_slot_buttons()

func _sync_category_part_buttons(category: String) -> void:
	if _design == null or not PART_FIELD.has(category):
		return
	var current := _design.get_slot_id(category)
	for pid in PartCatalogScript.get_part_ids(category):
		var btn: Button = _part_buttons.get("%s/%s" % [category, pid])
		if btn != null:
			var unlocked: bool = ProgressionScript.part_selectable(str(pid))
			btn.disabled = not unlocked
			btn.set_meta("locked", not unlocked)
			btn.set_meta("lock_reason", ProgressionScript.part_lock_reason(str(pid)))
			var lbl := btn.get_node_or_null("TextPad/TextBox/Name") as Label
			if lbl != null:
				var base_name := str(btn.get_meta("part_name", pid))
				lbl.text = base_name + ("" if unlocked else _part_lock_tag(str(pid)))
			btn.set_pressed_no_signal(current == str(pid))
	var remove_btn: Button = _remove_buttons.get(category)
	if remove_btn != null:
		remove_btn.disabled = current == ""
		remove_btn.modulate = Color(1, 1, 1, 0.55) if current == "" else Color(1, 1, 1, 1)

func _sync_category_buttons(category: String) -> void:
	_sync_category_part_buttons(category)
	_sync_slot_button(category)

func _sync_slot_buttons() -> void:
	if _design == null:
		return
	for category in SLOT_ORDER:
		_sync_slot_button(category)

func _sync_slot_button(category: String) -> void:
	if _design == null:
		return
	var slot: Button = _slot_buttons.get(category)
	if slot == null:
		return
	var pid := _design.get_slot_id(category)
	var label := str(SLOT_LABELS.get(category, category))
	slot.set_meta("stage", GhostServiceScript.stage_for_slot(category))
	slot.set_meta("stage_badge", GhostServiceScript.stage_for_slot(category))
	if pid == "":
		slot.text = "+ ADD\n%s" % label
		slot.set_meta("empty", true)
		slot.set_meta("locked", false)
		slot.tooltip_text = ""
	else:
		var part: Dictionary = PartCatalogScript.get_part(category, pid)
		var unlocked: bool = ProgressionScript.part_selectable(pid)
		if part.is_empty():
			slot.text = "%s\nUnknown part skipped" % label
			slot.set_meta("empty", false)
			slot.set_meta("unknown", true)
			slot.set_meta("locked", false)
		else:
			slot.text = "%s\n%s%s" % [label, str(part.get("name", pid)), ("" if unlocked else _part_lock_short(pid))]
			slot.set_meta("empty", false)
			slot.set_meta("unknown", false)
			slot.set_meta("locked", not unlocked)
			slot.tooltip_text = ""
	if _palette_open and _active_category == category:
		slot.modulate = Color(0.86, 0.95, 1.0, 1.0)
	else:
		slot.modulate = Color(1, 1, 1, 1)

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
	# Saved designs load through SaveStore (which merges old rockets.cfg).
	for saved in SaveStoreScript.load_designs():
		var sname := str(saved.design_name).strip_edges()
		if sname == "" or _is_preset_name(sname):
			continue
		if seen.has(sname):
			entries[int(seen[sname])] = {"design": saved, "saved": true}
		else:
			seen[sname] = entries.size()
			entries.append({"design": saved, "saved": true})

	var gravity := _planet_gravity()
	_entry_designs = entries
	for entry in entries:
		var d: RocketDesign = entry["design"]
		var button := _make_button("PresetItem", "", 0.0, TARGET_PX)
		button.name = ("SavedButton_" if entry["saved"] else "PresetButton_") + _slug(d.design_name)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.set_meta("design_name", d.design_name)
		var lock_state: Dictionary = ProgressionScript.design_lock_state(d)
		var preset_locked: bool = not bool(lock_state.get("selectable", false))
		button.set_meta("locked", preset_locked)
		var base_txt := "%s%s  ·  TWR %.2f" % [("SAVED  " if entry["saved"] else ""), d.design_name, d.twr(gravity)]
		button.text = base_txt + _state_lock_tag(lock_state)
		button.tooltip_text = "%s · %.0f t wet · %.0f m/s total ideal (100 t)%s" % [
			d.design_name,
			d.stack_wet_mass_kg() / 1000.0,
			d.stack_delta_v(),
			(" · " + str(lock_state.get("reason", "")) if preset_locked else ""),
		]
		button.pressed.connect(_on_preset_pressed.bind(d, bool(entry["saved"])))
		_preset_list.add_child(button)

func _world_reason(code: int) -> String:
	return str(WORLD_CAP_REASONS.get(code, "Unknown capability"))

func _world_color(code: int) -> Color:
	return WORLD_CAP_COLORS.get(code, Color(1.0, 0.42, 0.36))

## Canonical mission ids for a selected world from R8 ContentDB.
func _missions_for_world(world_id: String) -> Array:
	var out: Array = []
	for mid in ContentDBScript.all_ids(ContentDBScript.KIND_MISSION):
		var entry: Dictionary = ContentDBScript.resolve(ContentDBScript.KIND_MISSION, str(mid))
		if str(entry.get("world_id", "")) != world_id:
			continue
		var mdef: Dictionary = MissionDefsScript.get_def(str(mid))
		if mdef.is_empty() and str(mid) == "earth_orbit_01":
			mdef = MissionDefsScript.get_def("leo_earth")
		if not mdef.is_empty():
			out.append({"id": str(mid), "def": mdef})
	return out

func _interplanetary_selection() -> Array:
	if _opt_destination == null or _opt_class == null:
		return ["moon", "flyby"]
	var di: int = clampi(_opt_destination.selected, 0, max(0, _opt_destination.item_count - 1))
	var ci: int = clampi(_opt_class.selected, 0, max(0, _opt_class.item_count - 1))
	var dest := str(_opt_destination.get_item_metadata(di)) if _opt_destination.item_count > 0 else "moon"
	var cls := str(_opt_class.get_item_metadata(ci)) if _opt_class.item_count > 0 else "flyby"
	return [dest, cls]

func _select_first_reachable_interplanetary(dv_full_100: float) -> void:
	if _opt_destination == null or _opt_class == null:
		return
	for di in MissionDefsScript.DEEP_DESTS.size():
		var dest := str(MissionDefsScript.DEEP_DESTS[di])
		var budgets: Array = RocketMathScript.DEST_BUDGETS.get(dest, [])
		for ci in budgets.size():
			if dv_full_100 >= RocketMathScript.MARGIN * float(budgets[ci]):
				_opt_destination.select(di)
				_opt_class.select(ci)
				return

## Updates every label, warning row, world chip, mission row, preset button and
## both stack previews. All numbers come from RocketMath/ComboTable.
func refresh_stats() -> void:
	if _design == null:
		_design = _make_default_design()
	ComboTableScript.ensure_loaded()
	var planet := _selected_planet()
	var world_id: String = str(planet.get("id", _selected_world_id if _selected_world_id != "" else "earth"))
	var wi: int = RocketMathScript.world_index(world_id)
	if wi < 0:
		wi = 2
		world_id = "earth"
	_selected_world_id = world_id
	var gravity: float = RocketMathScript.world_g(wi)
	var planet_name: String = str(planet.get("name", "Earth"))
	var recommended: float = RocketMathScript.world_rec_twr(wi)

	if _lbl_planet != null:
		_lbl_planet.text = "World: %s · gravity %.2f m/s² · recommended TWR %.2f" % [planet_name, gravity, recommended]

	var ids: Array = RocketMathScript.combo_ids_from_design(_design)
	var c: Dictionary = RocketMathScript.combo_from_ids(ids)
	var ev: Dictionary = RocketMathScript.evaluate(_design, wi, _payload_kg)
	_last_eval = ev
	var valid: bool = bool(c.get("valid", false)) and _design.is_complete()
	var payload: float = _payload_kg
	var payload_label: String = "100 t" if payload > 0.0 else "0 kg"
	var total_h: float = _design.stack_height_m()
	var booster_h: float = _design.booster_height_m()
	var ship_h: float = _design.ship_height_m()
	var missing_summary: String = get_missing_summary()
	var design_lock_state: Dictionary = ProgressionScript.design_lock_state(_design)
	var locked_parts: Array = design_lock_state.get("locked_parts", [])
	var cap: int = 0
	var first_deep_name: String = ""

	if valid:
		var wet: float = float(ev.get("wet_mass_kg", 0.0))
		var dry: float = float(ev.get("dry_mass_kg", 0.0))
		var prop: float = float(ev.get("propellant_kg", 0.0))
		var thrust: float = float(ev.get("launch_thrust_n", 0.0))
		var twr: float = float(ev.get("twr_launch", 0.0))
		var dv1: float = float(ev.get("dv1_ideal", 0.0))
		var dv2_pay: float = float(ev.get("dv2_ideal", 0.0))
		var dv2_100: float = float(ev.get("dv2_100t", 0.0))
		var dv2_0: float = float(ev.get("dv2_0kg", 0.0))
		var total_100: float = float(ev.get("total_ideal_100t", 0.0))
		var total_0: float = float(ev.get("total_ideal_0kg", 0.0))
		var burn1: float = float(ev.get("burn1_s", 0.0))
		var burn2: float = float(ev.get("burn2_s", 0.0))
		var twr2: float = float(ev.get("twr_stage2", 0.0))
		if _lbl_wet != null:
			_lbl_wet.text = "Wet mass: %s kg (%.0f t)" % [_fmt_int(wet), wet / 1000.0]
		if _lbl_dry != null:
			_lbl_dry.text = "Dry mass: %s kg · booster %.0f t + ship %.0f t" % [_fmt_int(dry), float(ev.get("dry_booster_kg", 0.0)) / 1000.0, float(ev.get("dry_ship_kg", 0.0)) / 1000.0]
		if _lbl_propellant != null:
			_lbl_propellant.text = "Propellant: %s kg · booster %.0f t + ship %.0f t" % [_fmt_int(prop), float(ev.get("prop_booster_kg", 0.0)) / 1000.0, float(ev.get("prop_ship_kg", 0.0)) / 1000.0]
		if _lbl_thrust != null:
			_lbl_thrust.text = "Launch thrust: %.2f MN (booster)" % [thrust / 1.0e6]
		if _lbl_twr != null:
			_lbl_twr.text = "TWR at %s: %.2f" % [planet_name, twr]
			if twr < 1.0:
				_lbl_twr.modulate = Color(1.0, 0.4, 0.36)
			elif twr < recommended:
				_lbl_twr.modulate = Color(1.0, 0.8, 0.36)
			else:
				_lbl_twr.modulate = Color(0.38, 1.0, 0.52)
		if _lbl_delta_v != null:
			_lbl_delta_v.text = "Total ideal Δv (2 stages): %s m/s (100 t) / %s m/s (0 kg)" % [_fmt_int(total_100), _fmt_int(total_0)]
		if _lbl_height != null:
			_lbl_height.text = "Height: %.0f m (booster %.0f m + ship %.0f m)" % [total_h, booster_h, ship_h]
		if _lbl_preview_info != null:
			var shown_name := _design.design_name if _design.design_name != "" else "Custom Rocket"
			_lbl_preview_info.text = "%s · %.0f m tall · booster %.0f m / ship %.0f m" % [shown_name, total_h, booster_h, ship_h]
		if _lbl_stage1 != null:
			_lbl_stage1.text = "Stage 1 (booster): Δv ideal %s m/s · TWR %.2f · burn %.0f s" % [_fmt_int(dv1), twr, burn1]
		if _lbl_stage2 != null:
			_lbl_stage2.text = "Stage 2 (ship, %s): Δv ideal %s m/s · TWR %.2f · burn %.0f s" % [payload_label, _fmt_int(dv2_pay), twr2, burn2]
		if _lbl_total_dv != null:
			_lbl_total_dv.text = "Total ideal Δv: %s m/s (100 t) / %s m/s (0 kg)" % [_fmt_int(total_100), _fmt_int(total_0)]
		var avail_orbit: float = float(ev.get("orbit_available", 0.0))
		var req_orbit: float = float(ev.get("orbit_required", RocketMathScript.MARGIN * RocketMathScript.dv_orbit(wi)))
		if _lbl_to_orbit != null:
			_lbl_to_orbit.text = "To orbit: %s / %s m/s" % [_fmt_int(avail_orbit), _fmt_int(req_orbit)]
			_lbl_to_orbit.modulate = Color(0.42, 0.95, 0.56) if avail_orbit >= req_orbit else Color(1.0, 0.42, 0.36)
		cap = int(ev.get("world_cap", 0))
	else:
		if _lbl_wet != null:
			_lbl_wet.text = "Wet mass: —"
		if _lbl_dry != null:
			_lbl_dry.text = "Dry mass: —"
		if _lbl_propellant != null:
			_lbl_propellant.text = "Propellant: —"
		if _lbl_thrust != null:
			_lbl_thrust.text = "Launch thrust: —"
		if _lbl_twr != null:
			_lbl_twr.text = "TWR at %s: —" % planet_name
			_lbl_twr.modulate = InterfaceStyle.MUTED
		if _lbl_delta_v != null:
			_lbl_delta_v.text = "Total ideal Δv (2 stages): —"
		if _lbl_height != null:
			_lbl_height.text = "Height: %s" % (("%.0f m" % total_h) if _design.stack_height_m() > 0.0 else "—")
		if _lbl_preview_info != null:
			var shown_name2 := _design.design_name if _design.design_name != "" else "Custom Rocket"
			_lbl_preview_info.text = "%s · incomplete stack" % shown_name2
		if _lbl_stage1 != null:
			_lbl_stage1.text = "Stage 1 (booster): —"
		if _lbl_stage2 != null:
			_lbl_stage2.text = "Stage 2 (ship, %s): —" % payload_label
		if _lbl_total_dv != null:
			_lbl_total_dv.text = "Total ideal Δv: —"
		if _lbl_to_orbit != null:
			_lbl_to_orbit.text = "To orbit: —"
			_lbl_to_orbit.modulate = InterfaceStyle.MUTED
		cap = 0

	# World strip and capability labels.
	_world_caps.clear()
	for wid in RocketMathScript.WORLD_IDS:
		var cwi: int = RocketMathScript.world_index(str(wid))
		var ccap: int = RocketMathScript.world_cap(c, cwi) if valid else -1
		var reason: String = _world_reason(ccap) if ccap >= 0 else "—"
		var col: Color = _world_color(ccap) if ccap >= 0 else InterfaceStyle.MUTED
		var world_locked: bool = not EntitlementsScript.is_world_unlocked(str(wid))
		var pname: String = str(PlanetCatalogScript.get_planet(str(wid)).get("name", str(wid)))
		_world_caps[str(wid)] = {"code": ccap, "reason": reason, "color": col, "locked": world_locked}
		var chip: Button = _world_chips.get(str(wid))
		if chip == null:
			continue
		chip.set_meta("cap_code", ccap)
		chip.set_meta("reason", reason)
		chip.set_meta("color", col)
		chip.set_meta("locked", world_locked)
		if not valid:
			chip.text = "%s\n—" % pname
			chip.add_theme_color_override("font_color", InterfaceStyle.MUTED)
		elif world_locked and not EntitlementsScript.is_full_unlocked():
			chip.text = "%s\n%s · World locked" % [pname, reason]
			chip.add_theme_color_override("font_color", InterfaceStyle.MUTED)
		else:
			chip.text = "%s\n%s" % [pname, reason]
			chip.add_theme_color_override("font_color", col)
		chip.modulate = Color(1, 1, 1, 1) if str(wid) == world_id else Color(0.72, 0.78, 0.84)
		chip.tooltip_text = "%s · %s%s" % [pname, reason, (" · World locked" if world_locked else "")]

	var world_locked_now: bool = not EntitlementsScript.is_world_unlocked(world_id)
	if _lbl_world_cap != null:
		if not valid:
			_lbl_world_cap.text = "Stack incomplete — missing: %s." % missing_summary
			_lbl_world_cap.modulate = Color(1.0, 0.78, 0.42)
		else:
			var cap_txt: String = _world_reason(cap)
			if world_locked_now and not EntitlementsScript.is_full_unlocked():
				cap_txt = "Locked in full game · World locked · " + cap_txt
			_lbl_world_cap.text = "%s capability: %s" % [planet_name, cap_txt]
			_lbl_world_cap.modulate = _world_color(cap)
			if world_locked_now and not EntitlementsScript.is_full_unlocked():
				_lbl_world_cap.modulate = InterfaceStyle.CAUTION

	# Mission list for the selected world (canonical ContentDB ids).
	var mission_lines: Array[String] = []
	_mission_rows.clear()
	for mrow in _missions_for_world(world_id):
		var mid: String = str(mrow["id"])
		var mdef: Dictionary = mrow["def"]
		var code: int = RocketMathScript.evaluate_mission_combo(c, mdef) if valid else 1
		var reason: String = MissionDefsScript.reason_text(code, mdef, _design, c)
		var trial_locked := not EntitlementsScript.is_full_unlocked() and not EntitlementsScript.is_mission_unlocked(mid)
		var shown_reason := reason
		if trial_locked:
			var lock_reason := EntitlementsScript.mission_lock_reason(mid).trim_suffix(".").to_lower()
			shown_reason = "Locked in full game · %s" % (lock_reason if lock_reason != "" else "mission locked")
		mission_lines.append(("✓ " if code == 0 and not trial_locked else "✗ ") + mid + " — " + shown_reason)
		_mission_rows.append({
			"id": mid, "code": code, "reason": reason,
			"display_reason": shown_reason, "locked": trial_locked,
		})
		if code == 0 and str(mdef.get("profile", "")) == "deep_space" and first_deep_name == "":
			first_deep_name = mid
	if _lbl_mission_list != null:
		_lbl_mission_list.text = "\n".join(mission_lines) if valid else "Complete the stack to check missions."

	# Interplanetary panel (code 5 only).
	if _interplanetary_panel != null:
		var show_inter: bool = valid and cap == 5
		_interplanetary_panel.visible = show_inter
		if show_inter:
			if first_deep_name != "":
				var dest_def: Dictionary = MissionDefsScript.get_def(first_deep_name)
				var dest_id := str(dest_def.get("destination", ""))
				var cls_id := str(dest_def.get("mission_class", ""))
				var di: int = MissionDefsScript.DEEP_DESTS.find(dest_id)
				var ci: int = MissionDefsScript.DEEP_CLASSES.find(cls_id)
				if di >= 0 and _opt_destination != null and _opt_destination.selected < 0:
					_opt_destination.select(di)
				if ci >= 0 and _opt_class != null and _opt_class.selected < 0:
					_opt_class.select(ci)
			if _opt_destination != null and _opt_destination.selected < 0:
				_opt_destination.select(0)
			if _opt_class != null and _opt_class.selected < 0:
				_opt_class.select(0)
			var sel := _interplanetary_selection()
			var dest_sel: String = str(sel[0])
			var cls_sel: String = str(sel[1])
			var dest_name := str(PlanetCatalogScript.get_planet(dest_sel).get("name", dest_sel))
			var n_cap: int = int(ev.get("tankers_needed", 255))
			var n_raw: int = int(ev.get("tankers_needed_raw", 255))
			var n_text: String = ("More than 20 (%d)" % n_raw) if n_cap == 255 else str(n_cap)
			var dv_full: float = float(ev.get("dv2_ideal", 0.0))
			var budgets: Array = RocketMathScript.DEST_BUDGETS.get(dest_sel, [])
			var b_idx: int = MissionDefsScript.DEEP_CLASSES.find(cls_sel)
			var budget: float = float(budgets[b_idx]) if b_idx >= 0 and b_idx < budgets.size() else 0.0
			var need: float = RocketMathScript.MARGIN * budget
			if _lbl_inter_dest != null:
				_lbl_inter_dest.text = "Destination: %s · Class: %s" % [dest_name, cls_sel]
			if _lbl_inter_tankers != null:
				_lbl_inter_tankers.text = "Tankers needed: %s" % n_text
			if _lbl_inter_dv != null:
				_lbl_inter_dv.text = "Δv after full refuel: %s m/s" % _fmt_int(dv_full)
			if _lbl_inter_budget != null:
				_lbl_inter_budget.text = "Mission budget: %s m/s needed · %s" % [_fmt_int(need), ("ready" if dv_full >= need else "short")]
				_lbl_inter_budget.modulate = Color(0.42, 0.95, 0.56) if dv_full >= need else Color(1.0, 0.72, 0.4)
			if _inter_payload_btn != null:
				_inter_payload_btn.text = "Payload: %s" % payload_label
			if _lbl_tanker != null:
				_lbl_tanker.text = "Interplanetary: %s · %s · tankers %s · full refuel %s m/s" % [dest_name, str(cls_sel).capitalize(), n_text, _fmt_int(dv_full)]
		elif valid and cap == 4:
			if _lbl_tanker != null:
				_lbl_tanker.text = "Interplanetary: reaches orbit, cannot leave"
		else:
			if _lbl_tanker != null:
				_lbl_tanker.text = "Interplanetary: no deep-space capability" if valid else "Interplanetary: —"

	# Warnings / missing / locked calm copy.
	if _lbl_warnings != null:
		if not valid:
			var parts_txt: Array[String] = []
			if missing_summary != "":
				parts_txt.append("missing: %s" % missing_summary)
			_lbl_warnings.text = "Stack incomplete — %s" % ", ".join(PackedStringArray(parts_txt))
			_lbl_warnings.modulate = Color(1.0, 0.78, 0.42)
		elif not bool(design_lock_state.get("selectable", true)):
			var full_locked: bool = bool(design_lock_state.get("has_full_game_locked", false))
			var not_unlocked: bool = bool(design_lock_state.get("has_not_unlocked", false))
			var lock_names := ", ".join(PackedStringArray(locked_parts))
			if full_locked and not not_unlocked:
				_lbl_warnings.text = "Locked in full game: %s" % lock_names
			elif not_unlocked and not full_locked:
				_lbl_warnings.text = "Locked — not unlocked yet: %s. Unlock in the Tech Tree." % lock_names
			else:
				_lbl_warnings.text = "Locked in full game and not unlocked yet: %s" % lock_names
			_lbl_warnings.modulate = Color(0.86, 0.72, 0.52)
		else:
			_lbl_warnings.text = MissionDefsScript.world_cap_text(cap, wi, c, first_deep_name)
			_lbl_warnings.modulate = _world_color(cap)

	if _payload_btn != null:
		_payload_btn.text = "Payload: %s" % payload_label
	if _lbl_stack_hint != null:
		if not valid:
			_lbl_stack_hint.text = "Stack incomplete — missing: %s" % missing_summary
		else:
			_lbl_stack_hint.text = ""

	if _preview != null:
		_preview.set_design(_design)
	if _stack_diagram != null:
		_stack_diagram.set_design(_design, ("missing: " + missing_summary) if not valid else "")
	_sync_palette_visibility()
	_sync_part_buttons()
	if _preview_part_id != "" and _preview_category != "":
		preview_part(_preview_category, _preview_part_id, _ghost_slot, _part_card_visible_for_legacy() and _part_info_card != null and _part_info_card.visible)
	if r14_hangar != null and is_instance_valid(r14_hangar) and visible:
		r14_hangar.schedule_stats()
	if r21_builder != null and is_instance_valid(r21_builder):
		r21_builder.sync_palette()
		r21_builder.refresh_stats()

func _on_world_chip_pressed(world_id: String) -> void:
	select_world(world_id)

func select_world(world_id: String) -> bool:
	if RocketMathScript.world_index(str(world_id)) < 0:
		return false
	if not PlanetCatalogScript.has_planet(str(world_id)):
		return false
	_selected_world_id = str(world_id)
	refresh_stats()
	return true

func _on_payload_toggle_pressed() -> void:
	_payload_kg = 0.0 if _payload_kg > 0.0 else DEFAULT_PAYLOAD_KG
	refresh_stats()

func set_payload_kg(kg: float) -> void:
	_payload_kg = 0.0 if kg <= 0.0 else DEFAULT_PAYLOAD_KG
	refresh_stats()

func get_payload_kg() -> float:
	return _payload_kg

func _on_interplanetary_changed(_index: int) -> void:
	refresh_stats()

# ---------------------------------------------------------------- handlers

func _on_name_changed(new_text: String) -> void:
	if _design == null:
		return
	var was_preset := _is_preset_name(_design.design_name) or (_active_preset_name != "" and not _edited_preset)
	_design.design_name = new_text.strip_edges()
	_dirty = true
	if was_preset:
		_edited_preset = true
		_active_preset_name = ""
		if _lbl_status != null:
			_lbl_status.text = "Edited preset · Custom"
			_lbl_status.modulate = InterfaceStyle.SAND
	if _lbl_preview_info != null:
		var shown_name := _design.design_name if _design.design_name != "" else "Custom Rocket"
		_lbl_preview_info.text = "%s · %.0f m tall · booster %.0f m / ship %.0f m" % [
			shown_name,
			_design.stack_height_m(),
			_design.booster_height_m(),
			_design.ship_height_m(),
		]

func _on_preset_pressed(source_design: RocketDesign, is_saved: bool = false) -> void:
	if source_design == null:
		return
	_design = RocketDesignScript.from_dict(source_design.to_dict())
	_skipped_on_load.clear()
	if is_saved:
		_skipped_on_load = _sanitize_loaded_design(_design)
		_active_preset_name = ""
		_edited_preset = true
	else:
		_active_preset_name = str(_design.design_name)
		_edited_preset = false
	if _line_name != null:
		_line_name.text = _design.design_name
	_dirty = true
	if _lbl_status != null:
		_lbl_status.text = "Loaded '%s'" % _design.design_name
		_lbl_status.modulate = InterfaceStyle.PHOSPHOR
		var pstate: Dictionary = ProgressionScript.design_lock_state(_design)
		if not bool(pstate.get("selectable", true)):
			var suffix := _state_lock_tag(pstate, " · ")
			_lbl_status.text += suffix
			_lbl_status.modulate = InterfaceStyle.CAUTION
		if not _skipped_on_load.is_empty():
			_lbl_status.text += " · Unknown part skipped: %s" % ", ".join(PackedStringArray(_skipped_on_load))
	refresh_stats()

func load_preset(preset_name: String) -> bool:
	var clean := str(preset_name).strip_edges()
	for preset in RocketDesignScript.presets():
		if str(preset.design_name).strip_edges() == clean:
			_on_preset_pressed(preset, false)
			return true
	return false

func load_saved_design(design_name: String) -> bool:
	var clean := str(design_name).strip_edges()
	for raw in SaveStoreScript.design_dicts():
		if str(raw.get("design_name", "")).strip_edges() == clean:
			var d := RocketDesignScript.from_dict(raw)
			_on_preset_pressed(d, true)
			return true
	for preset in RocketDesignScript.presets():
		if str(preset.design_name).strip_edges() == clean:
			_on_preset_pressed(preset, false)
			return true
	return false

func get_saved_design_names() -> Array:
	var names: Array = []
	for raw in SaveStoreScript.design_dicts():
		names.append(str(raw.get("design_name", "")))
	return names

func _sync_name_from_field() -> void:
	if _line_name == null or _design == null:
		return
	var clean := _line_name.text.strip_edges()
	if clean.is_empty():
		clean = "Custom Rocket"
		_line_name.text = clean
	_design.design_name = clean

func save_current_design(new_name: String = "") -> bool:
	if _design == null:
		_design = _make_default_design()
	if new_name.strip_edges() != "" and _line_name != null:
		_line_name.text = new_name.strip_edges()
	_sync_name_from_field()
	if not _design.is_complete():
		if _lbl_status != null:
			_lbl_status.text = "Cannot save — missing: %s." % get_missing_summary()
			_lbl_status.modulate = InterfaceStyle.CAUTION
		return false
	if _is_preset_name(_design.design_name):
		_design.design_name = _unique_custom_name(_design.design_name)
		if _line_name != null:
			_line_name.text = _design.design_name
	var ok := SaveStoreScript.save_design(_design)
	if _lbl_status != null:
		_lbl_status.text = ("Saved '%s'" if ok else "Could not save '%s'") % _design.design_name
		_lbl_status.modulate = InterfaceStyle.PHOSPHOR if ok else InterfaceStyle.ALERT
	if ok:
		_dirty = false
		_active_preset_name = ""
		_edited_preset = true
	_refresh_presets()
	refresh_stats()
	return ok

func _on_save_pressed() -> void:
	if _design == null:
		_design = _make_default_design()
	_sync_name_from_field()
	if not _design.is_complete():
		if _lbl_status != null:
			_lbl_status.text = "Cannot save — missing: %s." % get_missing_summary()
			_lbl_status.modulate = InterfaceStyle.CAUTION
		return
	if _is_preset_name(_design.design_name) or (_active_preset_name != "" and not _edited_preset):
		_design.design_name = _unique_custom_name(_design.design_name if _is_preset_name(_design.design_name) else _active_preset_name)
		if _line_name != null:
			_line_name.text = _design.design_name
		_active_preset_name = ""
		_edited_preset = true
		_dirty = true
	var ok := SaveStoreScript.save_design(_design)
	if _lbl_status != null:
		_lbl_status.text = ("Saved '%s'" if ok else "Could not save '%s'") % _design.design_name
		_lbl_status.modulate = InterfaceStyle.PHOSPHOR if ok else InterfaceStyle.ALERT
	if ok:
		_dirty = false
	_refresh_presets()
	refresh_stats()

func _on_use_pressed() -> void:
	if _design == null:
		_design = _make_default_design()
	_sync_name_from_field()
	if not _design.is_complete():
		if _lbl_status != null:
			_lbl_status.text = "Cannot use — missing: %s." % get_missing_summary()
			_lbl_status.modulate = InterfaceStyle.CAUTION
		return
	var unedited_preset: bool = _active_preset_name != "" and not _edited_preset and _is_preset_name(_active_preset_name)
	if not unedited_preset:
		if _is_preset_name(_design.design_name):
			_design.design_name = _unique_custom_name(_design.design_name)
			if _line_name != null:
				_line_name.text = _design.design_name
		_active_preset_name = ""
		_edited_preset = true
		_dirty = true
		SaveStoreScript.save_design(_design)
	if is_instance_valid(game_manager) and game_manager.has_method("set_rocket_design"):
		game_manager.set_rocket_design(RocketDesignScript.from_dict(_design.to_dict()))
	_dirty = false
	if _lbl_status != null:
		_lbl_status.text = "Using '%s'" % _design.design_name
		_lbl_status.modulate = InterfaceStyle.PHOSPHOR
	visible = false
	_palette_open = false
	_release_input_focus()
	closed.emit()

# ---------------------------------------------------------------- public read API

func get_evaluation() -> Dictionary:
	return _last_eval.duplicate(true)

func get_world_capabilities() -> Dictionary:
	return _world_caps.duplicate(true)

func get_mission_results() -> Array:
	return _mission_rows.duplicate(true)

func get_zone_rects() -> Dictionary:
	return {
		"palette": _palette_panel.get_global_rect() if _palette_panel != null else Rect2(),
		"stack": _stack_panel.get_global_rect() if _stack_panel != null else Rect2(),
		"stats": _stats_panel.get_global_rect() if _stats_panel != null else Rect2(),
	}
