class_name FleetCampaign
extends RefCounted
## Round 10 stateful interplanetary refuelling campaign for one mission I01-I12.
## One crewed ship reaches LEO, tankers follow at 6-day spacing, each docks and
## transfers propellant, and the ship departs only when p_req is on board.
## New arrivals resolve on rails through InterplanetaryRules and the results
## card always states that fact; no unflown landing is claimed as flown.

const Rules = preload("res://scripts/interplanetary_rules.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")

var mission: Dictionary = {}
var plan: Dictionary = {}
var ship_combo: Dictionary = {}
var tanker_combo: Dictionary = {}
var ship_design_id: String = ""
var tanker_design_id: String = ""
var ship_ids: Array = []
var tanker_ids: Array = []
var payload_kg: float = 100000.0
var boiloff_profile: String = "active"
var seed_value: int = 1001

var day: float = 0.0
var met_s: float = 0.0
var phase: String = "idle"
var ships: Array = []
var tankers_planned: int = 0
var tankers_launched: int = 0
var tankers_lost: int = 0
var tankers_damaged: int = 0
var delivered_kg: float = 0.0
var boiloff_kg: float = 0.0
var next_tanker_day: float = 0.0
var last_tanker_launch_day: float = 0.0
var active_tanker_index: int = -1
var events: Array = []
var transfer_log: Array = []
var dock_state: Dictionary = {}
var transfer_state: Dictionary = {}
var results: Dictionary = {}
var arrival_card: String = ""
var max_docking_error_m: float = 0.0
var max_docking_error_deg: float = 0.0
var max_transfer_rate_tps: float = 0.0
var window_remaining_days: float = 0.0
var autopilot_enabled: bool = true
var unknown_skipped: int = 0
var calm_note: String = ""
var departure_day: float = -1.0
var arrival_day: float = -1.0
var payload_loaded: bool = false
var burn_duration_s: float = 0.0
var departure_load_kg: float = 0.0
var transfer_index: int = 0
var checkpoint_reason: String = ""
var retry_state: Dictionary = {}
var finished: bool = false
var auto_checkpoint_enabled: bool = true
var _last_auto_dock_result: Dictionary = {}


# ---------------------------------------------------------------- design helpers

static func _clean_ids(raw) -> Array:
	var out: Array = []
	if raw is Array:
		for item in raw:
			var id := str(item).strip_edges()
			if id != "":
				out.append(id)
	return out


static func resolve_design(design) -> Dictionary:
	var out := {"ok": false, "design_id": "", "ids": [], "combo": {}}
	if design == null:
		return out
	if design is Array:
		var ids_a: Array = _clean_ids(design)
		var c_a: Dictionary = RocketMathScript.combo_from_ids(ids_a)
		out["design_id"] = ""
		out["ids"] = ids_a
		out["combo"] = c_a
		out["ok"] = bool(c_a.get("valid", false))
		return out
	if design is String:
		var name := str(design).strip_edges()
		if name == "":
			return out
		for preset in RocketDesignScript.presets():
			if str(preset.design_name).strip_edges() == name:
				var ids_p: Array = RocketMathScript.combo_ids_from_design(preset)
				var c_p: Dictionary = RocketMathScript.combo_from_ids(ids_p)
				out["design_id"] = name
				out["ids"] = ids_p
				out["combo"] = c_p
				out["ok"] = bool(c_p.get("valid", false))
				return out
		for saved in SaveStoreScript.load_designs():
			if str(saved.design_name).strip_edges() == name:
				var ids_s: Array = RocketMathScript.combo_ids_from_design(saved)
				var c_s: Dictionary = RocketMathScript.combo_from_ids(ids_s)
				out["design_id"] = name
				out["ids"] = ids_s
				out["combo"] = c_s
				out["ok"] = bool(c_s.get("valid", false))
				return out
		return out
	if design is Dictionary:
		var dsrc: Dictionary = design
		var dname := str(dsrc.get("design_name", dsrc.get("design_id", ""))).strip_edges()
		if dsrc.get("ids", null) is Array and not (dsrc["ids"] as Array).is_empty():
			var ids_d: Array = _clean_ids(dsrc["ids"])
			var c_d: Dictionary = RocketMathScript.combo_from_ids(ids_d)
			if bool(c_d.get("valid", false)):
				out["design_id"] = dname
				out["ids"] = ids_d
				out["combo"] = c_d
				out["ok"] = true
				return out
		if dname != "":
			var resolved: Dictionary = resolve_design(dname)
			if bool(resolved.get("ok", false)):
				return resolved
		if dsrc.has("booster_engine_id"):
			var rd0: RocketDesign = RocketDesignScript.from_dict(dsrc)
			var ids_r: Array = RocketMathScript.combo_ids_from_design(rd0)
			var c_r: Dictionary = RocketMathScript.combo_from_ids(ids_r)
			out["design_id"] = dname
			out["ids"] = ids_r
			out["combo"] = c_r
			out["ok"] = bool(c_r.get("valid", false))
		return out
	if design.has_method("to_dict") and design.get("design_name") != null:
		var ids_o: Array = RocketMathScript.combo_ids_from_design(design)
		var c_o: Dictionary = RocketMathScript.combo_from_ids(ids_o)
		out["design_id"] = str(design.design_name).strip_edges()
		out["ids"] = ids_o
		out["combo"] = c_o
		out["ok"] = bool(c_o.get("valid", false))
		return out
	return out


static func design_display_name(design_id: String, ids: Array = []) -> String:
	var name := str(design_id).strip_edges()
	if name != "":
		return name
	if not ids.is_empty():
		return "Custom stack"
	return "Unknown design"


# ---------------------------------------------------------------- setup

func setup(mission_or_id, ship_design, tanker_design = null, p_payload_kg: float = -1.0, p_boiloff_profile: String = "", p_seed: int = 1001) -> bool:
	var m: Dictionary = mission_or_id.duplicate(true) if mission_or_id is Dictionary else Rules.get_mission(str(mission_or_id))
	mission = m
	var ship_res: Dictionary = resolve_design(ship_design)
	var tanker_res: Dictionary = resolve_design(tanker_design) if tanker_design != null else ship_res.duplicate(true)
	ship_design_id = str(ship_res.get("design_id", ""))
	tanker_design_id = str(tanker_res.get("design_id", ""))
	ship_ids = (ship_res.get("ids", []) as Array).duplicate()
	tanker_ids = (tanker_res.get("ids", []) as Array).duplicate()
	payload_kg = RocketMathScript.PAYLOAD_DEFAULT if p_payload_kg < 0.0 else maxf(0.0, p_payload_kg)
	boiloff_profile = p_boiloff_profile
	seed_value = p_seed
	plan = Rules.plan(m, ship_ids, tanker_ids, payload_kg, boiloff_profile, ship_design_id, tanker_design_id)
	ship_combo = RocketMathScript.combo_from_ids(ship_ids) if not (plan.get("ship_ids", []) as Array).is_empty() else {}
	tanker_combo = RocketMathScript.combo_from_ids(tanker_ids) if not (plan.get("tanker_ids", []) as Array).is_empty() else {}
	ship_ids = (plan.get("ship_ids", ship_ids) as Array).duplicate()
	tanker_ids = (plan.get("tanker_ids", tanker_ids) as Array).duplicate()
	boiloff_profile = str(plan.get("boiloff_profile", boiloff_profile))
	payload_kg = float(plan.get("payload_kg", payload_kg))
	# Reset runtime state so a failed setup cannot leak old vessels.
	day = 0.0
	met_s = 0.0
	ships = []
	tankers_planned = 0
	tankers_launched = 0
	tankers_lost = 0
	tankers_damaged = 0
	delivered_kg = 0.0
	boiloff_kg = 0.0
	next_tanker_day = 0.0
	last_tanker_launch_day = 0.0
	active_tanker_index = -1
	events = []
	transfer_log = []
	dock_state = {}
	transfer_state = {}
	results = {}
	arrival_card = ""
	max_docking_error_m = 0.0
	max_docking_error_deg = 0.0
	max_transfer_rate_tps = 0.0
	window_remaining_days = float(plan.get("window_days", 0.0))
	autopilot_enabled = true
	unknown_skipped = 0
	calm_note = ""
	departure_day = -1.0
	arrival_day = -1.0
	payload_loaded = false
	burn_duration_s = 0.0
	departure_load_kg = 0.0
	transfer_index = 0
	checkpoint_reason = ""
	finished = false
	if mission.is_empty() or not bool(plan.get("valid", false)):
		phase = "infeasible"
		calm_note = str(plan.get("infeasible_text", plan.get("message", "Unknown part.")))
		return false
	if not bool(plan.get("feasible", false)):
		phase = "infeasible"
		calm_note = str(plan.get("infeasible_text", plan.get("message", "")))
		return false
	if not Rules.is_mission_unlocked(m):
		phase = "locked"
		calm_note = Rules.mission_lock_reason(m)
		return false
	phase = "ready"
	calm_note = ""
	return true


