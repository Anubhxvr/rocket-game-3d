class_name HUDController
extends Control

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const GuidanceBoosterScript = preload("res://scripts/guidance_booster.gd")
const GuidanceShipScript = preload("res://scripts/guidance_ship.gd")
const Instruments = preload("res://scripts/flight_instruments.gd")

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
@onready var lbl_performance: Label = $TelemetryPanel/VBox/LblPerformance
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
var advanced_telemetry := false
var engine_panel: PanelContainer
var launch_button: Button
var separation_button: Button
var guidance_label: Label
var orbit_button: Button

func _ready() -> void:
	_add_controls()
	lbl_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if banner_panel:
		banner_panel.modulate.a = 0.0
	if navball_control:
		navball_control.draw.connect(_on_navball_draw)
	if map_control:
		map_control.draw.connect(_on_map_draw)

func show_notification(text: String, duration: float = 4.0) -> void:
	if lbl_banner and banner_panel:
		lbl_banner.text = text
		banner_panel.modulate.a = 1.0
		banner_timer = duration

func _process(delta: float) -> void:
	# Toast banner fade
	if banner_timer > 0.0:
		banner_timer -= delta
		if banner_timer <= 0.8:
			banner_panel.modulate.a = banner_timer / 0.8
		else:
			banner_panel.modulate.a = 1.0
	else:
		banner_panel.modulate.a = 0.0

	_update_header()
	_update_telemetry()
	_update_recovery_status()
	_update_flight_actions()

	if navball_control:
		navball_control.queue_redraw()
	if map_control:
		map_control.queue_redraw()

func _update_header() -> void:
	# Mission time formatted T+MM:SS
	var mins := int(mission_elapsed) / 60
	var secs := int(mission_elapsed) % 60
	lbl_mission_time.text = "T+%02d:%02d" % [mins, secs]
	lbl_camera_mode.text = "CAM: %s" % camera_mode_text

	if active_vehicle and is_instance_valid(active_vehicle):
		lbl_vehicle_name.text = "TRACKING: %s" % active_vehicle.vehicle_name.to_upper()
		lbl_control_mode.text = "AUTOPILOT: ON" if active_vehicle.is_autopilot else "MANUAL [G]"
		lbl_control_mode.modulate = Color(0.2, 0.9, 0.4) if active_vehicle.is_autopilot else Color(1.0, 0.7, 0.2)
	else:
		lbl_vehicle_name.text = "NO VEHICLE"

