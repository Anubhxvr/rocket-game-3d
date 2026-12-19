extends Control
## Round 22 menu look R3: Tech Tree entry point.
## Keeps the Round 11B public API and signals while the R3 component in
## scripts/ui_kit/aether_tech_tree.gd owns the full-screen pan/zoom view.

const AetherTechTreeScript = preload("res://scripts/ui_kit/aether_tech_tree.gd")

signal closed
signal help_requested

var r22 = null
var r14_art = null
var _panel: Control = null
var _compact: bool = false

func _init() -> void:
	name = "TechTreeUI"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	visible = false

func _get(property: StringName) -> Variant:
	if r22 != null and is_instance_valid(r22):
		var key := str(property)
		if key in ["top_bar", "starfield", "grain", "canvas_view", "canvas_world", "connector", "sheet",
			"thumb_sheet", "lbl_sheet_name", "lbl_sheet_benefit", "lbl_sheet_cost", "lbl_sheet_state",
			"btn_research", "btn_zoom_in", "btn_zoom_out", "btn_fit", "node_buttons", "tier_labels",
			"selected_node_id", "status_text", "compact", "zoom", "pan"]:
			return r22.get(key)
	return null

func ensure_built() -> void:
	if r22 != null and is_instance_valid(r22):
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r22 = AetherTechTreeScript.new()
	r22.name = "AetherTechTree"
	add_child(r22)
	r22.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r22.back_requested.connect(close)
	if not r22.help_requested.is_connected(_on_help):
		r22.help_requested.connect(_on_help)
	_panel = r22.canvas_view

func _on_help() -> void:
	help_requested.emit()

func open() -> void:
	ensure_built()
	visible = true
	r22.open()
	_panel = r22.canvas_view
	apply_layout(get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720))

func close() -> void:
	if not visible:
		return
	visible = false
	if r22 != null and is_instance_valid(r22):
		r22.close()
	closed.emit()

func handle_escape() -> bool:
	if not visible:
		return false
	close()
	return true

func apply_layout(viewport_size: Vector2 = Vector2.ZERO) -> void:
	ensure_built()
	var vp := viewport_size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	_compact = vp.x <= 900.0 or vp.y <= 480.0
	r22.apply_layout(vp)
	_panel = r22.canvas_view

func rebuild() -> void:
	ensure_built()
	r22.rebuild()
	_panel = r22.canvas_view

func get_node_button(node_id: String) -> Button:
	return r22.get_node_button(node_id) if r22 != null and is_instance_valid(r22) else null

func press_node(node_id: String) -> void:
	ensure_built()
	r22.press_node(node_id)

func get_status_text() -> String:
	return r22.get_status_text() if r22 != null and is_instance_valid(r22) else ""

func get_xp_text() -> String:
	return r22.get_xp_text() if r22 != null and is_instance_valid(r22) else ""
