extends RefCounted
## Round 11 GhostService: one place that creates, snaps and colors the placement
## ghost. It does not know whether a part came from a preset or the palette.
## Pure planning helpers are headless-testable; GhostOverlay is the visual
## child on the stack builder rocket (alpha visual, no scripts or collisions).

const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")

const SOLAR := Color(1.0, 0.705882, 0.329412, 1.0)
const PHOSPHOR := Color(0.454902, 0.878431, 0.658824, 1.0)
const ALERT := Color(1.0, 0.360784, 0.360784, 1.0)

const SLOT_BY_CATEGORY := {
	"booster_engine": "booster_engine",
	"booster_tank": "booster_tank",
	"ship_engine": "ship_engine",
	"ship_tank": "ship_tank",
	"nose": "nose",
	"fins": "fins",
	"livery": "livery",
}
const BUILD_ORDER := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]
const STAGE_BY_SLOT := {
	"booster_engine": 1,
	"booster_tank": 1,
	"ship_engine": 2,
	"ship_tank": 2,
	"nose": 2,
	"fins": 1,
	"livery": 0,
}
const PARENT_BY_SLOT := {
	"booster_engine": "booster_tank",
	"booster_tank": "booster_root",
	"ship_engine": "ship_tank",
	"ship_tank": "booster_top",
	"nose": "ship_root",
	"fins": "booster_tank",
	"livery": "all",
}

const GHOST_ALBEDO := Color(1.0, 0.705882, 0.329412, 0.45)
const GHOST_ALPHA := 0.45
const GHOST_EMISSION_COLOR := Color(1.0, 0.705882, 0.329412, 1.0)
const GHOST_EMISSION_ENERGY := 0.6
const GHOST_RIM_ENERGY := 0.6
const GHOST_SHADOWS_OFF := true

static func slot_for_category(category: String) -> String:
	return str(SLOT_BY_CATEGORY.get(category, ""))

static func stage_for_slot(slot_category: String) -> int:
	return int(STAGE_BY_SLOT.get(slot_category, 0))

static func parent_for_slot(slot_category: String) -> String:
	return str(PARENT_BY_SLOT.get(slot_category, ""))

static func next_free_slot(design) -> String:
	if design == null:
		return str(BUILD_ORDER[0])
	for slot in BUILD_ORDER:
		if str(design.get_slot_id(str(slot))) == "":
			return str(slot)
	return ""

static func next_free_slot_after(design, after_slot: String) -> String:
	if design == null:
		return ""
	var start := BUILD_ORDER.find(after_slot)
	if start < 0:
		return next_free_slot(design)
	var n := BUILD_ORDER.size()
	for step in range(1, n):
		var slot := str(BUILD_ORDER[(start + step) % n])
		if str(design.get_slot_id(slot)) == "":
			return slot
	return ""

static func next_slot_in_order(after_slot: String) -> String:
	var idx := BUILD_ORDER.find(after_slot)
	if idx < 0:
		return str(BUILD_ORDER[0])
	return str(BUILD_ORDER[(idx + 1) % BUILD_ORDER.size()])

static func snap_slot(design, category: String, part_id: String, preferred_slot: String = "") -> String:
	if preferred_slot != "":
		return preferred_slot
	var own := slot_for_category(category)
	if own != "":
		return own
	return next_free_slot(design)

static func can_place(design, category: String, part_id: String, slot_category: String) -> bool:
	if design == null:
		return false
	if not SLOT_BY_CATEGORY.has(category):
		return false
	if slot_category == "" or not BUILD_ORDER.has(slot_category):
		return false
	# Part category must match the target slot node.
	if slot_for_category(category) != slot_category:
		return false
	if PartCatalogScript.get_part(category, part_id).is_empty():
		return false
	if not EntitlementsScript.is_part_unlocked(part_id):
		return false
	return true

static func reason_for(design, category: String, part_id: String, slot_category: String) -> String:
	if design == null:
		return "No design"
	if not SLOT_BY_CATEGORY.has(category):
		return "Unknown category"
	if slot_category == "" or not BUILD_ORDER.has(slot_category):
		return "No attach node"
	if slot_for_category(category) != slot_category:
		return "Wrong slot for this part"
	if PartCatalogScript.get_part(category, part_id).is_empty():
		return "Unknown part"
	if not EntitlementsScript.is_part_unlocked(part_id):
		return "Locked in full game"
	return ""

## Returns {slot, valid, color, reason, stage, parent, next_free}.
static func ghost_state(design, category: String, part_id: String, preferred_slot: String = "") -> Dictionary:
	var slot := snap_slot(design, category, part_id, preferred_slot)
	var valid := can_place(design, category, part_id, slot)
	var color := SOLAR if valid else ALERT
	return {
		"slot": slot,
		"valid": valid,
		"color": color,
		"reason": "" if valid else reason_for(design, category, part_id, slot),
		"stage": stage_for_slot(slot),
		"parent": parent_for_slot(slot),
		"next_free": next_free_slot(design),
		"next_after": next_free_slot_after(design, slot),
	}

## First valid parent attach node in build order for a part category.
static func first_valid_slot(design, category: String, part_id: String) -> Dictionary:
	var own := slot_for_category(category)
	return ghost_state(design, category, part_id, own)

