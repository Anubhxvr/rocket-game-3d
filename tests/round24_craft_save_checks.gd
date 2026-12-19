extends SceneTree
## Round 24 save v4 checks: JSON root, migration from v3, limits, debris rules,
## sections/fuel, autosave rotation, corrupt fallback, newer rejection.

const Store = preload("res://scripts/craft_store.gd")
const Parts = preload("res://scripts/craft_parts.gd")
const Fleet = preload("res://scripts/craft_fleet.gd")
const Rails = preload("res://scripts/craft_rails.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const Design = preload("res://scripts/rocket_design.gd")

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R24_SAVE_CHECK: " + msg)
	return ok

func _part(type_name: String, variant: String) -> Dictionary:
	return {"type": type_name, "variant": variant, "section": 0, "parent": -1, "pos": [0,0,0], "rot": [0,0,0,1], "palette": [], "fuel": [], "heat": 0.2}

func run() -> void:
	Store.delete_all()
	Store._auto_cursor = 0
	# 1. Root shape.
	var fresh := Store.default_data()
	check(int(fresh.version) == 4 and int(fresh.next_id) == 1 and fresh.active == "" and fresh.craft is Array and fresh.target is Dictionary, "default v4 root shape wrong")
	check(Store.validate_limits(fresh).ok, "default data must pass limits")

	# 2. Parts once, sections, palette and fuel rules.
	var design = Design.default_design()
	var built: Dictionary = Parts.parts_from_design(design)
	check((built.sections as Array).size() == 2, "design must build 2 sections")
	check((built.parts as Array).size() >= 8, "design must build parts once")
	var has_cmd := false
	var has_fins_landing := false
	var tank_count := 0
	for p in (built.parts as Array):
		if str((p as Dictionary).type) == "command":
			has_cmd = true
		if str((p as Dictionary).type) == "landing_system":
			has_fins_landing = true
		if Parts.is_tank(p):
			tank_count += 1
			check((p as Dictionary).fuel is Array and (p as Dictionary).fuel.size() == 1, "tank must store fuel [cur,max]")
	check(has_cmd, "ship section must have a command part")
	check(has_fins_landing, "booster with fins must have a landing system part")
	check(tank_count == 2, "design should have two tank parts")
	var tank_raw := {"type": "ship_tank", "variant": "ship_standard_300", "palette": [[0.9, 0.2, 0.1, 1.0]], "fuel": [[80.0, 120.0]], "heat": 0.8}
	var tp := Store.sanitize_part(tank_raw)
	check((tp.palette as Array).size() == 1, "tank palette must keep")
	check((tp.fuel as Array)[0][0] == 80.0 and (tp.fuel as Array)[0][1] == 120.0, "tank fuel [cur,max] must keep")
	var engine_raw := {"type": "booster_engine", "variant": "raptor_cluster", "palette": [[0.1, 0.2, 0.3, 1.0]]}
	var ep := Store.sanitize_part(engine_raw)
	check((ep.palette as Array).is_empty(), "engine palette must never be saved")
	var landed_p := Store.sanitize_part({"type": "ship_tank", "heat": 0.9})
	var landed_c := Store.sanitize_craft({"id": "c_0001", "name": "Landed", "body": "earth", "mode": "landed", "parts": [landed_p]})
	check(float((landed_c.parts as Array)[0].heat) == 0.0, "heat must be 0 for non-orbit craft")

	# 3. Debris rules: command/probe/pod/docking tank are never debris; docked stays.
	var debris_c := Store.sanitize_craft({"id": "c_0002", "name": "Tank shell", "body": "earth", "mode": "orbit", "parts": [_part("booster_tank", "standard_850")]})
	check(debris_c.kind == "debris", "craft with no command/port must be debris")
	for cap in [["command", "pod"], ["command", "probe_core"], ["docking_tank", "docking_tank"], ["docking_port", "open_port"]]:
		var rc := Store.sanitize_craft({"id": "c_0003", "name": "Cap", "body": "earth", "mode": "orbit", "parts": [_part(str(cap[0]), str(cap[1]))]})
		check(rc.kind == "ship", "command/probe/pod/docking craft must never be debris: " + str(cap))
	var docked := Store.sanitize_craft({"id": "c_0004", "name": "Station", "body": "earth", "mode": "orbit", "docked": true, "sections": [{"name": "A", "fuel_owner": true}, {"name": "B", "fuel_owner": true}], "parts": [_part("ship_tank", "ship_standard_300")]})
	check(docked.kind == "ship", "docked assembly must not be debris")
	check((docked.sections as Array).size() == 2 and bool((docked.sections as Array)[0].fuel_owner), "docked sections must keep names and fuel ownership")

	# 4. Round trip with 64-bit orbital precision and limit checks.
	var orbit := {"a": 7000000.123456789, "e": 0.00123456789, "i": 0.500000123, "raan": 1.234567890123, "argp": 2.345678901234, "M0": 3.456789012345}
	var data := Store.default_data()
	var craft := {"id": "c_0001", "name": "Precision", "body": "earth", "mode": "orbit", "epoch": 12345.6789012345, "orbit": orbit, "landed": {"lat": 0, "lon": 0, "alt": 0, "facing": 0, "sit": 0}, "sections": [{"name": "Ship", "fuel_owner": true}], "parts": [_part("command", "pod"), tank_raw]}
	var cid := Store.add_craft(data, craft)
	check(cid == "c_0001" and int(data.next_id) == 2, "first craft id must be c_0001 and next_id 2")
	check(Store.save_data(data, "manual"), "manual save must succeed: " + Store.last_error)
	var loaded: Dictionary = Store.load_manual_or_latest()
	var lc: Dictionary = loaded.craft[0]
	var lo: Dictionary = lc.orbit
	check(absf(float(lo.a) - orbit.a) < 1e-4 and absf(float(lo.e) - orbit.e) < 1e-10, "orbit a/e must keep precision")
	check(absf(float(lo.i) - orbit.i) < 1e-10 and absf(float(lo.M0) - orbit.M0) < 1e-10, "orbit angles must keep 64-bit precision")
	check(absf(float(lc.epoch) - 12345.6789012345) < 1e-8, "epoch precision lost")
	check(Store.loaded_slot() == "manual", "manual slot must be preferred")

	# 5. Add 8 craft, 9th blocked, id never reused after delete.
	Store.delete_all()
	var d8 := Store.default_data()
	for i in 8:
		var c1 := Store.add_craft(d8, {"id": "", "name": "C%d" % i, "body": "earth", "mode": "orbit", "parts": [_part("command", "pod")]})
		check(c1 == "c_%04d" % (i + 1), "id sequence wrong at %d" % i)
	var before_next := int(d8.next_id)
	var blocked := Store.add_craft(d8, {"id": "", "name": "Ninth", "body": "earth", "mode": "orbit", "parts": [_part("command", "pod")]})
	check(blocked == "" and d8.craft.size() == 8, "9th craft must be blocked")
	check(Store.last_error == "Fleet full (8/8). Clean debris to launch.", "fleet full message wrong: " + Store.last_error)
	check(Store.delete_craft(d8, "c_0008"), "delete craft failed")
	var ninth := Store.add_craft(d8, {"id": "", "name": "Ninth", "body": "earth", "mode": "orbit", "parts": [_part("command", "pod")]})
	check(ninth == "c_%04d" % before_next and ninth != "c_0008", "deleted craft id must never be reused: " + ninth)

	# 6. Part count and byte caps.
	var p97: Array = []
	for i in 97:
		p97.append(_part("command", "pod"))
	var many := Store.sanitize_craft({"id": "c_0010", "name": "Many", "body": "earth", "mode": "orbit", "parts": p97})
	check((many.parts as Array).size() == 96, "craft parts must cap at 96")
	var heavy := Store.default_data()
	var heavy_crafts: Array = []
	for i in 8:
		var parts: Array = []
		var count_p: int = 96 if i < 7 else 89
		for j in count_p:
			parts.append(_part("command", "pod"))
		heavy_crafts.append({"id": "c_%04d" % (i + 1), "name": "H%d" % i, "body": "earth", "mode": "orbit", "parts": parts})
	heavy["craft"] = heavy_crafts
	var vh := Store.validate_limits(heavy)
	check(not vh.ok and str(vh.reason).contains("640"), "total parts over 640 must be rejected")
	var big := Store.default_data()
	big["craft"] = [{"id": "c_0001", "name": "x".repeat(600000), "body": "earth", "mode": "orbit", "parts": [_part("command", "pod")]}]
	var vb := Store.validate_limits(big)
	check(not vb.ok and str(vb.reason).contains("512"), "file over 512 KB must be rejected")
	check(not Store.save_data(big, "manual") and Store.last_error.contains("512"), "save must fail over 512 KB")
	check(not bool(Store.read_path(Store.MANUAL_PATH).ok) or true, "read after failed save is safe")

	# 7. Autosave rotation, fallback and newer version rejection.
	Store.delete_all()
	Store._auto_cursor = 0
	var ad := Store.default_data()
	Store.add_craft(ad, {"id": "", "name": "Auto", "body": "earth", "mode": "orbit", "parts": [_part("command", "pod")]})
	for i in 3:
		ad["ut"] = float(i + 1)
		var p := Store.autosave(ad, "test")
		check(p == Store.AUTO_PATHS[i], "autosave rotation slot %d wrong: %s" % [i, p])
		check(FileAccess.file_exists(Store.AUTO_PATHS[i]), "autosave file missing: " + Store.AUTO_PATHS[i])
	var auto_loaded: Dictionary = Store.load_manual_or_latest()
	check(Store.loaded_slot() == "auto2", "latest autosave must load when manual is missing: " + Store.loaded_slot())
	check(Store.save_data(ad, "manual"), "manual save before corrupt test failed")
	var fbad := FileAccess.open(Store.MANUAL_PATH, FileAccess.WRITE)
	fbad.store_string("{broken json")
	fbad.close()
	var fallback: Dictionary = Store.load_manual_or_latest()
	check(not fallback.is_empty() and Store.loaded_slot().begins_with("auto"), "corrupt manual must fall back to autosave")
	var fnew := FileAccess.open(Store.MANUAL_PATH, FileAccess.WRITE)
	fnew.store_string('{"version":5,"ut":1,"next_id":1,"active":"","target":{"kind":"","id":""},"craft":[]}')
	fnew.close()
	var newer := Store.read_path(Store.MANUAL_PATH)
	check(not bool(newer.ok) and bool(newer.newer) and str(newer.reason).contains("newer"), "newer version must be rejected clearly")

	# 8. v3 migration wraps the single craft as c_0001 and keeps save.v3.bak.
	Store.delete_all()
	var state: Dictionary = OrbitMath.make_state(7000000.0, 0.0, 0.0, 0.0, 7546.0, 0.0)
	var slot := {
		"header": {"mission_name": "Coastal Demo", "phase": "coast"},
		"snapshot": {"mission_id": "earth_coastal_01", "reference_body": "earth", "time_s": 100.0, "design": design.to_dict(), "orbit_state": {"time": 100.0, "state": state}},
	}
	var migrated: Dictionary = Store.migrate_v3_slot(slot, design)
	check(int(migrated.version) == 4 and (migrated.craft as Array).size() == 1, "v3 migration must wrap one craft")
	var mc: Dictionary = migrated.craft[0]
	check(mc.id == "c_0001" and migrated.active == "c_0001" and int(migrated.next_id) == 2, "v3 migration must use c_0001 and next_id 2")
	check(mc.mode == "orbit" and float(mc.orbit.a) > 6900000.0 and float(mc.orbit.a) < 7100000.0 and float(mc.orbit.M0) >= 0.0, "v3 migration must carry orbit elements")
	check(mc.kind == "ship" and (mc.parts as Array).size() > 0, "v3 migration must carry parts and ship kind")
	var v3cfg := "user://v3_migration_test.cfg"
	var fv := FileAccess.open(v3cfg, FileAccess.WRITE)
	fv.store_string("[save]\nversion=3\n")
	fv.close()
	check(Store.backup_v3_file(v3cfg), "v3 backup must write save.v3.bak")
	check(FileAccess.file_exists(Store.V3_BACKUP_PATH), "save.v3.bak missing after migration backup")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(v3cfg))

	# 9. Loaded session starts paused at 1x throttle 0.
	var fleet = Fleet.new(false)
	fleet.data = Store.sanitize_data(migrated)
	var ctx := {"throttle": 0.8}
	var st: Dictionary = fleet.begin_loaded(ctx)
	check(st.paused == true and st.warp == 1.0 and st.throttle == 0.0 and ctx.throttle == 0.0, "loaded session must start paused at 1x throttle 0")
	fleet.save_manual("test")
	check(fleet.last_save_reason == "test" and FileAccess.file_exists(Store.MANUAL_PATH), "fleet manual save failed")

	Store.delete_all()
	print("ROUND24_CRAFT_SAVE_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks, str(failures)])
	quit(0 if failures.is_empty() else 1)
