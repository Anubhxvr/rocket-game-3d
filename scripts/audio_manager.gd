class_name AudioManager
extends Node
## Round 4 event-driven audio autoload (project.godot autoload "Audio").
## One table maps event names to streams, bus, base dB, pitch range, max voices
## and cooldown. Gameplay code never calls AudioStreamPlayer directly; it calls
## play_event(), play_voice(), play_voice_once() and update_engine().
## Buses (res://default_bus_layout.tres): Master (HardLimiter last) with child
## buses Music, SFX, Engine, UI, Voice; every child sends to Master.

static var instance: AudioManager = null

## Round 53: engine rig and atmosphere scripts compile only when audio needs them.
const ENGINE_RIG_SCENE_PATH := "res://scenes/engine_rig.tscn"
const ATMOSPHERE_SCRIPT_PATH := "res://scripts/atmosphere.gd"
const PLANET_CATALOG_SCRIPT_PATH := "res://scripts/planet_catalog.gd"

# Bus graph, start trims and pause / duck offsets.
const BUS_NAMES: Array[String] = ["Master", "Music", "SFX", "Engine", "UI", "Voice"]
const CHILD_BUSES: Array[String] = ["Music", "SFX", "Engine", "UI", "Voice"]
const BASE_TRIMS := {"Master": 0.0, "Music": -9.0, "Engine": -3.0, "SFX": -3.0, "UI": -8.0, "Voice": -2.0}
const PAUSE_OFFSETS := {"Music": -6.0, "Engine": -80.0, "SFX": -80.0, "UI": 0.0, "Voice": -80.0}
const SILENCE_DB := -80.0
const VOICE_DUCK_DB := -3.0
const MUSIC_TO_FLIGHT_S := 1.2
const MUSIC_TO_TITLE_S := 0.8
const MUSIC_FIRST_START_S := 0.4
const SFX_POOL_SIZE := 8
const UI_POOL_SIZE := 4
const ENGINE_FX_POOL_SIZE := 2

const AUDIO_DIR := "res://assets/audio/"

