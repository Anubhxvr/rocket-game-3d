extends SceneTree
## Round 9 acceptance checks: touch-first stack rocket builder (9A) and real
## parts in flight (9B). Covers all 9 numbered areas from round9-brief.md,
## prints the measured numbers and writes docs/round9_results.json.
##
## Run: Godot --headless --path . --fixed-fps 60 --script tests/round9_builder_checks.gd
## The flight smoke at the end runs one full custom-design Earth coastal mission
## (about 45 s wall time headless).

const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const ComboTableScript = preload("res://scripts/combo_table.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const ContentDBScript = preload("res://scripts/content_db.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const StoreServiceScript = preload("res://scripts/store_service.gd")

const SLOT_ORDER := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]
const PHYSICAL_SLOTS := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]
const WORLD_REASONS := {
	0: "Cannot take off",
	1: "Low TWR",
	2: "Ship engine too weak",
	3: "Suborbital only",
	4: "Reaches orbit cannot leave",
	5: "Deep space",
}
const WORLD_COLORS := {
	0: Color(1.0, 0.42, 0.36),
	1: Color(1.0, 0.78, 0.42),
	2: Color(0.86, 0.62, 0.48),
	3: Color(0.68, 0.70, 0.74),
	4: Color(0.45, 0.72, 1.0),
	5: Color(0.42, 0.95, 0.56),
}
const FREE_EXPECTED := [
	"raptor_cluster", "kestrel_light", "titan_cluster",
	"scout_400", "standard_850", "orbital_1800",
	"vector_3", "vacuum_9",
	"short_150", "standard_300", "long_600",
	"starship_nose", "needle_nose",
	"delta_fins",
	"arctic_white",
]
const LOCKED_EXPECTED := [
	"merlin_heavy", "jupiter_array",
	"heavy_1300", "mega_1800",
	"mini_vac", "titan_ship",
	"xl_1000",
	"cargo_blunt", "orbital_cap",
	"grid_fins", "heavy_fins", "stub_fins",
	"midnight", "solar_flare", "gilded",
	"helios_throttle_30", "sparrow_5", "hoplite_14", "onyx_cluster_40", "wide_lander_850",
	"aether_vacuum_7", "halcyon_tug_3", "micro_ship_tank", "aeroshell_nose", "aero_fin_set",
]
const USER_CFG_FILES := [
	"save.cfg", "save.cfg.tmp", "pilot_profile.cfg", "pilot_profile.cfg.tmp",
	"rockets.cfg", "rockets.cfg.tmp", "settings.cfg", "settings.cfg.tmp",
]

var failures: Array = []
var checks_run: int = 0
var numbers: Dictionary = {}
var section_results: Dictionary = {}
var _backup: Dictionary = {}
var _main: Node = null


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)
	return ok


func _tick(n: int = 1) -> void:
	for i in n:
		await process_frame


func _physics_tick(n: int = 1) -> void:
	for i in n:
		await physics_frame


func near(a: float, b: float, tol: float, message: String) -> bool:
	return check(absf(a - b) <= tol, "%s (got %.6f, want %.6f, tol %.6f)" % [message, a, b, tol])


