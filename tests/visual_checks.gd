extends SceneTree
## Headless visual-system checks: vehicle visuals build, emitter caps and throttle response,
## leg visuals follow physical state, scenery is built once and stays stable on reset,
## and engine gimbal tilts bells, exhaust core and plume with the steering command.
var failures: Array[String] = []
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)
func count_descendants(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		total += 1 + count_descendants(child)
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
	var plume := body.get_node_or_null("Plume") as CPUParticles3D
	var core := body.get_node_or_null("ExhaustCore") as MeshInstance3D
	check(plume != null, "%s plume missing for gimbal" % label)
	check(core != null, "%s exhaust core missing for gimbal" % label)
	# Freeze physics so the test can hold a gimbal command and inspect the render state.
	body.set_physics_process(false)
	# Engine off: a steering command must not tilt anything.
	body.set_engine(false, 0.0)
	body.current_throttle = 0.0
	body.gimbal_pitch = 1.0
	body.gimbal_yaw = 1.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(pivot.rotation.length() < 0.0001, "%s bell tilted with engine off" % label)
	if plume:
		check(plume.rotation.length() < 0.0001, "%s plume tilted with engine off" % label)
	if core:
		check(core.transform.basis.y.normalized().angle_to(Vector3.UP) < 0.0001, "%s exhaust core tilted with engine off" % label)
	# Engine on, full pitch command: bells and plume tilt by gimbal_range_deg about +X.
	var range_deg: float = body.gimbal_range_deg
	var range_rad := deg_to_rad(range_deg)
	body.set_engine(true, 1.0)
	body.current_throttle = 1.0
	body.propellant_mass = body.max_propellant
	body.gimbal_pitch = 1.0
	body.gimbal_yaw = 0.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(absf(pivot.rotation.x - range_rad) < 0.001, "%s bell pitch tilt %.3f deg, expected %.3f" % [label, rad_to_deg(pivot.rotation.x), range_deg])
		check(absf(pivot.rotation.z) < 0.001, "%s bell pitch command leaked into yaw" % label)
	if plume:
		check(absf(plume.rotation.x - range_rad) < 0.001, "%s plume pitch tilt %.3f deg, expected %.3f" % [label, rad_to_deg(plume.rotation.x), range_deg])
		check(absf(plume.rotation.z) < 0.001, "%s plume pitch command leaked into yaw" % label)
	if core:
		var axis := core.transform.basis.y.normalized()
		check(absf(axis.angle_to(Vector3.UP) - range_rad) < 0.002, "%s exhaust core pitch tilt %.3f deg, expected %.3f" % [label, rad_to_deg(axis.angle_to(Vector3.UP)), range_deg])
		check(axis.z > 0.0 and absf(axis.x) < 0.001, "%s exhaust core pitch tilted the wrong way" % label)
		check((core.transform * Vector3(0.0, 7.0, 0.0)).length() < 0.01, "%s exhaust core top moved off the engine mount" % label)
	# Full yaw command: bells and plume tilt about -Z (thrust toward +X).
	body.gimbal_pitch = 0.0
	body.gimbal_yaw = 1.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(absf(pivot.rotation.z + range_rad) < 0.001, "%s bell yaw tilt %.3f deg, expected %.3f" % [label, rad_to_deg(pivot.rotation.z), -range_deg])
		check(absf(pivot.rotation.x) < 0.001, "%s bell yaw command leaked into pitch" % label)
	if plume:
		check(absf(plume.rotation.z + range_rad) < 0.001, "%s plume yaw tilt %.3f deg, expected %.3f" % [label, rad_to_deg(plume.rotation.z), -range_deg])
		check(absf(plume.rotation.x) < 0.001, "%s plume yaw command leaked into pitch" % label)
	if core:
		var axis := core.transform.basis.y.normalized()
		check(absf(axis.angle_to(Vector3.UP) - range_rad) < 0.002, "%s exhaust core yaw tilt %.3f deg, expected %.3f" % [label, rad_to_deg(axis.angle_to(Vector3.UP)), range_deg])
		check(axis.x > 0.0 and absf(axis.z) < 0.001, "%s exhaust core yaw tilted the wrong way" % label)
	# Combined command, then return to zero.
	body.gimbal_pitch = 0.5
	body.gimbal_yaw = -0.5
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(absf(pivot.rotation.x - range_rad * 0.5) < 0.001, "%s bell combined pitch wrong" % label)
		check(absf(pivot.rotation.z - range_rad * 0.5) < 0.001, "%s bell combined yaw wrong" % label)
	body.gimbal_pitch = 0.0
	body.gimbal_yaw = 0.0
	body._update_visual_effects(0.0)
	for pivot in pivots:
		check(pivot.rotation.length() < 0.0001, "%s bell did not return upright" % label)
	if plume:
		check(plume.rotation.length() < 0.0001, "%s plume did not return upright" % label)
	if core:
		check(core.transform.basis.y.normalized().angle_to(Vector3.UP) < 0.0001, "%s exhaust core did not return upright" % label)
	# Restore idle state and physics.
	body.set_engine(false, 0.0)
	body.current_throttle = 0.0
	body._update_visual_effects(0.0)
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
		var jets := stack.get_node_or_null("RCSJets") as CPUParticles3D
		var plume := stack.get_node_or_null("Plume") as CPUParticles3D
		check(core != null, "ExhaustCore not built")
		check(jets != null, "RCSJets not built")
		check(plume != null and plume.mesh != null, "Plume mesh not built")
		if plume:
			check(plume.amount > 0 and plume.amount <= 64, "Plume amount not capped: %d" % plume.amount)
			check(not plume.emitting, "Plume emits while engine is off at title")
		if jets:
			check(jets.amount > 0 and jets.amount <= 16, "RCS jet amount not capped: %d" % jets.amount)
			check(not jets.emitting, "RCS jets emit while idle")
		if core:
			check(not core.visible, "Exhaust core visible while engine is off")
		# Stack nozzles are wrapped in top-mounted gimbal pivots by vehicle_visuals.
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
	# Separate vehicle: legs visuals must follow physical deployment state, and visuals attach cleanly.
	for scene_name in ["booster", "ship"]:
		var body: FlightController = load("res://scenes/%s.tscn" % scene_name).instantiate()
		body.position = Vector3(2000, 300, 200)
		body.freeze = true
		main.get_node("World").add_child(body)
		await physics_frame
		await process_frame
		var plume := body.get_node_or_null("Plume") as CPUParticles3D
		check(plume != null and plume.mesh != null, "%s plume mesh missing" % scene_name)
		if plume:
			check(plume.amount > 0 and plume.amount <= 64, "%s plume amount not capped" % scene_name)
		var core := body.get_node_or_null("ExhaustCore") as MeshInstance3D
		var engine_light := body.get_node_or_null("EngineLight") as OmniLight3D
		var jets := body.get_node_or_null("RCSJets") as CPUParticles3D
		check(core != null, "%s ExhaustCore missing" % scene_name)
		check(jets != null, "%s RCSJets missing" % scene_name)
		# Engine ignition must light plume, core and light; cutoff must stop them.
		if core: check(not core.visible, "%s exhaust core visible while engine is off" % scene_name)
		if jets:
			check(jets.amount > 0 and jets.amount <= 16, "%s RCS jet amount not capped" % scene_name)
			check(not jets.emitting, "%s RCS jets emit while idle" % scene_name)
		body.set_engine(true, 1.0)
		for i in 40:
			await physics_frame
			await process_frame
		check(body.current_throttle > 0.2, "%s engine did not reach throttle" % scene_name)
		if plume: check(plume.emitting, "%s plume does not emit at throttle %.2f" % [scene_name, body.current_throttle])
		if core: check(core.visible, "%s exhaust core not visible at throttle" % scene_name)
		if engine_light: check(engine_light.visible, "%s EngineLight not visible at throttle" % scene_name)
		body.set_engine(false, 0.0)
		for i in 40:
			await physics_frame
			await process_frame
		check(body.current_throttle == 0.0, "%s throttle did not reach zero after cutoff" % scene_name)
		if plume: check(not plume.emitting, "%s plume still emits after cutoff" % scene_name)
		if core: check(not core.visible, "%s exhaust core still visible after cutoff" % scene_name)
		if engine_light: check(not engine_light.visible, "%s EngineLight still visible after cutoff" % scene_name)
		# Gimbal visuals: bells, exhaust core and plume tilt with the steering command.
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
		var legs := body.get_node_or_null("Visuals/LandingLegs") as Node3D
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
			body.deploy_legs(false)
			for i in 90:
				await physics_frame
				await process_frame
			check(is_equal_approx(body.leg_extension, 0.0), "%s leg extension did not retract" % scene_name)
			check(not legs.visible, "%s legs visible after retract" % scene_name)
		body.queue_free()
		await physics_frame
		await process_frame
	main.queue_free()
	await process_frame
	await physics_frame
	print("VISUAL_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(0 if failures.is_empty() else 1)
