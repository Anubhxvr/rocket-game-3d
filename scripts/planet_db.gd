class_name PlanetDB
extends RefCounted
## Round 16b part 1 planet visuals data only. One row per world with the same
## ids, radii and rim/atmosphere colours as PlanetTheme / PlanetCatalog.
## No scenes or UI read this yet (part 2 wires it).

const WORLD_ORDER := ["mercury", "venus", "earth", "moon", "mars", "jupiter", "saturn", "uranus", "neptune"]
const PLANET_DIR := "res://assets/planets/"
const PORTRAIT_ATLAS := "res://assets/ui/planet_portraits.webp"
const ATLAS_COLS := 4
const ATLAS_ROWS := 3
const ATLAS_CELL := 192
const CAP_HIGH_BYTES := int(8.5 * 1024.0 * 1024.0)
const CAP_BALANCED_BYTES := int(2.5 * 1024.0 * 1024.0)
const CAP_LOW_BYTES := int(0.6 * 1024.0 * 1024.0)
const MAP_DIR_CAP_BYTES := 3 * 1024 * 1024
const ATLAS_CAP_BYTES := 120 * 1024

const WORLDS := {
	"mercury": {
		"id": "mercury", "display_name": "Mercury", "radius_m": 2439700.0,
		"is_gas_giant": false, "airless": true,
		"albedo": PLANET_DIR + "mercury_albedo.webp",
		"detail": PLANET_DIR + "mercury_detail.webp",
		"night": "", "ring": "",
		"tilt_deg": 0.034, "spin_rad_s": 1.2400e-6, "longitude_wrap": 1.0,
		"rim_color": Color(0.08, 0.08, 0.10), "rim_strength": 0.0,
		"atmosphere_color": Color(0.015, 0.012, 0.01), "atmosphere_strength": 0.0,
		"night_strength": 0.0,
		"ring_inner_r": 0.0, "ring_outer_r": 0.0, "ring_shadow_strength": 0.0,
		"shell_delta": 0.0, "shell_count": 0,
		"polar_caps": {"enabled": false, "north_start_lat_deg": 0.0, "south_start_lat_deg": 0.0, "color": Color(0.82, 0.82, 0.84), "strength": 0.0},
	},
	"venus": {
		"id": "venus", "display_name": "Venus", "radius_m": 6051800.0,
		"is_gas_giant": false, "airless": false,
		"albedo": PLANET_DIR + "venus_albedo.webp",
		"detail": PLANET_DIR + "venus_detail.webp",
		"night": "", "ring": "",
		"tilt_deg": 177.36, "spin_rad_s": -2.9925e-7, "longitude_wrap": 1.0,
		"rim_color": Color(0.95, 0.75, 0.40), "rim_strength": 0.55,
		"atmosphere_color": Color(1.0, 0.86, 0.52), "atmosphere_strength": 0.85,
		"night_strength": 0.0,
		"ring_inner_r": 0.0, "ring_outer_r": 0.0, "ring_shadow_strength": 0.0,
		"shell_delta": 1.010, "shell_count": 1,
		"polar_caps": {"enabled": false, "north_start_lat_deg": 0.0, "south_start_lat_deg": 0.0, "color": Color(0.98, 0.88, 0.66), "strength": 0.0},
	},
	"earth": {
		"id": "earth", "display_name": "Earth", "radius_m": 6371000.0,
		"is_gas_giant": false, "airless": false,
		"albedo": PLANET_DIR + "earth_albedo.webp",
		"detail": PLANET_DIR + "earth_detail.webp",
		"night": PLANET_DIR + "earth_night.webp", "ring": "",
		"tilt_deg": 23.44, "spin_rad_s": 7.2921e-5, "longitude_wrap": 1.0,
		"rim_color": Color(0.30, 0.60, 1.0), "rim_strength": 0.60,
		"atmosphere_color": Color(0.86, 0.92, 0.97), "atmosphere_strength": 0.85,
		"night_strength": 1.0,
		"ring_inner_r": 0.0, "ring_outer_r": 0.0, "ring_shadow_strength": 0.0,
		"shell_delta": 1.010, "shell_count": 2,
		"polar_caps": {"enabled": true, "north_start_lat_deg": 71.0, "south_start_lat_deg": 69.0, "color": Color(0.95, 0.97, 1.0), "strength": 0.75},
	},
	"moon": {
		"id": "moon", "display_name": "Moon", "radius_m": 1737400.0,
		"is_gas_giant": false, "airless": true,
		"albedo": PLANET_DIR + "moon_albedo.webp",
		"detail": PLANET_DIR + "moon_detail.webp",
		"night": "", "ring": "",
		"tilt_deg": 6.68, "spin_rad_s": 2.6617e-6, "longitude_wrap": 1.0,
		"rim_color": Color(0.07, 0.07, 0.09), "rim_strength": 0.0,
		"atmosphere_color": Color(0.012, 0.012, 0.014), "atmosphere_strength": 0.0,
		"night_strength": 0.0,
		"ring_inner_r": 0.0, "ring_outer_r": 0.0, "ring_shadow_strength": 0.0,
		"shell_delta": 0.0, "shell_count": 0,
		"polar_caps": {"enabled": false, "north_start_lat_deg": 0.0, "south_start_lat_deg": 0.0, "color": Color(0.82, 0.82, 0.84), "strength": 0.0},
	},
	"mars": {
		"id": "mars", "display_name": "Mars", "radius_m": 3389500.0,
		"is_gas_giant": false, "airless": false,
		"albedo": PLANET_DIR + "mars_albedo.webp",
		"detail": PLANET_DIR + "mars_detail.webp",
		"night": "", "ring": "",
		"tilt_deg": 25.19, "spin_rad_s": 7.0882e-5, "longitude_wrap": 1.0,
		"rim_color": Color(0.85, 0.62, 0.45), "rim_strength": 0.30,
		"atmosphere_color": Color(0.94, 0.76, 0.56), "atmosphere_strength": 0.35,
		"night_strength": 0.0,
		"ring_inner_r": 0.0, "ring_outer_r": 0.0, "ring_shadow_strength": 0.0,
		"shell_delta": 1.010, "shell_count": 1,
		"polar_caps": {"enabled": true, "north_start_lat_deg": 73.0, "south_start_lat_deg": 76.5, "color": Color(0.94, 0.91, 0.86), "strength": 0.85},
	},
	"jupiter": {
		"id": "jupiter", "display_name": "Jupiter", "radius_m": 69911000.0,
		"is_gas_giant": true, "airless": false,
		"albedo": PLANET_DIR + "jupiter_albedo.webp",
		"detail": "", "night": "", "ring": "",
		"tilt_deg": 3.13, "spin_rad_s": 1.7585e-4, "longitude_wrap": 1.0,
		"rim_color": Color(0.90, 0.75, 0.55), "rim_strength": 0.40,
		"atmosphere_color": Color(0.95, 0.86, 0.70), "atmosphere_strength": 0.55,
		"night_strength": 0.0,
		"ring_inner_r": 0.0, "ring_outer_r": 0.0, "ring_shadow_strength": 0.0,
		"shell_delta": 1.010, "shell_count": 1,
		"polar_caps": {"enabled": false, "north_start_lat_deg": 0.0, "south_start_lat_deg": 0.0, "color": Color(0.95, 0.92, 0.85), "strength": 0.0},
	},
	"saturn": {
		"id": "saturn", "display_name": "Saturn", "radius_m": 58232000.0,
		"is_gas_giant": true, "airless": false,
		"albedo": PLANET_DIR + "saturn_albedo.webp",
		"detail": "", "night": "", "ring": PLANET_DIR + "saturn_ring.webp",
		"tilt_deg": 26.73, "spin_rad_s": 1.6379e-4, "longitude_wrap": 1.0,
		"rim_color": Color(0.92, 0.82, 0.56), "rim_strength": 0.42,
		"atmosphere_color": Color(0.98, 0.92, 0.74), "atmosphere_strength": 0.55,
		"night_strength": 0.0,
		"ring_inner_r": 1.24, "ring_outer_r": 2.35, "ring_shadow_strength": 1.0,
		"shell_delta": 1.010, "shell_count": 1,
		"polar_caps": {"enabled": false, "north_start_lat_deg": 0.0, "south_start_lat_deg": 0.0, "color": Color(0.97, 0.92, 0.78), "strength": 0.0},
	},
	"uranus": {
		"id": "uranus", "display_name": "Uranus", "radius_m": 25362000.0,
		"is_gas_giant": true, "airless": false,
		"albedo": PLANET_DIR + "uranus_albedo.webp",
		"detail": "", "night": "", "ring": PLANET_DIR + "uranus_ring.webp",
		"tilt_deg": 97.77, "spin_rad_s": -1.0124e-4, "longitude_wrap": 1.0,
		"rim_color": Color(0.55, 0.85, 0.95), "rim_strength": 0.46,
		"atmosphere_color": Color(0.78, 0.93, 0.95), "atmosphere_strength": 0.55,
		"night_strength": 0.0,
		"ring_inner_r": 1.6, "ring_outer_r": 2.0, "ring_shadow_strength": 0.8,
		"shell_delta": 1.010, "shell_count": 1,
		"polar_caps": {"enabled": false, "north_start_lat_deg": 0.0, "south_start_lat_deg": 0.0, "color": Color(0.90, 0.97, 0.98), "strength": 0.0},
	},
	"neptune": {
		"id": "neptune", "display_name": "Neptune", "radius_m": 24622000.0,
		"is_gas_giant": true, "airless": false,
		"albedo": PLANET_DIR + "neptune_albedo.webp",
		"detail": "", "night": "", "ring": "",
		"tilt_deg": 28.32, "spin_rad_s": 1.0834e-4, "longitude_wrap": 1.0,
		"rim_color": Color(0.35, 0.55, 1.0), "rim_strength": 0.46,
		"atmosphere_color": Color(0.38, 0.56, 0.92), "atmosphere_strength": 0.58,
		"night_strength": 0.0,
		"ring_inner_r": 0.0, "ring_outer_r": 0.0, "ring_shadow_strength": 0.0,
		"shell_delta": 1.010, "shell_count": 1,
		"polar_caps": {"enabled": false, "north_start_lat_deg": 0.0, "south_start_lat_deg": 0.0, "color": Color(0.86, 0.92, 1.0), "strength": 0.0},
	},
}

