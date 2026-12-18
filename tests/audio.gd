extends SceneTree
## Round 4 headless audio checks.
## Fast checks (default): six buses + HardLimiter, event table, no AudioStreamPlayer
## in gameplay scripts, settings save/reload/defaults/corrupt/round-3 file, UI and
## RCS cooldown/voice caps, voice queue + captions + ducking, legs.deploy edge,
## once-only orbit/deorbit callouts, results wait for mission conclusion, source
## WAV seams/DC/durations, payload size, engine rig peak / vacuum / pause / landing /
## reset / throttle-0 checks with AudioServer bus peak meters, limiter stress, and
## writes docs/audio_results.json.
## Full automatic mission with audio (real time, ~6.5 min): run WITHOUT
## --fixed-fps and pass `-- --full-mission`. Records per-bus peaks and RMS at
## title, ignition, Max-Q, stage separation, booster landing, ship landing and
## results, plus Master peak over the whole mission.

const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")

const EXPECTED_BUSES := ["Master", "Music", "SFX", "Engine", "UI", "Voice"]
const EXPECTED_TRIMS := {"Master": 0.0, "Music": -9.0, "Engine": -3.0, "SFX": -3.0, "UI": -8.0, "Voice": -2.0}
const REQUIRED_EVENTS := ["ui.tap", "ui.toggle", "ui.back", "ui.deny", "warn.new", "engine.ignite", "engine.shutdown", "engine.loop", "rcs.puff", "clamps.release", "stage.separate", "legs.deploy", "touchdown.booster", "touchdown.ship"]
const REQUIRED_VOICES := ["countdown_3", "countdown_2", "countdown_1", "ignition", "liftoff", "stage_separation", "booster_landed", "ship_landed", "orbit_reached", "deorbit_burn", "success", "failure"]
const AUDIO_DIR := "res://assets/audio/"
const RESULTS_PATH := "res://docs/audio_results.json"
const BACKUP_PATHS := ["user://settings.cfg", "user://pilot_profile.cfg", "user://rockets.cfg"]
const GAMEPLAY_SCRIPT_EXEMPT := ["audio_manager.gd", "engine_rig.gd"]

class FakeVehicle:
	extends RefCounted
	var engine_ignited: bool = true
	var current_throttle: float = 1.0
	var altitude_asl: float = 0.0
	var recovery_result: String = ""
	var is_touchdown: bool = false

var failures: Array[String] = []
var results: Dictionary = {}
var full_mission: bool = false
var _backup: Dictionary = {}
var audio: AudioManager = null
var main: Node3D = null
var gm: GameManager = null
var sm: StagingManager = null
var hud: HUDController = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error("AUDIO_CHECK: " + message)

func tick(count: int = 1) -> void:
	for i in count:
		await physics_frame

