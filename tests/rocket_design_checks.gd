extends SceneTree
## Checks the rocket parts catalog and rocket design model.
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func near(a: float, b: float, tol: float = 0.001) -> bool:
	return absf(a - b) <= tol

func has_warning_about(warnings: Array[String], needle: String) -> bool:
	for warning in warnings:
		if warning.to_lower().contains(needle):
			return true
	return false

func run() -> void:
	check_catalog()
	check_baseline()
	check_presets()
	check_math_and_validation()
	check_serialization()
	check_persistence()
	print("ROCKET_DESIGN_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures.is_empty() else 1)

func check_catalog() -> void:
	var expected_categories := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]
	check(PartCatalog.get_categories() == expected_categories, "Catalog categories")
	var minimums := {"booster_engine": 5, "booster_tank": 5, "ship_engine": 4, "ship_tank": 4, "nose": 4, "fins": 4, "livery": 5}
	for category in expected_categories:
		var parts := PartCatalog.get_parts(category)
		var ids := PartCatalog.get_part_ids(category)
		check(parts.size() >= int(minimums[category]), "Too few parts in " + category)
		check(ids.size() == parts.size(), "Part id count in " + category)
		var default_id := PartCatalog.get_default_id(category)
		check(not default_id.is_empty() and ids.has(default_id), "Default part id in " + category)
		var seen := {}
		for part in parts:
			var id := str(part.get("id", ""))
			check(not id.is_empty() and not seen.has(id), "Unique part id in " + category + ": " + id)
			seen[id] = true
			for key in ["id", "name", "category", "description", "mass_kg", "color"]:
				check(part.has(key), "%s part %s missing key %s" % [category, id, key])
			check(str(part.get("category", "")) == category, "Part category matches: " + id)
			check(float(part.get("mass_kg", -1.0)) >= 0.0, "Part mass non-negative: " + id)
			check(not str(part.get("name", "")).is_empty(), "Part name non-empty: " + id)
			check(not str(part.get("description", "")).is_empty(), "Part description non-empty: " + id)
			check(part.get("color") is Color, "Part color type: " + id)
			if category.ends_with("_engine"):
				check(float(part.get("thrust_n", 0.0)) > 0.0, "Engine thrust positive: " + id)
				check(float(part.get("isp_s", 0.0)) > 0.0, "Engine Isp positive: " + id)
				check(float(part.get("length_m", 0.0)) > 0.0, "Engine length positive: " + id)
			elif category.ends_with("_tank"):
				check(float(part.get("propellant_kg", 0.0)) > 0.0, "Tank propellant positive: " + id)
				check(float(part.get("length_m", 0.0)) > 0.0, "Tank length positive: " + id)
				check(float(part.get("radius_m", 0.0)) > 0.0, "Tank radius positive: " + id)
			elif category == "nose" or category == "fins":
				check(float(part.get("length_m", 0.0)) > 0.0, "%s length positive: %s" % [category, id])
			elif category == "livery":
				check(part.get("primary_color") is Color and part.get("secondary_color") is Color, "Livery colors: " + id)
	# Copy safety.
	var copy_part := PartCatalog.get_part("booster_engine", "raptor_cluster")
	copy_part["thrust_n"] = 1.0
	var fresh_part := PartCatalog.get_part("booster_engine", "raptor_cluster")
	check(near(float(fresh_part.get("thrust_n", 0.0)), 18000000.0, 1e-3), "get_part returns an independent copy")
	var copy_parts := PartCatalog.get_parts("booster_engine")
	copy_parts.clear()
	check(PartCatalog.get_parts("booster_engine").size() == 5, "get_parts returns an independent copy")
	check(PartCatalog.get_part("booster_engine", "does_not_exist").is_empty(), "Unknown part returns empty")
	check(PartCatalog.get_part("unknown_category", "x").is_empty(), "Unknown category returns empty")

func check_baseline() -> void:
	var design := RocketDesign.default_design()
	check(design != null, "default_design returns a rocket")
	check(design.design_name == "Coastal Standard", "Default design name")
	check(near(design.booster_dry_mass_kg(), 72000.0), "Baseline booster dry mass")
	check(near(design.ship_dry_mass_kg(), 28000.0), "Baseline ship dry mass")
	check(near(design.stack_dry_mass_kg(), 100000.0), "Baseline stack dry mass")
	check(near(design.booster_propellant_kg(), 850000.0), "Baseline booster propellant")
	check(near(design.ship_propellant_kg(), 300000.0), "Baseline ship propellant")
	check(near(design.stack_propellant_kg(), 1150000.0), "Baseline stack propellant")
	check(near(design.booster_thrust_n(), 18000000.0, 0.1), "Baseline booster thrust")
	check(near(design.ship_thrust_n(), 13000000.0, 0.1), "Baseline ship thrust")
	check(near(design.stack_thrust_n(), 18000000.0, 0.1), "Baseline stack thrust")
	check(near(design.specific_impulse_s(), 330.0), "Baseline Isp")
	check(near(design.booster_height_m(), 70.0), "Baseline booster height")
	check(near(design.ship_height_m(), 50.0), "Baseline ship height")
	check(near(design.stack_height_m(), 120.0), "Baseline stack height")
	check(near(design.stack_wet_mass_kg(), 1250000.0), "Baseline wet mass")
	var expected_twr := 18000000.0 / (1250000.0 * 9.80665)
	check(near(design.twr(9.80665), expected_twr, 1e-6), "Baseline Earth TWR")
	check(near(design.twr(0.0), 0.0), "Zero gravity TWR")
	check(design.validate(9.80665).is_empty(), "Baseline design is valid on Earth")

