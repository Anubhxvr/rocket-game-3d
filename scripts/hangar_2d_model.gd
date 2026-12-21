extends RefCounted
## Round 48: pure 2D hangar state over the existing RocketDesign, PartCatalog,
## LaunchPlan and RocketMath. No scene nodes and no new flight numbers.
## The four visible slots edit the lifting engine, lifting tank, nose and fins.
## The existing upper-stage fields stay in the same save format and work as before.

const DesignScript = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const LaunchPlan = preload("res://scripts/launch_plan.gd")
const RocketMath = preload("res://scripts/rocket_math.gd")
const PlanetCatalog = preload("res://scripts/planet_catalog.gd")

const TARGET_IDS := ["earth", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]
const REQUIRED_SLOTS := ["engine", "tank", "nose"]
const SLOT_ORDER := ["engine", "tank", "nose", "fins"]
const SLOT_LABEL := {"engine": "Engine", "tank": "Tank", "nose": "Nose", "fins": "Fins"}
const SLOT_HEADER := {"engine": "ENGINE PARTS", "tank": "TANK PARTS", "nose": "NOSE PARTS", "fins": "FIN PARTS"}
const SLOT_FIELD := {"engine": "booster_engine_id", "tank": "booster_tank_id", "nose": "nose_id", "fins": "fins_id"}
const SLOT_CATEGORY := {"engine": "booster_engine", "tank": "booster_tank", "nose": "nose", "fins": "fins"}
const CARD_IDS := {
	"engine": ["raptor_cluster", "merlin_heavy", "titan_cluster", "jupiter_array"],
	"tank": ["scout_400", "standard_850", "heavy_1300", "orbital_1800"],
	"nose": ["starship_nose", "needle_nose", "cargo_blunt", "orbital_cap"],
	"fins": ["grid_fins", "delta_fins", "heavy_fins", "stub_fins"],
}
const DEFAULT_ID := {"engine": "raptor_cluster", "tank": "standard_850", "nose": "starship_nose", "fins": "grid_fins"}
const SHIP_ENGINE_DEFAULT := "vacuum_9"
const SHIP_TANK_DEFAULT := "standard_300"
const DESIGN_NAME := "My Rocket"
const MAX_UNDO := 10
const TWR_MIN := 1.0

var design = null
var target_id: String = "earth"
var selected_slot: String = "engine"
var layer: String = "" # "", target, repair, flight_check
var undo_stack: Array = []
var hint_visible: bool = true
var _built_once: bool = false
var _before_install: Dictionary = {}
var _check_design: Dictionary = {}

func _init(p_design = null, p_target: String = "earth") -> void:
	design = _copy_design(p_design) if p_design != null else empty_design()
	target_id = p_target if TARGET_IDS.has(p_target) else "earth"
	selected_slot = first_missing_slot()
	if selected_slot == "":
		selected_slot = "engine"

static func empty_design():
	var d := DesignScript.default_design()
	d.design_name = DESIGN_NAME
	d.booster_engine_id = ""
	d.booster_tank_id = ""
	d.nose_id = ""
	d.fins_id = ""
	d.ship_engine_id = SHIP_ENGINE_DEFAULT
	d.ship_tank_id = SHIP_TANK_DEFAULT
	d.livery_id = "stainless"
	return d

static func _copy_design(src):
	if src == null:
		return empty_design()
	var d := DesignScript.from_dict(src.to_dict())
	if d.design_name.strip_edges() == "":
		d.design_name = DESIGN_NAME
	return d

func _fresh(design_in = null):
	return _copy_design(design if design_in == null else design_in)

func target_mission() -> String:
	return LaunchPlan.mission_for_world(target_id)

func target_label(pid: String = "") -> String:
	var p := target_id if pid == "" else pid
	var planet := PlanetCatalog.get_planet(p)
	var pname := str(planet.get("name", p.capitalize()))
	return "%s Orbit" % pname

func _gravity(pid: String) -> float:
	var planet: Dictionary = PlanetCatalog.get_planet(pid)
	return maxf(0.01, float(planet.get("surface_gravity", 9.80665)))

func _valid_id(slot: String, pid: String) -> bool:
	return not Catalog.get_part(str(SLOT_CATEGORY[slot]), pid).is_empty()

