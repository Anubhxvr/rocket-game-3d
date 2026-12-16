class_name TouchControls
extends Control
## On-screen touch controls for phone and browser play.
## Lives under the HUD. Buttons call the same GameManager / camera logic as the
## keyboard bindings, so keyboard, mouse and touch stay consistent.

const DESIGN_SIZE := Vector2(1280.0, 720.0)
const STEER_ACTIONS := ["pitch_up", "pitch_down", "yaw_left", "yaw_right", "roll_left", "roll_right"]
const MANUAL_ACTION_BUTTONS := ["BtnEngine", "BtnThrottleUp", "BtnThrottleDown"]

var game_manager = null
var _held_actions: Dictionary = {}
var _manual_dim_state: int = -1
var _vis_sig: Array = []
var _normal_box: StyleBoxFlat = null
var _hover_box: StyleBoxFlat = null
var _pressed_box: StyleBoxFlat = null

## Tests and desktop debug can force the overlay on. Touch devices and the web
## build show it automatically while a mission is active.
var force_visible := false:
	set(value):
		force_visible = value
		_update_visibility()

static func is_touch_device() -> bool:
	return OS.has_feature("web") or DisplayServer.is_touchscreen_available()

## True only for phones/tablets, so laptops and desktops default to Balanced.
static func is_phone_device() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	var os_name := OS.get_name()
	if os_name == "Android" or os_name == "iOS":
		return true
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var bridge = Engine.get_singleton("JavaScriptBridge")
		if bridge != null:
			var code := "(function(){try{var ua=navigator.userAgent||'';if(/Android|iPhone|iPad|iPod|Mobile|Silk|Kindle/i.test(ua))return 1;if(navigator.userAgentData&&navigator.userAgentData.mobile)return 1;if(/Macintosh/.test(ua)&&navigator.maxTouchPoints>1)return 1;return 0;}catch(e){return 0;}})()"
			var result = bridge.call("eval", code)
			if result is bool:
				return bool(result)
			if result is int or result is float:
				return int(result) == 1
			if result is String:
				var s := str(result).to_lower()
				return s == "1" or s == "true"
	return false

func setup(gm: Node) -> void:
	game_manager = gm
	if is_node_ready():
		_update_visibility()

func set_force_visible(value: bool) -> void:
	force_visible = value

func _ready() -> void:
	# Keep running while the tree is paused so the overlay can hide itself.
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not is_instance_valid(game_manager):
		game_manager = get_node_or_null("../../../GameManager")
	_build_styles()
	_build_ui()
	_update_visibility()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all_steering()
	elif what == NOTIFICATION_EXIT_TREE:
		_release_all_steering()

# ---------------------------------------------------------------- building UI

func _build_styles() -> void:
	_normal_box = StyleBoxFlat.new()
	_normal_box.bg_color = Color(0.07, 0.17, 0.22, 0.92)
	_normal_box.border_color = Color(0.25, 0.55, 0.65, 0.9)
	_normal_box.set_border_width_all(2)
	_normal_box.set_corner_radius_all(8)
	_normal_box.content_margin_left = 3.0
	_normal_box.content_margin_right = 3.0
	_normal_box.content_margin_top = 3.0
	_normal_box.content_margin_bottom = 3.0
	_hover_box = _normal_box.duplicate() as StyleBoxFlat
	_hover_box.bg_color = Color(0.12, 0.28, 0.33, 0.95)
	_pressed_box = _normal_box.duplicate() as StyleBoxFlat
	_pressed_box.bg_color = Color(0.24, 0.5, 0.6, 0.98)
	_pressed_box.border_color = Color(0.55, 0.9, 1.0, 1.0)

