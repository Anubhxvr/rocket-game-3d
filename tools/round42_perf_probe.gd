extends SceneTree
## Round 43 paired timing probe for Round 42. Runs one trial in this worktree
## and prints one JSON line; the test interleaves base and current worktrees.

const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const Motion = preload("res://scripts/motion.gd")
const Profile = preload("res://scripts/profile.gd")
const CraftStore = preload("res://scripts/craft_store.gd")
const DT := 1.0 / 60.0


func _initialize() -> void:
	call_deferred("run")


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
	for i in 4:
		await process_frame
	var gm = main.get_node("GameManager")
	gm.start_mission()
	for i in 320:
		await physics_frame
	var vehicle = gm.selected_vehicle
	if vehicle == null or not is_instance_valid(vehicle):
		print("PAIRED_PROBE=" + JSON.stringify({"error": "no vehicle"}))
		quit(1)
		return
	gm.set_physics_process(false)
	gm.selected_vehicle = vehicle
	vehicle.is_autopilot = false
	vehicle.rcs_translation_mode = false
	vehicle.cmd_translation = Vector3.ZERO
	vehicle.cmd_pitch = 0.0
	vehicle.cmd_yaw = 0.25
	vehicle.cmd_roll = 0.0
	vehicle.is_manual_attitude_assist = false
	for i in 30:
		await physics_frame
	var ctrl_samples: Array = []
	for trial in 7:
		var t0 := Time.get_ticks_usec()
		for i in 3000:
			gm._process_manual_flight_inputs(DT)
		ctrl_samples.append(float(Time.get_ticks_usec() - t0) / 3000.0)
	ctrl_samples.sort()
	var phys_trials: Array = []
	for trial in 5:
		for i in 20:
			await physics_frame
		var samples: Array = []
		for i in 240:
			var t0 := Time.get_ticks_usec()
			await physics_frame
			samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		samples.sort()
		phys_trials.append(float(samples[120]))
	phys_trials.sort()
	var out := {
		"control_usec_per_call": snappedf(float(ctrl_samples[3]), 0.001),
		"physics_frame_ms": snappedf(float(phys_trials[2]), 0.0001),
	}
	print("PAIRED_PROBE=" + JSON.stringify(out))
	main.queue_free()
	for i in 2:
		await process_frame
	quit(0)
