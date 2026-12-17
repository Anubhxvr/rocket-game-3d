extends RefCounted
## Round 11B: the 15-step campaign ladder.
## Steps 1-3 are the trial missions earth_coastal_01, earth_orbit_01 and
## moon_touchdown. Steps 4-15 are interplanetary M01-M12 in id order I01-I12.
## Every Brief is written from the real MissionDefs / InterplanetaryRules rows.
## Calm copy only: no exclamation marks and no unflown landing claims.

const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const InterplanetaryRulesScript = preload("res://scripts/interplanetary_rules.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")

const STEP_COUNT := 15
const TRIAL_STEP_COUNT := 3

const STEPS := [
	{
		"step": 1,
		"mission_id": "earth_coastal_01",
		"label": "01",
		"title": "Coastal Flight",
		"world": "Earth",
		"world_id": "earth",
		"trial": true,
		"interplanetary": false,
		"mission_class": "hop",
		"learn": "Today you learn to lift off, stage cleanly and land both stages on the sea platforms.",
		"brief": "Launch from the coastal complex, climb straight up and separate above 30 km at 900 m/s. Land the booster on Platform A and the ship on Platform B. Both stages fly the full profile on Earth.",
		"realism_tag": "Flight profile",
	},
	{
		"step": 2,
		"mission_id": "earth_orbit_01",
		"label": "02",
		"title": "Earth Orbit",
		"world": "Earth",
		"world_id": "earth",
		"trial": true,
		"interplanetary": false,
		"mission_class": "orbit",
		"learn": "Today you learn to reach a 100 km orbit, then deorbit and land the ship.",
		"brief": "Launch on the Orbit Runner and stage above 16 km at 900 m/s. Follow prograde to a 100 km apoapsis, coast and circularize. Deorbit with a retrograde burn to a 25 km periapsis, then land the ship on Platform B.",
		"realism_tag": "Flight profile",
	},
	{
		"step": 3,
		"mission_id": "moon_touchdown",
		"label": "03",
		"title": "Lunar Touchdown",
		"world": "Moon",
		"world_id": "moon",
		"trial": true,
		"interplanetary": false,
		"mission_class": "hop",
		"learn": "Today you learn how lunar gravity changes staging and the powered descent.",
		"brief": "Launch in lunar gravity of 1.62 m/s², separate at 3 km and 270 m/s, and set both stages down on the lunar decks. The Moon has no air, so every metre per second of braking comes from the engines.",
		"realism_tag": "Flight profile",
	},
	{
		"step": 4,
		"mission_id": "I01",
		"label": "M01",
		"title": "Earth Orbit",
		"world": "Earth",
		"world_id": "earth",
		"trial": false,
		"interplanetary": true,
		"mission_class": "tutorial_orbit",
		"learn": "Today you learn how one tanker and a crewed ship meet in low Earth orbit.",
		"brief": "This tutorial mission maps to the existing Earth orbit profile at 100 km. One tanker gives a full propellant transfer, then the crewed ship performs orbit insertion and return. The arrival beat is resolved on rails.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 5,
		"mission_id": "I02",
		"label": "M02",
		"title": "Earth Hop",
		"world": "Earth",
		"world_id": "earth",
		"trial": false,
		"interplanetary": true,
		"mission_class": "tutorial_hop",
		"learn": "Today you learn how a two-day coast fits between tanker launches.",
		"brief": "This second tutorial uses the same low Earth orbit delta-v budget as Earth Orbit. After one tanker gives a full transfer, the crewed ship flies a two-day coast and returns. The arrival beat is resolved on rails.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 6,
		"mission_id": "I03",
		"label": "M03",
		"title": "Moon Orbit",
		"world": "Moon",
		"world_id": "moon",
		"trial": false,
		"interplanetary": true,
		"mission_class": "orbit",
		"learn": "Today you learn how propulsive orbit insertion shapes a lunar arrival.",
		"brief": "Cruise for three days to the Moon inside a 30-day window. The crewed ship arrives on a propulsive orbit insertion profile with a 4,100 m/s budget. The arrival beat is resolved on rails.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 7,
		"mission_id": "I04",
		"label": "M04",
		"title": "Moon Landing",
		"world": "Moon",
		"world_id": "moon",
		"trial": false,
		"interplanetary": true,
		"mission_class": "landing",
		"learn": "Today you learn how propulsive orbit insertion and descent are budgeted together.",
		"brief": "Cruise for three days to the Moon inside a 30-day window. The mission pairs propulsive lunar orbit insertion with a descent budget of 5,400 m/s. The arrival beat is resolved on rails; the descent itself is not flown.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 8,
		"mission_id": "I05",
		"label": "M05",
		"title": "Mars Orbit",
		"world": "Mars",
		"world_id": "mars",
		"trial": false,
		"interplanetary": true,
		"mission_class": "orbit",
		"learn": "Today you learn how aerocapture changes the delta-v cost of Mars orbit.",
		"brief": "The cruise to Mars takes 210 days and launches inside a 780-day window. Aerocapture handles the arrival into Mars orbit within a 5,700 m/s budget. The arrival beat is resolved on rails.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 9,
		"mission_id": "I06",
		"label": "M06",
		"title": "Mars Landing",
		"world": "Mars",
		"world_id": "mars",
		"trial": false,
		"interplanetary": true,
		"mission_class": "landing",
		"learn": "Today you learn how a direct entry, descent and landing budget is planned.",
		"brief": "The cruise to Mars takes 210 days inside a 780-day window. Arrival uses a direct entry, descent and landing profile with a 6,500 m/s budget. The arrival beat is resolved on rails; the landing itself is not flown.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 10,
		"mission_id": "I07",
		"label": "M07",
		"title": "Mercury Flyby",
		"world": "Mercury",
		"world_id": "mercury",
		"trial": false,
		"interplanetary": true,
		"mission_class": "flyby",
		"learn": "Today you learn how a flyby budget skips orbit insertion.",
		"brief": "Cruise for 180 days to Mercury inside a 116-day launch window. This is a flyby-only profile with a 5,500 m/s budget and no landing. The arrival beat is resolved on rails.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 11,
		"mission_id": "I08",
		"label": "M08",
		"title": "Venus Orbit",
		"world": "Venus",
		"world_id": "venus",
		"trial": false,
		"interplanetary": true,
		"mission_class": "orbit",
		"learn": "Today you learn why Venus orbit uses a fully propulsive arrival.",
		"brief": "Cruise for 150 days to Venus inside a 584-day window. This model has no Venus aerocapture, so arrival uses propulsive orbit insertion only and a 6,200 m/s budget. The arrival beat is resolved on rails.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 12,
		"mission_id": "I09",
		"label": "M09",
		"title": "Jupiter Flyby",
		"world": "Jupiter",
		"world_id": "jupiter",
		"trial": false,
		"interplanetary": true,
		"mission_class": "flyby",
		"learn": "Today you learn how a long outer-planet cruise uses the outer boil-off profile.",
		"brief": "The Jupiter cruise lasts 1,000 days inside a 399-day window. This is a flyby with a 6,300 m/s budget, no landing and the outer-cruise boil-off profile. The arrival beat is resolved on rails.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 13,
		"mission_id": "I10",
		"label": "M10",
		"title": "Saturn Flyby",
		"world": "Saturn",
		"world_id": "saturn",
		"trial": false,
		"interplanetary": true,
		"mission_class": "flyby",
		"learn": "Today you learn how a flyby mission carries an uncrewed lander beat.",
		"brief": "The Saturn cruise lasts 2,200 days inside a 378-day window. The profile is a flyby with an uncrewed Titan lander beat and a 7,300 m/s budget. No crewed landing is attempted, and the arrival beat is resolved on rails.",
		"realism_tag": "Mission profile",
	},
	{
		"step": 14,
		"mission_id": "I11",
		"label": "M11",
		"title": "Uranus Orbiter",
		"world": "Uranus",
		"world_id": "uranus",
		"trial": false,
		"interplanetary": true,
		"mission_class": "orbit",
		"learn": "Today you learn how a high-ellipse orbiter with a probe is profiled as an extrapolated case.",
		"brief": "This label marks the mission as a simulation extrapolation. A 3,300-day cruise inside a 370-day window leads to a high-ellipse orbit and probe release with a 9,900 m/s budget. No landing is attempted, and the arrival beat is resolved on rails.",
		"realism_tag": "Simulation extrapolation",
	},
	{
		"step": 15,
		"mission_id": "I12",
		"label": "M12",
		"title": "Neptune Flyby",
		"world": "Neptune",
		"world_id": "neptune",
		"trial": false,
		"interplanetary": true,
		"mission_class": "flyby",
		"learn": "Today you learn how the farthest flyby is profiled as an extrapolated case.",
		"brief": "This label marks the mission as a simulation extrapolation. A 4,500-day cruise inside a 367-day window ends in a Neptune flyby with an 8,250 m/s budget. No landing is attempted, and the arrival beat is resolved on rails.",
		"realism_tag": "Simulation extrapolation",
	},
]


