class_name SettingsStore
extends RefCounted

static func _b(v) -> bool:
	return true if v else false

## One persistent settings file: user://settings.cfg (ConfigFile, version 1).
## Round 3 owns the schema; later rounds may add keys under the same file.
## Missing keys, bad values and corrupt files fall back to defaults without an
## error screen, so the game always starts.

const PATH := "user://settings.cfg"
const TMP_PATH := "user://settings.cfg.tmp"
const SECTION := "settings"
const VERSION := 1
const QUALITY_VALUES := ["low", "balanced", "high"]
const HUD_MODES := ["simple", "pro"]

static var _data: Dictionary = {}
static var _loaded: bool = false

static func default_quality() -> String:
	# Web preview defaults to Low; native iPhone and Mac default to High.
	return "low" if OS.has_feature("web") else "high"

static func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"quality": default_quality(),
		"hud_mode": "simple",
		"master": 80.0,
		"music": 70.0,
		"sfx": 80.0,
		"mute": false,
		"camera_shake": true,
		"haptics": true,
		"reduce_motion": false,
		"hints_seen": [],
	}

static func _to_float(value, fallback: float) -> float:
	if value is float or value is int:
		return float(value)
	if value is String:
		var s := str(value).strip_edges()
		if s.is_valid_float():
			return s.to_float()
	return fallback

static func _to_bool(value, fallback: bool) -> bool:
	if value is bool:
		return _b(value)
	if value is int or value is float:
		return int(value) != 0
	if value is String:
		var s := str(value).strip_edges().to_lower()
		if s in ["true", "1", "yes", "on"]:
			return true
		if s in ["false", "0", "no", "off"]:
			return false
	return fallback

static func _sanitize_hints(value) -> Array:
	var out: Array = []
	var raw: Array = []
	if value is Array:
		raw = value
	elif value is PackedStringArray:
		raw = Array(value)
	elif value is String:
		raw = Array(str(value).split(",", false))
	for item in raw:
		var id := str(item).strip_edges()
		if id != "" and not out.has(id):
			out.append(id)
	return out

static func sanitize(raw) -> Dictionary:
	var d := defaults()
	if not (raw is Dictionary):
		return d
	var src: Dictionary = raw
	if src.has("quality"):
		var q := str(src.get("quality", "")).strip_edges().to_lower()
		if QUALITY_VALUES.has(q):
			d["quality"] = q
	if src.has("hud_mode"):
		var hm := str(src.get("hud_mode", "")).strip_edges().to_lower()
		if HUD_MODES.has(hm):
			d["hud_mode"] = hm
	for key in ["master", "music", "sfx"]:
		if src.has(key):
			d[key] = clampf(_to_float(src.get(key), float(d[key])), 0.0, 100.0)
	if src.has("mute"):
		d["mute"] = _to_bool(src.get("mute"), _b(d["mute"]))
	if src.has("camera_shake"):
		d["camera_shake"] = _to_bool(src.get("camera_shake"), _b(d["camera_shake"]))
	if src.has("haptics"):
		d["haptics"] = _to_bool(src.get("haptics"), _b(d["haptics"]))
	if src.has("reduce_motion"):
		d["reduce_motion"] = _to_bool(src.get("reduce_motion"), _b(d["reduce_motion"]))
	if src.has("hints_seen"):
		d["hints_seen"] = _sanitize_hints(src.get("hints_seen"))
	d["version"] = VERSION
	return d

static func load_settings(force: bool = false) -> Dictionary:
	if _loaded and not force:
		return _data
	_loaded = true
	var cfg := ConfigFile.new()
	var err := cfg.load(PATH)
	if err != OK:
		_data = defaults()
		return _data
	var raw := {}
	if cfg.has_section(SECTION):
		for key in cfg.get_section_keys(SECTION):
			raw[key] = cfg.get_value(SECTION, key)
	_data = sanitize(raw)
	return _data

static func reload() -> Dictionary:
	return load_settings(true)

static func get_value(key: String, fallback = null):
	var d := load_settings()
	if d.has(key):
		return d[key]
	return fallback

