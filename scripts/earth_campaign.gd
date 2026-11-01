class_name EarthCampaign
extends Node
## One global double-precision epoch/datum; local bodies are render proxies until landing handoff.
const Mechanics = preload("res://scripts/orbital_mechanics.gd")
var manager: Node
var frame: SurfaceFrame = preload("res://scripts/surface_frame.gd").new()
var launch_frame: SurfaceFrame = preload("res://scripts/surface_frame.gd").new()
var ascent: OrbitalAscent
var booster: CampaignBooster
var session: OrbitalSession = preload("res://scripts/orbital_session.gd").new()
var epoch := 0.0
var start_jd := Time.get_unix_time_from_system()/86400.0+2440587.5
var ascent_started := false
var ascent_ship_id := 0
var orbital_ready := false
var booster_site_longitude := 0.0
var has_booster_site := false
var recovery_sector: Node3D
var previous_stack_orientation := Quaternion.IDENTITY
var surface_regions: Dictionary = {}

func configure_launch() -> void:
	session.message = "EXPEDITION / Fly from the coastal launch pad to a 200 km Earth orbit."
	ascent = preload("res://scripts/orbital_ascent.gd").new()
	ascent.booster_com = 30
	ascent.ship_com = 90
	ascent.track_angular_velocity = true
	ascent_started = false
	session.external_ids.clear()
	for surface in surface_regions.values():
		if surface.ground_ship_present: session.external_ids.append(surface.ship_id)
	ascent_ship_id = 0
	if session.craft.is_empty():
		session.selected_id = 0
		session.target_id = 0
	orbital_ready = false
	booster = null
	var body: FlightController = manager.current_stack
	body.isolated_upper_propellant = 1200000
	body.propellant_mass = 4600000
	body.max_propellant = 4600000
	body.max_thrust = 74250000
	body.upper_stage_thrust = 15000000
	body.booster_recovery_thrust = 18000000
	body._update_fuel_and_mass(0)
	ascent.launch_radius = Mechanics.EARTH_RADIUS+body.center_of_mass.y+5
	ascent.state = launch_frame.to_inertial(Vector3(0,body.center_of_mass.y+5,0),Vector3.ZERO,epoch)
	ascent.orientation = launch_frame.basis_at(epoch).get_rotation_quaternion()
	ascent.heading = Basis(ascent.orientation).y
	ascent.epoch_origin = epoch
	_proxy(body)
	manager.staging_manager.external_ascent = true
	manager.hud_controller.get_node("Objectives").text = "EXPEDITION / Launch to a real 200 km Earth orbit\nBooster: automatic downrange recovery · V: switch view"

func _proxy(body: FlightController) -> void:
	body.set_physics_process(false)
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0

func _physics_process(dt: float) -> void:
	if not manager.is_game_active or manager.is_paused: return
	# Local landing dynamics and global coasts must advance on the same epoch.
	session.external_time_lock = ascent != null and ascent.phase in ["ASCENT","SHIP ASCENT"]
	for body in manager.fleet.vehicles.values():
		if is_instance_valid(body) and body.vehicle_name == "Booster" and body.recovery_result == "": session.external_time_lock = true
	for surface in surface_regions.values():
		if surface.cargo and surface.cargo.transition_active(): session.external_time_lock = true
		if surface.screen.visible and surface.driving_rover or surface.cargo and not surface.cargo.rover.parked and surface.cargo.rover.linear_velocity.length() > 0.1: session.external_time_lock = true
	if session.external_time_lock: session.warp = 1
	var clock_dt := session.next_step_duration(dt)
	epoch += clock_dt
	session.navigator.epoch_jd = start_jd
	for surface in surface_regions.values(): surface.advance_resources(clock_dt,epoch)
	if ascent and ascent.phase == "ASCENT" and is_instance_valid(manager.current_stack):
		_step_stack(dt)
	elif ascent and ascent.phase == "SHIP ASCENT":
		_step_ship_ascent(dt)
	if booster:
		if not booster.handed_to_local:
			booster.step(dt)
			var body: FlightController = manager.current_booster
			if is_instance_valid(body):
				_apply_proxy(body,booster.state,booster.orientation,booster.fuel,0)
				if booster.state.radius()-Mechanics.EARTH_RADIUS < 2500 and booster.state.radial_speed() < 0: _handoff_booster()
		else:
			var body: FlightController = manager.current_booster
			if is_instance_valid(body):
				var center := body.global_position+body.global_basis*body.center_of_mass
				var velocity := Vector3.ZERO if body.freeze and body.is_touchdown else body.linear_velocity
				booster.state = frame.to_inertial(center,velocity,epoch)
				booster.fuel = body.propellant_mass
	if session.craft.is_empty(): session.epoch = epoch
	if not session.craft.is_empty():
		session.navigator.epoch_jd = start_jd
		session.epoch = epoch-clock_dt
		session.tick(dt,clock_dt)
		for id in session.craft:
			if id in session.external_ids: continue
			var body = manager.fleet.vehicles.get(id)
			if is_instance_valid(body):
				var ship: OrbitalCraft = session.craft[id]
				if ship.navigation.get("phase") == "SURFACE_HANDOFF":
					_open_surface(ship,body)
					continue
				body.central_body = ship.center
				_apply_proxy(body,ship.state,ship.orientation,ship.fuel,ship.throttle,clock_dt)
				for surface in surface_regions.values():
					if surface.ship_id == id and surface.departing_render: surface.render_ascent(ship)
				body.is_autopilot = ship.autopilot
				body.engine_cluster.enabled.assign(ship.engines)
	if orbital_ready and manager.current_booster and manager.current_booster.is_touchdown and manager.selected_vehicle == manager.current_ship:
		open_orbit_view(ascent_ship_id,false)

