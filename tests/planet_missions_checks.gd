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
		return all_ids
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
	while sm.current_state != StagingManagerScript.MissionState.MISSION_COMPLETE and frames < MAX_FRAMES:
		await physics_frame
		frames += 1
		if not staged and is_instance_valid(gm.current_booster) and is_instance_valid(gm.current_ship):
			staged = true
			booster_node = gm.current_booster
			ship_node = gm.current_ship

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
	# Titan Ultra must keep a comfortable ship fuel reserve on Jupiter (20% of the 300 t tank).
	if mission_id == "jupiter_clouds" and row["ship_result"] == "SAFE_TOUCHDOWN" and float(row["ship_fuel"]) < 60000.0:
		failures.append("jupiter_clouds: Titan Ultra ship fuel margin too thin: %.0f kg (< 60000 kg)" % float(row["ship_fuel"]))

	rows.append(row)
	print("MISSION %s planet=%s rocket=%s ok=%s state=%s booster=%s err=%s fuel=%s ship=%s err=%s fuel=%s t=%s frames=%d" % [
		mission_id, planet_id, rocket_name, str(success), row["state"],
		row["booster_result"], _fmt(row["booster_error"]), _fmt(row["booster_fuel"], 0),
		row["ship_result"], _fmt(row["ship_error"]), _fmt(row["ship_fuel"], 0),
		_fmt(row["elapsed"], 1), frames])

	main.queue_free()
	await physics_frame
	await physics_frame
	await process_frame

func run() -> void:
	_backup_user_files()
	var ids := _selected_ids()
	for mission_id in ids:
		await run_mission(mission_id)
	_restore_user_files()

	print("")
	print("PLANET MISSIONS SUMMARY")
	print("%-20s %-9s %-22s %-6s %-16s %-16s %8s %10s" % ["mission", "planet", "rocket", "ok", "booster", "ship", "frames", "elapsed_s"])
	for row in rows:
		print("%-20s %-9s %-22s %-6s %-16s %-16s %8d %10s" % [
			row["mission_id"], row["planet"], row["rocket"], str(row["full_success"]),
			row["booster_result"], row["ship_result"], row["frames"], _fmt(row["elapsed"], 1)])
	print("PLANET_MISSIONS ", "PASS" if failures.is_empty() else "FAIL",
		" passed=", rows.size() - failures.size() if failures.size() <= rows.size() else 0,
		"/", rows.size(), " failures=", failures)
	quit(0 if failures.is_empty() else 1)
