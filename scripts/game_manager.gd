class_name GameManager
extends Node

static func _b(v) -> bool:
	return true if v else false


const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const StagingManagerScript = preload("res://scripts/staging_manager.gd")
const CameraControllerScript = preload("res://scripts/camera_controller.gd")
const HUDControllerScript = preload("res://scripts/hud_controller.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const OceanPlatformScript = preload("res://scripts/ocean_platform.gd")
const LaunchSiteScript = preload("res://scripts/launch_site.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const ContentDBScript = preload("res://scripts/content_db.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const StoreServiceScript = preload("res://scripts/store_service.gd")
const PlanetThemeScript = preload("res://scripts/planet_theme.gd")
const GuidanceShipScript = preload("res://scripts/guidance_ship.gd")
const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const TimeWarpScript = preload("res://scripts/time_warp.gd")
const FlightSnapshotScript = preload("res://scripts/flight_snapshot.gd")
const FailureCauseScript = preload("res://scripts/failure_cause.gd")
const CloudOverlayScript = preload("res://scripts/cloud_overlay.gd")
const PlanetVisualScript = preload("res://scripts/planet_visual.gd")
const PlanetDBScript = preload("res://scripts/planet_db.gd")
const CraftFleetScript = preload("res://scripts/craft_fleet.gd")
const CraftStoreScript = preload("res://scripts/craft_store.gd")
const CraftContactProxyScript = preload("res://scripts/craft_contact_proxy.gd")
const CraftContactBodyScript = preload("res://scripts/craft_contact_body.gd")
const CraftRailsScript = preload("res://scripts/craft_rails.gd")
const DockingScript = preload("res://scripts/docking.gd")
const CraftPartsScript = preload("res://scripts/craft_parts.gd")
## Synthetic Jolt handoff point for a deorbit return: the ship enters the 3D
## world 10 km uprange of Platform B at 30 km altitude, belly-flop attitude,
## with the entry speed from the orbital drag model.
const ORBIT_ENTRY_UPRANGE := 10000.0
const ORBIT_ENTRY_HANDOFF_ALT := 30000.0

signal mission_changed(mission_id: String)
signal rocket_changed(design)
signal menu_entered()

# Node References in Scene
@export var camera_controller: CameraControllerScript
@export var hud_controller: HUDControllerScript
@export var staging_manager: StagingManagerScript
@export var launch_site: LaunchSiteScript
@export var platform_a: OceanPlatformScript
@export var platform_b: OceanPlatformScript
@export var environment_world: WorldEnvironment
@export var directional_sun: DirectionalLight3D
@export var world_node: Node3D
@export var cloud_system: Node3D
@export var menu_controller: Control

# Packed Scenes for Vehicle Spawning
var stack_scene: PackedScene = null
var booster_scene: PackedScene = null
var ship_scene: PackedScene = null

# Vehicles
var current_stack: FlightControllerScript = null
var current_booster: FlightControllerScript = null
var current_ship: FlightControllerScript = null
var selected_vehicle: FlightControllerScript = null
var _rcs_puff_held: bool = false

var is_paused: bool = false
var is_game_active: bool = false
var results_active: bool = false
# Round 17 contact feedback (read-only observer; never changes outcomes).
var contact_fx = null
var contact_flash = null
var contact_event_log: Array = []
var _contact_reported: Dictionary = {}
var _contact_last_seen: Dictionary = {}
# Round 16b part 2: flight globe (High/Balanced only; Low has no 3D globe).
var planet_visual = null
var _planet_visual_world: String = ""
var _planet_visual_radius: float = 0.0
var _planet_visual_time: float = 0.0

var manual_throttle_target: float = 0.0
# Round 24 craft fleet session (save v4 JSON beside save.cfg v3).
var craft_fleet = null
var craft_contact_proxy = null
var docking_session: Dictionary = {}
# Round 43: once the player plans or starts docking/refueling in orbit, keep
# orbital mission conclusions from pausing the tree through the whole op.
var _orbital_ops_engaged: bool = false
var docking_proxy_vehicle: Node3D = null
var docking_proxy_kind: String = "none"
# Round 41: one real contact body per target inside 250 m, keyed by craft id.
var contact_targets: Dictionary = {}
var contact_build_count: int = 0
var contact_free_count: int = 0
var _docking_proxy_id: String = ""
var docking_manual_input: Dictionary = {}
var _fleet_soi_key: String = ""
var _fleet_sync_accum: float = 0.0
# Round 40: boot restore result and timing. The heavy restore runs after the
# loader hides so cold boot time stays unchanged.
var fleet_restore_done: bool = false
var last_fleet_restore: Dictionary = {}
var fleet_had_save_at_boot: bool = false
var boot_restore_delay_s: float = 0.2
var live_swap_count: int = 0

# Selected mission and rocket. Defaults are the Earth baseline; the menu calls
# restore_saved_selection() to load the pilot profile on the title screen.
var selected_mission_id: String = ""
var rocket_design = null # RocketDesign resource (never null after _current_design())

# Round 2: sky altitude caching, photo mode and on-demand stats.
# Round 23: push sky altitude at most 4 Hz (0.25 s). Big jumps and first set
# apply immediately so teleport tests and launch transitions stay smooth.
const SKY_ALT_INTERVAL_S := 0.25
const SKY_ALT_JUMP_M := 5000.0
const GLOBE_COVER_MARGIN := 1.04
var _last_sky_altitude: float = -1.0e9
var _sky_alt_pending: float = 0.0
var _sky_alt_dirty: bool = false
var _sky_alt_wait_s: float = 0.0
var photo_mode_active: bool = false
var _debug_stats: bool = false
var _stats_timer: float = 0.0
var _warp_index: int = 0
var _lights_enabled: bool = true
const TIME_WARP_MULTIPLIERS := [1.0, 2.0, 4.0]
var _orbit_deorbit_auto: bool = false
var _orbit_stable_voice_done: bool = false
var orbit_entry_active: bool = false
## Round 12 flight safety: named phase, per-phase checkpoints, pending result
## and failure debrief used by checkpoints, autosave, resume and retry.
var _active_phase_name: String = "pad"
var _phase_checkpoints: Dictionary = {}
var _pending_result: Dictionary = {}
var _mission_flags: Dictionary = {}
var _phase_flags_scratch: Dictionary = {}
var _objectives_done: Dictionary = {}
var _flight_failure: Dictionary = {}
var _assist_after_retry: bool = false
# Round 6 visual-only hooks (never read by physics/guidance).
signal maxq_rumble_triggered()
var maxq_rumble_events: int = 0
var _maxq_triggered: bool = false
var _engine_shake_done: bool = false
var _booster_entry_burn_triggered: bool = false
var _plasma_shake_done: bool = false

func _ready() -> void:
	var n: Node = self
	while n != null:
		if n.has_meta("staged_boot"):
			process_mode = PROCESS_MODE_ALWAYS
			return
		n = n.get_parent()
	# Jolt clamps body speeds to 500 m/s by default; orbital-class ascents need more.
	ProjectSettings.set_setting("physics/jolt_physics_3d/limits/max_linear_velocity", 3000.0)
	process_mode = PROCESS_MODE_ALWAYS # Allows running while paused
	AudioManagerScript.ensure(self)
	SettingsStore.load_settings()
	SettingsStore.apply_audio()
	QualityTier.log_renderer_once()
	fleet_had_save_at_boot = _fleet_save_file_exists()
	SaveStoreScript.load_data()
	_ensure_craft_fleet()
	if DisplayServer.get_name() != "headless":
		get_window().title = str(ProjectSettings.get_setting("application/config/name", "Aether Space Program"))
	selected_mission_id = MissionCatalogScript.get_default_id()
	rocket_design = RocketDesignScript.default_design()
	# Round 8: load the save on boot (also imports legacy profile/settings once).
	restore_saved_selection()
	_debug_stats = _query_param("stats") != ""
	_setup_default_inputs()
	_connect_platform_signals()
	_bind_cloud_system()
	_bind_contact_fx()
	_apply_preview_environment()
	_setup_initial_game()
	_connect_audio_captions()
	_restore_fleet_after_boot.call_deferred()
	call_deferred("_apply_query_tier")
	call_deferred("_apply_query_audio")
	call_deferred("_maybe_start_photo_mode")

## Round 14c staged boot: these calls run under the loading screen, in order.
func boot_prepare() -> void:
	ProjectSettings.set_setting("physics/jolt_physics_3d/limits/max_linear_velocity", 3000.0)
	process_mode = PROCESS_MODE_ALWAYS
	AudioManagerScript.ensure(self)
	SettingsStore.load_settings()
	SettingsStore.apply_audio()
	QualityTier.log_renderer_once()
	fleet_had_save_at_boot = _fleet_save_file_exists()
	SaveStoreScript.load_data()
	_ensure_craft_fleet()
	if DisplayServer.get_name() != "headless":
		get_window().title = str(ProjectSettings.get_setting("application/config/name", "Aether Space Program"))
	selected_mission_id = MissionCatalogScript.get_default_id()
	rocket_design = RocketDesignScript.default_design()
	restore_saved_selection(false)
	_debug_stats = _query_param("stats") != ""
	_setup_default_inputs()
	_connect_platform_signals()
	_bind_cloud_system()
	_bind_contact_fx()
	_apply_preview_environment()
	_connect_audio_captions()

func boot_prepare_pad() -> void:
	_ensure_vehicle_scenes()
	if stack_scene:
		_spawn_initial_stack()
	is_game_active = false

func boot_finish() -> void:
	_restore_fleet_after_boot.call_deferred()
	call_deferred("_apply_query_tier")
	call_deferred("_apply_query_audio")
	call_deferred("_maybe_start_photo_mode")

## Round 40: wait until the title loader is gone before heavy fleet restore.
func _fleet_save_file_exists() -> bool:
	if FileAccess.file_exists(CraftStoreScript.MANUAL_PATH):
		return true
	for p in CraftStoreScript.AUTO_PATHS:
		if FileAccess.file_exists(str(p)):
			return true
	return false

func _restore_fleet_after_boot() -> void:
	if fleet_restore_done or not is_inside_tree():
		return
	if not fleet_had_save_at_boot:
		fleet_restore_done = true
		last_fleet_restore = {"ok": false, "reason": "no_saved_fleet"}
		return
	if boot_restore_delay_s > 0.0:
		await get_tree().create_timer(boot_restore_delay_s, true, false, true).timeout
	if fleet_restore_done:
		return
	# A flight that started before the timer owns the live vehicle; do not replace it.
	if is_game_active or (staging_manager != null and int(staging_manager.current_state) != StagingManagerScript.MissionState.PRELAUNCH):
		fleet_restore_done = true
		last_fleet_restore = {"ok": false, "reason": "flight_in_progress"}
		return
	restore_fleet_boot_state()

func _connect_audio_captions() -> void:
	var audio = AudioManagerScript.instance
	if audio == null or hud_controller == null:
		return
	var cb := Callable(hud_controller, "show_caption")
	if not audio.caption_changed.is_connected(cb):
		audio.caption_changed.connect(cb)

func _apply_query_audio() -> void:
	# Test hook for web frame-time checks: ?mute=1 mutes everything; ?silent=1 also cuts music and engine.
	if AudioManagerScript.instance == null:
		return
	if _query_param("mute") != "":
		AudioManagerScript.instance.set_mute(true)
	if _query_param("silent") != "":
		AudioManagerScript.instance.set_mute(true)
		AudioManagerScript.instance.cut_engine()
		AudioManagerScript.instance.music_volume = 0.0
		AudioManagerScript.instance._apply_bus_volumes()

# --- Mission / rocket / environment API -------------------------------------

func _current_mission() -> Dictionary:
	var id := selected_mission_id
	if id == "":
		id = MissionCatalogScript.get_default_id()
	return MissionCatalogScript.get_mission(id)

func _ensure_craft_fleet():
	if craft_fleet == null:
		craft_fleet = CraftFleetScript.new(true)
	return craft_fleet


func get_craft_fleet():
	return _ensure_craft_fleet()


func get_fleet_launch_block_reason() -> String:
	return _ensure_craft_fleet().fleet_full_reason()


## Round 25 time skip: current fleet clock (orbital session time when active).
func current_fleet_time() -> float:
	var os = get_orbit_session()
	if os != null and os.state is Dictionary and not (os.state as Dictionary).is_empty():
		return float(os.time)
	return float(_ensure_craft_fleet().data.get("ut", 0.0))


## Live flight state for the skip eligibility rules. Inactive craft use rails
## defaults; the active craft fields describe throttle, RCS, phases and burn.
func time_skip_context() -> Dictionary:
	var base := _fleet_context()
	var ctx: Dictionary = base.duplicate(true)
	var os = get_orbit_session()
	var throttle := float(base.get("throttle", 0.0))
	var v = selected_vehicle if selected_vehicle != null and is_instance_valid(selected_vehicle) else null
	ctx["throttle"] = throttle
	ctx["engines_on"] = throttle > 0.0001
	ctx["rcs"] = v != null and float(v.get("rcs_activity")) > 0.001
	ctx["autopilot_burn"] = v != null and bool(v.get("is_autopilot")) and throttle > 0.0001
	ctx["speed"] = float(base.get("speed", 0.0))
	ctx["rest_time_s"] = 1.0
	ctx["ground_moving"] = false
	ctx["docking"] = false
	ctx["undocking"] = false
	ctx["transfer"] = false
	var om = hud_controller.orbit_map if hud_controller != null and "orbit_map" in hud_controller else null
	ctx["fuel_transfer"] = om != null and om.has_method("fuel_transfer_active") and bool(om.fuel_transfer_active())
	var st := _staging_state_name()
	ctx["launch"] = is_game_active and os == null and st in ["COUNTDOWN", "ASCENT", "SEPARATED_FLIGHT"]
	ctx["separation"] = is_game_active and os == null and st == "SEPARATED_FLIGHT"
	ctx["touchdown"] = v != null and bool(v.get("is_touchdown"))
	ctx["reentry"] = os != null and str(os.phase) in ["ENTRY_COAST", "ENTRY_HANDOFF"]
	ctx["crash_recovery"] = false
	var man: Dictionary = {}
	if os != null:
		if os.node is Dictionary and bool(os.node.get("active", false)):
			var node_d: Dictionary = os.node
			man = {"active": true, "node_time": float(node_d.get("time", node_d.get("start_time", 0.0))), "burn_time_s": float(node_d.get("duration", 0.0))}
		elif os.transfer is Dictionary and bool(os.transfer.get("active", false)) and not bool(os.transfer.get("departed", false)):
			var tr: Dictionary = os.transfer
			var dep := float(tr.get("departure_time", 0.0))
			var bt := 0.0
			if os.has_method("_node_duration_for"):
				bt = float(os._node_duration_for(float(tr.get("dv1", 0.0))))
			man = {"active": true, "node_time": dep, "burn_time_s": bt}
	ctx["maneuver"] = man
	ctx["target_craft_id"] = str(_ensure_craft_fleet().target().get("id", ""))
	return _stable_orbit_skip_ctx(ctx)


## Round 43: on a near-circular safe orbit the small radial speed from the
## osculating ellipse is normal orbital motion, not a fall. This is the live
## player context only; direct rule tests keep the falling refusal.
func _stable_orbit_skip_ctx(ctx: Dictionary) -> Dictionary:
	var os = get_orbit_session()
	if os == null or str(os.phase) != "STABLE_ORBIT":
		return ctx
	var fleet = _ensure_craft_fleet()
	if fleet == null:
		return ctx
	var ut_now := current_fleet_time()
	var per: Dictionary = (ctx.get("craft", {}) as Dictionary).duplicate(true) if ctx.get("craft", {}) is Dictionary else {}
	for raw in fleet.craft_list():
		var c: Dictionary = raw
		if str(c.get("mode", "")) != "orbit":
			continue
		var body := str(c.get("body", "earth"))
		var mu: float = CraftRailsScript.body_mu(body)
		var st_c: Dictionary = CraftRailsScript.state_for_craft(c, ut_now)
		var el_wrap: Dictionary = CraftRailsScript.elements_from_state(st_c, mu) if mu > 0.0 else {}
		var el: Dictionary = el_wrap.get("elements", {}) if el_wrap.get("elements", {}) is Dictionary else {}
		if not bool(el_wrap.get("valid", false)) or bool(el.get("hyperbolic", false)):
			continue
		if float(el.get("e", 1.0)) <= 0.1 and float(el.get("periapsis", 0.0)) > CraftRailsScript.body_radius(body) + 50000.0:
			var cid := str(c.get("id", ""))
			var entry: Dictionary = (per.get(cid, {}) as Dictionary).duplicate(true)
			entry["descending"] = false
			entry["in_atmosphere"] = false
			per[cid] = entry
	ctx["craft"] = per
	return ctx


func plan_time_skip(request: Dictionary) -> Dictionary:
	var fleet = _ensure_craft_fleet()
	_sync_fleet_orbit()
	var req: Dictionary = request.duplicate(true)
	if not req.has("ut"):
		req["ut"] = current_fleet_time()
	return fleet.plan_time_skip(req, time_skip_context())


func run_time_skip(request: Dictionary) -> Dictionary:
	var fleet = _ensure_craft_fleet()
	_sync_fleet_orbit()
	var req: Dictionary = request.duplicate(true)
	if not req.has("ut"):
		req["ut"] = current_fleet_time()
	var result: Dictionary = fleet.run_time_skip(req, time_skip_context())
	if bool(result.get("ok", false)):
		_apply_time_skip_to_flight(result)
		if hud_controller != null and hud_controller.has_method("show_notification"):
			var msg := str(result.get("summary", ""))
			var early := str(result.get("stop_message", ""))
			if early != "":
				msg += " " + early
			hud_controller.show_notification(msg, 5.0)
	return result


## Rebuild the live active flight from the exact analytic state stored in the
## fleet record result. No engines run; warp resumes at 1x.
func _apply_time_skip_to_flight(result: Dictionary) -> void:
	var os = get_orbit_session()
	var act = result.get("active", {})
	if os == null or not (act is Dictionary) or (act as Dictionary).is_empty():
		return
	var entry: Dictionary = act
	if not bool(entry.get("changed", false)) or str(entry.get("mode", "")) != "orbit":
		return
	if not bool(entry.get("body_before", "") == str(os.frame)):
		return
	var stop_ut := float(result.get("stop_ut", result.get("ut", os.time)))
	os.state = (entry.get("state_after", {}) as Dictionary).duplicate(true)
	os.time = stop_ut
	os.warp_multiplier = 1.0
	os.last_stop_reason = "time_skip"
	if os.has_method("_refresh_events"):
		os._refresh_events()
	_warp_index = 0
	Engine.time_scale = 1.0
	_fleet_soi_key = str(os.frame) + "|" + str(os.target_id)


## Round 26 docking context and autopilot helpers.
func docking_context() -> Dictionary:
	var fleet = _ensure_craft_fleet()
	_sync_fleet_orbit()
	var base := _fleet_context().duplicate(true)
	var ut := current_fleet_time()
	var v = selected_vehicle if selected_vehicle != null and is_instance_valid(selected_vehicle) else null
	var active: Dictionary = fleet.active_craft()
	var target_id := str(fleet.target().get("id", ""))
	var target: Dictionary = fleet.get_craft(target_id)
	base["ut"] = ut
	base["throttle"] = 0.0
	base["engines_on"] = false
	base["rcs"] = false
	base["autopilot_burn"] = false
	base["has_rcs"] = v != null or CraftPartsScript.craft_has_rcs(active)
	base["rcs_fuel"] = (float(v.get("propellant_mass")) > 0.0) if v != null else CraftPartsScript.craft_has_rcs_fuel(active)
	base["target_has_rcs"] = CraftPartsScript.craft_has_rcs(target)
	base["target_rcs_fuel"] = CraftPartsScript.craft_has_rcs_fuel(target)
	base["target_spin_dps"] = float(base.get("target_spin_dps", 0.0))
	var dv_avail := 0.0
	if v != null:
		var m0: float = maxf(1.0, float(v.dry_mass) + float(v.propellant_mass))
		var mf: float = maxf(1.0, float(v.dry_mass) + 0.05 * float(v.propellant_mass))
		var isp: float = maxf(1.0, float(v.specific_impulse))
		dv_avail = isp * 9.80665 * log(maxf(1.000001, m0 / mf))
		base["engine_accel_mps2"] = float(v.max_thrust) / maxf(1.0, m0)
	else:
		dv_avail = float(base.get("dv_available_mps", 6000.0))
		base["engine_accel_mps2"] = float(base.get("engine_accel_mps2", 10.0))
	base["dv_available_mps"] = dv_avail
	base["target_id"] = target_id
	base["active_id"] = fleet.active_id()
	return _stable_orbit_skip_ctx(base)


func plan_docking(request: Dictionary = {}) -> Dictionary:
	var fleet = _ensure_craft_fleet()
	var req: Dictionary = request.duplicate(true)
	if not req.has("active_id"):
		req["active_id"] = fleet.active_id()
	if not req.has("target_id"):
		req["target_id"] = str(fleet.target().get("id", ""))
	var ctx := docking_context()
	if not req.has("ut"):
		req["ut"] = float(ctx.get("ut", 0.0))
	var planned: Dictionary = fleet.plan_docking(req, ctx)
	if bool(planned.get("ok", false)):
		_orbital_ops_engaged = true
	return planned


func start_docking(plan: Dictionary, mode: String = "auto") -> Dictionary:
	var fleet = _ensure_craft_fleet()
	var m := "manual" if mode == "manual" else "auto"
	docking_session = DockingScript.start_session(plan, m)
	docking_manual_input = {}
	if not bool(docking_session.get("ok", false)):
		if AudioManagerScript.instance:
			AudioManagerScript.instance.play_refusal(str(docking_session.get("reason", "Can't dock.")))
		return docking_session
	_orbital_ops_engaged = true
	# Round 43: the Dock plan's transfer burn was never executed on the live
	# ship, so the coast skip stayed on the old orbit and never reached 250 m.
	_apply_docking_plan_burn(plan, fleet)
	var ut := current_fleet_time()
	# Round 43: both Auto Dock and Manual use the planned coast to the 250 m
	# stop point. Manual then hands the last metres to the real RCS controls.
	var stop_ut := float(plan.get("coast_stop_ut", ut))
	if stop_ut > ut + 1.0 and fleet != null:
		# Ask the skip for the pass itself so its pair rule stops 30 s before
		# entering 250 m. Stopping exactly at 250 m fails validate_final.
		# The pair scanner needs samples after the pass to see a local minimum.
		var skip_horizon: float = maxf(stop_ut + 1.0, float(plan.get("intercept_ut", stop_ut)) + 900.0)
		var delta_days: float = (skip_horizon - ut) / 86400.0
		var skip: Dictionary = fleet.run_time_skip({"target": "custom", "ut": ut, "days": maxf(1.0 / 86400.0, delta_days)}, time_skip_context())
		if bool(skip.get("ok", false)):
			_apply_time_skip_to_flight(skip)
			docking_session["coast_skip"] = skip.duplicate(false)
			# The skip stops 30 s before the 250 m pass, so finish the planned
			# post-burn coast at the exact stop state the Dock plan verified.
			_apply_plan_coast_stop(plan, fleet)
		else:
			docking_session["coast_skip_blocked"] = str(skip.get("reason", "Coast auto-warp blocked"))
	_spawn_proxy_if_near(plan, fleet)
	if m == "manual":
		_init_manual_docking_geometry(plan, fleet)
	hud_notify("Docking: %s" % ("Manual" if m == "manual" else "Auto Dock"), 2.0)
	return docking_session


func _apply_docking_plan_burn(plan: Dictionary, fleet) -> void:
	if not bool(plan.get("ok", false)):
		return
	var burn_dv: float = float(plan.get("burn_dv", 0.0)) + float(plan.get("dv_plane", 0.0))
	var v = selected_vehicle if selected_vehicle != null and is_instance_valid(selected_vehicle) else current_ship
	var os = get_orbit_session()
	if burn_dv > 1e-6 and v != null and is_instance_valid(v) and float(v.propellant_mass) > 0.0:
		var isp: float = maxf(1.0, float(v.specific_impulse))
		var m0: float = float(v.dry_mass) + float(v.propellant_mass)
		var m_after: float = m0 / exp(burn_dv / (isp * 9.80665))
		var prop_after: float = clampf(m_after - float(v.dry_mass), 0.0, float(v.propellant_mass))
		v.propellant_mass = prop_after
		v.mass = float(v.dry_mass) + prop_after
		if os != null:
			os.ship_prop = clampf(prop_after, 0.0, maxf(float(os.ship_prop_max), prop_after))
		sync_fleet_fuel_from_live()
	var post_orbit = plan.get("post_orbit", {})
	if post_orbit is Dictionary and not (post_orbit as Dictionary).is_empty() and fleet != null:
		var active: Dictionary = fleet.active_craft()
		if not active.is_empty():
			var post_epoch := float(plan.get("post_epoch", current_fleet_time()))
			active["orbit"] = (post_orbit as Dictionary).duplicate(true)
			active["epoch"] = post_epoch
			active["mode"] = "orbit"
			fleet.data["ut"] = post_epoch
			if os != null:
				var mu: float = CraftRailsScript.body_mu(str(active.get("body", "earth")))
				var st: Dictionary = CraftRailsScript.state_at(post_orbit as Dictionary, post_epoch, post_epoch, mu)
				if OrbitMathScript.state_finite(st):
					os.state = st
					os.time = post_epoch
					if os.has_method("_refresh_events"):
						os._refresh_events()
			fleet.autosave("docking_burn")


func _apply_plan_coast_stop(plan: Dictionary, fleet) -> void:
	if fleet == null:
		return
	var stop_ut := float(plan.get("coast_stop_ut", current_fleet_time()))
	var stop_state = plan.get("coast_stop_state", {})
	var post_orbit = plan.get("post_orbit", {})
	if not (stop_state is Dictionary) or (stop_state as Dictionary).is_empty():
		return
	var active: Dictionary = fleet.active_craft()
	if active.is_empty():
		return
	if post_orbit is Dictionary and not (post_orbit as Dictionary).is_empty():
		active["orbit"] = (post_orbit as Dictionary).duplicate(true)
		active["epoch"] = float(plan.get("post_epoch", stop_ut))
	active["mode"] = "orbit"
	fleet.data["ut"] = stop_ut
	var os = get_orbit_session()
	if os != null:
		os.state = (stop_state as Dictionary).duplicate(true)
		os.time = stop_ut
		os.warp_multiplier = 1.0
		if os.has_method("_refresh_events"):
			os._refresh_events()
	_warp_index = 0
	Engine.time_scale = 1.0
	fleet.autosave("docking_coast")


func _orbit_operations_active() -> bool:
	if _orbital_ops_engaged:
		return true
	if not docking_session.is_empty() and bool(docking_session.get("ok", false)):
		return true
	if hud_controller != null:
		var om = hud_controller.get("orbit_map")
		if om != null and is_instance_valid(om):
			if om.has_method("transfer_sheet_open") and bool(om.transfer_sheet_open()):
				return true
			if om.has_method("fuel_transfer_active") and bool(om.fuel_transfer_active()):
				return true
	return false


func _port_tip_local(body) -> Vector3:
	if body == null or not is_instance_valid(body) or not (body is RigidBody3D):
		return Vector3.ZERO
	var pose: Dictionary = CraftContactBodyScript.port_face_pose(body as RigidBody3D)
	if pose.is_empty():
		return Vector3.ZERO
	var world_pos: Vector3 = pose.get("position", Vector3.ZERO)
	return (body as Node3D).global_transform.affine_inverse() * world_pos


func _init_manual_docking_geometry(plan: Dictionary, fleet = null) -> void:
	if docking_session.is_empty() or str(docking_session.get("mode", "")) != "manual":
		return
	var target_id := str(plan.get("target_id", ""))
	if not contact_targets.has(target_id):
		return
	var sa: Dictionary = _active_orbit_state()
	var sb: Dictionary = {}
	if fleet != null:
		var rec: Dictionary = fleet.get_craft(target_id)
		if not rec.is_empty():
			sb = CraftRailsScript.state_for_craft(rec, current_fleet_time())
	var dist := 250.0
	if not sa.is_empty() and not sb.is_empty():
		dist = DockingScript._distance(sa, sb)
	var term: Dictionary = docking_session.get("terminal", {})
	term["distance"] = maxf(0.0, dist)
	term["closing_speed"] = 0.0
	term["lateral_offset"] = 0.0
	term["lateral_x"] = 0.0
	term["lateral_z"] = 0.0
	term["lateral_vx"] = 0.0
	term["lateral_vz"] = 0.0
	term["axis_error_deg"] = 2.0
	term["rcs_fuel"] = float(selected_vehicle.propellant_mass) if selected_vehicle != null and is_instance_valid(selected_vehicle) else 10.0
	docking_session["terminal"] = term
	docking_session["phase"] = "terminal"
	_apply_manual_docking_geometry(term)


func _manual_target_basis(axis_error_deg: float) -> Basis:
	var flip := Basis(Vector3.RIGHT, PI)
	var misalign := Basis(Vector3.FORWARD, deg_to_rad(axis_error_deg))
	return flip * misalign


func _apply_manual_docking_geometry(term: Dictionary) -> void:
	var plan: Dictionary = docking_session.get("plan", {}) if docking_session.get("plan", {}) is Dictionary else {}
	var target_id := str(plan.get("target_id", ""))
	if not contact_targets.has(target_id) or selected_vehicle == null or not is_instance_valid(selected_vehicle):
		return
	var held: Dictionary = contact_targets[target_id]
	var proxy = held.get("proxy", null)
	var target_body = held.get("body", null)
	if proxy == null or not is_instance_valid(proxy) or target_body == null or not is_instance_valid(target_body):
		return
	var tip_a := _port_tip_local(selected_vehicle)
	var tip_b := _port_tip_local(target_body)
	var basis: Basis = _manual_target_basis(float(term.get("axis_error_deg", 2.0)))
	var desired_tip := tip_a + Vector3(float(term.get("lateral_x", 0.0)), float(term.get("distance", 0.0)), float(term.get("lateral_z", 0.0)))
	proxy.local_basis = basis
	proxy.local_offset = desired_tip - basis * tip_b
	proxy._sync_transform()


func _measure_docking_ports() -> Dictionary:
	var plan: Dictionary = docking_session.get("plan", {}) if docking_session.get("plan", {}) is Dictionary else {}
	var target_id := str(plan.get("target_id", ""))
	if not contact_targets.has(target_id) or selected_vehicle == null or not is_instance_valid(selected_vehicle):
		return {}
	var target_body = contact_targets[target_id].get("body", null)
	if target_body == null or not is_instance_valid(target_body):
		return {}
	var pa: Dictionary = CraftContactBodyScript.port_face_pose(selected_vehicle)
	var pb: Dictionary = CraftContactBodyScript.port_face_pose(target_body)
	if pa.is_empty() or pb.is_empty():
		return {}
	var pos_a: Vector3 = pa.get("position", Vector3.ZERO)
	var pos_b: Vector3 = pb.get("position", Vector3.ZERO)
	var axis_a: Vector3 = (pa.get("axis", Vector3.UP) as Vector3).normalized()
	var axis_b: Vector3 = (pb.get("axis", Vector3.DOWN) as Vector3).normalized()
	var gap_vec := pos_b - pos_a
	var axial := gap_vec.dot(axis_a)
	var lateral := (gap_vec - axis_a * axial).length()
	var facing := clampf(-axis_b.dot(axis_a), -1.0, 1.0)
	var axis_error := rad_to_deg(acos(facing))
	return {"gap_m": axial, "lateral_m": lateral, "axis_error_deg": axis_error, "face_a": "port", "face_b": "port"}


func _spawn_proxy_if_near(plan: Dictionary, fleet = null) -> void:
	if fleet == null:
		fleet = _ensure_craft_fleet()
	var target_id := str(plan.get("target_id", ""))
	var rec: Dictionary = fleet.get_craft(target_id)
	if rec.is_empty():
		_detach_docking_proxy()
		return
	var sa: Dictionary = (plan.get("coast_stop_state", {}) as Dictionary) if plan.get("coast_stop_state", {}) is Dictionary else {}
	var sb: Dictionary = {}
	var ut := current_fleet_time()
	if sa.is_empty():
		sa = _active_orbit_state()
	if not sa.is_empty():
		sb = CraftRailsScript.state_for_craft(rec, ut)
	else:
		sb = CraftRailsScript.state_for_craft(rec, ut)
	var dist := 1e9
	if not sa.is_empty() and not sb.is_empty():
		dist = DockingScript._distance(sa, sb)
	if dist > DockingScript.PAIR_MIN_M + 1.0:
		_detach_docking_proxy()
		return
	var offset := Vector3(
		float(sb.get("x", 0.0)) - float(sa.get("x", 0.0)),
		float(sb.get("z", 0.0)) - float(sa.get("z", 0.0)),
		float(sb.get("y", 0.0)) - float(sa.get("y", 0.0)))
	_spawn_docking_target_proxy(rec, offset)


func _active_orbit_state() -> Dictionary:
	var os = get_orbit_session()
	if os != null and os.state is Dictionary and not (os.state as Dictionary).is_empty():
		return (os.state as Dictionary).duplicate(true)
	var fleet = _ensure_craft_fleet()
	var active: Dictionary = fleet.active_craft()
	if active.is_empty():
		return {}
	return CraftRailsScript.state_for_craft(active, current_fleet_time())


## Round 41: the docking target now uses the same real-body registry as every
## other fleet or station target inside 250 m. There is no fallback box.
func _spawn_docking_target_proxy(record: Dictionary, local_offset: Vector3 = Vector3.ZERO, local_basis: Basis = Basis.IDENTITY) -> bool:
	var target_id := str(record.get("id", ""))
	if target_id == "":
		_detach_docking_proxy()
		return false
	if _docking_proxy_id != "" and _docking_proxy_id != target_id:
		remove_contact_target(_docking_proxy_id)
	_docking_proxy_id = target_id
	var ok := sync_contact_target(target_id, record, local_offset, local_basis)
	if not ok:
		_docking_proxy_id = ""
	docking_proxy_kind = "real_body" if ok else "none"
	return ok


## Enter, keep or leave the 250 m gate. One build per encounter; a target
## already in range only updates its local offset.
func sync_contact_target(target_id: String, record: Dictionary, local_offset: Vector3 = Vector3.ZERO, local_basis: Basis = Basis.IDENTITY) -> bool:
	if target_id == "":
		return false
	if local_offset.length() > CraftContactProxyScript.TARGET_RANGE_M:
		remove_contact_target(target_id)
		return false
	if selected_vehicle == null or not is_instance_valid(selected_vehicle):
		return false
	if contact_targets.has(target_id):
		var held: Dictionary = contact_targets[target_id]
		var held_proxy = held.get("proxy", null)
		var held_body = held.get("body", null)
		if held_proxy != null and is_instance_valid(held_proxy) and held_body != null and is_instance_valid(held_body):
			held_proxy.local_offset = local_offset
			held_proxy.local_basis = local_basis
			held_proxy._sync_transform()
			return true
		contact_targets.erase(target_id)
	if stack_scene == null:
		_ensure_vehicle_scenes()
	var design_data = record.get("design", null)
	if not (design_data is Dictionary) or (design_data as Dictionary).is_empty() or stack_scene == null:
		return false
	var design = RocketDesignScript.from_dict(design_data)
	var host: Node = world_node if world_node != null else get_parent()
	var body = _apply_live_vehicle_design(design, {
		"proxy": true,
		"name": "ContactTarget_" + target_id,
		"vehicle_name": str(record.get("name", "Target")),
		"host": host,
		"global_transform": selected_vehicle.global_transform * Transform3D(local_basis, local_offset),
	})
	if body == null or not is_instance_valid(body) or not (body is RigidBody3D):
		return false
	body.collision_layer = 0
	body.collision_mask = 0
	var proxy = CraftContactProxyScript.new()
	proxy.name = "ContactProxy_" + target_id
	host.add_child(proxy)
	if not proxy.attach_target(selected_vehicle, body, target_id, local_offset, local_basis):
		proxy.queue_free()
		body.queue_free()
		return false
	contact_targets[target_id] = {"proxy": proxy, "body": body}
	contact_build_count += 1
	docking_proxy_vehicle = body
	var shape_names: Array = []
	for raw in body.get_children():
		if raw is CollisionShape3D:
			shape_names.append(str(raw.name))
	body.set_meta("contact_id", target_id)
	body.set_meta("contact_visual_transform", body.global_transform)
	return true


func remove_contact_target(target_id: String) -> bool:
	if target_id == "" or not contact_targets.has(target_id):
		return false
	var held: Dictionary = contact_targets[target_id]
	contact_targets.erase(target_id)
	var proxy = held.get("proxy", null)
	var body = held.get("body", null)
	if proxy != null and is_instance_valid(proxy):
		proxy.detach_proxy()
		proxy.queue_free()
	if body != null and is_instance_valid(body):
		if docking_proxy_vehicle == body:
			docking_proxy_vehicle = null
		body.queue_free()
	contact_free_count += 1
	if _docking_proxy_id == target_id:
		_docking_proxy_id = ""
	return true


func _detach_docking_proxy() -> void:
	for id in contact_targets.keys():
		remove_contact_target(str(id))
	_docking_proxy_id = ""
	if docking_proxy_vehicle != null and is_instance_valid(docking_proxy_vehicle):
		docking_proxy_vehicle.queue_free()
	docking_proxy_vehicle = null
	docking_proxy_kind = "none"


func step_docking(dt: float, input: Dictionary = {}) -> Dictionary:
	if docking_session.is_empty() or not bool(docking_session.get("ok", false)):
		return docking_session
	var out: Dictionary = {}
	if str(docking_session.get("mode", "")) == "manual" and not contact_targets.is_empty():
		var dv := Vector3.ZERO
		if selected_vehicle != null and is_instance_valid(selected_vehicle):
			dv = selected_vehicle.manual_docking_rcs_step(dt)
			var os = get_orbit_session()
			if os != null:
				os.ship_prop = clampf(float(selected_vehicle.propellant_mass), 0.0, maxf(float(os.ship_prop_max), float(selected_vehicle.propellant_mass)))
			sync_fleet_fuel_from_live()
		out = DockingScript.manual_live_step(docking_session, dv, dt, float(selected_vehicle.propellant_mass) if selected_vehicle != null and is_instance_valid(selected_vehicle) else 0.0)
		_apply_manual_docking_geometry(out.get("terminal", {}) if out.get("terminal", {}) is Dictionary else {})
	else:
		var inp: Dictionary = input if not input.is_empty() else docking_manual_input
		out = DockingScript.session_step(docking_session, dt, inp)
	docking_session = out
	if bool(out.get("captured", false)):
		var fleet = _ensure_craft_fleet()
		var plan: Dictionary = out.get("plan", {}) if out.get("plan", {}) is Dictionary else {}
		if str(out.get("mode", "")) == "manual":
			var measured := _measure_docking_ports()
			var outcome: Dictionary = DockingScript.contact_outcome(
				str(measured.get("face_a", "")), str(measured.get("face_b", "")),
				float((out.get("terminal", {}) as Dictionary).get("closing_speed", 0.0)),
				float(measured.get("lateral_m", 99.0)), float(measured.get("axis_error_deg", 99.0)))
			out["port_capture"] = {"gap_m": float(measured.get("gap_m", 0.0)), "lateral_m": float(measured.get("lateral_m", 0.0)), "axis_error_deg": float(measured.get("axis_error_deg", 0.0)), "closing_speed": float((out.get("terminal", {}) as Dictionary).get("closing_speed", 0.0)), "outcome": outcome}
			if not bool(outcome.get("capture", false)) or absf(float(measured.get("gap_m", 99.0))) > DockingScript.CONTACT_M + 0.06:
				out["captured"] = false
				out["aborted"] = true
				out["craft_intact"] = true
				out["phase"] = "aborted"
				out["ok"] = false
				out["abort_reason"] = "Docking aborted: " + str(outcome.get("reason", "port capture failed"))
				docking_session = out
				_detach_docking_proxy()
				return docking_session
		_apply_docking_match_burn(plan)
		var docked: Dictionary = fleet.dock_to_target(plan, {"ut": float(plan.get("intercept_ut", current_fleet_time()))})
		if bool(docked.get("ok", false)):
			_apply_docking_to_live(docked, fleet)
			docking_session["dock_result"] = docked
			docking_session["phase"] = "docked"
			docking_session["ok"] = true
			hud_notify("Docked: two sections", 2.5)
		else:
			docking_session["phase"] = "dock_refused"
			docking_session["dock_refused_reason"] = str(docked.get("reason", "Can't dock."))
			if AudioManagerScript.instance:
				AudioManagerScript.instance.play_refusal(str(docking_session["dock_refused_reason"]))
		_detach_docking_proxy()
	elif bool(out.get("aborted", false)):
		_detach_docking_proxy()
		hud_notify(str(out.get("abort_reason", "Docking aborted")), 2.5)
	return docking_session


func abort_docking(reason: String = "pilot pressed Stop") -> Dictionary:
	if docking_session.is_empty():
		return {}
	DockingScript.abort_session(docking_session, reason)
	_detach_docking_proxy()
	return docking_session


func _apply_docking_to_live(docked: Dictionary, fleet) -> void:
	var stop_ut := float(docked.get("ut", current_fleet_time()))
	fleet.data["ut"] = stop_ut
	var active: Dictionary = fleet.active_craft()
	if active.is_empty():
		return
	var os = get_orbit_session()
	if os != null and str(active.get("body", "")) == str(os.frame):
		var mu: float = CraftRailsScript.body_mu(str(os.frame))
		var st: Dictionary = CraftRailsScript.state_for_craft(active, stop_ut)
		if OrbitMathScript.state_finite(st):
			os.state = st
			os.time = stop_ut
			os.warp_multiplier = 1.0
			if os.has_method("_refresh_events"):
				os._refresh_events()
		_warp_index = 0
		Engine.time_scale = 1.0


func _apply_docking_match_burn(plan: Dictionary) -> void:
	var match_dv := float(plan.get("match_dv", 0.0))
	if match_dv <= 1e-6:
		return
	var v = selected_vehicle if selected_vehicle != null and is_instance_valid(selected_vehicle) else current_ship
	if v == null or not is_instance_valid(v) or float(v.propellant_mass) <= 0.0:
		return
	var isp: float = maxf(1.0, float(v.specific_impulse))
	var m0: float = float(v.dry_mass) + float(v.propellant_mass)
	var m_after: float = m0 / exp(match_dv / (isp * 9.80665))
	var prop_after: float = clampf(m_after - float(v.dry_mass), 0.0, float(v.propellant_mass))
	v.propellant_mass = prop_after
	v.mass = float(v.dry_mass) + prop_after
	var os = get_orbit_session()
	if os != null:
		os.ship_prop = clampf(prop_after, 0.0, maxf(float(os.ship_prop_max), prop_after))
	sync_fleet_fuel_from_live()


func undock_active_assembly(separation_mps: float = DockingScript.SEPARATION_MPS) -> Dictionary:
	var fleet = _ensure_craft_fleet()
	sync_fleet_fuel_from_live()
	var out: Dictionary = fleet.undock_assembly(fleet.active_id(), separation_mps, {"ut": current_fleet_time()})
	if bool(out.get("ok", false)):
		_apply_docking_to_live(out, fleet)
		sync_live_fuel_from_fleet()
		docking_session = {}
		hud_notify("Undocked: %d craft" % (out.get("craft_ids", []) as Array).size(), 2.5)
	return out


func _set_record_section_fuel(craft: Dictionary, section: int, amount: float) -> void:
	if craft.is_empty():
		return
	var remaining := maxf(0.0, amount)
	for raw in (craft.get("parts", []) as Array):
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw
		if int(p.get("section", 0)) != section:
			continue
		var fuel = p.get("fuel", [])
		if not (fuel is Array):
			continue
		for item in (fuel as Array):
			if not (item is Array) or (item as Array).size() < 2:
				continue
			var mx: float = maxf(0.0, float((item as Array)[1]))
			var cur: float = minf(mx, remaining)
			(item as Array)[0] = cur
			remaining -= cur


func _record_section_fuel(craft: Dictionary, section: int) -> float:
	if craft.is_empty():
		return 0.0
	var total := 0.0
	for raw in (craft.get("parts", []) as Array):
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw
		if int(p.get("section", 0)) != section:
			continue
		var fuel = p.get("fuel", [])
		if not (fuel is Array):
			continue
		for item in (fuel as Array):
			if item is Array and (item as Array).size() >= 2:
				total += maxf(0.0, float((item as Array)[0]))
	return total


## Round 43: the docked/undocked record fuel and the live ship share one value.
func sync_live_fuel_from_fleet() -> void:
	var fleet = _ensure_craft_fleet()
	if fleet == null:
		return
	var active: Dictionary = fleet.active_craft()
	if active.is_empty():
		return
	var prop := _record_section_fuel(active, 0)
	var os = get_orbit_session()
	if os != null:
		os.ship_prop = clampf(prop, 0.0, maxf(float(os.ship_prop_max), prop))
	for v in [current_ship, selected_vehicle]:
		if v != null and is_instance_valid(v):
			v.propellant_mass = clampf(prop, 0.0, maxf(float(v.max_propellant), prop))
			v.mass = float(v.dry_mass) + float(v.propellant_mass)


func sync_fleet_fuel_from_live() -> void:
	var fleet = _ensure_craft_fleet()
	if fleet == null:
		return
	var active: Dictionary = fleet.active_craft()
	if active.is_empty():
		return
	var v = selected_vehicle if selected_vehicle != null and is_instance_valid(selected_vehicle) else current_ship
	if v == null or not is_instance_valid(v):
		return
	_set_record_section_fuel(active, 0, float(v.propellant_mass))


func docking_proxy_kind_for_test() -> String:
	return docking_proxy_kind


func hud_notify(msg: String, secs: float = 2.0) -> void:
	if hud_controller != null and hud_controller.has_method("show_notification"):
		hud_controller.show_notification(msg, secs)


func _fleet_context() -> Dictionary:
	var throttle := 0.0
	var alt := 0.0
	var speed := 0.0
	var engines_on := false
	if selected_vehicle != null and is_instance_valid(selected_vehicle):
		throttle = maxf(float(selected_vehicle.current_throttle), float(selected_vehicle.target_throttle))
		alt = maxf(0.0, float(selected_vehicle.altitude_asl))
		speed = float(selected_vehicle.total_speed)
		engines_on = bool(selected_vehicle.engine_ignited) or float(selected_vehicle.current_throttle) > 0.0001
	# Round 43: the analytic orbital session owns altitude and speed on orbit;
	# the frozen 3D ship keeps its last ascent altitude.
	var os_now = get_orbit_session()
	if os_now != null and os_now.state is Dictionary and not (os_now.state as Dictionary).is_empty():
		var radius: float = OrbitMathScript.radius(os_now.state)
		var body_r: float = CraftRailsScript.body_radius(str(os_now.frame))
		if radius > 0.0 and body_r > 0.0:
			alt = maxf(0.0, radius - body_r)
			speed = OrbitMathScript.speed(os_now.state)
	var planet := get_selected_planet()
	var atm_top := 0.0
	if float(planet.get("surface_density", 0.0)) > 0.0:
		atm_top = float(planet.get("atmosphere_top", 0.0))
	var in_atm := atm_top > 0.0 and alt < atm_top and is_game_active
	var os = get_orbit_session()
	var safe := false
	if os != null and str(os.phase) == "STABLE_ORBIT":
		safe = true
	var docking_busy := not docking_session.is_empty() and bool(docking_session.get("ok", false)) and str(docking_session.get("phase", "")) != "docked"
	var sm = staging_manager
	var dynamic_flight := false
	if is_game_active and sm != null and not safe:
		var st := int(sm.current_state)
		dynamic_flight = st == StagingManagerScript.MissionState.ASCENT
	return {"throttle": throttle, "engines_on": engines_on, "in_atmosphere": in_atm,
		"safe_orbit": safe, "speed": speed, "docking_transition": docking_busy,
		"docking": docking_busy, "dynamic_flight": dynamic_flight}


func switch_active_craft(craft_id: String) -> bool:
	if craft_fleet == null:
		return false
	var ctx := _fleet_context()
	var reason: String = craft_fleet.fly_block_reason(craft_id, ctx)
	if reason != "":
		if hud_controller and hud_controller.has_method("show_notification"):
			hud_controller.show_notification(reason, 2.4)
		return false
	var target: Dictionary = craft_fleet.get_craft(craft_id)
	var design = _design_from_craft_record(target)
	if design == null:
		reason = "Can't switch: this craft has no saved rocket design."
		if hud_controller and hud_controller.has_method("show_notification"):
			hud_controller.show_notification(reason, 2.4)
		return false
	var old_id: String = str(craft_fleet.active_id())
	var ok: bool = craft_fleet.switch_to(craft_id, ctx)
	if not ok:
		return false
	var placement := _fleet_placement_for(craft_id, target, design)
	var stack = _apply_live_vehicle_design(design, placement)
	if stack == null:
		craft_fleet.data["active"] = old_id
		if hud_controller and hud_controller.has_method("show_notification"):
			hud_controller.show_notification("Can't switch: the rocket could not be built.", 2.4)
		return false
	live_swap_count += 1
	if hud_controller and hud_controller.has_method("show_notification"):
		hud_controller.show_notification("Switched to %s" % craft_fleet.craft_display_name(craft_id), 2.0)
	return true


func _design_from_craft_record(record: Dictionary):
	if record.is_empty():
		return null
	var d = record.get("design", null)
	if d is Dictionary and not (d as Dictionary).is_empty():
		return RocketDesignScript.from_dict(d)
	# Old v4 records without design metadata: rebuild the ids from saved parts.
	var ids := {"booster_engine_id": "", "booster_tank_id": "", "ship_engine_id": "", "ship_tank_id": "", "nose_id": "", "fins_id": ""}
	for raw in (record.get("parts", []) as Array):
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw
		var key := ""
		match str(p.get("type", "")):
			"booster_engine", "engine": key = "booster_engine_id"
			"booster_tank", "tank": key = "booster_tank_id"
			"ship_engine": key = "ship_engine_id"
			"ship_tank": key = "ship_tank_id"
			"nose": key = "nose_id"
			"fins": key = "fins_id"
		if key != "" and str(ids[key]) == "":
			ids[key] = str(p.get("variant", ""))
	for key in ids.keys():
		if str(ids[key]) == "":
			return null
	return RocketDesignScript.from_dict(ids)


## Per-stage saved propellant from the fleet record parts (tanks only).
func _craft_stage_fuel(record: Dictionary, design) -> Array:
	var booster := 0.0
	var ship := 0.0
	var saw_tank := false
	for raw in (record.get("parts", []) as Array):
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw
		if not CraftPartsScript.is_tank(p) or CraftPartsScript.is_engine(p):
			continue
		var cur := 0.0
		var fuel = p.get("fuel", [])
		if fuel is Array:
			for item in (fuel as Array):
				if item is Array and (item as Array).size() >= 1:
					cur += float((item as Array)[0])
		else:
			var mx := 0.0
			for cat in ["booster_tank", "ship_tank"]:
				var row: Dictionary = load("res://scripts/part_catalog.gd").get_part(cat, str(p.get("variant", "")))
				if not row.is_empty():
					mx = float(row.get("propellant_kg", 0.0))
					break
			cur = mx
		saw_tank = true
		if int(p.get("section", 0)) == 0:
			booster += cur
		else:
			ship += cur
	if not saw_tank:
		return [float(design.booster_propellant_kg()), float(design.ship_propellant_kg())]
	return [booster, ship]


func _fleet_placement_for(craft_id: String, record: Dictionary, design) -> Dictionary:
	var mode := str(record.get("mode", "pad"))
	var docked := bool(record.get("docked", false))
	var stage_fuel := _craft_stage_fuel(record, design)
	var out := {"mode": mode, "freeze": true, "stage_fuel": stage_fuel,
		"propellant_mass": float(stage_fuel[0]) + float(stage_fuel[1]),
		"live_flight_state": "docked" if docked else ("orbit" if mode == "orbit" else mode),
		"docked_sections": (record.get("sections", []) as Array).duplicate(true),
		"craft_id": craft_id}
	if mode == "orbit" or mode == "landed":
		var body := str(record.get("body", "earth"))
		var planet: Dictionary = PlanetCatalogScript.get_planet(body)
		var radius := maxf(1.0, float(planet.get("radius_m", 6371000.0)))
		var st: Dictionary = CraftRailsScript.state_for_craft(record, current_fleet_time())
		out["position"] = Vector3(-float(st.get("x", 0.0)), float(st.get("y", 0.0)) - radius, float(st.get("z", 0.0)))
		out["velocity"] = Vector3(-float(st.get("vx", 0.0)), float(st.get("vy", 0.0)), float(st.get("vz", 0.0)))
		out["orbit_state"] = st
		out["body"] = body
	else:
		out["position"] = Vector3(0.0, 5.0, 0.0)
		out["freeze"] = true
	return out


func request_new_rocket() -> bool:
	if craft_fleet != null:
		craft_fleet.autosave("new_rocket")
	# Round 31: the current flight ends here; do not keep a Resume trap.
	SaveStoreScript.clear_flight_slot()
	_pending_result = {}
	_phase_checkpoints = {}
	return_to_menu()
	return true

func discard_flight() -> bool:
	# Round 31: real discard path from Pause. Fleet craft stay saved.
	SaveStoreScript.clear_flight_slot()
	_pending_result = {}
	_phase_checkpoints = {}
	return_to_menu()
	return true


func accept_auto_land_offer(booster_id: String = "") -> bool:
	if craft_fleet == null:
		return false
	var ok: bool = craft_fleet.accept_auto_land(booster_id)
	if ok and hud_controller and hud_controller.has_method("show_notification"):
		hud_controller.show_notification("Booster landed automatically", 2.2)
	return ok


## Legacy distance helper. It no longer creates a box. A target inside range
## must already have its real design body in contact_targets.
func sync_craft_contact_proxy(active_pos: Vector3, target_pos: Vector3, target_id: String = "", local_offset: Vector3 = Vector3.ZERO) -> bool:
	if not CraftContactProxyScript.within_range(active_pos, target_pos, 250.0):
		if target_id != "":
			remove_contact_target(target_id)
		return false
	if not contact_targets.has(target_id):
		return false
	var held: Dictionary = contact_targets[target_id]
	var proxy = held.get("proxy", null)
	if proxy == null or not is_instance_valid(proxy):
		return false
	proxy.local_offset = local_offset
	proxy._sync_transform()
	return true


func _sync_fleet_orbit() -> void:
	if craft_fleet == null:
		return
	var active: Dictionary = craft_fleet.active_craft()
	if active.is_empty():
		return
	var os = get_orbit_session()
	if os == null or not (os.state is Dictionary):
		return
	var body := str(os.frame).to_lower()
	if body == "":
		body = str(get_selected_planet().get("id", "earth"))
	var mu: float = CraftRailsScript.body_mu(body)
	if mu <= 0.0:
		return
	var el: Dictionary = CraftRailsScript.elements_from_state(os.state, mu)
	if not bool(el.get("valid", false)):
		return
	active["mode"] = "orbit"
	active["body"] = body
	active["epoch"] = float(os.time)
	active["orbit"] = el.get("orbit", {})
	# Round 43: keep the ship record tank on the live orbital propellant.
	if os.ship_prop > 0.0 or os.ship_prop_max > 0.0:
		_set_record_section_fuel(active, 0, float(os.ship_prop))


func _on_craft_launch() -> void:
	if craft_fleet == null:
		return
	var design := _current_design()
	var mission := _current_mission()
	craft_fleet.record_launch(design, mission, {}, str(mission.get("planet_id", get_selected_planet().get("id", "earth"))))


func _on_craft_separation() -> void:
	if craft_fleet == null:
		return
	var ship_state := {}
	var os = get_orbit_session()
	if os != null and os.state is Dictionary:
		ship_state = (os.state as Dictionary).duplicate(true)
	var offer: Dictionary = craft_fleet.split_for_separation(ship_state, ship_state)
	if bool(offer.get("offer", false)) and hud_controller and hud_controller.has_method("show_notification"):
		hud_controller.show_notification("Land booster automatically? Accept in Fleet on Map.", 5.0)


func _current_design() -> RocketDesign:
	if rocket_design == null:
		rocket_design = RocketDesignScript.default_design()
	return rocket_design

func get_selected_mission_id() -> String:
	return str(_current_mission().get("id", MissionCatalogScript.get_default_id()))

func get_selected_mission() -> Dictionary:
	var mission := _current_mission()
	mission["planet"] = PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))
	return mission