func _step_stack(dt: float) -> void:
	var body: FlightController = manager.current_stack
	if manager.staging_manager.current_state < manager.staging_manager.MissionState.ASCENT:
		body._update_fuel_and_mass(dt)
		ascent.booster_fuel = body.propellant_mass-body.isolated_upper_propellant
		ascent.launch_radius = Mechanics.EARTH_RADIUS+body.center_of_mass.y+5
		ascent.state = launch_frame.to_inertial(Vector3(0,body.center_of_mass.y+5,0),Vector3.ZERO,epoch)
		ascent.epoch_origin = epoch
		ascent.throttle = body.current_throttle
		ascent.orientation = launch_frame.basis_at(epoch).get_rotation_quaternion()
		ascent.heading = Basis(ascent.orientation).y
		_apply_proxy(body,ascent.state,ascent.orientation,body.propellant_mass,body.current_throttle)
		return
	if not ascent_started:
		ascent_started = true
		ascent.epoch_origin = epoch-dt
	ascent.autopilot = body.is_autopilot
	ascent.manual_throttle = body.target_throttle if body.engine_ignited else 0.0
	ascent.rotation_input = Vector3(body.cmd_pitch,body.cmd_roll,body.cmd_yaw)
	ascent.engine_fraction = body.engine_cluster.available_fraction()
	ascent.tick(dt)
	_apply_proxy(body,ascent.state,ascent.orientation,ascent.booster_fuel+ascent.ship_fuel,ascent.throttle)
	if ascent.phase == "SHIP ASCENT": _attach_stages()
	elif ascent.phase == "IMPACT": body.finish_recovery("LAUNCH FAILED")

func _step_ship_ascent(dt: float) -> void:
	var body: FlightController = manager.current_ship
	var ship: OrbitalCraft = session.craft[ascent_ship_id]
	var view = manager.orbital_operations
	if view and view.active and view.campaign_mode and session.selected_id == ship.id:
		ascent.autopilot = ship.autopilot
		ascent.manual_throttle = ship.throttle_target
		ascent.rotation_input = ship.rotation_input
		body.is_autopilot = ship.autopilot
		for i in 6: body.engine_cluster.set_enabled(i,ship.engines[i])
	else:
		ascent.autopilot = body.is_autopilot
		ascent.manual_throttle = body.target_throttle if body.engine_ignited else 0.0
		ascent.rotation_input = Vector3(body.cmd_pitch,body.cmd_roll,body.cmd_yaw)
		ship.engines.assign(body.engine_cluster.enabled)
	ascent.engine_fraction = body.engine_cluster.available_fraction()
	ascent.tick(dt)
	ship.orientation = ascent.orientation
	ship.state = ascent.state
	ship.fuel = ascent.ship_fuel
	ship.throttle = ascent.throttle
	ship.autopilot = ascent.autopilot
	_apply_proxy(body,ship.state,ship.orientation,ship.fuel,ship.throttle,dt)
	if ascent.phase == "ORBIT":
		orbital_ready = true
		session.external_ids.erase(ship.id)
		ship.autopilot = false
		ship.throttle_target = 0
		ship.throttle = 0
		session.message = "ORBIT ACHIEVED / This craft flew from the launch pad. Fuel %.1f t." % (ship.fuel/1000)
		manager.hud_controller.show_notification(session.message,10)
		if manager.selected_vehicle == body: open_orbit_view(ship.id,false)
	elif ascent.phase in ["FUEL EXHAUSTED","IMPACT"]:
		session.external_ids.erase(ship.id)
		ship.autopilot = false
		ship.throttle = 0
		ship.throttle_target = 0
		session.message = "Ascent failed / %s" % ascent.phase

