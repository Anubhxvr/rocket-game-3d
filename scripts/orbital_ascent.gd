class_name OrbitalAscent
extends RefCounted
## Shared SI ascent guidance for the playable Earth expedition and numerical validation.
## Larger propellant/thrust configuration is deliberately separate from the coastal mission.
const Mechanics = preload("res://scripts/orbital_mechanics.gd")
const Air = preload("res://scripts/atmosphere.gd")
const ROTATION := 7.292115e-5
var state: OrbitalState
var booster_state: OrbitalState
var elapsed := 0.0
var phase := "ASCENT"
var booster_fuel := 3400000.0
var ship_fuel := 1200000.0
var reserve := 100000.0
var target_altitude := 200000.0
var throttle := 0.0
var heading := Vector3.RIGHT
var peak_q := 0.0
var separation_time := 0.0
var separation_momentum_error := 0.0
var max_pitch_rate := 0.08
var held_on_pad := true
var liftoff_time := 0.0
var epoch_origin := 0.0
var launch_radius := Mechanics.EARTH_RADIUS+55
var autopilot := true
var manual_throttle := 0.0
var rotation_input := Vector3.ZERO
var engine_fraction := 1.0
var orientation := Quaternion(Vector3.UP,Vector3.RIGHT)
var angular_velocity := Vector3.ZERO
var track_angular_velocity := false
var booster_com := 35.0
var ship_com := 95.0

func _init() -> void:
	var r := Mechanics.EARTH_RADIUS+55
	state = preload("res://scripts/orbital_state.gd").new([r,0,0],[0,ROTATION*r,0])

func mass() -> float:
	return 300000+booster_fuel+ship_fuel if phase == "ASCENT" else 100000+ship_fuel

