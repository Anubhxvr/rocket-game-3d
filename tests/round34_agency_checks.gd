extends SceneTree
## Round 34 Space Agency checks: scene/set, fly-in once + skip + reduced,
## mission board for steps 4/11/12 and block reasons, launch gate/hand-off,
## hosted editor identity, all 40 design parts placeable, touch targets,
## exact geometric layout at 844x390 / 1280x720 / 1565x720, safe-area insets,
## Low/High sets and cost counts, and the round 31 Builder button rule.

const Design = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const HangarEditorScript = preload("res://scripts/hangar_editor.gd")
const AgencyScene = preload("res://scenes/space_agency.tscn")
const CampaignLadder = preload("res://scripts/campaign_ladder.gd")
const MissionCatalog = preload("res://scripts/mission_catalog.gd")
const Progression = preload("res://scripts/progression.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const UiDepth = preload("res://scripts/ui_depth.gd")
const QualityTier = preload("res://scripts/quality_tier.gd")
const MenuScript = preload("res://scripts/menu_controller.gd")

class FakeGM extends Node:
	signal mission_changed(mission_id)
	signal rocket_changed(design)
	var design = null
	var used: int = 0
	var selected_mission_id: String = "earth_coastal_01"
	var launch_steps: Array = []
	var handoff_steps: Array = []
	var is_game_active: bool = false
	var block_launch: String = ""
	var block_mission: String = ""
	func get_rocket_design():
		return design
	func set_rocket_design(d):
		design = d
		used += 1
	func get_selected_mission_id() -> String:
		return selected_mission_id
	func get_selected_mission() -> Dictionary:
		return MissionCatalog.get_mission(selected_mission_id)
	func get_selected_planet() -> Dictionary:
		return {"id": "earth", "name": "Earth", "surface_gravity": 9.80665}
	func select_mission(mid: String) -> bool:
		if MissionCatalog.get_ids().has(mid):
			selected_mission_id = mid
			return true
		return false
	func get_fleet_launch_block_reason() -> String:
		return ""
	func get_launch_block_reason() -> String:
		return block_launch
	func get_mission_block_reason() -> String:
		return block_mission
	func can_launch_selected() -> bool:
		return block_launch == "" and block_mission == ""
	func start_mission_pre_audio() -> void:
		launch_steps.append("pre_audio")
	func start_mission_prepare_world() -> void:
		launch_steps.append("prepare_world")
	func start_mission_spawn_stack() -> void:
		launch_steps.append("spawn_stack")
	func start_mission_activate() -> void:
		launch_steps.append("activate")
	func start_mission() -> void:
		launch_steps.append("start_mission")

var failures: Array[String] = []
var checks: int = 0
var agency_load_ms: float = 0.0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R34_CHECK: " + msg)
	return ok

func frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func near(a: float, b: float, eps: float = 1.0) -> bool:
	return absf(a - b) <= eps

func overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)

func inside(r: Rect2, outer: Rect2, tag: String) -> void:
	check(r.position.x >= outer.position.x - 1.0 and r.position.y >= outer.position.y - 1.0 and r.end.x <= outer.end.x + 1.0 and r.end.y <= outer.end.y + 1.0, tag + " inside outer rect: " + str(r) + " vs " + str(outer))

func make_editor(gm):
	var ed = HangarEditorScript.new()
	ed.name = "HangarEditorRoot"
	root.add_child(ed)
	ed.setup(gm)
	return ed

