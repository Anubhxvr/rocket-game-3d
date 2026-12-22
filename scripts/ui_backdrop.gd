extends Control
## Round 11 baked blurred Earth backdrop with slow orbital sprites and pointer /
## touch parallax. One baked plate (no runtime screen blur). Tier rules:
##   Low      - base plate, no parallax, 2 satellites at 30 fps updates.
##   Balanced - base plate, 4 satellites, pointer + touch parallax.
##   High     - higher-res plate + additive cloud-glow band, full motion.
## Pauses drift while a sheet, Help, pause menu, results or focus loss is active.

const QualityTierScript = preload("res://scripts/quality_tier.gd")
const MotionScript = preload("res://scripts/motion.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")

const PLATE_BASE := "res://assets/ui/earth_backdrop.webp"
const PLATE_PHONE := "res://assets/ui/earth_backdrop_phone.webp"
const PLATE_HIGH := "res://assets/ui/earth_backdrop_high.webp"

const PLATE_SCALE := 1.07
const PHONE_PLATE_ASPECT := 2.0
const EARTH_DRIFT_PX := 8.0
const EARTH_DRIFT_PERIOD := 60.0
const PARALLAX_FAR_PX := 2.6
const PARALLAX_NEAR_PX := 8.0
const TOUCH_PARALLAX_PX := 4.0
const PARALLAX_SMOOTH := 6.0
# R1: menu backdrops no longer draw blue satellite placeholders on any screen.
const SATELLITE_MAX := 0
const SATELLITE_LOW_COUNT := 0
const LOW_UPDATE_HZ := 30.0
const LOW_UPDATE_STEP := 1.0 / 30.0
const ROCKET_PERIOD_S := 32.0
const ROCKET_RISE_FRACTION := 0.16
const BEACON_HZ := 1.0
const DRAW_CALL_BUDGET := 12
const SATELLITE_PERIODS := [52.0, 68.0, 78.0, 44.0]
const SATELLITE_ANGLES_DEG := [8.0, -12.0, 14.0, -6.0]
const SATELLITE_BASE_FRAC := [0.23, 0.34, 0.18, 0.42]
const SATELLITE_PHASE := [0.05, 0.42, 0.68, 0.24]
const SATELLITE_SCALE := [0.9, 1.05, 0.8, 0.95]

class PlateView extends Control:
	var texture: Texture2D = null
	var drift: Vector2 = Vector2.ZERO
	var offset: Vector2 = Vector2.ZERO
	var plate_scale: float = 1.07
	var dim_alpha: float = 0.12

	func _init() -> void:
		name = "Plate"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.039, 0.035, 0.031, 1.0), true)
		if texture == null:
			return
		var s := size * plate_scale
		var dst := Rect2((size - s) * 0.5 + drift + offset, s)
		draw_texture_rect(texture, dst, false, Color(1, 1, 1, 1))
		if dim_alpha > 0.001:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.039, 0.035, 0.031, dim_alpha), true)

class SatelliteSprite extends Control:
	var index: int = 0
	var beacon_alpha: float = 1.0
	var time_s: float = 0.0
	var angle_deg: float = 8.0
	var beacon_phase: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(54, 30)
		size = Vector2(54, 30)

	func _draw() -> void:
		var c := Color(0.10, 0.11, 0.13, 0.92)
		var edge := Color(0.44, 0.56, 0.66, 0.9)
		var panel := Color(0.16, 0.29, 0.45, 0.95)
		var panel_line := Color(0.36, 0.58, 0.78, 0.8)
		# Solar panels, left and right.
		for side in [-1.0, 1.0]:
			var r := Rect2(27.0 + side * 20.0 - 9.0, 11.0, 18.0, 8.0)
			draw_rect(r, panel, true)
			draw_rect(r, panel_line, false, 1.0)
			for i in range(1, 3):
				var lx := r.position.x + r.size.x * float(i) / 3.0
				draw_line(Vector2(lx, r.position.y), Vector2(lx, r.end.y), panel_line, 0.8)
		# Body.
		draw_rect(Rect2(22.0, 8.0, 10.0, 14.0), c, true)
		draw_rect(Rect2(22.0, 8.0, 10.0, 14.0), edge, false, 1.0)
		draw_line(Vector2(27.0, 8.0), Vector2(27.0, 2.0), edge, 1.2)
		draw_circle(Vector2(27.0, 2.0), 2.2, Color(0.45, 0.78, 0.95, 0.75))
		# 1 Hz beacon (alpha only).
		draw_circle(Vector2(27.0, 22.0), 2.0, Color(1.0, 0.72, 0.32, clampf(beacon_alpha, 0.0, 1.0)))

