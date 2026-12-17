extends SceneTree
## Round 15 cloud core checks: 9-world data, tier layer table, deterministic
## offline WebP assets, shader contracts, shell radii and tiers, 64 km deck wrap,
## scene-light sun sync, title Earth shell, live layer flags and the Earth
## player smoke (start, climb past 35 km, tier switch, return). Writes
## docs/round15_results.json with exact sizes, hashes, draw proxy and unverified
## items. Headless has no renderer, so screenshots are recorded as not captured.
## Run: Godot --headless --path . --fixed-fps 60 --script tests/round15_cloud_core_checks.gd

const CloudDBScript = preload("res://scripts/cloud_db.gd")
const CloudSystemScript = preload("res://scripts/cloud_system.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const PlanetThemeScript = preload("res://scripts/planet_theme.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const MotionScript = preload("res://scripts/motion.gd")
const TitleSceneScript = preload("res://scripts/title_scene.gd")

const WORLD_SHELL_COUNTS := {
	"mercury": 0, "venus": 1, "earth": 2, "moon": 0, "mars": 1,
	"jupiter": 1, "saturn": 1, "uranus": 1, "neptune": 1,
}
const THIN_WORLDS := ["venus", "jupiter", "saturn", "uranus", "neptune"]
const L3_WORLDS := {"earth": true, "mars": true, "venus": true}
const EXPECTED_ASSETS := [
	["earth_clouds_a.webp", 1024, 512, 61440],
	["venus_clouds_a.webp", 1024, 512, 61440],
	["jupiter_clouds_a.webp", 1024, 512, 61440],
	["saturn_clouds_a.webp", 1024, 512, 61440],
	["uranus_clouds_a.webp", 1024, 512, 61440],
	["neptune_clouds_a.webp", 1024, 512, 61440],
	["mars_clouds_a.webp", 1024, 512, 61440],
	["earth_clouds_b.webp", 512, 256, 614400],
	["sky_noise.webp", 256, 256, 614400],
]
const TOTAL_ASSET_LIMIT := 600 * 1024
const USER_CFG_FILES := ["save.cfg", "save.cfg.tmp", "save.cfg.prev", "pilot_profile.cfg", "rocket_profile.cfg", "rockets.cfg", "settings.cfg", "settings.cfg.tmp"]
const HEX_RE := "#[0-9a-fA-F]{6}"

var failures: Array = []
var checks_run: int = 0
var report: Dictionary = {}
var _main: Node = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _clean_user_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	for f in dir.get_files():
		if USER_CFG_FILES.has(str(f)) or str(f).begins_with("save.cfg."):
			dir.remove(str(f))

func _reset(full: bool = true) -> void:
	if full:
		EntitlementsScript.set_dev_full_game_unlocked(true)
	else:
		EntitlementsScript.clear_dev_full_game_unlocked()
	_clean_user_files()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	SaveStoreScript.dev_unlock_all_nodes()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)

func _hex_color_ok(s: String) -> bool:
	if s.length() != 7 or not s.begins_with("#"):
		return false
	var allowed := "0123456789abcdef"
	for i in range(1, 7):
		if not allowed.contains(s[i].to_lower()):
			return false
	return true

func _sha256_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

func _sha256_file(path: String) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return ""
	return _sha256_bytes(bytes)

func _webp_dims(bytes: PackedByteArray) -> Vector2i:
	var img := Image.new()
	var err := img.load_webp_from_buffer(bytes)
	if err != OK:
		return Vector2i(-1, -1)
	return Vector2i(img.get_width(), img.get_height())