func _fmt_int(value: float) -> String:
	var n: int = int(round(value))
	var neg: bool = n < 0
	var s: String = str(abs(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out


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
		EntitlementsScript.set_dev_full_game_unlocked(false)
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


func _free_main() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
		await _physics_tick(2)
		await _tick(2)
	_main = null


func _spawn_main() -> Node:
	await _free_main()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _tick(4)
	return _main


func _find_preset(name: String) -> RocketDesign:
	for p in RocketDesignScript.presets():
		if str(p.design_name) == name:
			return p
	return null


func _send_key(keycode: int, unicode: int = 0) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode as Key
	ev.physical_keycode = keycode as Key
	ev.unicode = unicode
	ev.pressed = true
	Input.parse_input_event(ev)
	await _tick(2)
	var up := InputEventKey.new()
	up.keycode = keycode as Key
	up.physical_keycode = keycode as Key
	up.pressed = false
	Input.parse_input_event(up)
	await _tick(2)


func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and a.end.x > b.position.x + 0.5 and a.position.y < b.end.y - 0.5 and a.end.y > b.position.y + 0.5


# ---------------------------------------------------------------- 1. Stack edit

func _section_stack_edit() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var main: Node = await _spawn_main()
	var menu = main.get_node("UI/Menu")
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder
	check(b != null and b.visible, "Builder did not open for stack edits")

	var parts_tested := 0
	var replaced := 0
	var removed := 0
	for category in SLOT_ORDER:
		var parts: Array = PartCatalogScript.get_parts(category)
		check(not parts.is_empty(), "No parts in category " + category)
		var first_id := str((parts[0] as Dictionary).get("id", ""))
		var alternate_id := first_id
		for part in parts:
			var pid := str((part as Dictionary).get("id", ""))
			if pid != first_id:
				alternate_id = pid
				break
		b.load_preset("Coastal Standard")
		await _tick(1)
		var snapshot: Dictionary = b.get_current_design().to_dict()
		for part in parts:
			var pid := str((part as Dictionary).get("id", ""))
			var before: Dictionary = b.get_current_design().to_dict()
			var placed: bool = b.place_part(category, pid, false)
			check(placed, "place_part refused %s/%s" % [category, pid])
			check(str(b.get_current_design().get_slot_id(category)) == pid, "place_part did not set %s/%s" % [category, pid])
			for other in SLOT_ORDER:
				if other != category:
					check(str(b.get_current_design().get_slot_id(other)) == str(before.get(other + "_id")), "place_part %s/%s changed slot %s" % [category, pid, other])
			parts_tested += 1
		# Replace with a different part; the rest of the stack must stay put.
		b.place_part(category, first_id, false)
		var before_replace: Dictionary = b.get_current_design().to_dict()
		check(b.place_part(category, alternate_id, false), "replace failed for " + category)
		check(str(b.get_current_design().get_slot_id(category)) == alternate_id, "replace did not set alternate for " + category)
		for other in SLOT_ORDER:
			if other != category:
				check(str(b.get_current_design().get_slot_id(other)) == str(before_replace.get(other + "_id")), "replace changed rest of stack in " + category)
		replaced += 1
		# UI slot button opens the category palette; the part button places a part.
		var slot_btn := b.find_child("Slot_%s" % category, true, false) as Button
		check(slot_btn != null, "Slot button missing for " + category)
		if slot_btn != null:
			check(float(slot_btn.custom_minimum_size.y) >= 88.0, "Slot button under 88 px for " + category)
			slot_btn.emit_signal("pressed")
			await _tick(1)
			check(b.is_palette_open() and b.get_active_slot() == category, "Slot tap did not open palette for " + category)
			var pbtn := b.find_child("PartButton_%s_%s" % [category, first_id], true, false) as Button
			check(pbtn != null, "Part button missing for %s/%s" % [category, first_id])
			if pbtn != null:
				pbtn.emit_signal("pressed")
				await _tick(1)
				check(str(b.get_current_design().get_slot_id(category)) == first_id, "Part button tap did not place %s/%s" % [category, first_id])
			b.close_palette()
		# Remove leaves the slot empty and reports what is missing.
		check(b.remove_part(category, false), "remove_part refused " + category)
		b.refresh_stats()
		removed += 1
		check(str(b.get_current_design().get_slot_id(category)) == "", "remove_part left a part in " + category)
		check(not b.is_stack_complete(), "Stack still complete after removing " + category)
		var missing: Array = b.missing_slots()
		check(missing.has(category), "missing_slots missing %s: %s" % [category, str(missing)])
		check(b.get_missing_summary().to_lower().contains(str(b.SLOT_LABELS.get(category, category)).to_lower()), "Missing summary omits " + category)
		var saved_before: Array = b.get_saved_design_names()
		check(not b.save_current_design("Incomplete Should Not Save"), "Incomplete stack saved for " + category)
		check(b.get_saved_design_names() == saved_before, "Incomplete save changed saved list for " + category)
		var status_lbl := b.find_child("LblSavedStatus", true, false) as Label
		check(status_lbl != null and status_lbl.text.to_lower().contains("missing"), "Incomplete save status does not say what is missing: " + (status_lbl.text if status_lbl != null else "<null>"))
		var warnings_lbl := b.find_child("LblWarnings", true, false) as Label
		check(warnings_lbl != null and warnings_lbl.text.to_lower().contains("incomplete"), "Incomplete warning missing for " + category)
		var was_visible: bool = b.visible
		b._on_use_pressed()
		await _tick(1)
		check(b.visible == was_visible, "Incomplete stack was used and closed the builder for " + category)
		check(status_lbl != null and status_lbl.text.to_lower().contains("missing"), "Use guard did not say what is missing for " + category)
		# GameManager launch guard also blocks incomplete stacks with the reason.
		var incomplete_design := RocketDesignScript.from_dict(b.get_current_design().to_dict())
		var gm = main.get_node("GameManager")
		gm.set_rocket_design(incomplete_design)
		gm.select_mission("earth_coastal_01")
		var block: String = str(gm.get_launch_block_reason())
		check(block.contains("incomplete") and block.contains("Missing") and _no_bang(block), "Incomplete launch block missing reason: " + block)
		check(not gm.can_launch_selected(), "Incomplete stack must not be launchable")
		# Restore complete stack for next category.
		b.load_preset("Coastal Standard")
		await _tick(1)
		check(b.is_stack_complete(), "Preset reload did not restore complete stack")
		check(b.get_saved_design_names().is_empty(), "Incomplete save leaked into saved list")

	# Every one of the 42,000 physical combos must be expressible through the slots.
	var combos_ok := 0
	var t0 := Time.get_ticks_usec()
	for idx in ComboTableScript.COMBO_COUNT:
		var ids: Array = ComboTableScript.ids_from_index(idx)
		var ok_set: bool = b.set_stack_ids(ids, false)
		if not ok_set:
			continue
		var current: Array = b.get_stack_ids()
		var same := current.size() == 6
		if same:
			for i in 6:
				if str(current[i]) != str(ids[i]):
					same = false
					break
		if same and ComboTableScript.index_from_ids(current) == idx:
			combos_ok += 1
	var combos_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	check(combos_ok == ComboTableScript.COMBO_COUNT, "Not all 42,000 combos expressible through slots: %d" % combos_ok)
	b.refresh_stats()
	check(bool(b.get_evaluation().get("valid", false)), "Last combo evaluation invalid")
	var expected_meta := {"parts_tested": parts_tested, "replace_per_category": replaced, "remove_per_category": removed, "combos_ok": combos_ok, "combos_ms": snappedf(combos_ms, 0.01)}
	numbers["stack_edit"] = expected_meta
	print("R9 STACK_EDIT parts=%d replace=%d remove=%d combos=%d combos_ms=%.1f" % [parts_tested, replaced, removed, combos_ok, combos_ms])
	section_results["1_stack_edit"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": expected_meta}


# ---------------------------------------------------------------- 2. Numbers

func _check_eval_vs_table(b, label: String) -> bool:
	var design: RocketDesign = b.get_current_design()
	var ids: Array = b.get_stack_ids()
	var ev: Dictionary = b.get_evaluation()
	var ev_direct: Dictionary = RocketMathScript.evaluate(ids, 2, RocketMathScript.PAYLOAD_DEFAULT)
	var idx: int = ComboTableScript.index_from_ids(ids)
	if not check(idx >= 0 and bool(ev.get("valid", false)) and bool(ev_direct.get("valid", false)), "%s: invalid combo/eval idx=%d" % [label, idx]):
		return false
	var f: PackedFloat32Array = ComboTableScript.row_floats(idx)
	var ints: PackedInt32Array = ComboTableScript.row_ints(idx)
	var ok := true
	ok = near(float(ev.get("dry_booster_kg", 0.0)), float(f[0]), 1.0, label + " dry booster vs row") and ok
	ok = near(float(ev.get("prop_booster_kg", 0.0)), float(f[1]), 1.0, label + " prop booster vs row") and ok
	ok = near(float(ev.get("dry_ship_kg", 0.0)), float(f[2]), 1.0, label + " dry ship vs row") and ok
	ok = near(float(ev.get("prop_ship_kg", 0.0)), float(f[3]), 1.0, label + " prop ship vs row") and ok
	ok = near(float(ev.get("wet_mass_kg", 0.0)), float(f[4]), 1.0, label + " wet mass vs row") and ok
	ok = near(float(ev.get("dry_mass_kg", 0.0)), float(ev.get("dry_booster_kg", 0.0)) + float(ev.get("dry_ship_kg", 0.0)), 0.01, label + " dry mass split") and ok
	ok = near(float(ev.get("propellant_kg", 0.0)), float(ev.get("prop_booster_kg", 0.0)) + float(ev.get("prop_ship_kg", 0.0)), 0.01, label + " prop split") and ok
	ok = near(float(ev.get("launch_thrust_n", 0.0)), float(f[5]), 1.0, label + " launch thrust vs row") and ok
	ok = near(float(ev.get("ship_thrust_n", 0.0)), float(f[6]), 1.0, label + " ship thrust vs row") and ok
	ok = near(float(ev.get("dv1_ideal", 0.0)), float(f[9]), 0.1, label + " stage 1 dv vs row") and ok
	ok = near(float(ev.get("dv2_100t", 0.0)), float(f[10]), 0.1, label + " stage 2 dv 100t vs row") and ok
	ok = near(float(ev.get("dv2_0kg", 0.0)), float(f[11]), 0.1, label + " stage 2 dv 0kg vs row") and ok
	ok = near(float(ev.get("dv2_ideal", 0.0)), float(f[10]), 0.1, label + " stage 2 dv payload default vs row") and ok
	ok = near(float(ev.get("total_ideal_100t", 0.0)), float(f[9]) + float(f[10]), 0.2, label + " total dv 100t vs row") and ok
	ok = near(float(ev.get("total_ideal_0kg", 0.0)), float(f[9]) + float(f[11]), 0.2, label + " total dv 0kg vs row") and ok
	ok = near(float(ev.get("twr_launch", 0.0)), float(f[20 + 2]), 0.005, label + " TWR launch Earth vs row") and ok
	ok = near(float(ev.get("twr_stage2", 0.0)), float(f[29 + 2]), 0.005, label + " TWR stage 2 Earth vs row") and ok
	var combo: Dictionary = ev.get("combo", {})
	var burn1: float = RocketMathScript.burn_time(float(combo.get("m_pb", 0.0)), float(combo.get("Ib", 1.0)), float(combo.get("Tb", 1.0)))
	var burn2: float = RocketMathScript.burn_time(float(combo.get("m_ps", 0.0)), float(combo.get("Is", 1.0)), float(combo.get("Ts", 1.0)))
	ok = near(float(ev.get("burn1_s", 0.0)), burn1, 0.01, label + " burn 1") and ok
	ok = near(float(ev.get("burn2_s", 0.0)), burn2, 0.01, label + " burn 2") and ok
	check(int(ev.get("tankers_needed", -1)) == int(ints[12]), "%s tankers needed vs row ints[12]: %d vs %d" % [label, int(ev.get("tankers_needed", -1)), int(ints[12])])
	ok = near(float(ev.get("tanker_delivered_kg", 0.0)), float(f[16]), 0.2, label + " tanker delivered vs row") and ok
	ok = near(float(ev.get("dv_after_full_refuel", 0.0)), float(f[10]), 0.1, label + " dv after full refuel vs row") and ok
	ok = near(float(ev.get("orbit_required", 0.0)), RocketMathScript.MARGIN * RocketMathScript.dv_orbit(2), 0.01, label + " orbit required") and ok
	# Label text exactness for stage rows, payload total and mass split.
	var l_stage1 := b.find_child("LblStage1", true, false) as Label
	var l_stage2 := b.find_child("LblStage2", true, false) as Label
	var l_total := b.find_child("LblTotalDV", true, false) as Label
	var l_delta := b.find_child("LblDeltaV", true, false) as Label
	var l_wet := b.find_child("LblWetMass", true, false) as Label
	var l_dry := b.find_child("LblDryMass", true, false) as Label
	var l_prop := b.find_child("LblPropellant", true, false) as Label
	var l_thrust := b.find_child("LblThrust", true, false) as Label
	var l_twr := b.find_child("LblTWR", true, false) as Label
	var want1: String = "Stage 1 (booster): Δv ideal %s m/s · TWR %.2f · burn %.0f s" % [_fmt_int(float(ev.get("dv1_ideal", 0.0))), float(ev.get("twr_launch", 0.0)), float(ev.get("burn1_s", 0.0))]
	var want2: String = "Stage 2 (ship, 100 t): Δv ideal %s m/s · TWR %.2f · burn %.0f s" % [_fmt_int(float(ev.get("dv2_100t", 0.0))), float(ev.get("twr_stage2", 0.0)), float(ev.get("burn2_s", 0.0))]
	var want_total: String = "Total ideal Δv: %s m/s (100 t) / %s m/s (0 kg)" % [_fmt_int(float(ev.get("total_ideal_100t", 0.0))), _fmt_int(float(ev.get("total_ideal_0kg", 0.0)))]
	ok = check(l_stage1 != null and l_stage1.text == want1, "%s stage 1 label mismatch:\n got: %s\nwant: %s" % [label, l_stage1.text if l_stage1 != null else "<null>", want1]) and ok
	ok = check(l_stage2 != null and l_stage2.text == want2, "%s stage 2 label mismatch:\n got: %s\nwant: %s" % [label, l_stage2.text if l_stage2 != null else "<null>", want2]) and ok
	ok = check(l_total != null and l_total.text == want_total, "%s total dv label mismatch: %s" % [label, l_total.text if l_total != null else "<null>"]) and ok
	ok = check(l_delta != null and l_delta.text == "Total ideal Δv (2 stages): %s m/s (100 t) / %s m/s (0 kg)" % [_fmt_int(float(ev.get("total_ideal_100t", 0.0))), _fmt_int(float(ev.get("total_ideal_0kg", 0.0)))], "%s duplicate total dv label wrong: %s" % [label, l_delta.text if l_delta != null else "<null>"]) and ok
	ok = check(l_wet != null and l_wet.text.contains(_fmt_int(float(ev.get("wet_mass_kg", 0.0))) + " kg"), "%s wet label wrong: %s" % [label, l_wet.text if l_wet != null else "<null>"]) and ok
	ok = check(l_dry != null and l_dry.text.contains(_fmt_int(float(ev.get("dry_mass_kg", 0.0))) + " kg") and l_dry.text.contains("booster %.0f t" % (float(ev.get("dry_booster_kg", 0.0)) / 1000.0)), "%s dry label wrong: %s" % [label, l_dry.text if l_dry != null else "<null>"]) and ok
	ok = check(l_prop != null and l_prop.text.contains(_fmt_int(float(ev.get("propellant_kg", 0.0))) + " kg") and l_prop.text.contains("ship %.0f t" % (float(ev.get("prop_ship_kg", 0.0)) / 1000.0)), "%s prop label wrong: %s" % [label, l_prop.text if l_prop != null else "<null>"]) and ok
	ok = check(l_thrust != null and l_thrust.text.contains("%.2f MN" % (float(ev.get("launch_thrust_n", 0.0)) / 1.0e6)), "%s thrust label wrong: %s" % [label, l_thrust.text if l_thrust != null else "<null>"]) and ok
	ok = check(l_twr != null and l_twr.text.contains("%.2f" % float(ev.get("twr_launch", 0.0))), "%s TWR label wrong: %s" % [label, l_twr.text if l_twr != null else "<null>"]) and ok
	# No single-stack delta-v anywhere: every delta-v label shows both payloads or a stage.
	for lbl in b.find_children("*", "Label", true, false):
		var t := str((lbl as Label).text)
		if t.contains("Δv") and not t.contains("after full refuel") and not t.to_lower().contains("stage") and not (t.contains("100 t") and t.contains("0 kg")):
			ok = check(false, "%s single-stack delta-v label found: %s" % [label, t]) and ok
	return ok


func _section_numbers() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var main: Node = await _spawn_main()
	var menu = main.get_node("UI/Menu")
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder
	b.select_world("earth")
	await _tick(1)
	var preset_rows: Array = []
	var all_ok := true
	for preset in RocketDesignScript.presets():
		var pname := str(preset.design_name)
		check(b.load_preset(pname), "load_preset failed: " + pname)
		await _tick(1)
		var okp: bool = _check_eval_vs_table(b, "preset:" + pname)
		all_ok = all_ok and okp
		var ev: Dictionary = b.get_evaluation()
		preset_rows.append({
			"name": pname,
			"dv1": snappedf(float(ev.get("dv1_ideal", 0.0)), 0.1),
			"dv2_100t": snappedf(float(ev.get("dv2_100t", 0.0)), 0.1),
			"dv2_0kg": snappedf(float(ev.get("dv2_0kg", 0.0)), 0.1),
			"twr_launch": snappedf(float(ev.get("twr_launch", 0.0)), 0.001),
			"burn1": snappedf(float(ev.get("burn1_s", 0.0)), 0.01),
			"burn2": snappedf(float(ev.get("burn2_s", 0.0)), 0.01),
			"wet_kg": snappedf(float(ev.get("wet_mass_kg", 0.0)), 1.0),
			"dry_kg": snappedf(float(ev.get("dry_mass_kg", 0.0)), 1.0),
			"prop_kg": snappedf(float(ev.get("propellant_kg", 0.0)), 1.0),
			"tankers": int(ev.get("tankers_needed", 255)),
		})
		print("R9 NUM %-20s dv1=%s dv2_100t=%s dv2_0kg=%s twr=%.2f burn=%.0f/%.0f wet=%s tankers=%d" % [
			pname, _fmt_int(float(ev.get("dv1_ideal", 0.0))), _fmt_int(float(ev.get("dv2_100t", 0.0))), _fmt_int(float(ev.get("dv2_0kg", 0.0))),
			float(ev.get("twr_launch", 0.0)), float(ev.get("burn1_s", 0.0)), float(ev.get("burn2_s", 0.0)),
			_fmt_int(float(ev.get("wet_mass_kg", 0.0))), int(ev.get("tankers_needed", 255))])

	# 20 fixed pseudo-random custom combos (deterministic seed).
	var rng := RandomNumberGenerator.new()
	rng.seed = 9009
	var picked: Array = []
	while picked.size() < 20:
		var idx: int = rng.randi_range(0, ComboTableScript.COMBO_COUNT - 1)
		if not picked.has(idx):
			picked.append(idx)
	var random_rows: Array = []
	for idx in picked:
		var ids: Array = ComboTableScript.ids_from_index(int(idx))
		check(b.set_stack_ids(ids, false), "set_stack_ids failed for combo %d" % int(idx))
		b.refresh_stats()
		await _tick(0)
		var okr: bool = _check_eval_vs_table(b, "combo:%d" % int(idx))
		all_ok = all_ok and okr
		var ev: Dictionary = b.get_evaluation()
		random_rows.append({
			"index": int(idx),
			"ids": ids,
			"dv1": snappedf(float(ev.get("dv1_ideal", 0.0)), 0.1),
			"dv2_100t": snappedf(float(ev.get("dv2_100t", 0.0)), 0.1),
			"dv2_0kg": snappedf(float(ev.get("dv2_0kg", 0.0)), 0.1),
			"twr_launch": snappedf(float(ev.get("twr_launch", 0.0)), 0.001),
			"burn1": snappedf(float(ev.get("burn1_s", 0.0)), 0.01),
			"burn2": snappedf(float(ev.get("burn2_s", 0.0)), 0.01),
			"tankers": int(ev.get("tankers_needed", 255)),
		})
	# Evaluate timing on the default Coastal Standard design.
	b.load_preset("Coastal Standard")
	await _tick(1)
	var d: RocketDesign = b.get_current_design()
	var best_ms := 999.0
	var total_ms := 0.0
	var batches := 5
	for _batch in batches:
		var t0 := Time.get_ticks_usec()
		for _i in 500:
			RocketMathScript.evaluate(d, 2, RocketMathScript.PAYLOAD_DEFAULT)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 500.0
		total_ms += ms
		best_ms = minf(best_ms, ms)
	var avg_ms := total_ms / float(batches)
	# Round 31: keep the measured timing in the report; assert deterministic
	# repeated evaluate results equal to the table row instead of a wall-clock bound.
	var ev_a: Dictionary = RocketMathScript.evaluate(d, 2, RocketMathScript.PAYLOAD_DEFAULT)
	var ev_b: Dictionary = RocketMathScript.evaluate(d, 2, RocketMathScript.PAYLOAD_DEFAULT)
	var ev_keys := ["valid", "dry_booster_kg", "prop_booster_kg", "dry_ship_kg", "prop_ship_kg", "wet_mass_kg", "dv1_ideal", "dv2_ideal", "dv2_100t", "dv2_0kg", "twr_launch", "twr_stage2", "twr_ship_land", "burn1_s", "burn2_s", "tankers_needed"]
	var ev_same := true
	for key in ev_keys:
		ev_same = ev_same and ev_a.get(key) == ev_b.get(key)
	check(ev_same, "Repeated RocketMath.evaluate results are identical")
	var d_idx: int = ComboTableScript.index_from_design(d)
	var d_row: PackedFloat32Array = ComboTableScript.row_floats(d_idx)
	check(near(float(ev_a.get("dry_booster_kg", 0.0)), float(d_row[0]), 0.1, "evaluate dry booster vs row") and near(float(ev_a.get("prop_booster_kg", 0.0)), float(d_row[1]), 0.1, "evaluate prop booster vs row") and near(float(ev_a.get("dry_ship_kg", 0.0)), float(d_row[2]), 0.1, "evaluate dry ship vs row") and near(float(ev_a.get("prop_ship_kg", 0.0)), float(d_row[3]), 0.1, "evaluate prop ship vs row") and near(float(ev_a.get("wet_mass_kg", 0.0)), float(d_row[4]), 0.1, "evaluate wet mass vs row"), "RocketMath.evaluate masses match ComboTable row")
	check(near(float(ev_a.get("dv1_ideal", 0.0)), float(d_row[9]), 0.01, "evaluate dv1 vs row") and near(float(ev_a.get("dv2_100t", 0.0)), float(d_row[10]), 0.01, "evaluate dv2 100t vs row") and near(float(ev_a.get("dv2_0kg", 0.0)), float(d_row[11]), 0.01, "evaluate dv2 0kg vs row"), "RocketMath.evaluate delta-v matches ComboTable row")
	# RocketDesign.validate delegates to RocketMath plus missing-slot warnings.
	var coastal: RocketDesign = _find_preset("Coastal Standard")
	var val: Array = coastal.validate(9.80665)
	var rm_val: Array = RocketMathScript.validate_design(coastal, 9.80665)
	check(val.size() == rm_val.size() and val == rm_val, "RocketDesign.validate must delegate to RocketMath: %s vs %s" % [str(val), str(rm_val)])
	var incomplete: RocketDesign = RocketDesignScript.from_dict(coastal.to_dict())
	incomplete.set_slot_id("nose", "")
	var inv: Array = incomplete.validate(9.80665)
	check(inv.has("Missing nose part"), "RocketDesign.validate must report missing slot: " + str(inv))
	numbers["numbers"] = {
		"presets": preset_rows,
		"random_combos": random_rows,
		"evaluate_ms_avg": snappedf(avg_ms, 0.0001),
		"evaluate_ms_best": snappedf(best_ms, 0.0001),
		"evaluate_us_per_call": snappedf(avg_ms * 1000.0, 0.1),
		"validate_matches_rocketmath": val == rm_val,
		"all_ok": all_ok,
	}
	print("R9 NUMBERS evaluate_ms avg=%.4f best=%.4f presets=%d random=%d" % [avg_ms, best_ms, preset_rows.size(), random_rows.size()])
	section_results["2_numbers"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers["numbers"]}


# ---------------------------------------------------------------- 3. World strip + missions

func _expected_missions_for_world(world_id: String) -> Array:
	var out: Array = []
	for mid in ContentDBScript.all_ids(ContentDBScript.KIND_MISSION):
		var entry: Dictionary = ContentDBScript.resolve(ContentDBScript.KIND_MISSION, str(mid))
		if str(entry.get("world_id", "")) != world_id:
			continue
		var mdef: Dictionary = MissionDefsScript.get_def(str(mid))
		if mdef.is_empty() and str(mid) == "earth_orbit_01":
			mdef = MissionDefsScript.get_def("leo_earth")
		if not mdef.is_empty():
			out.append({"id": str(mid), "def": mdef})
	return out


func _section_world_strip_missions() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var main: Node = await _spawn_main()
	var menu = main.get_node("UI/Menu")
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder
	# Pick a deep-space preset (code 5 on Earth) plus two other combos.
	var deep_name := ""
	for p in RocketDesignScript.presets():
		var evd: Dictionary = RocketMathScript.evaluate(p, 2, RocketMathScript.PAYLOAD_DEFAULT)
		if int(evd.get("world_cap", -1)) == 5:
			deep_name = str(p.design_name)
			break
	check(deep_name != "", "No preset reaches code 5 Deep space on Earth")
	var combo_names: Array = ["Coastal Standard", "Orbit Runner"]
	if deep_name != "" and not combo_names.has(deep_name):
		combo_names.append(deep_name)
	else:
		combo_names.append("Lunar Scout")
	var combos_report: Array = []
	var missions_report: Array = []
	var all_codes_seen := {}
	for cname in combo_names:
		check(b.load_preset(str(cname)), "load_preset failed: " + str(cname))
		await _tick(1)
		var design: RocketDesign = b.get_current_design()
		var ids: Array = b.get_stack_ids()
		var combo: Dictionary = RocketMathScript.combo_from_ids(ids)
		var idx: int = ComboTableScript.index_from_ids(ids)
		var ints: PackedInt32Array = ComboTableScript.row_ints(idx)
		for wid in RocketMathScript.WORLD_IDS:
			var w := str(wid)
			var wi: int = RocketMathScript.world_index(w)
			check(b.select_world(w), "select_world failed: " + w)
			await _tick(0)
			var caps: Dictionary = b.get_world_capabilities()
			check(caps.size() == 9, "World strip must expose 9 capabilities")
			var capinfo: Dictionary = caps.get(w, {})
			var code: int = int(capinfo.get("code", -1))
			var expected_code: int = int(ints[1 + wi])
			check(code == expected_code and code == RocketMathScript.world_cap(combo, wi), "%s %s cap code %d != row %d" % [str(cname), w, code, expected_code])
			check(str(capinfo.get("reason", "")) == str(WORLD_REASONS.get(code, "?")), "%s %s reason '%s' != spec '%s'" % [str(cname), w, str(capinfo.get("reason", "")), str(WORLD_REASONS.get(code, "?"))])
			check(Color(capinfo.get("color", Color.BLACK)).is_equal_approx(WORLD_COLORS.get(code, Color.BLACK)), "%s %s color mismatch" % [str(cname), w])
			all_codes_seen[code] = int(all_codes_seen.get(code, 0)) + 1
			var chip := b.find_child("WorldChip_%s" % w, true, false) as Button
			check(chip != null, "Missing WorldChip_" + w)
			if chip != null:
				var pname := str(PlanetCatalogScript.get_planet(w).get("name", w))
				check(int(chip.get_meta("cap_code", -99)) == code, "chip meta cap_code mismatch for " + w)
				check(str(chip.get_meta("reason", "")) == str(WORLD_REASONS.get(code, "?")), "chip meta reason mismatch for " + w)
				check(chip.text.contains(pname) and chip.text.contains(str(WORLD_REASONS.get(code, "?"))), "chip text missing planet/exact reason for %s/%s: %s" % [str(cname), w, chip.text])
				check(float(chip.custom_minimum_size.y) >= 88.0, "World chip under 88 px: " + w)
			var wc := b.find_child("LblWorldCap", true, false) as Label
			var pname2 := str(PlanetCatalogScript.get_planet(w).get("name", w))
			check(wc != null and wc.text.contains(pname2) and wc.text.contains(str(WORLD_REASONS.get(code, "?"))), "LblWorldCap mismatch for %s/%s: %s" % [str(cname), w, wc.text if wc != null else "<null>"])
			# Mission list for this world must match evaluate_mission for every mission.
			var expected: Array = _expected_missions_for_world(w)
			var rows: Array = b.get_mission_results()
			check(rows.size() == expected.size(), "Mission row count mismatch for %s/%s: %d vs %d" % [str(cname), w, rows.size(), expected.size()])
			var row_by_id := {}
			for row in rows:
				row_by_id[str(row.get("id", ""))] = row
			var ml := b.find_child("LblMissionList", true, false) as Label
			var checked_ids: Array = []
			for item in expected:
				var mid := str(item["id"])
				var mdef: Dictionary = item["def"]
				var want_code: int = RocketMathScript.evaluate_mission_combo(combo, mdef)
				var want_reason: String = MissionDefsScript.reason_text(want_code, mdef, design, combo)
				var row: Dictionary = row_by_id.get(mid, {})
				check(not row.is_empty(), "Mission missing from builder list: %s/%s" % [str(cname), mid])
				if not row.is_empty():
					check(int(row.get("code", -1)) == want_code, "%s %s mission %s code %d != evaluate_mission %d" % [str(cname), w, mid, int(row.get("code", -1)), want_code])
					check(str(row.get("reason", "")) == want_reason, "%s %s mission %s reason mismatch: %s vs %s" % [str(cname), w, mid, str(row.get("reason", "")), want_reason])
					check(not bool(row.get("locked", false)), "Full unlock should not lock mission " + mid)
					if ml != null:
						var mark := "✓ " if want_code == 0 else "✗ "
						check(ml.text.contains(mark + mid + " — " + want_reason), "Mission list line missing check/cross or reason for %s/%s: %s" % [str(cname), mid, want_reason])
				checked_ids.append(mid)
			missions_report.append({"combo": str(cname), "world": w, "missions": checked_ids.size(), "rows_ok": true})
		combos_report.append({"design": str(cname), "ids": ids, "caps": b.get_world_capabilities().size()})
		# Interplanetary panel only appears at code 5 on the selected world.
		if str(cname) == deep_name and deep_name != "":
			b.select_world("earth")
			await _tick(1)
			var caps_e: Dictionary = b.get_world_capabilities()
			check(int((caps_e.get("earth", {}) as Dictionary).get("code", -1)) == 5, "Deep preset Earth cap not 5")
			var panel := b.find_child("InterplanetaryPanel", true, false) as Control
			check(panel != null and panel.visible, "Interplanetary panel hidden at code 5")
			var dest_lbl := b.find_child("LblInterplanetaryDestination", true, false) as Label
			var tank_lbl := b.find_child("LblInterplanetaryTankers", true, false) as Label
			var dv_lbl := b.find_child("LblInterplanetaryDv", true, false) as Label
			var opt_dest := b.find_child("OptInterplanetaryDestination", true, false) as OptionButton
			var opt_cls := b.find_child("OptInterplanetaryClass", true, false) as OptionButton
			var inter_payload := b.find_child("BtnInterplanetaryPayload", true, false) as Button
			check(dest_lbl != null and dest_lbl.text.contains("Destination:") and dest_lbl.text.contains("Class:"), "Interplanetary destination/class text missing: " + (dest_lbl.text if dest_lbl != null else "<null>"))
			check(tank_lbl != null and tank_lbl.text.contains("Tankers needed:"), "Interplanetary tankers text missing")
			check(dv_lbl != null and dv_lbl.text.contains("Δv after full refuel:"), "Interplanetary full refuel dv missing")
			check(opt_dest != null and opt_dest.item_count >= 1 and opt_cls != null and opt_cls.item_count == 3, "Interplanetary destination/class selectors missing")
			check(inter_payload != null, "Interplanetary payload selector missing")
			var ev_inter: Dictionary = b.get_evaluation()
			var tank_txt: String = ("More than 20 (%d)" % int(ev_inter.get("tankers_needed_raw", 255))) if int(ev_inter.get("tankers_needed", 255)) == 255 else str(int(ev_inter.get("tankers_needed", 255)))
			check(tank_lbl != null and tank_lbl.text.contains(tank_txt), "Interplanetary tankers value mismatch: %s wants %s" % [tank_lbl.text if tank_lbl != null else "<null>", tank_txt])
			check(dv_lbl != null and dv_lbl.text.contains(_fmt_int(float(ev_inter.get("dv_after_full_refuel", 0.0))) + " m/s"), "Interplanetary full refuel value mismatch: " + (dv_lbl.text if dv_lbl != null else "<null>"))
			if opt_dest != null and opt_dest.item_count > 1:
				var before_dest := dest_lbl.text if dest_lbl != null else ""
				opt_dest.select(1)
				opt_dest.item_selected.emit(1)
				await _tick(1)
				check(dest_lbl != null and dest_lbl.text != before_dest, "Changing interplanetary destination did not update the panel")
			if inter_payload != null:
				var p_before: float = b.get_payload_kg()
				inter_payload.emit_signal("pressed")
				await _tick(1)
				check(b.get_payload_kg() != p_before, "Interplanetary payload selector did not toggle payload")
				check(inter_payload.text.contains("0 kg"), "Interplanetary payload label did not update: " + inter_payload.text)
				inter_payload.emit_signal("pressed")
				await _tick(1)
				check(is_equal_approx(b.get_payload_kg(), 100000.0), "Interplanetary payload did not return to 100 t")
	# Panel hidden on a non-code-5 combo.
	b.load_preset("Coastal Standard")
	b.select_world("earth")
	await _tick(1)
	var panel2 := b.find_child("InterplanetaryPanel", true, false) as Control
	check(panel2 != null and not panel2.visible, "Interplanetary panel must hide when code is not 5")
	numbers["world_strip"] = {
		"combos": combos_report,
		"codes_seen": all_codes_seen,
		"missions_checked": missions_report.size(),
		"mission_rows_total": 0,
	}
	var total_rows := 0
	for mr in missions_report:
		total_rows += int(mr.get("missions", 0))
	numbers["world_strip"]["mission_rows_total"] = total_rows
	print("R9 WORLD_STRIP combos=%d codes_seen=%s missions_checked=%d rows=%d" % [combos_report.size(), str(all_codes_seen), missions_report.size(), total_rows])
	section_results["3_world_strip"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers["world_strip"]}


# ---------------------------------------------------------------- 4. Payload toggle

func _section_payload() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var main: Node = await _spawn_main()
	var menu = main.get_node("UI/Menu")
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder
	b.select_world("earth")
	b.load_preset("Coastal Standard")
	await _tick(1)
	check(is_equal_approx(b.get_payload_kg(), 100000.0), "Default payload must be 100 t")
	var ev100: Dictionary = b.get_evaluation()
	check(float(ev100.get("dv2_ideal", 0.0)) == float(ev100.get("dv2_100t", 0.0)), "Default payload stage 2 dv must equal 100 t value")
	var l_stage2 := b.find_child("LblStage2", true, false) as Label
	var l_orbit := b.find_child("LblToOrbit", true, false) as Label
	var payload_btn := b.find_child("BtnPayloadToggle", true, false) as Button
	check(l_stage2 != null and l_stage2.text.contains("Stage 2 (ship, 100 t):"), "100 t stage 2 label wrong: " + (l_stage2.text if l_stage2 != null else "<null>"))
	check(payload_btn != null and payload_btn.text.contains("100 t"), "Payload toggle label missing 100 t")
	var orbit_ok_100: bool = float(ev100.get("orbit_available", 0.0)) + 0.0001 >= float(ev100.get("orbit_required", 0.0))
	check(l_orbit != null and l_orbit.text.contains(_fmt_int(float(ev100.get("orbit_available", 0.0)))) and l_orbit.text.contains(_fmt_int(float(ev100.get("orbit_required", 0.0)))), "To-orbit text mismatch at 100 t")
	if l_orbit != null:
		var col := l_orbit.modulate
		check((col.g > col.r) if orbit_ok_100 else (col.r > col.g), "To-orbit green/red colour wrong at 100 t: %s (ok=%s)" % [str(col), str(orbit_ok_100)])
	# Toggle to 0 kg through the UI button.
	if payload_btn != null:
		payload_btn.emit_signal("pressed")
	await _tick(1)
	check(is_equal_approx(b.get_payload_kg(), 0.0), "Payload button did not toggle to 0 kg")
	var ev0: Dictionary = b.get_evaluation()
	check(float(ev0.get("dv2_ideal", 0.0)) == float(ev0.get("dv2_0kg", 0.0)), "0 kg stage 2 dv must equal 0 kg value")
	check(float(ev0.get("dv2_ideal", 0.0)) > float(ev100.get("dv2_ideal", 0.0)) + 1.0, "0 kg stage 2 dv should be higher than 100 t")
	check(float(ev0.get("total_ideal_0kg", 0.0)) > float(ev100.get("total_ideal_100t", 0.0)) + 1.0, "0 kg total dv should be higher")
	check(float(ev0.get("orbit_available", 0.0)) > float(ev100.get("orbit_available", 0.0)) + 1.0, "0 kg orbit available dv should be higher")
	check(float(ev0.get("total_ideal_payload", 0.0)) == float(ev0.get("total_ideal_0kg", 0.0)), "Total ideal dv must follow payload selector")
	check(l_stage2 != null and l_stage2.text.contains("Stage 2 (ship, 0 kg):"), "0 kg stage 2 label wrong: " + (l_stage2.text if l_stage2 != null else "<null>"))
	check(payload_btn != null and payload_btn.text.contains("0 kg"), "Payload toggle label missing 0 kg")
	var l_total := b.find_child("LblTotalDV", true, false) as Label
	check(l_total != null and l_total.text.contains("(100 t)") and l_total.text.contains("(0 kg)"), "Total dv must show both 100 t and 0 kg: " + (l_total.text if l_total != null else "<null>"))
	var orbit_ok_0: bool = float(ev0.get("orbit_available", 0.0)) + 0.0001 >= float(ev0.get("orbit_required", 0.0))
	if l_orbit != null:
		var col0 := l_orbit.modulate
		check((col0.g > col0.r) if orbit_ok_0 else (col0.r > col0.g), "To-orbit green/red colour wrong at 0 kg: %s" % str(col0))
	# Find a combo where the payload toggle flips the to-orbit available/required result.
	var flip_name := ""
	for p in RocketDesignScript.presets():
		var e100: Dictionary = RocketMathScript.evaluate(p, 2, 100000.0)
		var e0: Dictionary = RocketMathScript.evaluate(p, 0.0, 0.0)
		var e0b: Dictionary = RocketMathScript.evaluate(p, 2, 0.0)
		var ok100: bool = float(e100.get("orbit_available", 0.0)) + 0.0001 >= float(e100.get("orbit_required", 0.0))
		var ok0: bool = float(e0b.get("orbit_available", 0.0)) + 0.0001 >= float(e0b.get("orbit_required", 0.0))
		if ok100 != ok0:
			flip_name = str(p.design_name)
			break
	check(flip_name != "", "Expected at least one preset whose to-orbit result flips with payload")
	if flip_name != "":
		b.load_preset(flip_name)
		await _tick(1)
		b.set_payload_kg(100000.0)
		await _tick(1)
		var f100: Dictionary = b.get_evaluation()
		var f_lab := b.find_child("LblToOrbit", true, false) as Label
		var ok100f: bool = float(f100.get("orbit_available", 0.0)) + 0.0001 >= float(f100.get("orbit_required", 0.0))
		b.set_payload_kg(0.0)
		await _tick(1)
		var f0: Dictionary = b.get_evaluation()
		var ok0f: bool = float(f0.get("orbit_available", 0.0)) + 0.0001 >= float(f0.get("orbit_required", 0.0))
		check(ok100f != ok0f, "Flip combo did not flip to-orbit result: " + flip_name)
		check(f_lab != null and (f_lab.modulate.g > f_lab.modulate.r) == ok0f, "To-orbit green/red colour did not follow flip at 0 kg")
		# Toggle back via button to the default 100 t.
		if payload_btn != null:
			payload_btn.emit_signal("pressed")
		await _tick(1)
		check(is_equal_approx(b.get_payload_kg(), 100000.0), "Payload did not return to 100 t")
		check(f_lab != null and (f_lab.modulate.g > f_lab.modulate.r) == ok100f, "To-orbit colour did not return after toggling back")
	numbers["payload"] = {
		"dv2_100t": snappedf(float(ev100.get("dv2_ideal", 0.0)), 0.1),
		"dv2_0kg": snappedf(float(ev0.get("dv2_ideal", 0.0)), 0.1),
		"orbit_available_100t": snappedf(float(ev100.get("orbit_available", 0.0)), 0.1),
		"orbit_available_0kg": snappedf(float(ev0.get("orbit_available", 0.0)), 0.1),
		"orbit_required": snappedf(float(ev100.get("orbit_required", 0.0)), 0.1),
		"flip_combo": flip_name,
		"orbit_ok_100t_coastal": orbit_ok_100,
		"orbit_ok_0kg_coastal": orbit_ok_0,
	}
	print("R9 PAYLOAD coastal dv2 100t=%.1f 0kg=%.1f orbit 100t=%.0f 0kg=%.0f req=%.0f flip=%s" % [
		float(ev100.get("dv2_ideal", 0.0)), float(ev0.get("dv2_ideal", 0.0)),
		float(ev100.get("orbit_available", 0.0)), float(ev0.get("orbit_available", 0.0)),
		float(ev100.get("orbit_required", 0.0)), flip_name])
	section_results["4_payload"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers["payload"]}


# ---------------------------------------------------------------- 5. Trial

func _section_trial() -> void:
	var f_before := failures.size()
	_reset_all(false)
	EntitlementsScript.set_dev_full_game_unlocked(false)
	var main: Node = await _spawn_main()
	var gm = main.get_node("GameManager")
	var menu = main.get_node("UI/Menu")
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder

	# Exact 15 free / 25 locked part split.
	var free_actual: Array = []
	var locked_actual: Array = []
	for cat in PartCatalogScript.get_categories():
		for part in PartCatalogScript.get_parts(str(cat)):
			var pid := str((part as Dictionary).get("id", ""))
			if pid == "stainless":
				continue # R8 free default finish alias, not one of the 40 design IDs.
			if EntitlementsScript.is_part_unlocked(pid):
				free_actual.append(pid)
			else:
				locked_actual.append(pid)
	free_actual.sort()
	locked_actual.sort()
	var free_exp := FREE_EXPECTED.duplicate()
	var locked_exp := LOCKED_EXPECTED.duplicate()
	free_exp.sort()
	locked_exp.sort()
	check(free_actual == free_exp, "Trial free part split changed: " + str(free_actual))
	check(locked_actual == locked_exp, "Trial locked part split changed: " + str(locked_actual))
	check(free_actual.size() == 15 and locked_actual.size() == 25, "Trial split must be 15/25: %d/%d" % [free_actual.size(), locked_actual.size()])
	var palette_locked := 0
	var palette_free := 0
	for cat in SLOT_ORDER:
		for part in PartCatalogScript.get_parts(str(cat)):
			var pid := str((part as Dictionary).get("id", ""))
			var btn := b.find_child("PartButton_%s_%s" % [str(cat), pid], true, false) as Button
			check(btn != null, "Palette button missing %s/%s" % [str(cat), pid])
			if btn == null:
				continue
			var lbl := btn.get_node_or_null("TextPad/TextBox/Name") as Label
			if pid == "stainless":
				check(not btn.disabled and lbl != null and not lbl.text.contains("LOCKED"), "Default finish alias must stay free in trial")
				continue
			if EntitlementsScript.is_part_unlocked(pid):
				palette_free += 1
				check(not btn.disabled and not bool(btn.get_meta("locked", true)), "Free part disabled in palette: " + pid)
				check(lbl != null and not lbl.text.contains("LOCKED"), "Free part shows lock marker: " + pid)
			else:
				palette_locked += 1
				check(btn.disabled and bool(btn.get_meta("locked", false)), "Locked part not disabled/locked in palette: " + pid)
				check(lbl != null and lbl.text.contains("LOCKED"), "Locked part Name missing calm LOCKED marker: " + pid)
				check(not lbl.text.contains("!") if lbl != null else true, "Locked part marker must be calm")
	check(palette_free == 15 and palette_locked == 25, "Palette split must be 15/25: %d/%d" % [palette_free, palette_locked])

	# Build a free stack first, then refuse all 25 locked parts through the UI path.
	b.clear_stack(false)
	var lunar: RocketDesign = _find_preset("Lunar Scout")
	for cat in PHYSICAL_SLOTS:
		var pid := str(lunar.get_slot_id(str(cat)))
		check(b.place_part(str(cat), pid, false), "Trial free part refused: " + pid)
	check(b.place_part("livery", "arctic_white", false), "Trial free livery refused")
	b.refresh_stats()
	await _tick(1)
	var before_locked: Dictionary = b.get_current_design().to_dict()
	var refused := 0
	for cat in SLOT_ORDER:
		for part in PartCatalogScript.get_parts(str(cat)):
			var pid := str((part as Dictionary).get("id", ""))
			if EntitlementsScript.is_part_unlocked(pid):
				continue
			var btn := b.find_child("PartButton_%s_%s" % [str(cat), pid], true, false) as Button
			if btn != null:
				btn.emit_signal("pressed")
			var direct: bool = b.place_part(str(cat), pid, false)
			check(not direct, "place_part accepted locked part " + pid)
			check(str(b.get_current_design().get_slot_id(str(cat))) == str(before_locked.get(str(cat) + "_id")), "Locked part changed design slot: " + pid)
			var status_lbl := b.find_child("LblSavedStatus", true, false) as Label
			check(status_lbl != null and status_lbl.text.contains("Full game only") and _no_bang(status_lbl.text), "Locked refusal status missing/not calm for %s: %s" % [pid, status_lbl.text if status_lbl != null else "<null>"])
			refused += 1
	check(refused == 25, "Expected 25 refused locked parts, got %d" % refused)

	# Exact 108 trial combos, expressible through the builder slots.
	var free_lists: Array = []
	for cat in PHYSICAL_SLOTS:
		var ids: Array = []
		for part in PartCatalogScript.get_parts(str(cat)):
			var pid := str((part as Dictionary).get("id", ""))
			if EntitlementsScript.is_part_unlocked(pid):
				ids.append(pid)
		free_lists.append(ids)
	var trial_combos := {}
	var idx_counter := 0
	for a in (free_lists[0] as Array):
		for b2 in (free_lists[1] as Array):
			for c2 in (free_lists[2] as Array):
				for d in (free_lists[3] as Array):
					for e in (free_lists[4] as Array):
						for f in (free_lists[5] as Array):
							var ids6: Array = [a, b2, c2, d, e, f]
							# Exercise the real place_part path for each trial combo.
							var ok_all := true
							for i in 6:
								if not b.place_part(str(PHYSICAL_SLOTS[i]), str(ids6[i]), false):
									ok_all = false
							if ok_all:
								trial_combos[str(b.get_stack_ids())] = true
							idx_counter += 1
	check(idx_counter == 108, "Trial combos loop should be 108: %d" % idx_counter)
	check(trial_combos.size() == 108, "Trial buildable combos should be 108: %d" % trial_combos.size())
	check(b.is_stack_complete(), "Last trial combo must be complete")
	b.refresh_stats()
	await _tick(1)

	# Locked preset and locked saved rocket show calm Full game only and cannot launch.
	b.load_preset("Titan Ultra")
	await _tick(1)
	var status_lbl2 := b.find_child("LblSavedStatus", true, false) as Label
	var warn_lbl := b.find_child("LblWarnings", true, false) as Label
	check(status_lbl2 != null and status_lbl2.text.contains("Full game only") and _no_bang(status_lbl2.text), "Locked preset status not calm: " + (status_lbl2.text if status_lbl2 != null else "<null>"))
	check(warn_lbl != null and warn_lbl.text.to_lower().contains("locked") and warn_lbl.text.contains("Full game only") and _no_bang(warn_lbl.text), "Locked preset warning not calm: " + (warn_lbl.text if warn_lbl != null else "<null>"))
	var titan_btn := b.find_child("PresetButton_titan_ultra", true, false) as Button
	check(titan_btn != null and titan_btn.text.contains("LOCKED") and titan_btn.text.contains("Full game only"), "Locked preset button missing calm lock copy")
	b._on_use_pressed()
	await _tick(1)
	check(not b.visible, "Use closed state wrong for locked preset")
	check(str(gm.get_rocket_design().design_name) == "Titan Ultra", "Locked preset not applied")
	gm.select_mission("earth_coastal_01")
	var block_preset: String = str(gm.get_launch_block_reason())
	check(block_preset.contains("locked parts") and block_preset.contains("Full game only") and _no_bang(block_preset), "Locked preset launch block wrong: " + block_preset)
	check(not gm.can_launch_selected(), "Locked preset must not be launchable")
	check(not gm.start_mission(), "Locked preset started a mission")
	check(not gm.is_game_active, "Blocked locked preset activated flight")
	# Locked saved rocket.
	var titan_preset: RocketDesign = _find_preset("Titan Ultra")
	var locked_save: RocketDesign = RocketDesignScript.from_dict(titan_preset.to_dict())
	locked_save.design_name = "Trial Locked Save"
	check(SaveStoreScript.save_design(locked_save), "Could not save locked rocket fixture")
	b.open_builder()
	await _tick(1)
	check(b.load_saved_design("Trial Locked Save"), "Could not load locked saved rocket")
	await _tick(1)
	var status_lbl3 := b.find_child("LblSavedStatus", true, false) as Label
	check(status_lbl3 != null and status_lbl3.text.contains("Full game only") and _no_bang(status_lbl3.text), "Locked saved status not calm: " + (status_lbl3.text if status_lbl3 != null else "<null>"))
	check(warn_lbl != null and warn_lbl.text.to_lower().contains("locked") and warn_lbl.text.contains("Full game only"), "Locked saved warning missing calm copy")
	b._on_use_pressed()
	await _tick(1)
	gm.select_mission("earth_orbit_01")
	check(not gm.can_launch_selected() and str(gm.get_launch_block_reason()).contains("locked parts"), "Locked saved rocket must not launch")

	# Locked worlds and missions show their locked reason in trial.
	b.open_builder()
	await _tick(1)
	check(b.select_world("jupiter"), "Trial builder could not select locked world for inspection")
	await _tick(1)
	var caps: Dictionary = b.get_world_capabilities()
	check(bool((caps.get("jupiter", {}) as Dictionary).get("locked", false)), "Jupiter should be marked locked in trial")
	var jup_chip := b.find_child("WorldChip_jupiter", true, false) as Button
	check(jup_chip != null and jup_chip.text.contains("World locked"), "Locked world chip missing reason: " + (jup_chip.text if jup_chip != null else "<null>"))
	var wc := b.find_child("LblWorldCap", true, false) as Label
	check(wc != null and wc.text.contains("Full game only") and wc.text.contains("World locked"), "Locked world capability label missing reason: " + (wc.text if wc != null else "<null>"))
	b.select_world("earth")
	await _tick(1)
	var rows_earth: Array = b.get_mission_results()
	var express_row: Dictionary = {}
	for row in rows_earth:
		if str(row.get("id", "")) == "earth_express":
			express_row = row
	check(not express_row.is_empty(), "earth_express missing in builder mission list")
	check(bool(express_row.get("locked", false)), "earth_express should be trial-locked")
	check(str(express_row.get("display_reason", "")).contains("Full game only") and str(express_row.get("display_reason", "")).contains("mission locked"), "Locked mission display reason wrong: " + str(express_row.get("display_reason", "")))
	var ml := b.find_child("LblMissionList", true, false) as Label
	check(ml != null and ml.text.contains("✗ earth_express") and ml.text.contains("Full game only"), "Mission list missing locked mission row: " + (ml.text if ml != null else "<null>"))

	# Orbit Runner and Lunar Scout stay free and fly in trial.
	var runner: RocketDesign = _find_preset("Orbit Runner")
	var scout: RocketDesign = _find_preset("Lunar Scout")
	check(EntitlementsScript.is_design_unlocked(runner), "Orbit Runner must be free in trial")
	check(EntitlementsScript.is_design_unlocked(scout), "Lunar Scout must be free in trial")
	var runner_combo: Dictionary = RocketMathScript.combo_from_design(runner)
	check(RocketMathScript.orbit_ok(runner_combo, RocketMathScript.world_index("earth")), "Orbit Runner must still reach orbit in RocketMath")
	var leo_def: Dictionary = MissionDefsScript.get_def("leo_earth")
	check(RocketMathScript.evaluate_mission_combo(runner_combo, leo_def) == 0, "Orbit Runner must satisfy leo_earth mission evaluation")
	gm.set_rocket_design(runner)
	gm.select_mission("earth_orbit_01")
	check(str(gm.get_launch_block_reason()) == "" and str(gm.get_mission_block_reason()) == "", "Orbit Runner blocked in trial: %s / %s" % [str(gm.get_launch_block_reason()), str(gm.get_mission_block_reason())])
	check(gm.start_mission(), "Orbit Runner trial orbit mission failed to start")
	check(gm.is_game_active, "Orbit Runner trial mission did not activate")
	gm.return_to_menu()
	await _tick(2)
	gm.set_rocket_design(scout)
	gm.select_mission("moon_touchdown")
	check(str(gm.get_launch_block_reason()) == "" and str(gm.get_mission_block_reason()) == "", "Lunar Scout blocked in trial on moon_touchdown")
	check(gm.start_mission(), "Lunar Scout trial moon mission failed to start")
	gm.return_to_menu()
	await _tick(2)
	numbers["trial"] = {
		"free_parts": free_actual.size(),
		"locked_parts": locked_actual.size(),
		"locked_refused_ui": refused,
		"trial_combos": trial_combos.size(),
		"palette_locked": palette_locked,
		"orbit_runner_free": true,
		"orbit_runner_orbit_ok": true,
		"orbit_runner_leo_code": 0,
		"lunar_scout_free": true,
	}
	print("R9 TRIAL free=%d locked=%d refused=%d combos=%d orbit_runner_orbit=%s" % [free_actual.size(), locked_actual.size(), refused, trial_combos.size(), str(RocketMathScript.orbit_ok(runner_combo, 2))])
	section_results["5_trial"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers["trial"]}


# ---------------------------------------------------------------- 6. Save/load/restart

func _section_saves() -> void:
	var f_before := failures.size()
	# Trial save first, then carry over to full unlock.
	_reset_all(false)
	var main: Node = await _spawn_main()
	var menu = main.get_node("UI/Menu")
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder
	b.clear_stack(false)
	var trial_design_ids: Array = RocketMathScript.combo_ids_from_design(_find_preset("Lunar Scout"))
	for i in 6:
		check(b.place_part(str(PHYSICAL_SLOTS[i]), str(trial_design_ids[i]), false), "Trial carry part failed: " + str(trial_design_ids[i]))
	check(b.place_part("livery", "arctic_white", false), "Trial carry livery failed")
	b.set_stack_ids(trial_design_ids + ["arctic_white"], false)
	b.refresh_stats()
	await _tick(1)
	check(b.save_current_design("Trial Carry Rocket"), "Trial custom save failed")
	check(SaveStoreScript.get_selected_rocket_name() == "Trial Carry Rocket", "Save did not set selected rocket")
	# Now full unlock: save survives and loads with free+locked parts.
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.dev_unlock_all_nodes()
	_reset_keep_files_for_restart()
	var main2: Node = await _spawn_main()
	var menu2 = main2.get_node("UI/Menu")
	menu2._open_builder("title")
	await _tick(2)
	var b2 = menu2._builder
	check(b2.get_saved_design_names().has("Trial Carry Rocket"), "Trial save did not survive restart/full unlock: " + str(b2.get_saved_design_names()))
	check(b2.load_saved_design("Trial Carry Rocket"), "Trial Carry Rocket failed to load after carry-over")
	await _tick(1)
	check(b2.get_stack_ids() == trial_design_ids, "Trial carry design ids changed after reload")

	# Build a custom design through the builder, save it, restart, load it back.
	check(b2.load_preset("Lunar Scout"), "Could not load Lunar Scout preset")
	await _tick(1)
	check(b2.place_part("livery", "midnight", true), "Full unlock livery change failed")
	await _tick(1)
	var custom_design: RocketDesign = b2.get_current_design()
	check(str(custom_design.design_name) != "Lunar Scout" and str(custom_design.design_name).contains("Custom"), "Editing a preset must mark Custom: " + str(custom_design.design_name))
	var status_lbl := b2.find_child("LblSavedStatus", true, false) as Label
	check(status_lbl != null and status_lbl.text.contains("Edited preset") and status_lbl.text.contains("Custom"), "Edited preset status missing Custom: " + (status_lbl.text if status_lbl != null else "<null>"))
	b2.load_preset("Lunar Scout")
	await _tick(1)
	b2.place_part("livery", "midnight", true)
	await _tick(1)
	var custom_ids: Array = b2.get_stack_ids()
	check(b2.save_current_design("R9 Custom Scout"), "Custom save failed")
	await _tick(1)
	check(FileAccess.file_exists("user://save.cfg") and FileAccess.file_exists("user://rockets.cfg"), "Save files missing after custom save")
	check(SaveStoreScript.saved_designs().size() >= 2, "SaveStore saved designs missing custom entries")
	check(b2.get_saved_design_names().has("R9 Custom Scout"), "Builder saved list missing custom design")
	var saved_btn := b2.find_child("SavedButton_r9_custom_scout", true, false) as Button
	check(saved_btn != null, "SavedButton for custom design missing from preset list")
	check(RocketDesignScript.load_saved_designs().any(func(d): return str(d.design_name) == "R9 Custom Scout"), "Old rockets.cfg reader does not see custom design")

	# Preset protection: saving with a preset name never overwrites the preset.
	var preset_before := _find_preset("Lunar Scout").to_dict()
	b2.load_preset("Lunar Scout")
	await _tick(1)
	b2.place_part("nose", "capsule_nose", true)
	await _tick(1)
	check(b2.save_current_design("Lunar Scout"), "Saving with preset name should succeed under a custom name")
	await _tick(1)
	var saved_names: Array = b2.get_saved_design_names()
	check(not saved_names.has("Lunar Scout"), "A saved design overwrote the preset name: " + str(saved_names))
	check(str(b2.get_current_design().design_name) != "Lunar Scout" and str(b2.get_current_design().design_name).contains("Lunar Scout"), "Preset-name save was not renamed to a custom name: " + str(b2.get_current_design().design_name))
	check(_find_preset("Lunar Scout").to_dict() == preset_before, "Lunar Scout preset was modified after saving")
	var cfg := ConfigFile.new()
	cfg.load("user://rockets.cfg")
	var cfg_designs: Array = cfg.get_section_keys("designs") if cfg.has_section("designs") else []
	check(not cfg_designs.has("Lunar Scout"), "rockets.cfg contains a preset name key")
	for p in RocketDesignScript.presets():
		check(not saved_names.has(str(p.design_name)), "Saved list contains preset name " + str(p.design_name))

	# Save.cfg raw custom design + old rockets.cfg design still load.
	var new_custom := RocketDesignScript.from_dict(_find_preset("Coastal Standard").to_dict())
	new_custom.design_name = "R9 Coastal Livery"
	new_custom.livery_id = "solar_flare"
	check(SaveStoreScript.save_design(new_custom), "Could not save Coastal custom fixture")
	var legacy := RocketDesignScript.from_dict(_find_preset("Lunar Scout").to_dict())
	legacy.design_name = "Legacy cfg Scout"
	legacy.livery_id = "gilded"
	# Write only to the old rockets.cfg path (no save.cfg entry).
	check(RocketDesignScript.save_design(legacy), "Could not write old rockets.cfg fixture")
	SaveStoreScript.reload_data()
	# Unknown part ids in an old/custom design are skipped calmly.
	var data: Dictionary = SaveStoreScript.get_data().duplicate(true)
	var raw_designs: Dictionary = data.get("designs", {}) if data.get("designs", {}) is Dictionary else {}
	var ghost := RocketDesignScript.from_dict(_find_preset("Coastal Standard").to_dict()).to_dict()
	ghost["design_name"] = "Legacy Ghost"
	ghost["booster_tank_id"] = "ghost_tank"
	ghost["ship_engine_id"] = "ghost_engine"
	raw_designs["Legacy Ghost"] = ghost
	data["designs"] = raw_designs
	check(SaveStoreScript.save_data(data), "Could not write unknown-part fixture")
	SaveStoreScript.reload_data()

	# Restart: free the main scene, reload saved data and open a new builder.
	main2.queue_free()
	await _physics_tick(2)
	await _tick(2)
	_main = null
	SaveStoreScript.reload_data()
	var main3: Node = await _spawn_main()
	var menu3 = main3.get_node("UI/Menu")
	menu3._open_builder("title")
	await _tick(2)
	var b3 = menu3._builder
	var names3: Array = b3.get_saved_design_names()
	check(names3.has("Trial Carry Rocket") and names3.has("R9 Custom Scout") and names3.has("Legacy cfg Scout") and names3.has("Legacy Ghost"), "Saved designs did not survive restart: " + str(names3))
	check(b3.load_saved_design("R9 Custom Scout"), "Restart load failed for R9 Custom Scout")
	await _tick(1)
	check(b3.get_stack_ids() == custom_ids, "Restart custom design ids mismatch")
	check(str(b3.get_current_design().livery_id) == "midnight", "Restart custom design livery mismatch")
	check(RocketDesignScript.load_saved_designs().any(func(d): return str(d.design_name) == "R9 Custom Scout"), "rockets.cfg mirror missing R9 Custom Scout")
	# Apply the reloaded custom rocket through Use and confirm GameManager gets it.
	b3._on_use_pressed()
	await _tick(1)
	var gm3 = main3.get_node("GameManager")
	check(not b3.visible, "Use did not close builder after restart")
	check(str(gm3.get_rocket_design().design_name) == "R9 Custom Scout" and RocketMathScript.combo_ids_from_design(gm3.get_rocket_design()) == custom_ids, "Use did not apply reloaded custom rocket")
	# Old rockets.cfg design still loads.
	b3.open_builder()
	await _tick(1)
	check(b3.load_saved_design("Legacy cfg Scout"), "Old rockets.cfg design did not load")
	await _tick(1)
	check(str(b3.get_current_design().design_name) == "Legacy cfg Scout" and str(b3.get_current_design().livery_id) == "gilded", "Old rockets.cfg design content wrong")
	# Unknown part id skipped calmly: unknown slots cleared, missing reported, cannot save/use.
	check(b3.load_saved_design("Legacy Ghost"), "Legacy Ghost did not load")
	await _tick(1)
	check(str(b3.get_current_design().get_slot_id("booster_tank")) == "", "Unknown booster tank id was not cleared")
	check(str(b3.get_current_design().get_slot_id("ship_engine")) == "", "Unknown ship engine id was not cleared")
	check(b3.unknown_slots().is_empty(), "Unknown slots still present after sanitize")
	check(b3.missing_slots().has("booster_tank") and b3.missing_slots().has("ship_engine"), "Unknown parts were not reported as missing slots")
	var ghost_status := b3.find_child("LblSavedStatus", true, false) as Label
	check(ghost_status != null and ghost_status.text.to_lower().contains("unknown") and ghost_status.text.to_lower().contains("skipped") and _no_bang(ghost_status.text), "Unknown part skipped status missing/not calm: " + (ghost_status.text if ghost_status != null else "<null>"))
	var ghost_warn := b3.find_child("LblWarnings", true, false) as Label
	check(ghost_warn != null and ghost_warn.text.to_lower().contains("incomplete") and _no_bang(ghost_warn.text), "Unknown part warning not calm: " + (ghost_warn.text if ghost_warn != null else "<null>"))
	var names_before: Array = b3.get_saved_design_names()
	check(not b3.save_current_design("Legacy Ghost"), "Incomplete sanitized design must not save")
	check(b3.get_saved_design_names() == names_before, "Sanitized incomplete save changed saved list")
	# Design with no warning "!" anywhere on locked/unknown copy.
	check(_no_bang(ghost_status.text if ghost_status != null else ""), "Unknown status has exclamation")
	numbers["saves"] = {
		"saved_names": names3,
		"custom_ids": custom_ids,
		"preset_protected": _find_preset("Lunar Scout").to_dict() == preset_before,
		"unknown_skipped": true,
		"restart_loaded": true,
		"trial_full_carry_over": true,
	}
	print("R9 SAVES names=%s custom=%s" % [str(names3), str(custom_ids)])
	section_results["6_saves"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers["saves"]}


func _reset_keep_files_for_restart() -> void:
	# Keep save.cfg / rockets.cfg on disk, but reset caches/service flags.
	SaveStoreScript.reload_data()
	StoreServiceScript.set_in_flight(false)


# ---------------------------------------------------------------- 7. Esc + typing

func _section_esc_typing() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var main: Node = await _spawn_main()
	var gm = main.get_node("GameManager")
	var menu = main.get_node("UI/Menu")
	menu.show_title(true)
	await _tick(2)
	# Entry from Title: palette closes first, then builder returns to Title.
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder
	check(b != null and b.visible, "Builder did not open from title")
	b.open_slot_palette("nose")
	await _tick(1)
	check(b.is_palette_open() and b.get_active_slot() == "nose", "Palette did not open for Esc test")
	await _send_key(KEY_ESCAPE)
	check(not b.is_palette_open(), "First Esc from title builder did not close palette")
	check(b.visible, "First Esc closed the builder instead of just the palette")
	await _send_key(KEY_ESCAPE)
	check(not b.visible, "Second Esc from title builder did not close builder")
	check(menu.get_node("TitleScreen").visible, "Esc from title builder did not return to Title")
	check(not menu._mission_control.visible, "Esc from title builder opened Mission Control")
	check(str(menu._builder_return_screen) == "title", "Builder return screen memory wrong for title")
	# Typing in the name field never triggers flight shortcuts or closes the builder.
	menu._open_builder("title")
	await _tick(2)
	var line := b.find_child("LineEditDesignName", true, false) as LineEdit
	check(line != null, "Builder name LineEdit missing")
	if line != null:
		line.grab_focus()
		await _tick(1)
		check(gm._text_input_focused(), "GameManager did not detect name field focus")
		var before_text := line.text
		await _send_key(KEY_R, "r".unicode_at(0))
		check(line.text.length() == before_text.length() + 1, "Typing R in name field did not insert text")
		check(not gm.is_game_active, "Typing R in name field started a mission")
		check(b.visible, "Typing R in name field closed the builder")
		await _send_key(KEY_ENTER)
		check(not gm.is_game_active, "Enter in name field started a mission")
		check(b.visible, "Enter in name field closed the builder")
		line.release_focus()
		await _tick(1)
	b.close_builder()
	await _tick(2)
	check(not b.visible and menu.get_node("TitleScreen").visible, "Builder did not close after typing test")
	# Entry from Mission Control: palette first, then exact return to Mission Control.
	menu._open_mission_control()
	await _tick(2)
	check(menu._mission_control.visible, "Mission Control did not open")
	menu._open_builder("mission_control")
	await _tick(2)
	check(b.visible, "Builder did not open from Mission Control")
	b.open_slot_palette("booster_tank")
	await _tick(1)
	check(b.is_palette_open(), "Palette did not open from Mission Control builder")
	await _send_key(KEY_ESCAPE)
	check(not b.is_palette_open(), "First Esc from Mission Control builder did not close palette")
	check(b.visible, "First Esc from Mission Control closed builder instead of palette")
	await _send_key(KEY_ESCAPE)
	check(not b.visible, "Second Esc from Mission Control builder did not close builder")
	check(menu._mission_control.visible, "Esc from Mission Control builder did not return to Mission Control")
	check(not menu.get_node("TitleScreen").visible, "Esc from Mission Control builder returned to Title instead")
	check(str(menu._builder_return_screen) == "mission_control", "Builder return screen memory wrong for Mission Control")
	# One Esc path: handle_escape consumes exactly one step.
	menu._open_builder("mission_control")
	await _tick(2)
	b.open_slot_palette("fins")
	await _tick(1)
	check(menu.handle_escape(), "handle_escape did not consume palette Esc")
	check(not b.is_palette_open() and b.visible, "handle_escape palette-first failed")
	check(menu.handle_escape(), "handle_escape did not consume builder Esc")
	check(not b.visible and menu._mission_control.visible, "handle_escape builder close/return failed")
	numbers["esc"] = {"title_palette_first": true, "mission_control_palette_first": true, "typing_safe": true, "exact_return_title": true, "exact_return_mission_control": true}
	print("R9 ESC title+mission_control palette-first exact-return typing-safe")
	section_results["7_esc_typing"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers["esc"]}


# ---------------------------------------------------------------- 8. Layout

func _font_width(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	var fs: int = int(label.get_theme_font_size("font_size"))
	if font == null or label.text == "":
		return 0.0
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _section_layout() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var main: Node = await _spawn_main()
	var menu = main.get_node("UI/Menu")
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder
	b.set_anchors_preset(Control.PRESET_TOP_LEFT)
	b.position = Vector2.ZERO
	var layout_report: Array = []
	for target in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		b.size = target
		await _tick(2)
		b._apply_layout()
		await _tick(2)
		check(b.size.is_equal_approx(target), "Builder did not take target size %s: %s" % [str(target), str(b.size)])
		var compact_expected: bool = target.x <= 1100.0 or target.y <= 520.0
		check(b.is_compact_layout() == compact_expected, "Compact mode wrong at %s: %s" % [str(target), str(b.is_compact_layout())])
		# Open the palette so its controls are in the visible tree for target checks.
		b.open_slot_palette("booster_engine")
		await _tick(2)
		b._apply_layout()
		await _tick(2)
		var view := Rect2(Vector2.ZERO, target)
		var r21 = b.r21_builder
		check(r21 != null and r21.is_visible_in_tree(), "R21 Builder chrome missing at %s" % str(target))
		if r21 == null:
			continue
		var rail_panel := r21.rail as Control
		var sheet_panel := r21.sheet as Control
		var telemetry_panel := r21.telemetry_panel as Control
		var palette: Rect2 = sheet_panel.get_global_rect()
		var stack: Rect2 = rail_panel.get_global_rect()
		var stats: Rect2 = telemetry_panel.get_global_rect()
		check(rail_panel.visible and rail_panel.size.x == (156.0 if compact_expected else 220.0) and rail_panel.size.y > 0.0, "Rail zone wrong at %s: %s" % [str(target), str(stack)])
		check(sheet_panel.is_visible_in_tree() and sheet_panel.size.x == (224.0 if compact_expected else 288.0) and sheet_panel.size.y > 0.0, "Part sheet zone wrong at %s: %s" % [str(target), str(palette)])
		check(telemetry_panel.visible and telemetry_panel.size.x == (238.0 if compact_expected else 320.0) and telemetry_panel.size.y > 0.0, "Telemetry zone wrong at %s: %s" % [str(target), str(stats)])
		for pair in [["sheet", palette], ["rail", stack], ["telemetry", stats]]:
			var r: Rect2 = pair[1]
			check(view.grow(1.0).encloses(r), "%s zone outside %s: %s" % [str(pair[0]), str(target), str(r)])
		check(not _overlap(palette, stack), "Sheet overlaps rail at " + str(target))
		check(not _overlap(palette, stats), "Sheet overlaps telemetry at " + str(target))
		check(not _overlap(stack, stats), "Rail overlaps telemetry at " + str(target))
		check(palette.position.x >= stack.end.x - 1.0 and palette.end.x <= stats.position.x + 1.0, "Sheet must sit between rail and telemetry at " + str(target))
		check(r21.preview_host.get_global_rect().position.x >= stack.end.x - 1.0 and r21.preview_host.get_global_rect().end.x <= stats.position.x + 1.0, "Preview must sit between rail and telemetry at " + str(target))
		# Touch targets: every visible R21 control has >= 44 px minimum and actual size.
		var buttons_checked := 0
		var min_target_seen := 999.0
		for btn in r21.find_children("*", "Button", true, false):
			var c := btn as Button
			if c == null or not c.is_visible_in_tree():
				continue
			buttons_checked += 1
			min_target_seen = minf(min_target_seen, minf(c.custom_minimum_size.x, c.custom_minimum_size.y))
			check(c.custom_minimum_size.x >= 44.0 - 0.01 and c.custom_minimum_size.y >= 44.0 - 0.01, "Button %s minimum under 44 px at %s: %s" % [str(c.name), str(target), str(c.custom_minimum_size)])
			check(c.size.x >= 44.0 - 0.01 and c.size.y >= 44.0 - 0.01, "Button %s actual size under 44 px at %s: %s" % [str(c.name), str(target), str(c.size)])
		check(buttons_checked >= 18, "Too few visible R21 buttons checked at %s: %d" % [str(target), buttons_checked])
		# Telemetry text fits without horizontal clipping and labels stay inside the telemetry panel.
		var max_overflow := 0.0
		var labels_checked := 0
		if telemetry_panel != null:
			for lbl_node in telemetry_panel.find_children("*", "Label", true, false):
				var lbl := lbl_node as Label
				if lbl == null or not lbl.is_visible_in_tree():
					continue
				labels_checked += 1
				var lr := lbl.get_global_rect()
				check(lr.position.x >= stats.position.x - 1.0 and lr.end.x <= stats.end.x + 1.0, "Telemetry label %s outside panel horizontally at %s: %s vs %s" % [str(lbl.name), str(target), str(lr), str(stats)])
				check(lbl.get_combined_minimum_size().x <= (stats.size.x - 8.0) + 1.0, "Telemetry label %s min width exceeds telemetry width at %s: %s vs %s" % [str(lbl.name), str(target), str(lbl.get_combined_minimum_size()), str(stats.size)])
				if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF:
					var w := _font_width(lbl)
					var over := w - lbl.size.x
					max_overflow = maxf(max_overflow, over)
					check(over <= 1.0, "Telemetry label %s text overflows at %s: text %.1f > width %.1f ('%s')" % [str(lbl.name), str(target), w, lbl.size.x, lbl.text])
				else:
					check(lbl.get_combined_minimum_size().y <= lbl.size.y + 2.0, "Telemetry label %s height clips wrapped text at %s: min %s size %s" % [str(lbl.name), str(target), str(lbl.get_combined_minimum_size()), str(lbl.size)])
			check(labels_checked >= 9, "Too few telemetry labels checked at %s: %d" % [str(target), labels_checked])
		layout_report.append({
			"size": [int(target.x), int(target.y)],
			"compact": b.is_compact_layout(),
			"palette": [snappedf(palette.position.x, 0.1), snappedf(palette.position.y, 0.1), snappedf(palette.size.x, 0.1), snappedf(palette.size.y, 0.1)],
			"stack": [snappedf(stack.position.x, 0.1), snappedf(stack.position.y, 0.1), snappedf(stack.size.x, 0.1), snappedf(stack.size.y, 0.1)],
			"stats": [snappedf(stats.position.x, 0.1), snappedf(stats.position.y, 0.1), snappedf(stats.size.x, 0.1), snappedf(stats.size.y, 0.1)],
			"buttons_checked": buttons_checked,
			"min_button_target": min_target_seen,
			"labels_checked": labels_checked,
			"max_text_overflow": snappedf(max_overflow, 0.01),
			"builder_min": [snappedf(b.get_combined_minimum_size().x, 0.1), snappedf(b.get_combined_minimum_size().y, 0.1)],
		})
		print("R9 LAYOUT %s compact=%s zones p=%s s=%s st=%s buttons=%d min_target=%.0f labels=%d overflow=%.2f" % [
			str(target), str(b.is_compact_layout()), str(palette), str(stack), str(stats), buttons_checked, min_target_seen, labels_checked, max_overflow])
	b.close_palette()
	numbers["layout"] = layout_report
	section_results["8_layout"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": layout_report}


# ---------------------------------------------------------------- 9. Flight smoke

func _section_flight_smoke() -> void:
	var f_before := failures.size()
	_reset_all(true)
	var main: Node = await _spawn_main()
	var gm = main.get_node("GameManager")
	var sm = main.get_node("StagingManager")
	var menu = main.get_node("UI/Menu")
	menu._open_builder("title")
	await _tick(2)
	var b = menu._builder
	# Build a custom design from the slot palette: Coastal Standard stack with
	# the midnight livery (built through place_part, saved and applied in Use).
	b.clear_stack(false)
	var base: RocketDesign = _find_preset("Coastal Standard")
	var custom_ids: Array = []
	for cat in PHYSICAL_SLOTS:
		var pid := str(base.get_slot_id(str(cat)))
		custom_ids.append(pid)
		check(b.place_part(str(cat), pid, false), "Flight custom part refused: " + pid)
	check(b.place_part("livery", "midnight", false), "Flight custom livery refused")
	b.refresh_stats()
	await _tick(1)
	check(b.is_stack_complete(), "Flight custom design must be complete")
	check(b.save_current_design("Round9 Coastal Custom"), "Flight custom design save failed")
	await _tick(1)
	b._on_use_pressed()
	await _tick(1)
	check(not b.visible, "Use did not close builder for flight smoke")
	var design: RocketDesign = gm.get_rocket_design()
	check(str(design.design_name) == "Round9 Coastal Custom", "GameManager did not receive custom design")
	check(RocketMathScript.combo_ids_from_design(design) == custom_ids, "Flight custom design ids mismatch")
	check(str(design.livery_id) == "midnight", "Flight custom design livery mismatch")
	var combo: Dictionary = RocketMathScript.combo_from_design(design)
	check(bool(combo.get("valid", false)), "Flight custom combo invalid")
	check(gm.select_mission("earth_coastal_01"), "Could not select earth_coastal_01 for flight smoke")
	check(str(gm.get_launch_block_reason()) == "", "Custom flight rocket blocked at base launch guard: " + str(gm.get_launch_block_reason()))
	check(str(gm.get_mission_block_reason()) == "", "Custom flight rocket cannot complete earth_coastal_01: " + str(gm.get_mission_block_reason()))
	var leo_def: Dictionary = MissionDefsScript.get_def("earth_coastal_01")
	check(MissionDefsScript.evaluate_design(design, leo_def) == 0, "Custom design mission evaluation not OK")
	check(gm.start_mission(), "Custom design launch failed")
	await _physics_tick(1)
	var stack = gm.current_stack
	check(is_instance_valid(stack), "No stack after custom launch")
	if not is_instance_valid(stack):
		section_results["9_flight"] = {"pass": false, "checks": checks_run, "numbers": {}}
		return
	# Stack uses real parts/numbers from the selected design row and sits on the pad.
	check(is_equal_approx(stack.dry_mass, float(combo.m_db) + float(combo.m_ds)), "Stack dry mass not RocketMath row")
	check(is_equal_approx(stack.propellant_mass, float(combo.m_pb) + float(combo.m_ps)), "Stack propellant not RocketMath row")
	check(is_equal_approx(stack.max_thrust, float(combo.Tb)), "Stack thrust not RocketMath row")
	check(is_equal_approx(stack.max_propellant, float(combo.m_pb) + float(combo.m_ps)), "Stack max propellant not RocketMath row")
	check(stack.position.is_equal_approx(Vector3(0.0, 5.0, 0.0)), "Stack pad placement wrong: " + str(stack.position))
	check(stack.design_ref != null and str(stack.design_ref.design_name) == "Round9 Coastal Custom", "Stack design_ref missing custom design")
	check(stack.design_livery_id == "midnight" and stack.design_nose_id == str(design.nose_id) and stack.design_fins_id == str(design.fins_id), "Stack visuals not wired to design parts")
	check(str(stack.get_meta("engine_id", "")) == str(custom_ids[0]), "Stack booster engine_id meta mismatch")
	check(stack.engine_sockets.size() > 0 and stack.engine_pivots.size() == stack.engine_sockets.size(), "Stack per-engine plume rig missing")
	check(is_equal_approx(float(stack.geometry_booster_height), design.booster_height_m()), "Stack booster height geometry mismatch")
	check(is_equal_approx(float(stack.geometry_ship_height), design.ship_height_m()), "Stack ship height geometry mismatch")
	check(is_equal_approx(float(stack.geometry_ship_dry_mass), float(combo.m_ds)), "Stack ship dry geometry mismatch")
	check(is_equal_approx(float(stack.geometry_booster_tank_max), float(combo.m_pb)), "Stack booster tank geometry mismatch")
	check(is_equal_approx(float(stack.geometry_ship_tank_max), float(combo.m_ps)), "Stack ship tank geometry mismatch")
	check(sm.rocket_design == design, "StagingManager design not wired")
	check(is_equal_approx(sm._booster_tank_capacity(), float(combo.m_pb)), "Staging booster tank not RocketMath row")
	check(is_equal_approx(sm._ship_tank_capacity(), float(combo.m_ps)), "Staging ship tank not RocketMath row")
	check(is_equal_approx(sm._booster_engine_isp(), float(combo.Ib)), "Staging booster Isp not RocketMath row")
	check(is_equal_approx(sm._ship_engine_isp(), float(combo.Is)), "Staging ship Isp not RocketMath row")
	# Fly the full mission headless and capture the staging events.
	var staging_hits: Array = [0]
	var concluded: Array = [false, {}]
	sm.staging_occurred.connect(func(_booster, _ship) -> void: staging_hits[0] += 1)
	sm.mission_concluded.connect(func(full_success: bool, results: Dictionary) -> void:
		concluded[0] = full_success
		concluded[1] = results.duplicate(true))
	var staged_info: Dictionary = {}
	var frames := 0
	var max_frames := 30000
	while sm.current_state != StagingManagerScript.MissionState.MISSION_COMPLETE and frames < max_frames:
		await physics_frame
		frames += 1
		if staged_info.is_empty() and is_instance_valid(gm.current_booster) and is_instance_valid(gm.current_ship):
			var bnode = gm.current_booster
			var snode = gm.current_ship
			staged_info = {
				"staging_altitude": float(sm.last_staging_altitude),
				"staging_speed": float(sm.last_staging_speed),
				"staging_time": float(sm.last_staging_time),
				"booster_dry": float(bnode.dry_mass),
				"booster_propellant": float(bnode.propellant_mass),
				"booster_max_propellant": float(bnode.max_propellant),
				"booster_thrust": float(bnode.max_thrust),
				"booster_isp": float(bnode.specific_impulse),
				"ship_dry": float(snode.dry_mass),
				"ship_propellant": float(snode.propellant_mass),
				"ship_max_propellant": float(snode.max_propellant),
				"ship_thrust": float(snode.max_thrust),
				"ship_isp": float(snode.specific_impulse),
				"booster_engine": str(bnode.get_meta("engine_id", "")),
				"ship_engine": str(snode.get_meta("engine_id", "")),
				"booster_sockets": bnode.engine_sockets.size(),
				"ship_sockets": snode.engine_sockets.size(),
				"booster_livery": str(bnode.design_livery_id),
				"ship_livery": str(snode.design_livery_id),
				"booster_nose": str(bnode.design_nose_id),
				"booster_fins": str(bnode.design_fins_id),
				"ship_nose": str(snode.design_nose_id),
				"booster_legs": bnode.legs_visual != null,
				"booster_height": float(bnode.geometry_booster_height),
				"ship_height": float(snode.geometry_ship_height),
			}
	var complete: bool = sm.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE
	var booster_result := str(gm.current_booster.recovery_result) if is_instance_valid(gm.current_booster) else ""
	var ship_result := str(gm.current_ship.recovery_result) if is_instance_valid(gm.current_ship) else ""
	check(complete, "Custom flight did not conclude within %d frames (state=%d)" % [max_frames, int(sm.current_state)])
	check(staging_hits[0] == 1, "Expected exactly one staging event, got %d" % staging_hits[0])
	check(not staged_info.is_empty(), "Staging nodes were never observed")
	if not staged_info.is_empty():
		var si := staged_info
		check(float(si["staging_altitude"]) >= 30000.0 - 5.0, "Staged below planned altitude: %.1f" % float(si["staging_altitude"]))
		check(float(si["staging_speed"]) >= 900.0 - 2.0, "Staged below planned speed: %.1f" % float(si["staging_speed"]))
		near(float(si["booster_dry"]), float(combo.m_db), 0.01, "Booster dry mass vs design")
		near(float(si["ship_dry"]), float(combo.m_ds), 0.01, "Ship dry mass vs design")
		near(float(si["booster_max_propellant"]), float(combo.m_pb), 0.01, "Booster tank cap vs design")
		near(float(si["ship_max_propellant"]), float(combo.m_ps), 0.01, "Ship tank cap vs design")
		near(float(si["booster_thrust"]), float(combo.Tb), 0.01, "Booster thrust vs design")
		near(float(si["ship_thrust"]), float(combo.Ts), 0.01, "Ship thrust vs design")
		near(float(si["booster_isp"]), float(combo.Ib), 0.001, "Booster Isp vs design")
		near(float(si["ship_isp"]), float(combo.Is), 0.001, "Ship Isp vs design")
		check(float(si["booster_propellant"]) >= 0.05 * float(combo.m_pb) - 50.0, "Booster separation left less than 5%% reserve: %.1f" % float(si["booster_propellant"]))
		check(str(si["booster_engine"]) == str(custom_ids[0]), "Booster engine meta mismatch: " + str(si["booster_engine"]))
		check(str(si["ship_engine"]) == str(custom_ids[2]), "Ship engine meta mismatch: " + str(si["ship_engine"]))
		check(int(si["booster_sockets"]) > 0 and int(si["ship_sockets"]) > 0, "Per-engine sockets missing after staging")
		check(str(si["booster_livery"]) == "midnight" and str(si["ship_livery"]) == "midnight", "Staging visuals lost livery")
		check(str(si["booster_nose"]) == str(design.nose_id) and str(si["booster_fins"]) == str(design.fins_id), "Booster nose/fins not from design")
		check(str(si["ship_nose"]) == str(design.nose_id), "Ship nose not from design")
		check(bool(si["booster_legs"]), "Booster landing legs visual missing")
		near(float(si["booster_height"]), design.booster_height_m(), 0.01, "Booster geometry height vs design")
		near(float(si["ship_height"]), design.ship_height_m(), 0.01, "Ship geometry height vs design")
	check(booster_result == "SAFE_TOUCHDOWN", "Custom flight booster result: " + booster_result)
	check(ship_result == "SAFE_TOUCHDOWN", "Custom flight ship result: " + ship_result)
	check(concluded[0] and bool((concluded[1] as Dictionary).get("full_success", false)), "Custom flight did not report full success: " + str(concluded[1]))
	numbers["flight_smoke"] = {
		"design": "Round9 Coastal Custom",
		"ids": custom_ids,
		"livery": "midnight",
		"mission": "earth_coastal_01",
		"frames": frames,
		"elapsed_s": snappedf(float(sm.mission_elapsed_time), 0.1),
		"complete": complete,
		"full_success": concluded[0],
		"booster_result": booster_result,
		"ship_result": ship_result,
		"staging_events": staging_hits[0],
		"staged": staged_info,
		"expected": {
			"booster_dry": float(combo.m_db), "ship_dry": float(combo.m_ds),
			"booster_tank": float(combo.m_pb), "ship_tank": float(combo.m_ps),
			"booster_thrust": float(combo.Tb), "ship_thrust": float(combo.Ts),
			"booster_isp": float(combo.Ib), "ship_isp": float(combo.Is),
		},
	}
	print("R9 FLIGHT custom=%s mission=earth_coastal_01 frames=%d full_success=%s booster=%s ship=%s staged=%.0fm@%.0fm/s events=%d" % [
		"Round9 Coastal Custom", frames, str(concluded[0]), booster_result, ship_result,
		float(staged_info.get("staging_altitude", 0.0)), float(staged_info.get("staging_speed", 0.0)), staging_hits[0]])
	section_results["9_flight"] = {"pass": failures.size() == f_before, "checks": checks_run, "numbers": numbers["flight_smoke"]}


# ---------------------------------------------------------------- results + run

func _write_results() -> void:
	var results := {
		"round": 9,
		"pass": failures.is_empty(),
		"checks_run": checks_run,
		"failures": failures,
		"sections": section_results,
		"numbers": numbers,
		"files": [
			"scripts/rocket_design.gd",
			"scripts/rocket_math.gd",
			"scripts/save_store.gd",
			"scripts/rocket_builder.gd",
			"scripts/game_manager.gd",
			"scripts/staging_manager.gd",
			"scripts/menu_controller.gd",
			"scripts/hud_controller.gd",
			"tests/round9_builder_checks.gd",
			"docs/round9_results.json",
			"docs/AGENT_BOARD.md",
			"docs/ROUND_STATE.md",
			"docs/FINAL_VERIFICATION.md",
			"docs/WORK_STATUS.md",
			"README.md",
		],
		"unverified": [
			"Real touch feel and physical target comfort on iPhone 17",
			"Real 3D preview look and frame rate on iPhone 17 and Intel Air",
			"FPS stays unmeasured (no GPU screenshots this round)",
			"Real StoreKit/TestFlight/App Store Connect behaviour (unchanged from Round 8)",
			"Full 42,000-combo UI refresh frame pacing on device hardware (only slot API/expressibility and RocketMath evaluate timing are measured headless)",
		],
		"notes": [
			"All numbers come from RocketMath/ComboTable rows; no part stats, math values, MissionDefs numbers, physics/orbit code, audio, R6 visual tuning or R7 design tokens were changed.",
			"Menu compatibility and RocketDesign.validate() delegate to RocketMath/ComboTable; Launch buttons add the MissionDefs capability block while programmatic flight checks keep the shared TWR guard.",
			"Flight smoke: a custom design built through the builder place_part/save/use path flies a full headless earth_coastal_01 mission with real staging events and 5% booster reserve.",
		],
	}
	var fh := FileAccess.open("res://docs/round9_results.json", FileAccess.WRITE)
	if fh != null:
		fh.store_string(JSON.stringify(results, "  ") + "\n")
		fh.close()


func run() -> void:
	_backup_user_files()
	await _section_stack_edit()
	await _section_numbers()
	await _section_world_strip_missions()
	await _section_payload()
	await _section_trial()
	await _section_saves()
	await _section_esc_typing()
	await _section_layout()
	await _section_flight_smoke()
	await _free_main()
	_write_results()
	_restore_user_files()
	var passed_sections := 0
	for key in section_results.keys():
		if bool((section_results[key] as Dictionary).get("pass", false)):
			passed_sections += 1
	print("ROUND9_BUILDER_CHECKS %s sections=%d/%d checks=%d failures=%s" % ["PASS" if failures.is_empty() else "FAIL", passed_sections, section_results.size(), checks_run, str(failures)])
	quit(0 if failures.is_empty() else 1)