func start_campaign(mission_or_id, ship_design, tanker_design = null, p_payload_kg: float = -1.0, p_boiloff_profile: String = "", p_seed: int = 1001) -> bool:
	if not setup(mission_or_id, ship_design, tanker_design, p_payload_kg, p_boiloff_profile, p_seed):
		return false
	return launch_crew()


func mission_id() -> String:
	return str(mission.get("id", ""))


func crew_ship() -> Dictionary:
	for s in ships:
		if s is Dictionary and str(s.get("role", "")) == "crewed":
			return s
	return {}


func active_tanker() -> Dictionary:
	if active_tanker_index >= 0 and active_tanker_index < ships.size():
		var s = ships[active_tanker_index]
		if s is Dictionary and str(s.get("role", "")) == "tanker":
			return s
	return {}


func tankers() -> Array:
	var out: Array = []
	for s in ships:
		if s is Dictionary and str(s.get("role", "")) == "tanker":
			out.append(s)
	return out


func required_prop_kg() -> float:
	return float(plan.get("required_prop_kg", 0.0))


func crew_prop_kg() -> float:
	var c: Dictionary = crew_ship()
	return float(c.get("propellant_kg", 0.0))


func crew_reserve_kg() -> float:
	return float(plan.get("ship_reserve_kg", 0.0))


func _add_event(type: String, text: String, extra: Dictionary = {}) -> Dictionary:
	var e := {"time_s": met_s, "day": day, "type": type, "text": text}
	for k in extra.keys():
		e[k] = extra[k]
	events.append(e)
	return e


func _sync_propellant_mix(ship: Dictionary) -> void:
	if ship.is_empty():
		return
	var total: float = maxf(0.0, float(ship.get("propellant_kg", 0.0)))
	ship["propellant_kg"] = total
	ship["propellant_lox_kg"] = total * Rules.LOX_FRAC
	ship["propellant_ch4_kg"] = total * Rules.CH4_FRAC


func _update_window() -> void:
	window_remaining_days = maxf(0.0, float(plan.get("window_days", 0.0)) - day)


func _add_seconds(seconds: float) -> void:
	if seconds <= 0.0:
		return
	met_s += seconds
	day += seconds / 86400.0
	_update_window()


func _advance_clock_days(d: float, cruise_boiloff: bool = true) -> void:
	if d <= 0.0:
		return
	if cruise_boiloff and phase == "cruise":
		var rem: float = arrival_day - day if arrival_day > 0.0 else d
		var step: float = minf(d, maxf(0.0, rem))
		if step > 0.0:
			var crew := crew_ship()
			if not crew.is_empty():
				var prop: float = float(crew.get("propellant_kg", 0.0))
				var rate: float = Rules.boiloff_rate_per_day(boiloff_profile)
				var loss: float = prop * (1.0 - exp(-rate * step))
				loss = clampf(loss, 0.0, prop)
				crew["propellant_kg"] = prop - loss
				_sync_propellant_mix(crew)
				boiloff_kg += loss
				if loss > 0.0:
					_add_event("boiloff", "Cruise boil-off %.1f t over %.1f d" % [loss / 1000.0, step])
			met_s += step * 86400.0
			day += step
			_update_window()
		return
	met_s += d * 86400.0
	day += d
	_update_window()


# ---------------------------------------------------------------- launch

func _attempts_used() -> int:
	return tankers_launched + tankers_lost - tankers_damaged


func attempts_left() -> int:
	return maxi(0, tankers_planned - _attempts_used())


func _next_tanker_number() -> int:
	return _attempts_used() + 1


func launch_crew() -> bool:
	if phase != "ready":
		return false
	if not bool(plan.get("feasible", false)):
		return false
	var c: Dictionary = ship_combo
	if c.is_empty():
		c = RocketMathScript.combo_from_ids(ship_ids)
	ship_combo = c
	var prop: float = float(plan.get("prop_left_leo_kg", 0.0))
	var crew := {
		"id": "crew",
		"role": "crewed",
		"design_id": ship_design_id,
		"ids": ship_ids.duplicate(),
		"location": "LEO",
		"state": "LEO",
		"propellant_kg": prop,
		"propellant_max_kg": float(c.get("m_ps", 0.0)),
		"propellant_lox_kg": Rules.lox_kg(prop),
		"propellant_ch4_kg": Rules.ch4_kg(prop),
		"deliverable_kg": 0.0,
		"reserve_kg": float(plan.get("ship_reserve_kg", 0.0)),
		"dry_kg": float(c.get("m_ds", 0.0)),
		"docked_with": "",
		"index": 0,
		"damaged": false,
		"launch_day": 0.0,
	}
	ships = [crew]
	tankers_planned = int(plan.get("n_tankers", 1))
	tankers_launched = 0
	tankers_lost = 0
	tankers_damaged = 0
	delivered_kg = 0.0
	boiloff_kg = 0.0
	active_tanker_index = -1
	last_tanker_launch_day = 0.0
	next_tanker_day = Rules.TANKER_SPACING_DAYS
	day = 0.0
	met_s = 0.0
	_update_window()
	phase = "crew_in_leo"
	calm_note = ""
	_add_event("crew_launch", "Crewed ship reached LEO with %.1f t of %.1f t propellant" % [prop / 1000.0, float(plan.get("p_req_kg", 0.0)) / 1000.0])
	checkpoint("crew_launch")
	return true


func launch_next_tanker(spacing_override_days: float = -1.0) -> Dictionary:
	if phase != "crew_in_leo" and phase != "tanker_wait":
		return {"ok": false, "failed": false, "reason": "Tankers are not due now.", "text": "Tankers are not due now."}
	if not active_tanker().is_empty() and str(active_tanker().get("docked_with", "")) == "crew":
		return {"ok": false, "failed": false, "reason": "Undock the current tanker first.", "text": "Undock the current tanker first."}
	if attempts_left() <= 0:
		return {"ok": false, "failed": false, "reason": "All planned tankers have flown.", "text": "All planned tankers have flown."}
	if tankers_planned > RocketMathScript.MAX_TANKERS:
		calm_note = "Needs more than 20 tankers"
		return {"ok": false, "failed": true, "reason": calm_note, "text": calm_note}
	var spacing: float = spacing_override_days if spacing_override_days >= 0.0 else (day - last_tanker_launch_day)
	if spacing < 0.0:
		spacing = 0.0
	var attempt_no: int = _next_tanker_number()
	var failed: bool = Rules.roll_launch_failure(seed_value, attempt_no, spacing)
	last_tanker_launch_day = day
	if failed:
		tankers_lost += 1
		tankers_planned += 1
		next_tanker_day = day + Rules.TANKER_SPACING_DAYS
		phase = "tanker_wait"
		calm_note = ""
		var txt := "T-%02d launch lost. Spare tanker added: +1 tanker, +6 d." % attempt_no
		_add_event("tanker_launch_failed", txt, {"attempt": attempt_no, "spacing_days": spacing, "rate": Rules.launch_failure_rate(spacing)})
		if tankers_planned > RocketMathScript.MAX_TANKERS:
			calm_note = "Needs more than 20 tankers"
			_add_event("limit", calm_note)
			return {"ok": false, "failed": true, "reason": calm_note, "text": calm_note, "attempt": attempt_no}
		checkpoint("tanker_launch_failed")
		return {"ok": false, "failed": true, "reason": txt, "text": txt, "attempt": attempt_no, "tankers_planned": tankers_planned, "next_tanker_day": next_tanker_day}
	var tcombo: Dictionary = tanker_combo
	if tcombo.is_empty():
		tcombo = RocketMathScript.combo_from_ids(tanker_ids)
		tanker_combo = tcombo
	var tprop: float = float(plan.get("tanker_prop_left_leo_kg", 0.0))
	if tprop <= 0.0:
		tprop = RocketMathScript.prop_left_leo(tcombo)
	var tdelivery: float = float(plan.get("delivery_kg", 0.0))
	var treserve: float = float(plan.get("tanker_reserve_kg", maxf(0.0, tprop - tdelivery)))
	var tanker := {
		"id": "T-%02d" % attempt_no,
		"role": "tanker",
		"design_id": tanker_design_id,
		"ids": tanker_ids.duplicate(),
		"location": "LEO",
		"state": "rendezvous",
		"propellant_kg": tprop,
		"propellant_max_kg": float(tcombo.get("m_ps", 0.0)),
		"propellant_lox_kg": Rules.lox_kg(tprop),
		"propellant_ch4_kg": Rules.ch4_kg(tprop),
		"deliverable_kg": tdelivery,
		"reserve_kg": treserve,
		"dry_kg": float(tcombo.get("m_ds", 0.0)),
		"docked_with": "",
		"index": attempt_no,
		"damaged": false,
		"launch_day": day,
	}
	ships.append(tanker)
	active_tanker_index = ships.size() - 1
	tankers_launched += 1
	next_tanker_day = day + Rules.TANKER_SPACING_DAYS
	phase = "tanker_rv"
	dock_state = {
		"range_m": 100000.0,
		"closing_mps": 0.0,
		"lateral_mps": 0.0,
		"angle_deg": 0.0,
		"mode": "none",
		"port_state": Rules.PORT_READY,
		"hold_elapsed_s": 0.0,
		"hard_elapsed_s": 0.0,
		"hard_done": false,
		"hold_s": 0.0,
		"active_tanker_id": str(tanker.id),
	}
	var ok_txt := "%s launched at %.1f d, delivery %.1f t." % [str(tanker.id), day, tdelivery / 1000.0]
	_add_event("tanker_launch", ok_txt, {"tanker_id": str(tanker.id), "delivery_kg": tdelivery})
	checkpoint("tanker_launch")
	return {"ok": true, "failed": false, "reason": "", "text": ok_txt, "tanker": tanker, "tankers_planned": tankers_planned, "next_tanker_day": next_tanker_day}


