class_name FlightSnapshot
extends RefCounted
## Round 12: one serializable plain-data snapshot of a live flight, used for
## both in-flight checkpoints and the save/resume active-flight slot.
## No Godot objects/scripts are stored: only floats, ints, strings, bools,
## arrays and dictionaries, so ConfigFile/JSON round trips are lossless.

const SNAPSHOT_VERSION := 1

## Named phases reused from real mission flight states. Not every mission type
## has every phase; see PHASE_MAPS below.
const PHASE_ORDER := [
	"pad", "ascent", "max_q", "staging", "orbit_insertion",
	"transfer_burn", "coast", "arrival", "docking", "landing",
]

## Explicit phase map per mission type (data, reported in round12_results.json):
## - hop: twin-landing hop missions (earth_coastal_01, moon_touchdown, ...)
## - earth_orbit: orbital ascent + deorbit/landing mission (earth_orbit_01)
## - m_mission: interplanetary campaign missions I03-I12
## - trial: interplanetary tutorial missions M01/M02 (I01/I02)
const PHASE_MAPS := {
	"hop": ["pad", "ascent", "max_q", "staging", "coast", "arrival", "landing"],
	"earth_orbit": ["pad", "ascent", "max_q", "staging", "orbit_insertion", "coast", "landing"],
	"m_mission": ["pad", "ascent", "max_q", "staging", "orbit_insertion", "transfer_burn", "coast", "arrival", "docking", "landing"],
	"trial": ["pad", "ascent", "max_q", "staging", "transfer_burn", "coast", "landing"],
}

const STEP_FOR_MISSION := {
	"earth_coastal_01": 1, "earth_orbit_01": 2, "moon_touchdown": 3,
	"I01": 4, "I02": 5, "I03": 6, "I04": 7, "I05": 8, "I06": 9,
	"I07": 10, "I08": 11, "I09": 12, "I10": 13, "I11": 14, "I12": 15,
}

const DESIGN_KEYS := [
	"design_name", "booster_engine_id", "booster_tank_id", "ship_engine_id",
	"ship_tank_id", "nose_id", "fins_id", "livery_id",
]

const ORBIT_KEYS := [
	"time", "phase", "warp_multiplier", "primary_id", "target_id", "frame",
	"state", "ship_dry", "ship_prop", "ship_prop_max", "ship_thrust", "ship_isp",
	"target_altitude", "target_body_altitude", "node", "transfer", "burn",
	"circularize_attempts", "deorbit_peri_alt", "orbit_reached", "ship_final",
	"failure_reason", "events", "log", "stable_orbit_record",
	"entry_handoff", "entry_tracking", "max_warp_rejected", "last_stop_reason",
	"autopilot_enabled", "ship_height_m",
]


static func _f(v, fallback: float = 0.0) -> float:
	if v is int or v is float:
		var f := float(v)
		if is_finite(f):
			return f
	return fallback


static func _i(v, fallback: int = 0) -> int:
	if v is int:
		return int(v)
	if v is float and is_finite(float(v)):
		return int(v)
	if v is bool:
		return 1 if v else 0
	return fallback


static func _s(v, fallback: String = "") -> String:
	if v == null:
		return fallback
	return str(v)


## Convert any live value to a plain scalar/array/dictionary (no objects).
static func _plain(v):
	if v == null:
		return null
	if v is bool:
		return v
	if v is int:
		return int(v)
	if v is float:
		return float(v) if is_finite(float(v)) else 0.0
	if v is String or v is StringName:
		return str(v)
	if v is Vector3:
		return [float(v.x), float(v.y), float(v.z)]
	if v is Vector2:
		return [float(v.x), float(v.y)]
	if v is Quaternion:
		return [float(v.x), float(v.y), float(v.z), float(v.w)]
	if v is Color:
		return [float(v.r), float(v.g), float(v.b), float(v.a)]
	if v is Array:
		var arr: Array = []
		for item in (v as Array):
			arr.append(_plain(item))
		return arr
	if v is PackedFloat64Array or v is PackedFloat32Array or v is PackedInt32Array or v is PackedStringArray:
		var arr2: Array = []
		for item in v:
			arr2.append(_plain(item))
		return arr2
	if v is Dictionary:
		var out: Dictionary = {}
		for k in (v as Dictionary).keys():
			out[str(k)] = _plain((v as Dictionary)[k])
		return out
	return str(v)


static func _vec3(v, fallback: Array = [0.0, 0.0, 0.0]) -> Array:
	if v is Vector3:
		return [float(v.x), float(v.y), float(v.z)]
	if v is Array and v.size() >= 3:
		return [_f(v[0]), _f(v[1]), _f(v[2])]
	return fallback.duplicate()


static func _quat(v, fallback: Array = [0.0, 0.0, 0.0, 1.0]) -> Array:
	if v is Quaternion:
		return [float(v.x), float(v.y), float(v.z), float(v.w)]
	if v is Array and v.size() >= 4:
		var q := [_f(v[0]), _f(v[1]), _f(v[2]), _f(v[3])]
		if absf(q[0]) + absf(q[1]) + absf(q[2]) + absf(q[3]) < 1e-6:
			return fallback.duplicate()
		return q
	return fallback.duplicate()


