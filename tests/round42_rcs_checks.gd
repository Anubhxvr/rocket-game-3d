extends SceneTree
## Round 42: hand-flight RCS translation, shared fuel meter, fine mode, HUD row,
## touch/keyboard/gamepad controls, old-save load and before/after frame cost.

const SaveStore = preload("res://scripts/save_store.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const Motion = preload("res://scripts/motion.gd")
const Profile = preload("res://scripts/profile.gd")
const Design = preload("res://scripts/rocket_design.gd")
const Flight = preload("res://scripts/flight_controller.gd")
const CraftStore = preload("res://scripts/craft_store.gd")

const DT := 1.0 / 60.0
const TOL_ATT := 0.001
const TOL_SPEED := 0.01
const RCS_MODE_ACTION := "toggle_translation_mode"

var checks: int = 0
var failures: Array[String] = []
var report: Dictionary = {}
var before: Dictionary = {}
var _probe_x: float = 0.0
var _main: Node = null
var _gm = null
var _hud = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		print("FAIL: " + msg)
	return ok

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _rect_arr(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.01), snappedf(r.position.y, 0.01), snappedf(r.size.x, 0.01), snappedf(r.size.y, 0.01)]

func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.01 and a.end.x > b.position.x + 0.01 and a.position.y < b.end.y - 0.01 and a.end.y > b.position.y + 0.01

func _make_probe(label: String, prop: float = 350000.0):
	var c = Flight.new()
	c.name = label
	c.vehicle_name = "Probe"
	c.propellant_mass = prop
	c.max_propellant = 350000.0
	root.add_child(c)
	c.set_process(false)
	c.collision_layer = 0
	c.collision_mask = 0
	c.continuous_cd = false
	_probe_x += 2000.0
	c.global_position = Vector3(_probe_x, 200000.0, 0.0)
	c.linear_velocity = Vector3.ZERO
	c.angular_velocity = Vector3.ZERO
	c.is_autopilot = false
	c.is_manual_attitude_assist = false
	c.cmd_pitch = 0.0
	c.cmd_yaw = 0.0
	c.cmd_roll = 0.0
	c.cmd_translation = Vector3.ZERO
	c.rcs_fine_mode = false
	c.rcs_translation_mode = true
	return c

func _drop(node) -> void:
	if node != null and is_instance_valid(node):
		node.queue_free()
	await process_frame

func _measure_axis_push(axis: Vector3, sign: float, fine: bool) -> Dictionary:
	var coast = _make_probe("CoastPush")
	var burn = _make_probe("BurnPush")
	await _frames(2)
	burn.cmd_translation = axis * sign
	burn.rcs_fine_mode = fine
	var prop0: float = float(burn.propellant_mass)
	var mass0: float = float(burn.mass)
	await _frames(60)
	burn.set_physics_process(false)
	coast.set_physics_process(false)
	await physics_frame
	var dv_local: Vector3 = burn.global_transform.basis.transposed() * (burn.linear_velocity - coast.linear_velocity)
	var rate_delta: Vector3 = burn.angular_velocity - coast.angular_velocity
	var out := {
		"axis": [axis.x, axis.y, axis.z], "sign": sign, "fine": fine,
		"accel_mps2": snappedf(dv_local.dot(axis), 0.000001),
		"accel_vector_mps2": [snappedf(dv_local.x, 0.000001), snappedf(dv_local.y, 0.000001), snappedf(dv_local.z, 0.000001)],
		"rate_change_radps": snappedf(rate_delta.length(), 0.000001),
		"fuel_kg": snappedf(prop0 - float(burn.propellant_mass), 0.0001),
		"mass0_kg": mass0,
	}
	await _drop(burn)
	await _drop(coast)
	return out

func _measure_axis_turn(axis: String, fine: bool) -> Dictionary:
	var coast = _make_probe("CoastTurn")
	var burn = _make_probe("BurnTurn")
	await _frames(2)
	if axis == "pitch":
		burn.cmd_pitch = 1.0
	elif axis == "yaw":
		burn.cmd_yaw = 1.0
	else:
		burn.cmd_roll = 1.0
	burn.rcs_fine_mode = fine
	var prop0: float = float(burn.propellant_mass)
	await _frames(60)
	burn.set_physics_process(false)
	coast.set_physics_process(false)
	await physics_frame
	var rate_delta: Vector3 = burn.angular_velocity - coast.angular_velocity
	var speed_delta: Vector3 = burn.linear_velocity - coast.linear_velocity
	var out := {
		"axis": axis, "fine": fine,
		"rate_gain_radps": snappedf(rate_delta.length(), 0.000001),
		"rate_vector_radps": [snappedf(rate_delta.x, 0.000001), snappedf(rate_delta.y, 0.000001), snappedf(rate_delta.z, 0.000001)],
		"speed_change_mps": snappedf(speed_delta.length(), 0.000001),
		"fuel_kg": snappedf(prop0 - float(burn.propellant_mass), 0.0001),
	}
	await _drop(burn)
	await _drop(coast)
	return out