func request_separation() -> bool:
	if not ascent or ascent.phase != "ASCENT" or ascent.throttle > 0.01: return false
	if ascent.state.radius() < Mechanics.EARTH_RADIUS+200: return false
	ascent._separate()
	_attach_stages()
	return true

func _attach_stages() -> void:
	manager.staging_manager.perform_stage_separation()
	var body: FlightController = manager.current_ship
	_proxy(body)
	manager.staging_manager.guidance_ship.set_physics_process(false)
	manager.staging_manager.guidance_booster.set_physics_process(false)
	_proxy(manager.current_booster)
	booster = preload("res://scripts/campaign_booster.gd").new()
	booster.state = ascent.booster_state
	booster.fuel = ascent.booster_fuel
	booster.heading = ascent.heading
	booster.orientation = ascent.orientation
	if not has_booster_site:
		booster_site_longitude = booster.predict_longitude()
		has_booster_site = true
	booster.target_longitude = booster_site_longitude
	var ship := preload("res://scripts/orbital_craft.gd").new()
	ship.id = manager.fleet.id_of(body)
	ship.name = "Starship #%03d" % ship.id
	ship.state = ascent.state
	ship.fuel = ascent.ship_fuel
	ship.max_fuel = 1200000
	ship.max_thrust = 15000000
	ship.autopilot = body.is_autopilot
	ship.orientation = ascent.orientation
	session.craft[ship.id] = ship
	session.external_ids.append(ship.id)
	session.selected_id = ship.id
	session.target_id = 0
	session.epoch = epoch
	ascent_ship_id = ship.id
	session.message = "SHIP ASCENT / Powered flight from the launch pad. Booster recovery continues independently."
	_apply_proxy(body,ship.state,ship.orientation,ship.fuel,ascent.throttle)
	_apply_proxy(manager.current_booster,booster.state,booster.orientation,booster.fuel,0)
	if manager.selected_vehicle == body: open_orbit_view(ship.id,false)

func _apply_proxy(body: FlightController, state: OrbitalState, orientation: Quaternion, fuel: float, throttle: float, thermal_dt: float = 1.0/60) -> void:
	_proxy(body)
	body.propellant_mass = fuel
	body.mass = body.dry_mass+fuel
	if body.vehicle_name == "Stack":
		var upper := 100000+body.isolated_upper_propellant
		body.center_of_mass.y = ((body.mass-upper)*30+upper*90)/body.mass
	body.visible = body.central_body == "Earth"
	if body.central_body == "Earth":
		body.global_basis = frame.basis_at(epoch).transposed()*Basis(orientation)
		body.global_position = frame.position_at(state,epoch)-body.global_basis*body.center_of_mass
		body.linear_velocity = frame.velocity_at(state,epoch)
	else:
		# This hidden local proxy is not an interplanetary datum; authoritative state stays double.
		body.global_basis = Basis(orientation)
		body.global_position = Vector3.ZERO
		body.linear_velocity = Vector3.ZERO
	body.altitude_asl = maxf(0,state.radius()-CelestialBodies.radius(body.central_body)-body.center_of_mass.y)
	body.ground_clearance = body.altitude_asl
	body.vertical_speed = state.radial_speed()
	var spin := CelestialBodies.rotation(body.central_body)
	var relative := Vector3(state.vx+spin*state.y,state.vy-spin*state.x,state.vz)
	body.total_speed = relative.length()
	body.horizontal_speed = sqrt(maxf(0,relative.length_squared()-body.vertical_speed*body.vertical_speed))
	body.dynamic_pressure = 0.5*body.density_at(body.altitude_asl)*body.total_speed*body.total_speed
	body.peak_dynamic_pressure = maxf(body.peak_dynamic_pressure,body.dynamic_pressure)
	body.mach_number = body.total_speed/body.sound_speed_at(body.altitude_asl)
	body.current_throttle = throttle
	body.target_throttle = throttle if body.is_autopilot else body.target_throttle
	body.engine_ignited = throttle > 0.001 or body.engine_ignited and body.target_throttle > 0
	if body.density_at(body.altitude_asl) < 1e-10: body.cool_in_vacuum(thermal_dt)
	else: body._update_thermal(thermal_dt)