## Wall-clock sleep (milliseconds) that keeps processing frames.
func sleep_real(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame

## Waits real wall-clock seconds while ticking process frames (works with or
## without --fixed-fps, because the dummy audio driver mixes in real time).
func wait_real(seconds: float, tick_cb: Callable = Callable()) -> void:
	var t0 := Time.get_ticks_msec()
	var target := int(round(seconds * 1000.0))
	while Time.get_ticks_msec() - t0 < target:
		if tick_cb.is_valid():
			tick_cb.call()
		await process_frame

func _read_bytes(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var data := f.get_buffer(f.get_length())
	f.close()
	return data

func _backup_user_files() -> void:
	_backup.clear()
	for p in BACKUP_PATHS:
		_backup[p] = _read_bytes(p)

func _restore_user_files() -> void:
	for p in BACKUP_PATHS:
		var data = _backup.get(p)
		if data == null:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		else:
			var f := FileAccess.open(p, FileAccess.WRITE)
			if f != null:
				f.store_buffer(data)
				f.close()

func _write_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()

func _bus_idx(bus_name: String) -> int:
	return AudioServer.get_bus_index(bus_name)

func _engine_peak() -> float:
	return AudioServer.get_bus_peak_volume_left_db(_bus_idx("Engine"), 0)

func _master_peak() -> float:
	return AudioServer.get_bus_peak_volume_left_db(_bus_idx("Master"), 0)

func _snap(value: float, digits: int = 2) -> float:
	if not is_finite(value):
		return value
	return snappedf(value, pow(10.0, -digits))

# ---------------------------------------------------------------- WAV / asset parsing

func parse_wav(path: String) -> Dictionary:
	var out := {"ok": false, "path": path}
	var bytes := FileAccess.get_file_as_bytes(path)
	out["bytes"] = bytes.size()
	if bytes.size() < 44:
		return out
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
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
	if data_start < 0 or channels <= 0 or bits != 16:
		return out
	var frames := data_size / (channels * 2)
	if frames <= 0:
		return out
	var peak := 0.0
	var sum := 0.0
	var sumsq := 0.0
	var count := 0
	for i in frames:
		for c in channels:
			var off := data_start + (i * channels + c) * 2
			var v := float(bytes.decode_s16(off)) / 32768.0
			peak = maxf(peak, absf(v))
			sum += v
			sumsq += v * v
			count += 1
	var first_max := 0.0
	var last_max := 0.0
	for c in channels:
		first_max = maxf(first_max, absf(float(bytes.decode_s16(data_start + c * 2)) / 32768.0))
		last_max = maxf(last_max, absf(float(bytes.decode_s16(data_start + ((frames - 1) * channels + c) * 2)) / 32768.0))
	out["ok"] = true
	out["sample_rate"] = rate
	out["channels"] = channels
	out["bits"] = bits
	out["frames"] = frames
	out["duration_s"] = float(frames) / float(maxi(rate, 1))
	out["peak_db"] = _snap(linear_to_db(maxf(peak, 0.000001)), 2)
	out["rms_db"] = _snap(linear_to_db(sqrt(sumsq / maxf(float(count), 1.0))), 2)
	out["dc"] = _snap(absf(sum / maxf(float(count), 1.0)), 6)
	out["first_abs"] = _snap(first_max, 4)
	out["last_abs"] = _snap(last_max, 4)
	out["seam_pct"] = _snap(absf(first_max - last_max) * 100.0, 4)
	return out

# ---------------------------------------------------------------- test sections

func _check_project_and_buses() -> void:
	check(str(ProjectSettings.get_setting("autoload/Audio", "")) == "*res://scripts/audio_manager.gd", "Audio autoload must point at res://scripts/audio_manager.gd")
	check(int(ProjectSettings.get_setting("audio/general/ios/session_category", -1)) == 0, "iOS session_category must stay 0 (Ambient)")
	check(main.get_node_or_null("AudioManager") == null, "main.tscn must not hold a second AudioManager node")
	check(AudioServer.bus_count == 6, "Expected 6 buses, got %d" % AudioServer.bus_count)
	for i in EXPECTED_BUSES.size():
		if i >= AudioServer.bus_count:
			break
		check(AudioServer.get_bus_name(i) == EXPECTED_BUSES[i], "Bus %d must be %s, got %s" % [i, EXPECTED_BUSES[i], AudioServer.get_bus_name(i)])
	for bus in EXPECTED_BUSES:
		var idx := _bus_idx(bus)
		check(idx >= 0, "Missing bus " + bus)
		if idx < 0:
			continue
		if bus == "Master":
			check(str(AudioServer.get_bus_send(idx)) == "", "Master must not send to another bus")
		else:
			check(str(AudioServer.get_bus_send(idx)) == "Master", "Bus %s must send to Master, got %s" % [bus, AudioServer.get_bus_send(idx)])
	var fx_count := AudioServer.get_bus_effect_count(0)
	check(fx_count >= 1, "Master has no effects")
	var last_fx = AudioServer.get_bus_effect(0, fx_count - 1)
	check(last_fx is AudioEffectHardLimiter, "Master's last effect must be AudioEffectHardLimiter, got " + (last_fx.get_class() if last_fx != null else "null"))
	if last_fx is AudioEffectHardLimiter:
		var lim := last_fx as AudioEffectHardLimiter
		check(absf(lim.ceiling_db - (-0.3)) < 0.01, "Limiter ceiling must be -0.3 dB, got %.3f" % lim.ceiling_db)
		check(lim.release >= 0.1 and lim.release <= 0.2, "Limiter release must be 0.1-0.2 s, got %.3f" % lim.release)
		results["limiter"] = {"class": lim.get_class(), "ceiling_db": _snap(lim.ceiling_db, 3), "release_s": _snap(lim.release, 3), "pre_gain_db": _snap(lim.pre_gain_db, 3)}
	var layout_text := FileAccess.get_file_as_string("res://default_bus_layout.tres")
	check(layout_text.contains("AudioEffectHardLimiter"), "default_bus_layout.tres must hold the HardLimiter")
	check(layout_text.contains("ceiling_db = -0.3"), "Default layout limiter ceiling must be -0.3")
	# Start mix trims (all sliders at 100 %, unmuted).
	audio.apply_settings(100.0, 100.0, 100.0, false, 2)
	for bus in EXPECTED_BUSES:
		var expected := float(EXPECTED_TRIMS[bus])
		var got := AudioServer.get_bus_volume_db(_bus_idx(bus))
		check(absf(got - expected) < 0.01, "Start trim for %s must be %.1f dB, got %.2f dB" % [bus, expected, got])
	# Sliders map with linear_to_db.
	audio.apply_settings(50.0, 40.0, 65.0, false, 2)
	var expect_map := {
		"Master": linear_to_db(0.5),
		"Music": -9.0 + linear_to_db(0.4),
		"SFX": -3.0 + linear_to_db(0.65),
		"Engine": -3.0 + linear_to_db(0.65),
		"UI": -8.0 + linear_to_db(0.65),
		"Voice": -2.0 + linear_to_db(0.65),
	}
	for bus in EXPECTED_BUSES:
		var got := AudioServer.get_bus_volume_db(_bus_idx(bus))
		check(absf(got - float(expect_map[bus])) < 0.01, "Slider mapping for %s wrong: %.3f vs %.3f" % [bus, got, float(expect_map[bus])])
	results["buses"] = {"names": EXPECTED_BUSES, "sends": "all children -> Master", "base_trims_db": EXPECTED_TRIMS}

func _check_event_table() -> void:
	var table: Dictionary = audio.get_event_table()
	results["events"] = {}
	for name in REQUIRED_EVENTS:
		check(table.has(name), "Event table missing " + name)
	for v in REQUIRED_VOICES:
		check(table.has("voice." + v), "Event table missing voice." + v)
	var bus_names: Array = []
	for i in AudioServer.bus_count:
		bus_names.append(AudioServer.get_bus_name(i))
	for name in table.keys():
		var row: Dictionary = table[name]
		var streams: Array = row.get("streams", [])
		check(streams.size() >= 1, "Event %s has no streams" % name)
		check(row.has("bus") and bus_names.has(str(row.get("bus", ""))), "Event %s has bad bus: %s" % [name, str(row.get("bus", ""))])
		check(str(row.get("bus", "")) != "Master", "Event %s must not play into Master directly" % name)
		check(row.has("base_db") and (row.get("base_db") is float or row.get("base_db") is int), "Event %s missing base_db" % name)
		var pitch = row.get("pitch", null)
		check(pitch is Array and (pitch as Array).size() == 2, "Event %s missing pitch range" % name)
		if pitch is Array and (pitch as Array).size() == 2:
			check(float(pitch[0]) > 0.0 and float(pitch[0]) <= float(pitch[1]), "Event %s has bad pitch range %s" % [name, str(pitch)])
		check(int(row.get("max_voices", 0)) >= 1, "Event %s max_voices must be >= 1" % name)
		check(row.has("cooldown_ms") and int(row.get("cooldown_ms", -1)) >= 0, "Event %s bad cooldown_ms" % name)
		var resolved: Array = audio.get_resolved_streams(name)
		check(resolved.size() == streams.size(), "Event %s resolved %d/%d streams" % [name, resolved.size(), streams.size()])
		for st in resolved:
			check(st is AudioStream, "Event %s stream is not an AudioStream" % name)
		if name == "engine.loop":
			check(streams.size() == 3, "engine.loop must have 3 layers")
			var pr = row.get("pitch", [1.0, 1.0])
			check(float(pr[0]) >= 0.94 and float(pr[1]) <= 1.06, "engine.loop pitch range must be within +-6%")
		if name == "rcs.puff":
			var pr = row.get("pitch", [1.0, 1.0])
			check(float(pr[0]) >= 0.97 and float(pr[1]) <= 1.03, "rcs.puff pitch must be within +-3%")
			check(int(row.get("cooldown_ms", 0)) == 70, "rcs.puff cooldown must be 70 ms")
			check(int(row.get("max_voices", 0)) == 4, "rcs.puff max voices must be 4")
			if resolved.size() > 0:
				check((resolved[0] as AudioStream).get_length() <= 0.15, "rcs.puff must be <= 150 ms")
		if name.begins_with("ui."):
			check(str(row.get("bus", "")) == "UI" and int(row.get("cooldown_ms", -1)) == 30 and int(row.get("max_voices", 0)) == 4, "UI row rules wrong for " + name)
		if str(row.get("kind", "")) == "voice":
			check(str(row.get("caption", "")) != "", "Voice row %s missing caption" % name)
			check(int(row.get("max_voices", 0)) == 1, "Voice row %s max_voices must be 1" % name)
		results["events"][name] = {"bus": str(row.get("bus", "")), "base_db": float(row.get("base_db", 0.0)), "max_voices": int(row.get("max_voices", 0)), "cooldown_ms": int(row.get("cooldown_ms", 0)), "streams": streams.size(), "resolved": resolved.size()}
	# One engine rig, pooled players pre-built.
	var r2 = audio.get_child_count()
	check(r2 == 4 + 8 + 2 + 1 + 2 + 1, "AudioManager children must be the fixed pools + 2 music + 1 rig, got %d" % r2)
	var rigs := audio.find_children("EngineRig", "", true, false)
	check(rigs.size() == 1, "Exactly one EngineRig expected, found %d" % rigs.size())
	check(audio.pool_player_count("UI") == 4, "UI pool must be 4 voices")
	check(audio.pool_player_count("SFX") == 8, "SFX pool must be 8 players (Low caps at 6)")
	check(audio.pool_player_count("Voice") == 1, "Voice pool must be 1 player")
	check(audio.pool_player_count("Engine") == 2, "Engine one-shot pool must be 2 players")

func _check_gameplay_scripts_no_players() -> void:
	var offenders: Array = []
	var dir := DirAccess.open("res://scripts")
	check(dir != null, "Cannot open res://scripts")
	if dir != null:
		for file in dir.get_files():
			if not file.ends_with(".gd"):
				continue
			if GAMEPLAY_SCRIPT_EXEMPT.has(file):
				continue
			for raw_line in FileAccess.get_file_as_string("res://scripts/" + file).split("\n"):
				var line := raw_line.strip_edges()
				if line.begins_with("#"):
					continue
				if line.split("#")[0].contains("AudioStreamPlayer"):
					offenders.append(file)
					break
	check(offenders.is_empty(), "Gameplay scripts using AudioStreamPlayer directly: " + str(offenders))
	results["gameplay_scripts_using_AudioStreamPlayer"] = offenders

func _check_assets() -> void:
	var asset_rows: Dictionary = {}
	var total_bytes := 0
	var music_bytes := 0
	var dir := DirAccess.open(AUDIO_DIR)
	check(dir != null, "Cannot open " + AUDIO_DIR)
	var names: Array = []
	if dir != null:
		for f in dir.get_files():
			if f.ends_with(".wav") or f.ends_with(".ogg"):
				names.append(f)
	names.sort()
	check(names.size() == 43, "Expected 43 audio files (3 loops + 2 music + 1 cloud rush + 13 one-shots + 12 contact + 12 voice), got %d" % names.size())
	for fname in names:
		var path := AUDIO_DIR + str(fname)
		var size := FileAccess.get_file_as_bytes(path).size()
		total_bytes += size
		if str(fname).ends_with(".ogg"):
			music_bytes += size
			var ogg = load(path)
			check(ogg is AudioStreamOggVorbis, "%s must import as AudioStreamOggVorbis" % fname)
			if ogg is AudioStreamOggVorbis:
				var o := ogg as AudioStreamOggVorbis
				check(o.loop, "%s must loop" % fname)
				check(absf(o.loop_offset) < 0.001, "%s loop offset must be 0" % fname)
				if str(fname) == "cloud_rush.ogg":
					check(o.get_length() >= 1.0 and o.get_length() <= 5.0, "cloud_rush.ogg loop length must be 1-5 s, got %.3f" % o.get_length())
					asset_rows[fname] = {"kind": "cloud-rush", "bytes": size, "duration_s": _snap(o.get_length(), 3), "channels": 2, "loop": true, "loop_offset": o.loop_offset}
				else:
					asset_rows[fname] = {"kind": "music", "bytes": size, "duration_s": _snap(o.get_length(), 3), "channels": 2, "loop": true, "loop_offset": o.loop_offset}
			continue
		var info := parse_wav(path)
		check(bool(info.get("ok", false)), "WAV parse failed: " + str(fname))
		if not info.get("ok", false):
			continue
		var fname_s := str(fname)
		var is_loop := fname_s in ["engine_low.wav", "engine_mid.wav", "engine_high.wav"]
		check(int(info.get("sample_rate", 0)) == 48000, "%s must be 48 kHz" % fname_s)
		check(int(info.get("bits", 0)) == 16, "%s must be 16-bit PCM" % fname_s)
		check(int(info.get("channels", 0)) == (2 if is_loop else 1), "%s channel count wrong" % fname_s)
		check(float(info.get("dc", 1.0)) < 0.002, "%s DC offset too high: %.5f" % [fname_s, float(info.get("dc", 1.0))])
		check(float(info.get("peak_db", 0.0)) <= -2.5, "%s peak too hot: %.2f dBFS" % [fname_s, float(info.get("peak_db", 0.0))])
		var imported = load(path)
		check(imported is AudioStreamWAV, "%s must import as AudioStreamWAV" % fname_s)
		if imported is AudioStreamWAV:
			var w := imported as AudioStreamWAV
			check(w.format == AudioStreamWAV.FORMAT_16_BITS, "%s must import as PCM 16-bit (Uncompressed), got format %d" % [fname_s, w.format])
			check(w.mix_rate == 48000, "%s imported sample rate must be 48000" % fname_s)
			check(w.stereo == is_loop, "%s imported stereo flag wrong" % fname_s)
			if is_loop:
				check(w.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s must import with Loop Mode Forward" % fname_s)
				check(w.loop_begin == 0, "%s loop_begin must be 0" % fname_s)
				var loop_frames := int(info.get("frames", 0))
				check(w.loop_end == loop_frames or w.loop_end == loop_frames - 1, "%s loop_end (%d) must equal sample count (%d)" % [fname_s, w.loop_end, loop_frames])
				check(float(info.get("seam_pct", 99.0)) < 2.0, "%s loop seam jump %.3f%% must be < 2%%" % [fname_s, float(info.get("seam_pct", 99.0))])
				check(float(info.get("first_abs", 1.0)) < 0.02 and float(info.get("last_abs", 1.0)) < 0.02, "%s must start/end near zero" % fname_s)
			else:
				check(w.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s one-shot must not loop" % fname_s)
		info["kind"] = "loop" if is_loop else "one-shot"
		asset_rows[fname_s] = info
	var total_mb := float(total_bytes) / (1024.0 * 1024.0)
	var music_mb := float(music_bytes) / (1024.0 * 1024.0)
	check(total_mb <= 12.0, "Audio payload %.2f MB exceeds 12 MB" % total_mb)
	check(music_mb <= 4.0, "Music payload %.2f MB exceeds 4 MB" % music_mb)
	results["payload"] = {"files": names.size(), "bytes": total_bytes, "total_mb": _snap(total_mb, 3), "music_bytes": music_bytes, "music_mb": _snap(music_mb, 3), "wav_mb": _snap((total_bytes - music_bytes) / (1024.0 * 1024.0), 3), "limit_total_mb": 12, "limit_music_mb": 4}
	results["assets"] = asset_rows
	print("AUDIO_PAYLOAD files=%d total_bytes=%d total_mb=%.3f music_mb=%.3f" % [names.size(), total_bytes, total_mb, music_mb])
	for loop_name in ["engine_low.wav", "engine_mid.wav", "engine_high.wav"]:
		var li: Dictionary = asset_rows.get(loop_name, {})
		print("AUDIO_LOOP %s duration=%.3fs seam_pct=%.4f dc=%.6f peak_db=%.2f rms_db=%.2f" % [loop_name, float(li.get("duration_s", 0.0)), float(li.get("seam_pct", 0.0)), float(li.get("dc", 0.0)), float(li.get("peak_db", 0.0)), float(li.get("rms_db", 0.0))])

func _check_settings() -> void:
	SettingsStore.delete_file()
	SettingsStore._loaded = false
	var d: Dictionary = SettingsStore.load_settings()
	check(is_equal_approx(float(d.get("master", 0.0)), 80.0) and is_equal_approx(float(d.get("music", 0.0)), 70.0) and is_equal_approx(float(d.get("sfx", 0.0)), 80.0), "Default volumes must be 80/70/80")
	check(d.get("mute") == false and int(d.get("version", 0)) == 1, "Default mute/version wrong")
	# Save -> reload -> apply to buses.
	SettingsStore.set_value("master", 55.0)
	SettingsStore.set_value("music", 40.0)
	SettingsStore.set_value("sfx", 65.0)
	SettingsStore.set_value("mute", true)
	SettingsStore.save_settings()
	SettingsStore._loaded = false
	var r: Dictionary = SettingsStore.load_settings()
	check(is_equal_approx(float(r.get("master")), 55.0) and is_equal_approx(float(r.get("music")), 40.0) and is_equal_approx(float(r.get("sfx")), 65.0) and r.get("mute") == true, "Audio settings not restored after reload")
	SettingsStore.apply_audio()
	check(absf(audio.master_volume - 0.55) < 0.001 and absf(audio.music_volume - 0.40) < 0.001 and absf(audio.sfx_volume - 0.65) < 0.001, "AudioManager fractions not updated from settings")
	check(audio.is_muted, "Mute not applied")
	check(AudioServer.is_bus_mute(_bus_idx("Master")), "Master bus not muted")
	check(absf(AudioServer.get_bus_volume_db(_bus_idx("Master")) - linear_to_db(0.55)) < 0.01, "Master dB wrong after settings apply")
	check(absf(AudioServer.get_bus_volume_db(_bus_idx("Music")) - (-9.0 + linear_to_db(0.40))) < 0.01, "Music dB wrong after settings apply")
	check(absf(AudioServer.get_bus_volume_db(_bus_idx("SFX")) - (-3.0 + linear_to_db(0.65))) < 0.01, "SFX dB wrong after settings apply")
	check(absf(AudioServer.get_bus_volume_db(_bus_idx("Engine")) - (-3.0 + linear_to_db(0.65))) < 0.01, "Engine dB wrong after settings apply")
	check(absf(AudioServer.get_bus_volume_db(_bus_idx("UI")) - (-8.0 + linear_to_db(0.65))) < 0.01, "UI dB wrong after settings apply")
	check(absf(AudioServer.get_bus_volume_db(_bus_idx("Voice")) - (-2.0 + linear_to_db(0.65))) < 0.01, "Voice dB wrong after settings apply")
	SettingsStore.set_value("mute", false)
	SettingsStore.apply_audio()
	check(not audio.is_muted and not AudioServer.is_bus_mute(_bus_idx("Master")), "Unmute did not restore audio")
	# Slider 0% must be silent (linear_to_db(0) -> clamped -80 dB).
	audio.apply_settings(0.0, 0.0, 0.0, false, 2)
	for bus in EXPECTED_BUSES:
		check(AudioServer.get_bus_volume_db(_bus_idx(bus)) <= -79.9, "%s at 0%% must be -80 dB, got %.2f" % [bus, AudioServer.get_bus_volume_db(_bus_idx(bus))])
	# Round 3 settings file (version 1, only the round-3 keys) still loads.
	SettingsStore.delete_file()
	_write_raw(SettingsStore.PATH, "[settings]\nversion=1\nquality=\"balanced\"\nhud_mode=\"pro\"\nmaster=72\nmusic=35\nsfx=90\nmute=false\ncamera_shake=true\nhints_seen=[\"steer\"]\n")
	SettingsStore._loaded = false
	var r3: Dictionary = SettingsStore.load_settings()
	check(str(r3.get("quality")) == "balanced" and str(r3.get("hud_mode")) == "pro", "Round 3 file quality/HUD lost")
	check(is_equal_approx(float(r3.get("master")), 72.0) and is_equal_approx(float(r3.get("music")), 35.0) and is_equal_approx(float(r3.get("sfx")), 90.0), "Round 3 audio keys lost")
	check((r3.get("hints_seen", []) as Array).has("steer") and r3.get("camera_shake") == true, "Round 3 extra keys lost")
	SettingsStore.apply_audio()
	check(absf(AudioServer.get_bus_volume_db(_bus_idx("Music")) - (-9.0 + linear_to_db(0.35))) < 0.01, "Round 3 file audio not applied")
	# Bad values fall back / clamp.
	SettingsStore.delete_file()
	_write_raw(SettingsStore.PATH, "[settings]\nversion=1\nmaster=999\nmusic=-50\nsfx=\"abc\"\nmute=\"maybe\"\n")
	SettingsStore._loaded = false
	var bad: Dictionary = SettingsStore.load_settings()
	check(is_equal_approx(float(bad.get("master")), 100.0) and is_equal_approx(float(bad.get("music")), 0.0), "Bad volumes not clamped")
	check(is_equal_approx(float(bad.get("sfx")), 80.0) and bad.get("mute") == false, "Bad sfx/mute must fall back to defaults")
	# Corrupt file -> defaults, no crash.
	SettingsStore.delete_file()
	_write_raw(SettingsStore.PATH, "[[[ not a config %%%\ngarbage")
	SettingsStore._loaded = false
	var corrupt: Dictionary = SettingsStore.load_settings()
	check(is_equal_approx(float(corrupt.get("master")), 80.0) and is_equal_approx(float(corrupt.get("music")), 70.0) and is_equal_approx(float(corrupt.get("sfx")), 80.0) and corrupt.get("mute") == false, "Corrupt settings file must fall back to defaults")
	# Back to defaults for the remaining checks.
	SettingsStore.delete_file()
	SettingsStore._loaded = false
	SettingsStore.load_settings()
	SettingsStore.apply_audio()
	check(audio.get_event_table().size() >= 26, "Event table too small")
	results["settings"] = {"defaults": {"master": 80, "music": 70, "effects": 80, "mute": false}, "round3_file": "loads", "corrupt_file": "defaults", "slider_mapping": "linear_to_db", "verified": true}

func _check_ui_and_rcs_storm() -> void:
	# Warm up: one tap, then snapshot node counts.
	audio._reset_stats()
	await wait_real(0.1)
	var children_before := audio.get_child_count()
	var tree_before := root.get_child_count()
	# 200 ui.tap calls spread across ~1 s wall time.
	var t0 := Time.get_ticks_msec()
	for i in 200:
		audio.play_event("ui.tap")
		await sleep_real(5)
	var elapsed_ui := Time.get_ticks_msec() - t0
	var ui_plays := audio.get_play_count("ui.tap")
	var ui_peak := int(audio.peak_active_voices.get("ui.tap", 0))
	var max_allowed := int(ceil(float(elapsed_ui) / 30.0)) + 1
	check(ui_plays >= 1, "ui.tap storm produced no sounds")
	check(ui_plays <= max_allowed, "ui.tap cooldown violated: %d plays in %d ms (max %d)" % [ui_plays, elapsed_ui, max_allowed])
	check(ui_peak <= 4, "ui.tap max voices exceeded: %d" % ui_peak)
	check(audio.get_active_voice_count("ui.tap") <= 4, "ui.tap active voices above 4")
	check(audio.get_child_count() == children_before, "Audio nodes were created during ui.tap storm (%d -> %d)" % [children_before, audio.get_child_count()])
	check(root.get_child_count() == tree_before, "Scene nodes were created during ui.tap storm (%d -> %d)" % [tree_before, root.get_child_count()])
	results["event_storm"] = {"ui_tap": {"calls": 200, "elapsed_ms": elapsed_ui, "plays": ui_plays, "max_voices_observed": ui_peak, "limit_voices": 4, "cooldown_ms": 30, "new_nodes": 0}}
	# Immediate burst (same frame): cooldown holds at 1.
	audio._reset_stats()
	await wait_real(0.06)
	audio._reset_stats()
	for i in 200:
		audio.play_event("ui.tap")
	check(audio.get_play_count("ui.tap") <= 1, "Same-frame ui.tap burst must be throttled by the 30 ms cooldown, got %d" % audio.get_play_count("ui.tap"))
	# 100 rcs.puff calls spread across ~1 s.
	audio._reset_stats()
	await wait_real(0.1)
	audio._reset_stats()
	t0 = Time.get_ticks_msec()
	var rcs_calls := 0
	for i in 100:
		audio.play_event("rcs.puff")
		rcs_calls += 1
		await sleep_real(10)
	var elapsed_rcs := Time.get_ticks_msec() - t0
	var rcs_plays := audio.get_play_count("rcs.puff")
	var rcs_max := int(ceil(float(elapsed_rcs) / 70.0)) + 1
	check(rcs_plays >= 1, "rcs.puff produced no sounds")
	check(rcs_plays <= rcs_max, "rcs.puff cooldown violated: %d plays in %d ms (max %d)" % [rcs_plays, elapsed_rcs, rcs_max])
	check(int(audio.peak_active_voices.get("rcs.puff", 0)) <= 4, "rcs.puff max voices above 4")
	var times: Array = []
	for entry in audio.event_log:
		if str(entry.get("event", "")) == "rcs.puff":
			times.append(int(entry.get("ms", 0)))
	var min_gap := 99999
	for i in range(1, times.size()):
		min_gap = mini(min_gap, int(times[i]) - int(times[i - 1]))
	check(times.size() <= 1 or min_gap >= 62, "rcs.puff cooldown gap too small: %d ms" % min_gap)
	results["event_storm"]["rcs_puff"] = {"calls": rcs_calls, "elapsed_ms": elapsed_rcs, "plays": rcs_plays, "max_voices_observed": int(audio.peak_active_voices.get("rcs.puff", 0)), "limit_voices": 4, "cooldown_ms": 70, "min_gap_ms": min_gap if times.size() > 1 else 0}
	# Tier cap: Low caps SFX voices at 6, UI stays 4, Voice 1.
	audio.apply_settings(80.0, 70.0, 80.0, false, 0)
	check(audio.get_voice_limit("SFX") == 6 and audio.get_voice_limit("UI") == 4 and audio.get_voice_limit("Voice") == 1, "Low tier voice caps wrong")
	SettingsStore.apply_audio()
	check(audio.get_voice_limit("SFX") == 8, "Native default tier must keep 8 SFX voices")

func _check_voice_queue_and_captions() -> void:
	audio._reset_stats()
	await wait_real(0.1)
	var music_db := audio.bus_volume_db_for("Music")
	var engine_db := audio.bus_volume_db_for("Engine")
	var ui_db := audio.bus_volume_db_for("UI")
	var sfx_db := audio.bus_volume_db_for("SFX")
	audio._reset_stats()
	audio.play_voice("success")
	check(audio.get_voice_current() == "voice.success", "First voice line must start at once")
	audio.play_voice("failure")
	audio.play_voice("liftoff")
	check(audio.get_voice_queue() == "voice.liftoff", "New line must replace the queued one (max 1): " + audio.get_voice_queue())
	check(audio.voice_replacements == 1, "Expected exactly one queued-line replacement, got %d" % audio.voice_replacements)
	check(audio.voice_history == ["voice.success"], "Only one line may play at a time: " + str(audio.voice_history))
	check(audio.last_caption == "SUCCESS", "Caption must match the playing line: " + audio.last_caption)
	check(hud.last_caption_text == "SUCCESS" and hud.caption_panel != null and hud.caption_panel.visible, "HUD must show the voice caption")
	check(absf(audio.bus_volume_db_for("Music") - (music_db - 3.0)) < 0.01, "Voice line must lower Music by 3 dB (%.2f -> %.2f)" % [music_db, audio.bus_volume_db_for("Music")])
	check(absf(audio.bus_volume_db_for("Engine") - (engine_db - 3.0)) < 0.01, "Voice line must lower Engine by 3 dB")
	check(absf(audio.bus_volume_db_for("UI") - ui_db) < 0.01 and absf(audio.bus_volume_db_for("SFX") - sfx_db) < 0.01, "Voice line must not lower UI/SFX")
	# Wait for the first line to finish and the replaced queue (liftoff) to play.
	await wait_real(1.0)
	check(audio.voice_history == ["voice.success", "voice.liftoff"], "Queued line after finish wrong: " + str(audio.voice_history))
	check(audio.last_caption == "LIFTOFF", "Caption must update to LIFTOFF: " + audio.last_caption)
	check(audio.caption_history == ["SUCCESS", "LIFTOFF"], "Caption history wrong: " + str(audio.caption_history))
	check(not audio.voice_history.has("voice.failure"), "Replaced queued line must never play")
	await wait_real(0.9)
	check(audio.get_voice_current() == "" and not audio.is_voice_duck_active(), "Voice ducking must end after the line")
	check(absf(audio.bus_volume_db_for("Music") - music_db) < 0.01, "Music level must restore after the line")
	check(audio.get_play_count("voice.success") == 1 and audio.get_play_count("voice.liftoff") == 1, "Voice start counts wrong")
	results["voice_queue"] = {"history": audio.voice_history.duplicate(), "captions": audio.caption_history.duplicate(), "replacements": audio.voice_replacements, "duck_db": {"Music": -3.0, "Engine": -3.0}, "max_queued": 1}

func _check_legs_edge_and_once_callouts() -> void:
	var booster: FlightController = load("res://scenes/booster.tscn").instantiate()
	root.add_child(booster)
	await tick(2)
	audio._reset_stats()
	await wait_real(0.1)
	audio._reset_stats()
	for i in 10:
		booster.deploy_legs(true)
	check(audio.get_play_count("legs.deploy") == 1, "legs.deploy must fire once per false->true edge, got %d" % audio.get_play_count("legs.deploy"))
	for i in 3:
		booster.deploy_legs(false)
	check(not booster.legs_deployed and audio.get_play_count("legs.deploy") == 1, "Retracting legs must not fire legs.deploy")
	await wait_real(0.2)
	for i in 5:
		booster.deploy_legs(true)
	check(audio.get_play_count("legs.deploy") == 2, "Second deploy must fire legs.deploy once more, got %d" % audio.get_play_count("legs.deploy"))
	booster.queue_free()
	await tick(1)
	# Orbit-return hooks: one orbit_reached, one deorbit_burn per mission.
	audio._reset_stats()
	audio.reset_mission_audio()
	await wait_real(0.1)
	audio._reset_stats()
	audio.play_voice_once("orbit_reached")
	audio.play_voice_once("orbit_reached")
	audio.play_voice_once("orbit_reached")
	check(audio.get_play_count("voice.orbit_reached") == 1, "orbit_reached must play once, got %d" % audio.get_play_count("voice.orbit_reached"))
	audio.play_voice_once("deorbit_burn")
	audio.play_voice_once("deorbit_burn")
	check(audio.get_play_count("voice.deorbit_burn") <= 1, "deorbit_burn must play at most once")
	check(audio.get_voice_queue() == "voice.deorbit_burn" or audio.get_play_count("voice.deorbit_burn") == 1, "deorbit_burn must be accepted once")
	check(not audio.play_voice_once("orbit_reached") and not audio.play_voice_once("deorbit_burn"), "Second once-only call must be refused")
	check(not gm.notify_orbit_reached() and not gm.notify_deorbit_burn(), "Round 5 hooks must refuse repeats in the same mission")
	# Landing vs orbit missions: ship landed only on landing missions; orbit reached replaces it.
	check(not MissionCatalogScript.is_landing_mission({"orbit_mission": true}), "Orbit missions must not be landing missions")
	for id in MissionCatalogScript.get_ids():
		var m: Dictionary = MissionCatalogScript.get_mission(str(id))
		if str(id) == "earth_orbit_01":
			check(not MissionCatalogScript.is_landing_mission(m), "Round 5 default mission earth_orbit_01 must be an orbit mission")
		else:
			check(MissionCatalogScript.is_landing_mission(m), "Round 4 mission %s must be a landing mission" % str(id))
	await wait_real(2.0)
	audio.reset_mission_audio()
	await wait_real(0.2)
	check(gm.notify_orbit_reached(), "orbit_reached hook must fire once in a new mission")
	check(gm.notify_deorbit_burn(), "deorbit_burn hook must fire once in a new mission")
	results["once_callouts"] = {"orbit_reached": 1, "deorbit_burn": 1, "legs_deploy": "one per false->true edge"}
	audio.reset_mission_audio()
	await wait_real(0.2)

func _check_results_wait_for_conclusion() -> void:
	# Round 5: default mission is earth_orbit_01; this landing-callout check uses
	# the Earth Coastal twin-landing mission.
	gm.select_mission("earth_coastal_01")
	audio.reset_mission_audio()
	await wait_real(0.2)
	audio._reset_stats()
	await wait_real(0.1)
	audio._reset_stats()
	gm._on_platform_touchdown("Booster", "SAFE_TOUCHDOWN", {"vert_speed": -1.2, "dist_from_center": 0.6})
	gm._on_platform_touchdown("Ship", "SAFE_TOUCHDOWN", {"vert_speed": -1.0, "dist_from_center": 0.4})
	check(audio.get_play_count("touchdown.booster") == 1 and audio.get_play_count("touchdown.ship") == 1, "One touchdown one-shot per real touchdown expected")
	# Wait for the queued landing callouts to drain, but do NOT conclude yet.
	await wait_real(2.4)
	check(audio.get_play_count("voice.booster_landed") == 1, "Booster landed callout must play once")
	check(audio.get_play_count("voice.ship_landed") == 1, "Ship landed callout must play once on a landing mission")
	check(audio.get_play_count("voice.success") == 0 and audio.get_play_count("voice.failure") == 0, "Success/failure must wait for the mission-conclusion signal")
	# Crash on the ship must not play touchdown.ship / ship_landed.
	audio._reset_stats()
	gm._on_platform_touchdown("Ship", "HARD_LANDING", {"vert_speed": -9.0, "dist_from_center": 3.0})
	await wait_real(0.2)
	check(audio.get_play_count("touchdown.ship") == 0 and audio.get_play_count("voice.ship_landed") == 0, "A crash must not play touchdown/ship landed audio")
	# Now the mission-conclusion signal plays success once.
	gm._on_mission_concluded(true, {"elapsed_time": 120.0, "booster_fuel": 1000.0, "ship_fuel": 1000.0, "booster_success": true, "ship_success": true})
	await wait_real(1.6)
	check(audio.get_play_count("voice.success") == 1, "Mission conclusion must play success once, got %d" % audio.get_play_count("voice.success"))
	check(audio.get_play_count("voice.failure") == 0, "Success must not play failure")
	# Failure conclusion plays failure once.
	audio._reset_stats()
	gm._on_mission_concluded(false, {"elapsed_time": 90.0, "booster_fuel": 0.0, "ship_fuel": 0.0, "booster_success": false, "ship_success": false})
	await wait_real(1.6)
	check(audio.get_play_count("voice.failure") == 1 and audio.get_play_count("voice.success") == 0, "Mission failure conclusion must play failure once")
	results["results_gating"] = {"success_on_conclusion": 1, "failure_on_conclusion": 1, "success_before_conclusion": 0, "crash_sfx": 0}
	gm.return_to_menu()
	await tick(2)
	await wait_real(0.3)

func _check_engine_rig_and_peaks() -> void:
	audio.reset_mission_audio()
	if gm != null and gm.is_game_active:
		gm.return_to_menu()
	await wait_real(0.3)
	audio.set_pause_active(false)
	audio.reset_mission_audio()
	await wait_real(0.2)
	AtmosphereScript.set_active_planet("earth")
	var rig = audio.get_engine_rig()
	check(rig != null, "Engine rig missing")
	if rig == null:
		return
	var peaks: Dictionary = {}
	var fv := FakeVehicle.new()
	fv.engine_ignited = true
	fv.current_throttle = 1.0
	fv.altitude_asl = 0.0
	# --- Full throttle at sea level: Engine bus peak between -10 and -3 dB.
	audio.update_engine(fv, true, false)
	var sea_peak := -200.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2600:
		audio.update_engine(fv, true, false)
		sea_peak = maxf(sea_peak, _engine_peak())
		await process_frame
	peaks["sea_level_engine_peak_db"] = _snap(sea_peak, 2)
	peaks["sea_level_pitch"] = _snap(rig.get_pitch(0), 4)
	peaks["sea_level_low_db"] = _snap(rig.get_layer_db(0), 2)
	peaks["sea_level_mid_db"] = _snap(rig.get_layer_db(1), 2)
	peaks["sea_level_high_db"] = _snap(rig.get_layer_db(2), 2)
	check(sea_peak >= -10.0 and sea_peak <= -3.0, "Sea-level full-throttle Engine peak must be -10..-3 dB, got %.2f dB" % sea_peak)
	check(rig.playing_count() == 3, "All 3 engine layers must loop at sea level, got %d" % rig.playing_count())
	check(rig.get_target_vehicle_id() == fv.get_instance_id(), "Rig must follow the viewed vehicle")
	check(absf(rig.get_pitch(0) - 1.06) < 0.001, "Pitch at full throttle must be +6%%, got %.4f" % rig.get_pitch(0))
	check(rig.get_layer_gain(0) > 0.95 and rig.get_layer_gain(1) > 0.95 and rig.get_layer_gain(2) > 0.95, "Sea-level layer gains too low")
	# Pitch at half throttle returns to the base (within +-6% range overall).
	fv.current_throttle = 0.5
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 600:
		audio.update_engine(fv, true, false)
		await process_frame
	peaks["half_throttle_pitch"] = _snap(rig.get_pitch(0), 4)
	peaks["half_throttle_low_gain"] = _snap(rig.get_layer_gain(0), 3)
	peaks["half_throttle_mid_gain"] = _snap(rig.get_layer_gain(1), 3)
	check(absf(rig.get_pitch(0) - 1.0) < 0.005, "Pitch at half throttle must be at the loop base, got %.4f" % rig.get_pitch(0))
	check(absf(rig.get_layer_gain(0) - 0.5) < 0.06 and absf(rig.get_layer_gain(1) - 0.5) < 0.06, "Layer gains must follow throttle 0.5")
	# Smoothing check: 1.0 -> 0.2; after ~80 ms it should be part-way (tau ~80 ms), after 500 ms at 0.2.
	fv.current_throttle = 1.0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 350:
		audio.update_engine(fv, true, false)
		await process_frame
	var before_gain: float = rig.get_layer_gain(0)
	fv.current_throttle = 0.2
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 500:
		audio.update_engine(fv, true, false)
		await process_frame
	var after_gain: float = rig.get_layer_gain(0)
	check(before_gain > 0.95 and absf(after_gain - 0.2) < 0.06, "Layer gain smoothing did not settle at throttle 0.2 (%.3f)" % after_gain)
	# --- Vacuum: low stays; mid/high are at least 10 dB below sea level.
	fv.current_throttle = 1.0
	fv.altitude_asl = 60000.0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1000:
		audio.update_engine(fv, true, false)
		await process_frame
	peaks["vacuum_low_db"] = _snap(rig.get_layer_db(0), 2)
	peaks["vacuum_mid_db"] = _snap(rig.get_layer_db(1), 2)
	peaks["vacuum_high_db"] = _snap(rig.get_layer_db(2), 2)
	peaks["vacuum_pressure_ratio"] = _snap(audio.engine_pressure_ratio(60000.0), 5)
	check(rig.get_layer_gain(0) > 0.95, "Low rumble must stay at full throttle in near-vacuum")
	check(float(peaks["vacuum_mid_db"]) <= float(peaks["sea_level_mid_db"]) - 10.0, "Vacuum mid layer must be >= 10 dB below sea level (%.2f vs %.2f)" % [float(peaks["vacuum_mid_db"]), float(peaks["sea_level_mid_db"])])
	check(float(peaks["vacuum_high_db"]) <= float(peaks["sea_level_high_db"]) - 10.0, "Vacuum high layer must be >= 10 dB below sea level (%.2f vs %.2f)" % [float(peaks["vacuum_high_db"]), float(peaks["sea_level_high_db"])])
	# --- Airless Moon: pressure ratio 0, only the low rumble plays.
	AtmosphereScript.set_active_planet("moon")
	check(audio.engine_pressure_ratio(0.0) == 0.0, "Moon pressure ratio must be 0")
	fv.altitude_asl = 0.0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 800:
		audio.update_engine(fv, true, false)
		await process_frame
	peaks["moon_low_db"] = _snap(rig.get_layer_db(0), 2)
	peaks["moon_mid_db"] = _snap(rig.get_layer_db(1), 2)
	peaks["moon_high_db"] = _snap(rig.get_layer_db(2), 2)
	check(rig.get_layer_gain(0) > 0.95, "Moon: low rumble must play")
	check(float(peaks["moon_mid_db"]) <= -50.0 and float(peaks["moon_high_db"]) <= -50.0, "Moon is airless: mid/high must be silent")
	AtmosphereScript.set_active_planet("earth")
	await wait_real(0.5)
	# --- Throttle 0 -> Engine below -60 dB after 0.5 s.
	fv.engine_ignited = false
	fv.current_throttle = 0.0
	fv.altitude_asl = 0.0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 500:
		audio.update_engine(fv, true, false)
		await process_frame
	var idle_peak := _engine_peak()
	peaks["throttle_zero_after_0_5s_db"] = _snap(maxf(idle_peak, -200.0), 2)
	check(idle_peak <= -60.0, "Throttle 0 after 0.5 s must be below -60 dB, got %.2f dB" % idle_peak)
	check(rig.playing_count() == 0, "Engine loops must stop after throttle 0 fade-out, got %d playing" % rig.playing_count())
	# --- Pause: Engine below -60 dB within 0.3 s; music -6 dB; UI stays.
	fv.engine_ignited = true
	fv.current_throttle = 1.0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 800:
		audio.update_engine(fv, true, false)
		await process_frame
	var music_before := audio.bus_volume_db_for("Music")
	var ui_before := audio.bus_volume_db_for("UI")
	var sfx_before := audio.bus_volume_db_for("SFX")
	audio.set_pause_active(true)
	await wait_real(0.3)
	var pause_peak := _engine_peak()
	peaks["pause_engine_after_0_3s_db"] = _snap(maxf(pause_peak, -200.0), 2)
	peaks["pause_music_delta_db"] = _snap(audio.bus_volume_db_for("Music") - music_before, 2)
	peaks["pause_ui_delta_db"] = _snap(audio.bus_volume_db_for("UI") - ui_before, 2)
	peaks["pause_sfx_db"] = _snap(audio.bus_volume_db_for("SFX"), 2)
	check(pause_peak <= -60.0, "Pause must bring Engine below -60 dB within 0.3 s, got %.2f dB" % pause_peak)
	check(rig.is_paused(), "Pause must pause the engine rig")
	check(absf((audio.bus_volume_db_for("Music") - music_before) - (-6.0)) < 0.01, "Pause must lower Music by 6 dB")
	check(absf(audio.bus_volume_db_for("UI") - ui_before) < 0.01, "Pause must keep UI at its level")
	check(audio.bus_volume_db_for("SFX") <= -79.0, "Pause must silence SFX")
	audio._reset_stats()
	await wait_real(0.05)
	check(audio.play_event("ui.tap"), "UI sounds must stay available while paused")
	# Resume: rig comes back with a fade-in, no doubled loops.
	audio.set_pause_active(false)
	t0 = Time.get_ticks_msec()
	var resumed_peak := -200.0
	while Time.get_ticks_msec() - t0 < 1100:
		audio.update_engine(fv, true, false)
		resumed_peak = maxf(resumed_peak, _engine_peak())
		await process_frame
	peaks["resume_engine_peak_db"] = _snap(resumed_peak, 2)
	check(resumed_peak > -20.0, "Engine must resume after pause, got %.2f dB" % resumed_peak)
	check(rig.playing_count() == 3, "Resumed rig must have exactly 3 layers playing, got %d" % rig.playing_count())
	# --- Landing cuts the engine: recovery_result set -> below -60 dB after fade.
	fv.recovery_result = "SAFE_TOUCHDOWN"
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 450:
		audio.update_engine(fv, true, false)
		await process_frame
	var landing_peak := _engine_peak()
	peaks["after_landing_engine_db"] = _snap(maxf(landing_peak, -200.0), 2)
	check(landing_peak <= -60.0, "After landing Engine must be below -60 dB, got %.2f dB" % landing_peak)
	check(rig.playing_count() == 0, "Engine loops must stop after landing")
	# --- Reset cuts the engine.
	fv.recovery_result = ""
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 800:
		audio.update_engine(fv, true, false)
		await process_frame
	check(rig.playing_count() == 3, "Engine should restart for the reset test")
	audio.reset_mission_audio()
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 400:
		audio.update_engine(null, false, false)
		await process_frame
	var reset_peak := _engine_peak()
	peaks["after_reset_engine_db"] = _snap(maxf(reset_peak, -200.0), 2)
	check(reset_peak <= -60.0, "After reset Engine must be below -60 dB, got %.2f dB" % reset_peak)
	check(rig.playing_count() == 0, "Engine loops must stop after reset")
	# --- Viewed-vehicle switch: same rig, 100 ms crossfade, still 3 loops.
	var a := FakeVehicle.new()
	a.current_throttle = 1.0
	var b := FakeVehicle.new()
	b.current_throttle = 0.6
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 700:
		audio.update_engine(a, true, false)
		await process_frame
	audio.update_engine(b, true, false)
	check(rig.get_target_vehicle_id() == b.get_instance_id(), "Rig must switch target to the viewed vehicle")
	check(audio.find_children("EngineRig", "", true, false).size() == 1, "Switching vehicles must reuse the single rig")
	await wait_real(0.4, func() -> void: audio.update_engine(b, true, false))
	peaks["switch_gain_after_0_4s"] = _snap(rig.get_layer_gain(0), 3)
	check(absf(rig.get_layer_gain(0) - 0.6) < 0.08, "Switched rig must settle at the new vehicle throttle (0.6), got %.3f" % rig.get_layer_gain(0))
	check(rig.playing_count() == 3, "Switched rig must not double loops, got %d players" % rig.playing_count())
	# --- Limiter stress: everything at 100 %, all buses busy; Master must stay <= -0.3 dB.
	audio.apply_settings(100.0, 100.0, 100.0, false, 2)
	audio.set_music_scene("flight")
	await wait_real(0.5)
	audio._reset_stats()
	var stress_peak := -200.0
	t0 = Time.get_ticks_msec()
	var stress_fired := false
	while Time.get_ticks_msec() - t0 < 2200:
		audio.update_engine(a, true, false)
		if not stress_fired and Time.get_ticks_msec() - t0 > 300:
			stress_fired = true
			audio.play_event("engine.ignite")
			audio.play_event("stage.separate")
			audio.play_event("touchdown.booster")
			audio.play_event("clamps.release")
			audio.play_event("legs.deploy")
			audio.play_event("rcs.puff")
			audio.play_event("warn.new")
			audio.play_voice("success")
		stress_peak = maxf(stress_peak, _master_peak())
		await process_frame
	peaks["limiter_stress_master_peak_db"] = _snap(stress_peak, 2)
	check(stress_peak <= -0.29, "Master peak crossed the -0.3 dB limiter ceiling: %.2f dB" % stress_peak)
	results["peak_checks"] = peaks
	# Restore defaults and tidy up.
	audio.reset_mission_audio()
	await wait_real(0.2)
	SettingsStore.apply_audio()
	audio.set_music_scene("title")
	await wait_real(0.5)

# ---------------------------------------------------------------- full mission (real time)

func _capture_buses() -> Dictionary:
	var caps: Dictionary = {}
	for bus in EXPECTED_BUSES:
		var idx := _bus_idx(bus)
		var cap := AudioEffectCapture.new()
		cap.buffer_length = 1.0
		# Insert at 0 so Master keeps HardLimiter as its last effect.
		AudioServer.add_bus_effect(idx, cap, 0)
		caps[bus] = {"index": idx, "effect": cap, "ss": 0.0, "count": 0, "peak": 0.0}
	return caps

func _drain_captures(caps: Dictionary) -> void:
	for bus in EXPECTED_BUSES:
		var c: Dictionary = caps[bus]
		var cap := c["effect"] as AudioEffectCapture
		var frames := cap.get_frames_available()
		if frames <= 0:
			continue
		var buf: PackedVector2Array = cap.get_buffer(frames)
		var ss: float = float(c["ss"])
		var cnt: int = int(c["count"])
		var pk: float = float(c["peak"])
		for i in buf.size():
			var fr: Vector2 = buf[i]
			var l: float = fr.x
			var r: float = fr.y
			ss += 0.5 * (l * l + r * r)
			cnt += 1
			pk = maxf(pk, maxf(absf(l), absf(r)))
		c["ss"] = ss
		c["count"] = cnt
		c["peak"] = pk

func _bucket_stats(caps: Dictionary, master_meter_peak: float) -> Dictionary:
	var out := {"t_ms": Time.get_ticks_msec(), "peak_db": {}, "rms_db": {}}
	for bus in EXPECTED_BUSES:
		var c: Dictionary = caps[bus]
		var count: int = int(c["count"])
		var peak: float = float(c["peak"])
		var ss: float = float(c["ss"])
		var peak_db := linear_to_db(maxf(peak, 0.000001))
		var rms_db := linear_to_db(maxf(sqrt(ss / maxf(float(count), 1.0)), 0.000001))
		out["peak_db"][bus] = _snap(peak_db, 2)
		out["rms_db"][bus] = _snap(rms_db, 2)
		c["ss"] = 0.0
		c["count"] = 0
		c["peak"] = 0.0
	out["master_meter_peak_db"] = _snap(master_meter_peak, 2)
	return out

func _aggregate_buckets(buckets: Array) -> Dictionary:
	var out := {"buckets": buckets.size(), "peak_db": {}, "rms_db": {}}
	if buckets.is_empty():
		return out
	for bus in EXPECTED_BUSES:
		var peak := -200.0
		var rms_energy := 0.0
		for b in buckets:
			peak = maxf(peak, float(b["peak_db"].get(bus, -200.0)))
			var rdb := float(b["rms_db"].get(bus, -200.0))
			rms_energy += pow(10.0, rdb / 10.0)
		out["peak_db"][bus] = _snap(peak, 2)
		out["rms_db"][bus] = _snap(10.0 * log(maxf(rms_energy / float(buckets.size()), 1e-20)) / log(10.0), 2)
	return out

func _run_full_mission() -> void:
	print("AUDIO_FULL_MISSION start (real time)")
	SettingsStore.delete_file()
	SettingsStore._loaded = false
	SettingsStore.load_settings()
	SettingsStore.apply_audio()
	ProfileScript.reset_profile()
	AtmosphereScript.set_active_planet("earth")
	gm.select_mission("earth_coastal_01")
	gm.set_rocket_design(RocketDesignScript.default_design())
	audio.reset_mission_audio()
	audio.set_pause_active(false)
	var rig = audio.get_engine_rig()
	var caps := _capture_buses()
	var children_before := audio.get_child_count()
	var buckets: Array = []
	var cur := {"ss": 0.0, "count": 0, "peak": 0.0, "master_peak": -200.0}
	var master_peak_max := -200.0
	var phase_windows: Dictionary = {"title": [], "ignition": [], "maxq": [], "stage_separation": [], "booster_landing": [], "ship_landing": [], "results": []}
	var marks: Dictionary = {}
	var t_start := Time.get_ticks_msec()
	var last_bucket_ms := t_start
	var last_poll_ms := 0
	# Title: 1.5 s of title music before Launch.
	var title_end := t_start + 1600
	while Time.get_ticks_msec() < title_end:
		_drain_captures(caps)
		master_peak_max = maxf(master_peak_max, _master_peak())
		if Time.get_ticks_msec() - last_bucket_ms >= 500:
			var b := _bucket_stats(caps, master_peak_max)
			title_end += 0
			b["phase"] = "title"
			buckets.append(b)
			phase_windows["title"].append(b)
			last_bucket_ms = Time.get_ticks_msec()
		await process_frame
	# Reset event stats so the mission counts cover only the flight itself.
	audio._reset_stats()
	gm.start_mission()
	marks["mission_start_ms"] = Time.get_ticks_msec()
	var ignition_seen := false
	var ignition_bucket_until := 0
	var sep_seen := false
	var sep_until := 0
	var b_landed := false
	var b_until := 0
	var s_landed := false
	var s_until := 0
	var concluded := false
	var conclusion_ms := 0
	var results_until := 0
	var max_q := -1.0
	var max_q_ms := 0
	var mission_tick_guard := 0
	while not concluded or Time.get_ticks_msec() < results_until:
		mission_tick_guard += 1
		if mission_tick_guard > 2000000:
			check(false, "Full mission loop guard tripped")
			break
		var now := Time.get_ticks_msec()
		# Poll captures and master meter (~every frame is fine; drain each frame).
		_drain_captures(caps)
		master_peak_max = maxf(master_peak_max, _master_peak())
		if now - last_bucket_ms >= 500:
			var b := _bucket_stats(caps, master_peak_max)
			var phase := "flight"
			if now <= ignition_bucket_until:
				phase = "ignition"
			elif now <= sep_until:
				phase = "stage_separation"
			elif now <= b_until:
				phase = "booster_landing"
			elif now <= s_until:
				phase = "ship_landing"
			elif now >= conclusion_ms and now <= results_until:
				phase = "results"
			b["phase"] = phase
			b["t_rel"] = _snap(float(now - int(marks["mission_start_ms"])) / 1000.0, 2)
			buckets.append(b)
			if phase != "flight":
				phase_windows[phase].append(b)
			last_bucket_ms = now
		if now - last_poll_ms >= 20:
			last_poll_ms = now
			# Ignition detection.
			if not ignition_seen and sm.current_state == StagingManagerScript.MissionState.COUNTDOWN and is_instance_valid(gm.current_stack) and gm.current_stack.engine_ignited:
				ignition_seen = true
				ignition_bucket_until = now + 900
				marks["ignition_ms"] = now - int(marks["mission_start_ms"])
			# Max-Q detection.
			if sm.current_state == StagingManagerScript.MissionState.ASCENT and is_instance_valid(gm.current_stack):
				var q: float = float(gm.current_stack.dynamic_pressure)
				if q > max_q:
					max_q = q
					max_q_ms = now
					marks["maxq_ms"] = now - int(marks["mission_start_ms"])
					marks["maxq_pa"] = _snap(q, 1)
			# Stage separation.
			if not sep_seen and sm.current_state == StagingManagerScript.MissionState.SEPARATED_FLIGHT:
				sep_seen = true
				sep_until = now + 1200
				marks["separation_ms"] = now - int(marks["mission_start_ms"])
				marks["separation_altitude_m"] = _snap(float(sm.last_staging_altitude), 1)
				marks["separation_speed_mps"] = _snap(float(sm.last_staging_speed), 1)
			# Touchdowns.
			if not b_landed and is_instance_valid(gm.current_booster) and str(gm.current_booster.recovery_result) != "":
				b_landed = true
				b_until = now + 1200
				marks["booster_landing_ms"] = now - int(marks["mission_start_ms"])
				marks["booster_result"] = str(gm.current_booster.recovery_result)
			if not s_landed and is_instance_valid(gm.current_ship) and str(gm.current_ship.recovery_result) != "":
				s_landed = true
				s_until = now + 1200
				marks["ship_landing_ms"] = now - int(marks["mission_start_ms"])
				marks["ship_result"] = str(gm.current_ship.recovery_result)
			if not concluded and sm.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE:
				concluded = true
				conclusion_ms = now
				results_until = now + 2600
				marks["conclusion_ms"] = now - int(marks["mission_start_ms"])
		await process_frame
	var total_ms := Time.get_ticks_msec() - int(marks["mission_start_ms"])
	# Result phase buckets: results window buckets recorded during extra 2.6 s (last bucket may be partial; include).
	# Build per-phase aggregates; Max-Q from the buckets nearest max_q_ms.
	var maxq_buckets: Array = []
	for b in buckets:
		var bt: int = int(b["t_ms"])
		if bt >= max_q_ms - 250 and bt <= max_q_ms + 650:
			maxq_buckets.append(b)
	phase_windows["maxq"] = maxq_buckets
	var mission: Dictionary = {
		"ok": true,
		"mission_id": "earth_coastal_01",
		"rocket": str(gm.rocket_design.design_name) if gm.rocket_design != null else "default",
		"real_duration_s": _snap(float(total_ms) / 1000.0, 1),
		"full_success": sm.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE,
		"booster_result": str(marks.get("booster_result", "")),
		"ship_result": str(marks.get("ship_result", "")),
		"conclusion_full_success": concluded,
		"marks_ms": marks,
		"master_peak_db": _snap(master_peak_max, 2),
		"master_limit_db": -0.3,
		"phases": {},
		"voices_started": audio.voice_history.duplicate(),
		"captions": audio.caption_history.duplicate(),
		"event_counts": audio.play_counts.duplicate(),
		"new_audio_nodes": audio.get_child_count() - children_before,
	}
	for phase in ["title", "ignition", "maxq", "stage_separation", "booster_landing", "ship_landing", "results"]:
		mission["phases"][phase] = _aggregate_buckets(phase_windows[phase])
	# Checks over the full mission.
	check(str(marks.get("booster_result", "")) == "SAFE_TOUCHDOWN", "Full mission booster result: " + str(marks.get("booster_result", "")))
	check(str(marks.get("ship_result", "")) == "SAFE_TOUCHDOWN", "Full mission ship result: " + str(marks.get("ship_result", "")))
	check(concluded, "Full mission did not conclude")
	check(master_peak_max <= -0.29, "Master peak over the full mission crossed -0.3 dB: %.2f" % master_peak_max)
	check(audio.get_child_count() == children_before, "Audio nodes changed during the full mission")
	check(rig.playing_count() == 0 and _engine_peak() <= -60.0, "Engine must be silent after landing/results: peak %.2f, playing %d" % [_engine_peak(), rig.playing_count()])
	await wait_real(2.6)
	for name in ["voice.countdown_3", "voice.countdown_2", "voice.countdown_1", "voice.ignition", "voice.liftoff", "voice.stage_separation", "voice.booster_landed", "voice.ship_landed", "voice.success"]:
		check(audio.get_play_count(name) >= 1, "Full mission did not play " + name + " (history=" + str(audio.voice_history) + ")")
	check(audio.get_play_count("voice.failure") == 0, "Successful mission must not play failure")
	check(audio.get_play_count("stage.separate") == 1, "stage.separate must play once, got %d" % audio.get_play_count("stage.separate"))
	check(audio.get_play_count("clamps.release") == 1, "clamps.release must play once, got %d" % audio.get_play_count("clamps.release"))
	check(audio.get_play_count("touchdown.booster") == 1 and audio.get_play_count("touchdown.ship") == 1, "Each touchdown must play its one-shot once")
	check(audio.get_play_count("legs.deploy") == 2, "legs.deploy must fire once per vehicle, got %d" % audio.get_play_count("legs.deploy"))
	check(audio.get_play_count("engine.ignite") >= 1 and audio.get_play_count("engine.shutdown") >= 1, "Engine ignite/shutdown missing")
	print("AUDIO_FULL_MISSION done duration=%.1fs master_peak=%.2f booster=%s ship=%s voices=%s" % [float(total_ms) / 1000.0, master_peak_max, str(marks.get("booster_result", "")), str(marks.get("ship_result", "")), str(audio.voice_history)])
	results["mission"] = mission

# ---------------------------------------------------------------- results file

func _write_results() -> void:
	var out: Dictionary = {
		"generated": "2026-12-16",
		"godot": "4.7.2",
		"full_mission_measured": full_mission,
		"payload": results.get("payload", {}),
		"assets": results.get("assets", {}),
		"limiter": results.get("limiter", {}),
		"buses": results.get("buses", {}),
		"events": results.get("events", {}),
		"gameplay_scripts_using_AudioStreamPlayer": results.get("gameplay_scripts_using_AudioStreamPlayer", []),
		"settings": results.get("settings", {}),
		"event_storm": results.get("event_storm", {}),
		"voice_queue": results.get("voice_queue", {}),
		"once_callouts": results.get("once_callouts", {}),
		"results_gating": results.get("results_gating", {}),
		"peak_checks": results.get("peak_checks", {}),
		"mission": results.get("mission", null),
		"failures": failures,
	}
	# Keep a previous full-mission measurement when this is only the fast run.
	if not full_mission and results.get("mission", null) == null and FileAccess.file_exists(RESULTS_PATH):
		var prev = JSON.parse_string(FileAccess.get_file_as_string(RESULTS_PATH))
		if prev is Dictionary and (prev as Dictionary).has("mission") and prev["mission"] != null:
			out["mission"] = prev["mission"]
	var f := FileAccess.open(RESULTS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	else:
		check(false, "Could not write " + RESULTS_PATH)

# ---------------------------------------------------------------- main

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	full_mission = OS.get_cmdline_user_args().has("--full-mission")
	_backup_user_files()
	SettingsStore.delete_file()
	SettingsStore._loaded = false
	SettingsStore.load_settings()
	ProfileScript.reset_profile()
	AtmosphereScript.reset_to_earth()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await tick(3)
	await process_frame
	audio = AudioManager.instance
	check(audio != null, "AudioManager autoload/instance missing")
	if audio == null:
		finish()
		return
	gm = main.get_node("GameManager")
	sm = main.get_node("StagingManager")
	hud = main.get_node("UI/HUD")
	await wait_real(0.2)
	_check_project_and_buses()
	SettingsStore.apply_audio()
	_check_event_table()
	_check_gameplay_scripts_no_players()
	_check_assets()
	_check_settings()
	await _check_ui_and_rcs_storm()
	await _check_voice_queue_and_captions()
	await _check_legs_edge_and_once_callouts()
	await _check_results_wait_for_conclusion()
	await _check_engine_rig_and_peaks()
	if full_mission:
		await _run_full_mission()
	_write_results()
	finish()

func finish() -> void:
	_restore_user_files()
	AtmosphereScript.reset_to_earth()
	SettingsStore._loaded = false
	SettingsStore.load_settings()
	SettingsStore.apply_audio()
	if paused:
		paused = false
	if is_instance_valid(main):
		main.queue_free()
	await process_frame
	await tick(2)
	print("AUDIO_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