static func _enrich(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	var mid := str(out.get("mission_id", ""))
	out["id"] = mid
	out["xp"] = XpRulesScript.step_xp(mid)
	out["mission_name"] = "%s %s" % [str(out.get("label", "")), str(out.get("title", ""))]
	if bool(out.get("interplanetary", false)):
		var m: Dictionary = InterplanetaryRulesScript.get_mission(mid)
		if not m.is_empty():
			out["mission_name"] = str(m.get("display_name", out["mission_name"]))
			out["destination"] = str(m.get("destination", out.get("world_id", "")))
			out["arrival_mode"] = str(m.get("arrival_mode", ""))
			out["dv_budget"] = float(m.get("dv_budget", 0.0))
			out["realism_tag"] = str(m.get("realism_tag", out.get("realism_tag", "")))
			out["no_landing"] = bool(m.get("no_landing", false))
			out["arrival_resolution"] = str(m.get("arrival_resolution", "on_rails"))
	else:
		var def_id := "leo_earth" if mid == "earth_orbit_01" else mid
		var mdef: Dictionary = MissionDefsScript.get_def(def_id)
		if not mdef.is_empty():
			out["dv_budget"] = float(mdef.get("dv_budget", 0.0))
			out["profile"] = str(mdef.get("profile", ""))
		out["arrival_resolution"] = "flown"
	return out


static func get_steps() -> Array:
	var out: Array = []
	for raw in STEPS:
		out.append(_enrich(raw as Dictionary))
	return out


static func get_step(step_number: int) -> Dictionary:
	for raw in STEPS:
		if int((raw as Dictionary).get("step", 0)) == step_number:
			return _enrich(raw as Dictionary)
	return {}


static func get_step_by_mission(mission_id: String) -> Dictionary:
	var key := canonical_mission_id(mission_id)
	for raw in STEPS:
		if str((raw as Dictionary).get("mission_id", "")) == key:
			return _enrich(raw as Dictionary)
	return {}


static func canonical_mission_id(mission_id: String) -> String:
	var key := str(mission_id).strip_edges()
	if key == "":
		return ""
	for raw in STEPS:
		var mid := str((raw as Dictionary).get("mission_id", ""))
		if mid == key or mid.to_lower() == key.to_lower():
			return mid
	return key


static func has_mission(mission_id: String) -> bool:
	return not get_step_by_mission(mission_id).is_empty()


static func is_ladder_mission(mission_id: String) -> bool:
	return has_mission(mission_id)


static func step_number_for_mission(mission_id: String) -> int:
	var s := get_step_by_mission(mission_id)
	return int(s.get("step", 0))


static func mission_id_for_step(step_number: int) -> String:
	return str(get_step(step_number).get("mission_id", ""))


static func mission_ids() -> Array:
	var out: Array = []
	for raw in STEPS:
		out.append(str((raw as Dictionary).get("mission_id", "")))
	return out


static func total_steps() -> int:
	return STEPS.size()


static func is_trial_step(step_number: int) -> bool:
	return step_number >= 1 and step_number <= TRIAL_STEP_COUNT


static func next_step_number(step_number: int) -> int:
	return step_number + 1 if step_number >= 1 and step_number < STEPS.size() else 0


static func next_mission_id(mission_id: String) -> String:
	var n := step_number_for_mission(mission_id)
	if n <= 0:
		return ""
	return mission_id_for_step(n + 1)


static func xp_for_step(step_number: int) -> int:
	return int(get_step(step_number).get("xp", 0))


## Contiguous world groups in step order: Earth (1-2), Moon (3), Earth (4-5),
## Moon (6-7), Mars (8-9), Mercury, Venus, Jupiter, Saturn, Uranus, Neptune.
## Steps stay in numeric order; each group starts when the world label changes.
static func world_groups() -> Array:
	var groups: Array = []
	var current: Dictionary = {}
	for raw in STEPS:
		var s: Dictionary = raw
		var world := str(s.get("world", ""))
		if current.is_empty() or str(current.get("world", "")) != world:
			if not current.is_empty():
				groups.append(current)
			current = {
				"world": world,
				"world_id": str(s.get("world_id", "")),
				"trial_group": bool(s.get("trial", false)),
				"title": world,
				"steps": [],
			}
		(current["steps"] as Array).append(int(s.get("step", 0)))
	if not current.is_empty():
		groups.append(current)
	# Multi-step world groups get a short range label for calm headings.
	for g in groups:
		var w := str((g as Dictionary).get("world", ""))
		var step_list: Array = (g as Dictionary).get("steps", [])
		if not step_list.is_empty():
			var first := int(step_list[0])
			var last := int(step_list[step_list.size() - 1])
			if first != last:
				(g as Dictionary)["title"] = "%s · steps %d-%d" % [w, first, last]
	return groups


static func validate() -> Array:
	var issues: Array = []
	if STEPS.size() != STEP_COUNT:
		issues.append("ladder step count is %d" % STEPS.size())
	var expected_mids: Array = ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]
	for i in range(1, 13):
		expected_mids.append("I%02d" % i)
	var seen: Dictionary = {}
	for i in STEPS.size():
		var s: Dictionary = STEPS[i]
		var num := int(s.get("step", 0))
		if num != i + 1:
			issues.append("step numbers must be ordered 1-15")
		var mid := str(s.get("mission_id", ""))
		if seen.has(mid):
			issues.append("duplicate ladder mission id: " + mid)
		seen[mid] = true
		if i < expected_mids.size() and mid != str(expected_mids[i]):
			issues.append("step %d must be %s, got %s" % [num, str(expected_mids[i]), mid])
		if XpRulesScript.step_xp(mid) <= 0:
			issues.append("step %d XP missing" % num)
		var text := str(s.get("learn", "")) + " " + str(s.get("brief", "")) + " " + str(s.get("title", ""))
		if text.contains("!"):
			issues.append("step %d copy contains an exclamation mark" % num)
		var brief := str(s.get("brief", ""))
		# 2-4 calm sentences, counted by terminal periods.
		var sentences := 0
		for part in brief.split(".", false):
			if part.strip_edges() != "":
				sentences += 1
		if sentences < 2 or sentences > 4:
			issues.append("step %d brief must have 2-4 sentences, got %d" % [num, sentences])
		if num <= 3:
			if str(s.get("mission_id", "")) == "earth_coastal_01":
				var mdef := MissionDefsScript.get_def("earth_coastal_01")
				if mdef.is_empty():
					issues.append("mission def missing for earth_coastal_01")
			elif str(s.get("mission_id", "")) == "earth_orbit_01":
				if MissionDefsScript.get_def("leo_earth").is_empty():
					issues.append("mission def missing for leo_earth")
			elif str(s.get("mission_id", "")) == "moon_touchdown":
				if MissionDefsScript.get_def("moon_touchdown").is_empty():
					issues.append("mission def missing for moon_touchdown")
		else:
			var ir := InterplanetaryRulesScript.get_mission(mid)
			if ir.is_empty():
				issues.append("interplanetary mission missing: " + mid)
			elif str(ir.get("destination", "")) != str(s.get("world_id", "")):
				issues.append("world label mismatch for " + mid)
			if bool(s.get("interplanetary", false)) and bool(ir.get("no_landing", false)):
				var b := brief.to_lower()
				if b.contains("land the") or b.contains("set both stages down") or b.contains("plant "):
					issues.append("step %d claims a landing on a no-landing mission" % num)
			if str(s.get("realism_tag", "")) != str(ir.get("realism_tag", "")):
				issues.append("realism tag mismatch for " + mid)
	if seen.size() != STEP_COUNT:
		issues.append("ladder must have 15 unique mission ids")
	return issues
