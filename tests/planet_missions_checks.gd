extends SceneTree
## Full automatic mission check for every world in MissionCatalog.
## Runs each mission headless from countdown to mission conclusion with a
## recommended rocket preset and reports the per-mission result table.
## Optional command-line filter: `-- <mission_id> [<mission_id> ...]`.
## Backs up and restores user://pilot_profile.cfg and user://rockets.cfg.

const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")

# 60 Hz physics; 1200 s of simulated time covers countdown + ascent + longest timeout.
const MAX_FRAMES := 72000

const BACKUP_PATHS := ["user://pilot_profile.cfg", "user://rockets.cfg", "user://pilot_profile.cfg.tmp"]

var failures: Array[String] = []
var rows: Array = []
var _backup := {}

func _initialize() -> void:
	call_deferred("run")

func _read_bytes(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var data := file.get_buffer(file.get_length())
	file.close()
	return data

func _backup_user_files() -> void:
	_backup.clear()
	for path in BACKUP_PATHS:
		_backup[path] = _read_bytes(path)

func _restore_user_files() -> void:
	for path in BACKUP_PATHS:
		var data = _backup.get(path)
		if data == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		else:
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file != null:
				file.store_buffer(data)
				file.close()

func _find_preset(design_name: String) -> RocketDesign:
	for preset in RocketDesignScript.presets():
		if preset.design_name == design_name:
			return preset
	# Fall back to saved designs, then the default rocket.
	for saved in RocketDesignScript.load_saved_designs():
		if saved.design_name == design_name:
			return saved
	return RocketDesignScript.default_design()

func _recommended_name(mission_id: String) -> String:
	var value: String = MissionCatalogScript.get_recommended_rocket_name(mission_id)
	if value != "":
		return value
	return "Coastal Standard"

func _selected_ids() -> Array:
	var all_ids: Array = MissionCatalogScript.get_ids()
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		# Round 5: earth_orbit_01 is the default orbital mission (covered by
		# tests/orbit_checks.gd and tests/orbit_return_checks.gd); this suite is
		# the 12 twin-landing missions.
		var landing_ids: Array = []
		for id in all_ids:
			var m: Dictionary = MissionCatalogScript.get_mission(str(id))
			if MissionCatalogScript.is_landing_mission(m):
				landing_ids.append(id)
		return landing_ids
	var chosen: Array = []
	for arg in args:
		var id := str(arg)
		if all_ids.has(id):
			chosen.append(id)
		else:
			failures.append("Unknown mission argument: " + id)
	return chosen

func _fmt(value: float, digits: int = 2) -> String:
	return str(snappedf(value, pow(10.0, -digits)))

func run_mission(mission_id: String) -> void:
	var mission: Dictionary = MissionCatalogScript.get_mission(mission_id)
	var planet_id := str(mission.get("planet_id", "earth"))
	var rocket_name := _recommended_name(mission_id)
	var design: RocketDesign = _find_preset(rocket_name)
	rocket_name = design.design_name

	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm = main.get_node("GameManager")
	var sm = main.get_node("StagingManager")
	for i in 6:
		await physics_frame

	if not gm.select_mission(mission_id):
		failures.append("%s: select_mission returned false" % mission_id)
	gm.set_rocket_design(design)
	gm.start_mission()

	var frames := 0
	var staged := false
	var booster_node = null
	var ship_node = null
	var max_tilt_below_1km := 0.0
	var max_tilt_turn := 0.0
	var booster_peak_alt := 0.0
	var flip_seen := false
	var flip_engine_on_max := 0.0
	var first_ignition_phase := ""
	var first_ignition_altitude := 0.0
	while sm.current_state != StagingManagerScript.MissionState.MISSION_COMPLETE and frames < MAX_FRAMES:
		await physics_frame
		frames += 1
		if not staged and sm.current_state == StagingManagerScript.MissionState.ASCENT and is_instance_valid(sm.rocket_stack):
			var stack = sm.rocket_stack
			var tilt := rad_to_deg(stack.global_basis.y.angle_to(Vector3.UP))
			if stack.altitude_asl < 950.0:
				max_tilt_below_1km = maxf(max_tilt_below_1km, tilt)
			elif stack.altitude_asl > 1500.0 and stack.altitude_asl < 20000.0:
				max_tilt_turn = maxf(max_tilt_turn, tilt)
		if not staged and is_instance_valid(gm.current_booster) and is_instance_valid(gm.current_ship):
			staged = true
			booster_node = gm.current_booster
			ship_node = gm.current_ship
		if staged and is_instance_valid(booster_node):
			var b = booster_node
			booster_peak_alt = maxf(booster_peak_alt, b.altitude_asl)
			var gb = sm.guidance_booster
			if is_instance_valid(gb):
				var pname: String = gb.get_phase_name()
				if pname == "COLD GAS FLIP":
					flip_seen = true
					flip_engine_on_max = maxf(flip_engine_on_max, b.current_throttle)
				if first_ignition_phase == "" and b.current_throttle > 0.05:
					first_ignition_phase = pname
					first_ignition_altitude = b.altitude_asl

	var row := {
		"mission_id": mission_id,
		"planet": planet_id,
		"rocket": rocket_name,
		"state": StagingManagerScript.MissionState.keys()[sm.current_state],
		"frames": frames,
		"elapsed": sm.mission_elapsed_time,
		"full_success": false,
		"booster_result": "NOT_STAGED",
		"ship_result": "NOT_STAGED",
		"booster_error": -1.0,
		"ship_error": -1.0,
		"booster_fuel": 0.0,
		"ship_fuel": 0.0,
		"staging_altitude": float(sm.last_staging_altitude),
		"staging_speed": float(sm.last_staging_speed),
		"staging_time": float(sm.last_staging_time),
		"planned_separation_altitude": float(mission.get("separation_altitude", 0.0)),
		"planned_separation_speed": float(mission.get("separation_speed", 0.0)),
		"tilt_below_1km": max_tilt_below_1km,
		"turn_tilt": max_tilt_turn,
		"booster_peak_alt": booster_peak_alt,
		"flip_seen": flip_seen,
		"flip_engine_on_max": flip_engine_on_max,
		"first_ignition_phase": first_ignition_phase,
		"first_ignition_altitude": first_ignition_altitude,
	}

	var b = booster_node if is_instance_valid(booster_node) else gm.current_booster
	var s = ship_node if is_instance_valid(ship_node) else gm.current_ship
	if is_instance_valid(b):
		row["booster_result"] = str(b.recovery_result) if b.recovery_result != "" else "IN_FLIGHT"
		var bd: Dictionary = b.recovery_details
		row["booster_error"] = float(bd.get("dist_from_center", -1.0))
		row["booster_vert"] = float(bd.get("vert_speed", 0.0))
		row["booster_fuel"] = float(b.propellant_mass)
	if is_instance_valid(s):
		row["ship_result"] = str(s.recovery_result) if s.recovery_result != "" else "IN_FLIGHT"
		var sd: Dictionary = s.recovery_details
		row["ship_error"] = float(sd.get("dist_from_center", -1.0))
		row["ship_vert"] = float(sd.get("vert_speed", 0.0))
		row["ship_fuel"] = float(s.propellant_mass)

	var complete: bool = sm.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE
	var success: bool = complete and row["booster_result"] == "SAFE_TOUCHDOWN" and row["ship_result"] == "SAFE_TOUCHDOWN"
	row["full_success"] = success
	if not success:
		failures.append("%s (%s, %s): state=%s booster=%s ship=%s frames=%d" % [
			mission_id, planet_id, rocket_name, row["state"], row["booster_result"], row["ship_result"], frames])
	# Real staging and ascent checks.
	if float(row["planned_separation_altitude"]) <= 0.0:
		failures.append("%s: mission has no separation_altitude" % mission_id)
	if staged:
		if float(row["staging_altitude"]) < float(row["planned_separation_altitude"]) - 5.0:
			failures.append("%s: staged at %.0f m, below planned separation altitude %.0f m" % [mission_id, float(row["staging_altitude"]), float(row["planned_separation_altitude"])])
		if float(row["staging_speed"]) < float(row["planned_separation_speed"]) - 2.0:
			failures.append("%s: staged at %.0f m/s, below planned separation speed %.0f m/s" % [mission_id, float(row["staging_speed"]), float(row["planned_separation_speed"])])
	else:
		failures.append("%s: never staged" % mission_id)
	if mission_id in ["earth_coastal_01", "earth_heavy_haul"]:
		if float(row["staging_altitude"]) < 30000.0 or float(row["staging_altitude"]) > 40000.0:
			failures.append("%s: Earth hop staging altitude %.0f m not in 30-40 km" % [mission_id, float(row["staging_altitude"])])
		if float(row["staging_speed"]) < 900.0 or float(row["staging_speed"]) > 1200.0:
			failures.append("%s: Earth hop staging speed %.0f m/s not in 900-1200 m/s" % [mission_id, float(row["staging_speed"])])
	if mission_id == "earth_express":
		if float(row["staging_altitude"]) < 65000.0 or float(row["staging_altitude"]) > 70000.0:
			failures.append("earth_express: orbital staging altitude %.0f m not in 65-70 km" % float(row["staging_altitude"]))
		if float(row["staging_speed"]) < 1600.0 or float(row["staging_speed"]) > 2000.0:
			failures.append("earth_express: orbital staging speed %.0f m/s not in 1.6-2.0 km/s" % float(row["staging_speed"]))
	if max_tilt_below_1km >= 1.0:
		failures.append("%s: stack tilted %.2f deg below 1 km (gravity turn started too early)" % [mission_id, max_tilt_below_1km])
	if max_tilt_turn <= 1.0:
		failures.append("%s: stack never tilted after the pitch kick (max %.2f deg)" % [mission_id, max_tilt_turn])
	# Booster: gentle cold-gas flip near apogee, then boostback burn (never a hard engine turn at 6 km).
	if not flip_seen:
		failures.append("%s: booster never entered COLD GAS FLIP" % mission_id)
	else:
		var gb = sm.guidance_booster
		if is_instance_valid(gb):
			row["flip_seconds"] = float(gb.cold_gas_flip_seconds)
			row["flip_max_rate_deg"] = float(gb.cold_gas_flip_max_rate_deg)
			row["flip_rcs_max"] = float(gb.cold_gas_flip_rcs_max)
			row["flip_altitude"] = float(gb.cold_gas_flip_altitude)
			row["flip_vertical_speed"] = float(gb.cold_gas_flip_vertical_speed)
			row["boostback_burn_seconds"] = float(gb.boostback_burn_seconds)
			if flip_engine_on_max >= 0.05:
				failures.append("%s: booster throttle %.2f during cold-gas flip (engine must be off)" % [mission_id, flip_engine_on_max])
			if float(gb.cold_gas_flip_rcs_max) <= 0.15:
				failures.append("%s: cold-gas flip RCS activity %.2f too low (expected > 0.15)" % [mission_id, float(gb.cold_gas_flip_rcs_max)])
			if float(gb.cold_gas_flip_vertical_speed) > 40.0:
				failures.append("%s: cold-gas flip not near the top of the arc (vertical speed %.1f m/s at %.0f m)" % [mission_id, float(gb.cold_gas_flip_vertical_speed), float(gb.cold_gas_flip_altitude)])
			if float(gb.cold_gas_flip_seconds) <= 0.5:
				failures.append("%s: cold-gas flip too short (%.2f s)" % [mission_id, float(gb.cold_gas_flip_seconds)])
			if float(gb.cold_gas_flip_max_rate_deg) > 20.0:
				failures.append("%s: cold-gas flip not gentle (%.1f deg/s peak rate)" % [mission_id, float(gb.cold_gas_flip_max_rate_deg)])
			if float(gb.cold_gas_flip_altitude) < booster_peak_alt * 0.9 - 1.0:
				failures.append("%s: cold-gas flip at %.0f m is far below booster apogee %.0f m" % [mission_id, float(gb.cold_gas_flip_altitude), booster_peak_alt])
			if float(gb.boostback_burn_seconds) <= 0.3:
				failures.append("%s: boostback burn missing (%.2f s)" % [mission_id, float(gb.boostback_burn_seconds)])
	if first_ignition_phase != "BOOSTBACK BURN":
		failures.append("%s: first engine burn after staging was '%s' at %.0f m, expected BOOSTBACK BURN" % [mission_id, first_ignition_phase, first_ignition_altitude])
	# Titan Ultra must keep a comfortable ship fuel reserve on Jupiter (20% of the 300 t tank).
	if mission_id == "jupiter_clouds" and row["ship_result"] == "SAFE_TOUCHDOWN" and float(row["ship_fuel"]) < 60000.0:
		failures.append("jupiter_clouds: Titan Ultra ship fuel margin too thin: %.0f kg (< 60000 kg)" % float(row["ship_fuel"]))

	rows.append(row)
	print("MISSION %s planet=%s rocket=%s ok=%s state=%s staging=%s m @ %s m/s t=%s booster=%s err=%s fuel=%s ship=%s err=%s fuel=%s t=%s frames=%d" % [
		mission_id, planet_id, rocket_name, str(success), row["state"],
		_fmt(row["staging_altitude"], 0), _fmt(row["staging_speed"], 0), _fmt(row["staging_time"], 1),
		row["booster_result"], _fmt(row["booster_error"]), _fmt(row["booster_fuel"], 0),
		row["ship_result"], _fmt(row["ship_error"]), _fmt(row["ship_fuel"], 0),
		_fmt(row["elapsed"], 1), frames])

	main.queue_free()
	await physics_frame
	await physics_frame
	await process_frame

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	_backup_user_files()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	var ids := _selected_ids()
	for mission_id in ids:
		await run_mission(mission_id)
	_restore_user_files()

	print("")
	print("PLANET MISSIONS SUMMARY")
	print("%-20s %-9s %-22s %-6s %-12s %-12s %-16s %-16s %8s %10s" % ["mission", "planet", "rocket", "ok", "staging_m", "speed_mps", "booster", "ship", "frames", "elapsed_s"])
	for row in rows:
		print("%-20s %-9s %-22s %-6s %-12s %-12s %-16s %-16s %8d %10s" % [
			row["mission_id"], row["planet"], row["rocket"], str(row["full_success"]),
			_fmt(row["staging_altitude"], 0), _fmt(row["staging_speed"], 0),
			row["booster_result"], row["ship_result"], row["frames"], _fmt(row["elapsed"], 1)])
	print("PLANET_MISSIONS ", "PASS" if failures.is_empty() else "FAIL",
		" passed=", rows.size() - failures.size() if failures.size() <= rows.size() else 0,
		"/", rows.size(), " failures=", failures)
	quit(0 if failures.is_empty() else 1)