func add_tanker_planned() -> Dictionary:
	if tankers_planned >= RocketMathScript.MAX_TANKERS:
		calm_note = "Needs more than 20 tankers"
		return {"ok": false, "reason": calm_note, "text": calm_note}
	tankers_planned += 1
	if phase == "tanker_wait" or phase == "crew_in_leo":
		next_tanker_day = maxf(next_tanker_day, day + Rules.TANKER_SPACING_DAYS)
	if phase == "ready_departure":
		phase = "tanker_wait"
	var txt := "Tanker added: +1 tanker, +6 d, delivery %.1f t." % (float(plan.get("delivery_kg", 0.0)) / 1000.0)
	_add_event("add_tanker", txt)
	return {"ok": true, "reason": "", "text": txt, "tankers_planned": tankers_planned, "cost_days": Rules.TANKER_SPACING_DAYS}


func add_tanker() -> Dictionary:
	return add_tanker_planned()


func request_add_tanker() -> Dictionary:
	return add_tanker_planned()


# ---------------------------------------------------------------- docking

func auto_approach(hold_m: float = Rules.AUTO_APPROACH_HOLD_M) -> Dictionary:
	var t: Dictionary = active_tanker()
	if t.is_empty() or t.get("damaged", false):
		return {}
	if phase != "tanker_rv" and phase != "docking":
		return {}
	t["state"] = "docking"
	phase = "docking"
	dock_state = {
		"range_m": hold_m,
		"closing_mps": 0.05,
		"lateral_mps": 0.03,
		"angle_deg": 0.4,
		"mode": "auto",
		"port_state": Rules.PORT_READY,
		"hold_elapsed_s": 0.0,
		"hard_elapsed_s": 0.0,
		"hard_done": false,
		"hold_s": Rules.AUTO_DOCK_S,
		"active_tanker_id": str(t.id),
	}
	_add_event("docking_started", "Auto approach to 50 m hold; closing 0.05 m/s")
	return dock_state


func start_docking(mode: String = "auto", range_m: float = -1.0, closing_mps: float = -1.0, lateral_mps: float = -1.0, angle_deg: float = -1.0) -> Dictionary:
	var t: Dictionary = active_tanker()
	if t.is_empty() or bool(t.get("damaged", false)):
		calm_note = "No tanker at the docking gate."
		return {}
	if phase != "tanker_rv" and phase != "docking":
		calm_note = "Rendezvous first."
		return {}
	var m := str(mode).strip_edges().to_lower()
	if m != "auto" and m != "manual":
		m = "auto"
	var r: float = range_m if range_m >= 0.0 else Rules.AUTO_APPROACH_HOLD_M
	var cl: float = closing_mps
	var la: float = lateral_mps
	var an: float = angle_deg
	if m == "auto":
		if cl < 0.0:
			cl = 0.05
		if la < 0.0:
			la = 0.03
		if an < 0.0:
			an = 0.4
	else:
		if cl < 0.0:
			cl = 0.10
		if la < 0.0:
			la = 0.05
		if an < 0.0:
			an = 1.0
	var lim: Dictionary = Rules.docking_limits(m)
	t["state"] = "docking"
	phase = "docking"
	dock_state = {
		"range_m": r,
		"closing_mps": cl,
		"lateral_mps": la,
		"angle_deg": an,
		"mode": m,
		"port_state": Rules.PORT_READY,
		"hold_elapsed_s": 0.0,
		"hard_elapsed_s": 0.0,
		"hard_done": false,
		"hold_s": float(lim.get("hold_s", Rules.AUTO_DOCK_S if m == "auto" else Rules.MANUAL_HOLD_S)),
		"active_tanker_id": str(t.id),
	}
	_add_event("docking_started", "%s docking started at %.0f m" % ["Auto" if m == "auto" else "Manual", r])
	return dock_state


func set_docking_controls(range_m: float, closing_mps: float, lateral_mps: float, angle_deg: float) -> Dictionary:
	if dock_state.is_empty():
		return {}
	dock_state["range_m"] = maxf(0.0, range_m)
	dock_state["closing_mps"] = maxf(0.0, closing_mps)
	dock_state["lateral_mps"] = lateral_mps
	dock_state["angle_deg"] = maxf(0.0, angle_deg)
	return dock_state


func adjust_docking(field: String, delta: float) -> Dictionary:
	if dock_state.is_empty():
		return {}
	var cur: float = float(dock_state.get(field, 0.0)) + delta
	if field == "range_m":
		cur = clampf(cur, 0.0, 100000.0)
	elif field == "closing_mps":
		cur = clampf(cur, 0.0, 2.0)
	elif field == "angle_deg":
		cur = clampf(cur, 0.0, 20.0)
	dock_state[field] = cur
	return dock_state


func _handle_port_damage(role: String) -> Dictionary:
	var res: Dictionary = Rules.port_damage_result(role)
	if role == "crewed" or role == "ship":
		_add_event("port_damage", str(res.calm_text))
		_finish(false, str(res.calm_text), {"port_damage": role})
		checkpoint("arrival")
		return res
	var t: Dictionary = active_tanker()
	if not t.is_empty():
		t["damaged"] = true
		t["state"] = "damaged"
		t["location"] = "repair"
		t["docked_with"] = ""
	tankers_lost += 1
	tankers_damaged += 1
	tankers_planned += 1
	active_tanker_index = -1
	dock_state = {}
	transfer_state = {}
	next_tanker_day = day + Rules.DAMAGED_TANKER_DELAY_DAYS
	last_tanker_launch_day = day
	phase = "tanker_wait"
	calm_note = str(res.calm_text) if tankers_planned <= RocketMathScript.MAX_TANKERS else "Needs more than 20 tankers"
	_add_event("port_damage", str(res.calm_text), {"role": role, "add_tankers": 1, "delay_days": Rules.DAMAGED_TANKER_DELAY_DAYS})
	return res


func apply_port_damage(role: String = "tanker") -> Dictionary:
	return _handle_port_damage(role)


func step_docking(dt_s: float = 1.0, role: String = "tanker") -> Dictionary:
	if phase != "docking" or dock_state.is_empty():
		return dock_state
	var t: Dictionary = active_tanker()
	if t.is_empty():
		calm_note = "No tanker at the docking gate."
		return dock_state
	max_docking_error_m = maxf(max_docking_error_m, absf(float(dock_state.get("lateral_mps", dock_state.get("lateral_m", 0.0)))))
	max_docking_error_deg = maxf(max_docking_error_deg, absf(float(dock_state.get("angle_deg", 0.0))))
	var st: Dictionary = Rules.step_docking(dock_state, dt_s, role)
	if bool(st.get("damaged", false)):
		dock_state = st
		var res: Dictionary = _handle_port_damage(role)
		st["damage_result"] = res
		st["failed_mission"] = role == "crewed" or role == "ship"
		return st
	if bool(st.get("bounced", false)):
		var retry_h: float = float(st.get("retry_hours", Rules.BOUNCE_RETRY_HOURS))
		st["mode"] = "none"
		st["hold_elapsed_s"] = 0.0
		st["hard_elapsed_s"] = 0.0
		st["reason"] = "Bounce: retry in %.1f h" % retry_h
		dock_state = st
		t["state"] = "rendezvous"
		phase = "tanker_rv"
		_add_seconds(retry_h * 3600.0)
		_add_event("docking_bounce", "Docking bounce. Retry in %.1f h; no damage." % retry_h, {"retry_hours": retry_h})
		return dock_state
	if bool(st.get("hard_done", false)) or str(st.get("port_state", "")) == Rules.PORT_HARD_DOCK:
		st["port_state"] = Rules.PORT_HARD_DOCK
		st["can_transfer"] = true
		st["hard_done"] = true
		t["state"] = "hard_dock"
		t["location"] = "dock"
		t["docked_with"] = "crew"
		var crew := crew_ship()
		if not crew.is_empty():
			crew["state"] = "docked"
			crew["docked_with"] = str(t.id)
		dock_state = st
		phase = "docked"
		_add_seconds(dt_s)
		_add_event("hard_dock", "%s hard docked; port %s" % [str(t.id), Rules.PORT_HARD_DOCK], {"tanker_id": str(t.id)})
		checkpoint("docking")
		return dock_state
	if bool(st.get("gate_ok", false)) or str(st.get("port_state", "")) == Rules.PORT_SOFT_CAPTURE:
		dock_state = st
		_add_seconds(dt_s)
		return dock_state
	dock_state = st
	return dock_state