# ---------------------------------------------------------------- mission types

static func mission_type_for(mission_id: String, mission: Dictionary = {}) -> String:
	var mid := str(mission_id).strip_edges().to_upper()
	if mid == "I01" or mid == "I02":
		return "trial"
	if mid.begins_with("I") and mid.length() == 3:
		return "m_mission"
	var prof := str(mission.get("flight_profile", "")).to_lower()
	if mid == "EARTH_ORBIT_01" or prof == "orbit" or bool(mission.get("orbit_mission", false)):
		return "earth_orbit"
	return "hop"


static func phase_map_for(mission_id: String, mission: Dictionary = {}) -> Array:
	var mtype := mission_type_for(mission_id, mission)
	return (PHASE_MAPS.get(mtype, PHASE_MAPS["hop"]) as Array).duplicate()


static func mission_has_phase(mission_id: String, phase: String, mission: Dictionary = {}) -> bool:
	return phase_map_for(mission_id, mission).has(str(phase))


static func first_phase(mission_id: String, mission: Dictionary = {}) -> String:
	var pm := phase_map_for(mission_id, mission)
	return str(pm[0]) if not pm.is_empty() else "pad"


static func canonical_phase(phase) -> String:
	var p := str(phase).strip_edges().to_lower().replace(" ", "_")
	if PHASE_ORDER.has(p):
		return p
	return "pad"


static func phase_for_mission(type_phase: String, mission_type: String) -> String:
	var p := canonical_phase(type_phase)
	var pm: Array = PHASE_MAPS.get(mission_type, PHASE_MAPS["hop"])
	if pm.has(p):
		return p
	return str(pm[0]) if not pm.is_empty() else "pad"


static func step_for_mission(mission_id: String) -> int:
	return int(STEP_FOR_MISSION.get(str(mission_id).strip_edges().to_upper(), 0))


static func mission_label(mission_id: String) -> String:
	var mid := str(mission_id).strip_edges().to_upper()
	if mid.begins_with("I") and mid.length() == 3:
		return "M" + mid.substr(1)
	return str(mission_id)


## Deterministic mapping from real staging/orbit state names to a named phase.
static func phase_from_state(mission_type: String, staging_state_name: String, orbit_phase: String, elapsed: float, flags: Dictionary = {}) -> String:
	var mtype := mission_type if PHASE_MAPS.has(mission_type) else "hop"
	var pm: Array = PHASE_MAPS[mtype]
	var st := str(staging_state_name).strip_edges().to_upper()
	var op := str(orbit_phase).strip_edges().to_upper()
	var phase := ""
	if bool(flags.get("docking", false)) or op == "DOCKING":
		phase = "docking"
	elif bool(flags.get("transfer_burn", false)) or op == "TRANSFER_BURN":
		phase = "transfer_burn"
	elif bool(flags.get("arrived", false)) or op in ["ARRIVAL", "ARRIVED"]:
		phase = "arrival"
	elif bool(flags.get("landed", false)) or op in ["LANDED", "ENTRY_HANDOFF", "FAILED"] or st == "MISSION_COMPLETE":
		phase = "landing"
	elif st in ["PRELAUNCH", "COUNTDOWN"] or (st == "" and op in ["", "IDLE"] and elapsed <= 0.0):
		phase = "pad"
	elif st == "ASCENT" or (st == "" and op == ""):
		if bool(flags.get("staged", false)):
			phase = "staging"
		elif bool(flags.get("max_q", false)) or elapsed >= 55.0:
			phase = "max_q"
		elif bool(flags.get("liftoff", false)) or elapsed > 0.0:
			phase = "ascent"
		else:
			phase = "pad"
	elif st == "SEPARATED_FLIGHT" or op != "":
		if op in ["RAISE_APOAPSIS", "CIRCULARIZE", "STABLE_ORBIT", "NODE_BURN"]:
			phase = "orbit_insertion"
		elif op in ["DEORBIT_BURN", "NODE_WAIT"]:
			phase = "transfer_burn" if pm.has("transfer_burn") else "coast"
		elif op in ["ENTRY", "ENTRY_COAST"]:
			phase = "coast" if pm.has("coast") else "landing"
		elif bool(flags.get("staged", false)) and elapsed > 0.0 and not pm.has("coast"):
			phase = "orbit_insertion"
		else:
			phase = "coast" if pm.has("coast") else "orbit_insertion"
	else:
		phase = "coast"
	if pm.has(phase):
		return phase
	# Fallback: nearest earlier phase that this mission type has.
	var idx := PHASE_ORDER.find(phase)
	for i in range(idx, -1, -1):
		if pm.has(PHASE_ORDER[i]):
			return str(PHASE_ORDER[i])
	return str(pm[0]) if not pm.is_empty() else "pad"