func _valid_ship_engine(pid: String) -> bool:
	return not Catalog.get_part("ship_engine", pid).is_empty()

func _valid_ship_tank(pid: String) -> bool:
	return not Catalog.get_part("ship_tank", pid).is_empty()

func required_filled(d = null) -> bool:
	var x = design if d == null else d
	for slot in REQUIRED_SLOTS:
		if not _valid_id(slot, str(x.get_slot_id(str(SLOT_CATEGORY[slot])))):
			return false
	return true

func fins_filled(d = null) -> bool:
	var x = design if d == null else d
	return _valid_id("fins", str(x.get_slot_id("fins")))

func first_missing_slot(d = null) -> String:
	var x = design if d == null else d
	for slot in REQUIRED_SLOTS:
		if not _valid_id(slot, str(x.get_slot_id(str(SLOT_CATEGORY[slot])))):
			return slot
	if not fins_filled(x):
		return "fins"
	if not _valid_ship_engine(str(x.ship_engine_id)):
		return "engine"
	if not _valid_ship_tank(str(x.ship_tank_id)):
		return "tank"
	return ""

func is_complete_for_flight(d = null) -> bool:
	var x = design if d == null else d
	return first_missing_slot(x) == ""

func _fill_companions(x) -> void:
	if not _valid_ship_engine(str(x.ship_engine_id)):
		x.ship_engine_id = SHIP_ENGINE_DEFAULT
	if not _valid_ship_tank(str(x.ship_tank_id)):
		x.ship_tank_id = SHIP_TANK_DEFAULT
	if str(x.livery_id).strip_edges() == "":
		x.livery_id = "stainless"
	# Fins are optional for the player. When the three required slots are filled,
	# the standard real fin part completes the existing two-stage flight design.
	if required_filled(x) and not fins_filled(x):
		x.fins_id = str(DEFAULT_ID["fins"])

func evaluate(d = null, pid: String = "") -> Dictionary:
	var x = design if d == null else d
	var p := target_id if pid == "" else pid
	var mid: String = LaunchPlan.mission_for_world(p)
	var ev: Dictionary = LaunchPlan.evaluate(x, mid, p)
	var wi: int = RocketMath.world_index(p)
	var mdef: Dictionary = LaunchPlan.mission_def(mid)
	var payload := float(mdef.get("payload_kg", 0.0))
	var math_ev: Dictionary = RocketMath.evaluate(x, wi, payload) if x != null else {}
	var twr := float(math_ev.get("twr_launch", 0.0))
	var have := float(ev.get("have_dv", 0.0))
	var need := float(ev.get("need_dv", 0.0))
	var complete := required_filled(x) and fins_filled(x) and _valid_ship_engine(str(x.ship_engine_id)) and _valid_ship_tank(str(x.ship_tank_id))
	var lift_ok: bool = complete and twr >= TWR_MIN
	var short_by := maxf(0.0, need - have)
	var spare := maxf(0.0, have - need)
	var launch_ok: bool = complete and lift_ok and bool(ev.get("reachable", false))
	var missing := ""
	for slot in REQUIRED_SLOTS:
		if not _valid_id(str(slot), str(x.get_slot_id(str(SLOT_CATEGORY[str(slot)])))):
			missing = str(slot)
			break
	if missing == "" and complete and not fins_filled(x):
		missing = "fins"
	return {
		"design": x,
		"mission_id": mid,
		"target_id": p,
		"target_label": target_label(p),
		"planet_id": p,
		"need_dv": need,
		"have_dv": have,
		"short_by": short_by,
		"spare": spare,
		"twr": twr,
		"lift_ok": lift_ok,
		"reachable": bool(ev.get("reachable", false)),
		"launch_ok": launch_ok,
		"complete": complete,
		"missing_slot": missing,
		"code": int(ev.get("code", 0)),
		"reason": str(ev.get("reason", "")),
		"parts_count": parts_count(x),
		"stage_count": stage_count(x),
		"valid": bool(math_ev.get("valid", false)),
		"wet_mass_kg": float(math_ev.get("wet_mass_kg", 0.0)),
	}

static func parts_count(x) -> int:
	if x == null:
		return 0
	var n := 0
	for field in ["booster_engine_id", "booster_tank_id", "ship_engine_id", "ship_tank_id", "nose_id", "fins_id"]:
		if str(x.get(field)).strip_edges() != "":
			n += 1
	return n