func _handoff_booster() -> void:
	var old_frame := frame
	frame = preload("res://scripts/surface_frame.gd").new()
	frame.longitude = booster.target_longitude
	# Rebase the shared world and every retained local vehicle together.
	manager.world_node.global_transform = frame.transform_from(old_frame,epoch)*manager.world_node.global_transform
	manager.platform_a.global_transform = Transform3D.IDENTITY
	manager.platform_a.reset_recovery()
	_add_recovery_sector()
	var body: FlightController = manager.current_booster
	_apply_proxy(body,booster.state,booster.orientation,booster.fuel,0)
	body.collision_layer = 2
	body.collision_mask = 3
	body.freeze = false
	body.set_physics_process(true)
	body.has_flown = true
	body.previous_velocity = body.linear_velocity
	var guide = manager.staging_manager.guidance_booster
	guide.setup(body,manager.platform_a.get_deck_target_position())
	guide.current_phase = guide.Phase.LANDING_BURN
	guide.set_physics_process(true)
	manager.staging_manager.platform_a_pos = manager.platform_a.get_deck_target_position()
	manager.hud_controller.platform_a_pos = manager.platform_a.get_deck_target_position()
	booster.handed_to_local = true
	manager.hud_controller.show_notification("BOOSTER / Local landing frame acquired. Autonomous landing burn.",7)

func _add_recovery_sector() -> void:
	if recovery_sector: recovery_sector.queue_free()
	recovery_sector = Node3D.new()
	recovery_sector.name = "RecoveryOcean"
	manager.world_node.add_child(recovery_sector)
	recovery_sector.global_transform = Transform3D.IDENTITY
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60000,60000)
	sea.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.025,0.14,0.2)
	material.roughness = 0.4
	sea.material_override = material
	recovery_sector.add_child(sea)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60000,1,60000)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	recovery_sector.add_child(ground)

func open_orbit_view(id: int, read_only: bool) -> void:
	if not session.craft.has(id): return
	session.selected_id = id
	if manager.orbital_operations and not manager.orbital_operations.campaign_mode:
		manager.orbital_operations.queue_free()
		manager.orbital_operations = null
	if manager.orbital_operations == null:
		var view = preload("res://scripts/orbital_operations.gd").new()
		view.manager = manager
		view.model = session
		view.external_simulation = true
		view.campaign_mode = true
		manager.orbital_operations = view
		manager.add_child(view)
	manager.orbital_operations.view_only = read_only
	if not manager.orbital_operations.active: manager.orbital_operations.open()

func on_orbit_view_closed() -> void:
	if is_instance_valid(manager.current_booster):
		manager.selected_vehicle = manager.current_booster
		manager.view_only = true
		manager.hud_controller.active_vehicle = manager.current_booster
		manager.camera_controller.set_target_vehicle(manager.current_booster,"Booster")

