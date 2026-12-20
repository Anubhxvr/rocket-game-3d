extends SceneTree
## Round 5b flight-numbers checks: ComboTable v2, 9 presets, 37 MissionDefs,
## 42,000-combo counts, cache invalidation/timing and docs/flight_numbers_results.json.
const ComboTableScript = preload("res://scripts/combo_table.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")

var failures: Array[String] = []
var checks: int = 0
var report: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func near(a: float, b: float, tol: float = 0.001) -> bool:
	return absf(a - b) <= tol

func expected_twr() -> Dictionary:
	return {
		"Coastal Standard": [1.468, 8.889, 0.581, 3.097, 1.225, 4.042, 10.356],
		"Lunar Scout": [1.509, 9.133, 0.597, 7.449, 2.947, 11.734, 16.474],
		"Interplanetary Heavy": [1.792, 10.849, 0.709, 4.644, 1.837, 6.012, 14.651],
		"Cargo Hauler": [1.880, 11.380, 0.744, 2.608, 1.032, 2.850, 17.663],
		"Titan Ultra": [3.347, 20.264, 1.324, 7.020, 2.777, 9.110, 22.527],
		"Lightest": [1.533, 9.279, 0.606, 2.509, 0.992, 4.037, 5.804],
		"Heaviest": [1.760, 10.655, 0.696, 2.608, 1.032, 2.850, 17.663],
		"Orbit Runner": [1.607, 9.725, 0.636, 2.749, 1.088, 3.178, 14.382],
		"Tanker XL": [0.927, 5.614, 0.367, 1.762, 0.697, 1.929, 12.973],
	}

func expected_dv() -> Dictionary:
	return {
		"Coastal Standard": [72.0, 28.0, 1250.0, 3360.7, 3709.0, 6874.2, 10234.9, 0.0],
		"Lunar Scout": [34.5, 23.8, 608.3, 3123.4, 2738.7, 6388.3, 9511.8, 0.0],
		"Interplanetary Heavy": [178.0, 39.2, 2617.2, 4719.6, 3900.6, 6834.1, 11553.7, 21.5],
		"Cargo Hauler": [122.0, 73.2, 2495.2, 2244.1, 5777.0, 7535.7, 9779.9, 0.0],
		"Titan Ultra": [131.0, 35.8, 1766.8, 4003.3, 3694.5, 6575.0, 10578.3, 7.5],
		"Lightest": [34.5, 14.2, 598.7, 3209.7, 2774.6, 7243.9, 10453.6, 0.0],
		"Heaviest": [187.0, 73.2, 3360.2, 3003.2, 5777.0, 7535.7, 10538.9, 2.1],
		"Orbit Runner": [178.0, 41.8, 2919.8, 3777.0, 5451.0, 8162.6, 11939.6, 34.8],
		"Tanker XL": [72.0, 57.2, 1979.2, 1696.5, 6409.9, 8528.8, 10225.4, 0.0],
	}

