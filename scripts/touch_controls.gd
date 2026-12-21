class_name TouchControls
extends Control

static func _b(v) -> bool:
	return true if v else false

## Round 3 phone touch controls.
## Six big thumb controls at the screen edges plus a More drawer:
##   lower-left:  Throttle Up, Throttle Down, Stage (112x112 units, hold 0.35 s)
##   lower-right: steering pad (200x200), Autopilot and Camera above it (112x112)
##   top-right:   Pause (96x96), More (96x96) -> 6-item drawer (Map, Warp, RCS/SAS,
##                Lights, Help, Menu), each item 104x88 units.
## Every target is at least 88x88 units (44 pt at 1280x720 base, iPhone 17
## landscape 874x402 pt = 1565x720 units), text is at least 24 units, and all
## controls sit inside the display safe area. Custom touch handling reads the
## touch index so steering and throttle work with two thumbs at the same time.

const InterfaceStyle = preload("res://scripts/interface_style.gd")
const HapticsScript = preload("res://scripts/haptics.gd")

const DESIGN_SIZE := Vector2(1280.0, 720.0)
const PHONE_REF := Vector2(874.0, 402.0)
const PHONE_SAFE_LEFT := 62.0
const PHONE_SAFE_RIGHT := 62.0
const PHONE_SAFE_TOP := 8.0
const PHONE_SAFE_BOTTOM := 21.0
const STEER_ACTIONS := ["pitch_up", "pitch_down", "yaw_left", "yaw_right"]
const TRANSLATE_ACTIONS := ["translate_fore", "translate_aft", "translate_left", "translate_right", "translate_up", "translate_down"]
const HOLD_ACTIONS := ["roll_left", "roll_right", "translate_fore", "translate_aft"]
const MANUAL_ACTION_BUTTONS := ["BtnThrottleUp", "BtnThrottleDown"]
const RCS_NAMES := ["BtnMove", "BtnFine", "BtnFore", "BtnAft", "BtnRollLeft", "BtnRollRight"]
const MAIN_BUTTON_SIZE := 112.0
const SMALL_BUTTON_SIZE := 96.0
const PAD_SIZE := 200.0
const DRAWER_ITEM_SIZE := Vector2(104.0, 88.0)
const SAFE_MARGIN := 16.0
const BOTTOM_MARGIN := 8.0
const GAP := 12.0
const MIN_TARGET := 88.0
const STAGE_HOLD_TIME := 0.35
const MOUSE_TOUCH_INDEX := 100000
const TOUCH_RELEASE := Color(0.956, 0.933, 0.894, 1.0)
const TOUCH_MUTED := Color(0.596, 0.557, 0.502, 1.0)

## Touch button drawn as a Control so it can track its own touch index.
class TouchButton extends Control:
	const Style = preload("res://scripts/interface_style.gd")
	var label_text: String = ""
	var action_name: String = ""
	var font_size: int = 24
	var hold_time: float = 0.0
	var hold_progress: float = 0.0
	var hold_fired: bool = false
	var pressed_now: bool = false
	var dimmed: bool = false
	var highlighted: bool = false
	var accent: Color = Color("8FC7E8")
	var touch_index: int = -1
	var min_target: float = 88.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(min_target, min_target)

	func _style() -> StyleBoxFlat:
		var bg := Color(0.0706, 0.0667, 0.0627, 0.88)
		var border := Style.HAIRLINE
		if dimmed:
			bg = Color(0.0706, 0.0667, 0.0627, 0.55)
			border = Color(0.24, 0.22, 0.20, 0.80)
		if highlighted:
			bg = Color(0.10, 0.16, 0.14, 0.95)
			border = accent
		if pressed_now:
			bg = Color(0.16, 0.14, 0.12, 0.98)
			border = accent.lightened(0.25)
		var sb := Style.panel_box(bg, border, 14, 0.0, 2 if (pressed_now or highlighted) else 1)
		sb.shadow_size = 0
		return sb

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_style_box(_style(), rect)
		var font: Font = Style.body_font(600)
		if font == null:
			return
		# Hold ring (Stage): track + progress arc.
		if hold_time > 0.0:
			var center := size * 0.5
			var radius := minf(size.x, size.y) * 0.40
			draw_arc(center, radius, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.14), 4.0, true)
			if hold_progress > 0.0:
				var end_angle := -PI * 0.5 + TAU * clampf(hold_progress, 0.0, 1.0)
				draw_arc(center, radius, -PI * 0.5, end_angle, 48, accent, 5.0, true)
			if hold_fired:
				draw_circle(center, radius * 0.42, Color(accent.r, accent.g, accent.b, 0.22))
		# Label (multi-line, centred).
		var lines: PackedStringArray = label_text.split("\n")
		var line_h := float(font_size) * 1.06
		var total_h := line_h * float(lines.size())
		var top := (size.y - total_h) * 0.5 + float(font_size) * 0.82
		var color := Style.MUTED if dimmed else Style.IVORY
		if pressed_now or highlighted or hold_fired:
			color = Style.SOLAR
		var y := top
		for line in lines:
			draw_string(font, Vector2(0.0, y), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)
			y += line_h
		# Pressed state pip so feedback is clear within one frame.
		if pressed_now:
			draw_circle(Vector2(size.x * 0.5, size.y - 14.0), 5.0, accent.lightened(0.4))


