class_name MenuController
extends Control

@export var game_manager: Node

# Buttons in Title Screen
@onready var btn_launch: Button = $TitleScreen/Panel/VBox/BtnLaunch
@onready var btn_controls_title: Button = $TitleScreen/Panel/VBox/BtnControls

# Buttons in Pause Menu
@onready var btn_resume: Button = $PauseMenu/Panel/VBox/BtnResume
@onready var btn_restart_pause: Button = $PauseMenu/Panel/VBox/BtnRestart
@onready var btn_controls_pause: Button = $PauseMenu/Panel/VBox/BtnControls
@onready var slider_master_vol: HSlider = $PauseMenu/Panel/VBox/MasterVol/Slider
@onready var slider_sfx_vol: HSlider = $PauseMenu/Panel/VBox/SFXVol/Slider
@onready var check_shake: CheckBox = $PauseMenu/Panel/VBox/CheckShake

# Controls Panel
@onready var btn_close_controls: Button = $ControlsPanel/Panel/VBox/BtnClose

# Results Screen
@onready var btn_restart_results: Button = $ResultsScreen/Panel/VBox/BtnRestart

func _ready() -> void:
	_add_options()
	# Connect button signals
	if btn_launch:
		btn_launch.pressed.connect(_on_launch_pressed)
	if btn_controls_title:
		btn_controls_title.pressed.connect(_on_controls_pressed)
	if btn_resume:
		btn_resume.pressed.connect(_on_resume_pressed)
	if btn_restart_pause:
		btn_restart_pause.pressed.connect(_on_restart_pressed)
	if btn_controls_pause:
		btn_controls_pause.pressed.connect(_on_controls_pressed)
	if btn_close_controls:
		btn_close_controls.pressed.connect(_on_close_controls_pressed)
	if btn_restart_results:
		btn_restart_results.pressed.connect(_on_restart_pressed)

	if slider_master_vol:
		slider_master_vol.value = 80.0
		slider_master_vol.value_changed.connect(_on_master_vol_changed)
	if slider_sfx_vol:
		slider_sfx_vol.value = 80.0
		slider_sfx_vol.value_changed.connect(_on_sfx_vol_changed)
	if check_shake:
		check_shake.button_pressed = true
		check_shake.toggled.connect(_on_shake_toggled)

func _on_launch_pressed() -> void:
	if game_manager and game_manager.has_method("start_mission"):
		game_manager.start_mission()

func _on_resume_pressed() -> void:
	if game_manager and game_manager.has_method("toggle_pause"):
		game_manager.toggle_pause()

func _on_restart_pressed() -> void:
	if game_manager and game_manager.has_method("restart_mission"):
		game_manager.restart_mission()

func _on_controls_pressed() -> void:
	show_controls(true)

func _on_close_controls_pressed() -> void:
	show_controls(false)

func show_title(visible_state: bool) -> void:
	$TitleScreen.visible = visible_state
	get_node("../HUD").visible = not visible_state

func show_pause(visible_state: bool) -> void:
	$PauseMenu.visible = visible_state

func show_controls(visible_state: bool) -> void:
	$ControlsPanel.visible = visible_state

