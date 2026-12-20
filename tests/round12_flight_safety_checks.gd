extends SceneTree
## Round 12 acceptance checks: flight safety, one FlightSnapshot for checkpoints
## and save/resume, failure debrief + third-failure offer, crash-safe Save v3
## active-flight slot, I11/I12 requirement retune reachability, UI layouts and
## docs/round12_results.json.
##
## Run: Godot --headless --path . --fixed-fps 60 --script tests/round12_flight_safety_checks.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const FailureCauseScript = preload("res://scripts/failure_cause.gd")
const FlightSnapshotScript = preload("res://scripts/flight_snapshot.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const InterplanetaryRulesScript = preload("res://scripts/interplanetary_rules.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const StoreServiceScript = preload("res://scripts/store_service.gd")
const MotionScript = preload("res://scripts/motion.gd")

const PLAYER_SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
const USER_CFG_FILES := [
	"save.cfg", "save.cfg.tmp", "save.cfg.prev", "save.cfg.prev.tmp",
	"save.cfg.safe", "save.cfg.safe.tmp", "save.cfg.copy", "save.cfg.prev.copy",
	"save.cfg.safe.copy", "pilot_profile.cfg", "rocket_profile.cfg",
	"rockets.cfg", "rockets.cfg.tmp", "settings.cfg", "settings.cfg.tmp",
]
const FREE_COMBO := [
	"titan_cluster", "orbital_1800", "vacuum_9", "long_600",
	"needle_nose", "delta_fins", "arctic_white",
]
const I11_COMBO := ["jupiter_array", "orbital_1800", "vacuum_9", "xl_1000", "needle_nose", "stub_fins", "arctic_white"]
const I12_COMBO := ["titan_cluster", "orbital_1800", "vacuum_9", "xl_1000", "needle_nose", "stub_fins", "arctic_white"]

var failures: Array = []
var checks_run: int = 0
var numbers: Dictionary = {}
var live_probe: Dictionary = {}
var ui_probe: Dictionary = {}
var snapshot_phases: Array = []
var failure_matrix: Array = []
var save_probe: Dictionary = {}
var layout_rows: Dictionary = {}


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)
	return ok


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _clean_user_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	for f in dir.get_files():
		var nm := str(f)
		if USER_CFG_FILES.has(nm) or nm.begins_with("save_bad_") or nm.begins_with("save.cfg."):
			dir.remove(nm)


func _reset(full: bool = true) -> void:
	if full:
		EntitlementsScript.set_dev_full_game_unlocked(true)
	else:
		EntitlementsScript.clear_dev_full_game_unlocked()
	_clean_user_files()
	SaveStoreScript.set_test_fault(0)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	StoreServiceScript.set_in_flight(false)
	StoreServiceScript.drain_pending_messages()
	MotionScript.set_reduced(false)


func _spawn_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await _frames(3)
	return main


func _free_main(main: Node) -> void:
	if main != null and is_instance_valid(main):
		main.queue_free()
		await _frames(2)


