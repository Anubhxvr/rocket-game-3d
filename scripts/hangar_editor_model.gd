class_name HangarEditorModel
extends RefCounted
## Round 28 pure hangar-editor logic: catalog families, tank finishes, snap
## hysteresis, coaxial slot placement, variant swaps, specs, undo and save data.
## It never changes RocketMath, PartCatalog or flight numbers.

const DesignScript = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")

const ATTRACT_PX := 80.0
const RELEASE_PX := 136.0
const SWITCH_RATIO := 0.75
const SWITCH_FRAMES := 3
const SAFE_H := 390.0
const MAX_DIAMETER_FRAC := 0.75
const LONG_PRESS_MS := 450

## Round 32 touch constants. Gesture math lives here so the editor and tests
## share one source of truth. Sizes are in logical pixels (844x390 phone base).
const TOUCH_SLOP_PX := 10.0
const TARGET_MIN_PX := 44.0
const PART_ROW_MIN_H := 88.0
const ORBIT_RAD_PER_PX := 0.006
const CAMERA_YAW_LIMIT := 1.22
const CAMERA_PITCH_MIN := -0.45
const CAMERA_PITCH_MAX := 0.80
const CAMERA_ZOOM_MIN := 0.55
const CAMERA_ZOOM_MAX := 1.8
const SOCKET_ORDER := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]
## Exact gesture map (README and the Advanced help row use the same text).
const GESTURE_MAP := [
	{"input": "1 finger on a part", "action": "Drag the part onto the rocket"},
	{"input": "1 finger on empty space", "action": "Turn the view"},
	{"input": "2 fingers on empty space", "action": "Pinch to zoom"},
	{"input": "Tap a placed part", "action": "Options"},
	{"input": "Tap the same part again", "action": "Specs"},
	{"input": "Hold a placed part 450 ms", "action": "Specs"},
	{"input": "Second finger during a part drag", "action": "Ignored, drag keeps going"},
	{"input": "Drop on empty space, the panel or off screen", "action": "Cancel, no change"},
]

const FINISHES := [
	{"id": "polar_white", "name": "Polar White", "base_color": "ECEDEF", "band_color": "ECEDEF", "band_mode": 0, "metallic": 0.15, "roughness": 0.42},
	{"id": "flight_grey", "name": "Flight Grey", "base_color": "B9BEC4", "band_color": "B9BEC4", "band_mode": 0, "metallic": 0.35, "roughness": 0.38},
	{"id": "carbon_black", "name": "Carbon Black", "base_color": "23262B", "band_color": "23262B", "band_mode": 0, "metallic": 0.25, "roughness": 0.34},
	{"id": "roll_pattern", "name": "Roll Pattern", "base_color": "ECEDEF", "band_color": "1B1D21", "band_mode": 1, "metallic": 0.2, "roughness": 0.4},
	{"id": "insulation_orange", "name": "Insulation Orange", "base_color": "D9621F", "band_color": "D9621F", "band_mode": 0, "metallic": 0.08, "roughness": 0.58},
	{"id": "brushed_steel", "name": "Brushed Steel", "base_color": "8D949C", "band_color": "8D949C", "band_mode": 0, "metallic": 0.8, "roughness": 0.3},
	{"id": "bare_aluminium", "name": "Bare Aluminium", "base_color": "C9CDD2", "band_color": "C9CDD2", "band_mode": 0, "metallic": 0.9, "roughness": 0.22},
	{"id": "gunmetal", "name": "Gunmetal", "base_color": "4A4F57", "band_color": "4A4F57", "band_mode": 0, "metallic": 0.72, "roughness": 0.3},
	{"id": "gold_foil", "name": "Gold Foil", "base_color": "C9972E", "band_color": "C9972E", "band_mode": 0, "metallic": 0.86, "roughness": 0.24},
	{"id": "checker_band", "name": "Checker Band", "base_color": "ECEDEF", "band_color": "1B1D21", "band_mode": 2, "metallic": 0.2, "roughness": 0.4},
]
const DEFAULT_FINISH := "polar_white"

