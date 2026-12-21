class_name Motion
extends RefCounted
## Round 11 UI motion helper. One Motion per visual node, one tween at a time.
## Tokens and recipes follow round11-ui-research.md section 2. Reduced motion
## snaps scales and turns slides/rises/bounces into 90-120 ms fades while
## keeping a slight press tint.

const HapticsScript = preload("res://scripts/haptics.gd")

# Tokens (ms).
const MICRO_MS := 100
const SHORT_MS := 180
const MEDIUM_MS := 280
const LONG_MS := 450
const SCENE_MS := 900

# Button hover.
const HOVER_SCALE := 1.04
const HOVER_BRIGHTEN := 0.06
const HOVER_MS := 140
const HOVER_OUT_MS := 140
const HOVER_TRANS := Tween.TRANS_QUAD
const HOVER_EASE := Tween.EASE_OUT

# Button press / release.
const PRESS_SCALE := 0.95
const PRESS_DARKEN := 0.08
const PRESS_MS := 70
const RELEASE_MS := 180
const RELEASE_PEAK_SCALE := 1.03
const PRESS_TRANS := Tween.TRANS_QUAD
const PRESS_EASE := Tween.EASE_OUT
const RELEASE_TRANS := Tween.TRANS_BACK
const RELEASE_EASE := Tween.EASE_OUT

# Cards.
const CARD_HOVER_LIFT_PX := -4.0
const CARD_BORDER_SOLAR := 0.40
const CARD_HOVER_IN_MS := 160
const CARD_HOVER_OUT_MS := 120
const CARD_HOVER_TRANS := Tween.TRANS_QUAD
const CARD_HOVER_EASE := Tween.EASE_OUT
const CARD_ENTRY_RISE_PX := 14.0
const CARD_ENTRY_MS := 240
const CARD_STAGGER_MS := 40
const CARD_STAGGER_MAX := 7
const CARD_ENTRY_TRANS := Tween.TRANS_CUBIC
const CARD_ENTRY_EASE := Tween.EASE_OUT

# Panels and sheets.
const PANEL_SLIDE_PX := 28.0
const PANEL_IN_MS := 240
const BACKDROP_FADE_MS := 160
const PANEL_OUT_MS := 180
const PANEL_TRANS := Tween.TRANS_CUBIC
const PANEL_EASE := Tween.EASE_OUT

# Tabs.
const TAB_SLIDE_MS := 200
const TAB_FADE_MS := 140
const TAB_TRANS := Tween.TRANS_CUBIC
const TAB_EASE := Tween.EASE_OUT

# HUD.
const HUD_PULSE_SCALE := 1.08
const HUD_PULSE_MS := 180
const BAR_MS := 220
const BAR_TRANS := Tween.TRANS_QUAD
const BAR_EASE := Tween.EASE_OUT
const ALERT_SLIDE_PX := 16.0
const ALERT_IN_MS := 200
const ALERT_TRANS := Tween.TRANS_CUBIC
const ALERT_EASE := Tween.EASE_OUT

# Selection and ripple.
const CHECK_PEAK_SCALE := 1.15
const CHECK_MS := 180
const CHECK_TRANS := Tween.TRANS_BACK
const CHECK_EASE := Tween.EASE_OUT
const RIPPLE_SCALE := 1.2
const RIPPLE_MS := 250
const RIPPLE_TRANS := Tween.TRANS_QUAD
const RIPPLE_EASE := Tween.EASE_OUT
const POP_MS := 180

# Reduced motion.
const REDUCED_MIN_MS := 90
const REDUCED_FADE_MS := 110
const REDUCED_MAX_MS := 120
const REDUCED_PRESS_TINT := 0.06

const SOLAR := Color(1.0, 0.705882, 0.329412, 1.0)

## Global reduced-motion flag, synced from SettingsStore.reduce_motion().
static var reduced: bool = false