## Dynamic steering pad. Reads one touch index and maps the drag vector to the
## four steering actions, so a second thumb can press throttle/stage at once.
class SteerPad extends Control:
	const Style = preload("res://scripts/interface_style.gd")
	signal vector_changed(v: Vector2)
	var active_index: int = -1
	var stick: Vector2 = Vector2.ZERO
	var accent: Color = Color("8FC7E8")
	var label_text: String = "STEER"
	var font_size: int = 24
	var min_target: float = 88.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(200.0, 200.0)

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5 - 6.0
		draw_circle(center, radius, Color(0.0706, 0.0667, 0.0627, 0.88))
		draw_arc(center, radius, 0.0, TAU, 64, Style.HAIRLINE, 2.0, true)
		# Axis guides.
		draw_line(Vector2(center.x - radius * 0.55, center.y), Vector2(center.x + radius * 0.55, center.y), Color(Style.SAND.r, Style.SAND.g, Style.SAND.b, 0.20), 1.5)
		draw_line(Vector2(center.x, center.y - radius * 0.55), Vector2(center.x, center.y + radius * 0.55), Color(Style.SAND.r, Style.SAND.g, Style.SAND.b, 0.20), 1.5)
		var font: Font = Style.body_font(600)
		if font != null:
			draw_string(font, Vector2(0.0, 30.0), label_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Style.MUTED)
		# Thumb knob.
		var knob_center := center + stick * (radius * 0.50)
		var knob_r := radius * 0.30
		var knob_col := accent if active_index >= 0 else Style.RAISED
		draw_circle(knob_center, knob_r, knob_col)
		draw_arc(knob_center, knob_r, 0.0, TAU, 40, Style.IVORY if active_index >= 0 else Style.HAIRLINE, 2.0, true)
		if active_index >= 0:
			draw_arc(center, radius - 8.0, 0.0, TAU, 64, Color(accent.r, accent.g, accent.b, 0.35), 2.0, true)

	func begin(index: int, local_pos: Vector2) -> void:
		active_index = index
		_set_from_local(local_pos)

	func move(index: int, local_pos: Vector2) -> void:
		if index == active_index:
			_set_from_local(local_pos)

	func end(index: int) -> void:
		if index == active_index or index < 0:
			active_index = -1
			stick = Vector2.ZERO
			vector_changed.emit(stick)
			queue_redraw()

	func _set_from_local(local_pos: Vector2) -> void:
		var center := size * 0.5
		var max_r := maxf(minf(size.x, size.y) * 0.5 * 0.62, 1.0)
		var v := (local_pos - center) / max_r
		if v.length() > 1.0:
			v = v.normalized()
		if v.length() < 0.12:
			v = Vector2.ZERO
		stick = v
		vector_changed.emit(stick)
		queue_redraw()


var game_manager = null
var _touch_owner: Dictionary = {}
var _held_actions: Dictionary = {}
var _manual_dim_state: int = -1
var _auto_state: int = -1
var _rcs_state: int = -1
var _vis_sig: Array = []
var _buttons: Dictionary = {}
var _drawer_items: Array = []
var _last_touch_msec: int = -1000
var _built: bool = false

var pad: SteerPad = null
var drawer: Control = null
var drawer_open: bool = false

## Tests and desktop debug can force the overlay on. Touch devices and the web
## build show it automatically while a mission is active.
var force_visible := false:
	set(value):
		force_visible = value
		_update_visibility()

## Test/debug override for the display safe area, in local viewport units.
## When it is empty (size 0), the real display safe area is used.
var safe_area_override := Rect2():
	set(value):
		safe_area_override = value
		_layout()

var show_safe_area_debug := false:
	set(value):
		show_safe_area_debug = value
		queue_redraw()

var last_safe_rect := Rect2()
var layout_count: int = 0
var debug_draw_count: int = 0
var action_counts: Dictionary = {}

static func is_touch_device() -> bool:
	return OS.has_feature("web") or DisplayServer.is_touchscreen_available()

## True only for phones/tablets. Used for touch wording and legacy checks; the
## new quality defaults are web -> Low and native -> High for every device.
static func is_phone_device() -> bool:
	if OS.has_feature("web_ios") or OS.has_feature("web_android") or OS.has_feature("mobile"):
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
				return _b(result)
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
	_build_ui()
	_built = true
	resized.connect(_layout)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	_layout()
	_update_visibility()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all_steering()
		_release_all_touches()
	elif what == NOTIFICATION_EXIT_TREE:
		_release_all_steering()
		_release_all_touches()
	elif what == NOTIFICATION_RESIZED:
		if _built:
			_layout.call_deferred()

func _on_viewport_resized() -> void:
	if _built:
		_layout.call_deferred()

# ---------------------------------------------------------------- building UI

func _make_button(node_name: String, text: String, px: float, accent: Color, hold: float = 0.0, font_size: int = 24) -> TouchButton:
	var b := TouchButton.new()
	b.name = node_name
	b.label_text = text
	b.font_size = font_size
	b.accent = accent
	b.hold_time = hold
	b.min_target = MIN_TARGET
	b.custom_minimum_size = Vector2(MIN_TARGET, MIN_TARGET)
	b.size = Vector2(px, px)
	add_child(b)
	_buttons[node_name] = b
	return b

