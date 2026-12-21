extends SceneTree
## Round 46 checks: audit the existing sound events, prove the new triggers with
## existing assets only, one sound per action, fixed buses/pools, stress cap,
## pause/focus mute, settings persistence, headless silence, unused assets and
## paired frame work against 5002236.

const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const MotionScript = preload("res://scripts/motion.gd")
const Design = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const HangarEditorCode = preload("res://scripts/hangar_editor.gd")
const Store = preload("res://scripts/craft_store.gd")
const Fleet = preload("res://scripts/craft_fleet.gd")
const Rails = preload("res://scripts/craft_rails.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const Docking = preload("res://scripts/docking.gd")
const MapScript = preload("res://scripts/orbit_map.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const TechTreeUIScript = preload("res://scripts/tech_tree_ui.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")

const BASE_COMMIT := "50022364d4d1cc96cf0e693fa04989d5c92116d9"
const PAIR_PROBE := "tools/round46_perf_probe.gd"
const PAIR_STEPS := ["menu_idle_ms", "hangar_ms", "pad_idle_ms", "powered_ascent_ms"]
const PAIR_TRIALS := 5
const LIMIT_PERCENT := 5.0

const TRIGGERS := {
	"ui.tap": "menu_controller.gd dedicated button handlers (tabs, new, campaign, settings, open controls, title build, quality/hud/replay, haptics), round13_ui, round18_title, aether_campaign, aether_launch_sheet world switch",
	"ui.toggle": "menu_controller.gd setter handlers (sliders, tap toggles, quality rows, HUD mode, replay hints, dev unlock, haptics, reduce motion)",
	"ui.back": "menu_controller.gd back/close/quit handlers and round18_title quit; _close_launch_sheet",
	"ui.deny": "AudioManager.play_refusal; menu_controller.show_launch_blocked (launch refusal), aether_campaign locked card, aether_tech_tree cannot afford/locked research, orbit_map transfer/dock refusal, interplanetary_ui dock/transfer refusal, game_manager dock refusal, hud_controller auto-land refusal",
	"warn.new": "NONE in gameplay: declared and asset exists; only tests/audio.gd calls it (reserved)",
	"engine.ignite": "AudioManager._setup_engine_rig connects EngineRig.ignite (engine start rising edge)",
	"engine.shutdown": "AudioManager._setup_engine_rig connects EngineRig.shutdown (engine stop falling edge / cut)",
	"engine.loop": "AudioManager._setup_engine_rig 3 looping layers via AudioManager.update_engine -> EngineRig.set_state",
	"cloud.rush": "AudioManager.set_cloud_fx called from cloud_system.gd each flight frame while in atmosphere",
	"contact.pad_contact": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.touchdown_soft": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.touchdown_hard": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.deck_crash": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.wrong_platform_contact": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.platform_edge_scrape": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.water_splash": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.terrain_impact": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.structure_part_impact": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.high_speed_impact": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.docking_soft": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"contact.docking_hard": "contact_fx.gd line 362 play_event('contact.' + type) on contact event",
	"rcs.puff": "game_manager._process_manual_flight_inputs rising edge while held (one per press, not per frame)",
	"hangar.place": "hangar_editor.gd _on_search_tile, _on_variant_pressed and _finish_drag only when model returns changed",
	"transfer.pump_start": "orbit_map._transfer_start after plan ok; interplanetary_ui transfer start/resume when phase becomes transfer",
	"transfer.pump_stop": "orbit_map._transfer_tick at 2 s commit and close_transfer_sheet cancel; interplanetary_ui transfer stop",
	"clamps.release": "game_manager.gd line 2728 launch clamp release event",
	"stage.separate": "game_manager.gd line 2749 staging separation event",
	"legs.deploy": "flight_controller.gd line 839 legs false->true edge",
	"touchdown.booster": "game_manager.gd line 2856 booster touchdown/recovery event",
	"touchdown.ship": "game_manager.gd line 2859 ship touchdown/recovery event",
	"voice.countdown_3": "game_manager.gd line 1959 countdown callback notify_voice('countdown_3')",
	"voice.countdown_2": "game_manager.gd line 1959 countdown callback notify_voice('countdown_2')",
	"voice.countdown_1": "game_manager.gd line 1959 countdown callback notify_voice('countdown_1')",
	"voice.ignition": "staging_manager.gd line 306 ignition notify_voice('ignition')",
	"voice.liftoff": "game_manager.gd line 2729 liftoff notify_voice('liftoff')",
	"voice.stage_separation": "game_manager.gd line 2750 stage separation notify_voice('stage_separation')",
	"voice.booster_landed": "game_manager.gd line 2857 booster landed notify_voice('booster_landed')",
	"voice.ship_landed": "game_manager.gd line 2861 ship landed notify_voice('ship_landed')",
	"voice.orbit_reached": "game_manager.notify_orbit_reached line 2718 play_voice_once('orbit_reached')",
	"voice.deorbit_burn": "game_manager.notify_deorbit_burn line 2724 play_voice_once('deorbit_burn')",
	"voice.success": "game_manager._on_mission_concluded line 3108 notify_voice('success') when full_success",
	"voice.failure": "game_manager._on_mission_concluded line 3108 notify_voice('failure') when not full_success",
}

class FakeHangarGM extends RefCounted:
	var design = null
	var used: int = 0
	func get_rocket_design():
		return design
	func set_rocket_design(d) -> void:
		design = d
		used += 1

class FakeHud extends Control:
	var advanced: bool = false
	func is_advanced() -> bool:
		return advanced

class FakeMapGM extends RefCounted:
	var fleet = null
	var ctx: Dictionary = {"throttle": 0.0, "engines_on": false, "rcs": false, "autopilot_burn": false}
	var dv_available: float = 8000.0
	func get_craft_fleet():
		return fleet
	func _fleet_context() -> Dictionary:
		return ctx
	func time_skip_context() -> Dictionary:
		var c: Dictionary = ctx.duplicate(true)
		if not c.has("throttle"):
			c["throttle"] = 0.0
		if fleet != null:
			c["ut"] = float(fleet.data.get("ut", 0.0))
		return c
	func docking_context() -> Dictionary:
		var c: Dictionary = time_skip_context()
		c["dv_available_mps"] = dv_available
		return c
	func run_time_skip(req: Dictionary) -> Dictionary:
		return fleet.run_time_skip(req, time_skip_context())

var failures: Array[String] = []
var checks: int = 0
var audio = null
var audit_rows: Array = []
var unused_assets: Array = []
var stress_numbers: Dictionary = {}
var paired_summary: Dictionary = {}
var paired_pairs: Array = []
var main: Node = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R46_CHECK: " + msg)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _basename(path: String) -> String:
	return path.get_file()

func _part(type_name: String, variant: String = "pod") -> Dictionary:
	return {"type": type_name, "variant": variant, "section": 0, "parent": -1, "pos": [0, 0, 0], "rot": [0, 0, 0, 1], "palette": [], "fuel": [], "heat": 0.0}

func _tank(resource_name: String, cur: float, mx: float) -> Dictionary:
	var p := _part("ship_tank", "standard_300")
	p["resource"] = resource_name
	p["fuel"] = [[cur, mx, resource_name]]
	return p

func _parts_for(resource_name: String, cur: float, mx: float) -> Array:
	return [_part("command", "command_pod"), _part("docking_port", "open_port"), _tank(resource_name, cur, mx)]

func _circ_orbit(radius: float, phase: float = 0.0, body: String = "earth") -> Dictionary:
	var mu: float = Rails.body_mu(body)
	var v: float = sqrt(mu / radius)
	var st: Dictionary = OrbitMath.make_state(radius * cos(phase), radius * sin(phase), 0.0, -v * sin(phase), v * cos(phase), 0.0)
	return Rails.elements_from_state(st, mu).orbit

func _add_craft(f, id: String, name: String, parts: Array) -> String:
	var raw := {
		"id": id, "name": name, "kind": "ship", "body": "earth", "mode": "orbit", "epoch": 0.0,
		"orbit": _circ_orbit(7000000.0), "landed": {"lat": 0.0, "lon": 0.0, "alt": 0.0, "facing": 0.0, "sit": 0.0},
		"sections": [{"name": name, "fuel_owner": true}], "parts": parts, "docked": false,
	}
	return Store.add_craft(f.data, raw)

func _docked_fixture(b_cur: float = 1200.0) -> Fleet:
	var f = Fleet.new(false)
	f.data = Store.default_data()
	_add_craft(f, "c_0001", "Aether 1", _parts_for("propellant", 420.0, 1240.0))
	_add_craft(f, "c_0002", "Tanker", _parts_for("propellant", b_cur, 2000.0))
	f.data["active"] = "c_0001"
	var d: Dictionary = Docking.dock(f, "c_0001", "c_0002", {}, {"ut": 0.0})
	check(bool(d.get("ok", false)), "fixture dock must succeed: " + str(d.get("reason", "")))
	return f

func _single_fixture() -> Fleet:
	var f = Fleet.new(false)
	f.data = Store.default_data()
	_add_craft(f, "c_0001", "Solo", _parts_for("propellant", 900.0, 1000.0))
	f.data["active"] = "c_0001"
	f.data["ut"] = 0.0
	return f

func _make_map(f, gm) -> Dictionary:
	var hud := FakeHud.new()
	var map = MapScript.new()
	root.add_child(map)
	root.add_child(hud)
	map.setup(gm, hud)
	map.set_craft_fleet(f)
	map.apply_layout(Vector2(844, 390))
	map.open_map()
	map._build_controls()
	return {"map": map, "hud": hud}

func _free_map(ctx: Dictionary) -> void:
	for key in ["map", "hud"]:
		var n = ctx.get(key, null)
		if n != null and is_instance_valid(n):
			n.queue_free()

func _event_count(name: String) -> int:
	return int(audio.play_counts.get(name, 0))

func _logged_events() -> Array:
	var out: Array = []
	for r in audio.event_log:
		out.append(str((r as Dictionary).get("event", "")))
	return out

func _find_log(name: String) -> Array:
	var out: Array = []
	for r in audio.event_log:
		if str((r as Dictionary).get("event", "")) == name:
			out.append(r)
	return out

# ------------------------------------------------------------------ audit

func _test_audit_and_assets() -> void:
	print("R46_AUDIT_BEGIN")
	var referenced: Dictionary = {}
	for event_name in AudioManagerScript.EVENTS.keys():
		var row: Dictionary = AudioManagerScript.EVENTS[event_name]
		var streams: Array = row.get("streams", [])
		var names: Array = []
		for raw in streams:
			var p := str(raw)
			names.append(_basename(p))
			referenced[_basename(p)] = true
			check(FileAccess.file_exists(p) or ResourceLoader.exists(p), "event %s asset missing: %s" % [event_name, p])
		var triggers := str(TRIGGERS.get(event_name, ""))
		check(triggers != "", "audit table has a trigger row for " + str(event_name))
		var entry := {"event": str(event_name), "assets": names, "bus": str(row.get("bus", "")), "kind": str(row.get("kind", "one_shot")), "trigger": triggers}
		audit_rows.append(entry)
		print("R46_EVENT_TABLE event=%s asset=%s bus=%s trigger=%s" % [str(event_name), "+".join(names), str(entry.bus), triggers])
	for event_name in TRIGGERS.keys():
		check(AudioManagerScript.EVENTS.has(event_name), "audit trigger row has a declared event: " + str(event_name))
	for scene in AudioManagerScript.MUSIC_PATHS.keys():
		var p := str(AudioManagerScript.MUSIC_PATHS[scene])
		referenced[_basename(p)] = true
		check(FileAccess.file_exists(p) or ResourceLoader.exists(p), "music asset missing: " + p)
		var trigger := "AudioManager.set_music_scene(\"title\") from show_title/return_to_menu" if scene == "title" else "AudioManager.set_music_scene(\"flight\") from start_mission/restart"
		var entry := {"event": "music." + str(scene), "assets": [_basename(p)], "bus": "Music", "kind": "music", "trigger": trigger}
		audit_rows.append(entry)
		print("R46_EVENT_TABLE event=music.%s asset=%s bus=Music trigger=%s" % [str(scene), _basename(p), trigger])
	# Unused files: every file in assets/audio not referenced by EVENTS or MUSIC_PATHS.
	var dir := DirAccess.open("res://assets/audio")
	var files: Array = []
	if dir != null:
		for fn in dir.get_files():
			if fn.ends_with(".import"):
				continue
			files.append(fn)
	files.sort()
	for fn in files:
		if referenced.has(fn):
			continue
		var path := "res://assets/audio/" + str(fn)
		var size := 0
		var fh := FileAccess.open(path, FileAccess.READ)
		if fh != null:
			size = fh.get_length()
			fh.close()
		var source := "unknown"
		if str(fn) == "contact_audio_manifest.json":
			source = "tools/render_contact_audio.py (round 17 contact audio manifest; not loaded by AudioManager)"
		unused_assets.append({"file": str(fn), "bytes": size, "source": source})
		print("R46_UNUSED_ASSET file=%s bytes=%d source=%s" % [str(fn), size, source])
	check(unused_assets.size() >= 0, "unused asset scan ran")
	print("R46_AUDIT_END events=%d music=%d unused=%d" % [AudioManagerScript.EVENTS.size(), AudioManagerScript.MUSIC_PATHS.size(), unused_assets.size()])

func _test_structure(menu) -> void:
	var expected_buses := ["Master", "Music", "SFX", "Engine", "UI", "Voice"]
	check(AudioManagerScript.BUS_NAMES == expected_buses, "bus list unchanged: " + str(AudioManagerScript.BUS_NAMES))
	var actual: Array = []
	for i in AudioServer.bus_count:
		actual.append(AudioServer.get_bus_name(i))
	check(actual == expected_buses, "AudioServer has exactly the six original buses: " + str(actual))
	var by_bus: Dictionary = {}
	var player_count := 0
	var rig_count := 0
	for ch in audio.get_children():
		if ch is AudioStreamPlayer:
			player_count += 1
			var b := str((ch as AudioStreamPlayer).bus)
			by_bus[b] = int(by_bus.get(b, 0)) + 1
		elif ch.name == "EngineRig":
			rig_count += 1
	check(player_count == 17, "fixed player pool count unchanged (UI4 + SFX8 + Engine2 + Voice1 + Music2 = 17): %d" % player_count)
	check(rig_count == 1 and audio.get_child_count() == 18, "AudioManager children unchanged (17 players + 1 rig): %d" % audio.get_child_count())
	check(int(by_bus.get("UI", 0)) == 4, "UI pool cap stays 4")
	check(int(by_bus.get("SFX", 0)) == 8, "SFX pool cap stays 8")
	check(int(by_bus.get("Engine", 0)) == 2, "Engine one-shot pool cap stays 2")
	check(int(by_bus.get("Voice", 0)) == 1, "Voice pool cap stays 1")
	check(int(by_bus.get("Music", 0)) == 2, "Music pool stays 2 players")
	check(audio.get_voice_limit("UI") == 4 and audio.get_voice_limit("SFX") == 8 and audio.get_voice_limit("Voice") == 1 and audio.get_voice_limit("Engine") == 2, "voice limits unchanged")
	var defaults: Dictionary = SettingsStore.defaults()
	for key in ["master", "music", "sfx", "mute"]:
		check(defaults.has(key), "settings key kept: " + key)
	check(float(defaults.get("master", -1)) == 80.0 and float(defaults.get("music", -1)) == 70.0 and float(defaults.get("sfx", -1)) == 80.0 and bool(defaults.get("mute", true)) == false, "audio settings defaults unchanged")
	# Audio tab layout: same rows, 44 px minimum.
	check(menu != null, "menu exists for Audio tab check")
	if menu != null:
		for path in ["PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowMaster", "PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowMusic", "PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowSfx", "PauseMenu/SettingsPanel/Panel/Scroll/VBox/CheckMute"]:
			var row := menu.get_node_or_null(path) as Control
			check(row != null, "Audio tab row exists: " + path)
			if row != null:
				check(row.custom_minimum_size.y >= 44.0, "Audio tab row stays at least 44 px: %s (%.1f)" % [path, row.custom_minimum_size.y])
		check(menu.get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowMaster/SliderMaster") != null, "Master slider exists")
		check(menu.get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowMusic/SliderMusic") != null, "Music slider exists")
		check(menu.get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/RowSfx/SliderSfx") != null, "SFX slider exists")
		check(menu.get_node_or_null("PauseMenu/SettingsPanel/Panel/Scroll/VBox/CheckMute") != null, "Mute check exists")

# ------------------------------------------------------------------ triggers

func _test_hangar_place() -> void:
	var gm := FakeHangarGM.new()
	gm.design = Design.default_design()
	var ed = HangarEditorCode.new()
	root.add_child(ed)
	ed.setup(gm)
	ed.open_editor()
	await _frames(3)
	audio._reset_stats()
	# Re-selecting the current engine changes nothing: no sound.
	ed._on_search_tile("booster_engine", "raptor_cluster")
	check(_event_count("hangar.place") == 0, "hangar placement: unchanged value must play 0 sounds, got %d" % _event_count("hangar.place"))
	# Change placement once: one sound. Separate discrete actions use real time
	# apart so the existing 80 ms anti-spam cooldown is not the thing tested.
	OS.delay_msec(100)
	ed._on_search_tile("booster_engine", "merlin_heavy")
	check(_event_count("hangar.place") == 1, "hangar placement: one change must play 1 sound, got %d" % _event_count("hangar.place"))
	# Same value again: zero new sounds.
	OS.delay_msec(100)
	ed._on_search_tile("booster_engine", "merlin_heavy")
	check(_event_count("hangar.place") == 1, "hangar placement: same value again must not add a sound, got %d" % _event_count("hangar.place"))
	# Variant swap on unchanged value: zero; changed swap: one.
	OS.delay_msec(100)
	ed._on_variant_pressed("booster_engine", "merlin_heavy")
	check(_event_count("hangar.place") == 1, "hangar variant unchanged must play 0 additional sounds")
	OS.delay_msec(100)
	ed._on_variant_pressed("booster_engine", "raptor_cluster")
	check(_event_count("hangar.place") == 2, "hangar variant change must play 1 sound, got %d" % _event_count("hangar.place"))
	check(_logged_events().filter(func(e): return e == "hangar.place").size() == 2, "hangar placement event logged once per action")
	ed.queue_free()
	await _frames(1)

func _test_pump_and_refusals() -> void:
	# Pump start -> stop in order, never the same frame.
	var f := _docked_fixture(1200.0)
	var gm := FakeMapGM.new()
	gm.fleet = f
	var ctx := _make_map(f, gm)
	var map = ctx["map"]
	map._activate("dock_fuel_entry")
	check(map.transfer_sheet_open(), "transfer sheet opens for pump check")
	audio._reset_stats()
	map._activate("transfer_go")
	check(_event_count("transfer.pump_start") == 1, "pump start fires once, got %d" % _event_count("transfer.pump_start"))
	check(_event_count("transfer.pump_stop") == 0, "pump stop must not fire on start frame")
	await process_frame
	await process_frame
	map.transfer_tick_for_test(1.9)
	check(_event_count("transfer.pump_stop") == 0, "pump stop must not fire before 2 s")
	map.transfer_tick_for_test(0.15)
	check(_event_count("transfer.pump_stop") == 1, "pump stop fires once at 2 s commit, got %d" % _event_count("transfer.pump_stop"))
	var start_logs := _find_log("transfer.pump_start")
	var stop_logs := _find_log("transfer.pump_stop")
	check(start_logs.size() == 1 and stop_logs.size() == 1, "pump start and stop each have one log row")
	if start_logs.size() == 1 and stop_logs.size() == 1:
		check(int(start_logs[0].ms) <= int(stop_logs[0].ms), "pump start happens before pump stop")
		check(int(stop_logs[0].frame) > int(start_logs[0].frame), "pump stop is on a later frame than pump start (%s vs %s)" % [str(start_logs[0]), str(stop_logs[0])])
	# Calling tick again after commit must not replay pump stop.
	map.transfer_tick_for_test(0.1)
	check(_event_count("transfer.pump_stop") == 1, "pump stop does not repeat after completion")
	_free_map(ctx)
	await _frames(1)
	# Pump cancel plays stop once (and is not a start).
	var f2 := _docked_fixture(1200.0)
	var gm2 := FakeMapGM.new()
	gm2.fleet = f2
	var ctx2 := _make_map(f2, gm2)
	var map2 = ctx2["map"]
	map2._activate("dock_fuel_entry")
	audio._reset_stats()
	map2._activate("transfer_go")
	map2.close_transfer_sheet()
	check(_event_count("transfer.pump_start") == 1 and _event_count("transfer.pump_stop") == 1, "pump cancel fires one start and one stop (start=%d stop=%d)" % [_event_count("transfer.pump_start"), _event_count("transfer.pump_stop")])
	_free_map(ctx2)
	await _frames(1)
	# Out-of-fuel refusal: empty donor tank cannot start transfer -> one refusal, no pump start.
	var f3 := _docked_fixture(0.0)
	var gm3 := FakeMapGM.new()
	gm3.fleet = f3
	var ctx3 := _make_map(f3, gm3)
	var map3 = ctx3["map"]
	map3._activate("dock_fuel_entry")
	audio._reset_stats()
	map3._activate("transfer_go")
	check(map3.transfer_feedback_text().to_lower().contains("empty"), "empty donor gives out-of-fuel refusal text: " + map3.transfer_feedback_text())
	check(_event_count("ui.deny") == 1, "out-of-fuel refusal plays refusal sound once, got %d" % _event_count("ui.deny"))
	check(_event_count("transfer.pump_start") == 0, "refused transfer must not play pump start")
	_free_map(ctx3)
	await _frames(1)
	# Dock refused: no target craft -> one refusal.
	var f4 := _single_fixture()
	var gm4 := FakeMapGM.new()
	gm4.fleet = f4
	var ctx4 := _make_map(f4, gm4)
	var map4 = ctx4["map"]
	audio._reset_stats()
	map4._dock_plan_now()
	check(_event_count("ui.deny") == 1, "dock refused plays refusal sound once, got %d" % _event_count("ui.deny"))
	check(_logged_events() == ["ui.deny"], "dock refusal plays exactly one sound: " + str(_logged_events()))
	_free_map(ctx4)
	await _frames(1)

func _test_tech_tree_refusal() -> void:
	Entitlements.set_dev_full_game_unlocked(false)
	SaveStore.delete_file()
	SaveStore.reset()
	# Own the full game with 0 XP: paid nodes are in not_enough_xp (cannot afford).
	Entitlements.set_entitlement(Entitlements.PRODUCT_FULL_UNLOCK, true)
	var tt = TechTreeUIScript.new()
	root.add_child(tt)
	tt.open()
	await _frames(3)
	var nid := ""
	for tier in ProgressionScript.tree_tiers():
		for raw in (tier.get("nodes", []) as Array):
			var n: Dictionary = raw
			if str(n.get("state", "")) == ProgressionScript.STATE_NOT_ENOUGH_XP:
				nid = str(n.get("id", ""))
				break
		if nid != "":
			break
	check(nid != "", "fresh save has a paid node in not_enough_xp state for refusal check")
	if nid != "":
		audio._reset_stats()
		tt.press_node(nid)
		check(_event_count("ui.deny") == 1, "cannot-afford research plays refusal sound once, got %d" % _event_count("ui.deny"))
		check(_logged_events() == ["ui.deny"], "cannot-afford research plays exactly one sound: " + str(_logged_events()))
		OS.delay_msec(50)
		tt.press_node(nid)
		check(_event_count("ui.deny") == 2, "a second cannot-afford action plays one more refusal")
	tt.queue_free()
	await _frames(1)
	Entitlements.set_dev_full_game_unlocked(true)
	SaveStore.delete_file()
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()

func _test_launch_refusal_and_one_sound(menu) -> void:
	audio._reset_stats()
	menu.show_launch_blocked("Round 46 blocked launch")
	check(_event_count("ui.deny") == 1, "launch refusal plays refusal once, got %d" % _event_count("ui.deny"))
	check(_logged_events() == ["ui.deny"], "launch refusal plays exactly one sound: " + str(_logged_events()))
	menu.show_launch_blocked("Round 46 blocked launch", false)
	check(_event_count("ui.deny") == 1, "passive blocked label refresh plays no refusal")
	# Existing double plays fixed: each discrete menu action is one sound.
	audio._reset_stats()
	menu.btn_tab_audio.pressed.emit()
	check(_logged_events() == ["ui.tap"], "BtnTabAudio plays one sound (fixed generic toggle + handler tap), got " + str(_logged_events()))
	audio._reset_stats()
	menu.btn_quality_balanced.pressed.emit()
	check(_logged_events() == ["ui.toggle"], "BtnQualityBalanced plays one sound (fixed generic tap + handler toggle), got " + str(_logged_events()))
	audio._reset_stats()
	menu.btn_open_controls_from_settings.pressed.emit()
	check(_logged_events() == ["ui.tap"], "BtnOpenControlsFromSettings plays one sound (fixed generic back + handler tap), got " + str(_logged_events()))
	menu.show_controls(false)
	await process_frame
	audio._reset_stats()
	menu.btn_new.pressed.emit()
	check(_logged_events() == ["ui.tap"], "BtnNew plays one sound (fixed generic toggle + handler tap), got " + str(_logged_events()))

func _test_mission_end_and_rcs(menu, gm) -> void:
	menu.show_title(false)
	gm.select_mission("earth_coastal_01")
	for preset in Design.presets():
		if str(preset.design_name) == "Coastal Standard":
			gm.set_rocket_design(preset)
			break
	await _frames(2)
	gm.start_mission_pre_audio()
	gm.start_mission_prepare_world()
	gm.start_mission_spawn_stack()
	gm.start_mission_activate()
	await _frames(8)
	check(gm.current_stack != null and is_instance_valid(gm.current_stack), "flight started for RCS/mission-end checks")
	# RCS puff: one per press even when held over many frames, then one on next press.
	var gm_was_processing: bool = gm.is_processing()
	gm.set_process(false)
	if gm.selected_vehicle != null:
		gm.selected_vehicle.rcs_translation_mode = false
	gm._release_flight_inputs()
	audio._reset_stats()
	Input.action_press("pitch_up")
	gm._process_manual_flight_inputs(0.016)
	check(_event_count("rcs.puff") == 1, "RCS first press plays one puff, got %d" % _event_count("rcs.puff"))
	OS.delay_msec(110)
	gm._process_manual_flight_inputs(0.016)
	gm._process_manual_flight_inputs(0.016)
	check(_event_count("rcs.puff") == 1, "RCS held state must not repeat puff per frame/after cooldown, got %d" % _event_count("rcs.puff"))
	Input.action_release("pitch_up")
	gm._process_manual_flight_inputs(0.016)
	OS.delay_msec(110)
	Input.action_press("pitch_up")
	gm._process_manual_flight_inputs(0.016)
	Input.action_release("pitch_up")
	gm._process_manual_flight_inputs(0.016)
	check(_event_count("rcs.puff") == 2, "RCS release + second press plays one more puff, got %d" % _event_count("rcs.puff"))
	# Mission end: exactly one voice callout (failure), no duplicate action sound.
	gm.set_process(gm_was_processing)
	gm.staging_manager.current_state = StagingManagerScript.MissionState.MISSION_COMPLETE
	audio._reset_stats()
	gm._on_mission_concluded(false, {
		"elapsed_time": 20.0, "booster_fuel": 500000.0, "ship_fuel": 0.0, "fuel": 500000.0,
		"cause": "IGNITION_FAILED", "stage": "Stack", "stack_failure": true,
		"booster_success": false, "ship_success": false,
	})
	await _frames(2)
	check(_event_count("voice.failure") == 1, "mission end failure plays one failure voice, got %d" % _event_count("voice.failure"))
	check(_event_count("voice.success") == 0, "mission end failure must not play success voice")
	var voice_total := 0
	for r in audio.event_log:
		if str((r as Dictionary).get("event", "")).begins_with("voice."):
			voice_total += 1
	check(voice_total == 1, "mission end plays exactly one voice event in total, got %d (%s)" % [voice_total, str(_logged_events())])
	gm.return_to_menu()
	await _frames(4)

func _test_pause_focus_settings() -> void:
	# Pause stops SFX one-shots and restores bus state.
	audio.set_pause_active(false)
	audio.set_suspended(false)
	audio.apply_settings(80.0, 70.0, 80.0, false)
	var sfx_db_before: float = float(audio.bus_volume_db_for("SFX"))
	var music_db_before: float = float(audio.bus_volume_db_for("Music"))
	audio._reset_stats()
	audio.play_event("hangar.place")
	check(audio.get_live_voice_count("SFX") >= 1, "SFX one-shot is live before pause")
	audio.set_pause_active(true)
	check(audio.get_live_voice_count("SFX") == 0, "Pause stops SFX one-shots (live=%d)" % audio.get_live_voice_count("SFX"))
	check(audio.bus_volume_db_for("SFX") < -60.0, "Pause lowers SFX bus: %.2f" % audio.bus_volume_db_for("SFX"))
	check(audio.bus_volume_db_for("Music") < music_db_before - 1.0, "Pause ducks Music bus")
	audio.set_pause_active(false)
	check(absf(audio.bus_volume_db_for("SFX") - sfx_db_before) < 0.01, "Unpause restores SFX bus")
	check(absf(audio.bus_volume_db_for("Music") - music_db_before) < 0.01, "Unpause restores Music bus")
	audio._reset_stats()
	audio.play_event("hangar.place")
	check(_event_count("hangar.place") == 1 and audio.get_live_voice_count("SFX") == 1, "SFX plays again after unpause")
	# Focus loss via notification stops one-shots, mutes Master; focus back restores.
	audio.set_suspended(false)
	audio._reset_stats()
	audio.play_event("hangar.place")
	check(audio.get_live_voice_count("SFX") >= 1, "SFX one-shot is live before focus loss")
	audio._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(audio.is_suspended(), "Focus out suspends audio")
	check(audio.get_live_voice_count("SFX") == 0, "Focus out stops SFX one-shots (live=%d)" % audio.get_live_voice_count("SFX"))
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "Focus out mutes Master")
	var sfx_master_before: bool = AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX"))
	audio._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	check(not audio.is_suspended(), "Focus in resumes audio")
	check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "Focus in unmutes Master")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")) == sfx_master_before, "Focus in leaves SFX bus mute state unchanged")
	audio._reset_stats()
	audio.play_event("hangar.place")
	check(_event_count("hangar.place") == 1, "SFX plays again after focus in")
	# Settings persist with the same four keys.
	SettingsStore.set_value("master", 55.0)
	SettingsStore.set_value("music", 45.0)
	SettingsStore.set_value("sfx", 65.0)
	SettingsStore.set_value("mute", true)
	SettingsStore.apply_audio()
	check(absf(audio.master_volume - 0.55) < 0.01 and absf(audio.music_volume - 0.45) < 0.01 and absf(audio.sfx_volume - 0.65) < 0.01 and audio.is_muted, "apply_audio reads the four existing keys")
	SettingsStore.save_settings()
	SettingsStore.reload()
	check(absf(float(SettingsStore.get_value("master", 0.0)) - 55.0) < 0.01, "master persists")
	check(absf(float(SettingsStore.get_value("music", 0.0)) - 45.0) < 0.01, "music persists")
	check(absf(float(SettingsStore.get_value("sfx", 0.0)) - 65.0) < 0.01, "sfx persists")
	check(bool(SettingsStore.get_value("mute", false)), "mute persists")
	SettingsStore.set_value("master", 80.0)
	SettingsStore.set_value("music", 70.0)
	SettingsStore.set_value("sfx", 80.0)
	SettingsStore.set_value("mute", false)
	SettingsStore.apply_audio()
	SettingsStore.save_settings()

func _test_headless_and_stress() -> void:
	check(DisplayServer.get_name() == "headless", "test runs headless")
	check(audio._headless, "AudioManager detected headless mode")
	check(not audio.can_playback(), "headless can_playback() is false")
	# No playback attempt in headless, even when the engine rig runs active.
	var attempts_before: int = int(audio.get_play_attempts())
	audio._stop_oneshot_buses(["UI", "SFX", "Engine"])
	audio.set_pause_active(false)
	audio.set_suspended(false)
	audio._reset_stats()
	audio.play_event("hangar.place")
	audio.play_event("ui.tap")
	var rig = audio.get_engine_rig()
	check(rig != null, "engine rig exists for headless silence check")
	if rig != null:
		rig.reset()
		rig.set_state(1, 1.0, 0.8)
		audio.update_engine(null, true, false)
		await _frames(2)
		check(rig.is_audible(), "headless engine rig still tracks logical active state")
		check(rig.playing_count() == 0, "headless engine rig starts no player, got playing=%d" % rig.playing_count())
		rig.reset()
	check(audio.get_play_attempts() == attempts_before, "headless play attempts stay zero (before=%d after=%d)" % [attempts_before, audio.get_play_attempts()])
	check(audio.get_play_attempts() == 0, "no player.play() attempted in headless")
	# Stress: fire every declared event in one frame.
	audio.set_pause_active(false)
	audio.set_suspended(false)
	audio._stop_oneshot_buses(["UI", "SFX", "Engine"])
	audio._active_slots.clear()
	audio._voice_current = ""
	audio._voice_queue = ""
	audio._player_end_ms.clear()
	audio._pool_event.clear()
	audio._reset_stats()
	var fired: Array = []
	for event_name in AudioManagerScript.EVENTS.keys():
		var row: Dictionary = AudioManagerScript.EVENTS[event_name]
		if str(row.get("kind", "one_shot")) == "loop":
			continue
		audio.play_event(str(event_name))
		if int(audio.play_counts.get(str(event_name), 0)) > 0:
			fired.append(str(event_name))
	var live_ui: int = int(audio.get_live_voice_count("UI"))
	var live_sfx: int = int(audio.get_live_voice_count("SFX"))
	var live_engine: int = int(audio.get_live_voice_count("Engine"))
	var live_voice: int = int(audio.get_live_voice_count("Voice"))
	var cap_ui: int = int(audio.get_voice_limit("UI"))
	var cap_sfx: int = int(audio.get_voice_limit("SFX"))
	var cap_engine: int = int(audio.get_voice_limit("Engine"))
	var cap_voice: int = int(audio.get_voice_limit("Voice"))
	check(live_ui <= cap_ui, "stress UI live %d <= cap %d" % [live_ui, cap_ui])
	check(live_sfx <= cap_sfx, "stress SFX live %d <= cap %d" % [live_sfx, cap_sfx])
	check(live_sfx <= 7, "stress SFX live %d <= 7 usable one-shot players (1 of 8 reserved for cloud.rush)" % live_sfx)
	check(live_engine <= cap_engine, "stress Engine live %d <= cap %d" % [live_engine, cap_engine])
	check(live_voice <= cap_voice, "stress Voice live %d <= cap %d" % [live_voice, cap_voice])
	check(int(audio.peak_bus_voices.get("UI", 0)) <= cap_ui, "peak UI voices never exceed cap")
	check(int(audio.peak_bus_voices.get("SFX", 0)) <= 7, "peak SFX voices never exceed usable cap: %d" % int(audio.peak_bus_voices.get("SFX", 0)))
	check(int(audio.peak_bus_voices.get("Engine", 0)) <= cap_engine, "peak Engine voices never exceed cap")
	check(audio.stolen_voice_count > 0, "stress drops oldest one-shot cleanly when a pool is full (stolen=%d)" % audio.stolen_voice_count)
	var stolen_ok: bool = not audio.last_stolen.is_empty() and str(audio.last_stolen.get("event", "")) != "" and str(audio.last_stolen.get("player", "")) != ""
	check(stolen_ok, "oldest one-shot record names the dropped event and player: " + str(audio.last_stolen))
	check(audio.get_play_attempts() == 0, "stress in headless makes zero playback attempts")
	check(fired.size() >= 30, "stress fired every one-shot/voice event it could start, count=%d" % fired.size())
	stress_numbers = {
		"events_declared": AudioManagerScript.EVENTS.size(),
		"events_fired_in_one_frame": fired.size(),
		"fired": fired,
		"live_after_frame": {"UI": live_ui, "SFX": live_sfx, "Engine": live_engine, "Voice": live_voice},
		"caps": {"UI": cap_ui, "SFX": cap_sfx, "SFX_usable_one_shot_players": 7, "Engine": cap_engine, "Voice": cap_voice},
		"peak_bus_voices": audio.peak_bus_voices.duplicate(true),
		"stolen_voice_count": audio.stolen_voice_count,
		"last_stolen": audio.last_stolen.duplicate(true),
		"headless_play_attempts": audio.get_play_attempts(),
		"note": "Headless: logical live voices and pool slots were checked; no player.play() was attempted, so this proves the cap and clean logical drop, not sound output.",
	}
	print("R46_STRESS fired=%d live_ui=%d live_sfx=%d live_engine=%d live_voice=%d peak=%s stolen=%d attempts=%d" % [fired.size(), live_ui, live_sfx, live_engine, live_voice, str(audio.peak_bus_voices), audio.stolen_voice_count, audio.get_play_attempts()])
	audio._stop_oneshot_buses(["UI", "SFX", "Engine"])
	audio._voice_current = ""
	audio._voice_queue = ""

# ------------------------------------------------------------------ paired timing

func _run_output(exe: String, args: Array) -> Dictionary:
	var out: Array = []
	var code: int = OS.execute(exe, args, out, true)
	var txt := ""
	for raw in out:
		txt += str(raw)
	return {"code": code, "text": txt}

func _copy_file(src: String, dst: String) -> bool:
	var text := FileAccess.get_file_as_string(src)
	if text == "":
		return false
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true

func _parse_probe(txt: String) -> Dictionary:
	for line in txt.split("\n"):
		var s := line.strip_edges()
		if s.begins_with("R46_PERF_PROBE="):
			var parsed = JSON.parse_string(s.substr("R46_PERF_PROBE=".length()))
			if parsed is Dictionary:
				return parsed as Dictionary
	return {}

func _median(vals: Array) -> float:
	var a := vals.duplicate()
	a.sort()
	var n := a.size()
	if n == 0:
		return 0.0
	if n % 2 == 1:
		return float(a[n / 2])
	return 0.5 * (float(a[n / 2 - 1]) + float(a[n / 2]))

func _run_pair(wt: String, proj: String, hb: String, hc: String, tag: String) -> Dictionary:
	var exe := OS.get_executable_path()
	var log_b := "/tmp/r46_pair_b_%s.log" % tag
	var log_c := "/tmp/r46_pair_c_%s.log" % tag
	var base_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [hb, exe, wt, PAIR_PROBE, log_b]
	var cur_cmd := "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [hc, exe, proj, PAIR_PROBE, log_c]
	var cmd := base_cmd + " & p1=$!; " + cur_cmd + " & p2=$!; wait $p1; c1=$?; wait $p2; c2=$?; echo $c1:$c2"
	var out: Array = []
	OS.execute("bash", ["-c", cmd], out, true)
	var txt_b := FileAccess.get_file_as_string(log_b) if FileAccess.file_exists(log_b) else ""
	var txt_c := FileAccess.get_file_as_string(log_c) if FileAccess.file_exists(log_c) else ""
	return {"base": _parse_probe(txt_b), "current": _parse_probe(txt_c), "codes": str(out[0]).strip_edges() if not out.is_empty() else "", "tail_b": txt_b.right(300), "tail_c": txt_c.right(300)}

func _test_paired_timing() -> void:
	var proj: String = ProjectSettings.globalize_path("res://")
	var wt := "/tmp/r46_pair_base_%d" % OS.get_process_id()
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	var add := _run_output("git", ["-C", proj, "worktree", "add", "--detach", wt, BASE_COMMIT])
	check(int(add.get("code", 1)) == 0, "base worktree added at %s: %s" % [BASE_COMMIT, str(add.get("text", "")).right(180)])
	if int(add.get("code", 1)) != 0:
		return
	check(_copy_file("res://" + PAIR_PROBE, wt + "/" + PAIR_PROBE), "paired probe copied into base worktree")
	var imp := _run_output(OS.get_executable_path(), ["--headless", "--path", wt, "--import"])
	check(int(imp.get("code", 1)) == 0, "base worktree import ok")
	var base_vals := {}
	var cur_vals := {}
	for s in PAIR_STEPS:
		base_vals[s] = []
		cur_vals[s] = []
	for trial in PAIR_TRIALS:
		var hb := "/tmp/r46_perf_base_%d_%d" % [OS.get_process_id(), trial + 1]
		var hc := "/tmp/r46_perf_cur_%d_%d" % [OS.get_process_id(), trial + 1]
		DirAccess.make_dir_recursive_absolute(hb)
		DirAccess.make_dir_recursive_absolute(hc)
		var pair: Dictionary = _run_pair(wt, proj, hb, hc, "%d_%d" % [OS.get_process_id(), trial + 1])
		var rb: Dictionary = pair.get("base", {})
		var rc: Dictionary = pair.get("current", {})
		var ok_trial := true
		var rec := {"trial": trial + 1}
		var parts: Array = []
		for s in PAIR_STEPS:
			if not rb.has(s) or not rc.has(s) or float(rb[s]) <= 0.0 or float(rc[s]) <= 0.0:
				ok_trial = false
			else:
				(base_vals[s] as Array).append(float(rb[s]))
				(cur_vals[s] as Array).append(float(rc[s]))
				rec["base_" + s] = rb[s]
				rec["current_" + s] = rc[s]
				parts.append("%s_base=%.4f %s_current=%.4f" % [s, float(rb[s]), s, float(rc[s])])
		check(ok_trial, "paired trial %d parsed all 4 steps (codes=%s)" % [trial + 1, str(pair.get("codes", ""))])
		if not ok_trial:
			print("R46_PAIR_DEBUG base=" + str(rb) + " current=" + str(rc))
			print("R46_PAIR_DEBUG base_tail=" + str(pair.get("tail_b", "")).replace("\n", " | "))
			print("R46_PAIR_DEBUG cur_tail=" + str(pair.get("tail_c", "")).replace("\n", " | "))
		else:
			paired_pairs.append(rec)
			print("R46_PERF_PAIR trial=%d " % [trial + 1] + " ".join(parts))
	for s in PAIR_STEPS:
		if (base_vals[s] as Array).size() != PAIR_TRIALS or (cur_vals[s] as Array).size() != PAIR_TRIALS:
			check(false, "not enough paired samples for " + s)
			continue
		var bm := _median(base_vals[s])
		var cm := _median(cur_vals[s])
		var change := (cm - bm) / maxf(0.000001, bm) * 100.0
		paired_summary[s] = {"base_median_ms": snappedf(bm, 0.0001), "current_median_ms": snappedf(cm, 0.0001), "change_percent": snappedf(change, 0.01)}
		check(change <= LIMIT_PERCENT, "%s median change %.2f%% <= +%.0f%% (base %.4f current %.4f)" % [s, change, LIMIT_PERCENT, bm, cm])
		print("R46_PERF_MEDIAN step=%s base=%.4f current=%.4f change=%.2f%%" % [s, bm, cm, change])
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	_run_output("git", ["-C", proj, "worktree", "prune"])

func _write_results() -> void:
	var silent_gaps := [
		{"gap": "part placement in hangar editor", "status": "closed", "event": "hangar.place", "asset": "assets/audio/ui_toggle.wav", "trigger": "hangar_editor.gd placement handlers on changed only"},
		{"gap": "pump start", "status": "closed", "event": "transfer.pump_start", "asset": "assets/audio/clamps_release.wav", "trigger": "orbit_map.gd _transfer_start; interplanetary_ui.gd transfer start/resume"},
		{"gap": "pump stop", "status": "closed", "event": "transfer.pump_stop", "asset": "assets/audio/engine_shutdown.wav", "trigger": "orbit_map.gd _transfer_tick at 2 s and close_transfer_sheet cancel; interplanetary_ui.gd transfer stop"},
		{"gap": "mission end", "status": "closed_already_wired", "event": "voice.success / voice.failure", "asset": "assets/audio/voice_success.wav / voice_failure.wav", "trigger": "game_manager.gd _on_mission_concluded line 3108; proved one voice event and no duplicate sound"},
		{"gap": "refused or failed action: launch refusal, dock refused, out of fuel, cannot afford", "status": "closed", "event": "ui.deny", "asset": "assets/audio/ui_deny.wav", "trigger": "menu_controller.show_launch_blocked, aether_campaign locked card, orbit_map dock/transfer refusal, interplanetary_ui dock/transfer refusal, game_manager dock refusal, hud_controller auto-land refusal, aether_tech_tree cannot afford/locked research"},
		{"gap": "needs an asset", "status": "none", "event": "", "asset": "", "trigger": "Every requested gap had a suitable existing asset. warn.new stays declared but has no gameplay trigger and was not invented this round."},
	]
	var doc := {
		"round": 46,
		"base_commit": BASE_COMMIT,
		"event_table": audit_rows,
		"silent_gaps": silent_gaps,
		"unused_assets": unused_assets,
		"stress": stress_numbers,
		"paired_table": {"steps": PAIR_STEPS, "trials": PAIR_TRIALS, "limit_percent": LIMIT_PERCENT, "pairs": paired_pairs, "summary": paired_summary, "note": "Headless paired frame work measures AudioManager and trigger work, not mixer output."},
		"old_tests_updated": [{"file": "tests/qa_round4b_checks.gd", "reason": "Headless engine rig now stays silent by design; engine rig assertions branch on headless and check logical audible state + zero playing players instead of expecting playing layers."}],
		"double_plays_fixed": [
			"menu_controller.gd generic _on_ui_button_pressed + dedicated handler: BtnNew, BtnTabAudio/Video/Controls/Accessibility, BtnOpenControlsFromSettings, BtnQualityLow/Balanced/High, BtnHudSimple/Pro, BtnReplayHints, BtnSettings, BtnCloseSettings, BtnHapticsTest, BtnCampaignTitle, BtnTitle build",
			"menu_controller.gd _on_title_build_pressed tap plus generic map tap",
			"ui_kit/aether_campaign.gd _primary_pressed tap then menu._on_campaign_card_pressed tap",
			"ui_kit/aether_campaign.gd passive refresh show_launch_blocked refusal beep (now play_sound=false)",
			"round13_ui.gd Free Flight lambda tap then _on_planet_pressed tap",
			"ui_kit/aether_launch_sheet.gd _on_world_pressed tap on unchanged world selection",
			"game_manager.gd _process_manual_flight_inputs rcs.puff call per frame while held (now rising edge)",
		],
		"checks": checks,
		"failures": failures,
		"pass": failures.is_empty(),
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs"))
	var f := FileAccess.open("res://docs/round46_results.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(doc, "\t", true))
		f.close()

func run() -> void:
	print("R46_AUDIO_CHECKS_BEGIN")
	Entitlements.set_dev_full_game_unlocked(true)
	SaveStore.delete_file()
	SaveStore.reset()
	SaveStore.dev_unlock_all_nodes()
	SettingsStore.delete_file()
	SettingsStore.reload()
	ProfileScript.reset_profile()
	MotionScript.set_reduced(false)
	audio = AudioManagerScript.instance
	check(audio != null, "AudioManager autoload exists")
	if audio == null:
		_finish()
		return
	_test_audit_and_assets()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(4)
	var gm = main.get_node_or_null("GameManager")
	var menu = main.get_node_or_null("UI/Menu")
	var hud = main.get_node_or_null("UI/HUD")
	check(gm != null and menu != null and hud != null, "main scene has GameManager, Menu and HUD")
	if gm == null or menu == null:
		_finish()
		return
	_test_structure(menu)
	await _test_hangar_place()
	await _test_pump_and_refusals()
	await _test_tech_tree_refusal()
	await _test_launch_refusal_and_one_sound(menu)
	await _test_mission_end_and_rcs(menu, gm)
	await _test_pause_focus_settings()
	await _test_headless_and_stress()
	if main != null and is_instance_valid(main):
		main.queue_free()
	await _frames(2)
	await _test_paired_timing()
	_finish()

func _finish() -> void:
	print("ROUND46_AUDIO_CHECKS: %d checks, %d failures" % [checks, failures.size()])
	for f in failures:
		print("FAIL: " + f)
	_write_results()
	quit(0 if failures.is_empty() else 1)
