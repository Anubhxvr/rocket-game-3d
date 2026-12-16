extends SceneTree
## Headless visual-system checks (Round 2): vehicle visuals build; one additive outer
## plume cone follows throttle and gimbal tilt; High tier shows the inner cone and
## shock diamonds while other tiers keep them hidden; one warm nozzle light per
## vehicle; gimbal bells tilt with steering; RCS jets and landing legs still work;
## scenery node counts stay stable.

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

func gimbal_pivots(visuals: Node3D) -> Array:
	var pivots: Array = []
	if visuals:
		for node in visuals.find_children("GimbalPivot_*", "Node3D", true, false):
			pivots.append(node)
	return pivots

func check_gimbal_rig(body: FlightController, label: String, expected_bells: int) -> void:
	var visuals := body.get_node_or_null("Visuals") as Node3D
	check(visuals != null, "%s Visuals missing for gimbal" % label)
	if visuals == null:
		return
	var pivots := gimbal_pivots(visuals)
	check(pivots.size() == expected_bells, "%s gimbal bell pivots expected %d, found %d" % [label, expected_bells, pivots.size()])
	for pivot in pivots:
		var bell: MeshInstance3D = pivot.get_child(0) as MeshInstance3D if pivot.get_child_count() > 0 else null
		check(bell != null and bell.mesh is CylinderMesh, "%s gimbal pivot has no bell mesh" % label)
		if bell and bell.mesh is CylinderMesh:
			var h: float = (bell.mesh as CylinderMesh).height
			check(absf(bell.position.y + h * 0.5) < 0.01, "%s bell is not mounted at its top pivot" % label)
	var core := body.get_node_or_null("ExhaustCore") as MeshInstance3D
	var inner := body.get_node_or_null("PlumeInner") as MeshInstance3D
	var shocks := body.get_node_or_null("ShockDiamonds") as MeshInstance3D
	var light := body.get_node_or_null("EngineLight") as OmniLight3D
	check(core != null, "%s ExhaustCore missing" % label)
	check(inner != null, "%s PlumeInner missing" % label)
	check(shocks != null, "%s ShockDiamonds missing" % label)
	check(light != null, "%s EngineLight missing" % label)
	check(body.get_node_or_null("Plume") == null, "%s old particle Plume should be removed" % label)
	if core != null:
		check(core.material_override is ShaderMaterial, "%s outer cone must use the additive exhaust shader" % label)
		if core.material_override is ShaderMaterial:
			var code: String = ((core.material_override as ShaderMaterial).shader.code).to_lower()
			check(code.contains("blend_add") and code.contains("unshaded"), "%s exhaust shader must be additive unshaded" % label)
		check(core.visible == false, "%s outer cone visible before engine start" % label)
	if inner != null:
		check(inner.material_override is ShaderMaterial, "%s inner cone material missing" % label)
		check(inner.visible == false, "%s inner cone must start hidden" % label)
	if shocks != null:
		check(shocks.visible == false, "%s shock diamonds must start hidden" % label)
	if light != null:
		check(count_omni(body) == 1, "%s must have exactly one nozzle light, found %d" % [label, count_omni(body)])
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
		check(pivot.rotation.length() < 0.0001, "%s bell tilted with engine off" % label)
	if core:
		check(not core.visible, "%s outer cone visible with engine off" % label)
	if inner:
		check(not inner.visible, "%s inner cone visible with engine off" % label)
	if shocks:
		check(not shocks.visible, "%s shock diamonds visible with engine off" % label)
	if light:
		check(not light.visible, "%s nozzle light visible with engine off" % label)

	# Engine on, full pitch command: bells and plume tilt by gimbal_range_deg about +X.
	var range_deg: float = body.gimbal_range_deg
	var range_rad := deg_to_rad(range_deg)
	body.set_engine(true, 1.0)
	body.current_throttle = 1.0
	body.propellant_mass = body.max_propellant
	body.gimbal_pitch = 1.0
	body.gimbal_yaw = 0.0
	# Low/Mobile-style plume: outer cone only, inner cone and shocks stay hidden.
	body.set_high_detail_plume(false)
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(absf(pivot.rotation.x - range_rad) < 0.001, "%s bell pitch tilt %.3f deg, expected %.3f" % [label, rad_to_deg(pivot.rotation.x), range_deg])
		check(absf(pivot.rotation.z) < 0.001, "%s bell pitch command leaked into yaw" % label)
	if core:
		check(core.visible, "%s outer cone not visible at throttle" % label)
		var axis := core.transform.basis.y.normalized()
		check(near(axis.angle_to(Vector3.UP), range_rad, 0.002), "%s outer cone pitch tilt %.3f deg, expected %.3f" % [label, rad_to_deg(axis.angle_to(Vector3.UP)), range_deg])
		check(axis.z > 0.0 and absf(axis.x) < 0.001, "%s outer cone pitch tilted the wrong way" % label)
		check((core.transform * Vector3(0.0, 7.0, 0.0)).length() < 0.01, "%s outer cone top moved off the engine mount" % label)
		check(core.transform.basis.get_scale().y > 0.9, "%s outer cone does not follow throttle" % label)
	if inner:
		check(not inner.visible, "%s inner cone visible on a non-High tier" % label)
	if shocks:
		check(not shocks.visible, "%s shock diamonds visible on a non-High tier" % label)
	if light:
		check(light.visible and light.light_energy > 0.0, "%s nozzle light not lit at throttle" % label)

	# High tier: inner cone + shock diamonds appear and follow the same gimbal tilt.
	body.set_high_detail_plume(true)
	if inner:
		check(inner.visible, "%s inner cone missing at throttle on High" % label)
		var iaxis := inner.transform.basis.y.normalized()
		check(near(iaxis.angle_to(Vector3.UP), range_rad, 0.002), "%s inner cone pitch tilt wrong" % label)
		check(iaxis.z > 0.0 and absf(iaxis.x) < 0.001, "%s inner cone pitch tilted the wrong way" % label)
		check((inner.transform * Vector3(0.0, 4.5, 0.0)).length() < 0.01, "%s inner cone top moved off the engine mount" % label)
	if shocks:
		check(shocks.visible, "%s shock diamonds missing at throttle on High" % label)
		check(shocks.transform.basis.y.normalized().z > 0.0, "%s shock diamonds pitch tilted the wrong way" % label)

	# Full yaw command: bells and cones tilt about -Z (thrust toward +X).
	body.gimbal_pitch = 0.0
	body.gimbal_yaw = 1.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(absf(pivot.rotation.z + range_rad) < 0.001, "%s bell yaw tilt %.3f deg, expected %.3f" % [label, rad_to_deg(pivot.rotation.z), -range_deg])
		check(absf(pivot.rotation.x) < 0.001, "%s bell yaw command leaked into pitch" % label)
	if core:
		var axis := core.transform.basis.y.normalized()
		check(near(axis.angle_to(Vector3.UP), range_rad, 0.002), "%s outer cone yaw tilt wrong" % label)
		check(axis.x > 0.0 and absf(axis.z) < 0.001, "%s outer cone yaw tilted the wrong way" % label)
	if inner:
		var iaxis := inner.transform.basis.y.normalized()
		check(near(iaxis.angle_to(Vector3.UP), range_rad, 0.002), "%s inner cone yaw tilt wrong" % label)
		check(iaxis.x > 0.0 and absf(iaxis.z) < 0.001, "%s inner cone yaw tilted the wrong way" % label)
	if shocks:
		check(shocks.transform.basis.y.normalized().x > 0.0, "%s shock diamonds yaw tilted the wrong way" % label)

	# Combined command, then return to zero.
	body.gimbal_pitch = 0.5
	body.gimbal_yaw = -0.5
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(absf(pivot.rotation.x - range_rad * 0.5) < 0.001, "%s bell combined pitch wrong" % label)
		check(absf(pivot.rotation.z - range_rad * 0.5) < 0.001, "%s bell combined yaw wrong" % label)
	if core:
		var axis := core.transform.basis.y.normalized()
		check(near(axis.angle_to(Vector3.UP), range_rad * sqrt(0.5), 0.003), "%s outer cone combined tilt wrong" % label)
	body.gimbal_pitch = 0.0
	body.gimbal_yaw = 0.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(pivot.rotation.length() < 0.0001, "%s bell did not return upright" % label)
	for mesh in [core, inner, shocks]:
		if mesh != null:
			check(mesh.transform.basis.y.normalized().angle_to(Vector3.UP) < 0.0001, "%s plume did not return upright" % label)

	# Throttle response: cutoff hides outer cone, inner cone, shocks and light.
	body.set_engine(false, 0.0)
	body.current_throttle = 0.0
	body._update_visual_effects(0.0)
	if core:
		check(not core.visible, "%s outer cone still visible after cutoff" % label)
	if inner:
		check(not inner.visible, "%s inner cone still visible after cutoff" % label)
	if shocks:
		check(not shocks.visible, "%s shock diamonds still visible after cutoff" % label)
	if light:
		check(not light.visible, "%s nozzle light still visible after cutoff" % label)
	body.set_physics_process(true)

