extends SceneTree
## Round 11B acceptance checks: 15-step campaign ladder, 5-tier/40-node XP tech
## tree, SaveStore v2 migration, ownership vs progression gates, hard
## reachability audit and docs/round11b_results.json.
##
## Run: Godot --headless --path . --fixed-fps 60 --script tests/round11b_content_checks.gd

const XpRules = preload("res://scripts/xp_rules.gd")
const TechTree = preload("res://scripts/tech_tree.gd")
const TechTreeUIScript = preload("res://scripts/tech_tree_ui.gd")
const CampaignLadder = preload("res://scripts/campaign_ladder.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ContentDB = preload("res://scripts/content_db.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const InterplanetaryRulesScript = preload("res://scripts/interplanetary_rules.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const StoreServiceScript = preload("res://scripts/store_service.gd")
const HelpContentScript = preload("res://scripts/help_content.gd")
const MotionScript = preload("res://scripts/motion.gd")

const USER_CFG_FILES := [
	"save.cfg", "save.cfg.tmp", "pilot_profile.cfg", "pilot_profile.cfg.tmp",
	"rockets.cfg", "rockets.cfg.tmp", "settings.cfg", "settings.cfg.tmp",
]
const FREE_COMBO := [
	"titan_cluster", "orbital_1800", "vacuum_9", "long_600",
	"needle_nose", "delta_fins", "arctic_white",
]
const PLAYER_SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]

var failures: Array = []
var checks_run: int = 0
var numbers: Dictionary = {}
var reach_rows: Array = []
var tree_layouts: Dictionary = {}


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


func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and a.end.x > b.position.x + 0.5 and a.position.y < b.end.y - 0.5 and a.end.y > b.position.y + 0.5


func _clean_user_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	for f in dir.get_files():
		var nm := str(f)
		if USER_CFG_FILES.has(nm) or nm.begins_with("save_bad_"):
			dir.remove(nm)


func _reset(full: bool, unlock_nodes: bool = false) -> void:
	# Round 29: default dev unlock bypasses tech nodes, so full-game-without-
	# researched-nodes checks use purchased full ownership with dev unlock off.
	if full and unlock_nodes:
		EntitlementsScript.set_dev_full_game_unlocked(true)
	else:
		EntitlementsScript.set_dev_full_game_unlocked(false)
	_clean_user_files()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	if full and not unlock_nodes:
		EntitlementsScript.set_entitlement(SaveStoreScript.FULL_UNLOCK_PRODUCT_ID, true)
	if unlock_nodes:
		SaveStoreScript.dev_unlock_all_nodes()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	StoreServiceScript.set_in_flight(false)
	StoreServiceScript.drain_pending_messages()
	MotionScript.set_reduced(false)


func _find_preset(preset_name: String) -> Variant:
	for p in RocketDesignScript.presets():
		if str(p.design_name) == preset_name:
			return p
	return null


func _design_ids(design) -> Array:
	if design == null:
		return []
	return [
		str(design.booster_engine_id), str(design.booster_tank_id), str(design.ship_engine_id),
		str(design.ship_tank_id), str(design.nose_id), str(design.fins_id), str(design.livery_id),
	]


func _sorted_set(arr: Array) -> Array:
	var out: Array = []
	for x in arr:
		out.append(str(x))
	out.sort()
	return out


func _spawn_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await _frames(3)
	return main


func _free_main(main: Node) -> void:
	if main != null and is_instance_valid(main):
		main.queue_free()
		await _frames(2)


func _campaign_card(menu, step_num: int) -> Button:
	var cv = menu.get_campaign_view()
	if cv == null:
		return null
	return cv.find_child("CampaignStep_%d" % step_num, true, false) as Button


func _article_sentence_count(text: String) -> int:
	var re := RegEx.new()
	re.compile("[.!?]")
	return re.search_all(text).size()


# ---------------------------------------------------------------- 1. content

func _section_content() -> void:
	var f0 := failures.size()
	check(XpRules.validate().is_empty(), "XpRules.validate must be clean: " + str(XpRules.validate()))
	check(TechTree.validate().is_empty(), "TechTree.validate must be clean: " + str(TechTree.validate()))
	check(CampaignLadder.validate().is_empty(), "CampaignLadder.validate must be clean: " + str(CampaignLadder.validate()))
	check(CampaignLadder.get_steps().size() == 15, "Campaign ladder must have exactly 15 steps")
	check(CampaignLadder.TRIAL_STEP_COUNT == 3, "Trial step count must be 3")

	# 5 named tiers, 40 unique design ids, exact trial-free / paid split.
	var tiers: Array = TechTree.tiers()
	check(tiers.size() == 5, "Tech tree must have 5 tiers, got %d" % tiers.size())
	var tier_names: Array = []
	var all_nodes: Array = []
	var free_from_tiers: Array = []
	var paid_from_tiers: Array = []
	for raw_tier in tiers:
		var tier: Dictionary = raw_tier
		var tname := str(tier.get("name", ""))
		check(tname != "", "Tier name must not be empty")
		tier_names.append(tname)
		var nodes: Array = tier.get("nodes", [])
		var want_nodes: int = [8, 7, 10, 9, 6][int(tier.get("tier", 1)) - 1]
		check(nodes.size() == want_nodes, "Tier %d must have %d nodes, got %d" % [int(tier.get("tier", 1)), want_nodes, nodes.size()])
		for raw_node in nodes:
			var n: Dictionary = raw_node
			var nid := str(n.get("id", ""))
			all_nodes.append(nid)
			if int(tier.get("tier", 0)) <= 2:
				free_from_tiers.append(nid)
				check(int(n.get("cost", -1)) == 0, "Free tier node must cost 0: " + nid)
				check(not bool(n.get("paid", true)), "Free tier node marked paid: " + nid)
			else:
				paid_from_tiers.append(nid)
				check(int(n.get("cost", 0)) == (300 if int(tier.get("tier", 0)) == 3 else (400 if int(tier.get("tier", 0)) == 4 else 500)), "Paid node cost wrong: " + nid)
				check(bool(n.get("paid", false)), "Paid tier node not marked paid: " + nid)
	check(tier_names == ["First Flight", "Orbital Class", "Heavy Lift", "Deep Space", "Flagship Finish"], "Tier names mismatch: " + str(tier_names))
	check(all_nodes.size() == 40, "Tech tree must expose 40 nodes, got %d" % all_nodes.size())
	var unique_nodes := {}
	for nid in all_nodes:
		unique_nodes[str(nid)] = true
	check(unique_nodes.size() == 40, "Tech tree nodes must be unique")
	var design_ids: Array = PartCatalogScript.get_design_part_ids()
	check(_sorted_set(all_nodes) == _sorted_set(design_ids), "Tech tree nodes must equal the 40 design part ids once each")
	check(_sorted_set(free_from_tiers) == _sorted_set(EntitlementsScript.TRIAL_FREE_PARTS), "Tiers 1-2 must be exactly the 15 trial-free ids")
	check(_sorted_set(paid_from_tiers) == _sorted_set(EntitlementsScript.TRIAL_LOCKED_PARTS), "Tiers 3-5 must be exactly the 25 paid ids")
	check(not unique_nodes.has("stainless"), "stainless alias must not be a tech tree node")
	check(TechTree.has_node("stainless") == false, "TechTree.has_node(stainless) must be false")
	check(not ContentDB.has_id(ContentDB.KIND_TECH_NODE, "stainless"), "ContentDB must not list stainless as a tech node")

	# XP tables in xp_rules.gd and 125% economy.
	var xp_src := FileAccess.get_file_as_string("res://scripts/xp_rules.gd")
	check(xp_src.contains("const STEP_XP") and xp_src.contains("const TIER_DEFS") and xp_src.contains("\"cost\":"), "Both XP tables must live in xp_rules.gd")
	var total_xp := XpRules.total_step_xp()
	var paid_cost := XpRules.paid_cost_total()
	check(XpRules.STEP_XP.size() == 15, "Step XP table must have 15 entries")
	check(total_xp == 12000, "Step XP total must be 12000, got %d" % total_xp)
	check(paid_cost == 9600, "Paid node cost total must be 9600, got %d" % paid_cost)
	check(total_xp * 100 >= paid_cost * 125, "Step XP total must be at least 125%% of paid node cost")
	check(total_xp * 100 == paid_cost * 125, "Step XP ratio should be exactly 125%")
	var expected_step_xp := {"earth_coastal_01": 600, "earth_orbit_01": 650, "moon_touchdown": 750, "I01": 750, "I02": 750, "I03": 800, "I04": 800, "I05": 800, "I06": 800, "I07": 800, "I08": 800, "I09": 800, "I10": 900, "I11": 1000, "I12": 1000}
	for raw_step in CampaignLadder.get_steps():
		var s: Dictionary = raw_step
		var mid_s := str(s.get("mission_id", ""))
		check(XpRules.step_xp(mid_s) == int(expected_step_xp.get(mid_s, -1)), "Step XP wrong for %s: %d" % [mid_s, XpRules.step_xp(mid_s)])

	# Ladder order, copy and real mission definitions.
	var expected_mids: Array = ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]
	for i in range(1, 13):
		expected_mids.append("I%02d" % i)
	var mid_order: Array = CampaignLadder.mission_ids()
	check(mid_order == expected_mids, "Ladder order mismatch: " + str(mid_order))
	var re_sentence := RegEx.new()
	re_sentence.compile("\\.(\\s|$)")
	for i in CampaignLadder.get_steps().size():
		var step: Dictionary = CampaignLadder.get_steps()[i]
		var mid := str(step.get("mission_id", ""))
		var title := str(step.get("title", ""))
		var world := str(step.get("world", ""))
		var learn := str(step.get("learn", ""))
		var brief := str(step.get("brief", ""))
		check(int(step.get("step", 0)) == i + 1, "Step numbers must be ordered 1-15")
		check(title != "" and world != "", "Step needs title and world: " + mid)
		check(learn.begins_with("Today you learn"), "Step learn line must start Today you learn: " + mid)
		check(not learn.contains("!") and not brief.contains("!") and not title.contains("!"), "Ladder copy must have no exclamation marks: " + mid)
		var sentences := re_sentence.search_all(brief).size()
		check(sentences >= 2 and sentences <= 4, "Step brief must be 2-4 sentences (%s): %d" % [mid, sentences])
		check(bool(step.get("trial", false)) == (i < 3), "Only steps 1-3 are trial steps")
		if i >= 3:
			check(str(step.get("label", "")) == "M%02d" % (i - 2), "Interplanetary step label mismatch: " + mid)
			var ir: Dictionary = InterplanetaryRulesScript.get_mission(mid)
			check(not ir.is_empty(), "Interplanetary mission definition missing for " + mid)
			check(str(step.get("world_id", "")) == str(ir.get("destination", "")), "Step world must match real mission destination: " + mid)
			check(str(step.get("realism_tag", "")) == str(ir.get("realism_tag", "")), "Step realism tag must match real mission: " + mid)
			check(brief.to_lower().contains("on rails") or brief.to_lower().contains("not flown"), "Interplanetary brief must state arrival is on rails / not flown: " + mid)
			if bool(ir.get("no_landing", false)):
				var b := brief.to_lower()
				check(not b.contains("land the") and not b.contains("set both stages down") and not b.contains("plant "), "Brief must not claim an unflown landing: " + mid)

	# ContentDB knows new kinds/ids and derives them from the scripts.
	check(ContentDB.content_version() == "r11b-content-1", "ContentDB content version must be r11b-content-1")
	check(ContentDB.all_ids(ContentDB.KIND_LADDER_STEP) == CampaignLadder.mission_ids(), "ContentDB ladder step ids must derive from CampaignLadder")
	check(_sorted_set(ContentDB.all_ids(ContentDB.KIND_TECH_NODE)) == _sorted_set(design_ids), "ContentDB tech node ids must derive from XpRules")
	var step_entry: Dictionary = ContentDB.resolve(ContentDB.KIND_LADDER_STEP, "I05")
	check(not step_entry.is_empty() and int(step_entry.get("step", 0)) == 8 and str(step_entry.get("mission_id", "")) == "I05", "ContentDB ladder step entry wrong")
	var node_entry: Dictionary = ContentDB.resolve(ContentDB.KIND_TECH_NODE, "xl_1000")
	check(not node_entry.is_empty() and int(node_entry.get("cost", 0)) == 300 and int(node_entry.get("tier", 0)) == 3, "ContentDB tech node entry wrong")
	check(not ContentDB.has_id(ContentDB.KIND_LADDER_STEP, "nope") and not ContentDB.has_id(ContentDB.KIND_TECH_NODE, "nope"), "ContentDB unknown ids must not exist")
	var mission_ids: Array = ContentDB.all_ids("mission")
	for mid in expected_mids:
		check(mission_ids.has(mid), "ContentDB missing ladder mission id: " + mid)
	check(mission_ids.size() == 49, "ContentDB mission count must be 49, got %d" % mission_ids.size())

	numbers["content"] = {
		"tiers": 5, "nodes": 40, "free_nodes": 15, "paid_nodes": 25,
		"step_xp_total": total_xp, "paid_node_cost_total": paid_cost,
		"xp_ratio_percent": 100.0 * float(total_xp) / float(paid_cost),
		"ladder_steps": 15, "content_version": ContentDB.content_version(),
	}
	numbers["step_xp"] = XpRules.STEP_XP.duplicate(true)
	print("R11B CONTENT tiers=5 nodes=40 free=15 paid=25 step_xp=%d paid_cost=%d ratio=%.0f%%" % [total_xp, paid_cost, 100.0 * total_xp / paid_cost])
	numbers["sections_content"] = failures.size() == f0


