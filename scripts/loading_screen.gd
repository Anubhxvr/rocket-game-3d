class_name LoadingScreen
extends Control
## Round 14c clean loading and startup-error screen. Opaque, full-rect, no
## legacy UI behind it. Progress is set only by LoadingRunner from real work.

signal retry_requested()
signal quit_requested()

const T = preload("res://scripts/ui_tokens.gd")
const Style = preload("res://scripts/interface_style.gd")

var progress: float = 0.0
var status_text: String = "Starting systems"
var title_text: String = "AETHER SPACE PROGRAM"
var error_active: bool = false
var error_step: String = ""
var error_detail: String = ""
var retry_visible: bool = true
var anim_t: float = 0.0
var reduced_motion: bool = false

var bar_rect: Rect2 = Rect2()
var retry_rect: Rect2 = Rect2()
var quit_rect: Rect2 = Rect2()
var animation_center: Vector2 = Vector2.ZERO
var draw_count: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 100
	visible = true
	reduced_motion = bool(ProjectSettings.get_setting("boot/reduced_motion", false))


func present() -> void:
	visible = true
	error_active = false
	progress = 0.0
	status_text = "Starting systems"
	queue_redraw()


func set_loading(label: String, ratio: float) -> void:
	error_active = false
	status_text = label
	progress = clampf(ratio, 0.0, 1.0)
	queue_redraw()


func set_progress_ratio(ratio: float) -> void:
	progress = clampf(ratio, 0.0, 1.0)
	queue_redraw()


func set_error(step_name: String, detail: String, can_retry: bool = true) -> void:
	error_active = true
	error_step = step_name
	error_detail = detail
	retry_visible = can_retry
	queue_redraw()


func get_percent() -> int:
	return int(round(progress * 100.0))


func press_retry() -> void:
	if error_active and retry_visible:
		retry_requested.emit()


func press_quit() -> void:
	if error_active:
		quit_requested.emit()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not reduced_motion and not error_active:
		anim_t += delta
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not error_active:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var p: Vector2 = event.position
		if retry_visible and retry_rect.has_point(p):
			accept_event()
			press_retry()
		elif quit_rect.has_point(p):
			accept_event()
			press_quit()


func _wrap_text(text: String, font: Font, font_size: int, max_width: float) -> Array[String]:
	var lines: Array[String] = []
	for paragraph in text.split("\n"):
		var current := ""
		for word in paragraph.split(" ", false):
			var trial := word if current == "" else current + " " + word
			if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
				current = trial
			else:
				if current != "":
					lines.append(current)
				current = word
		if current != "":
			lines.append(current)
	if lines.is_empty():
		lines.append("")
	return lines


