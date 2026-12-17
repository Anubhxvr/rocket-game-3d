class_name UiDepth
extends RefCounted
## Round 14d: one central helper for the saved "UI detail: Simple / Advanced" setting.
##
## Simple (default) uses plain words and at most six primary numbers on the flight
## HUD. Advanced adds exact orbit/technical terms and extra detail rows. This helper
## changes labels and visibility only: physics, flight outcomes, missions and save
## data never read it. Future rounds (map, target card, docking) should use it too.
##
## Storage: the existing settings.cfg v1 key "hud_mode" ("simple" / "pro", where
## "pro" is the Advanced UI detail mode). Keeping that key means old settings files
## load unchanged and the main save version stays 3. UI detail is still settings.cfg
## version 1, separate from save.cfg.

const SIMPLE := "simple"
const ADVANCED := "advanced"
const SETTINGS_KEY := "hud_mode"
const SIMPLE_HELP := "Simple uses plain words. Advanced shows exact orbit terms and more numbers."
const SPEED_CHANGE_LEFT_DEFINITION := "How much faster or slower the ship can still go."

## Label pairs: [Simple plain word, Advanced technical word].
const LABELS := {
	"ascent_speed": ["Speed", "Surface speed"],
	"orbit_speed": ["Speed around Earth", "Orbital speed"],
	"high_point": ["High point", "Apoapsis (Ap)"],
	"low_point": ["Low point", "Periapsis (Pe)"],
	"speed_change_left": ["Speed change left", "Ship dv"],
	"speed_change_needed": ["Speed change needed", "Node dv"],
	"speed_vs_target": ["Speed vs target", "Relative velocity"],
	"closest_pass": ["Closest pass", "Time to closest approach"],
	"next_launch_window": ["Next launch window", "Transfer window"],
	"phase_lead": ["%s leads by %.0f deg", "Phase angle %.0f° / Ejection angle %.0f°"],
	# Advanced-only detail rows (plain fallback names are kept for future use).
	"orbit_period": ["Orbit time", "Orbital period"],
	"eccentricity": ["Stretch", "Eccentricity"],
	"inclination": ["Tilt", "Inclination"],
	"time_to_node": ["Time to burn", "Time to node"],
	"heat": ["Heat", "Heat"],
}

## Short plain definitions for Simple mode. Keys match LABELS.
const DEFINITIONS := {
	"speed_change_left": "How much faster or slower the ship can still go.",
}

static func is_advanced() -> bool:
	return SettingsStore.hud_mode() == "pro"

static func set_advanced(advanced: bool) -> void:
	SettingsStore.set_hud_mode("pro" if advanced else "simple")

static func mode_name() -> String:
	return ADVANCED if is_advanced() else SIMPLE

static func mode_label() -> String:
	return "Advanced" if is_advanced() else "Simple"

## Returns the current mode's label for a known key. Unknown keys pass through.
static func label(key: String) -> String:
	if not LABELS.has(key):
		return key
	var pair: Array = LABELS[key]
	return str(pair[1] if is_advanced() else pair[0])

static func phase_lead_text(body_name: String, deg: float) -> String:
	var pair: Array = LABELS["phase_lead"]
	if is_advanced():
		return str(pair[1]) % [deg, deg]
	return str(pair[0]) % [body_name, deg]

static func definition(key: String) -> String:
	return str(DEFINITIONS.get(key, ""))

## Human time: 12s, 4m 12s, 1h 42m, 38 d. Negative or invalid -> "--".
static func human_time(seconds: float) -> String:
	if not is_finite(seconds) or seconds < 0.0:
		return "--"
	var s := int(round(seconds))
	if s < 60:
		return "%ds" % s
	if s < 3600:
		return "%dm %ds" % [s / 60, s % 60]
	if s < 86400:
		return "%dh %dm" % [s / 3600, (s % 3600) / 60]
	return "%d d" % int(round(float(s) / 86400.0))

## True when an advanced-only detail row should show. `available` is false when
## the game data for the row is not known (for example heat before a reading).
static func detail_visible(available: bool = true) -> bool:
	return is_advanced() and available

## Shows or hides one advanced-only detail row. Use this for labels, bars and
## containers in the map, target card and docking in later rounds.
static func apply_detail_row(row, available: bool = true) -> bool:
	var show_it := detail_visible(available)
	if row is CanvasItem:
		(row as CanvasItem).visible = show_it
	return show_it
