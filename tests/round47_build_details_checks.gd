extends SceneTree
## Round 47 checks: live hangar ship readout, quiet save note and idle camera drift.
## Proves launch-sheet parity for saved designs, stale "..." values with a forced
## slow evaluation, Simple/Advanced content, save writes and fade, exact drift
## timing/speed gates, headless silence, and paired frame work vs a5db0d1.

const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const MotionScript = preload("res://scripts/motion.gd")
const Design = preload("res://scripts/rocket_design.gd")
const RocketMath = preload("res://scripts/rocket_math.gd")
const LaunchPlan = preload("res://scripts/launch_plan.gd")
const BuildReadout = preload("res://scripts/build_readout.gd")
const IdleDrift = preload("res://scripts/idle_camera_drift.gd")
const HangarEditorCode = preload("res://scripts/hangar_editor.gd")
const TitleSceneCode = preload("res://scripts/title_scene.gd")
const UiDepth = preload("res://scripts/ui_depth.gd")
const Model = preload("res://scripts/hangar_editor_model.gd")

const BASE_COMMIT := "a5db0d1fcef45a9dab4d8dd045fb1a0ffc67a42b"
const PAIR_PROBE := "tools/round47_perf_probe.gd"
const PAIR_STEPS := ["menu_idle_ms", "hangar_ms", "pad_idle_ms", "powered_ascent_ms"]
const PAIR_TRIALS := 5
const LIMIT_PERCENT := 5.0

class FakeGM extends RefCounted:
	var design = null
	var used: int = 0
	func get_rocket_design():
		return design
	func set_rocket_design(d) -> void:
		design = d
		used += 1

var failures: Array[String] = []
var checks: int = 0
var main: Node = null
var readout_rows: Array = []
var payload_rows: Array = []
var save_counts: Dictionary = {}
var drift_rows: Dictionary = {}
var old_tests_updated: Array = [{
	"file": "tests/round32_editor_touch_checks.gd",
	"reason": "SAVE status now reads SAVED as the round 47 fading note; the old Saved expectation was changed by the new save feedback requirement.",
}]
var paired_summary: Dictionary = {}
var paired_pairs: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R47_CHECK: " + msg)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _empty_seed():
	var seed = Design.default_design()
	for slot in Model.SOCKET_ORDER:
		seed.set_slot_id(str(slot), "")
	return seed

func _make_editor(seed_design):
	var gm := FakeGM.new()
	gm.design = seed_design
	var ed = HangarEditorCode.new()
	root.add_child(ed)
	ed.setup(gm)
	ed.open_editor(Design.from_dict(seed_design.to_dict()))
	await _frames(4)
	ed.apply_layout(Vector2(844, 390))
	await _frames(2)
	return [ed, gm]

func _free_editor(ed) -> void:
	if ed != null and is_instance_valid(ed):
		ed._close_editor()
		ed.queue_free()
	await _frames(2)

func _near(a: float, b: float, eps: float = 0.000001) -> bool:
	return absf(a - b) <= eps

# ------------------------------------------------------------ launch parity

