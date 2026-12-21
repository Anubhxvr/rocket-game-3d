extends SceneTree
## Round 41: real target contact bodies, measured shape error, gate counts,
## tunnelling, port-only docking and steady headless frame cost.

const ContactBody = preload("res://scripts/craft_contact_body.gd")
const ContactProxy = preload("res://scripts/craft_contact_proxy.gd")
const Docking = preload("res://scripts/docking.gd")
const Design = preload("res://scripts/rocket_design.gd")
const GameManagerScript = preload("res://scripts/game_manager.gd")
const FlightControllerScript = preload("res://scripts/flight_controller.gd")

var checks: int = 0
var failures: Array[String] = []
var report: Dictionary = {}
var gm = null
var host: Node3D = null
var active: RigidBody3D = null


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		print("FAIL: " + msg)
	return ok


func _design_by_name(name: String):
	for d in Design.presets():
		if str(d.design_name) == name:
			return d
	return null


func _record(id: String, design) -> Dictionary:
	return {"id": id, "name": id, "design": design.to_dict()}


func _body_for(id: String) -> RigidBody3D:
	if not gm.contact_targets.has(id):
		return null
	var body = (gm.contact_targets[id] as Dictionary).get("body", null)
	if body == null or not is_instance_valid(body):
		return null
	return body as RigidBody3D


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _setup_gm() -> void:
	host = Node3D.new()
	host.name = "R41Host"
	root.add_child(host)
	active = FlightControllerScript.new()
	active.name = "R41Active"
	active.freeze = true
	active.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	active.collision_layer = 2
	active.collision_mask = 0
	host.add_child(active)
	gm = GameManagerScript.new()
	gm.name = "R41GameManager"
	host.add_child(gm)
	gm.set_physics_process(false)
	gm.process_mode = Node.PROCESS_MODE_DISABLED
	gm.world_node = host
	gm.stack_scene = load("res://scenes/rocket_stack.tscn")
	gm.selected_vehicle = active
	# This isolated harness has no boot flow; stop the deferred boot restore.
	gm.fleet_restore_done = true


func _section_shape_accuracy() -> void:
	var names := ["Coastal Standard", "Lunar Scout", "Interplanetary Heavy"]
	var rows: Array = []
	active.global_transform = Transform3D(Basis.from_euler(Vector3(0.17, 0.43, -0.11)), Vector3(12.0, -8.0, 31.0))
	for name in names:
		var design = _design_by_name(name)
		for dist in [20.0, 250.0]:
			var id := "shape_%s_%d" % [str(name).replace(" ", "_"), int(dist)]
			var offset: Vector3 = active.global_transform.basis.x.normalized() * float(dist)
			check(gm.sync_contact_target(id, _record(id, design), offset), "%s at %d m: target built" % [name, int(dist)])
			var body := _body_for(id)
			if body == null:
				continue
			await physics_frame
			var expected := active.global_transform * Transform3D(Basis.IDENTITY, offset)
			var pose_pos_err := body.global_position.distance_to(expected.origin)
			var pose_basis_err := 0.0
			for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
				pose_basis_err = maxf(pose_basis_err, (body.global_transform.basis * axis).distance_to(expected.basis * axis))
			check(pose_pos_err < 0.001 and pose_basis_err < 0.001, "%s at %d m: body pose equals drawn pose (%.6f m, %.6f)" % [name, int(dist), pose_pos_err, pose_basis_err])
			var measured: Array = ContactBody.measure_sections(body)
			check(measured.size() >= 6, "%s at %d m: sections and fins have colliders (%d)" % [name, int(dist), measured.size()])
			var worst := 0.0
			var kinds: Array = []
			for raw in measured:
				var m: Dictionary = raw
				worst = maxf(worst, float(m.error_m))
				kinds.append("%s:%s" % [str(m.name), str(m.kind)])
				check(bool(m.pass), "%s at %d m: %s %s error %.5f <= %.5f" % [name, int(dist), str(m.name), str(m.kind), float(m.error_m), float(m.tolerance_m)])
				print("R41_SHAPE preset=%s distance_m=%d section=%s collider=%s error_m=%.5f tolerance_m=%.5f radius_m=%.3f" % [name, int(dist), str(m.name), str(m.kind), float(m.error_m), float(m.tolerance_m), float(m.radius)])
			rows.append({"preset": name, "distance_m": dist, "pose_position_error_m": pose_pos_err, "pose_basis_error": pose_basis_err, "max_section_error_m": worst, "sections": measured, "collider_types": kinds})
			gm.remove_contact_target(id)
			await process_frame
	report["shape_accuracy"] = rows