func check_presets() -> void:
	var presets := RocketDesign.presets()
	check(presets.size() == 9, "Nine presets")
	var names: Array[String] = []
	var titan_ultra: RocketDesign = null
	for preset in presets:
		check(preset is RocketDesign, "Preset type")
		names.append(preset.design_name)
		var warnings: Array[String] = preset.validate(9.80665)
		if preset.design_name == "Tanker XL":
			check(not warnings.is_empty(), "Tanker XL cannot lift off on Earth")
		else:
			check(warnings.is_empty(), "Preset %s valid on Earth: %s" % [preset.design_name, str(warnings)])
		check(preset.stack_delta_v() > 0.0, "Preset %s has positive stack delta-v" % preset.design_name)
		check(preset.booster_delta_v() > 0.0, "Preset %s has positive booster delta-v" % preset.design_name)
		check(preset.ship_delta_v() > 0.0, "Preset %s has positive ship delta-v" % preset.design_name)
		if preset.design_name == "Titan Ultra":
			titan_ultra = preset
	for required in ["Coastal Standard", "Lunar Scout", "Interplanetary Heavy", "Cargo Hauler", "Titan Ultra", "Lightest", "Heaviest", "Orbit Runner", "Tanker XL"]:
		check(names.has(required), "Preset present: " + required)
	check(not names.has("Orbital Clipper"), "Orbital Clipper removed")
	check(titan_ultra != null, "Titan Ultra preset exists")
	if titan_ultra:
		check(titan_ultra.twr(24.79) >= 1.3, "Titan Ultra TWR >= 1.3 on Jupiter gravity (got %.3f)" % titan_ultra.twr(24.79))
		check(titan_ultra.validate(24.79).is_empty(), "Titan Ultra valid on Jupiter gravity: " + str(titan_ultra.validate(24.79)))
	# Preset part ids all exist.
	for preset in presets:
		for category in PartCatalog.get_categories():
			var id: String = preset.livery_id if category == "livery" else str(preset.get(category + "_id"))
			check(not PartCatalog.get_part(category, id).is_empty(), "Preset %s part exists: %s=%s" % [preset.design_name, category, id])

func check_math_and_validation() -> void:
	var design := RocketDesign.default_design()
	var expected_booster_dv := 330.0 * 9.80665 * log(1250000.0 / (1250000.0 - 0.95 * 850000.0))
	var expected_ship_dv := 345.0 * 9.80665 * log((28000.0 + 300000.0 + 100000.0) / (28000.0 + 0.05 * 300000.0 + 100000.0))
	var expected_stack_dv := expected_booster_dv + expected_ship_dv
	check(near(design.stack_delta_v(), expected_stack_dv, 0.1), "Stack delta-v formula")
	check(near(design.booster_delta_v(), expected_booster_dv, 0.1), "Booster delta-v formula")
	check(near(design.ship_delta_v(), expected_ship_dv, 0.1), "Ship delta-v formula")

	# More propellant raises delta-v.
	var bigger := RocketDesign.default_design()
	bigger.ship_tank_id = "long_600"
	check(bigger.stack_delta_v() > design.stack_delta_v(), "More ship propellant raises stack delta-v")
	check(bigger.ship_delta_v() > design.ship_delta_v(), "More ship propellant raises ship delta-v")

	# TWR scales inversely with gravity.
	check(near(design.twr(19.6133), design.twr(9.80665) * 0.5, 1e-6), "TWR halves when gravity doubles")

	# Weak design: tiny engine + biggest tanks cannot lift off.
	var weak := RocketDesign.default_design()
	weak.design_name = "Weak Test"
	weak.booster_engine_id = "kestrel_light"
	weak.booster_tank_id = "mega_1800"
	weak.ship_tank_id = "xl_1000"
	var weak_warnings := weak.validate(9.80665)
	check(not weak_warnings.is_empty(), "Weak design produces warnings")
	check(weak.twr(9.80665) < 1.0, "Weak design TWR below 1.0 (got %.3f)" % weak.twr(9.80665))
	check(has_warning_about(weak_warnings, "cannot lift off"), "Weak design warning says cannot lift off")
	check(weak.twr(24.79) < weak.twr(9.80665), "Weak design TWR drops on higher gravity")

	# Low margin (1.0 <= TWR < 1.2) warns but does not say cannot lift off.
	var marginal := RocketDesign.default_design()
	marginal.booster_engine_id = "kestrel_light"
	marginal.booster_tank_id = "heavy_1300"
	marginal.ship_tank_id = "short_150"
	var marginal_gravity := marginal.stack_thrust_n() / (marginal.stack_wet_mass_kg() * 1.1)
	var marginal_warnings := marginal.validate(marginal_gravity)
	check(marginal.twr(marginal_gravity) > 1.0 and marginal.twr(marginal_gravity) < 1.2, "Marginal design TWR in (1.0, 1.2)")
	check(has_warning_about(marginal_warnings, "low thrust-to-weight"), "Marginal design warns about low TWR")
	check(not has_warning_about(marginal_warnings, "cannot lift off"), "Marginal design can lift off")

	# Unknown part ids are reported and stats fall back without crashing.
	var broken := RocketDesign.default_design()
	broken.booster_engine_id = "warp_drive"
	broken.livery_id = "chrome"
	var broken_warnings := broken.validate(9.80665)
	check(has_warning_about(broken_warnings, "unknown booster_engine part"), "Unknown booster engine reported")
	check(has_warning_about(broken_warnings, "unknown livery part"), "Unknown livery reported")
	check(near(broken.booster_thrust_n(), 18000000.0, 0.1), "Unknown engine id falls back to default thrust")
	check(not broken.validate(9.80665).is_empty(), "Broken design invalid")

	# Parts with a negative gravity value are rejected.
	check(not design.validate(-1.0).is_empty(), "Negative gravity produces a warning")
	check(not design.validate(0.0).is_empty(), "Zero gravity produces a warning")