func auto_dock(role: String = "tanker") -> Dictionary:
	if phase != "tanker_rv" and phase != "docking":
		return {}
	start_docking("auto")
	var total: float = Rules.AUTO_DOCK_S + Rules.HARD_DOCK_S
	var r: Dictionary = step_docking(total, role)
	_last_auto_dock_result = r
	return r


func manual_dock(closing_mps: float = 0.10, lateral_mps: float = 0.05, angle_deg: float = 1.0, role: String = "tanker") -> Dictionary:
	if phase != "tanker_rv" and phase != "docking":
		return {}
	start_docking("manual", Rules.AUTO_APPROACH_HOLD_M, closing_mps, lateral_mps, angle_deg)
	var r: Dictionary = step_docking(Rules.MANUAL_HOLD_S + Rules.HARD_DOCK_S, role)
	_last_auto_dock_result = r
	return r


func abort_docking() -> Dictionary:
	if phase != "docking" and phase != "tanker_rv":
		return {}
	var t: Dictionary = active_tanker()
	if t.is_empty():
		return {}
	dock_state = Rules.abort_to_hold(dock_state)
	t["state"] = "rendezvous"
	phase = "tanker_rv"
	_add_event("docking_abort", "Abort to 50 m hold.")
	return dock_state


# ---------------------------------------------------------------- transfer

func remaining_deficit_kg() -> float:
	return maxf(0.0, required_prop_kg() - crew_prop_kg())


func _transfer_target_for(t: Dictionary) -> float:
	var deliverable: float = maxf(0.0, float(t.get("propellant_kg", 0.0)) - float(t.get("reserve_kg", 0.0)))
	deliverable = minf(deliverable, float(t.get("deliverable_kg", deliverable)))
	if bool(plan.get("full_transfer", false)):
		return deliverable
	return minf(deliverable, remaining_deficit_kg())


func start_transfer(rate_tps: float = 1.0, warp: float = 1.0, manual: bool = false, auto: bool = false, manual_held_s: float = 0.0) -> Dictionary:
	if phase == "transfer_paused" and not transfer_state.is_empty():
		var r_resume: float = maxf(0.05, rate_tps)
		if auto and warp <= 1.0:
			warp = Rules.AUTO_TRANSFER_WARP
		transfer_state["rate_tps"] = r_resume
		transfer_state["warp"] = warp
		transfer_state["running"] = true
		transfer_state["paused"] = false
		phase = "transfer"
		var t_res: Dictionary = active_tanker()
		if not t_res.is_empty():
			t_res["state"] = "transfer"
		max_transfer_rate_tps = maxf(max_transfer_rate_tps, r_resume)
		_add_event("transfer_started", "Transfer resumed at %.1f t/s, warp %.0f" % [r_resume, warp])
		return transfer_state
	if phase != "docked":
		calm_note = "Dock a tanker before starting a transfer."
		return {}
	var t: Dictionary = active_tanker()
	var crew := crew_ship()
	if t.is_empty() or crew.is_empty() or bool(t.get("damaged", false)):
		calm_note = "No tanker is docked."
		return {}
	if str(t.get("docked_with", "")) != "crew" or str(t.get("state", "")) != "hard_dock":
		calm_note = "Hard dock required before transfer."
		return {}
	var rate: float = maxf(0.05, rate_tps)
	if not Rules.PUMP_RATES_TPS.has(rate) and absf(rate - 0.5) > 1e-6 and absf(rate - 1.0) > 1e-6 and absf(rate - 2.0) > 1e-6:
		rate = 1.0
	if auto and warp <= 1.0:
		warp = Rules.AUTO_TRANSFER_WARP
	var target: float = _transfer_target_for(t)
	if target <= 1e-6:
		calm_note = "No propellant needed from this tanker."
		return {}
	var detail: Dictionary = Rules.roll_transfer_failure_detail(seed_value, transfer_index, manual, rate, manual_held_s)
	var hold_checked: bool = manual and absf(rate - 2.0) < 1e-9 and manual_held_s > Rules.MANUAL_2T_HOLD_S
	var st: Dictionary = Rules.transfer_state(
		float(crew.get("propellant_kg", 0.0)),
		float(crew.get("propellant_max_kg", 0.0)),
		float(t.get("propellant_kg", 0.0)),
		float(t.get("reserve_kg", 0.0)),
		target,
		rate,
		warp,
		auto,
		manual,
		required_prop_kg()
	)
	st["running"] = true
	st["paused"] = false
	st["tanker_id"] = str(t.id)
	st["tanker_index"] = int(t.get("index", 1))
	st["leak_checked"] = true
	st["hold_leak_checked"] = hold_checked
	st["leak_kind"] = str(detail.get("kind", "")) if bool(detail.get("failed", false)) else ""
	st["leak_active"] = false
	st["leak_loss_kg"] = 0.0
	transfer_state = st
	phase = "transfer"
	t["state"] = "transfer"
	max_transfer_rate_tps = maxf(max_transfer_rate_tps, rate)
	if bool(detail.get("failed", false)):
		_apply_transfer_failure(detail, "manual 2.0 t/s" if hold_checked else "pump start")
		_sync_transfer_to_ships()
	_add_event("transfer_started", "%s transfer started at %.1f t/s, warp %.0f" % [str(t.id), rate, warp], {"rate_tps": rate, "warp": warp})
	transfer_index += 1
	return transfer_state


func _apply_transfer_failure(detail: Dictionary, context: String = "") -> void:
	if transfer_state.is_empty():
		return
	if not bool(detail.get("failed", false)):
		return
	var loss: float = float(detail.get("loss_kg", 0.0))
	transfer_state = Rules.apply_transfer_leak(transfer_state, loss)
	transfer_state["leak_kind"] = str(detail.get("kind", "Leak"))
	transfer_state["leak_context"] = context
	var txt := "Transfer %s (%s): lost %.1f t, rate halved." % [
		"freeze" if str(detail.get("kind", "")) == "Freeze" else "leak",
		context, float(transfer_state.get("leak_loss_kg", 0.0)) / 1000.0,
	]
	_add_event("transfer_failure", txt, {"loss_kg": loss, "kind": str(detail.get("kind", "")), "rate_multiplier": 0.5})


func _sync_transfer_to_ships() -> void:
	if transfer_state.is_empty():
		return
	var crew := crew_ship()
	var t: Dictionary = active_tanker()
	if not crew.is_empty():
		var recv: float = float(transfer_state.get("receiver_total_kg", 0.0))
		crew["propellant_kg"] = recv
		crew["propellant_lox_kg"] = float(transfer_state.get("receiver_lox_kg", Rules.lox_kg(recv)))
		crew["propellant_ch4_kg"] = float(transfer_state.get("receiver_ch4_kg", Rules.ch4_kg(recv)))
	if not t.is_empty():
		var donor: float = float(transfer_state.get("donor_total_kg", 0.0))
		t["propellant_kg"] = donor
		_sync_propellant_mix(t)


func step_transfer(dt_real_s: float, pump_rate_override: float = -1.0) -> Dictionary:
	if transfer_state.is_empty():
		return {}
	if phase != "transfer":
		return transfer_state
	if bool(transfer_state.get("done", false)):
		return transfer_state
	var st: Dictionary = transfer_state.duplicate(true)
	var rate: float = pump_rate_override if pump_rate_override > 0.0 else float(st.get("rate_tps", 1.0))
	if not bool(st.get("hold_leak_checked", false)) and bool(st.get("manual", false)) and absf(rate - 2.0) < 1e-9 and dt_real_s > 0.0:
		var new_held: float = float(st.get("pump_held_s", 0.0)) + dt_real_s
		if new_held > Rules.MANUAL_2T_HOLD_S:
			st["hold_leak_checked"] = true
			var detail: Dictionary = Rules.roll_transfer_failure_detail(seed_value, 7000 + transfer_index, true, 2.0, new_held)
			transfer_state = st
			if bool(detail.get("failed", false)):
				_apply_transfer_failure(detail, "manual 2.0 t/s held over 30 s")
				st = transfer_state.duplicate(true)
	var before_transferred: float = float(st.get("transferred_kg", 0.0))
	st = Rules.transfer_step(st, dt_real_s, pump_rate_override)
	transfer_state = st
	_sync_transfer_to_ships()
	if bool(st.get("done", false)):
		_complete_transfer()
	return transfer_state


func auto_transfer(rate_tps: float = 1.0) -> Dictionary:
	if phase == "docked":
		start_transfer(rate_tps, Rules.AUTO_TRANSFER_WARP, false, true)
		return run_transfer_until_done()
	if phase == "transfer_paused" or phase == "transfer":
		transfer_state["warp"] = Rules.AUTO_TRANSFER_WARP
		transfer_state["auto"] = true
		if phase == "transfer_paused":
			phase = "transfer"
			transfer_state["paused"] = false
		return run_transfer_until_done()
	return transfer_state


