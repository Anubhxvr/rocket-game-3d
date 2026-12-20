extends SceneTree
## Headless checks for the Rocket Builder (hangar) UI.

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

class StubGameManager extends Node:
	var applied_design = null
	var design_to_return = null
	var planet: Dictionary = {
		"id": "earth",
		"name": "Earth",
		"surface_gravity": 9.80665,
		"recommended_twr": 1.2,
	}
	func get_selected_planet() -> Dictionary:
		return planet.duplicate(true)
	func set_rocket_design(design) -> void:
		applied_design = design
	func get_rocket_design():
		return design_to_return

func _find_label(root_node: Node, node_name: String) -> Label:
	return root_node.find_child(node_name, true, false) as Label

func _saved_names() -> Array:
	var names: Array = []
	for design in RocketDesign.load_saved_designs():
		names.append(design.design_name)
	return names

func _saved_by_name(design_name: String) -> RocketDesign:
	for design in RocketDesign.load_saved_designs():
		if design.design_name == design_name:
			return design
	return null

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	var builder = load("res://scenes/rocket_builder.tscn").instantiate()
	check(builder != null, "Builder scene failed to load")
	if builder == null:
		print("BUILDER_CHECKS FAIL failures=", failures)
		quit(1)
		return
	root.add_child(builder)
	var stub := StubGameManager.new()
	root.add_child(stub)
	await process_frame
	builder.setup(stub)
	check(not builder.visible, "Builder should start hidden")

	var closed_count := [0]
	builder.closed.connect(func() -> void: closed_count[0] += 1)

	builder.open_builder()
	await process_frame
	check(builder.visible, "Builder did not open")
	check(builder.get_current_design() != null, "get_current_design returned null")

	# 1. Every part has a touch-sized button.
	var part_count := 0
	for category in PartCatalog.get_categories():
		for part in PartCatalog.get_parts(category):
			part_count += 1
			var part_id := str(part.get("id", ""))
			var part_btn := builder.find_child("PartButton_%s_%s" % [category, part_id], true, false) as Button
			check(part_btn != null, "Missing part button %s/%s" % [category, part_id])
			if part_btn != null:
				check(part_btn.custom_minimum_size.y >= 44.0, "Part button too small: %s/%s" % [category, part_id])
				check(part_btn.focus_mode == Control.FOCUS_NONE, "Part button keeps keyboard focus: %s/%s" % [category, part_id])
	check(part_count == 41, "Expected 41 parts, found %d" % part_count)

	# 2. Header, stats labels, actions and preview exist.
	for node_name in ["LblTitle", "LineEditDesignName", "LblPlanetContext", "LblWetMass", "LblDryMass", "LblPropellant", "LblThrust", "LblTWR", "LblDeltaV", "LblHeight", "LblWarnings", "LblPreviewInfo", "Preview", "PresetList", "LblSavedStatus", "BtnSave", "BtnUse", "BtnClose", "BtnCloseTop", "LblStage1", "LblStage2", "LblTotalDV", "LblToOrbit", "LblWorldCap", "LblMissionList", "LblTankerPanel", "BtnPayloadToggle", "WorldChip_earth", "WorldChip_moon", "WorldChip_jupiter"]:
		check(builder.find_child(node_name, true, false) != null, "Missing builder node: " + node_name)
	var line_name := builder.find_child("LineEditDesignName", true, false) as LineEdit
	check(line_name != null and line_name.text == "Custom Rocket", "Default design name should be 'Custom Rocket', got: %s" % (line_name.text if line_name != null else "<missing>"))
	var lbl_planet := _find_label(builder, "LblPlanetContext")
	check(lbl_planet != null and lbl_planet.text.contains("Earth") and lbl_planet.text.contains("9.81"), "Planet context label wrong: %s" % (lbl_planet.text if lbl_planet != null else "<missing>"))

	# 3. Selecting a part updates the design, button highlight and stats.
	var lbl_wet := _find_label(builder, "LblWetMass")
	var lbl_twr := _find_label(builder, "LblTWR")
	var wet_before := lbl_wet.text if lbl_wet != null else ""
	var twr_before := lbl_twr.text if lbl_twr != null else ""
	builder.select_part("booster_tank", "heavy_1300")
	await process_frame
	var design: RocketDesign = builder.get_current_design()
	check(design.booster_tank_id == "heavy_1300", "select_part did not change booster tank")
	check(design.stack_propellant_kg() == 1600000.0, "Heavy tank propellant wrong: %s" % str(design.stack_propellant_kg()))
	var heavy_btn := builder.find_child("PartButton_booster_tank_heavy_1300", true, false) as Button
	check(heavy_btn != null and heavy_btn.button_pressed, "Selected part button is not highlighted")
	var standard_btn := builder.find_child("PartButton_booster_tank_standard_850", true, false) as Button
	check(standard_btn != null and not standard_btn.button_pressed, "Old part button stayed highlighted")
	check(lbl_wet != null and lbl_wet.text != wet_before and lbl_wet.text.contains("1731 t"), "Wet mass label did not update: %s" % (lbl_wet.text if lbl_wet != null else "<missing>"))
	check(lbl_twr != null and lbl_twr.text != twr_before, "TWR label did not update after tank change")
	check(lbl_twr != null and lbl_twr.text.contains("%.2f" % design.twr(9.80665)), "TWR label value mismatch: %s vs %.2f" % [lbl_twr.text if lbl_twr != null else "<missing>", design.twr(9.80665)])

	# 4. Selecting every category updates the right field.
	builder.select_part("booster_engine", "merlin_heavy")
	builder.select_part("ship_engine", "vacuum_9")
	builder.select_part("ship_tank", "long_600")
	builder.select_part("nose", "orbital_cap")
	builder.select_part("fins", "heavy_fins")
	builder.select_part("livery", "midnight")
	await process_frame
	design = builder.get_current_design()
	check(design.booster_engine_id == "merlin_heavy", "booster_engine not applied")
	check(design.ship_engine_id == "vacuum_9", "ship_engine not applied")
	check(design.ship_tank_id == "long_600", "ship_tank not applied")
	check(design.nose_id == "orbital_cap", "nose not applied")
	check(design.fins_id == "heavy_fins", "fins not applied")
	check(design.livery_id == "midnight", "livery not applied")
	builder.select_part("booster_engine", "does_not_exist")
	check(builder.get_current_design().booster_engine_id == "merlin_heavy", "Unknown part id must be ignored")

	# 5. A weak rocket shows a clear 'cannot lift off' warning.
	builder.select_part("booster_engine", "kestrel_light")
	builder.select_part("booster_tank", "mega_1800")
	await process_frame
	var lbl_warn := _find_label(builder, "LblWarnings")
	design = builder.get_current_design()
	check(design.twr(9.80665) < 1.0, "Weak design should have TWR < 1.0, got %.2f" % design.twr(9.80665))
	check(lbl_warn != null and lbl_warn.text.to_lower().contains("cannot take off"), "Weak design warning missing: %s" % (lbl_warn.text if lbl_warn != null else "<missing>"))

	# 6. Loading the Titan Ultra preset updates design, labels and preview text.
	var titan_btn := builder.find_child("PresetButton_titan_ultra", true, false) as Button
	check(titan_btn != null, "Missing PresetButton_titan_ultra")
	if titan_btn != null:
		titan_btn.emit_signal("pressed")
		await process_frame
		design = builder.get_current_design()
		check(design.design_name == "Titan Ultra", "Preset name not loaded: %s" % design.design_name)
		check(design.booster_engine_id == "jupiter_array", "Titan Ultra booster engine wrong")
		check(design.booster_tank_id == "heavy_1300", "Titan Ultra booster tank wrong")
		check(design.ship_engine_id == "titan_ship", "Titan Ultra ship engine wrong")
		check(design.ship_tank_id == "standard_300", "Titan Ultra ship tank wrong")
		check(design.twr(9.80665) > 1.0, "Titan Ultra TWR at Earth should be > 1")
		check(line_name != null and line_name.text == "Titan Ultra", "LineEdit did not show preset name")
		check(lbl_twr != null and lbl_twr.text.contains("%.2f" % design.twr(9.80665)), "TWR label wrong after preset: %s" % (lbl_twr.text if lbl_twr != null else "<missing>"))
		var lbl_info := _find_label(builder, "LblPreviewInfo")
		check(lbl_info != null and lbl_info.text.contains("Titan Ultra"), "Preview info did not update")
		check(lbl_warn != null and lbl_warn.text.contains("Reaches orbit on Earth, cannot leave"), "Titan Ultra should reach orbit but not leave: %s" % (lbl_warn.text if lbl_warn != null else "<missing>"))
		check(builder.find_child("PartButton_booster_engine_jupiter_array", true, false) is Button and (builder.find_child("PartButton_booster_engine_jupiter_array", true, false) as Button).button_pressed, "Preset did not highlight selected part buttons")

	# 7. Save a uniquely named test design, verify it persists, then clean up.
	var suffix := str(Time.get_ticks_msec())
	var save_name := "Builder Test %s" % suffix
	line_name.text = save_name
	line_name.text_changed.emit(save_name)
	await process_frame
	check(builder.get_current_design().design_name == save_name, "Design name did not follow the LineEdit")
	var btn_save := builder.find_child("BtnSave", true, false) as Button
	check(btn_save != null, "Missing BtnSave")
	if btn_save != null:
		btn_save.emit_signal("pressed")
		await process_frame
	check(_saved_names().has(save_name), "Saved design missing from user://rockets.cfg")
	var saved := _saved_by_name(save_name)
	check(saved != null and saved.booster_engine_id == "jupiter_array" and saved.design_name == save_name, "Saved design content wrong")
	var lbl_status := _find_label(builder, "LblSavedStatus")
	check(lbl_status != null and lbl_status.text.contains("Saved"), "Saved status message missing: %s" % (lbl_status.text if lbl_status != null else "<missing>"))
	var saved_btn_name := "SavedButton_" + save_name.to_lower().replace(" ", "_")
	check(builder.find_child(saved_btn_name, true, false) != null, "Saved design button missing: " + saved_btn_name)

	# 8. Edit and Use Rocket: stub receives a copy of the design, closed fires, overlay hides.
	builder.select_part("nose", "cargo_blunt")
	var use_name := "Builder Test Use %s" % suffix
	line_name.text = use_name
	line_name.text_changed.emit(use_name)
	await process_frame
	var closed_before: int = closed_count[0]
	var btn_use := builder.find_child("BtnUse", true, false) as Button
	check(btn_use != null, "Missing BtnUse")
	if btn_use != null:
		btn_use.emit_signal("pressed")
		await process_frame
	check(stub.applied_design != null, "Use Rocket did not call set_rocket_design")
	if stub.applied_design != null:
		check(stub.applied_design.design_name == use_name, "Applied design name wrong: %s" % str(stub.applied_design.design_name))
		check(stub.applied_design.nose_id == "cargo_blunt", "Applied design part edit missing")
		check(stub.applied_design.booster_engine_id == "jupiter_array", "Applied design lost preset parts")
		check(stub.applied_design != builder.get_current_design(), "Applied design should be a copy, not the live editor resource")
	check(closed_count[0] == closed_before + 1, "closed signal did not fire on Use Rocket")
	check(not builder.visible, "Builder did not hide after Use Rocket")
	check(_saved_names().has(use_name), "Use Rocket did not save the design")

	# 9. close_builder hides and emits closed; saved test entries cleaned up.
	RocketDesign.delete_saved_design(save_name)
	RocketDesign.delete_saved_design(use_name)
	check(not _saved_names().has(save_name) and not _saved_names().has(use_name), "Saved test designs were not cleaned up")

	builder.open_builder()
	await process_frame
	check(builder.visible, "Builder did not reopen")
	# After Use, the editor reseeds from the selected rocket when it is not dirty.
	stub.design_to_return = RocketDesign.default_design()
	builder._dirty = false
	builder.open_builder()
	await process_frame
	check(builder.get_current_design().design_name == "Coastal Standard", "Open builder did not seed from game_manager.get_rocket_design: %s" % builder.get_current_design().design_name)
	check(line_name.text == "Coastal Standard", "LineEdit not synced after seeding")
	# User edits must survive close/reopen.
	builder.select_part("ship_tank", "short_150")
	builder.close_builder()
	await process_frame
	check(not builder.visible, "close_builder did not hide")
	builder.open_builder()
	await process_frame
	check(builder.get_current_design().ship_tank_id == "short_150", "User edits were lost on reopen")
	builder.close_builder()

	builder.queue_free()
	stub.queue_free()
	await process_frame
	print("BUILDER_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