func serialize() -> Dictionary:
	var save = preload("res://scripts/campaign_save.gd")
	var records: Array = []
	for ship: OrbitalCraft in session.craft.values():
		records.append({"id":ship.id,"name":ship.name,"center":ship.center,"navigation":ship.navigation.duplicate(true),"state":save.state_data(ship.state),"orientation":save.quaternion_data(ship.orientation),"angular_velocity":save.vector_data(ship.angular_velocity),"fuel":ship.fuel,"capacity":ship.max_fuel,"thrust":ship.max_thrust,"dry_mass":ship.dry_mass,"throttle":ship.throttle,"target_throttle":ship.throttle_target,"autopilot":ship.autopilot,"hatch":ship.hatch,"hatch_target":ship.hatch_target,"engines":ship.engines.duplicate(),"status":ship.status,"target_id":ship.target_id,"docked_to":ship.docked_to,"docking_approach":ship.docking_approach,"maneuver":ship.maneuver.duplicate(true)})
	var surfaces: Array = []
	for surface in surface_regions.values(): surfaces.append(surface.serialize())
	var link := {}
	if not session.link.is_empty(): link = {"a":session.link.a,"b":session.link.b,"center":save.state_data(session.link.center),"offset":save.vector_data(session.link.offset)}
	return {"schema":1,"surfaces":surfaces,"start_jd":start_jd,"epoch":epoch,"frame_longitude":frame.longitude,"site_longitude":booster_site_longitude,"ascent_started":ascent_started,"orbital_ready":orbital_ready,"has_site":has_booster_site,"local_sector":is_instance_valid(recovery_sector),"ascent_ship_id":ascent_ship_id,
		"ascent":{"state":save.state_data(ascent.state),"booster_state":save.state_data(ascent.booster_state),"phase":ascent.phase,"elapsed":ascent.elapsed,"booster_fuel":ascent.booster_fuel,"ship_fuel":ascent.ship_fuel,"throttle":ascent.throttle,"orientation":save.quaternion_data(ascent.orientation),"heading":save.vector_data(ascent.heading),"autopilot":ascent.autopilot,"held_on_pad":ascent.held_on_pad,"epoch_origin":ascent.epoch_origin,"launch_radius":ascent.launch_radius},
		"booster":{"state":save.state_data(booster.state),"fuel":booster.fuel,"heading":save.vector_data(booster.heading),"orientation":save.quaternion_data(booster.orientation),"target":booster.target_longitude,"local":booster.handed_to_local,"result":booster.result} if booster else null,
		"session":{"craft":records,"epoch":session.epoch,"selected_id":session.selected_id,"target_id":session.target_id,"external_ids":session.external_ids.duplicate(),"transfer_rate":session.transfer_rate,"capture_cooldown":session.capture_cooldown,"link":link}}

func prepare_saved_frame(data: Dictionary) -> void:
	epoch = data.epoch
	start_jd = data.get("start_jd",2461345.0)
	session.navigator.epoch_jd = start_jd
	frame.longitude = data.frame_longitude
	booster_site_longitude = data.site_longitude
	has_booster_site = data.has_site
	manager.world_node.global_transform = frame.transform_from(launch_frame,epoch)
	if data.local_sector:
		manager.platform_a.global_transform = Transform3D.IDENTITY
		_add_recovery_sector()

