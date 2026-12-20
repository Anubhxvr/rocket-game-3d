class_name CloudDecks
extends Node3D
## Round 16 Layer 2 local cloud decks: seeded 64x64 km wrap tile, 4 km outer
## fade, per-world deck counts, Low merged deck and draw-call proxy. Uses
## MultiMesh quads; transforms wrap around the camera every frame.

const CloudDBScript = preload("res://scripts/cloud_db.gd")
const DeckShader = preload("res://assets/cloud_deck.gdshader")
const DeckLowShader = preload("res://assets/cloud_deck_low.gdshader")
const TILE_M := 64000.0
const OUTER_FADE_M := 4000.0

var world_id: String = "earth"
var tier: int = QualityTier.Tier.HIGH
var is_web: bool = false
var sun_apply_count: int = 0
var build_count: int = 0
var update_count: int = 0
var skipped_group_updates: int = 0

var _root: Node3D = null
var _groups: Array = []
var _built_world: String = ""
var _built_tier: int = -1
var _built_web: bool = false

func _ready() -> void:
	_ensure_root()

func _ensure_root() -> void:
	if _root != null and is_instance_valid(_root):
		return
	_root = Node3D.new()
	_root.name = "DeckMeshes"
	add_child(_root)

static func use_low_shader(p_tier: int, p_is_web: bool) -> bool:
	return p_is_web or int(p_tier) == QualityTier.Tier.LOW

static func instance_seed(p_world_id: String, deck_index: int, variant_index: int = 0) -> int:
	var s := 9187 + int(deck_index) * 7919 + int(variant_index) * 104729
	for i in p_world_id.length():
		s = ((s * 131) + p_world_id.unicode_at(i)) & 0x7fffffff
	return s

static func outer_fade_for(distance_m: float) -> float:
	return clampf(1.0 - smoothstep(OUTER_FADE_M * 0.35, OUTER_FADE_M, maxf(distance_m, 0.0)), 0.0, 1.0)

static func vertical_fade_for(alt_m: float, deck_alt_m: float, half_m: float) -> float:
	var d := absf(alt_m - deck_alt_m)
	if d <= half_m:
		return 1.0
	if d >= half_m + CloudDBScript.DECK_VISIBLE_MARGIN_M:
		return 0.0
	return clampf(1.0 - (d - half_m) / CloudDBScript.DECK_VISIBLE_MARGIN_M, 0.0, 1.0)

## Deck proxy counts without building: number of MultiMesh groups and instances.
static func deck_group_plan(p_world_id: String, p_tier: int) -> Dictionary:
	var row := CloudDBScript.get_world(p_world_id)
	var decks: Array = row.get("decks", [])
	var groups := 0
	var instances := 0
	if int(p_tier) == QualityTier.Tier.LOW:
		var merged := 0
		for d in decks:
			if bool(d.get("high_only", false)):
				continue
			merged += int(d.get("count_low", 0))
		if merged > 0:
			groups = 1
			instances = merged
	else:
		for d in decks:
			if int(p_tier) == QualityTier.Tier.BALANCED and bool(d.get("high_only", false)):
				continue
			var c := int(d.get("count", 0))
			if int(p_tier) == QualityTier.Tier.HIGH and d.has("count_high"):
				c = int(d.get("count_high", c))
			if c <= 0:
				continue
			groups += 1
			instances += c
	return {"groups": groups, "instances": instances, "low_merged": int(p_tier) == QualityTier.Tier.LOW}

func set_world(p_world_id: String, p_tier: int, p_is_web: bool = false) -> void:
	world_id = p_world_id if CloudDBScript.has_world(p_world_id) else "earth"
	tier = clampi(int(p_tier), QualityTier.Tier.LOW, QualityTier.Tier.HIGH)
	is_web = p_is_web or OS.has_feature("web")
	if _built_world == world_id and _built_tier == tier and _built_web == is_web:
		return
	_rebuild()

func set_tier(p_tier: int) -> void:
	set_world(world_id, p_tier, is_web)

func set_web(p_is_web: bool) -> void:
	set_world(world_id, tier, p_is_web)

func _clear_groups() -> void:
	for g in _groups:
		var mmi: MultiMeshInstance3D = g.get("mesh", null)
		if mmi != null and is_instance_valid(mmi):
			var parent := mmi.get_parent()
			if parent != null:
				parent.remove_child(mmi)
			mmi.queue_free()
	_groups.clear()

