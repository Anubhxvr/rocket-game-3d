class_name OrbitalSession
extends RefCounted
## Independent orbital operations fixture. Seeded LEO is explicit; this is not launch insertion.
const Mechanics = preload("res://scripts/orbital_mechanics.gd")
var craft: Dictionary = {}
var selected_id := 1
var target_id := 2
var mu := Mechanics.EARTH_MU
var planet_radius := Mechanics.EARTH_RADIUS
var epoch := 0.0
var warp := 1
var message := "Seeded 200 km LEO / fly manually or use proximity autopilot."
var link: Dictionary = {}
var transfer_rate := 0.0
var capture_cooldown := 0.0
var external_ids: Array[int] = []
var external_time_lock := false
var navigator = preload("res://scripts/solar_navigator.gd").new()
var _guidance_states: Dictionary = {}
var _guidance_orientations: Dictionary = {}

func seed_earth_orbit() -> void:
	message = "Seeded 200 km LEO / fly manually or use proximity autopilot."
	craft.clear()
	external_ids.clear()
	link.clear()
	epoch = 0
	warp = 1
	transfer_rate = 0
	capture_cooldown = 0
	selected_id = 1
	target_id = 2
	var r := planet_radius+200000.0
	var speed := sqrt(mu/r)
	for id in [1,2]:
		var ship := preload("res://scripts/orbital_craft.gd").new()
		ship.id = id
		ship.target_id = 2 if id == 1 else 1
		ship.name = "Explorer" if id == 1 else "Tanker"
		ship.state = preload("res://scripts/orbital_state.gd").new([r,0,0 if id == 1 else 500.0],[0,speed,0])
		ship.orientation = Quaternion.IDENTITY if id == 1 else Quaternion(Vector3.UP,PI)
		ship.fuel = 250000 if id == 1 else 500000
		craft[id] = ship

func active() -> OrbitalCraft: return craft.get(selected_id)
func target() -> OrbitalCraft: return craft.get(target_id)

func relative_metrics() -> Dictionary:
	var ship := active()
	var other := target()
	if not ship or not other or ship.id == other.id or ship.center != other.center: return {}
	var delta := other.state.relative_position(ship.state)
	var velocity := Vector3(other.state.vx-ship.state.vx,other.state.vy-ship.state.vy,other.state.vz-ship.state.vz)
	return {"distance": delta.length(), "velocity": velocity.length(), "closing": -delta.normalized().dot(velocity), "offset": delta, "relative_velocity": velocity,
		"port_distance": (delta+other.port_position()-ship.port_position()).length()}

func set_warp(value: int) -> bool:
	if value not in [1,10,100,1000,10000,100000,1000000]: return false
	if value > 1:
		if external_time_lock or external_ids.any(func(id): return craft.has(id) and craft[id].status != "LANDED"):
			message = "Coast time warp is unavailable while a launch is active."
			return false
		for ship in craft.values():
			if ship.status in ["COLLISION","OUTSIDE ENVELOPE"] or ship.id in external_ids and ship.status == "LANDED": continue
			if ship.status != "FLYING": return false
			var elements := Mechanics.elements(ship.state,craft_mu(ship))
			if ship.throttle > 0.001 or ship.throttle_target > 0 or (ship.autopilot and not RendezvousGuidance.can_warp(ship,epoch) and not InterplanetaryGuidance.can_warp(ship,epoch) and ship.navigation.get("phase") not in ["MARS_ORBIT","EARTH_ORBIT"]) or ship.translation_input.length() > 0 or ship.rotation_input.length() > 0 or ship.angular_velocity.length() > 0.001:
				message = "Time warp unavailable during thrust, steering or rendezvous."
				return false
			if elements.periapsis < craft_radius(ship)+(80000 if ship.center == "Mars" else 120000) and not (elements.energy > 0 and ship.state.radial_speed() > 0) and not (ship.navigation.get("phase") == "ENTRY_COAST" and InterplanetaryGuidance.can_warp(ship,epoch)):
				message = "Time warp unavailable on an atmospheric-intercept trajectory."
				return false
		var metrics := relative_metrics()
		if not metrics.is_empty() and active().status == "FLYING" and target().status == "FLYING" and metrics.distance < 300 and link.is_empty():
			message = "Time warp unavailable within 300 m of another craft."
			return false
	warp = value
	return true

