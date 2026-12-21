class_name CloudDB
extends RefCounted
const FillSwitchScript = preload("res://scripts/fill_switches.gd")
## Round 15 cloud data only. One row per world, tier layer table, R16 deck
## table, 64 km tile and whiteout caps. All cloud colours live here as hex;
## no other cloud file contains a colour literal.

const WORLD_ORDER := ["mercury", "venus", "earth", "moon", "mars", "jupiter", "saturn", "uranus", "neptune"]

## Layer 1 shell radii as multiples of the planet radius.
const SHELL_RADII := [1.010, 1.022]
const ALT_FADE_MIN_M := 8000.0
const ALT_FADE_MAX_M := 35000.0
# Round 23 Intel High path: one shell and no erosion detail below orbit; the
# second shell and detail return above ~65 km. Other GPUs keep both shells.
const WEAK_SECOND_SHELL_ALT_M := 65000.0
const DECK_TILE_KM := 64.0
const DECK_OUTER_FADE_M := 4000.0
const DECK_NEAR_FADE_M := 800.0
const DECK_GEOM_FADE_M := 400.0
const DECK_VISIBLE_MARGIN_M := 2500.0
const PUFF_ATLAS_PATH := "res://assets/clouds/puff_atlas.webp"
const PUFF_ATLAS_LOW_PATH := "res://assets/clouds/puff_atlas_half.webp"
const RUSH_GAINS := {"high": 0.25, "balanced": 0.15, "low": 0.0}
const ENTRY_DENSITY := 0.05
const WHITEOUT_START_DENSITY := 0.15
const FOG_MAX := 0.6
const FOG_TIME_S := 1.5
const LOWPASS_OPEN_HZ := 18000.0
const LOWPASS_CLOSED_HZ := 2200.0
const LOWPASS_IN_S := 0.25
const LOWPASS_OUT_S := 1.0
const RUSH_IN_S := 0.25
const WHITEOUT_OUT_S := 0.8
const TRAUMA_MAX := 0.40
const TRAUMA_OUT_S := 1.2
const WETNESS_DRY_PER_S := 0.05
## R16c cloud drag gate: dv_max = k * 9.81 * 2 * half_m / 300. Worst deck
## is Venus (half 6 km): k=0.03 gives 11.77 m/s <= 15; k=0.06 gives 23.54 > 15.
const CLOUD_DRAG_K := 0.03
const CLOUD_DRAG_G_FACTOR := 9.81
const CLOUD_DRAG_REF_SPEED_MPS := 300.0
const CLOUD_DRAG_DV_LIMIT_MPS := 15.0
const GROUND_SHADOW_STRENGTH := 0.22
const CLOUD_BLOB_STRENGTH := 0.22
const CLOUD_BLOB_RADIUS_M := 1400.0

## Layer 0 fades out by 25 km; Layer 1 fades in from 8 km to 35 km.
const CIRRUS_FADE_ALT_M := 25000.0
const WHITEOUT_CAPS := {"high": 0.55, "balanced": 0.35, "low": 0.20}

## R16 tier layer table. Layer 2 decks are enabled on all tiers.
const TIER_LAYERS := {
	"high": {
		"tier": 2, "l0": "half_res", "l1_shells": 2, "l1_detail": true,
		"l2": true, "l2_round": 16, "l3": "mask", "sun_hz": 30.0,
		"whiteout_cap": 0.55, "draw_proxy_shells": 2,
	},
	"balanced": {
		"tier": 1, "l0": "baked", "l1_shells": 2, "l1_detail": false,
		"l2": true, "l2_round": 16, "l3": "pad_blob", "sun_hz": 10.0,
		"whiteout_cap": 0.35, "draw_proxy_shells": 2,
	},
	"low": {
		"tier": 0, "l0": "off", "l1_shells": 1, "l1_detail": false,
		"l2": true, "l2_round": 16, "l3": "off", "sun_hz": 2.0,
		"whiteout_cap": 0.20, "draw_proxy_shells": 1,
	},
}