## One rounded, clipped touch ripple. Expands 0 -> 1.2x radius and fades 250 ms.
class Ripple extends Control:
	var progress: float = 1.0
	var origin: Vector2 = Vector2.ZERO
	var radius: float = 48.0
	var tint: Color = Color(1.0, 1.0, 1.0, 0.22)
	var duration_ms: int = 250
	var _tween: Tween = null

	func _init() -> void:
		name = "MotionRipple"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func play(pos: Vector2, rad: float = 48.0, col: Color = Color(1.0, 1.0, 1.0, 0.22)) -> void:
		origin = pos
		radius = maxf(4.0, rad)
		tint = col
		progress = 0.0
		queue_redraw()
		if _tween != null and _tween.is_valid():
			_tween.kill()
		if not is_inside_tree():
			return
		_tween = create_tween()
		_tween.tween_method(_set_progress, 0.0, 1.0, float(duration_ms) / 1000.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.finished.connect(func() -> void:
			progress = 1.0
			queue_redraw())

	func _set_progress(v: float) -> void:
		progress = v
		queue_redraw()

	func _rounded_rect_poly(rect: Rect2, rad: float, steps: int = 5) -> PackedVector2Array:
		var pts := PackedVector2Array()
		var r := clampf(rad, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
		var corners := [
			[Vector2(rect.position.x + rect.size.x - r, rect.position.y + r), -PI * 0.5, 0.0],
			[Vector2(rect.position.x + rect.size.x - r, rect.position.y + rect.size.y - r), 0.0, PI * 0.5],
			[Vector2(rect.position.x + r, rect.position.y + rect.size.y - r), PI * 0.5, PI],
			[Vector2(rect.position.x + r, rect.position.y + r), PI, PI * 1.5],
		]
		for c in corners:
			var center: Vector2 = c[0]
			var a0: float = float(c[1])
			var a1: float = float(c[2])
			for i in range(steps + 1):
				var a := lerpf(a0, a1, float(i) / float(steps))
				pts.append(center + Vector2(cos(a), sin(a)) * r)
		return pts

	func _draw() -> void:
		if progress <= 0.0 or progress >= 1.0:
			return
		if size.x <= 1.0 or size.y <= 1.0:
			return
		var clip := _rounded_rect_poly(Rect2(Vector2.ZERO, size), 12.0, 5)
		var rad := radius * 1.2 * progress
		var circle := PackedVector2Array()
		var segs := 32
		for i in segs:
			var a := TAU * float(i) / float(segs)
			circle.append(origin + Vector2(cos(a), sin(a)) * rad)
		var pieces := Geometry2D.intersect_polygons(circle, clip)
		var a_col := clampf(1.0 - progress, 0.0, 1.0)
		for piece in pieces:
			if piece.size() >= 3:
				draw_colored_polygon(piece, Color(tint.r, tint.g, tint.b, tint.a * a_col))

var visual: Control = null
var tween: Tween = null
var ripple: Ripple = null
var is_card: bool = false
var ripple_count: int = 0
var last_press_ms: int = 0
var _rest_modulate: Color = Color.WHITE
var _pointer_local: Vector2 = Vector2.ZERO
var _has_pointer: bool = false
var _base_y_valid: bool = false
var _base_y: float = 0.0
var _orig_style: StyleBox = null
var _hover_style: StyleBoxFlat = null
var _card_hovered: bool = false

func _init(node: Control = null) -> void:
	if node != null:
		bind(node)

func bind(node: Control) -> void:
	visual = node
	if visual == null:
		return
	_rest_modulate = visual.modulate
	if not visual.resized.is_connected(_update_pivot):
		visual.resized.connect(_update_pivot)
	_update_pivot()

func _update_pivot() -> void:
	if visual != null and is_instance_valid(visual):
		visual.pivot_offset = visual.size * 0.5

func _ready_visual() -> bool:
	return visual != null and is_instance_valid(visual)

func _can_tween() -> bool:
	return _ready_visual() and visual.is_inside_tree()

func kill() -> void:
	if tween != null and tween.is_valid():
		tween.kill()
	tween = null

static func _sec(ms: int) -> float:
	return float(ms) / 1000.0

## Reduced motion: slides/rises/bounces become 90-120 ms fades.
static func reduced_duration_ms(ms: int) -> int:
	if not reduced:
		return ms
	return clampi(ms, REDUCED_MIN_MS, REDUCED_MAX_MS)

static func reduced_fade_seconds(ms: int = REDUCED_FADE_MS) -> float:
	return float(clampi(ms, REDUCED_MIN_MS, REDUCED_MAX_MS)) / 1000.0

static func set_reduced(value: bool) -> void:
	reduced = value

static func is_reduced() -> bool:
	return reduced

func _new_tween() -> Tween:
	kill()
	if not _can_tween():
		return null
	tween = visual.create_tween()
	return tween

func to_scale(target: Vector2, dur_ms: int = SHORT_MS, trans: int = Tween.TRANS_QUAD, ease_type: int = Tween.EASE_OUT, delay: float = 0.0) -> Tween:
	if not _ready_visual():
		return null
	kill()
	_update_pivot()
	if reduced:
		visual.scale = target
		return null
	var t := _new_tween()
	if t == null:
		visual.scale = target
		return null
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(visual, "scale", target, _sec(dur_ms)).set_trans(trans).set_ease(ease_type)
	return t

func fade(to_alpha: float, dur_ms: int = SHORT_MS, delay: float = 0.0) -> Tween:
	if not _ready_visual():
		return null
	kill()
	var use_ms := dur_ms
	if reduced:
		use_ms = reduced_duration_ms(dur_ms)
	var t := _new_tween()
	if t == null:
		visual.modulate.a = to_alpha
		return null
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(visual, "modulate:a", to_alpha, _sec(use_ms)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return t

func _scale_target(v: float) -> Vector2:
	return Vector2.ONE if (visual != null and visual.has_meta("no_scale")) else Vector2.ONE * v

func hover_in() -> void:
	if not _ready_visual():
		return
	kill()
	_update_pivot()
	_rest_modulate = visual.modulate
	if reduced:
		visual.scale = Vector2.ONE
		visual.modulate = Color(_rest_modulate.r * (1.0 + REDUCED_PRESS_TINT * 0.5), _rest_modulate.g * (1.0 + REDUCED_PRESS_TINT * 0.5), _rest_modulate.b * (1.0 + REDUCED_PRESS_TINT * 0.5), _rest_modulate.a)
		return
	var t := _new_tween()
	if t == null:
		return
	var col := Color(_rest_modulate.r * (1.0 + HOVER_BRIGHTEN), _rest_modulate.g * (1.0 + HOVER_BRIGHTEN), _rest_modulate.b * (1.0 + HOVER_BRIGHTEN), _rest_modulate.a)
	t.set_parallel(true)
	t.tween_property(visual, "scale", _scale_target(HOVER_SCALE), _sec(HOVER_MS)).set_trans(HOVER_TRANS).set_ease(HOVER_EASE)
	t.tween_property(visual, "modulate", col, _sec(HOVER_MS)).set_trans(HOVER_TRANS).set_ease(HOVER_EASE)

func hover_out() -> void:
	if not _ready_visual():
		return
	kill()
	_update_pivot()
	if reduced:
		visual.scale = Vector2.ONE
		visual.modulate = _rest_modulate
		return
	var t := _new_tween()
	if t == null:
		return
	t.set_parallel(true)
	t.tween_property(visual, "scale", Vector2.ONE, _sec(HOVER_OUT_MS)).set_trans(HOVER_TRANS).set_ease(HOVER_EASE)
	t.tween_property(visual, "modulate", _rest_modulate, _sec(HOVER_OUT_MS)).set_trans(HOVER_TRANS).set_ease(HOVER_EASE)

func press_down() -> void:
	if not _ready_visual():
		return
	kill()
	_update_pivot()
	last_press_ms = PRESS_MS
	if reduced:
		visual.scale = Vector2.ONE
		visual.modulate = Color(_rest_modulate.r * (1.0 - REDUCED_PRESS_TINT), _rest_modulate.g * (1.0 - REDUCED_PRESS_TINT), _rest_modulate.b * (1.0 - REDUCED_PRESS_TINT), _rest_modulate.a)
		return
	var t := _new_tween()
	if t == null:
		return
	var col := Color(_rest_modulate.r * (1.0 - PRESS_DARKEN), _rest_modulate.g * (1.0 - PRESS_DARKEN), _rest_modulate.b * (1.0 - PRESS_DARKEN), _rest_modulate.a)
	t.set_parallel(true)
	t.tween_property(visual, "scale", _scale_target(PRESS_SCALE), _sec(PRESS_MS)).set_trans(PRESS_TRANS).set_ease(PRESS_EASE)
	t.tween_property(visual, "modulate", col, _sec(PRESS_MS)).set_trans(PRESS_TRANS).set_ease(PRESS_EASE)

func release() -> void:
	if not _ready_visual():
		return
	kill()
	_update_pivot()
	if reduced:
		visual.scale = Vector2.ONE
		var tr := _new_tween()
		if tr != null:
			tr.tween_property(visual, "modulate", _rest_modulate, reduced_fade_seconds(MICRO_MS)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			visual.modulate = _rest_modulate
		return
	var t := _new_tween()
	if t == null:
		return
	# Release to 1.03 then 1.0 over 180 ms total, TRANS_BACK on the bounce.
	t.tween_property(visual, "scale", _scale_target(RELEASE_PEAK_SCALE), 0.07).set_trans(RELEASE_TRANS).set_ease(RELEASE_EASE)
	t.tween_property(visual, "scale", Vector2.ONE, _sec(RELEASE_MS - 70)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(visual, "modulate", _rest_modulate, _sec(RELEASE_MS - 70)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## Selection check / placement pop: scale 1.0 -> 1.15 -> 1.0 over 180 ms BACK/OUT.
func selection_pop(delay: float = 0.0) -> Tween:
	if not _ready_visual():
		return null
	kill()
	_update_pivot()
	if reduced:
		visual.scale = Vector2.ONE
		return null
	var t := _new_tween()
	if t == null:
		return null
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(visual, "scale", Vector2.ONE * CHECK_PEAK_SCALE, _sec(CHECK_MS) * 0.5).set_trans(CHECK_TRANS).set_ease(CHECK_EASE)
	t.tween_property(visual, "scale", Vector2.ONE, _sec(CHECK_MS) * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return t

## HUD value pulse: 1.0 -> 1.08 -> 1.0 over 180 ms.
func pulse() -> Tween:
	if not _ready_visual():
		return null
	kill()
	_update_pivot()
	if reduced:
		visual.scale = Vector2.ONE
		return null
	var t := _new_tween()
	if t == null:
		return null
	t.tween_property(visual, "scale", Vector2.ONE * HUD_PULSE_SCALE, _sec(HUD_PULSE_MS) * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(visual, "scale", Vector2.ONE, _sec(HUD_PULSE_MS) * 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return t

## Card entry: fade 0 -> 1 and rise 14 px over 240 ms CUBIC/OUT.
func enter(from_y: float = CARD_ENTRY_RISE_PX, delay: float = 0.0, dur_ms: int = CARD_ENTRY_MS) -> Tween:
	if not _ready_visual():
		return null
	kill()
	_update_pivot()
	if not _base_y_valid:
		_base_y = visual.position.y
		_base_y_valid = true
	_rest_modulate = visual.modulate
	var rest_a := maxf(_rest_modulate.a, 0.99)
	if reduced:
		visual.position.y = _base_y
		visual.modulate.a = 0.0
		var tr := _new_tween()
		if tr == null:
			visual.modulate.a = rest_a
			return null
		if delay > 0.0:
			tr.tween_interval(minf(delay, 0.12))
		tr.tween_property(visual, "modulate:a", rest_a, reduced_fade_seconds(CARD_ENTRY_MS)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tr.finished.connect(func() -> void:
			_base_y_valid = false)
		return tr
	visual.position.y = _base_y + from_y
	visual.modulate.a = 0.0
	var t := _new_tween()
	if t == null:
		visual.position.y = _base_y
		visual.modulate.a = rest_a
		return null
	if delay > 0.0:
		t.tween_interval(delay)
	t.set_parallel(true)
	t.tween_property(visual, "modulate:a", rest_a, _sec(dur_ms)).set_trans(CARD_ENTRY_TRANS).set_ease(CARD_ENTRY_EASE)
	t.tween_property(visual, "position:y", _base_y, _sec(dur_ms)).set_trans(CARD_ENTRY_TRANS).set_ease(CARD_ENTRY_EASE)
	t.finished.connect(func() -> void:
		visual.position.y = _base_y
		_base_y_valid = false)
	return t

## Panel/sheet slide 28 px + fade 240 ms; optional backdrop fade 160 ms.
func slide_in(offset: Vector2 = Vector2(PANEL_SLIDE_PX, 0.0), dur_ms: int = PANEL_IN_MS, backdrop: CanvasItem = null, backdrop_ms: int = BACKDROP_FADE_MS) -> Tween:
	if not _ready_visual():
		return null
	kill()
	_update_pivot()
	if backdrop != null and is_instance_valid(backdrop):
		var bm := ensure(backdrop)
		bm.fade(backdrop.modulate.a if backdrop.modulate.a > 0.0 else 1.0, backdrop_ms)
	if not _base_y_valid:
		_base_y = visual.position.y
		_base_y_valid = true
	_rest_modulate = visual.modulate
	var rest_a := maxf(_rest_modulate.a, 0.99)
	if reduced:
		visual.modulate.a = 0.0
		var tr := _new_tween()
		if tr == null:
			visual.modulate.a = rest_a
			return null
		tr.tween_property(visual, "modulate:a", rest_a, reduced_fade_seconds(dur_ms)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tr.finished.connect(func() -> void:
			_base_y_valid = false)
		return tr
	var base_pos := visual.position
	visual.position = base_pos + offset
	visual.modulate.a = 0.0
	var t := _new_tween()
	if t == null:
		visual.position = base_pos
		visual.modulate.a = rest_a
		return null
	t.set_parallel(true)
	t.tween_property(visual, "modulate:a", rest_a, _sec(dur_ms)).set_trans(PANEL_TRANS).set_ease(PANEL_EASE)
	t.tween_property(visual, "position", base_pos, _sec(dur_ms)).set_trans(PANEL_TRANS).set_ease(PANEL_EASE)
	t.finished.connect(func() -> void:
		if is_instance_valid(visual):
			visual.position = base_pos
			_base_y_valid = false)
	return t

## Card hover: lift -4 px, border to solar 40%, 160 ms in / 120 ms out.
func card_hover_in() -> void:
	if not _ready_visual():
		return
	_card_hovered = true
	kill()
	_update_pivot()
	if not _base_y_valid:
		_base_y = visual.position.y
		_base_y_valid = true
	_rest_modulate = visual.modulate
	_apply_card_border(true)
	if reduced:
		visual.scale = Vector2.ONE
		visual.modulate = Color(_rest_modulate.r * (1.0 + REDUCED_PRESS_TINT * 0.5), _rest_modulate.g * (1.0 + REDUCED_PRESS_TINT * 0.5), _rest_modulate.b * (1.0 + REDUCED_PRESS_TINT * 0.5), _rest_modulate.a)
		return
	var t := _new_tween()
	if t == null:
		return
	var col := Color(_rest_modulate.r * (1.0 + HOVER_BRIGHTEN * 0.5), _rest_modulate.g * (1.0 + HOVER_BRIGHTEN * 0.5), _rest_modulate.b * (1.0 + HOVER_BRIGHTEN * 0.5), _rest_modulate.a)
	t.set_parallel(true)
	t.tween_property(visual, "scale", _scale_target(HOVER_SCALE), _sec(CARD_HOVER_IN_MS)).set_trans(CARD_HOVER_TRANS).set_ease(CARD_HOVER_EASE)
	t.tween_property(visual, "modulate", col, _sec(CARD_HOVER_IN_MS)).set_trans(CARD_HOVER_TRANS).set_ease(CARD_HOVER_EASE)
	t.tween_property(visual, "position:y", _base_y + CARD_HOVER_LIFT_PX, _sec(CARD_HOVER_IN_MS)).set_trans(CARD_HOVER_TRANS).set_ease(CARD_HOVER_EASE)

func card_hover_out() -> void:
	if not _ready_visual():
		return
	_card_hovered = false
	kill()
	_update_pivot()
	_apply_card_border(false)
	if reduced:
		visual.scale = Vector2.ONE
		visual.modulate = _rest_modulate
		return
	var t := _new_tween()
	if t == null:
		return
	t.set_parallel(true)
	t.tween_property(visual, "scale", Vector2.ONE, _sec(CARD_HOVER_OUT_MS)).set_trans(CARD_HOVER_TRANS).set_ease(CARD_HOVER_EASE)
	t.tween_property(visual, "modulate", _rest_modulate, _sec(CARD_HOVER_OUT_MS)).set_trans(CARD_HOVER_TRANS).set_ease(CARD_HOVER_EASE)
	t.tween_property(visual, "position:y", _base_y, _sec(CARD_HOVER_OUT_MS)).set_trans(CARD_HOVER_TRANS).set_ease(CARD_HOVER_EASE)
	t.finished.connect(func() -> void:
		_base_y_valid = false)

func _apply_card_border(active: bool) -> void:
	if not (visual is Button):
		return
	var btn := visual as Button
	if active:
		if _orig_style == null:
			_orig_style = btn.get_theme_stylebox("normal")
		if _orig_style is StyleBoxFlat:
			var sb := (_orig_style as StyleBoxFlat).duplicate() as StyleBoxFlat
			var base_border: Color = sb.border_color
			sb.border_color = Color(
				lerpf(base_border.r, SOLAR.r, CARD_BORDER_SOLAR),
				lerpf(base_border.g, SOLAR.g, CARD_BORDER_SOLAR),
				lerpf(base_border.b, SOLAR.b, CARD_BORDER_SOLAR),
				maxf(base_border.a, 0.85))
			sb.set_border_width_all(maxi(sb.border_width_top, 1))
			_hover_style = sb
			btn.add_theme_stylebox_override("normal", sb)
	else:
		if _orig_style != null and btn.has_theme_stylebox_override("normal"):
			btn.add_theme_stylebox_override("normal", _orig_style)
		_orig_style = null
		_hover_style = null

func _on_button_down() -> void:
	press_down()
	if ripple != null and is_instance_valid(ripple):
		ripple_count += 1
		var center := _pointer_local if _has_pointer else ripple.size * 0.5
		ripple.play(center, maxf(ripple.size.x, ripple.size.y) * 0.55, Color(1.0, 0.86, 0.66, 0.24))
	if visual != null:
		visual.set_meta("ripple_count", ripple_count)

func _on_button_up() -> void:
	release()

func _on_pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_pointer_local = mb.position
		_has_pointer = mb.pressed
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_pointer_local = st.position
		_has_pointer = st.pressed

## Ensures a Motion helper exists on a node (for custom transitions).
static func ensure(node: Control) -> RefCounted:
	if node == null:
		return null
	if node.has_meta("motion") and node.get_meta("motion") is Motion:
		return node.get_meta("motion") as Motion
	var m = load("res://scripts/motion.gd").new(node)
	node.set_meta("motion", m)
	return m

## Wires pointer hover, press tint/scale, touch ripple and optional card hover.
static func attach_button(btn: BaseButton, opts: Dictionary = {}) -> RefCounted:
	if btn == null:
		return null
	if btn.has_meta("motion") and btn.get_meta("motion") is Motion:
		return btn.get_meta("motion") as Motion
	var ctrl := btn as Control
	var m = load("res://scripts/motion.gd").new(ctrl)
	btn.set_meta("motion", m)
	m.is_card = bool(opts.get("card", false))
	var rip := Ripple.new()
	ctrl.add_child(rip)
	m.ripple = rip
	if not btn.gui_input.is_connected(m._on_pointer):
		btn.gui_input.connect(m._on_pointer)
	if not btn.mouse_entered.is_connected(m._hover_signal_in):
		btn.mouse_entered.connect(m._hover_signal_in)
	if not btn.mouse_exited.is_connected(m._hover_signal_out):
		btn.mouse_exited.connect(m._hover_signal_out)
	if not btn.button_down.is_connected(m._on_button_down):
		btn.button_down.connect(m._on_button_down)
	if not btn.button_up.is_connected(m._on_button_up):
		btn.button_up.connect(m._on_button_up)
	var haptic := bool(opts.get("haptic", false))
	if haptic and not btn.pressed.is_connected(m._haptic_pressed):
		btn.pressed.connect(m._haptic_pressed)
	return m

func _hover_signal_in() -> void:
	if is_card:
		card_hover_in()
	else:
		hover_in()

func _hover_signal_out() -> void:
	if is_card:
		card_hover_out()
	else:
		hover_out()

func _haptic_pressed() -> void:
	HapticsScript.tap()

## Attaches motion to every BaseButton under root (once per node).
static func attach_tree(root: Node, opts: Dictionary = {}) -> int:
	if root == null:
		return 0
	var count := 0
	var nodes: Array = []
	if root is BaseButton:
		nodes.append(root)
	nodes.append_array(root.find_children("*", "BaseButton", true, false))
	for n in nodes:
		if n is BaseButton and not n.has_meta("motion"):
			attach_button(n as BaseButton, opts)
			count += 1
	return count

## Card stagger delay for index (stagger 40 ms, max 7 animated items).
static func stagger_delay(index: int) -> float:
	return float(clampi(index, 0, CARD_STAGGER_MAX - 1) * CARD_STAGGER_MS) / 1000.0

## Attach a card-style Button with card hover plus press feedback.
static func attach_card(btn: BaseButton) -> RefCounted:
	return attach_button(btn, {"card": true, "haptic": true})
