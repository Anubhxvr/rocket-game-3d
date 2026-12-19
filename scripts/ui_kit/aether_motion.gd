extends RefCounted
## Round 22 menu look R3 shared motion presets: 180 ms ease-out rise of 8 px,
## 20 ms stagger up to 6 rows, and 100 ms hover/press. Reduce motion turns all
## of it off and leaves controls in their final rest state.

const T = preload("res://scripts/ui_tokens.gd")
const RISE_MS := 180
const RISE_PX := 8.0
const STAGGER_MS := 20
const STAGGER_MAX := 6
const HOVER_MS := 100

static func reduced() -> bool:
	return T.is_reduced_motion()

static func preset() -> Dictionary:
	return {
		"rise_ms": RISE_MS, "rise_px": RISE_PX,
		"stagger_ms": STAGGER_MS, "stagger_max": STAGGER_MAX,
		"hover_ms": HOVER_MS, "reduced": reduced(),
	}

static func rise_in(node: Control, index: int = 0, base_position = null) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_meta("aether_rise_base") and base_position == null:
		base_position = node.get_meta("aether_rise_base")
	else:
		base_position = node.position
		node.set_meta("aether_rise_base", base_position)
	var base: Vector2 = base_position
	if reduced():
		node.position = base
		node.modulate.a = 1.0
		return
	var delay: float = float(clampi(index, 0, STAGGER_MAX - 1) * STAGGER_MS) / 1000.0
	var secs: float = float(RISE_MS) / 1000.0
	node.position = base + Vector2(0.0, RISE_PX)
	node.modulate.a = 0.0
	var tw := node.create_tween().set_parallel(true)
	tw.tween_property(node, "position", base, secs).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "modulate:a", 1.0, secs).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

static func rise_rows(rows: Array) -> void:
	for i in rows.size():
		rise_in(rows[i] as Control, i)

static func wire_button(btn: Button) -> void:
	if btn == null or btn.has_meta("aether_motion_wired"):
		return
	btn.set_meta("aether_motion_wired", true)
	btn.mouse_entered.connect(_hover.bind(btn, true))
	btn.mouse_exited.connect(_hover.bind(btn, false))
	btn.button_down.connect(_press.bind(btn, true))
	btn.button_up.connect(_press.bind(btn, false))

static func _hover(btn: Button, on: bool) -> void:
	if reduced() or btn == null or not is_instance_valid(btn):
		return
	var tw := btn.create_tween()
	tw.tween_property(btn, "modulate", Color(1.06, 1.06, 1.06, 1.0) if on else Color(1, 1, 1, 1), float(HOVER_MS) / 1000.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

static func _press(btn: Button, down: bool) -> void:
	if reduced() or btn == null or not is_instance_valid(btn):
		return
	var tw := btn.create_tween()
	tw.tween_property(btn, "modulate", Color(0.93, 0.93, 0.93, 1.0) if down else Color(1, 1, 1, 1), float(HOVER_MS) / 1000.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