func check_serialization() -> void:
	var original: RocketDesign = null
	for preset in RocketDesign.presets():
		if preset.design_name == "Interplanetary Heavy":
			original = preset
	check(original != null, "Interplanetary Heavy preset available for roundtrip")
	if original == null:
		return
	var data := original.to_dict()
	var restored := RocketDesign.from_dict(data)
	for key in ["design_name", "booster_engine_id", "booster_tank_id", "ship_engine_id", "ship_tank_id", "nose_id", "fins_id", "livery_id"]:
		check(str(restored.get(key)) == str(original.get(key)), "Roundtrip field " + key)
	check(restored.to_dict() == data, "to_dict/from_dict roundtrip dictionary")
	check(near(restored.stack_wet_mass_kg(), original.stack_wet_mass_kg()), "Roundtrip wet mass")
	check(near(restored.stack_thrust_n(), original.stack_thrust_n()), "Roundtrip thrust")
	check(near(restored.twr(9.80665), original.twr(9.80665), 1e-9), "Roundtrip TWR")
	# Partial dict fills missing fields with defaults.
	var partial := RocketDesign.from_dict({"design_name": "Partial"})
	check(partial.design_name == "Partial", "Partial dict keeps name")
	check(partial.booster_engine_id == "raptor_cluster", "Partial dict fills default engine")
	check(partial.validate(9.80665).is_empty(), "Partial dict gives a valid default rocket")

func check_persistence() -> void:
	var test_name := "ZZ Rocket Check %d" % Time.get_ticks_usec()
	var saved := RocketDesign.default_design()
	saved.design_name = test_name
	saved.booster_engine_id = "merlin_heavy"
	saved.livery_id = "solar_flare"
	check(RocketDesign.save_design(saved), "save_design returns true")
	var loaded := RocketDesign.load_saved_designs()
	var found: RocketDesign = null
	for design in loaded:
		if design.design_name == test_name:
			found = design
	check(found != null, "Saved design loads back")
	if found:
		check(found.booster_engine_id == "merlin_heavy", "Saved design engine preserved")
		check(found.livery_id == "solar_flare", "Saved design livery preserved")
		check(found.to_dict() == saved.to_dict(), "Saved design roundtrip")
	# Upsert by name does not duplicate.
	saved.design_name = test_name
	saved.booster_tank_id = "heavy_1300"
	check(RocketDesign.save_design(saved), "Second save_design returns true")
	var matches := 0
	for design in RocketDesign.load_saved_designs():
		if design.design_name == test_name:
			matches += 1
			check(design.booster_tank_id == "heavy_1300", "Upsert updates existing design")
	check(matches == 1, "Upsert does not duplicate design")
	check(RocketDesign.delete_saved_design(test_name), "delete_saved_design returns true")
	var still_there := false
	for design in RocketDesign.load_saved_designs():
		if design.design_name == test_name:
			still_there = true
	check(not still_there, "Deleted design is gone")
	check(not RocketDesign.delete_saved_design(test_name), "Deleting a missing design returns false")
	check(not RocketDesign.save_design(null), "Saving null design returns false")
	var unnamed := RocketDesign.default_design()
	unnamed.design_name = "   "
	check(not RocketDesign.save_design(unnamed), "Saving blank design name returns false")
	# Safety: never leave the test entry behind even if an earlier check failed.
	RocketDesign.delete_saved_design(test_name)