func _gate_counts() -> void:
	active.global_transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var coastal = _design_by_name("Coastal Standard")
	var lunar = _design_by_name("Lunar Scout")
	var heavy = _design_by_name("Interplanetary Heavy")
	var rec_a := _record("gate_a", coastal)
	var rec_b := _record("gate_b", lunar)
	var rec_c := _record("gate_c", heavy)
	var rec_d := _record("gate_d", coastal)
	var rows: Dictionary = {}

	var b0 := int(gm.contact_build_count)
	var f0 := int(gm.contact_free_count)
	check(gm.sync_contact_target("gate_a", rec_a, Vector3(40, 0, 0)), "gate entry builds target a")
	var body_a := _body_for("gate_a")
	var entry_builds := int(gm.contact_build_count) - b0
	check(entry_builds == 1, "entry builds exactly 1 body, got %d" % entry_builds)
	var b_in := int(gm.contact_build_count)
	await _frames(45)
	var in_range_builds := int(gm.contact_build_count) - b_in
	check(in_range_builds == 0, "in-range physics frames build 0 bodies, got %d" % in_range_builds)
	check(body_a != null and is_instance_valid(body_a) and gm.contact_targets.has("gate_a"), "target a stays the same live body while in range")
	if body_a != null:
		active.global_position = Vector3(7.0, -3.0, 11.0)
		await _frames(2)
		var want_pose := active.global_transform * Transform3D(Basis.IDENTITY, Vector3(40, 0, 0))
		check(body_a.global_position.distance_to(want_pose.origin) < 0.001, "in-range target follows active movement with no sync call")
	rows["enter"] = {"builds": entry_builds, "shapes": int(body_a.get_meta("contact_shape_count", 0)) if body_a != null else 0, "physics_frames": 45, "builds_in_range": in_range_builds}

	check(not gm.sync_contact_target("gate_a", rec_a, Vector3(260, 0, 0)), "exit past 250 m removes target a")
	await process_frame
	await physics_frame
	var freed_ok := body_a == null or not is_instance_valid(body_a) or not body_a.is_inside_tree()
	check(freed_ok, "exit frees target a body")
	check(not gm.contact_targets.has("gate_a"), "exit clears target a registry entry")
	check(host.find_child("ContactTarget_gate_a", true, false) == null, "exit leaves no stale target a node")
	var frees_on_exit := int(gm.contact_free_count) - f0
	check(frees_on_exit == 1, "exit frees exactly 1 body, got %d" % frees_on_exit)
	rows["exit"] = {"frees": frees_on_exit, "stale_nodes": 0}

	b0 = int(gm.contact_build_count)
	check(gm.sync_contact_target("gate_a", rec_a, Vector3(40, 0, 0)), "re-entry builds target a again")
	check(int(gm.contact_build_count) - b0 == 1, "re-entry builds exactly 1 new body")
	b_in = int(gm.contact_build_count)
	await _frames(20)
	check(int(gm.contact_build_count) - b_in == 0, "re-entry in-range builds 0 bodies")
	rows["reentry"] = {"builds": 1, "builds_in_range": 0}

	b0 = int(gm.contact_build_count)
	check(gm.sync_contact_target("gate_b", rec_b, Vector3(50, 0, 0)), "three targets: build b")
	check(gm.sync_contact_target("gate_c", rec_c, Vector3(100, 0, 0)), "three targets: build c")
	check(gm.sync_contact_target("gate_d", rec_d, Vector3(180, 0, 0)), "three targets: build d")
	check(int(gm.contact_build_count) - b0 == 3, "three entries build exactly 3 bodies")
	b_in = int(gm.contact_build_count)
	await _frames(30)
	check(int(gm.contact_build_count) - b_in == 0, "three targets in range build 0 bodies per frame")
	var before_exit_ids: Array = gm.contact_targets.keys()
	check(before_exit_ids.size() == 4, "four targets live together (a plus b,c,d)")
	check(not gm.sync_contact_target("gate_c", rec_c, Vector3(260, 0, 0)), "one target leaves the group")
	await process_frame
	check(gm.contact_targets.size() == 3 and not gm.contact_targets.has("gate_c"), "one exit removes only target c")
	check(host.find_child("ContactTarget_gate_c", true, false) == null, "target c leaves no stale collider")
	var live_ids: Array = []
	for k in gm.contact_targets.keys():
		var b := _body_for(str(k))
		if b != null:
			live_ids.append(str(b.get_meta("contact_id", "")))
	check(live_ids.size() == 3 and not live_ids.has("gate_c"), "remaining bodies are a,b,d only")
	rows["three_targets"] = {"entry_builds": 3, "physics_frames": 30, "builds_in_range": 0, "live_after_one_exit": live_ids}
	for id in ["gate_a", "gate_b", "gate_d"]:
		gm.remove_contact_target(id)
	await process_frame
	await physics_frame
	check(gm.contact_targets.is_empty(), "all targets removed after checks")
	check(host.find_child("ContactTarget_gate_a", true, false) == null and host.find_child("ContactTarget_gate_b", true, false) == null and host.find_child("ContactTarget_gate_d", true, false) == null, "no contact target body remains")
	rows["final_live"] = gm.contact_targets.size()
	report["gate_counts"] = rows


