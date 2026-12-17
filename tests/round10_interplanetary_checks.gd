extends SceneTree
## Round 10 acceptance checks: interplanetary refuelling missions M01-M12.
## Covers the 8 required areas: formula across 3 designs x 12 missions,
## transfer, docking gates, boil-off + warp, cadence + seeded failures,
## missions/trial gate, save/resume checkpoints, and UI layout/results.
## Writes docs/round10_results.json.
##
## Run: Godot --headless --path . --fixed-fps 60 --script tests/round10_interplanetary_checks.gd

const Rules = preload("res://scripts/interplanetary_rules.gd")
const FleetCampaignScript = preload("res://scripts/fleet_campaign.gd")
const InterplanetaryUIScript = preload("res://scripts/interplanetary_ui.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const StoreServiceScript = preload("res://scripts/store_service.gd")

const USER_CFG_FILES := [
	"save.cfg", "save.cfg.tmp", "pilot_profile.cfg", "pilot_profile.cfg.tmp",
	"rockets.cfg", "rockets.cfg.tmp", "settings.cfg", "settings.cfg.tmp",
]
const EXPECTED_ORDER := ["I01", "I02", "I03", "I05", "I06", "I07", "I04", "I09", "I08", "I10", "I11", "I12"]
const DEEP_MAP := {
	"I03": "moon_orbit", "I04": "moon_surface", "I05": "mars_orbit", "I06": "mars_surface",
	"I07": "mercury_flyby", "I08": "venus_orbit", "I09": "jupiter_flyby", "I10": "saturn_flyby",
	"I11": "uranus_orbit", "I12": "neptune_flyby",
}
const PLAYER_SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]

var failures: Array = []
var checks_run: int = 0
var numbers: Dictionary = {}
var section_results: Dictionary = {}
var _backup: Dictionary = {}
var _main: Node = null
var _clean_seed_cache: int = -1


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)
	return ok


func near(a: float, b: float, tol: float, message: String) -> bool:
	return check(absf(a - b) <= tol, "%s (got %.6f, want %.6f, tol %.6f)" % [message, a, b, tol])


func _tick(n: int = 1) -> void:
	for i in n:
		await process_frame


func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and a.end.x > b.position.x + 0.5 and a.position.y < b.end.y - 0.5 and a.end.y > b.position.y + 0.5


func _no_bang(text: String) -> bool:
	return not text.contains("!")


func _backup_user_files() -> void:
	_backup.clear()
	for f in USER_CFG_FILES:
		if FileAccess.file_exists("user://" + f):
			_backup[f] = FileAccess.get_file_as_string("user://" + f)
	_clean_user_files()


func _clean_user_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	for f in dir.get_files():
		if USER_CFG_FILES.has(str(f)):
			dir.remove(str(f))


func _restore_user_files() -> void:
	_clean_user_files()
	for f in _backup.keys():
		var fh := FileAccess.open("user://" + str(f), FileAccess.WRITE)
		if fh != null:
			fh.store_string(str(_backup[f]))
			fh.close()
	if FileAccess.file_exists("user://save.cfg"):
		SaveStoreScript.reload_data()
	if FileAccess.file_exists("user://settings.cfg"):
		SettingsStoreScript.reload()
	else:
		SettingsStoreScript.delete_file()


func _reset_all(use_full: bool) -> void:
	if use_full:
		EntitlementsScript.set_dev_full_game_unlocked(true)
	else:
		EntitlementsScript.clear_dev_full_game_unlocked()
	_clean_user_files()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	if use_full:
		SaveStoreScript.dev_unlock_all_nodes()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	StoreServiceScript.set_in_flight(false)
	StoreServiceScript.drain_pending_messages()


func _find_preset(name: String):
	for p in RocketDesignScript.presets():
		if str(p.design_name) == name:
			return p
	return null


func _clean_seed() -> int:
	if _clean_seed_cache > 0:
		return _clean_seed_cache
	for s in range(1, 5000):
		var ok := true
		for i in range(1, 27):
			if Rules.roll_launch_failure(s, i, 6.0):
				ok = false
				break
		if ok:
			for i in range(0, 27):
				if Rules.roll_transfer_failure(s, i, false, 1.0, 0.0):
					ok = false
					break
		if ok:
			_clean_seed_cache = s
			return s
	_clean_seed_cache = 1001
	return 1001


func _new_campaign(mission_id: String, ship_name: String = "Orbit Runner", tanker_name: String = "", payload: float = 100000.0, profile: String = "", seed_value: int = -1, with_checkpoints: bool = false):
	var c = FleetCampaignScript.new()
	c.auto_checkpoint_enabled = with_checkpoints
	var ship = _find_preset(ship_name)
	var tanker = ship if tanker_name == "" else _find_preset(tanker_name)
	var s: int = _clean_seed() if seed_value < 0 else seed_value
	var ok: bool = bool(c.setup(mission_id, ship, tanker, payload, profile, s))
	return {"campaign": c, "setup_ok": ok}


func _started_campaign(mission_id: String, ship_name: String = "Orbit Runner", tanker_name: String = "", payload: float = 100000.0, profile: String = "", seed_value: int = -1, with_checkpoints: bool = false):
	var made: Dictionary = _new_campaign(mission_id, ship_name, tanker_name, payload, profile, seed_value, with_checkpoints)
	var c = made.campaign
	var ok: bool = bool(made.get("setup_ok", false)) and bool(c.launch_crew())
	return {"campaign": c, "ok": ok}


func _prepare_docked(c, with_transfer: bool = false) -> bool:
	if str(c.phase) not in ["crew_in_leo", "tanker_wait"]:
		return str(c.phase) == "docked"
	var lr: Dictionary = c.skip_to_next_event()
	if not (str(c.phase) in ["tanker_rv", "tanker_wait"] or bool(lr.get("ok", false))):
		return false
	if str(c.phase) == "tanker_wait":
		return false
	c.auto_dock()
	if str(c.phase) != "docked":
		return false
	if with_transfer:
		c.auto_transfer(1.0)
	return str(c.phase) == "docked" or str(c.phase) == "transfer_complete"


func _run_to_ready(c, allow_add: bool = true) -> bool:
	var guard := 0
	while guard < 800 and str(c.phase) != "ready_departure" and str(c.phase) != "results":
		guard += 1
		match str(c.phase):
			"crew_in_leo", "tanker_wait":
				if c.attempts_left() <= 0:
					if allow_add and c.remaining_deficit_kg() > 1.0:
						c.add_tanker_planned()
						continue
					break
				c.skip_to_next_event()
			"tanker_rv", "docking":
				c.auto_dock()
			"docked":
				c.auto_transfer(1.0)
			"transfer", "transfer_paused":
				c.auto_transfer(1.0)
			"transfer_complete":
				c.undock_active_tanker()
			_:
				break
	return str(c.phase) == "ready_departure"


func _finish_campaign(c) -> bool:
	if not _run_to_ready(c):
		return false
	if not c.can_depart():
		return false
	if not c.depart():
		return false
	var sk: Dictionary = c.skip_to_next_event()
	return str(c.phase) == "results" and bool(c.results.get("success", false))


func _manual_p_req(combo: Dictionary, mission: Dictionary, payload: float, profile_rate: float, days: float) -> float:
	var isp: float = float(combo.Is)
	var dry: float = float(combo.m_ds) + payload
	var tank: float = float(combo.m_ps)
	var reserve: float = RocketMathScript.RESERVE_FRAC * tank
	var dv_req: float = RocketMathScript.MARGIN * float(mission.dv_budget)
	var p_burn: float = (dry + reserve) * exp(dv_req / (isp * RocketMathScript.G0)) - dry
	return p_burn / exp(-profile_rate * days)


# ---------------------------------------------------------------- 1. formula