const CHIPS := [
	{"id": "engines", "label": "Engines", "families": ["booster_engine", "ship_engine"]},
	{"id": "tanks", "label": "Tanks", "families": ["booster_tank", "ship_tank"]},
	{"id": "boosters", "label": "Boosters", "families": ["booster_engine", "booster_tank"]},
	{"id": "utility", "label": "Utility", "families": ["nose", "fins"]},
]

const TANK_ROLE := Color("A7B4C4")
const HANGAR_ORANGE := Color("FF8A3D")
const HANGAR_BLUE := Color("6FB8FF")
const HANGAR_GREEN := Color("5EE6A0")

const FAMILIES := {
	"booster_engine": {"category": "booster_engine", "name": "Booster Engine", "role": "SEA-LEVEL LIFTER", "short_role": "SEA-LEVEL", "color": HANGAR_ORANGE, "slot": "booster_engine", "kind": "engine"},
	"ship_engine": {"category": "ship_engine", "name": "Ship Engine", "role": "VACUUM ENGINE", "short_role": "VACUUM", "color": HANGAR_BLUE, "slot": "ship_engine", "kind": "engine"},
	"booster_tank": {"category": "booster_tank", "name": "Booster Tank", "role": "FIRST-STAGE TANK", "short_role": "STAGE 1 TANK", "color": TANK_ROLE, "slot": "booster_tank", "kind": "tank"},
	"ship_tank": {"category": "ship_tank", "name": "Ship Tank", "role": "UPPER-STAGE TANK", "short_role": "STAGE 2 TANK", "color": TANK_ROLE, "slot": "ship_tank", "kind": "tank"},
	"nose": {"category": "nose", "name": "Nose Cone", "role": "NOSE SHAPE", "short_role": "NOSE", "color": TANK_ROLE, "slot": "nose", "kind": "utility"},
	"fins": {"category": "fins", "name": "Fins", "role": "CONTROL SURFACE", "short_role": "FINS", "color": HANGAR_GREEN, "slot": "fins", "kind": "utility"},
}

## Round 38 stacking rules. A dragged part may use its own socket, or the
## socket of the part it legally sits on/under. Stages never cross: booster
## parts use only booster sockets, ship parts use only ship sockets. This
## table is the only snap legality rule.
const PART_STAGE := {
	"booster_engine": 0, "booster_tank": 0, "fins": 0,
	"ship_engine": 1, "ship_tank": 1, "nose": 1,
}
const SOCKET_STAGE := {
	"booster_engine": 0, "booster_tank": 0, "fins": 0,
	"ship_engine": 1, "ship_tank": 1, "nose": 1,
}
const SOCKET_HOSTS := {
	"booster_engine": ["booster_engine", "booster_tank"],
	"booster_tank": ["booster_engine", "booster_tank"],
	"fins": ["booster_tank", "fins"],
	"ship_engine": ["ship_engine", "ship_tank"],
	"ship_tank": ["ship_engine", "ship_tank"],
	"nose": ["ship_tank", "nose"],
}

var design: RocketDesign = null
var undo_stack: Array = []
var undo_labels: Array = []
var selected_slot: String = ""
var options_family: String = ""
var active_chip: String = "engines"
var selected_finish: String = DEFAULT_FINISH
var last_place: Dictionary = {}

func _init(p_design = null) -> void:
	design = DesignScript.from_dict((p_design.to_dict() if p_design != null and p_design.has_method("to_dict") else {}))
	if design.to_dict().is_empty():
		design = DesignScript.default_design()

static func finish_by_id(id: String) -> Dictionary:
	for f in FINISHES:
		if str(f.get("id", "")) == id:
			return (f as Dictionary).duplicate(true)
	return (FINISHES[0] as Dictionary).duplicate(true)

static func finish_ids() -> Array:
	var out: Array = []
	for f in FINISHES:
		out.append(str(f.get("id", "")))
	return out

static func sanitize_finish(id: String) -> String:
	var clean := str(id).strip_edges().to_lower()
	return clean if finish_ids().has(clean) else DEFAULT_FINISH

static func parts_for_family(family: String) -> Array:
	if not FAMILIES.has(family):
		return []
	return Catalog.get_parts(str((FAMILIES[family] as Dictionary).get("category", "")))

