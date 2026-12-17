class_name KitSparkline
extends Control
## K5 Sparkline: 72x24, up to 24 samples, polyline + current dot, max 30 Hz updates.

const MAX_SAMPLES := 24
const W := 72.0
const H := 24.0
const MIN_INTERVAL_MS := 33

var samples: Array[float] = []
var color: Color = UITokens.ICE
var last_update_ms: int = -1000
var update_count: int = 0
var draw_count: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(W, H)
	size = Vector2(W, H)

func set_samples(values: Array, now_ms: int = -1) -> void:
	samples.clear()
	for v in values:
		if samples.size() >= MAX_SAMPLES:
			break
		samples.append(float(v))
	last_update_ms = now_ms
	update_count += 1
	queue_redraw()

## Push one sample; drops updates faster than 30 Hz unless now_ms is -1 (test bypass).
func push_sample(v: float, now_ms: int = -1) -> bool:
	if now_ms >= 0 and last_update_ms >= 0 and now_ms - last_update_ms < MIN_INTERVAL_MS:
		return false
	samples.append(float(v))
	while samples.size() > MAX_SAMPLES:
		samples.pop_front()
	last_update_ms = now_ms
	update_count += 1
	queue_redraw()
	return true

func _draw() -> void:
	draw_count += 1
	if samples.size() < 2:
		if samples.size() == 1:
			var dot_only := Vector2(size.x - 3.0, size.y * 0.5)
			draw_circle(dot_only, 2.5, color)
		return
	var lo := samples[0]
	var hi := samples[0]
	for v in samples:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var span := maxf(0.0001, hi - lo)
	var pts := PackedVector2Array()
	var n := samples.size()
	for i in n:
		var x := 3.0 + (size.x - 6.0) * float(i) / float(n - 1)
		var y := size.y - 4.0 - (size.y - 8.0) * (samples[i] - lo) / span
		pts.append(Vector2(x, y))
	draw_polyline(pts, color, 1.6, true)
	var last := pts[pts.size() - 1]
	draw_circle(last, 2.6, color)

func estimated_draw_calls() -> int:
	return 2 if samples.size() >= 2 else 1