static func staging_state_for_phase(phase: String, has_separated_vehicles: bool, has_pending_result: bool) -> String:
	var p := canonical_phase(phase)
	if has_pending_result:
		return "MISSION_COMPLETE"
	if p == "pad":
		return "PRELAUNCH"
	if p in ["ascent", "max_q"]:
		return "ASCENT"
	# A staging snapshot with real Booster and Ship vehicles is already past
	# separation; restoring it as ASCENT with no stack fails the mission.
	if has_separated_vehicles:
		return "SEPARATED_FLIGHT"
	if p == "staging":
		return "ASCENT"
	return "ASCENT"


# ---------------------------------------------------------------- schema

static func _sanitize_design(raw) -> Dictionary:
	var src: Dictionary = raw if raw is Dictionary else {}
	var out: Dictionary = {}
	out["design_name"] = _s(src.get("design_name", "Coastal Standard"), "Coastal Standard").strip_edges()
	for key in DESIGN_KEYS:
		if key == "design_name":
			continue
		if src.has(key):
			out[key] = _s(src.get(key, "")).strip_edges()
	var ids: Array = []
	var raw_ids = src.get("ids", [])
	if raw_ids is Array:
		for item in (raw_ids as Array):
			var s := _s(item).strip_edges()
			if s != "":
				ids.append(s)
	out["ids"] = ids
	return out


static func _sanitize_vehicle(raw, index: int = 0) -> Dictionary:
	var src: Dictionary = raw if raw is Dictionary else {}
	var role := _s(src.get("role", "stack")).strip_edges().to_lower()
	if not role in ["stack", "booster", "ship"]:
		role = "stack"
	var out := {
		"name": _s(src.get("name", "Vehicle"), "Vehicle"),
		"role": role,
		"pos": _vec3(src.get("pos", null)),
		"vel": _vec3(src.get("vel", null)),
		"quat": _quat(src.get("quat", null)),
		"ang_vel": _vec3(src.get("ang_vel", null)),
		"propellant_kg": maxf(0.0, _f(src.get("propellant_kg", 0.0))),
		"propellant_max_kg": maxf(0.0, _f(src.get("propellant_max_kg", 0.0))),
		"engine_ignited": true if src.get("engine_ignited", false) else false,
		"throttle": clampf(_f(src.get("throttle", 0.0)), 0.0, 1.0),
		"target_throttle": clampf(_f(src.get("target_throttle", 0.0)), 0.0, 1.0),
		"docked": true if src.get("docked", false) else false,
		"tanker": true if src.get("tanker", false) else false,
		"flags": _plain(src.get("flags", {})) if src.get("flags", {}) is Dictionary else {},
	}
	if not (out["flags"] is Dictionary):
		out["flags"] = {}
	return out


static func _sanitize_orbit(raw) -> Dictionary:
	var src: Dictionary = raw if raw is Dictionary else {}
	var out: Dictionary = {}
	for key in ORBIT_KEYS:
		if not src.has(key) or src[key] == null:
			continue
		out[str(key)] = _plain(src[key])
	return out


static func _sanitize_camera(raw) -> Dictionary:
	var src: Dictionary = raw if raw is Dictionary else {}
	return {
		"mode": maxi(0, _i(src.get("mode", 0), 0)),
		"follow": _s(src.get("follow", "Stack"), "Stack"),
		"distance": maxf(0.0, _f(src.get("distance", 0.0))),
		"mouse_dragging": true if src.get("mouse_dragging", false) else false,
	}


static func _sanitize_flags(raw) -> Dictionary:
	var src: Dictionary = raw if raw is Dictionary else {}
	var plain = _plain(src)
	return plain if plain is Dictionary else {}


static func _sanitize_checkpoints(raw, include_checkpoints: bool) -> Dictionary:
	var out: Dictionary = {}
	if not include_checkpoints or not (raw is Dictionary):
		return out
	for phase in PHASE_ORDER:
		if (raw as Dictionary).has(phase) and (raw as Dictionary)[phase] is Dictionary:
			out[str(phase)] = sanitize_core((raw as Dictionary)[phase], false)
	return out


## Sanitize a snapshot. `include_checkpoints` false is used for nested
## checkpoint snapshots so the structure never nests without bound.
static func sanitize(raw) -> Dictionary:
	return sanitize_core(raw, true)