func _section_physics() -> void:
	var full: Array = []
	var fine: Array = []
	var axes := [
		["right", Vector3.RIGHT], ["left", Vector3.LEFT],
		["fore", Vector3.UP], ["aft", Vector3.DOWN],
		["up", Vector3.BACK], ["down", Vector3.FORWARD],
	]
	var budget: float = float(Flight.new().get("rcs_translation_accel"))
	var fine_scale: float = float(Flight.new().get("rcs_fine_scale"))
	for item in axes:
		var r: Dictionary = await _measure_axis_push(item[1], 1.0, false)
		r["name"] = item[0]
		full.append(r)
		check(absf(float(r.accel_mps2) - budget) <= 0.001, "full push %s accel %.4f != budget %.4f" % [item[0], float(r.accel_mps2), budget])
		check(float(r.rate_change_radps) <= TOL_ATT, "full push %s changed attitude rate %.6f" % [item[0], float(r.rate_change_radps)])
		var f: Dictionary = await _measure_axis_push(item[1], 1.0, true)
		f["name"] = item[0]
		fine.append(f)
		check(absf(float(f.accel_mps2) - budget * fine_scale) <= 0.0005, "fine push %s accel %.4f != %.4f" % [item[0], float(f.accel_mps2), budget * fine_scale])
		check(float(f.rate_change_radps) <= TOL_ATT, "fine push %s changed attitude rate %.6f" % [item[0], float(f.rate_change_radps)])
		check(float(f.fuel_kg) >= 2.5 and float(f.fuel_kg) <= 3.5, "fine push %s fuel %.3f kg not near 3 kg/s" % [item[0], float(f.fuel_kg)])
		print("R42_PUSH name=%s fine=%s accel=%.6f budget=%.6f rate_change=%.6f fuel_kg=%.4f" % [item[0], "false", float(r.accel_mps2), budget, float(r.rate_change_radps), float(r.fuel_kg)])
		print("R42_PUSH name=%s fine=true accel=%.6f budget=%.6f rate_change=%.6f fuel_kg=%.4f" % [item[0], float(f.accel_mps2), budget * fine_scale, float(f.rate_change_radps), float(f.fuel_kg)])

	var turns_full: Array = []
	var turns_fine: Array = []
	for ax in ["pitch", "yaw", "roll"]:
		var t: Dictionary = await _measure_axis_turn(ax, false)
		turns_full.append(t)
		check(float(t.speed_change_mps) <= TOL_SPEED, "full turn %s changed speed %.6f m/s" % [ax, float(t.speed_change_mps)])
		check(float(t.rate_gain_radps) > 0.001, "full turn %s gave no rate" % ax)
		var tf: Dictionary = await _measure_axis_turn(ax, true)
		turns_fine.append(tf)
		check(float(tf.speed_change_mps) <= TOL_SPEED, "fine turn %s changed speed %.6f m/s" % [ax, float(tf.speed_change_mps)])
		var ratio: float = float(tf.rate_gain_radps) / maxf(float(t.rate_gain_radps), 0.000001)
		check(absf(ratio - fine_scale) <= 0.01, "fine turn %s ratio %.4f != 0.20" % [ax, ratio])
		var turn_full_fuel: float = 15.0 if ax != "roll" else 7.5
		check(absf(float(t.fuel_kg) - turn_full_fuel) <= 0.2, "full turn %s fuel %.3f kg != %.2f" % [ax, float(t.fuel_kg), turn_full_fuel])
		check(absf(float(tf.fuel_kg) - turn_full_fuel * fine_scale) <= 0.2, "fine turn %s fuel %.3f kg != %.2f" % [ax, float(tf.fuel_kg), turn_full_fuel * fine_scale])
		print("R42_TURN axis=%s fine=false rate_gain=%.6f speed_change=%.6f fuel_kg=%.4f" % [ax, float(t.rate_gain_radps), float(t.speed_change_mps), float(t.fuel_kg)])
		print("R42_TURN axis=%s fine=true rate_gain=%.6f speed_change=%.6f fine_ratio=%.4f fuel_kg=%.4f" % [ax, float(tf.rate_gain_radps), float(tf.speed_change_mps), ratio, float(tf.fuel_kg)])

	# Fuel per impulse against the budget for full fore translation.
	var r0: Dictionary = full[2]
	var expected_fuel_per_ns: float = 15.0 / (float(r0.mass0_kg) * budget)
	var measured_fuel_per_ns: float = float(r0.fuel_kg) / (float(r0.mass0_kg) * float(r0.accel_mps2))
	check(absf(measured_fuel_per_ns - expected_fuel_per_ns) / expected_fuel_per_ns <= 0.01, "fuel per impulse %.9f != %.9f" % [measured_fuel_per_ns, expected_fuel_per_ns])
	print("R42_FUEL_PER_IMPULSE full=%.9f budget=%.9f kg_per_Ns fuel_kg=%.4f impulse_Ns=%.1f" % [measured_fuel_per_ns, expected_fuel_per_ns, float(r0.fuel_kg), float(r0.mass0_kg) * float(r0.accel_mps2)])

	# Last partial step: 0.125 kg remains, full fore demand wants 0.25 kg in one step.
	var last = _make_probe("LastStep", 0.125)
	last.set_physics_process(false)
	last.freeze = true
	last.cmd_translation = Vector3.UP
	last._apply_actuators(DT)
	var delivered1: float = float(last.rcs_translation_applied.y)
	var left1: float = float(last.propellant_mass)
	var share1: float = float(last.rcs_translation_share)
	last._apply_actuators(DT)
	var delivered2: float = float(last.rcs_translation_applied.y)
	var left2: float = float(last.propellant_mass)
	check(absf(delivered1 - 0.25) <= 0.001, "partial step accel %.4f != half of 0.50" % delivered1)
	check(absf(left1) <= 0.000001, "partial step left %.6f kg, not 0" % left1)
	check(absf(share1 - 0.5) <= 0.001, "partial step share %.4f != 0.5" % share1)
	check(delivered2 == 0.0 and left2 == 0.0, "empty next step delivered %.4f with %.6f kg" % [delivered2, left2])
	print("R42_PARTIAL_STEP fuel_before_kg=0.125 full_step_fuel_kg=0.250 delivered_accel_mps2=%.6f budget_mps2=%.4f share=%.4f fuel_left_kg=%.6f next_delivered_mps2=%.6f next_fuel_left_kg=%.6f" % [delivered1, float(last.get("rcs_translation_accel")), share1, left1, delivered2, left2])
	await _drop(last)

	# Orbit run to empty: 0.02 kg, full fore demand held.
	var coast = _make_probe("EmptyCoast", 0.02)
	var dry = _make_probe("EmptyBurn", 0.02)
	dry.cmd_translation = Vector3.UP
	await _frames(10)
	var rel10: Vector3 = dry.linear_velocity - coast.linear_velocity
	await _frames(50)
	var rel60: Vector3 = dry.linear_velocity - coast.linear_velocity
	var prop_after: float = float(dry.propellant_mass)
	var accel_after: float = float(dry.rcs_translation_applied.length())
	var next_velocity: Vector3 = dry.linear_velocity
	var coast_velocity0: Vector3 = coast.linear_velocity
	await _frames(30)
	var extra_speed: float = ((dry.linear_velocity - next_velocity) - (coast.linear_velocity - coast_velocity0)).length()
	check(prop_after == 0.0, "orbit empty run left fuel %.8f" % prop_after)
	check(accel_after == 0.0, "orbit empty run delivered accel %.6f" % accel_after)
	check(extra_speed <= TOL_SPEED, "orbit empty run still pushed %.6f m/s" % extra_speed)
	check(float(dry.rcs_fuel_used_step) == 0.0, "empty run burned fuel after empty")
	print("R42_ORBIT_EMPTY propellant_left_kg=%.6f delivered_accel_mps2=%.6f authority_after_empty_mps=%.6f relative_speed_at_10f=%.6f relative_speed_at_60f=%.6f" % [prop_after, accel_after, extra_speed, rel10.length(), rel60.length()])
	await _drop(dry)
	await _drop(coast)

	# SAS hold in fine mode: 1 s fine yaw, release, then 30 s (1800 steps).
	var hold = _make_probe("FineSas")
	hold.is_manual_attitude_assist = true
	hold.rcs_translation_mode = false
	hold.rcs_fine_mode = true
	hold.cmd_yaw = 1.0
	await _frames(60)
	hold.cmd_yaw = 0.0
	hold.cmd_translation = Vector3.ZERO
	hold.cmd_pitch = 0.0
	hold.cmd_roll = 0.0
	var q_release: Quaternion = hold.global_transform.basis.get_rotation_quaternion()
	var rate_release: float = hold.angular_velocity.length()
	var prop_release: float = float(hold.propellant_mass)
	await _frames(1800)
	var q_final: Quaternion = hold.global_transform.basis.get_rotation_quaternion()
	var drift_deg: float = rad_to_deg(q_release.angle_to(q_final))
	var final_rate: float = hold.angular_velocity.length()
	var hold_fuel: float = prop_release - float(hold.propellant_mass)
	check(final_rate <= 0.002, "fine SAS final rate %.6f rad/s" % final_rate)
	check(drift_deg <= 5.0, "fine SAS drift %.4f deg over 30 s" % drift_deg)
	check(hold_fuel >= 0.0, "fine SAS used negative fuel")
	print("R42_FINE_SAS rate_at_release_radps=%.6f drift_deg_over_30s=%.6f final_rate_radps=%.6f sas_fuel_kg=%.4f" % [rate_release, drift_deg, final_rate, hold_fuel])
	await _drop(hold)

	# No RCS command: propellant must not move.
	var idle = _make_probe("IdleNoRcs")
	var idle0: float = float(idle.propellant_mass)
	await _frames(60)
	check(float(idle.propellant_mass) == idle0, "no-command flight drained RCS: %.6f -> %.6f" % [idle0, float(idle.propellant_mass)])
	print("R42_IDLE_NO_RCS propellant_before_kg=%.4f after_kg=%.4f" % [idle0, float(idle.propellant_mass)])
	await _drop(idle)

	report["physics"] = {"budget_mps2": budget, "fine_scale": fine_scale, "full_push": full, "fine_push": fine, "full_turn": turns_full, "fine_turn": turns_fine, "att_tolerance_radps": TOL_ATT, "speed_tolerance_mps": TOL_SPEED, "fuel_per_ns": measured_fuel_per_ns, "fuel_per_ns_budget": expected_fuel_per_ns, "partial_step": {"fuel_before_kg": 0.125, "delivered_accel_mps2": delivered1, "fuel_left_kg": left1, "share": share1, "next_delivered": delivered2}, "orbit_empty": {"propellant_left_kg": prop_after, "delivered_accel_mps2": accel_after, "extra_speed_mps": extra_speed}, "fine_sas": {"drift_deg": drift_deg, "final_rate_radps": final_rate}}