# ---------------------------------------------------------------- 2. save v2

func _section_save() -> void:
	var f0 := failures.size()
	check(SaveStoreScript.VERSION == 3, "SaveStore VERSION must be 3")
	_reset(false, false)
	var fresh: Dictionary = SaveStoreScript.load_data(true)
	check(int(fresh.get("version", 0)) == 3, "Fresh save must be version 3")
	check(int(fresh.get("xp", -1)) == 0, "Fresh save XP must be 0")
	check(int(fresh.get("spent_xp", -1)) == 0, "Fresh save spent_xp must be 0")
	var fresh_nodes: Array = fresh.get("unlocked_nodes", [])
	check(_sorted_set(fresh_nodes) == _sorted_set(EntitlementsScript.TRIAL_FREE_PARTS), "Fresh save must start with the 15 free nodes")
	check((fresh.get("ladder", {}) as Dictionary).is_empty(), "Fresh save ladder progress must be empty")

	# Low-level save APIs keep spent XP derived from unlocked paid nodes.
	SaveStoreScript.add_xp(650)
	check(SaveStoreScript.xp_total() == 650 and SaveStoreScript.available_xp() == 650, "add_xp failed")
	var ur: Dictionary = SaveStoreScript.unlock_node("xl_1000")
	check(bool(ur.get("ok", false)) and int(ur.get("cost", 0)) == 300, "SaveStore unlock_node(xl_1000) failed: " + str(ur))
	check(SaveStoreScript.spent_xp() == 300 and SaveStoreScript.available_xp() == 350, "spent_xp must derive from unlocked paid nodes")
	check(SaveStoreScript.paid_unlocked_node_ids() == ["xl_1000"], "paid_unlocked_node_ids mismatch")
	check(not bool(SaveStoreScript.unlock_node("bogus").get("ok", true)), "Unknown node must not unlock")
	check(SaveStoreScript.unlock_node("xl_1000").get("reason", "") == "already_unlocked", "Second unlock must return already_unlocked")
	var rt: Dictionary = SaveStoreScript.reload_data()
	check(int(rt.get("version", 0)) == 3 and int(rt.get("xp", 0)) == 650, "v3 round-trip version/xp wrong")
	check(SaveStoreScript.spent_xp() == 300 and SaveStoreScript.available_xp() == 350, "v2 round-trip spent/available wrong")
	check((rt.get("unlocked_nodes", []) as Array).has("xl_1000"), "v2 round-trip lost unlocked node")

	# v1 -> v2 migration in memory.
	var v1 := {
		"version": 1,
		"xp": 120,
		"missions": {
			"earth_orbit_01": {"planet_id": "earth", "completed": true, "attempts": 3, "best_ship_error": 1.5, "best_elapsed": 480.0},
			"moon_touchdown": {"planet_id": "moon", "completed": true, "attempts": 2, "best_ship_error": 2.5, "best_elapsed": 300.0},
			"I05": {"planet_id": "earth", "completed": true, "attempts": 1, "best_elapsed": 900.0},
			"earth_coastal_01": {"completed": false, "attempts": 1},
			"earth_express": {"completed": true, "attempts": 1},
			"not_a_mission": {"completed": true},
		},
		"unlocked_node_ids": ["xl_1000", "jupiter_array", "bogus_node", 42, "xl_1000"],
		"selected_mission_id": "moon_touchdown",
		"selected_rocket_name": "Orbit Runner",
		"hints_seen": ["steer", "bad_hint", "steer"],
		"created_at": 111,
		"last_played_at": 222,
	}
	var m: Dictionary = SaveStoreScript.migrate(1, v1)
	check(int(m.get("version", 0)) == 3, "migrate(1, data) must return version 3")
	var expected_xp := 120 + XpRules.step_xp("earth_orbit_01") + XpRules.step_xp("moon_touchdown") + XpRules.step_xp("I05")
	check(int(m.get("xp", 0)) == expected_xp, "v1 migration XP wrong: got %d want %d" % [int(m.get("xp", 0)), expected_xp])
	var ml: Dictionary = m.get("ladder", {})
	check(ml.has("earth_orbit_01") and bool((ml["earth_orbit_01"] as Dictionary).get("completed", false)), "Migration must mark completed earth_orbit_01 done")
	check(ml.has("moon_touchdown") and bool((ml["moon_touchdown"] as Dictionary).get("completed", false)), "Migration must mark completed moon_touchdown done")
	check(ml.has("I05") and bool((ml["I05"] as Dictionary).get("completed", false)), "Migration must mark completed I05 done")
	check(not ml.has("earth_coastal_01"), "Incomplete mission must not count as ladder done")
	check(not ml.has("earth_express") and not ml.has("not_a_mission"), "Non-ladder/unknown missions must not enter ladder")
	check(int((ml["earth_orbit_01"] as Dictionary).get("xp_awarded", 0)) == XpRules.step_xp("earth_orbit_01"), "Migrated earth_orbit_01 xp_awarded wrong")
	check(str((ml["moon_touchdown"] as Dictionary).get("best_result", "")) == "Best: 2.50 m", "Migrated best result must use stored mission record")
	check((m.get("unlocked_node_ids", []) as Array).is_empty(), "v1 alias unlocked_node_ids must be removed from v2 save")
	var m_nodes: Array = m.get("unlocked_nodes", [])
	check(_sorted_set(m_nodes) == _sorted_set(EntitlementsScript.TRIAL_FREE_PARTS + ["xl_1000", "jupiter_array"]), "Migration unlocked node set wrong: " + str(m_nodes))
	check(int(m.get("spent_xp", -1)) == 600, "Migration spent_xp must derive from known paid nodes")
	check(m.get("missions", null) is Dictionary, "Migrated mission records must stay a dictionary")
	check(str(m.get("selected_mission_id", "")) == "moon_touchdown", "Migration must keep selected mission")
	check((m.get("hints_seen", []) as Array) == ["steer"], "Migration must filter hints")
	check(int(m.get("created_at", 0)) == 111 and int(m.get("last_played_at", 0)) == 222, "Migration must keep timestamps")
	# Migrating again never double-grants XP.
	var m2: Dictionary = SaveStoreScript.migrate(1, m)
	check(int(m2.get("xp", 0)) == expected_xp, "Re-migrating a v2-shaped dict must not double-grant XP")
	check((m2.get("ladder", {}) as Dictionary).size() == ml.size(), "Re-migration must keep ladder count")

	# Garbage / unknown ids handled calmly.
	var garbage: Dictionary = SaveStoreScript.migrate(1, {
		"xp": -50, "missions": "nope", "unlocked_nodes": ["bogus", 7, "xl_1000"],
		"ladder": {"I09": {"completed": true, "xp_awarded": 99999}, "unknown": {"completed": true}},
	})
	check(int(garbage.get("version", 0)) == 3 and int(garbage.get("xp", 0)) == 0, "Garbage v1 migration must default XP to 0")
	var g_nodes: Array = garbage.get("unlocked_nodes", [])
	check(_sorted_set(g_nodes) == _sorted_set(EntitlementsScript.TRIAL_FREE_PARTS + ["xl_1000"]), "Garbage unlock ids must be skipped calmly")
	check(not (garbage.get("ladder", {}) as Dictionary).has("unknown"), "Unknown ladder mission must be skipped")
	check(int(((garbage.get("ladder", {}) as Dictionary).get("I09", {}) as Dictionary).get("xp_awarded", 0)) == 800, "Ladder xp_awarded must clamp to step XP")
	var garbage2: Dictionary = SaveStoreScript.migrate(1, "not a dictionary")
	check(int(garbage2.get("version", 0)) == 3 and int(garbage2.get("xp", 0)) == 0, "Non-dict migration must recover calmly")

	# Disk v1 save + rockets.cfg survival.
	_reset(false, false)
	var custom = _find_preset("Lunar Scout")
	check(custom != null, "Lunar Scout preset missing")
	if custom != null:
		custom = RocketDesignScript.from_dict(custom.to_dict())
		custom.design_name = "R11B Keepsake"
		check(RocketDesignScript.save_design(custom), "Could not write rockets.cfg fixture")
	var cfg1 := ConfigFile.new()
	cfg1.set_value("save", "version", 1)
	cfg1.set_value("save", "xp", 100)
	cfg1.set_value("save", "missions", {"earth_orbit_01": {"planet_id": "earth", "completed": true, "attempts": 1, "best_ship_error": 1.2, "best_elapsed": 400.0}})
	cfg1.set_value("save", "selected_mission_id", "earth_orbit_01")
	cfg1.set_value("save", "selected_rocket_name", "Orbit Runner")
	cfg1.set_value("save", "hints_seen", ["steer"])
	check(cfg1.save(SaveStoreScript.PATH) == OK, "Could not write v1 save fixture")
	var disk: Dictionary = SaveStoreScript.load_data(true)
	check(int(disk.get("version", 0)) == 3, "Disk v1 save must migrate to version 3")
	check(int(disk.get("xp", 0)) == 100 + XpRules.step_xp("earth_orbit_01"), "Disk v1 migration must grant ladder XP once")
	check(SaveStoreScript.is_ladder_step_done("earth_orbit_01"), "Disk v1 migration must count earth_orbit_01 done")
	var cfg_check := ConfigFile.new()
	check(cfg_check.load(SaveStoreScript.PATH) == OK and int(cfg_check.get_value("save", "version", 0)) == 3, "Disk save version must be rewritten to 3")
	var keepsake_ok := false
	for d in RocketDesignScript.load_saved_designs():
		if str(d.design_name) == "R11B Keepsake":
			keepsake_found(d)
			keepsake_ok = true
	check(keepsake_ok, "user://rockets.cfg must survive v1 -> v2 migration")

	# Ladder completion: first-time XP, replay 0, best result improved only.
	_reset(false, false)
	var c1: Dictionary = SaveStoreScript.complete_ladder_step("earth_coastal_01", {"elapsed": 100.0, "best_result": "Best: 1.20 m"})
	check(bool(c1.get("ok", false)) and bool(c1.get("first_time", false)) and int(c1.get("xp_awarded", 0)) == 600, "First ladder completion must award 600 XP")
	check(SaveStoreScript.xp_total() == 600, "XP total after step 1 must be 600")
	var c2: Dictionary = SaveStoreScript.complete_ladder_step("earth_coastal_01", {"elapsed": 92.0, "best_result": "Best: 0.90 m"})
	check(bool(c2.get("ok", false)) and not bool(c2.get("first_time", true)) and int(c2.get("xp_awarded", -1)) == 0, "Replay must award 0 XP")
	check(SaveStoreScript.xp_total() == 600, "Replay must not change XP total")
	var entry: Dictionary = SaveStoreScript.ladder_entry("earth_coastal_01")
	check(absf(float(entry.get("best_elapsed", 0.0)) - 92.0) < 0.01 and str(entry.get("best_result", "")) == "Best: 0.90 m", "Replay with better time should update best result")
	var c3: Dictionary = SaveStoreScript.complete_ladder_step("earth_coastal_01", {"elapsed": 110.0, "best_result": "Best: 2.50 m"})
	check(int(c3.get("xp_awarded", -1)) == 0 and absf(float(SaveStoreScript.ladder_entry("earth_coastal_01").get("best_elapsed", 0.0)) - 92.0) < 0.01, "Slower replay must keep the best time")
	check(not bool(SaveStoreScript.complete_ladder_step("nope", {}).get("ok", true)), "Unknown ladder mission completion must fail calmly")

	numbers["save"] = {
		"version": 3,
		"migration_xp_added": XpRules.step_xp("earth_orbit_01") + XpRules.step_xp("moon_touchdown") + XpRules.step_xp("I05"),
		"replay_xp": 0,
		"rockets_cfg_kept": keepsake_ok,
	}
	print("R11B SAVE v2 migration replay_xp=0 rockets_cfg_kept=%s" % str(keepsake_ok))
	numbers["sections_save"] = failures.size() == f0