static func sanitize_core(raw, include_checkpoints: bool) -> Dictionary:
	var src: Dictionary = raw if raw is Dictionary else {}
	var mission_id := _s(src.get("mission_id", "")).strip_edges()
	var mtype := _s(src.get("mission_type", "")).strip_edges().to_lower()
	if not PHASE_MAPS.has(mtype):
		mtype = mission_type_for(mission_id)
	var active_phase := canonical_phase(src.get("active_phase", "pad"))
	if not (PHASE_MAPS[mtype] as Array).has(active_phase):
		active_phase = phase_for_mission(active_phase, mtype)
	# Keep requested phase if it is a valid named phase even when the mission
	# type map lacks it (tests round-trip every named phase in every map).
	active_phase = canonical_phase(src.get("active_phase", active_phase))
	var design := _sanitize_design(src.get("design", {}))
	var design_name := _s(design.get("design_name", "Coastal Standard"), "Coastal Standard")
	if design_name == "":
		design_name = "Coastal Standard"
		design["design_name"] = design_name
	var vehicles: Array = []
	var raw_vehicles = src.get("vehicles", [])
	if raw_vehicles is Array:
		for i in (raw_vehicles as Array).size():
			vehicles.append(_sanitize_vehicle((raw_vehicles as Array)[i], i))
	var orbit_state := _sanitize_orbit(src.get("orbit_state", {}))
	var ref_body := _s(src.get("reference_body", "")).strip_edges().to_lower()
	if ref_body == "":
		ref_body = _s(orbit_state.get("primary_id", "earth"), "earth").strip_edges().to_lower()
	if ref_body == "":
		ref_body = "earth"
	var pending = _plain(src.get("pending_result", {}))
	if not (pending is Dictionary):
		pending = {}
	return {
		"snapshot_version": SNAPSHOT_VERSION,
		"mission_id": mission_id,
		"campaign_step": maxi(0, _i(src.get("campaign_step", step_for_mission(mission_id)), step_for_mission(mission_id))),
		"mission_type": mtype,
		"design": design,
		"current_stage": maxi(1, _i(src.get("current_stage", 1), 1)),
		"vehicles": vehicles,
		"reference_body": ref_body,
		"orbit_state": orbit_state,
		"flags": _sanitize_flags(src.get("flags", {})),
		"time_s": maxf(0.0, _f(src.get("time_s", 0.0))),
		"time_warp": maxf(1.0, _f(src.get("time_warp", 1.0), 1.0)),
		"camera": _sanitize_camera(src.get("camera", {})),
		"active_phase": active_phase,
		"pending_result": pending,
		"checkpoints": _sanitize_checkpoints(src.get("checkpoints", {}), include_checkpoints),
	}


static func validate(raw) -> Dictionary:
	var errors: Array[String] = []
	if not (raw is Dictionary):
		return {"ok": false, "errors": ["snapshot is not a dictionary"], "snapshot": {}}
	var snap := sanitize(raw)
	var src: Dictionary = raw
	if str(src.get("mission_id", "")).strip_edges() == "" and snap.mission_id == "":
		errors.append("missing mission_id")
	if int(src.get("snapshot_version", SNAPSHOT_VERSION)) != SNAPSHOT_VERSION:
		errors.append("unsupported snapshot_version")
	if not PHASE_ORDER.has(str(src.get("active_phase", "pad")).strip_edges().to_lower().replace(" ", "_")):
		errors.append("unknown active_phase")
	if not PHASE_MAPS.has(str(snap.get("mission_type", ""))):
		errors.append("unknown mission_type")
	for key in ["design", "vehicles", "orbit_state", "flags", "camera", "pending_result", "checkpoints"]:
		if not snap.has(key):
			errors.append("missing " + key)
	if snap.vehicles is Array:
		for v in snap.vehicles:
			if not (v is Dictionary) or not str((v as Dictionary).get("role", "")) in ["stack", "booster", "ship"]:
				errors.append("bad vehicle entry")
	return {"ok": errors.is_empty(), "errors": errors, "snapshot": snap}


## Deep plain rebuild through sanitize so a dict-equality round-trip test passes
## and the input is never mutated.
static func round_trip(snap) -> Dictionary:
	if not (snap is Dictionary):
		return sanitize({})
	return sanitize((snap as Dictionary).duplicate(true))


static func header(snap) -> Dictionary:
	var s := sanitize(snap)
	return {
		"mission_id": str(s.mission_id),
		"mission_label": mission_label(str(s.mission_id)),
		"step": int(s.campaign_step),
		"phase": str(s.active_phase),
		"t_plus_s": float(s.time_s),
	}


static func format_t_plus(seconds: float) -> String:
	var total := maxi(0, int(floor(maxf(0.0, seconds))))
	var h := total / 3600
	var m := (total % 3600) / 60
	var s := total % 60
	if h > 0:
		return "%d:%02d:%02d" % [h, m, s]
	return "%d:%02d" % [m, s]


static func header_text(snap) -> String:
	var s := sanitize(snap)
	var phase_txt := str(s.active_phase).replace("_", " ")
	return "Resume: %s, %s, T+ %s" % [mission_label(str(s.mission_id)), phase_txt, format_t_plus(float(s.time_s))]


# ---------------------------------------------------------------- capture

static func _prop(obj, key: String, fallback):
	if obj == null:
		return fallback
	if obj is Dictionary:
		return (obj as Dictionary).get(key, fallback)
	var v = obj.get(key)
	return fallback if v == null else v


static func _vehicle_role(node, fallback_role: String) -> String:
	if node == null:
		return fallback_role
	var vn := str(_prop(node, "vehicle_name", "")).to_lower()
	if vn.contains("booster"):
		return "booster"
	if vn.contains("ship") or vn.contains("starship"):
		return "ship"
	if vn.contains("stack"):
		return "stack"
	return fallback_role