func _rebuild() -> void:
	_ensure_root()
	_clear_groups()
	_built_world = world_id
	_built_tier = tier
	_built_web = is_web
	build_count += 1
	var row := CloudDBScript.get_world(world_id)
	var decks: Array = row.get("decks", [])
	var low_mode := use_low_shader(tier, is_web)
	var atlas := _load_atlas(low_mode)
	if low_mode:
		_build_low_merged(decks, atlas)
	else:
		for di in decks.size():
			var deck: Dictionary = decks[di]
			if tier == QualityTier.Tier.BALANCED and bool(deck.get("high_only", false)):
				continue
			var count := int(deck.get("count", 0))
			if tier == QualityTier.Tier.HIGH and deck.has("count_high"):
				count = int(deck.get("count_high", count))
			if count <= 0:
				continue
			_build_group("D%d_%s" % [di, str(deck.get("name", "deck"))], [deck], [count], di, atlas, false)
	if _groups.is_empty():
		# Keep one reusable materialless state; proxies simply report the built plan.
		pass

func _load_atlas(low_mode: bool) -> Texture2D:
	var path := CloudDBScript.PUFF_ATLAS_LOW_PATH if low_mode else CloudDBScript.PUFF_ATLAS_PATH
	return load_texture(path)

func _make_material(atlas: Texture2D, low_mode: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = DeckLowShader if low_mode else DeckShader
	if atlas != null:
		mat.set_shader_parameter("puff_atlas", atlas)
	mat.set_shader_parameter("sun_color", Vector3(1.0, 1.0, 1.0))
	mat.set_shader_parameter("time_sec", 0.0)
	if low_mode:
		mat.set_shader_parameter("near_fade_m", CloudDBScript.DECK_NEAR_FADE_M)
		mat.set_shader_parameter("far_fade_m", CloudDBScript.DECK_OUTER_FADE_M)
	else:
		mat.set_shader_parameter("near_fade_m", CloudDBScript.DECK_NEAR_FADE_M)
		mat.set_shader_parameter("soft_distance_m", CloudDBScript.DECK_GEOM_FADE_M)
	mat.render_priority = 1
	return mat

func _build_low_merged(decks: Array, atlas: Texture2D) -> void:
	var merged_decks: Array = []
	var merged_counts: Array = []
	for deck in decks:
		if bool(deck.get("high_only", false)):
			continue
		var c := int(deck.get("count_low", 0))
		if c <= 0:
			continue
		merged_decks.append(deck)
		merged_counts.append(c)
	if merged_decks.is_empty():
		return
	_build_group("LowMerged", merged_decks, merged_counts, 0, atlas, true)

func _build_group(group_name: String, group_decks: Array, counts: Array, seed_base: int, atlas: Texture2D, low_mode: bool) -> void:
	var total := 0
	for c in counts:
		total += int(c)
	if total <= 0:
		return
	var mat := _make_material(atlas, low_mode)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	(mm.mesh as QuadMesh).size = Vector2(1.0, 1.0)
	mm.instance_count = total
	var mmi := MultiMeshInstance3D.new()
	mmi.name = group_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visible = false
	_root.add_child(mmi)
	var g := {
		"name": group_name, "mesh": mmi, "multimesh": mm, "material": mat,
		"bases": [], "widths": [], "heights": [], "rolls": [], "variants": [],
		"brightness": [], "base_y": [], "half_m": [], "drift_x": [], "drift_z": [],
		"low_merged": low_mode, "atlas_low": low_mode,
		"min_y": 1.0e9, "max_y": -1.0e9, "max_half": 0.0,
	}
	var idx := 0
	for di in group_decks.size():
		var deck: Dictionary = group_decks[di]
		var count := int(counts[di])
		var alt_m := float(deck.get("alt_km", 0.0)) * 1000.0
		var half_m := maxf(float(deck.get("half_km", 1.0)) * 1000.0, 1.0)
		var min_w := float(deck.get("min_w", 2.5)) * 1000.0
		var max_w := float(deck.get("max_w", 7.0)) * 1000.0
		var min_h := float(deck.get("min_h", 0.8)) * 1000.0
		var max_h := float(deck.get("max_h", 2.2)) * 1000.0
		var rng := RandomNumberGenerator.new()
		rng.seed = instance_seed(world_id, seed_base + di, idx)
		for i in count:
			var bx := rng.randf_range(-TILE_M * 0.5, TILE_M * 0.5)
			var bz := rng.randf_range(-TILE_M * 0.5, TILE_M * 0.5)
			var alt_jitter := rng.randf_range(-0.25, 0.25) * half_m
			g.bases.append(Vector3(bx, alt_m + alt_jitter, bz))
			g.base_y.append(alt_m + alt_jitter)
			g.half_m.append(half_m)
			g.min_y = minf(float(g.min_y), alt_m + alt_jitter)
			g.max_y = maxf(float(g.max_y), alt_m + alt_jitter)
			g.max_half = maxf(float(g.max_half), half_m)
			g.widths.append(rng.randf_range(min_w, max_w))
			g.heights.append(rng.randf_range(min_h, max_h))
			g.rolls.append(rng.randf_range(-0.16, 0.16))
			g.variants.append(rng.randi_range(0, 3))
			g.brightness.append(rng.randf_range(0.88, 1.02))
			var speed := rng.randf_range(4.0, 12.0) * (1.0 if rng.randf() > 0.5 else -1.0)
			var ang := rng.randf_range(0.0, TAU)
			g.drift_x.append(cos(ang) * speed)
			g.drift_z.append(sin(ang) * speed)
			idx += 1
	_groups.append(g)

func update_camera(cam_pos: Vector3, elapsed: float) -> void:
	if _groups.is_empty():
		return
	var _pf_t0 := PerfFlightCounters.start()
	var half := TILE_M * 0.5
	var margin := float(CloudDBScript.DECK_VISIBLE_MARGIN_M)
	update_count += 1
	for g in _groups:
		var mm: MultiMesh = g.get("multimesh", null)
		var mmi: MultiMeshInstance3D = g.get("mesh", null)
		if mm == null or mmi == null or not is_instance_valid(mmi):
			continue
		# Round 23: if the camera is fully outside this group's altitude band,
		# every instance has zero fade. Skip all per-instance writes this frame.
		var band_lo := float(g.get("min_y", 0.0)) - float(g.get("max_half", 0.0)) - margin
		var band_hi := float(g.get("max_y", 0.0)) + float(g.get("max_half", 0.0)) + margin
		if cam_pos.y < band_lo or cam_pos.y > band_hi:
			mmi.visible = false
			g["needs_refresh"] = true
			skipped_group_updates += 1
			continue
		g["needs_refresh"] = false
		var any_visible := false
		var count := mm.instance_count
		for i in count:
			var base: Vector3 = g.bases[i]
			var bx: float = base.x + float(g.drift_x[i]) * elapsed
			var bz: float = base.z + float(g.drift_z[i]) * elapsed
			var dx := fposmod(bx - cam_pos.x + half, TILE_M) - half
			var dz := fposmod(bz - cam_pos.z + half, TILE_M) - half
			var alt: float = g.base_y[i]
			var vfade := vertical_fade_for(cam_pos.y, alt, float(g.half_m[i]))
			var dist := sqrt(dx * dx + dz * dz)
			var fade := vfade * outer_fade_for(dist)
			if vfade > 0.0001:
				any_visible = true
			var pos := Vector3(cam_pos.x + dx, alt, cam_pos.z + dz)
			var basis := Basis.IDENTITY.scaled(Vector3(float(g.widths[i]), float(g.heights[i]), 1.0))
			mm.set_instance_transform(i, Transform3D(basis, pos))
			mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 1.0))
			mm.set_instance_custom_data(i, Color(float(g.variants[i]), float(g.rolls[i]), float(g.brightness[i]), fade))
		mmi.visible = any_visible and count > 0
		if any_visible:
			# Force the MultiMesh AABB to cover the wrapped instances around the camera.
			mmi.custom_aabb = AABB(Vector3(cam_pos.x - half, cam_pos.y - 20000.0, cam_pos.z - half), Vector3(TILE_M, 40000.0, TILE_M))
	PerfFlightCounters.add_usec("cloud_deck", _pf_t0)

