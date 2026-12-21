extends SceneTree
## Round 45 fill budget probe CLI.
## godot --headless --path . --fixed-fps 60 --script tools/fill_budget_probe.gd -- --out=docs/round45_probe.json
## Optional: --scenes=gate|all|a,b --switches=all|default|a,b --frames=600 --warmup=60
## Headless rows print tree counts and no_renderer, never a fake FPS.

const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const Motion = preload("res://scripts/motion.gd")
const ProbeScript = preload("res://scripts/fill_budget_probe.gd")

func _initialize() -> void:
	call_deferred("_run")

func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	for a in args:
		var s := str(a)
		if s.begins_with(key + "="):
			return s.substr(key.length() + 1)
	return fallback

func _write_json(path_abs: String, data: Dictionary) -> void:
	var dir := path_abs.get_base_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path_abs, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t", true))
		f.close()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var scenes_arg := _arg(args, "--scenes", "all")
	var switches_arg := _arg(args, "--switches", "all")
	var out_arg := _arg(args, "--out", "")
	var frames_arg := maxi(600, int(_arg(args, "--frames", "600")))
	var warmup_arg := maxi(0, int(_arg(args, "--warmup", "60")))
	Entitlements.set_dev_full_game_unlocked(true)
	SaveStore.delete_file()
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	Motion.set_reduced(false)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	await process_frame
	await process_frame
	var probe = ProbeScript.new()
	probe.name = "FillBudgetProbe"
	probe.main = main
	root.add_child(probe)
	await process_frame
	var plan: Dictionary = probe.build_plan(scenes_arg, switches_arg)
	var result: Dictionary = await probe.run_plan(plan, frames_arg, warmup_arg)
	result["round"] = 45
	result["probe"] = "tools/fill_budget_probe.gd"
	result["scenes"] = plan.keys()
	result["platform"] = OS.get_name()
	result["godot"] = str(Engine.get_version_info().get("string", ""))
	result["fixed_fps_hint"] = 60
	if out_arg != "":
		var ap := out_arg if out_arg.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out_arg)
		_write_json(ap, result)
		print("R45_FILL_SAVED " + ap)
	print("R45_FILL_RESULT ok=%s rows=%d failed=%d renderer=%s tier=\"%s\"" % [str(result.get("ok", false)), (result.get("rows", []) as Array).size(), (result.get("failed_rows", []) as Array).size(), str(result.get("renderer", "")), str(result.get("tier", ""))])
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if bool(result.ok) else 1)