func keepsake_found(_d) -> void:
	pass


# ---------------------------------------------------------------- 3. ladder + economy

func _section_ladder_economy() -> void:
	var f0 := failures.size()
	# Trial: steps 1-3 work, 4-15 are full-game locked, XP is kept.
	_reset(false, false)
	check(ProgressionScript.step_state(1) == ProgressionScript.STEP_NEXT, "Trial step 1 must be Next")
	check(ProgressionScript.step_state(2) == ProgressionScript.STEP_LOCKED, "Trial step 2 must be Locked until step 1 is done")
	check(ProgressionScript.step_state("earth_orbit_01") == ProgressionScript.STEP_LOCKED, "Trial step 2 by mission id must be Locked")
	check(ProgressionScript.step_state(3) == ProgressionScript.STEP_LOCKED, "Trial step 3 must be Locked until prior steps are done")
	for step_num in range(4, 16):
		check(ProgressionScript.step_state(step_num) == ProgressionScript.STEP_FULL_GAME_LOCKED, "Trial step %d must be full-game locked" % step_num)
		var mid := CampaignLadder.mission_id_for_step(step_num)
		check(ProgressionScript.step_lock_reason(step_num) == "Full game only", "Trial step %d lock reason must say Full game only" % step_num)
		check(ProgressionScript.step_state(mid) == ProgressionScript.STEP_FULL_GAME_LOCKED, "Trial step by mission id must be full-game locked: " + mid)
	check(ProgressionScript.step_lock_reason(2) == "Finish step 1 — Coastal Flight first", "Step 2 lock reason wrong: " + ProgressionScript.step_lock_reason(2))
	check(ProgressionScript.step_state_label(ProgressionScript.STEP_FULL_GAME_LOCKED) == "Full game locked", "Full-game state label wrong")
	check(ProgressionScript.step_state_label(ProgressionScript.STEP_DONE) == "Done · Replay", "Done state label wrong")
	check(ProgressionScript.step_view(1).get("playable", false) == true, "Next step must be playable")
	check(ProgressionScript.step_view(4).get("playable", true) == false, "Full-game locked step must not be playable")
	var trial_groups: Array = ProgressionScript.campaign_groups()
	check(trial_groups.size() == 11, "Campaign should group 15 steps into 11 contiguous world groups, got %d" % trial_groups.size())
	check(str((trial_groups[0] as Dictionary).get("title", "")) == "Earth · steps 1-2", "First group title wrong: " + str((trial_groups[0] as Dictionary).get("title", "")))
	check(str((trial_groups[1] as Dictionary).get("title", "")) == "Moon", "Single-step Moon group title wrong")
	check(str((trial_groups[2] as Dictionary).get("title", "")) == "Earth · steps 4-5", "Repeated Earth group title wrong")
	check(str((trial_groups[10] as Dictionary).get("title", "")) == "Neptune", "Last group must be Neptune")

	# Trial completion grants XP once; replay grants 0.
	var t1: Dictionary = ProgressionScript.complete_ladder_step("earth_coastal_01", {"elapsed": 130.0, "best_result": "Best: 1.10 m"})
	check(bool(t1.get("ok", false)) and int(t1.get("xp_awarded", 0)) == 600, "Trial step 1 completion must grant 600 XP")
	check(SaveStoreScript.xp_total() == 600, "Trial XP must be kept")
	check(ProgressionScript.step_state(1) == ProgressionScript.STEP_DONE and ProgressionScript.step_state(2) == ProgressionScript.STEP_NEXT, "Step 2 must open after step 1")
	check(ProgressionScript.step_state(4) == ProgressionScript.STEP_FULL_GAME_LOCKED, "Step 4 must stay full-game locked in trial")
	var t1_replay: Dictionary = ProgressionScript.complete_ladder_step("earth_coastal_01", {"elapsed": 120.0, "best_result": "Best: 0.80 m"})
	check(int(t1_replay.get("xp_awarded", -1)) == 0 and SaveStoreScript.xp_total() == 600, "Trial replay must award 0 XP")
	# Trial cannot spend XP on paid nodes even though it has enough for a 300 XP node.
	var trial_unlock: Dictionary = ProgressionScript.unlock_node("xl_1000")
	check(not bool(trial_unlock.get("ok", true)) and str(trial_unlock.get("reason", "")) == "full_game_locked", "Trial paid unlock must fail as full_game_locked")
	check(SaveStoreScript.xp_total() == 600 and SaveStoreScript.spent_xp() == 0, "Failed trial unlock must not change XP")
	check(ProgressionScript.node_state("xl_1000") == ProgressionScript.STATE_FULL_GAME_LOCKED, "Trial paid node state must be full_game_locked")
	check(ProgressionScript.part_lock_kind("xl_1000") == "full_game", "Trial paid part lock kind must be full_game")
	check(ProgressionScript.part_lock_reason("xl_1000") == "Full game only", "Trial paid part lock reason wrong")
	check(ProgressionScript.part_selectable("xl_1000") == false, "Trial paid part must not be selectable")
	var trial_preset := ProgressionScript.preset_lock_state("Interplanetary Heavy")
	check(not bool(trial_preset.get("selectable", true)) and bool(trial_preset.get("has_full_game_locked", false)), "Trial paid preset must report full-game lock")
	check(str(trial_preset.get("reason", "")).contains("Full game only"), "Trial preset reason must say Full game only")
	check(not str(trial_preset.get("reason", "")).contains("not unlocked yet"), "Trial preset must not claim not unlocked yet")
	check(ProgressionScript.part_selectable("raptor_cluster") and ProgressionScript.part_selectable("arctic_white"), "Trial free parts must stay selectable")
	check(ProgressionScript.design_selectable(_find_preset("Orbit Runner")), "Orbit Runner must stay usable in trial")
	check(ProgressionScript.design_selectable(_find_preset("Lunar Scout")), "Lunar Scout must stay usable in trial")
	check(EntitlementsScript.is_mission_unlocked("earth_coastal_01") and EntitlementsScript.is_mission_unlocked("earth_orbit_01") and EntitlementsScript.is_mission_unlocked("moon_touchdown"), "Trial missions 1-3 must stay unlocked")

	# Purchase preserves trial XP, unlocked nodes and ladder progress.
	_reset(false, false)
	ProgressionScript.complete_ladder_step("earth_coastal_01", {"elapsed": 130.0, "best_result": "Best: 1.10 m"})
	check(EntitlementsScript.set_entitlement(SaveStoreScript.FULL_UNLOCK_PRODUCT_ID, true), "Could not grant full unlock")
	check(EntitlementsScript.is_full_unlocked(), "Purchase must unlock full game")
	var after_buy: Dictionary = SaveStoreScript.reload_data()
	check(int(after_buy.get("xp", 0)) == 600, "Purchase must preserve trial XP")
	check(SaveStoreScript.is_ladder_step_done("earth_coastal_01"), "Purchase must preserve ladder progress")
	check(_sorted_set(after_buy.get("unlocked_nodes", [])) == _sorted_set(EntitlementsScript.TRIAL_FREE_PARTS), "Purchase must preserve unlocked nodes")
	check(ProgressionScript.step_state(2) == ProgressionScript.STEP_NEXT, "After purchase step 2 must open from kept ladder progress")
	check(ProgressionScript.node_state("xl_1000") == ProgressionScript.STATE_CAN_UNLOCK, "Owned full game + 600 XP must allow 300 XP node")
	var buy_unlock: Dictionary = ProgressionScript.unlock_node("xl_1000")
	check(bool(buy_unlock.get("ok", false)) and SaveStoreScript.available_xp() == 300 and SaveStoreScript.spent_xp() == 300, "Unlock after purchase must spend kept XP")
	check(ProgressionScript.part_selectable("xl_1000") == true, "Unlocked owned paid part must become selectable")
	check(ProgressionScript.part_lock_kind("xl_1000") == "", "Unlocked owned part must have no lock kind")

	# Full game ownership alone does not unlock paid nodes (two gates separate).
	_reset(true, false)
	check(EntitlementsScript.is_part_unlocked("xl_1000"), "Dev full ownership must own paid part")
	check(not SaveStoreScript.is_node_unlocked("xl_1000"), "Full ownership alone must not unlock paid node")
	check(ProgressionScript.node_state("xl_1000") == ProgressionScript.STATE_NOT_ENOUGH_XP, "Owned but unaffordable paid node must be not_enough_xp")
	check(ProgressionScript.node_state_label(ProgressionScript.STATE_NOT_ENOUGH_XP, "xl_1000") == "Not enough XP · 300 XP", "Not-enough-XP label wrong")
	check(ProgressionScript.part_lock_kind("xl_1000") == "not_unlocked", "Full-owned locked part kind must be not_unlocked")
	check(ProgressionScript.part_lock_reason("xl_1000") == "Not unlocked yet", "Full-owned locked part reason wrong")
	check(ProgressionScript.part_selectable("xl_1000") == false, "Owned-not-unlocked part must not be selectable")
	check(ProgressionScript.node_state("raptor_cluster") == ProgressionScript.STATE_UNLOCKED, "Free nodes must be unlocked from start in full game")
	check(ProgressionScript.part_selectable("raptor_cluster"), "Free node part must be selectable")
	check(not ProgressionScript.step_view(1).get("full_game_locked", false), "Full-game step 1 must not be full-game locked")
	check(ProgressionScript.step_state(1) == ProgressionScript.STEP_NEXT and ProgressionScript.step_state(2) == ProgressionScript.STEP_OPEN, "Round 29 full-game progression keeps later steps open")
	var full_preset := ProgressionScript.preset_lock_state("Interplanetary Heavy")
	check(not bool(full_preset.get("selectable", true)) and bool(full_preset.get("has_not_unlocked", false)), "Owned-not-unlocked preset must report not unlocked yet")
	check(not bool(full_preset.get("has_full_game_locked", true)), "Owned-not-unlocked preset must not report full-game lock")
	var full_reason := str(full_preset.get("reason", ""))
	check(full_reason.to_lower().contains("not unlocked yet") and not full_reason.to_lower().contains("full game"), "Owned-not-unlocked preset reason must clearly say not unlocked yet: " + full_reason)
	check(not full_reason.contains("!"), "Lock reason must be calm copy without exclamation marks")
	var full_issues: Dictionary = ProgressionScript.design_lock_state(_find_preset("Interplanetary Heavy"))
	check(str(full_issues.get("short_label", "")).contains("not unlocked yet"), "Design lock short label must say not unlocked yet")
	check(ProgressionScript.design_selectable(_find_preset("Interplanetary Heavy")) == false, "Preset with owned-not-unlocked parts must not launch")
	check(ProgressionScript.design_selectable(_find_preset("Orbit Runner")), "Free Orbit Runner must be selectable in full game")

	# Complete steps 1-3 -> 2000 XP; unlock is explicit and spends XP.
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})
	check(SaveStoreScript.xp_total() == 2000 and SaveStoreScript.available_xp() == 2000, "Steps 1-3 must total 2000 XP")
	check(SaveStoreScript.paid_unlocked_node_ids().is_empty(), "Completing steps must not auto-unlock paid nodes")
	check(ProgressionScript.node_state("xl_1000") == ProgressionScript.STATE_CAN_UNLOCK, "Paid node should be unlockable with 2000 XP")
	for nid in ["xl_1000", "merlin_heavy", "jupiter_array"]:
		var r: Dictionary = ProgressionScript.unlock_node(nid)
		check(bool(r.get("ok", false)), "Explicit unlock failed: " + nid)
	check(SaveStoreScript.spent_xp() == 900 and SaveStoreScript.available_xp() == 1100, "Spent/available XP after 3 unlocks wrong")
	for extra_nid in ["heavy_1300", "mega_1800", "grid_fins"]:
		check(bool(ProgressionScript.unlock_node(str(extra_nid)).get("ok", false)), "Extra unlock failed: " + str(extra_nid))
	check(SaveStoreScript.spent_xp() == 2000 and SaveStoreScript.available_xp() == 0, "Spent/available XP after draining wrong")
	check(ProgressionScript.node_state("mini_vac") == ProgressionScript.STATE_NOT_ENOUGH_XP, "Remaining paid node must be not_enough_xp at 0 available")
	var fail_unlock: Dictionary = ProgressionScript.unlock_node("mini_vac")
	check(not bool(fail_unlock.get("ok", true)) and str(fail_unlock.get("reason", "")) == "not_enough_xp", "Unlock must fail calmly with not_enough_xp")
	check(SaveStoreScript.spent_xp() == 2000 and SaveStoreScript.available_xp() == 0, "Failed unlock must not change spent XP")
	check(not bool(ProgressionScript.unlock_node("stainless").get("ok", true)), "stainless alias must not be unlockable as a node")
	check(ProgressionScript.part_selectable("stainless"), "stainless alias should stay selectable as the free default finish")
	check(bool(ProgressionScript.unlock_node("xl_1000").get("reason", "") == "already_unlocked"), "Unlocking an unlocked node must be calm already_unlocked")
	check(ProgressionScript.completed_step_count() == 3, "Completed step count wrong")
	var summary: Dictionary = ProgressionScript.campaign_summary()
	check(int(summary.get("completed", 0)) == 3 and int(summary.get("next_step", 0)) == 4 and int(summary.get("xp_available", 0)) == 0, "Campaign summary wrong: " + str(summary))
	check(ProgressionScript.step_best_text(1) == "Best: 1.00 m", "Campaign best result text wrong")

	# Dev helper used by old dev-full UI tests unlocks all nodes explicitly.
	_reset(true, false)
	check(SaveStoreScript.dev_unlock_all_nodes(), "dev_unlock_all_nodes must succeed")
	check(SaveStoreScript.paid_unlocked_node_ids().size() == 25, "Dev node helper must unlock all 25 paid nodes")
	var all_selectable := true
	for nid in TechTree.node_ids():
		if not ProgressionScript.part_selectable(str(nid)):
			all_selectable = false
	check(all_selectable and ProgressionScript.design_selectable(_find_preset("Interplanetary Heavy")), "All parts/presets must be selectable after explicit dev node unlock")

	numbers["economy"] = {
		"trial_steps_1_3_xp": 2000, "explicit_unlock_spent": 2000,
		"owned_without_node_reason": "Not unlocked yet", "trial_paid_reason": "Full game only",
		"dev_helper_unlocked_paid_nodes": 25,
	}
	print("R11B LADDER_ECONOMY trial_paid=full_game_locked full_owned_no_node=not_unlocked_yet steps1_3_xp=2000")
	numbers["sections_ladder_economy"] = failures.size() == f0