func _update_telemetry() -> void:
	if not active_vehicle or not is_instance_valid(active_vehicle):
		return

	var alt := active_vehicle.altitude_asl
	if alt > 1000.0:
		lbl_alt.text = "ALT: %.2f km" % (alt / 1000.0)
	else:
		lbl_alt.text = "ALT: %.0f m" % alt

	lbl_clearance.text = "RADAR: %.1f m" % active_vehicle.ground_clearance

	var vy := active_vehicle.vertical_speed
	lbl_v_speed.text = "VERT V: %+.1f m/s" % vy
	if vy < -10.0:
		lbl_v_speed.modulate = Color(1.0, 0.35, 0.35)
	elif vy < -4.5:
		lbl_v_speed.modulate = Color(1.0, 0.85, 0.35)
	else:
		lbl_v_speed.modulate = Color(0.35, 1.0, 0.45)

	lbl_h_speed.text = "HORIZ V: %.1f m/s" % active_vehicle.horizontal_speed
	lbl_total_speed.text = "SPEED: %.0f m/s | M %.2f" % [active_vehicle.total_speed, active_vehicle.mach_number] if advanced_telemetry else "SPEED: %.0f m/s" % active_vehicle.total_speed
	lbl_total_speed.tooltip_text = "Mach uses local dry-air temperature; indicative only above 86 km."
	var layer := "SPACE" if alt >= 100000 else ("MESOSPHERE" if alt >= 50000 else ("STRATOSPHERE" if alt >= 12000 else "TROPOSPHERE"))
	lbl_q_pressure.text = "%s\nQ %.1f | peak %.1f kPa\nSkin %.0f K" % [layer, active_vehicle.dynamic_pressure / 1000.0, active_vehicle.peak_dynamic_pressure / 1000.0, active_vehicle.surface_temperature]
	lbl_q_pressure.modulate = Color(1.0, 0.75, 0.35) if active_vehicle.dynamic_pressure > 30000 else Color.WHITE
	var tanks := active_vehicle.fuel_inventory()
	var usable_fuel: float = tanks.methane + tanks.oxygen
	var delta_v := Instruments.ideal_delta_v(active_vehicle.dry_mass + active_vehicle.propellant_mass, usable_fuel, active_vehicle.specific_impulse)
	var twr := Instruments.thrust_to_weight(active_vehicle.available_thrust() * active_vehicle.current_throttle if active_vehicle.engine_ignited else 0.0, active_vehicle.mass, alt)
	var apogee := Instruments.coast_apogee(alt, vy)
	lbl_performance.text = "TWR %.2f | ideal Δv %.0f m/s\nCoast top: %s" % [twr, delta_v, ("%.1f km" % (apogee / 1000.0) if is_finite(apogee) else "unbound") if vy > 0.0 else "—"]
	lbl_performance.tooltip_text = "TWR uses current throttle and local gravity. Ideal delta-v excludes isolated upper fuel, but includes landing reserve; no drag/gravity losses. Coast top assumes vertical vacuum flight, engines off."
	lbl_fuel.text = "THIS STAGE / Methalox (O/F 3.6)\nCH4: %.1f t | LOX: %.1f t" % [tanks.methane / 1000.0, tanks.oxygen / 1000.0]
	if active_vehicle.vehicle_name == "Stack":
		lbl_fuel.text += "\nUPPER / CH4 %.1f t | LOX %.1f t" % [tanks.upper_methane / 1000.0, tanks.upper_oxygen / 1000.0]

	if not advanced_telemetry:
		lbl_fuel.text = "PROPELLANT / %.1f t" % (usable_fuel/1000)
		if active_vehicle.vehicle_name == "Stack": lbl_fuel.text += "\nUPPER STAGE / %.1f t" % ((tanks.upper_methane+tanks.upper_oxygen)/1000)

	bar_throttle.value = active_vehicle.current_throttle * 100.0
	bar_throttle.tooltip_text = "Throttle: %.0f%%" % (active_vehicle.current_throttle * 100.0)

	var fuel_pct := active_vehicle.get_fuel_ratio() * 100.0
	bar_fuel.value = fuel_pct
	lbl_fuel.tooltip_text = "FUEL: %.0f kg (%.1f%%)" % [active_vehicle.propellant_mass, fuel_pct]
	if fuel_pct < 15.0:
		bar_fuel.modulate = Color(1.0, 0.2, 0.2)
	elif fuel_pct < 30.0:
		bar_fuel.modulate = Color(1.0, 0.8, 0.2)
	else:
		bar_fuel.modulate = Color(0.2, 0.8, 1.0)