func _no_rcs_mission_now() -> Dictionary:
	var c = Flight.new()
	c.name = "R42NoRcsMission"
	c.set_physics_process(false)
	c.set_process(false)
	c.vehicle_name = "Stack"
	root.add_child(c)
	c.target_throttle = 0.75
	c.engine_ignited = true
	for i in 900:
		c._update_fuel_and_mass(DT)
		c._apply_physics_forces(DT)
	var out := {
		"steps": 900, "mass_kg": snappedf(float(c.mass), 0.0001),
		"propellant_kg": snappedf(float(c.propellant_mass), 0.0001),
		"delta_v_mps": snappedf(float(c.specific_impulse) * 9.80665 * log(float(c.mass) / maxf(1.0, float(c.dry_mass))), 0.0001),
	}
	c.queue_free()
	return out

func _section_no_side_effects() -> void:
	var old: Dictionary = before.get("no_rcs_mission_before", {})
	var now: Dictionary = _no_rcs_mission_now()
	check(not old.is_empty(), "before no-RCS baseline missing")
	check(absf(float(now.mass_kg) - float(old.get("mass_kg", -1.0))) <= 0.0001, "no-RCS mass changed %.4f -> %.4f" % [float(old.get("mass_kg", -1.0)), float(now.mass_kg)])
	check(absf(float(now.propellant_kg) - float(old.get("propellant_kg", -1.0))) <= 0.0001, "no-RCS fuel changed %.4f -> %.4f" % [float(old.get("propellant_kg", -1.0)), float(now.propellant_kg)])
	check(absf(float(now.delta_v_mps) - float(old.get("delta_v_mps", -1.0))) <= 0.0001, "no-RCS delta-v changed %.4f -> %.4f" % [float(old.get("delta_v_mps", -1.0)), float(now.delta_v_mps)])
	print("R42_NO_RCS_OLD mass_kg=%.4f propellant_kg=%.4f delta_v_mps=%.4f" % [float(old.get("mass_kg", 0.0)), float(old.get("propellant_kg", 0.0)), float(old.get("delta_v_mps", 0.0))])
	print("R42_NO_RCS_NEW mass_kg=%.4f propellant_kg=%.4f delta_v_mps=%.4f" % [float(now.mass_kg), float(now.propellant_kg), float(now.delta_v_mps)])

	var old_dv: Dictionary = before.get("delta_v_before", {})
	var dv_now := {}
	for d in Design.presets():
		var name: String = str(d.design_name)
		var dv: float = snappedf(float(d.stack_delta_v()), 0.0001)
		dv_now[name] = dv
		if old_dv.has(name):
			check(absf(dv - float(old_dv[name])) <= 0.0001, "preset %s delta-v changed %.4f -> %.4f" % [name, float(old_dv[name]), dv])
	for name in ["Coastal Standard", "Lunar Scout", "Interplanetary Heavy"]:
		check(dv_now.has(name) and old_dv.has(name), "missing required preset preview " + name)
		print("R42_PRESET_DV name=%s old=%.4f new=%.4f" % [name, float(old_dv.get(name, 0.0)), float(dv_now.get(name, 0.0))])
	report["no_side_effects"] = {"no_rcs_old": old, "no_rcs_new": now, "preset_dv_old": old_dv, "preset_dv_new": dv_now}

