extends SceneTree
## Round 20 HUD checks (replaces the Round 3 node-based checks that read the
## deleted legacy HUD). Covers Simple/Advanced, saved mode, text caching,
## warnings, no inline hints, map toggle and layout at 844/1280/1565.

const TouchControlsScript = preload("res://scripts/touch_controls.gd")

var failures: Array[String] = []
var checks_run: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)

func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.reload()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await tick(3)
	await process_frame
	var gm: GameManager = main.get_node("GameManager")
	var hud: HUDController = main.get_node("UI/HUD")
	var tc = hud.get_node_or_null("TouchControls")
	check(tc != null, "TouchControls child missing under HUD")
	check(hud.has_method("_add_touch_controls"), "HUD missing _add_touch_controls")
	hud.visible = true
	hud.set_process(false)
	hud.set_hud_mode("simple")
	await process_frame
	check(hud.get_hud_mode() == "simple", "Default HUD mode should be simple")
	check(SettingsStore.hud_mode() == "simple", "HUD mode not saved to settings")
	check(hud.hud_layer.visible and hud.map_layer == null, "Simple HUD layer state wrong and no map layer exists")
	hud.set_hud_mode("pro")
	await process_frame
	check(hud.get_hud_mode() == "pro" and SettingsStore.hud_mode() == "pro", "Advanced mode not saved")
	check(hud.is_advanced(), "Advanced mode flag wrong")
	hud.set_hud_mode("simple")
	await process_frame
	check(not hud.is_advanced(), "Simple mode flag wrong")

	# Caching: unchanged values do not write text again.
	var stack: FlightController = gm.current_stack
	check(stack != null, "No current stack")
	hud.active_vehicle = stack
	hud.mission_elapsed = 12.0
	hud._update_header()
	hud._update_telemetry()
	hud._update_recovery_status()
	var first_updates: int = hud.text_updates
	check(first_updates > 0, "HUD did not write any text on first update")
	hud._update_header()
	hud._update_telemetry()
	hud._update_recovery_status()
	check(hud.text_updates == first_updates, "HUD rewrote unchanged text (%d -> %d)" % [first_updates, hud.text_updates])
	var tel: Dictionary = hud.telemetry()
	check(str(tel.get("alt_text", "")).contains("m") or str(tel.get("alt_text", "")).contains("km"), "Altitude text wrong: " + str(tel.get("alt_text", "")))
	check(str(tel.get("stage_name", "")) != "", "Stage name missing")

	# Warnings: priority order and one active warning.
	stack.is_touchdown = false
	stack.recovery_result = ""
	stack.altitude_asl = 100.0
	stack.ground_clearance = 100.0
	stack.vertical_speed = -30.0
	stack.propellant_mass = 0.0
	stack.max_propellant = 850000.0
	stack.engine_ignited = true
	hud._update_warnings(0.0)
	var w: Dictionary = hud.get_active_warning()
	check(str(w.get("id", "")) == "crash_imminent", "Crash warning wrong: " + str(w))
	check(hud.WARNING_PRIORITY == ["crash_imminent", "out_of_fuel", "off_course", "low_twr", "low_fuel"], "Warning priority order wrong")
	stack.vertical_speed = 0.0
	stack.ground_clearance = 1000.0
	hud._update_warnings(0.0)
	w = hud.get_active_warning()
	check(str(w.get("id", "")) == "out_of_fuel", "Out-of-fuel warning wrong: " + str(w))
	stack.propellant_mass = 850000.0
	stack.is_touchdown = false
	hud._update_warnings(0.0)
	check(hud.get_active_warning().is_empty(), "Healthy vehicle should have no warning: " + str(hud.get_active_warning()))
	stack.is_touchdown = true
	stack.propellant_mass = 0.0
	hud._update_warnings(0.0)
	check(hud.get_active_warning().is_empty(), "Landed vehicle should have no warning")
	stack.is_touchdown = false
	stack.propellant_mass = 850000.0

	# Inline hints are removed by the round 20 spec.
	hud.replay_hints()
	hud._update_hints(0.0)
	check(hud.active_hint == "" and hud.hint_history.is_empty(), "Inline hints must stay hidden")
	check(hud.HINT_IDS.size() == 8 and hud.HINT_IDS.has("rcs_translation") and not hud.HINT_IDS.has("map"), "Hint id list keeps the Round 42 manual-flight hint and drops the removed map hint")

	# Round 48: the orbital map is unwired from the flight path.
	var before: bool = hud.is_orbit_map_open()
	var after_toggle: bool = hud.toggle_orbit_map()
	check(not before and not after_toggle and not hud.is_orbit_map_open(), "toggle_orbit_map stays closed because the map is removed")
	check(hud.orbit_map == null and hud.map_layer == null and hud.hud_layer.visible, "map toggle leaves the HUD visible with no map layer")

	# Layout at all three sizes.
	for vp_size in [Vector2i(844, 390), Vector2i(1280, 720), Vector2i(1565, 720)]:
		root.content_scale_size = vp_size
		root.size = vp_size
		await process_frame
		await process_frame
		hud.visible = true
		hud._apply_layout()
		await process_frame
		check(absf(hud.size.x - float(vp_size.x)) < 2.0 and absf(hud.size.y - float(vp_size.y)) < 2.0, "HUD size %.0fx%.0f does not match viewport %s" % [hud.size.x, hud.size.y, str(vp_size)])
		var vp_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		for c in hud.flight_hud.hit_controls():
			var r: Rect2 = c["rect"]
			check(r.position.x >= -0.5 and r.position.y >= -0.5 and r.end.x <= vp_rect.end.x + 0.5 and r.end.y <= vp_rect.end.y + 0.5, "%s outside viewport %s: %s" % [str(c["id"]), str(vp_size), str(r)])
		hud.set_hud_mode("simple")
		await process_frame

	SettingsStore.delete_file()
	SettingsStore.reload()
	main.queue_free()
	await process_frame
	await tick(2)
	print("HUD_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks_run, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
