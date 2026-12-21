extends RefCounted
## Round 47: one shared live readout for the hangar editor.
## No new mass or delta-v formulas: the destination delta-v comes from
## LaunchPlan.evaluate (the launch sheet path) and mass/stage numbers come from
## RocketMath.evaluate (the same source the pad uses). The default destination
## is the launch sheet's pre-selected Earth destination.

const LaunchPlanScript = preload("res://scripts/launch_plan.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")

const PLANET_ID := "earth"
const READOUT_PARTS := ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]

## Test hook: extra frames before a changed design's numbers are evaluated.
## Zero in normal play, so the readout updates in the same edit call.
static var eval_delay_frames: int = 0

static func mission_id() -> String:
	return LaunchPlanScript.mission_for_world(PLANET_ID)

static func destination_label() -> String:
	var mission: Dictionary = MissionCatalogScript.get_mission(mission_id())
	var nm := str(mission.get("name", "Earth Orbit / 01"))
	return nm.split(" / ")[0].strip_edges().to_upper()

static func mission_payload_kg() -> float:
	var mdef: Dictionary = LaunchPlanScript.mission_def(mission_id())
	return float(mdef.get("payload_kg", 0.0))

static func stage_count(design) -> int:
	if design == null:
		return 1
	var count := 0
	if str(design.get_slot_id("booster_engine")) != "":
		count += 1
	if str(design.get_slot_id("ship_engine")) != "":
		count += 1
	return maxi(1, count)

## Part ids only. Finishes and UI state do not change these numbers.
static func design_key(design) -> String:
	if design == null:
		return ""
	var ids: Array = []
	for slot in READOUT_PARTS:
		ids.append(str(design.get_slot_id(slot)))
	return "|".join(PackedStringArray(ids))

static func evaluate(design) -> Dictionary:
	var mid := mission_id()
	var mdef: Dictionary = LaunchPlanScript.mission_def(mid)
	var payload := float(mdef.get("payload_kg", 0.0))
	var launch_ev: Dictionary = LaunchPlanScript.evaluate(design, mid, PLANET_ID)
	var wi: int = RocketMathScript.world_index(PLANET_ID)
	var math_ev: Dictionary = RocketMathScript.evaluate(design, wi, payload)
	var valid: bool = bool(math_ev.get("valid", false))
	var c: Dictionary = RocketMathScript.combo_from_design(design) if design != null else {}
	var dv_total := float(launch_ev.get("have_dv", 0.0))
	var dv1 := float(math_ev.get("dv1_ideal", 0.0)) if valid else 0.0
	var dv2 := float(math_ev.get("dv2_ideal", 0.0)) if valid else 0.0
	if valid and not bool(c.get("valid", false)):
		dv1 = 0.0
		dv2 = 0.0
	return {
		"destination": destination_label(),
		"planet_id": PLANET_ID,
		"mission_id": mid,
		"mission_name": str(launch_ev.get("mission_name", mid)),
		"payload_kg": float(launch_ev.get("payload_kg", payload)) if launch_ev.has("payload_kg") else payload,
		"mass_kg": float(math_ev.get("wet_mass_kg", 0.0)),
		"wet_mass_kg": float(math_ev.get("wet_mass_kg", 0.0)),
		"dry_mass_kg": float(math_ev.get("dry_mass_kg", 0.0)),
		"stage_count": stage_count(design),
		"dv_mps": dv_total,
		"stage1_dv_mps": dv1,
		"stage2_dv_mps": dv2,
		"valid": valid,
	}

static func _signed_int(v: float) -> String:
	var r := int(round(v))
	if r > 0:
		return "+%d" % r
	return str(r)

static func _suffix(change: Dictionary, advanced: bool) -> String:
	if change.is_empty():
		return ""
	var out := " · delta-v %s m/s" % _signed_int(float(change.get("dv_mps", 0.0)))
	if advanced:
		out += " · mass %s t" % _signed_int(float(change.get("mass_t", 0.0)))
	elif absf(float(change.get("mass_t", 0.0))) >= 0.5:
		out += " · mass %s t" % _signed_int(float(change.get("mass_t", 0.0)))
	return out

static func format_pending(advanced: bool, has_previous: bool = false) -> String:
	var base := "%s · payload %.0f kg" % [destination_label(), mission_payload_kg()]
	var suffix := ""
	if has_previous:
		suffix = " · delta-v ... m/s" + (" · mass ... t" if advanced else "")
	if advanced:
		return base + " · MASS ... · DRY ... · WET ... · STAGES ... · DELTA-V ... m/s (S1 ... + S2 ...)" + suffix
	return base + " · MASS ... · DELTA-V ... m/s · STAGES ..." + suffix

static func format_value(v: Dictionary, advanced: bool, change: Dictionary = {}) -> String:
	var base := "%s · payload %.0f kg" % [str(v.get("destination", destination_label())), float(v.get("payload_kg", mission_payload_kg()))]
	var suffix := _suffix(change, advanced)
	if advanced:
		return base + " · MASS %.0f t · DRY %.0f t · WET %.0f t · %d STAGES · DELTA-V %.0f m/s (S1 %.0f + S2 %.0f)" % [
			float(v.get("mass_kg", 0.0)) / 1000.0,
			float(v.get("dry_mass_kg", 0.0)) / 1000.0,
			float(v.get("wet_mass_kg", 0.0)) / 1000.0,
			int(v.get("stage_count", 1)),
			float(v.get("dv_mps", 0.0)),
			float(v.get("stage1_dv_mps", 0.0)),
			float(v.get("stage2_dv_mps", 0.0)),
		] + suffix
	return base + " · MASS %.0f t · DELTA-V %.0f m/s · %d STAGES" % [
		float(v.get("mass_kg", 0.0)) / 1000.0,
		float(v.get("dv_mps", 0.0)),
		int(v.get("stage_count", 1)),
	] + suffix

static func change_between(previous: Dictionary, current: Dictionary) -> Dictionary:
	if previous.is_empty() or current.is_empty():
		return {}
	return {
		"dv_mps": float(current.get("dv_mps", 0.0)) - float(previous.get("dv_mps", 0.0)),
		"mass_t": (float(current.get("wet_mass_kg", 0.0)) - float(previous.get("wet_mass_kg", 0.0))) / 1000.0,
	}

## Save comparison without changing the save format or touching SaveStore.
static func fingerprint(design) -> String:
	if design == null:
		return ""
	var raw: Dictionary = design.to_dict() if design.has_method("to_dict") else {}
	var dname := str(raw.get("design_name", "")).strip_edges()
	if dname == "":
		return ""
	var clean: Dictionary = SaveStoreScript.sanitize_design(raw, dname)
	clean["design_name"] = dname
	return JSON.stringify(clean, "", true)

static func saved_matches(design) -> bool:
	var fp := fingerprint(design)
	if fp == "":
		return false
	var raw: Dictionary = design.to_dict() if design.has_method("to_dict") else {}
	var dname := str(raw.get("design_name", "")).strip_edges()
	var data: Dictionary = SaveStoreScript.load_data()
	var designs = data.get("designs", {})
	if not (designs is Dictionary) or not (designs as Dictionary).has(dname):
		return false
	var saved_raw: Dictionary = (designs as Dictionary)[dname]
	var saved_clean: Dictionary = SaveStoreScript.sanitize_design(saved_raw, dname)
	saved_clean["design_name"] = dname
	return JSON.stringify(saved_clean, "", true) == fp