func _set_size(vp: Vector2) -> void:
	root.content_scale_size = Vector2i(int(vp.x), int(vp.y))
	root.size = Vector2i(int(vp.x), int(vp.y))
	await _frames(3)

func _visible_target_rects(tc) -> Dictionary:
	var d := {}
	for c in tc.get_target_controls(false):
		d[str(c.name)] = _rect_arr((c as Control).get_global_rect())
	return d

func _overlap_count(rects: Dictionary) -> int:
	var keys: Array = rects.keys()
	var n := 0
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var a: Array = rects[keys[i]]
			var b: Array = rects[keys[j]]
			if _overlap(Rect2(a[0], a[1], a[2], a[3]), Rect2(b[0], b[1], b[2], b[3])):
				n += 1
	return n

func _binding_clashes(tc) -> Array:
	var new_actions := ["translate_fore", "translate_aft", "translate_left", "translate_right", "translate_up", "translate_down", "toggle_translation_mode", "toggle_fine_mode", "roll_left", "roll_right", "pitch_up", "pitch_down", "yaw_left", "yaw_right"]
	# Compare within the flight input map only. Godot's built-in UI actions all
	# carry key:0/mouse placeholders and are not flight bindings.
	var flight_actions := ["launch", "switch_vehicle", "cycle_camera", "toggle_autopilot", "toggle_engine", "throttle_up", "throttle_down", "pitch_up", "pitch_down", "yaw_left", "yaw_right", "roll_left", "roll_right", "cut_engine", "toggle_attitude_assist", "restart_mission", "pause_game", "translate_fore", "translate_aft", "translate_left", "translate_right", "translate_up", "translate_down", "toggle_translation_mode", "toggle_fine_mode"]
	var rows: Array = []
	var clashes: Array = []
	for action in flight_actions:
		if not InputMap.has_action(action):
			clashes.append("%s missing" % action)
			continue
		var act := str(action)
		for ev in InputMap.action_get_events(act):
			var desc := ""
			if ev is InputEventKey:
				desc = "key:%d" % int((ev as InputEventKey).physical_keycode)
			elif ev is InputEventJoypadMotion:
				desc = "axis:%d:%+.0f" % [int((ev as InputEventJoypadMotion).axis), (ev as InputEventJoypadMotion).axis_value]
			elif ev is InputEventJoypadButton:
				desc = "button:%d" % int((ev as InputEventJoypadButton).button_index)
			else:
				continue
			for other in flight_actions:
				if not InputMap.has_action(other):
					continue
				var oact := str(other)
				if oact == act:
					continue
				for oev in InputMap.action_get_events(oact):
					var odesc := ""
					if oev is InputEventKey:
						odesc = "key:%d" % int((oev as InputEventKey).physical_keycode)
					elif oev is InputEventJoypadMotion:
						odesc = "axis:%d:%+.0f" % [int((oev as InputEventJoypadMotion).axis), (oev as InputEventJoypadMotion).axis_value]
					elif oev is InputEventJoypadButton:
						odesc = "button:%d" % int((oev as InputEventJoypadButton).button_index)
					if desc == odesc:
						clashes.append("%s %s clashes %s" % [act, desc, oact])
			if act in new_actions:
				rows.append("%s=%s" % [act, desc])
	return [rows, clashes]