func _build_ui() -> void:
	var cyan := InterfaceStyle.SKY
	var amber := InterfaceStyle.SOLAR
	var green := InterfaceStyle.PHOSPHOR

	# Main thumb controls (edges).
	_make_button("BtnThrottleUp", "THR\n+", MAIN_BUTTON_SIZE, cyan)
	_make_button("BtnThrottleDown", "THR\n-", MAIN_BUTTON_SIZE, cyan)
	_make_button("BtnStage", "STAGE\nHOLD", MAIN_BUTTON_SIZE, amber, STAGE_HOLD_TIME)
	_make_button("BtnAutopilot", "AUTO\nPILOT", MAIN_BUTTON_SIZE, green)
	_make_button("BtnCamera", "CAMERA", MAIN_BUTTON_SIZE, cyan, 0.0, 24)
	_make_button("BtnPause", "PAUSE", SMALL_BUTTON_SIZE, amber, 0.0, 26)
	_make_button("BtnMore", "MORE", SMALL_BUTTON_SIZE, cyan, 0.0, 26)
	# Round 42 RCS controls. Mode and fine are toggles; the four axis buttons hold.
	_make_button("BtnMove", "MOVE", MIN_TARGET, cyan, 0.0, 24)
	_make_button("BtnFine", "FINE", MIN_TARGET, green, 0.0, 24)
	var fore := _make_button("BtnFore", "FORE", MIN_TARGET, cyan, 0.0, 24)
	fore.action_name = "translate_fore"
	var aft := _make_button("BtnAft", "AFT", MIN_TARGET, cyan, 0.0, 24)
	aft.action_name = "translate_aft"
	var roll_l := _make_button("BtnRollLeft", "ROLL\nL", MIN_TARGET, cyan, 0.0, 24)
	roll_l.action_name = "roll_left"
	var roll_r := _make_button("BtnRollRight", "ROLL\nR", MIN_TARGET, cyan, 0.0, 24)
	roll_r.action_name = "roll_right"

	# Steering pad.
	pad = SteerPad.new()
	pad.name = "SteerPad"
	pad.accent = cyan
	pad.min_target = MIN_TARGET
	pad.custom_minimum_size = Vector2(PAD_SIZE, PAD_SIZE)
	pad.size = Vector2(PAD_SIZE, PAD_SIZE)
	pad.vector_changed.connect(_on_pad_vector_changed)
	add_child(pad)

	# More drawer: 6 items (Map, Warp, RCS/SAS, Lights, Help, Menu).
	drawer = Control.new()
	drawer.name = "Drawer"
	drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drawer.visible = false
	drawer.size = Vector2(DRAWER_ITEM_SIZE.x * 3.0 + 8.0 * 2.0, DRAWER_ITEM_SIZE.y * 2.0 + 8.0)
	add_child(drawer)
	var defs := [
		["BtnMap", "MAP", cyan],
		["BtnWarp", "WARP", cyan],
		["BtnSAS", "RCS/\nSAS", green],
		["BtnLights", "LIGHTS", amber],
		["BtnHelp", "?", cyan],
		["BtnMenu", "MENU", amber],
	]
	for i in defs.size():
		var d: Array = defs[i]
		var b := TouchButton.new()
		b.name = str(d[0])
		b.label_text = str(d[1])
		b.font_size = 24
		b.accent = d[2] as Color
		b.min_target = MIN_TARGET
		b.custom_minimum_size = Vector2(MIN_TARGET, MIN_TARGET)
		b.size = DRAWER_ITEM_SIZE
		b.position = Vector2(float(i % 3) * (DRAWER_ITEM_SIZE.x + 8.0), float(i / 3) * (DRAWER_ITEM_SIZE.y + 8.0))
		drawer.add_child(b)
		_buttons[b.name] = b
		_drawer_items.append(b)

func get_control(node_name: String) -> Control:
	if _buttons.has(node_name):
		return _buttons[node_name] as Control
	if node_name == "SteerPad":
		return pad
	if node_name == "Drawer":
		return drawer
	return get_node_or_null(node_name) as Control

# ---------------------------------------------------------------- layout

func _compute_safe_area() -> Rect2:
	var full := Rect2(Vector2.ZERO, size)
	if size.x <= 1.0 or size.y <= 1.0:
		return full
	if safe_area_override.size.x > 1.0 and safe_area_override.size.y > 1.0:
		var ov := safe_area_override
		ov.position = ov.position.clamp(Vector2.ZERO, size)
		ov.size = ov.size.clamp(Vector2.ZERO, size - ov.position)
		return ov
	var ds := DisplayServer.get_display_safe_area()
	if ds.size.x <= 0 or ds.size.y <= 0:
		return full
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		return full
	if ds.position.x == 0 and ds.position.y == 0 and ds.size == win:
		return full
	var sx := size.x / float(win.x)
	var sy := size.y / float(win.y)
	var r := Rect2(Vector2(ds.position.x * sx, ds.position.y * sy), Vector2(ds.size.x * sx, ds.size.y * sy))
	r.position = r.position.clamp(Vector2.ZERO, size)
	r.size = r.size.clamp(Vector2.ZERO, size - r.position)
	if r.size.x <= 1.0 or r.size.y <= 1.0:
		return full
	return r

## Places a control relative to the safe-area edges. Anchors keep the control
## pinned to its edge if the window changes size before _layout runs.
func _place(c: Control, rect: Rect2, mode: String) -> void:
	if c == null:
		return
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 0.0
	c.anchor_bottom = 0.0
	if mode == "tr":
		c.anchor_left = 1.0
		c.anchor_right = 1.0
		c.offset_left = rect.position.x - size.x
		c.offset_right = rect.end.x - size.x
		c.offset_top = rect.position.y
		c.offset_bottom = rect.end.y
	elif mode == "br":
		c.anchor_left = 1.0
		c.anchor_right = 1.0
		c.anchor_top = 1.0
		c.anchor_bottom = 1.0
		c.offset_left = rect.position.x - size.x
		c.offset_right = rect.end.x - size.x
		c.offset_top = rect.position.y - size.y
		c.offset_bottom = rect.end.y - size.y
	elif mode == "bl":
		c.anchor_top = 1.0
		c.anchor_bottom = 1.0
		c.offset_left = rect.position.x
		c.offset_right = rect.end.x
		c.offset_top = rect.position.y - size.y
		c.offset_bottom = rect.end.y - size.y
	else:
		c.offset_left = rect.position.x
		c.offset_right = rect.end.x
		c.offset_top = rect.position.y
		c.offset_bottom = rect.end.y
	c.size = rect.size

func _is_phone_layout() -> bool:
	return size.x <= 900.0 or size.y <= 480.0

