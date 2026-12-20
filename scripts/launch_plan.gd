extends RefCounted
## Round 39: pure launch destination model for the Launch Sheet.
## One destination per world (the first real flight mission on that world),
## the existing RocketMath reachability check, plain-word reasons and one fix hint.
## No scene nodes, no state.

const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

const WORLD_ORDER := ["earth", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]

## First non-interplanetary catalog mission per world (the flyable one).
static func default_missions() -> Dictionary:
	var out: Dictionary = {}
	for pid in WORLD_ORDER:
		for m in MissionCatalogScript.get_missions_for_planet(pid):
			var mid := str((m as Dictionary).get("id", ""))
			if mid != "" and not mid.begins_with("I"):
				out[pid] = mid
				break
	return out

static func mission_for_world(planet_id: String) -> String:
	return str(default_missions().get(planet_id, ""))

static func world_for_mission(mission_id: String) -> String:
	var mission: Dictionary = MissionCatalogScript.get_mission(mission_id)
	var pid := str(mission.get("planet_id", ""))
	return pid if WORLD_ORDER.has(pid) else ""

static func mission_def(mission_id: String) -> Dictionary:
	var def_id := "leo_earth" if mission_id == "earth_orbit_01" else mission_id
	return MissionDefsScript.get_def(def_id)

## Delta-v the mission needs. Orbit: the orbit budget. Hop: booster climb plus
## ship climb. Deep-space / interplanetary plans are not offered on the sheet.
static func need_dv(mdef: Dictionary) -> float:
	if mdef.is_empty():
		return 0.0
	if str(mdef.get("profile", "")) == "orbit":
		return float(mdef.get("dv_budget", 0.0))
	if mdef.has("booster_dv_min") or mdef.has("ship_dv_min"):
		return float(mdef.get("booster_dv_min", 0.0)) + float(mdef.get("ship_dv_min", 0.0))
	return float(mdef.get("dv_budget", 0.0))

## Delta-v the current rocket brings to this mission (sum of both stages).
static func have_dv(design, mdef: Dictionary) -> float:
	if design == null:
		return 0.0
	var c: Dictionary = RocketMathScript.combo_from_design(design)
	if not bool(c.get("valid", false)):
		return 0.0
	var payload: float = float(mdef.get("payload_kg", 0.0))
	var launch_payload: float = float(mdef.get("launch_payload_kg", 0.0))
	return RocketMathScript.dv1_ideal(c, launch_payload) + RocketMathScript.dv2_ideal(c, payload)

## One plain-word reason for a RocketMath refusal code.
static func plain_reason(code: int, planet_name: String) -> String:
	match code:
		RocketMathScript.CODE_TWR_LAUNCH, RocketMathScript.CODE_LOW_TWR:
			return "The engines are too weak to lift this rocket off %s." % planet_name
		RocketMathScript.CODE_SHIP_TWR:
			return "The ship engine is too weak to land on %s." % planet_name
		RocketMathScript.CODE_BOOSTER_DV, RocketMathScript.CODE_SHIP_DV:
			return "The rocket does not have enough fuel to reach %s." % planet_name
		RocketMathScript.CODE_BOOSTER_LANDING, RocketMathScript.CODE_SHIP_LANDING:
			return "The rocket does not have enough landing fuel for %s." % planet_name
		RocketMathScript.CODE_NO_LEO:
			return "The rocket cannot reach orbit around %s." % planet_name
		RocketMathScript.CODE_NO_LEAVE, RocketMathScript.CODE_IMPRACTICAL:
			return "The rocket does not have enough fuel to reach %s." % planet_name
		RocketMathScript.CODE_UNKNOWN_PART:
			return "The rocket has a part that is not known."
	return "The rocket cannot complete this flight to %s." % planet_name

## One plain fix hint for a RocketMath refusal code.
static func fix_hint(code: int) -> String:
	match code:
		RocketMathScript.CODE_TWR_LAUNCH, RocketMathScript.CODE_LOW_TWR, RocketMathScript.CODE_SHIP_TWR:
			return "Change to a stronger engine in the Hangar."
		RocketMathScript.CODE_BOOSTER_DV, RocketMathScript.CODE_SHIP_DV, RocketMathScript.CODE_BOOSTER_LANDING, RocketMathScript.CODE_SHIP_LANDING:
			return "Add a tank in the Hangar."
		_:
			return "Add a tank or change the engine in the Hangar."

## Evaluate one destination for the current rocket.
## Returns: mission_id, planet_id, planet_name, mission_name, code, reachable,
## reason, fix_hint, need_dv, have_dv.
static func evaluate(design, mission_id: String, planet_id: String = "") -> Dictionary:
	var mission: Dictionary = MissionCatalogScript.get_mission(mission_id)
	var pid := planet_id
	if pid == "":
		pid = str(mission.get("planet_id", "earth"))
	var planet: Dictionary = PlanetCatalogScript.get_planet(pid)
	var out: Dictionary = {
		"mission_id": mission_id,
		"planet_id": pid,
		"planet_name": str(planet.get("name", pid.capitalize())),
		"mission_name": str(mission.get("name", mission_id)),
		"code": 0,
		"reachable": false,
		"reason": "",
		"fix_hint": "",
		"need_dv": 0.0,
		"have_dv": 0.0,
	}
	if mission.is_empty():
		out["reason"] = "No flight goes to this world yet."
		out["fix_hint"] = "Pick another world."
		return out
	var mdef: Dictionary = mission_def(mission_id)
	if mdef.is_empty():
		out["reason"] = "This destination is a fleet plan, not a flight. Pick another world."
		out["fix_hint"] = "Pick another world."
		return out
	out["need_dv"] = need_dv(mdef)
	out["have_dv"] = have_dv(design, mdef)
	if design == null:
		out["reason"] = "You have no rocket yet."
		out["fix_hint"] = "Build a rocket in the Hangar."
		return out
	if design.has_method("is_complete") and not bool(design.is_complete()):
		out["reason"] = "Your rocket stack is not complete."
		out["fix_hint"] = "Finish the stack in the Hangar."
		return out
	var ids: Array = RocketMathScript.combo_ids_from_design(design)
	var code: int = RocketMathScript.evaluate_mission(ids, mdef)
	out["code"] = code
	if code == RocketMathScript.CODE_OK:
		out["reachable"] = true
		out["reason"] = "The rocket can reach this world."
		out["fix_hint"] = ""
		return out
	var why: String = MissionDefsScript.reason_text(code, mdef, design)
	out["detail"] = why
	out["reason"] = plain_reason(code, str(out["planet_name"]))
	out["fix_hint"] = fix_hint(code)
	return out