static func families_for_chip(chip_id: String) -> Array:
	for chip in CHIPS:
		if str((chip as Dictionary).get("id", "")) == chip_id:
			return (chip as Dictionary).get("families", []).duplicate()
	return ["booster_engine", "ship_engine"]

static func role_color(family: String) -> Color:
	return (FAMILIES.get(family, {}) as Dictionary).get("color", TANK_ROLE)

static func attract_world_radius(px: float, camera_distance: float, viewport_h: float, rocket_diameter: float) -> float:
	if viewport_h <= 0.0:
		return 0.0
	return minf(px * maxf(0.0, camera_distance) / viewport_h, MAX_DIAMETER_FRAC * maxf(0.0, rocket_diameter))

## Hysteresis step. Returns {index, frames, action}. 80 px attracts, 136 px
## releases, another node must be 25% closer for 3 frames before it takes over.
static func snap_step(candidates: Array, pointer: Vector2, active_index: int = -1, closer_frames: int = 0) -> Dictionary:
	var n := candidates.size()
	if n == 0:
		return {"index": -1, "frames": 0, "action": "none"}
	var dists: Array = []
	var nearest := -1
	var nearest_d := INF
	for i in n:
		var c: Vector2 = candidates[i]
		var d := pointer.distance_to(c)
		dists.append(d)
		if d < nearest_d:
			nearest_d = d
			nearest = i
	if active_index < 0 or active_index >= n:
		if nearest_d <= ATTRACT_PX:
			return {"index": nearest, "frames": 0, "action": "attract"}
		return {"index": -1, "frames": 0, "action": "none"}
	var active_d: float = float(dists[active_index])
	if active_d > RELEASE_PX:
		if nearest_d <= ATTRACT_PX and nearest != active_index:
			return {"index": nearest, "frames": 0, "action": "release_to_new"}
		return {"index": -1, "frames": 0, "action": "release"}
	if nearest != active_index and nearest_d < active_d * SWITCH_RATIO:
		var f := closer_frames + 1
		if f >= SWITCH_FRAMES:
			return {"index": nearest, "frames": 0, "action": "switch"}
		return {"index": active_index, "frames": f, "action": "hold"}
	return {"index": active_index, "frames": 0, "action": "hold"}

static func ray_plane_point(camera_pos: Vector3, ray_dir: Vector3, plane_z: float) -> Vector3:
	if absf(ray_dir.z) < 0.00001:
		return Vector3.ZERO
	var t := (plane_z - camera_pos.z) / ray_dir.z
	return camera_pos + ray_dir * t

## Round 32 touch gesture helpers (pure math, no nodes).
static func touch_past_slop(down_pos: Vector2, pos: Vector2, slop_px: float = TOUCH_SLOP_PX) -> bool:
	return down_pos.distance_to(pos) > slop_px

static func camera_allowed(drag_active: bool) -> bool:
	return not drag_active

## Orbit from one-finger drag in pixels. Returns Vector2(yaw, pitch) clamped.
static func orbit_after(yaw: float, pitch: float, delta_px: Vector2) -> Vector2:
	return Vector2(
		clampf(yaw + delta_px.x * ORBIT_RAD_PER_PX, -CAMERA_YAW_LIMIT, CAMERA_YAW_LIMIT),
		clampf(pitch + delta_px.y * ORBIT_RAD_PER_PX, CAMERA_PITCH_MIN, CAMERA_PITCH_MAX))

## Two-finger pinch: distance ratio. Above 1 means fingers spread (zoom in).
static func pinch_zoom_factor(prev_dist: float, cur_dist: float) -> float:
	if prev_dist <= 0.001 or cur_dist <= 0.001:
		return 1.0
	return clampf(cur_dist / prev_dist, 0.5, 2.0)

## Camera distance scale (1.0 = framed). Factor above 1 moves away.
static func zoom_after(zoom: float, factor: float) -> float:
	return clampf(zoom * factor, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)

static func gesture_map_line() -> String:
	var parts: Array = []
	for row in GESTURE_MAP:
		parts.append("%s: %s" % [str((row as Dictionary).get("input", "")), str((row as Dictionary).get("action", ""))])
	return " · ".join(parts)