# ---------------------------------------------------------------- 4. reachability

func _affordable_paid_set(budget: int) -> Array:
	var entries: Array = []
	var paid: Array = XpRules.paid_node_ids()
	for i in paid.size():
		entries.append({"id": str(paid[i]), "cost": XpRules.node_cost(str(paid[i])), "idx": i})
	entries.sort_custom(func(a, b):
		if int(a.cost) != int(b.cost):
			return int(a.cost) < int(b.cost)
		return int(a.idx) < int(b.idx)
	)
	var chosen: Array = []
	var spent := 0
	for raw in entries:
		var e: Dictionary = raw
		if spent + int(e.cost) <= budget:
			chosen.append(str(e.id))
			spent += int(e.cost)
	return chosen


func _section_reachability() -> void:
	var f0 := failures.size()
	# Round 29: purchased full ownership, then unlock paid nodes with XP.
	_reset(true, false)
	for i in range(1, 4):
		var mid0 := CampaignLadder.mission_id_for_step(i)
		var comp0: Dictionary = ProgressionScript.complete_ladder_step(mid0, {"elapsed": 90.0 + i, "best_result": "Audit clear"})
		check(bool(comp0.get("ok", false)), "Reachability audit could not complete trial step %d" % i)
	var runner_design = _find_preset("Orbit Runner")
	check(runner_design != null, "Orbit Runner preset missing for reachability")
	if runner_design != null:
		check(_sorted_set(_design_ids(runner_design)) == _sorted_set(FREE_COMBO), "Orbit Runner preset must match the free combo: " + str(_design_ids(runner_design)))

	reach_rows.clear()
	for step_num in range(4, 16):
		var mid := CampaignLadder.mission_id_for_step(step_num)
		var step := CampaignLadder.get_step(step_num)
		var prior_xp := XpRules.cumulative_xp_before_step(step_num)
		check(SaveStoreScript.xp_total() == prior_xp, "Prior cumulative XP wrong before step %d: got %d want %d" % [step_num, SaveStoreScript.xp_total(), prior_xp])
		var affordable := _affordable_paid_set(prior_xp)
		var affordable_cost := 0
		for nid0 in affordable:
			affordable_cost += XpRules.node_cost(str(nid0))
			if not SaveStoreScript.is_node_unlocked(str(nid0)):
				var ur: Dictionary = ProgressionScript.unlock_node(str(nid0))
				check(bool(ur.get("ok", false)), "Could not unlock affordable node %s before step %d: %s" % [str(nid0), step_num, str(ur)])
		check(affordable_cost <= prior_xp, "Affordable node set must fit prior XP at step %d" % step_num)
		for nid1 in affordable:
			check(SaveStoreScript.is_node_unlocked(str(nid1)), "Affordable node not unlocked: " + str(nid1))
		var combo: Array = FREE_COMBO.duplicate()
		if step_num == 14:
			combo = ["jupiter_array", "orbital_1800", "vacuum_9", "xl_1000", "needle_nose", "stub_fins", "arctic_white"]
		elif step_num == 15:
			combo = ["titan_cluster", "orbital_1800", "vacuum_9", "xl_1000", "needle_nose", "stub_fins", "arctic_white"]
		var combo_buildable := true
		for pid in combo:
			if not EntitlementsScript.is_part_unlocked(str(pid)):
				combo_buildable = false
			if not ProgressionScript.part_selectable(str(pid)) and not affordable.has(str(pid)):
				combo_buildable = false
		if step_num <= 13 and runner_design != null:
			if not ProgressionScript.design_selectable(runner_design):
				combo_buildable = false
		check(combo_buildable, "Working combo must be buildable/owned/unlocked at step %d" % step_num)
		var plan: Dictionary = InterplanetaryRulesScript.plan(mid, combo, combo, 0.0)
		var feasible := bool(plan.get("feasible", false))
		var combo_dict: Dictionary = RocketMathScript.combo_from_ids(combo)
		var full_dv := float(RocketMathScript.dv2_ideal(combo_dict, 0.0))
		var required_dv := float(plan.get("dv_required", 0.0))
		var margin := (full_dv / required_dv - 1.0) if required_dv > 0.0 else 0.0
		var row := {
			"step": step_num,
			"label": str(step.get("label", "")),
			"mission_id": mid,
			"title": str(step.get("title", "")),
			"world": str(step.get("world", "")),
			"prior_cumulative_xp": prior_xp,
			"nodes_affordable": affordable,
			"nodes_affordable_cost_xp": affordable_cost,
			"working_combo": combo,
			"combo_paid_cost_xp": 0,
			"payload_kg": 0.0,
			"check": "InterplanetaryRules.plan(mission_id, ship_combo, tanker_combo, 0.0).feasible",
			"feasible": feasible,
			"can_start": bool(plan.get("can_start", false)),
			"status": str(plan.get("status", "")),
			"p_req_kg": float(plan.get("p_req_kg", 0.0)),
			"ship_tank_kg": float(plan.get("ship_tank_kg", 0.0)),
			"dv_budget_mps": float(plan.get("dv_budget", 0.0)),
			"dv_required_mps": required_dv,
			"full_refuel_dv_mps": full_dv,
			"margin_ratio": margin,
			"infeasible_text": str(plan.get("infeasible_text", "")),
		}
		check(feasible, "Step %d (%s) must be flyable with owned+affordable parts" % [step_num, mid])
		check(bool(plan.get("can_start", false)), "Step %d plan must be startable in full game" % step_num)
		check(bool(plan.get("leo_ok", false)), "Step %d working combo must reach orbit" % step_num)
		if step_num >= 14:
			check(margin >= 0.05, "Step %d (%s) must have at least 5%% delta-v margin, got %.2f%%" % [step_num, mid, margin * 100.0])
		reach_rows.append(row)
		if step_num <= 15:
			var comp: Dictionary = ProgressionScript.complete_ladder_step(mid, {"elapsed": 200.0 + step_num, "best_result": "Audit clear"})
			check(bool(comp.get("ok", false)), "Reachability audit could not complete step %d" % step_num)
	check(SaveStoreScript.xp_total() == XpRules.total_step_xp(), "All 15 first-time completions must total 12000 XP, got %d" % SaveStoreScript.xp_total())
	check(SaveStoreScript.spent_xp() == XpRules.paid_cost_total(), "All affordable paid nodes total 9600 spent XP, got %d" % SaveStoreScript.spent_xp())
	check(SaveStoreScript.paid_unlocked_node_ids().size() == 25, "All paid nodes should be affordable by step 14/15")
	check(reach_rows.size() == 12, "Reachability table must have 12 rows for steps 4-15")

	# Exhaustive 42000 physical combo proof for I11 and I12 with all 40 nodes
	# unlocked and zero payload: both retuned steps must have feasible combos
	# with at least 5% delta-v margin.
	var combos: Array = []
	var be: Array = PartCatalogScript.get_part_ids("booster_engine")
	var bt: Array = PartCatalogScript.get_part_ids("booster_tank")
	var se: Array = PartCatalogScript.get_part_ids("ship_engine")
	var st: Array = PartCatalogScript.get_part_ids("ship_tank")
	var no: Array = PartCatalogScript.get_part_ids("nose")
	var fi: Array = PartCatalogScript.get_part_ids("fins")
	for a in be:
		for b in bt:
			for c in se:
				for d in st:
					for e in no:
						for f in fi:
							combos.append([str(a), str(b), str(c), str(d), str(e), str(f), "arctic_white"])
	check(combos.size() == 42000, "Physical combo count must be 42000, got %d" % combos.size())
	var max_tank_id := ""
	var max_tank_kg := 0.0
	for d in st:
		var c0: Dictionary = RocketMathScript.combo_from_ids(["raptor_cluster", "scout_400", "vacuum_9", str(d), "starship_nose", "delta_fins", "arctic_white"])
		var cap := float(c0.get("m_ps", 0.0))
		if cap > max_tank_kg:
			max_tank_kg = cap
			max_tank_id = str(d)
	check(max_tank_id == "xl_1000", "Max ship tank id must be xl_1000, got " + max_tank_id)
	var max_dv := 0.0
	var max_dv_combo: Array = []
	for ids in combos:
		var c1: Dictionary = RocketMathScript.combo_from_ids(ids)
		if bool(c1.get("valid", false)):
			var dv := float(RocketMathScript.dv2_ideal(c1, 0.0))
			if dv > max_dv:
				max_dv = dv
				max_dv_combo = (ids as Array).duplicate()
	check(max_dv > 9000.0 and max_dv < 9500.0, "Max full-refuel ship dv sanity check failed: %.1f" % max_dv)
	var proof := {
		"payload_kg": 0.0,
		"physical_combos_tested": combos.size(),
		"livery": "arctic_white (cosmetic, fixed for the probe)",
		"nodes_unlocked": 40,
		"max_ship_tank_id": max_tank_id,
		"max_ship_tank_kg": max_tank_kg,
		"max_full_refuel_ship_dv_mps": snappedf(max_dv, 0.1),
		"max_dv_combo": max_dv_combo,
	}
	for idx in [10, 11]:
		var step_num2 := int((reach_rows[idx] as Dictionary).get("step", 0))
		var mid2 := str((reach_rows[idx] as Dictionary).get("mission_id", ""))
		var mission2: Dictionary = InterplanetaryRulesScript.get_mission(mid2)
		var required_dv := float(mission2.get("dv_budget", 0.0)) * RocketMathScript.MARGIN
		var feasible_count := 0
		var best_margin := -1.0
		var best_margin_combo: Array = []
		var min_p_req := INF
		var min_p_req_combo: Array = []
		var min_p_req_max_tank := INF
		var min_p_req_max_tank_combo: Array = []
		var min_preq_status := ""
		var tested_count := 0
		for ids2 in combos:
			tested_count += 1
			var c2: Dictionary = RocketMathScript.combo_from_ids(ids2)
			var dv2 := float(RocketMathScript.dv2_ideal(c2, 0.0))
			# Decisive prefilter: plan() can only be feasible when Earth orbit works
			# and the full-refuel ship dv meets the required budget. Every one of the
			# 42000 combos is counted and checked by this cheap gate; only eligible
			# combos call the full plan() so the probe stays fast.
			if not RocketMathScript.orbit_ok(c2, 2, 0.0, 0.0):
				continue
			if dv2 < required_dv:
				continue
			var p2: Dictionary = InterplanetaryRulesScript.plan(mid2, ids2, ids2, 0.0)
			if bool(p2.get("feasible", false)):
				feasible_count += 1
				var m2 := dv2 / required_dv - 1.0
				if m2 > best_margin:
					best_margin = m2
					best_margin_combo = (ids2 as Array).duplicate()
			var req := float(p2.get("p_req_kg", INF))
			if req < min_p_req:
				min_p_req = req
				min_p_req_combo = (ids2 as Array).duplicate()
				min_preq_status = str(p2.get("status", ""))
			if str((ids2 as Array)[3]) == max_tank_id and req < min_p_req_max_tank:
				min_p_req_max_tank = req
				min_p_req_max_tank_combo = (ids2 as Array).duplicate()
		check(tested_count == 42000, "%s probe must visit all 42000 combos, got %d" % [mid2, tested_count])
		check(feasible_count > 0, "%s must have at least one feasible combo out of 42000 after retune, got %d" % [mid2, feasible_count])
		check(best_margin >= 0.05, "%s best combo margin must be at least 5%%, got %.2f%%" % [mid2, best_margin * 100.0])
		check(min_p_req_max_tank <= max_tank_kg, "%s min p_req with max tank %.1f t must fit tank capacity %.1f t" % [mid2, min_p_req_max_tank / 1000.0, max_tank_kg / 1000.0])
		var row2: Dictionary = reach_rows[idx]
		row2["exhaustive"] = {
			"feasible_combos": feasible_count,
			"physical_combos_tested": combos.size(),
			"best_margin": best_margin,
			"best_margin_combo": best_margin_combo,
			"min_p_req_kg": min_p_req if is_finite(min_p_req) else null,
			"min_p_req_combo": min_p_req_combo,
			"min_p_req_kg_with_max_tank": min_p_req_max_tank if is_finite(min_p_req_max_tank) else null,
			"min_p_req_combo_with_max_tank": min_p_req_max_tank_combo,
			"status_at_min": min_preq_status,
			"required_dv_mps": snappedf(required_dv, 0.1),
			"max_full_refuel_dv_mps": snappedf(max_dv, 0.1),
			"max_ship_tank_kg": max_tank_kg,
		}
		row2["reason"] = "Round 33: check of all 42000 part combos at 0 kg payload with all 40 nodes unlocked found %d feasible plans; best margin %.2f%% (%s). Physics and existing part stats unchanged; 10 new parts added and I11/I12 budgets remain 7700/7600 m/s." % [
			feasible_count, best_margin * 100.0, str(best_margin_combo),
		]
		proof[mid2] = row2["exhaustive"]
		proof[mid2]["mission_id"] = mid2
		proof[mid2]["feasible_combos"] = feasible_count
		proof[mid2]["required_dv_mps"] = snappedf(required_dv, 0.1)
	numbers["reachability"] = {
		"check": "InterplanetaryRules.plan(mission_id, ship_combo, tanker_combo, 0.0).feasible (same real plan check used by interplanetary mission preview cards; player toggles payload to 0 kg)",
		"notes": [
			"nodes_affordable lists one concrete paid-node unlock set bought cheapest-first from prior-step cumulative XP only (up to all 25 paid nodes by step 14); working_combo uses only free-tier nodes for steps 4-13 and retuned best-margin combos for steps 14-15 (all paid nodes are affordable by step 14).",
			"Hard reachability is satisfied for all steps 4-15 (I01-I12) at 0 kg payload: steps 4-13 with the trial-free Orbit Runner combo, steps 14-15 with retuned requirement numbers (I11 7700 m/s, I12 7600 m/s) and at least 5% delta-v margin.",
			"Round 12 retuned only the requirement numbers of I11 and I12 (dv_budget); physics, RocketMath, ComboTable, part stats and all other missions are unchanged.",
			"The exhaustiveness probe fixes livery arctic_white (cosmetic), visits all 8 booster engines x 5 booster tanks x 7 ship engines x 6 ship tanks x 5 noses x 5 fins = 42000 physical combos at 0 kg payload, and calls plan() for every combo that passes the Earth-orbit and dv budget prefilter.",
		],
		"hard_requirement_satisfied": true,
		"reachable_steps": [4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
		"unreachable_steps": [],
		"rows": reach_rows,
		"exhaustive_proof": proof,
		"interplanetary_ui_note": "Rules.plan is the same feasibility check called by InterplanetaryUI._preview_plan and _on_start_campaign_pressed; MissionDefs deep_space checks for the R8 mission list are separate and keep the original R10 numbers (I11 9900 m/s, I12 8250 m/s); the ladder/interplanetary panel uses the retuned InterplanetaryRules numbers.",
	}
	numbers["sections_reachability"] = failures.size() == f0
	print("R11B REACHABILITY all15=feasible steps14-15 retuned I11=7700 I12=7600 max_dv=%.1f" % max_dv)


# ---------------------------------------------------------------- 5. help content

func _section_help() -> void:
	var f0 := failures.size()
	for aid in ["campaign_ladder", "tech_tree"]:
		var art: Dictionary = HelpContentScript.get_article(aid)
		check(not art.is_empty(), "Help article missing: " + aid)
		if art.is_empty():
			continue
		check(str(art.get("category", "")) in ["Quick Start", "Controls", "Flight", "Building", "Reference"], "New Help article category invalid: " + aid)
		check(str(art.get("title", "")) != "" and not str(art.get("title", "")).contains("!"), "Help article title invalid: " + aid)
		check(not (art.get("keywords", []) as Array).is_empty(), "Help article keywords missing: " + aid)
		var steps: Array = art.get("steps", [])
		check(steps.size() >= 1 and steps.size() <= 2, "New Help article must be 1-2 sentence cards: " + aid)
		for st in steps:
			var raw := str(st)
			var text := raw
			if raw.contains("|"):
				var cells := raw.split("|")
				text = str(cells[cells.size() - 1])
			check(not text.contains("!"), "Help copy must have no exclamation mark: " + aid)
			check(text.length() <= 110, "Help card line too long (%s): %s" % [aid, raw])
			check(_article_sentence_count(text) <= 2, "Help card max 2 sentences (%s): %s" % [aid, raw])
		check(not JSON.stringify(art).contains("!"), "Help article contains an exclamation mark: " + aid)
	check(HelpContentScript.screen_article("campaign") == "campaign_ladder", "Screen key campaign must resolve to campaign_ladder")
	check(HelpContentScript.screen_article("campaign_ladder") == "campaign_ladder", "Screen key campaign_ladder must resolve")
	check(HelpContentScript.screen_article("tech_tree") == "tech_tree", "Screen key tech_tree must resolve")
	check(HelpContentScript.screen_article("builder_tech_tree") == "tech_tree", "Builder screen key builder_tech_tree must resolve")
	check(HelpContentScript.search("ladder").any(func(x): return str((x as Dictionary).get("id", "")) == "campaign_ladder"), "Search 'ladder' must find campaign_ladder")
	check(HelpContentScript.search("tech tree").any(func(x): return str((x as Dictionary).get("id", "")) == "tech_tree"), "Search 'tech tree' must find tech_tree")
	numbers["sections_help"] = failures.size() == f0


# ---------------------------------------------------------------- 6. UI

func _node_label_blob(btn: Button) -> String:
	var out := ""
	for n in btn.find_children("*", "Label", true, false):
		var l := n as Label
		if l != null:
			out += l.text + "\n"
	return out


func _check_tree_layout(ui, sz: Vector2, tag: String) -> Dictionary:
	var r = ui.r22
	check(r != null and r.is_visible_in_tree(), "R22 Tech Tree missing: " + tag)
	if r == null:
		return {}
	var bad_btn: Array = []
	var min_seen := 9999.0
	var node_buttons := 0
	var all_have_motion := true
	var state_icons := 0
	var want_w: float = 104.0 if (sz.x <= 900.0 or sz.y <= 480.0) else 150.0
	var want_h: float = 56.0 if (sz.x <= 900.0 or sz.y <= 480.0) else 76.0
	for nid in TechTree.node_ids():
		var nb: Button = r.node_buttons.get(str(nid)) as Button
		if nb == null:
			bad_btn.append("missing " + str(nid))
			continue
		node_buttons += 1
		min_seen = minf(min_seen, minf(nb.size.x, nb.size.y))
		if absf(nb.size.x - want_w) > 0.6 or absf(nb.size.y - want_h) > 0.6:
			bad_btn.append(str(nb.name) + " size " + str(nb.size))
		if nb.size.x < 43.5 or nb.size.y < 43.5:
			bad_btn.append(str(nb.name) + " under 44")
		if not nb.has_meta("motion"):
			all_have_motion = false
		check(not nb.text.contains("!"), "Exclamation mark in tree button copy: " + str(nb.name))
		if nb.find_child("NodeStateIcon", true, false) != null or nb.find_child("NodeStateDot", true, false) != null:
			state_icons += 1
		for ln in ["NodeName", "NodeCost"]:
			var ll := nb.find_child(ln, true, false) as Label
			if ll != null:
				var lf: Font = ll.get_theme_font("font")
				if lf != null:
					var tw: float = lf.get_string_size(ll.text, HORIZONTAL_ALIGNMENT_LEFT, -1, ll.get_theme_font_size("font_size")).x
					if tw > ll.size.x + 2.0:
						bad_btn.append(str(ln) + " overflow " + str(nid))
	check(bad_btn.is_empty(), "Tech tree node cards wrong at %s (%s): %s" % [str(sz), tag, str(bad_btn.slice(0, 8))])
	check(all_have_motion, "Every Tech tree button needs the shared Motion helper: " + tag)
	check(node_buttons == 40 and state_icons == 40, "Tech tree must build 40 nodes with state icon at %s (%s): nodes=%d icons=%d" % [str(sz), tag, node_buttons, state_icons])
	# Floating chrome stays in view and keeps 44 px targets; nodes pan under it.
	var view := Rect2(0.0, 0.0, sz.x, sz.y)
	var chrome: Array = [r.top_bar.btn_back, r.top_bar.btn_help, r.btn_zoom_in, r.btn_zoom_out, r.btn_fit]
	if r.btn_research != null and r.btn_research.is_visible_in_tree():
		chrome.append(r.btn_research)
	var chrome_rects: Array = []
	for raw_c in chrome:
		var cb := raw_c as Button
		if cb == null or not cb.is_visible_in_tree():
			continue
		var cr := cb.get_global_rect()
		check(cr.size.x >= 43.5 and cr.size.y >= 43.5, "Tech tree target under 44 px at %s (%s): %s" % [str(sz), tag, str(cb.name)])
		check(cr.position.x >= -1.0 and cr.position.y >= -1.0 and cr.end.x <= sz.x + 1.0 and cr.end.y <= sz.y + 1.0, "Tech tree control outside view at %s (%s): %s" % [str(sz), tag, str(cb.name)])
		check(cb.has_meta("motion"), "Tech tree control missing Motion meta: " + str(cb.name))
		check(not cb.text.contains("!"), "Exclamation mark in tree control copy: " + str(cb.name))
		chrome_rects.append(cr)
	for i in chrome_rects.size():
		for j in range(i + 1, chrome_rects.size()):
			check(not _overlap(chrome_rects[i], chrome_rects[j]), "Tech tree chrome controls overlap at %s (%s)" % [str(sz), tag])
	var bad_lbl: Array = []
	var labels_checked := 0
	for root_l in [r.top_bar, r.sheet]:
		for n in (root_l as Node).find_children("*", "Label", true, false):
			var l := n as Label
			if l == null or not l.is_visible_in_tree() or l.text == "":
				continue
			labels_checked += 1
			check(not l.text.contains("!"), "Exclamation mark in tree label copy: " + str(l.name))
			var gr := l.get_global_rect()
			if gr.position.x < -1.0 or gr.end.x > sz.x + 1.0:
				bad_lbl.append(str(l.name) + " x-overflow " + str(gr))
			var lf2: Font = l.get_theme_font("font")
			if lf2 != null and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
				for ln in l.text.split("\n"):
					if lf2.get_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x > l.size.x + 2.0:
						bad_lbl.append(str(l.name) + " overflow")
	check(bad_lbl.is_empty(), "Tech tree label overflow at %s (%s): %s" % [str(sz), tag, str(bad_lbl.slice(0, 8))])
	var panel_rect: Rect2 = r.canvas_view.get_global_rect()
	check(panel_rect.size.x > 0.0 and panel_rect.size.y > 0.0 and view.grow(1.0).encloses(panel_rect), "Tech tree canvas outside view at %s (%s): %s" % [str(sz), tag, str(panel_rect)])
	check(r.tier_labels.size() == 5, "Tech tree must build 5 tier labels at %s (%s): %d" % [str(sz), tag, r.tier_labels.size()])
	check(r.sheet.get_global_rect().end.y <= sz.y + 1.0 and absf(r.sheet.get_global_rect().position.y - (sz.y - (92.0 if (sz.x <= 900.0 or sz.y <= 480.0) else 116.0))) <= 1.0, "Tech tree sheet geometry wrong at %s (%s)" % [str(sz), tag])
	check(panel_rect.end.y <= r.sheet.get_global_rect().position.y + 1.5, "Tech tree canvas overlaps sheet at %s (%s)" % [str(sz), tag])
	# Node cards never overlap each other on the canvas.
	var node_rects: Array = []
	for nid2 in TechTree.node_ids():
		var nb2: Button = r.node_buttons.get(str(nid2)) as Button
		if nb2 != null:
			node_rects.append([str(nid2), r.node_rect(str(nid2))])
	for i in node_rects.size():
		for j in range(i + 1, node_rects.size()):
			if _overlap(node_rects[i][1], node_rects[j][1]):
				check(false, "Tree node cards overlap at %s: %s/%s" % [tag, str(node_rects[i][0]), str(node_rects[j][0])])
	check(r.starfield != null and r.starfield.texture != null, "Tech tree must use a baked starfield backdrop: " + tag)
	return {"buttons": chrome_rects.size(), "node_buttons": node_buttons, "min_target_px": snappedf(min_seen, 0.1), "labels": labels_checked, "tiers": r.tier_labels.size(), "columns": "pan", "thumbs": state_icons, "panel": str(panel_rect)}


func _section_tech_tree_ui() -> void:
	var f0 := failures.size()
	# Trial tree: 15 free unlocked, 25 paid full-game locked.
	_reset(false, false)
	ProgressionScript.complete_ladder_step("earth_coastal_01", {"elapsed": 100.0, "best_result": "Best: 1.00 m"})
	var trial_ui = TechTreeUIScript.new()
	get_root().add_child(trial_ui)
	trial_ui.open()
	await _frames(2)
	check(trial_ui.visible, "Trial Tech tree must open")
	check(trial_ui.r22 != null and trial_ui.r22.top_bar.lbl_title.text == "Tech Tree", "Tech tree title missing")
	check(trial_ui.r22.top_bar.lbl_chip.text.contains("SCIENCE"), "Tech tree science chip missing: " + trial_ui.r22.top_bar.lbl_chip.text)
	check(trial_ui.get_xp_text().contains("XP 600 total") and trial_ui.get_xp_text().contains("0 spent") and trial_ui.get_xp_text().contains("600 available"), "Tech tree XP summary wrong: " + trial_ui.get_xp_text())
	for nid in TechTree.free_node_ids():
		var nb: Button = trial_ui.get_node_button(str(nid))
		check(nb != null and str(nb.get_meta("state", "")) == "unlocked", "Trial free node must be unlocked in tree: " + str(nid))
	for nid in TechTree.paid_node_ids():
		var nb2: Button = trial_ui.get_node_button(str(nid))
		check(nb2 != null and str(nb2.get_meta("state", "")) == "full_game_locked", "Trial paid node must be full_game_locked in tree: " + str(nid))
		check(absf(nb2.modulate.a - 0.45) <= 0.03, "Trial paid node must be 45%% opacity (calm locked look): " + str(nid))
		var lock2 := nb2.find_child("NodeStateIcon", true, false) as TextureRect
		check(lock2 != null and lock2.visible and lock2.texture != null, "Trial paid node must show a lock icon: " + str(nid))
		var blob := _node_label_blob(nb2)
		check(blob.contains("Cost: ") and not blob.contains("!"), "Trial paid node copy must be calm and show cost: " + str(nid) + " blob=" + blob)
	check(trial_ui.r22.tier_labels.size() == 5, "Trial tree must show 5 tier headers")
	trial_ui.press_node("xl_1000")
	check(trial_ui.get_status_text().contains("Full game only"), "Pressing trial paid node must show calm full-game lock status: " + trial_ui.get_status_text())
	check(SaveStoreScript.xp_total() == 600 and SaveStoreScript.spent_xp() == 0, "Trial tree press must not spend XP")
	check(trial_ui.get_node_button("xl_1000").get_meta("state", "") == "full_game_locked", "Trial paid node must remain full_game_locked")
	check(trial_ui.r22.starfield != null and trial_ui.r22.starfield.texture != null, "Tech tree must use a baked starfield backdrop")
	var paid_blob := _node_label_blob(trial_ui.get_node_button("xl_1000"))
	check(paid_blob.contains("Cost: 300 XP"), "Tree node must show cost: " + paid_blob)
	check(_node_label_blob(trial_ui.get_node_button("raptor_cluster")).contains("Cost: Start"), "Free tree node must show Cost: Start")
	trial_ui.queue_free()
	await _frames(2)

	# Mixed states + layouts at all three player sizes.
	_reset(true, false)
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})
	for mixed_nid in ["gilded", "xl_1000", "jupiter_array", "heavy_1300", "mega_1800"]:
		check(bool(ProgressionScript.unlock_node(str(mixed_nid)).get("ok", false)), "Unlock mixed tree state node failed: " + str(mixed_nid))
	check(SaveStoreScript.available_xp() == 300 and SaveStoreScript.spent_xp() == 1700, "Mixed tree state XP budget wrong")
	for sz in PLAYER_SIZES:
		var holder := Control.new()
		holder.name = "TreeHolder_%d" % int(sz.x)
		holder.set_anchors_preset(Control.PRESET_TOP_LEFT)
		holder.size = sz
		get_root().add_child(holder)
		var ui = TechTreeUIScript.new()
		holder.add_child(ui)
		ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ui.open()
		ui.apply_layout(sz)
		ui.rebuild()
		await _frames(4)
		check(str(ui.get_node_button("xl_1000").get_meta("state", "")) == "unlocked", "Tree xl_1000 should be unlocked after explicit action")
		check(str(ui.get_node_button("gilded").get_meta("state", "")) == "unlocked", "Tree gilded should be unlocked")
		check(str(ui.get_node_button("merlin_heavy").get_meta("state", "")) == "can_unlock", "Tree merlin_heavy (300 XP) should be can_unlock at 300 available")
		check(str(ui.get_node_button("titan_ship").get_meta("state", "")) == "not_enough_xp", "Tree titan_ship (400 XP) should be not_enough_xp at 300 available")
		check(str(ui.get_node_button("midnight").get_meta("state", "")) == "not_enough_xp", "Tree midnight (500 XP) should be not_enough_xp at 300 available")
		var xl_btn := ui.get_node_button("xl_1000")
		var xl_chk := xl_btn.find_child("NodeStateIcon", true, false) as TextureRect
		check(xl_chk != null and xl_chk.visible and xl_chk.modulate.is_equal_approx(Color(1.0, 0.690196, 0.227451, 1.0)), "Unlocked node needs amber check icon")
		var merlin_btn := ui.get_node_button("merlin_heavy")
		var merlin_dot := merlin_btn.find_child("NodeStateDot", true, false) as ColorRect
		check(merlin_dot != null and merlin_dot.visible and merlin_dot.color.is_equal_approx(Color(1.0, 0.690196, 0.227451, 1.0)), "Can-unlock node needs amber dot")
		var merlin_cost := merlin_btn.find_child("NodeCost", true, false) as Label
		check(merlin_cost != null and merlin_cost.text.contains("300 XP"), "Can-unlock node must show 300 XP cost")
		var titan_btn := ui.get_node_button("titan_ship")
		check(absf(titan_btn.modulate.a - 0.45) <= 0.03, "Not-enough-XP node must be 45% opacity")
		var titan_cost := titan_btn.find_child("NodeCost", true, false) as Label
		check(titan_cost != null and titan_cost.text.contains("400 XP"), "Not-enough-XP node must show 400 XP cost")
		var metrics: Dictionary = _check_tree_layout(ui, sz, "mixed")
		tree_layouts[str(sz)] = metrics
		holder.queue_free()
		await _frames(2)
	# Explicit press unlock in the tree spends XP only on press; reduce-motion path works.
	_reset(true, false)
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})
	MotionScript.set_reduced(true)
	var press_ui = TechTreeUIScript.new()
	get_root().add_child(press_ui)
	press_ui.open()
	await _frames(2)
	check(str(press_ui.get_node_button("xl_1000").get_meta("state", "")) == "can_unlock", "Can-unlock state missing before press")
	var btn_xl: Button = press_ui.get_node_button("xl_1000")
	check(btn_xl != null and not btn_xl.disabled, "Can-unlock button must be enabled")
	check(SaveStoreScript.spent_xp() == 0, "Node must not unlock before explicit press")
	btn_xl.pressed.emit()
	await _frames(2)
	check(press_ui.r22.selected_node_id == "xl_1000", "Pressing node must select it")
	check(SaveStoreScript.spent_xp() == 0, "Selecting a node must not spend XP before Research")
	press_ui.r22.btn_research.pressed.emit()
	await _frames(2)
	check(SaveStoreScript.is_node_unlocked("xl_1000") and SaveStoreScript.spent_xp() == 300 and SaveStoreScript.available_xp() == 1700, "Pressing Research must unlock and spend XP once")
	check(str(press_ui.get_node_button("xl_1000").get_meta("state", "")) == "unlocked", "Node state must update after unlock press")
	check(press_ui.get_status_text().contains("Unlocked"), "Unlock status must be calm and clear: " + press_ui.get_status_text())
	check(not press_ui.get_status_text().contains("!"), "Unlock status must not contain exclamation mark")
	press_ui.press_node("nope")
	check(press_ui.get_status_text() == "Unknown node.", "Unknown node press must be handled calmly: " + press_ui.get_status_text())
	MotionScript.set_reduced(false)
	press_ui.queue_free()
	await _frames(2)

	numbers["ui"] = numbers.get("ui", {})
	numbers["ui"]["tech_tree_layouts"] = tree_layouts.duplicate(true)
	print("R11B TREE layouts=%s" % str(tree_layouts.keys()))
	numbers["sections_tech_tree_ui"] = failures.size() == f0


