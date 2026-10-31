class_name CampaignBooster
extends RefCounted
## Global coast and atmospheric braking, followed by a local Jolt landing handoff.
const Mechanics = preload("res://scripts/orbital_mechanics.gd")
const Air = preload("res://scripts/atmosphere.gd")
var state: OrbitalState
var fuel := 250000.0
var heading := Vector3.RIGHT
var orientation := Quaternion(Vector3.UP,Vector3.RIGHT)
var target_longitude := 0.0
var handed_to_local := false
var result := ""

func step(dt: float) -> void:
	if handed_to_local or result != "": return
	var r := state.radius()
	var altitude := r-Mechanics.EARTH_RADIUS
	var velocity := Vector3(state.vx+SurfaceFrame.OMEGA*state.y,state.vy-SurfaceFrame.OMEGA*state.x,state.vz)
	var radial := Vector3(state.x/r,state.y/r,state.z/r)
	# Present the large side area to the entry flow; no fictitious braking impulse.
	var tangent := Vector3(-velocity.y,velocity.x,0).normalized()
	if tangent.dot(radial) < 0: tangent = -tangent
	var desired := tangent if altitude > 7000 else radial
	var angle := heading.angle_to(desired)
	var demand := minf(1,angle/maxf(0.000001,dt*0.1))
	if angle > 1e-8:
		heading = heading.slerp(desired,minf(1,dt*0.1/angle)).normalized()
		orientation = (Quaternion(Basis(orientation).y,heading)*orientation).normalized()
	fuel = maxf(0,fuel-demand*15*dt)
	var side := sqrt(maxf(0,1-pow(heading.dot(velocity.normalized()),2)))
	var pressure := 0.5*Air.get_density(altitude)*velocity.length_squared()
	var drag := -velocity.normalized()*pressure*lerpf(63.6,450,side)*lerpf(0.35,1.3,side)/(200000+fuel)
	Mechanics.powered_step(state,dt,Mechanics.EARTH_MU,PackedFloat64Array([drag.x,drag.y,drag.z]))
	if altitude < 0: result = "OCEAN IMPACT"

func predict_longitude() -> float:
	var copy := CampaignBooster.new()
	copy.state = state.copy()
	copy.fuel = fuel
	copy.heading = heading
	copy.orientation = orientation
	for i in 2000:
		copy.step(0.5)
		if copy.state.radius() <= Mechanics.EARTH_RADIUS+5: break
	return atan2(copy.state.y,copy.state.x)-SurfaceFrame.OMEGA*copy.state.epoch
