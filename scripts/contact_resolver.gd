class_name ContactResolver
extends RefCounted
## Round 17 pure contact classifier. No nodes, no physics writes, no outcome
## changes. Callers pass the result the game already produced and get a named
## feedback record back. New damage is only a suggestion flag and stays off.

const TYPES: Array[String] = [
	"PAD_CONTACT",
	"TOUCHDOWN_SOFT",
	"TOUCHDOWN_HARD",
	"DECK_CRASH",
	"WRONG_PLATFORM_CONTACT",
	"PLATFORM_EDGE_SCRAPE",
	"WATER_SPLASH",
	"TERRAIN_IMPACT",
	"STRUCTURE_PART_IMPACT",
	"HIGH_SPEED_IMPACT",
	"DOCKING_SOFT",
	"DOCKING_HARD",
]

const HIGH_SPEED_MPS := 60.0
const SOFT_VERT_MAX := 4.5
const SOFT_HORIZ_MAX := 2.5
const SOFT_TILT_MAX_DEG := 18.0
const HARD_VERT_GATE := 4.8
const HARD_HORIZ_GATE := 2.8
const DECK_CRASH_SPEED := 12.0

const FLIGHT_RESULTS: Array[String] = [
	"SAFE_TOUCHDOWN", "HARD_LANDING", "CRASH", "OCEAN_IMPACT", "WRONG_PLATFORM", "PLATFORM_MISS",
]

static func type_index(contact_type: String) -> int:
	return TYPES.find(contact_type)

static func severity_for(contact_type: String, intensity: float) -> String:
	if contact_type in ["PAD_CONTACT", "DOCKING_SOFT", "TOUCHDOWN_SOFT"]:
		return "soft"
	if contact_type == "DOCKING_HARD" and intensity < 0.30:
		return "soft"
	if contact_type == "HIGH_SPEED_IMPACT" or contact_type == "DECK_CRASH":
		return "critical" if intensity >= 0.85 else "hard"
	if intensity <= 0.35:
		return "soft"
	if intensity <= 0.60:
		return "moderate"
	if intensity <= 0.85:
		return "hard"
	return "critical"