func get_selected_planet() -> Dictionary:
	return PlanetCatalogScript.get_planet(str(_current_mission().get("planet_id", "earth")))

func get_rocket_design() -> RocketDesign:
	return _current_design()

## Returns "" when the selected rocket can lift off from the selected mission's
## world. Round 8 checks mission/world entitlement and locked rocket parts
## first, then TWR below StagingManager.LAUNCH_TWR_MIN.
func get_launch_block_reason() -> String:
	var mission_id := get_selected_mission_id()
	if not EntitlementsScript.is_mission_unlocked(mission_id):
		var mission := _current_mission()
		var mreason := EntitlementsScript.mission_lock_reason(mission_id)
		return "Launch blocked: %s is locked. %s" % [str(mission.get("name", mission_id)), mreason]
	var design := _current_design()
	var missing: Array[String] = design.missing_slots()
	var unknown: Array[String] = design.unknown_slots()
	if not missing.is_empty() or not unknown.is_empty():
		var labels: Array[String] = []
		for cat in missing:
			labels.append(str(RocketDesignScript.SLOT_LABELS.get(cat, cat)))
		for cat in unknown:
			labels.append("%s (unknown part)" % str(RocketDesignScript.SLOT_LABELS.get(cat, cat)))
		return "Launch blocked: %s is incomplete. Missing %s. Finish the stack in the Builder." % [str(design.design_name), ", ".join(PackedStringArray(labels))]
	if not ProgressionScript.design_selectable(design):
		var lock_state: Dictionary = ProgressionScript.design_lock_state(design)
		var lock_reason := str(lock_state.get("reason", ""))
		if lock_reason != "":
			return lock_reason
		return "Launch blocked: %s has locked parts. Choose unlocked parts in the Builder." % str(design.design_name)
	var planet := get_selected_planet()
	var gravity := maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
	return launch_block_reason_for(design.twr(gravity), str(design.design_name), str(planet.get("name", "this world")), gravity)

