extends SceneTree
## Off-nominal landings exercise real physics at multiple fixed timesteps.
var failures: Array[String] = []
var results: Array = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	for hz in [30, 60, 120]:
		if OS.get_cmdline_user_args().has("--30hz-only") and hz != 30:
			continue
		Engine.physics_ticks_per_second = hz
		for vehicle_name in ["Booster", "Ship"]:
			var body: FlightController = load("res://scenes/%s.tscn" % vehicle_name.to_lower()).instantiate()
			var target: Vector3 = gm.platform_a.get_deck_target_position() if vehicle_name == "Booster" else gm.platform_b.get_deck_target_position()
			body.position = target + Vector3(12, 600, -8)
			body.rotation.z = deg_to_rad(5.0 if hz != 120 else -5.0)
			body.linear_velocity = Vector3(3, -35, -2)
			body.angular_velocity = Vector3(0.02, 0.01, -0.03)
			body.propellant_mass *= 0.9 if hz == 30 else 1.1
			body.max_thrust *= 0.9 if hz == 120 else 1.05
			main.get_node("World").add_child(body)
			var guide = load("res://scripts/guidance_%s.gd" % vehicle_name.to_lower()).new()
			body.add_child(guide)
			guide.setup(body, target)
			guide.current_phase = guide.Phase.LANDING_BURN
			for step in hz * 150:
				await physics_frame
				if not body.global_position.is_finite() or body.recovery_result != "":
					break
			var entry: Dictionary = body.recovery_details.duplicate()
			entry.merge({"vehicle": vehicle_name, "physics_hz": hz, "final_position": str(body.global_position), "final_velocity": str(body.linear_velocity), "final_rates": str(body.angular_velocity), "elapsed": guide.elapsed})
			results.append(entry)
			if not body.is_touchdown:
				failures.append("%s at %d Hz: %s" % [vehicle_name, hz, body.recovery_result])
			body.queue_free()
			await physics_frame
	var file := FileAccess.open("res://docs/recovery_envelope_results.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"cases": results, "failures": failures}, "\t"))
	file.close()
	main.queue_free()
	await process_frame
	await preload("res://tests/test_support.gd").flush_audio(self)
	print("ENVELOPE ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)