func _build_ui() -> void:
	# Left cluster sits in the free band between the telemetry panel (ends
	# x=260) and the navball (starts x=575). Right cluster sits between the
	# navball (ends x=705) and the radar map (starts x=1000).
	var pad_x := [280.0, 346.0, 412.0]
	var pad_y := [538.0, 592.0, 646.0]
	var cell := Vector2(62.0, 50.0)

	_add_steer_button("BtnRollLeft", "ROLL L", Rect2(Vector2(pad_x[0], pad_y[0]), cell), "roll_left", "Roll left (Q)")
	_add_steer_button("BtnPitchUp", "PITCH UP", Rect2(Vector2(pad_x[1], pad_y[0]), cell), "pitch_up", "Pitch up (W)")
	_add_steer_button("BtnRollRight", "ROLL R", Rect2(Vector2(pad_x[2], pad_y[0]), cell), "roll_right", "Roll right (E)")
	_add_steer_button("BtnYawLeft", "YAW L", Rect2(Vector2(pad_x[0], pad_y[1]), cell), "yaw_left", "Yaw left (A)")
	_add_steer_button("BtnYawRight", "YAW R", Rect2(Vector2(pad_x[2], pad_y[1]), cell), "yaw_right", "Yaw right (D)")
	_add_steer_button("BtnPitchDown", "PITCH DN", Rect2(Vector2(pad_x[1], pad_y[2]), cell), "pitch_down", "Pitch down (S)")

	_add_label("SteerLabel", "STEER", Rect2(Vector2(pad_x[1], pad_y[1]), cell), 10, Color(0.75, 0.9, 1.0, 0.6))

	var col_x := 482.0
	var col_w := 88.0
	var btn_throttle_up := _add_button("BtnThrottleUp", "THR +", Rect2(col_x, pad_y[0], col_w, 50.0), 13, false)
	btn_throttle_up.tooltip_text = "Throttle up (manual mode)"
	btn_throttle_up.pressed.connect(_on_throttle_up_pressed)
	var btn_throttle_down := _add_button("BtnThrottleDown", "THR -", Rect2(col_x, pad_y[1], col_w, 50.0), 13, false)
	btn_throttle_down.tooltip_text = "Throttle down (manual mode)"
	btn_throttle_down.pressed.connect(_on_throttle_down_pressed)
	var btn_engine := _add_button("BtnEngine", "ENGINE", Rect2(col_x, pad_y[2], col_w, 50.0), 13, false)
	btn_engine.tooltip_text = "Engine on/off (manual mode)"
	btn_engine.pressed.connect(_on_engine_pressed)

	# Right action cluster.
	var act_x := [720.0, 812.0, 904.0]
	var act_y := [584.0, 638.0]
	var act_size := Vector2(88.0, 50.0)
	var btn_camera := _add_button("BtnCamera", "CAMERA", Rect2(Vector2(act_x[0], act_y[0]), act_size), 12, true)
	btn_camera.tooltip_text = "Cycle camera mode (C)"
	btn_camera.pressed.connect(_on_camera_pressed)
	var btn_vehicle := _add_button("BtnVehicle", "VEHICLE", Rect2(Vector2(act_x[1], act_y[0]), act_size), 12, true)
	btn_vehicle.tooltip_text = "Switch viewed vehicle (V)"
	btn_vehicle.pressed.connect(_on_vehicle_pressed)
	var btn_autopilot := _add_button("BtnAutopilot", "AUTOPILOT", Rect2(Vector2(act_x[2], act_y[0]), act_size), 11, true)
	btn_autopilot.tooltip_text = "Toggle automatic / manual control (G)"
	btn_autopilot.pressed.connect(_on_autopilot_pressed)
	var btn_sas := _add_button("BtnSAS", "SAS", Rect2(Vector2(act_x[0], act_y[1]), act_size), 13, true)
	btn_sas.tooltip_text = "Toggle manual attitude assist (T)"
	btn_sas.pressed.connect(_on_sas_pressed)
	var btn_pause := _add_button("BtnPause", "PAUSE", Rect2(Vector2(act_x[1], act_y[1]), act_size), 13, true)
	btn_pause.tooltip_text = "Pause / menu (Esc)"
	btn_pause.pressed.connect(_on_pause_pressed)
	var btn_restart := _add_button("BtnRestart", "RESTART", Rect2(Vector2(act_x[2], act_y[1]), act_size), 12, true)
	btn_restart.tooltip_text = "Restart mission (R)"
	btn_restart.pressed.connect(_on_restart_pressed)

	_add_label("TouchHint", "TOUCH CONTROLS", Rect2(280.0, 514.0, 290.0, 18.0), 11, Color(0.75, 0.9, 1.0, 0.7))