## Deck configs are data for round 16 only; CloudSystem does not build them in R15.
const WORLDS := {
	"mercury": {
		"id": "mercury", "l0": false, "l1": false, "l3": false,
		"shell_count": 0, "shells": [], "decks": [],
	},
	"venus": {
		"id": "venus", "l0": false, "l1": true, "l3": true,
		"shell_count": 1,
		"shells": [{
			"scale": 1.010, "coverage": 0.95, "alpha": 0.33, "scroll_rad_s": 0.0008,
			"day": "#F3E4B4", "night": "#D9B77A", "terminator": "#FF9A6A",
			"detail": false,
		}],
		"decks": [{
			"name": "orange_deck", "alt_km": 48.0, "half_km": 6.0, "coverage": 0.95,
			"count": 14, "count_low": 8,
			"min_w": 2.5, "max_w": 7.0, "min_h": 0.8, "max_h": 2.2,
			"color": "#E7C27F", "alpha": 0.8, "high_only": false, "flat": false,
		}],
	},
	"earth": {
		"id": "earth", "l0": true, "l1": true, "l3": true,
		"shell_count": 2,
		"shells": [
			{
				"scale": 1.010, "coverage": 0.55, "alpha": 0.72, "scroll_rad_s": 0.0004,
				"day": "#F4F7FF", "night": "#1A2233", "terminator": "#FF9A6A",
				"detail": true,
			},
			{
				"scale": 1.022, "coverage": 0.35, "alpha": 0.42, "scroll_rad_s": 0.0006,
				"day": "#F4F7FF", "night": "#1A2233", "terminator": "#FF9A6A",
				"detail": true,
			},
		],
		"decks": [
			{
				"name": "cumulus", "alt_km": 1.8, "half_km": 1.0, "coverage": 0.55,
				"count": 28, "count_low": 8,
				"min_w": 2.5, "max_w": 7.0, "min_h": 0.9, "max_h": 2.0,
				"color": "#F4F7FF", "alpha": 0.85, "high_only": false, "flat": false,
			},
			{
				"name": "stratus", "alt_km": 0.9, "half_km": 0.45, "coverage": 0.45,
				"count": 18, "count_low": 8,
				"min_w": 3.0, "max_w": 8.0, "min_h": 0.35, "max_h": 0.8,
				"color": "#E8EDF5", "alpha": 0.70, "high_only": false, "flat": true,
			},
			{
				"name": "altocumulus", "alt_km": 5.5, "half_km": 0.8, "coverage": 0.35,
				"count": 16, "count_low": 0, "count_high": 14,
				"min_w": 1.5, "max_w": 3.5, "min_h": 0.4, "max_h": 1.1,
				"color": "#F4F7FF", "alpha": 0.60, "high_only": true, "flat": false,
			},
		],
	},
	"moon": {
		"id": "moon", "l0": false, "l1": false, "l3": false,
		"shell_count": 0, "shells": [], "decks": [],
	},
	"mars": {
		"id": "mars", "l0": false, "l1": true, "l3": true,
		"shell_count": 1,
		"shells": [{
			"scale": 1.010, "coverage": 0.10, "alpha": 0.30, "scroll_rad_s": 0.0003,
			"day": "#EBD9C6", "night": "#4B4038", "terminator": "#FFB08A",
			"detail": false,
		}],
		"decks": [{
			"name": "dust_ice_haze", "alt_km": 18.0, "half_km": 3.0, "coverage": 0.25,
			"count": 10, "count_low": 4,
			"min_w": 2.0, "max_w": 6.0, "min_h": 0.2, "max_h": 0.7,
			"color": "#D9C4AE", "alpha": 0.25, "high_only": false, "flat": true,
		}],
	},
	"jupiter": {
		"id": "jupiter", "l0": false, "l1": true, "l3": false,
		"shell_count": 1,
		"shells": [{
			"scale": 1.010, "coverage": 0.70, "alpha": 0.30, "scroll_rad_s": 0.0005,
			"day": "#F4F7FF", "night": "#1E2430", "terminator": "#FF9A6A",
			"detail": false,
		}],
		"decks": [{
			"name": "entry_haze", "alt_km": 4.0, "half_km": 2.0, "coverage": 0.35,
			"count": 8, "count_low": 4,
			"min_w": 2.5, "max_w": 6.0, "min_h": 0.3, "max_h": 0.8,
			"color": "#E8D3B0", "alpha": 0.35, "high_only": false, "flat": true,
		}],
	},
	"saturn": {
		"id": "saturn", "l0": false, "l1": true, "l3": false,
		"shell_count": 1,
		"shells": [{
			"scale": 1.010, "coverage": 0.35, "alpha": 0.28, "scroll_rad_s": 0.0004,
			"day": "#E9D9B5", "night": "#4A4135", "terminator": "#FFB27A",
			"detail": false,
		}],
		"decks": [{
			"name": "haze_deck", "alt_km": 4.0, "half_km": 2.0, "coverage": 0.30,
			"count": 6, "count_low": 3,
			"min_w": 2.5, "max_w": 6.5, "min_h": 0.3, "max_h": 0.8,
			"color": "#E9D9B5", "alpha": 0.30, "high_only": false, "flat": true,
		}],
	},
	"uranus": {
		"id": "uranus", "l0": false, "l1": true, "l3": false,
		"shell_count": 1,
		"shells": [{
			"scale": 1.010, "coverage": 0.20, "alpha": 0.22, "scroll_rad_s": 0.0003,
			"day": "#9FE3E6", "night": "#26474D", "terminator": "#FFB48A",
			"detail": false,
		}],
		"decks": [],
	},
	"neptune": {
		"id": "neptune", "l0": false, "l1": true, "l3": false,
		"shell_count": 1,
		"shells": [{
			"scale": 1.010, "coverage": 0.30, "alpha": 0.28, "scroll_rad_s": 0.0004,
			"day": "#3E63C8", "night": "#14224A", "terminator": "#FF9A6A",
			"detail": false,
		}],
		"decks": [],
	},
}