static func stage_count(x) -> int:
	if x == null:
		return 0
	var n := 0
	if str(x.get_slot_id("booster_engine")) != "" or str(x.get_slot_id("booster_tank")) != "":
		n += 1
	if str(x.get_slot_id("ship_engine")) != "" or str(x.get_slot_id("ship_tank")) != "":
		n += 1
	return maxi(1, n) if n > 0 else 0

func format_int(value: float) -> String:
	return _fmt_int(int(round(value)))

func _fmt_int(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if neg else "") + s + out

func _signed_int(n: int) -> String:
	if n > 0:
		return "+" + _fmt_int(n)
	return _fmt_int(n)

func readout() -> Dictionary:
	var ev := evaluate()
	var target := str(ev["target_label"])
	var missing := str(ev["missing_slot"])
	var ready := bool(ev["launch_ok"]) and missing == ""
	var status_title := ""
	var status_sub := ""
	var sentence := ""
	if missing != "":
		status_title = "NOT READY"
		status_sub = "finish your rocket"
		sentence = "Add an %s to finish your rocket." % str(SLOT_LABEL[missing]).to_lower() if missing == "engine" else "Add a %s to finish your rocket." % str(SLOT_LABEL[missing]).to_lower()
	elif not bool(ev["lift_ok"]):
		status_title = "NOT READY"
		status_sub = "too weak to lift off"
		sentence = "Too weak to lift off. Use a stronger engine."
	elif not bool(ev["launch_ok"]):
		status_title = "NOT READY"
		status_sub = "%s m/s short" % _fmt_int(int(round(float(ev["short_by"]))))
		sentence = "Short by %s m/s for %s." % [_fmt_int(int(round(float(ev["short_by"])))), target]
	else:
		status_title = "READY"
		status_sub = "for %s" % target
		var spare_i := int(round(float(ev["spare"])))
		sentence = "Ready for %s." % target
		if spare_i > 0:
			sentence += " %s m/s spare." % _fmt_int(spare_i)
	var dv_line := "%s / %s m/s" % [_fmt_int(int(round(float(ev["have_dv"])))), _fmt_int(int(round(float(ev["need_dv"]))))]
	var twr := float(ev["twr"])
	var lift_line := "%.2f - %s" % [twr, "Good" if bool(ev["lift_ok"]) else "Too weak"]
	var action := ""
	var action_id := ""
	if layer == "flight_check":
		action = "Launch"
		action_id = "launch"
	elif layer == "repair":
		var rep := repair_info()
		action = str(rep.get("action", "Back to Build"))
		action_id = str(rep.get("action_id", "repair_back"))
	elif layer == "" or layer == "target":
		if missing != "":
			action = "Choose %s" % str(SLOT_LABEL[missing])
			action_id = "choose"
		elif not ready:
			action = "Fix Rocket"
			action_id = "fix"
		else:
			action = "Check Flight"
			action_id = "check_flight"
	return {
		"eval": ev,
		"ready": ready,
		"missing_slot": missing,
		"status_title": status_title,
		"status_sub": status_sub,
		"sentence": sentence,
		"target_label": target,
		"target_button": "Target: %s" % target,
		"dv_label": "dv - HAVE / NEED",
		"dv_value": dv_line,
		"have_dv": float(ev["have_dv"]),
		"need_dv": float(ev["need_dv"]),
		"spare": int(round(float(ev["spare"]))),
		"short_by": int(round(float(ev["short_by"]))),
		"bar_ok": float(ev["have_dv"]) >= float(ev["need_dv"]),
		"lift_label": "LIFT OFF PAD (TWR)",
		"lift_value": lift_line,
		"lift_ok": bool(ev["lift_ok"]),
		"action": action,
		"action_id": action_id,
		"parts_count": int(ev["parts_count"]),
		"stage_count": int(ev["stage_count"]),
	}

func select_slot(slot: String) -> bool:
	if not SLOT_ORDER.has(slot):
		return false
	if selected_slot != slot:
		selected_slot = slot
		return true
	return false

func card_id(slot: String) -> String:
	if not SLOT_FIELD.has(slot):
		return ""
	return str(design.get_slot_id(str(SLOT_CATEGORY[slot])))

