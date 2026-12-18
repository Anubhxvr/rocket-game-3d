class_name PlanetPortraitBadge
extends Control
## Round 16b part 2: round planet portrait from assets/ui/planet_portraits.webp
## (4x3 cells x 192 px, PlanetDB order). Used on Mission Control cards, the
## campaign list and results. The old KitPlanetBadge keeps assets/ui/planets.png
## for HUD, Pause, Preflight and the title Continue card.

const PlanetDBScript = preload("res://scripts/planet_db.gd")
const KitPlanetBadgeScript = preload("res://scripts/ui_kit/kit_planet_badge.gd")

const ATLAS_PATH := "res://assets/ui/planet_portraits.webp"
const CELL_PX := 192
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

static func source_rect(planet_id: String) -> Rect2:
	var cell: Vector2i = PlanetDBScript.atlas_row_col(planet_id)
	return Rect2(float(cell.x * CELL_PX), float(cell.y * CELL_PX), float(CELL_PX), float(CELL_PX))

func _draw() -> void:
	draw_count += 1
	PlanetPortraitBadge.draw_portrait(self, planet_id, Rect2(Vector2.ZERO, size), ring, ring_color)

## Static painter for cards and the Low map preview. The portrait atlas already
## has transparent space around each globe, so no circular clip is needed.
static func draw_portrait(canvas: CanvasItem, p_planet: String, rect: Rect2, p_ring: bool = false, p_ring_color: Color = UITokens.SOLAR) -> void:
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	if p_ring:
		canvas.draw_arc(c, r - 1.5, 0.0, TAU, 32, p_ring_color, 2.0, true)
	var inner := rect.grow(-4.0) if p_ring else rect
	var atlas := ensure_atlas()
	if atlas != null:
		canvas.draw_texture_rect_region(atlas, inner, source_rect(p_planet))
	else:
		KitPlanetBadgeScript.draw_badge(canvas, p_planet, inner, false)

func estimated_draw_calls() -> int:
	return 2 if ring else 1