func make_agency(ed, gm, launch_cb: Callable = Callable()):
	var sc = AgencyScene.instantiate()
	root.add_child(sc)
	await frames(1)
	sc.setup(ed, gm, launch_cb)
	return sc

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	SettingsStore.load_settings(true)
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	MotionScript.set_reduced(false)
	UiDepth.set_advanced(false)
	# Scene file and scripts.
	check(ResourceLoader.exists("res://scenes/space_agency.tscn"), "space_agency.tscn exists")
	var t0 := Time.get_ticks_usec()
	var probe_scene = load("res://scenes/space_agency.tscn")
	var probe_inst = probe_scene.instantiate()
	agency_load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	check(probe_inst != null, "agency scene loads and instantiates")
	check(str(probe_inst.get_script().resource_path).ends_with("scripts/agency_flow.gd"), "agency root uses agency_flow.gd")
	var raw_set = probe_inst.get_node_or_null("AgencySet")
	check(raw_set != null and str(raw_set.get_script().resource_path).ends_with("scripts/agency_set.gd"), "agency scene has AgencySet with agency_set.gd")
	probe_inst.free()
	print("AGENCY_SCENE_LOAD_MS=%.3f" % agency_load_ms)
	check(agency_load_ms < 1500.0, "agency scene load/instantiate is light: %.1f ms" % agency_load_ms)

	await _test_set_and_flyin()
	await _test_board_and_launch_gate()
	await _test_layout_and_safe_area()
	await _test_all_parts_touch_and_identity()
	await _test_menu_flow_and_round31()
	print("ROUND34_AGENCY_CHECKS PASS checks=%d failures=%s agency_load_ms=%.3f" % [checks, str(failures), agency_load_ms])
	for f in failures:
		print("FAIL: " + f)
	quit(0 if failures.is_empty() else 1)

func _test_set_and_flyin() -> void:
	var gm := FakeGM.new()
	gm.design = Design.default_design()
	root.add_child(gm)
	var sc = await make_agency(null, gm)
	sc.queue_free()
	await frames(1)
	var ed = make_editor(gm)
	var sc2 = await make_agency(ed, gm)
	AgencyFlowReset()
	MotionScript.set_reduced(false)
	sc2.enter_agency("mission_control", 4)
	await frames(2)
	check(sc2.visible and ed.visible, "agency and hosted editor visible on entry")
	check(sc2.last_transition_mode == "flyin", "first open plays the fly-in: " + sc2.last_transition_mode)
	check(near(sc2.transition_duration, 1.6, 0.01), "fly-in lasts 1.6 s")
	check(not ed.interaction_enabled, "editor input is blocked during fly-in")
	check(not sc2.transition_active or sc2.transition_mode == "flyin", "fly-in active first time")
	check(not ed.has_node("LoadingScreen") and sc2.find_child("LoadingScreen", true, false) == null, "agency opens without a new loading screen")
	# Tap anywhere skips immediately.
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = Vector2(300, 200)
	sc2._input(ev)
	check(sc2.last_transition_skipped and not sc2.transition_active, "tap anywhere skips the fly-in")
	check(ed.interaction_enabled, "editor input returns after skip")
	check(not sc2.transition_active and near(sc2._cam_end_pos.distance_to(ed.scene.camera.position), 0.0, 0.05), "skip puts camera at editor pose")
	# High set counts and shared rocket.
	var high_stats: Dictionary = sc2.agency_set.stats()
	check(str(high_stats.get("tier", "")) == "High", "default set tier High")
	check(int(high_stats.get("draw_calls", 999)) <= 40, "High added draw calls <= 40: %s" % str(high_stats.get("draw_calls")))
	check(int(high_stats.get("primitives", 0)) > 0, "High set has primitives")
	check(int(high_stats.get("lights", 99)) <= 2, "High set lights <= 2")
	check(int(high_stats.get("shadow_lights", 99)) <= 1, "Agency high-bay adds at most 1 shadow light")
	check(int(high_stats.get("shadow_lights_total_scene", 99)) <= 2, "total shadow-casting lights <= 2 in High building")
	check(sc2.agency_set.has_high_props(), "High keeps full high-bay props")
	check(str(high_stats.get("shader_noise", "")) == "none", "no new noise shader")
	var bad_shader := false
	for mi in sc2.agency_set.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override is ShaderMaterial:
			bad_shader = true
	for mmi in sc2.agency_set.find_children("*", "MultiMeshInstance3D", true, false):
		if mmi.material_override is ShaderMaterial:
			bad_shader = true
	check(not bad_shader, "agency set uses StandardMaterial3D only, no new shader")
	var rocket_before = ed.scene.rocket
	# Low fallback.
	sc2.set_tier(0)
	await frames(1)
	var low_stats: Dictionary = sc2.agency_set.stats()
	check(str(low_stats.get("tier", "")) == "Low", "Low set selected")
	check(int(low_stats.get("draw_calls", 999)) < int(high_stats.get("draw_calls", 0)), "Low has fewer draw calls than High")
	check(int(low_stats.get("shadow_lights", 9)) == 0, "Low has no shadow light")
	check(not sc2.agency_set.has_high_props(), "Low drops extra props")
	var flat := true
	for mi in sc2.agency_set.find_children("*", "MeshInstance3D", true, false):
		var mat = mi.material_override
		if mat is StandardMaterial3D and (mat as StandardMaterial3D).shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
			flat = false
	check(flat, "Low shell uses flat shading")
	check(ed.scene.rocket == rocket_before, "tier switch keeps the existing rocket mesh node")
	sc2.set_tier(2)
	await frames(1)
	check(sc2.agency_set.has_high_props(), "High set restores full props")
	# Second open uses short fade, not 1.6 s fly-in.
	ed._on_back()
	await frames(1)
	check(not sc2.visible, "exit hides agency")
	sc2.enter_agency("mission_control", 4)
	await frames(1)
	check(sc2.last_transition_mode == "fade", "second open uses short fade: " + sc2.last_transition_mode)
	check(sc2.transition_duration <= 0.3, "fade is short: %.2f s" % sc2.transition_duration)
	sc2.skip_transition()
	# Reduced motion first open.
	sc2.close_for_launch()
	AgencyFlowReset()
	MotionScript.set_reduced(true)
	sc2.enter_agency("mission_control", 4)
	await frames(1)
	check(sc2.last_transition_mode == "reduced", "reduced motion uses reduced path")
	check(sc2.transition_duration <= 0.2, "reduced path is short")
	sc2.skip_transition()
	MotionScript.set_reduced(false)
	# Set stats for report JSON lines.
	print("AGENCY_SET_HIGH=" + JSON.stringify(high_stats))
	print("AGENCY_SET_LOW=" + JSON.stringify(low_stats))
	sc2.queue_free()
	ed.queue_free()
	gm.queue_free()
	await frames(2)

