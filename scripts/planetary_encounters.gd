class_name PlanetaryEncounters
extends RefCounted
## Conservative coast limits keep SOI crossings visible even at month-scale warp.
static func duration(session: OrbitalSession, dt: float) -> float:
	for ship: OrbitalCraft in session.craft.values():
		if ship.id in session.external_ids or ship.status != "FLYING": continue
		if ship.center != "Sun":
			var soi := CelestialBodies.EARTH_SOI if ship.center == "Earth" else CelestialBodies.MARS_SOI
			if ship.state.radial_speed() > 0 and OrbitalMechanics.elements(ship.state,session.craft_mu(ship)).energy > 0:
				dt = minf(dt,maxf(0.1,(soi-ship.state.radius())/maxf(1,ship.state.speed())*0.3))
		else:
			for name in ["Earth","Mars"]:
				var body: OrbitalState = session.navigator.state_at(name,ship.state.epoch)
				if not body: return minf(dt,1)
				var offset := ship.state.relative_position(body)
				var soi := CelestialBodies.EARTH_SOI if name == "Earth" else CelestialBodies.MARS_SOI
				var velocity := Vector3(ship.state.vx-body.vx,ship.state.vy-body.vy,ship.state.vz-body.vz)
				if offset.dot(velocity) < 0:
					dt = minf(dt,maxf(0.1,(offset.length()-soi)/maxf(1,velocity.length()+1000)*0.3))
				else:
					dt = minf(dt,maxf(1,offset.length()/(ship.state.speed()+body.speed()+20000)*0.25))
	return dt

static func update(session: OrbitalSession, ship: OrbitalCraft) -> void:
	if ship.status != "FLYING": return
	var next := ""
	if ship.center != "Sun":
		var soi := CelestialBodies.EARTH_SOI if ship.center == "Earth" else CelestialBodies.MARS_SOI
		if ship.state.radius() >= soi and ship.state.radial_speed() > 0: next = "Sun"
	else:
		for name in ["Earth","Mars"]:
			var body: OrbitalState = session.navigator.state_at(name,ship.state.epoch)
			if not body: continue
			var offset := ship.state.relative_position(body)
			var velocity := Vector3(ship.state.vx-body.vx,ship.state.vy-body.vy,ship.state.vz-body.vz)
			var soi := CelestialBodies.EARTH_SOI if name == "Earth" else CelestialBodies.MARS_SOI
			if offset.length() <= soi and offset.dot(velocity) < 0: next = name
	if next != "" and session.change_center(ship,next):
		session.message = "Entered %s gravity frame / physical state preserved." % next
		InterplanetaryGuidance.entered_center(ship,session)