func tick(dt: float) -> void:
	if phase in ["ORBIT","FUEL EXHAUSTED","IMPACT"]: return
	elapsed += dt
	var r := state.radius()
	var altitude := r-Mechanics.EARTH_RADIUS
	var radial := Vector3(state.x/r,state.y/r,state.z/r)
	var tangent := Vector3(-radial.y,radial.x,0).normalized()
	var velocity := Vector3(state.vx,state.vy,state.vz)
	var vr := velocity.dot(radial)
	var vt := velocity.dot(tangent)
	var air_velocity := velocity-Vector3(-ROTATION*state.y,ROTATION*state.x,0)
	var density := Air.get_density(altitude)
	var q := 0.5*density*air_velocity.length_squared()
	peak_q = maxf(peak_q,q)
	var thrust := (74250000.0 if phase == "ASCENT" else 15000000.0)*engine_fraction
	var isp := lerpf(330,356,smoothstep(0,60000,altitude)) if phase == "ASCENT" else 375.0
	var current_mass := mass()
	var max_accel := thrust/current_mass
	var desired_vr := clampf((target_altitude-altitude)/120,-100,900) if phase == "ASCENT" else clampf((target_altitude-altitude)*0.015,-150,500)
	var radial_accel := Mechanics.EARTH_MU/(r*r)-vt*vt/r+(desired_vr-vr)*0.04
	var tangential_accel := sqrt(maxf(0,max_accel*max_accel-radial_accel*radial_accel))
	if phase == "SHIP ASCENT":
		tangential_accel = clampf((sqrt(Mechanics.EARTH_MU/r)-vt)*0.08,-max_accel,max_accel)
	var command := radial*radial_accel+tangent*tangential_accel
	if elapsed < 10: command = radial*max_accel
	var previous_orientation := orientation
	var throttle_target := manual_throttle
	if autopilot:
		var desired := command.normalized()
		var angle := heading.angle_to(desired)
		if angle > 1e-8: heading = heading.slerp(desired,minf(1,max_pitch_rate*dt/angle)).normalized()
		orientation = (Quaternion(Basis(orientation).y,heading)*orientation).normalized()
		throttle_target = clampf(command.length()/maxf(0.00001,max_accel),0,1)
		if q > 40000: throttle_target = minf(throttle_target,0.75)
	else:
		var rotation := rotation_input.limit_length(1)*0.3*dt
		if rotation.length() > 1e-9: orientation = (orientation*Quaternion(rotation.normalized(),rotation.length())).normalized()
		heading = Basis(orientation).y
	if track_angular_velocity:
		var change := (orientation*previous_orientation.inverse()).normalized()
		if change.w < 0: change = Quaternion(-change.x,-change.y,-change.z,-change.w)
		angular_velocity = change.get_axis()*change.get_angle()/dt if change.get_angle() > 1e-8 else Vector3.ZERO
	throttle = move_toward(throttle,throttle_target,dt*2.5)
	var fuel_available: float = booster_fuel-(250000 if autopilot else 0) if phase == "ASCENT" else ship_fuel-(reserve if autopilot else 0)
	var burned := minf(maxf(0,fuel_available),thrust*throttle/(isp*9.80665)*dt)
	var actual_thrust := burned*isp*9.80665/dt
	var average_mass := current_mass-burned*0.5
	var drag := -air_velocity.normalized()*q*63.6*0.35
	var acceleration := (heading*actual_thrust+drag)/average_mass
	if held_on_pad and actual_thrust > current_mass*Mechanics.EARTH_MU/(r*r)*1.05:
		held_on_pad = false
		liftoff_time = elapsed
	if held_on_pad:
		var launch_r := launch_radius
		state.x = launch_r*cos(ROTATION*(epoch_origin+elapsed))
		state.y = launch_r*sin(ROTATION*(epoch_origin+elapsed))
		state.vx = -ROTATION*state.y
		state.vy = ROTATION*state.x
		state.epoch = epoch_origin+elapsed
	else:
		Mechanics.powered_step(state,dt,Mechanics.EARTH_MU,PackedFloat64Array([acceleration.x,acceleration.y,acceleration.z]))
	if phase == "ASCENT": booster_fuel -= burned
	else: ship_fuel -= burned
	if altitude < 0:
		phase = "IMPACT"
		return
	if phase == "ASCENT" and autopilot and booster_fuel <= 250000.0001: _separate()
	if phase == "SHIP ASCENT":
		var elements := Mechanics.elements(state,Mechanics.EARTH_MU)
		if elements.periapsis > Mechanics.EARTH_RADIUS+target_altitude-1500 and elements.apoapsis < Mechanics.EARTH_RADIUS+target_altitude+3000:
			phase = "ORBIT"
			throttle = 0
		elif ship_fuel <= (reserve+0.01 if autopilot else 0.01): phase = "FUEL EXHAUSTED"

func _separate() -> void:
	separation_time = elapsed
	var mb := 200000+booster_fuel
	var ms := 100000+ship_fuel
	var center := (mb*booster_com+ms*ship_com)/(mb+ms)
	var original := state.copy()
	booster_state = state.copy()
	var ship_offset := heading*(ship_com-center)
	var booster_offset := heading*(booster_com-center)
	state.x += ship_offset.x; state.y += ship_offset.y; state.z += ship_offset.z
	booster_state.x += booster_offset.x; booster_state.y += booster_offset.y; booster_state.z += booster_offset.z
	var ship_rotation := angular_velocity.cross(ship_offset)
	var booster_rotation := angular_velocity.cross(booster_offset)
	state.vx += ship_rotation.x; state.vy += ship_rotation.y; state.vz += ship_rotation.z
	booster_state.vx += booster_rotation.x; booster_state.vy += booster_rotation.y; booster_state.vz += booster_rotation.z
	var impulse := heading*ms*1.5
	state.vx += impulse.x/ms; state.vy += impulse.y/ms; state.vz += impulse.z/ms
	booster_state.vx -= impulse.x/mb; booster_state.vy -= impulse.y/mb; booster_state.vz -= impulse.z/mb
	var px := ms*state.vx+mb*booster_state.vx-(ms+mb)*original.vx
	var py := ms*state.vy+mb*booster_state.vy-(ms+mb)*original.vy
	var pz := ms*state.vz+mb*booster_state.vz-(ms+mb)*original.vz
	separation_momentum_error = sqrt(px*px+py*py+pz*pz)
	phase = "SHIP ASCENT"
