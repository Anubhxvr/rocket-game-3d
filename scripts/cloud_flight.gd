class_name CloudFlight
extends Node
## Round 16 visual/audio state for cloud fly-through. Pure state machine fed by
## CloudDensity.sample(); timing constants come from CloudDB. No gameplay drag
## logic lives here (R16c owns drag).

const CloudDBScript = preload("res://scripts/cloud_db.gd")
const CloudDensityScript = preload("res://scripts/cloud_density.gd")

var density: float = 0.0
var buffer: float = 0.0
var deck_id: String = ""
var alt: float = 0.0
var wetness: float = 0.0
var whiteout: float = 0.0
var fog: float = 0.0
var trauma: float = 0.0
var audio: float = 0.0
var rush_gain: float = 0.0
var lowpass_hz: float = CloudDBScript.LOWPASS_OPEN_HZ
var droplets: int = 0
var frost: float = 0.0
var reentry_glow: float = 0.0
var in_cloud: bool = false
var just_entered: bool = false
var just_exited: bool = false
var reduced_motion: bool = false
var tier: int = QualityTier.Tier.HIGH
var world_id: String = "earth"
var sim_time: float = 0.0
var v_rel: float = 0.0
var last_sample: Dictionary = {}

func reset() -> void:
	density = 0.0
	buffer = 0.0
	deck_id = ""
	alt = 0.0
	wetness = 0.0
	whiteout = 0.0
	fog = 0.0
	trauma = 0.0
	audio = 0.0
	rush_gain = 0.0
	lowpass_hz = CloudDBScript.LOWPASS_OPEN_HZ
	droplets = 0
	frost = 0.0
	reentry_glow = 0.0
	in_cloud = false
	just_entered = false
	just_exited = false
	reduced_motion = false
	last_sample = {}

func _rate_for_update(current: float, target: float, up_rate: float, down_rate: float, delta: float) -> float:
	if target >= current:
		return move_toward(current, target, up_rate * delta)
	return move_toward(current, target, down_rate * delta)

## Step visual state. `position` is in deck-local metres (y = altitude ASL).
func step(delta: float, p_world_id: String, position: Vector3, p_sim_time: float, p_v_rel: float, p_tier: int, p_reduced: bool = false) -> Dictionary:
	world_id = p_world_id
	tier = clampi(int(p_tier), QualityTier.Tier.LOW, QualityTier.Tier.HIGH)
	sim_time = p_sim_time
	v_rel = maxf(p_v_rel, 0.0)
	reduced_motion = p_reduced
	var info: Dictionary = CloudDensityScript.sample(world_id, position, sim_time, v_rel, tier)
	last_sample = info
	var was_in := in_cloud
	density = clampf(float(info.get("density", 0.0)), 0.0, 1.0)
	deck_id = str(info.get("deck_id", ""))
	alt = float(info.get("alt", 0.0))
	in_cloud = density >= CloudDBScript.ENTRY_DENSITY
	just_entered = in_cloud and not was_in
	just_exited = not in_cloud and was_in
	# Density buffer tracks the cloud smoothly; trauma target is 0.40 * buffer.
	var buf_target := density
	buffer = _rate_for_update(buffer, buf_target, 4.0, 2.0, delta)
	# Fog: 0 -> 0.6 in 1.5 s, and back to 0 in 1.5 s.
	var fog_target := float(info.get("fog", 0.0))
	var fog_rate := CloudDBScript.FOG_MAX / CloudDBScript.FOG_TIME_S
	fog = move_toward(fog, fog_target, fog_rate * delta)
	# Engine low-pass: 18 kHz -> 2.2 kHz in 0.25 s; exit <= 1.0 s.
	var lp_closed := CloudDBScript.LOWPASS_CLOSED_HZ
	var lp_open := CloudDBScript.LOWPASS_OPEN_HZ
	if in_cloud:
		var lp_in_rate := (lp_open - lp_closed) / CloudDBScript.LOWPASS_IN_S
		lowpass_hz = move_toward(lowpass_hz, lp_closed, lp_in_rate * delta)
	else:
		var lp_out_rate := (lp_open - lp_closed) / CloudDBScript.LOWPASS_OUT_S
		lowpass_hz = move_toward(lowpass_hz, lp_open, lp_out_rate * delta)
	# Rush gain: High 0.25, Balanced 0.15, Low 0; 0.25 s in, <= 1 s out.
	var rush_target := float(CloudDBScript.RUSH_GAINS.get(CloudDBScript.tier_key(tier), 0.0)) * smoothstep(CloudDBScript.ENTRY_DENSITY, 0.9, density)
	var max_gain := maxf(float(CloudDBScript.RUSH_GAINS.get("high", 0.25)), 0.001)
	var rush_in_rate := max_gain / CloudDBScript.RUSH_IN_S
	var rush_out_rate := max_gain / CloudDBScript.LOWPASS_OUT_S
	rush_gain = _rate_for_update(rush_gain, rush_target, rush_in_rate, rush_out_rate, delta)
	audio = rush_gain
	# Whiteout: ramp in quickly, leave to 0 within 0.8 s (Low flat 0.20).
	var wo_target := float(info.get("whiteout", 0.0))
	var cap := float(CloudDBScript.WHITEOUT_CAPS.get(CloudDBScript.tier_key(tier), 0.55))
	var wo_in_rate := cap / 0.25
	var wo_out_rate := cap / CloudDBScript.WHITEOUT_OUT_S
	whiteout = _rate_for_update(whiteout, wo_target, wo_in_rate, wo_out_rate, delta)
	# Cloud trauma: 0.40 * buffer; exit to 0 within 1.2 s; reduced motion -> 0.
	var trauma_target := CloudDBScript.TRAUMA_MAX * clampf(buffer, 0.0, 1.0)
	if reduced_motion:
		trauma = 0.0
		buffer = 0.0
	else:
		var trauma_in_rate := CloudDBScript.TRAUMA_MAX / 0.25
		var trauma_out_rate := CloudDBScript.TRAUMA_MAX / CloudDBScript.TRAUMA_OUT_S
		trauma = _rate_for_update(trauma, trauma_target, trauma_in_rate, trauma_out_rate, delta)
	# Wetness rises quickly in cloud, then dries at exactly 0.05/s.
	var wet_target := clampf(float(info.get("wetness", 0.0)), 0.0, 1.0)
	if wet_target >= wetness:
		wetness = move_toward(wetness, wet_target, 1.5 * delta)
	else:
		wetness = move_toward(wetness, wet_target, CloudDBScript.WETNESS_DRY_PER_S * delta)
	droplets = int(info.get("droplets", 0))
	if droplets <= 0 and wetness > 0.01:
		droplets = clampi(int(round(16.0 + 16.0 * wetness)), 16, 32)
	frost = float(info.get("frost", 0.0))
	reentry_glow = clampf(smoothstep(0.35, 0.9, density) * (0.55 + 0.45 * wetness), 0.0, 1.0)
	return info

func current_state() -> Dictionary:
	return {
		"density": density, "buffer": buffer, "deck_id": deck_id, "alt": alt,
		"wetness": wetness, "whiteout": whiteout, "fog": fog, "trauma": trauma,
		"audio": audio, "rush_gain": rush_gain, "lowpass_hz": lowpass_hz,
		"droplets": droplets, "frost": frost, "reentry_glow": reentry_glow,
		"in_cloud": in_cloud, "just_entered": just_entered, "just_exited": just_exited,
		"tier": tier, "world_id": world_id,
	}
