class_name BootTiming
extends RefCounted
## Round 52: boot phase timestamps and pre-title decoded asset list.
## Monotonic times are milliseconds from engine tick zero (engine start).

const SAVE_PATH := "user://boot_timing.json"
const PHASE_ORDER: Array[String] = [
	"engine_start",
	"autoloads_ready",
	"project_settings_and_asset_import_checks",
	"main_scene_instantiation",
	"fonts_and_themes",
	"first_frame_drawn",
	"title_screen_shown",
	"hangar_built",
	"hangar_interactive",
	"deferred_assets_loaded",
	"game_scene_instantiated",
	"game_ready",
]

static var _base_ticks_usec: int = 0
static var _rows: Dictionary = {}
static var _assets: Dictionary = {}
static var _open_spans: Dictionary = {}
static var _span_totals: Dictionary = {}
## Round 53: per-autoload name/at/duration. Kept across reset() because
## reset() runs later in BootController._ready.
static var _autoloads: Array = []
static var _autoload_seen: Dictionary = {}
static var _title_reached: bool = false
static var _total_to_title_ms: float = -1.0
static var _last_save_path: String = ""


static func reset() -> void:
	_base_ticks_usec = Time.get_ticks_usec()
	_rows = {}
	_assets = {}
	_open_spans = {}
	_span_totals = {}
	_title_reached = false
	_total_to_title_ms = -1.0
	var ticks_ms := float(Time.get_ticks_usec()) / 1000.0
	var wall_now := Time.get_unix_time_from_system()
	_rows["engine_start"] = {
		"id": "engine_start", "at_ms": 0.0, "duration_ms": 0.0,
		"wall_unix": snappedf(wall_now - ticks_ms / 1000.0, 0.001), "detail": {"source": "engine tick zero"},
	}


static func _now_ms() -> float:
	return snappedf(float(Time.get_ticks_usec()) / 1000.0, 0.001)


static func record(phase: String, duration_ms: float = -1.0, detail: Dictionary = {}) -> void:
	var at_ms := _now_ms()
	var dur := duration_ms
	if dur < 0.0:
		dur = 0.0
		if phase == "autoloads_ready":
			dur = maxf(0.0, at_ms - float(_rows.get("engine_start", {}).get("at_ms", at_ms)))
	_rows[phase] = {
		"id": phase, "at_ms": at_ms, "duration_ms": snappedf(maxf(0.0, dur), 0.001),
		"detail": detail.duplicate(true),
	}
	if phase == "title_screen_shown":
		_title_reached = true
		var start_ms := float(_rows.get("engine_start", {}).get("at_ms", 0.0))
		_total_to_title_ms = snappedf(maxf(0.0, at_ms - start_ms), 0.001)
	print("R52_BOOT phase=%s at_ms=%.3f duration_ms=%.3f" % [phase, at_ms, float(_rows[phase]["duration_ms"])])
	save()


## Round 53: first _ready of each project autoload records its name and duration.
static func note_autoload(autoload_name: String, start_usec: int, end_usec: int) -> void:
	if autoload_name == "" or _autoload_seen.has(autoload_name):
		return
	_autoload_seen[autoload_name] = true
	var at_ms := snappedf(float(start_usec) / 1000.0, 0.001)
	var dur_ms := snappedf(maxf(0.0, float(end_usec - start_usec) / 1000.0), 0.001)
	_autoloads.append({"name": autoload_name, "at_ms": at_ms, "duration_ms": dur_ms})
	print("R52_BOOT autoload=%s at_ms=%.3f duration_ms=%.3f" % [autoload_name, at_ms, dur_ms])
	save()


static func autoload_rows() -> Array:
	return _autoloads.duplicate(true)


static func begin_span(phase: String) -> void:
	_open_spans[phase] = Time.get_ticks_usec()


static func end_span(phase: String, detail: Dictionary = {}) -> void:
	if not _open_spans.has(phase):
		return
	var elapsed := float(Time.get_ticks_usec() - int(_open_spans[phase])) / 1000.0
	_open_spans.erase(phase)
	add_span(phase, elapsed, detail)


static func add_span(phase: String, elapsed_ms: float, detail: Dictionary = {}) -> void:
	var total := float(_span_totals.get(phase, 0.0)) + maxf(0.0, elapsed_ms)
	_span_totals[phase] = total
	record(phase, total, detail)


static func note_asset(path: String, source: String = "") -> void:
	if _title_reached or path == "" or not path.begins_with("res://"):
		return
	if _assets.has(path):
		return
	_assets[path] = {"path": path, "first_at_ms": _now_ms(), "source": source}


static func title_reached() -> bool:
	return _title_reached


static func total_to_title_ms() -> float:
	return _total_to_title_ms


static func asset_count_before_title() -> int:
	return _assets.size()


static func snapshot() -> Dictionary:
	var phases: Array = []
	for id in PHASE_ORDER:
		if _rows.has(id):
			var row: Dictionary = (_rows[id] as Dictionary).duplicate(true)
			phases.append(row)
	# Round 53: true time order, even if a phase is stamped later than expected.
	phases.sort_custom(func(a, b): return float(a.at_ms) < float(b.at_ms))
	var asset_rows: Array = []
	for path in _assets.keys():
		asset_rows.append((_assets[path] as Dictionary).duplicate(true))
	asset_rows.sort_custom(func(a, b): return float(a.first_at_ms) < float(b.first_at_ms))
	return {
		"schema_version": 1,
		"round": 52,
		"clock": "Time.get_ticks_usec relative to engine tick zero",
		"engine_ticks_start_usec": _base_ticks_usec,
		"total_to_title_ms": _total_to_title_ms,
		"phases": phases,
		"autoloads": _autoloads.duplicate(true),
		"decoded_assets_before_title_count": asset_rows.size(),
		"decoded_assets_before_title": asset_rows,
		"decoded_assets_rule": "unique res:// asset/scene paths passed to a load call before title_screen_shown",
	}


static func save(path: String = SAVE_PATH) -> String:
	_last_save_path = path
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("R52_BOOT cannot write: " + path)
		return ""
	f.store_string(JSON.stringify(snapshot(), "\t"))
	f.close()
	return path


static func read_saved(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}