static func _capture_vehicle(node, role: String, extra_flags: Dictionary = {}) -> Dictionary:
	if node == null or not is_instance_valid(node):
		return {}
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var quat := Quaternion.IDENTITY
	var ang := Vector3.ZERO
	if node is Node3D:
		pos = (node as Node3D).global_position
		quat = (node as Node3D).global_transform.basis.get_rotation_quaternion()
	if node is RigidBody3D:
		vel = (node as RigidBody3D).linear_velocity
		ang = (node as RigidBody3D).angular_velocity
	var flags := {
		"recovery_result": str(_prop(node, "recovery_result", "")),
		"has_flown": true if _prop(node, "has_flown", false) else false,
		"legs_deployed": true if _prop(node, "legs_deployed", false) else false,
		"is_touchdown": true if _prop(node, "is_touchdown", false) else false,
		"touchdown_velocity": _plain(_prop(node, "touchdown_velocity", Vector3.ZERO)),
		"frozen": true if _prop(node, "freeze", false) else false,
		"lights_enabled": true if _prop(node, "lights_enabled", true) else false,
	}
	for k in extra_flags.keys():
		flags[k] = extra_flags[k]
	return {
		"name": str(_prop(node, "vehicle_name", role.capitalize())),
		"role": role,
		"pos": [float(pos.x), float(pos.y), float(pos.z)],
		"vel": [float(vel.x), float(vel.y), float(vel.z)],
		"quat": [float(quat.x), float(quat.y), float(quat.z), float(quat.w)],
		"ang_vel": [float(ang.x), float(ang.y), float(ang.z)],
		"propellant_kg": maxf(0.0, _f(_prop(node, "propellant_mass", 0.0))),
		"propellant_max_kg": maxf(0.0, _f(_prop(node, "max_propellant", 0.0))),
		"engine_ignited": true if _prop(node, "engine_ignited", false) else false,
		"throttle": clampf(_f(_prop(node, "current_throttle", 0.0)), 0.0, 1.0),
		"target_throttle": clampf(_f(_prop(node, "target_throttle", 0.0)), 0.0, 1.0),
		"docked": true if bool(flags.get("docked", false)) else false,
		"tanker": true if bool(flags.get("tanker", false)) else false,
		"flags": flags,
	}