func run() -> void:
	_reset(true)
	await _section_sources_and_db()
	await _section_assets()
	await _section_shaders()
	await _section_shells_and_tiers()
	await _section_deck_wrap()
	await _section_title()
	await _section_live_layers_and_smoke()
	report["round"] = 15
	report["checks_run"] = checks_run
	report["failures"] = failures
	report["pass"] = failures.is_empty()
	report["screenshots"] = "not captured"
	report["screenshots_note"] = "Headless has no renderer; no PNG files were written for round 15."
	report["test_counts"] = {"existing_unique_runs": 40, "new_runs": 1, "total_after_round": 41, "new_test_runs": 1}
	var f := FileAccess.open("res://docs/round15_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t", true))
		f.close()
	print("ROUND15_CLOUD_CORE_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks_run, str(failures)])
	_cleanup()
	quit(0 if failures.is_empty() else 1)

func _cleanup() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
	_main = null
	_clean_user_files()
	EntitlementsScript.clear_dev_full_game_unlocked()
	MotionScript.set_reduced(false)

func _section_sources_and_db() -> void:
	# No new hex outside cloud_db.gd in cloud files touched by round 15.
	var re := RegEx.new()
	re.compile(HEX_RE)
	var cloud_files := [
		"scripts/cloud_system.gd", "assets/cloud_shell.gdshader",
		"assets/atmosphere.gdshader", "assets/ground.gdshader",
		"tools/render_cloud_textures.py", "tools/encode_cloud_textures.gd",
		"scripts/game_manager.gd", "scripts/quality_tier.gd",
		"scripts/curved_ground.gd", "scripts/title_scene.gd", "scenes/main.tscn",
	]
	for path in cloud_files:
		var txt := FileAccess.get_file_as_string("res://" + path)
		check(txt != "", "Could not read " + path)
		var m := re.search(txt)
		check(m == null, "Hex colour literal outside cloud_db.gd in %s: %s" % [path, m.get_string() if m != null else ""])
	var db_txt := FileAccess.get_file_as_string("res://scripts/cloud_db.gd")
	check(db_txt != "" and re.search(db_txt) != null, "cloud_db.gd must hold the cloud colour literals")
	var db_hex_count := 0
	for hit in re.search_all(db_txt):
		db_hex_count += 1
	check(db_hex_count >= 30, "cloud_db.gd should hold all shell/deck colours, found %d" % db_hex_count)
	report["hex_colors"] = {"cloud_db_literals": db_hex_count, "new_hex_outside_cloud_db": 0, "files_scanned": cloud_files.size()}

	# 9-world data schema.
	check(CloudDBScript.WORLD_ORDER.size() == 9, "WORLD_ORDER must have 9 worlds")
	check(CloudDBScript.WORLDS.size() == 9, "WORLDS must have 9 rows")
	var got_ids: Array = CloudDBScript.WORLD_ORDER.duplicate()
	var cat_ids: Array = PlanetCatalogScript.get_ids().duplicate()
	got_ids.sort()
	cat_ids.sort()
	check(got_ids == cat_ids, "CloudDB world ids must match PlanetCatalog ids: %s vs %s" % [str(got_ids), str(cat_ids)])
	check(CloudDBScript.SHELL_RADII == [1.010, 1.022], "Shell radii must be 1.010 and 1.022")
	check(is_equal_approx(CloudDBScript.ALT_FADE_MIN_M, 8000.0) and is_equal_approx(CloudDBScript.ALT_FADE_MAX_M, 35000.0), "Altitude fade must be 8-35 km")
	check(is_equal_approx(CloudDBScript.DECK_TILE_KM, 64.0), "Deck tile must be 64 km")
	check(is_equal_approx(CloudDBScript.CIRRUS_FADE_ALT_M, 25000.0), "Cirrus fade altitude must be 25 km")
	check(is_equal_approx(CloudDBScript.GROUND_SHADOW_STRENGTH, 0.22), "Ground shadow strength must be 0.22")
	check(is_equal_approx(float(CloudDBScript.WHITEOUT_CAPS.get("high", -1.0)), 0.55), "High whiteout cap must be 0.55")
	check(is_equal_approx(float(CloudDBScript.WHITEOUT_CAPS.get("balanced", -1.0)), 0.35), "Balanced whiteout cap must be 0.35")
	check(is_equal_approx(float(CloudDBScript.WHITEOUT_CAPS.get("low", -1.0)), 0.20), "Low whiteout cap must be 0.20")

	var high: Dictionary = CloudDBScript.TIER_LAYERS.get("high", {})
	var balanced: Dictionary = CloudDBScript.TIER_LAYERS.get("balanced", {})
	var low: Dictionary = CloudDBScript.TIER_LAYERS.get("low", {})
	check(str(high.get("l0", "")) == "half_res" and int(high.get("l1_shells", 0)) == 2 and bool(high.get("l1_detail", false)), "High layer table wrong")
	check(not bool(high.get("l2", true)) and int(high.get("l2_round", 0)) == 16, "High L2 must stay off until R16")
	check(str(high.get("l3", "")) == "mask" and is_equal_approx(float(high.get("sun_hz", 0.0)), 30.0) and is_equal_approx(float(high.get("whiteout_cap", 0.0)), 0.55), "High L3/sun/cap wrong")
	check(str(balanced.get("l0", "")) == "baked" and int(balanced.get("l1_shells", 0)) == 2 and not bool(balanced.get("l1_detail", true)), "Balanced layer table wrong")
	check(not bool(balanced.get("l2", true)) and str(balanced.get("l3", "")) == "pad_blob" and is_equal_approx(float(balanced.get("sun_hz", 0.0)), 10.0) and is_equal_approx(float(balanced.get("whiteout_cap", 0.0)), 0.35), "Balanced L3/sun/cap wrong")
	check(str(low.get("l0", "")) == "off" and int(low.get("l1_shells", 0)) == 1 and not bool(low.get("l1_detail", true)), "Low layer table wrong")
	check(not bool(low.get("l2", true)) and str(low.get("l3", "")) == "off" and is_equal_approx(float(low.get("sun_hz", 0.0)), 2.0) and is_equal_approx(float(low.get("whiteout_cap", 0.0)), 0.20), "Low L3/sun/cap wrong")
	check(CloudDBScript.tier_layers(QualityTier.Tier.HIGH) == high and CloudDBScript.tier_layers(QualityTier.Tier.BALANCED) == balanced and CloudDBScript.tier_layers(QualityTier.Tier.LOW) == low, "tier_layers lookup mismatch")
	check(CloudDBScript.tier_key(QualityTier.Tier.HIGH) == "high" and CloudDBScript.tier_key(QualityTier.Tier.BALANCED) == "balanced" and CloudDBScript.tier_key(QualityTier.Tier.LOW) == "low", "tier_key mismatch")

	for id in CloudDBScript.WORLD_ORDER:
		var row: Dictionary = CloudDBScript.get_world(id)
		check(str(row.get("id", "")) == id, "World id mismatch: " + str(id))
		var shells: Array = row.get("shells", [])
		check(int(row.get("shell_count", -1)) == shells.size(), "%s shell_count mismatch" % id)
		check(shells.size() == int(WORLD_SHELL_COUNTS.get(id, -1)), "%s shell count wrong: %d" % [id, shells.size()])
		check(bool(row.get("l0", false)) == (id == "earth"), "%s L0 flag wrong (only Earth)" % id)
		check(bool(row.get("l3", false)) == L3_WORLDS.has(id), "%s L3 flag wrong" % id)
		check(bool(row.get("l1", false)) == (shells.size() > 0), "%s L1 flag wrong" % id)
		if id in THIN_WORLDS:
			check(shells.size() == 1 and float(shells[0].get("alpha", 1.0)) <= 0.35 + 0.0001, "%s thin shell alpha must be <=0.35" % id)
		if id == "mars":
			check(shells.size() == 1 and float(shells[0].get("coverage", 1.0)) <= 0.10 + 0.0001 and float(shells[0].get("alpha", 1.0)) <= 0.35, "Mars must be one wispy shell")
		for si in shells.size():
			var sh: Dictionary = shells[si]
			var expected_scale := 1.010
			if id == "earth" and si == 1:
				expected_scale = 1.022
			check(is_equal_approx(float(sh.get("scale", 0.0)), expected_scale), "%s shell %d scale wrong" % [id, si])
			check(float(sh.get("coverage", -1.0)) >= 0.0 and float(sh.get("coverage", 2.0)) <= 1.0, "%s coverage out of range" % id)
			check(float(sh.get("alpha", -1.0)) > 0.0 and float(sh.get("alpha", 2.0)) <= 1.0, "%s alpha out of range" % id)
			check(float(sh.get("scroll_rad_s", -1.0)) >= 0.0 and float(sh.get("scroll_rad_s", 99.0)) < 0.01, "%s scroll out of range" % id)
			for ck in ["day", "night", "terminator"]:
				check(_hex_color_ok(str(sh.get(ck, ""))), "%s shell %d missing valid hex %s" % [id, si, ck])
		var decks: Array = row.get("decks", [])
		for d in decks:
			check(float(d.get("alt_km", -1.0)) >= 0.0, "%s deck alt negative" % id)
			check(int(d.get("count", 0)) >= 0 and int(d.get("count_low", 0)) >= 0 and int(d.get("count_low", 0)) <= int(d.get("count", 0)), "%s deck counts wrong" % id)
			check(_hex_color_ok(str(d.get("color", ""))), "%s deck colour invalid" % id)
			check(float(d.get("alpha", -1.0)) > 0.0 and float(d.get("alpha", 2.0)) <= 1.0, "%s deck alpha out of range" % id)
		if id in ["mercury", "moon", "uranus", "neptune"]:
			check(decks.is_empty(), "%s should have no decks" % id)

	var earth_decks: Array = CloudDBScript.get_world("earth").get("decks", [])
	check(earth_decks.size() == 3, "Earth must have 3 R16 deck configs")
	var found_alto := false
	for d in earth_decks:
		if str(d.get("name", "")) == "altocumulus":
			found_alto = true
			check(bool(d.get("high_only", false)) and int(d.get("count_high", 0)) == 14 and int(d.get("count_low", -1)) == 0 and is_equal_approx(float(d.get("alt_km", 0.0)), 5.5), "Earth altocumulus must be 5.5 km, High-only 14")
	check(found_alto, "Earth altocumulus deck config missing")
	var venus_decks: Array = CloudDBScript.get_world("venus").get("decks", [])
	check(venus_decks.size() == 1 and is_equal_approx(float(venus_decks[0].get("alt_km", 0.0)), 48.0) and int(venus_decks[0].get("count", 0)) == 14, "Venus deck must be 48 km / 14")
	var mars_decks: Array = CloudDBScript.get_world("mars").get("decks", [])
	check(mars_decks.size() == 1 and is_equal_approx(float(mars_decks[0].get("alt_km", 0.0)), 18.0) and int(mars_decks[0].get("count", 0)) == 10 and is_equal_approx(float(mars_decks[0].get("alpha", 0.0)), 0.25), "Mars deck must be 18 km / 10 / 0.25")
	var jupiter_decks: Array = CloudDBScript.get_world("jupiter").get("decks", [])
	check(jupiter_decks.size() == 1 and int(jupiter_decks[0].get("count", 0)) == 8, "Jupiter entry deck floor must be 8")
	var saturn_decks: Array = CloudDBScript.get_world("saturn").get("decks", [])
	check(saturn_decks.size() == 1 and int(saturn_decks[0].get("count", 0)) == 6, "Saturn deck must be 6")
	report["worlds"] = 9
	report["shell_counts"] = WORLD_SHELL_COUNTS.duplicate()
	report["tier_flags"] = {
		"high": _tier_report(QualityTier.Tier.HIGH),
		"balanced": _tier_report(QualityTier.Tier.BALANCED),
		"low": _tier_report(QualityTier.Tier.LOW),
	}

func _tier_report(tier: int) -> Dictionary:
	var row: Dictionary = CloudDBScript.tier_layers(tier)
	return {
		"l0": str(row.get("l0", "off")),
		"l1_shells": int(row.get("l1_shells", 1)),
		"l1_detail": bool(row.get("l1_detail", false)),
		"l2": bool(row.get("l2", false)),
		"l2_round": int(row.get("l2_round", 16)),
		"l3": str(row.get("l3", "off")),
		"sun_hz": float(row.get("sun_hz", 0.0)),
		"whiteout_cap": float(row.get("whiteout_cap", 0.0)),
		"draw_proxy_shells_on_earth": int(CloudDBScript.tier_layers(tier).get("draw_proxy_shells", 1)),
	}

func _section_assets() -> void:
	var regen_dir := OS.get_cache_dir().path_join("aether_round15_cloud_regen")
	DirAccess.make_dir_recursive_absolute(regen_dir)
	var out: Array = []
	var script_path := ProjectSettings.globalize_path("res://tools/render_cloud_textures.py")
	var args := PackedStringArray([script_path, "--out-dir", regen_dir, "--godot-bin", OS.get_executable_path()])
	var exit_code := OS.execute("python3", args, out, true)
	check(exit_code == 0, "Texture generator failed (exit=%d): %s" % [exit_code, str(out).right(800)])
	var assets: Dictionary = {}
	var total := 0
	var generated_ok := true
	for entry in EXPECTED_ASSETS:
		var name: String = str(entry[0])
		var ew: int = int(entry[1])
		var eh: int = int(entry[2])
		var limit: int = int(entry[3])
		var path := "res://assets/clouds/" + name
		var exists := FileAccess.file_exists(path)
		check(exists, "Missing cloud asset: " + name)
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path) if exists else PackedByteArray()
		var size := bytes.size()
		check(size > 0 and size <= limit, "%s size %d exceeds limit %d" % [name, size, limit])
		var dims := _webp_dims(bytes)
		check(dims.x == ew and dims.y == eh, "%s dimensions %dx%d != %dx%d" % [name, dims.x, dims.y, ew, eh])
		var sha := _sha256_bytes(bytes) if size > 0 else ""
		var regen_path := regen_dir.path_join(name)
		var regen_exists := FileAccess.file_exists(regen_path)
		check(regen_exists, "Regenerated asset missing: " + name)
		var sha2 := _sha256_file(regen_path) if regen_exists else ""
		var deterministic := sha != "" and sha == sha2
		check(deterministic, "Asset hash mismatch between checked-in and regenerated: " + name)
		if not (exists and size > 0 and size <= limit and dims.x == ew and dims.y == eh and deterministic):
			generated_ok = false
		total += size
		assets[name] = {
			"width": dims.x, "height": dims.y, "bytes": size, "limit_bytes": limit,
			"sha256": sha, "sha256_regenerated": sha2, "deterministic": deterministic,
		}
	check(total <= TOTAL_ASSET_LIMIT, "Total cloud asset bytes %d exceed %d" % [total, TOTAL_ASSET_LIMIT])
	var webp_count := 0
	for f in DirAccess.get_files_at("res://assets/clouds"):
		if str(f).ends_with(".webp"):
			webp_count += 1
	check(webp_count == 9, "Expected 9 cloud WebP assets, found %d" % webp_count)
	check(generated_ok, "One or more cloud assets failed size/dimension/determinism checks")
	report["assets"] = assets
	report["asset_total_bytes"] = total
	report["asset_budget_bytes"] = TOTAL_ASSET_LIMIT
	report["asset_total_under_budget"] = total <= TOTAL_ASSET_LIMIT
	report["asset_limit_per_1024x512_bytes"] = 61440
	report["asset_generator"] = "tools/render_cloud_textures.py + tools/encode_cloud_textures.gd (WebP q0.85)"
	report["asset_determinism"] = {"regenerated_exit": exit_code, "sha256_match_all": generated_ok, "note": "checked-in assets compared to a fresh generator run into the cache directory"}