func _section_formula() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var runner = _find_preset("Orbit Runner")
	var heavy = _find_preset("Interplanetary Heavy")
	var tanker_xl = _find_preset("Tanker XL")
	var scout = _find_preset("Lunar Scout")
	var missions: Array = Rules.get_missions()
	check(missions.size() == 12, "Expected 12 interplanetary missions, got %d" % missions.size())
	check(Rules.MISSION_COUNT == 12, "Rules.MISSION_COUNT must be 12")
	var order: Array = []
	for m in Rules.get_campaign_order():
		order.append(str(m.id))
	check(order == EXPECTED_ORDER, "Campaign order mismatch: " + str(order))
	var seen_ids: Dictionary = {}
	for i in range(missions.size()):
		var m: Dictionary = missions[i]
		var mid := str(m.id)
		var lab := str(m.label)
		check(mid == "I%02d" % (i + 1), "Mission id order wrong at %d: %s" % [i, mid])
		check(lab == "M%02d" % (i + 1), "Mission label order wrong at %d: %s" % [i, lab])
		check(not seen_ids.has(mid), "Duplicate mission id " + mid)
		seen_ids[mid] = true
		check(str(Rules.get_mission(mid).id) == mid, "Lookup by id failed " + mid)
		check(str(Rules.get_mission(lab).id) == mid, "Lookup by label failed " + lab)
		if DEEP_MAP.has(mid):
			var def_id := str(DEEP_MAP[mid])
			check(str(m.base_mission_id) == def_id and str(m.def_id) == def_id, "%s must map to %s" % [mid, def_id])
			var mdef: Dictionary = MissionDefsScript.get_def(def_id)
			if Rules.DV_BUDGET_OVERRIDES.has(mid):
				near(float(m.dv_budget), float(Rules.DV_BUDGET_OVERRIDES[mid]), 0.01, "%s retuned dv_budget override" % mid)
			else:
				near(float(m.dv_budget), float(mdef.get("dv_budget", -1.0)), 0.01, "%s dv_budget must equal MissionDefs %s" % [mid, def_id])
		elif mid == "I01":
			check(str(m.base_mission_id) == "earth_orbit_01", "I01 must map to earth_orbit_01")
			near(float(m.dv_budget), RocketMathScript.dv_orbit(2), 0.01, "I01 dv_budget")
		elif mid == "I02":
			check(str(m.base_mission_id) == "earth_hop_interplanetary", "I02 base id")
			near(float(m.dv_budget), RocketMathScript.dv_orbit(2), 0.01, "I02 dv_budget must equal earth_orbit_01 orbit budget")
			check(not bool(m.trial_maps_exactly), "I02 must not map exactly to an R8 trial mission")
		check(float(m.transit_days) > 0.0 and float(m.window_days) > 0.0, "Transit/window missing for " + mid)
		check(str(m.mission_class) != "" and str(m.get("class", "")) == str(m.mission_class), "Class missing for " + mid)
		check(str(m.arrival_mode) != "", "Arrival mode missing for " + mid)
		check(Rules.arrival_flown(m) == false and Rules.arrival_on_rails(m) == true, "Arrival must be reported on rails for " + mid)
		var card: String = Rules.arrival_card_text(m)
		check(card.contains("on rails"), "Arrival card must say on rails: " + card)
		check(_no_bang(card), "Arrival card has exclamation mark")
		var leo_alt: float = float(m.leo_altitude_m)
		if mid == "I01":
			near(leo_alt, 100000.0, 0.1, "M01 keeps earth_orbit_01 100 km altitude")
		else:
			near(leo_alt, 200000.0, 0.1, "%s LEO altitude must be 200 km" % mid)
	check(missions[0].base_mission_id == "earth_orbit_01", "M01 earth_orbit_01 mapping")
	check(missions[1].base_mission_id == "earth_hop_interplanetary", "M02 base")
	# Mission constraints: arrival modes and forbidden landings.
	for m in missions:
		var mid2 := str(m.id)
		var mode := str(m.arrival_mode)
		var dest := str(m.destination)
		match mid2:
			"I01": check(bool(m.tutorial) and bool(m.returns) and bool(m.full_transfer), "M01 tutorial flags")
			"I02": check(bool(m.tutorial) and bool(m.returns) and bool(m.full_transfer) and near(float(m.transit_days), 2.0, 0.01, "M02 2-day coast"), "M02 tutorial/2-day flags")
			"I03", "I04": check(mode.contains("Propulsive"), "M03/M04 must be propulsive: " + mode)
			"I05": check(mode.contains("Aerocapture"), "M05 arrival must be aerocapture")
			"I06": check(mode.contains("Direct EDL"), "M06 arrival must be direct EDL")
			"I07": check(str(m.mission_class) == "flyby" and str(m.get("class", "")) == "flyby" and bool(m.mercury_flyby_only) and mode.contains("Flyby"), "M07 Mercury flyby only")
			"I08": check(mode.contains("Propulsive only"), "M08 must be propulsive only: " + mode)
			"I09": check(str(m.mission_class) == "flyby" and mode.contains("Flyby"), "M09 flyby")
			"I10": check(str(m.mission_class) == "flyby" and mode.contains("Flyby") and bool(m.titan_lander), "M10 Saturn flyby must include Titan lander")
			"I11": check(str(m.mission_class) == "orbit" and bool(m.probe) and mode.contains("High ellipse") and bool(m.extrapolation) and str(m.realism_tag) == "Simulation extrapolation", "M11 Uranus high ellipse + probe + extrapolation")
			"I12": check(str(m.mission_class) == "flyby" and mode.contains("Flyby") and bool(m.extrapolation) and str(m.realism_tag) == "Simulation extrapolation", "M12 Neptune flyby + extrapolation")
		if ["venus", "jupiter", "saturn", "uranus", "neptune"].has(dest):
			check(str(m.mission_class) != "landing" and str(m.mission_class) != "surface", "Forbidden landing/surface mission for " + dest)
		if dest == "mercury":
			check(str(m.mission_class) == "flyby", "Mercury must be flyby only")
	check(not bool(missions[0].extrapolation) and str(missions[0].realism_tag) != "Simulation extrapolation", "M01 must not be tagged extrapolation")
	for mid3 in ["I11", "I12"]:
		var card3: String = Rules.arrival_card_text(mid3)
		check(card3.contains("Simulation extrapolation"), "%s arrival card must show Simulation extrapolation: %s" % [mid3, card3])
	check(Rules.arrival_card_text("I10").contains("Titan lander"), "M10 arrival card must note Titan lander")
	# Existing physics / math values untouched.
	check(RocketMathScript.MARGIN == 1.05, "RocketMath.MARGIN changed")
	check(RocketMathScript.BOILOFF == 0.02, "RocketMath.BOILOFF must stay 2% for its own formula")
	check(RocketMathScript.MAX_TANKERS == 20, "RocketMath.MAX_TANKERS changed")
	check(RocketMathScript.PAYLOAD_DEFAULT == 100000, "RocketMath.PAYLOAD_DEFAULT changed")
	check(RocketMathScript.RESERVE_FRAC == 0.05, "RocketMath.RESERVE_FRAC changed")
	var legacy_orbit: Dictionary = MissionCatalogScript.get_mission("earth_orbit_01")
	near(float(legacy_orbit.get("orbit_altitude_km", 0.0)), 100.0, 0.001, "earth_orbit_01 altitude unchanged at 100 km")
	near(float(legacy_orbit.get("orbit_altitude_m", 0.0)), 100000.0, 0.1, "earth_orbit_01 altitude unchanged at 100,000 m")
	near(float(Rules.LOX_FRAC), 0.7826, 1e-9, "LOX fraction")
	near(float(Rules.CH4_FRAC), 0.2174, 1e-9, "CH4 fraction")
	near(float(Rules.LOX_FRAC + Rules.CH4_FRAC), 1.0, 1e-9, "LOX+CH4 mass split")
	# Formula across the 3 named designs x 12 missions x payload 100 t / 0 kg.
	var designs: Array = [runner, heavy, tanker_xl]
	var design_name_counts: Dictionary = {}
	var status_totals: Dictionary = {"feasible": 0, "needs_bigger_tank": 0, "needs_more_tankers": 0, "cannot_reach_orbit": 0}
	var sample_rows: Array = []
	var formula_rows: Array = []
	for design in designs:
		var dn := str(design.design_name)
		var dc: Dictionary = RocketMathScript.combo_from_design(design)
		design_name_counts[dn] = {"feasible": 0, "needs_bigger_tank": 0, "needs_more_tankers": 0, "cannot_reach_orbit": 0}
		for payload in [100000.0, 0.0]:
			for m in missions:
				var p: Dictionary = Rules.plan(m, design, design, payload)
				var expected_delivery: float = RocketMathScript.tanker_delivered(dc)
				var leo_ok: bool = RocketMathScript.orbit_ok(dc, 2, 0.0, 0.0)
				var status := str(p.get("status", ""))
				check(p.has("p_req_kg") and p.has("required_prop_kg") and p.has("deficit_kg") and p.has("tankers_needed") and p.has("n_tankers") and p.has("departure_load_kg"), "Plan missing required fields")
				check(bool(p.get("leo_ok", false)) == leo_ok, "%s LEO ok mismatch" % dn)
				near(float(p.get("delivery_kg", -1.0)), expected_delivery, 0.02, "%s delivery must come from RocketMath" % dn)
				near(float(p.get("payload_launch_kg", -1.0)), 0.0, 1e-9, "Launch payload must be 0")
				formula_rows.append({
					"design": dn, "mission": str(m.label), "payload_t": snappedf(payload / 1000.0, 0.1),
					"status": status, "feasible": bool(p.get("feasible", false)),
					"p_req_t": snappedf(float(p.get("p_req_kg", 0.0)) / 1000.0, 0.01),
					"deficit_t": snappedf(float(p.get("deficit_kg", 0.0)) / 1000.0, 0.01),
					"delivery_t": snappedf(expected_delivery / 1000.0, 0.01),
					"n": int(p.get("n_tankers", 0)),
					"message": str(p.get("message", "")),
				})
				if not leo_ok:
					check(status == "cannot_reach_orbit" and str(p.message) == "Cannot reach orbit with this rocket", "%s must report Cannot reach orbit with this rocket" % dn)
					status_totals["cannot_reach_orbit"] += 1
					design_name_counts[dn]["cannot_reach_orbit"] += 1
					continue
				if bool(p.get("tutorial", false)):
					check(status == "feasible", "%s tutorial %s must be feasible" % [dn, m.label])
					check(int(p.get("n_tankers", 0)) == 1 and int(p.get("tankers_needed", 0)) == 1, "%s %s tutorial n must be 1" % [dn, m.label])
					check(bool(p.get("full_transfer", false)) and bool(p.get("returns", false)), "%s tutorial full transfer/return" % dn)
					near(float(p.get("departure_load_kg", -1.0)), float(p.get("p_req_kg", -2.0)), 0.02, "Tutorial departure load == p_req")
					status_totals["feasible"] += 1
					design_name_counts[dn]["feasible"] += 1
				else:
					var rate: float = Rules.boiloff_rate_per_day(str(m.boiloff_profile))
					var days: float = float(m.transit_days)
					var expected_p_req: float = _manual_p_req(dc, m, payload, rate, days)
					var tank: float = float(dc.m_ps)
					var prop_left: float = RocketMathScript.prop_left_leo(dc)
					check(p.has("leo_payload_kg") and near(float(p.get("leo_payload_kg", -1.0)), payload, 0.01, "LEO payload loaded after refuelling"), "%s %s loaded payload" % [dn, m.label])
					near(float(p.get("p_req_kg", 0.0)), expected_p_req, 0.5, "%s %s payload %.0f p_req formula" % [dn, m.label, payload])
					if status == "needs_bigger_tank":
						check(expected_p_req > tank, "%s %s tank too small must have p_req > tank" % [dn, m.label])
						check(bool(p.get("tank_too_small", false)), "tank_too_small flag")
						check(str(p.message).begins_with("Tank too small: need "), "Tank-too-small message prefix: " + str(p.message))
						check(str(p.message).contains("ship holds %.1f t" % (tank / 1000.0)), "Tank-too-small holds value: " + str(p.message))
						check(str(p.get("infeasible_text", "")) == str(p.message), "Tank-too-small infeasible_text")
						status_totals["needs_bigger_tank"] += 1
						design_name_counts[dn]["needs_bigger_tank"] += 1
					elif status == "needs_more_tankers":
						check(str(p.message) == "Needs more than 20 tankers", "More-than-20 message: " + str(p.message))
						check(int(p.get("n_tankers", 0)) > 20, "More-than-20 n must be > 20")
						status_totals["needs_more_tankers"] += 1
						design_name_counts[dn]["needs_more_tankers"] += 1
					else:
						check(status == "feasible", "Unexpected status %s for %s %s" % [status, dn, m.label])
						check(expected_p_req <= tank + 0.5, "Feasible plan p_req must fit tank")
						var exp_deficit: float = maxf(0.0, expected_p_req - prop_left)
						var exp_n: int = maxi(1, int(ceil(RocketMathScript.MARGIN * exp_deficit / expected_delivery)))
						check(exp_n <= 20, "Feasible plan n must be <= 20")
						check(int(p.get("n_tankers", -1)) == exp_n, "%s %s payload %.0f n formula got %d want %d" % [dn, m.label, payload, int(p.get("n_tankers", -1)), exp_n])
						near(float(p.get("deficit_kg", 0.0)), exp_deficit, 0.5, "%s %s deficit" % [dn, m.label])
						near(float(p.get("departure_load_kg", 0.0)), expected_p_req, 0.5, "%s %s departure load == p_req" % [dn, m.label])
						check(str(p.get("message", "")) == "" and str(p.get("infeasible_text", "")) == "", "Feasible plan must not show an error message")
						status_totals["feasible"] += 1
						design_name_counts[dn]["feasible"] += 1
						if payload == 100000.0 and dn == "Orbit Runner" and str(m.id) in ["I01", "I03"]:
							sample_rows.append({"mission": m.label, "payload_t": payload / 1000.0, "p_req_t": snappedf(expected_p_req / 1000.0, 0.01), "n": exp_n, "delivery_t": snappedf(expected_delivery / 1000.0, 0.01)})
				if status != "feasible":
					check(str(p.get("infeasible_text", "")) != "", "Infeasible plan needs calm reason")
	# Explicit failure cases across designs.
	var gt20_found := false
	for m in missions:
		for payload in [100000.0, 0.0]:
			var pgt: Dictionary = Rules.plan(m, runner, tanker_xl, payload)
			if str(pgt.get("status", "")) == "needs_more_tankers":
				gt20_found = true
				check(str(pgt.message) == "Needs more than 20 tankers", "Orbit Runner + Tanker XL needs more than 20 tankers message")
				check(bool(pgt.get("leo_ok", false)), "Orbit Runner ship can reach LEO even with Tanker XL tanker")
				check(int(pgt.get("n_tankers", 0)) > 20, "n > 20 for Tanker XL tanker")
				near(float(pgt.get("delivery_kg", -1.0)), 0.0, 0.01, "Tanker XL delivery comes from RocketMath (zero)")
				break
		if gt20_found:
			break
	check(gt20_found, "Expected Needs more than 20 tankers case with Tanker XL tanker")
	var p_txl_ship: Dictionary = Rules.plan(Rules.get_mission("I05"), tanker_xl, tanker_xl, 0.0)
	check(str(p_txl_ship.status) == "cannot_reach_orbit" and str(p_txl_ship.message) == "Cannot reach orbit with this rocket", "Tanker XL must report Cannot reach orbit with this rocket")
	var p_heavy_100: Dictionary = Rules.plan(Rules.get_mission("I03"), heavy, heavy, 100000.0)
	check(str(p_heavy_100.status) == "needs_bigger_tank", "Interplanetary Heavy M03 100 t tank-too-small case")
	check(str(p_heavy_100.message).begins_with("Tank too small: need "), "Heavy M03 tank-too-small text")
	var p_scout: Dictionary = Rules.plan(Rules.get_mission("I01"), scout, scout, 100000.0)
	check(str(p_scout.status) == "cannot_reach_orbit" and str(p_scout.message) == "Cannot reach orbit with this rocket", "Lunar Scout cannot reach orbit")
	var p_runner_heavy_tanker: Dictionary = Rules.plan(Rules.get_mission("I03"), runner, heavy, 100000.0)
	var exp_n_heavy_tanker: int = maxi(1, int(ceil(1.05 * float(p_runner_heavy_tanker.deficit_kg) / float(p_runner_heavy_tanker.delivery_kg))))
	check(bool(p_runner_heavy_tanker.feasible) and int(p_runner_heavy_tanker.n_tankers) == exp_n_heavy_tanker, "Orbit Runner + Interplanetary Heavy tanker n must use real delivery")
	check(int(p_runner_heavy_tanker.n_tankers) != 10, "Tanker count must not be hard-coded (10)")
	near(float(p_runner_heavy_tanker.delivery_kg), float(p_heavy_100.delivery_kg), 0.02, "Heavy tanker delivery matches RocketMath")
	numbers["formula"] = {
		"designs": design_name_counts,
		"status_totals": status_totals,
		"orbit_runner_m03_100t": {"p_req_t": snappedf(float(Rules.plan(Rules.get_mission("I03"), runner, runner, 100000.0).p_req_kg) / 1000.0, 0.01), "n": int(Rules.plan(Rules.get_mission("I03"), runner, runner, 100000.0).n_tankers)},
		"orbit_runner_m05_0t": {"p_req_t": snappedf(float(Rules.plan(Rules.get_mission("I05"), runner, runner, 0.0).p_req_kg) / 1000.0, 0.01), "n": int(Rules.plan(Rules.get_mission("I05"), runner, runner, 0.0).n_tankers)},
		"heavy_m03_100t_message": str(p_heavy_100.message),
		"heavy_tanker_m03_n": int(p_runner_heavy_tanker.n_tankers),
		"tanker_xl_message": str(p_txl_ship.message),
		"tanker_xl_as_tanker_message": "Needs more than 20 tankers",
		"tutorial_m01_n": int(Rules.plan(Rules.get_mission("I01"), runner, runner, 100000.0).n_tankers),
		"samples": sample_rows,
		"rows": formula_rows,
	}
	print("R10 FORMULA designs=%s totals=%s runner_m03=%s runner_m05_0t=%s heavy_m03_msg=%s" % [str(design_name_counts), str(status_totals), str(numbers.formula.orbit_runner_m03_100t), str(numbers.formula.orbit_runner_m05_0t), str(p_heavy_100.message)])
	section_results["1_formula"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers.formula}


# ---------------------------------------------------------------- 2. transfer

