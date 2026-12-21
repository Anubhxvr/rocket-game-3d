extends SceneTree
## Round 44 paired timing probe. Runs one trial in this worktree and prints one
## JSON line. The test interleaves base and current worktrees with fresh profiles.

const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const Motion = preload("res://scripts/motion.gd")
const Profile = preload("res://scripts/profile.gd")
const CraftStore = preload("res://scripts/craft_store.gd")

func _initialize() -> void:
	call_deferred("run")

func _best_frame(frames: int) -> float:
	for i in 6:
		await process_frame
	var best := 1e12
	for i in frames:
		var t0 := Time.get_ticks_usec()
		await process_frame
		best = minf(best, float(Time.get_ticks_usec() - t0))
	return best / 1000.0

func _best_relayout(menu, frames: int) -> float:
	var best := 1e12
	for i in 20:
		menu._layout_responsive()
	for i in frames:
		var t0 := Time.get_ticks_usec()
		menu._layout_responsive()
		best = minf(best, float(Time.get_ticks_usec() - t0))
	return best / 1000.0

func _best_flight_relayout(hud, tc, frames: int) -> float:
	var best := 1e12
	for i in 20:
		hud._apply_layout()
		if tc != null:
			tc._layout()
	for i in frames:
		var t0 := Time.get_ticks_usec()
		hud._apply_layout()
		if tc != null:
			tc._layout()
		best = minf(best, float(Time.get_ticks_usec() - t0))
	return best / 1000.0

func run() -> void:
	Entitlements.set_dev_full_game_unlocked(true)
	CraftStore.delete_all()
	SaveStore.delete_file()
	SaveStore.reset()
	Profile.reset_profile()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	Motion.set_reduced(false)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var startup_ms := float(Time.get_ticks_msec())
	var menu = main.get_node_or_null("UI/Menu")
	if menu == null:
		print("PAIRED_PROBE=" + JSON.stringify({"error": "no menu"}))
		quit(1)
		return
	var gm = main.get_node("GameManager")
	# Menu idle frame and menu relayout at the menu size.
	var menu_idle := await _best_frame(300)
	var menu_relayout := await _best_relayout(menu, 160)
	# Flight setup, then Flight frame and Flight relayout.
	var vp: Vector2 = Vector2(1280, 720)
	gm.select_mission("earth_orbit_01")
	gm.start_mission()
	for i in 320:
		await physics_frame
	gm.set_physics_process(false)
	var flight_frame := 1e12
	for i in 40:
		await physics_frame
	for i in 200:
		var t0 := Time.get_ticks_usec()
		await physics_frame
		flight_frame = minf(flight_frame, float(Time.get_ticks_usec() - t0) / 1000.0)
	var hud = main.get_node_or_null("UI/HUD")
	var tc = hud.get("touch_controls") if hud != null else null
	var flight_relayout := 0.0
	if hud != null and hud.has_method("_apply_layout"):
		hud.apply_layout(vp) if hud.has_method("apply_layout") else hud._apply_layout()
		flight_relayout = await _best_flight_relayout(hud, tc, 80)
	else:
		flight_relayout = -1.0
	var out := {
		"startup_ms": snappedf(startup_ms, 0.001),
		"menu_idle_ms": snappedf(menu_idle, 0.0001),
		"menu_relayout_ms": snappedf(menu_relayout, 0.0001),
		"flight_frame_ms": snappedf(flight_frame, 0.0001),
		"flight_relayout_ms": snappedf(flight_relayout, 0.0001),
	}
	print("PAIRED_PROBE=" + JSON.stringify(out))
	main.queue_free()
	for i in 2:
		await process_frame
	quit(0)
