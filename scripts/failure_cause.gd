class_name FailureCause
extends RefCounted
## Round 12: one fixed table maps failure telemetry to ONE primary cause for
## the failure debrief. Pure data and static functions; no scene dependencies.
## Calm copy only: no exclamation marks, no blame.

const DEFAULT_LANDING_LIMIT_MPS := 8.0
const DEFAULT_LANDING_LIMIT_M := 30.0

## Ordered mapping table. The first matching row wins. Each row carries the
## cause id, the primary telemetry key it reads (for tests/debrief), its calm
## title, one plain sentence and one short hint that names a real control.
const RULES := [
	{
		"id": "crew_loss", "primary_key": "crew_lost", "title": "Crew lost",
		"sentence": "A crewed stage was lost before the mission could finish.",
		"hint": "Keep AUTOPILOT on for the landing burn and press STAGE only when the cue shows.",
	},
	{
		"id": "time_limit", "primary_key": "time_limit", "title": "Out of time",
		"sentence": "The mission ran past its time limit before the objective was complete.",
		"hint": "Use the time-warp control on the orbit map to reach the next event faster.",
	},
	{
		"id": "launch_failure", "primary_key": "stack_failure", "title": "Launch failed",
		"sentence": "The stack did not complete its ascent after launch.",
		"hint": "Tap THR + to hold full throttle and check TWR is 1.05 or more before launch.",
	},
	{
		"id": "heat_failure", "primary_key": "heat_exceeded", "title": "Heat limit",
		"sentence": "The vehicle passed its heat limit during entry.",
		"hint": "Deorbit with a higher periapsis and keep the entry shallow until the glow fades.",
	},
	{
		"id": "missed_capture", "primary_key": "missed_capture", "title": "Capture missed",
		"sentence": "The ship did not reach a stable orbit or capture.",
		"hint": "Turn on AUTOPILOT for the burn, or press the burn button on the orbit map.",
	},
	{
		"id": "out_of_fuel", "primary_key": "out_of_fuel", "title": "Out of propellant",
		"sentence": "The tanks ran dry before the burn or landing could finish.",
		"hint": "Tap AUTOPILOT for the descent burn and keep THR + steady to save propellant.",
	},
	{
		"id": "impact_speed", "primary_key": "impact_speed", "title": "Hard landing",
		"sentence": "The vehicle touched down faster than its landing limit.",
		"hint": "Tap THR + earlier on descent and keep vertical speed under the landing limit.",
	},
	{
		"id": "landing_failure", "primary_key": "landing_failure", "title": "Missed landing area",
		"sentence": "The vehicle came down outside the recovery platform.",
		"hint": "Hold SAS on and steer back over the platform before the last braking burn.",
	},
	{
		"id": "off_course", "primary_key": "off_course", "title": "Off course",
		"sentence": "The flight drifted away from the planned path and could not recover.",
		"hint": "Use the steer pad gently to follow the orbit map marker and keep SAS on.",
	},
	{
		"id": "recovery_failed", "primary_key": "recovery_failed", "title": "Recovery failed",
		"sentence": "A stage did not finish its recovery after separation.",
		"hint": "Tap AUTOPILOT as soon as the stage separates and watch the HUD warning line.",
	},
	{
		"id": "flight_failure", "primary_key": "flight_failure", "title": "Flight ended",
		"sentence": "The flight ended before the objective was complete.",
		"hint": "Press Retry from launch and try the same phase again.",
	},
]

const ASSIST_PHASES := ["ascent", "staging", "orbit_insertion", "coast", "landing"]

## Deterministic coach tips for phases where autopilot assist is not offered.
const COACH_TIPS := {
	"pad": "Tap CONTINUE on the Title screen to launch, then wait for the countdown.",
	"max_q": "Keep AUTOPILOT on through Max-Q, or hold the steer pad steady until the cue clears.",
	"transfer_burn": "Open the FLEET panel and use the burn button after docking.",
	"arrival": "Use the FLEET panel arrival card; no landing input is needed.",
	"docking": "In the FLEET dock panel keep closing under 0.10 m/s and angle under 1.0 deg, or use AUTO.",
}