func _add_button(node_name: String, text: String, rect: Rect2, font_size: int, right_anchored: bool) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.custom_minimum_size = rect.size
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.95, 0.55))
	button.add_theme_stylebox_override("normal", _normal_box)
	button.add_theme_stylebox_override("hover", _hover_box)
	button.add_theme_stylebox_override("pressed", _pressed_box)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_child(button)
	_anchor_rect(button, rect, right_anchored)
	return button

func _add_label(node_name: String, text: String, rect: Rect2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	_anchor_rect(label, rect, false)
	return label

## Places a control relative to the bottom-left (left cluster) or bottom-right
## (right cluster) of the 1280x720 design area, so it stays on-screen when the
## window or phone viewport expands.
func _anchor_rect(control: Control, rect: Rect2, right_anchored: bool) -> void:
	if right_anchored:
		control.anchor_left = 1.0
		control.anchor_right = 1.0
		control.anchor_top = 1.0
		control.anchor_bottom = 1.0
		control.offset_left = rect.position.x - DESIGN_SIZE.x
		control.offset_right = rect.end.x - DESIGN_SIZE.x
	else:
		control.anchor_left = 0.0
		control.anchor_right = 0.0
		control.anchor_top = 1.0
		control.anchor_bottom = 1.0
		control.offset_left = rect.position.x
		control.offset_right = rect.end.x
	control.offset_top = rect.position.y - DESIGN_SIZE.y
	control.offset_bottom = rect.end.y - DESIGN_SIZE.y

func _add_steer_button(node_name: String, text: String, rect: Rect2, action: String, tooltip: String) -> void:
	var button := _add_button(node_name, text, rect, 11, false)
	button.tooltip_text = tooltip
	button.keep_pressed_outside = true
	button.button_down.connect(_on_steer_down.bind(action))
	button.button_up.connect(_on_steer_up.bind(action))

# ---------------------------------------------------------------- visibility

func _visibility_signature() -> Array:
	if not is_instance_valid(game_manager):
		return [false, false, false, false, force_visible]
	var results_visible := false
	var controls_visible := false
	var menu = game_manager.get("menu_controller")
	if menu != null and is_instance_valid(menu):
		var results = menu.get_node_or_null("ResultsScreen")
		if results is CanvasItem:
			results_visible = (results as CanvasItem).visible
		var controls = menu.get_node_or_null("ControlsPanel")
		if controls is CanvasItem:
			controls_visible = (controls as CanvasItem).visible
	return [bool(game_manager.get("is_game_active")), bool(game_manager.get("is_paused")), results_visible, controls_visible, force_visible]

func _process(_delta: float) -> void:
	var sig := _visibility_signature()
	if sig != _vis_sig:
		_vis_sig = sig
		_update_visibility()
	if not visible:
		if not _held_actions.is_empty():
			_release_held_actions()
	else:
		_update_manual_dimming()

func _should_show() -> bool:
	if not (force_visible or is_touch_device()):
		return false
	if not is_instance_valid(game_manager):
		return false
	if not bool(game_manager.get("is_game_active")):
		return false
	if bool(game_manager.get("is_paused")):
		return false
	var menu = game_manager.get("menu_controller")
	if menu != null and is_instance_valid(menu):
		var results = menu.get_node_or_null("ResultsScreen")
		if results is CanvasItem and (results as CanvasItem).visible:
			return false
		var controls = menu.get_node_or_null("ControlsPanel")
		if controls is CanvasItem and (controls as CanvasItem).visible:
			return false
	return true

func _update_visibility() -> void:
	if not is_inside_tree():
		return
	var should_show := _should_show()
	if visible != should_show:
		visible = should_show
		if not should_show:
			_release_held_actions()
			_manual_dim_state = -1

func _update_manual_dimming() -> void:
	var vehicle = _manual_vehicle()
	var state := 1 if vehicle != null else 0
	if state == _manual_dim_state:
		return
	_manual_dim_state = state
	for node_name in MANUAL_ACTION_BUTTONS:
		var button := get_node_or_null(node_name) as Button
		if button != null:
			button.modulate = Color(1.0, 1.0, 1.0, 1.0 if state == 1 else 0.55)

# ---------------------------------------------------------------- helpers

func _can_act() -> bool:
	if not is_instance_valid(game_manager):
		return false
	return bool(game_manager.get("is_game_active")) and not bool(game_manager.get("is_paused"))

func _selected_vehicle():
	if not is_instance_valid(game_manager):
		return null
	var vehicle = game_manager.get("selected_vehicle")
	if vehicle != null and is_instance_valid(vehicle):
		return vehicle
	return null

func _manual_vehicle():
	var vehicle = _selected_vehicle()
	if vehicle == null or bool(vehicle.is_autopilot):
		return null
	return vehicle

func _release_held_actions() -> void:
	for action in _held_actions.keys():
		if InputMap.has_action(action):
			Input.action_release(action)
	_held_actions.clear()

func _release_all_steering() -> void:
	for action in STEER_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)
	_held_actions.clear()

