extends SceneTree
## Headless visual-system checks (Round 6): variable per-engine rigs from
## RocketSpec, 5 socket children, overlapping per-engine plumes, cluster plume
## starting 3 m below the lowest engine, 2 engine lights, Low MultiMesh/no
## lights, High inner/shock/afterburn, gimbal tilt, RCS jets, stowed/deployed
## landing legs (2.8 s deploy), and stable scenery node counts.

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps

func count_descendants(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		total += 1 + count_descendants(child)
	return total

func count_omni(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		if child is OmniLight3D:
			total += 1
		total += count_omni(child)
	return total

func find_node(root_node: Node, node_name: String) -> Node:
	return root_node.find_child(node_name, true, false)

func gimbal_pivots(body: FlightController) -> Array:
	var pivots: Array = []
	var meta_pivots: Array = body.get_meta("engine_pivots", [])
	if not meta_pivots.is_empty():
		return meta_pivots
	var visuals := body.get_node_or_null("Visuals") as Node3D
	if visuals:
		for node in visuals.find_children("GimbalPivot_*", "Node3D", true, false):
			pivots.append(node)
	return pivots

func bell_height(core: MeshInstance3D) -> float:
	if core.mesh is CylinderMesh:
		return (core.mesh as CylinderMesh).height
	if core.mesh is ArrayMesh:
		return (core.mesh as ArrayMesh).get_aabb().size.y
	return 0.0

func check_gimbal_rig(body: FlightController, label: String, expected_bells: int) -> void:
	var visuals := body.get_node_or_null("Visuals") as Node3D
	check(visuals != null, "%s Visuals missing for gimbal" % label)
	if visuals == null:
		return
	var pivots := gimbal_pivots(body)
	check(pivots.size() == expected_bells, "%s gimbal bell pivots expected %d, found %d" % [label, expected_bells, pivots.size()])
	for pivot in pivots:
		var p := pivot as Node3D
		var core := p.get_node_or_null("Core") as MeshInstance3D
		check(core != null and core.mesh != null, "%s gimbal pivot has no bell mesh" % label)
		if core != null and core.mesh != null:
			var h := bell_height(core)
			check(h > 0.5, "%s bell height invalid: %.2f" % [label, h])
			if core.mesh is CylinderMesh:
				check(absf(core.position.y + h * 0.5) < 0.02, "%s CylinderMesh bell is not mounted at its top pivot" % label)
			else:
				check(absf(core.position.y + h) < 0.02, "%s ArrayMesh bell is not mounted at its top pivot" % label)
		var socket: Node3D = null
		for child in p.get_children():
			if str(child.name).begins_with("EngineSocket_"):
				socket = child as Node3D
				break
		check(socket != null, "%s engine socket missing" % label)
		if socket != null:
			check(socket.get_child_count() == 5, "%s socket expected 5 children, found %d" % [label, socket.get_child_count()])
			for child_name in ["PlumeCore", "PlumeAfterburn", "PlumeDiamonds", "PlumeGlow", "PlumeAnchor"]:
				check(socket.get_node_or_null(child_name) != null, "%s socket missing %s" % [label, child_name])
	var cluster := body.get_meta("cluster_plume", null) as MeshInstance3D
	var inner := body.get_meta("plume_inner", null) as MeshInstance3D
	var shock := body.get_meta("shock_diamonds", null) as MeshInstance3D
	var lights: Array = body.get_meta("engine_lights", [])
	check(cluster != null, "%s ExhaustCore cluster plume missing" % label)
	check(inner != null, "%s PlumeInner missing" % label)
	check(shock != null, "%s ShockDiamonds missing" % label)
	check(lights.size() == 2, "%s expected 2 engine lights, found %d" % [label, lights.size()])
	check(find_node(body, "EngineLight") != null and find_node(body, "EngineLight2") != null, "%s EngineLight/EngineLight2 missing" % label)
	check(find_node(body, "Plume") == null, "%s old particle Plume should be removed" % label)
	# 2 engine lights + 1 landing ground light.
	check(count_omni(body) == 3, "%s expected 3 OmniLight3D (2 engine + ground), found %d" % [label, count_omni(body)])
	if cluster != null:
		check(cluster.material_override is ShaderMaterial, "%s cluster plume must use the additive exhaust shader" % label)
		if cluster.material_override is ShaderMaterial:
			var code: String = ((cluster.material_override as ShaderMaterial).shader.code).to_lower()
			check(code.contains("blend_add") and code.contains("unshaded"), "%s exhaust shader must be additive unshaded" % label)
		check(cluster.visible == false, "%s cluster plume visible before engine start" % label)
		check(near(float(cluster.get_meta("start_offset_m", 0.0)), 3.0, 0.01), "%s cluster start offset must be 3 m" % label)
	if inner != null:
		check(inner.material_override is ShaderMaterial, "%s inner cone material missing" % label)
		check(inner.visible == false, "%s inner cone must start hidden" % label)
	if shock != null:
		check(shock.visible == false, "%s shock diamonds must start hidden" % label)
	if lights.size() >= 1:
		var light := lights[0] as OmniLight3D
		check(light != null, "%s EngineLight missing" % label)
		if light != null:
			var c := light.light_color
			check(c.r > c.g and c.g > c.b, "%s nozzle light must be warm, got %s" % [label, str(c)])
			check(not light.visible, "%s nozzle light visible while engine is off" % label)

	# Freeze physics so the test can hold a gimbal command and inspect the render state.
	body.set_physics_process(false)
	body.set_engine(false, 0.0)
	body.current_throttle = 0.0
	body.gimbal_pitch = 1.0
	body.gimbal_yaw = 1.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check((pivot as Node3D).rotation.length() < 0.0001, "%s bell tilted with engine off" % label)
	if cluster:
		check(not cluster.visible, "%s cluster plume visible with engine off" % label)
	if inner:
		check(not inner.visible, "%s inner cone visible with engine off" % label)
	if shock:
		check(not shock.visible, "%s shock diamonds visible with engine off" % label)
	for light in lights:
		if light is OmniLight3D:
			check(not (light as OmniLight3D).visible, "%s nozzle light visible with engine off" % label)

	# Engine on, full pitch command: bells and cluster plume tilt by gimbal_range_deg about +X.
	var range_deg: float = body.gimbal_range_deg
	var range_rad := deg_to_rad(range_deg)
	body.set_engine(true, 1.0)
	body.current_throttle = 1.0
	body.propellant_mass = body.max_propellant
	body.gimbal_pitch = 1.0
	body.gimbal_yaw = 0.0
	body.set_high_detail_plume(false)
	body._update_visual_effects(0.0)
	for pivot in pivots:
		var p := pivot as Node3D
		check(absf(p.rotation.x - range_rad) < 0.001, "%s bell pitch tilt %.3f deg, expected %.3f" % [label, rad_to_deg(p.rotation.x), range_deg])
		check(absf(p.rotation.z) < 0.001, "%s bell pitch command leaked into yaw" % label)
	if cluster:
		check(cluster.visible, "%s cluster plume not visible at throttle" % label)
		var axis := cluster.transform.basis.y.normalized()
		check(near(axis.angle_to(Vector3.UP), range_rad, 0.002), "%s cluster plume pitch tilt %.3f deg, expected %.3f" % [label, rad_to_deg(axis.angle_to(Vector3.UP)), range_deg])
		check(axis.z > 0.0 and absf(axis.x) < 0.001, "%s cluster plume pitch tilted the wrong way" % label)
		var top_vec := cluster.transform * Vector3(0.0, 0.5, 0.0)
		check(near(top_vec.length(), 3.0, 0.05), "%s cluster plume top must start 3 m below the lowest engine, got %.2f" % [label, top_vec.length()])
		check(cluster.transform.basis.get_scale().y > 10.0, "%s cluster plume does not follow throttle" % label)
	# Per-engine overlapping plumes: active sockets show PlumeCore, each top at its exit.
	var sockets: Array = body.get_meta("engine_sockets", [])
	var visible_cores := 0
	for socket in sockets:
		var s := socket as Node3D
		var pc := s.get_node_or_null("PlumeCore") as MeshInstance3D
		if pc != null and pc.visible:
			visible_cores += 1
			var ptop := pc.transform.origin.y + pc.transform.basis.get_scale().y * 0.5
			check(near(ptop, 0.0, 0.05), "%s per-engine plume top moved off its socket: %.2f" % [label, ptop])
	check(visible_cores > 0, "%s no per-engine PlumeCore visible at throttle" % label)
	if inner:
		check(not inner.visible, "%s inner cone visible on a non-High tier" % label)
	if shock:
		check(not shock.visible, "%s shock diamonds visible on a non-High tier" % label)
	for light in lights:
		if light is OmniLight3D:
			check((light as OmniLight3D).visible and (light as OmniLight3D).light_energy > 0.0, "%s nozzle light not lit at throttle" % label)

	# High tier: inner cone + shock diamonds appear and follow the same gimbal tilt.
	body.set_high_detail_plume(true)
	if inner:
		check(inner.visible, "%s inner cone missing at throttle on High" % label)
		var iaxis := inner.transform.basis.y.normalized()
		check(near(iaxis.angle_to(Vector3.UP), range_rad, 0.002), "%s inner cone pitch tilt wrong" % label)
		check(iaxis.z > 0.0 and absf(iaxis.x) < 0.001, "%s inner cone pitch tilted the wrong way" % label)
		var itop := inner.transform * Vector3(0.0, 0.5, 0.0)
		check(near(itop.length(), 3.0, 0.05), "%s inner cone top moved off the cluster start: %.2f" % [label, itop.length()])
	if shock:
		check(shock.visible, "%s shock diamonds missing at throttle on High" % label)
		check(shock.transform.basis.y.normalized().z > 0.0, "%s shock diamonds pitch tilted the wrong way" % label)

	# Full yaw command: bells and cones tilt about -Z (thrust toward +X).
	body.gimbal_pitch = 0.0
	body.gimbal_yaw = 1.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		var p := pivot as Node3D
		check(absf(p.rotation.z + range_rad) < 0.001, "%s bell yaw tilt %.3f deg, expected %.3f" % [label, rad_to_deg(p.rotation.z), -range_deg])
		check(absf(p.rotation.x) < 0.001, "%s bell yaw command leaked into pitch" % label)
	if cluster:
		var axis := cluster.transform.basis.y.normalized()
		check(near(axis.angle_to(Vector3.UP), range_rad, 0.002), "%s cluster plume yaw tilt wrong" % label)
		check(axis.x > 0.0 and absf(axis.z) < 0.001, "%s cluster plume yaw tilted the wrong way" % label)
	if inner:
		var iaxis := inner.transform.basis.y.normalized()
		check(near(iaxis.angle_to(Vector3.UP), range_rad, 0.002), "%s inner cone yaw tilt wrong" % label)
		check(iaxis.x > 0.0 and absf(iaxis.z) < 0.001, "%s inner cone yaw tilted the wrong way" % label)
	if shock:
		check(shock.transform.basis.y.normalized().x > 0.0, "%s shock diamonds yaw tilted the wrong way" % label)

	# Combined command, then return to zero.
	body.gimbal_pitch = 0.5
	body.gimbal_yaw = -0.5
	body._update_visual_effects(0.0)
	for pivot in pivots:
		var p := pivot as Node3D
		check(absf(p.rotation.x - range_rad * 0.5) < 0.001, "%s bell combined pitch wrong" % label)
		check(absf(p.rotation.z - range_rad * 0.5) < 0.001, "%s bell combined yaw wrong" % label)
	if cluster:
		var axis := cluster.transform.basis.y.normalized()
		check(near(axis.angle_to(Vector3.UP), range_rad * sqrt(0.5), 0.003), "%s cluster plume combined tilt wrong" % label)
	body.gimbal_pitch = 0.0
	body.gimbal_yaw = 0.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check((pivot as Node3D).rotation.length() < 0.0001, "%s bell did not return upright" % label)
	for mesh in [cluster, inner, shock]:
		if mesh != null:
			check(mesh.transform.basis.y.normalized().angle_to(Vector3.UP) < 0.0001, "%s plume did not return upright" % label)

	# Throttle response: cutoff hides cluster, inner, shocks, per-engine plumes and lights.
	body.set_engine(false, 0.0)
	body.current_throttle = 0.0
	body._update_visual_effects(0.0)
	if cluster:
		check(not cluster.visible, "%s cluster plume still visible after cutoff" % label)
	if inner:
		check(not inner.visible, "%s inner cone still visible after cutoff" % label)
	if shock:
		check(not shock.visible, "%s shock diamonds still visible after cutoff" % label)
	for light in lights:
		if light is OmniLight3D:
			check(not (light as OmniLight3D).visible, "%s nozzle light still visible after cutoff" % label)
	for socket in sockets:
		var pc := (socket as Node3D).get_node_or_null("PlumeCore") as MeshInstance3D
		if pc != null:
			check(not pc.visible, "%s per-engine plume still visible after cutoff" % label)

	# Low tier: single-draw MultiMesh plume, no engine lights, no inner/shocks.
	body.set_visual_tier(0)
	body.set_engine(true, 1.0)
	body.current_throttle = 1.0
	body.propellant_mass = body.max_propellant
	body._update_visual_effects(0.0)
	var mmi := body.get_meta("low_multimesh", null) as MultiMeshInstance3D
	check(mmi != null and mmi.visible, "%s Low tier MultiMesh plume not visible" % label)
	if mmi != null and mmi.multimesh != null:
		check(mmi.multimesh.instance_count == expected_bells, "%s Low MultiMesh instance count wrong" % label)
	for light in lights:
		if light is OmniLight3D:
			check(not (light as OmniLight3D).visible, "%s Low tier must not show engine lights" % label)
	body.set_engine(false, 0.0)
	body.current_throttle = 0.0
	body._update_visual_effects(0.0)
	body.set_visual_tier(2)
	body.set_physics_process(true)

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	preload("res://scripts/save_store.gd").reset()
	preload("res://scripts/save_store.gd").dev_unlock_all_nodes()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	await process_frame
	await physics_frame
	var gm: GameManager = main.get_node("GameManager")
	var scenery: Node3D = main.get_node_or_null("World/Scenery")
	check(scenery != null, "Scenery node missing")
	var site: Node3D = main.get_node("World/LaunchSite")
	var scenery_children := count_descendants(scenery) if scenery else 0
	check(scenery_children > 0, "Scenery built no visual nodes")
	var site_children := count_descendants(site)
	var stack: FlightController = gm.current_stack
	check(stack != null, "Initial stack missing")
	if stack:
		var visuals := stack.get_node_or_null("Visuals")
		check(visuals != null, "Stack Visuals missing")
		var core := find_node(stack, "ExhaustCore") as MeshInstance3D
		var inner := find_node(stack, "PlumeInner") as MeshInstance3D
		var shocks := find_node(stack, "ShockDiamonds") as MeshInstance3D
		var jets := stack.get_node_or_null("RCSJets") as CPUParticles3D
		var light := find_node(stack, "EngineLight") as OmniLight3D
		check(core != null, "ExhaustCore not built")
		check(inner != null, "PlumeInner not built")
		check(shocks != null, "ShockDiamonds not built")
		check(jets != null, "RCSJets not built")
		check(light != null, "EngineLight missing on stack")
		check(count_omni(stack) == 3, "Stack should have 2 engine lights + 1 ground light, found %d" % count_omni(stack))
		if jets:
			check(jets.amount > 0 and jets.amount <= 16, "RCS jet amount not capped: %d" % jets.amount)
			check(not jets.emitting, "RCS jets emit while idle")
		if core:
			check(not core.visible, "ExhaustCore visible while engine is off")
		if visuals:
			var pivots := gimbal_pivots(stack)
			check(pivots.size() == 33, "Stack nozzle bells expected 33 (raptor_cluster), found %d" % pivots.size())
		check_gimbal_rig(stack, "Stack", 33)

	# Node counts in persistent scenery must not grow during flight or reset.
	for i in 30:
		await physics_frame
		await process_frame
	check(count_descendants(scenery) == scenery_children, "Scenery node count grew during flight")
	check(count_descendants(site) == site_children, "Launch site node count grew during flight")
	var orphans_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	gm.restart_mission()
	for i in 20:
		await physics_frame
		await process_frame
	check(count_descendants(scenery) == scenery_children, "Scenery node count grew after reset")
	check(count_descendants(site) == site_children, "Launch site node count grew after reset")
	var orphans_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans_after <= orphans_before, "Orphan node count grew after reset: %d -> %d" % [orphans_before, orphans_after])

	# Separate vehicles: visuals attach cleanly, engine throttle drives plumes/lights, gimbal rig works.
	for scene_name in ["booster", "ship"]:
		var body: FlightController = load("res://scenes/%s.tscn" % scene_name).instantiate()
		body.position = Vector3(2000, 300, 200)
		body.freeze = true
		main.get_node("World").add_child(body)
		await physics_frame
		await process_frame
		var jets := body.get_node_or_null("RCSJets") as CPUParticles3D
		check(jets != null, "%s RCSJets missing" % scene_name)
		body.set_high_detail_plume(false)
		body.set_engine(true, 1.0)
		for i in 40:
			await physics_frame
			await process_frame
		check(body.current_throttle > 0.2, "%s engine did not reach throttle" % scene_name)
		var core := find_node(body, "ExhaustCore") as MeshInstance3D
		var inner := find_node(body, "PlumeInner") as MeshInstance3D
		var shocks := find_node(body, "ShockDiamonds") as MeshInstance3D
		check(core != null and core.visible, "%s cluster plume not visible at throttle" % scene_name)
		check(inner != null and not inner.visible, "%s inner cone visible at low detail" % scene_name)
		check(shocks != null and not shocks.visible, "%s shock diamonds visible at low detail" % scene_name)
		body.set_high_detail_plume(true)
		check(inner != null and inner.visible, "%s inner cone not visible on High" % scene_name)
		check(shocks != null and shocks.visible, "%s shock diamonds not visible on High" % scene_name)
		body.set_engine(false, 0.0)
		for i in 40:
			await physics_frame
			await process_frame
		check(body.current_throttle == 0.0, "%s throttle did not reach zero after cutoff" % scene_name)
		check(core != null and not core.visible, "%s cluster plume still visible after cutoff" % scene_name)
		check(inner != null and not inner.visible, "%s inner cone still visible after cutoff" % scene_name)
		check(shocks != null and not shocks.visible, "%s shock diamonds still visible after cutoff" % scene_name)
		# Gimbal visuals: bells, cones and shocks tilt with the steering command.
		var expected_bells := 33 if scene_name == "booster" else 6
		check_gimbal_rig(body, scene_name.capitalize(), expected_bells)
		# Manual steering with autopilot off must fire RCS jets, idle must stop them.
		if jets:
			body.is_autopilot = false
			body.propellant_mass = body.max_propellant
			body.cmd_pitch = 0.6
			var rcs_seen := false
			for i in 10:
				body.cmd_pitch = 0.6
				await physics_frame
				await process_frame
				if jets.emitting: rcs_seen = true
			check(rcs_seen, "%s RCS jets never emitted during manual steering" % scene_name)
			body.cmd_pitch = 0.0
			body.is_autopilot = true
			for i in 10:
				await physics_frame
				await process_frame
			check(not jets.emitting, "%s RCS jets still emit after steering stops" % scene_name)
		body.recovery_result = ""
		var legs := body.get_node_or_null("LandingLegs") as Node3D
		if legs == null:
			legs = body.get_node_or_null("Visuals/LandingLegs") as Node3D
		check(legs != null, "%s LandingLegs missing" % scene_name)
		if legs:
			check(legs.get_child_count() == 4, "%s legs expected 4 pivots, found %d" % [scene_name, legs.get_child_count()])
			check(legs.visible, "%s stowed legs must stay visible" % scene_name)
			var stowed_foot := legs.get_child(0).get_node_or_null("Foot") as MeshInstance3D
			check(stowed_foot != null and near(stowed_foot.position.x, 4.8, 0.05), "%s stowed foot radius wrong" % scene_name)
			body.deploy_legs(true)
			for i in 180:
				await physics_frame
				await process_frame
			check(is_equal_approx(body.leg_extension, 1.0), "%s leg extension did not reach 1.0 after 2.8 s" % scene_name)
			check(legs.visible and legs.scale.x > 0.95, "%s leg visuals do not show deployed state" % scene_name)
			var deployed_foot := legs.get_child(0).get_node_or_null("Foot") as MeshInstance3D
			check(deployed_foot != null and near(deployed_foot.position.x, 7.5, 0.1), "%s deployed foot radius wrong" % scene_name)
			var latch := legs.get_child(0).get_node_or_null("Latch1") as MeshInstance3D
			check(latch != null and not latch.visible, "%s latch still visible after deploy" % scene_name)

	main.queue_free()
	await process_frame
	print("VISUAL_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