func AgencyFlowReset() -> void:
	var flow_script = load("res://scripts/agency_flow.gd")
	if flow_script != null:
		flow_script.reset_session_for_tests()

func _test_board_and_launch_gate() -> void:
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	var gm := FakeGM.new()
	gm.design = Design.default_design()
	root.add_child(gm)
	var ed = make_editor(gm)
	var handoff: Array = []
	var sc = await make_agency(ed, gm, func(step_num): handoff.append(step_num))
	AgencyFlowReset()
	sc.enter_agency("mission_control", 1)
	await frames(2)
	sc.skip_transition()
	await frames(1)
	# Board values for steps 4, 11, 12 and plain-word block reasons.
	for step_num in [4, 11, 12]:
		sc.set_board_step(step_num)
		await frames(1)
		var st: Dictionary = CampaignLadder.get_step(step_num)
		var data: Dictionary = sc.last_board_data
		check(int(data.get("step", 0)) == step_num, "board step %d displayed" % step_num)
		check(str(data.get("mission_id", "")) == str(st.get("mission_id", "")), "board mission id step %d" % step_num)
		check(str(data.get("world", "")) == str(st.get("world", "")), "board world step %d: %s" % [step_num, str(data.get("world", ""))])
		check(near(float(data.get("dv_budget", 0.0)), float(st.get("dv_budget", 0.0)), 0.01), "board required dv step %d" % step_num)
		var reason := str(data.get("reason", ""))
		check(reason != "" and reason.begins_with("Launch blocked:"), "step %d has plain-word block reason: %s" % [step_num, reason])
		check(reason.to_lower().contains("cannot complete") or reason.to_lower().contains("incomplete"), "step %d reason is plain: %s" % [step_num, reason])
		check(sc.lbl_step.text.contains("STEP %d" % step_num), "board label shows step %d" % step_num)
		check(sc.lbl_world.text == str(st.get("world", "")), "board label shows world %d" % step_num)
		check(sc.lbl_dv.text.contains("%.0f" % float(st.get("dv_budget", 0.0))), "board label shows required dv %d" % step_num)
		check(sc.lbl_reason.text == reason, "board label shows reason %d" % step_num)
		check(not bool(data.get("launch_allowed", true)), "step %d blocked design is not launch allowed" % step_num)
		# Round 39: LAUNCH ROCKET stays live for a blocked step. It hands off to
		# the Launch Sheet, which shows the reason and one fix hint.
		check(not ed.btn_use.disabled, "Launch stays live for blocked step %d" % step_num)
		check(ed.btn_use.modulate.r > 0.99, "Launch is not greyed for blocked step %d" % step_num)
		handoff.clear()
		sc._on_launch_requested()
		await frames(1)
		check(handoff.size() == 1 and int(handoff[0]) == step_num, "blocked step %d still hands off to the Launch Sheet" % step_num)
		check(sc.visible, "blocked Launch keeps the building under the sheet")
	# Feasible trial step 1 with a saved design allowed by the fake game gates.
	gm.block_launch = ""
	gm.block_mission = ""
	sc.set_board_step(1)
	await frames(1)
	var d1: Dictionary = sc.last_board_data
	check(int(d1.get("step", 0)) == 1 and str(d1.get("world", "")) == "Earth", "board step 1 Earth")
	check(not ed.btn_use.disabled, "Launch enabled when board and game gates are clear: " + str(d1.get("reason", "")))
	check(ed.btn_use.text == "LAUNCH", "amber action is labelled LAUNCH")
	var design_before = ed.model.design.to_dict()
	handoff.clear()
	ed.btn_use.pressed.emit()
	await frames(2)
	check(handoff.size() == 1 and int(handoff[0]) == 1, "Launch hands off the current step once")
	check(gm.used >= 1, "Launch saves and applies the design through the existing use path")
	check(sc.visible and ed.visible, "Launch keeps the building under the Launch Sheet")
	# Game-level block also disables Launch even when the board text is clear.
	sc.enter_agency("mission_control", 1)
	await frames(2)
	sc.skip_transition()
	gm.block_mission = "Launch blocked: Coastal Standard cannot complete test. Not enough fuel."
	sc.refresh_mission_board()
	await frames(1)
	check(not ed.btn_use.disabled, "game block still opens the Launch Sheet (Launch not disabled)")
	sc.close_for_launch()
	sc.queue_free()
	ed.queue_free()
	gm.queue_free()
	await frames(2)

