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
const SLOT_LABEL := {"engine": "Engine", "tank": "Tank", "nose": "Nose", "fins": "Fins", "stage": "Stage"}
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
const FIRST_ROCKET_NAME := "First Rocket"
const MAX_UNDO := 10
const TWR_MIN := 1.0
const START_EMPTY := "empty"
const START_FIRST := "first"
const START_CHOICE_PATH := "user://hangar_start_choice.cfg"
const SHIP_TANK_IDS := ["short_150", "micro_ship_tank", "standard_300", "long_600", "xl_1000", "wide_lander_850"]

var design = null
var target_id: String = "earth"
var selected_slot: String = "engine"
var layer: String = "" # "", target, repair, flight_check
var advanced_open: bool = false
var undo_stack: Array = []
var hint_visible: bool = true
var _built_once: bool = false
var _before_install: Dictionary = {}
var _check_design: Dictionary = {}

## Round 49: the start choice lives in its own small config file, never in a
## rocket design or save.cfg. A fresh profile defaults to the empty pad.
static func load_start_choice() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(START_CHOICE_PATH) != OK:
		return START_EMPTY
	var v := str(cfg.get_value("hangar", "start_choice", START_EMPTY))
	return START_FIRST if v == START_FIRST else START_EMPTY

static func save_start_choice(choice: String) -> String:
	var v := START_FIRST if choice == START_FIRST else START_EMPTY
	var cfg := ConfigFile.new()
	cfg.set_value("hangar", "start_choice", v)
	cfg.save(START_CHOICE_PATH)
	return v

static func prebuilt_design():
	var d = DesignScript.default_design()
	d.design_name = FIRST_ROCKET_NAME
	return d

func _init(p_design = null, p_target: String = "earth", start_choice: String = "") -> void:
	if p_design != null:
		design = _copy_design(p_design)
	elif start_choice == START_FIRST or (start_choice == "" and load_start_choice() == START_FIRST):
		design = prebuilt_design()
	else:
		design = empty_design()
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
	if not _valid_ship_engine(str(x.ship_engine_id)) or not _valid_ship_tank(str(x.ship_tank_id)):
		return "stage"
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
	if missing == "" and not _valid_ship_engine(str(x.ship_engine_id)):
		missing = "stage"
	if missing == "" and not _valid_ship_tank(str(x.ship_tank_id)):
		missing = "stage"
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
		if missing == "stage":
			sentence = "Add a stage to finish your rocket."
		else:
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
			action = "Add Stage" if missing == "stage" else "Choose %s" % str(SLOT_LABEL[missing])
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

func apply_start_choice(choice: String) -> String:
	var v := save_start_choice(choice)
	undo_stack.clear()
	layer = ""
	advanced_open = false
	design = prebuilt_design() if v == START_FIRST else empty_design()
	selected_slot = first_missing_slot()
	if selected_slot == "":
		selected_slot = "engine"
	hint_visible = v == START_EMPTY
	return v

func start_choice_label() -> String:
	return "Start: First Rocket" if load_start_choice() == START_FIRST else "Start: Empty pad"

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

func open_advanced() -> bool:
	if not bool(advanced_info().get("ready", false)):
		return false
	layer = ""
	advanced_open = true
	return true

func close_advanced() -> void:
	advanced_open = false

func add_stage(push_history: bool = true) -> bool:
	if stage_count(design) >= 2:
		return false
	if not required_filled(design) or not fins_filled(design):
		return false
	if push_history:
		undo_stack.append(_fresh().to_dict())
		if undo_stack.size() > MAX_UNDO:
			undo_stack.pop_front()
	var se := str(design.booster_engine_id)
	var st := str(design.booster_tank_id)
	if not _valid_ship_engine(se):
		se = SHIP_ENGINE_DEFAULT
	if not _valid_ship_tank(st):
		st = SHIP_TANK_DEFAULT
	design.ship_engine_id = se
	design.ship_tank_id = st
	selected_slot = "engine"
	return true