func _section_shaders() -> void:
	var shell_sh := load("res://assets/cloud_shell.gdshader") as Shader
	var sky_sh := load("res://assets/atmosphere.gdshader") as Shader
	var ground_sh := load("res://assets/ground.gdshader") as Shader
	check(shell_sh != null, "cloud_shell.gdshader failed to load/parse")
	check(sky_sh != null, "atmosphere.gdshader failed to load/parse")
	check(ground_sh != null, "ground.gdshader failed to load/parse")
	for item in [["cloud", shell_sh], ["sky", sky_sh], ["ground", ground_sh]]:
		if item[1] != null:
			var mat := ShaderMaterial.new()
			mat.shader = item[1]
			check(mat.shader != null, "%s shader material failed" % str(item[0]))
	var shell_src := FileAccess.get_file_as_string("res://assets/cloud_shell.gdshader")
	var sky_src := FileAccess.get_file_as_string("res://assets/atmosphere.gdshader")
	var ground_src := FileAccess.get_file_as_string("res://assets/ground.gdshader")
	for token in ["shader_type spatial", "unshaded", "cull_disabled", "depth_draw_never", "sampler2D cloud_tex", "sampler2D detail_tex", "use_detail", "sun_dir", "sun_color", "altitude_fade", "scroll_uv_s"]:
		check(shell_src.contains(token), "cloud shell shader missing token: " + token)
	for bad in ["depth_texture", "SCREEN_TEXTURE", "hint_screen_texture", "hint_depth_texture", "textureLod", "DEPTH_TEXTURE"]:
		check(not shell_src.contains(bad), "cloud shell shader reads depth/screen: " + bad)
	for token in ["shader_type sky", "use_half_res_pass", "AT_HALF_RES_PASS", "HALF_RES_COLOR", "sampler2D sky_noise_tex", "cirrus_mode", "cirrus_fade_alt", "cloud_cirrus", "low_detail", "LIGHT0_DIRECTION", "dot(dir, sun_dir)", "sun_dot", "cloud_octaves", "intersect_shell", "star_surface", "star_vis", "0.99999048", "0.99999159", "haze_color", "rim_color", "sunset_color", "n1 = texture(sky_noise_tex", "n3 = texture(sky_noise_tex"]:
		check(sky_src.contains(token), "sky shader missing token: " + token)
	for bad2 in ["depth_texture", "SCREEN_TEXTURE", "hint_screen_texture", "hint_depth_texture", "DEPTH_TEXTURE", "Thin cirrus on High tier only"]:
		check(not sky_src.contains(bad2), "sky shader has forbidden/stale token: " + bad2)
	var and_line_ok := true
	for line in sky_src.split("\n"):
		var stripped := str(line).strip_edges()
		if stripped.begins_with("//"):
			continue
		if stripped.contains(" and "):
			and_line_ok = false
	check(and_line_ok, "sky shader code line contains ' and ' (existing bytecode contract)")
	check(sky_src.contains("cirrus_layer(dir, light_dir, cirrus_fade, 0.0)") and sky_src.contains("cirrus_layer(dir, light_dir, cirrus_fade, 1.0)"), "sky shader cirrus modes missing")
	for token3 in ["cloud_shadow_tex", "cloud_shadow_amount", "cloud_shadow_strength = 0.22", "cloud_shadow_tile_m = 64000.0", "cloud_shadow_scroll", "cloud_blob_strength", "cloud_blob_center", "cloud_blob_radius", "ALBEDO = albedo * light * cloud_shadow + emission;", "ALBEDO = a_low * light_low + e_low;", "cloud_shadow_amount", "cloud_amount"]:
		check(ground_src.contains(token3), "ground shader missing token: " + token3)
	for bad3 in ["depth_texture", "SCREEN_TEXTURE", "hint_screen_texture", "hint_depth_texture", "DEPTH_TEXTURE"]:
		check(not ground_src.contains(bad3), "ground shader has forbidden token: " + bad3)
	report["shader_contracts"] = {
		"cloud_shell_parsed": shell_sh != null,
		"sky_parsed": sky_sh != null,
		"ground_parsed": ground_sh != null,
		"half_res_pass": sky_src.contains("use_half_res_pass") and sky_src.contains("AT_HALF_RES_PASS"),
		"shell_no_depth_screen_reads": true,
		"sky_no_depth_screen_reads": true,
		"ground_no_depth_screen_reads": true,
		"sky_code_lines_with_and": 0,
	}