func next_step_duration(fixed_dt: float) -> float:
	var dt := fixed_dt*warp
	if warp > 1 and not set_warp(warp):
		warp = 1
		dt = fixed_dt
	if warp > 1 and link.is_empty():
		var metrics := relative_metrics()
		var v: Vector3 = metrics.get("relative_velocity", Vector3.ZERO)
		var offset: Vector3 = metrics.get("offset", Vector3.ZERO)
		var closest := clampf(-offset.dot(v)/maxf(0.000001,v.length_squared()),0,dt)
		if not metrics.is_empty() and active().status == "FLYING" and target().status == "FLYING" and (offset+v*closest).length() < 300:
			warp = 1
			dt = fixed_dt
			message = "Time warp stopped before proximity encounter."
	if warp > 1:
		for ship: OrbitalCraft in craft.values():
			if RendezvousGuidance.can_warp(ship,epoch):
				var event := maxf(0,RendezvousGuidance.remaining(ship,epoch)-90)
				if dt >= event:
					dt = maxf(fixed_dt,event)
					warp = 1
					message = "Time warp stopped before rendezvous alignment."
	if warp > 1:
		for ship: OrbitalCraft in craft.values():
			if InterplanetaryGuidance.can_warp(ship,epoch):
				var event := maxf(0,float(ship.navigation.deadline)-epoch-InterplanetaryGuidance.ALIGN_TIME)
				if dt >= event:
					dt = maxf(fixed_dt,event)
					warp = 1
					message = "Time warp stopped before navigation alignment."
	var remaining_date: float = (2469807.5-navigator.epoch_jd)*86400-epoch
	if dt > remaining_date:
		dt = maxf(0,remaining_date)
		warp = 1
		message = "Simulation paused at the supported planetary date limit (2050)."
	return PlanetaryEncounters.duration(self,dt)

func tick(fixed_dt: float, duration_override: float = -1) -> void:
	var dt := next_step_duration(fixed_dt) if duration_override < 0 else duration_override
	epoch += dt
	capture_cooldown = maxf(0,capture_cooldown-dt)
	if not link.is_empty():
		_step_docked(dt)
	_guidance_states.clear()
	_guidance_orientations.clear()
	for ship: OrbitalCraft in craft.values():
		_guidance_states[ship.id] = ship.state.copy()
		_guidance_orientations[ship.id] = ship.orientation
	for ship: OrbitalCraft in craft.values():
		if ship.id in external_ids: continue
		var craft_dt := maxf(0,epoch-ship.state.epoch)
		if craft_dt < 1e-9: continue
		ship.hatch = move_toward(ship.hatch,1.0 if ship.hatch_target else 0.0,craft_dt*0.35)
		if warp > 1 or dt > fixed_dt*1.001:
			Mechanics.coast(ship.state,craft_dt,craft_mu(ship))
		else:
			_step_craft(ship,craft_dt)
		PlanetaryEncounters.update(self,ship)
	if not try_dock(): _check_collision()

func _guidance_target(id: int) -> OrbitalCraft:
	# All guidance reads the same pre-step epoch, independent of dictionary iteration order.
	var target: OrbitalCraft = craft[id]
	var snapshot := preload("res://scripts/orbital_craft.gd").new()
	snapshot.id = id
	snapshot.state = _guidance_states.get(id,target.state)
	snapshot.orientation = _guidance_orientations.get(id,target.orientation)
	snapshot.center = target.center
	snapshot.docked_to = target.docked_to
	return snapshot

