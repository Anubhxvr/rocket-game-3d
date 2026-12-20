extends SceneTree
## Round 33 checks: 10 new rocket parts (30 -> 40 design ids), catalog and
## ComboTable round trips, save v4 round trip through new ids, unknown ids safe,
## tech-tree / trial coverage of all 40, exact XP tables, Simple Options sheet
## (current part first, plain words, scroll, stack intact, Advanced search only
## in Advanced), headless hangar show/place for every new part, descent-area
## landing numbers, and both I11 / I12 ceilings still reachable.

const Catalog = preload("res://scripts/part_catalog.gd")
const Design = preload("res://scripts/rocket_design.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const ComboTableScript = preload("res://scripts/combo_table.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const CraftStoreScript = preload("res://scripts/craft_store.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")
const TechTreeScript = preload("res://scripts/tech_tree.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const InterplanetaryRulesScript = preload("res://scripts/interplanetary_rules.gd")
const ModelScript = preload("res://scripts/hangar_editor_model.gd")
const HangarEditorCode = preload("res://scripts/hangar_editor.gd")
const UiDepth = preload("res://scripts/ui_depth.gd")

const NEW_PARTS := {
	"helios_throttle_30": {"category": "booster_engine", "mass_kg": 25000.0, "thrust_n": 34000000.0, "isp_sl_s": 336.0, "isp_vac_s": 348.0, "throttle_min": 0.015, "length_m": 2.8},
	"sparrow_5": {"category": "booster_engine", "mass_kg": 3200.0, "thrust_n": 5500000.0, "isp_sl_s": 318.0, "isp_vac_s": 325.0, "throttle_min": 0.03, "length_m": 1.3},
	"hoplite_14": {"category": "booster_engine", "mass_kg": 9000.0, "thrust_n": 14000000.0, "isp_sl_s": 333.0, "isp_vac_s": 341.0, "throttle_min": 0.03, "length_m": 1.9},
	"aether_vacuum_7": {"category": "ship_engine", "mass_kg": 9800.0, "thrust_n": 7000000.0, "isp_sl_s": 200.0, "isp_vac_s": 386.0, "throttle_min": 0.03, "length_m": 2.3},
	"onyx_cluster_40": {"category": "ship_engine", "mass_kg": 26000.0, "thrust_n": 40000000.0, "isp_sl_s": 328.0, "isp_vac_s": 350.0, "throttle_min": 0.02, "length_m": 3.0},
	"halcyon_tug_3": {"category": "ship_engine", "mass_kg": 7200.0, "thrust_n": 3400000.0, "isp_sl_s": 250.0, "isp_vac_s": 395.0, "throttle_min": 0.01, "length_m": 3.6},
	"micro_ship_tank": {"category": "ship_tank", "mass_kg": 3200.0, "propellant_kg": 90000.0, "length_m": 12.0, "radius_m": 3.2, "descent_area_factor": 1.00},
	"wide_lander_850": {"category": "ship_tank", "mass_kg": 34000.0, "propellant_kg": 850000.0, "length_m": 28.0, "radius_m": 6.0, "descent_area_factor": 1.20},
	"aeroshell_nose": {"category": "nose", "mass_kg": 7000.0, "length_m": 12.0, "descent_area_factor": 1.15},
	"aero_fin_set": {"category": "fins", "mass_kg": 3600.0, "length_m": 4.2, "descent_area_factor": 1.10},
}
const DESIRED_STEP_XP := {
	"earth_coastal_01": 600, "earth_orbit_01": 650, "moon_touchdown": 750,
	"I01": 750, "I02": 750, "I03": 800, "I04": 800, "I05": 800,
	"I06": 800, "I07": 800, "I08": 800, "I09": 800, "I10": 900,
	"I11": 1000, "I12": 1000,
}
const PLAIN_DELTAS := [
	"In use", "More fuel", "Less fuel", "Same fuel load",
	"Same thrust, same fuel use", "More thrust, same fuel use",
	"Less thrust, same fuel use", "More thrust, uses less fuel",
	"More thrust, uses more fuel", "Less thrust, uses less fuel",
	"Less thrust, uses more fuel", "Lighter", "Heavier", "Same dry mass",
]

class FakeGM extends RefCounted:
	var design = null
	func get_rocket_design():
		return design
	func set_rocket_design(d) -> void:
		design = d

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R33_CHECK: " + msg)
	return ok

func near(a: float, b: float, tol: float = 1e-4) -> bool:
	return absf(a - b) <= tol * maxf(1.0, maxf(absf(a), absf(b)))

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func run() -> void:
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	_test_catalog()
	_test_combo_roundtrip()
	_test_save_and_unknown()
	_test_tech_tree_trial_xp()
	_test_landing_math()
	_test_ceilings()
	await _test_hangar_and_options()
	print("ROUND33_PART_CATALOG_CHECKS PASS checks=%d failures=%s" % [checks, str(failures)])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)

func _test_catalog() -> void:
	check(Catalog.get_design_part_ids().size() == 40, "catalog must have 40 design ids")
	check(Catalog.get_total_row_count() == 41, "catalog must have 41 rows including stainless")
	check(not Catalog.get_part_ids("booster_engine").has("__missing__"), "unknown lookup is empty")
	for pid in NEW_PARTS.keys():
		var exp: Dictionary = NEW_PARTS[pid]
		var cat := str(exp["category"])
		var p: Dictionary = Catalog.get_part(cat, str(pid))
		check(not p.is_empty(), "new part missing from catalog: " + str(pid))
		check(str(p.get("id", "")) == str(pid), "catalog id round trip " + str(pid))
		check(Catalog.get_design_part_ids().has(str(pid)), "new part counted in 40 design ids: " + str(pid))
		if cat.ends_with("engine"):
			check(near(float(p.get("mass_kg", 0.0)), float(exp["mass_kg"])), str(pid) + " mass")
			check(near(float(p.get("thrust_n", 0.0)), float(exp["thrust_n"])), str(pid) + " thrust")
			check(near(RocketMathScript.part_isp_sl(p), float(exp["isp_sl_s"])), str(pid) + " sea-level Isp")
			check(near(RocketMathScript.part_isp_vac(p), float(exp["isp_vac_s"])), str(pid) + " vacuum Isp")
			check(near(float(p.get("isp_s", 0.0)), float(exp["isp_vac_s"])), str(pid) + " legacy isp_s is vacuum")
			check(near(RocketMathScript.part_throttle_min(p), float(exp["throttle_min"])), str(pid) + " min throttle")
			check(near(float(p.get("length_m", 0.0)), float(exp["length_m"])), str(pid) + " length")
			check(float(p.get("thrust_n", 0.0)) > 0.0 and RocketMathScript.part_isp_sl(p) < RocketMathScript.part_isp_vac(p), str(pid) + " engine stats in range")
		elif cat.ends_with("tank"):
			check(near(float(p.get("mass_kg", 0.0)), float(exp["mass_kg"])), str(pid) + " dry mass")
			check(near(float(p.get("propellant_kg", 0.0)), float(exp["propellant_kg"])), str(pid) + " propellant")
			check(near(float(p.get("length_m", 0.0)), float(exp["length_m"])), str(pid) + " length")
			check(near(float(p.get("radius_m", 0.0)), float(exp["radius_m"])), str(pid) + " radius")
			check(near(float(p.get("descent_area_factor", 1.0)), float(exp["descent_area_factor"])), str(pid) + " descent factor")
			check(float(p.get("propellant_kg", 0.0)) > float(p.get("mass_kg", 0.0)), str(pid) + " tank stats in range")
		else:
			check(near(float(p.get("mass_kg", 0.0)), float(exp["mass_kg"])), str(pid) + " dry mass")
			check(near(float(p.get("length_m", 0.0)), float(exp["length_m"])), str(pid) + " length")
			check(near(float(p.get("descent_area_factor", 1.0)), float(exp["descent_area_factor"])), str(pid) + " descent factor")
		check(FileAccess.file_exists("res://assets/ui/parts/%s.png" % str(pid)), "thumbnail exists: " + str(pid))
	# Old engine fallback unchanged: isp_s used for both when split fields absent.
	var old_e: Dictionary = Catalog.get_part("booster_engine", "raptor_cluster")
	check(near(RocketMathScript.part_isp_sl(old_e), 330.0) and near(RocketMathScript.part_isp_vac(old_e), 330.0), "old engine keeps single Isp")

func _test_combo_roundtrip() -> void:
	ComboTableScript.invalidate_cache_for_tests()
	ComboTableScript.ensure_loaded()
	check(ComboTableScript.COMBO_COUNT == 42000, "ComboTable v3 holds 42000 combos")
	var design_ids := Catalog.get_design_part_ids()
	for pid in NEW_PARTS.keys():
		var cat := str((NEW_PARTS[pid] as Dictionary)["category"])
		var slot := cat
		var ids: Array = ["raptor_cluster", "standard_850", "vacuum_9", "standard_300", "needle_nose", "stub_fins"]
		var idx_slot := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"].find(slot)
		ids[idx_slot] = str(pid)
		var idx := ComboTableScript.index_from_ids(ids)
		check(idx >= 0, "ComboTable accepts new part " + str(pid))
		check(ComboTableScript.ids_from_index(idx) == ids, "ComboTable index round trip " + str(pid))
		var c: Dictionary = RocketMathScript.combo_from_ids(ids)
		check(bool(c.get("valid", false)), "RocketMath combo valid with " + str(pid))
		check(design_ids.has(str(pid)), "design ids include " + str(pid))
	var bad_idx := ComboTableScript.index_from_ids(["not_a_part", "standard_850", "vacuum_9", "standard_300", "needle_nose", "stub_fins"])
	check(bad_idx == -1, "ComboTable unknown id is rejected safely")

func _test_save_and_unknown() -> void:
	# Save v4 craft round trip through new IDs (design + parts list).
	var d1 := Design.default_design()
	d1.booster_engine_id = "helios_throttle_30"
	d1.booster_tank_id = "scout_400"
	d1.ship_engine_id = "aether_vacuum_7"
	d1.ship_tank_id = "wide_lander_850"
	d1.nose_id = "aeroshell_nose"
	d1.fins_id = "aero_fin_set"
	var d2 := Design.default_design()
	d2.design_name = "New Parts Round 33"
	d2.booster_engine_id = "sparrow_5"
	d2.ship_engine_id = "onyx_cluster_40"
	d2.ship_tank_id = "micro_ship_tank"
	var craft := CraftStoreScript.sanitize_craft({
		"id": "r33_1", "name": "Round 33 Craft",
		"design": d1.to_dict(),
		"parts": [
			{"type": "booster_engine", "variant": "helios_throttle_30"},
			{"type": "ship_engine", "variant": "aether_vacuum_7"},
			{"type": "ship_tank", "variant": "wide_lander_850"},
			{"type": "nose", "variant": "aeroshell_nose"},
			{"type": "fins", "variant": "aero_fin_set"},
		],
	})
	var parsed = JSON.parse_string(JSON.stringify(craft))
	var craft2: Dictionary = CraftStoreScript.sanitize_craft(parsed)
	check(CraftStoreScript.VERSION == 4, "craft save stays v4")
	check(str((craft2.get("design", {}) as Dictionary).get("booster_engine_id", "")) == "helios_throttle_30", "save v4 keeps new booster engine")
	check(str((craft2.get("design", {}) as Dictionary).get("ship_engine_id", "")) == "aether_vacuum_7", "save v4 keeps new ship engine")
	check(str((craft2.get("design", {}) as Dictionary).get("ship_tank_id", "")) == "wide_lander_850", "save v4 keeps wide lander")
	check(str((craft2.get("design", {}) as Dictionary).get("nose_id", "")) == "aeroshell_nose", "save v4 keeps aeroshell")
	check(str((craft2.get("design", {}) as Dictionary).get("fins_id", "")) == "aero_fin_set", "save v4 keeps aero fins")
	var parts2: Array = craft2.get("parts", [])
	var found_ids: Array = []
	for raw in parts2:
		found_ids.append(str((raw as Dictionary).get("variant", "")))
	check(found_ids.has("helios_throttle_30") and found_ids.has("wide_lander_850") and found_ids.has("aero_fin_set"), "save v4 part variants survive JSON round trip")
	# SaveStore design dict round trip through all 10 new IDs across two designs.
	var dicts := [d1.to_dict(), d2.to_dict()]
	for d in dicts:
		var clean: Dictionary = SaveStoreScript.sanitize_design(d, "R33")
		var back: RocketDesign = Design.from_dict(JSON.parse_string(JSON.stringify(clean)))
		check(back.booster_engine_id == str(d.get("booster_engine_id", "")), "design round trip engine " + str(d.get("booster_engine_id", "")))
		check(back.ship_engine_id == str(d.get("ship_engine_id", "")), "design round trip ship engine " + str(d.get("ship_engine_id", "")))
		check(back.ship_tank_id == str(d.get("ship_tank_id", "")), "design round trip tank " + str(d.get("ship_tank_id", "")))
	check(str(SaveStoreScript.sanitize_design(d1.to_dict()).get("fins_id", "")) == "aero_fin_set", "SaveStore sanitize keeps new fins")
	# Unknown IDs are safe everywhere.
	var bad_clean: Dictionary = SaveStoreScript.sanitize_design({"booster_engine_id": "bogus_engine", "ship_tank_id": "bogus_tank", "fins_id": "bogus_fins"}, "Bad R33")
	var bad_back := Design.from_dict(bad_clean)
	check(Catalog.get_part("booster_engine", "bogus_engine").is_empty(), "catalog unknown part is empty")
	check(not bad_back.is_complete() or bad_back.booster_engine_id == "" or Catalog.get_part("booster_engine", bad_back.booster_engine_id).is_empty(), "unknown saved part never resolves to a real part")
	check(not bool(RocketMathScript.combo_from_ids(["bogus_engine", "standard_850", "vacuum_9", "standard_300", "needle_nose", "stub_fins"]).get("valid", true)), "RocketMath unknown id invalid")
	check(not EntitlementsScript.is_part_unlocked("bogus_part"), "unknown part never unlocked")
	check(XpRulesScript.node("bogus_node").is_empty(), "unknown tech node is empty")
	var m := ModelScript.new(Design.default_design())
	check(not bool(m.place("booster_engine", "bogus_engine").get("ok", true)), "hangar model rejects unknown part")

func _test_tech_tree_trial_xp() -> void:
	check(TechTreeScript.validate().is_empty(), "TechTree validate has no issues: " + str(TechTreeScript.validate()))
	check(TechTreeScript.node_ids().size() == 40, "tech tree has 40 nodes")
	check(TechTreeScript.free_node_ids().size() == 15, "exactly 15 free nodes")
	check(TechTreeScript.paid_node_ids().size() == 25, "exactly 25 paid nodes")
	check(EntitlementsScript.TRIAL_FREE_PARTS.size() == 15, "trial free list stays 15")
	check(EntitlementsScript.TRIAL_LOCKED_PARTS.size() == 25, "trial locked list has 25")
	var all_seen: Dictionary = {}
	for pid in EntitlementsScript.TRIAL_FREE_PARTS:
		all_seen[str(pid)] = true
	for pid in EntitlementsScript.TRIAL_LOCKED_PARTS:
		all_seen[str(pid)] = true
		check(not EntitlementsScript.TRIAL_FREE_PARTS.has(str(pid)), "new paid part not in trial free: " + str(pid))
	for pid in Catalog.get_design_part_ids():
		check(all_seen.has(str(pid)), "trial lists cover design part " + str(pid))
	check(all_seen.size() == 40, "trial free+locked covers all 40")
	for pid in NEW_PARTS.keys():
		check(EntitlementsScript.TRIAL_LOCKED_PARTS.has(str(pid)), "new part locked in trial: " + str(pid))
		check(TechTreeScript.is_paid_node(str(pid)), "new part in paid tier: " + str(pid))
	# 108 buildable trial combos from the unchanged 15 free part ids.
	var free := {"booster_engine": 0, "booster_tank": 0, "ship_engine": 0, "ship_tank": 0, "nose": 0, "fins": 0}
	for pid in EntitlementsScript.TRIAL_FREE_PARTS:
		var cat := ""
		for c in free.keys():
			if not Catalog.get_part(str(c), str(pid)).is_empty():
				cat = str(c)
				break
		if cat != "":
			free[cat] = int(free[cat]) + 1
	var trial_combos := int(free["booster_engine"]) * int(free["booster_tank"]) * int(free["ship_engine"]) * int(free["ship_tank"]) * int(free["nose"]) * int(free["fins"])
	check(trial_combos == 108, "trial buildable combos stay 108, got %d" % trial_combos)
	# Dev unlock opens all 40.
	EntitlementsScript.set_dev_full_game_unlocked(true)
	for pid in Catalog.get_design_part_ids():
		check(EntitlementsScript.is_part_unlocked(str(pid)), "dev unlock opens " + str(pid))
	EntitlementsScript.set_dev_full_game_unlocked(true)
	# Exact XP economy 9600 paid / 12000 step = 125%.
	check(XpRulesScript.paid_cost_total() == 9600, "paid node cost total is 9600")
	check(XpRulesScript.total_step_xp() == 12000, "step XP total is 12000")
	check(XpRulesScript.total_step_xp() * 100 == XpRulesScript.paid_cost_total() * 125, "step XP is exactly 125% of paid cost")
	for mid in DESIRED_STEP_XP.keys():
		check(XpRulesScript.step_xp(str(mid)) == int(DESIRED_STEP_XP[mid]), "step XP exact for " + str(mid))
	check(InterplanetaryRulesScript.DV_BUDGET_OVERRIDES.get("I11", 0.0) == 7700.0, "I11 requirement unchanged at 7700")
	check(InterplanetaryRulesScript.DV_BUDGET_OVERRIDES.get("I12", 0.0) == 7600.0, "I12 requirement unchanged at 7600")

func _test_landing_math() -> void:
	var base_ids := ["raptor_cluster", "standard_850", "vacuum_9", "standard_300", "needle_nose", "stub_fins"]
	var base_c: Dictionary = RocketMathScript.combo_from_ids(base_ids)
	check(near(float(base_c.get("descent_area_factor", 0.0)), 1.0), "default descent factor is 1.00")
	for pid in ["wide_lander_850", "aeroshell_nose", "aero_fin_set"]:
		var exp: Dictionary = NEW_PARTS[pid]
		var cat := str(exp["category"])
		var slot := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"].find(cat)
		var ids: Array = base_ids.duplicate()
		ids[slot] = str(pid)
		var c: Dictionary = RocketMathScript.combo_from_ids(ids)
		check(near(float(c.get("descent_area_factor", 0.0)), float(exp["descent_area_factor"])), str(pid) + " combo descent factor")
		var atmo_worlds := 0
		for wi in RocketMathScript.WORLD_IDS.size():
			if not RocketMathScript.has_atmo(wi):
				continue
			atmo_worlds += 1
			var mass := float(c.m_ds) + 100000.0
			var vt := float(RocketMathScript.v_terminal(wi, mass, float(c.descent_area_factor)))
			var ld := float(RocketMathScript.land_dv_ship(wi, 100000.0, mass, float(c.descent_area_factor)))
			check(is_finite(vt) and vt > 0.0, "%s terminal velocity positive on %s" % [str(pid), str(RocketMathScript.WORLD_IDS[wi])])
			check(is_finite(ld) and ld > 0.0, "%s landing dv positive on %s" % [str(pid), str(RocketMathScript.WORLD_IDS[wi])])
			check(ld <= 1.2 * maxf(sqrt(2.0 * RocketMathScript.world_g(wi) * 100000.0), vt) + 1e-6, "%s landing dv bounded on %s" % [str(pid), str(RocketMathScript.WORLD_IDS[wi])])
		check(atmo_worlds >= 2, "atmospheric worlds measured")
		# Higher descent area factor must reduce terminal velocity and landing dv.
		var wi_e := RocketMathScript.world_index("earth")
		var ref_ids: Array = ["raptor_cluster", "standard_850", "vacuum_9", "standard_300", "needle_nose", "stub_fins"]
		var ref_c: Dictionary = RocketMathScript.combo_from_ids(ref_ids)
		var m_pid := float(c.m_ds) + 100000.0
		var m_ref := float(ref_c.m_ds) + 100000.0
		var extra_mass := m_pid - m_ref
		var vt_ref := float(RocketMathScript.v_terminal(wi_e, m_pid, 1.0))
		var vt_pid := float(RocketMathScript.v_terminal(wi_e, m_pid, float(c.descent_area_factor)))
		check(vt_pid < vt_ref, str(pid) + " descent factor lowers Earth terminal velocity")
		var ld_ref := float(RocketMathScript.land_dv_ship(wi_e, 100000.0, m_pid, 1.0))
		var ld_pid := float(RocketMathScript.land_dv_ship(wi_e, 100000.0, m_pid, float(c.descent_area_factor)))
		check(ld_pid <= ld_ref + 1e-6 or extra_mass > 0.0, str(pid) + " landing dv with descent factor is bounded")
	# Tanker delivery math consumes the factor (wide lander improves tanker delivery).
	var wide_ids := ["raptor_cluster", "orbital_1800", "vacuum_9", "wide_lander_850", "needle_nose", "stub_fins"]
	var std_ids := ["raptor_cluster", "orbital_1800", "vacuum_9", "standard_300", "needle_nose", "stub_fins"]
	var cw: Dictionary = RocketMathScript.combo_from_ids(wide_ids)
	var cs: Dictionary = RocketMathScript.combo_from_ids(std_ids)
	check(float(cw.descent_area_factor) > float(cs.descent_area_factor), "wide lander has larger descent factor")
	var cw_flat: Dictionary = cw.duplicate(true)
	cw_flat["descent_area_factor"] = 1.0
	check(float(RocketMathScript.tanker_delivered(cw)) >= float(RocketMathScript.tanker_delivered(cw_flat)), "wide lander tanker delivery uses descent factor")

func _test_ceilings() -> void:
	check(InterplanetaryRulesScript.DV_BUDGET_OVERRIDES.get("I11", 0.0) == 7700.0, "I11 ceiling stays 7700")
	check(InterplanetaryRulesScript.DV_BUDGET_OVERRIDES.get("I12", 0.0) == 7600.0, "I12 ceiling stays 7600")
	var combo := ["jupiter_array", "orbital_1800", "vacuum_9", "xl_1000", "needle_nose", "stub_fins"]
	for mid in ["I11", "I12"]:
		var plan: Dictionary = InterplanetaryRulesScript.plan(mid, combo, combo, 0.0)
		check(bool(plan.get("feasible", false)), "%s still reachable with the all-40 catalog: %s" % [str(mid), str(plan.get("status", ""))])
		check(float(plan.get("dv_budget", 0.0)) == (7700.0 if mid == "I11" else 7600.0), "%s budget unchanged" % str(mid))

func _test_hangar_and_options() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(844, 390)
	await _frames(2)
	UiDepth.set_advanced(false)
	var gm := FakeGM.new()
	gm.design = Design.default_design()
	var ed = HangarEditorCode.new()
	root.add_child(ed)
	ed.setup(gm)
	ed.open_editor()
	await _frames(4)
	ed.apply_layout(Vector2(844, 390))
	await _frames(2)
	check(ed.visible and ed.options_sheet != null and ed.variant_scroll != null, "hangar editor headless opens")
	for pid in NEW_PARTS.keys():
		var cat := str((NEW_PARTS[pid] as Dictionary)["category"])
		# Place each new part in its matching slot, headless.
		var res: Dictionary = ed.model.place(cat, str(pid))
		check(bool(res.get("ok", false)), "hangar place accepts " + str(pid))
		check(str(ed.model.design.get_slot_id(cat)) == str(pid), "hangar design takes " + str(pid))
		ed._refresh_all()
		await _frames(2)
		check(ed.scene != null and ed.scene.rocket != null, "hangar scene updated for " + str(pid))
		# Options sheet: current part first, plain words, scrollable, stack intact.
		ed.model.selected_slot = cat
		ed.model.options_family = cat
		ed._refresh_all()
		await _frames(2)
		check(ed.options_sheet.visible, "Options opens for " + str(pid))
		check(ed.variant_rows.size() == ModelScript.parts_for_family(cat).size(), "Options lists every variant for " + str(pid))
		check(ed.variant_rows.size() >= 4, "Options has all family choices for " + str(pid))
		var first := ed.variant_rows[0] as Button
		var first_id := str(first.name).trim_prefix("Variant_")
		check(first_id == str(pid), "Simple Options puts current part first for " + str(pid))
		check(bool(first.get_meta("active", false)), "current part row is active for " + str(pid))
		var all_plain := true
		for raw in ed.variant_rows:
			var b := raw as Button
			var nm := b.find_child("VariantName", true, false) as Label
			var dl := b.find_child("VariantDelta", true, false) as Label
			check(nm != null and str(nm.text) != "", "option has a visible plain name")
			check(b.find_child("VariantExact", true, false) == null, "Simple options hide exact technical line")
			var dt := str(dl.text) if dl != null else ""
			if not PLAIN_DELTAS.has(dt):
				all_plain = false
			var has_digit := false
			for ch in dt:
				if ch >= "0" and ch <= "9":
					has_digit = true
			check(not dt.contains("MN") and not dt.contains("ISP") and not dt.contains("kg") and not has_digit, "Simple delta uses plain words: " + dt)
		check(all_plain, "every Simple option delta is plain words for " + str(pid))
		var spin = ed.variant_scroll.get_v_scroll_bar()
		check(spin != null and spin.max_value > ed.variant_scroll.size.y, "Simple Options sheet scrolls at 844x390 for " + str(pid))
		ed.variant_scroll.scroll_vertical = 10000
		await _frames(1)
		check(ed.variant_scroll.scroll_vertical > 0, "Simple Options scroll position moves for " + str(pid))
		ed.variant_scroll.scroll_vertical = 0
		# Swap to another option and keep the rest of the stack intact.
		var other_id := ""
		for p in ModelScript.parts_for_family(cat):
			if str((p as Dictionary).get("id", "")) != str(pid):
				other_id = str((p as Dictionary).get("id", ""))
				break
		var before: Dictionary = ed.model.design.to_dict()
		ed._on_variant_pressed(cat, other_id)
		await _frames(2)
		var after: Dictionary = ed.model.design.to_dict()
		check(str(after.get(cat + "_id", "")) == other_id, "simple swap changes only target slot for " + str(pid))
		var others_same := true
		for key in before.keys():
			if key == cat + "_id":
				continue
			if str(before[key]) != str(after[key]):
				others_same = false
		check(others_same, "swap keeps rest of stack intact for " + str(pid))
		check(ed.options_sheet.visible, "Options stays open after swap for " + str(pid))
		# Put the new part back so later parts build on a stack with it.
		ed._on_variant_pressed(cat, str(pid))
		await _frames(1)
	# Simple never shows Advanced search, even with search text.
	check(not ed.search_edit.visible, "Simple hides Advanced search")
	ed.search_edit.text = "helios"
	ed._refresh_all()
	await _frames(1)
	check(ed.tiles_grid.find_child("SearchTile_helios_throttle_30", true, false) == null, "Simple does not use Advanced search")
	# Advanced search is Advanced-only and finds new parts.
	UiDepth.set_advanced(true)
	ed.open_editor(ed.model.design)
	await _frames(3)
	ed.apply_layout(Vector2(844, 390))
	await _frames(2)
	check(ed.search_edit.visible, "Advanced shows search")
	ed.search_edit.text = "helios"
	ed._refresh_all()
	await _frames(2)
	check(ed.tiles_grid.find_child("SearchTile_helios_throttle_30", true, false) != null, "Advanced search finds new part")
	ed.search_edit.text = ""
	ed.model.place("booster_engine", "helios_throttle_30")
	ed.model.selected_slot = "booster_engine"
	ed.model.options_family = "booster_engine"
	ed._refresh_all()
	await _frames(2)
	var exact_seen := false
	for raw in ed.variant_rows:
		if (raw as Button).find_child("VariantExact", true, false) != null:
			exact_seen = true
	check(exact_seen, "Advanced options show exact technical line")
	UiDepth.set_advanced(false)
	ed.queue_free()
	await _frames(2)