func _layout() -> void:
	if not _built or not is_inside_tree():
		return
	if size.x <= 1.0 or size.y <= 1.0:
		return
	if _is_phone_layout():
		_layout_phone()
		layout_count += 1
		queue_redraw()
		return
	var safe := _compute_safe_area()
	last_safe_rect = safe
	var left := safe.position.x + SAFE_MARGIN
	var right := safe.end.x - SAFE_MARGIN
	var top := safe.position.y + SAFE_MARGIN
	var bottom := safe.end.y - BOTTOM_MARGIN
	var b := MAIN_BUTTON_SIZE
	var s := SMALL_BUTTON_SIZE

	# Lower-left: Throttle Up, Throttle Down, Stage.
	var y_left := bottom - b
	_place(_buttons["BtnThrottleUp"], Rect2(left, y_left, b, b), "bl")
	_place(_buttons["BtnThrottleDown"], Rect2(left + (b + GAP), y_left, b, b), "bl")
	_place(_buttons["BtnStage"], Rect2(left + 2.0 * (b + GAP), y_left, b, b), "bl")

	# Lower-right: steering pad, with Autopilot and Camera above it.
	var pad_rect := Rect2(right - PAD_SIZE, bottom - PAD_SIZE, PAD_SIZE, PAD_SIZE)
	_place(pad, pad_rect, "br")
	var cam_rect := Rect2(right - b, pad_rect.position.y - GAP - b, b, b)
	var auto_rect := Rect2(cam_rect.position.x - GAP - b, cam_rect.position.y, b, b)
	_place(_buttons["BtnCamera"], cam_rect, "br")
	_place(_buttons["BtnAutopilot"], auto_rect, "br")

	# Top-right: Pause, with More below it.
	var pause_rect := Rect2(right - s, top, s, s)
	_place(_buttons["BtnPause"], pause_rect, "tr")
	_place(_buttons["BtnMore"], Rect2(right - s, top + s + 8.0, s, s), "tr")
	# Round 42: RCS buttons sit outside the centre clear zone and all old targets.
	for node_name in RCS_NAMES:
		var rb := _buttons.get(node_name) as TouchButton
		if rb != null:
			rb.custom_minimum_size = Vector2(MIN_TARGET, MIN_TARGET)
	var rw := MIN_TARGET
	var rx1 := safe.end.x - 410.0
	var rx2 := rx1 + rw + 8.0
	var ry := top + 84.0
	_place(_buttons["BtnMove"], Rect2(left + 3.0 * (b + GAP), bottom - rw, rw, rw), "bl")
	_place(_buttons["BtnFine"], Rect2(rx1, ry, rw, rw), "tl")
	_place(_buttons["BtnFore"], Rect2(rx2, ry, rw, rw), "tl")
	_place(_buttons["BtnAft"], Rect2(rx1, ry + rw + 8.0, rw, rw), "tl")
	_place(_buttons["BtnRollLeft"], Rect2(rx2, ry + rw + 8.0, rw, rw), "tl")
	_place(_buttons["BtnRollRight"], Rect2(rx1, ry + 2.0 * (rw + 8.0), rw, rw), "tl")

	# More drawer: 3 x 2 items, opened below both top-right buttons (Pause and More).
	if drawer != null:
		var dw := DRAWER_ITEM_SIZE.x * 3.0 + 8.0 * 2.0
		var dh := DRAWER_ITEM_SIZE.y * 2.0 + 8.0
		var dx := clampf(right - dw, safe.position.x + 8.0, maxf(safe.position.x + 8.0, safe.end.x - dw - 8.0))
		var dy := clampf(top + s + 8.0 + s + 8.0, safe.position.y + 8.0, maxf(safe.position.y + 8.0, safe.end.y - dh - 8.0))
		dx = safe.end.x - dw - 0.0 if dx + dw > safe.end.x else dx
		drawer.anchor_left = 1.0
		drawer.anchor_right = 1.0
		drawer.anchor_top = 0.0
		drawer.anchor_bottom = 0.0
		drawer.offset_left = dx - size.x
		drawer.offset_right = dx + dw - size.x
		drawer.offset_top = dy
		drawer.offset_bottom = dy + dh
		drawer.size = Vector2(dw, dh)
		for i in _drawer_items.size():
			var item := _drawer_items[i] as Control
			item.position = Vector2(float(i % 3) * (DRAWER_ITEM_SIZE.x + 8.0), float(i / 3) * (DRAWER_ITEM_SIZE.y + 8.0))
			item.size = DRAWER_ITEM_SIZE

	layout_count += 1
	queue_redraw()

## Round 7 phone layout: 874x402 pt reference scaled to the viewport.
## Safe areas: left/right 62, bottom 21, top 8. Targets stay >= 88 px.
func _layout_phone() -> void:
	var s := minf(size.x / PHONE_REF.x, size.y / PHONE_REF.y)
	var safe := Rect2(PHONE_SAFE_LEFT * s, PHONE_SAFE_TOP * s, size.x - (PHONE_SAFE_LEFT + PHONE_SAFE_RIGHT) * s, size.y - (PHONE_SAFE_TOP + PHONE_SAFE_BOTTOM) * s)
	if safe_area_override.size.x > 1.0 and safe_area_override.size.y > 1.0:
		safe = _compute_safe_area()
	last_safe_rect = safe
	var left := PHONE_SAFE_LEFT * s
	var bottom := size.y - PHONE_SAFE_BOTTOM * s
	var gap := 8.0
	var main := maxf(MIN_TARGET, 88.0 * s)
	var small := maxf(MIN_TARGET, 88.0 * s)
	var y_left := bottom - 12.0 * s - main
	_place(_buttons["BtnThrottleUp"], Rect2(left, y_left, main, main), "tl")
	_place(_buttons["BtnThrottleDown"], Rect2(left + main + gap, y_left, main, main), "tl")
	_place(_buttons["BtnStage"], Rect2(left + 2.0 * (main + gap), y_left, main, main), "tl")
	var pad_size := maxf(MIN_TARGET, 150.0 * s)
	var pad_x := 500.0 * s
	var pad_y := bottom - 12.0 * s - pad_size
	pad.custom_minimum_size = Vector2(pad_size, pad_size)
	pad.size = Vector2(pad_size, pad_size)
	_place(pad, Rect2(pad_x, pad_y, pad_size, pad_size), "tl")
	var auto_y := pad_y - gap - small
	_place(_buttons["BtnAutopilot"], Rect2(pad_x, auto_y, small, small), "tl")
	_place(_buttons["BtnCamera"], Rect2(pad_x + small + gap, auto_y, small, small), "tl")
	var pause_y := 176.0 * s
	_place(_buttons["BtnPause"], Rect2(left, pause_y, small, small), "tl")
	_place(_buttons["BtnMore"], Rect2(left + small + gap, pause_y, small, small), "tl")
	# Round 42 phone RCS controls. Mode sits in the Pause/More row. Fine, FORE and
	# AFT use the clear right column. Roll halves use the free strip below the
	# centre clear zone, left of the steering pad.
	_place(_buttons["BtnMove"], Rect2(left + 2.0 * (small + gap), pause_y, small, small), "tl")
	var col_x := size.x - PHONE_SAFE_RIGHT * s - small - 4.0
	var col_y := 84.0 * s
	_place(_buttons["BtnFine"], Rect2(col_x, col_y, small, small), "tl")
	_place(_buttons["BtnFore"], Rect2(col_x, col_y + small + gap, small, small), "tl")
	_place(_buttons["BtnAft"], Rect2(col_x, col_y + 2.0 * (small + gap), small, small), "tl")
	var roll_x := left + 3.0 * (small + gap) + 3.0
	var roll_w := clampf((pad_x - 3.0 - roll_x - 2.0) * 0.5, 44.0, small)
	var roll_y := bottom - 12.0 * s - small
	for node_name in ["BtnRollLeft", "BtnRollRight"]:
		var rb := _buttons[node_name] as TouchButton
		rb.custom_minimum_size = Vector2(roll_w, small)
	_place(_buttons["BtnRollLeft"], Rect2(roll_x, roll_y, roll_w, small), "tl")
	_place(_buttons["BtnRollRight"], Rect2(roll_x + roll_w + 2.0, roll_y, roll_w, small), "tl")
	if drawer != null:
		var item_size := Vector2(maxf(MIN_TARGET, 96.0 * s), maxf(MIN_TARGET, 88.0 * s))
		var dw := item_size.x * 3.0 + gap * 2.0
		var dh := item_size.y * 2.0 + gap
		var dx := 254.0 * s
		var dy := 54.0 * s
		drawer.anchor_left = 0.0
		drawer.anchor_right = 0.0
		drawer.anchor_top = 0.0
		drawer.anchor_bottom = 0.0
		drawer.offset_left = dx
		drawer.offset_right = dx + dw
		drawer.offset_top = dy
		drawer.offset_bottom = dy + dh
		drawer.size = Vector2(dw, dh)
		for i in _drawer_items.size():
			var item := _drawer_items[i] as Control
			item.position = Vector2(float(i % 3) * (item_size.x + gap), float(i / 3) * (item_size.y + gap))
			item.size = item_size

