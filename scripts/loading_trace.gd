class_name LoadingTrace
extends RefCounted
## Round 14c startup/loading timestamps. Monotonic clock, relative milliseconds.
## Writes user://loading_trace.json or the path in AETHER_TRACE_PATH.

static var start_usec: int = 0
static var events: Array = []
static var steps: Array = []
static var meta: Dictionary = {}


static func reset() -> void:
	start_usec = Time.get_ticks_usec()
	events = []
	steps = []
	meta = {}


static func mark(event_name: String, data: Dictionary = {}) -> void:
	if start_usec == 0:
		start_usec = Time.get_ticks_usec()
	var row: Dictionary = {"event": event_name, "t_ms": snappedf(float(Time.get_ticks_usec() - start_usec) / 1000.0, 0.001)}
	if not data.is_empty():
		row["data"] = data.duplicate(true)
	events.append(row)


static func record_step(index: int, step_id: String, label: String, weight: float, start_usec_local: int, end_usec_local: int, percent: float, detail: String = "") -> void:
	var row: Dictionary = {
		"index": index,
		"id": step_id,
		"label": label,
		"weight": weight,
		"duration_ms": snappedf(float(end_usec_local - start_usec_local) / 1000.0, 0.001),
		"percent": snappedf(percent, 0.01),
	}
	if detail != "":
		row["detail"] = detail
	steps.append(row)


static func snapshot() -> Dictionary:
	return {
		"events": events.duplicate(true),
		"steps": steps.duplicate(true),
		"meta": meta.duplicate(true),
	}


static func save_trace(path: String = "") -> String:
	var dst := path
	if dst == "":
		dst = OS.get_environment("AETHER_TRACE_PATH")
	if dst == "":
		dst = "user://loading_trace.json"
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		push_warning("AETHER_LOADING_TRACE cannot write: " + dst)
		return ""
	f.store_string(JSON.stringify(snapshot(), "\t"))
	f.close()
	return dst