func _test_saved_design_parity(menu, gm) -> void:
	var names: Array = []
	var presets: Array = Design.presets()
	for i in 3:
		var src = presets[i * 2]
		var d = Design.from_dict(src.to_dict())
		d.design_name = "R47 Saved %d %s" % [i + 1, str(src.design_name)]
		names.append(d.design_name)
		check(SaveStore.save_design(d), "saved design %d writes" % [i + 1])
	var saved_rows: Array = []
	for row in SaveStore.design_dicts():
		if names.has(str((row as Dictionary).get("design_name", ""))):
			saved_rows.append(row)
	check(saved_rows.size() == 3, "three round 47 saved designs round-trip from SaveStore")
	for raw in saved_rows:
		var d = Design.from_dict((raw as Dictionary).duplicate(true))
		gm.set_rocket_design(Design.from_dict(d.to_dict()))
		menu.open_launch_sheet("earth_orbit_01", "title")
		await _frames(4)
		var ls = menu._launch_sheet
		check(ls != null and is_instance_valid(ls) and ls.visible, "launch sheet visible for " + d.design_name)
		if ls == null:
			continue
		ls.selected_planet = "earth"
		ls.mission_override = ""
		ls.refresh()
		UiDepth.set_advanced(true)
		ls.refresh()
		var ev: Dictionary = ls._last_eval
		var vals: Dictionary = BuildReadout.evaluate(d)
		var simple: String = BuildReadout.format_value(vals, false)
		var advanced: String = BuildReadout.format_value(vals, true)
		var launch_dv_text := "Rocket delta-v  %.0f m/s" % float(ev.get("have_dv", 0.0))
		var launch_payload := float(LaunchPlan.mission_def("earth_orbit_01").get("payload_kg", 0.0))
		check(vals.dv_mps == float(ev.get("have_dv", 0.0)), "readout delta-v is exactly launch-sheet have_dv for %s: %.12f vs %.12f" % [d.design_name, float(vals.dv_mps), float(ev.get("have_dv", 0.0))])
		check(ls.lbl_advanced.text.contains(launch_dv_text), "launch sheet advanced text matches readout at the last displayed digit for %s: %s" % [d.design_name, launch_dv_text])
		check(advanced.contains("DELTA-V %.0f m/s" % float(ev.get("have_dv", 0.0))), "advanced readout shows the same delta-v text for " + d.design_name)
		check(vals.destination == "EARTH ORBIT" and str(vals.mission_id) == "earth_orbit_01", "readout names pre-selected Earth Orbit destination for " + d.design_name)
		check(_near(float(vals.payload_kg), launch_payload), "readout payload matches launch sheet mission payload for " + d.design_name)
		check(simple.contains("EARTH ORBIT") and simple.contains("payload %.0f kg" % launch_payload), "Simple readout labels destination and payload for " + d.design_name)
		var leak: bool = simple.contains(" DRY ") or simple.contains(" WET ") or simple.contains("(S1 ") or simple.contains(" S1 ")
		check(not leak, "Simple readout hides dry, wet and per-stage split for " + d.design_name)
		check(advanced.contains(" DRY ") and advanced.contains(" WET ") and advanced.contains("(S1 ") and advanced.contains(" S2 "), "Advanced readout adds dry, wet and per-stage split for " + d.design_name)
		check(_near(float(vals.stage1_dv_mps) + float(vals.stage2_dv_mps), float(vals.dv_mps), 0.0001), "stage split adds up to total delta-v for " + d.design_name)
		check(not simple.contains("\n") and not advanced.contains("\n"), "readout stays on one line for " + d.design_name)
		readout_rows.append({
			"design": d.design_name, "destination": vals.destination,
			"payload_kg": float(vals.payload_kg),
			"mass_t": snappedf(float(vals.mass_kg) / 1000.0, 0.01),
			"dry_t": snappedf(float(vals.dry_mass_kg) / 1000.0, 0.01),
			"wet_t": snappedf(float(vals.wet_mass_kg) / 1000.0, 0.01),
			"stages": int(vals.stage_count),
			"launch_sheet_dv_mps": float(ev.get("have_dv", 0.0)),
			"readout_dv_mps": float(vals.dv_mps),
			"launch_sheet_display": launch_dv_text,
			"readout_advanced": advanced,
		})
		print("R47_PARITY design=%s dv_readout=%.12f dv_launch=%.12f mass_t=%.1f stages=%d" % [d.design_name, float(vals.dv_mps), float(ev.get("have_dv", 0.0)), float(vals.mass_kg) / 1000.0, int(vals.stage_count)])
		menu._close_launch_sheet()
		await _frames(2)
	UiDepth.set_advanced(false)
	# Payload sensitivity, computed on the same existing launch-sheet formulas.
	var coastal = Design.from_dict(presets[0].to_dict())
	var mdef0: Dictionary = LaunchPlan.mission_def("earth_orbit_01")
	var mdef100: Dictionary = mdef0.duplicate(true)
	mdef100["payload_kg"] = RocketMath.PAYLOAD_DEFAULT
	var dv0: float = LaunchPlan.have_dv(coastal, mdef0)
	var dv100: float = LaunchPlan.have_dv(coastal, mdef100)
	payload_rows.append({
		"design": coastal.design_name, "destination": "EARTH ORBIT",
		"launch_sheet_payload_kg": float(mdef0.get("payload_kg", 0.0)),
		"launch_sheet_dv_mps": dv0,
		"alternate_payload_kg": float(mdef100.get("payload_kg", 0.0)),
		"alternate_dv_mps": dv100,
		"changes_with_payload": absf(dv100 - dv0) > 0.001,
	})
	check(absf(dv100 - dv0) > 0.001, "delta-v changes when mission payload changes")
	print("R47_PAYLOAD design=%s dv_payload_0=%.4f dv_payload_100t=%.4f changed=%s" % [coastal.design_name, dv0, dv100, str(absf(dv100 - dv0) > 0.001)])

# ------------------------------------------------------------ readout states

