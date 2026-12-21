extends RefCounted
## Round 47: shared slow idle camera drift for the hangar and title screen.
## All motion is added from the pose at drift start, so stopping never jumps.
## The accessibility setting key is settings.cfg "reduce_motion".

const SettingsStoreScript = preload("res://scripts/settings_store.gd")

const REDUCE_MOTION_KEY := "reduce_motion"
const IDLE_DELAY_S := 8.0
const MAX_ANGULAR_SPEED_RAD_S := 0.012
const HANGAR_YAW_SPEED_RAD_S := 0.012
const TITLE_YAW_SPEED_RAD_S := 0.008
const MAX_STEP_DELTA_S := 0.25

## Test-only override, false in normal play, to exercise drift math headless.
static var test_force_runtime: bool = false

static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless" or OS.has_feature("headless")

static func reduce_motion_enabled() -> bool:
	return SettingsStoreScript.reduce_motion()

static func runtime_allowed() -> bool:
	return (test_force_runtime or not is_headless()) and not reduce_motion_enabled()

## One pure timer/motion step. Starting the drift uses the whole idle step, so
## the first movement happens on the next frame after the delay.
static func step(wait_s: float, active: bool, delta: float, speed_rad_s: float) -> Dictionary:
	var out := {"wait_s": wait_s, "active": active, "yaw_rad": 0.0}
	if delta <= 0.0:
		return out
	if active:
		var dt: float = minf(delta, MAX_STEP_DELTA_S)
		out["yaw_rad"] = minf(speed_rad_s, MAX_ANGULAR_SPEED_RAD_S) * dt
		return out
	out["wait_s"] = wait_s + delta
	if float(out["wait_s"]) >= IDLE_DELAY_S:
		out["wait_s"] = 0.0
		out["active"] = true
		out["yaw_rad"] = 0.0
	return out