static func socket_number(slot: String) -> int:
	return SOCKET_ORDER.find(slot) + 1

static func part_stage(family: String) -> int:
	return int(PART_STAGE.get(family, -1))

static func socket_stage(slot: String) -> int:
	return int(SOCKET_STAGE.get(slot, -1))

## The one legality rule for snapping a dragged part family to a socket.
## First-stage parts never cross onto ship sockets and ship parts never cross
## onto first-stage sockets. Within one stage only the table above applies.
static func can_place_on_socket(family: String, socket: String) -> bool:
	if not FAMILIES.has(family) or not SOCKET_ORDER.has(socket):
		return false
	if family == socket:
		return true
	if part_stage(family) < 0 or part_stage(family) != socket_stage(socket):
		return false
	return (SOCKET_HOSTS.get(family, []) as Array).has(socket)

## Every socket a dragged family can legally use, in canonical socket order.
static func legal_snap_slots(family: String) -> Array:
	var out: Array = []
	for slot in SOCKET_ORDER:
		if can_place_on_socket(family, str(slot)):
			out.append(str(slot))
	return out

## The slot that receives the dragged part after a legal socket snap. Each
## family owns one design slot; a cross-kind snap still fills the dragged
## part's own slot, so it never replaces the host part.
static func placement_slot(family: String, socket: String) -> String:
	if not can_place_on_socket(family, socket):
		return ""
	return family

static func socket_numbers_text() -> String:
	var out: Array = []
	for i in SOCKET_ORDER.size():
		var slot := str(SOCKET_ORDER[i])
		out.append("%d %s" % [i + 1, str((FAMILIES.get(slot, {}) as Dictionary).get("name", slot))])
	return " · ".join(out)

func snapshot() -> Dictionary:
	return design.to_dict().duplicate(true)

func push_undo(label: String = "") -> void:
	undo_stack.append(snapshot())
	undo_labels.append(label if label != "" else "Edit")
	if undo_stack.size() > 40:
		undo_stack.pop_front()
		undo_labels.pop_front()

func undo() -> bool:
	if undo_stack.is_empty():
		return false
	design = DesignScript.from_dict(undo_stack.pop_back())
	if not undo_labels.is_empty():
		undo_labels.pop_back()
	selected_slot = ""
	options_family = ""
	return true

## Round 32 Advanced undo history row: newest first, plain text.
func undo_history() -> Array:
	var out: Array = []
	for i in range(undo_labels.size() - 1, -1, -1):
		out.append(str(undo_labels[i]))
	return out

func undo_summary(limit: int = 3) -> String:
	if undo_labels.is_empty():
		return "No undo steps"
	var hist := undo_history()
	var shown: Array = []
	for i in mini(limit, hist.size()):
		shown.append(str(hist[i]))
	var tail := "" if hist.size() <= limit else " +%d more" % (hist.size() - limit)
	return "%d steps: %s%s" % [hist.size(), " · ".join(shown), tail]

func can_undo() -> bool:
	return not undo_stack.is_empty()

func selected_part_name() -> String:
	if selected_slot == "":
		return ""
	var category := _slot_category(selected_slot)
	var part := Catalog.get_part(category, design.get_slot_id((FAMILIES[selected_slot] as Dictionary).get("category", selected_slot)))
	return str(part.get("name", ""))

func _slot_category(slot: String) -> String:
	if FAMILIES.has(slot):
		return str((FAMILIES[slot] as Dictionary).get("category", ""))
	return ""

func _slot_from_category(category: String) -> String:
	for key in FAMILIES.keys():
		if str((FAMILIES[key] as Dictionary).get("category", "")) == category:
			return key
	return ""

## Place a catalog part from a family into its matching coaxial slot.
func place(family: String, part_id: String = "") -> Dictionary:
	if not FAMILIES.has(family):
		return {"ok": false, "reason": "Unknown part family"}
	var category := _slot_category(family)
	var pid := part_id if part_id != "" else Catalog.get_default_id(category)
	if Catalog.get_part(category, pid).is_empty():
		return {"ok": false, "reason": "Unknown part"}
	var slot := _slot_from_category(category)
	if design.get_slot_id(slot) == pid:
		last_place = {"ok": true, "slot": slot, "changed": false}
		return last_place
	push_undo("Placed " + str(Catalog.get_part(category, pid).get("name", "part")))
	design.set_slot_id(slot, pid)
	selected_slot = slot
	last_place = {"ok": true, "slot": slot, "changed": true, "family": family, "part_id": pid}
	return last_place

