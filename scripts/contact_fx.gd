class_name ContactFX
extends Node3D
## Round 17 pooled contact feedback. Every node and decal is allocated once;
## triggers only reuse slots. Materials are Compatibility-safe unshaded quads
## and CPU particles, with no Godot Decal nodes and no depth/screen textures.

const ATLAS_PATH := "res://assets/fx/contact_atlas.webp"
const MAX_DECALS := 8
const LOW_PULSE_MAX := 12
const KIND_ORDER: Array[String] = ["dust", "steam", "sparks", "debris", "splash", "flash"]
const SLOT_COUNTS := {"dust": 2, "steam": 2, "sparks": 2, "debris": 2, "splash": 1, "flash": 2}
const MAX_AMOUNT := {"dust": 24, "steam": 16, "sparks": 24, "debris": 16, "splash": 24, "flash": 1}
const CELLS := {
	"dust": Rect2(0, 0, 128, 128), "steam": Rect2(128, 0, 128, 128), "spark": Rect2(256, 0, 128, 128),
	"debris": Rect2(384, 0, 128, 128), "splash": Rect2(0, 128, 128, 128), "flash": Rect2(128, 128, 128, 128),
	"scorch": Rect2(256, 128, 128, 128), "ring": Rect2(384, 128, 128, 128),
}
const TIER_BUDGETS := {
	"high": {"dust": 24, "steam": 16, "sparks": 24, "debris": 16, "splash": 24, "flash": 1, "decal_cap": 8, "slot_scale": 1.0, "shake_scale": 1.0},
	"balanced": {"dust": 12, "steam": 8, "sparks": 12, "debris": 8, "splash": 12, "flash": 1, "decal_cap": 4, "slot_scale": 0.5, "shake_scale": 0.75},
	"low": {"dust": 8, "steam": 6, "sparks": 6, "debris": 4, "splash": 8, "flash": 0, "decal_cap": 1, "slot_scale": 0.0, "shake_scale": 0.0},
}
# Nominal camera trauma per type before severity and tier scaling.
const TRAUMA_BASE := {
	"PAD_CONTACT": 0.10, "TOUCHDOWN_SOFT": 0.18, "TOUCHDOWN_HARD": 0.42, "DECK_CRASH": 0.58,
	"WRONG_PLATFORM_CONTACT": 0.38, "PLATFORM_EDGE_SCRAPE": 0.34, "WATER_SPLASH": 0.32,
	"TERRAIN_IMPACT": 0.52, "STRUCTURE_PART_IMPACT": 0.52, "HIGH_SPEED_IMPACT": 0.65,
	"DOCKING_SOFT": 0.05, "DOCKING_HARD": 0.12,
}
const KIND_PLANS := {
	"PAD_CONTACT": ["dust", "steam", "flash"],
	"TOUCHDOWN_SOFT": ["dust", "steam"],
	"TOUCHDOWN_HARD": ["dust", "sparks", "debris", "flash"],
	"DECK_CRASH": ["dust", "sparks", "debris", "flash"],
	"WRONG_PLATFORM_CONTACT": ["dust", "sparks", "flash"],
	"PLATFORM_EDGE_SCRAPE": ["sparks", "dust"],
	"WATER_SPLASH": ["splash", "steam"],
	"TERRAIN_IMPACT": ["dust", "debris", "sparks", "flash"],
	"STRUCTURE_PART_IMPACT": ["sparks", "debris", "flash"],
	"HIGH_SPEED_IMPACT": ["dust", "sparks", "debris", "flash", "splash"],
	"DOCKING_SOFT": ["steam", "flash"],
	"DOCKING_HARD": ["steam", "sparks", "flash"],
}

var tier: int = QualityTier.Tier.HIGH
var web_compat: bool = false
var reduced_motion: bool = false
var camera_shake: bool = true
var camera_controller = null
var pools: Dictionary = {}
var decal_pool: Array[MeshInstance3D] = []
var decal_used: int = 0
var decal_next: int = 0
var decal_count_total: int = 0
var decal_cap: int = 8
var trigger_count: int = 0
var last_trigger: Dictionary = {}
var _slot_next: Dictionary = {}
var _decal_rot: float = 0.37
var _texture: Texture2D = null
var _built: bool = false