func _step_craft(ship: OrbitalCraft, dt: float) -> void:
	var mu := craft_mu(ship)
	var planet_radius := craft_radius(ship)
	if ship.status != "FLYING":
		if ship.status in ["COLLISION","OUTSIDE ENVELOPE"]: ship.state.epoch += dt
		else: Mechanics.coast(ship.state,dt,mu)
		return
	var attitude_input := Basis(ship.orientation)*ship.rotation_input
	var translation := Basis(ship.orientation)*ship.translation_input.limit_length(1.0)
	var rcs_force := translation*20000.0
	var proximity: bool = ship.navigation.is_empty() and ship.autopilot and craft.has(ship.target_id) and craft[ship.target_id].center == ship.center
	if not ship.navigation.is_empty():
		var command := InterplanetaryGuidance.command(ship,self)
		ship.navigation_direction = command.get("direction",Vector3.ZERO)
		ship.navigation_throttle = command.get("throttle",0.0)
		if command.has("error"):
			message = command.error
			if ship.autopilot:
				ship.autopilot = false
				ship.throttle_target = 0
		elif ship.autopilot:
			ship.throttle_target = command.throttle
			var direction: Vector3 = command.direction
			rcs_force = Vector3.ZERO
			attitude_input = Vector3.ZERO
			if direction.length_squared() > 0.1:
				var error := Quaternion(Basis(ship.orientation).y,direction).normalized()
				attitude_input = (error.get_axis()*error.get_angle()*2-ship.angular_velocity*3).limit_length(1)
				if Basis(ship.orientation).y.dot(direction) < (0.97 if SurfaceDescent.active(ship) or PlanetAscent.active(ship) else 0.9999) or ship.angular_velocity.length() > (0.2 if SurfaceDescent.active(ship) or PlanetAscent.active(ship) else 0.01): ship.throttle_target = 0
	if proximity:
		var other: OrbitalCraft = _guidance_target(ship.target_id)
		var offset := other.state.relative_position(ship.state)
		if not ship.maneuver.is_empty() or offset.length() > 10000:
			var command := RendezvousGuidance.command(ship,other,ship.state.epoch,mu,planet_radius)
			if command.has("error"):
				message = command.error
				ship.autopilot = false
				ship.maneuver.clear()
				ship.throttle_target = 0
				proximity = false
			elif not command.get("proximity",false):
				proximity = false
				rcs_force = Vector3.ZERO
				ship.throttle_target = command.throttle
				var direction: Vector3 = command.direction
				if direction.length_squared() > 0.1:
					var error := Quaternion(Basis(ship.orientation).y,direction).normalized()
					attitude_input = (error.get_axis()*error.get_angle()*2-ship.angular_velocity*3).limit_length(1)
					if Basis(ship.orientation).y.dot(direction) < 0.9999 or ship.angular_velocity.length() > 0.01: ship.throttle_target = 0
	if proximity:
		var other: OrbitalCraft = _guidance_target(ship.target_id)
		# Target opposing belly ports. Relative acceleration includes gravity-gradient feed-forward.
		var center_delta := other.state.relative_position(ship.state)
		var port_axis := Basis(other.orientation).z
		var port_side := (-center_delta).dot(port_axis)
		var lateral := -center_delta-port_axis*port_side
		var dv := Vector3(other.state.vx-ship.state.vx,other.state.vy-ship.state.vy,other.state.vz-ship.state.vz)
		var standoff := center_delta+port_axis*109
		var aligned := Basis(ship.orientation).z.dot(port_axis) < -0.995
		if not ship.docking_approach and standoff.length() < 2 and dv.length() < 0.3 and aligned: ship.docking_approach = true
		if ship.docking_approach and (lateral.length() > 3 or port_side < 8): ship.docking_approach = false
		var offset := center_delta+other.port_position()-ship.port_position() if ship.docking_approach else standoff
		if not ship.docking_approach and port_side < 20:
			# Acquire the port side around the hull, including approaches from its far side.
			var bypass := lateral.normalized() if lateral.length() > 1 else Basis(other.orientation).x
			offset += bypass*100
		var speed_limit := clampf(offset.length()/250,1 if ship.docking_approach else 2,12)
		var desired_speed := minf(speed_limit,sqrt(maxf(0,offset.length()-0.2)*0.015))
		var desired_velocity := offset.normalized()*desired_speed
		var r_a := ship.state.radius()
		var r_b := other.state.radius()
		var gradient := Vector3(-mu*other.state.x/pow(r_b,3)+mu*ship.state.x/pow(r_a,3), -mu*other.state.y/pow(r_b,3)+mu*ship.state.y/pow(r_a,3), -mu*other.state.z/pow(r_b,3)+mu*ship.state.z/pow(r_a,3))
		var accel := ((desired_velocity+dv)*0.12+gradient).limit_length(20000/ship.mass())
		rcs_force = accel*ship.mass()
		var desired_orientation := other.orientation*Quaternion(Vector3.UP,PI)
		var error := (desired_orientation*ship.orientation.inverse()).normalized()
		if error.w < 0: error = Quaternion(-error.x,-error.y,-error.z,-error.w)
		attitude_input = (error.get_axis()*error.get_angle()*2-ship.angular_velocity*3).limit_length(1)
		ship.hatch_target = offset.length() < 100
		if offset.length() < 100: craft[other.id].hatch_target = true
		ship.throttle_target = 0
	var attitude_limit := 0.3 if SurfaceDescent.active(ship) or PlanetAscent.active(ship) else 0.12
	var angular_accel := (attitude_input*attitude_limit-ship.angular_velocity*2.0).limit_length(attitude_limit)
	var rcs_flow := rcs_force.length()/(300*9.80665) + angular_accel.length()/0.12*15
	var spent := minf(ship.fuel,rcs_flow*dt)
	var authority := spent/(rcs_flow*dt) if rcs_flow*dt > 0 else 0.0
	rcs_force *= authority
	ship.angular_velocity += angular_accel*authority*dt
	var angle := ship.angular_velocity.length()*dt
	if angle > 1e-9: ship.orientation = (Quaternion(ship.angular_velocity.normalized(),angle)*ship.orientation).normalized()
	ship.rcs_activity = maxf(rcs_force.length()/20000,angular_accel.length()/0.12*authority)
	ship.fuel -= spent
	ship.throttle = move_toward(ship.throttle,ship.throttle_target,dt*2.5)
	var force := ship.thrust()*ship.throttle
	var burned := minf(ship.fuel,force/(ship.isp*9.80665)*dt)
	if force > 0: force *= burned/maxf(1e-12,force/(ship.isp*9.80665)*dt)
	var average_mass := ship.mass()-burned*0.5
	ship.fuel -= burned
	var aerodynamic := SurfaceDescent.drag(ship) if SurfaceDescent.active(ship) else (PlanetAscent.drag(ship) if PlanetAscent.active(ship) else Vector3.ZERO)
	var acceleration := (Basis(ship.orientation).y*force+rcs_force+aerodynamic)/average_mass
	if not PlanetAscent.hold_ground(ship,dt): Mechanics.powered_step(ship.state,dt,mu,PackedFloat64Array([acceleration.x,acceleration.y,acceleration.z]))
	if ship.fuel <= 0: ship.throttle = 0; ship.throttle_target = 0
	if ship.state.radius() < planet_radius or PlanetAscent.active(ship) and ship.state.radius() < float(ship.navigation.launch_radius)-2:
		ship.status = "COLLISION"; ship.autopilot = false; ship.throttle = 0; ship.throttle_target = 0
		message = "%s / ground impact." % ship.name
		return
	if ship.state.radius() < planet_radius+80000 and not SurfaceDescent.active(ship) and not PlanetAscent.active(ship):
		message = "%s has left the orbital operations envelope. Reset the fixture." % ship.name
		ship.throttle_target = 0
		ship.autopilot = false
		ship.status = "OUTSIDE ENVELOPE"