static func cause_ids() -> Array:
	var out: Array = []
	for row in RULES:
		out.append(str(row.id))
	return out


static func get_rule(cause_id: String) -> Dictionary:
	for row in RULES:
		if str(row.id) == cause_id:
			return (row as Dictionary).duplicate(true)
	return {}


static func _s(value) -> String:
	if value == null:
		return ""
	return str(value).strip_edges().to_upper()


static func _b(value) -> bool:
	return true if value else false


static func _num(telemetry: Dictionary, keys: Array, fallback: float = NAN) -> float:
	for k in keys:
		if not telemetry.has(k):
			continue
		var v = telemetry[k]
		if v is int or v is float:
			var f := float(v)
			if is_finite(f):
				return f
	return fallback


static func _has_num(telemetry: Dictionary, keys: Array) -> bool:
	var f := _num(telemetry, keys, NAN)
	return is_finite(f)


static func _fmt(value: float) -> String:
	if absf(value - roundf(value)) < 0.05:
		return "%d" % int(roundf(value))
	return "%.1f" % value


static func _reason_blob(telemetry: Dictionary) -> String:
	var parts: Array = []
	for k in ["reason", "fail_state", "cause", "failure_cause", "booster_cause", "ship_cause", "state"]:
		var s := _s(telemetry.get(k, ""))
		if s != "":
			parts.append(s)
	return " ".join(PackedStringArray(parts))


static func _contains_any(blob: String, tokens: Array) -> bool:
	for tok in tokens:
		if blob.find(str(tok)) >= 0:
			return true
	return false


## Normalised signal view of the telemetry for the ordered table.
static func _signals(telemetry: Dictionary) -> Dictionary:
	var blob := _reason_blob(telemetry)
	var phases := _s(telemetry.get("stage", "")) + " " + _s(telemetry.get("phase", ""))
	var impact := _num(telemetry, ["impact_speed_mps", "impact_speed", "touchdown_speed_mps"])
	var v_speed := _num(telemetry, ["vertical_speed_mps", "vert_speed_mps", "vert_speed"])
	var speed := impact if is_finite(impact) else v_speed
	var limit := _num(telemetry, ["landing_limit_mps", "landing_limit"], DEFAULT_LANDING_LIMIT_MPS)
	var prop_left := _num(telemetry, ["propellant_left_kg", "fuel_kg", "fuel"])
	var dv_left := _num(telemetry, ["delta_v_left_mps", "dv_left_mps"])
	var time_s := _num(telemetry, ["time_s", "elapsed_s", "elapsed_time"])
	var time_limit := _num(telemetry, ["time_limit_s", "time_limit"])
	var raised_heat := _num(telemetry, ["heat_level", "max_heat", "peak_heat"])
	var sig := {
		"crew_lost": _b(telemetry.get("crew_lost", false)) or _contains_any(blob + " " + phases, ["CREW"]),
		"time_limit": _b(telemetry.get("time_limit_exceeded", false)) or _contains_any(blob, ["TIME_LIMIT", "TIMEOUT", "TIME LIMIT"])
			or (is_finite(time_s) and is_finite(time_limit) and time_limit > 0.0 and time_s >= time_limit - 0.5),
		"stack_failure": _b(telemetry.get("stack_failure", false)) or _contains_any(blob, ["LAUNCH_FAILED", "IGNITION_FAILED", "VEHICLE_LOST", "ASCENT_FAILED"]) or _b(telemetry.get("launch_failed", false)),
		"heat_exceeded": _b(telemetry.get("heat_exceeded", false)) or _contains_any(blob, ["HEAT", "PLASMA", "BURNUP"])
			or (is_finite(raised_heat) and raised_heat >= 100.0),
		"missed_capture": _b(telemetry.get("missed_capture", false)) or _contains_any(blob, ["MISSED_CAPTURE", "CAPTURE_FAILED", "ORBIT_FAILED", "NO_CAPTURE", "NO_ORBIT", "ORBIT_NOT_STABLE"]),
		"out_of_fuel": _b(telemetry.get("out_of_fuel", false)) or _contains_any(blob, ["OUT_OF_FUEL", "NO_FUEL", "FUEL_DEPLETED"])
			or (is_finite(prop_left) and prop_left <= 0.5 and (_contains_any(blob, ["RECOVERY", "LANDING", "ORBIT", "FAILED"]) or _b(telemetry.get("failed", false))))
			or (is_finite(dv_left) and dv_left <= 0.5 and _contains_any(blob, ["FAILED", "RECOVERY", "LANDING", "ORBIT"])),
		"impact_speed": (is_finite(speed) and is_finite(limit) and speed > limit) or _b(telemetry.get("crashed", false)) or _contains_any(blob, ["CRASH", "HARD_LANDING", "IMPACT"]),
		"landing_failure": _contains_any(blob, ["LANDING_FAILED", "LANDING_FAILURE", "MISSED_PLATFORM", "OFF_PLATFORM", "LANDING_FAIL", "WRONG_PLATFORM", "PLATFORM_MISS"])
			or (is_finite(_num(telemetry, ["distance_m", "landing_error_m"])) and is_finite(_num(telemetry, ["landing_limit_m"])) and _num(telemetry, ["distance_m", "landing_error_m"]) > _num(telemetry, ["landing_limit_m"])),
		"off_course": _b(telemetry.get("off_course", false)) or _contains_any(blob, ["OFF_COURSE", "OFF_COURSE", "DRIFT", "WRONG_ORBIT"]),
		"recovery_failed": _contains_any(blob, ["RECOVERY_FAILED", "RECOVERY FAILED", "STAGE_FAILED"]) or (not _b(telemetry.get("booster_ok", true)) and _b(telemetry.get("failure", false))) or (not _b(telemetry.get("ship_ok", true)) and _b(telemetry.get("failure", false))),
	}
	return sig