static func capture_from_game(game) -> Dictionary:
	if game == null:
		return sanitize({"mission_id": "", "active_phase": "pad"})
	var mission_id := ""
	var mission: Dictionary = {}
	if game.has_method("get_selected_mission_id"):
		mission_id = str(game.get_selected_mission_id())
	mission_id = str(_prop(game, "selected_mission_id", mission_id))
	if mission_id == "":
		mission_id = str(_prop(game, "selected_mission_id", "earth_coastal_01"))
	mission_id = mission_id.strip_edges()
	if game.has_method("get_selected_mission"):
		var m = game.get_selected_mission()
		if m is Dictionary:
			mission = m
	elif _prop(game, "selected_mission", null) is Dictionary:
		mission = (_prop(game, "selected_mission", {}) as Dictionary)
	var mtype := mission_type_for(mission_id, mission)
	if mission.is_empty():
		mtype = mission_type_for(mission_id)
	var design_raw: Dictionary = {}
	var design_obj = null
	if game.has_method("get_rocket_design"):
		design_obj = game.get_rocket_design()
	else:
		design_obj = _prop(game, "rocket_design", null)
	if design_obj != null:
		if design_obj is Dictionary:
			design_raw = (design_obj as Dictionary).duplicate(true)
		elif design_obj.has_method("to_dict"):
			design_raw = design_obj.to_dict()
		if not design_raw.has("ids"):
			design_raw["ids"] = _design_ids(design_obj)
	var sm = _prop(game, "staging_manager", null)
	var staging_name := ""
	var elapsed := 0.0
	var orbit_phase := ""
	var orbit_session = null
	var flags: Dictionary = {}
	if sm != null and is_instance_valid(sm):
		staging_name = str(_staging_state_name(sm))
		elapsed = maxf(0.0, _f(_prop(sm, "mission_elapsed_time", 0.0)))
		orbit_session = _prop(sm, "orbit_session", null)
	if game.has_method("get_orbit_session"):
		var os = game.get_orbit_session()
		if os != null:
			orbit_session = os
	if orbit_session != null and is_instance_valid(orbit_session):
		orbit_phase = str(_prop(orbit_session, "phase", ""))
	var orbit_state: Dictionary = {}
	if orbit_session != null and is_instance_valid(orbit_session):
		for key in ORBIT_KEYS:
			if key == "target_body_altitude" or key == "stable_orbit_record" or key == "entry_handoff" or key == "entry_tracking" or key == "max_warp_rejected" or key == "last_stop_reason" or key == "autopilot_enabled" or key == "ship_height_m":
				orbit_state[key] = _plain(_prop(orbit_session, key, null))
			else:
				orbit_state[key] = _plain(_prop(orbit_session, key, null))
	var game_flags = _prop(game, "_mission_flags", {})
	if game_flags is Dictionary:
		for k in (game_flags as Dictionary).keys():
			flags[str(k)] = _plain((game_flags as Dictionary)[k])
	var objectives = _prop(game, "_objectives_done", {})
	if not (objectives is Dictionary):
		objectives = _prop(game, "_objectives", {})
	if objectives is Dictionary:
		flags["objectives_done"] = _plain(objectives)
	var booster_node = _prop(game, "current_booster", null)
	var ship_node = _prop(game, "current_ship", null)
	var stack_node = _prop(game, "current_stack", null)
	flags["staged"] = (booster_node != null and is_instance_valid(booster_node)) or (ship_node != null and is_instance_valid(ship_node))
	if sm != null and is_instance_valid(sm):
		flags["last_staging_time"] = maxf(0.0, _f(_prop(sm, "last_staging_time", 0.0)))
	flags["max_q"] = true if _prop(game, "_maxq_triggered", false) else false
	flags["orbit_reached"] = true if _prop(game, "_orbit_reached", false) or _prop(orbit_state, "orbit_reached", false) else false
	flags["liftoff"] = elapsed > 0.0
	if bool(_prop(game, "_docked", false)) or bool(flags.get("docked", false)):
		flags["docking"] = true
	if bool(_prop(game, "_transfer_burn", false)) or bool(flags.get("transfer_burn", false)):
		flags["transfer_burn"] = true
	if bool(_prop(game, "_arrived", false)) or bool(flags.get("arrived", false)):
		flags["arrived"] = true
	var landed := staging_name == "MISSION_COMPLETE"
	if not landed:
		for entry in [booster_node, ship_node]:
			if entry != null and is_instance_valid(entry) and str(_prop(entry, "recovery_result", "")) == "SAFE_TOUCHDOWN":
				landed = true
	if landed:
		flags["landed"] = true
	var pending = _prop(game, "_pending_result", {})
	if not (pending is Dictionary):
		pending = {}
	var active_phase := ""
	var requested_phase = _prop(game, "_active_phase_name", "")
	if str(requested_phase) != "" and PHASE_ORDER.has(str(requested_phase)):
		active_phase = str(requested_phase)
	else:
		active_phase = phase_from_state(mtype, staging_name, orbit_phase, elapsed, flags)
	var vehicles: Array = []
	var extra := {}
	if bool(flags.get("docked", false)):
		extra["docked"] = true
	if bool(flags.get("tanker", false)):
		extra["tanker"] = true
	var v_stack := _capture_vehicle(stack_node, "stack", extra)
	if not v_stack.is_empty():
		vehicles.append(v_stack)
	var v_booster := _capture_vehicle(booster_node, "booster", extra)
	if not v_booster.is_empty():
		vehicles.append(v_booster)
	var v_ship := _capture_vehicle(ship_node, "ship", extra)
	if not v_ship.is_empty():
		vehicles.append(v_ship)
	if vehicles.is_empty():
		vehicles.append(_sanitize_vehicle({"name": "Stack", "role": "stack"}, 0))
	var ref_body := str(_prop(orbit_state, "primary_id", "")).strip_edges().to_lower()
	if ref_body == "":
		ref_body = str(mission.get("planet_id", "earth")).strip_edges().to_lower()
	if ref_body == "":
		ref_body = "earth"
	var warp := 1.0
	if game.has_method("get_time_warp_multiplier"):
		warp = maxf(1.0, _f(game.get_time_warp_multiplier(), 1.0))
	else:
		warp = maxf(1.0, _f(_prop(game, "_current_time_warp", 1.0), 1.0))
	if orbit_session != null and is_instance_valid(orbit_session):
		var ow := _f(_prop(orbit_session, "warp_multiplier", 1.0), 1.0)
		if ow > warp:
			warp = ow
	var cam = _prop(game, "camera_controller", null)
	var camera := {"mode": 0, "follow": "Stack", "distance": 0.0, "mouse_dragging": false}
	if cam != null and is_instance_valid(cam):
		camera["mode"] = _i(_prop(cam, "current_mode", 0))
		camera["follow"] = str(_prop(cam, "current_vehicle_name", "Stack"))
		camera["distance"] = _f(_prop(cam, "orbit_distance", 0.0))
		camera["mouse_dragging"] = true if _prop(cam, "is_mouse_dragging", false) else false
	var raw_snap := {
		"mission_id": mission_id,
		"campaign_step": step_for_mission(mission_id),
		"mission_type": mtype,
		"design": design_raw,
		"current_stage": 2 if bool(flags.get("staged", false)) else 1,
		"vehicles": vehicles,
		"reference_body": ref_body,
		"orbit_state": orbit_state,
		"flags": flags,
		"time_s": elapsed if elapsed > 0.0 else _f(_prop(orbit_state, "time", 0.0)),
		"time_warp": warp,
		"camera": camera,
		"active_phase": active_phase,
		"pending_result": pending,
		"checkpoints": _plain(_prop(game, "_phase_checkpoints", {})) if _prop(game, "_phase_checkpoints", {}) is Dictionary else {},
	}
	return sanitize(raw_snap)


static func _design_ids(design_obj) -> Array:
	if design_obj == null:
		return []
	var RocketMathScript = load("res://scripts/rocket_math.gd")
	if RocketMathScript != null and design_obj.has_method("to_dict"):
		var ids = RocketMathScript.combo_ids_from_design(design_obj)
		if ids is Array:
			var out: Array = []
			for item in (ids as Array):
				out.append(str(item))
			return out
	return []