func _make_3m_tank() -> RigidBody3D:
	var tank := RigidBody3D.new()
	tank.name = "Tank3m"
	tank.freeze = true
	tank.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	tank.gravity_scale = 0.0
	tank.collision_layer = 1
	tank.collision_mask = 0
	var visuals := Node3D.new()
	visuals.name = "Visuals"
	tank.add_child(visuals)
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = "TankBody"
	var cm := CylinderMesh.new()
	cm.top_radius = 3.0
	cm.bottom_radius = 3.0
	cm.height = 60.0
	mesh_node.mesh = cm
	visuals.add_child(mesh_node)
	root.add_child(tank)
	var built: Array = ContactBody.apply_to(tank)
	if built.size() == 1 and (built[0] as CollisionShape3D).shape is CylinderShape3D:
		var cyl := (built[0] as CollisionShape3D).shape as CylinderShape3D
		check(absf(cyl.radius - 3.0) < 0.001 and absf(cyl.height - 60.0) < 0.001, "3 m tank collider is a 3 m x 60 m cylinder")
	else:
		check(false, "3 m tank collider is not a cylinder")
	return tank


func _collision_pass(tank: RigidBody3D, speed: float, side_z: float) -> Dictionary:
	var probe_radius := 0.5
	var start_x := -20.0 if speed <= 20.0 else -10.0
	var probe := RigidBody3D.new()
	probe.name = "Probe_%d" % int(speed)
	probe.mass = 1000.0
	probe.gravity_scale = 0.0
	probe.linear_damp = 0.0
	probe.angular_damp = 0.0
	probe.lock_rotation = true
	probe.continuous_cd = true
	probe.contact_monitor = true
	probe.max_contacts_reported = 8
	probe.collision_layer = 1
	probe.collision_mask = 1
	var ps := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = probe_radius
	ps.shape = sphere
	probe.add_child(ps)
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.0
	mat.friction = 0.0
	probe.physics_material_override = mat
	root.add_child(probe)
	probe.global_position = Vector3(start_x, 0.0, side_z)
	probe.linear_velocity = Vector3(speed, 0.0, 0.0)
	var hits := [0]
	probe.body_entered.connect(func(_b): hits[0] += 1)
	var min_gap := INF
	var stop_gap := INF
	var stopped := false
	var max_x := start_x
	var frames := 0
	for i in 180:
		await physics_frame
		frames += 1
		var pos := probe.global_position
		max_x = maxf(max_x, pos.x)
		var radial := sqrt(pos.x * pos.x + pos.z * pos.z)
		var gap := radial - (3.0 + probe_radius)
		min_gap = minf(min_gap, gap)
		if absf(pos.x) < 4.0:
			if not stopped and probe.linear_velocity.x < 0.2:
				stopped = true
				stop_gap = gap
			if stopped:
				stop_gap = minf(stop_gap, gap)
		if frames > 12 and stopped and absf(probe.linear_velocity.x) < 0.05:
			break
	var out := {
		"speed_mps": speed, "side_z_m": side_z, "contact_count": int(hits[0]),
		"min_surface_gap_m": min_gap, "stop_surface_gap_m": stop_gap,
		"stopped": stopped, "frames": frames, "max_x_m": max_x,
		"tank_radius_m": 3.0, "probe_radius_m": probe_radius,
		"penetration_m": maxf(0.0, -min_gap),
	}
	probe.queue_free()
	await physics_frame
	return out