## Drains consecutive placement requests into the right slot nodes.
## Returns the placed slot per entry ("" when invalid).
static func plan_consecutive(design, placements: Array) -> Array:
	var out: Array = []
	for item in placements:
		if not (item is Dictionary):
			out.append("")
			continue
		var category := str((item as Dictionary).get("category", ""))
		var part_id := str((item as Dictionary).get("part_id", ""))
		var slot := str((item as Dictionary).get("slot", ""))
		if slot == "":
			slot = slot_for_category(category)
		if can_place(design, category, part_id, slot):
			design.set_slot_id(slot, part_id)
			out.append(slot)
		else:
			out.append("")
	return out

## Visual ghost child on the stack builder preview. It draws the part's
## thumbnail as an alpha solar hologram with a rim and connector line; it has
## no physics, no collisions and no script processing.
class GhostOverlay extends Control:
	const C_SOLAR := Color(1.0, 0.705882, 0.329412, 1.0)
	const C_ALERT := Color(1.0, 0.360784, 0.360784, 1.0)
	const C_STAGE_BY_SLOT := {
		"booster_engine": 1, "booster_tank": 1, "ship_engine": 2,
		"ship_tank": 2, "nose": 2, "fins": 1, "livery": 0,
	}
	var part_id: String = ""
	var slot_category: String = ""
	var valid: bool = true
	var stage: int = 0
	var connector_target: Vector2 = Vector2.ZERO
	var has_connector_target: bool = false
	var texture: Texture2D = null
	var albedo: Color = Color(1.0, 0.705882, 0.329412, 0.45)
	var emission_color: Color = Color(1.0, 0.705882, 0.329412, 1.0)
	var emission_energy: float = 0.6
	var rim_energy: float = 0.6
	var shadows_off: bool = true
	var script_processing: bool = false
	var has_collisions: bool = false
	var has_physics: bool = false
	var rim_color: Color = Color(1.0, 0.705882, 0.329412, 1.0)
	var pulse: float = 0.0

	func _init() -> void:
		name = "Ghost"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		set_process(false)

	func configure(part: String, slot_cat: String, is_valid: bool, tex: Texture2D, stage_num: int = -1) -> void:
		part_id = part
		slot_category = slot_cat
		valid = is_valid
		texture = tex
		stage = stage_num if stage_num >= 0 else int(C_STAGE_BY_SLOT.get(slot_cat, 0))
		rim_color = C_SOLAR if valid else C_ALERT
		visible = part != ""
		queue_redraw()

	func clear_ghost() -> void:
		part_id = ""
		slot_category = ""
		texture = null
		visible = false
		queue_redraw()

	func get_rim_color() -> Color:
		return rim_color

	func get_visual_center() -> Vector2:
		return size * Vector2(0.5, 0.42)

	func _draw() -> void:
		if part_id == "" or size.x < 4.0 or size.y < 4.0:
			return
		# Connector highlight from the ghost to the parent attach node.
		var c := get_visual_center()
		if has_connector_target:
			draw_line(c, connector_target, Color(rim_color.r, rim_color.g, rim_color.b, 0.45), 1.2, true)
			draw_circle(connector_target, 3.0, Color(rim_color.r, rim_color.g, rim_color.b, 0.8))
		var box := minf(minf(size.x, size.y) * 0.46, 86.0)
		var rect := Rect2(c - Vector2(box, box) * 0.5, Vector2(box, box))
		# Soft pad.
		draw_circle(c, box * 0.62, Color(0.04, 0.037, 0.033, 0.55))
		# Alpha solar hologram using the same pre-rendered visual as the thumbnail.
		if texture != null:
			var tint := Color(albedo.r * 1.35, albedo.g * 1.35, albedo.b * 1.35, albedo.a)
			draw_texture_rect(texture, rect, false, tint)
		else:
			draw_rect(rect, Color(albedo.r, albedo.g, albedo.b, 0.45), true)
		# Emission-style rim (0.6 energy look), no shadow.
		var rim := Color(rim_color.r, rim_color.g, rim_color.b, 0.78)
		var rim_rect := rect.grow(2.0)
		draw_rect(rim_rect, rim, false, 2.0)
		# Stage number badge on the ghost.
		if stage > 0:
			var badge_c := rect.position + Vector2(rect.size.x - 2.0, 2.0)
			draw_circle(badge_c, 10.0, Color(0.06, 0.055, 0.05, 0.95))
			draw_arc(badge_c, 10.0, 0.0, TAU, 20, rim, 1.5, true)
			var font: Font = ThemeDB.fallback_font
			var txt := str(stage)
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			draw_string(font, badge_c + Vector2(-tw * 0.5, 3.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.956863, 0.933333, 0.894118, 1.0))
		# Validity mark: check for valid, cross for invalid.
		var mark_c := rect.position + Vector2(2.0, 2.0)
		draw_circle(mark_c, 8.0, Color(0.06, 0.055, 0.05, 0.95))
		draw_arc(mark_c, 8.0, 0.0, TAU, 16, rim, 1.5, true)
		if valid:
			draw_polyline(PackedVector2Array([mark_c + Vector2(-3.5, 0.0), mark_c + Vector2(-1.0, 2.6), mark_c + Vector2(3.8, -2.8)]), rim, 1.6, true)
		else:
			draw_line(mark_c + Vector2(-3.0, -3.0), mark_c + Vector2(3.0, 3.0), rim, 1.6, true)
			draw_line(mark_c + Vector2(3.0, -3.0), mark_c + Vector2(-3.0, 3.0), rim, 1.6, true)