## Mission compatibility gate used by the Launch buttons (one source: RocketMath /
## MissionDefs). Keeps programmatic flight tests on the shared TWR guard while the
## player-facing Launch action blocks rockets that cannot complete the mission.
func get_mission_block_reason() -> String:
	var mission := _current_mission()
	var mission_id := str(mission.get("id", get_selected_mission_id()))
	var mdef: Dictionary = MissionDefsScript.get_def(mission_id)
	if mdef.is_empty() and mission_id == "earth_orbit_01":
		mdef = MissionDefsScript.get_def("leo_earth")
	if mdef.is_empty():
		return ""
	var design := _current_design()
	if not design.is_complete() or not ProgressionScript.design_selectable(design):
		return ""
	var ids: Array = RocketMathScript.combo_ids_from_design(design)
	var code: int = RocketMathScript.evaluate_mission(ids, mdef)
	if code == 0:
		return ""
	return "Launch blocked: %s cannot complete %s. %s" % [str(design.design_name), str(mdef.get("name", mission_id)), MissionDefsScript.reason_text(code, mdef, design)]

## Shared launch threshold check: the countdown uses the same LAUNCH_TWR_MIN
## constant to decide liftoff, so a rocket that passes this guard can lift off.
func launch_block_reason_for(twr: float, design_name: String, planet_name: String, gravity: float = 9.80665) -> String:
	var required: float = StagingManagerScript.LAUNCH_TWR_MIN
	if twr >= required:
		return ""
	var example := ""
	for preset in RocketDesignScript.presets():
		if preset != null and str(preset.design_name) != design_name and preset.twr(gravity) >= required:
			example = str(preset.design_name)
			break
	var hint := "Choose or build a rocket with TWR %.2f or more." % required
	if example != "":
		hint += " For example %s." % example
	return "Launch blocked: %s has TWR %.2f at %s. It cannot lift off. Needs TWR %.2f or more. %s" % [design_name, twr, planet_name, required, hint]

func can_launch_selected() -> bool:
	return get_launch_block_reason() == ""

## Round 37: stack_spawn_count proves one stack build per launch.
var stack_spawn_count: int = 0

func select_mission(mission_id: String, spawn_preview: bool = true, apply_environment: bool = true, notify: bool = true) -> bool:
	if not MissionCatalogScript.get_ids().has(mission_id) or not ContentDBScript.has_id(ContentDBScript.KIND_MISSION, mission_id):
		return false
	selected_mission_id = mission_id
	ProfileScript.set_selected_mission_id(mission_id)
	SaveStoreScript.set_selected_mission_id(mission_id)
	if notify:
		mission_changed.emit(mission_id)
	if not is_game_active and apply_environment:
		_apply_preview_environment()
		if spawn_preview and stack_scene:
			_spawn_initial_stack()
	return true

## Round 37 launch path: save and select the mission without a preview stack.
## The launch stack job builds the one flight stack.
func select_mission_for_launch(mission_id: String) -> bool:
	return select_mission(mission_id, false)

## Round 37 step 5: select the mission ID for gate checks before the loader is
## shown. World/cloud work stays in the launch world job after the paint wait.
func prepare_launch_selection(mission_id: String) -> bool:
	return select_mission(mission_id, false, false, false)

## Used only when a launch gate blocks after launch selection skipped the preview.
func ensure_selected_preview() -> void:
	if is_game_active:
		return
	_apply_preview_environment()
	if stack_scene:
		_spawn_initial_stack()

## Round 37 step 5: blocked launch restores the legacy full preview selection.
func apply_selected_preview_environment() -> void:
	if is_game_active:
		return
	_apply_preview_environment()

func set_rocket_design(design, spawn_preview: bool = true) -> void:
	if design == null:
		rocket_design = RocketDesignScript.default_design()
	else:
		rocket_design = design
	ProfileScript.set_selected_rocket_name(str(_current_design().design_name))
	SaveStoreScript.set_selected_rocket_name(str(_current_design().design_name))
	rocket_changed.emit(_current_design())
	if spawn_preview and not is_game_active and stack_scene:
		_spawn_initial_stack()

## Load the saved mission and rocket selection. Round 8: SaveStore is the
## source of truth; its load imports legacy pilot_profile.cfg when save.cfg
## is missing, and ProfileScript remains a compatible mirror.
func restore_saved_selection(spawn_stack: bool = true) -> void:
	SaveStoreScript.load_data()
	# Round 11B: SaveStore v2 is the XP/progression source of truth; mirror it
	# into the legacy Profile so title/results rank and stamps match (including
	# XP granted by v1 -> v2 migration).
	ProgressionScript.sync_profile()
	var saved_mission := SaveStoreScript.get_selected_mission_id()
	if MissionCatalogScript.get_ids().has(saved_mission) and ContentDBScript.has_id(ContentDBScript.KIND_MISSION, saved_mission):
		selected_mission_id = saved_mission
	else:
		selected_mission_id = MissionCatalogScript.get_default_id()
	var saved_name := SaveStoreScript.get_selected_rocket_name()
	var resolved: RocketDesign = null
	for design in RocketDesignScript.load_saved_designs():
		if str(design.design_name) == saved_name:
			resolved = design
			break
	if resolved == null:
		for preset in RocketDesignScript.presets():
			if str(preset.design_name) == saved_name:
				resolved = preset
				break
	rocket_design = resolved if resolved != null else RocketDesignScript.default_design()
	mission_changed.emit(get_selected_mission_id())
	rocket_changed.emit(_current_design())
	if not is_game_active:
		_apply_preview_environment()
		if spawn_stack and stack_scene:
			_spawn_initial_stack()

## End the current flight and show the title screen with a fresh stack on the pad.
func return_to_menu() -> void:
	if craft_fleet != null and not craft_fleet.craft_list().is_empty():
		craft_fleet.autosave("leave")
	StoreServiceScript.set_in_flight(false)
	get_tree().paused = false
	is_paused = false
	is_game_active = false
	results_active = false
	_release_flight_inputs()
	_reset_contact_feedback()
	if staging_manager != null:
		staging_manager.reset_conclusion_hold()
	_warp_index = 0
	Engine.time_scale = 1.0
	if AudioManagerScript.instance:
		AudioManagerScript.instance.set_pause_active(false)
		AudioManagerScript.instance.reset_mission_audio()
		AudioManagerScript.instance.cut_engine()
		AudioManagerScript.instance.set_music_scene("title")
	if camera_controller:
		camera_controller.current_mode = camera_controller.CameraMode.CHASE
		camera_controller.is_mouse_dragging = false
		camera_controller.shake_intensity = 0.0
	if hud_controller:
		hud_controller.camera_mode_text = "CHASE"
		hud_controller.banner_timer = 0.0
		hud_controller.mission_elapsed = 0.0
	if menu_controller:
		if menu_controller.has_method("show_pause"):
			menu_controller.show_pause(false)
		if menu_controller.has_method("show_controls"):
			menu_controller.show_controls(false)
		var res_node: Control = menu_controller.get_node_or_null("ResultsScreen")
		if res_node:
			res_node.visible = false
	_apply_preview_environment()
	if stack_scene:
		_spawn_initial_stack()
	if menu_controller and menu_controller.has_method("show_title"):
		menu_controller.show_title(true)
	menu_entered.emit()

func _set_sky_altitude(altitude: float) -> void:
	# Only push a new sky altitude when it really moves; every change refreshes the
	# sky cubemap pass. Round 23: limit pushes to 4 Hz, keep the ground hint live.
	if world_node:
		var ground_hint := world_node.get_node_or_null("LaunchSite/Terrain/Ocean")
		if ground_hint != null and ground_hint.has_method("set_altitude"):
			ground_hint.set_altitude(altitude)
	if absf(altitude - _last_sky_altitude) < maxf(2.0, absf(altitude) * 0.002):
		return
	var big_jump := absf(altitude - _last_sky_altitude) > maxf(SKY_ALT_JUMP_M, absf(_last_sky_altitude) * 0.2)
	if _sky_alt_wait_s >= SKY_ALT_INTERVAL_S or big_jump or _last_sky_altitude < -1.0e8:
		_set_sky_altitude_exact(altitude)
	else:
		_sky_alt_pending = altitude
		_sky_alt_dirty = true

func _flush_sky_altitude(delta: float) -> void:
	_sky_alt_wait_s = minf(_sky_alt_wait_s + maxf(delta, 0.0), SKY_ALT_INTERVAL_S)
	if _sky_alt_dirty and _sky_alt_wait_s >= SKY_ALT_INTERVAL_S:
		_set_sky_altitude_exact(_sky_alt_pending)