func _section_transfer() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var runner = _find_preset("Orbit Runner")
	near(Rules.transfer_eta_seconds(100000.0, 0.5, 1.0), 200.0, 0.001, "ETA 0.5 t/s")
	near(Rules.transfer_eta_seconds(100000.0, 1.0, 1.0), 100.0, 0.001, "ETA 1.0 t/s")
	near(Rules.transfer_eta_seconds(100000.0, 2.0, 1.0), 50.0, 0.001, "ETA 2.0 t/s")
	near(Rules.transfer_eta_seconds(100000.0, 1.0, 5.0), 20.0, 0.001, "ETA warp 5")
	check(Rules.transfer_eta_seconds(100000.0, 0.5, 1.0) > Rules.transfer_eta_seconds(100000.0, 1.0, 1.0) and Rules.transfer_eta_seconds(100000.0, 1.0, 1.0) > Rules.transfer_eta_seconds(100000.0, 2.0, 1.0), "Pump rates must shorten ETA")
	var mix: Dictionary = Rules.propellant_mix(106200.0)
	near(float(mix.lox_kg), 83112.12, 0.01, "LOX split")
	near(float(mix.ch4_kg), 23087.88, 0.01, "CH4 split")
	near(float(mix.lox_kg) + float(mix.ch4_kg), 106200.0, 0.01, "LOX + CH4 total")
	var log_line: String = Rules.transfer_log_line(7, 106200.0, 83112.12, 23087.88, 25000.0)
	check(log_line == "T-07 transferred 106.2 t (83.1 LOX + 23.1 CH4); reserve 25.0 t", "Transfer log format mismatch: " + log_line)
	# Never take donor below reserve.
	var st_res: Dictionary = Rules.run_transfer(0.0, 500000.0, 100000.0, 25000.0, 90000.0, 1.0, 1.0, false, false, 0.0)
	near(float(st_res.transferred_kg), 75000.0, 0.1, "Donor reserve cap transferred")
	near(float(st_res.donor_total_kg), 25000.0, 0.1, "Donor ends at reserve")
	check(float(st_res.donor_total_kg) >= float(st_res.donor_reserve_kg) - 0.01, "Donor must never go below reserve")
	check(str(st_res.stopped_reason) in ["target", "donor_reserve"], "Donor reserve stop reason: " + str(st_res.stopped_reason))
	# Never overfill; excess vents.
	var st_full: Dictionary = Rules.run_transfer(45000.0, 50000.0, 100000.0, 25000.0, 80000.0, 2.0, 1.0, false, false, 0.0)
	check(float(st_full.receiver_total_kg) <= 50000.0 + 1e-6, "Receiver must never overfill")
	near(float(st_full.receiver_total_kg), 50000.0, 0.1, "Receiver fills to capacity")
	near(float(st_full.transferred_kg), 5000.0, 0.1, "Overfill target limited by headroom")
	check(float(st_full.vented_kg) > 0.0, "Excess propellant must vent when capacity is reached")
	near(float(st_full.receiver_lox_kg) + float(st_full.receiver_ch4_kg), float(st_full.receiver_total_kg), 0.5, "Receiver mixture totals")
	var st_rate: Dictionary = Rules.transfer_state(0.0, 500000.0, 200000.0, 25000.0, 100000.0, 1.0, 5.0, true, false, 100000.0)
	near(float(st_rate.eta_s), 20.0, 0.01, "Auto transfer at 5x ETA")
	check(bool(st_rate.auto) and near(float(st_rate.warp), 5.0, 0.001, "auto warp"), "Transfer state auto/warp flags")
	# Campaign auto transfer at 5x with real numbers.
	var c = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	check(_prepare_docked(c), "M03 tanker must dock for transfer")
	var target: float = minf(c.remaining_deficit_kg(), float(c.active_tanker().deliverable_kg))
	var state_start: Dictionary = c.start_transfer(1.0, 5.0, false, true)
	near(float(c.transfer_state.warp), 5.0, 0.001, "Campaign auto transfer warp")
	check(bool(c.transfer_state.auto) and near(float(c.transfer_state.warp), 5.0, 0.001, "Auto transfer must run at 5x"), "Auto flag on transfer state")
	near(float(state_start.eta_s), Rules.transfer_eta_seconds(target, 1.0, 5.0), 0.05, "Campaign transfer ETA")
	var st_done: Dictionary = c.run_transfer_until_done()
	check(str(c.phase) == "transfer_complete", "Auto transfer must finish at transfer_complete: " + str(c.phase))
	near(float(st_done.transferred_kg), target, 1.0, "Campaign transfer target")
	check(c.transfer_log.size() == 1, "One transfer log line expected")
	var tanker: Dictionary = c.active_tanker()
	var exp_log: String = "T-01 transferred %.1f t (%.1f LOX + %.1f CH4); reserve %.1f t" % [float(st_done.transferred_kg) / 1000.0, float(st_done.lox_transferred_kg) / 1000.0, float(st_done.ch4_transferred_kg) / 1000.0, float(tanker.reserve_kg) / 1000.0]
	check(str(c.transfer_log[0]) == exp_log, "Campaign transfer log mismatch: %s vs %s" % [str(c.transfer_log[0]), exp_log])
	check(str(c.transfer_log[0]).begins_with("T-01 transferred 38.5 t (30.1 LOX + 8.4 CH4); reserve 31.2 t"), "Real Orbit Runner M03 log numbers: " + str(c.transfer_log[0]))
	check(float(tanker.propellant_kg) >= float(tanker.reserve_kg) - 0.01, "Campaign tanker stays at or above reserve")
	near(float(tanker.propellant_kg), float(tanker.reserve_kg), 1.0, "Tanker ends at reserve after full deliverable")
	var crew: Dictionary = c.crew_ship()
	near(float(crew.propellant_lox_kg), float(crew.propellant_kg) * 0.7826, 1.0, "Crew receiver LOX mix")
	near(float(crew.propellant_ch4_kg), float(crew.propellant_kg) * 0.2174, 1.0, "Crew receiver CH4 mix")
	near(float(c.max_transfer_rate_tps), 1.0, 0.001, "Max transfer rate recorded")
	var event_found := false
	for ev in c.events:
		if str(ev.get("type", "")) == "transfer_complete" and str(ev.get("text", "")) == str(c.transfer_log[0]):
			event_found = true
	check(event_found, "Event log must hold the formatted transfer line")
	# Departure gate: never depart under p_req and never silently burn reserve.
	c.undock_active_tanker()
	check(str(c.phase) == "tanker_wait", "M03 after one tanker must wait for more tankers")
	var prop_before_depart: float = c.crew_prop_kg()
	check(not c.can_depart(), "Departure must be blocked while below p_req")
	check(not c.depart(), "depart() must refuse below p_req")
	near(c.crew_prop_kg(), prop_before_depart, 0.01, "Refused departure must not burn propellant or reserve")
	check(prop_before_depart > c.crew_reserve_kg(), "Refused departure keeps reserve untouched")
	check(str(c.calm_note).contains("Need") and str(c.calm_note).contains("add 1 tanker"), "Departure gate calm text: " + str(c.calm_note))
	# START / STOP / VENT / resume.
	var c2 = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	check(_prepare_docked(c2), "c2 dock")
	c2.start_transfer(1.0, 1.0, true, false)
	c2.step_transfer(1.0)
	check(str(c2.phase) == "transfer" and float(c2.transfer_state.transferred_kg) > 0.0, "Manual transfer should move propellant")
	c2.stop_transfer()
	check(str(c2.phase) == "transfer_paused" and bool(c2.transfer_state.paused), "STOP must pause transfer")
	c2.auto_transfer(1.0)
	check(str(c2.phase) == "transfer_complete", "Resume after STOP must finish transfer")
	var crew2: Dictionary = c2.crew_ship()
	crew2["propellant_kg"] = c2.required_prop_kg() + 7000.0
	c2._sync_propellant_mix(crew2)
	var vent_res: Dictionary = c2.vent_excess()
	check(bool(vent_res.get("ok", false)) and near(float(vent_res.get("vented_kg", 0.0)), 7000.0, 1.0, "VENT excess amount"), "VENT must report vented excess")
	near(float(crew2.propellant_kg), c2.required_prop_kg(), 0.5, "VENT must keep receiver at required p_req")
	check(float(crew2.propellant_kg) >= float(c2.plan.ship_reserve_kg), "VENT must never go below reserve")
	# Seeded leak/freeze: 2% normal, rate halved, loss 5-20 t.
	var leak_seed := -1
	var leak_detail: Dictionary = {}
	for s in range(1, 4000):
		if not Rules.roll_launch_failure(s, 1, 6.0) and Rules.roll_transfer_failure(s, 0, false, 1.0, 0.0):
			leak_seed = s
			leak_detail = Rules.roll_transfer_failure_detail(s, 0, false, 1.0, 0.0)
			break
	check(leak_seed > 0, "Expected a deterministic leak seed")
	if leak_seed > 0:
		var c3 = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", leak_seed, false).campaign
		check(_prepare_docked(c3), "leak campaign dock")
		var target3: float = minf(c3.remaining_deficit_kg(), float(c3.active_tanker().deliverable_kg))
		check(bool(leak_detail.get("failed", false)), "Leak detail must fail for chosen seed")
		check(str(leak_detail.get("kind", "")) in ["Leak", "Freeze"], "Leak kind must be Leak/Freeze")
		check(float(leak_detail.get("loss_kg", 0.0)) >= 5000.0 and float(leak_detail.get("loss_kg", 0.0)) <= 20000.0, "Leak loss must be 5-20 t")
		near(float(leak_detail.get("rate_multiplier", 0.0)), 0.5, 1e-9, "Leak halves rate")
		c3.auto_transfer(1.0)
		check(bool(c3.transfer_state.get("leak_active", false)), "Campaign transfer leak flag")
		near(float(c3.transfer_state.get("rate_scale", 1.0)), 0.5, 0.001, "Campaign leaked rate halved")
		near(float(c3.transfer_state.get("leak_loss_kg", 0.0)), float(leak_detail.loss_kg), 0.1, "Campaign leak loss matches seed")
		near(float(c3.transfer_state.transferred_kg), target3 - float(leak_detail.loss_kg), 2.0, "Leaked transfer delivers target minus 5-20 t")
		check(str(c3.phase) == "transfer_complete" and c3.transfer_log.size() == 1, "Leaked transfer still logs calmly")
		var tanker3: Dictionary = c3.active_tanker()
		check(float(tanker3.propellant_kg) >= float(tanker3.reserve_kg) - 0.01, "Leaked transfer keeps donor reserve")
		var leak_ev := false
		for ev in c3.events:
			if str(ev.get("type", "")) == "transfer_failure" and (str(ev.get("text", "")).contains("leak") or str(ev.get("text", "")).contains("freeze")):
				leak_ev = true
		check(leak_ev, "Leak/freeze event must be logged")
	# Manual 2.0 t/s held >30 s risk = 10%.
	near(Rules.transfer_failure_rate(false, 1.0, 0.0), 0.02, 1e-9, "Normal transfer failure rate")
	near(Rules.transfer_failure_rate(true, 2.0, 31.0), 0.10, 1e-9, "Manual 2.0 t/s held over 30 s rate")
	near(Rules.transfer_failure_rate(true, 2.0, 30.0), 0.02, 1e-9, "Manual 2.0 t/s at 30 s stays 2%")
	near(Rules.transfer_failure_rate(true, 0.5, 120.0), 0.02, 1e-9, "Manual low rate stays 2%")
	numbers["transfer"] = {
		"eta_s": {"pump_0.5": Rules.transfer_eta_seconds(100000.0, 0.5, 1.0), "pump_1.0": Rules.transfer_eta_seconds(100000.0, 1.0, 1.0), "pump_2.0": Rules.transfer_eta_seconds(100000.0, 2.0, 1.0), "warp5": Rules.transfer_eta_seconds(100000.0, 1.0, 5.0)},
		"log_example": log_line,
		"campaign_log": str(c.transfer_log[0]) if not c.transfer_log.is_empty() else "",
		"reserve_cap_transferred_t": snappedf(float(st_res.transferred_kg) / 1000.0, 0.01),
		"reserve_left_t": snappedf(float(st_res.donor_total_kg) / 1000.0, 0.01),
		"overfill_vented_t": snappedf(float(st_full.vented_kg) / 1000.0, 0.01),
		"leak_seed": leak_seed,
		"leak_loss_t": snappedf(float(leak_detail.get("loss_kg", 0.0)) / 1000.0, 0.01) if leak_seed > 0 else 0.0,
		"leak_kind": str(leak_detail.get("kind", "")) if leak_seed > 0 else "",
	}
	print("R10 TRANSFER log='%s' campaign='%s' pump_eta=[%.1f,%.1f,%.1f] warp5_eta=%.1f leak_seed=%d loss=%.1ft" % [log_line, str(numbers.transfer.campaign_log), 200.0, 100.0, 50.0, 20.0, leak_seed, float(numbers.transfer.leak_loss_t)])
	section_results["2_transfer"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers.transfer}


# ---------------------------------------------------------------- 3. docking