func _collision_checks() -> void:
	var tank := _make_3m_tank()
	var rows: Array = []
	for speed in [20.0, 100.0]:
		var r: Dictionary = await _collision_pass(tank, speed, 0.0)
		rows.append(r)
		check(int(r.contact_count) > 0 and bool(r.stopped), "%d m/s closing pass contacts and stops" % int(speed))
		check(absf(float(r.stop_surface_gap_m)) <= 0.10, "%d m/s stops at the real tank surface: gap %.4f m" % [int(speed), float(r.stop_surface_gap_m)])
		check(float(r.penetration_m) <= 0.10, "%d m/s does not pass through or sink into the tank: %.4f m" % [int(speed), float(r.penetration_m)])
		print("R41_COLLISION speed_mps=%d contacts=%d stop_gap_m=%.4f min_gap_m=%.4f penetration_m=%.4f stopped=%s frames=%d" % [int(speed), int(r.contact_count), float(r.stop_surface_gap_m), float(r.min_surface_gap_m), float(r.penetration_m), str(r.stopped), int(r.frames)])
	var miss: Dictionary = await _collision_pass(tank, 20.0, 6.0)
	rows.append(miss)
	check(int(miss.contact_count) == 0, "6 m side miss has zero contacts, got %d" % int(miss.contact_count))
	check(float(miss.max_x_m) > 5.0, "6 m side miss passes the tank")
	print("R41_MISS side_z_m=6 contacts=%d passed_x_m=%.2f min_gap_m=%.3f" % [int(miss.contact_count), float(miss.max_x_m), float(miss.min_surface_gap_m)])
	tank.queue_free()
	await physics_frame
	report["collision"] = rows


func _docking_checks() -> void:
	check(Docking.CAPTURE_SPEED == 0.2 and Docking.CAPTURE_LATERAL == 0.15 and Docking.CAPTURE_AXIS_DEG == 5.0, "capture numbers stay 0.2 m/s, 0.15 m and 5 deg")
	var coastal = _design_by_name("Coastal Standard")
	active.global_transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	check(gm.sync_contact_target("port_a", _record("port_a", coastal), Vector3(40, 0, 0)), "port target built")
	var body := _body_for("port_a")
	await physics_frame
	var pose: Dictionary = ContactBody.port_face_pose(body) if body != null else {}
	check(not pose.is_empty(), "real nose port face pose exists")
	var tip: Vector3 = pose.get("position", Vector3.ZERO)
	var axis: Vector3 = pose.get("axis", Vector3.ZERO)
	check(absf((body.global_transform * Vector3(0, 0, 0)).distance_to(body.global_position)) < 0.001, "port target body is in world space")
	check(axis.length() > 0.99, "port face axis is unit length")
	var ok: Dictionary = Docking.contact_outcome("port", "port", 0.05, 0.02, 1.0)
	var side: Dictionary = Docking.contact_outcome("hull", "port", 0.05, 0.02, 1.0)
	var tank_side: Dictionary = Docking.contact_outcome("tank_side", "port", 0.0, 0.0, 0.0)
	var too_fast: Dictionary = Docking.contact_outcome("port", "port", 0.21, 0.0, 0.0)
	check(bool(ok.capture) and not bool(ok.collision), "port faces meeting inside the existing rule capture")
	check(not bool(side.capture) and bool(side.collision), "hull touch with passing numbers is a collision, not capture")
	check(not bool(tank_side.capture) and bool(tank_side.collision), "tank side touch at zero speed is a collision, not capture")
	check(not bool(too_fast.capture) and bool(too_fast.collision), "port touch above capture speed is a collision, not capture")
	gm.remove_contact_target("port_a")
	await process_frame
	report["docking"] = {
		"capture_speed_mps": Docking.CAPTURE_SPEED, "capture_lateral_m": Docking.CAPTURE_LATERAL, "capture_axis_deg": Docking.CAPTURE_AXIS_DEG,
		"port_face_position": [tip.x, tip.y, tip.z], "port_face_axis": [axis.x, axis.y, axis.z], "port_radius_m": float(pose.get("radius", 0.0)),
		"port_in_rule": ok, "hull_touch": side, "tank_side_touch": tank_side, "port_too_fast": too_fast,
	}