func _set_sky_altitude_exact(altitude: float) -> void:
	_last_sky_altitude = altitude
	_sky_alt_pending = altitude
	_sky_alt_dirty = false
	_sky_alt_wait_s = 0.0
	if world_node:
		var ground_hint := world_node.get_node_or_null("LaunchSite/Terrain/Ocean")
		if ground_hint != null and ground_hint.has_method("set_altitude"):
			ground_hint.set_altitude(altitude)
	if not environment_world or not environment_world.environment:
		return
	var sky: Sky = environment_world.environment.sky
	if sky == null:
		return
	if sky.sky_material is ShaderMaterial:
		sky.sky_material.set_shader_parameter("altitude", altitude)
	elif sky.sky_material is ProceduralSkyMaterial:
		var params := AtmosphereScript.get_sky_parameters(altitude)
		var mat := sky.sky_material as ProceduralSkyMaterial
		mat.sky_top_color = params.sky_top
		mat.sky_horizon_color = params.sky_horizon
		mat.ground_bottom_color = params.ground_bottom

func _set_platforms_from_mission(mission: Dictionary) -> void:
	if platform_a:
		var target_a: Vector3 = mission.get("platform_a", Vector3(900.0, 2.0, 60.0))
		platform_a.position = Vector3(target_a.x, target_a.y - platform_a.deck_height_asl, target_a.z)
	if platform_b:
		var target_b: Vector3 = mission.get("platform_b", Vector3(3500.0, 2.0, -60.0))
		platform_b.position = Vector3(target_b.x, target_b.y - platform_b.deck_height_asl, target_b.z)

func _update_camera_platform_views() -> void:
	if camera_controller:
		if platform_a:
			camera_controller.platform_a_cam_pos = platform_a.global_position + Vector3(-100, 50, 70)
		if platform_b:
			camera_controller.platform_b_cam_pos = platform_b.global_position + Vector3(-100, 50, 70)

func _bind_cloud_system() -> void:
	if cloud_system == null:
		cloud_system = get_node_or_null("../CloudSystem") as Node3D
	if cloud_system != null and cloud_system.has_method("bind_scene"):
		cloud_system.bind_scene(world_node, environment_world, directional_sun, camera_controller)
	# Round 16 overlay sits under UI before HUD, so whiteout is below HUD and the
	# contact flash, while drawing over the 3D deck layer.
	var ui := get_node_or_null("../UI")
	if ui != null:
		var overlay := ui.get_node_or_null("CloudOverlay") as CloudOverlay
		if overlay == null:
			overlay = CloudOverlayScript.new()
			overlay.name = "CloudOverlay"
			ui.add_child(overlay)
		var hud := ui.get_node_or_null("HUD")
		if hud != null:
			ui.move_child(overlay, hud.get_index())
		if cloud_system != null and cloud_system.has_method("set_overlay"):
			cloud_system.set_overlay(overlay)

## Round 17: create the fixed pools and under-HUD flash once, before flight.
func _bind_contact_fx() -> void:
	var ui := get_node_or_null("../UI")
	var parent_world := world_node if world_node != null else get_node_or_null("../World")
	if parent_world != null:
		if contact_fx == null or not is_instance_valid(contact_fx):
			var existing := parent_world.get_node_or_null("ContactFX")
			contact_fx = existing if existing != null and existing.has_method("trigger") else ContactFX.new()
			if contact_fx.get_parent() == null:
				contact_fx.name = "ContactFX"
				parent_world.add_child(contact_fx)
		contact_fx.bind_camera(camera_controller)
		contact_fx.apply_tier(QualityTier.current_tier)
		var s := SettingsStore.load_settings()
		contact_fx.set_motion_settings(bool(s.get("reduce_motion", false)), bool(s.get("camera_shake", true)))
	if ui != null:
		if contact_flash == null or not is_instance_valid(contact_flash):
			contact_flash = ui.get_node_or_null("ContactFlash")
			if contact_flash == null:
				contact_flash = ContactFlash.new()
				contact_flash.name = "ContactFlash"
				ui.add_child(contact_flash)
			var hud := ui.get_node_or_null("HUD")
			if hud != null:
				# Draw under every HUD instrument and keep clicks passing through.
				ui.move_child(contact_flash, hud.get_index())

func _reset_contact_feedback() -> void:
	_contact_reported.clear()
	_contact_last_seen.clear()
	contact_event_log.clear()
	if contact_fx != null and is_instance_valid(contact_fx) and contact_fx.has_method("reset"):
		contact_fx.reset()
	if contact_flash != null and is_instance_valid(contact_flash) and contact_flash.has_method("reset"):
		contact_flash.reset()

## Classify and present one contact. The resolver's flags never change outcomes.
func _emit_contact(event: Dictionary) -> Dictionary:
	_bind_contact_fx()
	var contact: Dictionary = ContactResolver.classify(event)
	if contact_fx == null or not is_instance_valid(contact_fx):
		return {"contact": contact, "fx": {}}
	var s := SettingsStore.load_settings()
	var reduced := bool(s.get("reduce_motion", false))
	var shake_on := bool(s.get("camera_shake", true))
	if camera_controller != null and is_instance_valid(camera_controller):
		camera_controller.shake_enabled = shake_on
	contact_fx.bind_camera(camera_controller)
	contact_fx.set_motion_settings(reduced, shake_on)
	contact_fx.apply_tier(QualityTier.current_tier)
	var fx: Dictionary = contact_fx.trigger(contact, true)
	if contact_flash != null and is_instance_valid(contact_flash):
		contact_flash.trigger(bool(contact.get("flags", {}).get("flash_amber", false)), QualityTier.current_tier, reduced, str(contact.get("type", "")))
	var rec := {"event": event.duplicate(true), "contact": contact.duplicate(true), "fx": fx.duplicate(true)}
	contact_event_log.append(rec)
	if contact_event_log.size() > 64:
		contact_event_log.pop_front()
	return rec

func _surface_for_body(body, result: String) -> String:
	if result == "OCEAN_IMPACT":
		return "water"
	if result in ["SAFE_TOUCHDOWN", "HARD_LANDING", "WRONG_PLATFORM", "PLATFORM_MISS"]:
		return "deck"
	var cb = body.contact_body if body != null and is_instance_valid(body) else null
	if cb != null and is_instance_valid(cb):
		if cb.has_method("get_deck_target_position"):
			return "deck"
		if cb is FlightControllerScript:
			return "part"
		var nm := str(cb.name).to_lower()
		if nm.contains("rocket") or nm.contains("booster") or nm.contains("ship"):
			return "part"
		if nm.contains("launchsite") or nm.contains("mount") or nm.contains("tower") or nm.contains("pad"):
			return "tower"
	return "terrain"

func _contact_event_for_body(body, result: String, source: String = "auto") -> Dictionary:
	var vspeed := 0.0
	var hspeed := 0.0
	var tilt := rad_to_deg(body.global_transform.basis.y.angle_to(Vector3.UP)) if body != null and is_instance_valid(body) else 0.0
	var iv: Vector3 = body.impact_velocity if body != null and is_instance_valid(body) else Vector3.ZERO
	if iv.length_squared() < 0.0001 and body != null and is_instance_valid(body):
		iv = body.touchdown_velocity
	if iv.length_squared() < 0.0001 and body != null and is_instance_valid(body):
		iv = body.linear_velocity
	vspeed = iv.y
	hspeed = Vector2(iv.x, iv.z).length()
	var pos: Vector3 = body.global_position if body != null and is_instance_valid(body) else Vector3.ZERO
	var cb = body.contact_body if body != null and is_instance_valid(body) else null
	if cb != null and is_instance_valid(cb) and cb.has_method("get_deck_target_position"):
		pos = cb.get_deck_target_position()
	return {
		"source": source, "result": result, "vehicle": str(body.vehicle_name) if body != null and is_instance_valid(body) else "Vehicle",
		"surface": _surface_for_body(body, result), "position": pos, "normal": Vector3.UP,
		"impact_velocity": iv, "vert_speed": vspeed, "horiz_speed": hspeed, "tilt_deg": tilt,
	}

## Read-only observer of existing FlightController state. No physics writes.
func _observe_contacts() -> void:
	if not is_game_active or is_paused or results_active:
		return
	for body in [current_booster, current_ship]:
		if not is_instance_valid(body) or body.vehicle_name == "Stack":
			continue
		var vid := str(body.vehicle_name)
		var res := str(body.recovery_result)
		if res in ContactResolver.FLIGHT_RESULTS:
			var key := vid + ":result:" + res
			if not _contact_reported.has(key):
				_contact_reported[key] = true
				if res == "SAFE_TOUCHDOWN" and _contact_reported.has(vid + ":first"):
					continue
				_emit_contact(_contact_event_for_body(body, res, "auto"))
			continue
		# First physical deck contact, before the 0.75 s safe settle.
		if body.contact_time > 0.0 and is_instance_valid(body.contact_body) and not _contact_reported.has(vid + ":first"):
			if body.contact_body.has_method("get_deck_target_position"):
				_contact_reported[vid + ":first"] = true
				_emit_contact(_contact_event_for_body(body, "", "touchdown_contact"))

func _atmosphere_planet_setup(mission: Dictionary, planet: Dictionary) -> void:
	var planet_id := str(planet.get("id", "earth"))
	AtmosphereScript.set_active_planet(planet_id)
	_set_platforms_from_mission(mission)
	PlanetThemeScript.apply(planet, world_node, environment_world, directional_sun)
	if cloud_system != null:
		if cloud_system.has_method("attach_planet"):
			var theme = PlanetThemeScript.get_theme(planet_id)
			var radius_m: float = theme.radius_m if theme != null else AtmosphereScript.EARTH_RADIUS
			cloud_system.attach_planet(planet_id, Vector3(0.0, -radius_m, 0.0), radius_m)
		if cloud_system.has_method("set_tier"):
			cloud_system.set_tier(QualityTier.current_tier)
		if directional_sun != null and cloud_system.has_method("update_sun"):
			cloud_system.update_sun(directional_sun.global_transform.basis.z.normalized(), directional_sun.light_color)
		if cloud_system.has_method("update_altitude"):
			cloud_system.update_altitude(0.0)
	var globe_theme = PlanetThemeScript.get_theme(planet_id)
	var globe_radius: float = globe_theme.radius_m if globe_theme != null else AtmosphereScript.EARTH_RADIUS
	_sync_planet_visual(planet_id, globe_radius)
	_set_sky_altitude_exact(0.0)
	_update_camera_platform_views()
	if hud_controller:
		hud_controller.platform_a_pos = platform_a.get_deck_target_position() if platform_a else mission.get("platform_a", Vector3(900.0, 2.0, 60.0))
		hud_controller.platform_b_pos = platform_b.get_deck_target_position() if platform_b else mission.get("platform_b", Vector3(3500.0, 2.0, -60.0))

## Title-screen preview: selected planet palette, platforms and sky at datum.
func _apply_preview_environment() -> void:
	var mission := _current_mission()
	var planet := PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))
	_atmosphere_planet_setup(mission, planet)

## Round 16b: the world the craft orbits uses PlanetVisual (tilt, spin, sun
## direction from DirectionalSun, rings for Saturn/Uranus). CloudSystem stays
## the only owner of cloud shells. The globe sits 0.003% below the local
## terrain radius so the launch-site ground never z-fights with it.
const PLANET_GLOBE_SURFACE_SCALE := 0.99997

func _scene_sun_dir() -> Vector3:
	if directional_sun != null and is_instance_valid(directional_sun):
		var d := directional_sun.global_transform.basis.z.normalized()
		if d.length_squared() > 0.5:
			return d
	var theme = PlanetThemeScript.get_theme(_planet_visual_world if _planet_visual_world != "" else "earth")
	if theme != null:
		return PlanetThemeScript.sun_direction(theme)
	return Vector3(0.0, 0.5, 0.8).normalized()

func _sync_planet_visual(world_id: String, radius_m: float, p_tier: int = -1) -> void:
	var wid := world_id if PlanetDBScript.has_world(world_id) else "earth"
	var tier_now := int(QualityTier.current_tier) if p_tier < 0 else clampi(int(p_tier), QualityTier.Tier.LOW, QualityTier.Tier.HIGH)
	_planet_visual_world = wid
	_planet_visual_radius = maxf(radius_m, 1.0)
	if tier_now == QualityTier.Tier.LOW:
		_drop_planet_visual()
		return
	if world_node == null or not is_instance_valid(world_node):
		return
	if planet_visual == null or not is_instance_valid(planet_visual):
		var existing := world_node.get_node_or_null("PlanetVisual")
		if existing != null and existing.has_method("build"):
			planet_visual = existing
	if planet_visual == null:
		planet_visual = PlanetVisualScript.new()
		planet_visual.name = "PlanetVisual"
		world_node.add_child(planet_visual)
	if planet_visual.world_id != wid or int(planet_visual.tier) != tier_now or planet_visual.get_sphere_node() == null:
		_planet_visual_time = 0.0
		planet_visual.build(wid, tier_now)
	planet_visual.position = Vector3(0.0, -_planet_visual_radius, 0.0)
	planet_visual.scale = Vector3.ONE * PLANET_GLOBE_SURFACE_SCALE
	planet_visual.set_ring_shadow(true)
	planet_visual.set_sun_dir(_scene_sun_dir())
	planet_visual.set_time(_planet_visual_time)
	planet_visual.visible = true
	_update_planet_globe_coverage()

func _drop_planet_visual() -> void:
	if planet_visual != null and is_instance_valid(planet_visual):
		planet_visual.visible = false
		if planet_visual.get_parent() != null:
			planet_visual.get_parent().remove_child(planet_visual)
		planet_visual.free()
	planet_visual = null
	var stale := world_node.get_node_or_null("PlanetVisual") if world_node != null and is_instance_valid(world_node) else null
	if stale != null:
		stale.visible = false
		stale.get_parent().remove_child(stale)
		stale.free()

## Called by QualityTier.apply on every tier change. Low never keeps a globe.
func apply_planet_visual_tier(p_tier: int) -> void:
	if int(p_tier) == QualityTier.Tier.LOW:
		_drop_planet_visual()
		return
	if _planet_visual_world != "" and _planet_visual_radius > 0.0:
		_sync_planet_visual(_planet_visual_world, _planet_visual_radius, int(p_tier))

func _update_planet_visual(delta: float) -> void:
	if planet_visual == null or not is_instance_valid(planet_visual):
		return
	var _pf_t0 := PerfFlightCounters.start()
	_planet_visual_time += delta
	planet_visual.set_time(_planet_visual_time)
	planet_visual.set_sun_dir(_scene_sun_dir())
	PerfFlightCounters.add_usec("globe", _pf_t0)

## Round 23: true only when the curved ground patch covers the full horizon.
## Hand off to the globe before the ground edge ends (4% safety margin).
static func globe_covered_by_ground(planet_radius_m: float, altitude_m: float, grid_radius_m: float) -> bool:
	var r := maxf(planet_radius_m, 0.0)
	var h := maxf(altitude_m, 0.0)
	var g := maxf(grid_radius_m, 0.0)
	if r <= 0.0 or g <= 0.0:
		return false
	var horizon := sqrt(2.0 * r * h + h * h)
	return g >= horizon * GLOBE_COVER_MARGIN

func _update_planet_globe_coverage() -> void:
	if planet_visual == null or not is_instance_valid(planet_visual):
		return
	var ground = null
	if world_node != null and is_instance_valid(world_node):
		ground = world_node.get_node_or_null("LaunchSite/Terrain/Ocean")
	var alt := 0.0
	if selected_vehicle != null and is_instance_valid(selected_vehicle):
		alt = float(selected_vehicle.altitude_asl)
	var covered := false
	if ground != null and bool(ground.get("visible")) and ground.get("grid_radius") != null:
		covered = globe_covered_by_ground(_planet_visual_radius, alt, float(ground.get("grid_radius")))
	if planet_visual.has_method("set_globe_visible"):
		planet_visual.set_globe_visible(not covered)

## Apply the selected RocketDesign to a Stack FlightController.
func _configure_stack_design(stack) -> void:
	if not is_instance_valid(stack):
		return
	var design := _current_design()
	var combo: Dictionary = RocketMathScript.combo_from_design(design)
	if bool(combo.get("valid", false)):
		stack.dry_mass = float(combo.m_db) + float(combo.m_ds)
		stack.propellant_mass = float(combo.m_pb) + float(combo.m_ps)
		stack.max_propellant = float(combo.m_pb) + float(combo.m_ps)
		stack.max_thrust = float(combo.Tb)
		stack.specific_impulse = float(combo.Ib)
		stack.specific_impulse_sl = float(combo.Ib_sl)
		stack.specific_impulse_vac = float(combo.Ib_vac)
		stack.min_throttle = float(combo.booster_throttle_min)
	else:
		stack.dry_mass = design.stack_dry_mass_kg()
		stack.propellant_mass = design.stack_propellant_kg()
		stack.max_propellant = design.stack_propellant_kg()
		stack.max_thrust = design.stack_thrust_n()
		stack.specific_impulse = design.specific_impulse_s()
	stack.drag_cross_section_side = 450.0 * (design.stack_height_m() / 120.0)
	stack.configure_mass_model(design.booster_height_m(), design.ship_height_m(),
		design.ship_dry_mass_kg(), design.ship_propellant_kg(), design.booster_propellant_kg())
	stack.configure_visual_design(str(design.livery_id), str(design.nose_id), str(design.fins_id), design)

## Apply mission world, platforms, staging profile and rocket before flight/restart.
func _apply_selected_mission_for_flight() -> void:
	var mission := _current_mission()
	var planet := PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))
	_atmosphere_planet_setup(mission, planet)
	if staging_manager:
		staging_manager.staging_altitude = float(mission.get("separation_altitude", 32000.0))
		staging_manager.staging_speed = float(mission.get("separation_speed", 1000.0))

func _setup_default_inputs() -> void:
	var mappings := {
		"launch": [KEY_ENTER, KEY_KP_ENTER],
		"switch_vehicle": [KEY_V],
		"cycle_camera": [KEY_C],
		"toggle_autopilot": [KEY_G],
		"toggle_engine": [KEY_SPACE],
		"throttle_up": [KEY_UP],
		"throttle_down": [KEY_DOWN],
		"pitch_up": [KEY_W],
		"pitch_down": [KEY_S],
		"yaw_left": [KEY_A],
		"yaw_right": [KEY_D],
		"roll_left": [KEY_Q],
		"roll_right": [KEY_E],
		"cut_engine": [KEY_X],
		"toggle_attitude_assist": [KEY_T],
		"restart_mission": [KEY_R],
		"pause_game": [KEY_ESCAPE],
		"translate_fore": [KEY_I],
		"translate_aft": [KEY_K],
		"translate_left": [KEY_J],
		"translate_right": [KEY_L],
		"translate_up": [KEY_U],
		"translate_down": [KEY_O],
		"toggle_translation_mode": [KEY_H],
		"toggle_fine_mode": [KEY_F],
	}
	for action: String in mappings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var existing := InputMap.action_get_events(action)
		if existing.is_empty():
			for keycode: int in mappings[action]:
				var ev := InputEventKey.new()
				ev.physical_keycode = keycode as Key
				InputMap.action_add_event(action, ev)
	# Round 42 gamepad map. Left stick rotates, right stick translates (x lateral,
	# y fore/aft), bumpers roll, D-pad up/down moves vertically, Y/FINE and X/MOVE.
	var joy_axes := {
		"yaw_left": [JOY_AXIS_LEFT_X, -1.0], "yaw_right": [JOY_AXIS_LEFT_X, 1.0],
		"pitch_up": [JOY_AXIS_LEFT_Y, -1.0], "pitch_down": [JOY_AXIS_LEFT_Y, 1.0],
		"translate_left": [JOY_AXIS_RIGHT_X, -1.0], "translate_right": [JOY_AXIS_RIGHT_X, 1.0],
		"translate_fore": [JOY_AXIS_RIGHT_Y, -1.0], "translate_aft": [JOY_AXIS_RIGHT_Y, 1.0],
	}
	var joy_buttons := {
		"roll_left": JOY_BUTTON_LEFT_SHOULDER, "roll_right": JOY_BUTTON_RIGHT_SHOULDER,
		"translate_up": JOY_BUTTON_DPAD_UP, "translate_down": JOY_BUTTON_DPAD_DOWN,
		"toggle_translation_mode": JOY_BUTTON_Y, "toggle_fine_mode": JOY_BUTTON_X,
	}
	for action: String in joy_axes:
		if not InputMap.has_action(action):
			continue
		var has_axis := false
		for existing in InputMap.action_get_events(action):
			if existing is InputEventJoypadMotion and int((existing as InputEventJoypadMotion).axis) == int(joy_axes[action][0]):
				has_axis = true
				break
		if not has_axis:
			var jm := InputEventJoypadMotion.new()
			jm.axis = int(joy_axes[action][0]) as JoyAxis
			jm.axis_value = float(joy_axes[action][1])
			InputMap.action_add_event(action, jm)
	for action: String in joy_buttons:
		if not InputMap.has_action(action):
			continue
		var has_button := false
		for existing in InputMap.action_get_events(action):
			if existing is InputEventJoypadButton and int((existing as InputEventJoypadButton).button_index) == int(joy_buttons[action]):
				has_button = true
				break
		if not has_button:
			var jb := InputEventJoypadButton.new()
			jb.button_index = int(joy_buttons[action]) as JoyButton
			InputMap.action_add_event(action, jb)

func _connect_platform_signals() -> void:
	if platform_a:
		platform_a.vehicle_touchdown.connect(_on_platform_touchdown)
	if platform_b:
		platform_b.vehicle_touchdown.connect(_on_platform_touchdown)
	if staging_manager:
		staging_manager.countdown_tick.connect(func(seconds: int):
			if hud_controller: hud_controller.show_notification("T−%d / automatic launch sequence" % seconds, 1.5)
			if seconds >= 1 and seconds <= 3 and AudioManagerScript.instance:
				AudioManagerScript.instance.notify_voice("countdown_%d" % seconds))
		staging_manager.liftoff_occurred.connect(_on_liftoff_occurred)
		staging_manager.staging_occurred.connect(_on_staging_occurred)
		staging_manager.mission_concluded.connect(_on_mission_concluded)
		staging_manager.stage_notification.connect(_on_stage_notification)
		if staging_manager.has_signal("orbit_entry_handoff"):
			staging_manager.orbit_entry_handoff.connect(_on_orbit_entry_handoff)

func _ensure_vehicle_scenes() -> void:
	if not stack_scene and ResourceLoader.exists("res://scenes/rocket_stack.tscn"):
		stack_scene = load("res://scenes/rocket_stack.tscn")
	if not booster_scene and ResourceLoader.exists("res://scenes/booster.tscn"):
		booster_scene = load("res://scenes/booster.tscn")
	if not ship_scene and ResourceLoader.exists("res://scenes/ship.tscn"):
		ship_scene = load("res://scenes/ship.tscn")