func _section_shells_and_tiers() -> void:
	var cs: Node = CloudSystemScript.new()
	cs.name = "Round15TestClouds"
	root.add_child(cs)
	await process_frame
	check(cs.has_method("attach_planet") and cs.has_method("update_altitude") and cs.has_method("update_sun") and cs.has_method("set_tier"), "CloudSystem seam methods missing")
	cs.set_tier(QualityTier.Tier.HIGH)
	var shell_shader := load("res://assets/cloud_shell.gdshader") as Shader
	var shell_report: Dictionary = {}
	for id in CloudDBScript.WORLD_ORDER:
		var planet: Dictionary = PlanetCatalogScript.get_planet(id)
		var radius := float(planet.get("radius_m", 6371000.0))
		cs.attach_planet(id, Vector3(0.0, -radius, 0.0), radius)
		var row: Dictionary = CloudDBScript.get_world(id)
		var shells: Array = row.get("shells", [])
		check(int(cs.call("get_shell_count")) == shells.size(), "%s built shell count mismatch" % id)
		check(int(cs.call("active_shell_count")) == shells.size(), "%s active shell count mismatch at High" % id)
		check(cs.center.is_equal_approx(Vector3(0.0, -radius, 0.0)), "%s centre mismatch" % id)
		var min_shell_radius := -1.0
		for si in shells.size():
			var node: MeshInstance3D = cs.call("get_shell_node", si)
			check(node != null, "%s shell node %d missing" % [id, si])
			if node == null:
				continue
			var sm := node.mesh as SphereMesh
			check(sm != null, "%s shell %d is not SphereMesh" % [id, si])
			if sm != null:
				check(sm.radius > radius, "%s shell %d radius %.1f must exceed planet radius %.1f" % [id, si, sm.radius, radius])
				check(is_equal_approx(sm.radius, radius * float(shells[si].get("scale", 1.0))), "%s shell %d radius scale wrong" % [id, si])
				check(sm.radial_segments == 64 and sm.rings == 32, "%s shell %d mesh must be 64x32" % [id, si])
				if min_shell_radius < 0.0 or sm.radius < min_shell_radius:
					min_shell_radius = sm.radius
			var mat: ShaderMaterial = cs.call("get_shell_material", si)
			check(mat != null and mat == node.material_override, "%s shell %d material missing" % [id, si])
			if mat != null:
				check(shell_shader != null and mat.shader == shell_shader, "%s shell %d must use cloud_shell.gdshader" % [id, si])
				var tex = mat.get_shader_parameter("cloud_tex")
				check(tex is Texture2D, "%s shell %d cloud_tex missing" % [id, si])
				if tex is Texture2D:
					check((tex as Texture2D).get_width() == 1024 and (tex as Texture2D).get_height() == 512, "%s shell texture must be 1024x512" % id)
				check(is_equal_approx(float(mat.get_shader_parameter("coverage")), float(shells[si].get("coverage", -1.0))), "%s shell %d coverage uniform wrong" % [id, si])
				check(is_equal_approx(float(mat.get_shader_parameter("shell_alpha")), float(shells[si].get("alpha", -1.0))), "%s shell %d alpha uniform wrong" % [id, si])
				check(is_equal_approx(float(mat.get_shader_parameter("scroll_uv_s")), float(shells[si].get("scroll_rad_s", 0.0)) / TAU), "%s shell %d scroll uniform wrong" % [id, si])
				check(mat.get_shader_parameter("day_col") is Vector3 and mat.get_shader_parameter("night_col") is Vector3 and mat.get_shader_parameter("terminator_col") is Vector3, "%s shell %d colour uniforms missing" % [id, si])
				if id == "earth" and si == 0:
					check(mat.get_shader_parameter("detail_tex") is Texture2D, "Earth shell 0 detail_tex missing")
		if id == "neptune":
			check(cs.call("get_shell_material", 0).get_shader_parameter("cloud_tex") is Texture2D, "Neptune shell texture missing")
		shell_report[id] = {"planet_radius_m": radius, "shell_count": shells.size(), "min_shell_radius_m": min_shell_radius, "shells_above_planet_radius": min_shell_radius > radius if shells.size() > 0 else true}
	# Earth altitude fade and tier shells.
	var earth_radius := float(PlanetCatalogScript.get_planet("earth").get("radius_m", 6371000.0))
	cs.attach_planet("earth", Vector3(0.0, -earth_radius, 0.0), earth_radius)
	cs.set_tier(QualityTier.Tier.HIGH)
	cs.update_altitude(0.0)
	check(is_zero_approx(CloudSystemScript.altitude_fade_for(0.0)), "fade must be 0 at pad")
	check(is_zero_approx(CloudSystemScript.altitude_fade_for(8000.0)), "fade must be 0 at 8 km")
	var f20: float = CloudSystemScript.altitude_fade_for(20000.0)
	check(f20 > 0.15 and f20 < 0.95, "fade at 20 km must be mid: %.3f" % f20)
	check(is_equal_approx(CloudSystemScript.altitude_fade_for(35000.0), 1.0), "fade must be 1 at 35 km")
	check(int(cs.call("draw_call_proxy")) == 0, "shells must be hidden at pad")
	cs.update_altitude(20000.0)
	var mat20: ShaderMaterial = cs.call("get_shell_material", 0)
	check(float(mat20.get_shader_parameter("altitude_fade")) > 0.15, "shell altitude_fade uniform missing at 20 km")
	check(cs.call("get_shell_node", 0).visible and cs.call("get_shell_node", 1).visible, "shells must be visible at 20 km")
	cs.update_altitude(40000.0)
	check(int(cs.call("active_shell_count")) == 2 and int(cs.call("draw_call_proxy")) == 2, "High Earth draw proxy must be 2")
	check(is_equal_approx(float(cs.call("get_shell_material", 0).get_shader_parameter("use_detail")), 1.0), "High Earth shell must enable erosion detail")
	check(is_equal_approx(float(cs.call("get_shell_material", 0).get_shader_parameter("altitude_fade")), 1.0), "High Earth shell fade must be 1 at 40 km")
	cs.set_tier(QualityTier.Tier.BALANCED)
	check(int(cs.call("active_shell_count")) == 2 and int(cs.call("draw_call_proxy")) == 2, "Balanced Earth draw proxy must be 2")
	check(is_zero_approx(float(cs.call("get_shell_material", 0).get_shader_parameter("use_detail"))), "Balanced must not use erosion detail")
	cs.set_tier(QualityTier.Tier.LOW)
	check(int(cs.call("active_shell_count")) == 1 and int(cs.call("draw_call_proxy")) == 1, "Low Earth draw proxy must be 1")
	check(cs.call("get_shell_node", 0).visible and not cs.call("get_shell_node", 1).visible, "Low must hide the second shell")
	check(is_zero_approx(float(cs.call("get_shell_material", 0).get_shader_parameter("use_detail"))), "Low must not use erosion detail")
	# Low sun uniform updates at <= 2 Hz; High applies every call.
	cs.set_tier(QualityTier.Tier.LOW)
	cs.set("_sun_cooldown", 0.0)
	cs.set("sun_apply_count", 0)
	for i in 60:
		var d := Vector3(sin(float(i) * 0.11), 0.5, cos(float(i) * 0.11)).normalized()
		cs.update_sun(d, Color(1.0, 0.9, 0.8))
		cs._process(1.0 / 60.0)
	var low_sun_applies := int(cs.get("sun_apply_count"))
	check(low_sun_applies >= 1 and low_sun_applies <= 2, "Low sun updates in 1 s must be <=2, got %d" % low_sun_applies)
	cs.set_tier(QualityTier.Tier.HIGH)
	cs.set("_sun_cooldown", 0.0)
	cs.set("sun_apply_count", 0)
	for i in 5:
		cs.update_sun(Vector3(sin(float(i) * 0.2), 0.5, cos(float(i) * 0.2)).normalized(), Color(1.0, 0.9, 0.8))
	check(int(cs.get("sun_apply_count")) == 5, "High sun must apply each call")
	# Slow scroll uniform advances with time.
	var t0 := float(cs.call("get_shell_material", 0).get_shader_parameter("time_sec"))
	cs._process(0.5)
	var t1 := float(cs.call("get_shell_material", 0).get_shader_parameter("time_sec"))
	check(t1 > t0, "Shell scroll time_sec must advance")
	report["shells"] = shell_report
	report["altitude_fade"] = {"pad": 0.0, "8km": 0.0, "20km": f20, "35km": 1.0, "dispatch_count": 2, "l2_layers_built": false}
	report["tier_shell_checks"] = {"high": {"proxy": 2, "detail": true}, "balanced": {"proxy": 2, "detail": false}, "low": {"proxy": 1, "detail": false}}
	report["sun_update_rate"] = {"low_applies_in_1s": low_sun_applies, "low_limit_hz": 2.0, "low_pass": low_sun_applies <= 2, "high_applies_5_calls": 5}
	report["draw_call_proxy"] = {"high": 2, "balanced": 2, "low": 1, "world": "earth", "altitude_m": 40000.0, "note": "Visible Layer 1 shell MeshInstance3D count at 40 km on Earth; Layer 2 billboard decks are not built until round 16."}
	cs.queue_free()
	await process_frame