static func save_settings() -> bool:
	var cfg := ConfigFile.new()
	var d := load_settings()
	for key in d.keys():
		cfg.set_value(SECTION, key, d[key])
	# Safe save: write a temp file, then rename over the old one. On web this is
	# what makes user:// writes reach IndexedDB before the page is closed or reloaded.
	var err := cfg.save(TMP_PATH)
	if err != OK:
		return cfg.save(PATH) == OK
	var dir := DirAccess.open("user://")
	if dir:
		var rename_err := dir.rename(TMP_PATH.get_file(), PATH.get_file())
		if rename_err == OK:
			return true
	var direct_ok := cfg.save(PATH) == OK
	if dir:
		dir.remove(TMP_PATH.get_file())
	return direct_ok

static func set_value(key: String, value) -> void:
	var d := load_settings()
	d[key] = value
	_data = sanitize(d)
	save_settings()

static func reset_to_defaults() -> void:
	_data = defaults()
	save_settings()

static func delete_file() -> void:
	_data = defaults()
	_loaded = true
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	if FileAccess.file_exists(TMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PATH))

static func quality() -> String:
	return str(get_value("quality", default_quality()))

static func set_quality(value: String) -> void:
	set_value("quality", str(value).to_lower())

static func quality_tier() -> int:
	match quality():
		"low":
			return QualityTier.Tier.LOW
		"balanced":
			return QualityTier.Tier.BALANCED
		_:
			return QualityTier.Tier.HIGH

## Round 14d: "pro" is the Advanced UI detail mode. Keep this key so existing
## settings.cfg files load unchanged (see scripts/ui_depth.gd).
static func hud_mode() -> String:
	return str(get_value("hud_mode", "simple"))

static func set_hud_mode(mode: String) -> void:
	set_value("hud_mode", "pro" if str(mode).to_lower() == "pro" else "simple")

static func hints_seen() -> Array:
	var v = get_value("hints_seen", [])
	if v is Array:
		return v
	return []

static func has_seen_hint(hint_id: String) -> bool:
	return hints_seen().has(hint_id)

static func mark_hint_seen(hint_id: String) -> void:
	var seen: Array = hints_seen().duplicate()
	if not seen.has(hint_id):
		seen.append(hint_id)
		set_value("hints_seen", seen)
		_mirror_hints_to_save()

static func clear_hints() -> void:
	set_value("hints_seen", [])
	_mirror_hints_to_save()

## Round 8: hint state lives in both settings.cfg v1 and save.cfg. Only mirror
## when save.cfg already exists so legacy import still works on first boot.
static func _mirror_hints_to_save() -> void:
	if not FileAccess.file_exists("user://save.cfg"):
		return
	var save_script = load("res://scripts/save_store.gd")
	if save_script != null:
		save_script.set_hints_seen(hints_seen())

static func haptics_enabled() -> bool:
	return _b(get_value("haptics", true))

static func set_haptics(value: bool) -> void:
	set_value("haptics", _b(value))

static func reduce_motion() -> bool:
	return _b(get_value("reduce_motion", false))

static func set_reduce_motion(value: bool) -> void:
	set_value("reduce_motion", _b(value))

## Round 4: round 3 keys master/music/sfx (0..100 %) + mute drive the six-bus mix.
## "Effects" trims SFX, Engine, UI and Voice together from their layout trims.
static func apply_audio() -> void:
	var audio = AudioManager.instance
	if audio == null:
		return
	var master_pct := float(get_value("master", 80.0))
	var music_pct := float(get_value("music", 70.0))
	var effects_pct := float(get_value("sfx", 80.0))
	var muted := _b(get_value("mute", false))
	audio.master_volume = clampf(master_pct / 100.0, 0.0, 1.0)
	audio.music_volume = clampf(music_pct / 100.0, 0.0, 1.0)
	audio.sfx_volume = clampf(effects_pct / 100.0, 0.0, 1.0)
	audio.is_muted = muted
	if audio.has_method("apply_settings"):
		audio.apply_settings(master_pct, music_pct, effects_pct, muted, quality_tier())
	else:
		audio.set_mute(muted)