static func cloud_drag_dv_max(half_km: float, k: float = CLOUD_DRAG_K) -> float:
	return float(k) * CLOUD_DRAG_G_FACTOR * 2.0 * float(half_km) * 1000.0 / CLOUD_DRAG_REF_SPEED_MPS

static func max_deck_half_km() -> float:
	var best := 0.0
	for world_id in WORLD_ORDER:
		for deck in get_world(world_id).get("decks", []):
			best = maxf(best, float(deck.get("half_km", 0.0)))
	return best

static func cloud_drag_k_allowed(k: float) -> bool:
	return cloud_drag_dv_max(max_deck_half_km(), k) <= CLOUD_DRAG_DV_LIMIT_MPS

## Surface density must be positive and altitude density above 0.01 surface density.
static func cloud_drag_environment_ok(planet: Dictionary, altitude_m: float) -> bool:
	var surface := float(planet.get("surface_density", 0.0))
	if surface <= 0.0 or bool(planet.get("airless", false)):
		return false
	var scale := maxf(1.0, float(planet.get("scale_height", 1.0)))
	var rho := surface * exp(-maxf(0.0, altitude_m) / scale)
	return rho > 0.01 * surface

static func has_world(id: String) -> bool:
	return WORLDS.has(id)

static func get_world(id: String) -> Dictionary:
	return WORLDS.get(id, WORLDS["earth"])

static func weak_shell_count(tier: int, world_id: String, altitude_m: float) -> int:
	return int(shell_rules(tier, world_id, altitude_m, true).get("shells", 0))

static func world_ids() -> Array:
	return WORLD_ORDER.duplicate()

static func tier_key(tier: int) -> String:
	match int(tier):
		0:
			return "low"
		1:
			return "balanced"
		_:
			return "high"

static func tier_layers(tier: int) -> Dictionary:
	return TIER_LAYERS.get(tier_key(tier), TIER_LAYERS["high"])

static func shell_limit(tier: int, world_id: String) -> int:
	var row := get_world(world_id)
	return mini(int(row.get("shell_count", 0)), int(tier_layers(tier).get("l1_shells", 1)))

## Round 23 shell and erosion rules. Stock GPUs keep the existing High look.
## weak_gpu is only the Intel macOS High path.
static func shell_rules(tier: int, world_id: String, altitude_m: float, weak_gpu: bool) -> Dictionary:
	var t := int(tier)
	var base := shell_limit(t, world_id)
	var layer := tier_layers(t)
	# High tier value is 2; keep CloudDB free of a QualityTier class dependency.
	var stock_detail := t == 2 and bool(layer.get("l1_detail", false)) and world_id == "earth"
	var alt := maxf(altitude_m, 0.0)
	var fill_mode := FillSwitchScript.cloud_shell_mode
	if fill_mode == 1:
		return {"shells": base, "detail": stock_detail}
	if fill_mode == 2 and alt < WEAK_SECOND_SHELL_ALT_M:
		return {"shells": mini(base, 1), "detail": stock_detail}
	if not weak_gpu or t != 2:
		return {"shells": base, "detail": stock_detail}
	if world_id == "earth":
		var above_orbit := alt >= WEAK_SECOND_SHELL_ALT_M
		return {"shells": mini(base, 2) if above_orbit else mini(base, 1), "detail": above_orbit and base >= 1}
	return {"shells": mini(base, 1), "detail": false}

static func world_texture_path(world_id: String, detail: bool = false) -> String:
	if detail:
		return "res://assets/clouds/earth_clouds_b.webp"
	return "res://assets/clouds/%s_clouds_a.webp" % world_id

static func sky_texture_path() -> String:
	return "res://assets/clouds/sky_noise.webp"
