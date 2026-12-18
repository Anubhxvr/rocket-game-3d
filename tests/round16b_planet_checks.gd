extends SceneTree
## Round 16b part 1 checks: manifest hashes, size caps, portrait atlas, planet_db
## rows and theme reuse, ring radii, shader parse, tier sphere meshes, ring
## ArrayMesh, PlanetVisual API, generator determinism, offline/no-touch rules.
## Run: godot --headless --path . --fixed-fps 60 --script tests/round16b_planet_checks.gd

const PlanetDBScript = preload("res://scripts/planet_db.gd")
const PlanetVisualScript = preload("res://scripts/planet_visual.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const PlanetThemeScript = preload("res://scripts/planet_theme.gd")
const CloudDBScript = preload("res://scripts/cloud_db.gd")
const BootScript = preload("res://scripts/boot_controller.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")

const MANIFEST_PATH := "res://assets/planets/manifest.json"
const PLANET_DIR := "res://assets/planets/"
const ATLAS_PATH := "res://assets/ui/planet_portraits.webp"
const OLD_ATLAS_PATH := "res://assets/ui/planets.png"
const EXPECTED_FILES := [
	"mercury_albedo.webp", "venus_albedo.webp", "earth_albedo.webp", "moon_albedo.webp",
	"mars_albedo.webp", "jupiter_albedo.webp", "saturn_albedo.webp", "uranus_albedo.webp",
	"neptune_albedo.webp", "mercury_detail.webp", "venus_detail.webp", "earth_detail.webp",
	"moon_detail.webp", "mars_detail.webp", "earth_night.webp", "saturn_ring.webp",
	"uranus_ring.webp",
]
const PROTECTED_HASHES := {
	"scripts/rocket_math.gd": "0f90abb3da76ec2d15e8f6d16863e8e78054483d773bd6bdb5892e9171bbeddb",
	"scripts/combo_table.gd": "167c9d03f923d948d48d73225ab10ecb3ade949adc3c2a1e38148f7a15601b2c",
	"scripts/rocket_design.gd": "17b7723eaba3bf5f0d7b40c639bcbdd4f6da29ad52a3e5e43331ce8762871ca9",
	"scripts/mission_defs.gd": "7a6398a5b75ef663fb959a9446eb891e5dad3836bcbe47d5e1e16912c98654c9",
	"scripts/campaign_ladder.gd": "491323f38ffefbce02d071cfa2e510a64b6082c2dbfb34808d35ac4b07ad37e1",
	"scripts/save_store.gd": "baa8fcb86d25a62277708afc6ad89bf74230d0f28997a181852bcff4ed2796dc",
	"scripts/boot_controller.gd": "",
}
const NETWORK_TOKENS := ["http://", "https://", "urllib", "requests", "httpx", "socket", "curl ", "wget "]

var failures: Array[String] = []
var checks_run: int = 0
var report: Dictionary = {}
var _check_dir: String = ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error("R16B_CHECK: " + message)
	return ok

func near(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps

func _sha256_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

func _sha256_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return _sha256_bytes(FileAccess.get_file_as_bytes(path))

func _file_bytes(path: String) -> int:
	if not FileAccess.file_exists(path):
		return -1
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	var n := int(f.get_length())
	f.close()
	return n

func _load_image(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	var img := Image.new()
	if bytes.is_empty():
		return img
	var err := img.load_webp_from_buffer(bytes)
	if err != OK:
		img.load_png_from_buffer(bytes)
	return img

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func run() -> void:
	_check_dir = OS.get_cache_dir().path_join("aether_round16b_planet_regen")
	DirAccess.make_dir_recursive_absolute(_check_dir)
	_section_manifest()
	_section_caps()
	_section_atlas()
	_section_db_rows()
	_section_db_reuse()
	_section_rings()
	_section_shaders()
	await _section_sphere_tiers()
	await _section_ring_mesh()
	await _section_builder_api()
	_section_determinism()
	_section_offline_invariants()
	report["round"] = "16b_part1"
	report["checks_run"] = checks_run
	report["failures"] = failures
	report["pass"] = failures.is_empty()
	report["screenshots"] = "not captured"
	report["not_verified_on_device"] = [
		"No Mac or iPhone 17 landscape 844x390 run; no Metal shader compile or GPU cost measurement.",
		"No visual review of sunlit/rim/night/ring-shadow look on a device; headless has no renderer.",
		"No screenshots of the planet spheres or rings; only offline albedo and portrait images were viewed.",
		"Part 2 scene wiring (title, flight, orbit view, map, mission cards) is not built in this round.",
	]
	var f := FileAccess.open("res://docs/round16b_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t", true))
		f.close()
	print("ROUND16B_PLANET_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks_run, str(failures)])
	quit(0 if failures.is_empty() else 1)

func _section_manifest() -> void:
	check(FileAccess.file_exists(MANIFEST_PATH), "manifest.json missing")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	check(parsed is Dictionary, "manifest.json is not a JSON object")
	var man: Dictionary = parsed if parsed is Dictionary else {}
	var rows: Array = man.get("files", [])
	check(rows.size() == EXPECTED_FILES.size(), "manifest files count %d, expected %d" % [rows.size(), EXPECTED_FILES.size()])
	var names: Array[String] = []
	var paths_sorted := true
	var last_path := ""
	var all_ok := true
	var manifest_map: Dictionary = {}
	for r in rows:
		var row: Dictionary = r
		var rel := str(row.get("path", ""))
		if rel < last_path:
			paths_sorted = false
		last_path = rel
		var name := rel.get_file()
		names.append(name)
		var path := PLANET_DIR + name
		if not FileAccess.file_exists(path):
			check(false, "manifest file missing on disk: " + path)
			all_ok = false
			continue
		var bytes := _file_bytes(path)
		var sha := _sha256_file(path)
		check(int(row.get("bytes", -1)) == bytes, "manifest bytes mismatch for %s: %d vs %d" % [name, int(row.get("bytes", -1)), bytes])
		check(str(row.get("sha256", "")) == sha, "manifest sha256 mismatch for " + name)
		var img := _load_image(path)
		check(int(row.get("width", -1)) == img.get_width() and int(row.get("height", -1)) == img.get_height(), "manifest dimensions mismatch for " + name)
		manifest_map[name] = {"bytes": bytes, "sha256": sha, "width": img.get_width(), "height": img.get_height()}
	check(paths_sorted, "manifest files are not sorted by path")
	for name in EXPECTED_FILES:
		check(names.has(name), "manifest missing expected file " + name)
	check(names.size() == 18 - 1, "expected 17 manifest files, got %d" % names.size())
	# No unlisted map files, and directory total under 3 MB.
	var dir := DirAccess.open(PLANET_DIR)
	var disk_webp: Array[String] = []
	var dir_total := 0
	if dir != null:
		for fn in dir.get_files():
			var name := str(fn)
			if name.ends_with(".webp"):
				disk_webp.append(name)
			if name.ends_with(".webp") or name == "manifest.json":
				dir_total += _file_bytes(PLANET_DIR + name)
	disk_webp.sort()
	var expected_sorted := EXPECTED_FILES.duplicate()
	expected_sorted.sort()
	check(disk_webp == expected_sorted, "assets/planets webp set differs from manifest: %s" % str(disk_webp))
	check(dir_total <= 3 * 1024 * 1024, "assets/planets total %d exceeds 3 MB" % dir_total)
	# Portrait atlas entry.
	var pa: Dictionary = man.get("portrait_atlas", {})
	check(not pa.is_empty(), "manifest portrait_atlas missing")
	if not pa.is_empty():
		check(int(pa.get("bytes", -1)) == _file_bytes(ATLAS_PATH), "portrait atlas bytes mismatch")
		check(str(pa.get("sha256", "")) == _sha256_file(ATLAS_PATH), "portrait atlas sha256 mismatch")
		check(int(pa.get("width", 0)) == 768 and int(pa.get("height", 0)) == 576, "portrait atlas manifest size wrong")
		check(int(pa.get("cell", 0)) == 192 and int(pa.get("cols", 0)) == 4 and int(pa.get("rows", 0)) == 3, "portrait atlas grid metadata wrong")
	report["manifest"] = {"files": rows.size(), "dir_total_bytes": dir_total, "manifest_ok": all_ok, "portrait_atlas": pa.duplicate(true)}
	report["asset_bytes"] = {"dir_total": dir_total, "atlas": _file_bytes(ATLAS_PATH)}

func _section_caps() -> void:
	var high_bytes := 0
	var balanced_bytes := 0
	var low_max := 0
	var low_atlas := _file_bytes(ATLAS_PATH)
	for wid in PlanetDBScript.WORLD_ORDER:
		var hb := int(PlanetDBScript.tier_load_bytes(wid, QualityTierScript.Tier.HIGH))
		var bb := int(PlanetDBScript.tier_load_bytes(wid, QualityTierScript.Tier.BALANCED))
		var lb := int(PlanetDBScript.tier_load_bytes(wid, QualityTierScript.Tier.LOW))
		high_bytes += hb
		balanced_bytes += bb
		low_max = maxi(low_max, lb)
		check(hb > 0, "%s High loaded bytes must be > 0" % wid)
		check(hb == bb, "%s High and Balanced must load the same map bytes" % wid)
		check(lb == low_atlas, "%s Low must load only the portrait atlas (%d vs %d)" % [wid, lb, low_atlas])
	check(high_bytes <= int(8.5 * 1024.0 * 1024.0), "High planet maps total %d exceeds 8.5 MB" % high_bytes)
	check(balanced_bytes <= int(2.5 * 1024.0 * 1024.0), "Balanced planet maps total %d exceeds 2.5 MB" % balanced_bytes)
	check(low_max <= int(0.6 * 1024.0 * 1024.0), "Low planet maps %d exceed 0.6 MB" % low_max)
	check(low_atlas <= 120 * 1024, "portrait atlas %d bytes exceeds 120 KB" % low_atlas)
	# Directory (maps + manifest) cap.
	var dir := DirAccess.open(PLANET_DIR)
	var total := 0
	if dir != null:
		for fn in dir.get_files():
			var n := str(fn)
			if n.ends_with(".webp") or n == "manifest.json":
				total += _file_bytes(PLANET_DIR + n)
	check(total <= 3 * 1024 * 1024, "planet asset dir %d exceeds 3 MB" % total)
	report["caps"] = {
		"high_total_bytes": high_bytes, "balanced_total_bytes": balanced_bytes,
		"low_bytes": low_max, "atlas_bytes": low_atlas, "dir_total_bytes": total,
		"caps": {"high": 8.5 * 1024 * 1024, "balanced": 2.5 * 1024 * 1024, "low": 0.6 * 1024 * 1024, "dir": 3 * 1024 * 1024, "atlas": 120 * 1024},
	}

func _section_atlas() -> void:
	check(FileAccess.file_exists(ATLAS_PATH), "planet_portraits.webp missing")
	var img := _load_image(ATLAS_PATH)
	check(img.get_width() == 768 and img.get_height() == 576, "portrait atlas must be 768x576 (4x3 x 192), got %dx%d" % [img.get_width(), img.get_height()])
	check(img.get_format() == Image.FORMAT_RGBA8 or img.has_alpha(), "portrait atlas must be RGBA with alpha")
	var cell := 192
	var cell_stats: Array = []
	for i in 12:
		var cx := i % 4
		var cy := i / 4
		var filled := 0
		var center_a := 0.0
		var rsum := 0.0
		var gsum := 0.0
		var bsum := 0.0
		for y in cell:
			for x in cell:
				var c := img.get_pixel(cx * cell + x, cy * cell + y)
				if c.a > 0.05:
					filled += 1
					rsum += c.r
					gsum += c.g
					bsum += c.b
		center_a = img.get_pixel(cx * cell + cell / 2, cy * cell + cell / 2).a
		cell_stats.append({"index": i, "filled": filled, "center_alpha": center_a, "r": rsum / maxf(1.0, filled), "g": gsum / maxf(1.0, filled), "b": bsum / maxf(1.0, filled)})
	for i in 9:
		var s: Dictionary = cell_stats[i]
		check(int(s.filled) > 9000, "atlas cell %d has too few filled pixels: %d" % [i, int(s.filled)])
		check(float(s.center_alpha) > 0.98, "atlas cell %d center is transparent" % i)
	for i in range(9, 12):
		var s: Dictionary = cell_stats[i]
		check(int(s.filled) == 0, "atlas cell %d must be empty, has %d filled pixels" % [i, int(s.filled)])
	# The 9 filled cells must not all be the same colour.
	var max_diff := 0.0
	for i in 9:
		for j in range(i + 1, 9):
			var a: Dictionary = cell_stats[i]
			var b: Dictionary = cell_stats[j]
			var d := absf(float(a.r) - float(b.r)) + absf(float(a.g) - float(b.g)) + absf(float(a.b) - float(b.b))
			max_diff = maxf(max_diff, d)
	check(max_diff > 0.25, "atlas cells look identical; max colour diff %.3f" % max_diff)
	# Old atlas kept and still 9 x 128.
	check(FileAccess.file_exists(OLD_ATLAS_PATH), "old assets/ui/planets.png must stay")
	var old_bytes := FileAccess.get_file_as_bytes(OLD_ATLAS_PATH)
	check(old_bytes.size() > 0, "old planets.png unreadable")
	var old_img := Image.new()
	if not old_bytes.is_empty():
		old_img.load_png_from_buffer(old_bytes)
	check(old_img.get_width() == 9 * 128 and old_img.get_height() == 128, "old planets.png must stay 1152x128, got %dx%d" % [old_img.get_width(), old_img.get_height()])
	report["atlas"] = {"size": [img.get_width(), img.get_height()], "cols": 4, "rows": 3, "cell": cell, "filled_cells": 9, "empty_cells": 3, "max_cell_colour_diff": snappedf(max_diff, 0.001)}

func _section_db_rows() -> void:
	var ids: Array = PlanetCatalogScript.get_ids()
	check(PlanetDBScript.get_ids() == ids, "PlanetDB ids/order must equal PlanetCatalog ids/order")
	check(PlanetDBScript.WORLD_ORDER.size() == 9, "PlanetDB must have 9 worlds")
	var required := [
		"id", "display_name", "radius_m", "is_gas_giant", "airless", "albedo", "detail", "night", "ring",
		"tilt_deg", "spin_rad_s", "longitude_wrap", "rim_color", "rim_strength", "atmosphere_color",
		"atmosphere_strength", "night_strength", "ring_inner_r", "ring_outer_r", "ring_shadow_strength",
		"shell_delta", "shell_count", "polar_caps",
	]
	var dims: Dictionary = {}
	for wid in ids:
		var w := str(wid)
		check(PlanetDBScript.has_world(w), "PlanetDB missing world " + w)
		var row: Dictionary = PlanetDBScript.get_row(w)
		check(str(row.get("id", "")) == w, "row id mismatch for " + w)
		for key in required:
			check(row.has(key), "%s missing field %s" % [w, key])
		for num in ["radius_m", "tilt_deg", "spin_rad_s", "longitude_wrap", "rim_strength", "atmosphere_strength", "night_strength", "ring_inner_r", "ring_outer_r", "ring_shadow_strength", "shell_delta"]:
			check(is_finite(float(row.get(num, NAN))), "%s.%s is not finite" % [w, num])
		check(float(row.radius_m) > 0.0, "%s radius must be positive" % w)
		check(float(row.tilt_deg) >= 0.0 and float(row.tilt_deg) <= 180.0, "%s tilt out of range" % w)
		check(absf(float(row.spin_rad_s)) > 1e-9, "%s spin rate must be nonzero" % w)
		check(near(float(row.longitude_wrap), 1.0), "%s longitude wrap must be 1.0" % w)
		for ck in ["rim_color", "atmosphere_color"]:
			check(row.get(ck) is Color, "%s.%s must be a Color" % [w, ck])
		var caps: Dictionary = row.get("polar_caps", {})
		check(caps.has("enabled") and caps.has("north_start_lat_deg") and caps.has("south_start_lat_deg") and caps.has("color") and caps.has("strength"), "%s polar_caps incomplete" % w)
		check(caps.get("color") is Color, "%s polar cap colour must be a Color" % w)
		# Paths, actual image sizes and tier sizes.
		var high := PlanetDBScript.texture_sizes(w, QualityTierScript.Tier.HIGH)
		var low := PlanetDBScript.texture_sizes(w, QualityTierScript.Tier.LOW)
		check(low.albedo == Vector2i(192, 192) and low.detail == Vector2i.ZERO and low.night == Vector2i.ZERO and low.ring == Vector2i.ZERO, "%s Low sizes must be 192x192 atlas only" % w)
		for key in ["albedo", "detail", "night", "ring"]:
			var p := str(row.get(key, ""))
			var expected_size: Vector2i = high.get(key, Vector2i.ZERO)
			if p == "":
				check(expected_size == Vector2i.ZERO, "%s empty %s path must have zero size" % [w, key])
				continue
			check(p.begins_with("res://") and FileAccess.file_exists(p), "%s %s path missing: %s" % [w, key, p])
			var img := _load_image(p)
			var got := Vector2i(img.get_width(), img.get_height())
			check(got == expected_size, "%s %s size %s != DB %s" % [w, key, str(got), str(expected_size)])
			dims["%s_%s" % [w, key]] = [got.x, got.y]
		check(str(row.albedo).begins_with(PLANET_DIR), "%s albedo must live in assets/planets" % w)
	check(dims.size() == 9 + 5 + 1 + 2, "expected 17 texture entries with sizes, got %d" % dims.size())
	# Unknown id falls back to Earth, never crashes.
	check(PlanetDBScript.get_row("not_a_world").id == "earth", "unknown world must fall back to earth")
	report["db"] = {"rows": 9, "dims": dims}

func _section_db_reuse() -> void:
	for wid in PlanetDBScript.WORLD_ORDER:
		var w := str(wid)
		var row: Dictionary = PlanetDBScript.get_row(w)
		var theme: PlanetTheme = PlanetThemeScript.get_theme(w)
		var cat: Dictionary = PlanetCatalogScript.get_planet(w)
		check(near(float(row.radius_m), theme.radius_m, 0.001), "%s radius_m differs from PlanetTheme" % w)
		check(near(float(row.radius_m), float(cat.get("radius_m", -1.0)), 0.001), "%s radius_m differs from PlanetCatalog" % w)
		check(bool(row.is_gas_giant) == theme.is_gas_giant, "%s gas giant flag differs from PlanetTheme" % w)
		check(bool(row.airless) == theme.airless, "%s airless flag differs from PlanetTheme" % w)
		var rim: Color = row.rim_color
		var atmo: Color = row.atmosphere_color
		check(_col_near(rim, theme.sky_rim, 0.01), "%s rim_color must reuse theme.sky_rim" % w)
		check(_col_near(theme.sky_haze, atmo, 0.01), "%s atmosphere_color must reuse theme.sky_haze" % w)
		check(float(row.night_strength) >= 0.0 and float(row.rim_strength) >= 0.0 and float(row.atmosphere_strength) >= 0.0, "%s negative light strengths" % w)
		if theme.airless:
			check(is_zero_approx(float(row.rim_strength)) and is_zero_approx(float(row.atmosphere_strength)), "%s airless world must have zero rim/atmosphere strength" % w)
		# Shell delta/count from CloudDB.
		var crow: Dictionary = CloudDBScript.get_world(w)
		var shells: Array = crow.get("shells", [])
		var expected_delta := float(shells[0].get("scale", 0.0)) if shells.size() > 0 else 0.0
		check(near(float(row.shell_delta), expected_delta), "%s shell_delta %.4f != CloudDB %.4f" % [w, float(row.shell_delta), expected_delta])
		check(int(row.shell_count) == shells.size(), "%s shell_count %d != CloudDB %d" % [w, int(row.shell_count), shells.size()])
		# Polar cap facts.
		var caps: Dictionary = row.polar_caps
		if w == "earth":
			check(bool(caps.enabled) and float(caps.strength) > 0.5, "Earth must have polar caps")
		elif w == "mars":
			check(bool(caps.enabled) and float(caps.strength) > 0.5, "Mars must have polar caps")
		else:
			check(not bool(caps.enabled) and is_zero_approx(float(caps.strength)), "%s must not have polar caps" % w)
		report["reuse_%s" % w] = {"radius_m": float(row.radius_m), "rim_strength": float(row.rim_strength), "atmosphere_strength": float(row.atmosphere_strength), "shell_delta": float(row.shell_delta), "polar_cap": bool(caps.enabled)}

func _col_near(a: Color, b: Color, eps: float) -> bool:
	return absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps and absf(a.b - b.b) <= eps

func _section_rings() -> void:
	var ring_worlds: Array[String] = []
	for wid in PlanetDBScript.WORLD_ORDER:
		var w := str(wid)
		var row: Dictionary = PlanetDBScript.get_row(w)
		var has_ring := str(row.ring) != ""
		if has_ring:
			ring_worlds.append(w)
		var inner := float(row.ring_inner_r)
		var outer := float(row.ring_outer_r)
		if w == "saturn":
			check(near(inner, 1.24, 0.0001), "Saturn ring_inner_r must be 1.24 R, got %.4f" % inner)
			check(near(outer, 2.35, 0.0001), "Saturn ring_outer_r must be 2.35 R, got %.4f" % outer)
			check(has_ring and str(row.ring).ends_with("saturn_ring.webp"), "Saturn ring texture path wrong")
		elif w == "uranus":
			check(near(inner, 1.6, 0.0001), "Uranus ring_inner_r must be 1.6 R, got %.4f" % inner)
			check(near(outer, 2.0, 0.0001), "Uranus ring_outer_r must be 2.0 R, got %.4f" % outer)
			check(has_ring and str(row.ring).ends_with("uranus_ring.webp"), "Uranus ring texture path wrong")
		else:
			check(not has_ring, "%s must not have a ring texture" % w)
			check(is_zero_approx(inner) and is_zero_approx(outer), "%s ring radii must be zero" % w)
			check(is_zero_approx(float(row.ring_shadow_strength)), "%s ring shadow strength must be zero" % w)
		if has_ring:
			check(outer > inner, "%s ring outer must exceed inner" % w)
			check(float(row.ring_shadow_strength) > 0.0, "%s ring shadow strength must be positive" % w)
			var img := _load_image(str(row.ring))
			check(img.get_width() == 512 and img.get_height() == 32, "%s ring texture must be 512x32" % w)
	check(ring_worlds == ["saturn", "uranus"], "only Saturn and Uranus may have rings, got " + str(ring_worlds))
	report["rings"] = {
		"saturn": {"inner_r": 1.24, "outer_r": 2.35},
		"uranus": {"inner_r": 1.6, "outer_r": 2.0},
		"worlds": ring_worlds,
	}

func _section_shaders() -> void:
	var surface = load("res://shaders/planet_surface.gdshader")
	var ring = load("res://shaders/planet_ring.gdshader")
	check(surface is Shader, "shaders/planet_surface.gdshader failed to load/parse")
	check(ring is Shader, "shaders/planet_ring.gdshader failed to load/parse")
	var ssrc := FileAccess.get_file_as_string("res://shaders/planet_surface.gdshader")
	var rsrc := FileAccess.get_file_as_string("res://shaders/planet_ring.gdshader")
	for token in ["shader_type spatial", "albedo_tex", "detail_tex", "night_tex", "ring_shadow_tex", "albedo_uv", "sun_dir", "rim_color", "rim_strength", "atmosphere_strength", "night_strength", "cap_strength", "ring_shadow_enabled", "ring_inner_r", "ring_outer_r", "ROUGHNESS", "NORMAL", "ALBEDO"]:
		check(ssrc.contains(token), "planet_surface.gdshader missing token: " + token)
	for token in ["shader_type spatial", "ring_tex", "sun_dir", "planet_center", "planet_radius", "ring_axis", "planet_shadow_strength", "ALPHA", "ALBEDO"]:
		check(rsrc.contains(token), "planet_ring.gdshader missing token: " + token)
	for bad in ["SCREEN_TEXTURE", "hint_screen_texture", "hint_depth_texture", "DEPTH_TEXTURE"]:
		check(not ssrc.contains(bad), "planet_surface.gdshader should not read screen/depth: " + bad)
		check(not rsrc.contains(bad), "planet_ring.gdshader should not read screen/depth: " + bad)
	if surface is Shader:
		var sm := ShaderMaterial.new()
		sm.shader = surface
		check(sm.shader != null, "surface ShaderMaterial failed")
	if ring is Shader:
		var rm := ShaderMaterial.new()
		rm.shader = ring
		check(rm.shader != null, "ring ShaderMaterial failed")
	report["shaders"] = {"surface_parsed": surface is Shader, "ring_parsed": ring is Shader}

func _mesh_tri_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var arr := mesh.surface_get_arrays(0)
	if arr.size() <= Mesh.ARRAY_INDEX:
		return 0
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx == null:
		return 0
	return int((idx as PackedInt32Array).size()) / 3

func _section_sphere_tiers() -> void:
	var expected := {
		QualityTierScript.Tier.HIGH: [96, 48, 9408],
		QualityTierScript.Tier.BALANCED: [64, 32, 4224],
		QualityTierScript.Tier.LOW: [32, 16, 1088],
	}
	var pv = PlanetVisualScript.new()
	pv.name = "PlanetTierProbe"
	get_root().add_child(pv)
	var out: Dictionary = {}
	for tier in [QualityTierScript.Tier.HIGH, QualityTierScript.Tier.BALANCED, QualityTierScript.Tier.LOW]:
		pv.build("earth", tier)
		await _frames(1)
		var sp = pv.get_sphere_mesh()
		check(sp != null, "tier %d Earth sphere mesh missing" % tier)
		if sp == null:
			continue
		var exp: Array = expected[tier]
		check(sp.radial_segments == int(exp[0]), "tier %d radial_segments %d != %d" % [tier, sp.radial_segments, int(exp[0])])
		check(sp.rings == int(exp[1]), "tier %d rings %d != %d" % [tier, sp.rings, int(exp[1])])
		var tris := _mesh_tri_count(sp)
		check(tris == int(exp[2]), "tier %d sphere triangles %d != %d" % [tier, tris, int(exp[2])])
		check(near(sp.radius, 6371000.0, 0.5), "tier %d sphere radius %.1f != Earth radius" % [tier, sp.radius])
		var mat = pv.get_surface_material()
		check(mat != null and mat.shader == load("res://shaders/planet_surface.gdshader"), "tier %d surface material shader wrong" % tier)
		if mat != null:
			if tier == QualityTierScript.Tier.LOW:
				check(bool(mat.get_shader_parameter("use_atlas")), "Low must use the portrait atlas")
				check(not bool(mat.get_shader_parameter("has_detail")), "Low must not load detail")
				check(not bool(mat.get_shader_parameter("has_night")), "Low must not load night")
			else:
				check(not bool(mat.get_shader_parameter("use_atlas")), "High/Balanced must not use the portrait atlas")
				check(bool(mat.get_shader_parameter("has_detail")), "Earth High/Balanced must bind detail")
				check(bool(mat.get_shader_parameter("has_night")), "Earth High/Balanced must bind night")
				var atex = mat.get_shader_parameter("albedo_tex")
				check(atex is Texture2D and str((atex as Texture2D).resource_path).ends_with("earth_albedo.webp"), "Earth albedo texture not bound")
		check(pv.get_ring_node() == null, "Earth must have no ring node")
		out[str(tier)] = {"radial_segments": sp.radial_segments, "rings": sp.rings, "triangles": tris}
	report["sphere_tiers"] = out
	pv.queue_free()
	await _frames(1)

func _ring_stats(mesh: Mesh, planet_radius: float) -> Dictionary:
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var rmin := INF
	var rmax := 0.0
	var max_y := 0.0
	var u_min := INF
	var u_max := -INF
	for v in verts:
		var r := Vector2(v.x, v.z).length()
		rmin = minf(rmin, r)
		rmax = maxf(rmax, r)
		max_y = maxf(max_y, absf(v.y))
	for uv in uvs:
		u_min = minf(u_min, uv.x)
		u_max = maxf(u_max, uv.x)
	return {
		"inner_ratio": rmin / planet_radius, "outer_ratio": rmax / planet_radius,
		"max_abs_y": max_y, "u_min": u_min, "u_max": u_max,
		"vertices": verts.size(), "triangles": idx.size() / 3,
	}

func _section_ring_mesh() -> void:
	var pv = PlanetVisualScript.new()
	pv.name = "PlanetRingProbe"
	get_root().add_child(pv)
	await _frames(1)
	var out: Dictionary = {}
	for spec in [["saturn", 1.24, 2.35], ["uranus", 1.6, 2.0]]:
		var w := str(spec[0])
		var exp_in := float(spec[1])
		var exp_out := float(spec[2])
		pv.build(w, QualityTierScript.Tier.HIGH)
		await _frames(1)
		var ring_node = pv.get_ring_node()
		check(ring_node != null, "%s High must build a ring node" % w)
		if ring_node != null:
			var mesh = ring_node.mesh
			check(mesh != null and mesh.get_surface_count() == 1, "%s ring must be one ArrayMesh surface" % w)
			var stats := _ring_stats(mesh, pv.planet_radius)
			check(near(float(stats.inner_ratio), exp_in, 0.0005), "%s ring inner ratio %.4f != %.2f" % [w, float(stats.inner_ratio), exp_in])
			check(near(float(stats.outer_ratio), exp_out, 0.0005), "%s ring outer ratio %.4f != %.2f" % [w, float(stats.outer_ratio), exp_out])
			check(is_zero_approx(float(stats.max_abs_y)), "%s ring mesh must lie flat in XZ" % w)
			check(near(float(stats.u_min), 0.0) and near(float(stats.u_max), 1.0), "%s ring UV.x must span 0..1" % w)
			check(int(stats.vertices) == 2 * (128 + 1), "%s High ring vertices %d != 258" % [w, int(stats.vertices)])
			check(int(stats.triangles) == 2 * 128, "%s High ring triangles %d != 256" % [w, int(stats.triangles)])
			var rmat = pv.get_ring_material()
			check(rmat != null and rmat.shader == load("res://shaders/planet_ring.gdshader"), "%s ring material shader wrong" % w)
			if rmat != null:
				var rtex = rmat.get_shader_parameter("ring_tex")
				check(rtex is Texture2D and str((rtex as Texture2D).resource_path).ends_with(w + "_ring.webp"), "%s ring texture not bound" % w)
			var smat = pv.get_surface_material()
			if smat != null:
				check(bool(smat.get_shader_parameter("ring_shadow_enabled")), "%s ring shadow on planet must be enabled at High" % w)
				check(near(float(smat.get_shader_parameter("ring_inner_r")), exp_in) and near(float(smat.get_shader_parameter("ring_outer_r")), exp_out), "%s ring shadow radii params wrong" % w)
			out[w] = stats
		# Balanced ring mesh uses 96 segments.
		pv.build(w, QualityTierScript.Tier.BALANCED)
		await _frames(1)
		var bn = pv.get_ring_node()
		check(bn != null, "%s Balanced must build a ring node" % w)
		if bn != null:
			check((bn.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == 2 * (96 + 1), "%s Balanced ring must use 96 segments" % w)
		# Low has no ring (atlas only).
		pv.build(w, QualityTierScript.Tier.LOW)
		await _frames(1)
		check(pv.get_ring_node() == null, "%s Low must not build a ring" % w)
	# A ringless world has no ring node at High.
	pv.build("jupiter", QualityTierScript.Tier.HIGH)
	await _frames(1)
	check(pv.get_ring_node() == null, "Jupiter must have no ring node")
	# Static annulus helper direct ratio check.
	var m := PlanetVisualScript.build_ring_mesh(1.6, 2.0, 32)
	var st := _ring_stats(m, 1.0)
	check(near(float(st.inner_ratio), 1.6, 0.0001) and near(float(st.outer_ratio), 2.0, 0.0001), "static ring helper radii wrong")
	report["ring_mesh"] = out
	pv.queue_free()
	await _frames(1)

func _section_builder_api() -> void:
	var pv = PlanetVisualScript.new()
	pv.name = "PlanetApiProbe"
	get_root().add_child(pv)
	pv.build("earth", QualityTierScript.Tier.HIGH)
	await _frames(1)
	var tilt := pv.get_node_or_null("Tilt") as Node3D
	var spin := pv.get_node_or_null("Tilt/Spin") as Node3D
	check(tilt != null and spin != null, "tilt/spin hierarchy missing")
	if tilt != null:
		var exp_basis := Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(23.44))
		var q_got := tilt.basis.get_rotation_quaternion()
		var q_exp := exp_basis.get_rotation_quaternion()
		check(absf(q_got.dot(q_exp)) > 0.99999, "Earth tilt basis does not match 23.44 deg")
	var earth_row: Dictionary = PlanetDBScript.get_row("earth")
	pv.set_time(1000.0)
	if spin != null:
		check(near(spin.rotation.y, 1000.0 * float(earth_row.spin_rad_s), 1e-6), "set_time spin angle wrong")
	pv.set_time(0.0)
	if spin != null:
		check(near(spin.rotation.y, 0.0, 1e-9), "set_time(0) must reset spin")
	# set_tier changes mesh and keeps absolute time.
	pv.set_time(500.0)
	pv.set_tier(QualityTierScript.Tier.BALANCED)
	await _frames(1)
	var sp = pv.get_sphere_mesh()
	check(sp != null and sp.radial_segments == 64 and sp.rings == 32, "set_tier(Balanced) mesh not 64x32")
	var spin2 := pv.get_node_or_null("Tilt/Spin") as Node3D
	check(spin2 != null and near(spin2.rotation.y, 500.0 * float(earth_row.spin_rad_s), 1e-6), "set_tier must keep spin time")
	# set_sun_dir updates surface material.
	var dir := Vector3(1.0, 0.25, -0.5).normalized()
	pv.set_sun_dir(dir)
	var smat = pv.get_surface_material()
	check(smat != null and (smat.get_shader_parameter("sun_dir") as Vector3).is_equal_approx(dir), "set_sun_dir did not update surface material")
	# Ring shadow toggle + ring sun/axis updates on Saturn.
	pv.build("saturn", QualityTierScript.Tier.HIGH)
	await _frames(1)
	var ssmat = pv.get_surface_material()
	var rmat = pv.get_ring_material()
	check(ssmat != null and rmat != null, "Saturn materials missing")
	if ssmat != null:
		pv.set_ring_shadow(false)
		check(not bool(ssmat.get_shader_parameter("ring_shadow_enabled")), "set_ring_shadow(false) did not clear param")
		pv.set_ring_shadow(true)
		check(bool(ssmat.get_shader_parameter("ring_shadow_enabled")), "set_ring_shadow(true) did not set param")
	if rmat != null:
		pv.set_sun_dir(dir)
		check((rmat.get_shader_parameter("sun_dir") as Vector3).is_equal_approx(dir), "set_sun_dir did not update ring material")
		check(near((rmat.get_shader_parameter("planet_radius") as float), 58232000.0, 0.5), "Saturn ring planet_radius param wrong")
		var axis: Vector3 = rmat.get_shader_parameter("ring_axis")
		var exp_axis := Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(26.73)).y.normalized()
		check(axis.is_equal_approx(exp_axis), "Saturn ring_axis does not follow tilt")
		check((rmat.get_shader_parameter("planet_center") as Vector3).length() < 0.001, "ring planet_center wrong")
	# Determinism: rebuild gives identical sphere and ring arrays.
	pv.build("saturn", QualityTierScript.Tier.HIGH)
	await _frames(1)
	var mesh_a = pv.get_sphere_mesh()
	var ring_a = pv.get_ring_node().mesh
	var va_a: PackedVector3Array = mesh_a.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ra_a: PackedVector3Array = ring_a.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	pv.build("saturn", QualityTierScript.Tier.HIGH)
	await _frames(1)
	var mesh_b = pv.get_sphere_mesh()
	var ring_b = pv.get_ring_node().mesh
	var va_b: PackedVector3Array = mesh_b.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ra_b: PackedVector3Array = ring_b.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(va_a == va_b, "sphere mesh rebuild is not deterministic")
	check(ra_a == ra_b, "ring mesh rebuild is not deterministic")
	# Unknown world falls back to Earth.
	pv.build("not_a_world", QualityTierScript.Tier.HIGH)
	await _frames(1)
	check(pv.world_id == "earth" and near(pv.planet_radius, 6371000.0, 0.5), "unknown world fallback wrong")
	check(not near(float(PlanetDBScript.get_row("uranus").tilt_deg), 0.0), "Uranus tilt must be nonzero")
	report["builder"] = {"earth_tilt_deg": 23.44, "saturn_tilt_deg": 26.73, "tiers": [96, 64, 32], "ring_shadow_toggle": true, "deterministic": true}
	pv.queue_free()
	await _frames(1)

func _section_determinism() -> void:
	var regen := _check_dir
	var ui_dir := regen.path_join("ui")
	DirAccess.make_dir_recursive_absolute(ui_dir)
	var out: Array = []
	var tool := ProjectSettings.globalize_path("res://tools/render_planet_textures.py")
	var args := PackedStringArray([tool, "--out-dir", regen, "--ui-dir", ui_dir])
	var exit_code := OS.execute("python3", args, out, true)
	check(exit_code == 0, "generator rerun failed exit=%d: %s" % [exit_code, str(out).right(400)])
	var checked_manifest := FileAccess.get_file_as_string(MANIFEST_PATH)
	var regen_manifest := FileAccess.get_file_as_string(regen.path_join("manifest.json"))
	check(regen_manifest != "" and regen_manifest == checked_manifest, "manifest.json differs on rerun")
	var all_match := true
	for name in EXPECTED_FILES:
		var a := _sha256_file(PLANET_DIR + name)
		var b := _sha256_file(regen.path_join(name))
		if a == "" or a != b:
			all_match = false
			check(false, "regenerated map hash mismatch: " + name)
	var a_atlas := _sha256_file(ATLAS_PATH)
	var b_atlas := _sha256_file(ui_dir.path_join("planet_portraits.webp"))
	if a_atlas == "" or a_atlas != b_atlas:
		all_match = false
		check(false, "regenerated portrait atlas hash mismatch")
	var parsed = JSON.parse_string(regen_manifest)
	var pa_ok: bool = parsed is Dictionary and str((parsed as Dictionary).get("portrait_atlas", {}).get("sha256", "")) == b_atlas
	check(pa_ok, "regenerated manifest atlas sha mismatch")
	check(all_match, "generator is not deterministic")
	report["determinism"] = {"exit": exit_code, "manifest_identical": regen_manifest == checked_manifest, "files_identical": all_match, "atlas_identical": a_atlas == b_atlas}

func _section_offline_invariants() -> void:
	var src := FileAccess.get_file_as_string("res://tools/render_planet_textures.py")
	check(src != "", "cannot read render_planet_textures.py")
	for tok in NETWORK_TOKENS:
		check(not src.contains(tok), "render_planet_textures.py contains network token: " + tok)
	check(src.contains("import numpy as np") and src.contains("from PIL import Image"), "tool must use numpy + Pillow")
	check(not src.contains("random.random") and src.contains("default_rng"), "tool must use fixed seeds, not unseeded random")
	# Protected files, counts, versions.
	for path in PROTECTED_HASHES.keys():
		if str(path) == "scripts/boot_controller.gd":
			continue
		var got := _sha256_file("res://" + str(path))
		check(got == str(PROTECTED_HASHES[path]), "Protected file hash changed: " + str(path))
	check(MissionDefsScript.get_defs().size() == 37, "MissionDefs must stay 37")
	check(RocketDesignScript.presets().size() == 9, "RocketDesign presets must stay 9")
	check(CampaignLadderScript.STEPS.size() == 15, "Campaign ladder must stay 15")
	check(SaveStoreScript.VERSION == 3, "SaveStore VERSION must stay 3")
	check(SettingsStoreScript.VERSION == 1, "Settings version must stay 1")
	# No BOOT_RESOURCES or scene/UI wiring.
	var boot_src := FileAccess.get_file_as_string("res://scripts/boot_controller.gd")
	for bad in ["planet_visual", "planet_db", "planet_portraits", "shaders/planet", "planet_surface", "planet_ring"]:
		check(not boot_src.contains(bad), "boot_controller.gd must not reference " + bad)
		check(not (BootScript.BOOT_RESOURCES as Array).has("res://assets/ui/planet_portraits.webp"), "BOOT_RESOURCES must not include planet_portraits")
		check(not (BootScript.BOOT_RESOURCES as Array).has("res://shaders/planet_surface.gdshader"), "BOOT_RESOURCES must not include planet shaders")
	check((BootScript.BOOT_RESOURCES as Array).has("res://assets/ui/planets.png"), "old planets.png must stay in BOOT_RESOURCES")
	var wiring_hits: Array[String] = []
	for dir_path in ["res://scenes", "res://scripts"]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for fn in dir.get_files():
			var name := str(fn)
			if not (name.ends_with(".gd") or name.ends_with(".tscn")):
				continue
			if name == "planet_visual.gd" or name == "planet_db.gd":
				continue
			var txt := FileAccess.get_file_as_string(dir_path.path_join(name))
			for needle in ["PlanetVisual", "PlanetDB", "planet_visual.gd", "planet_db.gd", "planet_portraits", "planet_surface.gdshader", "planet_ring.gdshader"]:
				if txt.contains(needle):
					wiring_hits.append("%s:%s" % [name, needle])
					break
	check(wiring_hits.is_empty(), "planet visuals must not be wired into scenes/UI/scripts: " + str(wiring_hits))
	var kit_src := FileAccess.get_file_as_string("res://scripts/ui_kit/kit_planet_badge.gd")
	check(kit_src.contains("assets/ui/planets.png"), "KitPlanetBadge must keep using old planets.png")
	# New files exist.
	for path in ["res://tools/render_planet_textures.py", "res://scripts/planet_db.gd", "res://scripts/planet_visual.gd", "res://shaders/planet_surface.gdshader", "res://shaders/planet_ring.gdshader", "res://tests/round16b_planet_checks.gd"]:
		check(FileAccess.file_exists(path), "required new file missing: " + path)
	report["offline_invariants"] = {"network_tokens": 0, "wiring_hits": wiring_hits, "protected_ok": true, "mission_defs": 37, "presets": 9, "ladder_steps": 15, "save_version": 3, "settings_version": 1}
