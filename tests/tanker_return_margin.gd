extends SceneTree
## Focused global-entry contract from the saved final tanker, not a second campaign.
func _initialize() -> void:
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/tanker-logistics-checkpoint.json"))
	var snapshot: Dictionary = world.campaign.session
	var tanker := OrbitalCraft.new()
	var found := false
	for record in snapshot.craft:
		if record.id == snapshot.selected_id or record.status == "LANDED": continue
		tanker.id = record.id; tanker.center = record.center
		tanker.state = preload("res://scripts/campaign_save.gd").state_from(record.state)
		tanker.orientation = preload("res://scripts/campaign_save.gd").quaternion_from(record.orientation)
		tanker.angular_velocity = preload("res://scripts/campaign_save.gd").vector_from(record.angular_velocity)
		tanker.fuel = record.fuel; tanker.max_fuel = record.capacity; tanker.dry_mass = record.dry_mass
		tanker.max_thrust = record.thrust; tanker.engines.assign(record.engines)
		tanker.navigation = record.navigation.duplicate(true)
		tanker.autopilot = record.autopilot; tanker.throttle = record.throttle; tanker.throttle_target = record.target_throttle
		found = true; break
	if not found: print("TANKER RETURN MARGIN / no returning tanker in checkpoint"); quit(2); return
	var model := OrbitalSession.new()
	model.navigator.epoch_jd = world.campaign.start_jd
	model.epoch = snapshot.epoch; model.craft[tanker.id] = tanker; model.selected_id = tanker.id
	var phase := ""
	for step in 600000:
		if tanker.navigation.get("phase") != phase:
			phase = tanker.navigation.get("phase")
			print("MARGIN / ",phase," altitude=",tanker.state.radius()-CelestialBodies.radius(tanker.center)," fuel=",tanker.fuel," speed=",SurfaceDescent.air_velocity(tanker).length())
		if phase == "SURFACE_HANDOFF" or tanker.status != "FLYING" or not tanker.autopilot: break
		if InterplanetaryGuidance.can_warp(tanker,model.epoch): model.set_warp(1000000)
		model.tick(1.0/60)
	var ok: bool = tanker.navigation.get("phase") == "SURFACE_HANDOFF" and tanker.status == "FLYING"
	print("TANKER RETURN MARGIN ","PASS / global handoff only" if ok else "FAIL"," status=",tanker.status," message=",model.message," fuel=",tanker.fuel)
	quit(0 if ok else 1)