func _test_readout_states() -> void:
	UiDepth.set_advanced(false)
	BuildReadout.eval_delay_frames = 0
	var empty = _empty_seed()
	var made = await _make_editor(empty)
	var ed = made[0]
	check(ed.readout_label != null and ed.readout_label.is_visible_in_tree(), "hangar readout exists and is visible")
	check(ed.readout_label.get_theme_font_size("font_size") >= 10, "hangar readout font is at least 10 px")
	check(not ed.is_readout_pending() and ed.get_readout_text().contains("EARTH ORBIT") and ed.get_readout_text().contains("payload 0 kg"), "initial readout labels destination and payload")
	check(ed.get_readout_text().contains("MASS ...") or ed.get_readout_text().contains("MASS 0 t"), "empty design readout is truthful for zero parts")
	check(ed.get_readout_text().contains(" STAGES"), "Simple readout shows stages")
	var simple_h: float = ed.readout_label.size.y
	await _free_editor(ed)
	# Use a complete stack so every edit has real masses and delta-v.
	made = await _make_editor(Design.default_design())
	ed = made[0]
	var v0: Dictionary = ed.get_readout_value()
	check(not ed.is_readout_pending() and float(v0.dv_mps) > 0.0, "complete design readout starts valid")
	check(ed.get_readout_text().contains("DELTA-V %.0f m/s" % float(v0.dv_mps)) and ed.get_readout_text().contains("MASS %.0f t" % (float(v0.mass_kg) / 1000.0)), "readout text shows mass and delta-v")
	# Swap booster engine variant: mass and delta-v change.
	var old_boost: String = ed.model.design.booster_engine_id
	var new_boost := "merlin_heavy" if old_boost != "merlin_heavy" else "raptor_cluster"
	ed._on_variant_pressed("booster_engine", new_boost)
	var v1: Dictionary = ed.get_readout_value()
	check(ed.model.design.booster_engine_id == new_boost and not ed.is_readout_pending(), "variant swap updates readout")
	check(float(v1.dv_mps) != float(v0.dv_mps) and ed.get_readout_text().contains("delta-v "), "swap shows a delta-v change")
	# Place a different tank: mass and delta-v change, change line matches.
	ed._on_search_tile("booster_tank", "heavy_1300")
	var v2: Dictionary = ed.get_readout_value()
	check(ed.model.design.booster_tank_id == "heavy_1300" and not ed.is_readout_pending(), "tank placement updates readout immediately")
	check(float(v2.mass_kg) > float(v1.mass_kg), "heavier tank placement raises mass and updates readout")
	check(ed.get_readout_text().contains("DELTA-V %.0f m/s" % float(v2.dv_mps)) and ed.get_readout_text().contains("MASS %.0f t" % (float(v2.mass_kg) / 1000.0)), "readout text shows new mass and delta-v after placement")
	var expected_dv_change := int(round(float(v2.dv_mps) - float(v1.dv_mps)))
	check(ed.get_readout_text().contains("delta-v %s m/s" % (("+%d" % expected_dv_change) if expected_dv_change > 0 else str(expected_dv_change))), "readout change matches delta-v difference after placement")
	# Remove selected part: stack incomplete, delta-v drops to zero, change is negative.
	ed._select_slot("booster_tank")
	ed._refresh_all()
	ed._on_remove()
	var v3: Dictionary = ed.get_readout_value()
	check(ed.model.design.booster_tank_id == "" and not ed.is_readout_pending(), "removal updates readout")
	check(float(v3.mass_kg) < float(v2.mass_kg) and ed.get_readout_text().contains("delta-v -"), "removal shows a negative delta-v change")
	# Undo restores the previous numbers.
	ed._on_undo()
	var v4: Dictionary = ed.get_readout_value()
	check(ed.get_readout_text().contains("DELTA-V %.0f m/s" % float(v2.dv_mps)) and _near(float(v4.dv_mps), float(v2.dv_mps), 0.0001), "undo restores readout value")
	check(ed.get_readout_text().contains("delta-v +"), "undo shows a positive delta-v change")
	# Forced slow evaluation on a further edit.
	var before: Dictionary = ed.get_readout_value()
	var before_dv: float = float(before.dv_mps)
	var before_mass_t: float = float(before.mass_kg) / 1000.0
	var stale_old_text: String = "%.0f m/s" % before_dv
	BuildReadout.eval_delay_frames = 2
	ed._on_search_tile("booster_tank", "standard_850")
	check(ed.is_readout_pending(), "forced slow evaluation starts pending")
	var pending_text: String = ed.get_readout_text()
	check(pending_text.contains("DELTA-V ...") and pending_text.contains("MASS ...") and pending_text.contains("STAGES ..."), "pending readout uses ... for every changed value: " + pending_text)
	check(not pending_text.contains("DELTA-V %.0f m/s" % before_dv) and not pending_text.contains("MASS %.0f t" % before_mass_t), "pending readout never shows the previous value for a changed design: " + pending_text)
	check(pending_text.contains("delta-v ... m/s"), "pending readout marks the change as unknown")
	await _frames(1)
	check(ed.is_readout_pending() and ed.get_readout_text().contains("DELTA-V ..."), "readout stays stale after one slow frame")
	await _frames(3)
	check(not ed.is_readout_pending(), "slow evaluation finishes after the forced delay")
	var after: Dictionary = ed.get_readout_value()
	var after_text: String = ed.get_readout_text()
	check(not after_text.contains("...") and after_text.contains("DELTA-V %.0f m/s" % float(after.dv_mps)), "slow evaluation then shows the real new numbers")
	check(after_text == BuildReadout.format_value(after, false, BuildReadout.change_between(before, after)), "readout text equals the shared formatter after slow evaluation")
	BuildReadout.eval_delay_frames = 0
	# Advanced adds dry, wet and stage split; Simple hides them. One label only.
	UiDepth.set_advanced(true)
	ed._advanced = true
	ed._refresh_all()
	var adv_text: String = ed.get_readout_text()
	check(adv_text.contains(" DRY ") and adv_text.contains(" WET ") and adv_text.contains("(S1 ") and adv_text.contains(" S2 "), "Advanced readout shows dry, wet and per-stage split")
	check(not adv_text.contains("\n") and ed.readout_label.size.y == simple_h, "Advanced readout stays one line with fixed height")
	check(ed.model.design.is_complete() and int(ed.get_readout_value().stage_count) == 2, "complete stack reports two stages")
	UiDepth.set_advanced(false)
	ed._advanced = false
	ed._refresh_all()
	var simple_text: String = ed.get_readout_text()
	check(simple_text.contains("MASS ") and simple_text.contains("DELTA-V ") and simple_text.contains(" STAGES") and not simple_text.contains(" DRY ") and not simple_text.contains(" WET ") and not simple_text.contains(" S1 "), "Simple readout shows only mass, delta-v and stages")
	check(ed.readout_label.size.y == simple_h, "Simple and Advanced keep the same one-line height")
	await _free_editor(ed)

