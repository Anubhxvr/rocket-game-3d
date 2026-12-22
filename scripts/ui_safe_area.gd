extends Node
## Round 44: one display safe-area reader. Reads the platform safe area once at
## startup and again on every viewport resize. No guessed fallback insets: an
## absent, invalid or full-window area means a zero-inset full-screen rect.
## Screens read the cached rect during layout; nothing reads it per frame.

signal changed

var safe_rect: Rect2 = Rect2()
var _viewport_size: Vector2 = Vector2.ZERO
var _has_read: bool = false
var _override: Rect2 = Rect2()
var _has_override: bool = false
var read_count: int = 0
var revision: int = 0
static var _service: Node = null

func _ready() -> void:
	var t_ready: int = Time.get_ticks_usec()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	refresh()
	BootTiming.note_autoload("UISafeArea", t_ready, Time.get_ticks_usec())

func _on_viewport_resized() -> void:
	refresh()

func refresh() -> void:
	var tree := get_tree()
	var vp_size := Vector2(844, 390)
	if tree != null and tree.root != null:
		vp_size = Vector2(tree.root.size)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1280, 720)
	_viewport_size = vp_size
	_has_read = true
	read_count += 1
	revision += 1
	if _has_override:
		safe_rect = _sanitize(_override, vp_size)
	else:
		safe_rect = _read_display(vp_size)
	changed.emit()

func _read_display(vp_size: Vector2) -> Rect2:
	var full := Rect2(Vector2.ZERO, vp_size)
	var ds := DisplayServer.get_display_safe_area()
	if ds.size.x <= 0 or ds.size.y <= 0:
		return full
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		return full
	if ds.position.x == 0 and ds.position.y == 0 and ds.size == win:
		return full
	return _sanitize(Rect2(
		Vector2(float(ds.position.x) * vp_size.x / float(win.x), float(ds.position.y) * vp_size.y / float(win.y)),
		Vector2(float(ds.size.x) * vp_size.x / float(win.x), float(ds.size.y) * vp_size.y / float(win.y))
	), vp_size)

func _sanitize(rect: Rect2, vp_size: Vector2) -> Rect2:
	var pos := rect.position.clamp(Vector2.ZERO, vp_size)
	var sz := rect.size.clamp(Vector2.ZERO, vp_size - pos)
	if sz.x <= 1.0 or sz.y <= 1.0:
		return Rect2(Vector2.ZERO, vp_size)
	var r := Rect2(pos, sz)
	if r.position.x <= 0.01 and r.position.y <= 0.01 and absf(r.size.x - vp_size.x) <= 0.01 and absf(r.size.y - vp_size.y) <= 0.01:
		return Rect2(Vector2.ZERO, vp_size)
	return r

func rect_for(vp_size: Vector2) -> Rect2:
	if not _has_read:
		refresh()
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return safe_rect
	if absf(vp_size.x - _viewport_size.x) > 0.5 or absf(vp_size.y - _viewport_size.y) > 0.5:
		var full := Rect2(Vector2.ZERO, vp_size)
		if safe_rect.size.x <= 1.0 or _viewport_size.x <= 1.0 or _viewport_size.y <= 1.0:
			return full
		var sx := vp_size.x / _viewport_size.x
		var sy := vp_size.y / _viewport_size.y
		return _sanitize(Rect2(safe_rect.position.x * sx, safe_rect.position.y * sy, safe_rect.size.x * sx, safe_rect.size.y * sy), vp_size)
	return safe_rect

func insets_for(vp_size: Vector2) -> Vector4:
	var r := rect_for(vp_size)
	return Vector4(r.position.x, r.position.y, maxf(0.0, vp_size.x - r.end.x), maxf(0.0, vp_size.y - r.end.y))

func set_override(rect: Rect2, vp_size: Vector2 = Vector2.ZERO) -> void:
	if vp_size.x > 1.0 and vp_size.y > 1.0:
		_viewport_size = vp_size
	_override = rect
	_has_override = true
	revision += 1
	safe_rect = _sanitize(rect, _viewport_size if _viewport_size.x > 1.0 else Vector2(844, 390))
	changed.emit()

func clear_override() -> void:
	_has_override = false
	revision += 1
	refresh()

func override_active() -> bool:
	return _has_override

static func current_revision() -> int:
	if _service != null and is_instance_valid(_service):
		return int(_service.get("revision"))
	return -1

## Screens call this during layout only. If the autoload is absent (standalone
## tooling), the result is the zero-inset full viewport.
static func for_viewport(vp_size: Vector2) -> Rect2:
	if _service != null and is_instance_valid(_service):
		return _service.rect_for(vp_size)
	var ml := Engine.get_main_loop() as SceneTree
	if ml != null and ml.root != null:
		var svc := ml.root.get_node_or_null("UISafeArea")
		if svc != null and svc.has_method("rect_for"):
			_service = svc
			return svc.rect_for(vp_size)
	return Rect2(Vector2.ZERO, vp_size)