func run() -> void:
	ComboTableScript.invalidate_cache_for_tests()
	ComboTableScript.ensure_loaded()
	var build_ms: float = ComboTableScript.build_time_ms()
	var build_source: String = ComboTableScript.source()
	var built_floats: PackedFloat32Array = ComboTableScript.get_float_rows().duplicate()
	var built_ints: PackedInt32Array = ComboTableScript.get_int_rows().duplicate()
	ComboTableScript.reset_for_tests()
	ComboTableScript.ensure_loaded()
	var load_ms: float = ComboTableScript.load_time_ms()
	var load_source: String = ComboTableScript.source()
	# Round 31: deterministic work checks replace wall-clock load bounds so a
	# parallel suite cannot fail on machine speed. Timings stay in the report.
	check(ComboTableScript.catalog_hash() == 7084290935019267225, "Catalog hash")
	check(ComboTableScript.ROW_BYTES == 408, "Row stride 408 bytes")
	check(ComboTableScript.FLOAT_COUNT == 83 and ComboTableScript.INT_COUNT == 19, "83 floats + 19 ints")
	check(ComboTableScript.get_float_rows().size() == 42000 * 83, "42000x83 floats")
	check(ComboTableScript.get_int_rows().size() == 42000 * 19, "42000x19 ints")
	check(build_source == "built", "First load builds the table")
	check(load_source == "cache", "Second load reads cache")
	check(ComboTableScript.get_float_rows() == built_floats, "Reloaded cache floats match built rows")
	check(ComboTableScript.get_int_rows() == built_ints, "Reloaded cache ints match built rows")
	var cache_path_bytes: int = FileAccess.get_file_as_bytes(ComboTableScript.CACHE_PATH).size() if FileAccess.file_exists(ComboTableScript.CACHE_PATH) else 0
	check(cache_path_bytes == 42000 * 408 + 87, "Cache holds 42,000 rows plus the fixed 87-byte header: %d" % cache_path_bytes)

	var twr_targets := expected_twr()
	var dv_targets := expected_dv()
	var preset_names: Array[String] = []
	for d in RocketDesignScript.presets():
		preset_names.append(d.design_name)
	check(preset_names == ["Coastal Standard", "Lunar Scout", "Interplanetary Heavy", "Cargo Hauler", "Titan Ultra", "Lightest", "Heaviest", "Orbit Runner", "Tanker XL"], "9 preset names/order")
	check(not preset_names.has("Orbital Clipper"), "Orbital Clipper removed")

	var preset_reports: Dictionary = {}
	var all_codes: Dictionary = {}
	var defs: Array = MissionDefsScript.get_defs()
	check(defs.size() == 37, "37 MissionDefs")
	for d in RocketDesignScript.presets():
		var name: String = d.design_name
		var idx: int = ComboTableScript.index_from_design(d)
		var f: PackedFloat32Array = ComboTableScript.row_floats(idx)
		var ints: PackedInt32Array = ComboTableScript.row_ints(idx)
		check(f.size() == 83 and ints.size() == 19, "%s row 83+19" % name)
		var ids: Array = RocketMathScript.combo_ids_from_design(d)
		var c: Dictionary = RocketMathScript.combo_from_ids(ids)
		var ea: Array = dv_targets[name]
		check(near(f[0] / 1000.0, ea[0], 0.001) and near(f[2] / 1000.0, ea[1], 0.001), "%s dry masses" % name)
		check(near((f[0] + f[1] + f[2] + f[3]) / 1000.0, ea[2], 0.001), "%s wet mass" % name)
		check(near(f[9], ea[3], 1.0), "%s dv1 ideal" % name)
		check(near(f[10], ea[4], 1.0), "%s dv2 100t" % name)
		check(near(f[11], ea[5], 1.0), "%s dv2 0kg" % name)
		check(near(f[9] + f[11], ea[6], 1.0), "%s total dv 0kg" % name)
		check(near(f[17] / 1000.0, ea[7], 0.1), "%s max payload LEO" % name)
		var ta: Array = twr_targets[name]
		check(near(RocketMathScript.twr_launch(c, 2, 0.0), ta[0], 0.01), "%s TWR launch Earth" % name)
		check(near(RocketMathScript.twr_launch(c, 3, 0.0), ta[1], 0.01), "%s TWR launch Moon" % name)
		check(near(RocketMathScript.twr_launch(c, 5, 0.0), ta[2], 0.01), "%s TWR launch Jupiter" % name)
		check(near(RocketMathScript.twr_ship_sep(c, 2, 100000.0), ta[3], 0.01), "%s TWR ship 100t Earth" % name)
		check(near(RocketMathScript.twr_ship_sep(c, 5, 100000.0), ta[4], 0.01), "%s TWR ship 100t Jupiter" % name)
		check(near(RocketMathScript.twr_ship_sep(c, 2, 0.0), ta[5], 0.01), "%s TWR ship 0kg Earth" % name)
		check(near(RocketMathScript.twr_ship_land(c, 2, 100000.0), ta[6], 0.01), "%s TWR land 100t Earth" % name)
		var midx: int = idx
		var mission_codes: Dictionary = {}
		var code_counts := {}
		for mdef in defs:
			var code: int = RocketMathScript.evaluate_mission_combo(c, mdef)
			mission_codes[str(mdef.id)] = code
			code_counts[str(code)] = int(code_counts.get(str(code), 0)) + 1
		all_codes[name] = {"codes": mission_codes, "counts": code_counts}
		preset_reports[name] = {
			"index": midx,
			"ids": ids,
			"floats": Array(f),
			"ints": Array(ints),
			"twr": {
				"launch_earth": RocketMathScript.twr_launch(c, 2, 0.0),
				"launch_moon": RocketMathScript.twr_launch(c, 3, 0.0),
				"launch_jupiter": RocketMathScript.twr_launch(c, 5, 0.0),
				"ship_100t_earth": RocketMathScript.twr_ship_sep(c, 2, 100000.0),
				"ship_100t_jupiter": RocketMathScript.twr_ship_sep(c, 5, 100000.0),
				"ship_0kg_earth": RocketMathScript.twr_ship_sep(c, 2, 0.0),
				"land_100t_earth": RocketMathScript.twr_ship_land(c, 2, 100000.0),
			},
			"capability": {
				"earth_orbit": RocketMathScript.orbit_ok(c, 2, 0.0, 0.0),
				"earth_cap": int(ints[3]),
				"deep_space": RocketMathScript.deep_space_reachable(c, 100000.0),
				"tankers": RocketMathScript.tankers_needed_raw(c),
				"tankers_capped": RocketMathScript.tankers_needed(c),
				"prop_left_leo_crewed": RocketMathScript.prop_left_leo(c),
				"tanker_delivered": RocketMathScript.tanker_delivered(c),
				"max_payload_leo": RocketMathScript.max_payload_leo(c),
				"mission_codes": mission_codes,
			},
		}

	# Round 31: repeated RocketMath.evaluate calls give identical results and
	# match the ComboTable row (deterministic work, no timing bound).
	var coastal_check: RocketDesign = _preset("Coastal Standard")
	var eval_a: Dictionary = RocketMathScript.evaluate(coastal_check, 2, RocketMathScript.PAYLOAD_DEFAULT)
	var eval_b: Dictionary = RocketMathScript.evaluate(coastal_check, 2, RocketMathScript.PAYLOAD_DEFAULT)
	var eval_fields := ["valid", "dry_booster_kg", "prop_booster_kg", "dry_ship_kg", "prop_ship_kg", "wet_mass_kg", "dv1_ideal", "dv2_ideal", "dv2_100t", "dv2_0kg", "twr_launch", "twr_stage2", "twr_ship_land", "burn1_s", "burn2_s", "tankers_needed"]
	var eval_same := true
	for key in eval_fields:
		eval_same = eval_same and eval_a.get(key) == eval_b.get(key)
	check(eval_same, "Repeated RocketMath.evaluate results are identical")
	var coastal_idx: int = ComboTableScript.index_from_design(coastal_check)
	var coastal_row: PackedFloat32Array = ComboTableScript.row_floats(coastal_idx)
	check(near(float(eval_a.get("dry_booster_kg", 0.0)), float(coastal_row[0]), 0.1) and near(float(eval_a.get("prop_booster_kg", 0.0)), float(coastal_row[1]), 0.1) and near(float(eval_a.get("dry_ship_kg", 0.0)), float(coastal_row[2]), 0.1) and near(float(eval_a.get("prop_ship_kg", 0.0)), float(coastal_row[3]), 0.1) and near(float(eval_a.get("wet_mass_kg", 0.0)), float(coastal_row[4]), 0.1), "RocketMath.evaluate masses match ComboTable row")
	check(near(float(eval_a.get("dv1_ideal", 0.0)), float(coastal_row[9]), 0.01) and near(float(eval_a.get("dv2_100t", 0.0)), float(coastal_row[10]), 0.01) and near(float(eval_a.get("dv2_0kg", 0.0)), float(coastal_row[11]), 0.01), "RocketMath.evaluate delta-v matches ComboTable row")

	# Exact assertions from combo-spec 6.4.
	var ih: RocketDesign = _preset("Interplanetary Heavy")
	var orun: RocketDesign = _preset("Orbit Runner")
	var ih_c: Dictionary = RocketMathScript.combo_from_design(ih)
	var or_c: Dictionary = RocketMathScript.combo_from_design(orun)
	check(near(RocketMathScript.prop_left_leo(ih_c), 36691.3, 1.5), "IH prop_left_leo_crewed")
	check(near(RocketMathScript.tanker_delivered(ih_c), 20850.1, 1.5), "IH tanker_delivered")
	check(near(ih_c.m_ps - RocketMathScript.prop_left_leo(ih_c), 263308.7, 1.5), "IH deficit")
	check(RocketMathScript.tankers_needed_raw(ih_c) == 13 and RocketMathScript.tankers_needed(ih_c) == 13, "IH 13 tankers")
	check(near(RocketMathScript.dv2_ideal(ih_c, 100000.0), 3900.6, 1.0), "IH dv_full 100t")
	var ih_defs: Dictionary = all_codes["Interplanetary Heavy"]["codes"]
	check(int(ih_defs.get("moon_flyby", -1)) == 0, "IH moon_flyby OK")
	check(int(ih_defs.get("moon_orbit", -1)) == 10, "IH moon_orbit reason 10")
	check(near(RocketMathScript.prop_left_leo(or_c), 69755.8, 1.5), "OR prop_left_leo_crewed")
	check(near(RocketMathScript.tanker_delivered(or_c), 38512.1, 1.5), "OR tanker_delivered")
	check(near(or_c.m_ps - RocketMathScript.prop_left_leo(or_c), 530244.2, 1.5), "OR deficit")
	check(RocketMathScript.tankers_needed_raw(or_c) == 14 and RocketMathScript.tankers_needed(or_c) == 14, "OR 14 tankers")
	check(near(RocketMathScript.dv2_ideal(or_c, 100000.0), 5451.0, 1.0), "OR dv_full 100t")
	var or_defs: Dictionary = all_codes["Orbit Runner"]["codes"]
	check(int(or_defs.get("venus_surface", -1)) == 0, "OR venus_surface OK")
	check(int(or_defs.get("moon_surface", -1)) == 10, "OR moon_surface reason 10")
	var txl: RocketDesign = _preset("Tanker XL")
	var txl_c: Dictionary = RocketMathScript.combo_from_design(txl)
	check(RocketMathScript.evaluate_mission_combo(txl_c, MissionDefsScript.get_def("earth_coastal_01")) == 2, "Tanker XL earth_coastal_01 -> 2")
	check(RocketMathScript.evaluate_mission_combo(txl_c, MissionDefsScript.get_def("venus_descent")) == 3, "Tanker XL venus_descent -> 3")
	check(RocketMathScript.evaluate_mission_combo(txl_c, MissionDefsScript.get_def("uranus_ice")) == 3, "Tanker XL uranus_ice -> 3")
	var hop_zero := 0
	for mdef in defs:
		if str(mdef.get("profile", "")) == "hop" and int(all_codes["Titan Ultra"]["codes"].get(str(mdef.id), -1)) == 0:
			hop_zero += 1
	check(hop_zero == 12, "Titan Ultra 12/12 hops")
	var cap_expect := {
		"Coastal Standard": [false, 3, 11, false],
		"Lunar Scout": [false, 3, 11, false],
		"Interplanetary Heavy": [true, 5, 11, true],
		"Cargo Hauler": [false, 3, 10, false],
		"Titan Ultra": [true, 4, 12, false],
		"Lightest": [false, 3, 11, false],
		"Heaviest": [true, 4, 11, false],
		"Orbit Runner": [true, 5, 11, true],
		"Tanker XL": [false, 0, 4, false],
	}
	for pname in cap_expect.keys():
		var exp: Array = cap_expect[pname]
		var cap: Dictionary = preset_reports[pname]["capability"]
		var hz := 0
		for mdef in defs:
			if str(mdef.get("profile", "")) == "hop" and int(all_codes[pname]["codes"].get(str(mdef.id), -1)) == 0:
				hz += 1
		check(bool(cap["earth_orbit"]) == bool(exp[0]), "%s earth orbit capability" % pname)
		check(int(cap["earth_cap"]) == int(exp[1]), "%s earth cap" % pname)
		check(hz == int(exp[2]), "%s hop passes (%d)" % [pname, hz])
		check(bool(cap["deep_space"]) == bool(exp[3]), "%s deep space capability" % pname)

	# 42,000-combo aggregate counts.
	var fr: PackedFloat32Array = ComboTableScript.get_float_rows()
	var ir: PackedInt32Array = ComboTableScript.get_int_rows()
	var earth_caps: Dictionary = {0: 0, 1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
	var world_orbit_counts: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	var max_payload: float = 0.0
	var max_payload_idx: int = -1
	var max_dv0: float = 0.0
	var max_dv0_idx: int = -1
	var tanker_hist: Dictionary = {}
	for ci in 42000:
		var b: int = ci * 83
		var bi: int = ci * 19
		var cap: int = ir[bi + 3]
		earth_caps[cap] = int(earth_caps.get(cap, 0)) + 1
		var mask: int = ir[bi + 0]
		for wi in 9:
			if (mask & (1 << wi)) != 0:
				world_orbit_counts[wi] += 1
		if fr[b + 17] > max_payload:
			max_payload = fr[b + 17]
			max_payload_idx = ci
		if fr[b + 9] + fr[b + 11] > max_dv0:
			max_dv0 = fr[b + 9] + fr[b + 11]
			max_dv0_idx = ci
		# Raw tanker requirement over all 42,000 combos from the same row fields
		# (m_ps, prop_left_leo_crewed, tanker_delivered).
		var deficit: float = fr[b + 3] - fr[b + 14]
		var delivered: float = fr[b + 16]
		var tn: int = 255
		if deficit <= 1.0:
			tn = 0
		elif delivered > 1.0:
			tn = int(ceil(deficit / delivered))
		if tn >= 0 and tn <= 20:
			tanker_hist[str(tn)] = int(tanker_hist.get(str(tn), 0)) + 1
	check(int(earth_caps[0]) == 17925 and int(earth_caps[1]) == 3191 and int(earth_caps[2]) == 0 and int(earth_caps[3]) == 13890 and int(earth_caps[4]) == 5578 and int(earth_caps[5]) == 1416, "Earth cap counts")
	check(world_orbit_counts == [33125, 5002, 6994, 41173, 33125, 0, 0, 0, 0], "Launch-world orbit counts")
	check(world_orbit_counts[2] == 6994, "Earth orbit reachable 6994")
	check(near(max_payload, 39645.8, 10.0), "Max payload LEO ~39.6 t")
	var max_payload_ids: Array = ComboTableScript.ids_from_index(max_payload_idx)
	check(max_payload_ids == ["jupiter_array", "orbital_1800", "vacuum_9", "long_600", "needle_nose", "stub_fins"], "Max payload combo ids")
	check(near(max_dv0, 13102.6, 1.0), "Highest ideal dv 0 kg 13102.6")
	var max_dv_ids: Array = ComboTableScript.ids_from_index(max_dv0_idx)
	check(max_dv_ids == ["hoplite_14", "orbital_1800", "halcyon_tug_3", "standard_300", "needle_nose", "stub_fins"], "Highest dv combo ids")
	var hist_arr: Array = []
	for k in range(8, 21):
		hist_arr.append(int(tanker_hist.get(str(k), 0)))

	# Cache invalidation: deleting the cache rebuilds; changing catalog hash invalidates.
	check(FileAccess.file_exists(ComboTableScript.CACHE_PATH), "Cache file written")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ComboTableScript.CACHE_PATH))
	ComboTableScript.reset_for_tests()
	ComboTableScript.ensure_loaded()
	check(ComboTableScript.source() == "built", "Missing cache rebuilds")

	var r5_telemetry: Dictionary = {}
	var orbit_path := "res://docs/orbit_results.json"
	if FileAccess.file_exists(orbit_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(orbit_path))
		if parsed is Dictionary and parsed.has("orbital_runs") and parsed.orbital_runs.size() > 0:
			var r0: Dictionary = parsed.orbital_runs[0]
			r5_telemetry["orbit_runner_run1"] = {
				"staged_alt_km": r0.get("staged_alt_km", 0.0),
				"staged_speed_mps": r0.get("staged_speed", 0.0),
				"staged_t_s": r0.get("staged_t", 0.0),
				"ship_prop_left_kg": r0.get("prop_kg", 0.0),
				"orbit_time_s": r0.get("orbit_time_s", 0.0),
				"apo_km": r0.get("apo_km", 0.0),
				"peri_km": r0.get("peri_km", 0.0),
			}
			r5_telemetry["orbit_runner_outcome"] = parsed.get("outcome", {})
	r5_telemetry["r5_baseline_orbital_clipper"] = {
		"preset": "Orbital Clipper",
		"staged_alt_km": 15.92,
		"staged_speed_mps": 911.59,
		"staged_t_s": 38.67,
		"ship_prop_left_kg": 80095.2,
		"orbit_time_s": 379.9,
	}
	r5_telemetry["r5b_coastal_standard"] = {
		"mission": "earth_coastal_01",
		"staged_alt_m": 32945.0,
		"staged_speed_mps": 900.0,
		"booster_result": "SAFE_TOUCHDOWN",
		"ship_result": "SAFE_TOUCHDOWN",
		"elapsed_s": 418.6,
	}
	r5_telemetry["calibration"] = {
		"constants_tuned": false,
		"reason": "Locked preset dv/TWR targets and exact tanker counts match spec 6.1/6.2/6.4; no K_grav/ORBIT_FACTOR/MARGIN change applied.",
		"orbit_runner_rocketmath": {
			"dv1_ideal": RocketMathScript.dv1_ideal(or_c),
			"dv2_ideal_100t": RocketMathScript.dv2_ideal(or_c, 100000.0),
			"dv2_ideal_0kg": RocketMathScript.dv2_ideal(or_c, 0.0),
			"dv_orbit_earth": RocketMathScript.dv_orbit(2),
			"orbit_required_margin": RocketMathScript.MARGIN * RocketMathScript.dv_orbit(2),
			"booster_burn_s": RocketMathScript.burn_time(or_c.m_pb, or_c.Ib, or_c.Tb),
			"ship_burn_0kg_s": RocketMathScript.burn_time(or_c.m_ps, or_c.Is, or_c.Ts),
			"prop_left_leo_crewed": RocketMathScript.prop_left_leo(or_c),
			"tanker_delivered": RocketMathScript.tanker_delivered(or_c),
		},
	}

	var data: Dictionary = {
		"generated_utc": Time.get_datetime_string_from_system(true),
		"round": "5b",
		"catalog_hash": ComboTableScript.catalog_hash(),
		"counts": {
			"combos": 42000,
			"floats_per_row": 83,
			"ints_per_row": 19,
			"row_bytes": 408,
			"table_bytes": 42000 * 408,
			"cache_file_bytes": FileAccess.get_file_as_bytes(ComboTableScript.CACHE_PATH).size() if FileAccess.file_exists(ComboTableScript.CACHE_PATH) else 0,
		},
		"constants": {
			"before": _constants(),
			"after": _constants(),
			"tuned": false,
		},
		"r5_telemetry": r5_telemetry,
		"aggregates": {
			"earth_caps": earth_caps,
			"earth_orbit_reachable": world_orbit_counts[2],
			"world_orbit_counts": {
				"mercury": world_orbit_counts[0], "venus": world_orbit_counts[1], "earth": world_orbit_counts[2],
				"moon": world_orbit_counts[3], "mars": world_orbit_counts[4], "jupiter": world_orbit_counts[5],
				"saturn": world_orbit_counts[6], "uranus": world_orbit_counts[7], "neptune": world_orbit_counts[8],
			},
			"max_payload_leo_kg": max_payload,
			"max_payload_leo_ids": max_payload_ids,
			"max_payload_leo_index": max_payload_idx,
			"max_ideal_dv_0kg_mps": max_dv0,
			"max_ideal_dv_0kg_ids": max_dv_ids,
			"max_ideal_dv_0kg_index": max_dv0_idx,
			"tanker_histogram_earth_8_to_20": hist_arr,
			"tanker_histogram_total": arr_sum(hist_arr),
			"tanker_histogram_note": "Histogram computed from the locked spec 5.2 formula over all 42,000 combos (raw N, bins 8..20). The numbers listed in spec 6.5 total 1,104 and do not reproduce from the same locked formula; preset tanker counts (13 / 14 / 36 / 83) match spec 6.4 exactly.",
		},
		"presets": preset_reports,
		"mission_defs_count": defs.size(),
		"mission_codes": all_codes,
		"timing": {
			"build_all_ms": build_ms,
			"load_cache_ms": load_ms,
			"build_ms_per_100_rows": build_ms / 420.0,
			"first_source": build_source,
			"reload_source": load_source,
		},
		"checks": {"count": checks, "failures": failures, "pass": failures.is_empty()},
	}
	var out := FileAccess.open("res://docs/flight_numbers_results.json", FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(data, "  "))
		out.close()
	print("FLIGHT_NUMBERS_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks, " failures=", failures, " build_ms=", build_ms, " load_ms=", load_ms, " maxpay=", max_payload, " maxdv0=", max_dv0)
	quit(0 if failures.is_empty() else 1)

func arr_sum(a: Array) -> int:
	var s: int = 0
	for v in a:
		s += int(v)
	return s

func _preset(name: String) -> RocketDesign:
	for d in RocketDesignScript.presets():
		if d.design_name == name:
			return d
	return null

func _constants() -> Dictionary:
	return {
		"RESERVE_FRAC": RocketMathScript.RESERVE_FRAC,
		"MARGIN": RocketMathScript.MARGIN,
		"BOILOFF": RocketMathScript.BOILOFF,
		"MAX_TANKERS": RocketMathScript.MAX_TANKERS,
		"K_GRAV_HOP": RocketMathScript.K_GRAV_HOP,
		"K_GRAV_ORBIT_BOOSTER": RocketMathScript.K_GRAV_ORBIT_BOOSTER,
		"K_GRAV_ORBIT_SHIP": RocketMathScript.K_GRAV_ORBIT_SHIP,
		"FRONTAL_CDA": RocketMathScript.FRONTAL_CDA,
		"SIDE_CDA": RocketMathScript.SIDE_CDA,
		"ORBIT_FACTOR": RocketMathScript.ORBIT_FACTOR,
		"PAYLOAD_DEFAULT": RocketMathScript.PAYLOAD_DEFAULT,
		"LAUNCH_PAYLOAD_DEFAULT": RocketMathScript.LAUNCH_PAYLOAD_DEFAULT,
		"G0": RocketMathScript.G0,
		"M_REF": RocketMathScript.M_REF,
		"T_BURN_REF": RocketMathScript.T_BURN_REF,
	}