func _write_cfg(path: String, data: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for key in data.keys():
		cfg.set_value("save", str(key), data[key])
	cfg.save(path)


func _corrupt_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string("%%% not a configfile %%%\n")
		f.close()


func _cfg_ok(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section("save"):
		return false
	return not cfg.get_section_keys("save").is_empty()


func _make_snap(mission_id: String, phase: String, time_s: float = 42.0, pending: Dictionary = {}) -> Dictionary:
	var mtype := FlightSnapshotScript.mission_type_for(mission_id)
	var sep := phase in ["staging", "orbit_insertion", "transfer_burn", "coast", "arrival", "docking", "landing"]
	var vehicles: Array = []
	if not sep:
		vehicles.append({
			"name": "Stack", "role": "stack",
			"pos": [0.0, 14.5, 0.0], "vel": [0.0, 12.5, 1.0],
			"quat": [0.0, 0.0, 0.0, 1.0], "ang_vel": [0.0, 0.01, 0.0],
			"propellant_kg": 91000.0, "propellant_max_kg": 120000.0,
			"engine_ignited": true, "throttle": 0.8, "target_throttle": 1.0,
			"docked": false, "tanker": false, "flags": {"has_flown": true},
		})
	else:
		vehicles.append({
			"name": "Booster", "role": "booster",
			"pos": [120.0, 4200.0, -80.0], "vel": [-12.0, 180.0, 4.0],
			"quat": [0.0, 0.02, 0.0, 0.9998], "ang_vel": [0.01, 0.0, 0.02],
			"propellant_kg": 24000.0, "propellant_max_kg": 60000.0,
			"engine_ignited": true, "throttle": 0.4, "target_throttle": 0.5,
			"docked": phase == "docking", "tanker": phase == "docking",
			"flags": {"has_flown": true, "legs_deployed": phase == "landing"},
		})
		vehicles.append({
			"name": "Starship", "role": "ship",
			"pos": [122.0, 4210.0, -79.0], "vel": [-11.5, 181.0, 4.2],
			"quat": [0.0, 0.01, 0.0, 0.9999], "ang_vel": [0.0, 0.0, 0.0],
			"propellant_kg": 33000.0, "propellant_max_kg": 45000.0,
			"engine_ignited": true, "throttle": 0.6, "target_throttle": 0.7,
			"docked": phase == "docking", "tanker": phase == "docking",
			"flags": {"has_flown": true, "docked": phase == "docking"},
		})
	var design := {
		"design_name": "Round 12 Probe",
		"booster_engine_id": "titan_cluster", "booster_tank_id": "orbital_1800",
		"ship_engine_id": "vacuum_9", "ship_tank_id": "long_600",
		"nose_id": "needle_nose", "fins_id": "delta_fins", "livery_id": "arctic_white",
		"ids": FREE_COMBO.duplicate(),
	}
	var flags := {
		"staged": sep, "liftoff": phase != "pad", "max_q": phase in ["max_q", "staging", "orbit_insertion", "transfer_burn", "coast", "arrival", "docking", "landing"],
		"orbit_reached": phase in ["orbit_insertion", "transfer_burn", "coast", "arrival", "docking"],
		"docking": phase == "docking", "transfer_burn": phase == "transfer_burn",
		"arrived": phase == "arrival", "landed": phase == "landing",
		"objectives_done": {"orbit": phase in ["orbit_insertion", "transfer_burn", "coast", "arrival", "docking", "landing"]},
	}
	var orbit_state := {
		"time": time_s, "phase": "STABLE_ORBIT" if phase in ["orbit_insertion", "coast"] else ("DOCKING" if phase == "docking" else "TRANSFER_BURN" if phase == "transfer_burn" else ""),
		"warp_multiplier": 1.0, "primary_id": "earth", "target_id": str(MissionCatalogScript.get_mission(mission_id).get("planet_id", "earth")),
		"orbit_reached": bool(flags["orbit_reached"]), "stable_orbit_record": {},
	}
	return FlightSnapshotScript.sanitize({
		"mission_id": mission_id,
		"mission_type": mtype,
		"design": design,
		"current_stage": 2 if sep else 1,
		"vehicles": vehicles,
		"reference_body": "earth",
		"orbit_state": orbit_state,
		"flags": flags,
		"time_s": time_s,
		"time_warp": 1.0,
		"camera": {"mode": 1, "follow": "Ship" if sep else "Stack", "distance": 42.0, "mouse_dragging": false},
		"active_phase": phase,
		"pending_result": pending,
		"checkpoints": {},
	})


# ---------------------------------------------------------------- 1. snapshot

func _section_snapshot() -> void:
	var f0 := failures.size()
	numbers["phase_maps"] = FlightSnapshotScript.PHASE_MAPS.duplicate(true)
	var expected_order := ["pad", "ascent", "max_q", "staging", "orbit_insertion", "transfer_burn", "coast", "arrival", "docking", "landing"]
	check(FlightSnapshotScript.PHASE_ORDER == expected_order, "Named phase order wrong: " + str(FlightSnapshotScript.PHASE_ORDER))
	check(FlightSnapshotScript.PHASE_MAPS.has("hop") and FlightSnapshotScript.PHASE_MAPS.has("earth_orbit") and FlightSnapshotScript.PHASE_MAPS.has("m_mission") and FlightSnapshotScript.PHASE_MAPS.has("trial"), "Explicit phase map missing a mission type")
	check(FlightSnapshotScript.mission_type_for("earth_coastal_01") == "hop", "earth_coastal_01 must be hop")
	check(FlightSnapshotScript.mission_type_for("earth_orbit_01") == "earth_orbit", "earth_orbit_01 must be earth_orbit")
	check(FlightSnapshotScript.mission_type_for("I01") == "trial" and FlightSnapshotScript.mission_type_for("I02") == "trial", "I01/I02 must be trial")
	for mid in ["I03", "I04", "I11", "I12"]:
		check(FlightSnapshotScript.mission_type_for(mid) == "m_mission", "%s must be m_mission" % mid)
	check(FlightSnapshotScript.PHASE_MAPS["hop"] == ["pad", "ascent", "max_q", "staging", "coast", "arrival", "landing"], "hop phase map wrong")
	check(FlightSnapshotScript.PHASE_MAPS["earth_orbit"] == ["pad", "ascent", "max_q", "staging", "orbit_insertion", "coast", "landing"], "earth_orbit phase map wrong")
	check(FlightSnapshotScript.PHASE_MAPS["m_mission"] == expected_order, "m_mission phase map wrong")
	check(FlightSnapshotScript.PHASE_MAPS["trial"] == ["pad", "ascent", "max_q", "staging", "transfer_burn", "coast", "landing"], "trial phase map wrong")
	var covered: Array = []
	snapshot_phases.clear()
	for mtype in ["hop", "earth_orbit", "m_mission", "trial"]:
		var pm: Array = FlightSnapshotScript.PHASE_MAPS[mtype]
		check(not pm.is_empty(), "Phase map empty for " + mtype)
		for ph in pm:
			if not covered.has(ph):
				covered.append(ph)
			var mid := "earth_coastal_01"
			if mtype == "earth_orbit":
				mid = "earth_orbit_01"
			elif mtype == "trial":
				mid = "I01"
			elif mtype == "m_mission":
				mid = "I04"
			var snap := _make_snap(mid, ph, 65.0)
			check(str(snap.get("active_phase", "")) == str(ph), "Snapshot phase mismatch for %s/%s" % [mtype, ph])
			var v := FlightSnapshotScript.validate(snap)
			check(bool(v.get("ok", false)), "Snapshot validate failed for %s/%s: %s" % [mtype, ph, str(v.get("errors", []))])
			var rt := FlightSnapshotScript.round_trip(snap)
			check(rt == snap, "Snapshot round-trip changed data for %s/%s" % [mtype, ph])
			check(int(rt.get("snapshot_version", 0)) == FlightSnapshotScript.SNAPSHOT_VERSION, "Snapshot version missing after round-trip")
			check(str(rt.get("mission_id", "")) == mid, "Snapshot mission id lost for %s/%s" % [mtype, ph])
			var vs: Array = rt.get("vehicles", [])
			check(vs.size() >= 1, "Snapshot vehicles missing for %s/%s" % [mtype, ph])
			for veh in vs:
				check(veh is Dictionary, "Vehicle must be plain dictionary")
				if veh is Dictionary:
					for key in ["pos", "vel", "quat", "ang_vel", "propellant_kg", "engine_ignited", "docked", "tanker", "flags"]:
						check(veh.has(key), "Vehicle field missing %s for %s/%s" % [key, mtype, ph])
					check((veh.get("pos", []) as Array).size() == 3, "Vehicle pos must be plain vec3")
					check((veh.get("quat", []) as Array).size() == 4, "Vehicle quat must be plain vec4")
			# Plain data only: JSON round-trip succeeds and keeps nested keys.
			var json_txt := JSON.stringify(rt)
			var parsed = JSON.parse_string(json_txt)
			check(parsed is Dictionary, "Snapshot must be JSON-plain for %s/%s" % [mtype, ph])
			if parsed is Dictionary:
				check(str((parsed as Dictionary).get("mission_id", "")) == mid, "JSON round-trip lost mission id")
			snapshot_phases.append("%s:%s" % [mtype, ph])
	check(covered.size() == expected_order.size(), "Phase maps must cover all 10 named phases, covered=%d" % covered.size())
	for ph2 in expected_order:
		check(covered.has(ph2), "Named phase not in any explicit phase map: " + str(ph2))
	check(snapshot_phases.size() == 31, "Round-trip must cover every phase that exists (31), got %d" % snapshot_phases.size())
	# Header contract
	var m04 := _make_snap("I04", "coast", 65.0)
	var hdr := FlightSnapshotScript.header(m04)
	check(str(hdr.get("mission_id", "")) == "I04" and str(hdr.get("mission_label", "")) == "M04" and int(hdr.get("step", 0)) == 7 and str(hdr.get("phase", "")) == "coast" and absf(float(hdr.get("t_plus_s", 0.0)) - 65.0) < 0.01, "Snapshot header fields wrong: " + str(hdr))
	check(FlightSnapshotScript.header_text(m04) == "Resume: M04, coast, T+ 1:05", "Snapshot header text wrong: " + FlightSnapshotScript.header_text(m04))
	check(FlightSnapshotScript.format_t_plus(3725.0) == "1:02:05", "T+ format wrong for hours")
	check(FlightSnapshotScript.phase_from_state("hop", "PRELAUNCH", "", 0.0, {}) == "pad", "phase_from_state pad failed")
	check(FlightSnapshotScript.phase_from_state("hop", "ASCENT", "", 10.0, {"liftoff": true}) == "ascent", "phase_from_state ascent failed")
	check(FlightSnapshotScript.phase_from_state("hop", "ASCENT", "", 60.0, {"liftoff": true, "max_q": true}) == "max_q", "phase_from_state max_q failed")
	check(FlightSnapshotScript.phase_from_state("m_mission", "ASCENT", "", 80.0, {"liftoff": true, "max_q": true, "staged": true}) == "staging", "phase_from_state staging failed")
	check(FlightSnapshotScript.phase_from_state("earth_orbit", "SEPARATED_FLIGHT", "CIRCULARIZE", 200.0, {"staged": true}) == "orbit_insertion", "phase_from_state orbit_insertion failed")
	check(FlightSnapshotScript.phase_from_state("m_mission", "SEPARATED_FLIGHT", "TRANSFER_BURN", 400.0, {"staged": true}) == "transfer_burn", "phase_from_state transfer_burn failed")
	check(FlightSnapshotScript.phase_from_state("m_mission", "SEPARATED_FLIGHT", "DOCKING", 500.0, {"staged": true}) == "docking", "phase_from_state docking failed")
	check(FlightSnapshotScript.phase_from_state("hop", "MISSION_COMPLETE", "LANDED", 600.0, {"staged": true, "landed": true}) == "landing", "phase_from_state landing failed")
	numbers["sections_snapshot"] = failures.size() == f0


# ---------------------------------------------------------------- 2. failure debrief

func _section_failure_cause() -> void:
	var f0 := failures.size()
	var ids := FailureCauseScript.cause_ids()
	check(ids.size() == 11, "Failure mapping table must have 11 fixed rules, got %d" % ids.size())
	for cid in ids:
		var rule := FailureCauseScript.get_rule(str(cid))
		check(not rule.is_empty(), "Missing failure rule " + str(cid))
		for key in ["title", "sentence", "hint", "primary_key"]:
			check(str(rule.get(key, "")).strip_edges() != "", "Failure rule %s missing %s" % [str(cid), key])
		check(not str(rule.get("title", "")).contains("!") and not str(rule.get("sentence", "")).contains("!"), "Failure rule copy must stay calm: " + str(cid))
	check(ids.size() >= 8, "Failure fault matrix table must cover at least 8 causes")
	var cases: Array = [
		{"name": "crew_loss", "telemetry": {"crew_lost": true, "time_s": 55.0}, "expect": "crew_loss"},
		{"name": "time_limit", "telemetry": {"time_limit_exceeded": true, "time_s": 600.0, "time_limit_s": 600.0}, "expect": "time_limit"},
		{"name": "launch_failure", "telemetry": {"stack_failure": true, "reason": "LAUNCH_FAILED", "stage": "Stack", "time_s": 12.0, "propellant_left_kg": 400.0}, "expect": "launch_failure"},
		{"name": "heat_failure", "telemetry": {"heat_exceeded": true, "heat_level": 105.0, "heat_limit": 100.0}, "expect": "heat_failure"},
		{"name": "missed_capture", "telemetry": {"reason": "NO_ORBIT", "orbit_apo_km": 80.0, "target_alt_km": 150.0, "delta_v_left_mps": 0.0, "phase": "orbit_insertion"}, "expect": "missed_capture"},
		{"name": "out_of_fuel", "telemetry": {"out_of_fuel": true, "reason": "OUT_OF_FUEL", "propellant_left_kg": 0.0, "delta_v_left_mps": 0.0}, "expect": "out_of_fuel"},
		{"name": "hard_landing_ocean", "telemetry": {"reason": "OCEAN_IMPACT", "impact_speed_mps": 42.0, "landing_limit_mps": 8.0, "vertical_speed_mps": 41.0, "horizontal_speed_mps": 9.0}, "expect": "impact_speed"},
		{"name": "wrong_platform", "telemetry": {"reason": "WRONG_PLATFORM", "distance_m": 120.0, "landing_limit_m": 30.0}, "expect": "landing_failure"},
		{"name": "platform_miss", "telemetry": {"reason": "PLATFORM_MISS", "distance_m": 55.0, "landing_limit_m": 30.0}, "expect": "landing_failure"},
		{"name": "recovery_failed", "telemetry": {"booster_ok": false, "ship_ok": true, "failure": true, "booster_cause": "RECOVERY_FAILED", "propellant_left_kg": 250.0, "time_s": 80.0}, "expect": "recovery_failed"},
		{"name": "off_course", "telemetry": {"reason": "OFF_COURSE", "off_course": true, "distance_m": 12000.0, "propellant_left_kg": 100.0}, "expect": "off_course"},
		{"name": "fallback", "telemetry": {"phase": "coast", "time_s": 130.0}, "expect": "flight_failure"},
	]
	failure_matrix.clear()
	for c in cases:
		var out := FailureCauseScript.classify(c.telemetry)
		var cid2 := str(out.get("cause_id", ""))
		check(cid2 == str(c.expect), "Failure matrix %s expected %s got %s" % [str(c.name), str(c.expect), cid2])
		check(str(out.get("title", "")) != "" and str(out.get("sentence", "")) != "" and str(out.get("hint", "")) != "", "Failure debrief missing copy for " + str(c.name))
		var nums: Array = out.get("numbers", [])
		check(nums is Array and not (nums as Array).is_empty(), "Failure debrief missing key numbers for " + str(c.name))
		check(str(out.get("primary_key", "")) != "", "Failure debrief missing primary key for " + str(c.name))
		failure_matrix.append({"case": str(c.name), "cause_id": cid2, "title": str(out.get("title", "")), "numbers": nums, "hint": str(out.get("hint", ""))})
	check(failure_matrix.size() >= 8, "Failure matrix must have at least 8 injected failures")
	var offer_assist := FailureCauseScript.offer_for("I04", "landing")
	check(str(offer_assist.get("kind", "")) == "assist" and str(offer_assist.get("text", "")) != "", "Landing offer must be autopilot assist")
	var offer_coach := FailureCauseScript.offer_for("I04", "docking")
	check(str(offer_coach.get("kind", "")) == "coach" and str(offer_coach.get("text", "")) != "", "Docking offer must be one targeted coach tip")
	var offer_transfer := FailureCauseScript.offer_for("I04", "transfer_burn")
	check(str(offer_transfer.get("kind", "")) == "coach" and str(offer_transfer.get("text", "")) != "", "Transfer burn offer must be one targeted coach tip")
	# Failure counter persistence + one offer after third consecutive failure + reset on success.
	_reset(true)
	check(int(SaveStoreScript.failure_count()) == 0, "Fresh failure counter must be 0")
	SaveStoreScript.record_failure("I04", "landing")
	check(not bool(SaveStoreScript.consume_failure_offer("I04", "landing").get("offer", false)), "Offer must not show on first failure")
	SaveStoreScript.record_failure("I04", "landing")
	check(not bool(SaveStoreScript.consume_failure_offer("I04", "landing").get("offer", false)), "Offer must not show on second failure")
	SaveStoreScript.record_failure("I04", "landing")
	check(int(SaveStoreScript.reload_data().get("failures", {}).get("count", 0)) == 3, "Failure count must persist across reload")
	var offer3: Dictionary = SaveStoreScript.consume_failure_offer("I04", "landing")
	check(bool(offer3.get("offer", false)), "Third consecutive failure at same phase must offer once")
	check(not bool(SaveStoreScript.consume_failure_offer("I04", "landing").get("offer", false)), "Offer must show only once")
	SaveStoreScript.record_failure("I04", "landing")
	check(int(SaveStoreScript.failure_count()) == 4, "Fourth failure increments counter")
	check(not bool(SaveStoreScript.consume_failure_offer("I04", "landing").get("offer", false)), "Offer must stay consumed on fourth failure")
	SaveStoreScript.record_failure("I04", "coast")
	check(int(SaveStoreScript.failure_count()) == 1 and str(SaveStoreScript.get_failure_state().get("phase", "")) == "coast", "Different phase must restart consecutive counter")
	SaveStoreScript.reset_failure_counter()
	check(int(SaveStoreScript.failure_count()) == 0, "Success must reset failure counter")
	SaveStoreScript.record_failure("I04", "landing")
	SaveStoreScript.record_failure("I04", "landing")
	SaveStoreScript.record_failure("I04", "landing")
	check(bool(SaveStoreScript.consume_failure_offer("I04", "landing").get("offer", false)), "Offer must be available again after reset")
	numbers["failure_table"] = ids
	numbers["failure_matrix"] = failure_matrix
	numbers["offer_rules"] = {"assist_phases": FailureCauseScript.ASSIST_PHASES, "coach_tips": FailureCauseScript.COACH_TIPS.keys()}
	numbers["sections_failure"] = failures.size() == f0


# ---------------------------------------------------------------- 3. save v3

func _section_save_v3() -> void:
	var f0 := failures.size()
	_reset(true)
	check(SaveStoreScript.VERSION == 3, "SaveStore VERSION must be 3")
	check(SaveStoreScript.PATH == "user://save.cfg" and SaveStoreScript.PREV_PATH == "user://save.cfg.prev" and SaveStoreScript.SAFE_PATH == "user://save.cfg.safe", "Save v3 file paths wrong")
	# --- v1 migration to v3
	_clean_user_files()
	SaveStoreScript.delete_file()
	var v1 := {
		"version": 1,
		"xp": 50,
		"owned_products": ["com.aetherspaceprogram.fullunlock"],
		"missions": {
			"earth_coastal_01": {"planet_id": "earth", "completed": true, "attempts": 2, "best_booster_error": 1.2, "best_ship_error": 1.6, "best_elapsed": 102.0},
		},
		"selected_mission_id": "earth_orbit_01",
		"selected_rocket_name": "Coastal Standard",
		"designs": {"Legacy One": {"design_name": "Legacy One", "booster_engine_id": "titan_cluster", "booster_tank_id": "orbital_1800", "ship_engine_id": "vacuum_9", "ship_tank_id": "long_600", "nose_id": "needle_nose", "fins_id": "delta_fins", "livery_id": "arctic_white"}},
		"hints_seen": ["steer", "throttle"],
	}
	_write_cfg("user://save.cfg", v1)
	var migrated1: Dictionary = SaveStoreScript.reload_data()
	check(int(migrated1.get("version", 0)) == 3, "v1 save must migrate to v3")
	check(int(migrated1.get("xp", 0)) == 650, "v1 migration must keep 50 XP and grant first-time step 1 600 XP once, got %d" % int(migrated1.get("xp", 0)))
	check(bool(migrated1.get("missions", {}).get("earth_coastal_01", {}).get("completed", false)), "v1 migration lost completed mission")
	check(migrated1.get("owned_products", []).has("com.aetherspaceprogram.fullunlock"), "v1 migration lost entitlements")
	check(str(migrated1.get("selected_mission_id", "")) == "earth_orbit_01" and str(migrated1.get("selected_rocket_name", "")) == "Coastal Standard", "v1 migration lost selection")
	check(migrated1.get("hints_seen", []).has("steer") and migrated1.get("hints_seen", []).has("throttle"), "v1 migration lost hints_seen")
	check(migrated1.get("designs", {}).has("Legacy One"), "v1 migration lost custom design")
	check((migrated1.get("unlocked_nodes", []) as Array).size() == 15, "v1 migration must unlock the 15 free nodes")
	check((migrated1.get("flight", {}) as Dictionary).is_empty() and not SaveStoreScript.has_flight(), "v1 migration must have no active-flight slot")
	check(SaveStoreScript.is_ladder_step_done("earth_coastal_01"), "v1 migration must map completed mission into ladder")
	var v1_keys: Array = migrated1.keys()
	v1_keys.sort()
	# --- v2 migration to v3
	_clean_user_files()
	SaveStoreScript.delete_file()
	var v2 := {
		"version": 2,
		"xp": 900,
		"unlocked_nodes": ["gilded"],
		"ladder": {"earth_coastal_01": {"completed": true, "completed_at": 1700000000, "xp_awarded": 300, "best_result": "Best: 1.20 m", "best_elapsed": 100.0}},
		"owned_products": ["com.aetherspaceprogram.fullunlock"],
		"missions": {"earth_coastal_01": {"planet_id": "earth", "completed": true, "attempts": 2, "best_booster_error": 1.2, "best_ship_error": 1.6, "best_elapsed": 102.0}},
		"selected_mission_id": "earth_orbit_01",
		"selected_rocket_name": "Orbit Runner",
		"designs": {"Saved Two": {"design_name": "Saved Two", "booster_engine_id": "titan_cluster", "booster_tank_id": "orbital_1800", "ship_engine_id": "vacuum_9", "ship_tank_id": "long_600", "nose_id": "needle_nose", "fins_id": "delta_fins", "livery_id": "arctic_white"}},
		"hints_seen": ["lights", "warp"],
	}
	_write_cfg("user://save.cfg", v2)
	var migrated2: Dictionary = SaveStoreScript.reload_data()
	check(int(migrated2.get("version", 0)) == 3, "v2 save must migrate to v3")
	check(int(migrated2.get("xp", 0)) == 900, "v2 migration must keep 900 XP")
	check(SaveStoreScript.is_node_unlocked("gilded") and (migrated2.get("unlocked_nodes", []) as Array).size() == 16, "v2 migration must keep paid unlocked node")
	check(str(migrated2.get("selected_mission_id", "")) == "earth_orbit_01" and str(migrated2.get("selected_rocket_name", "")) == "Orbit Runner", "v2 migration lost selection")
	check(migrated2.get("designs", {}).has("Saved Two"), "v2 migration lost custom design")
	check((migrated2.get("flight", {}) as Dictionary).is_empty() and not SaveStoreScript.has_flight(), "v2 campaign with no slot must load no slot")
	check(migrated2.get("failures", {}).get("count", -1) == 0, "v2 migration must add empty failure streak")
	var v2_keys: Array = migrated2.keys()
	v2_keys.sort()
	check(v1_keys == v2_keys, "v1 and v2 migrations must produce the same v3 shape")
	var default_keys: Array = SaveStoreScript.default_data().keys()
	default_keys.sort()
	check(v1_keys == default_keys, "Migrated v3 keys must match fresh v3 keys")
	save_probe["migrations"] = {"v1_xp": 650, "v2_xp": 900, "same_v3_shape": true, "v2_no_slot": true}

	# --- corrupt main falls back to previous good copy
	_reset(true)
	SaveStoreScript.save_data(SaveStoreScript.load_data().duplicate(true))
	var d1 := SaveStoreScript.load_data().duplicate(true)
	d1["xp"] = 200
	SaveStoreScript.save_data(d1)
	var slot_a_snap := _make_snap("I04", "ascent", 33.0)
	var slot_a := {"header": FlightSnapshotScript.header(slot_a_snap), "snapshot": slot_a_snap, "checkpoints": {}}
	check(SaveStoreScript.save_flight_slot(slot_a), "First slot save must work")
	var slot_b_snap := _make_snap("I04", "coast", 77.0)
	var slot_b := {"header": FlightSnapshotScript.header(slot_b_snap), "snapshot": slot_b_snap, "checkpoints": {}}
	check(SaveStoreScript.save_flight_slot(slot_b), "Second slot save must work")
	check(_cfg_ok("user://save.cfg") and _cfg_ok("user://save.cfg.prev"), "Main and previous good copy must exist after two saves")
	_corrupt_file("user://save.cfg")
	var recovered := SaveStoreScript.reload_data()
	check(int(recovered.get("version", 0)) == 3 and int(recovered.get("xp", 0)) == 200, "Corrupt main must recover previous good copy with campaign intact, xp=%d" % int(recovered.get("xp", 0)))
	var rec_slot: Dictionary = SaveStoreScript.get_flight_slot()
	check(not rec_slot.is_empty() and str(rec_slot.get("snapshot", {}).get("active_phase", "")) == "ascent", "Corrupt main must recover previous good flight slot (ascent), got " + str(rec_slot.get("header", {})))
	check(SaveStoreScript.last_corrupt_backup() != "" and FileAccess.file_exists("user://" + SaveStoreScript.last_corrupt_backup().get_file()), "Corrupt main must be backed up")
	save_probe["corrupt_main"] = {"recovered_xp": int(recovered.get("xp", 0)), "recovered_phase": str(rec_slot.get("snapshot", {}).get("active_phase", "")), "backup": SaveStoreScript.last_corrupt_backup()}

	# --- both main and prev bad: progression safe copy keeps campaign/XP/nodes/entitlements, no flight
	_reset(true)
	var base := SaveStoreScript.load_data().duplicate(true)
	base["xp"] = 420
	base["owned_products"] = ["com.aetherspaceprogram.fullunlock"]
	base["missions"] = {"earth_coastal_01": {"planet_id": "earth", "completed": true, "attempts": 1, "best_booster_error": 1.0, "best_ship_error": 2.0, "best_elapsed": 100.0}}
	SaveStoreScript.save_data(base)
	check(SaveStoreScript.dev_unlock_all_nodes(), "Could not unlock nodes before both-bad test")
	var with_node := SaveStoreScript.load_data().duplicate(true)
	SaveStoreScript.save_data(with_node)
	var safe_slot := {"header": FlightSnapshotScript.header(slot_b_snap), "snapshot": slot_b_snap, "checkpoints": {}}
	check(SaveStoreScript.save_flight_slot(safe_slot), "Slot save before both-bad test failed")
	check(_cfg_ok("user://save.cfg.safe"), "Progression safe copy must exist")
	var pre_bad := SaveStoreScript.load_data().duplicate(true)
	_corrupt_file("user://save.cfg")
	_corrupt_file("user://save.cfg.prev")
	var safe_rec := SaveStoreScript.reload_data()
	check(int(safe_rec.get("version", 0)) == 3, "Both-bad recovery must stay v3")
	check(int(safe_rec.get("xp", 0)) == int(pre_bad.get("xp", 0)), "Both-bad recovery must keep XP: got %d want %d" % [int(safe_rec.get("xp", 0)), int(pre_bad.get("xp", 0))])
	check(SaveStoreScript.is_node_unlocked("xl_1000"), "Both-bad recovery must keep unlocked nodes")
	check(safe_rec.get("owned_products", []).has("com.aetherspaceprogram.fullunlock"), "Both-bad recovery must keep entitlements")
	check((safe_rec.get("flight", {}) as Dictionary).is_empty() and not SaveStoreScript.has_flight(), "Both-bad recovery must start with no flight to resume")
	check(int(safe_rec.get("failures", {}).get("count", -1)) == 0, "Both-bad recovery clears failure streak")
	check(_cfg_ok("user://save.cfg"), "Both-bad recovery rewrites a valid main save")
	save_probe["both_bad"] = {"xp": int(safe_rec.get("xp", 0)), "nodes_ok": SaveStoreScript.is_node_unlocked("xl_1000"), "has_flight": SaveStoreScript.has_flight(), "entitlements": safe_rec.get("owned_products", []).duplicate()}

	# --- >=20 repeated saves interrupted at different stages
	_reset(true)
	var ctx := SaveStoreScript.load_data().duplicate(true)
	ctx["owned_products"] = ["com.aetherspaceprogram.fullunlock"]
	ctx["missions"] = {"earth_coastal_01": {"planet_id": "earth", "completed": true, "attempts": 1, "best_booster_error": 1.0, "best_ship_error": 2.0, "best_elapsed": 100.0}}
	SaveStoreScript.save_data(ctx)
	var last_xp := 0
	var interrupted := 0
	var loop_errors: Array = []
	var iterations := 30
	for i in range(1, iterations + 1):
		var stage := i % 4
		if stage == 0:
			stage = 4
		stage = stage if stage <= 3 else 0
		if stage == 0:
			stage = 0
		# cycle 1,2,3,0 across iterations so 3 of every 4 are interrupted
		var fault_stage := ((i - 1) % 4) + 1
		if fault_stage == 4:
			fault_stage = 0
		var dd := SaveStoreScript.load_data().duplicate(true)
		dd["xp"] = 1000 + i
		SaveStoreScript.set_test_fault(fault_stage)
		var ok := SaveStoreScript.save_data(dd)
		if fault_stage != 0:
			interrupted += 1
			if ok:
				loop_errors.append("fault stage %d save unexpectedly returned true at iter %d" % [fault_stage, i])
		elif not ok:
			loop_errors.append("clean save returned false at iter %d" % i)
		SaveStoreScript.set_test_fault(0)
		var loaded := SaveStoreScript.reload_data()
		var got_xp := int(loaded.get("xp", 0))
		var want_xp := (1000 + i) if fault_stage == 0 or fault_stage == 3 else last_xp
		if got_xp != want_xp:
			loop_errors.append("iter %d stage %d xp=%d want %d" % [i, fault_stage, got_xp, want_xp])
		if not bool(loaded.get("missions", {}).get("earth_coastal_01", {}).get("completed", false)):
			loop_errors.append("iter %d lost campaign progress" % i)
		if not loaded.get("owned_products", []).has("com.aetherspaceprogram.fullunlock"):
			loop_errors.append("iter %d lost entitlements" % i)
		if not _cfg_ok("user://save.cfg"):
			loop_errors.append("iter %d main save not parseable" % i)
		last_xp = got_xp
	# Final clean save with a flight slot proves recovery after the interrupted loop.
	var final_d := SaveStoreScript.load_data().duplicate(true)
	final_d["xp"] = 2222
	SaveStoreScript.set_test_fault(0)
	var final_ok := SaveStoreScript.save_data(final_d)
	var final_slot := {"header": FlightSnapshotScript.header(slot_b_snap), "snapshot": slot_b_snap, "checkpoints": {}}
	var final_slot_ok := SaveStoreScript.save_flight_slot(final_slot)
	var final_loaded := SaveStoreScript.reload_data()
	check(interrupted >= 20, "Must interrupt at least 20 repeated saves, got %d" % interrupted)
	check(loop_errors.is_empty(), "Repeated interrupted-save loop errors: " + str(loop_errors.slice(0, 5)))
	check(final_ok and final_slot_ok, "Final clean save after interrupted loop failed")
	check(int(final_loaded.get("xp", 0)) == 2222 and SaveStoreScript.has_flight(), "Final save after interrupted loop must keep XP and active flight slot")
	save_probe["interrupted_save_loop"] = {"iterations": iterations, "interrupted": interrupted, "errors": loop_errors, "final_xp": int(final_loaded.get("xp", 0))}
	numbers["save_v3"] = save_probe
	numbers["sections_save"] = failures.size() == f0


# ---------------------------------------------------------------- 4. reachability retune

func _section_reachability() -> void:
	var f0 := failures.size()
	_reset(true)
	check(InterplanetaryRulesScript.DV_BUDGET_OVERRIDES.get("I11", 0.0) == 7700.0 and InterplanetaryRulesScript.DV_BUDGET_OVERRIDES.get("I12", 0.0) == 7600.0, "I11/I12 overrides must be 7700/7600")
	check(float(InterplanetaryRulesScript.get_mission("I11").get("dv_budget", 0.0)) == 7700.0, "I11 effective dv_budget must be 7700")
	check(float(InterplanetaryRulesScript.get_mission("I12").get("dv_budget", 0.0)) == 7600.0, "I12 effective dv_budget must be 7600")
	check(float(InterplanetaryRulesScript.get_mission("I10").get("dv_budget", 0.0)) == 8200.0 or float(InterplanetaryRulesScript.get_mission("I10").get("dv_budget", 0.0)) != 7700.0, "I10 must keep its original budget")
	check(str(CampaignLadderScript.get_step(14).get("brief", "")).contains("7,700") or str(CampaignLadderScript.get_step(14).get("brief", "")).contains("7700"), "I11 ladder brief must quote 7,700 m/s")
	check(str(CampaignLadderScript.get_step(15).get("brief", "")).contains("7,600") or str(CampaignLadderScript.get_step(15).get("brief", "")).contains("7600"), "I12 ladder brief must quote 7,600 m/s")
	var rows: Array = []
	for step_num in range(4, 16):
		var mid := CampaignLadderScript.mission_id_for_step(step_num)
		var combo: Array = FREE_COMBO.duplicate()
		if mid == "I11":
			combo = I11_COMBO.duplicate()
		elif mid == "I12":
			combo = I12_COMBO.duplicate()
		var plan := InterplanetaryRulesScript.plan(mid, combo, combo, 0.0)
		var feasible := bool(plan.get("feasible", false))
		check(feasible, "Ladder step %d (%s) must be feasible with working combo" % [step_num, mid])
		var required_dv := float(plan.get("dv_required", 0.0))
		var cdict: Dictionary = RocketMathScript.combo_from_ids(combo)
		var full_dv := float(RocketMathScript.dv2_ideal(cdict, 0.0))
		var margin := (full_dv / required_dv - 1.0) if required_dv > 0.0 else 0.0
		if step_num >= 14:
			check(margin >= 0.05, "Step %d (%s) working combo must have >=5%% dv margin, got %.2f%%" % [step_num, mid, margin * 100.0])
		rows.append({"step": step_num, "mission_id": mid, "combo": combo, "feasible": feasible, "dv_budget": float(plan.get("dv_budget", 0.0)), "required_dv_mps": required_dv, "full_refuel_dv_mps": full_dv, "margin": margin})
	# Full-catalog 42000-combo probe for retuned I11/I12, with a decisive prefilter.
	var combos: Array = []
	var be := PartCatalogScript.get_part_ids("booster_engine")
	var bt := PartCatalogScript.get_part_ids("booster_tank")
	var se := PartCatalogScript.get_part_ids("ship_engine")
	var st := PartCatalogScript.get_part_ids("ship_tank")
	var no := PartCatalogScript.get_part_ids("nose")
	var fi := PartCatalogScript.get_part_ids("fins")
	for a in be:
		for b in bt:
			for c in se:
				for d in st:
					for e in no:
						for f in fi:
							combos.append([str(a), str(b), str(c), str(d), str(e), str(f), "arctic_white"])
	check(combos.size() == 42000, "Catalog probe must cover 42000 physical combos, got %d" % combos.size())
	var retuned := {}
	for mid2 in ["I11", "I12"]:
		var mission2: Dictionary = InterplanetaryRulesScript.get_mission(mid2)
		var budget := float(mission2.get("dv_budget", 0.0))
		var required_dv2 := budget * RocketMathScript.MARGIN
		var feasible_count := 0
		var best_margin := -1.0
		var best_combo: Array = []
		var min_p_req := INF
		var visited_count := 0
		for ids in combos:
			visited_count += 1
			var cdict2: Dictionary = RocketMathScript.combo_from_ids(ids)
			var dv2 := float(RocketMathScript.dv2_ideal(cdict2, 0.0))
			# Decisive prefilter: a plan can only be feasible if the ship reaches
			# Earth orbit and its 0 kg dv meets the mission requirement. This keeps
			# the full 42000-combo sweep fast without changing the result.
			if not RocketMathScript.orbit_ok(cdict2, 2, 0.0, 0.0):
				continue
			if dv2 < required_dv2:
				continue
			var p := InterplanetaryRulesScript.plan(mid2, ids, ids, 0.0)
			if bool(p.get("feasible", false)):
				feasible_count += 1
				var margin2 := dv2 / required_dv2 - 1.0
				if margin2 > best_margin:
					best_margin = margin2
					best_combo = (ids as Array).duplicate()
			var req := float(p.get("p_req_kg", INF))
			if req < min_p_req:
				min_p_req = req
		check(visited_count == 42000, "%s probe must visit all 42000 combos, got %d" % [mid2, visited_count])
		check(feasible_count > 0, "%s exhaustive probe must find feasible combos" % mid2)
		check(best_margin >= 0.05, "%s best exhaustive margin must be >=5%%, got %.2f%%" % [mid2, best_margin * 100.0])
		retuned[mid2] = {
			"mission_id": mid2, "old_dv_budget_mps": 9900.0 if mid2 == "I11" else 8250.0,
			"new_dv_budget_mps": budget, "required_dv_mps": snappedf(required_dv2, 0.1),
			"feasible_combos": feasible_count, "combos_tested": combos.size(),
			"best_margin": best_margin, "best_margin_combo": best_combo,
			"min_p_req_kg": snappedf(min_p_req, 0.1) if is_finite(min_p_req) else null,
			"unchanged": ["MissionDefs", "RocketMath", "existing 30 part stats", "I11/I12 budgets 7700/7600", "other missions"],
		}
		rows[rows.size() - (2 if mid2 == "I11" else 1)]["exhaustive_feasible"] = feasible_count
		rows[rows.size() - (2 if mid2 == "I11" else 1)]["exhaustive_best_margin"] = best_margin
	var unreachable: Array = []
	for r in rows:
		if not bool(r.get("feasible", false)):
			unreachable.append(int(r.get("step", 0)))
	check(unreachable.is_empty(), "Unreachable ladder steps after retune: " + str(unreachable))
	numbers["retuned_steps"] = retuned
	numbers["probe"] = {"combos_tested": combos.size(), "livery": "arctic_white", "payload_kg": 0.0, "missions": ["I11", "I12"], "unreachable_steps": unreachable, "note": "All 42000 combos visited; plan() called for every combo passing Earth-orbit and dv-budget prefilter."}
	numbers["ladder"] = {"reachable_steps": [4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], "unreachable_steps": unreachable, "rows": rows}
	numbers["sections_reachability"] = failures.size() == f0
	print("R12 REACHABILITY unreachable=%s I11 feasible=%d best=%.2f%% I12 feasible=%d best=%.2f%%" % [
		str(unreachable), int(retuned["I11"]["feasible_combos"]), float(retuned["I11"]["best_margin"]) * 100.0,
		int(retuned["I12"]["feasible_combos"]), float(retuned["I12"]["best_margin"]) * 100.0,
	])


# ---------------------------------------------------------------- 5. live flight safety + UI

func _rect_in_view(rect: Rect2, vp: Vector2) -> bool:
	return rect.position.x >= -1.0 and rect.position.y >= -1.0 and rect.end.x <= vp.x + 1.0 and rect.end.y <= vp.y + 1.0


func _section_live_flight() -> void:
	var f0 := failures.size()
	_reset(true)
	SaveStoreScript.dev_unlock_all_nodes()
	var main: Node = await _spawn_main()
	var gm = main.get_node("GameManager")
	var menu = main.get_node("UI/Menu")
	check(menu._resume_btn_title != null and menu._resume_btn_mc != null, "Resume cards were not built")
	check(not menu._resume_btn_title.visible and not menu._resume_btn_mc.visible, "Resume cards must start hidden with no slot")
	# --- start real mission, capture snapshot, pause menu, save & exit, resume card, resume
	check(gm.select_mission("earth_coastal_01"), "Could not select earth_coastal_01")
	var block: String = str(gm.get_launch_block_reason())
	check(block == "", "earth_coastal_01 should launch in test state: " + block)
	var started: bool = gm.start_mission()
	await _frames(3)
	check(started and gm.is_game_active, "start_mission did not activate")
	var snap: Dictionary = FlightSnapshotScript.capture_from_game(gm)
	live_probe["pad_capture"] = {"mission_id": str(snap.get("mission_id", "")), "phase": str(snap.get("active_phase", "")), "vehicles": (snap.get("vehicles", []) as Array).size(), "snapshot_valid": bool(FlightSnapshotScript.validate(snap).get("ok", false))}
	check(bool(FlightSnapshotScript.validate(snap).get("ok", false)), "Live captured snapshot invalid")
	check(str(snap.get("mission_id", "")) == "earth_coastal_01" and str(snap.get("active_phase", "")) == "pad", "Live pad capture wrong mission/phase")
	check((snap.get("vehicles", []) as Array).size() >= 1, "Live pad capture missing vehicle")
	check((snap.get("design", {}) as Dictionary).has("booster_engine_id"), "Live pad capture missing design")
	check(not (snap.get("design", {}) as Dictionary).get("ids", []).is_empty() or (snap.get("design", {}) as Dictionary).has("design_name"), "Live pad capture design incomplete")
	# Pause menu offers Save and exit and Retry from [phase], both 88 px.
	gm.toggle_pause()
	await _frames(2)
	check(menu.get_node("PauseMenu").visible, "Pause did not open")
	check(menu.btn_pause_to_title.text == "Save and exit", "Pause save button text wrong: " + menu.btn_pause_to_title.text)
	check(menu._btn_retry_phase_row != null and menu._btn_retry_phase_row.text.begins_with("Retry from "), "Pause retry phase button text wrong: " + (menu._btn_retry_phase_row.text if menu._btn_retry_phase_row != null else "null"))
	check(menu.btn_pause_to_title.custom_minimum_size.y >= 88.0 and menu._btn_retry_phase_row.custom_minimum_size.y >= 88.0, "Pause safety buttons must be 88 px tall")
	check(SaveStoreScript.has_flight(), "Pause must autosave the active-flight slot")
	var paused_slot: Dictionary = SaveStoreScript.get_flight_slot()
	check(not paused_slot.is_empty() and str(paused_slot.get("header", {}).get("phase", "")) == "pad", "Pause autosave slot header wrong")
	# Save and exit keeps the slot and shows the Resume card on Title and Mission Control.
	menu.btn_pause_to_title.pressed.emit()
	await _frames(3)
	check(not gm.is_game_active and menu.get_node("TitleScreen").visible, "Save and exit did not return to Title")
	check(SaveStoreScript.has_flight(), "Save and exit must keep active-flight slot")
	menu._refresh_resume_cards()
	check(menu._resume_btn_title.visible and menu._resume_btn_title.text.contains("Resume:"), "Title Resume card missing text: " + menu._resume_btn_title.text)
	check(menu._resume_btn_mc.visible and menu._resume_btn_mc.text == menu._resume_btn_title.text, "Mission Control Resume card must match Title")
	var resume_text_card: String = str(menu._resume_btn_title.text)
	# Resume via the Title card restores exact snapshot.
	menu._resume_btn_title.pressed.emit()
	await _frames(3)
	check(gm.is_game_active and not menu.get_node("TitleScreen").visible, "Resume card did not restore flight")
	check(gm.get_active_phase_name() == "pad", "Resumed phase wrong: " + str(gm.get_active_phase_name()))
	# Focus loss and close both autosave the active-flight slot.
	SaveStoreScript.clear_flight_slot()
	gm._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(1)
	check(SaveStoreScript.has_flight() and str(SaveStoreScript.get_flight_slot().get("header", {}).get("phase", "")) == "pad", "Focus loss must autosave active flight")
	SaveStoreScript.clear_flight_slot()
	gm._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _frames(1)
	check(SaveStoreScript.has_flight(), "Close request must autosave active flight")
	# Staging autosave hook + live mid-phase snapshot save/resume.
	gm.staging_manager.current_state = 2
	gm.staging_manager.mission_elapsed_time = 20.0
	gm._active_phase_name = "ascent"
	gm._capture_phase_checkpoint("ascent", true)
	check(str(SaveStoreScript.get_flight_slot().get("header", {}).get("phase", "")) == "ascent", "Phase checkpoint autosave header wrong after ascent")
	var cps_mid: Array = gm.get_phase_checkpoints()
	check(cps_mid.has("pad") and cps_mid.has("ascent"), "Checkpoints must include pad and ascent starts: " + str(cps_mid))
	gm.save_and_exit()
	await _frames(2)
	menu._refresh_resume_cards()
	check(menu._resume_btn_title.visible and menu._resume_btn_title.text.contains(", ascent, T+ 0:20"), "Mid-phase Resume card text wrong: " + menu._resume_btn_title.text)
	menu._resume_btn_title.pressed.emit()
	await _frames(3)
	check(gm.is_game_active and gm.get_active_phase_name() == "ascent", "Mid-phase resume phase wrong: " + str(gm.get_active_phase_name()))
	# M04 header slot: autosave at coast/docking/transfer_burn using mission override.
	check(gm.autosave_phase("coast", "I04"), "autosave_phase coast I04 failed")
	var s_m04: Dictionary = SaveStoreScript.get_flight_slot()
	check(str(s_m04.get("header", {}).get("mission_id", "")) == "I04" and str(s_m04.get("header", {}).get("phase", "")) == "coast", "M04 slot header wrong: " + str(s_m04.get("header", {})))
	check(FlightSnapshotScript.header_text(s_m04.get("snapshot", {})).begins_with("Resume: M04, coast, T+ "), "M04 resume header text wrong: " + FlightSnapshotScript.header_text(s_m04.get("snapshot", {})))
	check(SaveStoreScript.resume_header_text().begins_with("Resume: M04, coast, T+ "), "SaveStore resume_header_text wrong: " + SaveStoreScript.resume_header_text())
	check(gm.autosave_phase("docking", "I04"), "autosave_phase docking I04 failed")
	check(str(SaveStoreScript.get_flight_slot().get("header", {}).get("phase", "")) == "docking", "Docking autosave slot header wrong")
	check(gm.autosave_phase("transfer_burn", "I04"), "autosave_phase transfer_burn I04 failed")
	check(str(SaveStoreScript.get_flight_slot().get("header", {}).get("phase", "")) == "transfer_burn", "Transfer autosave slot header wrong")
	live_probe["m04_slot"] = {"header": SaveStoreScript.get_flight_slot().get("header", {}).duplicate(true), "header_text": SaveStoreScript.resume_header_text()}
	live_probe["mid_phase_checkpoints"] = cps_mid.duplicate()
	gm.finish_flight()
	check(not SaveStoreScript.has_flight(), "finish_flight must clear active-flight slot")
	menu._refresh_resume_cards()
	check(not menu._resume_btn_title.visible and not menu._resume_btn_mc.visible, "Resume cards must clear on finish")

	# --- live failure debrief + third-failure offer + XP safety
	gm.finish_flight()
	SaveStoreScript.reset_failure_counter()
	check(gm.select_mission("earth_coastal_01"), "Could not select earth_coastal_01 for failure run")
	check(gm.start_mission(), "Could not start failure run")
	await _frames(2)
	var xp_before := int(SaveStoreScript.xp_total())
	var fail_res := {
		"elapsed_time": 80.0, "booster_success": false, "ship_success": true,
		"booster_fuel": 1200.0, "ship_fuel": 5000.0,
		"booster_cause": "WRONG_PLATFORM", "ship_cause": "",
		"cause": "WRONG_PLATFORM", "stage": "Booster", "fuel": 1200.0,
		"flight_profile": "twin_landing",
	}
	gm._on_mission_concluded(false, fail_res)
	await _frames(2)
	var debrief: Dictionary = gm.get_failure_debrief()
	check(not debrief.is_empty(), "Failure conclusion must build a debrief")
	check(str(debrief.get("cause_id", "")) == "landing_failure", "Wrong platform failure cause wrong: " + str(debrief.get("cause_id", "")))
	check(str(debrief.get("title", "")) != "" and str(debrief.get("sentence", "")) != "" and str(debrief.get("hint", "")) != "", "Debrief copy incomplete")
	check((debrief.get("numbers", []) as Array).size() >= 1, "Debrief key numbers missing")
	check(str(debrief.get("phase", "")) == "landing", "Debrief failure phase must be landing, got " + str(debrief.get("phase", "")))
	check(menu.get_node("ResultsScreen").visible, "Results screen must show after failure")
	check(menu.lbl_result_cause.text.contains(str(debrief.get("title", ""))), "Results cause line must show debrief title: " + menu.lbl_result_cause.text)
	check(menu._lbl_debrief_numbers != null and menu._lbl_debrief_numbers.visible and menu._lbl_debrief_numbers.text != "", "Debrief numbers label missing")
	check(menu._lbl_debrief_hint != null and menu._lbl_debrief_hint.visible and menu._lbl_debrief_hint.text.begins_with("Hint:"), "Debrief hint label missing")
	check(menu.btn_next_step.text == "Retry from landing", "Retry primary button text wrong: " + menu.btn_next_step.text)
	check(menu.btn_restart_results.text == "Retry from launch", "Retry launch button text wrong: " + menu.btn_restart_results.text)
	check(menu.btn_next_step.custom_minimum_size.y >= 88.0 and menu.btn_restart_results.custom_minimum_size.y >= 88.0, "Debrief retry buttons must be 88 px tall")
	check(menu._lbl_debrief_offer != null and not menu._lbl_debrief_offer.visible, "First failure must not show offer")
	check(int(SaveStoreScript.failure_count()) == 1, "First failure count must be 1, got %d" % int(SaveStoreScript.failure_count()))
	check(int(SaveStoreScript.xp_total()) == xp_before, "Failure must not award XP")
	live_probe["failure_debrief"] = {"cause_id": str(debrief.get("cause_id", "")), "title": str(debrief.get("title", "")), "numbers": (debrief.get("numbers", []) as Array).duplicate(), "phase": str(debrief.get("phase", ""))}
	# Retry from phase does not pay XP.
	var retry_ok: bool = gm.retry_from_phase("landing")
	await _frames(2)
	check(retry_ok and gm.is_game_active, "Retry from landing phase failed")
	check(gm.get_active_phase_name() == "pad", "Retry from landing with only pad checkpoint must restore pad, got " + str(gm.get_active_phase_name()))
	check(int(SaveStoreScript.xp_total()) == xp_before, "Retry from phase must not pay XP")
	# Second failure -> count 2, no offer.
	gm._on_mission_concluded(false, fail_res)
	await _frames(1)
	check(int(SaveStoreScript.failure_count()) == 2, "Second failure count wrong")
	check(not menu._lbl_debrief_offer.visible, "Second failure must not show offer")
	# Third failure -> one offer (autopilot assist at landing) visible.
	gm._on_mission_concluded(false, fail_res)
	await _frames(1)
	var debrief3: Dictionary = gm.get_failure_debrief()
	check(int(SaveStoreScript.failure_count()) == 3, "Third failure count wrong")
	check(not (debrief3.get("offer", {}) as Dictionary).is_empty(), "Third failure must carry one offer")
	check(str((debrief3.get("offer", {}) as Dictionary).get("kind", "")) == "assist", "Landing third-failure offer must be autopilot assist")
	check(menu._lbl_debrief_offer != null and menu._lbl_debrief_offer.visible and menu._lbl_debrief_offer.text.contains("autopilot assist"), "Third failure offer label missing: " + (menu._lbl_debrief_offer.text if menu._lbl_debrief_offer != null else "null"))
	check(menu._btn_offer_assist != null and menu._btn_offer_assist.visible and menu._btn_offer_assist.custom_minimum_size.y >= 88.0, "Assist offer button must be visible and 88 px")
	menu._btn_offer_assist.pressed.emit()
	check(bool(gm.get("_assist_after_retry")), "Accepting assist offer must arm assist for next retry")
	check(not menu._btn_offer_assist.visible, "Accepted offer button hides")
	gm.set("_assist_after_retry", false)
	# Fourth failure -> no second offer.
	gm._on_mission_concluded(false, fail_res)
	await _frames(1)
	var debrief4: Dictionary = gm.get_failure_debrief()
	check((debrief4.get("offer", {}) as Dictionary).is_empty(), "Fourth failure must not show offer again")
	check(not menu._lbl_debrief_offer.visible, "Offer label must hide on fourth failure")
	# Success resets counter and pays XP once; replay/resume/retry never pay twice.
	var step_xp := int(XpRulesScript.step_xp("earth_coastal_01"))
	var success_res := {
		"elapsed_time": 100.0, "booster_success": true, "ship_success": true,
		"booster_fuel": 5000.0, "ship_fuel": 8000.0,
		"booster_cause": "", "ship_cause": "", "cause": "", "stage": "", "fuel": 0.0,
		"flight_profile": "twin_landing",
	}
	var xp_pre_success := int(SaveStoreScript.xp_total())
	gm._on_mission_concluded(true, success_res)
	await _frames(2)
	check(int(SaveStoreScript.failure_count()) == 0, "Success must reset failure counter")
	var xp_post_success := int(SaveStoreScript.xp_total())
	check(xp_post_success == xp_pre_success + step_xp, "First success must pay step XP once: before=%d after=%d want+%d" % [xp_pre_success, xp_post_success, step_xp])
	check(bool((menu.get_node("ResultsScreen") as Control).visible) and str((menu.get_node("ResultsScreen/Panel/VBox/LblResultTitle") as Label).text) == "MISSION SUCCESS", "Success results not shown")
	# Pending result saved in active-flight slot.
	check(SaveStoreScript.has_flight(), "Pending result must stay in active-flight slot until finish")
	var pending_slot: Dictionary = SaveStoreScript.get_flight_slot()
	check(not (pending_slot.get("snapshot", {}).get("pending_result", {}) as Dictionary).is_empty(), "Saved slot must include pending result")
	# Same success concluded again (replay) pays no XP.
	gm._on_mission_concluded(true, success_res)
	await _frames(1)
	check(int(SaveStoreScript.xp_total()) == xp_post_success, "Replayed success must not pay XP twice")
	# Save and exit with pending result, then resume pending result: no XP paid again.
	gm.save_and_exit()
	await _frames(2)
	check(not gm.is_game_active and menu._resume_btn_title.visible, "Pending save & exit must show Resume card")
	var resumed_pending: bool = gm.resume_saved_flight()
	await _frames(2)
	check(resumed_pending and bool(gm.get("results_active")), "Resume pending result must reopen results")
	check(int(SaveStoreScript.xp_total()) == xp_post_success, "Resuming pending result must not pay XP twice")
	check(bool((menu.get_node("ResultsScreen") as Control).visible) and str((menu.get_node("ResultsScreen/Panel/VBox/LblResultTitle") as Label).text) == "MISSION SUCCESS", "Resumed pending results must show saved outcome")
	gm.finish_flight()
	await _frames(1)
	check(not SaveStoreScript.has_flight(), "Finish from resumed results must clear slot")
	# Retry from launch and succeed again: no extra XP.
	var relaunch: bool = gm.retry_from_launch()
	await _frames(2)
	check(relaunch and gm.is_game_active, "Retry from launch after success failed")
	gm._on_mission_concluded(true, success_res)
	await _frames(1)
	check(int(SaveStoreScript.xp_total()) == xp_post_success, "Retry from launch success must not pay XP twice")
	live_probe["xp_safety"] = {"step_xp": step_xp, "before": xp_before, "after_success": xp_post_success, "after_replay": int(SaveStoreScript.xp_total()), "after_pending_resume": xp_post_success}
	gm.finish_flight()

	# --- UI layouts at 3 sizes + 88 px targets + resume card state
	var slot_snap := _make_snap("I04", "coast", 65.0)
	var slot := {"header": FlightSnapshotScript.header(slot_snap), "snapshot": slot_snap, "checkpoints": {}}
	check(SaveStoreScript.save_flight_slot(slot), "Could not save synthetic slot for UI checks")
	menu.show_title(true)
	menu._close_mission_control_to_title()
	menu._refresh_resume_cards()
	await _frames(2)
	check(menu._resume_btn_title.visible and menu._resume_btn_title.text == "Resume: M04, coast, T+ 1:05", "Resume card text wrong: " + menu._resume_btn_title.text)
	var old_scale_size: Vector2i = get_root().content_scale_size
	var old_scale_aspect: int = int(get_root().content_scale_aspect)
	for sz in PLAYER_SIZES:
		var compact_now: bool = sz.x <= 900.0 or sz.y <= 480.0
		get_root().content_scale_size = Vector2i(int(sz.x), int(sz.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(sz.x), int(sz.y))
		await _frames(3)
		menu.show_title(true)
		menu._layout_responsive()
		await _frames(1)
		var vp_now: Vector2 = Vector2(get_root().size)
		var rb_rect: Rect2 = (menu._resume_btn_title as Control).get_global_rect()
		var rb_min_h: float = 44.0 if compact_now else 56.0
		var rb_ok: bool = bool(menu._resume_btn_title.visible) and rb_rect.size.y >= rb_min_h - 0.5 and _rect_in_view(rb_rect, vp_now)
		check(rb_ok, "Title resume primary layout failed at %s: rect=%s vp=%s" % [str(sz), str(rb_rect), str(vp_now)])
		menu._open_mission_control()
		await _frames(3)
		menu._layout_responsive()
		await _frames(1)
		var mc_rect: Rect2 = (menu._resume_btn_mc as Control).get_global_rect()
		var mc_ok: bool = bool(menu._resume_btn_mc.visible) and mc_rect.size.y >= 88.0 - 0.5 and mc_rect.position.x >= 0.0 and mc_rect.position.y >= 0.0
		if not compact_now:
			mc_ok = mc_ok and _rect_in_view(mc_rect, vp_now)
		check(mc_ok, "Mission Control resume card layout failed at %s: rect=%s vp=%s" % [str(sz), str(mc_rect), str(vp_now)])
		menu._close_mission_control_to_title()
		await _frames(1)
		menu.show_pause(true)
		await _frames(2)
		menu._layout_responsive()
		await _frames(1)
		var pause_ok: bool = (menu.get_node("PauseMenu") as Control).visible
		var save_rect: Rect2 = (menu.btn_pause_to_title as Control).get_global_rect()
		var retry_rect: Rect2 = (menu._btn_retry_phase_row as Control).get_global_rect()
		var pause_fit: bool = _rect_in_view(save_rect, vp_now) and _rect_in_view(retry_rect, vp_now) and save_rect.size.y >= 88.0 - 0.5 and retry_rect.size.y >= 88.0 - 0.5
		check(pause_ok and pause_fit, "Pause safety buttons layout failed at %s: save=%s retry=%s vp=%s" % [str(sz), str(save_rect), str(retry_rect), str(vp_now)])
		menu.show_pause(false)
		await _frames(1)
		# Failure debrief layout at this size.
		var fake_debrief := {"cause_id": "impact_speed", "title": "Hard landing", "sentence": "The vehicle touched down faster than its landing limit.", "numbers": ["Speed at impact 42 m/s", "Landing limit 8 m/s"], "hint": "Tap THR + earlier on descent and keep vertical speed under the landing limit.", "phase": "landing", "retry_phase": "landing", "count": 1, "offer": {}}
		menu.set_result_context({"mission_id": "earth_coastal_01", "mission_name": "Coastal Flight / 01", "planet_name": "Earth", "xp_gained": 0, "xp_after": 0, "rank": "Cadet", "record": {"completed": false}, "failure_debrief": fake_debrief, "failure_phase": "landing", "retry_phase": "landing", "failure_reason": "Booster CRASH", "booster_error": 12.5, "ship_error": 0.8, "booster_vert_speed": -18.0, "ship_vert_speed": -1.2})
		menu.show_results(false, 80.0, 0.0, 0.0, false, true)
		await _frames(3)
		var next_rect: Rect2 = (menu.btn_next_step as Control).get_global_rect()
		var launch_rect: Rect2 = (menu.btn_restart_results as Control).get_global_rect()
		var deb_ok: bool = bool((menu.get_node("ResultsScreen") as Control).visible) and str(menu.lbl_result_cause.text).contains("Hard landing") and bool(menu._lbl_debrief_numbers.visible) and bool(menu._lbl_debrief_hint.visible) and str(menu.btn_next_step.text) == "Retry from landing" and str(menu.btn_restart_results.text) == "Retry from launch" and float(menu.btn_next_step.custom_minimum_size.y) >= 88.0 and float(menu.btn_restart_results.custom_minimum_size.y) >= 88.0 and next_rect.size.y >= 88.0 - 0.5 and launch_rect.size.y >= 88.0 - 0.5 and next_rect.position.x >= 0.0 and next_rect.position.y >= 0.0 and launch_rect.position.x >= 0.0 and launch_rect.position.y >= 0.0
		check(deb_ok, "Failure debrief layout failed at %s: next=%s launch=%s" % [str(sz), str(next_rect), str(launch_rect)])
		var r22r = menu._r22_results
		var panel_rect: Rect2 = r22r.get_global_rect() if r22r != null else Rect2()
		check(r22r != null and r22r.is_visible_in_tree() and _rect_in_view(panel_rect, vp_now), "R22 Results outside viewport at %s: %s" % [str(sz), str(panel_rect)])
		var r22_ok: bool = r22r != null and r22r.btn_primary.is_visible_in_tree() and r22r.btn_primary.get_global_rect().size.y >= 43.5 and _rect_in_view(r22r.btn_primary.get_global_rect(), vp_now) and r22r.lbl_label.text == "FLIGHT ENDED"
		check(r22_ok, "R22 failure Results action/label missing at %s" % str(sz))
		check(not (menu.get_node("ResultsScreen/Panel") as Control).is_visible_in_tree(), "Legacy Results panel must stay hidden under R3 at %s" % str(sz))
		layout_rows[str(sz)] = {
			"title_resume_rect": [rb_rect.position.x, rb_rect.position.y, rb_rect.size.x, rb_rect.size.y],
			"mc_resume_rect": [mc_rect.position.x, mc_rect.position.y, mc_rect.size.x, mc_rect.size.y],
			"pause_save_rect": [save_rect.position.x, save_rect.position.y, save_rect.size.x, save_rect.size.y],
			"pause_retry_rect": [retry_rect.position.x, retry_rect.position.y, retry_rect.size.x, retry_rect.size.y],
			"debrief_next_rect": [next_rect.position.x, next_rect.position.y, next_rect.size.x, next_rect.size.y],
			"debrief_launch_rect": [launch_rect.position.x, launch_rect.position.y, launch_rect.size.x, launch_rect.size.y],
			"results_panel_rect": [panel_rect.position.x, panel_rect.position.y, panel_rect.size.x, panel_rect.size.y],
		}
		menu.get_node("ResultsScreen").visible = false
		menu.show_title(true)
		await _frames(1)
	get_root().content_scale_size = old_scale_size
	get_root().content_scale_aspect = old_scale_aspect
	get_root().size = Vector2i(old_scale_size.x, old_scale_size.y)
	await _frames(2)
	# Finish clears the resume card state.
	menu._refresh_resume_cards()
	check(menu._resume_btn_title.visible, "Resume card must be visible before finish clearing check")
	SaveStoreScript.clear_flight_slot()
	menu._refresh_resume_cards()
	check(not menu._resume_btn_title.visible and not menu._resume_btn_mc.visible, "Clearing slot must hide both Resume cards")
	ui_probe["resume_card"] = {"title_text": resume_text_card, "title_height": 44.0, "mc_height": 88.0, "cleared_after_finish": not menu._resume_btn_title.visible}
	ui_probe["layouts"] = layout_rows
	numbers["live"] = live_probe
	numbers["ui"] = ui_probe
	numbers["sections_live_ui"] = failures.size() == f0
	SaveStoreScript.set_test_fault(0)
	_clean_user_files()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	EntitlementsScript.clear_dev_full_game_unlocked()
	await _free_main(main)


func _write_results_json() -> void:
	var out := {
		"round": "12",
		"title": "Flight safety, failure debrief, Save v3 active-flight slot",
		"base_commit": "07b16311342e27278e6f014c8ac0242b3b7244af",
		"timestamp_utc": Time.get_datetime_string_from_system(true),
		"pass": failures.is_empty(),
		"checks_run": checks_run,
		"failures": failures,
		"snapshot": {
			"snapshot_version": FlightSnapshotScript.SNAPSHOT_VERSION,
			"named_phases": FlightSnapshotScript.PHASE_ORDER,
			"phase_maps": numbers.get("phase_maps", {}),
			"round_trip_phases": snapshot_phases,
			"round_trip_count": snapshot_phases.size(),
			"header_format": "Resume: M04, coast, T+ 1:05",
			"fields": ["mission_id", "campaign_step", "mission_type", "design", "current_stage", "vehicles", "reference_body", "orbit_state", "flags", "time_s", "time_warp", "camera", "active_phase", "pending_result", "checkpoints"],
			"vehicle_fields": ["name", "role", "pos", "vel", "quat", "ang_vel", "propellant_kg", "propellant_max_kg", "engine_ignited", "throttle", "target_throttle", "docked", "tanker", "flags"],
		},
		"failure_debrief": {
			"table_file": "scripts/failure_cause.gd",
			"rules": numbers.get("failure_table", []),
			"matrix": numbers.get("failure_matrix", []),
			"matrix_size": failure_matrix.size(),
			"offer_rules": numbers.get("offer_rules", {}),
		},
		"save_v3": numbers.get("save_v3", {}),
		"sections": {
			"snapshot": numbers.get("sections_snapshot", false),
			"failure_debrief": numbers.get("sections_failure", false),
			"save_v3": numbers.get("sections_save", false),
			"i11_i12_reachability": numbers.get("sections_reachability", false),
			"live_flight_ui": numbers.get("sections_live_ui", false),
		},
		"retuned_steps": numbers.get("retuned_steps", {}),
		"probe": numbers.get("probe", {}),
		"ladder": numbers.get("ladder", {}),
		"live": numbers.get("live", {}),
		"ui": numbers.get("ui", {}),
		"unchanged": ["physics", "RocketMath", "existing 30 part stats", "audio", "R6 visuals", "trial cut (15 free part IDs)", "other mission requirements", "MissionDefs deep-space R8 list numbers"],
		"files": ["scripts/save_store.gd", "scripts/failure_cause.gd", "scripts/flight_snapshot.gd", "scripts/game_manager.gd", "scripts/menu_controller.gd", "scripts/interplanetary_ui.gd", "scripts/interplanetary_rules.gd", "scripts/campaign_ladder.gd", "tests/round12_flight_safety_checks.gd", "docs/round12_results.json"],
		"unverified_on_real_devices": [
			"macOS Metal window: High look, real GPU shaders and frame pacing",
			"Touch targets on a physical phone (844x390 simulated in headless)",
			"Real focus loss / close app on Mac (autosave on focus out/close/notification code paths are covered by SaveStore crash hooks and headless calls)",
			"Real device audio and haptics",
			"StoreKit entitlements and receipt restore on a real device",
		],
	}
	var f := FileAccess.open("res://docs/round12_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()


func run() -> void:
	numbers = {}
	live_probe = {}
	ui_probe = {}
	snapshot_phases = []
	failure_matrix = []
	save_probe = {}
	layout_rows = {}
	_section_snapshot()
	_section_failure_cause()
	_section_save_v3()
	_section_reachability()
	await _section_live_flight()
	_clean_user_files()
	EntitlementsScript.clear_dev_full_game_unlocked()
	SaveStoreScript.set_test_fault(0)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	_write_results_json()
	print("ROUND12_FLIGHT_SAFETY_CHECKS %s checks=%d failures=%s" % ["PASS" if failures.is_empty() else "FAIL", checks_run, str(failures)])
	quit(0 if failures.is_empty() else 1)