func _row_text(hud, needle: String) -> String:
	for t in hud.flight_hud.text_items:
		if str(t.get("text", "")).contains(needle):
			return str(t.get("text", ""))
	return ""

const PAIR_BASE_COMMIT := "309e5d880680de216a184b1d6402a8d398b37eca"
const PAIR_TRIALS := 5
const PAIR_LIMIT_PERCENT := 5.0
const PAIR_PROBE := "tools/round42_perf_probe.gd"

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
	var log_b: String = "/tmp/r43_r42_pair_%s_b.log" % tag
	var log_c: String = "/tmp/r43_r42_pair_%s_c.log" % tag
	var base_cmd: String = "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home_base, exe, wt, PAIR_PROBE, log_b]
	var cur_cmd: String = "env XDG_DATA_HOME=%s %s --headless --path %s --fixed-fps 60 --script res://%s > %s 2>&1" % [home_cur, exe, proj, PAIR_PROBE, log_c]
	# Start base and current probes at the same time so both see the same machine load.
	var cmd: String = base_cmd + " & p1=$!; " + cur_cmd + " & p2=$!; wait $p1; c1=$?; wait $p2; c2=$?; echo $c1:$c2"
	var out: Array = []
	OS.execute("bash", ["-c", cmd], out, true)
	var rb: Dictionary = _probe_json(FileAccess.get_file_as_string(log_b))
	var rc: Dictionary = _probe_json(FileAccess.get_file_as_string(log_c))
	return {"base": rb, "current": rc, "codes": str(out).strip_edges()}

func _paired_performance_checks() -> void:
	var proj: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	var wt: String = "/tmp/r43_r42_wt_%d" % OS.get_process_id()
	var out: Dictionary = {"base_commit": PAIR_BASE_COMMIT, "trials": PAIR_TRIALS, "limit_percent": PAIR_LIMIT_PERCENT, "pairs": []}
	if DirAccess.dir_exists_absolute(wt):
		_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	var add: Dictionary = _run_output("git", ["-C", proj, "worktree", "add", "--detach", wt, PAIR_BASE_COMMIT])
	check(int(add.get("code", 1)) == 0, "paired base worktree added at %s: %s" % [PAIR_BASE_COMMIT, str(add.get("text", "")).right(300)])
	if int(add.get("code", 1)) != 0:
		report["perf"] = out
		return
	var src_text: String = FileAccess.get_file_as_string("res://" + PAIR_PROBE)
	DirAccess.make_dir_recursive_absolute(wt + "/tools")
	var fbase := FileAccess.open(wt + "/" + PAIR_PROBE, FileAccess.WRITE)
	if fbase != null:
		fbase.store_string(src_text)
		fbase.close()
	var imp: Dictionary = _run_output(OS.get_executable_path(), ["--headless", "--path", wt, "--import"])
	check(int(imp.get("code", 1)) == 0, "paired base worktree import ok")
	var home_base: String = "/tmp/r43_r42_home_base_%d" % OS.get_process_id()
	var home_cur: String = "/tmp/r43_r42_home_cur_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(home_base)
	DirAccess.make_dir_recursive_absolute(home_cur)
	var base_ctrl: Array = []
	var cur_ctrl: Array = []
	var base_phys: Array = []
	var cur_phys: Array = []
	for trial in PAIR_TRIALS:
		await process_frame
		var pair: Dictionary = _run_perf_pair(wt, proj, home_base, home_cur, "%d_%d" % [OS.get_process_id(), trial + 1])
		var rb: Dictionary = pair.get("base", {})
		var rc: Dictionary = pair.get("current", {})
		var bc := float(rb.get("control_usec_min", 0.0))
		var cc := float(rc.get("control_usec_min", 0.0))
		var bp := float(rb.get("physics_ms_min", 0.0))
		var cp := float(rc.get("physics_ms_min", 0.0))
		if bc <= 0.0 or cc <= 0.0 or bp <= 0.0 or cp <= 0.0:
			check(false, "paired trial %d returned numbers: base=%s current=%s" % [trial + 1, str(rb), str(rc)])
		base_ctrl.append(bc)
		cur_ctrl.append(cc)
		base_phys.append(bp)
		cur_phys.append(cp)
		(out["pairs"] as Array).append({"trial": trial + 1, "base_control_us": bc, "current_control_us": cc, "base_physics_ms": bp, "current_physics_ms": cp})
		print("R42_PERF_PAIR trial=%d control_base_us=%.4f control_current_us=%.4f physics_base_ms=%.4f physics_current_ms=%.4f" % [trial + 1, bc, cc, bp, cp])
	base_ctrl.sort()
	cur_ctrl.sort()
	base_phys.sort()
	cur_phys.sort()
	var bcm: float = float(base_ctrl[PAIR_TRIALS / 2])
	var ccm: float = float(cur_ctrl[PAIR_TRIALS / 2])
	var bpm: float = float(base_phys[PAIR_TRIALS / 2])
	var cpm: float = float(cur_phys[PAIR_TRIALS / 2])
	var ctrl_change: float = (ccm - bcm) / maxf(bcm, 0.000001) * 100.0
	var phys_change: float = (cpm - bpm) / maxf(bpm, 0.000001) * 100.0
	check(ctrl_change <= PAIR_LIMIT_PERCENT, "paired control step regressed %.2f%%" % ctrl_change)
	check(phys_change <= PAIR_LIMIT_PERCENT, "paired physics step regressed %.2f%%" % phys_change)
	print("R42_PERF_MEDIAN control_base_us=%.4f control_current_us=%.4f control_change=%.2f%% physics_base_ms=%.4f physics_current_ms=%.4f physics_change=%.2f%%" % [bcm, ccm, ctrl_change, bpm, cpm, phys_change])
	out["control_base_us"] = snappedf(bcm, 0.001)
	out["control_current_us"] = snappedf(ccm, 0.001)
	out["control_change_percent"] = snappedf(ctrl_change, 0.01)
	out["physics_base_ms"] = snappedf(bpm, 0.0001)
	out["physics_current_ms"] = snappedf(cpm, 0.0001)
	out["physics_change_percent"] = snappedf(phys_change, 0.01)
	report["perf"] = out
	_run_output("git", ["-C", proj, "worktree", "remove", "--force", wt])
	_run_output("git", ["-C", proj, "worktree", "prune"])