func _measure_frames(frames: int) -> Dictionary:
	for i in 60:
		await physics_frame
	var samples: Array = []
	for i in frames:
		var t0 := Time.get_ticks_usec()
		await physics_frame
		samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	samples.sort()
	var total := 0.0
	for v in samples:
		total += v
	return {
		"frames": frames, "mean_ms": snappedf(total / float(frames), 0.0001),
		"median_ms": snappedf(float(samples[frames / 2]), 0.0001),
		"p95_ms": snappedf(float(samples[int(float(frames) * 0.95)]), 0.0001),
	}


const PAIR_BASE_COMMIT := "309e5d880680de216a184b1d6402a8d398b37eca"
const PAIR_TRIALS := 5
const PAIR_LIMIT_PERCENT := 5.0
const PAIR_PROBE := "tools/round41_perf_probe.gd"


func _run_output(exe: String, args: Array) -> Dictionary:
	var out: Array = []
	var code: int = OS.execute(exe, args, out, true)
	var text := ""
	for s in out:
		text += str(s)
	return {"code": code, "text": text}


func _probe_json(text: String) -> Dictionary:
	var parsed: Dictionary = {}
	for line in text.split("\n"):
		if line.begins_with("PAIRED_PROBE="):
			var v = JSON.parse_string(line.substr(13))
			if v is Dictionary:
				parsed = v
	return parsed


func _run_perf_pair(wt: String, proj: String, home_base: String, home_cur: String, tag: String) -> Dictionary:
	var exe := OS.get_executable_path()
	var log_b: String = "/tmp/r43_r41_pair_%s_b.log" % tag
	var log_c: String = "/tmp/r43_r41_pair_%s_c.log" % tag
	var base_cmd: String = "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home_base, exe, wt, PAIR_PROBE, log_b]
	var cur_cmd: String = "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home_cur, exe, proj, PAIR_PROBE, log_c]
	# Start base and current probes at the same time so both see the same machine load.
	var cmd: String = base_cmd + " & p1=$!; " + cur_cmd + " & p2=$!; wait $p1; c1=$?; wait $p2; c2=$?; echo $c1:$c2"
	var out: Array = []
	OS.execute("bash", ["-c", cmd], out, true)
	var rb: Dictionary = _probe_json(FileAccess.get_file_as_string(log_b))
	var rc: Dictionary = _probe_json(FileAccess.get_file_as_string(log_c))
	return {"base": rb, "current": rc, "codes": str(out).strip_edges()}