func _draw() -> void:
	draw_count += 1
	var w: float = maxf(1.0, size.x)
	var h: float = maxf(1.0, size.y)
	var compact: bool = w <= 900.0 or h <= 480.0
	var cx: float = w * 0.5
	var cy: float = h * 0.5
	var display_font: Font = Style.display_font(700)
	var body_font: Font = Style.body_font(500)
	var mono_font: Font = Style.mono_font(600)

	# Opaque base, clean dark field with one solar horizon line.
	draw_rect(Rect2(0.0, 0.0, w, h), T.BG_DEEP, true)
	var grid_alpha: float = 0.035
	var step: float = 48.0 if compact else 64.0
	var gx: float = fposmod(cx, step)
	while gx < w:
		draw_line(Vector2(gx, 0.0), Vector2(gx, h), Color(T.IVORY.r, T.IVORY.g, T.IVORY.b, grid_alpha), 1.0)
		gx += step
	draw_rect(Rect2(0.0, h - (3.0 if compact else 4.0), w, 3.0 if compact else 4.0), Color(T.SOLAR.r, T.SOLAR.g, T.SOLAR.b, 0.22), true)

	var title_size: int = 26 if compact else 40
	var status_size: int = 12 if compact else 15
	var percent_size: int = 14 if compact else 17
	var anim_y: float = cy - (112.0 if compact else 142.0)
	animation_center = Vector2(cx, anim_y)
	var orbit_r: float = 15.0 if compact else 20.0
	if error_active:
		_draw_error(w, h, compact, cx, cy, display_font, body_font, title_size, status_size)
		return

	# Small orbit animation. It shows life; it does not change progress.
	draw_arc(animation_center, orbit_r, 0.0, TAU, 48, Color(T.SAND.r, T.SAND.g, T.SAND.b, 0.35), 1.5, true)
	var ang: float = -0.6 if reduced_motion else anim_t * 1.9 - 0.6
	var dot_pos: Vector2 = animation_center + Vector2(cos(ang), sin(ang) * 0.46) * orbit_r
	draw_circle(dot_pos, 3.5 if compact else 4.5, T.SOLAR_BRIGHT)
	draw_circle(animation_center, 4.0 if compact else 5.0, T.ICE)
	draw_arc(dot_pos, 8.0 if compact else 10.0, 0.0, TAU, 24, Color(T.SOLAR.r, T.SOLAR.g, T.SOLAR.b, 0.24), 2.0, true)

	# Game name.
	var title_y: float = cy - (46.0 if compact else 66.0)
	draw_string(display_font, Vector2(0.0, title_y), title_text, HORIZONTAL_ALIGNMENT_CENTER, w, title_size, T.IVORY)

	# Short status text: the current real step.
	var status_y: float = cy + (4.0 if compact else 16.0)
	draw_string(body_font, Vector2(0.0, status_y), status_text, HORIZONTAL_ALIGNMENT_CENTER, w, status_size, T.SAND)

	# Bar and percent.
	var bar_w: float = clampf(w - 72.0, 240.0, 520.0)
	var bar_h: float = 6.0 if compact else 8.0
	var bar_y: float = cy + (40.0 if compact else 68.0)
	bar_rect = Rect2(cx - bar_w * 0.5, bar_y, bar_w, bar_h)
	draw_rect(bar_rect, Color(T.IVORY.r, T.IVORY.g, T.IVORY.b, 0.10), true)
	draw_rect(Rect2(bar_rect.position, Vector2(bar_w * progress, bar_h)), T.SOLAR, true)
	if progress > 0.0 and progress < 1.0:
		var head_x: float = bar_rect.position.x + bar_w * progress
		draw_circle(Vector2(head_x, bar_y + bar_h * 0.5), bar_h * 0.95, T.SOLAR_BRIGHT)
	var pct_text: String = "%d%%" % get_percent()
	var pct_y: float = bar_y + (26.0 if compact else 32.0)
	draw_string(mono_font, Vector2(0.0, pct_y), pct_text, HORIZONTAL_ALIGNMENT_CENTER, w, percent_size, T.IVORY)
	# Hairline marks at bar ends keep the instrument look without extra assets.
	draw_line(Vector2(bar_rect.position.x, bar_y - 6.0), Vector2(bar_rect.position.x, bar_y + bar_h + 6.0), T.HAIRLINE, 1.0)
	draw_line(Vector2(bar_rect.end.x, bar_y - 6.0), Vector2(bar_rect.end.x, bar_y + bar_h + 6.0), T.HAIRLINE, 1.0)


func _draw_error(w: float, h: float, compact: bool, cx: float, cy: float, display_font: Font, body_font: Font, title_size: int, status_size: int) -> void:
	var alert_size: int = 24 if compact else 34
	var alert_y: float = cy - (74.0 if compact else 96.0)
	draw_string(display_font, Vector2(0.0, alert_y), "LOAD FAILED", HORIZONTAL_ALIGNMENT_CENTER, w, alert_size, T.ALERT)
	var step_font: Font = Style.mono_font(600)
	var step_text: String = "STEP: " + error_step.to_upper()
	draw_string(step_font, Vector2(0.0, alert_y + (30.0 if compact else 38.0)), step_text, HORIZONTAL_ALIGNMENT_CENTER, w, status_size, T.SOLAR_BRIGHT)
	var max_w: float = clampf(w - 72.0, 260.0, 560.0)
	var lines: Array[String] = _wrap_text(error_detail, body_font, 12 if compact else 14, max_w)
	var ly: float = alert_y + (56.0 if compact else 72.0)
	for line in lines.slice(0, 4):
		draw_string(body_font, Vector2(0.0, ly), line, HORIZONTAL_ALIGNMENT_CENTER, w, 12 if compact else 14, T.SAND)
		ly += 18.0 if compact else 22.0
	var btn_w: float = 136.0 if compact else 160.0
	var btn_h: float = 44.0 if compact else 48.0
	var gap: float = 12.0
	var total_w: float = btn_w * (2.0 if retry_visible else 1.0) + (gap if retry_visible else 0.0)
	var bx: float = cx - total_w * 0.5
	var by: float = h - (52.0 if compact else 72.0)
	if retry_visible:
		retry_rect = Rect2(bx, by - btn_h, btn_w, btn_h)
		draw_rect(retry_rect, T.SOLAR, true)
		draw_string(body_font, Vector2(retry_rect.position.x, retry_rect.position.y + btn_h * 0.5 + 5.0), "TRY AGAIN", HORIZONTAL_ALIGNMENT_CENTER, btn_w, 13, T.BG_DEEP)
		bx += btn_w + gap
	quit_rect = Rect2(bx, by - btn_h, btn_w, btn_h)
	draw_rect(quit_rect, T.PANEL_RAISED, true)
	draw_rect(quit_rect, T.STROKE_STRONG, false, 1.0)
	draw_string(body_font, Vector2(quit_rect.position.x, quit_rect.position.y + btn_h * 0.5 + 5.0), "QUIT", HORIZONTAL_ALIGNMENT_CENTER, btn_w, 13, T.IVORY)