func _setup_initial_game() -> void:
	_ensure_vehicle_scenes()
	if stack_scene:
		_spawn_initial_stack()
	if menu_controller and menu_controller.has_method("show_title"):
		menu_controller.show_title(true)
	is_game_active = false

## Round 40: pad/title/launch wrapper. It only delegates to the one builder.
func _spawn_initial_stack() -> void:
	_apply_live_vehicle_design(_current_design(), {"position": Vector3(0.0, 5.0, 0.0), "freeze": true, "mode": "pad"})


## Round 40: the ONE function that turns a rocket design into the live 3D vehicle.
## Launch, Fleet Fly (switch_active_craft) and boot restore all call this. It
## replaces stages, engines, tanks, nose, fins, finishes, mass, thrust, delta-v,
## physics body and the staging separation order together.
func _apply_live_vehicle_design(design = null, placement: Dictionary = {}) -> FlightControllerScript:
	if not stack_scene:
		_ensure_vehicle_scenes()
	if not stack_scene:
		return null
	if design == null:
		design = _current_design()
	var proxy_mode := bool(placement.get("proxy", false))
	var rocket_design_before = rocket_design
	rocket_design = design
	var mission := _current_mission()
	if not proxy_mode:
		stack_spawn_count += 1
		_lights_enabled = true
		if current_stack and is_instance_valid(current_stack):
			current_stack.queue_free()
		if current_booster and is_instance_valid(current_booster):
			current_booster.queue_free()
		if current_ship and is_instance_valid(current_ship):
			current_ship.queue_free()
		current_stack = null
		current_booster = null
		current_ship = null
		_detach_docking_proxy()
		_set_world_visible(true)
		orbit_entry_active = false
		_orbit_deorbit_auto = false
		_orbit_stable_voice_done = false
		_maxq_triggered = false
		_engine_shake_done = false
		_booster_entry_burn_triggered = false
		_plasma_shake_done = false
		maxq_rumble_events = 0
		_set_platforms_from_mission(mission)
		if platform_a:
			platform_a.reset_recovery()
		if platform_b:
			platform_b.reset_recovery()
		if launch_site:
			launch_site.reset_launch_site()

	var stack := stack_scene.instantiate() as FlightControllerScript
	if stack == null:
		rocket_design = rocket_design_before
		return null
	if proxy_mode:
		# Docking target proxy: same scene/visual builder, never the live craft.
		stack.name = str(placement.get("name", "DockingTargetProxy"))
		stack.vehicle_name = str(placement.get("vehicle_name", "Target"))
		_configure_stack_design(stack)
		rocket_design = rocket_design_before
		stack.freeze = true
		if "is_autopilot" in stack:
			stack.is_autopilot = false
		if stack.has_method("set_physics_process"):
			stack.set_physics_process(false)
		var host: Node = placement.get("host", world_node if world_node else get_parent())
		if host != null:
			host.add_child(stack)
			if placement.has("global_transform") and placement.get("global_transform") is Transform3D:
				stack.global_transform = placement.get("global_transform")
		return stack
	stack.name = "RocketStack"
	stack.vehicle_name = "Stack"
	_configure_stack_design(stack)
	var pos: Vector3 = placement.get("position", Vector3(0.0, 5.0, 0.0))
	stack.position = pos
	stack.freeze = bool(placement.get("freeze", true))
	var parent_world := world_node if world_node else get_node_or_null("../World")
	if parent_world:
		parent_world.add_child(stack)
	else:
		get_parent().add_child(stack)
	current_stack = stack

	selected_vehicle = current_stack
	QualityTier.configure_vehicle(current_stack)
	QualityTier.apply_shadow_casters(get_parent())
	if camera_controller:
		if camera_controller.has_method("reset_shake"):
			camera_controller.reset_shake()
		else:
			camera_controller.shake_intensity = 0.0
		camera_controller.set_target_vehicle(current_stack, "Stack")
		_update_camera_platform_views()
	if hud_controller:
		hud_controller.active_vehicle = current_stack
		hud_controller.booster_vehicle = null
		hud_controller.ship_vehicle = null
		hud_controller.guidance_booster = null
		hud_controller.guidance_ship = null
		if hud_controller.has_method("set_orbit_session"):
			hud_controller.set_orbit_session(null)
		if hud_controller.has_method("close_orbit_map"):
			hud_controller.close_orbit_map()
		hud_controller.mission_elapsed = 0.0
		hud_controller.banner_timer = 0.0
		hud_controller.platform_a_pos = platform_a.get_deck_target_position() if platform_a else mission.platform_a
		hud_controller.platform_b_pos = platform_b.get_deck_target_position() if platform_b else mission.platform_b

	var plat_a_pos: Vector3 = platform_a.get_deck_target_position() if platform_a else mission.platform_a
	var plat_b_pos: Vector3 = platform_b.get_deck_target_position() if platform_b else mission.platform_b
	if staging_manager:
		staging_manager.staging_altitude = float(mission.get("separation_altitude", 32000.0))
		staging_manager.staging_speed = float(mission.get("separation_speed", 1000.0))
		staging_manager.configure_mission(mission, design)
		staging_manager.setup_manager(current_stack, booster_scene, ship_scene, plat_a_pos, plat_b_pos, launch_site)
	current_stack.lights_enabled = true
	apply_lights_state()

	var combo: Dictionary = RocketMathScript.combo_from_design(design)
	var cap_b: float = float(design.booster_propellant_kg())
	var cap_s: float = float(design.ship_propellant_kg())
	var stage_fuel: Array = placement.get("stage_fuel", [cap_b, cap_s])
	if not (stage_fuel is Array) or (stage_fuel as Array).size() < 2:
		stage_fuel = [cap_b, cap_s]
	var want_prop: float = float(placement.get("propellant_mass", float(stage_fuel[0]) + float(stage_fuel[1])))
	current_stack.propellant_mass = clampf(want_prop, 0.0, float(stage_fuel[0]) + float(stage_fuel[1]))
	if placement.has("velocity") and placement.get("velocity") is Vector3:
		current_stack.linear_velocity = placement.get("velocity")
	current_stack.mass = maxf(0.0, float(current_stack.dry_mass) + float(current_stack.propellant_mass))
	if current_stack.has_method("_update_mass_properties"):
		current_stack._update_mass_properties()
	var state_name := str(placement.get("live_flight_state", "pad"))
	current_stack.set_meta("live_design", design.to_dict())
	current_stack.set_meta("live_flight_state", state_name)
	current_stack.set_meta("live_stage_count", 2)
	current_stack.set_meta("live_stage_order", [
		{"stage": 1, "name": "Booster", "engine_id": str(design.booster_engine_id), "tank_id": str(design.booster_tank_id), "fuel_kg": float(stage_fuel[0]), "fuel_max_kg": cap_b},
		{"stage": 2, "name": "Ship", "engine_id": str(design.ship_engine_id), "tank_id": str(design.ship_tank_id), "fuel_kg": float(stage_fuel[1]), "fuel_max_kg": cap_s},
	])
	current_stack.set_meta("live_stage_fuel", [float(stage_fuel[0]), float(stage_fuel[1])])
	current_stack.set_meta("live_craft_id", str(placement.get("craft_id", "")))
	current_stack.set_meta("live_docked_sections", (placement.get("docked_sections", []) as Array).duplicate(true))
	current_stack.set_meta("live_combo_valid", bool(combo.get("valid", false)))
	return current_stack


## Round 40: read-back of the live vehicle for tests and the mass proof.
func live_vehicle_info() -> Dictionary:
	var stack = current_stack if current_stack != null and is_instance_valid(current_stack) else null
	var design = _current_design()
	var combo: Dictionary = RocketMathScript.combo_from_design(design)
	var dry := float(stack.dry_mass) if stack != null else 0.0
	var prop := float(stack.propellant_mass) if stack != null else 0.0
	var thrust := float(stack.max_thrust) if stack != null else 0.0
	var math_mass: float = float(combo.get("m_db", 0.0)) + float(combo.get("m_pb", 0.0)) + float(combo.get("m_ds", 0.0)) + float(combo.get("m_ps", 0.0))
	var math_dv: float = RocketMathScript.dv1_ideal(combo) + RocketMathScript.dv2_ideal(combo, RocketMathScript.PAYLOAD_DEFAULT)
	var dv: float = 0.0
	if stack != null:
		var m0: float = maxf(1.0, float(stack.dry_mass) + float(stack.propellant_mass))
		var mf: float = maxf(1.0, float(stack.dry_mass) + 0.05 * float(stack.max_propellant))
		dv = math_dv
	var stage_order: Array = []
	var stage_fuel: Array = []
	var state_name := "pad"
	var sections: Array = []
	var craft_id := ""
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	if stack != null:
		stage_order = (stack.get_meta("live_stage_order", []) as Array).duplicate(true)
		stage_fuel = (stack.get_meta("live_stage_fuel", []) as Array).duplicate(true)
		state_name = str(stack.get_meta("live_flight_state", "pad"))
		sections = (stack.get_meta("live_docked_sections", []) as Array).duplicate(true)
		craft_id = str(stack.get_meta("live_craft_id", ""))
		pos = stack.global_position if stack.is_inside_tree() else stack.position
		vel = stack.linear_velocity
	var fleet = _ensure_craft_fleet()
	if craft_id == "" and fleet != null:
		craft_id = fleet.active_id()
	return {
		"active_craft_id": craft_id, "design_name": str(design.design_name),
		"design": design.to_dict(), "stage_count": 2, "stage_order": stage_order,
		"stage_fuel": stage_fuel, "mass_kg": dry + prop, "physics_mass_kg": float(stack.mass) if stack != null else 0.0,
		"dry_mass_kg": dry, "propellant_kg": prop, "max_propellant_kg": float(stack.max_propellant) if stack != null else 0.0,
		"thrust_n": thrust, "specific_impulse_s": float(stack.specific_impulse) if stack != null else 0.0,
		"delta_v_total_mps": dv, "rocket_math_mass_kg": math_mass, "rocket_math_delta_v_total_mps": math_dv,
		"position": [pos.x, pos.y, pos.z], "velocity": [vel.x, vel.y, vel.z], "speed_mps": vel.length(),
		"flight_state": state_name, "docked": state_name == "docked", "docked_sections": sections,
		"frozen": bool(stack.freeze) if stack != null else false,
	}


## Round 40: attach the live orbital session for a fleet record restored on orbits.
func _attach_fleet_orbit_session(active: Dictionary, design, state: Dictionary) -> void:
	if staging_manager == null:
		return
	var body := str(active.get("body", "earth"))
	var planet: Dictionary = PlanetCatalogScript.get_planet(body)
	var radius := maxf(1.0, float(planet.get("radius_m", 6371000.0)))
	var OrbScript = load("res://scripts/orbital_session.gd")
	var os = OrbScript.new(body, "moon")
	var combo: Dictionary = RocketMathScript.combo_from_design(design)
	var sf: Array = _craft_stage_fuel(active, design)
	os.configure_ship(float(combo.get("m_ds", design.ship_dry_mass_kg())), float(sf[1]), float(design.ship_propellant_kg()), float(combo.get("Ts", design.ship_thrust_n())), float(combo.get("Is", design.specific_impulse_s())), float(design.ship_height_m()))
	os.time = float(active.get("epoch", current_fleet_time()))
	os.state = state.duplicate(true)
	os.phase = "STABLE_ORBIT" if CraftRailsScript.safe_orbit(active) else "COAST"
	os.orbit_reached = os.phase == "STABLE_ORBIT"
	os.warp_multiplier = 1.0
	staging_manager.orbit_enabled = true
	staging_manager.orbit_session = os
	var stack = current_stack
	if stack != null and is_instance_valid(stack):
		# Keep the saved state in local coordinates (x points downrange, +Y up).
		var old_pos: Vector3 = stack.position
		stack.position = Vector3(-float(state.get("x", 0.0)), float(state.get("y", 0.0)) - radius, float(state.get("z", 0.0)))
		stack.linear_velocity = Vector3(-float(state.get("vx", 0.0)), float(state.get("vy", 0.0)), float(state.get("vz", 0.0)))
		if not old_pos.is_equal_approx(stack.position):
			pass


## Round 40: boot restore from fleet v4 plus the existing flight slot.
## The design, state, position, speed, fuel and docked assembly come back.
func restore_fleet_boot_state() -> Dictionary:
	fleet_restore_done = true
	last_fleet_restore = {}
	var fleet = _ensure_craft_fleet()
	if fleet == null or fleet.active_craft().is_empty():
		last_fleet_restore = {"ok": false, "reason": "no_active_craft"}
		return last_fleet_restore
	var active: Dictionary = fleet.active_craft()
	var cid := str(active.get("id", ""))
	var design = _design_from_craft_record(active)
	if design == null:
		last_fleet_restore = {"ok": false, "reason": "no_design", "active_craft_id": cid}
		return last_fleet_restore
	var mode := str(active.get("mode", "pad"))
	var docked := bool(active.get("docked", false))
	var sections: Array = (active.get("sections", []) as Array).duplicate(true)
	var stage_fuel: Array = _craft_stage_fuel(active, design)
	var slot: Dictionary = SaveStoreScript.get_flight_slot()
	var snap: Dictionary = snap_get(slot)
	var used_snapshot := false
	if not snap.is_empty() and str(snap.get("mission_id", "")) != "":
		used_snapshot = FlightSnapshotScript.restore_into_game(self, snap, design)
	var state_name := "pad"
	if used_snapshot:
		# Snapshot restore already set position, speed, fuel and orbit session.
		var os = get_orbit_session()
		if docked or mode == "orbit":
			state_name = "docked" if docked else "orbit"
		elif int(staging_manager.current_state) == StagingManagerScript.MissionState.ASCENT:
			state_name = "ascent"
		elif int(staging_manager.current_state) == StagingManagerScript.MissionState.COUNTDOWN or str(snap.get("active_phase", "pad")) == "pad":
			state_name = "pad"
		elif os != null and str(os.phase) == "STABLE_ORBIT":
			state_name = "orbit"
		else:
			state_name = "ascent"
		if (mode == "orbit" or docked) and os == null:
			var body := str(active.get("body", "earth"))
			var st: Dictionary = CraftRailsScript.state_for_craft(active, current_fleet_time())
			_attach_fleet_orbit_session(active, design, st)
	else:
		var placement := _fleet_placement_for(cid, active, design)
		placement["live_flight_state"] = "docked" if docked else ("orbit" if mode == "orbit" else "pad")
		var stack = _apply_live_vehicle_design(design, placement)
		if stack == null:
			last_fleet_restore = {"ok": false, "reason": "build_failed", "active_craft_id": cid}
			return last_fleet_restore
		state_name = str(placement.get("live_flight_state", "pad"))
		if mode == "orbit" or docked:
			_attach_fleet_orbit_session(active, design, placement.get("orbit_state", {}))
	var stack = current_stack
	if stack != null and is_instance_valid(stack):
		stack.set_meta("live_craft_id", cid)
		stack.set_meta("live_flight_state", state_name)
		stack.set_meta("live_docked_sections", sections)
		stack.set_meta("live_stage_fuel", stage_fuel)
		var order: Array = (stack.get_meta("live_stage_order", []) as Array).duplicate(true)
		if order.size() >= 2:
			order[0]["fuel_kg"] = float(stage_fuel[0])
			order[1]["fuel_kg"] = float(stage_fuel[1])
		stack.set_meta("live_stage_order", order)
	last_fleet_restore = live_vehicle_info()
	last_fleet_restore["ok"] = true
	last_fleet_restore["used_snapshot"] = used_snapshot
	print("FLEET_BOOT_RESTORE " + JSON.stringify(last_fleet_restore))
	return last_fleet_restore


func snap_get(slot: Dictionary) -> Dictionary:
	var raw = slot.get("snapshot", {})
	return raw if raw is Dictionary else {}

func start_mission_pre_audio() -> void:
	if AudioManagerScript.instance:
		AudioManagerScript.instance.set_pause_active(false)
		AudioManagerScript.instance.reset_mission_audio()
		AudioManagerScript.instance.set_music_scene("flight")

func start_mission_prepare_world() -> void:
	_apply_selected_mission_for_flight()

func start_mission_spawn_stack() -> void:
	# Respawn the pad stack so its RigidBody3D is created after the runtime Jolt
	# velocity-limit setting is active (the preview stack can keep the 500 m/s cap).
	_spawn_initial_stack()

func start_mission_activate() -> void:
	if menu_controller and menu_controller.has_method("show_title"):
		menu_controller.show_title(false)
	results_active = false
	is_game_active = true
	StoreServiceScript.set_in_flight(true)
	get_tree().paused = false
	is_paused = false
	_release_flight_inputs()
	set_time_warp_index(0)
	QualityTier.begin_flight(get_parent())
	if staging_manager:
		staging_manager.start_mission_countdown()
	_reset_flight_tracking()
	_fleet_soi_key = ""
	_fleet_sync_accum = 0.0
	_on_craft_launch()
	_capture_phase_checkpoint(FlightSnapshotScript.first_phase(get_selected_mission_id(), _current_mission()), true)

func start_mission() -> bool:
	_orbital_ops_engaged = false
	var block_reason := get_launch_block_reason()
	if block_reason != "":
		if menu_controller and menu_controller.has_method("show_launch_blocked"):
			menu_controller.show_launch_blocked(block_reason)
		if hud_controller and hud_controller.has_method("play_beat"):
			hud_controller.play_beat("blocked")
		return false
	if menu_controller and menu_controller.has_method("clear_launch_blocked"):
		menu_controller.clear_launch_blocked()
	start_mission_pre_audio()
	start_mission_prepare_world()
	start_mission_spawn_stack()
	start_mission_activate()
	return true

func restart_mission() -> bool:
	var block_reason := get_launch_block_reason()
	if block_reason != "":
		return_to_menu()
		if menu_controller and menu_controller.has_method("show_launch_blocked"):
			menu_controller.show_launch_blocked(block_reason)
		return false
	if menu_controller and menu_controller.has_method("clear_launch_blocked"):
		menu_controller.clear_launch_blocked()
	if AudioManagerScript.instance:
		AudioManagerScript.instance.set_pause_active(false)
		AudioManagerScript.instance.reset_mission_audio()
		AudioManagerScript.instance.set_music_scene("flight")
	if camera_controller:
		camera_controller.current_mode = camera_controller.CameraMode.CHASE
		camera_controller.is_mouse_dragging = false
	if hud_controller: hud_controller.camera_mode_text = "CHASE"
	get_tree().paused = false
	is_paused = false
	if menu_controller:
		if menu_controller.has_method("show_title"):
			menu_controller.show_title(false)
		if menu_controller.has_method("show_pause"):
			menu_controller.show_pause(false)
		var res_node: Control = menu_controller.get_node_or_null("ResultsScreen")
		if res_node:
			res_node.visible = false
	if menu_controller: menu_controller.show_controls(false)
	_apply_selected_mission_for_flight()
	_spawn_initial_stack()
	QualityTier.begin_flight(get_parent())
	results_active = false
	is_game_active = true
	_release_flight_inputs()
	set_time_warp_index(0)
	if staging_manager:
		staging_manager.start_mission_countdown()
	_reset_flight_tracking()
	_capture_phase_checkpoint(FlightSnapshotScript.first_phase(get_selected_mission_id(), _current_mission()), true)
	return true

func _text_input_focused() -> bool:
	if not is_inside_tree():
		return false
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit

func _overlay_blocks_flight_input() -> bool:
	if results_active:
		return true
	if menu_controller == null or not is_instance_valid(menu_controller):
		return false
	if menu_controller.has_method("is_modal_overlay_open"):
		return bool(menu_controller.is_modal_overlay_open())
	return false

func _release_flight_inputs() -> void:
	_rcs_puff_held = false
	if is_instance_valid(selected_vehicle):
		selected_vehicle.cmd_pitch = 0.0
		selected_vehicle.cmd_yaw = 0.0
		selected_vehicle.cmd_roll = 0.0
		selected_vehicle.cmd_translation = Vector3.ZERO
		selected_vehicle.rcs_translation_mode = false
		selected_vehicle.rcs_fine_mode = false
	if camera_controller:
		camera_controller.is_mouse_dragging = false
	for action in ["pitch_up", "pitch_down", "yaw_left", "yaw_right", "roll_left", "roll_right", "throttle_up", "throttle_down", "translate_fore", "translate_aft", "translate_left", "translate_right", "translate_up", "translate_down"]:
		if InputMap.has_action(action):
			Input.action_release(action)