func _performance_checks() -> void:
	var proj: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	var wt: String = "/tmp/r43_r41_wt_%d" % OS.get_process_id()
	var out: Dictionary = {"base_commit": PAIR_BASE_COMMIT, "trials": PAIR_TRIALS, "limit_percent": PAIR_LIMIT_PERCENT, "pairs": []}
	if DirAccess.dir_exists_absolute(wt):
		_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	var add: Dictionary = _run_output("git", ["-C", proj, "worktree", "add", "--detach", wt, PAIR_BASE_COMMIT])
	check(int(add.get("code", 1)) == 0, "paired base worktree added at %s: %s" % [PAIR_BASE_COMMIT, str(add.get("text", "")).right(300)])
	if int(add.get("code", 1)) != 0:
		report["performance"] = out
		return
	var src_text: String = FileAccess.get_file_as_string("res://" + PAIR_PROBE)
	DirAccess.make_dir_recursive_absolute(wt + "/tools")
	var fbase := FileAccess.open(wt + "/" + PAIR_PROBE, FileAccess.WRITE)
	if fbase != null:
		fbase.store_string(src_text)
		fbase.close()
	var imp: Dictionary = _run_output(OS.get_executable_path(), ["--headless", "--path", wt, "--import"])
	check(int(imp.get("code", 1)) == 0, "paired base worktree import ok")
	var home_base: String = "/tmp/r43_r41_home_base_%d" % OS.get_process_id()
	var home_cur: String = "/tmp/r43_r41_home_cur_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(home_base)
	DirAccess.make_dir_recursive_absolute(home_cur)
	var base_one: Array = []
	var cur_one: Array = []
	var base_three: Array = []
	var cur_three: Array = []
	var builds_ok := true
	for trial in PAIR_TRIALS:
		await process_frame
		var pair: Dictionary = _run_perf_pair(wt, proj, home_base, home_cur, "%d_%d" % [OS.get_process_id(), trial + 1])
		var rb: Dictionary = pair.get("base", {})
		var rc: Dictionary = pair.get("current", {})
		var b1 := float((rb.get("targets_1", {}) as Dictionary).get("median_ms", 0.0))
		var c1 := float((rc.get("targets_1", {}) as Dictionary).get("median_ms", 0.0))
		var b3 := float((rb.get("targets_3", {}) as Dictionary).get("median_ms", 0.0))
		var c3 := float((rc.get("targets_3", {}) as Dictionary).get("median_ms", 0.0))
		if b1 <= 0.0 or c1 <= 0.0 or b3 <= 0.0 or c3 <= 0.0:
			check(false, "paired trial %d returned numbers: base=%s current=%s" % [trial + 1, str(rb), str(rc)])
		if int((rc.get("targets_1", {}) as Dictionary).get("builds_during", 1)) != 0 or int((rc.get("targets_3", {}) as Dictionary).get("builds_during", 1)) != 0:
			builds_ok = false
		base_one.append(b1)
		cur_one.append(c1)
		base_three.append(b3)
		cur_three.append(c3)
		(out["pairs"] as Array).append({"trial": trial + 1, "base_one_ms": b1, "current_one_ms": c1, "base_three_ms": b3, "current_three_ms": c3})
		print("R41_PERF_PAIR trial=%d one_base=%.4f one_current=%.4f three_base=%.4f three_current=%.4f" % [trial + 1, b1, c1, b3, c3])
	check(builds_ok, "perf builds per 1200 physics frames is 0")
	base_one.sort()
	cur_one.sort()
	base_three.sort()
	cur_three.sort()
	var bo: float = float(base_one[PAIR_TRIALS / 2])
	var co: float = float(cur_one[PAIR_TRIALS / 2])
	var bt: float = float(base_three[PAIR_TRIALS / 2])
	var ct: float = float(cur_three[PAIR_TRIALS / 2])
	var ph_one: float = float((cur_one[PAIR_TRIALS / 2] - base_one[PAIR_TRIALS / 2]) / maxf(0.0001, base_one[PAIR_TRIALS / 2]) * 100.0)
	var ph_three: float = float((cur_three[PAIR_TRIALS / 2] - base_three[PAIR_TRIALS / 2]) / maxf(0.0001, base_three[PAIR_TRIALS / 2]) * 100.0)
	out["base_one_median_ms"] = snappedf(bo, 0.0001)
	out["current_one_median_ms"] = snappedf(co, 0.0001)
	out["one_change_percent"] = snappedf(ph_one, 0.01)
	out["base_three_median_ms"] = snappedf(bt, 0.0001)
	out["current_three_median_ms"] = snappedf(ct, 0.0001)
	out["three_change_percent"] = snappedf(ph_three, 0.01)
	check(ph_one <= PAIR_LIMIT_PERCENT, "paired one-target median regression <= 5 percent: %.2f%%" % ph_one)
	check(ph_three <= PAIR_LIMIT_PERCENT, "paired three-target median regression <= 5 percent: %.2f%%" % ph_three)
	print("R41_PERF_MEDIAN one_base=%.4f one_current=%.4f one_change=%.2f%% three_base=%.4f three_current=%.4f three_change=%.2f%%" % [bo, co, ph_one, bt, ct, ph_three])
	report["performance"] = out
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	_run_output("git", ["-C", proj, "worktree", "prune"])


func run() -> void:
	_setup_gm()
	await process_frame
	await _section_shape_accuracy()
	await _gate_counts()
	await _collision_checks()
	await _docking_checks()
	await _performance_checks()
	report["checks"] = checks
	report["failures"] = failures
	var f := FileAccess.open("res://docs/round41_measured.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("R41_REPORT=" + JSON.stringify(report))
	print("ROUND41_CONTACT_SHAPE_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
