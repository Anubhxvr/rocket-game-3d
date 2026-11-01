extends RefCounted
## Campaign schema is validated before replacing any live nodes or coordinate frame.
static func state_data(state: OrbitalState) -> Array:
	return Array(state.packed()) if state else []

static func state_from(data: Array) -> OrbitalState:
	if data.is_empty(): return null
	var state := preload("res://scripts/orbital_state.gd").new(data.slice(0,3),data.slice(3,6))
	state.epoch = data[6]
	return state

static func quaternion_data(q: Quaternion) -> Array: return [q.x,q.y,q.z,q.w]
static func quaternion_from(a: Array) -> Quaternion: return Quaternion(a[0],a[1],a[2],a[3]).normalized()
static func vector_data(v: Vector3) -> Array: return [v.x,v.y,v.z]
static func vector_from(a: Array) -> Vector3: return Vector3(a[0],a[1],a[2])

static func number(value: Variant, low: float = -1e13, high: float = 1e13) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= low and value <= high

static func array_numbers(data: Variant, count: int) -> bool:
	if not data is Array or data.size() != count: return false
	for value in data:
		if not number(value): return false
	return true

static func valid_state(data: Variant, optional: bool = false) -> bool:
	if optional and data is Array and data.is_empty(): return true
	if not array_numbers(data,7): return false
	if data[0]*data[0]+data[1]*data[1]+data[2]*data[2] < 1e12 or data[6] < 0: return false
	for i in [3,4,5]:
		if absf(data[i]) > 1e7: return false
	return true

static func valid_quaternion(data: Variant) -> bool:
	if not array_numbers(data,4): return false
	var norm := 0.0
	for value in data: norm += value*value
	return norm > 0.9 and norm < 1.1

static func valid_navigation(data: Variant, center: String) -> bool:
	if not data is Dictionary: return false
	if data.is_empty(): return true
	var phase = data.get("phase")
	if phase not in ["DEPARTURE_COAST","DEPARTURE_BURN","ESCAPE_COAST","SOLAR_COAST","CORRECTION_BURN","APPROACH_BURN","CAPTURE_COAST","CAPTURE_BURN","MARS_ORBIT","DEORBIT_WAIT_COAST","DEORBIT_BURN","ENTRY_COAST","ATMOSPHERIC_ENTRY","LANDING_APPROACH","SURFACE_HANDOFF","SURFACE_ACTIVE","DESCENT_ABORTED","SURFACE_ASCENT","EARTH_ORBIT"]: return false
	if phase in ["DEPARTURE_COAST","DEPARTURE_BURN","ESCAPE_COAST"] and center != data.get("source","Earth"): return false
	if phase in ["SOLAR_COAST","CORRECTION_BURN"] and center != "Sun": return false
	if phase in ["APPROACH_BURN","CAPTURE_COAST","CAPTURE_BURN"] and center != data.get("destination"): return false
	if phase in ["MARS_ORBIT","SURFACE_ASCENT"] and center != "Mars": return false
	if phase == "EARTH_ORBIT" and center != "Earth": return false
	if phase in ["DEORBIT_WAIT_COAST","DEORBIT_BURN","ENTRY_COAST","ATMOSPHERIC_ENTRY","LANDING_APPROACH","SURFACE_HANDOFF","SURFACE_ACTIVE","DESCENT_ABORTED"] and center not in ["Earth","Mars"]: return false
	if data.has("held_on_ground") and (not data.held_on_ground is bool or not number(data.get("pad_latitude"),-PI/2,PI/2) or not number(data.get("pad_longitude"))): return false
	if phase == "SURFACE_ASCENT" and (not number(data.get("launch_radius"),1000000) or not number(data.get("target_altitude"),100000,500000)): return false
	for key in ["deadline","arrival","phase_start","reserve","corrections"]:
		if not number(data.get(key),0): return false
	if data.get("destination") not in ["Earth","Mars"] or data.reserve != (50000 if data.destination == "Earth" else 100000) or not array_numbers(data.get("excess"),3): return false
	if data.has("velocity") and not array_numbers(data.velocity,3): return false
	if phase == "CORRECTION_BURN" and (not data.has("velocity") or not number(data.get("last_solution"),0)): return false
	return true