func apply_sun(sun_dir: Vector3, sun_color: Color, elapsed: float) -> void:
	var col := Vector3(sun_color.r, sun_color.g, sun_color.b)
	for g in _groups:
		var mat: ShaderMaterial = g.get("material", null)
		if mat != null:
			mat.set_shader_parameter("sun_color", col)
			mat.set_shader_parameter("time_sec", elapsed)
	sun_apply_count += 1

## One MultiMesh draw call per active deck group (Earth High 3, Balanced 2,
## Low merged 1; other deck worlds 1/1/1). Altitude visibility still hides the
## meshes when the camera is outside the deck band.
func deck_draw_proxy() -> int:
	var n := 0
	for g in _groups:
		var mmi: MultiMeshInstance3D = g.get("mesh", null)
		if mmi != null and is_instance_valid(mmi):
			n += 1
	return n

func visible_deck_group_count() -> int:
	var n := 0
	for g in _groups:
		var mmi: MultiMeshInstance3D = g.get("mesh", null)
		if mmi != null and is_instance_valid(mmi) and mmi.visible:
			n += 1
	return n

func total_instance_count() -> int:
	var n := 0
	for g in _groups:
		if g.has("multimesh") and g.multimesh != null:
			n += int((g.multimesh as MultiMesh).instance_count)
	return n

func get_deck_groups() -> Array:
	return _groups

func get_deck_meshes() -> Array:
	var out: Array = []
	for g in _groups:
		out.append(g.get("mesh", null))
	return out

func get_deck_materials() -> Array:
	var out: Array = []
	for g in _groups:
		out.append(g.get("material", null))
	return out

static func load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res as Texture2D
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() <= 0:
		return null
	var img := Image.new()
	if img.load_webp_from_buffer(bytes) != OK:
		return null
	var tex := ImageTexture.create_from_image(img)
	tex.take_over_path(path)
	return tex