func _update_recovery_status() -> void:
	lbl_booster_status.modulate = Color.WHITE
	lbl_ship_status.modulate = Color.WHITE
	# Booster
	if guidance_booster and is_instance_valid(guidance_booster):
		lbl_booster_phase.text = "Phase: %s" % guidance_booster.get_phase_name()
		lbl_booster_dist.text = "Error: %.0f m | reserve %.0f t" % [guidance_booster.target_error_dist, booster_vehicle.propellant_mass / 1000.0]
		lbl_booster_status.text = "Status: %s" % guidance_booster.landing_result_text
		if guidance_booster.landing_result_text == "LANDED_SUCCESS":
			lbl_booster_status.modulate = Color(0.2, 1.0, 0.4)
		elif guidance_booster.current_phase == guidance_booster.Phase.LANDING_FAILED:
			lbl_booster_status.modulate = Color(1.0, 0.2, 0.2)
	else:
		lbl_booster_phase.text = "Phase: STACK ASCENT"
		lbl_booster_dist.text = "Target: Platform A"
		lbl_booster_status.text = "Status: ATTACHED"

	# Ship
	if guidance_ship and is_instance_valid(guidance_ship):
		lbl_ship_phase.text = "Phase: %s" % guidance_ship.get_phase_name()
		lbl_ship_dist.text = "Error: %.0f m | reserve %.0f t" % [guidance_ship.target_error_dist, ship_vehicle.propellant_mass / 1000.0]
		lbl_ship_status.text = "Status: %s" % guidance_ship.landing_result_text
		if guidance_ship.landing_result_text == "LANDED_SUCCESS":
			lbl_ship_status.modulate = Color(0.2, 1.0, 0.4)
		elif guidance_ship.current_phase == guidance_ship.Phase.LANDING_FAILED:
			lbl_ship_status.modulate = Color(1.0, 0.2, 0.2)
	else:
		lbl_ship_phase.text = "Phase: STACK ASCENT"
		lbl_ship_dist.text = "Target: Platform B"
		lbl_ship_status.text = "Status: ATTACHED"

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
	var forward := -basis.z.normalized()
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

func _on_map_draw() -> void:
	var rect_size := map_control.size
	var bg_rect := Rect2(Vector2.ZERO, rect_size)
	# Radar background
	map_control.draw_rect(bg_rect, Color(0.05, 0.08, 0.12, 0.88))
	map_control.draw_rect(bg_rect, Color(0.2, 0.4, 0.6), false, 1.5)

	# Map scale: covers Launch Site (X=0) to beyond Platform B (X=3500m), and Z=-500 to +500m
	var map_min_x := -300.0
	var map_max_x := 4000.0
	var map_min_z := -800.0
	var map_max_z := 800.0

	var to_screen := func(world_x: float, world_z: float) -> Vector2:
		var tx: float = (world_x - map_min_x) / (map_max_x - map_min_x)
		var tz: float = (world_z - map_min_z) / (map_max_z - map_min_z)
		return Vector2(
			lerpf(10.0, rect_size.x - 10.0, tx),
			lerpf(rect_size.y - 10.0, 10.0, tz)
		)

	# Draw Coastline
	var coast_p1: Vector2 = to_screen.call(0.0, -800.0)
	var coast_p2: Vector2 = to_screen.call(0.0, 800.0)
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
		# Velocity line
		var b_vel_end: Vector2 = b_screen + Vector2(booster_vehicle.linear_velocity.x, -booster_vehicle.linear_velocity.z) * 0.05
		map_control.draw_line(b_screen, b_vel_end, Color(0.3, 1.0, 0.3), 1.5)

	# Draw Ship if active
	if ship_vehicle and is_instance_valid(ship_vehicle) and ship_vehicle.central_body == "Earth":
		var s_screen: Vector2 = to_screen.call(ship_vehicle.global_position.x, ship_vehicle.global_position.z)
		map_control.draw_circle(s_screen, 4.0, Color(1.0, 0.9, 0.2))
		var s_vel_end: Vector2 = s_screen + Vector2(ship_vehicle.linear_velocity.x, -ship_vehicle.linear_velocity.z) * 0.05
		map_control.draw_line(s_screen, s_vel_end, Color(1.0, 0.9, 0.2), 1.5)

	# Draw Stack if pre-staging
	if active_vehicle and is_instance_valid(active_vehicle) and active_vehicle.vehicle_name == "Stack":
		var st_screen: Vector2 = to_screen.call(active_vehicle.global_position.x, active_vehicle.global_position.z)
		map_control.draw_circle(st_screen, 4.5, Color.WHITE)