func _section_docking() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var ready_s: String = Rules.PORT_READY
	var soft_s: String = Rules.PORT_SOFT_CAPTURE
	var hard_s: String = Rules.PORT_HARD_DOCK
	var dmg_s: String = Rules.PORT_DAMAGED
	check([ready_s, soft_s, hard_s, dmg_s] == ["Ready", "Soft capture", "Hard dock", "Damaged"], "Port state names")
	var g_out: Dictionary = Rules.docking_gate("auto", 10001.0, 0.05, 0.03, 0.4)
	check(not bool(g_out.gate_ok) and str(g_out.port_state) == ready_s and not bool(g_out.in_range), "Range > 10 km must stay outside gate")
	var g_auto_ok: Dictionary = Rules.docking_gate("auto", 50.0, 0.10, 0.08, 1.0)
	check(bool(g_auto_ok.gate_ok) and str(g_auto_ok.port_state) == soft_s, "Auto gate valid edge must soft capture")
	near(float(g_auto_ok.hold_s), 30.0, 1e-9, "Auto hold 30 s")
	near(float(g_auto_ok.hard_dock_s), 2.0, 1e-9, "Hard dock 2 s")
	check(not bool(Rules.docking_gate("auto", 10000.0, 0.101, 0.0, 0.0).gate_ok), "Auto closing 0.101 must fail")
	check(bool(Rules.docking_gate("auto", 10000.0, 0.10, 0.0, 0.0).gate_ok), "Auto closing 0.10 must pass")
	check(not bool(Rules.docking_gate("auto", 50.0, 0.05, 0.081, 0.0).gate_ok), "Auto lateral 0.081 must fail")
	check(bool(Rules.docking_gate("auto", 50.0, 0.05, 0.08, 0.0).gate_ok), "Auto lateral 0.08 must pass")
	check(not bool(Rules.docking_gate("auto", 50.0, 0.05, 0.0, 1.01).gate_ok), "Auto angle 1.01 must fail")
	check(bool(Rules.docking_gate("auto", 50.0, 0.05, 0.0, 1.0).gate_ok), "Auto angle 1.0 must pass")
	# Manual edges.
	var g_man_ok: Dictionary = Rules.docking_gate("manual", 50.0, 0.15, 0.20, 3.0)
	check(bool(g_man_ok.gate_ok) and near(float(g_man_ok.hold_s), 1.5, 1e-9, "Manual 1.5 s hold") and near(float(g_man_ok.window_min_s), 60.0, 1e-9, "Manual window min 60 s") and near(float(g_man_ok.window_max_s), 120.0, 1e-9, "Manual window max 120 s"), "Manual valid upper edges")
	check(bool(Rules.docking_gate("manual", 50.0, 0.05, 0.0, 0.0).gate_ok), "Manual closing 0.05 must pass")
	check(not bool(Rules.docking_gate("manual", 50.0, 0.049, 0.0, 0.0).gate_ok), "Manual closing 0.049 must fail")
	check(not bool(Rules.docking_gate("manual", 50.0, 0.151, 0.0, 0.0).gate_ok), "Manual closing 0.151 must fail")
	check(not bool(Rules.docking_gate("manual", 50.0, 0.10, 0.201, 0.0).gate_ok), "Manual lateral 0.201 must fail")
	check(bool(Rules.docking_gate("manual", 50.0, 0.10, 0.20, 0.0).gate_ok), "Manual lateral 0.20 must pass")
	check(not bool(Rules.docking_gate("manual", 50.0, 0.10, 0.0, 3.01).gate_ok), "Manual angle 3.01 must fail")
	check(bool(Rules.docking_gate("manual", 50.0, 0.10, 0.0, 3.0).gate_ok), "Manual angle 3.0 must pass")
	# Bounce and damage boundaries.
	var g_bounce_edge: Dictionary = Rules.docking_gate("auto", 50.0, 0.35, 0.0, 0.0)
	check(not bool(g_bounce_edge.bounce) and not bool(g_bounce_edge.damage) and not bool(g_bounce_edge.gate_ok), "0.35 m/s is over gate but not a bounce")
	var g_bounce: Dictionary = Rules.docking_gate("auto", 50.0, 0.351, 0.0, 0.0)
	check(bool(g_bounce.bounce) and not bool(g_bounce.damage) and str(g_bounce.port_state) == ready_s, "0.351 m/s must bounce with no damage")
	var g_bounce_deg: Dictionary = Rules.docking_gate("auto", 50.0, 0.05, 0.0, 6.01)
	check(bool(g_bounce_deg.bounce) and not bool(g_bounce_deg.damage), "6.01 deg must bounce")
	check(not bool(Rules.docking_gate("auto", 50.0, 0.05, 0.0, 6.0).bounce), "6.0 deg is over gate but not bounce")
	check(float(g_bounce.retry_hours) >= 1.0 and float(g_bounce.retry_hours) <= 2.0, "Bounce retry +1-2 h")
	var g_dmg_edge: Dictionary = Rules.docking_gate("auto", 50.0, 0.50, 0.0, 0.0)
	check(bool(g_dmg_edge.bounce) and not bool(g_dmg_edge.damage), "0.50 m/s bounces but does not damage")
	var g_dmg: Dictionary = Rules.docking_gate("auto", 50.0, 0.501, 0.0, 0.0)
	check(bool(g_dmg.damage) and str(g_dmg.port_state) == dmg_s and not bool(g_dmg.can_transfer), "0.501 m/s damages port")
	var g_dmg_deg: Dictionary = Rules.docking_gate("auto", 50.0, 0.05, 0.0, 10.01)
	check(bool(g_dmg_deg.damage) and str(g_dmg_deg.port_state) == dmg_s, "10.01 deg damages port")
	check(not bool(Rules.docking_gate("auto", 50.0, 0.05, 0.0, 10.0).damage), "10.0 deg is over gate but not damage")
	var pdr_t: Dictionary = Rules.port_damage_result("tanker")
	check(not bool(pdr_t.fails_mission) and not bool(pdr_t.can_transfer) and int(pdr_t.add_tankers) == 1 and near(float(pdr_t.delay_days), 6.0, 0.01, "Port damage tanker delay"), "Tanker port damage replace +1 tanker +6 d")
	var pdr_c: Dictionary = Rules.port_damage_result("crewed")
	check(bool(pdr_c.fails_mission) and not bool(pdr_c.can_transfer), "Crewed port damage fails mission")
	# Pure step progression: auto 30 s hold + 2 s hard dock; manual 1.5 s hold + 2 s.
	var s_auto: Dictionary = {"mode": "auto", "range_m": 50.0, "closing_mps": 0.05, "lateral_mps": 0.03, "angle_deg": 0.4}
	s_auto = Rules.step_docking(s_auto, 29.9)
	check(str(s_auto.port_state) == soft_s and not bool(s_auto.get("hard_done", false)), "Auto dock before 30 s is soft capture")
	s_auto = Rules.step_docking(s_auto, 2.1)
	check(str(s_auto.port_state) == hard_s and bool(s_auto.can_transfer), "Auto dock after 32 s is hard dock")
	var s_man: Dictionary = {"mode": "manual", "range_m": 50.0, "closing_mps": 0.10, "lateral_mps": 0.10, "angle_deg": 2.0}
	s_man = Rules.step_docking(s_man, 1.4)
	check(str(s_man.port_state) == soft_s and not bool(s_man.get("hard_done", false)), "Manual before 1.5 s hold is soft capture")
	s_man = Rules.step_docking(s_man, 0.1)
	check(str(s_man.port_state) == soft_s and not bool(s_man.get("hard_done", false)), "Manual hold 1.5 s still needs 2 s hard dock")
	s_man = Rules.step_docking(s_man, 2.0)
	check(str(s_man.port_state) == hard_s and bool(s_man.can_transfer), "Manual dock completes at 1.5 s hold + 2 s hard dock")
	# Campaign auto dock, manual dock, abort to 50 m hold.
	var c_auto = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	c_auto.skip_to_next_event()
	check(str(c_auto.phase) == "tanker_rv", "Auto dock setup tanker_rv")
	var day_before: float = c_auto.day
	c_auto.auto_dock()
	check(str(c_auto.phase) == "docked" and str(c_auto.dock_state.get("port_state", "")) == hard_s, "Campaign auto dock hard docked")
	check(absf(c_auto.day - day_before) * 86400.0 >= 31.9 and absf(c_auto.day - day_before) * 86400.0 <= 32.2, "Auto dock takes 30 s + 2 s")
	check(c_auto.max_docking_error_m > 0.0 and c_auto.max_docking_error_deg > 0.0, "Docking error recorded")
	var c_man = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	c_man.skip_to_next_event()
	c_man.manual_dock(0.10, 0.05, 1.0)
	check(str(c_man.phase) == "docked" and str(c_man.dock_state.get("port_state", "")) == hard_s, "Campaign manual dock hard docked")
	# Manual translation controls adjust closing, lateral and angle, then hold + hard dock.
	var c_adj = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	c_adj.skip_to_next_event()
	c_adj.start_docking("manual", 50.0, 0.10, 0.05, 1.0)
	c_adj.adjust_docking("closing_mps", 0.01)
	c_adj.adjust_docking("lateral_mps", -0.02)
	c_adj.adjust_docking("angle_deg", 0.5)
	near(float(c_adj.dock_state.closing_mps), 0.11, 1e-6, "Manual closing adjustment")
	near(float(c_adj.dock_state.lateral_mps), 0.03, 1e-6, "Manual lateral adjustment")
	near(float(c_adj.dock_state.angle_deg), 1.5, 1e-6, "Manual angle adjustment")
	c_adj.step_docking(Rules.MANUAL_HOLD_S + Rules.HARD_DOCK_S)
	check(str(c_adj.phase) == "docked" and str(c_adj.dock_state.port_state) == hard_s, "Manual adjustments then hold hard dock")
	var c_abort = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	c_abort.skip_to_next_event()
	c_abort.start_docking("manual", 50.0, 0.10, 0.05, 1.0)
	c_abort.abort_docking()
	check(str(c_abort.phase) == "tanker_rv" and near(float(c_abort.dock_state.range_m), 50.0, 0.01, "Abort hold range 50 m") and near(float(c_abort.dock_state.closing_mps), 0.0, 0.01, "Abort closing 0") and str(c_abort.dock_state.port_state) == ready_s, "Abort returns to 50 m hold")
	# Bounce: +1-2 h retry, no damage, tanker still usable.
	var c_b = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	c_b.skip_to_next_event()
	var b_day: float = c_b.day
	var b_planned: int = c_b.tankers_planned
	c_b.start_docking("manual", 50.0, 0.36, 0.05, 1.0)
	c_b.step_docking(3.5)
	var delay_h: float = (c_b.day - b_day) * 24.0
	check(str(c_b.phase) == "tanker_rv" and c_b.tankers_lost == 0 and c_b.tankers_damaged == 0 and c_b.tankers_planned == b_planned, "Bounce must not damage or replace tanker")
	check(delay_h >= 1.0 - 0.01 and delay_h <= 2.0 + 0.01, "Bounce retry delay +1-2 h: %.2f" % delay_h)
	check(not bool(c_b.active_tanker().get("damaged", true)), "Bounced tanker stays usable")
	# Tanker port damage: cannot transfer, replace +1 tanker +6 d.
	var c_d = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	c_d.skip_to_next_event()
	var d_planned: int = c_d.tankers_planned
	var d_day: float = c_d.day
	c_d.start_docking("manual", 50.0, 0.51, 0.05, 1.0)
	c_d.step_docking(3.5)
	check(str(c_d.phase) == "tanker_wait", "Tanker port damage returns to wait for replacement: " + str(c_d.phase))
	check(c_d.tankers_lost == 1 and c_d.tankers_damaged == 1 and c_d.tankers_planned == d_planned + 1, "Tanker port damage +1 tanker, counted lost/damaged")
	near(c_d.next_tanker_day, d_day + 6.0, 0.001, "Tanker port damage +6 d")
	check(str(c_d.calm_note).contains("replace tanker") and str(c_d.calm_note).contains("+6 d"), "Tanker port damage calm text: " + str(c_d.calm_note))
	check(c_d.active_tanker().is_empty(), "Damaged tanker cleared from gate")
	# Crewed port damage fails mission.
	var c_c = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	c_c.skip_to_next_event()
	c_c.start_docking("manual", 50.0, 0.51, 0.05, 1.0)
	c_c.step_docking(3.5, "crewed")
	check(str(c_c.phase) == "results" and bool(c_c.results.get("success", true)) == false, "Crewed port damage must fail mission")
	check(str(c_c.results.get("port_damage", "")) == "crewed" and str(c_c.results.get("calm_text", "")).contains("Crewed port damaged"), "Crewed port damage result text")
	check(bool(c_c.results.get("arrival_flown", true)) == false and bool(c_c.results.get("arrival_on_rails", false)) == true, "Crewed port damage must not claim flown arrival")
	numbers["docking"] = {
		"auto_hold_s": 30.0, "manual_hold_s": 1.5, "hard_dock_s": 2.0,
		"bounce_closing_mps": 0.35, "damage_closing_mps": 0.50,
		"bounce_angle_deg": 6.0, "damage_angle_deg": 10.0,
		"bounce_retry_hours": snappedf(delay_h, 0.01),
		"tanker_damage_replace_days": 6.0,
		"port_states": [ready_s, soft_s, hard_s, dmg_s],
	}
	print("R10 DOCKING auto_hold=30 hard=2 manual_hold=1.5 bounce_retry=%.1fh tanker_damage=+1_tanker/+6d crewed_damage=fail" % delay_h)
	section_results["3_docking"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers.docking}


# ---------------------------------------------------------------- 4. boil-off + warp

func _section_boiloff_warp() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var runner = _find_preset("Orbit Runner")
	near(Rules.boiloff_rate_per_day("active"), 0.0005, 1e-12, "Active boil-off rate")
	near(Rules.boiloff_rate_per_day("passive"), 0.005, 1e-12, "Passive boil-off rate")
	near(Rules.boiloff_rate_per_day("outer"), 0.0, 1e-12, "Outer cruise rate")
	check(RocketMathScript.BOILOFF == 0.02, "RocketMath 2% table value must stay unchanged")
	check(Rules.boiloff_rate_per_day("active") < Rules.boiloff_rate_per_day("passive") and Rules.boiloff_rate_per_day("outer") == 0.0, "Boil-off profile ordering")
	var active_loss: Dictionary = {}
	var passive_loss: Dictionary = {}
	for days in [1.0, 100.0, 1000.0]:
		var ra: float = Rules.boiloff_remaining_kg(100000.0, days, "active")
		var rp: float = Rules.boiloff_remaining_kg(100000.0, days, "passive")
		var ro: float = Rules.boiloff_remaining_kg(100000.0, days, "outer")
		near(ra, 100000.0 * exp(-0.0005 * days), 0.01, "Active remaining %.0f d" % days)
		near(rp, 100000.0 * exp(-0.005 * days), 0.01, "Passive remaining %.0f d" % days)
		near(ro, 100000.0, 1e-9, "Outer cruise keeps propellant %.0f d" % days)
		near(Rules.boiloff_loss_kg(100000.0, days, "active"), 100000.0 - ra, 0.01, "Active loss %.0f d" % days)
		near(Rules.boiloff_loss_kg(100000.0, days, "passive"), 100000.0 - rp, 0.01, "Passive loss %.0f d" % days)
		check(ra > rp, "Active must retain more than passive on day %.0f" % days)
		active_loss[str(int(days))] = snappedf(100000.0 - ra, 0.01)
		passive_loss[str(int(days))] = snappedf(100000.0 - rp, 0.01)
	# Warp ladder.
	check(Rules.warp_ladder() == [1.0, 10.0, 100.0, 1000.0, 10000.0, 100000.0, 1000000.0, 10000000.0], "Warp ladder mismatch: " + str(Rules.warp_ladder()))
	check(Rules.warp_allowed(1.0, {}) and Rules.warp_allowed(10000000.0, {}), "Free cruise warp ladder allowed")
	check(not Rules.warp_allowed(5.0, {}), "5x is not on the warp ladder")
	check(Rules.warp_allowed(10.0, {"phase": "burn", "thrusting": true}) and not Rules.warp_allowed(100.0, {"phase": "burn", "thrusting": true}), "Burn physical warp max 10")
	check(not Rules.warp_allowed(10.0, {"phase": "docking"}) and not Rules.warp_allowed(10.0, {"docking": true}), "No warp during docking")
	check(not Rules.warp_allowed(10.0, {"phase": "entry"}) and not Rules.warp_allowed(10.0, {"entry": true}), "No warp during entry")
	check(not Rules.warp_allowed(10.0, {"phase": "landing", "altitude_m": 9999.0}) and Rules.warp_allowed(10.0, {"phase": "landing", "altitude_m": 10000.0}), "No warp below 10 km during landing")
	check(Rules.warp_allowed(1.0, {"phase": "docking"}) and Rules.warp_allowed(1.0, {"phase": "landing", "altitude_m": 100.0}), "1x always allowed")
	near(Rules.warp_auto_stop_time(1000.0, 0.0), 990.0, 1e-9, "Auto-stop at events lead")
	near(Rules.skip_to_next_event_hours(0.0, 3600.0), 1.0, 1e-9, "Skip hours")
	# Passive plan burns more propellant than active for the same mission.
	var p_act: Dictionary = Rules.plan(Rules.get_mission("I03"), runner, runner, 100000.0, "active")
	var p_pas: Dictionary = Rules.plan(Rules.get_mission("I03"), runner, runner, 100000.0, "passive")
	var p_out: Dictionary = Rules.plan(Rules.get_mission("I03"), runner, runner, 100000.0, "outer")
	check(float(p_pas.p_req_kg) > float(p_act.p_req_kg) and float(p_act.p_req_kg) > float(p_out.p_req_kg), "Passive p_req must exceed active and outer")
	# Full M05 Mars Orbit active-boil-off campaign (8 tankers, 210 d cruise).
	var m05 = _started_campaign("I05", "Orbit Runner", "", 0.0, "", _clean_seed(), false).campaign
	check(_finish_campaign(m05), "M05 active-boil-off campaign must finish green")
	var expected_boil_est: float = float(m05.plan.p_req_kg) * (1.0 - exp(-0.0005 * 210.0))
	check(float(m05.boiloff_kg) > 30000.0, "M05 active boil-off must be measured (>30 t): %.1f" % (float(m05.boiloff_kg) / 1000.0))
	near(float(m05.results.get("boiloff_kg", 0.0)), float(m05.boiloff_kg), 0.5, "M05 results boil-off")
	check(absf(float(m05.boiloff_kg) - expected_boil_est) < 5000.0, "M05 boil-off near plan estimate")
	near(float(m05.results.get("remaining_t", 0.0)), float(m05.plan.ship_reserve_kg) / 1000.0, 0.01, "M05 arrives on reserve")
	check(bool(m05.results.get("success", false)) and str(m05.results.get("arrival_mode", "")).contains("Aerocapture"), "M05 arrival mode result")
	# Full M09 Jupiter Flyby outer-cruise campaign: zero boil-off across 1000 d.
	var m09 = _started_campaign("I09", "Orbit Runner", "", 0.0, "", _clean_seed(), false).campaign
	check(_finish_campaign(m09), "M09 outer-cruise campaign must finish green")
	near(float(m09.boiloff_kg), 0.0, 1e-9, "Outer cruise boil-off must be zero")
	check(int(m09.transfer_log.size()) == int(m09.plan.n_tankers), "M09 one transfer log per planned tanker")
	check(int(m09.plan.n_tankers) == 9, "M09 orbit runner 0 kg needs 9 tankers (got %d)" % int(m09.plan.n_tankers))
	check(str(m09.results.arrival_card).contains("Jupiter Flyby") and str(m09.results.arrival_card).contains("on rails"), "M09 arrival card")
	# Boil-off overrun advice and failure at arrival.
	var c_ov = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	check(_run_to_ready(c_ov), "Overrun setup to ready")
	c_ov.depart()
	var crew_ov: Dictionary = c_ov.crew_ship()
	crew_ov["propellant_kg"] = 300000.0
	c_ov._sync_propellant_mix(crew_ov)
	c_ov.skip_to_next_event()
	check(str(c_ov.phase) == "results" and bool(c_ov.results.get("success", true)) == false, "Boil-off overrun must fail arrival calmly")
	check(str(c_ov.results.get("calm_text", "")) == "Boil-off overrun: add one tanker or active cooling", "Boil-off overrun advice text: " + str(c_ov.results.get("calm_text", "")))
	numbers["boiloff_warp"] = {
		"active_loss_1_100_1000_days_t": active_loss,
		"passive_loss_1_100_1000_days_t": passive_loss,
		"outer_rate": 0.0,
		"m05_active_boiloff_t": snappedf(float(m05.boiloff_kg) / 1000.0, 0.01),
		"m05_remaining_t": snappedf(float(m05.results.get("remaining_t", 0.0)), 0.01),
		"m09_outer_boiloff_t": snappedf(float(m09.boiloff_kg) / 1000.0, 0.01),
		"m09_tankers": int(m09.plan.n_tankers),
		"overrun_text": str(c_ov.results.get("calm_text", "")),
		"warp_ladder": Rules.warp_ladder(),
	}
	print("R10 BOILOFF active_loss=%s passive_loss=%s m05_boiloff=%.1ft m09_outer=%.2ft overrun='%s'" % [str(active_loss), str(passive_loss), float(m05.boiloff_kg) / 1000.0, float(m09.boiloff_kg) / 1000.0, str(c_ov.results.get("calm_text", ""))])
	section_results["4_boiloff_warp"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers.boiloff_warp}