## Place a specific catalog part into a snapped coaxial slot. The slot decides
## the stage; the part must belong to that slot's category.
func place_at_slot(slot: String, part_id: String) -> Dictionary:
	if not FAMILIES.has(slot):
		return {"ok": false, "reason": "Unknown attach point"}
	var category := _slot_category(slot)
	if Catalog.get_part(category, part_id).is_empty():
		return {"ok": false, "reason": "Part does not fit this attach point"}
	if design.get_slot_id(slot) == part_id:
		last_place = {"ok": true, "slot": slot, "changed": false}
		return last_place
	push_undo("Placed " + str(Catalog.get_part(category, part_id).get("name", "part")))
	design.set_slot_id(slot, part_id)
	selected_slot = slot
	last_place = {"ok": true, "slot": slot, "changed": true, "part_id": part_id}
	return last_place

## Variant swap in the options sheet. Same slot, one undo step, no new stats.
func swap_variant(family: String, part_id: String) -> Dictionary:
	if not FAMILIES.has(family):
		return {"ok": false, "reason": "Unknown part family"}
	var category := _slot_category(family)
	if Catalog.get_part(category, part_id).is_empty():
		return {"ok": false, "reason": "Unknown part"}
	var slot := _slot_from_category(category)
	if design.get_slot_id(slot) == part_id:
		return {"ok": true, "slot": slot, "changed": false}
	push_undo("Swapped " + str(Catalog.get_part(category, part_id).get("name", "part")))
	design.set_slot_id(slot, part_id)
	selected_slot = slot
	return {"ok": true, "slot": slot, "changed": true, "part_id": part_id}

func variant_delta(family: String, part_id: String) -> String:
	if not FAMILIES.has(family):
		return ""
	var category := _slot_category(family)
	var part := Catalog.get_part(category, part_id)
	if part.is_empty():
		return ""
	if category.ends_with("tank"):
		var cur := Catalog.get_part(category, design.get_slot_id(_slot_from_category(category)))
		var df := (float(part.get("propellant_kg", 0.0)) - float(cur.get("propellant_kg", 0.0))) / 1000.0
		if absf(df) < 0.05:
			return "Same fuel load"
		return "%+.0f t fuel" % df
	if category.ends_with("engine"):
		var cur_e := Catalog.get_part(category, design.get_slot_id(_slot_from_category(category)))
		var dt := (float(part.get("thrust_n", 0.0)) - float(cur_e.get("thrust_n", 0.0))) / 1.0e6
		var di := _isp_main(part) - _isp_main(cur_e)
		return "%+.1f MN thrust, %+.0f s efficiency" % [dt, di]
	return "%.1f t dry" % (float(part.get("mass_kg", 0.0)) / 1000.0)

func variant_delta_plain(family: String, part_id: String) -> String:
	if not FAMILIES.has(family):
		return ""
	var category := _slot_category(family)
	var part := Catalog.get_part(category, part_id)
	var cur := Catalog.get_part(category, design.get_slot_id(_slot_from_category(category)))
	if part.is_empty() or cur.is_empty():
		return ""
	if category.ends_with("tank"):
		var df := (float(part.get("propellant_kg", 0.0)) - float(cur.get("propellant_kg", 0.0))) / 1000.0
		if absf(df) < 0.05:
			return "Same fuel load"
		return "More fuel" if df > 0.0 else "Less fuel"
	if category.ends_with("engine"):
		var dt := float(part.get("thrust_n", 0.0)) - float(cur.get("thrust_n", 0.0))
		var di := _isp_main(part) - _isp_main(cur)
		var thrust_word := "More thrust" if dt > 100.0 else ("Less thrust" if dt < -100.0 else "Same thrust")
		var fuel_word := "uses less fuel" if di > 0.5 else ("uses more fuel" if di < -0.5 else "same fuel use")
		return thrust_word + ", " + fuel_word
	var dm := float(part.get("mass_kg", 0.0)) - float(cur.get("mass_kg", 0.0))
	if absf(dm) < 10.0:
		return "Same dry mass"
	return "Lighter" if dm < 0.0 else "Heavier"