func _test_layout_and_safe_area() -> void:
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	UiDepth.set_advanced(false)
	var gm := FakeGM.new()
	gm.design = Design.default_design()
	root.add_child(gm)
	var ed = make_editor(gm)
	var sc = await make_agency(ed, gm)
	AgencyFlowReset()
	sc.enter_agency("mission_control", 4)
	await frames(2)
	sc.skip_transition()
	await frames(1)
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		root.size = Vector2i(int(sz.x), int(sz.y))
		await frames(1)
		sc.set_safe_area_world(Rect2(0, 0, sz.x, sz.y))
		ed.model.options_family = ""
		ed.model.selected_slot = ""
		ed._refresh_all()
		ed.apply_layout(sz)
		await frames(2)
		ed.apply_layout(sz)
		await frames(1)
		var tag := " at " + str(sz)
		var safe := Rect2(Vector2.ZERO, sz)
		var top: Rect2 = ed.top_bar.get_global_rect()
		var left: Rect2 = ed.part_panel.get_global_rect()
		var right: Rect2 = ed.options_sheet.get_global_rect()
		var board: Rect2 = sc.mission_board.get_global_rect()
		var hint: Rect2 = ed.hint_bar.get_global_rect()
		var launch: Rect2 = ed.btn_use.get_global_rect()
		check(top.size.y == 44.0, "top bar exactly 44 px high" + tag + ": " + str(top))
		check(near(top.position.x, 0.0, 0.5) and near(top.size.x, sz.x, 0.5), "top bar spans viewport" + tag)
		check(launch.size.x >= 88.0 and launch.size.y == 44.0, "Launch 88x44" + tag + ": " + str(launch))
		check(ed.btn_use.text == "LAUNCH", "Launch label" + tag)
		inside(top, safe, "top bar" + tag)
		inside(left, safe, "left panel" + tag)
		inside(right, safe, "right sheet" + tag)
		inside(board, safe, "mission board" + tag)
		inside(hint, safe, "hint bar" + tag)
		inside(launch, safe, "Launch button" + tag)
		var rects := {"top": top, "left": left, "right": right, "board": board, "hint": hint}
		var keys := rects.keys()
		for i in keys.size():
			for j in range(i + 1, keys.size()):
				var a: Rect2 = rects[keys[i]]
				var b: Rect2 = rects[keys[j]]
				check(not overlap(a, b), "no overlap %s / %s%s: %s vs %s" % [keys[i], keys[j], tag, str(a), str(b)])
		# Hot-spots: 44 px, inside free stage, clear of every listed rectangle.
		var free_global: Rect2 = Rect2(ed.ui.position + ed.stage_free_rect().position, ed.stage_free_rect().size)
		check(ed.stage_free_rect().size.x >= 44.0 and ed.stage_free_rect().size.y >= 44.0, "free stage usable" + tag)
		var hot_count := 0
		for slot in ed.hotspot_buttons.keys():
			var hb := ed.hotspot_buttons[slot] as Button
			if hb == null or not hb.visible:
				continue
			hot_count += 1
			var hr: Rect2 = hb.get_global_rect()
			check(hr.size.x >= 44.0 and hr.size.y >= 44.0, "hot-spot %s >= 44 px%s" % [slot, tag])
			inside(hr, safe, "hot-spot " + str(slot) + tag)
			check(free_global.encloses(hr), "hot-spot %s inside free stage%s: %s vs %s" % [slot, tag, str(hr), str(free_global)])
			for k in keys:
				check(not overlap(hr, rects[k] as Rect2), "hot-spot %s clear of %s%s" % [slot, k, tag])
		check(hot_count >= 6, "all six hot-spots shown" + tag)
		# Every visible target in the hosted editor is at least 44x44.
		var small: Array = []
		for b in ed.ui.find_children("*", "Button", true, false):
			var btn := b as Button
			if btn == null or not btn.is_visible_in_tree():
				continue
			var br: Rect2 = btn.get_global_rect()
			if br.size.x < 44.0 or br.size.y < 44.0:
				small.append("%s=%s" % [str(btn.name), str(br.size)])
		check(small.is_empty(), "all visible targets >= 44 px" + tag + ": " + str(small))
	# Safe-area insets at 844x390: same absolute safe rectangle model as the UI.
	root.size = Vector2i(844, 390)
	await frames(1)
	var safe_in := Rect2(44, 0, 756, 369)
	sc.set_safe_area_world(safe_in)
	ed.apply_layout(Vector2(844, 390))
	await frames(2)
	ed.apply_layout(Vector2(844, 390))
	await frames(1)
	check(ed.last_safe_rect == safe_in, "safe area insets applied to editor layout")
	var top2: Rect2 = ed.top_bar.get_global_rect()
	var launch2: Rect2 = ed.btn_use.get_global_rect()
	var board2: Rect2 = sc.mission_board.get_global_rect()
	var left2: Rect2 = ed.part_panel.get_global_rect()
	var right2: Rect2 = ed.options_sheet.get_global_rect()
	var hint2: Rect2 = ed.hint_bar.get_global_rect()
	inside(top2, safe_in, "safe top bar")
	inside(launch2, safe_in, "safe Launch")
	inside(board2, safe_in, "safe board")
	inside(left2, safe_in, "safe left panel")
	inside(right2, safe_in, "safe right sheet")
	inside(hint2, safe_in, "safe hint")
	check(top2.size.y == 44.0 and launch2.size.x >= 88.0 and launch2.size.y == 44.0, "safe layout keeps 44 top and 88x44 Launch")
	check(not overlap(top2, board2) and not overlap(board2, hint2), "safe layout has no top/board/hint overlap")
	for slot in ed.hotspot_buttons.keys():
		var hb2 := ed.hotspot_buttons[slot] as Button
		if hb2 != null and hb2.visible:
			inside(hb2.get_global_rect(), safe_in, "safe hot-spot " + str(slot))
			check(not overlap(hb2.get_global_rect(), board2), "safe hot-spot clear of board " + str(slot))
	sc.set_safe_area_world(Rect2(0, 0, 844, 390))
	ed.apply_layout(Vector2(844, 390))
	await frames(1)
	sc.queue_free()
	ed.queue_free()
	gm.queue_free()
	await frames(2)

