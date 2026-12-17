class_name KitPlanetBadge
extends Control
## K6 PlanetBadge: 24/40/64 circle from one offline atlas assets/ui/planets.png
## (9 worlds x 128 px columns) generated from PlanetCatalog colours by
## tools/gen_planet_atlas.gd. Optional solar ring marks the current world.

const ATLAS_PATH := "res://assets/ui/planets.png"
const CELL_PX := 128
static var _atlas: Texture2D = null
static var _atlas_tried: bool = false

var planet_id: String = "earth"
var badge_size: float = 32.0
var ring: bool = false
var ring_color: Color = UITokens.SOLAR
var draw_count: int = 0

func _init(p_planet: String = "earth", p_size: float = 32.0, p_ring: bool = false) -> void:
	planet_id = p_planet
	badge_size = p_size
	ring = p_ring
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(p_size, p_size)
	size = Vector2(p_size, p_size)

func set_planet(p_planet: String) -> void:
	if p_planet != planet_id:
		planet_id = p_planet
		queue_redraw()

func set_badge_size(px: float) -> void:
	badge_size = px
	custom_minimum_size = Vector2(px, px)
	size = Vector2(px, px)
	queue_redraw()

func set_ring(value: bool) -> void:
	if ring != value:
		ring = value
		queue_redraw()

static func ensure_atlas() -> Texture2D:
	if _atlas != null or _atlas_tried:
		return _atlas
	_atlas_tried = true
	if ResourceLoader.exists(ATLAS_PATH):
		var res: Resource = ResourceLoader.load(ATLAS_PATH)
		if res is Texture2D:
			_atlas = res as Texture2D
	if _atlas == null:
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(ATLAS_PATH)) == OK:
			_atlas = ImageTexture.create_from_image(img)
	return _atlas

static func world_index(planet_id: String) -> int:
	var ids: Array = PlanetCatalog.get_ids()
	var i := ids.find(planet_id)
	return i if i >= 0 else 2

static func _draw_fallback(canvas: CanvasItem, planet_id: String, rect: Rect2) -> void:
	var planet := PlanetCatalog.get_planet(planet_id)
	var accent: Color = planet.get("accent", UITokens.ICE)
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5 - (2.0 if rect.size.x >= 24.0 else 0.5)
	canvas.draw_circle(c, r, Color(accent.r, accent.g, accent.b, 1.0))
	canvas.draw_circle(c + Vector2(r * 0.35, r * 0.25), r * 0.72, Color(0.04, 0.04, 0.05, 0.35))

func _draw() -> void:
	draw_count += 1
	KitPlanetBadge.draw_badge(self, planet_id, Rect2(Vector2.ZERO, size), ring, ring_color)

## Static painter so cards can draw a PlanetBadge without an extra node.
static func draw_badge(canvas: CanvasItem, p_planet: String, rect: Rect2, p_ring: bool = false, p_ring_color: Color = UITokens.SOLAR) -> void:
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	if p_ring:
		canvas.draw_arc(c, r - 1.5, 0.0, TAU, 32, p_ring_color, 2.0, true)
	var inner := rect.grow(-4.0) if p_ring else rect
	var atlas := ensure_atlas()
	if atlas != null:
		var idx := world_index(p_planet)
		var src := Rect2(float(idx * CELL_PX), 0.0, float(CELL_PX), float(CELL_PX))
		canvas.draw_texture_rect_region(atlas, inner, src)
	else:
		_draw_fallback(canvas, p_planet, inner)

func estimated_draw_calls() -> int:
	return 2 if ring else 1
