class_name EarthLandingPlanner
extends RefCounted
## Forecasts a land overflight before committing to deorbit; local terrain then checks clearance.
static var daymap: Image
static func land_at(position: Vector3, epoch: float) -> bool:
	if daymap == null:
		daymap = preload("res://assets/planets/2k_earth_daymap.jpg").get_image()
		if daymap.is_compressed(): daymap.decompress()
	var longitude := atan2(position.y,position.x)-SurfaceFrame.OMEGA*epoch
	var latitude := asin(clampf(position.z/position.length(),-1,1))
	var u := fposmod(longitude/TAU+0.5,1)
	var v := clampf(0.5-latitude/PI,0,0.999999)
	var color := daymap.get_pixel(int(u*daymap.get_width()),int(v*daymap.get_height()))
	return not (color.b > color.r*1.15 and color.b > color.g*0.9)
static func safe_land(position: Vector3, epoch: float, margin: float = 120000) -> bool:
	var radial := position.normalized()
	var east := Vector3(-radial.y,radial.x,0).normalized()
	var north := radial.cross(east).normalized()
	if not land_at(position,epoch): return false
	for i in 8:
		var p := position+(east*cos(TAU*i/8)+north*sin(TAU*i/8))*margin
		if not land_at(p,epoch): return false
	return true
static func forecast(ship: OrbitalCraft) -> OrbitalState:
	var trial := ship.state.copy()
	var low := 0.5; var high := 1.0
	for i in 40:
		var middle := (low+high)*0.5
		var scaled := ship.state.copy()
		scaled.vx *= middle; scaled.vy *= middle; scaled.vz *= middle
		if OrbitalMechanics.elements(scaled,OrbitalMechanics.EARTH_MU).periapsis > OrbitalMechanics.EARTH_RADIUS+12000: high = middle
		else: low = middle
	var scale := (low+high)*0.5
	trial.vx *= scale; trial.vy *= scale; trial.vz *= scale
	for i in 6000:
		var altitude := trial.radius()-OrbitalMechanics.EARTH_RADIUS
		if altitude < 2500: return trial
		var radial := Vector3(trial.x,trial.y,trial.z).normalized()
		var velocity := Vector3(trial.vx+SurfaceFrame.OMEGA*trial.y,trial.vy-SurfaceFrame.OMEGA*trial.x,trial.vz)
		var direction := velocity.normalized()
		var lift := (radial-direction*radial.dot(direction)).normalized()
		var pressure := 0.5*Atmosphere.get_density(altitude)*velocity.length_squared()
		var acceleration := (-direction+lift*0.35)*pressure*585/ship.mass()
		OrbitalMechanics.powered_step(trial,2,OrbitalMechanics.EARTH_MU,PackedFloat64Array([acceleration.x,acceleration.y,acceleration.z]))
	return null
static func find_wait(ship: OrbitalCraft) -> float:
	var prediction := forecast(ship)
	if not prediction: return -1
	var normal := Vector3(ship.state.y*ship.state.vz-ship.state.z*ship.state.vy,ship.state.z*ship.state.vx-ship.state.x*ship.state.vz,ship.state.x*ship.state.vy-ship.state.y*ship.state.vx).normalized()
	var period: float = OrbitalMechanics.elements(ship.state,OrbitalMechanics.EARTH_MU).period
	var position := Vector3(prediction.x,prediction.y,prediction.z)
	# Rotation symmetry supplies a coarse window; the finite flight still determines the real landing.
	for i in 145:
		var wait := period*i/36
		var candidate := Quaternion(normal,TAU*i/36)*position
		if not safe_land(candidate,prediction.epoch+wait): continue
		var future := OrbitalCraft.new()
		future.state = ship.state.copy(); future.fuel = ship.fuel; future.dry_mass = ship.dry_mass
		if not OrbitalMechanics.coast(future.state,wait,OrbitalMechanics.EARTH_MU): continue
		var exact := forecast(future)
		if exact and safe_land(Vector3(exact.x,exact.y,exact.z),exact.epoch): return wait
	return -1
