class_name HUDController
extends Control

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const GuidanceShipScript = preload("res://scripts/guidance_ship.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")

# Telemetry Labels
@onready var lbl_vehicle_name: Label = $TopBar/HBox/LblVehicle
@onready var lbl_flight_phase: Label = $TopBar/HBox/LblPhase
@onready var lbl_mission_time: Label = $TopBar/HBox/LblTime
@onready var lbl_control_mode: Label = $TopBar/HBox/LblControlMode
@onready var lbl_camera_mode: Label = $TopBar/HBox/LblCamMode

@onready var lbl_alt: Label = $TelemetryPanel/VBox/LblAlt
@onready var lbl_clearance: Label = $TelemetryPanel/VBox/LblClearance
@onready var lbl_v_speed: Label = $TelemetryPanel/VBox/LblVSpeed
@onready var lbl_h_speed: Label = $TelemetryPanel/VBox/LblHSpeed
@onready var lbl_total_speed: Label = $TelemetryPanel/VBox/LblTotalSpeed
@onready var lbl_q_pressure: Label = $TelemetryPanel/VBox/LblQ
@onready var bar_throttle: ProgressBar = $TelemetryPanel/VBox/ThrottleBar
@onready var bar_fuel: ProgressBar = $TelemetryPanel/VBox/FuelBar
@onready var lbl_fuel: Label = $TelemetryPanel/VBox/LblFuel

# Dual Recovery Panel
@onready var lbl_booster_phase: Label = $RecoveryPanel/VBox/BoosterBox/LblBPhase
@onready var lbl_booster_dist: Label = $RecoveryPanel/VBox/BoosterBox/LblBDist
@onready var lbl_booster_status: Label = $RecoveryPanel/VBox/BoosterBox/LblBStatus

@onready var lbl_ship_phase: Label = $RecoveryPanel/VBox/ShipBox/LblSPhase
@onready var lbl_ship_dist: Label = $RecoveryPanel/VBox/ShipBox/LblSDist
@onready var lbl_ship_status: Label = $RecoveryPanel/VBox/ShipBox/LblSStatus

# Notification Banner
@onready var banner_panel: PanelContainer = $NotificationBanner
@onready var lbl_banner: Label = $NotificationBanner/LblNotification

# Navball and Radar Mini-map
@onready var navball_control: Control = $NavballContainer/Navball
@onready var map_control: Control = $MapContainer/RadarMap

var banner_timer: float = 0.0
var _banner_alpha: float = 0.0

# Vehicle & System references
var active_vehicle: FlightControllerScript = null
var booster_vehicle: FlightControllerScript = null
var ship_vehicle: FlightControllerScript = null
var guidance_booster: GuidanceBoosterScript = null
var guidance_ship: GuidanceShipScript = null

var platform_a_pos := Vector3(900.0, 2.0, 60.0)
var platform_b_pos := Vector3(3500.0, 2.0, -60.0)
var mission_elapsed: float = 0.0
var camera_mode_text: String = "CHASE"
var touch_controls = null

# Caching: labels/bars are written only when their value changes.
var text_updates: int = 0
var _navball_sig: Array = []
var _map_sig: Array = []

func _ready() -> void:
	_add_controls()
	_add_touch_controls()
	lbl_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if banner_panel:
		banner_panel.modulate.a = 0.0
	if navball_control:
		navball_control.draw.connect(_on_navball_draw)
	if map_control:
		map_control.draw.connect(_on_map_draw)

func show_notification(text: String, duration: float = 4.0) -> void:
	if lbl_banner and banner_panel:
		_set_text(lbl_banner, text)
		_set_banner_alpha(1.0)
		banner_timer = duration

func _set_banner_alpha(alpha: float) -> void:
	if not banner_panel:
		return
	if not is_equal_approx(_banner_alpha, alpha):
		_banner_alpha = alpha
		banner_panel.modulate.a = alpha

