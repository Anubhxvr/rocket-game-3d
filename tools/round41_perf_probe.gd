extends SceneTree
## Round 43 paired timing probe for Round 41. Runs one trial in this worktree
## and prints one JSON line; the test interleaves base and current worktrees.

const Design = preload("res://scripts/rocket_design.gd")
const GameManagerScript = preload("res://scripts/game_manager.gd")
const FlightControllerScript = preload("res://scripts/flight_controller.gd")

var gm = null
var active: RigidBody3D = null


func _initialize() -> void:
	call_deferred("run")


func _design_by_name(name: String):
	for d in Design.presets():
		if str(d.design_name) == name:
			return d
	return null


func _record(id: String, design) -> Dictionary:
	return {"id": id, "name": id, "design": design.to_dict()}


func _measure_frames(frames: int) -> float:
	for i in 60:
		await physics_frame
	var samples: Array = []
	for i in frames:
		var t0 := Time.get_ticks_usec()
		await physics_frame
		samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	samples.sort()
	return float(samples[frames / 2])


func run() -> void:
	var host := Node3D.new()
	host.name = "R41PerfHost"
	root.add_child(host)
	active = FlightControllerScript.new()
	active.name = "R41PerfActive"
	active.freeze = true
	active.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	active.collision_layer = 2
	active.collision_mask = 0
	host.add_child(active)
	gm = GameManagerScript.new()
	gm.name = "R41PerfGM"
	host.add_child(gm)
	gm.set_physics_process(false)
	gm.process_mode = Node.PROCESS_MODE_DISABLED
	gm.world_node = host
	gm.stack_scene = load("res://scenes/rocket_stack.tscn")
	gm.selected_vehicle = active
	gm.fleet_restore_done = true
	await process_frame
	var coastal = _design_by_name("Coastal Standard")
	var lunar = _design_by_name("Lunar Scout")
	var heavy = _design_by_name("Interplanetary Heavy")
	active.global_transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var out: Dictionary = {}
	for count in [1, 3]:
		var recs: Array = []
		for i in count:
			var d = coastal if i == 0 else (lunar if i == 1 else heavy)
			var id := "perf_%d_%d" % [count, i]
			recs.append(id)
			if not gm.sync_contact_target(id, _record(id, d), Vector3(35.0 + 55.0 * i, 0.0, 0.0)):
				out["error"] = "target build failed"
				print("PAIRED_PROBE=" + JSON.stringify(out))
				quit(1)
				return
		var builds0 := int(gm.contact_build_count)
		var median := await _measure_frames(1200)
		var builds_during := int(gm.contact_build_count) - builds0
		out["targets_%d" % count] = {"median_ms": snappedf(median, 0.0001), "builds_during": builds_during}
		for id in recs:
			gm.remove_contact_target(str(id))
		await process_frame
		await physics_frame
	print("PAIRED_PROBE=" + JSON.stringify(out))
	quit(0)