func _reference_for(slot: String, candidate_id: String):
	var x = _fresh()
	# Fill every other missing required slot with its real standard part so the
	# effect text compares two complete rockets on the same launch evaluation.
	for s in REQUIRED_SLOTS:
		if str(s) == slot:
			continue
		if not _valid_id(str(s), str(x.get_slot_id(str(SLOT_CATEGORY[str(s)])))):
			x.set_slot_id(str(SLOT_CATEGORY[str(s)]), str(DEFAULT_ID[str(s)]))
	_fill_companions(x)
	x.set_slot_id(str(SLOT_CATEGORY[slot]), candidate_id)
	_fill_companions(x)
	return x

func cards(slot: String) -> Array:
	var out: Array = []
	if not CARD_IDS.has(slot):
		return out
	for pid in CARD_IDS[slot]:
		var part: Dictionary = Catalog.get_part(str(SLOT_CATEGORY[slot]), str(pid))
		if part.is_empty():
			continue
		var ref = _reference_for(slot, str(pid))
		var effect := 0.0
		if slot == "engine" or slot == "tank":
			var old_id := str(design.get_slot_id(str(SLOT_CATEGORY[slot])))
			var before = _reference_for(slot, old_id if _valid_id(slot, old_id) else str(DEFAULT_ID[slot]))
			effect = float(evaluate(ref).get("have_dv", 0.0)) - float(evaluate(before).get("have_dv", 0.0))
		elif slot == "nose":
			var old_idn := str(design.get_slot_id("nose"))
			var beforen = _reference_for(slot, old_idn if _valid_id("nose", old_idn) else str(DEFAULT_ID[slot]))
			effect = float(evaluate(ref).get("have_dv", 0.0)) - float(evaluate(beforen).get("have_dv", 0.0))
		else:
			effect = 0.0
		var eff_i := int(round(effect))
		out.append({
			"id": str(pid),
			"name": str(part.get("name", pid)),
			"slot": slot,
			"effect_mps": effect,
			"effect_text": ("%s m/s" % _signed_int(eff_i)) if absf(effect) >= 0.5 else "No change",
			"equipped": str(pid) == card_id(slot),
		})
	return out

func install(slot: String, part_id: String, push_history: bool = true) -> bool:
	if not SLOT_FIELD.has(slot) or not _valid_id(slot, part_id):
		return false
	if card_id(slot) == part_id:
		return false
	if push_history:
		undo_stack.append(_fresh().to_dict())
		if undo_stack.size() > MAX_UNDO:
			undo_stack.pop_front()
	design.set_slot_id(str(SLOT_CATEGORY[slot]), part_id)
	_fill_companions(design)
	selected_slot = slot
	hint_visible = false
	_built_once = true
	return true

func undo() -> bool:
	if undo_stack.is_empty():
		return false
	var raw = undo_stack.pop_back()
	design = _copy_design(DesignScript.from_dict(raw))
	layer = ""
	return true

func set_target(pid: String) -> bool:
	if not TARGET_IDS.has(pid):
		return false
	target_id = pid
	layer = ""
	return true

func targets() -> Array:
	var out: Array = []
	var ev_self := evaluate()
	for pid in TARGET_IDS:
		var mid := LaunchPlan.mission_for_world(pid)
		var e := evaluate(design, pid)
		var state := "Ready" if bool(e.get("launch_ok", false)) else ""
		if state == "":
			if bool(e.get("complete", false)) and float(e.get("have_dv", 0.0)) >= float(e.get("need_dv", 0.0)) and not bool(e.get("lift_ok", false)):
				state = "Too weak"
			else:
				state = "Short %s" % _fmt_int(int(round(float(e.get("short_by", 0.0)))))
		out.append({
			"id": pid,
			"name": target_label(pid),
			"mission_id": mid,
			"need_dv": float(e.get("need_dv", 0.0)),
			"have_dv": float(e.get("have_dv", 0.0)),
			"need_text": "Needs %s m/s" % _fmt_int(int(round(float(e.get("need_dv", 0.0))))),
			"state": state,
			"ready": bool(e.get("launch_ok", false)),
			"selected": pid == target_id,
		})
	return out

