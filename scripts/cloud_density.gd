class_name CloudDensity
extends RefCounted
## Round 16 pure, deterministic, node-free cloud evaluation. No nodes, no
## Time/rand calls: sample() depends only on its arguments. Outside every deck
## row density is exactly 0; thresholds: entry 0.05, whiteout starts at 0.15.

const CloudDBScript = preload("res://scripts/cloud_db.gd")

static func _hash2(ix: int, iz: int, seed: int) -> float:
	var h: int = (ix * 374761393 + iz * 668265263 + seed * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0

static func _noise2(u: float, v: float, seed: int) -> float:
	var x0 := int(floor(u))
	var z0 := int(floor(v))
	var tx := u - float(x0)
	var tz := v - float(z0)
	tx = tx * tx * (3.0 - 2.0 * tx)
	tz = tz * tz * (3.0 - 2.0 * tz)
	var a := _hash2(x0, z0, seed)
	var b := _hash2(x0 + 1, z0, seed)
	var c := _hash2(x0, z0 + 1, seed)
	var d := _hash2(x0 + 1, z0 + 1, seed)
	var top := lerpf(a, b, tx)
	var bot := lerpf(c, d, tx)
	return lerpf(top, bot, tz)

static func _world_seed(world_id: String) -> int:
	var s := 216613
	for i in world_id.length():
		s = ((s * 131) + world_id.unicode_at(i)) & 0x7fffffff
	return s

static func density_at(world_id: String, position: Vector3, sim_time: float = 0.0, v_rel: float = 0.0) -> float:
	var row := CloudDBScript.get_world(world_id)
	var decks: Array = row.get("decks", [])
	var best := 0.0
	var seed := _world_seed(world_id)
	var speed_drift := clampf(v_rel / 1200.0, 0.0, 2.5)
	for di in decks.size():
		var deck: Dictionary = decks[di]
		var alt_m := float(deck.get("alt_km", 0.0)) * 1000.0
		var half_m := maxf(float(deck.get("half_km", 1.0)) * 1000.0, 1.0)
		var dy := absf(position.y - alt_m)
		if dy >= half_m:
			continue
		var shape := 1.0 - dy / half_m
		var cov := clampf(float(deck.get("coverage", 0.5)), 0.0, 1.0)
		var drift := sim_time * (0.015 + speed_drift * 0.02)
		var n1 := _noise2(position.x / 900.0 + drift, position.z / 900.0 - drift * 0.6, seed + di * 7919)
		var n2 := _noise2(position.x / 380.0 - drift * 1.7, position.z / 380.0 + drift * 1.1, seed + di * 7919 + 313)
		var n := clampf(n1 * 0.72 + n2 * 0.28, 0.0, 1.0)
		var field := clampf(0.12 + 0.78 * n + 0.28 * cov, 0.0, 1.0)
		var val := clampf(shape * field * (0.68 + 0.5 * cov), 0.0, 1.0)
		if val > best:
			best = val
	return clampf(best, 0.0, 1.0)

static func whiteout_for(tier: int, density: float) -> float:
	var d := clampf(density, 0.0, 1.0)
	if d < CloudDBScript.WHITEOUT_START_DENSITY:
		return 0.0
	if int(tier) == QualityTier.Tier.LOW:
		# Low: flat 0.20 cap once inside cloud, no soft depth ramp.
		return 0.20
	var cap := float(CloudDBScript.WHITEOUT_CAPS.get(CloudDBScript.tier_key(tier), 0.55))
	return cap * smoothstep(CloudDBScript.WHITEOUT_START_DENSITY, 0.55, d)

static func fog_for(density: float) -> float:
	return CloudDBScript.FOG_MAX * smoothstep(CloudDBScript.ENTRY_DENSITY, 0.9, clampf(density, 0.0, 1.0))

static func trauma_for(density: float) -> float:
	return CloudDBScript.TRAUMA_MAX * smoothstep(CloudDBScript.ENTRY_DENSITY, 0.9, clampf(density, 0.0, 1.0))

static func audio_for(tier: int, density: float) -> float:
	var gain := float(CloudDBScript.RUSH_GAINS.get(CloudDBScript.tier_key(tier), 0.0))
	return gain * smoothstep(CloudDBScript.ENTRY_DENSITY, 0.9, clampf(density, 0.0, 1.0))

static func droplets_for(density: float) -> int:
	var d := clampf(density, 0.0, 1.0)
	if d <= 0.0:
		return 0
	return clampi(int(round(16.0 + 16.0 * d)), 16, 32)

static func sample(world_id: String, position: Vector3, sim_time: float, v_rel: float, tier: int) -> Dictionary:
	var row := CloudDBScript.get_world(world_id)
	var decks: Array = row.get("decks", [])
	var best := 0.0
	var best_deck := ""
	var best_alt := 0.0
	var seed := _world_seed(world_id)
	var speed_drift := clampf(v_rel / 1200.0, 0.0, 2.5)
	for di in decks.size():
		var deck: Dictionary = decks[di]
		var alt_m := float(deck.get("alt_km", 0.0)) * 1000.0
		var half_m := maxf(float(deck.get("half_km", 1.0)) * 1000.0, 1.0)
		var dy := absf(position.y - alt_m)
		if dy >= half_m:
			continue
		var shape := 1.0 - dy / half_m
		var cov := clampf(float(deck.get("coverage", 0.5)), 0.0, 1.0)
		var drift := sim_time * (0.015 + speed_drift * 0.02)
		var n1 := _noise2(position.x / 900.0 + drift, position.z / 900.0 - drift * 0.6, seed + di * 7919)
		var n2 := _noise2(position.x / 380.0 - drift * 1.7, position.z / 380.0 + drift * 1.1, seed + di * 7919 + 313)
		var n := clampf(n1 * 0.72 + n2 * 0.28, 0.0, 1.0)
		var field := clampf(0.12 + 0.78 * n + 0.28 * cov, 0.0, 1.0)
		var val := clampf(shape * field * (0.68 + 0.5 * cov), 0.0, 1.0)
		if val > best:
			best = val
			best_deck = str(deck.get("name", ""))
			best_alt = alt_m
	var density := clampf(best, 0.0, 1.0)
	var whiteout := whiteout_for(tier, density)
	var fog := fog_for(density)
	var trauma := trauma_for(density)
	var audio := audio_for(tier, density)
	var droplets := droplets_for(density)
	var wetness := smoothstep(CloudDBScript.WHITEOUT_START_DENSITY, 0.55, density)
	var frost := smoothstep(0.55, 0.9, density)
	return {
		"density": density,
		"deck_id": best_deck,
		"alt": best_alt,
		"wetness": wetness,
		"whiteout": whiteout,
		"fog": fog,
		"trauma": trauma,
		"audio": audio,
		"droplets": droplets,
		"frost": frost,
		"v_rel": maxf(v_rel, 0.0),
		"sim_time": sim_time,
		"tier": int(tier),
	}