# ---------------------------------------------------------------- 5. cadence + failures

func _section_cadence_failures() -> void:
	var f_before := failures.size()
	_reset_all(true)
	near(Rules.TANKER_SPACING_DAYS, 6.0, 1e-9, "Tanker spacing 6 days")
	near(Rules.launch_failure_rate(3.0), 0.05, 1e-9, "Launch fail 5% when spacing < 6 d")
	near(Rules.launch_failure_rate(5.999), 0.05, 1e-9, "Launch fail 5% just under 6 d")
	near(Rules.launch_failure_rate(6.0), 0.02, 1e-9, "Launch fail 2% at 6 d spacing")
	near(Rules.launch_failure_rate(7.0), 0.02, 1e-9, "Launch fail 2% over 6 d spacing")
	var counts := {
		"launch_2pct_1000": Rules.launch_failure_count(42, 1000, 6.0),
		"launch_5pct_1000": Rules.launch_failure_count(42, 1000, 3.0),
		"transfer_2pct_1000": Rules.transfer_failure_count(42, 1000, false, 1.0, 0.0),
		"transfer_10pct_manual_1000": Rules.transfer_failure_count(42, 1000, true, 2.0, 31.0),
	}
	check(int(counts.launch_2pct_1000) == Rules.launch_failure_count(42, 1000, 6.0), "Seeded launch count must be deterministic")
	check(int(counts.transfer_2pct_1000) == Rules.transfer_failure_count(42, 1000, false, 1.0, 0.0), "Seeded transfer count must be deterministic")
	check(int(counts.launch_2pct_1000) >= 8 and int(counts.launch_2pct_1000) <= 50, "Launch 2%% count outside range: %d" % int(counts.launch_2pct_1000))
	check(int(counts.launch_5pct_1000) >= 30 and int(counts.launch_5pct_1000) <= 85, "Launch 5%% count outside range: %d" % int(counts.launch_5pct_1000))
	check(int(counts.transfer_2pct_1000) >= 6 and int(counts.transfer_2pct_1000) <= 50, "Transfer 2%% count outside range: %d" % int(counts.transfer_2pct_1000))
	check(int(counts.transfer_10pct_manual_1000) >= 65 and int(counts.transfer_10pct_manual_1000) <= 140, "Manual 10%% count outside range: %d" % int(counts.transfer_10pct_manual_1000))
	check(int(counts.launch_5pct_1000) > int(counts.launch_2pct_1000), "5% fast spacing must fail more often than 2% normal spacing")
	check(int(counts.transfer_10pct_manual_1000) > int(counts.transfer_2pct_1000), "Manual 2.0 t/s held risk must exceed normal transfer risk")
	# Cadence: first three tankers launch on days 6, 12, 18 with real transfer/undock between.
	var c = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", _clean_seed(), false).campaign
	check(str(c.phase) == "crew_in_leo" and near(float(c.next_tanker_day), 6.0, 1e-9, "First tanker due day 6"), "Crew launch cadence start")
	var launch_days: Array = []
	for k in 3:
		c.skip_to_next_event()
		launch_days.append(float(c.day))
		check(str(c.phase) == "tanker_rv", "Tanker %d should reach rendezvous" % (k + 1))
		c.auto_dock()
		c.auto_transfer(1.0)
		c.undock_active_tanker()
		if k < 2:
			check(str(c.phase) == "tanker_wait", "Tanker %d wait for next" % (k + 1))
	near(float(launch_days[0]), 6.0, 0.001, "Tanker 1 launch day")
	near(float(launch_days[1]), 12.0, 0.001, "Tanker 2 launch day")
	near(float(launch_days[2]), 18.0, 0.001, "Tanker 3 launch day")
	near(float(launch_days[1]) - float(launch_days[0]), 6.0, 0.001, "Tanker spacing 1-2")
	near(float(launch_days[2]) - float(launch_days[1]), 6.0, 0.001, "Tanker spacing 2-3")
	check(str(c.phase) == "tanker_wait", "Next tanker still due after three")
	for ev in c.events:
		var et := str(ev.get("type", ""))
		check(not et.contains("life") and not et.contains("radiation"), "No life-support/radiation random failure event")
		check(not str(ev.get("text", "")).contains("life support") and not str(ev.get("text", "")).to_lower().contains("radiation"), "No life-support/radiation failure copy")
	# Early launch spacing <6 uses 5% and adds spare +1 tanker +6 d.
	var fast_seed := -1
	for s in range(1, 4000):
		if Rules.roll_launch_failure(s, 1, 3.0) and not Rules.roll_launch_failure(s, 1, 6.0):
			fast_seed = s
			break
	check(fast_seed > 0, "Expected a deterministic fast-spacing failure seed")
	if fast_seed > 0:
		var c_fast = _started_campaign("I03", "Orbit Runner", "", 100000.0, "", fast_seed, false).campaign
		var planned_before: int = c_fast.tankers_planned
		var res_fast: Dictionary = c_fast.launch_next_tanker(3.0)
		check(bool(res_fast.get("failed", false)) and not bool(res_fast.get("ok", true)), "Fast spacing seed must fail launch")
		check(c_fast.tankers_lost == 1 and c_fast.tankers_planned == planned_before + 1, "Launch failure adds spare +1 tanker")
		near(c_fast.next_tanker_day, c_fast.day + 6.0, 1e-6, "Launch failure adds +6 d to next tanker")
		check(str(c_fast.calm_note) == "" and str(res_fast.get("text", "")).contains("Spare tanker added"), "Launch failure calm spare message")
		var ev_rate := 0.0
		for ev in c_fast.events:
			if str(ev.get("type", "")) == "tanker_launch_failed":
				ev_rate = float(ev.get("rate", 0.0))
		near(ev_rate, 0.05, 1e-9, "Early launch event must record 5% rate")
	check(c.tankers_lost == 0 and c.tankers_damaged == 0, "Clean seed cadence must have no random failures")
	numbers["cadence_failures"] = {
		"counts_per_1000_seed42": counts,
		"launch_days": launch_days,
		"spacing_days": 6.0,
		"fast_seed": fast_seed,
		"fast_failure_rate": 0.05,
		"normal_failure_rate": 0.02,
		"manual_2t_30s_rate": 0.10,
	}
	print("R10 CADENCE_FAILURES counts=%s launch_days=%s fast_seed=%d" % [str(counts), str(launch_days), fast_seed])
	section_results["5_cadence_failures"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers.cadence_failures}


# ---------------------------------------------------------------- 6. missions / trial