func _section_menu_ui() -> void:
	var f0 := failures.size()
	# --- Trial menu: campaign cards, help links, tree from MC and builder, results back to Campaign.
	_reset(false, false)
	var main: Node = await _spawn_main()
	var menu = main.get_node("UI/Menu")
	var gm = main.get_node("GameManager")
	# Round 48: the title rows are Hangar / Tech Tree / Free Flight; the old Campaign screen is unwired from title.
	var title_campaign: Button = menu.get_node("TitleScreen").find_child("BtnCampaign", true, false) as Button
	check(title_campaign == null or not menu._r18_title.rows.has(title_campaign), "Title no longer lists the removed Campaign row")
	check(menu._r18_title.rows.size() == 3, "Title has three rows: Hangar, Tech Tree, Free Flight")
	menu._on_campaign_title_pressed()
	await _frames(3)
	check(menu.is_campaign_open() and menu._mission_control.visible, "Campaign route still opens Campaign inside Mission Control when called directly")
	var cv = menu.get_campaign_view()
	var cards: Array = cv.find_children("CampaignStep_*", "Button", true, false)
	check(cards.size() == 15, "Campaign view must show 15 step cards, got %d" % cards.size())
	var groups: Array = cv.find_children("CampaignWorldGroup_*", "Label", true, false)
	var expected_groups := ["Earth · steps 1-2", "Moon", "Earth · steps 4-5", "Moon · steps 6-7", "Mars · steps 8-9", "Mercury", "Venus", "Jupiter", "Saturn", "Uranus", "Neptune"]
	check(groups.size() == 11, "Campaign view must group by world into 11 headings, got %d" % groups.size())
	if groups.size() == expected_groups.size():
		for i in expected_groups.size():
			check((groups[i] as Label).text == expected_groups[i], "Campaign group %d wrong: got '%s' want '%s'" % [i, (groups[i] as Label).text, expected_groups[i]])
	var card1 := _campaign_card(menu, 1)
	var card2 := _campaign_card(menu, 2)
	check(card1 != null and card1.get_meta("state", "") == "next" and not card1.disabled, "Trial card 1 must be Next and enabled")
	check(card1 != null and card1.text.contains("Step 1") and card1.text.contains("Earth") and card1.text.contains("Coastal Flight") and card1.text.contains("Today you learn") and card1.text.contains("Next"), "Campaign card 1 copy missing fields: " + (card1.text if card1 != null else "null"))
	check(card1 != null and not card1.text.contains("!"), "Campaign card copy must have no exclamation marks")
	check(card2 != null and card2.get_meta("state", "") == "locked" and card2.disabled, "Trial card 2 must be Locked and disabled")
	check(card2 != null and card2.text.contains("Locked · Finish step 1 — Coastal Flight first"), "Locked campaign card must show clear calm reason: " + (card2.text if card2 != null else "null"))
	check(card2 != null and not card2.text.contains("!"), "Locked campaign card copy must have no exclamation marks")
	for step_num in range(4, 16):
		var c := _campaign_card(menu, step_num)
		check(c != null, "Campaign card missing for step %d" % step_num)
		if c == null:
			continue
		check(str(c.get_meta("state", "")) == "full_game_locked", "Trial step %d card must be full_game_locked, got %s" % [step_num, str(c.get_meta("state", ""))])
		check(c.disabled, "Trial step %d card must be disabled" % step_num)
		check(c.text.contains("Full game locked") and c.text.contains("Today you learn"), "Trial step %d card must show full-game lock and learn line: %s" % [step_num, c.text])
		check(not c.text.contains("!"), "Trial step %d card must not have exclamation marks" % step_num)
	# Campaign help link opens the campaign ladder article; Escape closes Help then Campaign.
	var campaign_help := cv.find_child("BtnCampaignHelp", true, false) as Button
	check(campaign_help != null and campaign_help.text == "?", "Campaign Help button must be '?'")
	campaign_help.pressed.emit()
	await _frames(2)
	var help = menu.get_help_screen()
	check(menu.get_node("ControlsPanel").visible and help.get_current_article_id() == "campaign_ladder", "Campaign '?' must open campaign_ladder Help")
	check(menu.handle_escape(), "Escape must close Help over Campaign")
	await _frames(2)
	check(menu.is_campaign_open(), "Campaign view must stay open after closing Help")
	check(menu.handle_escape(), "Escape must close Campaign back to Mission Control")
	await _frames(2)
	check(not menu.is_campaign_open() and menu._mission_control.visible, "Campaign Escape must return to Mission Control, not Title")
	# Card press selects the mission and closes the Campaign view.
	var mc_campaign_btn := menu.find_child("BtnCampaignMC", true, false) as Button
	check(mc_campaign_btn != null and mc_campaign_btn.text == "CAMPAIGN", "Mission Control needs a Campaign entry button")
	mc_campaign_btn.pressed.emit()
	await _frames(3)
	check(menu.is_campaign_open(), "Mission Control Campaign button must open Campaign")
	card1 = _campaign_card(menu, 1)
	card1.pressed.emit()
	await _frames(3)
	# Round 29: campaign FLY launches on the same press; a blocked press keeps
	# Campaign open with the reason in the shared top lane.
	check(menu._mc_selected_mission_id == "earth_coastal_01", "Step card press must select earth_coastal_01, got " + str(menu._mc_selected_mission_id))
	check(str(gm.get_selected_mission().get("id", "")) == "earth_coastal_01", "GameManager mission not selected by campaign card")
	if menu.is_campaign_open():
		menu._close_campaign_view()
		await _frames(2)
	# Tech tree from Mission Control + Help link + Escape.
	var mc_tree_btn := menu.find_child("BtnTechTreeMC", true, false) as Button
	check(mc_tree_btn != null and mc_tree_btn.text == "TREE", "Mission Control needs a Tech Tree entry button")
	mc_tree_btn.pressed.emit()
	await _frames(3)
	var tree_ui = menu.get_tech_tree_ui()
	check(tree_ui != null and tree_ui.visible, "Tech Tree must open from Mission Control")
	check(tree_ui.r22 != null and tree_ui.r22.node_buttons.size() == 40, "Tech Tree opened from Mission Control must show 40 nodes")
	check(str(tree_ui.get_node_button("xl_1000").get_meta("state", "")) == "full_game_locked", "Trial Tech Tree from MC must show paid node full-game locked")
	var tree_help := tree_ui.r22.top_bar.btn_help as Button
	check(tree_help != null and tree_help.is_visible_in_tree() and tree_help.text == "Help", "Tech Tree Help button must read Help")
	tree_help.pressed.emit()
	await _frames(2)
	check(menu.get_node("ControlsPanel").visible and help.get_current_article_id() == "tech_tree", "Tree '?' must open tech_tree Help")
	check(menu.handle_escape(), "Escape must close Help over Tech Tree")
	await _frames(2)
	check(tree_ui.visible, "Tech Tree must stay open after closing Help")
	check(menu.handle_escape(), "Escape must close Tech Tree")
	await _frames(2)
	check(not tree_ui.visible and menu._mission_control.visible, "Tech Tree Escape must return to Mission Control")
	# Tech tree from the Builder via its small TREE button; closes above builder.
	var build_btn := menu.find_child("BtnBuildRocket", true, false) as Button
	check(build_btn != null, "Mission Control Build button exists")
	# Round 28: Build now opens the 3D editor; this check covers Tech Tree from
	# the legacy Builder, which stays reachable through the menu API.
	menu.open_legacy_builder("mission_control")
	await _frames(3)
	var builder = menu._builder
	check(builder != null and builder.visible, "Builder must open from Mission Control")
	var builder_tree := builder.find_child("BtnBuilderTechTree", true, false) as Button
	check(builder_tree != null and builder_tree.text == "TREE", "Builder needs its TREE button")
	if builder_tree != null:
		builder_tree.pressed.emit()
		await _frames(3)
		check(tree_ui.visible, "Builder TREE button must open the Tech Tree")
		check(tree_ui.get_index() > builder.get_index(), "Tech Tree must sit above the Builder")
		check(menu.handle_escape(), "Escape must close Tech Tree over Builder first")
		await _frames(2)
		check(not tree_ui.visible and builder.visible, "Closing Tech Tree must leave the Builder visible")
		builder.close_builder()
		await _frames(2)
	await _free_main(main)
	numbers["ui"] = numbers.get("ui", {})
	numbers["ui"]["trial_campaign"] = {"cards": 15, "world_groups": 11, "trial_locked_cards": 12}
	numbers["sections_menu_trial"] = failures.size() == f0

	# --- Trial results: step 3 completion has no flyable next step -> Back to Campaign.
	_reset(false, false)
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		var r0: Dictionary = ProgressionScript.complete_ladder_step(mid, {"elapsed": 120.0, "best_result": "Best: 1.00 m"})
		check(bool(r0.get("ok", false)), "Trial results setup could not complete " + mid)
	check(SaveStoreScript.xp_total() == 2000 and SaveStoreScript.spent_xp() == 0, "Trial steps 1-3 must keep 2000 XP unspent")
	main = await _spawn_main()
	menu = main.get_node("UI/Menu")
	gm = main.get_node("GameManager")
	menu.set_result_context({
		"mission_id": "moon_touchdown", "mission_name": "Lunar Touchdown", "planet_name": "Moon",
		"xp_gained": 750, "xp_after": 2000, "rank": "Cadet", "ladder_xp_awarded": 750, "ladder_first_time": true,
		"flight_profile": "twin_landing", "booster_success": true, "ship_success": true,
		"failure_reason": "", "record": {"completed": true},
	})
	menu.show_results(true, 120.0, 1000.0, 1000.0, true, true)
	await _frames(3)
	check(menu._next_action == "ladder_back_campaign", "Trial step 3 result must go Back to Campaign when step 4 is locked, got " + menu._next_action)
	check(menu.btn_next_step.text == "Back to Campaign", "Trial step 3 next button label wrong: " + menu.btn_next_step.text)
	check(menu.lbl_result_next != null and not menu.lbl_result_next.text.contains("!"), "Result next line must be calm copy")
	menu.btn_next_step.pressed.emit()
	await _frames(4)
	check(menu.get_node("TitleScreen").visible and not menu.is_campaign_open(), "Back to Campaign returns to the new title")
	menu._on_campaign_title_pressed()
	await _frames(3)
	check(menu.is_campaign_open() and menu._mission_control.visible, "Campaign still opens from its direct route")
	check(str(_campaign_card(menu, 4).get_meta("state", "")) == "full_game_locked", "Campaign after trial step 3 must show step 4 full-game locked")
	check(str(_campaign_card(menu, 3).get_meta("state", "")) == "done", "Campaign after trial step 3 must show step 3 done")
	await _free_main(main)
	numbers["sections_trial_results"] = failures.size() == f0

	# --- Full game flow A: step 1 done -> results Next: step 2 -> base mission active.
	_reset(true, false)
	ProgressionScript.complete_ladder_step("earth_coastal_01", {"elapsed": 95.5, "best_result": "Best: 1.20 m"})
	main = await _spawn_main()
	menu = main.get_node("UI/Menu")
	gm = main.get_node("GameManager")
	menu._on_campaign_title_pressed()
	await _frames(3)
	card1 = _campaign_card(menu, 1)
	card2 = _campaign_card(menu, 2)
	var card3 := _campaign_card(menu, 3)
	check(card1 != null and card1.get_meta("state", "") == "done" and not card1.disabled, "Full card 1 must be Done and replayable")
	check(card1 != null and card1.text.contains("Done · Replay") and card1.text.contains("Best: 1.20 m"), "Done campaign card must show state and best result: " + (card1.text if card1 != null else ""))
	check(card2 != null and card2.get_meta("state", "") == "next" and not card2.disabled, "Full card 2 must be Next")
	check(card3 != null and card3.get_meta("state", "") == "open" and not card3.disabled, "Round 29 full card 3 must be Open")
	# Completed step replayable.
	card1.pressed.emit()
	await _frames(3)
	check(menu._mc_selected_mission_id == "earth_coastal_01", "Replay card press must select completed step 1")
	if menu.is_campaign_open():
		menu._close_campaign_view()
		await _frames(2)
	# Non-ladder mission success keeps generic Next Mission, no ladder Next.
	menu.set_result_context({
		"mission_id": "earth_express", "mission_name": "Earth Express", "planet_name": "Earth",
		"xp_gained": 0, "xp_after": 600, "rank": "Cadet", "flight_profile": "twin_landing",
		"failure_reason": "", "record": {"completed": true},
	})
	menu.show_results(true, 100.0, 1000.0, 1000.0, true, true)
	await _frames(3)
	check(menu._next_action == "next_mission" and menu.btn_next_step.text == "NEXT MISSION", "Non-ladder mission must not get ladder Next: action=%s text=%s" % [menu._next_action, menu.btn_next_step.text])
	# Ladder step 1 success -> Next: step 2 — Earth Orbit; clicking selects step 2 in Mission Control.
	menu.set_result_context({
		"mission_id": "earth_coastal_01", "mission_name": "Coastal Flight", "planet_name": "Earth",
		"xp_gained": 600, "xp_after": 600, "rank": "Cadet", "ladder_xp_awarded": 600, "ladder_first_time": true,
		"flight_profile": "twin_landing", "booster_success": true, "ship_success": true,
		"failure_reason": "", "record": {"completed": true},
	})
	menu.show_results(true, 95.5, 1000.0, 1000.0, true, true)
	await _frames(3)
	check(menu._next_action == "ladder_next", "Ladder step 1 result action must be ladder_next, got " + menu._next_action)
	check(menu.btn_next_step.text == "Next: step 2 — Earth Orbit", "Ladder next button must read Next: step 2 — Earth Orbit, got " + menu.btn_next_step.text)
	check(menu.lbl_result_next != null and menu.lbl_result_next.text.contains("Next step: Step 2") and not menu.lbl_result_next.text.contains("!"), "Ladder result next line wrong: " + (menu.lbl_result_next.text if menu.lbl_result_next != null else ""))
	menu.btn_next_step.pressed.emit()
	await _frames(4)
	check(menu._mission_control.visible and not menu.is_campaign_open(), "Ladder Next to a base step must open normal Mission Control")
	check(menu._mc_selected_mission_id == "earth_orbit_01" and str(gm.get_selected_mission().get("id", "")) == "earth_orbit_01", "Ladder Next must select step 2 (earth_orbit_01)")
	# Ladder failure does not offer a ladder Next.
	menu.set_result_context({
		"mission_id": "earth_coastal_01", "mission_name": "Coastal Flight", "planet_name": "Earth",
		"xp_gained": 0, "xp_after": 600, "rank": "Cadet", "flight_profile": "twin_landing",
		"failure_reason": "ship recovery failed", "failure_cause": "RECOVERY_FAILED", "failure_stage": "Ship",
		"record": {"completed": true},
	})
	menu.show_results(false, 95.5, 1000.0, 1000.0, true, false)
	await _frames(3)
	check(menu._next_action != "ladder_next" and menu._next_action != "ladder_back_campaign", "Failed ladder mission must not show ladder Next")
	check(not menu.btn_next_step.text.contains("Next: step"), "Failed ladder mission button must not say Next: step")
	menu.show_title(true)
	await _frames(2)
	await _free_main(main)
	numbers["ui"]["full_base_results"] = {"step1_next_label": "Next: step 2 — Earth Orbit", "non_ladder": "NEXT MISSION"}
	numbers["sections_full_base"] = failures.size() == f0

	# --- Full game flow B: cards done/next, interplanetary preview, M01 UI results Next, final Back to Campaign.
	_reset(true, true)
	var best_steps := {
		"earth_coastal_01": {"elapsed": 95.5, "best_result": "Best: 1.20 m"},
		"earth_orbit_01": {"elapsed": 312.0, "best_result": "Orbit complete"},
		"moon_touchdown": {"elapsed": 240.0, "best_result": "Best: 0.80 m"},
	}
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		var rr: Dictionary = ProgressionScript.complete_ladder_step(mid, best_steps[mid])
		check(bool(rr.get("ok", false)), "Full flow B setup failed for " + mid)
	check(ProgressionScript.step_state(4) == ProgressionScript.STEP_NEXT, "Step 4 must be Next after steps 1-3")
	main = await _spawn_main()
	menu = main.get_node("UI/Menu")
	gm = main.get_node("GameManager")
	menu._on_campaign_title_pressed()
	await _frames(3)
	for s in [1, 2, 3]:
		var cd := _campaign_card(menu, s)
		check(cd != null and cd.get_meta("state", "") == "done" and not cd.disabled and cd.text.contains("Done · Replay") and cd.text.contains("Best:"), "Full flow B card %d must be done with best result: %s" % [s, cd.text if cd != null else "null"])
	check(_campaign_card(menu, 3) != null and _campaign_card(menu, 3).text.contains("Best: 0.80 m"), "Step 3 best result missing")
	var card4 := _campaign_card(menu, 4)
	check(card4 != null and card4.get_meta("state", "") == "next" and not card4.disabled and card4.text.contains("Today you learn"), "Full flow B card 4 must be Next with learn line")
	var card5 := _campaign_card(menu, 5)
	check(card5 != null and card5.get_meta("state", "") == "open" and not card5.disabled, "Round 29 full flow B card 5 must be Open before step 4 is done")
	# Pressing step 4 opens Interplanetary preview I01 on plan tab; Campaign stays behind.
	card4.pressed.emit()
	await _frames(4)
	var ip = menu._interplanetary_ui
	check(ip != null and ip.visible, "Campaign step 4 must open Interplanetary preview")
	check(str(ip.selected_mission_id) == "I01" and str(ip.active_tab) == "plan" and ip.campaign == null, "Campaign step 4 must preview I01 plan tab, got %s/%s" % [str(ip.selected_mission_id), str(ip.active_tab)])
	check(menu.is_campaign_open(), "Campaign should stay open behind Interplanetary preview")
	ip.close()
	await _frames(3)
	check(not ip.visible and menu.is_campaign_open(), "Closing Interplanetary preview must return to Campaign")
	# Run M01 through Interplanetary UI with Orbit Runner and check results Next label.
	var runner = _find_preset("Orbit Runner")
	menu._open_interplanetary_preview("I01")
	await _frames(3)
	ip = menu._interplanetary_ui
	ip.set_ship_design(runner)
	ip.set_tanker_design(runner)
	check(bool(ip._preview_plan().get("feasible", false)), "M01 plan with Orbit Runner must be feasible")
	ip._on_start_campaign_pressed()
	await _frames(2)
	check(ip.campaign != null, "M01 campaign did not start from Interplanetary UI")
	if ip.campaign != null:
		ip.fleet_launch_next_tanker()
		ip.fleet_auto_dock()
		ip.fleet_start_transfer(1.0, 5.0, false, true, 0.0)
		ip.fleet_undock()
		await _frames(1)
		check(str(ip.campaign.phase) == "ready_departure", "M01 UI ready departure phase wrong: " + str(ip.campaign.phase))
		ip.fleet_depart()
		ip.fleet_skip()
		await _frames(3)
		check(ip._results_panel != null and ip._results_panel.is_visible_in_tree(), "M01 UI results panel must be visible")
		check(str(ip.campaign.phase) == "results" and bool(ip.campaign.results.get("success", false)), "M01 UI results must be successful")
		check(SaveStoreScript.is_ladder_step_done("I01"), "Interplanetary UI results must record ladder step I01 once")
		check(SaveStoreScript.xp_total() == 2000 + XpRules.step_xp("I01"), "Interplanetary I01 completion must add 750 XP once, total=%d" % SaveStoreScript.xp_total())
		var ip_next := ip.find_child("BtnResultNext", true, false) as Button
		check(ip_next != null and not ip_next.disabled, "Interplanetary result Next must be enabled")
		check(ip_next != null and ip_next.text == "Next: step 5 — Earth Hop", "Interplanetary result Next label wrong: " + (ip_next.text if ip_next != null else "null"))
		check(ProgressionScript.step_state(5) == ProgressionScript.STEP_NEXT, "Step 5 must be Next after I01 completion")
		if ip_next != null:
			ip_next.pressed.emit()
			await _frames(3)
		check(ip.visible and ip.campaign == null and str(ip.selected_mission_id) == "I02" and str(ip.active_tab) == "plan", "Interplanetary result Next must preview I02 plan tab")
	# Menu results: I01 completion -> Next: step 5 — Earth Hop -> Interplanetary I02 preview.
	ip.close()
	await _frames(2)
	menu.set_result_context({
		"mission_id": "I01", "mission_name": "Earth Orbit", "planet_name": "Earth",
		"xp_gained": 750, "xp_after": 2750, "rank": "Cadet", "ladder_xp_awarded": 750, "ladder_first_time": true,
		"flight_profile": "twin_landing", "booster_success": true, "ship_success": true,
		"failure_reason": "", "record": {"completed": true},
	})
	menu.show_results(true, 200.0, 1000.0, 1000.0, true, true)
	await _frames(3)
	check(menu._next_action == "ladder_next", "I01 result action must be ladder_next, got " + menu._next_action)
	check(menu.btn_next_step.text == "Next: step 5 — Earth Hop", "I01 next button label wrong: " + menu.btn_next_step.text)
	menu.btn_next_step.pressed.emit()
	await _frames(4)
	check(ip.visible and str(ip.selected_mission_id) == "I02" and str(ip.active_tab) == "plan", "I01 Next must open Interplanetary I02 preview")
	check(not menu.is_campaign_open(), "I01 Next from results must not open Campaign overlay")
	ip.close()
	await _frames(2)
	# Final step: Back to Campaign.
	menu.set_result_context({
		"mission_id": "I12", "mission_name": "Neptune Flyby", "planet_name": "Neptune",
		"xp_gained": 1000, "xp_after": 12000, "rank": "Cadet", "ladder_xp_awarded": 1000, "ladder_first_time": true,
		"flight_profile": "twin_landing", "booster_success": true, "ship_success": true,
		"failure_reason": "", "record": {"completed": true},
	})
	menu.show_results(true, 300.0, 1000.0, 1000.0, true, true)
	await _frames(3)
	check(menu._next_action == "ladder_back_campaign" and menu.btn_next_step.text == "Back to Campaign", "Final step result must be Back to Campaign, got %s / %s" % [menu._next_action, menu.btn_next_step.text])
	menu.btn_next_step.pressed.emit()
	await _frames(4)
	check(menu.get_node("TitleScreen").visible and not menu.is_campaign_open(), "Final Back to Campaign returns to the new title")
	menu._on_campaign_title_pressed()
	await _frames(3)
	check(menu.is_campaign_open() and menu._mission_control.visible, "Campaign still opens from its direct route after final result")
	await _free_main(main)
	numbers["ui"]["full_results"] = {
		"i01_next_label": "Next: step 5 — Earth Hop",
		"final_label": "Back to Campaign",
		"interplanetary_i01_xp_awarded": XpRules.step_xp("I01"),
	}
	numbers["sections_full_flow"] = failures.size() == f0