func restore(data: Dictionary) -> void:
	var save = preload("res://scripts/campaign_save.gd")
	ascent_started = data.ascent_started
	orbital_ready = data.orbital_ready
	ascent_ship_id = int(data.ascent_ship_id)
	ascent = preload("res://scripts/orbital_ascent.gd").new()
	ascent.booster_com = 30
	ascent.ship_com = 90
	ascent.track_angular_velocity = true
	var a: Dictionary = data.ascent
	ascent.state = save.state_from(a.state)
	ascent.booster_state = save.state_from(a.booster_state)
	ascent.phase = a.phase
	ascent.elapsed = a.elapsed
	ascent.booster_fuel = a.booster_fuel
	ascent.ship_fuel = a.ship_fuel
	ascent.throttle = a.throttle
	ascent.orientation = save.quaternion_from(a.orientation)
	ascent.heading = save.vector_from(a.heading)
	ascent.autopilot = a.autopilot
	ascent.held_on_pad = a.held_on_pad
	ascent.epoch_origin = a.epoch_origin
	ascent.launch_radius = a.launch_radius
	if data.booster != null:
		var b: Dictionary = data.booster
		booster = preload("res://scripts/campaign_booster.gd").new()
		booster.state = save.state_from(b.state)
		booster.fuel = b.fuel
		booster.heading = save.vector_from(b.heading)
		booster.orientation = save.quaternion_from(b.orientation)
		booster.target_longitude = b.target
		booster.handed_to_local = b.local
		booster.result = b.result
	var s: Dictionary = data.session
	session.epoch = s.epoch
	session.message = "EXPEDITION RESUMED / %s" % ascent.phase
	session.selected_id = int(s.selected_id)
	session.target_id = int(s.target_id)
	session.transfer_rate = s.get("transfer_rate",0.0)
	session.capture_cooldown = s.get("capture_cooldown",5.0 if s.get("link",{}).is_empty() else 0.0)
	session.external_ids.assign(s.external_ids.map(func(id): return int(id)))
	for record in s.craft:
		var ship := preload("res://scripts/orbital_craft.gd").new()
		ship.id = int(record.id)
		ship.name = record.name
		ship.center = record.get("center","Earth")
		ship.navigation = record.get("navigation",{}).duplicate(true)
		ship.state = save.state_from(record.state)
		ship.orientation = save.quaternion_from(record.orientation)
		ship.angular_velocity = save.vector_from(record.angular_velocity)
		ship.fuel = record.fuel
		ship.max_fuel = record.capacity
		ship.max_thrust = record.thrust
		ship.dry_mass = record.dry_mass
		ship.throttle = record.throttle
		ship.throttle_target = record.target_throttle
		ship.autopilot = record.autopilot
		ship.hatch = record.hatch
		ship.hatch_target = record.hatch_target
		ship.engines.assign(record.engines)
		ship.status = record.status
		ship.target_id = int(record.get("target_id",0))
		ship.docked_to = int(record.get("docked_to",0))
		ship.docking_approach = record.get("docking_approach",false)
		ship.maneuver = record.get("maneuver",{}).duplicate(true)
		session.craft[ship.id] = ship
	if not s.link.is_empty(): session.link = {"a":int(s.link.a),"b":int(s.link.b),"center":save.state_from(s.link.center),"offset":save.vector_from(s.link.offset)}
	if ascent_ship_id in session.external_ids: ascent.state = session.craft[ascent_ship_id].state
	for body in [manager.current_stack,manager.current_ship]:
		if is_instance_valid(body): _proxy(body)
	for id in session.craft:
		var body = manager.fleet.vehicles.get(id)
		if is_instance_valid(body):
			_proxy(body)
			var guide = body.get_node_or_null("GuidanceShip")
			if guide: guide.set_physics_process(false)
	if is_instance_valid(manager.staging_manager.guidance_ship): manager.staging_manager.guidance_ship.set_physics_process(false)
	if booster and not booster.handed_to_local:
		_proxy(manager.current_booster)
		manager.staging_manager.guidance_booster.set_physics_process(false)
	manager.staging_manager.external_ascent = true
	for saved_surface in data.get("surfaces",[]):
		_open_surface(session.craft[int(saved_surface.id)],manager.fleet.vehicles[int(saved_surface.id)],saved_surface)

func begin_surface_descent() -> void:
	var ship := session.active()
	if not ship: return
	if ship.status == "LANDED":
		open_outpost(ship.id)
		return
	var error := SurfaceDescent.start(ship,session)
	session.message = error if error != "" else "%s deorbit armed / automatic terrain scan and landing." % ship.center

func _open_surface(ship: OrbitalCraft, body: FlightController, saved: Dictionary = {}) -> void:
	var surface := preload("res://scripts/planet_surface.gd").new()
	add_child(surface)
	surface.site_id = int(saved.get("site_id",saved.get("id",1)))
	while surface_regions.has(surface.site_id): surface.site_id += 1
	if not surface.setup(self,ship,body,saved):
		surface.queue_free()
		ship.autopilot = false
		ship.throttle_target = 0
		ship.status = "OUTSIDE ENVELOPE"
		ship.navigation.phase = "DESCENT_ABORTED"
		return
	surface_regions[surface.site_id] = surface
	if session.selected_id == ship.id and (surface.ground_ship_present or surface.departing_render):
		surface.show_surface()
	else:
		surface.screen.hide()
		surface.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func open_outpost(owner_id: int) -> void:
	for surface in surface_regions.values():
		if surface.ship_id == owner_id:
			surface.show_surface()
			return

func remove_vehicle(id: int) -> void:
	for site in surface_regions.keys():
		var surface: PlanetSurface = surface_regions[site]
		if surface.ship_id != id: continue
		surface.ready_for_flight = false
		surface.screen.hide()
		surface.set_physics_process(false)
		surface.queue_free()
		surface_regions.erase(site)
	session.external_ids.erase(id)
	if ascent_ship_id == id: ascent_ship_id = 0
	session.craft.erase(id)
	if session.selected_id == id: session.selected_id = session.craft.keys()[0] if not session.craft.is_empty() else 0
	if session.target_id == id: session.target_id = 0
	for ship: OrbitalCraft in session.craft.values():
		if ship.target_id == id:
			ship.target_id = 0
			if not ship.maneuver.is_empty():
				ship.maneuver.clear(); ship.autopilot = false; ship.throttle_target = 0