func show_results(full_success: bool, elapsed: float, booster_fuel: float, ship_fuel: float, b_success: bool, s_success: bool) -> void:
	$ResultsScreen.visible = true
	var title_lbl: Label = $ResultsScreen/Panel/VBox/LblResultTitle
	var details_lbl: Label = $ResultsScreen/Panel/VBox/LblResultDetails
	if title_lbl:
		title_lbl.text = "FULL MISSION SUCCESS!" if full_success else "MISSION CONCLUDED"
		title_lbl.modulate = Color(0.2, 1.0, 0.4) if full_success else Color(1.0, 0.7, 0.2)
	if details_lbl:
		var booster_stat: String = "RECOVERED ON PLATFORM A" if b_success else "RECOVERY FAILED"
		var ship_stat: String = "RECOVERED ON PLATFORM B" if s_success else "RECOVERY FAILED"
		details_lbl.text = "Mission Duration: %.1f seconds\n\nBooster -> %s\nRemaining Propellant: %.0f kg\n\nStarship -> %s\nRemaining Propellant: %.0f kg" % [
			elapsed, booster_stat, booster_fuel, ship_stat, ship_fuel
		]

	if details_lbl:
		for body in [game_manager.current_booster, game_manager.current_ship]:
			if is_instance_valid(body):
				var details: Dictionary = body.recovery_details
				details_lbl.text += "\n%s: %s | error %.2f m | Vv %.2f m/s | Vh %.2f m/s" % [body.vehicle_name, body.recovery_result, details.get("dist_from_center",0.0), details.get("vert_speed",0.0), details.get("horiz_speed",0.0)]

func _on_master_vol_changed(val: float) -> void:
	if AudioManager.instance:
		AudioManager.instance.master_volume = val / 100.0

func _on_sfx_vol_changed(val: float) -> void:
	if AudioManager.instance:
		AudioManager.instance.sfx_volume = val / 100.0

func _on_shake_toggled(toggled_on: bool) -> void:
	if game_manager and "camera_controller" in game_manager and game_manager.camera_controller:
		game_manager.camera_controller.shake_enabled = toggled_on

func _add_options() -> void:
	preload("res://scripts/interface_style.gd").apply(self)
	var opaque := theme.get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	opaque.bg_color.a = 1.0
	$ControlsPanel/Panel.add_theme_stylebox_override("panel", opaque)
	var title_box: VBoxContainer = $TitleScreen/Panel/VBox
	var setup := Label.new()
	setup.text = "MISSION SETUP / Earth suborbital • automatic recovery\nA: 900 m offshore / Booster     B: 3.5 km offshore / Ship\nTarget apogee: 18 km • fixed decks • about 4 minutes"
	var config = preload("res://assets/default_mission.tres")
	setup.text = "MISSION SETUP / Earth suborbital • automatic recovery\nA: %.0f m offshore / Booster     B: %.1f km offshore / Ship\nTarget apogee: %.0f km • fixed decks • about 4 minutes" % [config.platform_a.x,config.platform_b.x / 1000.0,config.ship_apogee / 1000.0]
	setup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(setup)
	title_box.move_child(setup, 3)
	var cinema := CheckBox.new()
	cinema.text = "Start with cinematic camera"
	cinema.toggled.connect(func(value: bool):
		if game_manager and game_manager.camera_controller:
			var cam: CameraController = game_manager.camera_controller
			cam.current_mode = CameraController.CameraMode.CINEMATIC if value else CameraController.CameraMode.CHASE
			if game_manager.hud_controller:
				game_manager.hud_controller.camera_mode_text = cam.get_mode_name())
	title_box.add_child(cinema)
	var options: VBoxContainer = $PauseMenu/Panel/VBox
	var quality := OptionButton.new()
	quality.add_item("Graphics: Economy (no shadows / no MSAA)")
	quality.add_item("Graphics: Balanced (shadows / 2× MSAA)")
	quality.select(0)
	quality.item_selected.connect(_set_quality)
	options.add_child(quality)
	_set_quality(0)
	var mute := CheckBox.new()
	mute.text = "Mute audio"
	mute.toggled.connect(func(value: bool):
		if AudioManager.instance:
			AudioManager.instance.set_mute(value))
	options.add_child(mute)

func _set_quality(index: int) -> void:
	game_manager.directional_sun.shadow_enabled = index == 1
	get_viewport().msaa_3d = Viewport.MSAA_2X if index == 1 else Viewport.MSAA_DISABLED
	var scenery: Node3D = game_manager.world_node.get_node_or_null("Scenery")
	if scenery:
		for cloud in scenery.get_children():
			cloud.visible = index == 1