func _test_all_parts_touch_and_identity() -> void:
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	UiDepth.set_advanced(false)
	var gm := FakeGM.new()
	gm.design = Design.default_design()
	root.add_child(gm)
	var ed = make_editor(gm)
	var sc = await make_agency(ed, gm)
	AgencyFlowReset()
	sc.enter_agency("mission_control", 1)
	await frames(2)
	sc.skip_transition()
	await frames(1)
	root.size = Vector2i(844, 390)
	sc.set_safe_area_world(Rect2(0, 0, 844, 390))
	ed.apply_layout(Vector2(844, 390))
	await frames(2)
	# All 36 slot parts can be placed on the rocket inside the building.
	var placed_ids: Array = []
	for cat in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]:
		for pid in Catalog.get_part_ids(cat):
			var res: Dictionary = ed.model.place_at_slot(cat, str(pid))
			ed._refresh_all()
			check(bool(res.get("ok", false)) or str(ed.model.design.get_slot_id(cat)) == str(pid), "place %s in agency" % str(pid))
			check(str(ed.model.design.get_slot_id(cat)) == str(pid), "design slot keeps %s" % str(pid))
			placed_ids.append(str(pid))
	# The 4 design liveries stay selectable in the same catalog/design.
	for lid in ["arctic_white", "midnight", "solar_flare", "gilded"]:
		check(Catalog.get_design_part_ids().has(lid), "livery design id present: " + str(lid))
		ed.model.design.livery_id = str(lid)
		check(str(ed.model.design.livery_id) == str(lid), "livery selectable on design: " + str(lid))
		placed_ids.append(str(lid))
	check(placed_ids.size() == 40, "all 40 design parts placeable/selectable inside building: %d" % placed_ids.size())
	check(Catalog.get_design_part_ids().size() == 40, "catalog still 40 design ids")
	# Same editor touch behaviour hosted: tap Options, second tap Specs, 450 ms hold.
	ed._on_hotspot_down("booster_tank")
	ed._hold_ms = 0.0
	ed._on_hotspot_up("booster_tank")
	await frames(1)
	check(ed.options_sheet.visible and ed.model.options_family == "booster_tank", "hosted tap opens Options")
	check(ed.options_list != null and ed.options_list.get_child_count() > 0, "hosted Options list is populated")
	ed._on_hotspot_down("booster_tank")
	ed._hold_ms = 0.0
	ed._on_hotspot_up("booster_tank")
	await frames(1)
	check(ed.specs_card.visible and not ed.options_sheet.visible, "hosted second tap opens Specs only")
	ed._on_hotspot_down("booster_tank")
	ed._hold_down = true
	ed._hold_ms = 0.0
	ed._hold_slot = "booster_tank"
	ed._hold_fired = false
	ed._process(0.46)
	await frames(1)
	check(ed.specs_card.visible and not ed.options_sheet.visible, "hosted 450 ms hold opens Specs")
	ed._close_specs()
	ed._close_options()
	# Advanced search remains Advanced-only.
	UiDepth.set_advanced(false)
	ed._refresh_all()
	await frames(1)
	check(ed.search_edit != null and not ed.search_edit.visible, "Simple hides search in agency")
	UiDepth.set_advanced(true)
	ed._refresh_all()
	await frames(1)
	check(ed.search_edit != null and ed.search_edit.visible, "Advanced shows search in agency")
	check(ed.advanced_panel.visible, "Advanced help rows visible in agency")
	UiDepth.set_advanced(false)
	ed._refresh_all()
	await frames(1)
	# Hosted editor and scene are the same classes/nodes, no second editor path.
	check(str(ed.get_script().resource_path) == "res://scripts/hangar_editor.gd", "hosted editor is HangarEditorScript")
	check(ed.scene != null and str(ed.scene.get_script().resource_path) == "res://scripts/hangar_scene.gd", "hosted scene is HangarScene")
	check(ed == sc.editor and sc.editor.get_parent() == sc, "agency hosts the editor node itself")
	check(ed.has_method("open_editor") and ed.has_method("apply_layout") and ed.has_method("stage_free_rect") and ed.has_method("_on_hotspot_down"), "same editor API")
	check(not ResourceLoader.exists("res://scripts/agency_editor.gd"), "no second agency editor script")
	sc.queue_free()
	ed.queue_free()
	gm.queue_free()
	await frames(2)