# ------------------------------------------------------------ save note / counts / drift

func _test_save_note_and_counts() -> void:
	UiDepth.set_advanced(false)
	SaveStore.delete_file()
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	var made = await _make_editor(Design.default_design())
	var ed = made[0]
	ed.model.design.design_name = "R47 Save Count Rocket"
	ed._refresh_readout()
	check(not ed.is_save_note_active() and ed.status_label.text != "SAVED", "opening editor does not show SAVED")
	ed._refresh_all()
	ed.apply_layout(Vector2(844, 390))
	check(not ed.is_save_note_active() and ed.status_label.text != "SAVED", "layout and readout refreshes do not show SAVED")
	var baseline_writes := 0
	var before_save_count: int = ed.get_save_write_count()
	# 1. First SAVE: real write + SAVED note.
	ed._on_save()
	baseline_writes += 1
	check(ed.get_save_write_count() == before_save_count + 1, "first SAVE writes once")
	check(ed.status_label.text == "SAVED" and ed.is_save_note_active(), "first real save shows SAVED")
	# 2. Same SAVE again: no write, no SAVED note.
	ed._on_save()
	baseline_writes += 1
	check(ed.get_save_write_count() == before_save_count + 1, "unchanged SAVE does not write again")
	check(ed.status_label.text != "SAVED" and not ed.is_save_note_active(), "unchanged SAVE shows no SAVED note")
	# 3. Change + SAVE: real write, then fade and remove.
	ed._on_variant_pressed("booster_engine", "merlin_heavy")
	ed._on_save()
	baseline_writes += 1
	check(ed.get_save_write_count() == before_save_count + 2, "changed SAVE writes once")
	check(ed.status_label.text == "SAVED" and ed.is_save_note_active(), "changed SAVE shows SAVED")
	ed._process(0.5)
	check(ed.is_save_note_active() and ed.status_label.modulate.a > 0.99, "SAVED holds before the fade")
	ed._process(0.30)
	var mid_alpha: float = ed.status_label.modulate.a
	check(ed.is_save_note_active() and mid_alpha > 0.0 and mid_alpha < 1.0, "SAVED fades out")
	ed._process(0.25)
	check(not ed.is_save_note_active() and ed.status_label.text == "" and _near(ed.status_label.modulate.a, 1.0), "SAVED is removed after about one second")
	check(ed.status_label.find_children("*", "Control", true, false).is_empty(), "no extra nodes stay on screen after SAVED fades")
	# 4. Drift, hint and readout refresh do not write.
	var writes_before_idle: int = ed.get_save_write_count()
	IdleDrift.test_force_runtime = true
	SettingsStore.set_reduce_motion(false)
	ed.scene.advance_drift(8.0)
	ed.scene.advance_drift(0.2)
	ed._refresh_hint()
	ed._refresh_readout()
	ed.apply_layout(Vector2(960, 540))
	await _frames(2)
	check(ed.get_save_write_count() == writes_before_idle, "drift, hint, readout and layout refresh never save")
	check(not ed.is_save_note_active(), "drift and refresh never show SAVED")
	# 5. USE on an unchanged saved design does not write.
	ed._on_use()
	baseline_writes += 1
	await _frames(2)
	check(ed.get_save_write_count() == before_save_count + 2, "USE on unchanged design does not write again")
	save_counts = {
		"actions": ["SAVE first", "SAVE unchanged", "edit + SAVE", "USE unchanged saved design"],
		"baseline_writes_before_round47": baseline_writes,
		"round47_actual_writes": ed.get_save_write_count(),
		"note": "Before count is the old behavior: every SAVE and every successful USE wrote. After count is real editor write calls in the test sequence.",
		"status_after_fade": "empty, modulate alpha reset to 1",
	}
	print("R47_SAVE_COUNTS before_baseline=%d after_actual=%d" % [baseline_writes, ed.get_save_write_count()])
	ed.queue_free()
	await _frames(2)
	# 6. Boot-like open and layout refresh never show SAVED.
	SaveStore.save_design(Design.default_design())
	var made2 = await _make_editor(Design.default_design())
	var ed2 = made2[0]
	ed2._refresh_all()
	ed2.apply_layout(Vector2(844, 390))
	check(not ed2.is_save_note_active() and ed2.status_label.text != "SAVED", "boot restore style open and layout refresh never show SAVED")
	await _free_editor(ed2)

