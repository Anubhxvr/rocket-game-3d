extends Control
## Screen-space planet labels stay legible without colliding at atlas scale.
var atlas: Node

func _draw() -> void:
	if not atlas.active or not atlas.labels_enabled or atlas.distance <= 150.0: return
	var font := ThemeDB.fallback_font
	var occupied: Array[Rect2] = []
	for name in atlas.META:
		var body: Dictionary = atlas.bodies[name]
		var position: Vector3 = body.anchor.position
		if atlas.camera.is_position_behind(position): continue
		var point: Vector2 = atlas.camera.unproject_position(position)
		var text_size := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		var label := Vector2(clampf(point.x + 8, 205, size.x - 325 - text_size.x), clampf(point.y, 110, size.y - 178))
		for attempt in 20:
			var rect := Rect2(label - Vector2(3, 16), text_size + Vector2(6, 4))
			var collision := false
			for prior in occupied:
				if prior.intersects(rect): collision = true
			if not collision:
				occupied.append(rect)
				break
			label.y += 20
		if label.y > size.y - 158: continue
		draw_circle(point, 2.5, Color(0.5, 0.8, 1.0))
		if point.distance_to(label) > 18: draw_line(point, label - Vector2(4, 5), Color(0.18, 0.35, 0.43), 1.0, true)
		draw_string(font, label + Vector2.ONE, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.BLACK)
		draw_string(font, label, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.9, 1.0))