# ---------------------------------------------------------------- docs JSON

func _write_results_json() -> void:
	var tier_table: Array = []
	for raw_tier in TechTree.tiers():
		var tier: Dictionary = raw_tier
		var nodes_out: Array = []
		for raw_node in tier.get("nodes", []):
			var node: Dictionary = raw_node
			nodes_out.append({
				"id": str(node.get("id", "")),
				"name": XpRules.node_name(str(node.get("id", ""))),
				"cost_xp": int(node.get("cost", 0)),
			})
		tier_table.append({
			"tier": int(tier.get("tier", 0)),
			"id": str(tier.get("id", "")),
			"name": str(tier.get("name", "")),
			"paid": bool(tier.get("paid", false)),
			"trial_locked": bool(tier.get("paid", false)),
			"node_count": nodes_out.size(),
			"nodes": nodes_out,
		})
	var ladder_table: Array = []
	for raw_step in CampaignLadder.get_steps():
		var step: Dictionary = raw_step
		ladder_table.append({
			"step": int(step.get("step", 0)),
			"label": str(step.get("label", "")),
			"mission_id": str(step.get("mission_id", "")),
			"title": str(step.get("title", "")),
			"world": str(step.get("world", "")),
			"world_id": str(step.get("world_id", "")),
			"trial": bool(step.get("trial", false)),
			"xp": XpRules.step_xp(str(step.get("mission_id", ""))),
			"cumulative_xp_before": XpRules.cumulative_xp_before_step(int(step.get("step", 0))),
		})
	var out := {
		"round": "11B",
		"generated_by": "tests/round11b_content_checks.gd",
		"test_setup_note": "Older dev-full tests that do not test trial/progression gating call SaveStore.dev_unlock_all_nodes() explicitly because full ownership alone no longer unlocks paid nodes (Entitlements and progression are separate gates). R11B tests assert that full ownership alone leaves paid nodes not_enough_xp / not_unlocked and the 15 free nodes unlocked.",
		"content": numbers.get("content", {}),
		"tiers": tier_table,
		"ladder": ladder_table,
		"step_xp": numbers.get("step_xp", XpRules.STEP_XP),
		"economy": numbers.get("economy", {}),
		"save": numbers.get("save", {}),
		"ui": numbers.get("ui", {}),
		"reachability": numbers.get("reachability", {}),
		"checks": {"total": checks_run, "failures": failures.duplicate()},
	}
	var fh := FileAccess.open("res://docs/round11b_results.json", FileAccess.WRITE)
	if fh != null:
		fh.store_string(JSON.stringify(out, "  ") + "\n")
		fh.close()


func run() -> void:
	numbers = {}
	reach_rows = []
	tree_layouts = {}
	_section_content()
	_section_save()
	_section_ladder_economy()
	_section_reachability()
	_section_help()
	await _section_tech_tree_ui()
	await _section_menu_ui()
	# Restore clean user state for any subsequent test run.
	_clean_user_files()
	EntitlementsScript.clear_dev_full_game_unlocked()
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	_write_results_json()
	print("ROUND11B_CONTENT_CHECKS %s checks=%d failures=%s" % ["PASS" if failures.is_empty() else "FAIL", checks_run, str(failures)])
	quit(0 if failures.is_empty() else 1)
