extends SceneTree
## Round 24 rails and fleet checks: Kepler accuracy from M0, on-rails safety,
## SOI prediction, switch rules and blocked reasons, fleet full, debris rules,
## separation auto-land offer, contact proxy within 250 m and autosave triggers.

const Store = preload("res://scripts/craft_store.gd")
const Parts = preload("res://scripts/craft_parts.gd")
const Rails = preload("res://scripts/craft_rails.gd")
const Fleet = preload("res://scripts/craft_fleet.gd")
const Proxy = preload("res://scripts/craft_contact_proxy.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const Design = preload("res://scripts/rocket_design.gd")
const PlanetCatalog = preload("res://scripts/planet_catalog.gd")

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R24_FLEET_CHECK: " + msg)
	return ok

func _part(type_name: String, variant: String) -> Dictionary:
	return {"type": type_name, "variant": variant, "section": 0, "parent": -1, "pos": [0,0,0], "rot": [0,0,0,1], "palette": [], "fuel": [], "heat": 0.0}

func _orbit_at(radius: float, body: String = "earth") -> Dictionary:
	var mu: float = Rails.body_mu(body)
	var v: float = sqrt(mu / radius)
	var st: Dictionary = OrbitMath.make_state(radius, 0.0, 0.0, 0.0, v, 0.0)
	return {"state": st, "orbit": Rails.elements_from_state(st, mu).orbit, "mu": mu}

func _add(fleet, id: String, name: String, mode: String, parts: Array = []) -> bool:
	var raw := {"id": id, "name": name, "body": "earth", "mode": mode, "orbit": Rails.default_orbit(), "landed": {"lat": 0, "lon": 0, "alt": 0, "facing": 0, "sit": 1.0 if mode == "landed" else 0.0}, "sections": [{"name": "S", "fuel_owner": true}], "parts": parts}
	return Store.add_craft(fleet.data, raw) != ""

func run() -> void:
	Store.delete_all()
	# 1. Rails propagation accuracy against live Kepler physics.
	var o100 := _orbit_at(7000000.0)
	var orbit100: Dictionary = o100.orbit
	var epoch := 42.0
	var st0: Dictionary = Rails.state_at(orbit100, epoch, epoch, float(o100.mu))
	var live: Dictionary = OrbitMath.propagate(o100.state, float(o100.mu), 3600.0)
	var rail: Dictionary = Rails.state_at(orbit100, epoch, epoch + 3600.0, float(o100.mu))
	var dx: float = float(rail.x) - float(live.x)
	var dy: float = float(rail.y) - float(live.y)
	var dvx: float = float(rail.vx) - float(live.vx)
	var dvy: float = float(rail.vy) - float(live.vy)
	check(sqrt(dx * dx + dy * dy) < 0.01, "M0 rails position must match live Kepler after 1 h: %.6f m" % sqrt(dx * dx + dy * dy))
	check(sqrt(dvx * dvx + dvy * dvy) < 1e-5, "M0 rails velocity must match live Kepler after 1 h")
	var o_back: Dictionary = Rails.elements_from_state(o100.state, float(o100.mu)).orbit
	check(absf(float(o_back.M0) - float(orbit100.M0)) < 1e-9, "M0 encode round-trip wrong")

	# 2. Safe orbit and landed at rest conditions.
	var c_safe := {"mode": "orbit", "body": "earth", "orbit": orbit100}
	check(Rails.safe_orbit(c_safe), "100 km circular orbit must be safe")
	var o_low := _orbit_at(6420000.0)
	var c_low := {"mode": "orbit", "body": "earth", "orbit": o_low.orbit}
	check(not Rails.safe_orbit(c_low), "49 km orbit must be unsafe")
	var hyper := {"a": -7000000.0, "e": 1.2, "i": 0.0, "raan": 0.0, "argp": 0.0, "M0": 0.0}
	check(not Rails.safe_orbit({"mode": "orbit", "body": "earth", "orbit": hyper}), "hyperbolic orbit must not be on rails")
	var landed := {"mode": "landed", "body": "earth", "landed": {"sit": 1.0}}
	check(Rails.landed_at_rest(landed, {"speed": 0.05, "throttle": 0.0, "rest_time_s": 1.0}), "landed craft below 0.1 m/s for 1 s must be safe")
	check(not Rails.landed_at_rest(landed, {"speed": 0.2, "throttle": 0.0, "rest_time_s": 1.0}), "moving landed craft must not be on rails")
	check(not Rails.landed_at_rest(landed, {"speed": 0.0, "throttle": 0.0, "rest_time_s": 0.5}), "landed craft under 1 s must not be on rails")
	check(not Rails.landed_at_rest(landed, {"speed": 0.0, "throttle": 0.2, "rest_time_s": 2.0}), "throttling landed craft must not be on rails")
	check(not Rails.landed_at_rest(landed, {"speed": 0.0, "throttle": 0.0, "rest_time_s": 2.0, "contact_transition": true}), "contact transition must keep craft active")
	check(not Rails.landed_at_rest(landed, {"speed": 1.0, "throttle": 0.0, "rest_time_s": 2.0, "ground_moving": true}), "ground motion must keep craft active")

	# 3. Predicted SOI crossings.
	var period: float = OrbitMath.period_for_a(float(o100.mu), float(orbit100.a))
	var craft_soi := {"mode": "orbit", "body": "earth", "epoch": 0.0, "orbit": orbit100}
	var events: Array = Rails.predict_soi_crossings(craft_soi, Vector3(7000000.0, 0.0, 0.0), 800000.0, 0.0, period, 128)
	var types: Array = []
	for ev in events:
		types.append(str((ev as Dictionary).type))
	check(events.size() >= 2 and types.has("soi_entry") and types.has("soi_exit"), "SOI prediction must report entry and exit: " + str(types))

	# 4. Fleet launch, switch rules and exact blocked reasons.
	Store.delete_all()
	var fleet = Fleet.new(false)
	fleet.data = Store.default_data()
	var design = Design.default_design().to_dict()
	var active_id: String = fleet.record_launch(design, {"planet_id": "earth"})
	check(active_id == "c_0001" and fleet.count() == 1, "launch must create active craft")
	var active: Dictionary = fleet.active_craft()
	active["mode"] = "orbit"
	active["orbit"] = orbit100.duplicate(true)
	active["body"] = "earth"
	check(_add(fleet, "c_0002", "Lander", "landed", [_part("command", "pod")]), "could not add landed target")
	var reason: String = fleet.fly_block_reason("c_0002", {"throttle": 0.5, "in_atmosphere": false, "safe_orbit": true})
	check(reason == "Can't switch: engines are on.", "engines-on reason wrong: " + reason)
	reason = fleet.fly_block_reason("c_0002", {"throttle": 0.0, "in_atmosphere": true, "safe_orbit": true})
	check(reason == "Can't switch: craft is in atmosphere.", "atmosphere reason wrong: " + reason)
	reason = fleet.fly_block_reason("c_0002", {"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "docking_transition": true})
	check(reason == "Can't switch: docking in progress.", "docking reason wrong: " + reason)
	fleet.active_craft()["orbit"] = o_low.orbit.duplicate(true)
	reason = fleet.fly_block_reason("c_0002", {"throttle": 0.0, "in_atmosphere": false, "safe_orbit": false})
	check(reason == "Can't switch: orbit is not stable.", "unsafe orbit reason wrong: " + reason)
	check(not fleet.on_rails("c_0001", {"speed": 0.0, "throttle": 0.0, "rest_time_s": 1.0}), "low orbit craft must not be on rails")
	fleet.active_craft()["orbit"] = orbit100.duplicate(true)
	reason = fleet.fly_block_reason("c_0002", {"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "speed": 0.5, "rest_time_s": 2.0})
	check(reason == "Can't switch: target craft is not on rails.", "target not at rest reason wrong: " + reason)
	check(not fleet.can_fly("c_0002", {"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "speed": 0.5}), "can_fly must be false when blocked")
	check(fleet.can_fly("c_0002", {"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "speed": 0.0, "rest_time_s": 1.0}), "can_fly should allow safe target")
	check(fleet.switch_to("c_0002", {"throttle": 0.0, "in_atmosphere": false, "safe_orbit": true, "speed": 0.0, "rest_time_s": 1.0}), "switch to safe landed craft failed")
	check(fleet.active_id() == "c_0002", "active id did not change after switch")
	check(fleet.save_events.size() > 0 and str(fleet.save_events[-1].reason) == "switch", "switch must autosave")
	check(fleet.on_rails("c_0002", {"speed": 0.0, "throttle": 0.0, "rest_time_s": 1.0}), "switched landed craft must be on rails")
	check(fleet.on_rails("c_0001", {"throttle": 0.0}), "stable orbit craft must be on rails")

	# 5. Fleet full, target/rename/delete, debris and clean debris.
	check(fleet.select_target("c_0001") and fleet.target().id == "c_0001", "target selection failed")
	check(fleet.select_target("c_0002") and fleet.target().id == "", "targeting active craft must clear target")
	var debris_id := Store.add_craft(fleet.data, {"id": "", "name": "Spent tank", "body": "earth", "mode": "orbit", "parts": [_part("booster_tank", "standard_850")], "orbit": orbit100})
	check(debris_id != "" and fleet.is_debris(fleet.get_craft(debris_id)), "no-command tank must be debris")
	var port_id := Store.add_craft(fleet.data, {"id": "", "name": "Docking tank", "body": "earth", "mode": "orbit", "parts": [_part("docking_tank", "docking_tank")], "orbit": orbit100})
	check(port_id != "" and not fleet.is_debris(fleet.get_craft(port_id)), "docking tank must never be debris")
	for i in 4:
		Store.add_craft(fleet.data, {"id": "", "name": "Filler %d" % i, "body": "earth", "mode": "orbit", "parts": [_part("command", "pod")], "orbit": orbit100})
	check(fleet.count() == 8 and not fleet.can_launch_new(), "8 craft must mark fleet full")
	check(fleet.fleet_full_reason() == "Fleet full (8/8). Clean debris to launch.", "fleet full text wrong: " + fleet.fleet_full_reason())
	check(Store.add_craft(fleet.data, {"id": "", "name": "Ninth", "body": "earth", "mode": "orbit", "parts": [_part("command", "pod")]}) == "", "9th craft must be blocked")
	check(fleet.rename_craft(debris_id, "Tank A") and fleet.get_craft(debris_id).name == "Tank A", "rename failed")
	check(fleet.debris_count() == 1 and fleet.debris_confirm_text() == "Remove 1 debris? Craft with a command part or docking port stay.", "bulk debris text/count wrong: " + fleet.debris_confirm_text())
	var removed: int = fleet.clean_debris()
	check(removed == 1 and fleet.get_craft(debris_id).is_empty() and not fleet.get_craft(port_id).is_empty(), "clean debris must remove only debris")
	check(fleet.count() == 7 and fleet.can_launch_new(), "clean debris must free a fleet slot")
	check(fleet.delete_craft("c_0002") == false, "active craft must not be deleted while others exist")
	check(fleet.delete_craft(port_id) and fleet.get_craft(port_id).is_empty(), "delete non-active craft failed")
	check(str(fleet.save_events[-1].reason) == "delete", "delete must autosave")
	# 30 s real-time tick autosave.
	var n_events: int = fleet.save_events.size()
	fleet.tick(31.0)
	check(fleet.save_events.size() == n_events + 1 and str(fleet.save_events[-1].reason) == "timer_30s", "30 s real-time autosave did not fire")

	# 6. Separation split and auto-land offer.
	Store.delete_all()
	var f2 = Fleet.new(false)
	f2.data = Store.default_data()
	var d2 := design.duplicate(true)
	d2["fins_id"] = "grid_fins"
	f2.record_launch(d2, {"planet_id": "earth"})
	var offer: Dictionary = f2.split_for_separation(o100.state, o100.state)
	check(str(f2.active_id()) == "c_0001", "ship must stay active after separation")
	check(f2.count() == 2 and bool(offer.offer) and str(offer.text) == "Land booster automatically", "separation must offer auto-land: " + str(offer))
	var booster_id := str(offer.booster_id)
	check(not booster_id.is_empty() and f2.is_debris(f2.get_craft(booster_id)), "separated booster must be debris without command")
	check(not f2.auto_land_offer().is_empty(), "auto-land offer accessor missing")
	check(f2.accept_auto_land(booster_id), "accept auto-land failed")
	var booster: Dictionary = f2.get_craft(booster_id)
	check(booster.mode == "landed" and boosters_sit(booster) == 1.0 and f2.auto_land_offer().is_empty(), "auto-land must resolve a landed record and clear offer")
	check(str(f2.save_events[-1].reason) == "auto_land", "auto-land must autosave")

	# 7. Round 41 interface: a real target body attaches inside 250 m.
	check(Proxy.within_range(Vector3.ZERO, Vector3(249.0, 0, 0)), "249 m must count as within 250 m")
	check(not Proxy.within_range(Vector3.ZERO, Vector3(251.0, 0, 0)), "251 m must be outside 250 m")
	var active_node := Node3D.new()
	active_node.position = Vector3(10, 20, 30)
	root.add_child(active_node)
	var target_body := RigidBody3D.new()
	target_body.freeze = true
	var target_visuals := Node3D.new()
	target_visuals.name = "Visuals"
	target_body.add_child(target_visuals)
	var tank_mesh := MeshInstance3D.new()
	tank_mesh.name = "TankBody"
	var tank_cylinder := CylinderMesh.new()
	tank_cylinder.top_radius = 3.0
	tank_cylinder.bottom_radius = 3.0
	tank_cylinder.height = 20.0
	tank_mesh.mesh = tank_cylinder
	target_visuals.add_child(tank_mesh)
	root.add_child(target_body)
	var proxy = Proxy.new()
	proxy.name = "TestProxy"
	root.add_child(proxy)
	check(proxy.attach_target(active_node, target_body, "c_0099", Vector3(5, 0, 0)), "real target attach failed")
	await physics_frame
	check(target_body.global_position.distance_to(Vector3(15, 20, 30)) < 0.01, "target body must move with active craft: " + str(target_body.global_position))
	check(not proxy.has_engines and not proxy.has_aero and not proxy.has_flight_controller and proxy.shape_count == 1, "contact target must be passive with its real shapes")
	var tank_shape := target_body.get_node_or_null("Contact_TankBody_0") as CollisionShape3D
	check(tank_shape != null and tank_shape.shape is CylinderShape3D and absf((tank_shape.shape as CylinderShape3D).radius - 3.0) < 0.001, "target collider must be the drawn cylinder, not a box")
	active_node.position = Vector3(40, 20, 30)
	await physics_frame
	check(target_body.global_position.distance_to(Vector3(45, 20, 30)) < 0.01, "target body must follow active craft movement")
	proxy.detach_proxy()
	check(not proxy.proxy_active and proxy.active_body == null, "proxy detach failed")
	proxy.queue_free()
	target_body.queue_free()
	active_node.queue_free()

	Store.delete_all()
	print("ROUND24_CRAFT_RAILS_FLEET_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=%d failures=%s" % [checks, str(failures)])
	quit(0 if failures.is_empty() else 1)

func boosters_sit(c: Dictionary) -> float:
	return float((c.get("landed", {}) as Dictionary).get("sit", 0.0))
