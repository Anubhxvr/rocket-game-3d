extends SceneTree
## Checks atmosphere continuity, gravity, fixed platform targets, config wiring and launch-site reset.
var failures: Array[String] = []
var checks_run := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)

func near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func color_near(a: Color, b: Color, tol: float = 0.002) -> bool:
	return near(a.r, b.r, tol) and near(a.g, b.g, tol) and near(a.b, b.b, tol)

func sky_near(a: Dictionary, b: Dictionary, tol: float = 0.002) -> bool:
	return color_near(a.sky_top, b.sky_top, tol) and color_near(a.sky_horizon, b.sky_horizon, tol) \
		and color_near(a.ground_bottom, b.ground_bottom, tol) and near(a.star_opacity, b.star_opacity, tol)

func run() -> void:
	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	preload("res://scripts/save_store.gd").delete_file()
	# --- Sea-level constants and clamping below sea level ---
	check(near(Atmosphere.get_density(0.0), 1.225, 1e-6), "Sea-level density")
	check(near(Atmosphere.get_density(-25.0), 1.225, 1e-6), "Below-sea-level density clamp")
	check(near(Atmosphere.get_pressure(0.0), 101325.0, 1e-3), "Sea-level pressure")
	check(near(Atmosphere.get_pressure(-25.0), 101325.0, 1e-3), "Below-sea-level pressure clamp")

	# --- Density and pressure continuity at 12 km and 50 km ---
	for h in [12000.0, 50000.0]:
		var rho_lo: float = Atmosphere.get_density(h - 0.01)
		var rho_hi: float = Atmosphere.get_density(h + 0.01)
		var rho_expected: float = Atmosphere.SEA_LEVEL_DENSITY * exp(-h / Atmosphere.SCALE_HEIGHT)
		check(near(rho_lo, rho_hi, 1e-6) and near(rho_hi, rho_expected, rho_expected * 1e-3), "Density around %.0f m" % h)
		var p_lo: float = Atmosphere.get_pressure(h - 0.01)
		var p_hi: float = Atmosphere.get_pressure(h + 0.01)
		var p_expected: float = Atmosphere.SEA_LEVEL_PRESSURE * exp(-h / Atmosphere.SCALE_HEIGHT)
		# Tolerance covers the physical slope (dp/dh) across the 0.02 m sample gap.
		check(near(p_lo, p_hi, p_expected * 1e-5) and near(p_hi, p_expected, p_expected * 1e-3), "Pressure around %.0f m" % h)

	# --- Sky tint continuity and key milestones ---
	var sky_0: Dictionary = Atmosphere.get_sky_parameters(0.0)
	check(color_near(sky_0.sky_top, Atmosphere.COLOR_SEA_LEVEL_TOP), "Sea-level sky top")
	check(color_near(sky_0.sky_horizon, Atmosphere.COLOR_SEA_LEVEL_HORIZON), "Sea-level sky horizon")
	check(color_near(sky_0.ground_bottom, Atmosphere.COLOR_SEA_LEVEL_GROUND), "Sea-level ground")
	check(near(sky_0.star_opacity, 0.0, 1e-6), "Sea-level stars hidden")
	var sky_12: Dictionary = Atmosphere.get_sky_parameters(12000.0)
	check(color_near(sky_12.sky_top, Atmosphere.COLOR_STRATO_TOP), "12 km sky top")
	check(color_near(sky_12.sky_horizon, Atmosphere.COLOR_STRATO_HORIZON), "12 km sky horizon")
	check(color_near(sky_12.ground_bottom, Atmosphere.COLOR_SEA_LEVEL_GROUND.lerp(Atmosphere.COLOR_SPACE_GROUND, 0.5)), "12 km ground")
	check(near(sky_12.star_opacity, 0.0, 1e-6), "12 km stars hidden")
	var sky_50: Dictionary = Atmosphere.get_sky_parameters(50000.0)
	check(color_near(sky_50.sky_top, Atmosphere.COLOR_SPACE_TOP), "50 km sky top")
	check(color_near(sky_50.sky_horizon, Atmosphere.COLOR_SPACE_HORIZON), "50 km sky horizon")
	check(color_near(sky_50.ground_bottom, Atmosphere.COLOR_SPACE_GROUND), "50 km ground")
	check(near(sky_50.star_opacity, 0.75, 1e-6), "50 km star opacity")
	var sky_80: Dictionary = Atmosphere.get_sky_parameters(80000.0)
	check(near(sky_80.star_opacity, 1.0, 1e-6), "High-altitude stars visible")
	for h in [12000.0, 50000.0]:
		var sky_lo: Dictionary = Atmosphere.get_sky_parameters(h - 0.01)
		var sky_hi: Dictionary = Atmosphere.get_sky_parameters(h + 0.01)
		check(sky_near(sky_lo, sky_hi), "Sky continuity around %.0f m" % h)

	# --- Inverse-square gravity ---
	check(near(Atmosphere.get_gravity(0.0), 9.80665, 1e-9), "Sea-level gravity")
	check(near(Atmosphere.get_gravity(-50.0), 9.80665, 1e-9), "Below-sea-level gravity clamp")
	check(near(Atmosphere.get_gravity(-0.001), Atmosphere.get_gravity(0.001), 1e-7), "Gravity continuity at sea level")
	var g_100k: float = 9.80665 * pow(6371000.0 / (6371000.0 + 100000.0), 2.0)
	check(near(Atmosphere.get_gravity(100000.0), g_100k, 1e-9), "Gravity at 100 km")
	check(Atmosphere.get_gravity(100000.0) < Atmosphere.get_gravity(0.0) and Atmosphere.get_gravity(100000.0) > 9.0, "Gravity falls with altitude")

	# --- Heating continuity (speed and altitude transitions) ---
	check(Atmosphere.get_heating_factor(5000.0, 100.0) == 0.0, "Slow flight has no heating")
	check(near(Atmosphere.get_heating_factor(10000.0, 249.99), Atmosphere.get_heating_factor(10000.0, 250.01), 0.002), "Heating continuous at 250 m/s")
	check(near(Atmosphere.get_heating_factor(49999.99, 1000.0), Atmosphere.get_heating_factor(50000.01, 1000.0), 1e-4), "Heating continuous at 50 km")
	check(near(Atmosphere.get_heating_factor(15000.0, 600.0), 0.1658 * pow(1.2, 3.0) * 1.5, 0.01), "Heating reference value at 15 km, 600 m/s")

	# --- Main scene: config wiring, fixed platform targets, deck geometry, reset ---
	var config: MissionConfig = load("res://assets/default_mission.tres")
	check(config != null, "MissionConfig resource loads")
	check(config.platform_a.is_equal_approx(Vector3(900, 0, 60)), "Config platform A default")
	check(config.platform_b.is_equal_approx(Vector3(45000, 0, -60)), "Config platform B default")
	check(near(config.ship_apogee, 65000.0, 1e-6), "Config ship apogee")
	check(near(config.separation_altitude, 30000.0, 1e-6), "Config separation altitude")
	check(near(config.separation_speed, 900.0, 1e-6), "Config separation speed")
	check(near(config.ship_ascent_reserve, 100000.0, 1e-6), "Config ascent reserve")
	check(near(config.recovery_timeout, 900.0, 1e-6), "Config recovery timeout")

	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var gm: GameManager = main.get_node("GameManager")
	# Round 5: default mission is earth_orbit_01; this check covers the legacy
	# landing MissionConfig wiring, so select the Earth Coastal baseline explicitly.
	gm.select_mission("earth_coastal_01")
	check(gm.platform_a != null and gm.platform_b != null, "Platforms exist in main scene")
	check(gm.platform_a.position.is_equal_approx(config.platform_a), "Platform A position applied from config")
	check(gm.platform_b.position.is_equal_approx(config.platform_b), "Platform B position applied from config")
	check(gm.platform_a.global_position.is_equal_approx(config.platform_a), "Platform A global position fixed")
	check(gm.platform_b.global_position.is_equal_approx(config.platform_b), "Platform B global position fixed")
	check(gm.staging_manager.staging_speed == config.separation_speed, "Staging speed wired from config")
	check(gm.staging_manager.staging_altitude == config.separation_altitude, "Staging altitude wired from config")
	check(gm.platform_a.assigned_vehicle_name == "Booster" and gm.platform_a.platform_id == "Platform A", "Platform A identity")
	check(gm.platform_b.assigned_vehicle_name == "Ship" and gm.platform_b.platform_id == "Platform B", "Platform B identity")

	# Deck targets include deck height and match the collision box top.
	var target_a: Vector3 = gm.platform_a.get_deck_target_position()
	var target_b: Vector3 = gm.platform_b.get_deck_target_position()
	check(target_a.is_equal_approx(Vector3(900, 2, 60)), "Platform A deck target")
	check(target_b.is_equal_approx(Vector3(45000, 2, -60)), "Platform B deck target")
	for plat in [gm.platform_a, gm.platform_b]:
		var col := plat.get_node("CollisionShape3D") as CollisionShape3D
		var box := col.shape as BoxShape3D
		check(box != null, "Deck collision box: " + plat.platform_id)
		if box:
			check(near(box.size.y * 0.5, plat.deck_height_asl, 1e-6), "Deck height matches collision top: " + plat.platform_id)
			check(Vector2(box.size.x, box.size.z).is_equal_approx(plat.deck_size), "Deck size matches collision box: " + plat.platform_id)
		check(plat.get_deck_target_position().is_equal_approx(plat.global_position + Vector3(0, plat.deck_height_asl, 0)), "Deck target uses deck height: " + plat.platform_id)

	# Platform recovery reset clears transient state and does not move the deck.
	var pos_a_before: Vector3 = gm.platform_a.global_position
	gm.platform_a.contact_vehicle = gm.current_stack
	gm.platform_a.stable_contact_time = 0.9
	gm.platform_a.final_landing_result = gm.platform_a.LandingResult.SAFE_TOUCHDOWN
	gm.platform_a.final_landing_details = {"result": "SAFE_TOUCHDOWN"}
	gm.platform_a.reset_recovery()
	check(gm.platform_a.contact_vehicle == null, "Reset clears contact vehicle")
	check(near(gm.platform_a.stable_contact_time, 0.0, 1e-9), "Reset clears stable contact time")
	check(gm.platform_a.final_landing_result == gm.platform_a.LandingResult.NONE, "Reset clears landing result")
	check(gm.platform_a.final_landing_details.is_empty(), "Reset clears landing details")
	check(gm.platform_a.global_position == pos_a_before, "Reset does not move platform")

	# Launch-site hooks used by staging_manager.gd exist and reset cleanly.
	var site: LaunchSite = gm.launch_site
	check(site != null, "LaunchSite exists")
	check(site.has_method("trigger_ignition_deluge") and site.has_method("trigger_liftoff") and site.has_method("reset_launch_site"), "Launch site animation hooks")
	if site:
		check(site.umbilical_arm != null and site.hold_clamps != null and site.deluge_particles != null, "Launch site animation nodes")
		check(site.dust_particles != null, "Exhaust dust emitter missing")
		# Round 2: two emitters (pad steam + exhaust dust); backend follows the tier.
		check(site.get_active_emitters().size() == 2, "Launch site must expose 2 active emitters")
		site.trigger_ignition_deluge()
		check(site.is_arm_retracted, "Deluge retracts umbilical arm")
		check(site.get_pad_emitter().emitting, "Pad steam emits at ignition")
		check(not site.get_dust_emitter().emitting, "Exhaust dust waits for lift-off")
		site._process(0.5)
		check(site.arm_rotation_angle < 0.0 and near(site.umbilical_arm.rotation.y, site.arm_rotation_angle, 1e-6), "Umbilical arm swings away")
		site.trigger_liftoff()
		check(near(site.hold_clamps.position.y, -1.5, 1e-6), "Liftoff lowers hold clamps")
		check(near(site.deluge_timer, 7.0, 1e-6), "Liftoff starts smoke timer")
		check(site.get_pad_emitter().emitting and site.get_dust_emitter().emitting, "Liftoff starts steam and exhaust dust")
		site._process(7.5)
		check(not site.get_pad_emitter().emitting and not site.get_dust_emitter().emitting, "Smoke stops after timer")
		# CPU backend on Low/Balanced, GPU backend on High/Mobile.
		site.set_particle_backend(false)
		check(site.get_active_emitters().size() == 2 and site.get_pad_emitter() is CPUParticles3D and site.get_dust_emitter() is CPUParticles3D, "Low/Balanced backend must be CPUParticles3D")
		site.set_particle_backend(true)
		check(site.get_active_emitters().size() == 2 and site.get_pad_emitter() is GPUParticles3D and site.get_dust_emitter() is GPUParticles3D, "High/Mobile backend must be GPUParticles3D")
		site.set_particle_backend(QualityTier.is_gpu_particle_tier())
		site.trigger_ignition_deluge()
		site.trigger_liftoff()
		site.reset_launch_site()
		check(not site.is_arm_retracted and near(site.arm_rotation_angle, 0.0, 1e-9), "Reset restores arm state")
		check(near(site.umbilical_arm.rotation.y, 0.0, 1e-9), "Reset restores arm rotation")
		check(near(site.hold_clamps.position.y, 2.5, 1e-6), "Reset restores hold clamps")
		check(not site.get_pad_emitter().emitting and not site.get_dust_emitter().emitting, "Reset stops all smoke emitters")
		check(near(site.deluge_timer, 0.0, 1e-9), "Reset clears smoke timer")

	main.queue_free()
	await process_frame
	print("WORLD_CHECKS ", "PASS" if failures.is_empty() else "FAIL", " checks=", checks_run, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