func _ready() -> void:
	ensure_built()

func ensure_built() -> void:
	if _built:
		return
	_built = true
	_texture = load(ATLAS_PATH) as Texture2D if ResourceLoader.exists(ATLAS_PATH) else null
	for kind in KIND_ORDER:
		var slots: Array = []
		for i in int(SLOT_COUNTS[kind]):
			var p := _make_particles(kind)
			add_child(p)
			slots.append(p)
		pools[kind] = slots
		_slot_next[kind] = 0
	for i in MAX_DECALS:
		var d := _make_decal()
		add_child(d)
		decal_pool.append(d)
	apply_tier(QualityTier.current_tier)

func _atlas_tex(cell_name: String) -> Texture2D:
	if _texture == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = _texture
	at.region = CELLS.get(cell_name, CELLS["dust"]) as Rect2
	return at

func _make_material(cell_name: String, additive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var tex := _atlas_tex(cell_name)
	if tex != null:
		mat.albedo_texture = tex
	else:
		mat.albedo_color = Color(0.85, 0.82, 0.75, 0.75)
	return mat

func _make_particles(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "ContactPool_%s" % kind
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.92
	p.randomness = 0.35
	p.amount = int(MAX_AMOUNT[kind])
	p.lifetime = 0.65
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3.ZERO
	var quad := QuadMesh.new()
	var cell := "spark" if kind == "sparks" else ("flash" if kind == "flash" else kind)
	var size := 1.2
	match kind:
		"dust":
			size = 2.2
			p.lifetime = 0.85
			p.direction = Vector3.UP
			p.spread = 75.0
			p.initial_velocity_min = 1.2
			p.initial_velocity_max = 3.8
			p.gravity = Vector3(0, 0.9, 0)
			p.scale_amount_min = 0.7
			p.scale_amount_max = 1.7
			p.color = Color(0.78, 0.72, 0.62, 0.72)
		"steam":
			size = 2.0
			p.lifetime = 0.95
			p.direction = Vector3.UP
			p.spread = 55.0
			p.initial_velocity_min = 1.8
			p.initial_velocity_max = 4.2
			p.gravity = Vector3(0, 1.4, 0)
			p.scale_amount_min = 0.8
			p.scale_amount_max = 1.9
			p.color = Color(0.92, 0.95, 1.0, 0.62)
		"sparks":
			size = 0.62
			p.lifetime = 0.42
			p.direction = Vector3.UP
			p.spread = 85.0
			p.initial_velocity_min = 7.0
			p.initial_velocity_max = 17.0
			p.gravity = Vector3(0, -9.8, 0)
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.3
			p.color = Color(1.0, 0.78, 0.36, 0.95)
			p.explosiveness = 0.98
		"debris":
			size = 0.55
			p.lifetime = 0.9
			p.direction = Vector3.UP
			p.spread = 80.0
			p.initial_velocity_min = 5.0
			p.initial_velocity_max = 14.0
			p.gravity = Vector3(0, -11.0, 0)
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.4
			p.color = Color(0.42, 0.34, 0.27, 0.95)
			p.explosiveness = 0.98
		"splash":
			size = 1.8
			p.lifetime = 0.75
			p.direction = Vector3.UP
			p.spread = 46.0
			p.initial_velocity_min = 4.5
			p.initial_velocity_max = 11.0
			p.gravity = Vector3(0, -10.5, 0)
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.5
			p.color = Color(0.78, 0.90, 1.0, 0.82)
			p.explosiveness = 0.96
		"flash":
			size = 2.8
			p.lifetime = 0.16
			p.amount = 1
			p.explosiveness = 1.0
			p.direction = Vector3.UP
			p.spread = 1.0
			p.initial_velocity_min = 0.0
			p.initial_velocity_max = 0.0
			p.gravity = Vector3.ZERO
			p.scale_amount_min = 1.0
			p.scale_amount_max = 1.0
			p.color = Color(1.0, 0.88, 0.68, 0.85)
	quad.size = Vector2(size, size)
	quad.material = _make_material(cell, kind == "sparks" or kind == "flash")
	p.mesh = quad
	return p

func _make_decal() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "ContactDecalSlot"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = _make_material("scorch", false)
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	mi.set_meta("contact_decal", true)
	return mi

func tier_key() -> String:
	var k := QualityTier.tier_label(tier).to_lower()
	if web_compat and tier == QualityTier.Tier.HIGH:
		k = "balanced"
	return k if TIER_BUDGETS.has(k) else "high"

func budget() -> Dictionary:
	return TIER_BUDGETS[tier_key()]

func apply_tier(p_tier: int, p_web: bool = false) -> void:
	tier = clampi(int(p_tier), QualityTier.Tier.LOW, QualityTier.Tier.HIGH)
	web_compat = p_web or QualityTier.is_web()
	var b := budget()
	decal_cap = int(b.get("decal_cap", 1))
	if decal_used > decal_cap:
		decal_used = decal_cap
	decal_next = decal_next % maxi(1, decal_cap)
	for i in decal_pool.size():
		if i >= decal_cap:
			decal_pool[i].visible = false

func set_motion_settings(p_reduced_motion: bool, p_camera_shake: bool = true) -> void:
	reduced_motion = p_reduced_motion
	camera_shake = p_camera_shake

func bind_camera(cam) -> void:
	camera_controller = cam

func reset() -> void:
	clear_decals()
	for kind in pools.keys():
		for p in pools[kind]:
			(p as CPUParticles3D).emitting = false
		_slot_next[kind] = 0
	trigger_count = 0
	last_trigger = {}

func clear_decals() -> void:
	for d in decal_pool:
		d.visible = false
	decal_used = 0
	decal_next = 0

func _next_slot(kind: String) -> int:
	var n := int(_slot_next.get(kind, 0))
	_slot_next[kind] = n + 1
	return n

func _spawn_kind(kind: String, pos: Vector3, count: int, intensity: float) -> int:
	var slots: Array = pools.get(kind, [])
	if slots.is_empty() or count <= 0:
		return 0
	if kind == "flash":
		var fp := slots[_next_slot(kind) % slots.size()] as CPUParticles3D
		fp.position = pos
		fp.amount = 1
		fp.emitting = true
		fp.restart()
		return 1
	var b := budget()
	var slot_scale := float(b.get("slot_scale", 1.0))
	var use_slots := maxi(1, int(round(slots.size() * slot_scale))) if slot_scale > 0.0 else 1
	var per_slot := maxi(1, int(ceil(float(count) / float(use_slots))))
	var total := 0
	for i in use_slots:
		var p := slots[_next_slot(kind) % slots.size()] as CPUParticles3D
		var n := mini(per_slot, count - total)
		if n <= 0:
			break
		p.position = pos
		p.amount = clampi(n, 1, int(MAX_AMOUNT[kind]))
		var s := 0.75 + 0.5 * intensity
		p.scale_amount_min = s * 0.65
		p.scale_amount_max = s * 1.20
		p.emitting = true
		p.restart()
		total += n
	return total

func _place_decal(pos: Vector3, normal: Vector3, intensity: float) -> bool:
	if decal_cap <= 0:
		return false
	var d := decal_pool[decal_next % decal_cap]
	decal_next = (decal_next + 1) % decal_cap
	decal_used = mini(decal_cap, decal_used + 1)
	decal_count_total += 1
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var basis := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, _decal_rot)
	_decal_rot = fposmod(_decal_rot + 1.13, TAU)
	var s := 2.0 + 2.2 * clampf(intensity, 0.0, 1.0)
	d.global_transform = Transform3D(basis.scaled(Vector3(s, 1.0, s)), pos + n * 0.035)
	d.visible = true
	return true

func trigger(contact: Dictionary, play_audio: bool = true) -> Dictionary:
	ensure_built()
	trigger_count += 1
	var ctype := str(contact.get("type", "TOUCHDOWN_SOFT"))
	var intensity := clampf(float(contact.get("intensity", 0.2)), 0.0, 1.0)
	var pos: Vector3 = contact.get("position", Vector3.ZERO) if contact.get("position", Vector3.ZERO) is Vector3 else Vector3.ZERO
	var normal: Vector3 = contact.get("normal", Vector3.UP) if contact.get("normal", Vector3.UP) is Vector3 else Vector3.UP
	var flags: Dictionary = contact.get("flags", {}) if contact.get("flags", {}) is Dictionary else {}
	var b := budget()
	var kinds: Array = KIND_PLANS.get(ctype, ["dust"]).duplicate()
	if ctype == "HIGH_SPEED_IMPACT" and bool(flags.get("splash", false)) and not kinds.has("splash"):
		kinds.append("splash")
	var is_low := tier_key() == "low"
	if is_low:
		# Low gets one small pulse: first non-flash kind only, at most 12 particles.
		var first := "dust"
		for k in kinds:
			if str(k) != "flash":
				first = str(k)
				break
		kinds = [first]
	var particles := 0
	for k in kinds:
		var kind := str(k)
		if is_low and kind == "flash":
			continue
		if kind == "flash" and int(b.get("flash", 0)) <= 0:
			continue
		var count := int(b.get(kind, 0))
		if is_low:
			count = mini(count, LOW_PULSE_MAX)
		particles += _spawn_kind(kind, pos, count, intensity)
	var wants_decal := ctype in ["PAD_CONTACT", "TOUCHDOWN_HARD", "DECK_CRASH", "PLATFORM_EDGE_SCRAPE", "TERRAIN_IMPACT", "STRUCTURE_PART_IMPACT", "HIGH_SPEED_IMPACT"]
	if ctype == "HIGH_SPEED_IMPACT" and str(flags.get("surface", "")) == "water":
		wants_decal = false
	var decal_placed := false
	if wants_decal and not reduced_motion:
		decal_placed = _place_decal(pos, normal, intensity)
	var trauma := 0.0
	var nudge := false
	if not reduced_motion and camera_shake:
		var base := float(TRAUMA_BASE.get(ctype, 0.2))
		var amount := base * (0.35 + 0.65 * intensity) * float(b.get("shake_scale", 1.0))
		if ctype == "DOCKING_HARD" and (bool(flags.get("bounce", false)) or bool(flags.get("damage", false))):
			amount = maxf(amount, 0.35 * (0.35 + 0.65 * intensity))
		if camera_controller != null and is_instance_valid(camera_controller) and camera_controller.has_method("apply_contact_feedback"):
			var before := float(camera_controller.get("trauma")) if camera_controller.get("trauma") != null else 0.0
			camera_controller.apply_contact_feedback(amount, tier, reduced_motion)
			var after := float(camera_controller.get("trauma")) if camera_controller.get("trauma") != null else 0.0
			trauma = after - before
			if is_low:
				nudge = true
	var flash_amber := bool(flags.get("flash_amber", false))
	var ev_name := "contact." + ctype.to_lower()
	if play_audio and AudioManager.instance != null:
		AudioManager.instance.play_event(ev_name)
	var out := {
		"type": ctype, "severity": str(contact.get("severity", "")), "intensity": intensity,
		"kinds": kinds, "particles": particles, "decal": decal_placed,
		"trauma": trauma, "nudge": nudge, "flash_amber": flash_amber,
		"audio_event": ev_name, "audio_played": play_audio and AudioManager.instance != null,
		"reduced_motion": reduced_motion, "tier": tier_key(),
	}
	last_trigger = out
	return out

func pool_node_count() -> int:
	var n := decal_pool.size()
	for kind in pools.keys():
		n += (pools[kind] as Array).size()
	return n

func active_decal_count() -> int:
	var n := 0
	for d in decal_pool:
		if d.visible:
			n += 1
	return n
