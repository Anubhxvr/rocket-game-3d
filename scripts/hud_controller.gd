class_name HUDController
extends Control
## Round 20: one HUD root. Layers: HUD 10, Map 20, Pause 30, Toast 40.
## The legacy HUD nodes and in-flight mini-map are gone. Public hooks used by
## GameManager and MenuController stay as thin adapters.

const T = preload("res://scripts/ui_tokens.gd")
const FlightHudScript = preload("res://scripts/flight_hud.gd")
const ToastScript = preload("res://scripts/hud_toasts.gd")
const PauseSheetScript = preload("res://scripts/flight_pause.gd")
const OrbitMapScript = preload("res://scripts/orbit_map.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const HapticsScript = preload("res://scripts/haptics.gd")
const MotionScript = preload("res://scripts/motion.gd")
const UiDepthScript = preload("res://scripts/ui_depth.gd")
const AutoLandScript = preload("res://scripts/auto_land.gd")

const WARNING_PRIORITY := ["crash_imminent", "out_of_fuel", "off_course", "low_twr", "low_fuel"]
const HINT_IDS := ["steer", "throttle", "stage", "map", "warp", "lights", "target", "landing", "rcs_translation"]
const TOAST_FADE := 0.15
const TOAST_MAX_QUEUE := 3
# Round 23 HUD cadence: telemetry 12.5 Hz, radar 10 Hz, attitude 30 Hz.
# The compact HUD is one custom-drawn control, so its single redraw runs at the
# slowest requested rate (12.5 Hz). Radar is absent in the R20 HUD.
const TELEMETRY_HZ := 12.5
const RADAR_HZ := 10.0
const ATTITUDE_HZ := 30.0
const HUD_REDRAW_INTERVAL_S := 1.0 / TELEMETRY_HZ

# Layers.
var hud_layer: Control = null
var map_layer: Control = null
var pause_layer: Control = null
var toast_layer: Control = null
var flight_hud = null
var orbit_map = null
var pause_sheet = null
var toast_view = null

# Compatibility data hooks.
var active_vehicle = null
var booster_vehicle = null
var ship_vehicle = null
var guidance_booster = null
var guidance_ship = null
var game_manager = null
var touch_controls = null
var platform_a_pos := Vector3(900.0, 2.0, 60.0)
var platform_b_pos := Vector3(3500.0, 2.0, -60.0)
var mission_elapsed: float = 0.0
var camera_mode_text: String = "CHASE"
var hud_mode: String = "simple"
var flight_stage_index: int = 1
var flight_stage_total: int = 2
var orbit_session = null
var lbl_flight_phase: Label = null
var lbl_banner: Label = null
var text_updates: int = 0
var banner_timer: float = 0.0
var active_hint: String = ""
var hint_history: Array[String] = []
var _rcs_hint_timer: float = 0.0
var active_warning: Dictionary = {}
var autopilot_popover_open: bool = false
var data_drawer_open: bool = false
var _phase_raw: String = ""
var _liftoff_timer: float = 0.0
var _was_countdown: bool = false
var _was_separated: bool = false
var _touchdown_seen: bool = false
var _verdict: Dictionary = {}
var _verdict_timer: float = 0.0
var _dock_state: Dictionary = {"active": false}
var _heat_k: float = 0.0
var _heat_state: String = ""
var _map_open: bool = false
var _map_pulse: float = 0.0
var _paused_seen: bool = false
var _toast_queue: Array = []
var _toast_current: Dictionary = {}
var _toast_elapsed: float = 0.0
var _toast_duration: float = 0.0
var _sig: Dictionary = {}
var _redraw_accum: float = 0.0
var _last_phase_badge: String = ""
var _map_pulse_done: bool = false
var _menu_ref = null
var booster_touchdown_speed_mps: float = -1.0
var _booster_touchdown_logged: bool = false
var _booster_touchdown_id: int = 0
var _auto_land_message: String = ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_manager = get_node_or_null("../../GameManager")
	_menu_ref = get_node_or_null("../Menu")
	lbl_flight_phase = Label.new()
	lbl_flight_phase.name = "PhaseData"
	lbl_banner = Label.new()
	lbl_banner.name = "BannerData"
	lbl_banner.visible = false
	add_child(lbl_banner)
	_build_layers()
	_add_touch_controls()
	hud_mode = SettingsStore.hud_mode()
	MotionScript.set_reduced(SettingsStore.reduce_motion())
	_apply_layout()
	set_process(true)

func _build_layers() -> void:
	hud_layer = Control.new()
	hud_layer.name = "HudLayer"
	hud_layer.z_index = 10
	hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(hud_layer)
	flight_hud = FlightHudScript.new()
	flight_hud.name = "FlightHud"
	flight_hud.hud = self
	hud_layer.add_child(flight_hud)

	map_layer = Control.new()
	map_layer.name = "MapLayer"
	map_layer.z_index = 20
	map_layer.visible = false
	map_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	map_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(map_layer)
	orbit_map = OrbitMapScript.new()
	orbit_map.name = "OrbitMap"
	map_layer.add_child(orbit_map)
	orbit_map.setup(game_manager, self)

	pause_layer = Control.new()
	pause_layer.name = "PauseLayer"
	pause_layer.z_index = 30
	pause_layer.visible = false
	pause_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(pause_layer)
	pause_sheet = PauseSheetScript.new()
	pause_sheet.name = "PauseSheet"
	pause_sheet.menu = _menu_ref
	pause_sheet.hud = self
	pause_layer.add_child(pause_sheet)

	toast_layer = Control.new()
	toast_layer.name = "ToastLayer"
	toast_layer.z_index = 40
	toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(toast_layer)
	toast_view = ToastScript.new()
	toast_view.name = "ToastView"
	toast_view.hud = self
	toast_layer.add_child(toast_view)

func _add_touch_controls() -> void:
	touch_controls = TouchControlsScript.new()
	touch_controls.name = "TouchControls"
	# Round 31: touch buttons draw above the HUD layer and below Map/Pause/Toast.
	touch_controls.z_index = 15
	add_child(touch_controls)
	if touch_controls.has_method("setup"):
		touch_controls.setup(game_manager)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_apply_layout()

func _apply_layout() -> void:
	var vp := get_viewport_rect().size if is_inside_tree() else size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(844, 390)
	if flight_hud != null:
		flight_hud.apply_layout(vp)
	if toast_view != null:
		toast_view.apply_layout(vp)
	if pause_sheet != null:
		pause_sheet.apply_layout(vp)
	if orbit_map != null and orbit_map.has_method("apply_layout"):
		orbit_map.apply_layout(vp)

# ---------------------------------------------------------------- public API

func set_hud_mode(mode: String) -> void:
	hud_mode = "pro" if str(mode).to_lower() == "pro" else "simple"
	SettingsStore.set_hud_mode(hud_mode)
	if not is_advanced():
		data_drawer_open = false
	if flight_hud != null:
		flight_hud.apply_layout(get_viewport_rect().size if is_inside_tree() else Vector2(844, 390))
		flight_hud.queue_redraw()
	if orbit_map != null and orbit_map.has_method("refresh_mode"):
		orbit_map.refresh_mode()

func get_hud_mode() -> String:
	return hud_mode

func is_advanced() -> bool:
	return hud_mode == "pro"

func is_simple() -> bool:
	return hud_mode != "pro"

func set_phase(phase: String) -> void:
	_phase_raw = str(phase)
	if lbl_flight_phase != null:
		lbl_flight_phase.text = _phase_raw.replace("_", " ")

func set_flight_stage(stage_index: int, stage_total: int) -> void:
	flight_stage_total = clampi(stage_total, 1, 4)
	flight_stage_index = clampi(stage_index, 1, flight_stage_total)

func set_orbit_session(s) -> void:
	orbit_session = s
	if orbit_map != null and orbit_map.has_method("set_session"):
		orbit_map.set_session(s)

func set_dock_state(state: Dictionary) -> void:
	_dock_state = state.duplicate(true)
	if not _dock_state.has("active"):
		_dock_state["active"] = false

func set_engine_heat(k: float, state: String = "") -> void:
	_heat_k = k
	_heat_state = state

func heat_text() -> String:
	if _heat_state != "":
		return _heat_state
	return "%d K" % int(round(_heat_k))

func trigger_contact_flash(_amber: bool = false) -> void:
	pass

func play_beat(_name: String) -> void:
	pass

func open_help(article_id: String = "controls_flight") -> bool:
	var menu = null
	if is_instance_valid(game_manager) and "menu_controller" in game_manager:
		menu = game_manager.menu_controller
	if menu != null and is_instance_valid(menu) and menu.has_method("show_help_article"):
		return bool(menu.show_help_article(article_id))
	if menu != null and is_instance_valid(menu) and menu.has_method("show_controls"):
		menu.show_controls(true)
		return true
	return false

func replay_hints() -> void:
	active_hint = ""
	hint_history.clear()

func get_active_warning() -> Dictionary:
	active_warning = _compute_warning()
	return active_warning

func _make_warning(id: String, severity: String, text: String, priority: int) -> Dictionary:
	return {
		"id": id, "severity": severity, "text": text, "priority": priority,
		"color": T.A_HUD_RED if severity == "red" or severity == "danger" else T.A_HUD_AMBER,
	}

func _active_guidance():
	if guidance_booster != null and is_instance_valid(guidance_booster) and (booster_vehicle == active_vehicle or guidance_ship == null):
		return guidance_booster
	if guidance_ship != null and is_instance_valid(guidance_ship):
		return guidance_ship
	return null

func _compute_warning() -> Dictionary:
	if not is_instance_valid(active_vehicle):
		return {}
	var v = active_vehicle
	if bool(v.is_touchdown):
		return {}
	var alt: float = float(v.altitude_asl)
	var clearance: float = float(v.ground_clearance)
	var vy: float = float(v.vertical_speed)
	var fuel_ratio: float = float(v.propellant_mass) / maxf(1.0, float(v.max_propellant))
	if (clearance < 250.0 and vy < -8.0) or (alt < 600.0 and vy < -12.0):
		return _make_warning("crash_imminent", "red", "CRASH IMMINENT · PULL UP", 1)
	if fuel_ratio <= 0.0 and not bool(v.is_autopilot):
		return _make_warning("out_of_fuel", "red", "RCS EMPTY · NO CONTROL", 2)
	if fuel_ratio <= 0.01 and (alt > 50.0 or vy < -1.0 or bool(v.engine_ignited)):
		return _make_warning("out_of_fuel", "red", "OUT OF FUEL", 2)
	var guide = _active_guidance()
	if guide != null:
		var terminal_phase := false
		var phase_v = guide.get("current_phase")
		if phase_v != null:
			var ph: int = int(phase_v)
			terminal_phase = ph == GuidanceBoosterScript.Phase.FLIP_MANEUVER or ph == GuidanceBoosterScript.Phase.LANDING_BURN or ph == GuidanceBoosterScript.Phase.TERMINAL_TOUCHDOWN
		var err_v = guide.get("target_error_dist")
		if terminal_phase and err_v != null:
			var err: float = float(err_v)
			if err > 4000.0:
				var sev: String = "red" if err > 15000.0 else "amber"
				return _make_warning("off_course", sev, "OFF COURSE · %.1f km FROM TARGET" % (err / 1000.0), 3)
	var mass: float = float(v.mass) if "mass" in v and float(v.mass) > 0.0 else float(v.dry_mass) + float(v.propellant_mass)
	var thrust: float = float(v.max_thrust) if "max_thrust" in v else 0.0
	if thrust > 0.0 and mass > 0.0 and alt < 5000.0 and vy < 80.0:
		var gravity := 9.80665
		if is_instance_valid(game_manager) and game_manager.has_method("get_selected_planet"):
			var planet: Dictionary = game_manager.get_selected_planet()
			gravity = maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
		var twr: float = thrust / maxf(mass * gravity, 1.0)
		if twr < 1.0:
			var sev2: String = "red" if twr < 0.9 else "amber"
			return _make_warning("low_twr", sev2, "LOW TWR · %.2f" % twr, 4)
	if fuel_ratio < 0.20:
		var pct: float = fuel_ratio * 100.0
		var sev3: String = "red" if pct < 8.0 else "amber"
		return _make_warning("low_fuel", sev3, "LOW FUEL · %.0f%%" % pct, 5)
	return {}

func _update_header() -> void:
	var sig: String = "%s|%s|%s|%s" % [phase_badge(), clock_text(), str(autopilot_on()), warp_label()]
	if sig != str(_sig.get("header", "")):
		_sig["header"] = sig
		text_updates += 1

func _update_telemetry() -> void:
	var d: Dictionary = telemetry()
	var sig: String = "%s|%s|%s|%s|%s" % [d.get("alt_text", ""), d.get("speed_text", ""), d.get("stage_index", 1), d.get("fuel", 1.0), d.get("throttle", 0.0)]
	if sig != str(_sig.get("telemetry", "")):
		_sig["telemetry"] = sig
		text_updates += 1

func _update_recovery_status() -> void:
	var sig: String = "%s|%s" % [str(landing_active()), str(_verdict.get("headline", ""))]
	if sig != str(_sig.get("recovery", "")):
		_sig["recovery"] = sig
		text_updates += 1

func _update_warnings(_delta: float = 0.0) -> void:
	active_warning = _compute_warning()

func _update_hints(delta: float = 0.0) -> void:
	active_hint = ""
	if _rcs_hint_timer > 0.0:
		_rcs_hint_timer = maxf(0.0, _rcs_hint_timer - delta)
		active_hint = "RCS: MOVE translates. FINE uses 20% in Advanced."
	if not is_instance_valid(active_vehicle) or bool(active_vehicle.is_autopilot):
		return
	if not SettingsStore.has_seen_hint("rcs_translation"):
		SettingsStore.mark_hint_seen("rcs_translation")
		_rcs_hint_timer = 6.0
		active_hint = "RCS: MOVE translates. FINE uses 20% in Advanced."
		show_hint("MANUAL FLIGHT", "MOVE translates. FINE uses 20% in Advanced.", 5.0)

# ---------------------------------------------------------------- state for views

func countdown_active() -> bool:
	if not is_instance_valid(game_manager) or game_manager.staging_manager == null:
		return false
	return int(game_manager.staging_manager.current_state) == 1 # MissionState.COUNTDOWN

func countdown_remaining() -> float:
	if not is_instance_valid(game_manager) or game_manager.staging_manager == null:
		return 0.0
	return maxf(0.0, float(game_manager.staging_manager.countdown_timer))

func countdown_held() -> bool:
	if not is_instance_valid(game_manager) or game_manager.staging_manager == null:
		return false
	return bool(game_manager.staging_manager.get("countdown_hold"))

func toggle_countdown_hold() -> void:
	if not is_instance_valid(game_manager) or game_manager.staging_manager == null:
		return
	var sm = game_manager.staging_manager
	sm.set("countdown_hold", not bool(sm.get("countdown_hold")))
	HapticsScript.tap()

func liftoff_flash() -> float:
	return _liftoff_timer

func phase_badge() -> String:
	var raw: String = _phase_raw
	if raw == "" and lbl_flight_phase != null:
		raw = lbl_flight_phase.text
	if raw == "" and orbit_session != null:
		raw = str(orbit_session.phase)
	raw = raw.to_upper()
	if raw.contains("PRE") or raw.contains("COUNTDOWN") or raw == "":
		return "PRE-LAUNCH"
	if raw.contains("DOCK"):
		return "DOCKING"
	if raw.contains("TRANSFER"):
		return "TRANSFER"
	if raw.contains("DESCENT") or raw.contains("ENTRY") or raw.contains("LANDING") or raw.contains("BELLY"):
		return "DESCENT"
	if raw.contains("ORBIT") or raw.contains("COAST") or raw.contains("CIRCULAR"):
		return "ORBIT"
	if raw.contains("ASCENT") or raw.contains("SEPARATED") or raw.contains("IGNITION") or raw.contains("MECO"):
		return "ASCENT"
	return "PRE-LAUNCH"

func clock_text() -> String:
	return "T+" + T.format_clock(maxf(0.0, mission_elapsed))

func context_line() -> String:
	var planet := "EARTH"
	if is_instance_valid(game_manager) and game_manager.has_method("get_selected_mission"):
		var m: Dictionary = game_manager.get_selected_mission()
		planet = str(m.get("planet_id", "earth")).to_upper()
	var badge: String = phase_badge()
	var word: String = "ORBIT" if badge == "ORBIT" else badge
	return "%s · %s · %s" % [planet, word, clock_text()]

func warp_label() -> String:
	var mult: float = 1.0
	if orbit_session != null:
		mult = float(orbit_session.warp_multiplier)
	elif is_instance_valid(game_manager) and "time_warp_multiplier" in game_manager:
		mult = float(game_manager.get("time_warp_multiplier"))
	if mult >= 1000.0:
		return "%dkx" % int(round(mult / 1000.0))
	return "%dx" % int(round(mult))

func autopilot_on() -> bool:
	if is_instance_valid(active_vehicle) and "is_autopilot" in active_vehicle:
		return bool(active_vehicle.is_autopilot)
	return true

func autopilot_mode() -> String:
	var b: String = phase_badge()
	if b == "ORBIT":
		return "Circularize"
	if b == "TRANSFER":
		return "Transfer"
	return "Ascent"

func is_stage_armed() -> bool:
	if not is_instance_valid(game_manager) or game_manager.staging_manager == null:
		return false
	var sm = game_manager.staging_manager
	if int(sm.current_state) != 2: # ASCENT
		return false
	if not is_instance_valid(active_vehicle) or active_vehicle != game_manager.current_stack:
		return false
	return float(active_vehicle.altitude_asl) >= float(sm.staging_altitude) and float(active_vehicle.total_speed) >= float(sm.staging_speed) and bool(active_vehicle.engine_ignited)

func landing_active() -> bool:
	if orbit_session != null and phase_badge() == "ORBIT":
		return false
	if not is_instance_valid(active_vehicle):
		return false
	var b: String = phase_badge()
	if b == "DESCENT":
		return true
	return float(active_vehicle.altitude_asl) < 3000.0 and float(active_vehicle.vertical_speed) < -1.0 and not bool(active_vehicle.is_touchdown) and not countdown_active()

func _booster_for_auto_land():
	if is_instance_valid(booster_vehicle) and booster_vehicle.vehicle_name == "Booster":
		return booster_vehicle
	if is_instance_valid(active_vehicle) and active_vehicle.vehicle_name == "Booster":
		return active_vehicle
	return null

func auto_land_info() -> Dictionary:
	var b = _booster_for_auto_land()
	if b == null:
		return {"available": false, "reason": "Cannot auto-land: no booster is in flight.", "vehicle": null, "distance_m": 0.0, "autopilot": false}
	if bool(b.is_touchdown) or str(b.recovery_result) != "":
		return {"available": false, "reason": "", "vehicle": b, "distance_m": 0.0, "autopilot": bool(b.is_autopilot)}
	var gravity := 9.80665
	if is_instance_valid(game_manager) and game_manager.has_method("get_selected_planet"):
		var planet: Dictionary = game_manager.get_selected_planet()
		gravity = maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
	var design = game_manager.get_rocket_design() if is_instance_valid(game_manager) and game_manager.has_method("get_rocket_design") else null
	var out: Dictionary = AutoLandScript.assess(b, gravity, design)
	out["vehicle"] = b
	out["autopilot"] = bool(b.is_autopilot)
	var target: Vector3 = platform_a_pos
	if "recovery_target" in b and b.recovery_target != Vector3.ZERO:
		target = b.recovery_target
	if b.is_inside_tree():
		var p: Vector3 = b.global_position
		out["distance_m"] = Vector2(p.x - target.x, p.z - target.z).length()
	else:
		out["distance_m"] = 0.0
	return out

func simple_auto_land_action() -> String:
	if not is_simple():
		return ""
	if countdown_active() or bool(_dock_state.get("active", false)):
		return ""
	var b = _booster_for_auto_land()
	if b == null or bool(b.is_touchdown) or str(b.recovery_result) != "":
		return ""
	var info: Dictionary = auto_land_info()
	if not bool(info.get("available", false)):
		return ""
	# Round 31: auto-land is already engaged, so there is no second action.
	if bool(info.get("autopilot", false)):
		return ""
	return "Land Booster"

func simple_status_text() -> String:
	if not is_simple() or countdown_active():
		return ""
	var b = _booster_for_auto_land()
	if b == null or bool(b.is_touchdown) or str(b.recovery_result) != "":
		return ""
	var info: Dictionary = auto_land_info()
	if not bool(info.get("available", false)):
		return str(info.get("reason", ""))
	if not bool(info.get("autopilot", false)) and _auto_land_message != "":
		return _auto_land_message
	return AutoLandScript.status_text(float(info.get("distance_m", 0.0)))

func _stop_booster_auto_land(b) -> void:
	if b == null:
		return
	# A refused or finished auto-land must never leave the booster guidance
	# burning; guidance returns early when the vehicle is not on autopilot.
	if "is_autopilot" in b:
		b.is_autopilot = false
	if b.has_method("set_engine"):
		b.set_engine(false)

func land_booster() -> bool:
	var info: Dictionary = auto_land_info()
	var b = info.get("vehicle", null)
	if b != null and (bool(b.is_touchdown) or str(b.recovery_result) != ""):
		_stop_booster_auto_land(b)
		return false
	if b == null or not bool(info.get("available", false)):
		_auto_land_message = str(info.get("reason", "Cannot auto-land right now.")) if str(info.get("reason", "")) != "" else "Cannot auto-land right now."
		_stop_booster_auto_land(b)
		AudioManager.instance.play_refusal(_auto_land_message)
		show_toast("AUTO-LAND UNAVAILABLE", _auto_land_message, "warning", 3.0)
		return false
	if bool(info.get("autopilot", false)):
		# Duplicate press while engaged: no state change and no second toast.
		return false
	if not is_instance_valid(guidance_booster) and is_instance_valid(game_manager) and game_manager.staging_manager != null:
		guidance_booster = game_manager.staging_manager.guidance_booster
	if not is_instance_valid(guidance_booster):
		_auto_land_message = "Cannot auto-land: booster guidance is not available."
		_stop_booster_auto_land(b)
		AudioManager.instance.play_refusal(_auto_land_message)
		show_toast("AUTO-LAND UNAVAILABLE", _auto_land_message, "warning", 3.0)
		return false
	b.is_autopilot = true
	guidance_booster.vehicle = b
	_auto_land_message = ""
	show_toast("LAND BOOSTER", "Autopilot engaged for powered landing", "success", 2.0)
	return true

func next_action_text() -> String:
	if countdown_active() or bool(_dock_state.get("active", false)):
		return ""
	if is_simple():
		var land_na: String = simple_auto_land_action()
		if land_na != "":
			return land_na
	elif landing_active():
		# Advanced keeps the manual sticks; no chute or auto-land action here.
		return ""
	if is_stage_armed():
		return "NEXT · TAP STAGE"
	if orbit_session != null:
		var b: String = phase_badge()
		if b == "ORBIT" or b == "TRANSFER":
			var apo: float = float(orbit_session.apoapsis_alt())
			var peri: float = float(orbit_session.periapsis_alt())
			var target: float = float(orbit_session.target_altitude)
			if is_finite(apo) and apo < target * 0.98:
				return "NEXT · RAISE APOAPSIS"
			if is_finite(apo) and is_finite(peri) and absf(apo - peri) > maxf(2000.0, target * 0.05):
				return "NEXT · CIRCULARIZE"
			return "NEXT · PLAN MOON TRANSFER"
	return ""

func telemetry() -> Dictionary:
	PerfFlightCounters.add_alloc("hud_update", 9)
	var d := {
		"alt_m": 0.0, "speed_mps": 0.0, "agl_m": 0.0, "vs_mps": 0.0,
		"stage_index": flight_stage_index, "stage_total": flight_stage_total, "stage_name": "STACK",
		"throttle": 0.0, "fuel": 1.0, "dv_mps": 0.0, "twr": 0.0,
		"ap_text": "--", "pe_text": "--", "q_text": "0 kPa", "mass_text": "0 t",
		"thrust_text": "0 kN", "isp_text": "0 s", "prop_text": "0 t", "attitude_text": "0 / 0 deg",
		"node_dv_text": "--", "alt_text": "0 m", "speed_text": "0 m/s", "vs_text": "0 m/s", "twr_text": "0.00",
		"touchdown_speed_mps": booster_touchdown_speed_mps,
		"touchdown_speed_text": "--" if booster_touchdown_speed_mps < 0.0 else "%.1f m/s" % booster_touchdown_speed_mps,
		"rcs_move": false, "rcs_fine": false, "rcs_empty": false, "rcs_fuel_pct": 100,
	}
	if is_instance_valid(active_vehicle):
		var v = active_vehicle
		var alt: float = maxf(0.0, float(v.altitude_asl))
		var spd: float = maxf(0.0, float(v.total_speed))
		var agl: float = maxf(0.0, float(v.ground_clearance))
		var vs: float = float(v.vertical_speed)
		var mass: float = maxf(1.0, float(v.dry_mass) + float(v.propellant_mass))
		var fuel: float = clampf(float(v.propellant_mass) / maxf(1.0, float(v.max_propellant)), 0.0, 1.0)
		var twr: float = float(v.max_thrust) / (mass * 9.80665)
		var dv: float = float(v.specific_impulse) * 9.80665 * log(maxf(1.0001, (float(v.dry_mass) + float(v.propellant_mass)) / maxf(1.0, float(v.dry_mass))))
		var basis: Basis = v.global_transform.basis if v.is_inside_tree() else Basis.IDENTITY
		var pitch: float = rad_to_deg(asin(clampf(basis.z.y, -1.0, 1.0)))
		var roll: float = rad_to_deg(atan2(basis.x.y, basis.y.y))
		d["alt_m"] = alt
		d["speed_mps"] = spd
		d["agl_m"] = agl
		d["vs_mps"] = vs
		d["throttle"] = clampf(float(v.current_throttle), 0.0, 1.0)
		d["fuel"] = fuel
		d["dv_mps"] = dv
		d["twr"] = twr
		d["twr_text"] = "%.2f" % twr
		d["q_text"] = "%d kPa" % int(round(float(v.dynamic_pressure) / 1000.0))
		d["mass_text"] = "%.1f t" % (mass / 1000.0)
		d["thrust_text"] = "%d kN" % int(round(float(v.max_thrust) / 1000.0))
		d["isp_text"] = "%d s" % int(round(float(v.specific_impulse)))
		d["prop_text"] = "%.1f t" % (float(v.propellant_mass) / 1000.0)
		d["attitude_text"] = "%d / %d deg" % [int(round(pitch)), int(round(roll))]
		d["alt_text"] = _fmt_dist(alt)
		d["speed_text"] = _fmt_speed(spd)
		d["vs_text"] = "%+.1f m/s" % vs
		d["stage_name"] = str(v.vehicle_name).to_upper()
		d["rcs_move"] = bool(v.get("rcs_translation_mode"))
		d["rcs_fine"] = bool(v.get("rcs_fine_mode"))
		d["rcs_empty"] = float(v.propellant_mass) <= 0.0
		d["rcs_fuel_pct"] = int(round(clampf(float(v.propellant_mass) / maxf(1.0, float(v.max_propellant)), 0.0, 1.0) * 100.0))
	if orbit_session != null:
		var apo: float = float(orbit_session.apoapsis_alt())
		var peri: float = float(orbit_session.periapsis_alt())
		d["ap_text"] = _fmt_orbit(apo)
		d["pe_text"] = _fmt_orbit(peri)
		var node: Dictionary = orbit_session.node if orbit_session.node is Dictionary else {}
		if not node.is_empty():
			d["node_dv_text"] = "%.1f m/s" % float(node.get("dv_total", 0.0))
	return d

func _fmt_dist(m: float) -> String:
	if m >= 1000.0:
		return "%.1f km" % (m / 1000.0)
	return "%d m" % int(round(m))

func _fmt_speed(v: float) -> String:
	if v >= 100000.0:
		return "%.1f km/s" % (v / 1000.0)
	return "%d m/s" % int(round(v))

func _fmt_orbit(m: float) -> String:
	if not is_finite(m):
		return "ESCAPE"
	if m <= 0.0:
		return "IMPACT"
	if m >= 1000.0:
		return "%.1f km" % (m / 1000.0)
	return "%d m" % int(round(m))

func dock_state() -> Dictionary:
	return _dock_state

func verdict_visible() -> bool:
	return _verdict_timer > 0.0

func landing_verdict() -> Dictionary:
	return _verdict

func current_toast() -> Dictionary:
	if _toast_current.is_empty():
		return {}
	var out: Dictionary = _toast_current.duplicate()
	var elapsed: float = _toast_elapsed
	var dur: float = maxf(0.1, _toast_duration)
	var a: float = 1.0
	if elapsed < TOAST_FADE:
		a = elapsed / TOAST_FADE
	elif elapsed > dur - TOAST_FADE:
		a = maxf(0.0, (dur - elapsed) / TOAST_FADE)
	out["alpha"] = clampf(a, 0.0, 1.0)
	out["offset"] = (1.0 - clampf(a, 0.0, 1.0)) * 4.0
	return out

func hide_pause() -> bool:
	return false

# ---------------------------------------------------------------- toasts

func show_notification(text: String, duration: float = 0.0) -> void:
	var msg: String = str(text).strip_edges()
	if msg == "":
		return
	if lbl_banner != null:
		lbl_banner.text = msg
	var low: String = msg.to_lower()
	var sev := "info"
	if low.contains("fail") or low.contains("crash") or low.contains("lost") or low.contains("out of fuel"):
		sev = "danger"
	elif low.contains("locked") or low.contains("not available") or low.contains("needs") or low.contains("warning"):
		sev = "warning"
	elif low.contains("liftoff") or low.contains("separat") or low.contains("landed") or low.contains("orbit") or low.contains("success") or low.contains("complete") or low.contains("confirmed"):
		sev = "success"
	var title: String = msg
	var detail: String = ""
	if msg.contains(" · "):
		var parts: PackedStringArray = msg.split(" · ", true, 1)
		title = parts[0]
		detail = parts[1]
	var dur: float = duration if duration > 0.0 else (4.0 if sev in ["warning", "danger"] else (2.5 if sev == "success" else 3.0))
	show_toast(title, detail, sev, dur)

func show_toast(title: String, detail: String = "", severity: String = "info", duration: float = 0.0) -> void:
	var sev: String = severity
	var dur: float = duration if duration > 0.0 else (4.0 if sev in ["warning", "danger"] else (2.5 if sev == "success" else 3.0))
	var item := {"title": str(title), "detail": str(detail), "severity": sev, "duration": dur}
	if sev in ["warning", "danger"]:
		var at: int = 0
		while at < _toast_queue.size() and str(_toast_queue[at].get("severity", "")) in ["warning", "danger"]:
			at += 1
		_toast_queue.insert(at, item)
	else:
		_toast_queue.append(item)
	while _toast_queue.size() > TOAST_MAX_QUEUE:
		_toast_queue.pop_back()

## First-use hints go ahead of queued notices so a full queue cannot drop them.
func show_hint(title: String, detail: String, duration: float = 5.0) -> void:
	var item := {"title": title, "detail": detail, "severity": "info", "duration": duration}
	if _toast_current.is_empty():
		_toast_current = item
		_toast_elapsed = 0.0
		_toast_duration = duration
	else:
		_toast_queue.push_front(item)
		while _toast_queue.size() > TOAST_MAX_QUEUE:
			_toast_queue.pop_back()

func _process_toasts(delta: float) -> void:
	if _toast_current.is_empty():
		if not _toast_queue.is_empty():
			_toast_current = _toast_queue.pop_front()
			_toast_elapsed = 0.0
			_toast_duration = float(_toast_current.get("duration", 3.0))
		return
	_toast_elapsed += delta
	if _toast_elapsed >= _toast_duration:
		_toast_current = {}
		_toast_elapsed = 0.0
		_toast_duration = 0.0

# ---------------------------------------------------------------- actions

func on_hud_action(id: String, _hit: Dictionary = {}) -> void:
	HapticsScript.tap()
	match id:
		"auto":
			autopilot_popover_open = not autopilot_popover_open
			data_drawer_open = false
		"ap_close":
			autopilot_popover_open = false
		"ap_manual":
			if is_instance_valid(active_vehicle) and "is_autopilot" in active_vehicle:
				active_vehicle.is_autopilot = false
			autopilot_popover_open = false
			show_toast("MANUAL CONTROL", "Autopilot off", "info", 2.0)
		"warp":
			if is_instance_valid(game_manager) and game_manager.has_method("cycle_time_warp"):
				game_manager.cycle_time_warp()
		"pause":
			if is_instance_valid(game_manager) and game_manager.has_method("toggle_pause"):
				game_manager.toggle_pause()
		"hold":
			toggle_countdown_hold()
		"stage":
			if is_instance_valid(game_manager) and game_manager.has_method("request_stage"):
				game_manager.request_stage()
		"next_action":
			_do_next_action()
		"map":
			if is_instance_valid(game_manager) and game_manager.has_method("toggle_orbit_map"):
				game_manager.toggle_orbit_map()
			else:
				toggle_orbit_map()
		"cam":
			if is_instance_valid(game_manager) and game_manager.camera_controller != null:
				game_manager.camera_controller.cycle_camera_mode()
				camera_mode_text = game_manager.camera_controller.get_mode_name()
		"data":
			data_drawer_open = not data_drawer_open
			autopilot_popover_open = false
		"dock":
			if not bool(_dock_state.get("all_green", false)):
				show_toast("DOCKING HELD", str(_dock_state.get("reason", "WAIT")), "warning", 2.0)
			elif is_instance_valid(game_manager) and game_manager.has_method("request_dock"):
				game_manager.request_dock()
			else:
				show_toast("DOCKED", "Ports latched", "success", 2.5)
	flight_hud.queue_redraw()

func _do_next_action() -> void:
	var na: String = next_action_text()
	if na == "Land Booster":
		land_booster()
		return
	if na.contains("STAGE"):
		if is_instance_valid(game_manager) and game_manager.has_method("request_stage"):
			game_manager.request_stage()
	elif na.contains("APOAPSIS") or na.contains("CIRCULARIZE") or na.contains("TRANSFER"):
		if is_instance_valid(game_manager) and game_manager.has_method("toggle_orbit_map"):
			game_manager.toggle_orbit_map()
		else:
			toggle_orbit_map()
	else:
		if is_instance_valid(game_manager) and game_manager.has_method("toggle_orbit_map"):
			game_manager.toggle_orbit_map()

func set_throttle_ratio(ratio: float) -> void:
	if not is_instance_valid(active_vehicle):
		return
	var r: float = clampf(ratio, 0.0, 1.0)
	if r <= 0.02:
		active_vehicle.set_engine(false, 0.0)
	else:
		active_vehicle.set_engine(true, maxf(0.03, r))

# ---------------------------------------------------------------- map / pause

func toggle_orbit_map() -> bool:
	if _map_open:
		close_orbit_map()
		return false
	_map_open = true
	autopilot_popover_open = false
	data_drawer_open = false
	if orbit_map != null and orbit_map.has_method("open_map"):
		orbit_map.open_map()
	if map_layer != null:
		map_layer.visible = true
	if hud_layer != null:
		hud_layer.visible = false
	if touch_controls != null:
		touch_controls.visible = false
	_map_pulse = 0.4
	return true

func close_orbit_map() -> void:
	_map_open = false
	if orbit_map != null and orbit_map.has_method("close_map"):
		orbit_map.close_map()
	if map_layer != null:
		map_layer.visible = false
	if hud_layer != null and not _paused_seen:
		hud_layer.visible = true
	if touch_controls != null:
		touch_controls.visible = true

func is_orbit_map_open() -> bool:
	return _map_open

func set_paused(paused: bool) -> void:
	_paused_seen = paused
	if pause_layer != null:
		pause_layer.visible = paused
	if pause_sheet != null:
		pause_sheet.apply_layout(size if size.x >= 100.0 else Vector2(844, 390))
	if paused:
		autopilot_popover_open = false
		data_drawer_open = false
		if hud_layer != null:
			hud_layer.visible = false
		if map_layer != null:
			map_layer.visible = false
	else:
		if map_layer != null:
			map_layer.visible = _map_open
		if hud_layer != null:
			hud_layer.visible = not _map_open
	if flight_hud != null:
		flight_hud.queue_redraw()

func hide_for_results() -> void:
	close_orbit_map()
	_paused_seen = false
	if pause_layer != null:
		pause_layer.visible = false
	if hud_layer != null:
		hud_layer.visible = false
	if map_layer != null:
		map_layer.visible = false
	visible = false

func get_map_bounds() -> Rect2:
	return Rect2(0, 0, 0, 0)

func get_round14_hud():
	return flight_hud

func apply_tier(_tier: int) -> void:
	pass

# ---------------------------------------------------------------- frame update

func _process(delta: float) -> void:
	var _pf_t0 := PerfFlightCounters.start()
	if not visible:
		PerfFlightCounters.add_usec("hud_update", _pf_t0)
		return
	if is_instance_valid(game_manager):
		if game_manager.staging_manager != null:
			mission_elapsed = float(game_manager.staging_manager.mission_elapsed_time)
			var sm = game_manager.staging_manager
			if int(sm.current_state) == 1:
				_was_countdown = true
			elif _was_countdown and int(sm.current_state) == 2:
				_was_countdown = false
				_liftoff_timer = 1.2
				show_toast("LIFTOFF", "", "success", 2.0)
			if int(sm.current_state) >= 3 and not _was_separated:
				_was_separated = true
				flight_stage_index = maxi(2, flight_stage_index)
				show_toast("STAGE 1 SEPARATED", "STAGE 2 IGNITION", "success", 2.5)
		var paused_now: bool = bool(game_manager.get("is_paused"))
		if paused_now != _paused_seen:
			set_paused(paused_now)
		if bool(game_manager.get("results_active")):
			if visible:
				hide_for_results()
			PerfFlightCounters.add_usec("hud_update", _pf_t0)
			return
	_liftoff_timer = maxf(0.0, _liftoff_timer - delta)
	_map_pulse = maxf(0.0, _map_pulse - delta)
	# Round 29: log the booster touchdown speed for the Advanced data drawer.
	if is_instance_valid(booster_vehicle):
		var bid: int = booster_vehicle.get_instance_id()
		if bid != _booster_touchdown_id:
			_booster_touchdown_id = bid
			_booster_touchdown_logged = false
			booster_touchdown_speed_mps = -1.0
		if bool(booster_vehicle.is_touchdown) and not _booster_touchdown_logged:
			_booster_touchdown_logged = true
			var tdv: Vector3 = booster_vehicle.touchdown_velocity
			var tspd: float = tdv.length()
			if tspd <= 0.0:
				tspd = absf(float(booster_vehicle.vertical_speed))
			booster_touchdown_speed_mps = tspd
			show_toast("BOOSTER TOUCHDOWN", "%.1f m/s" % tspd, "success", 2.5)
	_process_toasts(delta)
	_update_warnings(delta)
	_update_hints(delta)
	# Landing verdict on first contact.
	if is_instance_valid(active_vehicle):
		var v = active_vehicle
		if bool(v.is_touchdown) and not _touchdown_seen:
			_touchdown_seen = true
			var spd: float = (v.touchdown_velocity as Vector3).length()
			if spd <= 0.0:
				spd = absf(float(v.vertical_speed))
			var tilt: float = 0.0
			if v.is_inside_tree():
				tilt = rad_to_deg(acos(clampf((v.global_transform.basis.y).normalized().dot(Vector3.UP), -1.0, 1.0)))
			var good: bool = spd < 5.0
			_verdict = {
				"headline": "SOFT LANDING" if good else "HARD LANDING",
				"detail": "%.1f m/s · %.0f deg tilt" % [spd, tilt],
				"score": clampf(1.0 - spd / 12.0, 0.05, 1.0),
				"good": good,
			}
			_verdict_timer = 4.0
		elif not bool(v.is_touchdown):
			_touchdown_seen = false
	if _verdict_timer > 0.0:
		_verdict_timer = maxf(0.0, _verdict_timer - delta)
	# Orbit reached: pulse MAP once.
	var badge: String = phase_badge()
	if badge == "ORBIT" and _last_phase_badge != "ORBIT" and not _map_pulse_done:
		_map_pulse_done = true
		_map_pulse = 0.6
	_last_phase_badge = badge
	# Redraw at 12.5 Hz (Round 23: was 20 Hz); text writes only on signature change.
	_redraw_accum += delta
	if _redraw_accum >= HUD_REDRAW_INTERVAL_S:
		_redraw_accum = 0.0
		var td: Dictionary = telemetry()
		var sig := "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [phase_badge(), clock_text(), str(td.get("alt_text", "")), str(td.get("speed_text", "")), str(autopilot_popover_open), str(data_drawer_open), str(_toast_current.get("title", "")), str(td.get("rcs_move", false)), str(td.get("rcs_fine", false)), str(td.get("rcs_fuel_pct", 100))]
		if sig != str(_sig.get("frame", "")):
			_sig["frame"] = sig
			text_updates += 1
		if flight_hud != null:
			flight_hud.queue_redraw()
		if toast_view != null:
			toast_view.queue_redraw()
		if pause_layer.visible and pause_sheet != null:
			pause_sheet.queue_redraw()
	PerfFlightCounters.add_usec("hud_update", _pf_t0)