func run() -> void:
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
		var core := stack.get_node_or_null("ExhaustCore") as MeshInstance3D
		var inner := stack.get_node_or_null("PlumeInner") as MeshInstance3D
		var shocks := stack.get_node_or_null("ShockDiamonds") as MeshInstance3D
		var jets := stack.get_node_or_null("RCSJets") as CPUParticles3D
		var light := stack.get_node_or_null("EngineLight") as OmniLight3D
		check(core != null, "ExhaustCore not built")
		check(inner != null, "PlumeInner not built")
		check(shocks != null, "ShockDiamonds not built")
		check(jets != null, "RCSJets not built")
		check(light != null, "EngineLight missing on stack")
		check(count_omni(stack) == 1, "Stack should have exactly one nozzle light")
		if jets:
			check(jets.amount > 0 and jets.amount <= 16, "RCS jet amount not capped: %d" % jets.amount)
			check(not jets.emitting, "RCS jets emit while idle")
		if core:
			check(not core.visible, "ExhaustCore visible while engine is off")
		if visuals:
			var pivots := gimbal_pivots(visuals)
			check(pivots.size() == 7, "Stack nozzle bells expected 7, found %d" % pivots.size())
		check_gimbal_rig(stack, "Stack", 7)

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

	# Separate vehicles: visuals attach cleanly, engine throttle drives cone/light, gimbal rig works.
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
		var core := body.get_node_or_null("ExhaustCore") as MeshInstance3D
		var inner := body.get_node_or_null("PlumeInner") as MeshInstance3D
		var shocks := body.get_node_or_null("ShockDiamonds") as MeshInstance3D
		check(core != null and core.visible, "%s outer plume cone not visible at throttle" % scene_name)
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
		check(core != null and not core.visible, "%s outer plume cone still visible after cutoff" % scene_name)
		check(inner != null and not inner.visible, "%s inner cone still visible after cutoff" % scene_name)
		check(shocks != null and not shocks.visible, "%s shock diamonds still visible after cutoff" % scene_name)
		# Gimbal visuals: bells, cones and shocks tilt with the steering command.
		check_gimbal_rig(body, scene_name.capitalize(), 3)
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
			check(not legs.visible, "%s legs visible while retracted" % scene_name)
			body.deploy_legs(true)
			for i in 90:
				await physics_frame
				await process_frame
			check(is_equal_approx(body.leg_extension, 1.0), "%s leg extension did not reach 1.0" % scene_name)
			check(legs.visible and legs.scale.x > 0.95, "%s leg visuals do not show deployed state" % scene_name)

	main.queue_free()
	await process_frame
	print("VISUAL_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