func _input(event: InputEvent) -> void:
	# Typing in a text field (Rocket Builder name) must never trigger flight shortcuts.
	if _text_input_focused():
		return
	if event.is_action_pressed("pause_game"):
		if hud_controller and hud_controller.has_method("is_orbit_map_open") and hud_controller.is_orbit_map_open():
			get_viewport().set_input_as_handled()
			return
		if menu_controller and is_instance_valid(menu_controller) and menu_controller.has_method("handle_escape"):
			if menu_controller.handle_escape():
				get_viewport().set_input_as_handled()
				return
		if results_active:
			return
		toggle_pause()
		get_viewport().set_input_as_handled()
		return

	# Builder, Mission Control, results, controls and pause overlays swallow flight shortcuts.
	if _overlay_blocks_flight_input():
		return

	if event.is_action_pressed("restart_mission"):
		if is_game_active and not is_paused:
			restart_mission()
			get_viewport().set_input_as_handled()
		return

	if not is_game_active:
		if event.is_action_pressed("launch"):
			# Round 14e: Enter on the title screen uses the same staged launch
			# loader as the Launch button. start_mission() stays for direct callers.
			var title_visible: bool = false
			if menu_controller != null and is_instance_valid(menu_controller):
				var ts_node := menu_controller.get_node_or_null("TitleScreen") as Control
				title_visible = ts_node != null and ts_node.visible
			# Round 39: Enter on the title does what the primary button does: open
			# the Hangar (BUILD ROCKET). The Launch Sheet then owns the launch.
			if title_visible and menu_controller.has_method("_on_title_build_pressed"):
				menu_controller._on_title_build_pressed()
			else:
				start_mission()
			get_viewport().set_input_as_handled()
		return

	if is_paused:
		return

	# Orbital map overlay: flight shortcuts are inactive while the map is open.
	if hud_controller and hud_controller.has_method("is_orbit_map_open") and hud_controller.is_orbit_map_open():
		return

	# Manual input drops orbital time warp to 1x immediately.
	var orbit_session_now = get_orbit_session()
	if orbit_session_now != null and float(orbit_session_now.warp_multiplier) > 1.0:
		for action in ["throttle_up", "throttle_down", "toggle_engine", "cut_engine", "pitch_up", "pitch_down", "yaw_left", "yaw_right", "roll_left", "roll_right", "toggle_attitude_assist", "translate_fore", "translate_aft", "translate_left", "translate_right", "translate_up", "translate_down", "toggle_translation_mode", "toggle_fine_mode"]:
			if InputMap.has_action(action) and event.is_action_pressed(action):
				orbit_session_now.on_manual_input()
				_warp_index = 0
				if hud_controller:
					hud_controller.show_notification("Manual input: time warp 1×", 1.6)
				break

	# Camera cycle
	if event.is_action_pressed("cycle_camera"):
		if camera_controller:
			camera_controller.cycle_camera_mode()
			if hud_controller:
				hud_controller.camera_mode_text = camera_controller.get_mode_name()
		return

	# Switch tracked vehicle
	if event.is_action_pressed("switch_vehicle"):
		_toggle_viewed_vehicle()
		return

	# Autopilot toggle on selected vehicle
	if event.is_action_pressed("toggle_autopilot"):
		if selected_vehicle and is_instance_valid(selected_vehicle):
			selected_vehicle.cmd_pitch = 0.0
			selected_vehicle.cmd_yaw = 0.0
			selected_vehicle.cmd_roll = 0.0
			selected_vehicle.cmd_translation = Vector3.ZERO
			selected_vehicle.is_autopilot = not selected_vehicle.is_autopilot
			if hud_controller:
				hud_controller.show_notification("%s Autopilot: %s" % [selected_vehicle.vehicle_name, "ON" if selected_vehicle.is_autopilot else "MANUAL"])
		return

	# Attitude assist (SAS) toggle
	if event.is_action_pressed("toggle_attitude_assist"):
		if selected_vehicle and is_instance_valid(selected_vehicle):
			selected_vehicle.is_manual_attitude_assist = not selected_vehicle.is_manual_attitude_assist
			if hud_controller:
				hud_controller.show_notification("Attitude Assist (SAS): %s" % ("ON" if selected_vehicle.is_manual_attitude_assist else "OFF"))
		return

	# RCS translation mode and fine mode. Fine exists in Advanced only.
	if event.is_action_pressed("toggle_translation_mode"):
		if selected_vehicle and is_instance_valid(selected_vehicle) and not selected_vehicle.is_autopilot:
			selected_vehicle.rcs_translation_mode = not selected_vehicle.rcs_translation_mode
			selected_vehicle.cmd_translation = Vector3.ZERO
			if hud_controller:
				hud_controller.show_notification("RCS: %s" % ("MOVE" if selected_vehicle.rcs_translation_mode else "ROTATE"))
		return
	if event.is_action_pressed("toggle_fine_mode"):
		if selected_vehicle and is_instance_valid(selected_vehicle) and not selected_vehicle.is_autopilot:
			if hud_controller and hud_controller.has_method("is_advanced") and hud_controller.is_advanced():
				selected_vehicle.rcs_fine_mode = not selected_vehicle.rcs_fine_mode
				if hud_controller:
					hud_controller.show_notification("RCS FINE: %s" % ("ON (20%)" if selected_vehicle.rcs_fine_mode else "OFF"))
		return

	# Manual engine controls (active only when in manual mode)
	if selected_vehicle and is_instance_valid(selected_vehicle) and not selected_vehicle.is_autopilot:
		if event.is_action_pressed("toggle_engine"):
			var next_state := not selected_vehicle.engine_ignited
			selected_vehicle.set_engine(next_state, 0.75 if next_state else 0.0)
		elif event.is_action_pressed("cut_engine"):
			selected_vehicle.set_engine(false, 0.0)
		elif event.is_action_pressed("throttle_up"):
			var new_t := clampf(selected_vehicle.target_throttle + 0.05, selected_vehicle.min_throttle, 1.0)
			selected_vehicle.set_engine(true, new_t)
		elif event.is_action_pressed("throttle_down"):
			var new_t := clampf(selected_vehicle.target_throttle - 0.05, 0.0, 1.0)
			selected_vehicle.set_engine(new_t > 0.01, new_t)

func _physics_process(delta: float) -> void:
	if not is_game_active or is_paused:
		return

	# Update atmosphere visuals (sky color, stars, horizon)
	_update_environment_atmosphere()
	if AudioManagerScript.instance:
		AudioManagerScript.instance.update_engine(selected_vehicle, is_game_active, is_paused)

	# Process manual steering input when autopilot is OFF
	if selected_vehicle and is_instance_valid(selected_vehicle) and not selected_vehicle.is_autopilot:
		_process_manual_flight_inputs(delta)

	# Round 26 docking terminal step (Auto Dock and Manual share one session engine).
	if not docking_session.is_empty() and str(docking_session.get("phase", "")) in ["coast", "terminal"]:
		step_docking(delta)
	if staging_manager != null:
		staging_manager.orbit_conclusion_deferred = _orbit_operations_active()

	# Update HUD timers
	# Orbital mission hooks: stable-orbit callout and automatic warp to entry.
	var orbit_session_now = get_orbit_session()
	if orbit_session_now != null:
		var soi_key: String = str(orbit_session_now.frame) + "|" + str(orbit_session_now.target_id)
		if _fleet_soi_key == "":
			_fleet_soi_key = soi_key
		elif _fleet_soi_key != soi_key:
			_fleet_soi_key = soi_key
			_sync_fleet_orbit()
			if craft_fleet != null:
				craft_fleet.autosave("soi_change")
	if orbit_session_now != null and staging_manager != null:
		if not _orbit_stable_voice_done and str(orbit_session_now.phase) == "STABLE_ORBIT":
			_orbit_stable_voice_done = true
			notify_orbit_reached()
		if _orbit_deorbit_auto and str(orbit_session_now.phase) == "ENTRY_COAST" and float(orbit_session_now.warp_multiplier) <= 1.0 and not staging_manager.orbit_entry_jolt:
			_orbit_deorbit_auto = false
			orbit_session_now.set_warp(100000.0)

	var _pf_track := PerfFlightCounters.start()
	_update_flight_tracking()
	PerfFlightCounters.add_usec("flight_tracking", _pf_track)
	# Update HUD timers
	if hud_controller and staging_manager:
		hud_controller.mission_elapsed = staging_manager.mission_elapsed_time
		var phase: String = staging_manager.MissionState.keys()[staging_manager.current_state]
		if selected_vehicle == current_booster and is_instance_valid(staging_manager.guidance_booster): phase = staging_manager.guidance_booster.get_phase_name()
		if selected_vehicle == current_ship and is_instance_valid(staging_manager.guidance_ship): phase = staging_manager.guidance_ship.get_phase_name()
		if orbit_session_now != null and not staging_manager.orbit_entry_jolt:
			phase = str(orbit_session_now.phase)
		elif orbit_entry_active and is_instance_valid(staging_manager.guidance_ship):
			phase = staging_manager.guidance_ship.get_phase_name()
		if hud_controller.has_method("set_phase"):
			hud_controller.set_phase(phase)
		else:
			hud_controller.lbl_flight_phase.text = phase.replace("_", " ")
		if hud_controller.has_method("set_orbit_session"):
			hud_controller.set_orbit_session(orbit_session_now)
	_update_round6_visual_hooks(delta)
	_update_planet_visual(delta)

## Round 6 visual-only hooks: Max-Q collar/shake/rumble, engine rumble,
## booster entry burn, plasma shake. These never change physics or guidance.
func _update_round6_visual_hooks(delta: float) -> void:
	if camera_controller == null:
		return
	var elapsed := staging_manager.mission_elapsed_time if staging_manager != null else 0.0
	# Engine ignition rumble (+0.15 once).
	if is_instance_valid(current_stack) and current_stack.engine_ignited and current_stack.current_throttle > 0.1 and not _engine_shake_done:
		_engine_shake_done = true
		camera_controller.add_trauma(0.15)
	# Max-Q: T+50-75 s, 10-14 km, Mach 1.0-1.5 (340-510 m/s).
	if is_instance_valid(current_stack) and not _maxq_triggered and elapsed >= 50.0 and elapsed <= 75.0:
		var alt := current_stack.altitude_asl
		var spd := current_stack.total_speed
		if alt >= 10000.0 and alt <= 14000.0 and spd >= 340.0 and spd <= 510.0:
			_maxq_triggered = true
			maxq_rumble_events += 1
			current_stack.trigger_maxq()
			camera_controller.add_trauma(0.30)
			maxq_rumble_triggered.emit()
	# Booster entry burn: 30-60 km descending, visual-only 8 s burn.
	if is_instance_valid(current_booster) and not _booster_entry_burn_triggered:
		var balt := current_booster.altitude_asl
		if balt >= 30000.0 and balt <= 60000.0 and current_booster.vertical_speed < -250.0 and current_booster.total_speed > 500.0:
			_booster_entry_burn_triggered = true
			current_booster.trigger_entry_burn(8.0)
			camera_controller.add_trauma(0.08)
	# Plasma shake (+0.08 once per entry).
	if is_instance_valid(selected_vehicle):
		if selected_vehicle.entry_heat > 0.5 and not _plasma_shake_done:
			_plasma_shake_done = true
			camera_controller.add_trauma(0.08)
		elif selected_vehicle.entry_heat < 0.1:
			_plasma_shake_done = false

func _update_environment_atmosphere() -> void:
	_update_planet_globe_coverage()
	if not environment_world or not environment_world.environment:
		return

	var current_alt: float = selected_vehicle.altitude_asl if (selected_vehicle and is_instance_valid(selected_vehicle)) else 0.0
	if cloud_system != null and cloud_system.has_method("update_altitude"):
		cloud_system.update_altitude(current_alt)
	var sky_params := AtmosphereScript.get_sky_parameters(current_alt)
	var sky: Sky = environment_world.environment.sky
	if sky and sky.sky_material is ProceduralSkyMaterial:
		var mat := sky.sky_material as ProceduralSkyMaterial
		mat.sky_top_color = sky_params.sky_top
		mat.sky_horizon_color = sky_params.sky_horizon
		mat.ground_bottom_color = sky_params.ground_bottom
	elif sky and sky.sky_material is ShaderMaterial:
		_set_sky_altitude(current_alt)

func _process_manual_flight_inputs(_delta: float) -> void:
	var pitch := Input.get_axis("pitch_down", "pitch_up")
	var yaw := Input.get_axis("yaw_right", "yaw_left")
	var roll := Input.get_axis("roll_left", "roll_right")
	selected_vehicle.cmd_pitch = pitch
	selected_vehicle.cmd_yaw = yaw
	selected_vehicle.cmd_roll = roll
	selected_vehicle.gimbal_pitch = -pitch * 0.8
	selected_vehicle.gimbal_yaw = -yaw * 0.8
	# Rotation mode keeps the old small path. Translation axes are read only
	# while MOVE is on; every mode/release path clears cmd_translation.
	if not selected_vehicle.rcs_translation_mode:
		var held_rot: bool = absf(pitch) > 0.1 or absf(yaw) > 0.1 or absf(roll) > 0.1
		if AudioManagerScript.instance and held_rot and not _rcs_puff_held:
			AudioManagerScript.instance.play_event("rcs.puff")
		_rcs_puff_held = held_rot
		return
	var lateral := Input.get_axis("translate_left", "translate_right")
	var fore := Input.get_axis("translate_aft", "translate_fore")
	var dorsal := Input.get_axis("translate_down", "translate_up")
	selected_vehicle.cmd_translation = Vector3(lateral, fore, dorsal).limit_length(1.0)
	# Round 46: edge trigger. One puff per press / state change, never per frame.
	var held: bool = absf(pitch) > 0.1 or absf(yaw) > 0.1 or absf(roll) > 0.1 or selected_vehicle.cmd_translation.length() > 0.1
	if AudioManagerScript.instance and held and not _rcs_puff_held:
		AudioManagerScript.instance.play_event("rcs.puff")
	_rcs_puff_held = held

func _toggle_viewed_vehicle() -> void:
	if is_instance_valid(selected_vehicle):
		selected_vehicle.cmd_pitch = 0.0
		selected_vehicle.cmd_yaw = 0.0
		selected_vehicle.cmd_roll = 0.0
		selected_vehicle.cmd_translation = Vector3.ZERO
	# After staging, toggle between Booster and Ship
	if staging_manager.current_state == StagingManagerScript.MissionState.SEPARATED_FLIGHT or staging_manager.current_state == StagingManagerScript.MissionState.MISSION_COMPLETE:
		if selected_vehicle == current_booster:
			selected_vehicle = current_ship
		else:
			selected_vehicle = current_booster
	elif current_stack and is_instance_valid(current_stack):
		selected_vehicle = current_stack

	if selected_vehicle and is_instance_valid(selected_vehicle):
		if camera_controller:
			camera_controller.set_target_vehicle(selected_vehicle, selected_vehicle.vehicle_name)
		if hud_controller:
			hud_controller.active_vehicle = selected_vehicle
			hud_controller.show_notification("Switched view to %s" % selected_vehicle.vehicle_name)
		if AudioManagerScript.instance:
			# Same rig; the engine layer crossfades to the newly viewed vehicle in 100 ms.
			AudioManagerScript.instance.update_engine(selected_vehicle, is_game_active, is_paused)

## Touch More > MAP / map toggle: orbital missions open the 2D orbital map.
## The opaque 2D map covers the view; hide the 3D World node while it is open so
## the 3D view is not drawn, and restore it on close/results/spawn.
func _set_world_visible(vis: bool) -> void:
	var w = world_node if world_node else get_node_or_null("../World")
	if w != null and is_instance_valid(w):
		w.visible = vis

func _world_visible_for_menu() -> bool:
	var w = world_node if world_node else get_node_or_null("../World")
	return w != null and is_instance_valid(w) and bool(w.visible)

func toggle_orbit_map() -> bool:
	if hud_controller and hud_controller.has_method("toggle_orbit_map"):
		var shown: bool = bool(hud_controller.toggle_orbit_map())
		if hud_controller.has_method("is_orbit_map_open") and bool(hud_controller.is_orbit_map_open()):
			_set_world_visible(false)
		else:
			_set_world_visible(true)
		return shown
	return false

## Round 5 hooks: orbit missions call these; "orbit reached" replaces "ship landed".
func notify_orbit_reached() -> bool:
	if AudioManagerScript.instance == null:
		return false
	return AudioManagerScript.instance.play_voice_once("orbit_reached")

## Round 5 hook: deorbit burn callout, once per mission.
func notify_deorbit_burn() -> bool:
	if AudioManagerScript.instance == null:
		return false
	return AudioManagerScript.instance.play_voice_once("deorbit_burn")

func _on_liftoff_occurred() -> void:
	if AudioManagerScript.instance:
		AudioManagerScript.instance.play_event("clamps.release")
		AudioManagerScript.instance.notify_voice("liftoff")
	if camera_controller:
		camera_controller.add_trauma(0.35)
	var pad_pos := Vector3.ZERO
	if is_instance_valid(current_stack):
		pad_pos = current_stack.global_position
	_emit_contact({"source": "pad", "vehicle": "Stack", "surface": "pad", "position": pad_pos, "impact_speed": 0.0})

func _on_staging_occurred(booster_node: Node3D, ship_node: Node3D) -> void:
	current_stack = null
	current_booster = booster_node as FlightControllerScript
	current_ship = ship_node as FlightControllerScript
	if is_instance_valid(current_booster):
		current_booster.lights_enabled = _lights_enabled
	if is_instance_valid(current_ship):
		current_ship.lights_enabled = _lights_enabled
	apply_lights_state()
	if hud_controller and hud_controller.has_method("play_beat"):
		hud_controller.play_beat("staging")
	if AudioManagerScript.instance:
		AudioManagerScript.instance.play_event("stage.separate")
		AudioManagerScript.instance.notify_voice("stage_separation")
	QualityTier.configure_vehicle(current_booster)
	QualityTier.configure_vehicle(current_ship)
	QualityTier.apply_shadow_casters(get_parent())
	if is_instance_valid(current_ship):
		current_ship.visual_ignition_hold = 0.3
		current_ship.trigger_staging_vent()
	if is_instance_valid(current_booster):
		current_booster.trigger_staging_vent()
	if camera_controller:
		camera_controller.add_trauma(0.20)
	# Stay on the ship after staging. The booster view is one V press away.
	selected_vehicle = current_ship
	if AudioManagerScript.instance:
		AudioManagerScript.instance.update_engine(selected_vehicle, is_game_active, is_paused)

	if camera_controller:
		camera_controller.set_target_vehicle(current_ship, "Ship")
	if hud_controller:
		hud_controller.active_vehicle = current_ship
		hud_controller.booster_vehicle = current_booster
		hud_controller.ship_vehicle = current_ship
		hud_controller.guidance_booster = staging_manager.guidance_booster
		hud_controller.guidance_ship = staging_manager.guidance_ship
	_on_craft_separation()
	if _mission_has_phase("staging"):
		_capture_phase_checkpoint("staging", true)
	else:
		_autosave_flight("staging")

## Orbit return: the orbital session's drag model reached the 30 km entry
## handoff. Re-activate the Jolt ship body above the map, uprange of Platform B,
## in belly-flop attitude with the entry speed, and let recovery guidance fly the
## belly-flop, flip, landing burn and touchdown.
func _on_orbit_entry_handoff(handoff: Dictionary) -> void:
	var ship = current_ship
	if not is_instance_valid(ship):
		return
	var sm = staging_manager
	var session = get_orbit_session()
	var pb: Vector3 = platform_b.get_deck_target_position() if platform_b else (sm.platform_b_pos if sm != null else Vector3(45000.0, 2.0, -60.0))
	var vx_local := 535.0
	var vy_local := -285.0
	if handoff.has("state"):
		var st: Dictionary = handoff.state
		var x := float(st.get("x", 0.0)); var y := float(st.get("y", 0.0))
		var vx := float(st.get("vx", 0.0)); var vy := float(st.get("vy", 0.0))
		var r := sqrt(x * x + y * y)
		if r > 1.0:
			var vt := absf((x * vy - y * vx) / r)
			var vr := (x * vx + y * vy) / r
			vx_local = clampf(vt, 120.0, 900.0)
			vy_local = clampf(vr, -600.0, -80.0)
	# Real propellant left after the deorbit burn stays with the ship.
	if session != null:
		ship.propellant_mass = clampf(float(session.ship_prop), 0.0, ship.max_propellant)
	var old_gs = ship.get_node_or_null("GuidanceShip")
	if old_gs != null:
		ship.remove_child(old_gs)
		old_gs.queue_free()
	ship.recovery_result = ""
	ship.is_touchdown = false
	ship.set_reentry_heat_override(0.9)
	ship.set_engine(false)
	ship.freeze = false
	ship.collision_layer = 1
	ship.collision_mask = 1
	ship.global_position = Vector3(pb.x - ORBIT_ENTRY_UPRANGE, ORBIT_ENTRY_HANDOFF_ALT + pb.y, pb.z)
	ship.global_transform.basis = Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	ship.linear_velocity = Vector3(vx_local, vy_local, 0.0)
	ship.angular_velocity = Vector3.ZERO
	var gs = GuidanceShipScript.new()
	gs.name = "GuidanceShip"
	ship.add_child(gs)
	gs.setup(ship, pb)
	gs.apply_mission_params(sm.mission_params)
	gs.change_phase(gs.Phase.BELLY_FLOP_ENTRY)
	sm.guidance_ship = gs
	sm.ship_vehicle = ship
	orbit_entry_active = true
	_orbit_deorbit_auto = false
	if selected_vehicle == ship and camera_controller:
		camera_controller.set_target_vehicle(ship, "Ship")
	if hud_controller:
		hud_controller.active_vehicle = ship
		hud_controller.ship_vehicle = ship
		hud_controller.guidance_ship = gs
		hud_controller.show_notification("Entry interface at 30 km: belly-flop, flip and landing burn", 4.0)

func _on_platform_touchdown(v_name: String, result: String, details: Dictionary) -> void:
	var msg := "%s TOUCHDOWN: %s (Vv: %+.1f m/s, Dist: %.1f m)" % [v_name, result, details.get("vert_speed", 0.0), details.get("dist_from_center", 0.0)]
	if hud_controller:
		hud_controller.show_notification(msg, 6.0)
		if hud_controller.has_method("play_beat"):
			hud_controller.play_beat("touchdown")
	if camera_controller: camera_controller.add_trauma(0.40)
	for body in [current_booster, current_ship]:
		if is_instance_valid(body) and body.vehicle_name == v_name and body.has_method("trigger_touchdown_fx"):
			body.trigger_touchdown_fx()
	# Round 4 audio: one-shot SFX per real touchdown; landing callouts only for a
	# safe landing. "Ship landed" is for landing missions only (orbit missions
	# replace it with "orbit reached" in round 5). Success/failure waits for the
	# mission-conclusion signal in _on_mission_concluded().
	if result == "SAFE_TOUCHDOWN" and AudioManagerScript.instance:
		var lower := v_name.to_lower()
		if lower.contains("booster"):
			AudioManagerScript.instance.play_event("touchdown.booster")
			AudioManagerScript.instance.notify_voice("booster_landed")
		elif lower.contains("ship"):
			AudioManagerScript.instance.play_event("touchdown.ship")
			if MissionCatalogScript.is_landing_mission(_current_mission()):
				AudioManagerScript.instance.notify_voice("ship_landed")

func _on_stage_notification(msg: String) -> void:
	if hud_controller:
		hud_controller.show_notification(msg, 5.0)
		if hud_controller.has_method("play_beat") and msg.to_lower().contains("liftoff"):
			hud_controller.play_beat("launch")
	if camera_controller:
		var lower_msg := msg.to_lower()
		if lower_msg.contains("liftoff"):
			camera_controller.add_trauma(0.35)
		elif lower_msg.contains("meco") or lower_msg.contains("staging"):
			camera_controller.add_trauma(0.20)