func run_transfer_until_done(max_steps: int = 20000) -> Dictionary:
	if transfer_state.is_empty():
		return {}
	if phase == "transfer_complete":
		return transfer_state
	if phase == "docked":
		start_transfer(float(transfer_state.get("rate_tps", 1.0)) if not transfer_state.is_empty() else 1.0, Rules.AUTO_TRANSFER_WARP, false, true)
	if phase != "transfer":
		return transfer_state
	var guard := 0
	while not bool(transfer_state.get("done", false)) and guard < max_steps:
		guard += 1
		var remaining: float = float(transfer_state.get("remaining_kg", 0.0))
		var deliverable: float = maxf(0.0, float(transfer_state.get("donor_total_kg", 0.0)) - float(transfer_state.get("donor_reserve_kg", 0.0)))
		var headroom: float = maxf(0.0, float(transfer_state.get("receiver_capacity_kg", 0.0)) - float(transfer_state.get("receiver_total_kg", 0.0)))
		var need: float = minf(remaining, minf(deliverable, headroom))
		var speed_kg_s: float = maxf(0.1, float(transfer_state.get("rate_tps", 1.0)) * float(transfer_state.get("rate_scale", 1.0)) * float(transfer_state.get("warp", 1.0)) * 1000.0)
		var dt: float = need / speed_kg_s if need > 1e-6 else 0.0
		step_transfer(maxf(dt, 0.0))
		if dt <= 0.0:
			transfer_state["done"] = true
			transfer_state["stopped_reason"] = "limit"
			_complete_transfer()
	return transfer_state


func _complete_transfer() -> void:
	if transfer_state.is_empty():
		return
	var t: Dictionary = active_tanker()
	var crew := crew_ship()
	if t.is_empty() or crew.is_empty():
		return
	_sync_transfer_to_ships()
	var amount: float = float(transfer_state.get("transferred_kg", 0.0))
	var lox: float = float(transfer_state.get("lox_transferred_kg", 0.0))
	var ch4: float = float(transfer_state.get("ch4_transferred_kg", 0.0))
	delivered_kg += amount
	var reserve_kg: float = float(t.get("reserve_kg", 0.0))
	var line: String = Rules.transfer_log_line(int(t.get("index", 1)), amount, lox, ch4, reserve_kg)
	transfer_log.append(line)
	transfer_state["done"] = true
	transfer_state["running"] = false
	transfer_state["paused"] = false
	t["state"] = "transfer_complete"
	crew["state"] = "docked"
	_transfer_complete_phase = true
	phase = "transfer_complete"
	if crew_prop_kg() + 0.5 >= required_prop_kg():
		calm_note = ""
	else:
		calm_note = "Need %.1f t more: add 1 tanker" % (remaining_deficit_kg() / 1000.0)
	_add_event("transfer_complete", line, {"tanker_id": str(t.id), "transferred_kg": amount, "lox_kg": lox, "ch4_kg": ch4, "reserve_kg": reserve_kg})
	checkpoint("transfer")


var _transfer_complete_phase: bool = false


func stop_transfer() -> Dictionary:
	if transfer_state.is_empty():
		return {}
	if phase == "transfer":
		transfer_state["running"] = false
		transfer_state["paused"] = true
		phase = "transfer_paused"
		_add_event("transfer_stopped", "Transfer stopped at %s." % str(active_tanker().get("id", "tanker")))
	return transfer_state


func vent_excess() -> Dictionary:
	var crew := crew_ship()
	if crew.is_empty():
		return {"ok": false, "vented_kg": 0.0, "text": "No crewed ship."}
	var prop: float = float(crew.get("propellant_kg", 0.0))
	var cap: float = float(crew.get("propellant_max_kg", 0.0))
	var keep: float = minf(cap, required_prop_kg())
	var vented: float = maxf(0.0, prop - keep)
	if vented <= 1e-6:
		var pending: float = float(transfer_state.get("vented_kg", 0.0)) if not transfer_state.is_empty() else 0.0
		return {"ok": true, "vented_kg": 0.0, "pending_vented_kg": pending, "text": "No excess propellant to vent."}
	crew["propellant_kg"] = prop - vented
	_sync_propellant_mix(crew)
	if not transfer_state.is_empty():
		transfer_state["vented_kg"] = float(transfer_state.get("vented_kg", 0.0)) + vented
		if absf(float(transfer_state.get("receiver_total_kg", prop)) - prop) < 0.01:
			transfer_state["receiver_total_kg"] = prop - vented
			transfer_state["receiver_lox_kg"] = Rules.lox_kg(prop - vented)
			transfer_state["receiver_ch4_kg"] = Rules.ch4_kg(prop - vented)
	var txt := "Vented %.1f t excess propellant." % (vented / 1000.0)
	_add_event("vent", txt, {"vented_kg": vented})
	return {"ok": true, "vented_kg": vented, "text": txt}


# ---------------------------------------------------------------- undock / departure

func undock_active_tanker() -> Dictionary:
	var t: Dictionary = active_tanker()
	if t.is_empty():
		calm_note = "No tanker to undock."
		return {}
	if phase != "docked" and phase != "transfer_complete" and phase != "transfer_paused":
		calm_note = "Tanker is not ready to undock."
		return {}
	if phase == "docked":
		# Do not leave with unfinished transfer silently; a manual undock is allowed but note it.
		if transfer_state.is_empty():
			calm_note = "Transfer propellant before undocking."
			return {}
	var crew := crew_ship()
	t["docked_with"] = ""
	t["location"] = "Earth return"
	t["state"] = "undocked"
	if not crew.is_empty():
		crew["docked_with"] = ""
		crew["state"] = "LEO"
	active_tanker_index = -1
	dock_state = {}
	transfer_state = {}
	_transfer_complete_phase = false
	if crew_prop_kg() + 0.5 >= required_prop_kg():
		phase = "ready_departure"
		calm_note = ""
	else:
		phase = "tanker_wait"
		calm_note = "Need %.1f t more: add 1 tanker" % (remaining_deficit_kg() / 1000.0)
	_add_event("undock", "%s undocked; crewed ship on %.1f t propellant" % [str(t.id), crew_prop_kg() / 1000.0])
	checkpoint("undock")
	return {"ok": true, "tanker_id": str(t.id), "phase": phase, "text": "Tanker undocked."}


func undock() -> Dictionary:
	return undock_active_tanker()


func plan_burn_summary() -> Dictionary:
	var onboard: float = crew_prop_kg()
	var need: float = required_prop_kg()
	var margin: float = onboard - need
	var def_id := str(mission.get("def_id", ""))
	var def_data: Dictionary = {}
	if def_id != "":
		def_data = load("res://scripts/mission_defs.gd").get_def(def_id)
	var infeasible := ""
	if not bool(plan.get("feasible", false)):
		infeasible = str(plan.get("infeasible_text", plan.get("message", "")))
	elif onboard + 0.5 < need:
		infeasible = "Need %.1f t more: add 1 tanker" % (maxf(0.0, need - onboard) / 1000.0)
	var can_exec: bool = bool(plan.get("feasible", false)) and phase == "ready_departure" and onboard + 0.5 >= need
	if phase == "ready_departure" and onboard + 0.5 >= need:
		infeasible = ""
	return {
		"mission_id": mission_id(),
		"label": str(mission.get("label", "")),
		"target": str(mission.get("destination", "")),
		"destination": str(mission.get("destination", "")),
		"arrival_mode": str(mission.get("arrival_mode", "")),
		"dv_budget": float(plan.get("dv_budget", 0.0)),
		"dv_required": float(plan.get("dv_required", 0.0)),
		"window_days": float(plan.get("window_days", 0.0)),
		"window_remaining_days": window_remaining_days,
		"required_prop_kg": need,
		"onboard_kg": onboard,
		"margin_kg": margin,
		"margin_pct": (margin / need * 100.0) if need > 0.0 else 0.0,
		"burn_duration_s": float(plan.get("burn_duration_s", 0.0)),
		"burn_prop_kg": float(plan.get("burn_prop_kg", 0.0)),
		"reserve_kg": crew_reserve_kg(),
		"boiloff_profile": boiloff_profile,
		"boiloff_rate_per_day": Rules.boiloff_rate_per_day(boiloff_profile),
		"transit_days": float(plan.get("transit_days", 0.0)),
		"payload_kg": payload_kg,
		"tankers_planned": tankers_planned,
		"tankers_launched": tankers_launched,
		"tankers_lost": tankers_lost,
		"can_execute": can_exec,
		"can_depart": can_exec,
		"infeasible_text": infeasible,
		"phase": phase,
		"default_mission_def": def_data,
		"leo_altitude_m": float(mission.get("leo_altitude_m", Rules.LEO_ALTITUDE_M)),
	}


func can_depart() -> bool:
	return bool(plan.get("feasible", false)) and phase == "ready_departure" and crew_prop_kg() + 0.5 >= required_prop_kg()


