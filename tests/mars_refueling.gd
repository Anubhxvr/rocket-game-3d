extends SceneTree
func _initialize() -> void:
	# Coplanar Mars tanker fixture uses a real flown/ISRU-fed ascent orbit, not a delivered tanker claim.
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/mars-departure-world.json"))
	var model := OrbitalSession.new()
	var explorer := OrbitalCraft.new(); explorer.id = 1; explorer.center = "Mars"; explorer.dry_mass = 81000; explorer.max_fuel = 1200000
	for record in world.campaign.session.craft:
		if record.center == "Mars": explorer.state = preload("res://scripts/campaign_save.gd").state_from(record.state); explorer.fuel = record.fuel
	var tanker := OrbitalCraft.new(); tanker.id = 2; tanker.center = "Mars"; tanker.dry_mass = 100000; tanker.fuel = 500000; tanker.max_fuel = 1200000; tanker.max_thrust = 15000000
	tanker.state = explorer.state.copy()
	var orbit := OrbitalMechanics.elements(explorer.state,CelestialBodies.mu("Mars"))
	OrbitalMechanics.coast(tanker.state,orbit.period*0.4/TAU,CelestialBodies.mu("Mars"))
	tanker.state.epoch = explorer.state.epoch
	if "--inclined" in OS.get_cmdline_user_args():
		var rotation := Quaternion(Vector3.RIGHT,deg_to_rad(6))
		var p := rotation*Vector3(tanker.state.x,tanker.state.y,tanker.state.z)
		var v := rotation*Vector3(tanker.state.vx,tanker.state.vy,tanker.state.vz)
		tanker.state.x = p.x; tanker.state.y = p.y; tanker.state.z = p.z
		tanker.state.vx = v.x; tanker.state.vy = v.y; tanker.state.vz = v.z
	tanker.target_id = 1; tanker.autopilot = true
	model.craft[1] = explorer; model.craft[2] = tanker; model.selected_id = 2; model.target_id = 1; model.epoch = explorer.state.epoch
	for step in 600000:
		if RendezvousGuidance.can_warp(tanker,model.epoch): model.set_warp(1000)
		model.tick(1.0/60)
		if not model.link.is_empty() or not tanker.autopilot: break
	var ok := not model.link.is_empty()
	if ok:
		model.set_warp(1)
		var total := tanker.fuel+explorer.fuel
		var before := explorer.fuel
		model.transfer_rate = -1000
		for step in 600: model.tick(1.0/60)
		ok = absf(explorer.fuel-before-10000) < 0.01 and absf(total-tanker.fuel-explorer.fuel) < 0.001
	print("MARS REFUELING ","PASS" if ok else "FAIL"," ",model.message," range=",model.relative_metrics()," maneuver=",tanker.maneuver)
	quit(0 if ok else 1)