## Stage button (0.35 s hold): separate only when the ascent targets are met.
func request_stage() -> bool:
	if not is_game_active or is_paused or staging_manager == null:
		return false
	if not is_instance_valid(selected_vehicle) or selected_vehicle != current_stack:
		if hud_controller:
			hud_controller.show_notification("Already separated", 2.0)
		return false
	if staging_manager.current_state != StagingManagerScript.MissionState.ASCENT:
		return false
	var alt := selected_vehicle.altitude_asl
	var spd := selected_vehicle.total_speed
	if alt < staging_manager.staging_altitude or spd < staging_manager.staging_speed or not selected_vehicle.engine_ignited:
		if hud_controller:
			hud_controller.show_notification("Stage locked: reach %.0f km and %.0f m/s" % [staging_manager.staging_altitude / 1000.0, staging_manager.staging_speed], 2.5)
		return false
	if staging_manager.has_method("perform_stage_separation"):
		staging_manager.perform_stage_separation()
		return true
	return false

func is_orbit_profile() -> bool:
	if staging_manager != null and staging_manager.orbit_enabled:
		return true
	return MissionCatalogScript.is_orbit_mission(_current_mission())

func get_orbit_session():
	if staging_manager != null and staging_manager.orbit_session != null:
		return staging_manager.orbit_session
	return null

func _orbit_analytic_warp_active() -> bool:
	if not is_orbit_profile():
		return false
	if staging_manager == null or staging_manager.orbit_session == null:
		return false
	return not staging_manager.orbit_entry_jolt

## Touch More drawer: cycle warp. Landing missions cycle 1x/2x/4x physics via
## Engine.time_scale; orbital missions cycle the seven analytic steps once the
## ship session is active (1x..1,000,000x, >4x only while coasting in vacuum).
func cycle_time_warp() -> int:
	if _orbit_analytic_warp_active():
		return set_time_warp_index((_warp_index + 1) % TimeWarpScript.ANALYTIC_STEPS.size())
	return set_time_warp_index((_warp_index + 1) % TIME_WARP_MULTIPLIERS.size())

func set_time_warp_index(index: int) -> int:
	if _orbit_analytic_warp_active():
		var steps: Array = TimeWarpScript.ANALYTIC_STEPS
		_warp_index = clampi(index, 0, steps.size() - 1)
		var want := float(steps[_warp_index])
		var session = get_orbit_session()
		Engine.time_scale = 1.0
		var got := want
		if session != null:
			got = float(session.set_warp(want))
		if got != want:
			var best := 0
			for i in steps.size():
				if is_equal_approx(float(steps[i]), got):
					best = i
			_warp_index = best
			if hud_controller:
				hud_controller.show_notification("Warp %.0fx not available while thrusting or in atmosphere (staying at %.0fx)" % [want, got], 2.4)
		elif hud_controller:
			hud_controller.show_notification("Time warp: %.0fx" % got, 1.6)
		return _warp_index
	_warp_index = clampi(index, 0, TIME_WARP_MULTIPLIERS.size() - 1)
	var mult: float = float(TIME_WARP_MULTIPLIERS[_warp_index])
	Engine.time_scale = mult if is_game_active and not is_paused else 1.0
	if hud_controller:
		hud_controller.show_notification("Time warp: %.0fx" % mult, 1.8)
	return _warp_index

func get_time_warp_multiplier() -> float:
	if _orbit_analytic_warp_active():
		var session = get_orbit_session()
		return float(session.warp_multiplier) if session != null else 1.0
	return float(TIME_WARP_MULTIPLIERS[_warp_index])

## Orbit map / node panel: one-tap deorbit from a stable orbit (retrograde node at
## the next apoapsis to a 25 km periapsis), then automatic warp to entry.
func request_deorbit() -> bool:
	var session = get_orbit_session()
	if session == null or not is_game_active or is_paused or results_active:
		return false
	if str(session.phase) != "STABLE_ORBIT":
		if hud_controller:
			hud_controller.show_notification("Deorbit needs a stable orbit", 2.0)
		return false
	if staging_manager != null:
		staging_manager.reset_conclusion_hold()
	if not bool(session.deorbit(25000.0)):
		return false
	_orbit_deorbit_auto = true
	_warp_index = 0
	session.set_warp(100000.0)
	notify_deorbit_burn()
	if hud_controller:
		hud_controller.show_notification("Deorbit burn: retrograde %.1f m/s to 25 km periapsis" % float(session.node.get("dv_total", 0.0)), 3.0)
	return true

## Orbit map: one-tap Circularize. Plans the node at the next apoapsis (or
## arrival periapsis for a hyperbolic/capture orbit) and executes it.
func request_circularize() -> bool:
	var session = get_orbit_session()
	if session == null or not is_game_active or is_paused or results_active:
		return false
	if str(session.phase) != "STABLE_ORBIT" and not session._coasting():
		return false
	var target_alt := -1.0
	var capture := false
	if str(session.frame) == "moon":
		target_alt = 100000.0
		capture = true
	var tr: Dictionary = session.transfer
	if bool(tr.get("active", false)) and str(tr.get("target_type", "")) == "altitude":
		target_alt = float(tr.get("r2", 0.0)) - float(session.body_radius())
		capture = false
	var n: Dictionary = session.plan_circularize_node(target_alt, capture)
	if not bool(n.get("active", false)):
		if hud_controller:
			hud_controller.show_notification("Circularize needs a valid orbit", 2.0)
		return false
	if staging_manager != null:
		staging_manager.reset_conclusion_hold()
	session.execute_node()
	var steps: Array = TimeWarpScript.ANALYTIC_STEPS
	_warp_index = steps.size() - 1
	session.set_warp(float(steps[_warp_index]))
	if hud_controller:
		hud_controller.show_notification("Circularize node: %.1f m/s at next apsis" % float(n.get("dv_total", 0.0)), 2.6)
	return true

## Orbit map: plan a transfer. Target cycles child body (Moon) and circular
## altitudes (200 km, 500 km, 1000 km); creates the departure node at the next
## matching window and the patched-conic path. No capture node is created here.
var orbit_transfer_choice: int = 0
func cycle_transfer_target() -> String:
	orbit_transfer_choice = (orbit_transfer_choice + 1) % 4
	match orbit_transfer_choice:
		1: return "Target: 200 km orbit (Earth)"
		2: return "Target: 500 km orbit (Earth)"
		3: return "Target: 1000 km orbit (Earth)"
	return "Target: Moon"

func transfer_target_label() -> String:
	match orbit_transfer_choice:
		1: return "200 km orbit"
		2: return "500 km orbit"
		3: return "1000 km orbit"
	return "Moon"

func request_plan_transfer() -> bool:
	var session = get_orbit_session()
	if session == null or not is_game_active or is_paused or results_active:
		return false
	if str(session.phase) != "STABLE_ORBIT":
		if hud_controller:
			hud_controller.show_notification("Plan a transfer from a stable orbit", 2.0)
		return false
	if str(session.frame) == "moon":
		if hud_controller:
			hud_controller.show_notification("Already in the Moon frame", 2.0)
		return false
	if orbit_transfer_choice == 0:
		session.plan_transfer_to_moon(100000.0)
	else:
		var alt := 0.0
		match orbit_transfer_choice:
			1: alt = 200000.0
			2: alt = 500000.0
			_: alt = 1000000.0
		session.plan_transfer_to_altitude(alt)
	var pl: Dictionary = session.plan_transfer()
	if not bool(session.node.get("active", false)):
		if hud_controller:
			hud_controller.show_notification("No transfer window found", 2.0)
		return false
	if hud_controller:
		hud_controller.show_notification("Transfer to %s planned: %.1f m/s, next window in %.0f min" % [transfer_target_label(), float(pl.get("dv1", 0.0)), maxf(0.0, float(pl.get("wait_time", 0.0))) / 60.0], 3.2)
	return true

## Touch More drawer: toggle every scene light except the sun. Engine lights are
## owned by FlightController and follow the shared lights_enabled flag.
func toggle_lights() -> bool:
	_lights_enabled = not _lights_enabled
	apply_lights_state()
	if hud_controller:
		hud_controller.show_notification("Lights: %s" % ("ON" if _lights_enabled else "OFF"), 1.8)
	return _lights_enabled

func apply_lights_state() -> void:
	var root_node: Node = get_tree().root if is_inside_tree() else null
	if root_node != null:
		for node in root_node.find_children("*", "Light3D", true, false):
			if node == directional_sun:
				continue
			if node is Light3D:
				var lname := str(node.name)
				if lname.begins_with("EngineLight") or lname == "GroundLight":
					continue
				(node as Light3D).visible = _lights_enabled
	for body in [current_stack, current_booster, current_ship]:
		if is_instance_valid(body):
			body.lights_enabled = _lights_enabled
			if body.has_method("_update_visual_effects"):
				body._update_visual_effects(0.0)

func _on_mission_concluded(full_success: bool, results: Dictionary) -> void:
	_warp_index = 0
	Engine.time_scale = 1.0
	_orbit_deorbit_auto = false
	if hud_controller and hud_controller.has_method("close_orbit_map"):
		hud_controller.close_orbit_map()
	_set_world_visible(true)
	# Freeze the mission as soon as results appear: release held input and steering,
	# hide the HUD/touch layer and pause the simulation tree. MenuController is
	# PROCESS_MODE_ALWAYS so the results buttons still work.
	results_active = true
	is_game_active = false
	is_paused = false
	_release_flight_inputs()
	if hud_controller:
		if hud_controller.has_method("hide_for_results"):
			hud_controller.hide_for_results()
		else:
			hud_controller.visible = false
	if is_inside_tree():
		get_tree().paused = true
	if AudioManagerScript.instance:
		AudioManagerScript.instance.set_pause_active(false)
		AudioManagerScript.instance.cut_engine()
		AudioManagerScript.instance.notify_voice("success" if full_success else "failure")
	var mission := _current_mission()
	var planet := PlanetCatalogScript.get_planet(str(mission.get("planet_id", "earth")))
	var b_ok := _b(results.get("booster_success", false))
	var s_ok := _b(results.get("ship_success", false))
	var saved_mission_id := str(mission.get("id", get_selected_mission_id()))
	var elapsed_for_reward := float(results.get("elapsed_time", 0.0))
	var xp_before := SaveStoreScript.xp_total()
	# Round 11B: mission XP comes only from first-time ladder step completion.
	# Profile stays a compatible mirror; non-ladder missions and replays give 0 XP.
	var record := ProfileScript.record_mission(
		saved_mission_id,
		str(mission.get("planet_id", "earth")),
		full_success,
		b_ok,
		s_ok,
		elapsed_for_reward,
		float(results.get("booster_error", -1.0)),
		float(results.get("ship_error", -1.0)),
		0
	)
	SaveStoreScript.record_mission(saved_mission_id, record)
	var ladder_result: Dictionary = {"ok": false, "first_time": false, "xp_awarded": 0}
	if full_success and CampaignLadderScript.is_ladder_mission(saved_mission_id):
		var ship_err := float(results.get("ship_error", record.get("best_ship_error", -1.0)))
		var boost_err := float(results.get("booster_error", record.get("best_booster_error", -1.0)))
		var best_text := "Both stages landed"
		if ship_err >= 0.0:
			best_text = "Best: %.2f m" % ship_err
		elif boost_err >= 0.0:
			best_text = "Best: %.2f m" % boost_err
		if MissionCatalogScript.is_orbit_mission(mission) and ship_err < 0.0:
			best_text = "Orbit complete"
		ladder_result = ProgressionScript.complete_ladder_step(saved_mission_id, {
			"elapsed": elapsed_for_reward,
			"best_result": best_text,
		})
	if not bool(ladder_result.get("ok", false)):
		ProgressionScript.sync_profile()
	var xp_after := SaveStoreScript.xp_total()
	var failure_cause := str(results.get("cause", ""))
	var failure_stage := str(results.get("stage", ""))
	var failure_fuel := float(results.get("fuel", 0.0))
	var stack_failure := _b(results.get("stack_failure", false))
	var elapsed_result := float(results.get("elapsed_time", 0.0))
	var is_orbit_result := str(results.get("flight_profile", "")) == "orbit" or MissionCatalogScript.is_orbit_mission(mission)
	var failure_reason := ""
	if not full_success:
		var parts: Array[String] = []
		if stack_failure:
			var st := failure_stage if failure_stage != "" else "Stack"
			var cause := failure_cause if failure_cause != "" else "LAUNCH_FAILED"
			parts.append("%s %s after %.1f s (fuel %.0f kg remaining)" % [st, cause, elapsed_result, failure_fuel])
		elif is_orbit_result:
			var bc_o := str(results.get("booster_cause", ""))
			var sc_o := str(results.get("ship_cause", ""))
			if not b_ok:
				parts.append("Booster %s after %.1f s (fuel %.0f kg remaining)" % [bc_o if bc_o != "" else "RECOVERY_FAILED", elapsed_result, float(results.get("booster_fuel", 0.0))])
			if not s_ok:
				parts.append("Starship %s after %.1f s (fuel %.0f kg remaining)" % [sc_o if sc_o != "" else "ORBIT_FAILED", elapsed_result, float(results.get("ship_fuel", 0.0))])
		else:
			for body in [current_booster, current_ship]:
				if is_instance_valid(body):
					var d: Dictionary = body.recovery_details
					var res := str(body.recovery_result)
					if res == "":
						res = "LOST"
					if res != "SAFE_TOUCHDOWN":
						parts.append("%s %s (error %.1f m, Vv %.1f m/s, fuel %.0f kg, t=%.1f s)" % [body.vehicle_name, res, float(d.get("dist_from_center", 0.0)), float(d.get("vert_speed", 0.0)), float(body.propellant_mass), elapsed_result])
			if parts.is_empty():
				var bc := str(results.get("booster_cause", ""))
				var sc := str(results.get("ship_cause", ""))
				if bc != "" and bc != "SAFE_TOUCHDOWN":
					parts.append("Booster %s after %.1f s (fuel %.0f kg remaining)" % [bc, elapsed_result, float(results.get("booster_fuel", 0.0))])
				if sc != "" and sc != "SAFE_TOUCHDOWN":
					parts.append("Ship %s after %.1f s (fuel %.0f kg remaining)" % [sc, elapsed_result, float(results.get("ship_fuel", 0.0))])
			if parts.is_empty():
				var cause2 := failure_cause if failure_cause != "" else "RECOVERY_FAILED"
				parts.append("%s %s after %.1f s (fuel %.0f kg remaining)" % [failure_stage if failure_stage != "" else "Mission", cause2, elapsed_result, failure_fuel])
		failure_reason = "; ".join(PackedStringArray(parts))
	var bb: Dictionary = current_booster.recovery_details if is_instance_valid(current_booster) else {}
	var sb: Dictionary = current_ship.recovery_details if is_instance_valid(current_ship) else {}
	var failure_phase := _phase_for_failure(saved_mission_id, mission, results, b_ok, s_ok)
	var debrief: Dictionary = {}
	if full_success:
		SaveStoreScript.reset_failure_counter()
		_flight_failure = {}
	else:
		var telemetry := _build_failure_telemetry(results, mission, b_ok, s_ok, failure_phase)
		var cause_info := FailureCauseScript.classify(telemetry)
		var fail_state: Dictionary = SaveStoreScript.record_failure(saved_mission_id, failure_phase)
		var offer: Dictionary = {}
		var offer_state: Dictionary = SaveStoreScript.consume_failure_offer(saved_mission_id, failure_phase)
		if bool(offer_state.get("offer", false)):
			offer = FailureCauseScript.offer_for(saved_mission_id, failure_phase)
		debrief = {
			"cause_id": str(cause_info.get("cause_id", "flight_failure")),
			"title": str(cause_info.get("title", "Flight ended")),
			"sentence": str(cause_info.get("sentence", "")),
			"numbers": cause_info.get("numbers", []),
			"hint": str(cause_info.get("hint", "")),
			"phase": failure_phase,
			"retry_phase": failure_phase,
			"count": int(fail_state.get("count", 1)),
			"offer": offer,
		}
		_flight_failure = debrief.duplicate(true)
		_active_phase_name = failure_phase
	var context := {
		"mission_id": str(mission.get("id", "")),
		"mission_name": str(mission.get("name", "")),
		"planet_id": str(planet.get("id", "earth")),
		"planet_name": str(planet.get("name", "")),
		"xp_before": xp_before,
		"xp_after": xp_after,
		"xp_gained": xp_after - xp_before,
		"ladder_xp_awarded": int(ladder_result.get("xp_awarded", 0)),
		"ladder_first_time": bool(ladder_result.get("first_time", false)),
		"ladder_step": CampaignLadderScript.step_number_for_mission(saved_mission_id),
		"record": record,
		"rank": ProfileScript.get_rank(),
		"failure_reason": failure_reason,
		"failure_cause": failure_cause,
		"failure_stage": failure_stage,
		"failure_fuel": failure_fuel,
		"stack_failure": stack_failure,
		"booster_fuel": float(results.get("booster_fuel", 0.0)),
		"ship_fuel": float(results.get("ship_fuel", 0.0)),
		"booster_cause": str(results.get("booster_cause", "")),
		"ship_cause": str(results.get("ship_cause", "")),
		"booster_success": b_ok,
		"ship_success": s_ok,
		"elapsed": elapsed_result,
		"booster_error": float(bb.get("dist_from_center", -1.0)),
		"ship_error": float(sb.get("dist_from_center", -1.0)),
		"booster_vert_speed": float(bb.get("vert_speed", 0.0)),
		"ship_vert_speed": float(sb.get("vert_speed", 0.0)),
		"flight_profile": "orbit" if is_orbit_result else "twin_landing",
		"booster_state": str(results.get("booster_state", results.get("booster_cause", ""))),
		"ship_state": str(results.get("ship_state", results.get("ship_cause", ""))),
		"hold_time_s": float(results.get("hold_time_s", 0.0)),
		"orbit_apoapsis_km": float(results.get("orbit_apoapsis_km", -1.0)),
		"orbit_periapsis_km": float(results.get("orbit_periapsis_km", -1.0)),
		"orbit_body": str(results.get("orbit_body", "earth")),
		"failure_debrief": debrief,
		"retry_phase": failure_phase,
		"failure_phase": failure_phase,
	}
	_pending_result = {
		"success": full_success,
		"elapsed": elapsed_result,
		"booster_fuel": float(results.get("booster_fuel", 0.0)),
		"ship_fuel": float(results.get("ship_fuel", 0.0)),
		"booster_success": b_ok,
		"ship_success": s_ok,
		"context": context.duplicate(true),
	}
	if full_success and _active_phase_name == "":
		_active_phase_name = "landing"
	_autosave_flight("conclusion")
	if menu_controller and menu_controller.has_method("set_result_context"):
		menu_controller.set_result_context(context)
	if menu_controller and menu_controller.has_method("show_results"):
		menu_controller.show_results(
			full_success,
			results.get("elapsed_time", 0.0),
			results.get("booster_fuel", 0.0),
			results.get("ship_fuel", 0.0),
			results.get("booster_success", false),
			results.get("ship_success", false)
		)

func toggle_pause() -> void:
	if not is_game_active or results_active: return
	if not is_paused and menu_controller and menu_controller.has_method("save_settings"):
		menu_controller.save_settings()
	is_paused = not is_paused
	if is_paused and is_game_active:
		_autosave_flight("pause")
	get_tree().paused = is_paused
	if staging_manager != null:
		pass
	Engine.time_scale = 1.0 if (is_paused or _orbit_analytic_warp_active()) else float(TIME_WARP_MULTIPLIERS[_warp_index])
	if AudioManagerScript.instance:
		AudioManagerScript.instance.set_pause_active(is_paused)
	if menu_controller and menu_controller.has_method("show_pause"):
		menu_controller.show_pause(is_paused)
	if not is_paused:
		SettingsStore.save_settings()

func toggle_controls_panel() -> void:
	if menu_controller and menu_controller.has_method("show_controls"):
		var ctrl_node: Control = menu_controller.get_node_or_null("ControlsPanel")
		var is_vis: bool = ctrl_node.visible if ctrl_node else false
		menu_controller.show_controls(not is_vis)

# --- Round 2 photo mode, query params and debug stats -------------------------

func _query_param(param_name: String) -> String:
	if OS.has_feature("web"):
		var jsbridge = Engine.get_singleton("JavaScriptBridge")
		if jsbridge != null:
			var expr := "(()=>{try{const v=new URLSearchParams(window.location.search).get('%s');return v===null?'':String(v);}catch(e){return '';}})()" % param_name
			var res = jsbridge.eval(expr, true)
			if res != null:
				return str(res)
		return ""
	var prefix := "--" + param_name + "="
	for arg in OS.get_cmdline_args():
		if arg.begins_with(prefix):
			return arg.substr(prefix.length())
	return ""

## Optional ?tier=low|balanced|mobile|high (or --tier=...) override for preview checks.
func _apply_query_tier() -> void:
	if photo_mode_active:
		return
	var tier_s := _query_param("tier").to_lower()
	if tier_s != "" and menu_controller != null and menu_controller.has_method("_set_tier"):
		match tier_s:
			"low": menu_controller._set_tier(QualityTier.Tier.LOW)
			"balanced": menu_controller._set_tier(QualityTier.Tier.BALANCED)
			"mobile": menu_controller._set_tier(QualityTier.Tier.HIGH)
			"high": menu_controller._set_tier(QualityTier.Tier.HIGH)
			_: pass
	if _query_param("noshadow") != "" and directional_sun != null:
		directional_sun.shadow_enabled = false
	if _query_param("noclouds") != "":
		if environment_world and environment_world.environment and environment_world.environment.sky and environment_world.environment.sky.sky_material is ShaderMaterial:
			(environment_world.environment.sky.sky_material as ShaderMaterial).set_shader_parameter("cloud_amount", 0.0)
		if world_node:
			var g := world_node.get_node_or_null("LaunchSite/Terrain/Ocean")
			if g != null and g.has_method("get_ground_material"):
				g.get_ground_material().set_shader_parameter("cloud_amount", 0.0)
	if _query_param("noground") != "" and world_node:
		var g2 := world_node.get_node_or_null("LaunchSite/Terrain/Ocean")
		if g2 is Node3D:
			(g2 as Node3D).visible = false
	if _query_param("noui") != "":
		var ui := get_node_or_null("../UI") as CanvasLayer
		if ui != null:
			ui.visible = false
	if _query_param("nobg") != "" and environment_world != null and environment_world.environment != null:
		environment_world.environment.background_mode = Environment.BG_COLOR
		environment_world.environment.background_color = Color(0.05, 0.1, 0.2)
	if _query_param("skymode") != "" and environment_world != null and environment_world.environment != null and environment_world.environment.sky != null:
		environment_world.environment.sky.process_mode = int(_query_param("skymode"))
	if _query_param("noworld") != "" and world_node != null:
		for ch in world_node.get_children():
			if ch is Node3D:
				(ch as Node3D).visible = false
	if _query_param("rings") != "" and world_node != null:
		var rg := world_node.get_node_or_null("LaunchSite/Terrain/Ocean")
		var parts := _query_param("rings").split("x")
		if rg != null and rg.has_method("configure_rings") and parts.size() == 2:
			rg.configure_rings(int(parts[0]), int(parts[1]))
	if _query_param("nocast") != "":
		for m in find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _query_param("nolights") != "":
		for nd in find_children("*", "OmniLight3D", true, false):
			(nd as OmniLight3D).visible = false
	if _query_param("noparticles") != "":
		for pname in ["ExhaustCore", "PlumeInner", "ShockDiamonds", "RCSJets"]:
			var pn := find_child(pname, true, false)
			if pn is Node3D: (pn as Node3D).visible = false
	if world_node != null:
		if _query_param("norocket") != "":
			for ch in world_node.get_children():
				if ch is RigidBody3D:
					(ch as RigidBody3D).visible = false
		if _query_param("nosite") != "":
			var ls := world_node.get_node_or_null("LaunchSite") as Node3D
			if ls != null: ls.visible = false
		if _query_param("noplats") != "":
			for pn in ["PlatformA", "PlatformB"]:
				var pn_node := world_node.get_node_or_null(pn) as Node3D
				if pn_node != null: pn_node.visible = false
		if _query_param("nohills") != "":
			var hc := world_node.get_node_or_null("Scenery") as Node3D
			if hc != null: hc.visible = false