static func _isp_main(part: Dictionary) -> float:
	return float(part.get("isp_vac_s", part.get("isp_s", 0.0)))

static func _isp_sl(part: Dictionary) -> float:
	return float(part.get("isp_sl_s", part.get("isp_s", 0.0)))

func finish_for_slot(slot: String) -> String:
	if slot == "booster_tank":
		return sanitize_finish(design.get("booster_finish"))
	if slot == "ship_tank":
		return sanitize_finish(design.get("ship_finish"))
	return ""

func set_tank_finish(slot: String, finish_id: String) -> bool:
	if slot != "booster_tank" and slot != "ship_tank":
		return false
	var clean := sanitize_finish(finish_id)
	var field := "booster_finish" if slot == "booster_tank" else "ship_finish"
	if str(design.get(field)) == clean:
		return false
	push_undo("Finish " + str(finish_by_id(clean).get("name", clean)))
	design.set(field, clean)
	selected_finish = clean
	selected_slot = slot
	return true

func is_tank_selected() -> bool:
	return selected_slot == "booster_tank" or selected_slot == "ship_tank"

## Specs card numbers use PartCatalog + RocketDesign only (same values as flight).
func specs_for_selected() -> Dictionary:
	if selected_slot == "":
		return {}
	var category := _slot_category(selected_slot)
	var part := Catalog.get_part(category, design.get_slot_id(selected_slot))
	if part.is_empty():
		return {}
	var dry_kg := float(design.stack_dry_mass_kg())
	var wet_kg := float(design.stack_wet_mass_kg())
	var out := {
		"title": str(part.get("name", "Part")),
		"role": str((FAMILIES[selected_slot] as Dictionary).get("role", "")),
		"dry_mass_t": float(part.get("mass_kg", 0.0)) / 1000.0,
		"wet_mass_t": (float(part.get("mass_kg", 0.0)) + float(part.get("propellant_kg", 0.0))) / 1000.0,
		"thrust_mn": float(part.get("thrust_n", 0.0)) / 1.0e6,
		"isp_s": _isp_main(part),
		"isp_sl_s": _isp_sl(part),
		"throttle_min": float(part.get("throttle_min", 0.03)),
		"descent_area_factor": float(part.get("descent_area_factor", 1.0)),
		"propellant_t": float(part.get("propellant_kg", 0.0)) / 1000.0,
		"stack_dry_t": dry_kg / 1000.0,
		"stack_wet_t": wet_kg / 1000.0,
		"hint": "",
	}
	if category.ends_with("engine"):
		var engine_thrust := float(part.get("thrust_n", 0.0))
		var booster_engine := Catalog.get_part("booster_engine", design.booster_engine_id)
		var lift_thrust := engine_thrust if selected_slot == "booster_engine" else float(booster_engine.get("thrust_n", 0.0))
		var twr := lift_thrust / maxf(1.0, wet_kg * 9.80665)
		out["hint"] = "Lifts the full stack at TWR %.2f on Earth." % twr
	elif category.ends_with("tank"):
		var total := design.stack_propellant_kg() / 1000.0
		out["hint"] = "Full stack holds %s t of propellant." % _fmt_thousands(total)
	else:
		out["hint"] = "Adds %.1f t dry mass to the stack." % (float(part.get("mass_kg", 0.0)) / 1000.0)
	return out

func _fmt_thousands(v: float) -> String:
	var s := str(int(round(v)))
	var out := ""
	var n := s.length()
	for i in n:
		if i > 0 and (n - i) % 3 == 0:
			out += ","
		out += s[i]
	return out

func remove_selected() -> bool:
	if selected_slot == "":
		return false
	var current := design.get_slot_id(selected_slot)
	if current == "":
		return false
	push_undo("Removed " + str(selected_part_name() if selected_part_name() != "" else "part"))
	design.set_slot_id(selected_slot, "")
	options_family = ""
	return true
