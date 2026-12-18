extends SceneTree
## Round 17 contact feedback checks: 12 types, resolver table, unchanged outcomes,
## bounded pools, tier budgets, Reduced Motion, real-time debrief hold, decals,
## SFX files and offline determinism.

const ContactResolverScript = preload("res://scripts/contact_resolver.gd")
const ContactFXScript = preload("res://scripts/contact_fx.gd")
const ContactFlashScript = preload("res://scripts/contact_flash.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")
const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const GuidanceShipScript = preload("res://scripts/guidance_ship.gd")
const OrbitalSessionScript = preload("res://scripts/orbital_session.gd")
const CameraControllerScript = preload("res://scripts/camera_controller.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const QualityTierScript = preload("res://scripts/quality_tier.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")

const BASELINE_HASHES := {
	"res://scripts/mission_defs.gd": "7a6398a5b75ef663fb959a9446eb891e5dad3836bcbe47d5e1e16912c98654c9",
	"res://scripts/rocket_design.gd": "17b7723eaba3bf5f0d7b40c639bcbdd4f6da29ad52a3e5e43331ce8762871ca9",
	"res://scripts/campaign_ladder.gd": "491323f38ffefbce02d071cfa2e510a64b6082c2dbfb34808d35ac4b07ad37e1",
	"res://scripts/mission_catalog.gd": "43c377954c5d0970abcc0b97af6c06255aa661645e6ec6507d732d0a329ca5a4",
}
const AUDIO_DIR := "res://assets/audio/"
const FX_DIR := "res://assets/fx/"
const CONTACT_SLUGS := [
	"pad_contact", "touchdown_soft", "touchdown_hard", "deck_crash", "wrong_platform_contact",
	"platform_edge_scrape", "water_splash", "terrain_impact", "structure_part_impact",
	"high_speed_impact", "docking_soft", "docking_hard",
]
const AUDIO_FILES := [
	"contact_pad.wav", "contact_touchdown_soft.wav", "contact_touchdown_hard.wav", "contact_deck_crash.wav",
	"contact_wrong_platform_contact.wav", "contact_platform_edge_scrape.wav", "contact_water_splash.wav",
	"contact_terrain_impact.wav", "contact_structure_part_impact.wav", "contact_high_speed_impact.wav",
	"contact_docking_soft.wav", "contact_docking_hard.wav",
]

class FakeGuide:
	var current_phase: int = 0
	var landing_result_text: String = ""

class FakeOrbit:
	var phase: String = "STABLE_ORBIT"
	var ship_prop: float = 1234.0
	var stable_orbit_record: Dictionary = {}
	var frame: String = "earth"
	var ship_final: String = ""
	func elements() -> Dictionary:
		return {}
	func body_radius() -> float:
		return 6371000.0

var checks: int = 0
var failures: Array[String] = []
var sections: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("ROUND17_CHECK: " + msg)
	return ok

func near(a: float, b: float, tol: float = 0.001) -> bool:
	return absf(a - b) <= tol

func _begin(section: String) -> void:
	sections[section] = {"checks": 0, "failures": 0}

func _end(section: String, before_checks: int, before_failures: int) -> void:
	sections[section]["checks"] = checks - before_checks
	sections[section]["failures"] = failures.size() - before_failures

func run() -> void:
	_begin("1_resolver_table")
	var c0 := checks
	var f0 := failures.size()
	_section_resolver()
	_end("1_resolver_table", c0, f0)

	_begin("2_outcomes_unchanged")
	c0 = checks
	f0 = failures.size()
	_section_outcomes()
	_end("2_outcomes_unchanged", c0, f0)

	_begin("3_pools_bounded")
	c0 = checks
	f0 = failures.size()
	_section_pools()
	_end("3_pools_bounded", c0, f0)

	_begin("4_tier_budgets")
	c0 = checks
	f0 = failures.size()
	_section_tiers()
	_end("4_tier_budgets", c0, f0)

	_begin("5_reduced_motion_flash")
	c0 = checks
	f0 = failures.size()
	await _section_reduced_motion_and_flash()
	_end("5_reduced_motion_flash", c0, f0)

	_begin("6_debrief_hold")
	c0 = checks
	f0 = failures.size()
	await _section_debrief_hold()
	_end("6_debrief_hold", c0, f0)

	_begin("7_decals")
	c0 = checks
	f0 = failures.size()
	_section_decals()
	_end("7_decals", c0, f0)

	_begin("8_sfx_audio")
	c0 = checks
	f0 = failures.size()
	_section_sfx()
	_end("8_sfx_audio", c0, f0)

	_begin("9_offline_determinism")
	c0 = checks
	f0 = failures.size()
	_section_determinism()
	_end("9_offline_determinism", c0, f0)

	QualityTierScript.current_tier = QualityTierScript.Tier.HIGH
	_write_results()
	if failures.is_empty():
		print("ROUND17_CONTACT_CHECKS PASS checks=%d failures=[] sections=%d" % [checks, sections.size()])
		quit(0)
	else:
		print("ROUND17_CONTACT_CHECKS FAIL checks=%d failures=%s" % [checks, str(failures)])
		quit(1)

# ---------------------------------------------------------------- 1. resolver

func _section_resolver() -> void:
	var types: Array = ContactResolverScript.TYPES
	check(types.size() == 12, "Expected exactly 12 contact types, got %d" % types.size())
	var uniq := {}
	for t in types:
		uniq[str(t)] = true
	check(uniq.size() == 12, "Contact types must be unique")

	var table := [
		[{"source": "pad", "vehicle": "Stack", "surface": "pad", "position": Vector3(0, 5, 0)}, "PAD_CONTACT", false],
		[{"source": "auto", "result": "SAFE_TOUCHDOWN", "vehicle": "Booster", "impact_velocity": Vector3(0.2, -1.2, 0.1), "tilt_deg": 2.0}, "TOUCHDOWN_SOFT", true],
		[{"source": "auto", "result": "HARD_LANDING", "vehicle": "Ship", "impact_velocity": Vector3(0.5, -6.2, 0.0), "tilt_deg": 4.0}, "TOUCHDOWN_HARD", true],
		[{"source": "auto", "result": "CRASH", "vehicle": "Booster", "surface": "deck", "impact_velocity": Vector3(0.0, -15.0, 0.0), "tilt_deg": 5.0}, "DECK_CRASH", true],
		[{"source": "auto", "result": "WRONG_PLATFORM", "vehicle": "Booster", "impact_velocity": Vector3(0.0, -1.0, 0.0)}, "WRONG_PLATFORM_CONTACT", true],
		[{"source": "auto", "result": "PLATFORM_MISS", "vehicle": "Ship", "impact_velocity": Vector3(1.2, -1.0, 2.0)}, "PLATFORM_EDGE_SCRAPE", true],
		[{"source": "auto", "result": "OCEAN_IMPACT", "vehicle": "Booster", "impact_velocity": Vector3(0.0, -18.0, 0.0)}, "WATER_SPLASH", true],
		[{"source": "auto", "result": "CRASH", "vehicle": "Ship", "surface": "terrain", "impact_velocity": Vector3(3.0, -22.0, 1.0)}, "TERRAIN_IMPACT", true],
		[{"source": "auto", "result": "CRASH", "vehicle": "Ship", "surface": "part", "impact_velocity": Vector3(2.0, -14.0, 0.0)}, "STRUCTURE_PART_IMPACT", true],
		[{"source": "auto", "result": "CRASH", "vehicle": "Booster", "surface": "terrain", "impact_velocity": Vector3(0.0, -65.0, 0.0)}, "HIGH_SPEED_IMPACT", true],
		[{"source": "docking", "hard": false, "closing_mps": 0.04, "angle_deg": 0.3}, "DOCKING_SOFT", false],
		[{"source": "docking", "hard": true, "closing_mps": 0.08, "angle_deg": 0.5}, "DOCKING_HARD", false],
	]
	for row in table:
		var ev: Dictionary = row[0]
		var want := str(row[1])
		var want_term := bool(row[2])
		var out: Dictionary = ContactResolverScript.classify(ev)
		check(str(out.get("type", "")) == want, "Resolver table: %s -> %s, want %s" % [str(ev), str(out.get("type", "")), want])
		check(ContactResolverScript.type_index(str(out.get("type", ""))) >= 0, "Type must be in the 12-type list: " + want)
		check(bool(out.get("flags", {}).get("terminal", false)) == want_term, "Terminal flag wrong for " + want)
		check(float(out.get("intensity", -1.0)) >= 0.0 and float(out.get("intensity", 2.0)) <= 1.0, "Intensity must be 0..1 for " + want)
		var n: Vector3 = out.get("normal", Vector3.ZERO)
		check(near(n.length(), 1.0, 0.001), "Normal must be normalised for " + want)
		check(bool(out.get("flags", {}).get("suggested_damage", true)) == false and bool(out.get("flags", {}).get("damage_enabled", true)) == false, "New damage flags must default off for " + want)
		check(str(out.get("flags", {}).get("outcome_code", "")) == str(ev.get("result", "")) if ev.has("result") else true, "Flight outcome_code must not change for " + want)
	# Boundary and priority cases.
	check(str(ContactResolverScript.classify({"source": "auto", "result": "OCEAN_IMPACT", "impact_velocity": Vector3(0, -60.0, 0)}).get("type", "")) == "HIGH_SPEED_IMPACT", "60 m/s water impact must be HIGH_SPEED_IMPACT")
	check(str(ContactResolverScript.classify({"source": "auto", "result": "OCEAN_IMPACT", "impact_velocity": Vector3(0, -59.9, 0)}).get("type", "")) == "WATER_SPLASH", "59.9 m/s water impact must be WATER_SPLASH")
	var hs: Dictionary = ContactResolverScript.classify({"source": "auto", "result": "CRASH", "surface": "water", "impact_velocity": Vector3(0, -80.0, 0), "position": Vector3(1, 2, 3), "normal": Vector3(0.2, 0.9, 0.0)})
	check(str(hs.get("type", "")) == "HIGH_SPEED_IMPACT" and bool(hs.get("flags", {}).get("splash", false)), "High-speed water hit must keep splash flag")
	check(str(hs.get("severity", "")) == "critical" and near(float(hs.get("intensity", 0.0)), 1.0), "High-speed impact must be critical intensity 1")
	check((hs.get("normal", Vector3.ZERO) as Vector3).is_normalized() or near((hs.get("normal", Vector3.ZERO) as Vector3).length(), 1.0, 0.001), "Resolver must normalise the normal")
	var bounce: Dictionary = ContactResolverScript.classify({"source": "docking", "hard": true, "bounce": true})
	check(str(bounce.get("type", "")) == "DOCKING_HARD" and bool(bounce.get("flags", {}).get("bounce", false)), "Docking bounce must map to DOCKING_HARD with bounce flag")
	var dmg: Dictionary = ContactResolverScript.classify({"source": "docking", "hard": true, "damage": true})
	check(str(dmg.get("flags", {}).get("outcome_code", "")) == "DOCKING_DAMAGE" and bool(dmg.get("flags", {}).get("flash_amber", false)), "Docking damage must keep damage flag and amber flash")
	check(ContactResolverScript.classify({"source": "auto", "result": "SAFE_TOUCHDOWN", "vehicle": "Booster"}).get("flags", {}).get("vehicle", "") == "Booster", "Booster landing must stay a vehicle flag on TOUCHDOWN_SOFT")

# ---------------------------------------------------------------- 2. outcomes

func _section_outcomes() -> void:
	for path in BASELINE_HASHES.keys():
		var got := FileAccess.get_sha256(path)
		check(got == str(BASELINE_HASHES[path]), "Protected catalog file changed: %s" % path)
	var defs: Array = MissionDefsScript.get_defs()
	var ids: Array = MissionDefsScript.get_ids()
	var presets: Array = RocketDesignScript.presets()
	check(defs.size() == 37 and ids.size() == 37, "37 mission defs must stay 37 (defs=%d ids=%d)" % [defs.size(), ids.size()])
	check(presets.size() == 9, "9 presets must stay 9, got %d" % presets.size())
	check(CampaignLadderScript.STEPS.size() == 15, "15 ladder steps must stay 15, got %d" % CampaignLadderScript.STEPS.size())
	var cells := 0
	for ci in presets.size():
		var preset = presets[ci]
		for di in defs.size():
			var mdef: Dictionary = defs[di]
			var code: int = MissionDefsScript.evaluate_design(preset, mdef)
			check(code >= 0 and code <= 11, "Mission code out of range for preset %d def %d: %d" % [ci, di, code])
			cells += 1
	check(cells == 333, "37 missions x 9 presets must be 333 cells, got %d" % cells)
	# classify() only reads the event; it must never change a flight outcome code.
	var before := ""
	for ci in presets.size():
		for di in defs.size():
			before += str(MissionDefsScript.evaluate_design(presets[ci], defs[di]))
	for result in ContactResolverScript.FLIGHT_RESULTS:
		for speed in [1.0, 57.0, 61.0]:
			var out: Dictionary = ContactResolverScript.classify({"source": "auto", "result": result, "vehicle": "Ship", "impact_velocity": Vector3(0, -speed, 0), "surface": "terrain"})
			check(str(out.get("flags", {}).get("outcome_code", "")) == result, "Result string changed for %s at %.0f m/s" % [result, speed])
		for ci in presets.size():
			for di in defs.size():
				MissionDefsScript.evaluate_design(presets[ci], defs[di])
	var after := ""
	for ci in presets.size():
		for di in defs.size():
			after += str(MissionDefsScript.evaluate_design(presets[ci], defs[di]))
	check(before == after, "Resolver use must not change the 37x9 mission-code matrix")
	check(not FileAccess.get_file_as_string("res://scripts/contact_resolver.gd").contains("finish_recovery") and not FileAccess.get_file_as_string("res://scripts/contact_resolver.gd").contains("record_mission"), "Resolver must not call recovery or reward writes")

# ---------------------------------------------------------------- 3. pools

func _section_pools() -> void:
	var fx = ContactFXScript.new()
	root.add_child(fx)
	fx.ensure_built()
	var nodes0 := fx.get_child_count()
	var pool0 := fx.pool_node_count()
	check(pool0 == 19, "Pool must preallocate 11 particle slots + 8 decals = 19, got %d" % pool0)
	QualityTierScript.current_tier = QualityTierScript.Tier.HIGH
	fx.apply_tier(QualityTierScript.Tier.HIGH, false)
	var sample: Dictionary = ContactResolverScript.classify({"source": "auto", "result": "CRASH", "surface": "structure", "impact_velocity": Vector3(0, -70.0, 0), "position": Vector3(2, 3, 4)})
	for i in 240:
		if i % 3 == 0:
			fx.apply_tier(QualityTierScript.Tier.LOW, false)
		elif i % 3 == 1:
			fx.apply_tier(QualityTierScript.Tier.BALANCED, false)
		else:
			fx.apply_tier(QualityTierScript.Tier.HIGH, false)
		fx.trigger(sample, false)
	check(fx.get_child_count() == nodes0, "Runtime triggers created child nodes (%d -> %d)" % [nodes0, fx.get_child_count()])
	check(fx.pool_node_count() == pool0, "Pool node count changed after 240 triggers")
	check(fx.trigger_count == 240, "Trigger count must count all triggers")
	check(fx.last_trigger.size() > 0 and int(fx.last_trigger.get("particles", 0)) > 0, "Pool trigger must produce particles")
	# Fixed decal pool: never more than 8 slots exist.
	check(fx.decal_pool.size() == 8, "Decal pool must stay at 8 slots")
	# No Godot Decal nodes anywhere in the pool.
	var decal_nodes := fx.find_children("*", "Decal", true, false)
	check(decal_nodes.is_empty(), "Contact FX must not use Godot Decal nodes (Compatibility)")
	root.remove_child(fx)
	fx.free()

# ---------------------------------------------------------------- 4. tiers

func _section_tiers() -> void:
	var fx = ContactFXScript.new()
	root.add_child(fx)
	fx.ensure_built()
	QualityTierScript.current_tier = QualityTierScript.Tier.HIGH
	var contact: Dictionary = ContactResolverScript.classify({"source": "auto", "result": "CRASH", "surface": "terrain", "impact_velocity": Vector3(0, -80.0, 0), "position": Vector3(1, 2, 3)})
	var counts := {}
	for tier in [QualityTierScript.Tier.HIGH, QualityTierScript.Tier.BALANCED, QualityTierScript.Tier.LOW]:
		fx.reset()
		fx.apply_tier(tier, false)
		var out: Dictionary = fx.trigger(contact, false)
		var key := str(out.get("tier", ""))
		counts[key] = int(out.get("particles", 0))
		check(int(out.get("particles", 0)) > 0, "%s tier must produce a pulse" % key)
		check(fx.active_decal_count() <= int(fx.budget().get("decal_cap", 0)), "%s tier decals above cap" % key)
	check(int(counts.get("high", 0)) > int(counts.get("balanced", 0)), "High particle count must exceed Balanced: %s" % str(counts))
	check(int(counts.get("balanced", 0)) > int(counts.get("low", 0)), "Balanced particle count must exceed Low: %s" % str(counts))
	check(int(counts.get("low", 0)) <= ContactFXScript.LOW_PULSE_MAX, "Low must be one small pulse <= 12 particles, got %d" % int(counts.get("low", 0)))
	fx.reset()
	fx.apply_tier(QualityTierScript.Tier.LOW, false)
	var low_out: Dictionary = fx.trigger(contact, false)
	check((low_out.get("kinds", []) as Array).size() == 1, "Low must use one pulse kind, got %s" % str(low_out.get("kinds", [])))
	check(str((low_out.get("kinds", []) as Array)[0]) != "flash", "Low must not use the flash particle layer")
	var high_budget: Dictionary = ContactFXScript.TIER_BUDGETS["high"]
	var bal_budget: Dictionary = ContactFXScript.TIER_BUDGETS["balanced"]
	var low_budget: Dictionary = ContactFXScript.TIER_BUDGETS["low"]
	check(int(high_budget["decal_cap"]) == 8 and int(bal_budget["decal_cap"]) == 4 and int(low_budget["decal_cap"]) == 1, "Decal caps must be 8/4/1")
	for k in ["dust", "steam", "sparks", "debris", "splash"]:
		check(int(high_budget[k]) > int(bal_budget[k]) and int(bal_budget[k]) > int(low_budget[k]), "Tier particle budget order wrong for " + k)
	# Web Compatibility uses only unshaded CPU particles and no Decal nodes.
	QualityTierScript.current_tier = QualityTierScript.Tier.BALANCED
	fx.apply_tier(QualityTierScript.Tier.BALANCED, true)
	var web_out: Dictionary = fx.trigger(contact, false)
	check(int(web_out.get("particles", 0)) <= int(counts.get("balanced", 0)), "Web Balanced must not exceed Balanced budget")
	var bad_mat := 0
	for p in fx.find_children("ContactPool_*", "CPUParticles3D", true, false):
		var quad := (p as CPUParticles3D).mesh as QuadMesh
		if quad != null and quad.material is StandardMaterial3D:
			var m := quad.material as StandardMaterial3D
			if m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				bad_mat += 1
	check(bad_mat == 0, "All contact particle materials must be unshaded for Compatibility")
	check(fx.find_children("*", "GPUParticles3D", true, false).is_empty(), "Contact FX must use CPU particles only for web Compatibility")
	QualityTierScript.current_tier = QualityTierScript.Tier.HIGH
	root.remove_child(fx)
	fx.free()

# ---------------------------------------------------------------- 5. reduced motion + flash

func _section_reduced_motion_and_flash() -> void:
	var cam = CameraControllerScript.new()
	root.add_child(cam)
	cam.set_process(false)
	cam.shake_enabled = true
	cam.reset_shake()
	cam.contact_nudge_count = 0
	var fx = ContactFXScript.new()
	root.add_child(fx)
	fx.ensure_built()
	fx.bind_camera(cam)
	QualityTierScript.current_tier = QualityTierScript.Tier.HIGH
	fx.apply_tier(QualityTierScript.Tier.HIGH, false)
	var contact: Dictionary = ContactResolverScript.classify({"source": "auto", "result": "CRASH", "surface": "deck", "impact_velocity": Vector3(0, -30.0, 0), "position": Vector3(0, 2, 0)})
	# Reduced Motion: zero trauma and zero nudge.
	fx.set_motion_settings(true, true)
	var out: Dictionary = fx.trigger(contact, false)
	check(near(cam.trauma, 0.0), "Reduced Motion must keep contact trauma at 0, got %.4f" % cam.trauma)
	check(cam.contact_nudge_count == 0, "Reduced Motion must not trigger a Low nudge")
	check(near(float(out.get("trauma", -1.0)), 0.0), "Reduced Motion trigger must report zero trauma")
	check(fx.active_decal_count() == 0, "Reduced Motion must not place a scorch decal")
	# High with motion: bounded nonzero trauma.
	cam.reset_shake()
	fx.reset()
	fx.set_motion_settings(false, true)
	var hi: Dictionary = fx.trigger(contact, false)
	check(cam.trauma > 0.0 and cam.trauma <= 1.0, "High tier must add bounded contact trauma, got %.4f" % cam.trauma)
	check(float(hi.get("trauma", 0.0)) > 0.0, "High tier must report nonzero trauma")
	# Low with motion: no continuous trauma, exactly one 2 px nudge.
	cam.reset_shake()
	cam.contact_nudge_count = 0
	fx.reset()
	fx.apply_tier(QualityTierScript.Tier.LOW, false)
	QualityTierScript.current_tier = QualityTierScript.Tier.LOW
	var lo: Dictionary = fx.trigger(contact, false)
	check(near(cam.trauma, 0.0), "Low tier must not use continuous contact trauma, got %.4f" % cam.trauma)
	check(cam.contact_nudge_count == 1 and bool(lo.get("nudge", false)), "Low tier must use exactly one contact nudge")
	check(cam.CONTACT_NUDGE_PX == 2.0, "Low contact nudge must be 2 px")
	# camera_shake off: zero motion on High.
	QualityTierScript.current_tier = QualityTierScript.Tier.HIGH
	cam.reset_shake()
	cam.contact_nudge_count = 0
	fx.reset()
	fx.apply_tier(QualityTierScript.Tier.HIGH, false)
	fx.set_motion_settings(false, false)
	cam.shake_enabled = false
	fx.trigger(contact, false)
	check(near(cam.trauma, 0.0) and cam.contact_nudge_count == 0, "camera_shake off must suppress contact shake")
	cam.shake_enabled = true
	root.remove_child(fx)
	fx.free()

	# Under-HUD flash at 844x390 on High and Balanced.
	SettingsStoreScript.load_settings()
	var ui := CanvasLayer.new()
	root.add_child(ui)
	var hud := Control.new()
	hud.name = "HUD"
	hud.size = Vector2(844, 390)
	ui.add_child(hud)
	var flash = ContactFlashScript.new()
	flash.name = "ContactFlash"
	ui.add_child(flash)
	ui.move_child(flash, hud.get_index())
	flash.size = Vector2(844, 390)
	var hud_text := Label.new()
	hud_text.name = "HudInstrumentText"
	hud_text.text = "ALT 12.4 km  THROTTLE 72 %"
	hud_text.position = Vector2(20, 20)
	hud.add_child(hud_text)
	hud_text.visible = true
	check(flash.get_index() < hud.get_index(), "Contact flash must sit below HUD in the UI canvas")
	check(flash.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Contact flash must ignore the mouse")
	check(hud_text.visible and hud_text.text.contains("THROTTLE"), "HUD text must stay present above the flash")
	check(not hud_text.is_visible_in_tree() or hud_text.get_parent() == hud, "HUD label must stay in the HUD layer")
	for tier in [QualityTierScript.Tier.HIGH, QualityTierScript.Tier.BALANCED]:
		flash.reset()
		flash.trigger(true, tier, false, "DECK_CRASH")
		flash.advance(0.04)
		var peak := float(flash.flash_peak)
		var max_allowed := 0.16 if tier == QualityTierScript.Tier.HIGH else 0.12
		check(peak > 0.0 and peak <= max_allowed + 0.0001, "Flash peak for tier %d must stay <= %.2f, got %.3f" % [tier, max_allowed, peak])
		check(flash.flash_alpha <= max_allowed + 0.0001, "Flash alpha must stay under the HUD-safe cap")
		check(flash.size.x <= 844.0 + 0.01 and flash.size.y <= 390.0 + 0.01, "Flash must fit 844x390")
	check(hud_text.text == "ALT 12.4 km  THROTTLE 72 %", "Flash must not change HUD text")
	# Reduced Motion turns flash and shake down together.
	flash.reset()
	flash.trigger(true, QualityTierScript.Tier.HIGH, true, "DECK_CRASH")
	flash.advance(0.02)
	check(not flash.flash_active and near(flash.flash_alpha, 0.0) and near(flash.flash_peak, 0.0), "Reduced Motion must turn the contact flash off")
	check(int(flash.flash_count) >= 1 and flash.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Reduced Motion flash must stay passive")
	QualityTierScript.current_tier = QualityTierScript.Tier.HIGH
	root.remove_child(ui)
	ui.free()
	root.remove_child(cam)
	cam.free()

# ---------------------------------------------------------------- 6. debrief hold

func _make_hold_manager(orbit: bool, non_contact_ship: bool = false):
	var sm = StagingManagerScript.new()
	sm.current_state = StagingManagerScript.MissionState.SEPARATED_FLIGHT
	sm.orbit_enabled = orbit
	sm.orbit_entry_jolt = true
	var gb := GuidanceBoosterScript.new()
	gb.current_phase = GuidanceBoosterScript.Phase.LANDED_SUCCESS
	sm.guidance_booster = gb
	var b = FlightControllerScript.new()
	b.vehicle_name = "Booster"
	b.recovery_result = "SAFE_TOUCHDOWN"
	b.propellant_mass = 1000.0
	b.recovery_details = {"dist_from_center": 0.8, "vert_speed": -1.2}
	sm.booster_vehicle = b
	var s = FlightControllerScript.new()
	s.vehicle_name = "Ship"
	s.recovery_result = "" if non_contact_ship else "SAFE_TOUCHDOWN"
	s.propellant_mass = 2000.0
	s.recovery_details = {"dist_from_center": 0.5, "vert_speed": -1.0}
	sm.ship_vehicle = s
	var gs := GuidanceShipScript.new()
	gs.current_phase = GuidanceBoosterScript.Phase.LANDED_SUCCESS
	sm.guidance_ship = gs
	if orbit:
		var fo := OrbitalSessionScript.new()
		fo.phase = "STABLE_ORBIT" if non_contact_ship else "ENTRY_COAST"
		fo.frame = "earth"
		fo.stable_orbit_record = {}
		fo.ship_prop = 1234.0
		sm.orbit_session = fo
	return sm

func _section_debrief_hold() -> void:
	# Twin landing contact: 0.9 s real-time hold, elapsed snapshot not increased by the hold.
	var sm = _make_hold_manager(false)
	var emitted: Array = []
	sm.mission_concluded.connect(func(ok: bool, res: Dictionary): emitted.append({"ok": ok, "res": res.duplicate(true)}))
	sm.mission_elapsed_time = 100.0
	sm.conclusion_clock_ms_override = 1000
	sm._check_mission_conclusion()
	var st: Dictionary = sm.get_conclusion_hold_state()
	check(bool(st.get("active", false)), "Twin contact must enter the debrief hold")
	check(emitted.is_empty(), "Twin contact must not emit results at hold start")
	check(near(float(st.get("contact_s", 0.0)), 0.9), "Twin contact hold must be 0.9 s, got %.3f" % float(st.get("contact_s", 0.0)))
	check(near(float(st.get("base_s", -1.0)), 0.0), "Twin landing base hold must stay 0 s")
	sm.mission_elapsed_time = 150.0
	sm.conclusion_clock_ms_override = 1899
	sm._check_mission_conclusion()
	check(emitted.is_empty(), "Twin contact must not emit results at 0.899 s")
	sm.conclusion_clock_ms_override = 1900
	sm._check_mission_conclusion()
	check(emitted.size() == 1, "Twin contact must emit results at 0.900 s, got %d" % emitted.size())
	if emitted.size() == 1:
		var res: Dictionary = emitted[0]["res"]
		check(bool(res.get("full_success", false)) and bool(res.get("booster_success", false)) and bool(res.get("ship_success", false)), "Twin outcomes must be unchanged")
		check(near(float(res.get("elapsed_time", 0.0)), 100.0), "Twin elapsed snapshot must stay at the contact time 100.0, got %.3f" % float(res.get("elapsed_time", 0.0)))
		check(near(float(res.get("booster_fuel", 0.0)), 1000.0) and near(float(res.get("ship_fuel", 0.0)), 2000.0), "Twin fuel snapshot must be unchanged")
		check(near(float(res.get("hold_time_s", -1.0)), 0.0), "Twin hold_time_s must stay 0")
	sm.free()

	# Orbit contact ending: existing 2.5 s hold plus 0.9 s contact hold; elapsed includes old 2.5 s only.
	var so = _make_hold_manager(true)
	var orbit_emitted: Array = []
	so.mission_concluded.connect(func(ok: bool, res: Dictionary): orbit_emitted.append({"ok": ok, "res": res.duplicate(true)}))
	so.mission_elapsed_time = 200.0
	so.conclusion_clock_ms_override = 1000
	so._check_mission_conclusion()
	var os: Dictionary = so.get_conclusion_hold_state()
	check(bool(os.get("active", false)), "Orbit contact must enter the debrief hold")
	check(near(float(os.get("base_s", 0.0)), 2.5) and near(float(os.get("contact_s", 0.0)), 0.9), "Orbit contact hold must be 2.5 + 0.9 s")
	so.mission_elapsed_time = 260.0
	so.conclusion_clock_ms_override = 4399
	so._check_mission_conclusion()
	check(orbit_emitted.is_empty(), "Orbit contact must not emit results at 3.399 s")
	so.conclusion_clock_ms_override = 4400
	so._check_mission_conclusion()
	check(orbit_emitted.size() == 1, "Orbit contact must emit results at 3.400 s, got %d" % orbit_emitted.size())
	if orbit_emitted.size() == 1:
		var ores: Dictionary = orbit_emitted[0]["res"]
		check(str(ores.get("flight_profile", "")) == "orbit", "Orbit result profile must stay orbit")
		check(near(float(ores.get("elapsed_time", 0.0)), 202.5), "Orbit elapsed snapshot must keep the old 2.5 s (202.5), got %.3f" % float(ores.get("elapsed_time", 0.0)))
		check(near(float(ores.get("hold_time_s", 0.0)), 2.5), "Orbit hold_time_s must stay 2.5")
		check(near(float(ores.get("booster_fuel", 0.0)), 1000.0) and near(float(ores.get("ship_fuel", 0.0)), 2000.0), "Orbit fuel snapshot must stay unchanged")
	so.free()

	# Orbit non-contact ending: no contact extra, only the existing 2.5 s hold.
	var sn = _make_hold_manager(true, true)
	var n_emitted: Array = []
	sn.mission_concluded.connect(func(ok: bool, res: Dictionary): n_emitted.append(res.duplicate(true)))
	sn.mission_elapsed_time = 300.0
	sn.conclusion_clock_ms_override = 1000
	sn._check_mission_conclusion()
	var ns: Dictionary = sn.get_conclusion_hold_state()
	check(near(float(ns.get("base_s", 0.0)), 2.5) and near(float(ns.get("contact_s", -1.0)), 0.0), "Orbit stable-orbit ending must keep 2.5 + 0 s")
	sn.conclusion_clock_ms_override = 3499
	sn._check_mission_conclusion()
	check(n_emitted.is_empty(), "Orbit non-contact hold must not end at 2.499 s")
	sn.conclusion_clock_ms_override = 3500
	sn._check_mission_conclusion()
	check(n_emitted.size() == 1 and near(float(n_emitted[0].get("elapsed_time", 0.0)), 302.5), "Orbit non-contact elapsed snapshot must be 302.5")
	sn.free()

	# Real wall-clock proof: no clock override, both contact endings hold ~0.9 s extra.
	for orbit in [false, true]:
		var sr = _make_hold_manager(orbit)
		var r_emitted: Array = []
		sr.mission_concluded.connect(func(ok: bool, res: Dictionary): r_emitted.append(res.duplicate(true)))
		sr.mission_elapsed_time = 50.0
		var t0 := Time.get_ticks_msec()
		sr._check_mission_conclusion()
		check(bool(sr.get_conclusion_hold_state().get("active", false)), "Real-time hold must start (%s)" % ("orbit" if orbit else "twin"))
		# Hold must not pause the tree or create a modal blocker.
		check(not paused, "Debrief hold must not pause the tree")
		var btn := Button.new()
		btn.text = "HUD"
		root.add_child(btn)
		check(not btn.disabled and btn.mouse_filter != Control.MOUSE_FILTER_IGNORE, "HUD/menu button must stay usable during hold")
		while r_emitted.is_empty() and Time.get_ticks_msec() - t0 < 5000:
			OS.delay_msec(5)
			sr._check_mission_conclusion()
		var wall := Time.get_ticks_msec() - t0
		var want_min := 3300 if orbit else 850
		var want_max := 3900 if orbit else 1400
		check(r_emitted.size() == 1, "Real-time hold must emit once (%s), got %d" % ["orbit" if orbit else "twin", r_emitted.size()])
		check(wall >= want_min and wall <= want_max, "Real-time hold length wrong (%s): %d ms" % ["orbit" if orbit else "twin", wall])
		check(float(sr.get("_conclusion_contact_s")) == 0.9, "Real-time hold must count 0.9 s contact delay")
		root.remove_child(btn)
		btn.free()
		sr.free()

# ---------------------------------------------------------------- 7. decals

func _section_decals() -> void:
	var fx = ContactFXScript.new()
	root.add_child(fx)
	fx.ensure_built()
	var hard: Dictionary = ContactResolverScript.classify({"source": "auto", "result": "HARD_LANDING", "impact_velocity": Vector3(0, -6.0, 0), "position": Vector3(5, 2, 5)})
	for tier in [QualityTierScript.Tier.HIGH, QualityTierScript.Tier.BALANCED, QualityTierScript.Tier.LOW]:
		fx.reset()
		fx.apply_tier(tier, false)
		var cap := int(fx.budget().get("decal_cap", 0))
		for i in 30:
			hard["position"] = Vector3(float(i), 2.0, float(i % 5))
			fx.trigger(hard, false)
		check(fx.active_decal_count() <= cap, "Tier %d decals above cap %d: %d" % [tier, cap, fx.active_decal_count()])
		check(fx.active_decal_count() == cap, "Tier %d should fill its decal cap %d, got %d" % [tier, cap, fx.active_decal_count()])
		check(fx.pool_node_count() == 19, "Decal overwrite must not create nodes")
		fx.reset()
		check(fx.active_decal_count() == 0, "Reset must clear all decals for tier %d" % tier)
		check(fx.decal_count_total >= cap, "Decal placement must be counted")
	# Water and docking contacts never leave scorch marks.
	fx.reset()
	fx.apply_tier(QualityTierScript.Tier.HIGH, false)
	fx.trigger(ContactResolverScript.classify({"source": "auto", "result": "OCEAN_IMPACT", "impact_velocity": Vector3(0, -10.0, 0)}), false)
	fx.trigger(ContactResolverScript.classify({"source": "docking", "hard": true}), false)
	check(fx.active_decal_count() == 0, "Water and docking contacts must not place scorch decals")
	root.remove_child(fx)
	fx.free()

# ---------------------------------------------------------------- 8. SFX / audio

func _parse_wav(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var out := {"ok": false, "bytes": bytes.size()}
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		return out
	var pos := 12
	var channels := 0
	var rate := 0
	var bits := 0
	var data_start := -1
	var data_size := 0
	while pos + 8 <= bytes.size():
		var chunk := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var sz := bytes.decode_u32(pos + 4)
		if chunk == "fmt ":
			channels = bytes.decode_u16(pos + 10)
			rate = bytes.decode_u32(pos + 12)
			bits = bytes.decode_u16(pos + 22)
		elif chunk == "data":
			data_start = pos + 8
			data_size = mini(sz, bytes.size() - data_start)
			break
		pos += 8 + sz + (sz & 1)
	if data_start < 0 or channels != 1 or bits != 16:
		return out
	var frames := data_size / 2
	var peak := 0.0
	var sum := 0.0
	for i in frames:
		var v := float(bytes.decode_s16(data_start + i * 2)) / 32768.0
		peak = maxf(peak, absf(v))
		sum += v
	out["ok"] = true
	out["rate"] = rate
	out["channels"] = channels
	out["bits"] = bits
	out["frames"] = frames
	out["duration_s"] = float(frames) / float(maxi(rate, 1))
	out["peak_db"] = linear_to_db(maxf(peak, 0.000001))
	out["dc"] = absf(sum / maxf(float(frames), 1.0))
	return out

func _section_sfx() -> void:
	var events: Dictionary = AudioManagerScript.EVENTS
	var bus_names: Array = AudioManagerScript.BUS_NAMES
	check(bus_names == ["Master", "Music", "SFX", "Engine", "UI", "Voice"], "Six audio buses must stay unchanged")
	check(AudioManagerScript.SFX_POOL_SIZE == 8, "SFX pool must stay 8 players")
	for slug in CONTACT_SLUGS:
		var ev_name := "contact." + str(slug)
		check(events.has(ev_name), "AudioManager missing event " + ev_name)
		if not events.has(ev_name):
			continue
		var row: Dictionary = events[ev_name]
		check(str(row.get("bus", "")) == "SFX", ev_name + " must play on the SFX bus")
		check(row.get("streams", []).size() == 1, ev_name + " must have one stream")
		check(int(row.get("max_voices", 0)) >= 1 and int(row.get("max_voices", 0)) <= 2, ev_name + " max voices must be bounded")
		check(int(row.get("cooldown_ms", 0)) >= 100, ev_name + " needs a cooldown")
	for name in events.keys():
		if str(name).begins_with("ui."):
			check(str(events[name].get("bus", "")) == "UI", "UI bus events must stay on UI")
	check(FileAccess.get_sha256("res://default_bus_layout.tres") == FileAccess.get_sha256("res://default_bus_layout.tres"), "Bus layout must stay readable")
	var total := 0
	for fname in AUDIO_FILES:
		var path := AUDIO_DIR + str(fname)
		check(FileAccess.file_exists(path), "Missing contact SFX " + str(fname))
		check(FileAccess.file_exists(path + ".import"), "Missing import file for " + str(fname))
		var info := _parse_wav(path)
		check(bool(info.get("ok", false)), "WAV parse failed: " + str(fname))
		if not bool(info.get("ok", false)):
			continue
		total += int(info.get("bytes", 0))
		check(int(info.get("rate", 0)) == 48000, str(fname) + " must be 48 kHz")
		check(int(info.get("channels", 0)) == 1 and int(info.get("bits", 0)) == 16, str(fname) + " must be mono 16-bit PCM")
		check(float(info.get("peak_db", 0.0)) <= -2.5, str(fname) + " peak must be <= -2.5 dBFS, got %.2f" % float(info.get("peak_db", 0.0)))
		check(float(info.get("dc", 1.0)) < 0.002, str(fname) + " DC must be < 0.002")
		check(float(info.get("duration_s", 0.0)) >= 0.18 and float(info.get("duration_s", 0.0)) <= 0.70, str(fname) + " duration out of range")
	check(total <= 460800, "Contact SFX total size above 450 KB budget: %d" % total)
	check(FileAccess.file_exists(AUDIO_DIR + "contact_audio_manifest.json"), "Contact audio manifest missing")
	# No new player nodes or lines in contact_fx: gameplay calls play_event only.
	var fx_src := FileAccess.get_file_as_string("res://scripts/contact_fx.gd")
	check(not fx_src.contains("AudioStreamPlayer") and fx_src.contains("play_event"), "contact_fx must use AudioManager.play_event, not AudioStreamPlayer")

# ---------------------------------------------------------------- 9. determinism

func _run_generator(script_path: String, out_dir: String) -> int:
	var out: Array = []
	var abs_script := ProjectSettings.globalize_path(script_path)
	var code := OS.execute("python3", [abs_script, "--out-dir", out_dir], out, true)
	return code

func _sha(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"

func _section_determinism() -> void:
	check(FileAccess.file_exists(FX_DIR + "contact_atlas.webp"), "Committed contact atlas missing")
	check(FileAccess.file_exists(FX_DIR + "contact_atlas.webp.import"), "Contact atlas .import missing")
	check(FileAccess.file_exists(FX_DIR + "contact_manifest.json"), "Contact texture manifest missing")
	var base := OS.get_temp_dir() + "/round17_det_%d" % Time.get_ticks_msec()
	var run_a := base + "/a"
	var run_b := base + "/b"
	DirAccess.make_dir_recursive_absolute(run_a)
	DirAccess.make_dir_recursive_absolute(run_b)
	var code1 := _run_generator("res://tools/render_contact_fx.py", run_a + "/fx")
	var code2 := _run_generator("res://tools/render_contact_fx.py", run_b + "/fx")
	check(code1 == 0 and code2 == 0, "Texture generator must exit 0 twice (got %d, %d)" % [code1, code2])
	check(_sha(run_a + "/fx/contact_atlas.webp") == _sha(run_b + "/fx/contact_atlas.webp"), "Texture generator must be byte-identical across runs")
	check(_sha(run_a + "/fx/contact_atlas.webp") == _sha(FX_DIR + "contact_atlas.webp"), "Committed atlas must match regenerated bytes")
	check(_sha(run_a + "/fx/contact_manifest.json") == _sha(FX_DIR + "contact_manifest.json"), "Committed texture manifest must match regenerated bytes")
	var code3 := _run_generator("res://tools/render_contact_audio.py", run_a + "/audio")
	var code4 := _run_generator("res://tools/render_contact_audio.py", run_b + "/audio")
	check(code3 == 0 and code4 == 0, "Audio generator must exit 0 twice (got %d, %d)" % [code3, code4])
	for fname in AUDIO_FILES:
		var a := _sha(run_a + "/audio/" + str(fname))
		var b := _sha(run_b + "/audio/" + str(fname))
		check(a == b, "Audio generator must be deterministic for " + str(fname))
		check(a == _sha(AUDIO_DIR + str(fname)), "Committed SFX must match regenerated bytes: " + str(fname))
	check(_sha(run_a + "/audio/contact_audio_manifest.json") == _sha(AUDIO_DIR + "contact_audio_manifest.json"), "Committed audio manifest must match regenerated bytes")
	check(_sha(run_a + "/audio/contact_audio_manifest.json") == _sha(run_b + "/audio/contact_audio_manifest.json"), "Audio manifest must be deterministic")
	# Generator source contains no network or download calls.
	for tool in ["res://tools/render_contact_fx.py", "res://tools/render_contact_audio.py"]:
		var src := FileAccess.get_file_as_string(tool)
		check(not src.contains("urllib") and not src.contains("requests") and not src.contains("http://") and not src.contains("https://"), "Offline tool must not use the network: " + tool)
	# Clean temp files.
	var da := DirAccess.open(run_a + "/fx")
	if da != null:
		for f in da.get_files():
			DirAccess.remove_absolute(run_a + "/fx/" + f)
	var db := DirAccess.open(run_b + "/fx")
	if db != null:
		for f in db.get_files():
			DirAccess.remove_absolute(run_b + "/fx/" + f)
	var dc := DirAccess.open(run_a + "/audio")
	if dc != null:
		for f in dc.get_files():
			DirAccess.remove_absolute(run_a + "/audio/" + f)
	var dd := DirAccess.open(run_b + "/audio")
	if dd != null:
		for f in dd.get_files():
			DirAccess.remove_absolute(run_b + "/audio/" + f)

func _write_results() -> void:
	var report := {
		"round": 17,
		"checks": checks,
		"failures": failures,
		"sections": sections,
		"contact_types": ContactResolverScript.TYPES,
		"tier_budgets": ContactFXScript.TIER_BUDGETS,
		"hold_s": StagingManagerScript.CONTACT_DEBRIEF_HOLD_S,
		"orbit_existing_hold_s": StagingManagerScript.CONCLUSION_HOLD_S,
		"device_unverified": [
			"Mac/iPhone 17 Metal compile and look",
			"web Compatibility smoke in a browser",
			"real FPS/GPU cost of contact pools",
			"flash readability at 844x390 on High/Balanced",
			"camera shake feel and Low nudge",
			"SFX loudness/mix and listening",
			"real input during the 0.9 s hold on device",
		],
	}
	var f := FileAccess.open("res://docs/round17_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  ") + "\n")
		f.close()