func _section_missions_trial() -> void:
	var f_before := failures.size()
	_reset_all(false)
	check(not EntitlementsScript.is_full_unlocked(), "Trial state expected")
	var views: Array = Rules.missions_view()
	check(views.size() == 12, "Trial views count")
	var unlocked_count := 0
	for v in views:
		if bool(v.get("unlocked", false)):
			unlocked_count += 1
			check(str(v.id) == "I01", "Only I01 may be unlocked in trial, got " + str(v.id))
		else:
			check(str(v.get("lock_reason", "")) == "Locked in full game", "Calm lock reason wrong: " + str(v.get("lock_reason", "")))
		check(str(v.get("lock_reason", "")) == "" or _no_bang(str(v.get("lock_reason", ""))), "Lock reason must be calm")
		check(_no_bang(Rules.mission_list_line(v)), "Mission list line must have no exclamation mark")
	check(unlocked_count == 1, "Trial must unlock exactly M01, got %d" % unlocked_count)
	check(Rules.is_mission_unlocked("I01") and Rules.is_mission_unlocked("M01"), "M01 unlocked in trial")
	check(not Rules.is_mission_unlocked("I02") and not Rules.is_mission_unlocked("M02"), "M02 locked in trial despite same dv")
	for mid in ["I03", "I04", "I05", "I06", "I07", "I08", "I09", "I10", "I11", "I12"]:
		check(not Rules.is_mission_unlocked(mid), mid + " must be locked in trial")
	check(bool(Rules.get_mission("I01").trial_maps_exactly), "M01 maps exactly to R8 trial earth_orbit_01")
	check(not bool(Rules.get_mission("I02").trial_maps_exactly), "M02 must not map exactly to an R8 trial mission")
	var runner = _find_preset("Orbit Runner")
	var made = _new_campaign("I02", "Orbit Runner", "", 100000.0, "", _clean_seed(), false)
	check(not bool(made.setup_ok) and str(made.campaign.phase) == "locked" and str(made.campaign.calm_note) == "Locked in full game", "Trial campaign start must stay locked calmly")
	var made_ok = _new_campaign("I01", "Orbit Runner", "", 100000.0, "", _clean_seed(), false)
	check(bool(made_ok.setup_ok) and str(made_ok.campaign.phase) == "ready", "M01 tutorial available in trial")
	# R8 trial free missions and builder/autopilot/Free Flight untouched.
	check(EntitlementsScript.is_mission_unlocked("earth_coastal_01") and EntitlementsScript.is_mission_unlocked("earth_orbit_01") and EntitlementsScript.is_mission_unlocked("moon_touchdown"), "R8 trial missions unchanged")
	check(MissionCatalogScript.get_default_id() == "earth_orbit_01" and EntitlementsScript.is_mission_unlocked(MissionCatalogScript.get_default_id()), "Free Flight default mission stays available in trial")
	check(EntitlementsScript.TRIAL_MISSIONS == ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"], "TRIAL_MISSIONS unchanged")
	# Trial UI rows: only M01 enabled, locked reason shown calmly; autopilot toggle exists.
	var ui = InterplanetaryUIScript.new()
	get_root().add_child(ui)
	await _tick(2)
	ui.set_ship_design(runner)
	ui.open("", true)
	ui.size = Vector2(1280, 720)
	ui.position = Vector2.ZERO
	ui.apply_layout(Vector2(1280, 720))
	ui.refresh()
	await _tick(2)
	var locked_rows := 0
	for mid2 in Rules.IDS:
		var rb := ui.find_child("MissionRow_" + str(mid2), true, false) as Button
		check(rb != null, "Mission row missing " + str(mid2))
		if rb == null:
			continue
		if str(mid2) == "I01":
			check(not rb.disabled, "M01 mission row must be enabled in trial")
		else:
			check(rb.disabled, str(mid2) + " mission row must be disabled in trial")
			check(rb.text.contains("Locked in full game"), str(mid2) + " row must show calm lock reason")
			locked_rows += 1
	check(locked_rows == 11, "Trial should lock 11 mission rows, got %d" % locked_rows)
	var auto_btn := ui.find_child("BtnAutopilotToggle", true, false) as Button
	check(auto_btn != null and not auto_btn.disabled and auto_btn.text == "AUTOPILOT: ON", "Autopilot toggle must stay available and default on in trial")
	if auto_btn != null:
		auto_btn.pressed.emit()
		await _tick(1)
		check(auto_btn.text == "AUTOPILOT: OFF" and not bool(ui._autopilot_pref), "Autopilot toggle must allow manual option")
		auto_btn.pressed.emit()
		await _tick(1)
		check(auto_btn.text == "AUTOPILOT: ON" and bool(ui._autopilot_pref), "Autopilot toggle returns to on")
	check(ui.find_child("BtnBuildRocket", true, false) == null, "Builder is in Mission Control, not the fleet overlay") # availability covered in menu integration
	check(ui.find_child("LblPlanRealism", true, false) != null, "Realism tag label present")
	ui.queue_free()
	await _tick(2)
	# Full unlock opens all 12; M11/M12 extrapolation visible.
	EntitlementsScript.set_dev_full_game_unlocked(true)
	for v in Rules.missions_view():
		check(bool(v.unlocked) and str(v.lock_reason) == "", "Full unlock must unlock " + str(v.id))
	check(Rules.mission_lock_reason("I11") == "" and Rules.is_mission_unlocked("I12"), "M11/M12 unlocked in full")
	var ui2 = InterplanetaryUIScript.new()
	get_root().add_child(ui2)
	await _tick(2)
	ui2.open("", true)
	ui2.size = Vector2(1280, 720)
	ui2.position = Vector2.ZERO
	ui2.apply_layout(Vector2(1280, 720))
	ui2.select_mission("I11")
	ui2.refresh()
	await _tick(2)
	var plan_real := ui2.find_child("LblPlanRealism", true, false) as Label
	check(plan_real != null and plan_real.text.contains("Simulation extrapolation"), "M11 plan must show Simulation extrapolation: " + (plan_real.text if plan_real != null else "null"))
	var plan_arr := ui2.find_child("LblPlanArrivalMode", true, false) as Label
	check(plan_arr != null and plan_arr.text.contains("resolved on rails") and plan_arr.text.contains("High ellipse"), "M11 plan arrival must show high ellipse probe on rails")
	ui2.select_mission("I09")
	ui2.refresh()
	await _tick(1)
	check((ui2.find_child("LblPlanRealism", true, false) as Label).text.contains("Mission profile"), "M09 realism tag")
	ui2.queue_free()
	await _tick(2)
	# Reports.
	var flown := 0
	var rails := 0
	var arrivals_detail: Array = []
	for m in Rules.get_missions():
		check(not Rules.arrival_flown(m), "No Round 10 arrival is flown yet: " + str(m.id))
		check(Rules.arrival_on_rails(m), "Round 10 arrival must report on rails: " + str(m.id))
		if Rules.arrival_flown(m):
			flown += 1
		else:
			rails += 1
		arrivals_detail.append({
			"id": str(m.id), "label": str(m.label), "name": str(m.name),
			"arrival_mode": str(m.arrival_mode), "flown": Rules.arrival_flown(m),
			"on_rails": Rules.arrival_on_rails(m), "card": Rules.arrival_card_text(m),
		})
	numbers["missions_trial"] = {
		"mission_count": 12,
		"trial_unlocked_count": 1,
		"trial_locked_count": 11,
		"trial_unlocked_id": "I01",
		"trial_maps_to": "earth_orbit_01",
		"full_unlocked_count": 12,
		"arrivals_flown": flown,
		"arrivals_on_rails": rails,
		"extrapolation_ids": ["I11", "I12"],
		"leo_altitude_m": {"M01": 100000.0, "M02_to_M12": 200000.0},
		"arrivals": arrivals_detail,
	}
	print("R10 MISSIONS_TRIAL missions=12 trial_unlocked=1 locked=11 full_unlocked=12 flown_arrivals=%d on_rails=%d" % [flown, rails])
	section_results["6_missions_trial"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers.missions_trial}


# ---------------------------------------------------------------- 7. save / resume

func _section_save_resume() -> void:
	var f_before := failures.size()
	_reset_all(true)
	SaveStoreScript.add_owned_product(SaveStoreScript.FULL_UNLOCK_PRODUCT_ID)
	var c = _started_campaign("I01", "Orbit Runner", "", 100000.0, "", _clean_seed(), true).campaign
	check(_prepare_docked(c, true), "Save test tutorial tanker dock/transfer")
	check(str(c.phase) == "transfer_complete", "Transfer checkpoint phase")
	var saved_transfer: Dictionary = SaveStoreScript.get_fleet_campaign()
	check(SaveStoreScript.load_data().get("version", 0) == 3, "Top-level save VERSION must be 3")
	check(int(saved_transfer.get("fleet_version", 0)) == 1, "Fleet schema version 1")
	check(str(saved_transfer.get("mission_id", "")) == "I01" and str(saved_transfer.get("phase", "")) == "transfer_complete", "Transfer checkpoint content")
	check((saved_transfer.get("transfer_log", []) as Array).size() == 1, "Transfer checkpoint log")
	check(int(saved_transfer.get("tankers_launched", 0)) == 1 and (saved_transfer.get("ships", []) as Array).size() == 2, "Transfer checkpoint fleet")
	check(str(saved_transfer.get("checkpoint_reason", "")) == "transfer", "Transfer checkpoint reason")
	SaveStoreScript.reload_data()
	var t_saved: Dictionary = SaveStoreScript.get_fleet_campaign()
	var t_restored = FleetCampaignScript.from_dict(t_saved)
	check(str(t_restored.phase) == "transfer_complete" and str(t_restored.mission_id()) == "I01", "Restart after transfer phase")
	near(t_restored.day, c.day, 1e-6, "Restart after transfer day")
	near(t_restored.crew_prop_kg(), c.crew_prop_kg(), 0.5, "Restart after transfer crew propellant")
	check(t_restored.transfer_log == c.transfer_log, "Restart after transfer log")
	check((SaveStoreScript.owned_product_ids() as Array).has(SaveStoreScript.FULL_UNLOCK_PRODUCT_ID), "Full unlock carry-over preserved across fleet checkpoint")
	# Departure checkpoint.
	t_restored.undock_active_tanker()
	check(str(t_restored.phase) == "ready_departure", "Tutorial ready after undock")
	check(t_restored.depart(), "Tutorial depart for checkpoint")
	check(str(t_restored.phase) == "cruise" and bool(t_restored.payload_loaded), "Departure checkpoint phase/payload loaded")
	var saved_dep: Dictionary = SaveStoreScript.get_fleet_campaign()
	check(str(saved_dep.get("checkpoint_reason", "")) == "departure" and str(saved_dep.get("phase", "")) == "cruise", "Departure checkpoint saved")
	SaveStoreScript.reload_data()
	var d_saved: Dictionary = SaveStoreScript.get_fleet_campaign()
	var d_restored = FleetCampaignScript.from_dict(d_saved)
	check(str(d_restored.phase) == "cruise" and bool(d_restored.payload_loaded), "Restart after departure restores cruise")
	near(d_restored.day, t_restored.day, 1e-6, "Restart after departure day")
	near(d_restored.arrival_day, t_restored.arrival_day, 1e-6, "Restart after departure arrival_day")
	near(d_restored.crew_prop_kg(), t_restored.crew_prop_kg(), 0.5, "Restart after departure propellant")
	check(d_restored.ships.size() == 2 and d_restored.mission_id() == "I01", "Restart after departure fleet")
	# Restart UI restores a mid-campaign save point with the same fleet state.
	var ui_restore = InterplanetaryUIScript.new()
	get_root().add_child(ui_restore)
	await _tick(2)
	ui_restore.set_ship_design(_find_preset("Orbit Runner"))
	ui_restore.open("", false)
	await _tick(2)
	check(ui_restore.campaign != null and str(ui_restore.campaign.phase) == "cruise" and str(ui_restore.campaign.mission_id()) == "I01", "UI restart restores departure checkpoint")
	check(ui_restore.campaign != null and ui_restore.campaign.ships.size() == 2 and absf(ui_restore.campaign.crew_prop_kg() - d_restored.crew_prop_kg()) < 0.5, "UI restart restores same fleet state")
	ui_restore.queue_free()
	await _tick(2)
	# Arrival checkpoint / results.
	d_restored.skip_to_next_event()
	check(str(d_restored.phase) == "results" and bool(d_restored.results.get("success", false)), "Tutorial arrival results")
	var arrival_res: Dictionary = d_restored.results.duplicate(true)
	var saved_arr: Dictionary = SaveStoreScript.get_fleet_campaign()
	check(str(saved_arr.get("checkpoint_reason", "")) == "arrival" and str(saved_arr.get("phase", "")) == "results", "Arrival checkpoint saved")
	check(int(saved_arr.get("fleet_version", 0)) == 1 and SaveStoreScript.load_data().get("version", 0) == 3, "Arrival checkpoint versions")
	SaveStoreScript.reload_data()
	var a_saved: Dictionary = SaveStoreScript.get_fleet_campaign()
	var a_restored = FleetCampaignScript.from_dict(a_saved)
	check(str(a_restored.phase) == "results" and bool(a_restored.results.get("success", false)), "Restart after arrival restores results")
	check(str(a_restored.results.get("objective", "")) == str(arrival_res.get("objective", "")), "Restart arrival objective")
	near(float(a_restored.results.get("met_s", -1.0)), float(arrival_res.get("met_s", 0.0)), 0.01, "Restart arrival MET")
	near(float(a_restored.results.get("delivered_kg", -1.0)), float(arrival_res.get("delivered_kg", 0.0)), 0.01, "Restart arrival delivered")
	near(float(a_restored.results.get("remaining_kg", -1.0)), float(arrival_res.get("remaining_kg", 0.0)), 0.01, "Restart arrival remaining")
	near(float(a_restored.results.get("reserve_kg", -1.0)), float(arrival_res.get("reserve_kg", 0.0)), 0.01, "Restart arrival reserve")
	near(float(a_restored.results.get("boiloff_kg", -1.0)), float(arrival_res.get("boiloff_kg", 0.0)), 0.01, "Restart arrival boil-off")
	check(int(a_restored.results.get("tankers_launched", -1)) == 1 and int(a_restored.results.get("tankers_lost", -1)) == 0, "Restart arrival tankers")
	check(a_restored.transfer_log == d_restored.transfer_log and a_restored.ships.size() == 2, "Restart arrival fleet/log")
	# Retry from last pre-arrival checkpoint.
	var retried = FleetCampaignScript.retry_from_checkpoint()
	check(str(retried.phase) == "ready_departure" and str(retried.mission_id()) == "I01" and retried.results.is_empty(), "Retry restores last pre-arrival checkpoint: " + str(retried.phase))
	near(retried.crew_prop_kg(), retried.required_prop_kg(), 1.0, "Retry checkpoint has full departure load")
	# Unknown ship design/part ids are skipped calmly.
	var dirty: Dictionary = a_saved.duplicate(true)
	(dirty["ships"] as Array).append({"id": "T-99", "role": "tanker", "design_id": "Unknown Ghost Design", "ids": ["bogus_part_id"], "location": "LEO", "state": "rendezvous"})
	var skipped_campaign = FleetCampaignScript.from_dict(dirty)
	check(skipped_campaign.unknown_skipped >= 1, "Unknown saved ship design must be counted and skipped")
	check(skipped_campaign.ships.size() == 2, "Known ships must remain after skipping unknown design")
	check(str(skipped_campaign.phase) == "results" and str(skipped_campaign.calm_note).contains("skipped"), "Skipped unknown design should stay calm: " + str(skipped_campaign.calm_note))
	check(_no_bang(str(skipped_campaign.calm_note)), "Skipped design note has exclamation mark")
	var unknown_mission = FleetCampaignScript.from_dict({"mission_id": "BOGUS", "ships": []})
	check(str(unknown_mission.phase) == "invalid" and str(unknown_mission.calm_note).contains("skipped"), "Unknown saved mission must be skipped calmly")
	# Fleet schema migration path (v0/legacy -> v1) while top-level version stays 1.
	var legacy_raw := {
		"xp": 12,
		"fleet": {
			"mission_id": "I03", "phase": "crew_in_leo", "day": 3.0, "ships": [],
			"ship_design_id": "Orbit Runner", "tanker_design_id": "Orbit Runner", "payload_kg": 100000.0,
		},
	}
	var mig: Dictionary = SaveStoreScript.migrate(0, legacy_raw)
	check(int(mig.get("version", 0)) == 3, "Legacy save migration moves top-level save to version 3")
	check(int(mig.get("fleet_version", 0)) == 1, "Legacy save migration adds fleet_version 1")
	check(str((mig.get("fleet", {}) as Dictionary).get("mission_id", "")) == "I03", "Legacy fleet migrated")
	var legacy2: Dictionary = SaveStoreScript.sanitize_data({"fleet_campaign": {"mission_id": "I01", "phase": "crew_in_leo"}})
	check(int(legacy2.get("fleet_version", 0)) == 1 and str((legacy2.get("fleet", {}) as Dictionary).get("mission_id", "")) == "I01", "Bare fleet_campaign legacy key migrates")
	check(SaveStoreScript.save_fleet_campaign({"mission_id": "NOT_A_MISSION"}), "Save unknown fleet should not crash")
	check(SaveStoreScript.get_fleet_campaign().is_empty(), "Unknown fleet mission skipped calmly")
	SaveStoreScript.save_fleet_campaign(a_saved)
	numbers["save_resume"] = {
		"fleet_version": 1,
		"top_level_version": 3,
		"transfer_checkpoint_phase": "transfer_complete",
		"departure_checkpoint_phase": "cruise",
		"arrival_checkpoint_phase": "results",
		"restored_arrival_success": bool(a_restored.results.get("success", false)),
		"restored_arrival_met_s": snappedf(float(a_restored.results.get("met_s", 0.0)), 0.1),
		"retry_checkpoint_phase": str(retried.phase),
		"unknown_design_skipped": int(skipped_campaign.unknown_skipped),
	}
	print("R10 SAVE_RESUME transfer/departure/arrival restored same fleet; retry='%s'; legacy fleet_version=1" % str(retried.phase))
	section_results["7_save_resume"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers.save_resume}


# ---------------------------------------------------------------- 8. UI + results

func _visible_ui_buttons(ui: Node) -> Array:
	var out: Array = []
	for b in ui.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			out.append(b)
	return out


func _check_ui_targets(ui: Node, target: Vector2, tag: String) -> Dictionary:
	var btns: Array = _visible_ui_buttons(ui)
	var bad: Array = []
	var min_seen: float = 9999.0
	for b in btns:
		var btn := b as Button
		min_seen = minf(min_seen, minf(btn.size.x, btn.size.y))
		if btn.custom_minimum_size.x < 88.0 - 0.01 or btn.custom_minimum_size.y < 88.0 - 0.01:
			bad.append(str(btn.name) + " min " + str(btn.custom_minimum_size))
		if btn.size.x < 88.0 - 0.01 or btn.size.y < 88.0 - 0.01:
			bad.append(str(btn.name) + " size " + str(btn.size))
	check(bad.is_empty(), "Buttons under 88 px at %s (%s): %s" % [str(target), tag, str(bad)])
	# Calm copy: no exclamation marks anywhere visible.
	var bad_copy: Array = []
	for n in ui.find_children("*", "Label", true, false):
		var l := n as Label
		if l != null and l.is_visible_in_tree() and l.text.contains("!"):
			bad_copy.append(str(l.name))
	for b in btns:
		var btn2 := b as Button
		if btn2.text.contains("!"):
			bad_copy.append(str(btn2.name))
	check(bad_copy.is_empty(), "Exclamation mark in visible UI copy at %s (%s): %s" % [str(target), tag, str(bad_copy)])
	# Visible labels must not overflow horizontally and wrapped labels must have minimum width inside their rect.
	var bad_lbl: Array = []
	var labels_checked := 0
	for n in ui.find_children("*", "Label", true, false):
		var l := n as Label
		if l == null or not l.is_visible_in_tree() or l.text == "":
			continue
		labels_checked += 1
		var gr := l.get_global_rect()
		if gr.position.x < -1.0 or gr.end.x > target.x + 1.0:
			bad_lbl.append(str(l.name) + " x-overflow " + str(gr))
		var cmin := l.get_combined_minimum_size()
		if cmin.x > l.size.x + 2.0:
			bad_lbl.append(str(l.name) + " minw " + str(cmin.x) + " > " + str(l.size.x))
	check(bad_lbl.is_empty(), "Label overflow at %s (%s): %s" % [str(target), tag, str(bad_lbl.slice(0, 8))])
	# Sibling buttons inside each container must not overlap.
	var overlap_bad: Array = []
	for parent in ui.find_children("*", "Container", true, false):
		var kids: Array = []
		for ch in parent.get_children():
			if ch is Button and (ch as Button).is_visible_in_tree():
				kids.append(ch)
		for i in kids.size():
			for j in range(i + 1, kids.size()):
				if _overlap((kids[i] as Button).get_global_rect(), (kids[j] as Button).get_global_rect()):
					overlap_bad.append(str(kids[i].name) + "/" + str(kids[j].name))
	check(overlap_bad.is_empty(), "Sibling button overlap at %s (%s): %s" % [str(target), tag, str(overlap_bad.slice(0, 5))])
	return {"buttons": btns.size(), "min_target_px": snappedf(min_seen, 0.1), "labels": labels_checked}


func _check_visible_panels(ui, target: Vector2, tag: String) -> Dictionary:
	var panels: Array = []
	for pair in [["HeaderPanel", ui._header_panel], ["TabsPanel", ui._tabs_panel], ["MissionListPanel", ui._mission_list_panel], ["FleetPanel", ui._fleet_panel], ["RightPanel", ui._right_panel], ["TimelinePanel", ui._timeline_panel], ["ResultsPanel", ui._results_panel]]:
		var p := pair[1] as Control
		if p != null and p.is_visible_in_tree():
			panels.append([str(pair[0]), p.get_global_rect()])
	var view := Rect2(0.0, 0.0, target.x, target.y)
	for item in panels:
		var nm := str(item[0])
		var r: Rect2 = item[1]
		check(r.size.x > 0.0 and r.size.y > 0.0, "%s panel empty at %s (%s)" % [nm, str(target), tag])
		check(view.grow(1.0).encloses(r), "%s panel outside view at %s (%s): %s" % [nm, str(target), tag, str(r)])
	for i in panels.size():
		for j in range(i + 1, panels.size()):
			check(not _overlap(panels[i][1], panels[j][1]), "Panels overlap at %s (%s): %s / %s" % [str(target), tag, str(panels[i][0]), str(panels[j][0])])
	return {"visible": panels.map(func(x): return str(x[0]))}


func _section_ui() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var runner = _find_preset("Orbit Runner")
	var ui = InterplanetaryUIScript.new()
	get_root().add_child(ui)
	await _tick(2)
	ui.set_ship_design(runner)
	ui.open("", true)
	ui.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ui.position = Vector2.ZERO
	ui.refresh()
	await _tick(2)
	var layout_numbers: Dictionary = {}
	# Mission list at all 3 sizes.
	for target in PLAYER_SIZES:
		ui.size = target
		ui.apply_layout(target)
		ui.refresh()
		await _tick(2)
		var comp_expected: bool = target.x <= 900.0 or target.y <= 480.0
		check(bool(ui._compact) == comp_expected, "Compact flag wrong at " + str(target))
		var meta: Dictionary = _check_visible_panels(ui, target, "mission_list")
		var tgt: Dictionary = _check_ui_targets(ui, target, "mission_list")
		check(ui._mission_list_panel.is_visible_in_tree(), "Mission list panel must be visible at " + str(target))
		check(ui._mission_buttons.size() == 12, "12 interplanetary mission rows")
		for mid in Rules.IDS:
			var rb := ui._mission_buttons.get(str(mid)) as Button
			check(rb != null and not rb.disabled, "Full unlock mission row should be enabled: " + str(mid))
			if rb != null:
				check(rb.text.contains("dv") and rb.text.contains("transit") and rb.text.contains("window"), "Mission row missing dv/transit/window: " + rb.text)
				check(rb.text.contains("Mission profile") or rb.text.contains("Simulation extrapolation"), "Mission row missing realism tag: " + rb.text)
		for tab in ["fleet", "dock", "fuel", "plan"]:
			var tb := ui.find_child("Tab" + str(tab).capitalize(), true, false) as Button
			check(tb != null, "Tab missing: " + str(tab))
		layout_numbers[str(target)] = {"mission_list": {"panels": meta.visible, "buttons": tgt.buttons, "min_target_px": tgt.min_target_px}}
	# Select M05 and check preview + payload toggle.
	ui.size = Vector2(844, 390)
	ui.apply_layout(ui.size)
	ui.select_mission("I05")
	await _tick(2)
	check(str(ui.active_tab) == "plan" and ui._plan_content.is_visible_in_tree(), "Selecting mission should open Plan preview")
	var plan_target := ui.find_child("LblPlanTarget", true, false) as Label
	var plan_arr := ui.find_child("LblPlanArrivalMode", true, false) as Label
	var plan_dv := ui.find_child("LblPlanDv", true, false) as Label
	var plan_inf := ui.find_child("LblPlanInfeasible", true, false) as Label
	check(plan_target != null and plan_target.text.contains("M05") and plan_target.text.contains("Mars Orbit"), "Plan target M05")
	check(plan_arr != null and plan_arr.text.contains("Aerocapture") and plan_arr.text.contains("on rails"), "Plan arrival mode M05")
	check(plan_dv != null and plan_dv.text.contains("5700"), "M05 dv budget 5700")
	check(plan_inf != null and plan_inf.text.contains("Tank too small"), "M05 Orbit Runner 100 t preview should say tank too small: " + (plan_inf.text if plan_inf != null else "null"))
	var b_payload := ui.find_child("BtnPayloadToggle", true, false) as Button
	var b_start := ui.find_child("BtnStartCampaign", true, false) as Button
	check(b_payload != null and b_start != null, "Payload toggle / Start Campaign missing")
	if b_payload != null:
		b_payload.pressed.emit()
		await _tick(2)
	near(float(ui._payload_kg), 0.0, 0.001, "Payload toggle to 0 kg")
	ui.refresh()
	await _tick(2)
	plan_inf = ui.find_child("LblPlanInfeasible", true, false) as Label
	check(plan_inf != null and plan_inf.text.contains("Plan ready"), "Payload 0 kg should make M05 practical: " + (plan_inf.text if plan_inf != null else "null"))
	check(b_start != null and not b_start.disabled, "Start Campaign enabled for feasible M05 0 kg")
	if b_start != null:
		b_start.pressed.emit()
		await _tick(2)
	check(ui.campaign != null and str(ui.campaign.phase) == "crew_in_leo" and str(ui.campaign.mission_id()) == "I05", "Start Campaign should launch crewed ship to LEO")
	check(str(ui.active_tab) == "fleet", "Campaign start opens Fleet tab")
	# Launch next tanker, dock, verify cards then all tabs/layouts.
	var lr: Dictionary = ui.fleet_launch_next_tanker()
	check(str(ui.campaign.phase) == "tanker_rv", "UI Launch next tanker reaches rendezvous")
	ui.fleet_auto_dock()
	check(str(ui.campaign.phase) == "docked", "UI auto dock reaches docked")
	await _tick(2)
	check(ui.find_child("ShipCard_crew", true, false) != null and ui.find_child("ShipCard_T-01", true, false) != null, "Ship cards crew + T-01")
	check(ui.find_child("ShipBar_crew", true, false) != null and ui.find_child("ShipBar_T-01", true, false) != null, "Propellant bars missing")
	for nm in ["BtnManageCrew", "BtnUndockCrew", "BtnTransferCrew", "BtnLaunchNext"]:
		check(ui.find_child(nm, true, false) != null, "Fleet action missing: " + nm)
	var header_summary := ui.find_child("LblHeaderSummary", true, false) as Label
	check(header_summary != null and header_summary.text.contains("Tankers 1/8") and header_summary.text.contains("Delivered") and header_summary.text.contains("Crew prop") and header_summary.text.contains("Boil-off") and header_summary.text.contains("Next tanker") and header_summary.text.contains("Window"), "Header stats missing fields: " + (header_summary.text if header_summary != null else "null"))
	for hnm in ["LblHeaderTankers", "LblHeaderDelivered", "LblHeaderCrewProp", "LblHeaderBoiloff", "LblHeaderNextTanker", "LblHeaderWindow"]:
		var hlbl := ui.find_child(hnm, true, false) as Label
		check(hlbl != null and hlbl.text != "", "Fleet header stat missing: " + str(hnm))
	if ui.find_child("LblHeaderTankers", true, false) != null:
		check((ui.find_child("LblHeaderTankers", true, false) as Label).text.contains("Tankers 1/8"), "Header Tankers stat text")
		check((ui.find_child("LblHeaderCrewProp", true, false) as Label).text.contains("Crewed ship propellant") and (ui.find_child("LblHeaderCrewProp", true, false) as Label).text.contains("required"), "Header crew prop stat text")
		check((ui.find_child("LblHeaderNextTanker", true, false) as Label).text.contains("Next tanker") and (ui.find_child("LblHeaderNextTanker", true, false) as Label).text.contains("d"), "Header next tanker stat text")
		check((ui.find_child("LblHeaderWindow", true, false) as Label).text.contains("window") and (ui.find_child("LblHeaderWindow", true, false) as Label).text.contains("remaining"), "Header window stat text")
	check(ui.find_child("BtnCardManage_crew", true, false) != null and ui.find_child("BtnCardUndock_T-01", true, false) != null and ui.find_child("BtnCardTransfer_crew", true, false) != null, "Ship card Manage/Undock/Transfer actions missing")
	for target in PLAYER_SIZES:
		ui.size = target
		ui.position = Vector2.ZERO
		ui.apply_layout(target)
		await _tick(1)
		var per_tab: Dictionary = {}
		for tab in ["fleet", "dock", "fuel", "plan"]:
			ui.set_tab(tab)
			ui.apply_layout(target)
			ui.refresh()
			await _tick(2)
			var comp: bool = target.x <= 900.0 or target.y <= 480.0
			var active_tab_btn := ui.find_child("Tab" + str(tab).capitalize(), true, false) as Button
			check(active_tab_btn != null and bool(active_tab_btn.get_meta("primary", false)), "Selected tab style missing for " + str(tab))
			if comp:
				if tab == "fleet":
					check(ui._fleet_panel.is_visible_in_tree() and not ui._right_panel.is_visible_in_tree(), "Phone Fleet tab must show FleetPanel only at " + str(target))
				else:
					check(ui._right_panel.is_visible_in_tree() and not ui._fleet_panel.is_visible_in_tree(), "Phone %s tab must show RightPanel only at %s" % [str(tab), str(target)])
			else:
				check(ui._fleet_panel.is_visible_in_tree() and ui._right_panel.is_visible_in_tree(), "Mac 2-column must show FleetPanel + RightPanel at " + str(target))
				var fr: Rect2 = (ui._fleet_panel as Control).get_global_rect()
				var rr: Rect2 = (ui._right_panel as Control).get_global_rect()
				check(fr.end.x <= rr.position.x + 1.0 and absf(fr.position.y - rr.position.y) < 1.0, "Mac 2-column left/right split wrong at " + str(target))
			var content_map := {"fleet": "FleetOverviewContent", "dock": "DockContent", "fuel": "FuelContent", "plan": "PlanContent"}
			if comp:
				content_map["fleet"] = ""
			for content_name in ["FleetOverviewContent", "DockContent", "FuelContent", "PlanContent"]:
				var cnode := ui.find_child(content_name, true, false) as Control
				check(cnode != null, "Content missing " + content_name)
				if cnode != null:
					var expected_vis: bool = content_name == str(content_map[tab]) and ui._right_panel.is_visible_in_tree()
					check(cnode.is_visible_in_tree() == expected_vis, "%s visibility wrong on tab %s at %s" % [content_name, str(tab), str(target)])
			var meta2: Dictionary = _check_visible_panels(ui, target, "tab_" + str(tab))
			var tgt2: Dictionary = _check_ui_targets(ui, target, "tab_" + str(tab))
			per_tab[str(tab)] = {"panels": meta2.visible, "buttons": tgt2.buttons, "min_target_px": tgt2.min_target_px}
		layout_numbers[str(target)]["campaign"] = per_tab
	# Dock/Fuel/Plan panel content fields present.
	ui.set_tab("dock")
	ui.refresh()
	await _tick(1)
	for nm in ["LblDockTarget", "LblDockPortState", "LblDockRange", "LblDockClosing", "LblDockLateral", "LblDockAngle", "LblDockLimits"]:
		var l := ui.find_child(nm, true, false) as Label
		check(l != null and l.text != "", "Dock label empty/missing: " + nm)
	check((ui.find_child("LblDockPortState", true, false) as Label).text.contains("Hard dock"), "Dock port state should show Hard dock after auto dock")
	for nm in ["BtnDockAuto", "BtnDockManual", "BtnDockAbort", "BtnDockManualHold", "BtnDockClosingMinus", "BtnDockClosingPlus", "BtnDockLateralMinus", "BtnDockLateralPlus", "BtnDockAngleMinus", "BtnDockAnglePlus"]:
		check(ui.find_child(nm, true, false) != null, "Dock control missing: " + nm)
	ui.set_tab("fuel")
	ui.refresh()
	await _tick(1)
	for nm in ["LblFuelReceiver", "LblFuelReceiverLox", "LblFuelReceiverCh4", "LblFuelReceiverRequired", "LblFuelReceiverReserve", "LblFuelDonor", "LblFuelDonorDeliverable", "LblFuelDonorLox", "LblFuelDonorCh4", "LblFuelTarget", "LblTransferEta", "LblTransferRateState", "TransferLog"]:
		var l2 := ui.find_child(nm, true, false) as Label
		check(l2 != null and l2.text != "", "Fuel label empty/missing: " + nm)
	for nm in ["BtnPump05", "BtnPump10", "BtnPump20", "BtnTransferWarp1", "BtnTransferWarp5", "BtnTransferWarp10", "BtnTransferWarp25", "BtnTransferStart", "BtnTransferStop", "BtnTransferVent", "BtnTransferMode"]:
		check(ui.find_child(nm, true, false) != null, "Fuel control missing: " + nm)
	var add_fuel_btn := ui.find_child("BtnAddTankerFuel", true, false) as Button
	check(add_fuel_btn != null and add_fuel_btn.text.contains("+6 d") and add_fuel_btn.text.contains("38.5 t"), "Fuel add-tanker cost must show time and propellant: " + (add_fuel_btn.text if add_fuel_btn != null else "null"))
	check(ui.find_child("BtnHoldTimeline", true, false) != null and ui.find_child("BtnAbortTimeline", true, false) != null, "Timeline Hold/Abort missing")
	check((ui.find_child("LblFuelReceiver", true, false) as Label).text.contains("RECEIVER") and (ui.find_child("LblFuelDonor", true, false) as Label).text.contains("T-01"), "Fuel receiver/donor text")
	ui.set_tab("plan")
	ui.refresh()
	await _tick(1)
	for nm in ["LblPlanTarget", "LblPlanArrivalMode", "LblPlanWindow", "LblPlanDv", "LblPlanBurnDuration", "LblPlanNeeded", "LblPlanOnboard", "LblPlanMargin", "LblPlanInfeasible", "LblPlanRealism", "LblPlanPayload"]:
		var l3 := ui.find_child(nm, true, false) as Label
		check(l3 != null and l3.text != "", "Plan label empty/missing: " + nm)
	for nm in ["BtnStartCampaign", "BtnPayloadToggle", "BtnAutopilotToggle", "BtnPlanBurn", "BtnAddTankerPlan"]:
		check(ui.find_child(nm, true, false) != null, "Plan control missing: " + nm)
	var add_plan_btn := ui.find_child("BtnAddTankerPlan", true, false) as Button
	check(add_plan_btn != null and add_plan_btn.text.contains("+6 d") and add_plan_btn.text.contains("38.5 t"), "Plan add-tanker cost must show time and propellant: " + (add_plan_btn.text if add_plan_btn != null else "null"))
	# Finish M05 through UI wrappers, then verify results fields + layout at all 3 sizes.
	var guard := 0
	while guard < 600 and str(ui.campaign.phase) != "ready_departure" and str(ui.campaign.phase) != "results":
		guard += 1
		match str(ui.campaign.phase):
			"crew_in_leo", "tanker_wait":
				ui.fleet_launch_next_tanker()
			"tanker_rv", "docking":
				ui.fleet_auto_dock()
			"docked":
				ui.fleet_auto_transfer(1.0)
			"transfer", "transfer_paused":
				ui.fleet_auto_transfer(1.0)
			"transfer_complete":
				ui.fleet_undock()
			_:
				break
	check(str(ui.campaign.phase) == "ready_departure", "M05 UI campaign reached ready_departure: " + str(ui.campaign.phase))
	var b_burn := ui.find_child("BtnPlanBurn", true, false) as Button
	check(b_burn != null and not b_burn.disabled and b_burn.text == "EXECUTE BURN", "Plan burn button should be enabled and say EXECUTE BURN when ready")
	ui._on_plan_burn_pressed()
	await _tick(1)
	check(str(ui.campaign.phase) == "cruise", "Plan burn should depart into cruise")
	var b_skip := ui.find_child("BtnSkipEvent", true, false) as Button
	check(b_skip != null and not b_skip.disabled, "Skip to next event should be enabled in cruise")
	b_skip.pressed.emit()
	await _tick(2)
	check(str(ui.campaign.phase) == "results" and bool(ui.campaign.results.get("success", false)), "UI skip to arrival reaches successful results")
	check(ui._results_panel.is_visible_in_tree() and not ui._header_panel.is_visible_in_tree(), "Results panel must replace the fleet chrome")
	var result_fields := ["LblResultObjective", "LblResultOutcome", "LblResultReason", "LblResultMet", "LblResultTankers", "LblResultPropellant", "LblResultBoiloff", "LblResultDockError", "LblResultTransferRate", "LblResultRealism", "LblResultArrivalMethod", "LblResultArrivalCard"]
	for nm in result_fields:
		var rl := ui.find_child(nm, true, false) as Label
		check(rl != null and rl.text != "", "Result label empty/missing: " + nm)
	cleanup_label_checks(ui)
	var r_out := (ui.find_child("LblResultOutcome", true, false) as Label).text
	var r_obj := (ui.find_child("LblResultObjective", true, false) as Label).text
	var r_tank := (ui.find_child("LblResultTankers", true, false) as Label).text
	var r_rem := (ui.find_child("LblResultPropellant", true, false) as Label).text
	var r_boil := (ui.find_child("LblResultBoiloff", true, false) as Label).text
	var r_dock := (ui.find_child("LblResultDockError", true, false) as Label).text
	var r_rate := (ui.find_child("LblResultTransferRate", true, false) as Label).text
	var r_real := (ui.find_child("LblResultRealism", true, false) as Label).text
	var r_card := (ui.find_child("LblResultArrivalCard", true, false) as Label).text
	check(r_out == "MISSION SUCCESS", "Result outcome: " + r_out)
	check(r_obj.contains("M05") and r_obj.contains("Mars Orbit") and r_obj.contains("Aerocapture"), "Result objective: " + r_obj)
	check(r_tank.contains("Tankers launched 8") and r_tank.contains("lost 0") and r_tank.contains("delivered"), "Result tankers/delivered: " + r_tank)
	check(r_rem.contains("remaining") and r_rem.contains("reserve"), "Result remaining/reserve: " + r_rem)
	check(r_boil.contains("Boil-off"), "Result boil-off: " + r_boil)
	check(r_dock.contains("Max docking error") and r_dock.contains("deg"), "Result docking error: " + r_dock)
	check(r_rate.contains("Max transfer rate") and r_rate.contains("t/s"), "Result transfer rate: " + r_rate)
	check(r_real.contains("Realism: Mission profile"), "Result realism: " + r_real)
	check(r_card.contains("on rails") and r_card.contains("Aerocapture"), "Result arrival card: " + r_card)
	check((ui.find_child("LblResultArrivalMethod", true, false) as Label).text.contains("flown: no"), "Result must state arrival not flown")
	for sz in PLAYER_SIZES:
		ui.size = sz
		ui.apply_layout(sz)
		ui.refresh()
		await _tick(2)
		var meta3: Dictionary = _check_visible_panels(ui, sz, "results")
		var tgt3: Dictionary = _check_ui_targets(ui, sz, "results")
		for nm in ["BtnResultRetry", "BtnResultNext", "BtnResultMissionList"]:
			var rb2 := ui.find_child(nm, true, false) as Button
			check(rb2 != null and rb2.is_visible_in_tree(), "Result button missing: " + nm)
		layout_numbers[str(sz)]["results"] = {"panels": meta3.visible, "buttons": tgt3.buttons, "min_target_px": tgt3.min_target_px}
		check(not (ui.find_child("BtnResultNext", true, false) as Button).disabled, "Next mission should be enabled after M05")
	# Results Next -> I06 preview; then run M01 tutorial and test Retry + Mission list buttons.
	(ui.find_child("BtnResultNext", true, false) as Button).pressed.emit()
	await _tick(2)
	check(ui.campaign == null and str(ui.selected_mission_id) == "I06" and str(ui.active_tab) == "plan", "Next mission should preview M06")
	ui.open_mission_list(true)
	ui.select_mission("I01")
	await _tick(1)
	ui._on_start_campaign_pressed()
	await _tick(1)
	ui.fleet_launch_next_tanker()
	ui.fleet_auto_dock()
	ui.fleet_start_transfer(1.0, 5.0, false, true, 0.0)
	ui.fleet_undock()
	check(str(ui.campaign.phase) == "ready_departure", "M01 UI ready departure")
	ui.fleet_depart()
	ui.fleet_skip()
	await _tick(2)
	check(ui._results_panel.is_visible_in_tree() and str(ui.campaign.phase) == "results", "M01 UI results visible")
	(ui.find_child("BtnResultRetry", true, false) as Button).pressed.emit()
	await _tick(2)
	check(str(ui.campaign.phase) == "ready_departure" and not ui._results_panel.is_visible_in_tree(), "Result Retry restores checkpoint: " + str(ui.campaign.phase))
	ui.fleet_depart()
	ui.fleet_skip()
	await _tick(2)
	(ui.find_child("BtnResultMissionList", true, false) as Button).pressed.emit()
	await _tick(2)
	check(ui.campaign == null and ui._mission_list_panel.is_visible_in_tree() and str(ui.active_tab) == "fleet", "Result Mission list returns to mission list")
	ui.queue_free()
	await _tick(2)
	# Menu integration: BtnInterplanetary opens overlay, modal gate blocks flight, Esc closes overlay, MC remains.
	_reset_all(true)
	var main: Node = await _spawn_main()
	var menu = main.get_node("UI/Menu")
	menu._open_mission_control()
	await _tick(2)
	var mc_btn := menu.find_child("BtnInterplanetary", true, false) as Button
	check(mc_btn != null and _no_bang(mc_btn.text), "Mission Control Interplanetary entry button missing")
	check(menu.find_child("BtnBuildRocket", true, false) != null and menu.find_child("BtnLaunchSelected", true, false) != null, "Builder/Launch entries must remain in Mission Control")
	if mc_btn != null:
		mc_btn.pressed.emit()
		await _tick(4)
	var mui = menu._interplanetary_ui
	check(mui != null and mui.visible, "Interplanetary UI did not open from Mission Control")
	check(menu.is_modal_overlay_open(), "Interplanetary overlay must count as modal")
	if mui != null:
		check(mui._layout_size.x > 0.0 and mui._layout_size.y > 0.0, "Menu layout must size the overlay")
		var _bt = _check_ui_targets(mui, mui._layout_size, "menu_open")
		check(str(mui.get("active_tab")) == "fleet", "Overlay opens on Fleet/mission list")
		check(menu.handle_escape(), "Esc must be consumed by Interplanetary UI")
		await _tick(2)
		check(not mui.visible, "Interplanetary UI should close on Esc")
		check(menu._mission_control != null and menu._mission_control.visible, "Mission Control should remain open after closing fleet overlay")
	await _free_main()
	numbers["ui"] = {
		"layout": layout_numbers,
		"result_text": {"outcome": r_out, "objective": r_obj, "tankers": r_tank, "propellant": r_rem, "boiloff": r_boil, "dock_error": r_dock, "transfer_rate": r_rate, "realism": r_real, "arrival_card": r_card},
		"menu_entry": "BtnInterplanetary",
	}
	print("R10 UI layouts=%s results='%s' menu_entry=BtnInterplanetary" % [str(layout_numbers.keys()), r_out])
	section_results["8_ui"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers.ui}


func cleanup_label_checks(_ui) -> void:
	pass


func _spawn_main() -> Node:
	await _free_main()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _tick(4)
	return _main


func _free_main() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		await _tick(4)
	_main = null


# ---------------------------------------------------------------- results

func _write_results() -> void:
	var results := {
		"round": 10,
		"pass": failures.is_empty(),
		"checks_run": checks_run,
		"failures": failures,
		"sections": section_results,
		"numbers": numbers,
		"files": [
			"scripts/interplanetary_rules.gd",
			"scripts/fleet_campaign.gd",
			"scripts/interplanetary_ui.gd",
			"scripts/save_store.gd",
			"scripts/menu_controller.gd",
			"scripts/interface_style.gd",
			"export_presets.cfg",
			"tests/round7_ui_checks.gd",
			"tests/round10_interplanetary_checks.gd",
			"docs/round10_results.json",
			"docs/AGENT_BOARD.md",
			"docs/ROUND_STATE.md",
			"docs/FINAL_VERIFICATION.md",
			"docs/WORK_STATUS.md",
			"README.md",
		],
		"flown_arrivals": [],
		"on_rails_arrivals": ["I01", "I02", "I03", "I04", "I05", "I06", "I07", "I08", "I09", "I10", "I11", "I12"],
		"unverified": [
			"Real touch feel and physical target comfort on iPhone 17",
			"Real frame rate and 3D visual look on iPhone 17 and Intel Air",
			"Real StoreKit/TestFlight/App Store Connect behaviour (unchanged)",
			"Esc/typing interaction on a physical hardware keyboard and real on-device text input beyond headless checks",
			"Runtime font loading inside an exported macOS or iOS app on real device hardware (ResourceLoader/remap path and raw .ttf export include are fixed and checked statically/headlessly)",
		],
		"notes": [
			"All flight numbers come from RocketMath + ComboTable + MissionDefs on the selected real ship and tanker designs; handoff V3 figures are realism labels only.",
			"No part stats, RocketMath/ComboTable values, existing MissionDefs numbers, ascent/hop flight physics, orbit code, audio, R6 visual tuning or R7 design tokens were changed.",
			"All 12 interplanetary campaign arrivals resolve on rails and say so on the results card; no unflown landing is claimed as flown. Existing R5 Earth-Moon flight/orbit code is untouched.",
			"SaveStore top-level VERSION is 3 for Round 12 flight safety fields; fleet saves use fleet_version 1 with a v0/legacy migration path and unknown mission/design/part ids are skipped calmly.",
			"Trial gate: only M01 (earth_orbit_01) is free in trial; all other interplanetary missions are locked with calm reason Locked in full game; builder, autopilot, Free Flight and R8 trial missions stay available.",
			"Mac export font fix: InterfaceStyle loads fonts via ResourceLoader (imported .fontdata/remap) with raw .ttf fallback, and both export presets include assets/fonts/*.ttf as non-resource files; round7_ui_checks checks the loader path, preset include, family names, glyph support and cache.",
		],
	}
	var fh := FileAccess.open("res://docs/round10_results.json", FileAccess.WRITE)
	if fh != null:
		fh.store_string(JSON.stringify(results, "  ") + "\n")
		fh.close()


func run() -> void:
	_backup_user_files()
	await _section_formula()
	await _section_transfer()
	await _section_docking()
	await _section_boiloff_warp()
	await _section_cadence_failures()
	await _section_missions_trial()
	await _section_save_resume()
	await _section_ui()
	await _free_main()
	_write_results()
	_restore_user_files()
	var passed_sections := 0
	for key in section_results.keys():
		if bool((section_results[key] as Dictionary).get("pass", false)):
			passed_sections += 1
	print("ROUND10_INTERPLANETARY_CHECKS %s sections=%d/%d checks=%d failures=%s" % ["PASS" if failures.is_empty() else "FAIL", passed_sections, section_results.size(), checks_run, str(failures)])
	quit(0 if failures.is_empty() else 1)