func _draw() -> void:
	if show_safe_area_debug and last_safe_rect.size.x > 1.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.35, 0.35, 0.85), false, 2.0)
		draw_rect(last_safe_rect, Color(0.30, 1.0, 0.50, 0.95), false, 4.0)
		var font: Font = InterfaceStyle.body_font(600)
		if font != null:
			draw_string(font, last_safe_rect.position + Vector2(12.0, 32.0), "SAFE AREA", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, InterfaceStyle.PHOSPHOR)
		debug_draw_count += 1

# ---------------------------------------------------------------- geometry helpers

## Global rects of the six main thumb controls plus Pause. Used by HUD layout checks.
func get_main_button_rects() -> Array:
	var out: Array = []
	for node_name in ["BtnThrottleUp", "BtnThrottleDown", "BtnStage", "SteerPad", "BtnAutopilot", "BtnCamera", "BtnPause"]:
		var c := get_control(node_name)
		if c != null:
			out.append(c.get_global_rect())
	return out

## Global rects of every touch target (main controls, More, and the 6 drawer items).
func get_all_target_rects(include_hidden: bool = false) -> Array:
	var out: Array = []
	for node_name in ["BtnThrottleUp", "BtnThrottleDown", "BtnStage", "SteerPad", "BtnAutopilot", "BtnCamera", "BtnPause", "BtnMore", "BtnMove", "BtnFine", "BtnFore", "BtnAft", "BtnRollLeft", "BtnRollRight", "BtnMap", "BtnWarp", "BtnSAS", "BtnLights", "BtnHelp", "BtnMenu"]:
		var c := get_control(node_name)
		if c != null and (include_hidden or c.is_visible_in_tree()):
			out.append(c.get_global_rect())
	return out

func get_target_controls(include_hidden: bool = false) -> Array:
	var out: Array = []
	for node_name in ["BtnThrottleUp", "BtnThrottleDown", "BtnStage", "SteerPad", "BtnAutopilot", "BtnCamera", "BtnPause", "BtnMore", "BtnMove", "BtnFine", "BtnFore", "BtnAft", "BtnRollLeft", "BtnRollRight", "BtnMap", "BtnWarp", "BtnSAS", "BtnLights", "BtnHelp", "BtnMenu"]:
		var c := get_control(node_name)
		if c != null and (include_hidden or c.is_visible_in_tree()):
			out.append(c)
	return out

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
	return [_b(game_manager.get("is_game_active")), _b(game_manager.get("is_paused")), results_visible, controls_visible, force_visible]

func _process(delta: float) -> void:
	var sig := _visibility_signature()
	if sig != _vis_sig:
		_vis_sig = sig
		_update_visibility()
	if not visible:
		if not _touch_owner.is_empty():
			_release_all_touches()
		if not _held_actions.is_empty():
			_release_held_actions()
		return
	_update_holds(delta)
	_update_manual_dimming()
	_update_autopilot_state()
	_update_rcs_state()

func _should_show() -> bool:
	if not (force_visible or is_touch_device()):
		return false
	if not is_instance_valid(game_manager):
		return false
	if not _b(game_manager.get("is_game_active")):
		return false
	if _b(game_manager.get("is_paused")):
		return false
	var hud_now = game_manager.get("hud_controller")
	if hud_now != null and is_instance_valid(hud_now) and hud_now.has_method("is_orbit_map_open") and bool(hud_now.is_orbit_map_open()):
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
	if not _built or not is_inside_tree():
		return
	var should_show := _should_show()
	if visible != should_show:
		visible = should_show
		if not should_show:
			close_drawer()
			_release_all_touches()
			_release_held_actions()
			_manual_dim_state = -1
			_auto_state = -1
		else:
			_layout()

func close_drawer() -> void:
	drawer_open = false
	if drawer != null:
		drawer.visible = false
	_release_touches_in_drawer()

func _release_touches_in_drawer() -> void:
	var to_release: Array = []
	for index in _touch_owner.keys():
		var c = _touch_owner[index]
		if c != null and drawer != null and drawer.is_ancestor_of(c):
			to_release.append(index)
	for index in to_release:
		_end_touch(int(index))