func remove_last_stage(push_history: bool = true) -> bool:
	if stage_count(design) <= 1:
		return false
	if push_history:
		undo_stack.append(_fresh().to_dict())
		if undo_stack.size() > MAX_UNDO:
			undo_stack.pop_front()
	design.ship_engine_id = ""
	design.ship_tank_id = ""
	return true

func advanced_info() -> Dictionary:
	var ev := evaluate()
	var ro := readout()
	var mid: String = LaunchPlan.mission_for_world(target_id)
	var mdef: Dictionary = LaunchPlan.mission_def(mid)
	var payload := float(mdef.get("payload_kg", 0.0))
	var wi: int = RocketMath.world_index(target_id)
	var me: Dictionary = RocketMath.evaluate(design, wi, payload) if design != null else {}
	var valid: bool = bool(me.get("valid", false))
	var m_db := float(me.get("m_db", 0.0))
	var m_pb := float(me.get("m_pb", 0.0))
	var m_ds := float(me.get("m_ds", 0.0))
	var m_ps := float(me.get("m_ps", 0.0))
	var stage_rows: Array = []
	if stage_count(design) >= 1 and required_filled(design):
		stage_rows.append({
			"name": "STAGE 1 · booster",
			"dv": "%s m/s" % _fmt_int(int(round(float(me.get("dv1_ideal", 0.0))))),
			"dry": "%s kg dry" % _fmt_int(int(round(m_db))),
			"wet": "%s kg wet" % _fmt_int(int(round(m_db + m_pb))),
			"fuel": "%s kg fuel" % _fmt_int(int(round(m_pb))),
		})
	if stage_count(design) >= 2 and _valid_ship_engine(str(design.ship_engine_id)) and _valid_ship_tank(str(design.ship_tank_id)):
		stage_rows.append({
			"name": "STAGE 2 · ship",
			"dv": "%s m/s" % _fmt_int(int(round(float(me.get("dv2_ideal", 0.0))))),
			"dry": "%s kg dry" % _fmt_int(int(round(m_ds))),
			"wet": "%s kg wet" % _fmt_int(int(round(m_ds + m_ps + payload))),
			"fuel": "%s kg fuel" % _fmt_int(int(round(m_ps))),
		})
	var part_rows: Array = []
	for cat in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]:
		for p in Catalog.PARTS.get(str(cat), []):
			var part: Dictionary = p
			part_rows.append("%s · %s" % [str(cat).replace("_", " ").capitalize(), str(part.get("name", part.get("id", "")))])
	var short_i := int(round(float(ev.get("short_by", 0.0))))
	var spare_i := int(round(float(ev.get("spare", 0.0))))
	return {
		"ready": valid,
		"open": advanced_open,
		"dv": "%s / %s m/s" % [_fmt_int(int(round(float(ev.get("have_dv", 0.0))))), _fmt_int(int(round(float(ev.get("need_dv", 0.0)))))] ,
		"dv_line": "%s%s" % [ro.get("target_label", ""), " · %s m/s spare" % _fmt_int(spare_i) if short_i <= 0 else " · %s m/s short" % _fmt_int(short_i)],
		"tiles": [
			["MASS", "%s kg wet · %s kg dry" % [_fmt_int(int(round(float(me.get("wet_mass_kg", 0.0))))), _fmt_int(int(round(float(me.get("dry_mass_kg", 0.0)))))]] ,
			["STAGES", "%d" % stage_count(design)],
			["PARTS", "%d" % parts_count(design)],
			["PAYLOAD", "%s kg" % _fmt_int(int(round(payload)))],
			["FUEL", "%s kg" % _fmt_int(int(round(float(me.get("propellant_kg", 0.0)))))],
			["LIFT", "%.2f - %s" % [float(ev.get("twr", 0.0)), "Good" if bool(ev.get("lift_ok", false)) else "Too weak"]],
		],
		"stage_rows": stage_rows,
		"part_rows": part_rows,
		"can_add_stage": stage_count(design) < 2 and required_filled(design) and fins_filled(design),
		"can_remove_stage": stage_count(design) > 1,
	}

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