func _check_collision() -> void:
	if not link.is_empty() or not active() or not target(): return
	var a := active()
	var b := target()
	if a.id == b.id or a.center != b.center or a.status != "FLYING" or b.status != "FLYING": return
	var offset := b.state.relative_position(a.state)
	var axis_a := Basis(a.orientation).y*18
	var axis_b := Basis(b.orientation).y*18
	var points := Geometry3D.get_closest_points_between_segments(-axis_a,axis_a,offset-axis_b,offset+axis_b)
	if points[0].distance_to(points[1]) < 8.9:
		for ship in [a,b]:
			ship.status = "COLLISION"
			ship.autopilot = false
			ship.throttle_target = 0
			ship.throttle = 0
			ship.rotation_input = Vector3.ZERO
			ship.translation_input = Vector3.ZERO
		message = "HULL COLLISION / Docking requires slow, aligned open ports. Reset seeded LEO."

func try_dock() -> bool:
	if capture_cooldown > 0 or not link.is_empty() or not active() or not target(): return false
	var a := active()
	var b := target()
	if a.status != "FLYING" or b.status != "FLYING": return false
	var metrics := relative_metrics()
	if metrics.is_empty(): return false
	var alignment := (Basis(a.orientation).z).dot(Basis(b.orientation).z)
	if a.angular_velocity.length() > 0.005 or b.angular_velocity.length() > 0.005: return false
	if a.hatch < 0.99 or b.hatch < 0.99 or metrics.port_distance > 0.6 or metrics.velocity > 0.15 or alignment > -0.995: return false
	var total := a.mass()+b.mass()
	var center := preload("res://scripts/orbital_state.gd").new(
		[(a.state.x*a.mass()+b.state.x*b.mass())/total,(a.state.y*a.mass()+b.state.y*b.mass())/total,(a.state.z*a.mass()+b.state.z*b.mass())/total],
		[(a.state.vx*a.mass()+b.state.vx*b.mass())/total,(a.state.vy*a.mass()+b.state.vy*b.mass())/total,(a.state.vz*a.mass()+b.state.vz*b.mass())/total])
	center.epoch = epoch
	link = {"a":a.id,"b":b.id,"center":center,"offset":b.state.relative_position(a.state)}
	a.docked_to = b.id; b.docked_to = a.id
	for ship in [a,b]:
		ship.state.vx = center.vx; ship.state.vy = center.vy; ship.state.vz = center.vz
	a.throttle_target = 0; b.throttle_target = 0
	a.throttle = 0; b.throttle = 0
	a.autopilot = false; b.autopilot = false
	a.angular_velocity = Vector3.ZERO; b.angular_velocity = Vector3.ZERO
	message = "DOCKED / belly ports secured. Fuel transfer available."
	return true