func run() -> void:
	before = JSON.parse_string(FileAccess.get_file_as_string("res://docs/round42_before.json"))
	check(not before.is_empty(), "docs/round42_before.json missing")
	await _section_physics()
	_section_no_side_effects()

	# Full main scene for input map, controls, HUD.
	Entitlements.set_dev_full_game_unlocked(true)
	CraftStore.delete_all()
	SaveStore.delete_file()
	SaveStore.reset()
	Profile.reset_profile()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	Motion.set_reduced(false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _frames(4)
	_gm = _main.get_node("GameManager")
	_hud = _main.get_node("UI/HUD")
	_gm.start_mission()
	# Let the countdown finish so active HUD elements exist.
	for i in 320:
		await physics_frame
	await _frames(4)
	_hud._apply_layout()
	var tc = _hud.touch_controls
	tc.set_force_visible(true)
	await _frames(3)
	var bindings: Array = _binding_clashes(tc)
	var binding_rows: Array = bindings[0]
	var clashes: Array = bindings[1]
	check(clashes.is_empty(), "new input binding clashes: " + str(clashes))
	for row in binding_rows:
		print("R42_BINDING " + str(row))
	print("R42_BINDING_CLASHES count=%d rows=%s" % [clashes.size(), str(binding_rows)])
	report["bindings"] = {"rows": binding_rows, "clashes": clashes}

	# Manual flight hint fires once and is stored.
	var hint_before: bool = SettingsStore.has_seen_hint("rcs_translation")
	var vehicle = _gm.selected_vehicle
	tc.simulate_tap("BtnAutopilot", 0)
	await _frames(5)
	_hud.set_process(false)
	var toast_title: String = str(_hud.current_toast().get("title", ""))
	var queued_hint := false
	for q in _hud._toast_queue:
		if str((q as Dictionary).get("title", "")) == "MANUAL FLIGHT":
			queued_hint = true
	if toast_title == "MANUAL FLIGHT":
		queued_hint = true
	var hint_after: bool = SettingsStore.has_seen_hint("rcs_translation")
	check(not hint_before and hint_after, "manual hint was not stored on first manual entry")
	check(queued_hint, "manual hint toast was not shown or queued; current='%s'" % toast_title)
	check(str(_hud.active_hint) != "", "manual hint active text missing")
	print("R42_HINT before_seen=%s after_seen=%s current_toast='%s' queued_or_current=%s active='%s'" % [str(hint_before), str(hint_after), toast_title, str(queued_hint), str(_hud.active_hint)])
	report["hint"] = {"before_seen": hint_before, "after_seen": hint_after, "current_toast": toast_title, "queued_or_current": queued_hint, "active": str(_hud.active_hint)}

	# Simple mode: MOVE shows FORE/AFT; Advanced adds FINE and ROLL.
	check(tc.get_control("BtnMove") != null and tc.get_control("BtnMove").visible, "MOVE button hidden in Simple")
	check(not tc.get_control("BtnFine").visible and not tc.get_control("BtnRollLeft").visible, "Advanced RCS buttons visible in Simple")
	tc.simulate_tap("BtnMove", 0)
	await _frames(3)
	check(bool(vehicle.rcs_translation_mode), "MOVE did not turn on translation mode")
	check(tc.get_control("BtnFore").visible and tc.get_control("BtnAft").visible, "FORE/AFT not shown in Simple translate mode")
	tc.simulate_pad_drag(0, Vector2(0.8, -0.8))
	await _frames(2)
	check(Input.is_action_pressed("translate_fore") and Input.is_action_pressed("translate_right"), "translation pad did not press FORE/RIGHT")
	check(not Input.is_action_pressed("pitch_up") and not Input.is_action_pressed("yaw_right"), "translation pad also pressed rotation")
	tc.simulate_release_all()
	await _frames(2)
	check(not Input.is_action_pressed("translate_fore") and not Input.is_action_pressed("translate_right"), "translation pad actions stuck after release")
	_hud.set_hud_mode("pro")
	await _frames(3)
	check(tc.get_control("BtnFine").visible and tc.get_control("BtnRollLeft").visible and tc.get_control("BtnRollRight").visible, "Advanced did not show FINE/ROLL")
	tc.simulate_tap("BtnFine", 0)
	await _frames(2)
	check(bool(vehicle.rcs_fine_mode), "FINE did not turn on in Advanced")
	var fine_before: bool = bool(vehicle.rcs_fine_mode)
	tc.simulate_tap("BtnFine", 0)
	await _frames(2)
	check(not bool(vehicle.rcs_fine_mode), "FINE did not turn off")
	tc.simulate_tap("BtnFine", 0)
	await _frames(2)

	# Control rects at 844x390, 844x390 with safe insets, and 1280x720.
	var cfg_list := [
		{"id": "844x390", "vp": Vector2i(844, 390), "safe": Rect2()},
		{"id": "844x390_insets", "vp": Vector2i(844, 390), "safe": Rect2(60, 8, 724, 360)},
		{"id": "1280x720", "vp": Vector2i(1280, 720), "safe": Rect2()},
	]
	var controls_after := {}
	for cfg in cfg_list:
		await _set_size(cfg["vp"])
		tc.safe_area_override = cfg["safe"]
		await _frames(3)
		_hud._apply_layout()
		await _frames(2)
		var rects: Dictionary = _visible_target_rects(tc)
		var overlaps: int = _overlap_count(rects)
		var min_side := 999.0
		var safe: Rect2 = tc.last_safe_rect
		var outside := 0
		for k in rects.keys():
			var rr: Array = rects[k]
			min_side = minf(min_side, minf(float(rr[2]), float(rr[3])))
			var r2 := Rect2(rr[0], rr[1], rr[2], rr[3])
			if safe.size.x > 1.0 and (r2.position.x < safe.position.x - 0.6 or r2.position.y < safe.position.y - 0.6 or r2.end.x > safe.end.x + 0.6 or r2.end.y > safe.end.y + 0.6):
				outside += 1
		check(overlaps == 0, "%s has %d control overlaps" % [cfg["id"], overlaps])
		check(min_side >= 44.0, "%s has a target under 44 px: %.2f" % [cfg["id"], min_side])
		check(outside == 0, "%s has %d targets outside the safe area" % [cfg["id"], outside])
		controls_after[cfg["id"]] = {"rects": rects, "overlaps": overlaps, "min_side_px": snappedf(min_side, 0.01), "outside_safe": outside, "safe": _rect_arr(safe)}
		print("R42_CONTROLS %s overlap_count=%d min_side_px=%.2f outside_safe=%d count=%d" % [cfg["id"], overlaps, min_side, outside, rects.size()])
		for k in rects.keys():
			print("R42_RECT %s %s=[%.2f,%.2f,%.2f,%.2f]" % [cfg["id"], k, float(rects[k][0]), float(rects[k][1]), float(rects[k][2]), float(rects[k][3])])
	report["controls_before"] = before.get("controls_before", {})
	report["controls_after"] = controls_after
	tc.safe_area_override = Rect2()
	await _set_size(Vector2(844, 390))
	await _frames(3)

	# HUD at 844x390: existing rects same, new row independent and inside height.
	_hud.set_hud_mode("simple")
	vehicle.rcs_translation_mode = false
	vehicle.rcs_fine_mode = false
	_hud._apply_layout()
	_hud.flight_hud.queue_redraw()
	await _frames(3)
	var fh = _hud.flight_hud
	var hud_after := {"zones": {}, "text_rects": []}
	for k in fh.zones.keys():
		if fh.zones[k] is Rect2:
			hud_after["zones"][str(k)] = _rect_arr(fh.zones[k])
	for t in fh.text_items:
		hud_after["text_rects"].append({"text": str(t.get("text", "")), "rect": _rect_arr(t.get("rect", Rect2()))})
	var old_zones: Dictionary = before.get("hud_before", {}).get("zones", {})
	# Round 44 moved HUD cards and top controls into the safe rect with 8 px gaps.
	var r44_zones := {
		"advanced": [44.0, 50.0, 200.0, 112.0],
		"rail": [784.0, 120.0, 44.0, 104.0],
		"safe": [44.0, 0.0, 800.0, 390.0],
		"stage": [704.0, 232.0, 64.0, 64.0],
		"telemetry": [44.0, 50.0, 200.0, 88.0],
		"throttle": [248.84, 124.0, 224.0, 48.0],
		"top": [44.0, 2.0, 828.0, 32.0],
	}
	for k in old_zones.keys():
		var expect_zone: Array = r44_zones.get(k, old_zones[k])
		check(hud_after["zones"].has(k) and str(hud_after["zones"][k]) == str(expect_zone), "HUD zone %s moved: %s -> %s" % [k, str(expect_zone), str(hud_after["zones"].get(k, []))])
	var rcs_rect := Rect2(fh.zones["rcs"].position, fh.zones["rcs"].size)
	var row_overlaps := 0
	for t in fh.text_items:
		var tr: Rect2 = t.get("rect", Rect2())
		if tr.position.y >= rcs_rect.position.y - 1.0 and tr.end.y <= rcs_rect.end.y + 1.0 and tr.position.x >= rcs_rect.position.x - 1.0 and tr.end.x <= rcs_rect.end.x + 1.0:
			continue
		if _overlap(rcs_rect, tr):
			row_overlaps += 1
	for k in old_zones.keys():
		if str(k) in ["safe", "top"]:
			continue # container bands, not separate drawn elements
		var orr: Array = old_zones[k]
		if _overlap(rcs_rect, Rect2(orr[0], orr[1], orr[2], orr[3])):
			row_overlaps += 1
	check(row_overlaps == 0, "RCS HUD row overlaps %d old elements" % row_overlaps)
	check(rcs_rect.end.y <= 390.0 and rcs_rect.position.y >= 0.0, "RCS HUD row outside 390 px height: %s" % str(rcs_rect))
	var rot_text: String = _row_text(_hud, "RCS ROT")
	check(rot_text != "", "HUD does not show RCS ROT state")
	vehicle.rcs_translation_mode = true
	vehicle.rcs_fine_mode = true
	_hud.flight_hud.queue_redraw()
	await _frames(2)
	var move_text: String = _row_text(_hud, "RCS MOVE")
	check(move_text.contains("MOVE") and move_text.contains("FINE"), "HUD does not show MOVE and FINE: '%s'" % move_text)
	vehicle.rcs_translation_mode = false
	vehicle.rcs_fine_mode = false
	_hud.flight_hud.queue_redraw()
	await _frames(2)
	print("R42_HUD_ROW before_zones=%s after_zones=%s rcs_rect=%s overlaps=%d fits_height=%s rot_text='%s' move_text='%s'" % [str(old_zones), str(hud_after["zones"]), str(_rect_arr(rcs_rect)), row_overlaps, str(rcs_rect.end.y <= 390.0), rot_text, move_text])
	report["hud_before"] = before.get("hud_before", {})
	report["hud_after"] = hud_after
	report["hud_row"] = {"rect": _rect_arr(rcs_rect), "overlaps": row_overlaps, "rot_text": rot_text, "move_text": move_text}

	# Empty-tank HUD text and warning.
	var ep = Flight.new()
	ep.name = "R42EmptyHud"
	ep.set_physics_process(false)
	ep.set_process(false)
	ep.propellant_mass = 0.0
	ep.max_propellant = 350000.0
	root.add_child(ep)
	ep.is_autopilot = false
	var old_active = _hud.active_vehicle
	_hud.active_vehicle = ep
	_hud.flight_hud.queue_redraw()
	await _frames(2)
	var empty_text: String = _row_text(_hud, "RCS EMPTY")
	var empty_warning: Dictionary = _hud.get_active_warning()
	check(empty_text.contains("NO CONTROL"), "empty-tank HUD row missing plain words: '%s'" % empty_text)
	check(str(empty_warning.get("text", "")).contains("RCS EMPTY"), "empty-tank warning not plain: %s" % str(empty_warning))
	print("R42_HUD_EMPTY row='%s' warning='%s'" % [empty_text, str(empty_warning.get("text", ""))])
	report["hud_empty"] = {"row": empty_text, "warning": str(empty_warning.get("text", ""))}
	_hud.active_vehicle = old_active
	ep.queue_free()
	await _frames(2)

	# Save schema and v4 craft load.
	var data: Dictionary = CraftStore.default_data()
	var cid: String = CraftStore.add_craft(data, {"id": "", "name": "R42 V4", "body": "earth", "mode": "orbit", "parts": [{"type": "command", "variant": "probe_core"}]})
	var saved: bool = CraftStore.save_data(data, "manual")
	var loaded: Dictionary = CraftStore.load_manual_or_latest()
	var loaded_ok: bool = saved and int(loaded.get("version", 0)) == 4 and (loaded.get("craft", []) as Array).size() == 1 and str((loaded.get("craft", []) as Array)[0].get("name", "")) == "R42 V4"
	check(cid == "c_0001", "v4 save craft id wrong: " + cid)
	check(loaded_ok, "v4 craft save did not load back")
	check(SaveStore.VERSION == 3, "save.cfg schema version changed")
	check(SaveStore.HINT_IDS.has("rcs_translation") and SaveStore.HINT_IDS.size() == 9, "hint whitelist wrong")
	var schema_keys: Array = SaveStore.default_data().keys()
	for required in ["version", "xp", "unlocked_nodes", "missions", "hints_seen", "flight"]:
		check(schema_keys.has(required), "save.cfg key missing: " + required)
	print("R42_SAVE file_version=%d save_cfg_version=%d hint_ids=%d hint_added=%s v4_saved=%s v4_loaded=%s v4_name='%s' schema_keys=%s" % [int(loaded.get("version", 0)), SaveStore.VERSION, SaveStore.HINT_IDS.size(), str(SaveStore.HINT_IDS.has("rcs_translation")), str(saved), str(loaded_ok), str((loaded.get("craft", []) as Array)[0].get("name", "")), str(schema_keys)])
	report["save"] = {"v4_version": int(loaded.get("version", 0)), "v4_loaded": loaded_ok, "save_cfg_version": SaveStore.VERSION, "hint_ids": SaveStore.HINT_IDS.size(), "schema_keys": schema_keys}

	# Performance: paired worktree trials, interleaved base/current, medians.
	await _paired_performance_checks()

	# Cleanup and result files.
	report["base_commit"] = PAIR_BASE_COMMIT
	report["checks"] = checks
	report["failures"] = failures
	var f := FileAccess.open("res://docs/round42_measured.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("R42_REPORT=" + JSON.stringify(report))
	print("ROUND42_RCS_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	if _main != null:
		_main.queue_free()
	await _frames(2)
	quit(0 if failures.is_empty() else 1)