# ---------------------------------------------------------------- handlers

func _on_steer_down(action: String) -> void:
	if not _can_act():
		return
	_held_actions[action] = true
	if InputMap.has_action(action):
		Input.action_press(action)

func _on_steer_up(action: String) -> void:
	_held_actions.erase(action)
	if InputMap.has_action(action):
		Input.action_release(action)

func _on_camera_pressed() -> void:
	if not _can_act():
		return
	var cam = game_manager.get("camera_controller")
	if cam != null and is_instance_valid(cam):
		cam.cycle_camera_mode()
		var hud = game_manager.get("hud_controller")
		if hud != null and is_instance_valid(hud):
			hud.camera_mode_text = cam.get_mode_name()

func _on_vehicle_pressed() -> void:
	if not _can_act():
		return
	if game_manager.has_method("_toggle_viewed_vehicle"):
		game_manager._toggle_viewed_vehicle()

func _on_autopilot_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _selected_vehicle()
	if vehicle == null:
		return
	vehicle.cmd_pitch = 0.0
	vehicle.cmd_yaw = 0.0
	vehicle.cmd_roll = 0.0
	vehicle.is_autopilot = not vehicle.is_autopilot
	var hud = game_manager.get("hud_controller")
	if hud != null and is_instance_valid(hud):
		hud.show_notification("%s Autopilot: %s" % [vehicle.vehicle_name, "ON" if vehicle.is_autopilot else "MANUAL"])

func _on_sas_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _selected_vehicle()
	if vehicle == null:
		return
	vehicle.is_manual_attitude_assist = not vehicle.is_manual_attitude_assist
	var hud = game_manager.get("hud_controller")
	if hud != null and is_instance_valid(hud):
		hud.show_notification("Attitude Assist (SAS): %s" % ("ON" if vehicle.is_manual_attitude_assist else "OFF"))

func _on_engine_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _manual_vehicle()
	if vehicle == null:
		return
	var next_state: bool = not vehicle.engine_ignited
	vehicle.set_engine(next_state, 0.75 if next_state else 0.0)

func _on_throttle_up_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _manual_vehicle()
	if vehicle == null:
		return
	var new_t: float = clampf(vehicle.target_throttle + 0.05, vehicle.min_throttle, 1.0)
	vehicle.set_engine(true, new_t)

func _on_throttle_down_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _manual_vehicle()
	if vehicle == null:
		return
	var new_t: float = clampf(vehicle.target_throttle - 0.05, 0.0, 1.0)
	vehicle.set_engine(new_t > 0.01, new_t)

func _on_pause_pressed() -> void:
	if not is_instance_valid(game_manager):
		return
	if not bool(game_manager.get("is_game_active")):
		return
	_release_held_actions()
	if game_manager.has_method("toggle_pause"):
		game_manager.toggle_pause()

func _on_restart_pressed() -> void:
	if not is_instance_valid(game_manager):
		return
	if not bool(game_manager.get("is_game_active")):
		return
	_release_all_steering()
	if game_manager.has_method("restart_mission"):
		game_manager.restart_mission()