func _slot_display(slot: String) -> String:
	match slot:
		"ship_engine":
			return "Ship engine"
		"ship_tank":
			return "Ship tank"
		_:
			return str(SLOT_LABEL.get(slot, slot.capitalize()))

func _repair_candidates() -> Array:
	var out: Array = []
	for slot in ["engine", "tank", "nose", "fins"]:
		for pid in CARD_IDS[slot]:
			var cat := str(SLOT_CATEGORY[slot])
			if card_id(slot) != str(pid):
				out.append({"slot": slot, "category": cat, "part_id": str(pid), "name": str(Catalog.get_part(cat, str(pid)).get("name", pid))})
	for raw in Catalog.PARTS.get("ship_engine", []):
		var pr: Dictionary = raw
		if str(design.ship_engine_id) != str(pr.get("id", "")):
			out.append({"slot": "ship_engine", "category": "ship_engine", "part_id": str(pr.get("id", "")), "name": str(pr.get("name", pr.get("id", "")))})
	for raw in Catalog.PARTS.get("ship_tank", []):
		var pt: Dictionary = raw
		if str(design.ship_tank_id) != str(pt.get("id", "")):
			out.append({"slot": "ship_tank", "category": "ship_tank", "part_id": str(pt.get("id", "")), "name": str(pt.get("name", pt.get("id", "")))})
	return out

func _eval_candidate(c: Dictionary, base = null) -> Dictionary:
	var cand = _fresh(base)
	var cat := str(c.get("category", SLOT_CATEGORY.get(str(c.get("slot", "")), "")))
	cand.set_slot_id(cat, str(c.get("part_id", "")))
	_fill_companions(cand)
	return evaluate(cand)

func _repair_numbers(ev: Dictionary) -> String:
	var dv_line := "%s / %s m/s" % [_fmt_int(int(round(float(ev.get("have_dv", 0.0))))), _fmt_int(int(round(float(ev.get("need_dv", 0.0)))))]
	var lift_line := "%.2f - %s" % [float(ev.get("twr", 0.0)), "Good" if bool(ev.get("lift_ok", false)) else "Too weak"]
	return "dv %s · TWR %s" % [dv_line, lift_line]

func apply_repair(rep: Dictionary) -> bool:
	if not bool(rep.get("has_fix", false)):
		return false
	var slot := str(rep.get("slot", ""))
	var pid := str(rep.get("part_id", ""))
	if slot == "ship_engine" or slot == "ship_tank":
		if not _valid_ship_engine(pid) and not _valid_ship_tank(pid):
			return false
		undo_stack.append(_fresh().to_dict())
		if undo_stack.size() > MAX_UNDO:
			undo_stack.pop_front()
		if slot == "ship_engine":
			design.ship_engine_id = pid
		else:
			design.ship_tank_id = pid
		_fill_companions(design)
		hint_visible = false
		_built_once = true
		return true
	return install(slot, pid)