# Event table: name -> streams, bus, base dB, pitch range, max voices, cooldown.
# Rows with kind "loop" are driven by the engine rig (3 PCM layers); rows with
# kind "voice" are serialized through the single Voice player with a caption.
const EVENTS := {
	"ui.tap": {"streams": [AUDIO_DIR + "ui_tap.wav"], "bus": "UI", "base_db": 0.0, "pitch": [0.98, 1.02], "max_voices": 4, "cooldown_ms": 30},
	"ui.toggle": {"streams": [AUDIO_DIR + "ui_toggle.wav"], "bus": "UI", "base_db": 0.0, "pitch": [0.98, 1.02], "max_voices": 4, "cooldown_ms": 30},
	"ui.back": {"streams": [AUDIO_DIR + "ui_back.wav"], "bus": "UI", "base_db": 0.0, "pitch": [0.98, 1.02], "max_voices": 4, "cooldown_ms": 30},
	"ui.deny": {"streams": [AUDIO_DIR + "ui_deny.wav"], "bus": "UI", "base_db": 0.0, "pitch": [0.97, 1.03], "max_voices": 4, "cooldown_ms": 30},
	"warn.new": {"streams": [AUDIO_DIR + "warn_new.wav"], "bus": "UI", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 400},
	"engine.ignite": {"streams": [AUDIO_DIR + "engine_ignite.wav"], "bus": "Engine", "base_db": 0.0, "pitch": [0.98, 1.02], "max_voices": 1, "cooldown_ms": 150},
	"engine.shutdown": {"streams": [AUDIO_DIR + "engine_shutdown.wav"], "bus": "Engine", "base_db": 0.0, "pitch": [0.98, 1.02], "max_voices": 1, "cooldown_ms": 150},
	"engine.loop": {"streams": [AUDIO_DIR + "engine_low.wav", AUDIO_DIR + "engine_mid.wav", AUDIO_DIR + "engine_high.wav"], "bus": "Engine", "base_db": 0.0, "pitch": [0.94, 1.06], "max_voices": 3, "cooldown_ms": 0, "kind": "loop"},
	"cloud.rush": {"streams": [AUDIO_DIR + "cloud_rush.ogg"], "bus": "SFX", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "loop"},
	# Round 17 contact one-shots, all on SFX (UI bus untouched).
	"contact.pad_contact": {"streams": [AUDIO_DIR + "contact_pad.wav"], "bus": "SFX", "base_db": -2.0, "pitch": [0.98, 1.02], "max_voices": 1, "cooldown_ms": 180},
	"contact.touchdown_soft": {"streams": [AUDIO_DIR + "contact_touchdown_soft.wav"], "bus": "SFX", "base_db": -1.0, "pitch": [0.98, 1.02], "max_voices": 1, "cooldown_ms": 160},
	"contact.touchdown_hard": {"streams": [AUDIO_DIR + "contact_touchdown_hard.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.97, 1.03], "max_voices": 1, "cooldown_ms": 160},
	"contact.deck_crash": {"streams": [AUDIO_DIR + "contact_deck_crash.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.97, 1.03], "max_voices": 1, "cooldown_ms": 180},
	"contact.wrong_platform_contact": {"streams": [AUDIO_DIR + "contact_wrong_platform_contact.wav"], "bus": "SFX", "base_db": -1.0, "pitch": [0.97, 1.03], "max_voices": 1, "cooldown_ms": 180},
	"contact.platform_edge_scrape": {"streams": [AUDIO_DIR + "contact_platform_edge_scrape.wav"], "bus": "SFX", "base_db": -1.0, "pitch": [0.97, 1.03], "max_voices": 1, "cooldown_ms": 180},
	"contact.water_splash": {"streams": [AUDIO_DIR + "contact_water_splash.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.98, 1.02], "max_voices": 1, "cooldown_ms": 180},
	"contact.terrain_impact": {"streams": [AUDIO_DIR + "contact_terrain_impact.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.97, 1.03], "max_voices": 1, "cooldown_ms": 180},
	"contact.structure_part_impact": {"streams": [AUDIO_DIR + "contact_structure_part_impact.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.97, 1.03], "max_voices": 1, "cooldown_ms": 180},
	"contact.high_speed_impact": {"streams": [AUDIO_DIR + "contact_high_speed_impact.wav"], "bus": "SFX", "base_db": 1.0, "pitch": [0.95, 1.02], "max_voices": 1, "cooldown_ms": 200},
	"contact.docking_soft": {"streams": [AUDIO_DIR + "contact_docking_soft.wav"], "bus": "SFX", "base_db": -3.0, "pitch": [0.99, 1.01], "max_voices": 1, "cooldown_ms": 160},
	"contact.docking_hard": {"streams": [AUDIO_DIR + "contact_docking_hard.wav"], "bus": "SFX", "base_db": -1.0, "pitch": [0.98, 1.02], "max_voices": 1, "cooldown_ms": 160},
	"rcs.puff": {"streams": [AUDIO_DIR + "rcs_puff.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.97, 1.03], "max_voices": 4, "cooldown_ms": 70},
	# Round 46 wiring: existing assets only; no new streams or buses.
	"hangar.place": {"streams": [AUDIO_DIR + "ui_toggle.wav"], "bus": "SFX", "base_db": -2.0, "pitch": [0.94, 0.98], "max_voices": 1, "cooldown_ms": 80},
	"transfer.pump_start": {"streams": [AUDIO_DIR + "clamps_release.wav"], "bus": "SFX", "base_db": -5.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 120},
	"transfer.pump_stop": {"streams": [AUDIO_DIR + "engine_shutdown.wav"], "bus": "SFX", "base_db": -7.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 120},
	"clamps.release": {"streams": [AUDIO_DIR + "clamps_release.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.98, 1.02], "max_voices": 2, "cooldown_ms": 120},
	"stage.separate": {"streams": [AUDIO_DIR + "stage_separate.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.98, 1.02], "max_voices": 2, "cooldown_ms": 200},
	"legs.deploy": {"streams": [AUDIO_DIR + "legs_deploy.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [0.97, 1.03], "max_voices": 2, "cooldown_ms": 150},
	"touchdown.booster": {"streams": [AUDIO_DIR + "touchdown_booster.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 250},
	"touchdown.ship": {"streams": [AUDIO_DIR + "touchdown_ship.wav"], "bus": "SFX", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 250},
	# Voice callouts: one line at a time, queued max 1 (a new line replaces the queued one).
	"voice.countdown_3": {"streams": [AUDIO_DIR + "voice_countdown_3.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "THREE"},
	"voice.countdown_2": {"streams": [AUDIO_DIR + "voice_countdown_2.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "TWO"},
	"voice.countdown_1": {"streams": [AUDIO_DIR + "voice_countdown_1.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "ONE"},
	"voice.ignition": {"streams": [AUDIO_DIR + "voice_ignition.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "IGNITION"},
	"voice.liftoff": {"streams": [AUDIO_DIR + "voice_liftoff.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "LIFTOFF"},
	"voice.stage_separation": {"streams": [AUDIO_DIR + "voice_stage_separation.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "STAGE SEPARATION"},
	"voice.booster_landed": {"streams": [AUDIO_DIR + "voice_booster_landed.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "BOOSTER LANDED"},
	"voice.ship_landed": {"streams": [AUDIO_DIR + "voice_ship_landed.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "SHIP LANDED"},
	"voice.orbit_reached": {"streams": [AUDIO_DIR + "voice_orbit_reached.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "ORBIT REACHED"},
	"voice.deorbit_burn": {"streams": [AUDIO_DIR + "voice_deorbit_burn.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "DEORBIT BURN"},
	"voice.success": {"streams": [AUDIO_DIR + "voice_success.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "SUCCESS"},
	"voice.failure": {"streams": [AUDIO_DIR + "voice_failure.wav"], "bus": "Voice", "base_db": 0.0, "pitch": [1.0, 1.0], "max_voices": 1, "cooldown_ms": 0, "kind": "voice", "caption": "FAILURE"},
}
const VOICE_ORDER := ["countdown_3", "countdown_2", "countdown_1", "ignition", "liftoff", "stage_separation", "booster_landed", "ship_landed", "orbit_reached", "deorbit_burn", "success", "failure"]
# Voice lines that play at most once per mission (round 5 orbit triggers reuse these).
const VOICE_ONCE := ["orbit_reached", "deorbit_burn"]
const MUSIC_PATHS := {
	"title": AUDIO_DIR + "music_title.ogg",
	"flight": AUDIO_DIR + "music_flight.ogg",
}

# Volume settings (kept as 0..1 fractions; menu_checks and SettingsStore read them).
var master_volume: float = 0.8
var music_volume: float = 0.7
var sfx_volume: float = 0.8
var is_muted: bool = false

# Runtime state.
var _pause_active: bool = false
var _voice_duck_active: bool = false
var _suspended: bool = false
var _sfx_voice_limit: int = 8
var _stream_cache: Dictionary = {}
var _resolved: Dictionary = {}
var _pools: Dictionary = {}
var _pool_event: Dictionary = {}
var _last_played_ms: Dictionary = {}
var _active_slots: Dictionary = {}
var _player_end_ms: Dictionary = {}

# Music.
var _music_players: Dictionary = {}
var _music_gains: Dictionary = {"title": 0.0, "flight": 0.0}
var _music_from: Dictionary = {"title": 0.0, "flight": 0.0}
var _music_target: Dictionary = {"title": 0.0, "flight": 0.0}
var _music_fade_t: float = 0.0
var _music_fade_dur: float = MUSIC_FIRST_START_S
var _music_current: String = ""
var music_scene_requested: String = "title"
var music_load_failed: Array[String] = []

# Web / mobile unlock and visibility.
var web_lock_enabled: bool = false
var web_audio_unlocked: bool = true
var _web_js = null
var _web_vis_cb = null
var _web_unlock_cb = null
var _publish_timer: float = 0.0
var _suspended_music: Array[String] = []
var _suspended_voice: bool = false

# Engine rig.
var _engine_rig: Node = null
var _engine_lowpass: AudioEffectLowPassFilter = null
var _cloud_rush_player: AudioStreamPlayer = null
var _cloud_rush_gain: float = 0.0
var _cloud_lowpass_hz: float = 18000.0
var _boot_loaded: bool = false
var _boot_preparing: bool = false
# Round 46: headless stays silent. Counters prove no player.play() is attempted.
var _headless: bool = false
var _force_silent_for_test: bool = false
var _play_attempts: int = 0
var _voice_end_ms: int = 0
var _suspended_one_shots: int = 0
var _boot_paths: Array[String] = []
var _boot_missing: Array[String] = []

# Voice player and queue (max 1 queued; a new line replaces the queued one).
var _voice_player: AudioStreamPlayer = null
var _voice_current: String = ""
var _voice_queue: String = ""
var _once_played: Dictionary = {}

# Statistics for checks and docs.
var play_counts: Dictionary = {}
var peak_active_voices: Dictionary = {}
var peak_bus_voices: Dictionary = {}
var stolen_voice_count: int = 0
var last_stolen: Dictionary = {}
var _total_played: int = 0
var voice_history: Array[String] = []
var voice_starts: int = 0
var voice_replacements: int = 0
var last_caption: String = ""
var caption_history: Array[String] = []
var caption_signals: int = 0
var event_log: Array = []

signal caption_changed(text: String, duration: float)

func _init() -> void:
	instance = self

func _ready() -> void:
	var t_ready: int = Time.get_ticks_usec()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless" or OS.has_feature("headless")
	_setup_web_flags()
	_connect_web_hooks()
	if not bool(ProjectSettings.get_setting("boot/defer_audio_init", false)):
		ensure_loaded()
	BootTiming.note_autoload("Audio", t_ready, Time.get_ticks_usec())

func _finish_init() -> void:
	if _boot_loaded:
		return
	_headless = DisplayServer.get_name() == "headless" or OS.has_feature("headless")
	_boot_loaded = true
	_load_streams()
	_build_pools()
	_setup_music()
	_setup_engine_rig()
	_setup_cloud_fx()
	_apply_bus_volumes()
	if web_audio_unlocked:
		_start_music_transition("title", true)

## Loads all audio now. Used by the boot screen asynchronously, and by tests /
## direct callers that need audio immediately.
func ensure_loaded() -> void:
	_finish_init()

## Round 14c: staged audio load. Returns real per-stream progress; never blocks
## the main thread on file/import reads.
func boot_prepare_begin() -> int:
	if _boot_loaded or _boot_preparing:
		return OK
	_boot_preparing = true
	_boot_paths = []
	_boot_missing = []
	var seen: Dictionary = {}
	for event_name in EVENTS.keys():
		var row: Dictionary = EVENTS[event_name]
		for path in row.get("streams", []):
			var ps := str(path)
			if not seen.has(ps):
				seen[ps] = true
				if ResourceLoader.exists(ps):
					var err: int = ResourceLoader.load_threaded_request(ps)
					if err == OK:
						_boot_paths.append(ps)
					else:
						_boot_missing.append(ps)
				else:
					_boot_missing.append(ps)
	for scene in MUSIC_PATHS.keys():
		var ms := str(MUSIC_PATHS[scene])
		if ResourceLoader.exists(ms):
			var merr: int = ResourceLoader.load_threaded_request(ms)
			if merr == OK:
				_boot_paths.append(ms)
			else:
				_boot_missing.append(ms)
		else:
			_boot_missing.append(ms)
	return OK

func boot_prepare_status() -> Dictionary:
	if _boot_loaded:
		return {"done": true, "fraction": 1.0, "ok": true, "detail": "ready"}
	if not _boot_preparing:
		return {"done": true, "fraction": 0.0, "ok": false, "detail": "Audio prepare was not started."}
	if _boot_paths.is_empty():
		_boot_preparing = false
		ensure_loaded()
		return {"done": true, "fraction": 1.0, "ok": true, "detail": "no streams"}
	var total: float = 0.0
	var all_done: bool = true
	for path in _boot_paths:
		var prog: Array = [0.0]
		var status: int = ResourceLoader.load_threaded_get_status(path, prog)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			total += 1.0
		elif status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			total += clampf(float(prog[0]), 0.0, 1.0) if prog.size() > 0 else 0.0
			all_done = false
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_boot_preparing = false
			return {"done": true, "fraction": total / float(_boot_paths.size()), "ok": false, "detail": "Failed audio stream: " + path}
		else:
			all_done = false
	var frac: float = total / float(_boot_paths.size())
	if not all_done:
		return {"done": false, "fraction": frac, "ok": true, "detail": "%d/%d streams" % [int(frac * _boot_paths.size()), _boot_paths.size()]}
	for path in _boot_paths:
		var res = ResourceLoader.load_threaded_get(path)
		if res is AudioStream:
			_stream_cache[path] = res
	_boot_preparing = false
	ensure_loaded()
	return {"done": true, "fraction": 1.0, "ok": true, "detail": "%d streams" % _boot_paths.size()}

## Creates the single audio manager when no autoload node exists (headless --script checks).
static func ensure(host: Node) -> AudioManager:
	if instance != null and is_instance_valid(instance):
		instance.ensure_loaded()
		return instance
	var audio := AudioManager.new()
	audio.name = "Audio"
	if host != null and host.is_inside_tree():
		host.get_tree().root.add_child(audio)
	audio.ensure_loaded()
	return instance

func get_event_table() -> Dictionary:
	return EVENTS

func get_event_row(event_name: String) -> Dictionary:
	return EVENTS.get(event_name, {})

func get_resolved_streams(event_name: String) -> Array:
	ensure_loaded()
	return _resolved.get(event_name, [])

## Absolute path of the caption for a voice event (empty for non-voice rows).
func caption_for(event_name: String) -> String:
	return str(EVENTS.get(event_name, {}).get("caption", ""))

func voice_event_name(short_name: String) -> String:
	return short_name if short_name.begins_with("voice.") else "voice." + short_name

# ---------------------------------------------------------------- setup

func _setup_web_flags() -> void:
	web_lock_enabled = OS.has_feature("web")
	web_audio_unlocked = not web_lock_enabled

func _load_streams() -> void:
	for event_name in EVENTS.keys():
		var row: Dictionary = EVENTS[event_name]
		var streams: Array = []
		for path in row.get("streams", []):
			var st := _load_stream(str(path))
			if st != null:
				streams.append(st)
		_resolved[event_name] = streams

func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	if not ResourceLoader.exists(path):
		push_warning("AETHER_AUDIO missing stream: " + path)
		return null
	var res = load(path)
	if res is AudioStream:
		_stream_cache[path] = res
		return res as AudioStream
	push_warning("AETHER_AUDIO failed to load stream: " + path)
	return null

func _make_pool_player(node_name: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus
	p.volume_db = 0.0
	add_child(p)
	return p

func _build_pools() -> void:
	var ui_pool: Array = []
	for i in UI_POOL_SIZE:
		ui_pool.append(_make_pool_player("UiPool%d" % i, "UI"))
	_pools["UI"] = ui_pool
	var sfx_pool: Array = []
	for i in SFX_POOL_SIZE:
		sfx_pool.append(_make_pool_player("SfxPool%d" % i, "SFX"))
	_pools["SFX"] = sfx_pool
	var engine_pool: Array = []
	for i in ENGINE_FX_POOL_SIZE:
		engine_pool.append(_make_pool_player("EngineFxPool%d" % i, "Engine"))
	_pools["Engine"] = engine_pool
	for bus in _pools.keys():
		for p in _pools[bus]:
			_pool_event[p] = ""
	_voice_player = _make_pool_player("VoicePlayer", "Voice")
	_voice_player.finished.connect(_on_voice_finished)

func _setup_music() -> void:
	for scene in ["title", "flight"]:
		var stream := _load_music_stream(str(MUSIC_PATHS[scene]), scene)
		if stream == null:
			_music_players[scene] = null
			continue
		var player := _make_pool_player("Music_" + scene.capitalize(), "Music")
		player.stream = stream
		player.volume_db = SILENCE_DB
		_music_players[scene] = player

func _load_music_stream(path: String, scene: String = "") -> AudioStream:
	if not ResourceLoader.exists(path):
		_log_music_failure(path, scene)
		return null
	var res = load(path)
	if res is AudioStreamOggVorbis:
		var ogg := res as AudioStreamOggVorbis
		ogg.loop = true
		ogg.loop_offset = 0.0
		return ogg
	_log_music_failure(path, scene)
	return null

func _log_music_failure(path: String, scene: String) -> void:
	if scene != "" and not music_load_failed.has(scene):
		music_load_failed.append(scene)
	push_warning("AETHER_AUDIO music load failed (stays silent): " + path)

func _setup_engine_rig() -> void:
	var rig_scene = load(ENGINE_RIG_SCENE_PATH)
	if rig_scene == null:
		return
	var rig = rig_scene.instantiate()
	rig.name = "EngineRig"
	add_child(rig)
	_engine_rig = rig
	if rig.has_method("set_playback_allowed"):
		rig.set_playback_allowed(can_playback())
	if rig.has_signal("ignite"):
		rig.ignite.connect(func() -> void: play_event("engine.ignite"))
	if rig.has_signal("shutdown"):
		rig.shutdown.connect(func() -> void: play_event("engine.shutdown"))

## Round 16: one low-pass on the Engine bus only, plus a dedicated cloud rush
## player on the SFX bus. Uses one of the fixed SFX pool players so the node
## count and 6-bus layout stay unchanged.
func _setup_cloud_fx() -> void:
	var engine_idx := AudioServer.get_bus_index("Engine")
	if engine_idx >= 0:
		for i in AudioServer.get_bus_effect_count(engine_idx):
			var fx = AudioServer.get_bus_effect(engine_idx, i)
			if fx is AudioEffectLowPassFilter:
				_engine_lowpass = fx as AudioEffectLowPassFilter
				break
		if _engine_lowpass == null:
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 18000.0
			lp.resonance = 0.5
			AudioServer.add_bus_effect(engine_idx, lp)
			_engine_lowpass = lp
		_engine_lowpass.cutoff_hz = 18000.0
	var sfx_pool: Array = _pools.get("SFX", [])
	if not sfx_pool.is_empty():
		_cloud_rush_player = sfx_pool[sfx_pool.size() - 1] as AudioStreamPlayer
		if _cloud_rush_player != null:
			_cloud_rush_player.bus = "SFX"
			_cloud_rush_player.volume_db = SILENCE_DB
			var stream := _load_stream(AUDIO_DIR + "cloud_rush.ogg")
			if stream is AudioStreamOggVorbis:
				var ogg := stream as AudioStreamOggVorbis
				ogg.loop = true
				ogg.loop_offset = 0.0
			_cloud_rush_player.stream = stream
			_pool_event[_cloud_rush_player] = ""

## Called by CloudSystem every process frame. Cutoff applies to Engine bus only.
func set_cloud_fx(lowpass_hz: float, rush_gain: float, _tier: int = 2) -> void:
	_cloud_lowpass_hz = clampf(lowpass_hz, 2200.0, 18000.0)
	if _engine_lowpass != null:
		_engine_lowpass.cutoff_hz = _cloud_lowpass_hz
	_cloud_rush_gain = clampf(rush_gain, 0.0, 1.0)
	var p := _cloud_rush_player
	if p == null:
		return
	if _cloud_rush_gain <= 0.0001:
		p.volume_db = SILENCE_DB
		if p.playing:
			p.stop()
	else:
		if p.stream != null:
			if not p.playing and can_playback():
				_play_attempts += 1
				p.play()
			p.volume_db = linear_to_db(_cloud_rush_gain)

func _reset_cloud_fx() -> void:
	_cloud_rush_gain = 0.0
	_cloud_lowpass_hz = 18000.0
	if _cloud_rush_player != null:
		_cloud_rush_player.stop()
		_cloud_rush_player.volume_db = SILENCE_DB
	if _engine_lowpass != null:
		_engine_lowpass.cutoff_hz = 18000.0

func get_engine_lowpass_effect() -> AudioEffectLowPassFilter:
	return _engine_lowpass

func get_cloud_rush_player() -> AudioStreamPlayer:
	return _cloud_rush_player

func get_cloud_rush_gain() -> float:
	return _cloud_rush_gain

func get_cloud_lowpass_hz() -> float:
	return _cloud_lowpass_hz

func _connect_web_hooks() -> void:
	if not OS.has_feature("web"):
		return
	var js = Engine.get_singleton("JavaScriptBridge")
	if js == null:
		return
	_web_js = js
	var window = js.get_interface("window")
	if window == null:
		return
	_web_vis_cb = js.create_callback(_on_web_visibility_js)
	_web_unlock_cb = js.create_callback(_on_web_unlock_js)
	window.__aetherAudioVis = _web_vis_cb
	window.__aetherAudioUnlock = _web_unlock_cb
	js.eval("(function(){ if (window.__aetherAudioHooks) return; window.__aetherAudioHooks = true; document.addEventListener('visibilitychange', function(){ if (window.__aetherAudioVis) window.__aetherAudioVis(document.hidden); }); window.addEventListener('pointerdown', function(){ if (window.__aetherAudioUnlock) window.__aetherAudioUnlock(); }, {passive:true}); window.addEventListener('keydown', function(){ if (window.__aetherAudioUnlock) window.__aetherAudioUnlock(); }); })();", true)
	_publish_web_state()

func _on_web_visibility_js(args: Array) -> void:
	var hidden := bool(args[0]) if args.size() > 0 else false
	set_suspended(hidden)

func _on_web_unlock_js(_args: Array = []) -> void:
	unlock_web_audio()

func _input(event: InputEvent) -> void:
	if web_audio_unlocked:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		unlock_web_audio()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		unlock_web_audio()
	elif event is InputEventKey and (event as InputEventKey).pressed:
		unlock_web_audio()

# ---------------------------------------------------------------- settings / buses

## Applies slider values (0..100 %) mapped to dB with linear_to_db, global mute and the tier voice limit.
## True only when a real audio driver may be asked to play. Headless runs and
## the test stub stay silent: state, counters and captions still update.
func can_playback() -> bool:
	if _headless or _force_silent_for_test:
		return false
	return AudioServer.get_bus_index("Master") >= 0

func get_play_attempts() -> int:
	return _play_attempts

func apply_settings(master_pct: float, music_pct: float, effects_pct: float, muted: bool, tier: int = -1) -> void:
	master_volume = clampf(master_pct / 100.0, 0.0, 1.0)
	music_volume = clampf(music_pct / 100.0, 0.0, 1.0)
	sfx_volume = clampf(effects_pct / 100.0, 0.0, 1.0)
	is_muted = muted
	if tier >= 0:
		# Low may lower SFX voices to 6; UI 4, RCS 4, Voice 1 stay.
		_sfx_voice_limit = 6 if tier == 0 else SFX_POOL_SIZE
	_apply_bus_volumes()

func set_mute(muted: bool) -> void:
	is_muted = muted
	_apply_bus_volumes()

func set_quality_tier(tier: int) -> void:
	_sfx_voice_limit = 6 if tier == 0 else SFX_POOL_SIZE

func get_voice_limit(bus: String) -> int:
	match bus:
		"UI":
			return UI_POOL_SIZE
		"SFX":
			return _sfx_voice_limit
		"Voice":
			return 1
		"Engine":
			return ENGINE_FX_POOL_SIZE
	return 8

func bus_volume_db_for(bus: String) -> float:
	var trim := float(BASE_TRIMS.get(bus, 0.0))
	var lin := 1.0
	if bus == "Master":
		lin = master_volume
	elif bus == "Music":
		lin = music_volume
	else:
		lin = sfx_volume
	var db := trim + (linear_to_db(lin) if lin > 0.0 else SILENCE_DB)
	if bus != "Master":
		if _pause_active:
			db += float(PAUSE_OFFSETS.get(bus, 0.0))
		if _voice_duck_active and (bus == "Music" or bus == "Engine"):
			db += VOICE_DUCK_DB
	return clampf(db, SILENCE_DB, 6.0)

func _apply_bus_volumes() -> void:
	for bus in BUS_NAMES:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		AudioServer.set_bus_volume_db(idx, bus_volume_db_for(bus))
		AudioServer.set_bus_mute(idx, (is_muted or _suspended) if bus == "Master" else false)
	_publish_web_state()

## Stops one-shot pools on the given buses and clears their logical slots.
## Used by Pause and focus loss so no one-shot keeps sounding.
func _stop_oneshot_buses(buses: Array) -> int:
	var stopped := 0
	for event_name in _active_slots.keys():
		var row: Dictionary = EVENTS.get(event_name, {})
		if buses.has(str(row.get("bus", ""))):
			stopped += (_active_slots[event_name] as Array).size()
			_active_slots.erase(event_name)
	for bus in buses:
		for p in _pools.get(bus, []):
			var player := p as AudioStreamPlayer
			if player == null or player == _cloud_rush_player:
				continue
			if player.playing or player.stream_paused:
				player.stop()
			player.stream_paused = false
			_pool_event[player] = ""
			_player_end_ms.erase(player)
	return stopped

func is_voice_duck_active() -> bool:
	return _voice_duck_active

func set_pause_active(paused: bool) -> void:
	if _pause_active == paused:
		return
	_pause_active = paused
	if paused:
		_stop_oneshot_buses(["SFX", "Engine"])
	_apply_bus_volumes()
	if _engine_rig != null:
		_engine_rig.set_paused(paused)
	if _voice_player != null and _voice_player.stream != null:
		if paused and _voice_player.playing and not _voice_player.stream_paused:
			_voice_player.stream_paused = true
		elif not paused and _voice_player.stream_paused and not _suspended_voice:
			_voice_player.stream_paused = false
	_publish_web_state()

func is_pause_active() -> bool:
	return _pause_active

# ---------------------------------------------------------------- events

## Fires a one-shot event by name. Returns true when a voice was started or queued.
## Round 46 refusal beep for a discrete refused or failed action.
func play_refusal(_reason: String = "") -> bool:
	return play_event("ui.deny")

func play_event(event_name: String, opts: Dictionary = {}) -> bool:
	ensure_loaded()
	if not EVENTS.has(event_name):
		push_warning("AETHER_AUDIO unknown event: " + event_name)
		return false
	var row: Dictionary = EVENTS[event_name]
	var kind := str(row.get("kind", "one_shot"))
	if kind == "voice":
		return _play_voice_event(event_name)
	if kind == "loop":
		return false
	var now := int(Time.get_ticks_msec())
	var cooldown := int(row.get("cooldown_ms", 0))
	if cooldown > 0 and _last_played_ms.has(event_name) and now - int(_last_played_ms[event_name]) < cooldown:
		return false
	var bus := str(row.get("bus", "SFX"))
	var max_voices := int(row.get("max_voices", 1))
	if bus == "SFX":
		max_voices = mini(max_voices, _sfx_voice_limit)
	var active: Array = _prune_and_get_active(event_name, now)
	if active.size() >= max_voices:
		return false
	if bus == "SFX" and _count_bus_voices("SFX", now) >= _sfx_voice_limit:
		return false
	var streams: Array = _resolved.get(event_name, [])
	var player := _pick_pool_player(bus, now)
	if player == null:
		return false
	var stream: AudioStream = null
	if not streams.is_empty():
		stream = streams[0] if streams.size() == 1 else streams[randi() % streams.size()]
	var pitch_range: Array = row.get("pitch", [1.0, 1.0])
	var pitch := randf_range(float(pitch_range[0]), float(pitch_range[1]))
	if opts.has("pitch"):
		pitch = float(opts["pitch"])
	player.stream = stream
	player.bus = bus
	player.volume_db = float(row.get("base_db", 0.0))
	player.pitch_scale = clampf(pitch, 0.25, 4.0)
	player.stream_paused = false
	if stream != null:
		if can_playback():
			_play_attempts += 1
			player.play()
		var length_ms := int(ceil(stream.get_length() * 1000.0 / maxf(pitch, 0.01)))
		active.append({"player": player, "end_ms": now + length_ms, "event": event_name})
		_active_slots[event_name] = active
		_pool_event[player] = event_name
		_player_end_ms[player] = now + length_ms
	else:
		active.append({"player": player, "end_ms": now, "event": event_name})
		_active_slots[event_name] = active
	_last_played_ms[event_name] = now
	play_counts[event_name] = int(play_counts.get(event_name, 0)) + 1
	peak_active_voices[event_name] = maxi(int(peak_active_voices.get(event_name, 0)), active.size())
	var live_on_bus := _count_bus_voices(bus, now)
	peak_bus_voices[bus] = maxi(int(peak_bus_voices.get(bus, 0)), live_on_bus)
	_total_played += 1
	event_log.append({"event": event_name, "ms": now, "frame": Engine.get_process_frames()})
	if event_log.size() > 4000:
		event_log.pop_front()
	_publish_web_state()
	return true

func _prune_and_get_active(event_name: String, now: int) -> Array:
	var active: Array = _active_slots.get(event_name, [])
	if not active.is_empty():
		var kept: Array = []
		for slot in active:
			if int(slot.get("end_ms", 0)) > now:
				kept.append(slot)
		active = kept
		_active_slots[event_name] = active
	return active

func _count_bus_voices(bus: String, now: int) -> int:
	var total := 0
	for event_name in _active_slots.keys():
		var row: Dictionary = EVENTS.get(event_name, {})
		if str(row.get("bus", "")) != bus:
			continue
		total += _prune_and_get_active(event_name, now).size()
	return total

func _pick_pool_player(bus: String, now: int) -> AudioStreamPlayer:
	var pool: Array = _pools.get(bus, [])
	if pool.is_empty():
		return null
	# A player is busy while a logical slot still holds it. This stays true in
	# headless runs, where .playing is always false, so the cap is still proven.
	var used: Dictionary = {}
	for event_name in _active_slots.keys():
		var kept: Array = []
		for slot in _active_slots[event_name]:
			if int(slot.get("end_ms", 0)) > now:
				kept.append(slot)
				used[slot.get("player", null)] = true
		_active_slots[event_name] = kept
	for p in pool:
		var player := p as AudioStreamPlayer
		if player == _cloud_rush_player:
			continue
		if not used.has(player):
			return player
	# All players busy: drop the one-shot that finishes first, release its slot.
	var oldest: AudioStreamPlayer = null
	var oldest_end := 0x7FFFFFFF
	for p in pool:
		var player := p as AudioStreamPlayer
		if player == _cloud_rush_player or not used.has(player):
			continue
		var end_ms := int(_player_end_ms.get(player, 0))
		if oldest == null or end_ms < oldest_end:
			oldest_end = end_ms
			oldest = player
	if oldest != null:
		var old_event := str(_pool_event.get(oldest, ""))
		if old_event != "" and _active_slots.has(old_event):
			var kept_slots: Array = []
			for slot in _active_slots[old_event]:
				if slot.get("player", null) != oldest:
					kept_slots.append(slot)
			_active_slots[old_event] = kept_slots
			stolen_voice_count += 1
			last_stolen = {"event": old_event, "bus": bus, "player": str(oldest.name), "frame": Engine.get_process_frames()}
		if oldest.playing:
			oldest.stop()
		oldest.stream_paused = false
	return oldest

## Live logical voices on one bus (or all buses when bus is empty).
func get_live_voice_count(bus: String = "") -> int:
	var now := int(Time.get_ticks_msec())
	if bus == "Voice":
		return 1 if _voice_current != "" else 0
	var total := 0
	for event_name in _active_slots.keys():
		var row: Dictionary = EVENTS.get(event_name, {})
		if bus != "" and str(row.get("bus", "")) != bus:
			continue
		total += _prune_and_get_active(event_name, now).size()
	return total

func get_active_voice_count(event_name: String) -> int:
	return _prune_and_get_active(event_name, int(Time.get_ticks_msec())).size()

func get_total_played() -> int:
	return _total_played

func get_play_count(event_name: String) -> int:
	return int(play_counts.get(event_name, 0))

func pool_player_count(bus: String) -> int:
	if bus == "Voice":
		return 1 if _voice_player != null else 0
	return (_pools.get(bus, []) as Array).size()

# ---------------------------------------------------------------- voice + captions

func play_voice(short_name: String) -> bool:
	ensure_loaded()
	return _play_voice_event(voice_event_name(short_name))

## Voice lines that play at most once per mission (orbit reached, deorbit burn).
func play_voice_once(short_name: String) -> bool:
	var key := short_name.trim_prefix("voice.")
	if _once_played.has(key):
		return false
	_once_played[key] = true
	return play_voice(key)

func notify_voice(short_name: String) -> bool:
	return play_voice(short_name)

func has_played_once(short_name: String) -> bool:
	return _once_played.has(short_name.trim_prefix("voice."))

func _play_voice_event(event_name: String) -> bool:
	if not EVENTS.has(event_name):
		return false
	if _voice_current != "" and _voice_player != null and (_voice_player.playing or _voice_player.stream_paused):
		# One line at a time; a new line replaces the queued one (max 1).
		if _voice_queue != "":
			voice_replacements += 1
		_voice_queue = event_name
		return true
	_start_voice(event_name)
	return true

func _start_voice(event_name: String) -> void:
	var row: Dictionary = EVENTS.get(event_name, {})
	if row.is_empty():
		return
	var caption := str(row.get("caption", ""))
	var streams: Array = _resolved.get(event_name, [])
	var length_s := 1.4
	_voice_current = event_name
	last_caption = caption
	caption_history.append(caption)
	var player := _voice_player
	if player != null and not streams.is_empty():
		var stream := streams[0] as AudioStream
		length_s = stream.get_length()
		player.stream = stream
		player.bus = "Voice"
		player.volume_db = float(row.get("base_db", 0.0))
		player.pitch_scale = 1.0
		player.stream_paused = _pause_active or _suspended
		if can_playback():
			_play_attempts += 1
			player.play()
		_voice_end_ms = int(Time.get_ticks_msec()) + int(ceil(length_s * 1000.0))
	elif player != null:
		# Stream missing: keep the caption, silence the line.
		player.stream = null
	else:
		_voice_current = ""
	voice_history.append(event_name)
	voice_starts += 1
	play_counts[event_name] = int(play_counts.get(event_name, 0)) + 1
	peak_active_voices[event_name] = 1
	_total_played += 1
	event_log.append({"event": event_name, "ms": int(Time.get_ticks_msec()), "caption": caption})
	var duration := maxf(1.6, length_s + 0.5)
	caption_signals += 1
	caption_changed.emit(caption, duration)
	_set_voice_duck(true)
	_publish_web_state()
	if player == null or player.stream == null:
		# No stream: finish immediately on the next frame so the queue still advances.
		call_deferred("_on_voice_finished")

func _on_voice_finished() -> void:
	if _voice_current == "" and _voice_queue == "":
		return
	_voice_current = ""
	_set_voice_duck(false)
	if _voice_queue != "":
		var next := _voice_queue
		_voice_queue = ""
		_start_voice(next)
	_publish_web_state()

func _set_voice_duck(active: bool) -> void:
	if _voice_duck_active == active:
		return
	_voice_duck_active = active
	_apply_bus_volumes()

func is_voice_playing() -> bool:
	return _voice_current != ""

func get_voice_current() -> String:
	return _voice_current

func get_voice_queue() -> String:
	return _voice_queue

# ---------------------------------------------------------------- engine rig

## Reads the existing physics pressure for the active planet row: returns
## pressure(altitude) / surface_pressure in 0..1. Airless worlds return 0.
static var _atmosphere_script = null
static var _planet_catalog_script = null

func engine_pressure_ratio(altitude_m: float) -> float:
	if _atmosphere_script == null:
		_atmosphere_script = load(ATMOSPHERE_SCRIPT_PATH)
	if _planet_catalog_script == null:
		_planet_catalog_script = load(PLANET_CATALOG_SCRIPT_PATH)
	var atmo_script = _atmosphere_script
	var planet_catalog = _planet_catalog_script
	if atmo_script == null or planet_catalog == null:
		return 1.0
	var planet: Dictionary = planet_catalog.get_planet(atmo_script.active_planet_id)
	var surface := float(planet.get("surface_pressure", 0.0))
	if surface <= 0.0:
		return 0.0
	return clampf(atmo_script.get_pressure(altitude_m) / surface, 0.0, 1.0)

## Called by GameManager with the viewed vehicle every physics frame.
func update_engine(vehicle, is_active: bool, paused: bool = false) -> void:
	if _engine_rig == null:
		return
	if paused:
		_engine_rig.set_paused(true)
		return
	_engine_rig.set_paused(false)
	if not is_active or vehicle == null or not is_instance_valid(vehicle):
		_engine_rig.cut()
		return
	var throttle := 0.0
	var ignited: bool = bool(vehicle.get("engine_ignited")) if vehicle.get("engine_ignited") != null else false
	var cur: float = float(vehicle.get("current_throttle")) if vehicle.get("current_throttle") != null else 0.0
	if ignited or cur > 0.005:
		throttle = clampf(cur, 0.0, 1.0)
	var result = vehicle.get("recovery_result")
	if (result != null and str(result) != "") or bool(vehicle.get("is_touchdown")):
		throttle = 0.0
	var alt := float(vehicle.get("altitude_asl")) if vehicle.get("altitude_asl") != null else 0.0
	_engine_rig.set_state(vehicle.get_instance_id(), throttle, engine_pressure_ratio(alt))

func cut_engine() -> void:
	if _engine_rig != null:
		_engine_rig.cut()

func reset_mission_audio() -> void:
	_once_played.clear()
	_voice_queue = ""
	if _voice_player != null and _voice_player.playing:
		_voice_player.stop()
	_voice_current = ""
	_set_voice_duck(false)
	if _engine_rig != null:
		_engine_rig.reset()
	_reset_cloud_fx()

func get_engine_rig() -> Node:
	return _engine_rig

# ---------------------------------------------------------------- music

func set_music_scene(scene: String) -> void:
	ensure_loaded()
	var target := "flight" if scene == "flight" else "title"
	music_scene_requested = target
	if not web_audio_unlocked:
		return
	_start_music_transition(target, false)

func get_music_scene() -> String:
	return _music_current

func get_music_requested_scene() -> String:
	return music_scene_requested

func unlock_web_audio() -> void:
	if web_audio_unlocked:
		return
	web_audio_unlocked = true
	_start_music_transition(music_scene_requested, true)
	_publish_web_state()

func is_web_audio_unlocked() -> bool:
	return web_audio_unlocked

func is_music_playing(scene: String) -> bool:
	if not can_playback():
		return _music_current == scene and not _suspended
	var p = _music_players.get(scene, null)
	return p != null and is_instance_valid(p) and (p as AudioStreamPlayer).playing and not (p as AudioStreamPlayer).stream_paused

func get_music_player(scene: String) -> AudioStreamPlayer:
	var p = _music_players.get(scene, null)
	if p != null and is_instance_valid(p):
		return p as AudioStreamPlayer
	return null

func _start_music_transition(scene: String, first_start: bool) -> void:
	scene = "flight" if scene == "flight" else "title"
	if _music_current == scene:
		return
	var dur := MUSIC_TO_FLIGHT_S if scene == "flight" else MUSIC_TO_TITLE_S
	if first_start or _music_current == "":
		dur = MUSIC_FIRST_START_S
	_music_from = {"title": float(_music_gains.get("title", 0.0)), "flight": float(_music_gains.get("flight", 0.0))}
	_music_target = {"title": 1.0 if scene == "title" else 0.0, "flight": 1.0 if scene == "flight" else 0.0}
	_music_fade_t = 0.0
	_music_fade_dur = dur
	_music_current = scene
	var incoming := get_music_player(scene)
	if incoming != null:
		if not incoming.playing:
			incoming.stream_paused = false
			incoming.volume_db = _gain_to_db(float(_music_from.get(scene, 0.0)))
			if can_playback():
				_play_attempts += 1
				incoming.play()
	_publish_web_state()

func _gain_to_db(gain: float) -> float:
	return SILENCE_DB if gain <= 0.0001 else linear_to_db(gain)

func _apply_music_volumes() -> void:
	for scene in ["title", "flight"]:
		var p := get_music_player(scene)
		if p != null:
			p.volume_db = _gain_to_db(float(_music_gains.get(scene, 0.0)))

func _finish_music_fade() -> void:
	for scene in ["title", "flight"]:
		var p := get_music_player(scene)
		var target := float(_music_target.get(scene, 0.0))
		if p != null and target <= 0.0001:
			p.stop()
			p.stream_paused = false
	_music_gains = _music_target.duplicate()
	_apply_music_volumes()
	_publish_web_state()

func _process(delta: float) -> void:
	if _headless and _voice_current != "" and not _pause_active and not _suspended and _voice_end_ms > 0 and Time.get_ticks_msec() >= _voice_end_ms:
		_voice_end_ms = 0
		_on_voice_finished()
	if _music_fade_t < _music_fade_dur:
		_music_fade_t = minf(_music_fade_dur, _music_fade_t + delta)
		var k := _music_fade_t / maxf(_music_fade_dur, 0.001)
		for scene in ["title", "flight"]:
			_music_gains[scene] = lerpf(float(_music_from.get(scene, 0.0)), float(_music_target.get(scene, 0.0)), k)
		_apply_music_volumes()
		if _music_fade_t >= _music_fade_dur:
			_finish_music_fade()
	if _web_js != null:
		_publish_timer += delta
		if _publish_timer >= 0.25:
			_publish_timer = 0.0
			_publish_web_state()

# ---------------------------------------------------------------- suspend (web tab hide, mobile background)

func set_suspended(suspended: bool) -> void:
	if _suspended == suspended:
		return
	_suspended = suspended
	if suspended:
		# Focus loss / background: stop one-shots and hold music, voice and engine.
		_suspended_one_shots = _stop_oneshot_buses(["UI", "SFX", "Engine"])
		# Remember what was sounding so show/resume restores it without restarting loops.
		_suspended_music.clear()
		for scene in ["title", "flight"]:
			var p := get_music_player(scene)
			if p != null and p.playing and not p.stream_paused:
				_suspended_music.append(scene)
				p.stream_paused = true
		_suspended_voice = _voice_player != null and _voice_player.stream != null and _voice_player.playing and not _voice_player.stream_paused
		if _suspended_voice:
			_voice_player.stream_paused = true
	else:
		for scene in _suspended_music:
			var p := get_music_player(scene)
			if p != null and p.stream_paused:
				p.stream_paused = false
		_suspended_music.clear()
		if _suspended_voice and _voice_player != null and _voice_player.stream_paused and not _pause_active:
			_voice_player.stream_paused = false
		_suspended_voice = false
	if _engine_rig != null:
		_engine_rig.set_suspended(suspended)
	_apply_bus_volumes()
	_publish_web_state()

func is_suspended() -> bool:
	return _suspended

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		set_suspended(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		set_suspended(false)

# ---------------------------------------------------------------- web state for browser checks

func _publish_web_state() -> void:
	if _web_js == null:
		return
	var tp := get_music_player("title")
	var fp := get_music_player("flight")
	var state := {
		"unlocked": web_audio_unlocked,
		"suspended": _suspended,
		"scene": _music_current,
		"titlePlaying": tp != null and tp.playing and not tp.stream_paused,
		"flightPlaying": fp != null and fp.playing and not fp.stream_paused,
		"titlePos": snappedf(tp.get_playback_position(), 0.01) if tp != null and tp.playing else 0.0,
		"flightPos": snappedf(fp.get_playback_position(), 0.01) if fp != null and fp.playing else 0.0,
		"muted": is_muted,
		"master": master_volume,
		"music": music_volume,
		"effects": sfx_volume,
		"masterDb": snappedf(bus_volume_db_for("Master"), 0.01),
		"musicDb": snappedf(bus_volume_db_for("Music"), 0.01),
		"engineDb": snappedf(bus_volume_db_for("Engine"), 0.01),
		"enginePlaying": _engine_rig != null and _engine_rig.playing_count() > 0,
		"voice": _voice_current,
		"caption": last_caption,
		"events": _total_played,
		"voices": voice_starts,
		"musicPlayers": (1 if (tp != null and tp.playing and not tp.stream_paused) else 0) + (1 if (fp != null and fp.playing and not fp.stream_paused) else 0),
		"engineLayers": _engine_rig.playing_count() if _engine_rig != null else 0,
	}
	var json := JSON.stringify(state)
	_web_js.eval("window.__aetherAudioState = %s;" % json, true)

# ---------------------------------------------------------------- test helpers

func _reset_stats() -> void:
	play_counts.clear()
	peak_active_voices.clear()
	peak_bus_voices.clear()
	stolen_voice_count = 0
	last_stolen.clear()
	_total_played = 0
	voice_history.clear()
	voice_starts = 0
	voice_replacements = 0
	last_caption = ""
	caption_history.clear()
	caption_signals = 0
	event_log.clear()
	_active_slots.clear()
	_last_played_ms.clear()

## Test hook: removes one music player to simulate a failed music load.
func _test_drop_music_player(scene: String) -> void:
	var p := get_music_player(scene)
	if p != null:
		p.stop()
		p.queue_free()
	_music_players[scene] = null

func _exit_tree() -> void:
	# Stop every audio node before exit and give the mixer one period to drain.
	for bus in _pools.keys():
		for p in _pools[bus]:
			if p != null and is_instance_valid(p):
				(p as AudioStreamPlayer).stop()
				(p as AudioStreamPlayer).stream = null
	for scene in _music_players.keys():
		var mp = _music_players[scene]
		if mp != null and is_instance_valid(mp):
			(mp as AudioStreamPlayer).stop()
			(mp as AudioStreamPlayer).stream = null
	if _voice_player != null and is_instance_valid(_voice_player):
		_voice_player.stop()
		_voice_player.stream = null
	if _engine_rig != null and is_instance_valid(_engine_rig):
		_engine_rig.reset()
	if _cloud_rush_player != null and is_instance_valid(_cloud_rush_player):
		_cloud_rush_player.stop()
		_cloud_rush_player.stream = null
	OS.delay_msec(100)
	if instance == self:
		instance = null