static func valid_plant(data: Variant) -> bool:
	if not data is Dictionary: return false
	if data.is_empty(): return true
	if not data.get("deployed") is bool: return false
	for key in ["water_remaining","propellant","battery","produced","transferred","water_used","co2_used","oxygen_vented","energy_generated","energy_spent"]:
		if not number(data.get(key),0,1e18): return false
	if data.water_remaining > 3000000 or data.propellant > 1200000 or data.battery > 3600000000: return false
	if not data.deployed and data.produced > 0: return false
	if absf(data.water_used+data.water_remaining-3000000) > 0.01 or absf(data.transferred+data.propellant-data.produced) > 0.01: return false
	if absf(data.water_used-data.produced*SurfacePropellantPlant.WATER_PER_KG) > 0.01 or absf(data.co2_used-data.produced*SurfacePropellantPlant.CO2_PER_KG) > 0.01 or absf(data.oxygen_vented-data.produced*SurfacePropellantPlant.OXYGEN_SURPLUS_PER_KG) > 0.01: return false
	if absf(data.energy_spent-data.produced*SurfacePropellantPlant.JOULES_PER_KG) > 100 or data.energy_spent+data.battery > data.energy_generated+100: return false
	return true

static func valid_cargo(data: Variant) -> bool:
	if not data is Dictionary: return false
	if data.is_empty(): return true
	if not number(data.get("stage"),0,6) or data.stage != int(data.stage) or not number(data.get("elapsed"),0,30): return false
	if not data.get("payload_released") is bool or not data.get("panels") is bool or not number(data.get("battery"),0,80000000): return false
	if data.has("parked") and not data.parked is bool: return false
	if data.payload_released != (data.stage >= 3): return false
	for key in ["position","velocity","angular_velocity"]:
		if not array_numbers(data.get(key),3): return false
	if not valid_quaternion(data.get("orientation")): return false
	return true