func repair_info() -> Dictionary:
	var cur := evaluate()
	var nums := _repair_numbers(cur)
	var missing := str(cur.get("missing_slot", ""))
	if missing == "stage":
		return {"has_fix": false, "action": "Add Stage", "action_id": "add_stage", "slot": "stage", "part_id": "", "message": "Add a stage to finish your rocket. " + nums, "numbers": nums, "secondary": "", "secondary_action_id": ""}
	if missing != "":
		return {"has_fix": false, "action": "Choose %s" % str(SLOT_LABEL[missing]), "action_id": "repair_slot", "slot": missing, "part_id": "", "message": "Add a %s to finish your rocket. %s" % [str(SLOT_LABEL[missing]).to_lower(), nums], "numbers": nums, "secondary": "", "secondary_action_id": ""}
	var cands: Array = _repair_candidates()
	var lift_bad := not bool(cur.get("lift_ok", false))
	var cur_twr := float(cur.get("twr", 0.0))
	var cur_dv := float(cur.get("have_dv", 0.0))
	var cur_mass := float(cur.get("wet_mass_kg", 0.0))
	var light := {}
	if lift_bad:
		for c in cands:
			if str(c.get("slot", "")) != "ship_tank":
				continue
			var e3 := _eval_candidate(c)
			var twr3 := float(e3.get("twr", 0.0))
			var mass3 := float(e3.get("wet_mass_kg", 0.0))
			if twr3 > cur_twr + 0.0001 and mass3 < cur_mass - 0.5 and bool(e3.get("complete", false)):
				if light.is_empty() or twr3 > float(light["twr"]):
					light = {"c": c, "eval": e3, "twr": twr3}
	# 1. A real part that makes the rocket ready now. When lift is short, the
	# lighter-payload path is kept visible as well.
	var best_ready := {}
	for c in cands:
		if not ["engine", "tank", "nose", "fins"].has(str(c.get("slot", ""))):
			continue
		var e := _eval_candidate(c)
		if bool(e.get("launch_ok", false)):
			best_ready = c.duplicate()
			best_ready["eval"] = e
			break
	if lift_bad and not light.is_empty() and bool((light["eval"] as Dictionary).get("launch_ok", false)):
		var lc0: Dictionary = light["c"]
		var le0: Dictionary = light["eval"]
		return {"has_fix": true, "action": "Use lighter payload", "action_id": "repair_apply", "slot": "ship_tank", "category": "ship_tank", "part_id": str(lc0.get("part_id", "")), "message": "Too weak to lift off. A lighter payload raises TWR to %.2f and the rocket reaches %s with %s m/s spare. %s" % [float(le0.get("twr", 0.0)), target_label(), _fmt_int(int(round(float(le0.get("spare", 0.0))))), nums], "numbers": nums, "secondary": "Choose ship tank myself", "secondary_action_id": "repair_slot", "eval": le0}
	if not best_ready.is_empty():
		var e2: Dictionary = best_ready["eval"]
		var spare_i := int(round(float(e2.get("spare", 0.0))))
		var nm := str(best_ready.get("name", ""))
		var out_ready := {
			"has_fix": true,
			"action": "Use %s" % nm,
			"action_id": "repair_apply",
			"slot": str(best_ready.get("slot", "")),
			"category": str(best_ready.get("category", "")),
			"part_id": str(best_ready.get("part_id", "")),
			"message": "Use %s to reach %s. %s m/s spare after the change. %s" % [nm, target_label(), _fmt_int(spare_i), nums],
			"numbers": nums,
			"secondary": "Choose %s myself" % _slot_display(str(best_ready.get("slot", ""))).to_lower(),
			"secondary_action_id": "repair_slot",
			"eval": e2,
		}
		if lift_bad and not light.is_empty():
			var lc2: Dictionary = light["c"]
			out_ready["secondary"] = "Use lighter payload"
			out_ready["secondary_action_id"] = "repair_apply_lighter"
			out_ready["secondary_repair"] = {"has_fix": true, "action_id": "repair_apply", "slot": "ship_tank", "category": "ship_tank", "part_id": str(lc2.get("part_id", ""))}
		return out_ready
	# 2. Lift short: offer a lighter payload (lighter ship tank) that raises TWR.
	if lift_bad:
		if not light.is_empty():
			var lc: Dictionary = light["c"]
			var le: Dictionary = light["eval"]
			# If the lighter payload still lifts but cannot reach the target, report the exact shortfall.
			if bool(le.get("lift_ok", false)) and not bool(le.get("launch_ok", false)):
				var short_l := int(round(float(le.get("short_by", 0.0))))
				return {"has_fix": true, "action": "Use lighter payload", "action_id": "repair_apply", "slot": "ship_tank", "category": "ship_tank", "part_id": str(lc.get("part_id", "")), "message": "Too weak to lift off. A lighter payload raises TWR to %.2f, then this rocket is %s m/s short for %s. %s" % [float(le.get("twr", 0.0)), _fmt_int(short_l), target_label(), nums], "numbers": nums, "secondary": "", "secondary_action_id": "", "eval": le}
			return {"has_fix": true, "action": "Use lighter payload", "action_id": "repair_apply", "slot": "ship_tank", "category": "ship_tank", "part_id": str(lc.get("part_id", "")), "message": "Too weak to lift off. A lighter payload raises TWR to %.2f. %s" % [float(le.get("twr", 0.0)), nums], "numbers": nums, "secondary": "", "secondary_action_id": "", "eval": le}
		# Otherwise use the part with the highest TWR that still improves it.
		var best_lift := {}
		for c in cands:
			if not ["engine", "tank", "nose", "fins"].has(str(c.get("slot", ""))):
				continue
			var e4 := _eval_candidate(c)
			if not bool(e4.get("complete", false)):
				continue
			var t4 := float(e4.get("twr", 0.0))
			if t4 > cur_twr + 0.0001 and (best_lift.is_empty() or t4 > float(best_lift["twr"])):
				best_lift = {"c": c, "eval": e4, "twr": t4}
		if not best_lift.is_empty():
			var bc: Dictionary = best_lift["c"]
			var be: Dictionary = best_lift["eval"]
			var lift_ok_after := bool(be.get("lift_ok", false))
			var tail := ""
			if lift_ok_after and not bool(be.get("launch_ok", false)):
				tail = " It is then %s m/s short for %s." % [_fmt_int(int(round(float(be.get("short_by", 0.0))))), target_label()]
			return {"has_fix": true, "action": "Use %s" % str(bc.get("name", "")), "action_id": "repair_apply", "slot": str(bc.get("slot", "")), "category": str(bc.get("category", "")), "part_id": str(bc.get("part_id", "")), "message": "Too weak to lift off. Use %s to raise TWR from %.2f to %.2f.%s %s" % [str(bc.get("name", "")), cur_twr, float(be.get("twr", 0.0)), tail, nums], "numbers": nums, "secondary": "Change Target", "secondary_action_id": "change_target", "eval": be}
	# 3. Delta-v short: install the part that adds the most delta-v, or change target.
	var best_dv := {}
	for c in cands:
		if not ["engine", "tank", "nose", "fins"].has(str(c.get("slot", ""))):
			continue
		var e5 := _eval_candidate(c)
		var dv5 := float(e5.get("have_dv", 0.0))
		if bool(e5.get("complete", false)) and bool(e5.get("lift_ok", false)) and dv5 > cur_dv + 0.5:
			if best_dv.is_empty() or dv5 > float(best_dv["dv"]):
				best_dv = {"c": c, "eval": e5, "dv": dv5}
	if not best_dv.is_empty():
		var dc: Dictionary = best_dv["c"]
		var de: Dictionary = best_dv["eval"]
		var short_d := int(round(float(de.get("short_by", 0.0))))
		var gain := int(round(float(de.get("have_dv", 0.0)) - cur_dv))
		var ready_after := bool(de.get("launch_ok", false))
		var msg := "Use %s to add %s m/s. This rocket then reaches %s." % [str(dc.get("name", "")), _fmt_int(gain), target_label()] if ready_after else "Use %s to add %s m/s. This rocket is still %s m/s short for %s." % [str(dc.get("name", "")), _fmt_int(gain), _fmt_int(short_d), target_label()]
		return {"has_fix": true, "action": "Use %s" % str(dc.get("name", "")), "action_id": "repair_apply", "slot": str(dc.get("slot", "")), "category": str(dc.get("category", "")), "part_id": str(dc.get("part_id", "")), "message": msg + " " + nums, "numbers": nums, "secondary": "Change Target", "secondary_action_id": "change_target", "eval": de}
	var short_i := int(round(float(cur.get("short_by", 0.0))))
	return {"has_fix": false, "action": "Change Target", "action_id": "change_target", "slot": "", "part_id": "", "message": "This rocket is %s m/s short for %s and no single part can fix it. Pick a nearer target." % [_fmt_int(short_i), target_label()] + " " + nums, "numbers": nums, "secondary": "", "secondary_action_id": ""}

func open_target() -> void:
	layer = "target"
	advanced_open = false

func open_repair() -> void:
	layer = "repair"
	advanced_open = false

func close_layer() -> void:
	layer = ""
	advanced_open = false

func open_flight_check() -> bool:
	var ro := readout()
	if not bool(ro.get("ready", false)):
		return false
	advanced_open = false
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
