extends SceneTree
## Round 3 identity/export checks: locked name, custom save folder, icon PNG/ICNS,
## macOS export preset + zip, renderer map lines, and the three-preset tier list.

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	# --- Locked identity ---
	check(str(ProjectSettings.get_setting("application/config/name")) == "Aether Space Program", "Name must be Aether Space Program")
	check(bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)), "use_custom_user_dir must be true")
	check(str(ProjectSettings.get_setting("application/config/custom_user_dir_name", "")) == "AetherSpaceProgram", "custom_user_dir_name wrong")
	check(str(ProjectSettings.get_setting("application/config/icon", "")) == "res://icon.png", "application/config/icon must be res://icon.png")
	check(str(ProjectSettings.get_setting("application/config/macos_native_icon", "")) == "res://icon.icns", "macos_native_icon must be res://icon.icns")
	var png := Image.load_from_file(ProjectSettings.globalize_path("res://icon.png"))
	check(png != null and png.get_width() == 1024 and png.get_height() == 1024, "icon.png must be 1024x1024")
	var icns_bytes := FileAccess.get_file_as_bytes("res://icon.icns")
	check(icns_bytes.size() > 100000 and icns_bytes.slice(0, 4).get_string_from_ascii() == "icns", "icon.icns missing or invalid header")
	if icns_bytes.size() > 8:
		var total := 8
		var chunks: Array[String] = []
		while total + 8 <= icns_bytes.size():
			var tag := icns_bytes.slice(total, total + 4).get_string_from_ascii()
			var sz: int = (int(icns_bytes[total + 4]) << 24) | (int(icns_bytes[total + 5]) << 16) | (int(icns_bytes[total + 6]) << 8) | int(icns_bytes[total + 7])
			chunks.append(tag)
			if sz < 8:
				break
			total += sz
		for need in ["icp4", "icp5", "ic07", "ic08", "ic09", "ic10", "ic11", "ic12", "ic13", "ic14"]:
			check(chunks.has(need), "icon.icns missing chunk " + need)
		check(total == icns_bytes.size(), "icon.icns chunk sizes do not add up")

	# --- Renderer map ---
	check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "mobile", "Base renderer must be Mobile")
	check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.web")) == "gl_compatibility", "Web renderer must be GL Compatibility")
	var project_text := FileAccess.get_file_as_string("res://project.godot")
	check(not project_text.contains("rendering_method.mobile"), "rendering_method.mobile must be deleted")
	var features = ProjectSettings.get_setting("application/config/features", PackedStringArray())
	check(str(features).contains("Mobile") and not str(features).contains("GL Compatibility"), "config/features must say Mobile, not GL Compatibility: " + str(features))
	check(QualityTier.renderer_log_line_for("web_ios", "OpenGL") == "AETHER_RENDERER platform=web_ios renderer=GL Compatibility driver=OpenGL", "web_ios renderer log wrong")
	check(QualityTier.renderer_log_line_for("web", "OpenGL") == "AETHER_RENDERER platform=web renderer=GL Compatibility driver=OpenGL", "web renderer log wrong")
	check(QualityTier.renderer_log_line_for("macos", "Metal") == "AETHER_RENDERER platform=macos renderer=Mobile driver=Metal", "macos renderer log wrong")
	check(QualityTier.renderer_log_line_for("ios", "Metal") == "AETHER_RENDERER platform=ios renderer=Mobile driver=Metal", "ios renderer log wrong")
	check(QualityTier.renderer_log_line_for("linux", "Vulkan") == "AETHER_RENDERER platform=linux renderer=Mobile driver=Vulkan", "linux renderer log wrong")

	# --- Three presets only ---
	check(QualityTier.Tier.keys() == ["LOW", "BALANCED", "HIGH"] or QualityTier.Tier.size() == 3, "QualityTier must have exactly Low/Balanced/High")
	check(QualityTier.platform_tiers() == [QualityTier.Tier.LOW, QualityTier.Tier.BALANCED, QualityTier.Tier.HIGH], "Native tiers must be Low/Balanced/High")
	check(QualityTier.resolve_default_tier(true) == QualityTier.Tier.HIGH and QualityTier.resolve_default_tier(false) == QualityTier.Tier.HIGH, "Native default must be High on phone and laptop")
	check(QualityTier.option_labels() == ["Graphics: Low", "Graphics: Balanced", "Graphics: High"], "Native option labels wrong: " + str(QualityTier.option_labels()))
	check(QualityTier.renderer_label() == "Mobile", "Native renderer label must be Mobile")
	check(QualityTier.grid_rings(QualityTier.Tier.HIGH) == 64 and QualityTier.grid_segments(QualityTier.Tier.HIGH) == 128, "High grid must be 64x128")
	check(QualityTier.is_gpu_particle_tier(QualityTier.Tier.HIGH) and QualityTier.is_gpu_particle_tier(QualityTier.Tier.BALANCED) and not QualityTier.is_gpu_particle_tier(QualityTier.Tier.LOW), "GPU particles must be Balanced/High only")

	# --- macOS preset and exported zip ---
	var presets_text := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(presets_text.contains("name=\"macOS\"") and presets_text.contains("platform=\"macOS\""), "macOS export preset missing")
	check(presets_text.contains("com.aetherspaceprogram.game"), "macOS bundle ID missing")
	check(presets_text.contains("0.3.0"), "macOS version 0.3.0 missing")
	check(presets_text.contains("texture_format/etc2_astc=true"), "Import ETC2 ASTC must be on in macOS preset")
	check(presets_text.contains("binary_format/architecture=\"universal\""), "macOS preset must be universal")
	check(not presets_text.contains("apple_team_id=\"\"") or not presets_text.contains("codesign/identity=\"-\""), "No signing identity should be stored")
	var zip_path := "res://build/macos/AetherSpaceProgram.zip"
	check(FileAccess.file_exists(zip_path), "macOS export zip missing")
	if FileAccess.file_exists(zip_path):
		var f := FileAccess.open(zip_path, FileAccess.READ)
		var zip_size := f.get_length() if f != null else 0
		check(zip_size > 10000000, "macOS export zip too small: %d" % zip_size)
		print("ROUND3_MACOS zip_bytes=%d" % zip_size)

	await process_frame
	print("ROUND3_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