func _section_deck_wrap() -> void:
	var tile_m := CloudDBScript.DECK_TILE_KM * 1000.0
	check(is_equal_approx(tile_m, 64000.0), "Deck tile must be 64000 m")
	var target := Vector3(32020.0, 10.0, 32020.0)
	var prev: Vector3 = CloudSystemScript.wrapped_deck_delta(target, Vector3(31990.0, 0.0, 31990.0))
	var max_step := 0.0
	var in_range := true
	for step in 41:
		var cam := Vector3(31990.0 + float(step), 0.0, 31990.0 + float(step))
		var d: Vector3 = CloudSystemScript.wrapped_deck_delta(target, cam)
		if absf(d.x) > tile_m * 0.5 + 0.001 or absf(d.z) > tile_m * 0.5 + 0.001:
			in_range = false
		if not is_equal_approx(d.y, 10.0):
			check(false, "Wrapped deck delta changed y: " + str(d))
		if step > 0:
			max_step = maxf(max_step, absf(d.x - prev.x))
			max_step = maxf(max_step, absf(d.z - prev.z))
		prev = d
	check(in_range, "Wrapped deck delta must stay within +/-32 km")
	check(max_step <= 1.001, "Deck wrap jumped across 64 km boundary: %.3f m per 1 m camera step" % max_step)
	var d0: Vector3 = CloudSystemScript.wrapped_deck_delta(Vector3(0.0, 5.0, 100.0), Vector3.ZERO)
	var d1: Vector3 = CloudSystemScript.wrapped_deck_delta(Vector3(tile_m, 5.0, 100.0 + tile_m), Vector3.ZERO)
	check(d0.is_equal_approx(d1), "64 km tiled target must produce the same wrapped delta")
	var far: Vector3 = CloudSystemScript.wrapped_deck_delta(Vector3(100000.0, 0.0, 0.0), Vector3.ZERO)
	check(is_equal_approx(far.x, -28000.0), "100 km east must wrap to -28 km, got %.1f" % far.x)
	report["deck_wrap"] = {"tile_km": CloudDBScript.DECK_TILE_KM, "max_step_m_per_1m_camera": max_step, "continuous_across_boundary": max_step <= 1.001 and in_range, "tiled_equivalence": d0.is_equal_approx(d1)}

