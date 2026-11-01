class_name FleetStore
extends RefCounted
## Identity and world serialization are independent of camera and active launch.
const SCHEMA := 1
const DIRECTORY := "user://worlds"
var vehicles: Dictionary = {}
var next_id := 1
var active_ids: Dictionary = {}

func register(body: Node3D) -> int:
	var id := next_id
	next_id += 1
	body.set_meta("fleet_id", id)
	vehicles[id] = body
	return id

func id_of(body: Node) -> int:
	return int(body.get_meta("fleet_id", 0)) if is_instance_valid(body) else 0

func clear() -> void:
	for body in vehicles.values():
		if is_instance_valid(body):
			body.collision_layer = 0
			body.collision_mask = 0
			body.freeze = true
			body.set_physics_process(false)
			body.queue_free()
	vehicles.clear()
	active_ids.clear()
	next_id = 1

func remove(id: int) -> bool:
	if not vehicles.has(id): return false
	var body: Node = vehicles[id]
	if is_instance_valid(body): body.queue_free()
	vehicles.erase(id)
	return true

static func world_path(world_name: String) -> String:
	return DIRECTORY.path_join(world_name.strip_edges().sha256_text() + ".json")

static func vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

static func snapshot(body: FlightController) -> Dictionary:
	var record := {"id": int(body.get_meta("fleet_id", 0)), "type": body.vehicle_name, "central_body":body.central_body,
		"position": vector(body.global_position), "velocity": vector(body.linear_velocity),
		"angular_velocity": vector(body.angular_velocity), "rotation": [body.quaternion.x,body.quaternion.y,body.quaternion.z,body.quaternion.w],
		"rover_payload":body.rover_payload_available,"plant_payload":body.plant_payload_available,
		"fuel": body.propellant_mass, "max_fuel": body.max_propellant, "dry_mass": body.dry_mass,
		"upper_capacity": body.isolated_upper_propellant, "recovery_thrust": body.booster_recovery_thrust, "ship_thrust": body.upper_stage_thrust,
		"thrust": body.max_thrust, "isp": body.specific_impulse, "target_throttle": body.target_throttle,
		"throttle": body.current_throttle, "ignited": body.engine_ignited, "autopilot": body.is_autopilot,
		"sas": body.is_manual_attitude_assist, "frozen": body.freeze, "flown": body.has_flown,
		"result": body.recovery_result, "touchdown": body.is_touchdown, "recovery_details": body.recovery_details.duplicate(),
		"target": vector(body.recovery_target), "gear": body.legs_deployed, "gear_extension": body.leg_extension,
		"temperature": body.surface_temperature, "char": body.char_fraction,
		"peak_altitude": body.peak_altitude, "peak_temperature": body.peak_skin_temperature,
		"peak_q": body.peak_dynamic_pressure, "engines": body.engine_cluster.enabled.duplicate()}
	var guidance := body.get_node_or_null("GuidanceBooster" if body.vehicle_name == "Booster" else "GuidanceShip")
	if guidance:
		record.guidance = {"phase": int(guidance.current_phase), "timer": guidance.phase_timer, "elapsed": guidance.elapsed, "peak": guidance.peak_altitude}
	return record

func save_world(manager: Node) -> Error:
	if not manager.is_game_active: return ERR_UNAVAILABLE
	var records: Array = []
	for body in vehicles.values():
		if is_instance_valid(body) and not body.is_queued_for_deletion(): records.append(snapshot(body))
	var sm = manager.staging_manager
	var data := {"schema": SCHEMA, "name": manager.world_name, "next_id": next_id, "vehicles": records,
		"active": {"stack": id_of(manager.current_stack), "booster": id_of(manager.current_booster), "ship": id_of(manager.current_ship), "view": id_of(manager.selected_vehicle)},
		"state": int(sm.current_state), "elapsed": sm.mission_elapsed_time, "countdown": sm.countdown_timer,
		"manual_launch": manager.manual_launch, "view_only": manager.view_only, "booster_removed": sm.booster_removed, "ship_removed": sm.ship_removed,
		"booster_removed_success": sm.booster_removed_success, "ship_removed_success": sm.ship_removed_success}
	if manager.campaign: data.campaign = manager.campaign.serialize()
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var path := world_path(manager.world_name)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data,"",true,true))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK: return error
	return DirAccess.rename_absolute(path + ".tmp", path)

static func read_world(world_name: String) -> Dictionary:
	var path := world_path(world_name)
	if not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4000000: return {}
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or data.get("schema") != SCHEMA or data.get("name") != world_name: return {}
	if not data.get("vehicles") is Array or data.vehicles.size() > 100: return {}
	if not data.get("active") is Dictionary: return {}
	if not data.get("state") is float or data.state < 0 or data.state > 4: return {}
	for key in ["elapsed", "countdown", "next_id"]:
		if not data.get(key) is float or not is_finite(data[key]): return {}
	var ids := {}
	for record in data.vehicles:
		if not record is Dictionary or not valid_record(record): return {}
		if ids.has(record.id): return {}
		ids[record.id] = record
	for key in ["stack","booster","ship","view"]:
		if not data.active.has(key): return {}
		var id = data.active[key]
		if not id is float or (id != 0 and not ids.has(id)): return {}
		if id != 0 and key != "view":
			var expected := {"stack":"Stack","booster":"Booster","ship":"Ship"}
			if ids[id].type != expected[key]: return {}
	if data.state <= 2 and data.active.stack == 0: return {}
	if data.state >= 3 and data.active.stack != 0: return {}
	for key in ["manual_launch","view_only","booster_removed","ship_removed","booster_removed_success","ship_removed_success"]:
		if data.has(key) and not data[key] is bool: return {}
	if data.elapsed < 0: return {}
	for id in data.active.values():
		if not id is float or (id != 0 and not ids.has(id)): return {}
	if data.has("campaign") and not preload("res://scripts/campaign_save.gd").validate(data.campaign,ids): return {}
	return data