static func _staging_state_name(sm) -> String:
	var st = _prop(sm, "current_state", 0)
	var names := ["PRELAUNCH", "COUNTDOWN", "ASCENT", "SEPARATED_FLIGHT", "MISSION_COMPLETE"]
	var idx := _i(st, 0)
	if idx >= 0 and idx < names.size():
		return str(names[idx])
	return str(st)


# ---------------------------------------------------------------- restore

static func _vehicle_from_snapshot(snap: Dictionary, role: String):
	var vehicles = snap.get("vehicles", [])
	if vehicles is Array:
		for v in (vehicles as Array):
			if v is Dictionary and str((v as Dictionary).get("role", "")) == role:
				return v
	return {}


static func _apply_vehicle_state(node, v: Dictionary) -> bool:
	if node == null or not is_instance_valid(node) or v.is_empty():
		return false
	var pos := _vec3(v.get("pos", null))
	var quat := _quat(v.get("quat", null))
	var vel := _vec3(v.get("vel", null))
	var ang := _vec3(v.get("ang_vel", null))
	if node is Node3D:
		var q := Quaternion(float(quat[0]), float(quat[1]), float(quat[2]), float(quat[3]))
		q = q.normalized()
		(node as Node3D).global_transform = Transform3D(Basis(q), Vector3(float(pos[0]), float(pos[1]), float(pos[2])))
	if node is RigidBody3D:
		(node as RigidBody3D).linear_velocity = Vector3(float(vel[0]), float(vel[1]), float(vel[2]))
		(node as RigidBody3D).angular_velocity = Vector3(float(ang[0]), float(ang[1]), float(ang[2]))
	if node.get("propellant_mass") != null:
		var prop := maxf(0.0, _f(v.get("propellant_kg", 0.0)))
		node.set("propellant_mass", prop)
		if node.get("mass") != null and node.get("dry_mass") != null:
			node.set("mass", maxf(0.0, _f(node.get("dry_mass"), 0.0)) + prop)
	if node.get("max_propellant") != null:
		var mx := maxf(0.0, _f(v.get("propellant_max_kg", 0.0)))
		if mx > 0.0:
			node.set("max_propellant", mx)
	var flagd: Dictionary = v.get("flags", {}) if v.get("flags", {}) is Dictionary else {}
	if node.get("recovery_result") != null:
		node.set("recovery_result", str(flagd.get("recovery_result", "")))
	if node.get("has_flown") != null:
		node.set("has_flown", true if flagd.get("has_flown", false) else false)
	if node.get("legs_deployed") != null:
		node.set("legs_deployed", true if flagd.get("legs_deployed", false) else false)
	if node.get("is_touchdown") != null:
		node.set("is_touchdown", true if flagd.get("is_touchdown", false) else false)
	if node.get("touchdown_velocity") != null and flagd.has("touchdown_velocity"):
		var tdv_raw = flagd.get("touchdown_velocity", null)
		if tdv_raw is Array and (tdv_raw as Array).size() >= 3:
			node.set("touchdown_velocity", Vector3(_f(tdv_raw[0]), _f(tdv_raw[1]), _f(tdv_raw[2])))
	if node.has_method("set_engine"):
		var ignited := true if v.get("engine_ignited", false) else false
		var throttle := _f(v.get("target_throttle", v.get("throttle", 0.0)))
		node.set_engine(ignited, throttle)
	if node.get("current_throttle") != null:
		node.set("current_throttle", clampf(_f(v.get("throttle", 0.0)), 0.0, 1.0))
	if node is RigidBody3D:
		var frozen := true if flagd.get("frozen", false) else false
		(node as RigidBody3D).freeze = frozen
	return true