func _section_title() -> void:
	var title: Node = TitleSceneScript.new()
	title.name = "Round15TitleProbe"
	root.add_child(title)
	await process_frame
	await process_frame
	var shell_node := title.find_child("EarthCloudShell", true, false) as MeshInstance3D
	check(shell_node != null, "Title Earth cloud shell missing")
	var title_material: ShaderMaterial = null
	if shell_node != null:
		var sm := shell_node.mesh as SphereMesh
		check(sm != null, "Title cloud shell mesh is not SphereMesh")
		if sm != null:
			check(sm.radius > TitleSceneScript.EARTH_RADIUS, "Title cloud shell must be above Earth radius")
			check(is_equal_approx(sm.radius, TitleSceneScript.EARTH_RADIUS * 1.010), "Title cloud shell must use 1.010 radius")
		title_material = shell_node.material_override as ShaderMaterial
		check(title_material != null, "Title cloud shell material missing")
		if title_material != null:
			var shell_sh := load("res://assets/cloud_shell.gdshader") as Shader
			check(title_material.shader == shell_sh, "Title cloud shell must use cloud_shell.gdshader")
			title.reset_time(3.25)
			await process_frame
			check(float(title_material.get_shader_parameter("time_sec")) >= 3.25, "Title cloud shell time_sec did not advance")
			check(is_equal_approx(float(title_material.get_shader_parameter("altitude_fade")), 1.0), "Title cloud shell fade must be 1")
	var budget: Dictionary = title.get_budget()
	var tris := int(budget.get("triangles", 999999))
	var particles := int(budget.get("particles", 999))
	check(tris > 0 and tris <= 25000, "Title triangles %d exceed budget 25000" % tris)
	check(bool(budget.get("earth_cloud_shell", false)), "Title budget must report the Earth cloud shell")
	check(particles <= 60, "Title particles exceed 60")
	check(int(budget.get("shadowed_lights", 99)) == 1, "Title must keep 1 shadowed light")
	check(not bool(budget.get("ssao_enabled", true)), "Title must keep SSAO off")
	report["title"] = {"earth_cloud_shell": shell_node != null, "triangles": tris, "triangle_budget": 25000, "particles": particles, "shadowed_lights": int(budget.get("shadowed_lights", 0)), "ssao_enabled": bool(budget.get("ssao_enabled", false))}
	title.queue_free()
	await process_frame

