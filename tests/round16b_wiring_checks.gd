extends SceneTree
## Round 16b part 2 checks: title/flight/map/card wiring, shared map SubViewport
## rates, Saturn/Uranus rings, cloud ownership, portraits, Low baked paths,
## shader preload, old planets.png users and protected files.
## Run: godot --headless --path . --fixed-fps 60 --script tests/round16b_wiring_checks.gd

const PlanetDBScript = preload("res://scripts/planet_db.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const PlanetVisualScript = preload("res://scripts/planet_visual.gd")
const PlanetPreviewScript = preload("res://scripts/planet_preview.gd")
const PlanetPortraitScript = preload("res://scripts/planet_portrait_badge.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")
const BootScript = preload("res://scripts/boot_controller.gd")
const Round14FlightScript = preload("res://scripts/round14_flight_ui.gd")
const LoadingTraceScript = preload("res://scripts/loading_trace.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")

const PROTECTED_HASHES := {
	"scripts/rocket_math.gd": "0f90abb3da76ec2d15e8f6d16863e8e78054483d773bd6bdb5892e9171bbeddb",
	"scripts/combo_table.gd": "167c9d03f923d948d48d73225ab10ecb3ade949adc3c2a1e38148f7a15601b2c",
	"scripts/rocket_design.gd": "17b7723eaba3bf5f0d7b40c639bcbdd4f6da29ad52a3e5e43331ce8762871ca9",
	"scripts/mission_defs.gd": "7a6398a5b75ef663fb959a9446eb891e5dad3836bcbe47d5e1e16912c98654c9",
	"scripts/campaign_ladder.gd": "491323f38ffefbce02d071cfa2e510a64b6082c2dbfb34808d35ac4b07ad37e1",
	"scripts/save_store.gd": "baa8fcb86d25a62277708afc6ad89bf74230d0f28997a181852bcff4ed2796dc",
	"scripts/cloud_system.gd": "780ca126d742879f1ad1f60f9ad6ff3cf4bf41cd1a0306d5c48fb6043353bbb2",
	"scripts/cloud_db.gd": "9d517966919d72bea9dc1266e925461fcfcc45cb6802dea9dd1be45cefec92be",
	"scripts/cloud_decks.gd": "50f7dfac317be982dbfa0f5e1d305dc7409b83af898b51046bdcb17a58ded0f5",
	"scripts/cloud_overlay.gd": "ba30098d4925e925ff8f91607cc5cc58625e56b05b5cd316f8fab13a61543d53",
	"scripts/cloud_density.gd": "e2d2146bde7db22f3e955f44206de045d730a11bd7d5e1a0866943c03123183c",
	"scripts/cloud_flight.gd": "64fe247a5f8166c0f79b54412567212b0c4328a3530c6262e208a39c896efad8",
	"scripts/ui_kit/kit_planet_badge.gd": "654030025f7af2a6a6d32bac19be192d0930e97497f3746d00da8a24d03a847f",
	"assets/ui/planets.png": "5f96d3d1caf7c2d39454f3556127348acfd2d8db50ab98e8c78dabfa3ff8eb46",
	"tools/gen_planet_atlas.gd": "c8cb740027c514dcda039881cab2547df1ec4c0a150392e6b654cfa18db281e5",
}

class FakeSession extends RefCounted:
	var primary_id: String = "earth"
	var warp_multiplier: float = 1.0

class FakeMap extends RefCounted:
	var session = null

var failures: Array[String] = []
var checks_run: int = 0
var report: Dictionary = {}
var _boot = null
var _main: Node = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error("R16B_WIRING: " + message)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _sha256_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()

func _reset_state() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(false)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)