static func _numbers_for(cause_id: String, t: Dictionary) -> Array:
	var out: Array = []
	var impact := _num(t, ["impact_speed_mps", "impact_speed", "touchdown_speed_mps"])
	var v_speed := _num(t, ["vertical_speed_mps", "vert_speed_mps", "vert_speed"])
	var speed := impact if is_finite(impact) else v_speed
	var limit := _num(t, ["landing_limit_mps", "landing_limit"], DEFAULT_LANDING_LIMIT_MPS)
	var time_s := _num(t, ["time_s", "elapsed_s", "elapsed_time"])
	var prop_left := _num(t, ["propellant_left_kg", "fuel_kg", "fuel"])
	var dv_left := _num(t, ["delta_v_left_mps", "dv_left_mps"])
	match cause_id:
		"crew_loss":
			out.append("Crewed stage lost")
			if is_finite(time_s):
				out.append("T+ %s s" % _fmt(time_s))
		"time_limit":
			if is_finite(time_s):
				out.append("Elapsed %s s" % _fmt(time_s))
			var tl := _num(t, ["time_limit_s", "time_limit"])
			if is_finite(tl):
				out.append("Time limit %s s" % _fmt(tl))
		"launch_failure", "ascent_failure":
			var stage := str(t.get("stage", t.get("vehicle", ""))).strip_edges()
			if stage != "":
				out.append("Stage %s" % stage)
			if is_finite(time_s):
				out.append("T+ %s s" % _fmt(time_s))
			if is_finite(prop_left):
				out.append("Propellant left %s kg" % _fmt(prop_left))
		"heat_failure":
			var heat := _num(t, ["heat_level", "max_heat", "peak_heat"])
			if is_finite(heat):
				out.append("Peak heat %s %%" % _fmt(heat))
			var hlim := _num(t, ["heat_limit", "max_heat_limit"])
			if is_finite(hlim):
				out.append("Heat limit %s %%" % _fmt(hlim))
		"missed_capture":
			var apo := _num(t, ["orbit_apo_km", "apoapsis_km", "apo_km"])
			var target := _num(t, ["target_alt_km", "target_altitude_km"])
			if is_finite(apo):
				out.append("Apoapsis %s km" % _fmt(apo))
			if is_finite(target):
				out.append("Target %s km" % _fmt(target))
			if is_finite(dv_left):
				out.append("Delta-v left %s m/s" % _fmt(dv_left))
		"out_of_fuel":
			if is_finite(dv_left):
				out.append("Delta-v left %s m/s" % _fmt(dv_left))
			if is_finite(prop_left):
				out.append("Propellant left %s kg" % _fmt(prop_left))
		"impact_speed":
			if is_finite(speed):
				out.append("Speed at impact %s m/s" % _fmt(speed))
			if is_finite(limit):
				out.append("Landing limit %s m/s" % _fmt(limit))
			if is_finite(_num(t, ["horizontal_speed_mps"])):
				out.append("Horizontal speed %s m/s" % _fmt(_num(t, ["horizontal_speed_mps"])))
		"landing_failure":
			var dist := _num(t, ["distance_m", "landing_error_m"])
			if is_finite(dist):
				out.append("Distance from platform %s m" % _fmt(dist))
			var dlim := _num(t, ["landing_limit_m"], DEFAULT_LANDING_LIMIT_M)
			if is_finite(dist):
				out.append("Landing limit %s m" % _fmt(dlim))
		"off_course":
			var err := _num(t, ["distance_m", "off_course_m", "cross_track_m"])
			if is_finite(err):
				out.append("Off course %s km" % _fmt(err / 1000.0))
			if is_finite(prop_left):
				out.append("Propellant left %s kg" % _fmt(prop_left))
		"recovery_failed":
			if not _b(t.get("booster_ok", true)) and _b(t.has("booster_ok")):
				out.append("Booster failed")
			if not _b(t.get("ship_ok", true)) and _b(t.has("ship_ok")):
				out.append("Starship failed")
			if is_finite(prop_left):
				out.append("Propellant left %s kg" % _fmt(prop_left))
			if is_finite(time_s):
				out.append("T+ %s s" % _fmt(time_s))
		_:
			if is_finite(time_s):
				out.append("T+ %s s" % _fmt(time_s))
	if out.is_empty():
		# Keep the debrief honest: if no number exists, state the phase only.
		var ph := str(t.get("phase", "")).strip_edges()
		if ph != "":
			out.append("Phase %s" % ph)
	return out