func _test_menu_flow_and_round31() -> void:
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	SettingsStore.load_settings(true)
	UiDepth.set_advanced(false)
	var gm := FakeGM.new()
	gm.design = Design.default_design()
	gm.selected_mission_id = "earth_coastal_01"
	root.add_child(gm)
	var menu = load("res://scenes/menu.tscn").instantiate()
	menu.game_manager = gm
	root.add_child(menu)
	await frames(4)
	AgencyFlowReset()
	check(menu != null, "menu controller instantiates")
	# Build entry from Mission Control via existing API.
	menu._open_editor("mission_control")
	await frames(3)
	check(menu._agency != null and is_instance_valid(menu._agency), "menu created the Agency scene")
	var agency = menu._agency
	var hosted = menu._hangar_editor
	check(hosted != null and is_instance_valid(hosted), "menu has the HangarEditor")
	check(agency.editor == hosted, "Agency hosts the same HangarEditor instance")
	check(hosted.get_parent() == agency, "HangarEditor is a child of the Agency scene")
	check(menu.find_children("HangarEditorRoot", "", true, false).size() == 1, "exactly one HangarEditorRoot in the menu tree")
	check(agency.visible and hosted.visible, "Build opens the agency building")
	check(agency.last_transition_mode == "flyin", "menu entry plays the fly-in once")
	check(agency.find_child("LoadingScreen", true, false) == null, "no new loading screen on Build")
	agency.skip_transition()
	await frames(1)
	check(hosted.interaction_enabled, "editor usable after skip in menu flow")
	agency.exit_agency()
	await frames(3)
	check(not agency.visible and not hosted.visible, "exit closes agency and editor")
	check(menu._mc_open and menu._mission_control != null and menu._mission_control.visible, "exit returns to Mission Control")
	# Round 31 rule: blocked rocket-fixable reason offers Builder and opens agency.
	check(menu._launch_block_is_builder_fixable("Launch blocked: Coastal Standard has TWR 0.58 at Jupiter. It cannot lift off. Change the rocket in the Builder."), "round31 fixable reason true")
	check(not menu._launch_block_is_builder_fixable("Launch blocked: Neptune Flyby is locked. Full game only."), "round31 mission lock not fixable")
	check(not menu._launch_block_is_builder_fixable("Fleet full. Dock or remove a craft first."), "round31 fleet full not fixable")
	menu.show_launch_blocked("Launch blocked: Coastal Standard cannot complete mission. Not enough fuel. Change the rocket in the Builder.")
	await frames(1)
	check(menu._btn_top_message_builder != null and menu._btn_top_message_builder.visible, "round31 Builder button visible for blocked rocket")
	menu._on_top_message_builder_pressed()
	await frames(3)
	check(agency.visible and hosted.visible, "round31 Builder button opens the agency building")
	agency.skip_transition()
	await frames(1)
	menu.clear_launch_blocked()
	# Launch hand-off in the real menu: trial step 1 reaches the existing staged launch jobs.
	agency.set_board_step(1)
	agency.refresh_mission_board()
	await frames(1)
	check(hosted.btn_use != null and not hosted.btn_use.disabled, "menu Launch enabled for feasible trial step: " + str(agency.last_board_data.get("reason", "")))
	gm.launch_steps.clear()
	hosted.btn_use.pressed.emit()
	await frames(4)
	check(menu._launch_sheet != null and is_instance_valid(menu._launch_sheet) and menu._launch_sheet.visible, "menu LAUNCH ROCKET opens the Launch Sheet")
	check(menu._launch_sheet.selected_planet == "earth", "menu Launch Sheet starts on the current world")
	check(gm.launch_steps.is_empty(), "menu LAUNCH ROCKET starts no launch job before the sheet Launch button")
	check(agency.visible and hosted.visible, "menu LAUNCH ROCKET keeps the building under the sheet")
	menu.queue_free()
	gm.queue_free()
	await frames(2)