func _set_text(label: Label, text: String) -> void:
	if label == null:
		return
	if label.text != text:
		label.text = text
		text_updates += 1

func _set_modulate(item: CanvasItem, color: Color) -> void:
	if item == null:
		return
	if item.modulate != color:
		item.modulate = color

func _set_bar(bar: ProgressBar, value: float, tooltip: String) -> void:
	if bar == null:
		return
	if not is_equal_approx(bar.value, value):
		bar.value = value
	if bar.tooltip_text != tooltip:
		bar.tooltip_text = tooltip

func _process(delta: float) -> void:
	if not visible:
		return
	# Toast banner fade
	if banner_timer > 0.0:
		banner_timer -= delta
		if banner_timer <= 0.8:
			_set_banner_alpha(clampf(banner_timer / 0.8, 0.0, 1.0))
		else:
			_set_banner_alpha(1.0)
	elif _banner_alpha != 0.0:
		_set_banner_alpha(0.0)

	_update_header()
	_update_telemetry()
	_update_recovery_status()
	_update_draws()

func _update_draws() -> void:
	if navball_control:
		var nsig := _navball_signature()
		if nsig != _navball_sig:
			_navball_sig = nsig
			navball_control.queue_redraw()
	if map_control:
		var msig := _map_signature()
		if msig != _map_sig:
			_map_sig = msig
			map_control.queue_redraw()

func _navball_signature() -> Array:
	if active_vehicle and is_instance_valid(active_vehicle):
		var b := active_vehicle.global_transform.basis
		return [active_vehicle.get_instance_id(), b.x, b.y, b.z, navball_control.size]
	return [0, navball_control.size]

func _map_signature() -> Array:
	var sig: Array = [platform_a_pos, platform_b_pos, map_control.size]
	for v in [booster_vehicle, ship_vehicle, active_vehicle]:
		if v and is_instance_valid(v):
			sig.append(v.get_instance_id())
			sig.append(v.global_position)
			sig.append(v.linear_velocity)
		else:
			sig.append(0)
	return sig

func _update_header() -> void:
	# Mission time formatted T+MM:SS
	var mins := int(mission_elapsed / 60.0)
	var secs := int(mission_elapsed) % 60
	_set_text(lbl_mission_time, "T+%02d:%02d" % [mins, secs])
	_set_text(lbl_camera_mode, "CAM: %s" % camera_mode_text)

	if active_vehicle and is_instance_valid(active_vehicle):
		_set_text(lbl_vehicle_name, "TRACKING: %s" % active_vehicle.vehicle_name.to_upper())
		_set_text(lbl_control_mode, "AUTOPILOT: ON" if active_vehicle.is_autopilot else "MANUAL [G]")
		_set_modulate(lbl_control_mode, Color(0.2, 0.9, 0.4) if active_vehicle.is_autopilot else Color(1.0, 0.7, 0.2))
	else:
		_set_text(lbl_vehicle_name, "NO VEHICLE")