class RocketSprite extends Control:
	var phase: float = 0.0
	var active: bool = false
	var alpha: float = 0.0
	var exhaust_alpha: float = 0.0
	var rise_offset: float = 0.0

	func _init() -> void:
		name = "Rocket"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(36, 96)
		size = Vector2(36, 96)

	func _draw() -> void:
		if not active or alpha <= 0.01:
			return
		var a := clampf(alpha, 0.0, 1.0)
		var cx := size.x * 0.5
		var base_y := size.y - 8.0 - rise_offset
		# Fading exhaust glow.
		if exhaust_alpha > 0.01:
			var glow := Color(1.0, 0.62, 0.28, 0.34 * exhaust_alpha * a)
			draw_colored_polygon(PackedVector2Array([
				Vector2(cx - 6.0, base_y),
				Vector2(cx + 6.0, base_y),
				Vector2(cx + 2.0, base_y + 28.0 * (0.4 + exhaust_alpha)),
				Vector2(cx - 2.0, base_y + 28.0 * (0.4 + exhaust_alpha)),
			]), glow)
			draw_circle(Vector2(cx, base_y + 6.0), 9.0, Color(1.0, 0.78, 0.48, 0.16 * exhaust_alpha * a))
		var body := Color(0.86, 0.84, 0.80, 0.88 * a)
		var shade := Color(0.46, 0.44, 0.42, 0.86 * a)
		var solar := Color(0.36, 0.68, 0.92, 0.85 * a)
		# Booster + ship silhouette.
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 5.0, base_y),
			Vector2(cx + 5.0, base_y),
			Vector2(cx + 6.0, base_y - 46.0),
			Vector2(cx - 6.0, base_y - 46.0),
		]), body)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 5.0, base_y - 4.0),
			Vector2(cx + 5.0, base_y - 4.0),
			Vector2(cx + 3.0, base_y - 16.0),
			Vector2(cx - 3.0, base_y - 16.0),
		]), shade)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 6.0, base_y - 46.0),
			Vector2(cx + 6.0, base_y - 46.0),
			Vector2(cx + 4.0, base_y - 82.0),
			Vector2(cx, base_y - 94.0),
			Vector2(cx - 4.0, base_y - 82.0),
		]), body)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx + 2.0, base_y - 44.0),
			Vector2(cx + 6.0, base_y - 44.0),
			Vector2(cx + 4.0, base_y - 80.0),
			Vector2(cx + 2.0, base_y - 80.0),
		]), solar)
		# Fins.
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 5.0, base_y - 8.0),
			Vector2(cx - 11.0, base_y + 2.0),
			Vector2(cx - 5.0, base_y),
		]), shade)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx + 5.0, base_y - 8.0),
			Vector2(cx + 11.0, base_y + 2.0),
			Vector2(cx + 5.0, base_y),
		]), shade)

var current_tier: int = QualityTierScript.Tier.BALANCED
var parallax_enabled: bool = true
var touch_enabled: bool = false
var satellite_count: int = SATELLITE_MAX
var update_fps: int = 60
var cloud_band_enabled: bool = false
var plate_high_res: bool = false
var plate_path: String = PLATE_BASE
var paused: bool = false
var ui_paused: bool = false
var focus_lost: bool = false
var dim_alpha: float = 0.12
var anim_time: float = 0.0
var drift_offset: Vector2 = Vector2.ZERO
var parallax_target: Vector2 = Vector2.ZERO
var parallax_current: Vector2 = Vector2.ZERO
var touch_offset: Vector2 = Vector2.ZERO
var touch_target: Vector2 = Vector2.ZERO
var pointer_active: bool = false
var manual_pointer_active: bool = false
var low_update_accum: float = 0.0
var frame_updates: int = 0
var _touch_dragging: bool = false

