extends Node

const StagingManagerScript = preload("res://scripts/staging_manager.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const GuidanceShipScript = preload("res://scripts/guidance_ship.gd")

var game_manager: GameManager = null
var staging_manager: StagingManager = null
var platform_a: OceanPlatform = null
var platform_b: OceanPlatform = null

var sim_time: float = 0.0
var max_sim_time: float = 540.0
var staged: bool = false
var booster_landed: bool = false
var ship_landed: bool = false
var last_log_time: float = -10.0

func _ready() -> void:
	print("=== STARTING FULL MISSION SIMULATION TEST ===")
	game_manager = get_node("../GameManager")
	staging_manager = get_node("../StagingManager")
	platform_a = get_node("../World/PlatformA")
	platform_b = get_node("../World/PlatformB")

	preload("res://scripts/entitlements.gd").set_dev_full_game_unlocked(true)
	game_manager.start_mission()
	print("Mission started. Pre-launch countdown active.")

func _physics_process(delta: float) -> void:
	sim_time += delta

	# Log periodically
	if sim_time - last_log_time >= 10.0 or (staging_manager.current_state == StagingManagerScript.MissionState.SEPARATED_FLIGHT and not staged):
		last_log_time = sim_time
		if staging_manager.current_state == StagingManagerScript.MissionState.ASCENT:
			var s: FlightController = game_manager.current_stack
			if s and is_instance_valid(s):
				print("[T+%.1fs ASCENT] Alt: %.0fm | Vv: %+.1fm/s | Vh: %.1fm/s | Fuel: %.0fkg" % [
					sim_time, s.altitude_asl, s.vertical_speed, s.horizontal_speed, s.propellant_mass
				])
		elif staging_manager.current_state == StagingManagerScript.MissionState.SEPARATED_FLIGHT or staging_manager.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE:
			if not staged:
				staged = true
				print("[T+%.1fs EVENT] STAGING OCCURRED! Booster & Ship now simulating independently." % sim_time)

			var b: FlightController = game_manager.current_booster
			var s: FlightController = game_manager.current_ship
			var b_str := "N/A"
			var s_str := "N/A"

			if b and is_instance_valid(b) and staging_manager.guidance_booster:
				b_str = "%s (Alt: %.0fm, Vy: %+.1fm/s, Dist: %.0fm, Fuel: %.0fkg)" % [
					staging_manager.guidance_booster.get_phase_name(),
					b.altitude_asl, b.vertical_speed,
					staging_manager.guidance_booster.target_error_dist,
					b.propellant_mass
				]
			if s and is_instance_valid(s) and staging_manager.guidance_ship:
				s_str = "%s (Alt: %.0fm, Vy: %+.1fm/s, Dist: %.0fm, Fuel: %.0fkg)" % [
					staging_manager.guidance_ship.get_phase_name(),
					s.altitude_asl, s.vertical_speed,
					staging_manager.guidance_ship.target_error_dist,
					s.propellant_mass
				]
			print("[T+%.1fs] BOOSTER: %s | SHIP: %s" % [sim_time, b_str, s_str])

	# Check Booster Landing
	if staging_manager.guidance_booster and staging_manager.guidance_booster.current_phase == GuidanceBoosterScript.Phase.LANDED_SUCCESS and not booster_landed:
		booster_landed = true
		var b_pos := game_manager.current_booster.global_position
		var p_pos := platform_a.global_position
		var err := Vector2(b_pos.x - p_pos.x, b_pos.z - p_pos.z).length()
		print("[T+%.1fs EVENT] BOOSTER TOUCHDOWN! Pos: (%.2f, %.2f, %.2f) PlatA: (%.2f, %.2f, %.2f) Error: %.2fm Fuel: %.0fkg" % [
			sim_time, b_pos.x, b_pos.y, b_pos.z, p_pos.x, p_pos.y, p_pos.z, err, game_manager.current_booster.propellant_mass
		])

	# Check Ship Landing
	if staging_manager.guidance_ship and staging_manager.guidance_ship.current_phase == GuidanceShipScript.Phase.LANDED_SUCCESS and not ship_landed:
		ship_landed = true
		var s_pos := game_manager.current_ship.global_position
		var p_pos := platform_b.global_position
		var err := Vector2(s_pos.x - p_pos.x, s_pos.z - p_pos.z).length()
		print("[T+%.1fs EVENT] STARSHIP TOUCHDOWN! Pos: (%.2f, %.2f, %.2f) PlatB: (%.2f, %.2f, %.2f) Error: %.2fm Fuel: %.0fkg" % [
			sim_time, s_pos.x, s_pos.y, s_pos.z, p_pos.x, p_pos.y, p_pos.z, err, game_manager.current_ship.propellant_mass
		])

	if (booster_landed and ship_landed) or sim_time >= max_sim_time:
		print("=== SIMULATION SUMMARY AT T+%.1fs ===" % sim_time)
		print("Booster Landed: %s" % booster_landed)
		print("Ship Landed: %s" % ship_landed)
		if booster_landed and ship_landed:
			print("TEST RESULT: FULL MISSION SUCCESS!")
			get_tree().quit(0)
		else:
			print("TEST RESULT: TIMEOUT OR INCOMPLETE")
			get_tree().quit(1)