func _update_holds(delta: float) -> void:
	if delta <= 0.0:
		return
	for index in _touch_owner.keys():
		var c = _touch_owner[index]
		if c is TouchButton:
			var b := c as TouchButton
			if b.pressed_now and b.hold_time > 0.0 and not b.hold_fired:
				b.hold_progress = clampf(b.hold_progress + delta / b.hold_time, 0.0, 1.0)
				if b.hold_progress >= 1.0:
					b.hold_fired = true
					_activate_hold(b)
				b.queue_redraw()

func _update_manual_dimming() -> void:
	var vehicle = _manual_vehicle()
	var state := 1 if vehicle != null else 0
	if state == _manual_dim_state:
		return
	_manual_dim_state = state
	for node_name in MANUAL_ACTION_BUTTONS:
		var b := _buttons.get(node_name) as TouchButton
		if b != null:
			b.dimmed = state != 1
			b.queue_redraw()

func _update_autopilot_state() -> void:
	var vehicle = _selected_vehicle()
	var on := 1 if (vehicle != null and _b(vehicle.is_autopilot)) else 0
	if on == _auto_state:
		return
	_auto_state = on
	var auto_btn := _buttons.get("BtnAutopilot") as TouchButton
	if auto_btn != null:
		auto_btn.highlighted = on == 1
		auto_btn.queue_redraw()

func _update_rcs_state() -> void:
	var vehicle = _selected_vehicle()
	var hud = game_manager.get("hud_controller") if is_instance_valid(game_manager) else null
	var adv := 1 if (hud != null and is_instance_valid(hud) and hud.has_method("is_advanced") and hud.is_advanced()) else 0
	var trans := 1 if (vehicle != null and _b(vehicle.get("rcs_translation_mode"))) else 0
	var fine := 1 if (vehicle != null and _b(vehicle.get("rcs_fine_mode"))) else 0
	var sig := (adv << 2) | (trans << 1) | fine
	if sig == _rcs_state:
		return
	_rcs_state = sig
	var manual := vehicle != null and not _b(vehicle.is_autopilot)
	var show_axis := trans == 1
	for node_name in ["BtnMove", "BtnFine", "BtnFore", "BtnAft", "BtnRollLeft", "BtnRollRight"]:
		var b := _buttons.get(node_name) as TouchButton
		if b == null:
			continue
		var vis := true
		if node_name in ["BtnFore", "BtnAft"]:
			vis = show_axis
		elif node_name == "BtnFine":
			vis = adv == 1
		elif node_name in ["BtnRollLeft", "BtnRollRight"]:
			vis = adv == 1
		b.visible = vis
		b.dimmed = not manual and node_name != "BtnMove"
		b.highlighted = (node_name == "BtnMove" and trans == 1) or (node_name == "BtnFine" and fine == 1)
		b.queue_redraw()
	if pad != null:
		pad.label_text = "MOVE" if trans == 1 else "STEER"
		pad.queue_redraw()
	if adv == 0 and fine == 1 and vehicle != null:
		vehicle.rcs_fine_mode = false

func is_in_manual_mode() -> bool:
	return _manual_vehicle() != null

# ---------------------------------------------------------------- touch dispatch

## While the More drawer is open, a tap outside the drawer and the More button
## closes it without firing whatever is underneath.
func _handle_drawer_outside_tap(global_pos: Vector2) -> bool:
	if not drawer_open or drawer == null or not drawer.visible:
		return false
	if drawer.get_global_rect().has_point(global_pos):
		return false
	var more_btn := _buttons.get("BtnMore") as Control
	if more_btn != null and more_btn.is_visible_in_tree() and more_btn.get_global_rect().has_point(global_pos):
		return false
	close_drawer()
	return true

func _find_control_at(global_pos: Vector2) -> Control:
	if drawer_open and drawer != null and drawer.visible:
		for i in range(_drawer_items.size() - 1, -1, -1):
			var item := _drawer_items[i] as Control
			if item != null and item.is_visible_in_tree() and item.get_global_rect().has_point(global_pos):
				return item
	for node_name in ["BtnPause", "BtnMore", "BtnAutopilot", "BtnCamera", "BtnThrottleDown", "BtnThrottleUp", "BtnStage", "BtnMove", "BtnFine", "BtnFore", "BtnAft", "BtnRollLeft", "BtnRollRight"]:
		var c := _buttons.get(node_name) as Control
		if c != null and c.is_visible_in_tree() and c.get_global_rect().has_point(global_pos):
			return c
	if pad != null and pad.is_visible_in_tree() and pad.get_global_rect().has_point(global_pos):
		return pad
	return null