static func validate(data: Variant, vehicles: Dictionary) -> bool:
	if not data is Dictionary or data.get("schema") != 1: return false
	if data.has("start_jd") and not number(data.start_jd,2378497.5,2469807.5): return false
	for key in ["epoch","frame_longitude","site_longitude"]:
		if not number(data.get(key)): return false
	for key in ["ascent_started","orbital_ready","has_site","local_sector"]:
		if not data.get(key) is bool: return false
	if not data.get("ascent") is Dictionary or not data.get("session") is Dictionary: return false
	var a: Dictionary = data.ascent
	if a.get("phase") not in ["ASCENT","SHIP ASCENT","ORBIT","FUEL EXHAUSTED","IMPACT"]: return false
	if not valid_state(a.get("state")) or not valid_state(a.get("booster_state"),true): return false
	for key in ["elapsed","booster_fuel","ship_fuel","throttle","epoch_origin","launch_radius"]:
		if not number(a.get(key),0): return false
	if a.booster_fuel > 3400000 or a.ship_fuel > 1200000 or a.throttle > 1: return false
	if not valid_quaternion(a.get("orientation")) or not array_numbers(a.get("heading"),3): return false
	if not a.get("autopilot") is bool or not a.get("held_on_pad") is bool: return false
	var s: Dictionary = data.session
	if not number(s.get("epoch"),0) or not s.get("craft") is Array or s.craft.size() > 100: return false
	var ids := {}
	for ship in s.craft:
		if not ship is Dictionary or not number(ship.get("id"),1) or not vehicles.has(ship.id) or vehicles[ship.id].type != "Ship" or ids.has(ship.id): return false
		if ship.get("center","Earth") not in ["Earth","Sun","Mars"]: return false
		if not valid_navigation(ship.get("navigation",{}),ship.get("center","Earth")): return false
		ids[ship.id] = true
		if not valid_state(ship.get("state")) or not valid_quaternion(ship.get("orientation")) or not array_numbers(ship.get("angular_velocity"),3): return false
		for key in ["fuel","capacity","thrust","dry_mass","throttle","target_throttle","hatch"]:
			if not number(ship.get(key),0): return false
		if ship.fuel > ship.capacity or ship.capacity > 1e7 or ship.thrust > 1e9 or ship.dry_mass < 1 or ship.throttle > 1 or ship.target_throttle > 1 or ship.hatch > 1: return false
		for key in ["autopilot","hatch_target"]:
			if not ship.get(key) is bool: return false
		if not ship.get("engines") is Array or ship.engines.size() != 6: return false
		for value in ship.engines:
			if not value is bool: return false
		if ship.has("docking_approach") and not ship.docking_approach is bool: return false
		var maneuver = ship.get("maneuver",{})
		if not maneuver is Dictionary: return false
		if not maneuver.is_empty():
			if maneuver.get("phase") not in ["PLANE_COAST","PLANE_BURN","TRANSFER_FIRST_BURN","FIRST_TRANSFER_COAST","CIRCULARIZE_PHASE_BURN","PHASING_COAST","TRANSFER_TARGET_BURN","TARGET_TRANSFER_COAST","CIRCULARIZE_TARGET_BURN"]: return false
			if maneuver.phase in ["PLANE_COAST","PLANE_BURN"] and not number(maneuver.get("plane_energy")): return false
			for key in ["phase_start","deadline","r_start","r_phase","r_target","reserve"]:
				if not number(maneuver.get(key),0): return false
		if not ship.get("name") is String or ship.get("status") not in ["FLYING","COLLISION","OUTSIDE ENVELOPE","LANDED"]: return false
	for ship in s.craft:
		for key in ["target_id","docked_to"]:
			var id = ship.get(key,0)
			if not number(id,0) or (id != 0 and not ids.has(id)): return false
	if not number(s.get("transfer_rate",0),-1000,1000) or not number(s.get("capture_cooldown",0),0,60): return false
	for key in ["selected_id","target_id"]:
		if not number(s.get(key),0) or (s[key] != 0 and not ids.has(s[key])): return false
	if not s.get("external_ids") is Array: return false
	for id in s.external_ids:
		if not ids.has(id): return false
	var surfaces = data.get("surfaces",[])
	if not surfaces is Array: return false
	var surface_ids := {}
	var surface_owners := {}
	var ground_owners := {}
	for surface in surfaces:
		if not surface is Dictionary or not ids.has(surface.get("id")) or surface_ids.has(surface.get("site_id",surface.id)): return false
		if surface.get("ground_ship",true) and surface.id not in s.external_ids: return false
		for flag in ["ground_ship","departing_render","launch_pending"]:
			if surface.has(flag) and not surface[flag] is bool: return false
		if surface.has("anchor_position") and (not array_numbers(surface.anchor_position,3) or not valid_quaternion(surface.get("anchor_orientation"))): return false
		if surface.get("body_name","Mars") not in ["Earth","Mars"]: return false
		if not valid_cargo(surface.get("cargo",{})) or not valid_plant(surface.get("plant",{})): return false
		if not number(surface.get("site_id",surface.id),1): return false
		if surface.get("ground_ship",true):
			if ground_owners.has(surface.id): return false
			ground_owners[surface.id] = true
		surface_ids[surface.get("site_id",surface.id)] = true
		surface_owners[surface.id] = true
		if not number(surface.get("latitude"),-PI/2,PI/2) or not number(surface.get("longitude")): return false
		if not array_numbers(surface.get("site"),3) or absf(surface.site[0]) > 7500 or absf(surface.site[2]) > 7500: return false
		if not number(surface.get("variation"),0,0.55) or not number(surface.get("guide_elapsed"),0) or not number(surface.get("guide_timer"),0) or not number(surface.get("guide_phase"),0,14): return false
	for ship in s.craft:
		if ship.get("navigation",{}).get("phase") == "SURFACE_ACTIVE" and (not ground_owners.has(ship.id) or ship.get("center") not in ["Earth","Mars"]): return false
	if not number(data.get("ascent_ship_id"),0) or (data.ascent_ship_id != 0 and not ids.has(data.ascent_ship_id)): return false
	var b = data.get("booster")
	if b != null:
		if not b is Dictionary or not valid_state(b.get("state")) or not valid_quaternion(b.get("orientation")) or not array_numbers(b.get("heading"),3): return false
		if not number(b.get("fuel"),0,3400000) or not b.get("local") is bool or not number(b.get("target")) or not b.get("result") is String: return false
	var link = s.get("link")
	if not link is Dictionary: return false
	if not link.is_empty():
		if not ids.has(link.get("a")) or not ids.has(link.get("b")) or link.a == link.b or not valid_state(link.get("center")) or not array_numbers(link.get("offset"),3): return false
	for ship in s.craft:
		var expected := 0
		if not link.is_empty():
			if ship.id == link.a: expected = int(link.b)
			elif ship.id == link.b: expected = int(link.a)
		if ship.get("docked_to",0) != expected: return false
	return true