static func get_ids() -> Array:
	return WORLD_ORDER.duplicate()

static func has_world(world_id: String) -> bool:
	return WORLDS.has(world_id)

static func get_row(world_id: String) -> Dictionary:
	var key := world_id if WORLDS.has(world_id) else "earth"
	return (WORLDS[key] as Dictionary).duplicate(true)

## Width/height per tier. Low uses one 192x192 portrait atlas cell only.
static func texture_sizes(world_id: String, tier: int) -> Dictionary:
	var row := get_row(world_id)
	var high := {
		"albedo": Vector2i(1024, 512),
		"detail": Vector2i(512, 256) if str(row.detail) != "" else Vector2i.ZERO,
		"night": Vector2i(1024, 512) if str(row.night) != "" else Vector2i.ZERO,
		"ring": Vector2i(512, 32) if str(row.ring) != "" else Vector2i.ZERO,
	}
	var low := {
		"albedo": Vector2i(ATLAS_CELL, ATLAS_CELL),
		"detail": Vector2i.ZERO, "night": Vector2i.ZERO, "ring": Vector2i.ZERO,
	}
	if tier == QualityTier.Tier.LOW:
		return low
	return high

## Actual bytes loaded for one world on one tier.
static func tier_load_bytes(world_id: String, tier: int) -> int:
	if tier == QualityTier.Tier.LOW:
		return _file_bytes(PORTRAIT_ATLAS)
	var row := get_row(world_id)
	var total := 0
	for key in ["albedo", "detail", "night", "ring"]:
		var p := str(row.get(key, ""))
		if p != "":
			total += _file_bytes(p)
	return total

static func _file_bytes(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := int(f.get_length())
	f.close()
	return n

static func atlas_row_col(world_id: String) -> Vector2i:
	var i := WORLD_ORDER.find(world_id)
	if i < 0:
		i = 2
	return Vector2i(i % ATLAS_COLS, i / ATLAS_COLS)
