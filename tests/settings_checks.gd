extends SceneTree
## Round 3 settings file checks: defaults, change -> restart -> restored,
## delete -> defaults, corrupt -> defaults, missing future keys, clamping,
## hints-once storage and the custom user data folder.

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _write_raw(text: String) -> void:
	var f := FileAccess.open(SettingsStore.PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()

func run() -> void:
	SettingsStore.delete_file()
	var d: Dictionary = SettingsStore.load_settings(true)
	check(str(d.get("quality", "")) == SettingsStore.default_quality(), "Default quality should follow platform default: " + str(d.get("quality")))
	check(str(d.get("quality", "")) == "high", "Native headless default quality must be High")
	check(str(d.get("hud_mode", "")) == "simple", "Default HUD mode must be simple")
	check(is_equal_approx(float(d.get("master", 0.0)), 80.0), "Default master must be 80")
	check(is_equal_approx(float(d.get("music", 0.0)), 70.0), "Default music must be 70")
	check(is_equal_approx(float(d.get("sfx", 0.0)), 80.0), "Default sfx must be 80")
	check(d.get("mute") == false, "Default mute must be false")
	check(d.get("camera_shake") == true, "Default camera_shake must be true")
	check((d.get("hints_seen", []) as Array).is_empty(), "Default hints_seen must be empty")
	check(int(d.get("version", 0)) == 1, "Settings version must be 1")

	# Change all keys -> save -> simulated restart -> restored.
	SettingsStore.set_value("quality", "balanced")
	SettingsStore.set_value("hud_mode", "pro")
	SettingsStore.set_value("master", 55.0)
	SettingsStore.set_value("music", 40.0)
	SettingsStore.set_value("sfx", 65.0)
	SettingsStore.set_value("mute", true)
	SettingsStore.set_value("camera_shake", false)
	SettingsStore.mark_hint_seen("steer")
	SettingsStore.mark_hint_seen("stage")
	check(SettingsStore.has_seen_hint("steer") and SettingsStore.has_seen_hint("stage"), "Hints not marked seen")
	check(not SettingsStore.has_seen_hint("throttle"), "Unseen hint reported seen")
	SettingsStore.save_settings()
	SettingsStore._loaded = false
	var r: Dictionary = SettingsStore.load_settings()
	check(str(r.get("quality")) == "balanced" and str(r.get("hud_mode")) == "pro", "Quality/HUD mode not restored after restart")
	check(is_equal_approx(float(r.get("master")), 55.0) and is_equal_approx(float(r.get("music")), 40.0) and is_equal_approx(float(r.get("sfx")), 65.0), "Audio levels not restored")
	check(r.get("mute") == true and r.get("camera_shake") == false, "Mute/shake not restored")
	var seen: Array = r.get("hints_seen", [])
	check(seen.has("steer") and seen.has("stage") and not seen.has("throttle"), "Hints seen not restored")
	check(SettingsStore.quality_tier() == QualityTier.Tier.BALANCED, "quality_tier mapping wrong")
	SettingsStore.set_quality("high")
	check(SettingsStore.quality_tier() == QualityTier.Tier.HIGH, "quality_tier High mapping wrong")
	SettingsStore.set_quality("low")
	check(SettingsStore.quality_tier() == QualityTier.Tier.LOW, "quality_tier Low mapping wrong")

	# Clamping and bad values.
	SettingsStore.set_value("master", 150.0)
	SettingsStore.set_value("music", -20.0)
	SettingsStore.set_value("sfx", "77")
	SettingsStore.set_value("quality", "ultra")
	SettingsStore.set_value("hud_mode", "cinema")
	var c: Dictionary = SettingsStore.load_settings()
	check(is_equal_approx(float(c.get("master")), 100.0), "master not clamped to 100")
	check(is_equal_approx(float(c.get("music")), 0.0), "music not clamped to 0")
	check(is_equal_approx(float(c.get("sfx")), 77.0), "numeric string not accepted")
	check(str(c.get("quality")) == "high", "bad quality should fall back to default High: " + str(c.get("quality")))
	check(str(c.get("hud_mode")) == "simple", "bad hud_mode should fall back to default Simple: " + str(c.get("hud_mode")))

	# Corrupt file -> defaults, no error screen.
	SettingsStore.delete_file()
	_write_raw("[[[ this is not a ConfigFile %%%\ngarbage")
	SettingsStore._loaded = false
	var corrupt: Dictionary = SettingsStore.load_settings()
	check(str(corrupt.get("quality")) == "high" and str(corrupt.get("hud_mode")) == "simple", "Corrupt file must fall back to defaults")
	check(is_equal_approx(float(corrupt.get("master")), 80.0) and corrupt.get("mute") == false, "Corrupt file defaults wrong")

	# File without future keys still loads, missing keys use defaults.
	SettingsStore.delete_file()
	_write_raw("[settings]\nversion=1\nquality=\"balanced\"\nmaster=33\nfuture_key=\"ignored\"\n")
	SettingsStore._loaded = false
	var partial: Dictionary = SettingsStore.load_settings()
	check(str(partial.get("quality")) == "balanced", "Partial file quality not loaded")
	check(is_equal_approx(float(partial.get("master")), 33.0), "Partial file master not loaded")
	check(str(partial.get("hud_mode")) == "simple" and is_equal_approx(float(partial.get("music")), 70.0), "Missing keys should fall back to defaults")
	check(is_equal_approx(float(partial.get("sfx")), 80.0) and partial.get("camera_shake") == true, "Missing keys defaults wrong")

	# Clear hints -> unseen; delete -> defaults.
	SettingsStore.mark_hint_seen("throttle")
	SettingsStore.clear_hints()
	check(not SettingsStore.has_seen_hint("throttle"), "clear_hints did not reset")
	SettingsStore.delete_file()
	SettingsStore._loaded = false
	var after_delete: Dictionary = SettingsStore.load_settings()
	check(str(after_delete.get("quality")) == "high" and (after_delete.get("hints_seen", []) as Array).is_empty(), "Delete file must return to defaults")

	# Custom user dir (stable save folder when the project name changes).
	check(bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)), "use_custom_user_dir must be true")
	check(str(ProjectSettings.get_setting("application/config/custom_user_dir_name", "")) == "AetherSpaceProgram", "custom_user_dir_name must be AetherSpaceProgram")
	var user_path := ProjectSettings.globalize_path("user://")
	check(user_path.contains("AetherSpaceProgram"), "user:// must resolve to the AetherSpaceProgram folder: " + user_path)
	check(SettingsStore.PATH == "user://settings.cfg", "Settings path must be user://settings.cfg")

	SettingsStore.delete_file()
	await process_frame
	print("SETTINGS_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