func _test_drift() -> void:
	# Headless default: no drift and no hangar timer.
	IdleDrift.test_force_runtime = false
	SettingsStore.set_reduce_motion(false)
	var made = await _make_editor(Design.default_design())
	var ed = made[0]
	var scene = ed.scene
	check(scene._drift_timer == null, "headless hangar creates no drift timer")
	scene.advance_drift(IdleDrift.IDLE_DELAY_S)
	scene.advance_drift(1.0)
	check(not scene.is_drifting() and _near(scene.drift_angle_rad(), 0.0), "headless hangar never starts drift")
	var title0 = TitleSceneCode.new()
	root.add_child(title0)
	await _frames(2)
	title0.set_active(true)
	title0.advance_drift(IdleDrift.IDLE_DELAY_S)
	title0.advance_drift(1.0)
	check(not title0.is_drifting() and _near(title0.drift_angle_rad(), 0.0), "headless title never starts drift")
	title0.queue_free()
	await _frames(2)
	# Exercise timing and gates with the test-only runtime override.
	IdleDrift.test_force_runtime = true
	SettingsStore.set_reduce_motion(false)
	MotionScript.set_reduced(false)
	scene.set_drift_enabled(true)
	scene.set_interaction_busy(false)
	scene.note_activity()
	# Starts only after idle delay.
	scene.advance_drift(4.0)
	check(not scene.is_drifting() and _near(scene.drift_angle_rad(), 0.0), "hangar drift does not start at 4 s")
	scene.advance_drift(IdleDrift.IDLE_DELAY_S - 4.1)
	check(not scene.is_drifting() and _near(scene.drift_angle_rad(), 0.0), "hangar drift does not start before the idle delay")
	scene.advance_drift(0.2)
	check(scene.is_drifting() and _near(scene.drift_angle_rad(), 0.0), "hangar drift starts after the idle delay with no jump")
	for i in 10:
		scene.advance_drift(0.1)
	var angle_h: float = scene.drift_angle_rad()
	check(angle_h > 0.0 and angle_h <= scene.drift_max_speed_rad_s() * 1.0 + 0.00001, "hangar drift angle after 1 s stays within the pinned maximum speed: %.6f rad" % angle_h)
	check(scene.drift_max_speed_rad_s() <= IdleDrift.MAX_ANGULAR_SPEED_RAD_S and IdleDrift.MAX_ANGULAR_SPEED_RAD_S <= 0.012, "hangar drift maximum angular speed is pinned slow: %.4f rad/s" % scene.drift_max_speed_rad_s())
	# First key input stops at once with no jump.
	var pos_before: Vector3 = scene.camera.position
	var angle_before: float = scene.drift_angle_rad()
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.physical_keycode = KEY_A
	key.pressed = true
	ed._input(key)
	check(not scene.is_drifting() and _near(scene.drift_wait_s(), 0.0), "first key input stops hangar drift at once")
	check(_near(scene.drift_angle_rad(), angle_before, 0.0000001) and scene.camera.position.distance_to(pos_before) < 0.0001, "stopping hangar drift causes no jump")
	scene.advance_drift(0.5)
	check(not scene.is_drifting() and _near(scene.drift_angle_rad(), angle_before, 0.0000001), "no drift motion after stop until a new idle delay")
	# Any touch stops at once.
	scene.advance_drift(IdleDrift.IDLE_DELAY_S)
	scene.advance_drift(0.1)
	check(scene.is_drifting(), "hangar drift restarts after a fresh idle delay")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(400, 200)
	touch.pressed = true
	ed._input(touch)
	check(not scene.is_drifting(), "first touch stops hangar drift at once")
	ed._end_touch_primary(Vector2(400, 200), false)
	ed._reset_touch_state()
	# While part is held (hot-spot hold).
	scene.note_activity()
	scene.advance_drift(IdleDrift.IDLE_DELAY_S)
	scene.advance_drift(0.1)
	check(scene.is_drifting(), "hangar drift active before part hold")
	ed._on_hotspot_down("nose")
	check(scene._interaction_busy and not scene.is_drifting(), "holding a placed part stops hangar drift")
	var held_angle: float = scene.drift_angle_rad()
	scene.advance_drift(1.0)
	check(not scene.is_drifting() and _near(scene.drift_angle_rad(), held_angle, 0.0000001), "hangar drift never runs while a part is held")
	ed._on_hotspot_up("nose")
	# While a part is dragged.
	scene.note_activity()
	scene.advance_drift(IdleDrift.IDLE_DELAY_S)
	scene.advance_drift(0.1)
	check(scene.is_drifting(), "hangar drift active before part drag")
	ed._begin_drag("booster_tank", "standard_850")
	check(scene._interaction_busy and not scene.is_drifting(), "dragging a part stops hangar drift")
	var drag_angle: float = scene.drift_angle_rad()
	scene.advance_drift(1.0)
	check(not scene.is_drifting() and _near(scene.drift_angle_rad(), drag_angle, 0.0000001), "hangar drift never runs while dragging a part")
	ed._cancel_drag()
	# While the turntable camera is dragged.
	scene.note_activity()
	scene.advance_drift(IdleDrift.IDLE_DELAY_S)
	scene.advance_drift(0.1)
	ed._touch_mode = "camera"
	ed._sync_scene_busy()
	check(scene._interaction_busy and not scene.is_drifting(), "dragging the turntable stops hangar drift")
	ed._touch_mode = ""
	ed._sync_scene_busy()
	# Reduce motion setting key "reduce_motion".
	scene.note_activity()
	scene.advance_drift(IdleDrift.IDLE_DELAY_S)
	scene.advance_drift(0.1)
	check(scene.is_drifting(), "hangar drift active before reduce-motion check")
	SettingsStore.set_reduce_motion(true)
	scene.advance_drift(0.1)
	check(not scene.is_drifting(), "reduce_motion setting stops hangar drift")
	var rm_angle: float = scene.drift_angle_rad()
	scene.note_activity()
	scene.advance_drift(IdleDrift.IDLE_DELAY_S + 0.5)
	scene.advance_drift(0.5)
	check(not scene.is_drifting() and _near(scene.drift_angle_rad(), rm_angle, 0.0000001), "reduce_motion setting blocks hangar drift start")
	SettingsStore.set_reduce_motion(false)
	# Pause with app.
	scene.note_activity()
	scene.advance_drift(IdleDrift.IDLE_DELAY_S)
	scene.advance_drift(0.1)
	check(scene.is_drifting(), "hangar drift active before pause")
	paused = true
	scene.advance_drift(0.1)
	check(not scene.is_drifting(), "app pause stops hangar drift")
	scene.note_activity()
	scene.advance_drift(IdleDrift.IDLE_DELAY_S + 0.5)
	check(not scene.is_drifting(), "hangar drift does not start while paused")
	paused = false
	drift_rows["hangar"] = {
		"idle_delay_s": scene.drift_idle_delay_s(), "speed_rad_s": IdleDrift.HANGAR_YAW_SPEED_RAD_S,
		"max_angular_speed_rad_s": scene.drift_max_speed_rad_s(), "measured_angle_after_1s_rad": angle_h,
		"reduce_motion_key": IdleDrift.REDUCE_MOTION_KEY,
		"stops_on": ["key", "touch", "part hold", "part drag", "turntable drag", "reduce_motion", "pause"],
	}
	await _free_editor(ed)
	# Title drift.
	var title = TitleSceneCode.new()
	root.add_child(title)
	await _frames(2)
	title.set_active(true)
	title.note_activity()
	title.advance_drift(4.0)
	check(not title.is_drifting() and _near(title.drift_angle_rad(), 0.0), "title drift does not start at 4 s")
	title.advance_drift(IdleDrift.IDLE_DELAY_S - 4.1)
	check(not title.is_drifting() and _near(title.drift_angle_rad(), 0.0), "title drift does not start before the idle delay")
	title.advance_drift(0.2)
	check(title.is_drifting() and _near(title.drift_angle_rad(), 0.0), "title drift starts after the idle delay with no jump")
	for i in 10:
		title.advance_drift(0.1)
	var angle_t: float = title.drift_angle_rad()
	check(angle_t > 0.0 and angle_t <= title.drift_max_speed_rad_s() * 1.0 + 0.00001, "title drift angle after 1 s stays within the pinned maximum speed: %.6f rad" % angle_t)
	check(title.drift_max_speed_rad_s() <= IdleDrift.MAX_ANGULAR_SPEED_RAD_S, "title drift maximum angular speed is pinned slow: %.4f rad/s" % title.drift_max_speed_rad_s())
	# Stop on key without jump.
	title._update_scene(5.0)
	var tpos_before: Vector3 = title.get_camera_position()
	var tang_before: float = title.drift_angle_rad()
	title._input(key)
	check(not title.is_drifting(), "first key stops title drift at once")
	title._update_scene(5.0)
	check(_near(title.drift_angle_rad(), tang_before, 0.0000001) and title.get_camera_position().distance_to(tpos_before) < 0.00001, "stopping title drift causes no jump")
	title.advance_drift(0.5)
	check(not title.is_drifting() and _near(title.drift_angle_rad(), tang_before, 0.0000001), "title drift stays stopped until a new idle delay")
	# Reduce motion blocks title drift.
	SettingsStore.set_reduce_motion(true)
	title.note_activity()
	title.advance_drift(IdleDrift.IDLE_DELAY_S + 0.5)
	title.advance_drift(0.5)
	check(not title.is_drifting(), "reduce_motion setting blocks title drift")
	SettingsStore.set_reduce_motion(false)
	# Pause blocks title drift.
	title.note_activity()
	title.advance_drift(IdleDrift.IDLE_DELAY_S)
	title.advance_drift(0.1)
	check(title.is_drifting(), "title drift active before pause")
	paused = true
	title.advance_drift(0.1)
	check(not title.is_drifting(), "app pause stops title drift")
	paused = false
	drift_rows["title"] = {
		"idle_delay_s": title.drift_idle_delay_s(), "speed_rad_s": IdleDrift.TITLE_YAW_SPEED_RAD_S,
		"max_angular_speed_rad_s": title.drift_max_speed_rad_s(), "measured_angle_after_1s_rad": angle_t,
		"reduce_motion_key": IdleDrift.REDUCE_MOTION_KEY,
	}
	title.queue_free()
	await _frames(2)
	IdleDrift.test_force_runtime = false