func _update_flight_actions() -> void:
	var manager = get_node("../../GameManager")
	orbit_button.visible = manager.campaign != null and not manager.campaign.session.craft.is_empty()
	launch_button.visible = manager.is_game_active and manager.staging_manager.current_state == manager.staging_manager.MissionState.PRELAUNCH
	separation_button.visible = is_instance_valid(active_vehicle) and active_vehicle == manager.current_stack and not active_vehicle.is_autopilot and manager.staging_manager.current_state == manager.staging_manager.MissionState.ASCENT
	if not is_instance_valid(active_vehicle): return
	if manager.view_only:
		guidance_label.text = "VIEW ONLY / Fleet → Take control to fly this craft"
		return
	var pressure: float = active_vehicle.dynamic_pressure
	if pressure > 30000:
		guidance_label.text = "HIGH Q / Consider reducing thrust · %.1f kPa" % (pressure / 1000)
		guidance_label.modulate = Color(1,0.75,0.35)
	elif not active_vehicle.is_autopilot:
		guidance_label.modulate = Color(0.45,0.9,0.9)
		if active_vehicle == manager.current_stack:
			guidance_label.text = "MANUAL / Climb upright · cut engines [X], separate [J]"
		else:
			var error: Vector3 = active_vehicle.recovery_target - active_vehicle.global_position
			guidance_label.text = "LANDING GUIDE / deck %.0f m · lateral %.1f m/s · G recovery" % [Vector2(error.x,error.z).length(), active_vehicle.horizontal_speed]
	else:
		guidance_label.text = "AUTOMATIC / G for manual ship control"
		guidance_label.modulate = Color(0.65,0.8,0.85)

func _set_advanced(value: bool) -> void:
	advanced_telemetry = value
	$TelemetryPanel.anchor_bottom = 0
	$TelemetryPanel.offset_bottom = 560 if value else 340
	for label in [lbl_clearance, lbl_h_speed, lbl_q_pressure, lbl_performance]: label.visible = value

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
	collapse.text = "Advanced telemetry"
	collapse.toggle_mode = true
	collapse.toggled.connect(_set_advanced)
	buttons.add_child(collapse)
	var objectives := Label.new()
	objectives.name = "Objectives"
	objectives.position = Vector2(16, 600)
	objectives.text = "OBJECTIVE / Recover both stages\nV switch vehicle · C camera · O solar atlas · Esc pause"
	add_child(objectives)

	_set_advanced(false)
	var manager = get_node("../../GameManager")
	engine_panel = preload("res://scripts/engine_panel.gd").new()
	engine_panel.manager = manager
	engine_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	engine_panel.position = Vector2(-280, 56)
	engine_panel.size = Vector2(264, 310)
	add_child(engine_panel)
	$RecoveryPanel.hide()
	var recovery := Button.new()
	recovery.text = "Recovery / engines"
	recovery.pressed.connect(func():
		engine_panel.visible = not engine_panel.visible
		$RecoveryPanel.visible = not engine_panel.visible)
	buttons.add_child(recovery)
	var atlas := Button.new()
	atlas.text = "Map / Atlas"
	atlas.pressed.connect(manager.toggle_solar_atlas)
	buttons.add_child(atlas)
	launch_button = Button.new()
	launch_button.text = "START COUNTDOWN [ENTER]"
	launch_button.pressed.connect(manager.start_mission)
	buttons.add_child(launch_button)
	separation_button = Button.new()
	separation_button.text = "SEPARATE [J]"
	separation_button.pressed.connect(manager.request_manual_separation)
	buttons.add_child(separation_button)
	guidance_label = Label.new()
	guidance_label.position = Vector2(16,570)
	guidance_label.add_theme_font_size_override("font_size", 14)
	add_child(guidance_label)

	var fleet_button := Button.new()
	fleet_button.text = "Fleet"
	fleet_button.pressed.connect(func(): get_node("../Menu").frontend.fleet_panel.open())
	buttons.add_child(fleet_button)

	orbit_button = Button.new()
	orbit_button.text = "ORBITAL FLIGHT VIEW"
	orbit_button.position = Vector2(280,510)
	orbit_button.pressed.connect(manager.open_campaign_orbit)
	add_child(orbit_button)