func _update_telemetry() -> void:
	if not active_vehicle or not is_instance_valid(active_vehicle):
		return

	var alt := active_vehicle.altitude_asl
	if alt > 1000.0:
		_set_text(lbl_alt, "ALT: %.2f km" % (alt / 1000.0))
	else:
		_set_text(lbl_alt, "ALT: %.0f m" % alt)

	_set_text(lbl_clearance, "CLEARANCE: %.1f m" % active_vehicle.ground_clearance)

	var vy := active_vehicle.vertical_speed
	_set_text(lbl_v_speed, "VERT V: %+.1f m/s" % vy)
	if vy < -10.0:
		_set_modulate(lbl_v_speed, Color(1.0, 0.35, 0.35))
	elif vy < -4.5:
		_set_modulate(lbl_v_speed, Color(1.0, 0.85, 0.35))
	else:
		_set_modulate(lbl_v_speed, Color(0.35, 1.0, 0.45))

	_set_text(lbl_h_speed, "HORIZ V: %.1f m/s" % active_vehicle.horizontal_speed)
	_set_text(lbl_total_speed, "SPEED: %.1f m/s (Mach %.2f)" % [active_vehicle.total_speed, active_vehicle.total_speed / 340.0])
	_set_text(lbl_q_pressure, "Q: %.1f kPa" % (active_vehicle.dynamic_pressure / 1000.0))

	_set_bar(bar_throttle, active_vehicle.current_throttle * 100.0, "Throttle: %.0f%%" % (active_vehicle.current_throttle * 100.0))

	var fuel_pct := active_vehicle.get_fuel_ratio() * 100.0
	_set_bar(bar_fuel, fuel_pct, "")
	_set_text(lbl_fuel, "FUEL: %.0f kg (%.1f%%)" % [active_vehicle.propellant_mass, fuel_pct])
	if fuel_pct < 15.0:
		_set_modulate(bar_fuel, Color(1.0, 0.2, 0.2))
	elif fuel_pct < 30.0:
		_set_modulate(bar_fuel, Color(1.0, 0.8, 0.2))
	else:
		_set_modulate(bar_fuel, Color(0.2, 0.8, 1.0))

func _update_recovery_status() -> void:
	_set_modulate(lbl_booster_status, Color.WHITE)
	_set_modulate(lbl_ship_status, Color.WHITE)
	# Booster
	if guidance_booster and is_instance_valid(guidance_booster):
		_set_text(lbl_booster_phase, "Phase: %s" % guidance_booster.get_phase_name())
		var booster_reserve_t := booster_vehicle.propellant_mass / 1000.0 if is_instance_valid(booster_vehicle) else 0.0
		_set_text(lbl_booster_dist, "Error: %.0f m | reserve %.0f t" % [guidance_booster.target_error_dist, booster_reserve_t])
		_set_text(lbl_booster_status, "Status: %s" % guidance_booster.landing_result_text)
		if guidance_booster.landing_result_text == "LANDED_SUCCESS":
			_set_modulate(lbl_booster_status, Color(0.2, 1.0, 0.4))
		elif guidance_booster.current_phase == guidance_booster.Phase.LANDING_FAILED:
			_set_modulate(lbl_booster_status, Color(1.0, 0.2, 0.2))
	else:
		_set_text(lbl_booster_phase, "Phase: STACK ASCENT")
		_set_text(lbl_booster_dist, "Target: Platform A")
		_set_text(lbl_booster_status, "Status: ATTACHED")

	# Ship
	if guidance_ship and is_instance_valid(guidance_ship):
		_set_text(lbl_ship_phase, "Phase: %s" % guidance_ship.get_phase_name())
		var ship_reserve_t := ship_vehicle.propellant_mass / 1000.0 if is_instance_valid(ship_vehicle) else 0.0
		_set_text(lbl_ship_dist, "Error: %.0f m | reserve %.0f t" % [guidance_ship.target_error_dist, ship_reserve_t])
		_set_text(lbl_ship_status, "Status: %s" % guidance_ship.landing_result_text)
		if guidance_ship.landing_result_text == "LANDED_SUCCESS":
			_set_modulate(lbl_ship_status, Color(0.2, 1.0, 0.4))
		elif guidance_ship.current_phase == guidance_ship.Phase.LANDING_FAILED:
			_set_modulate(lbl_ship_status, Color(1.0, 0.2, 0.2))
	else:
		_set_text(lbl_ship_phase, "Phase: STACK ASCENT")
		_set_text(lbl_ship_dist, "Target: Platform B")
		_set_text(lbl_ship_status, "Status: ATTACHED")

# ----------------- Custom 2D Canvas Drawing -----------------