func depart() -> bool:
	var summ: Dictionary = plan_burn_summary()
	if not bool(summ.get("can_execute", false)):
		calm_note = str(summ.get("infeasible_text", "Need more propellant: add 1 tanker"))
		if calm_note == "":
			calm_note = "Undock the tanker and confirm the departure load."
		return false
	if not active_tanker().is_empty():
		calm_note = "Undock the tanker before departure."
		return false
	var crew := crew_ship()
	if crew.is_empty():
		return false
	departure_load_kg = crew_prop_kg()
	payload_loaded = true
	burn_duration_s = 0.0 if bool(plan.get("tutorial", false)) else float(plan.get("burn_duration_s", 0.0))
	departure_day = day
	arrival_day = day + float(plan.get("transit_days", 0.0))
	phase = "cruise"
	# The crewed ship loads the 100 t payload in LEO after refuelling; launch payload stayed 0.
	_add_seconds(burn_duration_s)
	_add_event("departure", "%s departed with %.1f t on board for %s; payload %.1f t loaded in LEO" % [
		str(mission.get("label", "")), crew_prop_kg() / 1000.0, str(mission.get("name", "")), float(plan.get("payload_kg", 0.0)) / 1000.0
	], {"departure_load_kg": departure_load_kg, "arrival_day": arrival_day})
	checkpoint("departure")
	return true


func execute_burn() -> bool:
	return depart()


func advance_days(d: float) -> void:
	if d <= 0.0:
		return
	if phase == "cruise":
		_advance_clock_days(d, true)
		if arrival_day > 0.0 and day >= arrival_day - 1e-7:
			resolve_arrival()
	else:
		_advance_clock_days(d, false)


func advance_hours(h: float) -> void:
	advance_days(h / 24.0)


func advance_to_day(target_day: float) -> void:
	advance_days(maxf(0.0, target_day - day))


# ---------------------------------------------------------------- arrival and results

func resolve_arrival() -> Dictionary:
	if phase == "results":
		return results
	if phase != "cruise":
		if phase == "infeasible" or phase == "locked":
			return {"success": false, "reason": calm_note}
		return results
	if arrival_day > 0.0 and day < arrival_day - 1e-7:
		var rem: float = arrival_day - day
		_advance_clock_days(rem, true)
	var crew := crew_ship()
	arrival_card = Rules.arrival_card_text(mission)
	var tutorial: bool = bool(plan.get("tutorial", false))
	var success := true
	var reason := "Mission complete."
	var target_name := str(mission.get("destination", "")).capitalize()
	if tutorial:
		success = crew_prop_kg() >= crew_reserve_kg() - 0.5
		if not success:
			reason = "Tutorial return fell below reserve."
		if not crew.is_empty():
			crew["location"] = "Earth"
			crew["state"] = "returned" if success else "LEO"
			crew["docked_with"] = ""
	else:
		var burn_prop: float = float(plan.get("burn_prop_kg", 0.0))
		var reserve: float = crew_reserve_kg()
		if crew_prop_kg() + 0.5 < burn_prop + reserve:
			success = false
			reason = Rules.boiloff_overrun_advice()
		else:
			var remaining: float = maxf(0.0, crew_prop_kg() - burn_prop)
			if not crew.is_empty():
				crew["propellant_kg"] = remaining
				_sync_propellant_mix(crew)
				crew["location"] = "%s (on rails arrival)" % target_name
				crew["state"] = "arrived"
				crew["docked_with"] = ""
		if success:
			reason = "Mission complete. Arrival resolved on rails."
	_add_event("arrival", "%s: %s" % [arrival_card, reason], {"success": success})
	_finish(success, reason, {"arrival_resolved": true})
	checkpoint("arrival")
	return results


func _finish(success: bool, reason: String, extra: Dictionary = {}) -> void:
	finished = true
	phase = "results"
	var crew := crew_ship()
	if arrival_card == "":
		arrival_card = Rules.arrival_card_text(mission)
	var remaining: float = float(crew.get("propellant_kg", 0.0)) if not crew.is_empty() else 0.0
	var objective := "%s %s — %s" % [str(mission.get("label", "")), str(mission.get("name", "")), str(mission.get("arrival_mode", ""))]
	if bool(mission.get("titan_lander", false)):
		objective += " + uncrewed Titan lander beat"
	if bool(mission.get("extrapolation", false)):
		objective = "%s · %s" % [Rules.SIMULATION_EXTRAPOLATION, objective]
	results = {
		"mission_id": mission_id(),
		"label": str(mission.get("label", "")),
		"name": str(mission.get("name", "")),
		"objective": objective,
		"success": success,
		"result": "MISSION SUCCESS" if success else "MISSION FAILED",
		"result_text": "Mission complete." if success else "Mission failed.",
		"reason": reason,
		"calm_text": reason,
		"met_s": met_s,
		"met_days": met_s / 86400.0,
		"arrival_mode": str(mission.get("arrival_mode", "")),
		"dv_budget": float(plan.get("dv_budget", 0.0)),
		"payload_kg": float(plan.get("payload_kg", 0.0)),
		"payload_loaded_kg": float(plan.get("payload_kg", 0.0)) if payload_loaded else 0.0,
		"tankers_planned": tankers_planned,
		"tankers_launched": tankers_launched,
		"tankers_lost": tankers_lost,
		"tankers_damaged": tankers_damaged,
		"propellant_delivered_kg": delivered_kg,
		"delivered_kg": delivered_kg,
		"delivered_t": delivered_kg / 1000.0,
		"propellant_remaining_kg": remaining,
		"remaining_kg": remaining,
		"remaining_t": remaining / 1000.0,
		"reserve_kg": crew_reserve_kg(),
		"reserve_t": crew_reserve_kg() / 1000.0,
		"boiloff_kg": boiloff_kg,
		"boiloff_t": boiloff_kg / 1000.0,
		"max_docking_error_m": max_docking_error_m,
		"max_docking_error": max_docking_error_m,
		"max_docking_error_deg": max_docking_error_deg,
		"max_transfer_rate_tps": max_transfer_rate_tps,
		"realism_tag": str(mission.get("realism_tag", "Mission profile")),
		"extrapolation": bool(mission.get("extrapolation", false)),
		"arrival_card": arrival_card,
		"arrival_flown": false,
		"arrival_on_rails": true,
		"titan_lander": bool(mission.get("titan_lander", false)),
		"probe": bool(mission.get("probe", false)),
		"checkpoint_reason": checkpoint_reason,
		"tanker_spacing_days": Rules.TANKER_SPACING_DAYS,
	}
	for k in extra.keys():
		results[k] = extra[k]
	checkpoint_reason = "arrival"


# ---------------------------------------------------------------- timeline skip

func next_event_summary() -> String:
	match phase:
		"ready", "idle":
			return "Select a mission and start the campaign."
		"infeasible", "locked", "invalid":
			return calm_note
		"crew_in_leo", "tanker_wait":
			if crew_prop_kg() + 0.5 >= required_prop_kg() and active_tanker().is_empty():
				return "Departure ready."
			if attempts_left() <= 0:
				return "Need %.1f t more: add 1 tanker" % (remaining_deficit_kg() / 1000.0)
			return "Next tanker at day %.1f" % next_tanker_day
		"tanker_rv":
			return "Tanker rendezvous; auto approach to 50 m"
		"docking":
			return "Docking gate: %s" % str(dock_state.get("port_state", Rules.PORT_READY))
		"docked":
			return "Tanker hard docked; transfer ready"
		"transfer":
			return "Transfer running at %.1f t/s, warp %.0f" % [float(transfer_state.get("rate_tps", 1.0)), float(transfer_state.get("warp", 1.0))]
		"transfer_paused":
			return "Transfer stopped"
		"transfer_complete":
			return "Transfer complete; undock tanker"
		"ready_departure":
			return "Departure ready; execute burn in Plan"
		"burn":
			return "Arrival burn in progress"
		"cruise":
			return "Cruise: arrival day %.1f (%.1f d remaining)" % [arrival_day, maxf(0.0, arrival_day - day)]
		"results":
			return str(results.get("calm_text", "Mission complete."))
	return str(calm_note)