## Primary cause + calm copy + key numbers + one hint from the fixed table.
static func classify(telemetry: Dictionary) -> Dictionary:
	var t: Dictionary = telemetry if telemetry is Dictionary else {}
	var sig := _signals(t)
	for row in RULES:
		var r: Dictionary = row
		var key := str(r.primary_key)
		if key == "flight_failure":
			break
		if bool(sig.get(key, false)):
			var cid := str(r.id)
			return {
				"cause_id": cid,
				"title": str(r.title),
				"sentence": str(r.sentence),
				"numbers": _numbers_for(cid, t),
				"hint": str(r.hint),
				"primary_key": key,
			}
	var fallback: Dictionary = RULES[RULES.size() - 1]
	return {
		"cause_id": str(fallback.id),
		"title": str(fallback.title),
		"sentence": str(fallback.sentence),
		"numbers": _numbers_for(str(fallback.id), t),
		"hint": str(fallback.hint),
		"primary_key": str(fallback.primary_key),
	}


static func assist_available(phase: String) -> bool:
	return ASSIST_PHASES.has(str(phase).strip_edges().to_lower())


## One offer after the third consecutive failure at the same phase: an
## autopilot assist where autopilot exists for that phase, otherwise a coach tip.
static func offer_for(mission_id: String, phase: String) -> Dictionary:
	var ph := str(phase).strip_edges().to_lower()
	if ph == "":
		ph = "ascent"
	if assist_available(ph):
		return {
			"kind": "assist",
			"label": "Offer: autopilot assist",
			"text": "Autopilot assist is ready for %s: tap AUTOPILOT to let it fly this phase once." % ph.replace("_", " "),
		}
	var tip := str(COACH_TIPS.get(ph, "Tap AUTOPILOT on for this phase and watch the HUD warning line."))
	return {
		"kind": "coach",
		"label": "Offer: quick tip",
		"text": tip,
	}