func _on_navball_draw() -> void:
	if not active_vehicle or not is_instance_valid(active_vehicle):
		return

	var rect_size := navball_control.size
	var center := rect_size * 0.5
	var radius := minf(center.x, center.y) - 4.0

	# Background sphere circle
	navball_control.draw_circle(center, radius, Color(0.12, 0.14, 0.18, 0.85))

	# Compute pitch & roll
	var basis := active_vehicle.global_transform.basis
	var up := basis.y.normalized()
	var pitch_deg := rad_to_deg(asin(clampf(up.y, -1.0, 1.0)))

	# Pitch horizon offset
	var pitch_pixel_offset := clampf((pitch_deg / 90.0) * radius, -radius, radius)

	# Draw artificial horizon dividing sky and ground
	var p1 := Vector2(center.x - radius, center.y + pitch_pixel_offset)
	var p2 := Vector2(center.x + radius, center.y + pitch_pixel_offset)
	navball_control.draw_line(p1, p2, Color(0.3, 0.7, 1.0), 2.0)

	# Crosshair aircraft reticle in center
	navball_control.draw_line(Vector2(center.x - 12, center.y), Vector2(center.x + 12, center.y), Color.YELLOW, 2.0)
	navball_control.draw_line(Vector2(center.x, center.y - 12), Vector2(center.x, center.y + 12), Color.YELLOW, 2.0)
	navball_control.draw_arc(center, radius, 0.0, TAU, 32, Color(0.6, 0.7, 0.8), 2.0)

## World-space X/Z bounds (Rect2.position = min X/Z, size = span) that cover the
## pad, both platforms and every active vehicle with a margin. Platforms can be
## far downrange, so the minimap scales to fit them.
func get_map_bounds() -> Rect2:
	var min_x := 0.0
	var max_x := 0.0
	var min_z := 0.0
	var max_z := 0.0
	var points: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(platform_a_pos.x, platform_a_pos.z),
		Vector2(platform_b_pos.x, platform_b_pos.z),
	]
	for v in [booster_vehicle, ship_vehicle, active_vehicle]:
		if v and is_instance_valid(v):
			points.append(Vector2(v.global_position.x, v.global_position.z))
	for p in points:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.y)
		max_z = maxf(max_z, p.y)
	var cx := (min_x + max_x) * 0.5
	var cz := (min_z + max_z) * 0.5
	var half := maxf(maxf(max_x - min_x, max_z - min_z) * 0.5, 500.0) * 1.12
	return Rect2(cx - half, cz - half, half * 2.0, half * 2.0)

