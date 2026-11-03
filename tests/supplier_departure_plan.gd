extends SceneTree
## Regression against the earned fleet: planning must not alter the world or choose an unaffordable plane change.
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message); push_error(message)
func _initialize() -> void:
	var snapshot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/validation/supplier-departure-refused.json"))
	var world: Dictionary = snapshot.world
	var model := OrbitalSession.new()
	model.navigator.epoch_jd = world.campaign.start_jd; model.epoch = world.campaign.session.epoch
	var ship := OrbitalCraft.new()
	for record in world.campaign.session.craft:
		if record.id != snapshot.evidence.supply.carrier: continue
		ship.id = record.id; ship.center = record.center; ship.fuel = record.fuel; ship.max_fuel = record.capacity; ship.dry_mass = record.dry_mass; ship.max_thrust = record.thrust
		ship.engines.assign(record.engines)
		ship.state = preload("res://scripts/campaign_save.gd").state_from(record.state)
	model.craft[ship.id] = ship; model.selected_id = ship.id
	var fuel := ship.fuel
	var state := ship.state.packed()
	var begin := Time.get_ticks_msec()
	var plan := InterplanetaryGuidance.plan_transfer(model,ship,"Mars")
	var duration := Time.get_ticks_msec()-begin
	check(ship.fuel == fuel and ship.state.packed() == state and ship.navigation.is_empty() and not ship.autopilot,"Planning modified actual spacecraft state")
	check(not plan.is_empty(),"No geometry-aware plan found")
	if not plan.is_empty():
		print("SUPPLIER fuel=",fuel," dry=",ship.dry_mass," flight_days=",plan.duration/86400)
		check(plan.wait_days > 800,"Fixture no longer exercises a later feasible synodic opportunity")
		check(plan.guided_fuel <= fuel and plan.guided_fuel >= plan.required_fuel*1.12,"Plan violated capacity or maneuver margin")
		check(InterplanetaryGuidance.start(model,ship,plan) == "","Executor refused the previewed feasible window")
		check(ship.fuel == fuel and ship.state.packed() == state,"Arming departure assigned velocity or consumed propellant")
		print("PLAN / wait_days=",plan.wait_days," ideal=",plan.required_fuel," guided=",plan.guided_fuel," milliseconds=",duration)
	print("SUPPLIER DEPARTURE PLAN ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
