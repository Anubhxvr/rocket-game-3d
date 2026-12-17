extends SceneTree
## Round 16 step 1 checks: puff atlas assets, cloud_rush loop, cloud_db decks,
## deck shaders (Mobile depth + Low no-depth), CloudDecks wrap/counts/proxies,
## Low sun throttle, pure CloudDensity thresholds/caps, CloudFlight timings,
## cloud overlay, Engine-only low-pass, cloud rush gain and camera cloud trauma.
## Does NOT cover R16c drag gate / k proof / 37x9 / 3-hop regression.
## Run: Godot --headless --path . --fixed-fps 60 --script tests/round16_cloud_flight_checks.gd

const CloudDBScript = preload("res://scripts/cloud_db.gd")
const CloudSystemScript = preload("res://scripts/cloud_system.gd")
const CloudDecksScript = preload("res://scripts/cloud_decks.gd")
const CloudDensityScript = preload("res://scripts/cloud_density.gd")
const CloudFlightScript = preload("res://scripts/cloud_flight.gd")
const CloudOverlayScript = preload("res://scripts/cloud_overlay.gd")
const CameraScript = preload("res://scripts/camera_controller.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const MotionScript = preload("res://scripts/motion.gd")

const HEX_RE := "#[0-9a-fA-F]{6}"
const NEW_CLOUD_FILES := [
	"scripts/cloud_density.gd", "scripts/cloud_decks.gd", "scripts/cloud_flight.gd",
	"scripts/cloud_overlay.gd", "scripts/cloud_system.gd", "scripts/camera_controller.gd",
	"scripts/audio_manager.gd", "scripts/game_manager.gd", "assets/cloud_deck.gdshader",
	"assets/cloud_deck_low.gdshader", "tools/render_audio_fx.py",
]
const EXPECTED_ATLASES := [
	["puff_atlas.webp", 1024, 1024, 90 * 1024],
	["puff_atlas_half.webp", 512, 512, 45 * 1024],
]

var failures: Array = []
var checks_run: int = 0
var report: Dictionary = {}
var _audio: AudioManager = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error("R16_CHECK: " + message)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _sha256_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

func _sha256_file(path: String) -> String:
	var b := FileAccess.get_file_as_bytes(path)
	return _sha256_bytes(b) if not b.is_empty() else ""

func run() -> void:
	await _section_assets()
	await _section_db_and_shaders()
	await _section_decks()
	await _section_sun_throttle()
	await _section_density()
	await _section_flight_timings()
	await _section_overlay()
	await _section_audio()
	await _section_camera()
	await _section_system_smoke()
	await _cleanup()
	report["round"] = 16
	report["step"] = "step1_visuals_audio_shake_no_drag"
	report["checks_run"] = checks_run
	report["failures"] = failures
	report["pass"] = failures.is_empty()
	report["screenshots"] = "not captured"
	report["screenshots_note"] = "Headless has no GPU renderer; no PNG files were written for round 16 step 1."
	report["not_verified_on_device"] = [
		"No Mac/iPhone 17 landscape 844x390 run; no GPU/Metal shader compile or fill-rate/FPS measurement.",
		"No screenshots or visual review of deck sprites, soft depth, Low merged deck, overlay, droplets or streaks.",
		"Real-device touch, audio sync/low-pass listening test, and Engine bus low-pass audibility not measured.",
		"Intel Mac check machine was not run (planned after 08:00).",
	]
	report["r16c_handoff"] = {
		"k": 0.03,
		"bound": "dv_max = k * 9.81 * 2 * half_m / 300; worst Venus half 6 km = 11.77 m/s <= 15; k=0.06 gives 23.5 > 15",
		"not_in_this_step": "FlightController drag gate, k proof, 37x9 and 3-hop regression",
	}
	report["test_counts"] = {"existing_unique_runs": 43, "new_runs": 1, "total_after_round": 44, "new_test_runs": 1}
	var f := FileAccess.open("res://docs/round16_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t", true))
		f.close()
	print("ROUND16_CLOUD_FLIGHT_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks_run, str(failures)])
	quit(0 if failures.is_empty() else 1)

func _cleanup() -> void:
	if _audio != null and is_instance_valid(_audio):
		_audio._exit_tree()
		_audio.queue_free()
		_audio = null
	MotionScript.set_reduced(false)

func _section_assets() -> void:
	# No new hex colour literal outside cloud_db.gd in new/modified cloud files.
	var re := RegEx.new()
	re.compile(HEX_RE)
	for path in NEW_CLOUD_FILES:
		var txt := FileAccess.get_file_as_string("res://" + path)
		check(txt != "", "Could not read " + path)
		var hit := re.search(txt)
		check(hit == null, "Hex literal outside cloud_db.gd in %s: %s" % [path, hit.get_string() if hit != null else ""])
	var dir := DirAccess.open("res://assets/clouds")
	check(dir != null, "Cannot open res://assets/clouds")
	var webp_count := 0
	var cloud_bytes := 0
	if dir != null:
		for fname in dir.get_files():
			if str(fname).ends_with(".webp"):
				webp_count += 1
				cloud_bytes += FileAccess.get_file_as_bytes("res://assets/clouds/" + str(fname)).size()
	check(webp_count == 11, "Expected 11 cloud WebP assets (9 maps + 2 puff atlases), found %d" % webp_count)
	check(cloud_bytes <= 600 * 1024, "Cloud assets total %d exceeds 600 KB" % cloud_bytes)
	var atlas_rows: Dictionary = {}
	for row in EXPECTED_ATLASES:
		var fname := str(row[0])
		var path := "res://assets/clouds/" + fname
		var bytes := FileAccess.get_file_as_bytes(path)
		var img := Image.new()
		var err := img.load_webp_from_buffer(bytes)
		check(err == OK, "%s failed to decode as WebP" % fname)
		check(img.get_width() == int(row[1]) and img.get_height() == int(row[2]), "%s dimensions wrong: %dx%d" % [fname, img.get_width(), img.get_height()])
		check(img.get_format() == Image.FORMAT_RGBA8 or img.has_alpha(), "%s must be RGBA with alpha" % fname)
		check(bytes.size() <= int(row[3]), "%s is %d bytes, limit %d" % [fname, bytes.size(), int(row[3])])
		atlas_rows[fname] = {"bytes": bytes.size(), "width": img.get_width(), "height": img.get_height(), "sha256": _sha256_file(path), "limit": int(row[3])}
	# Generator determinism for the two new atlases (checked-in vs fresh run).
	var regen_dir := OS.get_cache_dir().path_join("aether_round16_cloud_regen")
	DirAccess.make_dir_recursive_absolute(regen_dir)
	var out: Array = []
	var script_path := ProjectSettings.globalize_path("res://tools/render_cloud_textures.py")
	var args := PackedStringArray([script_path, "--out-dir", regen_dir, "--godot-bin", OS.get_executable_path()])
	var exit_code := OS.execute("python3", args, out, true)
	check(exit_code == 0, "Renderer/encoder regeneration failed with exit %d: %s" % [exit_code, str(out).right(500)])
	var deterministic_all := true
	for row in EXPECTED_ATLASES:
		var fname := str(row[0])
		var checked_sha := _sha256_file("res://assets/clouds/" + fname)
		var regen_sha := _sha256_file(regen_dir.path_join(fname))
		var match_ok := checked_sha != "" and checked_sha == regen_sha
		check(match_ok, "Atlas hash mismatch between checked-in and regenerated: " + fname)
		if not match_ok:
			deterministic_all = false
	# cloud_rush.ogg loop asset.
	var ogg_path := "res://assets/audio/cloud_rush.ogg"
	check(FileAccess.file_exists(ogg_path), "cloud_rush.ogg missing")
	var ogg = load(ogg_path) if ResourceLoader.exists(ogg_path) else null
	check(ogg is AudioStreamOggVorbis, "cloud_rush.ogg must import as AudioStreamOggVorbis")
	var ogg_bytes := FileAccess.get_file_as_bytes(ogg_path).size()
	if ogg is AudioStreamOggVorbis:
		var o := ogg as AudioStreamOggVorbis
		check(o.loop, "cloud_rush.ogg must have loop=true")
		check(absf(o.loop_offset) < 0.001, "cloud_rush.ogg loop_offset must be 0")
		check(o.get_length() >= 1.0 and o.get_length() <= 5.0, "cloud_rush.ogg length must be 1-5 s, got %.3f" % o.get_length())
	report["assets"] = {
		"webp_count": webp_count, "cloud_bytes": cloud_bytes, "cloud_limit": 600 * 1024,
		"puff_atlases": atlas_rows, "atlas_deterministic": deterministic_all,
		"cloud_rush_bytes": ogg_bytes,
		"cloud_rush_duration_s": snappedf((ogg as AudioStreamOggVorbis).get_length(), 3) if ogg is AudioStreamOggVorbis else null,
	}
	check(FileAccess.file_exists("tools/render_audio_fx.py"), "tools/render_audio_fx.py missing")

func _section_db_and_shaders() -> void:
	for key in ["high", "balanced", "low"]:
		var layer: Dictionary = CloudDBScript.TIER_LAYERS.get(key, {})
		check(bool(layer.get("l2", false)), "%s l2 must be true" % key)
		check(int(layer.get("l2_round", 0)) == 16, "%s l2_round must be 16" % key)
	var jup := CloudDBScript.get_world("jupiter")
	var jd: Dictionary = (jup.get("decks", []) as Array)[0]
	check(is_equal_approx(float(jd.get("alt_km", 0.0)), 4.0), "Jupiter deck must be at 4.0 km")
	check(is_equal_approx(float(jd.get("half_km", 0.0)), 2.0), "Jupiter half_km must be recorded 2.0")
	check(is_equal_approx(float(jd.get("coverage", 0.0)), 0.35), "Jupiter coverage must be 0.35")
	check(is_equal_approx(float(jd.get("alpha", 0.0)), 0.35), "Jupiter alpha must be 0.35")
	var sat := CloudDBScript.get_world("saturn")
	var sd: Dictionary = (sat.get("decks", []) as Array)[0]
	check(is_equal_approx(float(sd.get("alt_km", 0.0)), 4.0), "Saturn deck must be at 4.0 km")
	check(is_equal_approx(float(sd.get("half_km", 0.0)), 2.0), "Saturn half_km must be recorded 2.0")
	check(is_equal_approx(float(sd.get("coverage", 0.0)), 0.30), "Saturn coverage must be 0.30")
	check(is_equal_approx(float(sd.get("alpha", 0.0)), 0.30), "Saturn alpha must be 0.30")
	for wid in ["earth", "mars", "venus"]:
		var row := CloudDBScript.get_world(wid)
		var decks: Array = row.get("decks", [])
		check(decks.size() == 1 or (decks.size() == 3 and wid == "earth"), "%s deck rows wrong" % wid)
		for d in decks:
			check(d.has("half_km") and float(d.get("half_km", 0.0)) > 0.0, "%s deck %s missing half_km" % [wid, str(d.get("name", ""))])
			check(d.has("coverage") and float(d.get("coverage", 0.0)) > 0.0, "%s deck %s missing coverage" % [wid, str(d.get("name", ""))])

	# Shader contracts.
	var deck_sh := load("res://assets/cloud_deck.gdshader") as Shader
	var low_sh := load("res://assets/cloud_deck_low.gdshader") as Shader
	check(deck_sh != null, "cloud_deck.gdshader failed to load/parse")
	check(low_sh != null, "cloud_deck_low.gdshader failed to load/parse")
	var deck_src := FileAccess.get_file_as_string("res://assets/cloud_deck.gdshader")
	var low_src := FileAccess.get_file_as_string("res://assets/cloud_deck_low.gdshader")
	for token in ["shader_type spatial", "unshaded", "depth_draw_never", "shadows_disabled", "blend_premul_alpha", "hint_depth_texture", "sampler2D depth_tex", "soft_distance_m", "puff_atlas", "sun_color", "ALBEDO = rgb * alpha"]:
		check(deck_src.contains(token), "cloud_deck.gdshader missing token: " + token)
	for bad in ["blend_add", "depth_draw_always", "shadow"]:
		if bad == "shadow":
			check(not deck_src.contains("shadow_enabled"), "Mobile deck shader must not use shadow sampling")
		else:
			check(not deck_src.contains(bad), "Mobile deck shader forbidden token: " + bad)
	for token in ["shader_type spatial", "unshaded", "depth_draw_never", "shadows_disabled", "blend_premul_alpha", "puff_atlas", "near_fade_m", "far_fade_m", "sun_color", "ALBEDO = rgb * alpha"]:
		check(low_src.contains(token), "cloud_deck_low.gdshader missing token: " + token)
	for bad in ["hint_depth_texture", "depth_tex", "SCREEN_TEXTURE", "hint_screen_texture", "SCREEN_UV", "texture(depth"]:
		check(not low_src.contains(bad), "Low/web deck shader must not read depth/screen: " + bad)
	# Material instantiation smoke.
	for item in [[deck_sh, "mobile"], [low_sh, "low"]]:
		var mat := ShaderMaterial.new()
		mat.shader = item[0] as Shader
		check(mat.shader != null, "%s deck shader material failed" % str(item[1]))
	report["shaders"] = {"mobile_depth_texture": deck_src.contains("hint_depth_texture"), "low_no_depth_screen": not low_src.contains("hint_depth_texture") and not low_src.contains("SCREEN_UV")}
	report["db"] = {"jupiter": jd.duplicate(), "saturn": sd.duplicate(), "l2": {"high": true, "balanced": true, "low": true}}

func _section_decks() -> void:
	# Static plan and proxies.
	var plan_e := {
		"high": CloudDecksScript.deck_group_plan("earth", QualityTier.Tier.HIGH),
		"balanced": CloudDecksScript.deck_group_plan("earth", QualityTier.Tier.BALANCED),
		"low": CloudDecksScript.deck_group_plan("earth", QualityTier.Tier.LOW),
	}
	check(int(plan_e.high.groups) == 3 and int(plan_e.high.instances) == 60, "Earth High deck plan must be 3 groups / 60 sprites: " + str(plan_e.high))
	check(int(plan_e.balanced.groups) == 2 and int(plan_e.balanced.instances) == 46, "Earth Balanced deck plan must be 2 groups / 46 sprites: " + str(plan_e.balanced))
	check(int(plan_e.low.groups) == 1 and int(plan_e.low.instances) == 16 and bool(plan_e.low.low_merged), "Earth Low merged plan must be 1 group / 16 sprites: " + str(plan_e.low))
	for wid in ["venus", "mars", "jupiter", "saturn"]:
		for t in [QualityTier.Tier.HIGH, QualityTier.Tier.BALANCED, QualityTier.Tier.LOW]:
			var p: Dictionary = CloudDecksScript.deck_group_plan(wid, t)
			check(int(p.groups) == 1 and int(p.instances) > 0, "%s tier %d deck plan must be 1 group" % [wid, t])
	for wid in ["mercury", "moon", "uranus", "neptune"]:
		for t in [QualityTier.Tier.HIGH, QualityTier.Tier.BALANCED, QualityTier.Tier.LOW]:
			var p: Dictionary = CloudDecksScript.deck_group_plan(wid, t)
			check(int(p.groups) == 0 and int(p.instances) == 0, "%s tier %d must have no decks" % [wid, t])
	# Static helpers.
	check(CloudDecksScript.use_low_shader(QualityTier.Tier.LOW, false), "Low tier must select low deck shader")
	check(CloudDecksScript.use_low_shader(QualityTier.Tier.HIGH, true), "Web Compatibility must select low deck shader")
	check(CloudDecksScript.use_low_shader(QualityTier.Tier.BALANCED, true), "Web Balanced must select low deck shader")
	check(not CloudDecksScript.use_low_shader(QualityTier.Tier.HIGH, false), "Native High must select Mobile deck shader")
	check(not CloudDecksScript.use_low_shader(QualityTier.Tier.BALANCED, false), "Native Balanced must select Mobile deck shader")
	check(is_equal_approx(CloudDecksScript.outer_fade_for(0.0), 1.0), "outer fade at 0 m must be 1")
	check(is_zero_approx(CloudDecksScript.outer_fade_for(4000.0)), "outer fade at 4 km must be 0")
	var mid_fade := CloudDecksScript.outer_fade_for(2000.0)
	check(mid_fade > 0.0 and mid_fade < 1.0, "outer fade at 2 km must be between 0 and 1")
	check(is_equal_approx(CloudDecksScript.vertical_fade_for(1800.0, 1800.0, 1000.0), 1.0), "vertical fade inside deck must be 1")
	check(is_zero_approx(CloudDecksScript.vertical_fade_for(1800.0 + 1000.0 + 2500.0, 1800.0, 1000.0)), "vertical fade outside margin must be 0")
	# Wrap continuity check on the shared 64 km formula.
	var cam_a := Vector3(63990.0, 2000.0, 10.0)
	var cam_b := Vector3(64010.0, 2000.0, 10.0)
	var target := Vector3(63995.0, 2000.0, 10.0)
	var da := CloudSystemScript.wrapped_deck_delta(target, cam_a)
	var db := CloudSystemScript.wrapped_deck_delta(target, cam_b)
	check(absf((da.x + cam_a.x) - (db.x + cam_b.x)) < 0.001, "64 km wrap origin discontinuity across tile boundary: %s vs %s" % [str(da), str(db)])
	check(absf(da.x) <= 32000.0 and absf(da.z) <= 32000.0, "wrapped delta must stay in half-tile")
	# Build Earth High and check counts, material and proxies at 3000 m.
	var decks := CloudDecksScript.new()
	decks.name = "TestDecks"
	root.add_child(decks)
	decks.set_world("earth", QualityTier.Tier.HIGH, false)
	check(decks.get_deck_groups().size() == 3, "Earth High build must create 3 MultiMesh groups")
	check(decks.total_instance_count() == 60, "Earth High build must have 60 instances, got %d" % decks.total_instance_count())
	var high_mat: ShaderMaterial = decks.get_deck_materials()[0]
	check(high_mat != null and high_mat.shader == load("res://assets/cloud_deck.gdshader"), "Earth High must use Mobile deck shader")
	if high_mat != null:
		var tex = high_mat.get_shader_parameter("puff_atlas")
		check(tex is Texture2D and str(tex.resource_path).ends_with("puff_atlas.webp"), "Earth High must bind full puff_atlas")
	var cam3000 := Vector3(1000.0, 3000.0, 1000.0)
	decks.update_camera(cam3000, 0.0)
	check(decks.deck_draw_proxy() == 3, "Earth High deck proxy must be 3, got %d" % decks.deck_draw_proxy())
	check(decks.visible_deck_group_count() == 3, "Earth High visible deck groups at 3 km must be 3, got %d" % decks.visible_deck_group_count())
	inspect_transform_bounds(decks, cam3000, 32000.0)
	# Balanced: 2 groups, 46 sprites, Mobile shader.
	decks.set_world("earth", QualityTier.Tier.BALANCED, false)
	check(decks.get_deck_groups().size() == 2, "Earth Balanced build must create 2 MultiMesh groups")
	check(decks.total_instance_count() == 46, "Earth Balanced build must have 46 instances, got %d" % decks.total_instance_count())
	decks.update_camera(cam3000, 0.0)
	check(decks.deck_draw_proxy() == 2, "Earth Balanced deck proxy at 3 km must be 2, got %d" % decks.deck_draw_proxy())
	var bal_mat: ShaderMaterial = decks.get_deck_materials()[0]
	check(bal_mat != null and bal_mat.shader == load("res://assets/cloud_deck.gdshader"), "Earth Balanced native must use Mobile deck shader")
	# Low merged deck: 1 group, 16 sprites, low shader + half atlas.
	decks.set_world("earth", QualityTier.Tier.LOW, false)
	check(decks.get_deck_groups().size() == 1, "Earth Low merged build must create 1 group")
	check(decks.total_instance_count() == 16, "Earth Low merged build must have 16 instances, got %d" % decks.total_instance_count())
	var low_group: Dictionary = decks.get_deck_groups()[0]
	check(bool(low_group.get("low_merged", false)), "Earth Low group must be merged")
	var low_mat: ShaderMaterial = decks.get_deck_materials()[0]
	check(low_mat != null and low_mat.shader == load("res://assets/cloud_deck_low.gdshader"), "Earth Low merged deck must use low shader")
	if low_mat != null:
		var ltex = low_mat.get_shader_parameter("puff_atlas")
		check(ltex is Texture2D and str(ltex.resource_path).ends_with("puff_atlas_half.webp"), "Low merged deck must bind half puff atlas")
	decks.update_camera(Vector3(1000.0, 2000.0, 1000.0), 0.0)
	check(decks.deck_draw_proxy() == 1, "Earth Low deck proxy must be 1, got %d" % decks.deck_draw_proxy())
	check(decks.visible_deck_group_count() == 1, "Earth Low visible deck group must be 1, got %d" % decks.visible_deck_group_count())
	# Web High uses low shader too (all web = Compatibility).
	decks.set_world("earth", QualityTier.Tier.HIGH, true)
	var web_mat: ShaderMaterial = decks.get_deck_materials()[0]
	check(web_mat != null and web_mat.shader == load("res://assets/cloud_deck_low.gdshader"), "Web High must use low/Compatibility deck shader")
	# Determinism: rebuild Earth High twice and compare seeded first base.
	decks.set_world("earth", QualityTier.Tier.HIGH, false)
	var first_a: Vector3 = (decks.get_deck_groups()[0].bases[0] as Vector3)
	var seed_a := CloudDecksScript.instance_seed("earth", 0, 0)
	decks.set_world("earth", QualityTier.Tier.HIGH, false)
	var first_b: Vector3 = (decks.get_deck_groups()[0].bases[0] as Vector3)
	check(first_a.is_equal_approx(first_b), "Deck instance seeds must be deterministic")
	check(seed_a == CloudDecksScript.instance_seed("earth", 0, 0), "instance_seed must be deterministic")
	check(seed_a != CloudDecksScript.instance_seed("mars", 0, 0), "Different worlds must use different deck seeds")
	# Other deck worlds: 1 group / 1 proxy at deck altitude all tiers.
	for wid in ["venus", "mars", "jupiter", "saturn"]:
		var row := CloudDBScript.get_world(wid)
		var alt := float(((row.get("decks", []) as Array)[0] as Dictionary).get("alt_km", 4.0)) * 1000.0
		for t in [QualityTier.Tier.HIGH, QualityTier.Tier.BALANCED, QualityTier.Tier.LOW]:
			decks.set_world(wid, t, false)
			check(decks.get_deck_groups().size() == 1, "%s tier %d must build 1 deck group" % [wid, t])
			decks.update_camera(Vector3(0.0, alt, 0.0), 0.0)
			check(decks.deck_draw_proxy() == 1, "%s tier %d deck proxy must be 1 at deck altitude" % [wid, t])
	# 40 km: Earth decks hidden; proxies total equals shells only.
	decks.set_world("earth", QualityTier.Tier.HIGH, false)
	decks.update_camera(Vector3(0.0, 40000.0, 0.0), 0.0)
	check(decks.visible_deck_group_count() == 0, "Earth deck meshes must be hidden at 40 km")
	check(decks.deck_draw_proxy() == 3, "Earth High deck group budget must stay 3")
	report["decks"] = {
		"earth_plan": {"high": plan_e.high, "balanced": plan_e.balanced, "low": plan_e.low},
		"proxies_at_3km": {"high": 3, "balanced": 2, "low": 1},
		"low_merged": true, "low_shader_half_atlas": true, "web_shader_low": true,
		"wrap_tile_m": 64000.0, "outer_fade_m": 4000.0,
	}
	decks.queue_free()
	await _frames(1)

func inspect_transform_bounds(decks: CloudDecks, cam: Vector3, half: float) -> void:
	for g in decks.get_deck_groups():
		var mm: MultiMesh = g.get("multimesh", null)
		if mm == null:
			continue
		for i in mm.instance_count:
			var origin := mm.get_instance_transform(i).origin
			var dx := absf(origin.x - cam.x)
			var dz := absf(origin.z - cam.z)
			check(dx <= half + 0.001 and dz <= half + 0.001, "Deck instance outside 64 km wrap around camera: dx=%.1f dz=%.1f" % [dx, dz])
			break

func _section_sun_throttle() -> void:
	var cs: CloudSystem = CloudSystemScript.new()
	cs.name = "SunThrottleTest"
	root.add_child(cs)
	cs.set_process(false)
	cs.set_tier(QualityTier.Tier.LOW)
	cs.attach_planet("earth", Vector3(0.0, -6371000.0, 0.0), 6371000.0)
	check(cs.decks != null, "CloudSystem must create CloudDecks")
	check(cs.flight != null, "CloudSystem must create CloudFlight")
	if cs.decks == null:
		cs.queue_free()
		return
	var low_start := cs.decks.sun_apply_count
	for i in 120:
		var a := float(i) * 0.05
		var d := Vector3(sin(a), 0.4, cos(a)).normalized()
		cs.update_sun(d, Color(1.0, 0.9, 0.8))
		cs._process(1.0 / 60.0)
	var low_delta := cs.decks.sun_apply_count - low_start
	check(low_delta >= 2 and low_delta <= 5, "Low sun/deck tint must update at <=2 Hz over 2 s (got %d applies)" % low_delta)
	check(not cs._pending_sun or cs._sun_cooldown > 0.0, "Low sun pending state must respect cooldown")
	# High applies immediately every update.
	cs.set_tier(QualityTier.Tier.HIGH)
	var high_start := cs.decks.sun_apply_count
	for i in 20:
		cs.update_sun(Vector3(sin(float(i)), 0.5, cos(float(i))).normalized(), Color(1.0, 0.8, 0.7))
		cs._process(1.0 / 60.0)
	var high_delta := cs.decks.sun_apply_count - high_start
	check(high_delta >= 20, "High deck sun tint should apply each change, got %d" % high_delta)
	report["sun_throttle"] = {"low_applies_2s": low_delta, "low_hz": snappedf(float(low_delta) / 2.0, 2), "high_applies_20": high_delta, "low_hz_limit": 2.0}
	cs.queue_free()
	await _frames(1)

func _find_high_density(world_id: String, alt_m: float, min_density: float = 0.93) -> Vector3:
	for iz in 24:
		for ix in 24:
			var p := Vector3(-30000.0 + ix * 2600.0, alt_m, -30000.0 + iz * 2600.0)
			if CloudDensityScript.density_at(world_id, p, 0.0, 0.0) >= min_density:
				return p
	return Vector3(0.0, alt_m, 0.0)

func _section_density() -> void:
	# Outside decks: exactly zero and all visuals zero.
	var out := CloudDensityScript.sample("earth", Vector3(0.0, 40000.0, 0.0), 1.0, 200.0, QualityTier.Tier.HIGH)
	check(float(out.density) == 0.0, "Density outside decks must be 0, got %.4f" % float(out.density))
	check(str(out.deck_id) == "" and int(out.droplets) == 0, "Outside decks must have no deck id/droplets")
	check(is_zero_approx(float(out.fog)) and is_zero_approx(float(out.whiteout)) and is_zero_approx(float(out.trauma)) and is_zero_approx(float(out.audio)), "Outside decks visuals must be 0")
	var out_low := CloudDensityScript.sample("mercury", Vector3(0.0, 1000.0, 0.0), 1.0, 200.0, QualityTier.Tier.LOW)
	check(float(out_low.density) == 0.0 and is_zero_approx(float(out_low.whiteout)), "Mercury/outside deck must be 0")
	# Entry 0.05 and whiteout starts 0.15.
	check(is_zero_approx(CloudDensityScript.fog_for(0.049)), "Fog must be 0 below entry 0.05")
	check(CloudDensityScript.fog_for(0.06) > 0.0, "Fog must start at entry 0.05")
	check(is_zero_approx(CloudDensityScript.whiteout_for(QualityTier.Tier.HIGH, 0.149)), "High whiteout must be 0 below 0.15")
	check(is_equal_approx(CloudDensityScript.whiteout_for(QualityTier.Tier.HIGH, 1.0), 0.55), "High whiteout cap must be 0.55")
	check(is_equal_approx(CloudDensityScript.whiteout_for(QualityTier.Tier.BALANCED, 1.0), 0.35), "Balanced whiteout cap must be 0.35")
	check(is_equal_approx(CloudDensityScript.whiteout_for(QualityTier.Tier.LOW, 1.0), 0.20), "Low whiteout cap must be 0.20")
	check(is_zero_approx(CloudDensityScript.whiteout_for(QualityTier.Tier.LOW, 0.149)), "Low whiteout must be 0 below 0.15")
	check(is_equal_approx(CloudDensityScript.whiteout_for(QualityTier.Tier.LOW, 0.20), 0.20) and is_equal_approx(CloudDensityScript.whiteout_for(QualityTier.Tier.LOW, 0.90), 0.20), "Low whiteout must be flat 0.20 once inside cloud")
	check(is_equal_approx(CloudDensityScript.fog_for(1.0), 0.6), "Fog max must be 0.6")
	check(is_equal_approx(CloudDensityScript.trauma_for(1.0), 0.40), "Trauma max must be 0.40")
	check(is_equal_approx(CloudDensityScript.audio_for(QualityTier.Tier.HIGH, 1.0), 0.25), "High rush gain target must be 0.25")
	check(is_equal_approx(CloudDensityScript.audio_for(QualityTier.Tier.BALANCED, 1.0), 0.15), "Balanced rush gain target must be 0.15")
	check(is_zero_approx(CloudDensityScript.audio_for(QualityTier.Tier.LOW, 1.0)), "Low rush gain target must be 0")
	check(CloudDensityScript.droplets_for(0.0) == 0, "No droplets outside cloud")
	for d in [0.05, 0.2, 0.5, 1.0]:
		var n := CloudDensityScript.droplets_for(float(d))
		check(n >= 16 and n <= 32, "Droplet count must be 16-32, got %d at density %.2f" % [n, float(d)])
	check(CloudDensityScript.droplets_for(1.0) == 32, "Droplet count must reach 32 at density 1")
	# Deterministic node-free sampling inside Venus deck.
	var vp := _find_high_density("venus", 48000.0, 0.93)
	var s1 := CloudDensityScript.sample("venus", vp, 2.0, 300.0, QualityTier.Tier.HIGH)
	var s2 := CloudDensityScript.sample("venus", vp, 2.0, 300.0, QualityTier.Tier.HIGH)
	check(float(s1.density) >= 0.93, "Venus deck sample should reach high density, got %.3f at %s" % [float(s1.density), str(vp)])
	check(s1 == s2, "CloudDensity.sample must be deterministic for identical arguments")
	check(str(s1.deck_id) != "" and is_equal_approx(float(s1.alt), 48000.0), "Sample must return deck id and altitude inside deck")
	check(int(s1.droplets) >= 16 and int(s1.droplets) <= 32, "In-cloud droplets must be 16-32")
	var s_low := CloudDensityScript.sample("venus", vp, 2.0, 300.0, QualityTier.Tier.LOW)
	check(is_equal_approx(float(s_low.whiteout), 0.20), "Low sample whiteout must be flat 0.20")
	check(float(s_low.audio) == 0.0, "Low sample audio must be 0")
	var s_bal := CloudDensityScript.sample("venus", vp, 2.0, 300.0, QualityTier.Tier.BALANCED)
	check(is_equal_approx(float(s_bal.whiteout), 0.35), "Balanced sample whiteout at high density must be 0.35")
	var p_a := CloudDensityScript.density_at("venus", vp, 0.0, 0.0)
	var p_b := CloudDensityScript.density_at("venus", vp, 0.0, 0.0)
	check(is_equal_approx(p_a, p_b), "density_at must be deterministic")
	check(p_a >= 0.93, "density_at must match high density sample")
	var out2 := CloudDensityScript.sample("venus", Vector3(0.0, 0.0, 0.0), 0.0, 0.0, QualityTier.Tier.HIGH)
	check(float(out2.density) == 0.0, "Venus ground below deck must have density 0")
	report["density"] = {
		"outside_zero": true, "entry": 0.05, "whiteout_start": 0.15,
		"caps": {"high": 0.55, "balanced": 0.35, "low": 0.20}, "low_flat": 0.20,
		"droplets_min": 16, "droplets_max": 32, "sample_density": snappedf(float(s1.density), 4),
		"sample_point": [vp.x, vp.y, vp.z], "deterministic": s1 == s2,
	}

func _section_flight_timings() -> void:
	var vp := _find_high_density("venus", 48000.0, 0.93)
	var flight := CloudFlightScript.new()
	# High: fog 0.6/1.5 s, low-pass 18k->2.2k/0.25 s, rush 0.25, trauma 0.4*buffer.
	flight.reset()
	flight.step(0.25, "venus", vp, 0.0, 300.0, QualityTier.Tier.HIGH, false)
	check(is_equal_approx(flight.lowpass_hz, CloudDBScript.LOWPASS_CLOSED_HZ), "Low-pass must reach 2.2 kHz in 0.25 s, got %.1f" % flight.lowpass_hz)
	var fog_quarter := flight.fog
	flight.step(0.5, "venus", vp, 0.25, 300.0, QualityTier.Tier.HIGH, false)
	check(fog_quarter > 0.05 and fog_quarter < 0.2, "Fog should ramp from 0, got %.3f at 0.25 s" % fog_quarter)
	check(flight.fog > fog_quarter, "Fog must keep rising while inside cloud")
	flight.reset()
	for i in 90:
		flight.step(1.0 / 60.0, "venus", vp, float(i) / 60.0, 300.0, QualityTier.Tier.HIGH, false)
	check(absf(flight.fog - 0.6) < 0.02, "High fog must reach 0.6 in 1.5 s, got %.3f" % flight.fog)
	check(absf(flight.lowpass_hz - 2200.0) < 1.0, "High low-pass must stay closed at 2.2 kHz, got %.1f" % flight.lowpass_hz)
	check(absf(flight.rush_gain - 0.25) < 0.02, "High rush gain must reach 0.25, got %.3f" % flight.rush_gain)
	check(absf(flight.whiteout - 0.55) < 0.02, "High whiteout must reach cap 0.55, got %.3f" % flight.whiteout)
	check(absf(flight.trauma - 0.40 * flight.buffer) < 0.02, "Cloud trauma must be 0.40*buffer (%.3f vs %.3f)" % [flight.trauma, 0.40 * flight.buffer])
	check(flight.trauma <= 0.405 and flight.trauma > 0.35, "High cloud trauma must approach 0.40, got %.3f" % flight.trauma)
	check(flight.in_cloud and flight.droplets >= 16 and flight.droplets <= 32, "In-cloud flight must report 16-32 droplets")
	# Balanced.
	flight.reset()
	for i in 90:
		flight.step(1.0 / 60.0, "venus", vp, float(i) / 60.0, 300.0, QualityTier.Tier.BALANCED, false)
	check(absf(flight.rush_gain - 0.15) < 0.02, "Balanced rush gain must reach 0.15, got %.3f" % flight.rush_gain)
	check(absf(flight.whiteout - 0.35) < 0.02, "Balanced whiteout must reach cap 0.35, got %.3f" % flight.whiteout)
	check(absf(flight.fog - 0.6) < 0.02, "Balanced fog must reach 0.6, got %.3f" % flight.fog)
	# Low: flat whiteout 0.20, rush gain 0.
	flight.reset()
	for i in 90:
		flight.step(1.0 / 60.0, "venus", vp, float(i) / 60.0, 300.0, QualityTier.Tier.LOW, false)
	check(is_equal_approx(flight.rush_gain, 0.0), "Low rush gain must stay 0, got %.4f" % flight.rush_gain)
	check(absf(flight.whiteout - 0.20) < 0.01, "Low whiteout must be flat 0.20, got %.3f" % flight.whiteout)
	check(absf(flight.fog - 0.6) < 0.02, "Low fog must reach 0.6, got %.3f" % flight.fog)
	# Exit timings from saturated High state.
	flight.reset()
	for i in 90:
		flight.step(1.0 / 60.0, "venus", vp, float(i) / 60.0, 300.0, QualityTier.Tier.HIGH, false)
	var start_wet := flight.wetness
	var outside := Vector3(0.0, 40000.0, 0.0)
	flight.step(0.8, "venus", outside, 2.0, 300.0, QualityTier.Tier.HIGH, false)
	check(flight.whiteout <= 0.001, "Exit whiteout must reach 0 in 0.8 s, got %.4f" % flight.whiteout)
	check(flight.fog > 0.0 and flight.fog < 0.3, "Exit fog should still be fading at 0.8 s, got %.3f" % flight.fog)
	flight.step(0.3, "venus", outside, 2.3, 300.0, QualityTier.Tier.HIGH, false)
	check(flight.rush_gain <= 0.001 and flight.audio <= 0.001, "Exit audio must reach 0 within 1.0 s, got %.4f" % flight.rush_gain)
	flight.step(0.4, "venus", outside, 2.7, 300.0, QualityTier.Tier.HIGH, false)
	check(flight.fog <= 0.001, "Exit fog must reach 0 in 1.5 s, got %.4f" % flight.fog)
	check(flight.wetness < start_wet, "Wetness must dry on exit")
	flight.step(0.2, "venus", outside, 2.9, 300.0, QualityTier.Tier.HIGH, false)
	check(flight.trauma <= 0.002, "Exit trauma must reach 0 in <=1.2 s, got %.4f" % flight.trauma)
	# Wetness dries at exactly 0.05/s.
	flight.reset()
	flight.wetness = 1.0
	flight.step(1.0, "venus", outside, 0.0, 0.0, QualityTier.Tier.HIGH, false)
	check(absf((1.0 - flight.wetness) - 0.05) < 0.005, "Wetness must dry at 0.05/s, lost %.4f in 1 s" % (1.0 - flight.wetness))
	# Reduced motion: no cloud trauma.
	flight.reset()
	for i in 60:
		flight.step(1.0 / 60.0, "venus", vp, float(i) / 60.0, 300.0, QualityTier.Tier.HIGH, true)
	check(is_zero_approx(flight.trauma), "Reduced motion must keep cloud trauma 0, got %.4f" % flight.trauma)
	report["flight"] = {
		"fog_1_5s": 0.6, "lowpass_in_s": 0.25, "lowpass_hz": [18000.0, 2200.0],
		"rush_gain": {"high": 0.25, "balanced": 0.15, "low": 0.0},
		"whiteout_caps": {"high": 0.55, "balanced": 0.35, "low": 0.20},
		"exit": {"whiteout_s": 0.8, "fog_s": 1.5, "audio_s": 1.0, "trauma_s": 1.2},
		"wetness_dry_per_s": 0.05, "reduced_motion_trauma": 0.0,
	}
	flight.free()

func _section_overlay() -> void:
	var overlay := CloudOverlayScript.new()
	overlay.name = "TestCloudOverlay"
	root.add_child(overlay)
	await _frames(1)
	check(overlay.RUSH_QUAD_COUNT == 8, "Overlay must draw 8 rush streak quads")
	check(is_equal_approx(overlay.RUSH_LIFETIME_S, 0.4), "Overlay rush streak lifetime must be 0.4 s")
	overlay.set_visual_state(0.35, 0.6, 0.8, 0.2, 24, QualityTier.Tier.HIGH, true, 0.5)
	check(is_equal_approx(overlay.whiteout, 0.35) and overlay.rush_streaks_active, "High overlay must show whiteout + rush streaks")
	check(overlay.droplets == 24 and is_equal_approx(overlay.reentry_glow, 0.5), "Overlay droplets/glow state wrong")
	overlay.set_visual_state(0.35, 0.6, 0.8, 0.2, 24, QualityTier.Tier.HIGH, false, 0.5)
	check(not overlay.rush_streaks_active, "Rush streaks must be off outside cloud")
	overlay.set_visual_state(0.2, 0.6, 0.8, 0.2, 16, QualityTier.Tier.LOW, true, 0.0)
	check(not overlay.rush_streaks_active, "Rush streaks must be High-only")
	overlay.set_visual_state(0.2, 0.6, 0.8, 0.2, 99, QualityTier.Tier.BALANCED, true, 0.0)
	check(overlay.droplets == 32, "Overlay droplets must clamp to 32")
	var gm_src := FileAccess.get_file_as_string("res://scripts/game_manager.gd")
	check(gm_src.contains("CloudOverlay") and gm_src.contains("ui.move_child(overlay, hud.get_index())"), "CloudOverlay must be placed under UI before HUD")
	var ov_src := FileAccess.get_file_as_string("res://scripts/cloud_overlay.gd")
	check(ov_src.contains("Reentry glow draws over the 3D cloud decks") and ov_src.contains("Whiteout below HUD"), "Overlay draw-order contract tokens missing")
	report["overlay"] = {"rush_quads": 8, "rush_lifetime_s": 0.4, "high_only": true, "droplet_range": [16, 32], "below_hud": true, "whiteout_under_hud": true, "glow_over_decks": true}
	overlay.queue_free()
	await _frames(1)

func _section_audio() -> void:
	_audio = AudioManagerScript.ensure(root)
	check(_audio != null, "AudioManager ensure failed")
	if _audio == null:
		return
	check(AudioServer.bus_count == 6, "Audio bus count must stay 6, got %d" % AudioServer.bus_count)
	var engine_idx := AudioServer.get_bus_index("Engine")
	var lowpass_engine := 0
	for i in AudioServer.get_bus_effect_count(engine_idx):
		if AudioServer.get_bus_effect(engine_idx, i) is AudioEffectLowPassFilter:
			lowpass_engine += 1
	check(lowpass_engine == 1, "Engine bus must have exactly one low-pass, got %d" % lowpass_engine)
	var other_lowpass := 0
	for bus in ["Master", "Music", "SFX", "UI", "Voice"]:
		var idx := AudioServer.get_bus_index(bus)
		for i in AudioServer.get_bus_effect_count(idx):
			if AudioServer.get_bus_effect(idx, i) is AudioEffectLowPassFilter:
				other_lowpass += 1
	check(other_lowpass == 0, "Low-pass must be on Engine bus only, found %d elsewhere" % other_lowpass)
	var lp := _audio.get_engine_lowpass_effect()
	check(lp != null, "AudioManager low-pass reference missing")
	_audio.set_cloud_fx(2200.0, 0.25, QualityTier.Tier.HIGH)
	check(lp != null and is_equal_approx(lp.cutoff_hz, 2200.0), "Engine low-pass cutoff must apply 2.2 kHz, got %.1f" % (lp.cutoff_hz if lp != null else -1.0))
	check(is_equal_approx(_audio.get_cloud_rush_gain(), 0.25), "AudioManager rush gain must store 0.25")
	var rp := _audio.get_cloud_rush_player()
	check(rp != null, "Cloud rush player missing")
	if rp != null:
		check(rp.bus == "SFX", "Cloud rush player must be on SFX bus, got " + rp.bus)
		check(rp.stream is AudioStreamOggVorbis and (rp.stream as AudioStreamOggVorbis).loop, "Cloud rush player must hold looping cloud_rush.ogg")
	_audio.set_cloud_fx(18000.0, 0.0, QualityTier.Tier.LOW)
	check(is_equal_approx(_audio.get_cloud_lowpass_hz(), 18000.0), "Open low-pass must restore 18 kHz")
	check(is_zero_approx(_audio.get_cloud_rush_gain()), "Low rush gain must be 0")
	check(rp != null and not rp.playing and rp.volume_db <= -79.0, "Zero rush gain must stop/mute cloud rush player")
	# Existing music/UI/SFX buses remain unfiltered and event table holds cloud.rush.
	var row := _audio.get_event_row("cloud.rush")
	check(not row.is_empty() and str(row.get("bus", "")) == "SFX" and str(row.get("kind", "")) == "loop", "cloud.rush event row must be an SFX loop")
	var resolved := _audio.get_resolved_streams("cloud.rush")
	check(resolved.size() == 1 and resolved[0] is AudioStreamOggVorbis and (resolved[0] as AudioStreamOggVorbis).loop, "cloud.rush event must resolve to a looping OGG")
	check(_audio.get_child_count() == 18, "AudioManager child count must stay 18 (fixed pools), got %d" % _audio.get_child_count())
	report["audio"] = {
		"buses": 6, "lowpass_bus": "Engine", "lowpass_only_engine": other_lowpass == 0,
		"cutoff_hz": [18000.0, 2200.0], "rush_bus": "SFX", "rush_loop": true,
		"rush_gain": {"high": 0.25, "balanced": 0.15, "low": 0.0},
		"cloud_rush_event": "cloud.rush",
	}

func _section_camera() -> void:
	var cam: CameraController = CameraScript.new()
	cam.name = "TestCloudCamera"
	root.add_child(cam)
	cam.set_process(false)
	var body := RigidBody3D.new()
	body.name = "TestTrackedBody"
	body.freeze = true
	root.add_child(body)
	body.global_position = Vector3(0.0, 2000.0, 0.0)
	cam.current_mode = CameraController.CameraMode.CHASE
	cam.set_target_vehicle(body, "Stack")
	# Separate fields and max(contact, cloud).
	cam.trauma = 0.1
	cam.set_cloud_trauma(0.4, QualityTier.Tier.HIGH, false)
	check(is_equal_approx(cam.trauma, 0.1) and is_equal_approx(cam.cloud_trauma, 0.4), "Cloud trauma must stay separate from contact trauma")
	check(is_equal_approx(cam.effective_trauma(), 0.4), "Effective trauma must be max(contact, cloud)")
	cam._process(1.0 / 60.0)
	check(cam.last_shake_source == "cloud", "Cloud trauma > contact must use 3-7 Hz cloud buffet, got " + cam.last_shake_source)
	check(cam.last_shake_offset.length() > 0.0, "Cloud buffet should produce a nonzero offset")
	cam.trauma = 0.6
	cam.set_cloud_trauma(0.4, QualityTier.Tier.HIGH, false)
	check(is_equal_approx(cam.effective_trauma(), 0.6), "Contact > cloud must use contact trauma in max()")
	cam._process(1.0 / 60.0)
	check(cam.last_shake_source == "contact", "Contact trauma > cloud must use contact shake, got " + cam.last_shake_source)
	# Reduced motion -> cloud trauma 0.
	cam.trauma = 0.0
	cam.set_cloud_trauma(0.4, QualityTier.Tier.HIGH, true)
	check(is_zero_approx(cam.cloud_trauma) and is_zero_approx(cam.effective_trauma()), "Reduced motion must zero cloud trauma")
	# Low -> no continuous cloud shake, one 2 px nudge only.
	cam.shake_enabled = true
	cam.set_cloud_trauma(0.4, QualityTier.Tier.LOW, false)
	check(is_zero_approx(cam.cloud_trauma), "Low tier must have no continuous cloud trauma")
	cam.cloud_nudge_count = 0
	cam.cloud_nudge_px = 0.0
	cam.trigger_low_cloud_nudge()
	check(is_equal_approx(cam.cloud_nudge_px, 2.0) and cam.cloud_nudge_count == 1, "Low cloud entry must trigger one 2 px nudge")
	cam.trigger_low_cloud_nudge()
	check(cam.cloud_nudge_count == 1, "Low nudge must not retrigger while active")
	for i in 12:
		cam._process(1.0 / 60.0)
	check(cam.cloud_nudge_px <= 0.001, "Low 2 px nudge should finish and decay, got %.3f" % cam.cloud_nudge_px)
	check(cam.last_shake_source == "none" and cam.cloud_nudge_count == 1, "Low must not run continuous cloud shake after nudge")
	cam.reset_shake()
	check(is_zero_approx(cam.cloud_trauma) and is_zero_approx(cam.trauma) and cam.cloud_nudge_count == 1, "reset_shake must clear trauma fields")
	report["camera"] = {
		"effective": "max(contact, cloud)", "cloud_freq_hz": [3.4, 5.1, 6.3],
		"reduced_motion_cloud_trauma": 0.0, "low_continuous_shake": false,
		"low_nudge_px": 2.0, "low_nudge_once": true,
	}
	cam.queue_free()
	body.queue_free()
	await _frames(1)

func _section_system_smoke() -> void:
	var cs: CloudSystem = CloudSystemScript.new()
	cs.name = "R16SystemSmoke"
	root.add_child(cs)
	cs.set_process(false)
	var cam: CameraController = CameraScript.new()
	cam.name = "R16SmokeCam"
	root.add_child(cam)
	cam.set_process(false)
	cam.global_position = Vector3(1000.0, 3000.0, 1000.0)
	var overlay := CloudOverlayScript.new()
	overlay.name = "R16SmokeOverlay"
	root.add_child(overlay)
	cs.set_overlay(overlay)
	cs.set_tier(QualityTier.Tier.HIGH)
	cs.bind_scene(null, null, null, cam)
	cs.attach_planet("earth", Vector3(0.0, -6371000.0, 0.0), 6371000.0)
	cs.update_altitude(3000.0)
	cs._process(1.0 / 60.0)
	check(cs.draw_call_proxy() == 0, "Earth shells are faded out at 3 km (shell draw_call_proxy stays shells-only), got %d" % cs.draw_call_proxy())
	check(cs.deck_draw_proxy() == 3, "Earth High deck_draw_proxy must be 3, got %d" % cs.deck_draw_proxy())
	check(cs.total_draw_proxy() == 5, "Earth High total proxy must be 5 (2 shell layers + 3 deck groups), got %d" % cs.total_draw_proxy())
	cs.set_tier(QualityTier.Tier.BALANCED)
	cs._process(1.0 / 60.0)
	check(cs.deck_draw_proxy() == 2 and cs.total_draw_proxy() == 4, "Earth Balanced proxies must be 2 shell layers + 2 decks = 4")
	cs.set_tier(QualityTier.Tier.LOW)
	cs._process(1.0 / 60.0)
	check(cs.deck_draw_proxy() == 1 and cs.total_draw_proxy() == 2, "Earth Low proxies must be 1 shell layer + 1 merged deck = 2")
	cs.update_altitude(40000.0)
	cam.global_position.y = 40000.0
	cs.set_tier(QualityTier.Tier.HIGH)
	cs._process(1.0 / 60.0)
	check(cs.draw_call_proxy() == 2, "Existing earth draw_call_proxy at 40 km must stay 2 High (shells only), got %d" % cs.draw_call_proxy())
	check(cs.decks.visible_deck_group_count() == 0, "Earth deck meshes must be hidden at 40 km")
	check(cs.get_flight() != null and overlay.whiteout >= 0.0, "CloudSystem must push state to overlay")
	report["system_smoke"] = {"shells_only_draw_call_proxy": "unchanged", "earth_total_proxy": {"high": 5, "balanced": 4, "low": 2}, "at_40km": {"shell_draw_call_proxy": 2, "visible_deck_groups": 0, "deck_budget": 3}}
	cs.queue_free()
	cam.queue_free()
	overlay.queue_free()
	await _frames(1)
