class_name PerfFlightCounters
extends RefCounted
## Round 35 probe-only counters. Disabled in normal play and never loaded at boot.
## "alloc" counts logical script constructions (Dictionary, Array, formatted strings).

static var enabled: bool = false
static var usec: Dictionary = {}
static var allocs: Dictionary = {}
static var frames: int = 0

static func reset() -> void:
	usec.clear()
	allocs.clear()
	frames = 0

static func start() -> int:
	return Time.get_ticks_usec() if enabled else 0

static func add_usec(key: String, t0: int) -> void:
	if enabled:
		usec[key] = int(usec.get(key, 0)) + (Time.get_ticks_usec() - t0)

static func add_alloc(key: String, n: int = 1) -> void:
	if enabled:
		allocs[key] = int(allocs.get(key, 0)) + n

static func end_frame() -> void:
	if enabled:
		frames += 1
