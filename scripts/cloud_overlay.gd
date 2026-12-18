class_name CloudOverlay
extends Control
## Round 16 fly-through overlay: whiteout, droplets, High-only rush streaks
## (8 quads, 0.4 s) and reentry glow. Sits in the UI layer before HUD so the
## whiteout is under HUD and the contact flash, while drawing over the 3D decks.

const RUSH_QUAD_COUNT := 8
const RUSH_LIFETIME_S := 0.4
const DROPLET_MIN := 16
const DROPLET_MAX := 32

var whiteout: float = 0.0
var fog: float = 0.0
var wetness: float = 0.0
var frost: float = 0.0
var droplets: int = 0
var tier: int = QualityTier.Tier.HIGH
var in_cloud: bool = false
var rush_streaks_active: bool = false
var reentry_glow: float = 0.0
var elapsed: float = 0.0
var _streak_phase: float = 0.0
var _droplet_seed: int = 1621

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)

func set_visual_state(p_whiteout: float, p_fog: float, p_wetness: float, p_frost: float, p_droplets: int, p_tier: int, p_in_cloud: bool, p_reentry_glow: float = 0.0) -> void:
	var n_whiteout: float = clampf(p_whiteout, 0.0, 1.0)
	var n_fog: float = clampf(p_fog, 0.0, 1.0)
	var n_wetness: float = clampf(p_wetness, 0.0, 1.0)
	var n_frost: float = clampf(p_frost, 0.0, 1.0)
	var n_droplets: int = clampi(p_droplets, 0, DROPLET_MAX)
	var n_tier: int = clampi(p_tier, QualityTier.Tier.LOW, QualityTier.Tier.HIGH)
	var n_in_cloud: bool = p_in_cloud
	var n_glow: float = clampf(p_reentry_glow, 0.0, 1.0)
	var n_rush: bool = n_in_cloud and n_tier == QualityTier.Tier.HIGH
	var changed: bool = not is_equal_approx(n_whiteout, whiteout) or not is_equal_approx(n_fog, fog) or not is_equal_approx(n_wetness, wetness) or not is_equal_approx(n_frost, frost) or n_droplets != droplets or n_tier != tier or n_in_cloud != in_cloud or not is_equal_approx(n_glow, reentry_glow) or n_rush != rush_streaks_active
	whiteout = n_whiteout
	fog = n_fog
	wetness = n_wetness
	frost = n_frost
	droplets = n_droplets
	tier = n_tier
	in_cloud = n_in_cloud
	reentry_glow = n_glow
	rush_streaks_active = n_rush
	# Round 14e: skip redraws when the dry state did not change.
	if changed:
		queue_redraw()

func _has_live_visuals() -> bool:
	return rush_streaks_active or whiteout > 0.001 or fog > 0.001 or (droplets > 0 and in_cloud) or reentry_glow > 0.001

func _process(delta: float) -> void:
	elapsed += delta
	if rush_streaks_active:
		_streak_phase = fposmod(_streak_phase + delta, RUSH_LIFETIME_S)
		queue_redraw()
	elif _has_live_visuals():
		queue_redraw()

func _hash(i: int, salt: int = 0) -> float:
	var h: int = ((i + 1) * 1103515245 + salt * 12345 + _droplet_seed) & 0x7fffffff
	h = (h ^ (h >> 15)) * 2246822519 & 0x7fffffff
	h = h ^ (h >> 13)
	return float(h & 0xffff) / 65535.0

func _draw() -> void:
	var w := maxf(size.x, 1.0)
	var h := maxf(size.y, 1.0)
	# Reentry glow draws over the 3D cloud decks (warm edge bloom).
	if reentry_glow > 0.001:
		var glow := Color(1.0, 0.72, 0.45, 0.22 * reentry_glow)
		for i in 6:
			var t := float(i) / 5.0
			var inset := t * 26.0
			var a := glow.a * (1.0 - t) * 0.55
			draw_rect(Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0), Color(glow.r, glow.g, glow.b, a), false, 12.0)
	# Whiteout below HUD and contact flash: full-screen soft white veil.
	if whiteout > 0.001:
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.96, 0.97, 1.0, clampf(whiteout, 0.0, 1.0)))
	if fog > 0.001:
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.86, 0.90, 0.97, clampf(fog, 0.0, 1.0) * 0.35))
	# Droplets: 16-32 screen-space beads with short downward trails.
	var count := clampi(droplets, 0, DROPLET_MAX)
	if count > 0 and in_cloud:
		for i in count:
			var px := _hash(i, 3) * w
			var py := _hash(i, 7) * h
			var speed := 55.0 + _hash(i, 11) * 115.0
			py = fposmod(py + elapsed * speed, h)
			var rad := 1.4 + _hash(i, 13) * 2.2
			var alpha := 0.14 + _hash(i, 17) * 0.20 * clampf(wetness + 0.35, 0.0, 1.0)
			draw_line(Vector2(px, py), Vector2(px, py + rad * 4.0), Color(0.90, 0.95, 1.0, alpha * 0.65), rad * 0.6)
			draw_circle(Vector2(px, py), rad, Color(0.92, 0.97, 1.0, alpha))
	# High-only rush streaks: exactly 8 quads, 0.4 s lifetime.
	if rush_streaks_active and tier == QualityTier.Tier.HIGH:
		for i in RUSH_QUAD_COUNT:
			var lane := _hash(i, 23)
			var sx := fposmod(lane * w + elapsed * (180.0 + lane * 120.0), w + 180.0) - 90.0
			var sy := (0.15 + lane * 0.7) * h + _hash(i, 29) * 24.0
			var length := 46.0 + _hash(i, 31) * 70.0
			var thickness := 1.2 + _hash(i, 37) * 1.4
			var phase := fposmod(_streak_phase / RUSH_LIFETIME_S + _hash(i, 41), 1.0)
			var alpha := (1.0 - absf(phase * 2.0 - 1.0)) * 0.30
			var tail := Vector2(sx + length, sy + length * 0.16)
			var head := Vector2(sx, sy)
			var dir := (tail - head).normalized()
			var nrm := Vector2(-dir.y, dir.x) * thickness
			var quad := PackedVector2Array([head - nrm, tail - nrm, tail + nrm, head + nrm])
			draw_colored_polygon(quad, Color(0.95, 0.98, 1.0, alpha))
