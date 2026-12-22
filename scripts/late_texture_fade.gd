class_name LateTextureFade
extends RefCounted
## Round 52: late art never pops in. A control gets a neutral placeholder
## first, then the real texture fades in over 180 ms with no layout change.

const FADE_MS := 180.0
const PLACEHOLDER_COLOR := Color(0.16, 0.18, 0.21, 1.0)


static func fade_seconds() -> float:
	return FADE_MS / 1000.0


static func make_placeholder(size: Vector2i = Vector2i(4, 4)) -> ImageTexture:
	var img := Image.create(maxi(1, size.x), maxi(1, size.y), false, Image.FORMAT_RGBA8)
	img.fill(PLACEHOLDER_COLOR)
	return ImageTexture.create_from_image(img)


## Late art gets the neutral placeholder underneath, then a full-rect child
## carries the real texture and fades in over 180 ms. On finish the real
## texture replaces the placeholder and the child is removed. No blank frame,
## no wrong colour and no layout change.
static func apply_texture(control: CanvasItem, texture: Texture2D) -> Tween:
	if control == null or not is_instance_valid(control) or texture == null:
		return null
	if control is TextureRect:
		var rect := control as TextureRect
		ensure_placeholder(rect)
		var layer := TextureRect.new()
		layer.name = "LateFadeLayer"
		layer.texture = texture
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.expand_mode = rect.expand_mode
		layer.stretch_mode = rect.stretch_mode
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.modulate = Color(1, 1, 1, 0)
		rect.add_child(layer)
		if not rect.is_inside_tree():
			rect.texture = texture
			layer.queue_free()
			rect.modulate.a = 1.0
			return null
		var tw_rect := rect.create_tween()
		tw_rect.tween_property(layer, "modulate:a", 1.0, fade_seconds())
		tw_rect.tween_callback(func() -> void:
			if is_instance_valid(rect) and is_instance_valid(layer):
				rect.texture = texture
				layer.queue_free())
		return tw_rect
	control.modulate.a = 0.0
	if not control.is_inside_tree():
		control.modulate.a = 1.0
		return null
	var tw := control.create_tween()
	tw.tween_property(control, "modulate:a", 1.0, fade_seconds())
	return tw


static func ensure_placeholder(control: TextureRect) -> void:
	if control != null and is_instance_valid(control) and control.texture == null:
		control.texture = make_placeholder()