# ------------------------------------------------------------ paired timing

func _run_output(exe: String, args: Array) -> Dictionary:
	var out: Array = []
	var code: int = OS.execute(exe, args, out, true)
	var txt := ""
	for raw in out:
		txt += str(raw)
	return {"code": code, "text": txt}

func _copy_file(src: String, dst: String) -> bool:
	var text := FileAccess.get_file_as_string(src)
	if text == "":
		return false
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true

func _parse_probe(txt: String) -> Dictionary:
	for line in txt.split("\n"):
		var s := line.strip_edges()
		if s.begins_with("R47_PERF_PROBE="):
			var parsed = JSON.parse_string(s.substr("R47_PERF_PROBE=".length()))
			if parsed is Dictionary:
				return parsed as Dictionary
	return {}

func _median(vals: Array) -> float:
	var a := vals.duplicate()
	a.sort()
	var n := a.size()
	if n == 0:
		return 0.0
	if n % 2 == 1:
		return float(a[n / 2])
	return 0.5 * (float(a[n / 2 - 1]) + float(a[n / 2]))

func _run_pair(wt: String, proj: String, hb: String, hc: String, tag: String) -> Dictionary:
	var exe := OS.get_executable_path()
	var log_b := "/tmp/r47_pair_b_%s.log" % tag
	var log_c := "/tmp/r47_pair_c_%s.log" % tag
	var base_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [hb, exe, wt, PAIR_PROBE, log_b]
	var cur_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [hc, exe, proj, PAIR_PROBE, log_c]
	var cmd := base_cmd + " & p1=$!; " + cur_cmd + " & p2=$!; wait $p1; c1=$?; wait $p2; c2=$?; echo $c1:$c2"
	var out: Array = []
	OS.execute("bash", ["-c", cmd], out, true)
	var txt_b := FileAccess.get_file_as_string(log_b) if FileAccess.file_exists(log_b) else ""
	var txt_c := FileAccess.get_file_as_string(log_c) if FileAccess.file_exists(log_c) else ""
	return {"base": _parse_probe(txt_b), "current": _parse_probe(txt_c), "codes": str(out[0]).strip_edges() if not out.is_empty() else "", "tail_b": txt_b.right(300), "tail_c": txt_c.right(300)}