func repair_info() -> Dictionary:
	var cur := evaluate()
	var missing := str(cur.get("missing_slot", ""))
	if missing != "":
		return {"has_fix": false, "action": "Choose %s" % str(SLOT_LABEL[missing]), "action_id": "repair_slot", "slot": missing, "part_id": "", "message": "Add a %s first." % str(SLOT_LABEL[missing]).to_lower(), "secondary": ""}
	var best := {}
	for slot in SLOT_ORDER:
		for pid in CARD_IDS[slot]:
			if card_id(str(slot)) == str(pid):
				continue
			var cand = _fresh()
			cand.set_slot_id(str(SLOT_CATEGORY[str(slot)]), str(pid))
			_fill_companions(cand)
			var e := evaluate(cand)
			if bool(e.get("launch_ok", false)):
				best = {"slot": str(slot), "part_id": str(pid), "eval": e}
				break
		if not best.is_empty():
			break
	if not best.is_empty():
		var p: Dictionary = Catalog.get_part(str(SLOT_CATEGORY[best["slot"]]), str(best["part_id"]))
		return {
			"has_fix": true,
			"action": "Use %s" % str(p.get("name", best["part_id"])),
			"action_id": "repair_apply",
			"slot": str(best["slot"]),
			"part_id": str(best["part_id"]),
			"message": "Use this part to reach %s with the parts you own." % target_label(),
			"secondary": "Choose %s myself" % str(SLOT_LABEL[best["slot"]]).to_lower(),
			"eval": best["eval"],
		}
	# No single card is enough. Say what is short and take the player to the
	# slot that can improve it. Never leave a dead amber button.
	var too_weak := not bool(cur.get("lift_ok", false))
	var slot_to_fix := "tank"
	if too_weak:
		slot_to_fix = "engine"
		var msg := "Still too weak to lift off. Pick a stronger engine."
		return {"has_fix": false, "action": "Change Engine", "action_id": "repair_slot", "slot": slot_to_fix, "part_id": "", "message": msg, "secondary": ""}
	var short_i := int(round(float(cur.get("short_by", 0.0))))
	var tank_helps := false
	for pid in CARD_IDS["tank"]:
		if card_id("tank") == str(pid):
			continue
		var c2 = _fresh()
		c2.set_slot_id("booster_tank_id", str(pid))
		_fill_companions(c2)
		if float(evaluate(c2).get("have_dv", 0.0)) > float(cur.get("have_dv", 0.0)) + 0.5:
			tank_helps = true
			break
	slot_to_fix = "tank" if tank_helps else "engine"
	var action := "Change Tank" if tank_helps else "Change Engine"
	var msg2 := "Still %s m/s short for %s. Pick a different tank." % [_fmt_int(short_i), target_label()]
	if short_i <= 0:
		msg2 = "This rocket still cannot reach %s. Pick a different engine or tank." % target_label()
	elif not tank_helps:
		msg2 = "Still %s m/s short for %s. Pick a different engine or tank." % [_fmt_int(short_i), target_label()]
	return {"has_fix": false, "action": action, "action_id": "repair_slot", "slot": slot_to_fix, "part_id": "", "message": msg2, "secondary": ""}

func open_target() -> void:
	layer = "target"

func open_repair() -> void:
	layer = "repair"

func close_layer() -> void:
	layer = ""

func open_flight_check() -> bool:
	var ro := readout()
	if not bool(ro.get("ready", false)):
		return false
	layer = "flight_check"
	_check_design = design.to_dict() if design.has_method("to_dict") else {}
	return true

func flight_check_rows() -> Array:
	var ev := evaluate()
	var parts_i := int(ev.get("parts_count", 0))
	var stages_i := int(ev.get("stage_count", 0))
	return [
		{"label": "Rocket", "value": "%d parts - %d stage%s" % [parts_i, stages_i, "" if stages_i == 1 else "s"], "check": bool(ev.get("launch_ok", false))},
		{"label": "Target", "value": target_label(), "check": true},
		{"label": "Reach", "value": "%s / %s m/s - %s spare" % [_fmt_int(int(round(float(ev.get("have_dv", 0.0))))), _fmt_int(int(round(float(ev.get("need_dv", 0.0))))), _fmt_int(int(round(float(ev.get("spare", 0.0)))))], "check": bool(ev.get("launch_ok", false))},
	]

func launch_design_snapshot() -> Dictionary:
	if _check_design.is_empty():
		_check_design = design.to_dict()
	return _check_design.duplicate(true)