## Classify one contact event. Returns type, severity, intensity 0..1, position,
## normal and flags. Never returns or changes a recovery result.
static func classify(event: Dictionary) -> Dictionary:
	var source := str(event.get("source", "auto")).to_lower()
	var result := str(event.get("result", event.get("outcome_code", ""))).to_upper()
	var vehicle := str(event.get("vehicle", "Vehicle"))
	var surface := str(event.get("surface", event.get("collider_class", ""))).to_lower()
	var impact_v: Vector3 = event.get("impact_velocity", Vector3.ZERO) if event.get("impact_velocity", Vector3.ZERO) is Vector3 else Vector3.ZERO
	var speed := float(event.get("impact_speed", impact_v.length()))
	var vspeed := absf(float(event.get("vert_speed", impact_v.y)))
	var hspeed := float(event.get("horiz_speed", Vector2(impact_v.x, impact_v.z).length()))
	var tilt := absf(float(event.get("tilt_deg", 0.0)))
	if speed <= 0.0:
		speed = sqrt(vspeed * vspeed + hspeed * hspeed)
	var position: Vector3 = event.get("position", Vector3.ZERO) if event.get("position", Vector3.ZERO) is Vector3 else Vector3.ZERO
	var normal: Vector3 = event.get("normal", Vector3.UP) if event.get("normal", Vector3.UP) is Vector3 else Vector3.UP
	if normal.length_squared() < 0.0001:
		normal = Vector3.UP
	normal = normal.normalized()

	var contact_type := "TOUCHDOWN_SOFT"
	var terminal := false
	var outcome_code := result
	var bounce := bool(event.get("bounce", false))
	var damage := bool(event.get("damage", false))
	var high_speed := speed >= HIGH_SPEED_MPS

	if source == "pad":
		contact_type = "PAD_CONTACT"
		outcome_code = "PAD_RELEASE"
		if surface == "":
			surface = "pad"
	elif source == "docking":
		if bool(event.get("hard", true)):
			contact_type = "DOCKING_HARD"
			outcome_code = "DOCKING_HARD"
			if bounce and not damage:
				outcome_code = "DOCKING_BOUNCE"
			elif damage:
				outcome_code = "DOCKING_DAMAGE"
		else:
			contact_type = "DOCKING_SOFT"
			outcome_code = "DOCKING_SOFT"
		if surface == "":
			surface = "dock_port"
	elif source == "touchdown_contact":
		# First physical contact on a deck, before the 0.75 s settle confirms safe.
		contact_type = "TOUCHDOWN_SOFT"
		terminal = true
		if surface == "":
			surface = "deck"
	elif result == "SAFE_TOUCHDOWN":
		contact_type = "TOUCHDOWN_SOFT"
		terminal = true
		if surface == "":
			surface = "deck"
	elif result == "HARD_LANDING":
		contact_type = "TOUCHDOWN_HARD"
		terminal = true
		if surface == "":
			surface = "deck"
	elif result == "WRONG_PLATFORM":
		contact_type = "WRONG_PLATFORM_CONTACT"
		terminal = true
		if surface == "":
			surface = "deck"
	elif result == "PLATFORM_MISS":
		contact_type = "PLATFORM_EDGE_SCRAPE"
		terminal = true
		if surface == "":
			surface = "deck"
	elif result == "OCEAN_IMPACT" or source == "water" or surface == "water":
		terminal = true
		if surface == "":
			surface = "water"
		contact_type = "HIGH_SPEED_IMPACT" if high_speed else "WATER_SPLASH"
	elif result == "CRASH" or source == "collision" or source == "terrain" or source == "structure_part":
		terminal = true
		if surface == "":
			surface = "terrain"
		if surface == "deck" or source == "deck":
			surface = "deck"
			contact_type = "HIGH_SPEED_IMPACT" if high_speed else "DECK_CRASH"
		elif surface in ["pad", "tower", "part", "structure"]:
			contact_type = "HIGH_SPEED_IMPACT" if high_speed else "STRUCTURE_PART_IMPACT"
		else:
			surface = "terrain"
			contact_type = "HIGH_SPEED_IMPACT" if high_speed else "TERRAIN_IMPACT"
	else:
		# Unknown flight event: keep it readable without changing anything.
		terminal = result != ""
		if surface == "":
			surface = "terrain"
		contact_type = "HIGH_SPEED_IMPACT" if high_speed else "TERRAIN_IMPACT"

	var intensity := 0.20
	match contact_type:
		"PAD_CONTACT":
			intensity = 0.18
		"TOUCHDOWN_SOFT":
			var ratio := maxf(maxf(vspeed / SOFT_VERT_MAX, hspeed / SOFT_HORIZ_MAX), tilt / SOFT_TILT_MAX_DEG)
			intensity = clampf(0.15 + 0.30 * clampf(ratio, 0.0, 1.0), 0.15, 0.45)
		"TOUCHDOWN_HARD":
			var gate := maxf(vspeed / HARD_VERT_GATE, hspeed / HARD_HORIZ_GATE)
			intensity = clampf(0.45 + 0.30 * clampf((gate - 1.0) / 1.5, 0.0, 1.0), 0.45, 0.75)
		"DECK_CRASH":
			intensity = clampf(0.70 + 0.25 * clampf(speed / DECK_CRASH_SPEED - 1.0, 0.0, 1.0), 0.70, 0.95)
			if tilt > SOFT_TILT_MAX_DEG:
				intensity = maxf(intensity, 0.82)
		"WRONG_PLATFORM_CONTACT":
			intensity = clampf(0.35 + 0.25 * clampf(vspeed / SOFT_VERT_MAX, 0.0, 1.0), 0.35, 0.60)
		"PLATFORM_EDGE_SCRAPE":
			intensity = clampf(0.40 + 0.25 * clampf(hspeed / SOFT_HORIZ_MAX, 0.0, 1.0), 0.40, 0.65)
		"WATER_SPLASH":
			intensity = clampf(0.35 + 0.45 * clampf(speed / HIGH_SPEED_MPS, 0.0, 1.0), 0.35, 0.80)
		"TERRAIN_IMPACT":
			intensity = clampf(0.50 + 0.35 * clampf(speed / HIGH_SPEED_MPS, 0.0, 1.0), 0.50, 0.85)
		"STRUCTURE_PART_IMPACT":
			intensity = clampf(0.55 + 0.30 * clampf(speed / HIGH_SPEED_MPS, 0.0, 1.0), 0.55, 0.85)
		"HIGH_SPEED_IMPACT":
			intensity = 1.0
		"DOCKING_SOFT":
			var dc := clampf(float(event.get("closing_mps", 0.05)) / 0.15, 0.0, 1.0)
			intensity = clampf(0.08 + 0.15 * dc, 0.08, 0.23)
		"DOCKING_HARD":
			if damage:
				intensity = 0.90
			elif bounce:
				intensity = 0.55
			else:
				intensity = 0.15

	intensity = clampf(intensity, 0.0, 1.0)
	var severity := severity_for(contact_type, intensity)
	var flash_amber := contact_type in [
		"TOUCHDOWN_HARD", "DECK_CRASH", "WRONG_PLATFORM_CONTACT", "PLATFORM_EDGE_SCRAPE",
		"WATER_SPLASH", "TERRAIN_IMPACT", "STRUCTURE_PART_IMPACT", "HIGH_SPEED_IMPACT",
	]
	if contact_type == "DOCKING_HARD" and (bounce or damage):
		flash_amber = true
	var debris := contact_type in ["DECK_CRASH", "TERRAIN_IMPACT", "STRUCTURE_PART_IMPACT", "HIGH_SPEED_IMPACT", "TOUCHDOWN_HARD"]
	var splash := contact_type == "WATER_SPLASH" or (contact_type == "HIGH_SPEED_IMPACT" and surface == "water")
	var flags := {
		"surface": surface,
		"vehicle": vehicle,
		"terminal": terminal,
		"outcome_code": outcome_code,
		"suggested_damage": false,
		"damage_enabled": false,
		"bounce": bounce,
		"damage": damage,
		"debris": debris,
		"splash": splash,
		"flash_amber": flash_amber,
		"high_speed": high_speed or contact_type == "HIGH_SPEED_IMPACT",
	}
	return {
		"type": contact_type,
		"severity": severity,
		"intensity": intensity,
		"position": position,
		"normal": normal,
		"flags": flags,
	}