func _on_map_draw() -> void:
	var rect_size := map_control.size
	var bg_rect := Rect2(Vector2.ZERO, rect_size)
	# Radar background
	map_control.draw_rect(bg_rect, Color(0.05, 0.08, 0.12, 0.88))
	map_control.draw_rect(bg_rect, Color(0.2, 0.4, 0.6), false, 1.5)

	var bounds := get_map_bounds()
	var map_min_x := bounds.position.x
	var map_max_x := bounds.end.x
	var map_min_z := bounds.position.y
	var map_max_z := bounds.end.y
	var px_per_m := (rect_size.x - 20.0) / maxf(bounds.size.x, 1.0)

	var to_screen := func(world_x: float, world_z: float) -> Vector2:
		var tx: float = (world_x - map_min_x) / (map_max_x - map_min_x)
		var tz: float = (world_z - map_min_z) / (map_max_z - map_min_z)
		return Vector2(
			lerpf(10.0, rect_size.x - 10.0, tx),
			lerpf(rect_size.y - 10.0, 10.0, tz)
		)

	# Draw Coastline
	var coast_p1: Vector2 = to_screen.call(0.0, map_min_z)
	var coast_p2: Vector2 = to_screen.call(0.0, map_max_z)
	map_control.draw_line(coast_p1, coast_p2, Color(0.4, 0.6, 0.3, 0.6), 2.0)

	# Draw Launch Site
	var pad_screen: Vector2 = to_screen.call(0.0, 0.0)
	map_control.draw_circle(pad_screen, 4.0, Color.WHITE)

	# Draw Platform A
	var plat_a_screen: Vector2 = to_screen.call(platform_a_pos.x, platform_a_pos.z)
	map_control.draw_circle(plat_a_screen, 5.0, Color(0.2, 0.8, 1.0))
	map_control.draw_string(ThemeDB.fallback_font, plat_a_screen + Vector2(-15, -8), "Plat A", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color(0.2, 0.8, 1.0))

	# Draw Platform B
	var plat_b_screen: Vector2 = to_screen.call(platform_b_pos.x, platform_b_pos.z)
	map_control.draw_circle(plat_b_screen, 5.0, Color(1.0, 0.6, 0.2))
	map_control.draw_string(ThemeDB.fallback_font, plat_b_screen + Vector2(-15, -8), "Plat B", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color(1.0, 0.6, 0.2))

	# Draw Booster if active
	if booster_vehicle and is_instance_valid(booster_vehicle):
		var b_screen: Vector2 = to_screen.call(booster_vehicle.global_position.x, booster_vehicle.global_position.z)
		map_control.draw_circle(b_screen, 4.0, Color(0.3, 1.0, 0.3))
		var b_vel := Vector2(booster_vehicle.linear_velocity.x, -booster_vehicle.linear_velocity.z) * px_per_m * 6.0
		if b_vel.length() > 28.0:
			b_vel = b_vel.normalized() * 28.0
		map_control.draw_line(b_screen, b_screen + b_vel, Color(0.3, 1.0, 0.3), 1.5)

	# Draw Ship if active
	if ship_vehicle and is_instance_valid(ship_vehicle):
		var s_screen: Vector2 = to_screen.call(ship_vehicle.global_position.x, ship_vehicle.global_position.z)
		map_control.draw_circle(s_screen, 4.0, Color(1.0, 0.9, 0.2))
		var s_vel := Vector2(ship_vehicle.linear_velocity.x, -ship_vehicle.linear_velocity.z) * px_per_m * 6.0
		if s_vel.length() > 28.0:
			s_vel = s_vel.normalized() * 28.0
		map_control.draw_line(s_screen, s_screen + s_vel, Color(1.0, 0.9, 0.2), 1.5)

	# Draw Stack if pre-staging
	if active_vehicle and is_instance_valid(active_vehicle) and active_vehicle.vehicle_name == "Stack":
		var st_screen: Vector2 = to_screen.call(active_vehicle.global_position.x, active_vehicle.global_position.z)
		map_control.draw_circle(st_screen, 4.5, Color.WHITE)

func _add_controls() -> void:
	preload("res://scripts/interface_style.gd").apply(self)
	var buttons := HBoxContainer.new()
	buttons.position = Vector2(16, 650)
	add_child(buttons)
	var controls := Button.new()
	controls.text = "Controls"
	controls.pressed.connect(func(): get_node("../Menu").show_controls(true))
	buttons.add_child(controls)
	var collapse := Button.new()
	collapse.text = "Telemetry ▾"
	collapse.pressed.connect(func(): $TelemetryPanel.visible = not $TelemetryPanel.visible)
	buttons.add_child(collapse)
	var objectives := Label.new()
	objectives.name = "Objectives"
	objectives.position = Vector2(16, 600)
	objectives.text = "OBJECTIVE / Recover both stages\nV switch vehicle · C camera · Esc pause"
	add_child(objectives)

func _add_touch_controls() -> void:
	touch_controls = TouchControlsScript.new()
	touch_controls.name = "TouchControls"
	add_child(touch_controls)
	var game_manager := get_node_or_null("../../GameManager")
	if touch_controls.has_method("setup"):
		touch_controls.setup(game_manager)
	# Keep the objective caption to one short line when the touch pad is shown,
	# so it stays clear of the steering buttons in the lower-left corner.
	if TouchControlsScript.is_touch_device() or bool(touch_controls.get("force_visible")):
		var objectives := get_node_or_null("Objectives")
		if objectives is Label:
			(objectives as Label).text = "OBJECTIVE / Recover both stages"