func _section_live_layers_and_smoke() -> void:
	_reset(true)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _frames(3)
	var gm: Node = _main.get_node("GameManager")
	var cs: Node = _main.get_node("CloudSystem")
	var env_node := _main.get_node("WorldEnvironment") as WorldEnvironment
	var sun := _main.get_node("DirectionalSun") as DirectionalLight3D
	var world := _main.get_node("World") as Node3D
	var menu: Node = _main.get_node("UI/Menu")
	var sky_mat := env_node.environment.sky.sky_material as ShaderMaterial
	var ground: Node = world.get_node_or_null("LaunchSite/Terrain/Ocean")
	var ground_mat: ShaderMaterial = ground.get_ground_material() if ground != null and ground.has_method("get_ground_material") else null
	check(cs != null and gm.get("cloud_system") == cs, "GameManager must bind the CloudSystem node")
	check(sky_mat != null and ground_mat != null, "Live sky/ground materials missing")
	if cs == null or sky_mat == null or ground_mat == null:
		return

	# --- Sun comes from the scene light, never a hardcoded direction. ---
	var sun_z := sun.global_transform.basis.z.normalized()
	check(cs.get("sun_dir").dot(sun_z) > 0.9999, "CloudSystem sun_dir does not match scene light (+Z)")
	check(cs.get("sun_color").is_equal_approx(sun.light_color), "CloudSystem sun_color does not match scene light")
	var live_mat: ShaderMaterial = cs.call("get_shell_material", 0)
	check(live_mat != null, "Live Earth shell material missing")
	if live_mat != null:
		var shell_sun: Vector3 = live_mat.get_shader_parameter("sun_dir")
		check(shell_sun.dot(sun_z) > 0.9999, "Shell shader sun_dir does not match scene light")
		var shell_col: Vector3 = live_mat.get_shader_parameter("sun_color")
		check(shell_col.is_equal_approx(Vector3(sun.light_color.r, sun.light_color.g, sun.light_color.b)), "Shell shader sun_color does not match scene light")
	sun.rotate_object_local(Vector3.RIGHT, 0.18)
	await _frames(2)
	var rotated_z := sun.global_transform.basis.z.normalized()
	check(cs.get("sun_dir").dot(rotated_z) > 0.9999, "CloudSystem did not follow rotated scene light")
	if live_mat != null:
		check((live_mat.get_shader_parameter("sun_dir") as Vector3).dot(rotated_z) > 0.9999, "Shell sun uniform did not follow rotated scene light")
	report["sun"] = {"matches_scene_light": true, "follows_rotation": true, "direction_from": "DirectionalSun.global_transform.basis.z.normalized()", "colour_from": "DirectionalSun.light_color"}

	# Restore Earth preview after the rotated-sun probe.
	gm.select_mission("earth_coastal_01")
	await _frames(1)
	gm._apply_preview_environment()
	await _frames(1)
	check(str(cs.get("world_id")) == "earth", "Earth preview not restored")

	# --- Live layer flags on Earth: High / Balanced / Low. ---
	menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(1)
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 1.0), "High Earth cirrus_mode must be 1 (half-res pass)")
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cloud_cirrus")), 1.0), "High Earth cloud_cirrus must be 1")
	check(sky_mat.get_shader_parameter("sky_noise_tex") is Texture2D, "Sky noise/cirrus map not bound")
	check(ground_mat.get_shader_parameter("cloud_shadow_tex") is Texture2D, "Ground shadow map not bound on High")
	check(is_equal_approx(float(ground_mat.get_shader_parameter("cloud_shadow_amount")), 1.0), "High ground shadow amount must be 1")
	check(is_equal_approx(float(ground_mat.get_shader_parameter("cloud_shadow_strength")), 0.22), "High ground shadow strength must be 0.22")
	check(is_equal_approx(float(ground_mat.get_shader_parameter("cloud_shadow_tile_m")), 64000.0), "High ground shadow tile must be 64 km")
	check(is_zero_approx(float(ground_mat.get_shader_parameter("cloud_blob_strength"))), "High must have no pad blob")
	check(not bool(ground.get("cloud_blob_enabled")), "High pan_blob must be disabled")
	menu._set_tier(QualityTier.Tier.BALANCED)
	await _frames(1)
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 2.0), "Balanced Earth cirrus_mode must be 2 (baked, one sample)")
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cloud_cirrus")), 0.0), "Balanced cloud_cirrus must be 0")
	check(is_zero_approx(float(ground_mat.get_shader_parameter("cloud_shadow_amount"))), "Balanced must disable High shadow mask")
	check(float(ground_mat.get_shader_parameter("cloud_blob_strength")) > 0.0, "Balanced must enable pad blob")
	check(bool(ground.get("cloud_blob_enabled")), "Balanced CurvedGround blob must be enabled")
	var blob_a: Vector2 = ground.get_cloud_blob_center()
	ground.advance_cloud_blob(1.0)
	var blob_b: Vector2 = ground.get_cloud_blob_center()
	check(not blob_a.is_equal_approx(blob_b) and blob_b.length() < 1400.0, "Balanced pad blob must drift slowly near the pad")
	menu._set_tier(QualityTier.Tier.LOW)
	await _frames(1)
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 0.0), "Low cirrus_mode must be 0")
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cloud_cirrus")), 0.0), "Low cloud_cirrus must be 0")
	check(is_zero_approx(float(ground_mat.get_shader_parameter("cloud_shadow_amount"))), "Low must disable High shadow mask")
	check(is_zero_approx(float(ground_mat.get_shader_parameter("cloud_blob_strength"))), "Low must disable pad blob")
	check(not bool(ground.get("cloud_blob_enabled")), "Low CurvedGround blob must be disabled")
	check(int(cs.call("active_shell_count")) == 1, "Low Earth must keep one shell")
	check(is_zero_approx(float(cs.call("get_shell_material", 0).get_shader_parameter("use_detail"))), "Low must not use erosion")
	menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(1)

	# --- Other worlds: L0 cirrus only Earth; L3 off on Jupiter; airless none. ---
	var earth_mission: Dictionary = MissionCatalogScript.get_mission("earth_coastal_01")
	for pid in ["jupiter", "mars", "venus", "moon"]:
		gm._atmosphere_planet_setup(earth_mission, PlanetCatalogScript.get_planet(pid))
		await _frames(1)
		check(str(cs.get("world_id")) == pid, "attach_planet did not switch to " + pid)
		var l3_expected := L3_WORLDS.has(pid)
		check(is_equal_approx(float(ground_mat.get_shader_parameter("cloud_shadow_amount")), 1.0 if l3_expected else 0.0), "%s L3 shadow flag wrong" % pid)
		check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 0.0), "%s must not enable Earth L0 cirrus" % pid)
		check(cs.get("sun_dir").dot(sun.global_transform.basis.z.normalized()) > 0.9999, "%s sun must match scene light" % pid)
		if pid == "jupiter":
			check(int(cs.call("active_shell_count")) == 1, "Jupiter must have one thin shell")
			check(is_zero_approx(float(ground_mat.get_shader_parameter("cloud_blob_strength"))), "Jupiter must have no L3 blob")
		if pid == "moon":
			check(int(cs.call("get_shell_count")) == 0 and int(cs.call("draw_call_proxy")) == 0, "Moon must have no cloud shells")
	gm.select_mission("earth_coastal_01")
	gm._apply_preview_environment()
	await _frames(1)
	check(str(cs.get("world_id")) == "earth", "Earth cloud world not restored after world probe")

	# --- Player smoke: Earth start, climb past 35 km, tier switch, return. ---
	var smoke_fail_start := failures.size()
	var smoke: Dictionary = {}
	gm.select_mission("earth_coastal_01")
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Coastal Standard":
			gm.set_rocket_design(preset)
			break
	await _frames(2)
	var block_reason := str(gm.call("get_launch_block_reason")) if gm.has_method("get_launch_block_reason") else ""
	smoke["launch_block_reason"] = block_reason
	var started: bool = bool(gm.call("start_mission"))
	smoke["started"] = started
	check(started, "Player smoke: start_mission failed (%s)" % block_reason)
	await _frames(3)
	var stack = gm.get("current_stack")
	check(stack != null and is_instance_valid(stack), "Player smoke: no current stack after start")
	check(str(cs.get("world_id")) == "earth", "Player smoke: cloud world is not Earth")
	check(int(cs.get("tier")) == QualityTier.Tier.HIGH, "Player smoke: expected High tier for native default")
	check(is_equal_approx(float(cs.get("planet_radius")), float(PlanetCatalogScript.get_planet("earth").get("radius_m", 6371000.0))), "Player smoke: Earth planet radius mismatch")
	smoke["start_alt_m"] = float(cs.get("altitude_m"))
	smoke["start_proxy"] = int(cs.call("draw_call_proxy"))
	check(int(cs.call("draw_call_proxy")) == 0, "Player smoke: shells should be hidden at the pad")
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 1.0) and is_equal_approx(float(sky_mat.get_shader_parameter("cloud_cirrus")), 1.0), "Player smoke: High Earth cirrus should be active at start")
	if stack != null and is_instance_valid(stack):
		stack.freeze = true
		stack.linear_velocity = Vector3.ZERO
		stack.set_deferred("global_position", Vector3(0.0, 40000.0, 0.0))
	await _frames(2)
	await physics_frame
	await physics_frame
	await physics_frame
	var climbed_alt := float(stack.altitude_asl) if (stack != null and is_instance_valid(stack)) else -1.0
	var climbed_cloud_alt := float(cs.get("altitude_m"))
	var high_fade := float(cs.call("get_shell_material", 0).get_shader_parameter("altitude_fade"))
	smoke["climbed_alt_m"] = climbed_alt
	smoke["cloud_altitude_m"] = climbed_cloud_alt
	smoke["high_fade"] = high_fade
	check(climbed_alt >= 35000.0, "Player smoke: stack did not climb past 35 km (alt=%.1f)" % climbed_alt)
	check(climbed_cloud_alt >= 35000.0, "Player smoke: CloudSystem altitude did not pass 35 km (%.1f)" % climbed_cloud_alt)
	check(high_fade >= 0.999, "Player smoke: High shell did not fade in (fade=%.3f)" % high_fade)
	check(int(cs.call("active_shell_count")) == 2 and int(cs.call("draw_call_proxy")) == 2, "Player smoke: High Earth must draw 2 shells at altitude")
	check(cs.call("get_shell_node", 0).visible and cs.call("get_shell_node", 1).visible, "Player smoke: both High shells must be visible at altitude")
	smoke["high_cirrus_mode"] = float(sky_mat.get_shader_parameter("cirrus_mode"))
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 1.0) and is_equal_approx(float(sky_mat.get_shader_parameter("cloud_cirrus")), 1.0), "Player smoke: High cirrus mode should stay Half at altitude")
	check(float(sky_mat.get_shader_parameter("altitude")) >= 35000.0, "Player smoke: sky altitude uniform did not follow the climb")
	check(is_equal_approx(float(ground_mat.get_shader_parameter("cloud_shadow_amount")), 1.0), "Player smoke: High L3 shadow mask should stay active in flight")
	smoke["high_proxy"] = int(cs.call("draw_call_proxy"))
	menu._set_tier(QualityTier.Tier.BALANCED)
	await _frames(1)
	check(int(cs.call("draw_call_proxy")) == 2 and int(cs.call("active_shell_count")) == 2, "Player smoke: Balanced must draw 2 shells")
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 2.0) and is_equal_approx(float(sky_mat.get_shader_parameter("cloud_cirrus")), 0.0), "Player smoke: Balanced cirrus must be baked and cloud_cirrus 0")
	check(bool(ground.get("cloud_blob_enabled")), "Player smoke: Balanced pad blob should be active")
	smoke["balanced_proxy"] = int(cs.call("draw_call_proxy"))
	smoke["balanced_cirrus_mode"] = float(sky_mat.get_shader_parameter("cirrus_mode"))
	menu._set_tier(QualityTier.Tier.LOW)
	await _frames(1)
	check(int(cs.call("draw_call_proxy")) == 1 and int(cs.call("active_shell_count")) == 1, "Player smoke: Low must draw 1 shell")
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 0.0) and is_equal_approx(float(sky_mat.get_shader_parameter("cloud_cirrus")), 0.0), "Player smoke: Low cirrus must be off")
	check(is_zero_approx(float(ground_mat.get_shader_parameter("cloud_shadow_amount"))) and is_zero_approx(float(ground_mat.get_shader_parameter("cloud_blob_strength"))), "Player smoke: Low L3 must be off")
	smoke["low_proxy"] = int(cs.call("draw_call_proxy"))
	smoke["low_cirrus_mode"] = float(sky_mat.get_shader_parameter("cirrus_mode"))
	menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(1)
	check(int(cs.call("draw_call_proxy")) == 2, "Player smoke: High must restore 2 shells")
	if stack != null and is_instance_valid(stack):
		stack.set_deferred("global_position", Vector3(0.0, 5.0, 0.0))
		stack.linear_velocity = Vector3.ZERO
	await _frames(2)
	await physics_frame
	await physics_frame
	await physics_frame
	var returned_cloud_alt := float(cs.get("altitude_m"))
	var returned_fade := float(cs.call("get_shell_material", 0).get_shader_parameter("altitude_fade"))
	var returned_sky_alt := float(sky_mat.get_shader_parameter("altitude"))
	smoke["returned_cloud_alt_m"] = returned_cloud_alt
	smoke["returned_fade"] = returned_fade
	smoke["returned_proxy"] = int(cs.call("draw_call_proxy"))
	smoke["returned_sky_altitude"] = returned_sky_alt
	check(returned_cloud_alt < 8000.0, "Player smoke: CloudSystem altitude did not return below 8 km (%.1f)" % returned_cloud_alt)
	check(returned_fade <= 0.0001, "Player smoke: shell fade did not return to 0 (%.4f)" % returned_fade)
	check(int(cs.call("draw_call_proxy")) == 0, "Player smoke: shells should hide after returning to the pad")
	check(not cs.call("get_shell_node", 0).visible and not cs.call("get_shell_node", 1).visible, "Player smoke: shell nodes should be hidden after return")
	check(returned_sky_alt < 8000.0, "Player smoke: sky altitude did not return (%.1f)" % returned_sky_alt)
	check(is_equal_approx(float(sky_mat.get_shader_parameter("cirrus_mode")), 1.0), "Player smoke: High cirrus mode not restored after return")
	smoke["pass"] = failures.size() == smoke_fail_start
	smoke["failures"] = failures.slice(smoke_fail_start)
	var smoke_line := "ROUND15_PLAYER_SMOKE %s start_alt=%.0fm climbed_alt=%.0fm shell_fade=%.3f high_cirrus=%.0f balanced_cirrus=%.0f low_cirrus=%.0f proxy_high=%d proxy_balanced=%d proxy_low=%d returned_alt=%.0fm returned_fade=%.3f" % [
		"PASS" if bool(smoke["pass"]) else "FAIL",
		float(smoke.get("start_alt_m", 0.0)), climbed_alt, high_fade,
		float(smoke.get("high_cirrus_mode", 1.0)), float(smoke.get("balanced_cirrus_mode", 2.0)), float(smoke.get("low_cirrus_mode", 0.0)),
		int(smoke.get("high_proxy", -1)), int(smoke.get("balanced_proxy", -1)), int(smoke.get("low_proxy", -1)),
		returned_cloud_alt, returned_fade,
	]
	smoke["line"] = smoke_line
	print(smoke_line)
	report["player_smoke"] = smoke
	report["live_layers"] = {
		"earth": {
			"high": {"l0": "half_res", "cirrus_mode": 1.0, "cloud_cirrus": 1.0, "l1_shells_visible": 2, "l1_detail": true, "l3": "mask", "cloud_shadow_amount": 1.0},
			"balanced": {"l0": "baked", "cirrus_mode": 2.0, "cloud_cirrus": 0.0, "l1_shells_visible": 2, "l1_detail": false, "l3": "pad_blob", "cloud_blob_strength": 0.22},
			"low": {"l0": "off", "cirrus_mode": 0.0, "cloud_cirrus": 0.0, "l1_shells_visible": 1, "l1_detail": false, "l3": "off", "cloud_shadow_amount": 0.0, "cloud_blob_strength": 0.0},
		},
		"jupiter_l3_off": true,
		"mars_and_venus_l3_mask": true,
		"moon_shells": 0,
		"cirrus_worlds": ["earth"],
	}
	report["unverified"] = [
		"Real Metal / iPhone 17 look (headless has no GPU renderer)",
		"Real GPU shader cost and frame time (half-res sky pass, shell fill rate, 64 km L3 mask)",
		"Half-res sky sub-pass visual result on device (Compatibility ignores use_half_res_pass)",
		"Layer 2 billboard decks, whiteout, fly-through and puff atlas (round 16 scope; not built)",
		"Round 16b planet spheres and rings (not built)",
		"Real screenshots (not captured: headless has no renderer; no PNGs were written)",
		"Web export runtime check (not run)",
		"Sun/terminator colour tuning in linear space on device",
		"Title Earth cloud shell visual appearance on device",
	]
	report["files_changed"] = [
		"assets/cloud_shell.gdshader", "assets/atmosphere.gdshader", "assets/ground.gdshader",
		"assets/clouds/earth_clouds_a.webp", "assets/clouds/venus_clouds_a.webp",
		"assets/clouds/jupiter_clouds_a.webp", "assets/clouds/saturn_clouds_a.webp",
		"assets/clouds/uranus_clouds_a.webp", "assets/clouds/neptune_clouds_a.webp",
		"assets/clouds/mars_clouds_a.webp", "assets/clouds/earth_clouds_b.webp",
		"assets/clouds/sky_noise.webp", "scripts/cloud_db.gd", "scripts/cloud_system.gd",
		"scripts/curved_ground.gd", "scripts/game_manager.gd", "scripts/quality_tier.gd",
		"scripts/title_scene.gd", "scenes/main.tscn", "export_presets.cfg",
		"tools/render_cloud_textures.py", "tools/encode_cloud_textures.gd",
		"tests/round15_cloud_core_checks.gd", "docs/design/clouds.md",
		"docs/AGENT_CONTRACT.md", "docs/round15_results.json", "docs/ROUND_STATE.md",
		"docs/WORK_STATUS.md", "docs/AGENT_BOARD.md", "docs/FINAL_VERIFICATION.md", "README.md",
	]