var _plate: PlateView = null
var _glow: TextureRect = null
var _cloud_band: TextureRect = null
var _satellites: Array = []
var _rocket: RocketSprite = null
var _tex_cache: Dictionary = {}
var _built: bool = false
var _window_connected: bool = false
var _earth_drift: Vector2 = Vector2.ZERO

func _init() -> void:
	name = "UIBackdrop"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var win := get_window()
	if win != null and not _window_connected:
		_window_connected = true
		if win.has_signal("focus_exited") and not win.focus_exited.is_connected(_on_window_focus_lost):
			win.focus_exited.connect(_on_window_focus_lost)
		if win.has_signal("focus_entered") and not win.focus_entered.is_connected(_on_window_focus_gained):
			win.focus_entered.connect(_on_window_focus_gained)
	_on_resized()

func _on_window_focus_lost() -> void:
	focus_lost = true
	set_process(true)

func _on_window_focus_gained() -> void:
	focus_lost = false
	set_process(true)

func _load_texture(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = null
	BootTiming.note_asset(path, "ui_backdrop")
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var img := Image.new()
		var err := img.load(ProjectSettings.globalize_path(path))
		if err == OK:
			tex = ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

func _gradient_rect(radial: bool, colors: Array, name_value: String) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([colors[0], colors[1]])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 256
	if radial:
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
	else:
		gt.fill = GradientTexture2D.FILL_LINEAR
		gt.fill_from = Vector2(0.0, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
	var tr := TextureRect.new()
	tr.name = name_value
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

func _build() -> void:
	if _built:
		return
	_built = true
	_plate = PlateView.new()
	_plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_plate)

	_glow = _gradient_rect(true, [Color(1.0, 0.68, 0.32, 0.22), Color(1.0, 0.68, 0.32, 0.0)], "DawnGlow")
	add_child(_glow)

	_cloud_band = _gradient_rect(false, [Color(0.92, 0.76, 0.56, 0.0), Color(0.92, 0.76, 0.56, 0.16)], "CloudBand")
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_cloud_band.material = mat
	add_child(_cloud_band)

	for i in SATELLITE_MAX:
		var sat := SatelliteSprite.new()
		sat.name = "Satellite_%d" % (i + 1)
		sat.index = i
		sat.angle_deg = float(SATELLITE_ANGLES_DEG[i])
		sat.beacon_phase = float(SATELLITE_PHASE[i])
		sat.scale = Vector2.ONE * float(SATELLITE_SCALE[i])
		sat.pivot_offset = sat.size * 0.5
		add_child(sat)
		_satellites.append(sat)

	_rocket = RocketSprite.new()
	add_child(_rocket)
	_apply_tier(true)
	_update_layout()
	_update_visuals(0.0)

func _on_resized() -> void:
	if not _built:
		return
	_update_layout()
	_update_visuals(0.0)

func _update_layout() -> void:
	var w := maxf(size.x, 1.0)
	var h := maxf(size.y, 1.0)
	if _glow != null:
		_glow.position = Vector2(-w * 0.12, h * 0.10)
		_glow.size = Vector2(w * 0.72, h * 0.95)
	if _cloud_band != null:
		_cloud_band.position = Vector2(w * 0.34, h * 0.08)
		_cloud_band.size = Vector2(w * 0.82, h * 0.48)
		_cloud_band.rotation = deg_to_rad(-9.0)
		_cloud_band.pivot_offset = _cloud_band.size * 0.5
	for sat in _satellites:
		var s := sat as SatelliteSprite
		s.pivot_offset = s.size * 0.5

func apply_quality(tier: int) -> void:
	current_tier = int(tier)
	if _built:
		_apply_tier(false)

func _apply_tier(initial: bool) -> void:
	match current_tier:
		QualityTierScript.Tier.LOW:
			parallax_enabled = false
			satellite_count = SATELLITE_LOW_COUNT
			update_fps = int(LOW_UPDATE_HZ)
			cloud_band_enabled = false
			plate_high_res = false
		QualityTierScript.Tier.HIGH:
			parallax_enabled = true
			satellite_count = SATELLITE_MAX
			update_fps = 60
			cloud_band_enabled = true
			plate_high_res = true
		_:
			parallax_enabled = true
			satellite_count = SATELLITE_MAX
			update_fps = 60
			cloud_band_enabled = false
			plate_high_res = false
	for i in _satellites.size():
		var sat := _satellites[i] as Control
		sat.visible = i < satellite_count
		if sat.visible:
			var t := fmod((anim_time / float(SATELLITE_PERIODS[i])) + float(SATELLITE_PHASE[i]), 1.0)
			sat.set_meta("period_s", float(SATELLITE_PERIODS[i]))
			sat.set_meta("angle_deg", float(SATELLITE_ANGLES_DEG[i]))
			sat.set_meta("beacon_hz", BEACON_HZ)
			sat.set_meta("progress", t)
	if _cloud_band != null:
		_cloud_band.visible = cloud_band_enabled
	if not parallax_enabled:
		parallax_target = Vector2.ZERO
		parallax_current = Vector2.ZERO
		touch_target = Vector2.ZERO
		touch_offset = Vector2.ZERO
	if _plate != null:
		plate_path = _pick_plate_path()
		_plate.texture = _load_texture(plate_path)
		_plate.plate_scale = PLATE_SCALE
		_plate.dim_alpha = dim_alpha
		_plate.queue_redraw()
	if not initial and _built:
		_update_visuals(0.0)

func _pick_plate_path() -> String:
	# Phone/compact landscape uses the 874:402 crop so the horizon sits right.
	# Mac windows (including 1565x720) keep the wide plate so High stays high-res.
	var w := maxf(size.x, 1.0)
	var h := maxf(size.y, 1.0)
	var aspect := w / h
	if h <= 520.0 and w <= 1100.0 and aspect >= 1.7:
		return PLATE_PHONE
	if plate_high_res:
		return PLATE_HIGH
	return PLATE_BASE

func set_dim_alpha(alpha: float) -> void:
	dim_alpha = clampf(alpha, 0.0, 0.95)
	if _plate != null:
		_plate.dim_alpha = dim_alpha
		_plate.queue_redraw()

func set_paused(value: bool) -> void:
	paused = value

func set_ui_paused(value: bool) -> void:
	ui_paused = value

func is_motion_paused() -> bool:
	return paused or ui_paused or focus_lost or MotionScript.reduced

func set_touch_mode(enabled: bool) -> void:
	touch_enabled = enabled
	if not enabled:
		_touch_dragging = false
		touch_target = Vector2.ZERO
		touch_offset = Vector2.ZERO

func simulate_touch_drag(delta_px: Vector2) -> void:
	touch_target = (touch_target + delta_px).limit_length(TOUCH_PARALLAX_PX)

func simulate_touch_end() -> void:
	_touch_dragging = false
	touch_target = Vector2.ZERO

func set_pointer_position(pos: Vector2) -> void:
	var w := maxf(size.x, 1.0)
	var h := maxf(size.y, 1.0)
	var nx := clampf((pos.x - w * 0.5) / (w * 0.5), -1.0, 1.0)
	var ny := clampf((pos.y - h * 0.5) / (h * 0.5), -1.0, 1.0)
	if not touch_enabled:
		# Unit-circle limit keeps the far/near offsets inside their +- px budgets
		# even when the pointer is in a window corner.
		parallax_target = Vector2(nx, ny).limit_length(1.0)
		pointer_active = true
		manual_pointer_active = true

func clear_manual_pointer() -> void:
	manual_pointer_active = false
	pointer_active = false
	parallax_target = Vector2.ZERO

func _input(event: InputEvent) -> void:
	if not _built or not is_visible_in_tree():
		return
	if event is InputEventMouseMotion and not touch_enabled and not manual_pointer_active:
		var mm := event as InputEventMouseMotion
		set_pointer_position(mm.position)
	elif event is InputEventScreenDrag and touch_enabled:
		var sd := event as InputEventScreenDrag
		if _touch_dragging:
			simulate_touch_drag(sd.relative)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not _built or not touch_enabled:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_touch_dragging = st.pressed
		if not st.pressed:
			touch_target = Vector2.ZERO
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touch_dragging:
			simulate_touch_drag(sd.relative)
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not _built:
		return
	if is_motion_paused():
		if MotionScript.reduced or paused or ui_paused:
			parallax_target = Vector2.ZERO
			parallax_current = Vector2.ZERO
			touch_target = Vector2.ZERO
			touch_offset = Vector2.ZERO
			_apply_offsets()
		return
	var step := delta
	if update_fps <= 30:
		low_update_accum += delta
		if low_update_accum >= LOW_UPDATE_STEP:
			step = low_update_accum
			low_update_accum = 0.0
		else:
			step = 0.0
	if step > 0.0:
		anim_time += step
		frame_updates += 1
	_update_parallax(delta)
	_update_visuals(step if step > 0.0 else 0.0)

func _update_parallax(delta: float) -> void:
	var k := 1.0 - exp(-PARALLAX_SMOOTH * delta)
	if parallax_enabled and not touch_enabled:
		parallax_current = parallax_current.lerp(parallax_target, k)
	elif not parallax_enabled:
		parallax_current = Vector2.ZERO
	touch_offset = touch_offset.lerp(touch_target, k)
	_apply_offsets()

func _apply_offsets() -> void:
	if _plate != null:
		# Earth drifts 8 px over 60 s; far layer adds +-2.6 px against pointer.
		var drift := Vector2(sin(TAU * anim_time / EARTH_DRIFT_PERIOD), cos(TAU * anim_time / EARTH_DRIFT_PERIOD * 0.5) * 0.35) * EARTH_DRIFT_PX
		_earth_drift = drift if not MotionScript.reduced else Vector2.ZERO
		var far := Vector2.ZERO
		var near := Vector2.ZERO
		if parallax_enabled and not MotionScript.reduced:
			far = parallax_current * PARALLAX_FAR_PX
			near = parallax_current * PARALLAX_NEAR_PX
		_plate.drift = drift
		_plate.offset = far + touch_offset * 0.5
		_plate.queue_redraw()
		if _glow != null:
			_glow.position = Vector2(-maxf(size.x, 1.0) * 0.12, maxf(size.y, 1.0) * 0.10) + far * 0.6
		if _cloud_band != null:
			_cloud_band.modulate = Color(1, 1, 1, 1)
		for i in _satellites.size():
			var sat := _satellites[i] as SatelliteSprite
			if not sat.visible:
				continue
			var off := near if (i % 2 == 1) else far
			sat.set_meta("layer_offset", off)
		if _rocket != null:
			_rocket.set_meta("far_offset", far)

func _update_visuals(step: float) -> void:
	var w := maxf(size.x, 1.0)
	var h := maxf(size.y, 1.0)
	if _plate != null:
		_plate.offset = parallax_current * (PARALLAX_FAR_PX if parallax_enabled and not MotionScript.reduced else 0.0) + touch_offset * 0.5
		var drift := Vector2.ZERO
		if not MotionScript.reduced:
			drift = Vector2(sin(TAU * anim_time / EARTH_DRIFT_PERIOD), cos(TAU * anim_time / EARTH_DRIFT_PERIOD * 0.5) * 0.35) * EARTH_DRIFT_PX
		_plate.drift = drift
		drift_offset = drift
		_plate.queue_redraw()
	var far_px := PARALLAX_FAR_PX if (parallax_enabled and not MotionScript.reduced) else 0.0
	var near_px := PARALLAX_NEAR_PX if (parallax_enabled and not MotionScript.reduced) else 0.0
	for i in _satellites.size():
		var sat := _satellites[i] as SatelliteSprite
		if i >= satellite_count:
			continue
		var period := float(SATELLITE_PERIODS[i])
		var prog := fmod((anim_time / period) + float(SATELLITE_PHASE[i]), 1.0)
		var x := lerpf(-70.0, w + 70.0, prog)
		var ang := deg_to_rad(float(SATELLITE_ANGLES_DEG[i]))
		var base_y := float(SATELLITE_BASE_FRAC[i]) * h
		var y := base_y + (x - w * 0.5) * tan(ang) + sin(anim_time * 0.21 + float(i) * 1.7) * 5.0
		var layer := Vector2.ZERO
		if parallax_enabled and not MotionScript.reduced:
			layer = parallax_current * (near_px if (i % 2 == 1) else far_px)
		layer += touch_offset * (0.8 if (i % 2 == 1) else 0.4)
		sat.position = Vector2(x - sat.size.x * 0.5, y - sat.size.y * 0.5) + layer
		sat.rotation = ang * 0.35
		var beacon := 0.35 + 0.65 * (0.5 + 0.5 * sin(TAU * BEACON_HZ * anim_time + float(i) * 1.3))
		if MotionScript.reduced:
			beacon = 0.55
		sat.beacon_alpha = beacon
		sat.time_s = anim_time
		sat.set_meta("progress", prog)
		sat.set_meta("beacon_alpha", beacon)
		sat.set_meta("layer_offset", layer)
		sat.queue_redraw()
	if _rocket != null:
		if MotionScript.reduced:
			_rocket.active = false
			_rocket.queue_redraw()
		else:
			var rt := fmod(anim_time / ROCKET_PERIOD_S, 1.0)
			var local := rt / ROCKET_RISE_FRACTION
			if local < 1.0:
				_rocket.active = true
				_rocket.phase = local
				_rocket.rise_offset = (1.0 - smoothstep(0.0, 1.0, local)) * 46.0
				_rocket.alpha = smoothstep(0.0, 0.18, local) * (1.0 - smoothstep(0.72, 1.0, local))
				_rocket.exhaust_alpha = clampf(1.0 - local * 0.8, 0.0, 1.0)
			else:
				_rocket.active = false
				_rocket.alpha = 0.0
			var rx := w * 0.72 - _rocket.size.x * 0.5
			var ry := lerpf(h * 0.80, h * 0.30, clampf(local, 0.0, 1.0)) - _rocket.size.y * 0.5
			var roff := Vector2.ZERO
			if parallax_enabled and not MotionScript.reduced:
				roff = parallax_current * far_px + touch_offset * 0.4
			_rocket.position = Vector2(rx, ry) + roff - Vector2(0.0, _rocket.rise_offset * 0.0)
			_rocket.set_meta("period_s", ROCKET_PERIOD_S)
			_rocket.set_meta("far_offset", roff)
			_rocket.queue_redraw()
	# Additive cloud-glow band only on High; modulate drifts slowly.
	if _cloud_band != null:
		_cloud_band.visible = cloud_band_enabled
		if cloud_band_enabled:
			var sway := sin(TAU * anim_time / 96.0) * 0.03
			_cloud_band.modulate = Color(1, 1, 1, 0.8 + 0.2 * sin(TAU * anim_time / 72.0))
			_cloud_band.rotation = deg_to_rad(-9.0) + sway

func get_satellite_count() -> int:
	return satellite_count

func get_active_satellite_nodes() -> Array:
	var out: Array = []
	for i in _satellites.size():
		if i < satellite_count:
			out.append(_satellites[i])
	return out

func get_rocket_node() -> Control:
	return _rocket

func get_plate_node() -> Control:
	return _plate

func get_cloud_band_node() -> Control:
	return _cloud_band

func estimated_draw_calls() -> int:
	# Plate + dawn glow + rocket (+ additive cloud band on High).
	return 1 + 1 + 1 + (1 if cloud_band_enabled else 0)

func get_beacon_alpha(index: int) -> float:
	if index < 0 or index >= _satellites.size():
		return 0.0
	return (_satellites[index] as SatelliteSprite).beacon_alpha

func get_satellite_progress(index: int) -> float:
	if index < 0 or index >= _satellites.size():
		return 0.0
	var period := float(SATELLITE_PERIODS[index])
	return fmod((anim_time / period) + float(SATELLITE_PHASE[index]), 1.0)

func get_earth_drift_px() -> float:
	return drift_offset.length()