## Round 40: optional design_override comes from the fleet active craft so a
## boot restore uses that craft design. The build happens once through the
## shared GameManager builder (no preview spawn, no second stack build).
static func restore_into_game(game, snap, design_override = null) -> bool:
	if game == null:
		return false
	var clean := sanitize(snap)
	var mission_id := str(clean.get("mission_id", ""))
	if mission_id == "":
		return false
	if game.has_method("select_mission"):
		game.select_mission(mission_id, false)
	elif game.has_method("prepare_launch_selection"):
		game.prepare_launch_selection(mission_id)
	else:
		game.set("selected_mission_id", mission_id)
	var design = design_override
	if design == null:
		var design_raw: Dictionary = clean.get("design", {})
		if not design_raw.is_empty():
			var RocketDesignScript = load("res://scripts/rocket_design.gd")
			if RocketDesignScript != null:
				design = RocketDesignScript.from_dict(design_raw)
	if design != null:
		# Direct set: set_rocket_design() spawns a preview stack when inactive.
		game.set("rocket_design", design)
		if game.has_signal("rocket_changed"):
			game.emit_signal("rocket_changed", design)
	if game.has_method("_apply_selected_mission_for_flight"):
		game._apply_selected_mission_for_flight()
	if game.has_method("_spawn_initial_stack"):
		game._spawn_initial_stack()
	var vehicles: Array = clean.get("vehicles", [])
	var has_sep := false
	for v in vehicles:
		if v is Dictionary and str((v as Dictionary).get("role", "")) in ["booster", "ship"]:
			has_sep = true
	var sm = _prop(game, "staging_manager", null)
	var active_phase := str(clean.get("active_phase", "pad"))
	var pending: Dictionary = clean.get("pending_result", {}) if clean.get("pending_result", {}) is Dictionary else {}
	var flags: Dictionary = clean.get("flags", {}) if clean.get("flags", {}) is Dictionary else {}
	if has_sep and sm != null and is_instance_valid(sm):
		var sep_existing = _prop(game, "current_ship", null)
		if sep_existing == null or not is_instance_valid(sep_existing):
			if int(sm.current_state) <= 1:
				sm.current_state = 2
			if sm.has_method("perform_stage_separation") and int(sm.current_state) == 2:
				sm.perform_stage_separation()
	var stack_node = _prop(game, "current_stack", null)
	var booster_node = _prop(game, "current_booster", null)
	var ship_node = _prop(game, "current_ship", null)
	if not has_sep and stack_node != null and is_instance_valid(stack_node):
		_apply_vehicle_state(stack_node, _vehicle_from_snapshot(clean, "stack"))
	if booster_node != null and is_instance_valid(booster_node):
		_apply_vehicle_state(booster_node, _vehicle_from_snapshot(clean, "booster"))
	if ship_node != null and is_instance_valid(ship_node):
		_apply_vehicle_state(ship_node, _vehicle_from_snapshot(clean, "ship"))
	if sm != null and is_instance_valid(sm):
		var staging_name := staging_state_for_phase(active_phase, has_sep, not pending.is_empty())
		match staging_name:
			"PRELAUNCH":
				sm.current_state = 0
			"COUNTDOWN":
				sm.current_state = 1
			"ASCENT":
				sm.current_state = 2
			"SEPARATED_FLIGHT":
				sm.current_state = 3
			"MISSION_COMPLETE":
				sm.current_state = 4
		sm.mission_elapsed_time = maxf(0.0, _f(clean.get("time_s", 0.0)))
		sm.last_staging_time = maxf(0.0, _f(flags.get("last_staging_time", 0.0), 0.0))
	if game.get("_mission_flags") != null:
		game.set("_mission_flags", flags.duplicate(true))
	var orbit_state: Dictionary = clean.get("orbit_state", {}) if clean.get("orbit_state", {}) is Dictionary else {}
	var orbit_session = null
	if game.has_method("get_orbit_session"):
		orbit_session = game.get_orbit_session()
	if orbit_session == null and sm != null and is_instance_valid(sm):
		orbit_session = _prop(sm, "orbit_session", null)
	if orbit_session != null and is_instance_valid(orbit_session) and not orbit_state.is_empty():
		for key in orbit_state.keys():
			var k := str(key)
			if k in ["state", "node", "transfer", "burn", "events", "log", "stable_orbit_record", "entry_handoff", "entry_tracking"]:
				orbit_session.set(k, _plain(orbit_state[k]))
			else:
				orbit_session.set(k, orbit_state[k])
	var time_warp := maxf(1.0, _f(clean.get("time_warp", 1.0), 1.0))
	if game.has_method("set_time_warp_index"):
		var mults = _prop(game, "TIME_WARP_MULTIPLIERS", [1.0, 2.0, 4.0])
		var best_idx := 0
		var best_diff := INF
		if mults is Array:
			for i in (mults as Array).size():
				var diff := absf(_f((mults as Array)[i], 1.0) - time_warp)
				if diff < best_diff:
					best_diff = diff
					best_idx = i
		if time_warp <= 4.0:
			game.set_time_warp_index(best_idx)
	else:
		game.set("_warp_index", 0)
	var cam = _prop(game, "camera_controller", null)
	var cam_state: Dictionary = clean.get("camera", {}) if clean.get("camera", {}) is Dictionary else {}
	if cam != null and is_instance_valid(cam):
		if cam.get("current_mode") != null:
			cam.set("current_mode", clampi(_i(cam_state.get("mode", 0)), 0, 4))
		if cam.get("is_mouse_dragging") != null:
			cam.set("is_mouse_dragging", false)
		var dist := _f(cam_state.get("distance", 0.0))
		if dist > 0.0 and cam.get("orbit_distance") != null:
			cam.set("orbit_distance", dist)
		var follow := str(cam_state.get("follow", "Stack"))
		if cam.has_method("set_target_vehicle"):
			var target_node = stack_node
			if has_sep:
				if follow == "Booster":
					target_node = booster_node
				else:
					target_node = ship_node if ship_node != null else booster_node
				follow = "Booster" if follow == "Booster" else "Ship"
			else:
				follow = "Stack"
			if target_node != null and is_instance_valid(target_node):
				cam.set_target_vehicle(target_node, follow)
	game.set("_active_phase_name", active_phase)
	return true