func _step_docked(dt: float) -> void:
	var a: OrbitalCraft = craft[link.a]
	var b: OrbitalCraft = craft[link.b]
	var amount := transfer_rate*dt
	if amount > 0:
		amount = minf(amount,minf(b.fuel,a.max_fuel-a.fuel))
	else:
		amount = -minf(-amount,minf(a.fuel,b.max_fuel-b.fuel))
	# Internal transfer preserves total COM; constrained hull offsets adjust to new mass weights.
	a.fuel += amount; b.fuel -= amount
	var center: OrbitalState = link.center
	var offset: Vector3 = link.offset
	Mechanics.coast(center,dt,craft_mu(a))
	var fraction := b.mass()/(a.mass()+b.mass())
	a.state.x = center.x-offset.x*fraction; a.state.y = center.y-offset.y*fraction; a.state.z = center.z-offset.z*fraction
	b.state.x = a.state.x+offset.x; b.state.y = a.state.y+offset.y; b.state.z = a.state.z+offset.z
	for ship in [a,b]:
		ship.state.vx = center.vx; ship.state.vy = center.vy; ship.state.vz = center.vz
		ship.state.epoch = epoch

func undock() -> bool:
	if link.is_empty(): return false
	var a: OrbitalCraft = craft[link.a]
	var b: OrbitalCraft = craft[link.b]
	var direction: Vector3 = link.offset.normalized()
	var impulse := direction*minf(a.mass(),b.mass())*0.05
	for pair in [[a,-1.0],[b,1.0]]:
		var ship: OrbitalCraft = pair[0]
		var dv: Vector3 = impulse/ship.mass()*pair[1]
		ship.state.vx += dv.x; ship.state.vy += dv.y; ship.state.vz += dv.z
		ship.docked_to = 0
		ship.hatch_target = false
	ship_clear_inputs()
	link.clear()
	capture_cooldown = 5
	transfer_rate = 0
	message = "UNDOCKED / equal and opposite release impulse."
	warp = 1
	return true

func ship_clear_inputs() -> void:
	for ship in craft.values():
		ship.rotation_input = Vector3.ZERO
		ship.translation_input = Vector3.ZERO
		ship.throttle_target = 0
		ship.docking_approach = false

func craft_mu(ship: OrbitalCraft) -> float:
	return mu if ship.center == "Earth" else CelestialBodies.mu(ship.center)

func craft_radius(ship: OrbitalCraft) -> float:
	return planet_radius if ship.center == "Earth" else CelestialBodies.radius(ship.center)

func heliocentric(ship: OrbitalCraft) -> OrbitalState:
	var result := ship.state.copy()
	if ship.center == "Sun": return result
	var planet: OrbitalState = navigator.state_at(ship.center,ship.state.epoch)
	if not planet: return null
	result.x += planet.x; result.y += planet.y; result.z += planet.z
	result.vx += planet.vx; result.vy += planet.vy; result.vz += planet.vz
	return result

func change_center(ship: OrbitalCraft, name: String) -> bool:
	if name not in ["Earth","Sun","Mars"]: return false
	var absolute := heliocentric(ship)
	if not absolute: return false
	if name != "Sun":
		var planet: OrbitalState = navigator.state_at(name,ship.state.epoch)
		if not planet: return false
		absolute.x -= planet.x; absolute.y -= planet.y; absolute.z -= planet.z
		absolute.vx -= planet.vx; absolute.vy -= planet.vy; absolute.vz -= planet.vz
	ship.state = absolute
	ship.center = name
	return true