func skip_to_next_event() -> Dictionary:
	_last_auto_dock_result = {}
	match phase:
		"results":
			return {"ok": true, "action": "results", "text": str(results.get("calm_text", "Mission complete.")), "results": results}
		"infeasible", "locked", "invalid":
			return {"ok": false, "action": "blocked", "text": calm_note}
		"ready", "idle":
			return {"ok": false, "action": "blocked", "text": "Start the campaign first."}
		"crew_in_leo", "tanker_wait":
			if active_tanker().is_empty() and crew_prop_kg() + 0.5 >= required_prop_kg():
				phase = "ready_departure"
				return {"ok": true, "action": "ready_departure", "text": "Departure ready. Execute the burn in Plan."}
			if attempts_left() <= 0:
				var need_txt := "Need %.1f t more: add 1 tanker" % (remaining_deficit_kg() / 1000.0)
				calm_note = need_txt
				return {"ok": false, "action": "blocked", "text": need_txt}
			var d: float = maxf(0.0, next_tanker_day - day)
			_advance_clock_days(d, false)
			var lr: Dictionary = launch_next_tanker()
			return {"ok": bool(lr.get("ok", false)), "action": "tanker_launch", "text": str(lr.get("text", "")), "launch": lr}
		"tanker_rv":
			var dr: Dictionary = auto_dock()
			if dr.is_empty():
				return {"ok": false, "action": "docking", "text": calm_note}
			if phase == "results":
				return {"ok": false, "action": "results", "text": str(results.get("calm_text", "")), "results": results}
			var dtxt := "Hard dock complete." if phase == "docked" else "Docking did not hard dock: %s" % str(dr.get("reason", calm_note))
			if phase == "tanker_wait" and str(calm_note).contains("port"):
				dtxt = calm_note
			return {"ok": phase == "docked", "action": "docking", "text": dtxt, "dock": dr}
		"docking":
			var sr: Dictionary = step_docking(1.0)
			return {"ok": true, "action": "docking_step", "text": str(sr.get("reason", "Docking.")), "dock": sr}
		"docked":
			var tr: Dictionary = auto_transfer(1.0)
			var ttxt: String = transfer_log[-1] if not transfer_log.is_empty() else "Transfer complete."
			return {"ok": phase == "transfer_complete", "action": "transfer", "text": ttxt, "transfer": tr}
		"transfer_paused", "transfer":
			var tr2: Dictionary = auto_transfer(1.0)
			var ttxt2: String = transfer_log[-1] if not transfer_log.is_empty() else "Transfer complete."
			return {"ok": phase == "transfer_complete", "action": "transfer", "text": ttxt2, "transfer": tr2}
		"transfer_complete":
			var ur: Dictionary = undock_active_tanker()
			return {"ok": bool(ur.get("ok", false)), "action": "undock", "text": str(ur.get("text", "Tanker undocked.")), "undock": ur}
		"ready_departure":
			return {"ok": false, "action": "awaiting_departure", "text": "Departure ready. Execute the burn in Plan."}
		"cruise":
			var rem2: float = maxf(0.0, arrival_day - day)
			advance_days(rem2)
			if phase == "cruise":
				resolve_arrival()
			return {"ok": true, "action": "arrival", "text": str(results.get("calm_text", arrival_card)), "results": results}
	return {"ok": false, "action": "idle", "text": next_event_summary()}


func hold_or_abort() -> Dictionary:
	if phase == "docking":
		var st: Dictionary = abort_docking()
		return {"ok": not st.is_empty(), "action": "abort_docking", "text": "Abort to 50 m hold."}
	if phase == "transfer":
		stop_transfer()
		return {"ok": true, "action": "hold_transfer", "text": "Transfer stopped."}
	if phase == "burn" or phase == "cruise":
		# Cruise can hold on rails at the current day; no propellant is spent while holding.
		return {"ok": true, "action": "hold_cruise", "text": "Held at day %.1f." % day}
	return {"ok": false, "action": "none", "text": "Nothing to hold or abort."}


# ---------------------------------------------------------------- checkpoint / save

func checkpoint(reason: String) -> bool:
	checkpoint_reason = reason
	if reason in ["crew_launch", "tanker_launch", "docking", "transfer", "undock"]:
		# Keep the last pre-arrival checkpoint so Retry can resume before arrival.
		retry_state = _state_dict(false)
	if not auto_checkpoint_enabled:
		return false
	return SaveStoreScript.save_fleet_campaign(to_dict())


func to_dict() -> Dictionary:
	return _state_dict(true)


func _state_dict(include_retry: bool) -> Dictionary:
	var out := {
		"fleet_version": SaveStoreScript.FLEET_VERSION,
		"mission_id": mission_id(),
		"ship_design_id": ship_design_id,
		"tanker_design_id": tanker_design_id,
		"ship_ids": ship_ids.duplicate(),
		"tanker_ids": tanker_ids.duplicate(),
		"payload_kg": payload_kg,
		"boiloff_profile": boiloff_profile,
		"seed_value": seed_value,
		"day": day,
		"met_s": met_s,
		"phase": phase,
		"plan": plan.duplicate(true),
		"ships": ships.duplicate(true),
		"tankers_planned": tankers_planned,
		"tankers_launched": tankers_launched,
		"tankers_lost": tankers_lost,
		"tankers_damaged": tankers_damaged,
		"delivered_kg": delivered_kg,
		"boiloff_kg": boiloff_kg,
		"next_tanker_day": next_tanker_day,
		"last_tanker_launch_day": last_tanker_launch_day,
		"active_tanker_index": active_tanker_index,
		"events": events.duplicate(true),
		"transfer_log": transfer_log.duplicate(),
		"dock_state": dock_state.duplicate(true),
		"transfer_state": transfer_state.duplicate(true),
		"results": results.duplicate(true),
		"arrival_card": arrival_card,
		"max_docking_error_m": max_docking_error_m,
		"max_docking_error_deg": max_docking_error_deg,
		"max_transfer_rate_tps": max_transfer_rate_tps,
		"window_remaining_days": window_remaining_days,
		"autopilot_enabled": autopilot_enabled,
		"unknown_skipped": unknown_skipped,
		"calm_note": calm_note,
		"departure_day": departure_day,
		"arrival_day": arrival_day,
		"payload_loaded": payload_loaded,
		"burn_duration_s": burn_duration_s,
		"departure_load_kg": departure_load_kg,
		"transfer_index": transfer_index,
		"checkpoint_reason": checkpoint_reason,
		"finished": finished,
	}
	if include_retry:
		out["retry_state"] = retry_state.duplicate(true)
	return out


static func _ship_from_saved(raw: Dictionary) -> Dictionary:
	var role := str(raw.get("role", "tanker"))
	if role == "ship" or role == "crew":
		role = "crewed"
	if role != "crewed" and role != "tanker":
		role = "tanker"
	var design_id := str(raw.get("design_id", "")).strip_edges()
	var ids: Array = _clean_ids(raw.get("ids", []))
	var combo: Dictionary = {}
	if not ids.is_empty():
		combo = RocketMathScript.combo_from_ids(ids)
	if not bool(combo.get("valid", false)) and design_id != "":
		var r: Dictionary = resolve_design(design_id)
		if bool(r.get("ok", false)):
			ids = (r.get("ids", []) as Array).duplicate()
			combo = r.get("combo", {})
	if not bool(combo.get("valid", false)):
		return {}
	var native_crew: bool = role == "crewed"
	var native_prop: float = float(combo.get("m_ps", 0.0))
	var default_reserve: float = (RocketMathScript.RESERVE_FRAC * native_prop) if native_crew else maxf(0.0, RocketMathScript.prop_left_leo(combo) - RocketMathScript.tanker_delivered(combo))
	var sid := str(raw.get("id", "")).strip_edges()
	if sid == "":
		return {}
	var out := {
		"id": sid,
		"role": role,
		"design_id": design_id,
		"ids": ids.duplicate(),
		"location": str(raw.get("location", "LEO")).strip_edges(),
		"state": str(raw.get("state", "")).strip_edges(),
		"propellant_kg": maxf(0.0, float(raw.get("propellant_kg", 0.0))),
		"propellant_max_kg": maxf(0.0, float(raw.get("propellant_max_kg", native_prop))),
		"propellant_lox_kg": maxf(0.0, float(raw.get("propellant_lox_kg", Rules.lox_kg(float(raw.get("propellant_kg", 0.0)))))),
		"propellant_ch4_kg": maxf(0.0, float(raw.get("propellant_ch4_kg", Rules.ch4_kg(float(raw.get("propellant_kg", 0.0)))))),
		"deliverable_kg": maxf(0.0, float(raw.get("deliverable_kg", 0.0))),
		"reserve_kg": maxf(0.0, float(raw.get("reserve_kg", default_reserve))),
		"dry_kg": float(combo.get("m_ds", 0.0)),
		"docked_with": str(raw.get("docked_with", "")).strip_edges(),
		"index": maxi(0, int(raw.get("index", 0))),
		"damaged": bool(raw.get("damaged", false)),
		"launch_day": float(raw.get("launch_day", 0.0)),
	}
	return out