func _input(event: InputEvent) -> void:
	if not visible or not _built:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_last_touch_msec = Time.get_ticks_msec()
		if st.pressed:
			if _handle_drawer_outside_tap(st.position):
				get_viewport().set_input_as_handled()
				return
			var c := _find_control_at(st.position)
			if c != null:
				_begin_touch(c, st.index, st.position)
				get_viewport().set_input_as_handled()
		else:
			if _touch_owner.has(st.index):
				_end_touch(st.index)
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_last_touch_msec = Time.get_ticks_msec()
		if _touch_owner.has(sd.index):
			_move_touch(sd.index, sd.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		# Touch devices synthesize mouse events after a touch: ignore those.
		if Time.get_ticks_msec() - _last_touch_msec < 600:
			return
		if mb.pressed:
			if _handle_drawer_outside_tap(mb.position):
				get_viewport().set_input_as_handled()
				return
			var c := _find_control_at(mb.position)
			if c != null:
				_begin_touch(c, MOUSE_TOUCH_INDEX, mb.position)
				get_viewport().set_input_as_handled()
		else:
			if _touch_owner.has(MOUSE_TOUCH_INDEX):
				_end_touch(MOUSE_TOUCH_INDEX)
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if _touch_owner.has(MOUSE_TOUCH_INDEX):
			var mm := event as InputEventMouseMotion
			_move_touch(MOUSE_TOUCH_INDEX, mm.position)
			get_viewport().set_input_as_handled()

func _begin_touch(control: Control, index: int, global_pos: Vector2) -> void:
	if control == null:
		return
	if _touch_owner.has(index):
		_end_touch(index)
	_touch_owner[index] = control
	if control == pad:
		pad.begin(index, global_pos - pad.global_position)
		_apply_steer_actions()
	elif control is TouchButton:
		var b := control as TouchButton
		b.touch_index = index
		b.pressed_now = true
		b.hold_progress = 0.0
		b.hold_fired = false
		if b.action_name != "":
			_set_action(b.action_name, true)
		b.queue_redraw()

func _move_touch(index: int, global_pos: Vector2) -> void:
	var control = _touch_owner.get(index)
	if control == pad:
		pad.move(index, global_pos - pad.global_position)
		_apply_steer_actions()

func _end_touch(index: int) -> void:
	if not _touch_owner.has(index):
		return
	var control = _touch_owner[index]
	_touch_owner.erase(index)
	if control == pad:
		pad.end(index)
		_apply_steer_actions()
	elif control is TouchButton:
		var b := control as TouchButton
		var was_pressed := b.pressed_now
		var hold_fired := b.hold_fired
		b.pressed_now = false
		b.touch_index = -1
		b.hold_progress = 0.0
		b.hold_fired = false
		if b.action_name != "":
			_set_action(b.action_name, false)
		b.queue_redraw()
		if b.action_name == "" and was_pressed and not hold_fired and b.hold_time <= 0.0:
			_activate_tap(b)

func _release_all_touches() -> void:
	var indices: Array = _touch_owner.keys()
	for index in indices:
		var control = _touch_owner[index]
		_touch_owner.erase(index)
		if control == pad:
			pad.end(int(index))
		elif control is TouchButton:
			var b := control as TouchButton
			b.pressed_now = false
			b.touch_index = -1
			b.hold_progress = 0.0
			b.hold_fired = false
			b.queue_redraw()
	_release_all_steering()
	for action in _held_actions.keys():
		if InputMap.has_action(str(action)):
			Input.action_release(str(action))
	_held_actions.clear()

## Test helpers: press/release a named control with a touch index.
func simulate_press(node_name: String, index: int = 0) -> bool:
	var c := get_control(node_name)
	if c == null or not c.is_visible_in_tree():
		return false
	_begin_touch(c, index, c.get_global_rect().get_center())
	return true

func simulate_release(node_name: String, index: int = 0) -> bool:
	if not _touch_owner.has(index):
		return false
	var c = _touch_owner[index]
	if c == null or (c != null and c.name != node_name):
		return false
	_end_touch(index)
	return true

func simulate_tap(node_name: String, index: int = 0) -> bool:
	if not simulate_press(node_name, index):
		return false
	return simulate_release(node_name, index)

func simulate_pad_drag(index: int, normalized: Vector2) -> void:
	if pad == null:
		return
	var max_r := minf(pad.size.x, pad.size.y) * 0.5 * 0.62
	var local := pad.size * 0.5 + normalized.clamp(Vector2(-1, -1), Vector2(1, 1)) * max_r
	var global_pos := pad.global_position + local
	if not _touch_owner.has(index):
		_begin_touch(pad, index, global_pos)
	else:
		_move_touch(index, global_pos)

func simulate_release_all() -> void:
	_release_all_touches()

# ---------------------------------------------------------------- actions

func get_action_count(node_name: String) -> int:
	return int(action_counts.get(node_name, 0))

func _record_action(node_name: String) -> void:
	action_counts[node_name] = int(action_counts.get(node_name, 0)) + 1

func _activate_tap(control: Control) -> void:
	if control == null:
		return
	var node_name := str(control.name)
	_record_action(node_name)
	HapticsScript.tap()
	if AudioManager.instance != null:
		AudioManager.instance.play_event("ui.tap")
	match node_name:
		"BtnThrottleUp":
			_on_throttle_up_pressed()
		"BtnThrottleDown":
			_on_throttle_down_pressed()
		"BtnAutopilot":
			_on_autopilot_pressed()
		"BtnCamera":
			_on_camera_pressed()
		"BtnPause":
			_on_pause_pressed()
		"BtnMove":
			_on_move_pressed()
		"BtnFine":
			_on_fine_pressed()
		"BtnMore":
			_on_more_pressed()
		"BtnMap":
			close_drawer()
			_on_map_pressed()
		"BtnWarp":
			close_drawer()
			_on_warp_pressed()
		"BtnSAS":
			close_drawer()
			_on_sas_pressed()
		"BtnLights":
			close_drawer()
			_on_lights_pressed()
		"BtnHelp":
			close_drawer()
			_on_help_pressed()
		"BtnMenu":
			close_drawer()
			_on_menu_pressed()

func _activate_hold(control: Control) -> void:
	if control == null:
		return
	var node_name := str(control.name)
	_record_action(node_name)
	HapticsScript.staging()
	if AudioManager.instance != null:
		AudioManager.instance.play_event("ui.tap")
	if node_name == "BtnStage":
		_on_stage_pressed()

func _can_act() -> bool:
	if not is_instance_valid(game_manager):
		return false
	return _b(game_manager.get("is_game_active")) and not _b(game_manager.get("is_paused"))

func _selected_vehicle():
	if not is_instance_valid(game_manager):
		return null
	var vehicle = game_manager.get("selected_vehicle")
	if vehicle != null and is_instance_valid(vehicle):
		return vehicle
	return null

func _manual_vehicle():
	var vehicle = _selected_vehicle()
	if vehicle == null or _b(vehicle.is_autopilot):
		return null
	return vehicle

func _notify(text: String) -> void:
	if not is_instance_valid(game_manager):
		return
	var hud = game_manager.get("hud_controller")
	if hud != null and is_instance_valid(hud) and hud.has_method("show_notification"):
		hud.show_notification(text, 2.5)

func _release_held_actions() -> void:
	for action in _held_actions.keys():
		if InputMap.has_action(str(action)):
			Input.action_release(str(action))
	_held_actions.clear()

func _release_all_steering() -> void:
	for action in STEER_ACTIONS + TRANSLATE_ACTIONS + HOLD_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)
	_held_actions.clear()
	if pad != null:
		pad.active_index = -1
		pad.stick = Vector2.ZERO
		pad.queue_redraw()

func _set_action(action: String, active: bool) -> void:
	if not InputMap.has_action(action):
		return
	if active:
		if not _held_actions.has(action):
			_held_actions[action] = true
			Input.action_press(action)
	elif _held_actions.has(action):
		_held_actions.erase(action)
		Input.action_release(action)