static func valid_record(record: Dictionary) -> bool:
	if record.get("central_body","Earth") not in ["Earth","Mars","Sun"]: return false
	if record.get("type") not in ["Stack", "Booster", "Ship"]: return false
	for key in ["position", "velocity", "angular_velocity", "rotation", "target"]:
		var array = record.get(key)
		if not array is Array or array.size() != (4 if key == "rotation" else 3): return false
		for item in array:
			if not (item is float or item is int) or not is_finite(item): return false
	for key in ["position", "target"]:
		for value in record[key]:
			if absf(value) > 2e7: return false
	for key in ["velocity","angular_velocity"]:
		for value in record[key]:
			if absf(value) > (100000 if key == "velocity" else 100): return false
	var norm := 0.0
	for value in record.rotation: norm += value*value
	if norm < 0.5 or norm > 1.5: return false
	for key in ["id", "fuel", "max_fuel", "dry_mass", "thrust", "isp", "target_throttle", "throttle", "gear_extension", "temperature", "char", "peak_altitude", "peak_temperature", "peak_q"]:
		if not (record.get(key) is float or record.get(key) is int) or not is_finite(record[key]): return false
	if record.id < 1 or record.id != floor(record.id): return false
	for key in ["upper_capacity","recovery_thrust","ship_thrust"]:
		if record.has(key) and (not (record[key] is float or record[key] is int) or not is_finite(record[key]) or record[key] < 0 or record[key] > 1e9): return false
	if record.fuel < 0 or record.fuel > record.max_fuel or record.max_fuel > 10000000 or record.dry_mass <= 0 or record.dry_mass > 1e8 or record.thrust <= 0 or record.thrust > 1e9 or record.isp <= 0 or record.isp > 10000: return false
	if record.throttle < 0 or record.throttle > 1 or record.target_throttle < 0 or record.target_throttle > 1: return false
	for key in ["rover_payload","plant_payload"]:
		if record.has(key) and not record[key] is bool: return false
	for key in ["ignited", "autopilot", "sas", "frozen", "flown", "touchdown", "gear"]:
		if not record.get(key) is bool: return false
	if not record.get("result") is String: return false
	if record.has("recovery_details"):
		if not record.recovery_details is Dictionary: return false
		for key in record.recovery_details:
			var value = record.recovery_details[key]
			if key == "result":
				if not value is String: return false
			elif not (value is int or value is float) or not is_finite(value): return false
	if not record.get("engines") is Array or record.engines.size() != (6 if record.type == "Ship" else 33): return false
	for active in record.engines:
		if not active is bool: return false
	if record.has("guidance"):
		if not record.guidance is Dictionary: return false
		for key in ["phase", "timer", "elapsed", "peak"]:
			if not (record.guidance.get(key) is float or record.guidance.get(key) is int) or not is_finite(record.guidance[key]): return false
		if record.guidance.phase < 0 or record.guidance.phase > 14 or record.guidance.phase != floor(record.guidance.phase): return false
	return true

static func to_vector(array: Array) -> Vector3:
	return Vector3(array[0],array[1],array[2])

static func restore_body(body: FlightController, record: Dictionary) -> void:
	body.central_body = record.get("central_body","Earth")
	body.global_position = to_vector(record.position)
	body.quaternion = Quaternion(record.rotation[0],record.rotation[1],record.rotation[2],record.rotation[3]).normalized()
	body.linear_velocity = to_vector(record.velocity)
	body.angular_velocity = to_vector(record.angular_velocity)
	body.propellant_mass = record.fuel
	body.max_propellant = record.max_fuel
	body.dry_mass = record.dry_mass
	body.rover_payload_available = record.get("rover_payload",record.dry_mass >= 100000)
	body.plant_payload_available = record.get("plant_payload",record.dry_mass >= 99000)
	body.mass = body.dry_mass + body.propellant_mass
	body.isolated_upper_propellant = record.get("upper_capacity",500000.0)
	body.booster_recovery_thrust = record.get("recovery_thrust",18000000.0)
	body.upper_stage_thrust = record.get("ship_thrust",13000000.0)
	body.max_thrust = record.thrust
	body.specific_impulse = record.isp
	body.target_throttle = record.target_throttle
	body.current_throttle = record.throttle
	body.engine_ignited = record.ignited
	body.is_autopilot = record.autopilot
	body.is_manual_attitude_assist = record.sas
	body.freeze = record.frozen
	body.has_flown = record.flown
	body.recovery_result = record.result
	body.is_touchdown = record.touchdown
	body.recovery_details = record.get("recovery_details",{}).duplicate()
	body.recovery_target = to_vector(record.target)
	body.legs_deployed = record.gear
	body.leg_extension = record.gear_extension
	body.surface_temperature = record.temperature
	body.char_fraction = record.char
	body.peak_altitude = record.peak_altitude
	body.peak_skin_temperature = record.peak_temperature
	body.peak_dynamic_pressure = record.peak_q
	for i in record.engines.size(): body.engine_cluster.set_enabled(i, record.engines[i])
	body.previous_velocity = body.linear_velocity