func _test_paired_timing() -> void:
	var proj: String = ProjectSettings.globalize_path("res://")
	var wt := "/tmp/r47_pair_base_%d" % OS.get_process_id()
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	var add := _run_output("git", ["-C", proj, "worktree", "add", "--detach", wt, BASE_COMMIT])
	check(int(add.get("code", 1)) == 0, "base worktree added at %s: %s" % [BASE_COMMIT, str(add.get("text", "")).right(180)])
	if int(add.get("code", 1)) != 0:
		return
	check(_copy_file("res://" + PAIR_PROBE, wt + "/" + PAIR_PROBE), "paired probe copied into base worktree")
	var imp := _run_output(OS.get_executable_path(), ["--headless", "--path", wt, "--import"])
	check(int(imp.get("code", 1)) == 0, "base worktree import ok")
	var base_vals := {}
	var cur_vals := {}
	for s in PAIR_STEPS:
		base_vals[s] = []
		cur_vals[s] = []
	for trial in PAIR_TRIALS:
		var hb := "/tmp/r47_perf_base_%d_%d" % [OS.get_process_id(), trial + 1]
		var hc := "/tmp/r47_perf_cur_%d_%d" % [OS.get_process_id(), trial + 1]
		DirAccess.make_dir_recursive_absolute(hb)
		DirAccess.make_dir_recursive_absolute(hc)
		var pair: Dictionary = _run_pair(wt, proj, hb, hc, "%d_%d" % [OS.get_process_id(), trial + 1])
		var rb: Dictionary = pair.get("base", {})
		var rc: Dictionary = pair.get("current", {})
		var ok_trial := true
		var rec := {"trial": trial + 1}
		var parts: Array = []
		for s in PAIR_STEPS:
			if not rb.has(s) or not rc.has(s) or float(rb[s]) <= 0.0 or float(rc[s]) <= 0.0:
				ok_trial = false
			else:
				(base_vals[s] as Array).append(float(rb[s]))
				(cur_vals[s] as Array).append(float(rc[s]))
				rec["base_" + s] = rb[s]
				rec["current_" + s] = rc[s]
				parts.append("%s_base=%.4f %s_current=%.4f" % [s, float(rb[s]), s, float(rc[s])])
		check(ok_trial, "paired trial %d parsed all 4 steps (codes=%s)" % [trial + 1, str(pair.get("codes", ""))])
		if not ok_trial:
			print("R47_PAIR_DEBUG base=" + str(rb) + " current=" + str(rc))
			print("R47_PAIR_DEBUG base_tail=" + str(pair.get("tail_b", "")).replace("\n", " | "))
			print("R47_PAIR_DEBUG cur_tail=" + str(pair.get("tail_c", "")).replace("\n", " | "))
		else:
			paired_pairs.append(rec)
			print("R47_PERF_PAIR trial=%d " % [trial + 1] + " ".join(parts))
	for s in PAIR_STEPS:
		if (base_vals[s] as Array).size() != PAIR_TRIALS or (cur_vals[s] as Array).size() != PAIR_TRIALS:
			check(false, "not enough paired samples for " + s)
			continue
		var bm := _median(base_vals[s])
		var cm := _median(cur_vals[s])
		var change := (cm - bm) / maxf(0.000001, bm) * 100.0
		paired_summary[s] = {"base_median_ms": snappedf(bm, 0.0001), "current_median_ms": snappedf(cm, 0.0001), "change_percent": snappedf(change, 0.01)}
		check(change <= LIMIT_PERCENT, "%s median change %.2f%% <= +%.0f%% (base %.4f current %.4f)" % [s, change, LIMIT_PERCENT, bm, cm])
		print("R47_PERF_MEDIAN step=%s base=%.4f current=%.4f change=%.2f%%" % [s, bm, cm, change])
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	_run_output("git", ["-C", proj, "worktree", "prune"])