## Photo mode (?photo=1&alt=80000&tier=balanced on web, or --photo=1 --alt=... natively):
## fixed Earth theme, fixed sun, fixed pitch/yaw, no UI, same camera for every altitude.
func _maybe_start_photo_mode() -> void:
	var photo := _query_param("photo")
	if photo == "" or photo == "0" or photo.to_lower() == "false":
		return
	photo_mode_active = true
	var alt := 100.0
	var alt_s := _query_param("alt")
	if alt_s != "":
		alt = maxf(1.0, float(alt_s))
	var tier_s := _query_param("tier").to_lower()
	selected_mission_id = "earth_coastal_01"
	rocket_design = RocketDesignScript.default_design()
	if menu_controller and menu_controller.has_method("_set_tier"):
		match tier_s:
			"low": menu_controller._set_tier(QualityTier.Tier.LOW)
			"balanced": menu_controller._set_tier(QualityTier.Tier.BALANCED)
			"mobile": menu_controller._set_tier(QualityTier.Tier.HIGH)
			"high": menu_controller._set_tier(QualityTier.Tier.HIGH)
			_: pass
	is_game_active = false
	is_paused = false
	get_tree().paused = false
	_apply_preview_environment()
	if stack_scene:
		_spawn_initial_stack()
	var ui := get_node_or_null("../UI") as CanvasLayer
	if ui != null:
		ui.visible = false
	if menu_controller != null:
		menu_controller.visible = false
	# Fixed camera: sea on +X (right), coast/land on -X, yaw 16 deg toward the sea
	# and pitch -6 deg so the sun/glint sit in the right of frame at every altitude.
	const PHOTO_PITCH_DEG := -6.0
	const PHOTO_YAW_DEG := -16.0
	const PHOTO_POS_X := 26.0
	const PHOTO_POS_Z := 190.0
	var yaw := deg_to_rad(PHOTO_YAW_DEG)
	var pitch := deg_to_rad(PHOTO_PITCH_DEG)
	var forward := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var cam_pos := Vector3(PHOTO_POS_X, alt, PHOTO_POS_Z)
	if camera_controller:
		camera_controller.set_process(false)
		camera_controller.set_physics_process(false)
		camera_controller.current_mode = CameraControllerScript.CameraMode.CHASE
		camera_controller.near = 0.5
		camera_controller.far = 8000000.0
		camera_controller.global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), cam_pos)
		camera_controller.current = true
	_set_sky_altitude_exact(alt)
	if world_node:
		var ground := world_node.get_node_or_null("LaunchSite/Terrain/Ocean")
		if ground != null and ground.has_method("update_grid"):
			ground.update_grid(cam_pos, alt)
	print("PHOTO_MODE alt=%.1f tier=%s renderer=%s" % [alt, QualityTier.tier_label(QualityTier.current_tier), QualityTier.renderer_label()])

func _process(delta: float) -> void:
	if craft_fleet != null:
		_fleet_sync_accum += delta
		if _fleet_sync_accum >= 1.0:
			_fleet_sync_accum = 0.0
			_sync_fleet_orbit()
		craft_fleet.tick(delta)
	_observe_contacts()
	_flush_sky_altitude(delta)
	QualityTier.tick_adaptive(delta, get_parent())
	if not _debug_stats:
		return
	_stats_timer += delta
	if _stats_timer >= 0.5:
		_stats_timer = 0.0
		var alt := 0.0
		if selected_vehicle and is_instance_valid(selected_vehicle):
			alt = selected_vehicle.altitude_asl
		var draws := int(round(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		var fps := int(round(Engine.get_frames_per_second()))
		var stats_text := "AETHER_STATS tier=%s renderer=%s fps=%d draws=%d alt=%.0f active=%s photo=%s" % [
			QualityTier.tier_label(QualityTier.current_tier), QualityTier.renderer_label(), fps, draws, alt, str(is_game_active), str(photo_mode_active)]
		get_window().title = stats_text
		if _stats_timer == 0.0:
			print(stats_text)

func _notification(what: int) -> void:
	# Clear held inputs when window focus is lost (Requirement 12)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_flight_inputs()
		if is_game_active or not _pending_result.is_empty():
			_autosave_flight("focus_loss")
		if craft_fleet != null:
			craft_fleet.autosave("background")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_game_active or not _pending_result.is_empty():
			_autosave_flight("close")
		if craft_fleet != null:
			craft_fleet.autosave("background")

# ---------------------------------------------------------------- Round 12 flight safety

func _reset_flight_tracking() -> void:
	_reset_contact_feedback()
	_phase_checkpoints = {}
	_pending_result = {}
	_flight_failure = {}
	_mission_flags = {}
	_objectives_done = {}
	_active_phase_name = "pad"


func _staging_state_name() -> String:
	if staging_manager == null:
		return "PRELAUNCH"
	var names := ["PRELAUNCH", "COUNTDOWN", "ASCENT", "SEPARATED_FLIGHT", "MISSION_COMPLETE"]
	var idx := clampi(int(staging_manager.current_state), 0, names.size() - 1)
	return str(names[idx])


func _mission_has_phase(phase: String) -> bool:
	var mission := _current_mission()
	var mid := str(mission.get("id", selected_mission_id))
	return FlightSnapshotScript.mission_has_phase(mid, phase, mission)


func _current_named_phase() -> String:
	var mission := _current_mission()
	var mid := str(mission.get("id", selected_mission_id))
	var mtype := FlightSnapshotScript.mission_type_for(mid, mission)
	var orbit_session_now = get_orbit_session()
	var orbit_phase := str(orbit_session_now.phase) if orbit_session_now != null else ""
	var elapsed := float(staging_manager.mission_elapsed_time) if staging_manager != null else 0.0
	var flags := _phase_flags_scratch
	flags.clear()
	for fk in _mission_flags.keys():
		flags[fk] = _mission_flags[fk]
	flags["max_q"] = _maxq_triggered or bool(flags.get("max_q", false))
	flags["liftoff"] = elapsed > 0.0 or bool(flags.get("liftoff", false))
	var staged := is_instance_valid(current_ship) or is_instance_valid(current_booster)
	flags["staged"] = staged
	if staged and orbit_session_now == null:
		var ship_alt := current_ship.altitude_asl if is_instance_valid(current_ship) else 1.0e9
		var any_result := false
		for body in [current_booster, current_ship]:
			if is_instance_valid(body) and str(body.recovery_result) != "":
				any_result = true
		if ship_alt < 3000.0 or any_result:
			flags["landed"] = true
		elif elapsed - float(staging_manager.last_staging_time) > 10.0 and bool(flags.get("staged", false)):
			flags["arrived"] = true
	var phase := FlightSnapshotScript.phase_from_state(mtype, _staging_state_name(), orbit_phase, elapsed, flags)
	if not _mission_has_phase(phase):
		phase = FlightSnapshotScript.phase_for_mission(phase, mtype)
	return phase


func _update_flight_tracking() -> void:
	if not is_game_active or is_paused or results_active:
		return
	if _pending_result.size() > 0:
		return
	var phase := _current_named_phase()
	if phase != _active_phase_name:
		_capture_phase_checkpoint(phase, true)


func _capture_phase_checkpoint(phase: String, autosave: bool = true) -> void:
	var mission := _current_mission()
	var mid := str(mission.get("id", selected_mission_id))
	var mtype := FlightSnapshotScript.mission_type_for(mid, mission)
	var target := phase if _mission_has_phase(phase) else FlightSnapshotScript.phase_for_mission(phase, mtype)
	_active_phase_name = target
	if _pending_result.is_empty():
		var snap: Dictionary = FlightSnapshotScript.capture_from_game(self)
		snap["active_phase"] = target
		snap["pending_result"] = {}
		snap["checkpoints"] = {}
		_phase_checkpoints[target] = snap.duplicate(true)
	if autosave:
		_autosave_flight("phase_" + target)


## Public hook for interplanetary fleet phases (docking, transfer_burn, arrival).
func autosave_phase(phase_name: String, mission_id_override: String = "") -> bool:
	if photo_mode_active:
		return false
	if mission_id_override != "":
		var mid_o := mission_id_override.strip_edges()
		if mid_o == "":
			return false
		var p_o := FlightSnapshotScript.canonical_phase(phase_name)
		var snap_o: Dictionary = FlightSnapshotScript.capture_from_game(self)
		snap_o["mission_id"] = mid_o
		snap_o["campaign_step"] = FlightSnapshotScript.step_for_mission(mid_o)
		snap_o["mission_type"] = FlightSnapshotScript.mission_type_for(mid_o)
		snap_o["active_phase"] = p_o
		snap_o["pending_result"] = {}
		snap_o["checkpoints"] = {}
		var header_o: Dictionary = FlightSnapshotScript.header(snap_o)
		header_o["mission_name"] = str(_current_mission().get("name", ""))
		var slot_o := {
			"header": header_o,
			"snapshot": snap_o,
			"checkpoints": _phase_checkpoints.duplicate(true),
			"saved_at": int(Time.get_unix_time_from_system()),
		}
		return SaveStoreScript.save_flight_slot(slot_o)
	if _mission_has_phase(phase_name):
		_capture_phase_checkpoint(phase_name, true)
		return true
	_autosave_flight("phase_" + phase_name)
	return true


func _autosave_flight(_reason: String = "") -> bool:
	_sync_fleet_orbit()
	if photo_mode_active or not is_inside_tree():
		return false
	var mid := get_selected_mission_id()
	if mid == "":
		return false
	var snap: Dictionary = FlightSnapshotScript.capture_from_game(self)
	snap["active_phase"] = _active_phase_name
	snap["pending_result"] = _pending_result.duplicate(true)
	snap["checkpoints"] = {}
	var header: Dictionary = FlightSnapshotScript.header(snap)
	header["mission_name"] = str(_current_mission().get("name", ""))
	var slot := {
		"header": header,
		"snapshot": snap,
		"checkpoints": _phase_checkpoints.duplicate(true),
		"saved_at": int(Time.get_unix_time_from_system()),
	}
	var ok := SaveStoreScript.save_flight_slot(slot)
	if craft_fleet != null and not craft_fleet.craft_list().is_empty():
		craft_fleet.autosave(_reason if _reason != "" else "autosave")
	return ok


func _phase_for_failure(mission_id: String, mission: Dictionary, results: Dictionary, b_ok: bool, s_ok: bool) -> String:
	var phase := _active_phase_name
	if phase == "":
		phase = "pad"
	var mtype := FlightSnapshotScript.mission_type_for(mission_id, mission)
	var pm := FlightSnapshotScript.phase_map_for(mission_id, mission)
	if bool(results.get("stack_failure", false)):
		if phase == "pad" and float(results.get("elapsed_time", 0.0)) > 0.5 and pm.has("ascent"):
			phase = "ascent"
	elif str(results.get("flight_profile", "")) == "orbit" and not s_ok:
		if pm.has("orbit_insertion"):
			phase = "orbit_insertion"
	elif not b_ok or not s_ok:
		if pm.has("landing"):
			phase = "landing"
	if not pm.has(phase):
		phase = FlightSnapshotScript.phase_for_mission(phase, mtype)
	return phase


func _build_failure_telemetry(results: Dictionary, mission: Dictionary, b_ok: bool, s_ok: bool, phase: String) -> Dictionary:
	var b = current_booster if is_instance_valid(current_booster) else null
	var s = current_ship if is_instance_valid(current_ship) else null
	var bd: Dictionary = b.recovery_details if b != null else {}
	var sd: Dictionary = s.recovery_details if s != null else {}
	var fail_body = b if not b_ok else s
	var fd: Dictionary = fd_details(bd, sd, b_ok)
	# Choose the failing stage's recovery numbers when present.
	var details: Dictionary = {}
	if fail_body != null and fail_body.recovery_details is Dictionary and not (fail_body.recovery_details as Dictionary).is_empty():
		details = fail_body.recovery_details
	elif not fd.is_empty():
		details = fd
	var stack_fail := bool(results.get("stack_failure", false))
	var reason := str(results.get("cause", ""))
	if stack_fail:
		if reason == "":
			reason = "LAUNCH_FAILED"
	else:
		var bc := str(results.get("booster_cause", ""))
		var sc := str(results.get("ship_cause", ""))
		var body_res := ""
		if fail_body != null:
			body_res = str(fail_body.recovery_result)
		if body_res != "" and body_res != "SAFE_TOUCHDOWN":
			reason = body_res
		elif not b_ok and bc != "":
			reason = bc
		elif not s_ok and sc != "":
			reason = sc
		elif reason == "":
			reason = "RECOVERY_FAILED"
	var fuel := float(results.get("fuel", 0.0))
	if not stack_fail:
		if not b_ok:
			fuel = float(results.get("booster_fuel", 0.0))
		elif not s_ok:
			fuel = float(results.get("ship_fuel", 0.0))
	var vert := absf(float(details.get("vert_speed", 0.0)))
	var horiz := absf(float(details.get("horiz_speed", 0.0)))
	var impact_speed := sqrt(vert * vert + horiz * horiz)
	var dist := float(details.get("dist_from_center", 0.0))
	var telemetry := {
		"reason": reason,
		"fail_state": reason,
		"stack_failure": stack_fail,
		"booster_ok": b_ok,
		"ship_ok": s_ok,
		"booster_cause": str(results.get("booster_cause", "")),
		"ship_cause": str(results.get("ship_cause", "")),
		"stage": str(results.get("stage", "")),
		"phase": phase,
		"elapsed_s": float(results.get("elapsed_time", 0.0)),
		"time_s": float(results.get("elapsed_time", 0.0)),
		"propellant_left_kg": fuel,
		"fuel": fuel,
	}
	if details.has("vert_speed"):
		telemetry["vertical_speed_mps"] = vert
	if details.has("horiz_speed"):
		telemetry["horizontal_speed_mps"] = horiz
	if impact_speed > 0.0:
		telemetry["impact_speed_mps"] = impact_speed
	if dist > 0.0:
		telemetry["distance_m"] = dist
	if fuel <= 0.5 and not stack_fail:
		telemetry["out_of_fuel"] = true
		telemetry["delta_v_left_mps"] = 0.0
	var bo = get_orbit_session()
	if bo != null:
		if not bool(bo.orbit_reached) or str(bo.phase) == "FAILED":
			if str(bo.failure_reason) != "":
				telemetry["reason"] = str(bo.failure_reason)
		var el: Dictionary = bo.elements()
		if bool(el.get("valid", false)) and not bool(el.get("hyperbolic", false)):
			telemetry["orbit_apo_km"] = (float(el.apoapsis) - bo.body_radius()) / 1000.0
			telemetry["orbit_peri_km"] = (float(el.periapsis) - bo.body_radius()) / 1000.0
		telemetry["target_alt_km"] = float(bo.target_altitude) / 1000.0
	var bo_phase := ""
	var bo_reason := ""
	if bo != null:
		bo_phase = str(bo.phase)
		bo_reason = str(bo.failure_reason)
	if str(phase) == "orbit_insertion" or bo_phase == "FAILED":
		telemetry["missed_capture"] = bo_reason == "NO_ORBIT" or bo_reason == "ORBIT_NOT_STABLE" or str(results.get("ship_cause", "")) == "ORBIT_FAILED"
	if str(results.get("flight_profile", "")) == "orbit" and not s_ok:
		var sc2 := str(results.get("ship_cause", ""))
		if sc2 in ["NO_ORBIT", "ORBIT_NOT_STABLE", "ORBIT_FAILED"] or bo_reason == "NO_ORBIT":
			telemetry["missed_capture"] = true
	return telemetry


func fd_details(bd: Dictionary, sd: Dictionary, b_ok: bool) -> Dictionary:
	if not b_ok and not bd.is_empty():
		return bd
	if not sd.is_empty():
		return sd
	return {}


func finish_flight() -> void:
	SaveStoreScript.clear_flight_slot()
	_pending_result = {}
	_phase_checkpoints = {}


func save_and_exit() -> void:
	if is_game_active or not _pending_result.is_empty():
		_autosave_flight("save_exit")
	return_to_menu()


func resume_saved_flight() -> bool:
	var slot: Dictionary = SaveStoreScript.get_flight_slot()
	if slot.is_empty():
		return false
	var snap: Dictionary = slot.get("snapshot", {})
	if snap.is_empty():
		return false
	_phase_checkpoints = (slot.get("checkpoints", {}) as Dictionary).duplicate(true) if slot.get("checkpoints", {}) is Dictionary else {}
	var pending: Dictionary = snap.get("pending_result", {}) if snap.get("pending_result", {}) is Dictionary else {}
	var ok: bool = FlightSnapshotScript.restore_into_game(self, snap)
	if not ok:
		return false
	_active_phase_name = str(snap.get("active_phase", "pad"))
	if not pending.is_empty():
		_pending_result = pending.duplicate(true)
		_restore_pending_result(_pending_result)
	else:
		_pending_result = {}
		_show_resumed_flight()
	return true


func accept_assist_offer() -> void:
	_assist_after_retry = true


func _apply_assist_after_retry() -> void:
	if not _assist_after_retry:
		return
	_assist_after_retry = false
	var v = selected_vehicle
	if v == null and is_instance_valid(current_ship):
		v = current_ship
	if v != null and is_instance_valid(v) and "is_autopilot" in v:
		v.is_autopilot = true


func retry_from_phase(phase_name: String = "") -> bool:
	var mission := _current_mission()
	var mid := str(mission.get("id", selected_mission_id))
	var pm := FlightSnapshotScript.phase_map_for(mid, mission)
	var target_phase := phase_name if phase_name != "" else _active_phase_name
	var idx := pm.find(target_phase)
	if idx < 0:
		idx = pm.size() - 1
	var chosen := ""
	for i in range(idx, -1, -1):
		var p := str(pm[i])
		if _phase_checkpoints.has(p) and _phase_checkpoints[p] is Dictionary:
			var cp_try: Dictionary = _phase_checkpoints[p]
			if str(cp_try.get("mission_id", mid)) == mid:
				chosen = p
				break
	if chosen == "":
		return restart_mission()
	var cp: Dictionary = (_phase_checkpoints[chosen] as Dictionary).duplicate(true)
	cp["active_phase"] = chosen
	cp["pending_result"] = {}
	cp["checkpoints"] = {}
	_pending_result = {}
	var ok: bool = FlightSnapshotScript.restore_into_game(self, cp)
	if not ok:
		return restart_mission()
	_active_phase_name = chosen
	_show_resumed_flight()
	_apply_assist_after_retry()
	_autosave_flight("retry_phase")
	return true


func retry_from_launch() -> bool:
	var ok: bool = restart_mission()
	_apply_assist_after_retry()
	return ok


func _show_resumed_flight() -> void:
	results_active = false
	is_game_active = true
	is_paused = false
	if is_inside_tree():
		get_tree().paused = false
	StoreServiceScript.set_in_flight(true)
	_release_flight_inputs()
	if menu_controller:
		if menu_controller.has_method("_hide_overlays_for_flight"):
			menu_controller._hide_overlays_for_flight()
		if menu_controller.has_method("show_title"):
			menu_controller.show_title(false)
		if menu_controller.has_method("show_pause"):
			menu_controller.show_pause(false)
		if menu_controller.has_method("show_controls"):
			menu_controller.show_controls(false)
		var res_node: Control = menu_controller.get_node_or_null("ResultsScreen")
		if res_node:
			res_node.visible = false
	if staging_manager != null and _active_phase_name != "pad":
		staging_manager._ignition_called = true
		if int(staging_manager.current_state) == 0 and _active_phase_name != "pad":
			staging_manager.current_state = 2
	if AudioManagerScript.instance:
		AudioManagerScript.instance.set_pause_active(false)
		AudioManagerScript.instance.set_music_scene("flight")


func _restore_pending_result(pending: Dictionary) -> void:
	_show_resumed_flight()
	# A resumed pending result shows the saved result/debrief and never pays XP again.
	is_game_active = false
	results_active = true
	if is_inside_tree():
		get_tree().paused = true
	if AudioManagerScript.instance:
		AudioManagerScript.instance.cut_engine()
	if hud_controller:
		if hud_controller.has_method("hide_for_results"):
			hud_controller.hide_for_results()
		else:
			hud_controller.visible = false
	var ctx: Dictionary = pending.get("context", {}) if pending.get("context", {}) is Dictionary else {}
	var success := bool(pending.get("success", false))
	if menu_controller and menu_controller.has_method("set_result_context"):
		menu_controller.set_result_context(ctx)
	if menu_controller and menu_controller.has_method("show_results"):
		var b_ok := bool(pending.get("booster_success", false))
		var s_ok := bool(pending.get("ship_success", false))
		menu_controller.show_results(
			success,
			float(pending.get("elapsed", 0.0)),
			float(pending.get("booster_fuel", 0.0)),
			float(pending.get("ship_fuel", 0.0)),
			b_ok,
			s_ok
		)


func get_failure_debrief() -> Dictionary:
	return _flight_failure.duplicate(true)


func get_active_phase_name() -> String:
	return _active_phase_name


func get_phase_checkpoints() -> Array:
	var out: Array = _phase_checkpoints.keys()
	out.sort()
	return out
