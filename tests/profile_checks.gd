extends SceneTree

static func _b(v) -> bool:
	return true if v else false

## Headless checks for scripts/profile.gd. Cleans the profile before and after.

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error("PROFILE_CHECK: " + message)

func approx(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps

func run() -> void:
	Profile.reset_profile()

	# --- defaults
	var data := Profile.get_data()
	check(int(data.get("xp", -1)) == 0, "default xp is 0")
	check(data.get("missions", {}) is Dictionary and data.get("missions", {}).is_empty(), "default missions empty")
	check(str(data.get("selected_mission_id", "")) == "earth_coastal_01", "default selected mission")
	check(str(data.get("selected_rocket_name", "")) == "Coastal Standard", "default rocket name")
	check(Profile.get_rank() == "Cadet", "default rank Cadet")
	check(not FileAccess.file_exists(Profile.SAVE_PATH), "reset removes save file")

	# --- failed attempt
	var rec := Profile.record_mission("mars_landing", "mars", false, false, true, 100.0, 2.0, 1.0, 200)
	check(int(rec.get("attempts", 0)) == 1, "failure increments attempts")
	check(not _b(rec.get("completed", true)), "failure does not complete mission")
	check(not Profile.is_completed("mars_landing"), "is_completed false after failure")
	check(Profile.get_total_xp() == 0, "failure grants no XP")
	check(Profile.get_completed_count() == 0, "completed count 0 after failure")
	check(str(rec.get("planet_id", "")) == "mars", "planet id recorded")

	# --- first success
	rec = Profile.record_mission("mars_landing", "mars", true, true, true, 236.1, 0.25, 0.42, 200)
	check(_b(rec.get("completed", false)), "success completes mission")
	check(int(rec.get("attempts", 0)) == 2, "attempts counted across records")
	check(approx(float(rec.get("best_booster_error", -1.0)), 0.25), "best booster error set")
	check(approx(float(rec.get("best_ship_error", -1.0)), 0.42), "best ship error set")
	check(approx(float(rec.get("best_elapsed", -1.0)), 236.1), "best elapsed set")
	check(Profile.is_completed("mars_landing"), "is_completed true after success")
	check(Profile.get_completed_count() == 1, "completed count 1 after success")
	check(Profile.get_total_xp() == 200, "first success grants XP")
	check(Profile.get_rank() == "Cadet", "200 XP is still Cadet")

	# --- repeat success: better booster error, worse ship error and elapsed
	rec = Profile.record_mission("mars_landing", "mars", true, true, true, 300.0, 0.10, 0.90, 200)
	check(int(rec.get("attempts", 0)) == 3, "repeat success increments attempts")
	check(approx(float(rec.get("best_booster_error", -1.0)), 0.10), "better booster error replaces old")
	check(approx(float(rec.get("best_ship_error", -1.0)), 0.42), "worse ship error keeps better value")
	check(approx(float(rec.get("best_elapsed", -1.0)), 236.1), "longer elapsed keeps better value")
	check(Profile.get_total_xp() == 200, "repeat success adds no XP")

	# --- second mission adds XP and count
	rec = Profile.record_mission("moon_touchdown", "moon", true, true, true, 180.0, 0.30, 0.35, 300)
	check(_b(rec.get("completed", false)), "second mission completes")
	check(Profile.get_total_xp() == 500, "XP adds across missions")
	check(Profile.get_completed_count() == 2, "completed count 2")
	check(Profile.is_completed("moon_touchdown"), "second mission stamp stored")
	check(not Profile.is_completed("unknown_mission"), "unknown mission not completed")
	check(int(Profile.get_mission_record("unknown_mission").get("attempts", -1)) == 0, "unknown mission default record")

	# --- persistence across reload (get_data reads the file)
	check(FileAccess.file_exists(Profile.SAVE_PATH), "save file exists after records")
	var reloaded := Profile.get_data()
	check(int(reloaded.get("xp", -1)) == 500, "xp persisted on disk")
	check(str(reloaded.get("missions", {}).get("mars_landing", {}).get("planet_id", "")) == "mars", "mission record persisted")
	check(approx(float(reloaded.get("missions", {}).get("mars_landing", {}).get("best_elapsed", -1.0)), 236.1), "best values persisted")
	check(not FileAccess.file_exists(Profile.TMP_PATH), "temp file cleaned up")

	# --- manual save_data roundtrip and sanitizing
	check(Profile.save_data({"xp": 777, "missions": {"earth_coastal_01": {"planet_id": "earth", "completed": true, "attempts": 4, "best_booster_error": 0.5, "best_ship_error": 0.6, "best_elapsed": 230.0}}, "selected_mission_id": "venus_descent", "selected_rocket_name": "Lunar Scout"}), "save_data works")
	var saved := Profile.get_data()
	check(Profile.get_total_xp() == 777, "save_data xp roundtrip")
	check(Profile.get_completed_count() == 1, "save_data replaced missions")
	check(Profile.get_selected_mission_id() == "venus_descent", "selected mission roundtrip")
	check(Profile.get_selected_rocket_name() == "Lunar Scout", "selected rocket roundtrip")
	check(Profile.get_rank() == "Pilot", "777 XP is Pilot")
	check(Profile.save_data({"xp": -50, "missions": "garbage", "selected_mission_id": "", "selected_rocket_name": "  "}), "save_data sanitizes bad input")
	var cleaned := Profile.get_data()
	check(int(cleaned.get("xp", -1)) == 0, "negative xp sanitized to 0")
	check(cleaned.get("missions", null) is Dictionary and cleaned.get("missions", {}).is_empty(), "bad missions sanitized to empty")
	check(str(cleaned.get("selected_mission_id", "")) == "earth_coastal_01", "empty mission selection falls back to default")
	check(str(cleaned.get("selected_rocket_name", "")) == "Coastal Standard", "empty rocket name falls back to default")

	# --- selected mission / rocket setters
	Profile.set_selected_mission_id("saturn_rings")
	Profile.set_selected_rocket_name("Titan Ultra")
	check(Profile.get_selected_mission_id() == "saturn_rings", "set_selected_mission_id persists")
	check(Profile.get_selected_rocket_name() == "Titan Ultra", "set_selected_rocket_name persists")
	Profile.set_selected_mission_id("")
	Profile.set_selected_rocket_name("")
	check(Profile.get_selected_mission_id() == "earth_coastal_01", "set empty mission id falls back to default")
	check(Profile.get_selected_rocket_name() == "Coastal Standard", "set empty rocket name falls back to default")

	# --- rank thresholds
	var ranks := [
		[0, "Cadet"], [499, "Cadet"], [500, "Pilot"], [1499, "Pilot"],
		[1500, "Commander"], [2999, "Commander"], [3000, "Captain"],
		[5999, "Captain"], [6000, "Admiral"], [99999, "Admiral"],
	]
	for pair in ranks:
		var d := Profile.default_data()
		d["xp"] = pair[0]
		Profile.save_data(d)
		check(Profile.get_rank() == pair[1], "rank at %d XP is %s (got %s)" % [pair[0], pair[1], Profile.get_rank()])

	# --- corrupt file fallback
	var f := FileAccess.open(Profile.SAVE_PATH, FileAccess.WRITE)
	check(f != null, "can write corrupt profile for test")
	if f:
		f.store_string("[profile\nxp=not-a-real-cfg\ngarbage{{{\nnot_a_section")
		f.close()
	var fallback := Profile.get_data()
	check(int(fallback.get("xp", -1)) == 0, "corrupt file falls back to defaults")
	check(fallback.get("missions", null) is Dictionary and fallback.get("missions", {}).is_empty(), "corrupt file has no missions")
	check(Profile.get_rank() == "Cadet", "corrupt file rank Cadet")

	# --- reset clears disk
	Profile.record_mission("venus_descent", "venus", true, true, true, 210.0, 0.4, 0.3, 250)
	check(Profile.get_total_xp() == 250, "profile has data before reset")
	Profile.reset_profile()
	check(not FileAccess.file_exists(Profile.SAVE_PATH), "reset removes save file")
	check(Profile.get_total_xp() == 0, "reset clears xp")
	check(Profile.get_completed_count() == 0, "reset clears missions")
	check(Profile.get_selected_mission_id() == "earth_coastal_01", "reset restores default mission")
	check(Profile.get_selected_rocket_name() == "Coastal Standard", "reset restores default rocket")

	Profile.reset_profile()
	print("PROFILE_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