func _on_pad_vector_changed(v: Vector2) -> void:
	var vehicle = _selected_vehicle()
	var translate := vehicle != null and _b(vehicle.get("rcs_translation_mode"))
	if translate:
		_set_action("translate_fore", v.y < -0.28)
		_set_action("translate_aft", v.y > 0.28)
		_set_action("translate_left", v.x < -0.28)
		_set_action("translate_right", v.x > 0.28)
		for action in STEER_ACTIONS:
			_set_action(action, false)
	else:
		_set_action("pitch_up", v.y < -0.28)
		_set_action("pitch_down", v.y > 0.28)
		_set_action("yaw_left", v.x < -0.28)
		_set_action("yaw_right", v.x > 0.28)
		for action in TRANSLATE_ACTIONS:
			if not _is_axis_held_by_button(action):
				_set_action(action, false)

func _is_axis_held_by_button(action: String) -> bool:
	for c in _touch_owner.values():
		if c is TouchButton and (c as TouchButton).action_name == action:
			return true
	return false

func _apply_steer_actions() -> void:
	_on_pad_vector_changed(pad.stick if pad != null else Vector2.ZERO)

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

func _on_stage_pressed() -> void:
	if not _can_act():
		return
	# request_stage() already shows the lock/already-separated message on the HUD.
	if game_manager.has_method("request_stage"):
		game_manager.request_stage()
	elif game_manager.has_method("_on_stage_notification"):
		_notify("Stage separation is automatic at target altitude and speed")

func _on_camera_pressed() -> void:
	if not _can_act():
		return
	var cam = game_manager.get("camera_controller")
	if cam != null and is_instance_valid(cam):
		cam.cycle_camera_mode()
		var hud = game_manager.get("hud_controller")
		if hud != null and is_instance_valid(hud):
			hud.camera_mode_text = cam.get_mode_name()

func _on_autopilot_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _selected_vehicle()
	if vehicle == null:
		return
	vehicle.cmd_pitch = 0.0
	vehicle.cmd_yaw = 0.0
	vehicle.cmd_roll = 0.0
	vehicle.cmd_translation = Vector3.ZERO
	vehicle.is_autopilot = not vehicle.is_autopilot
	_auto_state = -1
	_manual_dim_state = -1
	_rcs_state = -1
	_notify("%s Autopilot: %s" % [vehicle.vehicle_name, "ON" if vehicle.is_autopilot else "MANUAL"])

func _on_move_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _manual_vehicle()
	if vehicle == null:
		return
	vehicle.rcs_translation_mode = not _b(vehicle.rcs_translation_mode)
	vehicle.cmd_translation = Vector3.ZERO
	_release_all_steering()
	_rcs_state = -1
	_notify("RCS: %s" % ("MOVE" if vehicle.rcs_translation_mode else "ROTATE"))

func _on_fine_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _manual_vehicle()
	if vehicle == null:
		return
	var hud = game_manager.get("hud_controller") if is_instance_valid(game_manager) else null
	if hud == null or not hud.has_method("is_advanced") or not hud.is_advanced():
		return
	vehicle.rcs_fine_mode = not _b(vehicle.rcs_fine_mode)
	_rcs_state = -1
	_notify("RCS FINE: %s" % ("ON (20%)" if vehicle.rcs_fine_mode else "OFF"))

func _on_sas_pressed() -> void:
	if not _can_act():
		return
	var vehicle = _selected_vehicle()
	if vehicle == null:
		return
	vehicle.is_manual_attitude_assist = not vehicle.is_manual_attitude_assist
	_notify("Attitude Assist (SAS): %s" % ("ON" if vehicle.is_manual_attitude_assist else "OFF"))

func _on_pause_pressed() -> void:
	if not is_instance_valid(game_manager):
		return
	if not _b(game_manager.get("is_game_active")):
		return
	_release_all_touches()
	close_drawer()
	if game_manager.has_method("toggle_pause"):
		game_manager.toggle_pause()

func _on_more_pressed() -> void:
	if not _can_act():
		return
	drawer_open = not drawer_open
	if drawer != null:
		drawer.visible = drawer_open
	if not drawer_open:
		_release_touches_in_drawer()
	_layout()

func _on_map_pressed() -> void:
	var hud = game_manager.get("hud_controller") if is_instance_valid(game_manager) else null
	# Before staging an orbit mission has no real OrbitalSession yet; keep the
	# legacy minimap toggle there (round 14b preview session is HUD-only).
	if hud != null and is_instance_valid(hud) and hud.get("orbit_session") == null and hud.has_method("toggle_map"):
		var shown_legacy = hud.toggle_map()
		_notify("Map shown" if shown_legacy else "Map hidden")
		return
	if is_instance_valid(game_manager) and game_manager.has_method("toggle_orbit_map"):
		var shown_orbit = game_manager.toggle_orbit_map()
		_notify("Map shown" if shown_orbit else "Map hidden")
		return
	if hud != null and is_instance_valid(hud) and hud.has_method("toggle_map"):
		var shown = hud.toggle_map()
		_notify("Map shown" if shown else "Map hidden")

func _on_warp_pressed() -> void:
	if not _can_act():
		return
	if game_manager.has_method("cycle_time_warp"):
		game_manager.cycle_time_warp()
	else:
		_notify("Warp is not available")

func _on_lights_pressed() -> void:
	if not _can_act():
		return
	if game_manager.has_method("toggle_lights"):
		var on = game_manager.toggle_lights()
		_notify("Lights on" if on else "Lights off")
	else:
		_notify("Lights toggled")

func _on_help_pressed() -> void:
	if not is_instance_valid(game_manager):
		return
	var menu = game_manager.get("menu_controller")
	if menu != null and is_instance_valid(menu) and menu.has_method("show_help_article"):
		menu.show_help_article("controls_flight")
	elif menu != null and is_instance_valid(menu) and menu.has_method("show_controls"):
		menu.show_controls(true)

func _on_menu_pressed() -> void:
	if not _can_act():
		return
	close_drawer()
	if game_manager.has_method("toggle_pause"):
		game_manager.toggle_pause()