func _write_results() -> void:
	var doc := {
		"round": 47,
		"base_commit": BASE_COMMIT,
		"readout": {
			"destination": BuildReadout.destination_label(),
			"mission_id": BuildReadout.mission_id(),
			"payload_kg": BuildReadout.mission_payload_kg(),
			"rows": readout_rows,
			"payload_sensitivity": payload_rows,
			"reduce_motion_key": "reduce_motion",
			"note": "The readout uses the launch sheet's pre-selected Earth Orbit destination and its mission payload. Delta-v is exactly the launch sheet have_dv. If the mission payload changes, delta-v changes as shown in payload_sensitivity.",
		},
		"save_counts": save_counts,
		"drift": drift_rows,
		"paired_table": {"steps": PAIR_STEPS, "trials": PAIR_TRIALS, "limit_percent": LIMIT_PERCENT, "pairs": paired_pairs, "summary": paired_summary, "note": "Headless frame work at 60 fixed fps, 300 frames per scene after 20 warm-up frames. Idle delay is 8 s so drift does not start during the 5 s sample."},
		"old_tests_updated": old_tests_updated,
		"checks": checks,
		"failures": failures,
		"pass": failures.is_empty(),
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs"))
	var f := FileAccess.open("res://docs/round47_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(doc, "\t", true))
		f.close()

func run() -> void:
	print("R47_BUILD_DETAILS_BEGIN")
	Entitlements.set_dev_full_game_unlocked(true)
	SaveStore.delete_file()
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.reload()
	ProfileScript.reset_profile()
	MotionScript.set_reduced(false)
	IdleDrift.test_force_runtime = false
	BuildReadout.eval_delay_frames = 0
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(4)
	var gm = main.get_node_or_null("GameManager")
	var menu = main.get_node_or_null("UI/Menu")
	check(gm != null and menu != null, "main scene has GameManager and Menu")
	if gm != null and menu != null:
		await _test_saved_design_parity(menu, gm)
	await _test_readout_states()
	await _test_save_note_and_counts()
	await _test_drift()
	if main != null and is_instance_valid(main):
		main.queue_free()
	await _frames(2)
	if OS.get_environment("R47_SKIP_PAIR") != "1":
		await _test_paired_timing()
	print("ROUND47_BUILD_DETAILS_CHECKS: %d checks, %d failures" % [checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	_write_results()
	quit(0 if failures.is_empty() else 1)