static func from_dict(raw):
	var c = (load("res://scripts/fleet_campaign.gd") as GDScript).new()
	if not (raw is Dictionary):
		c.phase = "invalid"
		c.calm_note = "Saved campaign skipped."
		c.unknown_skipped = 1
		return c
	var data: Dictionary = (raw as Dictionary).duplicate(true)
	if data.has("fleet") and data["fleet"] is Dictionary and not data.has("mission_id"):
		data = (data["fleet"] as Dictionary).duplicate(true)
	if data.has("campaign") and data["campaign"] is Dictionary and not data.has("mission_id"):
		data = (data["campaign"] as Dictionary).duplicate(true)
	var mid := str(data.get("mission_id", "")).strip_edges().to_upper()
	var m: Dictionary = Rules.get_mission(mid)
	if m.is_empty():
		c.phase = "invalid"
		c.calm_note = "Saved campaign skipped: unknown mission id."
		c.unknown_skipped = 1
		return c
	c.mission = m
	c.ship_design_id = str(data.get("ship_design_id", "")).strip_edges()
	c.tanker_design_id = str(data.get("tanker_design_id", "")).strip_edges()
	c.ship_ids = _clean_ids(data.get("ship_ids", []))
	c.tanker_ids = _clean_ids(data.get("tanker_ids", []))
	c.payload_kg = maxf(0.0, float(data.get("payload_kg", RocketMathScript.PAYLOAD_DEFAULT)))
	c.boiloff_profile = str(data.get("boiloff_profile", m.get("boiloff_profile", "active")))
	c.seed_value = int(data.get("seed_value", 1001))
	c.day = maxf(0.0, float(data.get("day", 0.0)))
	c.met_s = maxf(0.0, float(data.get("met_s", 0.0)))
	c.phase = str(data.get("phase", "idle"))
	c.tankers_planned = maxi(0, int(data.get("tankers_planned", 0)))
	c.tankers_launched = maxi(0, int(data.get("tankers_launched", 0)))
	c.tankers_lost = maxi(0, int(data.get("tankers_lost", 0)))
	c.tankers_damaged = maxi(0, int(data.get("tankers_damaged", 0)))
	c.delivered_kg = maxf(0.0, float(data.get("delivered_kg", 0.0)))
	c.boiloff_kg = maxf(0.0, float(data.get("boiloff_kg", 0.0)))
	c.next_tanker_day = float(data.get("next_tanker_day", 0.0))
	c.last_tanker_launch_day = float(data.get("last_tanker_launch_day", 0.0))
	c.active_tanker_index = int(data.get("active_tanker_index", -1))
	c.events = (data.get("events", []) as Array).duplicate(true) if data.get("events", []) is Array else []
	c.transfer_log = (data.get("transfer_log", []) as Array).duplicate() if data.get("transfer_log", []) is Array else []
	c.dock_state = (data.get("dock_state", {}) as Dictionary).duplicate(true) if data.get("dock_state", {}) is Dictionary else {}
	c.transfer_state = (data.get("transfer_state", {}) as Dictionary).duplicate(true) if data.get("transfer_state", {}) is Dictionary else {}
	c.results = (data.get("results", {}) as Dictionary).duplicate(true) if data.get("results", {}) is Dictionary else {}
	c.arrival_card = str(data.get("arrival_card", ""))
	c.max_docking_error_m = maxf(0.0, float(data.get("max_docking_error_m", 0.0)))
	c.max_docking_error_deg = maxf(0.0, float(data.get("max_docking_error_deg", 0.0)))
	c.max_transfer_rate_tps = maxf(0.0, float(data.get("max_transfer_rate_tps", 0.0)))
	c.window_remaining_days = maxf(0.0, float(data.get("window_remaining_days", 0.0)))
	c.autopilot_enabled = bool(data.get("autopilot_enabled", true))
	c.unknown_skipped = maxi(0, int(data.get("unknown_skipped", 0)))
	c.calm_note = str(data.get("calm_note", ""))
	c.departure_day = float(data.get("departure_day", -1.0))
	c.arrival_day = float(data.get("arrival_day", -1.0))
	c.payload_loaded = bool(data.get("payload_loaded", false))
	c.burn_duration_s = maxf(0.0, float(data.get("burn_duration_s", 0.0)))
	c.departure_load_kg = maxf(0.0, float(data.get("departure_load_kg", 0.0)))
	c.transfer_index = maxi(0, int(data.get("transfer_index", 0)))
	c.checkpoint_reason = str(data.get("checkpoint_reason", ""))
	c.finished = bool(data.get("finished", false))
	c.retry_state = (data.get("retry_state", {}) as Dictionary).duplicate(true) if data.get("retry_state", {}) is Dictionary else {}
	# Restore ships; unknown/invalid designs are skipped calmly.
	var skipped := 0
	var saved_ships = data.get("ships", [])
	if saved_ships is Array:
		for sraw in (saved_ships as Array):
			if not (sraw is Dictionary):
				skipped += 1
				continue
			var s: Dictionary = _ship_from_saved(sraw as Dictionary)
			if s.is_empty():
				skipped += 1
				continue
			c.ships.append(s)
	c.unknown_skipped += skipped
	if skipped > 0:
		var note := "Saved fleet skipped %d unknown %s." % [skipped, "design" if skipped == 1 else "designs"]
		c.calm_note = note if c.calm_note == "" else c.calm_note + " " + note
	var crew: Dictionary = c.crew_ship()
	if crew.is_empty():
		c.phase = "invalid"
		c.unknown_skipped += 1
		if c.calm_note == "":
			c.calm_note = "Saved fleet skipped: crewed ship design is unknown."
		c.results = {}
		return c
	# Validate active tanker index against restored ships.
	if c.active_tanker_index < 0 or c.active_tanker_index >= c.ships.size() or str(c.ships[c.active_tanker_index].get("role", "")) != "tanker":
		c.active_tanker_index = -1
		for i in range(c.ships.size() - 1, -1, -1):
			var sh: Dictionary = c.ships[i]
			if str(sh.get("role", "")) == "tanker" and str(sh.get("docked_with", "")) == "crew":
				c.active_tanker_index = i
				break
		if c.active_tanker_index < 0:
			for i in range(c.ships.size() - 1, -1, -1):
				if str(c.ships[i].get("role", "")) == "tanker" and str(c.ships[i].get("state", "")) in ["rendezvous", "docking", "hard_dock", "transfer", "transfer_complete"]:
					c.active_tanker_index = i
					break
	c.ship_combo = RocketMathScript.combo_from_ids((crew.get("ids", c.ship_ids) as Array))
	c.ship_ids = (crew.get("ids", c.ship_ids) as Array).duplicate()
	if c.active_tanker_index >= 0:
		var at: Dictionary = c.ships[c.active_tanker_index]
		c.tanker_combo = RocketMathScript.combo_from_ids((at.get("ids", c.tanker_ids) as Array))
		c.tanker_ids = (at.get("ids", c.tanker_ids) as Array).duplicate()
		if c.tanker_design_id == "":
			c.tanker_design_id = str(at.get("design_id", ""))
	else:
		c.tanker_combo = RocketMathScript.combo_from_ids(c.tanker_ids) if not c.tanker_ids.is_empty() else {}
	# Plan: reuse saved plan when present, else recompute from the real ship/tanker ids.
	if data.get("plan", {}) is Dictionary and not (data["plan"] as Dictionary).is_empty() and (data["plan"] as Dictionary).has("feasible"):
		c.plan = (data["plan"] as Dictionary).duplicate(true)
	else:
		var tids: Array = c.tanker_ids if not c.tanker_ids.is_empty() else c.ship_ids
		c.plan = Rules.plan(m, c.ship_ids, tids, c.payload_kg, c.boiloff_profile, c.ship_design_id, c.tanker_design_id)
	# Keep independent probes possible; a save restored after arrival stays in results.
	if c.phase == "results":
		c.finished = true
		if c.results.is_empty():
			c.results = {"mission_id": m.id, "label": m.label, "success": false, "calm_text": c.calm_note, "arrival_card": c.arrival_card}
	else:
		c.finished = false
	return c


static func retry_from_checkpoint():
	var saved: Dictionary = SaveStoreScript.get_fleet_campaign()
	if saved.get("retry_state", {}) is Dictionary and not (saved["retry_state"] as Dictionary).is_empty():
		var restored = from_dict(saved["retry_state"])
		if restored != null and restored.phase != "invalid":
			restored.retry_state = (saved["retry_state"] as Dictionary).duplicate(true)
			return restored
	return from_dict(saved)


func load_from_dict(raw) -> bool:
	var other = from_dict(raw)
	if other == null or other.phase == "invalid":
		return false
	_copy_from(other)
	return true


func _copy_from(other) -> void:
	mission = other.mission.duplicate(true)
	plan = other.plan.duplicate(true)
	ship_combo = other.ship_combo.duplicate(true)
	tanker_combo = other.tanker_combo.duplicate(true)
	ship_design_id = other.ship_design_id
	tanker_design_id = other.tanker_design_id
	ship_ids = other.ship_ids.duplicate()
	tanker_ids = other.tanker_ids.duplicate()
	payload_kg = other.payload_kg
	boiloff_profile = other.boiloff_profile
	seed_value = other.seed_value
	day = other.day
	met_s = other.met_s
	phase = other.phase
	ships = other.ships.duplicate(true)
	tankers_planned = other.tankers_planned
	tankers_launched = other.tankers_launched
	tankers_lost = other.tankers_lost
	tankers_damaged = other.tankers_damaged
	delivered_kg = other.delivered_kg
	boiloff_kg = other.boiloff_kg
	next_tanker_day = other.next_tanker_day
	last_tanker_launch_day = other.last_tanker_launch_day
	active_tanker_index = other.active_tanker_index
	events = other.events.duplicate(true)
	transfer_log = other.transfer_log.duplicate()
	dock_state = other.dock_state.duplicate(true)
	transfer_state = other.transfer_state.duplicate(true)
	results = other.results.duplicate(true)
	arrival_card = other.arrival_card
	max_docking_error_m = other.max_docking_error_m
	max_docking_error_deg = other.max_docking_error_deg
	max_transfer_rate_tps = other.max_transfer_rate_tps
	window_remaining_days = other.window_remaining_days
	autopilot_enabled = other.autopilot_enabled
	unknown_skipped = other.unknown_skipped
	calm_note = other.calm_note
	departure_day = other.departure_day
	arrival_day = other.arrival_day
	payload_loaded = other.payload_loaded
	burn_duration_s = other.burn_duration_s
	departure_load_kg = other.departure_load_kg
	transfer_index = other.transfer_index
	checkpoint_reason = other.checkpoint_reason
	retry_state = other.retry_state.duplicate(true)
	finished = other.finished