func _wait_boot(boot, max_sec: float = 120.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not boot.boot_ok and not (boot.screen != null and boot.screen.error_active):
		if float(Time.get_ticks_msec() - t0) / 1000.0 > max_sec:
			return false
		await process_frame
	return true

func _section_protected() -> void:
	for path in PROTECTED_HASHES.keys():
		check(_sha256_file("res://" + str(path)) == str(PROTECTED_HASHES[path]), "Protected/cloud/old atlas file changed: " + str(path))
	for tid in ["scripts/round13_ui.gd", "scripts/round14_flight_ui.gd", "scripts/round14_ui.gd"]:
		var src := FileAccess.get_file_as_string("res://" + tid)
		check(src.find("KitPlanetBadge") >= 0 or src.contains("PlanetPortraitBadgeScript"), tid + " lost its planet badge code")

func _trace_events() -> Array:
	var path := str(_boot.trace_path) if _boot != null else "user://loading_trace.json"
	if not FileAccess.file_exists(path):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and (parsed as Dictionary).get("events", []) is Array:
		return (parsed as Dictionary).get("events", [])
	return []

func _section_boot_and_title(trace_ms: Dictionary) -> void:
	var menu = _main.get_node("UI/Menu")
	var gm = _main.get_node("GameManager")
	var title = menu.get_node("TitleScene")
	var boot_list: Array = BootScript.BOOT_RESOURCES
	for need in ["res://shaders/planet_surface.gdshader", "res://shaders/planet_ring.gdshader", "res://assets/planets/earth_albedo.webp", "res://assets/planets/earth_detail.webp", "res://assets/planets/earth_night.webp", "res://assets/ui/planet_portraits.webp", "res://assets/ui/planets.png"]:
		check(boot_list.has(need), "BOOT_RESOURCES missing " + need)
	check(not boot_list.has("res://assets/title_earth.gdshader"), "unused title_earth.gdshader must not load at boot")
	var pv_src := FileAccess.get_file_as_string("res://scripts/planet_visual.gd")
	check(pv_src.contains("res://shaders/planet_surface.gdshader") and pv_src.contains("res://shaders/planet_ring.gdshader"), "PlanetVisual must preload both planet shaders")
	check(_boot.screen != null and not _boot.screen.visible, "loader must hide after first title frames")
	var ev_names: Array = []
	var title_view_idx := -1
	var title_visible_idx := -1
	var evs: Array = _trace_events()
	for i in evs.size():
		var row: Dictionary = evs[i] as Dictionary
		var en := str(row.get("event", ""))
		ev_names.append(en)
		if en == "title_visible":
			title_visible_idx = i
		if en == "step_done" and str((row.get("data", {}) as Dictionary).get("id", "")) == "title_view":
			title_view_idx = i
	check(ev_names.has("title_visible") and title_view_idx >= 0, "boot trace missing title_view/title_visible")
	check(title_view_idx >= 0 and title_visible_idx > title_view_idx, "title_view must finish before title_visible")
	check(trace_ms.get("title_visible_ms", -1.0) > 0.0, "title_visible time missing")

	# High title: PlanetVisual Earth, aligned atmosphere and cloud shell.
	title.set_active(true)
	await _frames(2)
	check(int(title._tier) == QualityTierScript.current_tier, "title tier did not follow current tier")
	check(title._planet_visual != null and title._planet_visual.world_id == "earth", "title Earth planet_visual missing")
	check(title._planet_visual != null and int(title._planet_visual.tier) == QualityTierScript.Tier.HIGH, "High title must build the High globe")
	var earth := title.find_child("EarthLimb", true, false) as MeshInstance3D
	check(earth != null and (earth.material_override as ShaderMaterial).shader == load("res://shaders/planet_surface.gdshader"), "Title Earth must use planet_surface.gdshader")
	var atmo := title.find_child("EarthAtmosphere", true, false) as MeshInstance3D
	var shell := title.find_child("EarthCloudShell", true, false) as MeshInstance3D
	check(atmo != null and atmo.position.is_equal_approx(title.EARTH_CENTER), "title atmosphere shell not at globe centre")
	check(shell != null and shell.position.is_equal_approx(title.EARTH_CENTER), "title cloud shell not at globe centre")
	if shell != null:
		var sm := shell.mesh as SphereMesh
		check(sm != null and is_equal_approx(sm.radius, title.EARTH_RADIUS * 1.010), "title cloud shell radius must be 1.010 Earth radius")
	if atmo != null:
		var am := atmo.mesh as SphereMesh
		check(am != null and is_equal_approx(am.radius, title.EARTH_RADIUS * 1.035), "title atmosphere shell radius must be 1.035 Earth radius")
	check(title._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "High title viewport must update when active")
	title.set_active_backdrop_paused(true)
	check(title._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED and title.visible, "title pause hook must disable viewport and keep title")
	title.set_active_backdrop_paused(false)
	check(title._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "title pause hook did not resume")

	title.set_tier(QualityTierScript.Tier.BALANCED)
	await _frames(2)
	check(title._planet_visual != null and int(title._planet_visual.tier) == QualityTierScript.Tier.BALANCED, "Balanced title must rebuild the planet_visual globe")
	check(title._planet_visual.get_sphere_mesh().radial_segments == 64, "Balanced title globe must use 64x32 sphere")
	check(title._planet_visual.get_sphere_mesh().rings == 32, "Balanced title globe rings wrong")

	title.set_tier(QualityTierScript.Tier.LOW)
	await _frames(2)
	check(title._planet_visual == null and title.find_child("EarthLimb", true, false) == null, "Low title must not build a 3D globe")
	check(not title.visible, "Low title must hide the 3D layer and keep the baked backdrop")
	check(title._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Low title viewport must be disabled")
	var low_budget: Dictionary = title.get_budget()
	check(str(low_budget.get("earth_source", "")) == "baked_backdrop", "Low title must report the baked backdrop path")
	title.set_tier(QualityTierScript.Tier.HIGH)
	await _frames(2)
	check(title._planet_visual != null and title.visible and title._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "High title did not rebuild after Low")
	report["title"] = {"high_uses_planet_visual": true, "balanced_64x32": true, "low_baked": true, "low_source": str(low_budget.get("earth_source", "")), "high_triangles": int(title.get_budget().get("triangles", 0))}
	var src := FileAccess.get_file_as_string("res://scripts/menu_controller.gd")
	check(src.count("title_scene.set_tier(") >= 2, "menu must call TitleScene.set_tier on startup and tier change")

func _section_flight() -> void:
	var gm = _main.get_node("GameManager")
	var world := _main.get_node("World")
	var df := _main.get_node("DirectionalSun") as DirectionalLight3D
	gm.apply_planet_visual_tier(QualityTierScript.Tier.HIGH)
	var rings_ok := true
	for wid in PlanetDBScript.get_ids():
		var row: Dictionary = PlanetDBScript.get_row(wid)
		gm._sync_planet_visual(str(wid), float(row.radius_m))
		var pv = gm.planet_visual
		check(pv != null, "flight: no PlanetVisual for " + str(wid))
		if pv == null:
			continue
		check(pv.world_id == str(wid), "flight: wrong world " + str(pv.world_id))
		check(pv.get_parent() == world and pv.get_parent().name != "CloudSystem", "flight: globe must live under World, not CloudSystem")
		check(pv.position.is_equal_approx(Vector3(0.0, -float(row.radius_m), 0.0)), "flight: globe centre must be planet centre")
		check(is_equal_approx(pv.scale.x, 0.99997), "flight: globe must sit just below terrain radius")
		var has_ring: bool = pv.get_ring_node() != null
		var want_ring: bool = str(wid) == "saturn" or str(wid) == "uranus"
		check(has_ring == want_ring, "flight: ring presence wrong for " + str(wid))
		if want_ring:
			rings_ok = rings_ok and has_ring and (pv.get_ring_node().material_override as ShaderMaterial).shader == load("res://shaders/planet_ring.gdshader")
		var surf: ShaderMaterial = pv.get_surface_material()
		check(surf != null and surf.shader == load("res://shaders/planet_surface.gdshader"), "flight: surface shader missing for " + str(wid))
		var expected_sun := df.global_transform.basis.z.normalized()
		check((surf.get_shader_parameter("sun_dir") as Vector3).is_equal_approx(expected_sun), "flight: sun direction must come from the scene for " + str(wid))
	check(rings_ok, "flight: Saturn/Uranus ring must use planet_ring.gdshader")
	gm._sync_planet_visual("saturn", float(PlanetDBScript.get_row("saturn").radius_m))
	gm.apply_planet_visual_tier(QualityTierScript.Tier.BALANCED)
	check(gm.planet_visual != null and int(gm.planet_visual.tier) == QualityTierScript.Tier.BALANCED and gm.planet_visual.get_ring_node() != null, "Balanced flight Saturn ring missing")
	check(gm.planet_visual.get_sphere_mesh().radial_segments == 64, "Balanced flight globe must use 64 segments")
	gm.apply_planet_visual_tier(QualityTierScript.Tier.LOW)
	check(gm.planet_visual == null and world.get_node_or_null("PlanetVisual") == null, "Low flight must not keep a 3D globe")
	gm.apply_planet_visual_tier(QualityTierScript.Tier.HIGH)
	check(gm.planet_visual != null and int(gm.planet_visual.tier) == QualityTierScript.Tier.HIGH, "High flight did not rebuild after Low")
	var qsrc := FileAccess.get_file_as_string("res://scripts/quality_tier.gd")
	check(qsrc.contains("apply_planet_visual_tier"), "QualityTier.apply must forward tier changes to the flight globe")
	var gsrc := FileAccess.get_file_as_string("res://scripts/game_manager.gd")
	check(gsrc.contains("_sync_planet_visual(planet_id") and gsrc.contains("_update_planet_visual(delta)"), "GameManager must sync and spin the flight globe")
	report["flight"] = {"worlds": 9, "rings_saturn_uranus": rings_ok, "low_3d": false, "sun_from_scene": true}

func _section_map() -> void:
	var host := Control.new()
	host.name = "WiringMapHost"
	host.size = Vector2(844, 390)
	get_root().add_child(host)
	var fm := FakeMap.new()
	var sess := FakeSession.new()
	sess.primary_id = "earth"
	fm.session = sess
	var map14 = Round14FlightScript.MapRound14.new()
	map14.name = "WiringMapProbe"
	map14.map = fm
	map14.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(map14)
	map14.set_process(false)
	map14.size = Vector2(844, 390)
	map14.apply_tier(QualityTierScript.Tier.HIGH)
	map14.apply_layout(Vector2(844, 390), Rect2(104.0, 12.0, 636.0, 182.0), true)
	await _frames(1)
	check(map14.preview == null, "map preview must be created lazily, not at instance time")
	map14._tick_preview(1.0 / 60.0)
	var pv = map14.preview
	check(pv != null, "High map preview missing after first tick")
	if pv != null:
		check(pv.get_viewport_node() is SubViewport, "map preview must own one SubViewport")
		check(pv.get_viewport_node().size == Vector2i(256, 256), "map preview must be 256x256")
		check(pv.get_viewport_node().render_target_update_mode != SubViewport.UPDATE_ALWAYS, "map preview must never use UPDATE_ALWAYS")
		var vp_id: int = pv.get_viewport_node().get_instance_id()
		var configure_ms: Dictionary = {}
		for wid in PlanetDBScript.get_ids():
			sess.primary_id = str(wid)
			map14._tick_preview(1.0 / 60.0)
			configure_ms[str(wid)] = map14.last_preview_ms
			check(map14.preview == pv and pv.get_viewport_node().get_instance_id() == vp_id, "map preview must reuse the one shared SubViewport for " + str(wid))
			check(pv.world_id == str(wid), "map preview did not switch world to " + str(wid))
			if wid in ["saturn", "uranus"]:
				check(pv.get_planet_visual().get_ring_node() != null, "map preview ring missing for " + str(wid))
				check(pv.ring_fits_in_view(), "map preview ring would be clipped for " + str(wid))
		sess.primary_id = "saturn"
		map14._tick_preview(1.0 / 60.0)
		var sv_counts_before: int = map14.find_children("*", "SubViewport", true, false).size()
		check(sv_counts_before == 1, "map must have exactly one SubViewport, got %d" % sv_counts_before)
		# Rate gates with a fixed 60 Hz delta: 1 s -> 20 High, 15 Balanced.
		pv.configure("saturn", QualityTierScript.Tier.HIGH)
		var high_updates := 0
		for i in 60:
			if pv.tick(1.0 / 60.0, true):
				high_updates += 1
		check(high_updates == 20, "High map preview must update <= 20 Hz, got %d in 1 s" % high_updates)
		check(pv.updates == high_updates, "High map preview update counter mismatch")
		pv.configure("saturn", QualityTierScript.Tier.BALANCED)
		var bal_updates := 0
		for i in 60:
			if pv.tick(1.0 / 60.0, true):
				bal_updates += 1
		check(bal_updates == 15, "Balanced map preview must update <= 15 Hz, got %d in 1 s" % bal_updates)
		var before_hidden: int = pv.updates
		for i in 30:
			pv.tick(1.0 / 60.0, false)
		check(pv.updates == before_hidden and pv.get_viewport_node().render_target_update_mode == SubViewport.UPDATE_DISABLED, "hidden map preview must not update")
		report["map"] = {"subviewports_high": sv_counts_before, "subviewports_worlds": 1, "high_hz": high_updates, "balanced_hz": bal_updates, "size": [256, 256], "ring_saturn_fits": pv.ring_fits_in_view(), "world_configure_ms": configure_ms}
	# 844x390 fit of the preview and portrait rects inside the diagram.
	for tier_v in [QualityTierScript.Tier.HIGH, QualityTierScript.Tier.LOW]:
		map14.apply_tier(tier_v)
		var pr: Rect2 = map14.preview_rect()
		var po: Rect2 = map14.portrait_rect()
		check(map14.diagram_rect.encloses(pr), "844x390 preview rect outside diagram at tier %d" % tier_v)
		check(map14.diagram_rect.encloses(po), "844x390 portrait rect outside diagram at tier %d" % tier_v)
		var pill_rect: Rect2 = map14.pill_row.get_global_rect()
		check(not pr.intersects(pill_rect), "844x390 preview overlaps warp pills at tier %d" % tier_v)
	# Low: no preview, no SubViewport, only the portrait atlas.
	map14.apply_tier(QualityTierScript.Tier.LOW)
	check(map14.preview == null, "Low map must drop the 3D preview")
	map14._tick_preview(0.1)
	check(map14.preview == null, "Low map must never create a preview on tick")
	var low_sv: int = map14.find_children("*", "SubViewport", true, false).size()
	check(low_sv == 0, "Low map must create zero SubViewports, got %d" % low_sv)
	sess.primary_id = "earth"
	map14.queue_free()
	await _frames(1)
	host.queue_free()
	await _frames(1)

func _section_portraits() -> void:
	var atlas: Texture2D = PlanetPortraitScript.ensure_atlas()
	check(atlas != null, "portrait atlas did not load")
	var cells: Array = []
	for wid in PlanetDBScript.get_ids():
		var sr: Rect2 = PlanetPortraitScript.source_rect(str(wid))
		check(sr.size == Vector2(192, 192), "portrait cell must be 192 px for " + str(wid))
		check(sr.position.x >= 0.0 and sr.position.x + sr.size.x <= 768.0 and sr.position.y >= 0.0 and sr.position.y + sr.size.y <= 576.0, "portrait cell outside atlas for " + str(wid))
		check(not cells.has(sr), "portrait cells must be unique for " + str(wid))
		cells.append(sr)
		var badge = PlanetPortraitScript.new(str(wid), 32.0, false)
		check(badge.planet_id == str(wid) and is_equal_approx(badge.badge_size, 32.0), "portrait badge init wrong for " + str(wid))
		badge.free()
	var src13 := FileAccess.get_file_as_string("res://scripts/round13_ui.gd")
	check(src13.contains("PlanetPortraitBadgeScript.new(\"earth\", 40.0, false)"), "Mission Control hero badge must use the portrait atlas")
	check(src13.contains("PlanetPortraitBadgeScript.new(str(pid), 32.0, false)"), "Mission Control world strip must use the portrait atlas")
	check(src13.contains("PlanetPortraitBadgeScript.new(group_planet, 24.0, false)"), "Campaign group header must use the portrait atlas")
	check(src13.contains("PlanetPortraitBadgeScript.draw_portrait(self, planet_id, Rect2(cx - 6.0"), "Campaign spine badge must use the portrait atlas")
	check(src13.contains("PlanetPortraitBadgeScript.draw_portrait(self, planet_id, Rect2(18.0 if not small"), "Results card badge must use the portrait atlas")
	# R1 Title removed the old Continue card art and planets.png badge entirely.
	var src18 := FileAccess.get_file_as_string("res://scripts/round18_title.gd")
	check(not src18.contains("KitPlanetBadge") and not src18.contains("planets.png"), "R1 Title must not use the old planet-atlas placeholder art")
	var src14f := FileAccess.get_file_as_string("res://scripts/round14_flight_ui.gd")
	check(src14f.contains("KitPlanetBadge.new(\"earth\", 20.0, false)"), "HUD phase badge must keep old planets.png badge")
	check(src14f.contains("KitPlanetBadge.draw_badge(self, planet_id, Rect2(chip_r.position.x + 6.0"), "HUD phase chip must keep old planets.png badge")
	var src14u := FileAccess.get_file_as_string("res://scripts/round14_ui.gd")
	check(src14u.contains("KitPlanetBadge.new(\"earth\", 40.0, true)"), "Preflight badge must keep old planets.png badge")
	check(FileAccess.file_exists("res://assets/ui/planets.png") and FileAccess.file_exists("res://tools/gen_planet_atlas.gd"), "old atlas and generator must stay")
	report["portraits"] = {"atlas": "res://assets/ui/planet_portraits.webp", "cells": 9, "cell_px": 192, "scoped": ["mission_control_hero", "mission_control_world_strip", "campaign_group_header", "campaign_spine", "results_card"], 		"old_users": ["hud_phase", "pause_header", "preflight"]}

func run() -> void:
	_section_protected()
	_reset_state()
	var boot_scene = load("res://scenes/boot.tscn")
	check(boot_scene != null, "boot.tscn did not load")
	if boot_scene != null:
		_boot = boot_scene.instantiate()
		_boot.auto_start = false
		_boot.trace_path = "user://round16b_wiring_trace.json"
		get_root().add_child(_boot)
		await _frames(1)
		_boot._start_boot()
		var finished := await _wait_boot(_boot)
		check(finished and _boot.boot_ok, "boot did not finish: " + str(_boot.screen.error_step) + " " + str(_boot.screen.error_detail))
		if _boot.boot_ok:
			_main = _boot.main_node
			var trace_ms := {}
			for e in _trace_events():
				var row: Dictionary = e as Dictionary
				if str(row.get("event", "")) == "title_visible":
					trace_ms["title_visible_ms"] = float(row.get("t_ms", -1.0))
			await _section_boot_and_title(trace_ms)
			await _section_flight()
			await _section_map()
			_section_portraits()
			report["title_time_ms"] = trace_ms.get("title_visible_ms", -1.0)
			report["boot_resources"] = BootScript.BOOT_RESOURCES.size()
	if _boot != null and is_instance_valid(_boot):
		if _boot.main_node != null and is_instance_valid(_boot.main_node):
			_boot.main_node.queue_free()
		_boot.queue_free()
	await _frames(2)
	QualityTierScript.current_tier = QualityTierScript.Tier.HIGH
	report["checks"] = checks_run
	report["failures"] = failures.duplicate()
	var f := FileAccess.open("res://docs/round16b_wiring_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("ROUND16B_WIRING_CHECKS checks=%d failures=%d" % [checks_run, failures.size()])
	if failures.is_empty():
		print("ROUND16B_WIRING_CHECKS PASS")
	else:
		print("ROUND16B_WIRING_CHECKS FAIL " + str(failures))
	quit(0 if failures.is_empty() else 1)
